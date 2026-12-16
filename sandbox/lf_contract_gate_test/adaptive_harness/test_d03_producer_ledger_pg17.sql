-- D03 integration, run in the existing disposable PG17 transaction.
-- Actual published PIP, exact ledger anchor and guard, exact normative receipt
-- adapter and producer-binding candidate. Only orchestration authority and
-- the rule package/calculator boundary are explicitly local fixtures.
-- No synthetic receipt insertion in this case; no production grant.
\ir d03_fact_material_candidate.sql
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;
DO $ext$ BEGIN
 IF (SELECT n.nspname FROM pg_extension e JOIN pg_namespace n ON n.oid=e.extnamespace WHERE e.extname='pgcrypto') IS DISTINCT FROM 'extensions'
 THEN ALTER EXTENSION pgcrypto SET SCHEMA extensions; END IF;
END $ext$;
ALTER TABLE private.lf_evidence_ledger_v1
 ALTER COLUMN receipt_id SET DEFAULT gen_random_uuid(),
 ADD COLUMN capability_code text, ADD COLUMN gate_code text, ADD COLUMN receipt_kind text,
 ADD COLUMN subject_type text, ADD COLUMN subject_ref text, ADD COLUMN source_head_sha text,
 ADD COLUMN authority_ref text, ADD COLUMN provider_ref text, ADD COLUMN created_by_execution_id text,
 ADD COLUMN verified_at timestamptz;
CREATE TABLE public.lf_capability_registry(capability_code text PRIMARY KEY,status text);
CREATE TABLE public.lf_capability_current(capability_code text PRIMARY KEY,version text,manifest_sha256 text);
CREATE TABLE public.lf_capability_binding(execution_id text,capability_code text,bound_version text,bound_manifest_sha256 text,binding_state text);
CREATE TABLE private.lf_orchestrator_dispatch_receipts_v1(orchestrator_execution_id text,consumer_execution_id text,capability_code text,plan_digest text);
-- Reuse the existing writer source, not a local substitute. This source-only
-- reconciliation file has no transaction/authority seed, just the exact
-- append-only guard and anchor functions (plus their index and existing ACL).
\ir ../../../supabase/migrations/20260930133539_evidence_ledger_crossbind_hardening_v1.sql
CREATE TRIGGER trg_d03_existing_ledger_guard
 BEFORE INSERT OR UPDATE OR DELETE ON private.lf_evidence_ledger_v1
 FOR EACH ROW EXECUTE FUNCTION private.fn_lf_evidence_ledger_guard_v1();
INSERT INTO private.lf_evidence_resolver_registry_v1 VALUES
 ('LF_SUPABASE_READBACK_V1',true,'TRUSTED_PROVIDER_BOUND','SUPABASE','SUPABASE_SQL_READBACK_PLUS_DB_DIGEST');
INSERT INTO plataforma.nucleo_hechos(codigo,tipo_dato) VALUES ('execution_pinned_required_contract_preserved','boolean') ON CONFLICT DO NOTHING;
-- Typed logical input cases, independent of the normative verdict.
DO $input_shape$
DECLARE req jsonb:='["sealed_occurrence","operation_revision_pin","step_contract_pin"]';
 types0 jsonb:='{"sealed_occurrence":"object","operation_revision_pin":"sha256","step_contract_pin":"sha256"}';
 valid0 jsonb:=jsonb_build_object('sealed_occurrence','{}'::jsonb,'operation_revision_pin',repeat('a',64),'step_contract_pin',repeat('b',64));
BEGIN
 PERFORM pg_temp.ok(private.lf_harness_contract_input_shape_v1(req,types0,valid0) IS TRUE,'typed logical inputs valid');
 PERFORM pg_temp.ok(private.lf_harness_contract_input_shape_v1(req,types0,valid0-'step_contract_pin') IS FALSE,'missing required input');
 PERFORM pg_temp.ok(private.lf_harness_contract_input_shape_v1(req,types0,jsonb_set(valid0,'{sealed_occurrence}','"not an object"')) IS FALSE,'wrong input type');
 PERFORM pg_temp.ok(private.lf_harness_contract_input_shape_v1(req,types0,jsonb_set(valid0,'{operation_revision_pin}','"bad"')) IS FALSE,'malformed input digest');
 PERFORM pg_temp.ok(private.lf_harness_contract_input_shape_v1('["unknown"]',types0,valid0) IS NULL,'unsupported declaration unknown');
 PERFORM pg_temp.ok(private.lf_harness_contract_input_shape_v1(req||'["sealed_occurrence"]'::jsonb,types0,valid0) IS NULL,'duplicate requirement unknown');
 PERFORM pg_temp.ok(NOT has_function_privilege('service_role','private.lf_harness_contract_input_shape_v1(jsonb,jsonb,jsonb)','EXECUTE'),'input resolver no caller grant');
 RAISE NOTICE 'LF_D03_INPUT_SHAPE_CANDIDATE_PASS cases=7';
