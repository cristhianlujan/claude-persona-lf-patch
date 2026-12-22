BEGIN;
SET LOCAL search_path TO public,pg_catalog;
DO $guard$
BEGIN
 IF encode(sha256(convert_to(pg_get_functiondef('public.lf_write_pipeline_ekb_v1(text,jsonb,text)'::regprocedure),'UTF8')),'hex')
 IS DISTINCT FROM 'ab007064d530ff88479add10411e8404c0de7107423bcc07f7db9251fef97b2a' THEN RAISE EXCEPTION 'Review current EKB writer and rebase before applying'; END IF;
END $guard$;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text; expected text;
 records jsonb := $lessons$[
  {
    "codigo": "PROCESS-SALY-REVERSAL-LIST-001",
    "categoria": "CONTRATO",
    "titulo": "Procesos exige reversión como lista",
    "descripcion": "El paso 50 rechazó el entregable de alta individual antes de persistirlo.",
    "causa_raiz": "process.reversal_plan llegó como texto en vez de lista.",
    "patron": "PROCESS_SALY_REVERSAL_LIST_001",
    "prevencion": "Usar el esquema y validate_pack.py del perfil con inline_output para referencias internas antes de enviar el RAW.",
    "validacion": "Verificar forma, grafo, salida por defecto y PASS determinista en paso 60.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "Frente 2 SALY Trabajadores. Análisis documental mediante proceso gobernado.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6621",
    "pr": "#6603",
    "lote_origen": "SALY-TRABAJADORES-PROCESOS",
    "evidencia": "R50991304718 PROFILE_BOUND_VALIDATOR_NOT_PASS. Diagnóstico local INVALID_TYPE:$.process.reversal_plan. #6622 validó en la misma ejecución 251644C4."
  },
  {
    "codigo": "NATIVE-CONNECTOR-CLONE-001",
    "categoria": "OPERACION",
    "titulo": "Lectura inicial del repositorio por conector nativo",
    "descripcion": "El intento inicial de clonar desde el entorno local falló antes de descargar el repositorio.",
    "causa_raiz": "Se inició Git de red sin terminar de revisar las instrucciones del transporte nativo.",
    "patron": "NATIVE_CONNECTOR_CLONE_001",
    "prevencion": "Leer AGENTS.md y CLAUDE.md mediante el conector GitHub antes de iniciar el trabajo. Evitar Git de red local.",
    "validacion": "Verificar el contenido leído en la revisión exacta y PASE del commit.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "Frente 2 SALY Trabajadores. Análisis documental mediante proceso gobernado.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6603",
    "pr": "#6603",
    "lote_origen": "SALY-TRABAJADORES-PROCESOS",
    "evidencia": "Incidente documentado en alta individual. Recuperación por conector y PASE 50991838672 en 3febea56."
  },
  {
    "codigo": "PROCESS-SALY-SAME-RUN-001",
    "categoria": "BUENA_PRACTICA",
    "titulo": "Recuperar el paso pendiente por el recibo de la misma ejecución",
    "descripcion": "El checkpoint nativo puede devolver exit code 1 antes del juicio.",
    "causa_raiz": "El agente debe producir la entrada nativa y continuar en el mismo ID.",
    "patron": "PROCESS_SALY_SAME_RUN_001",
    "prevencion": "Contrastar texto, negocio, perfil y caller_run_id en el manifiesto. Leer pasos limpios antes de reanudar.",
    "validacion": "Comparar la huella de salida entre 50 y 60 y el pin de alcance de 40 antes del juicio. Verificar 11 pasos y recibo 80.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "Frente 2 SALY Trabajadores. Análisis documental mediante proceso gobernado.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6625",
    "pr": "#6603",
    "lote_origen": "SALY-TRABAJADORES-PROCESOS",
    "evidencia": "251644C4 y 798950AC cerraron con PASS_REVIEWED_CURRENT_CONTEXT en 11/11. #6616, #6622, #6625 y #6626, #6627, #6628."
  },
  {
    "codigo": "UI-REVIEW-APPLICABILITY-001",
    "categoria": "CONTRATO",
    "titulo": "Faltó declarar aplicabilidad del juicio con entrada única",
    "descripcion": "El transporte rechazó la revisión antes de persistir el juicio.",
    "causa_raiz": "NOT_TESTED y not_applicable llegaron sin applicability en router_direct_consistency.",
    "patron": "UI_REVIEW_APPLICABILITY_001",
    "prevencion": "Con entrada única del Router declarar ROUTER_ONLY y conservar el digest y la evidencia de la salida validada.",
    "validacion": "Verificar la revisión contra el procedimiento existente y leer los pasos 70 y 80.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "Frente 2 SALY Trabajadores. Análisis documental mediante proceso gobernado.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6623",
    "pr": "#6603",
    "lote_origen": "SALY-TRABAJADORES-PROCESOS",
    "evidencia": "Recurrencia en Procesos SALY 251644C4. R50991599223 rechazó la omisión de ROUTER_ONLY. #6625 conservó el candidato y cerró 11/11."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_saly_tra_ekb_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_SALY_TRA_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;


 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   code0:=item->>'codigo';
   expected:=CASE WHEN code0='UI-REVIEW-APPLICABILITY-001' THEN 'RECURRENCE' ELSE 'NEW_ERROR' END;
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
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_SALY_TRA_EKB_WRITER_REJECTED:%',code0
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
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_SALY_TRA_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
