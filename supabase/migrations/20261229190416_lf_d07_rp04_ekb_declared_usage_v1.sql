-- Do not attribute a recorded-step correction to EKB without a declared use. No declaration channel currently exists.
BEGIN;
DO $patch$
DECLARE
  fn text:=pg_get_functiondef('private.lf_d07_recorded_step_append_v1(private.lf_execution_transition_receipts_v1,jsonb)'::regprocedure);
  old0 text:=$old$ ELSIF p_order->>'state'='STEP_REVALIDATED' AND p_order#>>'{ekb,repair,from_sha}'<>p_order->>'revalidated_evidence_sha256' THEN
   recipe0:=p_order#>'{ekb,repair}';
   p_order:=p_order||jsonb_build_object('ekb_used',recipe0||jsonb_build_object(
     'to_sha',p_order->>'revalidated_evidence_sha256',
     'observed_delta_ref',concat(recipe0->>'from_sha','...',p_order->>'revalidated_evidence_sha256')));$old$;
  new0 text:=$new$ ELSIF p_order->>'state'='STEP_REVALIDATED' THEN
   -- A different evidence hash proves a delta, not that the owner used a recipe.
   -- The current governed recorder has no explicit declared-use input.
   p_order:=p_order-'ekb_used';$new$;
BEGIN
  IF (length(fn)-length(replace(fn,old0,'')))<>length(old0) THEN
    RAISE EXCEPTION 'SOURCE_PATCH_ANCHOR_DRIFT' USING HINT='Recover the exact current function and reconcile the existing patch anchor before retrying.';
  END IF;
  EXECUTE replace(fn,old0,new0);
END $patch$;
COMMIT;
