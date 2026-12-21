
-- Disposable clone only. Existing P4 fixture supplies the event declaration
-- boundary; the fixture adapter below calls the real common recorder, not a
-- fabricated STEP_RECORDED output. The production Creator adapter is not
-- accredited by this fixture. No production registration or activation.
CREATE FUNCTION private.p5b_caller(run0 text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1',
 'repository','fixture/repo','workflow_ref','fixture/repo/.github/workflows/native.yml@refs/heads/main',
 'workflow_sha',repeat('a',40),'run_id',run0)
$$;
INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
 VALUES('AGENT','p5b-fixture',private.lf_agent_contract_v1('p5b-fixture'),
 '{"schema_version":"LF_HARNESS_AGENT_DESCRIPTOR_V1","agent_type":"fixture","interface_major":1,
 "formats":{"request":["LF_HARNESS_AGENT_PACKET_V1"],"result":["LF_HARNESS_AGENT_RESULT_V1"]},
 "compatible_lanes":["fixture:p5b","fixture:other"],"receiver_ref":"fixture:receiver","resume_supported":true}');
INSERT INTO public.lf_qualification_receipts
 SELECT gen_random_uuid(),component_type,component_code,'LF_COMPONENT_QUALIFICATION_V1',revision_sha256,contract_sha256,'FIXTURE',NULL,now()
 FROM private.lf_component_revisions_v1 WHERE component_code='p5b-fixture';
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status)
 VALUES('fixture-p5b-promotion','P4_FIXTURE','CAPABILITY','p5b-fixture','IN_PROGRESS');
INSERT INTO private.lf_component_activations_v1(component_type,component_code,consumer_scope,revision_sha256,qualification_id,promotion_execution_id)
 SELECT subject_type,subject_code,'MODULO.D06',revision_sha256,qualification_id,'fixture-p5b-promotion'
 FROM public.lf_qualification_receipts WHERE subject_code='p5b-fixture';

INSERT INTO public.lf_operation_steps(operation_code,step_order,step_id,required,evidence_required,source_path,execution_order)
 VALUES('P4_FIXTURE',10,'agent_step',true,'G05','fixture',10),('P4_FIXTURE',11,'agent_next',true,'G05','fixture',11);
INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,contract_code,purpose,blocking_code,mini_judge_code,output_payload)
 VALUES('P4_FIXTURE','agent_step',10,10,'P5B_STEP','Bounded fixture contract','FIXTURE_BLOCK','P5B_JUDGE','{"evidence_schema_version":"LF_NUCLEO_RULE_REQUEST_V1"}'),
 ('P4_FIXTURE','agent_next',11,11,'P5B_STEP','Bounded next fixture contract','FIXTURE_BLOCK','P5B_JUDGE','{"evidence_schema_version":"LF_NUCLEO_RULE_REQUEST_V1"}');
INSERT INTO public.lf_operation_judges(operation_code,judge_code,judge_path,pass_if,fail_if,result_values,status)
 VALUES('P4_FIXTURE','P5B_JUDGE','fixture','["g05"]','[]','["STEP_CLEAN_PASS","STEP_BLOCKED","RETURN_TO_ROUTER"]','ACTIVE');
INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,judge_code,clean_result_value,blocked_result_value,return_result_value,status)
 VALUES('P4_FIXTURE',10,'agent_step','P5B_JUDGE','STEP_CLEAN_PASS','STEP_BLOCKED','RETURN_TO_ROUTER','ACTIVE_ENFORCEMENT'),
 ('P4_FIXTURE',11,'agent_next','P5B_JUDGE','STEP_CLEAN_PASS','STEP_BLOCKED','RETURN_TO_ROUTER','ACTIVE_ENFORCEMENT');

-- Explicit isolation adapter, preserving actual common recorder and G05.
CREATE OR REPLACE FUNCTION public.lf_creator_record_step_leased_v1(p_execution_id text,p_step_id text,p_evidence_ref text,
 p_evidence_payload jsonb,p_actor_execution_id text,p_lease_owner text,p_lease_fence bigint)
 RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE e public.lf_operation_execution; r jsonb;
