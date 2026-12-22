-- #6311 y #6314. Registro de cierre por el escritor del Train.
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
    "lote_origen": "PROFILE-PROCESS-6314",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "source_context": "Procesos y Flujos SALY · incidente #6311 · reejecución #6315 a #6317",
    "pr": "#6314",
    "codigo": "PROFILE-PROCESS-INLINE-OUTPUT-001",
    "titulo": "La salida propia de Procesos se confundía con evidencia externa",
    "patron": "PROFILE_OUTPUT_INLINE_BINDING_MISSING",
    "descripcion": "El paso 60 aceptó una devolución con mapa vacío. En #6311 el dictamen exigió resolver las URI de la revisión para estudiar el resultado elaborado en la propia ejecución.",
    "causa_raiz": "El adaptador de archivo no trasladaba al pack el contenido ligado al digest del RUN como fuente en línea. El dictamen confundía referencias de transporte con fuentes citadas por el perfil.",
    "prevencion": "Pasar el candidato y SHA-256 en la misma invocación por el binding inline_output. Resolver solo citas externas explícitas con lectores admitidos. Diferenciar digest del archivo y del ledger. No inferir autoridad de negocio.",
    "validacion": "Comprobar aceptación del RAW íntegro, rechazo de alteración y ausencia de lecturas externas si solo hay rutas inline. Releer pasos 50, 60, 70, 80 y autoridad terminal.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6316",
    "evidencia": "EXEC-PROFILE-GATE2-1062AE840F5CE20EC3EF92F2 · Actions 50852393836 · output_validate PASS · SHA-256 archivo 83a106a34438ce3eaade9c81fb171f4d557b51661780f476af7f3076a2393446 · cierre 50852599628, 11/11 READY."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "PROFILE-PROCESS-6314",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "source_context": "Procesos y Flujos SALY · incidente #6311 · reejecución #6315 a #6317",
    "pr": "#6314",
    "codigo": "PROFILE-PROCESS-MODULE-CONTEXT-001",
    "titulo": "Alcance de módulo sin contexto en la sesión de Procesos",
    "patron": "PROFILE_MODULE_SCOPE_WITHOUT_NUCLEO_READBACK",
    "descripcion": "El encargo SALY llegó con MODULE UNRESOLVED y sin referencias relacionadas. El selector de pantallas no era aplicable.",
    "causa_raiz": "La sesión de ejecución consumía los recibos de skills sin consultar el módulo y su ámbito en el Núcleo del negocio antes del paso 50.",
    "prevencion": "Resolver en la lectura admitida de la sesión y conservar módulo, padre y número de reglas efectivas. Mantener el hint original congelado. Separar reglas propuestas de vigentes. No inferir autoridad de efecto.",
    "validacion": "Contrastar la identidad del RUN, negocio, módulo único y padre antes de redactar. Comprobar el dictamen, alcance de lectura y recibo terminal.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6317",
    "evidencia": "EXEC-PROFILE-GATE2-1062AE840F5CE20EC3EF92F2 · main 0378880a6c822fbdd256eae7e348620e9eeb457c · lectura de sesión SALY EMPRESAS/CARGA_MASIVA RESOLVED con dos referencias y cero reglas efectivas. COMPLETED 11/11, recibo b0c898ea5f3a8117a4343e0f25dba9533386d2f40c07347cf40f93834723232d."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_process_architect_inline_context_ekb_v1$'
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
