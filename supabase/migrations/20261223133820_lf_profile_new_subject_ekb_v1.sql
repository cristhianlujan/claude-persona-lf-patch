-- E/T03 #6996 y N/T04 #7081. PRE_EKB_GATE via lf_write_pipeline_ekb_v1.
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
    "lote_origen": "E-T03-6996",
    "root_cause_family": "R5_EROSION_PROCESO",
    "severidad": "High",
    "detectability": "PROCESS_DEPENDENT",
    "source_context": "E/T03 · contexto del negocio y módulos · 23/12/2026",
    "categoria": "PROFILE_EXECUTION",
    "lifecycle_phase": "VALIDATION",
    "pr": "#6996",
    "codigo": "PROFILE-SUBJECT-MUST-EXIST-BLOCKS-DEFINITION",
    "patron": "PROFILE-SUBJECT-MUST-EXIST-BLOCKS-DEFINITION",
    "titulo": "Exigir que el objeto exista impide definirlo",
    "descripcion": "El paso context_admission rechazó con BLOCK_SALY_MODULE_SCOPE a Producto cuando el pedido era definir módulos todavía inexistentes.",
    "causa_raiz": "La admisión trataba el objeto por definir como un error de alcance: buscaba un módulo ya construido y no separaba existir de estar pendiente de definir.",
    "prevencion": "Admitir un objeto nuevo o un conjunto como sujeto por definir, entregar el conocimiento del negocio y lo que falta, y mantener separadas la admisión para analizar y la autorización para escribir. No equiparar inventarios ni inventar faltantes.",
    "validacion": "Un pedido sobre un objeto inexistente debe llegar a execute_profile con el objeto marcado por definir y sin autoridad de escritura. Reanudar la misma ejecución y conservar los recibos de bloqueo.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6996",
    "evidencia": "EXEC-PROFILE-GATE2-4A89E9F97FDB5506D726A40B reanudada y cerrada 11/11; recibos 1611 y 1612 conservados. Diseño revisado en EXEC-PROFILE-GATE2-7872540300441D8624B0E965."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "E-T03-6996",
    "root_cause_family": "R5_EROSION_PROCESO",
    "severidad": "High",
    "detectability": "PROCESS_DEPENDENT",
    "source_context": "E/T03 · contexto del negocio y módulos · 23/12/2026",
    "categoria": "CONTRACT_GOVERNANCE",
    "lifecycle_phase": "VALIDATION",
    "pr": "#7081",
    "codigo": "NUCLEO-CATALOGED-ERROR-NEVER-RAISED",
    "patron": "NUCLEO-CATALOGED-ERROR-NEVER-RAISED",
    "titulo": "Error catalogado en el Núcleo que ninguna función emite",
    "descripcion": "El autotest T2 rechazó códigos nuevos del catálogo de errores porque las funciones los devolvían en un JSON y nunca los emitían como error.",
    "causa_raiz": "La función nueva mezcló dos contratos: reporte JSON y catálogo de errores. El catálogo exige que cada código lo emita una función del esquema.",
    "prevencion": "Emitir RAISE EXCEPTION con el código catalogado y poner el reporte completo de fallos en DETAIL. La puerta gobernada captura el DETAIL y lo devuelve por fila, así no se pierde ningún FAIL.",
    "validacion": "Correr el autotest del Núcleo en las instancias afectadas y comprobar que un rechazo devuelve todos los fallos juntos con su acción.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/7081",
    "evidencia": "PR #7081: autotests del Núcleo 17/17 y paridad entre instancias 5/5 en PG17 local."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_profile_new_subject_ekb_v1$'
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