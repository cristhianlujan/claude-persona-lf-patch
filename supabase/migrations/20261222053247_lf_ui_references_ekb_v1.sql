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
    "codigo": "UI-FOCUSED-COLLECTIONS-001",
    "categoria": "CONTRATO",
    "titulo": "La decisión visual perdió componentes y estados",
    "descripcion": "El estilo descriptivo de Home v2 pasó el contrato histórico sin una especificación estructurada.",
    "causa_raiz": "El esquema focalizado anterior admitía prosa sin las colecciones de entrega.",
    "patron": "UI_FOCUSED_COLLECTIONS_001",
    "prevencion": "Aplicar el mismo contrato de #6448 en los dos modos con entregable. Mantener NEEDS_INPUT cuando falte autoridad.",
    "validacion": "Contrastar cada componente con sus estados y cada estado con su componente antes del juicio.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "F10 UI Architect. Evidencia de ejecución sin promoción ni cambio de comportamiento.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6535",
    "pr": "#6448",
    "lote_origen": "HARNESS-UI-REFERENCIAS",
    "evidencia": "810DD3F1 y 54F6585E sin colecciones en paso 50. 832249B2 fue retorno por insumos, no especificación."
  },
  {
    "codigo": "UI-PENDING-TRANSPORT-001",
    "categoria": "OPERACION",
    "titulo": "Cancelación de selección antes de iniciar el trabajo",
    "descripcion": "La continuación LF perdió el turno pendiente de Actions.",
    "causa_raiz": "El transporte terminó cancelled sin jobs ni avance del paso 30.",
    "patron": "UI_PENDING_TRANSPORT_001",
    "prevencion": "Comprobar el ledger y la cola antes de reemitir el mismo contrato sobre el mismo ID.",
    "validacion": "Verificar paso 40 sin duplicar BEGIN.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "F10 UI Architect. Evidencia de ejecución sin promoción ni cambio de comportamiento.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6564",
    "pr": "#6448",
    "lote_origen": "HARNESS-UI-REFERENCIAS",
    "evidencia": "#6555 R50979207489, #6558 R50979448826 y #6561 R50979744510 cancelled sin avance del paso 30 en 54B2E3FF. Recuperado por #6564 R50979871309."
  },
  {
    "codigo": "UI-REFERENCE-BUSINESS-001",
    "categoria": "BUENA_PRACTICA",
    "titulo": "Cotejar las colecciones con las fuentes del negocio",
    "descripcion": "Una estructura válida por sí sola no acredita el contenido pedido.",
    "causa_raiz": "La cobertura depende de los textos, acciones y restricciones de cada fuente.",
    "patron": "UI_REFERENCE_BUSINESS_001",
    "prevencion": "Resolver con la referencia del negocio del pedido. Vincular estados por component_id y conservar los límites de la fuente.",
    "validacion": "Contrastar correo y respuesta uniforme de LF y los cuatro accesos y cuatro destinos de SALY antes del dictamen.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "F10 UI Architect. Evidencia de ejecución sin promoción ni cambio de comportamiento.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6557",
    "pr": "#6448",
    "lote_origen": "HARNESS-UI-REFERENCIAS",
    "evidencia": "LF 54B2E3FF R50980330380 4 componentes, 13 estados. SALY 5E34C91F R50979821871 17 componentes, 17 estados. Ambos 11/11 COMPLETED, PASS_REVIEWED_CURRENT_CONTEXT y recibo READY."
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
    "source_context": "F10 UI Architect. Evidencia de ejecución sin promoción ni cambio de comportamiento.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6560",
    "pr": "#6448",
    "lote_origen": "HARNESS-UI-REFERENCIAS",
    "evidencia": "R50979698019 PROFILE_SEMANTIC_ROUTER_ONLY_APPLICABILITY_INVALID en 5E34C91F. Corrección #6563."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_ui_references_ekb_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_UI_REFERENCES_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;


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
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_UI_REFERENCES_EKB_WRITER_REJECTED:%',code0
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
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_UI_REFERENCES_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
