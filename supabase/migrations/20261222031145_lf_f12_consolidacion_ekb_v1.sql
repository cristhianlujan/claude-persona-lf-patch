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
    "codigo": "HARNESS-F12-PG17-CARRIER-001",
    "categoria": "CONTRATO",
    "titulo": "Portadores PG17 duplicados para el mismo programa",
    "descripcion": "Se repetía el arranque de ensayos equivalentes de R02, R03 y R04.",
    "causa_raiz": "Cada consumidor abría su propio portador sin distinguir el alcance de la prueba.",
    "patron": "F12_PG17_CARRIER",
    "prevencion": "Compartir solo si coinciden programa y fixture. Mantener aislados los demás programas.",
    "validacion": "Verificar equivalencia y reversión individual en PG17.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R2_NO_VE",
    "detectability": "PROCESS_DEPENDENT",
    "source_context": "Frente 12, consolidación #6373, evidencia de #6407.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50926639221/job/157208287465",
    "pr": "#6407",
    "lote_origen": "HARNESS-F12-CONSOLIDACION",
    "evidencia": "#6399 y #6407. F12_PG17 shared=1 rollback=2 standalone=3 unrelated=0. R02, R03 y R04 5/5."
  },
  {
    "codigo": "HARNESS-F12-INV-REPORT-001",
    "categoria": "CONTRATO",
    "titulo": "El primer rechazo oculta defectos independientes",
    "descripcion": "La validación de declaraciones interrumpía el diagnóstico tras el primer defecto.",
    "causa_raiz": "El control de flujo mezclaba recopilación de defectos con decisión de admisión.",
    "patron": "F12_INV_REPORT",
    "prevencion": "Agrupar los fallos independientes y sus acciones en ValidationReport. Preservar el primer código y la autoridad de admisión.",
    "validacion": "Comprobar varios defectos simultáneos, restauración y límites heredados.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R2_NO_VE",
    "detectability": "PROCESS_DEPENDENT",
    "source_context": "Frente 12, consolidación #6373, evidencia de #6413.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50931293064/job/157224050205",
    "pr": "#6413",
    "lote_origen": "HARNESS-F12-CONSOLIDACION",
    "evidencia": "#6413 6b576a16. F12_INV_PG17 failures=4 rollback=BASE admission=2 inherited=2. Ensayos de candidatos, sin atribuir publicación. #6447 R50945164621 PG17 4 defectos en una lectura y rollback BASE. #6463 R50945159438 PG17 3 defectos y rollback idéntico. #6465 R50945171660 PG17 3 defectos, rollback idéntico y 3 intentos."
  },
  {
    "codigo": "HARNESS-F12-DOCX-LEGEND-001",
    "categoria": "CONTRATO",
    "titulo": "La leyenda documental se contó como dato",
    "descripcion": "DOCX_FIXTURE_DELTA en la prueba del índice generado.",
    "causa_raiz": "El ensayo contaba también la mención del marcador fuera de la columna de datos.",
    "patron": "F12_DOCX_LEGEND",
    "prevencion": "Comparar celdas de datos contra sus fuentes y regenerar sin completar metadatos desconocidos.",
    "validacion": "Comparar dos generaciones y revertir el cambio de fixture.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R2_NO_VE",
    "detectability": "PROCESS_DEPENDENT",
    "source_context": "Frente 12, consolidación #6373, evidencia de #6421.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50932090802/job/157226735399",
    "pr": "#6421",
    "lote_origen": "HARNESS-F12-CONSOLIDACION",
    "evidencia": "#6421 88311182. Corrección R50934139193 job 157233683520. F12_DOCX_PG17 4/4, dos fuentes, reversión idéntica."
  },
  {
    "codigo": "HARNESS-F12-CUT-LEAF-001",
    "categoria": "CONTRATO",
    "titulo": "La reversión de ensayo presuponía resolver_leaf",
    "descripcion": "Una referencia literal en la prueba de reversión dependía de la forma concreta de la muestra.",
    "causa_raiz": "El ensayo acoplaba la restauración a un elemento de prueba fijo.",
    "patron": "F12_CUT_LEAF",
    "prevencion": "Usar la identidad del fixture y conservar el histórico. La prueba no autoriza cambiar de algoritmo.",
    "validacion": "Verificar v1 sin cambios y restauración de v2 en los dos casos aislados.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R2_NO_VE",
    "detectability": "PROCESS_DEPENDENT",
    "source_context": "Frente 12, consolidación #6373, evidencia de #6425.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50936102675/job/157240273900",
    "pr": "#6425",
    "lote_origen": "HARNESS-F12-CONSOLIDACION",
    "evidencia": "#6425 6b8a02c5. R04 PG17 2/2 con historia conservada, sin cutover."
  },
  {
    "codigo": "HARNESS-F12-TRAIN-RACE-001",
    "categoria": "CONTRATO",
    "titulo": "Dos sincronizaciones compiten por la rama del Train",
    "descripcion": "El Train se detuvo antes de aplicar por stale info.",
    "causa_raiz": "La rama avanzó entre la lectura y el envío del Train al integrarse main en paralelo.",
    "patron": "F12_TRAIN_RACE",
    "prevencion": "Sincronizar antes de la auditoría y dejar la rama al Train durante el intento activo.",
    "validacion": "Tras un STOP comprobar el HEAD, distancia a main y checks antes de reetiquetar.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R2_NO_VE",
    "detectability": "PROCESS_DEPENDENT",
    "source_context": "Frente 12, consolidación #6373, evidencia de #6447.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50944053210",
    "pr": "#6447",
    "lote_origen": "HARNESS-F12-CONSOLIDACION",
    "evidencia": "#6447 PRE-APPLY STOP 01:27 UTC. Rama sincronizada cd3bf571, sin aplicación por ese intento."
  },
  {
    "codigo": "HARNESS-PARITY-DOCKER-TRANSIENT-QUERY-001",
    "categoria": "CONTRATO",
    "titulo": "Consulta Docker transitoria de parity",
    "descripcion": "Fallo de consulta del ledger en CI.",
    "causa_raiz": "Fallo transitorio de consulta.",
    "patron": "F12_PARITY",
    "prevencion": "Reintentar el job fallido si la base sigue vigente.",
    "validacion": "Confirmar éxito en el mismo commit.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R2_NO_VE",
    "detectability": "PROCESS_DEPENDENT",
    "source_context": "Frente 12, consolidación #6373, evidencia de #6399.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50924712961/job/157201867359",
    "pr": "#6399",
    "lote_origen": "HARNESS-F12-CONSOLIDACION",
    "evidencia": "#6399 R50924712961. Falló la consulta del job 157201867359 y pasó el reintento 157202440244 en el mismo HEAD.",
    "classification": "RECURRENCE"
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_f12_consolidacion_ekb_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_F12_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;


 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   code0:=item->>'codigo';
   expected:=coalesce(item->>'classification','NEW_ERROR');
   item:=item-'classification';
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
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_F12_EKB_WRITER_REJECTED:%',code0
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
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_F12_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
