-- An execution is reserved independently of the component it may produce.
-- Do not treat a current revision as historical evidence for work already observed.
-- Preserve the existing qualified earlier-pin adapter, all ACLs and the append-only ledger.
BEGIN;
DO $delta$
DECLARE
 f regprocedure := 'public.lf_execution_admit_v1(text,jsonb)'::regprocedure;
 body text;
 anchor text := ' rev := coalesce(rev,public.lf_operation_revision_sha256_v1(e.operation_code));';
BEGIN
 SELECT pg_get_functiondef(f) INTO body;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM 'e42d9258921cbbda65c71617ccccef16'
    OR (length(body)-length(replace(body,anchor,'')))/length(anchor)<>1 THEN
  RAISE EXCEPTION 'HARNESS_PROGRESSIVE_ADMISSION_PREIMAGE_DRIFT';
 END IF;
 EXECUTE replace(body,anchor,$patch$
 -- A reservation with no work beyond initialization can be admitted now.
 -- A progressed execution without its earlier revision cannot be called an adoption.
 IF adopted AND rev IS NULL THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','HISTORICAL_ADMISSION_EVIDENCE_REQUIRED',
    'execution_id',p_execution_id,'check',chk);
 END IF;
 IF rev IS NULL THEN
  BEGIN
   rev := public.lf_operation_revision_sha256_v1(e.operation_code);
  EXCEPTION WHEN raise_exception THEN
   IF SQLERRM LIKE 'LF_OPERATION_REVISION_TARGET_MISSING:%' THEN
    RETURN jsonb_build_object('outcome','BLOCKED','code','OPERATION_REVISION_UNRESOLVED','check',chk);
   END IF;
   RAISE;
  END;
 END IF;$patch$);
END $delta$;
COMMIT;
