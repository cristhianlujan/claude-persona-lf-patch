-- #5226: bind J18 candidate to exact existing Train effect. No judge mutation.
-- Effect capture is a postgres-only helper inside the already authorized migration transaction.
-- This does NOT authorize a mutation, certify semantics, promote, or introduce another writer.
BEGIN;
DO $guard$
DECLARE n int; tr text;
BEGIN
 SELECT count(*),min(execution_id) INTO n,tr FROM public.lf_operation_execution
 WHERE operation_code='ACTUALIZACION_DB_LF' AND target_type='MIGRATION' AND status='IN_PROGRESS'
 AND target_repo='cristhianlujan/claude-persona-lf-patch' AND target_code~'^[0-9]{14}_lf_j18_governed_effect_binding_v1$'
 AND target_path='supabase/migrations/'||target_code||'.sql' AND manifest->>'producer'='lf-migration-merge-train'
 AND execution_id=concat('EXEC-DB-TRAIN-PR',manifest->>'pr','-',left(target_code,14),'-R',manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->'valid' IS DISTINCT FROM 'true'::jsonb
 THEN RAISE EXCEPTION 'J18_EFFECT_INSTALL_TRAIN_REQUIRED'; END IF;
END $guard$;

CREATE FUNCTION public.lf_j18_effect_context_v1(p_parent text,p_run text,p_train text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog','public','extensions'
AS $ctx$
DECLARE par public.lf_operation_execution%ROWTYPE; tr public.lf_operation_execution%ROWTYPE; i public.lf_skill_invocation_v1%ROWTYPE;
 target jsonb:='{"operation":"CREACION_PERFIL_LF","step":"evals_depth_validation","judge":"MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1"}'; pre jsonb; rev text;
BEGIN
 SELECT * INTO par FROM public.lf_operation_execution WHERE execution_id=p_parent AND operation_code='EJECUCION_PERFIL_LF' AND target_type='PERFIL' AND target_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND status IN ('IN_PROGRESS','COMPLETED');
 IF NOT FOUND OR par.manifest->'read_only' IS DISTINCT FROM 'true'::jsonb OR par.manifest->'no_write' IS DISTINCT FROM 'true'::jsonb OR par.manifest->'promotion_allowed' IS DISTINCT FROM 'false'::jsonb
 OR par.manifest#>>'{router_profile_handoff,business}' IS DISTINCT FROM 'LF'
 OR par.manifest#>>'{router_profile_handoff,channel}' IS DISTINCT FROM 'PROGRAMACION'
 OR par.manifest#>>'{router_profile_handoff,scope,target_type}' IS DISTINCT FROM 'COMPONENTE'
 OR par.manifest#>>'{router_profile_handoff,scope,target_hint}' IS DISTINCT FROM target->>'judge'
 OR par.request_sha256 IS DISTINCT FROM par.manifest#>>'{router_profile_handoff,request_sha256}'
 OR public.lf_router_profile_execution_handoff_validate_v1(par.manifest->'router_profile_handoff',par.manifest#>>'{router_profile_handoff,literal_request}',par.target_code)->'valid' IS DISTINCT FROM 'true'::jsonb
 THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_PARENT_SCOPE_INVALID'); END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a WHERE a.profile_code=par.target_code AND a.operation_code='ACTUALIZACION_DB_LF' AND a.status='ACTIVE')
 THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_CONSUMER_AUTHORITY_REQUIRED'); END IF;
 SELECT * INTO i FROM public.lf_skill_invocation_v1 WHERE skill_run_id=p_run AND parent_execution_id=p_parent AND profile_code=par.target_code AND skill_code='LF_JUDGE_UPDATER' AND status='COMPLETED' AND child_execution_id IS NULL;
 IF NOT FOUND OR i.output->'target' IS DISTINCT FROM target OR i.output->>'status' IS DISTINCT FROM 'CANDIDATE_READY_FOR_VERIFICATION'
 OR i.output#>>'{binding_receipt,scope}' IS DISTINCT FROM 'CANDIDATE_ONLY' OR i.output#>>'{binding_receipt,parent_execution_id}' IS DISTINCT FROM p_parent
 OR i.output#>'{binding_receipt,write_performed}' IS DISTINCT FROM 'false'::jsonb
 OR i.evidence_ref IS DISTINCT FROM 'SKILLRUN:'||p_run||':'||encode(extensions.digest(convert_to(i.output::text,'UTF8'),'sha256'),'hex')
 OR coalesce(i.output->>'revision_sha256','') !~ '^[0-9a-f]{64}$'
 OR coalesce(i.output#>>'{repair,preimage_sha256}','') !~ '^[0-9a-f]{64}$'
 OR nullif(btrim(coalesce(i.output#>>'{repair,diff}','')),'') IS NULL
 THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_INVOCATION_INVALID');END IF;
 rev:=i.output#>>'{binding_receipt,skill_source_revision}';
 IF NOT EXISTS(SELECT 1 FROM public.lf_skill_selection_registry_v1 d WHERE d.skill_code=i.skill_code AND d.descriptor_status='CURRENT' AND d.source_revision=rev AND d.source_ref='github://cristhianlujan/claude-persona-lf-patch/skills/lf_judge_updater/SKILL.md' AND i.created_at>=d.synced_at)
 OR NOT EXISTS(SELECT 1 FROM public.lf_profile_skill_selection_receipt_v1 s WHERE s.skill_run_id=p_run AND s.parent_execution_id=p_parent AND s.profile_code=i.profile_code AND s.skill_code=i.skill_code AND s.channel='PROGRAMACION' AND coalesce(s.selection_evidence#>>'{selection_evidence,descriptor_revision}',s.selection_evidence#>>'{selection_evidence,source_revision}')=rev AND s.selection_sha256=encode(extensions.digest(convert_to(s.selection_evidence::text,'UTF8'),'sha256'),'hex'))
 THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_SELECTION_OR_SOURCE_DRIFT');END IF;
 SELECT * INTO tr FROM public.lf_operation_execution WHERE execution_id=p_train AND operation_code='ACTUALIZACION_DB_LF' AND target_type='MIGRATION' AND status IN ('IN_PROGRESS','COMPLETED') AND target_repo='cristhianlujan/claude-persona-lf-patch' AND manifest->>'producer'='lf-migration-merge-train';
 IF NOT FOUND OR tr.target_code !~ '^[0-9]{14}_[a-z0-9_]+$' OR tr.target_path IS DISTINCT FROM 'supabase/migrations/'||tr.target_code||'.sql'
 OR tr.execution_id IS DISTINCT FROM concat('EXEC-DB-TRAIN-PR',tr.manifest->>'pr','-',left(tr.target_code,14),'-R',tr.manifest->>'train_run_id')
 OR tr.created_at<i.created_at
 THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_TRAIN_IDENTITY_INVALID');END IF;
 SELECT s.evidence_payload->'exact_target' INTO pre FROM public.lf_operation_execution_steps s
 JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=tr.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' AND s.status=j.clean_result_value
 WHERE s.execution_id=p_train AND s.step_id='preflight';
 IF pre->>'target_path' IS DISTINCT FROM tr.target_path OR pre->>'head_sha' IS DISTINCT FROM tr.manifest->>'head_sha'
 OR pre->>'repository' IS DISTINCT FROM tr.target_repo OR pre->>'pr' IS DISTINCT FROM tr.manifest->>'pr'
 OR coalesce(pre->>'source_sha256','') !~ '^[0-9a-f]{64}$'
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_effect_guard g WHERE g.execution_id=p_train AND g.effect_scope='MIGRATION:'||left(tr.target_code,14) AND g.effect_request_sha256=pre->>'source_sha256' AND g.state IN ('RESERVED','SUCCEEDED'))
 THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_TRAIN_PREFLIGHT_UNBOUND'); END IF;
 RETURN jsonb_build_object('valid',true,'parent_execution_id',p_parent,'skill_run_id',p_run,'train_execution_id',p_train,'request_sha256',par.request_sha256,'target',target,'source_revision',rev,'candidate_sha256',i.output->>'revision_sha256','invocation_evidence_ref',i.evidence_ref,'diff_sha256',encode(extensions.digest(convert_to(i.output#>>'{repair,diff}','UTF8'),'sha256'),'hex'),'preimage_sha256',i.output#>>'{repair,preimage_sha256}','operation_revision',i.output#>>'{binding_receipt,operation_revision}','migration_sha256',pre->>'source_sha256','migration_path',tr.target_path,'train_pr',tr.manifest->>'pr','train_head_sha',pre->>'head_sha');
END $ctx$;
REVOKE ALL ON FUNCTION public.lf_j18_effect_context_v1(text,text,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.lf_j18_train_effect_capture_v1(p_parent text,p_run text,p_train text,p_phase text,p_expected_postimage text,p_diff_sha256 text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','public','extensions'
AS $capture$
DECLARE b jsonb; prior jsonb; live_sha text; live_rev text; result jsonb; st text;
BEGIN
 IF p_phase NOT IN ('BEFORE','AFTER') OR coalesce(p_expected_postimage,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_diff_sha256,'') !~ '^[0-9a-f]{64}$'
 THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_INPUT_INVALID'; END IF;
 SELECT status,manifest->'j18_effect_binding_v1' INTO st,prior FROM public.lf_operation_execution WHERE execution_id=p_train FOR UPDATE;
 IF st IS DISTINCT FROM 'IN_PROGRESS' OR public.lf_router_downstream_authority_validate_v1(p_train)->'valid' IS DISTINCT FROM 'true'::jsonb
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=p_parent AND status='IN_PROGRESS')
 THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_AUTHORITY_INVALID';END IF;
 b:=public.lf_j18_effect_context_v1(p_parent,p_run,p_train);
 IF b->'valid' IS DISTINCT FROM 'true'::jsonb OR b->>'diff_sha256' IS DISTINCT FROM p_diff_sha256 OR b->>'preimage_sha256'=p_expected_postimage
 THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_BINDING_INVALID:%',b->>'code';END IF;
 live_sha:=encode(extensions.digest(convert_to(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure),'UTF8'),'sha256'),'hex');
 live_rev:=public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF');
 IF p_phase='BEFORE' THEN
  IF prior IS NOT NULL OR live_sha IS DISTINCT FROM b->>'preimage_sha256' OR live_rev IS DISTINCT FROM b->>'operation_revision'
  THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_PREIMAGE_DRIFT'; END IF;
  result:=b||jsonb_build_object('schema_version','LF_J18_TRAIN_EFFECT_BINDING_V1','status','BEFORE_CAPTURED','expected_postimage_sha256',p_expected_postimage,'before_sha256',live_sha);
 ELSE
  IF prior->>'status' IS DISTINCT FROM 'BEFORE_CAPTURED' OR prior->>'expected_postimage_sha256' IS DISTINCT FROM p_expected_postimage
  OR (prior-'schema_version'-'status'-'expected_postimage_sha256'-'before_sha256') IS DISTINCT FROM b
  OR live_sha IS DISTINCT FROM p_expected_postimage OR live_sha IS NOT DISTINCT FROM prior->>'before_sha256'
  THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_POSTIMAGE_DRIFT'; END IF;
  result:=prior||jsonb_build_object('status','EFFECT_CAPTURED','after_sha256',live_sha,'after_operation_revision',live_rev,'semantic_certified',false);
 END IF;
 UPDATE public.lf_operation_execution SET manifest=manifest||jsonb_build_object('j18_effect_binding_v1',result) WHERE execution_id=p_train AND status='IN_PROGRESS';
 RETURN result;
END $capture$;
REVOKE ALL ON FUNCTION public.lf_j18_train_effect_capture_v1(text,text,text,text,text,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.lf_j18_train_effect_readback_v1(p_parent text,p_run text,p_train text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog','public','extensions'
AS $readback$
DECLARE b jsonb; tr public.lf_operation_execution%ROWTYPE; r jsonb; live_sha text; live_rev text;
BEGIN
 b:=public.lf_j18_effect_context_v1(p_parent,p_run,p_train);
 IF b->'valid' IS DISTINCT FROM 'true'::jsonb THEN RETURN b;END IF;
 SELECT * INTO tr FROM public.lf_operation_execution WHERE execution_id=p_train;
 r:=tr.manifest->'j18_effect_binding_v1';
 IF tr.status IS DISTINCT FROM 'COMPLETED' OR tr.manifest->'operation_closed' IS DISTINCT FROM 'true'::jsonb
 OR tr.manifest#>>'{closure_evidence,parity}' IS DISTINCT FROM 'PASS'
 OR tr.manifest#>>'{closure_evidence,ledger,version}' IS DISTINCT FROM left(tr.target_code,14)
 OR tr.manifest#>>'{closure_evidence,ledger,name}' IS DISTINCT FROM substr(tr.target_code,16)
 OR coalesce(tr.manifest#>>'{closure_evidence,merge_sha}','') !~ '^[0-9a-f]{40}$'
 OR r->>'schema_version' IS DISTINCT FROM 'LF_J18_TRAIN_EFFECT_BINDING_V1' OR r->>'status' IS DISTINCT FROM 'EFFECT_CAPTURED'
 OR (r-'schema_version'-'status'-'expected_postimage_sha256'-'before_sha256'-'after_sha256'-'after_operation_revision'-'semantic_certified') IS DISTINCT FROM b
 OR r->>'before_sha256' IS DISTINCT FROM b->>'preimage_sha256' OR r->>'after_sha256' IS DISTINCT FROM r->>'expected_postimage_sha256'
 OR r->>'after_sha256' IS NOT DISTINCT FROM r->>'before_sha256'
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_effect_guard g WHERE g.execution_id=p_train AND g.effect_scope='MIGRATION:'||left(tr.target_code,14) AND g.effect_request_sha256=b->>'migration_sha256' AND g.state='SUCCEEDED' AND g.receipt#>>'{apply_receipt,status}'='PASS' AND g.receipt#>>'{apply_receipt,ledger_version}'=left(tr.target_code,14) AND g.receipt#>>'{apply_receipt,ledger_name}'=substr(tr.target_code,16))
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_steps s WHERE s.operation_code=tr.operation_code AND s.active AND s.required)
 OR EXISTS(SELECT 1 FROM public.lf_operation_steps s LEFT JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=s.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' LEFT JOIN public.lf_operation_execution_steps es ON es.execution_id=p_train AND es.step_id=s.step_id AND es.step_order=s.step_order WHERE s.operation_code=tr.operation_code AND s.active AND s.required AND (j.clean_result_value IS NULL OR es.status IS DISTINCT FROM j.clean_result_value))
 THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_TRAIN_NOT_VERIFIED');END IF;
 live_sha:=encode(extensions.digest(convert_to(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure),'UTF8'),'sha256'),'hex');
 live_rev:=public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF');
 IF live_sha IS DISTINCT FROM r->>'after_sha256' OR live_rev IS DISTINCT FROM r->>'after_operation_revision' THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_CURRENT_READBACK_DRIFT');END IF;
 RETURN r||jsonb_build_object('status','EFFECT_READBACK_VERIFIED','effect_verified',true,'semantic_certified',false,'promotion_authorized',false,'scope','RECORDER_MUTATION_ONLY_NOT_QUALIFICATION_OR_NATIVE_CASE_CERTIFICATION');
END $readback$;
REVOKE ALL ON FUNCTION public.lf_j18_train_effect_readback_v1(text,text,text) FROM PUBLIC,anon,authenticated,service_role;
-- Internal helper only. No new service-role grants; consumer integration is via existing trusted recorder.
COMMIT;
