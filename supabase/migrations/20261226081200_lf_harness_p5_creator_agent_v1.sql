BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_p5_creator_agent_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'P5C_AGENT_TRAIN_AUTHORITY_REQUIRED' USING HINT='Recover the exact authorized Train execution.'; END IF;
END $authority$;


DO $candidate$
DECLARE
 code constant text:='LF-P5C-CODEX-CREATOR-READ-V1';
 descriptor constant jsonb:='{"schema_version":"LF_HARNESS_AGENT_DESCRIPTOR_V1","agent_type":"CODEX_LOCAL","interface_major":1,"formats":{"request":["LF_HARNESS_AGENT_PACKET_V1"],"result":["LF_HARNESS_AGENT_RESULT_V1"]},"compatible_lanes":["P5C:CREATOR:READ"],"receiver_ref":"github:cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","resume_supported":true}';
 revision constant text:='16e8cdb59ec8f06601ff4c8a4af2023ac6a31c8a5051923f62859553fb9eca5c';
 digest constant text:='0c152c828f9348b69454e429a17392adcc18a1770a84864f5ab5fb7ec0600cd5';
 c jsonb;
BEGIN
 PERFORM pg_advisory_xact_lock(hashtextextended('lf_component:AGENT:'||code,0));
 c:=private.lf_agent_contract_v1(code);
 IF private.lf_component_type_bound_v1('AGENT') IS NOT TRUE
 OR c IS DISTINCT FROM private.lf_component_contract_v1('AGENT',code)
 OR private.lf_agent_descriptor_report_v1(descriptor)->>'verdict' IS DISTINCT FROM 'PASS'
 OR private.lf_component_digest_v1(c) IS DISTINCT FROM digest
 OR private.lf_component_revision_digest_v1('AGENT',code,c,descriptor) IS DISTINCT FROM revision
 OR EXISTS (SELECT FROM private.lf_component_revisions_v1 WHERE component_type='AGENT'
         AND (component_code=code OR (implementation->'compatible_lanes') ? 'P5C:CREATOR:READ'))
 THEN RAISE EXCEPTION 'P5C_AGENT_DESCRIPTOR_OR_LANE_DRIFT'
 USING HINT='Check the receiver descriptor, lane and revision before registering.'; END IF;
 INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
 VALUES('AGENT',code,c,descriptor);
 IF NOT EXISTS (SELECT FROM private.lf_component_revisions_v1 WHERE component_type='AGENT'
 AND component_code=code AND revision_sha256=revision AND contract_sha256=digest AND implementation=descriptor)
 OR private.lf_component_compatibility_v1('AGENT',code,revision)->'compatible' IS DISTINCT FROM 'true'::jsonb
 OR EXISTS (SELECT FROM private.lf_component_activations_v1 WHERE component_type='AGENT' AND component_code=code)
 THEN RAISE EXCEPTION 'P5C_AGENT_CANDIDATE_READBACK_FAILED'; END IF;
END $candidate$;
COMMIT;
