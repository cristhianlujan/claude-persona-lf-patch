-- #6045. Q11, registration only. The V1 suite and effective bindings stay intact.
DO $candidate$
DECLARE
  op constant text := 'EJECUCION_INPUT_GOVERNANCE_LF';
  carrier constant text := 'VULNERABILITY_COVERAGE_REPAIR_LF';
  prior constant text := 'd8fa7ac25fd0e9fb80ef3da876367f34cf44f5ec9473fcaebed647d3ec5680a8';
  candidate constant text := 'da89d0fb9ccf64d935df39a86371dabf1eae3b0111c068687fc5d6548bfc67dc';
  proposal constant text := 'CONTRACT-EJECUCION-INPUT-GOVERNANCE-LF-v0.2';
  old_suite constant text:='TS-IG-OP-ADMISSION-V1';
  old_pin constant text:='6a7ff2520973acf949452c71c422fed16e0d36970d192a83e1d204a77a4f9a8c';
  new_suite constant text:='TS-IG-OP-ADMISSION-V2';
  new_pin constant text:='e72967c4a19432139939d0ab5d4ff0f3c760335c869875704a0ac6bef71ec106';
  predecessor public.lf_operation_execution%rowtype;
  binding constant text:='BIND-OP-IG-ADMISSION-V2';
  prompts constant jsonb:=$quiz${
  "admission": "¿Qué ejecución admitió este alcance y qué evidencia fija su actor, plan, contrato, revisión, política y ausencia de permisos de efecto?",
  "source_currentness": "¿Qué autoridad acredita la identidad y la vigencia de la fuente al corte y qué ocurrió al vencer, sustituir o cruzar esa fuente?",
  "step_isolation": "¿Qué pasos exige la rama congelada y cómo reaccionan lector, cursor y registro si se intenta ejecutar un paso de otra rama?",
  "invalid_delivery_blocked": "¿Qué entrega inválida se presentó y qué muestran el recibo, el cursor y el padre después del rechazo?",
  "repair": "¿Qué defecto se corrigió en la misma ejecución y cómo se acreditó la nueva entrega sin perder el intento previo?",
  "single_receipt": "¿Qué prueba que un reintento idéntico conserva un único recibo de entrega y que una variante conflictiva queda rechazada?",
  "resume": "¿Qué estado fijado permitió retomar el paso pendiente sin repetir el ya acreditado ni consumir un ticket adicional?",
  "rollback": "¿Cómo se verificó el retorno a la revisión, los vínculos, los permisos y los recibos previos sin perder historial?"
}$quiz$;
  policy constant jsonb:='{"review_type":"QUALITY_PACK","review_context":"SAME_CONTEXT_NON_INDEPENDENT","independence_claimed":false,"exact_revision":true}';
  suite_sha text;
  original_fp text;
  tr public.lf_operation_execution%rowtype;
  r public.lf_operation_registry%rowtype;
  actor text;
  request jsonb;
  reservation jsonb;
  proof jsonb;
  failures text[] := '{}';
