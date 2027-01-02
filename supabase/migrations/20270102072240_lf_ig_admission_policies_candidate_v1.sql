-- #6045. Two non-transversal declarations. Admission and runtime stay unchanged.
-- Requires the exact read-only object proposal. One Train, one fresh, bounded
-- provenance reservation as in the D03 read-only stage declaration.
DO $candidate$
DECLARE
  op constant text := 'EJECUCION_INPUT_GOVERNANCE_LF';
  carrier constant text := 'VULNERABILITY_COVERAGE_REPAIR_LF';
  prior constant text := 'd8fa7ac25fd0e9fb80ef3da876367f34cf44f5ec9473fcaebed647d3ec5680a8';
  candidate constant text := 'da89d0fb9ccf64d935df39a86371dabf1eae3b0111c068687fc5d6548bfc67dc';
  proposal constant text := 'CONTRACT-EJECUCION-INPUT-GOVERNANCE-LF-v0.2';
  variants constant jsonb := '[
    {"role":"SCREEN_PASS_POLICY","code":"POL-LF-IG-SCREEN-PASS","steps":["resolve_screen","execute_input_governance"]},
    {"role":"OBJECT_PASS_POLICY","code":"POL-LF-IG-OBJECT-PASS","steps":["resolve_object","report_output"]}
  ]';
  suite constant text := 'TS-IG-OP-ADMISSION-V1';
  binding constant text := 'BIND-OP-IG-ADMISSION-V1';
  suite_sha text;
  original_fp text;
  tr public.lf_operation_execution%rowtype;
  r public.lf_operation_registry%rowtype;
  actor text;
  batch uuid := gen_random_uuid();
  request jsonb;
  reservation jsonb;
  v jsonb;
  body jsonb;
  code text;
  pin text;
  pins jsonb := '{}';
  proof jsonb;
  failures text[] := '{}';
