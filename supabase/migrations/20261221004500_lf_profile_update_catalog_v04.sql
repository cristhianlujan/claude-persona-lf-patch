-- ACTUALIZACION_PERFIL_LF: versioned contract, classifications and input graph.
-- Only the existing Train may archive and replace the current contract.
BEGIN;
DO $activation$
DECLARE
  op CONSTANT text := 'ACTUALIZACION_PERFIL_LF';
  old_code CONSTANT text := 'CONTRACT-ACTUALIZACION-PERFIL-LF-v0.3';
  old_rev CONSTANT text := '4b76ee02e4fd3a84d46369b2c63018c8292fca13b5e1953337b627d653b290d3';
  new_rev CONSTANT text := '86ca0bd780c32c543f0754f080bc631a930dd44696d521683004006769c9524a';
  cfg CONSTANT jsonb := $scope${
  "mode": "REUSE_GOVERNED",
  "enabled": true,
  "reuse_targets": [
    "ACTIVE_PROFILE_CATALOG"
  ],
  "input_locators": {
    "MODEL_ID": [
      [
        "model_id"
      ]
    ],
    "EXECUTION_MODE": [
      [
        "execution_mode"
      ]
    ],
    "SOURCE_REVISION": [
      [
        "initial_main_revision"
      ]
    ]
  },
  "operation_code": "ACTUALIZACION_PERFIL_LF",
  "dependency_version": 2,
  "normalization_version": 3,
  "classification_version": 2
}$scope$;
  spec CONSTANT jsonb := $spec${
  "status": "ACTIVE_ENFORCEMENT",
  "allowed": {
    "asset_type": "PERFIL",
    "minimal_patch": true,
    "runtime_enable": false,
    "validated_mark": false,
    "asset_must_exist": true,
    "automatic_promotion": false,
    "differential_inputs": {
      "rules": [
        {
          "step": "change_scope",
          "depends": [],
          "prefixes": [
            "profiles/{slug}/",
            "scripts/lf_profile_update_run.py",
            "supabase/functions/run-creacion-perfil-lf/"
          ]
        },
        {
          "step": "regression_plan",
          "depends": [
            "change_scope"
          ],
          "prefixes": [
            "skills/profile_creator/operational_cases/{slug}/",
            "profiles/{slug}/evals/",
            "profiles/{slug}/fixtures/"
          ]
        }
      ],
      "binding": "VERIFIED_INTENT_SEPARATE_FROM_EXECUTION",
      "required": [
        "intent_sha256",
        "target",
        "repository",
        "path",
        "model",
        "mode",
        "contract_sha256",
        "method_sha256",
        "evolution_sha256",
        "dependency_map_sha256",
        "worker_sha256"
      ],
      "on_missing": "REBUILD",
      "source_revision": "AUDIT_ONLY_AFTER_VERIFIED_COMPLETE_INPUTS",
      "dependency_version": 2,
      "test_only_prefixes": [
        "profiles/{slug}/evals/",
        "profiles/{slug}/fixtures/"
      ],
      "requires_fresh_judge": true,
      "require_complete_dependencies": true,
      "excluded_when_contract_pins_unchanged": [
        "sandbox/lf_contract_gate_test/profile_update_contract/",
        "sandbox/lf_contract_gate_test/changesets/lf-profile-update-contract-v03.json"
      ],
      "target_source": "ACTIVE_PROFILE_CATALOG",
      "optional_test_prefixes": [
        "skills/profile_creator/operational_cases/{slug}/"
      ]
    },
    "preserve_profile_slug": true,
    "candidate_branch_write": true,
    "preserve_codigo_activo": true,
    "github_readback_required": true,
    "harness_reuse_scope_sha256": "09ba1438bd96dfbef0504ef24f4bb4c523f484483f4b68b8e592e0660f801a06",
    "merge_requires_explicit_user_approval": true
  },
  "blocked": [
    "profile_not_found",
    "ambiguous_profile",
    "create_new_profile",
    "write_before_execution_binding",
    "identity_change",
    "profile_slug_change",
    "runtime_enable",
    "validated_mark",
    "automatic_promotion",
    "merge_without_explicit_user_approval",
    "semantic_regression",
    "router_direct_divergence"
  ],
  "contract_code": "CONTRACT-ACTUALIZACION-PERFIL-LF-v0.4",
  "contract_path": "public.lf_operation_contracts/ACTUALIZACION_PERFIL_LF/CONTRACT-ACTUALIZACION-PERFIL-LF-v0.4",
  "operation_code": "ACTUALIZACION_PERFIL_LF",
  "required_after_write": [
    "github_readback_exact_head",
    "deterministic_validation_pass",
    "semantic_judge_pass",
    "regression_after_pass",
    "identity_preserved",
    "no_runtime_change",
    "no_automatic_promotion"
  ],
  "required_before_write": [
    "router_read",
    "exact_profile_resolved",
    "baseline_read",
    "change_scope_defined",
    "regression_plan_defined",
    "execution_bound_before_write",
    "pre_write_gate_passed"
  ],
  "contract_sha": "3208d6d77131e004e8355c26f66c52505e22cfd795b1b567d765454c87cf1c0e"
}$spec$;
  actor text;
  actual jsonb;
  failures text[] := '{}';
