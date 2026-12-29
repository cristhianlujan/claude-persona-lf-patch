-- Close current escalation atomically at the existing execution status transition; no historical reconciliation.
BEGIN;
DO $patch$
DECLARE
  fn text:=pg_get_functiondef('public.lf_operation_policy_snapshot_guard_v1()'::regprocedure);
  old0 text:=$old$END IF; RETURN NEW; END $old$;
  new0 text:=$new$END IF;
 -- Same lifecycle boundary as continuity_sweep / continuation_decide.
 -- Close only an alert on the execution leaving IN_PROGRESS; never scan history.
 IF OLD.status='IN_PROGRESS' AND NEW.status<>'IN_PROGRESS' THEN
   UPDATE private.lf_harness_execution_escalation_v1 a
   SET resolved_at=pg_catalog.clock_timestamp(),
       resolved_by=NEW.execution_id,
       resolution_evidence=pg_catalog.jsonb_build_object(
         'disposition',NEW.status,'execution_id',NEW.execution_id,
         'escalation_id',a.escalation_id,'cause_code',a.cause_code,
         'previous_status',OLD.status,'completed_at',NEW.completed_at,
         'source','public.lf_operation_execution.status')
   WHERE a.execution_id=NEW.execution_id AND a.resolved_at IS NULL;
 END IF;
 RETURN NEW; END $new$;
BEGIN
  IF (length(fn)-length(replace(fn,old0,'')))<>length(old0) THEN
    RAISE EXCEPTION 'SOURCE_PATCH_ANCHOR_DRIFT' USING HINT='Recover the exact current function and reconcile the existing patch anchor before retrying.';
  END IF;
  EXECUTE replace(fn,old0,new0);
END $patch$;
COMMIT;
