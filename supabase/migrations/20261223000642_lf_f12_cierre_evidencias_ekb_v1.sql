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
    "codigo": "HARNESS-F12-D06-CATALOG-001",
    "categoria": "CONTRATO",
    "titulo": "Separar juicio de catálogo y aplicación D06",
    "descripcion": "Los juicios de reglas y el cierre 11/11 del flujo podían confundirse con un veredicto normativo de ejecución.",
    "causa_raiz": "Se mezclaron dos poblaciones de evidencia con unidades de conteo distintas.",
    "patron": "F12_D06_CATALOG",
    "prevencion": "Consultar normative_status de las transiciones y conservar por separado el enlace de juicio y evaluación del catálogo.",
    "validacion": "Comprobar la ocurrencia con PASS o BLOCK calculado y vinculado a su regla, versión y prueba.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R2_NO_VE",
    "detectability": "PROCESS_DEPENDENT",
    "source_context": "Frente 12 · #6719 · verificación por alcance",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6719#issuecomment-7956874764",
    "pr": "#6719",
    "lote_origen": "HARNESS-F12-CONSOLIDACION",
    "evidencia": "Corte #6719, 741 reglas vigentes con evaluación y 1159/1159 recibos NOT_EVALUATED. El primer conteo no cierra D06."
  },
  {
    "codigo": "HARNESS-REPAIR-CHANGESET-RECLASSIFY-001",
    "categoria": "CI",
    "titulo": "Aplicabilidad incompleta de PASE",
    "descripcion": "Se incluyó docx_index.sql en un cambio de documentación sin el manifiesto correspondiente.",
    "causa_raiz": "Se consideró solo el consumidor y no el alcance de la consulta ejecutable.",
    "patron": "FAIL_CI_PLAN_APPLICABILITY_UNRESOLVED:CLASSIFICATION_REQUIRED",
    "prevencion": "Declarar el archivo de consulta en el manifiesto de prueba antes de repetir PASE.",
    "validacion": "Verificar la clasificación y la reversión en el nuevo HEAD.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "PROCESS_DEPENDENT",
    "source_context": "Frente 12 · #6745 · verificación por alcance",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/51098141493/job/157785733795",
    "pr": "#6745",
    "lote_origen": "HARNESS-F12-CONSOLIDACION",
    "evidencia": "DOCX #6745, 64e66ea9 rechazado por CLASSIFICATION_REQUIRED. 43505943 pasó el job 157786826087 con F12_DOCX_PG17 4/4 y rollback idéntico.",
    "classification": "RECURRENCE"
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
    "source_context": "Frente 12 · #6747 · verificación por alcance",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/51098592376/job/157787382620",
    "pr": "#6747",
    "lote_origen": "HARNESS-F12-CONSOLIDACION",
    "evidencia": "INV #6747, 99d16a83. Un total incorrecto y una identidad repetida devuelven ambos dominios en tres colecciones. F12_PAGES_PG17 collections=3 failures=2 rollback=identical.",
    "classification": "RECURRENCE"
  },
  {
    "codigo": "HARNESS-F12-PG17-IMPORT-001",
    "categoria": "CONTRATO",
    "titulo": "Aislar importaciones condicionales en ensayos PG17",
    "descripcion": "El ensayo de origen y delta falló al leer JSON antes de una importación local posterior.",
    "causa_raiz": "Un import local de otra ruta ocultaba el nombre de módulo para el resto de la función.",
    "patron": "F12_PG17_IMPORT",
    "prevencion": "Revisar las asignaciones locales de toda la función. Mantener un alias explícito para la rama aislada.",
    "validacion": "Ejecutar PASE sobre el delta que selecciona esta rama y comprobar los casos independientes y la reversión.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R2_NO_VE",
    "detectability": "PROCESS_DEPENDENT",
    "source_context": "Frente 12 · #6753 · verificación por alcance",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/51099064222/job/157789025186",
    "pr": "#6753",
    "lote_origen": "HARNESS-F12-CONSOLIDACION",
    "evidencia": "INV #6753, NameError en 6078b6f5. En f4abcee8 el job 157789927675 acredita F12_PASE_DELTA_PG17 failures=2 isolated=2 rollback=identical."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_f12_cierre_evidencias_ekb_v1$'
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