BEGIN
  SELECT e.execution_id INTO STRICT actor
    FROM public.lf_operation_execution e
    WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
      AND e.status='IN_PROGRESS' AND e.manifest->>'producer'='lf-migration-merge-train'
      AND e.target_code ~ '^[0-9]{14}_lf_profile_update_catalog_v04$'
      AND e.target_path='supabase/migrations/'||e.target_code||'.sql';
  PERFORM 1 FROM public.lf_operation_registry WHERE operation_code=op FOR UPDATE;
  PERFORM 1 FROM public.lf_operation_contracts WHERE operation_code=op FOR UPDATE;
  IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM old_rev THEN
    failures:=array_append(failures,'BASE_CHANGED: reproject the contract against the live revision');
  END IF;
  IF EXISTS(SELECT FROM private.lf_harness_step_class_v1 WHERE operation_code=op AND classification_version=2)
     OR NOT EXISTS(SELECT FROM private.lf_harness_shadow_scope_v1 s WHERE operation_code=op AND private.lf_sha256_jsonb_v1(to_jsonb(s)-'updated_at')='187287dcaeb80e583858e39eef7514429aaaf775baa584f583588537f20fa43e') THEN
    failures:=array_append(failures,'SCOPE_DRIFT: recheck the live scope and classification versions');
  END IF;
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE proname='lf_profile_update_begin_v1' AND pronamespace='public'::regnamespace) IS DISTINCT FROM '4e93dc7cd094c1d6a64b427195ca4021926374ec9dc02c480ab0456652c2d4d2' THEN
    failures:=array_append(failures,'lf_profile_update_begin_v1: rebase on the active function');
  END IF;
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE proname='lf_harness_build_identity_v1' AND pronamespace='private'::regnamespace) IS DISTINCT FROM '8cfeea835d89b53093811bc9974664a42c0ea6822407c463508357f12c3a1c1c' THEN
    failures:=array_append(failures,'lf_harness_build_identity_v1: rebase on the active function');
  END IF;
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE proname='lf_harness_reuse_scope_allowed_v1' AND pronamespace='private'::regnamespace) IS DISTINCT FROM 'b5cd86d3eb509c046b6728052810b7de9caa44cb3d9390c73a584d41127e57c0' THEN
    failures:=array_append(failures,'lf_harness_reuse_scope_allowed_v1: rebase on the active function');
  END IF;
  IF private.lf_sha256_jsonb_v1(spec-'contract_sha') IS DISTINCT FROM spec->>'contract_sha'
    OR private.lf_sha256_jsonb_v1(cfg) IS DISTINCT FROM spec#>>'{allowed,harness_reuse_scope_sha256}' THEN
    failures:=array_append(failures,'DIGEST_MISMATCH: regenerate both projections');
  END IF;
  IF cardinality(failures)>0 THEN RAISE EXCEPTION '%',array_to_string(failures,' | '); END IF;
  IF private.lf_operation_revision_archive_v1(op,old_rev,actor) IS DISTINCT FROM old_rev THEN
    RAISE EXCEPTION 'ARCHIVE_MISSING: verify Train provenance and previous revision';
  END IF;
  UPDATE public.lf_operation_contracts SET status='SUPERSEDED',updated_by_execution_id=actor
    WHERE operation_code=op AND contract_code=old_code AND status='ACTIVE_ENFORCEMENT';
  IF NOT FOUND THEN RAISE EXCEPTION 'BASE_MISSING: reread the active contract'; END IF;
  INSERT INTO public.lf_operation_contracts
   (operation_code,contract_code,contract_path,contract_sha,required_before_write,allowed,blocked,
    required_after_write,status,created_by_execution_id,updated_by_execution_id)
  VALUES(op,spec->>'contract_code',spec->>'contract_path',spec->>'contract_sha',spec->'required_before_write',
    spec->'allowed',spec->'blocked',spec->'required_after_write',spec->>'status',actor,actor);
  INSERT INTO private.lf_harness_step_class_v1(operation_code,classification_version,classified_for_revision_sha256,
   step_id,effect_class,destination_phase,facets,dependency_mode,parallel_group,parallel_condition,never_reuse,rationale)
  SELECT operation_code,2,new_rev,step_id,effect_class,destination_phase,facets,dependency_mode,parallel_group,parallel_condition,never_reuse,rationale
  FROM private.lf_harness_step_class_v1 WHERE operation_code=op AND classification_version=1 AND classified_for_revision_sha256=old_rev;
  UPDATE private.lf_harness_shadow_scope_v1 SET classification_version=2,
   reuse_targets=ARRAY(SELECT jsonb_array_elements_text(cfg->'reuse_targets')),updated_at=now() WHERE operation_code=op;
  IF (SELECT count(*) FROM private.lf_harness_step_class_v1 WHERE operation_code=op AND classification_version=2)<>17 THEN
    RAISE EXCEPTION 'CLASSIFICATION_DRIFT: recheck the 17 predecessor steps';
  END IF;
  SELECT to_jsonb(s)-'updated_at' INTO STRICT actual FROM private.lf_harness_shadow_scope_v1 s WHERE operation_code=op;
  IF actual IS DISTINCT FROM cfg OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM new_rev
    OR (SELECT count(*) FROM private.lf_harness_step_edges_v1 WHERE operation_code=op AND dependency_version=2)<>36
    OR (SELECT count(*) FROM private.lf_harness_step_class_v1 WHERE operation_code=op AND classification_version=2 AND NOT never_reuse)<>2
  THEN RAISE EXCEPTION 'READBACK_MISMATCH: compare scope, dependencies and projected revision before retry'; END IF;
