-- #6045. Consume the registered IG quiz only on its own exact revision.
-- One transaction. Do not activate the binding or write qualifications.
DO $quiz_consumer$
DECLARE
  op constant text:='EJECUCION_INPUT_GOVERNANCE_LF';
  v1 constant text:='TS-IG-OP-ADMISSION-V1';
  v2 constant text:='TS-IG-OP-ADMISSION-V2';
  prior constant text:='d8fa7ac25fd0e9fb80ef3da876367f34cf44f5ec9473fcaebed647d3ec5680a8';
  old_pin constant text:='6a7ff2520973acf949452c71c422fed16e0d36970d192a83e1d204a77a4f9a8c';
  registered constant text:='e72967c4a19432139939d0ab5d4ff0f3c760335c869875704a0ac6bef71ec106';
  tr public.lf_operation_execution%rowtype;
  bound_at timestamptz:=clock_timestamp();
  suites text[];
  before_pins jsonb;
  after_pins jsonb;
  before_acl jsonb;
  after_acl jsonb;
  functions oid[]:=ARRAY[
    'public.lf_run_strategy_matrix_suite_v1(text,text,text,text,text)'::regprocedure::oid,
    'public.lf_test_suite_revision_sha256_v1(text)'::regprocedure::oid,
    'public.lf_finalize_qualification_independent_review_v1(uuid,text,jsonb)'::regprocedure::oid
  ];
  failed text[]:='{}';
BEGIN
  SELECT e.* INTO STRICT tr FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS'
    AND e.target_type='MIGRATION' AND e.target_code ~ '^[0-9]{14}_lf_ig_quiz_consumption_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.manifest->>'pr' ~ '^[1-9][0-9]*$' AND e.manifest->>'train_run_id' ~ '^[1-9][0-9]*$'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
    AND e.request_sha256 ~ '^[0-9a-f]{64}$'
    AND EXISTS (SELECT FROM public.lf_operation_execution_steps s
      WHERE s.execution_id=e.execution_id AND s.step_id='preflight' AND s.status='PASS_CLEAN')
  FOR SHARE;
  IF public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code'
     IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
    RAISE EXCEPTION 'IG_QUIZ_TRAIN_AUTHORITY_REQUIRED';
  END IF;


  IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM prior
    OR EXISTS (SELECT FROM public.lf_operation_execution WHERE status='IN_PROGRESS'
      AND (operation_code=op OR target_code=op))
    OR EXISTS (SELECT FROM public.v_lf_operation_policy_snapshot WHERE operation_code=op)
    OR EXISTS (SELECT FROM public.lf_test_suite_runs WHERE suite_code=v2)
    OR EXISTS (SELECT FROM public.lf_test_requirement_bindings b WHERE b.subject_type='OPERATION'
         AND b.subject_code IN (op,'*') AND b.status='ACTIVE' AND b.required)
    THEN failed:=array_append(failed,'IG_QUIZ_RECONCILE_OPERATION'); END IF;
  IF NOT EXISTS (SELECT FROM public.lf_test_requirement_bindings b
        JOIN public.lf_operation_execution e ON b.created_by_execution_id=e.execution_id
        JOIN public.lf_operation_execution t ON t.execution_id=e.created_by_execution_id
        WHERE b.binding_code='BIND-OP-IG-ADMISSION-V2' AND b.suite_code=v2 AND b.subject_type='OPERATION'
        AND b.subject_code=op AND b.status='CANDIDATO' AND b.required AND b.rollback_required
        AND b.min_pass_rate=1 AND b.false_pass_tolerance=0 AND NOT b.independent_review_required
        AND b.currentness_mode='EXACT_REVISION' AND b.activation_condition='{"type":"ALWAYS"}'
        AND b.characteristic_code IS NULL AND e.status='COMPLETED' AND e.target_code=op
        AND t.operation_code='ACTUALIZACION_DB_LF' AND t.status='COMPLETED'
        AND t.target_code ~ '^[0-9]{14}_lf_ig_quiz_admission_v2$'
        AND e.manifest->>'ig_quiz_receipt_sha256'=private.lf_sha256_jsonb_v1(e.manifest->'bootstrap_closure_proof')
        AND e.manifest->'bootstrap_closure_proof' @> jsonb_build_object('source_train_execution_id',t.execution_id,
             'operation_revision_sha256',prior,'predecessor_sha256',old_pin,'candidate_suite_sha256',registered,
             'runtime_activation',false,'effect_authority',false)
        FOR SHARE OF b,e,t)
    OR public.lf_test_suite_revision_sha256_v1(v2) IS DISTINCT FROM registered
    OR public.lf_test_suite_revision_sha256_v1(v1) IS DISTINCT FROM old_pin
    THEN failed:=array_append(failed,'IG_QUIZ_RECONCILE_REGISTRATION'); END IF;
  IF public.lf_strategy_matrix_engine_sha256_v1() IS DISTINCT FROM '5f1af2478631dda17e57aabb21c65cbf67065972f3727a94557f8d36018ac098' THEN
    failed:=array_append(failed,'IG_QUIZ_ENGINE_DRIFT');
  END IF;
  IF cardinality(failed)>0 THEN RAISE EXCEPTION '%',array_to_string(failed,' | '); END IF;
  SELECT array_agg(DISTINCT b.suite_code ORDER BY b.suite_code) INTO suites
    FROM public.lf_test_requirement_bindings b WHERE b.status='ACTIVE' AND b.required AND b.effective_from<=bound_at;
  SELECT jsonb_object_agg(k,public.lf_test_suite_revision_sha256_v1(k)) INTO before_pins FROM unnest(suites) k;
  SELECT jsonb_object_agg(oid::text,jsonb_build_array(proowner,proacl,prosecdef,proconfig)) INTO before_acl
    FROM pg_proc WHERE oid=ANY(functions);

  -- Scope the runner and revision boundary. Other suites keep their inputs.
