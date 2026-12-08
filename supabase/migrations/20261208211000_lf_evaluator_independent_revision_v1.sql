-- Candidate for the governed migration lane. Introduces a generic component
-- registry (identity, contract, revision, compatibility, qualification,
-- activation, pinning) and onboards the EVALUATOR type with J18 as pilot.
-- The Creator's operation revision and historical payload remain the baseline;
-- an evaluator pin is an additional, independently qualified dependency.
BEGIN;

DO $preflight$
BEGIN
  IF md5(pg_get_functiondef('public.lf_creator_pin_bind_v1(text,text,text)'::regprocedure))
        <> '16fd82fa0eea44abc3c42b015eef46bf'
     OR md5(pg_get_functiondef('public.lf_creator_pinned_context_v1(text)'::regprocedure))
        <> 'ef737fe7799eacc554b54d6cf7ebf633'
     OR md5(pg_get_functiondef('public.lf_creator_pinned_judges_v1(text)'::regprocedure))
        <> 'c09f298301c3ba1b31262c5a8c3569a2'
     OR md5(pg_get_functiondef('public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure))
        <> '09bb95dd6def15f5fbef10ca1a66cab5'
     OR md5(pg_get_functiondef('public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'::regprocedure))
        <> '15db0f5d1e415ea9f72d1dbc4cf88026' THEN
    RAISE EXCEPTION 'LF_EVALUATOR_CREATOR_PREIMAGE_DRIFT';
  END IF;
END $preflight$;

ALTER TABLE public.lf_qualification_receipts
  DROP CONSTRAINT lf_qualification_receipts_subject_type_check,
  ADD CONSTRAINT lf_qualification_receipts_subject_type_check
    CHECK (subject_type IN ('OPERATION', 'STRATEGY', 'CONTROL_SYSTEM', 'PERFIL', 'EVALUATOR'));
ALTER TABLE public.lf_test_requirement_bindings
  DROP CONSTRAINT lf_test_requirement_bindings_subject_type_check,
  ADD CONSTRAINT lf_test_requirement_bindings_subject_type_check
    CHECK (subject_type IN ('OPERATION', 'STRATEGY', 'PERFIL', 'EVALUATOR')),
  ADD CONSTRAINT lf_evaluator_requirement_exact_v1 CHECK (
    subject_type <> 'EVALUATOR' OR (
      subject_code ~ '^[A-Z0-9_]+/[A-Z0-9_]+$' AND characteristic_code IS NULL
      AND currentness_mode = 'EXACT_REVISION' AND min_pass_rate = 1
      AND false_pass_tolerance = 0 AND activation_condition = '{"type":"ALWAYS"}'::jsonb
    ) IS TRUE
  );

-- Generic component registry (pattern adopted from Programación's validator and
-- resolver registries, living in LF). Responsibilities kept separate:
--   identity      component_type + component_code (existing stable keys)
--   contract      read live by the type's contract resolver; frozen per revision
--   implementation validated by the type's validator; frozen per revision
--   compatibility exact contract equality; affected consumers reported
--   qualification lf_qualification_receipts (subject type declared by the type)
--   activation    append-only activations; latest current one is published
--   execution     consumers pin activations; the type's adapter applies them
--   evidence      immutable revisions, activations, receipts and pins
-- A new component type is onboarded by registering one row and its functions
-- and, in the same governed migration, compiling it into the static dispatch
-- (lf_component_type_bound_v1 and the CASE of each dispatcher). Dispatch is
-- static: no dynamic SQL, so the A4 reader gate can inspect every call.
CREATE FUNCTION private.lf_component_digest_v1(p_value jsonb) RETURNS text
LANGUAGE sql IMMUTABLE STRICT SET search_path = pg_catalog, extensions AS $fn$
  SELECT encode(extensions.digest(convert_to(p_value::text, 'UTF8'), 'sha256'), 'hex');
$fn$;

CREATE FUNCTION private.lf_component_revision_digest_v1(
  p_type text, p_code text, p_contract jsonb, p_implementation jsonb
) RETURNS text LANGUAGE sql IMMUTABLE STRICT SET search_path = pg_catalog, private AS $fn$
  SELECT private.lf_component_digest_v1(jsonb_build_array(p_type, p_code, p_contract, p_implementation));
$fn$;

CREATE TABLE private.lf_component_types_v1 (
  component_type text PRIMARY KEY CHECK (component_type ~ '^[A-Z][A-Z0-9_]*$'),
  qualification_subject_type text NOT NULL,
  contract_resolver regprocedure NOT NULL,          -- (text code) -> jsonb, NULL if not active
  implementation_validator regprocedure NOT NULL,   -- (jsonb implementation) -> boolean
  consumer_scope_resolver regprocedure NOT NULL,    -- (text code) -> text consumer scope
  pin_adapter regprocedure NOT NULL                 -- (jsonb payload, text code, jsonb implementation) -> jsonb, NULL if not applicable
);

CREATE TABLE private.lf_component_revisions_v1 (
  component_type text NOT NULL REFERENCES private.lf_component_types_v1 (component_type),
  component_code text NOT NULL,
  contract jsonb NOT NULL CHECK (jsonb_typeof(contract) = 'object'),
  implementation jsonb NOT NULL CHECK (jsonb_typeof(implementation) = 'object'),
  contract_sha256 text GENERATED ALWAYS AS (private.lf_component_digest_v1(contract)) STORED,
  revision_sha256 text GENERATED ALWAYS AS (
    private.lf_component_revision_digest_v1(component_type, component_code, contract, implementation)
  ) STORED,
  PRIMARY KEY (component_type, component_code, revision_sha256)
);

-- A qualification can exist before activation. Activations remain addressable
-- by existing pins after a later activation (including a governed rollback).
CREATE TABLE private.lf_component_activations_v1 (
  activation_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  component_type text NOT NULL,
  component_code text NOT NULL,
  consumer_scope text NOT NULL,
  revision_sha256 text NOT NULL,
  qualification_id uuid NOT NULL REFERENCES public.lf_qualification_receipts (qualification_id),
  promotion_execution_id text NOT NULL UNIQUE REFERENCES public.lf_operation_execution (execution_id),
  FOREIGN KEY (component_type, component_code, revision_sha256)
    REFERENCES private.lf_component_revisions_v1 (component_type, component_code, revision_sha256)
);
CREATE INDEX lf_component_activation_scope_v1
  ON private.lf_component_activations_v1 (component_type, consumer_scope, component_code, activation_id DESC);

ALTER TABLE private.lf_component_types_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.lf_component_revisions_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.lf_component_activations_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.lf_component_types_v1, private.lf_component_revisions_v1, private.lf_component_activations_v1
  FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION private.lf_component_immutable_v1() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog AS $fn$
BEGIN
  RAISE EXCEPTION 'LF_COMPONENT_HISTORY_IMMUTABLE';
END $fn$;
CREATE TRIGGER lf_component_type_immutable_v1
  BEFORE UPDATE OR DELETE OR TRUNCATE ON private.lf_component_types_v1
  FOR EACH STATEMENT EXECUTE FUNCTION private.lf_component_immutable_v1();
CREATE TRIGGER lf_component_revision_immutable_v1
  BEFORE UPDATE OR DELETE OR TRUNCATE ON private.lf_component_revisions_v1
  FOR EACH STATEMENT EXECUTE FUNCTION private.lf_component_immutable_v1();
CREATE TRIGGER lf_component_activation_immutable_v1
  BEFORE UPDATE OR DELETE OR TRUNCATE ON private.lf_component_activations_v1
  FOR EACH STATEMENT EXECUTE FUNCTION private.lf_component_immutable_v1();

-- Dispatch to the functions a type registered. Only the owner can register.
-- NULL: type not registered. A registered type whose row differs from the
-- statically compiled binding fails closed.
CREATE FUNCTION private.lf_component_type_bound_v1(p_type text) RETURNS boolean
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, private AS $fn$
DECLARE t private.lf_component_types_v1;
BEGIN
  SELECT * INTO t FROM private.lf_component_types_v1 WHERE component_type = p_type;
  IF NOT FOUND THEN RETURN NULL; END IF;
  IF p_type = 'EVALUATOR'
     AND t.contract_resolver = 'private.lf_evaluator_contract_v1(text)'::regprocedure
     AND t.implementation_validator = 'private.lf_evaluator_implementation_valid_v1(jsonb)'::regprocedure
     AND t.consumer_scope_resolver = 'private.lf_evaluator_scope_v1(text)'::regprocedure
     AND t.pin_adapter = 'private.lf_evaluator_apply_v1(jsonb,text,jsonb)'::regprocedure THEN
    RETURN true;
  END IF;
  RAISE EXCEPTION 'LF_COMPONENT_DISPATCH_UNBOUND:%', p_type;
END $fn$;

CREATE FUNCTION private.lf_component_contract_v1(p_type text, p_code text) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, private AS $fn$
BEGIN
  IF private.lf_component_type_bound_v1(p_type) IS NULL THEN RETURN NULL; END IF;
  CASE p_type
    WHEN 'EVALUATOR' THEN RETURN private.lf_evaluator_contract_v1(p_code);
  END CASE;
END $fn$;

CREATE FUNCTION private.lf_component_scope_v1(p_type text, p_code text) RETURNS text
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, private AS $fn$
BEGIN
  IF private.lf_component_type_bound_v1(p_type) IS NULL THEN RETURN NULL; END IF;
  CASE p_type
    WHEN 'EVALUATOR' THEN RETURN private.lf_evaluator_scope_v1(p_code);
  END CASE;
END $fn$;

-- A revision is registered against the live contract of an existing component.
CREATE FUNCTION private.lf_component_revision_admit_v1() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, private AS $fn$
DECLARE ok boolean;
BEGIN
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
END $fn$;
CREATE TRIGGER lf_component_revision_admit_v1
  BEFORE INSERT ON private.lf_component_revisions_v1
  FOR EACH ROW EXECUTE FUNCTION private.lf_component_revision_admit_v1();

-- V1 requires exact compatibility. Consumers listed in the contract carry a
-- consumer_ref; any consumer whose part of the contract changed is reported.
CREATE FUNCTION private.lf_component_compatibility_v1(p_type text, p_code text, p_revision text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path = pg_catalog, private AS $fn$
  WITH material AS (
    SELECT r.contract AS expected, private.lf_component_contract_v1(p_type, p_code) AS live
      FROM private.lf_component_revisions_v1 r
     WHERE r.component_type=p_type AND r.component_code=p_code AND r.revision_sha256=p_revision
  ), consumers AS (
    SELECT jsonb_array_elements(coalesce(expected->'consumers','[]')) AS item, true AS historical FROM material
    UNION ALL
    SELECT jsonb_array_elements(coalesce(live->'consumers','[]')), false FROM material
  ), affected AS (
    SELECT item->>'consumer_ref' AS consumer_ref
      FROM consumers CROSS JOIN material
     GROUP BY item->>'consumer_ref', expected - 'consumers', live - 'consumers'
    HAVING (expected - 'consumers') IS DISTINCT FROM (live - 'consumers')
        OR jsonb_agg(item ORDER BY item) FILTER (WHERE historical)
           IS DISTINCT FROM jsonb_agg(item ORDER BY item) FILTER (WHERE NOT historical)
  )
  SELECT jsonb_build_object('compatible', expected=live AND live IS NOT NULL,
    'component_type', p_type, 'component_code', p_code,
    'affected_consumers', coalesce((SELECT jsonb_agg(consumer_ref ORDER BY consumer_ref) FROM affected), '[]'::jsonb))
    FROM material;
$fn$;

-- The canonical external-CI recorder owns suite and test artifacts. A package
-- must cover every required suite and every active case, and attach both
-- causal test roles to the exact contract, implementation and suite revision.
CREATE FUNCTION private.lf_component_proof_v1(
  p_subject_type text, p_subject text, p_revision text, p_contract text, p_suite_runs uuid[]
) RETURNS boolean LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $fn$
  WITH requirements AS MATERIALIZED (
    SELECT b.suite_code, b.independent_review_required, b.rollback_required,
      public.lf_test_suite_revision_sha256_v1(b.suite_code) AS suite_revision
      FROM public.lf_test_requirement_bindings b
     WHERE b.subject_type=p_subject_type AND b.subject_code=p_subject
       AND b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
  ), proven AS (
    SELECT s.suite_run_id, s.suite_code
      FROM requirements b JOIN public.lf_test_suite_runs s USING (suite_code)
     WHERE s.suite_run_id=ANY(p_suite_runs)
       AND b.independent_review_required IS FALSE AND b.rollback_required IS FALSE
       AND s.status='PASSED' AND s.tests_total>=2 AND s.tests_passed=s.tests_total
       AND s.tests_failed=0 AND s.tests_blocked=0 AND s.tests_review_required=0
       AND s.executor_type='GITHUB_ACTIONS_NORMALIZED_CI' AND s.commit_sha ~ '^[0-9a-f]{40}$'
       AND s.manifest->'exact_case_set'='true'::jsonb
       AND s.manifest->>'external_ci_evidence_sha256' ~ '^[0-9a-f]{64}$'
       AND s.metadata->>'recorder'='lf_record_external_ci_suite_evidence_v1'
       AND EXISTS (SELECT 1 FROM public.lf_test_artifacts a WHERE a.suite_run_id=s.suite_run_id
         AND a.artifact_type='CI_RUN' AND a.sha256=s.manifest->>'external_ci_evidence_sha256'
         AND a.storage_ref=s.manifest->>'source_ref')
       -- Every active case of the suite must have been executed in this run;
       -- tests_total alone is self-reported by the run.
       AND NOT EXISTS (SELECT 1 FROM public.lf_test_suite_cases c2
         WHERE c2.suite_code=s.suite_code AND c2.status IN ('CANDIDATO','ACTIVE','VIGENTE')
           AND NOT EXISTS (SELECT 1 FROM public.lf_test_runs t2
             WHERE t2.suite_run_id=s.suite_run_id AND t2.suite_code=s.suite_code AND t2.test_code=c2.test_code))
       AND (
         SELECT count(DISTINCT t.test_code)=s.tests_total
           AND count(*)=s.tests_total
           AND bool_and((t.status='PASS' AND t.commit_sha=s.commit_sha
             AND t.actual_output->>'subject_code'=p_subject
             AND t.actual_output->>'revision_sha256'=p_revision
             AND t.actual_output->>'contract_sha256'=p_contract
             AND t.actual_output->>'suite_revision_sha256'=b.suite_revision
             AND t.evidence_payload->>'external_ci_evidence_sha256'=s.manifest->>'external_ci_evidence_sha256') IS TRUE)
           AND bool_or(c.metadata->>'qualification_role'='POSITIVE')
           AND bool_or(c.metadata->>'qualification_role'='NEGATIVE')
         FROM public.lf_test_runs t JOIN public.lf_test_suite_cases c USING (suite_code,test_code)
         WHERE t.suite_run_id=s.suite_run_id AND t.suite_code=s.suite_code
           AND c.status IN ('CANDIDATO','ACTIVE','VIGENTE')
       )
  )
  SELECT EXISTS (SELECT 1 FROM requirements)
    AND cardinality(p_suite_runs)=(SELECT count(*) FROM proven)
    AND NOT EXISTS (SELECT 1 FROM requirements b
      WHERE (SELECT count(*) FROM proven p WHERE p.suite_code=b.suite_code)<>1);
$fn$;

-- Authority is the in-flight Merge Train run of a migration whose classified
-- name declares the action, the component type and the exact revision:
--   <version>_lf_component_<qualify|activate|revoke>_<type>_<revision_sha256>
-- The revision digest covers type, code, contract and implementation, so a
-- Train run authorizes one effect on one exact component revision.
CREATE FUNCTION private.lf_component_train_authorized_v1(
  p_train text, p_action text, p_type text, p_revision text
) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $fn$
  SELECT coalesce(p_action IN ('QUALIFY','ACTIVATE','REVOKE') AND p_type ~ '^[A-Z][A-Z0-9_]*$'
    AND p_revision ~ '^[0-9a-f]{64}$'
    AND current_user=(SELECT pg_get_userbyid(relowner) FROM pg_class WHERE oid='public.lf_qualification_receipts'::regclass)
    AND EXISTS (
    SELECT 1 FROM public.lf_operation_execution e
      JOIN public.lf_operation_execution_steps s ON s.execution_id=e.execution_id AND s.step_id='preflight'
      JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=e.operation_code
        AND b.step_id=s.step_id AND b.step_order=s.step_order AND b.status='ACTIVE_ENFORCEMENT' AND b.clean_result_value=s.status
      JOIN public.lf_operation_effect_guard g ON g.execution_id=e.execution_id
        AND g.effect_scope='MIGRATION:'||left(e.target_code,14) AND g.state='RESERVED'
        AND g.effect_request_sha256=s.evidence_payload#>>'{exact_target,source_sha256}'
    WHERE e.execution_id=p_train AND e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
      AND e.status='IN_PROGRESS' AND e.manifest->>'producer'='lf-migration-merge-train'
      AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
      AND substr(e.target_code,15)='_lf_component_'||lower(p_action)||'_'||lower(p_type)||'_'||p_revision
      AND left(e.target_code,14) ~ '^[0-9]{14}$'
      AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
      AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
      AND s.evidence_payload#>>'{exact_target,target_path}'=e.target_path
      AND s.evidence_payload#>>'{exact_target,repository}'=e.target_repo
      AND s.evidence_payload#>>'{exact_target,head_sha}'=e.manifest->>'head_sha'
      AND public.lf_router_downstream_authority_validate_v1(e.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID'
  ), false);
$fn$;

-- The type of a qualification subject, resolved through an existing revision.
CREATE FUNCTION private.lf_component_subject_type_v1(p_subject_type text, p_code text, p_revision text) RETURNS text
LANGUAGE sql STABLE SET search_path = pg_catalog, private AS $fn$
  SELECT r.component_type FROM private.lf_component_revisions_v1 r
    JOIN private.lf_component_types_v1 t USING (component_type)
   WHERE t.qualification_subject_type=p_subject_type AND r.component_code=p_code AND r.revision_sha256=p_revision;
$fn$;

CREATE FUNCTION private.lf_component_qualify_v1(
  p_type text, p_code text, p_revision text, p_suite_runs uuid[], p_train text
) RETURNS uuid LANGUAGE plpgsql SET search_path = pg_catalog, public, private AS $fn$
DECLARE
  candidate private.lf_component_revisions_v1%ROWTYPE;
  subject_type text;
  qualified uuid;
BEGIN
  IF NOT private.lf_component_train_authorized_v1(p_train,'QUALIFY',p_type,p_revision) THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_AUTHORITY_REQUIRED';
  END IF;
  SELECT qualification_subject_type INTO STRICT subject_type FROM private.lf_component_types_v1 WHERE component_type=p_type;
  SELECT * INTO STRICT candidate FROM private.lf_component_revisions_v1
    WHERE component_type=p_type AND component_code=p_code AND revision_sha256=p_revision;
  IF private.lf_component_compatibility_v1(p_type,p_code,p_revision)->'compatible' IS DISTINCT FROM 'true'::jsonb
     OR private.lf_component_proof_v1(subject_type,p_code,p_revision,candidate.contract_sha256,p_suite_runs) IS NOT TRUE THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_PROOF_INVALID';
  END IF;
  INSERT INTO public.lf_qualification_receipts
    (subject_type,subject_code,subject_ref,revision_sha256,classification_fingerprint,
     suite_set_fingerprint,suite_run_ids,source_execution_id,qualification_authority,created_by_execution_id,qualification_input)
    VALUES (subject_type,p_code,'supabase://private/lf_component_revisions_v1/'||p_type||'/'||p_code,p_revision,candidate.contract_sha256,
      public.lf_required_test_suite_fingerprint_v1(subject_type,p_code),p_suite_runs,p_train,'LF_COMPONENT_QUALIFICATION_V1',p_train,
      jsonb_build_object('schema_version','LF_COMPONENT_QUALIFICATION_INPUT_V1','component_type',p_type,'component_code',p_code,
        'revision_sha256',p_revision,'contract_sha256',candidate.contract_sha256,'train_execution_id',p_train))
    RETURNING qualification_id INTO qualified;
  UPDATE public.lf_qualification_receipts SET lifecycle_state_code=public.lf_lifecycle_resolve_transition_v1(
    'QUALIFICATION_LIFECYCLE',lifecycle_state_code,'START_QUALIFICATION'),updated_by_execution_id=p_train
    WHERE qualification_id=qualified;
  UPDATE public.lf_qualification_receipts SET lifecycle_state_code=public.lf_lifecycle_resolve_transition_v1(
    'QUALIFICATION_LIFECYCLE',lifecycle_state_code,'PASS_QUALIFICATION'),qualified_at=clock_timestamp(),updated_by_execution_id=p_train
    WHERE qualification_id=qualified;
  RETURN qualified;
END $fn$;

-- Revocation is itself a governed effect on the exact revision. It moves the
-- receipt through the canonical lifecycle (INVALIDATE_QUALIFICATION) and is
-- irreversible; a return to any earlier revision needs a new qualified and
-- authorized activation.
CREATE FUNCTION private.lf_component_revoke_v1(
  p_type text, p_code text, p_revision text, p_qualification uuid, p_train text
) RETURNS uuid LANGUAGE plpgsql SET search_path = pg_catalog, public, private AS $fn$
BEGIN
  IF NOT private.lf_component_train_authorized_v1(p_train,'REVOKE',p_type,p_revision) THEN
    RAISE EXCEPTION 'LF_COMPONENT_REVOCATION_AUTHORITY_REQUIRED';
  END IF;
  UPDATE public.lf_qualification_receipts q
     SET lifecycle_state_code=public.lf_lifecycle_resolve_transition_v1('QUALIFICATION_LIFECYCLE',q.lifecycle_state_code,'INVALIDATE_QUALIFICATION'),
         invalidated_at=clock_timestamp(), updated_by_execution_id=p_train
   WHERE q.qualification_id=p_qualification AND q.subject_code=p_code AND q.revision_sha256=p_revision
     AND q.qualification_authority='LF_COMPONENT_QUALIFICATION_V1' AND q.qualification_input->>'component_type'=p_type
     AND q.invalidated_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'LF_COMPONENT_REVOCATION_TARGET_INVALID'; END IF;
  RETURN p_qualification;
END $fn$;

-- Component receipts can only be written by the functions above, each under
-- the Train authority of the same exact revision. Other subject types keep
-- their own guards unchanged.
CREATE FUNCTION private.lf_component_qualification_guard_v1() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public, private AS $fn$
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
     AND OLD.subject_type IN (SELECT qualification_subject_type FROM private.lf_component_types_v1) THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_SUBJECT_UNKNOWN';
  END IF;
  IF TG_OP <> 'DELETE' AND new_component IS NULL
     AND NEW.subject_type IN (SELECT qualification_subject_type FROM private.lf_component_types_v1) THEN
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
       OR NOT EXISTS (SELECT 1 FROM private.lf_component_revisions_v1 r WHERE r.component_type=new_component
            AND r.component_code=NEW.subject_code AND r.revision_sha256=NEW.revision_sha256 AND r.contract_sha256=NEW.classification_fingerprint)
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
END $fn$;
CREATE TRIGGER lf_component_qualification_guard_v1
  BEFORE INSERT OR UPDATE OR DELETE ON public.lf_qualification_receipts
  FOR EACH ROW EXECUTE FUNCTION private.lf_component_qualification_guard_v1();

-- A pin fixed by an execution stays valid while the pinned revision and its
-- own qualification stand. Later contract or suite drift only affects new
-- executions; an explicit invalidation (revocation) still cuts the pin.
CREATE FUNCTION private.lf_component_pin_valid_v1(p_activation_id bigint) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public, private AS $fn$
  SELECT EXISTS (
    SELECT 1
      FROM private.lf_component_activations_v1 a
      JOIN private.lf_component_revisions_v1 r USING (component_type, component_code, revision_sha256)
      JOIN private.lf_component_types_v1 t USING (component_type)
      JOIN public.lf_qualification_receipts q USING (qualification_id)
     WHERE a.activation_id = p_activation_id
       AND q.subject_type = t.qualification_subject_type AND q.subject_code = r.component_code
       AND q.qualification_authority = 'LF_COMPONENT_QUALIFICATION_V1'
       AND q.revision_sha256 = r.revision_sha256
       AND q.classification_fingerprint = r.contract_sha256
       AND q.lifecycle_state_code = public.lf_lifecycle_action_target_state_v1('QUALIFICATION_LIFECYCLE', 'PASS_QUALIFICATION')
       AND q.invalidated_at IS NULL AND q.qualified_at IS NOT NULL
  );
$fn$;

-- Publication requires, in addition, the live contract and the current proof.
CREATE FUNCTION private.lf_component_activation_current_v1(p_activation_id bigint) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public, private AS $fn$
  SELECT private.lf_component_pin_valid_v1(p_activation_id) AND EXISTS (
    SELECT 1
      FROM private.lf_component_activations_v1 a
      JOIN private.lf_component_revisions_v1 r USING (component_type, component_code, revision_sha256)
      JOIN public.lf_qualification_receipts q USING (qualification_id)
     WHERE a.activation_id = p_activation_id
       AND r.contract IS NOT DISTINCT FROM private.lf_component_contract_v1(r.component_type, r.component_code)
       AND q.suite_set_fingerprint = public.lf_required_test_suite_fingerprint_v1(q.subject_type, q.subject_code)
       AND private.lf_component_proof_v1(q.subject_type,q.subject_code,r.revision_sha256,r.contract_sha256,q.suite_run_ids)
  );
$fn$;

CREATE FUNCTION private.lf_component_activate_v1(
  p_type text, p_code text, p_revision text, p_qualification uuid, p_train text
) RETURNS bigint
LANGUAGE plpgsql SET search_path = pg_catalog, public, private AS $fn$
DECLARE
  activation bigint;
BEGIN
  IF NOT private.lf_component_train_authorized_v1(p_train,'ACTIVATE',p_type,p_revision) THEN
    RAISE EXCEPTION 'LF_COMPONENT_PROMOTION_AUTHORITY_REQUIRED';
  END IF;
  -- Serialize competing publications of the same component.
  PERFORM pg_advisory_xact_lock(hashtextextended('lf_component:'||p_type||':'||p_code, 0));
  IF private.lf_component_compatibility_v1(p_type,p_code,p_revision)->'compatible' IS DISTINCT FROM 'true'::jsonb THEN
    RAISE EXCEPTION 'LF_COMPONENT_CONTRACT_INCOMPATIBLE:%',
      private.lf_component_compatibility_v1(p_type,p_code,p_revision);
  END IF;
  INSERT INTO private.lf_component_activations_v1
    (component_type, component_code, consumer_scope, revision_sha256, qualification_id, promotion_execution_id)
    VALUES (p_type, p_code, private.lf_component_scope_v1(p_type,p_code), p_revision, p_qualification, p_train)
    RETURNING activation_id INTO activation;
  IF NOT private.lf_component_activation_current_v1(activation) THEN
    RAISE EXCEPTION 'LF_COMPONENT_CONTRACT_OR_QUALIFICATION_INVALID';
  END IF;
  RETURN activation;
END $fn$;

CREATE FUNCTION private.lf_component_activation_admit_v1() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, private AS $fn$
BEGIN
  IF NOT private.lf_component_train_authorized_v1(NEW.promotion_execution_id,'ACTIVATE',NEW.component_type,NEW.revision_sha256) THEN
    RAISE EXCEPTION 'LF_COMPONENT_PROMOTION_AUTHORITY_REQUIRED';
  END IF;
  RETURN NEW;
END $fn$;
CREATE TRIGGER lf_component_activation_admit_v1
  BEFORE INSERT ON private.lf_component_activations_v1
  FOR EACH ROW EXECUTE FUNCTION private.lf_component_activation_admit_v1();

-- New executions pin the latest current activation of each component in the
-- consumer scope. If the latest activation was revoked, new executions fail
-- closed: there is no automatic return to an earlier activation or to the
-- consumer's own baseline. Only a new qualified and authorized activation
-- (of any revision, including an earlier one) reopens the component.
-- A latest activation that is no longer current because the live contract or
-- the required suites drifted is not pinned; the consumer keeps the
-- definition frozen in its own revision (owner decision, 2026-12-08).
CREATE FUNCTION private.lf_component_capture_pins_v1(p_type text, p_scope text) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, private AS $fn$
DECLARE
  latest record;
  pins jsonb := '{}'::jsonb;
BEGIN
  FOR latest IN SELECT DISTINCT ON (a.component_code) a.component_code, a.activation_id
                  FROM private.lf_component_activations_v1 a
                 WHERE a.component_type = p_type AND a.consumer_scope = p_scope
                 ORDER BY a.component_code, a.activation_id DESC
  LOOP
    IF private.lf_component_activation_current_v1(latest.activation_id) THEN
      pins := pins || jsonb_build_object(latest.component_code, latest.activation_id);
    ELSIF NOT private.lf_component_pin_valid_v1(latest.activation_id) THEN
      RAISE EXCEPTION 'LF_COMPONENT_ACTIVATION_REVOKED:%', latest.component_code;
    END IF;
  END LOOP;
  RETURN pins;
END $fn$;

CREATE FUNCTION private.lf_component_resolve_pins_v1(p_type text, p_payload jsonb, p_pins jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path = pg_catalog, private AS $fn$
DECLARE
  pinned record;
  implementation jsonb;
BEGIN
  IF private.lf_component_type_bound_v1(p_type) IS NULL THEN RETURN NULL; END IF;
  FOR pinned IN SELECT key AS component_code, value::bigint AS activation_id FROM jsonb_each_text(p_pins)
  LOOP
    SELECT r.implementation INTO implementation
      FROM private.lf_component_activations_v1 a
      JOIN private.lf_component_revisions_v1 r USING (component_type, component_code, revision_sha256)
      WHERE a.activation_id = pinned.activation_id AND a.component_type = p_type
        AND a.component_code = pinned.component_code;
    IF NOT FOUND OR NOT private.lf_component_pin_valid_v1(pinned.activation_id) THEN RETURN NULL; END IF;
    CASE p_type
      WHEN 'EVALUATOR' THEN p_payload := private.lf_evaluator_apply_v1(p_payload, pinned.component_code, implementation);
    END CASE;
    IF p_payload IS NULL THEN RETURN NULL; END IF;
  END LOOP;
  RETURN p_payload;
END $fn$;

-- EVALUATOR type: any native judge of any operation (code OPERATION/JUDGE).
-- Only version and the sequence of reasoning instructions are implementation.
-- Evidence schema, pass/block rules, assertions, source identities and all
-- consumer step contracts are part of the contract.
CREATE FUNCTION private.lf_evaluator_contract_v1(p_code text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $fn$
  WITH id AS (
    SELECT split_part(p_code,'/',1) AS operation_code, split_part(p_code,'/',2) AS judge_code
     WHERE p_code ~ '^[A-Z0-9_]+/[A-Z0-9_]+$'
  ), scope AS (
    SELECT to_jsonb(b) - ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] AS binding,
           to_jsonb(s) - ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] AS step,
           s.step_id, s.step_order
      FROM id
      JOIN public.lf_operation_step_judge_bindings b USING (operation_code, judge_code)
      JOIN public.lf_operation_step_contracts s USING (operation_code, step_id)
     WHERE b.status = 'ACTIVE_ENFORCEMENT' AND s.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')
  )
  SELECT jsonb_build_object(
    'schema', 'LF_EVALUATOR_CONTRACT_V1',
    'judge', (to_jsonb(j) - ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id','pass_if'])
      || jsonb_build_object('pass_if', j.pass_if #- '{native_evaluation_method,version}' #- '{native_evaluation_method,sequence}'),
    'consumers', (SELECT jsonb_agg(jsonb_build_object('consumer_ref', step_id, 'binding', binding, 'step', step)
                                  ORDER BY step_order, step_id) FROM scope)
  )
    FROM id JOIN public.lf_operation_judges j USING (operation_code, judge_code)
   WHERE j.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')
     AND jsonb_typeof(j.pass_if->'native_evaluation_method') = 'object'
     AND EXISTS (SELECT 1 FROM scope);
$fn$;

CREATE FUNCTION private.lf_evaluator_implementation_valid_v1(p_implementation jsonb) RETURNS boolean
LANGUAGE sql IMMUTABLE SET search_path = pg_catalog AS $fn$
  SELECT (
    jsonb_typeof(p_implementation) = 'object'
    AND jsonb_typeof(p_implementation->'version') = 'string'
    AND btrim(p_implementation->>'version') <> ''
    AND jsonb_typeof(p_implementation->'sequence') = 'array'
    AND p_implementation - ARRAY['version', 'sequence'] = '{}'::jsonb
    AND jsonb_path_exists(p_implementation, '$.sequence[0]')
    AND NOT jsonb_path_exists(p_implementation, '$.sequence[*] ? (@.type() != "string" || @ == "")')
  ) IS TRUE;
$fn$;

CREATE FUNCTION private.lf_evaluator_scope_v1(p_code text) RETURNS text
LANGUAGE sql IMMUTABLE STRICT SET search_path = pg_catalog AS $fn$
  SELECT split_part(p_code,'/',1);
$fn$;

-- Applies a pinned implementation to the judges array of a pinned operation
-- revision. Returns NULL when the judge is absent from that revision.
CREATE FUNCTION private.lf_evaluator_apply_v1(p_judges jsonb, p_code text, p_implementation jsonb) RETURNS jsonb
LANGUAGE plpgsql IMMUTABLE SET search_path = pg_catalog AS $fn$
DECLARE pos integer;
BEGIN
  SELECT (ordinality - 1)::integer INTO pos
    FROM jsonb_array_elements(p_judges) WITH ORDINALITY AS j(value, ordinality)
   WHERE value->>'operation_code' = split_part(p_code,'/',1) AND value->>'judge_code' = split_part(p_code,'/',2)
     AND jsonb_typeof(value#>'{pass_if,native_evaluation_method}') = 'object';
  IF NOT FOUND THEN RETURN NULL; END IF;
  RETURN jsonb_set(p_judges, ARRAY[pos::text, 'pass_if', 'native_evaluation_method'],
    (p_judges #> ARRAY[pos::text, 'pass_if', 'native_evaluation_method']) || p_implementation, false);
END $fn$;

INSERT INTO private.lf_component_types_v1
  (component_type, qualification_subject_type, contract_resolver, implementation_validator, consumer_scope_resolver, pin_adapter)
VALUES ('EVALUATOR', 'EVALUATOR', 'private.lf_evaluator_contract_v1(text)', 'private.lf_evaluator_implementation_valid_v1(jsonb)',
        'private.lf_evaluator_scope_v1(text)', 'private.lf_evaluator_apply_v1(jsonb,text,jsonb)');

REVOKE ALL ON FUNCTION private.lf_component_digest_v1(jsonb), private.lf_component_immutable_v1(),
  private.lf_component_type_bound_v1(text),
  private.lf_component_revision_digest_v1(text,text,jsonb,jsonb), private.lf_component_contract_v1(text,text),
  private.lf_component_scope_v1(text,text), private.lf_component_revision_admit_v1(),
  private.lf_component_compatibility_v1(text,text,text), private.lf_component_proof_v1(text,text,text,text,uuid[]),
  private.lf_component_train_authorized_v1(text,text,text,text), private.lf_component_subject_type_v1(text,text,text),
  private.lf_component_qualify_v1(text,text,text,uuid[],text), private.lf_component_revoke_v1(text,text,text,uuid,text),
  private.lf_component_qualification_guard_v1(), private.lf_component_activation_admit_v1(),
  private.lf_component_pin_valid_v1(bigint), private.lf_component_activation_current_v1(bigint),
  private.lf_component_activate_v1(text,text,text,uuid,text), private.lf_component_capture_pins_v1(text,text),
  private.lf_component_resolve_pins_v1(text,jsonb,jsonb), private.lf_evaluator_contract_v1(text),
  private.lf_evaluator_implementation_valid_v1(jsonb), private.lf_evaluator_scope_v1(text),
  private.lf_evaluator_apply_v1(jsonb,text,jsonb)
  FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE public.lf_creator_execution_revision_pin_v1 ADD COLUMN evaluator_pins jsonb
  CHECK (evaluator_pins IS NULL OR jsonb_typeof(evaluator_pins) = 'object');

-- Keep the deployed admission, grant, qualification and identity checks. Only
-- add a binding to the same insert and resolve it after historical verification.
DO $creator$
DECLARE
  definition text;
  before_insert constant text := $old$ INSERT INTO public.lf_creator_execution_revision_pin_v1(execution_id,revision_sha256,identity_sha256,pin_source)
 VALUES(e.execution_id,p_revision,public.lf_creator_execution_identity_v1(e),p_source) ON CONFLICT(execution_id) DO NOTHING;$old$;
  after_insert constant text := $new$ INSERT INTO public.lf_creator_execution_revision_pin_v1(execution_id,revision_sha256,identity_sha256,pin_source,evaluator_pins)
 SELECT e.execution_id,p_revision,public.lf_creator_execution_identity_v1(e),p_source,
        CASE WHEN p_source='NEW_EXECUTION' THEN private.lf_component_capture_pins_v1('EVALUATOR',e.operation_code) END
 WHERE NOT EXISTS (SELECT 1 FROM public.lf_creator_execution_revision_pin_v1 WHERE execution_id=e.execution_id)
 ON CONFLICT(execution_id) DO NOTHING;$new$;
  before_return constant text := $old$ RETURN jsonb_build_object('revision_sha256',h.revision_sha256,'revision_payload',h.revision_payload);$old$;
  after_return constant text := $new$ IF k.evaluator_pins IS NOT NULL AND k.evaluator_pins <> '{}'::jsonb THEN
  m := private.lf_component_resolve_pins_v1('EVALUATOR',h.revision_payload->'judges',k.evaluator_pins);
  IF m IS NULL THEN RETURN NULL; END IF;
  RETURN jsonb_build_object('revision_sha256',h.revision_sha256,'revision_payload',h.revision_payload,
                            'effective_judges',m,'evaluator_pins',k.evaluator_pins);
 END IF;
 RETURN jsonb_build_object('revision_sha256',h.revision_sha256,'revision_payload',h.revision_payload);$new$;
BEGIN
  definition := pg_get_functiondef('public.lf_creator_pin_bind_v1(text,text,text)'::regprocedure);
  IF strpos(definition,before_insert)=0 THEN RAISE EXCEPTION 'LF_EVALUATOR_CREATOR_PIN_ANCHOR_DRIFT'; END IF;
  EXECUTE replace(definition,before_insert,after_insert);

  definition := pg_get_functiondef('public.lf_creator_pinned_context_v1(text)'::regprocedure);
  IF strpos(definition,before_return)=0 THEN RAISE EXCEPTION 'LF_EVALUATOR_CREATOR_CONTEXT_ANCHOR_DRIFT'; END IF;
  EXECUTE replace(definition,before_return,after_return);
END $creator$;

CREATE OR REPLACE FUNCTION public.lf_creator_pinned_judges_v1(p_execution_id text)
RETURNS SETOF public.lf_operation_judges
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $fn$
  WITH pinned AS MATERIALIZED (SELECT public.lf_creator_pinned_context_v1(p_execution_id) AS context)
  SELECT jsonb_populate_record(NULL::public.lf_operation_judges, judges.value)
    FROM pinned, jsonb_array_elements(coalesce(context->'effective_judges', context#>'{revision_payload,judges}', '[]'::jsonb)) judges(value);
$fn$;

-- Register J18 as the first candidate through the generic registry. This adds
-- trace ordering to the native procedure while preserving the evidence
-- requirements and decision criteria. No J18-specific function is created.
DO $pilot$
DECLARE
  op constant text := 'CREACION_PERFIL_LF';
  code constant text := 'CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1';
  baseline text := public.lf_operation_revision_sha256_v1(op);
  method jsonb;
  contract jsonb;
BEGIN
  IF public.lf_qualification_current_v1('OPERATION', op, baseline) IS NOT TRUE THEN
    RAISE EXCEPTION 'LF_EVALUATOR_PILOT_BASELINE_DRIFT';
  END IF;
  SELECT pass_if->'native_evaluation_method' INTO STRICT method
    FROM public.lf_operation_judges WHERE operation_code=op AND judge_code=split_part(code,'/',2);
  contract := private.lf_component_contract_v1('EVALUATOR',code);
  IF contract IS NULL OR method->>'version' IS DISTINCT FROM 'J18_CONTEXTUAL_REVIEW_V3' THEN
    RAISE EXCEPTION 'LF_EVALUATOR_PILOT_CONTRACT_MISSING';
  END IF;
  INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
  VALUES ('EVALUATOR',code,contract,jsonb_build_object('version',method->'version','sequence',method->'sequence')),
    ('EVALUATOR',code,contract,jsonb_build_object('version','J18_CONTEXTUAL_REVIEW_V3_1',
    'sequence',method->'sequence' || jsonb_build_array(
      'Antes de emitir la decisión, ordenar la traza ya exigida por obligación y caso, y revisar cada referencia antes de consolidar los hallazgos.'
    )));
END $pilot$;

-- Router handoff aliases per component. COMPONENTE hints match the component
-- code exactly; any other target type matches a normalized phrase.
CREATE TABLE private.lf_component_aliases_v1 (
  business text NOT NULL,
  channel text NOT NULL,
  handoff_target_type text NOT NULL CHECK (handoff_target_type ~ '^[A-Z_]+$'),
  alias text NOT NULL CHECK (alias = btrim(alias) AND alias <> ''),
  component_type text NOT NULL REFERENCES private.lf_component_types_v1 (component_type),
  component_code text NOT NULL,
  PRIMARY KEY (business, channel, handoff_target_type, alias),
  CHECK (handoff_target_type = 'COMPONENTE'
         OR alias = lower(regexp_replace(alias,'[[:space:]]+',' ','g')))
);
ALTER TABLE private.lf_component_aliases_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.lf_component_aliases_v1 FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER lf_component_alias_immutable_v1
  BEFORE UPDATE OR DELETE OR TRUNCATE ON private.lf_component_aliases_v1
  FOR EACH STATEMENT EXECUTE FUNCTION private.lf_component_immutable_v1();

CREATE FUNCTION private.lf_component_handoff_target_v1(h jsonb) RETURNS jsonb
LANGUAGE sql STABLE SET search_path = pg_catalog, private AS $fn$
  SELECT jsonb_build_object('component_type', a.component_type, 'component_code', a.component_code)
    FROM private.lf_component_aliases_v1 a
   WHERE a.business = h->>'business' AND a.channel = h->>'channel'
     AND a.handoff_target_type = h#>>'{scope,target_type}'
     AND a.alias = CASE WHEN a.handoff_target_type = 'COMPONENTE' THEN h#>>'{scope,target_hint}'
                        ELSE lower(regexp_replace(btrim(h#>>'{scope,target_hint}'),'[[:space:]]+',' ','g')) END;
$fn$;

CREATE FUNCTION private.lf_component_handoff_requested_v1(h jsonb) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, private AS $fn$
  SELECT coalesce(private.lf_component_handoff_target_v1(h) IS NOT NULL, false);
$fn$;

REVOKE ALL ON FUNCTION private.lf_component_handoff_target_v1(jsonb), private.lf_component_handoff_requested_v1(jsonb)
  FROM PUBLIC, anon, authenticated, service_role;

INSERT INTO private.lf_component_aliases_v1 (business, channel, handoff_target_type, alias, component_type, component_code)
SELECT 'LF', 'PROGRAMACION', t, a, 'EVALUATOR', 'CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1'
  FROM (VALUES
    ('COMPONENTE', 'MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1'),
    ('JUDGE', 'juez 18 del profile creator'),
    ('JUDGE', 'juez número 18 del profile creator'),
    ('JUDGE', 'juez 18 del profile creator de lf'),
    ('JUDGE', 'juez número 18 del profile creator de lf')
  ) v(t, a);

-- Consumers. The handoff decision moves from lf_j18_scope_requested_v1 to the
-- registry. lf_skill_invoke_v1 asks whether any registered component is the
-- target; the trust validator's J18 repair-pilot branch asks for this exact
-- component (it still verifies the historical J18 Train effect of in-flight
-- runs; that evidence path retires in L6). Both are proven equivalent in PG17.
DO $consumers$
DECLARE
  definition text;
  anchor constant text := 'public.lf_j18_scope_requested_v1(';
  trust_anchor constant text := 'public.lf_j18_scope_requested_v1(e.manifest->''router_profile_handoff'')';
BEGIN
  definition := pg_get_functiondef('public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure);
  IF (length(definition) - length(replace(definition, anchor, ''))) / length(anchor) <> 3 THEN
    RAISE EXCEPTION 'LF_COMPONENT_HANDOFF_ANCHOR_DRIFT:lf_skill_invoke_v1';
  END IF;
  EXECUTE replace(definition, anchor, 'private.lf_component_handoff_requested_v1(');

  definition := pg_get_functiondef('public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'::regprocedure);
  IF (length(definition) - length(replace(definition, anchor, ''))) / length(anchor) <> 1
     OR strpos(definition, trust_anchor) = 0 THEN
    RAISE EXCEPTION 'LF_COMPONENT_HANDOFF_ANCHOR_DRIFT:lf_profile_execution_trust_validation_v2';
  END IF;
  EXECUTE replace(definition, trust_anchor,
    'private.lf_component_handoff_target_v1(e.manifest->''router_profile_handoff'') IS NOT DISTINCT FROM '
    || '''{"component_type":"EVALUATOR","component_code":"CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1"}''::jsonb');
END $consumers$;

COMMIT;
