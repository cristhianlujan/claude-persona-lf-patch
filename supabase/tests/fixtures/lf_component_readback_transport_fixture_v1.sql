-- Minimal read projections of the existing catalogs and effect guard.
CREATE TABLE public.lf_skill_catalog_v1 (skill_code text PRIMARY KEY,status text,effect text,required_operation text);
CREATE TABLE public.lf_skill_selection_registry_v1 (
  skill_code text PRIMARY KEY,source_ref text,source_revision text,descriptor_status text,descriptor jsonb
);
CREATE TABLE public.lf_profile_selection_registry_v1 (
  profile_code text PRIMARY KEY,canonical_profile_key text,source_ref text,source_revision text,descriptor_status text,descriptor jsonb
);
CREATE TABLE public.lf_activos (id bigint PRIMARY KEY,codigo_activo text,tipo_activo text,estado_operativo text,archived_at timestamptz);
CREATE TABLE private.lf_profile_capability_registry_v1 (profile_code text,capability_code text,status text);
CREATE TABLE public.lf_capability_registry (capability_code text PRIMARY KEY,status text);
CREATE TABLE public.lf_capability_current (capability_code text PRIMARY KEY,version text,manifest_sha256 text);
CREATE TABLE public.lf_capability_version_registry (
  capability_code text,version text,manifest_sha256 text,release_state text,source_ref text,docs_ref text,
  validator_ref text,manifest jsonb,PRIMARY KEY(capability_code,version)
);
CREATE TABLE public.lf_capability_binding (
  execution_id text,capability_code text,bound_version text,bound_manifest_sha256 text,binding_state text,
  PRIMARY KEY(execution_id,capability_code)
);

-- Adds the L1 projections to the existing Creator PG17 fixture. The small
-- verifier functions below are fixture inputs, never deployment objects.
CREATE TABLE private.lf_component_revisions_v1 (
  component_type text, component_code text, revision_sha256 text, contract_sha256 text,
  contract jsonb, implementation jsonb, PRIMARY KEY(component_type,component_code,revision_sha256)
);
CREATE TABLE private.lf_component_activations_v1 (
  activation_id bigint PRIMARY KEY, component_type text, component_code text, consumer_scope text,
  revision_sha256 text, qualification_id uuid, valid_live boolean
);
ALTER TABLE public.lf_qualification_receipts ADD COLUMN qualification_id uuid PRIMARY KEY;
ALTER TABLE public.lf_qualification_receipts ALTER COLUMN suite_run_ids TYPE uuid[] USING suite_run_ids::uuid[];
CREATE TABLE public.lf_creator_execution_revision_pin_v1 (
  execution_id text PRIMARY KEY, revision_sha256 text, evaluator_pins jsonb, fixture_context jsonb
);
CREATE TABLE public.lf_creator_revision_history_v1 (revision_sha256 text PRIMARY KEY, revision_payload jsonb);
CREATE FUNCTION public.lf_creator_pinned_context_v1(text) RETURNS jsonb STABLE LANGUAGE sql AS $$
  SELECT fixture_context FROM public.lf_creator_execution_revision_pin_v1 WHERE execution_id=$1
$$;
CREATE OR REPLACE FUNCTION public.lf_lifecycle_action_target_state_v1(p_entity_type text,p_action_code text) RETURNS text STABLE LANGUAGE sql AS $$
  SELECT 'QUAL_QUALIFIED'::text
$$;
CREATE OR REPLACE FUNCTION public.lf_required_test_suite_fingerprint_v1(p_subject_type text,p_subject_code text) RETURNS text STABLE LANGUAGE sql AS $$
  SELECT repeat('e',64)
$$;
CREATE FUNCTION private.lf_component_proof_v1(text,text,text,text,uuid[]) RETURNS boolean STABLE LANGUAGE sql AS $$
  SELECT $5 IS NOT NULL
$$;
CREATE FUNCTION private.lf_component_pin_valid_v1(bigint) RETURNS boolean STABLE LANGUAGE sql AS $$
  SELECT EXISTS(SELECT FROM private.lf_component_activations_v1 a JOIN public.lf_qualification_receipts q USING(qualification_id)
    WHERE a.activation_id=$1 AND q.invalidated_at IS NULL AND q.qualified_at IS NOT NULL)
