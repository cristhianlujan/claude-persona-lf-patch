BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_p5_creator_admission_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'P5C_TRAIN_AUTHORITY_REQUIRED' USING HINT='Recover the exact authorized Train execution.'; END IF;
END $authority$;


DO $preflight$
DECLARE failures jsonb;
BEGIN
 SELECT jsonb_agg(jsonb_build_object('function', f.signature, 'expected', f.expected, 'observed', h.actual))
 INTO failures
 FROM (VALUES
  ('public.lf_harness_agent_resolve_v1(text,text,text,jsonb)','3fd640dcdbd6a10186b14f362dda3ff477421fe8288015cbc960449b56f8efd9'),
  ('private.lf_lifecycle_creator_generic_qualified_v1(text,text,jsonb)','512b3ddf07a74aa5517e6aa64f1f19050faea52837a1970cad71a43f47ea3067'),
  ('private.lf_p5_caller_v1(public.lf_operation_execution,jsonb)','61347155fba0a6b842f5328691a0ab30f74d1ba081afed573da364ecebfcb256')
 ) f(signature, expected)
 LEFT JOIN LATERAL (
  SELECT encode(sha256(convert_to(p.prosrc,'UTF8')),'hex') AS actual
  FROM pg_proc p WHERE p.oid=to_regprocedure(f.signature)
 ) h ON true
 WHERE h.actual IS DISTINCT FROM f.expected;
 IF failures IS NOT NULL THEN
  RAISE EXCEPTION 'P5C_PREDECESSOR_DRIFT %', failures USING HINT='Reconcile the deployed definitions and replay P5 before applying.';
 END IF;
END $preflight$;

-- OIDC attests continuation. The original creation method stays on the execution.
-- Bind, claim, result and resolution reuse the same qualified Creator boundary.
CREATE OR REPLACE FUNCTION private.lf_p5_caller_v1(e public.lf_operation_execution, p_caller jsonb)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce(p_caller->>'method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
 AND (p_caller->>'method'=e.manifest->>'governed_caller_method'
  OR CASE WHEN e.operation_code='CREACION_PERFIL_LF'
       AND e.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1'
       AND e.manifest->>'router_governed_caller_code'='CALLER-GHA-NATIVE-PROFILE-CREATE-V1'
       AND e.manifest @> '{"promotion_allowed":false,"runtime_write_executed":false,"automatic_impact_authorized":false}'::jsonb
       AND p_caller->>'method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
       AND p_caller->>'repository'=e.manifest->>'caller_repository'
       AND p_caller->>'workflow_ref'=e.manifest->>'caller_workflow_ref'
       AND p_caller->>'workflow_sha' ~ '^[0-9a-f]{40}
 AND p_caller->>'repository'=e.manifest->>'caller_repository' AND coalesce(p_caller->>'repository','')<>''
 AND p_caller->>'workflow_ref'=e.manifest->>'caller_workflow_ref' AND coalesce(p_caller->>'workflow_ref','')<>''
 AND p_caller->>'workflow_sha' ~ '^[0-9a-f]{40}$' AND p_caller->>'run_id' ~ '^[0-9]{1,30}$',false)
$function$
 AND p_caller->>'run_id' ~ '^[0-9]{1,30}
 AND p_caller->>'repository'=e.manifest->>'caller_repository' AND coalesce(p_caller->>'repository','')<>''
 AND p_caller->>'workflow_ref'=e.manifest->>'caller_workflow_ref' AND coalesce(p_caller->>'workflow_ref','')<>''
 AND p_caller->>'workflow_sha' ~ '^[0-9a-f]{40}$' AND p_caller->>'run_id' ~ '^[0-9]{1,30}$',false)
$function$

      THEN private.lf_lifecycle_creator_generic_qualified_v1(
        e.execution_id,(private.lf_execution_pin_current_v1(e.execution_id,'OPERATION_REVISION')).pin_sha256,p_caller)
      ELSE false END)
 AND p_caller->>'repository'=e.manifest->>'caller_repository' AND coalesce(p_caller->>'repository','')<>''
 AND p_caller->>'workflow_ref'=e.manifest->>'caller_workflow_ref' AND coalesce(p_caller->>'workflow_ref','')<>''
 AND p_caller->>'workflow_sha' ~ '^[0-9a-f]{40}$' AND p_caller->>'run_id' ~ '^[0-9]{1,30}$',false)
$function$;

