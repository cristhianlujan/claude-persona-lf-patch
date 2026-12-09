-- LF Adaptive Harness, Lote 2 (modo sombra). Additive only.
-- Captures every write to public.lf_operation_execution_steps for in-scope operations
-- into an append-only ledger with three independent identities (build / artifact / evaluation),
-- versioned effect classes and dependencies, and cost telemetry (MEASURED or ESTIMATED).
-- Production behavior is unchanged: the capture trigger never blocks, never modifies the step,
-- never transfers effects or authorizations and never skips a judge.
-- It does not touch the Creator recorder, the Creator revision hash, v7/v09 canonical JSON,
-- or the modular registry (private.lf_component_*).
BEGIN;
-- Canonical DB_WRITE_TRANSPORT / Train authority, not a direct SQL publication.
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_operation_step_attempts_shadow_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'STEP_ATTEMPTS_SHADOW_TRAIN_AUTHORITY_REQUIRED'; END IF;
END $authority$;

-- Preflight: every referenced object exists and nothing of this migration exists yet.
DO $preflight$
DECLARE missing text[];
BEGIN
 SELECT array_agg(o) INTO missing FROM unnest(ARRAY[
  'public.lf_operation_execution','public.lf_operation_execution_steps','public.lf_operation_steps',
  'public.lf_operation_step_contracts','public.lf_operation_step_judge_bindings','public.lf_operation_judges',
  'public.lf_error_knowledge']) o WHERE to_regclass(o) IS NULL;
 IF missing IS NOT NULL THEN RAISE EXCEPTION 'STEP_ATTEMPTS_SHADOW_PREFLIGHT_MISSING:%',missing; END IF;
 IF to_regnamespace('private') IS NULL OR to_regprocedure('extensions.digest(bytea,text)') IS NULL THEN
  RAISE EXCEPTION 'STEP_ATTEMPTS_SHADOW_PREFLIGHT_MISSING:private_or_digest'; END IF;
 IF to_regprocedure('public.lf_creator_pinned_context_v1(text)') IS NULL THEN
  RAISE EXCEPTION 'STEP_ATTEMPTS_SHADOW_PREFLIGHT_MISSING:pinned_context_reader'; END IF;
 IF to_regclass('private.lf_operation_step_attempts_v1') IS NOT NULL
  OR to_regprocedure('private.lf_canonical_json_jcs_v1(jsonb)') IS NOT NULL THEN
  RAISE EXCEPTION 'STEP_ATTEMPTS_SHADOW_ALREADY_PRESENT'; END IF;
 IF (SELECT count(*) FROM public.lf_operation_steps WHERE operation_code='CREACION_PERFIL_LF' AND active IS TRUE)<>40 THEN
  RAISE EXCEPTION 'STEP_ATTEMPTS_SHADOW_CREATOR_STEP_SET_CHANGED'; END IF;
 IF EXISTS (SELECT 1 FROM public.lf_error_knowledge WHERE codigo='EVID-HOST-BACKTICK-URL-CORRUPTION-001') THEN
  RAISE EXCEPTION 'STEP_ATTEMPTS_SHADOW_EKB_DUPLICATE'; END IF;
END $preflight$;

