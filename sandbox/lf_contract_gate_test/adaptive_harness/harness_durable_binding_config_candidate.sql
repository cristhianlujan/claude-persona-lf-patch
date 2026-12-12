-- Candidate metadata reader shared by admission and the leased adapter.
CREATE FUNCTION private.lf_harness_durable_recorder_config_v1(p_operation_code text)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $fn$
DECLARE n integer; b jsonb; f record;
BEGIN
 SELECT count(*) INTO n FROM public.lf_operation_contracts c WHERE c.operation_code=p_operation_code
  AND c.status='ACTIVE_ENFORCEMENT' AND c.allowed ? 'harness_durable_recorder';
 IF n<>1 THEN RETURN jsonb_build_object('ok',false,'code',CASE WHEN n=0 THEN 'HARNESS_DURABLE_BINDING_MISSING' ELSE 'HARNESS_DURABLE_BINDING_AMBIGUOUS' END); END IF;
 SELECT allowed->'harness_durable_recorder' INTO b FROM public.lf_operation_contracts c WHERE c.operation_code=p_operation_code
  AND c.status='ACTIVE_ENFORCEMENT' AND c.allowed ? 'harness_durable_recorder' AND c.contract_sha ~ '^[0-9a-f]{64}$';
 IF jsonb_typeof(b) IS DISTINCT FROM 'object' OR b->>'schema_version' IS DISTINCT FROM 'LF_HARNESS_DURABLE_RECORDER_BINDING_V1'
  OR coalesce(b->>'recorder','') !~ '^lf_record_[a-z0-9_]+_step_v[0-9]+$'
  OR coalesce(b->>'definition_sha256','') !~ '^[0-9a-f]{64}$'
  OR (b-ARRAY['schema_version','recorder','definition_sha256'])<>'{}'::jsonb THEN
  RETURN jsonb_build_object('ok',false,'code','HARNESS_DURABLE_BINDING_INVALID'); END IF;
 SELECT p.oid,p.proname,p.prosecdef,p.prorettype INTO f FROM pg_proc p JOIN pg_namespace ns ON ns.oid=p.pronamespace
  WHERE ns.nspname='public' AND p.oid=to_regprocedure(format('public.%I(text,text,text,jsonb,text)',b->>'recorder'));
 IF NOT FOUND OR f.prosecdef OR f.prorettype<>'jsonb'::regtype
  OR encode(sha256(convert_to(pg_get_functiondef(f.oid),'UTF8')),'hex') IS DISTINCT FROM b->>'definition_sha256' THEN
  RETURN jsonb_build_object('ok',false,'code','HARNESS_DURABLE_RECORDER_UNVERIFIED'); END IF;
 RETURN jsonb_build_object('ok',true,'binding',b,'recorder',f.proname,'effect_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION private.lf_harness_durable_recorder_config_v1(text) FROM PUBLIC,anon,authenticated,service_role;
