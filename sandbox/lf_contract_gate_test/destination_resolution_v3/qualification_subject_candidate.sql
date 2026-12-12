-- Candidate only: existing authority and grants unchanged; no installation or promotion.
CREATE OR REPLACE FUNCTION public.lf_profile_qualification_subject_v1(p_creation_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'extensions'
AS $function$
DECLARE
  e public.lf_operation_execution%rowtype;
  g jsonb; b jsonb; source_id text; ledger private.lf_evidence_ledger_v1%rowtype;
  files jsonb; file_count integer; path_count integer; revision text; k public.lf_creator_execution_revision_pin_v1%rowtype; h public.lf_creator_revision_history_v1%rowtype;
BEGIN
  IF nullif(btrim(p_creation_execution_id),'') IS NULL THEN
    RETURN jsonb_build_object('status','BLOCKED','code','CREATION_EXECUTION_REQUIRED'); END IF;
  SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_creation_execution_id;
  IF NOT FOUND OR e.operation_code<>'CREACION_PERFIL_LF'
     OR e.status IS DISTINCT FROM 'CONTROLLED_READ_ONLY_PASS'
     OR e.manifest->>'closure_allowed' IS DISTINCT FROM 'true'
     OR e.manifest->>'blocked_from_closure' IS DISTINCT FROM 'false'
     OR e.manifest#>>'{no_close_gate,verdict}' IS DISTINCT FROM 'PASS_CLEAN'
     OR NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps z
       JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=e.operation_code
         AND j.step_id=z.step_id AND j.status='ACTIVE_ENFORCEMENT'
         AND z.status=j.clean_result_value
       WHERE z.execution_id=e.execution_id AND z.step_id='close') THEN
    RETURN jsonb_build_object('status','BLOCKED','code','DOCUMENTARY_CREATION_NOT_COMPLETED'); END IF;
  SELECT * INTO k FROM public.lf_creator_execution_revision_pin_v1 WHERE execution_id=e.execution_id;
  IF FOUND THEN
    SELECT * INTO h FROM public.lf_creator_revision_history_v1 WHERE revision_sha256=k.revision_sha256;
    IF NOT FOUND OR k.identity_sha256 IS DISTINCT FROM public.lf_creator_execution_identity_v1(e)
       OR h.revision_sha256 IS DISTINCT FROM encode(extensions.digest(convert_to(h.revision_payload::text,'UTF8'),'sha256'),'hex')
       OR h.revision_payload#>>'{registry,applies_to_asset_type}' IS NULL
       OR e.target_type IS DISTINCT FROM h.revision_payload#>>'{registry,applies_to_asset_type}'
    THEN RETURN jsonb_build_object('status','BLOCKED','code','DOCUMENTARY_CREATION_IDENTITY_UNATTESTED'); END IF;
  ELSIF e.target_type IS DISTINCT FROM 'PERFIL' THEN
    RETURN jsonb_build_object('status','BLOCKED','code','DOCUMENTARY_CREATION_IDENTITY_UNATTESTED');
  END IF;
  IF public.lf_creacion_perfil_lf_no_close_gate(e.execution_id)->>'verdict' IS DISTINCT FROM 'PASS_CLEAN' THEN
    RETURN jsonb_build_object('status','BLOCKED','code','DOCUMENTARY_CREATION_NOT_CLEAN'); END IF;
  SELECT s.evidence_payload INTO g FROM public.lf_operation_execution_steps s
    JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=e.operation_code
      AND j.step_id=s.step_id AND j.status='ACTIVE_ENFORCEMENT' AND s.status=j.clean_result_value
    WHERE s.execution_id=e.execution_id AND s.step_id='github_readback';
  IF NOT FOUND OR jsonb_typeof(g) IS DISTINCT FROM 'object' THEN
    RETURN jsonb_build_object('status','BLOCKED','code','GITHUB_READBACK_NOT_VERIFIED'); END IF;
  -- Consume the exact governed child receipt; creation itself is not a ledger producer.
  IF (SELECT count(*) FROM private.lf_evidence_ledger_v1 x WHERE x.receipt_kind='PROFILE_CREATION_SOURCE' AND x.capability_code='CURRENTNESS_AUTHORITY'
      AND x.subject_type='PERFIL' AND x.subject_ref=e.target_code AND x.receipt_payload->>'creation_execution_id'=e.execution_id
      AND x.verification_state='VERIFIED')<>1 THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_SOURCE_RECEIPT_UNIQUE_REQUIRED'); END IF;
  SELECT x.receipt_id::text,x.receipt_payload->'integral_delivery_binding' INTO source_id,b FROM private.lf_evidence_ledger_v1 x
    WHERE x.receipt_kind='PROFILE_CREATION_SOURCE' AND x.capability_code='CURRENTNESS_AUTHORITY' AND x.subject_type='PERFIL'
      AND x.subject_ref=e.target_code AND x.receipt_payload->>'creation_execution_id'=e.execution_id AND x.verification_state='VERIFIED';
  IF (e.manifest ? 'integral_delivery_binding' AND e.manifest->'integral_delivery_binding' IS DISTINCT FROM b)
    OR (e.manifest ? 'profile_source_receipt_id' AND e.manifest->>'profile_source_receipt_id' IS DISTINCT FROM source_id)
    OR b->>'rubric_sha256' IS DISTINCT FROM private.lf_profile_lifecycle_policy_v1()->>'rubric_sha256'
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_SOURCE_BINDING_CONFLICT'); END IF;
  IF jsonb_typeof(b) IS DISTINCT FROM 'object'
     OR coalesce(source_id,'') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
     OR b->>'schema_version' IS DISTINCT FROM 'LF_PROFILE_CREATION_SOURCE_BINDING_V1'
     OR b->>'profile_code' IS DISTINCT FROM e.target_code
     OR b->>'repo' IS DISTINCT FROM e.target_repo
     OR b->>'repo_path' IS DISTINCT FROM e.target_path
     OR coalesce(b->>'profile_slug','') !~ '^[a-z0-9][a-z0-9_]{0,79}$'
     OR b->>'repo_path' IS DISTINCT FROM 'profiles/'||(b->>'profile_slug')
     OR nullif(btrim(b->>'canonical_profile_key'),'') IS NULL
     OR nullif(btrim(b->>'profile_pack_id'),'') IS NULL
     OR coalesce(b->>'commit_sha','') !~ '^[0-9a-f]{40}$'
     OR coalesce(b->>'tree_sha','') !~ '^[0-9a-f]{40}$'
     OR coalesce(b->>'entrypoint_blob_sha','') !~ '^[0-9a-f]{40}$'
     OR coalesce(b->>'artifact_sha256','') !~ '^[0-9a-f]{64}$'
     OR coalesce(b->>'rubric_sha256','') !~ '^[0-9a-f]{64}$'
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_SOURCE_BINDING_MISSING_OR_INVALID'); END IF;
  SELECT * INTO ledger FROM private.lf_evidence_ledger_v1 WHERE receipt_id=source_id::uuid;
  IF NOT FOUND OR ledger.verification_state IS DISTINCT FROM 'VERIFIED'
     OR ledger.verified_at IS NULL OR private.lf_profile_evidence_bound_v1(ledger.receipt_id,e.execution_id,'CURRENTNESS_AUTHORITY','PROFILE_CREATION_SOURCE',e.target_code,b->>'artifact_sha256',b->>'commit_sha') IS NOT TRUE
     OR ledger.subject_type IS DISTINCT FROM 'PERFIL' OR ledger.subject_ref IS DISTINCT FROM e.target_code
     OR ledger.subject_sha256 IS DISTINCT FROM b->>'artifact_sha256'
     OR ledger.source_head_sha IS DISTINCT FROM b->>'commit_sha'
     OR ledger.receipt_payload->'integral_delivery_binding' IS DISTINCT FROM b
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_SOURCE_LEDGER_RECEIPT_INVALID'); END IF;
  files:=g->'readback_files';
  IF jsonb_typeof(files) IS DISTINCT FROM 'array' OR files IS DISTINCT FROM b->'readback_files'
     OR g->>'repo' IS DISTINCT FROM e.target_repo OR g->>'sha_match_status' IS DISTINCT FROM 'PASS'
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_SOURCE_FILE_SET_MISMATCH'); END IF;
  file_count:=jsonb_array_length(files);
  SELECT count(DISTINCT f->>'path') INTO path_count FROM jsonb_array_elements(files) f;
  IF file_count=0 OR file_count<>path_count OR g->>'files_count' IS DISTINCT FROM file_count::text
     OR EXISTS (SELECT 1 FROM jsonb_array_elements(files) f
       WHERE jsonb_typeof(f) IS DISTINCT FROM 'object' OR left(coalesce(f->>'path',''),length(e.target_path)+1) IS DISTINCT FROM e.target_path||'/'
         OR position('..' in coalesce(f->>'path',''))>0 OR coalesce(f->>'file_sha','') !~ '^[0-9a-f]{40}$')
     OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(files) f
       WHERE f->>'path'=e.target_path||'/SKILL.md' AND f->>'file_sha'=b->>'entrypoint_blob_sha')
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_SOURCE_FILE_SET_INVALID'); END IF;
  revision:=encode(extensions.digest(convert_to(b::text,'UTF8'),'sha256'),'hex');
  RETURN jsonb_build_object('status','SUBJECT_RESOLVED','subject_type','PERFIL','subject_code',e.target_code,
    'creation_execution_id',e.execution_id,'revision_sha256',revision,'binding',b,
    'source_receipt_id',source_id,'qualification_authorized',false,'effect_authority',false);
END $function$;
