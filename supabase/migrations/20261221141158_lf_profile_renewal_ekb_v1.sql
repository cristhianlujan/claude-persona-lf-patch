-- #6287. Registro de incidentes mediante el escritor del Train.
BEGIN;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text; expected text;
 records jsonb := $lessons$[
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "PROFILE-RENEWAL-6231",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6287",
    "source_context": "Renovación de PERFIL-PROCESS-ARCHITECT-LF tras #6231",
    "codigo": "PROFILE-RENEWAL-SCOPE-REPLAY-001",
    "titulo": "Un dictamen de alcance posterior colisiona con la revisión inicial del mismo sujeto",
    "patron": "PROFILE_RENEWAL_SCOPE_AFTER_DIFF",
    "descripcion": "El dictamen del diff de #6286 ya ocupa la clave global de REVIEW_DECISION e INDEPENDENT_REVIEW_RECEIPT. El complemento de #6231 no alcanzó la calificación.",
    "causa_raiz": "lf_record_independent_review_step_v3 usa INDEPENDENT_REVIEW para ambos alcances. Una ejecución distinta no cambia la clave global. El ensayo local omitió esa restricción.",
    "prevencion": "Conservar los recibos y la unicidad. Reunir el dictamen y sus tres refs de alcance antes de registrar el primer PASS. Si ya existe, resolver la sucesión de alcance en la ruta canónica antes de reintentar.",
    "validacion": "Verificar lf_evidence_ledger_v1_global_subject_key en el ensayo PG17 y leer el par original por revisión y merge antes de reservar.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50818476757",
    "evidencia": "#6287, run 50818476757, lf_record_independent_review_step_v3 línea 261, lf_evidence_ledger_v1_global_subject_key. PRE-APPLY STOP. Recibo original 17a9fc8d-e81e-4e60-b33c-c761f44ee31d intacto. Evento 23179."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "PROFILE-RENEWAL-6231",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6287",
    "source_context": "Renovación de PERFIL-PROCESS-ARCHITECT-LF tras #6231",
    "codigo": "PROFILE-RENEWAL-BASE-MOVED-001",
    "titulo": "Main avanzó entre la preparación de la rama y PASE de la renovación",
    "patron": "PROFILE_RENEWAL_BASE_MOVED_DURING_CI",
    "descripcion": "PASE y parity rechazaron la base inicial de #6287.",
    "causa_raiz": "El cambio concurrente de main de 4a15b88d a 1f5849b2 dejó desactualizada la base de los checks.",
    "prevencion": "Integrar main por merge, comprobar el diff y esperar los checks del nuevo SHA antes de encolar.",
    "validacion": "PASE y migration-source-parity verdes en e449e34e942519e830c5bbce56c7b0fd2845734c.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6287",
    "evidencia": "Jobs 156833113954 y 156833114558. El merge de main conservó el SQL de #6287 y resolvió la discrepancia de base."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_profile_renewal_ekb_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;


 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   code0:=item->>'codigo';
   expected:='NEW_ERROR';
   PERFORM pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||code0,0));
   -- El evento de la misma fuente prueba entrega previa, aun si otra
   -- recurrencia actualizó posteriormente source_ref en la ficha.
   IF NOT EXISTS (SELECT 1 FROM public.lf_eventos ev
     WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0
       AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
       AND ev.payload->>'source_ref'=item->>'source_ref') THEN
     receipt:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item,tr);
     IF receipt->>'classification' IS DISTINCT FROM expected
        OR receipt#>>'{readback,codigo}' IS DISTINCT FROM code0
        OR receipt#>>'{readback,source_ref}' IS DISTINCT FROM item->>'source_ref'
        OR receipt->>'event_id' IS NULL
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_EKB_WRITER_REJECTED:%',code0
       USING HINT='Reconciliar la ocurrencia con el recibo del escritor antes de reintentar.'; END IF;
   END IF;
   IF (SELECT count(*) FROM public.lf_error_knowledge k
       JOIN public.lf_eventos ev ON ev.entidad_codigo=k.codigo AND ev.entidad_tipo='LF_PIPELINE_EKB'
       WHERE k.codigo=code0 AND upper(k.estado) IN ('ACTIVO','ACTIVE')
         AND strpos(k.evidencia,item->>'evidencia')>0
         AND ev.payload->>'classification'=expected
         AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
         AND ev.payload->>'source_ref'=item->>'source_ref'
         AND ev.payload->>'acceptance_declared'='false')<>1
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_PROFILE_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