BEGIN
  SELECT e.* INTO STRICT tr FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS'
    AND e.target_type='MIGRATION' AND e.target_code ~ '^[0-9]{14}_lf_ig_admission_policies_candidate_v1$'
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
    RAISE EXCEPTION 'IG_POLICY_TRAIN_AUTHORITY_REQUIRED';
  END IF;

  SELECT * INTO STRICT r FROM public.lf_operation_registry WHERE operation_code=op FOR UPDATE;
  IF r.status IS DISTINCT FROM 'SANDBOX_ACTIVE' OR r.lifecycle_state_code IS DISTINCT FROM 'OP_CANDIDATE'
    OR r.source_repo IS NULL OR r.source_repo IS DISTINCT FROM tr.target_repo
    OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM prior THEN
    failures:=array_append(failures,'Reconcile sandbox revision, lifecycle and repository');
  END IF;
  IF NOT EXISTS (SELECT FROM public.lf_operation_contracts c
    WHERE c.operation_code=op AND c.contract_code=proposal AND c.status='CANDIDATO_READ_ONLY'
      AND c.contract_sha=candidate AND private.lf_component_digest_v1(to_jsonb(c)-
        ARRAY['contract_sha','created_at','updated_at','created_by_execution_id','updated_by_execution_id'])=candidate
    FOR SHARE) THEN
    failures:=array_append(failures,'Require exact IG v0.2 read-only proposal');
  END IF;
  IF EXISTS (SELECT FROM public.lf_operation_execution WHERE status='IN_PROGRESS' AND
    (operation_code=op OR (operation_code=carrier AND target_code=op))) THEN
    failures:=array_append(failures,'Reconcile open IG work before reserving');
  END IF;
  IF EXISTS (SELECT FROM public.lf_operation_policy_bindings WHERE operation_code=op AND
       policy_role IN ('SCREEN_PASS_POLICY','OBJECT_PASS_POLICY','PASS_POLICY'))
    OR EXISTS (SELECT FROM public.lf_activos WHERE codigo_activo IN
      (SELECT value->>'code' FROM jsonb_array_elements(variants)))
    OR EXISTS (SELECT FROM public.v_lf_operation_policy_snapshot WHERE operation_code=op) THEN
    failures:=array_append(failures,'Reconcile existing policy assets and roles');
  END IF;
  IF cardinality(failures)>0 THEN RAISE EXCEPTION '%',array_to_string(failures,' | '); END IF;

  IF EXISTS (SELECT FROM public.lf_test_suites s WHERE s.suite_code=suite)
    OR EXISTS (SELECT FROM public.lf_test_requirement_bindings b WHERE b.binding_code=binding OR
       (b.subject_type='OPERATION' AND b.subject_code IN (op,'*'))) THEN
    RAISE EXCEPTION 'Reconcile existing IG qualification requirements';
  END IF;
  original_fp:=public.lf_required_test_suite_fingerprint_v1('OPERATION',op);
  actor:='EXEC-BOOTSTRAP-IG-POLICIES-R'||(tr.manifest->>'train_run_id');
  request:=jsonb_build_object('scope','IG_INACTIVE_POLICY_DECLARATION','operation_code',op,
    'prior_revision',prior,'suite_code',suite,'binding_code',binding,'proposal_sha256',candidate,'variants',variants,
    'source_train_execution_id',tr.execution_id,'source_train_request_sha256',tr.request_sha256,
    'governance_bootstrap',true,'bootstrap_operation_code',op,'bootstrap_status_ceiling','SANDBOX_ACTIVE',
    'candidate_only',true,'runtime_activation',false,'production_allowed',false,'effect_authority',false);
  reservation:=public.fn_lf_operation_reserve_execution_v1(actor,carrier,'OPERATION_PROTOCOL_REPAIR',op,
    'ig-policy-candidates:'||tr.execution_id,private.lf_sha256_jsonb_v1(request),tr.execution_id,
    tr.target_repo,tr.target_path,request);
  IF (reservation->>'result'='RESERVED_NEW_EXECUTION' AND reservation->>'execution_id'=actor
    AND reservation->>'status'='IN_PROGRESS' AND reservation->'retired_on_open'='[]'::jsonb
    AND reservation->>'request_sha256'=private.lf_sha256_jsonb_v1(request)) IS NOT TRUE THEN
    RAISE EXCEPTION 'IG_POLICY_FRESH_RESERVATION_REQUIRED';
  END IF;

  FOR v IN SELECT value FROM jsonb_array_elements(variants) LOOP
    code:=v->>'code';
    body:=jsonb_build_object('authority','SUPABASE','policy_id',code,
      'policy_kind','INPUT_GOVERNANCE_PASS_POLICY','applies_to_operation_code',op,
      'policy_role',v->>'role','required_steps',v->'steps','proposal_sha256',candidate,
      'activation_authorized',false,'effect_authority',false);
    pin:=encode(sha256(convert_to(body::text,'UTF8')),'hex');
    INSERT INTO public.lf_activos(
      codigo_activo,nombre_canonico,tipo_activo,subtipo_activo,estado_documental,estado_operativo,
      version,url,nivel_control,formato_nativo,runtime_estado,impacto_automatico,
      source_spreadsheet_id,source_spreadsheet_title,source_sheet_name,source_row_number,
      migration_batch_id,metadata,created_by_execution_id)
    VALUES (code,replace(code,'-','_'),'REGLA','POLICY_OPERATION_GOV','CANDIDATO','READ_ONLY',
      'v0.1','supabase://public/lf_policy_versions/'||code||'/v0.1','GOVERNANCE_ENFORCED',
      'SUPABASE_JSONB','NO_APLICA','BLOQUEADO','SUPABASE_DIRECT_INVENTORY','LF_SUPABASE_SANDBOX',
      'lf_policy_versions',array_position(ARRAY['SCREEN_PASS_POLICY','OBJECT_PASS_POLICY'],v->>'role'),batch,
      jsonb_build_object('candidate',true,'policy_kind',body->>'policy_kind','policy_role',v->>'role',
        'transversal',false,'router_required',false),actor);
    INSERT INTO public.lf_policy_versions(policy_code,policy_version,policy_payload,policy_sha,
      status,source_ref,created_by_execution_id)
    VALUES(code,'v0.1',body,pin,'CANDIDATE',tr.target_path,actor);
    INSERT INTO public.lf_operation_policy_bindings(operation_code,policy_code,policy_role,required,
      distribution_modes,binding_status,created_by_execution_id)
    VALUES(op,code,v->>'role',true,ARRAY['DIRECT'],'INACTIVE',actor);

    IF NOT EXISTS (SELECT FROM public.lf_operation_policy_bindings b
      JOIN public.lf_policy_versions p USING (policy_code)
      JOIN public.lf_activos a ON a.codigo_activo=b.policy_code
      WHERE b.operation_code=op AND b.policy_role=v->>'role' AND b.policy_code=code
        AND b.required AND b.binding_status='INACTIVE' AND b.distribution_modes=ARRAY['DIRECT']
        AND p.status='CANDIDATE' AND p.policy_version='v0.1' AND p.policy_sha=pin
        AND p.policy_payload=body AND p.source_ref=tr.target_path
        AND a.estado_documental='CANDIDATO' AND a.estado_operativo='READ_ONLY'
        AND a.archived_at IS NULL AND a.metadata->'transversal'='false'::jsonb
        AND a.created_by_execution_id=actor AND b.created_by_execution_id=actor
        AND p.created_by_execution_id=actor) THEN
      failures:=array_append(failures,'Reconcile inactive declaration '||code);
    END IF;
    pins:=pins||jsonb_build_object(v->>'role',pin);
  END LOOP;
  -- The operation qualifier consumes matrix probes. The IG regression
  -- inventories have different inputs and remain unchanged.
  INSERT INTO public.lf_test_suites(suite_code,module_code,name,version,status,execution_policy,metadata,created_by_execution_id)
  VALUES (suite,'INPUT_GOVERNANCE','IG admission and step qualification','v0.1','CANDIDATO',
    '{"deterministic_first":true,"false_pass_tolerance":0,"semantic_pass_implied":false}',
    jsonb_build_object('operation_code',op,'proposal_sha256',candidate,'runtime_activation',false),actor);
  INSERT INTO public.lf_test_suite_cases(suite_code,test_code,test_order,title,test_type,execution_mode,
    severity,input_payload,expected_output,status,created_by_execution_id)
  SELECT suite,'Q'||lpad(n::text,2,'0'),n,label,
    CASE WHEN mode='AUTOMATED' THEN 'DETERMINISTIC' ELSE 'SEMANTIC' END,mode,'CRITICAL',probe,
    CASE WHEN mode='AUTOMATED' THEN '{"passed":true}' ELSE '{"review_required":true}' END::jsonb,
    'CANDIDATO',actor
  FROM (VALUES
    (1,'Registry state','AUTOMATED','{"probe_code":"OP_REGISTRY_STATE_VALID"}'::jsonb),
    (2,'Current contract','AUTOMATED','{"probe_code":"ACTIVE_CONTRACT_PRESENT"}'),
    (3,'Step catalog','AUTOMATED','{"probe_code":"ACTIVE_STEPS_PRESENT"}'),
    (4,'Step judges','AUTOMATED','{"probe_code":"ALL_ACTIVE_STEPS_JUDGED"}'),
    (5,'Screen resolution','AUTOMATED','{"probe_code":"STEP_PRESENT","step_id":"resolve_screen"}'),
    (6,'Screen execution','AUTOMATED','{"probe_code":"STEP_PRESENT","step_id":"execute_input_governance"}'),
    (7,'Object resolution','AUTOMATED','{"probe_code":"STEP_PRESENT","step_id":"resolve_object"}'),
    (8,'Object receipt','AUTOMATED','{"probe_code":"STEP_PRESENT","step_id":"report_output"}'),
    (9,'Admission','AUTOMATED','{"probe_code":"TRIGGER_PRESENT","table_name":"lf_operation_execution","trigger_name":"trg_00_lf_operation_policy_snapshot_v1"}'),
    (10,'Immutability','AUTOMATED','{"probe_code":"TRIGGER_PRESENT","table_name":"lf_operation_execution","trigger_name":"trg_01_lf_operation_policy_snapshot_guard_v1"}'),
    (11,'Review source, identity, behavior and receipts','INDEPENDENT_REVIEW',
      '{"probe_code":"INDEPENDENT_REVIEW","subjects":["SCREEN","MODULE","PROCESS","FLOW","API"],
        "required":["admission","source_currentness","step_isolation","invalid_delivery_blocked","repair","single_receipt","resume","rollback"]}')
  ) AS checks(n,label,mode,probe);
  INSERT INTO public.lf_test_requirement_bindings(binding_code,subject_type,subject_code,suite_code,
    required,min_pass_rate,false_pass_tolerance,independent_review_required,rollback_required,
    currentness_mode,activation_condition,status,created_by_execution_id)
  VALUES (binding,'OPERATION',op,suite,true,1,0,true,true,'EXACT_REVISION','{"type":"ALWAYS"}','CANDIDATO',actor);
  suite_sha:=public.lf_test_suite_revision_sha256_v1(suite);
  IF coalesce(suite_sha,'') !~ '^[a-f0-9]{64}$'
    OR NOT EXISTS (SELECT FROM public.lf_test_requirement_bindings b WHERE b.binding_code=binding
       AND b.suite_code=suite AND b.subject_code=op AND b.subject_type='OPERATION' AND b.status='CANDIDATO'
       AND b.required AND b.independent_review_required AND b.rollback_required AND b.created_by_execution_id=actor)
    OR (SELECT count(*) FROM public.lf_test_suite_cases c WHERE c.suite_code=suite
       AND c.status='CANDIDATO' AND c.created_by_execution_id=actor AND c.input_payload ? 'probe_code')<>11
    OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM original_fp
  THEN failures:=array_append(failures,'Verify candidate matrix, review and inactive binding'); END IF;
  IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM prior
    OR EXISTS (SELECT FROM public.v_lf_operation_policy_snapshot WHERE operation_code=op)
    OR NOT EXISTS (SELECT FROM public.lf_operation_registry x WHERE x.operation_code=op AND to_jsonb(x)=to_jsonb(r))
  THEN failures:=array_append(failures,'Restore IG admission and registry preimage'); END IF;
  IF cardinality(failures)>0 THEN RAISE EXCEPTION '%',array_to_string(failures,' | '); END IF;

  proof:=jsonb_build_object('scope','CANDIDATE_DECLARATION_PROVENANCE_ONLY',
    'source_train_execution_id',tr.execution_id,'operation_revision_sha256',prior,
    'proposal_sha256',candidate,'inactive_policy_sha256',pins,'candidate_suite_sha256',suite_sha,'runtime_activation',false,'effect_authority',false);
  UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=clock_timestamp(),
    updated_by_execution_id=actor,manifest=manifest||jsonb_build_object(
      'bootstrap_closure_proof',proof,'ig_policy_receipt_sha256',private.lf_sha256_jsonb_v1(proof))
  WHERE execution_id=actor AND status='IN_PROGRESS' AND lease_owner IS NULL AND lease_fence=0;
  IF NOT FOUND OR NOT EXISTS (SELECT FROM public.lf_operation_execution e
    WHERE e.execution_id=actor AND e.status='COMPLETED' AND e.created_by_execution_id=tr.execution_id
      AND e.manifest->'bootstrap_closure_proof'=proof
      AND e.manifest->>'ig_policy_receipt_sha256'=private.lf_sha256_jsonb_v1(proof)) THEN
    RAISE EXCEPTION 'IG_POLICY_PROVENANCE_CLOSE_FAILED';
  END IF;
END
$candidate$;
