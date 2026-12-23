-- Disposable native PG17 only, rolled back. Real admission, snapshot, planner,
-- validator, transition, recorder and D07. Only the stage context and the
-- currentness of the operation qualification are fixtures.
UPDATE plataforma.config_global SET config_value='3' WHERE scope='NUCLEO' AND config_key='D07_REPAIR_MAX_ATTEMPTS';
UPDATE private.lf_harness_deadline_policy_v1 SET max_idle=interval '10 minutes';
CREATE OR REPLACE FUNCTION private.lf_step_stage_v1(p_operation_code text,p_step_id text) RETURNS text
LANGUAGE sql STABLE AS $$ SELECT CASE p_step_id WHEN 'execute_profile' THEN 'E4' WHEN 'input_validate' THEN 'E5' ELSE 'E1' END $$;
DELETE FROM public.lf_operation_step_judge_bindings WHERE operation_code='EJECUCION_PERFIL_LF';
DELETE FROM public.lf_operation_judges WHERE operation_code='EJECUCION_PERFIL_LF';
DELETE FROM public.lf_operation_step_contracts WHERE operation_code='EJECUCION_PERFIL_LF';
DELETE FROM public.lf_operation_steps WHERE operation_code='EJECUCION_PERFIL_LF';
DELETE FROM public.lf_operation_contracts WHERE operation_code='EJECUCION_PERFIL_LF';
INSERT INTO public.lf_operation_registry(operation_code,version,status,source_repo,source_paths,applies_to_asset_type,lifecycle_state_code)
 SELECT 'EJECUCION_PERFIL_LF','v1','ACTIVE','fixture/repo','[]','PERFIL','OP_ACTIVE'
 WHERE NOT EXISTS(SELECT 1 FROM public.lf_operation_registry WHERE operation_code='EJECUCION_PERFIL_LF');
INSERT INTO public.lf_operation_steps(operation_code,step_order,step_id,evidence_required,source_path,execution_order)
 VALUES('EJECUCION_PERFIL_LF',40,'input_validate','PG17 only','fixture',40),
       ('EJECUCION_PERFIL_LF',50,'execute_profile','PG17 only','fixture',50),
       ('EJECUCION_PERFIL_LF',60,'output_validate','PG17 only','fixture',60);
INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,contract_code,purpose,blocking_code,mini_judge_code,output_payload,status)
 SELECT operation_code,step_id,step_order,execution_order,'P4_STEP','PG17','STOP','FIXTURE','{}','ACTIVE_ENFORCEMENT' FROM public.lf_operation_steps WHERE operation_code='EJECUCION_PERFIL_LF';
INSERT INTO public.lf_operation_judges(operation_code,judge_code,judge_path,pass_if,fail_if,result_values,status)
 VALUES('EJECUCION_PERFIL_LF','RS_JUDGE','fixture','[]','[]','["STEP_PASS_WITH_EVIDENCE","FAIL","RETURN_TO_ROUTER"]','ACTIVE_ENFORCEMENT');
INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,judge_code,clean_result_value,blocked_result_value,return_result_value)
 SELECT operation_code,step_order,step_id,'RS_JUDGE','STEP_PASS_WITH_EVIDENCE','FAIL','RETURN_TO_ROUTER' FROM public.lf_operation_steps WHERE operation_code='EJECUCION_PERFIL_LF';
INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,status,allowed,contract_sha)
 SELECT 'EJECUCION_PERFIL_LF','RS_CONTRACT','fixture','ACTIVE_ENFORCEMENT',jsonb_build_object('lifecycle',jsonb_build_object('domain','plataforma',
  'recorder',jsonb_build_object('mode','ENFORCED','scope','GATE2_OIDC','from','2026-01-01T00:00:00Z'),
  'events',jsonb_build_array(jsonb_build_object('step_id','input_validate'),jsonb_build_object('step_id','execute_profile')))),repeat('e',64);

