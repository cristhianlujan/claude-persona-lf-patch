-- N/T05 · lecciones de publicar la regla de operación hija abierta (#7359, #7416). PRE_EKB_GATE via lf_write_pipeline_ekb_v1.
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
    "lote_origen": "N-T05-REGLA-HIJA",
    "root_cause_family": "R5_EROSION_PROCESO",
    "severidad": "High",
    "source_context": "N/T05 · regla de operación hija abierta · 24/12/2026",
    "categoria": "CONTRACT_GOVERNANCE",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#7416",
    "codigo": "NUCLEO-FIRST-STAGE-RULE-PIN-LIMIT-001",
    "patron": "lf_execution_pins_v1_pin_payload_check 23514",
    "titulo": "Publicar la primera regla de una etapa impidió iniciar perfiles",
    "descripcion": "Al publicar ENF_PROFILE_CHILD_CLOSED, toda admisión nueva de EJECUCION_PERFIL_LF falló con 23514 entre las 06:58 y las 07:05 Lima del 24/12/2026.",
    "causa_raiz": "La admisión fija una copia de las reglas de cada etapa con una regla exigible, unos 15 KB por etapa. La segunda etapa superó el tope de 24000 bytes de private.lf_execution_pins_v1. La prueba aislada no lo vio porque su catálogo de reglas es más chico que el real.",
    "prevencion": "Antes de publicar la primera regla de una etapa, medir el paquete normativo que fijó la última ejecución real y sumar el de la etapa nueva. Después de publicar, iniciar un perfil real enseguida.",
    "validacion": "Un inicio real posterior a la publicación queda admitido y su paquete fijado mide menos que el tope vigente de 262144 bytes.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/7416",
    "evidencia": "Issue #7414 rechazado con 23514. Tras #7416, EXEC-PROFILE-GATE2-CD0FD4E430A6AB974C847992 inició y cerró 11/11."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "N-T05-REGLA-HIJA",
    "root_cause_family": "R5_EROSION_PROCESO",
    "severidad": "High",
    "source_context": "N/T05 · regla de operación hija abierta · 24/12/2026",
    "categoria": "CONTRACT_GOVERNANCE",
    "lifecycle_phase": "VALIDATION",
    "detectability": "PROCESS_DEPENDENT",
    "pr": "#7359",
    "codigo": "NUCLEO-STAGE-RULE-DECIDES-EVERY-STEP-001",
    "patron": "STAGE_RULE_EVALUATED_IN_EVERY_STEP_OF_STAGE",
    "titulo": "Una regla de etapa decide en todos los pasos de esa etapa",
    "descripcion": "La regla de la operación hija se necesitaba solo al cerrar, en el paso 80, pero su etapa E6 también contiene el paso 70 y allí también se evalúa.",
    "causa_raiz": "La aplicación de una regla se ancla en la etapa y no en el paso. Frenar en el 70 dejaría trabadas las operaciones hijas que necesitan ese paso limpio para terminar.",
    "prevencion": "Antes de anclar una regla en una etapa, listar todos sus pasos. Si debe decidir en uno solo, el hecho calculado por el servidor debe leer el paso y no informar faltas en los demás.",
    "validacion": "Una ejecución real muestra la regla evaluada en cada paso de la etapa y frena únicamente en el paso previsto.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/7359",
    "evidencia": "EXEC-PROFILE-GATE2-CD0FD4E430A6AB974C847992: regla evaluada en los pasos 70 y 80, cierre 11/11. Guía carril_harness.md 1.9.6."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_child_rule_ekb_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(records) LOOP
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