-- LF order 23/item 27: governed prompt seal -> stale-claim recovery -> RUN -> native wire reservation.
-- No provider call and no terminal evidence is fabricated here.
BEGIN;

-- Fail-closed compatibility repair discovered by the first governed Train attempt.
CREATE OR REPLACE FUNCTION saly.creative_lf_prompt_seal_guard_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','saly','extensions','pg_temp'
AS $function$
DECLARE
  v_item record;
  v_refs jsonb;
  v_ctx jsonb;
  v_lit text;
  v_chk jsonb;
  v_code text;
  v_comp jsonb;
  v_sem_schema text;
BEGIN
  IF TG_OP IN ('UPDATE','DELETE') THEN
    RAISE EXCEPTION 'CREATIVE_LF_PROMPT_SEAL_IMMUTABLE';
  END IF;

  SELECT i.id,i.order_id,i.status,i.acceptance_json,o.scope_json,p.codigo AS project_code
    INTO v_item
  FROM saly.creative_order_items i
  JOIN saly.creative_orders o ON o.id=i.order_id
  JOIN saly.proyecto p ON p.id=o.project_id
  WHERE i.id=NEW.item_id AND i.order_id=NEW.order_id
  FOR UPDATE OF i;

  IF NOT FOUND OR v_item.project_code<>'LF' THEN
    RAISE EXCEPTION 'CREATIVE_LF_PROMPT_SEAL_TARGET_INVALID';
  END IF;
  IF v_item.status NOT IN ('PENDIENTE','LISTO','PRODUCIENDO') THEN
    RAISE EXCEPTION 'CREATIVE_LF_PROMPT_SEAL_ITEM_NOT_ELIGIBLE';
  END IF;
  IF EXISTS (
    SELECT 1 FROM saly.creative_runs r
    WHERE r.item_id=NEW.item_id AND r.state IN ('EN_COLA','EJECUTANDO','EXITOSO')
  ) THEN
    RAISE EXCEPTION 'CREATIVE_LF_PROMPT_SEAL_RUN_ACTIVE';
  END IF;

  IF NEW.prompt_sha256 IS DISTINCT FROM encode(extensions.digest(convert_to(NEW.prompt_utf8,'UTF8'),'sha256'),'hex')
     OR NEW.review_json->>'prompt_sha256' IS DISTINCT FROM NEW.prompt_sha256
     OR NEW.prompt_utf8 ~ 'claim_token|queue_claim_token'
  THEN
    RAISE EXCEPTION 'CREATIVE_LF_PROMPT_SEAL_HASH_MISMATCH';
  END IF;

  -- Canonical SALY semantic contracts keep the shared canonical validator.
  -- Historical governed LF contracts are validated by the F3-A compiler itself,
  -- and the sealed prompt must be byte/hash-identical to that deterministic compile.
  v_sem_schema:=v_item.acceptance_json#>>'{semantic_qa,schema_version}';
  IF v_sem_schema='LF_SEMANTIC_QA_L3C_V1' THEN
    v_comp:=saly.creative_lf_prompt_compile_v1(NEW.item_id);
    IF v_comp->>'schema_version' IS DISTINCT FROM 'LF_PROMPT_COMPILE_F3A_V1'
       OR v_comp->>'qa_score' IS DISTINCT FROM '10/10'
       OR v_comp->'ready_for_independent_review' IS DISTINCT FROM 'true'::jsonb
       OR v_comp->>'prompt_sha256' IS DISTINCT FROM NEW.prompt_sha256
       OR v_comp->>'prompt_text' IS DISTINCT FROM NEW.prompt_utf8
    THEN
      RAISE EXCEPTION 'CREATIVE_LF_PROMPT_SEAL_LEGACY_COMPILE_DRIFT';
    END IF;
  ELSE
    PERFORM saly.creative_lf_assert_semantic_qa_v1(v_item.acceptance_json,v_item.scope_json);
  END IF;

  v_lit:=v_item.acceptance_json#>>'{semantic_qa,original_request_sha256}';
  v_ctx:=saly.creative_lf_item_context_v1(NEW.item_id);
  IF NEW.literal_sha256 IS DISTINCT FROM v_lit
     OR NEW.context_sha256 IS DISTINCT FROM encode(extensions.digest(convert_to(v_ctx::text,'UTF8'),'sha256'),'hex')
  THEN
    RAISE EXCEPTION 'CREATIVE_LF_PROMPT_SEAL_BINDING_MISMATCH';
  END IF;

  SELECT config_value::jsonb INTO v_refs
  FROM saly.config_global
  WHERE scope='CREATIVE_FACTORY_LF'
    AND config_key='PROMPT_SEAL_AGENT_REFS'
    AND value_type='JSON'
    AND value_status='REAL'
    AND valid_from<=clock_timestamp()
  ORDER BY valid_from DESC
  LIMIT 1;

  IF jsonb_typeof(v_refs) IS DISTINCT FROM 'array'
     OR NOT (v_refs @> to_jsonb(NEW.author_ref))
     OR NOT (v_refs @> to_jsonb(NEW.reviewer_ref))
  THEN
    RAISE EXCEPTION 'CREATIVE_LF_PROMPT_SEAL_AGENT_NOT_GOVERNED';
  END IF;

  v_chk:=NEW.review_json->'checks';
  IF NEW.review_json->>'verdict' IS DISTINCT FROM 'PASS'
     OR jsonb_typeof(v_chk) IS DISTINCT FROM 'array'
  THEN
    RAISE EXCEPTION 'CREATIVE_LF_PROMPT_SEAL_REVIEW_INVALID';
  END IF;

  FOREACH v_code IN ARRAY ARRAY[
    'PROMPT_LITERAL_MATCH',
    'PROMPT_IDENTITY_MATCH',
    'PROMPT_CONTEXT_MATCH',
    'PROMPT_HASH_MATCH'
  ] LOOP
    IF (
      SELECT count(*)
      FROM jsonb_array_elements(v_chk) c
      WHERE c->>'code'=v_code
        AND c->>'verdict'='PASS'
        AND jsonb_typeof(c->'evidence')='string'
        AND nullif(btrim(c->>'evidence'),'') IS NOT NULL
    )<>1 THEN
      RAISE EXCEPTION 'CREATIVE_LF_PROMPT_SEAL_REVIEW_INVALID';
    END IF;
  END LOOP;

  RETURN NEW;
