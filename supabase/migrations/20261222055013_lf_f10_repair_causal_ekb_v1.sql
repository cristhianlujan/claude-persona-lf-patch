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
    "categoria": "PROFILE_DELIVERABLE_CONTRACT",
    "severidad": "High",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "source_context": "F10 · Reparador · Incidentes resueltos · 22/12/2026",
    "pr": "#6547",
    "codigo": "PROFILE-REPAIR-CAUSAL-CHAIN-EMPTY",
    "titulo": "El dictamen de incidente resuelto pierde la historia causal acreditada",
    "patron": "PROFILE-REPAIR-CAUSAL-CHAIN-EMPTY",
    "descripcion": "El informe puede incluir obligaciones de cierre y a la vez omitir los nexos que explican la resolución. El validador local aceptaba la lista vacía.",
    "causa_raiz": "El mínimo de causal_chain dependía de si se proponía otra reparación. La medición estructural no incluía el contraejemplo operativo.",
    "prevencion": "Preservar los nexos respaldados y las obligaciones derivadas del incidente aunque ya se haya resuelto. Si falta evidencia, declarar el límite y pedir la fuente. No inventar recurrencias ni reabrir la intervención.",
    "validacion": "Contrastar un incidente resuelto sin nexos, el mismo con evidencia y una mutación sin obligaciones. Antes del cierre verificar la cobertura de todos los casos sobre la huella exacta.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6547",
    "evidencia": "LF 408130BC, RAW #6443. Medición 50980538006 sobre árbol c30fae84a48e. UPDATE_REQUIRED en resolved-incident-empty:expected_verdict. Los otros dos controles del lote cumplieron lo esperado. Sin declarar aceptación de producción."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_f10_repair_causal_ekb_v1$'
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