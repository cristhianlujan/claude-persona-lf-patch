-- #5530: guarded registration and generic successor opener; no profile production/runtime/promotion.
BEGIN;
DO $preflight$
DECLARE tr text; eid text; rev text;
BEGIN
 SELECT min(e.execution_id) INTO tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code='20261209102500_lf_open_successor_execution_v1'
 AND e.target_path='supabase/migrations/20261209102500_lf_open_successor_execution_v1.sql' AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id') HAVING count(*)=1;
 IF tr IS NULL OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN RAISE EXCEPTION 'SUCCESSOR_TRAIN_AUTHORITY_REQUIRED'; END IF;
 SELECT min(e.execution_id) INTO eid FROM public.lf_operation_execution e
 WHERE e.operation_code='CREACION_SKILL_LF' AND e.target_type='SKILL' AND e.target_code='LF_SKILL_OPEN_SUCCESSOR_EXECUTION' AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_path='skills/lf_skill_open_successor_execution' AND e.status='IN_PROGRESS'
 AND e.manifest->>'automatic_impact'='BLOQUEADO' AND e.manifest->'runtime_enabled'='false'::jsonb AND e.manifest->'production_impact'='false'::jsonb HAVING count(*)=1;
 IF eid IS NULL OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=eid AND step_id='contract_judge' AND status='STEP_CLEAN_PASS')
 OR EXISTS(SELECT 1 FROM public.lf_operation_steps s WHERE s.operation_code='CREACION_SKILL_LF' AND s.required AND s.active AND coalesce(s.execution_order,s.step_order)<=360
 AND NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps es WHERE es.execution_id=eid AND es.step_id=s.step_id AND es.step_order=s.step_order AND es.status='STEP_CLEAN_PASS'))
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps s CROSS JOIN LATERAL jsonb_array_elements(s.evidence_payload->'readback_files') f
 WHERE s.execution_id=eid AND s.step_id='github_readback' AND s.status='STEP_CLEAN_PASS' AND s.evidence_payload->>'sha_match_status'='PASS' AND f->>'path'='skills/lf_skill_open_successor_execution/SKILL.md' AND f->>'file_sha'='123e8b20eceed95783a22e46348f706adf974905')
 THEN RAISE EXCEPTION 'SUCCESSOR_PUBLISHED_CREATOR_EVIDENCE_REQUIRED'; END IF;
 rev:=public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF');
 IF public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',rev) IS NOT TRUE THEN RAISE EXCEPTION 'SUCCESSOR_PROFILE_QUALIFICATION_REQUIRED'; END IF;
END $preflight$;
-- Candidate: tested in isolated PG17; no production execution or registration here.
CREATE FUNCTION public.lf_skill_h_open_successor_propose_v1(p_input jsonb)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SET search_path TO 'pg_catalog','public' AS $handler$
DECLARE p text:=p_input->>'predecessor_execution_id'; c jsonb:=p_input->'candidate'; n integer; next_id text;
BEGIN
 IF jsonb_typeof(p_input) IS DISTINCT FROM 'object'
 OR (p_input-ARRAY['predecessor_execution_id','candidate','reason','_trusted'])<>'{}'::jsonb
 OR jsonb_typeof(p_input->'predecessor_execution_id') IS DISTINCT FROM 'string'
 OR length(coalesce(p,''))>180
 OR jsonb_typeof(p_input->'reason') IS DISTINCT FROM 'string'
 OR length(btrim(coalesce(p_input->>'reason',''))) NOT BETWEEN 1 AND 1000
 OR jsonb_typeof(c) IS DISTINCT FROM 'object'
 OR (c-ARRAY['branch','commit_sha','tree'])<>'{}'::jsonb
 OR jsonb_typeof(c->'branch') IS DISTINCT FROM 'string'
 OR coalesce(c->>'branch','') !~ '^lf/candidate/[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)*$'
 OR jsonb_typeof(c->'commit_sha') IS DISTINCT FROM 'string'
 OR coalesce(c->>'commit_sha','') !~ '^[0-9a-f]{40}$'
 OR jsonb_typeof(c->'tree') IS DISTINCT FROM 'string'
 OR coalesce(c->>'tree','') !~ '^[0-9a-f]{40}$'
 THEN RAISE EXCEPTION 'SUCCESSOR_INPUT_INVALID'; END IF;
 IF p ~ '^EXEC-SKILL-[A-Z0-9]{16}$' THEN next_id:=p||'-001';
 ELSIF p ~ '^EXEC-[A-Z0-9-]+-[0-9]{3}$' THEN
   n:=right(p,3)::integer;
   IF n>=999 THEN RAISE EXCEPTION 'SUCCESSOR_IDENTITY_OVERFLOW'; END IF;
   next_id:=left(p,length(p)-3)||lpad((n+1)::text,3,'0');
 ELSE RAISE EXCEPTION 'SUCCESSOR_PREDECESSOR_ID_INVALID'; END IF;
 RETURN jsonb_build_object('status','SUCCESSOR_OPENED_REPLAY_REQUIRED',
   'predecessor_execution_id',p,'successor_execution_id',next_id,'candidate_tree',c->>'tree',
   'candidate_commit',c->>'commit_sha','candidate_branch',c->>'branch',
   'effect_verified',false,'next_action','REPLAY_EXISTING_CREATOR_STEPS_10_170',
   'owner_verification','DEFER_TO_GOVERNED_SUCCESSOR_RECEIVER');
END $handler$;

CREATE FUNCTION public.lf_open_successor_ledger_sha256_v1(p_execution_id text,p_only_init boolean)
RETURNS text LANGUAGE sql STABLE SET search_path TO 'pg_catalog','public','extensions' AS $ledger$
 SELECT encode(extensions.digest(convert_to(jsonb_agg(jsonb_build_object(
 'step_id',step_id,'step_order',step_order,'status',status,'evidence_ref',evidence_ref,
 'evidence_payload',evidence_payload,'created_by_execution_id',created_by_execution_id)
 ORDER BY step_order)::text,'UTF8'),'sha256'),'hex')
 FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id
 AND (NOT p_only_init OR step_id='init_execution');
$ledger$;

CREATE FUNCTION public.lf_skill_o_open_successor_v1(p_child text,p_input jsonb,p_parent text,p_run text,p_request_sha text)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO 'pg_catalog','public','extensions' AS $opener$
DECLARE
 prior public.lf_operation_execution%rowtype; par public.lf_operation_execution%rowtype;
 proposal jsonb; t jsonb:=p_input->'_trusted'; c jsonb:=p_input->'candidate'; caller jsonb:=t->'caller';
 cp jsonb:=t->'candidate_proof'; mp jsonb:=t->'main_proof'; route jsonb; preflight jsonb;
 rev text; old_hash text; init_hash text; descriptor_revision text; src_ref text; binding jsonb;
 reserved jsonb; m jsonb; event_id bigint; lock_key bigint; n integer; expected_main_tree text;
 repo constant text:='cristhianlujan/claude-persona-lf-patch';
 op constant text:='CREACION_PERFIL_LF'; skill constant text:='LF_SKILL_OPEN_SUCCESSOR_EXECUTION';
 repairer constant text:='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF';
 method constant text:='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1';
 native_method constant text:='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1';
 wf constant text:=repo||'/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main';
