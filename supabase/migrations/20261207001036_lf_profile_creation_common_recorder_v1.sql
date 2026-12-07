-- #5082: reuse operation-neutral recorder; preserve profile-specific gates.
-- Includes the exact depth predicates from draft #5128; do not merge both
-- replacements independently. No historical execution/step mutation on apply.
-- Candidate only until PG17 replay, producer provenance, qualification and
-- OIDC continuity authority are verified. No grants or new workflow.
DO $guard$
DECLARE n integer; actor_id text;
BEGIN
  SELECT count(*),min(e.execution_id) INTO n,actor_id
  FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
    AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
    AND e.target_code ~ '^[0-9]{14}_lf_profile_creation_common_recorder_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
  IF n<>1 OR public.lf_router_downstream_authority_validate_v1(actor_id)->>'code'
      IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
    RAISE EXCEPTION 'PROFILE_COMMON_RECORDER_TRAIN_AUTHORITY_REQUIRED';
  END IF;
  IF md5(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure))
       IS DISTINCT FROM '49db109b4bf56adb0cb8bb26b6027b37'
    OR md5(pg_get_functiondef('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure))
       IS DISTINCT FROM 'fe08a25c8e3c023d7181194d2dfdee0d'
    OR md5(pg_get_functiondef('public.lf_creacion_perfil_lf_no_close_gate(text)'::regprocedure))
       IS DISTINCT FROM 'f8ea2247f7ea881224f8e24e4b12e52c' THEN
    RAISE EXCEPTION 'PROFILE_COMMON_RECORDER_PREIMAGE_DRIFT';
  END IF;
END
$guard$;

CREATE OR REPLACE FUNCTION public.lf_record_creacion_perfil_step_v1(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_execution public.lf_operation_execution%rowtype;
  v_step public.lf_operation_steps%rowtype;
  v_contract public.lf_operation_step_contracts%rowtype;
  v_binding public.lf_operation_step_judge_bindings%rowtype;
  v_existing public.lf_operation_execution_steps%rowtype;
  v_key text;
  v_missing_keys text[] := array[]::text[];
  v_prior_missing integer := 0;
  v_prior_bad integer := 0;
  v_blocking_codes jsonb := '[]'::jsonb;
  v_result jsonb;
  v_trust jsonb;
  v_native_assertions jsonb;
  v_judge public.lf_operation_judges%rowtype;
  v_evidence_key text;
  v_gate jsonb;
  v_depth_design jsonb;
  v_depth_evidence jsonb;
  v_depth_matrix jsonb;
  v_depth_valid boolean;
begin
  if p_execution_id is null or p_execution_id = '' or p_step_id is null or p_step_id = '' then return jsonb_build_object('outcome','BLOCKED','code','STEP_IDENTITY_MISSING'); end if;
  if p_step_id = 'init_execution' then return jsonb_build_object('outcome','BLOCKED','code','INIT_STEP_IMMUTABLE'); end if;
  if p_evidence_payload is null or jsonb_typeof(p_evidence_payload) <> 'object' then return jsonb_build_object('outcome','BLOCKED','code','EVIDENCE_PAYLOAD_INVALID'); end if;
  select * into v_execution from public.lf_operation_execution where execution_id=p_execution_id for update;
  if not found or v_execution.operation_code <> 'CREACION_PERFIL_LF' or v_execution.target_type <> 'PERFIL' then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_IDENTITY_INVALID'); end if;
  if v_execution.status <> 'IN_PROGRESS' then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status); end if;
  select * into v_step from public.lf_operation_steps where operation_code='CREACION_PERFIL_LF' and step_id=p_step_id and active is true;
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_NOT_ACTIVE'); end if;
  select * into v_contract from public.lf_operation_step_contracts where operation_code='CREACION_PERFIL_LF' and step_id=p_step_id and status='ACTIVE';
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_CONTRACT_MISSING'); end if;
  select * into v_binding from public.lf_operation_step_judge_bindings where operation_code='CREACION_PERFIL_LF' and step_id=p_step_id and status='ACTIVE_ENFORCEMENT';
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_BINDING_MISSING'); end if;
  select * into v_existing from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id=p_step_id;
  if found then
    if v_existing.status=v_binding.clean_result_value and v_existing.evidence_ref=p_evidence_ref and v_existing.evidence_payload @> p_evidence_payload then return jsonb_build_object('outcome','STEP_RECORDED','replay',true,'step_id',p_step_id,'status',v_existing.status); end if;
    return jsonb_build_object('outcome','BLOCKED','code','STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE','status',v_existing.status);
  end if;
  select count(*) into v_prior_missing
  from public.lf_operation_steps s
  where s.operation_code='CREACION_PERFIL_LF' and s.required is true and s.active is true
    and coalesce(s.execution_order,0)<coalesce(v_step.execution_order,0)
    and not exists(select 1 from public.lf_operation_execution_steps es where es.execution_id=p_execution_id and es.step_id=s.step_id);
  select count(*) into v_prior_bad
  from public.lf_operation_steps s
  join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_id=s.step_id
  left join public.lf_operation_step_judge_bindings pb on pb.operation_code=s.operation_code and pb.step_id=s.step_id and pb.status='ACTIVE_ENFORCEMENT'
  where s.operation_code='CREACION_PERFIL_LF' and s.required is true and s.active is true
    and coalesce(s.execution_order,0)<coalesce(v_step.execution_order,0)
    and ((s.step_id='init_execution' and es.status<>'STEP_CLEAN_PASS')
      or (s.step_id<>'init_execution' and (pb.clean_result_value is null or es.status<>pb.clean_result_value)));
  if v_prior_missing>0 or v_prior_bad>0 then return jsonb_build_object('outcome','BLOCKED','code','PRIOR_REQUIRED_STEP_NOT_CLEAN','prior_missing',v_prior_missing,'prior_bad',v_prior_bad); end if;
  for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop
    if not (p_evidence_payload ? v_key) or p_evidence_payload->v_key is null or p_evidence_payload->v_key='null'::jsonb or (jsonb_typeof(p_evidence_payload->v_key)='string' and btrim(p_evidence_payload->>v_key)='') then v_missing_keys:=array_append(v_missing_keys,v_key); end if;
  end loop;
  if cardinality(v_missing_keys)>0 then return jsonb_build_object('outcome','BLOCKED','code','REQUIRED_EVIDENCE_MISSING','missing_keys',to_jsonb(v_missing_keys)); end if;
  if p_evidence_payload ? 'blocking_codes' then
    if jsonb_typeof(p_evidence_payload->'blocking_codes')<>'array' then return jsonb_build_object('outcome','BLOCKED','code','BLOCKING_CODES_INVALID'); end if;
    v_blocking_codes:=p_evidence_payload->'blocking_codes';
    if jsonb_array_length(v_blocking_codes)>0 then return jsonb_build_object('outcome','BLOCKED','code',coalesce(v_contract.blocking_code,'STEP_BLOCKED'),'blocking_codes',v_blocking_codes); end if;
  end if;
  if p_step_id='destination_validate' then
    if p_evidence_payload->>'repo'<>'cristhianlujan/claude-persona-lf-patch' or p_evidence_payload->>'base_folder' not in ('profiles','/profiles/') or coalesce(p_evidence_payload->>'package_root','') not like 'profiles/%' or p_evidence_payload->>'artifact_type'<>'PERFIL' or coalesce(p_evidence_payload->>'destination_source','') not ilike '%artifact_destination_registry%' then return jsonb_build_object('outcome','BLOCKED','code','BLOCKED_DESTINATION_VALIDATE_NOT_CLEAN'); end if;
  elsif p_step_id='pre_destination_resolution_gate' then
    if jsonb_typeof(p_evidence_payload->'missing_required_roles')<>'array' or jsonb_array_length(p_evidence_payload->'missing_required_roles')<>0 or jsonb_typeof(p_evidence_payload->'write_plan')<>'array' or jsonb_array_length(p_evidence_payload->'write_plan')=0 then return jsonb_build_object('outcome','BLOCKED','code','BLOCKED_DESTINATION_ROLE_NOT_CONFIGURED'); end if;
  elsif p_step_id='pre_write_execution_binding_gate' then
    if p_evidence_payload->>'estado_recibido'<>'CANDIDATO_NO_OFICIAL' or coalesce((p_evidence_payload->>'files_ready')::boolean,false) is not true or coalesce((p_evidence_payload->>'pre_write_gate_passed')::boolean,false) is not true or coalesce((p_evidence_payload->>'no_blockers')::boolean,false) is not true then return jsonb_build_object('outcome','BLOCKED','code','BLOCKED_PRE_WRITE_GATE_NOT_PASSED'); end if;
  elsif p_step_id='github_write' then
    if coalesce((p_evidence_payload->>'partial_write_detected')::boolean,true) is not false or coalesce(p_evidence_payload->>'commit_sha','')='' or jsonb_typeof(p_evidence_payload->'written_files')<>'array' or jsonb_array_length(p_evidence_payload->'written_files')=0 then return jsonb_build_object('outcome','BLOCKED','code','BLOCKED_GITHUB_WRITE_NOT_CLEAN'); end if;
  elsif p_step_id='github_readback' then
    if p_evidence_payload->>'sha_match_status'<>'PASS' or jsonb_typeof(p_evidence_payload->'readback_files')<>'array' or jsonb_array_length(p_evidence_payload->'readback_files')=0 then return jsonb_build_object('outcome','BLOCKED','code','BLOCKED_GITHUB_READBACK_NOT_CLEAN'); end if;
  elsif p_step_id='contract_judge' then
    if coalesce((p_evidence_payload->>'required_steps_clean_pass')::boolean,false) is not true or p_evidence_payload->>'judge_result'<>'PASS' or jsonb_array_length(coalesce(p_evidence_payload->'missing_contracts','[]'::jsonb))>0 or jsonb_array_length(coalesce(p_evidence_payload->'missing_judges','[]'::jsonb))>0 or jsonb_array_length(coalesce(p_evidence_payload->'generic_critical_contracts','[]'::jsonb))>0 then return jsonb_build_object('outcome','BLOCKED','code','BLOCKED_CONTRACT_JUDGE_NOT_CLEAN'); end if;
  end if;
  -- Preserve the native judge's explicit findings; never synthesize assertions
  -- from the judge's pass_if catalogue. These are same-context native assertions,
  -- not independent semantic verification by PostgreSQL.
  if p_evidence_payload ?| array['server_assertions','server_hard_fails','trust_validation','derived_result','derived_by_judge'] then
    return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_CALLER_TRUST_FIELDS_FORBIDDEN','durable',false);
  end if;
  v_native_assertions:=coalesce(p_evidence_payload->'assertions_checked','[]'::jsonb);
  if jsonb_typeof(v_native_assertions) is distinct from 'array' then
    return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_NATIVE_ASSERTIONS_INVALID','durable',false);
  end if;
  if exists(select 1 from jsonb_array_elements(v_native_assertions) x
    where jsonb_typeof(x) is distinct from 'string' or nullif(btrim(x#>>'{}'),'') is null) then
    return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_NATIVE_ASSERTIONS_INVALID','durable',false);
  end if;
  foreach v_evidence_key in array array['hard_fails_checked','blocking_findings','return_to_worker_reasons'] loop
    if p_evidence_payload ? v_evidence_key then
      if jsonb_typeof(p_evidence_payload->v_evidence_key) is distinct from 'array' then
        return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_NATIVE_FINDINGS_INVALID','durable',false);
      end if;
      if jsonb_array_length(p_evidence_payload->v_evidence_key)>0 then
        return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_NATIVE_FINDINGS_NOT_CLEAN','durable',false);
      end if;
    end if;
  end loop;
  select * into v_judge from public.lf_operation_judges
    where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status='ACTIVE_ENFORCEMENT';
  if not found then
    return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_NOT_EXACT','durable',false);
  end if;
  -- Profile's enriched semantic contracts use pass_minimum; the generic core
  -- handles the boolean/array pass_if shape. Missing native evidence must return,
  -- not become an implicit PASS when the normalized pass_if array is empty.
  if jsonb_typeof(v_judge.pass_if->'pass_minimum')='array' then
    if not (v_native_assertions @> (v_judge.pass_if->'pass_minimum')) then
      return jsonb_build_object('outcome','RETURN_TO_ROUTER','code','PROFILE_CREATION_NATIVE_PASS_MINIMUM_INCOMPLETE','durable',false);
    end if;
  end if;
  -- Reject generic depth assertions and bind evidence to the frozen candidate.
  if p_step_id in ('evals_depth_validation','judge_depth_validation') then
    select evidence_payload->'design_complete' into v_depth_design
      from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='canonical_design' and status='STEP_CLEAN_PASS';
    if p_step_id='evals_depth_validation' then
      v_depth_evidence:=p_evidence_payload->'evals_are_executable_with_expected_result';
      begin
        v_depth_matrix:=(v_depth_evidence->>'matrix_content')::jsonb;
      exception when invalid_text_representation then
        return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','EVAL_MATRIX_JSON_INVALID','retry_allowed',true);
      end;
      select (((jsonb_typeof(e)='object' and coalesce(d->>'candidate_tree',d->>'candidate_hash',d->>'candidate_head','') ~ '^[0-9a-f]{40}([0-9a-f]{24})?$' and e->>'candidate_revision'=coalesce(d->>'candidate_tree',d->>'candidate_hash',d->>'candidate_head'))
 and (jsonb_typeof(e->'matrix_content')='string' and btrim(e->>'matrix_content')<>'' and exists(select 1 from jsonb_array_elements((case when jsonb_typeof(d->'files')='array' then d->'files' else '[]'::jsonb end)) f where f->>'path'=e->>'matrix_path' and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||octet_length(convert_to(e->>'matrix_content','UTF8'))::text,'UTF8')||decode('00','hex')||convert_to(e->>'matrix_content','UTF8'),'sha1'),'hex')))
 and jsonb_typeof(m->'cases')='array' and jsonb_array_length((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end))>0
 and jsonb_typeof(e->'case_results')='array'
 and jsonb_array_length((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end))=jsonb_array_length((case when jsonb_typeof(e->'case_results')='array' then e->'case_results' else '[]'::jsonb end))
 and (select count(distinct c->>'id') from jsonb_array_elements((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end)) c)=jsonb_array_length((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end))
 and (select count(distinct r->>'id') from jsonb_array_elements((case when jsonb_typeof(e->'case_results')='array' then e->'case_results' else '[]'::jsonb end)) r)=jsonb_array_length((case when jsonb_typeof(e->'case_results')='array' then e->'case_results' else '[]'::jsonb end))
 and not exists(select 1 from jsonb_array_elements((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end)) c
   where jsonb_typeof(c)<>'object' or coalesce(btrim(c->>'id'),'')='' or coalesce(btrim(c->>'fixture'),'')='' or coalesce(btrim(c->>'expected_status'),'')=''
   or jsonb_typeof(c->'assertions') is distinct from 'array' or jsonb_array_length((case when jsonb_typeof(c->'assertions')='array' then c->'assertions' else '[]'::jsonb end))=0
   or not exists(select 1 from jsonb_array_elements((case when jsonb_typeof(e->'case_results')='array' then e->'case_results' else '[]'::jsonb end)) r
     where r->>'id'=c->>'id' and r->>'fixture'=c->>'fixture' and r->>'expected_status'=c->>'expected_status'
       and r->>'observed_status'=c->>'expected_status' and coalesce(btrim(r->>'run_ref'),'')<>''
       and jsonb_typeof(r->'raw_output')='object' and r->'raw_output'<>'{}'::jsonb
       and r#>>'{raw_output,status}'=r->>'observed_status'
       and jsonb_typeof(r#>'{raw_output,assertions_checked}')='array'
       and (r#>'{raw_output,assertions_checked}') @> (c->'assertions')
       and r->>'raw_sha256'=encode(extensions.digest(convert_to((r->'raw_output')::text,'UTF8'),'sha256'),'hex')
   )
 )
 and (jsonb_typeof(d->'planned_eval_cases') is distinct from 'array' or
   (jsonb_array_length((case when jsonb_typeof(d->'planned_eval_cases')='array' then d->'planned_eval_cases' else '[]'::jsonb end))=jsonb_array_length((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end)) and not exists(
      select 1 from jsonb_array_elements((case when jsonb_typeof(d->'planned_eval_cases')='array' then d->'planned_eval_cases' else '[]'::jsonb end)) p where not exists(
      select 1 from jsonb_array_elements((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end)) c where c->>'id'=p->>'id' and c->>'fixture'=p->>'fixture' and c->>'expected_status'=p->>'expected_status'
   ))))
)) is true into v_depth_valid
      from (select v_depth_design d,v_depth_evidence e,v_depth_matrix m) evidence;
    else
      v_depth_evidence:=p_evidence_payload->'judges_have_fail_if_thresholds_and_overrides';
      select (((jsonb_typeof(e)='object' and coalesce(d->>'candidate_tree',d->>'candidate_hash',d->>'candidate_head','') ~ '^[0-9a-f]{40}([0-9a-f]{24})?$' and e->>'candidate_revision'=coalesce(d->>'candidate_tree',d->>'candidate_hash',d->>'candidate_head')) and (jsonb_typeof(e->'rubric_content')='string' and btrim(e->>'rubric_content')<>'' and exists(select 1 from jsonb_array_elements((case when jsonb_typeof(d->'files')='array' then d->'files' else '[]'::jsonb end)) f where f->>'path'=e->>'rubric_path' and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||octet_length(convert_to(e->>'rubric_content','UTF8'))::text,'UTF8')||decode('00','hex')||convert_to(e->>'rubric_content','UTF8'),'sha1'),'hex'))) and (jsonb_typeof(e->'mini_judge_content')='string' and btrim(e->>'mini_judge_content')<>'' and exists(select 1 from jsonb_array_elements((case when jsonb_typeof(d->'files')='array' then d->'files' else '[]'::jsonb end)) f where f->>'path'=e->>'mini_judge_path' and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||octet_length(convert_to(e->>'mini_judge_content','UTF8'))::text,'UTF8')||decode('00','hex')||convert_to(e->>'mini_judge_content','UTF8'),'sha1'),'hex'))) and jsonb_typeof(e->'quality_threshold')='object' and ((case when e->'quality_threshold'->>'kind'='NUMERIC' and jsonb_typeof(e->'quality_threshold'->'pass_min')='number' and jsonb_typeof(e->'quality_threshold'->'scale_max')='number' then
 (e->'quality_threshold'->>'pass_min')::numeric>0 and (e->'quality_threshold'->>'scale_max')::numeric>=(e->'quality_threshold'->>'pass_min')::numeric
 and ('PASS_MIN_SCORE: '||(e->'quality_threshold'->>'pass_min')||'/'||(e->'quality_threshold'->>'scale_max'))=any(string_to_array(e->>'rubric_content',chr(10)))
 else false end) or (e->'quality_threshold'->>'kind'='VERDICT_SET' and jsonb_typeof(e->'quality_threshold'->'accepted_verdicts')='array'
 and jsonb_array_length((case when jsonb_typeof(e->'quality_threshold'->'accepted_verdicts')='array' then e->'quality_threshold'->'accepted_verdicts' else '[]'::jsonb end))>0
 and not exists(select 1 from jsonb_array_elements((case when jsonb_typeof(e->'quality_threshold'->'accepted_verdicts')='array' then e->'quality_threshold'->'accepted_verdicts' else '[]'::jsonb end)) x where jsonb_typeof(x)<>'string' or btrim(x#>>'{}')='' or upper(x#>>'{}') in ('FAIL','BLOCK','BLOCKED','RETURN','RETURN_TO_WORKER_FOR_SELF_REPAIR'))
 and ('PASS_VERDICTS: '||(e->'quality_threshold'->'accepted_verdicts')::text)=any(string_to_array(e->>'rubric_content',chr(10))))) and (jsonb_typeof(e->'fail_if')='array' and jsonb_array_length((case when jsonb_typeof(e->'fail_if')='array' then e->'fail_if' else '[]'::jsonb end))>0 and not exists(select 1 from jsonb_array_elements((case when jsonb_typeof(e->'fail_if')='array' then e->'fail_if' else '[]'::jsonb end)) x where jsonb_typeof(x)<>'string' or coalesce(btrim(x#>>'{}'),'')='' or (strpos(e->>'rubric_content',x#>>'{}')=0 and strpos(e->>'mini_judge_content',x#>>'{}')=0))) and (jsonb_typeof(e->'blocking_overrides')='array' and jsonb_array_length((case when jsonb_typeof(e->'blocking_overrides')='array' then e->'blocking_overrides' else '[]'::jsonb end))>0 and not exists(select 1 from jsonb_array_elements((case when jsonb_typeof(e->'blocking_overrides')='array' then e->'blocking_overrides' else '[]'::jsonb end)) x where jsonb_typeof(x)<>'string' or coalesce(btrim(x#>>'{}'),'')='' or (strpos(e->>'rubric_content',x#>>'{}')=0 and strpos(e->>'mini_judge_content',x#>>'{}')=0))))) is true into v_depth_valid
      from (select v_depth_design d,v_depth_evidence e) evidence;
    end if;
    if v_depth_valid is distinct from true then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','PROFILE_DEPTH_EVIDENCE_NOT_BOUND_OR_INCOMPLETE','retry_allowed',true);
    end if;
  end if;
  -- Delegate order, canonical judge result and persistence to the existing core.
  -- Preserve the existing profile-specific validator and its native evidence.
  v_trust:=jsonb_build_object('valid',true,'code','PROFILE_CREATION_SPECIFIC_CHECKS_VALIDATED',
    'details',jsonb_build_object('step_id',p_step_id,'execution_id',p_execution_id,
      'semantic_assertion_provenance','NATIVE_SAME_CONTEXT_ASSERTIONS_NOT_INDEPENDENT',
      'semantic_assertions_independently_verified',false),
    'server_assertions',v_native_assertions,'server_hard_fails','[]'::jsonb);
  if p_step_id='close' then
    if coalesce(v_execution.manifest->>'closure_allowed','')='false'
       or coalesce(v_execution.manifest->>'blocked_from_closure','')='true'
       or coalesce(v_execution.manifest->>'security_hold_continues','')='true'
       or coalesce(v_execution.manifest->>'mini_judge_verdict','')='PASS_WITH_RESTRICTIONS'
       or p_evidence_payload->>'no_officialization_claim' is distinct from 'true'
       or p_evidence_payload->>'siguiente_gate' is distinct from 'FORMALIZACION_Y_JUEZ_EXTERNO'
       or jsonb_typeof(p_evidence_payload->'open_blockers') is distinct from 'array' then
      return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_CLOSE_SCOPE_INVALID','durable',false);
    end if;
    if jsonb_array_length(p_evidence_payload->'open_blockers')<>0 then
      return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_CLOSE_SCOPE_INVALID','durable',false);
    end if;
  end if;
  v_result:=public.lf_record_operation_step_core_v1(
    p_execution_id,p_step_id,p_evidence_ref,p_evidence_payload,p_actor_execution_id,
    'CREACION_PERFIL_LF','PERFIL','ACTIVE','ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT',
    v_trust,false,'lf_record_creacion_perfil_step_v1'
  );
  if v_result->>'outcome' is distinct from 'STEP_RECORDED'
     or v_result->>'status' is distinct from v_binding.clean_result_value then
    return v_result;
  end if;
  if p_step_id='close' then
    update public.lf_operation_execution
      set manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('closure_allowed',true,'blocked_from_closure',false,'scope','GOVERNED_STEPS_1_39','next_gate','close'),
          updated_by_execution_id=p_actor_execution_id,updated_at=now()
      where execution_id=p_execution_id;
  end if;
  if p_step_id='close' then
    v_gate:=public.lf_creacion_perfil_lf_no_close_gate(p_execution_id);
    if v_gate->>'verdict'<>'PASS_CLEAN' then raise exception 'PROFILE_CLOSE_GATE_FAILED:%',v_gate::text; end if;
    update public.lf_operation_execution set status='CONTROLLED_READ_ONLY_PASS',manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('no_close_gate',v_gate,'next_gate','report_output'),updated_by_execution_id=p_actor_execution_id,updated_at=now() where execution_id=p_execution_id;
  end if;
  return v_result;
end;
$function$;
