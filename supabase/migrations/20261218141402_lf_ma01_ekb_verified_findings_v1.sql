-- MA01 independent audit: five observed findings, no certification of correction.
-- Source packet SHA256: 3d589d7ac0977e53a363bcd37d2ce71e547fbe3edbfc6c93fcfedab63754e800.
-- Precedent: #6058 (lf_d07_ci_learning_v1), writer + exact Train authority.
-- No DDL, new rules, changes to D06/D07, deployment or activation of MA01.
BEGIN;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text;
 records jsonb := $ma01json$[
  {
    "categoria": "TRANSPORT",
    "severidad": "High",
    "lifecycle_phase": "IMPLEMENTATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50264333876/job/155030494757",
    "lote_origen": "MA01",
    "pr": "#6085",
    "codigo": "NATIVE-ANCESTRY-READ-UNBOUNDED-001",
    "patron": "NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:500",
    "titulo": "Comparación de ascendencia sin recuperación acotada previa a admisión",
    "descripcion": "El job real de #6085 terminó sin admisión ni recibo nativo cuando el GET compare recibió HTTP 500.",
    "causa_raiz": "previous_recovery_receipt invocaba una lectura gh de una sola llamada; el retry de comentarios no cubría compare de ascendencia y el checkpoint ordinario exigía admisión previa. Causa interna de HTTP 500 en GitHub desconocida.",
    "prevencion": "Reutilizar el mecanismo común de lectura acotada para compare, preservar identidad y plazo, distinguir errores recuperables/no recuperables y producir salida reconciliable al agotarse; no reiniciar presupuesto.",
    "validacion": "Pendiente de reparación operativa: comprobar 500→200, 502→503→200, agotamiento de 3 comparaciones, cambios de HEAD, plazo y error de guard; luego PASE exacto y CLAIM→EVALUATE→CONSUMED con presupuesto preservado.",
    "detectability": "LOUD_EARLY",
    "source_context": "Incidente real, HEAD 3f18b2b9ae516bc74eb89e81e30950adb7a23bc5.",
    "evidencia": "Run 50264333876 job 155030494757; RuntimeError NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:500; runner.py previous_recovery_receipt L3026; no marcadores de admisión/CLAIM/CONSUMED. SHA anterior no consta en log."
  },
  {
    "categoria": "TRANSPORT",
    "severidad": "High",
    "lifecycle_phase": "IMPLEMENTATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R2_NO_VE",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50264333876/job/155030494757",
    "lote_origen": "MA01",
    "pr": "#6085",
    "codigo": "NATIVE-HISTORICAL-FRAME-LINE-UNVERIFIED-001",
    "patron": "NATIVE_HISTORICAL_FRAME_LINE_UNVERIFIED",
    "titulo": "Verificador histórico admite líneas alteradas del transporte",
    "descripcion": "El verificador reconstruido de MA01 acepta tres mutaciones aisladas de la traza auténtica del script de transporte.",
    "causa_raiz": "La comparación de número de línea se limita al frame cuyo archivo coincide con runner.py; no coteja el número del frame de scripts/lf_profile_native_resume.py contra la fuente histórica materializada.",
    "prevencion": "Verificar cada frame contra fuente exacta histórica y parche comprometido del carrier, incluyendo archivo, función, línea y sentencia. No usar números fijos globales ni validar solo texto.",
    "validacion": "Reproducir tres mutaciones individuales 3980/3212/2229→8888, exigir rechazo de todas y aceptación del extracto auténtico; mantener negativos de runner 3026→3027 y presencia de CLAIM. Reparación aún no revalidada.",
    "detectability": "SILENT",
    "source_context": "Auditoría local de parches e8dee2d3 + df8b56ea; runner blob fdc4945cf7f937cf87beccfb845cd7626c055371 L2610–2621. No se certificó commit remoto candidato.",
    "evidencia": "3/3 frames de transporte alterados aceptados indebidamente. Fuente histórica materializada con native_resume_candidate.patch confirmó 3980,3212,2229; negativo de runner y CLAIM rechazados. Dictamen MA01 R1."
  },
  {
    "categoria": "TRANSPORT",
    "severidad": "High",
    "lifecycle_phase": "IMPLEMENTATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R2_NO_VE",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50264333876/job/155030494757",
    "lote_origen": "MA01",
    "pr": "#6085",
    "codigo": "NATIVE-CHECKPOINT-FAILED-OPERATION-MISATTRIBUTED-001",
    "patron": "NATIVE_CHECKPOINT_FAILED_OPERATION_MISATTRIBUTED",
    "titulo": "Checkpoint atribuye a compare el fallo de la guarda HEAD",
    "descripcion": "En la segunda oportunidad de reintento, head_current (GET del PR) falla; checkpoint reporta compare como path fallido.",
    "causa_raiz": "El except de la secuencia de lectura utiliza el path de compare previsto sin conservar la operación real que falló en la guarda de HEAD.",
    "prevencion": "Preservar operación prevista y operación fallida exacta, identidad, intento, presupuesto y código; verificar tratamiento histórico del fallo de guard sin reintentar mutaciones.",
    "validacion": "Inyectar compare HTTP 500 y head_current HTTP 500 antes del segundo compare; exigir 1 compare, 1 guard, checkpoint del GET PR y reconciliación competente de la traza. Reparación no revalidada.",
    "detectability": "SILENT",
    "source_context": "Auditoría local de parches e8dee2d3 + df8b56ea; runner blob fdc4945cf7f937cf87beccfb845cd7626c055371 L1343, L3008–3045.",
    "evidencia": "Ensayo R2: 1 compare y 1 guarda; checkpoint True, reason HTTP 500, path compare erróneo; traza difiere de compare_get."
  },
  {
    "categoria": "TRANSPORT",
    "severidad": "High",
    "lifecycle_phase": "IMPLEMENTATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50264333876/job/155030494757",
    "lote_origen": "MA01",
    "pr": "#6085",
    "codigo": "NATIVE-PREADMISSION-INVALID-JSON-CHECKPOINT-MISSING-001",
    "patron": "NATIVE_PREADMISSION_INVALID_JSON_CHECKPOINT_MISSING",
    "titulo": "JSON inválido de lectura nativa omite checkpoint preadmisión",
    "descripcion": "JSONDecodeError inyectado en una respuesta GET se propaga sin checkpoint.",
    "causa_raiz": "La excepción de decodificación queda fuera del conjunto capturado por el except de preadmisión.",
    "prevencion": "Distinguir respuesta inválida de éxito/HTTP normal; producir checkpoint exacto y fail-closed con acción competente, sin volver a clasificar como éxito ni extender a escrituras.",
    "validacion": "Inyectar JSON inválido, exigir diagnóstico exacto y checkpoint, no admisión, no consumo, presupuesto intacto; verificar no reintento indebido. Reparación aún no revalidada.",
    "detectability": "LOUD_LATE",
    "source_context": "Auditoría local reconstruida, runner blob fdc4945cf7f937cf87beccfb845cd7626c055371 L3025–3045.",
    "evidencia": "Ensayo R2: JSONDecodeError se propaga; no LF_NATIVE_PRE_ADMISSION_CHECKPOINT. Caso local, no incidente real independiente."
  },
  {
    "categoria": "TRANSPORT",
    "severidad": "High",
    "lifecycle_phase": "IMPLEMENTATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50264333876/job/155030494757",
    "lote_origen": "MA01",
    "pr": "#6085",
    "codigo": "NATIVE-PREADMISSION-CHECKPOINT-NOT-RESUMABLE-001",
    "patron": "NATIVE_PREADMISSION_CHECKPOINT_NOT_RESUMABLE",
    "titulo": "Checkpoint de log no acredita reentrada durable",
    "descripcion": "El delta emite diagnóstico terminal pero la reentrada después de recuperar dependencia no quedó demostrada; no constituye consumo ni cierre.",
    "causa_raiz": "El checkpoint observado carece de execution_id, declara automatic_retry=false y durable_resume_attested=false; el verificador reconoce traza histórica de compare pero no consume checkpoint como autoridad de reentrada.",
    "prevencion": "Vincular la salida al propietario y ruta de sucesión existente con plazo, acción y readback; preservar identidad, mandato, historial y presupuesto; nunca tratar checkpoint aislado como autoridad o reiniciar presupuesto.",
    "validacion": "Reproducir agotamiento, recuperar dependencia y reentrar por sucesión autorizada; comprobar historial, CLAIM→EVALUATE→CONSUMED en el sujeto exacto y presupuesto. No probado; no equivale a afirmar inexistencia de ruta externa.",
    "detectability": "PROCESS_DEPENDENT",
    "source_context": "Brecha de acreditación R3 observada en delta local df8b56ea (runner blob fdc4945cf7f937cf87beccfb845cd7626c055371); no afirmar reparación ni inexistencia de mecanismos externos.",
    "evidencia": "Checkpoint contiene automatic_retry=false, durable_resume_attested=false, execution_id=null, saldo desconocido. Checkpoint aislado rechazado correctamente; no se observó reanudación durable. Dictamen R3."
  }
]$ma01json$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_ma01_ekb_verified_findings_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;

 -- Deterministic preflight before any write: complete packet and unique codes/patterns.
 IF jsonb_array_length(records)<>5 OR
   (SELECT count(DISTINCT r->>'codigo') FROM jsonb_array_elements(records) r)<>5 OR
   (SELECT count(DISTINCT r->>'patron') FROM jsonb_array_elements(records) r)<>5
 THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_PROOF_REQUIRED' USING HINT='Reconcile the five audit findings with the original packet.'; END IF;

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