BEGIN
 proposal:=public.lf_skill_h_open_successor_propose_v1(p_input);
 IF p_child IS DISTINCT FROM proposal->>'successor_execution_id'
 OR coalesce(p_run,'') !~ '^RUN-[A-Z0-9]{16,24}$'
 OR jsonb_typeof(t) IS DISTINCT FROM 'object' OR t->>'predecessor_execution_id' IS DISTINCT FROM p_input->>'predecessor_execution_id'
 OR caller->>'method' IS DISTINCT FROM method OR caller->>'native_method' IS DISTINCT FROM native_method
 OR caller->>'repository' IS DISTINCT FROM repo OR caller->>'workflow_ref' IS DISTINCT FROM wf
 OR coalesce(caller->>'workflow_sha','') !~ '^[0-9a-f]{40}$' OR coalesce(caller->>'run_id','') !~ '^[1-9][0-9]{4,19}$'
 OR coalesce(t->>'main_sha','') !~ '^[0-9a-f]{40}$'
 OR jsonb_typeof(cp) IS DISTINCT FROM 'object' OR jsonb_typeof(mp) IS DISTINCT FROM 'object'
 OR cp->>'branch' IS DISTINCT FROM c->>'branch' OR cp->>'commit_sha' IS DISTINCT FROM c->>'commit_sha'
 OR cp->>'tree' IS DISTINCT FROM c->>'tree' OR cp->'ref_stable' IS DISTINCT FROM 'true'::jsonb
 OR cp->'tree_truncated' IS DISTINCT FROM 'false'::jsonb
 OR coalesce(cp->>'root_tree_sha','') !~ '^[0-9a-f]{40}$' OR coalesce(cp->>'profiles_tree_sha','') !~ '^[0-9a-f]{40}$'
 OR mp->>'main_sha' IS DISTINCT FROM t->>'main_sha' OR mp->'ref_stable' IS DISTINCT FROM 'true'::jsonb
 OR mp->'tree_truncated' IS DISTINCT FROM 'false'::jsonb
 OR coalesce(mp->>'root_tree_sha','') !~ '^[0-9a-f]{40}$' OR coalesce(mp->>'profiles_tree_sha','') !~ '^[0-9a-f]{40}$'
 THEN RAISE EXCEPTION 'SUCCESSOR_TRUSTED_CANDIDATE_INVALID'; END IF;
 SELECT * INTO par FROM public.lf_operation_execution WHERE execution_id=p_parent AND operation_code='EJECUCION_PERFIL_LF'
 AND target_type='PERFIL' AND target_code=repairer AND status='IN_PROGRESS' FOR UPDATE;
 IF NOT FOUND OR par.request_sha256 IS DISTINCT FROM p_request_sha
 OR par.manifest->'read_only' IS DISTINCT FROM 'true'::jsonb OR par.manifest->'no_write' IS DISTINCT FROM 'true'::jsonb
 OR par.manifest->'governed_repair_write' IS DISTINCT FROM 'false'::jsonb OR par.manifest->'promotion_allowed' IS DISTINCT FROM 'false'::jsonb
 OR par.manifest#>>'{router_profile_handoff,profile_code}' IS DISTINCT FROM repairer
 OR par.manifest#>>'{router_profile_handoff,business}' IS DISTINCT FROM 'LF'
 OR par.manifest#>>'{router_profile_handoff,channel}' IS DISTINCT FROM 'PROGRAMACION'
 OR par.manifest#>'{router_profile_handoff,router_authorization_receipt,profile_execution_allowed}' IS DISTINCT FROM 'true'::jsonb
 OR par.manifest#>'{router_profile_handoff,router_authorization_receipt,effect_authority}' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'SUCCESSOR_PARENT_NOT_AUTHORIZED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lf_skill_invocation_v1 i WHERE i.skill_run_id=p_run AND i.skill_code=skill
  AND i.parent_execution_id=p_parent AND i.child_execution_id=p_child AND i.profile_code=repairer AND i.status='COMPLETED'
  AND i.input_sha256=encode(extensions.digest(convert_to('LF_SUCCESSOR_LOGICAL_V1:'||(p_input-'_trusted')::text,'UTF8'),'sha256'),'hex')
  AND i.output=proposal AND i.evidence_ref='SKILLRUN:'||p_run||':'||encode(extensions.digest(convert_to(i.output::text,'UTF8'),'sha256'),'hex'))
 THEN RAISE EXCEPTION 'SUCCESSOR_INVOCATION_UNBOUND'; END IF;
 SELECT d.source_revision,d.source_ref INTO descriptor_revision,src_ref
 FROM public.lf_skill_catalog_v1 c0 JOIN public.lf_skill_selector_policy_v1 p0 USING(skill_code)
 JOIN public.lf_skill_selection_registry_v1 d USING(skill_code)
 WHERE c0.skill_code=skill AND c0.status='READY' AND c0.effect='WRITE_GOVERNED' AND c0.required_operation=op
 AND c0.handler_fn='lf_skill_h_open_successor_propose_v1' AND c0.opener_fn='lf_skill_o_open_successor_v1'
 AND c0.child_caller=jsonb_build_object('method',method,'repository',repo,'workflow_ref',wf)
 AND p0.profile_code=repairer AND p0.required_operation=op AND p0.enabled AND p0.owner_decision_required=false
 AND p0.channels=ARRAY['PROGRAMACION'] AND p0.allowed_effects=ARRAY['WRITE_GOVERNED']
 AND p0.applicability_contract->>'selection_business'='LF' AND d.descriptor_status='CURRENT'
 AND d.source_revision ~ '^gitblob:[0-9a-f]{40}$'
 AND d.source_ref='github://'||repo||'/skills/lf_skill_open_successor_execution/SKILL.md'
 AND d.descriptor->>'schema_version'='LF_SKILL_SELECTION_DESCRIPTOR_V1'
 AND d.descriptor->>'handler_sha256'=encode(extensions.digest(convert_to(pg_get_functiondef('public.lf_skill_h_open_successor_propose_v1(jsonb)'::regprocedure),'UTF8'),'sha256'),'hex')
 AND d.descriptor->>'opener_sha256'=encode(extensions.digest(convert_to(pg_get_functiondef('public.lf_skill_o_open_successor_v1(text,jsonb,text,text,text)'::regprocedure),'UTF8'),'sha256'),'hex');
 IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 WHERE profile_code=repairer
  AND operation_code=op AND status='ACTIVE' AND self_update_allowed=false)
 THEN RAISE EXCEPTION 'SUCCESSOR_CATALOG_AUTHORITY_INVALID'; END IF;
 SELECT * INTO prior FROM public.lf_operation_execution WHERE execution_id=p_input->>'predecessor_execution_id';
 IF NOT FOUND THEN RAISE EXCEPTION 'SUCCESSOR_PREDECESSOR_NOT_FOUND'; END IF;
 -- Same code/path transaction locks as the existing native profile-create opener.
 FOR lock_key IN SELECT DISTINCT k FROM unnest(ARRAY[
  hashtextextended('LF_PROFILE_CREATE_CODE:'||prior.target_code,0),
  hashtextextended('LF_PROFILE_CREATE_PATH:'||repo||':'||prior.target_path,0)]) AS keys(k) ORDER BY k
 LOOP PERFORM pg_advisory_xact_lock(lock_key); END LOOP;
 SELECT * INTO STRICT prior FROM public.lf_operation_execution WHERE execution_id=p_input->>'predecessor_execution_id' FOR UPDATE;
 IF prior.status IS DISTINCT FROM 'IN_PROGRESS' OR prior.completed_at IS NOT NULL
 OR prior.operation_code IS DISTINCT FROM op OR prior.target_type IS DISTINCT FROM 'PERFIL'
 OR prior.target_repo IS DISTINCT FROM repo OR coalesce(prior.target_code,'') !~ '^PERFIL-[A-Z0-9-]+-LF$'
 OR coalesce(prior.target_path,'') !~ '^profiles/[a-z0-9][a-z0-9_-]*$'
 OR coalesce(prior.request_sha256,'') !~ '^[0-9a-f]{64}$'
 OR prior.manifest->'production_authorized' IS DISTINCT FROM 'false'::jsonb
 OR prior.manifest->'runtime_enabled' IS DISTINCT FROM 'false'::jsonb
 OR prior.manifest->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
 OR prior.manifest->'github_write_executed' IS DISTINCT FROM 'false'::jsonb
 OR prior.manifest->'runtime_write_executed' IS DISTINCT FROM 'false'::jsonb
 OR prior.manifest->'automatic_impact_authorized' IS DISTINCT FROM 'false'::jsonb
 OR t->>'target_code' IS DISTINCT FROM prior.target_code OR t->>'target_path' IS DISTINCT FROM prior.target_path
 OR cp->>'target_path' IS DISTINCT FROM prior.target_path OR mp->>'target_path' IS DISTINCT FROM prior.target_path
 THEN RAISE EXCEPTION 'SUCCESSOR_PREDECESSOR_SCOPE_INVALID'; END IF;
 expected_main_tree:=prior.manifest#>>'{documentary_preflight,profile_source_tree_sha}';
 IF expected_main_tree IS NOT NULL THEN
  IF expected_main_tree !~ '^[0-9a-f]{40}$' OR mp->>'profile_tree_sha' IS DISTINCT FROM expected_main_tree
  THEN RAISE EXCEPTION 'SUCCESSOR_MAIN_BASELINE_DRIFT'; END IF;
 ELSIF prior.manifest#>'{github_target_absence,target_absent}'='true'::jsonb THEN
  IF mp->'profile_tree_sha' IS DISTINCT FROM 'null'::jsonb THEN RAISE EXCEPTION 'SUCCESSOR_MAIN_BASELINE_DRIFT'; END IF;
 ELSIF prior.manifest#>>'{documentary_preflight,profile_source_phase}'='TARGET_ABSENT' THEN
  IF mp->'profile_tree_sha' IS DISTINCT FROM 'null'::jsonb THEN RAISE EXCEPTION 'SUCCESSOR_MAIN_BASELINE_DRIFT'; END IF;
 ELSE RAISE EXCEPTION 'SUCCESSOR_MAIN_BASELINE_UNBOUND'; END IF;
 -- Lock the original ledger, reject any nonclean or write-bearing receipt, never transfer approvals.
 PERFORM 1 FROM public.lf_operation_execution_steps WHERE execution_id=prior.execution_id FOR SHARE;
 SELECT count(*) INTO n FROM public.lf_operation_execution_steps WHERE execution_id=prior.execution_id;
 old_hash:=public.lf_open_successor_ledger_sha256_v1(prior.execution_id,false);
 IF n<1 OR coalesce(old_hash,'') !~ '^[0-9a-f]{64}$'
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=prior.execution_id AND step_id='init_execution' AND status='STEP_CLEAN_PASS')
 OR EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=prior.execution_id
  AND (status<>'STEP_CLEAN_PASS' OR step_id IN ('github_write','github_readback','close','report_output')))
 THEN RAISE EXCEPTION 'SUCCESSOR_PREWRITE_LEDGER_INVALID'; END IF;
 IF EXISTS(SELECT 1 FROM public.lf_activos a WHERE upper(a.codigo_activo)=prior.target_code OR
    (a.archived_at IS NULL AND lower(rtrim(coalesce(a.ruta_esperada,''),'/'))=prior.target_path))
 OR EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=p_child OR
    (e.execution_id<>prior.execution_id AND e.operation_code=op AND e.target_type='PERFIL'
    AND (upper(e.target_code)=prior.target_code OR (e.target_repo=repo AND lower(rtrim(e.target_path,'/'))=prior.target_path))
    AND e.status NOT IN ('ABANDONED','CANCELLED','SUPERSEDED')))
 OR (SELECT count(*) FROM private.lf_event_type_contracts_v2 WHERE event_type='ARTIFACT_RECONCILED' AND active AND contract_mode='OPERATIONAL' AND 'operational-event/v2'=ANY(allowed_evidence_schemas))<>1
 THEN RAISE EXCEPTION 'SUCCESSOR_TARGET_RESERVED_OR_EVENT_INVALID'; END IF;
 rev:=public.lf_operation_revision_sha256_v1(op);
 IF coalesce(rev,'') !~ '^[0-9a-f]{64}$' OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT TRUE
 THEN RAISE EXCEPTION 'SUCCESSOR_QUALIFICATION_REQUIRED'; END IF;
 route:=public.lf_router_governed_caller_route_v1(caller||jsonb_build_object('production_authorized',false,'runtime_enabled',false,'promotion_authorized',false),prior.target_code,prior.target_path);
 IF route->>'status' IS DISTINCT FROM 'ROUTER_REDERIVED' OR route->>'caller_code' IS DISTINCT FROM 'CALLER-GHA-NATIVE-PROFILE-CREATE-V1'
 OR route#>>'{router_result,status}' IS DISTINCT FROM 'READY_TO_EXECUTE'
 OR route#>>'{router_result,operation_code}' IS DISTINCT FROM op OR route#>>'{router_result,action_code}' IS DISTINCT FROM 'PROFILE_CREATE'
 OR route#>'{semantic_request,positive_target_refs}' IS DISTINCT FROM jsonb_build_array(prior.target_code)
 OR coalesce(route->>'semantic_receipt_sha256','') !~ '^[0-9a-f]{64}$' OR route->'downstream_execution_allowed' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'SUCCESSOR_ROUTER_REDERIVATION_DENIED'; END IF;
 preflight:=jsonb_build_object('run_id',caller->>'run_id','run_url','https://github.com/'||repo||'/actions/runs/'||(caller->>'run_id'),
 'workflow_sha',caller->>'workflow_sha','main_revision',t->>'main_sha','profile_source_tree_sha',mp->'profile_tree_sha',
 'profile_source_phase',CASE WHEN mp->>'profile_tree_sha' IS NULL THEN 'TARGET_ABSENT' WHEN mp->>'profile_tree_sha'=c->>'tree' THEN 'PUBLISHED_READBACK' ELSE 'BASELINE_PREPARATION' END,
 'candidate_source_tree_sha',c->>'tree','semantic_receipt_sha256',route->>'semantic_receipt_sha256','downstream_execution_allowed',false);
 -- Fresh manifest: only intrinsic lifecycle/request provenance is inherited, never approvals or old snapshots.
 m:=jsonb_build_object('schema_version',1,'creator_asset','ACT-0045','router','ACT-0001',
 'execution_mode',coalesce(prior.manifest->>'execution_mode','GPT_NATIVE'),
 'router_governed_caller_code','CALLER-GHA-NATIVE-PROFILE-CREATE-V1','router_semantic_receipt_sha256',route->>'semantic_receipt_sha256',
 'profile_handoff',jsonb_build_object('source_execution_id',p_parent,'skill_run_id',p_run,'via','SKILL_INVOKER'),
 'initial_main_revision',t->>'main_sha','target_root_path',prior.target_path,'caller_run_id',caller->>'run_id','caller_workflow_sha',caller->>'workflow_sha',
 'documentary_preflight',preflight,'supersedes_execution',prior.execution_id,
 'supersedes_candidate_tree',prior.manifest#>'{documentary_preflight,candidate_source_tree_sha}',
 'predecessor_ledger_sha256',old_hash,'historical_step_approvals_transfer',false,
 'github_write_executed',false,'runtime_write_executed',false,'runtime_enabled',false,'production_authorized',false,
 'promotion_allowed',false,'promotion_authorized',false,'automatic_impact_authorized',false,
 'successor_reason',p_input->>'reason','successor_candidate',c,'successor_candidate_proof',cp,'successor_main_proof',mp)
 || CASE WHEN prior.manifest ? 'lifecycle_decision_number' THEN jsonb_build_object('lifecycle_decision_number',prior.manifest->'lifecycle_decision_number') ELSE '{}'::jsonb END
 || CASE WHEN prior.manifest ? 'issue_number' THEN jsonb_build_object('issue_number',prior.manifest->'issue_number') ELSE '{}'::jsonb END
 || public.lf_skill_child_caller_manifest_v1(skill);
 reserved:=public.lf_profile_creation_begin_v1(p_child,prior.target_code,repo,prior.target_path,prior.request_sha256,
 'profile-successor-v1:'||encode(extensions.digest(convert_to(prior.execution_id,'UTF8'),'sha256'),'hex'),p_parent,m);
 IF reserved->>'result' IS DISTINCT FROM 'RESERVED_NEW_EXECUTION' OR reserved->>'execution_id' IS DISTINCT FROM p_child
 OR reserved->>'status' IS DISTINCT FROM 'IN_PROGRESS' OR reserved->>'init_step' IS DISTINCT FROM 'RECORDED' OR reserved->>'next_step' IS DISTINCT FROM 'router'
 OR public.lf_creator_pinned_revision_read_v1(p_child) IS DISTINCT FROM rev
 OR (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id=p_child)<>1
 THEN RAISE EXCEPTION 'SUCCESSOR_BEGIN_READBACK_FAILED'; END IF;
 init_hash:=public.lf_open_successor_ledger_sha256_v1(p_child,true);
 IF coalesce(init_hash,'') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'SUCCESSOR_INIT_LEDGER_INVALID'; END IF;
 binding:=jsonb_build_object('schema_version','LF_CREATOR_CONTINUITY_BINDING_V1','source_kind','GOVERNED_SUCCESSOR_SKILL',
 'execution_id',p_child,'operation_code',op,'target_code',prior.target_code,'target_path',prior.target_path,'repository',repo,
 'historical_parent_execution_id',p_parent,'historical_ledger_sha256',init_hash,'caller_method',native_method,'workflow_ref',wf,
 'scope','PREWRITE_EVIDENCE_ONLY','production_authorized',false,'promotion_authorized',false,'github_write_allowed',false,
 'candidate_tree',c->>'tree','operation_revision_sha256',rev,'bound_by_execution_id',p_parent,
 'qualification_revalidated',true,'historical_provenance_preserved',true,'historical_step_approvals_transfer',false,
 'predecessor_execution_id',prior.execution_id,'predecessor_ledger_sha256',old_hash,'skill_run_id',p_run,
 'skill_source_revision',descriptor_revision,'invoker_request_sha256',p_request_sha,'predecessor_request_sha256',prior.request_sha256,
 'input_sha256',encode(extensions.digest(convert_to('LF_SUCCESSOR_LOGICAL_V1:'||(p_input-'_trusted')::text,'UTF8'),'sha256'),'hex'));
 UPDATE public.lf_operation_execution SET manifest=manifest||jsonb_build_object('creator_continuity_binding',binding),
 updated_by_execution_id=p_parent,updated_at=clock_timestamp() WHERE execution_id=p_child AND status='IN_PROGRESS';
 IF NOT FOUND THEN RAISE EXCEPTION 'SUCCESSOR_BIND_FAILED'; END IF;
 INSERT INTO public.lf_eventos(evento_tipo,entidad_tipo,entidad_codigo,descripcion,severidad,origen,created_by_execution_id,payload)
 VALUES('ARTIFACT_RECONCILED','EXECUTION','LF.PROFILE_CREATOR_SUCCESSOR.'||prior.execution_id,
 'Governed profile creation successor; predecessor evidence retained without approval transfer','INFO','DERIVE_FROM_EXECUTION_ID',p_parent,
 jsonb_build_object('evidence_schema_version','operational-event/v2','execution_id',p_parent,'producer',skill,
 'purpose','Preserve history and open one qualified prewrite successor','occurred_at',clock_timestamp(),'acceptance_declared',false,
 'historical_execution_id',prior.execution_id,'successor_execution_id',p_child,'candidate_tree',c->>'tree','historical_ledger_sha256',old_hash,
 'historical_pass_steps',n,'historical_step_approvals_transfer',false,'disposition','SUPERSEDED','write_observed',false,'cutover_admitted',false,'skill_run_id',p_run))
 RETURNING id INTO event_id;
 UPDATE public.lf_operation_execution SET status='SUPERSEDED',completed_at=clock_timestamp(),updated_by_execution_id=p_parent
 WHERE execution_id=prior.execution_id AND status='IN_PROGRESS';
 IF NOT FOUND OR public.lf_open_successor_ledger_sha256_v1(prior.execution_id,false) IS DISTINCT FROM old_hash
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=prior.execution_id AND status='SUPERSEDED' AND manifest=prior.manifest)
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=p_child AND status='IN_PROGRESS'
  AND request_sha256=prior.request_sha256 AND manifest->'creator_continuity_binding'=binding)
 OR (SELECT count(*) FROM public.lf_operation_execution WHERE operation_code=op AND target_code=prior.target_code AND status='IN_PROGRESS')<>1
 OR NOT EXISTS(SELECT 1 FROM public.lf_eventos WHERE id=event_id AND payload->>'successor_execution_id'=p_child)
 OR public.lf_profile_continuity_qualification_read_v1(p_child,rev) IS NOT TRUE
 THEN RAISE EXCEPTION 'SUCCESSOR_ATOMIC_POSTCONDITION_FAILED'; END IF;
 RETURN reserved||jsonb_build_object('status','SUCCESSOR_OPENED_REPLAY_REQUIRED','predecessor_execution_id',prior.execution_id,'successor_execution_id',p_child,
 'candidate_tree',c->>'tree','predecessor_ledger_sha256',old_hash,'event_id',event_id,'effect_verified',false);
