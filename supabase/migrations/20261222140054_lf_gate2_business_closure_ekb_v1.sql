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
    "codigo": "PROFILE-GATE2-REQUEST-BUSINESS-001",
    "categoria": "PROFILE_RUNTIME_GOVERNANCE",
    "titulo": "GATE2 debe conservar el negocio del pedido al compartir perfiles",
    "descripcion": "Dos solicitudes de publicidad SALY llegaron a admisión con negocio LF. El contexto no se pudo resolver para el negocio sellado.",
    "causa_raiz": "En #6427 y #6428 Stage 1 declaró LF. El lector de la vía por frase y el caller exigían LF. El relevo y el inicio conservaron ese valor. El perfil no determina el negocio.",
    "prevencion": "Resolver el negocio desde el pedido y su objetivo en Stage 1, antes de elegir perfil. Validar el catálogo y canal vigentes. Si hay ambigüedad, aclarar el ámbito antes de admitir. Mantener separados los contextos. No cambiar pines ni sellos históricos.",
    "validacion": "Verificar por pedido que Stage 1, Gate 2, handoff, ejecución y fuentes coincidan. Probar el mismo perfil con dos negocios, recibos independientes y 11/11. Ante sello inmutable incorrecto, usar sucesora y disposición gobernada. Comprobar attempts_used antes de afirmar agotamiento.",
    "severidad": "High",
    "lifecycle_phase": "execution",
    "consumer_role": [
      "Router",
      "Profile Executor",
      "Governance"
    ],
    "root_cause_family": "R2_NO_VE",
    "detectability": "LOUD_LATE",
    "source_context": "Cierre de los dos pedidos afectados UX y UI. Segunda observación del mismo defecto. Prueba cruzada LF/SALY.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045#issuecomment-7939556318",
    "pr": "#6597",
    "lote_origen": "HARNESS-GATE2",
    "evidencia": "Cierre verificado en Supabase. Evidence Lineage LF 91BDE629 evento 23402 y SALY 693B463C evento 23404 completaron 11/11 con fuentes separadas, sin certificar linaje externo. UX 95D22441 → 0C03BB3B evento 23300 (#6592 y #6597) y UI 5B41B391 → 54F6585E evento 23302 (#6458). Ambas sucesoras SALY COMPLETED 11/11. Disposición conservando historial. #6524 separa mantenimiento de adaptadores. #6573 y #6593 completan el vínculo y la identidad UX. Verificar también el descriptor antes del cierre del mantenimiento."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_gate2_business_closure_ekb_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_GATE2_BUSINESS_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;


 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   code0:=item->>'codigo';
   expected:='RECURRENCE';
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
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_GATE2_BUSINESS_EKB_WRITER_REJECTED:%',code0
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
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_GATE2_BUSINESS_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
