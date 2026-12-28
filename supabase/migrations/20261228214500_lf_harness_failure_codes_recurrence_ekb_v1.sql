-- Harness · dos fichas EKB existentes: repeticiones comprobadas, código reconocible y receta para la vía privada (28/12/2026).
-- Exige que las fichas originales ya existan: no crea ninguna.
-- Solo conocimiento: sin DDL, sin reglas nuevas y sin tocar ejecuciones. Escribe por lf_write_pipeline_ekb_v1.
BEGIN;
SET LOCAL search_path TO public,pg_catalog;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text; expected text; n int;
 mark constant text := '[VIA_PRIVADA_20261228]';
 items jsonb := $lessons$[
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
   AND e.target_code ~ '^[0-9]{14}_lf_harness_failure_codes_recurrence_ekb_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(items) LOOP
   code0:=item->>'codigo';
   expected:='RECURRENCE';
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
 SELECT count(*) INTO n FROM unnest(ARRAY['BLOCK_SALY_MODULE_SCOPE','TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING']) c
  WHERE private.lf_d07_ekb_recipe_v1(jsonb_build_array(c),NULL,repeat('0',64))#>>'{repair,instruction}' IS NULL;
 IF n<>0 THEN RAISE EXCEPTION 'API_DATA_CONTRACT_EKB_RECIPE_READBACK_FAILED:%',n USING HINT='Un código no llega a una ficha única, activa y completa.'; END IF;
END $learning$;
COMMIT;