END $opener$;

-- Independent durable readback used by the existing continuity and terminal-effect gates.
CREATE FUNCTION public.lf_open_successor_binding_valid_v1(p_execution_id text,p_revision text)
RETURNS boolean LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog','public','extensions' AS $binding$
DECLARE e public.lf_operation_execution%rowtype; p public.lf_operation_execution%rowtype; par public.lf_operation_execution%rowtype; b jsonb; inv public.lf_skill_invocation_v1%rowtype;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN RETURN false; END IF;
 b:=e.manifest->'creator_continuity_binding';
 IF b->>'source_kind' IS DISTINCT FROM 'GOVERNED_SUCCESSOR_SKILL'
 OR b->>'bound_by_execution_id' IS DISTINCT FROM e.created_by_execution_id
 OR b->>'predecessor_execution_id' IS DISTINCT FROM e.manifest->>'supersedes_execution'
 OR b->>'predecessor_ledger_sha256' IS DISTINCT FROM e.manifest->>'predecessor_ledger_sha256'
 OR coalesce(b->>'predecessor_ledger_sha256','') !~ '^[0-9a-f]{64}$'
 OR b->'historical_step_approvals_transfer' IS DISTINCT FROM 'false'::jsonb OR e.manifest->'historical_step_approvals_transfer' IS DISTINCT FROM 'false'::jsonb
 OR b->>'historical_ledger_sha256' IS DISTINCT FROM public.lf_open_successor_ledger_sha256_v1(e.execution_id,true)
 OR e.manifest#>>'{profile_handoff,source_execution_id}' IS DISTINCT FROM e.created_by_execution_id
 OR e.manifest#>>'{profile_handoff,skill_run_id}' IS DISTINCT FROM b->>'skill_run_id'
 OR b->>'operation_revision_sha256' IS DISTINCT FROM p_revision
 THEN RETURN false; END IF;
 SELECT * INTO p FROM public.lf_operation_execution WHERE execution_id=b->>'predecessor_execution_id';
 IF NOT FOUND OR p.status IS DISTINCT FROM 'SUPERSEDED' OR p.operation_code IS DISTINCT FROM e.operation_code
 OR p.target_type IS DISTINCT FROM e.target_type OR p.target_code IS DISTINCT FROM e.target_code
 OR p.target_repo IS DISTINCT FROM e.target_repo OR p.target_path IS DISTINCT FROM e.target_path
 OR p.request_sha256 IS DISTINCT FROM e.request_sha256 OR b->>'predecessor_request_sha256' IS DISTINCT FROM p.request_sha256
 OR p.manifest->'lifecycle_decision_number' IS DISTINCT FROM e.manifest->'lifecycle_decision_number'
 OR public.lf_open_successor_ledger_sha256_v1(p.execution_id,false) IS DISTINCT FROM b->>'predecessor_ledger_sha256'
 THEN RETURN false; END IF;
 SELECT * INTO par FROM public.lf_operation_execution WHERE execution_id=e.created_by_execution_id AND operation_code='EJECUCION_PERFIL_LF'
 AND target_type='PERFIL' AND target_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF';
 IF NOT FOUND OR par.request_sha256 IS DISTINCT FROM b->>'invoker_request_sha256'
 OR par.manifest#>>'{router_profile_handoff,business}' IS DISTINCT FROM 'LF'
 OR par.manifest#>>'{router_profile_handoff,channel}' IS DISTINCT FROM 'PROGRAMACION' THEN RETURN false; END IF;
 SELECT * INTO inv FROM public.lf_skill_invocation_v1 WHERE skill_run_id=b->>'skill_run_id' AND skill_code='LF_SKILL_OPEN_SUCCESSOR_EXECUTION'
 AND parent_execution_id=par.execution_id AND child_execution_id=e.execution_id AND profile_code=par.target_code AND status='COMPLETED';
 IF NOT FOUND OR inv.input_sha256 IS DISTINCT FROM b->>'input_sha256'
 OR inv.output->>'predecessor_execution_id' IS DISTINCT FROM p.execution_id OR inv.output->>'successor_execution_id' IS DISTINCT FROM e.execution_id
 OR inv.output->>'candidate_tree' IS DISTINCT FROM b->>'candidate_tree'
 OR inv.output->>'candidate_commit' IS DISTINCT FROM e.manifest#>>'{successor_candidate,commit_sha}'
 OR inv.output->>'candidate_branch' IS DISTINCT FROM e.manifest#>>'{successor_candidate,branch}'
 OR inv.evidence_ref IS DISTINCT FROM 'SKILLRUN:'||inv.skill_run_id||':'||encode(extensions.digest(convert_to(inv.output::text,'UTF8'),'sha256'),'hex')
 OR NOT EXISTS(SELECT 1 FROM public.lf_skill_selection_registry_v1 d WHERE d.skill_code=inv.skill_code AND d.descriptor_status='CURRENT' AND d.source_revision=b->>'skill_source_revision' AND inv.created_at>=d.synced_at)
 OR (SELECT count(*) FROM public.lf_eventos v WHERE v.evento_tipo='ARTIFACT_RECONCILED' AND v.created_by_execution_id=par.execution_id
 AND v.payload->>'producer'=inv.skill_code AND v.payload->>'skill_run_id'=inv.skill_run_id
 AND v.payload->>'historical_execution_id'=p.execution_id AND v.payload->>'successor_execution_id'=e.execution_id
 AND v.payload->>'historical_ledger_sha256'=b->>'predecessor_ledger_sha256' AND v.payload->>'candidate_tree'=b->>'candidate_tree'
 AND v.payload->'historical_step_approvals_transfer'='false'::jsonb AND v.payload->>'disposition'='SUPERSEDED')<>1
 THEN RETURN false; END IF;
 RETURN true;
