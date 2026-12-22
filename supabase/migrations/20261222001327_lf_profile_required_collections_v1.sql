BEGIN;
DO $preflight$
BEGIN
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
      WHERE oid=to_regprocedure('public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'))
     IS DISTINCT FROM '8e04c01d8066817d8eed92aa04d32462504baee13f3dccf2fc821a34923ff678' THEN
    RAISE EXCEPTION 'PROFILE_REQUIRED_PREDECESSOR_DRIFT: recuperar la revisión vigente y repetir PG17';
  END IF;
END $preflight$;

INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,description)
VALUES ('NUCLEO','DELIVERABLE_REQUIRED:PERFIL-PROCESS-ARCHITECT-LF',
 '{"type":"process_map","version":2,"collections":["process.nodes","process.transitions","process.decisions"],"references":[{"subject":"UPLOAD_BATCH","edges":[["B2B_LOAD_PENDIENTE_APROBACION","B2B_LOAD_APROBADO"],["B2B_LOAD_VALIDADO","B2B_LOAD_AUTOAPROBADO"],["B2B_LOAD_BORRADOR","B2B_LOAD_CANCELADO"],["B2B_LOAD_ARCHIVO_CARGADO","B2B_LOAD_CANCELADO"],["B2B_LOAD_BORRADOR","B2B_LOAD_ARCHIVO_CARGADO"],["B2B_LOAD_APROBADO","B2B_LOAD_PROCESANDO"],["B2B_LOAD_AUTOAPROBADO","B2B_LOAD_PROCESANDO"],["B2B_LOAD_PROCESANDO","B2B_LOAD_PROCESADO_ERRORES"],["B2B_LOAD_PROCESANDO","B2B_LOAD_PROCESADO_OBSERVACIONES"],["B2B_LOAD_PROCESANDO","B2B_LOAD_PROCESADO"],["B2B_LOAD_PENDIENTE_APROBACION","B2B_LOAD_RECHAZADO"],["B2B_LOAD_PENDIENTE_APROBACION","B2B_LOAD_DEVUELTO_CORRECCION"],["B2B_LOAD_DEVUELTO_CORRECCION","B2B_LOAD_ARCHIVO_CARGADO"],["B2B_LOAD_VALIDADO","B2B_LOAD_PENDIENTE_APROBACION"],["B2B_LOAD_VALIDANDO","B2B_LOAD_VALIDADO"],["B2B_LOAD_ARCHIVO_CARGADO","B2B_LOAD_VALIDANDO"]]}]}','JSON','REAL','Mapa de procesos v2. Completar campos, conectar nodos, declarar salidas y destino por defecto de cada decisión, conciliar aristas con la fuente y reenviar al paso 50.');

