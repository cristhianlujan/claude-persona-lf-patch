-- Candidate material only: reuse immutable OPERATION revisions; no execution, qualification or activation.
BEGIN;
DO $guard$
BEGIN
 IF NOT EXISTS (SELECT FROM public.lf_operation_execution e
   WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
     AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
     AND e.target_code ~ '^[0-9]{14}_lf_operation_candidate_revision_material_v1$'
     AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
     AND e.manifest->>'producer'='lf-migration-merge-train'
     AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
     AND public.lf_router_downstream_authority_validate_v1(e.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID')
 THEN RAISE EXCEPTION 'OPERATION_CANDIDATE_TRAIN_REQUIRED'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.lf_component_revision_admit_v1()'::regprocedure)
    IS DISTINCT FROM 'b36e9f6d969f06579a62b58e33b71b7d'
 THEN RAISE EXCEPTION 'OPERATION_CANDIDATE_REGISTRY_PREIMAGE_DRIFT'; END IF;
END $guard$;
CREATE FUNCTION private.lf_operation_candidate_revision_material_v1(
 p_operation text,p_base_revision text,p_prior_contract text,p_candidate_contract text,p_candidate_sha text
) RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog','public','private'
AS $function$
DECLARE base_material jsonb; previous jsonb; registered jsonb; projected jsonb; material jsonb;
 source_row public.lf_operation_contracts%ROWTYPE;
 audit_cols constant text[]:=ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'];
BEGIN
 IF coalesce(p_base_revision,'') !~ '^[a-f0-9]{64}$' OR coalesce(p_candidate_sha,'') !~ '^[a-f0-9]{64}$'
    OR p_prior_contract IS NULL OR p_candidate_contract IS NULL OR p_prior_contract=p_candidate_contract
 THEN RAISE EXCEPTION 'OPERATION_CANDIDATE_IDENTITY_INVALID'; END IF;
 SELECT r.contract INTO STRICT base_material FROM private.lf_component_revisions_v1 r
 WHERE r.component_type='OPERATION' AND r.component_code=p_operation AND r.contract_sha256=p_base_revision
   AND r.implementation='{"schema_version":"LF_OPERATION_REVISION_MATERIAL_V1"}'::jsonb;
 IF private.lf_component_digest_v1(base_material) IS DISTINCT FROM p_base_revision
    OR base_material IS DISTINCT FROM private.lf_operation_revision_material_v1(p_operation)
 THEN RAISE EXCEPTION 'OPERATION_CANDIDATE_BASE_DRIFT'; END IF;
 SELECT v INTO STRICT previous FROM jsonb_array_elements(base_material->'contracts') v
 WHERE v->>'contract_code'=p_prior_contract;
 SELECT c.* INTO STRICT source_row FROM public.lf_operation_contracts c
 WHERE c.operation_code=p_operation AND c.contract_code=p_candidate_contract AND c.status='CANDIDATO_READ_ONLY'
   AND c.contract_sha=p_candidate_sha;
 registered:=to_jsonb(source_row)-audit_cols;
 IF private.lf_component_digest_v1(registered-'contract_sha') IS DISTINCT FROM p_candidate_sha
    OR NOT EXISTS (SELECT FROM public.lf_operation_execution e
      WHERE e.execution_id=source_row.created_by_execution_id AND e.status='COMPLETED'
        AND e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
        AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
        AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
        AND e.manifest->>'producer'='lf-migration-merge-train'
        AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id'))
 THEN RAISE EXCEPTION 'OPERATION_CANDIDATE_SOURCE_UNATTESTED'; END IF;
 IF EXISTS(SELECT FROM jsonb_array_elements(base_material->'contracts') v WHERE v->>'contract_code'=p_candidate_contract)
 THEN RAISE EXCEPTION 'OPERATION_CANDIDATE_ALREADY_ACTIVE'; END IF;
 projected:=(registered-'contract_sha')||jsonb_build_object('status',previous->>'status');
 projected:=projected||jsonb_build_object('contract_sha',private.lf_component_digest_v1(projected));
 SELECT jsonb_set(base_material,'{contracts}',jsonb_agg(v ORDER BY v->>'contract_code')) INTO material
 FROM (SELECT value AS v FROM jsonb_array_elements(base_material->'contracts') WHERE value->>'contract_code'<>p_prior_contract
       UNION ALL SELECT projected) x;
 RETURN material;
END $function$;
REVOKE ALL ON FUNCTION private.lf_operation_candidate_revision_material_v1(text,text,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role,supabase_read_only_user;
CREATE OR REPLACE FUNCTION private.lf_component_revision_admit_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE ok boolean;
BEGIN
  IF NEW.component_type='OPERATION'
     AND EXISTS (SELECT FROM private.lf_component_types_v1 WHERE component_type='OPERATION' AND NOT execution_supported)
  THEN
    IF NEW.implementation->>'schema_version'='LF_OPERATION_CANDIDATE_REVISION_MATERIAL_V1' THEN
      IF NEW.implementation-ARRAY['schema_version','base_revision','prior_contract','candidate_contract','candidate_sha']<>'{}'::jsonb
         OR NEW.contract IS DISTINCT FROM private.lf_operation_candidate_revision_material_v1(
           NEW.component_code,NEW.implementation->>'base_revision',NEW.implementation->>'prior_contract',
           NEW.implementation->>'candidate_contract',NEW.implementation->>'candidate_sha')
      THEN RAISE EXCEPTION 'OPERATION_CANDIDATE_MATERIAL_MISMATCH:%',NEW.component_code; END IF;
      RETURN NEW;
    END IF;
    IF NEW.implementation IS DISTINCT FROM '{"schema_version":"LF_OPERATION_REVISION_MATERIAL_V1"}'::jsonb
       OR NEW.contract IS DISTINCT FROM private.lf_operation_revision_material_v1(NEW.component_code)
    THEN RAISE EXCEPTION 'OPERATION_REVISION_ARCHIVE_PREIMAGE_MISMATCH:%',NEW.component_code; END IF;
    RETURN NEW;
  END IF;
  IF private.lf_component_type_bound_v1(NEW.component_type) IS NULL THEN
    RAISE EXCEPTION 'LF_COMPONENT_TYPE_UNKNOWN:%', NEW.component_type;
  END IF;
  CASE NEW.component_type
    WHEN 'EVALUATOR' THEN ok := private.lf_evaluator_implementation_valid_v1(NEW.implementation);
  END CASE;
  IF ok IS NOT TRUE THEN RAISE EXCEPTION 'LF_COMPONENT_IMPLEMENTATION_INVALID:%', NEW.component_code; END IF;
  IF private.lf_component_contract_v1(NEW.component_type, NEW.component_code) IS DISTINCT FROM NEW.contract THEN
    RAISE EXCEPTION 'LF_COMPONENT_CONTRACT_NOT_LIVE:%', NEW.component_code;
  END IF;
  RETURN NEW;
END $function$
;
DO $register$
DECLARE op constant text:='CREACION_PERFIL_LF';
 baseline constant text:='0f0261180b84a1e3fcafcdcac7e3f6ed6219cc9480c88a8394299571f4a773f3';
 proposal_sha constant text:='81f3e12a4367e6681dc060a1b836a5f1a29b09dc78f9b39278459885c3213ac2';
 prior_code constant text:='CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.1';
 candidate_code constant text:='CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.2';
 expected constant text:='b1755b86b46ced081e798fcd57564b8290853bc3a332db991d6f4302a07c3fb4';
 material jsonb; descriptor jsonb;
BEGIN
 material:=private.lf_operation_candidate_revision_material_v1(op,baseline,prior_code,candidate_code,proposal_sha);
 descriptor:=jsonb_build_object('schema_version','LF_OPERATION_CANDIDATE_REVISION_MATERIAL_V1',
   'base_revision',baseline,'prior_contract',prior_code,'candidate_contract',candidate_code,'candidate_sha',proposal_sha);
 IF private.lf_component_digest_v1(material) IS DISTINCT FROM expected
    OR public.lf_qualification_current_v1('OPERATION',op,baseline) IS NOT TRUE
 THEN RAISE EXCEPTION 'OPERATION_CANDIDATE_EXACT_PREIMAGE_REQUIRED'; END IF;
 INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
 VALUES('OPERATION',op,material,descriptor)
 ON CONFLICT(component_type,component_code,revision_sha256) DO NOTHING;
 IF NOT EXISTS(SELECT FROM private.lf_component_revisions_v1
    WHERE component_type='OPERATION' AND component_code=op AND contract_sha256=expected AND contract=material AND implementation=descriptor)
    OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM baseline
    OR public.lf_qualification_current_v1('OPERATION',op,baseline) IS NOT TRUE
    OR public.lf_qualification_current_v1('OPERATION',op,expected) IS NOT FALSE
    OR private.lf_component_type_bound_v1('OPERATION') IS NOT NULL
 THEN RAISE EXCEPTION 'OPERATION_CANDIDATE_READBACK_FAILED'; END IF;
END $register$;
COMMIT;
