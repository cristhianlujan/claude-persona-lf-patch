-- Sibling database only. Recreate both cursors, never import business payloads.
CREATE SCHEMA private;
CREATE TABLE public.lf_operation_execution(execution_id text primary key,operation_code text,status text,manifest jsonb,target_code text,target_repo text,target_path text,target_type text,lease_owner text,lease_expires_at timestamptz,created_at timestamptz default now());
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_id text,status text,evidence_payload jsonb);
CREATE TABLE public.lf_operation_contracts(operation_code text,status text,allowed jsonb);
CREATE TABLE public.lf_activos(codigo_activo text,tipo_activo text,archived_at timestamptz,metadata jsonb);
CREATE TABLE public.lf_qualification_receipts(subject_code text,subject_type text,revision_sha256 text,qualified_at timestamptz,created_by_execution_id text,invalidated_at timestamptz);
CREATE TABLE private.lf_execution_pins_v1(seq bigint generated always as identity,execution_id text,pin_key text,pin_kind text,pin_sha256 text,pin_payload jsonb,pinned_at timestamptz default now());
CREATE TABLE private.lf_harness_step_class_v1(dummy text);
CREATE TABLE private.lf_harness_shadow_scope_v1(input_locators jsonb);
CREATE TABLE private.lf_lifecycle_stages_v1(dummy text);
CREATE TABLE private.lf_harness_execution_deprecation_v1(execution_id text);
CREATE TABLE private.lf_component_activations_v1(activation_id bigint,component_type text,component_code text,consumer_scope text,revision_sha256 text);
CREATE TABLE private.lf_component_succession_v1(predecessor_activation_id bigint,successor_activation_id bigint,disposition text);
CREATE FUNCTION private.lf_component_pin_valid_v1(bigint) RETURNS boolean LANGUAGE sql AS $$ SELECT $1=1 $$;
CREATE FUNCTION private.lf_component_activation_current_v1(bigint) RETURNS boolean LANGUAGE sql AS $$ SELECT $1=2 $$;
CREATE FUNCTION private.lf_execution_pin_current_v1(text,text) RETURNS private.lf_execution_pins_v1 LANGUAGE sql AS
 $$ SELECT * FROM private.lf_execution_pins_v1 WHERE execution_id=$1 AND pin_kind=$2 $$;
CREATE FUNCTION private.lf_sha256_jsonb_v1(jsonb) RETURNS text LANGUAGE sql AS $$SELECT encode(sha256(convert_to($1::text,'UTF8')),'hex')$$;
CREATE FUNCTION private.lf_execution_lane_v1(text) RETURNS text LANGUAGE sql AS $$ SELECT 'GPT_NATIVE'::text $$;
CREATE FUNCTION private.lf_effect_scope_v1(public.lf_operation_execution) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
CREATE FUNCTION private.lf_step_contract_set_v1(text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"context_admission":"same"}'::jsonb$$;
CREATE FUNCTION public.lf_operation_revision_sha256_v1(text) RETURNS text LANGUAGE sql AS $$ SELECT repeat('b',64) $$;
CREATE FUNCTION public.lf_qualification_current_v1(text,text,text) RETURNS boolean LANGUAGE sql AS
 $$ SELECT EXISTS(SELECT FROM public.lf_qualification_receipts WHERE revision_sha256=$3 AND invalidated_at IS NULL) $$;

CREATE FUNCTION public.lf_profile_skill_reconcile_late_v1(text) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"status":"READY"}'::jsonb $$;
CREATE FUNCTION public.lf_profile_execution_context_admission_v1(text) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"status":"BLOCKED","blocking_code":"TEST_CONTEXT_REACHED"}'::jsonb $$;
CREATE FUNCTION public.lf_profile_policy_selection_prepare_v1(text) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"status":"READY"}'::jsonb $$;
CREATE FUNCTION public.lf_profile_ig_open_work_v1(text) RETURNS jsonb LANGUAGE sql AS $$ SELECT '[]'::jsonb $$;
CREATE FUNCTION public.lf_profile_ig_open_work_output_field_v2(text,jsonb) RETURNS text LANGUAGE sql AS $$ SELECT 'ig'::text $$;
CREATE TABLE public.lf_operation_steps(dummy text);
DO $roles$
BEGIN
 IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon NOLOGIN; END IF;
 IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated NOLOGIN; END IF;
 IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role NOLOGIN; END IF;
END $roles$;
INSERT INTO public.lf_qualification_receipts VALUES('EJECUCION_PERFIL_LF','OPERATION',repeat('b',64),now(),'setup',NULL);
-- CANDIDATE
BEGIN;
-- Isolated port: both production handoffs returned exactly this result.
DROP FUNCTION public.lf_router_profile_execution_handoff_validate_v1(jsonb,text,text);
CREATE FUNCTION public.lf_router_profile_execution_handoff_validate_v1(text_h jsonb,req text,profile text) RETURNS jsonb LANGUAGE sql AS
 $$ SELECT '{"valid":false,"code":"PROFILE_HANDOFF_OPERATION_REVISION_STALE"}'::jsonb $$;
DELETE FROM public.lf_qualification_receipts WHERE created_by_execution_id='setup';
DO $test$
DECLARE id text; profile text; h jsonb; r jsonb; v jsonb; failures text[]:='{}';
 op text:='EJECUCION_PERFIL_LF'; a text:=repeat('a',64); b text:=repeat('b',64);
