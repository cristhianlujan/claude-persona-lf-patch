-- Exact read-only deployed recorder definitions; isolated test only.
SET check_function_bodies=off;
-- lf_creator_pinned_judges_v1 md5(prosrc)=3c43449da3ac646c33b184c1dcf70016
CREATE OR REPLACE FUNCTION public.lf_creator_pinned_judges_v1(p_execution_id text)
 RETURNS SETOF lf_operation_judges
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  WITH pinned AS MATERIALIZED (SELECT public.lf_creator_pinned_context_v1(p_execution_id) AS context)
  SELECT jsonb_populate_record(NULL::public.lf_operation_judges, judges.value)
    FROM pinned, jsonb_array_elements(coalesce(context->'effective_judges', context#>'{revision_payload,judges}', '[]'::jsonb)) judges(value);
$function$;

-- lf_record_creacion_perfil_step_v1 md5(prosrc)=490a1223839be989961cb486d5a59cbf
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
  if v_execution.status <> 'IN_PROGRESS' and not (
    p_step_id='report_output' and v_execution.status='CONTROLLED_READ_ONLY_PASS'
    and exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
      and e.step_id='close' and e.status='STEP_CLEAN_PASS')
  ) then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status); end if;
  select * into v_step from public.lf_operation_steps where operation_code='CREACION_PERFIL_LF' and step_id=p_step_id and active is true;
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_NOT_ACTIVE'); end if;
  select * into v_contract from public.lf_operation_step_contracts where operation_code='CREACION_PERFIL_LF' and step_id=p_step_id and status='ACTIVE';
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_CONTRACT_MISSING'); end if;
  select * into v_binding from public.lf_operation_step_judge_bindings where operation_code='CREACION_PERFIL_LF' and step_id=p_step_id and status='ACTIVE_ENFORCEMENT';
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_BINDING_MISSING'); end if;
  select * into v_existing from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id=p_step_id;
  if found then
    if v_existing.status=v_binding.clean_result_value and v_existing.evidence_ref=p_evidence_ref and v_existing.evidence_payload @> p_evidence_payload then return jsonb_build_object('outcome','STEP_RECORDED','replay',true,'step_id',p_step_id,'status',v_existing.status); end if;
    -- A returned or blocked step is a self-repair cursor, not a terminal record: let the
    -- common core recorder accept the corrected evidence and keep attempt_history.
    if v_existing.status not in (v_binding.return_result_value, v_binding.blocked_result_value) then
      return jsonb_build_object('outcome','BLOCKED','code','STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE','status',v_existing.status);
    end if;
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
  select * into v_judge from public.lf_creator_pinned_judges_v1(p_execution_id)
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
  -- Step 170: exact coverage and evidence binding against the existing ledger.
  -- Native findings remain semantic review, not independent SQL judgement.
  if p_step_id='step_depth_validation' then
    v_depth_evidence:=p_evidence_payload->'step_has_depth_evidence_payload';
    if jsonb_typeof(v_depth_evidence) is distinct from 'object'
       or v_depth_evidence->>'execution_id' is distinct from p_execution_id
       or v_depth_evidence->>'review_mode' is distinct from 'NATIVE_SAME_CONTEXT'
       or jsonb_typeof(v_depth_evidence->'steps') is distinct from 'array' then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','STEP_DEPTH_MATRIX_INVALID','retry_allowed',true);
    end if;
    with expected as (
      select s.step_id,c.purpose,e.evidence_ref,e.evidence_payload,b.required_evidence_keys
      from public.lf_operation_steps s
      left join public.lf_operation_step_contracts c on c.operation_code=s.operation_code and c.step_id=s.step_id and c.status='ACTIVE'
      left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_id=s.step_id and b.status='ACTIVE_ENFORCEMENT'
      left join public.lf_operation_execution_steps e on e.execution_id=p_execution_id and e.step_id=s.step_id and e.status='STEP_CLEAN_PASS'
      where s.operation_code='CREACION_PERFIL_LF' and s.active and s.required
        and coalesce(s.execution_order,0)<v_step.execution_order
    ), supplied as (
      select x from jsonb_array_elements(v_depth_evidence->'steps') x
    )
    select (
      (select count(*) from expected)>0
      and (select count(*) from expected)=(select count(*) from supplied)
      and (select count(distinct x->>'step_id') from supplied)=(select count(*) from supplied)
      and (select count(distinct lower(btrim(x->>'finding'))) from supplied)=(select count(*) from supplied)
      and not exists (
        select 1 from expected e left join supplied a on a.x->>'step_id'=e.step_id
        where a.x is null or jsonb_typeof(a.x) is distinct from 'object'
          or nullif(btrim(e.purpose),'') is null or a.x->>'purpose' is distinct from e.purpose
          or nullif(btrim(e.evidence_ref),'') is null or a.x->>'evidence_ref' is distinct from e.evidence_ref
          or jsonb_typeof(e.evidence_payload) is distinct from 'object'
          or a.x->>'payload_sha256' is distinct from encode(extensions.digest(convert_to(e.evidence_payload::text,'UTF8'),'sha256'),'hex')
          or jsonb_typeof(e.required_evidence_keys) is distinct from 'array'
          or exists (select 1 from jsonb_array_elements_text(e.required_evidence_keys) k where not(e.evidence_payload ? k)
             or e.evidence_payload->k='null'::jsonb or (jsonb_typeof(e.evidence_payload->k)='string' and btrim(e.evidence_payload->>k)=''))
          or jsonb_typeof(a.x->'anchor_path') is distinct from 'array'
          or jsonb_array_length(case when jsonb_typeof(a.x->'anchor_path')='array' then a.x->'anchor_path' else '[]'::jsonb end)=0
          or not (e.required_evidence_keys ? (a.x#>>'{anchor_path,0}'))
          or a.x#>>'{anchor_path,0}' in ('step_result','blocking_codes','status','mini_judge_result','assertions_checked')
          or exists(select 1 from jsonb_array_elements(case when jsonb_typeof(a.x->'anchor_path')='array' then a.x->'anchor_path' else '[]'::jsonb end) p where jsonb_typeof(p) is distinct from 'string' or btrim(p#>>'{}')='')
          or jsonb_typeof(a.x->'observed') not in ('string','number','object','array')
          or a.x->'observed' is null or a.x->'observed' in ('{}'::jsonb,'[]'::jsonb,'""'::jsonb)
          or (jsonb_typeof(a.x->'observed')='string' and btrim(a.x->>'observed')='')
          or a.x->'observed' is distinct from (e.evidence_payload #> array(select jsonb_array_elements_text(case when jsonb_typeof(a.x->'anchor_path')='array' then a.x->'anchor_path' else '[]'::jsonb end)))
          or jsonb_typeof(a.x->'finding') is distinct from 'string'
          or length(btrim(a.x->>'finding'))<20
          or lower(btrim(a.x->>'finding')) ~ '^(pass|ok|valid|verified|evidence present|evidencia presente|aprobado|verificado)[ .!]*$'
      )
    ) is true into v_depth_valid;
    if v_depth_valid is distinct from true then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','STEP_DEPTH_MATRIX_NOT_BOUND_OR_INCOMPLETE','retry_allowed',true);
    end if;
  end if;
  -- Step 180: full coverage of the frozen pack, plus an explicit acceptance threshold.
  -- A ledger/blob binding is not independent semantic judgment of the findings.
  if p_step_id='pack_internal_depth_validation' then
    v_depth_evidence:=p_evidence_payload->'pack_items_have_depth_matrix';
    select evidence_payload->'design_complete' into v_depth_design
      from public.lf_operation_execution_steps where execution_id=p_execution_id
      and step_id='canonical_design' and status='STEP_CLEAN_PASS';
    if jsonb_typeof(v_depth_evidence) is distinct from 'object'
       or v_depth_evidence->>'execution_id' is distinct from p_execution_id
       or v_depth_evidence->>'review_mode' is distinct from 'NATIVE_SAME_CONTEXT'
       or coalesce(v_depth_design->>'candidate_tree','') !~ '^[0-9a-f]{40}$'
       or v_depth_evidence->>'candidate_revision' is distinct from v_depth_design->>'candidate_tree'
       or jsonb_typeof(v_depth_design->'files') is distinct from 'array'
       or jsonb_typeof(v_depth_evidence->'items') is distinct from 'array' then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','PACK_DEPTH_MATRIX_INVALID','retry_allowed',true);
    end if;
    with expected as (select f from jsonb_array_elements(v_depth_design->'files') f),
    supplied as (select x from jsonb_array_elements(v_depth_evidence->'items') x)
    select (
      (select count(*) from expected)>0
      and (select count(distinct f->>'path') from expected)=(select count(*) from expected)
      and (select count(*) from expected)=(select count(*) from supplied)
      and (select count(distinct x->>'path') from supplied)=(select count(*) from supplied)
      and (select count(distinct lower(btrim(x->>'finding'))) from supplied)=(select count(*) from supplied)
      and not exists(
        select 1 from expected e left join supplied a on a.x->>'path'=e.f->>'path'
        where a.x is null or jsonb_typeof(a.x) is distinct from 'object'
          or coalesce(e.f->>'blob_sha','') !~ '^[0-9a-f]{40}$'
          or a.x->>'blob_sha' is distinct from e.f->>'blob_sha'
          or a.x->>'review_status' is distinct from 'DEPTH_READY'
          or jsonb_typeof(a.x->'criterion') is distinct from 'string' or length(btrim(a.x->>'criterion'))<12
          or jsonb_typeof(a.x->'locator') is distinct from 'string' or length(btrim(a.x->>'locator'))<2
          or jsonb_typeof(a.x->'observed') is distinct from 'string' or length(btrim(a.x->>'observed'))<12
          or jsonb_typeof(a.x->'finding') is distinct from 'string' or length(btrim(a.x->>'finding'))<20
          or lower(btrim(a.x->>'finding')) ~ '^(pass|ok|valid|verified|evidence present|evidencia presente|aprobado|verificado)[ .!]*$'
          or jsonb_typeof(a.x->'limitations') is distinct from 'array'
      )
    ) is true into v_depth_valid;
    if v_depth_valid is distinct from true then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','PACK_DEPTH_MATRIX_NOT_BOUND_OR_WEAK','retry_allowed',true);
    end if;
    -- The general depth contract explicitly blocks a judge without thresholds.
    -- Verify the entire acceptance source blob rather than trusting a score claim.
    v_depth_matrix:=v_depth_evidence->'acceptance_source';
    if jsonb_typeof(v_depth_matrix) is distinct from 'object'
       or jsonb_typeof(v_depth_matrix->'content') is distinct from 'string'
       or not exists(select 1 from jsonb_array_elements(v_depth_design->'files') f
          where f->>'path'=v_depth_matrix->>'path'
          and (f->>'path'='judges/score_rubric.md' or
               (f->>'path'='judges/mini_judge.md' and not exists(
                 select 1 from jsonb_array_elements(v_depth_design->'files') q where q->>'path'='judges/score_rubric.md')))
          and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||octet_length(convert_to(v_depth_matrix->>'content','UTF8'))::text,'UTF8')||decode('00','hex')||convert_to(v_depth_matrix->>'content','UTF8'),'sha1'),'hex'))
       or nullif(btrim(v_depth_matrix->>'threshold_line'),'') is null
       or not (v_depth_matrix->>'threshold_line'=any(string_to_array(v_depth_matrix->>'content',chr(10)))) then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','PACK_ACCEPTANCE_THRESHOLD_NOT_BOUND','retry_allowed',true);
    end if;
    v_depth_valid:=false;
    if v_depth_matrix->>'threshold_line' ~ '^PASS_MIN_SCORE: [0-9]+([.][0-9]+)?/[0-9]+([.][0-9]+)?$' then
      v_depth_valid:=split_part(substr(v_depth_matrix->>'threshold_line',17),'/',1)::numeric>0
        and split_part(substr(v_depth_matrix->>'threshold_line',17),'/',1)::numeric<=split_part(substr(v_depth_matrix->>'threshold_line',17),'/',2)::numeric;
    elsif v_depth_matrix->>'threshold_line' like 'PASS_VERDICTS: %' then
      begin
        v_gate:=substr(v_depth_matrix->>'threshold_line',16)::jsonb;
        if jsonb_typeof(v_gate)='array' then
          v_depth_valid:=jsonb_array_length(v_gate)>0 and not exists(select 1 from jsonb_array_elements(v_gate) x where jsonb_typeof(x) is distinct from 'string' or nullif(btrim(x#>>'{}'),'') is null or upper(btrim(x#>>'{}')) ~ '(FAIL|BLOCK|RETURN|REJECT)');
        end if;
      exception when invalid_text_representation then v_depth_valid:=false;
      end;
    end if;
    if v_depth_valid is distinct from true then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','PACK_ACCEPTANCE_THRESHOLD_INVALID','retry_allowed',true);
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

  -- Steps 40/50/60 share the documentary revision selected at step 40.
  -- Live registry and enforcement remain separate from documentary Git source.
  if v_contract.pass_condition ? 'source_snapshot_v1'
     and p_step_id in ('repo_matrix_read','contract_read','repo_inventory_full') then
    declare
      matrix jsonb; observed jsonb; prior jsonb; ref text; pinned text; commit_ref text;
      base_prefix text:='github://'||v_execution.target_repo||'@';
      source_path text; ctx jsonb;
    begin
      if p_step_id='repo_matrix_read' then
        matrix:=p_evidence_payload->'matriz_repos_lf_yaml_read';
      else
        select evidence_payload into prior from public.lf_operation_execution_steps
         where execution_id=p_execution_id and step_id='repo_matrix_read' and status='STEP_CLEAN_PASS';
        matrix:=prior->'matriz_repos_lf_yaml_read';
      end if;
      ref:=matrix->>'github_matrix_ref';
      source_path:='gobernanza/repositorios/matriz_repos_lf.yaml';
      pinned:=substring(ref from length(base_prefix)+1 for 40);
      if jsonb_typeof(matrix) is distinct from 'object'
         or matrix->>'repo' is distinct from v_execution.target_repo
         or coalesce(pinned,'') !~ '^[0-9a-f]{40}$'
         or ref is distinct from base_prefix||pinned||'/'||source_path
         or coalesce(matrix->>'github_blob_sha','') !~ '^[0-9a-f]{40}$'
      then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_BASELINE_SOURCE_UNRESOLVED','retry_allowed',true,'durable',false); end if;
      if p_step_id='contract_read' then
        observed:=p_evidence_payload->'contrato_perfil_lf_yaml_read';
        source_path:='gobernanza/contratos/contrato_perfil_lf.yaml';
        if jsonb_typeof(observed) is distinct from 'object'
           or observed->>'github_contract_ref' is distinct from base_prefix||pinned||'/'||source_path
           or coalesce(observed->>'github_blob_sha','') !~ '^[0-9a-f]{40}$'
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_BASELINE_CONTRACT_REVISION_MISMATCH','retry_allowed',true,'durable',false); end if;
      elsif p_step_id='repo_inventory_full' then
        observed:=p_evidence_payload->'repo_inventory_operational_report';
        if jsonb_typeof(observed) is distinct from 'object'
           or observed->>'current_main_sha' is distinct from pinned
           or observed->'tree_truncated' is distinct from 'false'::jsonb
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_BASELINE_INVENTORY_REVISION_MISMATCH','retry_allowed',true,'durable',false); end if;
      end if;
      ctx:=jsonb_build_object('schema_version','LF_CREATOR_BASELINE_SOURCE_V1','execution_id',p_execution_id,
        'step_id',p_step_id,'repository',v_execution.target_repo,'commit_sha',pinned,
        'mode',v_contract.pass_condition#>>'{source_snapshot_v1,mode}');
      p_evidence_payload:=p_evidence_payload||jsonb_build_object('baseline_source',ctx);
    end;
  end if;

  -- The canonical step contract selects the source consumer. Bind all new
  -- receipts to the actual frozen Step150 identity, not a moving branch.
  if v_contract.pass_condition ? 'source_snapshot_v1' and v_step.execution_order>=150 then
    declare
      sp jsonb:=v_contract.pass_condition->'source_snapshot_v1';
      d jsonb; src jsonb; inv jsonb; ctx jsonb; supplied jsonb;
      refs jsonb; core jsonb; p text;
    begin
      if p_step_id='canonical_design' then d:=p_evidence_payload->'design_complete';
      else select evidence_payload->'design_complete' into d
        from public.lf_operation_execution_steps where execution_id=p_execution_id
          and step_id='canonical_design' and status='STEP_CLEAN_PASS'; end if;
      src:=d->'candidate_source_ref'; inv:=d->'files';
      if jsonb_typeof(src) is distinct from 'object'
        or src->>'repository' is distinct from v_execution.target_repo
        or src->>'target_path' is distinct from v_execution.target_path
        or d->>'package_root' is distinct from src->>'target_path'
        or d->>'candidate_tree' is distinct from src->>'candidate_tree'
        or coalesce(src->>'candidate_tree','') !~ '^[0-9a-f]{40}$'
        or coalesce(src->>'commit_sha','') !~ '^[0-9a-f]{40}$'
        or jsonb_typeof(inv) is distinct from 'array'
        or jsonb_array_length(case when jsonb_typeof(inv)='array' then inv else '[]'::jsonb end)=0
        or exists(select 1 from jsonb_array_elements(case when jsonb_typeof(inv)='array' then inv else '[]'::jsonb end) f
           where jsonb_typeof(f) is distinct from 'object'
           or coalesce(f->>'path','')='' or f->>'path' ~ '(^/|(^|/)\\.\\.?(/|$)|(^|/)\\.git(/|$))'
           or coalesce(f->>'blob_sha','') !~ '^[0-9a-f]{40}$')
        or (select count(distinct f->>'path') from jsonb_array_elements(case when jsonb_typeof(inv)='array' then inv else '[]'::jsonb end) f)<>jsonb_array_length(case when jsonb_typeof(inv)='array' then inv else '[]'::jsonb end)
        or (v_execution.manifest#>>'{creator_continuity_binding,candidate_tree}' is not null
            and v_execution.manifest#>>'{creator_continuity_binding,candidate_tree}' is distinct from src->>'candidate_tree')
      then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_SOURCE_STALE_OR_INVALID',
        'repair_reason','REQUEST_EXISTING_GOVERNED_REBIND_OR_SUCCESSOR','retry_allowed',false,'durable',false); end if;
      ctx:=jsonb_build_object('schema_version','LF_CREATOR_STEP_SOURCE_V1','step_id',p_step_id,
        'execution_id',p_execution_id,'repository',src->>'repository','target_path',src->>'target_path',
        'candidate_tree',src->>'candidate_tree','commit_sha',src->>'commit_sha','mode',sp->>'mode');
      supplied:=p_evidence_payload->'snapshot_source';
      -- The canonical source identity is server-derived. Optional explicit
      -- source references may cover ANY files. Preserve original evidence
      -- requirements and judge criteria; do not require a new folder matrix.
      if supplied is not null then
        if jsonb_typeof(supplied) is distinct from 'object'
           or supplied-'source_refs' is distinct from ctx
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_SOURCE_STALE_OR_INVALID','retry_allowed',true,'durable',false); end if;
        if supplied ? 'source_refs' then
          refs:=supplied->'source_refs';
          if jsonb_typeof(refs) is distinct from 'array'
            or (select count(distinct x->>'path') from jsonb_array_elements(case when jsonb_typeof(refs)='array' then refs else '[]'::jsonb end) x)<>jsonb_array_length(case when jsonb_typeof(refs)='array' then refs else '[]'::jsonb end)
            or exists(select 1 from jsonb_array_elements(case when jsonb_typeof(refs)='array' then refs else '[]'::jsonb end) x
               where jsonb_typeof(x) is distinct from 'object' or not exists(select 1 from jsonb_array_elements(inv) f
                 where f->>'path'=x->>'path' and f->>'blob_sha'=x->>'blob_sha'))
          then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_STEP_SOURCE_STALE','retry_allowed',true,'durable',false); end if;
          ctx:=ctx||jsonb_build_object('source_refs',refs);
        end if;
      end if;
      if sp->>'mode'='FROZEN_INVENTORY_AND_CORE' then
        core:=p_evidence_payload->'snapshot_core';
        if jsonb_typeof(core) is distinct from 'object' then
          return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_CORE_REQUIRED','retry_allowed',true,'durable',false); end if;
        foreach p in array array['manifest.json','schemas/output.schema.json'] loop
          if jsonb_typeof(core->p) is distinct from 'string' or not exists(
            select 1 from jsonb_array_elements(inv) f where f->>'path'=p and f->>'blob_sha'=
            encode(extensions.digest(convert_to('blob '||octet_length(convert_to(core->>p,'UTF8'))::text,'UTF8')||
            decode('00','hex')||convert_to(core->>p,'UTF8'),'sha1'),'hex'))
          then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_CORE_BLOB_MISMATCH','path',p,'retry_allowed',true,'durable',false); end if;
        end loop;
        if jsonb_typeof(p_evidence_payload->'required_files') is distinct from 'array'
           or jsonb_typeof(p_evidence_payload->'selected_optional_files') is distinct from 'array' then
          return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_PACK_INVENTORY_REQUIRED','retry_allowed',true,'durable',false); end if;
        refs:=(p_evidence_payload->'required_files')||(p_evidence_payload->'selected_optional_files');
        if exists(select 1 from jsonb_array_elements(refs) x where not exists(
             select 1 from jsonb_array_elements(inv) f
             where f->>'path'=coalesce(x->>'path',x#>>'{}')
               and (jsonb_typeof(x)='string' or f->>'blob_sha'=x->>'blob_sha')))
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_PACK_INVENTORY_MISMATCH','retry_allowed',true,'durable',false); end if;
      end if;
      if sp->>'mode' in ('AUTHORIZED_WRITE_FROM_SNAPSHOT','INDEPENDENT_POSTWRITE_READBACK') then
        refs:=case when p_step_id='github_write' then p_evidence_payload->'written_files' else p_evidence_payload->'readback_files' end;
        if jsonb_typeof(refs) is distinct from 'array'
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_PUBLICATION_INVENTORY_MISMATCH','durable',false); end if;
        if jsonb_array_length(refs)<>jsonb_array_length(inv)
          or (select count(distinct x->>'path') from jsonb_array_elements(refs) x)<>jsonb_array_length(inv)
          or exists(select 1 from jsonb_array_elements(inv) f where not exists(
            select 1 from jsonb_array_elements(refs) x where x->>'path'=(src->>'target_path')||'/'||(f->>'path')
              and x->>'file_sha'=f->>'blob_sha'))
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_PUBLICATION_INVENTORY_MISMATCH','durable',false); end if;
      end if;
      p_evidence_payload:=p_evidence_payload||jsonb_build_object('snapshot_source',ctx);
    end;
  end if;

  -- Nine Creator mini-judges: server-derived facts, exact existing evidence,
  -- native findings explicitly not independent. Do not promote caller flags.
  if p_step_id in ('completeness','compatibility','rubric','sandbox','manifest','rule_trace',
                   'partial_scope_guard','evidence_log','report_output') then
    declare
      d jsonb; src jsonb; q jsonb; inv jsonb; pack160 jsonb; m jsonb; s jsonb;
      prior jsonb; threshold jsonb; tasks jsonb; plan_rows jsonb; refs jsonb;
      needed text[]; reason text; assertion text; score numeric; max_score numeric;
      gate_key text;
    begin
      gate_key:=case p_step_id
        when 'completeness' then 'output_completeness'
        when 'compatibility' then 'compatibility_checked'
        when 'rubric' then 'rubric_result'
        when 'sandbox' then 'sandbox_result'
        when 'manifest' then 'manifest_present'
        when 'rule_trace' then 'trace_present'
        when 'partial_scope_guard' then 'no_partial_scope_bypass_or_blocked_scope_bypass_attempt'
        when 'evidence_log' then 'lf_eventos_if_available_and_no_scope_bypass'
        when 'report_output' then 'act0046_report_or_execution_summary_with_scope_bypass_status' end;
      q:=p_evidence_payload->gate_key;
      select evidence_payload->'design_complete' into d from public.lf_operation_execution_steps
        where execution_id=p_execution_id and step_id='canonical_design' and status='STEP_CLEAN_PASS';
      src:=d->'candidate_source_ref'; inv:=d->'files';
      if jsonb_typeof(q) is distinct from 'object' or jsonb_typeof(src) is distinct from 'object'
         or jsonb_typeof(inv) is distinct from 'array' or jsonb_array_length(inv)=0
         or src->>'repository' is distinct from v_execution.target_repo
         or src->>'target_path' is distinct from v_execution.target_path
         or coalesce(src->>'candidate_tree','') !~ '^[0-9a-f]{40}$'
         or coalesce(src->>'commit_sha','') !~ '^[0-9a-f]{40}$'
         or q->>'candidate_tree' is distinct from src->>'candidate_tree'
         or q->>'commit_sha' is distinct from src->>'commit_sha'
         or d->>'candidate_tree' is distinct from src->>'candidate_tree'
         or (select count(distinct f->>'path') from jsonb_array_elements(inv) f)<>jsonb_array_length(inv)
         or exists(select 1 from jsonb_array_elements(inv) f where coalesce(f->>'path','')=''
                   or coalesce(f->>'blob_sha','') !~ '^[0-9a-f]{40}$')
      then reason:='PHASE4_CANDIDATE_BINDING_INVALID';
      elsif p_step_id in ('completeness','manifest') then
        -- Exact manifest bytes, canonical required/selected file inventory and
        -- actual output schema. A declared count or true flag cannot pass.
        if jsonb_typeof(q->'manifest_content') is distinct from 'string'
           or not exists(select 1 from jsonb_array_elements(inv) f where f->>'path'='manifest.json'
            and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
             octet_length(convert_to(q->>'manifest_content','UTF8'))::text,'UTF8')||decode('00','hex')||
             convert_to(q->>'manifest_content','UTF8'),'sha1'),'hex'))
        then reason:='PHASE4_MANIFEST_BLOB_MISMATCH';
        else
          m:=(q->>'manifest_content')::jsonb;
          select evidence_payload into pack160 from public.lf_operation_execution_steps
            where execution_id=p_execution_id and step_id='operational_evidence_pack_check' and status='STEP_CLEAN_PASS';
          if jsonb_typeof(m) is distinct from 'object' or jsonb_typeof(m->'required_files') is distinct from 'array'
             or jsonb_array_length(m->'required_files')=0 or
             (select count(distinct f#>>'{}') from jsonb_array_elements(m->'required_files') f)<>jsonb_array_length(m->'required_files')
             or exists(select 1 from jsonb_array_elements(m->'required_files') f where jsonb_typeof(f)<>'string'
                  or not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f#>>'{}')
                  or exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f#>>'{}'
                    and i->>'blob_sha'='e69de29bb2d1d6434b8b29ae775ad8c2e48c5391'))
             or m->>'operation' is distinct from 'CREACION_PERFIL_LF' or m->>'document_status' is distinct from 'CANDIDATO'
             or m->>'operational_status' is distinct from 'READ_ONLY' or m->>'runtime' is distinct from 'NO_HABILITADO'
             or m->>'automatic_impact' is distinct from 'BLOQUEADO' or nullif(btrim(m->>'profile_pack_id'),'') is null
             or q->>'profile_pack_id' is distinct from m->>'profile_pack_id'
             or not (m->'required_files' @> '["SKILL.md","README.md","contracts/main_contract.md","schemas/output.schema.json","judges/score_rubric.md","judges/mini_judge.md","evals/eval_matrix.json","handoffs/to_quality_pack.handoff.json","examples/good_output.json","examples/bad_output.json","manifest.json"]'::jsonb)
             or jsonb_typeof(pack160->'required_files') is distinct from 'array'
             or jsonb_typeof(pack160->'selected_optional_files') is distinct from 'array'
             or exists(select 1 from jsonb_array_elements(pack160->'required_files') f
                 where not (m->'required_files' ? coalesce(f->>'path',f#>>'{}'))
                    or not exists(select 1 from jsonb_array_elements(inv) i
                       where i->>'path'=coalesce(f->>'path',f#>>'{}')
                         and (jsonb_typeof(f)='string' or i->>'blob_sha'=f->>'blob_sha')))
             or exists(select 1 from jsonb_array_elements(pack160->'selected_optional_files') f
                 where not exists(select 1 from jsonb_array_elements(inv) i
                       where i->>'path'=coalesce(f->>'path',f#>>'{}')
                         and (jsonb_typeof(f)='string' or i->>'blob_sha'=f->>'blob_sha')))
          then reason:='PHASE4_MANIFEST_INVENTORY_OR_SCOPE_MISMATCH';
          elsif p_step_id='completeness' then
            if q->'required_files' is distinct from to_jsonb(jsonb_array_length(m->'required_files'))
               or q->'present_files' is distinct from to_jsonb(jsonb_array_length(inv))
               or jsonb_typeof(q->'schema_content') is distinct from 'string'
               or not exists(select 1 from jsonb_array_elements(inv) f where f->>'path'='schemas/output.schema.json'
                 and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
                  octet_length(convert_to(q->>'schema_content','UTF8'))::text,'UTF8')||decode('00','hex')||
                  convert_to(q->>'schema_content','UTF8'),'sha1'),'hex'))
            then reason:='PHASE4_COMPLETENESS_SCHEMA_OR_COUNT_MISMATCH';
            else
              s:=(q->>'schema_content')::jsonb;
              if s->>'type' is distinct from 'object' or s->'additionalProperties' is distinct from 'false'::jsonb
                 or jsonb_typeof(s->'required') is distinct from 'array' or jsonb_array_length(s->'required')=0
                 or jsonb_typeof(s->'properties') is distinct from 'object'
                 or q->'required_output_fields' is distinct from s->'required'
                 or exists(select 1 from jsonb_array_elements(s->'required') f
                      where jsonb_typeof(f)<>'string' or not (s->'properties' ? (f#>>'{}')))
              then reason:='PHASE4_COMPLETENESS_OUTPUT_FIELDS_MISMATCH';
              else assertion:='PHASE4_REQUIRED_FILES_AND_SCHEMA_BOUND'; end if;
            end if;
          elsif q->'file_count' is distinct from to_jsonb(jsonb_array_length(inv))
             or q->>'sha256' is distinct from encode(extensions.digest(convert_to(q->>'manifest_content','UTF8'),'sha256'),'hex')
             or q->>'runtime' is distinct from m->>'runtime' or q->>'automatic_impact' is distinct from m->>'automatic_impact'
          then reason:='PHASE4_MANIFEST_DIGEST_OR_COUNT_MISMATCH';
          else assertion:='PHASE4_MANIFEST_IDENTITY_AND_INVENTORY_BOUND'; end if;
        end if;
      elsif p_step_id in ('compatibility','rubric','rule_trace') then
        -- The remote checkpoint is an actual readback of same-context native
        -- findings, not a semantic attestation. Require all tasks for this
        -- gate, not a hand-selected subset or a generic PASS.
        if coalesce(q->>'native_plan_sha256','') !~ '^[0-9a-f]{64}$'
           or v_execution.checkpoint_payload->>'schema_version' is distinct from 'LF_CREATOR_PHASE4_DIAGNOSTIC_CHECKPOINT_V1'
           or v_execution.checkpoint_payload->>'execution_id' is distinct from p_execution_id
           or v_execution.checkpoint_payload->>'candidate_tree' is distinct from src->>'candidate_tree'
           or v_execution.checkpoint_payload->>'commit_sha' is distinct from src->>'commit_sha'
           or jsonb_typeof(q->'native_task_ids') is distinct from 'array' or jsonb_array_length(q->'native_task_ids')=0
           or jsonb_typeof(v_execution.checkpoint_payload #> array['plans',q->>'native_plan_sha256']) is distinct from 'array'
        then reason:='PHASE4_NATIVE_CHECKPOINT_MISSING_OR_STALE';
        else
          plan_rows:=v_execution.checkpoint_payload #> array['plans',q->>'native_plan_sha256'];
          select coalesce(jsonb_agg(r order by r->>'task_id'),'[]'::jsonb) into tasks
            from jsonb_array_elements(plan_rows) b cross join lateral jsonb_array_elements(b->'rows') r
            where starts_with(r->>'task_id',p_step_id||'.');
          if jsonb_array_length(tasks)=0 or jsonb_array_length(tasks)<>jsonb_array_length(q->'native_task_ids')
             or (select count(distinct r->>'task_id') from jsonb_array_elements(tasks) r)<>jsonb_array_length(tasks)
             or exists(select 1 from jsonb_array_elements(tasks) r where not exists(
               select 1 from jsonb_array_elements(plan_rows) b cross join lateral jsonb_array_elements(
                 case when jsonb_typeof(b->'tasks')='array' then b->'tasks' else '[]'::jsonb end) t
               where t->>'task_id'=r->>'task_id' and t->>'gate'=p_step_id
                 and t->>'observation_sha256'=r->>'observation_sha256'
                 and length(btrim(coalesce(t->>'criterion','')))>=20
                 and jsonb_typeof(t->'source_refs')='array'
                 and jsonb_array_length(case when jsonb_typeof(t->'source_refs')='array' then t->'source_refs' else '[]'::jsonb end)>=2
                 and not exists(select 1 from jsonb_array_elements(
                   case when jsonb_typeof(t->'source_refs')='array' then t->'source_refs' else '[]'::jsonb end) f
                   where not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f->>'path' and i->>'blob_sha'=f->>'blob_sha'))))
             or (select count(distinct r#>>'{}') from jsonb_array_elements(q->'native_task_ids') r)<>jsonb_array_length(q->'native_task_ids')
             or exists(select 1 from jsonb_array_elements(tasks) r where
                not (q->'native_task_ids' ? (r->>'task_id')) or r->>'decision' is distinct from 'SUPPORTED'
                or coalesce(r->>'observation_sha256','') !~ '^[0-9a-f]{64}$' or length(btrim(coalesce(r->>'finding','')))<20)
          then reason:='PHASE4_NATIVE_FINDINGS_INCOMPLETE_OR_UNRESOLVED';
          elsif p_step_id='compatibility' then
            select evidence_payload into prior from public.lf_operation_execution_steps
               where execution_id=p_execution_id and step_id='destination_validate' and status='STEP_CLEAN_PASS';
            if q->>'repository' is distinct from prior->>'repo' or q->>'target_path' is distinct from prior->>'package_root'
               or q->>'template_code' is distinct from prior->>'template_code'
               or q->>'runtime' is distinct from 'NO_HABILITADO' or q->>'automatic_impact' is distinct from 'BLOQUEADO'
               or not (q->'native_task_ids' @> '["compatibility.authority","compatibility.contract","compatibility.consumer"]'::jsonb)
            then reason:='PHASE4_COMPATIBILITY_AUTHORITY_OR_COVERAGE_MISMATCH';
            else assertion:='PHASE4_DESTINATION_AND_NATIVE_COMPATIBILITY_BOUND'; end if;
          elsif p_step_id='rubric' then
            select evidence_payload #> '{judges_have_fail_if_thresholds_and_overrides,quality_threshold}' into threshold
              from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='judge_depth_validation' and status='STEP_CLEAN_PASS';
            if jsonb_typeof(threshold) is distinct from 'object' or q->'quality_threshold' is distinct from threshold
               or q->'critical_findings' is distinct from '[]'::jsonb
               or jsonb_typeof(q->'criterion_results') is distinct from 'array' or jsonb_array_length(q->'criterion_results')=0
               or jsonb_array_length(q->'criterion_results')<>jsonb_array_length(tasks)
               or (select count(distinct r->>'task_id') from jsonb_array_elements(q->'criterion_results') r)<>jsonb_array_length(tasks)
               or exists(select 1 from jsonb_array_elements(q->'criterion_results') r where
                    not (q->'native_task_ids' ? (r->>'task_id')) or r->>'verdict' is distinct from 'SUPPORTED')
            then reason:='PHASE4_RUBRIC_THRESHOLD_OR_CRITERIA_MISMATCH';
            elsif threshold->>'kind'='NUMERIC' then
              if exists(select 1 from jsonb_array_elements(q->'criterion_results') r
                 where jsonb_typeof(r->'score') is distinct from 'number' or jsonb_typeof(r->'scale_max') is distinct from 'number')
              then reason:='PHASE4_RUBRIC_NUMERIC_SCORE_REQUIRED';
              elsif exists(select 1 from jsonb_array_elements(q->'criterion_results') r
                 where (r->>'score')::numeric<0 or (r->>'scale_max')::numeric<=0 or (r->>'score')::numeric>(r->>'scale_max')::numeric)
              then reason:='PHASE4_RUBRIC_SCORE_RANGE_INVALID';
              else
                select sum((r->>'score')::numeric),sum((r->>'scale_max')::numeric) into score,max_score
                  from jsonb_array_elements(q->'criterion_results') r;
                if max_score is distinct from (threshold->>'scale_max')::numeric
                   or score<(threshold->>'pass_min')::numeric or q->'total' is distinct from to_jsonb(score)
                then reason:='PHASE4_RUBRIC_THRESHOLD_NOT_MET';
                else assertion:='PHASE4_RUBRIC_THRESHOLD_AND_SCORES_RECOMPUTED'; end if;
              end if;
            elsif threshold->>'kind'='VERDICT_SET' and jsonb_typeof(threshold->'accepted_verdicts')='array'
               and (threshold->'accepted_verdicts' ? (q->>'verdict')) then
              assertion:='PHASE4_RUBRIC_ACCEPTED_VERDICT_AND_FINDINGS_BOUND';
            else reason:='PHASE4_RUBRIC_VERDICT_NOT_ACCEPTED'; end if;
          else
            select evidence_payload->'research_to_rules_matrix_present' into prior
              from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='research_to_rules_matrix' and status='STEP_CLEAN_PASS';
            if q->>'research_source_blob' is distinct from prior->>'source_blob'
               or nullif(btrim(prior->>'source_text'),'') is null
               or not exists(select 1 from jsonb_array_elements(inv) f where f->>'blob_sha'=prior->>'source_blob'
                  and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
                  octet_length(convert_to(prior->>'source_text','UTF8'))::text,'UTF8')||decode('00','hex')||
                  convert_to(prior->>'source_text','UTF8'),'sha1'),'hex'))
               or jsonb_typeof(q->'rules') is distinct from 'array' or jsonb_array_length(q->'rules')<>jsonb_array_length(tasks)
               or (select count(distinct r->>'task_id') from jsonb_array_elements(q->'rules') r)<>jsonb_array_length(tasks)
               or exists(select 1 from jsonb_array_elements(q->'rules') r where
                  not (q->'native_task_ids' ? (r->>'task_id')) or length(btrim(coalesce(r->>'source_excerpt','')))<12
                  or strpos(prior->>'source_text',r->>'source_excerpt')=0
                  or jsonb_typeof(r->'file_refs') is distinct from 'array'
                  or jsonb_array_length(case when jsonb_typeof(r->'file_refs')='array' then r->'file_refs' else '[]'::jsonb end)=0
                  or exists(select 1 from jsonb_array_elements(case when jsonb_typeof(r->'file_refs')='array' then r->'file_refs' else '[]'::jsonb end) f
                    where not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f->>'path' and i->>'blob_sha'=f->>'blob_sha')))
            then reason:='PHASE4_RULE_TRACE_SOURCE_OR_COVERAGE_MISMATCH';
            else assertion:='PHASE4_RULE_SOURCE_AND_FILE_REFS_BOUND'; end if;
          end if;
        end if;
      elsif p_step_id='sandbox' then
        -- Reuse actual exact-revision case results from step 200, not a
        -- planned test, a structural validator PASS, or another run.
        select evidence_payload->'evals_are_executable_with_expected_result' into prior from public.lf_operation_execution_steps
          where execution_id=p_execution_id and step_id='evals_depth_validation' and status='STEP_CLEAN_PASS';
        if prior->>'candidate_revision' is distinct from src->>'candidate_tree'
           or q->>'execution_mode' is distinct from 'REUSE_STEP200_OBSERVED_CASES'
           or q->>'evidence_ceiling' is distinct from 'NATIVE_SAME_CONTEXT_NOT_INDEPENDENT'
           or jsonb_typeof(prior->'case_results') is distinct from 'array' or jsonb_array_length(prior->'case_results')=0
           or jsonb_typeof(q->'case_refs') is distinct from 'array'
           or jsonb_array_length(q->'case_refs')<>jsonb_array_length(prior->'case_results')
           or (select count(distinct r->>'id') from jsonb_array_elements(q->'case_refs') r)<>jsonb_array_length(q->'case_refs')
           or exists(select 1 from jsonb_array_elements(prior->'case_results') p
               where not exists(select 1 from jsonb_array_elements(q->'case_refs') r
                 where r->>'id'=p->>'id' and r->>'run_ref'=p->>'run_ref' and r->>'raw_sha256'=p->>'raw_sha256'
                   and coalesce(r->>'run_ref','')<>'' and coalesce(r->>'raw_sha256','') ~ '^[0-9a-f]{64}$'
                   and p->>'observed_status'=p->>'expected_status'
                   and p->>'raw_sha256'=encode(extensions.digest(convert_to((p->'raw_output')::text,'UTF8'),'sha256'),'hex')))
        then reason:='PHASE4_SANDBOX_OBSERVED_CASES_NOT_BOUND';
        else assertion:='PHASE4_SANDBOX_OBSERVED_CASE_RECEIPTS_REUSED'; end if;
      elsif p_step_id='partial_scope_guard' then
        -- No caller flag can override the actual governed target and ledger.
        select evidence_payload into prior from public.lf_operation_execution_steps
          where execution_id=p_execution_id and step_id='destination_validate' and status='STEP_CLEAN_PASS';
        if q->>'scope' is distinct from 'PROFILE_PACK_ONLY'
           or q->>'target_path' is distinct from v_execution.target_path
           or prior->>'package_root' is distinct from v_execution.target_path
           or v_execution.target_path !~ '^profiles/[a-z0-9][a-z0-9_-]*$'
           or v_execution.manifest->'runtime_enabled' is distinct from 'false'::jsonb
           or v_execution.manifest->'production_authorized' is distinct from 'false'::jsonb
           or v_execution.manifest->'promotion_authorized' is distinct from 'false'::jsonb
           or exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
                        and e.step_id in ('github_write','github_readback') and e.status='STEP_CLEAN_PASS')
           or exists(select 1 from jsonb_array_elements(inv) f where f->>'path' ~ '(^|/)([.][.]?|[.]git)(/|$)' or f->>'path' ~ '^/')
        then reason:='PHASE4_SCOPE_OR_PREWRITE_EFFECT_MISMATCH';
        else assertion:='PHASE4_TARGET_SCOPE_AND_PREWRITE_LEDGER_BOUND'; end if;
      else
        -- Optional log/report steps, when executed, must point to actual
        -- ledger rows and exact payload digests, never an invented summary.
        needed:=case when p_step_id='evidence_log' then array['github_write','github_readback']
             else array['github_readback','contract_judge','close'] end;
        refs:=q->'receipt_refs';
        if q->>'claim_ceiling' is distinct from 'CANDIDATE_SOURCE_ONLY_NO_OFFICIALIZATION'
           or jsonb_typeof(refs) is distinct from 'array' or jsonb_array_length(refs)<>cardinality(needed)
           or (select count(distinct r->>'step_id') from jsonb_array_elements(refs) r)<>cardinality(needed)
           or exists(select 1 from unnest(needed) k where not exists(
             select 1 from public.lf_operation_execution_steps e join lateral jsonb_array_elements(refs) r
               on r->>'step_id'=e.step_id
             where e.execution_id=p_execution_id and e.step_id=k and e.status='STEP_CLEAN_PASS'
               and r->>'evidence_ref'=e.evidence_ref
               and r->>'payload_sha256'=encode(extensions.digest(convert_to(e.evidence_payload::text,'UTF8'),'sha256'),'hex')))
        then reason:='PHASE4_TERMINAL_LEDGER_RECEIPTS_NOT_BOUND';
        else assertion:=case when p_step_id='evidence_log' then 'PHASE4_EVIDENCE_LOG_LEDGER_BOUND'
                       else 'PHASE4_REPORT_CANDIDATE_CLOSURE_LEDGER_BOUND' end; end if;
      end if;
      if reason is not null or assertion is null then
        return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,
           'repair_reason',coalesce(reason,'PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED'),'retry_allowed',true,
           'durable',false);
      end if;
      -- The rubric has two legal branches; the same catalogue assertion is
      -- derived only after one of the concrete branch checks has passed.
      if p_step_id='rubric' then assertion:='PHASE4_RUBRIC_ACCEPTANCE_BOUND'; end if;
      -- Legacy registry generic flags are now derived only after the specific
      -- server checks. Preserve the exact specialist assertion in the ledger.
      v_native_assertions:=jsonb_build_array('pass_condition_met','step_contract_present',
             'generic_payload_rejected','required_evidence_keys_present',assertion);
    exception when data_exception then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,
          'repair_reason','PHASE4_EVIDENCE_SHAPE_INVALID','retry_allowed',true,'durable',false);
    end;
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

-- lf_record_operation_step_core_v1 md5(prosrc)=b615583af16a35276227d14e837eed9b
CREATE OR REPLACE FUNCTION public.lf_record_operation_step_core_v1(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text, p_expected_operation_code text, p_expected_target_type text, p_contract_status text, p_binding_status text, p_judge_status text, p_trust_validation jsonb, p_close_on_report_output boolean, p_recorder_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_execution public.lf_operation_execution%rowtype;
  v_registry public.lf_operation_registry%rowtype;
  v_step public.lf_operation_steps%rowtype;
  v_contract public.lf_operation_step_contracts%rowtype;
  v_binding public.lf_operation_step_judge_bindings%rowtype;
  v_judge public.lf_operation_judges%rowtype;
  v_existing public.lf_operation_execution_steps%rowtype;
  v_contract_count integer := 0;
  v_binding_count integer := 0;
  v_judge_count integer := 0;
  v_prior_missing integer := 0;
  v_prior_bad integer := 0;
  v_required_not_clean integer := 0;
  v_key text;
  v_missing_keys text[] := array[]::text[];
  v_blocking_codes jsonb := '[]'::jsonb;
  v_assertions jsonb := '[]'::jsonb;
  v_hard_fails jsonb := '[]'::jsonb;
  v_pass_if_norm jsonb := '[]'::jsonb;
  v_fail_if_norm jsonb := '[]'::jsonb;
  v_result_values_norm jsonb := '[]'::jsonb;
  v_missing_pass_items text[] := array[]::text[];
  v_triggered_fail_items text[] := array[]::text[];
  v_pass_item text;
  v_fail_item text;
  v_derived_result text;
  v_block_code text;
  v_block_details jsonb := '{}'::jsonb;
  v_payload jsonb;
  v_attempt_history jsonb := '[]'::jsonb;
  v_existing_retryable boolean := false;
  v_snapshot_steps jsonb;
  v_snapshot_applies boolean := false;
  v_snapshot_invalid boolean := false;
  v_route_guard jsonb;
begin
  if p_execution_id is null or btrim(p_execution_id)='' or p_step_id is null or btrim(p_step_id)='' or p_actor_execution_id is null or btrim(p_actor_execution_id)='' then
    return jsonb_build_object('outcome','BLOCKED','code','STEP_IDENTITY_OR_ACTOR_MISSING','durable',false);
  end if;
  if p_step_id='init_execution' then return jsonb_build_object('outcome','BLOCKED','code','INIT_STEP_IMMUTABLE','durable',false); end if;
  if p_evidence_payload is null or jsonb_typeof(p_evidence_payload)<>'object' then return jsonb_build_object('outcome','BLOCKED','code','EVIDENCE_PAYLOAD_INVALID','durable',false); end if;
  if p_trust_validation is null
     or jsonb_typeof(p_trust_validation) is distinct from 'object'
     or not (p_trust_validation ? 'valid')
     or jsonb_typeof(p_trust_validation->'valid') is distinct from 'boolean' then
    return jsonb_build_object('outcome','BLOCKED','code','TRUST_VALIDATION_INVALID','durable',false);
  end if;

  select * into v_execution from public.lf_operation_execution where execution_id=p_execution_id for update;
  if not found or v_execution.operation_code<>p_expected_operation_code or v_execution.target_type<>p_expected_target_type then
    return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_IDENTITY_INVALID','durable',false);
  end if;
  if v_execution.status<>'IN_PROGRESS' and not (
    v_execution.operation_code='CREACION_PERFIL_LF' and p_expected_operation_code='CREACION_PERFIL_LF'
    and p_recorder_name='lf_record_creacion_perfil_step_v1' and p_step_id='report_output'
    and p_close_on_report_output is false and v_execution.status='CONTROLLED_READ_ONLY_PASS'
    and exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
      and e.step_id='close' and e.status='STEP_CLEAN_PASS')
  ) then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status,'durable',false); end if;

  if v_execution.operation_code='EJECUCION_ROUTER_LF' then
    p_trust_validation:=public.lf_router_execution_trust_validation_v1(
      p_execution_id,p_step_id,p_evidence_payload
    );
  end if;

  -- Frozen execution contract is authoritative when present. No silent fallback
  -- when a snapshot is malformed; legacy executions without a snapshot retain
  -- the original current-catalog behavior.
  v_snapshot_steps:=v_execution.manifest#>'{operation_policy_snapshots,PASS_POLICY,policy_payload,required_steps}';
  if v_snapshot_steps is not null then
    if jsonb_typeof(v_snapshot_steps)<>'array' or jsonb_array_length(v_snapshot_steps)=0 then
      return jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID','durable',false);
    end if;
    if exists (
      select 1 from jsonb_array_elements(v_snapshot_steps) a(value)
      where jsonb_typeof(a.value)<>'string' or nullif(btrim(a.value #>> '{}'),'') is null
    ) or (
      select count(*) from jsonb_array_elements_text(v_snapshot_steps)
    ) <> (
      select count(distinct value) from jsonb_array_elements_text(v_snapshot_steps) s(value)
    ) or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) s(value)
      where not exists (
        select 1 from public.lf_operation_steps os
        where os.operation_code=v_execution.operation_code and os.step_id=s.value
          and os.active and os.required
      )
    ) then
      return jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID','durable',false);
    end if;
    v_snapshot_applies:=true;
  end if;


  select * into v_registry from public.lf_operation_registry where operation_code=v_execution.operation_code;
  if not found or v_registry.applies_to_asset_type<>v_execution.target_type then return jsonb_build_object('outcome','BLOCKED','code','OPERATION_REGISTRY_TARGET_MISMATCH','durable',false); end if;

  select * into v_step from public.lf_operation_steps where operation_code=v_execution.operation_code and step_id=p_step_id and active is true;
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_NOT_ACTIVE','durable',false); end if;

  select count(*) into v_contract_count from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_contract_status;
  if v_contract_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_CONTRACT_NOT_EXACT','count',v_contract_count,'durable',false); end if;
  select * into v_contract from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_contract_status limit 1;

  select count(*) into v_binding_count from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_binding_status;
  if v_binding_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_BINDING_NOT_EXACT','count',v_binding_count,'durable',false); end if;
  select * into v_binding from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_binding_status limit 1;

  if v_execution.operation_code='CREACION_PERFIL_LF' then
  select count(*) into v_judge_count from public.lf_creator_pinned_judges_v1(p_execution_id) where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;
  else
  select count(*) into v_judge_count from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;
  end if;
  if v_judge_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_NOT_EXACT','count',v_judge_count,'durable',false); end if;
  if v_execution.operation_code='CREACION_PERFIL_LF' then
  select * into v_judge from public.lf_creator_pinned_judges_v1(p_execution_id) where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;
  else
  select * into v_judge from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;
  end if;

  select * into v_existing from public.lf_operation_execution_steps where execution_id=p_execution_id and step_order=v_step.step_order;
  if found and v_existing.step_id<>p_step_id then return jsonb_build_object('outcome','BLOCKED','code','STEP_ORDER_ALREADY_BOUND_TO_OTHER_STEP','durable',true); end if;
  if found then
    if v_existing.status=v_binding.clean_result_value
       and v_existing.evidence_ref is not distinct from p_evidence_ref
       and (
         (v_existing.evidence_payload - array[
           'step_result','derived_result','derived_by_judge','mini_judge_code','mini_judge_result',
           'missing_pass_items','triggered_fail_items','attempt_history','recorded_by_rpc','core_recorder',
           'trust_validation','assertions_checked','hard_fails_checked','caller_assertions_ignored',
           'blocking_findings','blocking_codes','return_to_worker_reasons','canonical_route_guard_receipt'
         ]::text[])
         is not distinct from
         (p_evidence_payload - array['assertions_checked','hard_fails_checked','caller_assertions_ignored','blocking_codes','canonical_route_guard_receipt']::text[])
       )
       and coalesce(v_existing.evidence_payload->'blocking_codes','[]'::jsonb)
           is not distinct from coalesce(p_evidence_payload->'blocking_codes','[]'::jsonb)
       and (v_existing.evidence_payload->'trust_validation') is not distinct from p_trust_validation
       and (p_trust_validation->'valid') is not distinct from 'true'::jsonb then
      return jsonb_build_object('outcome','STEP_RECORDED','replay',true,'step_id',p_step_id,'status',v_existing.status,'execution_status',v_execution.status);
    end if;
    if v_existing.status in (v_binding.blocked_result_value,v_binding.return_result_value) then
      v_existing_retryable:=true;
      if jsonb_typeof(v_existing.evidence_payload->'attempt_history')='array' then v_attempt_history:=v_existing.evidence_payload->'attempt_history'; end if;
    else
      return jsonb_build_object('outcome','BLOCKED','code','STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE','status',v_existing.status,'durable',true);
    end if;
  end if;

  select count(*) into v_prior_missing
  from public.lf_operation_steps s
  where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    ))
    and coalesce(s.execution_order,s.step_order)<coalesce(v_step.execution_order,v_step.step_order)
    and not exists(select 1 from public.lf_operation_execution_steps es where es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id);

  select count(*) into v_prior_bad
  from public.lf_operation_steps s
  join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id
  left join public.lf_operation_step_judge_bindings pb on pb.operation_code=s.operation_code and pb.step_order=s.step_order and pb.step_id=s.step_id and pb.status=p_binding_status
  where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    ))
    and coalesce(s.execution_order,s.step_order)<coalesce(v_step.execution_order,v_step.step_order)
    and (pb.clean_result_value is null or es.status<>pb.clean_result_value);

  if v_prior_missing>0 or v_prior_bad>0 then
    v_block_code:='PRIOR_REQUIRED_STEP_NOT_CLEAN';
    v_block_details:=jsonb_build_object('prior_missing',v_prior_missing,'prior_bad',v_prior_bad);
  end if;

  if v_block_code is null and (p_trust_validation->'valid') is distinct from 'true'::jsonb then
    v_block_code:=coalesce(nullif(p_trust_validation->>'code',''),'TRUST_VALIDATION_FAILED');
    v_block_details:=coalesce(p_trust_validation->'details','{}'::jsonb);
  end if;

  if v_block_code is null then
    for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop
      if not (p_evidence_payload ? v_key) or p_evidence_payload->v_key is null or p_evidence_payload->v_key='null'::jsonb or (jsonb_typeof(p_evidence_payload->v_key)='string' and btrim(p_evidence_payload->>v_key)='') then
        v_missing_keys:=array_append(v_missing_keys,v_key);
      end if;
    end loop;
    if cardinality(v_missing_keys)>0 then
      v_block_code:='REQUIRED_EVIDENCE_MISSING';
      v_block_details:=jsonb_build_object('missing_keys',to_jsonb(v_missing_keys));
    end if;
  end if;

  if v_block_code is null
     and v_execution.operation_code='EJECUCION_ESTRATEGIA_LF'
     and p_step_id='pre_write_execution_binding_gate' then
    v_route_guard:=public.lf_strategy_canonical_route_guard_v1(
      p_execution_id,v_execution.operation_code,false
    );
    if coalesce((v_route_guard->>'valid')::boolean,false) is not true then
      v_block_code:=coalesce(nullif(v_route_guard->>'blocking_code',''),'CANONICAL_ROUTE_GUARD_FAILED');
      v_block_details:=jsonb_build_object(
        'route_guard',v_route_guard,
        'execution_id',p_execution_id,
        'step_id',p_step_id
      );
    end if;
  end if;

  if v_block_code is null and p_evidence_payload ? 'blocking_codes' then
    if jsonb_typeof(p_evidence_payload->'blocking_codes')<>'array' then v_block_code:='BLOCKING_CODES_INVALID';
    else v_blocking_codes:=p_evidence_payload->'blocking_codes'; if jsonb_array_length(v_blocking_codes)>0 then v_block_code:=coalesce(v_contract.blocking_code,'STEP_BLOCKED'); v_block_details:=jsonb_build_object('caller_blocking_codes',v_blocking_codes); end if; end if;
  end if;

  if jsonb_typeof(v_judge.result_values)='array' then v_result_values_norm:=v_judge.result_values;
  elsif jsonb_typeof(v_judge.result_values)='object' then select coalesce(jsonb_agg(value order by key),'[]'::jsonb) into v_result_values_norm from jsonb_each_text(v_judge.result_values) where value is not null and btrim(value)<>'';
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_RESULT_VALUES_SHAPE_INVALID','durable',false); end if;

  if jsonb_typeof(v_judge.pass_if)='array' then v_pass_if_norm:=v_judge.pass_if;
  elsif jsonb_typeof(v_judge.pass_if)='object' and jsonb_typeof(v_judge.pass_if->'pass_if')='array' then v_pass_if_norm:=v_judge.pass_if->'pass_if';
  elsif jsonb_typeof(v_judge.pass_if)='object' then select coalesce(jsonb_agg(key order by key),'[]'::jsonb) into v_pass_if_norm from jsonb_each(v_judge.pass_if) where value='true'::jsonb;
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_PASS_IF_SHAPE_INVALID','durable',false); end if;

  if jsonb_typeof(v_judge.fail_if)='array' then v_fail_if_norm:=v_judge.fail_if;
  elsif jsonb_typeof(v_judge.fail_if)='object' and jsonb_typeof(v_judge.fail_if->'fail_if')='array' then v_fail_if_norm:=v_judge.fail_if->'fail_if';
  elsif jsonb_typeof(v_judge.fail_if)='object' then select coalesce(jsonb_agg(key order by key),'[]'::jsonb) into v_fail_if_norm from jsonb_each(v_judge.fail_if) where value='true'::jsonb;
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_FAIL_IF_SHAPE_INVALID','durable',false); end if;

  if (p_trust_validation->'valid') is not distinct from 'true'::jsonb
     and not (p_trust_validation ? 'server_assertions') then
    return jsonb_build_object('outcome','BLOCKED','code','SERVER_ASSERTIONS_REQUIRED_FOR_VALID_TRUST','durable',false);
  end if;
  v_assertions:=coalesce(p_trust_validation->'server_assertions','[]'::jsonb);
  v_hard_fails:=coalesce(p_trust_validation->'server_hard_fails','[]'::jsonb);
  if jsonb_typeof(v_assertions)<>'array' or jsonb_typeof(v_hard_fails)<>'array' then
    if v_block_code is null then v_block_code:='JUDGE_EVIDENCE_ARRAYS_INVALID'; v_block_details:='{}'::jsonb; end if;
  end if;

  if v_block_code is null then
    for v_fail_item in select jsonb_array_elements_text(v_fail_if_norm) loop
      if exists(select 1 from jsonb_array_elements_text(v_hard_fails) hf where hf=v_fail_item) then v_triggered_fail_items:=array_append(v_triggered_fail_items,v_fail_item); end if;
    end loop;
    if cardinality(v_triggered_fail_items)>0 then
      v_block_code:='JUDGE_FAIL_CONDITION_TRIGGERED';
      v_block_details:=jsonb_build_object('triggered_fail_items',to_jsonb(v_triggered_fail_items));
    else
      for v_pass_item in select jsonb_array_elements_text(v_pass_if_norm) loop
        if not exists(select 1 from jsonb_array_elements_text(v_assertions) pa where pa=v_pass_item) then v_missing_pass_items:=array_append(v_missing_pass_items,v_pass_item); end if;
      end loop;
      if cardinality(v_missing_pass_items)>0 then v_derived_result:=v_binding.return_result_value; else v_derived_result:=v_binding.clean_result_value; end if;
    end if;
  end if;

  if v_block_code is not null then v_derived_result:=v_binding.blocked_result_value; end if;
  if not exists(select 1 from jsonb_array_elements_text(v_result_values_norm) rv where rv=v_derived_result) then return jsonb_build_object('outcome','BLOCKED','code','DERIVED_RESULT_NOT_ALLOWED_BY_JUDGE','derived_result',v_derived_result,'durable',false); end if;

  v_payload:=(p_evidence_payload - array['assertions_checked','hard_fails_checked','caller_assertions_ignored']::text[])
    || jsonb_build_object(
      'assertions_checked',v_assertions,
      'hard_fails_checked',v_hard_fails,
      'caller_assertions_ignored',true
    );
  if v_route_guard is not null then
    v_payload:=v_payload||jsonb_build_object('canonical_route_guard_receipt',v_route_guard);
  end if;
  for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop if not (v_payload ? v_key) then v_payload:=v_payload||jsonb_build_object(v_key,null); end if; end loop;

  if v_derived_result=v_binding.blocked_result_value then
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','BLOCKED','code',v_block_code,'evidence_ref',p_evidence_ref,'details',v_block_details));
    v_payload:=v_payload||jsonb_build_object('blocking_findings',jsonb_build_array(v_block_code),'blocking_codes',jsonb_build_array(v_block_code),'return_to_worker_reasons','[]'::jsonb);
  elsif v_derived_result=v_binding.return_result_value then
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','RETURN','code','JUDGE_PASS_CONDITIONS_INCOMPLETE','evidence_ref',p_evidence_ref,'details',jsonb_build_object('missing_pass_items',to_jsonb(v_missing_pass_items))));
    v_payload:=v_payload||jsonb_build_object('blocking_findings','[]'::jsonb,'blocking_codes','[]'::jsonb,'return_to_worker_reasons',to_jsonb(v_missing_pass_items));
  else
    v_payload:=v_payload||jsonb_build_object('blocking_findings','[]'::jsonb,'blocking_codes','[]'::jsonb,'return_to_worker_reasons','[]'::jsonb);
  end if;

  v_payload:=v_payload||jsonb_build_object('step_result',v_derived_result,'derived_result',v_derived_result,'derived_by_judge',v_binding.judge_code,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_derived_result,'missing_pass_items',to_jsonb(v_missing_pass_items),'triggered_fail_items',to_jsonb(v_triggered_fail_items),'attempt_history',v_attempt_history,'recorded_by_rpc',p_recorder_name,'core_recorder','lf_record_operation_step_core_v1','trust_validation',p_trust_validation);

  if v_existing_retryable then
    update public.lf_operation_execution_steps set status=v_derived_result,evidence_ref=p_evidence_ref,evidence_payload=v_payload,notes='Retry persisted transactionally by operation-neutral recorder core.' where execution_id=p_execution_id and step_order=v_step.step_order and step_id=p_step_id;
  else
    insert into public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
    values(p_execution_id,v_step.step_order,p_step_id,v_derived_result,p_evidence_ref,v_payload,'Recorded transactionally by operation-neutral recorder core.',p_actor_execution_id);
  end if;

  if v_derived_result=v_binding.clean_result_value and p_close_on_report_output and p_step_id='report_output' then
    select count(*) into v_required_not_clean
    from public.lf_operation_steps s
    left join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id
    left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_order=s.step_order and b.step_id=s.step_id and b.status=p_binding_status
    where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    )) and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);
    if v_required_not_clean>0 then raise exception 'OPERATION_COMPLETION_NOT_CLEAN execution=% required_not_clean=%',p_execution_id,v_required_not_clean; end if;
    update public.lf_operation_execution set status='COMPLETED',completed_at=coalesce(completed_at,now()),manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('operation_closed',true,'next_gate',coalesce(p_evidence_payload->'next_gate',manifest->'next_gate')),updated_by_execution_id=p_actor_execution_id,updated_at=now() where execution_id=p_execution_id and status='IN_PROGRESS';
  end if;

  return jsonb_build_object('outcome',case when v_derived_result=v_binding.clean_result_value then 'STEP_RECORDED' when v_derived_result=v_binding.return_result_value then 'RETURN_TO_ROUTER' else 'BLOCKED' end,'replay',false,'execution_id',p_execution_id,'operation_code',v_execution.operation_code,'step_id',p_step_id,'step_order',v_step.step_order,'execution_order',v_step.execution_order,'status',v_derived_result,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_derived_result,'next_gate',v_contract.next_if_pass,'resumed_from_blocked',v_existing_retryable,'prior_attempt_count',jsonb_array_length(v_attempt_history),'code',v_block_code);