END $binding$;

CREATE FUNCTION public.lf_open_successor_effect_readback_v1(p_child text,p_run text,p_parent text,p_expected jsonb)
RETURNS boolean LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog','public' AS $effect$
DECLARE e public.lf_operation_execution%rowtype; rev text;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_child AND status='IN_PROGRESS' AND operation_code='CREACION_PERFIL_LF' AND target_type='PERFIL';
 IF NOT FOUND OR e.target_code IS DISTINCT FROM p_expected->>'target_code'
 OR e.target_path IS DISTINCT FROM p_expected->>'target_path' OR e.created_by_execution_id IS DISTINCT FROM p_parent
 OR e.manifest#>>'{profile_handoff,skill_run_id}' IS DISTINCT FROM p_run
 OR e.manifest->>'supersedes_execution' IS DISTINCT FROM p_expected->>'predecessor_execution_id'
 OR p_expected->>'terminal_milestone' IS DISTINCT FROM 'SUCCESSOR_OPENED_REPLAY_VERIFIED'
 OR p_expected->'last_required_replay_order' IS DISTINCT FROM '170'::jsonb
 OR e.manifest->'runtime_write_executed' IS DISTINCT FROM 'false'::jsonb
 OR e.manifest->'automatic_impact_authorized' IS DISTINCT FROM 'false'::jsonb
 THEN RETURN false; END IF;
 rev:=public.lf_creator_pinned_revision_read_v1(p_child);
 IF public.lf_profile_continuity_qualification_read_v1(p_child,rev) IS NOT TRUE
 OR public.lf_open_successor_binding_valid_v1(p_child,rev) IS NOT TRUE
 OR (SELECT count(*) FROM public.lf_operation_steps WHERE operation_code=e.operation_code AND required AND active AND coalesce(execution_order,step_order) BETWEEN 10 AND 170)<>17
 OR EXISTS(SELECT 1 FROM public.lf_operation_steps st
 LEFT JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=st.operation_code AND j.step_id=st.step_id AND j.step_order=st.step_order AND j.status='ACTIVE_ENFORCEMENT'
 LEFT JOIN public.lf_operation_execution_steps es ON es.execution_id=p_child AND es.step_id=st.step_id AND es.step_order=st.step_order
 WHERE st.operation_code=e.operation_code AND st.required AND st.active AND coalesce(st.execution_order,st.step_order) BETWEEN 10 AND 170
 AND (j.clean_result_value IS NULL OR es.status IS DISTINCT FROM j.clean_result_value))
 OR EXISTS(SELECT 1 FROM public.lf_operation_execution_steps es WHERE es.execution_id=p_child AND es.step_id IN ('github_write','github_readback','close','report_output'))
 THEN RETURN false; END IF;
 RETURN true;
