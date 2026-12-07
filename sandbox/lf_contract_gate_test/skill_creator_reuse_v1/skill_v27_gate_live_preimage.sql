-- Exact read-only live preimage, used only by isolated PG17 fixture.
CREATE OR REPLACE FUNCTION public.lf_creation_factory_parity_guard_v1(p_operation_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  v_active integer;
  v_contract_ok integer;
  v_binding_ok integer;
  v_judge_ok integer;
  v_missing jsonb;
begin
  if p_operation_code not in ('CREACION_CARD_LF','CREACION_SKILL_LF','CREACION_PERFIL_LF') then
    return jsonb_build_object('valid',false,'verdict','BLOCK','code','UNSUPPORTED_CREATION_FACTORY');
  end if;

  select count(*) into v_active
  from public.lf_operation_steps s
  where s.operation_code=p_operation_code and s.active is true;

  select count(*) into v_contract_ok
  from public.lf_operation_steps s
  where s.operation_code=p_operation_code and s.active is true
    and (select count(*) from public.lf_operation_step_contracts c
         where c.operation_code=s.operation_code and c.step_id=s.step_id
           and c.step_order=s.step_order and c.status='ACTIVE')=1;

  select count(*) into v_binding_ok
  from public.lf_operation_steps s
  where s.operation_code=p_operation_code and s.active is true
    and (select count(*) from public.lf_operation_step_judge_bindings b
         where b.operation_code=s.operation_code and b.step_id=s.step_id
           and b.step_order=s.step_order and b.status='ACTIVE_ENFORCEMENT')=1;

  select count(*) into v_judge_ok
  from public.lf_operation_steps s
  where s.operation_code=p_operation_code and s.active is true
    and exists (
      select 1
      from public.lf_operation_step_judge_bindings b
      join public.lf_operation_judges j
        on j.operation_code=b.operation_code and j.judge_code=b.judge_code
      where b.operation_code=s.operation_code and b.step_id=s.step_id
        and b.step_order=s.step_order and b.status='ACTIVE_ENFORCEMENT'
        and j.status='ACTIVE_ENFORCEMENT'
    );

  select coalesce(jsonb_agg(jsonb_build_object(
    'step_id',s.step_id,'step_order',s.step_order,'execution_order',s.execution_order,
    'contract_count',(select count(*) from public.lf_operation_step_contracts c
      where c.operation_code=s.operation_code and c.step_id=s.step_id and c.step_order=s.step_order and c.status='ACTIVE'),
    'binding_count',(select count(*) from public.lf_operation_step_judge_bindings b
      where b.operation_code=s.operation_code and b.step_id=s.step_id and b.step_order=s.step_order and b.status='ACTIVE_ENFORCEMENT')
  ) order by coalesce(s.execution_order,s.step_order),s.step_order),'[]'::jsonb)
  into v_missing
  from public.lf_operation_steps s
  where s.operation_code=p_operation_code and s.active is true
    and (
      (select count(*) from public.lf_operation_step_contracts c
       where c.operation_code=s.operation_code and c.step_id=s.step_id and c.step_order=s.step_order and c.status='ACTIVE')<>1
      or
      (select count(*) from public.lf_operation_step_judge_bindings b
       where b.operation_code=s.operation_code and b.step_id=s.step_id and b.step_order=s.step_order and b.status='ACTIVE_ENFORCEMENT')<>1
      or not exists (
        select 1 from public.lf_operation_step_judge_bindings b
        join public.lf_operation_judges j on j.operation_code=b.operation_code and j.judge_code=b.judge_code
        where b.operation_code=s.operation_code and b.step_id=s.step_id and b.step_order=s.step_order
          and b.status='ACTIVE_ENFORCEMENT' and j.status='ACTIVE_ENFORCEMENT'
      )
    );

  return jsonb_build_object(
    'valid',v_active>0 and v_active=v_contract_ok and v_active=v_binding_ok and v_active=v_judge_ok,
    'verdict',case when v_active>0 and v_active=v_contract_ok and v_active=v_binding_ok and v_active=v_judge_ok then 'PASS' else 'BLOCK' end,
    'operation_code',p_operation_code,
    'active_steps',v_active,
    'contract_exact_steps',v_contract_ok,
    'binding_exact_steps',v_binding_ok,
    'judge_exact_steps',v_judge_ok,
    'missing_or_ambiguous',v_missing
  );
end
$function$;
CREATE OR REPLACE FUNCTION public.lf_creation_factory_trust_validation_v1(p_execution_id text, p_step_id text, p_evidence_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  e public.lf_operation_execution%rowtype;
  s public.lf_operation_steps%rowtype;
  c public.lf_operation_step_contracts%rowtype;
  b public.lf_operation_step_judge_bindings%rowtype;
  j public.lf_operation_judges%rowtype;
  v_parity jsonb;
  v_missing text[] := array[]::text[];
  v_key text;
  v_assertions jsonb := '[]'::jsonb;
  v_hard jsonb := '[]'::jsonb;
  v_prior_missing integer := 0;
  v_prior_bad integer := 0;
  v_pred_bad integer := 0;
  v_contract_sha text;
  v_prewrite public.lf_operation_execution_steps%rowtype;
  v_prewrite_binding public.lf_operation_step_judge_bindings%rowtype;
  v_write public.lf_operation_execution_steps%rowtype;
  v_write_binding public.lf_operation_step_judge_bindings%rowtype;
  v_write_plan jsonb;
  v_written jsonb;
  v_readback jsonb;
  v_expected_plan_hash text;
  v_bad_count integer := 0;
  v_expertise jsonb := '{}'::jsonb;
begin
  if nullif(btrim(coalesce(p_execution_id,'')),'') is null
     or nullif(btrim(coalesce(p_step_id,'')),'') is null
     or p_evidence_payload is null
     or jsonb_typeof(p_evidence_payload)<>'object' then
    return jsonb_build_object('valid',false,'code','CREATION_FACTORY_TRUST_INPUT_INVALID',
      'server_assertions','[]'::jsonb,'server_hard_fails',jsonb_build_array('server_validation_failed'));
  end if;

  select * into e from public.lf_operation_execution where execution_id=p_execution_id;
  if not found
     or e.operation_code not in ('CREACION_CARD_LF','CREACION_SKILL_LF')
     or e.status<>'IN_PROGRESS'
     or (e.operation_code='CREACION_CARD_LF' and e.target_type<>'CARD')
     or (e.operation_code='CREACION_SKILL_LF' and e.target_type<>'SKILL') then
    return jsonb_build_object('valid',false,'code','CREATION_FACTORY_EXECUTION_BINDING_INVALID',
      'server_assertions','[]'::jsonb,'server_hard_fails',jsonb_build_array('server_validation_failed'));
  end if;

  v_parity:=public.lf_creation_factory_parity_guard_v1(e.operation_code);
  if coalesce((v_parity->>'valid')::boolean,false) is not true then
    return jsonb_build_object('valid',false,'code','CREATION_FACTORY_PARITY_NOT_CLEAN',
      'details',v_parity,'server_assertions','[]'::jsonb,
      'server_hard_fails',jsonb_build_array('factory_parity_failed'));
  end if;

  select * into s from public.lf_operation_steps
  where operation_code=e.operation_code and step_id=p_step_id and active is true;
  if not found or p_step_id='init_execution' then
    return jsonb_build_object('valid',false,'code','CREATION_FACTORY_STEP_INVALID',
      'server_assertions','[]'::jsonb,'server_hard_fails',jsonb_build_array('server_validation_failed'));
  end if;

  select * into c from public.lf_operation_step_contracts
  where operation_code=e.operation_code and step_id=p_step_id
    and step_order=s.step_order and status='ACTIVE';
  select * into b from public.lf_operation_step_judge_bindings
  where operation_code=e.operation_code and step_id=p_step_id
    and step_order=s.step_order and status='ACTIVE_ENFORCEMENT';
  select * into j from public.lf_operation_judges
  where operation_code=e.operation_code and judge_code=b.judge_code
    and status='ACTIVE_ENFORCEMENT';

  if c.step_id is null or b.step_id is null or j.judge_code is null then
    return jsonb_build_object('valid',false,'code','CREATION_FACTORY_AUTHORITY_CHAIN_INCOMPLETE',
      'server_assertions','[]'::jsonb,'server_hard_fails',jsonb_build_array('server_validation_failed'));
  end if;

  for v_key in select jsonb_array_elements_text(b.required_evidence_keys) loop
    if not (p_evidence_payload ? v_key)
       or p_evidence_payload->v_key is null
       or p_evidence_payload->v_key='null'::jsonb
       or (jsonb_typeof(p_evidence_payload->v_key)='string' and btrim(p_evidence_payload->>v_key)='') then
      v_missing:=array_append(v_missing,v_key);
    end if;
  end loop;
  if cardinality(v_missing)>0 then
    v_hard:=v_hard||jsonb_build_array('required_evidence_missing');
  end if;

  if jsonb_typeof(p_evidence_payload->'blocking_codes')<>'array'
     or jsonb_array_length(coalesce(p_evidence_payload->'blocking_codes','["__invalid__"]'::jsonb))<>0 then
    v_hard:=v_hard||jsonb_build_array('blocking_codes_not_clean');
  end if;

  if e.operation_code='CREACION_CARD_LF' and p_step_id='pre_write_execution_binding_gate' then
    if coalesce((p_evidence_payload->>'execution_bound_to_target_before_change')::boolean,false) is not true
       or coalesce(p_evidence_payload->>'proposed_card_sha256','') !~ '^[0-9a-f]{64}$'
       or jsonb_typeof(p_evidence_payload->'expertise_quality_gate')<>'object'
       or coalesce(p_evidence_payload->'expertise_quality_gate'->>'subject_revision_sha256','')
            <> coalesce(p_evidence_payload->>'proposed_card_sha256','') then
      v_hard:=v_hard||jsonb_build_array('card_prewrite_top_tier_binding_invalid');
    else
      v_expertise:=public.lf_validate_card_expertise_gate_v1(
        p_execution_id,
        'expertise_quality_gate',
        p_evidence_payload->'expertise_quality_gate'
      );
      if coalesce((v_expertise->>'valid')::boolean,false) is not true then
        v_hard:=v_hard||jsonb_build_array('card_expertise_top_tier_not_proven:'||coalesce(v_expertise->>'code','UNKNOWN'));
      end if;
    end if;
  end if;

  if e.operation_code='CREACION_SKILL_LF' and p_step_id='pre_write_execution_binding_gate' then
    if coalesce((p_evidence_payload->>'execution_binding_verified')::boolean,false) is not true
       or jsonb_typeof(p_evidence_payload->'write_plan')<>'array'
       or jsonb_array_length(p_evidence_payload->'write_plan')=0
       or coalesce(p_evidence_payload->>'write_plan_hash','') !~ '^[0-9a-f]{64}$' then
      v_hard:=v_hard||jsonb_build_array('skill_prewrite_plan_invalid');
    else
      v_write_plan:=p_evidence_payload->'write_plan';
      v_expected_plan_hash:=encode(
        extensions.digest(convert_to(v_write_plan::text,'UTF8'),'sha256'),'hex'
      );
      if p_evidence_payload->>'write_plan_hash' is distinct from v_expected_plan_hash then
        v_hard:=v_hard||jsonb_build_array('skill_prewrite_plan_hash_mismatch');
      end if;

      select count(*) into v_bad_count
      from jsonb_array_elements(v_write_plan) x
      where jsonb_typeof(x)<>'object'
         or nullif(btrim(coalesce(x->>'path','')),'') is null
         or coalesce(x->>'sha256','') !~ '^[0-9a-f]{64}$';
      if v_bad_count<>0 then
        v_hard:=v_hard||jsonb_build_array('skill_prewrite_plan_item_invalid');
      end if;

      select count(*) into v_bad_count
      from (
        select x->>'path' as path,count(*) n
        from jsonb_array_elements(v_write_plan) x
        group by x->>'path'
        having count(*)<>1
      ) d;
      if v_bad_count<>0 then
        v_hard:=v_hard||jsonb_build_array('skill_prewrite_plan_duplicate_path');
      end if;
    end if;
  end if;

  if p_step_id in ('github_write','github_readback') then
    select * into v_prewrite_binding
    from public.lf_operation_step_judge_bindings
    where operation_code=e.operation_code and step_id='pre_write_execution_binding_gate'
      and status='ACTIVE_ENFORCEMENT';
    select * into v_prewrite
    from public.lf_operation_execution_steps
    where execution_id=p_execution_id and step_id='pre_write_execution_binding_gate';

    if v_prewrite.step_id is null
       or v_prewrite_binding.clean_result_value is null
       or v_prewrite.status<>v_prewrite_binding.clean_result_value then
      v_hard:=v_hard||jsonb_build_array('write_chain_predecessor_not_clean');
    end if;

    if e.operation_code='CREACION_CARD_LF' and p_step_id='github_write'
       and coalesce(p_evidence_payload->>'file_commit_sha','') !~ '^[0-9a-f]{40}$' then
      v_hard:=v_hard||jsonb_build_array('card_file_commit_sha_invalid');
    elsif e.operation_code='CREACION_CARD_LF' and p_step_id='github_readback'
       and coalesce(p_evidence_payload->>'file_readback_sha','') !~ '^[0-9a-f]{40}$' then
      v_hard:=v_hard||jsonb_build_array('card_file_readback_sha_invalid');
    elsif e.operation_code='CREACION_SKILL_LF' and p_step_id='github_write' then
      v_write_plan:=v_prewrite.evidence_payload->'write_plan';
      v_expected_plan_hash:=v_prewrite.evidence_payload->>'write_plan_hash';
      v_written:=p_evidence_payload->'written_files';

      if jsonb_typeof(v_write_plan)<>'array'
         or jsonb_array_length(v_write_plan)=0
         or coalesce(v_expected_plan_hash,'') !~ '^[0-9a-f]{64}$'
         or p_evidence_payload->>'write_plan_hash' is distinct from v_expected_plan_hash
         or p_evidence_payload->>'repo' is distinct from e.target_repo
         or nullif(btrim(coalesce(p_evidence_payload->>'branch','')),'') is null
         or coalesce(p_evidence_payload->>'commit_sha','') !~ '^[0-9a-f]{40}$'
         or jsonb_typeof(v_written)<>'array'
         or jsonb_array_length(v_written)<>jsonb_array_length(v_write_plan)
         or coalesce((p_evidence_payload->>'partial_write_detected')::boolean,true) is not false then
        v_hard:=v_hard||jsonb_build_array('skill_github_write_evidence_invalid');
      else
        select count(*) into v_bad_count
        from jsonb_array_elements(v_written) wf
        where jsonb_typeof(wf)<>'object'
           or nullif(btrim(coalesce(wf->>'path','')),'') is null
           or coalesce(wf->>'file_sha','') !~ '^[0-9a-f]{40}$'
           or not exists (
             select 1 from jsonb_array_elements(v_write_plan) wp
             where wp->>'path'=wf->>'path'
               and (
                 not (wf ? 'content_sha256')
                 or wf->>'content_sha256'=wp->>'sha256'
               )
           );
        if v_bad_count<>0 then
          v_hard:=v_hard||jsonb_build_array('skill_written_file_not_bound_to_plan');
        end if;

        select count(*) into v_bad_count
        from jsonb_array_elements(v_write_plan) wp
        where not exists (
          select 1 from jsonb_array_elements(v_written) wf
          where wf->>'path'=wp->>'path'
        );
        if v_bad_count<>0 then
          v_hard:=v_hard||jsonb_build_array('skill_write_plan_not_fully_materialized');
        end if;
      end if;

    elsif e.operation_code='CREACION_SKILL_LF' and p_step_id='github_readback' then
      select * into v_write_binding
      from public.lf_operation_step_judge_bindings
      where operation_code=e.operation_code and step_id='github_write'
        and status='ACTIVE_ENFORCEMENT';
      select * into v_write
      from public.lf_operation_execution_steps
      where execution_id=p_execution_id and step_id='github_write';

      v_written:=v_write.evidence_payload->'written_files';
      v_readback:=p_evidence_payload->'readback_files';

      if v_write.step_id is null
         or v_write_binding.clean_result_value is null
         or v_write.status<>v_write_binding.clean_result_value
         or p_evidence_payload->>'repo' is distinct from v_write.evidence_payload->>'repo'
         or p_evidence_payload->>'branch' is distinct from v_write.evidence_payload->>'branch'
         or p_evidence_payload->>'commit_sha' is distinct from v_write.evidence_payload->>'commit_sha'
         or p_evidence_payload->>'write_plan_hash' is distinct from v_write.evidence_payload->>'write_plan_hash'
         or p_evidence_payload->>'sha_match_status'<>'PASS'
         or jsonb_typeof(v_readback)<>'array'
         or jsonb_typeof(v_written)<>'array'
         or jsonb_array_length(v_readback)<>jsonb_array_length(v_written)
         or coalesce((p_evidence_payload->>'files_count')::integer,-1)<>jsonb_array_length(v_written) then
        v_hard:=v_hard||jsonb_build_array('skill_github_readback_evidence_invalid');
      else
        select count(*) into v_bad_count
        from jsonb_array_elements(v_readback) rb
        where jsonb_typeof(rb)<>'object'
           or nullif(btrim(coalesce(rb->>'path','')),'') is null
           or coalesce(rb->>'file_sha','') !~ '^[0-9a-f]{40}$'
           or not exists (
             select 1 from jsonb_array_elements(v_written) wf
             where wf->>'path'=rb->>'path'
               and wf->>'file_sha'=rb->>'file_sha'
               and (
                 not (wf ? 'content_sha256')
                 or not (rb ? 'content_sha256')
                 or wf->>'content_sha256'=rb->>'content_sha256'
               )
           );
        if v_bad_count<>0 then
          v_hard:=v_hard||jsonb_build_array('skill_readback_not_exact_write');
        end if;
      end if;
    end if;
  end if;

  if p_step_id in ('card_examples_depth_judge','contract_judge','close') then
    select count(*) into v_prior_missing
    from public.lf_operation_steps ps
    where ps.operation_code=e.operation_code and ps.required is true and ps.active is true
      and coalesce(ps.execution_order,ps.step_order)<coalesce(s.execution_order,s.step_order)
      and not exists (
        select 1 from public.lf_operation_execution_steps pe
        where pe.execution_id=p_execution_id and pe.step_id=ps.step_id and pe.step_order=ps.step_order
      );

    select count(*) into v_prior_bad
    from public.lf_operation_steps ps
    left join public.lf_operation_step_judge_bindings pb
      on pb.operation_code=ps.operation_code and pb.step_id=ps.step_id and pb.step_order=ps.step_order
      and pb.status='ACTIVE_ENFORCEMENT'
    join public.lf_operation_execution_steps pe
      on pe.execution_id=p_execution_id and pe.step_id=ps.step_id and pe.step_order=ps.step_order
    where ps.operation_code=e.operation_code and ps.required is true and ps.active is true
      and coalesce(ps.execution_order,ps.step_order)<coalesce(s.execution_order,s.step_order)
      and (pb.clean_result_value is null or pe.status<>pb.clean_result_value);

    if v_prior_missing>0 or v_prior_bad>0 then
      v_hard:=v_hard||jsonb_build_array('required_predecessor_not_clean');
    end if;
  end if;

  if p_step_id='card_examples_depth_judge'
     and coalesce((p_evidence_payload->>'card_examples_depth_judge_pass')::boolean,false) is not true then
    v_hard:=v_hard||jsonb_build_array('card_examples_depth_not_proven');
  end if;

  if p_step_id='contract_judge' then
    select contract_sha into v_contract_sha
    from public.lf_operation_contracts
    where operation_code=e.operation_code
      and contract_code=case when e.operation_code='CREACION_CARD_LF' then 'CONTRATO_CARD_LF' else 'CONTRATO_SKILL_LF' end
    limit 1;

    if (e.manifest->>'automatic_impact') is distinct from 'BLOQUEADO'
       or coalesce((e.manifest->>'runtime_enabled')::boolean,true) is not false
       or coalesce((e.manifest->>'production_impact')::boolean,true) is not false
       or p_evidence_payload->>'source_sha' is distinct from s.source_sha
       or p_evidence_payload->>'contract_sha' is distinct from v_contract_sha
       or p_evidence_payload->>'judge_sha' is distinct from j.judge_sha
       or (e.operation_code='CREACION_CARD_LF'
           and coalesce((p_evidence_payload->>'judge_pass_and_scope_confirmed')::boolean,false) is not true)
       or (e.operation_code='CREACION_SKILL_LF'
           and coalesce((p_evidence_payload->>'contract_judged')::boolean,false) is not true) then
      v_hard:=v_hard||jsonb_build_array('contract_judge_server_binding_invalid');
    end if;
  end if;

  if p_step_id='close' then
    if (e.manifest->>'automatic_impact') is distinct from 'BLOQUEADO'
       or coalesce((e.manifest->>'runtime_enabled')::boolean,true) is not false
       or coalesce((e.manifest->>'production_impact')::boolean,true) is not false
       or coalesce((e.manifest->>'security_hold_active')::boolean,false) is true
       or (e.operation_code='CREACION_CARD_LF'
           and coalesce((p_evidence_payload->>'no_blocking_observations_and_scope_confirmed')::boolean,false) is not true)
       or (e.operation_code='CREACION_SKILL_LF'
           and coalesce((p_evidence_payload->>'close_verified')::boolean,false) is not true) then
      v_hard:=v_hard||jsonb_build_array('close_server_binding_invalid');
    end if;
  end if;

  if jsonb_array_length(v_hard)>0 then
    return jsonb_build_object(
      'valid',false,
      'code','CREATION_FACTORY_SERVER_VALIDATION_FAILED',
      'details',jsonb_build_object('step_id',p_step_id,'missing_keys',to_jsonb(v_missing),'hard_fails',v_hard),
      'server_assertions','[]'::jsonb,
      'server_hard_fails',jsonb_build_array('server_validation_failed')
    );
  end if;

  if jsonb_typeof(j.pass_if)='array' then
    v_assertions:=j.pass_if;
  elsif jsonb_typeof(j.pass_if)='object' and jsonb_typeof(j.pass_if->'pass_if')='array' then
    v_assertions:=j.pass_if->'pass_if';
  elsif jsonb_typeof(j.pass_if)='object' then
    select coalesce(jsonb_agg(key order by key),'[]'::jsonb)
    into v_assertions
    from jsonb_each(j.pass_if)
    where value='true'::jsonb;
  else
    return jsonb_build_object('valid',false,'code','CREATION_FACTORY_JUDGE_PASS_SHAPE_INVALID',
      'server_assertions','[]'::jsonb,'server_hard_fails',jsonb_build_array('server_validation_failed'));
  end if;

  if e.operation_code='CREACION_CARD_LF'
     and p_step_id='pre_write_execution_binding_gate'
     and coalesce((v_expertise->>'valid')::boolean,false) is true then
    v_assertions:=v_assertions||coalesce(v_expertise->'server_assertions','[]'::jsonb);
  end if;

  return jsonb_build_object(
    'valid',true,
    'code','CREATION_FACTORY_SERVER_VALIDATED',
    'details',jsonb_build_object(
      'step_id',p_step_id,
      'execution_id',p_execution_id,
      'expertise_validation',case when v_expertise='{}'::jsonb then null else v_expertise end
    ),
    'server_assertions',v_assertions,
    'server_hard_fails','[]'::jsonb
  );
end
$function$;
