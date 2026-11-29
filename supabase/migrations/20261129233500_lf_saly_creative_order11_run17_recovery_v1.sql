-- SALY order 11/item 15: expire stale RUN 17, recover claim 12, admit a fresh governed RUN and freeze native wire.
BEGIN;

INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
SELECT
 'SALY-CREATIVE-RESERVED-RUN-LEASE-EXPIRED-RETRY-20261129-001',
 'QUEUE_RECOVERY',
 'RUN reservado venció antes de transmisión y dejó claim activo vencido',
 'Un RUN EJECUTANDO y su claim quedaron vencidos con reserva RESERVED_NOT_DISPATCHED y sin output_evidence; no puede reutilizarse su fencing token ni su reserva.',
 'La admisión gobernada ocurrió, pero el render real no se completó dentro de la ventana congelada del RUN/claim.',
 'STALE_RUN_PLUS_STALE_CLAIM_PLUS_UNUSED_RESERVATION',
 'Cerrar primero el RUN vencido con creative_run_expire_v1; después recuperar el claim por creative_queue_claim_by_id_v1 y admitir un intento nuevo con snapshot/prompt sellados. Nunca reutilizar token, RUN o reserva vencidos.',
 'Pedido 11: RUN 17 deadline vencido + claim 12 lease vencido + reserva 5 no transmitida -> RUN 17 FALLIDO/LEASE_EXPIRED -> claim 12 EXPIRED/LEASE_EXPIRED -> nuevo claim/RUN/wire con prompt_sha 17c975cc… intacto.',
 'HIGH',1,'SALY_ORDER11_RECOVERY_20261129','ACTIVO',
 'Readback 2026-11-29T23:23Z: RUN 17 EJECUTANDO deadline 22:51:51Z, claim 12 ACTIVE lease 22:51:51Z, output_evidence={}, reservation 5 RESERVED_NOT_DISPATCHED.',
 'IMPLEMENTATION',ARRAY['GPT_NATIVE','PROGRAMADOR'],'R5_EROSION_PROCESO','PROCESS_DEPENDENT',
 'Saly Fabrica Digital runtime','TRASPASO_9_ORDER11_20261129'
WHERE NOT EXISTS (
 SELECT 1 FROM transversal.error_knowledge
 WHERE codigo='SALY-CREATIVE-RESERVED-RUN-LEASE-EXPIRED-RETRY-20261129-001'
);

