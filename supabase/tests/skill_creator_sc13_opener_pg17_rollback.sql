\set ON_ERROR_STOP on
-- Included in the pinned SC10-B PG17 rollback harness, before provenance
-- trigger installation for baseline rows and after its full regression.
\if :sc13_preimage
INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_type,target_code,target_repo,target_path,manifest)
SELECT e,'ACTUALIZACION_DB_LF','IN_PROGRESS','MIGRATION',c,'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||c||'.sql',
jsonb_build_object('producer','lf-migration-merge-train','pr',0,'train_run_id','13','router_authority_receipt',jsonb_build_object('schema_version','LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1','producer_ref','public.lf_router_operation_catalog_match_v1','router','ACT-0001','operation_code','ACTUALIZACION_DB_LF','action_code','UPDATE','execution_id',e,'target_repo','cristhianlujan/claude-persona-lf-patch','target_code',c,'target_type','MIGRATION','target_path','supabase/migrations/'||c||'.sql','route_eligibility_only',true,'fingerprint_sha256',repeat('a',64)))
FROM (SELECT :'sc13_migration_code' c,concat('EXEC-DB-TRAIN-PR0-',left(:'sc13_migration_code',14),'-R13') e) f;
INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_id,step_order,judge_code,status,required_evidence_keys,clean_result_value,blocked_result_value,return_result_value,created_by_execution_id,updated_by_execution_id)
VALUES ('EJECUCION_PERFIL_LF','init_execution',0,'JUDGE-EJECUCION-PERFIL-LF-v0.1','ACTIVE_ENFORCEMENT','["execution_id_created"]','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER','USER_AUTH_PROFILE_ROUTING_20260827','USER_AUTH_PROFILE_ROUTING_20260827');
\else
-- Upstream Gate2 validation, native admission and router-step recording are explicit
-- test boundaries. No claim of live Gate2 admission. The actual pinned BEGIN
-- functions, canonical reserve, invoker, Router create lane and opener are executed.
INSERT INTO public.lf_activos(codigo_activo,tipo_activo,metadata,estado_operativo,estado_documental,runtime_estado)
SELECT 'PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','PERFIL','{"research_baseline_mode":"NOT_REQUIRED"}','READ_ONLY','CANDIDATO','CANDIDATE_READ_ONLY'
WHERE NOT EXISTS(SELECT 1 FROM public.lf_activos WHERE codigo_activo='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF');
CREATE FUNCTION public.lf_router_profile_execution_handoff_validate_v1(p_handoff jsonb,p_literal_request text,p_profile_code text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('valid',true,'governed_repair_write_allowed',false,'promotion_allowed',false)
 WHERE p_profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND p_handoff->>'channel'='PROGRAMACION'
 AND p_handoff->>'business' IN ('LF','SALY') AND p_handoff#>>'{router_authorization_receipt,profile_execution_allowed}'='true'
 AND p_handoff#>>'{router_authorization_receipt,effect_authority}'='false'
$$;
CREATE FUNCTION public.lf_profile_execution_executor_admission_v1(p_profile_code text,p_executor_mode text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('admitted',true,'executor_mode',p_executor_mode) WHERE p_profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND p_executor_mode='GPT_NATIVE'
$$;
CREATE FUNCTION public.lf_record_profile_execution_step_v1(p_execution_id text,p_step_id text,p_evidence_ref text,p_evidence_payload jsonb,p_actor_execution_id text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status','STEP_PASS_WITH_EVIDENCE','fixture_boundary','ROUTER_STEP_RECORDER')
$$;
CREATE OR REPLACE FUNCTION public.lf_profile_execution_begin_v1(p_execution_id text, p_idempotency_key text, p_request_sha256 text, p_actor_execution_id text, p_profile_code text, p_target_repo text, p_target_path text, p_manifest jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  r jsonb;
  b public.lf_operation_step_judge_bindings%rowtype;
  v_baseline_mode text;
  v_baseline_contract jsonb;
  v_executor_mode text;
  v_executor_admission jsonb;
begin
  if nullif(btrim(coalesce(p_profile_code,'')),'') is null
     or nullif(btrim(coalesce(p_target_repo,'')),'') is null
     or nullif(btrim(coalesce(p_target_path,'')),'') is null then
    raise exception 'PROFILE_EXECUTION_BEGIN_TARGET_REQUIRED';
  end if;

  v_executor_mode:=upper(nullif(btrim(coalesce(p_manifest->>'executor_mode','')),''));
  IF v_executor_mode IS NULL AND nullif(btrim(coalesce(p_manifest->>'queue_request_id','')) ,'') IS NOT NULL THEN
    v_executor_mode:='REMOTE_API';
  END IF;
  v_executor_admission:=public.lf_profile_execution_executor_admission_v1(
    p_profile_code,v_executor_mode
  );
  IF coalesce((v_executor_admission->>'admitted')::boolean,false) IS NOT TRUE THEN
    raise exception 'PROFILE_EXECUTION_EXECUTOR_ADMISSION_BLOCKED:%',v_executor_admission::text;
  END IF;

  select coalesce(nullif(metadata->>'research_baseline_mode',''),'NOT_REQUIRED'),
         metadata->'research_baseline_contract'
    into v_baseline_mode,v_baseline_contract
  from public.lf_activos
  where codigo_activo=p_profile_code
    and tipo_activo='PERFIL'
    and archived_at is null;

  if v_baseline_mode is null then
    raise exception 'PROFILE_EXECUTION_BEGIN_PROFILE_ASSET_NOT_FOUND:%',p_profile_code;
  end if;
  if v_baseline_mode not in ('NOT_REQUIRED','PRE_RESEARCH_ALWAYS') then
    raise exception 'PROFILE_RESEARCH_BASELINE_MODE_INVALID:%',v_baseline_mode;
  end if;
  if v_baseline_mode='PRE_RESEARCH_ALWAYS' then
    if jsonb_typeof(v_baseline_contract)<>'object'
       or v_baseline_contract->>'contract_version'<>'PROFILE_RESEARCH_BASELINE_BINDING_V1'
       or nullif(btrim(coalesce(v_baseline_contract->>'capture_stage','')),'') is null
       or v_baseline_contract->>'profile_validator_binding'<>'PROFILE_OUTPUT_VALIDATOR_BOUND_V1'
       or jsonb_typeof(v_baseline_contract->'snapshot_schema')<>'object'
       or octet_length((v_baseline_contract->'snapshot_schema')::text)>12000
       or jsonb_typeof(v_baseline_contract->'snapshot_binding_paths')<>'object'
       or exists( select 1 from jsonb_each(v_baseline_contract->'snapshot_binding_paths') b(source,path) where source not in ('input_digest','profile_source_digest','evidence_refs','capture_stage') or jsonb_typeof(path)<>'array' or jsonb_array_length(path)=0 or jsonb_array_length(path)>12 or exists(select 1 from jsonb_array_elements(path) p(value) where jsonb_typeof(value)<>'string' or nullif(btrim(value#>>'{}'),'') is null) )
       or (select count(*) from (select path::text from jsonb_each(v_baseline_contract->'snapshot_binding_paths') b(source,path) group by path::text having count(*)>1) d)>0
       or jsonb_typeof(v_baseline_contract->'output_snapshot_path')<>'array'
       or jsonb_array_length(v_baseline_contract->'output_snapshot_path')=0
       or jsonb_typeof(v_baseline_contract->'output_digest_path')<>'array'
       or jsonb_array_length(v_baseline_contract->'output_digest_path')=0
       or exists(select 1 from jsonb_array_elements(v_baseline_contract->'output_snapshot_path') x(value) where jsonb_typeof(value)<>'string' or nullif(btrim(value#>>'{}'),'') is null)
       or exists(select 1 from jsonb_array_elements(v_baseline_contract->'output_digest_path') x(value) where jsonb_typeof(value)<>'string' or nullif(btrim(value#>>'{}'),'') is null)
    then
      raise exception 'PROFILE_RESEARCH_BASELINE_CONTRACT_INVALID';
    end if;
  else
    v_baseline_contract:=null;
  end if;

  r:=public.fn_lf_operation_reserve_execution_v1(
    p_execution_id,'EJECUCION_PERFIL_LF',
    'PERFIL',p_profile_code,
    p_idempotency_key,p_request_sha256,p_actor_execution_id,
    p_target_repo,p_target_path,
    coalesce(p_manifest,'{}'::jsonb)||jsonb_build_object(
      'profile_execution_governed',true,
      'context_admission_required',true,
      'context_delivery','COMPACT_JIT_ONLY',
      'profile_source_mode','JIT_BY_REF',
      'research_baseline_mode',v_baseline_mode,
      'research_baseline_contract',v_baseline_contract,
      'automatic_impact',false,
      'executor_mode',v_executor_mode,
      'executor_admission_receipt',v_executor_admission
    )
  );

  select * into b
  from public.lf_operation_step_judge_bindings
  where operation_code='EJECUCION_PERFIL_LF'
    and step_id='init_execution'
    and status='ACTIVE_ENFORCEMENT';

  if r->>'result'='RESERVED_NEW_EXECUTION' then
    insert into public.lf_operation_execution_steps(
      execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id
    ) values(
      r->>'execution_id',0,'init_execution',b.clean_result_value,
      'supabase://public.lf_operation_execution/'||(r->>'execution_id'),
      jsonb_build_object(
        'execution_id_created',true,
        'profile_code',p_profile_code,
        'context_admission_required',true,
        'research_baseline_mode',v_baseline_mode,
        'research_baseline_contract',v_baseline_contract,
        'step_result',b.clean_result_value,
        'blocking_codes','[]'::jsonb,
        'mini_judge_code',b.judge_code,
        'mini_judge_result',b.clean_result_value,
        'recorded_by_rpc','lf_profile_execution_begin_v1'
      ),
      'Profile execution init materialized after canonical reserve.',
      p_actor_execution_id
    );
  end if;

  return r||jsonb_build_object(
    'init_materialized',true,
    'context_admission_required',true,
    'research_baseline_mode',v_baseline_mode,
    'research_baseline_contract',v_baseline_contract
  );
end
$function$
;
CREATE OR REPLACE FUNCTION public.lf_profile_execution_begin_from_handoff_v1(p_handoff jsonb, p_executor_mode text, p_execution_id text, p_idempotency_key text, p_actor_execution_id text, p_target_repo text, p_target_path text, p_manifest jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_valid jsonb;
  v_admission jsonb;
  v_begin jsonb;
  v_step jsonb;
  v_profile text:=p_handoff->>'profile_code';
  v_literal text:=p_handoff->>'literal_request';
  v_mode text:=upper(nullif(btrim(coalesce(p_executor_mode,'')),'')); 
  v_provider text;
  v_existing text;
  v_repair_write boolean:=false;
  v_prev jsonb;
  v_src text:=nullif(p_handoff#>>'{scope,source_execution_id}','');
BEGIN
  v_valid:=public.lf_router_profile_execution_handoff_validate_v1(
    p_handoff,v_literal,v_profile
  );

  IF coalesce((v_valid->>'valid')::boolean,false) IS NOT TRUE THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_EXECUTION_HANDOFF_INVALID',
      'handoff_validation',v_valid
    );
  END IF;

  v_admission:=public.lf_profile_execution_executor_admission_v1(
    v_profile,v_mode
  );

  IF coalesce((v_admission->>'admitted')::boolean,false) IS NOT TRUE THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_EXECUTOR_NOT_ADMITTED',
      'executor_admission',v_admission
    );
  END IF;

  v_repair_write:=coalesce(
    (v_valid->>'governed_repair_write_allowed')::boolean,
    false
  );

  v_provider:=case v_mode
    when 'GPT_NATIVE' then 'OPENAI_CHATGPT_NATIVE'
    when 'CLAUDE_NATIVE' then 'ANTHROPIC_CLAUDE_NATIVE'
    else null
  end;

  IF v_src IS NOT NULL THEN SELECT jsonb_build_array(jsonb_build_object('execution_id',v_src,'output_ref',s.evidence_ref,'deliverable_sha256',s.evidence_payload->>'raw_output_sha256','summary',left(coalesce(s.evidence_payload#>>'{profile_output,summary}',s.evidence_payload->>'step_result',''),500))) INTO v_prev FROM public.lf_operation_execution_steps s WHERE s.execution_id=v_src AND s.step_id='execute_profile' AND s.status='STEP_PASS_WITH_EVIDENCE' AND s.evidence_ref IS NOT NULL ORDER BY s.observed_at DESC LIMIT 1; IF v_prev IS NULL THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PREVIOUS_OUTPUTS_MISSING','source_execution_id',v_src); END IF; END IF; v_begin:=public.lf_profile_execution_begin_v1(
    p_execution_id,
    p_idempotency_key,
    p_handoff->>'request_sha256',
    p_actor_execution_id,
    v_profile,
    p_target_repo,
    p_target_path,
    coalesce(p_manifest,'{}'::jsonb)
      ||jsonb_build_object(
        'executor_mode',v_mode,
        'executor_provider',v_provider,
        'router_profile_handoff',p_handoff,
        'router_authority_receipt',
          p_handoff->'router_authorization_receipt',
        'repair_execution_authority',
          p_handoff->'repair_execution_authority',
        'input_sha256','sha256:'||(p_handoff->>'request_sha256'),
        'read_only',not v_repair_write,
        'no_write',not v_repair_write,
        'governed_repair_write',v_repair_write,
        'readback_required',v_repair_write,
        'rollback_required',v_repair_write,
        'previous_outputs',coalesce(v_prev,'[]'::jsonb),'no_promotion',false,
        'promotion_allowed',coalesce((v_valid->>'promotion_allowed')::boolean,false),
        'automatic_impact',false
      )
  );

  SELECT status INTO v_existing
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='router';

  IF v_existing IS NULL THEN
    v_step:=public.lf_record_profile_execution_step_v1(
      p_execution_id,
      'router',
      'router-authorization://'
        ||(p_handoff#>>'{router_authorization_receipt,fingerprint_sha256}'),
      jsonb_build_object(
        'router_read','AUTHORIZED_HANDOFF_RECEIPT_VALIDATED',
        'action','PROFILE_EXECUTION',
        'router_authorization_receipt',
          p_handoff->'router_authorization_receipt',
        'repair_execution_authority',
          p_handoff->'repair_execution_authority',
        'governed_repair_write',v_repair_write,
        'semantic_request',p_handoff->'semantic_request',
        'semantic_result',p_handoff->'semantic_result',
        'handoff_fingerprint_sha256',
          p_handoff->>'fingerprint_sha256',
        'channel',p_handoff->>'channel',
        'business',p_handoff->>'business',
        'reentered_router',false
      ),
      p_actor_execution_id
    );
  ELSE
    v_step:=jsonb_build_object(
      'outcome','STEP_ALREADY_PRESENT',
      'status',v_existing
    );
  END IF;

  RETURN v_begin||jsonb_build_object(
    'status','READY',
    'router_handoff_validated',true,
    'router_authorization_carried_forward',true,
    'governed_repair_write',v_repair_write,
    'promotion_allowed',coalesce((v_valid->>'promotion_allowed')::boolean,false),
    'repair_execution_authority',
      p_handoff->'repair_execution_authority',
    'router_step',v_step,
    'next_step','profile_resolve',
    'reentered_router',false
  );
END
$function$
;

DO $sc13_begin$
DECLARE v jsonb; h jsonb; b text; id text; target text;
BEGIN
 IF md5(pg_get_functiondef('public.lf_profile_execution_begin_from_handoff_v1(jsonb,text,text,text,text,text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '263d1a027a8e895f76560df0210483ef'
 OR md5(pg_get_functiondef('public.lf_profile_execution_begin_v1(text,text,text,text,text,text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '7a9129c31fd11443c2ed92107bcb7d8b'
 THEN RAISE EXCEPTION 'SC13_BEGIN_FIXTURE_DRIFT'; END IF;
 FOREACH b IN ARRAY ARRAY['LF','SALY'] LOOP
  id:='SC13-REAL-PARENT-'||b;
  h:=jsonb_build_object('profile_code','PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','literal_request','fixture create skill '||b,'request_sha256',repeat('f',64),'channel','PROGRAMACION','business',b,'router_authorization_receipt',jsonb_build_object('profile_execution_allowed',true,'effect_authority',false,'fingerprint_sha256',repeat('b',64)));
  v:=public.lf_profile_execution_begin_from_handoff_v1(h,'GPT_NATIVE',id,id,id,'cristhianlujan/claude-persona-lf-patch','profiles/systemic_root_cause_repair','{}');
  IF v->>'status' IS DISTINCT FROM 'READY' OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=id AND manifest->'no_promotion'='false'::jsonb AND manifest->'promotion_allowed'='false'::jsonb AND manifest->'read_only'='true'::jsonb AND manifest->'no_write'='true'::jsonb)
  OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=id AND step_id='init_execution' AND status='STEP_PASS_WITH_EVIDENCE')
  THEN RAISE EXCEPTION 'SC13_REAL_BEGIN_MANIFEST % %',b,v; END IF;
  RAISE NOTICE 'PASS SC13_REAL_BEGIN_MANIFEST %',b;
 END LOOP;
 v:=public.lf_skill_invoke_v1('SKILL_CREATE_APPLY','SC13-REAL-PARENT-LF',public.fixture_sc10_input('SC13_BEFORE','skills/sc13_before'));
 IF v->>'blocking_code' IS DISTINCT FROM 'SKILL_CREATE_CHILD_PARENT_NOT_AUTHORIZED' THEN RAISE EXCEPTION 'SC13_OLD_BUG_NOT_REPRODUCED %',v; END IF;
 RAISE NOTICE 'PASS SC13_OLD_BUG_REPRODUCED';
END $sc13_begin$;
\i :sc13_migration_path
DO $sc13_cases$
DECLARE v jsonb; b text; id text; target text; k text; bad_id text; val boolean;
BEGIN
 FOREACH b IN ARRAY ARRAY['LF','SALY'] LOOP
  id:='SC13-REAL-PARENT-'||b; target:='SC13_TEST_'||b;
  v:=public.lf_skill_invoke_v1('SKILL_CREATE_APPLY',id,public.fixture_sc10_input(target,'skills/'||lower(target)));
  IF v->>'status' IS DISTINCT FROM 'COMPLETED' OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=v->>'child_execution_id' AND created_by_execution_id=id AND operation_code='CREACION_SKILL_LF' AND target_code=target AND manifest->>'github_write_executed'='false' AND manifest->>'runtime_enabled'='false')
  THEN RAISE EXCEPTION 'SC13_REAL_PARENT_CHILD % %',b,v;END IF;
  RAISE NOTICE 'PASS SC13_REAL_PARENT_CHILD %',b;
 END LOOP;
 -- Isolated single-field mutations of the real generated manifest, not valid
 -- upstream handoffs. These independently exercise each authorization guard.
 FOREACH k IN ARRAY ARRAY['promotion_allowed','read_only','no_write'] LOOP
  bad_id:='SC13-MUT-'||k; target:='SC13_BAD_'||upper(k); val:=k='promotion_allowed';
  INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,request_sha256,manifest)
  SELECT bad_id,operation_code,target_type,target_code,request_sha256,manifest||jsonb_build_object(k,val)
   FROM public.lf_operation_execution WHERE execution_id='SC13-REAL-PARENT-LF';
  v:=public.lf_skill_invoke_v1('SKILL_CREATE_APPLY',bad_id,public.fixture_sc10_input(target,'skills/'||lower(target)));
  IF v->>'blocking_code' IS DISTINCT FROM 'SKILL_CREATE_CHILD_PARENT_NOT_AUTHORIZED' OR EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE target_code=target)
  THEN RAISE EXCEPTION 'SC13_NEGATIVE_GUARD % %',k,v; END IF;
  RAISE NOTICE 'PASS SC13_BLOCK %',k;
 END LOOP;
END $sc13_cases$;
\endif