CREATE OR REPLACE FUNCTION public.lf_harness_agent_resolve_v1(p_execution_id text, p_lane text, p_owner text, p_caller jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution; pin private.lf_execution_pins_v1; r jsonb:='{"verdict":"PASS","domains":{},"failures":[],"failure_count":0,"domains_not_run":[]}';
 result0 jsonb; a record; candidate jsonb; count0 integer:=0; bound boolean;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 pin:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
 IF e.execution_id IS NULL OR e.status IS DISTINCT FROM 'IN_PROGRESS'
    OR (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NULL THEN
  r:=private.lf_agent_report_add_v1(r,'execution','GOVERNANCE_APPROVAL_AGENT_EXECUTION_UNATTESTED');
 ELSE r:=jsonb_set(r,ARRAY['domains','execution'],'"PASS"',true); END IF;
 IF p_caller->>'method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
    OR coalesce(p_caller->>'repository','')='' OR p_caller->>'repository' IS DISTINCT FROM e.manifest->>'caller_repository'
    OR coalesce(p_caller->>'workflow_ref','')='' OR p_caller->>'workflow_ref' IS DISTINCT FROM e.manifest->>'caller_workflow_ref'
    OR (p_caller->>'method' IS DISTINCT FROM e.manifest->>'governed_caller_method'
        AND NOT private.lf_p5_caller_v1(e,p_caller))
    OR coalesce(p_caller->>'workflow_sha','') !~ '^[0-9a-f]{40}$'
    OR coalesce(p_caller->>'run_id','') !~ '^[0-9]{1,30}$' THEN
  r:=private.lf_agent_report_add_v1(r,'caller','GOVERNANCE_APPROVAL_AGENT_CALLER_MISMATCH');
 ELSE r:=jsonb_set(r,ARRAY['domains','caller'],'"PASS"',true); END IF;
 bound:=pin.seq IS NOT NULL AND pin.pin_sha256=private.lf_sha256_jsonb_v1(jsonb_build_object('lane',pin.pin_key,'owner',pin.pin_payload->>'owner'));
 IF bound IS NOT TRUE OR pin.pin_key IS DISTINCT FROM p_lane OR coalesce(p_lane,'')='' THEN
  r:=private.lf_agent_report_add_v1(r,'lane','GOVERNANCE_APPROVAL_AGENT_LANE_MISMATCH');
 ELSE r:=jsonb_set(r,ARRAY['domains','lane'],'"PASS"',true); END IF;
 IF bound IS NOT TRUE OR pin.pin_payload->>'owner' IS DISTINCT FROM p_owner OR coalesce(p_owner,'') !~ '^[A-Za-z0-9:._#-]{3,160}$' THEN
  r:=private.lf_agent_report_add_v1(r,'owner','GOVERNANCE_APPROVAL_AGENT_OWNER_MISMATCH');
 ELSE r:=jsonb_set(r,ARRAY['domains','owner'],'"PASS"',true); END IF;
 -- Do not disclose component material on invalid caller or binding.
 IF r->>'verdict'='PASS' THEN
  r:=r||jsonb_build_object('domains','{"execution":"PASS","caller":"PASS","lane":"PASS","owner":"PASS"}'::jsonb);
  FOR a IN SELECT x.activation_id,x.component_code,x.consumer_scope,v.contract,v.contract_sha256,v.revision_sha256,v.implementation
   FROM private.lf_component_activations_v1 x JOIN private.lf_component_revisions_v1 v USING(component_type,component_code,revision_sha256)
   WHERE x.component_type='AGENT' AND x.consumer_scope=private.lf_agent_scope_v1(x.component_code)
    AND x.activation_id=(SELECT max(y.activation_id) FROM private.lf_component_activations_v1 y
      WHERE y.component_type=x.component_type AND y.component_code=x.component_code AND y.consumer_scope=x.consumer_scope)
    AND (v.implementation->'compatible_lanes') ? p_lane
   ORDER BY x.component_code
  LOOP
   -- Deterministic descriptor, contract, digest and L09 pin before proof; do not resolve an invalid descriptor.
   IF private.lf_agent_implementation_valid_v1(a.implementation) IS NOT TRUE
      OR a.contract IS DISTINCT FROM private.lf_component_contract_v1('AGENT',a.component_code)
      OR a.contract_sha256 IS DISTINCT FROM private.lf_component_digest_v1(a.contract)
      OR a.revision_sha256 IS DISTINCT FROM private.lf_component_revision_digest_v1('AGENT',a.component_code,a.contract,a.implementation)
      OR private.lf_component_pin_valid_v1(a.activation_id) IS NOT TRUE THEN CONTINUE; END IF;
   IF private.lf_component_activation_current_v1(a.activation_id) IS NOT TRUE THEN CONTINUE; END IF;
   candidate:=private.lf_component_resolve_pins_v1('AGENT','{}',jsonb_build_object(a.component_code,a.activation_id));
   IF candidate->a.component_code IS DISTINCT FROM a.implementation THEN CONTINUE; END IF;
   count0:=count0+1;
   result0:=jsonb_build_object('component_type','AGENT','component_code',a.component_code,'activation_id',a.activation_id,
     'revision_sha256',a.revision_sha256,'contract_sha256',a.contract_sha256,'descriptor',a.implementation);
  END LOOP;
  IF count0<>1 THEN
    r:=private.lf_agent_report_add_v1(r,'component',CASE WHEN count0=0 THEN 'DEPENDENCIES_AGENT_COMPONENT_UNAVAILABLE' ELSE 'DEPENDENCIES_AGENT_COMPONENT_AMBIGUOUS' END);
  ELSE r:=jsonb_set(r,ARRAY['domains','component'],'"PASS"'::jsonb,true); END IF;
 ELSE r:=jsonb_set(r,ARRAY['domains_not_run'],'["component"]',true);
 END IF;
 RETURN jsonb_build_object('schema_version','LF_HARNESS_AGENT_RESOLUTION_V1','outcome',CASE WHEN r->>'verdict'='PASS' THEN 'RESOLVED' ELSE 'FAIL' END,
  'execution_id',p_execution_id,'lane',p_lane,'component',CASE WHEN r->>'verdict'='PASS' THEN result0 END,
  'code',r#>>'{failures,0,code}','action',r#>>'{failures,0,action}','validation_report',r,'effect_authority',false);
END $function$;

COMMIT;
