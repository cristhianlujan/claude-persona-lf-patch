-- Continues the preamble of d06_required_skill_pg17.sql; rolled back. Real admission, planner,
-- recorder, D07, report bridge and retirement. The terminal receipt and catalog are fixtures.
CREATE OR REPLACE FUNCTION private.lf_step_stage_v1(p_operation_code text,p_step_id text) RETURNS text
LANGUAGE sql STABLE AS $$ SELECT CASE WHEN p_step_id IN ('semantic_judge','report_output') THEN 'E6' ELSE 'E1' END $$;
INSERT INTO public.lf_operation_steps(operation_code,step_order,step_id,evidence_required,source_path,execution_order)
 VALUES('EJECUCION_PERFIL_LF',70,'semantic_judge','PG17 only','fixture',70),('EJECUCION_PERFIL_LF',80,'report_output','PG17 only','fixture',80);
INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,contract_code,purpose,blocking_code,mini_judge_code,output_payload,status)
 SELECT operation_code,step_id,step_order,execution_order,'P4_STEP','PG17','STOP','FIXTURE','{}','ACTIVE_ENFORCEMENT' FROM public.lf_operation_steps
 WHERE operation_code='EJECUCION_PERFIL_LF' AND step_order>=70;
INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,judge_code,clean_result_value,blocked_result_value,return_result_value)
 SELECT operation_code,step_order,step_id,'RS_JUDGE','STEP_PASS_WITH_EVIDENCE','FAIL','RETURN_TO_ROUTER' FROM public.lf_operation_steps
 WHERE operation_code='EJECUCION_PERFIL_LF' AND step_order>=70;
INSERT INTO public.lf_operation_registry(operation_code,version,status,source_repo,source_paths,applies_to_asset_type,lifecycle_state_code)
 SELECT 'CREACION_SKILL_LF','v1','ACTIVE','fixture/repo','[]','SKILL','OP_ACTIVE'
 WHERE NOT EXISTS(SELECT 1 FROM public.lf_operation_registry WHERE operation_code='CREACION_SKILL_LF');
UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}','[{"step_id":"semantic_judge"},{"step_id":"report_output"}]')
 WHERE operation_code='EJECUCION_PERFIL_LF';
SET LOCAL request.jwt.claims='{"role":"service_role"}';
SET LOCAL request.headers='{"x-lf-oidc-repository":"fixture/repo","x-lf-oidc-run":"123456","x-lf-rpc-sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}';
INSERT INTO public.lf_qualification_receipts
 SELECT gen_random_uuid(),component_type,component_code,'LF_COMPONENT_QUALIFICATION_V1',revision_sha256,contract_sha256,'FIXTURE',NULL,now()
 FROM private.lf_component_revisions_v1 WHERE component_code='child_operations_closed';
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status) VALUES('fixture-ch','P4_FIXTURE','CAPABILITY','ch','IN_PROGRESS');
INSERT INTO private.lf_component_activations_v1(component_type,component_code,consumer_scope,revision_sha256,qualification_id,promotion_execution_id)
 SELECT subject_type,subject_code,'MODULO.D06',revision_sha256,qualification_id,'fixture-ch' FROM public.lf_qualification_receipts WHERE subject_code='child_operations_closed';

DROP FUNCTION IF EXISTS public.lf_record_profile_execution_step_v1(text,text,text,jsonb,text),public.lf_input_family_catalog_receipts_for_run_v1(text),
 public.lf_profile_execution_terminal_authority_receipt_v1(text),public.lf_profile_execution_attach_terminal_authority_receipt_v1(text,text);