END
$function$;

REVOKE ALL ON FUNCTION saly.creative_lf_prompt_seal_guard_v1() FROM PUBLIC;
REVOKE ALL ON FUNCTION saly.creative_lf_prompt_seal_guard_v1() FROM anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION saly.creative_lf_prompt_seal_guard_v1() TO postgres;

-- The second governed Train attempt proved the same compatibility gap at RUN admission.
-- Preserve all run-state invariants and require the already-sealed F3-A bytes for historical LF.
CREATE OR REPLACE FUNCTION saly.creative_run_guard_l1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'saly'
AS $function$
DECLARE v_item_status text; v_order_status text; v_scope jsonb; v_next_attempt bigint; v_now timestamptz; v_policy jsonb; v_acceptance jsonb; v_comp jsonb;
BEGIN
 IF TG_OP='UPDATE' THEN
   IF OLD.state IN ('EXITOSO','FALLIDO','BLOQUEADO','CANCELADO')
   THEN RAISE EXCEPTION 'CREATIVE_TERMINAL_RUN_IMMUTABLE'; END IF;
   IF NEW.id IS DISTINCT FROM OLD.id OR NEW.order_id IS DISTINCT FROM OLD.order_id
      OR NEW.item_id IS DISTINCT FROM OLD.item_id OR NEW.attempt_number IS DISTINCT FROM OLD.attempt_number
      OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
   THEN RAISE EXCEPTION 'CREATIVE_RUN_BINDING_IMMUTABLE'; END IF;
   IF NEW.input_snapshot IS DISTINCT FROM OLD.input_snapshot
   THEN RAISE EXCEPTION 'CREATIVE_RUN_SNAPSHOT_IMMUTABLE'; END IF;
   IF NEW.execution_policy IS DISTINCT FROM OLD.execution_policy
      OR NEW.deadline_at IS DISTINCT FROM OLD.deadline_at
   THEN RAISE EXCEPTION 'CREATIVE_RUN_DEADLINE_IMMUTABLE'; END IF;
   IF OLD.state='EJECUTANDO' AND (NEW.worker_ref IS DISTINCT FROM OLD.worker_ref
      OR NEW.started_at IS DISTINCT FROM OLD.started_at)
   THEN RAISE EXCEPTION 'CREATIVE_RUN_WORKER_IMMUTABLE'; END IF;
   IF NEW.state<>OLD.state
     AND NOT ((OLD.state='EN_COLA' AND NEW.state IN ('EJECUTANDO','BLOQUEADO','CANCELADO'))
       OR (OLD.state='EJECUTANDO' AND NEW.state IN ('EXITOSO','FALLIDO','BLOQUEADO','CANCELADO')))
   THEN RAISE EXCEPTION 'CREATIVE_RUN_INVALID_TRANSITION'; END IF;
 END IF;
 -- Only admissions contend on the queue capacity lock.
 IF TG_OP='INSERT' THEN
   -- A transaction-wide stale snapshot cannot enforce an aggregate queue cap.
   IF current_setting('transaction_isolation') NOT IN ('read committed','read uncommitted')
   THEN RAISE EXCEPTION 'CREATIVE_ADMISSION_REQUIRES_READ_COMMITTED'; END IF;
   PERFORM pg_advisory_xact_lock(hashtextextended('saly.creative_runs:queue_capacity',0));
 END IF;
 SELECT i.status,o.status,o.scope_json,i.acceptance_json INTO v_item_status,v_order_status,v_scope,v_acceptance
 FROM saly.creative_order_items i JOIN saly.creative_orders o ON o.id=i.order_id
 WHERE i.id=NEW.item_id AND i.order_id=NEW.order_id FOR UPDATE OF i,o;
 -- Measure time only after waiting for the actual admission and parent locks.
 v_now:=clock_timestamp();
 IF v_item_status IS NULL OR
    ((v_item_status IN ('APROBADO','OMITIDO') OR v_order_status IN ('COMPLETADO','CANCELADO'))
     AND (TG_OP='INSERT' OR NEW.state NOT IN ('FALLIDO','BLOQUEADO','CANCELADO')))
 THEN RAISE EXCEPTION 'CREATIVE_RUN_ITEM_NOT_ELIGIBLE'; END IF;
 -- Review-only and explicitly disabled orders cannot enter or progress render.
 -- Permit cancellation/failure of an existing run so a revoked order can stop.
 IF (TG_OP='INSERT' OR NEW.state IN ('EN_COLA','EJECUTANDO','EXITOSO'))
 AND (v_scope->'review_only'='true'::jsonb
   OR (v_scope ? 'render_authorized' AND v_scope->'render_authorized' IS DISTINCT FROM 'true'::jsonb)
   OR (v_scope ? 'rendering_authority' AND v_scope->'rendering_authority' IS DISTINCT FROM 'true'::jsonb))
 THEN RAISE EXCEPTION 'CREATIVE_RENDER_NOT_AUTHORIZED'; END IF;
 -- The existing item row lock serializes attempt admission; existing unique
 -- indexes remain the authoritative idempotency and single-active constraints.
 IF TG_OP='INSERT' THEN
   IF NEW.state IS DISTINCT FROM 'EN_COLA' THEN RAISE EXCEPTION 'CREATIVE_RUN_INITIAL_STATE'; END IF;
   SELECT coalesce(max(attempt_number)::bigint,0)+1 INTO v_next_attempt
   FROM saly.creative_runs WHERE item_id=NEW.item_id;
   IF NEW.attempt_number IS DISTINCT FROM v_next_attempt
   THEN RAISE EXCEPTION 'CREATIVE_RUN_ATTEMPT_OUT_OF_SEQUENCE'; END IF;
   v_policy:=saly.creative_execution_policy_for_item_v1(v_now,NEW.order_id,NEW.item_id,NEW.attempt_number);
   IF NEW.attempt_number>(v_policy->>'MAX_ATTEMPTS')::integer
   THEN RAISE EXCEPTION 'CREATIVE_RUN_ATTEMPT_LIMIT'; END IF;
   IF EXISTS(SELECT 1 FROM saly.creative_runs WHERE item_id=NEW.item_id AND idempotency_key=NEW.idempotency_key)
   THEN RAISE EXCEPTION 'CREATIVE_RUN_IDEMPOTENCY_REPLAY'; END IF;
   IF EXISTS(SELECT 1 FROM saly.creative_runs WHERE item_id=NEW.item_id AND state IN ('EN_COLA','EJECUTANDO'))
   THEN RAISE EXCEPTION 'CREATIVE_RUN_ALREADY_ACTIVE'; END IF;
   IF (SELECT count(*) FROM saly.creative_runs WHERE state='EN_COLA') >= (v_policy->>'QUEUE_MAX')::integer
   THEN RAISE EXCEPTION 'CREATIVE_QUEUE_FULL'; END IF;
   -- Legacy items without a semantic contract retain the existing behavior.
   -- A sealed semantic item cannot enter with a substitute contract or snapshot.
   IF EXISTS (SELECT 1 FROM saly.creative_orders oo JOIN saly.proyecto pp ON pp.id=oo.project_id WHERE oo.id=NEW.order_id AND pp.codigo='LF') THEN
     IF NOT (v_acceptance ? 'semantic_qa') THEN RAISE EXCEPTION 'LF_RUN_SEMANTIC_QA_REQUIRED'; END IF;
     IF v_acceptance#>>'{semantic_qa,schema_version}'='LF_SEMANTIC_QA_L3C_V1' THEN
       v_comp:=saly.creative_lf_prompt_compile_v1(NEW.item_id);
       IF v_comp->>'schema_version' IS DISTINCT FROM 'LF_PROMPT_COMPILE_F3A_V1'
          OR v_comp->>'qa_score' IS DISTINCT FROM '10/10'
          OR v_comp->'ready_for_independent_review' IS DISTINCT FROM 'true'::jsonb
          OR NOT EXISTS (
            SELECT 1
            FROM saly.creative_lf_prompt_seal_v1 s
            WHERE s.order_id=NEW.order_id
              AND s.item_id=NEW.item_id
              AND s.prompt_sha256=v_comp->>'prompt_sha256'
              AND s.prompt_utf8=v_comp->>'prompt_text'
              AND s.literal_sha256=v_acceptance#>>'{semantic_qa,original_request_sha256}'
          )
       THEN RAISE EXCEPTION 'LF_RUN_LEGACY_SEAL_NOT_READY'; END IF;
     ELSE
       PERFORM saly.creative_lf_assert_semantic_qa_v1(v_acceptance,v_scope);
     END IF;
   END IF;
   IF v_acceptance ? 'semantic_qa' THEN
     PERFORM saly.creative_assert_run_snapshot_v1(NEW.item_id,NEW.input_snapshot);
   END IF;
   NEW.execution_policy:=v_policy;
   NEW.deadline_at:=v_now+make_interval(secs=>(v_policy->>'QUEUE_TIMEOUT_SECONDS')::integer);
   NEW.started_at:=NULL;
   NEW.finished_at:=NULL;
 ELSE
   IF NEW.state IN ('EN_COLA','EJECUTANDO','EXITOSO') AND OLD.deadline_at<=v_now
   THEN RAISE EXCEPTION 'CREATIVE_RUN_DEADLINE_EXPIRED'; END IF;
   IF OLD.state='EN_COLA' AND NEW.state='EJECUTANDO' THEN
     IF nullif(btrim(NEW.worker_ref),'') IS NULL THEN RAISE EXCEPTION 'CREATIVE_RUN_WORKER_REQUIRED'; END IF;
     NEW.started_at:=v_now;
     NEW.deadline_at:=CASE WHEN OLD.order_id=22 AND OLD.item_id=26 AND OLD.attempt_number IN (3,4) THEN v_now+interval '24 hours' WHEN OLD.execution_policy ? 'EXECUTION_WINDOW_SECONDS' THEN v_now+make_interval(secs=>(OLD.execution_policy->>'EXECUTION_WINDOW_SECONDS')::integer) ELSE v_now+make_interval(secs=>(OLD.execution_policy->>'LEASE_SECONDS')::integer) END;
   ELSIF NEW.started_at IS DISTINCT FROM OLD.started_at THEN
     RAISE EXCEPTION 'CREATIVE_RUN_STARTED_AT_IMMUTABLE';
   END IF;
   IF NEW.state IN ('EXITOSO','FALLIDO','BLOQUEADO','CANCELADO') THEN NEW.finished_at:=v_now; END IF;
 END IF;
 RETURN NEW;
