-- LF #5082: step 170 only. Preserve existing wrapper and core.
DO $guard$
DECLARE actor text; n integer; original text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,actor FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_profile_step_depth_evidence_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(actor)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN RAISE EXCEPTION 'PROFILE_STEP_DEPTH_TRAIN_REQUIRED'; END IF;
 original:=pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure);
 IF encode(extensions.digest(convert_to(original,'UTF8'),'sha256'),'hex') IS DISTINCT FROM '2b2f90472cdd6139379dc231b0c4cd1660502a2a85a0a1f999a4ee65b97311c4'
 THEN RAISE EXCEPTION 'PROFILE_STEP_DEPTH_PREIMAGE_DRIFT'; END IF;
 EXECUTE replace(original,$anchor$  -- Reject generic depth assertions and bind evidence to the frozen candidate.$anchor$,$patch$  -- Step 170: exact coverage and evidence binding against the existing ledger.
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
  -- Reject generic depth assertions and bind evidence to the frozen candidate.$patch$);
END $guard$;
