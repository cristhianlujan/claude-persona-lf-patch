-- Correct the native consumer to the canonical init producer's exact evidence reference.
-- No fallback aliases, no change to identity, Router, pins, or operation revision.
BEGIN;
DO $patch$
DECLARE f constant regprocedure:='public.lf_profile_execution_begin_from_handoff_v1(jsonb,text,text,text,text,text,text,jsonb)'::regprocedure;
 body text;
 anchor constant text:=$old$x.evidence_ref='supabase://public/lf_operation_execution/'||p_execution_id$old$;
 patch constant text:=$new$x.evidence_ref='supabase://public.lf_operation_execution/'||p_execution_id$new$;
BEGIN
 body:=pg_get_functiondef(f);
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM '782733e58a9fac573cb602745399fbbf'
 OR (length(body)-length(replace(body,anchor,'')))/length(anchor)<>1
 THEN RAISE EXCEPTION 'NATIVE_INIT_REFERENCE_PREIMAGE_DRIFT'; END IF;
 IF position('''supabase://public.lf_operation_execution/''' IN pg_get_functiondef('public.lf_profile_execution_begin_v1(text,text,text,text,text,text,text,jsonb)'::regprocedure))=0
 THEN RAISE EXCEPTION 'NATIVE_INIT_REFERENCE_PRODUCER_DRIFT'; END IF;
 EXECUTE replace(body,anchor,patch);
END $patch$;
COMMIT;
