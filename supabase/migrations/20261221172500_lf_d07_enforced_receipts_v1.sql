-- D07: consume sealed ENFORCED receipts alongside A3 without changing D06.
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
    "lote_origen": "HARNESS-GATE2-D07",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "source_context": "Harness · GATE2 y recuperación del mismo paso · #6045",
    "pr": "#6322",
    "codigo": "HARNESS-GATE2-RPC-001",
    "titulo": "BEGIN GATE2 omitía el digest del transporte",
    "patron": "NORMATIVE_OCCURRENCE_AUTHORITY_MISSING",
    "descripcion": "El primer paso carecía de run y digest en transport, aunque el manifiesto conservaba la identidad.",
    "causa_raiz": "La llamada BEGIN usaba fetch directo fuera del transporte de continuación.",
    "prevencion": "Compartir el transporte de servicio verificado y calcular SHA-256 del cuerpo UTF-8 enviado.",
    "validacion": "Comparar encabezados en una identidad válida y cinco identidades inválidas. Releer una ocurrencia nueva después de publicar.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6322",
    "evidencia": "Recibo 352 sin transporte. Prueba local gate2_oidc_rpc_test.mjs 6/6. Sin acreditación productiva."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-GATE2-D07",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "source_context": "Harness · GATE2 y recuperación del mismo paso · #6045",
    "pr": "#6130",
    "codigo": "HARNESS-D07-ENFORCED-001",
    "titulo": "D07 filtraba únicamente observaciones en sombra",
    "patron": "D07_RECORDED_MODE_MISMATCH",
    "descripcion": "La lectura de origen y la de última secuencia excluían recibos aplicados.",
    "causa_raiz": "A3 se calificó para SHADOW sin una segunda modalidad del registrador.",
    "prevencion": "Validar modo y aplicación juntos y comprobar la última secuencia de ambos modos antes de ofrecer una orden.",
    "validacion": "Verificar OFFERED con plazo y acción para un bloqueo durable y rechazo de modos incompatibles, alteración, paso ajeno y recibo anterior.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6130",
    "evidencia": "PG17.6 aislado. Ocho casos con la definición A3, dobles de dependencias y rollback. No acredita una orden real."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_d07_enforced_receipts_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;


 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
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
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_WRITER_REJECTED:%',code0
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
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
DO $patch$
DECLARE
 f regprocedure := 'public.lf_d07_recorded_step_recovery_v1(text,text,text,text,text)'::regprocedure;
 src text; ddl text;
 old_mode text := $old$r.decision_material#>>'{recorder_observation,mode}'='SHADOW'$old$;
 old_pair text := old_mode || $old$
  AND r.decision_material#>'{recorder_observation,applied}'='false'::jsonb$old$;
 new_pair text := $new$( (r.decision_material#>>'{recorder_observation,mode}'='SHADOW'
       AND r.decision_material#>'{recorder_observation,applied}'='false'::jsonb)
    OR (r.decision_material#>>'{recorder_observation,mode}'='ENFORCED'
       AND r.decision_material#>'{recorder_observation,applied}'='true'::jsonb
       AND r.decision_material->>'execution_id'=r.execution_id
       AND r.decision_material->>'step_id'=r.step_id
       AND r.decision_material->>'event'=r.event
       AND r.decision_material->>'decision'=r.decision
       AND r.decision_material->>'operation_code'=e.operation_code
       AND r.decision_material->>'schema_version'='LF_EXECUTION_TRANSITION_DECISION_V1'))$new$;
BEGIN
 SELECT prosrc,pg_get_functiondef(oid) INTO STRICT src,ddl FROM pg_proc WHERE oid=f;
 IF encode(sha256(convert_to(src,'UTF8')),'hex') <> 'ca00b4d0a9947fd200eb15d621952cbc698fdec2e133f543994877bf99b82dd4'
 OR position(old_pair in src)=0 OR cardinality(string_to_array(src,old_mode))<>3 THEN
 RAISE EXCEPTION 'D07_SOURCE_DRIFT' USING HINT='Rebase against the current recorder recovery definition and repeat PG17.';
 END IF;
 ddl:=replace(ddl,old_pair,'__D07_PAIR__');
 ddl:=replace(ddl,old_mode,$latest$r.decision_material#>>'{recorder_observation,mode}' IN ('SHADOW','ENFORCED')$latest$);
 EXECUTE replace(ddl,'__D07_PAIR__',new_pair);
END $patch$;
COMMIT;