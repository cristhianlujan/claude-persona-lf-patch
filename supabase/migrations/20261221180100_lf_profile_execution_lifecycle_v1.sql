-- #6045. Metadata only. No changes to existing executions, pins or enforcement.
BEGIN;
DO $profile$
DECLARE
 op constant text := 'EJECUCION_PERFIL_LF';
 code constant text := 'CONTRACT-EJECUCION-PERFIL-LF-v0.1';
 prior constant text := 'b78d19319f9a810a571819e0daef4bcd0e32eb3c223135e1e8b506fccb1103da';
 fp constant text := '3963d71695dc053388b370c52027f610dd6cbee45e464183293ad6f09591aee0';
 producer constant text := 'public.lf_record_profile_execution_step_v1(text,text,text,jsonb,text)';
 core constant text := 'public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)';
 admission constant text := 'public.lf_profile_execution_begin_v1(text,text,text,text,text,text,text,jsonb)';
 prod_sha constant text := '477cd1220dc1e3fe53adca1c0ddc6ac8cef4df5b6c92f9f49a76122831b48273';
 core_sha constant text := '33d242e57c57c7a07cfd49d124cc0cd8a97ff9c1626e10a8d8702173f81717d0';
 admit_sha constant text := '22d3b14c59bf79b8e8a021425759334067d74d2788657abc7b21b70d6af3bc2e';
 evidence constant text := '8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde';
 registered constant text := '9b7d7e8799a0975ee90a04ccf0de27da92a12c18de551c71992cd519cdbcb0c9';
 train public.lf_operation_execution%ROWTYPE;
 c public.lf_operation_contracts%ROWTYPE;
 steps jsonb; events jsonb; item jsonb; ctx jsonb; material jsonb; result jsonb;
 digest text; rev text; boot text; failures text[] := '{}';