BEGIN
 SELECT * INTO STRICT e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 IF e.execution_id NOT LIKE 'ZZT-P5B-%' OR e.lease_owner<>p_lease_owner OR e.lease_fence<>p_lease_fence
 OR e.lease_expires_at<=clock_timestamp() THEN RAISE EXCEPTION 'P5B_FIXTURE_LEASE'; END IF;
 PERFORM set_config('lf.harness_lease',p_lease_owner||'#'||p_lease_fence,true);
 r:=public.lf_record_operation_step_core_v1(p_execution_id,p_step_id,p_evidence_ref,p_evidence_payload,p_actor_execution_id,
 'P4_FIXTURE','OTHER','ACTIVE','ACTIVE_ENFORCEMENT','ACTIVE',
 jsonb_build_object('valid',true,'server_assertions',CASE WHEN private.fn_lf_typed_evidence_payload_valid_v3('LF_NUCLEO_RULE_REQUEST_V1',p_evidence_payload)
 THEN '["g05"]'::jsonb ELSE '[]'::jsonb END,'server_hard_fails','[]'::jsonb),false,'p5b_fixture_adapter');
 PERFORM set_config('lf.harness_lease','',true);
 RETURN r;
END $$;
ALTER FUNCTION public.lf_execution_stage_context_v1(text,text,text) RENAME TO p5b_pre_context;
CREATE FUNCTION public.lf_execution_stage_context_v1(p_execution_id text,p_step_id text,p_event text DEFAULT NULL) RETURNS jsonb
LANGUAGE sql STABLE AS $$
 SELECT CASE WHEN p_execution_id NOT LIKE 'ZZT-P5B-%' THEN public.p5b_pre_context(p_execution_id,p_step_id,p_event)
 ELSE jsonb_build_object('state','PRESENT','execution_id',p_execution_id,'operation_code','P4_FIXTURE','domain','PLATAFORMA',
 'operation_revision_sha256',public.lf_operation_revision_sha256_v1('P4_FIXTURE'),
 'stage',jsonb_build_object('contract_sha256',private.lf_step_contract_set_v1('P4_FIXTURE')->>p_step_id,
 'contract_code','P5B_STEP','step_id',p_step_id,'lifecycle_stage','E1'),
 'event',jsonb_build_object('state','PRESENT','contract_ref','fixture/p4','event_code','P4_EVENT','contract_sha256',repeat('c',64),'contract_version',1),
 'harness',jsonb_build_object('lifecycle_contract_state','DECLARED','step_contract_pin_match',true,
 'producer_binding',jsonb_build_object('state','DECLARATION_VERIFIED','producer_ref','lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)',
 'recorder_core_ref','lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)',
 'normative_outputs','[]'::jsonb))) END
$$;

CREATE FUNCTION private.p5b_setup(eid text, enroll boolean DEFAULT true, lane0 text DEFAULT 'fixture:p5b') RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE r jsonb;
BEGIN
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest)
 VALUES(eid,'P4_FIXTURE','OTHER','fixture','IN_PROGRESS',jsonb_build_object('caller_repository','fixture/repo',
 'caller_workflow_ref',private.p5b_caller('9001')->>'workflow_ref','governed_caller_method',private.p5b_caller('9001')->>'method'));
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
 VALUES(eid,'OPERATION_REVISION','P4_FIXTURE',public.lf_operation_revision_sha256_v1('P4_FIXTURE'),'{}','E1'),
 (eid,'STEP_CONTRACT_SET','P4_FIXTURE',private.lf_sha256_jsonb_v1(private.lf_step_contract_set_v1('P4_FIXTURE')),
 jsonb_build_object('steps',private.lf_step_contract_set_v1('P4_FIXTURE')),'E1'),
 (eid,'RULE_PACKAGE','GLOBAL',repeat('d',64),jsonb_build_object('at',clock_timestamp()),'E1');
 IF NOT enroll THEN RETURN jsonb_build_object('outcome','FIXTURE_READY'); END IF;
 r:=public.lf_harness_agent_bind_v1(eid,lane0,'fixture:owner',private.p5b_caller('9001'));
 IF r->>'outcome' IS DISTINCT FROM 'BOUND' THEN RAISE EXCEPTION 'P5B_BIND %',r; END IF;
 INSERT INTO private.lf_harness_dispatch_v1(execution_id,operation_code,cursor_step,lane,classification)
 VALUES(eid,'P4_FIXTURE','agent_step',lane0,'RESUME_SAME_EXECUTION');
 RETURN r;
END $$;
UPDATE private.lf_harness_dispatch_config_v1 SET enabled=true WHERE config_id=1;

SET lf.p4_request=:'request';
-- Only isolated qualifications. Exercise the real pin validity check and
-- trigger, including invalidation, with no live suite or activation claims.
INSERT INTO public.lf_qualification_receipts
 SELECT gen_random_uuid(),component_type,component_code,'LF_COMPONENT_QUALIFICATION_V1',revision_sha256,
 contract_sha256,'FIXTURE',NULL,now() FROM private.lf_component_revisions_v1 WHERE component_type='VALIDATOR';
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status)
 SELECT 'fixture-'||subject_code,'P4_FIXTURE','CAPABILITY',subject_code,'IN_PROGRESS' FROM public.lf_qualification_receipts WHERE subject_type='VALIDATOR';
