-- SC10-C: exact renewal then atomic activation of existing SKILL_CREATE_APPLY binding only.
-- Owner instruction 2026-12-06 00:35 Lima. PR5095, Train47615275809, Edge107 deployment47615424379.
-- Edge readback ACTIVE v107; 5/5 deployed files byte-equal to main f1cd21bd146e9c51631faf2751401442184bb91b.
-- No profile execution, pilot, creation of skill, runtime effect, promotion or Step40 write selection.
DO $requal$
DECLARE
  op constant text := 'CREACION_SKILL_LF';
  eid constant text := 'EXEC-LF-SC10-REQUAL-SKILL-CREATE-20261206-001';
  base_head constant text := 'f1cd21bd146e9c51631faf2751401442184bb91b';
  rev constant text := '93232df5fe0cbfd410d5e8eb40bc6df4ce9eb27385c920d8e26981596c80626a';
  fp constant text := '3f2d6af756f633b0922b33701a9e209c3b4f13ba96065efc772ba46c9e00b42a';
  suite_rev constant text := 'eabf691470dbe34435332e87708247e8aef017fb9962e9b9df37eb88265973b0';
  suite constant text := 'TS-SKILL-OP-CREATE-V1';
  result jsonb;
  qid uuid;
  sid uuid;
  request_sha text;
  n integer;
  prof constant text := 'PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF';
  sk constant text := 'SKILL_CREATE_APPLY';
  caller constant text := 'CALLER-GHA-NATIVE-SKILL-CREATE-V1';
  meth constant text := 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_SKILL_CREATE_V1';
  repo constant text := 'cristhianlujan/claude-persona-lf-patch';
  wf constant text := 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main';
