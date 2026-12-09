-- Admit capabilities to the existing independent qualification writer and receipts.
-- The immutable capability manifest is the revision. The capability registry
-- remains the identity authority. The Merge Train still owns qualification.
ALTER TABLE public.lf_qualification_receipts
  DROP CONSTRAINT lf_qualification_receipts_subject_type_check,
  ADD CONSTRAINT lf_qualification_receipts_subject_type_check
    CHECK (subject_type IN ('OPERATION','STRATEGY','CONTROL_SYSTEM','PERFIL','EVALUATOR','CAPABILITY'));

ALTER TABLE public.lf_test_requirement_bindings
  DROP CONSTRAINT lf_test_requirement_bindings_subject_type_check,
  ADD CONSTRAINT lf_test_requirement_bindings_subject_type_check
    CHECK (subject_type IN ('OPERATION','STRATEGY','PERFIL','EVALUATOR','CAPABILITY')),
  ADD CONSTRAINT lf_capability_requirement_exact_v1 CHECK (
    subject_type <> 'CAPABILITY' OR (
      subject_code ~ '^[A-Z][A-Z0-9_]*$' AND characteristic_code IS NULL
      AND currentness_mode = 'EXACT_REVISION' AND min_pass_rate = 1
      AND false_pass_tolerance = 0 AND activation_condition = '{"type":"ALWAYS"}'::jsonb
    ) IS TRUE
  );

CREATE OR REPLACE FUNCTION private.lf_component_subject_type_v1(p_subject_type text, p_code text, p_revision text)
RETURNS text LANGUAGE sql STABLE SET search_path = pg_catalog, private AS $fn$
  SELECT r.component_type FROM private.lf_component_revisions_v1 r
    JOIN private.lf_component_types_v1 t USING (component_type)
   WHERE p_subject_type<>'CAPABILITY' AND t.qualification_subject_type=p_subject_type
     AND r.component_code=p_code AND r.revision_sha256=p_revision
  UNION ALL
  SELECT 'CAPABILITY'
    FROM public.lf_capability_version_registry v
   WHERE p_subject_type='CAPABILITY' AND v.capability_code=p_code AND v.manifest_sha256=p_revision;
$fn$;

CREATE OR REPLACE FUNCTION private.lf_component_qualify_v1(p_type text, p_code text, p_revision text, p_suite_runs uuid[], p_train text)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE
  contract_sha text;
  subject_ref text;
  subject_type text;
  qualified uuid;
