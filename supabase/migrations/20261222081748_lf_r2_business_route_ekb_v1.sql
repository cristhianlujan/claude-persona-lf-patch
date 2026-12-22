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
    "codigo": "R2-BUSINESS-DOOR-TRANSPORT-T2",
    "categoria": "CONTRATO",
    "titulo": "Separar errores de transporte y errores de la puerta local",
    "descripcion": "T2 encontró cinco códigos muertos en el catálogo de negocio al habilitar las reglas por lote.",
    "causa_raiz": "El transporte público emitía códigos que se registraron también en dos esquemas cuyas funciones no los lanzan.",
    "patron": "R2_BUSINESS_DOOR_TRANSPORT_T2",
    "prevencion": "Resolver los errores propios de la puerta en el negocio de la fila. Mantener en plataforma los del transporte común.",
    "validacion": "Ejecutar la suite de contratos para cada negocio y conservar las comprobaciones T1 y T2.",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "R2 A · administración del Núcleo por negocio · #6588",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50983726202/job/157397679051",
    "pr": "#6588",
    "lote_origen": "HARNESS-R2-A",
    "evidencia": "Job 157397679051 detectó cinco códigos. El sucesor 157402258744 pasó 17/17 antes y después del rollback."
  },
  {
    "codigo": "R2-BATCH-LEGACY-ADMISSION",
    "categoria": "CONTRATO",
    "titulo": "Repetir la solicitud individual inválida después de instalar lotes",
    "descripcion": "El caso heredado R_P2_ALL_FAIL perdió fallos al adelantar el retorno de identidad inválida.",
    "causa_raiz": "La validación de la fila quedó después del retorno del sobre. Probar solo el éxito antiguo no detectó la regresión.",
    "patron": "R2_BATCH_LEGACY_ADMISSION",
    "prevencion": "Acumular fallos de forma y autoridad antes de efectos. Aislar los fallos de filas en solicitudes por lote.",
    "validacion": "Ejecutar el contrato individual antes y después de la migración y la prueba mixta con error inicial y alta posterior.",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "R2 A · administración del Núcleo por negocio · #6588",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50985140070/job/157402258744",
    "pr": "#6588",
    "lote_origen": "HARNESS-R2-A",
    "evidencia": "R2 legacy 12/12 tras la instalación, R2 14/14 y 224/224 rechazos trazables con pines obsoletos."
  },
  {
    "codigo": "NATIVE-REVIEWED-TRANSPORT-SUCCESSOR-PIN-MISMATCH-001",
    "classification": "RECURRENCE",
    "pr": "#6588",
    "lote_origen": "HARNESS-R2-A",
    "source_context": "R2 A · preadmisión del transporte de lotes",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50984485596",
    "evidencia": "R2 #6588 job 157400275151. El parser desplazó la traza. Fuente 749a261ff876ac45328e0ea646b6f129afefad44a83a5cb67a21396008848183 con parche aplicado, líneas 2180/2225. Se conservaron los pares anteriores. Recuperación 18/18 en job 157402258744."
  },
  {
    "codigo": "R2-BUSINESS-ROW-ATOMICITY",
    "categoria": "BUENA_PRACTICA",
    "titulo": "Agrupar el alta del catálogo con la propuesta de la primera regla",
    "descripcion": "Una propuesta inválida puede dejar altas parciales que impiden la recuperación de la fila siguiente.",
    "causa_raiz": "Una alta fuera de la subtransacción sobreviviría a un rechazo devuelto como dato por la puerta.",
    "patron": "R2_BUSINESS_ROW_ATOMICITY",
    "prevencion": "Mantener catálogo y propuesta en la misma subtransacción. Preservar los controles devueltos y emitir el recibo con negocio e índice.",
    "validacion": "Repetir el mismo catálogo tras un rechazo, comprobar la versión, reintentar el run y comparar recibos de dos negocios.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "R2 A · administración del Núcleo por negocio · #6588",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6588",
    "pr": "#6588",
    "lote_origen": "HARNESS-R2-A",
    "evidencia": "PG17 14/14 con módulo sintético y rollback. Readback de #6588 en main 0b2197240b17f32a5eb64d9941ab7f62bf5e6d98. Tres destinos estáticos y recibo por posición."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_r2_business_route_ekb_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_R2_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;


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
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_R2_EKB_WRITER_REJECTED:%',code0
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
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_R2_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
