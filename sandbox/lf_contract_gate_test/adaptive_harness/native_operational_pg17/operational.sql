-- Real local PG17 operation. Same existing pins, dispatch queue, lease/fence,
-- common recorder and attempt ledger. No new registry or production write path.

-- Parent relationship is the same immutable operation-contract material on
-- both executions, bound at admission. No independent registry or effect grant.
-- Dynamic continuation: only a choice envelope is declared at admission.
-- The binding is derived from the *consumed* discovery step and appended to
-- the existing pin store. No update to the parent request or operation revision.
CREATE FUNCTION private.lf_native_sandbox_dynamic_envelope_v1(p_parent text) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
 SELECT c.allowed->'native_dynamic_parent' FROM public.lf_operation_execution e
 JOIN public.lf_operation_contracts c ON c.operation_code=e.operation_code AND c.status='ACTIVE_ENFORCEMENT'
 WHERE e.execution_id=p_parent AND e.manifest->>'native_sandbox'='true'
 AND e.manifest->>'cost_mode'='ZERO_COST_ONLY'
 AND c.allowed->'native_dynamic_parent'=e.manifest->'native_dynamic_parent'
 AND c.allowed->'native_parent_binding'=e.manifest->'native_parent_binding'
 AND (c.allowed->'native_parent_binding'='{}'::jsonb OR
      (c.allowed#>>'{native_dynamic_parent,schema_version}'='LF_NATIVE_DYNAMIC_ENVELOPE_V2'
       AND c.allowed#>>'{native_parent_binding,child_execution_id}'=e.execution_id
       AND c.allowed#>>'{native_parent_binding,child_envelope_sha256}'=
          private.lf_canonical_sha256_v1(c.allowed->'native_dynamic_parent')))
 AND (private.lf_execution_pin_current_v1(e.execution_id,'OPERATION_REVISION')).pin_sha256=public.lf_operation_revision_sha256_v1(e.operation_code)
 AND c.allowed#>>'{native_dynamic_parent,schema_version}' IN ('LF_NATIVE_DYNAMIC_ENVELOPE_V1','LF_NATIVE_DYNAMIC_ENVELOPE_V2')
 AND c.allowed#>>'{native_dynamic_parent,effect_authority}'='false'
$fn$;

CREATE FUNCTION private.lf_native_sandbox_dynamic_proposal_for_v2(p_parent text,env jsonb,dependency_key text) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; s public.lf_operation_execution_steps%ROWTYPE;
 d private.lf_harness_dispatch_v1; p private.lf_execution_pins_v1; choice text; reason text; rev text;