BEGIN
  IF NOT private.lf_component_train_authorized_v1(p_train,'QUALIFY',p_type,p_revision) THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_AUTHORITY_REQUIRED';
  END IF;
  IF p_type='CAPABILITY' THEN
    subject_type := 'CAPABILITY';
    subject_ref := 'supabase://public/lf_capability_version_registry/'||p_code;
    SELECT private.lf_component_digest_v1(v.manifest->'contract') INTO contract_sha
      FROM public.lf_capability_version_registry v
      JOIN public.lf_capability_registry c USING (capability_code)
      WHERE v.capability_code=p_code AND v.manifest_sha256=p_revision
        AND v.release_state='RELEASED' AND c.status='ACTIVE'
        AND jsonb_typeof(v.manifest->'contract')='object';
  ELSE
    subject_ref := 'supabase://private/lf_component_revisions_v1/'||p_type||'/'||p_code;
    SELECT qualification_subject_type INTO STRICT subject_type
      FROM private.lf_component_types_v1 WHERE component_type=p_type;
    SELECT contract_sha256 INTO STRICT contract_sha FROM private.lf_component_revisions_v1
      WHERE component_type=p_type AND component_code=p_code AND revision_sha256=p_revision;
    IF private.lf_component_compatibility_v1(p_type,p_code,p_revision)->'compatible' IS DISTINCT FROM 'true'::jsonb THEN
      RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_PROOF_INVALID';
    END IF;
  END IF;
  IF contract_sha IS NULL
     OR private.lf_component_proof_v1(subject_type,p_code,p_revision,contract_sha,p_suite_runs) IS NOT TRUE THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_PROOF_INVALID';
  END IF;
  INSERT INTO public.lf_qualification_receipts
    (subject_type,subject_code,subject_ref,revision_sha256,classification_fingerprint,
     suite_set_fingerprint,suite_run_ids,source_execution_id,qualification_authority,created_by_execution_id,qualification_input)
    VALUES (subject_type,p_code,subject_ref,p_revision,contract_sha,
      public.lf_required_test_suite_fingerprint_v1(subject_type,p_code),p_suite_runs,p_train,'LF_COMPONENT_QUALIFICATION_V1',p_train,
      jsonb_build_object('schema_version','LF_COMPONENT_QUALIFICATION_INPUT_V1','component_type',p_type,'component_code',p_code,
        'revision_sha256',p_revision,'contract_sha256',contract_sha,'train_execution_id',p_train))
    RETURNING qualification_id INTO qualified;
  UPDATE public.lf_qualification_receipts SET lifecycle_state_code=public.lf_lifecycle_resolve_transition_v1(
    'QUALIFICATION_LIFECYCLE',lifecycle_state_code,'START_QUALIFICATION'),updated_by_execution_id=p_train
    WHERE qualification_id=qualified;
  UPDATE public.lf_qualification_receipts SET lifecycle_state_code=public.lf_lifecycle_resolve_transition_v1(
    'QUALIFICATION_LIFECYCLE',lifecycle_state_code,'PASS_QUALIFICATION'),qualified_at=clock_timestamp(),updated_by_execution_id=p_train
    WHERE qualification_id=qualified;
  RETURN qualified;
END $function$;

CREATE OR REPLACE FUNCTION private.lf_component_qualification_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE
  old_component text;
  new_component text;
  passed text;