END
$activation$;
CREATE OR REPLACE FUNCTION public.lf_profile_update_begin_v1(p_execution_id text, p_target_code text, p_target_repo text, p_target_path text, p_request_sha256 text, p_idempotency_key text, p_actor_execution_id text, p_manifest jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  admission jsonb;
  r jsonb;
  x public.lf_operation_execution%rowtype;
  st public.lf_operation_steps%rowtype;
  b public.lf_operation_step_judge_bindings%rowtype;
  oc public.lf_operation_contracts%rowtype;
  existing public.lf_operation_execution_steps%rowtype;
  route_count integer;
  contract_count integer;
  ep jsonb;
begin
  if btrim(coalesce(p_execution_id,''))=''
     or btrim(coalesce(p_target_code,''))=''
     or btrim(coalesce(p_target_repo,''))=''
     or btrim(coalesce(p_target_path,''))=''
     or coalesce(p_request_sha256,'') !~ '^[0-9a-f]{64}$'
     or btrim(coalesce(p_idempotency_key,''))=''
     or btrim(coalesce(p_actor_execution_id,''))=''
     or p_manifest is null
     or jsonb_typeof(p_manifest)<>'object' then
    raise exception 'LF_PROFILE_UPDATE_BEGIN_INPUT_INVALID';
  end if;
  if p_target_code !~ '^PERFIL-[A-Z0-9-]+$' then
    raise exception 'LF_PROFILE_UPDATE_TARGET_CODE_INVALID:%',p_target_code;
  end if;
  if p_target_repo <> 'cristhianlujan/claude-persona-lf-patch' then
    raise exception 'LF_PROFILE_UPDATE_REPO_INVALID';
  end if;
  if p_target_path !~ '^profiles/[A-Za-z0-9][A-Za-z0-9_./-]*$'
     or position('..' in p_target_path)>0 then
    raise exception 'LF_PROFILE_UPDATE_TARGET_PATH_INVALID';
  end if;

  select count(*) into route_count
  from public.lf_router_action_registry
  where asset_type='PERFIL'
    and action_code='PROFILE_UPDATE'
    and operation_code='ACTUALIZACION_PERFIL_LF'
    and status='ACTIVE'
    and write_allowed is true;
  if route_count<>1 then
    raise exception 'LF_PROFILE_UPDATE_ROUTE_NOT_ACTIVE:%',route_count;
  end if;

  if not exists(
    select 1
    from public.lf_operation_registry
    where operation_code='ACTUALIZACION_PERFIL_LF'
      and applies_to_asset_type='PERFIL'
      and lifecycle_state_code='OP_OPERATIONAL'
  ) then
    raise exception 'LF_PROFILE_UPDATE_OPERATION_NOT_OPERATIONAL';
  end if;

  select count(*) into contract_count
  from public.lf_operation_contracts
  where operation_code='ACTUALIZACION_PERFIL_LF'
    and status='ACTIVE_ENFORCEMENT';
  if contract_count<>1 then
    raise exception 'LF_PROFILE_UPDATE_CONTRACT_NOT_EXACT:%',contract_count;
  end if;
  select * into oc
  from public.lf_operation_contracts
  where operation_code='ACTUALIZACION_PERFIL_LF'
    and status='ACTIVE_ENFORCEMENT'
  limit 1;

  r:=public.fn_lf_operation_reserve_execution_v1(
    p_execution_id,
    'ACTUALIZACION_PERFIL_LF',
    'PERFIL',
    p_target_code,
    p_idempotency_key,
    p_request_sha256,
    p_actor_execution_id,
    p_target_repo,
    p_target_path,
    p_manifest || jsonb_build_object(
      'contract_code',oc.contract_code,
      'contract_sha',oc.contract_sha,
      'begin_rpc','lf_profile_update_begin_v1',
      'automatic_runtime_promotion',false
    )
  );

  select * into x
  from public.lf_operation_execution
  where execution_id=r->>'execution_id'
  for update;
  if not found
     or x.operation_code<>'ACTUALIZACION_PERFIL_LF'
     or x.target_type<>'PERFIL'
     or x.target_code is distinct from p_target_code
     or x.target_repo is distinct from p_target_repo
     or x.target_path is distinct from p_target_path
     or x.status<>'IN_PROGRESS' then
    raise exception 'LF_PROFILE_UPDATE_EXECUTION_BINDING_MISMATCH';
  end if;

  -- No qualification call here: this operation has no required qualification binding.

  select * into st
  from public.lf_operation_steps
  where operation_code='ACTUALIZACION_PERFIL_LF'
    and step_id='init_execution'
    and active=true;
  if not found then
    raise exception 'LF_PROFILE_UPDATE_INIT_STEP_NOT_ACTIVE';
  end if;

  select * into b
  from public.lf_operation_step_judge_bindings
  where operation_code='ACTUALIZACION_PERFIL_LF'
    and step_id='init_execution'
    and step_order=st.step_order
    and status='ACTIVE_ENFORCEMENT';
  if not found then
    raise exception 'LF_PROFILE_UPDATE_INIT_BINDING_NOT_ACTIVE';
  end if;

  select * into existing
  from public.lf_operation_execution_steps
  where execution_id=x.execution_id
    and step_order=st.step_order;
  if found then
    if existing.step_id='init_execution'
       and existing.status=b.clean_result_value then
      return r || jsonb_build_object(
        'init_step','ALREADY_RECORDED_IDEMPOTENT',
        'next_step','router'
      );
    end if;
    raise exception 'LF_PROFILE_UPDATE_INIT_STEP_CONFLICT';
  end if;

  -- Only a new update inside the contract's opt-in set is admitted here.
  -- The existing idempotent return above never repins historical work.
  IF (oc.allowed#>>'{differential_inputs,target}'=x.target_code OR
      (oc.allowed#>>'{differential_inputs,target_source}'='ACTIVE_PROFILE_CATALOG' AND EXISTS (SELECT FROM public.lf_activos a WHERE a.codigo_activo=x.target_code
      AND a.tipo_activo='PERFIL' AND a.archived_at IS NULL AND x.target_type='PERFIL'
      AND x.target_path ~ '^profiles/[a-z0-9][a-z0-9_]*/SKILL[.]md$'
      AND regexp_replace(rtrim(a.ruta_esperada,'/'),'/SKILL[.]md$','')||'/SKILL.md'=x.target_path)))
     AND x.manifest->>'contract_sha'=oc.contract_sha
     AND x.manifest->>'router_semantic_receipt_sha256' ~ '^[0-9a-f]{64}$' THEN
    admission:=public.lf_execution_admit_v1(x.execution_id);
    IF admission->>'outcome' IS DISTINCT FROM 'ADMITTED' THEN
      RAISE EXCEPTION 'LF_UPDATE_ADMISSION_FAILED:%',admission->>'code'
       USING HINT='Resolve the existing E1 admission finding and retry the same governed request.';
    END IF;
  END IF;
  ep:=jsonb_build_object(
    'execution_id_created',x.execution_id,
    'execution_row_created',true,
    'operation_code','ACTUALIZACION_PERFIL_LF',
    'target_type','PERFIL',
    'status',x.status,
    'target_code',p_target_code,
    'target_repo',p_target_repo,
    'target_path',p_target_path,
    'assertions_checked',jsonb_build_array(
      'execution_row_created',
      'operation_code_exact',
      'target_type_perfil',
      'status_in_progress'
    ),
    'hard_fails_checked','[]'::jsonb,
    'blocking_findings','[]'::jsonb,
    'return_to_worker_reasons','[]'::jsonb,
    'step_result',b.clean_result_value,
    'blocking_codes','[]'::jsonb,
    'mini_judge_code',b.judge_code,
    'mini_judge_result',b.clean_result_value,
    'recorded_by_rpc','lf_profile_update_begin_v1'
  );

  insert into public.lf_operation_execution_steps(
    execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,
    created_by_execution_id
  ) values(
    x.execution_id,st.step_order,'init_execution',b.clean_result_value,
    format('supabase://public/lf_operation_execution/%s',x.execution_id),
    ep,
    'Initialized transactionally by governed Profile Update begin RPC.',
    p_actor_execution_id
  );

  select * into existing
  from public.lf_operation_execution_steps
  where execution_id=x.execution_id
    and step_order=st.step_order
    and step_id='init_execution';
  if not found or existing.status<>b.clean_result_value then
    raise exception 'LF_PROFILE_UPDATE_BEGIN_READBACK_FAILED';
  end if;

  return r || jsonb_build_object(
    'init_step','RECORDED',
    'contract_code',oc.contract_code,
    'contract_sha',oc.contract_sha,
    'next_step','router'
  );
