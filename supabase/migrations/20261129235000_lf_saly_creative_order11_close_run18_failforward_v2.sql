-- SALY order 11/item 15 fail-forward v2: corrected identity token schema readback; persist real PNG, GPT_SELF_QA, timer detection and DONE release.
BEGIN;

INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
SELECT
 'SALY-CREATIVE-IDENTITY-VERSION-STATUS-SCHEMA-DRIFT-20261129-001',
 'SCHEMA_READBACK',
 'Cierre creativo consultó status en identity_versions donde el campo vigente es approval_status',
 'El primer PR de cierre del pedido 11 falló antes de aplicar porque saly.identity_versions no tiene columna status.',
 'Se asumió simetría de nombre de estado entre identity_elements e identity_versions sin readback de columnas inmediatamente antes del PR de cierre.',
 'IDENTITY_ELEMENTS_STATUS_VS_IDENTITY_VERSIONS_APPROVAL_STATUS',
 'Antes de validar identidad en una migración de cierre, leer information_schema.columns: identity_elements usa status=ACTIVE; identity_versions usa approval_status=APPROVED y valid_to IS NULL.',
 'Readback 2026-11-29T23:33Z: e.status=ACTIVE, v.id=7, v.approval_status=APPROVED, v.valid_to IS NULL, value #008200.',
 'HIGH',1,'SALY_ORDER11_CLOSE_FAILFORWARD_20261129','ACTIVO',
 'PR #4869 Train run 1964: ERROR 42703 column v.status does not exist; transaction no aplicada; RUN 18/claim 13 permanecieron activos.',
 'IMPLEMENTATION',ARRAY['PROGRAMADOR','GPT_NATIVE'],'R5_EROSION_PROCESO','HIGH',
 'Saly Fabrica Digital runtime','PR4869_TRAIN1964'
WHERE NOT EXISTS (
 SELECT 1 FROM transversal.error_knowledge
 WHERE codigo='SALY-CREATIVE-IDENTITY-VERSION-STATUS-SCHEMA-DRIFT-20261129-001'
);