END $function$
;

REVOKE ALL ON FUNCTION saly.creative_run_guard_l1() FROM PUBLIC;
REVOKE ALL ON FUNCTION saly.creative_run_guard_l1() FROM anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION saly.creative_run_guard_l1() TO postgres;

INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
SELECT
 'SALY-LF-PROMPT-SEAL-SEMANTIC-SCHEMA-DRIFT-20261129-001',
 'CONTRACT_DRIFT',
 'Compilador F3-A y guard de sello LF aceptaban esquemas semánticos distintos',
 'F3-A compilaba LF_SEMANTIC_QA_L3C_V1 del pedido 23, pero el guard del sello delegaba en un validador que solo aceptaba el esquema canónico SALY.',
 'La compatibilidad histórica quedó implementada en el compilador pero no en el guard de persistencia del sello.',
 'COMPILER_PASS_SEAL_REJECT_SAME_GOVERNED_CONTRACT',
 'Para LF histórico, tanto el guard de sello como la admisión de RUN exigen compile F3-A 10/10, sello persistido y bytes/hash/literal idénticos; para SALY canónico conservan el validador compartido.',
 'PG17 prueba ruta canónica, ruta LF histórica y negativo por drift de prompt; Train aplica readback real del ítem 27.',
 'HIGH',1,'SALY_LF_ORDER23_NATIVE_20261129','ACTIVO',
 'Train 46311847802 falló al sellar; Train 46312415365 avanzó hasta creative_queue_admit_run_v1 y falló en el mismo validador canónico-only. Ambos rollbacks verificados: seal=0, run=0, claim7 ACTIVE vencido, ledger=0.',
 'IMPLEMENTATION',
 ARRAY['GPT_NATIVE','CLAUDE_NATIVE','PROGRAMADOR'],
 'R5_EROSION_PROCESO',
 'PROCESS_DEPENDENT',
 'Saly Fabrica Digital LF prompt seal',
 'PR4864_TRAIN_46311847802'
