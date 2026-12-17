-- SALY P5 governed executor, on the same lane as EJECUCION_PERFIL_LF:
-- GPT answers each stage in its native chat -> GitHub Issue -> GitHub Actions validates the
-- answer with the stage's own control (scripts/saly_p5_chain_v1.py) -> Edge
-- lf-profiles-governance-caller-v1 verifies GitHub OIDC and calls these RPCs with
-- service_role -> the run lives in lf_operation_execution / lf_operation_execution_steps.
-- No business table, no client GRANT, no model call, no render. The Train owns the migration;
-- the protocol-repair reservation supplies registry provenance, as for HARNESS_SANDBOX_AUDIT_LF.
BEGIN;
DO $declaration$
DECLARE
  tr public.lf_operation_execution%ROWTYPE;
  op constant text := 'EJECUCION_P5_SALY';
  candidate constant text := 'CANDIDATO_READ_ONLY';
  v_source_path constant text := 'scripts/saly_p5_chain_v1.py';
  bootstrap_id text;
  reservation jsonb;
  v_steps constant jsonb := '[
    [0,"init","Pedido en texto, fuentes fijadas y corrida abierta."],
    [10,"copy","Respuesta de redacción aceptada por accept_copy."],
    [20,"language_review","Respuesta de revisión de lenguaje aceptada por accept_language_review."],
    [30,"strategy","Respuesta de estrategia aceptada por accept_strategy."],
    [40,"art_exploration","Respuesta de exploración de arte aceptada por accept_art_exploration."],
    [50,"art_selection","Respuesta de selección de arte aceptada por accept_art_selection."],
    [60,"art_blueprint","Respuesta de plano de arte aceptada por accept_blueprint (hasta tres intentos)."],
    [70,"specialized_review","Respuesta de revisión especializada aceptada por review_blueprint_cycle."],
    [80,"image_prompt","Prompt final verificado para el generador nativo de imágenes."]
  ]'::jsonb;
  declaration_sha text;
BEGIN
  declaration_sha := private.lf_sha256_jsonb_v1(jsonb_build_object('operation_code',op,'steps',v_steps,'source_path',v_source_path));
  SELECT e.* INTO STRICT tr FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS'
    AND e.target_type='MIGRATION'
    AND e.target_code ~ '^[0-9]{14}_lf_saly_p5_executor_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
    AND EXISTS (SELECT 1 FROM public.lf_operation_execution_steps s
                WHERE s.execution_id=e.execution_id AND s.step_id='preflight' AND s.status='PASS_CLEAN')
  FOR SHARE;
  IF public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code'
       IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
    RAISE EXCEPTION 'SALY_P5_DB_MATERIALIZATION_TRAIN_AUTHORITY_REQUIRED';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.lf_operation_registry WHERE operation_code=op) THEN
    bootstrap_id := 'EXEC-BOOTSTRAP-'||op||'-R'||(tr.manifest->>'train_run_id');
    reservation := public.fn_lf_operation_reserve_execution_v1(
      bootstrap_id,'VULNERABILITY_COVERAGE_REPAIR_LF','OPERATION_PROTOCOL_REPAIR',
      op,'governed-operation-bootstrap:'||tr.execution_id,
      private.lf_sha256_jsonb_v1(jsonb_build_array(op,declaration_sha,tr.execution_id,tr.request_sha256)),
      tr.execution_id,tr.target_repo,tr.target_path,
      jsonb_build_object('governance_bootstrap',true,'bootstrap_operation_code',op,
        'bootstrap_status_ceiling','SANDBOX_ACTIVE','candidate_only',true,
        'production_allowed',false,'runtime_activation',false,
        'source_train_execution_id',tr.execution_id,'source_train_request_sha256',tr.request_sha256));
    IF reservation->>'execution_id' IS DISTINCT FROM bootstrap_id
       OR reservation->>'status' IS DISTINCT FROM 'IN_PROGRESS' THEN
      RAISE EXCEPTION 'SALY_P5_BOOTSTRAP_NOT_ACTIVE';
    END IF;
    INSERT INTO public.lf_operation_registry
      (operation_code,version,status,source_model,source_repo,source_paths,notes,
       operation_family,operation_domain,operation_type,applies_to_asset_type,created_by_execution_id)
    VALUES (op,'v0.1',candidate,'SUPABASE_STRUCTURED_OPERATION',tr.target_repo,
      jsonb_build_array(v_source_path,'scripts/saly_p5_executor_v1.py'),
      'SALY P5 en modo desarrollo: GPT responde cada etapa en su chat; GitHub valida; Edge con OIDC graba. Sin render ni efecto de negocio.',
      'CREATIVE_OPERATIONS','SALY','CREATIVE_EXECUTION','CREATIVE_PIECE',bootstrap_id);
    INSERT INTO public.lf_operation_steps
      (operation_code,step_order,step_id,required,evidence_required,source_path,active,execution_order,created_by_execution_id)
    SELECT op,(s->>0)::int,s->>1,true,s->>2,v_source_path,true,(s->>0)::int,bootstrap_id
    FROM jsonb_array_elements(v_steps) s;
  END IF;

  -- A replay must find the same declaration. Do not repair drift by overwrite.
  IF NOT EXISTS (
    SELECT 1 FROM public.lf_operation_registry r
    JOIN public.lf_operation_execution b ON b.execution_id=r.created_by_execution_id
    WHERE r.operation_code=op AND r.status=candidate AND r.lifecycle_state_code='OP_CANDIDATE'
      AND r.version='v0.1' AND r.source_repo=tr.target_repo
      AND b.operation_code='VULNERABILITY_COVERAGE_REPAIR_LF' AND b.target_code=op
      AND b.manifest->>'bootstrap_operation_code'=op)
  OR (SELECT jsonb_agg(jsonb_build_array(s.step_order,s.step_id,s.evidence_required) ORDER BY s.step_order)
      FROM public.lf_operation_steps s
      WHERE s.operation_code=op AND s.active AND s.required AND s.source_path=v_source_path)
     IS DISTINCT FROM v_steps
  OR (SELECT count(*) FROM public.lf_operation_steps WHERE operation_code=op) <> jsonb_array_length(v_steps)
  THEN
    RAISE EXCEPTION 'SALY_P5_DECLARATION_DRIFT';
  END IF;
