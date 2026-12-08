-- #5515 / #5518. Frozen J18 candidate 73e37f880306e0a44ba9719cc2858a30518dc55f27a36b686c1472199a499f99; W6 REASONED only.
-- Publish one judge, retain R1 and the two existing recorder definitions.
-- New target receipt for this exact frozen invocation; legacy receipt verification unchanged.
BEGIN;
DO $authority$
DECLARE tr text; n int;
BEGIN
 SELECT count(*),min(execution_id) INTO n,tr FROM public.lf_operation_execution
 WHERE operation_code='ACTUALIZACION_DB_LF' AND target_type='MIGRATION' AND status='IN_PROGRESS'
 AND target_repo='cristhianlujan/claude-persona-lf-patch' AND target_code~'^[0-9]{14}_lf_j18_contextual_judge_v3$'
 AND target_path='supabase/migrations/'||target_code||'.sql' AND manifest->>'producer'='lf-migration-merge-train'
 AND execution_id=concat('EXEC-DB-TRAIN-PR',manifest->>'pr','-',left(target_code,14),'-R',manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->'valid' IS DISTINCT FROM 'true'::jsonb
 THEN RAISE EXCEPTION 'J18_TRAIN_AUTHORITY_REQUIRED'; END IF;
 IF pg_get_functiondef('public.lf_j18_train_effect_capture_v1(text,text,text,text,text,text)'::regprocedure) IS DISTINCT FROM $cap_pre$CREATE OR REPLACE FUNCTION public.lf_j18_train_effect_capture_v1(p_parent text, p_run text, p_train text, p_phase text, p_expected_postimage text, p_diff_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE b jsonb; prior jsonb; live_sha text; live_rev text; result jsonb; st text;
BEGIN
 IF p_phase NOT IN ('BEFORE','AFTER') OR coalesce(p_expected_postimage,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_diff_sha256,'') !~ '^[0-9a-f]{64}$'
 THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_INPUT_INVALID'; END IF;
 SELECT status,manifest->'j18_effect_binding_v1' INTO st,prior FROM public.lf_operation_execution WHERE execution_id=p_train FOR UPDATE;
 IF st IS DISTINCT FROM 'IN_PROGRESS' OR public.lf_router_downstream_authority_validate_v1(p_train)->'valid' IS DISTINCT FROM 'true'::jsonb
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=p_parent AND status='IN_PROGRESS')
 THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_AUTHORITY_INVALID';END IF;
 b:=public.lf_j18_effect_context_v1(p_parent,p_run,p_train);
 IF b->'valid' IS DISTINCT FROM 'true'::jsonb OR b->>'diff_sha256' IS DISTINCT FROM p_diff_sha256 OR b->>'preimage_sha256'=p_expected_postimage
 THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_BINDING_INVALID:%',b->>'code';END IF;
 live_sha:=encode(extensions.digest(convert_to(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure),'UTF8'),'sha256'),'hex');
 live_rev:=public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF');
 IF p_phase='BEFORE' THEN
  IF prior IS NOT NULL OR live_sha IS DISTINCT FROM b->>'preimage_sha256' OR live_rev IS DISTINCT FROM b->>'operation_revision'
  THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_PREIMAGE_DRIFT'; END IF;
  result:=b||jsonb_build_object('schema_version','LF_J18_TRAIN_EFFECT_BINDING_V1','status','BEFORE_CAPTURED','expected_postimage_sha256',p_expected_postimage,'before_sha256',live_sha);
 ELSE
  IF prior->>'status' IS DISTINCT FROM 'BEFORE_CAPTURED' OR prior->>'expected_postimage_sha256' IS DISTINCT FROM p_expected_postimage
  OR (prior-'schema_version'-'status'-'expected_postimage_sha256'-'before_sha256') IS DISTINCT FROM b
  OR live_sha IS DISTINCT FROM p_expected_postimage OR live_sha IS NOT DISTINCT FROM prior->>'before_sha256'
  THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_POSTIMAGE_DRIFT'; END IF;
  result:=prior||jsonb_build_object('status','EFFECT_CAPTURED','after_sha256',live_sha,'after_operation_revision',live_rev,'semantic_certified',false);
 END IF;
 UPDATE public.lf_operation_execution SET manifest=manifest||jsonb_build_object('j18_effect_binding_v1',result) WHERE execution_id=p_train AND status='IN_PROGRESS';
 RETURN result;
