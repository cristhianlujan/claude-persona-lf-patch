-- Repair observed lifecycle contradiction R50459067765:
-- QUALIFICATION_LIFECYCLE requires canonical initial state before START_QUALIFICATION.
-- Reuse the established operation/strategy qualification pattern. Preserve all
-- source, suite, writer authority, state-transition and finalizer checks.
DO $lifecycle_fix$
DECLARE d text; a text; b text;
BEGIN
 IF (SELECT encode(extensions.digest(convert_to(z.prosrc,'UTF8'),'sha256'),'hex') FROM pg_proc z WHERE z.oid='private.lf_profile_qualification_stage_v1(text,uuid[],text)'::regprocedure) IS DISTINCT FROM '6a106bcfa446ab24e3fc08c5fe50be457df78548e56e09ec016a8d0984e5e863'
 OR (SELECT encode(extensions.digest(convert_to(z.prosrc,'UTF8'),'sha256'),'hex') FROM pg_proc z WHERE z.oid='private.lf_profile_qualification_effect_guard_v1()'::regprocedure) IS DISTINCT FROM '3e4b91e03700066432bcf1012efd6ee6f17fa286bde0c4b3e5fbb4e048b7d167'
 THEN RAISE EXCEPTION 'PROFILE_QUALIFICATION_LIFECYCLE_PREDECESSOR_DRIFT' USING HINT='Read live definitions and reconcile exact canonical transition before retry.'; END IF;
 d:=pg_get_functiondef('private.lf_profile_qualification_effect_guard_v1()'::regprocedure);
 a:=$old$IF NEW.lifecycle_state_code<>'QUAL_QUALIFYING' OR NEW.qualified_at IS NOT NULL$old$; b:=$new$IF NEW.lifecycle_state_code IS DISTINCT FROM public.lf_lifecycle_initial_state_v1('QUALIFICATION_LIFECYCLE') OR NEW.qualified_at IS NOT NULL$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_QUALIFICATION_GUARD_ANCHOR_DRIFT'; END IF;
 EXECUTE replace(d,a,b);
 d:=pg_get_functiondef('private.lf_profile_qualification_stage_v1(text,uuid[],text)'::regprocedure);
 a:=$old$rev,st,fp,p_suite_ids,$old$; b:=$new$rev,public.lf_lifecycle_initial_state_v1('QUALIFICATION_LIFECYCLE'),fp,p_suite_ids,$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_QUALIFICATION_INSERT_ANCHOR_DRIFT'; END IF;
 d:=replace(d,a,b);
 a:=$old$  RETURNING qualification_id INTO id;
  b:=public.lf_profile_qualification_bundle_v1(id,'PRE');$old$; b:=$new$  RETURNING qualification_id INTO id;
  UPDATE public.lf_qualification_receipts qr SET lifecycle_state_code=st,updated_by_execution_id=p_train_id WHERE qr.qualification_id=id;
  b:=public.lf_profile_qualification_bundle_v1(id,'PRE');$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_QUALIFICATION_TRANSITION_ANCHOR_DRIFT'; END IF;
 EXECUTE replace(d,a,b);
END $lifecycle_fix$;

-- Import existing exact raw native receipts and stage the existing qualification.
-- No judge verdict, no official registration or extra validator.
DO $stage$
DECLARE v_train text; v_creation constant text:='EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-007';
 v_suite text; v_run uuid; v_receipts uuid[]; v_res jsonb;
