-- SC-12: registration of the existing operation's naming policy; not a skill creation or selector change.
-- Only the Train may apply. No disable/bypass of provenance or existing triggers.
DO $preflight$
BEGIN
 IF (SELECT count(*) FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS' AND e.target_type='MIGRATION'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_skill_creation_sc12_naming_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql' AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND e.manifest#>>'{router_authority_receipt,operation_code}'='ACTUALIZACION_DB_LF' AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
 AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$')<>1 THEN RAISE EXCEPTION 'SC12_TRAIN_RECEIPT_REQUIRED'; END IF;
 IF md5(pg_get_functiondef('public.fn_lf_operation_provenance_guard_v1()'::regprocedure)) IS DISTINCT FROM '1837873ff152a31db399327dec0f6c11'
 OR md5(pg_get_functiondef('public.fn_lf_operation_reserve_execution_v1(text,text,text,text,text,text,text,text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '311a0377c43c0698ec12826c1a7f6a78'
 OR md5(pg_get_functiondef('public.lf_skill_creation_integral_close_step_guard_v1()'::regprocedure)) IS DISTINCT FROM 'c7b618404a5c67424db3e3bc2bc8fd5f'
 OR md5(pg_get_functiondef('public.lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)'::regprocedure)) IS DISTINCT FROM '826b8019cd52e6bea8a00c74026f095f'
 OR public.lf_strategy_matrix_engine_sha256_v1() IS DISTINCT FROM '5a045e29bff512bfdda9836aa11837da7f80ea018ce6829fe6d9356d13afe116'
 OR md5(pg_get_functiondef('public.lf_operation_requalification_bootstrap_v1(text,text,text,text,text,text,text)'::regprocedure)) IS DISTINCT FROM '19ed5446c3bf9ebc0ae9c8a068856635'
 OR md5(pg_get_functiondef('public.lf_run_operation_qualification_v1(text,text)'::regprocedure)) IS DISTINCT FROM 'ecd049a3950ff6226acae41e8e425731'
 OR (SELECT count(*) FROM pg_trigger WHERE tgname='trg_lf_skill_creation_integral_close_step_v1' AND tgenabled='O' AND NOT tgisinternal)<>1
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id='EXEC-DB-TRAIN-PR5086-20261206025000-R47607139001' AND status='COMPLETED' AND manifest#>>'{closure_evidence,parity}'='PASS')
 OR public.lf_operation_revision_sha256_v1('CREACION_SKILL_LF') IS DISTINCT FROM '93232df5fe0cbfd410d5e8eb40bc6df4ce9eb27385c920d8e26981596c80626a'
 OR public.lf_required_test_suite_fingerprint_v1('OPERATION','CREACION_SKILL_LF') IS DISTINCT FROM '3f2d6af756f633b0922b33701a9e209c3b4f13ba96065efc772ba46c9e00b42a'
 OR public.lf_qualification_current_v1('OPERATION','CREACION_SKILL_LF','93232df5fe0cbfd410d5e8eb40bc6df4ce9eb27385c920d8e26981596c80626a') IS NOT TRUE
 OR EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE operation_code='CREACION_SKILL_LF' AND status='IN_PROGRESS')
 THEN RAISE EXCEPTION 'SC12_PREIMAGE_DRIFT'; END IF;
END $preflight$;
-- SC12_STEP_GUARD_BEGIN
CREATE OR REPLACE FUNCTION public.lf_skill_creation_integral_close_step_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v jsonb; sc text; code text; bs jsonb; proof jsonb;
BEGIN
 IF NEW.step_id='generic_vs_specific' AND EXISTS(SELECT 1 FROM public.lf_operation_execution e JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=e.operation_code AND b.step_id=NEW.step_id AND b.step_order=NEW.step_order AND b.status='ACTIVE_ENFORCEMENT' WHERE e.execution_id=NEW.execution_id AND e.operation_code='CREACION_SKILL_LF' AND e.target_type='SKILL' AND NEW.status=b.clean_result_value) THEN
  SELECT e.target_code, s.evidence_payload->>'business_scope', s.evidence_payload->'authorized_businesses' INTO code,sc,bs
  FROM public.lf_operation_execution e
  JOIN public.lf_operation_execution_steps s ON s.execution_id=e.execution_id AND s.step_id='classification'
  JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=e.operation_code AND b.step_id=s.step_id AND b.step_order=s.step_order AND b.status='ACTIVE_ENFORCEMENT' AND s.status=b.clean_result_value
  WHERE e.execution_id=NEW.execution_id;
  proof:=NEW.evidence_payload->'naming_validated';
  IF code IS NULL OR btrim(code)='' OR jsonb_typeof(proof) IS DISTINCT FROM 'object' OR proof->>'skill_code' IS DISTINCT FROM code OR proof->>'business_scope' IS DISTINCT FROM sc OR proof->>'result' IS DISTINCT FROM 'PASS' OR
     NOT coalesce(CASE sc
       WHEN 'TRANSVERSAL' THEN bs IN ('["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb) AND left(upper(code),3)<>'LF_' AND left(upper(code),5)<>'SALY_'
       WHEN 'LF' THEN bs='["LF"]'::jsonb AND left(code,3)='LF_' AND length(code)>3
       WHEN 'SALY' THEN bs='["SALY"]'::jsonb AND left(code,5)='SALY_' AND length(code)>5
       ELSE false END,false) THEN
    RAISE EXCEPTION 'SKILL_CREATION_NAMING_SCOPE_BLOCKED';
  END IF;
  NEW.evidence_payload:=NEW.evidence_payload||jsonb_build_object('server_naming_validation',jsonb_build_object('skill_code',code,'business_scope',sc,'result','PASS'));
 END IF;
 IF NEW.step_id='close' AND EXISTS(SELECT 1 FROM public.lf_operation_execution e JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=e.operation_code AND b.step_id=NEW.step_id AND b.step_order=NEW.step_order AND b.status='ACTIVE_ENFORCEMENT' WHERE e.execution_id=NEW.execution_id AND e.operation_code='CREACION_SKILL_LF' AND NEW.status=b.clean_result_value) THEN
  v:=public.lf_skill_creation_integral_acceptance_v1(NEW.execution_id);
  IF v->>'valid' IS DISTINCT FROM 'true' OR NEW.evidence_payload->>'integral_delivery_status' IS DISTINCT FROM 'INTEGRAL_DELIVERY_VERIFIED' OR NEW.evidence_payload->'pending_receipts' IS DISTINCT FROM '[]'::jsonb THEN RAISE EXCEPTION 'SKILL_INTEGRAL_CLOSE_BLOCKED:%',coalesce(v->>'code','PENDING_RECEIPTS_OR_STATUS'); END IF;
  NEW.evidence_payload:=NEW.evidence_payload||jsonb_build_object('server_positive_acceptance',v);
 END IF;
 RETURN NEW;
END $function$;
-- SC12_STEP_GUARD_END
DO $register$
DECLARE op constant text:='CREACION_SKILL_LF'; tr public.lf_operation_execution%ROWTYPE; eid text; qid uuid; sid uuid; rev text; fp text; sr text; reid text; packet jsonb; out jsonb; n int; foreign_before jsonb; foreign_after jsonb;
BEGIN
 SELECT * INTO STRICT tr FROM public.lf_operation_execution WHERE operation_code='ACTUALIZACION_DB_LF' AND status='IN_PROGRESS' AND target_code ~ '^[0-9]{14}_lf_skill_creation_sc12_naming_v1$' AND manifest->>'producer'='lf-migration-merge-train' FOR UPDATE;
 IF tr.manifest->>'head_sha' IS NULL OR tr.manifest->>'head_sha' !~ '^[0-9a-f]{40}$' THEN RAISE EXCEPTION 'SC12_EXACT_HEAD_REQUIRED'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256)) ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_before FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND q.subject_code<>'CREACION_SKILL_LF' AND EXISTS(SELECT 1 FROM public.lf_test_requirement_bindings b JOIN public.lf_test_suite_runs s ON s.suite_code=b.suite_code AND s.suite_run_id=ANY(q.suite_run_ids) WHERE b.status='ACTIVE' AND b.required AND b.subject_type=q.subject_type AND (b.subject_code='*' OR b.subject_code=q.subject_code));
 IF jsonb_array_length(foreign_before)<>36 OR EXISTS(SELECT 1 FROM jsonb_array_elements(foreign_before) x WHERE x->'current' IS DISTINCT FROM 'false'::jsonb) THEN RAISE EXCEPTION 'SC12_FOREIGN_CURRENTNESS_BASELINE_DRIFT'; END IF;
 eid:='EXEC-SKILL-SC12-REG-TRAIN-'||(tr.manifest->>'train_run_id');
 packet:=jsonb_build_object('governance_scope','SKILL_CREATOR_SC12_NAMING_REGISTRATION','governance_target',op,'governance_repair_only',true,'no_asset_creation',true,'runtime_enabled',false,'activation_authorized',false,'governance_transport_operation','ACTUALIZACION_DB_LF','governance_transport_execution_id',tr.execution_id,'governance_transport_run_id',tr.manifest->>'train_run_id','governance_transport_head_sha',tr.manifest->>'head_sha','source_contract_sha','4969d85792ac42fab66672d7b99c8de809297408','source_core_sha','1efae2c27c0e75efbdb61d2b60057c0ea23f31a5');
 out:=public.fn_lf_operation_reserve_execution_v1(eid,op,'OPERATION',op,eid,encode(extensions.digest(convert_to(packet::text,'UTF8'),'sha256'),'hex'),eid,NULL,'supabase://public/lf_operation_registry/'||op,packet);
 IF out->>'result' IS DISTINCT FROM 'RESERVED_NEW_EXECUTION' OR out->>'execution_id' IS DISTINCT FROM eid OR out->>'status' IS DISTINCT FROM 'IN_PROGRESS' THEN RAISE EXCEPTION 'SC12_REGISTRATION_RESERVATION_FAILED:%',out; END IF;
 UPDATE public.lf_operation_contracts SET contract_sha='4969d85792ac42fab66672d7b99c8de809297408',updated_by_execution_id=eid,updated_at=now()
 WHERE operation_code=op AND contract_code='CONTRATO_SKILL_LF' AND contract_sha='ef1191574cb7b25ed9d9da702ed4bd76669131ab';
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SC12_CONTRACT_DRIFT'; END IF;
 UPDATE public.lf_operation_step_contracts SET required_evidence_keys=required_evidence_keys||'["naming_validated"]'::jsonb,
 pass_condition=pass_condition||'{"naming_policy_ref":"gobernanza/contratos/contrato_skill_lf.yaml#integral_delivery.scope.naming_policy","naming_validated_required":true}'::jsonb,
 block_condition=block_condition||'{"invalid_or_missing_naming_scope":true}'::jsonb,updated_by_execution_id=eid,updated_at=now()
 WHERE operation_code=op AND step_id='generic_vs_specific' AND status='ACTIVE' AND required_evidence_keys='["generic_vs_specific_decided","step_result","blocking_codes","reuse_assessment","scope_justification"]'::jsonb;
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SC12_STEP_CONTRACT_DRIFT'; END IF;
 UPDATE public.lf_operation_step_judge_bindings SET required_evidence_keys=required_evidence_keys||'["naming_validated"]'::jsonb,updated_by_execution_id=eid,updated_at=now()
 WHERE operation_code=op AND step_id='generic_vs_specific' AND status='ACTIVE_ENFORCEMENT' AND required_evidence_keys='["generic_vs_specific_decided","step_result","blocking_codes","reuse_assessment","scope_justification"]'::jsonb;
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SC12_BINDING_DRIFT'; END IF;
 UPDATE public.lf_operation_steps SET source_sha='1efae2c27c0e75efbdb61d2b60057c0ea23f31a5',updated_by_execution_id=eid,updated_at=now()
 WHERE operation_code=op AND step_id='generic_vs_specific' AND source_path='gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml' AND source_sha='1218ca3c0f4c395bba336a794583574f2d5fae8a';
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SC12_SOURCE_DRIFT'; END IF;
 IF public.lf_creation_factory_parity_guard_v1(op)->>'verdict' IS DISTINCT FROM 'PASS' THEN RAISE EXCEPTION 'SC12_FACTORY_PARITY'; END IF;
 -- SC12_CASE_EVIDENCE_BEGIN
UPDATE public.lf_test_suite_cases
 SET metadata=metadata||jsonb_build_object('sc12_revision_binding',$sc12_proof${"revision_sha256":"894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93","contract_sha":"4969d85792ac42fab66672d7b99c8de809297408","guard_md5":"f971dce47692f8b83279cffe8884023c","result":"PASS","kind":"PG17_EXECUTED_NAMING_GUARD_AND_SCOPE_REGRESSION","source_pr":5100,"ci_run_id":"47621245540","ci_job_id":"145992582781","head":"bebfe8c31125b7b22817d2dc588f9a8a81071ad5","source_test_blob":"1547a4bf2fe075c69b738e18bc71501a6ddab36f","naming_cases_passed":6,"scope_spoof_blocked":true,"sc07_regression_passed":true,"review_mode":"SAME_CONTEXT_NON_INDEPENDENT"}$sc12_proof$::jsonb),
     updated_by_execution_id=tr.execution_id,updated_at=clock_timestamp()
 WHERE suite_code='TS-SKILL-OP-CREATE-V1' AND test_code IN ('A01','A02','A03','A04','A06','A07','A09')
   AND status='CANDIDATO' AND input_payload->>'probe_code'='SKILL_FACTORY_ACCEPTANCE_CASE'
   AND NOT (metadata ? 'sc12_revision_binding');
-- SC12_CASE_EVIDENCE_END
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>7 THEN RAISE EXCEPTION 'SC12_CASE_EVIDENCE_COUNT'; END IF;
 -- SC12_PROBE_DATA_BINDING_BEGIN
DECLARE src text; old_literal text:=$old$and p_revision_sha256='93232df5fe0cbfd410d5e8eb40bc6df4ce9eb27385c920d8e26981596c80626a'$old$; replacement text:=$new$and p_revision_sha256=(SELECT c.metadata#>>'{sc12_revision_binding,revision_sha256}'
       FROM public.lf_test_suite_cases c
       WHERE c.suite_code='TS-SKILL-OP-CREATE-V1' AND c.test_code=p_probe->>'case_id'
         AND c.status='CANDIDATO' AND c.input_payload=p_probe
         AND c.metadata#>>'{sc12_revision_binding,revision_sha256}' ~ '^[0-9a-f]{64}$'
         AND c.metadata#>>'{sc12_revision_binding,guard_md5}'=md5(pg_get_functiondef(to_regprocedure('public.lf_skill_creation_integral_close_step_guard_v1()')))
         AND EXISTS(SELECT 1 FROM public.lf_operation_contracts oc WHERE oc.operation_code=p_subject_code AND oc.contract_code='CONTRATO_SKILL_LF' AND oc.contract_sha=c.metadata#>>'{sc12_revision_binding,contract_sha}')
         AND c.metadata#>>'{sc12_revision_binding,result}'='PASS')$new$;
BEGIN
 SELECT pg_get_functiondef('public.lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)'::regprocedure) INTO src;
 IF md5(src) IS DISTINCT FROM '826b8019cd52e6bea8a00c74026f095f' OR length(src)-length(replace(src,old_literal,''))<>length(old_literal) THEN RAISE EXCEPTION 'SC12_PROBE_PREIMAGE_DRIFT'; END IF;
 EXECUTE replace(src,old_literal,replacement);
 IF position(replacement in pg_get_functiondef('public.lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)'::regprocedure))=0 THEN RAISE EXCEPTION 'SC12_PROBE_READBACK'; END IF;
END;
-- SC12_PROBE_DATA_BINDING_END
 UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=now(),updated_by_execution_id=eid,manifest=manifest||jsonb_build_object('registration_result','NAMING_METADATA_REGISTERED','no_asset_creation',true) WHERE execution_id=eid AND status='IN_PROGRESS';
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SC12_REGISTRATION_CLOSE'; END IF;
 rev:=public.lf_operation_revision_sha256_v1(op); fp:=public.lf_required_test_suite_fingerprint_v1('OPERATION',op); sr:=public.lf_test_suite_revision_sha256_v1('TS-SKILL-OP-CREATE-V1');
 IF rev IS DISTINCT FROM '894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93' OR fp IS NOT DISTINCT FROM '3f2d6af756f633b0922b33701a9e209c3b4f13ba96065efc772ba46c9e00b42a' OR sr IS NOT DISTINCT FROM 'eabf691470dbe34435332e87708247e8aef017fb9962e9b9df37eb88265973b0' OR public.lf_strategy_matrix_engine_sha256_v1() IS NOT DISTINCT FROM '5a045e29bff512bfdda9836aa11837da7f80ea018ce6829fe6d9356d13afe116' THEN RAISE EXCEPTION 'SC12_QUALIFICATION_SCOPE_DRIFT'; END IF;
 IF public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT FALSE THEN RAISE EXCEPTION 'SC12_STALE_QUALIFICATION_NOT_DETECTED'; END IF;
 reid:='EXEC-SKILL-SC12-REQUAL-TRAIN-'||(tr.manifest->>'train_run_id');
 out:=public.lf_operation_requalification_bootstrap_v1(reid,op,'SKILL_CREATE',encode(extensions.digest(convert_to(packet::text||rev||fp,'UTF8'),'sha256'),'hex'),reid,reid,tr.manifest->>'head_sha');
 qid:=(out#>>'{qualification,qualification_id}')::uuid;
 IF out->>'execution_id' IS DISTINCT FROM reid OR out->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED' OR out->>'revision_sha256' IS DISTINCT FROM rev OR out->>'suite_set_fingerprint' IS DISTINCT FROM fp OR out->'qualification_current' IS DISTINCT FROM 'true'::jsonb OR qid IS NULL THEN RAISE EXCEPTION 'SC12_REQUAL_FAILED:%',out; END IF;
 SELECT q.suite_run_ids[1] INTO sid FROM public.lf_qualification_receipts q WHERE q.qualification_id=qid AND q.subject_type='OPERATION' AND q.subject_code=op AND q.revision_sha256=rev AND q.suite_set_fingerprint=fp AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.created_by_execution_id=reid AND q.invalidated_at IS NULL AND cardinality(q.suite_run_ids)=1;
 IF sid IS NULL OR NOT EXISTS(SELECT 1 FROM public.lf_test_suite_runs s WHERE s.suite_run_id=sid AND s.execution_id=reid AND s.suite_code='TS-SKILL-OP-CREATE-V1' AND s.status='PASSED' AND s.tests_total=20 AND s.tests_passed=20 AND s.tests_failed=0 AND s.tests_blocked=0 AND s.tests_review_required=0 AND s.metadata->>'suite_revision_sha256'=sr)
 OR (SELECT count(*) FROM public.lf_test_runs WHERE suite_run_id=sid AND status='PASS')<>20
 OR EXISTS(SELECT 1 FROM public.lf_test_suite_cases c WHERE c.suite_code='TS-SKILL-OP-CREATE-V1' AND c.status='CANDIDATO' AND NOT EXISTS(SELECT 1 FROM public.lf_test_runs t WHERE t.suite_run_id=sid AND t.execution_id=reid AND t.test_code=c.test_code AND t.status='PASS' AND t.actual_output->'passed'='true'::jsonb AND t.actual_output->>'status_override' IS NULL AND t.input_payload=c.input_payload AND t.expected_output=c.expected_output))
 OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT TRUE THEN RAISE EXCEPTION 'SC12_REQUAL_READBACK_FAILED'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256)) ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_after FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND q.subject_code<>'CREACION_SKILL_LF' AND EXISTS(SELECT 1 FROM public.lf_test_requirement_bindings b JOIN public.lf_test_suite_runs s ON s.suite_code=b.suite_code AND s.suite_run_id=ANY(q.suite_run_ids) WHERE b.status='ACTIVE' AND b.required AND b.subject_type=q.subject_type AND (b.subject_code='*' OR b.subject_code=q.subject_code));
 IF foreign_after IS DISTINCT FROM foreign_before THEN RAISE EXCEPTION 'SC12_FOREIGN_RECEIPT_OR_CURRENTNESS_DRIFT'; END IF;
 RAISE NOTICE 'PASS SC12_FOREIGN_RECEIPTS_36_UNCHANGED_CURRENT_0_TO_0';
 PERFORM public.lf_operation_execution_qualification_guard_v1(op,clock_timestamp());
END $register$;
