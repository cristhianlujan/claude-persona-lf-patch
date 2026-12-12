-- Sandbox-only candidate successor of DESTINATION_RESOLUTION_LF v2.
-- Not an installed endpoint, a grant, or a capability promotion.
-- The operation contract is authoritative; never infer an output from entity type.
CREATE FUNCTION private.lf_resolve_artifact_destination_v3(
  p_execution_id text, p_output_type text DEFAULT NULL, p_destination_code text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER
SET search_path TO 'pg_catalog','public','private'
AS $fn$
DECLARE
 e public.lf_operation_execution%rowtype;
 pin private.lf_execution_pins_v1%rowtype;
 ref jsonb; material jsonb; policy jsonb; output_type text; n integer;
 dest public.lf_artifact_destination_registry%rowtype; reason text;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('ready',false,'decision','BLOCK_UNKNOWN_EXECUTION','effect_authority',false); END IF;
 IF e.status IS DISTINCT FROM 'IN_PROGRESS' THEN
   RETURN jsonb_build_object('ready',false,'decision','BLOCK_EXECUTION_NOT_ACTIVE','effect_authority',false);
 END IF;
 SELECT * INTO pin FROM private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION',e.operation_code);
 ref:=private.lf_operation_revision_material_ref_v1(e.operation_code,pin.pin_sha256,'PINNED',pin.pin_payload->>'source');
 IF ref->>'state' IS DISTINCT FROM 'PRESENT' THEN
   RETURN jsonb_build_object('ready',false,'decision','BLOCK_OPERATION_REVISION_UNATTESTED','effect_authority',false);
 END IF;
 IF ref->>'source_kind'='LIVE_EXACT' THEN
   material:=private.lf_operation_revision_material_v1(e.operation_code);
 ELSIF ref->>'source_kind'='ARCHIVED_EXACT' THEN
   SELECT contract INTO material FROM private.lf_component_revisions_v1
   WHERE component_type='OPERATION' AND component_code=e.operation_code
     AND contract_sha256=pin.pin_sha256 AND implementation='{"schema_version":"LF_OPERATION_REVISION_MATERIAL_V1"}'::jsonb;
 ELSE
   RETURN jsonb_build_object('ready',false,'decision','BLOCK_OPERATION_REVISION_UNATTESTED','effect_authority',false);
 END IF;
 IF private.lf_component_digest_v1(material) IS DISTINCT FROM pin.pin_sha256
    OR material#>>'{registry,operation_code}' IS DISTINCT FROM e.operation_code THEN
   RETURN jsonb_build_object('ready',false,'decision','BLOCK_OPERATION_MATERIAL_MISMATCH','effect_authority',false);
 END IF;
 SELECT count(*) INTO n FROM jsonb_array_elements(material->'contracts') c
 WHERE c->'allowed' ? 'destination_selection';
 IF n<>1 THEN
   RETURN jsonb_build_object('ready',false,'decision','BLOCK_DESTINATION_POLICY_UNATTESTED','effect_authority',false);
 END IF;
 SELECT c#>'{allowed,destination_selection}' INTO policy FROM jsonb_array_elements(material->'contracts') c
 WHERE c->'allowed' ? 'destination_selection';
 IF jsonb_typeof(policy) IS DISTINCT FROM 'object'
    OR policy->>'schema_version' IS DISTINCT FROM 'LF_OPERATION_DESTINATION_SELECTION_V1'
    OR jsonb_typeof(policy->'allowed_output_types') IS DISTINCT FROM 'array'
    OR policy->>'entity_type' IS DISTINCT FROM material#>>'{registry,applies_to_asset_type}'
    OR coalesce(policy->>'entity_type','') !~ '^[A-Z][A-Z0-9_]*$' THEN
   RETURN jsonb_build_object('ready',false,'decision','BLOCK_DESTINATION_POLICY_INVALID','effect_authority',false);
 END IF;
 IF jsonb_array_length(policy->'allowed_output_types')=0
   OR EXISTS(SELECT FROM jsonb_array_elements(policy->'allowed_output_types') x
      WHERE jsonb_typeof(x)<>'string' OR (x#>>'{}') !~ '^[A-Z][A-Z0-9_]*$')
   OR (SELECT count(DISTINCT x) FROM jsonb_array_elements(policy->'allowed_output_types') x)
      <>jsonb_array_length(policy->'allowed_output_types')
   OR (policy ? 'default_output_type' AND
       (jsonb_typeof(policy->'default_output_type') IS DISTINCT FROM 'string'
        OR NOT (policy->'allowed_output_types' ? (policy->>'default_output_type')))) THEN
   RETURN jsonb_build_object('ready',false,'decision','BLOCK_DESTINATION_POLICY_INVALID','effect_authority',false);
 END IF;
 IF e.target_type IS DISTINCT FROM policy->>'entity_type' THEN
   RETURN jsonb_build_object('ready',false,'decision','BLOCK_ENTITY_MISMATCH','effect_authority',false);
 END IF;
 output_type:=coalesce(p_output_type,policy->>'default_output_type');
 IF output_type IS NULL THEN
   RETURN jsonb_build_object('ready',false,'decision','BLOCK_OUTPUT_REQUIRED','effect_authority',false);
 END IF;
 IF NOT (policy->'allowed_output_types' ? output_type) THEN
   RETURN jsonb_build_object('ready',false,'decision','BLOCK_OUTPUT_NOT_ALLOWED','effect_authority',false);
 END IF;
 SELECT count(*) INTO n FROM public.lf_artifact_destination_registry d
 WHERE d.operation_code=e.operation_code AND d.artifact_type=output_type
   AND ((p_destination_code IS NULL AND d.status='ACTIVE')
        OR (p_destination_code IS NOT NULL AND d.destination_code=p_destination_code AND d.status IN ('ACTIVE','BINDING_ONLY')));
 IF n<>1 THEN
   reason:=CASE WHEN n>1 THEN 'BLOCK_AMBIGUOUS_DESTINATION'
     WHEN p_destination_code IS NOT NULL THEN 'BLOCK_EXPLICIT_DESTINATION_INVALID' ELSE 'BLOCK_NO_DEFAULT_DESTINATION' END;
   RETURN jsonb_build_object('ready',false,'decision',reason,'effect_authority',false);
 END IF;
 SELECT * INTO STRICT dest FROM public.lf_artifact_destination_registry d
 WHERE d.operation_code=e.operation_code AND d.artifact_type=output_type
   AND ((p_destination_code IS NULL AND d.status='ACTIVE')
        OR (p_destination_code IS NOT NULL AND d.destination_code=p_destination_code AND d.status IN ('ACTIVE','BINDING_ONLY')));
 IF nullif(btrim(dest.repo),'') IS NULL OR nullif(btrim(dest.branch),'') IS NULL
    OR nullif(btrim(dest.base_folder),'') IS NULL OR dest.base_folder ~ '(^|/)\.{1,2}(/|$)'
    OR left(dest.base_folder,1)='/' OR right(dest.base_folder,1)='/' THEN
   RETURN jsonb_build_object('ready',false,'decision','BLOCK_DESTINATION_CONFIGURATION_INVALID','effect_authority',false);
 END IF;
 IF e.target_repo IS NOT NULL AND e.target_repo IS DISTINCT FROM dest.repo THEN
   RETURN jsonb_build_object('ready',false,'decision','BLOCK_TARGET_REPO_MISMATCH','effect_authority',false);
 END IF;
 IF e.target_path IS NOT NULL AND
   (left(e.target_path,length(dest.base_folder)+1) IS DISTINCT FROM dest.base_folder||'/'
    OR length(e.target_path)<=length(dest.base_folder)+1 OR e.target_path ~ '(^|/)\.{1,2}(/|$)'
    OR strpos(e.target_path,chr(92))>0) THEN
   RETURN jsonb_build_object('ready',false,'decision','BLOCK_TARGET_PATH_OUTSIDE_DESTINATION','effect_authority',false);
 END IF;
 -- Creation policy belongs to the pinned operation contract and must match the
 -- exact current destination. A policy is not a write grant. Missing/mismatched
 -- policy leaves destination discovery intact but cannot authorize first-file creation.
 IF jsonb_typeof(policy->'folder_creation_policy') IS DISTINCT FROM 'object'
    OR policy#>>'{folder_creation_policy,schema_version}' IS DISTINCT FROM 'LF_DESTINATION_FOLDER_CREATION_POLICY_V1'
    OR policy#>>'{folder_creation_policy,destination_code}' IS DISTINCT FROM dest.destination_code
    OR policy#>>'{folder_creation_policy,repo}' IS DISTINCT FROM dest.repo
    OR policy#>>'{folder_creation_policy,branch}' IS DISTINCT FROM dest.branch
    OR policy#>>'{folder_creation_policy,base_folder}' IS DISTINCT FROM dest.base_folder
    OR policy#>>'{folder_creation_policy,artifact_type}' IS DISTINCT FROM output_type
    OR policy#>>'{folder_creation_policy,package_mode}' IS DISTINCT FROM dest.package_mode
    OR policy#>'{folder_creation_policy,allow_first_file}' IS DISTINCT FROM 'true'::jsonb
 THEN policy:=policy-'folder_creation_policy'; END IF;
 RETURN jsonb_build_object('ready',true,'decision','READY_TO_RESOLVE','entity_type',e.target_type,
   'artifact_type',output_type,'operation_revision_sha256',pin.pin_sha256,'operation_material_ref',ref->>'material_ref',
   'binding_required_before_material_write',true,'effect_authority',false,
   'folder_creation_policy',policy->'folder_creation_policy',
   'destination',jsonb_build_object('destination_code',dest.destination_code,'repo',dest.repo,'branch',dest.branch,
     'base_folder',dest.base_folder,'status',dest.status,'package_mode',dest.package_mode));
END
$fn$;
REVOKE ALL ON FUNCTION private.lf_resolve_artifact_destination_v3(text,text,text) FROM PUBLIC;
