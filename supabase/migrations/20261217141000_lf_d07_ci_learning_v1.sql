-- D07c.3. Historical transport findings only. No activation, schema or grant change.
BEGIN;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_d07_ci_learning_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'D07_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;

 FOR item IN SELECT jsonb_build_object(
   'codigo',replace(pattern,'_','-'),'patron',pattern,'categoria','TRANSPORT','titulo',title,
   'descripcion',description,'causa_raiz',cause,'prevencion',prevention,'validacion',validation,
   'severidad','High','lifecycle_phase','IMPLEMENTATION','consumer_role',jsonb_build_array('GPT_NATIVE','CLAUDE_NATIVE'),
   'root_cause_family','R5_EROSION_PROCESO','detectability','LOUD_EARLY',
   'source_context','Harness PG17. Verified historical carrier recovery only.',
   'source_ref','https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/'||run_id,
   'evidencia',proof,'lote_origen','D07c.3')
 FROM (VALUES
 ('ARTIFACT_CARRIER_SCOPE_UNATTESTED','Alcance de archivo histórico no acreditado',
  'Fallo de continuidad tras una admisión histórica con cero consumos.',
  'La configuración anterior no se podía reconstruir a partir del archivo de la ejecución admitida.',
  'Comprobar el archivo autenticado y el pin anterior antes de autorizar una corrección de configuración de uso cero.',
  'Exigir NATIVE_MANDATE_CONFIG_ZERO_USE_CORRECTION, continuidad de presupuesto y rechazo de un archivo con uso.',
  '50019234635','PR #6055 b9fda5139558a311e869a16c3f5ce47e130d361c, previous run 50006922498, receipt eb8fbdcd55dadea1d07d36976e196af0cba42641d7c3ca034caa8ed78dc5adf7'),
 ('NATIVE_SOURCE_WORKTREE_MISMATCH','Fuente inmutable modificada antes de la admisión',
  'El receptor rechazó los bytes locales al compararlos con el objeto del commit.',
  'Se incluyó el transporte que el workflow modifica con un parche en la lista de fuentes inmutables.',
  'Fijar el parche inmutable y las pruebas. Revisar el diff del transporte y conservar la igualdad de bytes.',
  'Rechazar bytes alterados y verificar la traza previa a admisión, CLAIM, EVALUATE y recibo del mismo HEAD.',
  '50057500851','PR #6058 a6d70b94f3e4a05a466926b02cae7d235f031e6c, failed job 154240505323, receipt 5f4b2dc1461494f514320079eb1e6b1877bad01ea775a12cd6a28b685add7290')
 ) AS seeds(pattern,title,description,cause,prevention,validation,run_id,proof)
 LOOP
   code0:=item->>'codigo';
   PERFORM pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||code0,0));
   IF EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo<>code0
       AND (k.patron=item->>'patron' OR k.causa_raiz=item->>'causa_raiz'))
   THEN RAISE EXCEPTION 'D07_EKB_DUPLICATE:%',code0 USING HINT='Reconcile the existing cause and pattern before retrying.'; END IF;
   IF NOT EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=code0) THEN
     receipt:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item,tr);
     IF receipt->>'classification' IS DISTINCT FROM 'NEW_ERROR'
        OR receipt#>>'{readback,codigo}' IS DISTINCT FROM code0
        OR receipt#>>'{readback,source_ref}' IS DISTINCT FROM item->>'source_ref'
        OR receipt->>'event_id' IS NULL
     THEN RAISE EXCEPTION 'D07_EKB_WRITER_REJECTED:%',code0 USING HINT='Verify writer receipt and event.'; END IF;
   END IF;
   IF (SELECT count(*) FROM public.lf_error_knowledge k WHERE k.codigo=code0 AND k.patron=item->>'patron'
       AND k.causa_raiz=item->>'causa_raiz' AND k.prevencion=item->>'prevencion'
       AND k.validacion=item->>'validacion' AND k.root_cause_family=item->>'root_cause_family'
       AND upper(k.estado) IN ('ACTIVO','ACTIVE') AND strpos(k.evidencia,item->>'evidencia')>0)<>1
   THEN RAISE EXCEPTION 'D07_EKB_READBACK_FAILED:%',code0 USING HINT='Compare original evidence, cause and prevention.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
