-- #6045. D06 for new governed Process executions. Never migrate historical pins.
BEGIN;
DO $profile$
DECLARE
 op constant text := 'EJECUCION_PERFIL_LF';
 code constant text := 'CONTRACT-EJECUCION-PERFIL-LF-v0.1';
 prior constant text := 'dcc8d096ab96b6dc5eed1a4e1354a786c9ec4b1247bbeca86604ab49bb5552ce';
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
    AND e.target_code~'^[0-9]{14}_lf_d06_process_enforcement_v1$'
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
 IF c.contract_code<>code OR c.contract_sha IS DISTINCT FROM private.lf_sha256_jsonb_v1(material) OR c.allowed#>'{lifecycle,recorder}' IS NOT NULL
    OR private.lf_sha256_jsonb_v1(material) IS DISTINCT FROM 'f2ae208cda2abbf9bfb5613ab8abe7ceac8c5634946806daa1ac092bd10d9d50'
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
   ('public.lf_execution_owner_declare_v1(text,text,text)','9f9ac66a4ca9aebadbab9ebf96c9309d9ce1469c4b414e074aa4c332e979731d'),
   ('public.lf_profile_execution_begin_from_handoff_v1(jsonb,text,text,text,text,text,text,jsonb)','9aafc7ea578230bf773c42c9df21dbced60333bdad16fa17c994b00b137a9784'),
   ('public.lf_execution_admit_v1(text,jsonb)','10eeabeab20e30a368835de062ddba1538a796fd68c3c2ec5afbf00a02442133'),
   ('private.lf_execution_lane_v1(text)','6ef0a73a39eb58c4b8e384564cadf76aab09b23a1919cb28f3566bc75fdb1e1f'),
   ('private.lf_d07_recorded_step_scope_v1(text)','b89a97bbff23e3a01857fce6b2d82a711756abaee38e75e9fbf9210f39252d8b')
 ) dep(sig,sha) WHERE (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
    WHERE oid=to_regprocedure(sig)) IS DISTINCT FROM sha) INTO failures;
 -- Check real pre-cutover observations here. New admissions verify their own carrier.
 IF NOT EXISTS (
   SELECT FROM public.lf_operation_execution e JOIN private.lf_execution_transition_receipts_v1 r USING(execution_id)
   WHERE e.operation_code=op AND e.target_code='PERFIL-PROCESS-ARCHITECT-LF'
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
 IF cardinality(failures)>0 THEN RAISE EXCEPTION 'D06_PROCESS_PREFLIGHT: %',failures; END IF;
<<bind_owner>>
DECLARE
 owner_fn regprocedure:='public.lf_execution_owner_declare_v1(text,text,text)';
 begin_fn regprocedure:='public.lf_profile_execution_begin_from_handoff_v1(jsonb,text,text,text,text,text,text,jsonb)';
 owner_src text:=pg_get_functiondef(owner_fn);
 begin_src text:=pg_get_functiondef(begin_fn);
 anchor text;
BEGIN
 -- A lane inferred from the manifest is not a durable declaration.
 anchor:=' cur := private.lf_execution_lane_v1(p_execution_id);';
 owner_src:=replace(owner_src,anchor,anchor||$owner$
 IF e.operation_code='EJECUCION_PERFIL_LF'
    AND e.manifest->>'profile_native_execution_identity'='GITHUB_OIDC_RUN_ID_V1'
    AND e.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1' THEN
   DECLARE pinned private.lf_execution_pins_v1%ROWTYPE; caller_stack text;
   BEGIN
     pinned:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
     IF cur IS DISTINCT FROM p_lane OR e.manifest->>'executor_mode' IS DISTINCT FROM p_lane
        OR p_owner IS DISTINCT FROM e.execution_id THEN
       RETURN jsonb_build_object('outcome','BLOCKED','code','OWNER_ALREADY_DECLARED',
         'action','Use the same admitted execution and its manifest lane.');
     END IF;
     IF pinned.seq IS NOT NULL THEN
       IF pinned.pin_key IS DISTINCT FROM p_lane OR pinned.pin_payload->>'owner' IS DISTINCT FROM p_owner
          OR pinned.pin_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(jsonb_build_object('lane',p_lane,'owner',p_owner)) THEN
         RETURN jsonb_build_object('outcome','BLOCKED','code','OWNER_ALREADY_DECLARED',
           'action','Reconcile the original owner pin without replacing it.');
       END IF;
     ELSE
       GET DIAGNOSTICS caller_stack = PG_CONTEXT;
       IF split_part(caller_stack,chr(10),2) !~ '^PL/pgSQL function (public[.])?lf_profile_execution_begin_from_handoff_v1[(]'
          OR e.created_by_execution_id IS DISTINCT FROM p_owner
          OR EXISTS(SELECT FROM public.lf_operation_execution_steps x
            WHERE x.execution_id=p_execution_id AND x.step_id<>'init_execution') THEN
         RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_ADMITTED',
           'action','Use fresh GATE2 admission. Do not backfill an existing execution.');
       END IF;
       -- Fall through to the existing E1 insert under the existing execution lock.
       cur:=NULL;
     END IF;
   END;
 END IF;
$owner$);
 IF strpos(owner_src,'GET DIAGNOSTICS caller_stack')=0 THEN
   RAISE EXCEPTION 'Reconcile the owner declaration anchor with production'; END IF;
 EXECUTE owner_src;

 -- Preserve the separate non-OIDC repair route. Include authenticated new
 -- repair reservations in the same identity and structural checks.
 begin_src:=replace(begin_src,$old$  -- Older callers, replay, and governed repair lanes keep their existing path.
  IF v_begin->>'result'='RESERVED_NEW_EXECUTION'
     AND NOT v_repair_write$old$,$new$  -- Older callers and replay keep their existing path.
  IF v_begin->>'result'='RESERVED_NEW_EXECUTION'
     AND (NOT v_repair_write OR p_manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1')$new$);
 anchor:=$at$    v_begin:=v_begin||jsonb_build_object('harness_structural_admission',$at$;
 begin_src:=replace(begin_src,anchor,$admit$    DECLARE
      lane0 text; declaration0 jsonb; carrier0 jsonb; owner_pin private.lf_execution_pins_v1%ROWTYPE;
    BEGIN
      SELECT e.manifest->>'executor_mode' INTO STRICT lane0 FROM public.lf_operation_execution e
       WHERE e.execution_id=p_execution_id AND e.operation_code='EJECUCION_PERFIL_LF'
         AND e.manifest->>'caller_run_id'=p_manifest->>'caller_run_id'
         AND e.manifest->>'profile_native_execution_identity'='GITHUB_OIDC_RUN_ID_V1'
         AND e.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1';
      IF lane0 IS DISTINCT FROM v_mode OR private.lf_execution_lane_v1(p_execution_id) IS DISTINCT FROM lane0 THEN
        RAISE EXCEPTION 'Reconcile the authenticated executor and the persisted manifest lane'; END IF;
      declaration0:=public.lf_execution_owner_declare_v1(p_execution_id,lane0,p_actor_execution_id);
      owner_pin:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
      carrier0:=private.lf_d07_recorded_step_scope_v1(p_execution_id);
      IF declaration0->>'outcome' IS DISTINCT FROM 'DECLARED'
        OR declaration0->'idempotent' IS DISTINCT FROM 'false'::jsonb
        OR owner_pin.seq IS NULL OR owner_pin.pin_key IS DISTINCT FROM lane0
        OR owner_pin.pin_payload->>'owner' IS DISTINCT FROM p_execution_id
        OR owner_pin.pin_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(jsonb_build_object('lane',lane0,'owner',p_execution_id))
        OR carrier0->>'basis' IS DISTINCT FROM 'PINNED_OWNER'
        OR carrier0->>'owner' IS DISTINCT FROM p_execution_id OR carrier0->>'lane' IS DISTINCT FROM lane0
        OR carrier0->>'owner_lane_sha256' IS DISTINCT FROM owner_pin.pin_sha256
        OR carrier0->>'repository' IS DISTINCT FROM p_target_repo
        OR carrier0->>'workflow_ref' IS DISTINCT FROM p_manifest->>'caller_workflow_ref' THEN
        RAISE EXCEPTION 'Reconcile the GATE2 owner pin and D07 carrier before retrying admission';
      END IF;
      v_begin:=v_begin||jsonb_build_object('owner_lane',lane0,'owner_lane_sha256',owner_pin.pin_sha256);
    END;
$admit$||anchor);
 IF strpos(begin_src,'declaration0:=public.lf_execution_owner_declare_v1')=0
    OR strpos(begin_src,'AND (NOT v_repair_write OR p_manifest')=0 THEN
   RAISE EXCEPTION 'Rebase fresh admission after the four structural pins and before router'; END IF;
 EXECUTE begin_src;
END bind_owner;
<<install>>
DECLARE
 core regprocedure:='public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)';
 gate regprocedure:='public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)';
 a text:=pg_get_functiondef(core); b text:=pg_get_functiondef(gate);
 old text; replacement text;
BEGIN
 IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid=core)
    IS DISTINCT FROM '1e65138676ffa2989835c2af646ddd28ac33a35167785778cec66e7f9a615e5f'
 OR (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid=gate)
    IS DISTINCT FROM 'ce16c4a40a2d33f4a97de2be55784ec51f36a74334b741caee39549cf476d397'
 THEN RAISE EXCEPTION 'Rebase both D06 functions on the deployed definitions'; END IF;

 -- Internal recorder envelope only. No occurrence supplied by the caller.
 b:=replace(b,'recorder_shadow boolean;', 'recorder_enforced boolean; recorder_stack text; recorder_shadow boolean;');
 b:=replace(b,$old$recorder_shadow:=coalesce(p_occurrence='{"mode":"SHADOW"}'::jsonb$old$,
 $new$recorder_enforced:=coalesce(p_occurrence='{"mode":"ENFORCED"}'::jsonb,false);
 IF recorder_enforced THEN
   GET DIAGNOSTICS recorder_stack = PG_CONTEXT;
   IF split_part(recorder_stack,chr(10),2) !~ '^PL/pgSQL function (public[.])?lf_record_operation_step_core_v1[(]'
      OR e.operation_code IS DISTINCT FROM 'EJECUCION_PERFIL_LF'
      OR e.target_code IS DISTINCT FROM 'PERFIL-PROCESS-ARCHITECT-LF'
      OR p_event NOT IN ('ENTER','RETRY') THEN
     RAISE EXCEPTION 'Use the governed profile recorder for D06 enforcement';
   END IF;
 END IF;
 recorder_shadow:=coalesce((recorder_enforced OR p_occurrence='{"mode":"SHADOW"}'::jsonb)$new$);
 b:=replace(b,$old$'mode','SHADOW',
   'applied',false,$old$,$new$'mode',CASE WHEN recorder_enforced THEN 'ENFORCED' ELSE 'SHADOW' END,
   'applied',recorder_enforced,$new$);
 -- Keep the envelope restrictions, OIDC derivation and existing lack of effect authority.
 IF strpos(b,'GET DIAGNOSTICS recorder_stack')=0 OR strpos(b,'''applied'',recorder_enforced')=0
 THEN RAISE EXCEPTION 'Review the D06 envelope and seal anchors'; END IF;
 EXECUTE b;

 a:=replace(a,'v_shadow_receipt jsonb;', 'v_enforce boolean:=false; v_policy jsonb; v_order jsonb; v_shadow_receipt jsonb;');
 old:=$old$  -- A1: observe the official D06 transition before the legacy recorder
  -- evaluates/persists a new step attempt. No caller can select enforcement;
  -- replay, identity/contract guards, and all legacy outcomes remain unchanged.
  begin$old$;
 replacement:=$scope$  -- Server-selected scope. No historical attempt or other profile changes mode.
  if v_execution.operation_code='EJECUCION_PERFIL_LF' and v_execution.target_code='PERFIL-PROCESS-ARCHITECT-LF'
     and v_execution.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1' then
    select allowed#>'{lifecycle,recorder}' into strict v_policy from public.lf_operation_contracts
     where operation_code=v_execution.operation_code and status in ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
       and jsonb_typeof(allowed->'lifecycle')='object' and contract_sha ~ '^[0-9a-f]{64}$';
    v_enforce:=coalesce(v_policy->>'mode'='ENFORCED' and v_policy->>'target'=v_execution.target_code
      and v_execution.created_at>=(v_policy->>'from')::timestamptz,false);
    if v_enforce and (private.lf_d07_recorded_step_scope_v1(p_execution_id) is null
      or (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256
        is distinct from public.lf_operation_revision_sha256_v1(v_execution.operation_code)) then
      raise exception 'Recover the same pinned D07 carrier and revision before recording this step';
    end if;
  end if;
  begin$scope$;
 IF strpos(a,old)=0 THEN RAISE EXCEPTION 'Review the recorder entry anchor'; END IF;
 a:=replace(a,old,replacement);
 a:=replace(a,$old$'{"mode":"SHADOW"}'::jsonb,$old$,
   $new$jsonb_build_object('mode',case when v_enforce then 'ENFORCED' else 'SHADOW' end),$new$);
 a:=replace(a,'-- Observation cannot become', 'if v_enforce then raise; end if; -- Observation cannot become');
 a:=replace(a,'  if v_block_code is not null then v_derived_result',
 $apply$  if v_enforce then
    if (v_shadow_receipt->>'receipt_sha256'=private.lf_sha256_jsonb_v1(v_shadow_receipt-'receipt_sha256')
       and v_shadow_receipt->>'execution_id'=p_execution_id and v_shadow_receipt->>'step_id'=p_step_id
       and v_shadow_receipt->>'event'=case when v_existing_retryable then 'RETRY' else 'ENTER' end
       and v_shadow_receipt @> '{"recorder_observation":{"mode":"ENFORCED","applied":true},"effect_authority":false}'::jsonb
       and v_shadow_receipt#>>'{recorder_observation,payload_sha256}'=private.lf_sha256_jsonb_v1(p_evidence_payload)
       and v_shadow_receipt#>>'{stage_context,harness,producer_binding,state}'='DECLARATION_VERIFIED'
       and v_shadow_receipt#>>'{stage_context,harness,step_contract_pin_match}'='true'
       and v_shadow_receipt#>>'{occurrence,execution_id}'=p_execution_id
       and v_shadow_receipt#>>'{occurrence,step_id}'=p_step_id
       and v_shadow_receipt#>>'{occurrence,authority_receipt_ref}' like 'github-oidc://'||v_execution.target_repo||'/actions/runs/%'
       and v_shadow_receipt#>>'{occurrence,request_sha256}' ~ '^[0-9a-f]{64}$'
       and v_shadow_receipt->>'decision' in ('ALLOW','ALLOW_WITH_UNDETERMINED','BLOCK','REPAIR')) is not true then
      raise exception 'Reconcile D06 identity, envelope, pins and OIDC on the same step';
    end if;
    if v_shadow_receipt->>'decision' in ('BLOCK','REPAIR') then
      v_block_code:=coalesce(v_block_code,v_shadow_receipt#>>'{codes,0}',v_contract.blocking_code,'STEP_BLOCKED');
      v_block_details:=coalesce(v_block_details,'{}'::jsonb)||jsonb_build_object(
        'd06_receipt',v_shadow_receipt->>'receipt_sha256','d06_codes',v_shadow_receipt->'codes',
        'd06_decision',v_shadow_receipt->>'decision');
    end if;
  end if;
$apply$||'  if v_block_code is not null then v_derived_result');
 a:=replace(a,'    raise warning ''D07_RECORDED_STEP_ORDER_UNAVAILABLE',
   '    if v_enforce then raise; end if; raise warning ''D07_RECORDED_STEP_ORDER_UNAVAILABLE');
 a:=replace(a,'  if v_derived_result=v_binding.clean_result_value and p_close_on_report_output',
 $order$  if v_enforce and v_shadow_receipt->>'decision' in ('BLOCK','REPAIR') then
    v_order:=v_d07_recorded->'order';
    if (v_order->>'execution_id'=p_execution_id and v_order->>'step_id'=p_step_id
      and v_order->>'source_d06_receipt_sha256'=v_shadow_receipt->>'receipt_sha256'
      and v_order->>'state' in ('OFFERED','BLOCKED') and nullif(btrim(v_order->>'action'),'') is not null
      and v_order->>'deadline' is not null and isfinite((v_order->>'deadline')::timestamptz)
      and (v_order->>'state'='BLOCKED' or (v_order->>'deadline')::timestamptz>clock_timestamp())
      and v_order->'budget' ?& array['max_attempts','attempts_used','remaining']
      and v_order->'carrier'=private.lf_d07_recorded_step_scope_v1(p_execution_id)) is not true then
      raise exception 'Recover the same D07 order with its original deadline, carrier and budget';
    end if;
  end if;
$order$||'  if v_derived_result=v_binding.clean_result_value and p_close_on_report_output');
 IF strpos(a,'v_order:=v_d07_recorded')=0 OR strpos(a,'v_shadow_receipt @>')=0 OR strpos(a,'case when v_enforce')=0
 THEN RAISE EXCEPTION 'Review gate, persistence and recovery anchors'; END IF;
 EXECUTE a;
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
    jsonb_build_object('mode','ENFORCED','target','PERFIL-PROCESS-ARCHITECT-LF','from',clock_timestamp()));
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
 boot:='EXEC-D06-PROCESS-TRAIN-'||(train.manifest->>'train_run_id');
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
