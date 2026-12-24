"""PG17 only: opening an operation retires the idle ones on the same target and says what they lacked."""
import json
import re
import runpy

DATABASE = "lf_open_retires_idle"
RETIRED = ("EXEC-SKILL-4D861E720AD0A83B", "EXEC-SKILL-7F62FA42181E095C", "EXEC-SKILL-A7716CEB92F8C5C5",
           "EXEC-SKILL-0AACC36C54225944", "EXEC-SKILL-3844F298308D80CF")
# Published but still open, and pending: the one-time cleaning must not touch them.
KEPT = ("EXEC-SKILL-EC2F5737112969B4", "EXEC-SKILL-075101D8D8BA2BA5")

# Real tables reduced to the columns the real functions read and write.
TABLES = """SET check_function_bodies=off;
CREATE SCHEMA private; CREATE SCHEMA extensions; CREATE SCHEMA plataforma; CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
DO $$ DECLARE r text; BEGIN FOREACH r IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=r) THEN EXECUTE 'CREATE ROLE '||r||' NOLOGIN'; END IF; END LOOP; END $$;
GRANT USAGE ON SCHEMA private,public TO service_role;
CREATE TABLE plataforma.config_global(id bigserial PRIMARY KEY,scope text,config_key text,config_value text,value_type text,value_status text,
 description text,valid_from timestamptz DEFAULT now());
CREATE TABLE public.lf_operation_execution(execution_id text PRIMARY KEY,operation_code text,target_type text,target_code text,target_repo text,
 target_path text,status text DEFAULT 'IN_PROGRESS',completed_at timestamptz,manifest jsonb DEFAULT '{}',created_at timestamptz DEFAULT now(),
 updated_at timestamptz DEFAULT now(),created_by_execution_id text,idempotency_key text,request_sha256 text);
CREATE UNIQUE INDEX ON public.lf_operation_execution(operation_code,idempotency_key) WHERE idempotency_key IS NOT NULL;
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_order int,step_id text,status text,evidence_payload jsonb,observed_at timestamptz DEFAULT now());
CREATE TABLE public.lf_operation_steps(operation_code text,step_order int,step_id text,required boolean,active boolean,execution_order int);
CREATE TABLE public.lf_skill_catalog_v1(skill_code text PRIMARY KEY,status text,effect text,required_operation text,handler_fn text,input_required text[],opener_fn text);
CREATE TABLE public.lf_skill_selector_policy_v1(profile_code text,skill_code text,required_operation text,channels text[],allowed_effects text[],enabled boolean,
 applicability_contract jsonb,owner_decision_required boolean);
CREATE TABLE public.lf_skill_selection_registry_v1(skill_code text,descriptor_status text,descriptor jsonb,source_revision text);
CREATE TABLE public.lf_profile_write_authority_v1(profile_code text,operation_code text,status text);
CREATE TABLE public.lf_skill_invocation_v1(skill_run_id text PRIMARY KEY,skill_code text,parent_execution_id text,profile_code text,status text,blocking_code text,
 input_sha256 text,output jsonb,evidence_ref text,child_execution_id text);
CREATE FUNCTION private.lf_component_handoff_requested_v1(jsonb) RETURNS boolean LANGUAGE sql AS $$SELECT false$$;
CREATE FUNCTION public.lf_skill_child_caller_manifest_v1(text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
CREATE FUNCTION public.lf_skill_rule_child_readback_v1(text,text,text) RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"code":"ROUTER_DOWNSTREAM_AUTHORITY_VALID"}'::jsonb$$;
CREATE FUNCTION public.fx_handler(p jsonb) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"status":"COMPLETED"}'::jsonb$$;
CREATE FUNCTION public.fx_open(p_child text,p_input jsonb,p_parent text,p_run text,p_sha text) RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN
 PERFORM public.fn_lf_operation_reserve_execution_v1(p_child,'ACTUALIZACION_SKILL_LF','SKILL',p_input->>'target_code','k:'||p_run,p_sha,p_parent);
 IF p_input ? 'fail' THEN RAISE EXCEPTION 'FX_OPENER_FAILED'; END IF; RETURN '{}'; END$$;
INSERT INTO public.lf_skill_catalog_v1 VALUES('SKILL_UPDATE_APPLY','READY','WRITE_GOVERNED','ACTUALIZACION_SKILL_LF','fx_handler','{target_code}','fx_open');
INSERT INTO public.lf_skill_selector_policy_v1 VALUES('PERFIL-X','SKILL_UPDATE_APPLY','ACTUALIZACION_SKILL_LF','{PROGRAMACION}','{WRITE_GOVERNED}',true,'{}',false);
INSERT INTO public.lf_profile_write_authority_v1 VALUES('PERFIL-X','ACTUALIZACION_SKILL_LF','ACTIVE');
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,manifest,request_sha256)
 VALUES('PARENT','EJECUCION_PERFIL_LF','PERFIL','PERFIL-X','{"router_profile_handoff":{"channel":"PROGRAMACION","business":"LF"}}',repeat('a',64));
INSERT INTO public.lf_operation_steps SELECT op,o,s,true,true,o FROM unnest(ARRAY['ACTUALIZACION_SKILL_LF','CREACION_PERFIL_LF']) op,
 (VALUES(10,'router'),(40,'change_scope'),(70,'github_write'),(120,'close')) v(o,s);
CREATE FUNCTION public.fx_prior(id text,op text,target text,idle interval,stype text DEFAULT 'SKILL') RETURNS void LANGUAGE sql AS $$
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_path,created_at,updated_at)
  VALUES(id,op,stype,target,'skills/'||target||'/SKILL.md',now()-idle,now()-idle);
 INSERT INTO public.lf_operation_execution_steps VALUES(id,10,'router','STEP_CLEAN_PASS','{}',now()-idle),
  (id,40,'change_scope','STEP_PASS_WITH_EVIDENCE','{"defect":"Falta X"}',now()-idle),
  (id,70,'github_write','BLOCKED_STEP_NOT_CLEAN','{"pr_number":"77"}',now()-idle); $$;
CREATE FUNCTION public.fx_reserve(id text,op text,target text,stype text DEFAULT 'SKILL') RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.fn_lf_operation_reserve_execution_v1(id,op,stype,target,'k:'||id,repeat('b',64),'PARENT') $$;
CREATE FUNCTION public.fx_status(VARIADIC ids text[]) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_object_agg(execution_id,status) FROM public.lf_operation_execution WHERE execution_id=ANY(ids) $$;
"""

