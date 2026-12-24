-- SALY Trabajadores: 6 errores reproducidos y 3 hallazgos abiertos; solo EKB, no reglas SALY.
-- Reutiliza el writer y la autoridad Train de la migración A3; no DDL.
BEGIN;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text;
 records jsonb := $lessons$[
  {
    "codigo": "HARNESS-NUCLEO-CANDIDATE-CHANGE-MODE-001",
    "patron": "REVISION_SOLO_REGLA_CANDIDATA",
    "titulo": "Seleccionar la operación según el estado de la versión",
    "descripcion": "Se intentó REVISION sobre CMO-026 v2 publicada; recibo 25241 rechazado.",
    "causa_raiz": "Elección de REVISION sin comprobar el estado ni si la candidata había sido publicada.",
    "prevencion": "Leer estado e historial: REVISION solo candidata nunca publicada; CAMBIO sobre vigente sin candidata abierta. No promover durante la revisión.",
    "validacion": "25241 rechazado; 25242–25245 materializaron cuatro candidatas con CAMBIO; AST 25/25. Vigentes anteriores sin cambio.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/7296",
    "pr": "#7296–7298",
    "evidencia": "Error de procedimiento reproducido; corrección verificada.",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "SALY Trabajadores · revalidación 23/12/2026 Lima · fallo de procedimiento observado y corrección verificada",
    "lote_origen": "SALY-TRABAJADORES-REVALIDACION-20261223"
  },
  {
    "codigo": "HARNESS-PROFILE-BOUND-EVIDENCE-RESOLUTION-001",
    "patron": "EVIDENCE_SOURCE_UNRESOLVED:8..15",
    "titulo": "Resolver referencias antes del output del perfil",
    "descripcion": "El validador rechazó referencias externas sin manifiesto resolutor en #7300.",
    "causa_raiz": "El sobre no suministraba la resolución exigida para las referencias externas.",
    "prevencion": "Comprobar que toda referencia se resuelva con fuente/autoridad real. Una referencia inline prueba el entregable local, no una fuente externa independiente. No simular resolución.",
    "validacion": "R51509039403 bloqueó; #7301 R51509353326 retomó 5BC1F8A2 y #7302 cerró 11/11 con alcance y procedencia honestos.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/51509039403",
    "pr": "#7300–7302",
    "evidencia": "PROFILE_BOUND_VALIDATOR_NOT_PASS; artefacto 17737360768; EXEC-PROFILE-GATE2-5BC1F8A22D565043F7023AC6.",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "SALY Trabajadores · revalidación 23/12/2026 Lima · fallo de procedimiento observado y corrección verificada",
    "lote_origen": "SALY-TRABAJADORES-REVALIDACION-20261223"
  },
  {
    "codigo": "HARNESS-NUCLEO-PACKAGE-HASH-PREFLIGHT-001",
    "patron": "NUCLEO_REQUEST_SCHEMA_INVALID:TRUNCATED_PACKAGE_SHA",
    "titulo": "Transferir hashes completos desde el recibo",
    "descripcion": "ONB-013 v4 se envió con SHA de paquete de 57 caracteres.",
    "causa_raiz": "Copia manual truncada en el transporte de la identidad del paquete.",
    "prevencion": "Serializar directamente desde el readback; validar 64 caracteres hex y coincidencia exacta de regla, versión y sha antes de pedir juicio.",
    "validacion": "25250 rechazado; recibo fuente 25244 hash 1f4ecde8e6dcc168d4e11ac7a5f16de3bd3e220f9914d1dbea0d1d8355dd3272; 25254 juicio 806 PASS tras revisión específica 11/11; no repetir las otras tres.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/7303",
    "pr": "#7303–7307",
    "evidencia": "Error del operador; no es fallo normativo de la regla.",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "SALY Trabajadores · revalidación 23/12/2026 Lima · fallo de procedimiento observado y corrección verificada",
    "lote_origen": "SALY-TRABAJADORES-REVALIDACION-20261223"
  },
  {
    "codigo": "HARNESS-QUALITY-DERIVED-LITERAL-001",
    "patron": "PROFILE_PHRASE_GATE2_NOT_VALID:DERIVED_QUALITY",
    "titulo": "Conservar solicitud y padre al derivar Quality",
    "descripcion": "Dos admisiones de Quality rechazadas tras alterar frase y quitar source_execution_id.",
    "causa_raiz": "Desalineación observada entre entrada derivada y vínculo al pedido original; no se atribuye causa interna no comprobada.",
    "prevencion": "Reutilizar literalmente la solicitud y alcance original, source_execution_id y verificar la nueva ejecución autorizada antes de continuar.",
    "validacion": "R51510308572 y R51510583536 rechazados; #7310 admitió 7C65E39C y #7311–7312 terminó 11/11.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/51510308572",
    "pr": "#7308–7312",
    "evidencia": "EXEC-PROFILE-GATE2-7C65E39C161097FDA43FBF75; correlación reproducida con reparación.",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "SALY Trabajadores · revalidación 23/12/2026 Lima · fallo de procedimiento observado y corrección verificada",
    "lote_origen": "SALY-TRABAJADORES-REVALIDACION-20261223"
  },
  {
    "codigo": "HARNESS-SKILL-REQUEST-RESULT-PARITY-001",
    "patron": "SKILL_RESULT_NOT_SUPPORTED_BY_SOURCES:RESULT_NOT_FROM_REQUEST",
    "titulo": "Regenerar result al modificar el request de una skill",
    "descripcion": "Data Impact Review rechazó resultado reutilizado con un request distinto.",
    "causa_raiz": "El resultado se obtuvo de un input anterior; faltaban fechas de fuente válidas en la preparación inicial.",
    "prevencion": "Ejecutar la skill oficial sobre el input exacto, fechas reales, fuentes y blob sha; no reutilizar output transformado. Verificar recibo y conservar el padre.",
    "validacion": "RUN-F364553C4B3CD8290078 rechazado; RUN-6C03BE4CE4266B8E4A66 COMPLETED REVIEW_READY_WITH_FINDINGS; mismo padre 2343A9F0.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/7317",
    "pr": "#7317–7319",
    "evidencia": "RESULT_NOT_FROM_REQUEST; SOURCE_DATE_INVALID observado localmente, no resultado gobernado.",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "SALY Trabajadores · revalidación 23/12/2026 Lima · fallo de procedimiento observado y corrección verificada",
    "lote_origen": "SALY-TRABAJADORES-REVALIDACION-20261223"
  },
  {
    "codigo": "HARNESS-NATIVE-SKILL-SERIALIZED-LIMIT-001",
    "patron": "PROFILE_SKILL_INVOKE_REQUEST_INVALID:SKILL_INPUT_SERIALIZED_LIMIT",
    "titulo": "Prevalidar tamaño JSON de input de skill",
    "descripcion": "Security rechazó la invocación de un sobre compacto de aproximadamente 50.875 caracteres; parser limita len(json.dumps(skill_input)) a 50000.",
    "causa_raiz": "No se midió el objeto skill_input con la serialización exacta antes del envío.",
    "prevencion": "Medir len(json.dumps(skill_input)) según parser; reducir solo contexto redundante, preservar escenarios y fuentes, recalcular resultado oficial. No confundir con bytes del body ni los siete pasos por lote.",
    "validacion": "R51511660174 rechazó #7321; #7324 compactó input; RUN-91A990AFD20B4C8F87F3 COMPLETED REVIEW_READY_WITH_FINDINGS verificado por readback del padre.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/51511660174",
    "pr": "#7321–7324",
    "evidencia": "EXEC-PROFILE-GATE2-6B7F16559FF76798B86BC24A; readback de skill completada, no juicio del perfil.",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "SALY Trabajadores · revalidación 23/12/2026 Lima · fallo de procedimiento observado y corrección verificada",
    "lote_origen": "SALY-TRABAJADORES-REVALIDACION-20261223"
  },
  {
    "codigo": "HARNESS-QUALITY-GOV037-JUDGE-CONTEXT-001",
    "patron": "QUALITY_GOV037_FULL_GATE_BUNDLE_REQUIRED:CURRENT_CONTEXT",
    "titulo": "Separar juicio semántico, resolución de evidencias y PASS formal",
    "descripcion": "Quality devolvió 19/25; las cuatro candidatas tenían PASS formal, pero faltó bundle GOV037 de revisión semántica independiente y resolución.",
    "causa_raiz": "Desajuste abierto entre exigencia del bundle y mandato de juez del procedimiento existente; causa de diseño por confirmar, no modificar GOV037.",
    "prevencion": "Mantener integridad y resolución real de fuentes, sin declarar independencia ficticia ni agregar otro LLM. Elevar compatibilidad al Harness. El PASS del paso 70 sobre RETURN no significa PASS sustantivo.",
    "validacion": "Quality 7C65E39C 11/11 con devolución 19/25; 4/4 juicios de candidata PASS. Pendiente corrección gobernada transversal.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/7312",
    "pr": "#7310–7312",
    "evidencia": "Hallazgo abierto; no promover, no alterar control GOV037 ni declarar su obsolescencia.",
    "categoria": "GOVERNANCE_EVIDENCE",
    "severidad": "High",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "Quality",
      "judge",
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R2_NO_VE",
    "detectability": "PROCESS_DEPENDENT",
    "source_context": "SALY Trabajadores · revalidación 23/12/2026 Lima · hallazgo abierto, alcance de evidencia delimitado",
    "lote_origen": "SALY-TRABAJADORES-REVALIDACION-20261223"
  },
  {
    "codigo": "SALY-TRA-REINGRESO-LOTE-ATOMICIDAD-001",
    "patron": "DIR05:DUPLICATES_POSSIBLE:REINGRESO_MASIVO",
    "titulo": "Reactivación por carga ordinaria preservando historial",
    "descripcion": "Data detectó riesgo de duplicación de vínculo en diseño de reactivación y concurrencia; no se probó incidencia en producción.",
    "causa_raiz": "En fuentes revisadas no se demuestra reserva/versionado atómico del vínculo y del episodio ni idempotencia del comando.",
    "prevencion": "Por persona/empresa, conservar identidad y deuda/contratos/contador; RRHH reingreso sin límite por lote autorizado desde baja efectiva, no levantar bloqueos temporales/futuros/seguridad; no adelanto automático. Replay mismo comando devuelve recibo, nuevo comando autorizado se evalúa; conflicto con baja posterior rechaza fila; maker-checker y tracking.",
    "validacion": "RUN-6C03BE4CE4266B8E4A66 COMPLETED REVIEW_READY_WITH_FINDINGS, DIR05. Pendiente prueba de integridad y concurrencia: no se asegura existencia física del defecto.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/7319",
    "pr": "#7319",
    "evidencia": "Hallazgo de diseño específico SALY, no norma nueva ni error productivo.",
    "categoria": "HALLAZGO_DISENO_SALY",
    "severidad": "High",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "Data",
      "Process",
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R2_NO_VE",
    "detectability": "PROCESS_DEPENDENT",
    "source_context": "SALY Trabajadores · revalidación 23/12/2026 Lima · hallazgo abierto, alcance de evidencia delimitado",
    "lote_origen": "SALY-TRABAJADORES-REVALIDACION-20261223"
  },
  {
    "codigo": "SALY-TRA-SEGURIDAD-COBERTURA-001",
    "patron": "SECURITY_ACCESS_REVIEW:ADVERSE_CASE_WITHOUT_CONTROL:TRABAJADORES",
    "titulo": "Separar hallazgos de cobertura de vulnerabilidad demostrada",
    "descripcion": "Security observó cuatro fuentes candidatas no vinculantes y siete escenarios sin control exigible en las fuentes revisadas.",
    "causa_raiz": "Cobertura documental de fuentes revisadas insuficiente para probar control exigible; no prueba ausencia global ni incidente real.",
    "prevencion": "Evaluar permiso salarial por acción, congelar destino, revocar sesión, recuperación segura, llave separada, contador baja voluntaria y auditoría exportación; confirmar contra autoridades vigentes sin usar candidatas como regla. No exponer datos de otra empresa.",
    "validacion": "RUN-91A990AFD20B4C8F87F3 COMPLETED REVIEW_READY_WITH_FINDINGS SAR-01–11. Pendiente dictamen y cierre de escenarios faltantes.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/7324",
    "pr": "#7324",
    "evidencia": "Hallazgo de cobertura del skill, no vulnerabilidad productiva confirmada ni publicación de reglas.",
    "categoria": "HALLAZGO_DISENO_SALY",
    "severidad": "High",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "Security",
      "Quality",
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R2_NO_VE",
    "detectability": "PROCESS_DEPENDENT",
    "source_context": "SALY Trabajadores · revalidación 23/12/2026 Lima · hallazgo abierto, alcance de evidencia delimitado",
    "lote_origen": "SALY-TRABAJADORES-REVALIDACION-20261223"
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_ekb_saly_trabajadores_revalidation_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;

 -- Deterministic preflight before any write: complete packet and unique codes/patterns.
 IF jsonb_array_length(records)<>9 OR
   (SELECT count(DISTINCT r->>'codigo') FROM jsonb_array_elements(records) r)<>9 OR
   (SELECT count(DISTINCT r->>'patron') FROM jsonb_array_elements(records) r)<>9
 THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_PROOF_REQUIRED' USING HINT='Reconcile the nine SALY revalidation entries with the original packet.'; END IF;

 -- Lock in deterministic order and check all duplicate/conflict candidates before recording.
 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   code0:=item->>'codigo';
   PERFORM pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||code0,0));
   IF EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo<>code0
       AND (k.patron=item->>'patron' OR k.causa_raiz=item->>'causa_raiz'))
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_DUPLICATE:%',code0 USING HINT='Reconcile the existing cause and pattern before retrying.'; END IF;
   IF EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=code0
     AND (k.patron IS DISTINCT FROM item->>'patron' OR k.causa_raiz IS DISTINCT FROM item->>'causa_raiz'
       OR k.prevencion IS DISTINCT FROM item->>'prevencion' OR k.validacion IS DISTINCT FROM item->>'validacion'
       OR strpos(coalesce(k.evidencia,''),item->>'evidencia')=0))
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_CAUSE_CONFLICT:%',code0 USING HINT='Reconcile the exact recorded occurrence before retrying.'; END IF;
 END LOOP;

 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   code0:=item->>'codigo';
   -- Exact replay is not a new occurrence: do not increment frequency.
   IF NOT EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=code0) THEN
     receipt:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item,tr);
     IF receipt->>'classification' IS DISTINCT FROM 'NEW_ERROR'
        OR receipt#>>'{readback,codigo}' IS DISTINCT FROM code0
        OR receipt#>>'{readback,source_ref}' IS DISTINCT FROM item->>'source_ref'
        OR receipt->>'event_id' IS NULL
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_WRITER_REJECTED:%',code0 USING HINT='Verify writer receipt and event.'; END IF;
   END IF;
   IF (SELECT count(*) FROM public.lf_error_knowledge k WHERE k.codigo=code0 AND k.patron=item->>'patron'
       AND k.causa_raiz=item->>'causa_raiz' AND k.prevencion=item->>'prevencion'
       AND k.validacion=item->>'validacion' AND k.root_cause_family=item->>'root_cause_family'
       AND k.source_ref=item->>'source_ref' AND upper(k.estado) IN ('ACTIVO','ACTIVE')
       AND strpos(k.evidencia,item->>'evidencia')>0)<>1
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED:%',code0 USING HINT='Compare original evidence, cause and prevention.'; END IF;
   IF (SELECT count(*) FROM public.lf_eventos ev
     WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0
       AND ev.payload->>'classification'='NEW_ERROR'
       AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
       AND ev.payload->>'source_ref'=item->>'source_ref'
       AND ev.payload->>'acceptance_declared'='false')<>1
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED:%',code0 USING HINT='Verify exactly one writer NEW_ERROR event for the observed source.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
