-- Harness · la ficha de citas sin resolver entrega la vía vigente: regla citada por su dirección, leída por el servidor (28/12/2026).
-- Exige que la ficha exista. Solo conocimiento: sin DDL, sin reglas y sin tocar ejecuciones. Escribe por lf_write_pipeline_ekb_v1.
BEGIN;
SET LOCAL search_path TO public,pg_catalog;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text; expected text; n int;
 mark constant text := '[CITA_DIRECTA_20261228]';
 items jsonb := $lessons$[
 {
  "codigo": "HARNESS-PROFILE-BOUND-EVIDENCE-RESOLUTION-001",
  "evidencia": "Recurrencia verificada: Procesos no podía citar una regla del núcleo directamente y EXEC-PROFILE-GATE2-42CCE05B4A3AE448C4F18E5B cerró con citas internas. Corregido en PR #8261, #8262 y #8267. Prueba real: EXEC-PROFILE-GATE2-B223B19A9CFE71AAF51DCA50 cerró 11/11 con tres reglas citadas por su dirección, sin skill y por la vía privada."
 }
]$lessons$::jsonb;
BEGIN
 IF encode(sha256(convert_to(pg_get_functiondef('public.lf_write_pipeline_ekb_v1(text,jsonb,text)'::regprocedure),'UTF8')),'hex')
  IS DISTINCT FROM 'ab007064d530ff88479add10411e8404c0de7107423bcc07f7db9251fef97b2a'
 THEN RAISE EXCEPTION 'API_DATA_CONTRACT_EKB_WRITER_DRIFT' USING HINT='Revisar el escritor vigente y recalificar antes de aplicar.'; END IF;
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_profile_rule_citation_ekb_v1$'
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
 -- La receta anterior no decía cómo citar una regla y dejaba la cita interna como salida.
 UPDATE public.lf_error_knowledge SET updated_at=clock_timestamp(),prevencion=prevencion||' '||mark||
  ' Una regla del núcleo se cita igual en todos los perfiles: por su dirección CODIGO@VERSION, con la forma exacta de docs/harness/consumo/correr_un_perfil.md. La lee el servidor, con o sin skill y también por la vía privada, si la ejecución sigue en curso, es de solo lectura y la regla es del mismo negocio. No reemplazarla por una cita interna. Si queda sin resolver, comprobar código, versión y negocio.'
  WHERE codigo='HARNESS-PROFILE-BOUND-EVIDENCE-RESOLUTION-001' AND strpos(prevencion,mark)=0;
 SELECT count(*) INTO n FROM public.lf_error_knowledge WHERE codigo='HARNESS-PROFILE-BOUND-EVIDENCE-RESOLUTION-001' AND strpos(prevencion,mark)>0;
 IF n<>1 THEN RAISE EXCEPTION 'API_DATA_CONTRACT_EKB_RECIPE_READBACK_FAILED:%',n USING HINT='La ficha debe existir una sola vez con la receta nueva.'; END IF;
END $learning$;
COMMIT;
