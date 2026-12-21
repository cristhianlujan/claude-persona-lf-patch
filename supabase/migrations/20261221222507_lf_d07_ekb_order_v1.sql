-- D07: retain the verified CI diagnosis, bind current EKB guidance to the owner order.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_d07_ekb_order_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'D07_EKB_TRAIN_AUTHORITY_REQUIRED' USING HINT='Recover the exact authorized Train execution.'; END IF;
END $authority$;
DO $preimage$
BEGIN
 IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid=
 'private.lf_d07_ci_owner_order_v1(text,text,jsonb,jsonb,timestamptz)'::regprocedure)
 IS DISTINCT FROM '3952c0372c478723201480075311b12b1df846e17a2b517dc6571955e8b8f32e'
 THEN RAISE EXCEPTION 'D07_EKB_PREDECESSOR_DRIFT' USING HINT='Reconcile the live owner order and requalify before Train.'; END IF;
 IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid=
 'private.lf_d07_recorded_step_append_v1(private.lf_execution_transition_receipts_v1,jsonb)'::regprocedure)
 IS DISTINCT FROM 'bd9cd500e8950252da243225efe74de192ae0d471f307144d57cef1d00d5375f'
 THEN RAISE EXCEPTION 'D07_EKB_PREDECESSOR_DRIFT' USING HINT='Reconcile the live D07 receipt projection and requalify before Train.'; END IF;
END $preimage$;
-- Shared projection for both D07 orders. Only data from the current catalogue,
-- never an executable command or a replacement for the existing judgment.
CREATE FUNCTION private.lf_d07_ekb_recipe_v1(codes0 jsonb,family0 text,from_sha text)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog' AS $recipe$
DECLARE ekb0 jsonb; hit jsonb; plan0 jsonb;
BEGIN
    SELECT coalesce(jsonb_agg(jsonb_build_object('code',k.codigo,'source_ref',k.source_ref,
       'basis',CASE WHEN (codes0 ? k.codigo) OR (codes0 ? replace(k.codigo,'-','_')) OR (codes0 ? k.patron) THEN 'CODE_OR_PATTERN' ELSE 'FAMILY' END,
       'knowledge_sha256',private.lf_sha256_jsonb_v1(jsonb_build_object('code',k.codigo,'pattern',k.patron,'family',k.root_cause_family,
         'cause',k.causa_raiz,'prevention',k.prevencion,'validation',k.validacion,'source_ref',k.source_ref)),
       'applicability','REQUIRES_CURRENT_JUDGMENT') ||
       CASE WHEN ((codes0 ? k.codigo) OR (codes0 ? replace(k.codigo,'-','_')) OR (codes0 ? k.patron))
          AND nullif(btrim(k.prevencion),'') IS NOT NULL AND nullif(btrim(k.validacion),'') IS NOT NULL
         THEN jsonb_build_object('pattern',k.patron,'prevention',k.prevencion,'validation',k.validacion)
         ELSE '{}'::jsonb END ORDER BY k.codigo),'[]'::jsonb) INTO ekb0
     FROM public.lf_error_knowledge k WHERE upper(k.estado) IN ('ACTIVE','ACTIVO','OPEN','ABIERTO')
      AND nullif(btrim(k.source_ref),'') IS NOT NULL AND ((codes0 ? k.codigo) OR (codes0 ? replace(k.codigo,'-','_'))
      OR (codes0 ? k.patron) OR k.root_cause_family=family0);

 SELECT x INTO hit FROM jsonb_array_elements(ekb0) x WHERE x ? 'prevention'
 AND (SELECT count(*) FROM jsonb_array_elements(ekb0) y WHERE y->>'basis'='CODE_OR_PATTERN')=1;
 IF hit IS NOT NULL AND from_sha IS NOT NULL THEN
   plan0:=jsonb_build_object('code',hit->>'code','knowledge_sha256',hit->>'knowledge_sha256',
     'from_sha',from_sha,'prevention',hit->>'prevention','validation',hit->>'validation',
     'instruction',format('EKB [%s] · %s Verificar según la evidencia vigente del caso: %s',
                           hit->>'code',hit->>'prevention',hit->>'validation'));
   plan0:=plan0||jsonb_build_object('delta_ref','sha256:'||private.lf_sha256_jsonb_v1(plan0));
 END IF;
 RETURN jsonb_build_object('status',CASE WHEN jsonb_array_length(ekb0)>0 THEN 'MATCHES' ELSE 'NO_MATCH' END,
   'results',ekb0,'effect_authority',false)||
   CASE WHEN plan0 IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('repair',plan0) END;
