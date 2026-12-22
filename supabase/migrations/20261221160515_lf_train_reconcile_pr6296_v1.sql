-- #6296: HTTP 502 tras APPLY en 50827267645. El Train 50827753594 leyó la misma
-- versión, pasó parity y fusionó sin APPLY. Solo falta verify -> close -> receipt.
DO $reconcile$
DECLARE
  original constant text := 'EXEC-DB-TRAIN-PR6296-20261221145237-R50827267645';
  version_id constant text := '20261221145237';
  migration_name constant text := 'lf_profile_evidence_apply_c9c439ab202fd9c20e2fdebf';
  source_hash constant text := '3af70391041de0132fac69185b2b7b62bc01fa9e0d628dd53621c0691076db0a';
  approved_head constant text := '7bc93bcae42bb3479e7a0c4661dd100765869c8b';
  merged constant text := '5c5244cefae90237aac11147a492eeb7ca194939';
  run_id text; actor text; owner_id text; lease jsonb; ledger jsonb;
  prior public.lf_operation_execution%ROWTYPE;
  effect public.lf_operation_effect_guard%ROWTYPE;
  result jsonb; proof jsonb;
BEGIN
  SELECT e.manifest->>'train_run_id' INTO STRICT run_id
  FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
    AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.status='IN_PROGRESS'
    AND e.target_code ~ '^[0-9]{14}_lf_train_reconcile_pr6296_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
    AND public.lf_router_downstream_authority_validate_v1(e.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID';
  actor := 'LF-MIGRATION-TRAIN-RUN-'||run_id;
  owner_id := 'lf-migration-train-'||run_id;

  SELECT e.* INTO STRICT prior FROM public.lf_operation_execution e
  WHERE e.execution_id=original AND e.operation_code='ACTUALIZACION_DB_LF'
    AND e.target_type='MIGRATION' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
    AND e.target_code=version_id||'_'||migration_name
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.request_sha256=source_hash AND e.manifest->>'head_sha'=approved_head
    AND e.manifest->>'pr'='6296' AND e.manifest->>'train_run_id'='50827267645'
  FOR UPDATE;
  IF prior.status='COMPLETED' AND prior.manifest#>>'{closure_evidence,merge_sha}'=merged
     AND EXISTS (SELECT FROM public.lf_eventos WHERE evento_tipo='MIGRATION_TRAIN_RECEIPT_RECORDED'
       AND entidad_codigo=original AND payload#>>'{receipt,terminal_status}'='COMPLETED') THEN RETURN; END IF;
  IF prior.status IS DISTINCT FROM 'IN_PROGRESS' OR (prior.lease_expires_at<=clock_timestamp()) IS NOT TRUE
  THEN RAISE EXCEPTION 'TRAIN_EXEC_RESUME_LEASE_FAILED' USING HINT='Releer el estado y respetar el lease original.'; END IF;
  SELECT jsonb_build_object('version',m.version,'name',m.name) INTO STRICT ledger
    FROM supabase_migrations.schema_migrations m WHERE m.version=version_id AND m.name=migration_name;
  SELECT g.* INTO STRICT effect FROM public.lf_operation_effect_guard g
    WHERE g.execution_id=original AND g.effect_scope='MIGRATION:'||version_id
      AND g.effect_request_sha256=source_hash AND g.state='SUCCEEDED'
      AND g.receipt#>>'{apply_receipt,ledger_version}'=version_id
      AND g.receipt#>>'{apply_receipt,ledger_name}'=migration_name;

  lease := public.fn_lf_operation_acquire_lease_v1(original,owner_id,3600,actor);
  IF lease->>'result' IS DISTINCT FROM 'LEASE_ACQUIRED' THEN
    RAISE EXCEPTION 'TRAIN_EXEC_RESUME_LEASE_FAILED:%',lease USING HINT='Comprobar el titular y la vigencia de la reserva.';
  END IF;
  proof := jsonb_build_object(
    'db_write_transport_readback',ledger,
    'ekb_closeout',jsonb_build_object('status','TRAIN_CLOSED','prevention_rules',
      jsonb_build_array('PRV-CI-009','PRV-DB-GIT-FIRST-PERSISTENT-OBJECT-001','PRV-SQL-001','PRV-SQL-007','PRV-SQL-012','PRV-RTE-006'),
      'source_ref','PROFILE-RENEWAL-MERGE-RESUME-001'),
    'operation_effect_guard_reservation',jsonb_build_object('effect_scope',effect.effect_scope,
      'dispatch_key',effect.dispatch_key,'effect_request_sha256',effect.effect_request_sha256),
    'readback',jsonb_build_object('main_merge_sha',merged,'target_path',prior.target_path,'in_main',true),
    'regression_or_parity',jsonb_build_object('migration_source_parity','PASS','merge_run_id','50827753594'),
    'verified',true,'producer','lf-migration-merge-train','train_run_id',run_id);
  result := public.lf_record_db_operation_step_v1(original,'verify',actor||':verify',proof,actor);
  IF result->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' OR result->>'status' IS DISTINCT FROM 'PASS_CLEAN' THEN
    RAISE EXCEPTION 'TRAIN_EXEC_STEP_NOT_CLEAN:%',result USING HINT='Releer la evidencia de verify sin repetir el efecto.';
  END IF;
  result := public.lf_close_db_operation_execution_v1(original,owner_id,(lease->>'lease_fence')::bigint,
    jsonb_build_object('train_run_id',prior.manifest->>'train_run_id','pr',6296,'merge_sha',merged,
      'ledger',ledger,'parity','PASS','merge_run_id','50827753594','reconciliation_run_id',run_id),actor);
  IF result->>'result' IS DISTINCT FROM 'EXECUTION_COMPLETED' THEN
    RAISE EXCEPTION 'TRAIN_EXEC_CLOSE_FAILED:%',result USING HINT='Revisar los pasos y el efecto de la reserva original.';
  END IF;
  result := public.lf_record_migration_train_receipt_v1(original,jsonb_build_object(
    'label','ready-to-merge','authorized_by','cristhianlujan','github_actor','cristhianlujan',
    'triggering_actor','cristhianlujan','run_attempt','1','authorized_head',approved_head,
    'final_head',approved_head,'main_before','32aed281535d59a3056d0f6f45db3c13e49575c8',
    'diff_class','NO_CHANGE','diff_unexpected_paths','[]'::jsonb,
    'diff_note','PR 6296, apply 50827267645, merge 50827753594, close '||run_id),actor);
  IF result->>'outcome' IS DISTINCT FROM 'TRAIN_RECEIPT_RECORDED' THEN
    RAISE EXCEPTION 'TRAIN_EXEC_RECEIPT_FAILED:%',result USING HINT='Releer el recibo único por execution_id.';
  END IF;
END
$reconcile$;