DO $recover11$
DECLARE
  o saly.creative_orders%ROWTYPE;
  i saly.creative_order_items%ROWTYPE;
  old_run saly.creative_runs%ROWTYPE;
  old_claim saly.creative_queue_claims_v1%ROWTYPE;
  exp jsonb;
  cl jsonb;
  packet jsonb;
  vc jsonb;
  prep jsonb;
  snap jsonb;
  rr jsonb;
  w jsonb;
  res jsonb;
  v_run_id bigint;
  v_frozen_before text;
  v_frozen_after text;
  v_order22_before text;
  v_order22_after text;
  v_order23_before text;
  v_order23_after text;
  v_expected_prompt_sha text := '17c975cc634a04d2db8d08e7be88aa841e9d4f117071a14410ca26b8fca8e4c4';
  v_expected_lock_sha text := 'd8a765a6283fcb43967c0f527560a29916cbc7dd460e013354e03b23f33c62fa';
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('saly:creative:serial:v1',0));

  SELECT md5(coalesce(jsonb_agg(
    jsonb_build_object('order',to_jsonb(fo),'item',to_jsonb(fi)) ORDER BY fo.id
  )::text,'null'))
  INTO v_frozen_before
  FROM saly.creative_orders fo
  JOIN saly.creative_order_items fi ON fi.order_id=fo.id
  WHERE fo.id BETWEEN 12 AND 21;

  SELECT md5(jsonb_build_object(
    'order',(SELECT to_jsonb(x) FROM saly.creative_orders x WHERE x.id=22),
    'item',(SELECT to_jsonb(x) FROM saly.creative_order_items x WHERE x.id=26 AND x.order_id=22),
    'claims',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_claims_v1 x WHERE x.order_id=22),'[]'::jsonb),
    'runs',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_runs x WHERE x.order_id=22),'[]'::jsonb),
    'reservations',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_native_dispatch_reservations_v1 x WHERE x.order_id=22),'[]'::jsonb)
  )::text) INTO v_order22_before;

  SELECT md5(jsonb_build_object(
    'order',(SELECT to_jsonb(x) FROM saly.creative_orders x WHERE x.id=23),
    'item',(SELECT to_jsonb(x) FROM saly.creative_order_items x WHERE x.id=27 AND x.order_id=23),
    'claims',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_claims_v1 x WHERE x.order_id=23),'[]'::jsonb),
    'runs',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_runs x WHERE x.order_id=23),'[]'::jsonb),
    'reservations',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_native_dispatch_reservations_v1 x WHERE x.order_id=23),'[]'::jsonb)
  )::text) INTO v_order23_before;

  SELECT * INTO STRICT o
  FROM saly.creative_orders
  WHERE id=11 AND project_id=2
    AND code='SALY_SOLICITAR_ADELANTO_01_SOLICITAR_20261124'
    AND status='EN_PROCESO'
    AND request_kind='APP_SCREEN_SINGLE'
    AND scope_json->>'queue_mode'='SERIAL_V1'
    AND scope_json->'review_only' IS NOT DISTINCT FROM 'false'::jsonb
    AND scope_json->>'rendering_authority'='true'
    AND scope_json->>'render_authorized'='true'
  FOR UPDATE;

  SELECT * INTO STRICT i
  FROM saly.creative_order_items
  WHERE id=15 AND order_id=11 AND code='SOLICITAR' AND status='PRODUCIENDO'
    AND context_json#>>'{screen_spec,visual_blueprint,design_lock_sha256}'=v_expected_lock_sha
  FOR UPDATE;

  IF NOT EXISTS (
    SELECT 1 FROM saly.brand_assets
    WHERE id=9 AND project_id=2 AND code='logo.primary.transparent'
      AND version_number=1 AND approval_status='APPROVED' AND valid_to IS NULL
      AND sha256='5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995'
  ) THEN RAISE EXCEPTION 'SALY11_RETRY_OFFICIAL_LOGO_DRIFT'; END IF;

  SELECT * INTO STRICT old_run
  FROM saly.creative_runs
  WHERE id=17 AND order_id=11 AND item_id=15 AND attempt_number=1
    AND state='EJECUTANDO'
    AND deadline_at<=clock_timestamp()
    AND output_evidence='{}'::jsonb
    AND queue_claim_id=12
    AND input_snapshot#>>'{visual_contract,production_manifest,prompt_sha256}'=v_expected_prompt_sha
  FOR UPDATE;

  SELECT * INTO STRICT old_claim
  FROM saly.creative_queue_claims_v1
  WHERE id=12 AND order_id=11 AND item_id=15
    AND state='ACTIVE'
    AND lease_until<=clock_timestamp()
    AND worker_ref='GPT_NATIVE_ORDER11_20261129'
  FOR UPDATE;

  IF NOT EXISTS (
    SELECT 1 FROM saly.creative_queue_native_dispatch_reservations_v1
    WHERE id=5 AND run_id=17 AND claim_id=12 AND order_id=11 AND item_id=15
      AND state='RESERVED_NOT_DISPATCHED'
      AND executor_mode='GPT_NATIVE'
      AND prompt_sha256=v_expected_prompt_sha
  ) THEN RAISE EXCEPTION 'SALY11_RETRY_OLD_RESERVATION_DRIFT'; END IF;

  exp:=saly.creative_run_expire_v1(17);
  IF exp->>'status' IS DISTINCT FROM 'EXPIRED_CLOSED'
     OR exp->>'state' IS DISTINCT FROM 'FALLIDO'
     OR exp->>'error_code' IS DISTINCT FROM 'LEASE_EXPIRED'
     OR exp->'changed' IS DISTINCT FROM 'true'::jsonb
  THEN RAISE EXCEPTION 'SALY11_RETRY_RUN_EXPIRE_FAILED:%',exp; END IF;

  cl:=saly.creative_queue_claim_by_id_v1(11,'GPT_NATIVE_ORDER11_RETRY_20261129',NULL);
  IF cl->>'status' IS DISTINCT FROM 'CLAIMED'
     OR cl->>'order_id' IS DISTINCT FROM '11'
     OR cl->>'item_id' IS DISTINCT FROM '15'
     OR cl->>'recovered_from_claim_id' IS DISTINCT FROM '12'
  THEN RAISE EXCEPTION 'SALY11_RETRY_CLAIM_FAILED:%',cl; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM saly.creative_queue_claims_v1
    WHERE id=12 AND state='EXPIRED' AND note='LEASE_EXPIRED' AND finished_at IS NOT NULL
  ) THEN RAISE EXCEPTION 'SALY11_RETRY_OLD_CLAIM_HISTORY_DRIFT'; END IF;

  packet:=saly.creative_item_work_packet_l2c(15);
  IF packet->>'readiness_code' IS DISTINCT FROM 'READY_FOR_NATIVE_HANDOFF'
     OR packet->>'latest_run_state' IS DISTINCT FROM 'FALLIDO'
  THEN RAISE EXCEPTION 'SALY11_RETRY_PACKET_NOT_READY:%',packet; END IF;

  vc:=saly.creative_item_visual_contract_l3b(15);
  IF vc#>>'{contract,schema_version}' IS DISTINCT FROM 'SALY_VISUAL_CONTRACT_L3B_V1'
     OR vc#>>'{contract,production_manifest,dispatch_readiness}' IS DISTINCT FROM 'READY_FOR_NATIVE_HANDOFF'
     OR vc#>>'{contract,production_manifest,prompt_sha256}' IS DISTINCT FROM v_expected_prompt_sha
     OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%Solicitar adelanto%'
     OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%Disponible: S/ 575.00%'
     OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%S/ 299 Recomendado%'
     OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%S/ 555.10 Máximo%'
     OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%#008200%'
     OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995%'
  THEN RAISE EXCEPTION 'SALY11_RETRY_VISUAL_CONTRACT_DRIFT'; END IF;

  prep:=saly.creative_skill_prepare_v1(jsonb_build_object(
    'schema_version','CREATIVE_SKILL_PREPARE_REQUEST_V1',
    'mode','AUTONOMOUS',
    'business_code','SALY',
    'project_code','SALY-001',
    'order_code',o.code,
    'item_code',i.code,
    'literal_request',o.scope_json->>'literal_request'
  ));
  IF prep->>'status' IS DISTINCT FROM 'AUTONOMOUS_PREPARED'
  THEN RAISE EXCEPTION 'SALY11_RETRY_SKILL_PREPARE_FAILED:%',prep; END IF;

  snap:=packet->'input_snapshot'||jsonb_build_object(
    'visual_contract',vc->'contract',
    'visual_contract_sha256',vc->>'contract_sha256'
  );

  rr:=saly.creative_queue_admit_run_v1(
    (cl->>'claim_token')::uuid,2,'SALY-11-15-2',snap
  );
  v_run_id:=(rr->>'run_id')::bigint;
  IF v_run_id IS NULL OR rr->>'state' IS DISTINCT FROM 'EN_COLA'
  THEN RAISE EXCEPTION 'SALY11_RETRY_RUN_ADMISSION_FAILED:%',rr; END IF;

  PERFORM saly.creative_queue_advance_run_v1(
    (cl->>'claim_token')::uuid,v_run_id,'EJECUTANDO'
  );

  w:=saly.creative_native_render_wire_v1(
    (cl->>'claim_token')::uuid,v_run_id,'GPT_NATIVE'
  );
  IF w->>'status' IS DISTINCT FROM 'RENDER_WIRE_FROZEN_AUTHORIZED'
     OR w->>'order_id' IS DISTINCT FROM '11'
     OR w->>'item_id' IS DISTINCT FROM '15'
     OR w->>'run_id' IS DISTINCT FROM v_run_id::text
     OR w->>'prompt_sha256' IS DISTINCT FROM v_expected_prompt_sha
     OR w->'render_authorized' IS DISTINCT FROM 'true'::jsonb
     OR w->'native_transmitted' IS DISTINCT FROM 'false'::jsonb
  THEN RAISE EXCEPTION 'SALY11_RETRY_WIRE_NOT_AUTHORIZED:%',w; END IF;

  res:=saly.creative_queue_native_reserve_dispatch_v1(
    (cl->>'claim_token')::uuid,
    v_run_id,
    'GPT_NATIVE',
    w->>'wire_sha256',
    w->>'wire_sha256',
    'SALY11-15-A2-20261129'
  );
  IF res->>'status' IS DISTINCT FROM 'RESERVED_NOT_DISPATCHED'
     OR res->>'run_id' IS DISTINCT FROM v_run_id::text
     OR res->>'claim_id' IS DISTINCT FROM cl->>'claim_id'
  THEN RAISE EXCEPTION 'SALY11_RETRY_RESERVATION_FAILED:%',res; END IF;

  SELECT md5(coalesce(jsonb_agg(
    jsonb_build_object('order',to_jsonb(fo),'item',to_jsonb(fi)) ORDER BY fo.id
  )::text,'null'))
  INTO v_frozen_after
  FROM saly.creative_orders fo
  JOIN saly.creative_order_items fi ON fi.order_id=fo.id
  WHERE fo.id BETWEEN 12 AND 21;

  SELECT md5(jsonb_build_object(
    'order',(SELECT to_jsonb(x) FROM saly.creative_orders x WHERE x.id=22),
    'item',(SELECT to_jsonb(x) FROM saly.creative_order_items x WHERE x.id=26 AND x.order_id=22),
    'claims',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_claims_v1 x WHERE x.order_id=22),'[]'::jsonb),
    'runs',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_runs x WHERE x.order_id=22),'[]'::jsonb),
    'reservations',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_native_dispatch_reservations_v1 x WHERE x.order_id=22),'[]'::jsonb)
  )::text) INTO v_order22_after;

  SELECT md5(jsonb_build_object(
    'order',(SELECT to_jsonb(x) FROM saly.creative_orders x WHERE x.id=23),
    'item',(SELECT to_jsonb(x) FROM saly.creative_order_items x WHERE x.id=27 AND x.order_id=23),
    'claims',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_claims_v1 x WHERE x.order_id=23),'[]'::jsonb),
    'runs',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_runs x WHERE x.order_id=23),'[]'::jsonb),
    'reservations',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_native_dispatch_reservations_v1 x WHERE x.order_id=23),'[]'::jsonb)
  )::text) INTO v_order23_after;

  IF v_frozen_after IS DISTINCT FROM v_frozen_before
     OR v_order22_after IS DISTINCT FROM v_order22_before
     OR v_order23_after IS DISTINCT FROM v_order23_before
  THEN RAISE EXCEPTION 'SALY11_RETRY_SCOPE_GUARD_FAILED'; END IF;

  IF EXISTS (SELECT 1 FROM saly.creative_queue_claims_v1 WHERE order_id BETWEEN 12 AND 21)
     OR EXISTS (SELECT 1 FROM saly.creative_runs WHERE order_id BETWEEN 12 AND 21)
  THEN RAISE EXCEPTION 'SALY11_RETRY_FROZEN_ACTIVITY_CREATED'; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM transversal.error_knowledge
    WHERE codigo='SALY-CREATIVE-RESERVED-RUN-LEASE-EXPIRED-RETRY-20261129-001'
  ) THEN RAISE EXCEPTION 'SALY11_RETRY_EKB_READBACK_MISSING'; END IF;

  RAISE NOTICE
    'SALY11_RETRY_ADMIT|PASS|old_run=17|old_claim=12|new_claim=%|new_run=%|prompt_sha=%|wire_sha=%|reservation=%',
    cl->>'claim_id',v_run_id,w->>'prompt_sha256',w->>'wire_sha256',res->>'reservation_id';
END
$recover11$;

COMMIT;