DECLARE
 r constant regprocedure:='public.lf_run_strategy_matrix_suite_v1(text,text,text,text,text)';
 v constant regprocedure:='public.lf_test_suite_revision_sha256_v1(text)';
 s constant regprocedure:='public.lf_strategy_matrix_engine_sha256_v1()';
 old text:=pg_get_functiondef(r);
 rev text:=pg_get_functiondef(v);
 engine text:=pg_get_functiondef(s);
 before_pin text:=public.lf_test_suite_revision_sha256_v1('TS-IG-OP-ADMISSION-V1');
 old_clause constant text:=$old$   if c.execution_mode='INDEPENDENT_REVIEW' then$old$;
 added constant text:=$branch$   if p_suite_code='TS-IG-OP-ADMISSION-V2' and c.test_code='Q11' then
     if (p_subject_type='OPERATION' and p_subject_code='EJECUCION_INPUT_GOVERNANCE_LF'
       and c.execution_mode='NATIVE_REVIEW' and c.test_type='SEMANTIC' and c.test_order=11
       and c.input_payload @> '{"probe_code":"NATIVE_REVIEW","review_context":"SAME_CONTEXT_NON_INDEPENDENT","review_type":"QUALITY_PACK","independence_claimed":false,"exact_revision":true}'::jsonb
       and passed=10 and total=11 and failed=0 and blocked=0 and reviews=0) is true then
       st:='REVIEW_REQUIRED'; reviews:=reviews+1;
       ev:=jsonb_build_object('passed',false,'review_required',true,'probe_code','NATIVE_REVIEW',
           'review_type','QUALITY_PACK','review_context','SAME_CONTEXT_NON_INDEPENDENT','independence_claimed',false);
     else
       st:='FAIL'; failed:=failed+1;
       ev:=jsonb_build_object('passed',false,'code','IG_Q11_DETERMINISTIC_OR_SCOPE_INVALID');
     end if;
   elsif c.execution_mode='INDEPENDENT_REVIEW' then$branch$;
 guard constant text:=$guard$ if p_suite_code='TS-IG-OP-ADMISSION-V2' and (total<>11 or (failed=0 and (passed<>10 or reviews<>1 or blocked<>0))) then
   raise exception 'IG_Q11_CASESET_DRIFT';
 end if;
