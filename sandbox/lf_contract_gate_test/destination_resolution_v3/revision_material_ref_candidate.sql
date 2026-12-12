-- Sandbox-only adjustment to the existing internal revision-material reader.
-- Both source values are emitted by the existing server-side lf_execution_admit_v1.
-- Its callers read them from the durable execution pin, not from worker input.
-- This only resolves exact revision material; it transfers no approvals/effects.
DO $guard$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.lf_operation_revision_material_ref_v1(text,text,text,text)'::regprocedure)
    IS DISTINCT FROM 'a92336b18b1509fdfd406071a909b3b5' THEN
   RAISE EXCEPTION 'DESTINATION_REVISION_READER_PREIMAGE_DRIFT';
 END IF;
END
$guard$;
CREATE OR REPLACE FUNCTION private.lf_operation_revision_material_ref_v1(p_operation_code text,p_revision text,p_mode text,p_pin_source text)
RETURNS jsonb LANGUAGE sql STABLE SET search_path TO 'pg_catalog','public','private'
AS $function$
  WITH candidate AS MATERIALIZED (
    SELECT r.revision_sha256 AS record_sha256,r.implementation AS descriptor
    FROM private.lf_component_revisions_v1 r
    WHERE p_mode='CANDIDATE' AND p_pin_source IS NULL
      AND r.component_type='OPERATION' AND r.component_code=p_operation_code
      AND r.contract_sha256=p_revision
      AND private.lf_component_digest_v1(r.contract)=p_revision
      AND r.implementation->>'schema_version'='LF_OPERATION_CANDIDATE_REVISION_MATERIAL_V1'
  ), source AS MATERIALIZED (
    SELECT CASE
      WHEN p_revision IS NULL OR p_revision !~ '^[a-f0-9]{64}$' THEN NULL
      WHEN p_mode='CANDIDATE' THEN CASE WHEN (SELECT count(*) FROM candidate)=1 THEN 'CANDIDATE_EXACT' END
      WHEN p_mode IS NULL OR p_mode NOT IN ('CURRENT','PINNED') THEN NULL
      WHEN p_mode='PINNED' AND (p_pin_source IS NULL OR p_pin_source NOT IN ('OPERATION_REVISION_AT_ADMISSION','EXISTING_EXECUTION_REVISION_PIN')) THEN NULL
      WHEN p_mode='CURRENT' AND NOT EXISTS (SELECT FROM public.lf_operation_registry r
        WHERE r.operation_code=p_operation_code AND public.lf_operation_revision_sha256_v1(r.operation_code)=p_revision) THEN NULL
      WHEN EXISTS (SELECT FROM private.lf_component_revisions_v1 r
                   WHERE r.component_type='OPERATION' AND r.component_code=p_operation_code
                     AND r.contract_sha256=p_revision
                     AND r.implementation='{"schema_version":"LF_OPERATION_REVISION_MATERIAL_V1"}'::jsonb) THEN 'ARCHIVED_EXACT'
      WHEN EXISTS (SELECT FROM public.lf_operation_registry r WHERE r.operation_code=p_operation_code
        AND public.lf_operation_revision_sha256_v1(p_operation_code)=p_revision) THEN 'LIVE_EXACT'
      END AS source_kind
  )
  SELECT jsonb_build_object(
    'schema_version','LF_OPERATION_REVISION_MATERIAL_REF_V1',
    'state',CASE WHEN source_kind IS NOT NULL THEN 'PRESENT' ELSE 'UNDETERMINED' END,
    'code',CASE WHEN p_revision IS NULL OR p_revision !~ '^[a-f0-9]{64}$' THEN 'OPERATION_REVISION_UNATTESTED'
                WHEN p_mode='PINNED' AND (p_pin_source IS NULL OR p_pin_source NOT IN ('OPERATION_REVISION_AT_ADMISSION','EXISTING_EXECUTION_REVISION_PIN'))
                  THEN 'OPERATION_REVISION_MATERIAL_SOURCE_UNATTESTED'
                WHEN p_mode='CANDIDATE' AND source_kind IS NULL THEN 'OPERATION_CANDIDATE_MATERIAL_UNATTESTED'
                WHEN source_kind IS NULL THEN 'OPERATION_REVISION_MATERIAL_UNATTESTED'
                ELSE 'OPERATION_REVISION_MATERIAL_RESOLVED' END,
    'operation_code',p_operation_code,'revision_sha256',p_revision,'source_kind',source_kind,
    'material_ref',CASE source_kind
      WHEN 'CANDIDATE_EXACT' THEN 'supabase://private/lf_component_revisions_v1/OPERATION/'||p_operation_code||'/'||(SELECT record_sha256 FROM candidate)
      WHEN 'ARCHIVED_EXACT' THEN 'supabase://private/lf_component_revisions_v1/OPERATION/'||p_operation_code||'/'||p_revision
      WHEN 'LIVE_EXACT' THEN 'supabase://public/lf_operation_registry/'||p_operation_code END
  ) || CASE WHEN p_mode='CANDIDATE' THEN jsonb_build_object(
    'component_revision_sha256',CASE WHEN source_kind='CANDIDATE_EXACT' THEN (SELECT record_sha256 FROM candidate) END,
    'candidate_descriptor',CASE WHEN source_kind='CANDIDATE_EXACT' THEN (SELECT descriptor FROM candidate) END,
    'evaluation_only',true,'execution_authority',false,'qualification_authority',false,'effect_authority',false
  ) ELSE '{}'::jsonb END
  FROM source
$function$;
REVOKE ALL ON FUNCTION private.lf_operation_revision_material_ref_v1(text,text,text,text) FROM PUBLIC;