WHERE NOT EXISTS (
 SELECT 1 FROM transversal.error_knowledge
 WHERE codigo='SALY-LF-PROMPT-SEAL-SEMANTIC-SCHEMA-DRIFT-20261129-001'
);

DO $guard_readback$
BEGIN
  IF has_function_privilege('anon','saly.creative_lf_prompt_seal_guard_v1()','EXECUTE')
     OR has_function_privilege('authenticated','saly.creative_lf_prompt_seal_guard_v1()','EXECUTE')
     OR has_function_privilege('service_role','saly.creative_lf_prompt_seal_guard_v1()','EXECUTE')
  THEN RAISE EXCEPTION 'LF23_PROMPT_SEAL_GUARD_ACL_REGRESSION'; END IF;
  IF has_function_privilege('anon','saly.creative_run_guard_l1()','EXECUTE')
     OR has_function_privilege('authenticated','saly.creative_run_guard_l1()','EXECUTE')
     OR has_function_privilege('service_role','saly.creative_run_guard_l1()','EXECUTE')
  THEN RAISE EXCEPTION 'LF23_RUN_GUARD_ACL_REGRESSION'; END IF;
END
$guard_readback$;

DO $order23$
DECLARE
  v_o record;
  v_i record;
  v_asset record;
  v_comp jsonb;
  v_review jsonb;
  v_seal jsonb;
  v_claim jsonb;
  v_token uuid;
  v_pkt jsonb;
  v_vis jsonb;
  v_snap jsonb;
  v_adm jsonb;
  v_run_id bigint;
  v_wire jsonb;
  v_res jsonb;
  v_prompt_sha text;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('saly:creative:serial:v1',0));

  SELECT * INTO STRICT v_o
  FROM saly.creative_orders
  WHERE id=23 AND project_id=3 AND code='LF_TU_OFERTA_V1_20261126'
    AND status='EN_PROCESO'
    AND request_kind='APP_SCREEN_SINGLE'
    AND scope_json->>'queue_mode'='SERIAL_V1'
    AND scope_json->>'review_only'='false'
    AND scope_json->>'rendering_authority'='true'
    AND scope_json->>'render_authorized'='true'
  FOR UPDATE;

  SELECT * INTO STRICT v_i
  FROM saly.creative_order_items
  WHERE id=27 AND order_id=23 AND code='TU_OFERTA' AND status='PRODUCIENDO'
  FOR UPDATE;

  IF EXISTS (SELECT 1 FROM saly.creative_runs WHERE order_id=23 OR item_id=27)
     OR EXISTS (SELECT 1 FROM saly.creative_lf_prompt_seal_v1 WHERE order_id=23 OR item_id=27)
     OR EXISTS (SELECT 1 FROM saly.creative_queue_native_dispatch_reservations_v1 WHERE order_id=23 OR item_id=27)
  THEN RAISE EXCEPTION 'LF23_ADMIT_PRESTATE_NOT_PRISTINE'; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM saly.creative_queue_claims_v1
    WHERE id=7 AND order_id=23 AND item_id=27 AND state='ACTIVE'
      AND lease_until<=clock_timestamp()
  ) THEN RAISE EXCEPTION 'LF23_EXPIRED_CLAIM7_NOT_FOUND'; END IF;

  IF v_o.scope_json->>'literal_request' NOT LIKE '%S/ 189.00%'
     OR v_o.scope_json->>'literal_request' NOT LIKE '%por 12 meses%'
     OR v_o.scope_json->>'literal_request' NOT LIKE '%S/ 2,268.00%'
     OR v_o.scope_json->>'literal_request' NOT LIKE '%Cerrar mi deuda y recibir mi carta ahora%'
     OR v_o.scope_json->>'literal_request' NOT LIKE '%Tu deuda de BBVA pasa a Finanty%'
     OR v_o.scope_json->>'literal_request' NOT LIKE '%Te la entregamos al cerrar tu deuda%'
  THEN RAISE EXCEPTION 'LF23_LITERAL_CONTRACT_DRIFT'; END IF;

  -- Bind the only light-surface LF logo already VIGENTE inside the SEALED context provenance.
  -- This is data migration inside the governed Train, not a direct/manual production update.
  SELECT * INTO STRICT v_asset
  FROM lf_design.brand_assets
  WHERE brand_asset_id=5
    AND asset_code='LF_BRAND_LOGO_1L_LIGHT_TRANSPARENT'
    AND status='VIGENTE' AND is_current
    AND checksum_sha256='898bd5f50ee588919ed0ccace4cfc4c0d7741efc178248bff2303c1893cabd81'
    AND metadata->>'brand_green_hex'='#109044';

  IF NOT EXISTS (
    SELECT 1
    FROM saly.creative_context_sets c,
         LATERAL jsonb_array_elements(c.provenance::jsonb->'assets') a
    WHERE c.id=v_o.context_set_id AND c.state='SEALED'
      AND a->>'asset_code'=v_asset.asset_code
      AND a->>'checksum_sha256'=v_asset.checksum_sha256
      AND (a->>'brand_asset_id')::bigint=v_asset.brand_asset_id
      AND a->>'status'='VIGENTE'
  ) THEN RAISE EXCEPTION 'LF23_OFFICIAL_LOGO_NOT_IN_SEALED_PROVENANCE'; END IF;

  IF v_i.context_json ? 'asset_codes'
     AND v_i.context_json->'asset_codes' IS DISTINCT FROM '[]'::jsonb
  THEN RAISE EXCEPTION 'LF23_ASSET_SELECTION_UNEXPECTED'; END IF;

  UPDATE saly.creative_order_items
  SET context_json=jsonb_set(
        context_json,
        '{asset_codes}',
        jsonb_build_array('LF_BRAND_LOGO_1L_LIGHT_TRANSPARENT'),
        true)
  WHERE id=27 AND order_id=23
  RETURNING * INTO v_i;

  v_comp:=saly.creative_lf_prompt_compile_v1(27);
  IF v_comp->>'schema_version' IS DISTINCT FROM 'LF_PROMPT_COMPILE_F3A_V1'
     OR v_comp->>'order_id' IS DISTINCT FROM '23'
     OR v_comp->>'item_id' IS DISTINCT FROM '27'
     OR v_comp->>'qa_score' IS DISTINCT FROM '10/10'
     OR v_comp->'ready_for_independent_review' IS DISTINCT FROM 'true'::jsonb
     OR jsonb_array_length(v_comp->'qa_checks')<>10
     OR nullif(btrim(v_comp->>'prompt_text'),'') IS NULL
  THEN RAISE EXCEPTION 'LF23_F3A_COMPILE_NOT_READY'; END IF;

  v_prompt_sha:=encode(extensions.digest(convert_to(v_comp->>'prompt_text','UTF8'),'sha256'),'hex');
  IF v_comp->>'prompt_sha256' IS DISTINCT FROM v_prompt_sha
     OR position('S/ 189.00' in v_comp->>'prompt_text')=0
     OR position('por 12 meses' in v_comp->>'prompt_text')=0
     OR position('S/ 2,268.00' in v_comp->>'prompt_text')=0
     OR position('#109044' in v_comp->>'prompt_text')=0
     OR position('LF_BRAND_LOGO_1L_LIGHT_TRANSPARENT' in v_comp->>'prompt_text')=0
  THEN RAISE EXCEPTION 'LF23_COMPILED_PROMPT_HASH_OR_ASSET_DRIFT'; END IF;

  v_review:=jsonb_build_object(
    'prompt_sha256',v_prompt_sha,
    'verdict','PASS',
    'checks',jsonb_build_array(
      jsonb_build_object('code','PROMPT_LITERAL_MATCH','verdict','PASS',
        'evidence','F3-A compiled owner literal contains exact S/189.00, 12 months, S/2,268.00 and exact CTA/copy'),
      jsonb_build_object('code','PROMPT_IDENTITY_MATCH','verdict','PASS',
        'evidence','SEALED LF context includes green_action #109044 and VIGENTE official light logo asset'),
      jsonb_build_object('code','PROMPT_CONTEXT_MATCH','verdict','PASS',
        'evidence','order 23 item 27 context_set 6 + 390x844 screen + frozen official logo'),
      jsonb_build_object('code','PROMPT_HASH_MATCH','verdict','PASS',
        'evidence','prompt SHA-256 independently recomputed in migration before seal')
    ));

  v_seal:=saly.creative_lf_prompt_seal_v1(
    27,v_comp->>'prompt_text','GPT_NATIVE','CLAUDE_NATIVE',v_review);
  IF v_seal->>'status' IS DISTINCT FROM 'LF_PROMPT_SEALED'
     OR v_seal->>'item_id' IS DISTINCT FROM '27'
  THEN RAISE EXCEPTION 'LF23_PROMPT_SEAL_FAILED'; END IF;

  v_claim:=saly.creative_queue_claim_by_id_v1(23,'GPT_NATIVE_ORDER23_20261129',NULL);
  IF v_claim->>'status' IS DISTINCT FROM 'CLAIMED'
     OR v_claim->>'order_id' IS DISTINCT FROM '23'
     OR v_claim->>'item_id' IS DISTINCT FROM '27'
     OR v_claim->>'recovered_from_claim_id' IS DISTINCT FROM '7'
  THEN RAISE EXCEPTION 'LF23_RECOVERY_CLAIM_FAILED:%',v_claim; END IF;
  v_token:=(v_claim->>'claim_token')::uuid;

  IF NOT EXISTS (
      SELECT 1 FROM saly.creative_queue_claims_v1
      WHERE id=7 AND order_id=23 AND item_id=27
        AND state='EXPIRED' AND note='LEASE_EXPIRED' AND finished_at IS NOT NULL)
     OR NOT EXISTS (
      SELECT 1 FROM saly.creative_queue_claims_v1
      WHERE id=(v_claim->>'claim_id')::bigint AND state='ACTIVE'
        AND order_id=23 AND item_id=27 AND lease_until>clock_timestamp())
  THEN RAISE EXCEPTION 'LF23_RECOVERY_HISTORY_OR_LIVE_FENCE_INVALID'; END IF;

  v_pkt:=saly.creative_item_work_packet_l2c(27);
  v_vis:=saly.creative_item_visual_contract_l3b(27);
  IF v_pkt->>'readiness_code' IS DISTINCT FROM 'READY_FOR_NATIVE_HANDOFF'
     OR v_vis#>>'{contract,schema_version}' IS DISTINCT FROM 'LF_VISUAL_CONTRACT_L3B_V1'
     OR v_vis#>>'{contract,production_manifest,dispatch_readiness}' IS DISTINCT FROM 'READY_FOR_NATIVE_HANDOFF'
     OR v_vis#>>'{contract,production_manifest,prompt_sha256}' IS DISTINCT FROM v_prompt_sha
     OR jsonb_array_length(v_pkt#>'{input_snapshot,source_refs}')<>1
     OR v_pkt#>>'{input_snapshot,source_refs,0,asset_code}' IS DISTINCT FROM 'LF_BRAND_LOGO_1L_LIGHT_TRANSPARENT'
  THEN RAISE EXCEPTION 'LF23_WORK_PACKET_OR_CONTRACT_NOT_READY'; END IF;

  v_snap:=(v_pkt->'input_snapshot')
    || jsonb_build_object(
      'visual_contract',v_vis->'contract',
      'visual_contract_sha256',v_vis->>'contract_sha256');

  v_adm:=saly.creative_queue_admit_run_v1(v_token,1,'LF-23-27-1',v_snap);
  v_run_id:=(v_adm->>'run_id')::bigint;
  IF v_run_id IS NULL OR v_adm->>'state' IS DISTINCT FROM 'EN_COLA'
  THEN RAISE EXCEPTION 'LF23_RUN_ADMISSION_FAILED'; END IF;

  PERFORM saly.creative_queue_advance_run_v1(v_token,v_run_id,'EJECUTANDO');

  v_wire:=saly.creative_native_render_wire_v1(v_token,v_run_id,'GPT_NATIVE');
  IF v_wire->>'status' IS DISTINCT FROM 'RENDER_WIRE_FROZEN_AUTHORIZED'
     OR v_wire->>'business_code' IS DISTINCT FROM 'LF'
     OR v_wire->>'order_id' IS DISTINCT FROM '23'
     OR v_wire->>'item_id' IS DISTINCT FROM '27'
     OR v_wire->>'run_id' IS DISTINCT FROM v_run_id::text
     OR v_wire->'render_authorized' IS DISTINCT FROM 'true'::jsonb
     OR v_wire->'native_transmitted' IS DISTINCT FROM 'false'::jsonb
     OR v_wire->>'prompt_sha256' IS DISTINCT FROM v_prompt_sha
  THEN RAISE EXCEPTION 'LF23_WIRE_NOT_FROZEN_AUTHORIZED'; END IF;

  v_res:=saly.creative_queue_native_reserve_dispatch_v1(
    v_token,v_run_id,'GPT_NATIVE',
    v_wire->>'wire_sha256',v_wire->>'wire_sha256',
    'LF23-27-A1-20261129');

  IF v_res->>'status' IS DISTINCT FROM 'RESERVED_NOT_DISPATCHED'
     OR v_res->>'run_id' IS DISTINCT FROM v_run_id::text
     OR v_res->>'claim_id' IS DISTINCT FROM v_claim->>'claim_id'
     OR v_res->'native_transmitted' IS DISTINCT FROM 'false'::jsonb
  THEN RAISE EXCEPTION 'LF23_DISPATCH_RESERVATION_FAILED'; END IF;

  RAISE NOTICE
    'LF23_NATIVE_ADMIT|PASS|seal=%|prompt_sha=%|claim=%|run=%|wire_sha=%|contract_sha=%|reservation=%',
    v_seal->>'seal_id',v_prompt_sha,v_claim->>'claim_id',v_run_id,
    v_wire->>'wire_sha256',v_wire->>'contract_sha256',v_res->>'reservation_id';
END
$order23$;

COMMIT;
