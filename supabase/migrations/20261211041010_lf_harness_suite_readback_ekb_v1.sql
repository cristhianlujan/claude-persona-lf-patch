-- Learning-only: verified repair #5756. No runtime, contract or execution changes.
BEGIN;
DO $ekb$
DECLARE
 code constant text := 'LF-PG-STABLE-SAME-TRANSACTION-SUITE-READBACK-001';
 tr public.lf_operation_execution%ROWTYPE;
BEGIN
 SELECT e.* INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
  AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
  AND e.target_code~'^[0-9]{14}_lf_harness_suite_readback_ekb_v1$'
  AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
  AND e.manifest->>'producer'='lf-migration-merge-train'
  AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'EKB_TRAIN_AUTHORITY_REQUIRED'; END IF;
 IF NOT EXISTS(SELECT FROM public.lf_qualification_receipts q JOIN public.lf_test_suite_runs s ON s.suite_run_id=q.suite_run_ids[1]
   WHERE q.qualification_id='55eae3dc-8b7f-4a45-a051-039394fea904' AND q.subject_code='EJECUCION_PERFIL_LF'
    AND q.revision_sha256='b78d19319f9a810a571819e0daef4bcd0e32eb3c223135e1e8b506fccb1103da'
    AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL
    AND s.status='PASSED' AND s.tests_total=15 AND s.tests_passed=15
    AND s.tests_failed=0 AND s.tests_blocked=0 AND s.tests_review_required=0
    AND (SELECT count(*) FROM public.lf_test_runs t WHERE t.suite_run_id=s.suite_run_id AND t.status='PASS')=15)
 THEN RAISE EXCEPTION 'EKB_QUALIFICATION_EVIDENCE_MISSING'; END IF;
 INSERT INTO transversal.error_knowledge
 (codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,pr,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
 VALUES(code,'TESTING','Readback de suite nueva falla al recalcular su revisión dentro de un filtro SQL',
 'En #5756 el bootstrap de calificación avanzó hasta readback; dos intentos de Train revirtieron la transacción. El segundo stack localizó lf_test_suite_revision_sha256_v1 línea 81: LF_TEST_SUITE_REVISION_MISSING durante la comparación en WHERE de una suite recién insertada.',
 'Confirmado: lookup de huella en el filtro de readback no encontró la suite dentro de la misma transacción. Hipótesis no aislada experimentalmente: evaluación anticipada por el planificador de una función STABLE con argumento constante y snapshot previo. No atribuir certeza a la hipótesis del planificador.',
 'LF_TEST_SUITE_REVISION_MISSING en lectura de catálogo recién escrito dentro de un filtro SQL',
 'Resolver la huella desde la fila visible antes de usarla, volver a leer tras ejecutar la matriz y comparar valores escalares. Conservar checks de identidad, conteos de casos, vigencia y rollback. No cambiar volatilidad global ni relajar el gate para resolver una falla local.',
 'Train 48709080908 y 48709566882 fallaron; commit 458861e955c0458c80bad5a8d02baecf44306718 separó lookup y comparación. Train 48710505159 SUCCESS; merge b5e3a47c8a0399d2cef8f212a9530da389e608d7. Readback: 15/15 PASS, revisión previa intacta, calificación vigente. La reparación está acreditada; la hipótesis exacta de snapshot sigue abierta.',
 'HIGH',1,'I05C3-B2','5756','ACTIVO',
 'https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/48709566882/job/149729151661 ; https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/48710505159',
 'DESIGN',ARRAY['GPT_NATIVE','CLAUDE_NATIVE','PROGRAMADOR'],'R2_NO_VE','PROCESS_DEPENDENT',
 'Adaptive Harness: creación de suite, calificación exacta, readback transaccional',
 'https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5756')
 ON CONFLICT(codigo) DO NOTHING;
 IF NOT EXISTS(SELECT FROM public.lf_error_knowledge e WHERE e.codigo=code AND e.validacion LIKE '%48710505159%'
   AND e.prevencion LIKE '%valores escalares%' AND e.causa_raiz LIKE '%Hipótesis no aislada%')
 THEN RAISE EXCEPTION 'EKB_READBACK_MISSING_OR_CONFLICTING'; END IF;
END $ekb$;
COMMIT;
