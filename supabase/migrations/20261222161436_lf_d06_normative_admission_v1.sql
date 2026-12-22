BEGIN;
SET LOCAL search_path TO public,pg_catalog;
DO $guard$
BEGIN
 IF encode(sha256(convert_to(pg_get_functiondef('public.lf_write_pipeline_ekb_v1(text,jsonb,text)'::regprocedure),'UTF8')),'hex')
 IS DISTINCT FROM 'ab007064d530ff88479add10411e8404c0de7107423bcc07f7db9251fef97b2a' THEN RAISE EXCEPTION 'Review current EKB writer and rebase before applying'; END IF;
END $guard$;
-- D06. Only first admission, after reference capture and before the immutable pins.
DO $admission$
DECLARE
 f regprocedure:='public.lf_execution_admit_v1(text,jsonb)'::regprocedure;
 original text; body0 text; patched text;
 marker constant text:=' INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage) VALUES';
 addition constant text:=$insert$
 -- R1. Authority comes from the active contract and the two dispatch receipts.
 IF NOT adopted AND normative_snapshot->>'state'='CAPTURED_REFERENCES' THEN
  DECLARE
   lc jsonb; cap text; orch text; plan0 text; ledger text;
   child text; kind0 text; sha0 text; receipt0 uuid; result0 jsonb;
   bindings jsonb:='{}'::jsonb;
  BEGIN
   SELECT CASE WHEN count(*)=1 THEN jsonb_agg(c.allowed->'lifecycle')->0 END INTO lc
   FROM public.lf_operation_contracts c
   WHERE c.operation_code=e.operation_code AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
     AND c.contract_sha ~ '^[0-9a-f]{64}$' AND jsonb_typeof(c.allowed->'lifecycle')='object';
   cap:=nullif(btrim(lc#>>'{normative_binding,producer_capability}'),'');
   IF cap IS NOT NULL AND cap<>'EVIDENCE_LEDGER' AND lc->>'domain'='plataforma'
    AND EXISTS(SELECT 1 FROM jsonb_array_elements(lc->'events') ev
      WHERE jsonb_typeof(ev->'normative_outputs')='array' AND ev->'normative_outputs'<>'[]'::jsonb
      AND (normative_snapshot->'scopes') ? private.lf_step_stage_v1(e.operation_code,ev->>'step_id')
      AND cs->>(ev->>'step_id')=ev->>'step_contract_sha256'
      AND ev->>'producer_definition_sha256' ~ '^[0-9a-f]{64}$'
      AND ev->>'event_contract_sha256' ~ '^[0-9a-f]{64}$'
      AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(ev->'normative_outputs')='array'
        THEN ev->'normative_outputs' ELSE '[]'::jsonb END) o
        WHERE nullif(btrim(o->>'output_code'),'') IS NULL OR jsonb_typeof(o->'fact_resolver_refs') IS DISTINCT FROM 'object'
          OR o->'fact_resolver_refs'='{}'::jsonb OR NOT EXISTS (SELECT 1 FROM private.lf_evidence_resolver_registry_v1 ar
            WHERE ar.active AND ar.trust_level='TRUSTED_PROVIDER_BOUND' AND ar.resolver_id=o->>'resolver_id')))
   THEN
    orch:=e.manifest->>'orchestrator_execution_id';
    plan0:=e.manifest->>'plan_digest';
    IF e.status IS DISTINCT FROM 'IN_PROGRESS' OR e.manifest->>'capability_code' IS DISTINCT FROM cap
       OR nullif(btrim(orch),'') IS NULL OR orch=p_execution_id OR coalesce(plan0,'') !~ '^[0-9a-f]{64}$' THEN
     RAISE EXCEPTION 'D06_PRODUCER_CONTEXT_MISSING' USING HINT='Reserve the producer with its authorized orchestrator, capability and plan before admission.';
    END IF;
    SELECT CASE WHEN count(*)=1 THEN min(d.consumer_execution_id) END INTO ledger
    FROM private.lf_orchestrator_dispatch_receipts_v1 d
    WHERE d.orchestrator_execution_id=orch AND d.plan_digest=plan0
     AND d.capability_code='EVIDENCE_LEDGER' AND d.dispatch_scope->>'producer_execution_id'=p_execution_id AND d.dispatch_scope->>'producer_capability_code'=cap;
    IF ledger IS NULL OR ledger IN (p_execution_id,orch) THEN
     RAISE EXCEPTION 'D06_LEDGER_ACTOR_UNRESOLVED' USING HINT='Dispatch one separate EVIDENCE_LEDGER actor for this producer and plan.';
    END IF;
    -- R2. Both bindings and all pins share one transaction. No direct ledger writes.
    FOREACH child IN ARRAY ARRAY[p_execution_id,ledger] LOOP
     kind0:=CASE WHEN child=ledger THEN 'EVIDENCE_LEDGER' ELSE cap END;
     SELECT CASE WHEN count(*)=1 THEN min(d.receipt_id::text)::uuid END INTO receipt0
     FROM private.lf_orchestrator_dispatch_receipts_v1 d
     WHERE d.orchestrator_execution_id=orch AND d.plan_digest=plan0 AND d.consumer_execution_id=child
      AND d.capability_code=kind0 AND d.dispatch_scope->>'producer_execution_id'=p_execution_id AND d.dispatch_scope->>'producer_capability_code'=cap;
     SELECT c.manifest_sha256 INTO sha0 FROM public.lf_capability_current c WHERE c.capability_code=kind0 FOR SHARE;
     IF receipt0 IS NULL OR sha0 IS NULL THEN
      RAISE EXCEPTION 'D06_DISPATCH_UNRESOLVED:%',kind0 USING HINT='Reconcile the unique scoped receipt and the current capability.';
     END IF;
     result0:=public.fn_lf_capability_bind_from_orchestrator_v1(child,kind0,sha0,plan0,receipt0,child);
     IF result0->'ready' IS DISTINCT FROM 'true'::jsonb OR NOT EXISTS(
       SELECT 1 FROM public.lf_capability_binding b JOIN public.lf_capability_current c
         ON c.capability_code=b.capability_code AND c.version=b.bound_version AND c.manifest_sha256=b.bound_manifest_sha256
       WHERE b.execution_id=child AND b.capability_code=kind0 AND b.binding_state IN ('BOUND','PINNED')
        AND c.manifest_sha256=sha0) THEN
      RAISE EXCEPTION 'D06_BINDING_UNVERIFIED:%',kind0 USING HINT='Reconcile the guarded dispatch and binding before retrying admission.';
     END IF;
     bindings:=bindings||jsonb_build_object(kind0,jsonb_build_object('execution_id',child,'dispatch_receipt_id',receipt0,'manifest_sha256',sha0));
    END LOOP;
    -- R3. Bind the readback to this new snapshot before computing its digest.
    normative_snapshot:=normative_snapshot||jsonb_build_object('normative_binding',
      jsonb_build_object('orchestrator_execution_id',orch,'plan_digest',plan0,'bindings',bindings));
   END IF;
  END;
 END IF;
