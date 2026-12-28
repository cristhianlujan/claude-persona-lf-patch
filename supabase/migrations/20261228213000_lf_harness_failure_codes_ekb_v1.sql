-- Harness · fichas EKB de los frenos sin receta y códigos reconocibles (diagnóstico 28/12/2026).
-- Solo conocimiento: sin DDL, sin reglas nuevas y sin tocar ejecuciones. Escribe por lf_write_pipeline_ekb_v1.
BEGIN;
SET LOCAL search_path TO public,pg_catalog;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text; expected text; n int;
 mark constant text := '[VIA_PRIVADA_20261228]';
 records jsonb := $lessons$[
 {
  "codigo": "PROFILE-SCREEN-NOT-RESOLVED-001",
  "categoria": "PROFILE_EXECUTION",
  "titulo": "El paso 45 se frena porque la pantalla del pedido no está registrada",
  "patron": "SCREEN_NOT_RESOLVED",
  "descripcion": "La ejecución del perfil pasa la validación de entrada y se detiene en context_admission con SCREEN_NOT_RESOLVED. La orden de reparación salía sin receta y vencía sin que nadie la tomara.",
  "causa_raiz": "El pedido nombra una pantalla que no existe en el inventario vigente y se abre la ejecución sin comprobarlo antes.",
  "prevencion": "Antes de abrir la ejecución, comprobar que la pantalla del pedido resuelve en el inventario vigente. Si no existe, registrarla primero por su ruta gobernada; no crear un registro solo para pasar el freno. Si el paso ya se frenó y la orden sigue vigente, registrar la pantalla, reclamar la misma orden y reenviar el paso 45 en la misma ejecución.",
  "validacion": "context_admission queda en STEP_PASS_WITH_EVIDENCE en la misma ejecución con la pantalla resuelta desde el inventario, sin renovar plazo ni presupuesto.",
  "severidad": "High",
  "detectability": "LOUD_EARLY",
  "root_cause_family": "R5_EROSION_PROCESO",
  "lifecycle_phase": "VALIDATION",
  "evidencia": "Dos ejecuciones frenadas en context_admission: EXEC-PROFILE-GATE2-62549D1F0991113B9ADBC27C (25/12/2026 12:46 Lima) y EXEC-PROFILE-GATE2-4E2C0AD8BB1F554B83B92A72 (25/12/2026 23:01 Lima). Las dos órdenes vencieron en estado BLOCKED sin receta.",
  "consumer_role": [
   "GPT_NATIVE",
   "CLAUDE_NATIVE"
  ],
  "lote_origen": "HARNESS-EKB-RECURRENCIA-20261228",
  "source_context": "Harness · diagnóstico de errores repetidos · 28/12/2026",
  "source_ref": "supabase://public/lf_operation_execution/EXEC-PROFILE-GATE2-62549D1F0991113B9ADBC27C"
 },
 {
  "codigo": "PROFILE-SERVER-VALIDATION-REJECTED-001",
  "categoria": "PROFILE_EXECUTION",
  "titulo": "El registrador rechaza la entrega del perfil o el dictamen del juez",
  "patron": "PROFILE_EXECUTION_SERVER_VALIDATION_FAILED",
  "descripcion": "El código es general: agrupa todos los rechazos de la validación del servidor. El motivo real está en trust_validation.details.hard_fails y, en el paso 70, en los fallos del dictamen del juez.",
  "causa_raiz": "La entrega no cumple el contrato admitido. Caso observado: el paso 50 aceptó una entrega sin contestar las dimensiones Visual y Accesibilidad recibidas en el paso 45, y el juez la rechazó en el 70.",
  "prevencion": "Leer hard_fails completo antes de corregir; no deducir la causa por el código. Si dice DELIVERABLE_REQUIRED:dimension_answers, contestar en dimension_answers cada dimensión recibida en el paso 45. Si dice semantic_judge_not_pass, leer todos los fallos del dictamen en su referencia de evidencia y corregirlos juntos. No cambiar el dictamen para pasar.",
  "validacion": "El mismo paso queda en STEP_PASS_WITH_EVIDENCE con hard_fails vacío y la orden en STEP_REVALIDATED. Un paso limpio anterior no se reescribe.",
  "severidad": "High",
  "detectability": "LOUD_LATE",
  "root_cause_family": "R5_EROSION_PROCESO",
  "lifecycle_phase": "VALIDATION",
  "evidencia": "EXEC-PROFILE-GATE2-5E2B09AD688DA16FB4483219: paso 50 aceptado el 27/12/2026 21:43 Lima y rechazo del paso 70 el 28/12/2026 15:01 Lima con semantic_judge_not_pass. El freno temprano del paso 50 se publicó el 28/12/2026 en 20261228165000_lf_profile_dimensions_step50_gate_v1.",
  "consumer_role": [
   "GPT_NATIVE",
   "CLAUDE_NATIVE"
  ],
  "lote_origen": "HARNESS-EKB-RECURRENCIA-20261228",
  "source_context": "Harness · diagnóstico de errores repetidos · 28/12/2026",
  "source_ref": "supabase://public/lf_operation_execution/EXEC-PROFILE-GATE2-5E2B09AD688DA16FB4483219"
 },
 {
  "codigo": "PROFILE-PRIVATE-REJECTION-NOT-PERSISTED-001",
  "categoria": "PROFILE_EXECUTION",
  "titulo": "El rechazo del juez por la vía privada no guardaba sus motivos",
  "patron": "PRIVATE_NATIVE_CONTINUATION_OR_BLOCKED",
  "descripcion": "Cuando el juez rechazaba una respuesta que viajó por la vía privada, la corrida terminaba solo con PRIVATE_NATIVE_CONTINUATION_OR_BLOCKED. La ejecución quedaba abierta en el paso 70 sin fila de semantic_judge ni orden de reparación.",
  "causa_raiz": "El puente privado solo llevaba al registrador los dictámenes favorables; el rechazo se perdía antes de D06 y D07.",
  "prevencion": "Todo dictamen, favorable o no, llega al registrador con su referencia privada y su huella. Ante este código, reenviar el dictamen original por el puente vigente (#8180) en la misma ejecución; no rehacer el juicio ni abrir otra. Límite conocido: un segundo rechazo en la misma ejecución todavía no se guarda.",
  "validacion": "Existe la fila semantic_judge con el resultado del dictamen y una orden de reparación OFFERED en la misma ejecución.",
  "severidad": "High",
  "detectability": "SILENT",
  "root_cause_family": "R5_EROSION_PROCESO",
  "lifecycle_phase": "VALIDATION",
  "evidencia": "Issue #8152, corrida 52181372213, EXEC-PROFILE-GATE2-A4ABAF152DB5800ECBDD4CB2. Corregido en #8180, publicado el 28/12/2026; primer rechazo guardado en EXEC-PROFILE-GATE2-5E2B09AD688DA16FB4483219.",
  "consumer_role": [
   "GPT_NATIVE",
   "CLAUDE_NATIVE"
  ],
  "lote_origen": "HARNESS-EKB-RECURRENCIA-20261228",
  "source_context": "Harness · diagnóstico de errores repetidos · 28/12/2026",
  "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/8180"
 },
 {
  "codigo": "HARNESS-DISPATCH-UNCLAIMED-001",
  "categoria": "HARNESS_CONTINUITY",
  "titulo": "Una ejecución queda abierta porque nadie toma su despacho",
  "patron": "DISPATCH_UNCLAIMED",
  "descripcion": "El último paso está limpio, el despacho vence sin reclamo y la ejecución sigue IN_PROGRESS. No hay paso frenado, así que no se genera orden de reparación ni consulta a la EKB.",
  "causa_raiz": "Quien abre la ejecución termina su turno sin continuarla ni cerrarla. Es la misma familia que CARD-UPDATE-CONTROLLED-ASSURANCE-STALE-EXECUTIONS-001 e IG-M97-AUX-OPERATIONS-UNFINALIZED-001, que no tenían un código reconocible.",
  "prevencion": "Quien abre una ejecución la lleva a cierre o deja escrita su salida antes de terminar. Al retomar: leer el cursor, continuar la misma ejecución si su evidencia sigue vigente, o retirarla por migración de lista cerrada si otra ya hizo el trabajo, nombrando cuál. No cambiar estados a mano.",
  "validacion": "La ejecución queda COMPLETED o con registro de retiro que nombra su sucesora, y la alerta queda resuelta con evidencia.",
  "severidad": "Medium",
  "detectability": "PROCESS_DEPENDENT",
  "root_cause_family": "R5_EROSION_PROCESO",
  "lifecycle_phase": "VALIDATION",
  "evidencia": "Lectura del 28/12/2026: de 20 ejecuciones EJECUCION_PERFIL_LF abiertas desde el 24/12/2026, 17 tienen alerta DISPATCH_UNCLAIMED en private.lf_harness_execution_escalation_v1.",
  "consumer_role": [
   "GPT_NATIVE",
   "CLAUDE_NATIVE"
  ],
  "lote_origen": "HARNESS-EKB-RECURRENCIA-20261228",
  "source_context": "Harness · diagnóstico de errores repetidos · 28/12/2026",
  "source_ref": "supabase://private/lf_harness_execution_escalation_v1#DISPATCH_UNCLAIMED/2026-12-28"
 },
 {
  "codigo": "D07-REQUIRED-SKILL-MISSING-001",
  "evidencia": "Recurrencia verificada: EXEC-PROFILE-GATE2-187A5E35625CBEBFF7DC8321, freno el 24/12/2026 18:25 Lima y STEP_REVALIDATED con esta receta a las 18:30."
 },
 {
  "codigo": "D07-REQUIRED-SKILL-MISSING-001",
  "evidencia": "Recurrencia verificada: EXEC-PROFILE-GATE2-ABDEECACE5C6E99E6FED28D8, freno el 27/12/2026 17:06 Lima. La receta se entregó y no se aplicó: la ejecución declara que la ruta de skill exige el contenido en un Issue público y que la vía privada solo admite respuesta y dictamen."
 }
]$lessons$::jsonb;
BEGIN
 IF encode(sha256(convert_to(pg_get_functiondef('public.lf_write_pipeline_ekb_v1(text,jsonb,text)'::regprocedure),'UTF8')),'hex')
  IS DISTINCT FROM 'ab007064d530ff88479add10411e8404c0de7107423bcc07f7db9251fef97b2a'
 THEN RAISE EXCEPTION 'API_DATA_CONTRACT_EKB_WRITER_DRIFT' USING HINT='Revisar el escritor vigente y recalificar antes de aplicar.'; END IF;
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_harness_failure_codes_ekb_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(records) LOOP
   code0:=item->>'codigo';
   expected:=CASE WHEN item ? 'causa_raiz' THEN 'NEW_ERROR' ELSE 'RECURRENCE' END;
   PERFORM pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||code0,0));
   -- La evidencia exacta prueba entrega previa: repetir la migración no suma otra vez.
   IF NOT EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=code0 AND strpos(k.evidencia,item->>'evidencia')>0) THEN
     receipt:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item,tr);
     IF receipt->>'classification' IS DISTINCT FROM expected OR receipt#>>'{readback,codigo}' IS DISTINCT FROM code0 OR receipt->>'event_id' IS NULL
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_EKB_WRITER_REJECTED:%',code0 USING HINT='Reconciliar con el recibo del escritor antes de reintentar.'; END IF;
   END IF;
 END LOOP;
 -- La ficha existía, pero su patrón era su propio nombre y nunca coincidía con el código que emite el freno.
 UPDATE public.lf_error_knowledge SET patron='BLOCK_SALY_MODULE_SCOPE',updated_at=clock_timestamp()
  WHERE codigo='PROFILE-SUBJECT-MUST-EXIST-BLOCKS-DEFINITION' AND patron='PROFILE-SUBJECT-MUST-EXIST-BLOCKS-DEFINITION';
 -- La receta no decía qué hacer cuando la ejecución usa la vía privada.
 UPDATE public.lf_error_knowledge SET updated_at=clock_timestamp(),prevencion=prevencion||' '||mark||
  ' Si la ejecución usa la vía privada, esa vía no invoca skills: no publicar el contenido para cumplir ni dar por hecha la skill con una corrida local. Si la skill no aplica al pedido, corregir la selección en su origen; si aplica, dejar la ejecución detenida con este motivo hasta que la vía privada admita la invocación.'
  WHERE codigo='D07-REQUIRED-SKILL-MISSING-001' AND strpos(prevencion,mark)=0;
 -- Cada código de freno debe llegar a una sola ficha activa con receta completa.
 SELECT count(*) INTO n FROM unnest(ARRAY['SCREEN_NOT_RESOLVED','PROFILE_EXECUTION_SERVER_VALIDATION_FAILED','PRIVATE_NATIVE_CONTINUATION_OR_BLOCKED',
   'DISPATCH_UNCLAIMED','BLOCK_SALY_MODULE_SCOPE','TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING']) c
  WHERE private.lf_d07_ekb_recipe_v1(jsonb_build_array(c),NULL,repeat('0',64))#>>'{repair,instruction}' IS NULL;
 IF n<>0 THEN RAISE EXCEPTION 'API_DATA_CONTRACT_EKB_RECIPE_READBACK_FAILED:%',n USING HINT='Un código no llega a una ficha única, activa y completa.'; END IF;
END $learning$;
COMMIT;
