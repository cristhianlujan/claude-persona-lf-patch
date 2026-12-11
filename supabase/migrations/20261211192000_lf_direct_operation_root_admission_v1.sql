-- H01: a private, fail-closed admission adapter; no service-role grant or direct effects.
-- The existing Train records the explicitly approved, exact admission-only scope.
BEGIN;
DO $guard$
DECLARE t text;
BEGIN
 SELECT e.execution_id INTO STRICT t FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_direct_operation_root_admission_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND public.lf_router_downstream_authority_validate_v1(e.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID';
END $guard$;
CREATE FUNCTION private.lf_operation_direct_root_admit_v1(p_scope_event_id bigint,p_caller jsonb,p_source jsonb)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO pg_catalog,public,private
AS $root$
DECLARE
 ev public.lf_eventos%ROWTYPE; authority public.lf_operation_execution%ROWTYPE;
 cfg public.lf_operation_contracts%ROWTYPE; st public.lf_operation_steps%ROWTYPE;
 b public.lf_operation_step_judge_bindings%ROWTYPE; j public.lf_operation_judges%ROWTYPE;
 sc jsonb; route jsonb; declaration jsonb; material jsonb; current_rev text; root_id text; request_sha text;
 step_hash text; producer_sha text; receipt jsonb; reservation jsonb; admission jsonb; plan jsonb; ep jsonb;
 e public.lf_operation_execution%ROWTYPE; own_root text; own_count int; root_count int; own_execution text;
 op text; target text; typ text; dest text; repo text; action_code0 text; mode0 text; root_path text;
 caller_method constant text:='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1';
 producer constant text:='private.lf_operation_direct_root_admit_v1(bigint,jsonb,jsonb)';
BEGIN
 IF p_scope_event_id IS NULL OR jsonb_typeof(p_caller) IS DISTINCT FROM 'object'
  OR jsonb_typeof(p_source) IS DISTINCT FROM 'object'
  OR p_caller->>'method' IS DISTINCT FROM caller_method
  OR coalesce(p_caller->>'run_id','') !~ '^[1-9][0-9]{4,19}$'
  OR coalesce(p_caller->>'workflow_sha','') !~ '^[0-9a-f]{40}$'
  OR octet_length(p_caller::text)>4096 OR octet_length(p_source::text)>4096
 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','DIRECT_ADMISSION_INPUT_INVALID','effect_authority',false); END IF;
 SELECT * INTO ev FROM public.lf_eventos WHERE id=p_scope_event_id AND evento_tipo='PLAN_SNAPSHOT_DETALLADO'
   AND entidad_tipo='OPERATION_DIRECT_ADMISSION';
 IF NOT FOUND OR ev.payload->>'schema_version' IS DISTINCT FROM 'LF_DIRECT_ADMISSION_SCOPE_V1'
   OR ev.payload->>'owner_confirmation' IS DISTINCT FROM 'OWNER_CONFIRMED'
   OR ev.payload->>'identity_mode' IS DISTINCT FROM 'OWNER_CHAT_CONFIRMATION_RECORDED_BY_TRAIN'
   OR ev.payload->'identity_verified' IS DISTINCT FROM 'false'::jsonb
   OR ev.payload->'effect_authority' IS DISTINCT FROM 'false'::jsonb
 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','DIRECT_ADMISSION_SCOPE_UNATTESTED','effect_authority',false); END IF;
 SELECT * INTO authority FROM public.lf_operation_execution WHERE execution_id=ev.created_by_execution_id
  AND operation_code='ACTUALIZACION_DB_LF' AND target_type='MIGRATION' AND status='COMPLETED'
  AND target_path='supabase/migrations/'||target_code||'.sql'
  AND manifest->>'producer'='lf-migration-merge-train'
  AND execution_id=concat('EXEC-DB-TRAIN-PR',manifest->>'pr','-',left(target_code,14),'-R',manifest->>'train_run_id')
  AND coalesce(manifest->>'head_sha','') ~ '^[0-9a-f]{40}$';
 sc:=ev.payload->'scope';
 IF NOT FOUND OR jsonb_typeof(sc) IS DISTINCT FROM 'object'
  OR private.lf_sha256_jsonb_v1(sc) IS DISTINCT FROM ev.payload->>'scope_sha256'
  OR sc->'effect_authority' IS DISTINCT FROM 'false'::jsonb
  OR sc->'production_authorized' IS DISTINCT FROM 'false'::jsonb
  OR sc->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
  OR sc->>'execution_ceiling' IS DISTINCT FROM 'ADMISSION_AND_READ_ONLY_PREWRITE'
  OR sc->>'repository' IS DISTINCT FROM authority.target_repo
  OR p_caller->>'repository' IS DISTINCT FROM sc->>'repository'
 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','DIRECT_ADMISSION_TRAIN_SCOPE_INVALID','effect_authority',false); END IF;
 op:=sc->>'operation_code'; target:=sc->>'target_code'; typ:=sc->>'target_type'; dest:=sc->>'target_path';
 repo:=sc->>'repository'; action_code0:=sc->>'action_code'; mode0:=sc->>'executor_mode'; root_path:=sc#>>'{source,root_path}';
 IF ev.entidad_codigo IS DISTINCT FROM target OR mode0 IS NULL OR mode0 NOT IN ('GPT_NATIVE','CLAUDE_NATIVE')
  -- Unrelated main movement is compatible only when all scoped source material is unchanged.
  -- The trusted server must re-read current main and verify the exact target and README blobs.
  OR (p_source-'main_sha') IS DISTINCT FROM ((sc->'source')-'main_sha')
  OR p_source->>'kind' IS DISTINCT FROM 'EXACT_GIT_EXISTING_SKILL_OWNER'
  OR typ IS DISTINCT FROM 'SKILL'
  OR coalesce(root_path,'') !~ '^skills/[a-z0-9_-]+$'
  OR dest IS NULL OR NOT starts_with(dest,root_path||'/') OR position('..' in dest)>0 OR position('//' in dest)>0
  OR coalesce(p_source->>'main_sha','') !~ '^[0-9a-f]{40}$'
  OR coalesce(p_source->>'target_blob_sha','') !~ '^[0-9a-f]{40}$'
  OR coalesce(p_source->>'readme_blob_sha','') !~ '^[0-9a-f]{40}$'
 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','DIRECT_ADMISSION_SOURCE_OR_TARGET_MISMATCH','effect_authority',false); END IF;
 -- OIDC is identity, not authorization. ACT-0001 re-derives the exact registered route.
 route:=public.lf_router_governed_caller_route_v1(p_caller,target,dest);
 IF route->>'status' IS DISTINCT FROM 'ROUTER_REDERIVED'
  OR route#>>'{router_result,status}' IS DISTINCT FROM 'READY_TO_EXECUTE'
  OR route#>>'{router_result,operation_code}' IS DISTINCT FROM op
  OR route#>>'{router_result,action_code}' IS DISTINCT FROM action_code0
  OR route->'downstream_execution_allowed' IS DISTINCT FROM 'false'::jsonb
  OR coalesce(route->>'semantic_receipt_sha256','') !~ '^[0-9a-f]{64}$'
  OR NOT EXISTS(SELECT FROM public.lf_router_action_registry a WHERE a.operation_code=op AND a.asset_type=typ
    AND a.action_code=action_code0 AND a.status='ACTIVE' AND a.requires_existing_target AND a.write_allowed)
  OR NOT EXISTS(SELECT FROM public.lf_activos a WHERE a.codigo_activo=target AND a.tipo_activo=typ AND a.archived_at IS NULL)
 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','DIRECT_ADMISSION_ROUTER_UNATTESTED','effect_authority',false); END IF;
 -- This adapter is not a generic bypass: an exact live operation contract must opt in.
 SELECT * INTO cfg FROM public.lf_operation_contracts c WHERE c.operation_code=op AND c.status='ACTIVE_ENFORCEMENT'
  AND c.allowed ? 'direct_admission' AND c.allowed ? 'lifecycle';
 IF NOT FOUND OR (SELECT count(*) FROM public.lf_operation_contracts c WHERE c.operation_code=op AND c.status='ACTIVE_ENFORCEMENT' AND c.allowed ? 'direct_admission')<>1
  OR cfg.allowed#>>'{direct_admission,scope_kind}' IS DISTINCT FROM 'TRAIN_APPROVED_OPERATION_ADMISSION'
  OR cfg.allowed#>>'{direct_admission,source_kind}' IS DISTINCT FROM p_source->>'kind'
  OR cfg.allowed#>>'{direct_admission,execution_ceiling}' IS DISTINCT FROM sc->>'execution_ceiling'
  OR cfg.allowed#>'{direct_admission,effect_authority}' IS DISTINCT FROM 'false'::jsonb
 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','DIRECT_ADMISSION_CONTRACT_UNDECLARED','effect_authority',false); END IF;
 current_rev:=public.lf_operation_revision_sha256_v1(op);
 IF coalesce(current_rev,'') !~ '^[0-9a-f]{64}$' OR public.lf_qualification_current_v1('OPERATION',op,current_rev) IS NOT TRUE
 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','DIRECT_ADMISSION_OPERATION_UNQUALIFIED','effect_authority',false); END IF;
 step_hash:=private.lf_step_contract_set_v1(op)->>'init_execution';
 producer_sha:=encode(extensions.digest(convert_to(pg_get_functiondef(producer::regprocedure),'UTF8'),'sha256'),'hex');
 SELECT item INTO declaration FROM jsonb_array_elements(CASE WHEN jsonb_typeof(cfg.allowed#>'{lifecycle,events}')='array'
   THEN cfg.allowed#>'{lifecycle,events}' ELSE '[]'::jsonb END) item
 WHERE item->>'step_id'='init_execution' AND item->>'harness_action'='ADMIT' AND item->>'producer_ref'=producer;
 IF NOT FOUND OR declaration->>'producer_definition_sha256' IS DISTINCT FROM producer_sha
  OR declaration->>'step_contract_sha256' IS DISTINCT FROM step_hash
  OR declaration->>'event_code' IS DISTINCT FROM 'EXECUTION_REGISTERED'
  OR private.lf_step_stage_v1(op,'init_execution') IS DISTINCT FROM 'E1'
  OR NOT EXISTS(SELECT FROM private.lf_event_type_contracts_v2 v WHERE v.event_type='EXECUTION_REGISTERED' AND v.active
     AND v.contract_sha256=declaration->>'event_contract_sha256')
 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','DIRECT_ADMISSION_PRODUCER_UNBOUND','effect_authority',false); END IF;
 -- Preserve the existing ownership boundary. Completed skill executions prove
 -- canonical root only, not continuity, quality transfer or effect authority.
 WITH verified AS (
  SELECT x.execution_id,s.evidence_payload->>'repo_path' AS root
  FROM public.lf_operation_execution x JOIN public.lf_operation_execution_steps s USING(execution_id)
  WHERE x.operation_code=op AND x.target_type=typ AND x.target_code=target AND x.target_repo=repo
  AND x.status='COMPLETED' AND s.step_id='skill_resolve' AND s.evidence_payload->>'codigo_activo'=target
  AND s.evidence_payload->>'exact_skill_resolved'='true'
  AND private.lf_step_is_clean_v1(op,s.step_id,s.status) IS TRUE
  AND (x.target_path=s.evidence_payload->>'repo_path' OR starts_with(x.target_path,(s.evidence_payload->>'repo_path')||'/'))
  AND NOT EXISTS(SELECT FROM public.lf_operation_steps q WHERE q.operation_code=op AND q.active AND q.required
   AND NOT EXISTS(SELECT FROM public.lf_operation_execution_steps z WHERE z.execution_id=x.execution_id AND z.step_id=q.step_id
    AND private.lf_step_is_clean_v1(op,z.step_id,z.status) IS TRUE))
 )
 SELECT count(*),count(DISTINCT root),min(root),min(execution_id) INTO own_count,root_count,own_root,own_execution FROM verified;
 IF own_count<1 OR root_count<>1 OR own_root IS DISTINCT FROM root_path
 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','DIRECT_ADMISSION_OWNER_UNATTESTED','effect_authority',false); END IF;
 SELECT * INTO STRICT st FROM public.lf_operation_steps q WHERE q.operation_code=op AND q.step_id='init_execution' AND q.active AND q.required;
 SELECT * INTO STRICT b FROM public.lf_operation_step_judge_bindings q WHERE q.operation_code=op AND q.step_id=st.step_id
 AND q.step_order=st.step_order AND q.status='ACTIVE_ENFORCEMENT';
 SELECT * INTO STRICT j FROM public.lf_operation_judges q WHERE q.operation_code=op AND q.judge_code=b.judge_code AND q.status='ACTIVE_ENFORCEMENT';
 IF b.clean_result_value IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE' OR j.pass_if IS DISTINCT FROM '[]'::jsonb OR j.fail_if IS DISTINCT FROM '[]'::jsonb
 OR NOT EXISTS(SELECT FROM public.lf_operation_step_contracts c WHERE c.operation_code=op AND c.step_id=st.step_id
  AND c.step_order=st.step_order AND c.status='ACTIVE_ENFORCEMENT'
  AND c.required_evidence_keys @> '["execution_id_created","target_code","target_path"]'::jsonb
  AND c.required_evidence_keys <@ '["execution_id_created","target_code","target_path"]'::jsonb)
 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','DIRECT_ADMISSION_INIT_CONTRACT_UNSUPPORTED','effect_authority',false); END IF;
 material:=jsonb_build_object('scope_event_id',ev.id,'scope_sha256',ev.payload->>'scope_sha256','scope',sc);
 request_sha:=private.lf_sha256_jsonb_v1(material);
 root_id:='EXEC-DIRECT-'||upper(left(request_sha,32));
 reservation:=public.fn_lf_operation_reserve_execution_v1(root_id,op,typ,target,
  'direct-root-v1:'||request_sha,request_sha,authority.execution_id,repo,dest,
  jsonb_build_object('direct_admission_scope_event_id',ev.id,'direct_admission_scope_sha256',ev.payload->>'scope_sha256',
   'direct_admission_authority_execution_id',authority.execution_id,'router','ACT-0001',
   'router_semantic_receipt_sha256',route->>'semantic_receipt_sha256','router_governed_caller_code',route->>'caller_code',
   'governed_caller_method',p_caller->>'method','caller_repository',repo,'caller_workflow_ref',p_caller->>'workflow_ref',
   'caller_run_id',p_caller->>'run_id','caller_workflow_sha',p_caller->>'workflow_sha','executor_mode',mode0,
   'contract_code',cfg.contract_code,'contract_sha',cfg.contract_sha,
   'authorized_source_anchor',sc#>>'{source,main_sha}',
   'initial_main_revision',p_source->>'main_sha','initial_target_blob_sha',p_source->>'target_blob_sha',
   'owner_provenance',jsonb_build_object('canonical_execution_id',own_execution,'canonical_root_path',root_path,
    'readme_blob_sha',p_source->>'readme_blob_sha'),'read_only',true,'no_write',true,'promotion_allowed',false,
   'production_authorized',false,'runtime_enabled',false,'effect_authority',false));
 SELECT * INTO STRICT e FROM public.lf_operation_execution WHERE execution_id=root_id FOR UPDATE;
 IF reservation->>'execution_id' IS DISTINCT FROM root_id OR e.request_sha256 IS DISTINCT FROM request_sha
 OR e.manifest->>'direct_admission_scope_sha256' IS DISTINCT FROM ev.payload->>'scope_sha256'
 OR e.manifest->'no_write' IS DISTINCT FROM 'true'::jsonb
 THEN RAISE EXCEPTION 'DIRECT_ADMISSION_RESERVATION_DRIFT'; END IF;
 IF reservation->>'result'='RESERVED_NEW_EXECUTION' THEN
  ep:=jsonb_build_object('execution_id_created',root_id,'execution_row_created',true,'target_code',target,'target_path',dest,
   'operation_code',op,'target_type',typ,'source_revision',p_source->>'main_sha','asset_owner_binding',target,
   'verified_owner_execution_id',own_execution,'owner_readme_blob_sha',p_source->>'readme_blob_sha',
   'router_semantic_receipt_sha256',route->>'semantic_receipt_sha256','scope_event_id',ev.id,
   'assertions_checked',jsonb_build_array('execution_row_created','asset_current_owner_verified','router_rederived','direct_admission_scope_verified'),
   'blocking_codes','[]'::jsonb,'step_result',b.clean_result_value,'mini_judge_code',b.judge_code,
   'mini_judge_result',b.clean_result_value,'recorded_by_rpc',producer);
  INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
  VALUES(root_id,st.step_order,st.step_id,b.clean_result_value,'supabase://public/lf_operation_execution/'||root_id,
   ep,'Direct root initialization, no candidate or product write',authority.execution_id);
  receipt:=public.lf_execution_transition_decide_v1(root_id,'init_execution','ADMIT',
   jsonb_build_object('authority_receipt_ref','github-oidc://'||repo||'/actions/runs/'||(p_caller->>'run_id'),'request_sha256',request_sha),'{}','{}');
  IF receipt->>'decision' IS NULL OR receipt->>'decision'='BLOCK' OR receipt->'effect_authority' IS DISTINCT FROM 'false'::jsonb
   OR receipt#>>'{occurrence_binding,phase}' IS DISTINCT FROM 'PREPARED'
   OR receipt#>>'{stage_context,harness,lifecycle_contract_state}' IS DISTINCT FROM 'DECLARED'
  THEN RAISE EXCEPTION 'DIRECT_ADMISSION_HARNESS_TRANSITION_BLOCKED:%',receipt->'codes'; END IF;
  admission:=public.lf_execution_admit_v1(root_id,'{}');
  IF admission->>'outcome' IS DISTINCT FROM 'ADMITTED' OR admission->'adopted' IS DISTINCT FROM 'false'::jsonb
   OR jsonb_array_length(coalesce(admission->'pins','[]'::jsonb))<>4
  THEN RAISE EXCEPTION 'DIRECT_ADMISSION_PINNING_FAILED'; END IF;
 ELSIF reservation->>'result' IS DISTINCT FROM 'REPLAY_EXISTING_EXECUTION'
  OR NOT EXISTS(SELECT FROM public.lf_operation_execution_steps x WHERE x.execution_id=root_id AND x.step_id='init_execution'
   AND x.status=b.clean_result_value AND x.evidence_payload->>'recorded_by_rpc'=producer)
 THEN RAISE EXCEPTION 'DIRECT_ADMISSION_REPLAY_UNBOUND'; END IF;
 plan:=public.lf_harness_recovery_plan_v1(root_id);
 IF plan->>'status' IS DISTINCT FROM 'PLANNED' OR plan->>'recovery_action' IS DISTINCT FROM 'CONTINUE_SAME_EXECUTION'
 OR nullif(plan->>'cursor','') IS NULL OR plan->'effect_authority' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'DIRECT_ADMISSION_RECOVERY_UNVERIFIED'; END IF;
 RETURN jsonb_build_object('outcome','ADMITTED','execution_id',root_id,'replay',reservation->>'result'='REPLAY_EXISTING_EXECUTION',
  'scope_event_id',ev.id,'transition_receipt_sha256',receipt->>'receipt_sha256',
  'normative_status',receipt#>>'{normative_direct,status}','recovery_plan',plan,'effect_authority',false,'no_write',true);
END $root$;
REVOKE ALL ON FUNCTION private.lf_operation_direct_root_admit_v1(bigint,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role,supabase_read_only_user;
-- Existing operational event ledger, not a new authority registry. Admission only;
-- this scope is not an identity proof, operation qualification, or permission to write.
DO $scope$
DECLARE t text; sc constant jsonb:=$scope_json${"operation_code":"ACTUALIZACION_SKILL_LF","action_code":"SKILL_UPDATE","target_type":"SKILL","target_code":"ACT-0045","repository":"cristhianlujan/claude-persona-lf-patch","target_path":"skills/profile_creator/SKILL.md","executor_mode":"GPT_NATIVE","source":{"kind":"EXACT_GIT_EXISTING_SKILL_OWNER","main_sha":"94eec8e35e4506cdc004afb399bfa87cb3367e2b","root_path":"skills/profile_creator","target_blob_sha":"d4a34077151cbf74965bd5503f362bb683620cc7","readme_blob_sha":"35b04b98f7f44dff77bc31f90efbde3ebc871e57"},"execution_ceiling":"ADMISSION_AND_READ_ONLY_PREWRITE","effect_authority":false,"production_authorized":false,"promotion_authorized":false}$scope_json$::jsonb; n bigint; envelope jsonb;
 description0 constant text:='Owner-confirmed H01–H05 direct admission test scope, no candidate write or production effect';
BEGIN
 SELECT e.execution_id INTO STRICT t FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_direct_operation_root_admission_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND public.lf_router_downstream_authority_validate_v1(e.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID';
 IF EXISTS(SELECT FROM public.lf_eventos WHERE evento_tipo='PLAN_SNAPSHOT_DETALLADO' AND entidad_tipo='OPERATION_DIRECT_ADMISSION'
  AND payload->>'decision_record_key'='LF-5687-H01-CREATOR-ADMISSION-20261211')
 THEN RAISE EXCEPTION 'DIRECT_ADMISSION_SCOPE_ALREADY_RECORDED'; END IF;
 envelope:=jsonb_build_object('evidence_schema_version','operational-event/v2','schema_version','LF_DIRECT_ADMISSION_SCOPE_V1',
   'decision_record_key','LF-5687-H01-CREATOR-ADMISSION-20261211','mandate_ref','github://cristhianlujan/claude-persona-lf-patch/issues/5687',
   'owner_confirmation','OWNER_CONFIRMED','identity_mode','OWNER_CHAT_CONFIRMATION_RECORDED_BY_TRAIN','identity_verified',false,
   'scope',sc,'scope_sha256',private.lf_sha256_jsonb_v1(sc),'effect_authority',false,
   'execution_id',t,'producer','lf-migration-merge-train',
   'purpose','Record bounded owner-confirmed admission test scope; no execution qualification or effect permission',
   'acceptance_declared',false,'occurred_at',clock_timestamp());
 IF private.fn_lf_event_contract_assessment_v3('PLAN_SNAPSHOT_DETALLADO','OPERATION_DIRECT_ADMISSION',
   sc->>'target_code',description0,envelope,t) IS DISTINCT FROM 'CONFORMING'
 THEN RAISE EXCEPTION 'DIRECT_ADMISSION_OPERATIONAL_ENVELOPE_INVALID'; END IF;
 INSERT INTO public.lf_eventos(evento_tipo,entidad_tipo,entidad_codigo,descripcion,severidad,payload,origen,created_by_execution_id)
 VALUES('PLAN_SNAPSHOT_DETALLADO','OPERATION_DIRECT_ADMISSION',sc->>'target_code',description0,'INFO',
  envelope,'DERIVE_FROM_EXECUTION_ID',t) RETURNING id INTO n;
 IF n IS NULL OR has_function_privilege('service_role','private.lf_operation_direct_root_admit_v1(bigint,jsonb,jsonb)','EXECUTE')
 OR has_function_privilege('anon','private.lf_operation_direct_root_admit_v1(bigint,jsonb,jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'DIRECT_ADMISSION_SCOPE_READBACK_FAILED'; END IF;
 RAISE NOTICE 'DIRECT_ADMISSION_SCOPE_REGISTERED event=% effect_authority=false runtime_callable=false',n;
END $scope$;
COMMIT;
