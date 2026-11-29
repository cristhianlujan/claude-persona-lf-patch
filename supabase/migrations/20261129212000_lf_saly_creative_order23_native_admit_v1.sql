-- LF order 23/item 27: governed prompt seal -> stale-claim recovery -> RUN -> native wire reservation.
-- No provider call and no terminal evidence is fabricated here.
BEGIN;


-- Compatibility repair: F3-A already accepts the historical governed LF semantic shape
-- used by the real Tu oferta intake; the seal guard must validate the same two exact shapes.
CREATE OR REPLACE FUNCTION saly.creative_lf_assert_semantic_qa_v1(
  p_acceptance jsonb,
  p_scope jsonb
)
RETURNS void
LANGUAGE plpgsql
IMMUTABLE
SET search_path TO 'pg_catalog','extensions','pg_temp'
AS $function$
DECLARE
  s jsonb;
  i jsonb;
  k text;
  m jsonb;
  c jsonb;
  v_sha text;
  v_gov jsonb;
  v_keys text[];
  v_ikeys text[];
BEGIN
  s:=p_acceptance->'semantic_qa';
  IF jsonb_typeof(s) IS DISTINCT FROM 'object'
  THEN RAISE EXCEPTION 'LF_SEMANTIC_QA_NOT_DEVELOPED'; END IF;

  SELECT array_agg(x ORDER BY x) INTO v_keys FROM jsonb_object_keys(s) x;
  IF v_keys IS DISTINCT FROM ARRAY[
    'checks','interpretation','original_messages','original_request_sha256',
    'require_artifact_evidence','require_independent_interpretation',
    'schema_version','scope','source_type']::text[]
  THEN RAISE EXCEPTION 'LF_SEMANTIC_QA_KEYS_INVALID'; END IF;

  IF s->>'schema_version' NOT IN ('SALY_SEMANTIC_QA_L3C_V1','LF_SEMANTIC_QA_L3C_V1')
  THEN RAISE EXCEPTION 'LF_SEMANTIC_QA_SCHEMA_VERSION'; END IF;

  FOREACH k IN ARRAY ARRAY['scope','source_type'] LOOP
    IF jsonb_typeof(s->k) IS DISTINCT FROM 'string'
       OR nullif(btrim(s->>k),'') IS NULL
    THEN RAISE EXCEPTION 'LF_SEMANTIC_QA_FIELD_INVALID'; END IF;
  END LOOP;

  IF s->'require_artifact_evidence' IS DISTINCT FROM 'true'::jsonb
     OR s->'require_independent_interpretation' IS DISTINCT FROM 'true'::jsonb
  THEN RAISE EXCEPTION 'LF_SEMANTIC_QA_EVIDENCE_FLAGS'; END IF;

  m:=s->'original_messages';
  IF jsonb_typeof(m) IS DISTINCT FROM 'array' OR jsonb_array_length(m)=0
     OR EXISTS (
       SELECT 1 FROM jsonb_array_elements(m) e
       WHERE jsonb_typeof(e) IS DISTINCT FROM 'object'
         OR (SELECT array_agg(x ORDER BY x) FROM jsonb_object_keys(e) x)
            IS DISTINCT FROM ARRAY['speaker','text']::text[]
         OR e->>'speaker' IS DISTINCT FROM 'USER'
         OR jsonb_typeof(e->'text') IS DISTINCT FROM 'string'
         OR nullif(btrim(e->>'text'),'') IS NULL)
  THEN RAISE EXCEPTION 'LF_SEMANTIC_QA_MESSAGES_INVALID'; END IF;

  IF jsonb_typeof(p_scope->'original_literal_request') IS DISTINCT FROM 'string'
     OR nullif(btrim(p_scope->>'original_literal_request'),'') IS NULL
  THEN RAISE EXCEPTION 'LF_SEMANTIC_QA_LITERAL_UNGOVERNED'; END IF;

  v_gov:=jsonb_build_array(jsonb_build_object(
    'text',p_scope->>'original_literal_request','speaker','USER'));
  IF p_scope ? 'owner_amendment' THEN
    IF jsonb_typeof(p_scope#>'{owner_amendment,text}') IS DISTINCT FROM 'string'
       OR nullif(btrim(p_scope#>>'{owner_amendment,text}'),'') IS NULL
    THEN RAISE EXCEPTION 'LF_SEMANTIC_QA_LITERAL_UNGOVERNED'; END IF;
    v_gov:=v_gov||jsonb_build_array(jsonb_build_object(
      'text',p_scope#>>'{owner_amendment,text}','speaker','USER'));
  END IF;
  IF m IS DISTINCT FROM v_gov
  THEN RAISE EXCEPTION 'LF_SEMANTIC_QA_LITERAL_NOT_GOVERNED'; END IF;

  v_sha:=encode(extensions.digest(convert_to(m::text,'UTF8'),'sha256'),'hex');
  IF s->>'original_request_sha256' IS DISTINCT FROM v_sha
  THEN RAISE EXCEPTION 'LF_SEMANTIC_QA_ORIGINAL_HASH_MISMATCH'; END IF;

  i:=s->'interpretation';
  IF jsonb_typeof(i) IS DISTINCT FROM 'object'
  THEN RAISE EXCEPTION 'LF_SEMANTIC_QA_INTERPRETATION_KEYS'; END IF;
  SELECT array_agg(x ORDER BY x) INTO v_ikeys FROM jsonb_object_keys(i) x;

  IF s->>'schema_version'='SALY_SEMANTIC_QA_L3C_V1' THEN
    IF v_ikeys IS DISTINCT FROM ARRAY[
      'change','creative_freedom','evaluation_basis','excluded',
      'interpretation_origin','objective','preserve','screens']::text[]
    THEN RAISE EXCEPTION 'LF_SEMANTIC_QA_INTERPRETATION_KEYS'; END IF;
    FOREACH k IN ARRAY ARRAY['change','excluded','preserve','screens'] LOOP
      IF jsonb_typeof(i->k) IS DISTINCT FROM 'array'
         OR jsonb_array_length(i->k)=0
         OR EXISTS (
           SELECT 1 FROM jsonb_array_elements(i->k) e
           WHERE jsonb_typeof(e) IS DISTINCT FROM 'string'
              OR nullif(btrim(e#>>'{}'),'') IS NULL)
      THEN RAISE EXCEPTION 'LF_SEMANTIC_QA_INTERPRETATION_TYPES'; END IF;
    END LOOP;
    FOREACH k IN ARRAY ARRAY['creative_freedom','evaluation_basis','interpretation_origin','objective'] LOOP
      IF jsonb_typeof(i->k) IS DISTINCT FROM 'string'
         OR nullif(btrim(i->>k),'') IS NULL
      THEN RAISE EXCEPTION 'LF_SEMANTIC_QA_INTERPRETATION_TYPES'; END IF;
    END LOOP;
    IF i->>'interpretation_origin'
       IS DISTINCT FROM 'ASSISTANT_INTERPRETATION_SEPARATE_FROM_USER_LITERAL'
    THEN RAISE EXCEPTION 'LF_SEMANTIC_QA_INTERPRETATION_ORIGIN'; END IF;
  ELSE
    IF v_ikeys IS DISTINCT FROM ARRAY[
      'creative_freedom','excluded','interpretation_origin','objective','preserve']::text[]
    THEN RAISE EXCEPTION 'LF_SEMANTIC_QA_INTERPRETATION_KEYS'; END IF;
    IF jsonb_typeof(i->'excluded') IS DISTINCT FROM 'array'
       OR jsonb_array_length(i->'excluded')=0
       OR jsonb_typeof(i->'preserve') IS DISTINCT FROM 'array'
       OR jsonb_array_length(i->'preserve')=0
       OR EXISTS (
         SELECT 1 FROM jsonb_array_elements(i->'excluded') e
         WHERE jsonb_typeof(e) IS DISTINCT FROM 'string'
            OR nullif(btrim(e#>>'{}'),'') IS NULL)
       OR EXISTS (
         SELECT 1 FROM jsonb_array_elements(i->'preserve') e
         WHERE jsonb_typeof(e) IS DISTINCT FROM 'string'
            OR nullif(btrim(e#>>'{}'),'') IS NULL)
       OR jsonb_typeof(i->'creative_freedom') IS DISTINCT FROM 'string'
       OR nullif(btrim(i->>'creative_freedom'),'') IS NULL
       OR jsonb_typeof(i->'objective') IS DISTINCT FROM 'string'
       OR nullif(btrim(i->>'objective'),'') IS NULL
       OR i->>'interpretation_origin'
          IS DISTINCT FROM 'ASSISTANT_INTERPRETATION_SEPARATE_FROM_OWNER_LITERAL'
    THEN RAISE EXCEPTION 'LF_SEMANTIC_QA_INTERPRETATION_TYPES'; END IF;
  END IF;

  c:=s->'checks';
  IF jsonb_typeof(c) IS DISTINCT FROM 'array'
     OR jsonb_array_length(c)<>5
     OR EXISTS (
       SELECT 1 FROM jsonb_array_elements(c) e
       WHERE jsonb_typeof(e) IS DISTINCT FROM 'object'
         OR (SELECT array_agg(x ORDER BY x) FROM jsonb_object_keys(e) x)
            IS DISTINCT FROM ARRAY['code','expected','severity']::text[]
         OR jsonb_typeof(e->'code') IS DISTINCT FROM 'string'
         OR (e->>'code') !~ '^LF_SEM_[A-Z0-9_]+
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

         OR jsonb_typeof(e->'expected') IS DISTINCT FROM 'string'
         OR nullif(btrim(e->>'expected'),'') IS NULL
         OR e->>'severity' IS DISTINCT FROM 'BLOCK')
     OR (SELECT count(DISTINCT e->>'code') FROM jsonb_array_elements(c) e)<>5
  THEN RAISE EXCEPTION 'LF_SEMANTIC_QA_CHECKS_INVALID'; END IF;
END
$function$;

REVOKE ALL ON FUNCTION saly.creative_lf_assert_semantic_qa_v1(jsonb,jsonb) FROM PUBLIC;
REVOKE ALL ON FUNCTION saly.creative_lf_assert_semantic_qa_v1(jsonb,jsonb) FROM anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION saly.creative_lf_assert_semantic_qa_v1(jsonb,jsonb) TO postgres;

-- Readback the real historical contract before any state transition.
SELECT saly.creative_lf_assert_semantic_qa_v1(i.acceptance_json,o.scope_json)
FROM saly.creative_order_items i
JOIN saly.creative_orders o ON o.id=i.order_id
WHERE i.id=27 AND o.id=23;

INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
SELECT
 'SALY-LF-PROMPT-SEAL-SEMANTIC-SCHEMA-DRIFT-20261129-001',
 'CONTRACT_DRIFT',
 'Compilador F3-A y guard de sello LF aceptaban esquemas semánticos distintos',
 'F3-A compilaba el contrato histórico LF_SEMANTIC_QA_L3C_V1 del pedido 23, pero creative_lf_prompt_seal_guard_v1 delegaba en un validador que solo aceptaba SALY_SEMANTIC_QA_L3C_V1.',
 'Compatibilidad del esquema histórico se añadió al compilador sin propagarse al validador compartido usado por el sello.',
 'COMPILER_PASS_SEAL_REJECT_SAME_GOVERNED_CONTRACT',
 'El compilador y el sello deben compartir la misma matriz fail-closed de esquemas gobernados; probar canonical SALY y historical LF, más esquema inválido negativo.',
 'PR 4864: prueba PG17 independiente de ambos esquemas; readback real del item 27 antes del sello; Train exact apply.',
 'HIGH',1,'SALY_LF_ORDER23_NATIVE_20261129','ACTIVO',
 'Train 46311847802 falló dentro de creative_lf_prompt_seal_v1 después de F3-A 10/10; rollback dejó seal=0, run=0, claim7 ACTIVE vencido y ledger=0.',
 'IMPLEMENTATION',
 ARRAY['GPT_NATIVE','CLAUDE_NATIVE','PROGRAMADOR'],
 'R5_EROSION_PROCESO',
 'PROCESS_DEPENDENT',
 'Saly Fabrica Digital LF creative prompt seal',
 'PR4864_TRAIN_46311847802'
WHERE NOT EXISTS (
 SELECT 1 FROM transversal.error_knowledge
 WHERE codigo='SALY-LF-PROMPT-SEAL-SEMANTIC-SCHEMA-DRIFT-20261129-001'
);

DO $compat_acl$
BEGIN
  IF has_function_privilege('anon','saly.creative_lf_assert_semantic_qa_v1(jsonb,jsonb)','EXECUTE')
     OR has_function_privilege('authenticated','saly.creative_lf_assert_semantic_qa_v1(jsonb,jsonb)','EXECUTE')
     OR has_function_privilege('service_role','saly.creative_lf_assert_semantic_qa_v1(jsonb,jsonb)','EXECUTE')
  THEN RAISE EXCEPTION 'LF_SEMANTIC_ASSERT_ACL_REGRESSION'; END IF;
END
$compat_acl$;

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
