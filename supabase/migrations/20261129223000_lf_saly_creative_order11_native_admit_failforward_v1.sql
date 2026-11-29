-- SALY order 11/item 15 fail-forward: explicit review_only=false, governed visual source, claim, RUN and native reservation.
BEGIN;

CREATE OR REPLACE FUNCTION saly.creative_item_work_packet_l2c(p_item_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'saly', 'visual', 'extensions', 'pg_temp'
AS $function$
DECLARE
 v_item record;
 v_blockers jsonb:='[]'::jsonb;
 v_latest_state text;
 v_attempt integer:=0;
 v_readiness text;
 v_context jsonb;
 v_snapshot jsonb;
 v_review jsonb; v_assets jsonb; v_review_status text;
BEGIN
 IF EXISTS (SELECT 1 FROM saly.creative_order_items ii JOIN saly.creative_orders oo ON oo.id=ii.order_id JOIN saly.proyecto pp ON pp.id=oo.project_id WHERE ii.id=p_item_id AND pp.codigo='LF')
 THEN RETURN saly.creative_lf_item_work_packet_v1(p_item_id); END IF;
 SELECT i.id AS item_id,i.order_id,i.code AS item_code,i.ordinal,
   i.status AS item_status,i.kind,i.required,i.context_json,i.acceptance_json,
   o.code AS order_code,o.status AS order_status,o.context_set_id,o.design_mode,o.scope_json,
   p.codigo AS project_code
 INTO v_item
 FROM saly.creative_order_items i
 JOIN saly.creative_orders o ON o.id=i.order_id
 JOIN saly.proyecto p ON p.id=o.project_id
 WHERE i.id=p_item_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'SALY_L2C_ITEM_NOT_FOUND'; END IF;
 IF v_item.project_code<>'SALY-001' THEN
   RAISE EXCEPTION 'SALY_L2C_PROJECT_NOT_ALLOWED'; END IF;

 SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'item_id',prereq.id,'code',prereq.code,'status',prereq.status)
    ORDER BY prereq.ordinal),'[]'::jsonb)
 INTO v_blockers
 FROM saly.creative_item_dependencies d
 JOIN saly.creative_order_items prereq ON prereq.id=d.depends_on_item_id
 WHERE d.order_id=v_item.order_id AND d.item_id=v_item.item_id
   AND prereq.status<>'APROBADO';

 SELECT COALESCE(max(attempt_number),0) INTO v_attempt
 FROM saly.creative_runs WHERE order_id=v_item.order_id AND item_id=v_item.item_id;
 SELECT state INTO v_latest_state
 FROM saly.creative_runs
 WHERE order_id=v_item.order_id AND item_id=v_item.item_id
 ORDER BY attempt_number DESC LIMIT 1;

 v_readiness:=CASE
   WHEN v_item.order_status NOT IN ('PLANIFICADO','EN_PROCESO','EN_QA')
     THEN 'ORDER_NOT_ELIGIBLE'
   WHEN v_item.item_status NOT IN ('PENDIENTE','LISTO','PRODUCIENDO')
     THEN 'ITEM_NOT_ELIGIBLE'
   WHEN v_item.item_status='PRODUCIENDO'
     AND NOT EXISTS (
       SELECT 1 FROM saly.creative_queue_claims_v1 qc
       WHERE qc.order_id=v_item.order_id
         AND qc.item_id=v_item.item_id
         AND qc.state='ACTIVE'
         AND qc.lease_until>statement_timestamp()
     )
     THEN 'PRODUCING_WITHOUT_ACTIVE_CLAIM'
   WHEN jsonb_array_length(v_blockers)>0
     THEN 'DEPENDENCIES_NOT_APPROVED'
   WHEN v_latest_state IN ('EN_COLA','EJECUTANDO')
     THEN 'RUN_ALREADY_ACTIVE'
   WHEN v_latest_state='EXITOSO'
     THEN 'AWAITING_INDEPENDENT_QA'
   ELSE 'READY_FOR_NATIVE_HANDOFF'
 END;

 IF v_readiness<>'READY_FOR_NATIVE_HANDOFF' THEN
   RETURN jsonb_build_object(
     'schema_version','SALY_WORK_PACKET_L2C_V1',
     'business_code','SALY',
     'order_id',v_item.order_id,'order_code',v_item.order_code,
     'item_id',v_item.item_id,'item_code',v_item.item_code,
     'readiness_code',v_readiness,'blocking_dependencies',v_blockers,
     'latest_run_state',v_latest_state,'input_snapshot',NULL,
     'native_execution_authorized',false,'image_generation_allowed',false);
 END IF;

 -- Explicit review-only lane; never advertise native dispatch readiness.
 IF v_item.scope_json->'review_only'='true'::jsonb OR v_item.context_json#>>'{screen_spec,mode}'='TEMPLATE_REVIEW' THEN
   IF v_item.scope_json->'review_only' IS DISTINCT FROM 'true'::jsonb
     OR v_item.scope_json->'render_authorized' IS DISTINCT FROM 'false'::jsonb
     OR v_item.context_json#>>'{screen_spec,mode}' IS DISTINCT FROM 'TEMPLATE_REVIEW'
   THEN RAISE EXCEPTION 'SALY_TEMPLATE_REVIEW_AUTHORITY_MISMATCH'; END IF;
   v_review_status:='REVIEW_TEMPLATE_INCOMPLETE';
   IF v_item.context_json ? 'preflight_review' THEN
     v_review:=saly.creative_template_preflight_v1(p_item_id);
     IF v_review IS DISTINCT FROM v_item.context_json->'preflight_review'
       OR v_review#>'{contract,handoff}' IS DISTINCT FROM v_item.context_json->'handoff_review'
       OR v_review#>>'{contract,qa_verdict}' IS DISTINCT FROM 'NOT_EVALUATED'
       OR v_review#>'{contract,image_generation_allowed}' IS DISTINCT FROM 'false'::jsonb
       OR v_review#>'{contract,native_execution_authorized}' IS DISTINCT FROM 'false'::jsonb
     THEN RAISE EXCEPTION 'SALY_TEMPLATE_REVIEW_CONTRACT_DRIFT'; END IF;
     SELECT jsonb_object_agg(r.key,jsonb_build_object('ref',r.value,'svg_utf8',a.metadata->>'svg')) INTO v_assets
     FROM jsonb_each(v_review#>'{contract,handoff,composition,asset_refs}') r
     JOIN visual.source_assets a ON a.id=(r.value->>'asset_id')::bigint
     AND a.source_sha256=r.value->>'sha256'
     AND a.source_sha256=encode(extensions.digest(convert_to(a.metadata->>'svg','UTF8'),'sha256'),'hex');
     IF v_assets IS NULL OR (SELECT count(*) FROM jsonb_object_keys(v_assets))<>5
     THEN RAISE EXCEPTION 'SALY_TEMPLATE_REVIEW_ASSET_BYTES_MISMATCH'; END IF;
     v_review_status:='READY_FOR_REVIEW_ONLY';
   END IF;
   RETURN jsonb_build_object('schema_version','SALY_WORK_PACKET_L2C_V1','business_code','SALY',
     'order_id',v_item.order_id,'order_code',v_item.order_code,'item_id',v_item.item_id,'item_code',v_item.item_code,
     'readiness_code',v_review_status,'blocking_dependencies','[]'::jsonb,'latest_run_state',v_latest_state,
     'input_snapshot',NULL,'review_contract',v_review,'composition_svg_assets',v_assets,
     'native_transport',CASE WHEN v_review_status='READY_FOR_REVIEW_ONLY' THEN
       jsonb_build_object('schema_version','SALY_NATIVE_TRANSPORT_V2','item_id',p_item_id,
         'contract_sha256',v_review->>'contract_sha256',
         'prompt_sha256',v_review#>>'{contract,handoff,prompt_sha256}',
         'payload',jsonb_build_object('prompt',v_review#>>'{contract,handoff,native_prompt}',
          'attachments',v_review#>'{contract,handoff,attachments}'))
       ELSE NULL END,
     'native_execution_authorized',false,'image_generation_allowed',false,
     'next_action',CASE WHEN v_review IS NULL THEN 'COMPLETE_TEMPLATE_REVIEW' ELSE 'REVIEW_EXACT_HANDOFF_NO_RENDER' END);
 END IF;

 -- The L2A compiler rechecks SEALED context, frozen identity/version hashes,
 -- candidate opt-in and source status/SHA on every call. No copy of tokens in code.
 v_context:=saly.creative_item_context_l2a(v_item.item_id);
 IF v_context->>'business_code'<>'SALY'
    OR v_context->>'image_generation_allowed'<>'false'
    OR v_context->>'context_set_id' IS DISTINCT FROM v_item.context_set_id::text
    OR jsonb_typeof(v_context->'tokens')<>'array'
    OR jsonb_array_length(v_context->'tokens')<2
    OR (SELECT count(*) FROM jsonb_array_elements(v_context->'tokens') AS tok(value)
       WHERE tok.value->>'role'='OFFICIAL')<>2
 THEN RAISE EXCEPTION 'SALY_L2C_COMPILED_CONTEXT_INVALID'; END IF;
 IF jsonb_typeof(v_context->'source_refs')<>'array'
    OR jsonb_array_length(v_context->'source_refs')<1
 THEN RAISE EXCEPTION 'SALY_L2C_VERIFIED_SOURCE_REQUIRED'; END IF;
 IF jsonb_typeof(v_item.context_json->'screen_spec')<>'object'
    OR jsonb_typeof(v_item.acceptance_json)<>'object'
    OR v_item.acceptance_json->>'qa_required'<>'true'
 THEN RAISE EXCEPTION 'SALY_L2C_SCREEN_SPEC_OR_QA_MISSING'; END IF;

 -- Matches existing creative_runs input_snapshot fields and success constraints.
 -- This is a proposal for the owning native executor, NOT a run reservation,
 -- rendering receipt, deployment authority or visual approval.
 v_snapshot:=jsonb_build_object(
    'schema_version','SALY_NATIVE_INPUT_SNAPSHOT_L2C_V1',
    'business_code','SALY',
    'order_id',v_item.order_id,
    'item_id',v_item.item_id,
    'item_code',v_item.item_code,
    'design_mode',v_item.design_mode,
    'context_set_id',v_item.context_set_id,
    'identity_versions',v_context->'tokens',
    'source_refs',v_context->'source_refs',
    'screen_spec',v_item.context_json->'screen_spec',
    'acceptance_criteria',v_item.acceptance_json,
    'context_sha256',encode(extensions.digest(
        convert_to(v_context::text,'UTF8'),'sha256'),'hex'),
    'native_execution_authorized',false);

 RETURN jsonb_build_object(
    'schema_version','SALY_WORK_PACKET_L2C_V1',
    'business_code','SALY',
    'order_id',v_item.order_id,'order_code',v_item.order_code,
    'item_id',v_item.item_id,'item_code',v_item.item_code,
    'readiness_code','READY_FOR_NATIVE_HANDOFF',
    'blocking_dependencies','[]'::jsonb,
    'next_attempt_hint',v_attempt+1,
    'idempotency_key_hint','SALY-'||v_item.order_id||'-'||v_item.item_id||
       '-'||(v_attempt+1),
    'latest_run_state',v_latest_state,
    'input_snapshot',v_snapshot,
    'native_execution_authorized',false,
    'image_generation_allowed',false,
    'next_action','GOVERNED_NATIVE_EXECUTOR_AND_WORKER_RECEIPT_REQUIRED');
END $function$
;

REVOKE ALL ON FUNCTION saly.creative_item_work_packet_l2c(bigint) FROM PUBLIC;
REVOKE ALL ON FUNCTION saly.creative_item_work_packet_l2c(bigint) FROM anon,authenticated;
GRANT EXECUTE ON FUNCTION saly.creative_item_work_packet_l2c(bigint) TO postgres,service_role;

CREATE OR REPLACE FUNCTION saly.creative_item_source_guard_l2a()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'pg_catalog', 'saly', 'visual'
AS $function$
DECLARE v_row record; v_source record;
BEGIN
 IF TG_OP<>'INSERT' THEN RAISE EXCEPTION 'CREATIVE_SOURCE_LINK_IMMUTABLE'; END IF;
 SELECT o.design_mode,i.status,o.project_id INTO v_row
 FROM saly.creative_order_items i JOIN saly.creative_orders o ON o.id=i.order_id
 WHERE i.id=NEW.item_id AND i.order_id=NEW.order_id FOR UPDATE OF i;

 IF NOT FOUND OR (
   v_row.status NOT IN ('PENDIENTE','LISTO')
   AND NOT (
     v_row.status='PRODUCIENDO'
     AND EXISTS (
       SELECT 1 FROM saly.creative_queue_claims_v1 qc
       WHERE qc.order_id=NEW.order_id
         AND qc.item_id=NEW.item_id
         AND qc.state='ACTIVE'
         AND qc.lease_until>statement_timestamp()
     )
     AND NOT EXISTS (
       SELECT 1 FROM saly.creative_runs r
       WHERE r.order_id=NEW.order_id
         AND r.item_id=NEW.item_id
         AND r.state IN ('EN_COLA','EJECUTANDO','EXITOSO')
     )
   )
 ) THEN RAISE EXCEPTION 'CREATIVE_SOURCE_ITEM_NOT_ELIGIBLE'; END IF;

 SELECT brand_code,approval_status,independent_sha_verified,source_sha256 INTO v_source
 FROM visual.source_assets WHERE id=NEW.source_asset_id;
 IF NOT FOUND OR v_source.brand_code<>'SALY'
 OR NOT v_source.independent_sha_verified OR v_source.source_sha256 IS NULL
 OR v_source.approval_status NOT IN ('CANDIDATE','APPROVED')
 OR v_row.design_mode<>'EXPLORE'
 OR v_row.project_id<>(SELECT id FROM saly.proyecto WHERE codigo='SALY-001')
 THEN RAISE EXCEPTION 'CREATIVE_SOURCE_NOT_VERIFIED_FOR_SALY_EXPLORE'; END IF;
 NEW.source_sha256:=v_source.source_sha256;
 RETURN NEW;
END $function$
;

REVOKE ALL ON FUNCTION saly.creative_item_source_guard_l2a() FROM PUBLIC;
REVOKE ALL ON FUNCTION saly.creative_item_source_guard_l2a() FROM anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION saly.creative_item_source_guard_l2a() TO postgres;

INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
SELECT
 'SALY-L2A-L2C-RECOVERED-PRODUCIENDO-NOT-HANDOFF-20261129-001',
 'QUEUE_RECOVERY',
 'L2A/L2C rechazaban PRODUCIENDO recuperado aunque el claim nuevo estuviera vigente',
 'La recuperación de lease deja el ítem en PRODUCIENDO por diseño, pero source guard L2A y work packet L2C solo admitían PENDIENTE/LISTO.',
 'Los contratos L2A/L2C no fueron actualizados junto con la recuperación fail-closed de claims vencidos.',
 'RECOVERED_ITEM_CLAIMED_BUT_L2A_L2C_ITEM_NOT_ELIGIBLE',
 'L2A y L2C admiten PRODUCIENDO únicamente con claim ACTIVE vigente para el mismo order/item y sin RUN activo; sin claim siguen fail-closed.',
 'Pedido 11: claim 1 vencido -> claim nuevo ACTIVE -> source link verificado -> packet READY; sin claim ambos guards siguen fail-closed.',
 'HIGH',1,'SALY_ORDER11_NATIVE_20261129','ACTIVO',
 'Readback preflight: order11/item15 PRODUCIENDO, claim1 ACTIVE vencido, 0 RUN; L2C desplegado restringía estado a PENDIENTE/LISTO.',
 'IMPLEMENTATION',
 ARRAY['GPT_NATIVE','PROGRAMADOR'],
 'R5_EROSION_PROCESO',
 'PROCESS_DEPENDENT',
 'Saly Fabrica Digital L2C recovery',
 'TRASPASO_7_ORDER11_20261129'
WHERE NOT EXISTS (
 SELECT 1 FROM transversal.error_knowledge
 WHERE codigo='SALY-L2A-L2C-RECOVERED-PRODUCIENDO-NOT-HANDOFF-20261129-001'
);



-- Owner freeze 29-Nov: persist operational exclusion without mutating orders 12-21.
DO $freeze_cfg$
DECLARE v_latest text;
BEGIN
  SELECT config_value INTO v_latest
  FROM saly.config_global
  WHERE scope='CREATIVE_FACTORY_SALY'
    AND config_key='FROZEN_ORDER_IDS'
    AND value_status='REAL'
    AND valid_from<=clock_timestamp()
  ORDER BY valid_from DESC
  LIMIT 1;

  IF v_latest IS NOT NULL
     AND v_latest IS DISTINCT FROM '[12,13,14,15,16,17,18,19,20,21]'
  THEN RAISE EXCEPTION 'CREATIVE_QUEUE_SALY_FREEZE_CONFIG_CONFLICT'; END IF;

  INSERT INTO saly.config_global
    (scope,config_key,config_value,value_type,value_status,description)
  SELECT
    'CREATIVE_FACTORY_SALY',
    'FROZEN_ORDER_IDS',
    '[12,13,14,15,16,17,18,19,20,21]',
    'JSON',
    'REAL',
    'Freeze operativo del dueño 2026-11-29: pedidos 12-21 no reclamables; no mutar sus filas.'
  WHERE v_latest IS NULL;
END
$freeze_cfg$;

CREATE OR REPLACE FUNCTION saly.creative_queue_claim_by_id_v1(
  p_order_id bigint,
  p_worker_ref text,
  p_lease_seconds integer DEFAULT NULL::integer
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'saly', 'pg_temp'
AS $function$
DECLARE
  v_item record;
  v_active record;
  v_claim record;
  v_now timestamptz;
  v_policy jsonb;
  v_lease_seconds integer;
  v_recovery_item_id bigint;
  v_expired_claim_id bigint;
  v_frozen_orders jsonb;
BEGIN
  IF p_order_id IS NULL OR p_order_id<1 OR length(btrim(coalesce(p_worker_ref,''))) NOT BETWEEN 1 AND 128
  THEN RAISE EXCEPTION 'CREATIVE_QUEUE_BAD_INPUT'; END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended('saly:creative:serial:v1',0));
  v_now := clock_timestamp();

  SELECT config_value::jsonb INTO v_frozen_orders
  FROM saly.config_global
  WHERE scope='CREATIVE_FACTORY_SALY'
    AND config_key='FROZEN_ORDER_IDS'
    AND value_type='JSON'
    AND value_status='REAL'
    AND valid_from<=v_now
  ORDER BY valid_from DESC
  LIMIT 1;

  IF jsonb_typeof(v_frozen_orders) IS DISTINCT FROM 'array'
  THEN RAISE EXCEPTION 'CREATIVE_QUEUE_SALY_FREEZE_CONFIG_MISSING'; END IF;

  IF v_frozen_orders @> jsonb_build_array(p_order_id)
  THEN
    RETURN jsonb_build_object('status','EMPTY','reason','ORDER_FROZEN','order_id',p_order_id);
  END IF;

  v_policy:=saly.creative_execution_policy_v1(v_now);
  v_lease_seconds:=(v_policy->>'LEASE_SECONDS')::integer;
  v_lease_seconds:=coalesce(
    (saly.creative_execution_policy_for_item_v1(v_now,p_order_id,0,1)->>'EXECUTION_WINDOW_SECONDS')::integer,
    v_lease_seconds
  );
  IF p_lease_seconds IS NOT NULL AND p_lease_seconds IS DISTINCT FROM v_lease_seconds
  THEN RAISE EXCEPTION 'CREATIVE_QUEUE_LEASE_POLICY_MISMATCH'; END IF;

  SELECT id,lease_until,item_id INTO v_active
  FROM saly.creative_queue_claims_v1
  WHERE order_id=p_order_id AND state='ACTIVE'
  FOR UPDATE;

  IF FOUND THEN
    IF v_active.lease_until > v_now THEN
      RETURN jsonb_build_object('status','BUSY','claim_id',v_active.id);
    END IF;

    v_recovery_item_id:=v_active.item_id;
    v_expired_claim_id:=v_active.id;

    UPDATE saly.creative_queue_claims_v1
    SET state='EXPIRED',finished_at=v_now,note='LEASE_EXPIRED'
    WHERE id=v_active.id AND order_id=p_order_id AND state='ACTIVE';
  ELSE
    -- Repair a row already stranded by the previous implementation:
    -- only the latest claim for the same item may be reused as recovery evidence.
    SELECT c.id,c.item_id
      INTO v_expired_claim_id,v_recovery_item_id
    FROM saly.creative_queue_claims_v1 c
    JOIN saly.creative_order_items i
      ON i.id=c.item_id AND i.order_id=c.order_id
    WHERE c.order_id=p_order_id
      AND c.state='EXPIRED'
      AND c.note='LEASE_EXPIRED'
      AND i.status='PRODUCIENDO'
      AND NOT EXISTS (
        SELECT 1
        FROM saly.creative_queue_claims_v1 newer
        WHERE newer.item_id=c.item_id AND newer.id>c.id
      )
    ORDER BY c.id DESC
    LIMIT 1
    FOR UPDATE OF c;
  END IF;

  IF EXISTS (
    SELECT 1 FROM saly.creative_runs r
    WHERE r.order_id=p_order_id AND r.state IN ('EN_COLA','EJECUTANDO')
  ) THEN
    RETURN jsonb_build_object('status','RUN_ACTIVE','claim_id',NULL);
  END IF;

  SELECT i.id AS item_id,o.id AS order_id,i.code AS item_code,o.code AS order_code
  INTO v_item
  FROM saly.creative_orders o
  JOIN saly.creative_order_items i ON i.order_id=o.id
  WHERE o.id=p_order_id
    AND o.status IN ('PLANIFICADO','EN_PROCESO')
    AND (
      i.status='LISTO'
      OR (
        i.status='PENDIENTE'
        AND (
          o.project_id=2
          OR EXISTS (
            SELECT 1 FROM saly.proyecto lfp
            WHERE lfp.id=o.project_id AND lfp.codigo='LF'
          )
        )
        AND o.request_kind='APP_SCREEN_SINGLE'
        AND o.scope_json->>'queue_mode'='SERIAL_V1'
      )
      OR (
        i.status='PRODUCIENDO'
        AND v_recovery_item_id IS NOT NULL
        AND i.id=v_recovery_item_id
      )
    )
    AND o.scope_json->>'queue_mode'='SERIAL_V1'
    AND (
      o.request_kind <> 'APP_SCREEN_SINGLE'
      OR saly.creative_order_sequence_dependency_met_v1(o.id)
    )
    AND o.scope_json->>'rendering_authority'='true'
    AND coalesce(o.scope_json->>'review_only','false')='false'
    AND coalesce(o.scope_json->>'render_authorized','true')='true'
    AND NOT EXISTS (
      SELECT 1
      FROM saly.creative_item_dependencies d
      JOIN saly.creative_order_items prereq ON prereq.id=d.depends_on_item_id
      WHERE d.item_id=i.id AND d.order_id=o.id AND prereq.status<>'APROBADO'
    )
    AND NOT EXISTS (
      SELECT 1 FROM saly.creative_runs r
      WHERE r.item_id=i.id AND r.state='EXITOSO'
    )
  ORDER BY o.id,i.ordinal,i.id
  LIMIT 1
  FOR UPDATE OF i SKIP LOCKED;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('status','EMPTY');
  END IF;

  UPDATE saly.creative_orders
  SET status='EN_PROCESO'
  WHERE id=v_item.order_id AND status='PLANIFICADO';

  UPDATE saly.creative_order_items
  SET status='PRODUCIENDO'
  WHERE id=v_item.item_id AND status='PENDIENTE';

  INSERT INTO saly.creative_queue_claims_v1
    (order_id,item_id,worker_ref,state,claimed_at,lease_until)
  VALUES
    (v_item.order_id,v_item.item_id,p_worker_ref,'ACTIVE',v_now,
     v_now+make_interval(secs=>v_lease_seconds))
  RETURNING * INTO v_claim;

  RETURN jsonb_build_object(
    'status','CLAIMED',
    'claim_id',v_claim.id,
    'claim_token',v_claim.claim_token,
    'order_id',v_claim.order_id,
    'item_id',v_claim.item_id,
    'order_code',v_item.order_code,
    'item_code',v_item.item_code,
    'lease_until',v_claim.lease_until,
    'recovered_from_claim_id',v_expired_claim_id
  );
END
$function$;

REVOKE ALL ON FUNCTION saly.creative_queue_claim_by_id_v1(bigint,text,integer) FROM PUBLIC;
REVOKE ALL ON FUNCTION saly.creative_queue_claim_by_id_v1(bigint,text,integer) FROM anon;
REVOKE ALL ON FUNCTION saly.creative_queue_claim_by_id_v1(bigint,text,integer) FROM authenticated;
REVOKE ALL ON FUNCTION saly.creative_queue_claim_by_id_v1(bigint,text,integer) FROM service_role;
GRANT EXECUTE ON FUNCTION saly.creative_queue_claim_by_id_v1(bigint,text,integer) TO postgres;

INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
SELECT
 'SALY-CREATIVE-FROZEN-ORDERS-NOT-MACHINE-GATED-20261129-001',
 'QUEUE_GOVERNANCE',
 'Freeze operativo 12-21 no estaba codificado en claim_by_id',
 'Los pedidos 12-21 estaban declarados congelados por el dueño, pero no tenían filas de secuencia y creative_queue_claim_by_id_v1 podía seleccionarlos por estado PLANIFICADO/PENDIENTE.',
 'La congelación existía como mandato operativo, no como condición machine-readable del claim dirigido.',
 'OWNER_FREEZE_NOT_ENFORCED_BY_QUEUE',
 'Persistir FROZEN_ORDER_IDS en config_global y hacer fail-closed en creative_queue_claim_by_id_v1 antes de cualquier mutación. Probar cada id congelado con status EMPTY/reason ORDER_FROZEN y hashes invariantes.',
 'PG17 y Train: 12-21 devuelven EMPTY/ORDER_FROZEN sin claims/RUNs ni cambios de filas; 11 y 22 quedan fuera del set.',
 'HIGH',1,'SALY_ORDER11_NATIVE_FAILFORWARD_20261129','ACTIVO',
 'Train #4867 run 46317587464 falló PRE-APPLY con SALY11_FROZEN_12_21_PRESTATE_CLAIMABLE; readback mostró 0 filas en creative_order_sequence_v1 para órdenes 12-21.',
 'IMPLEMENTATION',
 ARRAY['GPT_NATIVE','CLAUDE_NATIVE','PROGRAMADOR'],
 'R5_EROSION_PROCESO',
 'PROCESS_DEPENDENT',
 'Saly Fabrica Digital creative queue freeze',
 'TRASPASO_8_ORDER11_FREEZE_20261129'
WHERE NOT EXISTS (
 SELECT 1 FROM transversal.error_knowledge
 WHERE codigo='SALY-CREATIVE-FROZEN-ORDERS-NOT-MACHINE-GATED-20261129-001'
);

INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
SELECT
 'SALY-CREATIVE-WIRE-READBACK-SCHEMA-DRIFT-20261129-001',
 'CONTRACT_DRIFT',
 'Readback de wire exigía business_code no emitido por el contrato real',
 'El wire nativo autorizado devuelve status, order_id, item_id, run_id, claim_id, hashes y autoridad, pero no business_code. La migración #4867 falló al validar una clave no perteneciente al JSON de salida.',
 'La prueba positiva agregó una aserción no derivada del esquema real de creative_native_render_wire_v1.',
 'READBACK_ASSERTS_NON_CONTRACT_FIELD',
 'Antes de validar claves de un JSON gobernado, derivar la lista de campos del cuerpo real de la función o de evidencia ejecutada; validar solo campos contractuales.',
 'Train #4867 run 46318027190: PostgreSQL registró RENDER_WIRE_FROZEN_AUTHORIZED con order_id=11, item_id=15, run_id=16, render_authorized=true y sin business_code; el fallo fue SALY11_WIRE_NOT_AUTHORIZED por esa aserción extra.',
 'MEDIUM',1,'SALY_ORDER11_NATIVE_FAILFORWARD_20261129','ACTIVO',
 'postgres_logs 2026-11-29T22:33:44.247Z: SALY11_WIRE_NOT_AUTHORIZED sobre wire autorizado; PRE-APPLY STOP/no DB apply.',
 'IMPLEMENTATION',
 ARRAY['GPT_NATIVE','PROGRAMADOR'],
 'R5_EROSION_PROCESO',
 'PROCESS_DEPENDENT',
 'Saly Fabrica Digital native wire readback',
 'TRASPASO_8_ORDER11_WIRE_SCHEMA_20261129'
WHERE NOT EXISTS (
 SELECT 1 FROM transversal.error_knowledge
 WHERE codigo='SALY-CREATIVE-WIRE-READBACK-SCHEMA-DRIFT-20261129-001'
);

INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
SELECT
 'SALY-CREATIVE-WIRE-REVIEW-ONLY-EXPLICIT-20261129-001',
 'CONTRACT_DRIFT',
 'Wire nativo exige review_only=false explícito aunque claim use coalesce',
 'creative_queue_claim_by_id_v1 acepta ausencia de review_only mediante coalesce(...,''false''), pero creative_native_render_wire_v1 exige scope_json->review_only IS NOT DISTINCT FROM false::jsonb.',
 'Dos puertas del mismo flujo interpretaron de forma distinta la ausencia de review_only.',
 'CLAIM_ACCEPTS_MISSING_REVIEW_ONLY_BUT_WIRE_REJECTS',
 'Toda orden autorizada para render nativo debe persistir review_only=false explícito antes de admisión/wire; añadir negativo que elimine la clave en subtransacción y exija CREATIVE_RENDER_WIRE_ORDER_AUTHORITY_MISSING.',
 'Pedido 11: scope sin clave -> patch mínimo false -> negativo temporal sin clave rechazado por wire -> positivo sellado autorizado; 12-21 y 23 con hashes invariantes.',
 'HIGH',1,'SALY_ORDER11_NATIVE_FAILFORWARD_20261129','ACTIVO',
 'Train PR #4866 run 46315234543 job 141510530837: ERROR P0001 CREATIVE_RENDER_WIRE_ORDER_AUTHORITY_MISSING. Readback: pedido 11 tenía rendering_authority=true y render_authorized=true, pero review_only ausente.',
 'IMPLEMENTATION',
 ARRAY['GPT_NATIVE','PROGRAMADOR'],
 'R5_EROSION_PROCESO',
 'PROCESS_DEPENDENT',
 'Saly Fabrica Digital native render authority',
 'TRASPASO_8_ORDER11_20261129'
WHERE NOT EXISTS (
 SELECT 1 FROM transversal.error_knowledge
 WHERE codigo='SALY-CREATIVE-WIRE-REVIEW-ONLY-EXPLICIT-20261129-001'
);

INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
SELECT
 'LF-TRAIN-POSTAPPLY-STOP-FAILFORWARD-20261129-001',
 'CI_GOVERNANCE',
 'POST-APPLY STOP obliga fail-forward y no reutilizar versión',
 'El Train puede detener la corrida tras intentar el apply exacto. Aunque la transacción de negocio haga rollback y la versión no figure en producción, la política del Train prohíbe segundo apply/retimestamp de esa versión dentro del mismo PR.',
 'La versión fallida queda consumida para el flujo gobernado del PR y debe sustituirse por una migración mayor nueva.',
 'POST_APPLY_STOP_REUSE_VERSION_RISK',
 'Ante POST-APPLY STOP: cerrar/sustituir el PR fallido, crear migración de versión mayor desde main vigente, revalidar HEAD exacto y entrar nuevamente al Train. Nunca reutilizar ni retimestamp manualmente la versión fallida.',
 'PR #4866: versión 20261129220000 no aplicada en ledger de producción; fail-forward usa 20261129223000 y Train debe aplicar una sola vez.',
 'HIGH',1,'SALY_ORDER11_NATIVE_FAILFORWARD_20261129','ACTIVO',
 'Run 46315234543 / job 141510530837 reportó EXACT_APPLY_FALLBACK_FAILED y POST-APPLY STOP tras P0001 en wire. Max ledger previo 20261129213000.',
 'IMPLEMENTATION',
 ARRAY['GPT_NATIVE','PROGRAMADOR'],
 'R5_EROSION_PROCESO',
 'PROCESS_DEPENDENT',
 'LF Merge Train fail-forward',
 'TRASPASO_8_ORDER11_20261129'
WHERE NOT EXISTS (
 SELECT 1 FROM transversal.error_knowledge
 WHERE codigo='LF-TRAIN-POSTAPPLY-STOP-FAILFORWARD-20261129-001'
);

DO $order11$
DECLARE
 o saly.creative_orders%ROWTYPE;
 i saly.creative_order_items%ROWTYPE;
 src visual.source_assets%ROWTYPE;
 bp jsonb;
 lock_data jsonb;
 packet jsonb;
 vc jsonb;
 snap jsonb;
 cl jsonb;
 prep jsonb;
 rr jsonb;
 w jsonb;
 res jsonb;
 v_run_id bigint;
 v_scope_before jsonb;
 v_scope_after jsonb;
 v_review_was_absent boolean;
 v_frozen_before text;
 v_frozen_after text;
 v_order23_before text;
 v_order23_after text;
 v_negative_rejected boolean:=false;
 v_err text;
 v_order_id bigint;
 v_probe jsonb;
BEGIN
 PERFORM pg_advisory_xact_lock(hashtextextended('saly:creative:serial:v1',0));

 SELECT md5(coalesce(jsonb_agg(
   jsonb_build_object('order',to_jsonb(fo),'item',to_jsonb(fi))
   ORDER BY fo.id
 )::text,'null'))
 INTO v_frozen_before
 FROM saly.creative_orders fo
 JOIN saly.creative_order_items fi ON fi.order_id=fo.id
 WHERE fo.id BETWEEN 12 AND 21;

 IF EXISTS (SELECT 1 FROM saly.creative_queue_claims_v1 WHERE order_id BETWEEN 12 AND 21)
    OR EXISTS (SELECT 1 FROM saly.creative_runs WHERE order_id BETWEEN 12 AND 21)
 THEN RAISE EXCEPTION 'SALY11_FROZEN_12_21_PRESTATE_ACTIVITY'; END IF;

 FOR v_order_id IN 12..21 LOOP
   v_probe:=saly.creative_queue_claim_by_id_v1(v_order_id,'GPT_NEGATIVE_FROZEN_PROBE',NULL);
   IF v_probe->>'status' IS DISTINCT FROM 'EMPTY'
      OR v_probe->>'reason' IS DISTINCT FROM 'ORDER_FROZEN'
   THEN RAISE EXCEPTION 'SALY11_FROZEN_12_21_PRESTATE_CLAIMABLE:%:%',v_order_id,v_probe; END IF;
 END LOOP;

 SELECT md5(jsonb_build_object(
   'order',(SELECT to_jsonb(x) FROM saly.creative_orders x WHERE x.id=23),
   'item',(SELECT to_jsonb(x) FROM saly.creative_order_items x WHERE x.id=27 AND x.order_id=23),
   'claims',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_claims_v1 x WHERE x.order_id=23),'[]'::jsonb),
   'runs',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_runs x WHERE x.order_id=23),'[]'::jsonb),
   'reservations',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_native_dispatch_reservations_v1 x WHERE x.order_id=23),'[]'::jsonb)
 )::text)
 INTO v_order23_before;

 SELECT scope_json, NOT (scope_json ? 'review_only')
 INTO STRICT v_scope_before,v_review_was_absent
 FROM saly.creative_orders
 WHERE id=11 AND project_id=2
   AND code='SALY_SOLICITAR_ADELANTO_01_SOLICITAR_20261124'
 FOR UPDATE;

 IF v_scope_before ? 'review_only' THEN
   IF v_scope_before->'review_only' IS DISTINCT FROM 'false'::jsonb
   THEN RAISE EXCEPTION 'SALY11_REVIEW_ONLY_PRESTATE_NOT_FALSE'; END IF;
 ELSE
   UPDATE saly.creative_orders
   SET scope_json=jsonb_set(scope_json,'{review_only}','false'::jsonb,true)
   WHERE id=11 AND project_id=2
     AND code='SALY_SOLICITAR_ADELANTO_01_SOLICITAR_20261124'
     AND NOT (scope_json ? 'review_only');
   IF NOT FOUND THEN RAISE EXCEPTION 'SALY11_REVIEW_ONLY_PATCH_NOT_APPLIED'; END IF;
 END IF;

 SELECT scope_json INTO STRICT v_scope_after
 FROM saly.creative_orders WHERE id=11;

 IF v_scope_after->'review_only' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'SALY11_REVIEW_ONLY_EXPLICIT_FALSE_MISSING'; END IF;

 IF v_review_was_absent
    AND (v_scope_after - 'review_only') IS DISTINCT FROM v_scope_before
 THEN RAISE EXCEPTION 'SALY11_REVIEW_ONLY_PATCH_CHANGED_OTHER_SCOPE_KEYS'; END IF;


 SELECT * INTO STRICT o FROM saly.creative_orders
 WHERE id=11 AND project_id=2 AND code='SALY_SOLICITAR_ADELANTO_01_SOLICITAR_20261124'
   AND status='EN_PROCESO' AND request_kind='APP_SCREEN_SINGLE'
   AND scope_json->>'queue_mode'='SERIAL_V1'
   AND scope_json->'review_only' IS NOT DISTINCT FROM 'false'::jsonb
   AND scope_json->>'rendering_authority'='true'
   AND scope_json->>'render_authorized'='true'
 FOR UPDATE;

 SELECT * INTO STRICT i FROM saly.creative_order_items
 WHERE id=15 AND order_id=11 AND code='SOLICITAR' AND status='PRODUCIENDO'
 FOR UPDATE;

 IF EXISTS (SELECT 1 FROM saly.creative_runs WHERE order_id=11 OR item_id=15)
 THEN RAISE EXCEPTION 'SALY11_RUN_PRESTATE_NOT_PRISTINE'; END IF;

 IF NOT EXISTS (
   SELECT 1 FROM saly.creative_queue_claims_v1
   WHERE id=1 AND order_id=11 AND item_id=15 AND state='ACTIVE'
     AND lease_until<=clock_timestamp()
 ) THEN RAISE EXCEPTION 'SALY11_EXPIRED_CLAIM1_NOT_FOUND'; END IF;

 IF o.scope_json->>'literal_request' NOT LIKE '%S/ 575.00%'
    OR o.scope_json->>'literal_request' NOT LIKE '%S/ 20 Emergencia%'
    OR o.scope_json->>'literal_request' NOT LIKE '%S/ 299 Recomendado%'
    OR o.scope_json->>'literal_request' NOT LIKE '%S/ 555.10 Máximo%'
    OR o.scope_json->>'literal_request' NOT LIKE '%S/ 300 pagas S/ 9.90%'
    OR o.scope_json->>'literal_request' NOT LIKE '%Comisión + IGV  S/ 9.90%'
    OR o.scope_json->>'literal_request' NOT LIKE '%Disponible restante  S/ 266.10%'
    OR o.scope_json->>'literal_request' NOT LIKE '%boton "Continuar"%'
    OR o.scope_json->>'literal_request' NOT LIKE '%Ver tarifario%'
    OR o.scope_json->>'literal_request' NOT LIKE '%Sin resumen, sin dias, sin fecha%'
 THEN RAISE EXCEPTION 'SALY11_OWNER_LITERAL_DRIFT'; END IF;

 SELECT * INTO STRICT src
 FROM visual.source_assets
 WHERE id=1
   AND asset_code='SALY_HOME_IPHONE16PRO'
   AND source_sha256='3d80592dc94938ea6e4d34727a99a0aec242b43838e2815820b72e87d649d33e'
   AND brand_code='SALY'
   AND approval_status='CANDIDATE'
   AND independent_sha_verified;

 IF NOT EXISTS (
   SELECT 1 FROM saly.brand_assets
   WHERE id=9 AND project_id=2 AND code='logo.primary.transparent'
     AND version_number=1 AND approval_status='APPROVED' AND valid_to IS NULL
     AND sha256='5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995'
 ) THEN RAISE EXCEPTION 'SALY11_OFFICIAL_LOGO_DRIFT'; END IF;

 bp:=jsonb_build_object(
   'schema_version','CREATIVE_VISUAL_BLUEPRINT_V1',
   'brand','SALY',
   'intent','Solicitar adelanto en una sola pantalla iPhone 16 Pro, fintech compacta y legible.',
   'art','Pantalla móvil frontal, composición limpia, profesional y funcional; usar la referencia solo como dirección visual.',
   'hierarchy',jsonb_build_array(
      'Logo oficial + Solicitar adelanto',
      'Disponible: S/ 575.00',
      '¿Cuánto necesitas?',
      'Opciones S/ 20 · S/ 299 Recomendado · S/ 555.10',
      'Ingresa otro monto · S/ 299',
      'Hasta S/ 300 pagas S/ 9.90 de comisión + IGV · Ver tarifario',
      'Comisión + IGV S/ 9.90 · Disponible restante S/ 266.10',
      'Continuar'),
   'layout_lock','iPhone 16 Pro 390x844; márgenes 20 px; tipografía e iconos de escala normal; sin sobredimensionar; CTA primario de 50-54 px.',
   'visual_lock','Componer logo oficial saly.brand_assets id 9, SHA-256 5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995, sin redibujar. CTA exacto #008200 con texto blanco. Identidad #00C853 solo branding/acento.',
   'copy_locked',jsonb_build_object(
      'base','Usar únicamente el literal vigente del pedido 11; sin resumen, días, fecha ni texto adicional.',
      'overrides',jsonb_build_array(
        jsonb_build_object('component','Title','value','Solicitar adelanto'),
        jsonb_build_object('component','Disponible','value','Disponible: S/ 575.00'),
        jsonb_build_object('component','Pregunta','value','¿Cuánto necesitas?'),
        jsonb_build_object('component','Emergencia','value','S/ 20 Emergencia'),
        jsonb_build_object('component','Recomendado','value','S/ 299 Recomendado'),
        jsonb_build_object('component','Maximo','value','S/ 555.10 Máximo'),
        jsonb_build_object('component','OtroMonto','value','Ingresa otro monto · S/ 299'),
        jsonb_build_object('component','Tarifa','value','Hasta S/ 300 pagas S/ 9.90 de comisión + IGV'),
        jsonb_build_object('component','Tarifario','value','Ver tarifario'),
        jsonb_build_object('component','Comision','value','Comisión + IGV  S/ 9.90'),
        jsonb_build_object('component','Restante','value','Disponible restante  S/ 266.10'),
        jsonb_build_object('component','CTA','value','Continuar')
      )),
   'cta','Continuar',
   'output',jsonb_build_object('count',1,'format','PNG','dimensions',jsonb_build_array(390,844)),
   'bindings',jsonb_build_object(
      'CTA fondo','color.action.primary.bg',
      'CTA texto','candidate.saly_ds_v1.color.surface.white',
      'Identidad','color.brand.primary'),
   'reference_sha256',src.source_sha256,
   'restrictions',jsonb_build_array(
      'Una sola imagen PNG 390x844.',
      'No inventar montos ni datos financieros.',
      'S/ 299 Recomendado debe quedar seleccionado con check.',
      'Sin resumen, días, fecha, subtítulo, rayos decorativos, emojis ni texto adicional.',
      'Logo oficial exacto sin redibujar.',
      'CTA #008200; no usar brand #00C853 como CTA.'),
   'guided',jsonb_build_array(
      'Mantener jerarquía clara y densidad fintech compacta.',
      'S/ 299 Recomendado es la selección dominante.',
      'Ver tarifario es enlace secundario, no CTA competidor.'),
   'free','[]'::jsonb
 );

 SELECT jsonb_object_agg(k,bp->k) INTO lock_data
 FROM unnest(ARRAY['cta','output','bindings','hierarchy','copy_locked','layout_lock','visual_lock','restrictions','reference_sha256']) k;
 bp:=bp||jsonb_build_object(
   'design_lock',jsonb_build_object('LOCK',lock_data,'GUIDED',bp->'guided','FREE',bp->'free'));
 bp:=bp||jsonb_build_object(
   'design_lock_sha256',encode(extensions.digest(convert_to((bp->'design_lock')::text,'UTF8'),'sha256'),'hex'),
   'mode','PLAN_ONLY');

 UPDATE saly.creative_order_items
 SET context_json=jsonb_set(context_json,'{screen_spec,visual_blueprint}',bp,true),
     acceptance_json=acceptance_json
       || jsonb_build_object(
          'qa_required',true,
          'visual_rules',jsonb_build_object(
             'scope',o.code,
             'provenance','OWNER_LITERAL_ORDER11_PLUS_APPROVED_SALY_IDENTITY',
             'no_decorative_rays',true,
             'qa_visual_review_required',true,
             'no_unsupported_financial_amounts',true,
             'require_original_source_comparison',true),
          'qa_checklist',jsonb_build_object(
             'literal_copy_exact',true,
             'amounts_exact',true,
             'recommended_s299_selected',true,
             'max_s555_10_visible',true,
             'commission_s9_90_exact',true,
             'remaining_s266_10_exact',true,
             'cta_continuar_exact',true,
             'cta_token_008200',true,
             'logo_official_asset_9',true,
             'tarifario_visible',true,
             'no_summary_days_date',true,
             'one_image',true),
          'design_qa_v1',jsonb_build_object(
             'visual_anchor',true,'single_hero',true,
             'semantic_active_colors_min_2',true,'balanced_space',true,
             'cta_anchored_or_not_applicable',true,'max_3_accents',true))
 WHERE id=15 AND order_id=11 AND status='PRODUCIENDO';

 cl:=saly.creative_queue_claim_by_id_v1(11,'GPT_NATIVE_ORDER11_20261129',NULL);
 IF cl->>'status' IS DISTINCT FROM 'CLAIMED'
    OR cl->>'order_id' IS DISTINCT FROM '11'
    OR cl->>'item_id' IS DISTINCT FROM '15'
    OR cl->>'recovered_from_claim_id' IS DISTINCT FROM '1'
 THEN RAISE EXCEPTION 'SALY11_RECOVERY_CLAIM_FAILED:%',cl; END IF;

 IF NOT EXISTS (
    SELECT 1 FROM saly.creative_queue_claims_v1
    WHERE id=1 AND state='EXPIRED' AND note='LEASE_EXPIRED' AND finished_at IS NOT NULL)
 THEN RAISE EXCEPTION 'SALY11_OLD_CLAIM_HISTORY_DRIFT'; END IF;

 INSERT INTO saly.creative_item_sources(order_id,item_id,source_asset_id,purpose,source_sha256)
 SELECT 11,15,src.id,'VISUAL_REFERENCE',src.source_sha256
 WHERE NOT EXISTS (
   SELECT 1 FROM saly.creative_item_sources WHERE order_id=11 AND item_id=15
 );

 packet:=saly.creative_item_work_packet_l2c(15);
 IF packet->>'readiness_code' IS DISTINCT FROM 'READY_FOR_NATIVE_HANDOFF'
    OR packet#>>'{input_snapshot,source_refs,0,source_sha256}' IS DISTINCT FROM src.source_sha256
 THEN RAISE EXCEPTION 'SALY11_PACKET_NOT_READY:%',packet; END IF;

 vc:=saly.creative_item_visual_contract_l3b(15);
 IF vc#>>'{contract,schema_version}' IS DISTINCT FROM 'SALY_VISUAL_CONTRACT_L3B_V1'
    OR vc#>>'{contract,production_manifest,dispatch_readiness}' IS DISTINCT FROM 'READY_FOR_NATIVE_HANDOFF'
    OR vc#>>'{contract,production_manifest,source_refs,0,source_sha256}' IS DISTINCT FROM src.source_sha256
    OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%S/ 575.00%'
    OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%S/ 299 Recomendado%'
    OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%S/ 555.10 Máximo%'
    OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%S/ 9.90%'
    OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%S/ 266.10%'
    OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%Continuar%'
    OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%#008200%'
    OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995%'
 THEN RAISE EXCEPTION 'SALY11_VISUAL_CONTRACT_NOT_READY'; END IF;

 prep:=saly.creative_skill_prepare_v1(jsonb_build_object(
   'schema_version','CREATIVE_SKILL_PREPARE_REQUEST_V1',
   'mode','AUTONOMOUS',
   'business_code','SALY',
   'project_code','SALY-001',
   'order_code',o.code,
   'item_code',i.code,
   'literal_request',o.scope_json->>'literal_request'));
 IF prep->>'status' IS DISTINCT FROM 'AUTONOMOUS_PREPARED'
 THEN RAISE EXCEPTION 'SALY11_SKILL_PREPARE_FAILED:%',prep; END IF;

 snap:=packet->'input_snapshot'||jsonb_build_object(
   'visual_contract',vc->'contract',
   'visual_contract_sha256',vc->>'contract_sha256');

 rr:=saly.creative_queue_admit_run_v1(
   (cl->>'claim_token')::uuid,1,'SALY-11-15-1',snap);
 v_run_id:=(rr->>'run_id')::bigint;
 IF v_run_id IS NULL OR rr->>'state' IS DISTINCT FROM 'EN_COLA'
 THEN RAISE EXCEPTION 'SALY11_RUN_ADMISSION_FAILED:%',rr; END IF;

 PERFORM saly.creative_queue_advance_run_v1((cl->>'claim_token')::uuid,v_run_id,'EJECUTANDO');

 BEGIN
   UPDATE saly.creative_orders
   SET scope_json=scope_json - 'review_only'
   WHERE id=11 AND scope_json->'review_only' IS NOT DISTINCT FROM 'false'::jsonb;
   IF NOT FOUND THEN RAISE EXCEPTION 'SALY11_NEGATIVE_REVIEW_ONLY_SETUP_FAILED'; END IF;

   PERFORM saly.creative_native_render_wire_v1((cl->>'claim_token')::uuid,v_run_id,'GPT_NATIVE');
   RAISE EXCEPTION 'SALY11_NEGATIVE_REVIEW_ONLY_NOT_REJECTED';
 EXCEPTION WHEN others THEN
   GET STACKED DIAGNOSTICS v_err=MESSAGE_TEXT;
   IF v_err='CREATIVE_RENDER_WIRE_ORDER_AUTHORITY_MISSING' THEN
     v_negative_rejected:=true;
   ELSE
     RAISE EXCEPTION 'SALY11_NEGATIVE_REVIEW_ONLY_WRONG_ERROR:%',v_err;
   END IF;
 END;

 IF NOT v_negative_rejected
 THEN RAISE EXCEPTION 'SALY11_NEGATIVE_REVIEW_ONLY_NOT_PROVEN'; END IF;

 SELECT scope_json INTO STRICT v_scope_after FROM saly.creative_orders WHERE id=11;
 IF v_scope_after->'review_only' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'SALY11_NEGATIVE_SUBTRANSACTION_DID_NOT_RESTORE_SCOPE'; END IF;


 w:=saly.creative_native_render_wire_v1((cl->>'claim_token')::uuid,v_run_id,'GPT_NATIVE');
 IF w->>'status' IS DISTINCT FROM 'RENDER_WIRE_FROZEN_AUTHORIZED'
    OR w->>'order_id' IS DISTINCT FROM '11'
    OR w->>'item_id' IS DISTINCT FROM '15'
    OR w->>'run_id' IS DISTINCT FROM v_run_id::text
    OR w->'render_authorized' IS DISTINCT FROM 'true'::jsonb
    OR w->'native_transmitted' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'SALY11_WIRE_NOT_AUTHORIZED:%',w; END IF;

 res:=saly.creative_queue_native_reserve_dispatch_v1(
   (cl->>'claim_token')::uuid,v_run_id,'GPT_NATIVE',
   w->>'wire_sha256',w->>'wire_sha256','SALY11-15-A1-20261129');

 IF res->>'status' IS DISTINCT FROM 'RESERVED_NOT_DISPATCHED'
    OR res->>'run_id' IS DISTINCT FROM v_run_id::text
    OR res->>'claim_id' IS DISTINCT FROM cl->>'claim_id'
 THEN RAISE EXCEPTION 'SALY11_RESERVATION_FAILED:%',res; END IF;


 SELECT md5(coalesce(jsonb_agg(
   jsonb_build_object('order',to_jsonb(fo),'item',to_jsonb(fi))
   ORDER BY fo.id
 )::text,'null'))
 INTO v_frozen_after
 FROM saly.creative_orders fo
 JOIN saly.creative_order_items fi ON fi.order_id=fo.id
 WHERE fo.id BETWEEN 12 AND 21;

 IF v_frozen_after IS DISTINCT FROM v_frozen_before
 THEN RAISE EXCEPTION 'SALY11_FROZEN_12_21_ROWS_CHANGED'; END IF;

 IF EXISTS (SELECT 1 FROM saly.creative_queue_claims_v1 WHERE order_id BETWEEN 12 AND 21)
    OR EXISTS (SELECT 1 FROM saly.creative_runs WHERE order_id BETWEEN 12 AND 21)
 THEN RAISE EXCEPTION 'SALY11_FROZEN_12_21_ACTIVITY_CREATED'; END IF;

 FOR v_order_id IN 12..21 LOOP
   v_probe:=saly.creative_queue_claim_by_id_v1(v_order_id,'GPT_NEGATIVE_FROZEN_PROBE',NULL);
   IF v_probe->>'status' IS DISTINCT FROM 'EMPTY'
      OR v_probe->>'reason' IS DISTINCT FROM 'ORDER_FROZEN'
   THEN RAISE EXCEPTION 'SALY11_FROZEN_12_21_BECAME_CLAIMABLE:%:%',v_order_id,v_probe; END IF;
 END LOOP;

 SELECT md5(jsonb_build_object(
   'order',(SELECT to_jsonb(x) FROM saly.creative_orders x WHERE x.id=23),
   'item',(SELECT to_jsonb(x) FROM saly.creative_order_items x WHERE x.id=27 AND x.order_id=23),
   'claims',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_claims_v1 x WHERE x.order_id=23),'[]'::jsonb),
   'runs',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_runs x WHERE x.order_id=23),'[]'::jsonb),
   'reservations',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_native_dispatch_reservations_v1 x WHERE x.order_id=23),'[]'::jsonb)
 )::text)
 INTO v_order23_after;

 IF v_order23_after IS DISTINCT FROM v_order23_before
 THEN RAISE EXCEPTION 'SALY11_ORDER23_CHANGED'; END IF;

 IF NOT EXISTS (
   SELECT 1 FROM transversal.error_knowledge
   WHERE codigo='SALY-CREATIVE-WIRE-REVIEW-ONLY-EXPLICIT-20261129-001'
 )
 OR NOT EXISTS (
   SELECT 1 FROM transversal.error_knowledge
   WHERE codigo='SALY-CREATIVE-FROZEN-ORDERS-NOT-MACHINE-GATED-20261129-001'
 )
 OR NOT EXISTS (
   SELECT 1 FROM transversal.error_knowledge
   WHERE codigo='SALY-CREATIVE-WIRE-READBACK-SCHEMA-DRIFT-20261129-001'
 )
 OR NOT EXISTS (
   SELECT 1 FROM transversal.error_knowledge
   WHERE codigo='LF-TRAIN-POSTAPPLY-STOP-FAILFORWARD-20261129-001'
 )
 THEN RAISE EXCEPTION 'SALY11_EKB_READBACK_MISSING'; END IF;

 RAISE NOTICE 'SALY11_NEGATIVE_REVIEW_ONLY|PASS|expected=CREATIVE_RENDER_WIRE_ORDER_AUTHORITY_MISSING';
 RAISE NOTICE 'SALY11_FROZEN_12_21|PASS|row_hash=%|claimable=false|reason=ORDER_FROZEN|claims=0|runs=0',v_frozen_after;
 RAISE NOTICE 'SALY11_ORDER23_INTACT|PASS|state_hash=%',v_order23_after;

 RAISE NOTICE
  'SALY11_NATIVE_ADMIT|PASS|claim=%|run=%|wire_sha=%|contract_sha=%|reservation=%',
  cl->>'claim_id',v_run_id,w->>'wire_sha256',w->>'contract_sha256',res->>'reservation_id';
END
$order11$;

COMMIT;