END $input_shape$;
-- Version transition: independently exercise real contract digest preimages
-- and the existing continuation result shape. No production verdict.
DO $version_boundary$
DECLARE prior0 jsonb; current0 jsonb; allowed0 jsonb; next0 jsonb; cont0 jsonb; event0 jsonb;
 oldcode text:='fixture-'||gen_random_uuid()::text; op0 text:='fixture-'||gen_random_uuid()::text;
BEGIN
 event0:=jsonb_build_object('step_id','fixture_step','harness_action','PRODUCE','event_code','STEP_EVIDENCE',
  'event_contract_sha256',private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())),
  'step_contract_sha256',private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())),
  'producer_ref','fixture','producer_definition_sha256',private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())));
 allowed0:=jsonb_build_object('sandbox_only',true,'production_allowed',false,'runtime_effect_enabled',false,
   'lifecycle',jsonb_build_object('domain','plataforma','version',1,'events',jsonb_build_array(event0)));
 prior0:=jsonb_build_object('operation_code',op0,'contract_code',oldcode,'contract_path','fixture/prior',
    'allowed',allowed0,'required_before_write','[]'::jsonb,'required_after_write','[]'::jsonb,'blocked','[]'::jsonb);
 prior0:=prior0||jsonb_build_object('contract_sha',private.lf_sha256_jsonb_v1(prior0),'status','SUPERSEDED');
 next0:=jsonb_set(jsonb_set(allowed0,'{lifecycle,version}','2'::jsonb),'{lifecycle,predecessor}',
  jsonb_build_object('contract_code',oldcode,'contract_sha256',prior0->>'contract_sha','version',1));
 current0:=(prior0-ARRAY['contract_sha','status'])||jsonb_build_object('contract_code',oldcode||'-next','contract_path','fixture/next','allowed',next0);
 current0:=current0||jsonb_build_object('contract_sha',private.lf_sha256_jsonb_v1(current0),'status','ACTIVE');
 cont0:=jsonb_build_object('operation_code',op0,'execution_id',gen_random_uuid()::text,'decision','SAME_EXECUTION');
 PERFORM pg_temp.ok(private.lf_harness_contract_version_transition_v1(prior0,current0,cont0) IS TRUE,'versioned preimage and current compatibility');
 PERFORM pg_temp.ok(private.lf_harness_contract_version_transition_v1(prior0,current0,cont0||'{"decision":"SUCCESSOR_REQUIRED"}') IS FALSE,'incompatible continuation denied');
 PERFORM pg_temp.ok(private.lf_harness_contract_version_transition_v1(prior0,current0,cont0||'{"decision":"ADMIT_REQUIRED"}') IS NULL,'missing admission unknown');
 PERFORM pg_temp.ok(private.lf_harness_contract_version_transition_v1(prior0,current0||jsonb_build_object('contract_sha',repeat('0',64)),cont0) IS FALSE,'changed material rejected');
 PERFORM pg_temp.ok(private.lf_harness_contract_version_transition_v1(prior0||'{"status":"ACTIVE"}',current0,cont0) IS FALSE,'prior version must be retained and superseded');
 PERFORM pg_temp.ok(NOT has_function_privilege('service_role','private.lf_harness_contract_version_transition_v1(jsonb,jsonb,jsonb)','EXECUTE'),'no caller grant');
 RAISE NOTICE 'LF_D03_VERSION_TRANSITION_PASS cases=6 fixture_only=true';
END $version_boundary$;
ALTER TABLE public.lf_operation_step_contracts ADD COLUMN IF NOT EXISTS input_required jsonb;
ALTER TABLE public.lf_operation_step_contracts ADD COLUMN IF NOT EXISTS output_payload jsonb;
INSERT INTO plataforma.nucleo_hechos(codigo,tipo_dato) VALUES ('contract_input_shape_valid','boolean') ON CONFLICT DO NOTHING;
-- Test the classification independently of admission or effect authority.
DO $effect_mode$
DECLARE a jsonb:='{"sandbox_only":true,"runtime_effect_enabled":false,"production_allowed":false,"authority_ceiling":"CONTEXT_DECLARATION_ONLY"}';
 b jsonb:='["ALL_MUTATION","RUNTIME_ADMISSION","EFFECT_AUTHORIZATION","PRODUCTION"]';