END $recipe$;
REVOKE ALL ON FUNCTION private.lf_d07_ekb_recipe_v1(jsonb,text,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION private.lf_d07_recorded_step_append_v1(p_source private.lf_execution_transition_receipts_v1,p_order jsonb)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO 'pg_catalog' AS $function$
DECLARE m jsonb; h text; before0 text; ekb0 jsonb; recipe0 jsonb;
BEGIN
 -- Bind the actual recorded payload before sealing. A direct claim may
 -- dispatch the original local order without re-reading the OFFERED row.
 IF p_order->>'state' IN ('OFFERED','DISPATCHED') THEN
   -- An offer can outlive the recipe. Rebuild from the base action at claim.
   IF p_order#>>'{ekb,base_action}' IS NOT NULL THEN
     p_order:=(p_order - 'ekb')||jsonb_build_object('action',p_order#>>'{ekb,base_action}');
   END IF;
   SELECT private.lf_sha256_jsonb_v1(s.evidence_payload) INTO before0
   FROM public.lf_operation_execution_steps s
   WHERE s.execution_id=p_source.execution_id AND s.step_id=p_source.step_id;
   ekb0:=private.lf_d07_ekb_recipe_v1(jsonb_build_array(p_order->>'recorded_error'),NULL,before0);
   recipe0:=ekb0->'repair';
   IF recipe0 IS NOT NULL THEN
     p_order:=p_order||jsonb_build_object('ekb',ekb0||jsonb_build_object('base_action',p_order->>'action'),'action',
       concat(p_order->>'action',' ',recipe0->>'instruction'));
   END IF;
 ELSIF p_order->>'state'='STEP_REVALIDATED' AND p_order#>>'{ekb,repair,from_sha}'<>p_order->>'revalidated_evidence_sha256' THEN
   recipe0:=p_order#>'{ekb,repair}';
   p_order:=p_order||jsonb_build_object('ekb_used',recipe0||jsonb_build_object(
     'to_sha',p_order->>'revalidated_evidence_sha256',
     'observed_delta_ref',concat(recipe0->>'from_sha','...',p_order->>'revalidated_evidence_sha256')));
 END IF;
 m:=p_source.decision_material||jsonb_build_object('d07_step_recovery',p_order);
 h:=private.lf_sha256_jsonb_v1(m);
 INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,stage,event,decision,codes,stage_context_state,
 stage_context_sha256,structural_receipt_sha256,normative_status,normative_reason,normative_calculation_digest,occurrence,receipt_sha256,decision_material)
 VALUES(p_source.execution_id,p_source.step_id,p_source.stage,p_source.event,p_source.decision,p_source.codes,p_source.stage_context_state,
 p_source.stage_context_sha256,p_source.structural_receipt_sha256,p_source.normative_status,p_source.normative_reason,
 p_source.normative_calculation_digest,p_source.occurrence,h,m);
 RETURN jsonb_build_object('receipt_sha256',h,'order',p_order);
END $function$;

CREATE OR REPLACE FUNCTION private.lf_d07_ci_owner_order_v1(p_execution_id text, p_step_id text, p_occurrence jsonb, p_ci jsonb, p_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; owner0 private.lf_execution_pins_v1%ROWTYPE;
 d private.lf_harness_dispatch_v1%ROWTYPE; prior jsonb; previous_order jsonb; budget0 jsonb;
 limit0 integer; used0 integer:=0; family0 text; codes0 jsonb; ekb0 jsonb; query0 jsonb;
 code0 text; action0 text; lane0 text; deadline0 timestamptz; lease_live boolean;
 prior_limit integer; max_idle0 interval; prior_state text; carrier0 jsonb; source0 jsonb;
 result0 jsonb; recipe0 jsonb;
BEGIN
 prior:=private.lf_d07_ci_latest_v1(p_execution_id,p_step_id);
 previous_order:=prior->'order'; prior_state:=previous_order->>'state';
 IF p_ci->>'transition_decision' IS DISTINCT FROM 'REPAIR' AND previous_order IS NULL THEN RETURN NULL; END IF;
 IF p_ci->>'decision'='LEGACY' AND previous_order IS NULL THEN RETURN NULL; END IF;
 -- Only the recorder may call this function, after G05 and the legacy gate.
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 prior:=private.lf_d07_ci_latest_v1(p_execution_id,p_step_id);
 previous_order:=prior->'order'; prior_state:=previous_order->>'state';
 owner0:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
 lane0:=private.lf_execution_lane_v1(p_execution_id);
 deadline0:=coalesce((previous_order->>'deadline')::timestamptz,(p_ci->>'deadline')::timestamptz,p_at);
 carrier0:=jsonb_build_object('execution_id',p_execution_id,'step_id',p_step_id,
  'event_id',p_occurrence->>'event_id','event',p_occurrence->>'harness_action','lane',lane0,'owner',owner0.pin_payload->>'owner',
  'owner_lane_sha256',owner0.pin_sha256);
 source0:=jsonb_build_object('expected_subject',p_ci->'expected_subject','source_refs',p_ci->'source_refs',
   'source_verified',p_ci->'source_verified','g05_verified',p_ci->'g05_verified','read_failures',p_ci->'read_failures',
   'source_reason',p_ci->'source_reason','ci_receipt_sha256',p_ci->>'receipt_sha256','successor',p_ci->'successor');
 budget0:=previous_order->'budget';
 IF prior_state='BLOCKED' THEN RETURN previous_order; END IF;
 IF previous_order IS NOT NULL AND p_occurrence->>'event_id' IS DISTINCT FROM previous_order#>>'{carrier,event_id}' THEN
  RETURN previous_order||jsonb_build_object('state','BLOCKED','code','API_DATA_CONTRACT_D07_CI_ORDER_OCCURRENCE_MISMATCH',
   'action','Reconcile the original sealed occurrence without allocating another attempt.');
 END IF;
 -- A verified new favorable recorder receipt can release this exact queue
 -- item. A local repair or foreign run cannot establish that conclusion.
 IF prior_state IN ('DISPATCHED','DEFERRED') AND p_at>=deadline0 THEN code0:='TIMEOUT_RETRY_D07_TRANSPORT_EXHAUSTED'; END IF;
 IF code0 IS NULL AND prior_state='DISPATCHED' AND p_ci->>'transition_decision' NOT IN ('REPAIR','WAIT','BLOCK') THEN
  IF p_ci->'source_verified'='true'::jsonb AND p_ci->'g05_verified'='true'::jsonb
   AND p_ci#>>'{package_evaluation,observation_projection,facts,ci_observation_state}'='TERMINAL_PASS'
   AND p_ci#>'{successor,from}'=previous_order#>'{source,expected_subject}'
   AND p_ci#>>'{successor,head_sha}'=p_ci#>>'{expected_subject,head_sha}'
   AND p_ci#>>'{successor,run_id}'=p_ci#>>'{expected_subject,run_id}'
   AND p_at<deadline0
   AND EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 q WHERE q.dispatch_id=(previous_order#>>'{carrier,dispatch_id}')::bigint
     AND q.execution_id=p_execution_id AND q.cursor_step=p_step_id AND q.status='CLAIMED'
     AND q.claimed_by=previous_order#>>'{carrier,owner}') THEN
    UPDATE private.lf_harness_dispatch_v1 SET status='DONE',closed_at=p_at
     WHERE dispatch_id=(previous_order#>>'{carrier,dispatch_id}')::bigint AND execution_id=p_execution_id AND cursor_step=p_step_id;
    recipe0:=previous_order#>'{ekb,repair}';
    IF recipe0 IS NOT NULL AND recipe0->>'from_sha'=previous_order#>>'{source,expected_subject,head_sha}'
       AND recipe0->>'from_sha'<>p_ci#>>'{expected_subject,head_sha}' THEN
      previous_order:=previous_order||jsonb_build_object('ekb_used',recipe0||jsonb_build_object(
        'to_sha',p_ci#>>'{expected_subject,head_sha}',
        'observed_delta_ref',concat(recipe0->>'from_sha','...',p_ci#>>'{expected_subject,head_sha}')));
    END IF;
    RETURN previous_order||jsonb_build_object('state','CI_REVALIDATED','return_source',source0,'effect_authority',false);
  END IF;
  code0:='FRESHNESS_INVALIDATION_D07_CI_RETURN_UNVERIFIED';
 END IF;
 IF previous_order IS NOT NULL AND prior_state='CI_REVALIDATED' AND p_ci->>'transition_decision'<>'REPAIR' THEN RETURN NULL; END IF;
 -- Reuse one reservation for the same source. Never charge a tick or readback.
 IF code0 IS NULL AND prior_state='DISPATCHED'
   AND p_ci->'expected_subject'=previous_order#>'{source,expected_subject}'
   AND p_occurrence->>'event_id'=previous_order#>>'{carrier,event_id}' AND p_at<deadline0
   AND EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 q WHERE q.dispatch_id=(previous_order#>>'{carrier,dispatch_id}')::bigint
      AND q.execution_id=p_execution_id AND q.cursor_step=p_step_id AND q.status IN ('QUEUED','CLAIMED')) THEN
  RETURN previous_order||jsonb_build_object('last_ci_receipt_sha256',p_ci->>'receipt_sha256');
 END IF;
 IF code0 IS NULL AND p_at>=deadline0 AND (prior_state='DISPATCHED' OR p_ci->'source_verified' IS DISTINCT FROM 'true'::jsonb
      OR prior_state='DEFERRED') THEN code0:='TIMEOUT_RETRY_D07_TRANSPORT_EXHAUSTED'; END IF;
 IF code0 IS NULL AND prior_state='DISPATCHED' AND p_ci->>'transition_decision'='REPAIR'
  AND (p_ci#>'{successor,from}' IS DISTINCT FROM previous_order#>'{source,expected_subject}'
       OR p_ci->'source_verified' IS DISTINCT FROM 'true'::jsonb OR p_ci->'g05_verified' IS DISTINCT FROM 'true'::jsonb)
 THEN
  RETURN previous_order||jsonb_build_object('last_ci_receipt_sha256',p_ci->>'receipt_sha256');
 END IF;
 IF code0 IS NULL AND p_ci->>'transition_decision'<>'REPAIR' THEN
  IF prior_state IS NULL THEN RETURN NULL; END IF;
  RETURN previous_order||jsonb_build_object('last_ci_receipt_sha256',p_ci->>'receipt_sha256');
 END IF;
 IF code0 IS NULL AND (e.status<>'IN_PROGRESS' OR p_occurrence->>'effect_scope'<>'NO_EFFECT'
    OR owner0.seq IS NULL OR owner0.pin_key IS DISTINCT FROM lane0
    OR nullif(owner0.pin_payload->>'owner','') IS NULL
    OR owner0.pin_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(jsonb_build_object('lane',lane0,'owner',owner0.pin_payload->>'owner'))
    OR (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NULL
    OR private.lf_execution_cursor_v1(p_execution_id)->>'next_step' IS DISTINCT FROM p_step_id
    OR public.lf_execution_continuation_decide_v1(p_execution_id)->>'decision' IS DISTINCT FROM 'SAME_EXECUTION') THEN
   code0:='GOVERNANCE_APPROVAL_D07_OWNER_LANE_UNATTESTED';
 END IF;
 IF code0 IS NULL AND (p_ci->'source_verified' IS DISTINCT FROM 'true'::jsonb OR p_ci->'g05_verified' IS DISTINCT FROM 'true'::jsonb
   OR p_ci->'expected_subject' IS NULL OR p_ci->'expected_subject'='null'::jsonb) THEN
   code0:='DEPENDENCIES_D07_RECOVERY_PORT_UNAVAILABLE';
 END IF;
 IF code0 IS NULL THEN
  SELECT CASE WHEN config_value ~ '^[1-3]$' THEN config_value::integer END INTO limit0
    FROM plataforma.config_global WHERE scope='NUCLEO' AND config_key='D07_REPAIR_MAX_ATTEMPTS' AND value_status='REAL' AND value_type='INTEGER';
  SELECT coalesce(max((b->>'attempts_used')::integer),0),
         min((b->>'max_attempts')::integer)
    INTO used0,prior_limit
   FROM private.lf_execution_transition_receipts_v1 x
   CROSS JOIN LATERAL (VALUES(x.decision_material#>'{d07_recovery,budget}'),(x.decision_material#>'{d07_step_recovery,budget}')) v(b)
   WHERE x.execution_id=p_execution_id AND b IS NOT NULL
    AND x.receipt_sha256=private.lf_sha256_jsonb_v1(x.decision_material);
  IF prior_limit IS NOT NULL THEN limit0:=least(limit0,prior_limit); END IF;
  -- Historical native archives have their own authority. A new SQL order
  -- cannot reset or silently combine an inherited sandbox budget.
  IF limit0 IS NULL OR limit0<1 OR used0<0 OR EXISTS(SELECT 1 FROM private.lf_execution_pins_v1 p
      WHERE p.execution_id=p_execution_id AND (p.pin_key LIKE 'native-external-repair:%' OR p.pin_key LIKE 'native-external-result:%'))
     OR (e.manifest ? 'prior_recovery') THEN
    code0:='GOVERNANCE_APPROVAL_D07_BUDGET_UNATTESTED';
  ELSE
    budget0:=jsonb_build_object('max_attempts',limit0,'attempts_used',used0,'remaining',greatest(0,limit0-used0));
    IF used0>=limit0 THEN code0:='TIMEOUT_RETRY_D07_REPAIR_BUDGET_EXHAUSTED'; END IF;
  END IF;
 END IF;
 IF code0 IS NULL THEN
  SELECT config_value INTO family0 FROM plataforma.config_global WHERE scope='NUCLEO' AND config_key='D07_CI_ROOT_CAUSE_FAMILY' AND value_status='REAL';
  SELECT coalesce(jsonb_agg(DISTINCT to_jsonb(a->>'code')),'[]'::jsonb) INTO codes0
   FROM jsonb_array_elements(coalesce(p_ci#>'{repair,actions}','[]'::jsonb)) a WHERE nullif(a->>'code','') IS NOT NULL;
  IF nullif(family0,'') IS NULL OR jsonb_array_length(codes0)=0 THEN code0:='API_DATA_CONTRACT_D07_CI_DIAGNOSTICS_REQUIRED';
  ELSE
   query0:=jsonb_build_object('codes',codes0,'family',family0,'source','public.lf_error_knowledge',
      'execution_id',p_execution_id,'step_id',p_step_id);
   BEGIN
    ekb0:=private.lf_d07_ekb_recipe_v1(codes0,family0,p_ci#>>'{expected_subject,head_sha}');
    recipe0:=ekb0->'repair';
    ekb0:=ekb0||jsonb_build_object('query',query0,'query_sha256',private.lf_sha256_jsonb_v1(query0),'effect_authority',false);
   EXCEPTION WHEN OTHERS THEN code0:='DEPENDENCIES_D07_EKB_LOOKUP_FAILED'; END;
  END IF;
 END IF;
 IF code0 IS NULL THEN
  -- The queue's existing single-open invariant is the reservation fence.
  SELECT * INTO d FROM private.lf_harness_dispatch_v1 q WHERE q.execution_id=p_execution_id AND q.status IN ('QUEUED','CLAIMED') FOR UPDATE;
  lease_live:=coalesce(e.lease_owner IS NOT NULL AND e.lease_expires_at>p_at,false);
  IF prior_state='DISPATCHED' AND d.status='CLAIMED' AND NOT lease_live
   AND p_ci#>'{successor,from}'=previous_order#>'{source,expected_subject}'
   AND d.dispatch_id=(previous_order#>>'{carrier,dispatch_id}')::bigint
   AND d.claimed_by=previous_order#>>'{carrier,owner}' THEN
   UPDATE private.lf_harness_dispatch_v1 SET status='DONE',closed_at=p_at WHERE dispatch_id=d.dispatch_id;
   d:=NULL;
  END IF;
  IF d.dispatch_id IS NULL AND NOT lease_live THEN
   INSERT INTO private.lf_harness_dispatch_v1(execution_id,operation_code,cursor_step,lane,classification)
    VALUES(p_execution_id,e.operation_code,p_step_id,lane0,'RESUME_SAME_EXECUTION')
    ON CONFLICT DO NOTHING;
   SELECT * INTO d FROM private.lf_harness_dispatch_v1 q WHERE q.execution_id=p_execution_id AND q.status IN ('QUEUED','CLAIMED') FOR UPDATE;
  END IF;
  IF d.dispatch_id IS NULL OR d.cursor_step IS DISTINCT FROM p_step_id OR d.lane IS DISTINCT FROM lane0
     OR (d.status='CLAIMED' AND d.claimed_by IS DISTINCT FROM owner0.pin_payload->>'owner')
     OR (lease_live AND d.status<>'CLAIMED') THEN code0:='GOVERNANCE_APPROVAL_D07_OWNER_LANE_UNATTESTED';
  ELSE
   SELECT max_idle INTO max_idle0 FROM private.lf_harness_deadline_policy_v1 pol
     WHERE pol.active AND (pol.applies_to_started_after IS NULL OR e.started_at>=pol.applies_to_started_after) AND (pol.lane IS NULL OR pol.lane=lane0) AND (pol.operation_code IS NULL OR pol.operation_code=e.operation_code)
     ORDER BY (pol.operation_code IS NULL),(pol.lane IS NULL) LIMIT 1;
   IF max_idle0 IS NULL OR max_idle0<=interval '0' THEN code0:='GOVERNANCE_APPROVAL_D07_OWNER_LANE_UNATTESTED';
   ELSE
    -- Separate repair deadline governed by the existing queue policy. The
    -- original CI transport deadline stays immutable in the order.
    deadline0:=least(p_at+max_idle0,coalesce((previous_order->>'deadline')::timestamptz,'infinity'::timestamptz));
    budget0:=jsonb_build_object('max_attempts',limit0,'attempts_used',used0+1,'remaining',greatest(0,limit0-used0-1));
    carrier0:=carrier0||jsonb_build_object('dispatch_id',d.dispatch_id);
    RETURN jsonb_build_object('schema_version','LF_D07_OWNER_REPAIR_ORDER_V1','state','DISPATCHED',
      'last_ci_receipt_sha256',p_ci->>'receipt_sha256','code','D07_CORRECT_SAME_CARRIER','action','Consume the existing owner-lane claim and repair only the authorized code; revalidate CI.'||coalesce(' '||(recipe0->>'instruction'),''),
      'carrier',carrier0,'source',source0,'actions',p_ci#>'{repair,actions}','ekb',ekb0,'budget',budget0,
      'deadline',deadline0,'transport_deadline',p_ci->'deadline','package_digest',p_ci->>'package_digest','effect_authority',false);
   END IF;
  END IF;
 END IF;
 SELECT accion INTO action0 FROM plataforma.nucleo_errores WHERE codigo=code0;
 result0:=jsonb_build_object('schema_version','LF_D07_OWNER_REPAIR_ORDER_V1',
  'state',CASE WHEN code0 IN ('TIMEOUT_RETRY_D07_REPAIR_BUDGET_EXHAUSTED','TIMEOUT_RETRY_D07_TRANSPORT_EXHAUSTED',
      'FRESHNESS_INVALIDATION_D07_CI_RETURN_UNVERIFIED','GOVERNANCE_APPROVAL_D07_BUDGET_UNATTESTED') OR p_at>=deadline0 THEN 'BLOCKED' ELSE 'DEFERRED' END,
  'code',code0,'action',coalesce(action0,'Recover the exact owner, source and recorded diagnosis; do not reset the budget.'),
  'carrier',coalesce(previous_order->'carrier',carrier0),'source',source0,
  'actions',coalesce(p_ci#>'{repair,actions}',previous_order->'actions'),'ekb',coalesce(ekb0,previous_order->'ekb'),
  'budget',budget0,'deadline',deadline0,'transport_deadline',p_ci->'deadline','package_digest',p_ci->>'package_digest','effect_authority',false);
 IF result0->>'state'='BLOCKED' AND previous_order#>>'{carrier,dispatch_id}' IS NOT NULL THEN
  UPDATE private.lf_harness_dispatch_v1 SET status='SUPERSEDED',closed_at=p_at
    WHERE dispatch_id=(previous_order#>>'{carrier,dispatch_id}')::bigint AND execution_id=p_execution_id
      AND cursor_step=p_step_id AND status IN ('QUEUED','CLAIMED');
 END IF;
 RETURN result0;
END $function$;

DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text;
 records jsonb := $frontajson$[
  {
    "categoria": "GOVERNANCE",
    "severidad": "Medium",
    "lifecycle_phase": "IMPLEMENTATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "lote_origen": "HARNESS-07-D07",
    "pr": "#6375",
    "codigo": "D07-EKB-PLAN-OMISSION-001",
    "patron": "D07_EKB_GUIDANCE_NOT_FORWARDED",
    "titulo": "El plan D07 no recibía la receta evaluada",
    "descripcion": "El juicio tenía coincidencia pero la planificación solo recibía el grafo causal. En 260d0756 la orden SQL modificaba actions y chocaba con la igualdad exacta del consumidor.",
    "causa_raiz": "La consulta EKB del runner se proyectaba en el registro y omitía el insumo del plan.",
    "prevencion": "Proyectar prevención y validación aplicables al plan y vincular la selección al delta. Conservar actions y proyectar la receta en ekb.repair.",
    "validacion": "Reproducir una declaración con pin obsoleto, leer el delta del recibo y verificar el resultado.",
    "source_context": "PR #6375, aprendizaje D07. Evidencia aislada sin publicación.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/blob/c17912e1ddbef00147592793c0e53fa5103dcae3/sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner.py#L950",
    "evidencia": "En c17912e1, consult evaluaba coincidencias pero adapter.plan recibía inc, graph y scope sin la receta."
  },
  {
    "categoria": "GOVERNANCE",
    "severidad": "Medium",
    "lifecycle_phase": "IMPLEMENTATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "lote_origen": "HARNESS-07-D07",
    "pr": "#6375",
    "codigo": "D07-EKB-RECEIPT-DELTA-001",
    "patron": "D07_EKB_EXACT_REPAIR_READBACK",
    "titulo": "Práctica de trazabilidad de reparación por receta",
    "descripcion": "La coincidencia de familia no acredita el uso de una solución.",
    "causa_raiz": "Un hash del conjunto consultado no identifica qué entrada guio la reparación.",
    "prevencion": "Conservar el código de la entrada exacta y su huella junto con el delta y releer el pin de resultado.",
    "validacion": "Comparar el recibo con la selección y comprobar por separado la revalidación y el control negativo por familia.",
    "source_context": "PR #6375, aprendizaje D07. Evidencia aislada sin publicación.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6375",
    "evidencia": "PG17.9 aislado en #6375 proyectó HARNESS-RECORDER-PIN-001 por patrón y código, OTHER_FAILURE no obtuvo receta. El candidato separa selección de revalidación."
  },
  {
    "categoria": "GOVERNANCE",
    "severidad": "Medium",
    "lifecycle_phase": "IMPLEMENTATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "lote_origen": "HARNESS-07-D07",
    "pr": "#6375",
    "codigo": "D07-CHANGESET-ASSET-FAMILY-001",
    "patron": "FAIL_CHANGESET_FIXED_FAMILY_OVERRIDE",
    "titulo": "Familia incorrecta de un activo transversal en el manifiesto",
    "descripcion": "PASE rechazó la clasificación del helper d07_ci_repair_order.py antes de PG17.",
    "causa_raiz": "Se asignó RUNTIME_TESTING por el directorio padre sin resolver la familia fija del subdirectorio transversal_assets.",
    "prevencion": "Consultar la clasificación fija de cada ruta del changeset antes del push y conservar TRANSVERSAL_ASSETS para ese helper.",
    "validacion": "Reevaluar el manifiesto completo y confirmar que PASE alcanza el lote PG17.",
    "source_context": "PR #6375, aprendizaje D07. Evidencia aislada sin publicación.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50914506404/job/157167384417",
    "evidencia": "bf5ebfa1 fue rechazado con FAIL_CHANGESET_FIXED_FAMILY_OVERRIDE. ca3176c4 corrigió la familia y R50915604181 alcanzó PG17."
  }
]$frontajson$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_d07_ekb_order_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;

 -- Deterministic preflight before any write: complete packet and unique codes/patterns.
 IF jsonb_array_length(records)<>3 OR
   (SELECT count(DISTINCT r->>'codigo') FROM jsonb_array_elements(records) r)<>3 OR
   (SELECT count(DISTINCT r->>'patron') FROM jsonb_array_elements(records) r)<>3
 THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_PROOF_REQUIRED' USING HINT='Reconcile the three verified findings with the original packet.'; END IF;

 -- Lock in deterministic order and check all duplicate/conflict candidates before recording.
 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   code0:=item->>'codigo';
   PERFORM pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||code0,0));
   IF EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo<>code0
       AND (k.patron=item->>'patron' OR k.causa_raiz=item->>'causa_raiz'))
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_DUPLICATE:%',code0 USING HINT='Reconcile the existing cause and pattern before retrying.'; END IF;
   IF EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=code0
     AND (k.patron IS DISTINCT FROM item->>'patron' OR k.causa_raiz IS DISTINCT FROM item->>'causa_raiz'
       OR k.prevencion IS DISTINCT FROM item->>'prevencion' OR k.validacion IS DISTINCT FROM item->>'validacion'
       OR strpos(coalesce(k.evidencia,''),item->>'evidencia')=0))
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_CAUSE_CONFLICT:%',code0 USING HINT='Reconcile the exact recorded occurrence before retrying.'; END IF;
 END LOOP;

 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   code0:=item->>'codigo';
   -- Exact replay is not a new occurrence: do not increment frequency.
   IF NOT EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=code0) THEN
     receipt:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item,tr);
     IF receipt->>'classification' IS DISTINCT FROM 'NEW_ERROR'
        OR receipt#>>'{readback,codigo}' IS DISTINCT FROM code0
        OR receipt#>>'{readback,source_ref}' IS DISTINCT FROM item->>'source_ref'
        OR receipt->>'event_id' IS NULL
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_WRITER_REJECTED:%',code0 USING HINT='Verify writer receipt and event.'; END IF;
   END IF;
   IF (SELECT count(*) FROM public.lf_error_knowledge k WHERE k.codigo=code0 AND k.patron=item->>'patron'
       AND k.causa_raiz=item->>'causa_raiz' AND k.prevencion=item->>'prevencion'
       AND k.validacion=item->>'validacion' AND k.root_cause_family=item->>'root_cause_family'
       AND k.source_ref=item->>'source_ref' AND upper(k.estado) IN ('ACTIVO','ACTIVE')
       AND strpos(k.evidencia,item->>'evidencia')>0)<>1
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED:%',code0 USING HINT='Compare original evidence, cause and prevention.'; END IF;
   IF (SELECT count(*) FROM public.lf_eventos ev
     WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0
       AND ev.payload->>'classification'='NEW_ERROR'
       AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
       AND ev.payload->>'source_ref'=item->>'source_ref'
       AND ev.payload->>'acceptance_declared'='false')<>1
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED:%',code0 USING HINT='Verify exactly one writer NEW_ERROR event for the observed source.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