-- 1. RFC 8785 (JCS) canonical JSON. Twin: sandbox/lf_contract_gate_test/adaptive_harness/lf_jcs_v1.py.
CREATE FUNCTION private.lf_jcs_number_v1(p_number jsonb) RETURNS text
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE
SET search_path=pg_catalog SET extra_float_digits=1 AS $fn$
DECLARE x float8; s text; mant text; ip text; fp text; digits text; stripped text; e integer; pt integer; k integer;
BEGIN
 IF jsonb_typeof(p_number) IS DISTINCT FROM 'number' THEN RAISE EXCEPTION 'LF_JCS_NOT_A_NUMBER'; END IF;
 x := (p_number #>> '{}')::float8;  -- correctly rounded; out-of-range raises
 IF x = 0 THEN RETURN '0'; END IF;
 IF x < 0 THEN RETURN '-' || private.lf_jcs_number_v1(to_jsonb(-x)); END IF;
 s := x::text;  -- shortest round-trip digits (extra_float_digits > 0)
 mant := split_part(s,'e',1);
 e := CASE WHEN position('e' IN s) > 0 THEN split_part(s,'e',2)::integer ELSE 0 END;
 ip := split_part(mant,'.',1); fp := split_part(mant,'.',2);
 digits := ip || fp; pt := length(ip) + e;
 stripped := ltrim(digits,'0'); pt := pt - (length(digits) - length(stripped));
 stripped := rtrim(stripped,'0'); k := length(stripped);
 IF k <= pt AND pt <= 21 THEN RETURN stripped || repeat('0', pt - k); END IF;
 IF 0 < pt AND pt <= 21 THEN RETURN left(stripped, pt) || '.' || substr(stripped, pt + 1); END IF;
 IF -6 < pt AND pt <= 0 THEN RETURN '0.' || repeat('0', -pt) || stripped; END IF;
 RETURN left(stripped,1) || CASE WHEN k > 1 THEN '.' || substr(stripped,2) ELSE '' END
  || 'e' || CASE WHEN pt - 1 >= 0 THEN '+' ELSE '-' END || abs(pt - 1)::text;
END $fn$;

CREATE FUNCTION private.lf_jcs_utf16_key_v1(p_key text) RETURNS bytea
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE SET search_path=pg_catalog AS $fn$
 SELECT coalesce(string_agg(CASE WHEN cp < 65536 THEN decode(lpad(to_hex(cp),4,'0'),'hex')
   ELSE decode(lpad(to_hex(55296 + ((cp - 65536) >> 10)),4,'0') || lpad(to_hex(56320 + ((cp - 65536) & 1023)),4,'0'),'hex') END,
   ''::bytea ORDER BY o), ''::bytea)
 FROM (SELECT ascii(c) AS cp, o FROM regexp_split_to_table(p_key,'') WITH ORDINALITY AS t(c,o)) z
$fn$;

CREATE FUNCTION private.lf_canonical_json_jcs_v1(p jsonb) RETURNS text
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE SET search_path=pg_catalog AS $fn$
DECLARE t text := jsonb_typeof(p);
BEGIN
 IF t = 'object' THEN
  -- UTF-16 code-unit order. For objects whose keys are all in the BMP, UTF-8 byte order is identical.
  IF EXISTS (SELECT 1 FROM jsonb_object_keys(p) k WHERE k ~ '[\U00010000-\U0010FFFF]') THEN
   RETURN '{' || coalesce((SELECT string_agg(to_json(e.key)::text || ':' || private.lf_canonical_json_jcs_v1(e.value), ','
     ORDER BY private.lf_jcs_utf16_key_v1(e.key)) FROM jsonb_each(p) e), '') || '}';
  END IF;
  RETURN '{' || coalesce((SELECT string_agg(to_json(e.key)::text || ':' || private.lf_canonical_json_jcs_v1(e.value), ','
    ORDER BY convert_to(e.key,'UTF8')) FROM jsonb_each(p) e), '') || '}';
 ELSIF t = 'array' THEN
  RETURN '[' || coalesce((SELECT string_agg(private.lf_canonical_json_jcs_v1(a.v), ',' ORDER BY a.o)
    FROM jsonb_array_elements(p) WITH ORDINALITY AS a(v,o)), '') || ']';
 ELSIF t = 'number' THEN
  RETURN private.lf_jcs_number_v1(p);
 ELSIF t = 'string' THEN
  RETURN to_json(p #>> '{}')::text;
 END IF;
 RETURN p::text;  -- true, false, null
END $fn$;

CREATE FUNCTION private.lf_canonical_sha256_v1(p jsonb) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE SET search_path=pg_catalog AS $fn$
 SELECT encode(extensions.digest(convert_to(private.lf_canonical_json_jcs_v1(p),'UTF8'),'sha256'),'hex')
$fn$;

-- 2. Append-only guard shared by the versioned tables and the ledger.
CREATE FUNCTION private.fn_lf_harness_append_only_guard_v1() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
BEGIN RAISE EXCEPTION 'LF_HARNESS_APPEND_ONLY:%:%', TG_TABLE_NAME, TG_OP; END $fn$;

-- 3. Versioned classification (outside the Creator contract, so the Creator revision hash is unchanged).
CREATE TABLE private.lf_harness_step_class_v1 (
 operation_code text NOT NULL,
 classification_version integer NOT NULL CHECK (classification_version > 0),
 classified_for_revision_sha256 text NOT NULL CHECK (classified_for_revision_sha256 ~ '^[0-9a-f]{64}$'),
 step_id text NOT NULL,
 effect_class text NOT NULL CHECK (effect_class IN ('EFFECT','AUTHORIZATION','DETERMINISTIC_READ','COGNITIVE_RESULT')),
 destination_phase text CHECK (destination_phase IN ('PRELIMINARY','DEFINITIVE')),
 facets jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(facets)='array'),
 dependency_mode text NOT NULL DEFAULT 'DECLARED' CHECK (dependency_mode IN ('DECLARED','OBSERVED_CONSUMPTION')),
 parallel_group text,
 parallel_condition text CHECK (parallel_condition IS NULL OR parallel_condition='INDEPENDENCE_PROVEN_ON_FROZEN_CANDIDATE'),
 never_reuse boolean NOT NULL DEFAULT false,
 rationale text NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY (operation_code, classification_version, step_id),
 CHECK ((parallel_group IS NULL) = (parallel_condition IS NULL))
);

CREATE TABLE private.lf_harness_step_edges_v1 (
 operation_code text NOT NULL,
 dependency_version integer NOT NULL CHECK (dependency_version > 0),
 step_id text NOT NULL,
 input_kind text NOT NULL CHECK (input_kind IN ('STEP','REQUEST','CANDIDATE_TREE','SOURCE_REVISION','ALL_PRIOR')),
 depends_on_step_id text,
 derivation text NOT NULL CHECK (derivation IN ('INFERRED_SEMANTIC','OBSERVED_CONSUMPTION')),
 created_at timestamptz NOT NULL DEFAULT now(),
 CHECK ((input_kind='STEP') = (depends_on_step_id IS NOT NULL)),
 UNIQUE NULLS NOT DISTINCT (operation_code, dependency_version, step_id, input_kind, depends_on_step_id)
);

CREATE TABLE private.lf_harness_normalization_keys_v1 (
 normalization_version integer NOT NULL CHECK (normalization_version > 0),
 key_name text NOT NULL,
 reason text NOT NULL CHECK (reason IN ('JUDGE_ENVELOPE','RECORDER_ENVELOPE','EXECUTION_IDENTIFIER')),
 created_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY (normalization_version, key_name)
);

-- Generic per-operation configuration: no per-step or per-operation code.
-- input_locators: manifest JSON paths per input kind (first non-null wins).
CREATE TABLE private.lf_harness_shadow_scope_v1 (
 operation_code text PRIMARY KEY,
 enabled boolean NOT NULL,
 classification_version integer NOT NULL,
 dependency_version integer NOT NULL,
 normalization_version integer NOT NULL,
 input_locators jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(input_locators)='object'),
 mode text NOT NULL DEFAULT 'SHADOW' CHECK (mode='SHADOW'),
 updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE private.lf_harness_evidence_integrity_patterns_v1 (
 code text PRIMARY KEY,
 pattern_regex text NOT NULL,
 active boolean NOT NULL DEFAULT true,
 created_at timestamptz NOT NULL DEFAULT now()
);

-- 4. Append-only attempts ledger. Only successful captures are written here; capture failures go to the
--    PostgreSQL server log (existing diagnostic channel, independent of this ledger).
CREATE TABLE private.lf_operation_step_attempts_v1 (
 attempt_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 execution_id text NOT NULL,
 step_id text NOT NULL,
 step_order integer NOT NULL,
 attempt_no integer NOT NULL,
 tg_op text NOT NULL CHECK (tg_op IN ('INSERT','UPDATE')),
 step_status text NOT NULL,
 step_observed_at timestamptz,
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 operation_code text NOT NULL,
 target_code text NOT NULL,
 operation_revision_sha256 text,
 contract_source text NOT NULL CHECK (contract_source IN ('PINNED_REVISION','LIVE_CONTRACT','UNVERIFIABLE_REVISION')),
 identity_verifiable boolean NOT NULL,
 execution_mode text,
 model_id text,
 classification_version integer,
 dependency_version integer,
 normalization_version integer,
 effect_class text NOT NULL,
 outcome text NOT NULL CHECK (outcome IN ('CLEAN','RETURN','BLOCKED','FAIL','OTHER')),
 build_sha256 text NOT NULL CHECK (build_sha256 ~ '^[0-9a-f]{64}$'),
 artifact_sha256 text NOT NULL CHECK (artifact_sha256 ~ '^[0-9a-f]{64}$'),
 evaluation_sha256 text NOT NULL CHECK (evaluation_sha256 ~ '^[0-9a-f]{64}$'),
 build_inputs jsonb NOT NULL,
 build_inputs_complete boolean NOT NULL,
 missing_inputs jsonb,
 dependency_source text,
 reuse_decision text NOT NULL CHECK (reuse_decision IN ('FULL_BUILD_AND_JUDGE','REUSE_ARTIFACT_REJUDGE','WOULD_REUSE_SHADOW')),
 reuse_reason text,
 would_reuse_from_attempt_id bigint,
 artifact_equal_to_reuse_source boolean,
 effect_idempotency_key text,
 effect_repeat_of_attempt_id bigint,
 rerun_required_facets jsonb,
 artifact_bytes integer,
 tokens_in integer,
 tokens_out integer,
 model_calls integer,
 worker_ms integer,
 judge_ms integer,
 telemetry_source text CHECK (telemetry_source IN ('MEASURED','ESTIMATED')),
 wall_ms_since_previous_attempt numeric,
 harness_overhead_ms numeric NOT NULL,
 evidence_integrity_findings jsonb NOT NULL DEFAULT '[]'::jsonb
);
CREATE INDEX lf_step_attempts_exec_step_idx ON private.lf_operation_step_attempts_v1 (execution_id, step_id, attempt_id);
CREATE INDEX lf_step_attempts_build_idx ON private.lf_operation_step_attempts_v1 (operation_code, target_code, step_id, build_sha256);
CREATE INDEX lf_step_attempts_effect_idx ON private.lf_operation_step_attempts_v1 (effect_idempotency_key) WHERE effect_idempotency_key IS NOT NULL;

CREATE TRIGGER trg_lf_harness_step_class_v1_append_only BEFORE UPDATE OR DELETE ON private.lf_harness_step_class_v1
 FOR EACH ROW EXECUTE FUNCTION private.fn_lf_harness_append_only_guard_v1();
CREATE TRIGGER trg_lf_harness_step_class_v1_no_truncate BEFORE TRUNCATE ON private.lf_harness_step_class_v1
 FOR EACH STATEMENT EXECUTE FUNCTION private.fn_lf_harness_append_only_guard_v1();
CREATE TRIGGER trg_lf_harness_step_edges_v1_append_only BEFORE UPDATE OR DELETE ON private.lf_harness_step_edges_v1
 FOR EACH ROW EXECUTE FUNCTION private.fn_lf_harness_append_only_guard_v1();
CREATE TRIGGER trg_lf_harness_step_edges_v1_no_truncate BEFORE TRUNCATE ON private.lf_harness_step_edges_v1
 FOR EACH STATEMENT EXECUTE FUNCTION private.fn_lf_harness_append_only_guard_v1();
CREATE TRIGGER trg_lf_harness_normalization_keys_v1_append_only BEFORE UPDATE OR DELETE ON private.lf_harness_normalization_keys_v1
 FOR EACH ROW EXECUTE FUNCTION private.fn_lf_harness_append_only_guard_v1();
CREATE TRIGGER trg_lf_harness_normalization_keys_v1_no_truncate BEFORE TRUNCATE ON private.lf_harness_normalization_keys_v1
 FOR EACH STATEMENT EXECUTE FUNCTION private.fn_lf_harness_append_only_guard_v1();
CREATE TRIGGER trg_lf_harness_evidence_integrity_patterns_v1_append_only BEFORE UPDATE OR DELETE ON private.lf_harness_evidence_integrity_patterns_v1
 FOR EACH ROW EXECUTE FUNCTION private.fn_lf_harness_append_only_guard_v1();
CREATE TRIGGER trg_lf_harness_evidence_integrity_patterns_v1_no_truncate BEFORE TRUNCATE ON private.lf_harness_evidence_integrity_patterns_v1
 FOR EACH STATEMENT EXECUTE FUNCTION private.fn_lf_harness_append_only_guard_v1();
CREATE TRIGGER trg_lf_operation_step_attempts_v1_append_only BEFORE UPDATE OR DELETE ON private.lf_operation_step_attempts_v1
 FOR EACH ROW EXECUTE FUNCTION private.fn_lf_harness_append_only_guard_v1();
CREATE TRIGGER trg_lf_operation_step_attempts_v1_no_truncate BEFORE TRUNCATE ON private.lf_operation_step_attempts_v1
 FOR EACH STATEMENT EXECUTE FUNCTION private.fn_lf_harness_append_only_guard_v1();

ALTER TABLE private.lf_harness_step_class_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.lf_harness_step_edges_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.lf_harness_normalization_keys_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.lf_harness_shadow_scope_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.lf_harness_evidence_integrity_patterns_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.lf_operation_step_attempts_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.lf_harness_step_class_v1, private.lf_harness_step_edges_v1, private.lf_harness_normalization_keys_v1,
 private.lf_harness_shadow_scope_v1, private.lf_harness_evidence_integrity_patterns_v1, private.lf_operation_step_attempts_v1 FROM PUBLIC, anon, authenticated, service_role;

-- 5. Seeds: classification v1 and dependencies v1 (doc §9.4 with the owner's precisions of 2026-12-09).
INSERT INTO private.lf_harness_step_class_v1
 (operation_code,classification_version,classified_for_revision_sha256,step_id,effect_class,destination_phase,facets,dependency_mode,parallel_group,parallel_condition,never_reuse,rationale)
SELECT 'CREACION_PERFIL_LF',1,'452b657ed941e3031566a681c93e28de28a7e2e9bdfa05227fde3dc493bd79b4',
 v.step_id,v.effect_class,v.destination_phase,coalesce(v.facets,'[]'::jsonb),coalesce(v.dependency_mode,'DECLARED'),
 v.parallel_group,CASE WHEN v.parallel_group IS NOT NULL THEN 'INDEPENDENCE_PROVEN_ON_FROZEN_CANDIDATE' END,coalesce(v.never_reuse,false),v.rationale
FROM (VALUES
 ('init_execution','EFFECT',NULL,NULL::jsonb,NULL,NULL,NULL::boolean,'Creates the execution; never transferred, idempotency checked before repeat'),
 ('router','DETERMINISTIC_READ',NULL,NULL,NULL,NULL,NULL,'Router read of the literal request'),
 ('operational_source','DETERMINISTIC_READ',NULL,NULL,NULL,NULL,NULL,'Operational source read'),
 ('creator_asset','DETERMINISTIC_READ',NULL,NULL,NULL,NULL,NULL,'Creator asset read'),
 ('repo_matrix_read','DETERMINISTIC_READ',NULL,NULL,NULL,NULL,NULL,'Repository matrix read at the main revision'),
 ('contract_read','DETERMINISTIC_READ',NULL,NULL,NULL,NULL,NULL,'Profile contract read at the main revision'),
 ('repo_inventory_full','DETERMINISTIC_READ',NULL,NULL,NULL,NULL,NULL,'Inventory of the candidate tree'),
 ('destination_validate','DETERMINISTIC_READ','PRELIMINARY',NULL,NULL,NULL,NULL,'Preliminary destination validation; definitive resolution is pre_destination_resolution_gate after classification'),
 ('intake','COGNITIVE_RESULT',NULL,NULL,NULL,NULL,NULL,'Interprets the request against the contract'),
 ('duplicate_check','COGNITIVE_RESULT',NULL,'[{"facet":"duplicate_lookup","effect_class":"DETERMINISTIC_READ","always_rerun":true},{"facet":"duplicate_interpretation","effect_class":"COGNITIVE_RESULT","consumes_facet":"duplicate_lookup"}]'::jsonb,NULL,NULL,NULL,'Deterministic lookup and cognitive interpretation inside the same step; the lookup always re-runs, only the interpretation is a reuse candidate'),
 ('classification','COGNITIVE_RESULT',NULL,NULL,NULL,NULL,NULL,'Profile classification'),
 ('generic_vs_specific','COGNITIVE_RESULT',NULL,NULL,NULL,NULL,NULL,'Naming decision'),
 ('research_pack','COGNITIVE_RESULT',NULL,NULL,NULL,NULL,NULL,'Research pack'),
 ('research_to_rules_matrix','COGNITIVE_RESULT',NULL,NULL,NULL,NULL,NULL,'Research to rules'),
 ('decision_matrix','COGNITIVE_RESULT',NULL,NULL,NULL,NULL,NULL,'Decision matrix'),
 ('canonical_design','COGNITIVE_RESULT',NULL,NULL,NULL,NULL,NULL,'Canonical design'),
 ('operational_evidence_pack_check','COGNITIVE_RESULT',NULL,NULL,NULL,NULL,NULL,'Evidence pack check'),
 ('step_depth_validation','COGNITIVE_RESULT',NULL,NULL,NULL,NULL,NULL,'Depth over all prior steps'),
 ('pack_internal_depth_validation','COGNITIVE_RESULT',NULL,NULL,NULL,'DEPTH_VALIDATIONS_180_240',NULL,'Parallel only when independence is proven on a frozen candidate'),
 ('examples_depth_validation','COGNITIVE_RESULT',NULL,NULL,NULL,'DEPTH_VALIDATIONS_180_240',NULL,'Parallel only when independence is proven on a frozen candidate'),
 ('evals_depth_validation','COGNITIVE_RESULT',NULL,NULL,NULL,'DEPTH_VALIDATIONS_180_240',NULL,'Parallel only when independence is proven on a frozen candidate'),
 ('judge_depth_validation','COGNITIVE_RESULT',NULL,NULL,NULL,'DEPTH_VALIDATIONS_180_240',NULL,'Parallel only when independence is proven on a frozen candidate'),
 ('schema_depth_validation','COGNITIVE_RESULT',NULL,NULL,NULL,'DEPTH_VALIDATIONS_180_240',NULL,'Parallel only when independence is proven on a frozen candidate'),
 ('output_modes_validation','COGNITIVE_RESULT',NULL,NULL,NULL,'DEPTH_VALIDATIONS_180_240',NULL,'Parallel only when independence is proven on a frozen candidate'),
 ('blocking_overrides_validation','COGNITIVE_RESULT',NULL,NULL,NULL,'DEPTH_VALIDATIONS_180_240',NULL,'Parallel only when independence is proven on a frozen candidate'),
 ('completeness','COGNITIVE_RESULT',NULL,NULL,NULL,NULL,NULL,'Completeness over validations'),
 ('compatibility','COGNITIVE_RESULT',NULL,NULL,NULL,NULL,NULL,'Compatibility'),
 ('rubric','COGNITIVE_RESULT',NULL,NULL,NULL,NULL,NULL,'Rubric'),
 ('sandbox','COGNITIVE_RESULT',NULL,NULL,'OBSERVED_CONSUMPTION',NULL,NULL,'Dependencies derived from the artifacts and tests actually consumed; empty or unverifiable consumed_refs never close'),
 ('manifest','COGNITIVE_RESULT',NULL,NULL,NULL,NULL,NULL,'Manifest'),
 ('rule_trace','COGNITIVE_RESULT',NULL,NULL,NULL,NULL,NULL,'Rule trace'),
 ('partial_scope_guard','AUTHORIZATION',NULL,NULL,NULL,NULL,NULL,'Scope authorization; never transferred'),
 ('pre_destination_resolution_gate','AUTHORIZATION','DEFINITIVE',NULL,NULL,NULL,NULL,'Definitive destination resolution after classification; never transferred'),
 ('pre_write_execution_binding_gate','AUTHORIZATION',NULL,NULL,NULL,NULL,NULL,'Pre-write binding; never transferred'),
 ('github_write','EFFECT',NULL,NULL,NULL,NULL,NULL,'Repository write; never transferred, idempotency checked before repeat'),
 ('github_readback','DETERMINISTIC_READ',NULL,NULL,NULL,NULL,NULL,'Always re-runs after the write'),
 ('evidence_log','EFFECT',NULL,NULL,NULL,NULL,NULL,'Event write; never transferred'),
 ('contract_judge','AUTHORIZATION',NULL,NULL,NULL,NULL,NULL,'Final contract judge; never transferred'),
 ('close','EFFECT',NULL,NULL,NULL,NULL,NULL,'Closes the execution; never transferred'),
 ('report_output','COGNITIVE_RESULT',NULL,NULL,NULL,NULL,true,'Report of this execution; never reused')
) AS v(step_id,effect_class,destination_phase,facets,dependency_mode,parallel_group,never_reuse,rationale);

INSERT INTO private.lf_harness_step_edges_v1 (operation_code,dependency_version,step_id,input_kind,depends_on_step_id,derivation)
SELECT 'CREACION_PERFIL_LF',1,v.step_id,CASE WHEN v.dep LIKE '@%' THEN substr(v.dep,2) ELSE 'STEP' END,
 CASE WHEN v.dep LIKE '@%' THEN NULL ELSE v.dep END,
 'INFERRED_SEMANTIC'
FROM (VALUES
 ('init_execution','@REQUEST'),('router','@REQUEST'),('creator_asset','operational_source'),
 ('repo_matrix_read','@SOURCE_REVISION'),('contract_read','@SOURCE_REVISION'),
 ('repo_inventory_full','repo_matrix_read'),('repo_inventory_full','@CANDIDATE_TREE'),
 ('destination_validate','repo_matrix_read'),('destination_validate','repo_inventory_full'),
 ('intake','@REQUEST'),('intake','contract_read'),
 ('duplicate_check','intake'),('duplicate_check','operational_source'),
 ('classification','intake'),('classification','duplicate_check'),('classification','contract_read'),
 ('generic_vs_specific','classification'),
 ('research_pack','classification'),('research_pack','intake'),
 ('research_to_rules_matrix','research_pack'),
 ('decision_matrix','research_to_rules_matrix'),('decision_matrix','classification'),
 ('canonical_design','decision_matrix'),('canonical_design','research_to_rules_matrix'),('canonical_design','contract_read'),('canonical_design','@CANDIDATE_TREE'),
 ('operational_evidence_pack_check','canonical_design'),('operational_evidence_pack_check','@CANDIDATE_TREE'),
 ('step_depth_validation','@ALL_PRIOR'),
 ('compatibility','router'),('compatibility','creator_asset'),('compatibility','repo_matrix_read'),('compatibility','@CANDIDATE_TREE'),
 ('rule_trace','research_to_rules_matrix'),('rule_trace','decision_matrix'),('rule_trace','canonical_design'),
 ('partial_scope_guard','@ALL_PRIOR'),
 ('pre_destination_resolution_gate','destination_validate'),('pre_destination_resolution_gate','classification'),
 ('pre_write_execution_binding_gate','manifest'),('pre_write_execution_binding_gate','pre_destination_resolution_gate'),
 ('github_write','pre_write_execution_binding_gate'),('github_readback','github_write'),
 ('contract_judge','@ALL_PRIOR'),('close','contract_judge'),('report_output','@ALL_PRIOR')
) AS v(step_id,dep)
UNION ALL
SELECT 'CREACION_PERFIL_LF',1,d.step_id,'STEP',u.dep,'INFERRED_SEMANTIC'
FROM unnest(ARRAY['pack_internal_depth_validation','examples_depth_validation','evals_depth_validation','judge_depth_validation',
  'schema_depth_validation','output_modes_validation','blocking_overrides_validation']) d(step_id)
CROSS JOIN unnest(ARRAY['canonical_design','contract_read']) u(dep)
UNION ALL
SELECT 'CREACION_PERFIL_LF',1,d.step_id,'CANDIDATE_TREE',NULL,'INFERRED_SEMANTIC'
FROM unnest(ARRAY['pack_internal_depth_validation','examples_depth_validation','evals_depth_validation','judge_depth_validation',
  'schema_depth_validation','output_modes_validation','blocking_overrides_validation','completeness','rubric','manifest']) d(step_id)
UNION ALL
SELECT 'CREACION_PERFIL_LF',1,c.step_id,'STEP',v.dep,'INFERRED_SEMANTIC'
FROM unnest(ARRAY['completeness','rubric','manifest']) c(step_id)
CROSS JOIN unnest(ARRAY['step_depth_validation','pack_internal_depth_validation','examples_depth_validation','evals_depth_validation',
  'judge_depth_validation','schema_depth_validation','output_modes_validation','blocking_overrides_validation']) v(dep)
UNION ALL
SELECT 'CREACION_PERFIL_LF',1,'completeness','STEP','contract_read','INFERRED_SEMANTIC'
UNION ALL
SELECT 'CREACION_PERFIL_LF',1,'rubric','STEP','canonical_design','INFERRED_SEMANTIC';

INSERT INTO private.lf_harness_normalization_keys_v1 (normalization_version,key_name,reason)
SELECT 1,k,r FROM (VALUES
 ('step_result','JUDGE_ENVELOPE'),('blocking_codes','JUDGE_ENVELOPE'),('blocking_findings','JUDGE_ENVELOPE'),
 ('derived_result','JUDGE_ENVELOPE'),('derived_by_judge','JUDGE_ENVELOPE'),('mini_judge_code','JUDGE_ENVELOPE'),
 ('mini_judge_result','JUDGE_ENVELOPE'),('assertions_checked','JUDGE_ENVELOPE'),('hard_fails_checked','JUDGE_ENVELOPE'),
 ('missing_pass_items','JUDGE_ENVELOPE'),('triggered_fail_items','JUDGE_ENVELOPE'),('return_to_worker_reasons','JUDGE_ENVELOPE'),
 ('judge_jsonb_shape_compatibility','JUDGE_ENVELOPE'),('manual_status_accepted_only_if_matches_derived','JUDGE_ENVELOPE'),
 ('caller_assertions_ignored','JUDGE_ENVELOPE'),('trust_validation','JUDGE_ENVELOPE'),
 ('attempt_history','RECORDER_ENVELOPE'),('recorded_by_rpc','RECORDER_ENVELOPE'),('core_recorder','RECORDER_ENVELOPE'),
 ('blocked_by_recorder','RECORDER_ENVELOPE'),('harness_telemetry','RECORDER_ENVELOPE'),
 ('execution_id','EXECUTION_IDENTIFIER'),('observed_at','EXECUTION_IDENTIFIER')
) AS v(k,r);

INSERT INTO private.lf_harness_shadow_scope_v1
 (operation_code,enabled,classification_version,dependency_version,normalization_version,input_locators)
VALUES ('CREACION_PERFIL_LF',true,1,1,1,
 '{"CANDIDATE_TREE":[["creator_continuity_binding","candidate_tree"],["candidate_tree"]],"SOURCE_REVISION":[["exact_source_head"]],"OPERATION_REVISION":[["creator_continuity_binding","operation_revision_sha256"],["operation_revision_sha256"]],"EXECUTION_MODE":[["execution_mode"]],"MODEL_ID":[["model_id"]]}'::jsonb);

INSERT INTO private.lf_harness_evidence_integrity_patterns_v1 (code,pattern_regex)
VALUES ('EVID-HOST-BACKTICK-URL-CORRUPTION-001','://` ');

-- 6. Shadow capture (generic; driven only by the configuration tables above).
--    Never blocks or modifies the step write. Any capture error is caught and reported with
--    RAISE WARNING 'LF_STEP_ATTEMPT_SHADOW_CAPTURE_FAILED' to the PostgreSQL server log, which does not
--    depend on this ledger. Ledger rows roll back together with the step write they describe.
CREATE FUNCTION private.lf_harness_manifest_locate_v1(p_manifest jsonb, p_locators jsonb, p_kind text) RETURNS text
LANGUAGE sql IMMUTABLE PARALLEL SAFE SET search_path=pg_catalog AS $fn$
 SELECT p_manifest #>> ARRAY(SELECT jsonb_array_elements_text(l.path))
 FROM jsonb_array_elements(coalesce(p_locators -> p_kind, '[]'::jsonb)) WITH ORDINALITY AS l(path, o)
 WHERE p_manifest #>> ARRAY(SELECT jsonb_array_elements_text(l.path)) IS NOT NULL
 ORDER BY l.o LIMIT 1
$fn$;

CREATE FUNCTION private.fn_lf_step_attempt_shadow_capture_v1() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE
 t0 timestamptz := clock_timestamp();
 v_exec public.lf_operation_execution%ROWTYPE;
 v_scope private.lf_harness_shadow_scope_v1%ROWTYPE;
 v_class private.lf_harness_step_class_v1%ROWTYPE;
 v_loc jsonb; v_attempt_no integer;
 v_contract jsonb; v_contract_source text := 'LIVE_CONTRACT'; v_ctx jsonb; v_rev text; v_verifiable boolean := true;
 v_judge jsonb; v_binding jsonb; v_drop text[];
 v_artifact jsonb; v_artifact_jcs text; v_artifact_sha text; v_eval_sha text; v_build_sha text;
 v_worker_view jsonb; v_upstream jsonb := '{}'::jsonb; v_missing jsonb := '[]'::jsonb;
 v_dep_source text := 'DECLARED'; v_edge record; v_sha text; v_consumed jsonb; v_order integer;
 v_build_inputs jsonb; v_complete boolean; v_outcome text;
 v_decision text; v_reason text; v_from bigint; v_from_artifact text; v_effect_key text; v_effect_repeat bigint;
 v_tel jsonb; v_source text; v_prev timestamptz; v_findings jsonb;
BEGIN
 IF TG_OP = 'UPDATE' AND NEW.status IS NOT DISTINCT FROM OLD.status
    AND NEW.evidence_payload IS NOT DISTINCT FROM OLD.evidence_payload THEN
  RETURN NULL;
 END IF;
 BEGIN
  SELECT * INTO v_exec FROM public.lf_operation_execution WHERE execution_id = NEW.execution_id;
  SELECT * INTO v_scope FROM private.lf_harness_shadow_scope_v1 WHERE operation_code = v_exec.operation_code AND enabled;
  IF NOT FOUND THEN RETURN NULL; END IF;
  v_loc := v_scope.input_locators;

  SELECT count(*) + 1 INTO v_attempt_no FROM private.lf_operation_step_attempts_v1 a
   WHERE a.execution_id = NEW.execution_id AND a.step_id = NEW.step_id;
  SELECT * INTO v_class FROM private.lf_harness_step_class_v1 c
   WHERE c.operation_code = v_exec.operation_code AND c.classification_version = v_scope.classification_version AND c.step_id = NEW.step_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'LF_HARNESS_STEP_UNCLASSIFIED:%', NEW.step_id; END IF;

  -- Worker-visible contract and judge. When the scope declares an OPERATION_REVISION locator the execution is
  -- revision-pinned: the pinned revision is resolved statically through the existing pinned-context reader
  -- (it returns NULL for executions it cannot verify). If it cannot be determined, or disagrees with the
  -- manifest, the identity is recorded as not verifiable and excluded from reuse. Otherwise live rows apply.
  v_rev := private.lf_harness_manifest_locate_v1(v_exec.manifest, v_loc, 'OPERATION_REVISION');
  IF v_loc ? 'OPERATION_REVISION' THEN
   BEGIN
    v_ctx := public.lf_creator_pinned_context_v1(NEW.execution_id);
   EXCEPTION WHEN OTHERS THEN v_ctx := NULL;
   END;
   IF v_ctx IS NOT NULL AND (v_rev IS NULL OR v_rev = v_ctx->>'revision_sha256') THEN
    v_rev := v_ctx->>'revision_sha256';
    SELECT st INTO v_contract FROM jsonb_array_elements(v_ctx #> '{revision_payload,steps}') st WHERE st->>'step_id' = NEW.step_id LIMIT 1;
    SELECT jd INTO v_judge FROM jsonb_array_elements(coalesce(v_ctx->'effective_judges', v_ctx #> '{revision_payload,judges}')) jd
     WHERE jd->>'judge_code' = v_contract->>'mini_judge_code' LIMIT 1;
    v_contract_source := 'PINNED_REVISION';
   END IF;
   IF v_contract IS NULL THEN v_contract_source := 'UNVERIFIABLE_REVISION'; v_verifiable := false; END IF;
  END IF;
  IF v_contract IS NULL THEN
   SELECT to_jsonb(c) INTO v_contract FROM public.lf_operation_step_contracts c
    WHERE c.operation_code = v_exec.operation_code AND c.step_id = NEW.step_id;
   SELECT to_jsonb(j) INTO v_judge FROM public.lf_operation_judges j
    WHERE j.operation_code = v_exec.operation_code AND j.judge_code = v_contract->>'mini_judge_code';
  END IF;
  IF v_contract IS NULL THEN RAISE EXCEPTION 'LF_HARNESS_CONTRACT_NOT_FOUND:%', NEW.step_id; END IF;
  SELECT to_jsonb(b) INTO v_binding FROM public.lf_operation_step_judge_bindings b
   WHERE b.operation_code = v_exec.operation_code AND b.step_id = NEW.step_id AND b.status = 'ACTIVE_ENFORCEMENT';

  -- Artifact identity: normalized output, judge/recorder envelope and execution identifiers removed.
  SELECT array_agg(k.key_name) INTO v_drop FROM private.lf_harness_normalization_keys_v1 k
   WHERE k.normalization_version = v_scope.normalization_version;
  v_artifact := NEW.evidence_payload - coalesce(v_drop, ARRAY[]::text[]);
  v_artifact_jcs := private.lf_canonical_json_jcs_v1(v_artifact);
  v_artifact_sha := encode(extensions.digest(convert_to(v_artifact_jcs,'UTF8'),'sha256'),'hex');

  -- Evaluation identity: artifact + judge revision + rubric. Recorded only; the judge always runs.
  v_eval_sha := private.lf_canonical_sha256_v1(jsonb_build_object(
   'artifact_sha256', v_artifact_sha,
   'judge', jsonb_build_object('judge_code', v_judge->'judge_code', 'judge_sha', v_judge->'judge_sha',
     'pass_if', v_judge->'pass_if', 'fail_if', v_judge->'fail_if', 'result_values', v_judge->'result_values'),
   'binding', jsonb_build_object('clean', v_binding->'clean_result_value', 'blocked', v_binding->'blocked_result_value',
     'return', v_binding->'return_result_value', 'required_evidence_keys', v_binding->'required_evidence_keys'),
   'rubric', jsonb_build_object('pass_condition', v_contract->'pass_condition', 'block_condition', v_contract->'block_condition',
     'fail_condition', v_contract->'fail_condition'),
   'normalization_version', v_scope.normalization_version));

  -- Build identity: worker-visible contract + resolved upstream + mode/model. Excludes the judge and the operation revision hash.
  v_worker_view := jsonb_build_object('step_id', NEW.step_id, 'purpose', v_contract->'purpose',
   'input_required', v_contract->'input_required', 'output_payload', v_contract->'output_payload',
   'pass_condition', v_contract->'pass_condition', 'block_condition', v_contract->'block_condition',
   'fail_condition', v_contract->'fail_condition', 'required_evidence_keys', v_contract->'required_evidence_keys',
   'resolver_ref', v_contract->'resolver_ref', 'execution_sql', v_contract->'execution_sql', 'blocking_code', v_contract->'blocking_code');

  SELECT coalesce(s.execution_order, -1) INTO v_order FROM public.lf_operation_steps s
   WHERE s.operation_code = v_exec.operation_code AND s.step_id = NEW.step_id;
  -- Observed consumption: closure is complete only when consumed_refs is a non-empty array whose every entry
  -- names an earlier classified step (string or {"step_id"}). Empty, absent or unverifiable refs never close.
  IF v_class.dependency_mode = 'OBSERVED_CONSUMPTION' THEN
   v_dep_source := 'OBSERVED_CONSUMPTION';
   v_consumed := CASE WHEN jsonb_typeof(NEW.evidence_payload->'consumed_refs') = 'array' THEN NEW.evidence_payload->'consumed_refs' ELSE '[]'::jsonb END;
   IF jsonb_array_length(v_consumed) = 0 OR EXISTS (
     SELECT 1 FROM jsonb_array_elements(v_consumed) r
     WHERE NOT EXISTS (SELECT 1 FROM private.lf_harness_step_class_v1 c JOIN public.lf_operation_steps s
        ON s.operation_code = c.operation_code AND s.step_id = c.step_id AND s.active IS TRUE
       WHERE c.operation_code = v_exec.operation_code AND c.classification_version = v_scope.classification_version
         AND c.step_id = CASE jsonb_typeof(r.value) WHEN 'string' THEN r.value #>> '{}' WHEN 'object' THEN r.value->>'step_id' END
         AND coalesce(s.execution_order, -1) < v_order)) THEN
    v_dep_source := 'CONSUMPTION_UNVERIFIABLE';
    v_missing := v_missing || '"consumed_refs:UNVERIFIABLE"'::jsonb;
   END IF;
  END IF;

  FOR v_edge IN
   SELECT e.input_kind, e.depends_on_step_id FROM private.lf_harness_step_edges_v1 e
    WHERE e.operation_code = v_exec.operation_code AND e.dependency_version = v_scope.dependency_version AND e.step_id = NEW.step_id
      AND v_class.dependency_mode <> 'OBSERVED_CONSUMPTION'
   UNION ALL
   SELECT 'STEP', CASE jsonb_typeof(r.value) WHEN 'string' THEN r.value #>> '{}' ELSE r.value->>'step_id' END
    FROM jsonb_array_elements(coalesce(v_consumed,'[]'::jsonb)) r
    WHERE v_dep_source = 'OBSERVED_CONSUMPTION'
  LOOP
   v_sha := NULL;
   IF v_edge.input_kind = 'STEP' THEN
    -- Only the latest attempt of the dependency counts: a later failed attempt invalidates an earlier PASS.
    SELECT CASE WHEN a.outcome = 'CLEAN' THEN a.artifact_sha256 END INTO v_sha FROM private.lf_operation_step_attempts_v1 a
     WHERE a.execution_id = NEW.execution_id AND a.step_id = v_edge.depends_on_step_id
     ORDER BY a.attempt_id DESC LIMIT 1;
    IF v_sha IS NULL THEN v_missing := v_missing || to_jsonb('step:' || v_edge.depends_on_step_id);
    ELSE v_upstream := v_upstream || jsonb_build_object('step:' || v_edge.depends_on_step_id, v_sha); END IF;
   ELSIF v_edge.input_kind = 'REQUEST' THEN
    IF v_exec.request_sha256 IS NULL THEN v_missing := v_missing || '"request"'::jsonb;
    ELSE v_upstream := v_upstream || jsonb_build_object('request', v_exec.request_sha256); END IF;
   ELSIF v_edge.input_kind IN ('CANDIDATE_TREE','SOURCE_REVISION') THEN
    v_sha := private.lf_harness_manifest_locate_v1(v_exec.manifest, v_loc, v_edge.input_kind);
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
        WHERE a.execution_id = NEW.execution_id AND a.step_id = s.step_id
        ORDER BY a.attempt_id DESC LIMIT 1) la ON true
     WHERE s.operation_code = v_exec.operation_code AND s.active IS TRUE AND coalesce(s.execution_order, -1) < v_order;
   END IF;
  END LOOP;

  v_build_inputs := jsonb_build_object('worker_contract_sha256', private.lf_canonical_sha256_v1(v_worker_view),
   'upstream', v_upstream,
   'execution_mode', private.lf_harness_manifest_locate_v1(v_exec.manifest, v_loc, 'EXECUTION_MODE'),
   'model_id', private.lf_harness_manifest_locate_v1(v_exec.manifest, v_loc, 'MODEL_ID'));
  v_build_sha := private.lf_canonical_sha256_v1(v_build_inputs);
  v_complete := jsonb_array_length(v_missing) = 0;

  v_outcome := CASE WHEN NEW.status = v_binding->>'clean_result_value' THEN 'CLEAN'
   WHEN NEW.status = v_binding->>'return_result_value' OR upper(NEW.status) LIKE 'RETURN%' THEN 'RETURN'
   WHEN upper(NEW.status) LIKE 'BLOCK%' THEN 'BLOCKED' WHEN upper(NEW.status) LIKE 'FAIL%' THEN 'FAIL' ELSE 'OTHER' END;

  -- Counterfactual only. Effects and authorizations are never transferred; reads always re-run; the judge always runs.
  v_decision := 'FULL_BUILD_AND_JUDGE';
  IF v_class.effect_class = 'EFFECT' THEN
   v_reason := 'EFFECT_NEVER_TRANSFERRED';
   v_effect_key := private.lf_canonical_sha256_v1(jsonb_build_object('operation_code', v_exec.operation_code,
     'target_code', v_exec.target_code, 'step_id', NEW.step_id, 'build_sha256', v_build_sha));
   SELECT a.attempt_id INTO v_effect_repeat FROM private.lf_operation_step_attempts_v1 a
    WHERE a.effect_idempotency_key = v_effect_key AND a.outcome = 'CLEAN' ORDER BY a.attempt_id DESC LIMIT 1;
  ELSIF v_class.effect_class = 'AUTHORIZATION' THEN v_reason := 'AUTHORIZATION_NEVER_TRANSFERRED';
  ELSIF v_class.effect_class = 'DETERMINISTIC_READ' THEN v_reason := 'DETERMINISTIC_READ_ALWAYS_RERUN';
  ELSIF v_class.never_reuse THEN v_reason := 'STEP_NEVER_REUSED';
  ELSIF NOT v_verifiable THEN v_reason := 'REVISION_IDENTITY_UNVERIFIABLE';
  ELSIF NOT v_complete THEN v_reason := 'BUILD_INPUTS_UNRESOLVED';
  ELSE
   -- A reuse source must be verifiable, complete, CLEAN and still the latest attempt of its step in its execution.
   SELECT a.attempt_id, a.artifact_sha256 INTO v_from, v_from_artifact FROM private.lf_operation_step_attempts_v1 a
    WHERE a.operation_code = v_exec.operation_code AND a.target_code = v_exec.target_code AND a.step_id = NEW.step_id
      AND a.build_sha256 = v_build_sha AND a.build_inputs_complete AND a.identity_verifiable AND a.outcome = 'CLEAN'
      AND NOT EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 l
        WHERE l.execution_id = a.execution_id AND l.step_id = a.step_id AND l.attempt_id > a.attempt_id)
    ORDER BY a.attempt_id DESC LIMIT 1;
   IF v_from IS NOT NULL THEN v_decision := 'WOULD_REUSE_SHADOW'; v_reason := 'SAME_BUILD_IDENTITY_JUDGE_STILL_REQUIRED';
   ELSE v_reason := 'NO_PRIOR_CLEAN_BUILD_WITH_SAME_IDENTITY'; END IF;
  END IF;

  -- Telemetry: MEASURED only when the caller supplied it; otherwise an explicit estimate.
  v_tel := CASE WHEN jsonb_typeof(NEW.evidence_payload->'harness_telemetry') = 'object' THEN NEW.evidence_payload->'harness_telemetry' END;
  v_source := CASE WHEN v_tel ? 'tokens_out' THEN 'MEASURED' ELSE 'ESTIMATED' END;
  SELECT max(a.step_observed_at) INTO v_prev FROM private.lf_operation_step_attempts_v1 a WHERE a.execution_id = NEW.execution_id;

  -- Evidence integrity: detection only, from the configured patterns.
  SELECT coalesce(jsonb_agg(jsonb_build_object('code', p.code, 'occurrences', n.c)) FILTER (WHERE n.c > 0), '[]'::jsonb) INTO v_findings
   FROM private.lf_harness_evidence_integrity_patterns_v1 p
   CROSS JOIN LATERAL (SELECT regexp_count(NEW.evidence_payload::text, p.pattern_regex) AS c) n
   WHERE p.active;

  INSERT INTO private.lf_operation_step_attempts_v1 (execution_id, step_id, step_order, attempt_no, tg_op, step_status, step_observed_at,
   operation_code, target_code, operation_revision_sha256, contract_source, identity_verifiable, execution_mode, model_id,
   classification_version, dependency_version, normalization_version, effect_class, outcome,
   build_sha256, artifact_sha256, evaluation_sha256, build_inputs, build_inputs_complete, missing_inputs, dependency_source,
   reuse_decision, reuse_reason, would_reuse_from_attempt_id, artifact_equal_to_reuse_source,
   effect_idempotency_key, effect_repeat_of_attempt_id, rerun_required_facets, artifact_bytes,
   tokens_in, tokens_out, model_calls, worker_ms, judge_ms, telemetry_source, wall_ms_since_previous_attempt,
   harness_overhead_ms, evidence_integrity_findings)
  VALUES (NEW.execution_id, NEW.step_id, NEW.step_order, v_attempt_no, TG_OP, NEW.status, NEW.observed_at,
   v_exec.operation_code, v_exec.target_code,
   v_rev, v_contract_source, v_verifiable,
   v_build_inputs ->> 'execution_mode', v_build_inputs ->> 'model_id',
   v_scope.classification_version, v_scope.dependency_version, v_scope.normalization_version, v_class.effect_class, v_outcome,
   v_build_sha, v_artifact_sha, v_eval_sha, v_build_inputs, v_complete, v_missing, v_dep_source,
   v_decision, v_reason, v_from, CASE WHEN v_from IS NOT NULL THEN v_from_artifact = v_artifact_sha END,
   v_effect_key, v_effect_repeat,
   (SELECT jsonb_agg(f->'facet') FROM jsonb_array_elements(v_class.facets) f WHERE (f->>'always_rerun')::boolean),
   octet_length(v_artifact_jcs),
   (v_tel->>'tokens_in')::integer,
   coalesce((v_tel->>'tokens_out')::integer, ceil(octet_length(v_artifact_jcs) / 4.0)::integer),
   (v_tel->>'model_calls')::integer, (v_tel->>'worker_ms')::integer, (v_tel->>'judge_ms')::integer, v_source,
   CASE WHEN v_prev IS NOT NULL THEN round((extract(epoch FROM NEW.observed_at - v_prev) * 1000)::numeric, 3) END,
   round((extract(epoch FROM clock_timestamp() - t0) * 1000)::numeric, 3), v_findings);
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'LF_STEP_ATTEMPT_SHADOW_CAPTURE_FAILED %', jsonb_build_object('execution_id', NEW.execution_id,
   'step_id', NEW.step_id, 'status', NEW.status, 'tg_op', TG_OP, 'sqlstate', SQLSTATE, 'error', left(SQLERRM, 300),
   'overhead_ms', round((extract(epoch FROM clock_timestamp() - t0) * 1000)::numeric, 3));
 END;
 RETURN NULL;
END $fn$;

REVOKE ALL ON FUNCTION private.fn_lf_step_attempt_shadow_capture_v1(), private.fn_lf_harness_append_only_guard_v1(),
 private.lf_jcs_number_v1(jsonb), private.lf_jcs_utf16_key_v1(text), private.lf_canonical_json_jcs_v1(jsonb),
 private.lf_canonical_sha256_v1(jsonb), private.lf_harness_manifest_locate_v1(jsonb,jsonb,text) FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER trg_lf_step_attempt_shadow_capture_v1
 AFTER INSERT OR UPDATE OF status, evidence_payload ON public.lf_operation_execution_steps
 FOR EACH ROW EXECUTE FUNCTION private.fn_lf_step_attempt_shadow_capture_v1();

-- 7. EKB: host corruption of evidence (backtick + space injected after the URL scheme).
INSERT INTO public.lf_error_knowledge
 (codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,primera_vez,ultima_vez,
  lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
VALUES ('EVID-HOST-BACKTICK-URL-CORRUPTION-001','EVIDENCE_INTEGRITY',
 'El host inserta "` " dentro de URLs de la evidencia persistida',
 'La ejecución EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-004 persistió 6 apariciones de "` " en 2 pasos (research_pack y canonical_design), por ejemplo "https://` www.nist.gov/...". Las ejecuciones 001 a 003 no lo tienen y los jueces dieron paso limpio.',
 'El texto pasa por una superficie Markdown del host antes de llegar al recorder; un delimitador de código se cuela dentro del valor. El recorder no valida la forma de las URLs. Causa exacta en el host pendiente de confirmar.',
 'Secuencia "://` " dentro de evidence_payload de lf_operation_execution_steps.',
 'Corregir en origen: el transporte debe enviar JSON sin envoltura Markdown y el recorder debe rechazar URLs con espacios o backticks. Mientras tanto el ledger sombra lo detecta en evidence_integrity_findings.',
 'SELECT count(*) FROM public.lf_operation_execution_steps WHERE evidence_payload::text ~ ''https?://` ''; debe tender a 0 en ejecuciones nuevas.',
 'HIGH',1,'2026-12-08T00:00:00Z'::timestamptz,clock_timestamp(),
 'LF Adaptive Harness Lote 2','ACTIVO',
 'Lectura de solo lectura 2026-12-09: 2 filas, 1 ejecución, 6 apariciones; steps research_pack y canonical_design.',
 'CONSTRUCTION',ARRAY['PROFILE_CREATOR','OPERATION_RUNTIME','PASE'],'UNCLASSIFIED_WITH_REASON','SILENT',
 'LF Adaptive Harness Lote 1/2; unclassified because it is a transport integrity defect, not a cognitive root-cause family.',
 'EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-004');

-- Postflight.
DO $post$
DECLARE n integer;
BEGIN
 IF private.lf_canonical_json_jcs_v1('{"b":2,"aa":1,"c":[1.50,1e21,1.5e-5,-0.0]}'::jsonb) <> '{"aa":1,"b":2,"c":[1.5,1e+21,0.000015,0]}' THEN
  RAISE EXCEPTION 'STEP_ATTEMPTS_SHADOW_POSTFLIGHT_JCS'; END IF;
 SELECT count(*) INTO n FROM private.lf_harness_step_class_v1 c
  JOIN public.lf_operation_steps s ON s.operation_code = c.operation_code AND s.step_id = c.step_id AND s.active IS TRUE
  WHERE c.operation_code = 'CREACION_PERFIL_LF' AND c.classification_version = 1;
 IF n <> 40 OR (SELECT count(*) FROM private.lf_harness_step_class_v1) <> 40 THEN RAISE EXCEPTION 'STEP_ATTEMPTS_SHADOW_POSTFLIGHT_CLASS:%', n; END IF;
 IF EXISTS (SELECT 1 FROM private.lf_harness_step_edges_v1 e WHERE NOT EXISTS (SELECT 1 FROM private.lf_harness_step_class_v1 c WHERE c.step_id = e.step_id)
   OR (e.depends_on_step_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM private.lf_harness_step_class_v1 c WHERE c.step_id = e.depends_on_step_id))) THEN
  RAISE EXCEPTION 'STEP_ATTEMPTS_SHADOW_POSTFLIGHT_EDGES'; END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_lf_step_attempt_shadow_capture_v1'
   AND tgrelid = 'public.lf_operation_execution_steps'::regclass AND tgenabled = 'O') THEN
  RAISE EXCEPTION 'STEP_ATTEMPTS_SHADOW_POSTFLIGHT_TRIGGER'; END IF;
 IF (SELECT count(*) FROM public.lf_error_knowledge WHERE codigo = 'EVID-HOST-BACKTICK-URL-CORRUPTION-001') <> 1 THEN
  RAISE EXCEPTION 'STEP_ATTEMPTS_SHADOW_POSTFLIGHT_EKB'; END IF;
END $post$;
COMMIT;
