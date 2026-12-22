-- F10 #6045. PRE_EKB_GATE via lf_write_pipeline_ekb_v1.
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
    "lote_origen": "F10-6045",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "BUENA_PRACTICA",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "source_context": "F10 · Decisión del dueño 21/12/2026 22:47 Lima · ingreso al Router",
    "pr": "#6484",
    "codigo": "PROFILE-ROUTER-TASK-SCOPE",
    "titulo": "Enviar al Router solo el pedido del perfil y su negocio",
    "patron": "PROFILE-ROUTER-TASK-SCOPE",
    "descripcion": "Dos encargos distintos recibieron la misma lista de coordinación. Ambos mandatos mencionaban UPLOAD_BATCH y SALY Carga Masiva. Coincidió la huella aunque los negocios y objetivos eran distintos.",
    "causa_raiz": "Se entregó la coordinación completa al campo literal de la tarea. La referencia de LF coincidió también en SALY.",
    "prevencion": "Separar antes de Stage 1 la tarea literal autorizada de cada perfil y negocio, con alcance, restricciones y fuentes. Mantener auditorías, cola de PR y seguimiento fuera del pedido. Si el alcance no se puede separar, resolverlo antes del alta. No reescribir recibos ni duplicar corridas abiertas.",
    "validacion": "Comparar pedido, negocio, objetivo, hash y relevo autorizados. Comprobar que el pedido de otro negocio no activa su referencia y que compartir huella por sí solo no justifica deprecar una ejecución.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045#issuecomment-7936133979",
    "evidencia": "#6466 LF EXEC-PROFILE-GATE2-5C2CF5C306575FDA62D5591D y #6469 SALY EXEC-PROFILE-GATE2-11999D14FC2E47DA85E235F6. Paso 40, mismo sha256:ee42db867fbc953c8b6ceea3ee47de2c4ce351d43b585772e3ffc226b9f6707b. Negocios distintos confirmados por handoff. No se atribuye PASS."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_f10_router_task_ekb_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;
 IF (SELECT count(*) FROM (VALUES ('EXEC-PROFILE-GATE2-5C2CF5C306575FDA62D5591D','LF','LF B2B_CARGAS UPLOAD_BATCH'),('EXEC-PROFILE-GATE2-11999D14FC2E47DA85E235F6','SALY','SALY Carga Masiva EMPRESAS CMO ONB RGL')) x(id,biz,hint)
 JOIN public.lf_operation_execution e ON e.execution_id=x.id
 JOIN public.lf_operation_execution_steps s ON s.execution_id=x.id AND s.step_id='input_validate'
 WHERE e.manifest->>'business'=x.biz AND e.manifest#>>'{router_profile_handoff,business}'=x.biz
 AND e.manifest#>>'{router_profile_handoff,scope,target_hint}'=x.hint
 AND e.manifest->>'input_sha256'='sha256:ee42db867fbc953c8b6ceea3ee47de2c4ce351d43b585772e3ffc226b9f6707b'
 AND encode(sha256(convert_to(s.evidence_payload#>>'{scope_authority_packet,authorized_requirements,0,statement}','UTF8')),'hex')='ee42db867fbc953c8b6ceea3ee47de2c4ce351d43b585772e3ffc226b9f6707b')<>2
 THEN RAISE EXCEPTION 'F10 reconcile both original task receipts before retry'; END IF;
 FOR item IN SELECT r FROM jsonb_array_elements(records) r LOOP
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