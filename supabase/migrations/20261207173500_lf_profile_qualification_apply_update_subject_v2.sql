-- Resolve a frozen open update for evidence only; do not change creation qualification.
BEGIN;
DO $guard$
BEGIN
 IF md5(pg_get_functiondef('public.lf_profile_qualification_subject_v1(text)'::regprocedure)) IS DISTINCT FROM '864d7bb966ea2b9d2945db4afada72c6'
 OR md5(pg_get_functiondef('private.lf_profile_native_cases_import_v1(text,text,uuid,uuid[],text)'::regprocedure)) IS DISTINCT FROM 'b1b4f7261c1ad1657ee3b6c48690ffea'
 OR md5(pg_get_functiondef('public.lf_profile_update_substantive_block_v1(text,text,jsonb,jsonb)'::regprocedure)) IS DISTINCT FROM 'c3e06a003320e568157dbf93244cd0b4'
 THEN RAISE EXCEPTION 'PROFILE_UPDATE_SUBJECT_CONTRACT_DRIFT'; END IF;
END $guard$;
CREATE FUNCTION private.lf_profile_update_qualification_subject_v2(p_execution text,p_arm text)
RETURNS jsonb LANGUAGE plpgsql STABLE
SET search_path TO 'pg_catalog','public','private','extensions'
AS $fn$
DECLARE e public.lf_operation_execution%rowtype; s jsonb; b jsonb; g jsonb; w jsonb; r jsonb;
 base_sha text; candidate_sha text; root_path text; ref_sha text; files jsonb; binding jsonb; n int;
