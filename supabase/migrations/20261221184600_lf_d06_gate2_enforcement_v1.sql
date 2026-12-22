-- #6045. D06 for new governed GATE2/OIDC profile executions. Never migrate historical pins.
BEGIN;
DO $profile$
DECLARE
 op constant text := 'EJECUCION_PERFIL_LF';
 code constant text := 'CONTRACT-EJECUCION-PERFIL-LF-v0.1';
 prior constant text := '90ce306143ef72995fc56e1e1a92fd3492272cdc7fab89ee8c6348c8b5c8e14e';
 fp constant text := '3963d71695dc053388b370c52027f610dd6cbee45e464183293ad6f09591aee0';
 producer constant text := 'public.lf_record_profile_execution_step_v1(text,text,text,jsonb,text)';
 core constant text := 'public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)';
 admission constant text := 'public.lf_profile_execution_begin_v1(text,text,text,text,text,text,text,jsonb)';
 prod_sha constant text := '477cd1220dc1e3fe53adca1c0ddc6ac8cef4df5b6c92f9f49a76122831b48273';
 core_sha constant text := 'd0299b7cea4fa8dcd3f5b053d33d59d6af9add96cd028bf4570de1d85dd9d537';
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
    AND e.target_code~'^[0-9]{14}_lf_d06_gate2_enforcement_v1$'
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
 IF c.contract_code<>code OR c.contract_sha IS DISTINCT FROM private.lf_sha256_jsonb_v1(material) OR c.allowed#>>'{lifecycle,recorder,mode}' IS DISTINCT FROM 'ENFORCED'
    OR private.lf_sha256_jsonb_v1(material) IS DISTINCT FROM '217802d0e102b86b9774254cb82ebd37a86f993697ffafd041b0987d5835b12c'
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
 IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
     WHERE oid='public.lf_d07_recorded_step_recovery_v1(text,text,text,text,text)'::regprocedure)
      IS DISTINCT FROM '3afb6d25238857220d5966368e94de7102fed0f95e632bf1caa67a04a1a110fd'
 THEN failures:=array_append(failures,'Reaudit the D07 same-step port'); END IF;
 IF EXISTS (SELECT FROM public.lf_operation_contracts x CROSS JOIN LATERAL
   jsonb_array_elements(x.allowed#>'{lifecycle,events}') t(v)
   WHERE x.operation_code<>op AND x.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
     AND v->>'recorder_core_definition_sha256'=core_sha)
 THEN failures:=array_append(failures,'Obtain authority for other current core bindings first'); END IF;
 SELECT failures||ARRAY(SELECT 'Reaudit '||sig FROM (VALUES
   ('public.lf_execution_owner_declare_v1(text,text,text)','ce9d73dad46d463a6b4e138ddc27348827c1f0e2d44777aed754f9b4b037880f'),
   ('public.lf_profile_execution_begin_from_handoff_v1(jsonb,text,text,text,text,text,text,jsonb)','6a51e281cdd207f577b4516e1fe075f000965cb8a604e103172f12f851f7b83c'),
   ('public.lf_execution_admit_v1(text,jsonb)','10eeabeab20e30a368835de062ddba1538a796fd68c3c2ec5afbf00a02442133'),
   ('private.lf_execution_lane_v1(text)','6ef0a73a39eb58c4b8e384564cadf76aab09b23a1919cb28f3566bc75fdb1e1f'),
   ('private.lf_d07_recorded_step_scope_v1(text)','b89a97bbff23e3a01857fce6b2d82a711756abaee38e75e9fbf9210f39252d8b')
 ) dep(sig,sha) WHERE (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
    WHERE oid=to_regprocedure(sig)) IS DISTINCT FROM sha) INTO failures;
 -- Never strand a previously enforced retry on a superseded revision.
 IF EXISTS (SELECT FROM public.lf_operation_execution e WHERE e.operation_code=op
    AND e.status='IN_PROGRESS' AND e.target_code=c.allowed#>>'{lifecycle,recorder,target}'
    AND e.created_at>=(c.allowed#>>'{lifecycle,recorder,from}')::timestamptz
    AND e.manifest->'gate2_auto_materialized'='true'::jsonb
    AND e.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1')
 THEN failures:=array_append(failures,'Finish the current enforced profile on its original revision before Train'); END IF;
 -- Check real pre-cutover observations here. New admissions verify their own carrier.
 IF NOT EXISTS (
   SELECT FROM public.lf_operation_execution e JOIN private.lf_execution_transition_receipts_v1 r USING(execution_id)
   WHERE e.operation_code=op AND e.target_code=c.allowed#>>'{lifecycle,recorder,target}'
     AND r.decision_material->'recorder_observation' @> '{"mode":"ENFORCED","applied":true}'::jsonb
     AND e.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
     AND r.occurrence->>'operation_revision_sha256'=prior
     AND r.occurrence->>'execution_id'=e.execution_id AND r.occurrence->>'step_id'=r.step_id
     AND r.occurrence->>'authority_receipt_ref' LIKE 'github-oidc://'||e.target_repo||'/actions/runs/%'
     AND r.occurrence->>'request_sha256' ~ '^[0-9a-f]{64}$'
     AND r.receipt_sha256=private.lf_sha256_jsonb_v1(r.decision_material)
     AND r.decision_material->'occurrence'=r.occurrence
     AND r.decision_material#>>'{stage_context,harness,producer_binding,state}'='DECLARATION_VERIFIED'
     AND r.decision_material#>>'{stage_context,harness,step_contract_pin_match}'='true'
     AND r.decision_material#>>'{occurrence_binding,phase}'='OBSERVED')
 THEN failures:=array_append(failures,'Verify a genuine OIDC observation on the current revision before cutover'); END IF;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION 'D06_GATE2_PREFLIGHT: %',failures; END IF;

<<install>>
DECLARE
 a text:=pg_get_functiondef(core::regprocedure);
 b text:=pg_get_functiondef('public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)'::regprocedure);
 old_scope text:=$old$  -- Server-selected scope. No historical attempt or other profile changes mode.
  if v_execution.operation_code='EJECUCION_PERFIL_LF' and v_execution.target_code='PERFIL-PROCESS-ARCHITECT-LF'
     and v_execution.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1' then
    select allowed#>'{lifecycle,recorder}' into strict v_policy from public.lf_operation_contracts
     where operation_code=v_execution.operation_code and status in ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
       and jsonb_typeof(allowed->'lifecycle')='object' and contract_sha ~ '^[0-9a-f]{64}$';
    v_enforce:=coalesce(v_policy->>'mode'='ENFORCED' and v_policy->>'target'=v_execution.target_code
      and v_execution.created_at>=(v_policy->>'from')::timestamptz,false);
$old$;
 new_scope text:=$scope$  -- Scope is fixed at admission. Retries before the cut retain the preceding policy.
  if v_execution.operation_code='EJECUCION_PERFIL_LF'
     and v_execution.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
     and v_execution.manifest->'gate2_auto_materialized'='true'::jsonb then
    select allowed#>'{lifecycle,recorder}' into strict v_policy from public.lf_operation_contracts
     where operation_code=v_execution.operation_code and status in ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
       and jsonb_typeof(allowed->'lifecycle')='object' and contract_sha ~ '^[0-9a-f]{64}$';
    if (v_policy @> '{"mode":"ENFORCED","scope":"GATE2_OIDC"}'::jsonb
        and isfinite((v_policy->>'from')::timestamptz) and v_execution.created_at is not null) is not true then
      raise exception 'Restore the qualified GATE2/OIDC recorder policy and admission timestamp';
    end if;
    v_enforce:=v_execution.created_at>=(v_policy->>'from')::timestamptz
      or coalesce(v_policy#>>'{previous,target}'=v_execution.target_code
        and v_execution.created_at>=(v_policy#>>'{previous,from}')::timestamptz,false);
$scope$;
 old_gate text:=$old$OR e.target_code IS DISTINCT FROM 'PERFIL-PROCESS-ARCHITECT-LF'$old$;
 new_gate text:=$gate$OR e.manifest->'gate2_auto_materialized' IS DISTINCT FROM 'true'::jsonb
      OR e.manifest->>'governed_caller_method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'$gate$;
BEGIN
 IF encode(sha256(convert_to(b,'UTF8')),'hex') IS DISTINCT FROM '1519dfed43f61c57883d8a1f69511f070d24d5e3dc91d042520e0076fc026652'
    OR array_length(string_to_array(a,old_scope),1) IS DISTINCT FROM 2
    OR array_length(string_to_array(b,old_gate),1) IS DISTINCT FROM 2
 THEN RAISE EXCEPTION 'Rebase both recorder and transition scopes on the live definitions'; END IF;
 EXECUTE replace(b,old_gate,new_gate);
 EXECUTE replace(a,old_scope,new_scope);
END install;
 SELECT * INTO STRICT c FROM public.lf_operation_contracts WHERE operation_code=op AND contract_code=code;
 material:=to_jsonb(c)-ARRAY['contract_sha','created_at','updated_at','created_by_execution_id','updated_by_execution_id'];
 SELECT encode(sha256(convert_to(pg_get_functiondef(core::regprocedure),'UTF8')),'hex') INTO digest;
 SELECT jsonb_agg(CASE WHEN v->>'recorder_core_ref'=core AND v->>'recorder_core_definition_sha256'=core_sha
    THEN jsonb_set(v,'{recorder_core_definition_sha256}',to_jsonb(digest)) ELSE v END ORDER BY i)
 INTO events FROM jsonb_array_elements(c.allowed#>'{lifecycle,events}') WITH ORDINALITY t(v,i);
 IF digest IS NULL OR digest=core_sha OR jsonb_array_length(events)<>41
   OR (SELECT count(*) FROM jsonb_array_elements(events) t(v) WHERE v->>'recorder_core_definition_sha256'=digest)<>40
 THEN RAISE EXCEPTION 'Reconcile all forty recorder bindings and preserve ADMIT'; END IF;
 c.allowed:=jsonb_set(jsonb_set(c.allowed,'{lifecycle,events}',events),'{lifecycle,recorder}',
    jsonb_build_object('mode','ENFORCED','scope','GATE2_OIDC','from',clock_timestamp(),
      'previous',c.allowed#>'{lifecycle,recorder}'));
 digest:=private.lf_sha256_jsonb_v1(material||jsonb_build_object('allowed',c.allowed));
 UPDATE public.lf_operation_contracts SET allowed=c.allowed,contract_sha=digest,updated_by_execution_id=train.execution_id
 WHERE operation_code=op AND contract_code=code AND contract_sha=c.contract_sha;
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
 boot:='EXEC-D06-GATE2-TRAIN-'||(train.manifest->>'train_run_id');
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
