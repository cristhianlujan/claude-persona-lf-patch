-- Internal service-role adapter for the existing authenticated OIDC transport.
-- Caller identity MUST be derived from the verified Edge request, never its body.
-- Reuse the existing lease and pin ledger. No native provenance, judge, or effect authority.
BEGIN;
CREATE FUNCTION public.lf_execution_artifact_carrier_v1(p_execution_id text,p_caller jsonb,p_request jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO pg_catalog AS $carrier$
DECLARE e public.lf_operation_execution%ROWTYPE; op text; k text; m jsonb; lease0 jsonb; release0 jsonb;
 owner0 text; fence0 bigint; route0 jsonb; r jsonb; ref0 text; rev0 text; cursor0 text; stage0 text;
BEGIN
 IF jsonb_typeof(p_caller) IS DISTINCT FROM 'object' OR jsonb_typeof(p_request) IS DISTINCT FROM 'object'
  OR p_caller->>'method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
  OR coalesce(p_caller->>'run_id','') !~ '^[0-9]{1,30}$'
  OR coalesce(p_caller->>'workflow_sha','') !~ '^[0-9a-f]{40}$'
  OR nullif(btrim(p_caller->>'repository'),'') IS NULL OR nullif(btrim(p_caller->>'workflow_ref'),'') IS NULL
  OR octet_length(p_request::text)>23000
 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','ARTIFACT_CARRIER_INPUT_INVALID','effect_authority',false); END IF;
 op:=p_request->>'op'; k:=p_request->>'key';
 IF coalesce(op,'') NOT IN ('PIN','READ') OR coalesce(k,'') !~ '^typed:[A-Za-z0-9_.:-]{1,194}$'
  OR (op='READ' AND ((p_request-ARRAY['op','key','sha256'])<>'{}'::jsonb OR coalesce(p_request->>'sha256','') !~ '^[0-9a-f]{64}$'))
  OR (op='PIN' AND ((p_request-ARRAY['op','key','material'])<>'{}'::jsonb OR jsonb_typeof(p_request->'material') IS DISTINCT FROM 'object'))
 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','ARTIFACT_CARRIER_REQUEST_INVALID','effect_authority',false); END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 IF NOT FOUND OR e.status<>'IN_PROGRESS'
  OR e.manifest->>'caller_repository' IS DISTINCT FROM p_caller->>'repository'
  OR e.manifest->>'caller_workflow_ref' IS DISTINCT FROM p_caller->>'workflow_ref'
  OR nullif(btrim(e.manifest->>'governed_caller_method'),'') IS NULL
  OR coalesce(private.lf_execution_lane_v1(p_execution_id),'') NOT IN ('GPT_NATIVE','CLAUDE_NATIVE')
  OR (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NULL
 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','ARTIFACT_CARRIER_SCOPE_UNATTESTED','effect_authority',false); END IF;
 ref0:='github-oidc://'||(p_caller->>'repository')||'/actions/runs/'||(p_caller->>'run_id');
 IF op='READ' THEN
  r:=private.lf_execution_typed_artifact_readback_v1(p_execution_id,k,p_request->>'sha256');
  RETURN r||jsonb_build_object('transport_ref',ref0,'effect_authority',false,'native_provenance_verified',false);
 END IF;
 -- Write only with the canonical Router authority and an exact admitted cursor.
 route0:=public.lf_router_downstream_authority_validate_v1(p_execution_id);
 IF route0->'valid' IS DISTINCT FROM 'true'::jsonb THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','ARTIFACT_CARRIER_ROUTER_UNATTESTED','effect_authority',false); END IF;
 m:=p_request->'material';
 rev0:=(private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256;
 cursor0:=private.lf_execution_cursor_v1(p_execution_id)->>'next_step';
 IF m->>'execution_id' IS DISTINCT FROM p_execution_id OR cursor0 IS NULL
  OR m->>'step_id' IS DISTINCT FROM cursor0 OR m->>'operation_revision_sha256' IS DISTINCT FROM rev0
  OR public.lf_execution_continuation_decide_v1(p_execution_id)->>'decision' IS DISTINCT FROM 'SAME_EXECUTION'
 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','ARTIFACT_CARRIER_CURSOR_MISMATCH','effect_authority',false); END IF;
 IF e.lease_owner IS NOT NULL AND e.lease_expires_at>clock_timestamp() THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','ARTIFACT_CARRIER_LEASE_HELD','effect_authority',false); END IF;
 owner0:='edge:native-continuation:'||(p_caller->>'run_id');
 lease0:=public.fn_lf_operation_acquire_lease_v1(p_execution_id,owner0,300,p_execution_id);
 IF lease0->>'result' IS DISTINCT FROM 'LEASE_ACQUIRED' OR lease0->>'execution_id' IS DISTINCT FROM p_execution_id
  OR lease0->>'lease_owner' IS DISTINCT FROM owner0 OR coalesce(lease0->>'lease_fence','') !~ '^[1-9][0-9]*$'
 THEN RAISE EXCEPTION 'ARTIFACT_CARRIER_LEASE_ACQUIRE_FAILED'; END IF;
 fence0:=(lease0->>'lease_fence')::bigint;
 stage0:=private.lf_step_stage_v1(e.operation_code,cursor0);
 r:=public.lf_execution_pin_produce_v1(p_execution_id,'ARTIFACT',k,private.lf_sha256_jsonb_v1(m),stage0,
  jsonb_build_object('schema_version','LF_HARNESS_TYPED_ARTIFACT_V1','material',m,'lease_owner',owner0,'lease_fence',fence0));
 release0:=public.fn_lf_operation_release_lease_v1(p_execution_id,owner0,fence0,p_execution_id);
 IF release0->>'result' IS DISTINCT FROM 'LEASE_RELEASED' THEN RAISE EXCEPTION 'ARTIFACT_CARRIER_LEASE_RELEASE_FAILED'; END IF;
 RETURN r||jsonb_build_object('transport_ref',ref0,'effect_authority',false,'native_provenance_verified',false);
END $carrier$;
REVOKE ALL ON FUNCTION public.lf_execution_artifact_carrier_v1(text,jsonb,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_execution_artifact_carrier_v1(text,jsonb,jsonb) TO service_role;
COMMIT;