$$;
CREATE FUNCTION private.lf_component_activation_current_v1(bigint) RETURNS boolean STABLE LANGUAGE sql AS $$
  SELECT private.lf_component_pin_valid_v1($1) AND a.valid_live FROM private.lf_component_activations_v1 a WHERE a.activation_id=$1
$$;
CREATE OR REPLACE FUNCTION public.lf_operation_revision_sha256_v1(p_operation_code text) RETURNS text STABLE LANGUAGE sql AS $$
  SELECT repeat('f',64) FROM public.lf_operation_registry WHERE operation_code=$1
$$;
CREATE OR REPLACE FUNCTION public.lf_qualification_current_v1(p_subject_type text,p_subject_code text,p_revision_sha256 text) RETURNS boolean STABLE LANGUAGE sql AS $$
  SELECT EXISTS(SELECT FROM public.lf_qualification_receipts WHERE subject_type=$1 AND subject_code=$2 AND revision_sha256=$3
    AND lifecycle_state_code='QUAL_QUALIFIED' AND invalidated_at IS NULL AND qualified_at IS NOT NULL)
$$;

CREATE TABLE public.lf_operation_effect_guard (
  execution_id text,effect_scope text,effect_request_sha256 text,state text,dispatch_key text,receipt jsonb,
  PRIMARY KEY(execution_id,effect_scope,effect_request_sha256)
);

INSERT INTO public.lf_operation_registry(operation_code,lifecycle_state_code) VALUES
  ('CREACION_PERFIL_LF','OP_OPERATIONAL'),('LEARNING_BRIDGE_KB_CARD_LF','OP_OPERATIONAL'),
  ('VULNERABILITY_COVERAGE_REPAIR_LF','OP_OPERATIONAL');
INSERT INTO public.lf_operation_judges(operation_code,judge_code,status)
VALUES ('CREACION_PERFIL_LF','MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1','ACTIVE_ENFORCEMENT'),
 ('VULNERABILITY_COVERAGE_REPAIR_LF','JUDGE-VULNERABILITY-COVERAGE-REPAIR-LF-TRANSVERSAL-ENFORCEMENT-v0.1','ACTIVE_ENFORCEMENT');
INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,contract_sha,status)
VALUES ('CREACION_PERFIL_LF','CREATOR','contracts/creator.md',repeat('f',64),'ACTIVE_ENFORCEMENT');
INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,status,execution_sql)
VALUES ('CREACION_PERFIL_LF','j18',200,'ACTIVE_ENFORCEMENT','DO_NOT_TRANSPORT');
INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,status)
SELECT 'LEARNING_BRIDGE_KB_CARD_LF','step-'||lpad(i::text,2,'0'),i,'ACTIVE_ENFORCEMENT' FROM generate_series(1,25) i;
INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,contract_sha,status)
SELECT 'LEARNING_BRIDGE_KB_CARD_LF','contract-'||lpad(i::text,2,'0'),'contracts/'||i::text,repeat('f',64),'ACTIVE_ENFORCEMENT'
FROM generate_series(1,25) i;
INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,judge_code,status)
VALUES ('CREACION_PERFIL_LF',200,'j18','MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1','ACTIVE_ENFORCEMENT');
-- Exact L1 observation keys. Their sources remain reproducible without repairs.
INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,judge_code,status)
SELECT 'VULNERABILITY_COVERAGE_REPAIR_LF',n,step,'JUDGE-VULNERABILITY-COVERAGE-REPAIR-LF-TRANSVERSAL-ENFORCEMENT-v0.1','ACTIVE_ENFORCEMENT'
FROM unnest(ARRAY['router_source_check','backlog_inventory','coverage_repair_apply','dashboard_ready','close','report_output'])
WITH ORDINALITY b(step,n);

