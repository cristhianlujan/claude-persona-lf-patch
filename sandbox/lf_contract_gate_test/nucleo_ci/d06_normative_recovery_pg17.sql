-- PG17 only. Admission already installed. Isolate the provider catalog and the recorder transport.
CREATE SCHEMA plataforma;
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
ALTER TABLE public.lf_operation_execution ADD target_repo text DEFAULT 'fixture/repo',ADD started_at timestamptz DEFAULT now(),ADD lease_owner text,ADD lease_expires_at timestamptz;
ALTER TABLE public.lf_operation_execution_steps ADD step_order int DEFAULT 1, ADD status text,ADD evidence_ref text, ADD evidence_payload jsonb, ADD created_by_execution_id text;
ALTER TABLE private.lf_evidence_resolver_registry_v1 ADD provider text DEFAULT 'SUPABASE', ADD verification_method text DEFAULT 'SUPABASE_SQL_READBACK_PLUS_DB_DIGEST';
CREATE TABLE public.lf_capability_registry(capability_code text,status text);
INSERT INTO public.lf_capability_registry VALUES ('FACT','ACTIVE'),('EVIDENCE_LEDGER','ACTIVE');
CREATE TABLE private.lf_execution_transition_receipts_v1(seq bigserial,execution_id text,step_id text,stage text,event text,decision text,codes jsonb,stage_context_state text,stage_context_sha256 text,structural_receipt_sha256 text,normative_status text,normative_reason text,normative_calculation_digest text,occurrence jsonb,receipt_sha256 text,decision_material jsonb,recorded_at timestamptz DEFAULT clock_timestamp());
CREATE TABLE private.lf_evidence_ledger_v1(receipt_id uuid DEFAULT gen_random_uuid(),execution_id text,capability_code text,gate_code text,receipt_kind text,subject_type text,subject_ref text,subject_sha256 text,source_head_sha text,authority_ref text,resolver_id text,provider text,provider_ref text,verification_method text,verification_state text,verification_payload jsonb,receipt_payload jsonb,receipt_sha256 text,created_by_execution_id text,verified_at timestamptz);
CREATE TABLE private.lf_lifecycle_stages_v1(stage text,nucleo_nodo text,effect_stage boolean,normative_basis text);
INSERT INTO private.lf_lifecycle_stages_v1 VALUES ('E4','ETAPA.CONSTRUCCION',false,'PINNED');
CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text,step_id text,step_order int,judge_code text,status text,blocked_result_value text,return_result_value text,clean_result_value text);
INSERT INTO public.lf_operation_step_judge_bindings VALUES('EJECUCION_PERFIL_LF','s',1,'J','ACTIVE_ENFORCEMENT','BLOCKED','RETURN','PASS');
CREATE TABLE private.lf_harness_dispatch_v1(dispatch_id bigserial,execution_id text,operation_code text,cursor_step text,lane text,classification text,status text DEFAULT 'QUEUED',claimed_by text,claimed_at timestamptz,closed_at timestamptz);
CREATE TABLE private.lf_harness_deadline_policy_v1(active boolean,applies_to_started_after timestamptz,lane text,operation_code text,max_idle interval);
INSERT INTO private.lf_harness_deadline_policy_v1 VALUES(true,NULL,NULL,NULL,'10 min');
CREATE TABLE plataforma.config_global(scope text,config_key text,config_value text,value_status text,value_type text);
INSERT INTO plataforma.config_global VALUES('NUCLEO','D07_REPAIR_MAX_ATTEMPTS','3','REAL','INTEGER');
CREATE TABLE plataforma.nucleo_hechos(codigo text,tipo_dato text);
INSERT INTO plataforma.nucleo_hechos VALUES('output_present','boolean');
CREATE TABLE plataforma.nucleo_errores(codigo text,accion text);
CREATE TABLE public.pg17_subject(execution_id text PRIMARY KEY, artifact text);
INSERT INTO public.pg17_subject VALUES('EXEC-NORM-17','');
CREATE FUNCTION private.lf_execution_pin_current_v1(text,text,text) RETURNS private.lf_execution_pins_v1 LANGUAGE sql STABLE AS $$ SELECT * FROM private.lf_execution_pins_v1 WHERE execution_id=$1 AND pin_kind=$2 AND pin_key=$3 LIMIT 1 $$;
CREATE FUNCTION private.lf_recorder_revision_matches_v1(text,text,text) RETURNS boolean LANGUAGE sql AS $$ SELECT $2=$3 $$;
CREATE FUNCTION public.lf_execution_step_transition_check_v1(text,text,text,jsonb) RETURNS jsonb LANGUAGE sql AS $$ SELECT jsonb_build_object('decision','ALLOW','codes','[]'::jsonb,'receipt_sha256',repeat('a',64)) $$;
CREATE FUNCTION private.lf_d06_validation_run_v1(text,text,text,jsonb,jsonb) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"validation_report":{"verdict":"PASS","failures":[],"failure_count":0}}'::jsonb $$;
CREATE FUNCTION private.lf_d06_ci_observation_readback_v1(text,text,jsonb) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"state":"NOT_APPLICABLE"}'::jsonb $$;
CREATE FUNCTION private.lf_execution_cursor_v1(text) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"next_step":"s"}'::jsonb $$;
CREATE FUNCTION private.lf_d07_recorded_step_scope_v1(text) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"repository":"fixture/repo","workflow_ref":"wf","lane":"GPT_NATIVE","owner":"fixture-owner","basis":"OWNER_LANE"}'::jsonb $$;
CREATE FUNCTION private.lf_d07_ci_latest_v1(text,text) RETURNS jsonb LANGUAGE sql AS $$ SELECT NULL::jsonb $$;
CREATE FUNCTION private.lf_d07_ekb_recipe_v1(jsonb,text,text) RETURNS jsonb LANGUAGE sql AS $$ SELECT NULL::jsonb $$;
CREATE FUNCTION private.lf_fact_producer_resolve_declared_v1(jsonb,jsonb) RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT jsonb_build_object('schema_version','LF_EXECUTION_FACTS_V1','outcome','RESOLVED','execution_id',execution_id,'stage',$2->>'stage',
 'resolved',jsonb_build_object('output_present',length(btrim(artifact))>0)) FROM public.pg17_subject WHERE execution_id=$2->>'execution_id' $$;