BEGIN
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,manifest,target_repo,target_code) VALUES
 ('T0','ACTUALIZACION_DB_LF','COMPLETED','{"train_run_id":"1","pr":"6341","producer":"lf-migration-merge-train"}','org/repo','20261221184600_lf_d06_gate2_enforcement_v1'),
 ('T1','ACTUALIZACION_DB_LF','COMPLETED','{"train_run_id":"2","pr":"6366","producer":"lf-migration-merge-train"}','org/repo','20261221215431_lf_d06_recorder_pin_successor_v1');
 INSERT INTO public.lf_qualification_receipts VALUES(op,'OPERATION',a,now()-interval '1 day','EXEC-D06-GATE2-TRAIN-1',NULL),(op,'OPERATION',b,now()+interval '1 day','EXEC-D06-REPINS-TRAIN-2',NULL);
 FOREACH id IN ARRAY ARRAY['E6FDA4B8','70EA06C6'] LOOP
  profile:=CASE WHEN id='E6FDA4B8' THEN 'PERFIL-PRODUCT-DIRECTOR-LF' ELSE 'PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF' END;
  h:=jsonb_build_object('profile_code',profile,'fingerprint_sha256',repeat('f',64),'operation_revision_sha256',a,'effect_authority',false,
   'router_authorization_receipt',jsonb_build_object('operation_revision_sha256',a,'effect_authority',false));
  INSERT INTO public.lf_operation_execution VALUES(id,op,'IN_PROGRESS',
   '{"gate2_auto_materialized":true,"executor_mode":"GPT_NATIVE","executor_provider":"OPENAI_CHATGPT_NATIVE","caller_repository":"org/repo","caller_workflow_ref":"flow","no_write":true,"governed_repair_write":false,"governed_caller_method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1"}'::jsonb||jsonb_build_object('router_profile_handoff',h),profile,'org/repo','source','PERFIL');
  INSERT INTO public.lf_activos VALUES(profile,'PERFIL',NULL,'{"profile_slug":"test"}');
  INSERT INTO private.lf_execution_pins_v1(execution_id,pin_key,pin_kind,pin_sha256,pin_payload) VALUES
    (id,op,'OPERATION_REVISION',a,'{}'),(id,op,'STEP_CONTRACT_SET',private.lf_sha256_jsonb_v1(private.lf_step_contract_set_v1(op)),jsonb_build_object('steps',private.lf_step_contract_set_v1(op))),
    (id,'GPT_NATIVE','OWNER_LANE',private.lf_sha256_jsonb_v1(jsonb_build_object('lane','GPT_NATIVE','owner',id)),'{}'),
    (id,op,'EFFECT_SCOPE',private.lf_sha256_jsonb_v1('{}'),'{}');
  UPDATE private.lf_execution_pins_v1 SET pin_payload=jsonb_build_object('owner',id) WHERE execution_id=id AND pin_kind='OWNER_LANE';
  INSERT INTO public.lf_operation_execution_steps SELECT id,k,'STEP_PASS_WITH_EVIDENCE',jsonb_build_object('trust_validation','{"valid":true}'::jsonb,'handoff_fingerprint_sha256',h->>'fingerprint_sha256','router_authorization_receipt',h->'router_authorization_receipt')
   FROM unnest(ARRAY['init_execution','router','profile_resolve','profile_source_read','input_validate','context_admission','research_baseline_freeze']) k
   WHERE id='70EA06C6' OR k NOT IN ('context_admission','research_baseline_freeze');
  r:=public.lf_profile_native_bridge_prepare_v1(id,repeat('a',40),'sha256:'||repeat('b',64),id);
  IF (CASE WHEN id='E6FDA4B8' THEN r->>'blocking_code'='TEST_CONTEXT_REACHED' ELSE r->>'next_step'='execute_profile' END) IS NOT TRUE
   OR public.lf_execution_continuation_decide_v1(id)->>'decision' IS DISTINCT FROM 'SAME_EXECUTION'
   THEN failures:=array_append(failures,id||left(r::text,200)); END IF;
  v:=public.lf_router_profile_execution_handoff_validate_v1(h,'',profile);
  IF private.lf_existing_profile_read_v1(id,h||'{"effect_authority":true}'::jsonb,v)
     OR private.lf_existing_profile_read_v1(id,h,'{"valid":false,"code":"OTHER"}')
     OR private.lf_recorder_revision_matches_v1(id,repeat('c',64),b)
  THEN failures:=array_append(failures,id||' forged or unknown'); END IF;
 END LOOP;
 UPDATE public.lf_qualification_receipts SET invalidated_at=now() WHERE revision_sha256=a;
 IF private.lf_recorder_revision_matches_v1(id,a,b) THEN failures:=array_append(failures,'revoked'); END IF;
 INSERT INTO private.lf_component_activations_v1 VALUES(1,'OPERATION',op,'run',a),(2,'OPERATION',op,'run',b);
 INSERT INTO private.lf_component_succession_v1 VALUES(1,2,'COMPATIBLE');
 IF NOT private.lf_recorder_revision_matches_v1(id,a,b) THEN failures:=array_append(failures,'L09'); END IF;
 UPDATE private.lf_component_succession_v1 SET disposition='INCOMPATIBLE';
 IF private.lf_recorder_revision_matches_v1(id,a,b) THEN failures:=array_append(failures,'bad edge'); END IF;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION 'Review continuation cases %',failures; END IF;
END $test$;
ROLLBACK;
