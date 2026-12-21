-- ACTUALIZACION_PERFIL_LF: versioned contract, classifications and input graph.
-- Only the existing Train may archive and replace the current contract.
BEGIN;
DO $activation$
DECLARE
  op CONSTANT text := 'ACTUALIZACION_PERFIL_LF';
  old_code CONSTANT text := 'CONTRACT-ACTUALIZACION-PERFIL-LF-v0.1';
  old_rev CONSTANT text := '4577a20eeeae100da236d5a3ed16e1153065fbcf60bd96ecd45ce46747d619a8';
  new_rev CONSTANT text := '4b76ee02e4fd3a84d46369b2c63018c8292fca13b5e1953337b627d653b290d3';
  cfg CONSTANT jsonb := $scope${
  "mode": "REUSE_GOVERNED",
  "enabled": true,
  "reuse_targets": [
    "PERFIL-PROCESS-ARCHITECT-LF"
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
  "classification_version": 1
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
            "profiles/process_architect/",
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
            "skills/profile_creator/operational_cases/process_architect/",
            "profiles/process_architect/evals/",
            "profiles/process_architect/fixtures/"
          ]
        }
      ],
      "target": "PERFIL-PROCESS-ARCHITECT-LF",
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
        "profiles/process_architect/evals/",
        "profiles/process_architect/fixtures/"
      ],
      "requires_fresh_judge": true,
      "require_complete_dependencies": true,
      "excluded_when_contract_pins_unchanged": [
        "sandbox/lf_contract_gate_test/profile_update_contract/",
        "sandbox/lf_contract_gate_test/changesets/lf-profile-update-contract-v03.json"
      ]
    },
    "preserve_profile_slug": true,
    "candidate_branch_write": true,
    "preserve_codigo_activo": true,
    "github_readback_required": true,
    "harness_reuse_scope_sha256": "187287dcaeb80e583858e39eef7514429aaaf775baa584f583588537f20fa43e",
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
  "contract_sha": "65742253b337dde8bd509cff2371bc633c0e3d29337908a1392b0e0d8bb1cdd1",
  "contract_code": "CONTRACT-ACTUALIZACION-PERFIL-LF-v0.3",
  "contract_path": "public.lf_operation_contracts/ACTUALIZACION_PERFIL_LF/CONTRACT-ACTUALIZACION-PERFIL-LF-v0.3",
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
  ]
}$spec$;
  steps CONSTANT jsonb := $plan$[
    {"step_id":"init_execution","effect_class":"EFFECT","never_reuse":true,"inputs":["REQUEST"]},
    {"step_id":"router","effect_class":"DETERMINISTIC_READ","never_reuse":true,"inputs":["REQUEST"]},
    {"step_id":"profile_resolve","effect_class":"DETERMINISTIC_READ","never_reuse":true,"inputs":["router"]},
    {"step_id":"baseline_read","effect_class":"DETERMINISTIC_READ","never_reuse":true,"inputs":["profile_resolve","SOURCE_REVISION"]},
    {"step_id":"method_selection","effect_class":"AUTHORIZATION","never_reuse":true,"inputs":["baseline_read","REQUEST"]},
    {"step_id":"evolution_decision","effect_class":"AUTHORIZATION","never_reuse":true,"inputs":["baseline_read","method_selection","REQUEST"]},
    {"step_id":"change_scope","effect_class":"COGNITIVE_RESULT","never_reuse":false,"inputs":["REQUEST","baseline_read","method_selection","evolution_decision"]},
    {"step_id":"regression_plan","effect_class":"COGNITIVE_RESULT","never_reuse":false,"inputs":["REQUEST","baseline_read","change_scope"]},
    {"step_id":"pre_write_execution_binding_gate","effect_class":"AUTHORIZATION","never_reuse":true,"inputs":["ALL_PRIOR"]},
    {"step_id":"github_write","effect_class":"EFFECT","never_reuse":true,"inputs":["pre_write_execution_binding_gate","change_scope"]},
    {"step_id":"github_readback","effect_class":"DETERMINISTIC_READ","never_reuse":true,"inputs":["github_write","CANDIDATE_TREE"]},
    {"step_id":"deterministic_validation","effect_class":"DETERMINISTIC_READ","never_reuse":true,"inputs":["github_readback","regression_plan","CANDIDATE_TREE"]},
    {"step_id":"semantic_judge","effect_class":"AUTHORIZATION","never_reuse":true,"inputs":["deterministic_validation","change_scope","CANDIDATE_TREE"]},
    {"step_id":"regression_after","effect_class":"DETERMINISTIC_READ","never_reuse":true,"inputs":["semantic_judge","regression_plan","CANDIDATE_TREE"]},
    {"step_id":"post_merge_reconcile","effect_class":"EFFECT","never_reuse":true,"inputs":["github_readback","regression_after","CANDIDATE_TREE"]},
    {"step_id":"close","effect_class":"EFFECT","never_reuse":true,"inputs":["ALL_PRIOR"]},
    {"step_id":"report_output","effect_class":"EFFECT","never_reuse":true,"inputs":["ALL_PRIOR"]}
  ]$plan$;
  actor text;
  actual jsonb;
  failures text[] := '{}';
