-- Preserve terminal execution receipts. A stale recorded-evidence order is
-- not a transport timeout once its owning execution is no longer active.
-- Same existing recovery and sweep; no new states, dispatches, or authority.
BEGIN;
DO $patch$
DECLARE
 rec regprocedure := 'public.lf_d07_recorded_step_recovery_v1(text,text,text,text,text)'::regprocedure;
 sweep regprocedure := 'public.lf_harness_dispatch_enqueue_v1(integer)'::regprocedure;
 rec_src text; rec_ddl text; sweep_src text; sweep_ddl text;
 rec_old constant text := $old$ IF state0 IN ('OFFERED','DISPATCHED') AND (ord->>'deadline')::timestamptz<=now0 THEN$old$;
 rec_new constant text := $new$ IF state0 IN ('OFFERED','DISPATCHED') AND (ord->>'deadline')::timestamptz<=now0 THEN
  -- The locked execution is authoritative; never append a false expiry after terminality.
  IF e.status IS DISTINCT FROM 'IN_PROGRESS' THEN RETURN NULL; END IF;$new$;
 sweep_old constant text := $old$ FOR due IN SELECT r.execution_id,r.step_id,r.decision_material FROM private.lf_execution_transition_receipts_v1 r
   WHERE r.decision_material ? 'd07_step_recovery'$old$;
 sweep_new constant text := $new$ FOR due IN SELECT r.execution_id,r.step_id,r.decision_material
   FROM private.lf_execution_transition_receipts_v1 r JOIN public.lf_operation_execution e USING(execution_id)
   WHERE e.status='IN_PROGRESS' AND r.decision_material ? 'd07_step_recovery'$new$;
BEGIN
 SELECT prosrc,pg_get_functiondef(oid) INTO STRICT rec_src,rec_ddl FROM pg_proc WHERE oid=rec;
 SELECT prosrc,pg_get_functiondef(oid) INTO STRICT sweep_src,sweep_ddl FROM pg_proc WHERE oid=sweep;
 IF encode(sha256(convert_to(rec_src,'UTF8')),'hex') IS DISTINCT FROM
    '3afb6d25238857220d5966368e94de7102fed0f95e632bf1caa67a04a1a110fd'
    OR cardinality(string_to_array(rec_src,rec_old))<>2 THEN
  RAISE EXCEPTION 'D07_TERMINAL_RECOVERY_PREIMAGE_DRIFT';
 END IF;
 IF encode(sha256(convert_to(sweep_src,'UTF8')),'hex') IS DISTINCT FROM
    '0c9406e5210b051a9073126014da65167de59c642fe9a50310cae49b1cfb5e51'
    OR cardinality(string_to_array(sweep_src,sweep_old))<>2 THEN
  RAISE EXCEPTION 'D07_TERMINAL_SWEEP_PREIMAGE_DRIFT';
 END IF;
 EXECUTE replace(rec_ddl,rec_old,rec_new);
 EXECUTE replace(sweep_ddl,sweep_old,sweep_new);
END $patch$;
COMMIT;
