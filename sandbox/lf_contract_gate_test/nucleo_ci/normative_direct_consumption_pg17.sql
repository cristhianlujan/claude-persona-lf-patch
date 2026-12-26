-- Isolated PG17 only. Test the exact adapter against the actual published Núcleo.
-- The stage-reader fixture supplies only a contract-shaped result, NOT an
-- authenticated operational occurrence. Do not use it to certify live effects.
BEGIN;
CREATE SCHEMA IF NOT EXISTS private;
CREATE TABLE private.lf_lifecycle_stages_v1(stage text PRIMARY KEY,nucleo_nodo text);
INSERT INTO private.lf_lifecycle_stages_v1 VALUES ('E4','GLOBAL'),('E9','ETAPA.ZZT_ABSENT');
CREATE FUNCTION private.lf_operation_stage_contract_readback_v1(p_query jsonb) RETURNS jsonb
LANGUAGE sql STABLE AS $fixture$
 SELECT jsonb_build_object('schema_version','LF_OPERATION_STAGE_CONTEXT_V1','mode','CURRENT','state','PRESENT',
 'execution_id',p_query->>'execution_id','operation_code','FIXTURE_OP','operation_revision_sha256',repeat('a',64),'domain','PLATAFORMA',
 'stage',jsonb_build_object('step_id','fixture_step','contract_code','fixture_contract','contract_ref','fixture/step',
 'contract_sha256',repeat('b',64),'lifecycle_stage',CASE WHEN p_query->>'step_id'='missing_node' THEN 'E9' ELSE 'E4' END),
 'event',CASE WHEN p_query->>'event_code'='MISSING' THEN jsonb_build_object('state','UNDETERMINED')
 ELSE jsonb_build_object('state','PRESENT','event_code','FIXTURE_EVENT','contract_version',1,'contract_ref','fixture/event',
 'contract_sha256',repeat('c',64)) END)
