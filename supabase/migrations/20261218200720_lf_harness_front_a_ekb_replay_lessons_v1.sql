-- Front A: two verified replay and changeset lessons; no production behavior change.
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
    "lote_origen": "HARNESS-FRENTE-A",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CI",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6103",
    "codigo": "HARNESS-EKB-REPLAY-WRITER-SUBSTRATE-001",
    "patron": "PG17 reduced catalog replay lacks public.lf_write_pipeline_ekb_v1",
    "titulo": "Calificar escritura EKB en clon completo con el escritor vigente",
    "descripcion": "El replay de #6103 ejecutó una migración de datos en el esquema reducido de PG17 y falló con function public.lf_write_pipeline_ekb_v1(unknown, jsonb, text) does not exist.",
    "causa_raiz": "El clasificador de replay incluyó la migración de aprendizaje por su contenido referencial, pero el sustrato reducido no contiene la autoridad original de escritura EKB.",
    "prevencion": "No ocultar identificadores ni omitir el replay. Reusar el clon nativo publicado y su escritor real; verificar autoridad Train y PRE_EKB_GATE por separado, ejecutar la fuente exacta dos veces y comprobar ausencia de duplicados y readback de eventos.",
    "validacion": "R50358909912 job 155355486126 EKB_ADDITIONAL_PG17 records=5 replay=deduplicated missing_train=rejected missing_gate=rejected; PASE 9/9; nueva corrida R50359508528 SUCCESS; Train R50359511876 COMPLETED, eventos 23058–23062.",
    "source_context": "#6103 2b1b1a78 falló; a668d564 preparó calificación sobre clon; 9882829a completó manifiesto.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50357411461/job/155350289777",
    "evidencia": "18:11:51Z ERROR function public.lf_write_pipeline_ekb_v1(unknown, jsonb, text) does not exist. Corrección verificada por R50358909912, no por suppressión de prueba; readback los cinco eventos NEW_ERROR."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-A",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CI",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6103",
    "codigo": "HARNESS-REPAIR-CHANGESET-RECLASSIFY-001",
    "patron": "EKB data-only candidate changes scope to mixed migration plus test carrier after repair",
    "titulo": "Recalificar el perímetro del changeset tras reparar su prueba",
    "descripcion": "Buena práctica derivada de #6103: su delta inicial era solo escritura EKB; la reparación del ensayo añadió dos runners y cambió la selección de los controles aplicables.",
    "causa_raiz": "La clasificación de la propuesta inicial no constituye una autorización inmutable para un delta que se expande durante una reparación, incluso si el efecto productivo sigue siendo solo datos.",
    "prevencion": "Antes de cada push correctivo, volver a clasificar el diff completo desde base vigente y declarar las nuevas rutas de pruebas en el mismo manifiesto de la solución. Conservar el error general existente CI_CHANGESET_COVERAGE_INCOMPLETE sin duplicarlo ni omitir controles.",
    "validacion": "R50358645822 job 155354559272 falló Build canonical PASE applicability: CLASSIFICATION_REQUIRED. 9882829a incluyó las cuatro rutas exactas del changeset; R50358909912 9/9 PASS y R50359508528 SUCCESS. El delta de producción permaneció solo escritura gobernada EKB.",
    "source_context": "Aprendizaje de cambio de perímetro durante reparación, distinto del registro legado del error general CI_CHANGESET_COVERAGE_INCOMPLETE; no se altera esa fila porque su código con guiones bajos no satisface el patrón del writer.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50358645822/job/155354559272",
    "evidencia": "2026-12-18T18:17:05Z FAIL_CI_PLAN_APPLICABILITY_UNRESOLVED:CLASSIFICATION_REQUIRED; diff 9882829a añade manifiesto lf-front-a2-ekb-verification.json, PASE exacto 9/9 SUCCESS."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_harness_front_a_ekb_replay_lessons_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;

 -- Deterministic preflight before any write: complete packet and unique codes/patterns.
 IF jsonb_array_length(records)<>2 OR
   (SELECT count(DISTINCT r->>'codigo') FROM jsonb_array_elements(records) r)<>2 OR
   (SELECT count(DISTINCT r->>'patron') FROM jsonb_array_elements(records) r)<>2
 THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_PROOF_REQUIRED' USING HINT='Reconcile the two verified Front A lessons with the original packet.'; END IF;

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
