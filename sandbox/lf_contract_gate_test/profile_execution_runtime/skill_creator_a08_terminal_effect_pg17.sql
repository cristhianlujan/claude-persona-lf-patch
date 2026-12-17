\set ON_ERROR_STOP on
-- Disposable PG17. Real acceptance function and migration. Synthetic receipts;
-- Router validation is stubbed only here; no real effect or invocation is claimed.
SELECT current_database()='lf_a08effect_sandbox' AND current_setting('server_version_num')::int BETWEEN 170000 AND 179999 AND inet_server_addr()=:'expected_server_addr'::inet AND to_regclass('public.lf_operation_execution') IS NULL AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE TABLE public.lf_operation_contracts(operation_code text, contract_code text, contract_path text, contract_sha text, required_before_write jsonb default '[]'::jsonb, allowed jsonb default '{}'::jsonb, blocked jsonb default '[]'::jsonb, required_after_write jsonb default '[]'::jsonb, status text default 'CANDIDATO_READ_ONLY'::text, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text);
CREATE TABLE public.lf_operation_execution(execution_id text, operation_code text, target_type text, target_code text, target_repo text, target_path text, status text default 'IN_PROGRESS'::text, started_at timestamp with time zone default now(), completed_at timestamp with time zone, manifest jsonb default '{}'::jsonb, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text, idempotency_key text, request_sha256 text, lease_owner text, lease_expires_at timestamp with time zone, lease_fence bigint default 0, checkpoint_seq bigint default 0, checkpoint_payload jsonb default '{}'::jsonb);
CREATE TABLE public.lf_operation_execution_steps(execution_id text, step_order integer, step_id text, status text, evidence_ref text, evidence_payload jsonb default '{}'::jsonb, observed_at timestamp with time zone default now(), notes text, created_by_execution_id text default 'UNKNOWN'::text, created_at timestamp with time zone default now(), updated_by_execution_id text, updated_at timestamp with time zone);
CREATE TABLE public.lf_operation_judges(operation_code text, judge_code text, judge_path text, judge_sha text, pass_if jsonb default '[]'::jsonb, fail_if jsonb default '[]'::jsonb, result_values jsonb default '["PASS", "FAIL", "BLOCKED"]'::jsonb, status text default 'CANDIDATO_READ_ONLY'::text, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text);
CREATE TABLE public.lf_operation_registry(operation_code text, version text, status text, source_model text default 'GIT_FIRST_YAML'::text, source_repo text, source_paths jsonb default '[]'::jsonb, notes text, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), operation_family text, operation_domain text, operation_type text, applies_to_asset_type text, created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text, lifecycle_state_code text);
CREATE TABLE public.lf_operation_step_contracts(operation_code text, step_id text, step_order integer, execution_order integer, contract_code text, purpose text, input_required jsonb default '[]'::jsonb, resolver_ref text default 'GPT_RUNTIME_WITH_SUPABASE_CONTEXT'::text, output_payload jsonb default '[]'::jsonb, pass_condition jsonb default '{}'::jsonb, block_condition jsonb default '{}'::jsonb, blocking_code text, mini_judge_code text, required_evidence_keys jsonb default '[]'::jsonb, next_if_pass text, next_if_blocked text, status text default 'ACTIVE'::text, notes text, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), execution_sql text, fail_condition jsonb, created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text);
CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text, step_order integer, step_id text, judge_code text, clean_result_value text, blocked_result_value text, return_result_value text, required_evidence_keys jsonb default '[]'::jsonb, status text default 'ACTIVE_ENFORCEMENT'::text, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text);
CREATE TABLE public.lf_operation_steps(operation_code text, step_order integer, step_id text, required boolean default true, evidence_required text, source_path text, source_sha text, active boolean default true, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), execution_order integer, created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text);
CREATE TABLE public.lf_profile_selection_registry_v1(profile_code text, canonical_profile_key text, profile_slug text, descriptor jsonb, source_kind text, source_ref text, source_revision text, descriptor_status text default 'CURRENT'::text, stale_reason text, synced_at timestamp with time zone default clock_timestamp(), synced_by_execution_id text);
CREATE TABLE public.lf_profile_selector_policy_v1(profile_code text, channels text[], entry_policy text, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now());
CREATE TABLE public.lf_profile_skill_selection_receipt_v1(skill_run_id text, parent_execution_id text, skill_code text, profile_code text, channel text, selection_mode text, selection_evidence jsonb, selection_sha256 text, recorded_at timestamp with time zone default now());
CREATE TABLE public.lf_profile_write_authority_v1(profile_code text, operation_code text, status text default 'PROPOSED'::text, basis text, self_update_allowed boolean default false);
CREATE TABLE public.lf_skill_catalog_v1(skill_code text, description text, required_operation text, handler_fn text, effect text, input_required text[] default '{}'::text[], status text, created_at timestamp with time zone default now(), opener_fn text, child_caller jsonb, runtime_slug text);
CREATE TABLE public.lf_skill_invocation_v1(skill_run_id text, skill_code text, parent_execution_id text, profile_code text, status text, blocking_code text, input_sha256 text, output jsonb, evidence_ref text, child_execution_id text, created_at timestamp with time zone default now());
CREATE TABLE public.lf_skill_selection_registry_v1(skill_code text, descriptor jsonb, source_kind text, source_ref text, source_revision text, descriptor_status text, stale_reason text, synced_at timestamp with time zone default now());
CREATE TABLE public.lf_skill_selector_policy_v1(profile_code text, skill_code text, channels text[], required_operation text, allowed_effects text[], selection_mode text, enabled boolean default true, updated_at timestamp with time zone default now(), applicability_contract jsonb default '{"evaluation": "INPUT_REQUIRED_CONTRACT", "only_if_applicable": false}'::jsonb, policy_evidence_ref text, owner_decision_required boolean default true);
CREATE TABLE public.lf_activos(id bigint GENERATED BY DEFAULT AS IDENTITY,codigo_activo text,nombre_canonico text,tipo_activo text,subtipo_activo text,tipo_original text,formato_nativo text,linea_codigo text,estado_original text,estado_documental text,estado_operativo text,nivel_control text,runtime_estado text,impacto_automatico text,accion_migracion text,version text,ruta_esperada text,url text,owner_name text DEFAULT 'LF_GOVERNANCE'::text,ultima_revision text,rol_arquitectura text,source_spreadsheet_id text,source_spreadsheet_title text,source_sheet_name text,source_row_number integer,migration_batch_id uuid,raw_payload jsonb DEFAULT '{}'::jsonb,metadata jsonb DEFAULT '{}'::jsonb,archived_at timestamp with time zone,archived_reason text,created_at timestamp with time zone DEFAULT now(),updated_at timestamp with time zone DEFAULT now(),created_by_execution_id text DEFAULT 'UNKNOWN'::text,updated_by_execution_id text);
CREATE TABLE public.lf_router_governed_callers(caller_code text,caller_method text,repository text,workflow_ref text,asset_type text,action_code text,operation_code text,literal_template text,status text DEFAULT 'ACTIVE'::text,notes text,created_at timestamp with time zone DEFAULT now());
ALTER TABLE public.lf_operation_execution ADD PRIMARY KEY(execution_id);
ALTER TABLE public.lf_operation_execution_steps ADD PRIMARY KEY(execution_id,step_id);
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(p text) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT '{"valid":true}'::jsonb $stub$;
CREATE FUNCTION public.lf_router_profile_execution_handoff_validate_v1(h jsonb,l text,p text) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT jsonb_build_object('valid',coalesce(h->>'fixture_receipt'='VALID',false)) $stub$;
CREATE FUNCTION public.fixture_handler(p jsonb) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT '{}'::jsonb $stub$;
CREATE OR REPLACE FUNCTION public.lf_skill_creation_integral_acceptance_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; c public.lf_skill_catalog_v1%ROWTYPE; d public.lf_skill_selection_registry_v1%ROWTYPE;
 rb jsonb; cl jsonb; source_blob text; b text; businesses jsonb; proof jsonb:='[]'::jsonb; inv record; match_count int;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id AND operation_code='CREACION_SKILL_LF' AND target_type='SKILL';
 IF NOT FOUND OR e.target_path !~ '^skills/[a-z0-9][a-z0-9_-]*/?$' THEN RETURN jsonb_build_object('valid',false,'code','A10_CANONICAL_PACKAGE_REQUIRED'); END IF;
 SELECT s.evidence_payload INTO rb FROM public.lf_operation_execution_steps s JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=e.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' AND s.status=j.clean_result_value WHERE s.execution_id=p_execution_id AND s.step_id='github_readback';
 IF jsonb_typeof(rb->'readback_files') IS DISTINCT FROM 'array' OR rb->>'sha_match_status' IS DISTINCT FROM 'PASS' THEN RETURN jsonb_build_object('valid',false,'code','A10_PUBLISHED_READBACK_REQUIRED'); END IF;
 SELECT count(*),min(x->>'file_sha') INTO match_count,source_blob FROM jsonb_array_elements(rb->'readback_files') x WHERE x->>'path'=rtrim(e.target_path,'/')||'/SKILL.md';
 IF match_count<>1 OR coalesce(source_blob,'') !~ '^[0-9a-f]{40}$' THEN RETURN jsonb_build_object('valid',false,'code','A10_EXACT_SKILL_SOURCE_REQUIRED'); END IF;
 SELECT * INTO c FROM public.lf_skill_catalog_v1 WHERE skill_code=e.target_code AND status='READY';
 IF NOT FOUND OR c.handler_fn IS NULL OR to_regprocedure('public.'||c.handler_fn||'(jsonb)') IS NULL THEN RETURN jsonb_build_object('valid',false,'code','A10_READY_CATALOG_HANDLER_REQUIRED'); END IF;
 SELECT * INTO d FROM public.lf_skill_selection_registry_v1 WHERE skill_code=e.target_code AND descriptor_status='CURRENT' AND descriptor->>'schema_version'='LF_SKILL_SELECTION_DESCRIPTOR_V1' AND source_revision='gitblob:'||source_blob AND source_ref='github://' || e.target_repo || '/' || rtrim(e.target_path,'/') || '/SKILL.md';
 IF NOT FOUND THEN RETURN jsonb_build_object('valid',false,'code','A10_CURRENT_EXACT_DESCRIPTOR_REQUIRED'); END IF;
 SELECT s.evidence_payload INTO cl FROM public.lf_operation_execution_steps s JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=e.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' AND s.status=j.clean_result_value WHERE s.execution_id=p_execution_id AND s.step_id='classification';
 businesses:=cl->'authorized_businesses';
 IF businesses IS NULL OR businesses NOT IN ('["LF"]'::jsonb,'["SALY"]'::jsonb,'["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb) THEN RETURN jsonb_build_object('valid',false,'code','A05_BUSINESS_SCOPE_REQUIRED'); END IF;
 FOR b IN SELECT jsonb_array_elements_text(businesses) LOOP
  IF NOT EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 p JOIN public.lf_profile_selection_registry_v1 pr USING(profile_code) JOIN public.lf_profile_selector_policy_v1 pp USING(profile_code)
     WHERE p.skill_code=e.target_code AND p.enabled AND p.owner_decision_required=false AND p.required_operation=c.required_operation AND c.effect=ANY(p.allowed_effects) AND pr.descriptor_status='CURRENT' AND p.channels&&pp.channels
     AND ((p.applicability_contract->>'selection_business'=b AND NOT (p.applicability_contract?'selection_businesses')) OR (NOT(p.applicability_contract?'selection_business') AND p.applicability_contract->'selection_businesses' IN ('["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb)))
     AND (c.effect<>'WRITE_GOVERNED' OR EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a WHERE a.profile_code=p.profile_code AND a.operation_code=c.required_operation AND a.status='ACTIVE')))
  THEN RETURN jsonb_build_object('valid',false,'code','A05_ENABLED_AUTHORIZED_CONSUMER_REQUIRED','business',b); END IF;
  SELECT i.skill_run_id,i.parent_execution_id,i.profile_code,i.child_execution_id INTO inv
   FROM public.lf_skill_invocation_v1 i
   JOIN public.lf_operation_execution par ON par.execution_id=i.parent_execution_id AND par.operation_code='EJECUCION_PERFIL_LF' AND par.target_code=i.profile_code
   JOIN public.lf_skill_selector_policy_v1 p ON p.skill_code=i.skill_code AND p.profile_code=i.profile_code AND p.enabled AND p.owner_decision_required=false AND p.required_operation=c.required_operation AND c.effect=ANY(p.allowed_effects) AND par.manifest#>>'{router_profile_handoff,channel}'=ANY(p.channels)
   JOIN public.lf_profile_selection_registry_v1 pr ON pr.profile_code=i.profile_code AND pr.descriptor_status='CURRENT'
   JOIN public.lf_profile_selector_policy_v1 pp ON pp.profile_code=i.profile_code AND par.manifest#>>'{router_profile_handoff,channel}'=ANY(pp.channels)
   WHERE i.skill_code=e.target_code AND i.status='COMPLETED' AND i.created_at>=d.synced_at AND i.created_at>=e.created_at
     AND par.manifest#>>'{router_profile_handoff,business}'=b AND jsonb_typeof(i.output)='object' AND i.output<>'{}'::jsonb AND coalesce(i.output->>'status','') NOT IN ('BLOCKED','FAILED','RUNTIME_REQUIRED','HUMAN_DECISION_REQUIRED')
     AND i.evidence_ref='SKILLRUN:'||i.skill_run_id||':'||encode(extensions.digest(convert_to(i.output::text,'UTF8'),'sha256'),'hex')
     AND ((p.applicability_contract->>'selection_business'=b AND NOT(p.applicability_contract?'selection_businesses')) OR (NOT(p.applicability_contract?'selection_business') AND p.applicability_contract->'selection_businesses' IN ('["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb)))
     AND (
       (c.effect='READ_ONLY' AND i.child_execution_id IS NULL AND EXISTS(SELECT 1 FROM public.lf_profile_skill_selection_receipt_v1 sr WHERE sr.skill_run_id=i.skill_run_id AND sr.parent_execution_id=i.parent_execution_id AND sr.profile_code=i.profile_code AND sr.skill_code=i.skill_code AND sr.channel=par.manifest#>>'{router_profile_handoff,channel}' AND coalesce(sr.selection_evidence#>>'{selection_evidence,descriptor_revision}',sr.selection_evidence#>>'{selection_evidence,source_revision}')=d.source_revision AND sr.selection_sha256=encode(extensions.digest(convert_to(sr.selection_evidence::text,'UTF8'),'sha256'),'hex')))
       OR (c.effect='WRITE_GOVERNED' AND EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a WHERE a.profile_code=i.profile_code AND a.operation_code=c.required_operation AND a.status='ACTIVE')
         AND EXISTS(SELECT 1 FROM public.lf_operation_execution ch WHERE ch.execution_id=i.child_execution_id AND ch.operation_code=c.required_operation AND ch.created_by_execution_id=i.parent_execution_id AND ch.status='COMPLETED' AND ch.manifest#>>'{profile_handoff,skill_run_id}'=i.skill_run_id AND ch.manifest#>>'{profile_handoff,source_execution_id}'=i.parent_execution_id
           AND EXISTS(SELECT 1 FROM public.lf_operation_steps st WHERE st.operation_code=ch.operation_code AND st.active AND st.required)
           AND NOT EXISTS(SELECT 1 FROM public.lf_operation_steps st LEFT JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=st.operation_code AND j.step_id=st.step_id AND j.step_order=st.step_order AND j.status='ACTIVE_ENFORCEMENT' LEFT JOIN public.lf_operation_execution_steps es ON es.execution_id=ch.execution_id AND es.step_id=st.step_id AND es.step_order=st.step_order WHERE st.operation_code=ch.operation_code AND st.active AND st.required AND (j.clean_result_value IS NULL OR es.status IS DISTINCT FROM j.clean_result_value))))
     )
   ORDER BY i.created_at DESC,i.skill_run_id LIMIT 1;
   IF NOT FOUND THEN RETURN jsonb_build_object('valid',false,'code','A08_REAL_REVISION_BOUND_INVOCATION_REQUIRED','business',b);END IF;
   proof:=proof||jsonb_build_array(jsonb_build_object('business',b,'profile_code',inv.profile_code,'skill_run_id',inv.skill_run_id,'parent_execution_id',inv.parent_execution_id,'child_execution_id',inv.child_execution_id));
 END LOOP;
 RETURN jsonb_build_object('valid',true,'A05','PASS','A08','PASS','A10','PASS','source_revision',d.source_revision,'receipts',proof,'scope','THREE_POSITIVE_ACCEPTANCE_CRITERIA_ONLY');
END
$function$
;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,created_by_execution_id,request_sha256,created_at)
VALUES('PARENT','EJECUCION_PERFIL_LF','PERFIL','REPAIR',null,null,'IN_PROGRESS',jsonb_build_object('executor_mode','GPT_NATIVE','router_profile_handoff',jsonb_build_object('fixture_receipt','VALID','literal_request','fixture original request','request_sha256',encode(extensions.digest(convert_to('fixture original request','UTF8'),'sha256'),'hex'),'business','LF','channel','PROGRAMACION','scope',jsonb_build_object('target_type','SKILL','target_hint','FIXTURE_SKILL'))),'UNKNOWN',encode(extensions.digest(convert_to('fixture original request','UTF8'),'sha256'),'hex'),now()-interval '3 hours');
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,created_by_execution_id,request_sha256,created_at)
SELECT 'CREATION','CREACION_SKILL_LF','SKILL','FIXTURE_SKILL','cristhianlujan/claude-persona-lf-patch','skills/fixture_skill','IN_PROGRESS','{"profile_handoff":{"source_execution_id":"PARENT"}}','PARENT',request_sha256,now()-interval '2 hours' FROM public.lf_operation_execution WHERE execution_id='PARENT';
INSERT INTO public.lf_operation_steps(operation_code,step_order,step_id) VALUES
('CREACION_SKILL_LF',80,'intake'),('CREACION_SKILL_LF',100,'classification'),('CREACION_SKILL_LF',150,'canonical_design'),('CREACION_SKILL_LF',340,'github_readback'),('CREACION_SKILL_LF',360,'contract_judge'),
('ACTUALIZACION_DB_LF',10,'preflight'),('ACTUALIZACION_DB_LF',20,'patch'),('ACTUALIZACION_DB_LF',30,'verify');
INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,clean_result_value) SELECT operation_code,step_order,step_id,CASE WHEN operation_code='CREACION_SKILL_LF' THEN 'STEP_CLEAN_PASS' ELSE 'PASS_CLEAN' END FROM public.lf_operation_steps;
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload)
SELECT 'CREATION',step_order,step_id,'STEP_CLEAN_PASS',
CASE step_id WHEN 'classification' THEN '{"authorized_businesses":["LF"]}'::jsonb
WHEN 'github_readback' THEN jsonb_build_object('sha_match_status','PASS','readback_files',jsonb_build_array(jsonb_build_object('path','skills/fixture_skill/SKILL.md','file_sha',repeat('a',40))))
ELSE '{}'::jsonb END FROM public.lf_operation_steps WHERE operation_code='CREACION_SKILL_LF';
INSERT INTO public.lf_skill_catalog_v1(skill_code,status,effect,required_operation,handler_fn) VALUES('FIXTURE_SKILL','READY','READ_ONLY','EJECUCION_PERFIL_LF','fixture_handler');
INSERT INTO public.lf_skill_selection_registry_v1(skill_code,descriptor_status,descriptor,source_revision,source_ref,synced_at)
VALUES('FIXTURE_SKILL','CURRENT','{"schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1"}','gitblob:'||repeat('a',40),'github://cristhianlujan/claude-persona-lf-patch/skills/fixture_skill/SKILL.md',now()-interval '1 hour');
INSERT INTO public.lf_profile_selection_registry_v1(profile_code,descriptor_status) VALUES('REPAIR','CURRENT');
INSERT INTO public.lf_profile_selector_policy_v1(profile_code,channels) VALUES('REPAIR',ARRAY['PROGRAMACION']);
INSERT INTO public.lf_skill_selector_policy_v1(profile_code,skill_code,required_operation,channels,allowed_effects,selection_mode,enabled,applicability_contract,owner_decision_required)
VALUES('REPAIR','FIXTURE_SKILL','EJECUCION_PERFIL_LF',ARRAY['PROGRAMACION'],ARRAY['READ_ONLY'],'SEMANTIC_OPTIONAL',true,'{"selection_business":"LF"}',false);
WITH x AS (SELECT '{"status":"CANDIDATE_READY_FOR_VERIFICATION","binding_receipt":{"scope":"CANDIDATE_ONLY","write_performed":false}}'::jsonb o)
INSERT INTO public.lf_skill_invocation_v1(skill_run_id,skill_code,parent_execution_id,profile_code,status,output,evidence_ref,created_at)
SELECT 'RUN-FIXTURE','FIXTURE_SKILL','PARENT','REPAIR','COMPLETED',o,'SKILLRUN:RUN-FIXTURE:'||encode(extensions.digest(convert_to(o::text,'UTF8'),'sha256'),'hex'),now()+interval '2 hours' FROM x;
WITH x AS (SELECT jsonb_build_object('selection_evidence',jsonb_build_object('descriptor_revision','gitblob:'||repeat('a',40))) e)
INSERT INTO public.lf_profile_skill_selection_receipt_v1(skill_run_id,parent_execution_id,skill_code,profile_code,channel,selection_evidence,selection_sha256)
SELECT 'RUN-FIXTURE','PARENT','FIXTURE_SKILL','REPAIR','PROGRAMACION',e,encode(extensions.digest(convert_to(e::text,'UTF8'),'sha256'),'hex') FROM x;
CREATE TABLE public.fixture_old_result AS SELECT public.lf_skill_creation_integral_acceptance_v1('CREATION') AS result;
DO $check$ BEGIN IF (SELECT result->>'valid' FROM public.fixture_old_result) IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'BASELINE_NOT_REPRODUCED';END IF; RAISE NOTICE 'PASS A08_BASELINE_CANDIDATE_ACCEPTED';END $check$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
SELECT 'EXEC-DB-TRAIN-PR0-'||left(:'migration_code',14)||'-R1','ACTUALIZACION_DB_LF','MIGRATION',:'migration_code','cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'migration_code'||'.sql','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":0,"train_run_id":"1"}';
\i :migration_path
DO $check$ BEGIN IF public.lf_skill_creation_integral_acceptance_v1('CREATION') IS DISTINCT FROM (SELECT result FROM public.fixture_old_result) THEN RAISE EXCEPTION 'HISTORICAL_RESULT_CHANGED';END IF; RAISE NOTICE 'PASS A08_HISTORICAL_EXACT';END $check$;
UPDATE public.lf_operation_execution SET created_at=now()+interval '1 hour' WHERE execution_id='CREATION';
CREATE FUNCTION public.fixture_assert(p_code text) RETURNS void LANGUAGE plpgsql AS $assert$
DECLARE r jsonb;
BEGIN
 r:=public.lf_skill_creation_integral_acceptance_v1('CREATION');
 IF p_code='VALID' THEN IF r->>'valid' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'EXPECTED_VALID %',r; END IF;
 ELSE IF r->>'valid' IS DISTINCT FROM 'false' OR r->>'code' IS DISTINCT FROM p_code THEN RAISE EXCEPTION 'EXPECTED % GOT %',p_code,r;END IF; END IF;
 RAISE NOTICE 'PASS A08_CASE %',p_code;
END $assert$;
SELECT public.fixture_assert('A08_TERMINAL_EFFECT_CONTRACT_REQUIRED');
CREATE FUNCTION public.fixture_contract(p_outcome text) RETURNS void LANGUAGE plpgsql AS $fixture$
DECLARE c jsonb; h text; rq text; scope jsonb;
BEGIN
 SELECT request_sha256,manifest#>'{router_profile_handoff,scope}' INTO rq,scope FROM public.lf_operation_execution WHERE execution_id='PARENT';
 c:=jsonb_build_object('schema_version','LF_SKILL_TERMINAL_EFFECT_CONTRACT_V1','request_sha256',rq,'target_code','FIXTURE_SKILL','target_path','skills/fixture_skill','authorized_scope',scope,'intended_outcome',p_outcome,'rationale','Synthetic fixture: explicit terminal effect for this test.', 'expected_effect',CASE WHEN p_outcome='GOVERNED_EFFECT_REQUIRED' THEN '{"operation_code":"ACTUALIZACION_DB_LF","target_type":"MIGRATION","target_code":"MIGRATION_FIXTURE","target_path":"supabase/migrations/fixture.sql"}'::jsonb ELSE 'null'::jsonb END);
 h:=encode(extensions.digest(convert_to(c::text,'UTF8'),'sha256'),'hex');
 UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_build_object('terminal_effect_contract',c) WHERE execution_id='CREATION' AND step_id='intake';
 UPDATE public.lf_operation_execution_steps SET evidence_payload=evidence_payload||jsonb_build_object('terminal_effect_contract_sha256',h) WHERE execution_id='CREATION' AND step_id IN ('classification','canonical_design');
 UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_build_object('terminal_effect_review',jsonb_build_object('schema_version','LF_SKILL_TERMINAL_EFFECT_REVIEW_V1','request_sha256',rq,'contract_sha256',h,'intended_outcome',p_outcome,'reviewer_role','NATIVE_CONTRACT_JUDGE','verdict','PASS','rationale','Synthetic fixture review of exact original request and expected outcome.')) WHERE execution_id='CREATION' AND step_id='contract_judge';
END $fixture$;
SELECT public.fixture_contract('INFORMATION_ONLY');
SELECT public.fixture_assert('VALID');
SELECT public.fixture_contract('CANDIDATE_DELIVERY');
SELECT public.fixture_assert('VALID');
SELECT public.fixture_contract('GOVERNED_EFFECT_REQUIRED');
SELECT public.fixture_assert('A08_GOVERNED_EFFECT_ROUTE_REQUIRED');
UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_set(evidence_payload,'{terminal_effect_review,intended_outcome}','"CANDIDATE_DELIVERY"') WHERE execution_id='CREATION' AND step_id='contract_judge';
SELECT public.fixture_assert('A08_TERMINAL_EFFECT_REVIEW_REQUIRED');
SELECT public.fixture_contract('GOVERNED_EFFECT_REQUIRED');
UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_set(evidence_payload,'{terminal_effect_contract,request_sha256}',to_jsonb(repeat('b',64))) WHERE execution_id='CREATION' AND step_id='intake';
SELECT public.fixture_assert('A08_TERMINAL_EFFECT_CONTRACT_REQUIRED');
SELECT public.fixture_contract('GOVERNED_EFFECT_REQUIRED');
UPDATE public.lf_skill_catalog_v1 SET effect='WRITE_GOVERNED',required_operation='ACTUALIZACION_DB_LF' WHERE skill_code='FIXTURE_SKILL';
UPDATE public.lf_skill_selector_policy_v1 SET allowed_effects=ARRAY['WRITE_GOVERNED'],required_operation='ACTUALIZACION_DB_LF' WHERE skill_code='FIXTURE_SKILL';
SELECT public.fixture_assert('A05_ENABLED_AUTHORIZED_CONSUMER_REQUIRED');
INSERT INTO public.lf_profile_write_authority_v1(profile_code,operation_code,status) VALUES('REPAIR','ACTUALIZACION_DB_LF','ACTIVE');
SELECT public.fixture_assert('A08_REAL_REVISION_BOUND_INVOCATION_REQUIRED');
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,created_by_execution_id,request_sha256)
SELECT 'EFFECT','ACTUALIZACION_DB_LF','MIGRATION','MIGRATION_FIXTURE','cristhianlujan/claude-persona-lf-patch','supabase/migrations/fixture.sql','COMPLETED','{"profile_handoff":{"skill_run_id":"RUN-FIXTURE","source_execution_id":"PARENT"}}','PARENT',request_sha256 FROM public.lf_operation_execution WHERE execution_id='PARENT';
UPDATE public.lf_skill_invocation_v1 SET child_execution_id='EFFECT' WHERE skill_run_id='RUN-FIXTURE';
SELECT public.fixture_assert('A08_REAL_REVISION_BOUND_INVOCATION_REQUIRED');
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status) SELECT 'EFFECT',step_order,step_id,'PASS_CLEAN' FROM public.lf_operation_steps WHERE operation_code='ACTUALIZACION_DB_LF';
UPDATE public.lf_operation_execution SET target_code='WRONG_TARGET' WHERE execution_id='EFFECT';
SELECT public.fixture_assert('A08_REAL_REVISION_BOUND_INVOCATION_REQUIRED');
UPDATE public.lf_operation_execution SET target_code='MIGRATION_FIXTURE',request_sha256=repeat('f',64) WHERE execution_id='EFFECT';
SELECT public.fixture_assert('A08_REAL_REVISION_BOUND_INVOCATION_REQUIRED');
UPDATE public.lf_operation_execution SET request_sha256=(SELECT request_sha256 FROM public.lf_operation_execution WHERE execution_id='PARENT') WHERE execution_id='EFFECT';
SELECT public.fixture_assert('VALID');
\echo A08_TERMINAL_EFFECT_PG17_PASS