$insert$;
BEGIN
 SELECT prosrc,pg_get_functiondef(oid) INTO STRICT body0,original FROM pg_proc WHERE oid=f;
 IF encode(sha256(convert_to(body0,'UTF8')),'hex') IS DISTINCT FROM '10eeabeab20e30a368835de062ddba1538a796fd68c3c2ec5afbf00a02442133'
 OR array_length(string_to_array(body0,marker),1)<>2 THEN
  RAISE EXCEPTION 'D06_ADMISSION_PREIMAGE_CHANGED' USING HINT='Rebase the admission change against the deployed body and preserve every branch.';
 END IF;
 patched:=replace(body0,marker,addition||marker);
 EXECUTE replace(original,body0,patched);
 IF (SELECT prosrc FROM pg_proc WHERE oid=f) IS DISTINCT FROM patched THEN
  RAISE EXCEPTION 'D06_ADMISSION_READBACK_FAILED' USING HINT='Compare pg_proc.prosrc with the proposed insertion before retry.';
 END IF;
END $admission$;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text; expected text;
 records jsonb := $lessons$[
  {
    "codigo": "D06-LEDGER-CROSSBIND-001",
    "categoria": "CONTRATO",
    "titulo": "Vincular productor y ledger al mismo plan antes de calcular D06",
    "descripcion": "En 60 ejecuciones de perfil faltaban orquestador, plan y capacidad. No había evidencia normativa anclada para sus 568 observaciones.",
    "causa_raiz": "El registrador observaba ENTER o RETRY sin una preparación sellada. El guard del ledger exige un productor y un actor EVIDENCE_LEDGER distintos bajo el mismo plan y orquestador.",
    "patron": "D06_LEDGER_CROSSBIND_001",
    "prevencion": "En admisiones nuevas comprobar contrato, productores, momentos y despachos. Usar el binding vigente de cada capacidad y preservar el guard. Distinguir el cálculo por regla del veredicto global.",
    "validacion": "Releer plan, despacho, binding, ocurrencia y material VERIFIED. Rechazar un plan cruzado y comprobar que reanudar no reescribe pines.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "D06, Supabase de solo lectura, corte del 22 de diciembre de 2026. Diagnóstico sobre los recibos hasta seq 1151.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045",
    "pr": "#6045",
    "lote_origen": "D06-NORMATIVE-ADMISSION",
    "evidencia": "EXEC-PROFILE-GATE2-95E7FBB3C90EA175AB312843, seq 1148, OBSERVED. En la cohorte 0/60 con plan_digest, 0/60 con orchestrator_execution_id y 0/60 con capability_code. fn_lf_evidence_ledger_guard_v1 exige coincidencia de los tres."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_d06_normative_admission_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D06_NORMATIVE_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;


 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   code0:=item->>'codigo';
   item:=item||jsonb_build_object('pr','#'||(SELECT manifest->>'pr' FROM public.lf_operation_execution WHERE execution_id=tr));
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
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D06_NORMATIVE_EKB_WRITER_REJECTED:%',code0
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
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D06_NORMATIVE_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