BEGIN
  IF TG_OP <> 'INSERT' THEN
    old_component := private.lf_component_subject_type_v1(OLD.subject_type,OLD.subject_code,OLD.revision_sha256);
  END IF;
  IF TG_OP <> 'DELETE' THEN
    new_component := private.lf_component_subject_type_v1(NEW.subject_type,NEW.subject_code,NEW.revision_sha256);
  END IF;
  IF TG_OP <> 'INSERT' AND old_component IS NULL
     AND (OLD.subject_type='CAPABILITY' OR OLD.subject_type IN (SELECT qualification_subject_type FROM private.lf_component_types_v1)) THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_SUBJECT_UNKNOWN';
  END IF;
  IF TG_OP <> 'DELETE' AND new_component IS NULL
     AND (NEW.subject_type='CAPABILITY' OR NEW.subject_type IN (SELECT qualification_subject_type FROM private.lf_component_types_v1)) THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_SUBJECT_UNKNOWN';
  END IF;
  IF old_component IS NULL AND new_component IS NULL THEN
    RETURN CASE WHEN TG_OP='DELETE' THEN OLD ELSE NEW END;
  END IF;
  IF TG_OP='DELETE' THEN RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_DELETE_FORBIDDEN'; END IF;
  IF TG_OP='INSERT' THEN
    IF NEW.qualification_authority IS DISTINCT FROM 'LF_COMPONENT_QUALIFICATION_V1'
       OR NEW.qualified_at IS NOT NULL OR NEW.invalidated_at IS NOT NULL
       OR NEW.created_by_execution_id IS DISTINCT FROM NEW.source_execution_id
       OR NEW.qualification_input IS DISTINCT FROM jsonb_build_object('schema_version','LF_COMPONENT_QUALIFICATION_INPUT_V1',
            'component_type',new_component,'component_code',NEW.subject_code,'revision_sha256',NEW.revision_sha256,
            'contract_sha256',NEW.classification_fingerprint,'train_execution_id',NEW.created_by_execution_id)
       OR (CASE WHEN new_component='CAPABILITY' THEN
            NEW.subject_ref IS DISTINCT FROM 'supabase://public/lf_capability_version_registry/'||NEW.subject_code
            OR NOT EXISTS (
              SELECT 1 FROM public.lf_capability_version_registry v
              JOIN public.lf_capability_registry c USING (capability_code)
              WHERE v.capability_code=NEW.subject_code AND v.manifest_sha256=NEW.revision_sha256
                AND v.release_state='RELEASED' AND c.status='ACTIVE'
                AND jsonb_typeof(v.manifest->'contract')='object'
                AND private.lf_component_digest_v1(v.manifest->'contract')=NEW.classification_fingerprint)
          ELSE NOT EXISTS (
            SELECT 1 FROM private.lf_component_revisions_v1 r WHERE r.component_type=new_component
              AND r.component_code=NEW.subject_code AND r.revision_sha256=NEW.revision_sha256
              AND r.contract_sha256=NEW.classification_fingerprint)
          END)
       OR EXISTS (SELECT 1 FROM public.lf_qualification_receipts q WHERE q.created_by_execution_id=NEW.created_by_execution_id
            AND q.qualification_authority='LF_COMPONENT_QUALIFICATION_V1')
       OR NOT private.lf_component_train_authorized_v1(NEW.created_by_execution_id,'QUALIFY',new_component,NEW.revision_sha256) THEN
      RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_STAGE_INVALID';
    END IF;
    RETURN NEW;
  END IF;
  IF old_component IS DISTINCT FROM new_component
     OR (to_jsonb(OLD) - ARRAY['lifecycle_state_code','qualified_at','invalidated_at','updated_at','updated_by_execution_id'])
        IS DISTINCT FROM (to_jsonb(NEW) - ARRAY['lifecycle_state_code','qualified_at','invalidated_at','updated_at','updated_by_execution_id']) THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_IMMUTABLE_BINDING';
  END IF;
  IF OLD.invalidated_at IS NOT NULL THEN RAISE EXCEPTION 'LF_COMPONENT_REVOCATION_IRREVERSIBLE'; END IF;
  passed := public.lf_lifecycle_action_target_state_v1('QUALIFICATION_LIFECYCLE','PASS_QUALIFICATION');
  IF NEW.invalidated_at IS NOT NULL THEN
    IF NEW.lifecycle_state_code IS DISTINCT FROM public.lf_lifecycle_action_target_state_v1('QUALIFICATION_LIFECYCLE','INVALIDATE_QUALIFICATION')
       OR NEW.updated_by_execution_id IS NOT DISTINCT FROM OLD.created_by_execution_id
       OR EXISTS (SELECT 1 FROM public.lf_qualification_receipts q WHERE q.updated_by_execution_id=NEW.updated_by_execution_id
            AND q.invalidated_at IS NOT NULL)
       OR NOT private.lf_component_train_authorized_v1(NEW.updated_by_execution_id,'REVOKE',new_component,NEW.revision_sha256) THEN
      RAISE EXCEPTION 'LF_COMPONENT_REVOCATION_AUTHORITY_REQUIRED';
    END IF;
    RETURN NEW;
  END IF;
  IF NEW.updated_by_execution_id IS DISTINCT FROM OLD.created_by_execution_id
     OR NOT private.lf_component_train_authorized_v1(NEW.updated_by_execution_id,'QUALIFY',new_component,NEW.revision_sha256)
     OR (NEW.lifecycle_state_code = passed) IS DISTINCT FROM (NEW.qualified_at IS NOT NULL)
     OR (NEW.lifecycle_state_code = passed AND OLD.lifecycle_state_code <> passed
         AND private.lf_component_proof_v1(NEW.subject_type,NEW.subject_code,NEW.revision_sha256,NEW.classification_fingerprint,NEW.suite_run_ids) IS NOT TRUE) THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_TRANSITION_UNAUTHORIZED';
  END IF;
  RETURN NEW;
END $function$;