$guard$;
 repl text;
 first_branch text;
 raw_engine text;
 expr text;
BEGIN
 IF encode(sha256(convert_to(old,'UTF8')),'hex')<>'4a5555faf05163d01deaf225bc9bee2b1576f7a66628b9358838401433ee374c'
 OR encode(sha256(convert_to(rev,'UTF8')),'hex')<>'565f7d9567aa3876a96a0ed33a8fa80f0ab52c1fecbcda55e3f673b61e35b5d5'
 OR encode(sha256(convert_to(engine,'UTF8')),'hex')<>'3a8f2253a02aada3c9c020b834b1ff0bf11e4916f1f0835937fc51a6306ce2dd'
 THEN RAISE EXCEPTION 'IG_Q11_MATRIX_REBASE_REQUIRED'; END IF;
 repl:=replace(replace(old,old_clause,added),' update public.lf_test_suite_runs set status=',guard||' update public.lf_test_suite_runs set status=');
 IF strpos(repl,added)=0 OR strpos(repl,guard)=0 OR replace(replace(repl,added,old_clause),guard,'')<>old
 THEN RAISE EXCEPTION 'IG_Q11_MATRIX_ANCHOR'; END IF;
 EXECUTE repl;
 -- Project the two *exact* isolated edits only. Never substitute a saved digest.
 -- Any deviation in the runner remains visible in the fingerprint.
 expr:=format('CASE WHEN p.oid=%L::regprocedure AND encode(sha256(convert_to(pg_get_functiondef(p.oid),''UTF8'')),''hex'')=%L THEN replace(replace(pg_get_functiondef(p.oid),%L,%L),%L,'''') ELSE pg_get_functiondef(p.oid) END',
    'public.lf_run_strategy_matrix_suite_v1(text,text,text,text,text)',encode(sha256(convert_to(pg_get_functiondef(r),'UTF8')),'hex'),added,old_clause,guard);
 -- Preserve the existing skill-factory branch, including its additional probe hash.
 raw_engine:=substring(engine from strpos(engine,'SELECT string_agg(') for strpos(engine,'RETURN encode(')-strpos(engine,'SELECT string_agg('));
 raw_engine:=replace(replace(raw_engine,' INTO payload',' INTO source_payload'),'pg_get_functiondef(p.oid)',expr);
 rev:=replace(rev,'$function$','$revision33$');
 rev:=replace(rev,'ELSE pg_get_functiondef(p.oid) END', 'ELSE '||expr||' END');
 rev:=replace(rev,'public.lf_strategy_matrix_engine_sha256_v1(),',
    $old$encode(extensions.digest(convert_to(coalesce(source_payload,''),'UTF8'),'sha256'),'hex'),$old$);
 rev:=replace(rev,'   scoped_engine:=encode(extensions.digest(convert_to(jsonb_build_array(',
    '   '||raw_engine||E'\n   scoped_engine:=encode(extensions.digest(convert_to(jsonb_build_array(');
 first_branch:=$ig$ IF p_suite_code='TS-IG-OP-ADMISSION-V2' THEN
   scoped_engine:=encode(extensions.digest(convert_to(jsonb_build_array(
     public.lf_strategy_matrix_engine_sha256_v1(),
     pg_get_functiondef('public.lf_finalize_qualification_independent_review_v1(uuid,text,jsonb)'::regprocedure),
     pg_get_functiondef('public.lf_record_test_judge_result_v1(uuid,text,text,text,text,jsonb,text,jsonb)'::regprocedure),
     pg_get_functiondef('public.lf_run_operation_qualification_v1(text,text)'::regprocedure),
     pg_get_functiondef('private.fn_lf_typed_evidence_payload_valid_v3(text,jsonb)'::regprocedure)
   )::text,'UTF8'),'sha256'),'hex');
 ELSIF EXISTS(SELECT 1 FROM public.lf_test_suite_cases WHERE suite_code=p_suite_code$ig$;
 rev:=replace(rev,' IF EXISTS(SELECT 1 FROM public.lf_test_suite_cases WHERE suite_code=p_suite_code',first_branch);
 IF strpos(rev,first_branch)=0 OR strpos(rev,raw_engine)=0 THEN RAISE EXCEPTION 'IG_Q11_REVISION_ANCHOR'; END IF;
 EXECUTE rev;
 IF before_pin IS DISTINCT FROM public.lf_test_suite_revision_sha256_v1('TS-IG-OP-ADMISSION-V1')
 THEN RAISE EXCEPTION 'IG_Q11_UNRELATED_DRIFT'; END IF;
END;

  -- Consume only a verified same-context decision through the existing writer.
DECLARE
  fn constant regprocedure:='public.lf_finalize_qualification_independent_review_v1(uuid,text,jsonb)';
  original text:=pg_get_functiondef(fn);
  ddl text;
  anchor constant text:='  select count(*) into v_failed_suites';
  native constant text:=$native$
  -- A Quality Pack is permitted exclusively for IG V2. Never accept a V1
  -- independent result against the successor, or transfer a profile PASS.
  if exists(select from public.lf_test_suite_runs s where s.suite_run_id=any(q.suite_run_ids)
           and s.suite_code='TS-IG-OP-ADMISSION-V2') or v_review_type='QUALITY_PACK' then
    declare
      t public.lf_test_runs%rowtype;
      j public.lf_test_judge_results%rowtype;
      ev private.lf_evidence_ledger_v1%rowtype;
      decision jsonb;
      questions jsonb;
      answers jsonb;
      exact_head text;
      item jsonb;
      errors jsonb:='[]';
    begin
      if (q.subject_type='OPERATION' and q.subject_code='EJECUCION_INPUT_GOVERNANCE_LF'
          and v_review_type='QUALITY_PACK'
          and p_review_ref @> '{"review_context":"SAME_CONTEXT_NON_INDEPENDENT","independence_claimed":false,"effect_authority":false}'
          and reviewer.manifest->>'capability_code'='EVIDENCE_LEDGER'
          and p_review_ref->>'writer_execution_id'=reviewer.execution_id
          and p_review_ref-array['review_context','review_type','independence_claimed','effect_authority','writer_execution_id',
                'assessor_execution_id','review_receipt_id','evidence_refs']='{}'::jsonb
          and p_review_ref->'evidence_refs'=jsonb_build_array(p_review_ref->>'review_receipt_id')
          and exists(select from public.lf_test_requirement_bindings b
            where b.binding_code='BIND-OP-IG-ADMISSION-V2' and b.status='ACTIVE' and b.required
              and b.suite_code='TS-IG-OP-ADMISSION-V2' and b.subject_type=q.subject_type and b.subject_code=q.subject_code
              and not b.independent_review_required and b.rollback_required and b.min_pass_rate=1
              and b.false_pass_tolerance=0 and b.currentness_mode='EXACT_REVISION' and b.effective_from<=clock_timestamp())
         ) is not true then return jsonb_build_object('result','BLOCKED','code','IG_Q11_CONTEXT_REQUIRED'); end if;
      -- The actor and the test producer remain distinct for provenance.
      -- Neither an extra model nor a separate semantic decision is requested.
      if (select count(*) from public.lf_test_runs x where x.suite_run_id=any(q.suite_run_ids)
          and x.status='REVIEW_REQUIRED')<>1 then
        return jsonb_build_object('result','BLOCKED','code','IG_Q11_REVIEW_SET_INVALID'); end if;
      select x.* into t from public.lf_test_runs x
        join public.lf_test_suite_runs s using(suite_run_id,suite_code)
        join public.lf_test_suite_cases c using(suite_code,test_code)
        where x.suite_run_id=any(q.suite_run_ids) and x.suite_code='TS-IG-OP-ADMISSION-V2'
          and x.status='REVIEW_REQUIRED' and x.test_code='Q11' and c.execution_mode='NATIVE_REVIEW'
          and x.input_payload=c.input_payload and x.operation_code=q.subject_code
          and x.execution_id=q.created_by_execution_id and s.execution_id=x.execution_id
          and s.status='REVIEW_REQUIRED' and s.tests_passed=10 and s.tests_total=11 and s.tests_review_required=1
          and s.metadata->>'revision_sha256'=q.revision_sha256
          and s.metadata->>'suite_revision_sha256'=public.lf_test_suite_revision_sha256_v1(s.suite_code)
          and x.metadata->>'suite_revision_sha256'=s.metadata->>'suite_revision_sha256'
          and x.metadata->>'revision_sha256'=q.revision_sha256
          and (select count(distinct a.test_code) from public.lf_test_runs a
           join public.lf_test_suite_cases b using(suite_code,test_code)
           where a.suite_run_id=s.suite_run_id and b.test_order between 1 and 10
             and a.suite_code=s.suite_code and a.execution_id=x.execution_id and a.status='PASS'
             and b.execution_mode='AUTOMATED' and a.input_payload=b.input_payload)=10
          and (select count(*) from public.lf_test_runs a where a.suite_run_id=s.suite_run_id)=11
        for update of x,s;
      if not found then return jsonb_build_object('result','BLOCKED','code','IG_Q11_DETERMINISTIC_INCOMPLETE'); end if;
      select manifest->>'exact_source_head' into exact_head from public.lf_operation_execution
        where execution_id=t.execution_id and operation_code=q.subject_code and status='COMPLETED'
          and manifest->'qualification_bootstrap_closed'='true' and manifest->>'qualification_target_revision_sha256'=q.revision_sha256;
      if (select count(*) from public.lf_test_judge_results jr where jr.test_run_id=t.test_run_id)<>1 then
        return jsonb_build_object('result','BLOCKED','code','IG_Q11_SINGLE_RESULT_REQUIRED'); end if;
      select jr.* into j from public.lf_test_judge_results jr where jr.test_run_id=t.test_run_id
        and jr.judge_code='Q11' and jr.judge_type='QUALITY_PACK' and jr.created_by_execution_id=reviewer.execution_id
        and jr.metadata->>'recorder'='lf_record_test_judge_result_v1'
        and jr.metadata->>'test_producer_execution_id'=t.execution_id
        and jr.metadata->>'reviewer_execution_id'=reviewer.execution_id
        and jr.observed_at between reviewer.started_at and reviewer.completed_at for update;
      if not found then return jsonb_build_object('result','BLOCKED','code','IG_Q11_WRITER_MISMATCH'); end if;
      select l.* into ev from private.lf_evidence_ledger_v1 l
        join private.lf_evidence_resolver_registry_v1 r using(resolver_id,provider,verification_method)
        where r.active and r.trust_level='TRUSTED_PROVIDER_BOUND'
        and l.provider='SUPABASE' and l.verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST'
        and l.receipt_id::text=p_review_ref->>'review_receipt_id' and l.verification_state='VERIFIED'
        and l.authority_ref='QUALITY_PACK' and l.execution_id=reviewer.execution_id
        and l.gate_code=t.test_code and l.receipt_kind='REVIEW_DECISION' and l.subject_type=q.subject_type
        and l.subject_ref=q.subject_code and l.subject_sha256=q.revision_sha256 and l.source_head_sha=exact_head
        and l.created_by_execution_id=reviewer.execution_id and l.capability_code='EVIDENCE_LEDGER'
        and l.receipt_payload->>'plan_digest'=reviewer.manifest->>'plan_digest'
        and l.receipt_payload->>'orchestrator_execution_id'=reviewer.manifest->>'orchestrator_execution_id'
        and j.evidence_payload->>'receipt_id'=l.receipt_id::text
        and j.evidence_payload->>'receipt_sha256'=l.receipt_sha256
        and btrim(l.provider_ref) !~* '^(fixture:|$)'
        and coalesce(reviewer.manifest->'fixture_only','false'::jsonb)='false'::jsonb
        and coalesce(l.receipt_payload->'fixture_only','false'::jsonb)='false'::jsonb
        and coalesce(l.verification_payload->'fixture_only','false'::jsonb)='false'::jsonb
        and l.verified_at is not null and l.verified_at<=j.observed_at;
      if not found then return jsonb_build_object('result','BLOCKED','code','IG_Q11_UNVERIFIED_RECEIPT'); end if;
      decision:=ev.receipt_payload->'review';
      if (decision @> '{"review_context":"SAME_CONTEXT_NON_INDEPENDENT","review_type":"QUALITY_PACK","independence_claimed":false,"effect_authority":false}'
          and decision->>'qualification_id'=q.qualification_id::text and decision->>'test_run_id'=t.test_run_id::text
          and decision->>'producer_execution_id'=t.execution_id
          and decision->>'suite_set_fingerprint'=q.suite_set_fingerprint
          and decision->>'suite_revision_sha256'=t.metadata->>'suite_revision_sha256'
          and coalesce(decision->'continuation_allowed','false'::jsonb)='false'::jsonb
          and decision->>'verdict'=j.verdict and decision->'findings'=j.findings
          and decision->>'rationale_summary'=j.rationale_summary
          and decision->>'review_mode'='CURRENT_CONTEXT_REVIEW'
          and decision->'production_authorized'='false' and decision->'promotion_authorized'='false') is not true
      then return jsonb_build_object('result','BLOCKED','code','IG_Q11_REVIEW_BINDING_INVALID'); end if;
      -- Negative decisions retain the legacy non-pass transition. A claimed
      -- PASS must have exactly one answer and G05 evidence per required pair.
      if j.verdict='PASS' then
        answers:=decision->'criteria';
        if jsonb_typeof(answers) is distinct from 'array' or j.findings<>'[]' then
          return jsonb_build_object('result','BLOCKED','code','IG_Q11_ANSWERS_REQUIRED'); end if;
        select jsonb_agg(jsonb_build_object('subject',s,'obligation',o)) into questions
        from jsonb_array_elements_text(t.input_payload->'subjects') s,
             jsonb_array_elements_text(t.input_payload->'required') o;
        if (select count(distinct value#>>'{evidence,row_id}') from jsonb_array_elements(answers))<>jsonb_array_length(questions)
          or jsonb_array_length(answers)<>jsonb_array_length(questions)
          or not (answers @> questions) or jsonb_array_length(questions)<>40 then
          errors:=errors||'["MISSING_OR_DUPLICATE_PAIR"]'::jsonb;
        end if;
        for item in select value from jsonb_array_elements(answers) loop
          if (item->>'verdict'='PASS' and nullif(btrim(item->>'answer'),'') is not null
              and nullif(btrim(item->>'question'),'') is not null
              and item->>'question'=t.input_payload->'questions'->>(item->>'obligation')
              and jsonb_typeof(item->'answer')='string' and jsonb_typeof(item->'question')='string'
              and item#>>'{evidence,evidence_schema_version}'='test-evidence/v2'
              and private.fn_lf_typed_evidence_payload_valid_v3('test-evidence/v2',item->'evidence')
              and item#>'{evidence,comparison_passed}'='true'
              and item#>'{evidence,actual}'=item#>'{evidence,expected}'
              and item#>>'{evidence,artifact_sha256}'=encode(sha256(convert_to((item#>'{evidence,actual}')::text,'UTF8')),'hex')
              and item#>>'{evidence,actual,subject}'=item->>'subject'
              and item#>>'{evidence,actual,obligation}'=item->>'obligation'
              and item#>>'{evidence,actual,revision_sha256}'=q.revision_sha256
              and item#>>'{evidence,actual,test_run_id}'=t.test_run_id::text
              and item#>'{evidence,test_no}'='11'
              and item#>'{evidence,actual,passed}'='true'
              and jsonb_typeof(item#>'{evidence,actual,observation_ref}')='string'
              and btrim(item#>>'{evidence,actual,observation_ref}') !~* '^(fixture:|$)') is not true then
            errors:=errors||jsonb_build_array(jsonb_build_object('subject',item->>'subject','obligation',item->>'obligation',
              'correction','RECONCILE_ANSWER_AND_G05'));
          end if;
        end loop;
        if errors<>'[]' then return jsonb_build_object('result','BLOCKED','code','IG_Q11_INVALID_ANSWERS','findings',errors); end if;
      end if;
    end;
  end if;
$native$;
BEGIN
 IF encode(sha256(convert_to(original,'UTF8')),'hex')<>'bca42ccc7618eb5d0649b9f7246d55accd5b04afbfe4f3b41e35af242569e09d'
 THEN RAISE EXCEPTION 'IG_Q11_FINALIZER_PREIMAGE'; END IF;
 ddl:=replace(original,$a$if v_review_type not in ('INDEPENDENT_HOLDOUT'$a$,$a$if not (v_review_type='QUALITY_PACK' and exists(
    select from public.lf_qualification_receipts r join public.lf_test_suite_runs sr on sr.suite_run_id=any(r.suite_run_ids)
    where r.qualification_id=p_qualification_id and r.subject_type='OPERATION'
      and r.subject_code='EJECUCION_INPUT_GOVERNANCE_LF' and sr.suite_code='TS-IG-OP-ADMISSION-V2'))
    and v_review_type not in ('INDEPENDENT_HOLDOUT'$a$);
 ddl:=replace(ddl,$a$'result','QUALIFIED_WITH_INDEPENDENT_REVIEW'$a$,
 $a$'result',case when v_review_type='QUALITY_PACK' then 'QUALIFIED_WITH_QUALITY_PACK' else 'QUALIFIED_WITH_INDEPENDENT_REVIEW' end$a$);
 ddl:=replace(ddl,$a$'independent_review_materialization',jsonb_build_object($a$,
 $a$case when v_review_type='QUALITY_PACK' then 'quality_pack_materialization' else 'independent_review_materialization' end,jsonb_build_object($a$);
 ddl:=replace(ddl,$a$'type','MATRIX_FAILED_BEFORE_INDEPENDENT_REVIEW'$a$,
 $a$'type',case when v_review_type='QUALITY_PACK' then 'MATRIX_FAILED_BEFORE_QUALITY_PACK' else 'MATRIX_FAILED_BEFORE_INDEPENDENT_REVIEW' end$a$);
 ddl:=replace(ddl,anchor,native||E'\n'||anchor);
 ddl:=replace(ddl,$a$'type','INDEPENDENT_REVIEW_NONPASS'$a$,$a$'type',case when v_review_type='QUALITY_PACK' then 'QUALITY_PACK_NONPASS' else 'INDEPENDENT_REVIEW_NONPASS' end$a$);
 IF strpos(ddl,native)=0 THEN RAISE EXCEPTION 'IG_Q11_FINALIZER_ANCHOR'; END IF;
 EXECUTE ddl;
END;

  SELECT jsonb_object_agg(k,public.lf_test_suite_revision_sha256_v1(k)) INTO after_pins FROM unnest(suites) k;
  SELECT jsonb_object_agg(oid::text,jsonb_build_array(proowner,proacl,prosecdef,proconfig)) INTO after_acl
    FROM pg_proc WHERE oid=ANY(functions);
  IF before_pins IS DISTINCT FROM after_pins OR before_acl IS DISTINCT FROM after_acl
      OR public.lf_test_suite_revision_sha256_v1(v1) IS DISTINCT FROM old_pin
      OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM prior
      OR public.lf_test_suite_revision_sha256_v1(v2) IN (registered,old_pin)
      OR public.lf_test_suite_revision_sha256_v1(v2) IS DISTINCT FROM 'dbad40accadbbb95749db209c4102ae8d6ba70715b89e8aee890ac0bf977d3a8' THEN
    RAISE EXCEPTION 'IG_QUIZ_CONSUMER_DRIFT';
  END IF;
END
$quiz_consumer$;