BEGIN
 PERFORM pg_temp.ok(private.lf_harness_no_effect_mode_contract_v1(a,b,false,'NO_EFFECT') IS TRUE,'exact read-only mode');
 PERFORM pg_temp.ok(private.lf_harness_no_effect_mode_contract_v1(a,b,true,'NO_EFFECT') IS FALSE,'effect stage contradiction');
 PERFORM pg_temp.ok(private.lf_harness_no_effect_mode_contract_v1(a,b,false,'EFFECT') IS FALSE,'occurrence effect contradiction');
 PERFORM pg_temp.ok(private.lf_harness_no_effect_mode_contract_v1(a,b-'ALL_MUTATION',false,'NO_EFFECT') IS FALSE,'missing prohibition');
 PERFORM pg_temp.ok(private.lf_harness_no_effect_mode_contract_v1(a||'{"production_allowed":true}',b,false,'NO_EFFECT') IS FALSE,'production contradiction');
 PERFORM pg_temp.ok(private.lf_harness_no_effect_mode_contract_v1(a-'authority_ceiling',b,false,'NO_EFFECT') IS NULL,'unsupported declaration unknown');
 PERFORM pg_temp.ok(private.lf_harness_no_effect_mode_contract_v1(a||'{"runtime_effect_enabled":"false"}',b,false,'NO_EFFECT') IS NULL,'wrong declaration type');
 PERFORM pg_temp.ok(NOT has_function_privilege('service_role','private.lf_harness_no_effect_mode_contract_v1(jsonb,jsonb,boolean,text)','EXECUTE'),'no effect resolver grant');
 RAISE NOTICE 'LF_D03_EFFECT_MODE_CANDIDATE_PASS cases=8';
END $effect_mode$;
ALTER TABLE public.lf_operation_contracts ADD COLUMN IF NOT EXISTS blocked jsonb;
INSERT INTO plataforma.nucleo_hechos(codigo,tipo_dato) VALUES ('operation_effect_mode_contract_valid','boolean') ON CONFLICT DO NOTHING;
-- Reuse the existing isolated calculator boundary; the condition itself is
-- evaluated by the published Núcleo AST evaluator. No live package attestation.
CREATE OR REPLACE FUNCTION plataforma.nucleo_consumo_decision_calcular_v1(p_nodo text,p_fecha timestamptz,p_contexto jsonb,p_ocurrencia jsonb,p_observaciones jsonb)
RETURNS jsonb LANGUAGE sql STABLE AS $calc$
 SELECT jsonb_build_object('status',CASE
  WHEN p_observaciones#>'{0,facts,execution_pinned_required_contract_preserved}' IS NULL THEN 'UNDETERMINED'
  WHEN plataforma.nucleo_eval_v1('{"op":"=","izq":{"hecho":"execution_pinned_required_contract_preserved"},"der":{"lit":true}}'::jsonb,
    p_observaciones#>'{0,facts}')='true'::jsonb THEN 'CALCULATED_COMPLIANT' ELSE 'VIOLATION' END,
  'manifest',jsonb_build_object('schema_version','NUCLEO_PACKAGE_MANIFEST_V1','domain','plataforma','rules',jsonb_build_array(
   jsonb_build_object('rule_code','FIXTURE_PIN_PRESERVED','revision',1,'digest',repeat('a',64),'applicability','SELECTED',
    'disposition',jsonb_build_object('groups',jsonb_build_array(jsonb_build_object('disposition','APPLICABLE_DUE',
      'condition_path','[]'::jsonb,'required_facts','["execution_pinned_required_contract_preserved"]'::jsonb,
      'fact_resolver_refs','{"execution_pinned_required_contract_preserved":"fixture/pip/pin-preserved"}'::jsonb)))))),
  'package_digest',repeat('b',64),'calculation_digest',repeat('c',64),'effect_authority',false)
$calc$;
-- Pause only previously seeded local fixture executions and restore
-- immediately after qualifying the actual atomic release.
CREATE TEMP TABLE d03_release_fixture_active AS
 SELECT e.execution_id,e.status FROM public.lf_operation_execution e
 WHERE e.status='IN_PROGRESS' AND EXISTS(
 SELECT 1 FROM private.lf_execution_transition_receipts_v1 r
 WHERE r.execution_id=e.execution_id AND r.decision_material#>>'{occurrence_binding,phase}'='PREPARED');
UPDATE public.lf_operation_execution e SET status='COMPLETED'
 FROM d03_release_fixture_active f WHERE e.execution_id=f.execution_id;
\ir d03_generic_materializer_candidate.sql
UPDATE public.lf_operation_execution e SET status=f.status
 FROM d03_release_fixture_active f WHERE e.execution_id=f.execution_id;
DROP TABLE d03_release_fixture_active;
DO $flow$
DECLARE e text:='EXEC-D03-'||gen_random_uuid()::text; le text:='EXEC-LEDGER-'||gen_random_uuid()::text;
 orch text:='EXEC-ORCH-'||gen_random_uuid()::text; cap text:='FIXTURE_D03_PRODUCER';
 plan text:=private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid()));
 revision text:=substr(private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())),1,40);
 d jsonb; completion_d jsonb; completion_prep jsonb; completion_out jsonb; post_refs jsonb; post_digests jsonb;
 prep jsonb; material jsonb; reread jsonb; anchor jsonb; again jsonb; r jsonb; ref0 text;
 auth jsonb:=jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1','request_sha256',private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())));
 check_auth jsonb; source_ref text; n int:=0;
 input_material jsonb; input_anchor jsonb; input_proof jsonb; input_ref text;
