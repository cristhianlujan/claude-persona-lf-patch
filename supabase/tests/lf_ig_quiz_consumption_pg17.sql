-- Transactional readback after the quiz consumption migration, before projecting V2.
DO $verification$
DECLARE
  failed text[]:='{}';
  v2 constant text:='TS-IG-OP-ADMISSION-V2';
  fp text;
BEGIN
  IF current_setting('server_version_num')::int/10000<>17 OR current_setting('listen_addresses')<>'' THEN
    RAISE EXCEPTION 'PG17_ISOLATED_ONLY'; END IF;
  SELECT public.lf_test_suite_revision_sha256_v1(v2) INTO fp;
  IF fp IS DISTINCT FROM 'dbad40accadbbb95749db209c4102ae8d6ba70715b89e8aee890ac0bf977d3a8'
      OR public.lf_test_suite_revision_sha256_v1('TS-IG-OP-ADMISSION-V1') IS DISTINCT FROM '6a7ff2520973acf949452c71c422fed16e0d36970d192a83e1d204a77a4f9a8c'
    THEN failed:=array_append(failed,'Check that only the quiz has the new engine revision'); END IF;
  IF EXISTS (SELECT FROM public.lf_test_suite_runs WHERE suite_code=v2)
    OR NOT EXISTS (SELECT FROM public.lf_test_requirement_bindings WHERE suite_code=v2
        AND status='CANDIDATO' AND NOT independent_review_required AND required AND rollback_required)
    THEN failed:=array_append(failed,'The migration must leave the quiz inactive and unassessed'); END IF;
  IF cardinality(failed)>0 THEN RAISE EXCEPTION '%',array_to_string(failed,' | '); END IF;
END $verification$;
