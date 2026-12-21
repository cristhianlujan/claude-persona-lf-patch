-- #6287 y #6296. Registro de cierre por el escritor del Train.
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
    "source_context": "Renovación de PERFIL-PROCESS-ARCHITECT-LF tras #6231",
    "pr": "#6287",
    "codigo": "PROFILE-RENEWAL-READER-SCOPE-001",
    "titulo": "El lector muestra WAIT_REVIEW con dos alcances válidos de la misma renovación",
    "patron": "PROFILE_RENEWAL_READER_SCOPE_COUNT",
    "descripcion": "scripts/lf_profile_renewal.py devuelve phase WAIT_REVIEW pese a status VERIFIED y pending vacío al tener un dictamen inicial y un complemento.",
    "causa_raiz": "El lector cuenta todos los recibos PASS y espera exactamente uno. El emisor resuelve uno por las tres referencias de alcance.",
    "prevencion": "Leer status y pending de la renovación y contrastar el vínculo de la calificación, el complemento y el plan formalizado. No repetir la actualización ni emitir un tercer dictamen.",
    "validacion": "#6287 vinculó 35a2542d-8b07-40ef-98ae-56b3c87a284e. #6298 verificó READY sin acciones y admisión nativa.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6298",
    "evidencia": "Tras 8ce1f7a330e7ad2127b82734eb9d79a9a36882b3, resume devolvió VERIFIED, WAIT_REVIEW, pending=[], reviews=2. El plan integral_renewal muestra READY."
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
    "source_context": "Renovación de PERFIL-PROCESS-ARCHITECT-LF tras #6231",
    "pr": "#6296",
    "codigo": "PROFILE-RENEWAL-MERGE-RESUME-001",
    "titulo": "La reanudación tras HTTP 502 integró la migración sin cerrar la ejecución original",
    "patron": "TRAIN_RESUME_BEFORE_ORIGINAL_LEASE_EXPIRY",
    "descripcion": "#6296 emitió ambos recibos, pero GitHub respondió 502 al fusionar. El Train reanudado verificó el ledger y fusionó sin ejecutar el cierre del primer intento.",
    "causa_raiz": "La reanudación del recorder solo selecciona ejecuciones con lease vencido. El lease original seguía vigente al reanudar.",
    "prevencion": "Releer la versión exacta y el efecto. Preservar SHA y versión. Comprobar el vencimiento del lease y el estado de ejecución antes de reanudar y verificar el cierre después del merge. Nunca reaplicar.",
    "validacion": "El Train 50827753594 registró PASS_TRAIN_ALREADY_APPLIED_EXACT_READBACK, merge 5c5244cefae90237aac11147a492eeb7ca194939. El canario y la autorización se emitieron una sola vez.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50827267645",
    "evidencia": "EXEC-DB-TRAIN-PR6296-20261221145237-R50827267645 IN_PROGRESS con efecto SUCCEEDED a las 14:59 UTC. Lease hasta 15:54:30 UTC. Cierre administrativo pendiente. #6298 formalizado."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_profile_renewal_closeout_ekb_v1$'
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