END $declaration$;

-- Stage name -> canonical step. IMAGE_PROMPT is computed, never answered.
CREATE OR REPLACE FUNCTION private.lf_saly_p5_stage_v1(p_stage text)
RETURNS jsonb LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog' AS $fn$
  SELECT CASE p_stage
    WHEN 'COPY' THEN '{"order":10,"step":"copy","answer_key":"copy_response"}'::jsonb
    WHEN 'LANGUAGE_REVIEW' THEN '{"order":20,"step":"language_review","answer_key":"language_review_response"}'::jsonb
    WHEN 'STRATEGY' THEN '{"order":30,"step":"strategy","answer_key":"strategy_response"}'::jsonb
    WHEN 'ART_EXPLORATION_V3' THEN '{"order":40,"step":"art_exploration","answer_key":"exploration_response"}'::jsonb
    WHEN 'ART_SELECTION_V3' THEN '{"order":50,"step":"art_selection","answer_key":"selection_response"}'::jsonb
    WHEN 'ART_BLUEPRINT' THEN '{"order":60,"step":"art_blueprint"}'::jsonb
    WHEN 'SPECIALIZED_REVIEW' THEN '{"order":70,"step":"specialized_review"}'::jsonb
    WHEN 'IMAGE_PROMPT' THEN '{"order":80,"step":"image_prompt"}'::jsonb
  END
$fn$;

-- The Edge passes the caller it built from the verified OIDC claims.
CREATE OR REPLACE FUNCTION private.lf_saly_p5_caller_ok_v1(p jsonb)
RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog' AS $fn$
  SELECT coalesce(jsonb_typeof(p)='object'
    AND p->>'scope'='PROFILE_NATIVE_CONTINUATION_ONLY'
    AND p->>'repository'='cristhianlujan/claude-persona-lf-patch'
    AND p->>'workflow_ref'='cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main'
    AND coalesce(p->>'run_id','') ~ '^[0-9]{1,20}$'
    AND coalesce(p->>'workflow_sha','') ~ '^[0-9a-f]{40}$', false)
$fn$;