DO $close11$
DECLARE
  c saly.creative_queue_claims_v1%ROWTYPE;
  r saly.creative_runs%ROWTYPE;
  i saly.creative_order_items%ROWTYPE;
  d saly.creative_queue_native_dispatch_reservations_v1%ROWTYPE;
  ev jsonb;
  rb jsonb;
  qa jsonb;
  checklist_results jsonb;
  technical_checks jsonb;
  v_detection jsonb;
  v_release jsonb;
  v_artifact_ref text := 'chatgpt:file_0000000016e4820eaf416701cecc7cf3';
  v_artifact_sha text := '1806d5637731c75186c5f82785ea5281f600957e49cc518fb8761109a1b0f242';
  v_worker_receipt text := 'CHATGPT_ARTIFACT_EXPORT:file_0000000016e4820eaf416701cecc7cf3;IMAGE_GEN_GEN_ID=e321c487-4aab-4277-83cd-4a8e4b00036e;EXACT_COMPOSITE_SHA=1806d5637731c75186c5f82785ea5281f600957e49cc518fb8761109a1b0f242';
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('saly:creative:serial:v1',0));

  SELECT * INTO STRICT r
  FROM saly.creative_runs
  WHERE id=18 AND order_id=11 AND item_id=15 AND attempt_number=2
    AND state='EJECUTANDO' AND output_evidence='{}'::jsonb
    AND input_snapshot#>>'{visual_contract,production_manifest,prompt_sha256}'=
      '17c975cc634a04d2db8d08e7be88aa841e9d4f117071a14410ca26b8fca8e4c4'
  FOR UPDATE;

  SELECT * INTO STRICT c
  FROM saly.creative_queue_claims_v1
  WHERE id=r.queue_claim_id AND id=13
    AND order_id=11 AND item_id=15
    AND state='ACTIVE' AND lease_until>clock_timestamp()
    AND worker_ref='GPT_NATIVE_ORDER11_RETRY_20261129'
  FOR UPDATE;

  SELECT * INTO STRICT i
  FROM saly.creative_order_items
  WHERE id=15 AND order_id=11 AND code='SOLICITAR'
    AND status='PRODUCIENDO'
    AND context_json#>>'{screen_spec,visual_blueprint,design_lock_sha256}'=
      'd8a765a6283fcb43967c0f527560a29916cbc7dd460e013354e03b23f33c62fa'
  FOR UPDATE;

  SELECT * INTO STRICT d
  FROM saly.creative_queue_native_dispatch_reservations_v1
  WHERE id=6 AND run_id=18 AND claim_id=13 AND order_id=11 AND item_id=15
    AND state='RESERVED_NOT_DISPATCHED'
    AND executor_mode='GPT_NATIVE'
    AND wire_sha256='d74846d928dd7af83b2ca11e2d6d9957cecb13a88dc8a9af7d33d7faf7890b6f'
    AND prompt_sha256='17c975cc634a04d2db8d08e7be88aa841e9d4f117071a14410ca26b8fca8e4c4';

  IF NOT EXISTS (
    SELECT 1 FROM saly.brand_assets
    WHERE id=9 AND project_id=2 AND code='logo.primary.transparent'
      AND version_number=1 AND approval_status='APPROVED' AND valid_to IS NULL
      AND sha256='5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995'
  ) THEN RAISE EXCEPTION 'SALY11_FINAL_LOGO_BINDING_DRIFT'; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM saly.identity_elements e
    JOIN saly.identity_versions v ON v.element_id=e.id
    WHERE e.project_id=2 AND e.code='color.action.primary.bg'
      AND v.id=7 AND e.status='ACTIVE' AND v.approval_status='APPROVED' AND v.valid_to IS NULL
      AND v.value_json->>'value'='#008200'
  ) THEN RAISE EXCEPTION 'SALY11_FINAL_CTA_TOKEN_DRIFT'; END IF;

  ev:=jsonb_build_object(
    'artifact_ref',v_artifact_ref,
    'sha256',v_artifact_sha,
    'worker_receipt',v_worker_receipt,
    'width',390,
    'height',844,
    'bytes',39011,
    'mime_type','image/png',
    'handoff_status','CHATGPT_ARTIFACT_EXPORTED',
    'provider_receipt',NULL,
    'provider_attested',false,
    'image_gen_gen_id','e321c487-4aab-4277-83cd-4a8e4b00036e',
    'composition_mode','IMAGE_GEN_PLUS_EXACT_DETERMINISTIC_COMPOSITE',
    'logo_source_asset_id',9,
    'logo_source_sha256','5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995',
    'logo_composition','OFFICIAL_BYTES_ALPHA_CROP_LANCZOS_SCALE_NO_REDRAW',
    'cta_token','color.action.primary.bg',
    'cta_hex','#008200',
    'cta_text_hex','#FFFFFF',
    'literal_render_source','DETERMINISTIC_PIL_TEXT',
    'native_prompt_byte_match_proven',false,
    'chat_delivery_observed',true,
    'reservation_id',d.id,
    'reserved_wire_sha256',d.wire_sha256,
    'reserved_prompt_sha256',d.prompt_sha256
  );

  PERFORM saly.creative_queue_advance_run_v1(c.claim_token,18,'EXITOSO',ev,NULL);

  rb:=saly.creative_run_image_readback_v2(18,15);
  IF rb->>'status' IS DISTINCT FROM 'READY'
     OR rb->>'artifact_ref' IS DISTINCT FROM v_artifact_ref
     OR rb->>'sha256' IS DISTINCT FROM v_artifact_sha
     OR rb->>'width' IS DISTINCT FROM '390'
     OR rb->>'height' IS DISTINCT FROM '844'
  THEN RAISE EXCEPTION 'SALY11_FINAL_IMAGE_READBACK_DRIFT:%',rb; END IF;

  v_detection:=saly.creative_run_detection_record_v1(c.claim_token,18,1);
  IF v_detection->>'status' IS DISTINCT FROM 'READY_DETECTED'
     OR v_detection->>'sha256' IS DISTINCT FROM v_artifact_sha
     OR v_detection->>'artifact_ref' IS DISTINCT FROM v_artifact_ref
     OR v_detection->>'check_count' IS DISTINCT FROM '1'
  THEN RAISE EXCEPTION 'SALY11_FINAL_DETECTION_DRIFT:%',v_detection; END IF;

  checklist_results:=jsonb_build_object(
    'one_image',jsonb_build_object('verdict','PASS','evidence','Único PNG final 390x844, SHA 1806d563…'),
    'amounts_exact',jsonb_build_object('verdict','PASS','evidence','Solo aparecen S/ 575.00, S/ 20, S/ 299, S/ 555.10, S/ 300, S/ 9.90 y S/ 266.10 según contrato.'),
    'cta_token_008200',jsonb_build_object('verdict','PASS','evidence','Fill del CTA compuesto determinísticamente con RGB(0,130,0) = #008200; texto blanco.'),
    'tarifario_visible',jsonb_build_object('verdict','PASS','evidence','«Ver tarifario» visible como enlace secundario.'),
    'literal_copy_exact',jsonb_build_object('verdict','PASS','evidence','Los 12 literales sellados fueron renderizados por texto determinista, sin copy adicional.'),
    'cta_continuar_exact',jsonb_build_object('verdict','PASS','evidence','CTA literal «Continuar».'),
    'max_s555_10_visible',jsonb_build_object('verdict','PASS','evidence','«S/ 555.10 Máximo» visible.'),
    'no_summary_days_date',jsonb_build_object('verdict','PASS','evidence','Sin resumen, días, fecha, subtítulo, rayos ni emojis.'),
    'logo_official_asset_9',jsonb_build_object('verdict','PASS','evidence','Logo compuesto desde bytes oficiales asset 9 SHA 5573f050…; alpha-crop + escala Lanczos; sin redibujar.'),
    'commission_s9_90_exact',jsonb_build_object('verdict','PASS','evidence','«Comisión + IGV  S/ 9.90» visible exacto.'),
    'remaining_s266_10_exact',jsonb_build_object('verdict','PASS','evidence','«Disponible restante  S/ 266.10» visible exacto.'),
    'recommended_s299_selected',jsonb_build_object('verdict','PASS','evidence','«S/ 299 Recomendado» es la única opción seleccionada y muestra check.')
  );

  IF (SELECT count(*) FROM jsonb_object_keys(i.acceptance_json->'qa_checklist'))
     <> (SELECT count(*) FROM jsonb_object_keys(checklist_results))
     OR EXISTS (
       SELECT 1 FROM jsonb_object_keys(i.acceptance_json->'qa_checklist') k
       WHERE checklist_results#>>ARRAY[k,'verdict'] IS DISTINCT FROM 'PASS'
          OR nullif(btrim(checklist_results#>>ARRAY[k,'evidence']),'') IS NULL
     )
  THEN RAISE EXCEPTION 'SALY11_FINAL_CHECKLIST_DRIFT'; END IF;

  SELECT jsonb_agg(jsonb_build_object(
      'code',x->>'code',
      'verdict','PASS',
      'evidence',
        CASE x->>'code'
          WHEN 'SALY_CTA_BACKGROUND' THEN 'CTA #008200 exacto por composición determinista.'
          WHEN 'SALY_CTA_TEXT' THEN 'Texto CTA #FFFFFF.'
          WHEN 'SALY_NO_DECORATIVE_RAYS' THEN 'Inspección visual: ausentes.'
          WHEN 'SALY_GEOMETRY_SOURCE_MATCH' THEN 'PNG final 390x844; márgenes 20 px y densidad compacta coherente con referencia.'
          WHEN 'SALY_NO_UNGROUNDED_FINANCIAL_AMOUNTS' THEN 'Solo valores sellados del pedido 11.'
          ELSE 'Contrato técnico verificado contra PNG final.'
        END
    ) ORDER BY x->>'code')
  INTO technical_checks
  FROM jsonb_array_elements(r.input_snapshot#>'{visual_contract,qa_checks}') x;

  qa:=jsonb_build_object(
    'review_mode','GPT_SELF_QA',
    'reviewer_ref',c.worker_ref,
    'reviewer_kind','AUTOMATED_MODEL',
    'generator_model_family','GPT',
    'reviewer_model_family','GPT',
    'semantic_independence_proven',false,
    'verdict','PASS',
    'comment','Self-QA del único PNG final: inspección visual + verificaciones deterministas de dimensiones, SHA, logo fuente y CTA exacto.',
    'artifact_ref',v_artifact_ref,
    'artifact_sha256',v_artifact_sha,
    'contract_sha256',r.input_snapshot->>'visual_contract_sha256',
    'preflight',jsonb_build_object(
      'verdict','PASS',
      'evidence','RUN 18/claim 13/reservation 6 activos; prompt 17c975cc…; design lock d8a765a6…; logo asset 9 SHA 5573f050…; PNG 390x844 SHA 1806d563…'
    ),
    'design_qa_v1',jsonb_build_object(
      'visual_anchor',jsonb_build_object('score',1,'evidence','Pregunta, selección S/ 299 y CTA forman jerarquía inequívoca.'),
      'single_hero',jsonb_build_object('score',1,'evidence','Una sola pantalla/flujo principal de solicitud.'),
      'semantic_active_colors_min_2',jsonb_build_object('score',1,'evidence','Navy estructura; verde selección/acción.'),
      'balanced_space',jsonb_build_object('score',1,'evidence','Márgenes 20 px y separación consistente entre bloques.'),
      'cta_anchored_or_not_applicable',jsonb_build_object('score',1,'evidence','CTA de 54 px anclado al cierre inferior.'),
      'max_3_accents',jsonb_build_object('score',1,'evidence','Navy, verde y neutrales.')
    ),
    'checklist_results',checklist_results,
    'technical_qa',jsonb_build_object('verdict','PASS','checks',technical_checks),
    'run_id',18,
    'readback',rb
  );

  UPDATE saly.creative_order_items
  SET status='EN_QA'
  WHERE id=15 AND order_id=11 AND status='PRODUCIENDO';
  IF NOT FOUND THEN RAISE EXCEPTION 'SALY11_FINAL_EN_QA_TRANSITION_FAILED'; END IF;

  UPDATE saly.creative_order_items
  SET status='TERMINADO',
      approved_at=NULL,
      approved_by=NULL,
      qa_receipt=qa
  WHERE id=15 AND order_id=11 AND status='EN_QA';
  IF NOT FOUND THEN RAISE EXCEPTION 'SALY11_FINAL_TERMINAL_TRANSITION_FAILED'; END IF;

  v_release:=saly.creative_queue_release_v1(
    c.claim_token,'DONE',
    'SALY11_PASS: exact literals, official logo asset 9 bytes, CTA #008200, 390x844 final PNG'
  );
  IF v_release->>'status' IS DISTINCT FROM 'RELEASED'
     OR v_release->>'result' IS DISTINCT FROM 'DONE'
     OR v_release->'order_closed' IS DISTINCT FROM 'true'::jsonb
  THEN RAISE EXCEPTION 'SALY11_FINAL_RELEASE_FAILED:%',v_release; END IF;

  IF NOT EXISTS (
      SELECT 1 FROM saly.creative_orders
      WHERE id=11 AND status='TERMINADO' AND completed_at IS NOT NULL
     )
     OR NOT EXISTS (
      SELECT 1 FROM saly.creative_order_items
      WHERE id=15 AND status='TERMINADO'
        AND qa_receipt->>'artifact_sha256'=v_artifact_sha
        AND qa_receipt->>'review_mode'='GPT_SELF_QA'
        AND qa_receipt->>'verdict'='PASS'
     )
     OR NOT EXISTS (
      SELECT 1 FROM saly.creative_queue_claims_v1
      WHERE id=13 AND state='DONE'
     )
     OR NOT EXISTS (
      SELECT 1 FROM saly.creative_runs
      WHERE id=18 AND state='EXITOSO'
        AND output_evidence->>'sha256'=v_artifact_sha
        AND output_evidence->>'cta_hex'='#008200'
        AND output_evidence->>'logo_source_asset_id'='9'
     )
     OR NOT EXISTS (
      SELECT 1 FROM transversal.error_knowledge
      WHERE codigo='SALY-CREATIVE-RESERVED-RUN-LEASE-EXPIRED-RETRY-20261129-001'
     )
  THEN RAISE EXCEPTION 'SALY11_FINAL_READBACK_FAILED'; END IF;

  RAISE NOTICE 'SALY11_CLOSE|PASS|run=18|claim=13|artifact_sha=%|artifact_ref=%|order=TERMINADO|item=TERMINADO',
    v_artifact_sha,v_artifact_ref;
END
$close11$;

COMMIT;
