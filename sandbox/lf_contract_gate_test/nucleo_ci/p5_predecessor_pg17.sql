-- R2: PostgreSQL production readback (2026-12-21 UTC), pg_get_functiondef.
-- Fill missing primitives and reconcile the known candidate-only lease guard
-- in the disposable PG17 clone to the exact published 20261209170454 source.
-- Never replace an unknown hash. The migration guard checks all 5 exact
-- production prosrc values. Claim and lane already come from published replay.
DO $fixture$
DECLARE lease_hash text;
BEGIN
 -- Native catalog includes harness_durable_recorder_candidate.sql; its
 -- candidate-only lease guard is not the published durable_execution_v1.
 SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') INTO lease_hash FROM pg_proc
 WHERE oid=to_regprocedure('private.fn_lf_harness_lease_guard_v1()');
 IF lease_hash IS NULL OR lease_hash='1059ffb4587dd13954df76e4cd181d7f1386c361dc0746891451dc5fe6780fd0' THEN
  RAISE NOTICE 'P5B_R2_FIXTURE_LEASE_RECONCILED: % -> published af28f192 (20261209170454)',lease_hash;
  EXECUTE $snapshot$CREATE OR REPLACE FUNCTION private.fn_lf_harness_lease_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE ex record;
BEGIN
 SELECT operation_code, lease_owner, lease_fence, lease_expires_at INTO ex FROM public.lf_operation_execution WHERE execution_id = NEW.execution_id;
 IF ex.operation_code = 'CREACION_PERFIL_LF' AND ex.lease_owner IS NOT NULL AND ex.lease_expires_at > clock_timestamp()
  AND coalesce(current_setting('lf.harness_lease', true), '') IS DISTINCT FROM ex.lease_owner || '#' || ex.lease_fence THEN
  RAISE EXCEPTION 'LF_HARNESS_LEASE_HELD:%:%', NEW.execution_id, NEW.step_id USING ERRCODE = '55P03';
 END IF;
 RETURN NEW;
