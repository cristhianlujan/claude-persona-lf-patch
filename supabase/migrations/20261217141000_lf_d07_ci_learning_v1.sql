-- D07c.3. Historical findings and owner-lane order candidate. No new tables or grants.
BEGIN;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_d07_ci_learning_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;

 -- Catalog metadata, not new executable rules. Preserve existing authority.
 INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion)
 VALUES
 ('API_DATA_CONTRACT_D07_CI_ORDER_IDENTITY_MISMATCH','MODULO.D07','Identidad de ejecución, paso o evento no coincide','Recuperar ejecución, cursor y evento exactos del recorder.'),
 ('API_DATA_CONTRACT_D07_CI_ORDER_OCCURRENCE_MISMATCH','MODULO.D07','Ocurrencia normativa no coincide con el mandato','Recuperar la ocurrencia registrada; no crear un evento nuevo.'),
 ('API_DATA_CONTRACT_D07_CI_ORDER_RECEIPT_INVALID','MODULO.D07','Recibo o hash de paquete normativo inválido','Releer los recibos canónicos de transición, CI y paquete.'),
 ('GOVERNANCE_APPROVAL_D07_CI_ORDER_NORMATIVE_INVALID','MODULO.D07','Orden normativa de reparación no autorizada','Releer CORREGIR y preservar cualquier BLOQUEAR del gate anterior.'),
 ('API_DATA_CONTRACT_D07_CI_ORDER_SUBJECT_MISMATCH','MODULO.D07','Sujeto exacto de CI no coincide','Recuperar la misma corrida de CI sin sustituir su pin.'),
 ('FRESHNESS_INVALIDATION_D07_CI_ORDER_SOURCE_INVALID','MODULO.D07','Fuente o evidencia G05 no válida','Releer fuente autenticada, G05 y sujeto; conservar fallos de lectura.'),
 ('API_DATA_CONTRACT_D07_CI_ORDER_ACTIONS_MISSING','MODULO.D07','Orden de reparación sin acciones correctivas','Recuperar todos los códigos y acciones del recibo normativo.'),
 ('API_DATA_CONTRACT_D07_CI_ORDER_ACTION_INVALID','MODULO.D07','Acción de reparación sin código o instrucción','Recuperar el código y acción completos en el índice señalado.'),
 ('API_DATA_CONTRACT_D07_CI_ORDER_INVALID','MODULO.D07','Proyección de la orden normativa rechazada','Releer el recibo exacto y todos los FAIL antes de reparar.'),
 ('DEPENDENCIES_D07_RECOVERY_PORT_UNAVAILABLE','MODULO.D07','Port competente de recuperación no acreditado','Recuperar adaptador del mismo carrier y su presupuesto; no fabricar autoridad.'),
 ('GOVERNANCE_APPROVAL_D07_ADMITTED_RECOVERY_UNVERIFIED','MODULO.D07','Admisión o readback de reparación no acreditados','Releer admisión, pin y evidencia del incidente sin reiniciar presupuesto.'),
 ('TIMEOUT_RETRY_D07_REPAIR_BUDGET_EXHAUSTED','MODULO.D07','Presupuesto de reparación agotado','Escalar al dueño del carril con diagnóstico y recibos adjuntos; conservar el presupuesto; no reintentar.'),
 ('FRESHNESS_INVALIDATION_D07_REPAIR_NOT_REVALIDATED','MODULO.D07','Reparación sin revalidación terminal acreditada','Recuperar checkpoint del motor y su siguiente acción autorizada.'),
 ('TIMEOUT_RETRY_D07_CI_REVALIDATION_REPAIR_REQUIRED','MODULO.D07','CI vuelve a exigir reparación después de revalidar','Reconciliar recibo y sucesión autorizada; no repetir sobre pin anterior.'),
 ('FRESHNESS_INVALIDATION_D07_CI_RETURN_UNVERIFIED','MODULO.D07','Retorno de CI sin éxito independiente acreditado','Releer nueva transición y evidencia G05 TERMINAL_PASS del sujeto exacto.'),
 ('API_DATA_CONTRACT_D07_CI_DIAGNOSTICS_REQUIRED','MODULO.D07','Diagnóstico de conocimiento incompleto','Recuperar códigos y familia causal antes de consultar EKB.'),
 ('DEPENDENCIES_D07_EKB_LOOKUP_FAILED','MODULO.D07','Consulta de conocimiento no acreditada','Recuperar lectura de la EKB existente y validar todos los resultados.'),
 ('GOVERNANCE_APPROVAL_D07_EKB_APPLICABILITY_REQUIRED','MODULO.D07','Aplicabilidad de conocimiento no juzgada','Evaluar cada coincidencia exacta frente al incidente actual antes de reparar.'),
 ('GOVERNANCE_APPROVAL_D07_EKB_PROOF_REQUIRED','MODULO.D07','Prueba gobernada de aprendizaje incompleta','Recuperar pin, revalidación terminal y propuesta aprobada del pipeline.'),
 ('API_DATA_CONTRACT_D07_EKB_CAUSE_CONFLICT','MODULO.D07','Conflicto con una causa registrada en EKB','Reconciliar patrón, causa, prevención y validación con el registro existente.'),
 ('GOVERNANCE_APPROVAL_D07_EKB_WRITER_REJECTED','MODULO.D07','Escritor gobernado de conocimiento rechazó la entrega','Verificar autoridad, recibo del escritor y evento antes de reintentar.'),
 ('API_DATA_CONTRACT_D07_EKB_READBACK_FAILED','MODULO.D07','Readback de conocimiento no coincide','Releer código, evidencia y frecuencia por la ruta existente.'),
 ('API_DATA_CONTRACT_D07_EKB_DUPLICATE','MODULO.D07','Causa o patrón duplicado en conocimiento','Reconciliar el registro existente antes de aplicar las semillas.'),
 ('GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED','MODULO.D07','Autoridad del Train para semillas ausente','Recuperar ejecución autorizada del Train para la migración exacta.')
 ON CONFLICT (codigo) DO NOTHING;
 IF (SELECT count(*) FROM plataforma.nucleo_errores
      WHERE codigo=ANY(ARRAY['API_DATA_CONTRACT_D07_CI_ORDER_IDENTITY_MISMATCH','API_DATA_CONTRACT_D07_CI_ORDER_OCCURRENCE_MISMATCH','API_DATA_CONTRACT_D07_CI_ORDER_RECEIPT_INVALID','GOVERNANCE_APPROVAL_D07_CI_ORDER_NORMATIVE_INVALID','API_DATA_CONTRACT_D07_CI_ORDER_SUBJECT_MISMATCH','FRESHNESS_INVALIDATION_D07_CI_ORDER_SOURCE_INVALID','API_DATA_CONTRACT_D07_CI_ORDER_ACTIONS_MISSING','API_DATA_CONTRACT_D07_CI_ORDER_ACTION_INVALID','API_DATA_CONTRACT_D07_CI_ORDER_INVALID','DEPENDENCIES_D07_RECOVERY_PORT_UNAVAILABLE','GOVERNANCE_APPROVAL_D07_ADMITTED_RECOVERY_UNVERIFIED','TIMEOUT_RETRY_D07_REPAIR_BUDGET_EXHAUSTED','FRESHNESS_INVALIDATION_D07_REPAIR_NOT_REVALIDATED','TIMEOUT_RETRY_D07_CI_REVALIDATION_REPAIR_REQUIRED','FRESHNESS_INVALIDATION_D07_CI_RETURN_UNVERIFIED','API_DATA_CONTRACT_D07_CI_DIAGNOSTICS_REQUIRED','DEPENDENCIES_D07_EKB_LOOKUP_FAILED','GOVERNANCE_APPROVAL_D07_EKB_APPLICABILITY_REQUIRED','GOVERNANCE_APPROVAL_D07_EKB_PROOF_REQUIRED','API_DATA_CONTRACT_D07_EKB_CAUSE_CONFLICT','GOVERNANCE_APPROVAL_D07_EKB_WRITER_REJECTED','API_DATA_CONTRACT_D07_EKB_READBACK_FAILED','API_DATA_CONTRACT_D07_EKB_DUPLICATE','GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED'])
        AND puerta='MODULO.D07' AND length(btrim(accion))>=10)<>24
 THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED' USING HINT='Reconcile existing error catalog metadata.'; END IF;

 FOR item IN SELECT jsonb_build_object(
   'codigo',replace(pattern,'_','-'),'patron',pattern,'categoria','TRANSPORT','titulo',title,
   'descripcion',description,'causa_raiz',cause,'prevencion',prevention,'validacion',validation,
   'severidad','High','lifecycle_phase','IMPLEMENTATION','consumer_role',jsonb_build_array('GPT_NATIVE','CLAUDE_NATIVE'),
   'root_cause_family','R5_EROSION_PROCESO','detectability','LOUD_EARLY',
   'source_context','Harness PG17. Verified historical carrier recovery only.',
   'source_ref','https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/'||run_id,
   'evidencia',proof,'lote_origen','D07c.3')
 FROM (VALUES
 ('ARTIFACT_CARRIER_SCOPE_UNATTESTED','Alcance de archivo histórico no acreditado',
  'Fallo de continuidad tras una admisión histórica con cero consumos.',
  'La configuración anterior no se podía reconstruir a partir del archivo de la ejecución admitida.',
  'Comprobar el archivo autenticado y el pin anterior antes de autorizar una corrección de configuración de uso cero.',
  'Exigir NATIVE_MANDATE_CONFIG_ZERO_USE_CORRECTION, continuidad de presupuesto y rechazo de un archivo con uso.',
  '50019234635','PR #6055 b9fda5139558a311e869a16c3f5ce47e130d361c, previous run 50006922498, receipt eb8fbdcd55dadea1d07d36976e196af0cba42641d7c3ca034caa8ed78dc5adf7'),
 ('NATIVE_SOURCE_WORKTREE_MISMATCH','Fuente inmutable modificada antes de la admisión',
  'El receptor rechazó los bytes locales al compararlos con el objeto del commit.',
  'Se incluyó el transporte que el workflow modifica con un parche en la lista de fuentes inmutables.',
  'Fijar el parche inmutable y las pruebas. Revisar el diff del transporte y conservar la igualdad de bytes.',
  'Rechazar bytes alterados y verificar la traza previa a admisión, CLAIM, EVALUATE y recibo del mismo HEAD.',
  '50057500851','PR #6058 a6d70b94f3e4a05a466926b02cae7d235f031e6c, failed job 154240505323, receipt 5f4b2dc1461494f514320079eb1e6b1877bad01ea775a12cd6a28b685add7290')
 ) AS seeds(pattern,title,description,cause,prevention,validation,run_id,proof)
 LOOP
   code0:=item->>'codigo';
   PERFORM pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||code0,0));
   IF EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo<>code0
       AND (k.patron=item->>'patron' OR k.causa_raiz=item->>'causa_raiz'))
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_DUPLICATE:%',code0 USING HINT='Reconcile the existing cause and pattern before retrying.'; END IF;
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
       AND upper(k.estado) IN ('ACTIVO','ACTIVE') AND strpos(k.evidencia,item->>'evidencia')>0)<>1
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED:%',code0 USING HINT='Compare original evidence, cause and prevention.'; END IF;
 END LOOP;