CASES = """CREATE TEMP TABLE r(k text,v jsonb);
SELECT fx_prior('OLD-IDLE','ACTUALIZACION_SKILL_LF','T1','2 days'),fx_prior('OLD-RECENT','ACTUALIZACION_SKILL_LF','T1','2 hours'),
 fx_prior('OLD-OTHER','ACTUALIZACION_SKILL_LF','T2','2 days'),fx_prior('OLD-CREATE','CREACION_SKILL_LF','T1','2 days'),fx_prior('OLD-DONE','ACTUALIZACION_SKILL_LF','T1','3 days');
UPDATE lf_operation_execution SET status='COMPLETED' WHERE execution_id='OLD-DONE';
INSERT INTO r SELECT 'open',fx_reserve('NEW1','ACTUALIZACION_SKILL_LF','T1');
INSERT INTO r SELECT 'open_state',fx_status('OLD-IDLE','OLD-RECENT','OLD-OTHER','OLD-CREATE','OLD-DONE','NEW1');
SELECT fx_prior('OLD-LATER','ACTUALIZACION_SKILL_LF','T1','2 days');
INSERT INTO r SELECT 'replay',fx_reserve('NEW1','ACTUALIZACION_SKILL_LF','T1');
INSERT INTO r SELECT 'replay_state',fx_status('OLD-LATER');
INSERT INTO r SELECT 'clean',fx_reserve('NEW-CLEAN','ACTUALIZACION_SKILL_LF','T9');
SELECT fx_prior('RUN-IDLE','EJECUCION_PERFIL_LF','PERFIL-Z','5 days','PERFIL');
INSERT INTO r SELECT 'not_listed',fx_reserve('RUN-NEW','EJECUCION_PERFIL_LF','PERFIL-Z','PERFIL');
INSERT INTO r SELECT 'not_listed_state',fx_status('RUN-IDLE');
SELECT fx_prior('PRED','CREACION_PERFIL_LF','PERFIL-S-LF','5 days','PERFIL');
INSERT INTO lf_skill_invocation_v1(skill_run_id,skill_code,child_execution_id) VALUES('R-S','LF_SKILL_OPEN_SUCCESSOR_EXECUTION','SUCC');
INSERT INTO r SELECT 'successor',fx_reserve('SUCC','CREACION_PERFIL_LF','PERFIL-S-LF','PERFIL');
INSERT INTO r SELECT 'successor_state',fx_status('PRED');
SELECT fx_prior('INV-OLD','ACTUALIZACION_SKILL_LF','T3','2 days'),fx_prior('INV-KEEP','ACTUALIZACION_SKILL_LF','T4','2 days');
INSERT INTO r SELECT 'invoke',lf_skill_invoke_v1('SKILL_UPDATE_APPLY','PARENT','{"target_code":"T3"}');
INSERT INTO r SELECT 'invoke_replay',lf_skill_invoke_v1('SKILL_UPDATE_APPLY','PARENT','{"target_code":"T3"}');
INSERT INTO r SELECT 'invoke_fail',lf_skill_invoke_v1('SKILL_UPDATE_APPLY','PARENT','{"target_code":"T4","fail":true}');
INSERT INTO r SELECT 'invoke_state',fx_status('INV-OLD','INV-KEEP');
-- An existing guard that refuses the retirement must not stop the opening.
SELECT fx_prior('GUARDED','ACTUALIZACION_SKILL_LF','T5','2 days');
CREATE FUNCTION fx_guard() RETURNS trigger LANGUAGE plpgsql AS $$BEGIN IF NEW.status='ABANDONED' THEN RAISE EXCEPTION 'FX_GUARD'; END IF; RETURN NEW; END$$;
CREATE TRIGGER fx_guard BEFORE UPDATE ON lf_operation_execution FOR EACH ROW EXECUTE FUNCTION fx_guard();
INSERT INTO r SELECT 'guarded',fx_reserve('NEW5','ACTUALIZACION_SKILL_LF','T5');
INSERT INTO r SELECT 'guarded_state',fx_status('GUARDED');
DROP TRIGGER fx_guard ON lf_operation_execution;
-- Without the data nothing is retired.
UPDATE plataforma.config_global SET value_status='PLACEHOLDER';
INSERT INTO r SELECT 'no_config',fx_reserve('NEW6','ACTUALIZACION_SKILL_LF','T5');
INSERT INTO r SELECT 'no_config_state',fx_status('GUARDED');
INSERT INTO r SELECT 'acl',jsonb_build_array(has_function_privilege('anon','private.lf_operation_retire_idle_on_open_v1(text)','EXECUTE'),
 has_function_privilege('service_role','private.lf_operation_retire_idle_on_open_v1(text)','EXECUTE'));
SELECT jsonb_object_agg(k,v) FROM r;"""


