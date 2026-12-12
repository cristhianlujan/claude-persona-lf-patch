-- SANDBOX CANDIDATE. Explicit operation contract opt-in; no production effects or registry activation.
-- Candidate contract metadata, no activation or new registry.
-- Caller cannot choose a recorder; the existing exact operation revision binds it.
CREATE FUNCTION private.lf_harness_durable_recorder_binding_v1(e public.lf_operation_execution,p_step_id text)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $fn$
DECLARE n integer; b jsonb; f record; r private.lf_execution_pins_v1; s private.lf_execution_pins_v1; scope private.lf_execution_pins_v1;
BEGIN
 SELECT count(*) INTO n FROM public.lf_operation_contracts c WHERE c.operation_code=e.operation_code
  AND c.status='ACTIVE_ENFORCEMENT' AND c.allowed ? 'harness_durable_recorder';
 IF n<>1 THEN RETURN jsonb_build_object('ok',false,'code',CASE WHEN n=0 THEN 'HARNESS_DURABLE_BINDING_MISSING' ELSE 'HARNESS_DURABLE_BINDING_AMBIGUOUS' END); END IF;
 SELECT allowed->'harness_durable_recorder' INTO b FROM public.lf_operation_contracts c WHERE c.operation_code=e.operation_code
  AND c.status='ACTIVE_ENFORCEMENT' AND c.allowed ? 'harness_durable_recorder' AND c.contract_sha ~ '^[0-9a-f]{64}$';
 IF jsonb_typeof(b) IS DISTINCT FROM 'object' OR b->>'schema_version' IS DISTINCT FROM 'LF_HARNESS_DURABLE_RECORDER_BINDING_V1'
  OR coalesce(b->>'recorder','') !~ '^lf_record_[a-z0-9_]+_step_v[0-9]+$'
  OR coalesce(b->>'definition_sha256','') !~ '^[0-9a-f]{64}$'
  OR (b-ARRAY['schema_version','recorder','definition_sha256'])<>'{}'::jsonb THEN
  RETURN jsonb_build_object('ok',false,'code','HARNESS_DURABLE_BINDING_INVALID'); END IF;
 IF e.status IS DISTINCT FROM 'IN_PROGRESS' THEN RETURN jsonb_build_object('ok',false,'code','HARNESS_DURABLE_EXECUTION_NOT_ACTIVE'); END IF;
 r:=private.lf_execution_pin_current_v1(e.execution_id,'OPERATION_REVISION');
 s:=private.lf_execution_pin_current_v1(e.execution_id,'STEP_CONTRACT_SET');
 scope:=private.lf_execution_pin_current_v1(e.execution_id,'EFFECT_SCOPE');
 IF r.seq IS NULL OR s.seq IS NULL OR scope.seq IS NULL
  OR r.pin_sha256 IS DISTINCT FROM public.lf_operation_revision_sha256_v1(e.operation_code)
  OR scope.pin_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(private.lf_effect_scope_v1(e))
  OR coalesce(s.pin_payload->'steps'->>p_step_id,'') !~ '^[0-9a-f]{64}$'
  OR s.pin_payload->'steps'->>p_step_id IS DISTINCT FROM private.lf_step_contract_set_v1(e.operation_code)->>p_step_id THEN
  RETURN jsonb_build_object('ok',false,'code','HARNESS_DURABLE_PINS_UNVERIFIED'); END IF;
 -- Only mandatory current cursor in this bounded adapter; optional dispatch
 -- remains with the existing lifecycle authority, not inferred here.
 IF private.lf_execution_cursor_v1(e.execution_id)->>'next_step' IS DISTINCT FROM p_step_id THEN
  RETURN jsonb_build_object('ok',false,'code','HARNESS_DURABLE_CURSOR_MISMATCH'); END IF;
 SELECT p.oid,p.proname,p.prosecdef,p.prorettype INTO f FROM pg_proc p JOIN pg_namespace ns ON ns.oid=p.pronamespace
  WHERE ns.nspname='public' AND p.oid=to_regprocedure(format('public.%I(text,text,text,jsonb,text)',b->>'recorder'));
 IF NOT FOUND OR f.prosecdef OR f.prorettype<>'jsonb'::regtype
  OR encode(sha256(convert_to(pg_get_functiondef(f.oid),'UTF8')),'hex') IS DISTINCT FROM b->>'definition_sha256' THEN
  RETURN jsonb_build_object('ok',false,'code','HARNESS_DURABLE_RECORDER_UNVERIFIED'); END IF;
 RETURN jsonb_build_object('ok',true,'recorder',f.proname,'definition_sha256',b->>'definition_sha256','effect_authority',false);
END $fn$;

