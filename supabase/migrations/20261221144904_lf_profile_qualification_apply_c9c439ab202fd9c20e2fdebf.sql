-- #6287, Train 50818476757. El complemento colisionaba con el dictamen inicial en la clave global.
-- Conservar la clave y separar solo el alcance de renovación enlazado a un PASS previo.
DO $pin$
BEGIN
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
      WHERE oid='public.lf_record_independent_review_step_v3(text,text,text,jsonb,text,text)'::regprocedure)
     IS DISTINCT FROM '7de027b34e713e87ad8876814e25962d67adc13d8ea6c272f275bb8f9b95b64f' THEN
    RAISE EXCEPTION 'T_INDEP_SOURCE_DRIFT' USING HINT='Releer la función de producción y conservar todas sus ramas.';
  END IF;
END
$pin$;

CREATE OR REPLACE FUNCTION public.lf_record_independent_review_step_v3(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text, p_evidence_ledger_execution_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'extensions'
AS $function$
declare
  x public.lf_operation_execution%rowtype;
  q public.lf_qualification_receipts%rowtype;
  tr public.lf_test_runs%rowtype;
  jr public.lf_test_judge_results%rowtype;
  subject_receipt private.lf_evidence_ledger_v1%rowtype;
  review_receipt private.lf_evidence_ledger_v1%rowtype;
  route jsonb;
  rev text;
  fp text;
  qid uuid;
  trid uuid;
  jrid uuid;
  sid bigint;
  review_receipt_id uuid;
  review_gate text:='INDEPENDENT_REVIEW';
  assertions jsonb:='[]'::jsonb;
  hard_fails jsonb:='[]'::jsonb;
  valid boolean:=true;
  code text:='OK';
  trust jsonb;
  payload jsonb;
  verdict text;
  anchor jsonb;
  step_digest text;
  required_dims jsonb;
  observed_dims jsonb;
  prior_bad integer:=0;
  c3_basis jsonb;
  c3_pair jsonb;
  c3_ids text[]:=ARRAY[]::text[];
  c3_uplift boolean:=false;
begin

  -- Explicit PROFILE transport mode on the existing CP3-permitted carrier.
  -- This is NOT an independent-review step or a new generic ledger endpoint.
  -- The envelope is resolved from the scoped producer, never from the RPC args.
  IF p_step_id='profile_native_evidence_anchor_v1' THEN
    IF p_evidence_ref IS DISTINCT FROM 'LF_PROFILE_NATIVE_EVIDENCE_TRANSPORT_V1'
       OR p_evidence_payload IS DISTINCT FROM '{"schema_version":"LF_PROFILE_NATIVE_EVIDENCE_TRANSPORT_V1"}'::jsonb
       OR session_user::text IS DISTINCT FROM (SELECT pg_get_userbyid(relowner) FROM pg_class WHERE oid='public.lf_qualification_receipts'::regclass)
       OR coalesce(current_setting('role',true),'') NOT IN ('none',session_user::text)
       OR nullif(btrim(p_execution_id),'') IS NULL
       OR nullif(btrim(p_evidence_ledger_execution_id),'') IS NULL
       OR nullif(btrim(p_actor_execution_id),'') IS NULL
    THEN RAISE EXCEPTION 'PROFILE_NATIVE_TRANSPORT_AUTHORITY_REQUIRED'; END IF;
    DECLARE
      p_producer text:=p_execution_id;
      p_ledger text:=p_evidence_ledger_execution_id;
      p_train text:=p_actor_execution_id;
      p public.lf_operation_execution%rowtype; l public.lf_operation_execution%rowtype; e jsonb; payload jsonb; v jsonb; kind text; cap text; k text; digest text; scope jsonb; creation text; ref text; head text; method text;
    BEGIN
      SELECT * INTO p FROM public.lf_operation_execution WHERE execution_id=p_producer FOR SHARE;
      IF NOT FOUND OR p.status NOT IN ('IN_PROGRESS','COMPLETED') OR p.operation_code IS DISTINCT FROM 'ORQUESTACION_PIPELINE_LF' OR p.target_type IS DISTINCT FROM 'PERFIL' THEN RAISE EXCEPTION 'PROFILE_EVIDENCE_PRODUCER_REQUIRED'; END IF;
      e:=p.manifest->'profile_evidence'; payload:=e->'receipt_payload'; v:=e->'verification_payload';
      kind:=e->>'receipt_kind'; creation:=e->>'creation_execution_id'; ref:=e->>'subject_ref'; head:=e->>'source_head_sha'; method:=e->>'verification_method';
      IF kind='PROFILE_CREATION_SOURCE' THEN cap:='CURRENTNESS_AUTHORITY'; k:='integral_delivery_binding';
      ELSIF kind='PROFILE_CASE_EXECUTION' THEN cap:='EVIDENCE_LEDGER'; k:='profile_case_binding';
      ELSIF kind='PROFILE_NATIVE_QUALITY_PACK' THEN cap:='EVIDENCE_LEDGER'; k:='profile_judge_binding';
      ELSIF kind='PROFILE_FORMALIZATION_AUTHORIZATION' THEN cap:='AUTHORITY_READBACK'; k:='profile_formalization_binding';
      ELSIF kind='PROFILE_ADMISSION_CANARY' THEN cap:='CONSUMER_ADMISSION'; k:='profile_canary_binding';
      ELSIF kind='PROFILE_SOURCE_CURRENTNESS' THEN cap:='CURRENTNESS_AUTHORITY'; k:='profile_source_binding';
      ELSIF kind='PROFILE_ROUTER_SELECTION' THEN cap:='CONSUMER_ADMISSION'; k:='router_context';
      ELSE RAISE EXCEPTION 'PROFILE_EVIDENCE_KIND_UNSUPPORTED'; END IF;
      IF private.lf_profile_support_train_v1(p_train,'EVIDENCE') IS NOT TRUE
      AND NOT (kind='PROFILE_SOURCE_CURRENTNESS' AND private.lf_profile_support_train_v1(p_train,'FORMALIZATION') IS TRUE)
      THEN RAISE EXCEPTION 'PROFILE_EVIDENCE_TRAIN_REQUIRED'; END IF;
      IF e->>'schema_version' IS DISTINCT FROM 'LF_PROFILE_NATIVE_PRODUCER_ENVELOPE_V1' OR jsonb_typeof(payload->k) IS DISTINCT FROM 'object'
      OR payload->>'creation_execution_id' IS DISTINCT FROM creation OR p.manifest->>'capability_code' IS DISTINCT FROM cap
      OR p.target_code IS DISTINCT FROM split_part(ref,'/',1)
      OR coalesce(head,'') !~ '^[0-9a-f]{40}$' OR nullif(ref,'') IS NULL OR nullif(creation,'') IS NULL
      OR v->'provider_readback_verified' IS DISTINCT FROM 'true'::jsonb OR v->'digest_recomputed' IS DISTINCT FROM 'true'::jsonb
      OR coalesce(v->>'provider_result_sha256','') !~ '^[0-9a-f]{64}$' OR nullif(btrim(v->>'provider_result_ref'),'') IS NULL
      OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution c WHERE c.execution_id=creation AND c.operation_code='CREACION_PERFIL_LF'
      AND c.target_type='PERFIL' AND c.status='CONTROLLED_READ_ONLY_PASS' AND c.target_code=split_part(ref,'/',1)
      AND public.lf_creacion_perfil_lf_no_close_gate(c.execution_id)->>'verdict'='PASS_CLEAN')
      THEN RAISE EXCEPTION 'PROFILE_EVIDENCE_ENVELOPE_INVALID'; END IF;
      IF kind IN ('PROFILE_CREATION_SOURCE','PROFILE_SOURCE_CURRENTNESS') AND e->>'provider' IS DISTINCT FROM 'GITHUB'
      THEN RAISE EXCEPTION 'PROFILE_EVIDENCE_GITHUB_READBACK_REQUIRED'; END IF;
      IF kind='PROFILE_CREATION_SOURCE' THEN digest:=payload#>>'{integral_delivery_binding,artifact_sha256}';
      ELSE digest:=encode(extensions.digest(convert_to((payload->k)::text,'UTF8'),'sha256'),'hex'); END IF;
      IF coalesce(digest,'') !~ '^[0-9a-f]{64}$' OR e->>'subject_sha256' IS DISTINCT FROM digest THEN RAISE EXCEPTION 'PROFILE_EVIDENCE_DIGEST_MISMATCH'; END IF;
      SELECT * INTO l FROM public.lf_operation_execution WHERE execution_id=p_ledger FOR SHARE;
      IF NOT FOUND OR l.status IS DISTINCT FROM 'IN_PROGRESS' OR p_producer=p_ledger OR p_producer=creation
      OR l.operation_code IS DISTINCT FROM 'ORQUESTACION_PIPELINE_LF' OR l.target_type IS DISTINCT FROM 'PERFIL' OR l.target_code IS DISTINCT FROM p.target_code
      OR l.manifest->>'capability_code' IS DISTINCT FROM 'EVIDENCE_LEDGER'
      OR l.manifest->>'orchestrator_execution_id' IS DISTINCT FROM p.manifest->>'orchestrator_execution_id'
      OR l.manifest->>'plan_digest' IS DISTINCT FROM p.manifest->>'plan_digest'
      OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution o JOIN public.lf_operation_registry ro ON ro.operation_code=o.operation_code
      WHERE o.execution_id=p.manifest->>'orchestrator_execution_id' AND o.operation_code='ORQUESTACION_PIPELINE_LF' AND o.status='IN_PROGRESS'
      AND ro.operation_family='ORCHESTRATION' AND ro.lifecycle_state_code='OP_OPERATIONAL')
      THEN RAISE EXCEPTION 'PROFILE_EVIDENCE_LEDGER_CROSSBIND'; END IF;
      scope:=private.lf_profile_evidence_scope_v1(creation,p_producer,cap,kind,ref,digest,head);
      IF EXISTS(SELECT 1 FROM (VALUES(p_producer,cap),(p_ledger,'EVIDENCE_LEDGER')) dispatch_member(id,capability)
      WHERE NOT EXISTS(SELECT 1 FROM private.lf_orchestrator_dispatch_receipts_v1 d
      JOIN public.lf_capability_binding b ON b.execution_id=d.consumer_execution_id AND b.capability_code=d.capability_code
      JOIN public.lf_capability_current c ON c.capability_code=b.capability_code AND c.version=b.bound_version AND c.manifest_sha256=b.bound_manifest_sha256
      WHERE d.consumer_execution_id=dispatch_member.id AND d.capability_code=dispatch_member.capability AND d.orchestrator_execution_id=p.manifest->>'orchestrator_execution_id'
      AND d.plan_digest=p.manifest->>'plan_digest' AND d.dispatch_scope=scope AND d.issued_by_execution_id=d.orchestrator_execution_id
      AND b.binding_state IN ('BOUND','PINNED')))
      THEN RAISE EXCEPTION 'PROFILE_EVIDENCE_DISPATCH_REQUIRED'; END IF;
      RETURN public.fn_lf_evidence_ledger_anchor_v1(p_producer,cap,kind,kind,'PERFIL',ref,digest,head,e->>'authority_ref',
      e->>'resolver_id',e->>'provider',e->>'provider_ref',method,'VERIFIED',v,payload,p_ledger);
    END;
  END IF;
  if p_evidence_payload is null or jsonb_typeof(p_evidence_payload)<>'object' then
    return jsonb_build_object('outcome','BLOCKED','code','EVIDENCE_PAYLOAD_INVALID','durable',false);
  end if;
  select * into x from public.lf_operation_execution where execution_id=p_execution_id for update;
  if not found or x.operation_code<>'REVISION_INDEPENDIENTE_ESTRATEGIA_LF' or x.status<>'IN_PROGRESS' then
    return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_IDENTITY_INVALID','durable',false);
  end if;
  if nullif(btrim(coalesce(x.target_type,'')),'') is null then
    return jsonb_build_object('outcome','BLOCKED','code','SUBJECT_TYPE_MISSING','durable',false);
  end if;
  if x.manifest->>'producer_execution_id'=p_execution_id then
    return jsonb_build_object('outcome','BLOCKED','code','BUILDER_REVIEWER_NOT_INDEPENDENT','durable',false);
  end if;

  payload:=p_evidence_payload;

  if x.target_type='STRATEGY' then
    begin
      qid:=(x.manifest->>'qualification_id')::uuid;
      trid:=(x.manifest->>'test_run_id')::uuid;
      sid:=(x.manifest->>'snapshot_id')::bigint;
    exception when others then
      return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_MANIFEST_BINDING_INVALID','durable',false);
    end;
    rev:=public.lf_strategy_revision_sha256_v1(sid);
    fp:=public.lf_required_test_suite_fingerprint_v1('STRATEGY',x.target_code);
    select * into q from public.lf_qualification_receipts where qualification_id=qid;
    select * into tr from public.lf_test_runs where test_run_id=trid;
  else
    begin review_receipt_id:=nullif(x.manifest->>'review_receipt_id','')::uuid; exception when others then review_receipt_id:=null; end;
    select * into subject_receipt from private.lf_evidence_ledger_v1
    where receipt_id=(x.manifest->>'subject_receipt_id')::uuid;
    if not found or subject_receipt.verification_state<>'VERIFIED'
       or subject_receipt.subject_type<>x.target_type
       or subject_receipt.subject_ref<>x.target_code
       or subject_receipt.subject_sha256<>x.manifest->>'subject_sha256'
       or subject_receipt.source_head_sha<>x.manifest->>'source_head_sha' then
      valid:=false; code:='SUBJECT_PROVIDER_BOUND_RECEIPT_INVALID'; hard_fails:=hard_fails||'"subject_stale"'::jsonb;
    end if;
  end if;

  -- A renewal scope supplements one completed review of the same producer and snapshot.
  if x.target_type='PERFIL' and x.manifest->>'review_scope'='RENEWAL_SCOPE'
     and p_step_id in ('judge_record','report_output')
     and exists (
       select 1 from private.lf_evidence_ledger_v1 r
       join public.lf_operation_execution e on e.execution_id=r.execution_id
       where r.receipt_id::text=x.manifest->>'initial_review_receipt_id'
         and r.capability_code='INDEPENDENT_ASSURANCE' and r.gate_code='INDEPENDENT_REVIEW'
         and r.receipt_kind='INDEPENDENT_REVIEW_RECEIPT' and r.verification_state='VERIFIED'
         and r.verified_at is not null and r.receipt_payload->>'verdict'='PASS'
         and r.subject_type=x.target_type and r.subject_ref=x.target_code
         and r.subject_sha256=subject_receipt.subject_sha256 and r.source_head_sha=subject_receipt.source_head_sha
         and e.operation_code=x.operation_code and e.status='COMPLETED' and e.completed_at is not null
         and e.manifest->>'producer_execution_id'=x.manifest->>'producer_execution_id'
         and e.manifest->>'subject_receipt_id'=subject_receipt.receipt_id::text
     ) then
    review_gate:='PROFILE_RENEWAL_SCOPE';
  end if;

  if p_step_id='route_bind' then
    if x.target_type='STRATEGY' then
      route:=public.lf_router_resolve_v1('revision independiente de qualification de estrategia',null,'STRATEGY_INDEPENDENT_REVIEW','STRATEGY','ROUTER');
      if route->>'status'='READY_TO_EXECUTE' then assertions:=assertions||'"entry_ready"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"entry_invalid"'::jsonb; code:='ROUTE_INVALID'; end if;
      if route->>'operation_code'='REVISION_INDEPENDIENTE_ESTRATEGIA_LF' then assertions:=assertions||'"operation_exact"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"entry_invalid"'::jsonb; code:='OPERATION_MISMATCH'; end if;
      payload:=payload||jsonb_build_object('entry_receipt',route,'operation_code','REVISION_INDEPENDIENTE_ESTRATEGIA_LF');
    else
      if exists (
        select 1 from public.lf_capability_binding b
        join public.lf_capability_current c on c.capability_code=b.capability_code
        where b.execution_id=p_execution_id and b.capability_code='INDEPENDENT_ASSURANCE'
          and b.bound_manifest_sha256=c.manifest_sha256 and b.binding_state in ('BOUND','PINNED')
      ) then assertions:=assertions||'"entry_ready"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"entry_invalid"'::jsonb; code:='CAPABILITY_BINDING_NOT_CURRENT'; end if;
      assertions:=assertions||'"operation_exact"'::jsonb;
      payload:=payload||jsonb_build_object('entry_receipt',x.manifest->'capability_binding_receipt','operation_code','REVISION_INDEPENDIENTE_ESTRATEGIA_LF');
    end if;

  elsif p_step_id='target_currentness' then
    if x.target_type='STRATEGY' then
      if q.qualification_id=qid and q.subject_code=x.target_code and q.lifecycle_state_code='QUAL_QUALIFYING' then assertions:=assertions||'"subject_bound"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"subject_stale"'::jsonb; code:='QUALIFICATION_NOT_BOUND'; end if;
      if rev=x.manifest->>'revision_sha256' and q.revision_sha256=rev then assertions:=assertions||'"subject_revision_current"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"subject_stale"'::jsonb; code:='REVISION_STALE'; end if;
      if fp=x.manifest->>'suite_set_fingerprint' and q.suite_set_fingerprint=fp then assertions:=assertions||'"authority_current"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"subject_stale"'::jsonb; code:='SUITE_FINGERPRINT_STALE'; end if;
      if tr.test_run_id=trid and tr.status='REVIEW_REQUIRED' and tr.test_code='A03' and tr.input_payload->>'probe_code'='INDEPENDENT_REVIEW' and tr.suite_run_id=any(q.suite_run_ids) then assertions:=assertions||'"review_required"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"subject_stale"'::jsonb; code:='TEST_NOT_REVIEW_REQUIRED'; end if;
      payload:=payload||jsonb_build_object('subject_type','STRATEGY','subject_ref',x.target_code,'subject_sha256',rev,'authority_ref','supabase://public/lf_qualification_receipts/'||qid::text,'currentness_ref','supabase://public/lf_test_runs/'||trid::text);
    else
      if valid then assertions:=assertions||'"subject_bound"'::jsonb||'"subject_revision_current"'::jsonb||'"authority_current"'::jsonb; end if;
      if coalesce((x.manifest->>'review_required')::boolean,false) then assertions:=assertions||'"review_required"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"subject_stale"'::jsonb; code:='REVIEW_NOT_REQUIRED_BY_CONTRACT'; end if;
      payload:=payload||jsonb_build_object('subject_type',x.target_type,'subject_ref',x.target_code,'subject_sha256',x.manifest->>'subject_sha256','authority_ref',subject_receipt.authority_ref,'currentness_ref','supabase://private/lf_evidence_ledger_v1/'||subject_receipt.receipt_id::text);
    end if;

  elsif p_step_id='semantic_review' then
    verdict:=upper(coalesce(payload->>'verdict',''));
    if verdict in ('PASS','FAIL') and nullif(btrim(coalesce(payload->>'rationale_summary','')),'') is not null
       and payload->>'review_type' in ('INDEPENDENT_REVIEW','INDEPENDENT_HOLDOUT') then assertions:=assertions||'"review_receipt_shape_valid"'::jsonb||'"verdict_allowed"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"review_receipt_invalid"'::jsonb; code:='REVIEW_RECEIPT_INVALID'; end if;
    if payload->>'review_context'='INDEPENDENT_OPERATION_CONTEXT' then assertions:=assertions||'"review_context_independent"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"review_receipt_invalid"'::jsonb; code:='REVIEW_CONTEXT_INVALID'; end if;
    if jsonb_typeof(payload->'evidence_refs')='array' and jsonb_array_length(payload->'evidence_refs')>0 then assertions:=assertions||'"evidence_refs_present"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"review_receipt_invalid"'::jsonb; code:='REVIEW_EVIDENCE_MISSING'; end if;
    if x.target_type<>'STRATEGY' then
      required_dims:=coalesce(x.manifest->'required_dimensions','[]'::jsonb);
      observed_dims:=coalesce(payload->'utility_dimensions_checked','[]'::jsonb);
      if jsonb_typeof(observed_dims)<>'array' or not (observed_dims @> required_dims and required_dims @> observed_dims) then
        valid:=false; hard_fails:=hard_fails||'"review_receipt_invalid"'::jsonb; code:='UTILITY_DIMENSIONS_INCOMPLETE';
      end if;
    end if;

    -- PE10_C3: enforce semantic RAW comparisons for a favorable claim.
    -- FAIL still records normally. This checks reviewer payload consistency,
    -- not origin, reviewer independence, or genuine expert improvement.
    if x.target_type='PROFILE_EVOLUTION_CUTOVER' and verdict='PASS' then
      c3_basis:=payload->'semantic_behavior_basis';
      c3_uplift:=false;
      c3_ids:=ARRAY[]::text[];
      if jsonb_typeof(c3_basis) IS DISTINCT FROM 'object'
         or c3_basis->>'schema' IS DISTINCT FROM 'PE10_C3_MATCHED_BEHAVIOR_BASIS_V1'
         or jsonb_typeof(c3_basis->'critical_regressions') IS DISTINCT FROM 'number'
         or c3_basis->>'critical_regressions' IS DISTINCT FROM '0'
         or jsonb_typeof(c3_basis->'matched_pairs') IS DISTINCT FROM 'array' then
        valid:=false;
        code:='SEMANTIC_BEHAVIOR_BASIS_INVALID';
        hard_fails:=hard_fails||'"review_receipt_invalid"'::jsonb;
      elsif jsonb_array_length(c3_basis->'matched_pairs') not between 1 and 100 then
        valid:=false;
        code:='SEMANTIC_PAIR_COUNT_INVALID';
        hard_fails:=hard_fails||'"review_receipt_invalid"'::jsonb;
      elsif jsonb_typeof(payload->'evidence_refs') IS DISTINCT FROM 'array' then
        valid:=false;
        code:='SEMANTIC_EVIDENCE_REFS_INVALID';
        hard_fails:=hard_fails||'"review_receipt_invalid"'::jsonb;
      else
        for c3_pair in select value from jsonb_array_elements(c3_basis->'matched_pairs') loop
          if jsonb_typeof(c3_pair) IS DISTINCT FROM 'object'
             or nullif(btrim(coalesce(c3_pair->>'case_id','')),'') is null
             or (c3_pair->>'case_id')=any(c3_ids)
             or nullif(btrim(coalesce(c3_pair->>'baseline_raw_ref','')),'') is null
             or nullif(btrim(coalesce(c3_pair->>'candidate_raw_ref','')),'') is null
             or nullif(btrim(coalesce(c3_pair->>'review_evidence_ref','')),'') is null
             or c3_pair->>'baseline_raw_ref'=c3_pair->>'candidate_raw_ref'
             or coalesce(c3_pair->>'outcome','') not in ('IMPROVED','PRESERVED','REGRESSION')
             or jsonb_typeof(c3_pair->'critical') IS DISTINCT FROM 'boolean'
             or (c3_pair->>'critical'='true' and c3_pair->>'outcome'='REGRESSION')
             or not (payload->'evidence_refs' @> jsonb_build_array(c3_pair->>'baseline_raw_ref'))
             or not (payload->'evidence_refs' @> jsonb_build_array(c3_pair->>'candidate_raw_ref'))
             or not (payload->'evidence_refs' @> jsonb_build_array(c3_pair->>'review_evidence_ref')) then
            valid:=false;
            code:='SEMANTIC_PAIR_PROVENANCE_OR_REGRESSION_INVALID';
            hard_fails:=hard_fails||'"review_receipt_invalid"'::jsonb;
            exit;
          end if;
          c3_ids:=array_append(c3_ids,c3_pair->>'case_id');
          if c3_pair->>'outcome'='IMPROVED' then c3_uplift:=true; end if;
        end loop;
        if valid and not c3_uplift then
          valid:=false;
          code:='SEMANTIC_NO_OBSERVED_IMPROVEMENT';
          hard_fails:=hard_fails||'"review_receipt_invalid"'::jsonb;
        elsif valid then
          assertions:=assertions||'"semantic_behavior_basis_present"'::jsonb;
        end if;
      end if;
    end if;

  elsif p_step_id='judge_record' then
    if x.target_type='STRATEGY' then
      begin jrid:=coalesce(nullif(payload->>'judge_result_id',''),x.checkpoint_payload->>'judge_result_id')::uuid; exception when others then jrid:=null; end;
      if jrid is not null then select * into jr from public.lf_test_judge_results where judge_result_id=jrid; end if;
      if jr.judge_result_id=jrid then assertions:=assertions||'"review_record_persisted"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"review_record_invalid"'::jsonb; code:='JUDGE_NOT_FOUND'; end if;
      if jr.test_run_id=trid and jr.created_by_execution_id=p_execution_id and jr.metadata->>'reviewer_execution_id'=p_execution_id then assertions:=assertions||'"review_record_bound"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"review_record_invalid"'::jsonb; code:='JUDGE_BINDING_INVALID'; end if;
      if jr.verdict=upper(coalesce(x.checkpoint_payload->>'verdict','')) then assertions:=assertions||'"review_verdict_matches"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"review_record_invalid"'::jsonb; code:='JUDGE_VERDICT_MISMATCH'; end if;
      payload:=payload||jsonb_build_object('review_record_ref','supabase://public/lf_test_judge_results/'||jrid::text,'verdict',jr.verdict,'subject_sha256',rev);
    else
      if nullif(btrim(coalesce(p_evidence_ledger_execution_id,'')),'') is null then return jsonb_build_object('outcome','BLOCKED','code','EVIDENCE_LEDGER_EXECUTION_REQUIRED','durable',false); end if;
      select encode(extensions.digest(convert_to(jsonb_build_object('execution_id',p_execution_id,'semantic_step',evidence_payload)::text,'UTF8'),'sha256'),'hex') into step_digest
      from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='semantic_review' and status='STEP_PASS_WITH_EVIDENCE';
      if step_digest is null then return jsonb_build_object('outcome','BLOCKED','code','SEMANTIC_REVIEW_STEP_NOT_CLEAN','durable',false); end if;
      verdict:=upper(coalesce((select evidence_payload->>'verdict' from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='semantic_review'),''));
      anchor:=public.fn_lf_evidence_ledger_anchor_v1(
        p_execution_id,'INDEPENDENT_ASSURANCE',review_gate,'REVIEW_DECISION',
        x.target_type,x.target_code,x.manifest->>'subject_sha256',x.manifest->>'source_head_sha',
        subject_receipt.authority_ref,'LF_SUPABASE_READBACK_V1','SUPABASE',
        'supabase://public/lf_operation_execution/'||p_execution_id,
        'SUPABASE_SQL_READBACK_PLUS_DB_DIGEST','VERIFIED',
        jsonb_build_object('operation_code',x.operation_code,'semantic_step_sha256',step_digest,'reviewer_execution_id',p_execution_id,'producer_execution_id',x.manifest->>'producer_execution_id','provider_readback_verified',true,'digest_recomputed',true),
        jsonb_build_object('verdict',verdict,'semantic_step_sha256',step_digest,'evidence_refs',(select evidence_payload->'evidence_refs' from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='semantic_review')),
        p_evidence_ledger_execution_id
      );
      review_receipt_id:=(anchor->>'receipt_id')::uuid;
      if coalesce(anchor->>'verification_state','')<>'VERIFIED' then valid:=false; hard_fails:=hard_fails||'"review_record_invalid"'::jsonb; code:='REVIEW_RECORD_NOT_VERIFIED'; else assertions:=assertions||'"review_record_persisted"'::jsonb||'"review_record_bound"'::jsonb||'"review_verdict_matches"'::jsonb; end if;
      update public.lf_operation_execution set checkpoint_payload=coalesce(checkpoint_payload,'{}'::jsonb)||jsonb_build_object('review_record_receipt_id',review_receipt_id::text,'verdict',verdict),updated_at=clock_timestamp(),updated_by_execution_id=p_actor_execution_id where execution_id=p_execution_id;
      payload:=payload||jsonb_build_object('review_record_ref','supabase://private/lf_evidence_ledger_v1/'||review_receipt_id::text,'verdict',verdict,'subject_sha256',x.manifest->>'subject_sha256');
    end if;

  elsif p_step_id='reviewer_readback' then
    if x.target_type='STRATEGY' then
      begin jrid:=coalesce(nullif(payload->>'judge_result_id',''),x.checkpoint_payload->>'judge_result_id')::uuid; exception when others then jrid:=null; end;
      if jrid is not null then select * into jr from public.lf_test_judge_results where judge_result_id=jrid; end if;
      if jr.judge_result_id=jrid and jr.test_run_id=trid and jr.created_by_execution_id=p_execution_id then assertions:=assertions||'"review_record_readback"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"readback_invalid"'::jsonb; code:='JUDGE_READBACK_INVALID'; end if;
      if rev=x.manifest->>'revision_sha256' and fp=x.manifest->>'suite_set_fingerprint' and q.lifecycle_state_code='QUAL_QUALIFYING' then assertions:=assertions||'"subject_still_current"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"readback_invalid"'::jsonb; code:='TARGET_STALE_AT_READBACK'; end if;
      if tr.status='REVIEW_REQUIRED' then assertions:=assertions||'"review_still_required"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"readback_invalid"'::jsonb; code:='TEST_STATE_CHANGED_BEFORE_FINALIZE'; end if;
      payload:=payload||jsonb_build_object('review_record_ref','supabase://public/lf_test_judge_results/'||jrid::text,'subject_sha256',rev,'authority_readback_ref','supabase://public/lf_qualification_receipts/'||qid::text);
    else
      begin review_receipt_id:=(x.checkpoint_payload->>'review_record_receipt_id')::uuid; exception when others then review_receipt_id:=null; end;
      if review_receipt_id is not null then select * into review_receipt from private.lf_evidence_ledger_v1 where receipt_id=review_receipt_id; end if;
      if review_receipt.receipt_id=review_receipt_id and review_receipt.verification_state='VERIFIED' and review_receipt.execution_id=p_execution_id then assertions:=assertions||'"review_record_readback"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"readback_invalid"'::jsonb; code:='REVIEW_RECORD_READBACK_INVALID'; end if;
      if subject_receipt.verification_state='VERIFIED' and subject_receipt.subject_sha256=x.manifest->>'subject_sha256' and subject_receipt.source_head_sha=x.manifest->>'source_head_sha' then assertions:=assertions||'"subject_still_current"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"readback_invalid"'::jsonb; code:='SUBJECT_STALE_AT_READBACK'; end if;
      if coalesce((x.manifest->>'review_required')::boolean,false) then assertions:=assertions||'"review_still_required"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"readback_invalid"'::jsonb; code:='REVIEW_REQUIREMENT_CHANGED'; end if;
      payload:=payload||jsonb_build_object('review_record_ref','supabase://private/lf_evidence_ledger_v1/'||review_receipt_id::text,'subject_sha256',x.manifest->>'subject_sha256','authority_readback_ref','supabase://private/lf_evidence_ledger_v1/'||subject_receipt.receipt_id::text);
    end if;

  elsif p_step_id='report_output' then
    select count(*) into prior_bad
    from public.lf_operation_steps s
    left join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id
    left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_order=s.step_order and b.step_id=s.step_id and b.status='ACTIVE_ENFORCEMENT'
    where s.operation_code='REVISION_INDEPENDIENTE_ESTRATEGIA_LF' and s.required and s.active and s.step_id<>'report_output'
      and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);
    if prior_bad=0 then assertions:=assertions||'"all_prior_clean"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"completion_invalid"'::jsonb; code:='PRIOR_STEPS_NOT_CLEAN'; end if;

    if x.target_type='STRATEGY' then
      begin jrid:=coalesce(nullif(payload->>'judge_result_id',''),x.checkpoint_payload->>'judge_result_id')::uuid; exception when others then jrid:=null; end;
      if jrid is not null then select * into jr from public.lf_test_judge_results where judge_result_id=jrid; end if;
      if jr.judge_result_id=jrid and jr.created_by_execution_id=p_execution_id then assertions:=assertions||'"reviewer_ready_to_complete"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"completion_invalid"'::jsonb; code:='JUDGE_NOT_BOUND_AT_COMPLETION'; end if;
      if rev=x.manifest->>'revision_sha256' and fp=x.manifest->>'suite_set_fingerprint' and q.lifecycle_state_code='QUAL_QUALIFYING' and tr.status='REVIEW_REQUIRED' then assertions:=assertions||'"subject_still_current"'::jsonb||'"authority_readback_present"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"completion_invalid"'::jsonb; code:='TARGET_STALE_AT_COMPLETION'; end if;
      payload:=payload||jsonb_build_object('review_receipt',coalesce(payload->'review_receipt',jsonb_build_object('judge_result_id',jrid::text,'verdict',jr.verdict)),'authority_readback',jsonb_build_object('qualification_id',qid::text,'test_run_id',trid::text,'revision_sha256',rev,'suite_set_fingerprint',fp),'next_gate',coalesce(payload->'next_gate','QUALIFICATION_FRAMEWORK'));
    else
      if nullif(btrim(coalesce(p_evidence_ledger_execution_id,'')),'') is null then return jsonb_build_object('outcome','BLOCKED','code','EVIDENCE_LEDGER_EXECUTION_REQUIRED','durable',false); end if;
      begin review_receipt_id:=(x.checkpoint_payload->>'review_record_receipt_id')::uuid; exception when others then review_receipt_id:=null; end;
      if review_receipt_id is not null then select * into review_receipt from private.lf_evidence_ledger_v1 where receipt_id=review_receipt_id; end if;
      if review_receipt.receipt_id=review_receipt_id and review_receipt.verification_state='VERIFIED' then assertions:=assertions||'"reviewer_ready_to_complete"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"completion_invalid"'::jsonb; code:='REVIEW_RECORD_NOT_READY'; end if;
      if subject_receipt.verification_state='VERIFIED' and subject_receipt.subject_sha256=x.manifest->>'subject_sha256' and subject_receipt.source_head_sha=x.manifest->>'source_head_sha' then assertions:=assertions||'"subject_still_current"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"completion_invalid"'::jsonb; code:='SUBJECT_STALE_AT_COMPLETION'; end if;
      if valid then
        anchor:=public.fn_lf_evidence_ledger_anchor_v1(
          p_execution_id,'INDEPENDENT_ASSURANCE',review_gate,'INDEPENDENT_REVIEW_RECEIPT',
          x.target_type,x.target_code,x.manifest->>'subject_sha256',x.manifest->>'source_head_sha',
          subject_receipt.authority_ref,'LF_SUPABASE_READBACK_V1','SUPABASE',
          'supabase://public/lf_operation_execution/'||p_execution_id,
          'SUPABASE_SQL_READBACK_PLUS_DB_DIGEST','VERIFIED',
          jsonb_build_object('operation_code',x.operation_code,'review_record_receipt_id',review_receipt_id::text,'reviewer_execution_id',p_execution_id,'producer_execution_id',x.manifest->>'producer_execution_id','provider_readback_verified',true,'digest_recomputed',true),
          jsonb_build_object('verdict',review_receipt.receipt_payload->>'verdict','review_record_receipt_id',review_receipt_id::text,'evidence_refs',review_receipt.receipt_payload->'evidence_refs','next_gate','AUTHORITY_READBACK'),
          p_evidence_ledger_execution_id
        );
        if coalesce(anchor->>'verification_state','')='VERIFIED' then assertions:=assertions||'"authority_readback_present"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"completion_invalid"'::jsonb; code:='FINAL_REVIEW_RECEIPT_NOT_VERIFIED'; end if;
        payload:=payload||jsonb_build_object('review_receipt',anchor,'evidence_refs',review_receipt.receipt_payload->'evidence_refs','authority_readback',jsonb_build_object('subject_receipt_id',subject_receipt.receipt_id::text,'review_record_receipt_id',review_receipt_id::text,'final_receipt_id',anchor->>'receipt_id','verification_state',anchor->>'verification_state'),'next_gate','AUTHORITY_READBACK');
      end if;
    end if;
  else
    return jsonb_build_object('outcome','BLOCKED','code','STEP_NOT_SUPPORTED','durable',false);
  end if;

  trust:=jsonb_build_object(
    'valid',valid,'code',code,'server_assertions',assertions,'server_hard_fails',hard_fails,
    'details',jsonb_build_object('subject_type',x.target_type,'subject_ref',x.target_code,'subject_sha256',coalesce(x.manifest->>'subject_sha256',rev))
  );

  return public.lf_record_operation_step_core_v1(
    p_execution_id,p_step_id,p_evidence_ref,payload,p_actor_execution_id,
    'REVISION_INDEPENDIENTE_ESTRATEGIA_LF',x.target_type,
    'ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT',trust,true,'lf_record_independent_review_step_v3'
  );