BEGIN
  IF (SELECT count(*) FROM public.lf_operation_execution e
     WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS'
       AND e.target_type='MIGRATION' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
       AND e.target_code ~ '^[0-9]{14}_lf_skill_creation_sc10_requalification_activation_v1$'
       AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
       AND e.manifest->>'producer'='lf-migration-merge-train'
       AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
       AND e.manifest#>>'{router_authority_receipt,operation_code}'='ACTUALIZACION_DB_LF'
       AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
       AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
       AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$')<>1 THEN
    RAISE EXCEPTION 'LF_SC10_TRAIN_RECEIPT_REQUIRED';
  END IF;
  IF (SELECT version FROM public.lf_operation_registry WHERE operation_code=op) IS DISTINCT FROM 'v0.8'
     OR md5(pg_get_functiondef('public.lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)'::regprocedure)) IS DISTINCT FROM '826b8019cd52e6bea8a00c74026f095f'
     OR md5(pg_get_functiondef('public.lf_operation_requalification_bootstrap_v1(text,text,text,text,text,text,text)'::regprocedure)) IS DISTINCT FROM '19ed5446c3bf9ebc0ae9c8a068856635'
     OR md5(pg_get_functiondef('public.lf_run_operation_qualification_v1(text,text)'::regprocedure)) IS DISTINCT FROM 'ecd049a3950ff6226acae41e8e425731'
     OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id='EXEC-DB-TRAIN-PR5095-20261206055451-R47615275809' AND status='COMPLETED' AND manifest#>>'{closure_evidence,parity}'='PASS' AND manifest#>>'{closure_evidence,merge_sha}'='2aa1058cd496e0843b4db74fc16be27bc6a258db')
     OR EXISTS(SELECT 1 FROM public.lf_test_suite_cases WHERE suite_code=suite AND test_code IN ('A05','A08','A10')) THEN
    RAISE EXCEPTION 'LF_SC10_REGISTERED_PREIMAGE_DRIFT';
  END IF;
  IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM rev
     OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM fp
     OR public.lf_test_suite_revision_sha256_v1(suite) IS DISTINCT FROM suite_rev THEN
    RAISE EXCEPTION 'LF_SC10_REQUAL_PREIMAGE_DRIFT';
  END IF;
  IF public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT FALSE THEN
    RAISE EXCEPTION 'LF_SC10_REQUAL_ALREADY_CURRENT';
  END IF;
  IF (SELECT count(*) FROM public.lf_test_requirement_bindings b
      WHERE b.subject_type='OPERATION' AND b.subject_code IN ('*',op)
        AND b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
        AND public.lf_test_requirement_applies_v1(b.binding_code,'OPERATION',op)) <> 1
     OR NOT EXISTS (SELECT 1 FROM public.lf_test_requirement_bindings b
       WHERE b.binding_code='BIND-OP-SKILL-CREATE-V1' AND b.subject_type='OPERATION'
         AND b.subject_code=op AND b.suite_code=suite AND b.status='ACTIVE'
         AND b.required AND b.effective_from<=clock_timestamp()
         AND b.independent_review_required IS FALSE
         AND b.min_pass_rate=1 AND b.false_pass_tolerance=0
         AND public.lf_test_requirement_applies_v1(b.binding_code,'OPERATION',op))
     OR (SELECT count(*) FROM public.lf_test_suite_cases c
         WHERE c.suite_code=suite AND c.status='CANDIDATO') <> 20
     OR EXISTS (SELECT 1 FROM public.lf_test_suite_cases c
         WHERE c.suite_code=suite AND c.status='CANDIDATO'
           AND c.execution_mode IS DISTINCT FROM 'AUTOMATED') THEN
    RAISE EXCEPTION 'LF_SC10_REQUAL_REQUIREMENTS_CHANGED';
  END IF;
  IF EXISTS (SELECT 1 FROM public.lf_operation_execution e
      WHERE e.execution_id=eid OR (e.operation_code=op AND e.idempotency_key=eid)) THEN
    RAISE EXCEPTION 'LF_SC10_REQUAL_EXECUTION_ALREADY_EXISTS';
  END IF;


  -- Freeze and validate the pre-existing candidate, authority and exact tested transport.
  LOCK TABLE public.lf_skill_catalog_v1, public.lf_skill_selector_policy_v1,
    public.lf_skill_selection_registry_v1, public.lf_router_governed_callers IN SHARE ROW EXCLUSIVE MODE;
  IF EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE operation_code=op AND status='IN_PROGRESS')
     OR NOT EXISTS(SELECT 1 FROM public.lf_operation_contracts WHERE operation_code=op AND contract_code='CONTRATO_SKILL_LF' AND contract_sha='ef1191574cb7b25ed9d9da702ed4bd76669131ab')
     OR NOT EXISTS(SELECT 1 FROM public.lf_test_suites WHERE suite_code=suite AND metadata#>>'{pilot_acceptance,semantics}'='POSITIVE_ACCEPTANCE_REQUIRED')
     OR (SELECT count(*) FROM pg_trigger WHERE tgname IN ('trg_lf_skill_creation_integral_close_step_v1','trg_lf_skill_creation_integral_close_execution_v1') AND tgenabled='O' AND NOT tgisinternal)<>2
     OR md5(pg_get_functiondef('public.lf_skill_o_skill_create_v1(text,jsonb,text,text,text)'::regprocedure)) IS DISTINCT FROM '66fee41db6c5bcff9b7b3ed4542734c7'
     OR md5(pg_get_functiondef('public.lf_router_governed_caller_route_v1(jsonb,text,text)'::regprocedure)) IS DISTINCT FROM '7bb0431fa045d82f9afa05622a642012'
     OR md5(pg_get_functiondef('public.lf_skill_creation_integral_acceptance_v1(text)'::regprocedure)) IS DISTINCT FROM 'f5a7a03a8362ea3ac05c7f52b8f21442'
     OR NOT EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 WHERE profile_code=prof AND operation_code=op AND status='ACTIVE' AND self_update_allowed=false)
     OR NOT EXISTS(SELECT 1 FROM public.lf_skill_catalog_v1 WHERE skill_code=sk AND status='DRAFT' AND required_operation=op AND handler_fn='lf_skill_h_skill_create_propose_v1' AND effect='WRITE_GOVERNED' AND input_required=ARRAY['target_code','target_path'] AND opener_fn IS NULL AND child_caller IS NULL AND runtime_slug IS NULL)
     OR NOT EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 WHERE skill_code=sk AND profile_code=prof AND required_operation=op AND NOT enabled AND channels=ARRAY['PROGRAMACION'] AND allowed_effects=ARRAY['WRITE_GOVERNED'] AND selection_mode='SEMANTIC_OPTIONAL' AND owner_decision_required=false AND applicability_contract='{"evaluation":"INPUT_REQUIRED_CONTRACT","only_if_applicable":false}'::jsonb)
     OR EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 WHERE skill_code=sk AND profile_code<>prof AND enabled)
     OR NOT EXISTS(SELECT 1 FROM public.lf_skill_selection_registry_v1 WHERE skill_code=sk AND descriptor_status='CURRENT' AND source_kind='SUPABASE_CONTRACT' AND source_ref='supabase://public.lf_skill_h_skill_create_propose_v1' AND source_revision='sha256:4677fc1be184abc2fea77ff8ec8942bd4b6dd77b9dcc9f8c8a29109d1a36e8c9' AND source_revision='sha256:'||encode(extensions.digest(convert_to(pg_get_functiondef('public.lf_skill_h_skill_create_propose_v1(jsonb)'::regprocedure),'UTF8'),'sha256'),'hex'))
     OR NOT EXISTS(SELECT 1 FROM public.lf_router_governed_callers WHERE caller_code=caller AND status='DISABLED' AND caller_method=meth AND repository=repo AND workflow_ref=wf AND asset_type='SKILL' AND action_code='SKILL_CREATE' AND operation_code=op AND literal_template='Crear skill {target}')
  THEN RAISE EXCEPTION 'LF_SC10_ACTIVATION_PREIMAGE_DRIFT'; END IF;

  -- The migration execution identifies itself; no invented external reviewer.
  request_sha := encode(extensions.digest(convert_to(
    'LF-SC10|REQUALIFICATION_ONLY|'||op||'|SKILL_CREATE|'||base_head||'|'||rev||'|'||fp,
    'UTF8'),'sha256'),'hex');
  result := public.lf_operation_requalification_bootstrap_v1(
    eid,op,'SKILL_CREATE',request_sha,eid,eid,base_head);
  qid := (result#>>'{qualification,qualification_id}')::uuid;
  IF result->>'execution_id' IS DISTINCT FROM eid
     OR result->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED'
     OR result->>'route_binding_kind' IS DISTINCT FROM 'ACTIVE_ROUTER'
     OR result->>'route_asset_type' IS DISTINCT FROM 'SKILL'
     OR result->>'revision_sha256' IS DISTINCT FROM rev
     OR result->>'suite_set_fingerprint' IS DISTINCT FROM fp
     OR result->'qualification_current' IS DISTINCT FROM 'true'::jsonb
     OR result->'runtime_activation' IS DISTINCT FROM 'false'::jsonb
     OR result->'production_activation' IS DISTINCT FROM 'false'::jsonb
     OR result->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
     OR result->'router_activation_authorized' IS DISTINCT FROM 'false'::jsonb
     OR qid IS NULL THEN
    RAISE EXCEPTION 'LF_SC10_REQUAL_BOOTSTRAP_FAILED:%',result;
  END IF;

  SELECT q.suite_run_ids[1] INTO sid
  FROM public.lf_qualification_receipts q
  WHERE q.qualification_id=qid AND q.subject_type='OPERATION'
    AND q.subject_code=op AND q.revision_sha256=rev
    AND q.suite_set_fingerprint=fp AND q.lifecycle_state_code='QUAL_QUALIFIED'
    AND q.created_by_execution_id=eid AND q.invalidated_at IS NULL
    AND cardinality(q.suite_run_ids)=1 AND q.qualified_at IS NOT NULL;
  IF sid IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.lf_test_suite_runs s
    WHERE s.suite_run_id=sid AND s.execution_id=eid AND s.suite_code=suite
      AND s.status='PASSED' AND s.tests_total=20 AND s.tests_passed=20
      AND s.tests_failed=0 AND s.tests_blocked=0 AND s.tests_review_required=0
      AND s.metadata->>'suite_revision_sha256'=suite_rev
  ) OR (SELECT count(*) FROM public.lf_test_runs t
        WHERE t.suite_run_id=sid) <> 20
    OR EXISTS (SELECT 1 FROM public.lf_test_suite_cases c
      WHERE c.suite_code=suite AND c.status='CANDIDATO'
        AND NOT EXISTS (SELECT 1 FROM public.lf_test_runs t
          WHERE t.suite_run_id=sid AND t.execution_id=eid AND t.suite_code=suite
            AND t.test_code=c.test_code AND t.status='PASS'
            AND t.actual_output->'passed'='true'::jsonb
            AND t.actual_output->>'status_override' IS NULL
            AND t.input_payload=c.input_payload AND t.expected_output=c.expected_output))
    OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT TRUE THEN
    RAISE EXCEPTION 'LF_SC10_REQUAL_PERSISTED_EVIDENCE_INVALID';
  END IF;
  PERFORM public.lf_operation_execution_qualification_guard_v1(op,clock_timestamp());

  -- All qualification evidence has been persisted by the existing bootstrap.
  -- Activate exactly the previously disabled creation lane, not any other skill.
  UPDATE public.lf_skill_catalog_v1
     SET status='READY', opener_fn='lf_skill_o_skill_create_v1',
         child_caller=jsonb_build_object('method',meth,'repository',repo,'workflow_ref',wf),
         description='Apertura gobernada de CREACION_SKILL_LF v0.8 para destino nuevo; sin escritura directa ni selección semántica Step40.'
   WHERE skill_code=sk AND status='DRAFT' AND opener_fn IS NULL AND child_caller IS NULL;
  GET DIAGNOSTICS n=ROW_COUNT;
  IF n<>1 THEN RAISE EXCEPTION 'LF_SC10_CATALOG_ACTIVATION_COUNT'; END IF;
  UPDATE public.lf_skill_selection_registry_v1
     SET descriptor=jsonb_build_object('schema_version','LF_SKILL_SELECTION_DESCRIPTOR_V1',
       'description','Abre un hijo gobernado CREACION_SKILL_LF v0.8 para un destino nuevo. Evidencia: invocación persistida y apertura del hijo; no recibo semántico de selección del skill.',
       'selection_evidence',jsonb_build_array(
         jsonb_build_object('kind','SOURCE_CONTRACT','value',op,'source_section','gobernanza/contratos/contrato_skill_lf.yaml'),
         jsonb_build_object('kind','BOUNDARY','value','WRITE_GOVERNED; no Step40 write; existing invoker and governed opener; no direct effect or promotion','source_section','public.lf_skill_h_skill_create_propose_v1'))),
         synced_at=clock_timestamp()
   WHERE skill_code=sk AND descriptor_status='CURRENT';
  GET DIAGNOSTICS n=ROW_COUNT;
  IF n<>1 THEN RAISE EXCEPTION 'LF_SC10_DESCRIPTOR_ACTIVATION_COUNT'; END IF;
  UPDATE public.lf_skill_selector_policy_v1
     SET enabled=true, updated_at=clock_timestamp(),
         applicability_contract=applicability_contract||'{"selection_businesses":["LF","SALY"]}'::jsonb,
         policy_evidence_ref='https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5095'
   WHERE skill_code=sk AND profile_code=prof AND NOT enabled;
  GET DIAGNOSTICS n=ROW_COUNT;
  IF n<>1 THEN RAISE EXCEPTION 'LF_SC10_POLICY_ACTIVATION_COUNT'; END IF;
  UPDATE public.lf_router_governed_callers SET status='ACTIVE',
    notes='SC10 exact Edge v107 deploy run 47615424379; PG17 run 47615116346; activation follows current v0.8 qualification; no effect authority'
   WHERE caller_code=caller AND caller_method=meth AND status='DISABLED';
  GET DIAGNOSTICS n=ROW_COUNT;
  IF n<>1 THEN RAISE EXCEPTION 'LF_SC10_CALLER_ACTIVATION_COUNT'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.lf_skill_catalog_v1 c
      JOIN public.lf_skill_selector_policy_v1 p USING(skill_code)
      JOIN public.lf_skill_selection_registry_v1 d USING(skill_code)
      WHERE c.skill_code=sk AND c.status='READY' AND c.opener_fn='lf_skill_o_skill_create_v1'
        AND c.child_caller=jsonb_build_object('method',meth,'repository',repo,'workflow_ref',wf)
        AND p.profile_code=prof AND p.enabled AND p.applicability_contract->'selection_businesses'='["LF","SALY"]'::jsonb
        AND d.descriptor_status='CURRENT')
     OR NOT EXISTS(SELECT 1 FROM public.lf_router_governed_callers WHERE caller_code=caller AND status='ACTIVE')
     OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT TRUE
     OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM fp
     OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM rev
     OR EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE operation_code=op AND status='IN_PROGRESS')
  THEN RAISE EXCEPTION 'LF_SC10_ACTIVATION_READBACK_FAILED'; END IF;
END
$requal$;