BEGIN
 SELECT e.* INTO STRICT train FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
    AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
    AND e.target_code~'^[0-9]{14}_lf_profile_execution_lifecycle_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
    AND e.manifest->>'head_sha' ~ '^[0-9a-f]{40}$';
  IF public.lf_router_downstream_authority_validate_v1(train.execution_id)->>'code'
      IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
   RAISE EXCEPTION 'PROFILE_LIFECYCLE_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution.';
 END IF;
 LOCK TABLE public.lf_operation_contracts IN SHARE ROW EXCLUSIVE MODE;
 SELECT * INTO STRICT c FROM public.lf_operation_contracts
 WHERE operation_code=op AND status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO');
 material:=to_jsonb(c)-ARRAY['contract_sha','created_at','updated_at','created_by_execution_id','updated_by_execution_id'];
 steps:=private.lf_step_contract_set_v1(op);
 IF c.contract_code<>code OR c.contract_sha IS NOT NULL OR c.allowed?'lifecycle'
    OR private.lf_sha256_jsonb_v1(material) IS DISTINCT FROM '772d4ef7f495f441f0a3458ee93a661b5738cb8b87d290e53034661012651390'
    OR private.lf_sha256_jsonb_v1(steps) IS DISTINCT FROM '61db2e0319feb9297d07db3f428f90b696e346a3a4f718662e19c2877d8fcce1'
    OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM prior
    OR public.lf_qualification_current_v1('OPERATION',op,prior) IS NOT TRUE
 THEN failures:=array_append(failures,'Rebase against the unique qualified contract and step pins'); END IF;
 IF EXISTS(SELECT FROM public.lf_operation_execution WHERE operation_code=op AND lease_expires_at>clock_timestamp() AND status='IN_PROGRESS')
 THEN failures:=array_append(failures,'Wait for active profile leases to finish'); END IF;
 IF public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM fp
    OR public.lf_test_suite_revision_sha256_v1('TS-PROFILE-OP-EXECUTION-V1') IS DISTINCT FROM 'a2113525ee8f5eb51c80b94a841b5dd638613c20a7d01dabafbda849de3eb0ee'
 THEN failures:=array_append(failures,'Requalify the current suite before changing the contract'); END IF;
 SELECT failures||ARRAY(SELECT 'Reaudit producer '||sig FROM
   (VALUES (producer,prod_sha),(core,core_sha),(admission,admit_sha)) f(sig,sha)
   WHERE encode(sha256(convert_to(pg_get_functiondef(to_regprocedure(sig)),'UTF8')),'hex') IS DISTINCT FROM sha)
 INTO failures;
 SELECT failures||ARRAY(SELECT 'Restore unique provenance for '||ev FROM
   (VALUES ('STEP_EVIDENCE',evidence),('EXECUTION_REGISTERED',registered)) v(ev,sha)
   WHERE (SELECT count(*) FROM public.v_lf_event_contract_provenance_effective_v4 p
     WHERE p.event_type=v.ev AND p.contract_sha256=v.sha AND p.contract_version=1 AND p.provenance_valid)<>1)
 INTO failures;
 -- One registration. ENTER and RETRY are emitted by the recorder.
 -- PRODUCE and COMPLETE are mapped actions, not claims of observed occurrences.
 SELECT jsonb_agg(jsonb_build_object('step_id',s.key,'step_contract_sha256',s.value,
   'event_code',m.event_code,'harness_action',m.harness_event) ||
   CASE WHEN s.key='init_execution' THEN jsonb_build_object('event_contract_sha256',registered,
     'producer_ref',admission,'producer_definition_sha256',admit_sha)
   ELSE jsonb_build_object('event_contract_sha256',evidence,'producer_ref',producer,
     'producer_definition_sha256',prod_sha,'recorder_core_ref',core,'recorder_core_definition_sha256',core_sha)
   END ORDER BY s.key,m.harness_event) INTO events
 FROM jsonb_each_text(steps) s JOIN private.lf_harness_event_map_v1 m ON
   (s.key='init_execution' AND m.harness_event='ADMIT' AND m.event_code='EXECUTION_REGISTERED')
   OR (s.key<>'init_execution' AND m.harness_event IN ('ENTER','RETRY','PRODUCE','COMPLETE') AND m.event_code='STEP_EVIDENCE');
 IF jsonb_array_length(events) IS DISTINCT FROM 41 OR
    (SELECT count(DISTINCT (v->>'step_id',v->>'harness_action')) FROM jsonb_array_elements(events) t(v))<>41
 THEN failures:=array_append(failures,'Reconcile the action map with the eleven pinned steps'); END IF;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION 'PROFILE_LIFECYCLE_PREFLIGHT: %', failures; END IF;
 c.allowed:=c.allowed||jsonb_build_object('lifecycle',jsonb_build_object('version',1,'domain','plataforma','events',events));
 digest:=private.lf_sha256_jsonb_v1(material||jsonb_build_object('allowed',c.allowed));
 UPDATE public.lf_operation_contracts SET allowed=c.allowed,contract_sha=digest,updated_by_execution_id=train.execution_id
 WHERE operation_code=op AND contract_code=code AND contract_sha IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'Recheck the contract before retrying Train'; END IF;
 FOR item IN SELECT DISTINCT v- 'harness_action' FROM jsonb_array_elements(events) t(v) LOOP
   ctx:=private.lf_operation_stage_contract_readback_v1(jsonb_build_object(
     'schema_version','LF_OPERATION_STAGE_QUERY_V1','mode','CURRENT','request_ref',train.execution_id,'operation_code',op,
     'operation_contract_code',code,'step_id',item->>'step_id','event_code',item->>'event_code'));
   IF ctx->>'state' IS DISTINCT FROM 'PRESENT' OR ctx#>>'{event,state}' IS DISTINCT FROM 'PRESENT'
      OR ctx#>>'{stage,contract_sha256}' IS DISTINCT FROM item->>'step_contract_sha256'
      OR ctx#>>'{event,contract_sha256}' IS DISTINCT FROM item->>'event_contract_sha256'
   THEN failures:=array_append(failures,'Reconcile stage and event pins for '||(item->>'step_id')); END IF;
 END LOOP;
 rev:=public.lf_operation_revision_sha256_v1(op);
 IF rev IS NULL OR rev=prior OR cardinality(failures)>0 THEN
   RAISE EXCEPTION 'Recheck revision and stage readbacks: %',failures; END IF;
 boot:='EXEC-PROFILE-LIFECYCLE-TRAIN-'||(train.manifest->>'train_run_id');
 result:=public.lf_operation_requalification_bootstrap_v1(boot,op,'PROFILE_EXECUTION',
   encode(sha256(convert_to(boot||rev||fp||train.execution_id,'UTF8')),'hex'),boot,boot,train.manifest->>'head_sha');
 IF result->>'execution_id' IS DISTINCT FROM boot OR result->>'revision_sha256' IS DISTINCT FROM rev
    OR result->>'suite_set_fingerprint' IS DISTINCT FROM fp
    OR result->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED'
    OR NOT coalesce(result @> '{"qualification_current":true,"runtime_activation":false,"production_activation":false,"promotion_authorized":false,"router_activation_authorized":false}',false)
    OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT TRUE
    OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM rev
    OR NOT EXISTS(SELECT FROM public.lf_qualification_receipts q JOIN public.lf_test_suite_runs r ON r.suite_run_id=ANY(q.suite_run_ids)
      WHERE q.qualification_id=(result#>>'{qualification,qualification_id}')::uuid AND q.subject_code=op
      AND q.revision_sha256=rev AND q.created_by_execution_id=boot AND q.invalidated_at IS NULL
      AND r.execution_id=boot AND r.suite_code='TS-PROFILE-OP-EXECUTION-V1'
      AND r.status='PASSED' AND r.tests_total=15 AND r.tests_passed=15)
 THEN RAISE EXCEPTION 'Review the official qualification receipt and restore 15/15 before retrying'; END IF;
END
$profile$;
COMMIT;
