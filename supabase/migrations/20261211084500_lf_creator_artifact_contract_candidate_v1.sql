-- Register a proposed Creator successor contract without activation or transfer of qualification.
-- Exact proposal: PR #5781, commit 6c954477fab7448c24efc74f6308043bbba0a56b.
BEGIN;
DO $candidate$
DECLARE
  op constant text := 'CREACION_PERFIL_LF';
  prior_code constant text := 'CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.1';
  next_code constant text := 'CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.2';
  prior_revision constant text := '0f0261180b84a1e3fcafcdcac7e3f6ed6219cc9480c88a8394299571f4a773f3';
  prior_sha constant text := '551112730f1caa77100c9210612010a7a04be83b1d201b9990f32f7bf2de4e95';
  next_path constant text := 'supabase://public/lf_operation_contracts/CREACION_PERFIL_LF/CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.2';
  bindings constant jsonb := '[
    {"step_id":"completeness","artifact_type":"PROFILE_KNOWLEDGE_PRESERVATION_READBACK","schema_ref":"github://cristhianlujan/claude-persona-lf-patch@c49faa6fe0eb1bb281e6ab42667b573b0d008d1f/skills/profile_creator/validators/phase4_evidence_v1.py","schema_sha256":"0d67d987ecb5c708ee60acb0d824148c8e4c06244635aae9672594e3c481c2f0"},
    {"step_id":"rubric","artifact_type":"NATIVE_EVALUATION_PLAN","schema_ref":"github://cristhianlujan/claude-persona-lf-patch@c49faa6fe0eb1bb281e6ab42667b573b0d008d1f/sandbox/lf_contract_gate_test/adaptive_harness/lf_native_evaluation_plan_artifact_v1.py","schema_sha256":"0ee3686d130c04c515187b7fc48f1f53625d3483cdc127bd5e04875d0d9c0b33"}
  ]'::jsonb;
  train public.lf_operation_execution%ROWTYPE;
  source_row public.lf_operation_contracts%ROWTYPE;
  inserted_row public.lf_operation_contracts%ROWTYPE;
  next_allowed jsonb;
  material jsonb;
  next_sha text;
  excluded constant text[] := ARRAY['contract_sha','created_at','updated_at','created_by_execution_id','updated_by_execution_id'];
BEGIN
  SELECT e.* INTO STRICT train FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
    AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
    AND e.target_code ~ '^[0-9]{14}_lf_creator_artifact_contract_candidate_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
    AND e.manifest->>'head_sha' ~ '^[0-9a-f]{40}$';
  IF public.lf_router_downstream_authority_validate_v1(train.execution_id)->>'code'
      IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
    RAISE EXCEPTION 'CREATOR_ARTIFACT_CANDIDATE_TRAIN_AUTHORITY_REQUIRED';
  END IF;
  IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM prior_revision
     OR public.lf_qualification_current_v1('OPERATION',op,prior_revision) IS NOT TRUE
     OR private.lf_step_stage_v1(op,'completeness') IS DISTINCT FROM 'E5'
     OR private.lf_step_stage_v1(op,'rubric') IS DISTINCT FROM 'E6'
     OR (SELECT count(*) FROM public.lf_operation_contracts c
         WHERE c.operation_code=op AND c.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO'))<>2
  THEN RAISE EXCEPTION 'CREATOR_ARTIFACT_CANDIDATE_PREIMAGE_DRIFT'; END IF;
  SELECT c.* INTO STRICT source_row FROM public.lf_operation_contracts c
  WHERE c.operation_code=op AND c.contract_code=prior_code AND c.status='ACTIVE_ENFORCEMENT'
    AND c.contract_sha=prior_sha
  FOR SHARE;
  IF jsonb_typeof(source_row.allowed) IS DISTINCT FROM 'object' OR source_row.allowed ? 'artifact_pins'
     OR EXISTS (SELECT FROM public.lf_operation_contracts c WHERE c.operation_code=op AND c.contract_code=next_code)
  THEN RAISE EXCEPTION 'CREATOR_ARTIFACT_CANDIDATE_PRESTATE_INVALID'; END IF;
  next_allowed := source_row.allowed || jsonb_build_object('artifact_pins',bindings);
  material := (to_jsonb(source_row)-excluded)||jsonb_build_object(
    'contract_code',next_code,'contract_path',next_path,'status','CANDIDATO_READ_ONLY','allowed',next_allowed);
  next_sha := encode(extensions.digest(convert_to(material::text,'UTF8'),'sha256'),'hex');
  INSERT INTO public.lf_operation_contracts
    (operation_code,contract_code,contract_path,contract_sha,required_before_write,allowed,blocked,
     required_after_write,status,created_by_execution_id)
  VALUES (op,next_code,next_path,next_sha,source_row.required_before_write,next_allowed,source_row.blocked,
          source_row.required_after_write,'CANDIDATO_READ_ONLY',train.execution_id)
  RETURNING * INTO STRICT inserted_row;
  IF to_jsonb(inserted_row)-excluded IS DISTINCT FROM material
     OR inserted_row.contract_sha IS DISTINCT FROM next_sha
     OR inserted_row.created_by_execution_id IS DISTINCT FROM train.execution_id
     OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM prior_revision
     OR public.lf_qualification_current_v1('OPERATION',op,prior_revision) IS NOT TRUE
     OR (SELECT count(*) FROM public.lf_operation_contracts c
         WHERE c.operation_code=op AND c.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO'))<>2
  THEN RAISE EXCEPTION 'CREATOR_ARTIFACT_CANDIDATE_READBACK_FAILED'; END IF;
END $candidate$;
COMMIT;