CREATE OR REPLACE FUNCTION public.lf_saly_p5_begin_v1(p_request jsonb, p_caller jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','public' AS $fn$
DECLARE
  op constant text := 'EJECUCION_P5_SALY';
  v_text text := p_request->>'request_text';
  v_state jsonb := p_request->'state';
  v_next jsonb := p_request->'next';
  v_sha text;
  v_key text;
  v_id text;
  v_snap jsonb;
  v_row public.lf_operation_execution%ROWTYPE;
BEGIN
  IF NOT private.lf_saly_p5_caller_ok_v1(p_caller) THEN
    RAISE EXCEPTION 'SALY_P5_CALLER_INVALID' USING errcode='22023';
  END IF;
  IF jsonb_typeof(p_request) IS DISTINCT FROM 'object'
     OR (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(p_request) k) IS DISTINCT FROM ARRAY['next','request_text','state'] THEN
    RAISE EXCEPTION 'SALY_P5_BEGIN_ENVELOPE_INVALID' USING errcode='22023';
  END IF;
  IF jsonb_typeof(p_request->'request_text') IS DISTINCT FROM 'string'
     OR v_text IS DISTINCT FROM btrim(v_text) OR length(v_text) NOT BETWEEN 1 AND 180 THEN
    RAISE EXCEPTION 'SALY_P5_REQUEST_TEXT_INVALID' USING errcode='22023';
  END IF;
  IF jsonb_typeof(v_state) IS DISTINCT FROM 'object'
     OR (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(v_state) k) IS DISTINCT FROM ARRAY['answers','attempts','request','schema','sources']
     OR v_state->>'schema' IS DISTINCT FROM 'SALY_P5_RUN_STATE_V1'
     OR v_state->>'request' IS DISTINCT FROM v_text
     OR v_state->'answers' IS DISTINCT FROM '{}'::jsonb
     OR v_state->'attempts' IS DISTINCT FROM '[]'::jsonb
     OR coalesce(v_state#>>'{sources,order_sha256}','') !~ '^[0-9a-f]{64}$'
     OR coalesce(v_state#>>'{sources,identity_sha256}','') !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'SALY_P5_BEGIN_STATE_INVALID' USING errcode='22023';
  END IF;
  IF jsonb_typeof(v_next) IS DISTINCT FROM 'object' OR v_next->>'stage' IS DISTINCT FROM 'COPY'
     OR jsonb_typeof(v_next->'request') IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'SALY_P5_BEGIN_NEXT_INVALID' USING errcode='22023';
  END IF;

  v_sha := encode(sha256(convert_to(p_request::text,'UTF8')),'hex');
  v_key := 'saly-p5-begin:'||(p_caller->>'run_id');
  v_id := 'EXEC-SALY-P5-'||(p_caller->>'run_id')||'-'||left(v_sha,12);
  -- Same as the SUNAT candidate: the policy view expects no policy for this candidate,
  -- so the empty set is written explicitly (the insert trigger adds any that apply).
  SELECT coalesce(jsonb_object_agg(s.policy_role, jsonb_build_object('policy_code',s.policy_code,
           'policy_version',s.policy_version,'policy_sha',s.policy_sha,'effective_at',s.effective_at)),'{}'::jsonb)
    INTO v_snap FROM public.v_lf_operation_policy_snapshot s WHERE s.operation_code=op AND s.policy_sha IS NOT NULL;

  INSERT INTO public.lf_operation_execution
    (execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,
     created_by_execution_id,idempotency_key,request_sha256,checkpoint_seq,checkpoint_payload)
  VALUES (v_id,op,'CREATIVE_PIECE','SALY_P5',p_caller->>'repository','scripts/saly_p5_chain_v1.py','IN_PROGRESS',
    jsonb_build_object('schema','LF_SALY_P5_RUN_V1','request_text',v_text,
      'request_text_sha256',encode(sha256(convert_to(v_text,'UTF8')),'hex'),
      'sources',v_state->'sources','executor_mode','GPT_NATIVE','begin_caller',p_caller,
      'render_executed',false,'effect_authority',false,
      'operation_policy_snapshots',v_snap,
      'operation_policy_snapshot_reconciliation',jsonb_build_object(
        'mode',CASE WHEN v_snap='{}'::jsonb THEN 'EXPLICIT_ZERO_EXPECTED_POLICY_SET' ELSE 'VIEW_SNAPSHOT' END,
        'source','public.v_lf_operation_policy_snapshot','expected_count',(SELECT count(*) FROM jsonb_object_keys(v_snap)))),
    v_id,v_key,v_sha,1,
    jsonb_build_object('state',v_state,'next_stage','COPY','next_attempt',NULL,
      'next_request',v_next->'request','last_error',NULL,'image_prompt',NULL))
  ON CONFLICT (operation_code,idempotency_key) WHERE idempotency_key IS NOT NULL DO NOTHING
  RETURNING * INTO v_row;

  IF v_row.execution_id IS NULL THEN
    SELECT * INTO v_row FROM public.lf_operation_execution WHERE operation_code=op AND idempotency_key=v_key;
    IF v_row.request_sha256 IS DISTINCT FROM v_sha THEN
      RAISE EXCEPTION 'SALY_P5_BEGIN_REPLAY_MISMATCH' USING errcode='23505';
    END IF;
    RETURN jsonb_build_object('outcome','OK','result','REPLAY_EXISTING_EXECUTION','execution_id',v_row.execution_id,
      'status',v_row.status,'checkpoint_seq',v_row.checkpoint_seq,'next_stage',v_row.checkpoint_payload->>'next_stage');
  END IF;

  INSERT INTO public.lf_operation_execution_steps
    (execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
  VALUES (v_id,0,'init','STEP_ACCEPTED','github-actions-run:'||(p_caller->>'run_id'),
    jsonb_build_object('stage','INIT','request_text_sha256',v_row.manifest->>'request_text_sha256',
      'sources',v_state->'sources','caller',p_caller),
    'Corrida P5 abierta desde un pedido en texto.',v_id);

  RETURN jsonb_build_object('outcome','OK','result','RESERVED_NEW_EXECUTION','execution_id',v_id,
    'status','IN_PROGRESS','checkpoint_seq',1,'next_stage','COPY');
END
$fn$;

CREATE OR REPLACE FUNCTION public.lf_saly_p5_state_v1(p_execution_id text, p_caller jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog','public' AS $fn$
DECLARE
  v_row public.lf_operation_execution%ROWTYPE;
BEGIN
  IF NOT private.lf_saly_p5_caller_ok_v1(p_caller) THEN
    RAISE EXCEPTION 'SALY_P5_CALLER_INVALID' USING errcode='22023';
  END IF;
  SELECT * INTO v_row FROM public.lf_operation_execution
  WHERE execution_id=p_execution_id AND operation_code='EJECUCION_P5_SALY';
  IF NOT FOUND THEN
    RETURN jsonb_build_object('outcome','BLOCKED','code','SALY_P5_EXECUTION_NOT_FOUND');
  END IF;
  RETURN jsonb_build_object('outcome','OK','execution_id',v_row.execution_id,'status',v_row.status,
    'checkpoint_seq',v_row.checkpoint_seq,'checkpoint_payload',v_row.checkpoint_payload);
END
$fn$;

CREATE OR REPLACE FUNCTION public.lf_saly_p5_step_record_v1(p_request jsonb, p_caller jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','public' AS $fn$
DECLARE
  v_row public.lf_operation_execution%ROWTYPE;
  v_cp jsonb;
  v_state jsonb;
  v_new_state jsonb;
  v_stage text := p_request->>'stage';
  v_map jsonb;
  v_outcome text := p_request->>'outcome';
  v_resp jsonb := p_request->'response';
  v_next jsonb := p_request->'next';
  v_err text := p_request->>'error_code';
  v_n int;
  v_entry jsonb;
  v_new_cp jsonb;
  v_status text;
  v_next_map jsonb;
BEGIN
  IF NOT private.lf_saly_p5_caller_ok_v1(p_caller) THEN
    RAISE EXCEPTION 'SALY_P5_CALLER_INVALID' USING errcode='22023';
  END IF;
  IF jsonb_typeof(p_request) IS DISTINCT FROM 'object'
     OR (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(p_request) k)
        IS DISTINCT FROM ARRAY['attempt','error_code','execution_id','expected_checkpoint_seq','next','outcome','response','stage'] THEN
    RAISE EXCEPTION 'SALY_P5_STEP_ENVELOPE_INVALID' USING errcode='22023';
  END IF;
  v_map := private.lf_saly_p5_stage_v1(v_stage);
  IF v_map IS NULL OR v_stage='IMAGE_PROMPT' THEN
    RAISE EXCEPTION 'SALY_P5_STAGE_INVALID' USING errcode='22023';
  END IF;
  IF jsonb_typeof(v_resp) IS DISTINCT FROM 'object' OR jsonb_typeof(p_request->'expected_checkpoint_seq') IS DISTINCT FROM 'number' THEN
    RAISE EXCEPTION 'SALY_P5_STEP_FIELDS_INVALID' USING errcode='22023';
  END IF;
  IF v_outcome='ACCEPTED' THEN
    v_next_map := private.lf_saly_p5_stage_v1(v_next->>'stage');
    IF jsonb_typeof(p_request->'error_code') IS DISTINCT FROM 'null' OR v_next_map IS NULL
       OR (v_next->>'stage'='IMAGE_PROMPT' AND jsonb_typeof(v_next->'result') IS DISTINCT FROM 'object')
       OR (v_next->>'stage'<>'IMAGE_PROMPT' AND jsonb_typeof(v_next->'request') IS DISTINCT FROM 'object') THEN
      RAISE EXCEPTION 'SALY_P5_ACCEPTED_NEXT_INVALID' USING errcode='22023';
    END IF;
  ELSIF v_outcome='REJECTED' THEN
    IF jsonb_typeof(v_next) IS DISTINCT FROM 'null' OR jsonb_typeof(p_request->'error_code') IS DISTINCT FROM 'string'
       OR length(v_err) NOT BETWEEN 1 AND 500 THEN
      RAISE EXCEPTION 'SALY_P5_REJECTED_FIELDS_INVALID' USING errcode='22023';
    END IF;
  ELSE
    RAISE EXCEPTION 'SALY_P5_OUTCOME_INVALID' USING errcode='22023';
  END IF;

  SELECT * INTO v_row FROM public.lf_operation_execution
  WHERE execution_id=p_request->>'execution_id' AND operation_code='EJECUCION_P5_SALY'
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SALY_P5_EXECUTION_NOT_FOUND' USING errcode='P0002'; END IF;
  IF v_row.status IS DISTINCT FROM 'IN_PROGRESS' THEN
    RAISE EXCEPTION 'SALY_P5_RUN_NOT_IN_PROGRESS:%',v_row.status USING errcode='55000';
  END IF;
  IF v_row.checkpoint_seq IS DISTINCT FROM (p_request->>'expected_checkpoint_seq')::bigint THEN
    RAISE EXCEPTION 'SALY_P5_CHECKPOINT_STALE:%',v_row.checkpoint_seq USING errcode='40001';
  END IF;
  v_cp := v_row.checkpoint_payload;
  v_state := v_cp->'state';
  IF v_cp->>'next_stage' IS DISTINCT FROM v_stage THEN
    RAISE EXCEPTION 'SALY_P5_STAGE_MISMATCH:%',v_cp->>'next_stage' USING errcode='22023';
  END IF;
  IF (v_cp->'next_attempt') IS DISTINCT FROM (p_request->'attempt') THEN
    RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
  END IF;

  -- Same mutation as saly_p5_chain_v1.answer(); the runner already replayed it.
  v_n := jsonb_array_length(v_state->'attempts');
  IF v_stage='ART_BLUEPRINT' THEN
    IF (p_request->>'attempt')::int IS DISTINCT FROM v_n+1 THEN
      RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
    END IF;
    v_new_state := jsonb_set(v_state,'{attempts}',(v_state->'attempts')||jsonb_build_array(jsonb_build_object('art_response',v_resp)));
  ELSIF v_stage='SPECIALIZED_REVIEW' THEN
    IF (p_request->>'attempt')::int IS DISTINCT FROM v_n OR v_n=0 OR (v_state->'attempts'->(v_n-1)) ? 'review_response' THEN
      RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
    END IF;
    v_new_state := jsonb_set(v_state,ARRAY['attempts',(v_n-1)::text,'review_response'],v_resp);
  ELSE
    IF jsonb_typeof(p_request->'attempt') IS DISTINCT FROM 'null' OR (v_state->'answers') ? (v_map->>'answer_key') THEN
      RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
    END IF;
    v_new_state := jsonb_set(v_state,ARRAY['answers',v_map->>'answer_key'],v_resp);
  END IF;

  v_entry := jsonb_build_object('attempt',p_request->'attempt','outcome',v_outcome,
    'response_sha256',encode(sha256(convert_to(v_resp::text,'UTF8')),'hex'),
    'error_code',p_request->'error_code','checkpoint_seq',v_row.checkpoint_seq,
    'workflow_run_id',p_caller->>'run_id','workflow_sha',p_caller->>'workflow_sha','recorded_at',now());
  IF v_outcome='REJECTED' THEN
    -- Keep the rejected answer itself, so its cause can be read later.
    v_entry := v_entry || jsonb_build_object('rejected_response',v_resp);
  END IF;

  INSERT INTO public.lf_operation_execution_steps AS s
    (execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
  VALUES (v_row.execution_id,(v_map->>'order')::int,v_map->>'step',
    CASE v_outcome WHEN 'ACCEPTED' THEN 'STEP_ACCEPTED' ELSE 'STEP_REJECTED' END,
    'github-actions-run:'||(p_caller->>'run_id'),
    jsonb_build_object('stage',v_stage,'attempts',jsonb_build_array(v_entry)),
    'Respuesta de GPT validada en GitHub Actions por el control de la etapa.',v_row.execution_id)
  ON CONFLICT (execution_id,step_order) DO UPDATE
    SET status=excluded.status, evidence_ref=excluded.evidence_ref, observed_at=now(),
        evidence_payload=jsonb_set(s.evidence_payload,'{attempts}',coalesce(s.evidence_payload->'attempts','[]'::jsonb)||jsonb_build_array(v_entry)),
        updated_by_execution_id=v_row.execution_id;

  v_status := 'IN_PROGRESS';
  IF v_outcome='REJECTED' THEN
    v_new_cp := v_cp || jsonb_build_object('last_error',jsonb_build_object('stage',v_stage,
      'attempt',p_request->'attempt','code',v_err,'checkpoint_seq',v_row.checkpoint_seq,'recorded_at',now()));
  ELSIF v_next->>'stage'='IMAGE_PROMPT' THEN
    INSERT INTO public.lf_operation_execution_steps
      (execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
    VALUES (v_row.execution_id,80,'image_prompt','STEP_ACCEPTED','github-actions-run:'||(p_caller->>'run_id'),
      jsonb_build_object('stage','IMAGE_PROMPT','result',v_next->'result'),
      'Prompt final verificado; el render lo hace GPT con su generador nativo.',v_row.execution_id);
    v_new_cp := jsonb_build_object('state',v_new_state,'next_stage',NULL,'next_attempt',NULL,
      'next_request',NULL,'last_error',NULL,'image_prompt',v_next->'result');
    v_status := 'COMPLETED';
  ELSE
    v_new_cp := jsonb_build_object('state',v_new_state,'next_stage',v_next->>'stage',
      'next_attempt',coalesce(v_next->'attempt','null'::jsonb),'next_request',v_next->'request',
      'last_error',NULL,'image_prompt',NULL);
  END IF;

  UPDATE public.lf_operation_execution
  SET checkpoint_seq=v_row.checkpoint_seq+1, checkpoint_payload=v_new_cp, status=v_status,
      completed_at=CASE WHEN v_status='COMPLETED' THEN now() ELSE completed_at END,
      updated_by_execution_id=v_row.execution_id
  WHERE execution_id=v_row.execution_id;

  RETURN jsonb_build_object('outcome','OK','execution_id',v_row.execution_id,'recorded',v_outcome,
    'stage',v_stage,'status',v_status,'checkpoint_seq',v_row.checkpoint_seq+1,
    'next_stage',v_new_cp->>'next_stage','last_error',v_new_cp->'last_error');
END
$fn$;

REVOKE ALL ON FUNCTION private.lf_saly_p5_stage_v1(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION private.lf_saly_p5_caller_ok_v1(jsonb) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.lf_saly_p5_begin_v1(jsonb,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.lf_saly_p5_state_v1(text,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.lf_saly_p5_step_record_v1(jsonb,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_begin_v1(jsonb,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_state_v1(text,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_step_record_v1(jsonb,jsonb) TO service_role;
COMMIT;
