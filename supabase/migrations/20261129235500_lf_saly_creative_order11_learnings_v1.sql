-- Pedido 11: persist postmortem learnings after verified terminal closure.
BEGIN;

INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
SELECT
 'SALY-CREATIVE-IDENTITY-VERSION-SCHEMA-READBACK-20261129-001',
 'SCHEMA_READBACK',
 ''Cierre creativo asumió columna status en identity_versions'',
 ''El primer cierre de pedido 11 falló antes de aplicar por ERROR 42703: saly.identity_versions no tiene status; usa approval_status y valid_to.'',
 ''Se codificó una validación de token sin leer information_schema.columns inmediatamente antes del cambio.'',
 'IDENTITY_ELEMENTS_STATUS_VS_IDENTITY_VERSIONS_APPROVAL_STATUS',
 ''Antes de escribir gates sobre identidad, leer columnas y fila vigente: identity_elements.status=ACTIVE; identity_versions.approval_status=APPROVED y valid_to IS NULL.'',
 ''PR #4869 Train: 42703. Readback posterior confirmó e.status=ACTIVE, v.id=7, v.approval_status=APPROVED, v.valid_to IS NULL y #008200.'',
 'HIGH',1,'SALY_ORDER11_CLOSE_20261129','ACTIVO',
 ''PR #4869 / Train 1964; transacción no aplicada.'',
 'IMPLEMENTATION',ARRAY['PROGRAMADOR','GPT_NATIVE'],'R5_EROSION_PROCESO','PROCESS_DEPENDENT',
 'Saly Fabrica Digital runtime','TRASPASO_9_ORDER11'
WHERE NOT EXISTS (SELECT 1 FROM transversal.error_knowledge WHERE codigo='SALY-CREATIVE-IDENTITY-VERSION-SCHEMA-READBACK-20261129-001');

INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
SELECT
 'SALY-CREATIVE-EKB-DETECTABILITY-CONSTRAINT-20261129-001',
 'EKB_SCHEMA',
 ''Registro EKB usó detectability fuera del dominio permitido'',
 ''El segundo cierre falló antes de aplicar por constraint lf_error_knowledge_detectability_chk al usar HIGH como detectability.'',
 ''Se confundió severidad con detectabilidad del EKB.'',
 'EKB_SEVERITY_VALUE_REUSED_AS_DETECTABILITY',
 ''Para transversal.error_knowledge separar severidad de detectabilidad; reutilizar valores ya validados, p.ej. detectability=PROCESS_DEPENDENT, y hacer readback de constraints si el dominio no está conocido.'',
 ''PR #4870 Train 1965 rechazó la fila; rollback completo; RUN 18/claim 13 quedaron sin cambios.'',
 'HIGH',1,'SALY_ORDER11_CLOSE_20261129','ACTIVO',
 ''PR #4870 / Train 1965; constraint lf_error_knowledge_detectability_chk.'',
 'IMPLEMENTATION',ARRAY['PROGRAMADOR','GPT_NATIVE'],'R5_EROSION_PROCESO','PROCESS_DEPENDENT',
 'Saly Fabrica Digital runtime','TRASPASO_9_ORDER11'
WHERE NOT EXISTS (SELECT 1 FROM transversal.error_knowledge WHERE codigo='SALY-CREATIVE-EKB-DETECTABILITY-CONSTRAINT-20261129-001');

INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
SELECT
 'SALY-CREATIVE-RUN-ATTEMPT-LIMIT-FAILFORWARD-20261129-001',
 'QUEUE_RECOVERY',
 ''Fail-forward de cierre agotó MAX_ATTEMPTS del pedido 11'',
 ''Tras vencer intentos 1 y 2 sin persistir evidencia, admitir intento 3 falló con CREATIVE_RUN_ATTEMPT_LIMIT.'',
 ''El flujo de recuperación necesitaba un intento adicional, pero creative_execution_policy_for_item_v1 solo tenía excepción acotada para pedido 22.'',
 'EXPIRED_ARTIFACT_RUN_PLUS_MAX_ATTEMPTS_REACHED',
 ''Antes de admitir un retry posterior al máximo, leer creative_execution_policy_for_item_v1 y MAX_ATTEMPTS. Si el dueño autoriza finalizar el pedido, usar una excepción estrictamente acotada por order_id/item_id/attempt, sin cambiar el límite base.'',
 ''PR #4871 y PR #4873 fallaron con CREATIVE_RUN_ATTEMPT_LIMIT. PR #4872 añadió excepción solo order 11/item 15/attempt 3 y cerró con RUN 21 EXITOSO.'',
 'HIGH',1,'SALY_ORDER11_CLOSE_20261129','ACTIVO',
 ''PR #4872 merge 2a2bd510…; RUN 21 EXITOSO; claim 16 DONE.'',
 'IMPLEMENTATION',ARRAY['PROGRAMADOR','GPT_NATIVE'],'R5_EROSION_PROCESO','PROCESS_DEPENDENT',
 'Saly Fabrica Digital runtime','TRASPASO_9_ORDER11'
