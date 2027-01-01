-- #6045 F/T04. Optional policy discovery, never a skill or runtime grant.
-- Apply only through the migration Train. The existing semantic selector retains NONE.
DO $migration$
DECLARE
  discovery_fn constant regprocedure := 'public.lf_profile_policy_deterministic_discovery_v1(text,text,text,text,text)'::regprocedure;
  discovery_src text := pg_get_functiondef(discovery_fn);
  policy_fn constant regprocedure := 'public.lf_profile_policy_selection_prepare_v1(text)'::regprocedure;
  skill_fn constant regprocedure := 'public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)'::regprocedure;
  policy_src text := pg_get_functiondef(policy_fn);
  skill_src text := pg_get_functiondef(skill_fn);
  before_acl jsonb;
  failures text[] := '{}';
BEGIN
  IF encode(sha256(convert_to(discovery_src,'UTF8')),'hex') <> 'df6d47e4c78e73c441643bc1a37944d7fc7a1db853c396e6cd9cd41f65576e9e'
    THEN failures:=array_append(failures,'POLICY_DISCOVERY_DRIFT'); END IF;
  IF encode(sha256(convert_to(policy_src,'UTF8')),'hex') <> '203ef816cdd1eda96e9ed0e60ad8bd9887de4036ecd75755d1e5e370b81be376'
    THEN failures:=array_append(failures,'POLICY_PREPARE_DRIFT'); END IF;
  IF encode(sha256(convert_to(skill_src,'UTF8')),'hex') <> '3924099b46363347c3a3848e63cc0eba8e867d6ba8fdd902d4cd023d6cb33953'
    THEN failures:=array_append(failures,'SKILL_PREPARE_DRIFT'); END IF;
  IF EXISTS (SELECT FROM private.lf_reusable_policy_registry_v1 WHERE policy_code='LF-IG-OBJECT-REVIEW-V1')
    THEN failures:=array_append(failures,'POLICY_ALREADY_PRESENT'); END IF;
  IF cardinality(failures)>0 THEN
    RAISE EXCEPTION 'IG_PROPOSAL_PREFLIGHT %',failures USING HINT='Check current revision and policy. Never replace a prior decision.';
  END IF;

  SELECT jsonb_object_agg(oid, to_jsonb(proacl)) INTO before_acl FROM pg_proc WHERE oid IN (discovery_fn,policy_fn,skill_fn);

  -- Only the recommendation is current after installation. This row has no
  -- subscription, handler, permission, automatic invocation or normative effect.
  INSERT INTO private.lf_reusable_policy_registry_v1
    (policy_code,status,required,business_scope,channel_scope,capabilities_any,
     asset_types_any,action_families_any,semantic_descriptor,execution_constraints,source_ref)
  VALUES ('LF-IG-OBJECT-REVIEW-V1','VIGENTE',false,
    ARRAY['LF','SALY'], ARRAY['PRODUCTO','OPERACIONES','PROGRAMACION'],
    ARRAY['DATA_ANALYSIS','PROCESS_ANALYSIS','SECURITY_ANALYSIS','QUALITY_REVIEW','PRODUCT_DEFINITION'],
    ARRAY['MODULE','PROCESS','FLOW','API'],
    ARRAY['REVIEW','REVISAR','EVALUATE','EVALUAR','VALIDATE','VALIDAR','ANALYZE','ANALIZAR',
      'REVISAR REGLAS','REVISAR ENTRADAS','REVISAR CONTRATOS','VALIDAR FUENTES',
      'VALIDAR INSUMOS','VALIDAR CONTRATOS','ANALIZAR DEPENDENCIAS','EVALUAR IMPACTO','EVALUACIÓN FUNCIONAL',
      'IDENTIFICAR PRODUCTORES','VERIFICAR PROCEDENCIA','COMPLETAR GUARDAS'],
    'Proponer Input Governance si la decisión depende de entradas, vigencia, productores o contratos del objeto. Justificar NONE si la tarea no los requiere. Resolver la fuente y verificar el recibo del mismo objeto antes de alegar cobertura.',
    '["INPUT_GOVERNANCE","INPUT_GOVERNANCE_OBJECT_V1","RULE_REVIEW","PROPOSAL_ONLY","TASK_FAMILY_PAIR","NO_RUNTIME_AUTHORITY","NO_SCREEN_FALLBACK"]',
    'supabase://public.fn_input_governance_execute(jsonb,text,uuid)');

  -- Structured parent intents may use a two-word family followed by a subject.
  -- Opt in only for optional policies. Never inspect the literal request.
  discovery_src:=replace(discovery_src,
    'OR v_action_family=ANY(p.action_families_any))',
    $family$OR v_action_family=ANY(p.action_families_any)
      OR (NOT p.required AND p.execution_constraints ? 'TASK_FAMILY_PAIR'
          AND split_part(v_action_family,' ',2)<>''
          AND (split_part(v_action_family,' ',1)||' '||split_part(v_action_family,' ',2))
              =ANY(p.action_families_any)))$family$);

  -- Legacy runs keep the original shortlist and digest. Do not rely on the
  -- existing LF business default when the parent has not supplied a business.
  policy_src:=replace(policy_src,'  d jsonb;', '  d jsonb; valid_target text;');
  policy_src:=replace(policy_src, $anchor$  RETURN jsonb_build_object(
    'schema_version','LF_PROFILE_POLICY_SEMANTIC_REQUEST_V1'$anchor$, $policy$
  SELECT h#>>'{scope,target_type}' INTO valid_target
    FROM private.lf_reusable_policy_registry_v1 r
    JOIN public.lf_profile_selector_policy_v1 sp ON sp.profile_code=e.target_code
   WHERE r.policy_code='LF-IG-OBJECT-REVIEW-V1' AND r.status='VIGENTE' AND e.started_at>=r.updated_at
     AND h->>'operation_code'=e.operation_code AND h->>'profile_code'=e.target_code
     AND h->'profile_execution_allowed'='true'::jsonb
     AND nullif(btrim(h#>>'{scope,target_type}'),'') IS NOT NULL
     AND h#>>'{scope,target_type}' NOT IN ('PANTALLA','SCREEN')
     AND h->>'business'=ANY(r.business_scope) AND h->>'channel'=ANY(sp.channels)
     AND public.lf_profile_execution_source_eligibility_v1(e.target_code)->'eligible'='true'::jsonb
     AND NOT EXISTS (SELECT FROM public.lf_operation_execution_steps s
         WHERE s.execution_id=e.execution_id AND s.step_id='input_validate'
           AND s.status='STEP_PASS_WITH_EVIDENCE'
           AND s.evidence_payload#>>'{resolved_scope,target_type}' IS DISTINCT FROM h#>>'{scope,target_type}');
  IF (valid_target IS NULL OR valid_target<>upper(valid_target)) AND d->'candidate_policies' @> '[{"policy_code":"LF-IG-OBJECT-REVIEW-V1"}]'::jsonb THEN
    SELECT d || jsonb_build_object('candidate_policies',kept,'candidate_count',jsonb_array_length(kept),
             'candidate_set_sha256',encode(extensions.digest(convert_to(kept::text,'UTF8'),'sha256'),'hex'))
    INTO d FROM (SELECT coalesce(jsonb_agg(item ORDER BY pos),'[]'::jsonb) kept
      FROM jsonb_array_elements(d->'candidate_policies') WITH ORDINALITY AS c(item,pos)
      WHERE item->>'policy_code'<>'LF-IG-OBJECT-REVIEW-V1') retained;
  END IF;

  RETURN (CASE WHEN valid_target IS NOT NULL THEN jsonb_build_object('task_target_type',valid_target)
      ELSE '{}'::jsonb END) || jsonb_build_object(
    'schema_version','LF_PROFILE_POLICY_SEMANTIC_REQUEST_V1'$policy$);

  -- Use the persisted handoff, never a keyword or client-supplied task.
  -- The bridge propagates content_findings even when no skill is selected.
  skill_src:=replace(skill_src, 'DECLARE v_required jsonb', $decl$DECLARE
 v_policy_request jsonb; v_proposal jsonb; v_current_scope boolean:=false;
 v_scoped_out boolean:=false;
 v_required jsonb$decl$);
  skill_src:=replace(skill_src, ' FOR r IN SELECT * FROM jsonb_to_recordset(v_resolution', $ctx$
 IF v_ctx->>'step'='40' AND v_input#>>'{scope,target_type}' NOT IN ('PANTALLA','SCREEN')
    AND v_input->>'profile_code'=p_profile_code AND v_input->>'request_text'=v_ctx->>'request_text'
    AND v_input->>'consumer'='CONTEXT_PACK' THEN
   SELECT true INTO v_current_scope
   FROM public.lf_operation_execution e
   CROSS JOIN LATERAL (SELECT e.manifest->'router_profile_handoff' h) parent
   WHERE e.execution_id=v_input->>'execution_id' AND e.status='IN_PROGRESS'
     AND e.operation_code='EJECUCION_PERFIL_LF' AND e.target_type='PERFIL' AND e.target_code=p_profile_code
     AND h->>'profile_code'=e.target_code AND h->>'channel'=p_channel
     AND h->>'literal_request'=v_ctx->>'request_text'
     AND h#>>'{scope,target_type}'=v_input#>>'{scope,target_type}'
     AND h->>'operation_code'=e.operation_code;
   IF v_current_scope THEN
     v_policy_request:=public.lf_profile_policy_selection_prepare_v1(v_input->>'execution_id');
     v_current_scope:=(v_policy_request->>'task_target_type'=v_input#>>'{scope,target_type}') IS TRUE;
     SELECT item INTO v_proposal FROM jsonb_array_elements(v_policy_request->'candidate_policies') item
     WHERE v_current_scope AND v_policy_request->>'status'='READY' AND v_policy_request->>'profile_code'=p_profile_code
       AND item->>'policy_code'='LF-IG-OBJECT-REVIEW-V1' AND item->'required'='false'::jsonb;
   END IF;
 END IF;
 FOR r IN SELECT * FROM jsonb_to_recordset(v_resolution$ctx$);
  skill_src:=replace(skill_src,'catalog_status text,effect text,catalog_operation text,',
    'applicability_contract jsonb,catalog_status text,effect text,catalog_operation text,');
  skill_src:=replace(skill_src, '   IF EXISTS(SELECT 1 FROM unnest(r.input_required)', $scope$
   IF v_current_scope AND r.selection_mode='SEMANTIC_OPTIONAL'
      AND r.applicability_contract ? 'target_types'
      AND NOT ((r.applicability_contract->'target_types') ? upper(v_input#>>'{scope,target_type}')) THEN
     v_unavailable:=v_unavailable||jsonb_build_array(jsonb_build_object(
       'skill_code',r.skill_code,'reason','TARGET_TYPE_NOT_APPLICABLE','step','40'));
     v_scoped_out:=true;
     CONTINUE;
   END IF;
   IF EXISTS(SELECT 1 FROM unnest(r.input_required)$scope$);
  -- Removing an inapplicable entry must never auto-select its neighbour.
  skill_src:=replace(skill_src,'IF jsonb_array_length(v_candidates)=1 AND',
    'IF NOT v_scoped_out AND jsonb_array_length(v_candidates)=1 AND');
  skill_src:=replace(skill_src,'(jsonb_array_length(v_candidates)>1 OR',
    '((v_scoped_out AND jsonb_array_length(v_candidates)=1) OR jsonb_array_length(v_candidates)>1 OR');
  skill_src:=replace(skill_src, ' -- Projection only:', $finding$
 IF v_proposal IS NOT NULL THEN
   v_findings:=v_findings||jsonb_build_array(jsonb_build_object(
     'finding_code','INPUT_GOVERNANCE_PROPOSED','target_type',v_input#>>'{scope,target_type}',
     'execution_id',v_policy_request->>'execution_id','profile_code',p_profile_code,
     'policy',v_proposal,'candidate_set_sha256',v_policy_request->>'candidate_set_sha256',
     'remediation_action','REVIEW_INPUT_GOVERNANCE_APPLICABILITY',
     'effect_authority',false,'production_authorized',false,'continuation_allowed',true));
 END IF;
 -- Projection only:$finding$);
  IF position('TASK_FAMILY_PAIR' in discovery_src)=0 OR position('task_target_type' in policy_src)=0
     OR position('INPUT_GOVERNANCE_PROPOSED' in skill_src)=0 THEN
    RAISE EXCEPTION 'IG_PROPOSAL_ANCHOR_MISSING'; END IF;
  EXECUTE discovery_src;
  EXECUTE policy_src;
  EXECUTE skill_src;
  IF pg_get_functiondef(discovery_fn) IS DISTINCT FROM discovery_src
    OR pg_get_functiondef(policy_fn) IS DISTINCT FROM policy_src
    OR pg_get_functiondef(skill_fn) IS DISTINCT FROM skill_src
    OR before_acl IS DISTINCT FROM (SELECT jsonb_object_agg(oid,to_jsonb(proacl)) FROM pg_proc WHERE oid IN (discovery_fn,policy_fn,skill_fn))
  THEN RAISE EXCEPTION 'IG_PROPOSAL_DEFINITION_OR_ACL_DRIFT'; END IF;
END
$migration$;