INSERT INTO private.lf_component_revisions_v1
SELECT 'EVALUATOR','CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1',
  repeat(r,64),repeat(CASE WHEN r='c' THEN '2' ELSE '1' END,64),
  jsonb_build_object('consumers',jsonb_build_array(jsonb_build_object('consumer_ref','j18','step',r<>'c'),
                jsonb_build_object('consumer_ref','unchanged','step',true)),'policy','existing'),
  jsonb_build_object('native_evaluation_method','DO_NOT_TRANSPORT')
FROM unnest(ARRAY['a','b','c']) r;
INSERT INTO private.lf_component_revisions_v1
SELECT 'EVALUATOR','CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1',
  repeat(r,64),repeat(r,64),jsonb_build_object('policy',r,'consumers',members),'{}'
FROM unnest(ARRAY['4','5']) r
CROSS JOIN (SELECT jsonb_agg(jsonb_build_object('consumer_ref','consumer-'||lpad(i::text,2,'0'))) AS members
  FROM generate_series(1,25) i) c;
INSERT INTO private.lf_component_revisions_v1
VALUES ('EVALUATOR','CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1',
  repeat('0',64),repeat('3',64),'{"consumers":[{"unknown":"incomplete"}]}','{}');
-- Plain records in the isolated generalization fixture. Neither type has been
-- registered for production writes by this adapter.
INSERT INTO private.lf_component_revisions_v1
SELECT e.family,e.code,repeat(r,64),repeat(CASE WHEN r='c' THEN '2' ELSE '1' END,64),
  jsonb_build_object('consumers',jsonb_build_array(jsonb_build_object('consumer_ref',e.consumer,'requires_evidence',r='c'))),
  jsonb_build_object('implementation',r)
FROM (VALUES ('SKILL','SCREEN_RULES_SNAPSHOT','PROFILE/reader'),
             ('PROFILE','PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF','OPERATION/profile-run')) e(family,code,consumer)
CROSS JOIN unnest(ARRAY['a','b','c']) r;

INSERT INTO public.lf_creator_revision_history_v1
SELECT repeat(r,64),jsonb_build_object('registry','{"operation_code":"CREACION_PERFIL_LF"}'::jsonb,
  'contracts','[]'::jsonb,'router','[]'::jsonb,'steps',jsonb_build_array(
    jsonb_build_object('step_id','same','purpose','stable','execution_sql',r),
    jsonb_build_object('step_id','changes','purpose',CASE WHEN r='c' THEN 'changed' ELSE 'stable' END)))
FROM unnest(ARRAY['a','b','c']) r;
INSERT INTO public.lf_qualification_receipts(qualification_id,subject_type,subject_code,revision_sha256,lifecycle_state_code,
 qualified_at,suite_set_fingerprint,classification_fingerprint,suite_run_ids) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000000','EVALUATOR','CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1',
   repeat('a',64),'QUAL_QUALIFIED',now(),repeat('e',64),repeat('1',64),ARRAY[gen_random_uuid()]),
 ('bbbbbbbb-0000-0000-0000-000000000000','EVALUATOR','CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1',
   repeat('b',64),'QUAL_QUALIFIED',now(),repeat('e',64),repeat('1',64),ARRAY[gen_random_uuid()]),
 ('ffffffff-0000-0000-0000-000000000000','OPERATION','CREACION_PERFIL_LF',
   repeat('f',64),'QUAL_QUALIFIED',now(),repeat('e',64),repeat('1',64),ARRAY[gen_random_uuid()]);
INSERT INTO private.lf_component_activations_v1 VALUES
 (1,'EVALUATOR','CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1','CREACION_PERFIL_LF',
   repeat('a',64),'aaaaaaaa-0000-0000-0000-000000000000',true),
 (2,'EVALUATOR','CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1','CREACION_PERFIL_LF',
   repeat('b',64),'bbbbbbbb-0000-0000-0000-000000000000',true);

INSERT INTO public.lf_skill_catalog_v1 VALUES
 ('SKILL_WITH_CHILD','READY','WRITE','LEARNING_BRIDGE_KB_CARD_LF'),
 ('SCREEN_RULES_SNAPSHOT','READY','READ_ONLY',NULL),('SKILL_UNKNOWN_CHILD','READY','WRITE',NULL);