END $effect$;

REVOKE ALL ON FUNCTION public.lf_skill_h_open_successor_propose_v1(jsonb),public.lf_skill_o_open_successor_v1(text,jsonb,text,text,text),public.lf_open_successor_ledger_sha256_v1(text,boolean),public.lf_open_successor_binding_valid_v1(text,text),public.lf_open_successor_effect_readback_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;

DO $patch$
DECLARE fn regprocedure:='public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure; before_def text; after_def text; before_acl aclitem[];
BEGIN
 SELECT pg_get_functiondef(fn),proacl INTO STRICT before_def,before_acl FROM pg_proc WHERE oid=fn;
 IF md5(before_def) IS DISTINCT FROM '3e8527385d90e0b42e09179f3f181ae6' THEN RAISE EXCEPTION 'SUCCESSOR_PREIMAGE_DRIFT:lf_skill_invoke_v1'; END IF;
 after_def:=before_def;
 IF length(after_def)-length(replace(after_def,$old$v_in := encode(extensions.digest(convert_to(coalesce(p_input,'{}'::jsonb)::text,'UTF8'),'sha256'),'hex');$old$,''))<>length($old$v_in := encode(extensions.digest(convert_to(coalesce(p_input,'{}'::jsonb)::text,'UTF8'),'sha256'),'hex');$old$) THEN RAISE EXCEPTION 'SUCCESSOR_INPUT_HASH_ANCHOR_DRIFT'; END IF;
 after_def:=replace(after_def,$old$v_in := encode(extensions.digest(convert_to(coalesce(p_input,'{}'::jsonb)::text,'UTF8'),'sha256'),'hex');$old$,$new$v_in := encode(extensions.digest(convert_to(coalesce(p_input,'{}'::jsonb)::text,'UTF8'),'sha256'),'hex');
  v_attempt_sha := v_in;
  IF p_skill='LF_SKILL_OPEN_SUCCESSOR_EXECUTION' THEN
    v_in := encode(extensions.digest(convert_to('LF_SUCCESSOR_LOGICAL_V1:'||(coalesce(p_input,'{}'::jsonb)-'_trusted')::text,'UTF8'),'sha256'),'hex');
  END IF;$new$);
 IF length(after_def)-length(replace(after_def,$old$v_prior_count integer; v_rule_receipt jsonb;$old$,''))<>1*length($old$v_prior_count integer; v_rule_receipt jsonb;$old$) THEN RAISE EXCEPTION 'SUCCESSOR_RETRY_ANCHOR_DRIFT'; END IF;
 after_def:=replace(after_def,$old$v_prior_count integer; v_rule_receipt jsonb;$old$,$new$v_prior_count integer; v_rule_receipt jsonb; v_attempt_sha text; v_lookup_sha text;$new$);
 IF length(after_def)-length(replace(after_def,$old$        select count(*) into v_prior_count$old$,''))<>1*length($old$        select count(*) into v_prior_count$old$) THEN RAISE EXCEPTION 'SUCCESSOR_RETRY_ANCHOR_DRIFT'; END IF;
 after_def:=replace(after_def,$old$        select count(*) into v_prior_count$old$,$new$        -- Serialize on the logical request. A completed reservation is replayed
        -- across OIDC runs; rejected proof attempts keep their exact input hash.
        v_lookup_sha:=v_in;
        IF p_skill='LF_SKILL_OPEN_SUCCESSOR_EXECUTION' AND NOT EXISTS(
          SELECT 1 FROM public.lf_skill_invocation_v1 i WHERE i.parent_execution_id=p_execution_id AND i.skill_code=p_skill AND i.input_sha256=v_in
        ) THEN v_lookup_sha:=v_attempt_sha; END IF;
        select count(*) into v_prior_count$new$);
 IF length(after_def)-length(replace(after_def,$old$and i.input_sha256=v_in;$old$,''))<>2*length($old$and i.input_sha256=v_in;$old$) THEN RAISE EXCEPTION 'SUCCESSOR_RETRY_ANCHOR_DRIFT'; END IF;
 after_def:=replace(after_def,$old$and i.input_sha256=v_in;$old$,$new$and i.input_sha256=v_lookup_sha;$new$);
 IF length(after_def)-length(replace(after_def,$old$v_in,v_out,v_ev);
    RETURN jsonb_build_object('status','BLOCKED'$old$,''))<>1*length($old$v_in,v_out,v_ev);
    RETURN jsonb_build_object('status','BLOCKED'$old$) THEN RAISE EXCEPTION 'SUCCESSOR_RETRY_ANCHOR_DRIFT'; END IF;
 after_def:=replace(after_def,$old$v_in,v_out,v_ev);
    RETURN jsonb_build_object('status','BLOCKED'$old$,$new$v_attempt_sha,v_out,v_ev);
    RETURN jsonb_build_object('status','BLOCKED'$new$);
 IF length(after_def)-length(replace(after_def,$old$set status='BLOCKED', blocking_code=v_code, child_execution_id=null where skill_run_id=v_run;$old$,''))<>1*length($old$set status='BLOCKED', blocking_code=v_code, child_execution_id=null where skill_run_id=v_run;$old$) THEN RAISE EXCEPTION 'SUCCESSOR_RETRY_ANCHOR_DRIFT'; END IF;
 after_def:=replace(after_def,$old$set status='BLOCKED', blocking_code=v_code, child_execution_id=null where skill_run_id=v_run;$old$,$new$set status='BLOCKED', blocking_code=v_code, child_execution_id=null, input_sha256=v_attempt_sha where skill_run_id=v_run;$new$);
 IF length(after_def)-length(replace(after_def,$old$values(v_run,p_skill,p_execution_id,v_prof,v_status,v_code,v_in);$old$,''))<>1*length($old$values(v_run,p_skill,p_execution_id,v_prof,v_status,v_code,v_in);$old$) THEN RAISE EXCEPTION 'SUCCESSOR_RETRY_ANCHOR_DRIFT'; END IF;
 after_def:=replace(after_def,$old$values(v_run,p_skill,p_execution_id,v_prof,v_status,v_code,v_in);$old$,$new$values(v_run,p_skill,p_execution_id,v_prof,v_status,v_code,v_attempt_sha);$new$);
 IF length(after_def)-length(replace(after_def,$old$v_child := 'EXEC-SKILL-'||substr(v_run,5,16);$old$,''))<>length($old$v_child := 'EXEC-SKILL-'||substr(v_run,5,16);$old$) THEN RAISE EXCEPTION 'SUCCESSOR_PATCH_ANCHOR_DRIFT:lf_skill_invoke_v1'; END IF;
 after_def:=replace(after_def,$old$v_child := 'EXEC-SKILL-'||substr(v_run,5,16);$old$,$new$v_child := CASE WHEN p_skill='LF_SKILL_OPEN_SUCCESSOR_EXECUTION' THEN v_out->>'successor_execution_id' ELSE 'EXEC-SKILL-'||substr(v_run,5,16) END;$new$);
 EXECUTE after_def;
 IF pg_get_functiondef(fn) IS DISTINCT FROM after_def OR (SELECT proacl FROM pg_proc WHERE oid=fn) IS DISTINCT FROM before_acl THEN RAISE EXCEPTION 'SUCCESSOR_PATCH_READBACK:lf_skill_invoke_v1'; END IF;