CREATE FUNCTION public.lf_record_profile_execution_step_v1(p_id text,p_step text,p_ref text,p_payload jsonb,p_actor text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.lf_record_operation_step_core_v1(p_id,p_step,p_ref,p_payload,p_actor,'EJECUCION_PERFIL_LF','PERFIL','ACTIVE_ENFORCEMENT',
  'ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT','{"valid":true,"server_assertions":[],"server_hard_fails":[]}',true,'RS_PG17')
$$;
CREATE FUNCTION public.lf_input_family_catalog_receipts_for_run_v1(text) RETURNS jsonb LANGUAGE sql AS $$ SELECT '[]'::jsonb $$;
CREATE FUNCTION public.lf_profile_execution_terminal_authority_receipt_v1(text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT '{"status":"READY","terminal_authority_receipt_sha256":"f"}'::jsonb $$;
CREATE FUNCTION public.lf_profile_execution_attach_terminal_authority_receipt_v1(text,text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT '{"result":"TERMINAL_AUTHORITY_RECEIPT_ATTACHED","terminal_authority_receipt_sha256":"f","post_profile_route":{},"next_action":"RETURN"}'::jsonb $$;

CREATE TEMP TABLE rs(k text,v jsonb);
CREATE FUNCTION pg_temp.ch_live(id text,s text DEFAULT 'report_output') RETURNS jsonb LANGUAGE sql AS $$
 SELECT decision_material->'live_validation' FROM private.lf_execution_transition_receipts_v1
 WHERE execution_id=id AND step_id=s AND decision_material ? 'recorder_observation' AND NOT decision_material ? 'd07_step_recovery' ORDER BY seq DESC LIMIT 1
$$;
CREATE FUNCTION pg_temp.ch_child(parent text,child text,state0 text,target text,age interval DEFAULT '0') RETURNS void LANGUAGE plpgsql AS $$
BEGIN
 SET LOCAL session_replication_role=replica;
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest,created_by_execution_id,created_at,updated_at)
  VALUES(child,'CREACION_SKILL_LF','SKILL',target,state0,'{}',parent,clock_timestamp()-age,clock_timestamp()-age);
 INSERT INTO public.lf_skill_invocation_v1(skill_run_id,parent_execution_id,child_execution_id,status,skill_code) VALUES(child||'-RUN',parent,child,'COMPLETED','SKILL_CREATE_APPLY');
 SET LOCAL session_replication_role=origin;
END $$;
CREATE FUNCTION pg_temp.ch_state(id text) RETURNS text LANGUAGE sql AS $$ SELECT status FROM public.lf_operation_execution WHERE execution_id=id $$;
-- Nine clean steps by fixture; step 70 through the real recorder.
CREATE FUNCTION pg_temp.ch_judge(id text) RETURNS jsonb LANGUAGE plpgsql AS $$
BEGIN
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,created_by_execution_id)
  SELECT id,o,s,'STEP_PASS_WITH_EVIDENCE','fixture/'||s,'{}',id FROM (VALUES(0,'init_execution'),(10,'router'),(20,'profile_resolve'),
   (30,'profile_source_read'),(40,'input_validate'),(45,'context_admission'),(47,'research_baseline_freeze'),(50,'execute_profile'),(60,'output_validate')) x(o,s);
 RETURN pg_temp.rs_record(id,'semantic_judge',jsonb_build_object('semantic_judge_result',jsonb_build_object('verdict','PASS',
  'candidate_sha256',repeat('a',64),'scope_packet_sha256',repeat('b',64)),'semantic_review_receipt_ref','fixture/70'));
END $$;
CREATE FUNCTION pg_temp.ch_report(id text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.lf_profile_native_bridge_record_report_v1(id,'fixture/report_output',id) $$;
DO $cases$
DECLARE r jsonb; req jsonb:=current_setting('lf.p4_request')::jsonb->'payload'; ref0 text; moment jsonb; pts jsonb;
 wf constant text:='fixture/repo/.github/workflows/example.yml@refs/heads/main';
BEGIN
 PERFORM pg_temp.rs_open('ZZT-RS-OLD');
 SELECT 'VALIDATOR/child_operations_closed/'||revision_sha256 INTO STRICT ref0 FROM private.lf_component_revisions_v1 WHERE component_code='child_operations_closed';
 moment:=jsonb_build_object('selector_kind','SHARED_EVENT_ACTION_CONTRACT','lifecycle_stage','E6','event_contract_ref','fixture/p4','event_contract_sha256',repeat('c',64),
  'effect_scope','NO_EFFECT','domain','plataforma','occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1');
 req:=req||jsonb_build_object('codigo','CH_RULE','clave','ch_rule','familia','DEPENDENCIES','alcance','ETAPA.EVALUACION','modo','HEREDA','efecto','CORREGIR',
  'titulo','Operación hija cerrada antes del perfil','descripcion','La ejecución del perfil no se cierra con una operación hija abierta. Sólo PG17.',
  'condicion','{"op":"=","izq":{"hecho":"child_operations_closed"},"der":{"lit":false}}'::jsonb,
  'codigo_resultado','DEPENDENCIES_CHILD_OPERATION_OPEN','plazo_dias',0,
  'aplicabilidad',jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','binding_state','BOUND','groups',jsonb_build_array(jsonb_build_object(
    'condition_path','[]'::jsonb,'fact_resolver_refs',jsonb_build_object('child_operations_closed',ref0),
    'moments',(SELECT jsonb_agg(jsonb_build_object('context',moment||jsonb_build_object('harness_action',a),'disposition','APPLICABLE_DUE'))
      FROM unnest(ARRAY['ENTER','RETRY']) a)))),
  'pruebas','[{"casuistica":"SE_CUMPLE","entrada":{"child_operations_closed":false},"esperado":true},{"casuistica":"NO_SE_CUMPLE","entrada":{"child_operations_closed":true},"esperado":false}]'::jsonb);
 r:=plataforma.nucleo_regla_proponer_v1(req,true);
 IF r->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'CH_PROPOSE %',r; END IF;
 r:=plataforma.nucleo_regla_evaluar_v1('CH_RULE',false);
 SELECT jsonb_object_agg(codigo,jsonb_build_object('puntaje',1)) INTO pts FROM plataforma.nucleo_rubrica WHERE estado='ACTIVO';
 PERFORM plataforma.nucleo_juicio_registrar_v1(jsonb_build_object('regla','CH_RULE','hash_evaluado',r->>'hash_paquete','veredicto','PASS',
  'juez','AUTOTEST_CH','modo','CONTEXTO_ACTUAL','revisor_es_productor',false,'llamadas_modelo',0,'evidencia_ref','PG17 fixture only','puntajes',pts));
 r:=plataforma.nucleo_regla_promover_v1('CH_RULE');
 IF r->>'resultado'='PENDIENTE_DECISION' THEN
  r:=plataforma.nucleo_regla_promover_v1('CH_RULE',jsonb_build_object('autoridad',req->>'autoridad','decision','APROBAR','motivo','PG17 fixture only')); END IF;
 IF r->>'resultado' NOT IN ('PROMOVIDA_AUTO','PROMOVIDA_MANUAL') THEN RAISE EXCEPTION 'CH_PROMOTE %',r; END IF;
 -- Admitted before the rule: closes as today, even with an open child.
 PERFORM pg_temp.ch_judge('ZZT-RS-OLD'); PERFORM pg_temp.ch_child('ZZT-RS-OLD','ZZT-RS-OLD-CHILD','IN_PROGRESS','T-OLD');
 INSERT INTO rs VALUES('old',pg_temp.ch_report('ZZT-RS-OLD'));
 INSERT INTO rs VALUES('old_live',pg_temp.ch_live('ZZT-RS-OLD'));
 PERFORM pg_temp.rs_open('ZZT-RS-NONE');
 INSERT INTO rs VALUES('scopes',(SELECT jsonb_agg(k) FROM jsonb_object_keys((private.lf_execution_pin_current_v1('ZZT-RS-NONE','RULE_PACKAGE','GLOBAL')).pin_payload#>'{normative_reference_snapshot,scopes}') k));
 PERFORM pg_temp.ch_judge('ZZT-RS-NONE');
 INSERT INTO rs VALUES('none',pg_temp.ch_report('ZZT-RS-NONE'));
 INSERT INTO rs VALUES('none_live',pg_temp.ch_live('ZZT-RS-NONE'));
 -- Open child: the judge passes, the close does not; finish it and close the same execution.
 PERFORM pg_temp.rs_open('ZZT-RS-OPEN'); PERFORM pg_temp.ch_child('ZZT-RS-OPEN','ZZT-RS-OPEN-CHILD','IN_PROGRESS','T-OPEN');
 INSERT INTO rs VALUES('judge',pg_temp.ch_judge('ZZT-RS-OPEN'));
 INSERT INTO rs VALUES('judge_live',pg_temp.ch_live('ZZT-RS-OPEN','semantic_judge'));
 r:=pg_temp.ch_report('ZZT-RS-OPEN');
 INSERT INTO rs VALUES('open',r),('open_live',pg_temp.ch_live('ZZT-RS-OPEN')),('open_state',jsonb_build_object('parent',pg_temp.ch_state('ZZT-RS-OPEN'),
  'child',pg_temp.ch_state('ZZT-RS-OPEN-CHILD'),'report',(SELECT status FROM public.lf_operation_execution_steps WHERE execution_id='ZZT-RS-OPEN' AND step_id='report_output')));
 INSERT INTO rs VALUES('again',pg_temp.ch_report('ZZT-RS-OPEN'));
 INSERT INTO rs VALUES('again_child',to_jsonb(pg_temp.ch_state('ZZT-RS-OPEN-CHILD')));
 SET LOCAL session_replication_role=replica;
 UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE execution_id='ZZT-RS-OPEN-CHILD';
 SET LOCAL session_replication_role=origin;
 INSERT INTO rs VALUES('repaired',pg_temp.ch_report('ZZT-RS-OPEN'));
 INSERT INTO rs VALUES('repaired_live',pg_temp.ch_live('ZZT-RS-OPEN')),('repaired_child',to_jsonb(pg_temp.ch_state('ZZT-RS-OPEN-CHILD')));
 -- The same repair with the D07 order claimed.
 PERFORM pg_temp.rs_open('ZZT-RS-CLAIM'); PERFORM pg_temp.ch_child('ZZT-RS-CLAIM','ZZT-RS-CLAIM-CHILD','IN_PROGRESS','T-CLAIM');
 PERFORM pg_temp.ch_judge('ZZT-RS-CLAIM');
 r:=pg_temp.ch_report('ZZT-RS-CLAIM');
 INSERT INTO rs VALUES('open_claim',public.lf_d07_recorded_step_recovery_v1('ZZT-RS-CLAIM','report_output',
  r#>>'{d07_step_recovery,order,source_d06_receipt_sha256}','fixture/repo',wf));
 SET LOCAL session_replication_role=replica;
 UPDATE public.lf_operation_execution SET status='CONTROLLED_READ_ONLY_PASS' WHERE execution_id='ZZT-RS-CLAIM-CHILD';
 SET LOCAL session_replication_role=origin;
 INSERT INTO rs VALUES('claimed',pg_temp.ch_report('ZZT-RS-CLAIM'));
 INSERT INTO rs VALUES('claimed_order',private.lf_d07_recorded_step_latest_v1('ZZT-RS-CLAIM','report_output')->'order');
 -- Replaced by a later sibling of the same target: only if that one finished well.
 PERFORM pg_temp.rs_open('ZZT-RS-REPL'); PERFORM pg_temp.ch_child('ZZT-RS-REPL','ZZT-RS-REPL-1','IN_PROGRESS','T-REPL','1 hour');
 PERFORM pg_temp.ch_child('ZZT-RS-REPL','ZZT-RS-REPL-2','COMPLETED','T-REPL'); PERFORM pg_temp.ch_judge('ZZT-RS-REPL');
 INSERT INTO rs VALUES('replaced',pg_temp.ch_report('ZZT-RS-REPL'));
 PERFORM pg_temp.rs_open('ZZT-RS-BAD'); PERFORM pg_temp.ch_child('ZZT-RS-BAD','ZZT-RS-BAD-1','IN_PROGRESS','T-BAD','1 hour');
 PERFORM pg_temp.ch_child('ZZT-RS-BAD','ZZT-RS-BAD-2','CANCELLED','T-BAD'); PERFORM pg_temp.ch_judge('ZZT-RS-BAD');
 INSERT INTO rs VALUES('replaced_badly',pg_temp.ch_report('ZZT-RS-BAD'));
 -- Without progress for a day: warned first, retired on the retry.
 PERFORM pg_temp.rs_open('ZZT-RS-IDLE'); PERFORM pg_temp.ch_child('ZZT-RS-IDLE','ZZT-RS-IDLE-CHILD','IN_PROGRESS','T-IDLE','25 hours');
 PERFORM pg_temp.ch_judge('ZZT-RS-IDLE');
 INSERT INTO rs VALUES('idle',pg_temp.ch_report('ZZT-RS-IDLE'));
 INSERT INTO rs VALUES('idle_child',to_jsonb(pg_temp.ch_state('ZZT-RS-IDLE-CHILD')));
 INSERT INTO rs VALUES('idle_retry',pg_temp.ch_report('ZZT-RS-IDLE'));
 INSERT INTO rs VALUES('idle_retry_child',(SELECT to_jsonb(status||'|'||(manifest->>'abandoned_reason')) FROM public.lf_operation_execution WHERE execution_id='ZZT-RS-IDLE-CHILD'));
 INSERT INTO rs VALUES('unknown',private.lf_profile_open_child_operations_v1('ZZT-RS-MISSING')),
  ('acl',to_jsonb(has_function_privilege('service_role','private.lf_profile_open_child_operations_v1(text)','EXECUTE')));
END $cases$;
SELECT jsonb_object_agg(k,v) FROM rs;
