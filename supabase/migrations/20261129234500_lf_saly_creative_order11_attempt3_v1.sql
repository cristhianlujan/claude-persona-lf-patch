-- SALY order 11/item 15: recover expired attempt 2 and admit fresh governed attempt 3.
BEGIN;

UPDATE transversal.error_knowledge
SET frecuencia=frecuencia+1,
    ultima_vez=clock_timestamp(),
    updated_at=clock_timestamp(),
    evidencia=coalesce(evidencia,'') || E'\nRecurrencia 2: RUN 18 / claim 13 / reserva 6 vencieron antes de transmisión. Los intentos 1 y 2 quedaron LEASE_EXPIRED con reservas RESERVED_NOT_DISPATCHED; se habilita únicamente intento 3 para pedido 11/ítem 15 bajo esa evidencia.'
WHERE codigo='SALY-CREATIVE-RESERVED-RUN-LEASE-EXPIRED-RETRY-20261129-001';

-- Narrow recovery exception: attempts 1 and 2 consumed MAX_ATTEMPTS without native transmission.
-- Existing order 22 exception remains unchanged; order 11 may use attempt 3 only when both
-- prior attempts are FALLIDO/LEASE_EXPIRED and both dispatch reservations prove not dispatched.
CREATE OR REPLACE FUNCTION saly.creative_execution_policy_for_item_v1(
  p_asof timestamptz, p_order_id bigint, p_item_id bigint, p_attempt integer
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SET search_path TO 'pg_catalog', 'saly', 'pg_temp'
AS $function$
DECLARE v_base jsonb; v_win text;
BEGIN
 v_base:=saly.creative_execution_policy_v1(p_asof);
 IF p_order_id=22 AND p_item_id=26 AND p_attempt IN (3,4)
 THEN RETURN v_base||jsonb_build_object('MAX_ATTEMPTS',p_attempt); END IF;

 IF p_order_id=11 AND p_item_id=15 AND p_attempt=3
    AND (SELECT count(*) FROM saly.creative_runs r
         WHERE r.order_id=11 AND r.item_id=15
           AND r.attempt_number IN (1,2)
           AND r.state='FALLIDO' AND r.error_code='LEASE_EXPIRED')=2
    AND (SELECT count(*)
         FROM saly.creative_queue_native_dispatch_reservations_v1 d
         JOIN saly.creative_runs r ON r.id=d.run_id
         WHERE r.order_id=11 AND r.item_id=15
           AND r.attempt_number IN (1,2)
           AND d.state='RESERVED_NOT_DISPATCHED'
           AND d.executor_mode='GPT_NATIVE')=2
 THEN
   RETURN v_base||jsonb_build_object('MAX_ATTEMPTS',3);
 END IF;

 IF EXISTS (SELECT 1 FROM saly.creative_orders o JOIN saly.proyecto p ON p.id=o.project_id
            WHERE o.id=p_order_id AND p.codigo='LF') THEN
   SELECT config_value INTO v_win FROM saly.config_global
   WHERE scope='CREATIVE_FACTORY_LF' AND config_key='EXECUTION_WINDOW_SECONDS'
     AND value_type='INTEGER' AND value_status='REAL' AND valid_from<=p_asof
   ORDER BY valid_from DESC LIMIT 1;
   IF v_win IS NULL OR v_win !~ '^[1-9][0-9]{0,8}DO $recover11_a3$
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
  v_expected_prompt_sha text := '17c975cc634a04d2db8d08e7be88aa841e9d4f117071a14410ca26b8fca8e4c4';
  v_expected_lock_sha text := 'd8a765a6283fcb43967c0f527560a29916cbc7dd460e013354e03b23f33c62fa';
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('saly:creative:serial:v1',0));

  IF NOT EXISTS (
    SELECT 1 FROM transversal.error_knowledge
    WHERE codigo='SALY-CREATIVE-RESERVED-RUN-LEASE-EXPIRED-RETRY-20261129-001'
      AND frecuencia>=2
  ) THEN RAISE EXCEPTION 'SALY11_A3_EKB_RECURRENCE_NOT_RECORDED'; END IF;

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
  ) THEN RAISE EXCEPTION 'SALY11_A3_OFFICIAL_LOGO_DRIFT'; END IF;

  SELECT * INTO STRICT old_run
  FROM saly.creative_runs
  WHERE id=18 AND order_id=11 AND item_id=15 AND attempt_number=2
    AND state='EJECUTANDO'
    AND deadline_at<=clock_timestamp()
    AND output_evidence='{}'::jsonb
    AND queue_claim_id=13
    AND input_snapshot#>>'{visual_contract,production_manifest,prompt_sha256}'=v_expected_prompt_sha
  FOR UPDATE;

  SELECT * INTO STRICT old_claim
  FROM saly.creative_queue_claims_v1
  WHERE id=13 AND order_id=11 AND item_id=15
    AND state='ACTIVE'
    AND lease_until<=clock_timestamp()
    AND worker_ref='GPT_NATIVE_ORDER11_RETRY_20261129'
  FOR UPDATE;

  IF NOT EXISTS (
    SELECT 1 FROM saly.creative_queue_native_dispatch_reservations_v1
    WHERE id=6 AND run_id=18 AND claim_id=13 AND order_id=11 AND item_id=15
      AND state='RESERVED_NOT_DISPATCHED'
      AND executor_mode='GPT_NATIVE'
      AND prompt_sha256=v_expected_prompt_sha
  ) THEN RAISE EXCEPTION 'SALY11_A3_OLD_RESERVATION_DRIFT'; END IF;

  exp:=saly.creative_run_expire_v1(18);
  IF exp->>'status' IS DISTINCT FROM 'EXPIRED_CLOSED'
     OR exp->>'state' IS DISTINCT FROM 'FALLIDO'
     OR exp->>'error_code' IS DISTINCT FROM 'LEASE_EXPIRED'
  THEN RAISE EXCEPTION 'SALY11_A3_RUN_EXPIRE_FAILED:%',exp; END IF;

  cl:=saly.creative_queue_claim_by_id_v1(11,'GPT_NATIVE_ORDER11_RETRY3_20261129',NULL);
  IF cl->>'status' IS DISTINCT FROM 'CLAIMED'
     OR cl->>'order_id' IS DISTINCT FROM '11'
     OR cl->>'item_id' IS DISTINCT FROM '15'
     OR cl->>'recovered_from_claim_id' IS DISTINCT FROM '13'
  THEN RAISE EXCEPTION 'SALY11_A3_CLAIM_FAILED:%',cl; END IF;

  packet:=saly.creative_item_work_packet_l2c(15);
  IF packet->>'readiness_code' IS DISTINCT FROM 'READY_FOR_NATIVE_HANDOFF'
     OR packet->>'latest_run_state' IS DISTINCT FROM 'FALLIDO'
  THEN RAISE EXCEPTION 'SALY11_A3_PACKET_NOT_READY:%',packet; END IF;

  vc:=saly.creative_item_visual_contract_l3b(15);
  IF vc#>>'{contract,schema_version}' IS DISTINCT FROM 'SALY_VISUAL_CONTRACT_L3B_V1'
     OR vc#>>'{contract,production_manifest,dispatch_readiness}' IS DISTINCT FROM 'READY_FOR_NATIVE_HANDOFF'
     OR vc#>>'{contract,production_manifest,prompt_sha256}' IS DISTINCT FROM v_expected_prompt_sha
     OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%Solicitar adelanto%'
     OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%S/ 299 Recomendado%'
     OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%#008200%'
     OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995%'
  THEN RAISE EXCEPTION 'SALY11_A3_VISUAL_CONTRACT_DRIFT'; END IF;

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
     OR prep->'image_generation_allowed' IS DISTINCT FROM 'true'::jsonb
  THEN RAISE EXCEPTION 'SALY11_A3_SKILL_PREPARE_FAILED:%',prep; END IF;

  snap:=packet->'input_snapshot'||jsonb_build_object(
    'visual_contract',vc->'contract',
    'visual_contract_sha256',vc->>'contract_sha256'
  );

  rr:=saly.creative_queue_admit_run_v1(
    (cl->>'claim_token')::uuid,3,'SALY-11-15-3',snap
  );
  v_run_id:=(rr->>'run_id')::bigint;
  IF v_run_id IS NULL OR rr->>'state' IS DISTINCT FROM 'EN_COLA'
  THEN RAISE EXCEPTION 'SALY11_A3_RUN_ADMISSION_FAILED:%',rr; END IF;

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
  THEN RAISE EXCEPTION 'SALY11_A3_WIRE_NOT_AUTHORIZED:%',w; END IF;

  res:=saly.creative_queue_native_reserve_dispatch_v1(
    (cl->>'claim_token')::uuid,
    v_run_id,
    'GPT_NATIVE',
    w->>'wire_sha256',
    w->>'wire_sha256',
    'SALY11-15-A3-20261129'
  );
  IF res->>'status' IS DISTINCT FROM 'RESERVED_NOT_DISPATCHED'
     OR res->>'run_id' IS DISTINCT FROM v_run_id::text
     OR res->>'claim_id' IS DISTINCT FROM cl->>'claim_id'
  THEN RAISE EXCEPTION 'SALY11_A3_RESERVATION_FAILED:%',res; END IF;

  IF EXISTS (SELECT 1 FROM saly.creative_queue_claims_v1 WHERE order_id BETWEEN 12 AND 21)
     OR EXISTS (SELECT 1 FROM saly.creative_runs WHERE order_id BETWEEN 12 AND 21)
  THEN RAISE EXCEPTION 'SALY11_A3_FROZEN_ACTIVITY_PRESENT'; END IF;

  RAISE NOTICE
    'SALY11_A3_ADMIT|PASS|old_run=18|old_claim=13|new_claim=%|new_run=%|prompt_sha=%|wire_sha=%|reservation=%',
    cl->>'claim_id',v_run_id,w->>'prompt_sha256',w->>'wire_sha256',res->>'reservation_id';