BEGIN
  SELECT e.* INTO STRICT tr FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS'
    AND e.target_type='MIGRATION' AND e.target_code ~ '^[0-9]{14}_lf_ig_quiz_admission_v2$'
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
  IF EXISTS (SELECT FROM public.v_lf_operation_policy_snapshot WHERE operation_code=op)
     OR EXISTS (SELECT FROM public.lf_test_suites WHERE suite_code=new_suite)
     OR EXISTS (SELECT FROM public.lf_test_requirement_bindings b WHERE b.binding_code=binding
            OR (b.subject_type='OPERATION' AND b.subject_code IN (op,'*') AND b.suite_code<>old_suite)) THEN
    failures:=array_append(failures,'IG_QUIZ_RECONCILE_BINDINGS');
  END IF;
  SELECT e.* INTO predecessor FROM public.lf_test_requirement_bindings b
    JOIN public.lf_operation_execution e ON e.execution_id=b.created_by_execution_id
    JOIN public.lf_test_suites s ON s.suite_code=b.suite_code
    WHERE b.binding_code='BIND-OP-IG-ADMISSION-V1' AND b.subject_type='OPERATION' AND b.subject_code=op
      AND b.characteristic_code IS NULL AND b.suite_code=old_suite AND b.status='CANDIDATO'
      AND b.required AND b.rollback_required AND b.independent_review_required AND b.min_pass_rate=1
      AND b.false_pass_tolerance=0 AND b.currentness_mode='EXACT_REVISION'
      AND b.activation_condition='{"type":"ALWAYS"}'::jsonb AND s.status='CANDIDATO'
      AND s.created_by_execution_id=e.execution_id AND e.status='COMPLETED'
      AND e.operation_code=carrier AND e.target_code=op
      AND e.manifest->>'ig_policy_receipt_sha256'=private.lf_sha256_jsonb_v1(e.manifest->'bootstrap_closure_proof')
      AND e.manifest->'bootstrap_closure_proof' @> jsonb_build_object('candidate_suite_sha256',old_pin,
        'operation_revision_sha256',prior,'proposal_sha256',candidate,'runtime_activation',false,
        'effect_authority',false,'source_train_execution_id',e.created_by_execution_id)
    FOR SHARE OF b,s,e;
  IF NOT FOUND OR public.lf_test_suite_revision_sha256_v1(old_suite) IS DISTINCT FROM old_pin
     OR (SELECT count(*) FROM public.lf_test_suite_cases c WHERE c.suite_code=old_suite AND c.status='CANDIDATO'
      AND c.created_by_execution_id=predecessor.execution_id)<>11 THEN
    failures:=array_append(failures,'IG_QUIZ_PREDECESSOR_DRIFT');
  END IF;
  IF (SELECT count(*) FROM public.lf_operation_policy_bindings b JOIN public.lf_policy_versions p USING(policy_code)
        WHERE b.operation_code=op AND b.policy_role IN ('SCREEN_PASS_POLICY','OBJECT_PASS_POLICY')
          AND b.required AND b.binding_status='INACTIVE' AND b.distribution_modes=ARRAY['DIRECT']
          AND p.status='CANDIDATE' AND p.policy_version='v0.1'
          AND p.policy_sha=predecessor.manifest->'bootstrap_closure_proof'->'inactive_policy_sha256'->>b.policy_role
          AND p.policy_sha=private.lf_sha256_jsonb_v1(p.policy_payload)
          AND p.created_by_execution_id=predecessor.execution_id AND b.created_by_execution_id=predecessor.execution_id)<>2 THEN
    failures:=array_append(failures,'IG_QUIZ_POLICY_DRIFT');
  END IF;
  IF cardinality(failures)>0 THEN RAISE EXCEPTION '%',array_to_string(failures,' | '); END IF;
  original_fp:=public.lf_required_test_suite_fingerprint_v1('OPERATION',op);
  actor:='EXEC-BOOTSTRAP-IG-QUIZ-R'||(tr.manifest->>'train_run_id');
  request:=jsonb_build_object('scope','IG_QUIZ_CANDIDATE','operation_code',op,
    'prior_revision',prior,'suite_code',new_suite,'binding_code',binding,'proposal_sha256',candidate,'predecessor_sha256',old_pin,'quiz_sha256',new_pin,
    'source_train_execution_id',tr.execution_id,'source_train_request_sha256',tr.request_sha256,
    'governance_bootstrap',true,'bootstrap_operation_code',op,'bootstrap_status_ceiling','SANDBOX_ACTIVE',
    'candidate_only',true,'runtime_activation',false,'production_allowed',false,'effect_authority',false);
  reservation:=public.fn_lf_operation_reserve_execution_v1(actor,carrier,'OPERATION_PROTOCOL_REPAIR',op,
    'ig-quiz:'||tr.execution_id,private.lf_sha256_jsonb_v1(request),tr.execution_id,
    tr.target_repo,tr.target_path,request);
  IF (reservation->>'result'='RESERVED_NEW_EXECUTION' AND reservation->>'execution_id'=actor
    AND reservation->>'status'='IN_PROGRESS' AND reservation->'retired_on_open'='[]'::jsonb
    AND reservation->>'request_sha256'=private.lf_sha256_jsonb_v1(request)) IS NOT TRUE THEN
    RAISE EXCEPTION 'IG_QUIZ_FRESH_RESERVATION_REQUIRED';
  END IF;

  INSERT INTO public.lf_test_suites(suite_code,module_code,name,version,status,execution_policy,metadata,created_by_execution_id)
  SELECT new_suite,module_code,name,'v0.2','CANDIDATO',execution_policy||policy,
       metadata||jsonb_build_object('predecessor_sha256',old_pin),actor
  FROM public.lf_test_suites WHERE suite_code=old_suite;
  INSERT INTO public.lf_test_suite_cases(suite_code,test_code,test_order,story_code,rule_codes,title,test_type,execution_mode,
     severity,preconditions,input_payload,expected_output,prohibited_output,status,metadata,created_by_execution_id)
  SELECT new_suite,test_code,test_order,story_code,rule_codes,
     CASE WHEN test_code='Q11' THEN 'Verificar las respuestas por ámbito con la evidencia de la revisión' ELSE title END,
     test_type,CASE WHEN test_code='Q11' THEN 'NATIVE_REVIEW' ELSE execution_mode END,
     severity,preconditions,CASE WHEN test_code='Q11' THEN input_payload||policy||jsonb_build_object('questions',prompts)||
       '{"probe_code":"NATIVE_REVIEW","evidence_schema_version":"test-evidence/v2"}'::jsonb ELSE input_payload END,
     expected_output,prohibited_output,status,metadata,actor
  FROM public.lf_test_suite_cases WHERE suite_code=old_suite;
  INSERT INTO public.lf_test_requirement_bindings(binding_code,subject_type,subject_code,suite_code,
    required,min_pass_rate,false_pass_tolerance,independent_review_required,rollback_required,
    currentness_mode,activation_condition,status,created_by_execution_id)
  SELECT 'BIND-OP-IG-ADMISSION-V2',subject_type,subject_code,new_suite,required,min_pass_rate,false_pass_tolerance,
    false,rollback_required,currentness_mode,activation_condition,'CANDIDATO',actor
  FROM public.lf_test_requirement_bindings WHERE binding_code='BIND-OP-IG-ADMISSION-V1';
  IF original_fp IS DISTINCT FROM public.lf_required_test_suite_fingerprint_v1('OPERATION',op)
     OR (SELECT count(*) FROM public.lf_test_suite_cases WHERE suite_code=new_suite)<>11
     OR NOT EXISTS (SELECT FROM public.lf_test_suite_cases WHERE suite_code=new_suite AND test_code='Q11'
       AND test_type='SEMANTIC' AND execution_mode='NATIVE_REVIEW' AND input_payload @> policy
       AND input_payload->'questions'=prompts AND (select array_agg(k order by k) from jsonb_object_keys(prompts) k)
       = (select array_agg(k order by k) from jsonb_array_elements_text(input_payload->'required') k))
     THEN RAISE EXCEPTION 'IG_Q11_UNSAFE_SUCCESSION'; END IF;
  suite_sha:=public.lf_test_suite_revision_sha256_v1(new_suite);
  IF suite_sha IS DISTINCT FROM new_pin OR public.lf_test_suite_revision_sha256_v1(old_suite) IS DISTINCT FROM old_pin
     OR NOT EXISTS (SELECT FROM public.lf_test_requirement_bindings b WHERE b.binding_code=binding
       AND b.suite_code=new_suite AND b.subject_code=op AND b.status='CANDIDATO' AND b.required
       AND NOT b.independent_review_required AND b.rollback_required AND b.created_by_execution_id=actor)
  THEN failures:=array_append(failures,'IG_QUIZ_VERIFY_SUCCESSION'); END IF;
  IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM prior
    OR EXISTS (SELECT FROM public.v_lf_operation_policy_snapshot WHERE operation_code=op)
    OR NOT EXISTS (SELECT FROM public.lf_operation_registry x WHERE x.operation_code=op AND to_jsonb(x)=to_jsonb(r))
  THEN failures:=array_append(failures,'Restore IG admission and registry preimage'); END IF;
  IF cardinality(failures)>0 THEN RAISE EXCEPTION '%',array_to_string(failures,' | '); END IF;

  proof:=jsonb_build_object('scope','CANDIDATE_DECLARATION_PROVENANCE_ONLY',
    'source_train_execution_id',tr.execution_id,'operation_revision_sha256',prior,
    'proposal_sha256',candidate,'predecessor_sha256',old_pin,'candidate_suite_sha256',suite_sha,'runtime_activation',false,'effect_authority',false);
  UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=clock_timestamp(),
    updated_by_execution_id=actor,manifest=manifest||jsonb_build_object(
      'bootstrap_closure_proof',proof,'ig_quiz_receipt_sha256',private.lf_sha256_jsonb_v1(proof))
  WHERE execution_id=actor AND status='IN_PROGRESS' AND lease_owner IS NULL AND lease_fence=0;
  IF NOT FOUND OR NOT EXISTS (SELECT FROM public.lf_operation_execution e
    WHERE e.execution_id=actor AND e.status='COMPLETED' AND e.created_by_execution_id=tr.execution_id
      AND e.manifest->'bootstrap_closure_proof'=proof
      AND e.manifest->>'ig_quiz_receipt_sha256'=private.lf_sha256_jsonb_v1(proof)) THEN
    RAISE EXCEPTION 'IG_QUIZ_PROVENANCE_CLOSE_FAILED';
  END IF;
END
$candidate$;
