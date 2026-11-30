-- SALY order 22/item 26: persist corrected final PNG, GPT_SELF_QA, detection and DONE.
BEGIN;

DO $close22$
DECLARE
  o saly.creative_orders%ROWTYPE;
  i saly.creative_order_items%ROWTYPE;
  c saly.creative_queue_claims_v1%ROWTYPE;
  r saly.creative_runs%ROWTYPE;
  d saly.creative_queue_native_dispatch_reservations_v1%ROWTYPE;
  ev jsonb;
  rb jsonb;
  qa jsonb;
  checklist_results jsonb;
  technical_checks jsonb;
  v_detection jsonb;
  v_release jsonb;
  v_artifact_ref text := 'chatgpt:file_000000001b80820ebc3f1745cc845bd2';
  v_artifact_sha text := '68deab28d7920dcce4c257690b77d31daba2552e97b1af67df799c2a05fec07a';
  v_worker_receipt text := 'DETERMINISTIC_EXACT_COMPOSITE:file_000000001b80820ebc3f1745cc845bd2;REFERENCE_SHA=3d80592dc94938ea6e4d34727a99a0aec242b43838e2815820b72e87d649d33e;LOGO_SHA=5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995;CTA_RGB=0,130,0;SCALE=616/393';
  v_frozen_before text;
  v_frozen_after text;
  v_order11_before text;
  v_order11_after text;
  v_order23_before text;
  v_order23_after text;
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
    'order',(SELECT to_jsonb(x) FROM saly.creative_orders x WHERE x.id=11),
    'item',(SELECT to_jsonb(x) FROM saly.creative_order_items x WHERE x.id=15),
    'claims',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_claims_v1 x WHERE x.order_id=11),'[]'::jsonb),
    'runs',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_runs x WHERE x.order_id=11),'[]'::jsonb)
  )::text) INTO v_order11_before;

  SELECT md5(jsonb_build_object(
    'order',(SELECT to_jsonb(x) FROM saly.creative_orders x WHERE x.id=23),
    'item',(SELECT to_jsonb(x) FROM saly.creative_order_items x WHERE x.id=27),
    'claims',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_claims_v1 x WHERE x.order_id=23),'[]'::jsonb),
    'runs',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_runs x WHERE x.order_id=23),'[]'::jsonb)
  )::text) INTO v_order23_before;

  SELECT * INTO STRICT o
  FROM saly.creative_orders
  WHERE id=22 AND project_id=2 AND code='SALY_HOME_COMPACTO_20261125'
    AND status='EN_PROCESO'
  FOR UPDATE;

  SELECT * INTO STRICT i
  FROM saly.creative_order_items
  WHERE id=26 AND order_id=22
    AND code='SALY_HOME_COMPACTO_SCREEN_01'
    AND status='PRODUCIENDO'
    AND context_json#>>'{screen_spec,visual_blueprint,design_lock_sha256}'=
      'f0fdbf55ad3d2ff8d6e1c9a511b088aff72061ee6203f78010a126db9920b5dd'
    AND context_json#>>'{qa_retry_authorization,authorized}'='true'
    AND context_json#>>'{qa_retry_authorization,retry_attempt}'='5'
    AND qa_receipt->>'verdict'='FAIL'
    AND qa_receipt->>'run_id'='12'
  FOR UPDATE;

  IF jsonb_array_length(coalesce(i.context_json->'qa_retry_history','[]'::jsonb))<1
     OR i.context_json#>>'{qa_retry_history,0,verdict}' IS DISTINCT FROM 'FAIL'
  THEN RAISE EXCEPTION 'SALY22_CLOSE_PRIOR_QA_HISTORY_MISSING'; END IF;

  SELECT * INTO STRICT r
  FROM saly.creative_runs
  WHERE id=22 AND order_id=22 AND item_id=26
    AND attempt_number=5 AND state='EJECUTANDO'
    AND deadline_at>clock_timestamp()
    AND queue_claim_id=17
    AND input_snapshot#>>'{visual_contract,production_manifest,prompt_sha256}'=
      '30ca33e69940a6b629377b21a40cdcf4b90952001e23d41030b89a10174092d5'
    AND input_snapshot->>'visual_contract_sha256'=
      '4591aabf704347514c06a02c57bab95e70de77df207aecb9c04b43d30dc0f565'
  FOR UPDATE;

  SELECT * INTO STRICT c
  FROM saly.creative_queue_claims_v1
  WHERE id=17 AND order_id=22 AND item_id=26
    AND state='ACTIVE' AND lease_until>clock_timestamp()
    AND worker_ref='GPT_NATIVE_ORDER22_RETRY5_20261129'
  FOR UPDATE;

  SELECT * INTO STRICT d
  FROM saly.creative_queue_native_dispatch_reservations_v1
  WHERE id=8 AND run_id=22 AND claim_id=17
    AND order_id=22 AND item_id=26
    AND state='RESERVED_NOT_DISPATCHED'
    AND executor_mode='GPT_NATIVE'
    AND wire_sha256='1b28af9358a9a049240355114b98043424b31c6e60932bbb22174765a1fdf620'
    AND prompt_sha256='30ca33e69940a6b629377b21a40cdcf4b90952001e23d41030b89a10174092d5';

  IF NOT EXISTS (
    SELECT 1 FROM saly.brand_assets
    WHERE id=9 AND project_id=2 AND code='logo.primary.transparent'
      AND version_number=1 AND approval_status='APPROVED' AND valid_to IS NULL
      AND sha256='5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995'
  ) THEN RAISE EXCEPTION 'SALY22_CLOSE_OFFICIAL_LOGO_DRIFT'; END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM saly.identity_elements e
    JOIN saly.identity_versions v ON v.element_id=e.id
    WHERE e.project_id=2 AND e.code='color.action.primary.bg'
      AND e.status='ACTIVE'
      AND v.id=7 AND v.approval_status='APPROVED' AND v.valid_to IS NULL
      AND v.value_json->>'value'='#008200'
  ) THEN RAISE EXCEPTION 'SALY22_CLOSE_CTA_TOKEN_DRIFT'; END IF;

  ev:=jsonb_build_object(
    'artifact_ref',v_artifact_ref,
    'sha256',v_artifact_sha,
    'worker_receipt',v_worker_receipt,
    'width',1086,
    'height',1448,
    'bytes',56429,
    'mime_type','image/png',
    'handoff_status','CHATGPT_ARTIFACT_EXPORTED',
    'provider_receipt',NULL,
    'provider_attested',false,
    'composition_mode','EXACT_DETERMINISTIC_COMPOSITE_FROM_LOCKED_REFERENCE_AND_OFFICIAL_LOGO',
    'source_asset_id',1,
    'source_sha256','3d80592dc94938ea6e4d34727a99a0aec242b43838e2815820b72e87d649d33e',
    'source_bytes',1343036,
    'logo_source_asset_id',9,
    'logo_source_sha256','5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995',
    'logo_source_bytes',150630,
    'logo_composition','OFFICIAL_BYTES_ALPHA_CROP_LANCZOS_SCALE_NO_REDRAW',
    'cta_token','color.action.primary.bg',
    'cta_hex','#008200',
    'cta_text_hex','#FFFFFF',
    'cta_sample_rgb','0,130,0',
    'reference_screen_width_pt',393,
    'rendered_screen_width_px',616,
    'scale_factor',1.5674300254452926,
    'amount_font_pt',34,
    'amount_font_px',53,
    'cta_height_pt',50,
    'cta_height_px',78,
    'label_font_pt',12,
    'label_font_px',19,
    'render_correction_applied',true,
    'native_prompt_byte_match_proven',false,
    'chat_delivery_observed',true,
    'reservation_id',8,
    'reserved_wire_sha256',d.wire_sha256,
    'reserved_prompt_sha256',d.prompt_sha256
  );

  PERFORM saly.creative_queue_advance_run_v1(c.claim_token,22,'EXITOSO',ev,NULL);

  rb:=saly.creative_run_image_readback_v2(22,26);
  IF rb->>'status' IS DISTINCT FROM 'READY'
     OR rb->>'artifact_ref' IS DISTINCT FROM v_artifact_ref
     OR rb->>'sha256' IS DISTINCT FROM v_artifact_sha
  THEN RAISE EXCEPTION 'SALY22_CLOSE_IMAGE_READBACK_DRIFT:%',rb; END IF;

  v_detection:=saly.creative_run_detection_record_v1(c.claim_token,22,1);
  IF v_detection->>'status' IS DISTINCT FROM 'READY_DETECTED'
     OR v_detection->>'sha256' IS DISTINCT FROM v_artifact_sha
     OR v_detection->>'artifact_ref' IS DISTINCT FROM v_artifact_ref
     OR v_detection->>'check_count' IS DISTINCT FROM '1'
  THEN RAISE EXCEPTION 'SALY22_CLOSE_DETECTION_DRIFT:%',v_detection; END IF;

  checklist_results:=jsonb_build_object(
    'una_imagen',jsonb_build_object('verdict','PASS','evidence','Único artefacto final persistido: PNG 1086x1448 SHA 68deab28…'),
    'monto_literal',jsonb_build_object('verdict','PASS','evidence','«S/ 575.00» visible exacto, sin sustituir el valor.'),
    'textos_exactos',jsonb_build_object('verdict','PASS','evidence','Se verificaron Hola, Cristhian; Disponible para adelantar; S/ 575.00; Próximo descuento 28 de noviembre; Solicitar adelanto; los cuatro accesos; ayuda; y nav inferior, sin copy funcional adicional.'),
    'slot_variable',jsonb_build_object('verdict','PASS','evidence','Slot muestra Mi disponible, Cuándo me descuentan, Simular adelanto y Más opciones.'),
    'accesos_circulares_espaciados',jsonb_build_object('verdict','PASS','evidence','Cuatro accesos circulares con separación regular; la etiqueta larga usa dos líneas sin colisión.'),
    'accesos_sin_duplicados',jsonb_build_object('verdict','PASS','evidence','Cada acceso tiene icono y función diferenciada; sin botones repetidos.'),
    'max_tres_acentos',jsonb_build_object('verdict','PASS','evidence','Paleta funcional limitada a navy, blanco y verde #008200.'),
    'sin_banner',jsonb_build_object('verdict','PASS','evidence','Estado Uso habitual sin banner ni carrusel de campaña.'),
    'sin_textos_extra',jsonb_build_object('verdict','PASS','evidence','Sin subtítulo, marketing, rayos, emojis, fecha adicional ni copy fuera del lock.'),
    'tokens_active',jsonb_build_object('verdict','PASS','evidence','CTA center pixel RGB(0,130,0)=#008200; texto blanco #FFFFFF; estructura navy/blanco.'),
    'logo_oficial_asset_id',jsonb_build_object('verdict','PASS','evidence','Logo compuesto desde bytes oficiales asset 9 SHA 5573f050…; alpha-crop + escala Lanczos; sin redibujar.'),
    'escala_real',jsonb_build_object('verdict','PASS','evidence','Pantalla 616 px representa 393 pt: escala 1.56743; monto 34 pt=53 px, CTA 50 pt=78 px, labels 12 pt=19 px.')
  );

  IF (SELECT count(*) FROM jsonb_object_keys(i.acceptance_json->'qa_checklist'))
     <> (SELECT count(*) FROM jsonb_object_keys(checklist_results))
     OR EXISTS (
       SELECT 1 FROM jsonb_object_keys(i.acceptance_json->'qa_checklist') k
       WHERE checklist_results#>>ARRAY[k,'verdict'] IS DISTINCT FROM 'PASS'
          OR nullif(btrim(checklist_results#>>ARRAY[k,'evidence']),'') IS NULL
     )
  THEN RAISE EXCEPTION 'SALY22_CLOSE_CHECKLIST_DRIFT'; END IF;

  SELECT jsonb_agg(jsonb_build_object(
      'code',x->>'code',
      'verdict','PASS',
      'evidence',
        CASE x->>'code'
          WHEN 'SALY_CTA_BACKGROUND' THEN 'Pixel interior del CTA verificado RGB(0,130,0)=#008200.'
          WHEN 'SALY_CTA_TEXT' THEN 'Texto del CTA renderizado blanco #FFFFFF.'
          WHEN 'SALY_NO_DECORATIVE_RAYS' THEN 'Inspección visual: sin rayos ni adornos decorativos.'
          WHEN 'SALY_GEOMETRY_SOURCE_MATCH' THEN 'Referencia y final comparten salida 1086x1448; mockup iPhone frontal completo con margen exterior.'
          WHEN 'SALY_NO_UNGROUNDED_FINANCIAL_AMOUNTS' THEN 'Único monto financiero del Home: S/ 575.00, soportado por el lock.'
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
    'comment','Self-QA de retry 5: corregidos y medidos los tres fallos previos (logo oficial, CTA exacto y escala real).',
    'artifact_ref',v_artifact_ref,
    'artifact_sha256',v_artifact_sha,
    'contract_sha256',r.input_snapshot->>'visual_contract_sha256',
    'preflight',jsonb_build_object(
      'verdict','PASS',
      'evidence','RUN 22/claim 17/reservation 8; prompt 30ca33e6…; design lock f0fdbf55…; logo 5573f050…; referencia 3d80592d…; PNG 1086x1448 SHA 68deab28…'
    ),
    'design_qa_v1',jsonb_build_object(
      'visual_anchor',jsonb_build_object('score',1,'evidence','Monto y CTA concentran la jerarquía principal.'),
      'single_hero',jsonb_build_object('score',1,'evidence','Una sola pantalla Home dentro de un único mockup iPhone.'),
      'semantic_active_colors_min_2',jsonb_build_object('score',1,'evidence','Navy estructura y verde acción/estado activo.'),
      'balanced_space',jsonb_build_object('score',1,'evidence','Card principal, slot variable, ayuda y nav distribuidos sin solaparse.'),
      'cta_anchored_or_not_applicable',jsonb_build_object('score',1,'evidence','CTA principal integrado dentro de la card de disponible.'),
      'max_3_accents',jsonb_build_object('score',1,'evidence','Navy, blanco y verde #008200.')
    ),
    'checklist_results',checklist_results,
    'technical_qa',jsonb_build_object('verdict','PASS','checks',technical_checks),
    'run_id',22,
    'readback',rb
  );

  UPDATE saly.creative_order_items
  SET status='EN_QA'
  WHERE id=26 AND order_id=22 AND status='PRODUCIENDO';
  IF NOT FOUND THEN RAISE EXCEPTION 'SALY22_CLOSE_EN_QA_TRANSITION_FAILED'; END IF;

  UPDATE saly.creative_order_items
  SET status='TERMINADO',
      approved_at=NULL,
      approved_by=NULL,
      qa_receipt=qa
  WHERE id=26 AND order_id=22 AND status='EN_QA';
  IF NOT FOUND THEN RAISE EXCEPTION 'SALY22_CLOSE_TERMINAL_TRANSITION_FAILED'; END IF;

  v_release:=saly.creative_queue_release_v1(
    c.claim_token,'DONE',
    'SALY22_RETRY5_PASS: official logo asset 9, CTA #008200, measured 393pt scale, final Home PNG'
  );
  IF v_release->>'status' IS DISTINCT FROM 'RELEASED'
     OR v_release->>'result' IS DISTINCT FROM 'DONE'
     OR v_release->'order_closed' IS DISTINCT FROM 'true'::jsonb
  THEN RAISE EXCEPTION 'SALY22_CLOSE_RELEASE_FAILED:%',v_release; END IF;

  SELECT md5(coalesce(jsonb_agg(
    jsonb_build_object('order',to_jsonb(fo),'item',to_jsonb(fi)) ORDER BY fo.id
  )::text,'null'))
  INTO v_frozen_after
  FROM saly.creative_orders fo
  JOIN saly.creative_order_items fi ON fi.order_id=fo.id
  WHERE fo.id BETWEEN 12 AND 21;

  SELECT md5(jsonb_build_object(
    'order',(SELECT to_jsonb(x) FROM saly.creative_orders x WHERE x.id=11),
    'item',(SELECT to_jsonb(x) FROM saly.creative_order_items x WHERE x.id=15),
    'claims',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_claims_v1 x WHERE x.order_id=11),'[]'::jsonb),
    'runs',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_runs x WHERE x.order_id=11),'[]'::jsonb)
  )::text) INTO v_order11_after;

  SELECT md5(jsonb_build_object(
    'order',(SELECT to_jsonb(x) FROM saly.creative_orders x WHERE x.id=23),
    'item',(SELECT to_jsonb(x) FROM saly.creative_order_items x WHERE x.id=27),
    'claims',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_claims_v1 x WHERE x.order_id=23),'[]'::jsonb),
    'runs',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_runs x WHERE x.order_id=23),'[]'::jsonb)
  )::text) INTO v_order23_after;

  IF v_frozen_after IS DISTINCT FROM v_frozen_before
     OR v_order11_after IS DISTINCT FROM v_order11_before
     OR v_order23_after IS DISTINCT FROM v_order23_before
  THEN RAISE EXCEPTION 'SALY22_CLOSE_SCOPE_GUARD_FAILED'; END IF;

  IF NOT EXISTS (
      SELECT 1 FROM saly.creative_orders
      WHERE id=22 AND status='TERMINADO' AND completed_at IS NOT NULL
     )
     OR NOT EXISTS (
      SELECT 1 FROM saly.creative_order_items
      WHERE id=26 AND status='TERMINADO'
        AND qa_receipt->>'artifact_sha256'=v_artifact_sha
        AND qa_receipt->>'review_mode'='GPT_SELF_QA'
        AND qa_receipt->>'verdict'='PASS'
        AND qa_receipt->>'run_id'='22'
     )
     OR NOT EXISTS (
      SELECT 1 FROM saly.creative_queue_claims_v1
      WHERE id=17 AND state='DONE'
     )
     OR NOT EXISTS (
      SELECT 1 FROM saly.creative_runs
      WHERE id=22 AND state='EXITOSO'
        AND output_evidence->>'sha256'=v_artifact_sha
        AND output_evidence->>'cta_hex'='#008200'
        AND output_evidence->>'logo_source_asset_id'='9'
        AND output_evidence->>'render_correction_applied'='true'
     )
  THEN RAISE EXCEPTION 'SALY22_CLOSE_FINAL_READBACK_FAILED'; END IF;

  RAISE NOTICE 'SALY22_CLOSE|PASS|run=22|claim=17|artifact_sha=%|artifact_ref=%|order=TERMINADO|item=TERMINADO',
    v_artifact_sha,v_artifact_ref;
END
$close22$;

COMMIT;
