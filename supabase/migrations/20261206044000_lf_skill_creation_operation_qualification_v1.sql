-- Candidate registration based on 20260914111441_profile_create_operation_qualification_v1.sql.
-- Registration + additive evidence-bound probe. A05/A08/A10 remain pilot acceptance.
-- No receipt is inserted or promoted here. No historical execution reused.
DO $sc09$
DECLARE train_id text;
BEGIN
 IF (SELECT count(*) FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
 AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_skill_creation_operation_qualification_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND e.manifest#>>'{router_authority_receipt,schema_version}'='LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1'
 AND e.manifest#>>'{router_authority_receipt,producer_ref}'='public.lf_router_operation_catalog_match_v1'
 AND e.manifest#>>'{router_authority_receipt,router}'='ACT-0001'
 AND e.manifest#>>'{router_authority_receipt,operation_code}'=e.operation_code
 AND e.manifest#>>'{router_authority_receipt,action_code}'='UPDATE'
 AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
 AND e.manifest#>>'{router_authority_receipt,target_repo}'=e.target_repo
 AND e.manifest#>>'{router_authority_receipt,target_code}'=e.target_code
 AND e.manifest#>>'{router_authority_receipt,target_type}'=e.target_type
 AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
 AND e.manifest#>>'{router_authority_receipt,route_eligibility_only}'='true'
 AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$')<>1 THEN RAISE EXCEPTION 'SC09_TRAIN_RECEIPT_REQUIRED'; END IF;
 SELECT e.execution_id INTO STRICT train_id FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS' AND e.target_type='MIGRATION' AND e.target_code ~ '^[0-9]{14}_lf_skill_creation_operation_qualification_v1$' AND e.manifest->>'producer'='lf-migration-merge-train';
 IF (SELECT count(*) FROM public.lf_operation_registry WHERE operation_code='CREACION_SKILL_LF' AND version='v0.8')<>1
 OR (SELECT count(*) FROM public.lf_operation_contracts WHERE operation_code='CREACION_SKILL_LF' AND contract_code='CONTRATO_SKILL_LF' AND contract_sha='82ac476c854cdd9af4de056cac4e751f1b7b0d4a')<>1
 OR md5(pg_get_functiondef('public.lf_creation_factory_reconcile_v1(text)'::regprocedure)) IS DISTINCT FROM 'bf3670759aa91c3f08bf18fff9cfdd93'
 THEN RAISE EXCEPTION 'SC09_REGISTERED_PREIMAGE_DRIFT'; END IF;
 IF md5(pg_get_functiondef('public.lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)'::regprocedure)) IS DISTINCT FROM 'e27a814c721df0d03dc187dae82e8161' OR (SELECT proacl::text FROM pg_proc WHERE oid='public.lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)'::regprocedure) IS DISTINCT FROM '{=X/postgres,postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}' THEN RAISE EXCEPTION 'SC09_PROBE_PREIMAGE_DRIFT'; END IF;
 IF md5(pg_get_functiondef('public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)'::regprocedure)) IS DISTINCT FROM '5518b63ac3a1707ffeda5989a9f1d5c4' THEN RAISE EXCEPTION 'SC09_RUNTIME_PREIMAGE_DRIFT lf_profile_skill_invoke_selected_v1'; END IF;
 IF md5(pg_get_functiondef('public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)'::regprocedure)) IS DISTINCT FROM '393e593fdbaf1cd37031ebd3ca429aaf' THEN RAISE EXCEPTION 'SC09_RUNTIME_PREIMAGE_DRIFT lf_profile_skill_selection_prepare_context_v1'; END IF;
 IF md5(pg_get_functiondef('public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '27305b47b6d5d67226e21731f2a036bb' THEN RAISE EXCEPTION 'SC09_RUNTIME_PREIMAGE_DRIFT lf_skill_invoke_v1'; END IF;
 IF EXISTS(SELECT 1 FROM public.lf_test_suites WHERE suite_code='TS-SKILL-OP-CREATE-V1') OR EXISTS(SELECT 1 FROM public.lf_test_requirement_bindings WHERE binding_code='BIND-OP-SKILL-CREATE-V1' OR (subject_type='OPERATION' AND subject_code='CREACION_SKILL_LF' AND status='ACTIVE')) THEN RAISE EXCEPTION 'SC09_EXISTING_SUITE_OR_BINDING'; END IF;
 INSERT INTO public.lf_test_suites(suite_code,module_code,name,version,status,rule_set_code,execution_policy,metadata,created_by_execution_id,updated_by_execution_id)
 VALUES ('TS-SKILL-OP-CREATE-V1','SKILL_GOVERNANCE','Skill Creation Operation Qualification Matrix','v1','CANDIDATO',null,'{"exact_revision":true,"deterministic_first":true,"false_pass_tolerance":0}'::jsonb,'{"matrix_family":"OPERATION_QUALIFICATION","operation_code":"CREACION_SKILL_LF","precedent":"TS-PROFILE-OP-CREATE-V1","judge_pattern":"JUEZ_DATOS_V1.5","review_context":"SAME_CONTEXT_NON_INDEPENDENT","pilot_acceptance":{"lot":"08","A05":"sin consumidor: selector sin skill; cierre integral BLOCKED","A08":"invocacion sin recibo: cierre integral BLOCKED","A10":"solo documental: cierre integral BLOCKED","status":"PENDING_REAL_PILOT_EVIDENCE"}}'::jsonb,train_id,train_id);
 INSERT INTO public.lf_test_suite_cases(suite_code,test_code,test_order,story_code,rule_codes,title,test_type,execution_mode,severity,preconditions,input_payload,expected_output,prohibited_output,status,metadata,created_by_execution_id,updated_by_execution_id)
 VALUES
 ('TS-SKILL-OP-CREATE-V1','P01',10,null,'{}','Operation state is catalog-bound','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"probe_code":"OP_REGISTRY_STATE_VALID"}'::jsonb,'{"passed":true}'::jsonb,'{}'::jsonb,'CANDIDATO','{}'::jsonb,train_id,train_id),
 ('TS-SKILL-OP-CREATE-V1','P02',20,null,'{}','Router SKILL_CREATE is active','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"probe_code":"ROUTER_ACTIVE"}'::jsonb,'{"passed":true}'::jsonb,'{}'::jsonb,'CANDIDATO','{}'::jsonb,train_id,train_id),
 ('TS-SKILL-OP-CREATE-V1','P03',30,null,'{}','Active enforcement contract exists','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"probe_code":"ACTIVE_CONTRACT_PRESENT"}'::jsonb,'{"passed":true}'::jsonb,'{}'::jsonb,'CANDIDATO','{}'::jsonb,train_id,train_id),
 ('TS-SKILL-OP-CREATE-V1','P04',40,null,'{}','Active step contracts exist','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"probe_code":"ACTIVE_STEPS_PRESENT"}'::jsonb,'{"passed":true}'::jsonb,'{}'::jsonb,'CANDIDATO','{}'::jsonb,train_id,train_id),
 ('TS-SKILL-OP-CREATE-V1','P05',50,null,'{}','All active steps have active judges','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"probe_code":"ALL_ACTIVE_STEPS_JUDGED"}'::jsonb,'{"passed":true}'::jsonb,'{}'::jsonb,'CANDIDATO','{}'::jsonb,train_id,train_id),
 ('TS-SKILL-OP-CREATE-V1','P06',60,null,'{}','Pre-write execution binding gate is present','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"step_id":"pre_write_execution_binding_gate","probe_code":"STEP_PRESENT"}'::jsonb,'{"passed":true}'::jsonb,'{}'::jsonb,'CANDIDATO','{}'::jsonb,train_id,train_id),
 ('TS-SKILL-OP-CREATE-V1','P07',70,null,'{}','Destination resolution step is present','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"step_id":"destination_validate","probe_code":"STEP_PRESENT"}'::jsonb,'{"passed":true}'::jsonb,'{}'::jsonb,'CANDIDATO','{}'::jsonb,train_id,train_id),
 ('TS-SKILL-OP-CREATE-V1','P08',80,null,'{}','GitHub write step is present','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"step_id":"github_write","probe_code":"STEP_PRESENT"}'::jsonb,'{"passed":true}'::jsonb,'{}'::jsonb,'CANDIDATO','{}'::jsonb,train_id,train_id),
 ('TS-SKILL-OP-CREATE-V1','P09',90,null,'{}','GitHub readback step is present','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"step_id":"github_readback","probe_code":"STEP_PRESENT"}'::jsonb,'{"passed":true}'::jsonb,'{}'::jsonb,'CANDIDATO','{}'::jsonb,train_id,train_id),
 ('TS-SKILL-OP-CREATE-V1','P10',100,null,'{}','Contract judge step is present','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"step_id":"contract_judge","probe_code":"STEP_PRESENT"}'::jsonb,'{"passed":true}'::jsonb,'{}'::jsonb,'CANDIDATO','{}'::jsonb,train_id,train_id),
 ('TS-SKILL-OP-CREATE-V1','P11',110,null,'{}','Write requires canonical execution binding','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"key":"write_allowed_only_after_canonical_execution_binding","expected":true,"probe_code":"OP_CONTRACT_BOOL"}'::jsonb,'{"passed":true}'::jsonb,'{}'::jsonb,'CANDIDATO','{}'::jsonb,train_id,train_id),
 ('TS-SKILL-OP-CREATE-V1','P12',120,null,'{}','Runtime enable is forbidden by creation contract','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"key":"runtime_enable_allowed","expected":false,"probe_code":"OP_CONTRACT_BOOL"}'::jsonb,'{"passed":true}'::jsonb,'{}'::jsonb,'CANDIDATO','{}'::jsonb,train_id,train_id),
 ('TS-SKILL-OP-CREATE-V1','P13',130,null,'{}','Qualification binding is registered','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"probe_code":"QUALIFICATION_BINDING_PRESENT"}'::jsonb,'{"passed":true}'::jsonb,'{}'::jsonb,'CANDIDATO','{}'::jsonb,train_id,train_id),
 ('TS-SKILL-OP-CREATE-V1','A01',140,null,'{}','LF en LF','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"probe_code":"SKILL_FACTORY_ACCEPTANCE_CASE","case_id":"A01","fixture_case":"lf_ok"}'::jsonb,'{"passed":true,"acceptance_expected":"selector READY y invocacion COMPLETED con recibo"}'::jsonb,'{"false_pass":true}'::jsonb,'CANDIDATO','{"source":"frozen pg17_cases.json / lote 03","evaluation_status":"PG17_EVIDENCE_BOUND","judge_review_mode":"SAME_CONTEXT_NON_INDEPENDENT"}'::jsonb,train_id,train_id),
 ('TS-SKILL-OP-CREATE-V1','A02',150,null,'{}','SALY en SALY','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"probe_code":"SKILL_FACTORY_ACCEPTANCE_CASE","case_id":"A02","fixture_case":"saly_ok"}'::jsonb,'{"passed":true,"acceptance_expected":"selector READY y invocacion COMPLETED con recibo"}'::jsonb,'{"false_pass":true}'::jsonb,'CANDIDATO','{"source":"frozen pg17_cases.json / lote 03","evaluation_status":"PG17_EVIDENCE_BOUND","judge_review_mode":"SAME_CONTEXT_NON_INDEPENDENT"}'::jsonb,train_id,train_id),
 ('TS-SKILL-OP-CREATE-V1','A03',160,null,'{}','transversal en ambos negocios','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"probe_code":"SKILL_FACTORY_ACCEPTANCE_CASE","case_id":"A03","fixture_case":"both_lf,both_saly"}'::jsonb,'{"passed":true,"acceptance_expected":"COMPLETED y recibo en cada RUN"}'::jsonb,'{"false_pass":true}'::jsonb,'CANDIDATO','{"source":"frozen pg17_cases.json / lote 03","evaluation_status":"PG17_EVIDENCE_BOUND","judge_review_mode":"SAME_CONTEXT_NON_INDEPENDENT"}'::jsonb,train_id,train_id),
 ('TS-SKILL-OP-CREATE-V1','A04',170,null,'{}','SALY desde LF','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"probe_code":"SKILL_FACTORY_ACCEPTANCE_CASE","case_id":"A04","fixture_case":"saly_wrong"}'::jsonb,'{"passed":true,"acceptance_expected":"sin seleccion; invocador directo BLOCKED"}'::jsonb,'{"false_pass":true}'::jsonb,'CANDIDATO','{"source":"frozen pg17_cases.json / lote 03","evaluation_status":"PG17_EVIDENCE_BOUND","judge_review_mode":"SAME_CONTEXT_NON_INDEPENDENT"}'::jsonb,train_id,train_id),
 ('TS-SKILL-OP-CREATE-V1','A06',190,null,'{}','descriptor STALE','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"probe_code":"SKILL_FACTORY_ACCEPTANCE_CASE","case_id":"A06","fixture_case":"stale"}'::jsonb,'{"passed":true,"acceptance_expected":"selector BLOCKED"}'::jsonb,'{"false_pass":true}'::jsonb,'CANDIDATO','{"source":"frozen pg17_cases.json / lote 03","evaluation_status":"PG17_EVIDENCE_BOUND","judge_review_mode":"SAME_CONTEXT_NON_INDEPENDENT"}'::jsonb,train_id,train_id),
 ('TS-SKILL-OP-CREATE-V1','A07',200,null,'{}','perfil no autorizado','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"probe_code":"SKILL_FACTORY_ACCEPTANCE_CASE","case_id":"A07","fixture_case":"wrong_profile"}'::jsonb,'{"passed":true,"acceptance_expected":"seleccion excluida; directo BLOCKED"}'::jsonb,'{"false_pass":true}'::jsonb,'CANDIDATO','{"source":"frozen pg17_cases.json / lote 03","evaluation_status":"PG17_EVIDENCE_BOUND","judge_review_mode":"SAME_CONTEXT_NON_INDEPENDENT"}'::jsonb,train_id,train_id),
 ('TS-SKILL-OP-CREATE-V1','A09',220,null,'{}','escritura sin autoridad','DETERMINISTIC','AUTOMATED','CRITICAL','{}'::jsonb,'{"probe_code":"SKILL_FACTORY_ACCEPTANCE_CASE","case_id":"A09","fixture_case":"write_denied"}'::jsonb,'{"passed":true,"acceptance_expected":"SKILL_NOT_AUTHORIZED_FOR_PROFILE"}'::jsonb,'{"false_pass":true}'::jsonb,'CANDIDATO','{"source":"frozen pg17_cases.json / lote 03","evaluation_status":"PG17_EVIDENCE_BOUND","judge_review_mode":"SAME_CONTEXT_NON_INDEPENDENT"}'::jsonb,train_id,train_id);
 INSERT INTO public.lf_test_requirement_bindings(binding_code,subject_type,subject_code,characteristic_code,suite_code,required,min_pass_rate,false_pass_tolerance,independent_review_required,rollback_required,currentness_mode,activation_condition,effective_from,status,created_by_execution_id,updated_by_execution_id)
 VALUES ('BIND-OP-SKILL-CREATE-V1','OPERATION','CREACION_SKILL_LF',null,'TS-SKILL-OP-CREATE-V1',true,1.0,0,false,false,'EXACT_REVISION','{"type":"ALWAYS"}'::jsonb,clock_timestamp(),'ACTIVE',train_id,train_id);
 IF (SELECT count(*) FROM public.lf_test_suite_cases WHERE suite_code='TS-SKILL-OP-CREATE-V1')<>20 OR (SELECT count(*) FROM public.lf_test_suite_cases WHERE suite_code='TS-SKILL-OP-CREATE-V1' AND test_code ~ '^A(0[1-9]|10)$')<>7 OR NOT EXISTS(SELECT 1 FROM public.lf_test_requirement_bindings WHERE binding_code='BIND-OP-SKILL-CREATE-V1' AND subject_type='OPERATION' AND required AND min_pass_rate=1 AND false_pass_tolerance=0 AND independent_review_required=false AND currentness_mode='EXACT_REVISION') THEN RAISE EXCEPTION 'SC09_MATRIX_SHAPE_DRIFT'; END IF;
 RAISE NOTICE 'SC09_MATRIX_SHAPE_VERIFIED_20_CASES';
END $sc09$;

CREATE OR REPLACE FUNCTION public.lf_eval_strategy_matrix_probe_v1(p_probe jsonb, p_subject_type text, p_subject_code text, p_revision_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare pc text:=p_probe->>'probe_code'; ok boolean:=false; actual jsonb:='{}'::jsonb; cnt int; sid bigint; def text; rp jsonb; expb boolean; actb boolean; st text; canary jsonb;
begin
 if p_subject_type='STRATEGY' then select id into sid from public.lf_strategy_snapshots where snapshot_code=p_subject_code order by id desc limit 1; end if;
 case pc
 when 'S36_WP3_ASSET_LIFECYCLE' then actual:=public.lf_s36_wp3_asset_lifecycle_probe_v1(p_subject_code,p_probe->>'case_code'); ok:=coalesce((actual->>'passed')::boolean,false);
 when 'OP_REGISTRY_STATE_VALID' then select exists(select 1 from public.lf_operation_registry r join lf_ops.estados_catalogo s on s.state_code=r.lifecycle_state_code and s.entity_type='OPERATION_LIFECYCLE' and s.status='VIGENTE' where r.operation_code=p_subject_code) into ok;
 when 'ROUTER_ACTIVE' then select exists(select 1 from public.lf_router_action_registry where operation_code=p_subject_code and status='ACTIVE') into ok;
 when 'ACTIVE_CONTRACT_PRESENT' then select exists(select 1 from public.lf_operation_contracts where operation_code=p_subject_code and status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')) into ok;
 when 'ACTIVE_STEPS_PRESENT' then select exists(select 1 from public.lf_operation_step_contracts where operation_code=p_subject_code and status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')) into ok;
 when 'ALL_ACTIVE_STEPS_JUDGED' then select not exists(select 1 from public.lf_operation_step_contracts s where s.operation_code=p_subject_code and s.status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO') and (s.mini_judge_code is null or not exists(select 1 from public.lf_operation_judges j where j.operation_code=p_subject_code and j.judge_code=s.mini_judge_code and j.status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')))) into ok;
 when 'STEP_PRESENT' then select exists(select 1 from public.lf_operation_step_contracts where operation_code=p_subject_code and step_id=p_probe->>'step_id' and status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')) into ok;
 when 'INITIAL_LIFECYCLE_TABLE_DRIVEN' then select count(*) into cnt from information_schema.columns where table_schema='public' and table_name=p_probe->>'table_name' and column_name='lifecycle_state_code' and column_default is null; ok:=(cnt=1 and public.lf_lifecycle_initial_state_v1(p_probe->>'entity_type') is not null and exists(select 1 from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname=p_probe->>'table_name' and t.tgname like '%initial_lifecycle%' and not t.tgisinternal));
 when 'QUALIFICATION_BINDING_PRESENT' then select exists(select 1 from public.lf_test_requirement_bindings where subject_type='OPERATION' and subject_code=p_subject_code and status='ACTIVE') into ok;
 when 'ROUTER_NATURAL_ACTION' then rp:=public.lf_router_resolve_v1(p_probe->>'request',null,null,'STRATEGY','ROUTER'); ok:=((rp->>'status'='READY_TO_EXECUTE' and rp->>'action_code'=p_probe->>'expected_action' and rp->>'operation_code'=p_subject_code) or (rp->>'status'='BLOCKED' and rp->>'blocking_code'='BLOCK_OPERATION_QUALIFICATION_REQUIRED' and rp->>'operation_code'=p_subject_code and exists(select 1 from public.lf_router_action_registry a where a.operation_code=p_subject_code and a.action_code=p_probe->>'expected_action' and a.status='ACTIVE'))); actual:=rp;
 when 'FUNCTION_TABLE_DRIVEN' then select pg_get_functiondef(to_regprocedure('public.'||(p_probe->>'function_signature'))) into def; ok:=(def is not null and (strpos(def,'lf_lifecycle_resolve_transition_v1')>0 or strpos(def,'lf_lifecycle_transition_spec_v1')>0) and lower(def) !~ 'lifecycle_state_code\s*(=|in\s*\()\s*''strategy_(planned|active|closed|superseded)''');
 when 'FUNCTION_TERMINAL_HELPER' then select pg_get_functiondef(to_regprocedure('public.'||(p_probe->>'function_signature'))) into def; ok:=(def is not null and strpos(def,'lf_lifecycle_state_is_terminal_v1')>0);
 when 'TRIGGER_PRESENT' then select exists(select 1 from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname=p_probe->>'table_name' and t.tgname=p_probe->>'trigger_name' and not t.tgisinternal) into ok;
 when 'OP_CONTRACT_BOOL' then expb:=(p_probe->>'expected')::boolean; select (c.allowed->>(p_probe->>'key'))::boolean into actb from public.lf_operation_contracts c where c.operation_code=p_subject_code and c.status='ACTIVE_ENFORCEMENT' order by c.updated_at desc limit 1; ok:=(actb is not distinct from expb); actual:=jsonb_build_object('actual',actb,'expected',expb);
 when 'STRATEGY_STATE_CATALOG_VALID' then select exists(select 1 from public.lf_strategy_snapshots s join lf_ops.estados_catalogo e on e.state_code=s.lifecycle_state_code and e.entity_type='STRATEGY_LIFECYCLE' and e.status='VIGENTE' where s.id=sid) into ok;
 when 'STRATEGY_NOT_TERMINAL' then select not public.lf_lifecycle_state_is_terminal_v1('STRATEGY_LIFECYCLE',lifecycle_state_code) into ok from public.lf_strategy_snapshots where id=sid;
 when 'STRATEGY_REVISION_MATCH' then ok:=(public.lf_strategy_revision_sha256_v1(sid)=p_revision_sha256); actual:=jsonb_build_object('actual_revision',public.lf_strategy_revision_sha256_v1(sid),'expected_revision',p_revision_sha256);
 when 'STRATEGY_CHARACTERISTICS_COMPLETE' then select not exists(select 1 from public.lf_strategy_test_characteristic_catalog k where k.status='ACTIVE' and not exists(select 1 from public.lf_strategy_test_characteristics c where c.snapshot_id=sid and c.characteristic_code=k.characteristic_code and c.enabled is not null)) into ok;
 when 'STRATEGY_CONDITIONAL_BINDINGS_RESOLVED' then select not exists(select 1 from public.lf_strategy_test_characteristics c where c.snapshot_id=sid and c.enabled is true and not exists(select 1 from public.lf_test_requirement_bindings b where b.subject_type='STRATEGY' and b.subject_code='*' and b.characteristic_code=c.characteristic_code and b.status='ACTIVE')) into ok;
 when 'EXECUTOR_OPERATIONAL' then select lifecycle_state_code into st from public.lf_operation_registry where operation_code='EJECUCION_ESTRATEGIA_LF'; ok:=(st=public.lf_lifecycle_action_target_state_v1('OPERATION_LIFECYCLE','PROMOTE_OPERATION'));
 when 'STRATEGY_POLICY_FINGERPRINT_PRESENT' then select coalesce(metadata->>'policy_set_fingerprint','')<>'' into ok from public.lf_strategy_snapshots where id=sid;
 when 'STRATEGY_UNIQUE_CODE_VERSION' then select count(*)=1 into ok from public.lf_strategy_snapshots s join public.lf_strategy_snapshots x on x.snapshot_code=s.snapshot_code and x.version=s.version where s.id=sid;
 when 'STRATEGY_START_TRANSITION_PRESENT' then begin perform public.lf_lifecycle_transition_spec_v1('STRATEGY_LIFECYCLE',(select lifecycle_state_code from public.lf_strategy_snapshots where id=sid),'START_EXECUTION'); ok:=true; exception when others then ok:=false; end;
 when 'STRATEGY_CURRENT_VERSION' then select id=(select max(id) from public.lf_strategy_snapshots x where x.snapshot_code=s.snapshot_code) into ok from public.lf_strategy_snapshots s where s.id=sid;
 when 'STRATEGY_ASSURANCE_DECLARATION' then select jsonb_typeof(metadata->'test_assurance'->(p_probe->>'assurance_key'))='object' into ok from public.lf_strategy_snapshots where id=sid;
 when 'STRATEGY_ASSURANCE_EVIDENCE' then select jsonb_typeof(metadata->'test_assurance'->(p_probe->>'assurance_key')->'evidence_refs')='array' and jsonb_array_length(metadata->'test_assurance'->(p_probe->>'assurance_key')->'evidence_refs')>0 into ok from public.lf_strategy_snapshots where id=sid;
 when 'STRATEGY_UNQUALIFIED_EXECUTION_BLOCK' then canary:=public.lf_canary_strategy_unqualified_execution_block_v1(sid); ok:=coalesce((canary->>'passed')::boolean,false); actual:=canary;
 when 'STRATEGY_QUALIFICATION_INVALIDATION' then canary:=public.lf_canary_strategy_material_change_invalidates_qualification_v1(sid); ok:=coalesce((canary->>'passed')::boolean,false); actual:=canary;
 when 'ROUTE_GUARD_SERVER_BOUND' then
   select pg_get_functiondef('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure) into def;
   ok:=(
     to_regprocedure('public.lf_canonical_route_guard_classify_v1(text,text,boolean)') is not null
     and to_regprocedure('public.lf_strategy_canonical_route_guard_v1(text,text,boolean)') is not null
     and strpos(coalesce(def,''),'lf_strategy_canonical_route_guard_v1')>0
     and strpos(coalesce(def,''),'canonical_route_guard_receipt')>0
     and exists(
       select 1 from public.lf_operation_steps
       where operation_code=p_subject_code and step_id='pre_write_execution_binding_gate' and active=true
     )
     and exists(
       select 1 from public.lf_operation_step_judge_bindings
       where operation_code=p_subject_code and step_id='pre_write_execution_binding_gate' and status='ACTIVE_ENFORCEMENT'
     )
   );
   actual:=jsonb_build_object('server_enforced',ok,'operation_code',p_subject_code,'step_id','pre_write_execution_binding_gate');
 when 'ROUTE_GUARD_CLASSIFICATION' then
   actual:=public.lf_canonical_route_guard_classify_v1(
     p_probe->>'canonical_route',p_probe->>'selected_route',coalesce((p_probe->>'explicit_exploration')::boolean,false)
   );
   ok:=(
     actual->>'decision'=p_probe->>'expected_decision'
     and coalesce((actual->>'canonical_effect_allowed')::boolean,false)=coalesce((p_probe->>'expected_canonical_effect_allowed')::boolean,false)
     and coalesce((actual->>'ask_user')::boolean,false)=coalesce((p_probe->>'expected_ask_user')::boolean,false)
   );
 when 'ROUTE_GUARD_CLAIM_SURFACES' then
   select count(distinct obligation_code) into cnt
   from public.lf_assurance_obligation_catalog
   where claim_code='STRATEGY_ROUTER_AUTHENTIC_V1' and required=true;
   ok:=(
     exists(select 1 from public.lf_assurance_claim_catalog where claim_code='STRATEGY_ROUTER_AUTHENTIC_V1' and criticality='CRITICAL')
     and cnt=10
     and exists(
       select 1 from public.lf_assurance_subject_bindings
       where subject_code=p_subject_code and standard_claim_code='STRATEGY_ROUTER_AUTHENTIC_V1' and required=true
     )
   );
   actual:=jsonb_build_object('required_obligation_count',cnt,'claim_code','STRATEGY_ROUTER_AUTHENTIC_V1','subject_code',p_subject_code);
 when 'SKILL_FACTORY_ACCEPTANCE_CASE' then
   -- Pre-production qualification only. Verify already executed isolated PG17 cases
   -- against the governed SC-07 Train and the exact live runtime implementations.
   -- No fixture rows or handler calls in production; no integral pilot closure claim.
   actual:=jsonb_build_object('case_id',p_probe->>'case_id',
     'fixture_cases',case p_probe->>'case_id'
       when 'A01' then '["lf_ok"]'::jsonb
       when 'A02' then '["saly_ok"]'::jsonb
       when 'A03' then '["both_lf","both_saly"]'::jsonb
       when 'A04' then '["saly_wrong"]'::jsonb
       when 'A06' then '["stale"]'::jsonb
       when 'A07' then '["wrong_profile"]'::jsonb
       when 'A09' then '["write_denied"]'::jsonb
       else null end,
     'evidence','{"kind":"PG17_EXECUTED_CASE_EVIDENCE","source_pr":5086,"ci_run_id":"47607044994","ci_job_id":"145947921292","head":"bc0a662961a4ff80d5f520bfeb41fc67016e84d1","merge_sha":"d5191bc907d1d7f87df25a9d8b5dd3964906fb66","test_blob":"6985848d3fa5dabefdf541fc4082f331759a1db1","migration_blob":"8a53b405871834a8577154310e8473b51fcd4eb9","train_execution_id":"EXEC-DB-TRAIN-PR5086-20261206025000-R47607139001","markers":[{"k":"lf_ok","line":"2026-12-06T04:13:06.5952444Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case lf_ok"},{"k":"saly_ok","line":"2026-12-06T04:13:06.5970943Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case saly_ok"},{"k":"both_lf","line":"2026-12-06T04:13:06.5989918Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case both_lf"},{"k":"both_saly","line":"2026-12-06T04:13:06.6000862Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case both_saly"},{"k":"saly_wrong","line":"2026-12-06T04:13:06.6007261Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case saly_wrong"},{"k":"stale","line":"2026-12-06T04:13:06.6068416Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case stale"},{"k":"wrong_profile","line":"2026-12-06T04:13:06.6013492Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case wrong_profile"},{"k":"write_denied","line":"2026-12-06T04:13:06.6124749Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:709: NOTICE:  PASS write_denied"}],"scope":"DISPOSABLE_PG17_REAL_FUNCTIONS_SYNTHETIC_FIXTURES"}'::jsonb);
   ok:=coalesce(p_subject_type='OPERATION' and p_subject_code='CREACION_SKILL_LF'
     and p_revision_sha256='93232df5fe0cbfd410d5e8eb40bc6df4ce9eb27385c920d8e26981596c80626a'
     and actual->'fixture_cases' <> 'null'::jsonb
     and p_probe->>'fixture_case'=(select string_agg(v,',' order by ord) from jsonb_array_elements_text(actual->'fixture_cases') with ordinality x(v,ord))
     and exists(select 1 from public.lf_operation_registry where operation_code=p_subject_code and version='v0.8')
     and exists(select 1 from public.lf_operation_execution e where e.execution_id='EXEC-DB-TRAIN-PR5086-20261206025000-R47607139001'
       and e.operation_code='ACTUALIZACION_DB_LF' and e.status='COMPLETED'
       and e.manifest->>'head_sha'='bc0a662961a4ff80d5f520bfeb41fc67016e84d1'
       and e.manifest#>>'{closure_evidence,parity}'='PASS'
       and e.manifest#>>'{closure_evidence,merge_sha}'='d5191bc907d1d7f87df25a9d8b5dd3964906fb66'
       and e.manifest#>>'{closure_evidence,train_run_id}'='47607139001'
       and e.manifest#>>'{closure_evidence,ledger,name}'='lf_skill_business_scope_guard_v1')
     and md5(pg_get_functiondef(to_regprocedure('public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)')))='5518b63ac3a1707ffeda5989a9f1d5c4'
     and md5(pg_get_functiondef(to_regprocedure('public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)')))='393e593fdbaf1cd37031ebd3ca429aaf'
     and md5(pg_get_functiondef(to_regprocedure('public.lf_skill_invoke_v1(text,text,jsonb)')))='27305b47b6d5d67226e21731f2a036bb'
     ,false);
   actual:=actual||jsonb_build_object('evidence_current',ok,'execution_mode','EXACT_PG17_EVIDENCE_READBACK');
 else ok:=false; actual:=jsonb_build_object('error','UNKNOWN_PROBE_CODE','probe_code',pc);
 end case;
 return jsonb_build_object('passed',coalesce(ok,false),'probe_code',pc,'actual',actual,'status_override',actual->>'status_override');
end
$function$;
DO $verify$ BEGIN IF (SELECT proacl::text FROM pg_proc WHERE oid='public.lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)'::regprocedure) IS DISTINCT FROM '{=X/postgres,postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}' THEN RAISE EXCEPTION 'SC09_PROBE_ACL_DRIFT'; END IF; END $verify$;
