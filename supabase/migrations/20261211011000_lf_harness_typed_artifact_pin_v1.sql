-- Generic immutable typed artifact in existing pin ledger. Schema validation and authenticated actor binding remain with existing authorities. No effect grant.
BEGIN;
CREATE OR REPLACE FUNCTION public.lf_execution_pin_produce_v1(p_execution_id text, p_kind text, p_key text, p_sha256 text, p_stage text, p_payload jsonb DEFAULT '{}'::jsonb)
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
  IF p_key !~ '^typed:[A-Za-z0-9_.:-]{1,194} (never to an arbitrary hash), with evidence of the drift.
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

   OR p_payload->>'schema_version' IS DISTINCT FROM 'LF_HARNESS_TYPED_ARTIFACT_V1'
   OR jsonb_typeof(m) IS DISTINCT FROM 'object'
   OR (p_payload-ARRAY['schema_version','material','lease_owner','lease_fence']) <> '{}'::jsonb
   OR (m-ARRAY['execution_id','operation_revision_sha256','step_id','step_contract_sha256','contract_code','contract_sha256','artifact_type','schema_ref','schema_sha256','content_utf8','content_sha256']) <> '{}'::jsonb
   OR NOT (m ?& ARRAY['execution_id','operation_revision_sha256','step_id','step_contract_sha256','contract_code','contract_sha256','artifact_type','schema_ref','schema_sha256','content_utf8','content_sha256'])
   OR m->>'execution_id' IS DISTINCT FROM p_execution_id
   OR coalesce(m->>'schema_sha256','') !~ '^[0-9a-f]{64} (never to an arbitrary hash), with evidence of the drift.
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

   OR coalesce(m->>'contract_sha256','') !~ '^[0-9a-f]{64} (never to an arbitrary hash), with evidence of the drift.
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

   OR nullif(btrim(m->>'artifact_type'),'') IS NULL OR nullif(btrim(m->>'schema_ref'),'') IS NULL
   OR jsonb_typeof(m->'content_utf8') IS DISTINCT FROM 'string'
   OR p_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(m)
   THEN RETURN jsonb_build_object('outcome','BLOCKED','code','TYPED_ARTIFACT_ENVELOPE_INVALID'); END IF;
  raw:=m->>'content_utf8';
  IF m->>'content_sha256' IS DISTINCT FROM encode(sha256(convert_to(raw,'UTF8')),'hex')
   OR octet_length(raw)>16000 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','TYPED_ARTIFACT_CONTENT_INVALID'); END IF;
  IF e.status<>'IN_PROGRESS' OR e.lease_owner IS NULL OR e.lease_expires_at IS NULL OR e.lease_expires_at<=clock_timestamp()
   OR p_payload->>'lease_owner' IS DISTINCT FROM e.lease_owner OR coalesce(p_payload->>'lease_fence','') !~ '^[1-9][0-9]* (never to an arbitrary hash), with evidence of the drift.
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
END $function$;
CREATE FUNCTION private.lf_execution_typed_artifact_readback_v1(p_execution_id text,p_key text,p_sha256 text)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path TO pg_catalog AS $read$
DECLARE p private.lf_execution_pins_v1; m jsonb;
BEGIN
 IF p_key IS NULL OR p_key NOT LIKE 'typed:%' OR coalesce(p_sha256,'') !~ '^[0-9a-f]{64}$' THEN
  RETURN jsonb_build_object('state','UNDETERMINED','code','TYPED_ARTIFACT_REFERENCE_INVALID','effect_authority',false); END IF;
 SELECT * INTO p FROM private.lf_execution_pins_v1 WHERE execution_id=p_execution_id AND pin_kind='ARTIFACT' AND pin_key=p_key AND pin_sha256=p_sha256 ORDER BY seq DESC LIMIT 1;
 IF NOT FOUND THEN RETURN jsonb_build_object('state','ABSENT','effect_authority',false); END IF;
 m:=p.pin_payload->'material';
 IF p.pin_payload->>'schema_version' IS DISTINCT FROM 'LF_HARNESS_TYPED_ARTIFACT_V1'
  OR m->>'execution_id' IS DISTINCT FROM p_execution_id OR private.lf_sha256_jsonb_v1(m) IS DISTINCT FROM p_sha256
  OR m->>'content_sha256' IS DISTINCT FROM encode(sha256(convert_to(m->>'content_utf8','UTF8')),'hex')
 THEN RETURN jsonb_build_object('state','UNDETERMINED','code','TYPED_ARTIFACT_DIGEST_MISMATCH','effect_authority',false); END IF;
 RETURN jsonb_build_object('state','PRESENT','execution_id',p_execution_id,'key',p_key,'sha256',p_sha256,'seq',p.seq,'stage',p.stage,'material',m,'effect_authority',false);
END $read$;
REVOKE ALL ON FUNCTION private.lf_execution_typed_artifact_readback_v1(text,text,text) FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
