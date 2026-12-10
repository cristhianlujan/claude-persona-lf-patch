-- Add exact criteria material to the existing private discovery envelope.
-- Register one additive Sandbox revision. Qualification and CURRENT are separate.
BEGIN;
DO $register$
DECLARE
  component constant text:='SANDBOX_CONSTRUCTION';
  prior constant text:='c6c4a478991e064830dc0a80166b42b53c59cbb7dce92115a50808c45749d426';
  revision constant text:='fda62accf79c1a507fd8d8034b1523cb09a453ca38048a7ac6e184f6d5c81c4d';
  contract_hash constant text:='d1c185d4db2a2bbf639819337b0e9850f688eb5a04de168e48cb725757f3050c';
  interface_hash constant text:='2bc60418f84c93e151cefd510d237abf361f6583a93ab6a1199fdac85ca5e6cb';
  interface_code constant text:='EVALUATION_CRITERIA_MATERIAL_V1';
  material jsonb:=$material${"schema_version":"LF_EVALUATION_CRITERIA_MATERIAL_V1","interface_code":"EVALUATION_CRITERIA_MATERIAL_V1","source":{"ref":"github://cristhianlujan/claude-persona-lf-patch@fa844a952c88da6edda05a90b0a7e55925b349cf/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json","git_blob_sha":"42e0a8e7c491f78dbb98d6ebe3d4ea8e853346ca","source_sha256":"983047322fa2b2a1398407fbe209d368ad33c318accd5ab768887f6555d76937"},"criteria":[{"criterion_ref":"C1","source_ref":"github://cristhianlujan/claude-persona-lf-patch@fa844a952c88da6edda05a90b0a7e55925b349cf/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json#/procedure/quality_standard/criterion_specs/0","methods":["github://cristhianlujan/claude-persona-lf-patch@fa844a952c88da6edda05a90b0a7e55925b349cf/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json#/procedure/native_evaluation_method"],"required_evidence":["github://cristhianlujan/claude-persona-lf-patch@fa844a952c88da6edda05a90b0a7e55925b349cf/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json#/procedure/quality_standard/criterion_specs/0/evidence"]},{"criterion_ref":"C2","source_ref":"github://cristhianlujan/claude-persona-lf-patch@fa844a952c88da6edda05a90b0a7e55925b349cf/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json#/procedure/quality_standard/criterion_specs/1","methods":["github://cristhianlujan/claude-persona-lf-patch@fa844a952c88da6edda05a90b0a7e55925b349cf/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json#/procedure/native_evaluation_method"],"required_evidence":["github://cristhianlujan/claude-persona-lf-patch@fa844a952c88da6edda05a90b0a7e55925b349cf/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json#/procedure/quality_standard/criterion_specs/1/evidence"]},{"criterion_ref":"C3","source_ref":"github://cristhianlujan/claude-persona-lf-patch@fa844a952c88da6edda05a90b0a7e55925b349cf/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json#/procedure/quality_standard/criterion_specs/2","methods":["github://cristhianlujan/claude-persona-lf-patch@fa844a952c88da6edda05a90b0a7e55925b349cf/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json#/procedure/native_evaluation_method"],"required_evidence":["github://cristhianlujan/claude-persona-lf-patch@fa844a952c88da6edda05a90b0a7e55925b349cf/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json#/procedure/quality_standard/criterion_specs/2/evidence"]},{"criterion_ref":"C4","source_ref":"github://cristhianlujan/claude-persona-lf-patch@fa844a952c88da6edda05a90b0a7e55925b349cf/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json#/procedure/quality_standard/criterion_specs/3","methods":["github://cristhianlujan/claude-persona-lf-patch@fa844a952c88da6edda05a90b0a7e55925b349cf/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json#/procedure/native_evaluation_method"],"required_evidence":["github://cristhianlujan/claude-persona-lf-patch@fa844a952c88da6edda05a90b0a7e55925b349cf/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json#/procedure/quality_standard/criterion_specs/3/evidence"]},{"criterion_ref":"C5","source_ref":"github://cristhianlujan/claude-persona-lf-patch@fa844a952c88da6edda05a90b0a7e55925b349cf/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json#/procedure/quality_standard/criterion_specs/4","methods":["github://cristhianlujan/claude-persona-lf-patch@fa844a952c88da6edda05a90b0a7e55925b349cf/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json#/procedure/native_evaluation_method"],"required_evidence":["github://cristhianlujan/claude-persona-lf-patch@fa844a952c88da6edda05a90b0a7e55925b349cf/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json#/procedure/quality_standard/criterion_specs/4/evidence"]},{"criterion_ref":"C6","source_ref":"github://cristhianlujan/claude-persona-lf-patch@fa844a952c88da6edda05a90b0a7e55925b349cf/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json#/procedure/quality_standard/criterion_specs/5","methods":["github://cristhianlujan/claude-persona-lf-patch@fa844a952c88da6edda05a90b0a7e55925b349cf/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json#/procedure/native_evaluation_method"],"required_evidence":["github://cristhianlujan/claude-persona-lf-patch@fa844a952c88da6edda05a90b0a7e55925b349cf/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json#/procedure/quality_standard/criterion_specs/5/evidence"]}],"material_sha256":"2836bc8016f77065d39e26b7f4274134c021559570b4d62a58a49f7b5b79d72e","material_digest_basis":"SORTED_COMPACT_UTF8_JSON_V1"}$material$::jsonb;
  base_row public.lf_capability_version_registry%ROWTYPE;
  manifest_next jsonb;
  train text;
  matches integer;
  definition text;
  observed text;