END $patch$;

DO $patch$
DECLARE fn regprocedure:='public.lf_profile_continuity_qualification_read_v1(text,text)'::regprocedure; before_def text; after_def text; before_acl aclitem[];
BEGIN
 SELECT pg_get_functiondef(fn),proacl INTO STRICT before_def,before_acl FROM pg_proc WHERE oid=fn;
 IF md5(before_def) IS DISTINCT FROM '48af928d427248d0456a888191fa39c2' THEN RAISE EXCEPTION 'SUCCESSOR_PREIMAGE_DRIFT:lf_profile_continuity_qualification_read_v1'; END IF;
 after_def:=before_def;
 IF length(after_def)-length(replace(after_def,$old$ SELECT * INTO a FROM public.lf_operation_execution WHERE execution_id=b->>'bound_by_execution_id';$old$,''))<>length($old$ SELECT * INTO a FROM public.lf_operation_execution WHERE execution_id=b->>'bound_by_execution_id';$old$) THEN RAISE EXCEPTION 'SUCCESSOR_PATCH_ANCHOR_DRIFT:lf_profile_continuity_qualification_read_v1'; END IF;
 after_def:=replace(after_def,$old$ SELECT * INTO a FROM public.lf_operation_execution WHERE execution_id=b->>'bound_by_execution_id';$old$,$new$ IF b->>'source_kind'='GOVERNED_SUCCESSOR_SKILL' THEN
  RETURN public.lf_open_successor_binding_valid_v1(p_execution_id,p_revision_sha256)
   AND public.lf_creator_pinned_revision_read_v1(p_execution_id)=p_revision_sha256
   AND public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',p_revision_sha256) IS TRUE;
 END IF;
 SELECT * INTO a FROM public.lf_operation_execution WHERE execution_id=b->>'bound_by_execution_id';$new$);
 EXECUTE after_def;
 IF pg_get_functiondef(fn) IS DISTINCT FROM after_def OR (SELECT proacl FROM pg_proc WHERE oid=fn) IS DISTINCT FROM before_acl THEN RAISE EXCEPTION 'SUCCESSOR_PATCH_READBACK:lf_profile_continuity_qualification_read_v1'; END IF;