INSERT INTO private.lf_component_activations_v1(component_type,component_code,consumer_scope,revision_sha256,qualification_id,promotion_execution_id)
 SELECT subject_type,subject_code,'MODULO.D06',revision_sha256,qualification_id,'fixture-'||subject_code FROM public.lf_qualification_receipts WHERE subject_type='VALIDATOR';

CREATE FUNCTION pg_temp.publish_p4(id0 text,node0 text,fact text,error0 text,days0 int,due boolean) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE req jsonb:=current_setting('lf.p4_request')::jsonb; meta jsonb; r jsonb; ref0 text; pts jsonb;
 moment jsonb:=jsonb_build_object('operation_code','P4_FIXTURE','operation_revision_sha256',public.lf_operation_revision_sha256_v1('P4_FIXTURE'),
  'lifecycle_stage','E1','event_contract_ref','fixture/p4','effect_scope','NO_EFFECT',
  'domain','PLATAFORMA','harness_action','PRODUCE','event_contract_sha256',repeat('c',64),
  'event_contract_version',1,'occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1');
BEGIN
 SELECT 'VALIDATOR/'||fact||'/'||revision_sha256 INTO STRICT ref0 FROM private.lf_component_revisions_v1 WHERE component_code=fact;
 meta:=jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','binding_state','BOUND','groups',
   jsonb_build_array(jsonb_build_object('condition_path','[]'::jsonb,'fact_resolver_refs',jsonb_build_object(fact,ref0),
   'moments',jsonb_build_array(jsonb_build_object('context',moment,'disposition',CASE WHEN due THEN 'APPLICABLE_DUE' ELSE 'NOT_DUE' END)))));
 req:=(req->'payload')||jsonb_build_object('codigo',id0,'clave',lower(id0),'alcance',node0,
   'clase','TRANSVERSAL',
   'modo',CASE WHEN id0='P4_LOCAL' THEN 'SOLO_AQUI' ELSE 'HEREDA' END,
   'titulo','Prueba de validación de paso '||id0,'descripcion','Validar el hecho de la transición y corregir el mismo paso. Sólo PG17.',
   'condicion',jsonb_build_object('op','=','izq',jsonb_build_object('hecho',fact),'der',jsonb_build_object('lit',false)),
   'codigo_resultado',error0,'aplicabilidad',meta,'plazo_dias',days0,
   'pruebas',jsonb_build_array(
     jsonb_build_object('casuistica','SE_CUMPLE','entrada',jsonb_build_object(fact,false),'esperado',true),
     jsonb_build_object('casuistica','NO_SE_CUMPLE','entrada',jsonb_build_object(fact,true),'esperado',false)));
 r:=plataforma.nucleo_regla_proponer_v1(req,true);
 IF r->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'P4_PROPOSE % %',id0,r; END IF;
 r:=plataforma.nucleo_regla_evaluar_v1(id0,false);
 SELECT jsonb_object_agg(codigo,jsonb_build_object('puntaje',1)) INTO pts FROM plataforma.nucleo_rubrica WHERE estado='ACTIVO';
 PERFORM plataforma.nucleo_juicio_registrar_v1(jsonb_build_object('regla',id0,'hash_evaluado',r->>'hash_paquete',
   'veredicto','PASS','juez','AUTOTEST_P4','modo','CONTEXTO_ACTUAL','revisor_es_productor',false,'llamadas_modelo',0,
   'evidencia_ref','PG17 fixture only, rolled back','puntajes',pts));
 r:=plataforma.nucleo_regla_promover_v1(id0);
 IF r->>'resultado'='PENDIENTE_DECISION' THEN
  r:=plataforma.nucleo_regla_promover_v1(id0,jsonb_build_object('autoridad',req->>'autoridad','decision','APROBAR','motivo','PG17 rolled back fixture only'));
 END IF;
 IF r->>'resultado' NOT IN ('PROMOVIDA_AUTO','PROMOVIDA_MANUAL') THEN RAISE EXCEPTION 'P4_PROMOTE %',r; END IF;
END $$;

SELECT pg_temp.publish_p4('P5B_SHAPE','GLOBAL','live_evidence_valid','TESTING_OBLIGATIONS_LIVE_SHAPE',0,true);
