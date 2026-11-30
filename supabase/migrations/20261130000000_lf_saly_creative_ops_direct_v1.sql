-- SALY Creative Factory: direct governed operational lane (OIDC -> Edge -> fixed RPC).
-- Structural-only PR. Runtime operations after this migration MUST NOT use per-step migrations.
BEGIN;

CREATE OR REPLACE FUNCTION saly.creative_queue_record_delivery_v1(
  p_token uuid,
  p_run_id bigint,
  p_channel text,
  p_delivery_receipt text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'saly', 'pg_temp'
AS $function$
DECLARE
  c saly.creative_queue_claims_v1%ROWTYPE;
  r saly.creative_runs%ROWTYPE;
  i saly.creative_order_items%ROWTYPE;
  d saly.creative_queue_native_dispatch_reservations_v1%ROWTYPE;
  v_receipt jsonb;
  v_qa jsonb;
  v_output jsonb;
  v_detection jsonb;
  v_release jsonb;
BEGIN
  IF p_token IS NULL OR p_run_id IS NULL OR p_run_id < 1
     OR p_channel IS DISTINCT FROM 'CHATGPT_NATIVE_HOST_OBSERVED'
     OR nullif(btrim(coalesce(p_delivery_receipt,'')),'') IS NULL
  THEN RAISE EXCEPTION 'CREATIVE_DELIVERY_INPUT_INVALID'; END IF;

  BEGIN
    v_receipt := p_delivery_receipt::jsonb;
  EXCEPTION WHEN others THEN
    RAISE EXCEPTION 'CREATIVE_DELIVERY_RECEIPT_JSON_INVALID';
  END;

  IF jsonb_typeof(v_receipt) IS DISTINCT FROM 'object'
     OR v_receipt ?| array['sql','query','rpc','function','update','delete','insert']
  THEN RAISE EXCEPTION 'CREATIVE_DELIVERY_RECEIPT_NOT_ALLOWED'; END IF;

  v_qa := v_receipt->'qa_receipt';
  IF jsonb_typeof(v_qa) IS DISTINCT FROM 'object'
     OR v_qa->>'verdict' IS DISTINCT FROM 'PASS'
     OR v_qa->>'review_mode' IS DISTINCT FROM 'GPT_SELF_QA'
     OR v_qa->>'reviewer_kind' IS DISTINCT FROM 'AUTOMATED_MODEL'
     OR v_qa->>'generator_model_family' IS DISTINCT FROM 'GPT'
     OR v_qa->>'reviewer_model_family' IS DISTINCT FROM 'GPT'
     OR v_qa->'semantic_independence_proven' IS DISTINCT FROM 'false'::jsonb
     OR v_qa#>>'{preflight,verdict}' IS DISTINCT FROM 'PASS'
     OR nullif(btrim(coalesce(v_qa#>>'{preflight,evidence}','')),'') IS NULL
  THEN RAISE EXCEPTION 'CREATIVE_DELIVERY_SELF_QA_INVALID'; END IF;

  IF nullif(btrim(coalesce(v_receipt->>'artifact_ref','')),'') IS NULL
     OR coalesce(v_receipt->>'artifact_sha256','') !~ '^[0-9a-f]{64}$'
     OR coalesce(v_receipt->>'worker_receipt','') !~ '^(HOST_OBSERVED_IMAGE_GEN:[A-Za-z0-9_.:-]{8,128}|DETERMINISTIC_EXACT_COMPOSITE:chatgpt:file_[A-Za-z0-9]+;REFERENCE_SHA=[0-9a-f]{64};LOGO_SHA=[0-9a-f]{64};CTA_RGB=[0-9]{1,3},[0-9]{1,3},[0-9]{1,3};SCALE=[0-9]+/[0-9]+)
     OR v_receipt->>'mime_type' IS DISTINCT FROM 'image/png'
     OR coalesce(v_receipt->>'bytes','') !~ '^[1-9][0-9]{0,11}$'
     OR coalesce(v_receipt->>'width','') !~ '^[1-9][0-9]{0,5}$'
     OR coalesce(v_receipt->>'height','') !~ '^[1-9][0-9]{0,5}$'
     OR v_receipt->'chat_delivery_observed' IS DISTINCT FROM 'true'::jsonb
  THEN RAISE EXCEPTION 'CREATIVE_DELIVERY_ARTIFACT_EVIDENCE_INVALID'; END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended('saly:creative:serial:v1',0));

  SELECT * INTO STRICT c
  FROM saly.creative_queue_claims_v1
  WHERE claim_token=p_token
  FOR UPDATE;

  SELECT * INTO STRICT r
  FROM saly.creative_runs
  WHERE id=p_run_id
  FOR UPDATE;

  SELECT * INTO STRICT i
  FROM saly.creative_order_items
  WHERE id=c.item_id AND order_id=c.order_id
  FOR UPDATE;

  SELECT * INTO STRICT d
  FROM saly.creative_queue_native_dispatch_reservations_v1
  WHERE run_id=r.id AND claim_id=c.id;

  IF c.state IS DISTINCT FROM 'ACTIVE'
     OR c.lease_until<=clock_timestamp()
     OR r.state IS DISTINCT FROM 'EJECUTANDO'
     OR r.deadline_at<=clock_timestamp()
     OR r.queue_claim_id IS DISTINCT FROM c.id
     OR r.order_id IS DISTINCT FROM c.order_id
     OR r.item_id IS DISTINCT FROM c.item_id
     OR r.worker_ref IS DISTINCT FROM c.worker_ref
     OR i.status IS DISTINCT FROM 'PRODUCIENDO'
     OR d.state IS DISTINCT FROM 'RESERVED_NOT_DISPATCHED'
  THEN RAISE EXCEPTION 'CREATIVE_DELIVERY_LIVE_FENCE_INVALID'; END IF;

  IF v_qa->>'reviewer_ref' IS DISTINCT FROM c.worker_ref
     OR v_qa->>'artifact_sha256' IS DISTINCT FROM v_receipt->>'artifact_sha256'
     OR coalesce(v_receipt->>'reserved_wire_sha256','') IS DISTINCT FROM d.wire_sha256
     OR coalesce(v_receipt->>'reserved_prompt_sha256','') IS DISTINCT FROM d.prompt_sha256
  THEN RAISE EXCEPTION 'CREATIVE_DELIVERY_BINDING_MISMATCH'; END IF;

  v_output := jsonb_strip_nulls(jsonb_build_object(
    'bytes',(v_receipt->>'bytes')::bigint,
    'width',(v_receipt->>'width')::integer,
    'height',(v_receipt->>'height')::integer,
    'sha256',v_receipt->>'artifact_sha256',
    'mime_type','image/png',
    'artifact_ref',v_receipt->>'artifact_ref',
    'worker_receipt',v_receipt->>'worker_receipt',
    'provider_receipt',v_receipt->'provider_receipt',
    'provider_attested',false,
    'chat_delivery_observed',true,
    'handoff_status','HOST_OBSERVED_REGISTERED',
    'reservation_id',d.id,
    'reserved_wire_sha256',d.wire_sha256,
    'reserved_prompt_sha256',d.prompt_sha256,
    'source_bytes',CASE WHEN coalesce(v_receipt->>'source_bytes','')~'^[1-9][0-9]{0,11}$'
                        THEN (v_receipt->>'source_bytes')::bigint ELSE NULL END,
    'source_sha256',CASE WHEN coalesce(v_receipt->>'source_sha256','')~'^[0-9a-f]{64}$'
                         THEN v_receipt->>'source_sha256' ELSE NULL END,
    'logo_source_sha256',CASE WHEN coalesce(v_receipt->>'logo_source_sha256','')~'^[0-9a-f]{64}$'
                              THEN v_receipt->>'logo_source_sha256' ELSE NULL END,
    'native_prompt_byte_match_proven',
      coalesce((v_receipt->>'native_prompt_byte_match_proven')::boolean,false)
  ));

  PERFORM saly.creative_queue_advance_run_v1(
    p_token,p_run_id,'EXITOSO',v_output,NULL
  );

  v_detection := saly.creative_run_detection_record_v1(p_token,p_run_id,1);
  IF v_detection->>'status' IS DISTINCT FROM 'READY_DETECTED'
     OR v_detection->>'artifact_ref' IS DISTINCT FROM v_receipt->>'artifact_ref'
     OR v_detection->>'sha256' IS DISTINCT FROM v_receipt->>'artifact_sha256'
  THEN RAISE EXCEPTION 'CREATIVE_DELIVERY_DETECTION_FAILED:%',v_detection; END IF;

  UPDATE saly.creative_order_items
  SET status='EN_QA'
  WHERE id=i.id AND order_id=i.order_id AND status='PRODUCIENDO';
  IF NOT FOUND THEN RAISE EXCEPTION 'CREATIVE_DELIVERY_QA_STAGE_FAILED'; END IF;

  UPDATE saly.creative_order_items
  SET status='TERMINADO',
      approved_at=NULL,
      approved_by=NULL,
      qa_receipt=v_qa||jsonb_build_object(
        'run_id',p_run_id,
        'artifact_sha256',v_receipt->>'artifact_sha256',
        'detection_run_id',p_run_id,
        'first_ready_elapsed_seconds',0,
        'check_count',1
      ),
      updated_at=clock_timestamp()
  WHERE id=i.id AND order_id=i.order_id AND status='EN_QA';
  IF NOT FOUND THEN RAISE EXCEPTION 'CREATIVE_DELIVERY_TERMINAL_QA_FAILED'; END IF;

  v_release := saly.creative_queue_release_v1(p_token,'DONE','DIRECT_OIDC_EDGE_RPC_V1');
  IF v_release->>'status' IS DISTINCT FROM 'RELEASED'
     OR v_release->>'result' IS DISTINCT FROM 'DONE'
  THEN RAISE EXCEPTION 'CREATIVE_DELIVERY_RELEASE_FAILED:%',v_release; END IF;

  RETURN jsonb_build_object(
    'schema_version','SALY_CREATIVE_DELIVERY_V2',
    'status','IMAGE_REGISTERED_AND_RELEASED',
    'order_id',c.order_id,
    'item_id',c.item_id,
    'run_id',r.id,
    'claim_id',c.id,
    'artifact_ref',v_receipt->>'artifact_ref',
    'artifact_sha256',v_receipt->>'artifact_sha256',
    'first_ready_elapsed_seconds',0,
    'order_closed',v_release->'order_closed'
  );
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_saly_creative_ops_dispatch_v1(p_request jsonb)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'saly', 'public', 'pg_temp'
AS $function$
DECLARE
  v_action text;
  v_order_id bigint;
  v_run_id bigint;
  v_worker text;
  v_key text;
  v_claim jsonb;
  v_packet jsonb;
  v_contract jsonb;
  v_prepare jsonb;
  v_snapshot jsonb;
  v_admit jsonb;
  v_wire jsonb;
  v_reservation jsonb;
  v_delivery jsonb;
  v_active record;
  v_attempt integer;
BEGIN
  IF coalesce(auth.role(),nullif(current_setting('request.jwt.claim.role',true),'')) IS DISTINCT FROM 'service_role'
  THEN RAISE EXCEPTION 'CREATIVE_OPS_SERVICE_ROLE_REQUIRED'; END IF;

  IF jsonb_typeof(p_request) IS DISTINCT FROM 'object'
     OR p_request ?| array['sql','query','rpc','function','update','delete','insert','ddl']
  THEN RAISE EXCEPTION 'CREATIVE_OPS_REQUEST_NOT_ALLOWED'; END IF;

  v_action := p_request->>'action';
  IF v_action NOT IN ('BEGIN','RESERVE','RECORD_DELIVERY','READBACK') OR v_action IS NULL
  THEN RAISE EXCEPTION 'CREATIVE_OPS_ACTION_NOT_ALLOWED'; END IF;

  IF v_action='BEGIN' THEN
    v_order_id := NULLIF(p_request->>'order_id','')::bigint;
    v_worker := p_request->>'worker_ref';
    v_key := p_request->>'idempotency_key';

    IF v_order_id IS NULL OR v_order_id<1
       OR nullif(btrim(coalesce(v_worker,'')),'') IS NULL
       OR length(v_worker)>128
       OR nullif(btrim(coalesce(v_key,'')),'') IS NULL
       OR length(v_key)>110
    THEN RAISE EXCEPTION 'CREATIVE_OPS_BEGIN_INPUT_INVALID'; END IF;

    IF NOT EXISTS (
      SELECT 1 FROM saly.creative_orders o
      WHERE o.id=v_order_id AND o.project_id=2
        AND o.status IN ('PLANIFICADO','EN_PROCESO')
        AND o.request_kind='APP_SCREEN_SINGLE'
        AND o.scope_json->>'queue_mode'='SERIAL_V1'
        AND o.scope_json->>'rendering_authority'='true'
        AND coalesce(o.scope_json->>'review_only','false')='false'
        AND coalesce(o.scope_json->>'render_authorized','true')='true'
    ) THEN RAISE EXCEPTION 'CREATIVE_OPS_ORDER_NOT_ELIGIBLE'; END IF;

    PERFORM pg_advisory_xact_lock(hashtextextended('saly:creative:serial:v1',0));

    SELECT c.claim_token,c.id AS claim_id,c.item_id,c.lease_until,
           r.id AS run_id,r.state AS run_state,r.deadline_at
    INTO v_active
    FROM saly.creative_queue_claims_v1 c
    JOIN saly.creative_runs r ON r.queue_claim_id=c.id
    WHERE c.order_id=v_order_id
      AND c.state='ACTIVE' AND c.lease_until>clock_timestamp()
      AND r.state IN ('EN_COLA','EJECUTANDO') AND r.deadline_at>clock_timestamp()
    ORDER BY r.id DESC
    LIMIT 1
    FOR UPDATE OF c,r;

    IF FOUND THEN
      IF v_active.run_state='EN_COLA' THEN
        PERFORM saly.creative_queue_advance_run_v1(
          v_active.claim_token,v_active.run_id,'EJECUTANDO'
        );
      END IF;

      v_wire:=saly.creative_native_render_wire_v1(
        v_active.claim_token,v_active.run_id,'GPT_NATIVE'
      );

      SELECT jsonb_build_object(
        'reservation_id',d.id,
        'state',d.state,
        'wire_sha256',d.wire_sha256,
        'prompt_sha256',d.prompt_sha256
      )
      INTO v_reservation
      FROM saly.creative_queue_native_dispatch_reservations_v1 d
      WHERE d.run_id=v_active.run_id AND d.claim_id=v_active.claim_id;

      RETURN jsonb_build_object(
        'schema_version','SALY_CREATIVE_OPS_DIRECT_V1',
        'status','RESUMED_ACTIVE',
        'order_id',v_order_id,
        'item_id',v_active.item_id,
        'run_id',v_active.run_id,
        'claim_id',v_active.claim_id,
        'lease_until',v_active.lease_until,
        'deadline_at',v_active.deadline_at,
        'prompt_sha256',v_wire->>'prompt_sha256',
        'wire_sha256',v_wire->>'wire_sha256',
        'reservation',v_reservation
      );
    END IF;

    v_claim:=saly.creative_queue_claim_by_id_v1(v_order_id,v_worker,NULL);
    IF v_claim->>'status' IS DISTINCT FROM 'CLAIMED'
    THEN RETURN jsonb_build_object(
      'schema_version','SALY_CREATIVE_OPS_DIRECT_V1',
      'status','NOT_STARTED',
      'claim_result',v_claim
    ); END IF;

    v_packet:=saly.creative_item_work_packet_l2c((v_claim->>'item_id')::bigint);
    v_contract:=saly.creative_item_visual_contract_l3b((v_claim->>'item_id')::bigint);
    IF v_packet->>'readiness_code' IS DISTINCT FROM 'READY_FOR_NATIVE_HANDOFF'
       OR v_contract#>>'{contract,production_manifest,dispatch_readiness}'
            IS DISTINCT FROM 'READY_FOR_NATIVE_HANDOFF'
    THEN RAISE EXCEPTION 'CREATIVE_OPS_HANDOFF_NOT_READY'; END IF;

    v_prepare:=saly.creative_skill_prepare_v1(jsonb_build_object(
      'schema_version','CREATIVE_SKILL_PREPARE_REQUEST_V1',
      'mode','AUTONOMOUS',
      'business_code','SALY',
      'project_code','SALY-001',
      'order_code',v_claim->>'order_code',
      'item_code',v_claim->>'item_code',
      'literal_request',(SELECT o.scope_json->>'literal_request'
                         FROM saly.creative_orders o WHERE o.id=v_order_id)
    ));
    IF v_prepare->>'status' IS DISTINCT FROM 'AUTONOMOUS_PREPARED'
       OR v_prepare->'image_generation_allowed' IS DISTINCT FROM 'true'::jsonb
    THEN RAISE EXCEPTION 'CREATIVE_OPS_PREPARE_FAILED'; END IF;

    SELECT coalesce(max(r.attempt_number),0)+1
    INTO v_attempt
    FROM saly.creative_runs r
    WHERE r.item_id=(v_claim->>'item_id')::bigint;

    v_snapshot:=v_packet->'input_snapshot'||jsonb_build_object(
      'visual_contract',v_contract->'contract',
      'visual_contract_sha256',v_contract->>'contract_sha256'
    );

    v_admit:=saly.creative_queue_admit_run_v1(
      (v_claim->>'claim_token')::uuid,v_attempt,v_key,v_snapshot
    );
    v_run_id:=(v_admit->>'run_id')::bigint;
    IF v_run_id IS NULL THEN RAISE EXCEPTION 'CREATIVE_OPS_ADMIT_FAILED'; END IF;

    PERFORM saly.creative_queue_advance_run_v1(
      (v_claim->>'claim_token')::uuid,v_run_id,'EJECUTANDO'
    );

    v_wire:=saly.creative_native_render_wire_v1(
      (v_claim->>'claim_token')::uuid,v_run_id,'GPT_NATIVE'
    );
    IF v_wire->>'status' IS DISTINCT FROM 'RENDER_WIRE_FROZEN_AUTHORIZED'
       OR v_wire->'render_authorized' IS DISTINCT FROM 'true'::jsonb
    THEN RAISE EXCEPTION 'CREATIVE_OPS_WIRE_NOT_AUTHORIZED'; END IF;

    RETURN jsonb_build_object(
      'schema_version','SALY_CREATIVE_OPS_DIRECT_V1',
      'status','STARTED',
      'order_id',v_order_id,
      'item_id',(v_claim->>'item_id')::bigint,
      'run_id',v_run_id,
      'claim_id',(v_claim->>'claim_id')::bigint,
      'attempt',v_attempt,
      'prompt_sha256',v_wire->>'prompt_sha256',
      'wire_sha256',v_wire->>'wire_sha256',
      'reservation_required',true,
      'lease_until',v_claim->>'lease_until'
    );
  END IF;

  IF v_action='RESERVE' THEN
    v_run_id:=NULLIF(p_request->>'run_id','')::bigint;
    v_key:=p_request->>'request_key';
    IF v_run_id IS NULL OR v_run_id<1
       OR coalesce(p_request->>'archive_reported_sha256','') !~ '^[0-9a-f]{64}$'
       OR nullif(btrim(coalesce(v_key,'')),'') IS NULL
       OR length(v_key)>128
       OR v_key !~ '^[A-Za-z0-9][A-Za-z0-9_.:-]*$'
    THEN RAISE EXCEPTION 'CREATIVE_OPS_RESERVE_INPUT_INVALID'; END IF;

    SELECT c.claim_token,c.id AS claim_id,c.order_id,c.item_id
    INTO v_active
    FROM saly.creative_runs r
    JOIN saly.creative_queue_claims_v1 c ON c.id=r.queue_claim_id
    JOIN saly.creative_orders o ON o.id=r.order_id
    WHERE r.id=v_run_id AND o.project_id=2
      AND r.state='EJECUTANDO'
      AND c.state='ACTIVE'
      AND c.lease_until>clock_timestamp()
      AND r.deadline_at>clock_timestamp()
    FOR UPDATE OF r,c;
    IF NOT FOUND THEN RAISE EXCEPTION 'CREATIVE_OPS_ACTIVE_RUN_NOT_FOUND'; END IF;

    v_wire:=saly.creative_native_render_wire_v1(
      v_active.claim_token,v_run_id,'GPT_NATIVE'
    );
    v_reservation:=saly.creative_queue_native_reserve_dispatch_v1(
      v_active.claim_token,
      v_run_id,
      'GPT_NATIVE',
      v_wire->>'wire_sha256',
      p_request->>'archive_reported_sha256',
      v_key
    );
    RETURN jsonb_build_object(
      'schema_version','SALY_CREATIVE_OPS_DIRECT_V1',
      'status',v_reservation->>'status',
      'order_id',v_active.order_id,
      'item_id',v_active.item_id,
      'run_id',v_run_id,
      'claim_id',v_active.claim_id,
      'reservation_id',(v_reservation->>'reservation_id')::bigint,
      'prompt_sha256',v_wire->>'prompt_sha256',
      'wire_sha256',v_wire->>'wire_sha256',
      'archive_reported_sha256',p_request->>'archive_reported_sha256'
    );
  END IF;

  IF v_action='RECORD_DELIVERY' THEN
    v_run_id:=NULLIF(p_request->>'run_id','')::bigint;
    IF v_run_id IS NULL OR v_run_id<1
       OR jsonb_typeof(p_request->'delivery_receipt') IS DISTINCT FROM 'object'
    THEN RAISE EXCEPTION 'CREATIVE_OPS_DELIVERY_INPUT_INVALID'; END IF;

    SELECT c.claim_token
    INTO v_active
    FROM saly.creative_runs r
    JOIN saly.creative_queue_claims_v1 c ON c.id=r.queue_claim_id
    JOIN saly.creative_orders o ON o.id=r.order_id
    WHERE r.id=v_run_id AND o.project_id=2
      AND r.state='EJECUTANDO'
      AND c.state='ACTIVE'
      AND c.lease_until>clock_timestamp()
      AND r.deadline_at>clock_timestamp()
    FOR UPDATE OF r,c;

    IF NOT FOUND THEN RAISE EXCEPTION 'CREATIVE_OPS_ACTIVE_RUN_NOT_FOUND'; END IF;

    v_delivery:=saly.creative_queue_record_delivery_v1(
      v_active.claim_token,
      v_run_id,
      'CHATGPT_NATIVE_HOST_OBSERVED',
      (p_request->'delivery_receipt')::text
    );
    RETURN v_delivery;
  END IF;

  v_run_id:=NULLIF(p_request->>'run_id','')::bigint;
  IF v_run_id IS NULL OR v_run_id<1
  THEN RAISE EXCEPTION 'CREATIVE_OPS_READBACK_INPUT_INVALID'; END IF;
  RETURN saly.creative_run_image_readback_v2(
    v_run_id,
    (SELECT r.item_id FROM saly.creative_runs r WHERE r.id=v_run_id)
  );
END
$function$;

REVOKE ALL ON FUNCTION public.lf_saly_creative_ops_dispatch_v1(jsonb) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.lf_saly_creative_ops_dispatch_v1(jsonb) FROM anon;
REVOKE ALL ON FUNCTION public.lf_saly_creative_ops_dispatch_v1(jsonb) FROM authenticated;
GRANT EXECUTE ON FUNCTION public.lf_saly_creative_ops_dispatch_v1(jsonb) TO service_role;

INSERT INTO public.lf_error_knowledge(
  codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,
  severidad,frecuencia,primera_vez,ultima_vez,lote_origen,pr,estado,evidencia
)
VALUES(
  'SALY-CREATIVE-OPERATIONAL-MIGRATIONS-LEASE-ANTI-PATTERN-20261129-001',
  'QUEUE_ORCHESTRATION',
  'Migraciones operativas por PR consumen la ventana del RUN creativo',
  'El pedido 11 necesitó múltiples PR para claim/admit/entrega/cierre y el RUN venció entre pasos.',
  'Se usó Merge Train como transporte operativo en vez de invocar RPC gobernadas en segundos.',
  'PR por cada paso operativo de una ejecución creativa.',
  'Usar el canal OIDC -> Edge fijo -> lf_saly_creative_ops_dispatch_v1; PR/Train solo para estructura.',
  'Una ejecución normal debe iniciar y registrar imagen sin PR operativo; acción externa no acepta SQL ni nombre de RPC.',
  'ALTA',1,clock_timestamp(),clock_timestamp(),
  'SALY_CREATIVE_OPS_DIRECT_V1',NULL,'ACTIVO',
  'Origen: pedido 11, PR #4866-#4873. Prevención implementada en la estructura direct-ops v1.'
)
ON CONFLICT (codigo) DO UPDATE SET
  frecuencia=public.lf_error_knowledge.frecuencia+1,
  ultima_vez=clock_timestamp(),
  updated_at=clock_timestamp(),
  evidencia=EXCLUDED.evidencia;

INSERT INTO public.lf_best_practices(categoria,titulo,practica,evidencia)
SELECT
  'SALY_CREATIVE_FACTORY',
  'Operaciones creativas por RPC allowlist; PR solo para estructura',
  'Separar control-plane y data-plane: GitHub OIDC autentica al dueño; Edge verifica claims y llama un único RPC allowlist. Claim, admit, wire, record_delivery y release ocurren dentro de funciones gobernadas, sin SQL libre ni migraciones operativas.',
  'Diseño SALY_CREATIVE_OPS_DIRECT_V1; issue técnico #4879; prueba negativa obligatoria para SQL/RPC arbitrario.'
WHERE NOT EXISTS (
  SELECT 1 FROM public.lf_best_practices
  WHERE titulo='Operaciones creativas por RPC allowlist; PR solo para estructura'
);

COMMIT;

     OR v_receipt->>'mime_type' IS DISTINCT FROM 'image/png'
     OR coalesce(v_receipt->>'bytes','') !~ '^[1-9][0-9]{0,11}$'
     OR coalesce(v_receipt->>'width','') !~ '^[1-9][0-9]{0,5}$'
     OR coalesce(v_receipt->>'height','') !~ '^[1-9][0-9]{0,5}$'
     OR v_receipt->'chat_delivery_observed' IS DISTINCT FROM 'true'::jsonb
  THEN RAISE EXCEPTION 'CREATIVE_DELIVERY_ARTIFACT_EVIDENCE_INVALID'; END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended('saly:creative:serial:v1',0));

  SELECT * INTO STRICT c
  FROM saly.creative_queue_claims_v1
  WHERE claim_token=p_token
  FOR UPDATE;

  SELECT * INTO STRICT r
  FROM saly.creative_runs
  WHERE id=p_run_id
  FOR UPDATE;

  SELECT * INTO STRICT i
  FROM saly.creative_order_items
  WHERE id=c.item_id AND order_id=c.order_id
  FOR UPDATE;

  SELECT * INTO STRICT d
  FROM saly.creative_queue_native_dispatch_reservations_v1
  WHERE run_id=r.id AND claim_id=c.id;

  IF c.state IS DISTINCT FROM 'ACTIVE'
     OR c.lease_until<=clock_timestamp()
     OR r.state IS DISTINCT FROM 'EJECUTANDO'
     OR r.deadline_at<=clock_timestamp()
     OR r.queue_claim_id IS DISTINCT FROM c.id
     OR r.order_id IS DISTINCT FROM c.order_id
     OR r.item_id IS DISTINCT FROM c.item_id
     OR r.worker_ref IS DISTINCT FROM c.worker_ref
     OR i.status IS DISTINCT FROM 'PRODUCIENDO'
     OR d.state IS DISTINCT FROM 'RESERVED_NOT_DISPATCHED'
  THEN RAISE EXCEPTION 'CREATIVE_DELIVERY_LIVE_FENCE_INVALID'; END IF;

  IF v_qa->>'reviewer_ref' IS DISTINCT FROM c.worker_ref
     OR v_qa->>'artifact_sha256' IS DISTINCT FROM v_receipt->>'artifact_sha256'
     OR coalesce(v_receipt->>'reserved_wire_sha256','') IS DISTINCT FROM d.wire_sha256
     OR coalesce(v_receipt->>'reserved_prompt_sha256','') IS DISTINCT FROM d.prompt_sha256
  THEN RAISE EXCEPTION 'CREATIVE_DELIVERY_BINDING_MISMATCH'; END IF;

  v_output := jsonb_strip_nulls(jsonb_build_object(
    'bytes',(v_receipt->>'bytes')::bigint,
    'width',(v_receipt->>'width')::integer,
    'height',(v_receipt->>'height')::integer,
    'sha256',v_receipt->>'artifact_sha256',
    'mime_type','image/png',
    'artifact_ref',v_receipt->>'artifact_ref',
    'worker_receipt',v_receipt->>'worker_receipt',
    'provider_receipt',v_receipt->'provider_receipt',
    'provider_attested',false,
    'chat_delivery_observed',true,
    'handoff_status','HOST_OBSERVED_REGISTERED',
    'reservation_id',d.id,
    'reserved_wire_sha256',d.wire_sha256,
    'reserved_prompt_sha256',d.prompt_sha256,
    'source_bytes',CASE WHEN coalesce(v_receipt->>'source_bytes','')~'^[1-9][0-9]{0,11}$'
                        THEN (v_receipt->>'source_bytes')::bigint ELSE NULL END,
    'source_sha256',CASE WHEN coalesce(v_receipt->>'source_sha256','')~'^[0-9a-f]{64}$'
                         THEN v_receipt->>'source_sha256' ELSE NULL END,
    'logo_source_sha256',CASE WHEN coalesce(v_receipt->>'logo_source_sha256','')~'^[0-9a-f]{64}$'
                              THEN v_receipt->>'logo_source_sha256' ELSE NULL END,
    'native_prompt_byte_match_proven',
      coalesce((v_receipt->>'native_prompt_byte_match_proven')::boolean,false)
  ));

  PERFORM saly.creative_queue_advance_run_v1(
    p_token,p_run_id,'EXITOSO',v_output,NULL
  );

  v_detection := saly.creative_run_detection_record_v1(p_token,p_run_id,1);
  IF v_detection->>'status' IS DISTINCT FROM 'READY_DETECTED'
     OR v_detection->>'artifact_ref' IS DISTINCT FROM v_receipt->>'artifact_ref'
     OR v_detection->>'sha256' IS DISTINCT FROM v_receipt->>'artifact_sha256'
  THEN RAISE EXCEPTION 'CREATIVE_DELIVERY_DETECTION_FAILED:%',v_detection; END IF;

  UPDATE saly.creative_order_items
  SET status='EN_QA'
  WHERE id=i.id AND order_id=i.order_id AND status='PRODUCIENDO';
  IF NOT FOUND THEN RAISE EXCEPTION 'CREATIVE_DELIVERY_QA_STAGE_FAILED'; END IF;

  UPDATE saly.creative_order_items
  SET status='TERMINADO',
      approved_at=NULL,
      approved_by=NULL,
      qa_receipt=v_qa||jsonb_build_object(
        'run_id',p_run_id,
        'artifact_sha256',v_receipt->>'artifact_sha256',
        'detection_run_id',p_run_id,
        'first_ready_elapsed_seconds',0,
        'check_count',1
      ),
      updated_at=clock_timestamp()
  WHERE id=i.id AND order_id=i.order_id AND status='EN_QA';
  IF NOT FOUND THEN RAISE EXCEPTION 'CREATIVE_DELIVERY_TERMINAL_QA_FAILED'; END IF;

  v_release := saly.creative_queue_release_v1(p_token,'DONE','DIRECT_OIDC_EDGE_RPC_V1');
  IF v_release->>'status' IS DISTINCT FROM 'RELEASED'
     OR v_release->>'result' IS DISTINCT FROM 'DONE'
  THEN RAISE EXCEPTION 'CREATIVE_DELIVERY_RELEASE_FAILED:%',v_release; END IF;

  RETURN jsonb_build_object(
    'schema_version','SALY_CREATIVE_DELIVERY_V2',
    'status','IMAGE_REGISTERED_AND_RELEASED',
    'order_id',c.order_id,
    'item_id',c.item_id,
    'run_id',r.id,
    'claim_id',c.id,
    'artifact_ref',v_receipt->>'artifact_ref',
    'artifact_sha256',v_receipt->>'artifact_sha256',
    'first_ready_elapsed_seconds',0,
    'order_closed',v_release->'order_closed'
  );
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_saly_creative_ops_dispatch_v1(p_request jsonb)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'saly', 'public', 'pg_temp'
AS $function$
DECLARE
  v_action text;
  v_order_id bigint;
  v_run_id bigint;
  v_worker text;
  v_key text;
  v_claim jsonb;
  v_packet jsonb;
  v_contract jsonb;
  v_prepare jsonb;
  v_snapshot jsonb;
  v_admit jsonb;
  v_wire jsonb;
  v_reservation jsonb;
  v_delivery jsonb;
  v_active record;
  v_attempt integer;
BEGIN
  IF coalesce(auth.role(),nullif(current_setting('request.jwt.claim.role',true),'')) IS DISTINCT FROM 'service_role'
  THEN RAISE EXCEPTION 'CREATIVE_OPS_SERVICE_ROLE_REQUIRED'; END IF;

  IF jsonb_typeof(p_request) IS DISTINCT FROM 'object'
     OR p_request ?| array['sql','query','rpc','function','update','delete','insert','ddl']
  THEN RAISE EXCEPTION 'CREATIVE_OPS_REQUEST_NOT_ALLOWED'; END IF;

  v_action := p_request->>'action';
  IF v_action NOT IN ('BEGIN','RECORD_DELIVERY','READBACK') OR v_action IS NULL
  THEN RAISE EXCEPTION 'CREATIVE_OPS_ACTION_NOT_ALLOWED'; END IF;

  IF v_action='BEGIN' THEN
    v_order_id := NULLIF(p_request->>'order_id','')::bigint;
    v_worker := p_request->>'worker_ref';
    v_key := p_request->>'idempotency_key';

    IF v_order_id IS NULL OR v_order_id<1
       OR nullif(btrim(coalesce(v_worker,'')),'') IS NULL
       OR length(v_worker)>128
       OR nullif(btrim(coalesce(v_key,'')),'') IS NULL
       OR length(v_key)>110
    THEN RAISE EXCEPTION 'CREATIVE_OPS_BEGIN_INPUT_INVALID'; END IF;

    IF NOT EXISTS (
      SELECT 1 FROM saly.creative_orders o
      WHERE o.id=v_order_id AND o.project_id=2
        AND o.status IN ('PLANIFICADO','EN_PROCESO')
        AND o.request_kind='APP_SCREEN_SINGLE'
        AND o.scope_json->>'queue_mode'='SERIAL_V1'
        AND o.scope_json->>'rendering_authority'='true'
        AND coalesce(o.scope_json->>'review_only','false')='false'
        AND coalesce(o.scope_json->>'render_authorized','true')='true'
    ) THEN RAISE EXCEPTION 'CREATIVE_OPS_ORDER_NOT_ELIGIBLE'; END IF;

    PERFORM pg_advisory_xact_lock(hashtextextended('saly:creative:serial:v1',0));

    SELECT c.claim_token,c.id AS claim_id,c.item_id,c.lease_until,
           r.id AS run_id,r.state AS run_state,r.deadline_at
    INTO v_active
    FROM saly.creative_queue_claims_v1 c
    JOIN saly.creative_runs r ON r.queue_claim_id=c.id
    WHERE c.order_id=v_order_id
      AND c.state='ACTIVE' AND c.lease_until>clock_timestamp()
      AND r.state IN ('EN_COLA','EJECUTANDO') AND r.deadline_at>clock_timestamp()
    ORDER BY r.id DESC
    LIMIT 1
    FOR UPDATE OF c,r;

    IF FOUND THEN
      IF v_active.run_state='EN_COLA' THEN
        PERFORM saly.creative_queue_advance_run_v1(
          v_active.claim_token,v_active.run_id,'EJECUTANDO'
        );
      END IF;

      v_wire:=saly.creative_native_render_wire_v1(
        v_active.claim_token,v_active.run_id,'GPT_NATIVE'
      );

      SELECT jsonb_build_object(
        'reservation_id',d.id,
        'state',d.state,
        'wire_sha256',d.wire_sha256,
        'prompt_sha256',d.prompt_sha256
      )
      INTO v_reservation
      FROM saly.creative_queue_native_dispatch_reservations_v1 d
      WHERE d.run_id=v_active.run_id AND d.claim_id=v_active.claim_id;

      RETURN jsonb_build_object(
        'schema_version','SALY_CREATIVE_OPS_DIRECT_V1',
        'status','RESUMED_ACTIVE',
        'order_id',v_order_id,
        'item_id',v_active.item_id,
        'run_id',v_active.run_id,
        'claim_id',v_active.claim_id,
        'lease_until',v_active.lease_until,
        'deadline_at',v_active.deadline_at,
        'prompt_sha256',v_wire->>'prompt_sha256',
        'wire_sha256',v_wire->>'wire_sha256',
        'reservation',v_reservation
      );
    END IF;

    v_claim:=saly.creative_queue_claim_by_id_v1(v_order_id,v_worker,NULL);
    IF v_claim->>'status' IS DISTINCT FROM 'CLAIMED'
    THEN RETURN jsonb_build_object(
      'schema_version','SALY_CREATIVE_OPS_DIRECT_V1',
      'status','NOT_STARTED',
      'claim_result',v_claim
    ); END IF;

    v_packet:=saly.creative_item_work_packet_l2c((v_claim->>'item_id')::bigint);
    v_contract:=saly.creative_item_visual_contract_l3b((v_claim->>'item_id')::bigint);
    IF v_packet->>'readiness_code' IS DISTINCT FROM 'READY_FOR_NATIVE_HANDOFF'
       OR v_contract#>>'{contract,production_manifest,dispatch_readiness}'
            IS DISTINCT FROM 'READY_FOR_NATIVE_HANDOFF'
    THEN RAISE EXCEPTION 'CREATIVE_OPS_HANDOFF_NOT_READY'; END IF;

    v_prepare:=saly.creative_skill_prepare_v1(jsonb_build_object(
      'schema_version','CREATIVE_SKILL_PREPARE_REQUEST_V1',
      'mode','AUTONOMOUS',
      'business_code','SALY',
      'project_code','SALY-001',
      'order_code',v_claim->>'order_code',
      'item_code',v_claim->>'item_code',
      'literal_request',(SELECT o.scope_json->>'literal_request'
                         FROM saly.creative_orders o WHERE o.id=v_order_id)
    ));
    IF v_prepare->>'status' IS DISTINCT FROM 'AUTONOMOUS_PREPARED'
       OR v_prepare->'image_generation_allowed' IS DISTINCT FROM 'true'::jsonb
    THEN RAISE EXCEPTION 'CREATIVE_OPS_PREPARE_FAILED'; END IF;

    SELECT coalesce(max(r.attempt_number),0)+1
    INTO v_attempt
    FROM saly.creative_runs r
    WHERE r.item_id=(v_claim->>'item_id')::bigint;

    v_snapshot:=v_packet->'input_snapshot'||jsonb_build_object(
      'visual_contract',v_contract->'contract',
      'visual_contract_sha256',v_contract->>'contract_sha256'
    );

    v_admit:=saly.creative_queue_admit_run_v1(
      (v_claim->>'claim_token')::uuid,v_attempt,v_key,v_snapshot
    );
    v_run_id:=(v_admit->>'run_id')::bigint;
    IF v_run_id IS NULL THEN RAISE EXCEPTION 'CREATIVE_OPS_ADMIT_FAILED'; END IF;

    PERFORM saly.creative_queue_advance_run_v1(
      (v_claim->>'claim_token')::uuid,v_run_id,'EJECUTANDO'
    );

    v_wire:=saly.creative_native_render_wire_v1(
      (v_claim->>'claim_token')::uuid,v_run_id,'GPT_NATIVE'
    );
    IF v_wire->>'status' IS DISTINCT FROM 'RENDER_WIRE_FROZEN_AUTHORIZED'
       OR v_wire->'render_authorized' IS DISTINCT FROM 'true'::jsonb
    THEN RAISE EXCEPTION 'CREATIVE_OPS_WIRE_NOT_AUTHORIZED'; END IF;

    v_reservation:=saly.creative_queue_native_reserve_dispatch_v1(
      (v_claim->>'claim_token')::uuid,
      v_run_id,
      'GPT_NATIVE',
      v_wire->>'wire_sha256',
      v_wire->>'wire_sha256',
      left(v_key||'-dispatch',128)
    );

    RETURN jsonb_build_object(
      'schema_version','SALY_CREATIVE_OPS_DIRECT_V1',
      'status','STARTED',
      'order_id',v_order_id,
      'item_id',(v_claim->>'item_id')::bigint,
      'run_id',v_run_id,
      'claim_id',(v_claim->>'claim_id')::bigint,
      'attempt',v_attempt,
      'prompt_sha256',v_wire->>'prompt_sha256',
      'wire_sha256',v_wire->>'wire_sha256',
      'reservation_id',(v_reservation->>'reservation_id')::bigint,
      'lease_until',v_claim->>'lease_until'
    );
  END IF;

  IF v_action='RECORD_DELIVERY' THEN
    v_run_id:=NULLIF(p_request->>'run_id','')::bigint;
    IF v_run_id IS NULL OR v_run_id<1
       OR jsonb_typeof(p_request->'delivery_receipt') IS DISTINCT FROM 'object'
    THEN RAISE EXCEPTION 'CREATIVE_OPS_DELIVERY_INPUT_INVALID'; END IF;

    SELECT c.claim_token
    INTO v_active
    FROM saly.creative_runs r
    JOIN saly.creative_queue_claims_v1 c ON c.id=r.queue_claim_id
    JOIN saly.creative_orders o ON o.id=r.order_id
    WHERE r.id=v_run_id AND o.project_id=2
      AND r.state='EJECUTANDO'
      AND c.state='ACTIVE'
      AND c.lease_until>clock_timestamp()
      AND r.deadline_at>clock_timestamp()
    FOR UPDATE OF r,c;

    IF NOT FOUND THEN RAISE EXCEPTION 'CREATIVE_OPS_ACTIVE_RUN_NOT_FOUND'; END IF;

    v_delivery:=saly.creative_queue_record_delivery_v1(
      v_active.claim_token,
      v_run_id,
      'CHATGPT_NATIVE_HOST_OBSERVED',
      (p_request->'delivery_receipt')::text
    );
    RETURN v_delivery;
  END IF;

  v_run_id:=NULLIF(p_request->>'run_id','')::bigint;
  IF v_run_id IS NULL OR v_run_id<1
  THEN RAISE EXCEPTION 'CREATIVE_OPS_READBACK_INPUT_INVALID'; END IF;
  RETURN saly.creative_run_image_readback_v2(
    v_run_id,
    (SELECT r.item_id FROM saly.creative_runs r WHERE r.id=v_run_id)
  );
END
$function$;

REVOKE ALL ON FUNCTION public.lf_saly_creative_ops_dispatch_v1(jsonb) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.lf_saly_creative_ops_dispatch_v1(jsonb) FROM anon;
REVOKE ALL ON FUNCTION public.lf_saly_creative_ops_dispatch_v1(jsonb) FROM authenticated;
GRANT EXECUTE ON FUNCTION public.lf_saly_creative_ops_dispatch_v1(jsonb) TO service_role;

INSERT INTO public.lf_error_knowledge(
  codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,
  severidad,frecuencia,primera_vez,ultima_vez,lote_origen,pr,estado,evidencia
)
VALUES(
  'SALY-CREATIVE-OPERATIONAL-MIGRATIONS-LEASE-ANTI-PATTERN-20261129-001',
  'QUEUE_ORCHESTRATION',
  'Migraciones operativas por PR consumen la ventana del RUN creativo',
  'El pedido 11 necesitó múltiples PR para claim/admit/entrega/cierre y el RUN venció entre pasos.',
  'Se usó Merge Train como transporte operativo en vez de invocar RPC gobernadas en segundos.',
  'PR por cada paso operativo de una ejecución creativa.',
  'Usar el canal OIDC -> Edge fijo -> lf_saly_creative_ops_dispatch_v1; PR/Train solo para estructura.',
  'Una ejecución normal debe iniciar y registrar imagen sin PR operativo; acción externa no acepta SQL ni nombre de RPC.',
  'ALTA',1,clock_timestamp(),clock_timestamp(),
  'SALY_CREATIVE_OPS_DIRECT_V1',NULL,'ACTIVO',
  'Origen: pedido 11, PR #4866-#4873. Prevención implementada en la estructura direct-ops v1.'
)
ON CONFLICT (codigo) DO UPDATE SET
  frecuencia=public.lf_error_knowledge.frecuencia+1,
  ultima_vez=clock_timestamp(),
  updated_at=clock_timestamp(),
  evidencia=EXCLUDED.evidencia;

INSERT INTO public.lf_best_practices(categoria,titulo,practica,evidencia)
SELECT
  'SALY_CREATIVE_FACTORY',
  'Operaciones creativas por RPC allowlist; PR solo para estructura',
  'Separar control-plane y data-plane: GitHub OIDC autentica al dueño; Edge verifica claims y llama un único RPC allowlist. Claim, admit, wire, record_delivery y release ocurren dentro de funciones gobernadas, sin SQL libre ni migraciones operativas.',
  'Diseño SALY_CREATIVE_OPS_DIRECT_V1; issue técnico #4879; prueba negativa obligatoria para SQL/RPC arbitrario.'
WHERE NOT EXISTS (
  SELECT 1 FROM public.lf_best_practices
  WHERE titulo='Operaciones creativas por RPC allowlist; PR solo para estructura'
);

COMMIT;
