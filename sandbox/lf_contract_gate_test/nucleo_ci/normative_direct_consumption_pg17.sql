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
ROLLBACK;
