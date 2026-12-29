-- Evaluate source eligibility once per profile. Keep catalog shape, order and authority unchanged.
BEGIN;
DO $patch$
DECLARE
  fn text:=pg_get_functiondef('public.lf_profile_selector_catalog_v1()'::regprocedure);
  old0 text:=$old$    SELECT public.lf_profile_execution_source_eligibility_v1(a.codigo_activo) AS info
  ) src$old$;
  new0 text:=$new$    SELECT public.lf_profile_execution_source_eligibility_v1(a.codigo_activo) AS info
    OFFSET 0
  ) src$new$;
BEGIN
  IF (length(fn)-length(replace(fn,old0,'')))<>length(old0) THEN
    RAISE EXCEPTION 'SOURCE_PATCH_ANCHOR_DRIFT' USING HINT='Recover the exact current function and reconcile the existing patch anchor before retrying.';
  END IF;
  EXECUTE replace(fn,old0,new0);
END $patch$;
COMMIT;