CREATE FUNCTION public.lf_execution_stage_context_v1(text,text,text) RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT jsonb_build_object('state','PRESENT','operation_code',operation_code,'domain','plataforma','operation_revision_sha256',repeat('a',64),
 'stage',jsonb_build_object('contract_sha256',repeat('b',64),'lifecycle_stage','E4'),
 'event',jsonb_build_object('state','PRESENT','contract_ref','supabase://private/lf_event_type_contracts_v2/STEP_EVIDENCE','contract_sha256',repeat('c',64),'contract_version',1),
 'harness',jsonb_build_object('lifecycle_contract_state','DECLARED','step_contract_pin_match',true,'producer_binding',
 (allowed#>'{lifecycle,events,0}')||jsonb_build_object('state','DECLARATION_VERIFIED','operation_revision_sha256',repeat('a',64))))
 FROM public.lf_operation_contracts WHERE operation_code='EJECUCION_PERFIL_LF' $$;
CREATE FUNCTION plataforma.nucleo_detalle_historico_v1(text,int,text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT '{"condition":{"op":"!=","izq":{"hecho":"output_present"},"der":{"lit":true}}}'::jsonb $$;
CREATE FUNCTION plataforma.nucleo_consumo_paquete_v1(text,timestamptz,jsonb) RETURNS jsonb LANGUAGE sql STABLE AS $$
 WITH item AS (SELECT jsonb_build_object('rule_code','OUTPUT_REQUIRED','revision',1,'digest',repeat('d',64),'parameter_refs','{}'::jsonb,
 'applicability','SELECTED','disposition',jsonb_build_object('groups',jsonb_build_array(
 '{"condition_path":[],"disposition":"APPLICABLE_DUE","required_facts":["output_present"],"fact_resolver_refs":{"output_present":"fixture://artifact"}}'::jsonb))) v
 UNION ALL SELECT jsonb_build_object('rule_code','U'||i,'revision',1,'digest',repeat('f',64),'parameter_refs','{}'::jsonb,
 'applicability','UNDETERMINED','disposition','{"reason":"INTEGRATION_BINDING_PENDING"}'::jsonb) FROM generate_series(1,42) i),
 pkg AS (SELECT jsonb_build_object('schema_version','NUCLEO_PACKAGE_MANIFEST_V1','domain','plataforma','context',$3,'node_ref',$1,'at_utc',$2,'rules',jsonb_agg(v ORDER BY v->>'rule_code')) m FROM item)
 SELECT jsonb_build_object('manifest',m,'status','COMPOSED','digest',private.lf_sha256_jsonb_v1(m)) FROM pkg $$;
CREATE FUNCTION plataforma.nucleo_consumo_paquete_releer_v1(jsonb,text) RETURNS jsonb LANGUAGE sql AS $$ SELECT CASE WHEN private.lf_sha256_jsonb_v1($1)=$2 THEN '{"status":"REPLAYABLE_REFERENCES"}'::jsonb END $$;
CREATE OR REPLACE FUNCTION private.lf_rule_package_v1(timestamptz) RETURNS jsonb LANGUAGE sql AS $$
 WITH rules AS (SELECT jsonb_object_agg(r->>'rule_code',jsonb_build_object('version',r->'revision','hash',r->'digest')) m
 FROM jsonb_array_elements(plataforma.nucleo_consumo_paquete_v1('ETAPA.CONSTRUCCION',$1,'{}')#>'{manifest,rules}') r)
 SELECT jsonb_build_object('at',$1,'rules',m,'hash',private.lf_sha256_jsonb_v1(m)) FROM rules $$;
CREATE OR REPLACE FUNCTION private.lf_harness_normative_reference_snapshot_v1(text,text,jsonb) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('state','CAPTURED_REFERENCES','operation_code',$1,'operation_revision_sha256',$2,'at',$3->'at','rules',$3->'rules','package_hash',$3->'hash',
 'scopes',jsonb_build_object('E4',plataforma.nucleo_consumo_paquete_v1('ETAPA.CONSTRUCCION',($3->>'at')::timestamptz,'{}'))) $$;

-- CASES
CREATE TRIGGER ledger_check BEFORE INSERT ON private.lf_evidence_ledger_v1 FOR EACH ROW EXECUTE FUNCTION private.fn_lf_evidence_ledger_guard_v1();
INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,manifest)
 SELECT id,'EJECUCION_PERFIL_LF','IN_PROGRESS',jsonb_build_object('orchestrator_execution_id','orchestrator-17','plan_digest',repeat('9',64),
 'capability_code',cap,'gate2_auto_materialized',true,'governed_caller_method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1')
 FROM (VALUES('EXEC-NORM-17','FACT'),('LEDGER-17','EVIDENCE_LEDGER')) t(id,cap);
INSERT INTO private.lf_orchestrator_dispatch_receipts_v1(orchestrator_execution_id,consumer_execution_id,plan_digest,capability_code,dispatch_scope)
 SELECT 'orchestrator-17',execution_id,manifest->>'plan_digest',manifest->>'capability_code',
 jsonb_build_object('producer_execution_id','EXEC-NORM-17','producer_capability_code','FACT','source_head_sha',repeat('1',40))
 FROM public.lf_operation_execution WHERE execution_id IN ('EXEC-NORM-17','LEDGER-17');
INSERT INTO public.lf_operation_contracts
 SELECT 'EJECUCION_PERFIL_LF','ACTIVE',repeat('7',64),
 jsonb_build_object('lifecycle',jsonb_build_object('domain','plataforma','normative_binding',jsonb_build_object('producer_capability','FACT'),
 'events',jsonb_build_array(jsonb_build_object('step_id','s','harness_action','PRODUCE','event_code','STEP_EVIDENCE',
 'step_contract_sha256',repeat('b',64),'producer_ref','public.lf_execution_facts_v1(text,text)',
 'producer_definition_sha256',repeat('a',64),'event_contract_sha256',repeat('c',64),
 'normative_outputs','[{"output_code":"OUTPUT","resolver_id":"readback","fact_resolver_refs":{"output_present":"fixture://artifact"}}]'::jsonb))));
SELECT public.lf_execution_admit_v1('EXEC-NORM-17')->>'outcome';
SELECT set_config('request.jwt.claims','{"role":"service_role"}',false);
-- Recorder adapter: persist only the outcome derived by the deployed D06 body.
-- The adapter supplies transport and step storage, never a verdict or observation.
CREATE FUNCTION public.lf_record_operation_step_core_v1(id0 text,event0 text) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE receipt jsonb; ep jsonb; repair jsonb; ref0 text;
BEGIN
 PERFORM set_config('request.headers',jsonb_build_object('x-lf-oidc-repository','fixture/repo','x-lf-oidc-run','123456',
   'x-lf-rpc-sha256',private.lf_sha256_jsonb_v1(jsonb_build_array(id0,event0)))::text,true);
 receipt:=public.lf_execution_transition_decide_v1(id0,'s',event0,'{"mode":"ENFORCED"}','{"evidence_payload":{}}','{}');
 ref0:=receipt->>'receipt_sha256';
 IF event0='ENTER' THEN
  ep:=jsonb_build_object('core_recorder','lf_record_operation_step_core_v1','derived_by_judge','J',
    'attempt_history',jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','BLOCKED','evidence_ref',ref0,'code',receipt#>>'{codes,0}')));
  IF receipt->>'decision'='BLOCK' THEN
   INSERT INTO public.lf_operation_execution_steps(execution_id,step_id,status,evidence_ref,evidence_payload) VALUES(id0,'s','BLOCKED',ref0,ep);
  END IF;
 ELSIF receipt->>'decision' IN ('ALLOW','ALLOW_WITH_UNDETERMINED') THEN
  UPDATE public.lf_operation_execution_steps SET status='PASS',evidence_ref=ref0,
   evidence_payload=evidence_payload||'{"trust_validation":{"valid":true}}'::jsonb WHERE execution_id=id0 AND step_id='s';
 END IF;
 repair:=public.lf_d07_recorded_step_recovery_v1(id0,'s',ref0);
 RETURN jsonb_build_object('d06',receipt,'repair',repair);
END $$;
DO $projection_tests$
DECLARE calc jsonb; r jsonb; result0 jsonb;
BEGIN
 calc:=jsonb_build_object('manifest',jsonb_build_object('rules','[{"rule_code":"U","applicability":"UNDETERMINED","disposition":{"reason":"INTEGRATION_BINDING_PENDING"}}]'::jsonb),'groups','[]'::jsonb);
 result0:=private.lf_d06_bound_report_v1(calc);
 IF result0->>'verdict' IS DISTINCT FROM 'UNDETERMINED' OR result0#>>'{unbound,0,action}' IS DISTINCT FROM 'vincular hechos' THEN RAISE EXCEPTION 'Empty scope misclassified'; END IF;
 r:='{"rule_code":"A","revision":1,"digest":"a","applicability":"SELECTED","disposition":{"groups":[{"condition_path":["a"],"disposition":"APPLICABLE_DUE"},{"condition_path":["b"],"disposition":"APPLICABLE_DUE"}]}}';
 calc:=jsonb_set(calc,'{manifest,rules}',(calc#>'{manifest,rules}')||jsonb_build_array(r));
 calc:=jsonb_set(calc,'{groups}','[{"rule_code":"A","revision":1,"digest":"a","condition_path":["a"],"calculation":"GROUP_COMPLIANT"}]');
 IF private.lf_d06_bound_report_v1(calc)->>'verdict' IS DISTINCT FROM 'UNDETERMINED' THEN RAISE EXCEPTION 'Missing group passed'; END IF;
 calc:=jsonb_set(calc,'{groups,1}','{"rule_code":"A","revision":1,"digest":"a","condition_path":["b"],"calculation":"VIOLATION"}');
 IF private.lf_d06_bound_report_v1(calc)->>'verdict' IS DISTINCT FROM 'BLOCK' THEN RAISE EXCEPTION 'Violation lost'; END IF;
 calc:=jsonb_set(calc,'{groups,1,calculation}','"GROUP_COMPLIANT"');
 IF private.lf_d06_bound_report_v1(calc)->>'verdict' IS DISTINCT FROM 'PASS' THEN RAISE EXCEPTION 'Complete scope did not pass'; END IF;
END $projection_tests$;
DO $endtoend$
DECLARE id0 text:='EXEC-NORM-17'; first0 jsonb; claimed jsonb; last0 jsonb; priorpins jsonb; faults text[]:='{}'; v jsonb; s0 text;
BEGIN
 SELECT jsonb_agg(to_jsonb(p) ORDER BY seq) INTO priorpins FROM private.lf_execution_pins_v1 p WHERE execution_id=id0;
 first0:=public.lf_record_operation_step_core_v1(id0,'ENTER');
 IF first0#>>'{d06,normative_direct,status}' IS DISTINCT FROM 'BLOCK' OR first0#>>'{d06,decision}' IS DISTINCT FROM 'BLOCK'
  OR first0#>>'{d06,live_validation,validation_report,normative,events,0,global_status}' IS DISTINCT FROM 'VIOLATION'
  OR first0#>>'{d06,live_validation,validation_report,failures,0,code}' IS DISTINCT FROM 'OUTPUT_REQUIRED'
  OR first0#>>'{repair,order,state}' IS DISTINCT FROM 'OFFERED'
 THEN RAISE EXCEPTION 'D06 BLOCK or D07 offer failed %',left(first0::text,3200); END IF;
 claimed:=public.lf_d07_recorded_step_recovery_v1(id0,'s',first0#>>'{d06,receipt_sha256}','fixture/repo','wf');
 IF claimed->>'outcome' IS DISTINCT FROM 'CLAIMED' OR claimed#>>'{repair_order,state}' IS DISTINCT FROM 'DISPATCHED'
    OR claimed#>>'{resume,execution_id}' IS DISTINCT FROM id0 THEN RAISE EXCEPTION 'Claim failed %',claimed; END IF;
 UPDATE public.pg17_subject SET artifact='informe verificado' WHERE execution_id=claimed#>>'{resume,execution_id}';
 last0:=public.lf_record_operation_step_core_v1(id0,'RETRY');
 IF last0#>>'{d06,normative_direct,status}' IS DISTINCT FROM 'PASS' OR last0#>>'{d06,decision}' IS DISTINCT FROM 'ALLOW'
  OR last0#>>'{d06,live_validation,validation_report,normative,events,0,global_status}' IS DISTINCT FROM 'UNDETERMINED'
  OR last0#>>'{repair,order,state}' IS DISTINCT FROM 'STEP_REVALIDATED' OR last0#>>'{repair,order,normative_pass}' IS DISTINCT FROM 'true'
 THEN faults:=array_append(faults,'retry'); END IF;
 FOREACH v IN ARRAY ARRAY[first0,last0] LOOP
  IF (SELECT count(DISTINCT x->>'code') FROM jsonb_array_elements(v#>'{d06,live_validation,validation_report,unbound}') x
      WHERE x->>'action'='vincular hechos')<>42 THEN faults:=array_append(faults,'unbound'); END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM private.lf_execution_transition_receipts_v1 WHERE execution_id=id0 AND
  jsonb_array_length(decision_material#>'{live_validation,validation_report,unbound}') IS DISTINCT FROM 42)
 THEN faults:=array_append(faults,'all receipt notes'); END IF;
 IF (SELECT count(*) FROM private.lf_harness_dispatch_v1 WHERE execution_id=id0 AND status='DONE')<>1
  OR (SELECT count(*) FROM private.lf_evidence_ledger_v1 WHERE execution_id=id0 AND verification_state='VERIFIED')<>2
  OR priorpins IS DISTINCT FROM (SELECT jsonb_agg(to_jsonb(p) ORDER BY seq) FROM private.lf_execution_pins_v1 p WHERE execution_id=id0)
  OR EXISTS(SELECT 1 FROM private.lf_execution_transition_receipts_v1 WHERE receipt_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(decision_material))
 THEN faults:=array_append(faults,'readback'); END IF;
 IF cardinality(faults)>0 THEN RAISE EXCEPTION 'D06 failures % %',faults,left(last0::text,2500); END IF;
END $endtoend$;
SELECT jsonb_build_object('execution_id',execution_id,'seq',seq,'event',event,'status',normative_status,'decision',decision,
 'd07',decision_material#>>'{d07_step_recovery,state}','digest',normative_calculation_digest,'receipt',receipt_sha256,
 'global',decision_material#>>'{normative_direct,events,0,global_status}',
 'unbound',jsonb_array_length(decision_material#>'{live_validation,validation_report,unbound}'))
FROM private.lf_execution_transition_receipts_v1 WHERE execution_id='EXEC-NORM-17' AND event IN ('ENTER','RETRY') ORDER BY seq;
