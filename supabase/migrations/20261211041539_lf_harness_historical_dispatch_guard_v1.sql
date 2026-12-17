-- Match the existing progressive admission ceiling before dispatching old unpinned work.
-- No historical pin, lease, handoff or operation revision is written by this migration.
BEGIN;
DO $delta$
DECLARE f regprocedure; body text; anchor text; patch text;
BEGIN
 f:='public.lf_execution_continuation_decide_v1(text)'::regprocedure;
 body:=pg_get_functiondef(f);
 anchor:=$old$ IF rev.seq IS NULL THEN RETURN out||jsonb_build_object('decision','ADMIT_REQUIRED','code','EXECUTION_NOT_PINNED'); END IF;$old$;
 patch:=$new$ IF rev.seq IS NULL THEN
  IF EXISTS(SELECT 1 FROM public.lf_operation_execution_steps x WHERE x.execution_id=p_execution_id AND x.step_id<>'init_execution') THEN
   -- Same earlier-pin adapter already used by lf_execution_admit_v1; no new authority.
   cur_rev:=NULL;
   IF to_regprocedure('public.lf_creator_pinned_revision_read_v1(text)') IS NOT NULL THEN
    BEGIN cur_rev:=public.lf_creator_pinned_revision_read_v1(p_execution_id);
    EXCEPTION WHEN OTHERS THEN cur_rev:=NULL; END;
   END IF;
   IF coalesce(cur_rev,'') !~ '^[0-9a-f]{64}$' THEN
    RETURN out||jsonb_build_object('decision','NOT_CONTINUABLE','code','HISTORICAL_ADMISSION_EVIDENCE_REQUIRED');
   END IF;
  END IF;
  RETURN out||jsonb_build_object('decision','ADMIT_REQUIRED','code','EXECUTION_NOT_PINNED');
 END IF;$new$;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM 'af12c6d8a01afa9e8845449603bf526a'
 OR (length(body)-length(replace(body,anchor,'')))/length(anchor)<>1
 THEN RAISE EXCEPTION 'HISTORICAL_DISPATCH_DECISION_PREIMAGE_DRIFT'; END IF;
 EXECUTE replace(body,anchor,patch);

 f:='public.lf_harness_continuity_sweep_v1(integer)'::regprocedure;
 body:=pg_get_functiondef(f);
 anchor:=$old$    WHEN (cur->>'pending')::int=0 THEN 'CLOSE_PENDING'
    WHEN blk_step IS NOT NULL THEN 'BLOCKED_ACCREDITED'$old$;
 patch:=$new$    WHEN blk_step IS NOT NULL THEN 'BLOCKED_ACCREDITED'
    WHEN dec->>'code'='HISTORICAL_ADMISSION_EVIDENCE_REQUIRED' THEN 'HISTORICAL_EVIDENCE_REQUIRED'
    WHEN (cur->>'pending')::int=0 THEN 'CLOSE_PENDING'$new$;
 IF (length(body)-length(replace(body,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'HISTORICAL_DISPATCH_SWEEP_PREIMAGE_DRIFT'; END IF;
 body:=replace(body,anchor,patch);
 anchor:=$old$CASE WHEN dec IS NOT NULL THEN dec->>'decision'<>'ADMIT_REQUIRED' END$old$;
 patch:=$new$CASE WHEN dec IS NOT NULL THEN (private.lf_execution_pin_current_v1(e.execution_id,'OPERATION_REVISION')).seq IS NOT NULL END$new$;
 IF (length(body)-length(replace(body,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'HISTORICAL_DISPATCH_SWEEP_PIN_PREIMAGE_DRIFT'; END IF;
 body:=replace(body,anchor,patch);
 anchor:=$old$CASE WHEN cls='BLOCKED_ACCREDITED' THEN blk_code END$old$;
 patch:=$new$CASE WHEN cls='BLOCKED_ACCREDITED' THEN blk_code WHEN cls='HISTORICAL_EVIDENCE_REQUIRED' THEN dec->>'code' END$new$;
 IF (length(body)-length(replace(body,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'HISTORICAL_DISPATCH_SWEEP_CODE_PREIMAGE_DRIFT'; END IF;
 EXECUTE replace(body,anchor,patch);

 f:='public.lf_harness_dispatch_claim_v1(text,text)'::regprocedure;
 body:=pg_get_functiondef(f);
 anchor:=$old$ UPDATE private.lf_harness_dispatch_v1 SET status='CLAIMED',claimed_by=p_owner,claimed_at=clock_timestamp() WHERE dispatch_id=d.dispatch_id;$old$;
 patch:=$new$ -- A queued item may predate the new guard. Recheck before claiming.
 IF public.lf_execution_continuation_decide_v1(d.execution_id)->>'code'='HISTORICAL_ADMISSION_EVIDENCE_REQUIRED' THEN
  UPDATE private.lf_harness_dispatch_v1 SET status='SUPERSEDED',closed_at=clock_timestamp() WHERE dispatch_id=d.dispatch_id;
  RETURN jsonb_build_object('outcome','BLOCKED','code','HISTORICAL_ADMISSION_EVIDENCE_REQUIRED','execution_id',d.execution_id);
 END IF;
 UPDATE private.lf_harness_dispatch_v1 SET status='CLAIMED',claimed_by=p_owner,claimed_at=clock_timestamp() WHERE dispatch_id=d.dispatch_id;$new$;
 IF (length(body)-length(replace(body,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'HISTORICAL_DISPATCH_CLAIM_PREIMAGE_DRIFT'; END IF;
 EXECUTE replace(body,anchor,patch);
END $delta$;
COMMIT;