END $patch$;

DO $patch$
DECLARE fn regprocedure:='public.lf_skill_creation_integral_acceptance_v1(text)'::regprocedure; before_def text; after_def text; before_acl aclitem[];
BEGIN
 SELECT pg_get_functiondef(fn),proacl INTO STRICT before_def,before_acl FROM pg_proc WHERE oid=fn;
 IF md5(before_def) IS DISTINCT FROM '1019e70283ec1e6e5cc8165984d2d1ce' THEN RAISE EXCEPTION 'SUCCESSOR_PREIMAGE_DRIFT:lf_skill_creation_integral_acceptance_v1'; END IF;
 after_def:=before_def;
 IF length(after_def)-length(replace(after_def,$old$ consumer_train_effect boolean:=false;$old$,''))<>length($old$ consumer_train_effect boolean:=false;$old$) THEN RAISE EXCEPTION 'SUCCESSOR_PATCH_ANCHOR_DRIFT:lf_skill_creation_integral_acceptance_v1'; END IF;
 after_def:=replace(after_def,$old$ consumer_train_effect boolean:=false;$old$,$new$ consumer_train_effect boolean:=false;
 successor_effect boolean:=false;$new$);
 IF length(after_def)-length(replace(after_def,$old$   IF NOT consumer_train_effect AND (c.effect IS DISTINCT FROM 'WRITE_GOVERNED' OR c.required_operation IS DISTINCT FROM expected_effect->>'operation_code')$old$,''))<>length($old$   IF NOT consumer_train_effect AND (c.effect IS DISTINCT FROM 'WRITE_GOVERNED' OR c.required_operation IS DISTINCT FROM expected_effect->>'operation_code')$old$) THEN RAISE EXCEPTION 'SUCCESSOR_PATCH_ANCHOR_DRIFT:lf_skill_creation_integral_acceptance_v1'; END IF;
 after_def:=replace(after_def,$old$   IF NOT consumer_train_effect AND (c.effect IS DISTINCT FROM 'WRITE_GOVERNED' OR c.required_operation IS DISTINCT FROM expected_effect->>'operation_code')$old$,$new$   successor_effect:=coalesce(c.skill_code='LF_SKILL_OPEN_SUCCESSOR_EXECUTION' AND c.effect='WRITE_GOVERNED'
    AND c.required_operation='CREACION_PERFIL_LF' AND businesses='["LF"]'::jsonb
    AND expected_effect->>'operation_code'='CREACION_PERFIL_LF' AND expected_effect->>'target_type'='PERFIL'
    AND expected_effect->>'terminal_milestone'='SUCCESSOR_OPENED_REPLAY_VERIFIED'
    AND expected_effect->'last_required_replay_order'='170'::jsonb
    AND coalesce(expected_effect->>'predecessor_execution_id','')<>'',false);
   IF c.skill_code='LF_SKILL_OPEN_SUCCESSOR_EXECUTION' AND NOT successor_effect THEN
    RETURN jsonb_build_object('valid',false,'code','A08_SUCCESSOR_TERMINAL_MILESTONE_REQUIRED'); END IF;
   IF NOT consumer_train_effect AND (c.effect IS DISTINCT FROM 'WRITE_GOVERNED' OR c.required_operation IS DISTINCT FROM expected_effect->>'operation_code')$new$);
 IF length(after_def)-length(replace(after_def,$old$       OR (c.effect='WRITE_GOVERNED' AND EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a WHERE a.profile_code=i.profile_code AND a.operation_code=c.required_operation AND a.status='ACTIVE')$old$,''))<>length($old$       OR (c.effect='WRITE_GOVERNED' AND EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a WHERE a.profile_code=i.profile_code AND a.operation_code=c.required_operation AND a.status='ACTIVE')$old$) THEN RAISE EXCEPTION 'SUCCESSOR_PATCH_ANCHOR_DRIFT:lf_skill_creation_integral_acceptance_v1'; END IF;
 after_def:=replace(after_def,$old$       OR (c.effect='WRITE_GOVERNED' AND EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a WHERE a.profile_code=i.profile_code AND a.operation_code=c.required_operation AND a.status='ACTIVE')$old$,$new$       OR (successor_effect AND EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a WHERE a.profile_code=i.profile_code AND a.operation_code=c.required_operation AND a.status='ACTIVE')
         AND public.lf_open_successor_effect_readback_v1(i.child_execution_id,i.skill_run_id,i.parent_execution_id,expected_effect) IS TRUE)
       OR (NOT successor_effect AND c.effect='WRITE_GOVERNED' AND EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a WHERE a.profile_code=i.profile_code AND a.operation_code=c.required_operation AND a.status='ACTIVE')$new$);
 EXECUTE after_def;
 IF pg_get_functiondef(fn) IS DISTINCT FROM after_def OR (SELECT proacl FROM pg_proc WHERE oid=fn) IS DISTINCT FROM before_acl THEN RAISE EXCEPTION 'SUCCESSOR_PATCH_READBACK:lf_skill_creation_integral_acceptance_v1'; END IF;
