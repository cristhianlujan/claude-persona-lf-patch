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
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;

 -- Catalog metadata, not new executable rules. Preserve existing authority.
 INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion)
 VALUES
 ('API_DATA_CONTRACT_D07_CI_ORDER_IDENTITY_MISMATCH','MODULO.D07','Identidad de ejecución, paso o evento no coincide','Recuperar ejecución, cursor y evento exactos del recorder.'),
 ('API_DATA_CONTRACT_D07_CI_ORDER_OCCURRENCE_MISMATCH','MODULO.D07','Ocurrencia normativa no coincide con el mandato','Recuperar la ocurrencia registrada; no crear un evento nuevo.'),
 ('API_DATA_CONTRACT_D07_CI_ORDER_RECEIPT_INVALID','MODULO.D07','Recibo o hash de paquete normativo inválido','Releer los recibos canónicos de transición, CI y paquete.'),
 ('GOVERNANCE_APPROVAL_D07_CI_ORDER_NORMATIVE_INVALID','MODULO.D07','Orden normativa de reparación no autorizada','Releer CORREGIR y preservar cualquier BLOQUEAR del gate anterior.'),
 ('API_DATA_CONTRACT_D07_CI_ORDER_SUBJECT_MISMATCH','MODULO.D07','Sujeto exacto de CI no coincide','Recuperar la misma corrida de CI sin sustituir su pin.'),
 ('FRESHNESS_INVALIDATION_D07_CI_ORDER_SOURCE_INVALID','MODULO.D07','Fuente o evidencia G05 no válida','Releer fuente autenticada, G05 y sujeto; conservar fallos de lectura.'),
 ('API_DATA_CONTRACT_D07_CI_ORDER_ACTIONS_MISSING','MODULO.D07','Orden de reparación sin acciones correctivas','Recuperar todos los códigos y acciones del recibo normativo.'),
 ('API_DATA_CONTRACT_D07_CI_ORDER_ACTION_INVALID','MODULO.D07','Acción de reparación sin código o instrucción','Recuperar el código y acción completos en el índice señalado.'),
 ('API_DATA_CONTRACT_D07_CI_ORDER_INVALID','MODULO.D07','Proyección de la orden normativa rechazada','Releer el recibo exacto y todos los FAIL antes de reparar.'),
 ('DEPENDENCIES_D07_RECOVERY_PORT_UNAVAILABLE','MODULO.D07','Port competente de recuperación no acreditado','Recuperar adaptador del mismo carrier y su presupuesto; no fabricar autoridad.'),
 ('GOVERNANCE_APPROVAL_D07_ADMITTED_RECOVERY_UNVERIFIED','MODULO.D07','Admisión o readback de reparación no acreditados','Releer admisión, pin y evidencia del incidente sin reiniciar presupuesto.'),
 ('TIMEOUT_RETRY_D07_REPAIR_BUDGET_EXHAUSTED','MODULO.D07','Presupuesto de reparación agotado','Consumir disposición gobernada de bloqueo y conservar el ledger; no reintentar.'),
 ('FRESHNESS_INVALIDATION_D07_REPAIR_NOT_REVALIDATED','MODULO.D07','Reparación sin revalidación terminal acreditada','Recuperar checkpoint del motor y su siguiente acción autorizada.'),
 ('TIMEOUT_RETRY_D07_CI_REVALIDATION_REPAIR_REQUIRED','MODULO.D07','CI vuelve a exigir reparación después de revalidar','Reconciliar recibo y sucesión autorizada; no repetir sobre pin anterior.'),
 ('FRESHNESS_INVALIDATION_D07_CI_RETURN_UNVERIFIED','MODULO.D07','Retorno de CI sin éxito independiente acreditado','Releer nueva transición y evidencia G05 TERMINAL_PASS del sujeto exacto.'),
 ('API_DATA_CONTRACT_D07_CI_DIAGNOSTICS_REQUIRED','MODULO.D07','Diagnóstico de conocimiento incompleto','Recuperar códigos y familia causal antes de consultar EKB.'),
 ('DEPENDENCIES_D07_EKB_LOOKUP_FAILED','MODULO.D07','Consulta de conocimiento no acreditada','Recuperar lectura de la EKB existente y validar todos los resultados.'),
 ('GOVERNANCE_APPROVAL_D07_EKB_APPLICABILITY_REQUIRED','MODULO.D07','Aplicabilidad de conocimiento no juzgada','Evaluar cada coincidencia exacta frente al incidente actual antes de reparar.'),
 ('GOVERNANCE_APPROVAL_D07_EKB_PROOF_REQUIRED','MODULO.D07','Prueba gobernada de aprendizaje incompleta','Recuperar pin, revalidación terminal y propuesta aprobada del pipeline.'),
 ('API_DATA_CONTRACT_D07_EKB_CAUSE_CONFLICT','MODULO.D07','Conflicto con una causa registrada en EKB','Reconciliar patrón, causa, prevención y validación con el registro existente.'),
 ('GOVERNANCE_APPROVAL_D07_EKB_WRITER_REJECTED','MODULO.D07','Escritor gobernado de conocimiento rechazó la entrega','Verificar autoridad, recibo del escritor y evento antes de reintentar.'),
 ('API_DATA_CONTRACT_D07_EKB_READBACK_FAILED','MODULO.D07','Readback de conocimiento no coincide','Releer código, evidencia y frecuencia por la ruta existente.'),
 ('API_DATA_CONTRACT_D07_EKB_DUPLICATE','MODULO.D07','Causa o patrón duplicado en conocimiento','Reconciliar el registro existente antes de aplicar las semillas.'),
 ('GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED','MODULO.D07','Autoridad del Train para semillas ausente','Recuperar ejecución autorizada del Train para la migración exacta.')
 ON CONFLICT (codigo) DO NOTHING;
 IF (SELECT count(*) FROM plataforma.nucleo_errores
      WHERE codigo=ANY(ARRAY['API_DATA_CONTRACT_D07_CI_ORDER_IDENTITY_MISMATCH','API_DATA_CONTRACT_D07_CI_ORDER_OCCURRENCE_MISMATCH','API_DATA_CONTRACT_D07_CI_ORDER_RECEIPT_INVALID','GOVERNANCE_APPROVAL_D07_CI_ORDER_NORMATIVE_INVALID','API_DATA_CONTRACT_D07_CI_ORDER_SUBJECT_MISMATCH','FRESHNESS_INVALIDATION_D07_CI_ORDER_SOURCE_INVALID','API_DATA_CONTRACT_D07_CI_ORDER_ACTIONS_MISSING','API_DATA_CONTRACT_D07_CI_ORDER_ACTION_INVALID','API_DATA_CONTRACT_D07_CI_ORDER_INVALID','DEPENDENCIES_D07_RECOVERY_PORT_UNAVAILABLE','GOVERNANCE_APPROVAL_D07_ADMITTED_RECOVERY_UNVERIFIED','TIMEOUT_RETRY_D07_REPAIR_BUDGET_EXHAUSTED','FRESHNESS_INVALIDATION_D07_REPAIR_NOT_REVALIDATED','TIMEOUT_RETRY_D07_CI_REVALIDATION_REPAIR_REQUIRED','FRESHNESS_INVALIDATION_D07_CI_RETURN_UNVERIFIED','API_DATA_CONTRACT_D07_CI_DIAGNOSTICS_REQUIRED','DEPENDENCIES_D07_EKB_LOOKUP_FAILED','GOVERNANCE_APPROVAL_D07_EKB_APPLICABILITY_REQUIRED','GOVERNANCE_APPROVAL_D07_EKB_PROOF_REQUIRED','API_DATA_CONTRACT_D07_EKB_CAUSE_CONFLICT','GOVERNANCE_APPROVAL_D07_EKB_WRITER_REJECTED','API_DATA_CONTRACT_D07_EKB_READBACK_FAILED','API_DATA_CONTRACT_D07_EKB_DUPLICATE','GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED'])
        AND puerta='MODULO.D07' AND length(btrim(accion))>=10)<>24
 THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED' USING HINT='Reconcile existing error catalog metadata.'; END IF;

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
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_DUPLICATE:%',code0 USING HINT='Reconcile the existing cause and pattern before retrying.'; END IF;
   IF NOT EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=code0) THEN
     receipt:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item,tr);
     IF receipt->>'classification' IS DISTINCT FROM 'NEW_ERROR'
        OR receipt#>>'{readback,codigo}' IS DISTINCT FROM code0
        OR receipt#>>'{readback,source_ref}' IS DISTINCT FROM item->>'source_ref'
        OR receipt->>'event_id' IS NULL
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_WRITER_REJECTED:%',code0 USING HINT='Verify writer receipt and event.'; END IF;
   END IF;
   IF (SELECT count(*) FROM public.lf_error_knowledge k WHERE k.codigo=code0 AND k.patron=item->>'patron'
       AND k.causa_raiz=item->>'causa_raiz' AND k.prevencion=item->>'prevencion'
       AND k.validacion=item->>'validacion' AND k.root_cause_family=item->>'root_cause_family'
       AND upper(k.estado) IN ('ACTIVO','ACTIVE') AND strpos(k.evidencia,item->>'evidencia')>0)<>1
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED:%',code0 USING HINT='Compare original evidence, cause and prevention.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