def qualify(root, query, migration):
    here = root / "sandbox/lf_contract_gate_test"
    common = runpy.run_path(str(here / "transversal_assets/validation_report/validation_report.py"))
    published = runpy.run_path(str(here / "nucleo_ci/d06_required_skill_pg17.py"))["published"]
    report = common["ValidationReport"](name="open-retires-idle-pg17")
    query(TABLES)
    # Exact production bodies: the migration itself refuses any other preimage.
    fixture = (here / "adaptive_harness/native_operational_pg17/operation_declaration_fixture.sql").read_text()
    query(re.search(r"CREATE OR REPLACE FUNCTION public\.fn_lf_operation_reserve_execution_v1\(.*?\$function\$.*?\$function\$", fixture, re.S)[0] + ";")
    query((here / "nucleo_ci/skill_invoke_live_pg17.sql").read_text())
    query(published(migration, "public.lf_execution_mark_abandoned_v1", "_lf_generic_rule_engine_and_abandon_v1.sql"))
    query("".join(f"SELECT fx_prior('{c}','ACTUALIZACION_SKILL_LF','{c}','5 days');" for c in RETIRED + KEPT))
    query(f"""INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,manifest)
     VALUES('EXEC-DB-TRAIN-PR1-{migration.stem[:14]}-R1','ACTUALIZACION_DB_LF','MIGRATION','{migration.stem}','cristhianlujan/claude-persona-lf-patch',
      'supabase/migrations/{migration.name}','{{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1"}}');""")
    query(migration.read_text())
    cleaned = json.loads(query("SELECT public.fx_status(VARIADIC ARRAY['" + "','".join(RETIRED + KEPT) + "']);"))
    r = json.loads(query("BEGIN;\n" + CASES + "\nROLLBACK;").splitlines()[-1])
    ids = lambda key: [x["execution_id"] for x in r[key].get("retired_on_open") or []]
    first = (r["open"].get("retired_on_open") or [{}])[0]
    for name, ok, action in (
        ("cleaned_once", all(cleaned[c] == "ABANDONED" for c in RETIRED) and all(cleaned[c] == "IN_PROGRESS" for c in KEPT),
         "Retire only the five approved."),
        ("retires_idle", ids("open") == ["OLD-IDLE"] and r["open"]["result"] == "RESERVED_NEW_EXECUTION"
         and r["open_state"] == {"OLD-IDLE": "ABANDONED", "OLD-RECENT": "IN_PROGRESS", "OLD-OTHER": "IN_PROGRESS",
                                 "OLD-CREATE": "IN_PROGRESS", "OLD-DONE": "COMPLETED", "NEW1": "IN_PROGRESS"},
         "Same operation, same target and 24 idle hours."),
        ("says_what_lacked", first.get("missing_steps") == ["github_write", "close"] and first.get("purpose") == "Falta X"
         and first.get("pr_number") == "77", "Name the missing steps, purpose and PR."),
        ("replay", ids("replay") == ["OLD-IDLE"] and r["replay_state"] == {"OLD-LATER": "IN_PROGRESS"}, "A replay retires nothing new."),
        ("nothing_to_retire", r["clean"]["retired_on_open"] == [] and r["clean"]["dispatch_permitted"] is True, "Open as always."),
        ("not_listed", ids("not_listed") == [] and r["not_listed_state"] == {"RUN-IDLE": "IN_PROGRESS"}, "Profile runs never replace each other."),
        ("successor", ids("successor") == [] and r["successor_state"] == {"PRED": "IN_PROGRESS"}, "The successor route closes its predecessor."),
        ("invoke", r["invoke"]["status"] == "COMPLETED" and ids("invoke") == ["INV-OLD"] and ids("invoke_replay") == ["INV-OLD"]
         and r["invoke_replay"]["replay"] is True, "The caller sees the list."),
        ("failed_open", r["invoke_fail"].get("blocking_code") == "FX_OPENER_FAILED"
         and r["invoke_state"] == {"INV-OLD": "ABANDONED", "INV-KEEP": "IN_PROGRESS"}, "A failed opening undoes its retirement."),
        ("never_blocks", r["guarded"]["result"] == "RESERVED_NEW_EXECUTION" and ids("guarded") == []
         and r["guarded_state"] == {"GUARDED": "IN_PROGRESS"}, "Cleaning never decides the opening."),
        ("no_config", r["no_config"]["result"] == "RESERVED_NEW_EXECUTION" and r["no_config_state"] == {"GUARDED": "IN_PROGRESS"},
         "The list of operations is data."),
        ("acl", r["acl"] == [False, True], "Only the server retires."),
    ):
        report.check(name, ok, "OPEN_RETIRES_IDLE_CASE", {"action": action, "observed": json.dumps([cleaned, r])[:6000] if not ok else ""})
    report.raise_if_failed()
    print("OPEN_RETIRES_IDLE_PG17_PASS 12/12 fixture_only=true", flush=True)
