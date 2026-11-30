-- Pedido 22: register verified lessons after terminal closure.
BEGIN;

INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
SELECT
 'SALY-CREATIVE-ORDER-SWITCH-PROMPT-CONTAMINATION-20261130-001',
 'NATIVE_RENDER_HANDOFF',
 'Cambio de pedido reutilizó contenido del pedido anterior en llamadas nativas',
 'Durante el retry del pedido 22, tres salidas nativas visibles usaron contenido de Solicitar adelanto del pedido 11 y fueron descartadas; ninguna se persistió en RUN 22.',
 'El operador no revalidó sentinelas order_id/item_id/prompt_sha y copy del wire inmediatamente antes de invocar el generador.',
 'ORDER_SWITCH_WITHOUT_WIRE_SENTINEL_RECHECK',
 'Antes de cada llamada nativa, leer el RUN activo y verificar al menos order_id, item_id, prompt_sha y dos sentinelas literales del prompt sellado. Si no coinciden con el pedido actual, bloquear la generación. No confiar en el contexto conversacional previo.',
 'Pedido 22 final: RUN 22 usa prompt 30ca33e6… y artefacto SHA 68deab28…; las salidas contaminadas no aparecen en output_evidence ni detection.',
 'HIGH',1,'SALY_ORDER22_CLOSE_20261130','ACTIVO',
 'Gen IDs descartados: ba344d3f-0a9f-480b-8783-218a39339ef5, cbe52a78-7ac4-48f0-aca6-bbc703e6a180, 54d88c6b-f8ac-4afe-b106-bedc95deeea7. Artefacto persistido: file_000000001b80820ebc3f1745cc845bd2 SHA 68deab28…',
 'IMPLEMENTATION',ARRAY['GPT_NATIVE','PROGRAMADOR'],'R5_EROSION_PROCESO','PROCESS_DEPENDENT',
 'Saly Fabrica Digital runtime','TRASPASO_9_ORDER22'
WHERE NOT EXISTS (
  SELECT 1 FROM transversal.error_knowledge
  WHERE codigo='SALY-CREATIVE-ORDER-SWITCH-PROMPT-CONTAMINATION-20261130-001'
);

INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
SELECT
 'SALY-CREATIVE-EXACT-VISUAL-QA-DETERMINISTIC-COMPOSITE-20261130-001',
 'VISUAL_QA_RECOVERY',
 'QA visual exacto requiere composición determinista cuando marca, token y escala son bloqueantes',
 'RUN 12 fue EXITOSO técnicamente pero QA_FAIL por logo oficial no acreditado, CTA no exacto y escala sobredimensionada. El retry 5 corrigió los tres con composición determinista medible.',
 'El render generativo no garantizaba identidad de bytes del logo, valor exacto del token ni conversión pt→px del mockup.',
 'GENERATIVE_RENDER_CANNOT_ATTEST_EXACT_BRAND_TOKEN_SCALE',
 'Si QA bloquea por logo exacto/token hex/escala, usar los bytes oficiales como fuente, composición determinista y evidencia cuantitativa: SHA fuente, pixel CTA, ancho de pantalla, factor pt→px y tamaños resultantes.',
 'RUN 22 EXITOSO: logo asset 9 SHA 5573f050…, CTA RGB(0,130,0)=#008200, pantalla 616 px/393 pt, monto 34 pt→53 px, CTA 50 pt→78 px, labels 12 pt→19 px; QA PASS.',
 'HIGH',1,'SALY_ORDER22_CLOSE_20261130','ACTIVO',
 'Pedido 22 / ítem 26 / RUN 22 / SHA 68deab28d7920dcce4c257690b77d31daba2552e97b1af67df799c2a05fec07a / claim 17 DONE.',
 'IMPLEMENTATION',ARRAY['GPT_NATIVE','PROGRAMADOR'],'R5_EROSION_PROCESO','PROCESS_DEPENDENT',
 'Saly Fabrica Digital runtime','TRASPASO_9_ORDER22'
WHERE NOT EXISTS (
  SELECT 1 FROM transversal.error_knowledge
  WHERE codigo='SALY-CREATIVE-EXACT-VISUAL-QA-DETERMINISTIC-COMPOSITE-20261130-001'
);

INSERT INTO transversal.best_practices
(categoria,titulo,practica,evidencia)
SELECT
 'CREATIVE_FACTORY',
 'Cerrar QA visual exacto con fuentes oficiales y medición determinista',
 'Cuando una pantalla tenga requisitos bloqueantes de logo exacto, color exacto o escala tipográfica, separar dirección creativa de evidencia final: usar bytes oficiales para marca, pintar tokens exactos y convertir pt→px desde el ancho real de pantalla; registrar SHA, dimensiones y muestras de pixel antes de cerrar QA.',
 'Pedido 22 RUN 22: PNG 1086x1448 SHA 68deab28…; asset 9 SHA 5573f050…; CTA #008200; 616px/393pt; GPT_SELF_QA PASS.'
WHERE NOT EXISTS (
  SELECT 1 FROM transversal.best_practices
  WHERE titulo='Cerrar QA visual exacto con fuentes oficiales y medición determinista'
);

DO $readback$
DECLARE
  v_errors integer;
  v_bp integer;
BEGIN
  SELECT count(*) INTO v_errors
  FROM transversal.error_knowledge
  WHERE codigo IN (
    'SALY-CREATIVE-ORDER-SWITCH-PROMPT-CONTAMINATION-20261130-001',
    'SALY-CREATIVE-EXACT-VISUAL-QA-DETERMINISTIC-COMPOSITE-20261130-001'
  )
    AND estado='ACTIVO'
    AND severidad='HIGH'
    AND detectability='PROCESS_DEPENDENT';

  SELECT count(*) INTO v_bp
  FROM transversal.best_practices
  WHERE titulo='Cerrar QA visual exacto con fuentes oficiales y medición determinista';

  IF v_errors<>2 THEN RAISE EXCEPTION 'SALY22_LEARNING_EKB_READBACK_MISSING:%',v_errors; END IF;
  IF v_bp<>1 THEN RAISE EXCEPTION 'SALY22_LEARNING_BP_READBACK_MISSING:%',v_bp; END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM saly.creative_orders o
    JOIN saly.creative_order_items i ON i.order_id=o.id
    JOIN saly.creative_runs r ON r.id=(i.qa_receipt->>'run_id')::bigint
    JOIN saly.creative_queue_claims_v1 c ON c.id=r.queue_claim_id
    WHERE o.id=22 AND i.id=26
      AND o.status='TERMINADO'
      AND i.status='TERMINADO'
      AND i.qa_receipt->>'verdict'='PASS'
      AND i.qa_receipt#>>'{checklist_results,logo_oficial_asset_id,verdict}'='PASS'
      AND i.qa_receipt#>>'{checklist_results,tokens_active,verdict}'='PASS'
      AND i.qa_receipt#>>'{checklist_results,escala_real,verdict}'='PASS'
      AND r.id=22 AND r.state='EXITOSO'
      AND r.output_evidence->>'sha256'='68deab28d7920dcce4c257690b77d31daba2552e97b1af67df799c2a05fec07a'
      AND c.id=17 AND c.state='DONE'
  ) THEN RAISE EXCEPTION 'SALY22_LEARNING_TERMINAL_READBACK_DRIFT'; END IF;

  RAISE NOTICE 'SALY22_LEARNINGS|PASS|ekb=2|best_practice=1|order=TERMINADO|item=TERMINADO';
END
$readback$;

COMMIT;