BEGIN
  SELECT e.execution_id INTO STRICT actor
    FROM public.lf_operation_execution e
    WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
      AND e.status='IN_PROGRESS' AND e.manifest->>'producer'='lf-migration-merge-train'
      AND e.target_code ~ '^[0-9]{14}_lf_profile_update_differential_v03$'
      AND e.target_path='supabase/migrations/'||e.target_code||'.sql';
  PERFORM 1 FROM public.lf_operation_registry WHERE operation_code=op FOR UPDATE;
  PERFORM 1 FROM public.lf_operation_contracts WHERE operation_code=op FOR UPDATE;
  IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM old_rev THEN
    failures:=array_append(failures,'BASE_CHANGED: reproject the contract against the live revision');
  END IF;
  IF EXISTS(SELECT 1 FROM public.lf_operation_contracts WHERE operation_code=op AND contract_code=spec->>'contract_code')
    OR EXISTS(SELECT 1 FROM private.lf_harness_shadow_scope_v1 WHERE operation_code=op)
    OR EXISTS(SELECT 1 FROM private.lf_harness_step_class_v1 WHERE operation_code=op AND classification_version=1)
    OR EXISTS(SELECT 1 FROM private.lf_harness_step_edges_v1 WHERE operation_code=op AND dependency_version=2) THEN
    failures:=array_append(failures,'VERSION_IN_USE: reconcile the existing version before retrying');
  END IF;
  IF private.lf_sha256_jsonb_v1(spec-'contract_sha') IS DISTINCT FROM spec->>'contract_sha'
    OR private.lf_sha256_jsonb_v1(cfg) IS DISTINCT FROM spec#>>'{allowed,harness_reuse_scope_sha256}' THEN
    failures:=array_append(failures,'DIGEST_MISMATCH: regenerate both projections');
  END IF;
  IF (SELECT jsonb_agg(step_id ORDER BY coalesce(execution_order,step_order),step_id)
        FROM public.lf_operation_step_contracts WHERE operation_code=op AND status='ACTIVE_ENFORCEMENT')
      IS DISTINCT FROM (SELECT jsonb_agg(value->>'step_id' ORDER BY ord) FROM jsonb_array_elements(steps) WITH ORDINALITY t(value,ord))
    OR (SELECT count(*) FROM public.lf_operation_step_judge_bindings WHERE operation_code=op AND status='ACTIVE_ENFORCEMENT')<>17 THEN
    failures:=array_append(failures,'STEP_DRIFT: reconcile step order and judge coverage');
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
  INSERT INTO private.lf_harness_step_class_v1
    (operation_code,classification_version,classified_for_revision_sha256,step_id,effect_class,
     never_reuse,dependency_mode,rationale)
  SELECT op,1,new_rev,s.step_id,s.effect_class,s.never_reuse,'DECLARED',
         CASE WHEN s.never_reuse THEN 'Fresh read, authority or effect on every execution'
              ELSE 'Only a verified matching input set can be proposed to a fresh judge' END
    FROM jsonb_to_recordset(steps) s(step_id text,effect_class text,never_reuse boolean);
  INSERT INTO private.lf_harness_step_edges_v1
    (operation_code,dependency_version,step_id,input_kind,depends_on_step_id,derivation)
  SELECT op,2,s.step_id,CASE WHEN ref.step_id IS NULL THEN i.kind ELSE 'STEP' END,ref.step_id,'INFERRED_SEMANTIC'
  FROM jsonb_to_recordset(steps) s(step_id text,inputs jsonb)
  CROSS JOIN LATERAL jsonb_array_elements_text(s.inputs) i(kind)
  LEFT JOIN jsonb_to_recordset(steps) ref(step_id text) ON ref.step_id=i.kind;
  INSERT INTO private.lf_harness_shadow_scope_v1
    (operation_code,enabled,classification_version,dependency_version,normalization_version,input_locators,mode,reuse_targets)
  VALUES(op,true,1,2,3,cfg->'input_locators',cfg->>'mode',ARRAY(SELECT jsonb_array_elements_text(cfg->'reuse_targets')));
  SELECT to_jsonb(s)-'updated_at' INTO STRICT actual FROM private.lf_harness_shadow_scope_v1 s WHERE operation_code=op;
  IF actual IS DISTINCT FROM cfg OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM new_rev
    OR (SELECT count(*) FROM private.lf_harness_step_edges_v1 WHERE operation_code=op AND dependency_version=2)<>36
    OR (SELECT count(*) FROM private.lf_harness_step_class_v1 WHERE operation_code=op AND classification_version=1 AND NOT never_reuse)<>2
  THEN RAISE EXCEPTION 'READBACK_MISMATCH: compare scope, dependencies and projected revision before retry'; END IF;
END
$activation$;
COMMIT;