CREATE OR REPLACE FUNCTION public.lf_profile_execution_trust_validation_v2(p_execution_id text, p_step_id text, p_evidence_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'extensions'
AS $function$
declare
  graph_doc jsonb;
  requirements jsonb;
  required_path text;
  items jsonb;
  base jsonb;
  e public.lf_operation_execution%rowtype;
  input_step public.lf_operation_execution_steps%rowtype;
  execute_step public.lf_operation_execution_steps%rowtype;
  semantic_step public.lf_operation_execution_steps%rowtype;
  input_binding public.lf_operation_step_judge_bindings%rowtype;
  execute_binding public.lf_operation_step_judge_bindings%rowtype;
  semantic_binding public.lf_operation_step_judge_bindings%rowtype;
  packet jsonb;
  packet_body jsonb;
  expected_digest text;
  scope_digest text;
  candidate_digest text;
  semantic_result jsonb;
  canonical_read_judge jsonb;
  v_j18_receipt jsonb; v_j18_refs jsonb;
  hard jsonb := '[]'::jsonb;
begin
  base:=public.lf_profile_execution_trust_validation_v1(
    p_execution_id,p_step_id,p_evidence_payload
  );
  if coalesce((base->>'valid')::boolean,false) is not true then
    return base;
  end if;

  select * into e
  from public.lf_operation_execution
  where execution_id=p_execution_id;
  if not found then
    return jsonb_build_object(
      'valid',false,'code','PROFILE_EXECUTION_V2_BINDING_INVALID',
      'details',jsonb_build_object('execution_id',p_execution_id),
      'server_assertions','[]'::jsonb,
      'server_hard_fails',jsonb_build_array('server_validation_failed')
    );
  end if;

  if p_step_id='input_validate' then
    packet:=p_evidence_payload->'scope_authority_packet';
    scope_digest:=p_evidence_payload->>'scope_authority_packet_sha256';
    if jsonb_typeof(packet)<>'object'
       or coalesce(packet->>'packet_version','')<>'LF_SCOPE_AUTHORITY_PACKET_V1'
       or packet->>'execution_id' is distinct from p_execution_id
       or packet->>'subject_ref' is distinct from
          'supabase://public.lf_operation_execution/'||p_execution_id||'#manifest'
       or packet->>'canonicalization_rule' is distinct from
          'POSTGRES_JSONB_TEXT_UTF8_SHA256_V1'
       or jsonb_typeof(packet->'authorized_requirements')<>'array'
       or jsonb_array_length(packet->'authorized_requirements')=0
       or jsonb_typeof(packet->'constraints')<>'array'
       or jsonb_typeof(packet->'forbidden_changes')<>'array'
       or coalesce(scope_digest,'') !~ '^sha256:[0-9a-f]{64}$'
    then
      hard:=hard||jsonb_build_array('scope_authority_packet_shape_invalid');
    else
      packet_body:=packet-'sha256';
      expected_digest:='sha256:'||
        encode(extensions.digest(convert_to(packet_body::text,'UTF8'),'sha256'),'hex');
      if scope_digest is distinct from expected_digest
         or packet->>'sha256' is distinct from expected_digest then
        hard:=hard||jsonb_build_array('scope_authority_packet_digest_mismatch');
      end if;
    end if;

  elsif p_step_id='semantic_judge' then
    select * into input_binding
    from public.lf_operation_step_judge_bindings
    where operation_code='EJECUCION_PERFIL_LF'
      and step_id='input_validate'
      and status='ACTIVE_ENFORCEMENT';
    select * into input_step
    from public.lf_operation_execution_steps
    where execution_id=p_execution_id and step_id='input_validate';

    select * into execute_binding
    from public.lf_operation_step_judge_bindings
    where operation_code='EJECUCION_PERFIL_LF'
      and step_id='execute_profile'
      and status='ACTIVE_ENFORCEMENT';
    select * into execute_step
    from public.lf_operation_execution_steps
    where execution_id=p_execution_id and step_id='execute_profile';

    if input_step.step_id is null
       or input_step.status<>input_binding.clean_result_value then
      hard:=hard||jsonb_build_array('input_validate_predecessor_not_clean');
    end if;
    if execute_step.step_id is null
       or execute_step.status<>execute_binding.clean_result_value then
      hard:=hard||jsonb_build_array('execute_profile_predecessor_not_clean');
    end if;

    scope_digest:=input_step.evidence_payload->>'scope_authority_packet_sha256';
    candidate_digest:=execute_step.evidence_payload->>'candidate_digest';
    -- Required collections belong to the deliverable contract, never to caller evidence.
    select config_value::jsonb into requirements
      from plataforma.config_global
     where scope='NUCLEO' and config_key='DELIVERABLE_REQUIRED:'||e.target_code
       and value_type='JSON' and value_status='REAL' and valid_from<=now()
     order by valid_from desc limit 1;
    for required_path in
      select jsonb_array_elements_text(requirements->'collections')
    loop
      items:=execute_step.evidence_payload->'profile_output' #> string_to_array(required_path,'.');
      if (case when jsonb_typeof(items)='array' then
           jsonb_array_length(items)=0 or exists (
             select from jsonb_array_elements(items) x(item)
              where jsonb_typeof(item)<>'object' or item='{}'::jsonb)
         else true end)
      then
        hard:=hard||jsonb_build_array('DELIVERABLE_REQUIRED:'||required_path);
      end if;
    end loop;

    if requirements->>'type'='process_map' then
      graph_doc:=execute_step.evidence_payload#>'{profile_output,process}';
      -- UNION (not UNION ALL) terminates even for cyclic correction paths.
      with recursive
      nodes as (
        select n->>'id' as nid,n->>'kind' as kind,n
        from jsonb_array_elements(case when jsonb_typeof(graph_doc->'nodes')='array'
             then graph_doc->'nodes' else '[]'::jsonb end) n
      ), edges as (
        select t->>'from' as src,t->>'to' as dst,t
        from jsonb_array_elements(case when jsonb_typeof(graph_doc->'transitions')='array'
             then graph_doc->'transitions' else '[]'::jsonb end) t
      ), decisions as (
        select d->>'node_id' as nid,d->>'default_to' as fallback,d
        from jsonb_array_elements(case when jsonb_typeof(graph_doc->'decisions')='array'
             then graph_doc->'decisions' else '[]'::jsonb end) d
      ), reachable(nid) as (
        select nid from nodes where kind='START'
        union select t.dst from reachable r join edges t on t.src=r.nid
      ), terminating(nid) as (
        select nid from nodes where kind='END'
        union select t.src from terminating r join edges t on t.dst=r.nid
      ), expected as (
        select pair->>0 as src,pair->>1 as dst
        from jsonb_array_elements(requirements->'references') ref,
             jsonb_array_elements(ref->'edges') pair
        where exists (
          select from jsonb_array_elements(input_step.evidence_payload#>'{scope_authority_packet,authorized_requirements}') req
          where upper(ref->>'subject')=any(regexp_split_to_array(upper(req->>'statement'),'[^A-Z0-9_]+'))
        )
      ), findings(code) as (
        select 'nodes' where (select count(*) from nodes where kind='START')<>1
          or (select count(*) from nodes)<>(select count(distinct nid) from nodes)
          or exists (select from nodes where kind is null or kind not in ('START','END','DECISION','ACTIVITY')
             or exists (select from unnest(array['id','actor','reason','fallback','mode','effect']) k
                        where jsonb_typeof(n->k) is distinct from 'string' or (n->>k) !~ '[^[:space:]]'))
        union all
        select 'transitions' where exists (
          select from edges t left join nodes a on a.nid=t.src left join nodes b on b.nid=t.dst
          where a.nid is null or b.nid is null or a.kind='END' or b.kind='START'
             or jsonb_typeof(t.t->'from') is distinct from 'string'
             or jsonb_typeof(t.t->'to') is distinct from 'string'
             or jsonb_typeof(t.t->'condition') is distinct from 'string'
             or (t.t->>'condition') !~ '[^[:space:]]'
             or coalesce(t.t->>'route','') not in ('NORMAL','EXCEPTION'))
        union all
        select 'connectivity' where exists (
          select from nodes n left join reachable r using(nid) left join terminating z using(nid)
          where r.nid is null or z.nid is null)
        union all
        select 'decisions' where exists (
          select from nodes n full join decisions d using(nid)
          where (n.kind='DECISION') is distinct from (d.nid is not null)
             or (d.d is not null and (
               jsonb_typeof(d.d->'node_id') is distinct from 'string'
               or jsonb_typeof(d.d->'default_to') is distinct from 'string'
               or jsonb_typeof(d.d->'rule_ref') is distinct from 'string'
               or (d.d->>'rule_ref') !~ '[^[:space:]]'
               or not exists (select from edges t where t.src=n.nid and t.dst=d.fallback)
               or (select count(distinct t.dst) from edges t where t.src=n.nid)<2)))
          or exists (select from decisions group by nid having count(*)>1)
        union all
        select 'reference_edges' where exists (select from expected) and
          (exists (select src,dst from expected except all select src,dst from edges)
           or exists (select src,dst from edges except all select src,dst from expected))
      )
      select hard||coalesce(jsonb_agg('DELIVERABLE_REQUIRED:graph.'||code order by code),'[]'::jsonb)
        into hard from findings;
    end if;

    semantic_result:=p_evidence_payload->'semantic_judge_result';
    if semantic_result->>'judge_mode'='DETERMINISTIC_CANONICAL_READ_V1' then
      canonical_read_judge:=public.lf_profile_execution_canonical_read_judge_v1(p_execution_id);
    end if;

    if jsonb_typeof(semantic_result)<>'object'
       or semantic_result->>'status' is distinct from 'PASS'
       or semantic_result->>'validator_status' is distinct from 'PASS'
       or (
         (
           semantic_result->>'judge_mode'='DETERMINISTIC_CANONICAL_READ_V1'
           and canonical_read_judge->>'status'='PASS'
           and semantic_result is not distinct from canonical_read_judge
         )
         or (
           semantic_result->>'verdict'='PASS_REVIEWED_CURRENT_CONTEXT'
           and semantic_result->>'review_mode'='CURRENT_CONTEXT_REVIEW'
           and semantic_result->>'reviewer_is_producer'='true'
           and semantic_result->'model_call_count'='0'::jsonb
           and coalesce((semantic_result->>'producer_independence_proven')::boolean,true) is false
           and semantic_result#>>'{judge_v3_evidence,candidate_sha256}'=semantic_result->>'candidate_sha256'
           and semantic_result#>>'{judge_v3_evidence,scope_packet_sha256}'=semantic_result->>'scope_packet_sha256'
           and semantic_result#>'{judge_v3_evidence,unsupported_claims}'='[]'::jsonb
           and semantic_result#>'{judge_v3_evidence,blocking_codes}'='[]'::jsonb
           and jsonb_typeof(semantic_result#>'{judge_v3_evidence,source_refs}')='array'
           and semantic_result#>'{judge_v3_evidence,source_refs}'<>'[]'::jsonb
           and jsonb_typeof(semantic_result#>'{judge_v3_evidence,resolved_context_refs}')='array'
           and semantic_result#>'{judge_v3_evidence,resolved_context_refs}'<>'[]'::jsonb
           and semantic_result#>>'{judge_v3_evidence,verdict}'='PASS_REVIEWED_CURRENT_CONTEXT'
           and semantic_result#>>'{judge_v3_evidence,review_mode}'='CURRENT_CONTEXT_REVIEW'
           and semantic_result#>>'{judge_v3_evidence,reviewer_is_producer}'='true'
           and semantic_result#>>'{judge_v3_evidence,producer_independence_proven}'='false'
           and semantic_result#>>'{judge_v3_evidence,model_call_count}'='0'
           and semantic_result#>>'{judge_v3_evidence,router_direct_consistency}'='NOT_TESTED'
           and semantic_result#>>'{judge_v3_evidence,decision_checks,router_direct_consistency,result}'='not_applicable'
           and semantic_result#>>'{judge_v3_evidence,decision_checks,router_direct_consistency,applicability}'='ROUTER_ONLY'
           and semantic_result#>>'{judge_v3_evidence,counterfactual_result}'='PASS'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,context_resolution_valid,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,evidence_supported,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,decision_resolves_objective,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,authority_resolution_valid,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,constraints_preserved,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,claims_authorized,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,materiality_handled_correctly,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,tradeoff_defensible,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,acceptance_detects_wrong_implementation,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,handoff_implementation_ready,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,counterfactual_trajectory,result}'='true'
         )
         or (
           semantic_result->>'verdict'='PASS_TRAIN_EVIDENCE_AUTOMATICO'
           and semantic_result->>'review_mode'='TRAIN_EVIDENCE_AUTOMATICO'
           and semantic_result IS NOT DISTINCT FROM public.lf_ig_step70_functional_train_auto_v1(p_execution_id)
         )
       ) is not true
       or coalesce(candidate_digest,'') !~ '^sha256:[0-9a-f]{64}$'
       or coalesce(scope_digest,'') !~ '^sha256:[0-9a-f]{64}$'
       or 'sha256:'||coalesce(semantic_result->>'candidate_sha256','')
          is distinct from candidate_digest
       or 'sha256:'||coalesce(semantic_result->>'scope_packet_sha256','')
          is distinct from scope_digest
       or jsonb_typeof(semantic_result->'result') is distinct from 'object'
       or semantic_result#>>'{result,verdict}'
          is distinct from semantic_result->>'verdict'
       or semantic_result#>>'{result,candidate_sha256}'
          is distinct from semantic_result->>'candidate_sha256'
       or semantic_result#>>'{result,scope_packet_sha256}'
          is distinct from semantic_result->>'scope_packet_sha256'
       or jsonb_typeof(p_evidence_payload->'unsupported_claims')<>'array'
       or jsonb_array_length(p_evidence_payload->'unsupported_claims')<>0
       or jsonb_typeof(semantic_result#>'{result,unsupported_claims}') is distinct from 'array'
       or jsonb_array_length(semantic_result#>'{result,unsupported_claims}')<>0
       or jsonb_typeof(semantic_result#>'{result,blocking_codes}') is distinct from 'array'
       or jsonb_array_length(semantic_result#>'{result,blocking_codes}')<>0
    then
      hard:=hard||jsonb_build_array('semantic_judge_v2_not_pass');
    end if;

  elsif p_step_id='report_output' then
    select * into semantic_binding
    from public.lf_operation_step_judge_bindings
    where operation_code='EJECUCION_PERFIL_LF'
      and step_id='semantic_judge'
      and status='ACTIVE_ENFORCEMENT';
    select * into semantic_step
    from public.lf_operation_execution_steps
    where execution_id=p_execution_id and step_id='semantic_judge';

    if semantic_step.step_id is null
       or semantic_step.status<>semantic_binding.clean_result_value then
      hard:=hard||jsonb_build_array('semantic_judge_predecessor_not_clean');
    end if;

    if p_evidence_payload->>'result' is distinct from semantic_step.evidence_payload#>>'{semantic_judge_result,verdict}'
       or p_evidence_payload->>'profile_code' is distinct from e.target_code
       or p_evidence_payload->>'execution_id' is distinct from p_execution_id
       or coalesce((p_evidence_payload->>'no_write_performed')::boolean,false) is not true
       or p_evidence_payload->>'candidate_sha256'
          is distinct from semantic_step.evidence_payload#>>'{semantic_judge_result,candidate_sha256}'
       or p_evidence_payload->>'scope_packet_sha256'
          is distinct from semantic_step.evidence_payload#>>'{semantic_judge_result,scope_packet_sha256}'
    then
      hard:=hard||jsonb_build_array('report_output_semantic_binding_invalid');
    end if;
  end if;

  -- This is the exact LF J18 repair pilot, not a generic read-only diagnosis.
  -- It has no automatic write. Completion requires the existing Train readback.
  IF e.target_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND public.lf_j18_scope_requested_v1(e.manifest->'router_profile_handoff') AND p_step_id IN ('execute_profile','report_output') THEN
    IF p_step_id='execute_profile' THEN v_j18_refs:=public.lf_j18_effect_refs_from_profile_output_v1(p_execution_id,p_evidence_payload->'profile_output');
    ELSE
      SELECT public.lf_j18_effect_refs_from_profile_output_v1(p_execution_id,s.evidence_payload->'profile_output') INTO v_j18_refs FROM public.lf_operation_execution_steps s
      WHERE s.execution_id=p_execution_id AND s.step_id='execute_profile' AND s.status='STEP_PASS_WITH_EVIDENCE';
    END IF;
    IF jsonb_typeof(v_j18_refs) IS DISTINCT FROM 'object' OR nullif(btrim(coalesce(v_j18_refs->>'skill_run_id','')),'') IS NULL OR nullif(btrim(coalesce(v_j18_refs->>'train_execution_id','')),'') IS NULL THEN
      RETURN jsonb_build_object('valid',false,'code','J18_GOVERNED_EFFECT_PENDING','details',jsonb_build_object('step_id',p_step_id,'next_action','CONTINUE_EXISTING_TRAIN_AND_READBACK'), 'server_assertions','[]'::jsonb,'server_hard_fails',jsonb_build_array('server_validation_failed'));
    END IF;
    v_j18_receipt:=public.lf_j18_train_effect_readback_v1(p_execution_id,v_j18_refs->>'skill_run_id',v_j18_refs->>'train_execution_id');
    IF v_j18_receipt->>'status' IS DISTINCT FROM 'EFFECT_READBACK_VERIFIED' OR v_j18_receipt->'effect_verified' IS DISTINCT FROM 'true'::jsonb THEN
      RETURN jsonb_build_object('valid',false,'code',coalesce(v_j18_receipt->>'code','J18_GOVERNED_EFFECT_PENDING'),'details',jsonb_build_object('step_id',p_step_id,'effect_verified',false),'server_assertions','[]'::jsonb,'server_hard_fails',jsonb_build_array('server_validation_failed'));
    END IF;
  END IF;
  if jsonb_array_length(hard)>0 then
    return jsonb_build_object(
      'valid',false,
      'code','PROFILE_EXECUTION_SERVER_VALIDATION_V2_FAILED',
      'details',jsonb_build_object('step_id',p_step_id,'hard_fails',hard) ||
        case when exists (select from jsonb_array_elements_text(hard) h(code)
                          where code like 'DELIVERABLE_REQUIRED:%')
             then jsonb_build_object('action','Completar campos, conectar nodos, declarar salidas y destino por defecto de cada decisión, conciliar aristas con la fuente y reenviar al paso 50.')
             else '{}'::jsonb end,
      'server_assertions','[]'::jsonb,
      'server_hard_fails',jsonb_build_array('server_validation_failed')
    );
  end if;

  return jsonb_build_object(
    'valid',true,
    'code','PROFILE_EXECUTION_SERVER_VALIDATED_V2',
    'details',jsonb_build_object('step_id',p_step_id,'execution_id',p_execution_id)||CASE WHEN v_j18_receipt IS NOT NULL THEN jsonb_build_object('j18_effect_readback',v_j18_receipt) ELSE '{}'::jsonb END,
    'server_assertions',jsonb_build_array('server_validated'),
    'server_hard_fails','[]'::jsonb
  );
end
$function$;
COMMIT;