CREATE OR REPLACE FUNCTION private.lf_harness_effective_step_contract_v1(p_exec public.lf_operation_execution, p_step_id text) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, public, private AS $fn$
DECLARE v_ctx jsonb; v_contract jsonb; v_judge jsonb; v_binding jsonb; v_source text := 'LIVE_CONTRACT';
BEGIN
 -- Preserve the historical Creator resolver; canonical bound operations
 -- select only the exact operation's current contract (pin verified at admit).
 IF EXISTS(SELECT 1 FROM public.lf_operation_contracts c WHERE c.operation_code=p_exec.operation_code
   AND c.status='ACTIVE_ENFORCEMENT' AND c.allowed ? 'harness_durable_recorder') THEN
  SELECT to_jsonb(c) INTO STRICT v_contract FROM public.lf_operation_step_contracts c
    WHERE c.operation_code=p_exec.operation_code AND c.step_id=p_step_id AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT');
  SELECT to_jsonb(j) INTO STRICT v_judge FROM public.lf_operation_judges j
    WHERE j.operation_code=p_exec.operation_code AND j.judge_code=v_contract->>'mini_judge_code' AND j.status IN ('ACTIVE','ACTIVE_ENFORCEMENT');
  v_source:='CANONICAL_BOUND_CONTRACT';
 ELSE
 BEGIN v_ctx := public.lf_creator_pinned_context_v1(p_exec.execution_id); EXCEPTION WHEN OTHERS THEN v_ctx := NULL; END;
 IF v_ctx IS NOT NULL THEN
  SELECT st INTO v_contract FROM jsonb_array_elements(v_ctx #> '{revision_payload,steps}') st WHERE st->>'step_id' = p_step_id LIMIT 1;
  IF v_contract IS NOT NULL THEN
   SELECT jd INTO v_judge FROM jsonb_array_elements(coalesce(v_ctx->'effective_judges', v_ctx #> '{revision_payload,judges}')) jd
    WHERE jd->>'judge_code' = v_contract->>'mini_judge_code' LIMIT 1;
   v_source := 'PINNED_REVISION';
  END IF;
 END IF;
 END IF;
 IF v_contract IS NULL THEN
  SELECT to_jsonb(c) INTO v_contract FROM public.lf_operation_step_contracts c
   WHERE c.operation_code = p_exec.operation_code AND c.step_id = p_step_id AND c.status = 'ACTIVE';
  SELECT to_jsonb(j) INTO v_judge FROM public.lf_operation_judges j
   WHERE j.operation_code = p_exec.operation_code AND j.judge_code = v_contract->>'mini_judge_code';
 END IF;
 SELECT to_jsonb(b) - 'created_at' - 'updated_at' INTO v_binding FROM public.lf_operation_step_judge_bindings b
  WHERE b.operation_code = p_exec.operation_code AND b.step_id = p_step_id AND b.status = 'ACTIVE_ENFORCEMENT';
 RETURN jsonb_build_object('source', v_source,
  'contract', v_contract - 'created_at' - 'updated_at' - 'created_by_execution_id' - 'updated_by_execution_id',
  'judge', jsonb_build_object('judge_code', v_judge->'judge_code', 'pass_if', v_judge->'pass_if', 'fail_if', v_judge->'fail_if'),
  'binding', v_binding);
END $fn$;
CREATE OR REPLACE FUNCTION private.lf_harness_durable_admit_v1(p_execution_id text, p_step_id text, p_evidence jsonb, p_lease_owner text, p_lease_fence bigint)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, private AS $fn$
DECLARE ex public.lf_operation_execution%ROWTYPE; v_norm integer; v_art text; v_eval text; v_out text; v_eff jsonb; v_contract text;
 v_rep private.lf_harness_step_refusals_v1%ROWTYPE; v_typed jsonb; v_judge_keys text[]; v_binding jsonb;
BEGIN
 SELECT * INTO ex FROM public.lf_operation_execution WHERE execution_id = p_execution_id FOR UPDATE;
 IF ex.execution_id IS NULL THEN RETURN jsonb_build_object('admitted',false,'code','LF_HARNESS_EXECUTION_NOT_FOUND'); END IF;
 IF ex.operation_code <> 'CREACION_PERFIL_LF' THEN
  v_binding:=private.lf_harness_durable_recorder_binding_v1(ex,p_step_id);
  IF v_binding->>'ok' IS DISTINCT FROM 'true' THEN
   RETURN jsonb_build_object('admitted',false,'code',v_binding->>'code'); END IF;
 END IF;
 IF ex.lease_owner IS DISTINCT FROM p_lease_owner OR ex.lease_fence IS DISTINCT FROM p_lease_fence
  OR ex.lease_expires_at IS NULL OR ex.lease_expires_at <= clock_timestamp() THEN
  RETURN jsonb_build_object('admitted',false,'code','LF_HARNESS_STALE_OR_MISSING_LEASE','lease_owner',ex.lease_owner,'lease_fence',ex.lease_fence); END IF;
 SELECT normalization_version INTO v_norm FROM private.lf_harness_shadow_scope_v1 WHERE operation_code = ex.operation_code;
 v_norm := coalesce(v_norm, 3);
 SELECT array_agg(k.key_name) INTO v_judge_keys FROM private.lf_harness_normalization_keys_v1 k WHERE k.normalization_version = v_norm AND k.reason = 'JUDGE_ENVELOPE';
 v_art := private.lf_canonical_sha256_v1(private.lf_harness_artifact_v1(coalesce(p_evidence,'{}'::jsonb), p_execution_id, v_norm));
 v_eval := private.lf_canonical_sha256_v1(coalesce((SELECT jsonb_object_agg(e.key, e.value) FROM jsonb_each(coalesce(p_evidence,'{}'::jsonb)) e
   WHERE e.key = ANY (coalesce(v_judge_keys, ARRAY[]::text[]))), '{}'::jsonb));
 v_out := private.lf_canonical_sha256_v1(jsonb_build_object('artifact', v_art, 'evaluation', v_eval));
 v_eff := private.lf_harness_effective_step_contract_v1(ex, p_step_id);
 v_contract := private.lf_canonical_sha256_v1(v_eff - 'source');
 v_typed := private.lf_harness_typed_check_v1(v_eff->'contract', p_evidence);
 IF jsonb_array_length(v_typed) > 0 THEN
  INSERT INTO private.lf_harness_step_refusals_v1 (execution_id, step_id, lease_owner, lease_fence, refused_by, code, output_sha256, block_sha256, step_contract_sha256, result)
  VALUES (p_execution_id, p_step_id, p_lease_owner, p_lease_fence, 'HARNESS_TYPED', 'HARNESS_TYPED_EVIDENCE_INVALID', v_out, NULL, v_contract,
   jsonb_build_object('errors', v_typed, 'contract_source', v_eff->'source'));
  RETURN jsonb_build_object('admitted',false,'code','HARNESS_TYPED_EVIDENCE_INVALID','step_id',p_step_id,'contract_source',v_eff->'source',
   'typed_check', jsonb_build_object('schema_version','LF_HARNESS_TYPED_EVIDENCE_CHECK_V1','valid',false,'errors',v_typed));
 END IF;
 SELECT r.* INTO v_rep FROM private.lf_harness_step_refusals_v1 r
  WHERE r.execution_id = p_execution_id AND r.step_id = p_step_id AND r.refused_by = 'RECORDER'
    AND r.output_sha256 = v_out AND r.step_contract_sha256 = v_contract
    AND NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps s WHERE s.execution_id = p_execution_id AND s.step_id = p_step_id
                    AND s.status = 'STEP_CLEAN_PASS' AND s.observed_at > r.refused_at)
  ORDER BY r.refusal_id DESC LIMIT 1;
 IF v_rep.refusal_id IS NOT NULL THEN
  INSERT INTO private.lf_harness_step_refusals_v1 (execution_id, step_id, lease_owner, lease_fence, refused_by, code, output_sha256, block_sha256, step_contract_sha256, result)
  VALUES (p_execution_id, p_step_id, p_lease_owner, p_lease_fence, 'HARNESS_NO_PROGRESS', 'LF_HARNESS_NO_PROGRESS_REPEATED_SUBMISSION', v_out, v_rep.block_sha256, v_contract,
   jsonb_build_object('previous_refusal_id', v_rep.refusal_id, 'previous_code', v_rep.code, 'artifact_sha256', v_art, 'evaluation_sha256', v_eval));
  RETURN jsonb_build_object('admitted',false,'code','LF_HARNESS_NO_PROGRESS_REPEATED_SUBMISSION','step_id',p_step_id,'output_sha256',v_out,
   'artifact_sha256',v_art,'evaluation_sha256',v_eval,'step_contract_sha256',v_contract,'contract_source',v_eff->'source',
   'previous_refusal', jsonb_build_object('refusal_id',v_rep.refusal_id,'code',v_rep.code,'result',v_rep.result),
   'resolution','A materially different output, a corrected judge evaluation, or a change in the step contract or judge.');
 END IF;
 RETURN jsonb_build_object('admitted',true,'output_sha256',v_out,'artifact_sha256',v_art,'evaluation_sha256',v_eval,
  'step_contract_sha256',v_contract,'contract_source',v_eff->'source');
END $fn$;
CREATE OR REPLACE FUNCTION private.fn_lf_harness_lease_guard_v1() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, private AS $fn$
DECLARE ex public.lf_operation_execution%ROWTYPE; v_scoped boolean;
BEGIN
 SELECT * INTO ex FROM public.lf_operation_execution WHERE execution_id = NEW.execution_id;
 SELECT EXISTS(SELECT 1 FROM public.lf_operation_contracts c WHERE c.operation_code=ex.operation_code
  AND c.status='ACTIVE_ENFORCEMENT' AND c.allowed ? 'harness_durable_recorder') INTO v_scoped;
 -- Only explicitly configured, already admitted operations enter the new
 -- fence boundary. Initial birth stays with the existing authority.
 IF v_scoped AND (private.lf_execution_pin_current_v1(ex.execution_id,'OPERATION_REVISION')).seq IS NOT NULL THEN
  IF ex.lease_owner IS NULL OR ex.lease_expires_at IS NULL OR ex.lease_expires_at<=clock_timestamp()
    OR coalesce(current_setting('lf.harness_bound_lease',true),'') IS DISTINCT FROM
       jsonb_build_array(ex.execution_id,ex.lease_owner,ex.lease_fence)::text THEN
   RAISE EXCEPTION 'LF_HARNESS_BOUND_LEASE_REQUIRED:%:%',NEW.execution_id,NEW.step_id USING ERRCODE='55P03'; END IF;
  RETURN NEW;
 END IF;
 IF ex.operation_code = 'CREACION_PERFIL_LF' AND ex.lease_owner IS NOT NULL AND ex.lease_expires_at > clock_timestamp()
  AND coalesce(current_setting('lf.harness_lease', true), '') IS DISTINCT FROM ex.lease_owner || '#' || ex.lease_fence THEN
  RAISE EXCEPTION 'LF_HARNESS_LEASE_HELD:%:%', NEW.execution_id, NEW.step_id USING ERRCODE = '55P03';
 END IF;
 RETURN NEW;
END $fn$;

-- Invoker adapter, not a new recorder. Only a configured, verified existing
-- recorder may be called, and it retains all its own semantic/authority checks.
CREATE FUNCTION public.lf_harness_record_step_leased_v1(p_execution_id text,p_step_id text,p_evidence_ref text,p_evidence_payload jsonb,
 p_actor_execution_id text,p_lease_owner text,p_lease_fence bigint)
RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; b jsonb; a jsonb; r jsonb; prev text;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('outcome','BLOCKED','code','LF_HARNESS_EXECUTION_NOT_FOUND','write_executed',false); END IF;
 b:=private.lf_harness_durable_recorder_binding_v1(e,p_step_id);
 IF b->>'ok' IS DISTINCT FROM 'true' THEN RETURN jsonb_build_object('outcome','BLOCKED','code',b->>'code','write_executed',false); END IF;
 a:=private.lf_harness_durable_admit_v1(p_execution_id,p_step_id,p_evidence_payload,p_lease_owner,p_lease_fence);
 IF a->>'admitted' IS DISTINCT FROM 'true' THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code',a->>'code','write_executed',false,'harness_durable',a); END IF;
 prev:=coalesce(current_setting('lf.harness_bound_lease',true),'');
 PERFORM set_config('lf.harness_bound_lease',jsonb_build_array(p_execution_id,p_lease_owner,p_lease_fence)::text,true);
 BEGIN
  EXECUTE format('SELECT public.%I($1,$2,$3,$4,$5)',b->>'recorder') INTO r
    USING p_execution_id,p_step_id,p_evidence_ref,p_evidence_payload,p_actor_execution_id;
 EXCEPTION WHEN OTHERS THEN
  PERFORM set_config('lf.harness_bound_lease',prev,true);
  RAISE;
 END;
 PERFORM set_config('lf.harness_bound_lease',prev,true);
 IF r->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' OR private.lf_step_is_clean_v1(e.operation_code,p_step_id,r->>'status') IS NOT TRUE THEN
  PERFORM private.lf_harness_durable_refusal_v1(p_execution_id,p_step_id,p_lease_owner,p_lease_fence,a,r);
 END IF;
 RETURN r||jsonb_build_object('execution_state',public.lf_harness_execution_state_v1(p_execution_id),
  'harness_durable',jsonb_build_object('recorder',b->>'recorder','definition_sha256',b->>'definition_sha256','lease_fence',p_lease_fence,'effect_authority',false));
END $fn$;
REVOKE ALL ON FUNCTION private.lf_harness_durable_recorder_binding_v1(public.lf_operation_execution,text),
 public.lf_harness_record_step_leased_v1(text,text,text,jsonb,text,text,bigint) FROM PUBLIC,anon,authenticated,service_role;
-- Candidate fixture permissions mirror existing service-only recorder boundary.
GRANT EXECUTE ON FUNCTION private.lf_harness_durable_recorder_binding_v1(public.lf_operation_execution,text),
 public.lf_harness_record_step_leased_v1(text,text,text,jsonb,text,text,bigint) TO service_role;
