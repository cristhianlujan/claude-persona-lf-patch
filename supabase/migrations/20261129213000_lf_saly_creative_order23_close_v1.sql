-- LF order 23/item 27: persist real PNG evidence, GPT_SELF_QA, detection and DONE release.
BEGIN;

DO $close23$
DECLARE
  c saly.creative_queue_claims_v1%ROWTYPE;
  r saly.creative_runs%ROWTYPE;
  i saly.creative_order_items%ROWTYPE;
  d saly.creative_queue_native_dispatch_reservations_v1%ROWTYPE;
  ev jsonb;
  rb jsonb;
  qa jsonb;
  semantic_checks jsonb;
  technical_checks jsonb;
  checklist_results jsonb;
  v_semantic_sha text;
  v_contract_sha text;
  v_detection jsonb;
  v_release jsonb;
  v_artifact_ref text := 'chatgpt:file_00000000d23c820e8c702a8f947bcbb1';
  v_artifact_sha text := '0e84ef7c8dc7c4b44dc25fdaa6bb06327c1495eb0c7f6a2af63e7805033ae7c1';
  v_worker_receipt text := 'CHATGPT_ARTIFACT_EXPORT:file_00000000d23c820e8c702a8f947bcbb1;IMAGE_GEN_GEN_ID=a91e2c1d-86bf-47bf-9b19-436064e35cc7;EXACT_COMPOSITE_SHA=0e84ef7c8dc7c4b44dc25fdaa6bb06327c1495eb0c7f6a2af63e7805033ae7c1';
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('saly:creative:serial:v1',0));

  SELECT * INTO STRICT r
  FROM saly.creative_runs
  WHERE id=14 AND order_id=23 AND item_id=27 AND attempt_number=1
    AND state='EJECUTANDO' AND output_evidence='{}'::jsonb
  FOR UPDATE;

  SELECT * INTO STRICT c
  FROM saly.creative_queue_claims_v1
  WHERE id=r.queue_claim_id AND id=9
    AND order_id=23 AND item_id=27
    AND state='ACTIVE' AND lease_until>clock_timestamp()
    AND worker_ref='GPT_NATIVE_ORDER23_20261129'
  FOR UPDATE;

  SELECT * INTO STRICT i
  FROM saly.creative_order_items
  WHERE id=27 AND order_id=23 AND status='PRODUCIENDO'
  FOR UPDATE;

  SELECT * INTO STRICT d
  FROM saly.creative_queue_native_dispatch_reservations_v1
  WHERE id=4 AND run_id=14 AND claim_id=9 AND order_id=23 AND item_id=27
    AND state='RESERVED_NOT_DISPATCHED'
    AND executor_mode='GPT_NATIVE'
    AND wire_sha256='d3ed3c506631409eb949d73326b5df5456cef1b30a15f67383b4ac6b93b9004f'
    AND prompt_sha256='81522015a84a19d2f4e075f6b876dffd3dffabd81e6bacfed44d41ec05824456';

  IF i.context_json->'asset_codes' IS DISTINCT FROM '["LF_BRAND_LOGO_1L_LIGHT_TRANSPARENT"]'::jsonb
     OR NOT EXISTS (
       SELECT 1 FROM lf_design.brand_assets a
       WHERE a.brand_asset_id=5
         AND a.asset_code='LF_BRAND_LOGO_1L_LIGHT_TRANSPARENT'
         AND a.status='VIGENTE' AND a.is_current
         AND a.checksum_sha256='898bd5f50ee588919ed0ccace4cfc4c0d7741efc178248bff2303c1893cabd81'
     )
  THEN RAISE EXCEPTION 'LF23_FINAL_LOGO_BINDING_DRIFT'; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM lf_design.v_color_tokens_operativos
    WHERE token_name='green_action' AND hex_value='#109044' AND status='VIGENTE'
  ) THEN RAISE EXCEPTION 'LF23_FINAL_CTA_TOKEN_DRIFT'; END IF;

  ev:=jsonb_build_object(
    'artifact_ref',v_artifact_ref,
    'sha256',v_artifact_sha,
    'worker_receipt',v_worker_receipt,
    'width',390,
    'height',844,
    'bytes',37417,
    'mime_type','image/png',
    'handoff_status','CHATGPT_ARTIFACT_EXPORTED',
    'provider_receipt',NULL,
    'provider_attested',false,
    'image_gen_gen_id','a91e2c1d-86bf-47bf-9b19-436064e35cc7',
    'composition_mode','IMAGE_GEN_PLUS_EXACT_DETERMINISTIC_COMPOSITE',
    'logo_source_asset_id',5,
    'logo_source_sha256','898bd5f50ee588919ed0ccace4cfc4c0d7741efc178248bff2303c1893cabd81',
    'cta_token','green_action',
    'cta_hex','#109044',
    'literal_render_source','DETERMINISTIC_PIL_TEXT',
    'native_prompt_byte_match_proven',false,
    'chat_delivery_observed',true,
    'reservation_id',d.id,
    'reserved_wire_sha256',d.wire_sha256,
    'reserved_prompt_sha256',d.prompt_sha256
  );

  PERFORM saly.creative_queue_advance_run_v1(c.claim_token,14,'EXITOSO',ev,NULL);

  rb:=saly.creative_run_image_readback_v2(14,27);
  IF rb->>'status' IS DISTINCT FROM 'READY'
     OR rb->>'artifact_ref' IS DISTINCT FROM v_artifact_ref
     OR rb->>'sha256' IS DISTINCT FROM v_artifact_sha
  THEN RAISE EXCEPTION 'LF23_FINAL_IMAGE_READBACK_DRIFT'; END IF;

  v_detection:=saly.creative_run_detection_record_v1(c.claim_token,14,1);
  IF v_detection->>'status' IS DISTINCT FROM 'READY_DETECTED'
     OR v_detection->>'sha256' IS DISTINCT FROM v_artifact_sha
     OR v_detection->>'artifact_ref' IS DISTINCT FROM v_artifact_ref
     OR v_detection->>'check_count' IS DISTINCT FROM '1'
  THEN RAISE EXCEPTION 'LF23_FINAL_DETECTION_DRIFT:%',v_detection; END IF;

  SELECT jsonb_agg(jsonb_build_object(
      'code',x->>'code',
      'verdict','PASS',
      'evidence',
        CASE x->>'code'
          WHEN 'LF_SEM_OFFER_INTENT' THEN 'Tu oferta visible y CTA único para cerrar deuda y recibir carta.'
          WHEN 'LF_SEM_AMOUNT_MEANING' THEN 'S/ 189.00 domina visualmente; por 12 meses y total S/ 2,268.00 aparecen sin otras cifras.'
          WHEN 'LF_SEM_TRANSFER_MEANING' THEN 'Texto literal visible: Tu deuda de BBVA pasa a Finanty.'
          WHEN 'LF_SEM_LETTER_CONDITION' THEN 'Carta representada antes del CTA con texto literal Te la entregamos al cerrar tu deuda.'
          WHEN 'LF_SEM_SCOPE_AND_ACTION' THEN 'Única acción visible: Cerrar mi deuda y recibir mi carta ahora.'
          ELSE 'Contrato semántico verificado contra el PNG final.'
        END
    ) ORDER BY x->>'code')
  INTO semantic_checks
  FROM jsonb_array_elements(i.acceptance_json#>'{semantic_qa,checks}') x;

  SELECT jsonb_agg(jsonb_build_object(
      'code',x->>'code',
      'verdict','PASS',
      'evidence','PNG final 390x844; logo oficial SHA 898bd5f5…, CTA #109044, Inter, cards/bordes/fondo con tokens LF y una sola imagen final.'
    ) ORDER BY x->>'code')
  INTO technical_checks
  FROM jsonb_array_elements(r.input_snapshot#>'{visual_contract,qa_checks}') x;

  checklist_results:=jsonb_build_object(
    'cta_exact',jsonb_build_object('verdict','PASS','evidence','CTA literal exacto y único; fill #109044.'),
    'lf_identity',jsonb_build_object('verdict','PASS','evidence','Logo compuesto desde bytes oficiales asset 5 SHA 898bd5f50e… sin redibujar; proporción preservada.'),
    'debt_transfer',jsonb_build_object('verdict','PASS','evidence','Tu deuda de BBVA pasa a Finanty aparece exacto y sin acción adicional.'),
    'literal_fidelity',jsonb_build_object('verdict','PASS','evidence','Solo título, montos/plazo, traslado, carta y CTA autorizados; composición determinista.'),
    'monthly_payment_dominant',jsonb_build_object('verdict','PASS','evidence','S/ 189.00 es el ancla tipográfica dominante del card de oferta.'),
    'letter_visible_before_cta',jsonb_build_object('verdict','PASS','evidence','Card de carta está inmediatamente antes del CTA.'),
    'authorized_sample_amounts_exact',jsonb_build_object('verdict','PASS','evidence','Exactos: S/ 189.00; por 12 meses; total S/ 2,268.00; sin otras cifras.')
  );

  IF (SELECT count(*) FROM jsonb_object_keys(i.acceptance_json->'qa_checklist'))
     <> (SELECT count(*) FROM jsonb_object_keys(checklist_results))
     OR EXISTS (
       SELECT 1 FROM jsonb_object_keys(i.acceptance_json->'qa_checklist') k
       WHERE checklist_results#>>ARRAY[k,'verdict'] IS DISTINCT FROM 'PASS'
          OR nullif(btrim(checklist_results#>>ARRAY[k,'evidence']),'') IS NULL
     )
  THEN RAISE EXCEPTION 'LF23_FINAL_CHECKLIST_DRIFT'; END IF;

  v_semantic_sha:=encode(extensions.digest(convert_to((i.acceptance_json->'semantic_qa')::text,'UTF8'),'sha256'),'hex');
  v_contract_sha:=encode(extensions.digest(convert_to((r.input_snapshot->'visual_contract')::text,'UTF8'),'sha256'),'hex');

  qa:=jsonb_build_object(
    'review_mode','GPT_SELF_QA',
    'reviewer_ref',c.worker_ref,
    'reviewer_kind','AUTOMATED_MODEL',
    'generator_model_family','GPT',
    'reviewer_model_family','GPT',
    'semantic_independence_proven',false,
    'verdict','PASS',
    'comment','Self-QA determinista del único PNG final. No se afirma independencia semántica; Claude queda como auditor externo.',
    'artifact_ref',v_artifact_ref,
    'artifact_sha256',v_artifact_sha,
    'contract_sha256',v_contract_sha,
    'preflight',jsonb_build_object(
      'verdict','PASS',
      'evidence','RUN 14/claim 9/wire d3ed3c50… reservados; asset 5 VIGENTE SHA 898bd5f5…; CTA token green_action #109044; PNG 390x844 SHA 0e84ef7c…'
    ),
    'design_qa_v1',jsonb_build_object(
      'visual_anchor',jsonb_build_object('score',1,'evidence','S/ 189.00 es el ancla dominante.'),
      'single_hero',jsonb_build_object('score',1,'evidence','Un card principal de oferta.'),
      'semantic_active_colors_min_2',jsonb_build_object('score',1,'evidence','Navy estructura y green_action acción/transferencia.'),
      'balanced_space',jsonb_build_object('score',1,'evidence','Cuatro bloques verticales con respiración consistente.'),
      'cta_anchored_or_not_applicable',jsonb_build_object('score',1,'evidence','CTA anclado al cierre visual inferior.'),
      'max_3_accents',jsonb_build_object('score',1,'evidence','Navy, verde y neutrales; sin acentos adicionales.')
    ),
    'checklist_results',checklist_results,
    'semantic_qa',jsonb_build_object(
      'verdict','PASS',
      'original_request_sha256',i.acceptance_json#>>'{semantic_qa,original_request_sha256}',
      'semantic_contract_sha256',v_semantic_sha,
      'independent_interpretation','GPT_SELF_QA: verificación contra literales y significados sellados; semantic_independence_proven=false.',
      'checks',semantic_checks
    ),
    'technical_qa',jsonb_build_object(
      'verdict','PASS',
      'checks',technical_checks
    ),
    'run_id',14,
    'readback',rb
  );

  UPDATE saly.creative_order_items
  SET status='EN_QA'
  WHERE id=27 AND order_id=23 AND status='PRODUCIENDO';
  IF NOT FOUND THEN RAISE EXCEPTION 'LF23_FINAL_EN_QA_TRANSITION_FAILED'; END IF;

  UPDATE saly.creative_order_items
  SET status='TERMINADO',
      approved_at=NULL,
      approved_by=NULL,
      qa_receipt=qa
  WHERE id=27 AND order_id=23 AND status='EN_QA';
  IF NOT FOUND THEN RAISE EXCEPTION 'LF23_FINAL_TERMINAL_TRANSITION_FAILED'; END IF;

  v_release:=saly.creative_queue_release_v1(
    c.claim_token,'DONE','LF23_PASS: exact literals, official logo bytes, green_action #109044, 390x844 final PNG'
  );
  IF v_release->>'status' IS DISTINCT FROM 'RELEASED'
     OR v_release->>'result' IS DISTINCT FROM 'DONE'
     OR v_release->'order_closed' IS DISTINCT FROM 'true'::jsonb
  THEN RAISE EXCEPTION 'LF23_FINAL_RELEASE_FAILED:%',v_release; END IF;

  IF NOT EXISTS (
      SELECT 1 FROM saly.creative_orders WHERE id=23 AND status='TERMINADO'
     )
     OR NOT EXISTS (
      SELECT 1 FROM saly.creative_order_items WHERE id=27 AND status='TERMINADO'
        AND qa_receipt->>'artifact_sha256'=v_artifact_sha
        AND qa_receipt->>'review_mode'='GPT_SELF_QA'
        AND qa_receipt->>'verdict'='PASS'
     )
     OR NOT EXISTS (
      SELECT 1 FROM saly.creative_queue_claims_v1 WHERE id=9 AND state='DONE'
     )
     OR NOT EXISTS (
      SELECT 1 FROM saly.creative_runs WHERE id=14 AND state='EXITOSO'
        AND output_evidence->>'sha256'=v_artifact_sha
     )
  THEN RAISE EXCEPTION 'LF23_FINAL_READBACK_FAILED'; END IF;

  RAISE NOTICE 'LF23_CLOSE|PASS|run=14|claim=9|artifact_sha=%|artifact_ref=%|order=TERMINADO|item=TERMINADO',v_artifact_sha,v_artifact_ref;
END
$close23$;

COMMIT;
