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
    "codigo": "HARNESS-PROFILE-ROOT-ADAPTER-001",
    "categoria": "CONTRATO",
    "titulo": "Separar propiedad del archivo, permiso del adaptador y autorización del padre",
    "descripcion": "Un perfil con ruta_esperada terminada en /SKILL.md fue tratado como carpeta. Tras corregir la raíz, la actualización de UX siguió bloqueada por el adaptador.",
    "causa_raiz": "Se exigía que el archivo fuera descendiente de sí mismo. Corregir ese predicado permite llegar al Router pero no otorga autorización al llamador. El adaptador UX es visible y su ejecución está deshabilitada.",
    "patron": "SKILL_TARGET_NOT_OWNED_BY_PROFILE / SKILL_ROUTER_UPDATE_NOT_AUTHORIZED",
    "prevencion": "Releer el activo y enviar el archivo exacto si está registrado. Ante rechazo de la skill revisar router_result.blocking_code además del estado exterior. Verificar autoridad del padre e hija previa antes de reintentar. Mantener la restricción del adaptador. Si el perfil solo permite lectura, devolver diagnóstico con el impedimento explícito.",
    "validacion": "Comparar cuerpo publicado, ruta del activo y resultado interno de ACT-0001. Comprobar que no nació hija y separar el cierre del diagnóstico del cierre de la ejecución afectada.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R2_NO_VE",
    "detectability": "PROCESS_DEPENDENT",
    "source_context": "Frente S · Reparador LF BDA17A90 · #6045",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6467",
    "pr": "#6467",
    "lote_origen": "HARNESS-S-ROOT",
    "evidencia": "#6450 76852a21 lector exacto y 10/10 contratos. #6467 20097444 modificación exacta del predecesor 4f9a362a. Run 50960114702 HTTP 409. Relectura ACT-0001 ROUTER_REDERIVED con PROFILE_UPDATE BLOCK_ADAPTER_RUNTIME_NOT_AUTHORIZED. ADAPTER-MARKETPLACE-LF-UX-20260531 NO_HABILITADO. Sin hija UX. EXEC-PROFILE-GATE2-BDA17A909E8DFF5E18442AAD sin autoridad de escritura. Evento 23389. #6491. Reanudación por #6485, dictamen BLOCK_PIPELINE y revisión #6492, run 50961523530 COMPLETED 11/11 en el mismo padre. Cierre del diagnóstico sin escritura ni cierre de UX."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_profile_root_adapter_ekb_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_ROOT_ADAPTER_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;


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
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_ROOT_ADAPTER_EKB_WRITER_REJECTED:%',code0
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
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_PROFILE_ROOT_ADAPTER_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
