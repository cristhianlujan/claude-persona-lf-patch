BEGIN;
SET LOCAL search_path TO public,pg_catalog;
DO $guard$
BEGIN
 IF encode(sha256(convert_to(pg_get_functiondef('public.lf_write_pipeline_ekb_v1(text,jsonb,text)'::regprocedure),'UTF8')),'hex')
 IS DISTINCT FROM 'ab007064d530ff88479add10411e8404c0de7107423bcc07f7db9251fef97b2a' THEN RAISE EXCEPTION 'Review current EKB writer and rebase before applying'; END IF;
END $guard$;
DO $learning$
DECLARE
 tr text;
 item jsonb := $lesson${
  "codigo": "HARNESS-PROFILE-BOUND-EVIDENCE-RESOLUTION-001",
  "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/52009514143",
  "source_context": "Harness · carril público · validación de Design System · paso 50; remitir al mantenedor del resolver gobernado. Sin cambio de alcance, fuente oficial de negocio ni autoridad de efecto.",
  "lote_origen": "HARNESS-PROFILE-EVIDENCE-REVALIDATION-20261226",
  "evidencia": "Recurrencia verificada: #7885, run 52009514143, artefacto 17934719395, EVIDENCE_SOURCE_UNRESOLVED:0..6; 0/7 en resolved_source_refs. RUN original EXEC-PROFILE-GATE2-6380F9EEC7B23EF0BBA62760, 7/11 limpios hasta 47. Readback: 7/7 fuentes existen, dos outputs previos COMPLETED y huellas coinciden con el recibo de contexto 25671. El lector private.lf_profile_reviewed_execution_evidence_v1 obtiene IDs de literal_request/resolved_scope, no de los entregables admitidos en 45; el lector de runtime consume exclusivamente las referencias/recibos devueltos por el bridge. #7889 run 52011775937 confirmó NATIVE_MODEL_INPUT_READY sobre el mismo ID, sin efecto y sin skill seleccionada; no prueba reparación. Acción para Harness: recuperar las referencias admitidas mediante el resolvedor existente, con autorización, readback y huella por fuente; revalidar 50/60, continuar mismo RUN a 70/80 con juez existente y derivar Quality. No omitir referencias, no fabricar evidencia, no abrir otro RUN ni tocar Router/Figma. Causa local observada: no propagación al manifiesto del validador; reparación transversal pendiente."
}$lesson$::jsonb;
 receipt jsonb;
 code0 text := item->>'codigo';
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_ekb_profile_bound_evidence_recurrence_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_EKB_TRAIN_REQUIRED'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||code0,0));
 IF NOT EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=code0 AND upper(k.estado) IN ('ACTIVO','ACTIVE'))
 THEN RAISE EXCEPTION 'API_DATA_CONTRACT_PROFILE_EKB_ORIGINAL_NOT_ACTIVE'; END IF;
 IF NOT EXISTS (SELECT 1 FROM public.lf_eventos ev WHERE ev.entidad_tipo='LF_PIPELINE_EKB'
   AND ev.entidad_codigo=code0 AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
   AND ev.payload->>'source_ref'=item->>'source_ref') THEN
   receipt:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item,tr);
   IF receipt->>'classification' IS DISTINCT FROM 'RECURRENCE'
     OR receipt#>>'{readback,codigo}' IS DISTINCT FROM code0
     OR receipt#>>'{readback,source_ref}' IS DISTINCT FROM item->>'source_ref'
     OR receipt->>'event_id' IS NULL
   THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_EKB_WRITER_REJECTED'; END IF;
 END IF;
 IF (SELECT count(*) FROM public.lf_error_knowledge k JOIN public.lf_eventos ev
      ON ev.entidad_codigo=k.codigo AND ev.entidad_tipo='LF_PIPELINE_EKB'
      WHERE k.codigo=code0 AND upper(k.estado) IN ('ACTIVO','ACTIVE')
        AND strpos(k.evidencia,item->>'evidencia')>0
        AND ev.payload->>'classification'='RECURRENCE'
        AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
        AND ev.payload->>'source_ref'=item->>'source_ref'
        AND ev.payload->>'acceptance_declared'='false')<>1
 THEN RAISE EXCEPTION 'API_DATA_CONTRACT_PROFILE_EKB_READBACK_FAILED'; END IF;
END $learning$;
COMMIT;
