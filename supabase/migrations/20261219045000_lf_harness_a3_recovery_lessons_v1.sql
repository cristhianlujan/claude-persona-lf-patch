-- A3: cinco aprendizajes nuevos y dos recurrencias verificadas; datos exclusivamente.
-- Reutiliza el writer y autoridad Train de #6124. No DDL ni redefiniciones.
BEGIN;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text; class0 text; freq0 integer;
 records jsonb := $lessons$[
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-A3-NUEVO",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CI",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6130",
    "classification": "NEW_ERROR",
    "codigo": "HARNESS-PG17-FIXTURE-IDEMPOTENCY-PAIR-001",
    "patron": "PG17 fixture violates lf_operation_execution_idempotency_pair_ck",
    "titulo": "Conservar el par de idempotencia en fixtures de ejecución",
    "descripcion": "PG17 rechazó la fila de prueba por la restricción de par de idempotencia.",
    "causa_raiz": "El fixture construyó la ejecución sin conservar el par consistente idempotency_key/request_sha256 exigido por el esquema de producción.",
    "prevencion": "Construir fixtures con ambos campos consistentes con el contrato existente; no relajar la restricción ni alterar la BD real para que pase una prueba.",
    "validacion": "#6130 PASE R50442071638 SUCCESS tras corregir el fixture y mantener la restricción.",
    "source_context": "PG17 del frente A3, prueba de reparación de evidencia.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50439634628/job/155632532183",
    "evidencia": "R50439634628 job155632532183: lf_operation_execution_idempotency_pair_ck; reparación verificada por PASE R50442071638."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-A3-NUEVO",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CI",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6130",
    "classification": "NEW_ERROR",
    "codigo": "HARNESS-PG17-FIXTURE-SIBLING-BUDGET-001",
    "patron": "A3_D07_OFFER_MISSING when preceding parity fixture changes shared budget policy",
    "titulo": "Aislar los fixtures que mutan política y presupuesto",
    "descripcion": "La prueba de oferta D07 rechazó el presupuesto como no acreditado después de un fixture de paridad.",
    "causa_raiz": "Un fixture previo de paridad modificó la política/presupuesto compartidos en el mismo clon PG17; el caso hermano recibió max_attempts nulo en lugar de la política inicial.",
    "prevencion": "Ejecutar comparaciones de suites que modifican políticas en clones hermanos aislados; preservar la política y el plazo, sin inventar saldo ni aumentar el presupuesto.",
    "validacion": "#6130 PG17 del cierre 10/10 y PASE R50442071638 SUCCESS.",
    "source_context": "PG17 A3 D07 oferta y retorno, aislamiento de pruebas.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50439933305/job/155633501373",
    "evidencia": "A3_D07_OFFER_MISSING / GOVERNANCE_APPROVAL_D07_BUDGET_UNATTESTED, max_attempts null; mismo clon contaminado por paridad previa."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-A3-NUEVO",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CI",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6130",
    "classification": "RECURRENCE",
    "codigo": "HARNESS-HISTORICAL-SOURCE-PIN-SUCCESSION-001",
    "source_context": "#6130 sucesión exacta del parser nativo; repetir la prevención vigente.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50440279548/job/155634646371",
    "evidencia": "FIXTURE_RELEASE_INCOMPLETE en R50440279548 job155634646371 después de extender el parser: resolver SHA sucesor y frames históricos 2181/2226 tras aplicar parche original; conservar pin anterior, no relajar guarda. PASE R50442071638 SUCCESS."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-A3-NUEVO",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CI",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6130",
    "classification": "RECURRENCE",
    "codigo": "HARNESS-DENO-HISTORICAL-CANDIDATE-001",
    "source_context": "#6130 nueva ruta Edge; repetir la prevención vigente.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50440613286/job/155635753334",
    "evidencia": "R50440613286 job155635753334: 400 != 200 porque se probó el puerto nuevo con candidato histórico inerte. Separar caso real en profile_continuation_test.ts sin cambiar la suite histórica ni el oráculo. PASE R50442071638 SUCCESS."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-A3-NUEVO",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CI",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6132",
    "classification": "NEW_ERROR",
    "codigo": "HARNESS-RECORDER-STEP-SOURCE-BINDING-001",
    "patron": "contract_judge source_sha differs from canonical lf_operation_steps.source_sha",
    "titulo": "Reconciliar el SHA canónico de paso antes de reenviar evidencia",
    "descripcion": "El registro contract_judge de la hija original quedó bloqueado por divergencia de fuente y necesitó reparación de evidencia sin autoridad de efecto.",
    "causa_raiz": "La evidencia invocaba un source_sha que no correspondía al blob canónico vigente del paso registrado en lf_operation_steps.",
    "prevencion": "Leer la fuente exacta y contrato/juez del mismo paso, conservar padre/hija y presupuesto, corregir únicamente evidencia con claim exacto D07 y revalidar D06; no fabricar pin histórico ni PASS normativo.",
    "validacion": "EXEC-SKILL-9C74393523F60453: D06 #53 → orden D07 #60 → claim #61/dispatch 8899 → D06 #62 → D07 #63 STEP_REVALIDATED, presupuesto 1/3, normative_pass=false; callback #6132 R50442665857 exit75 por next_step=close, no fallo del paso.",
    "source_context": "Producción, mismo carrier padre-hija, reparación material de evidencia contract_judge.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50442665857",
    "evidencia": "Fuente anterior 81230f… no válida; blob canónico 1012a6ce037bfb5540a87c5706960e6465244df2; contract_judge STEP_CLEAN_PASS, dispatch 8899 DONE, recibos 53/60/61/62/63 y 2 intentos restantes."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-A3-NUEVO",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CI",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6134/#6136",
    "classification": "NEW_ERROR",
    "codigo": "HARNESS-NATIVE-GATE2-CHANNEL-ENTRY-POLICY-001",
    "patron": "PROFILE_PHRASE_GATE2_NOT_VALID with VALID semantic selection and blocked channel admission",
    "titulo": "Comprobar Gate2 después del selector semántico, no solo VALID",
    "descripcion": "La selección del Reparador fue semánticamente válida, pero el canal OPERACIONES no lo admitió para entrada directa.",
    "causa_raiz": "La prueba comprobó el finalizador semántico sin verificar la admisión efectiva del canal: OPERACIONES solo admitía el perfil Evidence Lineage Reviewer; Reparador requería la derivación técnica correspondiente al incidente investigado.",
    "prevencion": "Para un diagnóstico técnico genuino, describir literalmente el defecto técnico, seleccionar PROGRAMACION según objetivo, validar Stage1, todos los candidatos y el contexto Gate2 READY en solo lectura antes de BEGIN; nunca elegir otro perfil o canal únicamente para forzar admisión.",
    "validacion": "#6134 R50443754512 HTTP409 sin ejecución creada; #6136 R50443892764 admitió EXEC-PROFILE-GATE2-0EB827DC444E60904717AC2B por Gate2 READY, read_only.",
    "source_context": "A08 consumidor real para el mapa de procesos, sin alterar padre/hija de creación.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50443754512/job/155645901378",
    "evidencia": "PROFILE_PHRASE_GATE2_NOT_VALID; BLOCK_PROFILE_SELECTION_ADMISSION_RECONCILIATION_REQUIRED. Preflight Gate2 de solicitud técnica siguiente READY, #6136 devuelve NATIVE_EXECUTION_READY."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-A3-NUEVO",
    "root_cause_family": "UNCLASSIFIED_WITH_REASON",
    "categoria": "CI",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6133",
    "classification": "NEW_ERROR",
    "codigo": "HARNESS-PARITY-DOCKER-TRANSIENT-QUERY-001",
    "patron": "FAIL_LF_MIGRATION_PARITY_DB_QUERY:Run 'docker run --help' for more information",
    "titulo": "Reintentar exclusivamente el job Parity tras fallo de consulta Docker",
    "descripcion": "La consulta de paridad falló en Docker aunque el selftest previo pasó.",
    "causa_raiz": "El fallo observado está en la ejecución de la consulta DB de Parity mediante Docker; los logs disponibles solo muestran ayuda de Docker, por lo que la causa interna exacta permanece sin clasificar. No se atribuye a la migración.",
    "prevencion": "Conservar el candidato exacto, repetir únicamente los jobs fallidos de forma acotada y exigir paridad y gate verdes antes de Train. Si persiste, investigar causa real; no saltar el check ni cambiar código sin evidencia.",
    "validacion": "R50443365327 job155644660637 FAILURE; segundo intento job155644903523 SUCCESS y gate155644904828 SUCCESS, misma SHA 9b845a04. Train R50443578731 SUCCESS.",
    "source_context": "CI #6133, publicación aditiva de handler, sin alterar candidato.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50443365327/job/155644660637",
    "evidencia": "FAIL_LF_MIGRATION_PARITY_DB_QUERY:Run 'docker run --help' for more information; segundo intento del mismo workflow SUCCESS con SHA intacta."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_harness_a3_recovery_lessons_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;
 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo' LOOP
  code0:=item->>'codigo'; class0:=item->>'classification';
  PERFORM pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||code0,0));
  IF EXISTS (SELECT 1 FROM public.lf_eventos ev WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0 AND ev.payload->>'source_ref'=item->>'source_ref') THEN
   IF (SELECT count(*) FROM public.lf_eventos ev WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0 AND ev.payload->>'source_ref'=item->>'source_ref' AND ev.payload->>'classification'=class0 AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1' AND ev.payload->>'acceptance_declared'='false')<>1
   OR NOT EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=code0 AND strpos(k.evidencia,item->>'evidencia')>0)
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED:%',code0 USING HINT='Reconcile the original occurrence and event before retry.'; END IF;
   CONTINUE;
  END IF;
  SELECT frecuencia INTO freq0 FROM public.lf_error_knowledge WHERE codigo=code0;
  IF (class0='NEW_ERROR' AND (freq0 IS NOT NULL OR EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo<>code0 AND (k.patron=item->>'patron' OR k.causa_raiz=item->>'causa_raiz'))))
   OR (class0='RECURRENCE' AND freq0 IS NULL)
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_CAUSE_CONFLICT:%',code0 USING HINT='Reconcile the existing cause or recurrence before recording.'; END IF;
  receipt:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item-'classification',tr);
  IF receipt->>'classification' IS DISTINCT FROM class0 OR receipt#>>'{readback,codigo}' IS DISTINCT FROM code0
    OR receipt#>>'{readback,source_ref}' IS DISTINCT FROM item->>'source_ref' OR receipt->>'event_id' IS NULL
    OR (receipt->>'frequency_after')::integer IS DISTINCT FROM coalesce(freq0,0)+1
    THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_WRITER_REJECTED:%',code0 USING HINT='Verify writer receipt and event.'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=code0 AND k.source_ref=item->>'source_ref' AND upper(k.estado) IN ('ACTIVO','ACTIVE') AND k.frecuencia=coalesce(freq0,0)+1 AND strpos(k.evidencia,item->>'evidencia')>0)
    OR (SELECT count(*) FROM public.lf_eventos ev WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0 AND ev.payload->>'source_ref'=item->>'source_ref' AND ev.payload->>'classification'=class0 AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1' AND ev.payload->>'acceptance_declared'='false')<>1
    THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED:%',code0 USING HINT='Compare observed evidence, writer event and frequency.'; END IF;
 END LOOP;
END $learning$;
COMMIT;