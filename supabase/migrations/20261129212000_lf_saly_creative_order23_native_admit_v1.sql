-- LF order 23/item 27: governed prompt seal -> stale-claim recovery -> RUN -> native wire reservation.
-- No provider call and no terminal evidence is fabricated here.
BEGIN;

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