CREATE OR REPLACE FUNCTION public.lf_qualification_current_v1(p_subject_type text,p_subject_code text,p_revision_sha256 text) RETURNS boolean
LANGUAGE sql STABLE AS $$ SELECT p_subject_type='OPERATION' AND p_subject_code='EJECUCION_PERFIL_LF' $$;
ALTER FUNCTION public.lf_execution_stage_context_v1(text,text,text) RENAME TO rs_original_context;
CREATE FUNCTION public.lf_execution_stage_context_v1(p_execution_id text,p_step_id text,p_event text DEFAULT NULL)
RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT CASE WHEN p_execution_id NOT LIKE 'ZZT-RS-%' THEN public.rs_original_context(p_execution_id,p_step_id,p_event)
 ELSE jsonb_build_object('state','PRESENT','execution_id',p_execution_id,'operation_code','EJECUCION_PERFIL_LF','domain','plataforma',
 'operation_revision_sha256',public.lf_operation_revision_sha256_v1('EJECUCION_PERFIL_LF'),
 'stage',jsonb_build_object('contract_sha256',repeat('b',64),'contract_code','P4_STEP','step_id',p_step_id,
   'lifecycle_stage',private.lf_step_stage_v1('EJECUCION_PERFIL_LF',p_step_id)),
 'event',jsonb_build_object('state','PRESENT','contract_ref','fixture/p4','event_code','P4_EVENT','contract_sha256',repeat('c',64),'contract_version',1),
 'harness',jsonb_build_object('lifecycle_contract_state','DECLARED','step_contract_pin_match',true,
   'producer_binding',jsonb_build_object('state','DECLARATION_VERIFIED'))) END
$$;
CREATE FUNCTION pg_temp.rs_open(id text) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE r jsonb; owner0 jsonb:=jsonb_build_object('lane','CLAUDE_NATIVE','owner',id);
BEGIN
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_path,target_repo,status,manifest,created_by_execution_id,idempotency_key,request_sha256)
 VALUES(id,'EJECUCION_PERFIL_LF','PERFIL',id,'fixture/'||id,'fixture/repo','IN_PROGRESS',
  '{"executor_mode":"CLAUDE_NATIVE","executor_provider":"ANTHROPIC_CLAUDE_NATIVE","gate2_auto_materialized":true,"governed_caller_method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","caller_repository":"fixture/repo","caller_workflow_ref":"fixture/repo/.github/workflows/example.yml@refs/heads/main"}',
  id,id,repeat('d',64));
 r:=public.lf_execution_admit_v1(id,'{}');
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
  SELECT id,'OWNER_LANE','CLAUDE_NATIVE',private.lf_sha256_jsonb_v1(owner0),jsonb_build_object('owner',id),'E1'
  WHERE NOT EXISTS(SELECT 1 FROM private.lf_execution_pins_v1 WHERE execution_id=id AND pin_kind='OWNER_LANE');
 RETURN r;
END $$;
CREATE FUNCTION pg_temp.rs_record(id text,s text,p jsonb) RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.lf_record_operation_step_core_v1(id,s,'fixture/'||s,p,id,'EJECUCION_PERFIL_LF','PERFIL','ACTIVE_ENFORCEMENT',
  'ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT','{"valid":true,"server_assertions":[],"server_hard_fails":[]}',false,'RS_PG17')
$$;
CREATE FUNCTION pg_temp.rs_skill(id text,state0 text,tampered boolean DEFAULT false) RETURNS void LANGUAGE sql AS $$
 INSERT INTO public.lf_skill_invocation_v1(skill_run_id,parent_execution_id,status,skill_code) VALUES(id||state0||tampered,id,state0,'SKILL_A');
 INSERT INTO public.lf_profile_skill_selection_receipt_v1(skill_run_id,parent_execution_id,skill_code,selection_evidence,selection_sha256)
  VALUES(id||state0||tampered,id,'SKILL_A','{"fixture":true}',CASE WHEN tampered THEN repeat('0',64) ELSE encode(sha256(convert_to('{"fixture": true}','UTF8')),'hex') END);
$$;
SET LOCAL request.jwt.claims='{"role":"service_role"}';
SET LOCAL request.headers='{"x-lf-oidc-repository":"fixture/repo","x-lf-oidc-run":"123456","x-lf-rpc-sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}';
INSERT INTO public.lf_qualification_receipts
 SELECT gen_random_uuid(),component_type,component_code,'LF_COMPONENT_QUALIFICATION_V1',revision_sha256,contract_sha256,'FIXTURE',NULL,now()
 FROM private.lf_component_revisions_v1 WHERE component_code='required_skills_completed';
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status) VALUES('fixture-rs','P4_FIXTURE','CAPABILITY','rs','IN_PROGRESS');
INSERT INTO private.lf_component_activations_v1(component_type,component_code,consumer_scope,revision_sha256,qualification_id,promotion_execution_id)
 SELECT subject_type,subject_code,'MODULO.D06',revision_sha256,qualification_id,'fixture-rs' FROM public.lf_qualification_receipts WHERE subject_code='required_skills_completed';