BEGIN
 INSERT INTO public.lf_capability_registry VALUES(cap,'ACTIVE'),('EVIDENCE_LEDGER','ACTIVE');
 INSERT INTO public.lf_capability_current VALUES('EVIDENCE_LEDGER','fixture',plan);
 INSERT INTO public.lf_capability_binding VALUES(le,'EVIDENCE_LEDGER','fixture',plan,'BOUND');
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
 VALUES(e,'OP_GENERICA','PERFIL',e,'fixture','profiles/fixture','IN_PROGRESS',
   jsonb_build_object('executor_mode','GPT_NATIVE','capability_code',cap,'orchestrator_execution_id',orch,'plan_digest',plan)),
 (le,'OP_GENERICA','CAPABILITY',le,'fixture','fixture/ledger','IN_PROGRESS',
   jsonb_build_object('capability_code','EVIDENCE_LEDGER','orchestrator_execution_id',orch,'plan_digest',plan));
 INSERT INTO public.lf_operation_execution_steps VALUES(e,0,'init_execution','STEP_CLEAN_PASS','fixture://init','{}');
 UPDATE public.lf_operation_step_contracts SET input_required='["sealed_occurrence","operation_revision_pin","step_contract_pin"]'::jsonb,
 output_payload='{"normative_fact_material":"object","effect_authority":false}'::jsonb
 WHERE operation_code='OP_GENERICA' AND step_id='init_execution';
 UPDATE public.lf_operation_contracts SET allowed=allowed||'{"sandbox_only":true,"runtime_effect_enabled":false,"production_allowed":false,"authority_ceiling":"CONTEXT_DECLARATION_ONLY"}'::jsonb,
 blocked='["ALL_MUTATION","RUNTIME_ADMISSION","EFFECT_AUTHORIZATION","PRODUCTION"]'::jsonb
 WHERE operation_code='OP_GENERICA' AND contract_code='CONTRACT-OP';
 PERFORM public.lf_execution_admit_v1(e);
 d:=jsonb_build_object('step_id','init_execution','harness_action','ADMIT','event_code','EXECUTION_REGISTERED',
  'event_contract_sha256',(SELECT contract_sha256 FROM private.lf_event_type_contracts_v2 WHERE event_type='EXECUTION_REGISTERED'),
  'step_contract_sha256',(private.lf_execution_pin_current_v1(e,'STEP_CONTRACT_SET')).pin_payload->'steps'->>'init_execution',
  'producer_ref','public.lf_execution_facts_v1(text,text)',
  'producer_definition_sha256',encode(sha256(convert_to(pg_get_functiondef('public.lf_execution_facts_v1(text,text)'::regprocedure),'UTF8')),'hex'),
  'normative_outputs',jsonb_build_array(jsonb_build_object('output_code','HARNESS_FACTS','resolver_id','LF_SUPABASE_READBACK_V1',
    'fact_resolver_refs','{"execution_pinned_required_contract_preserved":"fixture/pip/pin-preserved"}'::jsonb)));
 d:=jsonb_set(d,'{normative_outputs}',(d->'normative_outputs')||jsonb_build_array(jsonb_build_object(
   'output_code','INPUT_SHAPE','resolver_id','LF_SUPABASE_READBACK_V1',
   'fact_resolver_refs',jsonb_build_object('contract_input_shape_valid','supabase://private/lf_harness_contract_input_shape_v1#resolved/contract_input_shape_valid'),
   'fact_resolver_definition_sha256',jsonb_build_object('contract_input_shape_valid',
     encode(sha256(convert_to(pg_get_functiondef('private.lf_harness_contract_input_shape_v1(jsonb,jsonb,jsonb)'::regprocedure),'UTF8')),'hex')))));
 d:=jsonb_set(d,'{normative_outputs}',(d->'normative_outputs')||jsonb_build_array(jsonb_build_object(
   'output_code','EFFECT_MODE','resolver_id','LF_SUPABASE_READBACK_V1',
   'fact_resolver_refs',jsonb_build_object('operation_effect_mode_contract_valid','supabase://private/lf_harness_no_effect_mode_contract_v1#resolved/operation_effect_mode_contract_valid'),
   'fact_resolver_definition_sha256',jsonb_build_object('operation_effect_mode_contract_valid',
     encode(sha256(convert_to(pg_get_functiondef('private.lf_harness_no_effect_mode_contract_v1(jsonb,jsonb,boolean,text)'::regprocedure),'UTF8')),'hex')))));
 SELECT jsonb_object_agg(fact,'supabase://'||replace(split_part(sig,'(',1),'.','/')||'#resolved/'||fact),
        jsonb_object_agg(fact,encode(sha256(convert_to(pg_get_functiondef(to_regprocedure(sig)),'UTF8')),'hex'))
 INTO post_refs,post_digests FROM (VALUES
 ('contract_required_output_valid','private.lf_harness_required_output_v1(jsonb,jsonb)'),
 ('contract_canonical_vocabulary_and_binding_valid','private.lf_harness_contract_boundary_readback_v1(text,text,text,text)'),
 ('contract_structured_output_quality_separated','private.lf_harness_contract_boundary_readback_v1(text,text,text,text)')) q(fact,sig);
 INSERT INTO plataforma.nucleo_hechos(codigo,tipo_dato) SELECT k,'boolean' FROM jsonb_object_keys(post_refs) k ON CONFLICT DO NOTHING;
 completion_d:=(d-'normative_outputs')||jsonb_build_object('harness_action','COMPLETE','event_code','STEP_EVIDENCE',
  'event_contract_sha256',(SELECT contract_sha256 FROM private.lf_event_type_contracts_v2 WHERE event_type='STEP_EVIDENCE'),
  'normative_outputs',jsonb_build_array(jsonb_build_object('output_code','POST_BOUNDARY','resolver_id','LF_SUPABASE_READBACK_V1',
   'source_action','ADMIT','fact_resolver_refs',post_refs,'fact_resolver_definition_sha256',post_digests)));
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d,completion_d)) WHERE contract_code='CONTRACT-OP';
 prep:=public.lf_execution_transition_decide_v1(e,'init_execution','ADMIT',auth);
 PERFORM pg_temp.ok(prep#>>'{occurrence_binding,phase}'='PREPARED' AND prep#>>'{occurrence,effect_scope}'='NO_EFFECT','D03 prepared '||prep::text);
 -- Test provider signature preflight, before lookup or PIP invocation.
 r:=private.lf_harness_prepare_fact_material_candidate_v1(NULL,'init_execution','ADMIT',prep->>'receipt_sha256','HARNESS_FACTS');
 PERFORM pg_temp.ok(r->>'reason'='FACT_MATERIAL_INPUT_SHAPE_INVALID' AND r->'material'='null'::jsonb,'D03 required execution');n:=n+1;
 r:=private.lf_harness_prepare_fact_material_candidate_v1(e,' ','ADMIT',prep->>'receipt_sha256','HARNESS_FACTS');
 PERFORM pg_temp.ok(r->>'reason'='FACT_MATERIAL_INPUT_SHAPE_INVALID','D03 empty step');n:=n+1;
 r:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution',NULL,prep->>'receipt_sha256','HARNESS_FACTS');
 PERFORM pg_temp.ok(r->>'reason'='FACT_MATERIAL_INPUT_SHAPE_INVALID','D03 required action');n:=n+1;
 r:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT','not-a-digest','HARNESS_FACTS');
 PERFORM pg_temp.ok(r->>'reason'='FACT_MATERIAL_INPUT_SHAPE_INVALID','D03 malformed seal digest');n:=n+1;
 r:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256','');
 PERFORM pg_temp.ok(r->>'reason'='FACT_MATERIAL_INPUT_SHAPE_INVALID','D03 required output');n:=n+1;
 r:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',repeat('0',64),'HARNESS_FACTS');
 PERFORM pg_temp.ok(r->>'reason'='FACT_MATERIAL_OCCURRENCE_UNRESOLVED','D03 wrong occurrence '||r::text);n:=n+1;
 r:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256','UNDECLARED');
 PERFORM pg_temp.ok(r->>'reason'='FACT_MATERIAL_OUTPUT_NOT_UNIQUE','D03 wrong output '||r::text);n:=n+1;
 material:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256','HARNESS_FACTS');
 PERFORM pg_temp.ok(material->>'state'='MATERIAL_PREPARED'
  AND material#>'{material,facts,execution_pinned_required_contract_preserved,value}'='true'::jsonb
  AND material->>'provider_readback_verified'='false' AND material->>'effect_authority'='false'
  AND material->>'persisted'='false','D03 read-only producer '||material::text);n:=n+1;
 r:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256','INPUT_SHAPE');
 PERFORM pg_temp.ok(r->>'state'='MATERIAL_PREPARED'
  AND r#>'{material,facts,contract_input_shape_valid,value}'='true'::jsonb
  AND r->>'fact_authority_verified'='false' AND r->>'effect_authority'='false',
  'D03 input schema producer reads exact sealed occurrence and contract '||r::text);
 input_material:=r;
 r:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256','EFFECT_MODE');
 PERFORM pg_temp.ok(r->>'state'='MATERIAL_PREPARED'
  AND r#>'{material,facts,operation_effect_mode_contract_valid,value}'='true'::jsonb
  AND r->>'fact_authority_verified'='false' AND r->>'effect_authority'='false',
  'D03 effect mode reads exact declared contract and sealed occurrence '||r::text);
 -- Re-read the exact material and recompute digest from actual returned bytes,
 -- rather than provide a caller-supplied positive fact. Authority remains local.
 reread:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256','HARNESS_FACTS');
 PERFORM pg_temp.ok(reread=material AND encode(extensions.digest(convert_to((material->'material')::text,'UTF8'),'sha256'),'hex')=material->>'subject_sha256',
  'D03 provider material readback');n:=n+1;
 completion_prep:=public.lf_execution_transition_decide_v1(e,'init_execution','COMPLETE',auth);
 completion_out:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','COMPLETE',completion_prep->>'receipt_sha256','POST_BOUNDARY');
 PERFORM pg_temp.ok(completion_out->>'reason'='FACT_MATERIAL_PREDECESSOR_UNRESOLVED','no future or missing predecessor accepted');
 RAISE NOTICE 'LF_D03_POST_PRODUCTION_NEGATIVE_PASS cases=1';
 source_ref:=prep#>>'{occurrence,event_id}';
 check_auth:=jsonb_build_object('provider_readback_verified',true,'digest_recomputed',true,'fixture_authority_only',true);
 BEGIN
  PERFORM public.fn_lf_evidence_ledger_anchor_v1(e,cap,'ADMIT','NORMATIVE_FACT_MATERIAL','HARNESS_OCCURRENCE',source_ref,
    material->>'subject_sha256',revision,prep#>>'{occurrence,authority_receipt_ref}','LF_SUPABASE_READBACK_V1',
    'SUPABASE','supabase://public/lf_operation_execution/'||e,'SUPABASE_SQL_READBACK_PLUS_DB_DIGEST','VERIFIED',check_auth,
    jsonb_build_object('normative_fact_material',material->'material'),le);
  RAISE EXCEPTION 'D03_MISSING_DISPATCH_NOT_DENIED';
 EXCEPTION WHEN OTHERS THEN PERFORM pg_temp.ok(SQLERRM='BLOCK_LF_EVIDENCE_LEDGER_DISPATCH_RECEIPT_MISSING','D03 actual ledger guard '||SQLERRM);END;n:=n+1;
 INSERT INTO private.lf_orchestrator_dispatch_receipts_v1 VALUES(orch,le,'EVIDENCE_LEDGER',plan);
 -- Group 1: bind its own evidence, not the PIN_PRESERVED receipt.
 -- The dispatch and authority remain local fixtures; do not promote the rule.
 PERFORM pg_temp.ok(input_material=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256','INPUT_SHAPE'), 'D03 group1 deterministic readback');
 input_anchor:=public.fn_lf_evidence_ledger_anchor_v1(e,cap,'ADMIT','NORMATIVE_FACT_MATERIAL','HARNESS_OCCURRENCE',source_ref,
    input_material->>'subject_sha256',revision,prep#>>'{occurrence,authority_receipt_ref}','LF_SUPABASE_READBACK_V1',
    'SUPABASE','supabase://public/lf_operation_execution/'||e,'SUPABASE_SQL_READBACK_PLUS_DB_DIGEST','VERIFIED',check_auth,
    jsonb_build_object('normative_fact_material',input_material->'material'),le);
 PERFORM pg_temp.ok(input_anchor->>'decision'='ANCHORED' AND input_anchor->>'verification_state'='VERIFIED'
  AND EXISTS(SELECT 1 FROM private.lf_evidence_ledger_v1 x WHERE x.receipt_id=(input_anchor->>'receipt_id')::uuid
    AND x.subject_sha256=input_material->>'subject_sha256' AND x.receipt_payload->'normative_fact_material'=input_material->'material'), 'D03 group1 ledger readback '||input_anchor::text);
 input_ref:='supabase://private/lf_evidence_ledger_v1/'||(input_anchor->>'receipt_id')||'#'||(input_anchor->>'receipt_sha256');
 input_proof:=private.lf_harness_fact_receipt_binding_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',input_ref);
 PERFORM pg_temp.ok(input_proof->>'state'='PRODUCER_MATERIAL_BOUND'
  AND input_proof->>'subject_sha256'=input_material->>'subject_sha256'
  AND input_proof->>'fact_authority_verified'='false' AND input_proof->>'effect_authority'='false', 'D03 group1 exact receipt binding '||input_proof::text);
 -- Validate after the real anchor was read back. No output fact is
 -- included in the material whose own receipt supplies the evidence.
 DECLARE
  declaration0 constant jsonb:='{"normative_fact_material":"object","effect_authority":false}'::jsonb;
  observed0 jsonb;
 BEGIN
  SELECT jsonb_build_object('normative_fact_material',x.receipt_payload->'normative_fact_material',
                            'effect_authority',input_material->'effect_authority')
    INTO STRICT observed0 FROM private.lf_evidence_ledger_v1 x
   WHERE x.receipt_id=(input_anchor->>'receipt_id')::uuid
     AND x.receipt_sha256=input_anchor->>'receipt_sha256'
     AND x.subject_sha256=input_proof->>'subject_sha256';
  PERFORM pg_temp.ok(private.lf_harness_required_output_v1(declaration0,observed0) IS TRUE,'D03 actual readback shape');
  PERFORM pg_temp.ok(private.lf_harness_required_output_v1(declaration0,NULL) IS NULL,'D03 not yet produced');
  PERFORM pg_temp.ok(private.lf_harness_required_output_v1(declaration0||'{"unknown":"text"}',observed0) IS NULL,'D03 unknown declaration');
  PERFORM pg_temp.ok(private.lf_harness_required_output_v1(declaration0,observed0-'normative_fact_material') IS FALSE,'D03 missing material');
  PERFORM pg_temp.ok(private.lf_harness_required_output_v1(declaration0,observed0||'{"normative_fact_material":[]}') IS FALSE,'D03 wrong material type');
  PERFORM pg_temp.ok(private.lf_harness_required_output_v1(declaration0,observed0-'effect_authority') IS FALSE,'D03 missing mode');
  PERFORM pg_temp.ok(private.lf_harness_required_output_v1(declaration0,observed0||'{"effect_authority":"false"}') IS FALSE,'D03 no string coercion');
  PERFORM pg_temp.ok(private.lf_harness_required_output_v1(declaration0,observed0||'{"effect_authority":true}') IS FALSE,'D03 effect mismatch');
  RAISE NOTICE 'LF_D03_REQUIRED_OUTPUT_READBACK_PASS cases=8 normative_promotion=false';
 END;
 RAISE NOTICE 'LF_D03_INPUT_SHAPE_RECEIPT_BINDING_PASS cases=3 fixture_only=true normative_promotion=false effect_authority=false';
 anchor:=public.fn_lf_evidence_ledger_anchor_v1(e,cap,'ADMIT','NORMATIVE_FACT_MATERIAL','HARNESS_OCCURRENCE',source_ref,
    material->>'subject_sha256',revision,prep#>>'{occurrence,authority_receipt_ref}','LF_SUPABASE_READBACK_V1',
    'SUPABASE','supabase://public/lf_operation_execution/'||e,'SUPABASE_SQL_READBACK_PLUS_DB_DIGEST','VERIFIED',check_auth,
    jsonb_build_object('normative_fact_material',material->'material'),le);
 PERFORM pg_temp.ok(anchor->>'decision'='ANCHORED' AND anchor->>'verification_state'='VERIFIED'
  AND EXISTS(SELECT 1 FROM private.lf_evidence_ledger_v1 x WHERE x.receipt_id=(anchor->>'receipt_id')::uuid
   AND x.receipt_sha256=anchor->>'receipt_sha256' AND x.created_by_execution_id=le
   AND x.subject_sha256=material->>'subject_sha256' AND x.receipt_payload->'normative_fact_material'=material->'material'),
  'D03 actual ledger anchor and readback '||anchor::text);n:=n+1;
 again:=public.fn_lf_evidence_ledger_anchor_v1(e,cap,'ADMIT','NORMATIVE_FACT_MATERIAL','HARNESS_OCCURRENCE',source_ref,
    material->>'subject_sha256',revision,prep#>>'{occurrence,authority_receipt_ref}','LF_SUPABASE_READBACK_V1',
    'SUPABASE','supabase://public/lf_operation_execution/'||e,'SUPABASE_SQL_READBACK_PLUS_DB_DIGEST','VERIFIED',check_auth,
    jsonb_build_object('normative_fact_material',material->'material'),le);
 PERFORM pg_temp.ok(again->>'decision'='IDEMPOTENT_REPLAY' AND again->>'receipt_id'=anchor->>'receipt_id','D03 actual ledger replay');n:=n+1;
 ref0:='supabase://private/lf_evidence_ledger_v1/'||(anchor->>'receipt_id')||'#'||(anchor->>'receipt_sha256');
 r:=public.lf_execution_transition_decide_v1(e,'init_execution','ADMIT',
   auth||jsonb_build_object('event_id',source_ref), '{"execution_pinned_required_contract_preserved":false}',jsonb_build_object('actual',ref0));
 PERFORM pg_temp.ok(r#>>'{normative_direct,producer_binding_receipts,0,state}'='PRODUCER_MATERIAL_BOUND'
  AND r#>>'{normative_direct,status}'='CALCULATED_COMPLIANT'
  AND r#>>'{normative_direct,caller_facts_used}'='false'
  AND r->>'effect_authority'='false'
  AND r#>>'{occurrence_binding,occurrence_authority_verified}'='false',
  'D03 actual material consumed by normative receipt adapter '||r::text);n:=n+1;
 DECLARE boundary0 jsonb;
 BEGIN
  boundary0:=private.lf_harness_contract_boundary_readback_v1(e,'init_execution','ADMIT',r->>'receipt_sha256');
  PERFORM pg_temp.ok(boundary0->'event_version_preserved' IS NOT DISTINCT FROM 'true'::jsonb,'D03 pinned event '||coalesce(boundary0::text,'absent'));
  PERFORM pg_temp.ok(boundary0->'event_and_consumer_bound' IS NOT DISTINCT FROM 'true'::jsonb,'D03 vocabulary and binding');
  PERFORM pg_temp.ok(boundary0->'separate_calculation_observed' IS NOT DISTINCT FROM 'true'::jsonb,'D03 separate calculation '||boundary0::text);
  PERFORM pg_temp.ok(private.lf_harness_contract_boundary_readback_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256') IS NULL,'D03 prepared is not evaluated');
  PERFORM pg_temp.ok(private.lf_harness_contract_boundary_readback_v1(e,'init_execution','ADMIT',anchor->>'receipt_sha256') IS NULL,'D03 transport is not judgment');
  PERFORM pg_temp.ok(private.lf_harness_contract_boundary_readback_v1(e,'init_execution','OTHER',r->>'receipt_sha256') IS NULL,'D03 wrong event');
  PERFORM pg_temp.ok(private.lf_harness_contract_boundary_readback_v1(e||'-other','init_execution','ADMIT',r->>'receipt_sha256') IS NULL,'D03 wrong execution');
  RAISE NOTICE 'LF_D03_CONTRACT_BOUNDARY_READBACK_PASS cases=7 package_authority=fixture normative_promotion=false';
 END;
 completion_prep:=public.lf_execution_transition_decide_v1(e,'init_execution','COMPLETE',auth);
 PERFORM pg_temp.ok(completion_prep#>>'{occurrence_binding,phase}'='PREPARED','completion occurrence sealed '||completion_prep::text);
 completion_out:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','COMPLETE',completion_prep->>'receipt_sha256','POST_BOUNDARY');
 PERFORM pg_temp.ok(completion_out->>'state'='MATERIAL_PREPARED' AND completion_out->>'effect_authority'='false',
   'post boundary material from earlier calculation '||completion_out::text);
 PERFORM pg_temp.ok((SELECT count(*) FROM jsonb_each(completion_out#>'{material,facts}') x WHERE x.value->'value'='true'::jsonb)=3,
   'post facts positive only from exact predecessor');
 PERFORM pg_temp.ok((SELECT count(*) FROM jsonb_each(completion_out#>'{material,source_receipts}') x
   WHERE x.value->>'transition_receipt_sha256'=r->>'receipt_sha256')=3,'post facts source bound');
 RAISE NOTICE 'LF_D03_POST_PRODUCTION_ADAPTER_PASS cases=4 fixture_only=true effect_authority=false';
 BEGIN
  UPDATE private.lf_evidence_ledger_v1 SET subject_sha256=repeat('0',64) WHERE receipt_id=(anchor->>'receipt_id')::uuid;
  RAISE EXCEPTION 'D03_LEDGER_MUTATION_NOT_DENIED';
 EXCEPTION WHEN OTHERS THEN PERFORM pg_temp.ok(SQLERRM='BLOCK_LF_EVIDENCE_LEDGER_APPEND_ONLY','D03 append-only '||SQLERRM);END;n:=n+1;
 PERFORM pg_temp.ok(NOT has_function_privilege('service_role','private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)','EXECUTE'),
  'D03 no new caller grant');n:=n+1;
 -- Same exact producer, a declared but unknown value must not become false or
 -- positive. Reprepare after the changed declaration, never reuse an old seal.
 d:=jsonb_set(d,'{normative_outputs,0,fact_resolver_refs}','{"d03_unknown_fact":"fixture/unknown"}'::jsonb);
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d)) WHERE contract_code='CONTRACT-OP';
 r:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256','HARNESS_FACTS');
 PERFORM pg_temp.ok(r->>'reason'='FACT_MATERIAL_OCCURRENCE_DRIFT','D03 drift denies replay '||r::text);n:=n+1;
 prep:=public.lf_execution_transition_decide_v1(e,'init_execution','ADMIT',auth);
 r:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256','HARNESS_FACTS');
 PERFORM pg_temp.ok(r->>'reason'='FACT_MATERIAL_VALUE_UNDETERMINED' AND r->'material'='null'::jsonb,'D03 unknown stays unknown '||r::text);n:=n+1;
 RAISE NOTICE 'LF_D03_PRODUCER_LEDGER_INTEGRATION_PASS cases=% producer=published_readback ledger=published_anchor_and_guard package_authority=fixture effect_authority=false',n;
END $flow$;