$fixture$;
DO $test$
DECLARE q jsonb; occ jsonb; r jsonb; n int:=0;
BEGIN
 q:='{"schema_version":"LF_OPERATION_STAGE_QUERY_V1","mode":"CURRENT","operation_code":"FIXTURE_OP","execution_id":"ZZT-EXEC","step_id":"fixture_step","event_code":"FIXTURE_EVENT"}';
 occ:=jsonb_build_object('execution_id','ZZT-EXEC','event_id','ZZT-OCC','authority_receipt_ref','fixture/authority',
 'request_sha256',repeat('d',64),'effect_scope','FIXTURE_EFFECT','operation_revision_sha256',repeat('a',64),
 'event_contract_ref','fixture/event');
 r:=private.lf_normative_consume_current_v1(q,occ,'[]');
 IF r->>'status' IS DISTINCT FROM 'UNDETERMINED' OR r->>'effect_authority' IS DISTINCT FROM 'false'
 OR r#>>'{calculation,schema_version}' IS DISTINCT FROM 'NUCLEO_DECISION_CALCULATION_V1'
 OR r#>>'{historical_readback,status}' IS DISTINCT FROM 'REPLAYABLE_REFERENCES'
 OR r#>>'{calculation,package_digest}' !~ '^[0-9a-f]{64}$'
 THEN RAISE EXCEPTION 'DIRECT_NORMATIVE_CALCULATION_OR_REPLAY_FAILED %',r;END IF;n:=n+1;
 r:=private.lf_normative_consume_current_v1(q,occ||'{"execution_id":"WRONG"}','[]');
 IF r->>'reason' IS DISTINCT FROM 'NORMATIVE_OCCURRENCE_INPUT_INVALID' THEN RAISE EXCEPTION 'DIRECT_WRONG_EXEC';END IF;n:=n+1;
 r:=private.lf_normative_consume_current_v1(q,occ||'{"event_contract_ref":"WRONG"}','[]');
 IF r->>'reason' IS DISTINCT FROM 'NORMATIVE_OCCURRENCE_CONTEXT_MISMATCH' THEN RAISE EXCEPTION 'DIRECT_WRONG_EVENT';END IF;n:=n+1;
 r:=private.lf_normative_consume_current_v1(q||'{"event_code":"MISSING"}',occ,'[]');
 IF r->>'reason' IS DISTINCT FROM 'EVENT_CONTRACT_UNATTESTED' THEN RAISE EXCEPTION 'DIRECT_MISSING_EVENT';END IF;n:=n+1;
 r:=private.lf_normative_consume_current_v1(q||'{"step_id":"missing_node"}',occ,'[]');
 IF r->>'reason' IS DISTINCT FROM 'NORMATIVE_STAGE_NODE_UNDECLARED' THEN RAISE EXCEPTION 'DIRECT_MISSING_NODE';END IF;n:=n+1;
 r:=private.lf_normative_consume_current_v1(q||'{"mode":"PINNED"}',occ,'[]');
 IF r->>'reason' IS DISTINCT FROM 'NORMATIVE_OCCURRENCE_INPUT_INVALID' THEN RAISE EXCEPTION 'DIRECT_HISTORICAL_EFFECT';END IF;n:=n+1;
 IF has_function_privilege('service_role','private.lf_normative_consume_current_v1(jsonb,jsonb,jsonb)','EXECUTE')
 OR has_function_privilege('authenticated','private.lf_normative_consume_current_v1(jsonb,jsonb,jsonb)','EXECUTE')
 OR has_function_privilege('anon','private.lf_normative_consume_current_v1(jsonb,jsonb,jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'DIRECT_UNEXPECTED_GRANT';END IF;n:=n+1;
 RAISE NOTICE 'LF_NORMATIVE_DIRECT_CONSUMPTION_PASS %/7 (calculation and historical replay only)',n;
END $test$;
-- Only the evidence transport shape is isolated here. No production receipt,
-- provider verification, or BOUND normative metadata is manufactured.
CREATE TABLE private.lf_evidence_resolver_registry_v1(
 resolver_id text PRIMARY KEY, active boolean, trust_level text, provider text, verification_method text);
CREATE TABLE private.lf_evidence_ledger_v1(
 receipt_id uuid PRIMARY KEY,execution_id text,subject_sha256 text,receipt_payload jsonb,resolver_id text,
 receipt_sha256 text,verification_state text,verification_payload jsonb,provider text,verification_method text);
INSERT INTO private.lf_evidence_resolver_registry_v1 VALUES ('FIXTURE_RESOLVER',true,'TRUSTED_PROVIDER_BOUND','SUPABASE','FIXTURE_READBACK');
DO $evidence_test$
DECLARE occ jsonb; mf jsonb; material jsonb; receipt0 uuid:='00000000-0000-4000-8000-000000000001'; refs jsonb; r jsonb; n int:=0;
BEGIN
 occ:=jsonb_build_object('execution_id','ZZT-EXEC','event_id','ZZT-OCC','authority_receipt_ref','fixture/authority',
 'request_sha256',repeat('d',64),'effect_scope','FIXTURE_EFFECT','operation_revision_sha256',repeat('a',64),'event_contract_ref','fixture/event');
 -- This manifest is a fixture solely for the observation projection. It is not
 -- passed off as a canonical historical package, rule approval or effect grant.
 mf:=jsonb_build_object('schema_version','NUCLEO_PACKAGE_MANIFEST_V1','domain','plataforma',
 'rules',jsonb_build_array(jsonb_build_object('rule_code','CONTINUOUS_EXECUTION_ENFORCEMENT','revision',2,'digest',repeat('a',64),
 'applicability','SELECTED','disposition',jsonb_build_object('groups',jsonb_build_array(
 jsonb_build_object('condition_path','["izq","izq"]'::jsonb,'disposition','APPLICABLE_DUE',
 'required_facts','["next_eligible_step_dispatched"]'::jsonb,'fact_resolver_refs','{"next_eligible_step_dispatched":"fixture/output"}'::jsonb))))));
 material:=jsonb_build_object('occurrence',occ,'resolver_id','FIXTURE_RESOLVER','output_code','FIXTURE_OUTPUT',
 'producer_revision','1','producer_digest',repeat('e',64),
 'facts','{"next_eligible_step_dispatched":{"resolver_ref":"fixture/output","value":true}}'::jsonb);
 INSERT INTO private.lf_evidence_ledger_v1 VALUES(receipt0,'ZZT-EXEC',encode(sha256(convert_to(material::text,'UTF8')),'hex'),
 jsonb_build_object('resolver_id','FIXTURE_RESOLVER','normative_fact_material',material),'FIXTURE_RESOLVER',repeat('f',64),
 'VERIFIED','{"provider_readback_verified":true,"digest_recomputed":true}','SUPABASE','FIXTURE_READBACK');
 refs:=jsonb_build_array(receipt0::text);
 r:=private.lf_normative_observations_readback_v1(mf,occ,refs);
 IF r->>'status' IS DISTINCT FROM 'OBSERVATIONS_READBACK' OR r#>'{observations,0,facts,next_eligible_step_dispatched}' IS DISTINCT FROM 'true'::jsonb
 OR r->>'fact_authority_verified' IS DISTINCT FROM 'false' OR r->>'effect_authority' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'NORMATIVE_EVIDENCE_FIXTURE_POSITIVE %',r; END IF;n:=n+1;
 r:=private.lf_normative_observations_readback_v1(mf,occ||'{"event_id":"OTHER"}',refs);
 IF r->>'status' IS DISTINCT FROM 'UNDETERMINED' OR jsonb_array_length(r->'observations')<>0 THEN RAISE EXCEPTION 'NORMATIVE_EVIDENCE_WRONG_EVENT';END IF;n:=n+1;
 r:=private.lf_normative_observations_readback_v1(mf,occ,refs||refs);
 IF r->>'reason' IS DISTINCT FROM 'NORMATIVE_EVIDENCE_REFS_INVALID' THEN RAISE EXCEPTION 'NORMATIVE_EVIDENCE_DUPLICATE';END IF;n:=n+1;
 UPDATE private.lf_evidence_ledger_v1 SET subject_sha256=repeat('0',64);
 r:=private.lf_normative_observations_readback_v1(mf,occ,refs);
 IF jsonb_array_length(r->'observations')<>0 THEN RAISE EXCEPTION 'NORMATIVE_EVIDENCE_HASH';END IF;n:=n+1;
 UPDATE private.lf_evidence_ledger_v1 SET subject_sha256=encode(sha256(convert_to(material::text,'UTF8')),'hex'),verification_state='ANCHORED';
 r:=private.lf_normative_observations_readback_v1(mf,occ,refs);
 IF jsonb_array_length(r->'observations')<>0 THEN RAISE EXCEPTION 'NORMATIVE_EVIDENCE_UNVERIFIED';END IF;n:=n+1;
 RAISE NOTICE 'LF_NORMATIVE_EVIDENCE_READBACK_PASS %/5 (isolated producer receipt shape)',n;
END $evidence_test$;
DO $flow_test$
DECLARE q jsonb;occ jsonb;r jsonb;
BEGIN
 q:='{"schema_version":"LF_OPERATION_STAGE_QUERY_V1","mode":"CURRENT","operation_code":"FIXTURE_OP","execution_id":"ZZT-EXEC","step_id":"fixture_step","event_code":"FIXTURE_EVENT"}';
 occ:=jsonb_build_object('execution_id','ZZT-EXEC','event_id','ZZT-OCC','authority_receipt_ref','fixture/authority',
 'request_sha256',repeat('d',64),'effect_scope','FIXTURE_EFFECT','operation_revision_sha256',repeat('a',64),'event_contract_ref','fixture/event');
 r:=private.lf_normative_consume_receipts_current_v1(q,occ,'[]');
 IF r->>'status' IS DISTINCT FROM 'UNDETERMINED'
 OR r->>'evidence_registered' IS DISTINCT FROM 'false'
 OR r->>'effect_authority' IS DISTINCT FROM 'false'
 OR r->>'evidence_material_sha256' IS DISTINCT FROM encode(sha256(convert_to((r->'evidence_material')::text,'UTF8')),'hex')
 OR r#>>'{historical_readback,status}' IS DISTINCT FROM 'REPLAYABLE_REFERENCES'
 THEN RAISE EXCEPTION 'NORMATIVE_RECEIPTS_FLOW %',r;END IF;
 RAISE NOTICE 'LF_NORMATIVE_RECEIPTS_FLOW_PASS 1/1 (no effect or ledger authorization)';
END $flow_test$;
-- Actual published mapper + consumer; isolated stage and occurrence only.
DO $typed_occurrence$
DECLARE q jsonb; occ jsonb; r jsonb; n int:=0;
BEGIN
 q:='{"schema_version":"LF_OPERATION_STAGE_QUERY_V1","mode":"CURRENT","operation_code":"FIXTURE_OP","execution_id":"ZZT-EXEC","step_id":"fixture_step","event_code":"FIXTURE_EVENT"}';
 occ:=jsonb_build_object('schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
 'execution_id','ZZT-EXEC','event_id','ZZT-OCC','authority_receipt_ref','fixture/authority',
 'request_sha256',repeat('d',64),'effect_scope','FIXTURE_EFFECT','operation_revision_sha256',repeat('a',64),
 'event_contract_ref','fixture/event','step_id','fixture_step','step_contract_sha256',repeat('b',64),
 'event_contract_sha256',repeat('c',64),'event_contract_version',1,'domain','PLATAFORMA','harness_action','PRODUCE');
 r:=private.lf_normative_consume_current_v1(q,occ,'[]');
 IF r#>>'{calculation,manifest,context,harness_action}' IS DISTINCT FROM 'PRODUCE'
 OR r#>>'{calculation,manifest,context,occurrence_schema_version}' IS DISTINCT FROM 'LF_HARNESS_OCCURRENCE_BINDING_V1'
 OR r#>'{stage_context,occurrence}' IS DISTINCT FROM occ OR r->>'effect_authority' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'TYPED_OCCURRENCE_NOT_MAPPED %',r; END IF;n:=n+1;
 r:=private.lf_normative_consume_current_v1(q,occ||'{"step_id":"crossed"}','[]');
 IF r->>'reason' IS DISTINCT FROM 'HARNESS_OCCURRENCE_CONTEXT_MISMATCH' THEN RAISE EXCEPTION 'TYPED_CROSSED_STEP %',r;END IF;n:=n+1;
 r:=private.lf_normative_consume_current_v1(q,occ||'{"event_contract_sha256":"wrong"}','[]');
 IF r->>'reason' IS DISTINCT FROM 'HARNESS_OCCURRENCE_CONTEXT_MISMATCH' THEN RAISE EXCEPTION 'TYPED_CROSSED_EVENT %',r;END IF;n:=n+1;
 r:=private.lf_normative_consume_receipts_current_v1(q,occ,'[]');
 IF r#>>'{calculation,manifest,context,harness_action}' IS DISTINCT FROM 'PRODUCE'
 OR r#>'{evidence_material,occurrence}' IS DISTINCT FROM occ
 OR r->>'evidence_registered' IS DISTINCT FROM 'false' OR r->>'effect_authority' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'TYPED_RECEIPTS_FLOW %',r;END IF;n:=n+1;
 RAISE NOTICE 'LF_NORMATIVE_OCCURRENCE_ADAPTER_PASS %/4 (identity only, no effect)',n;
END $typed_occurrence$;

-- M02 successor: exercise the actual published mapper, direct consumer and
-- package calculation/replay under the two declared Creator event shapes.
-- Only the stage-reader output is a fixture: no live Creator admission,
-- producer attestation, evidence-ledger anchor or effect is claimed.
INSERT INTO private.lf_lifecycle_stages_v1 VALUES
 ('E1','ETAPA.ADMISION') ON CONFLICT(stage) DO UPDATE SET nucleo_nodo=excluded.nucleo_nodo;
UPDATE private.lf_lifecycle_stages_v1 SET nucleo_nodo='ETAPA.CONSTRUCCION' WHERE stage='E4';
CREATE OR REPLACE FUNCTION private.lf_operation_stage_contract_readback_v1(p_query jsonb) RETURNS jsonb
LANGUAGE sql STABLE AS $creator_fixture$
 WITH declared(step_id,event_code,stage,action) AS (VALUES
   ('init_execution','EXECUTION_REGISTERED','E1','ADMIT'),
   ('sandbox','STEP_EVIDENCE','E4','PRODUCE')),
 matched AS (
 SELECT d.*,encode(sha256(convert_to('fixture/step/'||d.step_id,'UTF8')),'hex') step_digest,
   encode(sha256(convert_to('fixture/event/'||d.event_code,'UTF8')),'hex') event_digest
 FROM declared d WHERE d.step_id=p_query->>'step_id')
 SELECT jsonb_build_object('schema_version','LF_OPERATION_STAGE_CONTEXT_V1','mode','CURRENT','state','PRESENT',
 'execution_id',p_query->>'execution_id','operation_code',p_query->>'operation_code',
 'operation_revision_sha256',encode(sha256(convert_to('fixture/creator/revision','UTF8')),'hex'),
 'domain','plataforma','stage',jsonb_build_object('step_id',m.step_id,'contract_code','fixture/'||m.step_id,
 'contract_ref','fixture/step/'||m.step_id,'contract_sha256',m.step_digest,'lifecycle_stage',m.stage),
 'event',CASE WHEN p_query->>'event_code'=m.event_code THEN jsonb_build_object('state','PRESENT',
 'event_code',m.event_code,'contract_version',1,'contract_ref','fixture/event/'||m.event_code,'contract_sha256',m.event_digest)
 ELSE jsonb_build_object('state','UNDETERMINED') END)
 FROM matched m WHERE p_query->>'operation_code'='CREACION_PERFIL_LF'
$creator_fixture$;
DO $creator_consumption$
DECLARE d record; q jsonb; st jsonb; occ jsonb; r jsonb; bad jsonb; n int:=0;
 eid text:='fixture-creator-'||gen_random_uuid()::text;
BEGIN
 FOR d IN SELECT * FROM (VALUES ('init_execution','EXECUTION_REGISTERED','ADMIT','E1'),
  ('sandbox','STEP_EVIDENCE','PRODUCE','E4')) AS x(step_id,event_code,action,stage)
 LOOP
  q:=jsonb_build_object('schema_version','LF_OPERATION_STAGE_QUERY_V1','mode','CURRENT','operation_code','CREACION_PERFIL_LF',
    'execution_id',eid,'step_id',d.step_id,'event_code',d.event_code);
  st:=private.lf_operation_stage_contract_readback_v1(q);
  occ:=jsonb_build_object('schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
    'execution_id',eid,'event_id',gen_random_uuid()::text,'authority_receipt_ref','fixture/authority/no-effect',
    'request_sha256',encode(sha256(convert_to(q::text,'UTF8')),'hex'),'effect_scope','NO_EFFECT',
    'operation_revision_sha256',st->>'operation_revision_sha256','step_id',d.step_id,
    'step_contract_sha256',st#>>'{stage,contract_sha256}','event_contract_ref',st#>>'{event,contract_ref}',
    'event_contract_sha256',st#>>'{event,contract_sha256}','event_contract_version',st#>'{event,contract_version}',
    'domain',st->>'domain','harness_action',d.action);
  r:=private.lf_normative_consume_receipts_current_v1(q,occ,'[]'::jsonb);
  IF r#>>'{calculation,manifest,context,operation_code}' IS DISTINCT FROM 'CREACION_PERFIL_LF'
   OR r#>>'{calculation,manifest,context,lifecycle_stage}' IS DISTINCT FROM d.stage
   OR r#>>'{calculation,manifest,context,harness_action}' IS DISTINCT FROM d.action
   OR r#>>'{calculation,package_digest}' IS NULL
   OR r#>>'{calculation,package_digest}' !~ '^[0-9a-f]{64}$'
   OR r#>>'{historical_readback,status}' IS DISTINCT FROM 'REPLAYABLE_REFERENCES'
   OR r->>'evidence_material_sha256' IS DISTINCT FROM encode(sha256(convert_to((r->'evidence_material')::text,'UTF8')),'hex')
   OR r#>'{evidence_material,occurrence}' IS DISTINCT FROM occ
   OR r->>'effect_authority' IS DISTINCT FROM 'false'
   OR r->>'evidence_registered' IS DISTINCT FROM 'false'
   OR r->>'occurrence_authority_verified' IS DISTINCT FROM 'false'
   OR r->>'status' IS DISTINCT FROM 'UNDETERMINED'
  THEN RAISE EXCEPTION 'CREATOR_M02_PACKAGE_REPLAY_FAILED %',r; END IF;n:=n+1;
  RAISE NOTICE 'CREATOR_M02_PACKAGE_READBACK step=% stage=% action=% package=% rules=% status=% fixture_only=true',
   d.step_id,d.stage,d.action,r#>>'{calculation,package_digest}',jsonb_array_length(r#>'{calculation,manifest,rules}'),r->>'status';
  bad:=private.lf_normative_consume_receipts_current_v1(q,occ||jsonb_build_object('event_contract_sha256',
    encode(sha256(convert_to(gen_random_uuid()::text,'UTF8')),'hex')),'[]'::jsonb);
  IF bad->>'reason' IS DISTINCT FROM 'HARNESS_OCCURRENCE_CONTEXT_MISMATCH'
   OR bad->>'effect_authority' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'CREATOR_M02_FOREIGN_EVENT %',bad; END IF;n:=n+1;
  bad:=private.lf_normative_consume_receipts_current_v1(q,occ||jsonb_build_object('execution_id',gen_random_uuid()::text),'[]'::jsonb);
  IF bad->>'reason' IS DISTINCT FROM 'NORMATIVE_OCCURRENCE_INPUT_INVALID'
   OR bad->>'effect_authority' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'CREATOR_M02_FOREIGN_EXECUTION %',bad; END IF;n:=n+1;
 END LOOP;
 RAISE NOTICE 'LF_CREATOR_M02_NORMATIVE_CONSUMPTION_PASS %/6 (actual package calculation and replay, fixture occurrence)',n;
END $creator_consumption$;
ROLLBACK;