BEGIN
 IF p_arm IS NULL OR p_arm NOT IN ('BASE','CANDIDATE') THEN
   RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_UPDATE_ARM_INVALID'); END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution;
 IF NOT FOUND OR e.operation_code IS DISTINCT FROM 'ACTUALIZACION_PERFIL_LF' OR e.target_type IS DISTINCT FROM 'PERFIL'
 OR e.status IS DISTINCT FROM 'IN_PROGRESS' OR e.completed_at IS NOT NULL
 OR coalesce(e.target_code,'') !~ '^PERFIL-[A-Z0-9_-]+$'
 OR e.target_repo IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch'
 OR coalesce(e.target_path,'') !~ '^profiles/[a-z0-9_]+(/SKILL[.]md)?$'
 OR coalesce(e.manifest->>'router_semantic_receipt_sha256','') !~ '^[0-9a-f]{64}$'
 THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_UPDATE_OPEN_GOVERNED_SUBJECT_REQUIRED'); END IF;
 root_path:=regexp_replace(e.target_path,'/SKILL[.]md$','');
 SELECT count(*),jsonb_object_agg(z.step_id,z.evidence_payload) INTO n,s
 FROM public.lf_operation_execution_steps z JOIN public.lf_operation_step_judge_bindings j
 ON j.operation_code=e.operation_code AND j.step_id=z.step_id AND j.status='ACTIVE_ENFORCEMENT'
 AND z.status=j.clean_result_value
 WHERE z.execution_id=p_execution AND z.step_id IN ('baseline_read','pre_write_execution_binding_gate','github_write','github_readback');
 IF n<>4 OR NOT (s ?& ARRAY['baseline_read','pre_write_execution_binding_gate','github_write','github_readback'])
 THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_UPDATE_SOURCE_STEPS_NOT_CLEAN'); END IF;
 b:=s->'baseline_read'; g:=s->'pre_write_execution_binding_gate'; w:=s->'github_write'; r:=s->'github_readback';
 base_sha:=g->>'bound_revision'; candidate_sha:=w#>>'{server_trust_context,commit_sha}';
 IF coalesce(base_sha,'') !~ '^[0-9a-f]{40}$' OR coalesce(candidate_sha,'') !~ '^[0-9a-f]{40}$' OR base_sha=candidate_sha
 OR b->>'baseline_revision' IS DISTINCT FROM base_sha
 OR g->>'execution_id' IS DISTINCT FROM p_execution OR g->>'target_code' IS DISTINCT FROM e.target_code
 OR g->>'target_path' IS DISTINCT FROM e.target_path OR g->'pre_write_gate_passed' IS DISTINCT FROM 'true'::jsonb
 OR g->'execution_bound_to_target_before_change' IS DISTINCT FROM 'true'::jsonb
 OR g#>>'{server_trust_context,resolver}' IS DISTINCT FROM 'GITHUB_PUBLIC_API_EXACT_REF_V1'
 OR g#>>'{server_trust_context,repository}' IS DISTINCT FROM e.target_repo
 OR g#>>'{server_trust_context,target_path}' IS DISTINCT FROM e.target_path
 OR g#>>'{server_trust_context,bound_revision}' IS DISTINCT FROM base_sha
 OR w->>'commit_sha' IS DISTINCT FROM candidate_sha OR r->>'exact_head' IS DISTINCT FROM candidate_sha
 OR r#>>'{server_trust_context,commit_sha}' IS DISTINCT FROM candidate_sha
 OR r->'sha_match' IS DISTINCT FROM 'true'::jsonb OR w->'identity_preserved' IS DISTINCT FROM 'true'::jsonb
 OR r->'identity_preserved' IS DISTINCT FROM 'true'::jsonb
 OR EXISTS (SELECT 1 FROM (VALUES(g),(w),(r)) v(x) WHERE x->'server_trust_context_valid' IS DISTINCT FROM 'true'::jsonb
 OR x->>'server_trust_context_source' IS DISTINCT FROM 'run-creacion-perfil-lf')
 OR EXISTS (SELECT 1 FROM (VALUES(w),(r)) v(x) WHERE x#>>'{server_trust_context,resolver}' IS DISTINCT FROM 'GITHUB_PUBLIC_API_EXACT_COMMIT_V1'
 OR x#>>'{server_trust_context,repository}' IS DISTINCT FROM e.target_repo
 OR x#>>'{server_trust_context,base_revision}' IS DISTINCT FROM base_sha
 OR x#>>'{server_trust_context,target_root_path}' IS DISTINCT FROM root_path)
 THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_UPDATE_SOURCE_BINDING_INVALID'); END IF;
 IF jsonb_typeof(b->'baseline_files') IS DISTINCT FROM 'array' OR jsonb_typeof(w->'written_files') IS DISTINCT FROM 'array'
 OR jsonb_typeof(r->'readback_files') IS DISTINCT FROM 'array'
 THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_UPDATE_SOURCE_FILE_SET_INVALID'); END IF;
 IF jsonb_array_length(b->'baseline_files')=0 OR jsonb_array_length(w->'written_files')=0
 OR jsonb_array_length(w->'written_files')<>jsonb_array_length(r->'readback_files')
 OR EXISTS (SELECT 1 FROM (VALUES(b->'baseline_files'),(w->'written_files'),(r->'readback_files')) a(fs)
 WHERE jsonb_array_length(fs)<>(SELECT count(DISTINCT f->>'path') FROM jsonb_array_elements(fs) f)
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(fs) f WHERE jsonb_typeof(f) IS DISTINCT FROM 'object'
 OR left(coalesce(f->>'path',''),length(root_path)+1) IS DISTINCT FROM root_path||'/'
 OR position('..' IN coalesce(f->>'path',''))>0 OR coalesce(f->>'blob_sha','') !~ '^[0-9a-f]{40}$'))
 OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(b->'baseline_files') f WHERE f->>'path'=root_path||'/SKILL.md'
 AND (e.target_path<>root_path||'/SKILL.md' OR f->>'blob_sha'=g#>>'{server_trust_context,target_blob_sha}'))
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(w->'written_files') f WHERE NOT EXISTS(
 SELECT 1 FROM jsonb_array_elements(r->'readback_files') k WHERE k->>'path'=f->>'path' AND k->>'blob_sha'=f->>'blob_sha'))
 THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_UPDATE_SOURCE_FILE_SET_INVALID'); END IF;
 ref_sha:=CASE p_arm WHEN 'BASE' THEN base_sha ELSE candidate_sha END;
 -- The candidate readback may contain only changed files. Do not assert a full tree hash.
 files:=CASE p_arm WHEN 'BASE' THEN b->'baseline_files' ELSE r->'readback_files' END;
 binding:=jsonb_build_object('schema_version','LF_PROFILE_UPDATE_SUBJECT_BINDING_V2','update_execution_id',p_execution,
 'profile_code',e.target_code,'repo',e.target_repo,'repo_path',root_path,'arm',p_arm,'commit_sha',ref_sha,
 'base_commit_sha',base_sha,'candidate_commit_sha',candidate_sha,'source_readback_files',files,
 'source_readback_scope',CASE p_arm WHEN 'BASE' THEN 'RECORDED_BASELINE_FILES' ELSE 'VERIFIED_WRITTEN_FILES' END,
 'router_semantic_receipt_sha256',e.manifest->>'router_semantic_receipt_sha256');
 RETURN jsonb_build_object('status','SUBJECT_RESOLVED','subject_type','PERFIL','subject_code',e.target_code,
 'update_execution_id',p_execution,'operation_code',e.operation_code,'revision_sha256',
 encode(extensions.digest(convert_to(binding::text,'UTF8'),'sha256'),'hex'),'binding',binding,
 'qualification_authorized',false,'effect_authority',false,'evaluation_only',true);
