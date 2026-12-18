-- Frente A: three verified development learnings, no operation activation.
BEGIN;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text;
 records jsonb := $frontajson$[
  {
    "categoria": "GOVERNANCE",
    "severidad": "Medium",
    "lifecycle_phase": "IMPLEMENTATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "lote_origen": "FRENTE-A",
    "codigo": "HARNESS-PG17-BRIDGE-ARITY-001",
    "patron": "run_local_bridge() takes from 2 to 5 positional arguments but 6 were given",
    "titulo": "Desfase de firma al extender el puente PG17",
    "descripcion": "La calificación de A1 se detuvo antes de ejecutar la prueba nueva por argumentos incompatibles entre el runner y el puente clonado.",
    "causa_raiz": "Se amplió la invocación del puente PG17 sin ampliar de modo consistente la firma de la función invocada.",
    "prevencion": "Actualizar en una misma unidad todas las firmas y call sites; verificar aridad y ejecutar el camino real de calificación, no solo py_compile.",
    "validacion": "PASE exacto R50345980894 terminal SUCCESS en 501f700ac2f529583107d595d0efa9b4790a271c; prueba de sombra PG17 7/7.",
    "source_context": "A1 #6099, error en PASE aislado, corregido en candidato; no publicación.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50345488569/job/155308837276",
    "evidencia": "R50345488569 TypeError de run_local_bridge; corrección 501f700a; R50345980894 job 155310564868 SUCCESS.",
    "pr": "#6099"
  },
  {
    "categoria": "GOVERNANCE",
    "severidad": "Medium",
    "lifecycle_phase": "IMPLEMENTATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "lote_origen": "FRENTE-A",
    "codigo": "HARNESS-SQL-TEMPLATE-DOLLAR-001",
    "patron": "guard_legacy_readers.py: ValueError: unterminated SQL dollar string",
    "titulo": "Interpolación de sustitución altera SQL con delimitadores dólar",
    "descripcion": "PASE de A2 rechazó en preflight la migración antes de aplicarla: macro de sustitución JS expandió el sufijo de reemplazo y duplicó parte del cuerpo.",
    "causa_raiz": "Se usó un reemplazo de cadena JavaScript que interpretó dólar seguido de comilla simple como expansión del texto posterior, duplicando el cuerpo de SQL.",
    "prevencion": "Usar reemplazo por función o concatenación literal para construir SQL; cotejar fuente exacta y delimitadores con guard_legacy_readers antes de hacer push.",
    "validacion": "El guard local reconoce una definición y cero FAIL; PASE R50354738767 superó A4 y alcanzó PG17. El éxito A4 no certifica el resto de la prueba.",
    "source_context": "A2 #6101, ec80ccaa a 834c809d; sandbox, sin efectos productivos.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50354472736/job/155340047133",
    "evidencia": "R50354472736 job 155340047133 guard_legacy_readers.py:56 ValueError; ec80ccaa contenía tres delimitadores; 834c809d contiene dos; R50354738767 A4 success.",
    "pr": "#6101"
  },
  {
    "categoria": "GOVERNANCE",
    "severidad": "Medium",
    "lifecycle_phase": "IMPLEMENTATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "PROCESS_DEPENDENT",
    "lote_origen": "FRENTE-A",
    "codigo": "HARNESS-RECORDER-SHADOW-AUTHORITY-001",
    "patron": "D06 recorder en sombra: observación no equivale a autoridad de bloqueo",
    "titulo": "Preservar comportamiento legado y separar la observación del enforcement",
    "descripcion": "Buena práctica verificada en PG17: una evaluación normativa en sombra que observa una falla no bloquea ni cambia el resultado del escritor legado.",
    "causa_raiz": "Un acoplamiento de observación normativa y transición material sin separar autoridad puede cambiar el resultado de operaciones sin reglas exigibles.",
    "prevencion": "Invocar la transición oficial en sombra con applied=false; comprobar equivalencia antes/después sin reglas exigibles, recibo por paso y fallo observado sin cambiar salida material. No acreditar autoridad productiva por un fixture.",
    "validacion": "A1 en 501f700a, PG17 7/7, 3/3 recibos de sombra íntegros; 2 filas/6 respuestas sin diferencias; regla exigible observada FAIL no aplicada al legado.",
    "source_context": "Buena práctica candidata A1 #6099, no incidente productivo ni activación.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50345980894/job/155310564868",
    "evidencia": "R50345980894 job 155310564868 PASE SUCCESS y prueba aislada A1; recorder_observation.mode=SHADOW applied=false; readback de 3 recibos.",
    "pr": "#6099"
  }
]$frontajson$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_front_a_ekb_verified_findings_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;

 -- Deterministic preflight before any write: complete packet and unique codes/patterns.
 IF jsonb_array_length(records)<>3 OR
   (SELECT count(DISTINCT r->>'codigo') FROM jsonb_array_elements(records) r)<>3 OR
   (SELECT count(DISTINCT r->>'patron') FROM jsonb_array_elements(records) r)<>3
 THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_PROOF_REQUIRED' USING HINT='Reconcile the three verified findings with the original packet.'; END IF;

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