-- The real bridge and late reconciliation around the real recorder: only their
-- neighbours outside this rule are fixtures.
DROP FUNCTION IF EXISTS public.lf_input_family_claims_gate_for_run_v1(text,jsonb),public.lf_profile_ig_open_work_v1(text),
 public.lf_profile_step50_rule_effect_guard_v1(text,jsonb),public.lf_record_profile_execution_step_v1(text,text,text,jsonb,text),
 public.lf_profile_execution_plan_for_run_v1(text,jsonb),public.lf_profile_native_spec_contract_v1(text,text,text);
CREATE FUNCTION public.lf_input_family_claims_gate_for_run_v1(text,jsonb) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"status":"NOT_REQUIRED"}'::jsonb $$;
CREATE FUNCTION public.lf_profile_ig_open_work_v1(text) RETURNS jsonb LANGUAGE sql AS $$ SELECT '[]'::jsonb $$;
CREATE FUNCTION public.lf_profile_step50_rule_effect_guard_v1(text,jsonb) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"status":"NOT_REQUIRED"}'::jsonb $$;
CREATE FUNCTION public.lf_profile_execution_plan_for_run_v1(text,jsonb) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"status":"READY","skills":[{"skill_code":"SKILL_A","effect":"READ_ONLY"}]}'::jsonb $$;
CREATE FUNCTION public.lf_profile_native_spec_contract_v1(text,text,text) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"descriptor_revision":"r1"}'::jsonb $$;
CREATE FUNCTION public.lf_record_profile_execution_step_v1(p_id text,p_step text,p_ref text,p_payload jsonb,p_actor text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.lf_record_operation_step_core_v1(p_id,p_step,p_ref,p_payload,p_actor,'EJECUCION_PERFIL_LF','PERFIL','ACTIVE_ENFORCEMENT',
  'ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT','{"valid":true,"server_assertions":[],"server_hard_fails":[]}',false,'RS_PG17')
$$;
CREATE FUNCTION pg_temp.rs_bridge(id text,o jsonb) RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.lf_profile_native_bridge_record_output_v1(id,o,'{"valid":true,"blocking_codes":[]}','actions://fixture/raw','actions://fixture/validation',id)
$$;

CREATE TEMP TABLE rs(k text,v jsonb);
CREATE FUNCTION pg_temp.rs_live(id text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT decision_material->'live_validation' FROM private.lf_execution_transition_receipts_v1
 WHERE execution_id=id AND step_id='execute_profile' AND decision_material ? 'recorder_observation' AND NOT decision_material ? 'd07_step_recovery' ORDER BY seq DESC LIMIT 1
$$;
DO $cases$
DECLARE pending jsonb:='{"skill_execution_receipts":[{"skill_code":"SKILL_A","status":"DEFERRED_NATIVE_SPEC_REQUIRED"}]}';
 none jsonb:='{"skill_execution_receipts":[]}'; raw jsonb:='{"profile_output":"x"}'; big jsonb; r jsonb; ord jsonb;
 req jsonb:=current_setting('lf.p4_request')::jsonb->'payload'; ref0 text; moment jsonb; pts jsonb;
 wf constant text:='fixture/repo/.github/workflows/example.yml@refs/heads/main';
BEGIN
 big:=jsonb_build_object('profile_output',repeat('x',40000));
 -- 1. Admitted before the rule exists: no snapshot, no rule, same outcome as today.
 PERFORM pg_temp.rs_open('ZZT-RS-OLD');
 INSERT INTO rs VALUES('old_pin',to_jsonb((private.lf_execution_pin_current_v1('ZZT-RS-OLD','RULE_PACKAGE','GLOBAL')).pin_payload ? 'normative_reference_snapshot'));
 -- 2. Publish the rule through the real gates.
 SELECT 'VALIDATOR/required_skills_completed/'||revision_sha256 INTO STRICT ref0 FROM private.lf_component_revisions_v1 WHERE component_code='required_skills_completed';
 moment:=jsonb_build_object('selector_kind','SHARED_EVENT_ACTION_CONTRACT','lifecycle_stage','E4','event_contract_ref','fixture/p4','event_contract_sha256',repeat('c',64),
  'effect_scope','NO_EFFECT','domain','plataforma','occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1');
 req:=req||jsonb_build_object('codigo','RS_RULE','clave','rs_rule','alcance','ETAPA.CONSTRUCCION','modo','HEREDA','efecto','CORREGIR',
  'titulo','Skill obligatoria antes del resultado','descripcion','La ejecución del perfil no entrega resultado con una skill obligatoria pendiente. Sólo PG17.',
  'condicion','{"op":"=","izq":{"hecho":"required_skills_completed"},"der":{"lit":false}}'::jsonb,
  'codigo_resultado','TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING','plazo_dias',0,
  'aplicabilidad',jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','binding_state','BOUND','groups',jsonb_build_array(jsonb_build_object(
    'condition_path','[]'::jsonb,'fact_resolver_refs',jsonb_build_object('required_skills_completed',ref0),
    'moments',(SELECT jsonb_agg(jsonb_build_object('context',moment||jsonb_build_object('harness_action',a),'disposition','APPLICABLE_DUE'))
      FROM unnest(ARRAY['ENTER','RETRY']) a)))),
  'pruebas','[{"casuistica":"SE_CUMPLE","entrada":{"required_skills_completed":false},"esperado":true},{"casuistica":"NO_SE_CUMPLE","entrada":{"required_skills_completed":true},"esperado":false}]'::jsonb);
 r:=plataforma.nucleo_regla_proponer_v1(req,true);
 IF r->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'RS_PROPOSE %',r; END IF;
 r:=plataforma.nucleo_regla_evaluar_v1('RS_RULE',false);
 SELECT jsonb_object_agg(codigo,jsonb_build_object('puntaje',1)) INTO pts FROM plataforma.nucleo_rubrica WHERE estado='ACTIVO';
 PERFORM plataforma.nucleo_juicio_registrar_v1(jsonb_build_object('regla','RS_RULE','hash_evaluado',r->>'hash_paquete','veredicto','PASS',
  'juez','AUTOTEST_RS','modo','CONTEXTO_ACTUAL','revisor_es_productor',false,'llamadas_modelo',0,'evidencia_ref','PG17 fixture only','puntajes',pts));
 r:=plataforma.nucleo_regla_promover_v1('RS_RULE');
 IF r->>'resultado'='PENDIENTE_DECISION' THEN
  r:=plataforma.nucleo_regla_promover_v1('RS_RULE',jsonb_build_object('autoridad',req->>'autoridad','decision','APROBAR','motivo','PG17 fixture only')); END IF;
 IF r->>'resultado' NOT IN ('PROMOVIDA_AUTO','PROMOVIDA_MANUAL') THEN RAISE EXCEPTION 'RS_PROMOTE %',r; END IF;
 -- The execution admitted earlier keeps its pinned package.
 PERFORM pg_temp.rs_record('ZZT-RS-OLD','input_validate',pending);
 INSERT INTO rs VALUES('old',pg_temp.rs_record('ZZT-RS-OLD','execute_profile',raw));
 INSERT INTO rs VALUES('old_live',pg_temp.rs_live('ZZT-RS-OLD'));
 -- 3. Pass without any deferred skill, and with the deferred skill completed.
 INSERT INTO rs VALUES('admit',pg_temp.rs_open('ZZT-RS-NONE'));
 INSERT INTO rs VALUES('scopes',(SELECT jsonb_agg(k) FROM jsonb_object_keys((private.lf_execution_pin_current_v1('ZZT-RS-NONE','RULE_PACKAGE','GLOBAL')).pin_payload#>'{normative_reference_snapshot,scopes}') k));
 PERFORM pg_temp.rs_record('ZZT-RS-NONE','input_validate',none);
 INSERT INTO rs VALUES('none',pg_temp.rs_record('ZZT-RS-NONE','execute_profile',raw));
 INSERT INTO rs VALUES('none_live',pg_temp.rs_live('ZZT-RS-NONE'));
 PERFORM pg_temp.rs_open('ZZT-RS-DONE');
 PERFORM pg_temp.rs_record('ZZT-RS-DONE','input_validate',pending);
 PERFORM pg_temp.rs_skill('ZZT-RS-DONE','COMPLETED');
 INSERT INTO rs VALUES('done',pg_temp.rs_record('ZZT-RS-DONE','execute_profile',raw));
 INSERT INTO rs VALUES('done_live',pg_temp.rs_live('ZZT-RS-DONE'));
 -- 4. Block a pending, blocked or tampered skill and a 40 KB output; repair; continue in the same execution.
 PERFORM pg_temp.rs_open('ZZT-RS-FIX');
 PERFORM pg_temp.rs_record('ZZT-RS-FIX','input_validate',pending);
 PERFORM pg_temp.rs_skill('ZZT-RS-FIX','BLOCKED');
 PERFORM pg_temp.rs_skill('ZZT-RS-FIX','COMPLETED',true);
 r:=pg_temp.rs_record('ZZT-RS-FIX','execute_profile',big||'{"required_skills_completed":true,"verdict":"PASS"}');
 INSERT INTO rs VALUES('blocked',r);
 INSERT INTO rs VALUES('blocked_live',pg_temp.rs_live('ZZT-RS-FIX'));
 ord:=r#>'{d07_step_recovery,order}';
 r:=public.lf_d07_recorded_step_recovery_v1('ZZT-RS-FIX','execute_profile',ord->>'source_d06_receipt_sha256','fixture/repo',wf);
 INSERT INTO rs VALUES('claim',r);
 PERFORM pg_temp.rs_skill('ZZT-RS-FIX','COMPLETED');
 INSERT INTO rs VALUES('repaired',pg_temp.rs_record('ZZT-RS-FIX','execute_profile',big));
 INSERT INTO rs VALUES('repaired_live',pg_temp.rs_live('ZZT-RS-FIX')),
  ('executions',(SELECT to_jsonb(count(*)) FROM public.lf_operation_execution WHERE execution_id LIKE 'ZZT-RS-FIX%'));
 -- 5. Without the list of skills the fact is unavailable, never a pass.
 PERFORM pg_temp.rs_open('ZZT-RS-LOST');
 PERFORM pg_temp.rs_record('ZZT-RS-LOST','input_validate','{"other":1}');
 INSERT INTO rs VALUES('lost',pg_temp.rs_record('ZZT-RS-LOST','execute_profile',raw));
 INSERT INTO rs VALUES('lost_live',pg_temp.rs_live('ZZT-RS-LOST'));
 -- 6. The same block, repair and retry through the bridge that the governed runner calls.
 PERFORM pg_temp.rs_open('ZZT-RS-BRIDGE');
 PERFORM pg_temp.rs_record('ZZT-RS-BRIDGE','input_validate',pending);
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,created_by_execution_id)
  SELECT 'ZZT-RS-BRIDGE',o,s,'STEP_PASS_WITH_EVIDENCE','fixture/'||s,'{}','ZZT-RS-BRIDGE' FROM (VALUES(0,'init_execution'),(10,'router'),(20,'profile_resolve'),
   (30,'profile_source_read'),(45,'context_admission'),(47,'research_baseline_freeze')) x(o,s);
 r:=pg_temp.rs_bridge('ZZT-RS-BRIDGE',raw);
 INSERT INTO rs VALUES('bridge_blocked',r),('bridge_steps',(SELECT jsonb_object_agg(step_id,status) FROM public.lf_operation_execution_steps
  WHERE execution_id='ZZT-RS-BRIDGE' AND step_id IN ('execute_profile','output_validate')));
 INSERT INTO rs VALUES('bridge_claim',public.lf_d07_recorded_step_recovery_v1('ZZT-RS-BRIDGE','execute_profile',
  r#>>'{d07_step_recovery,order,source_d06_receipt_sha256}','fixture/repo',wf));
 INSERT INTO public.lf_skill_invocation_v1(skill_run_id,parent_execution_id,status,skill_code) VALUES('ZZT-RS-BRIDGE-SKILL','ZZT-RS-BRIDGE','COMPLETED','SKILL_A');
 INSERT INTO public.lf_profile_skill_selection_receipt_v1(skill_run_id,parent_execution_id,skill_code,selection_evidence,selection_sha256)
  SELECT 'ZZT-RS-BRIDGE-SKILL','ZZT-RS-BRIDGE','SKILL_A',e,encode(sha256(convert_to(e::text,'UTF8')),'hex')
  FROM (SELECT '{"selection_evidence":{"descriptor_revision":"r1"}}'::jsonb e) x;
 INSERT INTO rs VALUES('bridge_late',public.lf_profile_skill_reconcile_late_v1('ZZT-RS-BRIDGE'));
 INSERT INTO rs VALUES('bridge_repaired',pg_temp.rs_bridge('ZZT-RS-BRIDGE',raw||'{"repaired":true}'));
 INSERT INTO rs VALUES('bridge_live',pg_temp.rs_live('ZZT-RS-BRIDGE')),
  ('bridge_order',private.lf_d07_recorded_step_latest_v1('ZZT-RS-BRIDGE','execute_profile')->'order'),
  ('bridge_closed',public.lf_profile_skill_reconcile_late_v1('ZZT-RS-BRIDGE'));
END $cases$;
SELECT jsonb_object_agg(k,v) FROM rs;
