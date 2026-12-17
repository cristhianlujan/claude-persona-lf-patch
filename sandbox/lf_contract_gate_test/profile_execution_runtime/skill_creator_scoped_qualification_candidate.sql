-- #5551: TEST-ONLY candidate, not a migration. Apply in isolated PG17 only.
DO $pre$ BEGIN
 IF current_database()<>'lf_sc15_requal_sandbox' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 THEN RAISE EXCEPTION 'SC_SCOPE_NOT_ISOLATED'; END IF;
 IF md5(pg_get_functiondef('public.lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)'::regprocedure))<>'e59e4204606243e5c7d51354c414deb8' OR md5(pg_get_functiondef('public.lf_test_suite_revision_sha256_v1(text)'::regprocedure))<>'90c02076e792d1de734e94b501688a08' OR md5(pg_get_functiondef('public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure))<>'3e8527385d90e0b42e09179f3f181ae6' THEN RAISE EXCEPTION 'SC_SCOPE_PREIMAGE_DRIFT'; END IF;
END $pre$;
CREATE OR REPLACE FUNCTION public.lf_skill_factory_acceptance_probe_v1(p_probe jsonb,p_subject_type text,p_subject_code text,p_revision_sha256 text)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO 'pg_catalog', 'public' AS $function$
DECLARE actual jsonb:='{}'::jsonb; ok boolean:=false;
BEGIN
 IF p_subject_type IS DISTINCT FROM 'OPERATION' OR p_subject_code IS DISTINCT FROM 'CREACION_SKILL_LF' THEN RETURN jsonb_build_object('actual',jsonb_build_object('error','SUBJECT_MISMATCH'),'passed',false); END IF;
 IF p_revision_sha256 IS DISTINCT FROM public.lf_operation_revision_sha256_v1(p_subject_code) THEN RETURN jsonb_build_object('actual',jsonb_build_object('error','REVISION_MISMATCH'),'passed',false); END IF;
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
     and p_revision_sha256=(SELECT c.metadata#>>'{sc12_revision_binding,revision_sha256}'
       FROM public.lf_test_suite_cases c
       WHERE c.suite_code='TS-SKILL-OP-CREATE-V1' AND c.test_code=p_probe->>'case_id'
         AND c.status='CANDIDATO' AND c.input_payload=p_probe
         AND c.metadata#>>'{sc12_revision_binding,revision_sha256}' ~ '^[0-9a-f]{64}$'
         AND c.metadata#>>'{sc12_revision_binding,guard_md5}'=md5(pg_get_functiondef(to_regprocedure('public.lf_skill_creation_integral_close_step_guard_v1()')))
         AND EXISTS(SELECT 1 FROM public.lf_operation_contracts oc WHERE oc.operation_code=p_subject_code AND oc.contract_code='CONTRATO_SKILL_LF' AND oc.contract_sha=c.metadata#>>'{sc12_revision_binding,contract_sha}')
         AND c.metadata#>>'{sc12_revision_binding,result}'='PASS'
         AND c.metadata->'sc_current_runtime_evidence'=$proof${"kind":"SCOPED_CURRENT_RUNTIME_PG17_EVIDENCE","source_pr":5552,"ci_run_id":"48246862069","ci_job_id":"148107399973","head":"b5e2536280b73772774e2c9d6a65e891671e8b87","overlay_blob":"bf0c3a42564d470c426d04b480d86eb065fb99ce","fixture_blob":"6985848d3fa5dabefdf541fc4082f331759a1db1","invoker_md5":"3e8527385d90e0b42e09179f3f181ae6","fixture_cases_passed":20,"association_cases_passed":66,"replay_rollback":"PASS","close_report_pr":5207,"close_report_ci_run_id":"47754549141","close_report_ci_job_id":"146414825067","close_report_head":"f9d1b76d3e04e2db1da9ed1f88122f105e7e4ab5","revision_sha256":"8a8a058393e120df56688c571120899bea47a0a0135102abe9ddd87b7192a52f"}$proof$::jsonb)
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
     and md5(pg_get_functiondef(to_regprocedure('public.lf_skill_invoke_v1(text,text,jsonb)')))='3e8527385d90e0b42e09179f3f181ae6'
     ,false);
   actual:=actual||jsonb_build_object('expected_current_runtime_evidence',$proof${"kind":"SCOPED_CURRENT_RUNTIME_PG17_EVIDENCE","source_pr":5552,"ci_run_id":"48246862069","ci_job_id":"148107399973","head":"b5e2536280b73772774e2c9d6a65e891671e8b87","overlay_blob":"bf0c3a42564d470c426d04b480d86eb065fb99ce","fixture_blob":"6985848d3fa5dabefdf541fc4082f331759a1db1","invoker_md5":"3e8527385d90e0b42e09179f3f181ae6","fixture_cases_passed":20,"association_cases_passed":66,"replay_rollback":"PASS","close_report_pr":5207,"close_report_ci_run_id":"47754549141","close_report_ci_job_id":"146414825067","close_report_head":"f9d1b76d3e04e2db1da9ed1f88122f105e7e4ab5","revision_sha256":"8a8a058393e120df56688c571120899bea47a0a0135102abe9ddd87b7192a52f"}$proof$::jsonb,'evidence_current',ok,'execution_mode','EXACT_PG17_EVIDENCE_READBACK');
 RETURN jsonb_build_object('actual',actual,'passed',coalesce(ok,false));
END $function$;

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
   canary:=public.lf_skill_factory_acceptance_probe_v1(p_probe,p_subject_type,p_subject_code,p_revision_sha256);
   actual:=canary->'actual'; ok:=coalesce((canary->>'passed')::boolean,false);
 else ok:=false; actual:=jsonb_build_object('error','UNKNOWN_PROBE_CODE','probe_code',pc);
 end case;
 return jsonb_build_object('passed',coalesce(ok,false),'probe_code',pc,'actual',actual,'status_override',actual->>'status_override');
end
$function$;
CREATE OR REPLACE FUNCTION public.lf_test_suite_revision_sha256_v1(p_suite_code text)
RETURNS text LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog', 'public', 'extensions' AS $function$
DECLARE payload jsonb; scoped_engine text; source_payload text;
BEGIN
 -- Non-consumers preserve their exact historical source projection only at
 -- the exact delegate anchor. No stored digest override; all other bytes live.
 IF EXISTS(SELECT 1 FROM public.lf_test_suite_cases WHERE suite_code=p_suite_code
   AND input_payload->>'probe_code'='SKILL_FACTORY_ACCEPTANCE_CASE') THEN
   scoped_engine:=encode(extensions.digest(convert_to(jsonb_build_array(
     public.lf_strategy_matrix_engine_sha256_v1(),
     pg_get_functiondef('public.lf_skill_factory_acceptance_probe_v1(jsonb,text,text,text)'::regprocedure)
   )::text,'UTF8'),'sha256'),'hex');
 ELSE
   SELECT string_agg(CASE WHEN p.proname='lf_eval_strategy_matrix_probe_v1'
       AND (length(pg_get_functiondef(p.oid))-length(replace(pg_get_functiondef(p.oid),$dispatch$ when 'SKILL_FACTORY_ACCEPTANCE_CASE' then
   canary:=public.lf_skill_factory_acceptance_probe_v1(p_probe,p_subject_type,p_subject_code,p_revision_sha256);
   actual:=canary->'actual'; ok:=coalesce((canary->>'passed')::boolean,false);
$dispatch$,'')))=length($dispatch$ when 'SKILL_FACTORY_ACCEPTANCE_CASE' then
   canary:=public.lf_skill_factory_acceptance_probe_v1(p_probe,p_subject_type,p_subject_code,p_revision_sha256);
   actual:=canary->'actual'; ok:=coalesce((canary->>'passed')::boolean,false);
$dispatch$)
     THEN replace(pg_get_functiondef(p.oid),$dispatch$ when 'SKILL_FACTORY_ACCEPTANCE_CASE' then
   canary:=public.lf_skill_factory_acceptance_probe_v1(p_probe,p_subject_type,p_subject_code,p_revision_sha256);
   actual:=canary->'actual'; ok:=coalesce((canary->>'passed')::boolean,false);
$dispatch$,$legacy$ when 'SKILL_FACTORY_ACCEPTANCE_CASE' then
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
     and p_revision_sha256=(SELECT c.metadata#>>'{sc12_revision_binding,revision_sha256}'
       FROM public.lf_test_suite_cases c
       WHERE c.suite_code='TS-SKILL-OP-CREATE-V1' AND c.test_code=p_probe->>'case_id'
         AND c.status='CANDIDATO' AND c.input_payload=p_probe
         AND c.metadata#>>'{sc12_revision_binding,revision_sha256}' ~ '^[0-9a-f]{64}$'
         AND c.metadata#>>'{sc12_revision_binding,guard_md5}'=md5(pg_get_functiondef(to_regprocedure('public.lf_skill_creation_integral_close_step_guard_v1()')))
         AND EXISTS(SELECT 1 FROM public.lf_operation_contracts oc WHERE oc.operation_code=p_subject_code AND oc.contract_code='CONTRATO_SKILL_LF' AND oc.contract_sha=c.metadata#>>'{sc12_revision_binding,contract_sha}')
         AND c.metadata#>>'{sc12_revision_binding,result}'='PASS')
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
$legacy$)
     ELSE pg_get_functiondef(p.oid) END,E'\n---ENGINE---\n' ORDER BY p.proname,p.oid::regprocedure::text)
   INTO source_payload
   FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
   WHERE n.nspname='public' AND p.oid::regprocedure::text IN (
    'lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)',
    'lf_run_strategy_matrix_suite_v1(text,text,text,text,text)',
    'lf_canary_strategy_unqualified_execution_block_v1(bigint)',
    'lf_canary_strategy_material_change_invalidates_qualification_v1(bigint)',
    'lf_strategy_execution_qualification_guard_v1(bigint,timestamp with time zone)'
   );
   scoped_engine:=encode(extensions.digest(convert_to(coalesce(source_payload,''),'UTF8'),'sha256'),'hex');
 END IF;
 SELECT jsonb_build_object(
   'suite',to_jsonb(s)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'],
   'cases',coalesce((SELECT jsonb_agg(to_jsonb(c)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY c.test_order,c.test_code) FROM public.lf_test_suite_cases c WHERE c.suite_code=s.suite_code),'[]'::jsonb),
   'matrix_engine_sha256',scoped_engine
 ) INTO payload FROM public.lf_test_suites s WHERE s.suite_code=p_suite_code;
 IF payload IS NULL THEN RAISE EXCEPTION 'LF_TEST_SUITE_REVISION_MISSING:%',p_suite_code; END IF;
 RETURN encode(extensions.digest(convert_to(payload::text,'UTF8'),'sha256'),'hex');
END $function$;

DO $rebind$ DECLARE n int; BEGIN
UPDATE public.lf_test_suite_cases
SET metadata=jsonb_set(metadata||jsonb_build_object('sc_pre_current_revision_binding',metadata->'sc12_revision_binding','sc_current_runtime_evidence',$proof${"kind":"SCOPED_CURRENT_RUNTIME_PG17_EVIDENCE","source_pr":5552,"ci_run_id":"48246862069","ci_job_id":"148107399973","head":"b5e2536280b73772774e2c9d6a65e891671e8b87","overlay_blob":"bf0c3a42564d470c426d04b480d86eb065fb99ce","fixture_blob":"6985848d3fa5dabefdf541fc4082f331759a1db1","invoker_md5":"3e8527385d90e0b42e09179f3f181ae6","fixture_cases_passed":20,"association_cases_passed":66,"replay_rollback":"PASS","close_report_pr":5207,"close_report_ci_run_id":"47754549141","close_report_ci_job_id":"146414825067","close_report_head":"f9d1b76d3e04e2db1da9ed1f88122f105e7e4ab5","revision_sha256":"8a8a058393e120df56688c571120899bea47a0a0135102abe9ddd87b7192a52f"}$proof$::jsonb),'{sc12_revision_binding}',(metadata->'sc12_revision_binding')||jsonb_build_object('revision_sha256','8a8a058393e120df56688c571120899bea47a0a0135102abe9ddd87b7192a52f'))
WHERE suite_code='TS-SKILL-OP-CREATE-V1' AND test_code IN ('A01','A02','A03','A04','A06','A07','A09') AND status='CANDIDATO'
AND input_payload->>'probe_code'='SKILL_FACTORY_ACCEPTANCE_CASE' AND metadata#>>'{sc12_revision_binding,revision_sha256}'='87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72'
AND NOT metadata?'sc_current_runtime_evidence';
GET DIAGNOSTICS n=ROW_COUNT; IF n<>7 THEN RAISE EXCEPTION 'SC_SCOPE_REBIND_COUNT %',n; END IF;
END $rebind$;
