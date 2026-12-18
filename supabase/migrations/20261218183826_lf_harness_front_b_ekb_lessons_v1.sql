-- Front B: five observed errors/practices, no certification of unpublished migrations.
-- Precedent #6092: exact Train authority, public writer and event readback. No DDL.
BEGIN;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text;
 records jsonb := $lessons$[
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-B",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CI",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6085",
    "codigo": "CI-PASE-MERGE-GATE-STALE-BASE-001",
    "patron": "BLOCK_PASE_MERGE_GATE_STALE_BASE",
    "titulo": "Sincronizar main sin modificar el delta auditado cuando falla currentness",
    "descripcion": "En #6085 el PASE del candidato podía estar verde mientras el Merge Gate y migration-source-parity rechazaban su base antigua.",
    "causa_raiz": "Main avanzó después de fijar la base del candidato; los controles de currentness compararon la base del evento con main vivo, no falló la lógica ACTIVATE.",
    "prevencion": "Verificar ascendencia exacta de main antes de Train; merge de main en la rama sin rebase ni force-push; comparar cada blob del delta auditado, resolver conflictos conservando ambas ramas y repetir checks exact-head y receptor.",
    "validacion": "Run 50324130006: jobs 155234434476 y 155234433291 fallaron por base 85e7c4da frente a main 8e88c041. Merge f8706372 desde 66baa513 + 6ac9d231 preservó 11 blobs; run 50347669211 ambos jobs SUCCESS; PASE 50347675648 y PG17 19/19; receptor 50347675790 1/1 CONSUMED, comentario 7848042377.",
    "source_context": "Corrección verificada en #6085, f87063726f26bfc231a830549b6cd1ad3f8e2388, sin autoridad de aplicación.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50324130006/job/155234434476",
    "evidencia": "BLOCK_PASE_MERGE_GATE_STALE_BASE; FAIL_MIGRATION_PARITY_FOCAL_REF_CURRENTNESS. Delta auditado byte-idéntico tras merge; comprobación terminal de los runs 50347669211, 50347675648, 50347675790."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-B",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "TRANSPORT",
    "severidad": "High",
    "lifecycle_phase": "IMPLEMENTATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6083",
    "codigo": "NATIVE-REVIEWED-TRANSPORT-SUCCESSOR-PIN-MISMATCH-001",
    "patron": "PASE_RECOVERY_TRACKING_SUBPROCESS_PRE_ADMISSION_SOURCE_PIN_MISMATCH",
    "titulo": "Pin histórico de transporte debe admitir sucesiones exactas revisadas sin relajar guardas",
    "descripcion": "Al integrar #6088 en #6083, el test test_tracking_subprocess_pre_admission rechazó el carrier de P5b aunque su transporte era una revisión identificable.",
    "causa_raiz": "El verificador de bootstrap había fijado solo el hash cedc50b6 y líneas 2175/2220; P5b conserva un transporte distinto, hash 961e89ff y frames 2186/2231 en la fuente parcheada. La divergencia no significa traza forjada.",
    "prevencion": "Al integrar una sucesión verificada, añadir exclusivamente su hash de fuente y números de línea obtenidos de la fuente materializada; conservar la versión anterior, pins workflow/parche y rechazar mutaciones de fuente/frame. No editar el transporte productivo para satisfacer el verificador.",
    "validacion": "Run 50344258477 job 155304629818 en cb73bd3e FAIL; 65e28305 agrega el segundo par exacto y negativos para ambos frames; run 50345580837 job 155309168852 SUCCESS, 17/17 tests recuperación y bootstrap prior_attempts=2 archive_preserved=true; PG17 P5b 12/12, receptor 50345580694 CONSUMED.",
    "source_context": "Delta de sandbox runner y test_terminal_readback; migración y transporte de P5b intactos desde f6f1565e. No implica nuevo comportamiento productivo.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50344258477/job/155304629818",
    "evidencia": "Fallo AssertionError False is not true en test_tracking_subprocess_pre_admission; sucesión exacta 961e89ffe1dfc52e78b84561c669dece3187338a517d845d3a5f84853f33d0dd→2186/2231; anterior cedc50b6bc6857f8619f1b62a869f11b07b146929755719f46050b19fc666fe4→2175/2220. Commit https://github.com/cristhianlujan/claude-persona-lf-patch/commit/65e283050b3aeea27cac602733eceba6e176df3a."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-B",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "GOVERNANCE",
    "severidad": "Medium",
    "lifecycle_phase": "DESIGN",
    "detectability": "PROCESS_DEPENDENT",
    "pr": "#6085",
    "codigo": "GOV-PR-SINGLE-PIECE-REVIEW-BOUNDARY-001",
    "patron": "MIXED_ACTIVATE_AND_RECEIVER_REPAIR_REVIEW_SCOPE",
    "titulo": "Una pieza por PR para conservar la frontera de auditoría",
    "descripcion": "Buena práctica ordenada por el dueño/revisor: #6085 combinó ACTIVATE y un delta de recuperación del receptor (+233 líneas de runner); fue aceptado excepcionalmente, no un rechazo de auditoría.",
    "causa_raiz": "La reparación de un carrier y la activación del productor se incluyeron en el mismo candidato aunque tienen criterios y superficies de revisión diferentes; ambos frentes tocaron runner.py.",
    "prevencion": "Separar corrección del carrier, QUALIFY, ACTIVATE y aprendizaje EKB en PR propios; declarar scope y evidencia exactos; si existe dependencia, publicar y leer la predecesora antes de sincronizar el siguiente PR. No convertir la excepción auditada en permiso general.",
    "validacion": "Revisión conjunta del 18/12/2026 12:22 Lima aprobó #6085 66baa513 y #6083 65e28305 e instruyó una pieza por PR desde entonces. Verificar archivos, una migración, harness-map o fuera-de-mapa y scope de cada candidato futuro.",
    "source_context": "Decisión de dirección del 18/12/2026 12:22 Lima. Aprendizaje preventivo, no se afirma rechazo ni impacto productivo.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6085",
    "evidencia": "Diff de #6085 incluye migración ACTIVATE y runner/test del receptor; #6083 toca runner.py; el revisor aprobó la excepción con obligación futura de separar piezas."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-B",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "GOVERNANCE",
    "severidad": "Medium",
    "lifecycle_phase": "PREFLIGHT",
    "detectability": "LOUD_EARLY",
    "pr": "#6083",
    "codigo": "GOV-TRAIN-MIGRATION-ORDER-RECONCILIATION-001",
    "patron": "CANDIDATE_MIGRATION_VERSION_BELOW_LIVE_FLOOR",
    "titulo": "Train asigna versión posterior al mayor de main y ledger antes de aplicar",
    "descripcion": "Buena práctica preventiva verificada en la fuente: la candidata P5b 20261217235915 es anterior al ledger vivo, sin colisión exacta ni rechazo de parity. No debe aplicarse fuera de orden.",
    "causa_raiz": "Durante revisión concurrente, otras migraciones se aplican antes de la publicación del candidato; la versión elegida en desarrollo puede quedar por debajo del piso del ledger.",
    "prevencion": "Comprobar versión ausente, max(main) y max(ledger); conservar SQL exacto. Si parity lo admite, dejar al Train gobernado asignar una versión estrictamente posterior al piso mediante lf_migration_assign_version.py y lf_migration_version_order_check.py; verificar nueva fuente, checks y readback. No renombrar/aplicar manualmente fuera de la ruta.",
    "validacion": "PASE Merge Gate 50345575775, jobs 155309149394 y 155309149709 SUCCESS; ledger max observado 20261218152218, candidata ausente; workflow Train de main 6ac9d231 líneas 345–509 exige retimestamp atómico antes de aplicar, conserva el blob. Publicación P5b aún no ejecutada; confirmar asignación efectiva cuando ocurra.",
    "source_context": "Verificación de preflight P5b, no prueba de aplicación ni afirmación de orden fuera del Train.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/blob/6ac9d23155baee8138568ab38e36b41634b7af72/.github/workflows/lf-migration-merge-train.yml#L345-L509",
    "evidencia": "Candidato 20261217235915, ledger max 20261218152218, parity PASS en run 50345575775. Contrato Train: retimestamp si candidato <= floor, sin cambiar SQL y nuevo exact-head."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-B",
    "root_cause_family": "R2_NO_VE",
    "categoria": "GOVERNANCE",
    "severidad": "High",
    "lifecycle_phase": "DESIGN",
    "detectability": "LOUD_EARLY",
    "pr": "#6071 / #6081 / #6084 / #6085",
    "codigo": "LF-NUCLEO-CI-UNDETERMINED-UNBOUNDED-WAIT-001",
    "patron": "PENDING_V1_UNDETERMINED_WITHOUT_AGE_BOUND",
    "titulo": "No usar edad de corrida nula para acotar una espera de observación indeterminada",
    "descripcion": "El juicio #6074 DEVOLVER detectó que ENF_CI_PENDING v1 admitía ESPERAR para UNDETERMINED sin límite de edad ni salida automática verificable. El defecto estaba en una candidata; no se afirma que produjera una espera indefinida en producción.",
    "causa_raiz": "La regla usaba ci_run_age_seconds, que es NULL en observaciones CI UNDETERMINED; la rama indeterminada quedaba sin condición temporal y sin regla complementaria al umbral.",
    "prevencion": "Registrar el hecho de edad del episodio ci_wait_age_seconds vía FACT_PRODUCER, derivar solo de ancla persistida del mismo execution/step/run y reloj servidor; calificar y activar por separado, conservar plazo menor y presupuesto. Proponer condiciones complementarias por datos (<umbral ESPERAR, >=umbral CORREGIR para UNDETERMINED); ante ancla ausente reconsulta/reparación acotadas, nunca inferir cero o PASS. Contrastar bordes, no solape, acciones y paridad de reglas previas antes de juicio y promoción.",
    "validacion": "PG17 19/19 candidato ACTIVATE #6085 R50347675648; Train R50350924914 COMPLETED con activation_id 3 y readback PASS MODULO.D06. #6077/#6078 G05 y 24/24 dominios PASS por regla; juicio independiente CLAUDE #6104/#6105 PASS 7/7; promociones #6106/#6107 PROMOVIDA_AUTO, eventos 23066/23067; fechas 2026-12-18 18:28:57.620487Z y 18:29:23.525486Z → 2027-01-01 mismas horas, +14 días, en_sombra=true. STALLED/REJECTED inalteradas, PENDING v1 DESCARTADA. Verificación normativa, no prueba del registrador real D06.",
    "source_context": "Dictamen #6074, reparación P2c aprobada por dueño y publicada en sombra el 18/12/2026; sin escritura directa.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6074",
    "evidencia": "G05 evento 23037 JUICIO_REGISTRADO DEVOLVER v1; hecho productor #6081; QUALIFY b26bf9fc-eff1-43ee-929d-7a7bc7a43038 #6084; ACTIVATE #6085 R50350924914; eventos propuestas 23052/23053, juicios 23064/23065 y promociones 23066/23067, R50360823688/R50360827373 SUCCESS. Readback RO de publicada_desde/exigible_desde y estado PUBLICADA, plazo_ok=true, en_sombra=true."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_harness_front_b_ekb_lessons_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;

 -- Deterministic preflight before any write: complete packet and unique codes/patterns.
 IF jsonb_array_length(records)<>5 OR
   (SELECT count(DISTINCT r->>'codigo') FROM jsonb_array_elements(records) r)<>5 OR
   (SELECT count(DISTINCT r->>'patron') FROM jsonb_array_elements(records) r)<>5
 THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_PROOF_REQUIRED' USING HINT='Reconcile the five verified Front B lessons with the original packet.'; END IF;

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