END $function$
$snapshot$;
 END IF;
 IF to_regprocedure('public.lf_execution_owner_declare_v1(text,text,text)') IS NULL THEN
  EXECUTE $snapshot$CREATE OR REPLACE FUNCTION public.lf_execution_owner_declare_v1(p_execution_id text, p_lane text, p_owner text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; cur text;
BEGIN
 IF p_lane IS NULL OR p_lane NOT IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN RETURN jsonb_build_object('outcome','BLOCKED','code','OWNER_LANE_INVALID'); END IF;
 IF p_owner IS NULL OR p_owner !~ '^[A-Za-z0-9:._#-]{3,160}$' THEN RETURN jsonb_build_object('outcome','BLOCKED','code','OWNER_INVALID'); END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_FOUND'); END IF;
 IF e.status<>'IN_PROGRESS' THEN RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS'); END IF;
 IF (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NULL THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_ADMITTED'); END IF;
 cur := private.lf_execution_lane_v1(p_execution_id);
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

 IF cur=p_lane THEN RETURN jsonb_build_object('outcome','DECLARED','lane',cur,'idempotent',true); END IF;
 IF cur IN ('GPT_NATIVE','CLAUDE_NATIVE','TRAIN') THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','OWNER_ALREADY_DECLARED','lane',cur); END IF;
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
 VALUES (p_execution_id,'OWNER_LANE',p_lane,private.lf_sha256_jsonb_v1(jsonb_build_object('lane',p_lane,'owner',p_owner)),
  jsonb_build_object('owner',p_owner),'E1');
 UPDATE private.lf_harness_dispatch_v1 SET lane=p_lane WHERE execution_id=p_execution_id AND status='QUEUED';
 RETURN jsonb_build_object('outcome','DECLARED','lane',p_lane,'idempotent',false);
END $function$
$snapshot$;
 END IF;
 IF to_regprocedure('public.lf_execution_pin_produce_v1(text,text,text,text,text,jsonb)') IS NULL THEN
  EXECUTE $snapshot$CREATE OR REPLACE FUNCTION public.lf_execution_pin_produce_v1(p_execution_id text, p_kind text, p_key text, p_sha256 text, p_stage text, p_payload jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; cur private.lf_execution_pins_v1; pkg jsonb; chk jsonb; m jsonb; binding_count bigint; rev text; step_hash text; raw text;
BEGIN
 IF p_kind NOT IN ('CANDIDATE','ARTIFACT','VALIDATION_RECEIPT','EVALUATION_RECEIPT','PUBLICATION','ACTIVATION','RETIREMENT','RULE_PACKAGE')
 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','PIN_KIND_NOT_PRODUCIBLE'); END IF;
 IF p_sha256 IS NULL OR p_sha256 !~ '^[0-9a-f]{64}$' OR p_key IS NULL OR length(p_key)>200 THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','PIN_INPUT_INVALID'); END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_FOUND'); END IF;
 IF (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NULL THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_ADMITTED'); END IF;
 IF NOT EXISTS (SELECT 1 FROM private.lf_lifecycle_stages_v1 s WHERE s.stage=p_stage AND e.status=ANY(s.allowed_status)) THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','PIN_STAGE_NOT_ALLOWED'); END IF;
 -- Typed artifacts use the existing immutable ledger; the operation contract
 -- declares acceptable types and schema identities, not consumer-specific code.
 IF p_kind='ARTIFACT' AND (p_key LIKE 'typed:%' OR p_payload->>'schema_version'='LF_HARNESS_TYPED_ARTIFACT_V1') THEN
  m:=p_payload->'material';
  IF p_key !~ '^typed:[A-Za-z0-9_.:-]{1,194}$'
   OR p_payload->>'schema_version' IS DISTINCT FROM 'LF_HARNESS_TYPED_ARTIFACT_V1'
   OR jsonb_typeof(m) IS DISTINCT FROM 'object'
   OR (p_payload-ARRAY['schema_version','material','lease_owner','lease_fence']) <> '{}'::jsonb
   OR (m-ARRAY['execution_id','operation_revision_sha256','step_id','step_contract_sha256','contract_code','contract_sha256','artifact_type','schema_ref','schema_sha256','content_utf8','content_sha256']) <> '{}'::jsonb
   OR NOT (m ?& ARRAY['execution_id','operation_revision_sha256','step_id','step_contract_sha256','contract_code','contract_sha256','artifact_type','schema_ref','schema_sha256','content_utf8','content_sha256'])
   OR m->>'execution_id' IS DISTINCT FROM p_execution_id
   OR coalesce(m->>'schema_sha256','') !~ '^[0-9a-f]{64}$'
   OR coalesce(m->>'contract_sha256','') !~ '^[0-9a-f]{64}$'
   OR nullif(btrim(m->>'artifact_type'),'') IS NULL OR nullif(btrim(m->>'schema_ref'),'') IS NULL
   OR jsonb_typeof(m->'content_utf8') IS DISTINCT FROM 'string'
   OR p_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(m)
   THEN RETURN jsonb_build_object('outcome','BLOCKED','code','TYPED_ARTIFACT_ENVELOPE_INVALID'); END IF;
  raw:=m->>'content_utf8';
  IF m->>'content_sha256' IS DISTINCT FROM encode(sha256(convert_to(raw,'UTF8')),'hex')
   OR octet_length(raw)>16000 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','TYPED_ARTIFACT_CONTENT_INVALID'); END IF;
  IF e.status<>'IN_PROGRESS' OR e.lease_owner IS NULL OR e.lease_expires_at IS NULL OR e.lease_expires_at<=clock_timestamp()
   OR p_payload->>'lease_owner' IS DISTINCT FROM e.lease_owner OR coalesce(p_payload->>'lease_fence','') !~ '^[1-9][0-9]*$'
   OR p_payload->>'lease_fence' IS DISTINCT FROM e.lease_fence::text
   THEN RETURN jsonb_build_object('outcome','BLOCKED','code','TYPED_ARTIFACT_LEASE_REQUIRED'); END IF;
  rev:=(private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256;
  step_hash:=(private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET')).pin_payload->'steps'->>(m->>'step_id');
  IF m->>'operation_revision_sha256' IS DISTINCT FROM rev OR rev IS DISTINCT FROM public.lf_operation_revision_sha256_v1(e.operation_code)
   OR step_hash IS NULL OR m->>'step_contract_sha256' IS DISTINCT FROM step_hash
   OR step_hash IS DISTINCT FROM private.lf_step_contract_set_v1(e.operation_code)->>(m->>'step_id')
   OR p_stage IS DISTINCT FROM private.lf_step_stage_v1(e.operation_code,m->>'step_id')
   THEN RETURN jsonb_build_object('outcome','BLOCKED','code','TYPED_ARTIFACT_CONTEXT_MISMATCH'); END IF;
  SELECT count(*) INTO binding_count FROM public.lf_operation_contracts c
   CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(c.allowed->'artifact_pins')='array' THEN c.allowed->'artifact_pins' ELSE '[]'::jsonb END) d
   WHERE c.operation_code=e.operation_code AND c.contract_code=m->>'contract_code' AND c.contract_sha=m->>'contract_sha256'
    AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO') AND d.value=jsonb_build_object('step_id',m->>'step_id','artifact_type',m->>'artifact_type','schema_ref',m->>'schema_ref','schema_sha256',m->>'schema_sha256');
  IF binding_count<>1 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','TYPED_ARTIFACT_CONTRACT_UNDECLARED'); END IF;
  cur:=private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT',p_key);
  p_payload:=jsonb_build_object('schema_version','LF_HARNESS_TYPED_ARTIFACT_V1','material',m);
  IF cur.seq IS NOT NULL THEN
   IF cur.pin_sha256=p_sha256 AND cur.pin_payload=p_payload AND cur.stage=p_stage THEN
    RETURN jsonb_build_object('outcome','PINNED','idempotent',true,'kind',p_kind,'key',p_key,'sha256',p_sha256,'seq',cur.seq,'effect_authority',false);
   END IF;
   RETURN jsonb_build_object('outcome','BLOCKED','code','TYPED_ARTIFACT_IMMUTABLE_CONFLICT');
  END IF;
  INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
   VALUES(p_execution_id,p_kind,p_key,p_sha256,p_payload,p_stage) RETURNING * INTO cur;
  RETURN jsonb_build_object('outcome','PINNED','idempotent',false,'kind',p_kind,'key',p_key,'sha256',p_sha256,'seq',cur.seq,'effect_authority',false);
 END IF;
 -- A rule package is re-pinned only to the current package (never to an arbitrary hash), with evidence of the drift.
 IF p_kind='RULE_PACKAGE' THEN
  pkg := private.lf_rule_package_v1(clock_timestamp());
  IF p_key<>'GLOBAL' OR p_sha256<>(pkg->>'hash') THEN RETURN jsonb_build_object('outcome','BLOCKED','code','RULE_PACKAGE_REPIN_NOT_CURRENT'); END IF;
  p_payload := jsonb_build_object('at',pkg->>'at','repin',true,'previous',(private.lf_execution_pin_current_v1(p_execution_id,'RULE_PACKAGE','GLOBAL')).pin_sha256);
 END IF;
 cur := private.lf_execution_pin_current_v1(p_execution_id,p_kind,p_key);
 IF cur.seq IS NOT NULL AND cur.pin_sha256=p_sha256 THEN
  RETURN jsonb_build_object('outcome','PINNED','idempotent',true,'kind',p_kind,'key',p_key,'sha256',p_sha256,'seq',cur.seq); END IF;
 -- Receipts bind to the current candidate: a receipt for another candidate is refused.
 IF p_kind IN ('VALIDATION_RECEIPT','EVALUATION_RECEIPT') AND (p_payload->>'candidate_sha256') IS DISTINCT FROM
    (private.lf_execution_pin_current_v1(p_execution_id,'CANDIDATE')).pin_sha256 THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','RECEIPT_CANDIDATE_MISMATCH'); END IF;
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
 VALUES (p_execution_id,p_kind,p_key,p_sha256,coalesce(p_payload,'{}'::jsonb),p_stage) RETURNING * INTO cur;
 RETURN jsonb_build_object('outcome','PINNED','idempotent',false,'kind',p_kind,'key',p_key,'sha256',p_sha256,'seq',cur.seq,
  'supersedes',CASE WHEN p_kind IN ('CANDIDATE','ARTIFACT') THEN true ELSE false END);
EXCEPTION WHEN check_violation THEN RETURN jsonb_build_object('outcome','BLOCKED','code','PIN_PAYLOAD_INVALID');
END $function$
$snapshot$;
 END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.lf_operation_execution_steps'::regclass
  AND tgname='trg_lf_harness_lease_guard_v1' AND NOT tgisinternal) THEN
  CREATE TRIGGER trg_lf_harness_lease_guard_v1 BEFORE INSERT OR UPDATE ON public.lf_operation_execution_steps
   FOR EACH ROW EXECUTE FUNCTION private.fn_lf_harness_lease_guard_v1();
 END IF;
END $fixture$;

-- LEGACY REPLAY
-- Same isolated database and fixture, independently rolled back before/after.
BEGIN;
CREATE TEMP TABLE p5b_r2_result(material jsonb);
DO $legacy$
DECLARE
 op text:='ZZT_P5B_LEGACY'; eid text:='ZZT-P5B-R2-LEGACY'; creator text:='ZZT-P5B-R2-CREATOR';
 rev text; steps jsonb; payload jsonb; envelope jsonb; hash0 text; lease jsonb;
 result jsonb:='{}'::jsonb; x jsonb; state0 text; msg text;
BEGIN
 INSERT INTO public.lf_operation_registry(operation_code,version,status,source_repo,lifecycle_state_code)
 VALUES(op,'1','ACTIVE','fixture/repo','OP_ACTIVE'),('CREACION_PERFIL_LF','1','ACTIVE','fixture/repo','OP_ACTIVE') ON CONFLICT DO NOTHING;
 INSERT INTO public.lf_operation_steps(operation_code,step_order,step_id,required,evidence_required,source_path,execution_order)
 VALUES(op,1,'init_execution',true,'G05','fixture',1);
 INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,contract_code,purpose,blocking_code,mini_judge_code)
 VALUES(op,'init_execution',1,1,'R2','Legacy typed artifact','R2_BLOCK','R2_JUDGE');
 INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,contract_sha,allowed,status)
 VALUES(op,'R2','fixture',repeat('c',64),jsonb_build_object('artifact_pins',jsonb_build_array(jsonb_build_object(
 'step_id','init_execution','artifact_type','fixture','schema_ref','fixture/v1','schema_sha256',repeat('a',64)))), 'ACTIVE');
 rev:=public.lf_operation_revision_sha256_v1(op);
 steps:=private.lf_step_contract_set_v1(op);
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest)
 VALUES(eid,op,'OTHER','fixture','IN_PROGRESS','{}'),(creator,'CREACION_PERFIL_LF','OTHER','fixture','IN_PROGRESS','{}');
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
 VALUES(eid,'OPERATION_REVISION',op,rev,'{}','E1'),
 (eid,'STEP_CONTRACT_SET',op,private.lf_sha256_jsonb_v1(steps),jsonb_build_object('steps',steps),'E1');
 result:=result||jsonb_build_object('initial_lane',private.lf_execution_lane_v1(eid),
   'owner',public.lf_execution_owner_declare_v1(eid,'GPT_NATIVE','fixture-owner'));
 result:=result||jsonb_build_object('owner_replay',public.lf_execution_owner_declare_v1(eid,'GPT_NATIVE','fixture-owner'),
   'owner_other',public.lf_execution_owner_declare_v1(eid,'CLAUDE_NATIVE','fixture-foreign'),
   'owner_pin',(SELECT pin_payload FROM private.lf_execution_pins_v1 WHERE execution_id=eid AND pin_kind='OWNER_LANE'),
   'declared_lane',private.lf_execution_lane_v1(eid));
 result:=result||jsonb_build_object('artifact',public.lf_execution_pin_produce_v1(eid,'ARTIFACT','legacy-artifact',repeat('1',64),'E1','{"legacy":true}')-'seq',
   'legacy_prefix',public.lf_execution_pin_produce_v1(eid,'ARTIFACT','p5b:legacy-artifact',repeat('2',64),'E1','{"legacy":true}')-'seq',
   'candidate',public.lf_execution_pin_produce_v1(eid,'CANDIDATE','legacy-candidate',repeat('3',64),'E1','{}')-'seq');
 result:=result||jsonb_build_object('artifact_replay',public.lf_execution_pin_produce_v1(eid,'ARTIFACT','legacy-artifact',repeat('1',64),'E1','{"legacy":true}')-'seq',
   'receipt_wrong',public.lf_execution_pin_produce_v1(eid,'VALIDATION_RECEIPT','legacy-validation',repeat('4',64),'E1','{"candidate_sha256":"wrong"}')-'seq',
   'receipt_ok',public.lf_execution_pin_produce_v1(eid,'VALIDATION_RECEIPT','legacy-validation',repeat('4',64),'E1',jsonb_build_object('candidate_sha256',repeat('3',64)))-'seq');
 lease:=public.fn_lf_operation_acquire_lease_v1(eid,'fixture-lease',120,eid);
 payload:=jsonb_build_object('execution_id',eid,'operation_revision_sha256',rev,'step_id','init_execution','step_contract_sha256',steps->>'init_execution',
  'contract_code','R2','contract_sha256',repeat('c',64),'artifact_type','fixture','schema_ref','fixture/v1',
  'schema_sha256',repeat('a',64),'content_utf8','legacy','content_sha256',encode(sha256(convert_to('legacy','UTF8')),'hex'));
 hash0:=private.lf_sha256_jsonb_v1(payload);
 envelope:=jsonb_build_object('schema_version','LF_HARNESS_TYPED_ARTIFACT_V1','material',payload,'lease_owner','fixture-lease','lease_fence',lease->'lease_fence');
 result:=result||jsonb_build_object('typed_bad_lease',public.lf_execution_pin_produce_v1(eid,'ARTIFACT','typed:legacy',hash0,'E1',envelope||'{"lease_fence":999}'::jsonb)-'seq',
   'typed_ok',public.lf_execution_pin_produce_v1(eid,'ARTIFACT','typed:legacy',hash0,'E1',envelope)-'seq');
 result:=result||jsonb_build_object('typed_replay',public.lf_execution_pin_produce_v1(eid,'ARTIFACT','typed:legacy',hash0,'E1',envelope)-'seq',
   'typed_readback',(SELECT pin_payload->'material'=payload FROM private.lf_execution_pins_v1 WHERE execution_id=eid AND pin_key='typed:legacy'),
   'legacy_pin_count',(SELECT count(*) FROM private.lf_execution_pins_v1 WHERE execution_id=eid),
   'owner_is_legacy',(SELECT NOT (pin_payload?'receiver_contract') FROM private.lf_execution_pins_v1 WHERE execution_id=eid AND pin_kind='OWNER_LANE'));
 -- Real trigger on the real step table. A non-Creator legacy execution was
 -- never subject to the special lease gate, even while a live lease is held.
 PERFORM set_config('lf.harness_lease','wrong#999',true);
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status) VALUES(eid,1,'init_execution','STEP_CLEAN_PASS');
 UPDATE public.lf_operation_execution_steps SET notes='legacy-update' WHERE execution_id=eid AND step_order=1;
 result:=result||jsonb_build_object('noncreator_guard',(SELECT notes FROM public.lf_operation_execution_steps WHERE execution_id=eid AND step_order=1));
 lease:=public.fn_lf_operation_acquire_lease_v1(creator,'fixture-creator',120,creator);
 BEGIN
  INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status) VALUES(creator,1,'init_execution','STEP_CLEAN_PASS');
  state0:='UNEXPECTED_PASS';
 EXCEPTION WHEN lock_not_available THEN
  GET STACKED DIAGNOSTICS state0=RETURNED_SQLSTATE,msg=MESSAGE_TEXT;
 END;
 result:=result||jsonb_build_object('creator_bad_fence',state0,'creator_bad_fence_code',split_part(msg,':',1));
 PERFORM set_config('lf.harness_lease','fixture-creator#'||(lease->>'lease_fence'),true);
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status) VALUES(creator,1,'init_execution','STEP_CLEAN_PASS');
 PERFORM set_config('lf.harness_lease','wrong#999',true);
 BEGIN
  UPDATE public.lf_operation_execution_steps SET notes='wrong' WHERE execution_id=creator AND step_order=1;
  state0:='UNEXPECTED_PASS';
 EXCEPTION WHEN lock_not_available THEN
  GET STACKED DIAGNOSTICS state0=RETURNED_SQLSTATE,msg=MESSAGE_TEXT;
 END;
 result:=result||jsonb_build_object('creator_bad_update',state0);
 PERFORM set_config('lf.harness_lease','fixture-creator#'||(lease->>'lease_fence'),true);
 UPDATE public.lf_operation_execution_steps SET notes='creator-update' WHERE execution_id=creator AND step_order=1;
 result:=result||jsonb_build_object('creator_good_fence',(SELECT notes FROM public.lf_operation_execution_steps WHERE execution_id=creator AND step_order=1));
 INSERT INTO p5b_r2_result VALUES(result);
END $legacy$;
SELECT material FROM p5b_r2_result;
ROLLBACK;