end
$function$;

-- #6231. Reutiliza el snapshot verificado y enlaza la decisión inicial de #6286.
DO $review$
DECLARE
  profile_id constant text := 'PERFIL-PROCESS-ARCHITECT-LF';
  producer constant text := 'EXEC-SKILL-5DC784B9831AFD01';
  rev constant text := 'ef09e8486407bf91701ee559bf8951f6f2e7d9ac5b1035a1f16a34f4fa232148';
  head_sha constant text := '6583139a3b80898ff4fc7cbffce3f1d65f5617e2';
  profile_tree constant text := '8a7d1adf97aa076f3c039265fde8af0b774d5c8a';
  evidence constant text := 'https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6231#issuecomment-7914615857';
  ledger_uri constant text := 'supabase://private/lf_evidence_ledger_v1/';
  dims constant jsonb := '["suite_reuse","affected_checks","isolated_canary"]';
  plan_hash constant text := encode(sha256(convert_to(rev||':'||evidence,'UTF8')),'hex');
  orch constant text := 'EXEC-SCOPE6231-ORCH-'||left(plan_hash,20);
  led constant text := 'EXEC-SCOPE6231-LEDGER-'||left(plan_hash,20);
  reviewer constant text := 'EXEC-SCOPE6231-INDEP-'||left(plan_hash,20);
  key_prefix constant text := 'profile-scope:6231:'||plan_hash||':';
  op constant text := 'REVISION_INDEPENDIENTE_ESTRATEGIA_LF';
  plan jsonb; scope_data jsonb; review_manifest jsonb; res jsonb; payload jsonb;
  child text; cap_hash text; request_hash text; sid text; ref text;
  original_id uuid; subject_id uuid; decision_id uuid; final_id uuid;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('PROFILE_QUALIFICATION:'||profile_id,0));
  plan := private.lf_profile_renewal_check_v1(profile_id,producer,profile_tree);
  IF plan->>'revision_sha256' IS DISTINCT FROM rev OR plan#>>'{source_binding,merge_sha}' IS DISTINCT FROM head_sha
     OR (plan->'actions') ? 'RECOVER_EXACT_UPDATE_EVIDENCE' THEN
    RAISE EXCEPTION 'RENEWAL_SOURCE_REQUIRED' USING HINT='Releer la actualización exacta y sus siete pasos.';
  END IF;

  SELECT r.receipt_id,(e.manifest->>'subject_receipt_id')::uuid INTO STRICT original_id,subject_id
    FROM private.lf_evidence_ledger_v1 r
    JOIN public.lf_operation_execution e ON e.execution_id=r.execution_id
    WHERE r.receipt_kind='INDEPENDENT_REVIEW_RECEIPT' AND r.verification_state='VERIFIED'
      AND r.subject_type='PERFIL' AND r.subject_ref=profile_id AND r.subject_sha256=rev AND r.source_head_sha=head_sha
      AND r.receipt_payload->>'verdict'='PASS' AND e.status='COMPLETED' AND e.operation_code=op
      AND e.manifest->>'producer_execution_id'=producer AND e.manifest->>'evidence_ref'='https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6231#issuecomment-7912834229';

  IF EXISTS (SELECT FROM public.lf_operation_execution WHERE operation_code=op
             AND manifest->>'producer_execution_id'=producer AND manifest->>'evidence_ref'=evidence) THEN
    plan := private.lf_profile_renewal_scope_v1(profile_id,producer,profile_tree);
    RAISE NOTICE 'INDEPENDENT_REVIEW_RECEIPT=%',plan->>'verified_review';
    RETURN;
  END IF;

  scope_data := jsonb_build_object('subject_type','PERFIL','subject_ref',profile_id,'subject_sha256',rev,
    'source_head_sha',head_sha,'orchestrator_execution_id',orch,'plan_digest',plan_hash,
    'runtime_activation',false,'production_activation',false,'business_effect_allowed',false);
  FOREACH child IN ARRAY ARRAY[orch,led] LOOP
    res := public.fn_lf_operation_reserve_execution_v1(child,'ORQUESTACION_PIPELINE_LF','PERFIL',profile_id,
      key_prefix||child,plan_hash,orch,NULL,NULL,scope_data||jsonb_build_object(
        'producer_execution_id',reviewer,'capability_code','EVIDENCE_LEDGER','source_binding',plan->'source_binding'));
    IF res->>'status' IS DISTINCT FROM 'IN_PROGRESS' THEN RAISE EXCEPTION 'PROFILE_ADMISSION_ORCH:%',res; END IF;
  END LOOP;
  SELECT manifest_sha256 INTO STRICT cap_hash FROM public.lf_capability_current WHERE capability_code='EVIDENCE_LEDGER';
  res := public.fn_lf_orchestrator_dispatch_receipt_v1(orch,led,'EVIDENCE_LEDGER',plan_hash,
    scope_data||jsonb_build_object('producer_execution_id',reviewer,'reviewer_execution_id',reviewer,
      'provider','SUPABASE','resolver_id','LF_SUPABASE_READBACK_V1'),orch);
  res := public.fn_lf_capability_bind_from_orchestrator_v1(led,'EVIDENCE_LEDGER',cap_hash,plan_hash,(res->>'receipt_id')::uuid,orch);
  IF res->>'ready' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'PROFILE_EVIDENCE_DISPATCH_REQUIRED:%',res; END IF;

  SELECT manifest_sha256 INTO STRICT cap_hash FROM public.lf_capability_current WHERE capability_code='INDEPENDENT_ASSURANCE';
  review_manifest := scope_data||jsonb_build_object('capability_code','INDEPENDENT_ASSURANCE',
    'capability_manifest_sha256',cap_hash,'subject_receipt_id',subject_id,'producer_execution_id',producer,
    'reviewer_execution_id',reviewer,'review_required',true,'required_dimensions',dims,
    'judge','CLAUDE','mode','INDEPENDIENTE','evidence_ref',evidence,
    'review_scope','RENEWAL_SCOPE','initial_review_receipt_id',original_id);
  request_hash := encode(sha256(convert_to(review_manifest::text,'UTF8')),'hex');
  res := public.fn_lf_operation_reserve_execution_v1(reviewer,op,'PERFIL',profile_id,
    key_prefix||reviewer,request_hash,orch,NULL,NULL,review_manifest);
  res := public.fn_lf_orchestrator_dispatch_receipt_v1(orch,reviewer,'INDEPENDENT_ASSURANCE',plan_hash,review_manifest,orch);
  res := public.lf_independent_review_begin_v3(reviewer,'PERFIL',profile_id,rev,head_sha,subject_id,producer,
    cap_hash,plan_hash,(res->>'receipt_id')::uuid,request_hash,key_prefix||reviewer,orch,review_manifest);
  IF res->>'next_step' IS DISTINCT FROM 'route_bind' THEN RAISE EXCEPTION 'BLOCK_T_INDEP_REVIEW_RESERVATION:%',res; END IF;

  FOREACH sid IN ARRAY ARRAY['route_bind','target_currentness','semantic_review','judge_record','reviewer_readback','report_output'] LOOP
    CASE sid
      WHEN 'route_bind' THEN
        ref := 'supabase://public/lf_capability_binding/'||reviewer||'/INDEPENDENT_ASSURANCE';
        payload := jsonb_build_object('verified_source_receipt_id',subject_id);
      WHEN 'target_currentness' THEN
        ref := ledger_uri||subject_id;
        payload := jsonb_build_object('subject_sha256',rev,'source_head_sha',head_sha);
      WHEN 'semantic_review' THEN
        ref := evidence;
        payload := jsonb_build_object('verdict','PASS','review_type','INDEPENDENT_REVIEW',
          'review_context','INDEPENDENT_OPERATION_CONTEXT','judge','CLAUDE','mode','INDEPENDIENTE',
          'utility_dimensions_checked',dims,'rationale_summary','Claude confirmó la suite vigente y las pruebas afectadas. El canario aislado tuvo 7 de 7 resultados esperados según el productor. PASS condicionado al recibo formal PROFILE_ADMISSION_CANARY. Alcance limitado al cambio del validador.',
          'evidence_refs',jsonb_build_array(evidence,ledger_uri||original_id,ledger_uri||subject_id,
            'https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6231#issuecomment-7912834229',
            'https://github.com/cristhianlujan/claude-persona-lf-patch/blob/b770bac409bfd4c83fe6cbc0777a7e383d72a4b4/docs/harness/evidencia/renovacion_procesos_6231.json',
            'https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50566787078',
            'supabase://public/lf_qualification_receipts/5583c06f-0f7e-4ac8-bf8f-f3a47d2decfd',
            'lf://renewal/'||rev||'/reuse/5583c06f-0f7e-4ac8-bf8f-f3a47d2decfd',
            'lf://renewal/'||rev||'/affected/pass/5ba81ad42fbc0e3c1cdd1f6ef2216dd8d54665af3a7f961f99e582731e1076c0',
            'lf://renewal/'||rev||'/canary/pass'));
      WHEN 'judge_record' THEN
        ref := 'supabase://public/lf_operation_execution/'||reviewer||'/semantic_review';
        payload := jsonb_build_object('verdict','PASS','subject_sha256',rev);
      WHEN 'reviewer_readback' THEN
        SELECT (checkpoint_payload->>'review_record_receipt_id')::uuid INTO STRICT decision_id
          FROM public.lf_operation_execution WHERE execution_id=reviewer;
        ref := ledger_uri||decision_id;
        payload := jsonb_build_object('review_record_ref',ref,'authority_readback_ref',ledger_uri||subject_id,'subject_sha256',rev);
      WHEN 'report_output' THEN
        ref := 'supabase://public/lf_operation_execution/'||reviewer||'/report_output';
        payload := jsonb_build_object('evidence_refs',jsonb_build_array(evidence,ledger_uri||decision_id),'blocking_codes','[]'::jsonb);
    END CASE;
    res := public.lf_record_independent_review_step_v3(reviewer,sid,ref,payload,reviewer,
      CASE WHEN sid IN ('judge_record','report_output') THEN led END);
    IF res->>'status' IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE' THEN
      RAISE EXCEPTION 'BLOCK_T_INDEP_REVIEW_STEP:% %',sid,res USING HINT='Releer el paso y su evidencia antes de continuar.';
    END IF;
  END LOOP;

  plan := private.lf_profile_renewal_scope_v1(profile_id,producer,profile_tree);
  final_id := (plan->>'verified_review')::uuid;
  UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=clock_timestamp(),
    checkpoint_payload=jsonb_build_object('subject_receipt_id',subject_id,'review_record_receipt_id',decision_id,
      'review_receipt_id',final_id,'effect_authority',false),updated_by_execution_id=execution_id
    WHERE execution_id IN (orch,led) AND status='IN_PROGRESS';
  plan := private.lf_profile_renewal_check_v1(profile_id,producer,profile_tree);
  RAISE NOTICE 'REVIEW_DECISION=% INDEPENDENT_REVIEW_RECEIPT=% renewal_check=% actions=%',
    decision_id,final_id,plan->>'status',plan->'actions';
END
$review$;

DO $apply$
DECLARE tr text; result jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution
 WHERE target_code ~ '^[0-9]{14}_lf_profile_qualification_apply_c9c439ab202fd9c20e2fdebf$' AND status='IN_PROGRESS'
 AND private.lf_profile_support_train_v1(execution_id,'QUALIFICATION');
 result:=private.lf_profile_renewal_emit_v1('PERFIL-PROCESS-ARCHITECT-LF','EXEC-SKILL-5DC784B9831AFD01','8a7d1adf97aa076f3c039265fde8af0b774d5c8a',tr,'QUALIFICATION');
 IF coalesce(result->>'status','') NOT IN ('QUALIFIED','READY')
 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_PENDING:%',result->'actions'
   USING HINT='Complete only the listed evidence and resume the same update.'; END IF;
END $apply$;