END
$recover11_a3$;

COMMIT;

   THEN RAISE EXCEPTION 'CREATIVE_LF_WINDOW_CONFIG_MISSING'; END IF;
   RETURN v_base||jsonb_build_object('EXECUTION_WINDOW_SECONDS',v_win::integer);
 END IF;
 RETURN v_base;
END
$function$;

DO $recover11_a3$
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
  v_expected_prompt_sha text := '17c975cc634a04d2db8d08e7be88aa841e9d4f117071a14410ca26b8fca8e4c4';
  v_expected_lock_sha text := 'd8a765a6283fcb43967c0f527560a29916cbc7dd460e013354e03b23f33c62fa';
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('saly:creative:serial:v1',0));

  IF NOT EXISTS (
    SELECT 1 FROM transversal.error_knowledge
    WHERE codigo='SALY-CREATIVE-RESERVED-RUN-LEASE-EXPIRED-RETRY-20261129-001'
      AND frecuencia>=2
  ) THEN RAISE EXCEPTION 'SALY11_A3_EKB_RECURRENCE_NOT_RECORDED'; END IF;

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
  ) THEN RAISE EXCEPTION 'SALY11_A3_OFFICIAL_LOGO_DRIFT'; END IF;

  SELECT * INTO STRICT old_run
  FROM saly.creative_runs
  WHERE id=18 AND order_id=11 AND item_id=15 AND attempt_number=2
    AND state='EJECUTANDO'
    AND deadline_at<=clock_timestamp()
    AND output_evidence='{}'::jsonb
    AND queue_claim_id=13
    AND input_snapshot#>>'{visual_contract,production_manifest,prompt_sha256}'=v_expected_prompt_sha
  FOR UPDATE;

  SELECT * INTO STRICT old_claim
  FROM saly.creative_queue_claims_v1
  WHERE id=13 AND order_id=11 AND item_id=15
    AND state='ACTIVE'
    AND lease_until<=clock_timestamp()
    AND worker_ref='GPT_NATIVE_ORDER11_RETRY_20261129'
  FOR UPDATE;

  IF NOT EXISTS (
    SELECT 1 FROM saly.creative_queue_native_dispatch_reservations_v1
    WHERE id=6 AND run_id=18 AND claim_id=13 AND order_id=11 AND item_id=15
      AND state='RESERVED_NOT_DISPATCHED'
      AND executor_mode='GPT_NATIVE'
      AND prompt_sha256=v_expected_prompt_sha
  ) THEN RAISE EXCEPTION 'SALY11_A3_OLD_RESERVATION_DRIFT'; END IF;

  exp:=saly.creative_run_expire_v1(18);
  IF exp->>'status' IS DISTINCT FROM 'EXPIRED_CLOSED'
     OR exp->>'state' IS DISTINCT FROM 'FALLIDO'
     OR exp->>'error_code' IS DISTINCT FROM 'LEASE_EXPIRED'
  THEN RAISE EXCEPTION 'SALY11_A3_RUN_EXPIRE_FAILED:%',exp; END IF;

  cl:=saly.creative_queue_claim_by_id_v1(11,'GPT_NATIVE_ORDER11_RETRY3_20261129',NULL);
  IF cl->>'status' IS DISTINCT FROM 'CLAIMED'
     OR cl->>'order_id' IS DISTINCT FROM '11'
     OR cl->>'item_id' IS DISTINCT FROM '15'
     OR cl->>'recovered_from_claim_id' IS DISTINCT FROM '13'
  THEN RAISE EXCEPTION 'SALY11_A3_CLAIM_FAILED:%',cl; END IF;

  packet:=saly.creative_item_work_packet_l2c(15);
  IF packet->>'readiness_code' IS DISTINCT FROM 'READY_FOR_NATIVE_HANDOFF'
     OR packet->>'latest_run_state' IS DISTINCT FROM 'FALLIDO'
  THEN RAISE EXCEPTION 'SALY11_A3_PACKET_NOT_READY:%',packet; END IF;

  vc:=saly.creative_item_visual_contract_l3b(15);
  IF vc#>>'{contract,schema_version}' IS DISTINCT FROM 'SALY_VISUAL_CONTRACT_L3B_V1'
     OR vc#>>'{contract,production_manifest,dispatch_readiness}' IS DISTINCT FROM 'READY_FOR_NATIVE_HANDOFF'
     OR vc#>>'{contract,production_manifest,prompt_sha256}' IS DISTINCT FROM v_expected_prompt_sha
     OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%Solicitar adelanto%'
     OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%S/ 299 Recomendado%'
     OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%#008200%'
     OR vc#>>'{contract,production_manifest,prompt_utf8}' NOT LIKE '%5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995%'
  THEN RAISE EXCEPTION 'SALY11_A3_VISUAL_CONTRACT_DRIFT'; END IF;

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
     OR prep->'image_generation_allowed' IS DISTINCT FROM 'true'::jsonb
  THEN RAISE EXCEPTION 'SALY11_A3_SKILL_PREPARE_FAILED:%',prep; END IF;

  snap:=packet->'input_snapshot'||jsonb_build_object(
    'visual_contract',vc->'contract',
    'visual_contract_sha256',vc->>'contract_sha256'
  );

  rr:=saly.creative_queue_admit_run_v1(
    (cl->>'claim_token')::uuid,3,'SALY-11-15-3',snap
  );
  v_run_id:=(rr->>'run_id')::bigint;
  IF v_run_id IS NULL OR rr->>'state' IS DISTINCT FROM 'EN_COLA'
  THEN RAISE EXCEPTION 'SALY11_A3_RUN_ADMISSION_FAILED:%',rr; END IF;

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
  THEN RAISE EXCEPTION 'SALY11_A3_WIRE_NOT_AUTHORIZED:%',w; END IF;

  res:=saly.creative_queue_native_reserve_dispatch_v1(
    (cl->>'claim_token')::uuid,
    v_run_id,
    'GPT_NATIVE',
    w->>'wire_sha256',
    w->>'wire_sha256',
    'SALY11-15-A3-20261129'
  );
  IF res->>'status' IS DISTINCT FROM 'RESERVED_NOT_DISPATCHED'
     OR res->>'run_id' IS DISTINCT FROM v_run_id::text
     OR res->>'claim_id' IS DISTINCT FROM cl->>'claim_id'
  THEN RAISE EXCEPTION 'SALY11_A3_RESERVATION_FAILED:%',res; END IF;

  IF EXISTS (SELECT 1 FROM saly.creative_queue_claims_v1 WHERE order_id BETWEEN 12 AND 21)
     OR EXISTS (SELECT 1 FROM saly.creative_runs WHERE order_id BETWEEN 12 AND 21)
  THEN RAISE EXCEPTION 'SALY11_A3_FROZEN_ACTIVITY_PRESENT'; END IF;

  RAISE NOTICE
    'SALY11_A3_ADMIT|PASS|old_run=18|old_claim=13|new_claim=%|new_run=%|prompt_sha=%|wire_sha=%|reservation=%',
    cl->>'claim_id',v_run_id,w->>'prompt_sha256',w->>'wire_sha256',res->>'reservation_id';
END
$recover11_a3$;

COMMIT;
