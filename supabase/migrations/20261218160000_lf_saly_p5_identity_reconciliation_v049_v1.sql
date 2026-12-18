BEGIN;

-- Resolve the newest admitted social-advertising candidate for exploratory P5.
-- Production activation belongs to the existing ACTIVE resolver. No implicit activation.
CREATE OR REPLACE FUNCTION public.lf_saly_p5_context_v1(p_caller jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'pg_catalog','public','extensions' AS $fn$
DECLARE
  r record;
  pinned jsonb;
BEGIN
  IF NOT private.lf_saly_p5_caller_ok_v1(p_caller) THEN
    RAISE EXCEPTION 'SALY_P5_CALLER_INVALID' USING errcode='22023';
  END IF;
  -- A retry of the same governed run returns its immutable snapshot even after refresh.
  SELECT e.checkpoint_payload#>'{state,sources,identity_snapshot}' INTO pinned
    FROM public.lf_operation_execution e
    WHERE e.operation_code='EJECUCION_P5_SALY'
      AND e.idempotency_key='saly-p5-begin:'||(p_caller->>'run_id');
  IF pinned IS NOT NULL THEN
    RETURN jsonb_build_object('outcome','OK','snapshot',pinned);
  END IF;
  SELECT v.id AS version_id,v.version,v.manifest_json,v.manifest_sha256,c.id AS context_id
    INTO STRICT r
  FROM visual.standard_versions v
  JOIN visual.standards s ON s.id=v.standard_id
  JOIN saly.proyecto p ON p.codigo='SALY-001'
  JOIN saly.creative_context_sets c ON c.project_id=p.id AND c.code='SALY_P4_CANDIDATE_CTX'
      AND c.version_label=v.version
  WHERE s.standard_code='SALY_P4_MASTER_V046' AND s.brand_code='SALY'
    AND v.brand_code='SALY' AND v.kind='BRAND' AND v.state='CANDIDATE'
    AND v.version ~ '^[0-9]{1,6}[.][0-9]{1,6}[.][0-9]{1,6}$'
    AND c.mode='EXPLORE' AND c.state='DRAFT'
    AND c.provenance::jsonb->>'standard_version_id'=v.id::text
    AND c.provenance::jsonb->>'manifest_sha256'=v.manifest_sha256
    AND v.manifest_sha256=encode(extensions.digest(v.manifest_json::text,'sha256'),'hex')
    AND v.manifest_json#>>'{$extensions,saly.advertising,channel}'='SOCIAL'
    AND v.manifest_json#>>'{$extensions,saly.advertising,version}'=v.version
    AND v.manifest_json#>>'{$extensions,saly.advertising,effect_authority}'='false'
    AND (SELECT count(*) FROM saly.creative_context_tokens t WHERE t.context_set_id=c.id)=2
    AND (SELECT count(*) FROM saly.creative_context_tokens t
      JOIN saly.identity_versions iv ON iv.id=t.identity_version_id
      JOIN saly.identity_elements e ON e.id=iv.element_id
      WHERE t.context_set_id=c.id AND t.role='OFFICIAL' AND iv.approval_status='APPROVED'
        AND e.project_id=p.id AND t.value_sha256=encode(extensions.digest(iv.value_json::text,'sha256'),'hex')
        AND EXISTS (SELECT 1 FROM saly.v_identity_current ec
          WHERE ec.version_id=iv.id AND ec.project_code='SALY-001'
            AND ec.channel_code='GLOBAL' AND ec.audience_code='ALL')
        AND ((e.code='color.brand.primary' AND iv.value_json->>'value'='#00C853')
          OR (e.code='color.action.primary.bg' AND iv.value_json->>'value'='#008200')))=2
  ORDER BY string_to_array(v.version,'.')::integer[] DESC
  LIMIT 1;
  RETURN jsonb_build_object('outcome','OK','snapshot',jsonb_build_object(
    'brand','SALY','version',r.version,'standard_version_id',r.version_id,
    'context_id',r.context_id,'manifest_sha256',r.manifest_sha256,'manifest',r.manifest_json,
    'mode','EXPLORE','channel','SOCIAL'));
EXCEPTION WHEN NO_DATA_FOUND OR TOO_MANY_ROWS THEN
  RAISE EXCEPTION 'SALY_P5_IDENTITY_CONTEXT_UNAVAILABLE' USING errcode='22023';
END
$fn$;
REVOKE ALL ON FUNCTION public.lf_saly_p5_context_v1(jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_context_v1(jsonb) TO service_role;

CREATE OR REPLACE FUNCTION public.lf_saly_p5_begin_v1(p_request jsonb, p_caller jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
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
  -- Existing exact idempotent retries preserve their originally pinned state.
  IF NOT EXISTS (SELECT 1 FROM public.lf_operation_execution e
    WHERE e.operation_code=op AND e.idempotency_key=v_key AND e.request_sha256=v_sha) THEN
    IF v_state#>'{sources,identity_snapshot}' IS DISTINCT FROM
       (public.lf_saly_p5_context_v1(p_caller)->'snapshot')
       OR v_state#>>'{sources,identity_sha256}' IS DISTINCT FROM
          v_state#>>'{sources,identity_snapshot,manifest_sha256}'
       OR coalesce(v_state#>>'{sources,identity_snapshot_sha256}','') !~ '^[0-9a-f]{64}$' THEN
      RAISE EXCEPTION 'SALY_P5_IDENTITY_SOURCE_DRIFT' USING errcode='22023';
    END IF;
  END IF;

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
$function$;
COMMIT;

    AND c.mode='EXPLORE' AND c.state='DRAFT'
    AND c.provenance::jsonb->>'standard_version_id'=v.id::text
    AND c.provenance::jsonb->>'manifest_sha256'=v.manifest_sha256
    AND v.manifest_sha256=encode(extensions.digest(v.manifest_json::text,'sha256'),'hex')
    AND v.manifest_json#>>'{$extensions,saly.advertising,channel}'='SOCIAL'
    AND v.manifest_json#>>'{$extensions,saly.advertising,effect_authority}'='false'
    AND (SELECT count(*) FROM saly.creative_context_tokens t WHERE t.context_set_id=c.id)=2
    AND (SELECT count(*) FROM saly.creative_context_tokens t
      JOIN saly.identity_versions iv ON iv.id=t.identity_version_id
      JOIN saly.identity_elements e ON e.id=iv.element_id
      WHERE t.context_set_id=c.id AND t.role='OFFICIAL' AND iv.approval_status='APPROVED'
        AND e.project_id=p.id AND t.value_sha256=encode(extensions.digest(iv.value_json::text,'sha256'),'hex')
        AND EXISTS (SELECT 1 FROM saly.v_identity_current ec
          WHERE ec.version_id=iv.id AND ec.project_code='SALY-001'
            AND ec.channel_code='GLOBAL' AND ec.audience_code='ALL')
        AND ((e.code='color.brand.primary' AND iv.value_json->>'value'='#00C853')
          OR (e.code='color.action.primary.bg' AND iv.value_json->>'value'='#008200')))=2;
  RETURN jsonb_build_object('outcome','OK','snapshot',jsonb_build_object(
    'brand','SALY','version','0.4.9','standard_version_id',r.version_id,
    'context_id',r.context_id,'manifest_sha256',r.manifest_sha256,'manifest',r.manifest_json,
    'mode','EXPLORE','channel','SOCIAL'));
EXCEPTION WHEN NO_DATA_FOUND OR TOO_MANY_ROWS THEN
  RAISE EXCEPTION 'SALY_P5_IDENTITY_CONTEXT_UNAVAILABLE' USING errcode='22023';
END
$fn$;
REVOKE ALL ON FUNCTION public.lf_saly_p5_context_v1(jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_context_v1(jsonb) TO service_role;

CREATE OR REPLACE FUNCTION public.lf_saly_p5_begin_v1(p_request jsonb, p_caller jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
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
  -- Existing exact idempotent retries preserve their originally pinned state.
  IF NOT EXISTS (SELECT 1 FROM public.lf_operation_execution e
    WHERE e.operation_code=op AND e.idempotency_key=v_key AND e.request_sha256=v_sha) THEN
    IF v_state#>'{sources,identity_snapshot}' IS DISTINCT FROM
       (public.lf_saly_p5_context_v1(p_caller)->'snapshot')
       OR v_state#>>'{sources,identity_sha256}' IS DISTINCT FROM
          v_state#>>'{sources,identity_snapshot,manifest_sha256}'
       OR coalesce(v_state#>>'{sources,identity_snapshot_sha256}','') !~ '^[0-9a-f]{64}$' THEN
      RAISE EXCEPTION 'SALY_P5_IDENTITY_SOURCE_DRIFT' USING errcode='22023';
    END IF;
  END IF;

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
$function$;
COMMIT;