end;
$function$
;
CREATE OR REPLACE FUNCTION private.lf_harness_build_identity_v1(p_exec public.lf_operation_execution, p_scope private.lf_harness_shadow_scope_v1, p_step_id text, p_evidence jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_match jsonb; v_policy jsonb; v_sel jsonb; v_evo jsonb; v_bundle jsonb; v_projection jsonb;
 v_loc jsonb := p_scope.input_locators;
 v_class private.lf_harness_step_class_v1%ROWTYPE;
 v_contract jsonb; v_judge jsonb; v_ctx jsonb; v_rev text; v_source text := 'LIVE_CONTRACT'; v_verifiable boolean := true;
 v_worker_view jsonb; v_upstream jsonb := '{}'::jsonb; v_missing jsonb := '[]'::jsonb;
 v_dep_source text := 'DECLARED'; v_edge record; v_sha text; v_consumed jsonb; v_order integer; v_inputs jsonb;
BEGIN
 SELECT * INTO v_class FROM private.lf_harness_step_class_v1 c
  WHERE c.operation_code = p_exec.operation_code AND c.classification_version = p_scope.classification_version AND c.step_id = p_step_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'LF_HARNESS_STEP_UNCLASSIFIED:%', p_step_id; END IF;

 IF p_scope.mode='REUSE_GOVERNED' THEN
  -- Canonical admitted identity, not the Creator's historical resolver.
  -- Current contract read is safe only if its exact step hash matches the pin.
  v_rev:=(private.lf_execution_pin_current_v1(p_exec.execution_id,'OPERATION_REVISION')).pin_sha256;
  v_verifiable:=coalesce(v_rev ~ '^[0-9a-f]{64}$'
   AND v_rev=public.lf_operation_revision_sha256_v1(p_exec.operation_code)
   AND v_class.classified_for_revision_sha256=v_rev
   AND (private.lf_execution_pin_current_v1(p_exec.execution_id,'STEP_CONTRACT_SET')).pin_payload->'steps'->>p_step_id
      =private.lf_step_contract_set_v1(p_exec.operation_code)->>p_step_id
   AND private.lf_harness_reuse_scope_allowed_v1(p_exec,p_scope),false);
  v_source:=CASE WHEN v_verifiable THEN 'PINNED_REVISION' ELSE 'UNVERIFIABLE_REVISION' END;
 ELSE
 v_rev := private.lf_harness_manifest_locate_v1(p_exec.manifest, v_loc, 'OPERATION_REVISION');
 IF v_loc ? 'OPERATION_REVISION' THEN
  BEGIN
   v_ctx := public.lf_creator_pinned_context_v1(p_exec.execution_id);
  EXCEPTION WHEN OTHERS THEN v_ctx := NULL;
  END;
  IF v_ctx IS NOT NULL AND (v_rev IS NULL OR v_rev = v_ctx->>'revision_sha256') THEN
   v_rev := v_ctx->>'revision_sha256';
   SELECT st INTO v_contract FROM jsonb_array_elements(v_ctx #> '{revision_payload,steps}') st WHERE st->>'step_id' = p_step_id LIMIT 1;
   SELECT jd INTO v_judge FROM jsonb_array_elements(coalesce(v_ctx->'effective_judges', v_ctx #> '{revision_payload,judges}')) jd
    WHERE jd->>'judge_code' = v_contract->>'mini_judge_code' LIMIT 1;
   v_source := 'PINNED_REVISION';
  END IF;
  IF v_contract IS NULL THEN v_source := 'UNVERIFIABLE_REVISION'; v_verifiable := false; END IF;
 END IF;
 END IF;
 IF v_contract IS NULL THEN
  SELECT to_jsonb(c) INTO v_contract FROM public.lf_operation_step_contracts c
   WHERE c.operation_code = p_exec.operation_code AND c.step_id = p_step_id;
  SELECT to_jsonb(j) INTO v_judge FROM public.lf_operation_judges j
   WHERE j.operation_code = p_exec.operation_code AND j.judge_code = v_contract->>'mini_judge_code';
 END IF;
 IF v_contract IS NULL THEN RAISE EXCEPTION 'LF_HARNESS_CONTRACT_NOT_FOUND:%', p_step_id; END IF;

 v_worker_view := jsonb_build_object('step_id', p_step_id, 'purpose', v_contract->'purpose',
  'input_required', v_contract->'input_required', 'output_payload', v_contract->'output_payload',
  'pass_condition', v_contract->'pass_condition', 'block_condition', v_contract->'block_condition',
  'fail_condition', v_contract->'fail_condition', 'required_evidence_keys', v_contract->'required_evidence_keys',
  'resolver_ref', v_contract->'resolver_ref', 'execution_sql', v_contract->'execution_sql', 'blocking_code', v_contract->'blocking_code');

 SELECT coalesce(s.execution_order, -1) INTO v_order FROM public.lf_operation_steps s
  WHERE s.operation_code = p_exec.operation_code AND s.step_id = p_step_id;
 IF v_class.dependency_mode = 'OBSERVED_CONSUMPTION' THEN
  v_dep_source := 'OBSERVED_CONSUMPTION';
  v_consumed := CASE WHEN jsonb_typeof(p_evidence->'consumed_refs') = 'array' THEN p_evidence->'consumed_refs' ELSE '[]'::jsonb END;
  IF jsonb_array_length(v_consumed) = 0 OR EXISTS (
    SELECT 1 FROM jsonb_array_elements(v_consumed) r
    WHERE NOT EXISTS (SELECT 1 FROM private.lf_harness_step_class_v1 c JOIN public.lf_operation_steps s
       ON s.operation_code = c.operation_code AND s.step_id = c.step_id AND s.active IS TRUE
      WHERE c.operation_code = p_exec.operation_code AND c.classification_version = p_scope.classification_version
        AND c.step_id = CASE jsonb_typeof(r.value) WHEN 'string' THEN r.value #>> '{}' WHEN 'object' THEN r.value->>'step_id' END
        AND coalesce(s.execution_order, -1) < v_order)) THEN
   v_dep_source := 'CONSUMPTION_UNVERIFIABLE';
   v_missing := v_missing || '"consumed_refs:UNVERIFIABLE"'::jsonb;
  END IF;
 END IF;

 FOR v_edge IN
  SELECT e.input_kind, e.depends_on_step_id FROM private.lf_harness_step_edges_v1 e
   WHERE e.operation_code = p_exec.operation_code AND e.dependency_version = p_scope.dependency_version AND e.step_id = p_step_id
     AND v_class.dependency_mode <> 'OBSERVED_CONSUMPTION'
  UNION ALL
  SELECT 'STEP', CASE jsonb_typeof(r.value) WHEN 'string' THEN r.value #>> '{}' ELSE r.value->>'step_id' END
   FROM jsonb_array_elements(coalesce(v_consumed,'[]'::jsonb)) r
   WHERE v_dep_source = 'OBSERVED_CONSUMPTION'
 LOOP
  v_sha := NULL;
  IF v_edge.input_kind = 'STEP' THEN
   SELECT CASE WHEN a.outcome = 'CLEAN' THEN a.artifact_sha256 END INTO v_sha FROM private.lf_operation_step_attempts_v1 a
    WHERE a.execution_id = p_exec.execution_id AND a.step_id = v_edge.depends_on_step_id
    ORDER BY a.attempt_id DESC LIMIT 1;
   IF v_sha IS NULL THEN v_missing := v_missing || to_jsonb('step:' || v_edge.depends_on_step_id);
   ELSE v_upstream := v_upstream || jsonb_build_object('step:' || v_edge.depends_on_step_id, v_sha); END IF;
  ELSIF v_edge.input_kind = 'REQUEST' THEN
   IF p_exec.request_sha256 IS NULL THEN v_missing := v_missing || '"request"'::jsonb;
   ELSE v_upstream := v_upstream || jsonb_build_object('request', p_exec.request_sha256); END IF;
  ELSIF v_edge.input_kind IN ('CANDIDATE_TREE','SOURCE_REVISION') THEN
   v_sha := private.lf_harness_manifest_locate_v1(p_exec.manifest, v_loc, v_edge.input_kind);
   IF v_sha IS NULL THEN v_missing := v_missing || to_jsonb(lower(v_edge.input_kind));
   ELSE v_upstream := v_upstream || jsonb_build_object(lower(v_edge.input_kind), v_sha); END IF;
  ELSIF v_edge.input_kind = 'ALL_PRIOR' THEN
   IF v_dep_source = 'DECLARED' THEN v_dep_source := 'ALL_PRIOR'; END IF;
   SELECT v_upstream || coalesce(jsonb_object_agg('step:' || s.step_id, la.artifact_sha256) FILTER (WHERE la.artifact_sha256 IS NOT NULL), '{}'::jsonb),
          v_missing || coalesce(jsonb_agg(to_jsonb('step:' || s.step_id)) FILTER (WHERE la.artifact_sha256 IS NULL), '[]'::jsonb)
     INTO v_upstream, v_missing
     FROM public.lf_operation_steps s
     LEFT JOIN LATERAL (SELECT CASE WHEN a.outcome = 'CLEAN' THEN a.artifact_sha256 END AS artifact_sha256
       FROM private.lf_operation_step_attempts_v1 a
       WHERE a.execution_id = p_exec.execution_id AND a.step_id = s.step_id
       ORDER BY a.attempt_id DESC LIMIT 1) la ON true
    WHERE s.operation_code = p_exec.operation_code AND s.active IS TRUE AND coalesce(s.execution_order, -1) < v_order;
  END IF;
 END LOOP;

 v_inputs := jsonb_build_object('worker_contract_sha256', private.lf_canonical_sha256_v1(v_worker_view),
  'upstream', v_upstream,
  'execution_mode', private.lf_harness_manifest_locate_v1(p_exec.manifest, v_loc, 'EXECUTION_MODE'),
  'model_id', private.lf_harness_manifest_locate_v1(p_exec.manifest, v_loc, 'MODEL_ID'));
 IF p_scope.mode='REUSE_GOVERNED' THEN
  -- Separate canonical builds from historical pilot identities. Exact
  -- artifact target and classification/dependency identities travel in the hash.
  v_inputs:=v_inputs||jsonb_build_object('identity_basis','CANONICAL_EXECUTION_PINS',
   'operation_code',p_exec.operation_code,'target_type',p_exec.target_type,
   'target_code',p_exec.target_code,'target_repo',p_exec.target_repo,'target_path',p_exec.target_path,
   'classification_version',p_scope.classification_version,'dependency_version',p_scope.dependency_version,
   'normalization_version',p_scope.normalization_version);
 END IF;
 -- Differential matching is opt-in through the pinned updater contract and the
 -- verified measure. Keep raw upstream hashes for the independent claim guard.
 v_match := v_inputs;
 IF p_exec.operation_code='ACTUALIZACION_PERFIL_LF' AND p_scope.mode='REUSE_GOVERNED'
    AND (p_exec.target_code=ANY(p_scope.reuse_targets) OR p_scope.reuse_targets=ARRAY['ACTIVE_PROFILE_CATALOG']::text[]) AND v_class.effect_class='COGNITIVE_RESULT' AND NOT v_class.never_reuse THEN
  SELECT c.allowed->'differential_inputs' INTO v_policy FROM public.lf_operation_contracts c
   WHERE c.operation_code=p_exec.operation_code AND c.contract_code=p_exec.manifest->>'contract_code'
     AND c.contract_sha=p_exec.manifest->>'contract_sha' AND c.status='ACTIVE_ENFORCEMENT';
  SELECT s.evidence_payload INTO v_sel FROM public.lf_operation_execution_steps s
   JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=p_exec.operation_code
    AND b.step_id=s.step_id AND b.status='ACTIVE_ENFORCEMENT' AND s.status=b.clean_result_value
   WHERE s.execution_id=p_exec.execution_id AND s.step_id='method_selection';
  SELECT s.evidence_payload INTO v_evo FROM public.lf_operation_execution_steps s
   JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=p_exec.operation_code
    AND b.step_id=s.step_id AND b.status='ACTIVE_ENFORCEMENT' AND s.status=b.clean_result_value
   WHERE s.execution_id=p_exec.execution_id AND s.step_id='evolution_decision';
  v_bundle:=v_sel->'verified_update_inputs';
  v_projection:=v_bundle->'steps'->p_step_id;
  IF NOT coalesce(v_verifiable AND (v_policy->>'target'=p_exec.target_code OR
    (v_policy->>'target_source'='ACTIVE_PROFILE_CATALOG' AND p_scope.reuse_targets=ARRAY['ACTIVE_PROFILE_CATALOG']::text[]))
    AND v_policy->>'dependency_version'=p_scope.dependency_version::text
    AND v_policy->>'binding'='VERIFIED_INTENT_SEPARATE_FROM_EXECUTION'
    AND v_sel->>'server_trust_context_source'='run-creacion-perfil-lf'
    AND v_sel->'server_trust_context_valid'='true'::jsonb
    AND v_sel#>>'{server_trust_context,base_sha}'=p_exec.manifest->>'initial_main_revision'
    AND v_sel#>>'{server_trust_context,proof_sha256}'=v_sel->>'profile_assessment_sha256'
    AND v_evo->>'profile_assessment_sha256'=v_sel->>'profile_assessment_sha256'
    AND v_evo->>'decision'='UPDATE' AND v_evo->>'evolution_mode'='PATCH'
    AND NOT (v_evo ? 'scope_expansion_context')
    AND v_bundle->>'schema'='lf-profile-measured-inputs/v1'
    AND v_bundle->>'execution_id'=p_exec.execution_id
    AND v_bundle->>'revision'=p_exec.manifest->>'initial_main_revision'
    AND v_projection->>'contract_sha256'=p_exec.manifest->>'contract_sha'
    AND v_projection->>'target'=p_exec.target_code AND v_projection->>'repository'=p_exec.target_repo
    AND v_projection->>'path'=p_exec.target_path
    AND jsonb_typeof(v_policy->'required')='array'
    AND NOT EXISTS (SELECT FROM jsonb_array_elements_text(v_policy->'required') k
        WHERE nullif(trim(v_projection->>k),'') IS NULL OR jsonb_typeof(v_projection->k)<>'string'
           OR (right(k,7)='_sha256' AND v_projection->>k !~ '^[0-9a-f]{64}$'))
    AND (p_step_id<>'regression_plan' OR v_upstream ? 'step:change_scope'),false)
  THEN
   v_missing:=v_missing||'"VERIFIED_DIFFERENTIAL_INPUTS_REQUIRED"'::jsonb;
  ELSE
   v_inputs:=v_inputs||jsonb_build_object('model_id',v_projection->'model','execution_mode',v_projection->'mode',
    'verified_inputs',v_projection,'revision_pin',v_rev,'decision',v_evo->'decision','evolution_mode',v_evo->'evolution_mode');
   v_match:=v_inputs-'upstream';
   IF p_step_id='regression_plan' THEN
    v_match:=v_match||jsonb_build_object('scope_artifact',v_upstream->'step:change_scope');
   END IF;
  END IF;
 END IF;
 RETURN jsonb_build_object('build_sha256', private.lf_canonical_sha256_v1(v_match), 'build_inputs', v_inputs,
  'complete', jsonb_array_length(v_missing) = 0, 'missing', v_missing, 'dependency_source', v_dep_source,
  'contract_source', v_source, 'identity_verifiable', v_verifiable, 'operation_revision_sha256', v_rev,
  'contract', v_contract, 'judge', v_judge,
  'effect_class', v_class.effect_class, 'never_reuse', v_class.never_reuse, 'facets', v_class.facets);
END $function$
;
CREATE OR REPLACE FUNCTION private.lf_harness_reuse_scope_allowed_v1(p_exec public.lf_operation_execution, p_scope private.lf_harness_shadow_scope_v1)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE n bigint; h text;
BEGIN
 IF p_scope.enabled IS NOT TRUE OR p_scope.operation_code IS DISTINCT FROM p_exec.operation_code
  THEN RETURN false; END IF;
 IF p_exec.operation_code='ACTUALIZACION_PERFIL_LF' AND p_scope.mode='REUSE_GOVERNED'
    AND p_scope.reuse_targets=ARRAY['ACTIVE_PROFILE_CATALOG']::text[] THEN
   IF NOT EXISTS (SELECT FROM public.lf_activos a WHERE a.codigo_activo=p_exec.target_code
      AND a.tipo_activo='PERFIL' AND a.archived_at IS NULL AND p_exec.target_type='PERFIL'
      AND p_exec.target_path ~ '^profiles/[a-z0-9][a-z0-9_]*/SKILL[.]md$'
      AND regexp_replace(rtrim(a.ruta_esperada,'/'),'/SKILL[.]md$','')||'/SKILL.md'=p_exec.target_path) THEN RETURN false; END IF;
 ELSIF (p_exec.target_code=ANY(p_scope.reuse_targets)) IS NOT TRUE THEN RETURN false; END IF;
 IF p_scope.mode='REUSE_PILOT' THEN RETURN true; END IF;
 IF p_scope.mode IS DISTINCT FROM 'REUSE_GOVERNED' THEN RETURN false; END IF;
 -- No additional registry or caller-provided authority. The operation
 -- contract attests the complete scope, including versions and locators.
 h:=private.lf_sha256_jsonb_v1(to_jsonb(p_scope)-'updated_at');
 SELECT count(*) INTO n FROM public.lf_operation_contracts c
 WHERE c.operation_code=p_exec.operation_code AND c.status='ACTIVE_ENFORCEMENT'
   AND c.allowed->>'harness_reuse_scope_sha256'=h AND c.contract_sha ~ '^[0-9a-f]{64}$';
 RETURN n=1;
END $function$
;
COMMIT;