END $function$
$cap_pre$
 OR pg_get_functiondef('public.lf_j18_train_effect_readback_v1(text,text,text)'::regprocedure) IS DISTINCT FROM $rb_pre$CREATE OR REPLACE FUNCTION public.lf_j18_train_effect_readback_v1(p_parent text, p_run text, p_train text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE b jsonb; tr public.lf_operation_execution%ROWTYPE; r jsonb; live_sha text; live_rev text;
BEGIN
 b:=public.lf_j18_effect_context_v1(p_parent,p_run,p_train);
 IF b->'valid' IS DISTINCT FROM 'true'::jsonb THEN RETURN b;END IF;
 SELECT * INTO tr FROM public.lf_operation_execution WHERE execution_id=p_train;
 r:=tr.manifest->'j18_effect_binding_v1';
 IF tr.status IS DISTINCT FROM 'COMPLETED' OR tr.manifest->'operation_closed' IS DISTINCT FROM 'true'::jsonb
 OR tr.manifest#>>'{closure_evidence,parity}' IS DISTINCT FROM 'PASS'
 OR tr.manifest#>>'{closure_evidence,ledger,version}' IS DISTINCT FROM left(tr.target_code,14)
 OR tr.manifest#>>'{closure_evidence,ledger,name}' IS DISTINCT FROM substr(tr.target_code,16)
 OR coalesce(tr.manifest#>>'{closure_evidence,merge_sha}','') !~ '^[0-9a-f]{40}$'
 OR r->>'schema_version' IS DISTINCT FROM 'LF_J18_TRAIN_EFFECT_BINDING_V1' OR r->>'status' IS DISTINCT FROM 'EFFECT_CAPTURED'
 OR (r-'schema_version'-'status'-'expected_postimage_sha256'-'before_sha256'-'after_sha256'-'after_operation_revision'-'semantic_certified') IS DISTINCT FROM b
 OR r->>'before_sha256' IS DISTINCT FROM b->>'preimage_sha256' OR r->>'after_sha256' IS DISTINCT FROM r->>'expected_postimage_sha256'
 OR r->>'after_sha256' IS NOT DISTINCT FROM r->>'before_sha256'
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_effect_guard g WHERE g.execution_id=p_train AND g.effect_scope='MIGRATION:'||left(tr.target_code,14) AND g.effect_request_sha256=b->>'migration_sha256' AND g.state='SUCCEEDED' AND g.receipt#>>'{apply_receipt,status}'='PASS' AND g.receipt#>>'{apply_receipt,ledger_version}'=left(tr.target_code,14) AND g.receipt#>>'{apply_receipt,ledger_name}'=substr(tr.target_code,16))
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_steps s WHERE s.operation_code=tr.operation_code AND s.active AND s.required)
 OR EXISTS(SELECT 1 FROM public.lf_operation_steps s LEFT JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=s.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' LEFT JOIN public.lf_operation_execution_steps es ON es.execution_id=p_train AND es.step_id=s.step_id AND es.step_order=s.step_order WHERE s.operation_code=tr.operation_code AND s.active AND s.required AND (j.clean_result_value IS NULL OR es.status IS DISTINCT FROM j.clean_result_value))
 THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_TRAIN_NOT_VERIFIED');END IF;
 live_sha:=encode(extensions.digest(convert_to(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure),'UTF8'),'sha256'),'hex');
 live_rev:=public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF');
 IF live_sha IS DISTINCT FROM r->>'after_sha256' OR live_rev IS DISTINCT FROM r->>'after_operation_revision' THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_CURRENT_READBACK_DRIFT');END IF;
 RETURN r||jsonb_build_object('status','EFFECT_READBACK_VERIFIED','effect_verified',true,'semantic_certified',false,'promotion_authorized',false,'scope','RECORDER_MUTATION_ONLY_NOT_QUALIFICATION_OR_NATIVE_CASE_CERTIFICATION');
END $function$
$rb_pre$
 THEN RAISE EXCEPTION 'J18_RECEIPT_SOURCE_DRIFT'; END IF;
END $authority$;
-- #5519 omitted the canonical target_type=OPERATION requalification insertion.
DO $pin_pre$
BEGIN
 IF pg_get_functiondef('public.lf_creator_pin_after_insert_v1()'::regprocedure) IS DISTINCT FROM $pin_original$CREATE OR REPLACE FUNCTION public.lf_creator_pin_after_insert_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
BEGIN
 PERFORM public.lf_creator_pin_bind_v1(NEW.execution_id,public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF'),'NEW_EXECUTION');
 RETURN NEW;
END $function$
$pin_original$
 THEN RAISE EXCEPTION 'J18_PIN_TRIGGER_SOURCE_DRIFT'; END IF;
END $pin_pre$;
CREATE OR REPLACE FUNCTION public.lf_creator_pin_after_insert_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
BEGIN
 -- The canonical qualification execution targets the operation, not a profile.
 -- It must exist before the new revision can be qualified; it has no profile steps.
 IF NEW.target_type='OPERATION' AND NEW.target_code='CREACION_PERFIL_LF'
 AND NEW.manifest->>'mode'='OPERATION_REQUALIFICATION_BOOTSTRAP_ONLY'
 AND NEW.manifest->'operation_requalification_bootstrap_only'='true'::jsonb
 AND NEW.manifest->>'qualification_target_operation'='CREACION_PERFIL_LF'
 AND NEW.manifest->>'qualification_target_revision_sha256'=public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF')
 AND NEW.manifest->>'qualification_target_suite_fingerprint'=public.lf_required_test_suite_fingerprint_v1('OPERATION','CREACION_PERFIL_LF')
 AND NEW.manifest->'runtime_activation'='false'::jsonb AND NEW.manifest->'production_activation'='false'::jsonb
 AND NEW.manifest->'promotion_authorized'='false'::jsonb AND NEW.manifest->'router_activation_authorized'='false'::jsonb
 THEN RETURN NEW; END IF;
 PERFORM public.lf_creator_pin_bind_v1(NEW.execution_id,public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF'),'NEW_EXECUTION');
 RETURN NEW;
END $function$;

CREATE FUNCTION public.lf_j18_target_effect_material_v1() RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path=pg_catalog,public,extensions AS $target$
DECLARE live jsonb; j jsonb; s jsonb; b jsonb;
 pre constant jsonb:=$before${"judge":{"status":"ACTIVE_ENFORCEMENT","fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"judge_sha":"CONTRACT_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_PERFIL_LF/evals_depth_validation","result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_EVALS_DEPTH_VALIDATION_NOT_CLEAN"},"operation_code":"CREACION_PERFIL_LF"},"step_contract":{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Validar que las evals sean ejecutables y tengan resultado esperado.","step_id":"evals_depth_validation","step_order":34,"next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_EVALS_DEPTH_VALIDATION_NOT_CLEAN","contract_code":"CONTRACT_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","execution_sql":null,"fail_condition":null,"input_required":["profile_request_packet","operation_steps","evals_are_executable_with_expected_result"],"operation_code":"CREACION_PERFIL_LF","output_payload":["evals_are_executable_with_expected_result","step_result","blocking_codes","next_gate"],"pass_condition":{"must_have_evidence":"evals_are_executable_with_expected_result","source_snapshot_v1":{"mode":"SNAPSHOT_NATIVE_SELECT","step_id":"evals_depth_validation","guidance":"Use the shared exact candidate source for the original evaluation; every file remains accessible and the evaluator chooses all necessary context. No mandatory source groups or additional semantic criteria.","execution_order":200,"revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},"must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"evals_are_executable_with_expected_result","snapshot_source_stale":"CREATOR_SNAPSHOT_SOURCE_STALE_OR_INVALID","invented_source_or_destination":true},"execution_order":200,"mini_judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["evals_are_executable_with_expected_result","step_result","blocking_codes"]},"binding":{"status":"ACTIVE_ENFORCEMENT","step_id":"evals_depth_validation","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","step_order":34,"operation_code":"CREACION_PERFIL_LF","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_EVALS_DEPTH_VALIDATION_NOT_CLEAN","required_evidence_keys":["evals_are_executable_with_expected_result","step_result","blocking_codes"]}}$before$::jsonb;
 post constant jsonb:=$after${"judge":{"status":"ACTIVE_ENFORCEMENT","fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true,"pass_minimum":["pass_condition_met","step_contract_present","generic_payload_rejected","required_evidence_keys_present","j18_contextual_review_supported"],"native_evaluation_method":{"version":"J18_CONTEXTUAL_REVIEW_V3","sequence":["Resolver candidato, fuentes, fixtures y evidencia exactos; distinguir ausencia de datos de incumplimiento demostrado.","Derivar obligaciones materiales y efectos prohibidos del contrato antes de la conclusión del productor; justificar exclusiones y condicionalidad.","Para cada obligación material identificar qué conducta incorrecta podría seguir pasando; vincular el mínimo falsificador adecuado con input, expectativa verificable, assertion y observación. Negativos aislados, límites, adversariales o contrafactuales solo cuando aportan discriminación.","Derivar oráculo de fuente independiente de salida observada; verificar capacidad de atribuir causa y distinguir resultado correcto.","Verificar correspondencia candidato/fixture/RAW/recibo real cuando se afirme ejecución. Diferenciar definido, local, ejecutado y nativo; identificador/hash no prueba procedencia.","PASS si obligaciones materiales aplicables respaldadas y sin defecto crítico; return por insuficiencia reparable; block por violación canónica de integridad/autoridad demostrada. Indicar fuente, caso, defecto, impacto, evidencia y reparación. No exigir técnicas ni cantidades irrelevantes."],"evidence":"contextual_review dentro de evals_are_executable_with_expected_result: candidate_revision, source_refs, obligaciones aplicables y exclusiones justificadas, trazabilidad caso/observación, hallazgos y decisión; preservar campos actuales.","pass_rule":"Suficiencia contextual sustentada, sin defecto crítico; no certificación SQL.","fail_rule":"No compensar defecto crítico con cantidad o puntuación; no afirmar fraude solo por ausencia de recibo."}},"judge_sha":"CONTRACT_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_PERFIL_LF/evals_depth_validation","result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_EVALS_DEPTH_VALIDATION_NOT_CLEAN"},"operation_code":"CREACION_PERFIL_LF"},"step_contract":{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Validar que las evals sean ejecutables y tengan resultado esperado.","step_id":"evals_depth_validation","step_order":34,"next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_EVALS_DEPTH_VALIDATION_NOT_CLEAN","contract_code":"CONTRACT_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","execution_sql":null,"fail_condition":null,"input_required":["profile_request_packet","operation_steps","evals_are_executable_with_expected_result"],"operation_code":"CREACION_PERFIL_LF","output_payload":["evals_are_executable_with_expected_result","step_result","blocking_codes","next_gate"],"pass_condition":{"must_have_evidence":"evals_are_executable_with_expected_result","source_snapshot_v1":{"mode":"SNAPSHOT_NATIVE_SELECT","step_id":"evals_depth_validation","guidance":"Use the shared exact candidate source for the original evaluation; every file remains accessible and the evaluator chooses all necessary context. No mandatory source groups or additional semantic criteria.","execution_order":200,"revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},"must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"evals_are_executable_with_expected_result","snapshot_source_stale":"CREATOR_SNAPSHOT_SOURCE_STALE_OR_INVALID","invented_source_or_destination":true},"execution_order":200,"mini_judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["evals_are_executable_with_expected_result","step_result","blocking_codes"]},"binding":{"status":"ACTIVE_ENFORCEMENT","step_id":"evals_depth_validation","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","step_order":34,"operation_code":"CREACION_PERFIL_LF","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_EVALS_DEPTH_VALIDATION_NOT_CLEAN","required_evidence_keys":["evals_are_executable_with_expected_result","step_result","blocking_codes"]}}$after$::jsonb;
 audit constant text[]:=ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'];
BEGIN
 SELECT to_jsonb(x)-audit INTO STRICT j FROM public.lf_operation_judges x WHERE operation_code='CREACION_PERFIL_LF' AND judge_code='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1';
 SELECT to_jsonb(x)-audit INTO STRICT s FROM public.lf_operation_step_contracts x WHERE operation_code='CREACION_PERFIL_LF' AND step_id='evals_depth_validation' AND execution_order=200;
 SELECT to_jsonb(x)-audit INTO STRICT b FROM public.lf_operation_step_judge_bindings x WHERE operation_code='CREACION_PERFIL_LF' AND step_id='evals_depth_validation' AND judge_code='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1';
 live:=jsonb_build_object('judge',j,'step_contract',s,'binding',b);
 RETURN jsonb_build_object('before_sha256',encode(extensions.digest(convert_to(pre::text,'UTF8'),'sha256'),'hex'),
 'expected_sha256',encode(extensions.digest(convert_to(post::text,'UTF8'),'sha256'),'hex'),
 'live_sha256',encode(extensions.digest(convert_to(live::text,'UTF8'),'sha256'),'hex'));
END $target$;
REVOKE ALL ON FUNCTION public.lf_j18_target_effect_material_v1() FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.lf_j18_train_effect_capture_v1(p_parent text, p_run text, p_train text, p_phase text, p_expected_postimage text, p_diff_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE b jsonb; prior jsonb; live_sha text; live_rev text; result jsonb; st text; m jsonb;
BEGIN
 IF p_phase NOT IN ('BEFORE','AFTER') OR coalesce(p_expected_postimage,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_diff_sha256,'') !~ '^[0-9a-f]{64}$'
 THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_INPUT_INVALID'; END IF;
 SELECT status,manifest->'j18_effect_binding_v1' INTO st,prior FROM public.lf_operation_execution WHERE execution_id=p_train FOR UPDATE;
 IF st IS DISTINCT FROM 'IN_PROGRESS' OR public.lf_router_downstream_authority_validate_v1(p_train)->'valid' IS DISTINCT FROM 'true'::jsonb
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=p_parent AND status='IN_PROGRESS')
 THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_AUTHORITY_INVALID';END IF;
 b:=public.lf_j18_effect_context_v1(p_parent,p_run,p_train);
 IF p_run='RUN-95B36341A550F0EDA71E' AND b->'valid'='true'::jsonb THEN
  IF b->>'candidate_sha256' IS DISTINCT FROM '73e37f880306e0a44ba9719cc2858a30518dc55f27a36b686c1472199a499f99' OR b->>'operation_revision' IS DISTINCT FROM '452b657ed941e3031566a681c93e28de28a7e2e9bdfa05227fde3dc493bd79b4' OR p_parent IS DISTINCT FROM 'EXEC-PROFILE-GATE2-E034F337A0B7F533D8993026' THEN RAISE EXCEPTION 'J18_EFFECT_FROZEN_CANDIDATE_DRIFT'; END IF;
  m:=public.lf_j18_target_effect_material_v1();
  b:=b||jsonb_build_object('effect_scope','J18_CATALOGUE_TARGET_ONLY_NOT_NATIVE_CERTIFICATION','target_preimage_sha256',m->>'before_sha256','target_postimage_sha256',m->>'expected_sha256');
 END IF;
 IF b->'valid' IS DISTINCT FROM 'true'::jsonb OR b->>'diff_sha256' IS DISTINCT FROM p_diff_sha256 OR coalesce(b->>'target_preimage_sha256',b->>'preimage_sha256')=p_expected_postimage
 OR (b ? 'target_postimage_sha256' AND b->>'target_postimage_sha256' IS DISTINCT FROM p_expected_postimage)
 THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_BINDING_INVALID:%',b->>'code';END IF;
 IF b->>'effect_scope'='J18_CATALOGUE_TARGET_ONLY_NOT_NATIVE_CERTIFICATION' THEN live_sha:=m->>'live_sha256'; ELSE live_sha:=encode(extensions.digest(convert_to(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure),'UTF8'),'sha256'),'hex'); END IF;
 live_rev:=public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF');
 IF p_phase='BEFORE' THEN
  IF prior IS NOT NULL OR live_sha IS DISTINCT FROM coalesce(b->>'target_preimage_sha256',b->>'preimage_sha256') OR live_rev IS DISTINCT FROM b->>'operation_revision'
  THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_PREIMAGE_DRIFT'; END IF;
  result:=b||jsonb_build_object('schema_version','LF_J18_TRAIN_EFFECT_BINDING_V1','status','BEFORE_CAPTURED','expected_postimage_sha256',p_expected_postimage,'before_sha256',live_sha);
 ELSE
  IF prior->>'status' IS DISTINCT FROM 'BEFORE_CAPTURED' OR prior->>'expected_postimage_sha256' IS DISTINCT FROM p_expected_postimage
  OR (prior-'schema_version'-'status'-'expected_postimage_sha256'-'before_sha256') IS DISTINCT FROM b
  OR live_sha IS DISTINCT FROM p_expected_postimage OR live_sha IS NOT DISTINCT FROM prior->>'before_sha256'
  THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_POSTIMAGE_DRIFT'; END IF;
  result:=prior||jsonb_build_object('status','EFFECT_CAPTURED','after_sha256',live_sha,'after_operation_revision',live_rev,'semantic_certified',false);
 END IF;
 UPDATE public.lf_operation_execution SET manifest=manifest||jsonb_build_object('j18_effect_binding_v1',result) WHERE execution_id=p_train AND status='IN_PROGRESS';
 RETURN result;
END $function$;
CREATE OR REPLACE FUNCTION public.lf_j18_train_effect_readback_v1(p_parent text, p_run text, p_train text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE b jsonb; tr public.lf_operation_execution%ROWTYPE; r jsonb; live_sha text; live_rev text; m jsonb;
BEGIN
 b:=public.lf_j18_effect_context_v1(p_parent,p_run,p_train);
 IF p_run='RUN-95B36341A550F0EDA71E' AND b->'valid'='true'::jsonb THEN
  IF b->>'candidate_sha256' IS DISTINCT FROM '73e37f880306e0a44ba9719cc2858a30518dc55f27a36b686c1472199a499f99' OR b->>'operation_revision' IS DISTINCT FROM '452b657ed941e3031566a681c93e28de28a7e2e9bdfa05227fde3dc493bd79b4' OR p_parent IS DISTINCT FROM 'EXEC-PROFILE-GATE2-E034F337A0B7F533D8993026' THEN RAISE EXCEPTION 'J18_EFFECT_FROZEN_CANDIDATE_DRIFT'; END IF;
  m:=public.lf_j18_target_effect_material_v1();
  b:=b||jsonb_build_object('effect_scope','J18_CATALOGUE_TARGET_ONLY_NOT_NATIVE_CERTIFICATION','target_preimage_sha256',m->>'before_sha256','target_postimage_sha256',m->>'expected_sha256');
 END IF;
 IF b->'valid' IS DISTINCT FROM 'true'::jsonb THEN RETURN b;END IF;
 SELECT * INTO tr FROM public.lf_operation_execution WHERE execution_id=p_train;
 r:=tr.manifest->'j18_effect_binding_v1';
 IF tr.status IS DISTINCT FROM 'COMPLETED' OR tr.manifest->'operation_closed' IS DISTINCT FROM 'true'::jsonb
 OR tr.manifest#>>'{closure_evidence,parity}' IS DISTINCT FROM 'PASS'
 OR tr.manifest#>>'{closure_evidence,ledger,version}' IS DISTINCT FROM left(tr.target_code,14)
 OR tr.manifest#>>'{closure_evidence,ledger,name}' IS DISTINCT FROM substr(tr.target_code,16)
 OR coalesce(tr.manifest#>>'{closure_evidence,merge_sha}','') !~ '^[0-9a-f]{40}$'
 OR r->>'schema_version' IS DISTINCT FROM 'LF_J18_TRAIN_EFFECT_BINDING_V1' OR r->>'status' IS DISTINCT FROM 'EFFECT_CAPTURED'
 OR (r-'schema_version'-'status'-'expected_postimage_sha256'-'before_sha256'-'after_sha256'-'after_operation_revision'-'semantic_certified') IS DISTINCT FROM b
 OR r->>'before_sha256' IS DISTINCT FROM coalesce(b->>'target_preimage_sha256',b->>'preimage_sha256')
 OR (b ? 'target_postimage_sha256' AND r->>'expected_postimage_sha256' IS DISTINCT FROM b->>'target_postimage_sha256') OR r->>'after_sha256' IS DISTINCT FROM r->>'expected_postimage_sha256'
 OR r->>'after_sha256' IS NOT DISTINCT FROM r->>'before_sha256'
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_effect_guard g WHERE g.execution_id=p_train AND g.effect_scope='MIGRATION:'||left(tr.target_code,14) AND g.effect_request_sha256=b->>'migration_sha256' AND g.state='SUCCEEDED' AND g.receipt#>>'{apply_receipt,status}'='PASS' AND g.receipt#>>'{apply_receipt,ledger_version}'=left(tr.target_code,14) AND g.receipt#>>'{apply_receipt,ledger_name}'=substr(tr.target_code,16))
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_steps s WHERE s.operation_code=tr.operation_code AND s.active AND s.required)
 OR EXISTS(SELECT 1 FROM public.lf_operation_steps s LEFT JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=s.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' LEFT JOIN public.lf_operation_execution_steps es ON es.execution_id=p_train AND es.step_id=s.step_id AND es.step_order=s.step_order WHERE s.operation_code=tr.operation_code AND s.active AND s.required AND (j.clean_result_value IS NULL OR es.status IS DISTINCT FROM j.clean_result_value))
 THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_TRAIN_NOT_VERIFIED');END IF;
 IF b->>'effect_scope'='J18_CATALOGUE_TARGET_ONLY_NOT_NATIVE_CERTIFICATION' THEN live_sha:=m->>'live_sha256'; ELSE live_sha:=encode(extensions.digest(convert_to(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure),'UTF8'),'sha256'),'hex'); END IF;
 live_rev:=public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF');
 IF live_sha IS DISTINCT FROM r->>'after_sha256' OR live_rev IS DISTINCT FROM r->>'after_operation_revision' THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_CURRENT_READBACK_DRIFT');END IF;
 RETURN r||jsonb_build_object('status','EFFECT_READBACK_VERIFIED','effect_verified',true,'semantic_certified',false,'promotion_authorized',false,'scope',coalesce(b->>'effect_scope','RECORDER_MUTATION_ONLY_NOT_QUALIFICATION_OR_NATIVE_CASE_CERTIFICATION'));
END $function$;

DO $publish$
DECLARE
 op constant text:='CREACION_PERFIL_LF';
 old_rev constant text:='452b657ed941e3031566a681c93e28de28a7e2e9bdfa05227fde3dc493bd79b4';
 old_fp constant text:='ea6de23129000bcb2df9172dffb6cac51f1c6fd2c7d06326edabf0392a3008e9';
 parent constant text:='EXEC-PROFILE-GATE2-E034F337A0B7F533D8993026';
 run constant text:='RUN-95B36341A550F0EDA71E';
 pin_id constant text:='EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-004';
 tr public.lf_operation_execution%ROWTYPE; j public.lf_operation_judges%ROWTYPE;
 sc public.lf_operation_step_contracts%ROWTYPE; sb public.lf_operation_step_judge_bindings%ROWTYPE;
 m jsonb; m0 jsonb; m1 jsonb; expected_payload jsonb; p0 jsonb; h0 jsonb;
 ctx jsonb; receipt jsonb; res jsonb; new_rev text; eid text; qid uuid; sid uuid; n int;
 next_pass constant jsonb:=$newpass${"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true,"pass_minimum":["pass_condition_met","step_contract_present","generic_payload_rejected","required_evidence_keys_present","j18_contextual_review_supported"],"native_evaluation_method":{"version":"J18_CONTEXTUAL_REVIEW_V3","sequence":["Resolver candidato, fuentes, fixtures y evidencia exactos; distinguir ausencia de datos de incumplimiento demostrado.","Derivar obligaciones materiales y efectos prohibidos del contrato antes de la conclusión del productor; justificar exclusiones y condicionalidad.","Para cada obligación material identificar qué conducta incorrecta podría seguir pasando; vincular el mínimo falsificador adecuado con input, expectativa verificable, assertion y observación. Negativos aislados, límites, adversariales o contrafactuales solo cuando aportan discriminación.","Derivar oráculo de fuente independiente de salida observada; verificar capacidad de atribuir causa y distinguir resultado correcto.","Verificar correspondencia candidato/fixture/RAW/recibo real cuando se afirme ejecución. Diferenciar definido, local, ejecutado y nativo; identificador/hash no prueba procedencia.","PASS si obligaciones materiales aplicables respaldadas y sin defecto crítico; return por insuficiencia reparable; block por violación canónica de integridad/autoridad demostrada. Indicar fuente, caso, defecto, impacto, evidencia y reparación. No exigir técnicas ni cantidades irrelevantes."],"evidence":"contextual_review dentro de evals_are_executable_with_expected_result: candidate_revision, source_refs, obligaciones aplicables y exclusiones justificadas, trazabilidad caso/observación, hallazgos y decisión; preservar campos actuales.","pass_rule":"Suficiencia contextual sustentada, sin defecto crítico; no certificación SQL.","fail_rule":"No compensar defecto crítico con cantidad o puntuación; no afirmar fraude solo por ausencia de recibo."}}$newpass$::jsonb;
BEGIN
 SELECT * INTO STRICT tr FROM public.lf_operation_execution WHERE operation_code='ACTUALIZACION_DB_LF' AND target_code~'^[0-9]{14}_lf_j18_contextual_judge_v3$' AND status='IN_PROGRESS' FOR UPDATE;
 SELECT * INTO STRICT j FROM public.lf_operation_judges WHERE operation_code=op AND judge_code='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1' FOR UPDATE;
 SELECT * INTO STRICT sc FROM public.lf_operation_step_contracts WHERE operation_code=op AND step_id='evals_depth_validation' AND execution_order=200 FOR SHARE;
 SELECT * INTO STRICT sb FROM public.lf_operation_step_judge_bindings WHERE operation_code=op AND step_id='evals_depth_validation' AND judge_code='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1' FOR SHARE;
 IF to_jsonb(j) IS DISTINCT FROM $judgepre${"status":"ACTIVE_ENFORCEMENT","fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"judge_sha":"CONTRACT_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","created_at":"2026-06-06T06:13:26.809707+00:00","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_PERFIL_LF/evals_depth_validation","updated_at":"2026-06-06T06:13:26.809707+00:00","result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_EVALS_DEPTH_VALIDATION_NOT_CLEAN"},"operation_code":"CREACION_PERFIL_LF","created_by_execution_id":"UNKNOWN","updated_by_execution_id":null}$judgepre$::jsonb
 OR to_jsonb(sc) IS DISTINCT FROM $steppre${"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Validar que las evals sean ejecutables y tengan resultado esperado.","step_id":"evals_depth_validation","created_at":"2026-06-06T06:12:39.874982+00:00","step_order":34,"updated_at":"2026-12-08T12:21:39.283294+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_EVALS_DEPTH_VALIDATION_NOT_CLEAN","contract_code":"CONTRACT_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","execution_sql":null,"fail_condition":null,"input_required":["profile_request_packet","operation_steps","evals_are_executable_with_expected_result"],"operation_code":"CREACION_PERFIL_LF","output_payload":["evals_are_executable_with_expected_result","step_result","blocking_codes","next_gate"],"pass_condition":{"must_have_evidence":"evals_are_executable_with_expected_result","source_snapshot_v1":{"mode":"SNAPSHOT_NATIVE_SELECT","step_id":"evals_depth_validation","guidance":"Use the shared exact candidate source for the original evaluation; every file remains accessible and the evaluator chooses all necessary context. No mandatory source groups or additional semantic criteria.","execution_order":200,"revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},"must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"evals_are_executable_with_expected_result","snapshot_source_stale":"CREATOR_SNAPSHOT_SOURCE_STALE_OR_INVALID","invented_source_or_destination":true},"execution_order":200,"mini_judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["evals_are_executable_with_expected_result","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-PROFILE-PHASE4-REQUAL-TRAIN-48058468489"}$steppre$::jsonb
 OR to_jsonb(sb) IS DISTINCT FROM $bindingpre${"status":"ACTIVE_ENFORCEMENT","step_id":"evals_depth_validation","created_at":"2026-06-06T06:13:26.809707+00:00","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","step_order":34,"updated_at":"2026-12-08T12:21:39.283294+00:00","operation_code":"CREACION_PERFIL_LF","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_EVALS_DEPTH_VALIDATION_NOT_CLEAN","required_evidence_keys":["evals_are_executable_with_expected_result","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-PROFILE-PHASE4-REQUAL-TRAIN-48058468489"}$bindingpre$::jsonb
 OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM old_rev
 OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM old_fp
 OR public.lf_qualification_current_v1('OPERATION',op,old_rev) IS NOT TRUE
 THEN RAISE EXCEPTION 'J18_EXACT_PREIMAGE_OR_QUALIFICATION_DRIFT'; END IF;
 SELECT to_jsonb(p) INTO STRICT p0 FROM public.lf_creator_execution_revision_pin_v1 p WHERE execution_id=pin_id AND revision_sha256=old_rev;
 SELECT to_jsonb(h) INTO STRICT h0 FROM public.lf_creator_revision_history_v1 h WHERE revision_sha256=old_rev;
 m0:=public.lf_creator_current_revision_material_v1();
 IF m0->>'revision_sha256' IS DISTINCT FROM old_rev OR h0->'revision_payload' IS DISTINCT FROM m0->'revision_payload'
 THEN RAISE EXCEPTION 'J18_R1_HISTORY_DRIFT'; END IF;
 -- Same canonical full revision, differing only at the approved J18 pass_if.
 expected_payload:=jsonb_set(m0->'revision_payload','{judges}',(SELECT jsonb_agg(CASE WHEN x->>'judge_code'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1' THEN jsonb_set(x,'{pass_if}',next_pass) ELSE x END ORDER BY x->>'judge_code') FROM jsonb_array_elements(m0#>'{revision_payload,judges}') x));
 m:=public.lf_j18_target_effect_material_v1();
 IF m->>'live_sha256' IS DISTINCT FROM m->>'before_sha256' THEN RAISE EXCEPTION 'J18_TARGET_PREIMAGE_DRIFT'; END IF;
 ctx:=public.lf_j18_effect_context_v1(parent,run,tr.execution_id);
 IF ctx->'valid' IS DISTINCT FROM 'true'::jsonb OR ctx->>'candidate_sha256' IS DISTINCT FROM '73e37f880306e0a44ba9719cc2858a30518dc55f27a36b686c1472199a499f99'
 THEN RAISE EXCEPTION 'J18_INVOCATION_NOT_BOUND:%',ctx->>'code'; END IF;
 receipt:=public.lf_j18_train_effect_capture_v1(parent,run,tr.execution_id,'BEFORE',m->>'expected_sha256',ctx->>'diff_sha256');
 IF receipt->>'status' IS DISTINCT FROM 'BEFORE_CAPTURED' THEN RAISE EXCEPTION 'J18_BEFORE_CAPTURE_FAILED'; END IF;
 UPDATE public.lf_operation_judges SET pass_if=next_pass,updated_at=clock_timestamp() WHERE operation_code=op AND judge_code='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1';
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'J18_TARGET_COUNT_INVALID'; END IF;
 m1:=public.lf_creator_current_revision_material_v1();
 new_rev:=m1->>'revision_sha256';
 IF m1->'revision_payload' IS DISTINCT FROM expected_payload OR m1->>'structure_sha256' IS DISTINCT FROM m0->>'structure_sha256'
 OR new_rev IS NOT DISTINCT FROM old_rev OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM new_rev
 OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM old_fp
 OR public.lf_qualification_current_v1('OPERATION',op,new_rev) IS NOT FALSE
 THEN RAISE EXCEPTION 'J18_UNAUTHORIZED_REVISION_DELTA'; END IF;
 -- Existing canonical structural qualification runner; no synthetic receipt or semantic certification.
 eid:='EXEC-PROFILE-J18-REQUAL-TRAIN-'||(tr.manifest->>'train_run_id');
 res:=public.lf_operation_requalification_bootstrap_v1(eid,op,'PROFILE_CREATE',
   encode(extensions.digest(convert_to(eid||new_rev||old_fp||tr.execution_id,'UTF8'),'sha256'),'hex'),
   eid,eid,tr.manifest->>'head_sha');
 qid:=(res#>>'{qualification,qualification_id}')::uuid;
 IF res->>'execution_id' IS DISTINCT FROM eid OR res->>'revision_sha256' IS DISTINCT FROM new_rev
 OR res->>'suite_set_fingerprint' IS DISTINCT FROM old_fp OR res->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED'
 OR res->'qualification_current' IS DISTINCT FROM 'true'::jsonb OR qid IS NULL
 THEN RAISE EXCEPTION 'J18_REQUALIFICATION_FAILED:%',res; END IF;
 SELECT q.suite_run_ids[1] INTO sid FROM public.lf_qualification_receipts q WHERE q.qualification_id=qid AND q.subject_type='OPERATION' AND q.subject_code=op AND q.revision_sha256=new_rev AND q.suite_set_fingerprint=old_fp AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.created_by_execution_id=eid AND q.invalidated_at IS NULL AND cardinality(q.suite_run_ids)=1;
 IF sid IS NULL OR NOT EXISTS(SELECT 1 FROM public.lf_test_suite_runs s WHERE s.suite_run_id=sid AND s.execution_id=eid AND s.suite_code='TS-PROFILE-OP-CREATE-V1' AND s.status='PASSED' AND s.tests_total=13 AND s.tests_passed=13 AND s.tests_failed=0 AND s.tests_blocked=0 AND s.tests_review_required=0 AND s.metadata->>'suite_revision_sha256'=public.lf_test_suite_revision_sha256_v1('TS-PROFILE-OP-CREATE-V1'))
 OR (SELECT count(*) FROM public.lf_test_runs WHERE suite_run_id=sid AND status='PASS')<>13
 OR public.lf_qualification_current_v1('OPERATION',op,new_rev) IS NOT TRUE OR public.lf_qualification_current_v1('OPERATION',op,old_rev) IS NOT TRUE
 THEN RAISE EXCEPTION 'J18_QUALIFICATION_READBACK_FAILED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE execution_id=eid AND operation_code=op AND target_type='OPERATION' AND target_code=op AND status='COMPLETED' AND manifest->>'operation_requalification_bootstrap_only'='true' AND manifest->>'qualification_target_revision_sha256'=new_rev AND manifest->>'exact_source_head'=tr.manifest->>'head_sha')
 THEN RAISE EXCEPTION 'J18_PROVENANCE_ACTOR_INVALID'; END IF;
 UPDATE public.lf_operation_judges SET updated_by_execution_id=eid,updated_at=clock_timestamp() WHERE operation_code=op AND judge_code='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1' AND pass_if=next_pass;
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'J18_PROVENANCE_COUNT_INVALID'; END IF;
 IF (SELECT to_jsonb(p) FROM public.lf_creator_execution_revision_pin_v1 p WHERE execution_id=pin_id) IS DISTINCT FROM p0
 OR (SELECT to_jsonb(h) FROM public.lf_creator_revision_history_v1 h WHERE revision_sha256=old_rev) IS DISTINCT FROM h0
 OR public.lf_creator_current_revision_material_v1() IS DISTINCT FROM m1
 THEN RAISE EXCEPTION 'J18_HISTORICAL_OR_TARGET_DRIFT'; END IF;
 receipt:=public.lf_j18_train_effect_capture_v1(parent,run,tr.execution_id,'AFTER',m->>'expected_sha256',ctx->>'diff_sha256');
 IF receipt->>'status' IS DISTINCT FROM 'EFFECT_CAPTURED' OR receipt->>'after_operation_revision' IS DISTINCT FROM new_rev
 THEN RAISE EXCEPTION 'J18_AFTER_CAPTURE_FAILED'; END IF;
 RAISE NOTICE 'J18_TARGET_EFFECT_CAPTURED new_revision=% qualification=%',new_rev,qid;
END $publish$;
COMMIT;