WHERE NOT EXISTS (SELECT 1 FROM transversal.error_knowledge WHERE codigo='SALY-CREATIVE-RUN-ATTEMPT-LIMIT-FAILFORWARD-20261129-001');

INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
SELECT
 'SALY-CREATIVE-JS-REPLACE-DOLLAR-REPLACEMENT-20261129-001',
 'SOURCE_GENERATION',
 ''String.replace de JavaScript corrompió SQL con secuencia dólar-comilla'',
 ''Al insertar una función SQL mediante String.replace con replacement string, la secuencia $'' del regex fue interpretada por JavaScript como sustitución especial y truncó el SQL.'',
 ''Uso de replacement string con tokens especiales de String.replace al construir una migración que contenía $function$ y un literal terminado en $''.'',
 'JS_STRING_REPLACE_SPECIAL_DOLLAR_TOKEN_CORRUPTS_SQL',
 ''Al insertar SQL que contiene $, usar callback de replacement o concatenación/split-join; nunca replacement string directo. Validar presencia de marcadores de apertura/cierre antes de commit.'',
 ''PASE #4872 inicial falló ValueError: unterminated SQL quote. Se reconstruyó desde v3 limpia usando callback y el nuevo HEAD pasó PASE/PG17.'',
 'HIGH',1,'SALY_ORDER11_CLOSE_20261129','ACTIVO',
 ''PR #4872 head final 826419f0…; PASE success; Train 1968 success.'',
 'IMPLEMENTATION',ARRAY['PROGRAMADOR','GPT_NATIVE'],'R5_EROSION_PROCESO','PROCESS_DEPENDENT',
 'Saly Fabrica Digital runtime','TRASPASO_9_ORDER11'
WHERE NOT EXISTS (SELECT 1 FROM transversal.error_knowledge WHERE codigo='SALY-CREATIVE-JS-REPLACE-DOLLAR-REPLACEMENT-20261129-001');

DO $readback$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM transversal.error_knowledge
  WHERE codigo IN (
    'SALY-CREATIVE-IDENTITY-VERSION-SCHEMA-READBACK-20261129-001',
    'SALY-CREATIVE-EKB-DETECTABILITY-CONSTRAINT-20261129-001',
    'SALY-CREATIVE-RUN-ATTEMPT-LIMIT-FAILFORWARD-20261129-001',
    'SALY-CREATIVE-JS-REPLACE-DOLLAR-REPLACEMENT-20261129-001'
  )
    AND estado='ACTIVO'
    AND detectability='PROCESS_DEPENDENT'
    AND severidad='HIGH';
  IF v_count<>4 THEN RAISE EXCEPTION 'SALY11_LEARNING_READBACK_MISSING:%',v_count; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM saly.creative_orders o
    JOIN saly.creative_order_items i ON i.order_id=o.id
    JOIN saly.creative_runs r ON r.id=(i.qa_receipt->>'run_id')::bigint
    WHERE o.id=11 AND i.id=15
      AND o.status='TERMINADO' AND i.status='TERMINADO'
      AND i.qa_receipt->>'verdict'='PASS'
      AND r.state='EXITOSO'
      AND r.output_evidence->>'sha256'='1806d5637731c75186c5f82785ea5281f600957e49cc518fb8761109a1b0f242'
  ) THEN RAISE EXCEPTION 'SALY11_LEARNING_TERMINAL_READBACK_DRIFT'; END IF;

  RAISE NOTICE 'SALY11_LEARNINGS|PASS|count=4|order=TERMINADO|item=TERMINADO';
END
$readback$;

COMMIT;
