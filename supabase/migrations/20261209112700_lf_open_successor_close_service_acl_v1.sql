-- #5619: least-privilege fix for the existing service-role close readback.
BEGIN;
DO $preflight$
DECLARE tr text; f record;
BEGIN
 SELECT min(e.execution_id) INTO tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code~'^[0-9]{14}_lf_open_successor_close_service_acl_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql' AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id') HAVING count(*)=1;
 IF tr IS NULL OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN RAISE EXCEPTION 'SUCCESSOR_ACL_TRAIN_AUTHORITY_REQUIRED'; END IF;
 FOR f IN SELECT * FROM (VALUES ('public.lf_open_successor_effect_readback_v1(text,text,text,jsonb)'::regprocedure,'1f23fb4c4bef1bdbab9c30b15cc25088'),
 ('public.lf_open_successor_binding_valid_v1(text,text)'::regprocedure,'27b4cb85e7c8b111cf8ad679cf0636ca'),
 ('public.lf_open_successor_ledger_sha256_v1(text,boolean)'::regprocedure,'acef6aadee039b2bef2cd5a839d31573')) a(fn,expected_md5) LOOP
  IF md5(pg_get_functiondef(f.fn)) IS DISTINCT FROM f.expected_md5
   OR (SELECT prosecdef OR provolatile<>'s' FROM pg_proc WHERE oid=f.fn)
   OR has_function_privilege('service_role',f.fn,'EXECUTE')
   OR has_function_privilege('authenticated',f.fn,'EXECUTE')
   OR has_function_privilege('anon',f.fn,'EXECUTE')
  THEN RAISE EXCEPTION 'SUCCESSOR_ACL_PREIMAGE_DRIFT:%',f.fn; END IF;
 END LOOP;
END $preflight$;
GRANT EXECUTE ON FUNCTION public.lf_open_successor_effect_readback_v1(text,text,text,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.lf_open_successor_binding_valid_v1(text,text) TO service_role;
GRANT EXECUTE ON FUNCTION public.lf_open_successor_ledger_sha256_v1(text,boolean) TO service_role;
DO $verify$
DECLARE f record;
BEGIN
 FOR f IN SELECT * FROM (VALUES ('public.lf_open_successor_effect_readback_v1(text,text,text,jsonb)'::regprocedure,'1f23fb4c4bef1bdbab9c30b15cc25088'),
 ('public.lf_open_successor_binding_valid_v1(text,text)'::regprocedure,'27b4cb85e7c8b111cf8ad679cf0636ca'),
 ('public.lf_open_successor_ledger_sha256_v1(text,boolean)'::regprocedure,'acef6aadee039b2bef2cd5a839d31573')) a(fn,expected_md5) LOOP
  IF md5(pg_get_functiondef(f.fn)) IS DISTINCT FROM f.expected_md5
   OR NOT has_function_privilege('service_role',f.fn,'EXECUTE')
   OR has_function_privilege('authenticated',f.fn,'EXECUTE')
   OR has_function_privilege('anon',f.fn,'EXECUTE')
   OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid=f.fn AND a.grantee=0 AND a.privilege_type='EXECUTE')
  THEN RAISE EXCEPTION 'SUCCESSOR_ACL_READBACK:%',f.fn; END IF;
 END LOOP;
END $verify$;
COMMIT;