INSERT INTO public.lf_skill_selection_registry_v1
VALUES ('SCREEN_RULES_SNAPSHOT','skills/screen','source-45','CURRENT','{"schema_version":"v1","selection_evidence":["read-only"]}');
INSERT INTO public.lf_profile_selection_registry_v1
VALUES ('PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF','evidence-lineage','profiles/evidence-lineage','source-46','CURRENT',
  '{"schema_version":"v1","selection_evidence":["evidence-lineage"]}');
INSERT INTO public.lf_activos VALUES (1,'PROFILE_CATALOG_ONLY','PERFIL','READ_ONLY',NULL);
INSERT INTO private.lf_profile_capability_registry_v1
VALUES ('PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF','CAP_FIXTURE','CURRENT');
INSERT INTO public.lf_capability_registry VALUES ('CAP_FIXTURE','ACTIVE'),('CAP_WITHOUT_POINTER','ACTIVE');
INSERT INTO public.lf_capability_version_registry VALUES
 ('CAP_FIXTURE','1.0.0',repeat('1',64),'RELEASED','src/v1','docs/v1','validator/v1','{"private":"DO_NOT_TRANSPORT","contract":{"input":"scope"},"dependencies":[]}'),
 ('CAP_FIXTURE','2.0.0',repeat('2',64),'RELEASED','src/v2','docs/v2','validator/v2','{"private":"DO_NOT_TRANSPORT","contract":{"input":"scope"},"dependencies":[],"version":"2.0.0"}'),
 ('CAP_FIXTURE','3.0.0',repeat('3',64),'RELEASED','src/v3','docs/v3','validator/v3','{"contract":{"input":"new-scope"},"dependencies":[]}');
INSERT INTO public.lf_capability_current VALUES ('CAP_FIXTURE','2.0.0',repeat('2',64));

INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,checkpoint_seq,checkpoint_payload,manifest)
VALUES ('FIXTURE-OLD','CREACION_PERFIL_LF','IN_PROGRESS',3,'{"private":"DO_NOT_TRANSPORT"}','{}'),
 ('FIXTURE-LEGACY','CREACION_PERFIL_LF','IN_PROGRESS',0,'{}','{}'),
 ('FIXTURE-UNPINNED','CREACION_PERFIL_LF','IN_PROGRESS',0,'{}','{}');
INSERT INTO public.lf_creator_execution_revision_pin_v1
SELECT e.id,repeat('f',64),e.pins,jsonb_build_object(
  'revision_sha256',repeat('f',64),'evaluator_pins',e.pins,
  'revision_payload','{"registry":{"operation_code":"CREACION_PERFIL_LF"},
   "judges":[{"judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","judge_sha":"legacy-judge-ref"}],
   "steps":[{"step_id":"j18"}],"contracts":[{"contract_code":"HISTORY","contract_sha":"old-sha"}]}'::jsonb)
FROM (VALUES ('FIXTURE-OLD','{"CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1":1}'::jsonb),
             ('FIXTURE-LEGACY','{}'::jsonb)) e(id,pins);
INSERT INTO public.lf_capability_binding VALUES ('FIXTURE-OLD','CAP_FIXTURE','1.0.0',repeat('1',64),'BOUND');
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,observed_at,evidence_ref,evidence_payload)
VALUES ('FIXTURE-OLD',200,'j18','STEP_CLEAN_PASS','2026-12-08 23:00:00+00','evidence/opaque','{"private":"DO_NOT_TRANSPORT"}'),
 ('FIXTURE-OLD',300,'recorded-earlier','STEP_BLOCKED','2026-12-08 22:00:00+00',NULL,'{}');
INSERT INTO public.lf_operation_effect_guard VALUES
 ('FIXTURE-OLD','capture',repeat('a',64),'SUCCEEDED','dispatch-1','{"receipt":"DO_NOT_TRANSPORT"}'),
 ('FIXTURE-OLD','pending',repeat('b',64),'RESERVED','dispatch-2',NULL),
 ('FIXTURE-OLD','missing-receipt',repeat('c',64),'SUCCEEDED','dispatch-3',NULL);
