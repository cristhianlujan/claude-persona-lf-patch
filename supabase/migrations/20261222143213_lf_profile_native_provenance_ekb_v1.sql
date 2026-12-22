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
    "codigo": "PROFILE-NATIVE-PROVENANCE-001",
    "categoria": "PROFILE_RUNTIME_GOVERNANCE",
    "titulo": "La procedencia del RAW de perfil requiere distinguir entrega y generación",
    "descripcion": "En Login el RAW coincide entre el pedido, el archivo del puente y el paso 50, pero el artefacto de validación declara provider_attested=false.",
    "causa_raiz": "El OIDC del transporte acredita el job receptor. Los bytes del archivo y su representación JSONB tienen huellas distintas. Ninguno identifica por sí mismo al modelo que produjo la respuesta.",
    "prevencion": "Conservar la cadena del ZIP al manifiesto, binding y salida. Exigir recibo auténtico del proveedor vinculado al RAW y a la ejecución para atribuir autoría. Mantener el límite de GOV-037 si falta.",
    "validacion": "Contrastar digest del ZIP, bytes del RAW y binding del validador. Comparar como JSON con el paso 50. Verificar los recibos y distinguir provider_attested de la conclusión del workflow.",
    "severidad": "High",
    "lifecycle_phase": "execution",
    "consumer_role": [
      "Router",
      "Profile Executor",
      "Governance"
    ],
    "root_cause_family": "R2_NO_VE",
    "detectability": "LOUD_LATE",
    "source_context": "Harness #6045 · Login B2B · #6483 y #6496",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6617",
    "pr": "#6617",
    "lote_origen": "HARNESS-GATE2",
    "evidencia": "EXEC-PROFILE-GATE2-7FB689D2E5DFD83B352253B5 run 50960401099 artefacto 17504519595 RAW 9fca46366d0785c75bd6cc8993be755bf32086e41c15b9de3ebb2d85eb01481c recibos 759 y 760 ALLOW_WITH_UNDETERMINED. Sin atestación del proveedor."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_profile_native_provenance_ekb_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_NATIVE_PROVENANCE_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;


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
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_NATIVE_PROVENANCE_EKB_WRITER_REJECTED:%',code0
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
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_PROFILE_NATIVE_PROVENANCE_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