END $fn$;
REVOKE ALL ON FUNCTION private.lf_profile_update_qualification_subject_v2(text,text) FROM PUBLIC,anon,authenticated,service_role;
-- Read-only real execution regression; no execution state, receipt, suite or guard is changed.
DO $test$
DECLARE a jsonb; b jsonb; p text:='EXEC-SKILL-B9018668FFD7351F';
BEGIN
 a:=private.lf_profile_update_qualification_subject_v2(p,'BASE');
 b:=private.lf_profile_update_qualification_subject_v2(p,'CANDIDATE');
 IF a->>'status' IS DISTINCT FROM 'SUBJECT_RESOLVED' OR b->>'status' IS DISTINCT FROM 'SUBJECT_RESOLVED'
 OR a#>>'{binding,commit_sha}' IS DISTINCT FROM '5aab50edde76d94e19fe19d90855049be394077b'
 OR b#>>'{binding,commit_sha}' IS DISTINCT FROM 'f26f0b40ea837191d3f89038abc3ac7ad3991c33'
 OR a->>'revision_sha256' IS NOT DISTINCT FROM b->>'revision_sha256'
 OR a->'qualification_authorized' IS DISTINCT FROM 'false'::jsonb OR b->'effect_authority' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'PROFILE_UPDATE_SUBJECT_REAL_READBACK_FAILED:%:%',a->>'code',b->>'code'; END IF;
 IF private.lf_profile_update_qualification_subject_v2(p,'WRONG')->>'code' IS DISTINCT FROM 'PROFILE_UPDATE_ARM_INVALID'
 OR private.lf_profile_update_qualification_subject_v2(p||'-missing','CANDIDATE')->>'code' IS DISTINCT FROM 'PROFILE_UPDATE_OPEN_GOVERNED_SUBJECT_REQUIRED'
 OR public.lf_profile_qualification_subject_v1(p)->>'code' IS DISTINCT FROM 'DOCUMENTARY_CREATION_NOT_COMPLETED'
 THEN RAISE EXCEPTION 'PROFILE_UPDATE_SUBJECT_FAIL_CLOSED_REGRESSION'; END IF;
 IF has_function_privilege('service_role','private.lf_profile_update_qualification_subject_v2(text,text)','EXECUTE')
 OR has_function_privilege('anon','private.lf_profile_update_qualification_subject_v2(text,text)','EXECUTE')
 OR has_function_privilege('authenticated','private.lf_profile_update_qualification_subject_v2(text,text)','EXECUTE')
 THEN RAISE EXCEPTION 'PROFILE_UPDATE_SUBJECT_ACL_REGRESSION'; END IF;
END $test$;
COMMIT;