END $patch$;

DO $register$
DECLARE
 skill constant text:='LF_SKILL_OPEN_SUCCESSOR_EXECUTION';
 repairer constant text:='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF';
 repo constant text:='cristhianlujan/claude-persona-lf-patch';
 op constant text:='CREACION_PERFIL_LF';
BEGIN
 IF EXISTS(SELECT 1 FROM public.lf_skill_catalog_v1 WHERE skill_code=skill)
 OR EXISTS(SELECT 1 FROM public.lf_skill_selection_registry_v1 WHERE skill_code=skill)
 OR EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 WHERE skill_code=skill)
 THEN RAISE EXCEPTION 'SUCCESSOR_REGISTRY_ALREADY_EXISTS'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 WHERE profile_code=repairer AND operation_code=op AND status='ACTIVE' AND self_update_allowed=false)
 THEN RAISE EXCEPTION 'SUCCESSOR_CONSUMER_AUTHORITY_REQUIRED'; END IF;
 INSERT INTO public.lf_skill_catalog_v1(skill_code,description,required_operation,handler_fn,effect,input_required,status,opener_fn,child_caller)
 VALUES(skill,'Generic governed prewrite profile successor; no promotion/runtime/production.',op,'lf_skill_h_open_successor_propose_v1','WRITE_GOVERNED',ARRAY['predecessor_execution_id','candidate','reason'],'READY','lf_skill_o_open_successor_v1',jsonb_build_object('method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1','repository',repo,'workflow_ref',repo||'/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main'));
 INSERT INTO public.lf_skill_selection_registry_v1(skill_code,descriptor,source_kind,source_ref,source_revision,descriptor_status,synced_at)
 VALUES(skill,jsonb_build_object('schema_version','LF_SKILL_SELECTION_DESCRIPTOR_V1','description','Open one qualified generic successor and verify replay through step 170.',
 'selection_evidence',jsonb_build_array(jsonb_build_object('kind','PURPOSE','value','Open generic successor without approval transfer','source_section','Purpose and activation'),jsonb_build_object('kind','ACTIVATION','value','Authorized LF Reparador, PROGRAMACION','source_section','Inputs and authority'),jsonb_build_object('kind','BOUNDARY','value','Prewrite evidence only; no profile publication/runtime/promotion','source_section','Procedure')),
 'handler_sha256',encode(extensions.digest(convert_to(pg_get_functiondef('public.lf_skill_h_open_successor_propose_v1(jsonb)'::regprocedure),'UTF8'),'sha256'),'hex'),
 'opener_sha256',encode(extensions.digest(convert_to(pg_get_functiondef('public.lf_skill_o_open_successor_v1(text,jsonb,text,text,text)'::regprocedure),'UTF8'),'sha256'),'hex')),
 'GITHUB_SKILL','github://'||repo||'/skills/lf_skill_open_successor_execution/SKILL.md','gitblob:123e8b20eceed95783a22e46348f706adf974905','CURRENT',clock_timestamp());
 INSERT INTO public.lf_skill_selector_policy_v1(profile_code,skill_code,channels,required_operation,allowed_effects,selection_mode,enabled,applicability_contract,policy_evidence_ref,owner_decision_required)
 VALUES(repairer,skill,ARRAY['PROGRAMACION'],op,ARRAY['WRITE_GOVERNED'],'SEMANTIC_OPTIONAL',true,'{"evaluation":"INPUT_REQUIRED_CONTRACT","only_if_applicable":false,"selection_business":"LF"}','https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5530',false);
END $register$;
COMMIT;