END $learning$;

-- D07c.3 owner-lane order, reusing the existing queue, pins and recorder.
-- The default three-attempt bound is the existing approved bounded recovery
-- default; keep it as Núcleo data, not a new worker or hard-coded retry loop.
INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,description)
VALUES ('NUCLEO','D07_REPAIR_MAX_ATTEMPTS','3','INTEGER','REAL','Existing bounded D07 recovery default; owner lane orders accumulate attempts.'),
 ('NUCLEO','D07_CI_ROOT_CAUSE_FAMILY','R5_EROSION_PROCESO','TEXT','REAL','Existing CI process failure family for EKB consultation.')
ON CONFLICT DO NOTHING;
INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion) VALUES
 ('TIMEOUT_RETRY_D07_TRANSPORT_EXHAUSTED','MODULO.D07','Venció el plazo de recuperación sin evidencia suficiente','Escalar al dueño del carril con diagnóstico y recibos adjuntos; conservar el presupuesto.'),
 ('GOVERNANCE_APPROVAL_D07_OWNER_LANE_UNATTESTED','MODULO.D07','No se acredita dueño, carril, cursor o admisión compatible','Recuperar el pin OWNER_LANE y la admisión exacta sin transferir autoridad.'),
 ('GOVERNANCE_APPROVAL_D07_BUDGET_UNATTESTED','MODULO.D07','El presupuesto acumulado no tiene readback verificable','Reconciliar los recibos previos y el presupuesto vigente; no crear otro intento.')
ON CONFLICT (codigo) DO NOTHING;

CREATE OR REPLACE FUNCTION private.lf_d07_ci_latest_v1(p_execution_id text,p_step_id text)
RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $latest$
 SELECT CASE WHEN r.receipt_sha256=private.lf_sha256_jsonb_v1(r.decision_material)
   AND (r.decision_material ? 'd07_recovery')
  THEN jsonb_build_object('receipt_sha256',r.receipt_sha256,'order',r.decision_material->'d07_recovery') END
 FROM private.lf_execution_transition_receipts_v1 r
 WHERE r.execution_id=p_execution_id AND r.step_id=p_step_id AND (r.decision_material ? 'd07_recovery')
 ORDER BY r.seq DESC LIMIT 1