BEGIN
 IF env IS NULL THEN RETURN NULL; END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_parent;
 SELECT * INTO s FROM public.lf_operation_execution_steps WHERE execution_id=p_parent AND step_id=env->>'discovery_step';
 SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_parent AND cursor_step=env->>'discovery_step' AND status='DONE';
 p:=private.lf_execution_pin_current_v1(p_parent,'ARTIFACT','native-consumed:'||d.dispatch_id);
 IF p.seq IS NULL OR p.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(p.pin_payload)
 OR p.pin_payload->>'state' IS DISTINCT FROM 'CONSUMED'
 OR p.pin_payload->>'execution_id' IS DISTINCT FROM p_parent
 OR p.pin_payload->>'step_id' IS DISTINCT FROM env->>'discovery_step'
 OR p.pin_payload->>'next_cursor' IS DISTINCT FROM env->>'resume_step'
 OR private.lf_step_is_clean_v1(e.operation_code,s.step_id,s.status) IS NOT TRUE
 OR p.pin_payload->>'native_judgment_sha256' IS DISTINCT FROM private.lf_canonical_sha256_v1(s.evidence_payload->'native_judgment')
 OR s.evidence_payload#>>'{native_judgment,verdict}' IS DISTINCT FROM 'PASS'
 THEN RETURN NULL; END IF;
 SELECT x->>'reason' INTO reason FROM jsonb_array_elements(s.evidence_payload#>'{native_judgment,findings}') x
 WHERE x->>'criterion'=env->>'criterion' AND x->>'verdict'='PASS';
 IF dependency_key IS NOT NULL AND env->'optional'='true'::jsonb
 AND reason ~ '^SKIP: [^[:space:]].*' THEN
  RETURN jsonb_build_object('disposition','SKIPPED','dependency_key',dependency_key,
    'parent_execution_id',p_parent,'discovery_sha256',p.pin_sha256,
    'discovery_step',env->>'discovery_step','resume_step',env->>'resume_step',
    'reason',reason,'effect_authority',false);
 END IF;
 choice:=substring(reason FROM '^SELECT ([a-z][a-z0-9_]{1,80}): ');
 IF choice IS NULL OR NOT coalesce((env->'choices') ? choice,false)
 OR coalesce(env#>>ARRAY['choices',choice],'') !~ '^[a-f0-9]{64}$'
 THEN RETURN NULL; END IF;
 rev:=(private.lf_execution_pin_current_v1(p_parent,'OPERATION_REVISION')).pin_sha256;
 RETURN jsonb_build_object('schema_version','LF_NATIVE_SANDBOX_PARENT_BINDING_V1','parent_execution_id',p_parent,
 'child_execution_id',p_parent||'-CHILD-'||left(CASE WHEN dependency_key IS NULL THEN p.pin_sha256 ELSE private.lf_canonical_sha256_v1(jsonb_build_array(p.pin_sha256,dependency_key)) END,16),'parent_request_sha256',e.request_sha256,
 'child_request_sha256',env#>>ARRAY['choices',choice],'head_sha',e.manifest->>'candidate_head_sha',
 'event_sha',e.manifest->>'event_sha','run_id',e.manifest->>'run_id','dynamic_choice',choice,
 'discovery_sha256',p.pin_sha256,'parent_revision_sha256',rev,'resume_step',env->>'resume_step')
 ||CASE WHEN (env->'choice_envelopes') ? choice THEN jsonb_build_object('child_envelope_sha256',env#>>ARRAY['choice_envelopes',choice]) ELSE '{}'::jsonb END
 ||CASE WHEN dependency_key IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('dependency_key',dependency_key,'discovery_step',env->>'discovery_step') END;
END $fn$;

CREATE FUNCTION private.lf_native_sandbox_dynamic_proposal_v1(p_parent text) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
 SELECT private.lf_native_sandbox_dynamic_proposal_for_v2(p_parent,env,NULL)
 FROM private.lf_native_sandbox_dynamic_envelope_v1(p_parent) env
 WHERE env->>'schema_version'='LF_NATIVE_DYNAMIC_ENVELOPE_V1'
$fn$;

CREATE FUNCTION private.lf_native_sandbox_dynamic_binding_v1(p_parent text) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE v jsonb; p private.lf_execution_pins_v1;
BEGIN
 v:=private.lf_native_sandbox_dynamic_proposal_v1(p_parent);
 p:=private.lf_execution_pin_current_v1(p_parent,'ARTIFACT','native-child-discovery');
 IF v IS NULL OR p.seq IS NULL OR p.pin_payload IS DISTINCT FROM v
 OR p.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(v) THEN RETURN NULL; END IF;
 RETURN v;
END $fn$;

-- Only the existing isolated receiver invokes this function; the exact parent
-- row lock serializes replay and refuses an active/advanced cursor.
CREATE FUNCTION private.lf_native_sandbox_bind_discovery_v1(p_parent text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; b jsonb; p private.lf_execution_pins_v1;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_parent FOR UPDATE;
 b:=private.lf_native_sandbox_dynamic_proposal_v1(p_parent);
 IF b IS NULL OR e.status IS DISTINCT FROM 'IN_PROGRESS' OR e.lease_owner IS NOT NULL
 OR private.lf_execution_cursor_v1(p_parent)->>'next_step' IS DISTINCT FROM b->>'resume_step'
 OR EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_parent AND status='CLAIMED')
 THEN RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_DYNAMIC_DISCOVERY_UNVERIFIED','effect_authority',false); END IF;
 p:=private.lf_execution_pin_current_v1(p_parent,'ARTIFACT','native-child-discovery');
 IF p.seq IS NOT NULL THEN
  IF private.lf_native_sandbox_dynamic_binding_v1(p_parent) IS DISTINCT FROM b
  THEN RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_DYNAMIC_DISCOVERY_DRIFT','effect_authority',false); END IF;
  RETURN jsonb_build_object('state','REPLAY_BOUND','binding',b,'effect_authority',false);
 END IF;
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
 VALUES(p_parent,'ARTIFACT','native-child-discovery',private.lf_canonical_sha256_v1(b),b,'E1');
 RETURN jsonb_build_object('state','BOUND','binding',b,'effect_authority',false);
END $fn$;

-- Versioned collection of discovered dependencies. A checkpoint pins criteria
-- and compatible alternatives, not execution identities. Scope stays read-only.
CREATE FUNCTION private.lf_native_sandbox_dynamic_specs_v2(p_parent text)
RETURNS TABLE(dependency_key text,spec jsonb,proposal jsonb) LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
 SELECT k.key,sp.spec,private.lf_native_sandbox_dynamic_proposal_for_v2(p_parent,sp.spec,k.key)
 FROM private.lf_native_sandbox_dynamic_envelope_v1(p_parent) env
 CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN env->>'schema_version'='LF_NATIVE_DYNAMIC_ENVELOPE_V2'
                 THEN env->'dependencies' ELSE '[]'::jsonb END) sp(spec)
 CROSS JOIN LATERAL (SELECT private.lf_canonical_sha256_v1(jsonb_build_array(sp.spec->>'discovery_step',sp.spec->>'criterion')) AS key) k
 WHERE EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 d WHERE d.execution_id=p_parent
  AND d.cursor_step=sp.spec->>'discovery_step' AND d.status='DONE')
$fn$;

CREATE FUNCTION private.lf_native_sandbox_dynamic_binding_for_v2(p_parent text,p_child text) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
 SELECT x.proposal FROM private.lf_native_sandbox_dynamic_specs_v2(p_parent) x
 JOIN private.lf_execution_pins_v1 p ON p.execution_id=p_parent AND p.pin_kind='ARTIFACT'
  AND p.pin_key='native-child-discovery:'||x.dependency_key
 WHERE x.proposal->>'child_execution_id'=p_child AND p.pin_payload=x.proposal
 AND p.pin_sha256=private.lf_canonical_sha256_v1(x.proposal)
$fn$;

CREATE FUNCTION private.lf_native_sandbox_bind_group_v2(p_parent text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; x record; p private.lf_execution_pins_v1; current_cursor text;
 result jsonb:='[]'::jsonb; existing_count int:=0; group_count int:=0;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_parent FOR UPDATE;
 current_cursor:=private.lf_execution_cursor_v1(p_parent)->>'next_step';
 IF e.status IS DISTINCT FROM 'IN_PROGRESS' OR e.lease_owner IS NOT NULL
 OR EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_parent AND status='CLAIMED')
 THEN RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_DYNAMIC_DISCOVERY_UNVERIFIED','effect_authority',false); END IF;
 -- Validate entire group before any insertion; no partial pinning on invalid input.
 FOR x IN SELECT * FROM private.lf_native_sandbox_dynamic_specs_v2(p_parent) WHERE spec->>'resume_step'=current_cursor ORDER BY dependency_key LOOP
  group_count:=group_count+1;
  IF x.proposal IS NULL THEN RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_DYNAMIC_DISCOVERY_UNVERIFIED','effect_authority',false); END IF;
  p:=private.lf_execution_pin_current_v1(p_parent,'ARTIFACT','native-child-discovery:'||x.dependency_key);
  IF p.seq IS NOT NULL THEN
   IF p.pin_payload IS DISTINCT FROM x.proposal OR p.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(x.proposal)
   THEN RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_DYNAMIC_DISCOVERY_DRIFT','effect_authority',false); END IF;
   existing_count:=existing_count+1;
  END IF;
  result:=result||jsonb_build_array(x.proposal);
 END LOOP;
 IF group_count=0 OR (existing_count<>0 AND existing_count<>group_count)
 THEN RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_DYNAMIC_DISCOVERY_UNVERIFIED','effect_authority',false); END IF;
 IF existing_count=0 THEN
  FOR x IN SELECT * FROM private.lf_native_sandbox_dynamic_specs_v2(p_parent) WHERE spec->>'resume_step'=current_cursor LOOP
   INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
    VALUES(p_parent,'ARTIFACT','native-child-discovery:'||x.dependency_key,private.lf_canonical_sha256_v1(x.proposal),x.proposal,'E1');
  END LOOP;
 END IF;
 RETURN jsonb_build_object('state',CASE WHEN existing_count=0 THEN 'BOUND' ELSE 'REPLAY_BOUND' END,
   'bindings',result,'effect_authority',false);
END $fn$;

CREATE FUNCTION private.lf_native_sandbox_parent_link_v1(p_execution_id text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; p public.lf_operation_execution%ROWTYPE;
 c public.lf_operation_execution%ROWTYPE; b jsonb; cb jsonb; pb jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 SELECT allowed->'native_parent_binding' INTO b FROM public.lf_operation_contracts
  WHERE operation_code=e.operation_code AND status='ACTIVE_ENFORCEMENT' AND allowed ? 'native_continuation_template';
 IF e.manifest ? 'native_dynamic_parent' AND coalesce(b,'{}'::jsonb)='{}'::jsonb THEN
  b:=private.lf_native_sandbox_dynamic_binding_v1(p_execution_id);
 END IF;
 IF jsonb_typeof(b) IS DISTINCT FROM 'object' OR b='{}'::jsonb
  OR b->>'schema_version' IS DISTINCT FROM 'LF_NATIVE_SANDBOX_PARENT_BINDING_V1'
  OR b->>'parent_execution_id' IS NULL OR b->>'child_execution_id' IS NULL
  OR b->>'parent_execution_id'=b->>'child_execution_id'
  OR p_execution_id NOT IN (b->>'parent_execution_id',b->>'child_execution_id') THEN RETURN NULL; END IF;
 SELECT * INTO p FROM public.lf_operation_execution WHERE execution_id=b->>'parent_execution_id';
 SELECT * INTO c FROM public.lf_operation_execution WHERE execution_id=b->>'child_execution_id';
 IF p.execution_id IS NULL OR c.execution_id IS NULL OR p.operation_code=c.operation_code
  OR c.created_by_execution_id IS DISTINCT FROM p.execution_id
  OR (CASE WHEN b ? 'dependency_key' THEN private.lf_native_sandbox_dynamic_binding_for_v2(p.execution_id,c.execution_id) WHEN b ? 'dynamic_choice' THEN private.lf_native_sandbox_dynamic_binding_v1(p.execution_id)
       ELSE p.manifest->'native_parent_binding' END) IS DISTINCT FROM b
  OR c.manifest->'native_parent_binding' IS DISTINCT FROM b
  OR (CASE WHEN c.manifest ? 'native_dynamic_parent' THEN
       private.lf_canonical_sha256_v1(c.manifest->'native_dynamic_parent') ELSE NULL END)
      IS DISTINCT FROM b->>'child_envelope_sha256'
  OR p.manifest->'direct_mandate' IS DISTINCT FROM c.manifest->'direct_mandate'
  OR p.request_sha256 IS DISTINCT FROM b->>'parent_request_sha256'
  OR c.request_sha256 IS DISTINCT FROM b->>'child_request_sha256'
  OR p.target_repo IS DISTINCT FROM c.target_repo OR p.target_code IS DISTINCT FROM b->>'head_sha'
  OR c.target_code IS DISTINCT FROM b->>'head_sha'
  OR p.manifest->>'native_sandbox' IS DISTINCT FROM 'true' OR c.manifest->>'native_sandbox' IS DISTINCT FROM 'true'
  OR p.manifest->>'cost_mode' IS DISTINCT FROM 'ZERO_COST_ONLY' OR c.manifest->>'cost_mode' IS DISTINCT FROM 'ZERO_COST_ONLY'
  OR p.manifest->>'event_sha' IS DISTINCT FROM b->>'event_sha' OR c.manifest->>'event_sha' IS DISTINCT FROM b->>'event_sha'
  OR p.manifest->>'run_id' IS DISTINCT FROM b->>'run_id' OR c.manifest->>'run_id' IS DISTINCT FROM b->>'run_id'
  OR p.manifest->>'candidate_head_sha' IS DISTINCT FROM b->>'head_sha' OR c.manifest->>'candidate_head_sha' IS DISTINCT FROM b->>'head_sha'
  OR (private.lf_execution_pin_current_v1(p.execution_id,'OPERATION_REVISION')).pin_sha256 IS DISTINCT FROM public.lf_operation_revision_sha256_v1(p.operation_code)
  OR (private.lf_execution_pin_current_v1(c.execution_id,'OPERATION_REVISION')).pin_sha256 IS DISTINCT FROM public.lf_operation_revision_sha256_v1(c.operation_code)
 THEN RETURN NULL; END IF;
 SELECT allowed->'native_parent_binding' INTO pb FROM public.lf_operation_contracts
  WHERE operation_code=p.operation_code AND status='ACTIVE_ENFORCEMENT' AND allowed ? 'native_continuation_template';
 SELECT allowed->'native_parent_binding' INTO cb FROM public.lf_operation_contracts
  WHERE operation_code=c.operation_code AND status='ACTIVE_ENFORCEMENT' AND allowed ? 'native_continuation_template';
 IF (CASE WHEN b ? 'dependency_key' THEN private.lf_native_sandbox_dynamic_binding_for_v2(p.execution_id,c.execution_id) WHEN b ? 'dynamic_choice' THEN private.lf_native_sandbox_dynamic_binding_v1(p.execution_id)
    ELSE pb END) IS DISTINCT FROM b OR cb IS DISTINCT FROM b THEN RETURN NULL; END IF;
 RETURN b;
END $fn$;

CREATE FUNCTION private.lf_native_sandbox_child_terminal_for_v2(p_parent text,p_child text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE b jsonb; c public.lf_operation_execution%ROWTYPE; cur jsonb; j jsonb;
 n int; unique_steps int; receipts jsonb; dep_row record; dep_pin private.lf_execution_pins_v1; descendants jsonb:='[]'::jsonb; nested_proof jsonb;
BEGIN
 b:=private.lf_native_sandbox_parent_link_v1(p_child);
 IF b IS NULL OR b->>'parent_execution_id' IS DISTINCT FROM p_parent THEN RETURN NULL; END IF;
 SELECT * INTO c FROM public.lf_operation_execution WHERE execution_id=b->>'child_execution_id';
 cur:=private.lf_execution_cursor_v1(c.execution_id);
 IF c.status IS DISTINCT FROM 'COMPLETED' OR c.lease_owner IS NOT NULL OR c.lease_expires_at IS NOT NULL
  OR (cur->>'required')::int<=0 OR (cur->>'pending')::int<>0
  OR EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 d WHERE d.execution_id=c.execution_id AND d.status<>'DONE')
 THEN RETURN NULL; END IF;
 SELECT to_jsonb(x) INTO j FROM public.v_lf_operation_execution_judge x WHERE execution_id=c.execution_id;
 IF j->>'judge_result' IS DISTINCT FROM 'PASS' OR (j->>'required_steps')::int IS DISTINCT FROM (cur->>'required')::int THEN RETURN NULL; END IF;
 SELECT count(*),count(distinct d.cursor_step),coalesce(jsonb_agg(p.pin_sha256 ORDER BY p.seq),'[]'::jsonb)
 INTO n,unique_steps,receipts
 FROM private.lf_execution_pins_v1 p
 JOIN private.lf_harness_dispatch_v1 d ON d.execution_id=p.execution_id AND p.pin_key='native-consumed:'||d.dispatch_id
 JOIN private.lf_execution_pins_v1 cp ON cp.execution_id=p.execution_id AND cp.pin_key='native-contract:'||d.dispatch_id
 JOIN private.lf_operation_step_attempts_v1 a ON a.execution_id=p.execution_id AND a.step_id=d.cursor_step AND a.attempt_id::text=p.pin_payload->>'attempt_id'
 WHERE p.execution_id=c.execution_id AND p.pin_kind='ARTIFACT' AND cp.pin_kind='ARTIFACT'
 AND p.pin_sha256=private.lf_canonical_sha256_v1(p.pin_payload)
 AND cp.pin_sha256=private.lf_canonical_sha256_v1(cp.pin_payload)
 AND p.pin_payload->>'contract_pin_sha256'=cp.pin_sha256
 AND p.pin_payload->>'execution_id'=c.execution_id AND p.pin_payload->>'step_id'=d.cursor_step
 AND p.pin_payload->>'dispatch_id'=d.dispatch_id::text AND p.pin_payload->>'state'='CONSUMED'
 AND p.pin_payload->>'effect_authority'='false' AND d.status='DONE' AND a.outcome='CLEAN' AND a.identity_verifiable;
 IF n IS DISTINCT FROM (cur->>'required')::int OR unique_steps<>n
  OR (SELECT count(*) FROM private.lf_harness_dispatch_v1 WHERE execution_id=c.execution_id)<>n
  OR (SELECT count(*) FROM private.lf_execution_pins_v1 WHERE execution_id=c.execution_id AND pin_key LIKE 'native-consumed:%')<>n
  OR (SELECT count(*) FROM private.lf_execution_pins_v1 WHERE execution_id=c.execution_id AND pin_key LIKE 'native-contract:%')<>n
 THEN RETURN NULL; END IF;
 IF c.manifest#>>'{native_dynamic_parent,schema_version}'='LF_NATIVE_DYNAMIC_ENVELOPE_V2' THEN
  IF private.lf_native_sandbox_dynamic_envelope_v1(c.execution_id) IS NULL THEN RETURN NULL; END IF;
  FOR dep_row IN SELECT * FROM private.lf_native_sandbox_dynamic_specs_v2(c.execution_id) ORDER BY dependency_key LOOP
   dep_pin:=private.lf_execution_pin_current_v1(c.execution_id,'ARTIFACT','native-child-discovery:'||dep_row.dependency_key);
   IF dep_row.proposal IS NULL OR dep_pin.seq IS NULL OR dep_pin.pin_payload IS DISTINCT FROM dep_row.proposal
      OR dep_pin.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(dep_row.proposal) THEN RETURN NULL; END IF;
   IF dep_row.proposal->>'disposition'='SKIPPED' THEN
    descendants:=descendants||jsonb_build_array(jsonb_build_object('disposition','SKIPPED','dependency_key',dep_row.dependency_key,'receipt_sha256',dep_pin.pin_sha256));
    CONTINUE;
   END IF;
   nested_proof:=private.lf_native_sandbox_child_terminal_for_v2(c.execution_id,dep_row.proposal->>'child_execution_id');
   dep_pin:=private.lf_execution_pin_current_v1(c.execution_id,'ARTIFACT','native-child-terminal:'||(dep_row.proposal->>'child_execution_id'));
   IF nested_proof IS NULL OR dep_pin.seq IS NULL OR dep_pin.pin_payload IS DISTINCT FROM nested_proof
      OR dep_pin.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(nested_proof) THEN RETURN NULL; END IF;
   descendants:=descendants||jsonb_build_array(jsonb_build_object('child_execution_id',nested_proof->>'child_execution_id','receipt_sha256',dep_pin.pin_sha256));
  END LOOP;
 END IF;
 RETURN jsonb_build_object('schema_version','LF_NATIVE_SANDBOX_CHILD_TERMINAL_V1','binding',b,
  'child_execution_id',c.execution_id,'child_operation_revision_sha256',(private.lf_execution_pin_current_v1(c.execution_id,'OPERATION_REVISION')).pin_sha256,
  'child_contracts_consumed',n,'child_receipt_sha256s',receipts,'effect_authority',false) || CASE WHEN c.manifest ? 'native_dynamic_parent' THEN jsonb_build_object('descendant_receipt_refs',descendants) ELSE '{}'::jsonb END;
END $fn$;

CREATE FUNCTION private.lf_native_sandbox_child_terminal_v1(p_parent text)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
 SELECT private.lf_native_sandbox_child_terminal_for_v2(p_parent,
  private.lf_native_sandbox_parent_link_v1(p_parent)->>'child_execution_id')
$fn$;

CREATE FUNCTION private.lf_native_sandbox_offer_v1(p_execution_id text) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; d private.lf_harness_dispatch_v1; v jsonb; b jsonb; declared jsonb; proof jsonb; pin private.lf_execution_pins_v1; env jsonb; dynamic_due boolean:=false; dynamic_declared jsonb; x record;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF e.manifest->>'native_sandbox' IS DISTINCT FROM 'true' OR e.manifest->>'cost_mode' IS DISTINCT FROM 'ZERO_COST_ONLY'
 THEN RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_SANDBOX_SCOPE_REQUIRED'); END IF;
 IF (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256
    IS DISTINCT FROM public.lf_operation_revision_sha256_v1(e.operation_code)
 THEN RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_OPERATION_REVISION_DRIFT','effect_authority',false); END IF;
 SELECT allowed->'native_parent_binding',allowed->'native_dynamic_parent' INTO declared,dynamic_declared FROM public.lf_operation_contracts
  WHERE operation_code=e.operation_code AND status='ACTIVE_ENFORCEMENT' AND allowed ? 'native_continuation_template';
 IF dynamic_declared IS NOT NULL OR e.manifest ? 'native_dynamic_parent' THEN
  env:=private.lf_native_sandbox_dynamic_envelope_v1(p_execution_id);
  IF env IS NULL THEN RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_DYNAMIC_ENVELOPE_INVALID','effect_authority',false); END IF;
  IF env->>'schema_version'='LF_NATIVE_DYNAMIC_ENVELOPE_V2' THEN
   FOR x IN SELECT * FROM private.lf_native_sandbox_dynamic_specs_v2(p_execution_id) LOOP
    pin:=private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT','native-child-discovery:'||x.dependency_key);
    IF x.proposal IS NULL OR pin.seq IS NULL OR pin.pin_payload IS DISTINCT FROM x.proposal
       OR pin.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(x.proposal)
    THEN RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_DYNAMIC_CHILD_REQUIRED','effect_authority',false); END IF;
    IF x.proposal->>'disposition'='SKIPPED' THEN CONTINUE; END IF;
    proof:=private.lf_native_sandbox_child_terminal_for_v2(p_execution_id,x.proposal->>'child_execution_id');
    pin:=private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT','native-child-terminal:'||(x.proposal->>'child_execution_id'));
    IF proof IS NULL OR pin.seq IS NULL OR pin.pin_payload IS DISTINCT FROM proof
      OR pin.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(proof)
    THEN RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_PARENT_CHILD_TERMINAL_REQUIRED','effect_authority',false,
      'dependency_wait',true); END IF;
   END LOOP;
  ELSE
  dynamic_due:=EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_execution_id AND cursor_step=env->>'discovery_step' AND status='DONE');
  IF dynamic_due AND private.lf_native_sandbox_dynamic_binding_v1(p_execution_id) IS NULL THEN
   RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_DYNAMIC_CHILD_REQUIRED','effect_authority',false);
  END IF;
  END IF;
 END IF;
 IF dynamic_due OR coalesce(declared,'{}'::jsonb)<>'{}'::jsonb OR coalesce(e.manifest->'native_parent_binding','{}'::jsonb)<>'{}'::jsonb THEN
  b:=private.lf_native_sandbox_parent_link_v1(p_execution_id);
  IF b IS NULL THEN RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_PARENT_BINDING_INVALID','effect_authority',false); END IF;
  IF b->>'parent_execution_id'=p_execution_id THEN
   proof:=private.lf_native_sandbox_child_terminal_v1(p_execution_id);
   pin:=private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT','native-child-terminal:'||(b->>'child_execution_id'));
   IF proof IS NULL OR pin.seq IS NULL OR pin.pin_payload IS DISTINCT FROM proof
     OR pin.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(proof)
   THEN RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_PARENT_CHILD_TERMINAL_REQUIRED','effect_authority',false); END IF;
  END IF;
 END IF;
 IF e.status='COMPLETED' THEN RETURN jsonb_build_object('state','NO_OPEN_DISPATCH','code','EXECUTION_STATUS_COMPLETED','effect_authority',false); END IF;
 IF e.status IS DISTINCT FROM 'IN_PROGRESS' THEN RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_SANDBOX_SCOPE_REQUIRED'); END IF;
 SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_execution_id AND status='QUEUED';
 IF NOT FOUND THEN RETURN jsonb_build_object('state','NO_OPEN_DISPATCH'); END IF;
 IF d.cursor_step IS DISTINCT FROM private.lf_execution_cursor_v1(p_execution_id)->>'next_step' THEN
  RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_CURSOR_MISMATCH'); END IF;
 v:=jsonb_build_object('execution_id',p_execution_id,'dispatch_id',d.dispatch_id,'cursor_step',d.cursor_step,
  'status',d.status,'lane',d.lane,'head_sha',e.manifest->>'candidate_head_sha','event_sha',e.manifest->>'event_sha',
  'run_id',e.manifest->>'run_id','operation_revision_sha256',(private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256);
 RETURN jsonb_build_object('state','OPEN','offer',v,'offer_sha256',private.lf_canonical_sha256_v1(v),'effect_authority',false);
END $fn$;


-- Consume the verified terminal child readback in the parent's existing pin
-- store; a repeated request can only read back the exact same proof.
CREATE FUNCTION public.lf_native_sandbox_bind_child_terminal_v1(p_parent text,p_child text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; proof jsonb; h text; pin private.lf_execution_pins_v1; outcome text;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_parent FOR UPDATE;
 proof:=private.lf_native_sandbox_child_terminal_for_v2(p_parent,p_child);
 IF proof IS NULL OR proof->>'child_execution_id' IS DISTINCT FROM p_child
 THEN RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_CHILD_TERMINAL_UNVERIFIED','effect_authority',false); END IF;
 h:=private.lf_canonical_sha256_v1(proof);
 pin:=private.lf_execution_pin_current_v1(p_parent,'ARTIFACT','native-child-terminal:'||p_child);
 IF pin.seq IS NOT NULL THEN
  IF pin.pin_sha256 IS DISTINCT FROM h OR pin.pin_payload IS DISTINCT FROM proof
  THEN RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_CHILD_TERMINAL_PIN_MISMATCH','effect_authority',false); END IF;
  outcome:='REPLAY_BOUND';
 ELSE
  IF e.status IS DISTINCT FROM 'IN_PROGRESS' OR e.lease_owner IS NOT NULL
   OR (CASE WHEN proof#>'{binding,dynamic_choice}' IS NOT NULL THEN
     private.lf_execution_cursor_v1(p_parent)->>'next_step' IS DISTINCT FROM proof#>>'{binding,resume_step}'
     OR EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_parent AND status='CLAIMED')
    ELSE EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_parent AND status IN ('CLAIMED','DONE')) END)
  THEN RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_PARENT_ACTIVATION_STATE_INVALID','effect_authority',false); END IF;
  INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
  VALUES(p_parent,'ARTIFACT','native-child-terminal:'||p_child,h,proof,'E1');
  PERFORM public.lf_harness_dispatch_enqueue_v1(50);
  outcome:='BOUND';
 END IF;
 RETURN jsonb_build_object('state',outcome,'proof',proof,'proof_sha256',h,
  'offer',private.lf_native_sandbox_offer_v1(p_parent),'effect_authority',false);
END $fn$;

CREATE FUNCTION public.lf_native_sandbox_claim_v1(p_execution_id text,p_dispatch_id bigint,p_offer_sha256 text,p_owner text,p_claim_ref text,p_ttl integer)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; d private.lf_harness_dispatch_v1; o jsonb;b jsonb;l jsonb;c jsonb;j jsonb;v jsonb;
 cfg jsonb; ct jsonb; claim jsonb; body jsonb; h text; chk jsonb; st text; child_proof private.lf_execution_pins_v1; dep_row record; child_proofs jsonb:='[]'::jsonb; skipped jsonb:='[]'::jsonb; refs jsonb:='[]'::jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_execution_id AND dispatch_id=p_dispatch_id FOR UPDATE;
 o:=private.lf_native_sandbox_offer_v1(p_execution_id);
 IF o->>'state' IS DISTINCT FROM 'OPEN' OR (o#>>'{offer,dispatch_id}')::bigint IS DISTINCT FROM p_dispatch_id
  OR o->>'offer_sha256' IS DISTINCT FROM p_offer_sha256 OR d.status IS DISTINCT FROM 'QUEUED'
  OR p_owner !~ '^[A-Za-z0-9:._#-]{3,160}$' OR p_claim_ref !~ '^github://[^/]+/[^/]+/issues/comments/[0-9]+$'
  OR (e.lease_expires_at>clock_timestamp()) IS TRUE
 THEN RAISE EXCEPTION 'NATIVE_EXACT_OPEN_CLAIM_REQUIRED'; END IF;
 b:=private.lf_harness_durable_recorder_binding_v1(e,d.cursor_step);
 IF b->>'ok' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'NATIVE_BINDING_REFUSED:%',b; END IF;
 l:=public.fn_lf_operation_acquire_lease_v1(p_execution_id,p_owner,p_ttl,p_execution_id);
 IF l->>'result' IS DISTINCT FROM 'LEASE_ACQUIRED' THEN RAISE EXCEPTION 'NATIVE_LEASE_REFUSED:%',l; END IF;
 UPDATE private.lf_harness_dispatch_v1 SET status='CLAIMED',claimed_by=p_owner,claimed_at=clock_timestamp()
 WHERE dispatch_id=d.dispatch_id RETURNING * INTO d;
 st:=private.lf_step_stage_v1(e.operation_code,d.cursor_step);
 chk:=public.lf_execution_transition_check_v1(p_execution_id,st,'PRODUCE',coalesce(e.manifest->'observed_facts','{}'::jsonb));
 IF chk->>'decision' NOT LIKE 'ALLOW%' OR (SELECT effect_stage FROM private.lf_lifecycle_stages_v1 WHERE stage=st) IS NOT FALSE
 THEN RAISE EXCEPTION 'NATIVE_NON_EFFECT_TRANSITION_REFUSED:%',chk; END IF;
 SELECT allowed->'native_continuation_template' INTO STRICT cfg FROM public.lf_operation_contracts
 WHERE operation_code=e.operation_code AND status='ACTIVE_ENFORCEMENT' AND allowed ? 'native_continuation_template';
 IF cfg->>'schema_version' IS DISTINCT FROM 'LF_NATIVE_EVALUATION_CONTINUATION_V1'
 OR cfg->>'effect_authority' IS DISTINCT FROM 'false' OR cfg->>'terminal_response_allowed' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'NATIVE_CONTINUATION_TEMPLATE_INVALID'; END IF;
 SELECT to_jsonb(x) INTO STRICT c FROM public.lf_operation_step_contracts x WHERE operation_code=e.operation_code AND step_id=d.cursor_step AND status='ACTIVE';
 SELECT to_jsonb(x) INTO STRICT j FROM public.lf_operation_judges x WHERE operation_code=e.operation_code AND judge_code=c->>'mini_judge_code' AND status='ACTIVE';
 claim:=jsonb_build_object('dispatch_id',d.dispatch_id,'execution_id',e.execution_id,'cursor_step',d.cursor_step,
  'status',d.status,'claimed_by',d.claimed_by,'claimed_at',d.claimed_at,'lease_fence',(l->>'lease_fence')::bigint,
  'offer_sha256',p_offer_sha256,'claim_ref',p_claim_ref,'head_sha',e.manifest->>'candidate_head_sha',
  'run_id',e.manifest->>'run_id');
 ct:=cfg||jsonb_build_object('execution_id',e.execution_id,'step_id',d.cursor_step,
  'instruction',(cfg->>'instruction')||' TAREA REGISTRADA: '||(c->>'purpose'),
  'acceptance','Resultado cognitivo vinculado a los criterios y persistido por el recorder; recibo exacto y cursor leído.',
  'task',(c->'input_required')||jsonb_build_object('evidence_refs',(c#>'{input_required,evidence_refs}')||coalesce((SELECT jsonb_agg('pg17://'||e.execution_id||'/receipt/'||p.pin_sha256 ORDER BY p.seq) FROM private.lf_execution_pins_v1 p WHERE p.execution_id=e.execution_id AND p.pin_key LIKE 'native-consumed:%'),'[]'::jsonb)||coalesce((SELECT jsonb_agg(x.value) FROM private.lf_execution_pins_v1 p CROSS JOIN LATERAL jsonb_array_elements(coalesce(p.pin_payload#>'{candidate_artifact,source_refs}','[]'::jsonb)) x WHERE p.execution_id=e.execution_id AND p.pin_key LIKE 'native-consumed:%'),'[]'::jsonb)),'criteria',j->'pass_if','step_contract_sha256',private.lf_step_contract_set_v1(e.operation_code)->>d.cursor_step);
 -- A parent evaluation must receive the bound child's exact receipts,
 -- not only a claim that a child finished.
 IF e.manifest#>>'{native_dynamic_parent,schema_version}'='LF_NATIVE_DYNAMIC_ENVELOPE_V2' THEN
  FOR dep_row IN SELECT * FROM private.lf_native_sandbox_dynamic_specs_v2(e.execution_id) ORDER BY dependency_key LOOP
   IF dep_row.proposal->>'disposition'='SKIPPED' THEN
    child_proof:=private.lf_execution_pin_current_v1(e.execution_id,'ARTIFACT','native-child-discovery:'||dep_row.dependency_key);
    IF child_proof.seq IS NULL OR child_proof.pin_payload IS DISTINCT FROM dep_row.proposal
       OR child_proof.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(dep_row.proposal)
    THEN RAISE EXCEPTION 'NATIVE_DYNAMIC_DISCOVERY_UNVERIFIED'; END IF;
    skipped:=skipped||jsonb_build_array(child_proof.pin_payload);
    refs:=refs||jsonb_build_array('pg17://'||e.execution_id||'/receipt/'||child_proof.pin_sha256);
    CONTINUE;
   END IF;
   child_proof:=private.lf_execution_pin_current_v1(e.execution_id,'ARTIFACT','native-child-terminal:'||(dep_row.proposal->>'child_execution_id'));
   IF child_proof.seq IS NULL OR child_proof.pin_payload IS DISTINCT FROM
      private.lf_native_sandbox_child_terminal_for_v2(e.execution_id,dep_row.proposal->>'child_execution_id')
      OR child_proof.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(child_proof.pin_payload)
   THEN RAISE EXCEPTION 'NATIVE_PARENT_CHILD_TERMINAL_REQUIRED'; END IF;
   child_proofs:=child_proofs||jsonb_build_array(child_proof.pin_payload);
   refs:=refs||jsonb_build_array('pg17://'||e.execution_id||'/receipt/'||child_proof.pin_sha256)
     ||(SELECT coalesce(jsonb_agg('pg17://'||(child_proof.pin_payload->>'child_execution_id')||'/receipt/'||rr.value),'[]'::jsonb)
        FROM jsonb_array_elements_text(child_proof.pin_payload->'child_receipt_sha256s') rr(value));
  END LOOP;
  IF jsonb_array_length(child_proofs)>0 OR jsonb_array_length(skipped)>0 THEN
   ct:=ct||jsonb_build_object('task',(ct->'task')||jsonb_build_object('child_terminals',child_proofs,'evidence_refs',(ct#>'{task,evidence_refs}')||refs)
    ||CASE WHEN jsonb_array_length(skipped)>0 THEN jsonb_build_object('optional_dispositions',skipped) ELSE '{}'::jsonb END);
  END IF;
 ELSIF e.manifest#>>'{native_parent_binding,parent_execution_id}'=e.execution_id
    OR (e.manifest ? 'native_dynamic_parent' AND private.lf_native_sandbox_dynamic_binding_v1(e.execution_id) IS NOT NULL) THEN
  child_proof:=private.lf_execution_pin_current_v1(e.execution_id,'ARTIFACT','native-child-terminal:'||
    (private.lf_native_sandbox_parent_link_v1(e.execution_id)->>'child_execution_id'));
  IF child_proof.seq IS NULL OR child_proof.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(child_proof.pin_payload)
  THEN RAISE EXCEPTION 'NATIVE_PARENT_CHILD_TERMINAL_REQUIRED'; END IF;
  ct:=ct||jsonb_build_object('task',(ct->'task')||jsonb_build_object('child_terminal',child_proof.pin_payload,
   'evidence_refs',(ct#>'{task,evidence_refs}')||jsonb_build_array('pg17://'||e.execution_id||'/receipt/'||child_proof.pin_sha256)
    ||(SELECT coalesce(jsonb_agg('pg17://'||(child_proof.pin_payload->>'child_execution_id')||'/receipt/'||x),'[]'::jsonb)
       FROM jsonb_array_elements_text(child_proof.pin_payload->'child_receipt_sha256s') x)));
 END IF;
 body:=jsonb_build_object('contract',ct,'dispatch_claim',claim,'dispatch_claim_sha256',private.lf_canonical_sha256_v1(claim),
  'transition_receipt',chk,'effect_authority',false);
 -- The immutable admitted operation already owns the full continuation template.
 -- Only an oversized pin uses a lossless instruction reference. The live caller
 -- still receives the complete contract and must read it back from that revision.
 IF octet_length(body::text)>24000 THEN
  body:=jsonb_set(body,'{contract}',(ct-'instruction')||jsonb_build_object(
   'instruction_ref',jsonb_build_object('schema_version','LF_NATIVE_PINNED_INSTRUCTION_REF_V1',
    'operation_revision_sha256',(private.lf_execution_pin_current_v1(e.execution_id,'OPERATION_REVISION')).pin_sha256,
    'step_contract_sha256',ct->>'step_contract_sha256',
    'instruction_sha256',private.lf_canonical_sha256_v1(ct->'instruction'))));
 END IF;
 -- Report actual database UTF-8 byte counts instead of a truncated payload.
 IF octet_length(body::text)>24000 THEN
  RAISE EXCEPTION 'NATIVE_CONTRACT_PIN_SIZE_LIMIT:%',jsonb_build_object(
   'limit_bytes',24000,'pin_bytes',octet_length(body::text),
   'full_contract_bytes',octet_length(ct::text),
   'instruction_bytes',octet_length(ct->>'instruction'),
   'task_bytes',octet_length((ct->'task')::text),
   'transition_bytes',octet_length(chk::text),'effect_authority',false);
 END IF;
 h:=private.lf_canonical_sha256_v1(body);
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
 VALUES(e.execution_id,'ARTIFACT','native-contract:'||d.dispatch_id,h,body,st);
 RETURN body||jsonb_build_object('contract',ct,'contract_pin_sha256',h,'state','CLAIMED','lease',l);
END $fn$;

-- Recover the exact full contract from the pin and its existing immutable
-- operation/step revision. No new registry, write, lease or effect authority.
CREATE FUNCTION private.lf_native_sandbox_contract_readback_v1(p_execution_id text,p_dispatch_id bigint)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; d private.lf_harness_dispatch_v1;
 p private.lf_execution_pins_v1; ct jsonb; cfg jsonb; purpose text; revision text; step_sha text; instruction_text text; expected jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_execution_id AND dispatch_id=p_dispatch_id;
 p:=private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT','native-contract:'||p_dispatch_id);
 IF e.execution_id IS NULL OR d.dispatch_id IS NULL OR p.seq IS NULL
  OR p.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(p.pin_payload)
  OR e.manifest->>'native_sandbox' IS DISTINCT FROM 'true'
  OR e.manifest->>'cost_mode' IS DISTINCT FROM 'ZERO_COST_ONLY' THEN RETURN NULL; END IF;
 ct:=p.pin_payload->'contract';
 IF NOT (ct ? 'instruction_ref') THEN RETURN ct; END IF;
 revision:=(private.lf_execution_pin_current_v1(e.execution_id,'OPERATION_REVISION')).pin_sha256;
 step_sha:=private.lf_step_contract_set_v1(e.operation_code)->>d.cursor_step;
 IF revision IS NULL OR revision IS DISTINCT FROM public.lf_operation_revision_sha256_v1(e.operation_code)
  OR step_sha IS NULL OR ct->>'step_contract_sha256' IS DISTINCT FROM step_sha
  OR ct ? 'instruction' OR ct->>'execution_id' IS DISTINCT FROM e.execution_id
  OR ct->>'step_id' IS DISTINCT FROM d.cursor_step THEN RETURN NULL; END IF;
 SELECT allowed->'native_continuation_template' INTO STRICT cfg FROM public.lf_operation_contracts
  WHERE operation_code=e.operation_code AND status='ACTIVE_ENFORCEMENT' AND allowed ? 'native_continuation_template';
 SELECT c.purpose INTO STRICT purpose FROM public.lf_operation_step_contracts c
  WHERE c.operation_code=e.operation_code AND c.step_id=d.cursor_step AND c.status='ACTIVE';
 instruction_text:=(cfg->>'instruction')||' TAREA REGISTRADA: '||purpose;
 IF instruction_text IS NULL THEN RETURN NULL; END IF;
 expected:=jsonb_build_object('schema_version','LF_NATIVE_PINNED_INSTRUCTION_REF_V1',
   'operation_revision_sha256',revision,'step_contract_sha256',step_sha,
   'instruction_sha256',private.lf_canonical_sha256_v1(to_jsonb(instruction_text)));
 IF ct->'instruction_ref' IS DISTINCT FROM expected THEN RETURN NULL; END IF;
 RETURN (ct-'instruction_ref')||jsonb_build_object('instruction',instruction_text);
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $fn$;
REVOKE ALL ON FUNCTION private.lf_native_sandbox_contract_readback_v1(text,bigint) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.lf_native_sandbox_contract_readback_v1(text,bigint) TO service_role;

-- A sandbox specialization of the existing operation-neutral recorder.
-- The trusted local receiver authenticates the issue author and exact reply
-- before invoking it. This is not a claim of independent model provenance.
CREATE FUNCTION private.lf_native_sandbox_trust_v1(p_execution_id text,p_step_id text,p_evidence_ref text,p_evidence jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; d private.lf_harness_dispatch_v1; p private.lf_execution_pins_v1;
 r jsonb; ans jsonb; expected jsonb; z jsonb; k text; good jsonb:='[]'::jsonb; bad jsonb:='[]'::jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_execution_id AND cursor_step=p_step_id AND status='CLAIMED';
 r:=p_evidence->'native_receipt'; ans:=p_evidence->'native_judgment';
 p:=private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT','native-contract:'||d.dispatch_id);
 IF e.manifest->>'native_sandbox' IS DISTINCT FROM 'true' OR e.manifest->>'cost_mode' IS DISTINCT FROM 'ZERO_COST_ONLY'
 OR e.lease_owner IS DISTINCT FROM d.claimed_by OR e.lease_expires_at IS NULL OR e.lease_expires_at<=clock_timestamp() OR d.dispatch_id IS NULL
 OR p.seq IS NULL OR p.pin_sha256 IS DISTINCT FROM r->>'contract_pin_sha256'
 OR p.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(p.pin_payload)
 OR r->>'dispatch_claim_sha256' IS DISTINCT FROM p.pin_payload->>'dispatch_claim_sha256'
 OR r->>'dispatch_id' IS DISTINCT FROM d.dispatch_id::text
 OR r->>'lease_fence' IS DISTINCT FROM e.lease_fence::text
 OR r->>'response_ref' IS DISTINCT FROM p_evidence_ref OR p_evidence_ref !~ '^github://[^/]+/[^/]+/issues/comments/[0-9]+$'
 OR r->>'judgment_sha256' IS DISTINCT FROM private.lf_canonical_sha256_v1(ans)
 OR r->>'native_owner_verified' IS DISTINCT FROM 'true'
 OR r->>'independence_attested' IS DISTINCT FROM 'false'
 THEN RETURN jsonb_build_object('valid',false,'code','NATIVE_CLAIM_OR_RECEIPT_INVALID'); END IF;
 IF p.pin_payload#>>'{contract,task,kind}'='BUILD_CANDIDATE' THEN
  IF p_evidence#>>'{candidate_artifact,verified}' IS DISTINCT FROM 'true'
  OR p_evidence#>>'{candidate_artifact,parent_sha}' IS DISTINCT FROM e.manifest->>'candidate_head_sha'
  OR p_evidence#>>'{candidate_artifact,candidate_sha}' IS DISTINCT FROM ans->>'candidate_sha'
  OR coalesce(p_evidence#>>'{candidate_artifact,candidate_sha}','') !~ '^[a-f0-9]{40}$'
  OR p_evidence#>>'{candidate_artifact,branch_updated}' IS DISTINCT FROM 'false'
  OR p_evidence#>>'{candidate_artifact,effect_authority}' IS DISTINCT FROM 'false'
  OR jsonb_typeof(p_evidence#>'{candidate_artifact,changed_paths}') IS DISTINCT FROM 'array'
  OR jsonb_array_length(p_evidence#>'{candidate_artifact,changed_paths}')=0
  OR NOT coalesce(((p.pin_payload#>'{contract,task,allowed_paths}') @> (p_evidence#>'{candidate_artifact,changed_paths}')),false)
  THEN RETURN jsonb_build_object('valid',false,'code','NATIVE_CANDIDATE_EVIDENCE_REQUIRED'); END IF;
 ELSIF p_evidence ? 'candidate_artifact' THEN
  RETURN jsonb_build_object('valid',false,'code','NATIVE_EVALUATION_CANDIDATE_FORBIDDEN');
 END IF;
 -- Reject an out-of-envelope discovery before the existing recorder can
 -- mark the step clean; the selected capability is data, not a new grant.
 IF e.manifest#>>'{native_dynamic_parent,schema_version}'='LF_NATIVE_DYNAMIC_ENVELOPE_V2'
  AND EXISTS(SELECT 1 FROM jsonb_array_elements(e.manifest#>'{native_dynamic_parent,dependencies}') spec
   WHERE spec->>'discovery_step'=p_step_id AND NOT EXISTS(SELECT 1
    FROM jsonb_array_elements(CASE WHEN jsonb_typeof(ans->'findings')='array' THEN ans->'findings' ELSE '[]'::jsonb END) f
    WHERE f->>'criterion'=spec->>'criterion' AND f->>'verdict'='PASS'
    AND ((spec->'choices') ? substring(f->>'reason' FROM '^SELECT ([a-z][a-z0-9_]{1,80}): ')
      OR (spec->'optional'='true'::jsonb AND f->>'reason' ~ '^SKIP: [^[:space:]].*'))))
 THEN RETURN jsonb_build_object('valid',false,'code','NATIVE_DYNAMIC_CHOICE_UNAUTHORIZED'); END IF;
 IF e.manifest#>>'{native_dynamic_parent,discovery_step}'=p_step_id THEN
  IF private.lf_native_sandbox_dynamic_envelope_v1(p_execution_id) IS NULL
  OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(ans->'findings')='array'
      THEN ans->'findings' ELSE '[]'::jsonb END) f
      WHERE f->>'criterion'=e.manifest#>>'{native_dynamic_parent,criterion}'
      AND f->>'verdict'='PASS'
      AND (e.manifest#>'{native_dynamic_parent,choices}') ?
        substring(f->>'reason' FROM '^SELECT ([a-z][a-z0-9_]{1,80}): '))
  THEN RETURN jsonb_build_object('valid',false,'code','NATIVE_DYNAMIC_CHOICE_UNAUTHORIZED'); END IF;
 END IF;
 expected:=p.pin_payload#>'{contract,criteria}';
 IF jsonb_typeof(ans->'findings') IS DISTINCT FROM 'array' OR coalesce(ans->>'verdict','') NOT IN ('PASS','FAIL','BLOCKED')
 OR jsonb_array_length(ans->'findings')<>jsonb_array_length(expected)
 THEN RETURN jsonb_build_object('valid',false,'code','NATIVE_JUDGMENT_FORMAT_INVALID'); END IF;
 FOR k IN SELECT jsonb_array_elements_text(expected) LOOP
  SELECT value INTO z FROM jsonb_array_elements(ans->'findings') WHERE value->>'criterion'=k;
  IF (SELECT count(*) FROM jsonb_array_elements(ans->'findings') WHERE value->>'criterion'=k)<>1
   OR coalesce(z->>'verdict','') NOT IN ('PASS','FAIL','BLOCKED') OR nullif(btrim(z->>'reason'),'') IS NULL
   OR NOT coalesce((p.pin_payload#>'{contract,task,evidence_refs}') ? (z->>'evidence_ref'),false)
  THEN RETURN jsonb_build_object('valid',false,'code','NATIVE_CRITERION_EVIDENCE_INVALID'); END IF;
  IF z->>'verdict'='PASS' THEN good:=good||to_jsonb(k); ELSE bad:=bad||to_jsonb(k); END IF;
 END LOOP;
 IF ans->>'verdict'<>'PASS' OR jsonb_array_length(bad)>0 THEN bad:='["NATIVE_VERDICT_NOT_PASS"]'::jsonb; END IF;
 RETURN jsonb_build_object('valid',true,'server_assertions',good,'server_hard_fails',bad,
 'dispatch_claim_sha256',r->>'dispatch_claim_sha256','judgment_sha256',r->>'judgment_sha256',
 'native_owner_verified',true,'independence_attested',false,'effect_authority',false);
END $fn$;

CREATE FUNCTION public.lf_record_native_sandbox_step_v1(p_execution_id text,p_step_id text,p_evidence_ref text,p_evidence_payload jsonb,p_actor_execution_id text)
RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; trust jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF e.manifest->>'native_sandbox' IS DISTINCT FROM 'true' THEN RETURN jsonb_build_object('outcome','BLOCKED','code','NATIVE_SANDBOX_SCOPE_REQUIRED'); END IF;
 trust:=private.lf_native_sandbox_trust_v1(p_execution_id,p_step_id,p_evidence_ref,p_evidence_payload);
 RETURN public.lf_record_operation_step_core_v1(p_execution_id,p_step_id,p_evidence_ref,p_evidence_payload,p_actor_execution_id,
  e.operation_code,e.target_type,'ACTIVE','ACTIVE_ENFORCEMENT','ACTIVE',trust,false,'lf_record_native_sandbox_step_v1');
END $fn$;

CREATE FUNCTION public.lf_native_sandbox_settle_v1(p_execution_id text,p_dispatch_id bigint,p_owner text,p_fence bigint,p_result jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; d private.lf_harness_dispatch_v1; p private.lf_execution_pins_v1;
 a private.lf_operation_step_attempts_v1; s public.lf_operation_execution_steps%ROWTYPE; cur jsonb; v jsonb; h text; judge jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_execution_id AND dispatch_id=p_dispatch_id FOR UPDATE;
 p:=private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT','native-contract:'||p_dispatch_id);
 IF e.manifest->>'native_sandbox' IS DISTINCT FROM 'true' OR d.status IS DISTINCT FROM 'CLAIMED'
 OR d.claimed_by IS DISTINCT FROM p_owner OR e.lease_owner IS DISTINCT FROM p_owner OR e.lease_fence IS DISTINCT FROM p_fence
 OR e.lease_expires_at IS NULL OR e.lease_expires_at<=clock_timestamp() OR p.seq IS NULL THEN RAISE EXCEPTION 'NATIVE_SETTLEMENT_CLAIM_REQUIRED'; END IF;
 SELECT * INTO s FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id AND step_id=d.cursor_step;
 SELECT * INTO a FROM private.lf_operation_step_attempts_v1 WHERE execution_id=p_execution_id AND step_id=d.cursor_step ORDER BY attempt_id DESC LIMIT 1;
 IF p_result->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' OR private.lf_step_is_clean_v1(e.operation_code,d.cursor_step,s.status) IS NOT TRUE
 OR a.attempt_id IS NULL OR a.outcome IS DISTINCT FROM 'CLEAN' OR a.identity_verifiable IS NOT TRUE
 OR s.evidence_payload#>>'{native_receipt,contract_pin_sha256}' IS DISTINCT FROM p.pin_sha256
 THEN RETURN jsonb_build_object('state','BLOCKED','code',coalesce(p_result->>'code','NATIVE_RECORDER_READBACK_REQUIRED'),'recorder',p_result,
 'dispatch_id',d.dispatch_id,'contract_pin_sha256',p.pin_sha256,'effect_authority',false); END IF;
 UPDATE private.lf_harness_dispatch_v1 SET status='DONE',closed_at=clock_timestamp() WHERE dispatch_id=d.dispatch_id;
 PERFORM public.fn_lf_operation_release_lease_v1(p_execution_id,p_owner,p_fence,p_execution_id);
 cur:=private.lf_execution_cursor_v1(p_execution_id);
 v:=jsonb_build_object('state','CONSUMED','execution_id',p_execution_id,'dispatch_id',d.dispatch_id,'step_id',d.cursor_step,
 'contract_pin_sha256',p.pin_sha256,'dispatch_claim_sha256',p.pin_payload->>'dispatch_claim_sha256',
 'lease_fence',p_fence,'evidence_ref',s.evidence_ref,'attempt_id',a.attempt_id,'artifact_sha256',a.artifact_sha256,
 'evaluation_sha256',a.evaluation_sha256,'native_judgment_sha256',s.evidence_payload#>>'{native_receipt,judgment_sha256}',
 'next_cursor',cur->>'next_step','independence_attested',false,'effect_authority',false)||CASE WHEN s.evidence_payload ? 'candidate_artifact' THEN jsonb_build_object('candidate_artifact',s.evidence_payload->'candidate_artifact') ELSE '{}'::jsonb END;
 h:=private.lf_canonical_sha256_v1(v);
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
 VALUES(p_execution_id,'ARTIFACT','native-consumed:'||d.dispatch_id,h,v,private.lf_step_stage_v1(e.operation_code,d.cursor_step));
 IF (cur->>'pending')::int=0 THEN
  SELECT to_jsonb(j) INTO judge FROM public.v_lf_operation_execution_judge j WHERE execution_id=p_execution_id;
  IF judge->>'judge_result' IS DISTINCT FROM 'PASS' OR (judge->>'required_steps')::int IS DISTINCT FROM (cur->>'required')::int
  THEN RAISE EXCEPTION 'NATIVE_CLOSE_READBACK_INVALID:%',judge; END IF;
  UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=clock_timestamp() WHERE execution_id=p_execution_id;
 ELSE
  PERFORM public.lf_harness_dispatch_enqueue_v1(50);
 END IF;
 RETURN v||jsonb_build_object('receipt_sha256',h,'execution_state',public.lf_harness_execution_state_v1(p_execution_id),
 'next_offer',private.lf_native_sandbox_offer_v1(p_execution_id));
END $fn$;

-- Isolated server role only. Never grant raw access to private pins.
GRANT USAGE ON SCHEMA public,private,extensions TO service_role;
GRANT SELECT ON public.lf_operation_registry,public.lf_operation_contracts,public.lf_operation_steps,public.lf_operation_step_contracts,
 public.lf_operation_judges,public.lf_operation_step_judge_bindings TO service_role;
GRANT SELECT,UPDATE ON public.lf_operation_execution TO service_role;
GRANT SELECT,INSERT,UPDATE ON public.lf_operation_execution_steps TO service_role;
REVOKE ALL ON private.lf_execution_pins_v1 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_native_sandbox_offer_v1(text),private.lf_native_sandbox_trust_v1(text,text,text,jsonb),
 public.lf_native_sandbox_claim_v1(text,bigint,text,text,text,integer),
 public.lf_native_sandbox_settle_v1(text,bigint,text,bigint,jsonb),
 public.lf_record_native_sandbox_step_v1(text,text,text,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.lf_native_sandbox_offer_v1(text),private.lf_native_sandbox_trust_v1(text,text,text,jsonb),
 public.lf_native_sandbox_claim_v1(text,bigint,text,text,text,integer),
 public.lf_native_sandbox_settle_v1(text,bigint,text,bigint,jsonb),
 public.lf_record_native_sandbox_step_v1(text,text,text,jsonb,text) TO service_role;

REVOKE ALL ON FUNCTION private.lf_native_sandbox_parent_link_v1(text),private.lf_native_sandbox_child_terminal_v1(text),public.lf_native_sandbox_bind_child_terminal_v1(text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.lf_native_sandbox_bind_child_terminal_v1(text,text) TO service_role;

REVOKE ALL ON FUNCTION private.lf_native_sandbox_dynamic_envelope_v1(text),private.lf_native_sandbox_dynamic_proposal_v1(text),private.lf_native_sandbox_dynamic_binding_v1(text),private.lf_native_sandbox_bind_discovery_v1(text) FROM PUBLIC,anon,authenticated,service_role;

REVOKE ALL ON FUNCTION private.lf_native_sandbox_dynamic_proposal_for_v2(text,jsonb,text),private.lf_native_sandbox_dynamic_specs_v2(text),private.lf_native_sandbox_dynamic_binding_for_v2(text,text),private.lf_native_sandbox_bind_group_v2(text),private.lf_native_sandbox_child_terminal_for_v2(text,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.lf_native_sandbox_flow_state_v1(
 p_root text,p_mandate jsonb,p_head text,p_run text,p_action text,p_binding jsonb DEFAULT '{}'::jsonb,
 p_bytes integer DEFAULT 0,p_outcome text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE root public.lf_operation_execution%ROWTYPE; e public.lf_operation_execution%ROWTYPE;
 policy jsonb; env jsonb; b jsonb; cursor_id text; depth int:=0; key text; payload jsonb;
 rec private.lf_execution_pins_v1; prev private.lf_execution_pins_v1;
 n int:=0; cog int:=0; sz bigint:=0; pending int:=0; failures int:=0;
 opened boolean:=false; last_at timestamptz; last_state jsonb; refusal text; stamp timestamptz;
 proof private.lf_execution_pins_v1; reservation private.lf_execution_pins_v1; settlement private.lf_execution_pins_v1;
 proof_sha text; pool jsonb; pool_readback jsonb; peer record; peer_state jsonb;
 pool_roots int:=0; pool_pending int:=0; pool_n int:=0; pool_cog int:=0; pool_bytes bigint:=0;
BEGIN
 -- Serialize same-run shared pool reservations before taking any root lock.
 -- This also makes concurrent peer readbacks stable, without a new table.
 PERFORM pg_advisory_xact_lock(hashtextextended('lf-native-flow:'||coalesce(p_head,'')||':'||coalesce(p_run,''),0));
 SELECT * INTO root FROM public.lf_operation_execution WHERE execution_id=p_root FOR UPDATE;
 env:=private.lf_native_sandbox_dynamic_envelope_v1(p_root);
 policy:=env->'flow_control';
 IF root.execution_id IS NULL OR root.manifest->'native_parent_binding' IS DISTINCT FROM '{}'::jsonb
 OR root.manifest->'direct_mandate' IS DISTINCT FROM p_mandate
 OR p_mandate->>'scope' IS DISTINCT FROM 'PUBLIC_SOURCE_SANDBOX_NON_EFFECT'
 OR root.manifest->>'candidate_head_sha' IS DISTINCT FROM p_head
 OR root.manifest->>'run_id' IS DISTINCT FROM p_run
 OR jsonb_typeof(policy) IS DISTINCT FROM 'object'
 OR p_action IS NULL OR p_action NOT IN ('READ','RESERVE','SETTLE','RECONCILE') THEN
  RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_FLOW_DURABLE_SCOPE_REQUIRED','effect_authority',false);
 END IF;
 -- Replay the bounded append-only journal. Invalid or missing predecessor
 -- evidence never resets counters. The root row lock serializes every writer.
 FOR rec IN SELECT * FROM private.lf_execution_pins_v1 WHERE execution_id=p_root
    AND pin_kind='ARTIFACT' AND pin_key LIKE 'native-flow:%' ORDER BY seq LOOP
  IF rec.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(rec.pin_payload)
    OR rec.pin_payload->>'prior_sha256' IS DISTINCT FROM prev.pin_sha256
    OR rec.pin_payload->'mandate' IS DISTINCT FROM p_mandate
    OR rec.pin_payload->>'root' IS DISTINCT FROM p_root THEN
   RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_FLOW_DURABLE_LEDGER_DRIFT','effect_authority',false);
  END IF;
  b:=rec.pin_payload;
  IF b->>'action'='RESERVE' THEN
   n:=n+1; cog:=cog+CASE WHEN b#>>'{binding,phase}'='EVALUATE' THEN 1 ELSE 0 END;
   sz:=sz+(b->>'bytes')::bigint; pending:=pending+1; last_at:=(b->>'at')::timestamptz;
  ELSIF b->>'action'='SETTLE' THEN
   IF b->>'outcome'='SUCCESS' THEN pending:=pending-1; END IF;
   IF b->>'outcome'='TRANSPORT_FAILURE' THEN failures:=failures+1;
   ELSIF b->>'outcome'='SUCCESS' AND NOT opened THEN failures:=0; END IF;
   IF failures >= (policy->>'circuit_failures')::int THEN opened:=true; END IF;
  ELSIF b->>'action'='RECONCILE' THEN
   pending:=pending-1;
  ELSE
   RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_FLOW_DURABLE_LEDGER_DRIFT','effect_authority',false);
  END IF;
  prev:=rec;
 END LOOP;
 IF pending<0 OR n>(policy->>'max_exchanges')::int OR cog>(policy->>'max_cognitive_requests')::int
 OR sz>(policy->>'max_request_bytes')::bigint OR pending>(policy->>'max_inflight')::int THEN
  RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_FLOW_DURABLE_LEDGER_DRIFT','effect_authority',false);
 END IF;
 IF p_action<>'READ' THEN
  IF p_binding->>'head_sha' IS DISTINCT FROM p_head OR p_binding->>'run_id' IS DISTINCT FROM p_run
   OR p_binding->>'mandate_sha256' IS DISTINCT FROM p_mandate->>'mandate_sha256'
   OR coalesce(p_binding->>'phase','') NOT IN ('CLAIM','EVALUATE')
   OR coalesce(p_binding->>'dispatch_id','') !~ '^[1-9][0-9]*$' THEN
   RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_FLOW_DURABLE_BINDING_REQUIRED','effect_authority',false);
  END IF;
  cursor_id:=p_binding->>'execution_id';
  LOOP
   SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=cursor_id;
   IF e.execution_id IS NULL OR e.manifest->'direct_mandate' IS DISTINCT FROM p_mandate
    OR e.manifest->>'candidate_head_sha' IS DISTINCT FROM p_head OR e.manifest->>'run_id' IS DISTINCT FROM p_run
    OR e.manifest->>'native_sandbox' IS DISTINCT FROM 'true' OR e.manifest->>'cost_mode' IS DISTINCT FROM 'ZERO_COST_ONLY' THEN
    RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_FLOW_DURABLE_BINDING_REQUIRED','effect_authority',false);
   END IF;
   EXIT WHEN cursor_id=p_root;
   b:=private.lf_native_sandbox_parent_link_v1(cursor_id);
   IF b IS NULL OR b->>'child_execution_id' IS DISTINCT FROM cursor_id OR depth >= (policy->>'max_depth')::int THEN
    RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_FLOW_DURABLE_BINDING_REQUIRED','effect_authority',false);
   END IF;
   cursor_id:=b->>'parent_execution_id'; depth:=depth+1;
  END LOOP;
  key:=private.lf_canonical_sha256_v1(jsonb_build_array(p_binding->>'execution_id',p_binding->>'dispatch_id',
    p_binding->>'phase',p_binding->>'contract_pin_sha256',p_binding->>'repair_refusal_id',p_binding->>'repair_pin_sha256'));
  IF p_action='RESERVE' THEN
   pool:=policy->'shared_pool';
   IF pool IS NOT NULL THEN
    -- Only roots explicitly admitted to this common policy participate.
    -- All roots in the same head/run opting in must agree; no smaller
    -- private pool is silently substituted. Completed roots still spend.
    FOR peer IN SELECT execution_id,manifest FROM public.lf_operation_execution
      WHERE manifest->>'native_sandbox'='true' AND manifest->>'cost_mode'='ZERO_COST_ONLY'
        AND manifest->>'candidate_head_sha'=p_head AND manifest->>'run_id'=p_run
        AND manifest->'native_parent_binding'='{}'::jsonb
        AND (manifest#>'{native_dynamic_parent,flow_control}') ? 'shared_pool'
      ORDER BY execution_id LOOP
     pool_roots:=pool_roots+1;
     IF pool_roots>(pool->>'max_roots')::int THEN refusal:='NATIVE_FLOW_SHARED_POOL_ROOT_LIMIT'; EXIT; END IF;
     IF peer.manifest#>'{native_dynamic_parent,flow_control,shared_pool}' IS DISTINCT FROM pool THEN
      refusal:='NATIVE_FLOW_SHARED_POOL_POLICY_MISMATCH'; EXIT;
     END IF;
     IF peer.execution_id=p_root THEN
      pool_pending:=pool_pending+pending; pool_n:=pool_n+n; pool_cog:=pool_cog+cog; pool_bytes:=pool_bytes+sz;
     ELSE
      peer_state:=private.lf_native_sandbox_flow_state_v1(peer.execution_id,peer.manifest->'direct_mandate',p_head,p_run,'READ');
      IF peer_state->>'state' IS DISTINCT FROM 'VERIFIED' OR peer_state#>'{policy,shared_pool}' IS DISTINCT FROM pool THEN
       refusal:='NATIVE_FLOW_SHARED_POOL_READBACK_REQUIRED'; EXIT;
      END IF;
      pool_pending:=pool_pending+(peer_state->>'unsettled_reservations')::int;
      pool_n:=pool_n+(peer_state->>'exchanges_reserved')::int;
      pool_cog:=pool_cog+(peer_state->>'cognitive_requests_reserved')::int;
      pool_bytes:=pool_bytes+(peer_state->>'request_bytes_reserved')::bigint;
     END IF;
    END LOOP;
    IF refusal IS NULL THEN
     IF pool_pending >= (pool->>'max_inflight')::int THEN refusal:='NATIVE_FLOW_SHARED_POOL_INFLIGHT_LIMIT';
     ELSIF pool_n >= (pool->>'max_exchanges')::int THEN refusal:='NATIVE_FLOW_SHARED_POOL_EXCHANGE_LIMIT';
     ELSIF p_binding->>'phase'='EVALUATE' AND pool_cog >= (pool->>'max_cognitive_requests')::int THEN refusal:='NATIVE_FLOW_SHARED_POOL_COGNITIVE_LIMIT';
     ELSIF pool_bytes+p_bytes>(pool->>'max_request_bytes')::bigint THEN refusal:='NATIVE_FLOW_SHARED_POOL_BYTES_LIMIT';
     END IF;
    END IF;
    pool_readback:=jsonb_build_object('scope','OPT_IN_ROOTS_SAME_SANDBOX_HEAD_RUN','policy',pool,
      'roots_observed',pool_roots,'unsettled_reservations',pool_pending,'exchanges_reserved',pool_n,
      'cognitive_requests_reserved',pool_cog,'request_bytes_reserved',pool_bytes,'verified',refusal IS NULL);
   END IF;
   -- The existing offer/claim authority remains the gate for transport;
   -- this ledger only limits work, never grants execution authority.
   IF refusal IS NOT NULL THEN NULL;
   ELSIF root.status IS DISTINCT FROM 'IN_PROGRESS' OR NOT EXISTS (
     SELECT 1 FROM private.lf_harness_dispatch_v1 d
     JOIN public.lf_operation_execution x USING(execution_id)
     WHERE d.execution_id=p_binding->>'execution_id' AND d.dispatch_id=(p_binding->>'dispatch_id')::bigint
       AND d.cursor_step=p_binding->>'cursor_step' AND x.status='IN_PROGRESS'
       AND ((p_binding->>'phase'='CLAIM' AND d.status='QUEUED'
         AND private.lf_native_sandbox_offer_v1(x.execution_id)->>'offer_sha256'=p_binding->>'offer_sha256')
       OR (p_binding->>'phase'='EVALUATE' AND d.status='CLAIMED'
         AND x.lease_fence::text=p_binding->>'lease_fence' AND x.lease_owner=d.claimed_by
         AND x.lease_expires_at>clock_timestamp() AND EXISTS (
          SELECT 1 FROM private.lf_execution_pins_v1 z WHERE z.execution_id=x.execution_id
            AND z.pin_key='native-contract:'||d.dispatch_id AND z.pin_sha256=p_binding->>'contract_pin_sha256'
            AND z.pin_sha256=private.lf_canonical_sha256_v1(z.pin_payload)
            AND z.pin_payload->>'dispatch_claim_sha256'=p_binding->>'dispatch_claim_sha256')))) THEN
    refusal:='NATIVE_FLOW_DURABLE_BINDING_REQUIRED';
   ELSIF EXISTS(SELECT 1 FROM private.lf_execution_pins_v1 WHERE execution_id=p_root AND pin_key='native-flow:reserve:'||key) THEN refusal:='NATIVE_FLOW_RESERVATION_ALREADY_EXISTS';
   ELSIF opened THEN refusal:='NATIVE_FLOW_CIRCUIT_OPEN';
   ELSIF pending >= (policy->>'max_inflight')::int THEN refusal:='NATIVE_FLOW_DURABLE_INFLIGHT_LIMIT';
   ELSIF n >= (policy->>'max_exchanges')::int THEN refusal:='NATIVE_FLOW_EXCHANGE_BUDGET_EXHAUSTED';
   ELSIF p_binding->>'phase'='EVALUATE' AND cog >= (policy->>'max_cognitive_requests')::int THEN refusal:='NATIVE_FLOW_COGNITIVE_BUDGET_EXHAUSTED';
   ELSIF p_bytes<=0 OR sz+p_bytes>(policy->>'max_request_bytes')::bigint THEN refusal:='NATIVE_FLOW_REQUEST_BYTES_EXHAUSTED';
   ELSIF last_at IS NOT NULL AND clock_timestamp()<last_at+(policy->>'min_start_interval_ms')::int*interval '1 millisecond' THEN refusal:='NATIVE_FLOW_DURABLE_RATE_WAIT';
   END IF;
   IF refusal IS NULL THEN
    stamp:=clock_timestamp(); n:=n+1; cog:=cog+CASE WHEN p_binding->>'phase'='EVALUATE' THEN 1 ELSE 0 END;
    sz:=sz+p_bytes; pending:=pending+1; last_at:=stamp;
    IF pool_readback IS NOT NULL THEN
     pool_readback:=pool_readback||jsonb_build_object('unsettled_reservations',pool_pending+1,'exchanges_reserved',pool_n+1,
       'cognitive_requests_reserved',pool_cog+CASE WHEN p_binding->>'phase'='EVALUATE' THEN 1 ELSE 0 END,
       'request_bytes_reserved',pool_bytes+p_bytes);
    END IF;
   END IF;
  ELSIF p_action='RECONCILE' THEN
   -- Release only a previously charged, unresolved exact reservation. The
   -- existing canonical claim/consumed pins prove work returned, not a
   -- timeout, guessed absence or an operator-supplied SUCCESS.
   reservation:=private.lf_execution_pin_current_v1(p_root,'ARTIFACT','native-flow:reserve:'||key);
   settlement:=private.lf_execution_pin_current_v1(p_root,'ARTIFACT','native-flow:settle:'||key);
   IF reservation.seq IS NULL OR reservation.pin_payload->'binding' IS DISTINCT FROM p_binding
      OR settlement.pin_payload->>'outcome'='SUCCESS'
      OR EXISTS(SELECT 1 FROM private.lf_execution_pins_v1 WHERE execution_id=p_root AND pin_key='native-flow:reconcile:'||key)
      OR p_binding ? 'repair_refusal_id' OR p_binding ? 'repair_pin_sha256' THEN
    refusal:='NATIVE_FLOW_RECONCILIATION_RESERVATION_REQUIRED';
   ELSE
    proof:=private.lf_execution_pin_current_v1(p_binding->>'execution_id','ARTIFACT',
      (CASE WHEN p_binding->>'phase'='CLAIM' THEN 'native-contract:' ELSE 'native-consumed:' END)||(p_binding->>'dispatch_id'));
    IF proof.seq IS NULL OR proof.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(proof.pin_payload)
      OR NOT EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 d WHERE d.execution_id=p_binding->>'execution_id'
        AND d.dispatch_id=(p_binding->>'dispatch_id')::bigint AND d.cursor_step=p_binding->>'cursor_step'
        AND ((p_binding->>'phase'='CLAIM' AND d.status IN ('CLAIMED','DONE')
         AND proof.pin_payload#>>'{dispatch_claim,execution_id}'=d.execution_id
         AND proof.pin_payload#>>'{dispatch_claim,dispatch_id}'=d.dispatch_id::text
         AND proof.pin_payload#>>'{dispatch_claim,cursor_step}'=d.cursor_step
         AND proof.pin_payload#>>'{dispatch_claim,offer_sha256}'=p_binding->>'offer_sha256'
         AND proof.pin_payload#>>'{dispatch_claim,head_sha}'=p_head
         AND proof.pin_payload#>>'{dispatch_claim,run_id}'=p_run
         AND proof.pin_payload->>'dispatch_claim_sha256'=private.lf_canonical_sha256_v1(proof.pin_payload->'dispatch_claim'))
        OR (p_binding->>'phase'='EVALUATE' AND d.status='DONE'
         AND proof.pin_payload->>'state'='CONSUMED' AND proof.pin_payload->>'execution_id'=d.execution_id
         AND proof.pin_payload->>'dispatch_id'=d.dispatch_id::text AND proof.pin_payload->>'step_id'=d.cursor_step
         AND proof.pin_payload->>'contract_pin_sha256'=p_binding->>'contract_pin_sha256'
         AND proof.pin_payload->>'dispatch_claim_sha256'=p_binding->>'dispatch_claim_sha256'
         AND proof.pin_payload->>'lease_fence'=p_binding->>'lease_fence'))) THEN
     refusal:='NATIVE_FLOW_RECONCILIATION_CANONICAL_PROOF_REQUIRED';
    ELSE
     pending:=pending-1; proof_sha:=proof.pin_sha256;
    END IF;
   END IF;
  ELSE
   IF p_outcome IS NULL OR p_outcome NOT IN ('SUCCESS','TRANSPORT_FAILURE','ISOLATED') OR NOT EXISTS(
    SELECT 1 FROM private.lf_execution_pins_v1 WHERE execution_id=p_root AND pin_key='native-flow:reserve:'||key
      AND pin_payload->'binding'=p_binding)
    OR EXISTS(SELECT 1 FROM private.lf_execution_pins_v1 WHERE execution_id=p_root AND pin_key IN ('native-flow:settle:'||key,'native-flow:reconcile:'||key))
    THEN refusal:='NATIVE_FLOW_DURABLE_SETTLEMENT_REQUIRED';
   ELSE
    -- Failure/timeout cannot prove the remote work stopped. Keep the
    -- reservation's capacity occupied until a governed reconciliation.
    IF p_outcome='SUCCESS' THEN pending:=pending-1; END IF;
    IF p_outcome='TRANSPORT_FAILURE' THEN failures:=failures+1;
    ELSIF p_outcome='SUCCESS' AND NOT opened THEN failures:=0; END IF;
    opened:=opened OR failures >= (policy->>'circuit_failures')::int;
   END IF;
  END IF;
  IF refusal IS NULL THEN
   payload:=jsonb_build_object('root',p_root,'mandate',p_mandate,'action',p_action,'binding',p_binding,
     'bytes',p_bytes,'outcome',p_outcome,'at',coalesce(stamp,clock_timestamp()),
     'prior_sha256',prev.pin_sha256,'effect_authority',false)
     ||CASE WHEN proof_sha IS NOT NULL THEN jsonb_build_object('canonical_proof_sha256',proof_sha) ELSE '{}'::jsonb END;
   INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
    VALUES(p_root,'ARTIFACT','native-flow:'||lower(p_action)||':'||key,
      private.lf_canonical_sha256_v1(payload),payload,'E1');
  END IF;
 END IF;
 RETURN jsonb_build_object('state',CASE WHEN refusal IS NULL THEN 'VERIFIED' ELSE 'BLOCKED' END,
 'code',refusal,'root',p_root,'policy',policy,'exchanges_reserved',n,'cognitive_requests_reserved',cog,
 'request_bytes_reserved',sz,'unsettled_reservations',pending,'consecutive_transport_failures',failures,
 'circuit_open',opened,'durable_gate_state_attested',true,'effect_authority',false)
 ||CASE WHEN pool_readback IS NOT NULL THEN jsonb_build_object('shared_pool_readback',pool_readback) ELSE '{}'::jsonb END
 ||CASE WHEN proof_sha IS NOT NULL THEN jsonb_build_object('canonical_proof_sha256',proof_sha) ELSE '{}'::jsonb END;
END $fn$;
REVOKE ALL ON FUNCTION private.lf_native_sandbox_flow_state_v1(text,jsonb,text,text,text,jsonb,integer,text) FROM PUBLIC,anon,authenticated,service_role;