BEGIN
  SELECT count(*),min(e.execution_id) INTO matches,train
  FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
    AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
    AND e.target_code~'^[0-9]{14}_lf_evaluation_material_readback_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
  IF matches<>1 OR public.lf_router_downstream_authority_validate_v1(train)->>'code'
      IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
    RAISE EXCEPTION 'EVALUATION_MATERIAL_TRAIN_AUTHORITY_REQUIRED';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(component,0));
  SELECT v.* INTO STRICT base_row FROM public.lf_capability_version_registry v
  JOIN public.lf_capability_current c USING(capability_code,version,manifest_sha256)
  WHERE v.capability_code=component AND v.version='2.0.0' AND v.manifest_sha256=prior AND v.release_state='RELEASED';
  IF private.lf_component_digest_v1(base_row.manifest) IS DISTINCT FROM prior
     OR public.lf_qualification_current_v1('CAPABILITY',component,prior) IS NOT TRUE
     OR base_row.manifest#>>'{delivery,pre_reservation,state}' IS DISTINCT FROM 'INSTALLATION_HOLD'
     OR jsonb_array_length(base_row.manifest#>'{compatibility,provided_interfaces}') IS DISTINCT FROM 1
     OR EXISTS (SELECT FROM public.lf_capability_version_registry WHERE capability_code=component AND version='2.1.0') THEN
    RAISE EXCEPTION 'EVALUATION_MATERIAL_REGISTRY_PREIMAGE_DRIFT';
  END IF;
  material:=material||jsonb_build_object('contract_sha256',interface_hash,
    'material_jsonb_sha256',private.lf_component_digest_v1(material->'criteria'));
  manifest_next:=jsonb_set(jsonb_set(jsonb_set(jsonb_set(base_row.manifest,'{version}','"2.1.0"'::jsonb),
    '{contract,evaluation_material}',material),'{compatibility,supersedes}','"2.0.0"'::jsonb),
    '{compatibility,provided_interfaces}',base_row.manifest#>'{compatibility,provided_interfaces}'||
      jsonb_build_array(jsonb_build_object('interface_code',interface_code,'contract_sha256',interface_hash,
        'consumer_scopes',jsonb_build_array('OPERATION/CREACION_PERFIL_LF'))));
  IF private.lf_component_digest_v1(manifest_next) IS DISTINCT FROM revision
     OR private.lf_component_digest_v1(manifest_next->'contract') IS DISTINCT FROM contract_hash THEN
    RAISE EXCEPTION 'EVALUATION_MATERIAL_MANIFEST_DIGEST_MISMATCH';
  END IF;

  definition:=pg_get_functiondef('private.lf_capability_interface_discovery_v1(jsonb)'::regprocedure);
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.lf_capability_interface_discovery_v1(jsonb)'::regprocedure)
      IS DISTINCT FROM 'eaf77c75f9fe143f0735febab7d12d1a' THEN
    RAISE EXCEPTION 'EVALUATION_MATERIAL_DISCOVERY_PREIMAGE_DRIFT';
  END IF;
  definition:=replace(definition,$old$v.manifest#>'{compatibility,provided_interfaces}' AS interfaces
  FROM source_revisions$old$,$new$v.manifest#>'{compatibility,provided_interfaces}' AS interfaces,
    CASE WHEN q.interface_code='EVALUATION_CRITERIA_MATERIAL_V1'
      THEN v.manifest#>'{contract,evaluation_material}' END AS evaluation_material
  FROM source_revisions$new$);
  definition:=replace(definition,$old$    'readback',c.value
  ) AS item$old$,$new$    'readback',c.value
  ) || CASE WHEN o.evaluation_material IS NOT NULL
    THEN jsonb_build_object('evaluation_material',o.evaluation_material) ELSE '{}'::jsonb END AS item$new$);
  definition:=replace(definition,$old$    AND c.value#>>'{revision,manifest_sha256}'=o.manifest_sha256
)$old$,$new$    AND c.value#>>'{revision,manifest_sha256}'=o.manifest_sha256
  WHERE q.interface_code<>'EVALUATION_CRITERIA_MATERIAL_V1' OR (
    o.evaluation_material->>'schema_version'='LF_EVALUATION_CRITERIA_MATERIAL_V1'
    AND o.evaluation_material->>'interface_code'=q.interface_code
    AND o.evaluation_material->>'contract_sha256'=q.contract_sha256
    AND o.evaluation_material->>'material_digest_basis'='SORTED_COMPACT_UTF8_JSON_V1'
    AND o.evaluation_material->>'material_sha256' ~ '^[0-9a-f]{64}$'
    AND o.evaluation_material#>>'{source,git_blob_sha}' ~ '^[0-9a-f]{40}$'
    AND o.evaluation_material#>>'{source,source_sha256}' ~ '^[0-9a-f]{64}$'
    AND nullif(btrim(o.evaluation_material#>>'{source,ref}'),'') IS NOT NULL
    AND o.evaluation_material->>'material_jsonb_sha256' =
      private.lf_component_digest_v1(o.evaluation_material->'criteria')
    AND CASE WHEN jsonb_typeof(o.evaluation_material->'criteria')='array'
      THEN jsonb_array_length(o.evaluation_material->'criteria') BETWEEN 1 AND 64 ELSE false END
    AND octet_length(o.evaluation_material::text)<=49152
    AND public.lf_qualification_current_v1('CAPABILITY',o.capability_code,o.manifest_sha256)
  ) IS TRUE
)$new$);
  definition:=replace(definition,$old$to_jsonb(o)-'interfaces'$old$,
    $new$to_jsonb(o)-ARRAY['interfaces','evaluation_material']$new$);
  IF strpos(definition,'AS evaluation_material')=0 OR strpos(definition,'material_jsonb_sha256')=0
     OR strpos(definition,$check$jsonb_build_object('evaluation_material',o.evaluation_material)$check$)=0
     OR strpos(definition,$check$ARRAY['interfaces','evaluation_material']$check$)=0 THEN
    RAISE EXCEPTION 'EVALUATION_MATERIAL_DISCOVERY_ANCHOR_DRIFT';
  END IF;
  EXECUTE definition;

  INSERT INTO public.lf_capability_version_registry(
    capability_code,version,version_major,version_minor,version_patch,release_state,supersedes_version,
    manifest,manifest_sha256,source_ref,docs_ref,validator_ref,created_by_execution_id)
  VALUES(component,'2.1.0',2,1,0,'RELEASED','2.0.0',manifest_next,revision,
    base_row.source_ref,base_row.docs_ref,'supabase/tests/lf_evaluation_material_readback_pg17.mjs',train)
  RETURNING manifest_sha256 INTO observed;
  IF observed IS DISTINCT FROM revision
     OR NOT EXISTS (SELECT FROM public.lf_capability_current WHERE capability_code=component AND manifest_sha256=prior)
     OR has_function_privilege('service_role','private.lf_capability_interface_discovery_v1(jsonb)','EXECUTE') THEN
    RAISE EXCEPTION 'EVALUATION_MATERIAL_REGISTRATION_READBACK_FAILED';
  END IF;
END $register$;
COMMIT;
