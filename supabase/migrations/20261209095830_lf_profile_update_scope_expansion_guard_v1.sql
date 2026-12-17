-- Candidate only: preserve the current guard and ACL; deployment requires the
-- governed DB/Edge route and verification on PG17. Do not apply out of order.
DO $preimage$
BEGIN
  IF md5(pg_get_functiondef('public.lf_profile_update_evolution_step_guard_v1(text,text,jsonb)'::regprocedure))
     IS DISTINCT FROM '33d6a17bcb424d2cf7fa27b4e90aa45d' THEN
    RAISE EXCEPTION 'PROFILE_UPDATE_SCOPE_GUARD_PREIMAGE_CHANGED';
  END IF;
END;
$preimage$;

CREATE OR REPLACE FUNCTION public.lf_profile_update_evolution_step_guard_v1(p_execution_id text, p_step_id text, p_payload jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  e public.lf_operation_execution%rowtype;
  recorded public.lf_operation_execution_steps%rowtype;
  portfolio jsonb;
  r record;
  m record;
  method_data jsonb;
  slug text;
  decision text;
  mode text;
  v_governed boolean;
  ctx jsonb;
  scope_parent public.lf_operation_execution%rowtype;
  scope_route jsonb;
  scope_receipt jsonb;
  scope_review jsonb;
  measured jsonb;
BEGIN
  IF p_step_id NOT IN ('method_selection','evolution_decision') THEN RETURN NULL; END IF;
  SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
  IF NOT FOUND OR e.operation_code<>'ACTUALIZACION_PERFIL_LF'
     OR e.manifest#>'{operation_policy_snapshots,PASS_POLICY,policy_payload,required_steps_by_outcome}' IS NULL
  THEN RETURN 'EVOLUTION_OPERATION_CONTEXT_INVALID'; END IF;
  IF jsonb_typeof(p_payload) <> 'object' THEN RETURN 'EVOLUTION_EVIDENCE_NOT_OBJECT'; END IF;
  v_governed := coalesce(e.manifest->>'router_semantic_receipt_sha256','') <> '';
  slug:=split_part(e.target_path,'/',2);
  IF NULLIF(slug,'') IS NULL OR p_payload->>'profile_slug' IS DISTINCT FROM slug THEN
    RETURN 'EVOLUTION_PROFILE_IDENTITY_MISMATCH';
  END IF;
  IF p_payload->>'source_head_sha' IS DISTINCT FROM coalesce(e.manifest->>'initial_main_revision','')
     OR p_payload->>'source_head_sha' !~ '^[0-9a-f]{40}$'
  THEN RETURN 'EVOLUTION_SOURCE_REVISION_MISMATCH'; END IF;

  IF v_governed THEN
    -- Governed executions: the assessment is the structural measurement of the bound revision, read back from a
    -- GitHub Actions run by run-creacion-perfil-lf. The ledger receipt is not used on this route.
    IF p_step_id='method_selection' THEN
      ctx := p_payload->'server_trust_context';
      IF coalesce(p_payload->'server_trust_context_valid','false'::jsonb) <> 'true'::jsonb
         OR p_payload->>'server_trust_context_source' IS DISTINCT FROM 'run-creacion-perfil-lf'
         OR jsonb_typeof(ctx) <> 'object'
         OR ctx->>'resolver' IS DISTINCT FROM 'GITHUB_ACTIONS_EVOLUTION_PROOF_V1'
         OR ctx->>'mode' IS DISTINCT FROM 'measure'
         OR ctx->>'profile_slug' IS DISTINCT FROM slug
         OR ctx->>'base_sha' IS DISTINCT FROM p_payload->>'source_head_sha'
         OR coalesce(ctx->>'proof_sha256','') !~ '^[0-9a-f]{64}$'
         OR ctx->>'proof_sha256' IS DISTINCT FROM p_payload->>'profile_assessment_sha256'
         OR coalesce(ctx->>'run_id','') = ''
         OR ctx->>'run_id' IS DISTINCT FROM p_payload->>'profile_assessment_receipt_id'
      THEN RETURN 'EVOLUTION_PROFILE_ASSESSMENT_NOT_VERIFIED'; END IF;
    ELSE
      SELECT * INTO recorded FROM public.lf_operation_execution_steps
       WHERE execution_id=p_execution_id AND step_id='method_selection';
      IF NOT FOUND OR recorded.evidence_payload->>'profile_assessment_sha256'
           IS DISTINCT FROM p_payload->>'profile_assessment_sha256'
      THEN RETURN 'EVOLUTION_PROFILE_ASSESSMENT_NOT_VERIFIED'; END IF;
    END IF;
  ELSIF NOT public.lf_profile_update_verified_receipt_v1(
       'PROFILE_ASSESSMENT',slug,
       p_payload->>'profile_assessment_receipt_id',
       p_payload->>'profile_assessment_sha256',
       p_payload->>'source_head_sha'
  ) THEN RETURN 'EVOLUTION_PROFILE_ASSESSMENT_NOT_VERIFIED'; END IF;

  IF p_step_id='method_selection' THEN
    IF p_payload->>'selector_version' IS DISTINCT FROM (
      SELECT version FROM public.lf_capability_current
       WHERE capability_code='CAPABILITY_SELECTOR'
    ) THEN RETURN 'EVOLUTION_SELECTOR_VERSION_STALE'; END IF;
    SELECT v.manifest#>'{contract,qualified_method_portfolio}' INTO portfolio
      FROM public.lf_capability_current c
      JOIN public.lf_capability_version_registry v
        ON v.capability_code=c.capability_code AND v.version=c.version
     WHERE c.capability_code='METHOD_PACK_REGISTRY'
       AND v.release_state='RELEASED';
    IF coalesce(jsonb_typeof(portfolio),'')<>'array'
       OR coalesce(jsonb_typeof(p_payload->'selected_methods'),'')<>'array'
    THEN RETURN 'EVOLUTION_METHOD_PORTFOLIO_INVALID'; END IF;

    IF jsonb_array_length(p_payload->'selected_methods')=0 THEN
      IF p_payload->'no_additional_method_needed' IS DISTINCT FROM 'true'::jsonb
         OR nullif(btrim(p_payload->>'empty_selection_reason'),'') IS NULL
      THEN RETURN 'EVOLUTION_EMPTY_METHOD_UNJUSTIFIED'; END IF;
    ELSE
      IF p_payload->'no_additional_method_needed'='true'::jsonb THEN
        RETURN 'EVOLUTION_METHOD_SELECTION_CONTRADICTORY';
      END IF;
    END IF;
    FOR r IN SELECT value AS item FROM jsonb_array_elements(p_payload->'selected_methods')
    LOOP
      IF jsonb_typeof(r.item)<>'object' OR
         nullif(btrim(r.item->>'method_id'),'') IS NULL OR
         nullif(btrim(r.item->>'exact_version'),'') IS NULL OR
         nullif(btrim(r.item->>'receipt_id'),'') IS NULL
      THEN RETURN 'EVOLUTION_METHOD_RECORD_INVALID'; END IF;
      SELECT elem.value INTO method_data
        FROM jsonb_array_elements(portfolio) AS elem(value)
       WHERE elem.value->>'method_id'=r.item->>'method_id'
         AND elem.value->>'exact_version'=r.item->>'exact_version'
         AND elem.value->>'qualification_state'='QUALIFIED'
       LIMIT 1;
      IF method_data IS NULL THEN RETURN 'EVOLUTION_METHOD_NOT_QUALIFIED'; END IF;
      IF NOT public.lf_profile_update_verified_receipt_v1(
        'METHOD_QUALIFICATION',
        (r.item->>'method_id')||'@'||(r.item->>'exact_version'),
        r.item->>'receipt_id',
        r.item->>'subject_sha256',
        r.item->>'source_head_sha'
      ) THEN RETURN 'EVOLUTION_METHOD_QUALIFICATION_UNVERIFIED'; END IF;
    END LOOP;
    IF p_payload->'method_execution_permitted' IS DISTINCT FROM 'false'::jsonb
    THEN RETURN 'EVOLUTION_SELECTION_ILLEGAL_EXECUTION_PERMISSION'; END IF;
    RETURN NULL;
  END IF;

  SELECT * INTO recorded FROM public.lf_operation_execution_steps
   WHERE execution_id=p_execution_id AND step_id='method_selection';
  IF NOT FOUND OR recorded.status IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE'
     OR recorded.evidence_payload->>'recorded_by_rpc' IS DISTINCT FROM 'lf_record_profile_operation_step_v1'
     OR recorded.evidence_payload->>'mini_judge_result' IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE'
  THEN RETURN 'EVOLUTION_SELECTION_STEP_NOT_CLEAN'; END IF;
  IF recorded.evidence_payload->>'profile_assessment_receipt_id'
     IS DISTINCT FROM p_payload->>'profile_assessment_receipt_id'
  THEN RETURN 'EVOLUTION_DECISION_ASSESSMENT_RECEIPT_MISMATCH'; END IF;
  decision:=p_payload->>'decision';
  mode:=p_payload->>'evolution_mode';
  IF decision='NO_CHANGE' AND mode IS DISTINCT FROM 'NO_CHANGE' THEN
    RETURN 'EVOLUTION_NO_CHANGE_MODE_INVALID';
  ELSIF decision='UPDATE' AND (mode IS NULL OR mode NOT IN ('PATCH','SPECIALIZE','ADAPT','REARCHITECT','OPTIMIZE'))
  THEN RETURN 'EVOLUTION_UPDATE_MODE_INVALID';
  ELSIF decision IS NULL OR decision NOT IN ('NO_CHANGE','UPDATE')
  THEN RETURN 'EVOLUTION_DECISION_NOT_ADMITTED';
  END IF;
  IF nullif(btrim(p_payload->>'decision_evidence_ref'),'') IS NULL THEN
    RETURN 'EVOLUTION_DECISION_EVIDENCE_MISSING';
  END IF;
  IF p_payload->'github_write_permitted' IS DISTINCT FROM 'false'::jsonb THEN
    RETURN 'EVOLUTION_DECISION_CANNOT_AUTHORIZE_WRITE';
  END IF;
  -- Preserve the original verified selection and decision typing above.
  -- Only the service-role Edge may derive scope_expansion_context. Recheck
  -- its operation, stored request, invocation and baseline here; no new
  -- registry, no proof substitution and no write authority at step 37.
  ctx := p_payload->'scope_expansion_context';
  IF ctx IS NOT NULL THEN
    IF NOT v_governed OR decision IS DISTINCT FROM 'UPDATE' OR mode IS DISTINCT FROM 'ADAPT'
       OR jsonb_typeof(ctx) IS DISTINCT FROM 'object'
       OR ctx->>'resolver' IS DISTINCT FROM 'GITHUB_ACTIONS_EVOLUTION_PROOF_V1'
       OR ctx->>'source' IS DISTINCT FROM 'run-creacion-perfil-lf'
       OR ctx->>'child_execution_id' IS DISTINCT FROM e.execution_id
       OR ctx->>'parent_execution_id' IS DISTINCT FROM e.manifest#>>'{profile_handoff,source_execution_id}'
       OR ctx->>'skill_run_id' IS DISTINCT FROM e.manifest#>>'{profile_handoff,skill_run_id}'
       OR e.manifest#>>'{profile_handoff,via}' IS DISTINCT FROM 'SKILL_INVOKER'
       OR e.manifest->'production_authorized' IS DISTINCT FROM 'false'::jsonb
       OR ctx->>'target_code' IS DISTINCT FROM e.target_code
       OR ctx->>'profile_slug' IS DISTINCT FROM slug
       OR ctx->>'base_sha' IS DISTINCT FROM e.manifest->>'initial_main_revision'
       OR coalesce(ctx->>'baseline_tree_sha256','') !~ '^[0-9a-f]{64}$'
       OR ctx->>'baseline_tree_sha256' IS DISTINCT FROM recorded.evidence_payload#>>'{proof,operational,profile_tree_sha256}'
       OR ctx->>'baseline_receipt_id' IS DISTINCT FROM recorded.evidence_payload->>'profile_assessment_receipt_id'
       OR ctx->>'baseline_receipt_sha256' IS DISTINCT FROM recorded.evidence_payload->>'profile_assessment_sha256'
       OR coalesce(ctx->>'supplemental_run_id','') !~ '^[0-9]{1,15}$'
       OR ctx->>'supplemental_run_id' IS DISTINCT FROM p_payload->>'scope_expansion_proof_run_id'
       OR coalesce(ctx->>'supplemental_proof_sha256','') !~ '^[0-9a-f]{64}$'
       OR coalesce(ctx->>'case_id','') !~ '^[A-Za-z0-9_-]{1,100}$'
       OR coalesce(ctx->>'case_sha256','') !~ '^[0-9a-f]{64}$'
       OR coalesce(ctx->>'request_sha256','') !~ '^[0-9a-f]{64}$'
       OR coalesce(ctx->>'trusted_main_sha','') !~ '^[0-9a-f]{40}$'
       OR coalesce(ctx->>'case_git_blob_sha','') !~ '^[0-9a-f]{40}$'
       OR coalesce(ctx->>'baseline_profile_git_tree_sha','') !~ '^[0-9a-f]{40}$'
       OR ctx->>'review_kind' IS DISTINCT FROM 'NATIVE_REASONING_NOT_INDEPENDENT_ATTESTATION'
       OR ctx->'write_authorized' IS DISTINCT FROM 'false'::jsonb
       OR ctx->'semantic_qualification_pending' IS DISTINCT FROM 'true'::jsonb
    THEN RETURN 'SCOPE_EXPANSION_DECISION_CONTEXT_INVALID'; END IF;

    SELECT * INTO scope_parent FROM public.lf_operation_execution
      WHERE execution_id=ctx->>'parent_execution_id';
    IF NOT FOUND OR scope_parent.operation_code IS DISTINCT FROM 'EJECUCION_PERFIL_LF'
       OR scope_parent.status IS DISTINCT FROM 'IN_PROGRESS'
       OR scope_parent.target_code IS DISTINCT FROM e.target_code
       OR scope_parent.manifest->'read_only' IS DISTINCT FROM 'true'::jsonb
       OR scope_parent.manifest->'no_write' IS DISTINCT FROM 'true'::jsonb
       OR scope_parent.manifest->'promotion_allowed' IS DISTINCT FROM 'false'::jsonb
       OR scope_parent.manifest->'automatic_impact' IS DISTINCT FROM 'false'::jsonb
       OR scope_parent.manifest->'governed_repair_write' IS DISTINCT FROM 'false'::jsonb
       OR scope_parent.manifest#>'{executor_admission_receipt,admitted}' IS DISTINCT FROM 'true'::jsonb
       OR scope_parent.manifest#>>'{executor_admission_receipt,profile_code}' IS DISTINCT FROM e.target_code
    THEN RETURN 'SCOPE_EXPANSION_PARENT_AUTHORITY_INVALID'; END IF;
    scope_route := scope_parent.manifest->'router_profile_handoff';
    scope_receipt := scope_route->'router_authorization_receipt';
    IF scope_route->>'profile_code' IS DISTINCT FROM e.target_code
       OR scope_route->>'request_sha256' IS DISTINCT FROM ctx->>'request_sha256'
       OR scope_route->'profile_execution_allowed' IS DISTINCT FROM 'true'::jsonb
       OR scope_route->'effect_authority' IS DISTINCT FROM 'false'::jsonb
       OR scope_route#>>'{semantic_result,decision}' IS DISTINCT FROM 'RESOLVED'
       OR scope_route#>>'{semantic_result,request_sha256}' IS DISTINCT FROM ctx->>'request_sha256'
       OR NOT coalesce(scope_route#>'{semantic_result,allowed_scope}' ? e.target_code,false)
       OR coalesce(scope_route#>'{semantic_result,excluded_target_refs}' ? e.target_code,false)
       OR nullif(btrim(scope_route->>'literal_request'),'') IS NULL
       OR scope_route#>>'{semantic_request,literal_request}' IS DISTINCT FROM scope_route->>'literal_request'
       OR scope_receipt->>'schema_version' IS DISTINCT FROM 'LF_ROUTER_PROFILE_AUTHORIZATION_RECEIPT_V1'
       OR scope_receipt->>'profile_code' IS DISTINCT FROM e.target_code
       OR scope_receipt->>'request_sha256' IS DISTINCT FROM ctx->>'request_sha256'
       OR scope_receipt->'profile_execution_allowed' IS DISTINCT FROM 'true'::jsonb
       OR scope_receipt->'effect_authority' IS DISTINCT FROM 'false'::jsonb
       OR scope_receipt->>'gate2_semantic_receipt_sha256' IS DISTINCT FROM scope_route#>>'{semantic_result,semantic_receipt_sha256}'
    THEN RETURN 'SCOPE_EXPANSION_PARENT_AUTHORITY_INVALID'; END IF;

    IF NOT EXISTS (
      SELECT 1 FROM public.lf_skill_invocation_v1 i
      WHERE i.skill_run_id=ctx->>'skill_run_id' AND i.skill_code='PROFILE_UPDATE_APPLY'
        AND i.status='COMPLETED' AND i.parent_execution_id=scope_parent.execution_id
        AND i.child_execution_id=e.execution_id AND i.profile_code=e.target_code
    ) OR NOT EXISTS (
      SELECT 1 FROM public.lf_profile_write_authority_v1 a
      WHERE a.profile_code=e.target_code AND a.operation_code=e.operation_code
        AND a.status='ACTIVE' AND a.self_update_allowed IS TRUE
    ) THEN RETURN 'SCOPE_EXPANSION_SKILL_AUTHORITY_INVALID'; END IF;

    scope_review := p_payload->'scope_expansion_review';
    IF jsonb_typeof(scope_review) IS DISTINCT FROM 'object'
       OR scope_review->>'mode' IS DISTINCT FROM 'GPT_NATIVE_CURRENT_CONTEXT'
       OR scope_review->>'case_id' IS DISTINCT FROM ctx->>'case_id'
       OR scope_review->>'case_sha256' IS DISTINCT FROM ctx->>'case_sha256'
       OR scope_review->>'request_sha256' IS DISTINCT FROM ctx->>'request_sha256'
       OR length(coalesce(btrim(scope_review->>'necessity'),'')) < 12
       OR length(coalesce(btrim(scope_review->>'architecture_fit'),'')) < 12
    THEN RETURN 'SCOPE_EXPANSION_REVIEW_INCOMPLETE'; END IF;
  ELSIF v_governed THEN
    measured := recorded.evidence_payload->'proof';
    IF decision='UPDATE' AND measured->>'decision' IS DISTINCT FROM 'UPDATE_REQUIRED' THEN
      RETURN 'EVOLUTION_UPDATE_BASIS_UNVERIFIED';
    END IF;
    IF decision='NO_CHANGE' AND (
       measured->>'decision' IS DISTINCT FROM 'NO_UPDATE_REQUIRED'
       OR measured#>>'{operational,status}'='UNMEASURED'
       OR coalesce(measured#>'{operational,unmeasured_cases}','[]'::jsonb) <> '[]'::jsonb
       OR coalesce(measured#>'{operational,problems}','[]'::jsonb) <> '[]'::jsonb
    ) THEN RETURN 'EVOLUTION_NO_CHANGE_EVIDENCE_INCOMPLETE'; END IF;
  END IF;
  RETURN NULL;
END;
$function$;
