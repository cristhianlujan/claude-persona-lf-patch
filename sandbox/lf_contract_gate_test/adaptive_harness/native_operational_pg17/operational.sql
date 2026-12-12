-- Real local PG17 operation. Same existing pins, dispatch queue, lease/fence,
-- common recorder and attempt ledger. No new registry or production write path.
CREATE FUNCTION private.lf_native_sandbox_offer_v1(p_execution_id text) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; d private.lf_harness_dispatch_v1; v jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF e.manifest->>'native_sandbox' IS DISTINCT FROM 'true' OR e.manifest->>'cost_mode' IS DISTINCT FROM 'ZERO_COST_ONLY'
 OR e.status IS DISTINCT FROM 'IN_PROGRESS' THEN RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_SANDBOX_SCOPE_REQUIRED'); END IF;
 SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_execution_id AND status='QUEUED';
 IF NOT FOUND THEN RETURN jsonb_build_object('state','NO_OPEN_DISPATCH'); END IF;
 IF d.cursor_step IS DISTINCT FROM private.lf_execution_cursor_v1(p_execution_id)->>'next_step' THEN
  RETURN jsonb_build_object('state','BLOCKED','code','NATIVE_CURSOR_MISMATCH'); END IF;
 v:=jsonb_build_object('execution_id',p_execution_id,'dispatch_id',d.dispatch_id,'cursor_step',d.cursor_step,
  'status',d.status,'lane',d.lane,'head_sha',e.manifest->>'candidate_head_sha','event_sha',e.manifest->>'event_sha',
  'run_id',e.manifest->>'run_id','operation_revision_sha256',(private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256);
 RETURN jsonb_build_object('state','OPEN','offer',v,'offer_sha256',private.lf_canonical_sha256_v1(v),'effect_authority',false);
END $fn$;

CREATE FUNCTION public.lf_native_sandbox_claim_v1(p_execution_id text,p_dispatch_id bigint,p_offer_sha256 text,p_owner text,p_claim_ref text,p_ttl integer)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; d private.lf_harness_dispatch_v1; o jsonb;b jsonb;l jsonb;c jsonb;j jsonb;v jsonb;
 cfg jsonb; ct jsonb; claim jsonb; body jsonb; h text; chk jsonb; st text;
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
 body:=jsonb_build_object('contract',ct,'dispatch_claim',claim,'dispatch_claim_sha256',private.lf_canonical_sha256_v1(claim),
  'transition_receipt',chk,'effect_authority',false);
 h:=private.lf_canonical_sha256_v1(body);
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
 VALUES(e.execution_id,'ARTIFACT','native-contract:'||d.dispatch_id,h,body,st);
 RETURN body||jsonb_build_object('contract_pin_sha256',h,'state','CLAIMED','lease',l);
END $fn$;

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
  OR coalesce(p_evidence#>>'{candidate_artifact,candidate_sha}','') !~ '^[a-f0-9]{40}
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

  OR p_evidence#>>'{candidate_artifact,branch_updated}' IS DISTINCT FROM 'false'
  OR p_evidence#>>'{candidate_artifact,effect_authority}' IS DISTINCT FROM 'false'
  OR jsonb_typeof(p_evidence#>'{candidate_artifact,changed_paths}') IS DISTINCT FROM 'array'
  OR jsonb_array_length(p_evidence#>'{candidate_artifact,changed_paths}')=0
  OR NOT (p.pin_payload#>'{contract,task,allowed_paths}' @> p_evidence#>'{candidate_artifact,changed_paths}')
  THEN RETURN jsonb_build_object('valid',false,'code','NATIVE_CANDIDATE_EVIDENCE_REQUIRED'); END IF;
 ELSIF p_evidence ? 'candidate_artifact' THEN
  RETURN jsonb_build_object('valid',false,'code','NATIVE_EVALUATION_CANDIDATE_FORBIDDEN');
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
 'next_cursor',cur->>'next_step','independence_attested',false,'effect_authority',false);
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