BEGIN
 SELECT e.execution_id INTO STRICT v_train FROM public.lf_operation_execution e
 WHERE e.target_code ~ '^[0-9]{14}_lf_profile_qualification_apply_process_architect_stage_v1$'
 AND e.status='IN_PROGRESS' AND private.lf_profile_support_train_v1(e.execution_id,'QUALIFICATION');
 SELECT sc.suite_code INTO STRICT v_suite FROM public.lf_test_requirement_bindings sc
 WHERE sc.subject_type='PERFIL' AND sc.subject_code='PERFIL-PROCESS-ARCHITECT-LF' AND sc.status='ACTIVE' AND sc.required;
 SELECT DISTINCT (ev.receipt_payload#>>'{profile_case_binding,suite_run_id}')::uuid INTO STRICT v_run FROM private.lf_evidence_ledger_v1 ev
 WHERE ev.receipt_kind='PROFILE_CASE_EXECUTION' AND ev.receipt_payload->>'creation_execution_id'=v_creation
 AND ev.receipt_payload#>>'{profile_case_binding,suite_code}'=v_suite AND ev.verification_state='VERIFIED';
 SELECT array_agg(ev.receipt_id ORDER BY ev.receipt_payload#>>'{profile_case_binding,test_code}') INTO v_receipts FROM private.lf_evidence_ledger_v1 ev
 WHERE ev.receipt_kind='PROFILE_CASE_EXECUTION' AND ev.receipt_payload->>'creation_execution_id'=v_creation
 AND ev.receipt_payload#>>'{profile_case_binding,suite_code}'=v_suite AND ev.receipt_payload#>>'{profile_case_binding,suite_run_id}'=v_run::text AND ev.verification_state='VERIFIED';
 v_res:=private.lf_profile_native_cases_import_v1(v_creation,v_suite,v_run,v_receipts,v_train);
 IF v_res->>'status' IS DISTINCT FROM 'PROFILE_RAW_IMPORTED' THEN RAISE EXCEPTION 'PROFILE_RAW_IMPORT_READBACK:%',v_res; END IF;
 v_res:=private.lf_profile_qualification_stage_v1(v_creation,ARRAY[v_run],v_train);
 IF v_res->>'status' IS DISTINCT FROM 'READY_FOR_REVIEW' THEN RAISE EXCEPTION 'PROFILE_NATIVE_STAGE_READBACK:%',v_res; END IF;
 PERFORM public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',$lesson${"codigo":"PROFILE-QUALIFICATION-INITIAL-LIFECYCLE-CONFLICT-001","consumer_role":["GPT_NATIVE","CLAUDE_NATIVE"],"lote_origen":"HARNESS-FRENTE-A3-PERFIL-PROCESOS","root_cause_family":"R5_EROSION_PROCESO","categoria":"DB","severidad":"Medium","lifecycle_phase":"VALIDATION","detectability":"LOUD_EARLY","pr":"#6167","patron":"Profile staging inserts QUAL_QUALIFYING while canonical qualification insert trigger requires QUAL_UNQUALIFIED","titulo":"Iniciar calificación de perfiles en el estado canónico y aplicar START_QUALIFICATION","descripcion":"#6167 Train abortó al insertar la calificación de perfil, después de importar localmente seis recibos reales. La transacción revirtió datos importados y no dejó una calificación.","causa_raiz":"lf_profile_qualification_stage_v1 y lf_profile_qualification_effect_guard_v1 exigían insertar directamente QUAL_QUALIFYING, incompatible con lf_assign_initial_lifecycle_state_v1 para QUALIFICATION_LIFECYCLE (QUAL_UNQUALIFIED).","prevencion":"Reutilizar el patrón lf_run_strategy_qualification_v1: insertar el estado inicial de catálogo, resolver START_QUALIFICATION y actualizar por la transición canónica en la misma transacción; preservar checks de sujeto, evidencia, Train y finalizador. No deshabilitar trigger ni escribir estado terminal directo.","validacion":"Postgres log 2026-12-19 07:19:46.119 UTC: LF_LIFECYCLE_INSERT_MUST_START_INITIAL:QUALIFICATION_LIFECYCLE:QUAL_QUALIFYING:QUAL_UNQUALIFIED; readback cero suite_run, calificación y ledger de migración. Transición START_QUALIFICATION vigente.","source_context":"Primera calificación integral real de perfil nuevo, soporte L6 publicado, Train #6167.","source_ref":"https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50459067765/job/155694201474","evidencia":"R50459067765 job155694201474 línea exact apply falló en lf_profile_qualification_stage_v1 línea 27; postgres_logs 07:19:46.119Z LF_LIFECYCLE_INSERT_MUST_START_INITIAL. No se aplicó 20261219071900; cero filas lf_qualification_receipts PERFIL, cero suite_run 00f69d56. Se reutiliza estado inicial y START_QUALIFICATION sin crear nuevas validaciones."}$lesson$::jsonb,v_train);
END $stage$;