end;
$function$;

RESET check_function_bodies;

-- Exact generic Harness cursor and contract set readers; replace earlier narrow fixture.
CREATE OR REPLACE FUNCTION private.lf_step_is_clean_v1(p_operation_code text, p_step_id text, p_status text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce((SELECT bool_or(b.clean_result_value=p_status) FROM public.lf_operation_step_judge_bindings b
  WHERE b.operation_code=p_operation_code AND b.step_id=p_step_id AND b.status='ACTIVE_ENFORCEMENT'),
  p_status IN ('STEP_CLEAN_PASS','STEP_PASS_WITH_EVIDENCE')) $function$;

CREATE OR REPLACE FUNCTION private.lf_execution_cursor_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 WITH e AS (SELECT * FROM public.lf_operation_execution WHERE execution_id=p_execution_id),
 req AS (SELECT s.step_id,s.step_order,s.execution_order FROM public.lf_operation_steps s,e
   WHERE s.operation_code=e.operation_code AND s.active AND s.required),
 pend AS (SELECT r.* FROM req r,e WHERE NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps x
   WHERE x.execution_id=e.execution_id AND x.step_id=r.step_id AND private.lf_step_is_clean_v1(e.operation_code,x.step_id,x.status)))
 SELECT jsonb_build_object('required',(SELECT count(*) FROM req),'pending',(SELECT count(*) FROM pend),
  'next_step',(SELECT p.step_id FROM pend p ORDER BY p.execution_order,p.step_order LIMIT 1),
  'pending_steps',(SELECT coalesce(jsonb_agg(p.step_id ORDER BY p.execution_order,p.step_order),'[]'::jsonb) FROM pend p)) $function$;

CREATE OR REPLACE FUNCTION private.lf_step_contract_set_v1(p_operation_code text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce(jsonb_object_agg(c.step_id,private.lf_sha256_jsonb_v1(jsonb_build_object('c',to_jsonb(c)-'created_at'-'updated_at'
   -'created_by_execution_id'-'updated_by_execution_id','j',(SELECT jsonb_agg(to_jsonb(b)-'created_at'-'updated_at'-'created_by_execution_id'
   -'updated_by_execution_id' ORDER BY b.judge_code) FROM public.lf_operation_step_judge_bindings b
   WHERE b.operation_code=c.operation_code AND b.step_id=c.step_id AND b.status='ACTIVE_ENFORCEMENT')))),'{}'::jsonb)
 FROM public.lf_operation_step_contracts c WHERE c.operation_code=p_operation_code AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT') $function$;