$latest$;
REVOKE ALL ON FUNCTION private.lf_d07_ci_latest_v1(text,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.lf_d07_ci_owner_order_v1(p_execution_id text,p_step_id text,p_occurrence jsonb,p_ci jsonb,p_at timestamptz)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $order$
DECLARE e public.lf_operation_execution%ROWTYPE; owner0 private.lf_execution_pins_v1%ROWTYPE;
 d private.lf_harness_dispatch_v1%ROWTYPE; prior jsonb; previous_order jsonb; budget0 jsonb;
 limit0 integer; used0 integer:=0; family0 text; codes0 jsonb; ekb0 jsonb; query0 jsonb;
 code0 text; action0 text; lane0 text; deadline0 timestamptz; lease_live boolean;
 prior_limit integer; max_idle0 interval; prior_state text; carrier0 jsonb; source0 jsonb;
 result0 jsonb;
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
  SELECT coalesce(max((x.decision_material#>>'{d07_recovery,budget,attempts_used}')::integer),0),
         min((x.decision_material#>>'{d07_recovery,budget,max_attempts}')::integer)
    INTO used0,prior_limit
   FROM private.lf_execution_transition_receipts_v1 x
   WHERE x.execution_id=p_execution_id AND (x.decision_material ? 'd07_recovery')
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
    SELECT coalesce(jsonb_agg(jsonb_build_object('code',k.codigo,'source_ref',k.source_ref,
       'basis',CASE WHEN (codes0 ? k.codigo) OR (codes0 ? replace(k.codigo,'-','_')) OR (codes0 ? k.patron) THEN 'CODE_OR_PATTERN' ELSE 'FAMILY' END,
       'knowledge_sha256',private.lf_sha256_jsonb_v1(jsonb_build_object('code',k.codigo,'pattern',k.patron,'family',k.root_cause_family,
         'cause',k.causa_raiz,'prevention',k.prevencion,'validation',k.validacion,'source_ref',k.source_ref)),
       'applicability','REQUIRES_CURRENT_JUDGMENT') ORDER BY k.codigo),'[]'::jsonb) INTO ekb0
     FROM public.lf_error_knowledge k WHERE upper(k.estado) IN ('ACTIVE','ACTIVO','OPEN','ABIERTO')
      AND nullif(k.source_ref,'') IS NOT NULL AND ((codes0 ? k.codigo) OR (codes0 ? replace(k.codigo,'-','_'))
      OR (codes0 ? k.patron) OR k.root_cause_family=family0);
    ekb0:=jsonb_build_object('query',query0,'query_sha256',private.lf_sha256_jsonb_v1(query0),
      'status',CASE WHEN jsonb_array_length(ekb0)>0 THEN 'MATCHES' ELSE 'NO_MATCH' END,'results',ekb0,'effect_authority',false);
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
      'last_ci_receipt_sha256',p_ci->>'receipt_sha256','code','D07_CORRECT_SAME_CARRIER','action','Consume the existing owner-lane claim and repair only the authorized code; revalidate CI.',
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
END $order$;
REVOKE ALL ON FUNCTION private.lf_d07_ci_owner_order_v1(text,text,jsonb,jsonb,timestamptz) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.lf_d07_ci_successor_context_v1(p_execution_id text,p_step_id text,p_run_id text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $successor$
DECLARE e public.lf_operation_execution%ROWTYPE; pin private.lf_execution_pins_v1%ROWTYPE;
 o jsonb; r jsonb; q private.lf_harness_dispatch_v1%ROWTYPE; paths jsonb; n integer;
BEGIN
 IF coalesce(p_run_id,'') !~ '^[1-9][0-9]{0,14}$' THEN RETURN NULL; END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 r:=private.lf_d07_ci_latest_v1(p_execution_id,p_step_id);o:=r->'order';
 pin:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
 IF e.status IS DISTINCT FROM 'IN_PROGRESS' OR o->>'state' IS DISTINCT FROM 'DISPATCHED'
  OR o#>>'{source,expected_subject,run_id}'=p_run_id
  OR o#>>'{source,expected_subject,repository}' IS DISTINCT FROM e.target_repo
  OR o#>>'{carrier,owner_lane_sha256}' IS DISTINCT FROM pin.pin_sha256
  OR o#>>'{carrier,owner}' IS DISTINCT FROM pin.pin_payload->>'owner'
  OR o#>>'{carrier,lane}' IS DISTINCT FROM private.lf_execution_lane_v1(p_execution_id)
  OR private.lf_execution_cursor_v1(p_execution_id)->>'next_step' IS DISTINCT FROM p_step_id
  OR public.lf_execution_continuation_decide_v1(p_execution_id)->>'decision' IS DISTINCT FROM 'SAME_EXECUTION'
  OR (o->>'deadline')::timestamptz<=clock_timestamp()
 THEN RETURN NULL; END IF;
 SELECT * INTO q FROM private.lf_harness_dispatch_v1 WHERE dispatch_id=(o#>>'{carrier,dispatch_id}')::bigint
  AND execution_id=p_execution_id AND cursor_step=p_step_id AND status='CLAIMED' AND claimed_by=o#>>'{carrier,owner}';
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM public.lf_operation_step_contracts WHERE operation_code=e.operation_code AND step_id=p_step_id AND status='ACTIVE';
 SELECT input_required->'allowed_paths' INTO paths FROM public.lf_operation_step_contracts
 WHERE operation_code=e.operation_code AND step_id=p_step_id AND status='ACTIVE' LIMIT 1;
 IF n<>1 OR jsonb_typeof(paths) IS DISTINCT FROM 'array' OR jsonb_array_length(paths)=0 THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('state','SUCCESSOR_PENDING','run_id',p_run_id,'prior_subject',o#>'{source,expected_subject}',
  'order_receipt_sha256',r->>'receipt_sha256','allowed_paths',paths,'claimed_at',q.claimed_at,'deadline',o->'deadline','effect_authority',false);
END $successor$;
REVOKE ALL ON FUNCTION private.lf_d07_ci_successor_context_v1(text,text,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.lf_d06_ci_context_v1(p_execution_id text,p_step_id text,p_run_id text DEFAULT NULL,
 p_observation jsonb DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO pg_catalog AS $ctx$
DECLARE e public.lf_operation_execution%ROWTYPE; prior jsonb; run0 text; pr0 text; head0 text;
 subject0 jsonb; threshold0 integer; until0 timestamptz; now0 timestamptz:=clock_timestamp();
 attempt0 integer; valid0 boolean:=false; exact0 boolean:=false; streak0 integer:=0;
 successor0 jsonb; prior_order jsonb; spec0 jsonb; proof0 jsonb; obs0 jsonb:=p_observation; paths0 jsonb; prev_sha text; prior_sha text;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('state','REJECTED','code','CI_EXECUTION_NOT_FOUND');END IF;
 SELECT r.decision_material->'d06_ci', r.receipt_sha256 INTO prior,prior_sha FROM private.lf_execution_transition_receipts_v1 r
  WHERE r.execution_id=p_execution_id AND r.step_id=p_step_id AND (r.decision_material ? 'd06_ci')
  AND r.receipt_sha256=private.lf_sha256_jsonb_v1(r.decision_material)
  ORDER BY r.seq DESC LIMIT 1;
 run0:=coalesce(prior->>'requested_run_id',nullif(p_run_id,''),nullif(e.manifest->>'pase_run_id',''));
 IF run0 IS NULL THEN RETURN jsonb_build_object('state','NOT_APPLICABLE');END IF;
 IF run0 !~ '^[1-9][0-9]{0,14}$' THEN
  RETURN jsonb_build_object('state','REJECTED','code','CI_RUN_BINDING_MISMATCH','run_id',run0);END IF;
 pr0:=coalesce(e.manifest->>'pr',e.manifest->>'pr_number');
 head0:=coalesce(e.manifest->>'head_sha',e.manifest->>'candidate_head_sha');
 IF e.status<>'IN_PROGRESS' OR coalesce(e.target_repo,'') !~ '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'
  OR coalesce(pr0,'') !~ '^[1-9][0-9]{0,8}$' OR coalesce(head0,'') !~ '^[0-9a-f]{40}$'
  OR (e.manifest ? 'pr' AND e.manifest ? 'pr_number' AND e.manifest->>'pr' IS DISTINCT FROM e.manifest->>'pr_number')
  OR (e.manifest ? 'head_sha' AND e.manifest ? 'candidate_head_sha' AND e.manifest->>'head_sha' IS DISTINCT FROM e.manifest->>'candidate_head_sha')
 THEN RETURN jsonb_build_object('state','REJECTED','code','CI_CARRIER_SUBJECT_UNRESOLVED','run_id',run0);END IF;
 -- Current package parameter, not a literal age threshold.
 threshold0:=plataforma.nucleo_param_valor_v1('NUCLEO.CI_STALL_AFTER_SECONDS')::integer;
 IF threshold0 IS NULL OR threshold0<1 THEN RETURN jsonb_build_object('state','REJECTED','code','CI_STALL_PARAMETER_UNRESOLVED','run_id',run0);END IF;
 until0:=least(coalesce((prior->>'deadline')::timestamptz,now0+make_interval(secs=>least(150,threshold0))),
    coalesce(e.lease_expires_at,'infinity'::timestamptz));
 -- Only the existing claimed owner order can authorize a new GitHub HEAD/run.
 -- The previous immutable receipt and operation pin remain the authority.
 prior_order:=private.lf_d07_ci_latest_v1(p_execution_id,p_step_id);
 IF prior->'successor' IS NOT NULL AND prior->'successor'<>'null'::jsonb THEN
   successor0:=prior->'successor';
   head0:=prior#>>'{expected_subject,head_sha}';
 END IF;
 IF p_run_id IS NOT NULL AND p_run_id<>run0 THEN
   spec0:=private.lf_d07_ci_successor_context_v1(p_execution_id,p_step_id,p_run_id);
   IF spec0 IS NULL THEN RETURN jsonb_build_object('state','REJECTED','code','CI_RUN_BINDING_MISMATCH','run_id',run0,'deadline',until0); END IF;
   IF p_observation IS NULL THEN RETURN spec0; END IF;
   proof0:=p_observation->'successor_proof';obs0:=p_observation->'observation';
   IF jsonb_typeof(proof0) IS DISTINCT FROM 'object' OR jsonb_typeof(obs0) IS DISTINCT FROM 'object'
    OR proof0->>'order_receipt_sha256' IS DISTINCT FROM spec0->>'order_receipt_sha256'
    OR proof0->'from' IS DISTINCT FROM spec0->'prior_subject'
    OR proof0->>'head_sha' IS DISTINCT FROM obs0->>'head_sha'
    OR proof0->>'run_id' IS DISTINCT FROM p_run_id
    OR coalesce(proof0->>'head_sha','') !~ '^[0-9a-f]{40}$'
    OR proof0->>'head_sha'=spec0#>>'{prior_subject,head_sha}'
    OR proof0->>'base_sha' IS DISTINCT FROM spec0#>>'{prior_subject,head_sha}'
    OR proof0->>'merge_base_sha' IS DISTINCT FROM proof0->>'base_sha'
    OR proof0->>'status' IS DISTINCT FROM 'ahead'
    OR jsonb_typeof(proof0->'paths') IS DISTINCT FROM 'array'
    OR jsonb_array_length(proof0->'paths') NOT BETWEEN 1 AND 299
    OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(proof0->'paths') v WHERE NOT (spec0->'allowed_paths' ? v))
    OR obs0->>'run_id' IS DISTINCT FROM p_run_id
    OR obs0->>'repository' IS DISTINCT FROM e.target_repo
    OR obs0->>'pr' IS DISTINCT FROM pr0
    OR obs0->>'workflow_ref' IS DISTINCT FROM spec0#>>'{prior_subject,workflow_ref}'
    OR obs0->>'check_name' IS DISTINCT FROM spec0#>>'{prior_subject,check_name}'
    OR NOT coalesce(private.fn_lf_typed_evidence_payload_valid_v3('ci-run-observation/v1',obs0),false)
    OR (obs0->>'created_at')::timestamptz < date_trunc('second',(spec0->>'claimed_at')::timestamptz)
   THEN RETURN jsonb_build_object('state','REJECTED','code','CI_REPAIR_SUCCESSOR_UNVERIFIED','run_id',run0,'deadline',until0); END IF;
   run0:=p_run_id;head0:=proof0->>'head_sha';successor0:=proof0;
   until0:=least(now0+make_interval(secs=>least(150,threshold0)),(spec0->>'deadline')::timestamptz,
                 coalesce(e.lease_expires_at,'infinity'::timestamptz));
   prior:=NULL;
 END IF;
 attempt0:=(prior#>>'{expected_subject,run_attempt}')::integer;
 subject0:=jsonb_build_object('repository',e.target_repo,'pr',pr0::integer,'head_sha',head0,
   'run_id',run0,'run_attempt',attempt0,'workflow_ref','.github/workflows/pase.yml','check_name','PASE','event','pull_request');
 IF prior->'expected_subject' IS NOT NULL AND prior->'expected_subject'<>'null'::jsonb
  AND EXISTS(SELECT 1 FROM unnest(ARRAY['repository','pr','head_sha','run_id','workflow_ref','check_name']) k
     WHERE (prior#>'{expected_subject}') -> k IS DISTINCT FROM subject0->k) THEN
  RETURN jsonb_build_object('state','REJECTED','code','CI_CARRIER_SUBJECT_CHANGED','run_id',run0,'deadline',until0);END IF;
 IF obs0 IS NOT NULL THEN
  valid0:=coalesce(private.fn_lf_typed_evidence_payload_valid_v3('ci-run-observation/v1',obs0),false);
  IF valid0 THEN
   subject0:=subject0||jsonb_build_object('run_attempt',coalesce(attempt0,(obs0->>'run_attempt')::integer));
   exact0:=NOT EXISTS(SELECT 1 FROM unnest(ARRAY['repository','pr','head_sha','run_id','run_attempt','workflow_ref','check_name']) k
      WHERE obs0->k IS DISTINCT FROM subject0->k);
  END IF;
 END IF;
 streak0:=coalesce((prior->>'failure_streak')::integer,0);
 RETURN jsonb_build_object('state','READY','subject',subject0,'deadline',until0,'stall_after_seconds',threshold0,
    'failure_streak',streak0,'g05_verified',valid0,'subject_verified',exact0,'effect_authority',false)
    || CASE WHEN successor0 IS NOT NULL THEN jsonb_build_object('successor',successor0) ELSE '{}'::jsonb END;
END $ctx$;

CREATE OR REPLACE FUNCTION private.lf_d06_ci_observation_readback_v1(p_execution_id text,p_step_id text,p_server jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO pg_catalog AS $source$
DECLARE ctx jsonb; obs jsonb; expected0 jsonb; verified0 boolean; state0 text; source0 text;
BEGIN
 obs:=p_server->'observation';
 ctx:=public.lf_d06_ci_context_v1(p_execution_id,p_step_id,p_server->>'run_id',
    CASE WHEN p_server->>'state'='VERIFIED' THEN
      CASE WHEN p_server ? 'successor_proof' THEN jsonb_build_object('observation',obs,'successor_proof',p_server->'successor_proof') ELSE obs END END);
 IF ctx->>'state'='NOT_APPLICABLE' THEN RETURN ctx;END IF;
 expected0:=(ctx->'subject')-'event';
 source0:=p_server->>'source';
 verified0:=coalesce(ctx->>'state'='READY' AND p_server->>'state'='VERIFIED'
   AND p_server->'verified'='true'::jsonb AND source0 IN ('SERVER_GITHUB_PUBLIC','SERVER_BROKER_V2_INSTALLATION_READER')
   AND ctx->'g05_verified'='true'::jsonb AND ctx->'subject_verified'='true'::jsonb
   AND p_server->'expected_subject'=expected0,false);
 state0:=CASE WHEN verified0 THEN 'VERIFIED' WHEN ctx->>'state'='REJECTED' OR p_server->>'state' IN ('REJECTED','VERIFIED')
   THEN 'REJECTED' ELSE 'UNAVAILABLE' END;
 RETURN jsonb_build_object('state',state0,'verified',verified0,'source',source0,
   'code',CASE WHEN verified0 THEN NULL ELSE coalesce(ctx->>'code',p_server->>'code','CI_READER_UNAVAILABLE') END,
   'run_id',coalesce(ctx#>>'{subject,run_id}',ctx->>'run_id',p_server->>'run_id'),
   'expected_subject',CASE WHEN verified0 THEN expected0 WHEN ctx->>'state'='READY' AND expected0->>'run_attempt' IS NOT NULL THEN expected0 END,
   'observation',CASE WHEN verified0 THEN obs END,'g05_verified',coalesce(ctx->'g05_verified','false'::jsonb),
   'deadline',coalesce(ctx->'deadline',to_jsonb(clock_timestamp())),'stall_after_seconds',ctx->'stall_after_seconds',
   'failure_streak',coalesce((ctx->>'failure_streak')::integer,0),
   'report_source',CASE WHEN verified0 THEN p_server->'report_source' END,
   'source_refs',coalesce(p_server->'source_refs','[]'::jsonb),'read_failures',coalesce(p_server->'read_failures','[]'::jsonb),
   'effect_authority',false)||CASE WHEN ctx ? 'successor' THEN jsonb_build_object('successor',ctx->'successor') ELSE '{}'::jsonb END;
END $source$;

CREATE OR REPLACE FUNCTION public.lf_execution_transition_decide_v1(p_execution_id text, p_step_id text, p_event text, p_occurrence jsonb DEFAULT '{}'::jsonb, p_facts jsonb DEFAULT '{}'::jsonb, p_evidence_refs jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; st private.lf_lifecycle_stages_v1%ROWTYPE;
 src private.lf_execution_transition_receipts_v1%ROWTYPE; structural jsonb; ctx jsonb; ctx_sha text;
 occ jsonb; transport jsonb; phase text:='REJECTED'; reason0 text; event0 text; scope0 text;
 ref0 jsonb; ref_text text; parts text[]; ids jsonb:='[]'::jsonb; consumer jsonb; material jsonb;
 nstatus text:='NOT_EVALUATED'; nreason text; codes jsonb; decision text; core jsonb; rsha text;
 producer_proof jsonb; producer_receipts jsonb:='[]'::jsonb;
 ci0 jsonb; ci_context jsonb; ci_at timestamptz; ci_until timestamptz; ci_source jsonb; d07 jsonb; f07 jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1',
  'decision','BLOCK','codes',jsonb_build_array('EXECUTION_NOT_FOUND'),'effect_authority',false); END IF;
 IF jsonb_typeof(coalesce(p_occurrence,'{}'::jsonb))<>'object'
 OR jsonb_typeof(coalesce(p_facts,'{}'::jsonb))<>'object'
 OR jsonb_typeof(coalesce(p_evidence_refs,'{}'::jsonb))<>'object'
 OR octet_length(coalesce(p_occurrence,'{}'::jsonb)::text)>4096
 OR octet_length(coalesce(p_facts,'{}'::jsonb)::text)>16000
 OR octet_length(coalesce(p_evidence_refs,'{}'::jsonb)::text)>16000 THEN
  RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1',
   'decision','BLOCK','codes',jsonb_build_array('LIFECYCLE_DECISION_INPUT_INVALID'),'effect_authority',false); END IF;

 -- The legacy structural gate retains its own database facts. A caller fact, even if
 -- accompanied by a URI, is not admitted to the normative path.
 structural:=public.lf_execution_step_transition_check_v1(p_execution_id,p_step_id,p_event,'{}'::jsonb);
 SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=private.lf_step_stage_v1(e.operation_code,p_step_id);
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 ctx_sha:=private.lf_sha256_jsonb_v1(ctx);
 codes:=coalesce(structural->'codes','[]'::jsonb);
 scope0:=CASE WHEN st.effect_stage THEN 'EFFECT' ELSE 'NO_EFFECT' END;
 transport:=jsonb_build_object('authority_receipt_ref',p_occurrence->>'authority_receipt_ref',
  'request_sha256',p_occurrence->>'request_sha256');
 event0:=nullif(btrim(p_occurrence->>'event_id'),'');
 IF coalesce(transport->>'authority_receipt_ref','') !~ '^github-oidc://[^/]+/[^/]+/actions/runs/[0-9]+$'
 OR coalesce(transport->>'request_sha256','') !~ '^[0-9a-f]{64}$' THEN
  reason0:='NORMATIVE_OCCURRENCE_AUTHORITY_MISSING';
 ELSIF st.stage IS NULL OR ctx->>'state' IS DISTINCT FROM 'PRESENT'
 OR nullif(btrim(ctx->>'domain'),'') IS NULL
 OR ctx#>>'{event,state}' IS DISTINCT FROM 'PRESENT'
 OR ctx#>>'{harness,step_contract_pin_match}'='false'
 OR ctx#>>'{harness,lifecycle_contract_state}' IS DISTINCT FROM 'DECLARED'
 OR coalesce(ctx#>>'{stage,contract_sha256}','') !~ '^[0-9a-f]{64}$'
 OR coalesce(ctx#>>'{event,contract_sha256}','') !~ '^[0-9a-f]{64}$' THEN
  phase:='UNRESOLVED';
  reason0:=coalesce(ctx->'harness'->'codes'->>0,'STAGE_CONTEXT_UNATTESTED');
 ELSIF event0 IS NULL THEN
  IF coalesce(p_evidence_refs,'{}'::jsonb)<>'{}'::jsonb THEN
   reason0:='NORMATIVE_OCCURRENCE_PREPARE_REQUIRED';
  ELSE
   occ:=jsonb_build_object('schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1','execution_id',p_execution_id,
    'event_id','lf-harness://transition/'||gen_random_uuid()::text,
    'authority_receipt_ref',transport->>'authority_receipt_ref','request_sha256',transport->>'request_sha256',
    'effect_scope',scope0,'operation_revision_sha256',ctx->>'operation_revision_sha256',
    'event_contract_ref',ctx#>>'{event,contract_ref}','event_contract_sha256',ctx#>>'{event,contract_sha256}',
    'event_contract_version',ctx#>'{event,contract_version}','step_id',p_step_id,
    'step_contract_sha256',ctx#>>'{stage,contract_sha256}','harness_action',p_event,'domain',ctx->>'domain');
   phase:='PREPARED'; reason0:='NORMATIVE_EVIDENCE_AWAITED';
  END IF;
 ELSE
  -- Never use a caller-supplied URI as the occurrence authority. Recover only a
  -- proposal sealed by this same append-only decision path, not historical v1 rows.
  SELECT * INTO src FROM private.lf_execution_transition_receipts_v1
   WHERE execution_id=p_execution_id AND step_id=p_step_id AND event=p_event
    AND occurrence->>'event_id'=event0 AND decision_material#>>'{occurrence_binding,phase}'='PREPARED'
   ORDER BY seq LIMIT 1;
  IF NOT FOUND THEN reason0:='NORMATIVE_OCCURRENCE_NOT_PREPARED';
  ELSIF src.receipt_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(src.decision_material)
   OR src.decision_material->'occurrence' IS DISTINCT FROM src.occurrence
   OR src.stage_context_sha256 IS DISTINCT FROM ctx_sha
   OR src.stage IS DISTINCT FROM st.stage
   OR src.occurrence->>'effect_scope' IS DISTINCT FROM scope0
   OR src.occurrence->>'operation_revision_sha256' IS DISTINCT FROM ctx->>'operation_revision_sha256'
   OR src.occurrence->>'event_contract_ref' IS DISTINCT FROM ctx#>>'{event,contract_ref}'
   OR src.occurrence->>'harness_action' IS DISTINCT FROM p_event
   THEN reason0:='NORMATIVE_OCCURRENCE_CONTEXT_CHANGED';
  ELSE
   occ:=src.occurrence; phase:='REUSED';
   -- Effect paths may not silently fall back to unbound caller ledger material.
   -- A declaration with no normative outputs may still be evaluated by the
   -- existing calculator with no evidence; it does not gain effect authority.
   IF st.effect_stage AND ctx#>>'{harness,producer_binding,state}' IS DISTINCT FROM 'DECLARATION_VERIFIED' THEN
    reason0:='FACT_PRODUCER_UNDECLARED';
   ELSIF st.effect_stage AND coalesce(p_evidence_refs,'{}'::jsonb)<>'{}'::jsonb
     AND jsonb_typeof(ctx#>'{harness,producer_binding,normative_outputs}') IS DISTINCT FROM 'array' THEN
    reason0:='FACT_OUTPUT_UNDECLARED';
   ELSIF (CASE WHEN jsonb_typeof(ctx#>'{harness,producer_binding,normative_outputs}')='array'
        THEN jsonb_array_length(ctx#>'{harness,producer_binding,normative_outputs}')>0 ELSE false END)
     AND coalesce(p_evidence_refs,'{}'::jsonb)='{}'::jsonb THEN
    reason0:='FACT_OUTPUT_EVIDENCE_MISSING';
   END IF;
   FOR ref0 IN SELECT value FROM jsonb_each(coalesce(p_evidence_refs,'{}'::jsonb)) LOOP
    EXIT WHEN reason0 IS NOT NULL;
    IF jsonb_typeof(ref0) IS DISTINCT FROM 'string' THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    ref_text:=ref0#>>'{}';
    parts:=regexp_match(ref_text,'^supabase://private/lf_evidence_ledger_v1/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})#([0-9a-f]{64})$');
    IF parts IS NULL THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    IF NOT EXISTS(SELECT 1 FROM private.lf_evidence_ledger_v1 l WHERE l.receipt_id=parts[1]::uuid
     AND l.execution_id=p_execution_id AND l.receipt_sha256=parts[2]) THEN
     reason0:='NORMATIVE_LEDGER_REF_UNRESOLVED'; EXIT; END IF;
    IF NOT ids ? parts[1] THEN
     -- New declared producer outputs require exact material readback, before
     -- their ledger subjects can participate in the existing normative calculator.
     -- No declaration/receipt can remove the effect hold below.
     IF ctx#>'{harness,producer_binding,normative_outputs}' IS NOT NULL
       AND ctx#>'{harness,producer_binding,normative_outputs}' IS DISTINCT FROM 'null'::jsonb THEN
      producer_proof:=private.lf_harness_fact_receipt_binding_v1(
        p_execution_id,p_step_id,p_event,src.receipt_sha256,ref_text);
      producer_receipts:=producer_receipts||jsonb_build_array(producer_proof);
      IF producer_proof->>'state' IS DISTINCT FROM 'PRODUCER_MATERIAL_BOUND' THEN
       reason0:=coalesce(producer_proof->>'reason','FACT_PRODUCER_MATERIAL_UNVERIFIED');EXIT;
      END IF;
     END IF;
     ids:=ids||jsonb_build_array(parts[1]);
    END IF;
   END LOOP;
   IF reason0 IS NOT NULL THEN phase:='REJECTED';
   ELSIF st.normative_basis IS DISTINCT FROM 'CURRENT' AND
    (st.normative_basis IS DISTINCT FROM 'PINNED' OR st.effect_stage IS DISTINCT FROM false
     OR occ->>'effect_scope' IS DISTINCT FROM 'NO_EFFECT'
     OR to_regprocedure('private.lf_harness_normative_calculate_pinned_v1(text,text,jsonb,jsonb,jsonb)') IS NULL)
   THEN reason0:='NORMATIVE_PINNED_CONSUMER_UNAVAILABLE';
   ELSE
    IF st.normative_basis='PINNED' THEN
     consumer:=private.lf_harness_normative_calculate_pinned_v1(p_execution_id,st.stage,
      jsonb_build_object('operation_code',e.operation_code,'operation_revision_sha256',occ->'operation_revision_sha256',
       'lifecycle_stage',st.stage,'event_contract_ref',occ->'event_contract_ref',
       'event_contract_sha256',occ->'event_contract_sha256','event_contract_version',occ->'event_contract_version',
       'effect_scope',occ->'effect_scope','domain',occ->'domain','harness_action',p_event,
       'occurrence_schema_version',occ->'schema_version'),occ,ids);
    ELSE
    consumer:=private.lf_normative_consume_receipts_current_v1(
      jsonb_strip_nulls(jsonb_build_object('schema_version','LF_OPERATION_STAGE_QUERY_V1','mode','CURRENT',
       'operation_code',e.operation_code,'execution_id',p_execution_id,'step_id',p_step_id,
       'operation_contract_code',ctx#>>'{harness,lifecycle_contract_code}','event_code',ctx#>>'{harness,event_code}')),occ,ids);
    END IF;
    nstatus:=coalesce(consumer->>'status','UNDETERMINED'); reason0:=consumer->>'reason';
    IF consumer ? 'evidence_material' THEN
     IF consumer->>'evidence_material_sha256' IS DISTINCT FROM private.lf_sha256_jsonb_v1(consumer->'evidence_material') THEN
      nstatus:='UNDETERMINED'; reason0:='NORMATIVE_EVIDENCE_MATERIAL_DIGEST_MISMATCH';
     ELSE material:=consumer->'evidence_material'; END IF;
    END IF;
   END IF;
  END IF;
 END IF;
 nreason:=reason0;
 IF phase='REJECTED' THEN codes:=codes||to_jsonb(coalesce(reason0,'NORMATIVE_OCCURRENCE_REJECTED')); END IF;
 IF nstatus='VIOLATION' THEN codes:=codes||'"LIFECYCLE_NORMATIVE_VIOLATION_DIRECT"'; END IF;
 IF st.effect_stage THEN
  IF nstatus IS DISTINCT FROM 'CALCULATED_COMPLIANT' THEN
   codes:=codes||to_jsonb('LIFECYCLE_NORMATIVE_NOT_COMPLIANT_AT_EFFECT:'||coalesce(nreason,nstatus)); END IF;
  -- A sealed proposal and a calculation are not the event/producer/PEP authority.
  -- Do not enable the effect before the existing authorized producer and writer are linked.
  codes:=codes||'"LIFECYCLE_EFFECT_AUTHORITY_UNATTESTED"';
 END IF;
 decision:=CASE WHEN jsonb_array_length(codes)>0 OR structural->>'decision'='BLOCK' THEN 'BLOCK'
  ELSE coalesce(structural->>'decision','BLOCK') END;
 -- P3b: the existing server re-reads the same run at each dispatch tick.
 -- A previous receipt pins the run and budget; omission is not a bypass.
 IF occ IS NOT NULL AND phase IN ('PREPARED','REUSED') THEN
   ci_source:=private.lf_d06_ci_observation_readback_v1(p_execution_id,p_step_id,p_facts->'d06_ci_server');
   IF ci_source->>'state'<>'NOT_APPLICABLE' THEN
    ci_at:=clock_timestamp();ci_until:=coalesce((ci_source->>'deadline')::timestamptz,ci_at);
    ci_context:=jsonb_build_object('operation_code',e.operation_code,'operation_revision_sha256',occ->'operation_revision_sha256',
      'lifecycle_stage',st.stage,'event_contract_ref',occ->'event_contract_ref',
      'event_contract_sha256',occ->'event_contract_sha256','event_contract_version',occ->'event_contract_version',
      'effect_scope',occ->'effect_scope','domain',occ->'domain','harness_action',p_event,
      'occurrence_schema_version',occ->'schema_version');
    ci0:=private.lf_d06_transition_ci_v1(ci_context,ci_source,ci_at,ci_until,decision);
    IF ci_source ? 'successor' THEN
      ci0:=(ci0-'receipt_sha256')||jsonb_build_object('successor',ci_source->'successor');
      ci0:=ci0||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(ci0));
    END IF;
    decision:=ci0->>'transition_decision';
    -- The existing recorder owns the owner-order and terminal disposition.
    -- No caller fact can choose a lane, allocate an attempt or attest a BLOCK.
    IF decision<>'BLOCK' AND occ->>'effect_scope'='NO_EFFECT' THEN
      d07:=private.lf_d07_ci_owner_order_v1(p_execution_id,p_step_id,occ,ci0,ci_at);
      IF d07->>'state'='BLOCKED' THEN
        f07:=coalesce(ci0#>'{validation_report,failures}','[]'::jsonb)||
          jsonb_build_array(jsonb_build_object('domain','d07_recovery','code',d07->>'code','action',d07->>'action'));
        ci0:=(ci0-'receipt_sha256')||jsonb_build_object('decision','BLOQUEAR','transition_decision','BLOCK',
          'wait',NULL,'repair',NULL,'validation_report',jsonb_build_object('verdict','FAIL','failures',f07,'failure_count',jsonb_array_length(f07)));
        ci0:=ci0||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(ci0));
        decision:='BLOCK'; codes:=codes||to_jsonb(d07->>'code');
      END IF;
    END IF;
   END IF;
 END IF;
 core:=jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1','execution_id',p_execution_id,
  'operation_code',e.operation_code,'step_id',p_step_id,'stage',st.stage,'event',p_event,'decision',decision,'codes',codes,
  'structural',jsonb_build_object('decision',structural->>'decision','receipt_sha256',structural->>'receipt_sha256'),
  'authorization_guidance',structural->'authorization_guidance',
  'stage_context',jsonb_build_object('state',ctx->>'state','code',ctx->>'code','domain',ctx->>'domain',
    'operation_revision_sha256',ctx->>'operation_revision_sha256','event',ctx->'event','harness',ctx->'harness','sha256',ctx_sha),
  'occurrence',occ,'transport',transport,
  'occurrence_binding',jsonb_build_object('schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
    'phase',phase,'source_receipt_sha256',CASE WHEN phase='REUSED' THEN src.receipt_sha256 END,
    'occurrence_authority_verified',false,'fact_authority_verified',false),
  'normative_direct',jsonb_build_object('status',nstatus,'reason',nreason,
    'producer_binding_receipts',producer_receipts,
    'observations',jsonb_array_length(coalesce(consumer#>'{observation_readback,observations}','[]'::jsonb)),
    'calculation_digest',consumer#>>'{calculation,calculation_digest}','package_digest',consumer#>>'{calculation,package_digest}',
    'receipt_ids',ids,'evidence_material_sha256',CASE WHEN material IS NOT NULL THEN consumer->>'evidence_material_sha256' END,
    'evidence_registered',false,'caller_facts_used',false),
  'normative_evidence_material',material,'effect_authority',false);
 IF ci0 IS NOT NULL THEN core:=core||jsonb_build_object('d06_ci',ci0); END IF;
 IF d07 IS NOT NULL THEN core:=core||jsonb_build_object('d07_recovery',d07); END IF;
 rsha:=private.lf_sha256_jsonb_v1(core);
 INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,stage,event,decision,codes,stage_context_state,
  stage_context_sha256,structural_receipt_sha256,normative_status,normative_reason,normative_calculation_digest,
  occurrence,receipt_sha256,decision_material)
 VALUES(p_execution_id,p_step_id,st.stage,coalesce(p_event,''),decision,codes,ctx->>'state',ctx_sha,
  structural->>'receipt_sha256',nstatus,nreason,consumer#>>'{calculation,calculation_digest}',occ,rsha,core);
 RETURN core||jsonb_build_object('receipt_sha256',rsha);
END $function$;

CREATE OR REPLACE FUNCTION public.lf_harness_dispatch_claim_v1(p_lane text, p_owner text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE d private.lf_harness_dispatch_v1; plan jsonb; order0 jsonb; out0 jsonb;
BEGIN
 IF p_owner IS NULL OR p_owner !~ '^[A-Za-z0-9:._#-]{3,160}$' THEN RETURN jsonb_build_object('outcome','BLOCKED','code','DISPATCH_OWNER_INVALID'); END IF;
 SELECT q.* INTO d FROM private.lf_harness_dispatch_v1 q
 WHERE q.status='QUEUED' AND (p_lane IS NULL OR q.lane=p_lane)
 AND coalesce(private.lf_d07_ci_latest_v1(q.execution_id,q.cursor_step)#>>'{order,state}','')<>'BLOCKED'
 AND (coalesce(private.lf_d07_ci_latest_v1(q.execution_id,q.cursor_step)#>>'{order,state}','')<>'DISPATCHED'
   OR (private.lf_d07_ci_latest_v1(q.execution_id,q.cursor_step)#>>'{order,carrier,owner}'=p_owner
      AND private.lf_d07_ci_latest_v1(q.execution_id,q.cursor_step)#>>'{order,carrier,lane}'=q.lane
      AND private.lf_d07_ci_latest_v1(q.execution_id,q.cursor_step)#>>'{order,carrier,dispatch_id}'=q.dispatch_id::text
      AND (private.lf_d07_ci_latest_v1(q.execution_id,q.cursor_step)#>>'{order,deadline}')::timestamptz>clock_timestamp()))
 ORDER BY q.dispatch_id LIMIT 1 FOR UPDATE OF q SKIP LOCKED;
 IF NOT FOUND THEN RETURN jsonb_build_object('outcome','EMPTY'); END IF;
 -- A queued item may predate the new guard. Recheck before claiming.
 IF public.lf_execution_continuation_decide_v1(d.execution_id)->>'code'='HISTORICAL_ADMISSION_EVIDENCE_REQUIRED' THEN
  UPDATE private.lf_harness_dispatch_v1 SET status='SUPERSEDED',closed_at=clock_timestamp() WHERE dispatch_id=d.dispatch_id;
  RETURN jsonb_build_object('outcome','BLOCKED','code','HISTORICAL_ADMISSION_EVIDENCE_REQUIRED','execution_id',d.execution_id);
 END IF;
 UPDATE private.lf_harness_dispatch_v1 SET status='CLAIMED',claimed_by=p_owner,claimed_at=clock_timestamp() WHERE dispatch_id=d.dispatch_id;
 IF to_regprocedure('public.lf_harness_recovery_plan_v1(text)') IS NOT NULL THEN
  BEGIN plan := public.lf_harness_recovery_plan_v1(d.execution_id); EXCEPTION WHEN OTHERS THEN plan := jsonb_build_object('status','UNAVAILABLE'); END;
 END IF;
 order0:=private.lf_d07_ci_latest_v1(d.execution_id,d.cursor_step);
 out0:=jsonb_build_object('outcome','CLAIMED','dispatch_id',d.dispatch_id,'execution_id',d.execution_id,'operation_code',d.operation_code,
  'cursor_step',d.cursor_step,'lane',d.lane,'continuation',public.lf_execution_continuation_decide_v1(d.execution_id),
  'stage_context',CASE WHEN d.cursor_step IS NOT NULL THEN public.lf_execution_stage_context_v1(d.execution_id,d.cursor_step,'RESUME') END,
  'recovery_plan',plan,
  'resume',jsonb_build_object('execution_id',d.execution_id,'step_id',d.cursor_step,'event','RESUME','same_execution',true,
   'decide_with','lf_execution_transition_decide_v1','approvals_transferred',false));
 IF order0#>>'{order,state}'='DISPATCHED' AND order0#>>'{order,carrier,dispatch_id}'=d.dispatch_id::text THEN
   out0:=out0||jsonb_build_object('repair_order',order0->'order','repair_order_receipt_sha256',order0->>'receipt_sha256',
     'resume',jsonb_build_object('execution_id',d.execution_id,'step_id',d.cursor_step,'event',order0#>>'{order,carrier,event}',
       'event_id',order0#>>'{order,carrier,event_id}','same_execution',true,'decide_with','lf_execution_transition_decide_v1',
       'ci_run_id',order0#>>'{order,source,expected_subject,run_id}','next_action','REPAIR_PUSH_AND_RECONSULT_VERIFIED_SUCCESSOR','approvals_transferred',false));
 END IF;
 RETURN out0;
END $function$
;

CREATE OR REPLACE FUNCTION public.lf_harness_dispatch_enqueue_v1(p_limit integer DEFAULT 500)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE sw jsonb; it jsonb; n int := 0; s int := 0; due record; expired int:=0; rr jsonb;
BEGIN
 -- The existing dispatch sweep closes elapsed D07 orders through the same recorder.
 FOR due IN SELECT DISTINCT ON (r.execution_id,r.step_id) r.execution_id,r.step_id,r.event,r.occurrence,r.decision_material
   FROM private.lf_execution_transition_receipts_v1 r JOIN public.lf_operation_execution e USING(execution_id)
   WHERE e.status='IN_PROGRESS' AND r.decision_material ? 'd07_recovery'
   AND r.receipt_sha256=private.lf_sha256_jsonb_v1(r.decision_material)
   AND private.lf_d07_ci_latest_v1(r.execution_id,r.step_id)->>'receipt_sha256'=r.receipt_sha256
   AND r.decision_material#>>'{d07_recovery,state}' IN ('DISPATCHED','DEFERRED')
   AND (r.decision_material#>>'{d07_recovery,deadline}')::timestamptz<=clock_timestamp()
   ORDER BY r.execution_id,r.step_id,r.seq DESC LIMIT greatest(1,least(coalesce(p_limit,500),500))
 LOOP
   rr:=public.lf_execution_transition_decide_v1(due.execution_id,due.step_id,due.event,
     jsonb_build_object('event_id',due.occurrence->>'event_id','authority_receipt_ref',due.occurrence->>'authority_receipt_ref',
       'request_sha256',due.occurrence->>'request_sha256'),'{}'::jsonb,'{}'::jsonb);
   IF rr->>'decision'='BLOCK' AND rr#>>'{d07_recovery,state}'='BLOCKED' THEN expired:=expired+1; END IF;
 END LOOP;
 sw := public.lf_harness_continuity_sweep_v1(p_limit);
 FOR it IN SELECT value FROM jsonb_array_elements(sw->'items') LOOP
  -- An open item whose cursor moved or whose execution is no longer resumable is superseded.
  UPDATE private.lf_harness_dispatch_v1 d SET status='SUPERSEDED',closed_at=clock_timestamp()
   WHERE d.execution_id=it->>'execution_id' AND d.status IN ('QUEUED','CLAIMED')
   AND (it->>'classification' NOT IN ('RESUME_SAME_EXECUTION','LEASE_LIVE') OR (it->>'classification'='RESUME_SAME_EXECUTION' AND d.cursor_step IS DISTINCT FROM it->>'next_step'));
  GET DIAGNOSTICS s = ROW_COUNT;
  IF it->>'classification'='RESUME_SAME_EXECUTION'
   AND coalesce(private.lf_d07_ci_latest_v1(it->>'execution_id',it->>'next_step')#>>'{order,state}','') NOT IN ('BLOCKED','DISPATCHED') THEN
   INSERT INTO private.lf_harness_dispatch_v1(execution_id,operation_code,cursor_step,lane,classification)
   VALUES (it->>'execution_id',it->>'operation_code',it->>'next_step',it->>'lane',it->>'classification') ON CONFLICT DO NOTHING;
   IF FOUND THEN n:=n+1; END IF;
  END IF;
 END LOOP;
 RETURN jsonb_build_object('schema_version','LF_HARNESS_DISPATCH_ENQUEUE_V1','enqueued',n,'counts',sw->'counts','d07_canonical_expired',expired);
END $function$
;

COMMIT;
