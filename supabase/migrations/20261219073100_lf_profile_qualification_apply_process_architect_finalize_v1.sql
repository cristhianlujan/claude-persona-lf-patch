-- Consume the verified same-context native review. The existing finalizer
-- alone materializes criterion outcomes and qualification; no runtime effect.
DO $finalize$
DECLARE v_train text; v_creation constant text:='EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-007';
 v_qualification uuid; v_review uuid; v_result jsonb;
BEGIN
 SELECT e.execution_id INTO STRICT v_train FROM public.lf_operation_execution e
 WHERE e.target_code ~ '^[0-9]{14}_lf_profile_qualification_apply_process_architect_finalize_v1$'
 AND e.status='IN_PROGRESS' AND private.lf_profile_support_train_v1(e.execution_id,'QUALIFICATION');
 SELECT q.qualification_id INTO STRICT v_qualification FROM public.lf_qualification_receipts q
 WHERE q.source_execution_id=v_creation AND q.subject_code='PERFIL-PROCESS-ARCHITECT-LF' AND q.subject_type='PERFIL'
 AND q.lifecycle_state_code='QUAL_QUALIFYING' AND q.invalidated_at IS NULL;
 SELECT ev.receipt_id INTO STRICT v_review FROM private.lf_evidence_ledger_v1 ev
 WHERE ev.receipt_kind='PROFILE_NATIVE_QUALITY_PACK' AND ev.verification_state='VERIFIED'
 AND ev.receipt_payload->>'creation_execution_id'=v_creation
 AND ev.receipt_payload#>>'{profile_judge_binding,qualification_id}'=v_qualification::text;
 v_result:=private.lf_profile_native_finalize_v1(v_qualification,v_review,v_train);
 IF v_result->>'status' IS DISTINCT FROM 'QUALIFIED_WITH_NATIVE_QUALITY_PACK_TRAIN_CLOSE_PENDING'
 OR v_result->>'state' IS DISTINCT FROM 'QUAL_QUALIFIED' THEN
 RAISE EXCEPTION 'PROFILE_NATIVE_FINALIZE_READBACK:%',v_result; END IF;
 PERFORM public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',$lesson${"codigo":"PROFILE-FORMALIZATION-CURRENT-HEAD-PRODUCER-GAP-001","consumer_role":["GPT_NATIVE","CLAUDE_NATIVE"],"lote_origen":"HARNESS-FRENTE-A3-PERFIL-PROCESOS","root_cause_family":"R5_EROSION_PROCESO","categoria":"GOVERNANCE","severidad":"Medium","lifecycle_phase":"VALIDATION","detectability":"LOUD_EARLY","pr":"#6168","patron":"Profile formalization requires proof bound to the final Train head, but the Train recorder currently transports only the migration head, without profile subtree evidence","titulo":"Transportar readback de perfil en el HEAD final del Train antes de formalizar","descripcion":"Brecha de integración identificada por inspección de código vivo, no por una ejecución fallida de formalización. El código de soporte requiere un recibo PROFILE_SOURCE_CURRENTNESS verificado del HEAD final. El registrador Train vigente no transporta el readback del árbol de perfil. Se conserva la calificación y no se declara formalización.","causa_raiz":"private.lf_profile_formalization_apply_v1 toma manifest.head_sha y exige PROFILE_SOURCE_CURRENTNESS con binding del árbol y entrypoint; train_execution_manifest(ctx) solo lleva producer, train_run_id, pr, head_sha (y una excepción owner-backfill). El Train sincroniza/retimestamp antes de begin.","prevencion":"Reutilizar productor y ledger L6 en el Train vigente: leer GitHub en el HEAD final después de sincronizar/retimestamp, verificar SHA de árbol/entrypoint y transportar evidencia exacta antes del apply. No incrustar el SHA futuro dentro de la propia migración ni declarar un recibo VERIFIED a partir de la fuente esperada. Cambios de infraestructura por CONTROL_SYSTEM según plan.","validacion":"Inspección de pg_proc de lf_profile_formalization_apply_v1 y lf_record_independent_review_step_v3; búsqueda exacta en repo PROFILE_SOURCE_CURRENTNESS solo encontró soporte SQL y test. Workflow .github/workflows/lf-migration-merge-train.yml líneas 467-500, 644-677 y recorder train_execution_manifest líneas 425-443. Ledger sin recibos de ese tipo al revisar. No se ha ejecutado un apply de formalización.","source_context":"Primera formalización integral 007, tras #6167, #6168; análisis estático de la ruta vigente.","source_ref":"https://github.com/cristhianlujan/claude-persona-lf-patch/blob/main/sandbox/lf_contract_gate_test/db_write_transport/lf_train_execution_recorder.py#L425-L443","evidencia":"private.lf_profile_formalization_apply_v1 líneas 14-31 (PROFILE_FORMALIZATION_CURRENT_TRAIN_SOURCE_REQUIRED); Train recorder manifest líneas 425-443; cero PROFILE_SOURCE_CURRENTNESS en ledger. Hallazgo abierto: no se declara corrección ni bypass."}$lesson$::jsonb,v_train);
END $finalize$;
