#!/usr/bin/env python3
"""PG18 transactional integration on live-object schema slice. NO Supabase credentials.
Unlike JS planners, this actually executes the current SQL functions and candidate
migration against isolated PostgreSQL 18. It does NOT prove signed external JWT,
native-model independent judge, full 11-step Router→Perfil or live migration.
"""
from __future__ import annotations
import json
import hashlib
from datetime import datetime, timezone
import os
import shutil
import subprocess
import time
import unittest
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
SLICE = ROOT / "sandbox/lf_contract_gate_test/input_governance_lifecycle/pg18_live_object_slice_baseline.sql"
MIGRATION = ROOT / "supabase/migrations/20261113030000_lf_ig_rule_lifecycle_writer_v2.sql"
OWNER = "00000000-0000-4000-8000-000000000111"
PARENT = "EXEC-PROFILE-GATE2-IGPG18CREATE0001"
PARENT2 = "EXEC-PROFILE-GATE2-IGPG18UPDATE0002"
RULE = "LF-IG-PG18-TEST-001"
SHA = "a" * 64

def jq(v):
    return "'" + json.dumps(v,ensure_ascii=False,separators=(',',':')).replace("'","''") + "'::jsonb"

def quote(v):
    return "'" + str(v).replace("'","''") + "'"

def fail_assert(cond, why):
    if not cond: raise AssertionError(why)

class PG18RealSQL(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        fail_assert(shutil.which("docker") is not None, "PG18_REQUIRED_DOCKER_MISSING")
        fail_assert(SLICE.is_file() and MIGRATION.is_file(), "PG18_REQUIRED_SOURCE_MISSING")
        cls.docker = "lf-ig-pg18-" + uuid.uuid4().hex[:10]
        image = os.environ.get("LF_PG18_IMAGE","postgres:18")
        if image != "postgres:18": raise AssertionError("PG18_IMAGE_MUST_BE_POSTGRES_18")
        r=subprocess.run(["docker","run","-d","--rm","--name",cls.docker,
            "-e","POSTGRES_PASSWORD=postgres","-e","POSTGRES_DB=postgres",image],
            text=True,capture_output=True,timeout=240)
        fail_assert(r.returncode==0,"PG18_DOCKER_RUN_FAILED "+r.stderr[-3000:])
        for _ in range(45):
            v=subprocess.run(["docker","exec",cls.docker,"pg_isready","-h", "127.0.0.1", "-U","postgres","-d","postgres"],
                text=True,capture_output=True,timeout=10)
            if v.returncode==0: break
            time.sleep(2)
        else: raise AssertionError("PG18_DOCKER_NOT_READY")
        version=cls.sql("SHOW server_version_num;").strip()
        print("REAL_PG_VERSION="+version,flush=True)
        fail_assert(int(version)>=180000 and int(version)<190000,"NOT_PG18")
        cls.sql(SLICE.read_text("utf-8"),timeout=350)
        print("PASS_PG18_LIVE_SCHEMA_SLICE_LOADED",flush=True)
        # Synthetic TRAIN context exists only in disposable PG18; real
        # deployment must resolve the already-created, OIDC-governed Train RUN.
        cls.train_run_id="43379990001"
        cls.train_execution="EXEC-DB-TRAIN-PR3803-20261113030000-R"+cls.train_run_id
        code="20261113030000_lf_ig_rule_lifecycle_writer_v2"
        repo="cristhianlujan/claude-persona-lf-patch"
        target="supabase/migrations/"+code+".sql"
        manifest={"producer":"lf-migration-merge-train","pr":3803,
          "train_run_id":cls.train_run_id,"head_sha":"e"*40,
          "router_authority_receipt":{
            "schema_version":"LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1",
            "operation_code":"ACTUALIZACION_DB_LF","target_repo":repo,
            "target_code":code,"target_path":target,
            "route_eligibility_only":True,"scope_attested":False}}
        cls.sql(f"""INSERT INTO public.lf_operation_execution(
          execution_id,operation_code,target_type,target_code,target_repo,
          target_path,status,request_sha256,manifest,idempotency_key,
          created_by_execution_id)
          VALUES({quote(cls.train_execution)},'ACTUALIZACION_DB_LF','MIGRATION',
          {quote(code)},{quote(repo)},{quote(target)},'IN_PROGRESS',
          {quote('f'*64)},{jq(manifest)},{quote('train:20261113030000:'+'e'*40)},
          {quote('LF-MIGRATION-TRAIN-RUN-'+cls.train_run_id)});""")
        guard_md5=cls.sql("SELECT md5(pg_get_functiondef("
          "'public.fn_lf_operation_provenance_guard_v1()'::regprocedure));")
        fail_assert(guard_md5=="1837873ff152a31db399327dec0f6c11",
                    "PG18_LIVE_PROVENANCE_GUARD_NOT_INSTALLED")
        # Reproduce the exact Train 23503 on the REAL live guard body,
        # before applying the candidate migration: nonexistent fake actor.
        registry_cols="operation_code,version,status,source_model,source_repo,source_paths,lifecycle_state_code,created_by_execution_id"
        registry_values="'PG18_GUARD_NEGATIVE','v0.1','CANDIDATO_READ_ONLY','GIT_FIRST_YAML','cristhianlujan/claude-persona-lf-patch','[]'::jsonb,'OP_CANDIDATE',"
        cls.sql("BEGIN; INSERT INTO public.lf_operation_registry("+
          registry_cols+") VALUES("+registry_values+
          quote("EXEC-MIGRATION-LF-IG-LIFECYCLE-V2")+"); ROLLBACK;",
          expect_fail="LF_OPERATION_PROVENANCE_CREATED_EXECUTION_MISSING")
        # The genuine Train ACTUALIZACION_DB_LF actor cannot own a NEW
        # operation; it fails the real scope-mismatch branch (23514).
        cls.sql("BEGIN; INSERT INTO public.lf_operation_registry("+
          registry_cols+") VALUES("+registry_values+
          quote(cls.train_execution)+"); ROLLBACK;",
          expect_fail="LF_OPERATION_PROVENANCE_CREATED_SCOPE_MISMATCH")
        fail_assert(cls.sql("SELECT count(*) FROM public.lf_operation_registry "
                  "WHERE operation_code='PG18_GUARD_NEGATIVE';")=="0",
                  "PG18_GUARD_NEGATIVES_PERSISTED")
        print("PASS_PG18_LIVE_PROVENANCE_GUARD_23503_AND_23514",flush=True)


        # Verify true PRE-COMMIT rollback, not only logical error handling.
        # Exact migration SQL is replayed inside the caller-controlled tx,
        # stripping ONLY its single outer BEGIN/COMMIT for this one check.
        baseline=cls.catalog_sha256()
        src=MIGRATION.read_text("utf-8")
        fail_assert(src.count("\nBEGIN;\n")==1 and src.count("\nCOMMIT;")==1,
                    "PG18_OUTER_TRANSACTION_WRAPPERS_DRIFT")
        inner=src.split("\nBEGIN;\n",1)[1].rsplit("\nCOMMIT;",1)[0]
        cls.sql("BEGIN;\n"+inner+"\nROLLBACK;",timeout=350)
        readback=cls.catalog_sha256()
        fail_assert(baseline==readback,"PG18_PRECOMMIT_ROLLBACK_CATALOG_DRIFT "+
                    baseline+" != "+readback)
        fail_assert(cls.sql("SELECT to_regclass('public.lf_ig_owner_decision_v2') IS NULL;")=="t",
                    "PG18_PRECOMMIT_ROLLBACK_LEFT_NEW_TABLE")
        print("PASS_PG18_PRECOMMIT_ROLLBACK_CATALOG_SHA256 "+baseline,flush=True)
        cls.sql(src,timeout=240)
        print("PASS_PG18_EXACT_MIGRATION_APPLIED",flush=True)
        # Success may only be credited to the proper bootstrap: a new,
        # scoped VULNERABILITY_COVERAGE_REPAIR_LF RUN reserved by official API.
        bootstrap="EXEC-BOOTSTRAP-PROMOCION-REGLA-LF-R"+cls.train_run_id
        provenance=cls.sql("""SELECT r.operation_code||'|'||r.status||'|'||
             r.created_by_execution_id||'|'||e.operation_code||'|'||e.status||'|'||
             e.created_by_execution_id||'|'||
             (e.manifest->>'bootstrap_operation_code')||'|'||
             (e.manifest->>'bootstrap_status_ceiling')||'|'||
             (e.manifest->>'source_train_request_sha256')
           FROM public.lf_operation_registry r
           JOIN public.lf_operation_execution e
             ON e.execution_id=r.created_by_execution_id
           WHERE r.operation_code='PROMOCION_REGLA_LF';""")
        expected="|".join(["PROMOCION_REGLA_LF","SANDBOX_ACTIVE",bootstrap,
          "VULNERABILITY_COVERAGE_REPAIR_LF","IN_PROGRESS",
          cls.train_execution,"PROMOCION_REGLA_LF","SANDBOX_ACTIVE","f"*64])
        fail_assert(provenance==expected,
                    "LIVE_GUARD_COMPATIBLE_PROVENANCE_READBACK_FAIL "+provenance)
        fail_assert(cls.sql("SELECT count(*) FROM public.lf_operation_registry "+
          "WHERE operation_code='PROMOCION_REGLA_LF' "+
          "AND created_by_execution_id='EXEC-MIGRATION-LF-IG-LIFECYCLE-V2';")=="0",
          "FAKE_PROVENANCE_ID_REMAINED")
        print("PASS_PG18_GENUINE_TRAIN_SCOPED_BOOTSTRAP_REGISTRATION_READBACK",flush=True)


    @classmethod
    def catalog_sha256(cls):
        return cls.sql("""SELECT encode(extensions.digest(convert_to(
          jsonb_build_object(
            'functions',(SELECT coalesce(jsonb_agg(
              jsonb_build_array(n.nspname,p.proname,pg_get_functiondef(p.oid),
                p.proacl::text) ORDER BY n.nspname,p.proname),
              '[]'::jsonb) FROM pg_proc p JOIN pg_namespace n
              ON n.oid=p.pronamespace WHERE n.nspname IN ('public','lf_ops')),
            'tables',(SELECT coalesce(jsonb_agg(
              jsonb_build_array(n.nspname,c.relname,c.relkind,
                c.relacl::text,c.relrowsecurity) ORDER BY n.nspname,c.relname),
              '[]'::jsonb) FROM pg_class c JOIN pg_namespace n
              ON n.oid=c.relnamespace WHERE n.nspname IN ('public','lf_ops')
                AND c.relkind IN ('r','v','S')),
            'skills',(SELECT coalesce(jsonb_agg(
               jsonb_build_array(skill_code,opener_fn,input_required)
               ORDER BY skill_code),'[]'::jsonb)
               FROM public.lf_skill_catalog_v1),
            'registry',(SELECT coalesce(jsonb_agg(
               jsonb_build_array(operation_code,status,version)
               ORDER BY operation_code),'[]'::jsonb)
               FROM public.lf_operation_registry))::text,
          'UTF8'),'sha256'),'hex');""")

    @classmethod
    def tearDownClass(cls):
        if getattr(cls,"docker",None):
            subprocess.run(["docker","rm","-f",cls.docker],
                           text=True,capture_output=True,timeout=30)

    @classmethod
    def sql(cls,s,timeout=90,expect_fail=None):
        p=subprocess.run(["docker","exec","-i",cls.docker,"psql","-X","-q","-A","-t",
            "-v","ON_ERROR_STOP=1","-U","postgres","-d","postgres"],
            input=s,text=True,capture_output=True,timeout=timeout)
        if expect_fail:
            fail_assert(p.returncode!=0 and expect_fail in p.stderr,
                        "NEGATIVE_DID_NOT_BLOCK:"+expect_fail+"\n"+p.stdout+"\n"+p.stderr[-1400:])
            return p.stderr
        if p.returncode!=0:
            raise AssertionError("PG18_SQL_FAILURE:\n"+p.stderr[-3500:]+"\nQUERY="+s[:1000])
        return p.stdout.strip()

    @classmethod
    def parent(cls,parent,patch,request="b"*64,proposed_by="product_director_lf"):
        # Isolated parent provenance fixture. These four prerequisite evidence
        # rows are NOT a real native model or judge invocation.
        data={"worker":"product_director_lf","output_type":"PRODUCT_DIRECTION_SPEC",
            "self_verdict":"PASS","deliverable_created":{"authority_status":"SUPPORTED","governed_rule_patch":patch,
              "product_decision":{"decision_id":"DEC-IGPG18","proposed_by":proposed_by,"source_refs":[
                {"authority":"AUTHORITATIVE","current":True,"source_ref":"fixture://pg18"}]}}}
        manifest={"read_only":True,"no_write":True,"no_promotion":True,
          "router_profile_handoff":{"router_authorization_receipt":{"profile_execution_allowed":True}},
          "screen_selection_result":{"selected_screen_code":"LF-PG18-SCREEN"}}
        base=f"""INSERT INTO public.lf_operation_execution(
        execution_id,operation_code,target_type,target_code,manifest,request_sha256,
        idempotency_key,created_by_execution_id)
        VALUES({quote(parent)},'EJECUCION_PERFIL_LF','PERFIL',
        'PERFIL-PRODUCT-DIRECTOR-LF',{jq(manifest)},{quote(request)},
        {quote('ig-pg18-parent:'+parent)},{quote(parent)});"""
        rows=[
          ("input_validate",40,{"status":"READY"}),
          ("execute_profile",60,{"profile_output":data}),
          ("output_validate",65,{"output_contract_result":"PASS"}),
          ("semantic_judge",70,{"semantic_judge_result":{"verdict":"PASS_INDEPENDENT_SEMANTIC"},"blocking_codes":[]})
        ]
        for sid,order,evidence in rows:
            base+=f"""INSERT INTO public.lf_operation_execution_steps(
             execution_id,step_order,step_id,status,evidence_payload,created_by_execution_id)
             VALUES({quote(parent)},{order},{quote(sid)},'STEP_PASS_WITH_EVIDENCE',{jq(evidence)},{quote(parent)});"""
        cls.sql(base)

    @classmethod
    def proposal_sha(cls,parent):
        return cls.sql("""SELECT encode(extensions.digest(convert_to(
          (evidence_payload#>'{profile_output,deliverable_created,governed_rule_patch}')::text,
          'UTF8'),'sha256'),'hex')
          FROM public.lf_operation_execution_steps
          WHERE execution_id="""+quote(parent)+""" AND step_id='execute_profile';""")

    @classmethod
    def rule_record(cls,parent,rule=RULE,verdict="APROBAR",**override):
        stamp=datetime.now(timezone.utc).replace(microsecond=0).isoformat()
        sha=cls.proposal_sha(parent)
        data={"codigo_regla":rule,"propuesta_sha256":sha,"veredicto":verdict,
          "decisor":"Cristhian Luján","fecha":stamp,
          "frase_literal":f"{verdict} regla {rule}; decisión documental temporal."}
        data.update(override)
        return data

    @classmethod
    def owner_decide(cls,parent,preimage,verdict="APROBAR",rule=RULE,record=None,expect_fail=None):
        payload=record if record is not None else cls.rule_record(parent,rule,verdict)
        return cls.sql(f"""BEGIN;
         SET LOCAL ROLE service_role;
         SELECT public.lf_ig_rule_owner_decide_v2(
          {quote(parent)},{quote(rule)},{quote(preimage)},{jq(payload)})::text;
         COMMIT;""",expect_fail=expect_fail)

    @classmethod
    def asset_record(cls,asset,preimage,**override):
        data={"codigo_activo":asset,"preimagen_sha256":preimage,"veredicto":"APROBAR",
          "decisor":"Cristhian Luján",
          "fecha":datetime.now(timezone.utc).replace(microsecond=0).isoformat(),
          "frase_literal":f"APROBAR backfill de owner para {asset} en base temporal."}
        data.update(override)
        return data

    @classmethod
    def invoke(cls,parent,skill,patch,preimage,owner_decision):
        inp={"regla_codigo":RULE,"analysis_snapshot_sha256":preimage,"decision_id":"DEC-IGPG18",
          "candidate_patch":patch,"owner_decision_id":owner_decision}
        return json.loads(cls.sql(f"SELECT public.lf_skill_invoke_v1({quote(skill)},{quote(parent)},{jq(inp)})::text;"))

    def test_router_scope_positive_negative_receipt_pg18(self):
        # The ACT-0001 scope whitelist is governed DB policy; the caller supplies
        # ONLY a canonical run ID, not "positive" or "negative" prose/JSON.
        run="EXEC-DB-TRAIN-PR3803-SCOPE-PG18"
        code="20261113030000_lf_ig_rule_lifecycle_writer_v2"
        path="supabase/migrations/"+code+".sql"
        repo="cristhianlujan/claude-persona-lf-patch"
        manifest={
          "producer":"lf-migration-merge-train",
          "head_sha":"e"*40,
          "train_run_id":"43370424814",
          "pr":"3803",
          "router_authority_receipt":{
            "schema_version":"LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1",
            "router":"ACT-0001","operation_code":"ACTUALIZACION_DB_LF",
            "action_code":"UPDATE","target_repo":repo,
            "target_code":code,"target_path":path,
            "route_eligibility_only":True,"scope_attested":False}}
        self.sql(f"""INSERT INTO public.lf_operation_execution(
            execution_id,operation_code,target_type,target_code,target_repo,
            target_path,status,request_sha256,manifest,idempotency_key,
            created_by_execution_id)
          VALUES({quote(run)},'ACTUALIZACION_DB_LF','MIGRATION',{quote(code)},
          {quote(repo)},{quote(path)},'IN_PROGRESS',{quote('f'*64)},
          {jq(manifest)},{quote('scope-pg18-'+run)},{quote(run)});""")
        self.sql(f"""BEGIN; SET LOCAL ROLE anon;
          SELECT public.lf_router_scope_bind_v1({quote(run)});
          ROLLBACK;""",expect_fail="permission denied")
        res=json.loads(self.sql(f"""BEGIN; SET LOCAL ROLE service_role;
          SELECT public.lf_router_scope_bind_v1({quote(run)})::text;
          COMMIT;""").splitlines()[-1])
        fail_assert(res["status"]=="SCOPE_ATTESTED_ROUTE_ONLY" and
          res["router"]=="ACT-0001" and
          res["scope_semantics_attested"] is True and
          res["effect_authority"] is False and
          res["downstream_execution_allowed"] is False,
          "ROUTER_SCOPE_ROUTING_EVIDENCE_INVALID")
        fail_assert(res["positive_scope"]==[
          {"table":"public.lf_activos","columns":["owner_name","updated_at",
             "updated_by_execution_id"],"business_field":"owner_name",
           "audit_columns":["updated_at","updated_by_execution_id"],
           "entrypoint":"public.lf_ig_asset_owner_apply_v2(uuid)"}],
          "SCOPE_NOT_MINIMAL_ALLOWED")
        forbidden=res["negative_scope"]["forbidden_columns"]
        total=self.sql("""SELECT count(*) FROM information_schema.columns
          WHERE table_schema='public' AND table_name='lf_activos';""")
        fail_assert(len(forbidden)==int(total)-3 and
          all(x not in forbidden for x in ("owner_name","updated_at","updated_by_execution_id")),
          "ROUTER_NEGATIVE_SCOPE_NOT_EXHAUSTIVE")
        row=json.loads(self.sql("""SELECT receipt::text FROM
          public.lf_router_scope_receipt_v1 WHERE execution_id="""+quote(run)+";"))
        sha=self.sql("""SELECT encode(extensions.digest(convert_to(receipt::text,
          'UTF8'),'sha256'),'hex') FROM public.lf_router_scope_receipt_v1
          WHERE execution_id="""+quote(run)+";")
        fail_assert(row=={k:v for k,v in res.items() if k!="receipt_sha256"} and
          sha==res["receipt_sha256"],"ROUTER_PERSISTED_RECEIPT_SHA_MISMATCH")
        twice=json.loads(self.sql(f"""BEGIN; SET LOCAL ROLE service_role;
          SELECT public.lf_router_scope_bind_v1({quote(run)})::text;
          COMMIT;""").splitlines()[-1])
        fail_assert(twice==res and
          self.sql("SELECT count(*) FROM public.lf_router_scope_receipt_v1 WHERE execution_id="+quote(run)+";")=="1",
          "ROUTER_SCOPE_REPLAY_NOT_IDEMPOTENT")
        # Negative tests operate in rolls back transaction: no catalog effect.
        self.sql(f"""BEGIN;
          UPDATE public.lf_router_scope_policy_v1 SET policy_sha256={quote('0'*64)}
          WHERE scope_code='LF_ACTIVOS_OWNER_NAME_WRITE_V1';
          SET LOCAL ROLE service_role;
          SELECT public.lf_router_scope_bind_v1({quote(run)});
          ROLLBACK;""",expect_fail="LF_SCOPE_POLICY_SHA_MISMATCH")
        self.sql(f"""BEGIN;
          UPDATE public.lf_operation_execution
          SET manifest=jsonb_set(manifest,'{{head_sha}}','"{"0"*40}"'::jsonb)
          WHERE execution_id={quote(run)};
          SET LOCAL ROLE service_role;
          SELECT public.lf_router_scope_bind_v1({quote(run)});
          ROLLBACK;""",expect_fail="LF_SCOPE_STORED_RECEIPT_DRIFT")
        self.sql(f"""BEGIN;
          UPDATE public.lf_operation_execution
          SET status='COMPLETED' WHERE execution_id={quote(run)};
          SET LOCAL ROLE service_role;
          SELECT public.lf_router_scope_bind_v1({quote(run)});
          ROLLBACK;""",expect_fail="LF_SCOPE_TRAIN_EXECUTION_NOT_BOUND")
        fake={**manifest}
        fake["router_authority_receipt"]={
          **manifest["router_authority_receipt"],"target_repo":"user-declared-other"}
        alt=run+"-SPOOF"
        self.sql(f"""INSERT INTO public.lf_operation_execution(
          execution_id,operation_code,target_type,target_code,target_repo,
          target_path,status,request_sha256,manifest,idempotency_key,
          created_by_execution_id)
          VALUES({quote(alt)},'ACTUALIZACION_DB_LF','MIGRATION',{quote(code)},
          {quote(repo)},{quote(path)},'IN_PROGRESS',{quote('f'*64)},
          {jq(fake)},{quote('scope-spoof-'+run)},{quote(alt)});""")
        self.sql(f"""BEGIN; SET LOCAL ROLE service_role;
          SELECT public.lf_router_scope_bind_v1({quote(alt)});
          ROLLBACK;""",expect_fail="LF_SCOPE_ROUTER_ORIGIN_NOT_GOVERNED")
        fail_assert(self.sql("SELECT count(*) FROM public.lf_router_scope_receipt_v1 WHERE execution_id="+quote(run)+";")=="1",
          "ROUTER_NEGATIVES_CREATED_RECEIPT")
        print("PASS_PG18_ACT0001_POSITIVE_NEGATIVE_SERVER_SCOPE_RECEIPT_SHA_READBACK",flush=True)
        print("PASS_PG18_ACT0001_NO_CHAT_SCOPE_AND_5_FAIL_CLOSED_NEGATIVES",flush=True)

    def test_g15_motor_contract_and_full_run_gate(self):
        # Test the current forward contract against an actual PG18 row, not a planner.
        before=self.sql("""SELECT old_row->>'contract_sha'
          FROM public.lf_ig_contract_preimage_v3
          WHERE operation_code='EJECUCION_INPUT_GOVERNANCE_LF';""")
        fail_assert(before=="783103f2196c1e49d1460bee239d41b74235be97f3b114ab27366f7c436afbb9",
                    "IG_CONTRACT_PREIMAGE_NOT_CAPTURED")
        after=self.sql("""SELECT contract_sha FROM public.lf_operation_contracts
          WHERE operation_code='EJECUCION_INPUT_GOVERNANCE_LF';""")
        fail_assert(after!=before and len(after)==64,"IG_CONTRACT_NOT_CHANGED")
        forbidden=self.sql("""SELECT blocked ? 'production_promotion'
          FROM public.lf_operation_contracts
          WHERE operation_code='EJECUCION_INPUT_GOVERNANCE_LF';""")
        fail_assert(forbidden=="t","IG_PRODUCTION_PROMOTION_UNBLOCKED")
        empty=json.loads(self.sql("""SELECT public.lf_ig_g15_motor_temporary_v1('{}'::jsonb)::text;"""))
        fail_assert(empty["status"]=="NO_GO_MOTOR" and
                    empty["blocking_code"]=="G15_MOTOR_7_OF_7_NOT_EVIDENCED",
                    "G15_EMPTY_EVIDENCE_DID_NOT_FAIL_CLOSED")
        expected=["B02_RUN_SCOPE","B03_RUN_EFFECTS","B06_OWNER","B07_SCHEMA",
                  "B08_IDENTITY","B09_E2E","B12_LEGACY"]
        full={k:{"status":"VERIFIED","sha256":"a"*64,"evidence_ref":"fixture://PG18"}
              for k in expected}
        six={k:v for k,v in full.items() if k!="B12_LEGACY"}
        insufficient=json.loads(self.sql("SELECT public.lf_ig_g15_motor_temporary_v1("+jq(six)+")::text;"))
        fail_assert("B12_LEGACY" in insufficient["missing_or_unverified"],
                    "G15_6_OF_7_FAIL_OPEN")
        complete=json.loads(self.sql("SELECT public.lf_ig_g15_motor_temporary_v1("+jq(full)+")::text;"))
        fail_assert(complete["status"]=="NO_GO_MOTOR" and
                    complete["blocking_code"]=="G15_MOTOR_CRYPTOGRAPHIC_SIGNATURES_NOT_VERIFIED",
                    "G15_UNSIGNED_7_OF_7_WENT_GO")
        self.sql("""BEGIN; SET LOCAL ROLE anon;
          SELECT public.lf_ig_g15_motor_temporary_v1('{}'::jsonb);
          ROLLBACK;""",expect_fail="permission denied")
        # Cannot close with a fake receipt or non-installed canonical Step80.
        decision={"codigo_regla":RULE,"propuesta_sha256":"a"*64,
          "veredicto":"APROBAR","decisor":"Cristhian Luján",
          "fecha":"2026-11-13T00:00:00Z","frase_literal":"Aprobar regla de prueba."}
        self.sql(f"""BEGIN; SET LOCAL ROLE service_role;
          SELECT public.lf_ig_rule_cycle_once_v3(
          {quote('EXEC-PROFILE-GATE2-IGPG18MISSING009')},{quote(RULE)},
          {quote('b'*64)},{jq(decision)},'pg18://step80');
          ROLLBACK;""",expect_fail="LF_IG_ONCE_PARENT_NOT_ADMITTED")
        fail_assert(self.sql("SELECT count(*) FROM public.lf_ig_owner_decision_v2;")=="0",
                    "ONE_SHOT_NEGATIVE_CREATED_DECISION")
        print("PASS_PG18_G15_MOTOR_7_BLOCKERS_FAIL_CLOSED_IG_CONTRACT_HASHED",flush=True)
        print("PASS_PG18_SINGLE_ENTRYPOINT_REFUSES_NONCANONICAL_STEP80",flush=True)

        # A synthetic 10/11 source in this isolated DB is NOT native provenance.
        # One-shot must refuse even a complete-looking parent/Judge, and the
        # atomic transaction must leave the rule and owner decision untouched.
        candidate_code="LF-IG-PG18-G15-SINGLE"
        chain_parent="EXEC-PROFILE-GATE2-IGPG18CHAIN010"
        chain_patch={"rule_code":candidate_code,"change_kind":"CREATE",
                     "changes":{"categoria":"TEST","titulo":"Do not write",
                       "descripcion":"No real native provider receipt",
                       "es_transversal":False}}
        self.parent(chain_parent,chain_patch)
        native_manifest={"executor_mode":"GPT_NATIVE",
          "executor_provider":"OPENAI_CHATGPT_NATIVE"}
        self.sql("UPDATE public.lf_operation_execution SET manifest=manifest||"+
          jq(native_manifest)+" WHERE execution_id="+quote(chain_parent)+";")
        preceding=["init_execution","router","profile_resolve",
                   "profile_source_read","context_admission","research_baseline_freeze"]
        for i,step in enumerate(preceding):
            self.sql(f"""INSERT INTO public.lf_operation_execution_steps(
              execution_id,step_order,step_id,status,evidence_payload,
              created_by_execution_id)
              VALUES({quote(chain_parent)},{i+1},{quote(step)},
              'STEP_PASS_WITH_EVIDENCE','{{"pg18_fixture_only":true}}'::jsonb,
              {quote(chain_parent)});""")
        sha_absent=self.sql("SELECT encode(extensions.digest(convert_to("+
          quote("LF_RULE_ABSENT:"+candidate_code)+",'UTF8'),'sha256'),'hex');")
        chain_record=self.rule_record(chain_parent,rule=candidate_code)
        self.sql(f"""BEGIN; SET LOCAL ROLE service_role;
          SELECT public.lf_ig_rule_cycle_once_v3(
          {quote(chain_parent)},{quote(candidate_code)},{quote(sha_absent)},
          {jq(chain_record)},'pg18://real-bridge-but-no-real-provider');
          ROLLBACK;""",
          expect_fail="LF_IG_ONCE_VERIFIED_NATIVE_PROVIDER_BINDING_REQUIRED")
        fail_assert(self.sql("SELECT count(*) FROM lf_ops.reglas WHERE codigo="+quote(candidate_code)+";")=="0",
          "MISSING_PROVIDER_WROTE_RULE")
        fail_assert(self.sql("SELECT count(*) FROM public.lf_ig_owner_decision_v2 WHERE parent_execution_id="+quote(chain_parent)+";")=="0",
          "MISSING_PROVIDER_CREATED_APPROVAL")
        parent_status=self.sql("SELECT status FROM public.lf_operation_execution WHERE execution_id="+quote(chain_parent)+";")
        terminal_rows=self.sql("SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id="+quote(chain_parent)+" AND step_id='report_output';")
        fail_assert(parent_status=="IN_PROGRESS" and terminal_rows=="0",
                    "MISSING_PROVIDER_CREATED_FALSE_TERMINAL_PASS")
        print("PASS_PG18_ONE_SHOT_WITH_10_FIXTURE_STEPS_STILL_REJECTS_UNSIGNED_STEP70",flush=True)


    def test_integrated_create_vigente_asset(self):
        # Temporary owner declaration is seeded by the migration, without Auth.
        self.assertEqual(self.sql("""SELECT count(*) FROM public.lf_ig_project_owner_v2
          WHERE project_code='LF' AND owner_name='Cristhian Luján'
          AND status='TEMP_DOCUMENTARY_ACTIVE';"""),"1")
        self.assertEqual(self.sql("""SELECT count(*) FROM public.lf_ig_project_owner_v2
          WHERE project_code='SALY';"""),"0")
        self.sql("""INSERT INTO lf_ops.pantallas(id,codigo,nombre,estado)
          VALUES(999991,'LF-PG18-SCREEN','PG18 isolated screen','ACTIVA');""")
        patch={"rule_code":RULE,"change_kind":"CREATE","changes":{
          "categoria":"TEST","titulo":"Regla PG18 creada","descripcion":"Alta governada prueba PostgreSQL 18",
          "razon":"Prueba PG18 integrada","es_transversal":False,"valor_config":{},"origen":"PG18_ONLY"}}
        pre=self.sql("SELECT encode(extensions.digest(convert_to('LF_RULE_ABSENT:'||"+quote(RULE)+",'UTF8'),'sha256'),'hex');")
        self.parent(PARENT,patch)
        # Self-approval is rejected using ORIGINAL profile RAW proposer, not
        # a caller-supplied proposer field in the decision JSON.
        self_parent="EXEC-PROFILE-GATE2-IGPG18SELF0006"
        self.parent(self_parent,patch,proposed_by="Cristhian Luján")
        self.owner_decide(self_parent,pre,
          expect_fail="LF_IG_OWNER_SELF_APPROVAL_FORBIDDEN")
        missing_parent="EXEC-PROFILE-GATE2-IGPG18NOPROP007"
        self.parent(missing_parent,patch,proposed_by="")
        self.owner_decide(missing_parent,pre,
          expect_fail="LF_IG_OWNER_SELF_APPROVAL_FORBIDDEN")
        no_date=self.rule_record(PARENT)
        del no_date["fecha"]
        self.owner_decide(PARENT,pre,record=no_date,
          expect_fail="LF_IG_OWNER_DECISION_RECORD_REQUIRED")
        self.sql(f"""BEGIN; SET LOCAL ROLE authenticated;
           SELECT public.lf_ig_rule_owner_decide_v2(
             {quote(PARENT)},{quote(RULE)},{quote(pre)},{jq(self.rule_record(PARENT))});
           ROLLBACK;""",expect_fail="permission denied for function")
        print("PASS_PG18_NO_SELF_APPROVAL_AND_NO_UNAUTHORIZED_CALL",flush=True)
        # A fake receipt must not create a candidate or invoke the official writer.
        fake=self.invoke(PARENT,"RULE_CREATE_APPLY",patch,pre,
                         "00000000-0000-4000-8000-000000000999")
        fail_assert(fake["status"]=="BLOCKED","FAKE_APPROVAL_CREATED_CHILD "+str(fake))
        fail_assert(self.sql("SELECT count(*) FROM lf_ops.reglas WHERE codigo="+quote(RULE)+";")=="0",
                    "FAKE_APPROVAL_WROTE_RULE")
        # Record missing; false identity, wrong proposal SHA, absent phrase.
        self.owner_decide(PARENT,pre,record={},
          expect_fail="LF_IG_OWNER_DECISION_RECORD_REQUIRED")
        self.owner_decide(PARENT,pre,
          record=self.rule_record(PARENT,propuesta_sha256="0"*64),
          expect_fail="LF_IG_OWNER_PROPOSAL_SHA256_MISMATCH")
        self.owner_decide(PARENT,pre,
          record=self.rule_record(PARENT,decisor="OTRO DECISOR"),
          expect_fail="LF_IG_OWNER_DECISION_INPUT_INVALID")
        self.owner_decide(PARENT,pre,
          record=self.rule_record(PARENT,frase_literal=""),
          expect_fail="LF_IG_OWNER_DECISION_INPUT_INVALID")
        self.owner_decide(PARENT,"0"*64,
          expect_fail="LF_IG_OWNER_SOURCE_PREIMAGE_DRIFT")
        fail_assert(self.sql("SELECT count(*) FROM public.lf_ig_owner_decision_v2 WHERE rule_code="+quote(RULE)+";")=="0",
          "NEGATIVES_PERSISTED_OWNER_APPROVAL")
        d=json.loads(self.owner_decide(PARENT,pre).splitlines()[-1])
        fail_assert(d["status"]=="APPROVED_AND_VIGENTE_VERIFIED" and d.get("child_execution_id"),
                    "OWNER_AUTO_CREATE_PROMOTE_FAILED "+str(d))
        approval=self.sql("SELECT decision_record::text FROM public.lf_ig_owner_decision_v2 WHERE decision_id="+quote(d["decision_id"])+"::uuid;")
        fail_assert(json.loads(approval)==d["decision_record"],"OWNER_DECISION_LITERAL_READBACK_MISMATCH")
        sha=self.sql("SELECT decision_record_sha256 FROM public.lf_ig_owner_decision_v2 WHERE decision_id="+quote(d["decision_id"])+"::uuid;")
        fail_assert(sha==d["decision_record_sha256"] and len(sha)==64,"OWNER_DECISION_SHA_READBACK_MISMATCH")
        # The official vinculation would have run independently. For PG18
        # bind the synthetic rule to the synthetic screen before testing replay.
        self.sql(f"INSERT INTO lf_ops.reglas_pantallas(regla_id,pantalla_id) SELECT id,999991 FROM lf_ops.reglas WHERE codigo={quote(RULE)};")
        # Negative replay after promotion: exact old preimage cannot be reused.
        self.owner_decide(PARENT,pre,expect_fail="LF_IG_OWNER_SOURCE_PREIMAGE_DRIFT")
        cid=d["child_execution_id"]
        row=self.sql(f"""SELECT estado||'|'||pendiente_decision::text FROM lf_ops.reglas WHERE codigo={quote(RULE)};""")
        fail_assert(row=="VIGENTE|false","AUTO_CHAIN_NOT_VIGENTE "+row)
        cnt=self.sql("SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id="+quote(cid)+" AND status='PASS_CLEAN';")
        fail_assert(cnt=="7","CREATE_NOT_7_STEPS "+cnt)
        replay=self.invoke(PARENT,"RULE_CREATE_APPLY",patch,pre,d["decision_id"])
        fail_assert(replay.get("replay")==True,"CREATE_REPLAY_NOT_IDEMPOTENT "+str(replay))
        final=json.loads(self.sql(f"SELECT public.lf_ig_rule_finalize_v2({quote(cid)})::text;"))
        fail_assert(final["status"]=="VIGENTE_VERIFIED","CREATE_PROMOTION_FAIL "+str(final))
        row=self.sql(f"SELECT estado||'|'||pendiente_decision::text FROM lf_ops.reglas WHERE codigo={quote(RULE)};")
        fail_assert(row=="VIGENTE|false","CREATE_NOT_VIGENTE "+row)
        promoc=self.sql("SELECT count(*) FROM public.lf_rule_promotion_v1 WHERE status='APPLIED' AND rule_code="+quote(RULE)+";")
        fail_assert(promoc=="1","PROMOTION_RECEIPT_MISSING")
        decider=self.sql("SELECT decided_by FROM public.lf_rule_promotion_v1 WHERE status='APPLIED' AND rule_code="+quote(RULE)+";")
        fail_assert(decider=="Cristhian Luján","PROMOTION_LITERAL_DECISOR_MISMATCH")
        pre2=self.sql(f"SELECT public.lf_asset_snapshot_sha_v1('REGLA',{quote(RULE)});")
        patch2={"rule_code":RULE,"change_kind":"DOCUMENTARY_ONLY",
          "changes":{"descripcion":"Corrección aprobada y validada PG18."}}
        self.parent(PARENT2,patch2)
        d2=json.loads(self.owner_decide(PARENT2,pre2).splitlines()[-1])
        fail_assert(d2.get("status")=="APPROVED_AND_VIGENTE_VERIFIED" and
                    d2.get("child_execution_id"),"VIGENTE_OWNER_AUTO_CHAIN_FAIL "+str(d2))
        staged=self.sql("SELECT count(*) FROM public.lf_ig_rule_change_v2 WHERE child_execution_id="+
                         quote(d2['child_execution_id'])+" AND kind='CORRECT_VIGENTE' AND state='VIGENTE_VERIFIED';")
        fail_assert(staged=="1","VIGENTE_STAGE_OR_FINALIZE_NOT_RECORDED")
        fin=json.loads(self.sql(f"SELECT public.lf_ig_rule_finalize_v2({quote(d2['child_execution_id'])})::text;"))
        fail_assert(fin["status"]=="VIGENTE_VERIFIED" and fin.get("replay")==True,
                    "VIGENTE_FINALIZE_REPLAY_FAIL "+str(fin))
        desc=self.sql(f"SELECT descripcion FROM lf_ops.reglas WHERE codigo={quote(RULE)};")
        fail_assert(desc=="Corrección aprobada y validada PG18.","VIGENTE_PATCH_NOT_APPLIED")
        n_promos=self.sql("SELECT count(*) FROM public.lf_rule_promotion_v1 WHERE rule_code="+quote(RULE)+" AND status='APPLIED';")
        fail_assert(n_promos=="1","VIGENTE_CORRECTION_FORGED_PROMOTION_RECEIPT")
        # Functional security mutation is intentionally fail-closed without an
        # independently authenticated impact/QA receipt. PostgreSQL must roll
        # back the owner decision, child and mutable rule atomically.
        parent3="EXEC-PROFILE-GATE2-IGPG18FUNCT0003"
        sha_before=self.sql(f"SELECT public.lf_asset_snapshot_sha_v1('REGLA',{quote(RULE)});")
        badpatch={"rule_code":RULE,"change_kind":"FUNCTIONAL",
                  "changes":{"valor_config":{"deny_by_default":False}}}
        self.parent(parent3,badpatch)
        self.owner_decide(parent3,sha_before,
          expect_fail="LF_IG_VIGENTE_FUNCTIONAL_IMPACT_RECEIPT_MISSING")
        sha_after=self.sql(f"SELECT public.lf_asset_snapshot_sha_v1('REGLA',{quote(RULE)});")
        fail_assert(sha_after==sha_before,"FUNCTIONAL_NEGATIVE_MUTATED_ACTIVE_RULE")
        pending=self.sql("SELECT count(*) FROM public.lf_ig_owner_decision_v2 WHERE parent_execution_id="+quote(parent3)+";")
        fail_assert(pending=="0","FAILED_FUNCTIONAL_APPROVAL_PERSISTED")
        # Existing CANDIDATO regression: V2 invokes the original candidate-only
        # official writer (does not silently replace legacy semantics).
        cand="LF-IG-PG18-TEST-CANDIDATE"
        candparent="EXEC-PROFILE-GATE2-IGPG18CAND0004"
        self.sql(f"""INSERT INTO lf_ops.reglas(
            codigo,categoria,titulo,descripcion,estado,pendiente_decision,es_transversal,
            created_by) VALUES({quote(cand)},'TEST','Candidata PG18',
            'Regla candidata antes de modificar','CANDIDATO',true,false,
            {quote(candparent)});
          INSERT INTO lf_ops.reglas_pantallas(regla_id,pantalla_id)
            SELECT id,999991 FROM lf_ops.reglas WHERE codigo={quote(cand)};""")
        candsha=self.sql("SELECT public.lf_asset_snapshot_sha_v1('REGLA',"+quote(cand)+");")
        candpatch={"rule_code":cand,"change_kind":"DOCUMENTARY_ONLY",
          "changes":{"descripcion":"Candidata corregida por escritor oficial PG18."}}
        self.parent(candparent,candpatch)
        cand_result=json.loads(self.owner_decide(candparent,candsha,rule=cand).splitlines()[-1])
        fail_assert(cand_result.get("status")=="APPROVED_AND_VIGENTE_VERIFIED",
                    "CANDIDATO_LEGACY_WRITER_REGRESSION "+str(cand_result))
        candrow=self.sql(f"SELECT estado||'|'||descripcion FROM lf_ops.reglas WHERE codigo={quote(cand)};")
        fail_assert(candrow=="VIGENTE|Candidata corregida por escritor oficial PG18.",
                    "CANDIDATO_WRITER_POSTSTATE_FAILED "+candrow)
        candpromo=self.sql("SELECT count(*) FROM public.lf_rule_promotion_v1 WHERE rule_code="+quote(cand)+" AND status='APPLIED';")
        fail_assert(candpromo=="1","CANDIDATO_PROMOTION_NOT_APPLIED")
        print("PASS_PG18_CANDIDATO_EXISTING_WRITER_REGRESSION",flush=True)
        # Rejection is recorded as a human decision but never starts a child.
        reject_code="LF-IG-PG18-TEST-REJECT"
        reject_parent="EXEC-PROFILE-GATE2-IGPG18REJECT005"
        reject_patch={"rule_code":reject_code,"change_kind":"CREATE",
          "changes":{"categoria":"TEST","titulo":"Rechazo PG18",
            "descripcion":"Regla rechazada sin escritura PG18",
            "es_transversal":False}}
        reject_sha=self.sql("SELECT encode(extensions.digest(convert_to('LF_RULE_ABSENT:'||"+
            quote(reject_code)+",'UTF8'),'sha256'),'hex');")
        self.parent(reject_parent,reject_patch)
        denied=json.loads(self.owner_decide(reject_parent,reject_sha,verdict="RECHAZAR",rule=reject_code).splitlines()[-1])
        fail_assert(denied.get("status")=="RECHAZADO" and denied.get("write_performed") is False,
                    "OWNER_REJECT_WRITE_FLOW_WRONG "+str(denied))
        fail_assert(self.sql("SELECT count(*) FROM lf_ops.reglas WHERE codigo="+quote(reject_code)+";")=="0",
                    "REJECT_CREATED_RULE")
        print("PASS_PG18_OWNER_REJECT_NO_CHILD_NO_RULE",flush=True)
        print("PASS_PG18_FUNCTIONAL_CHANGE_ROLLBACK_AND_NO_FALSE_PROMOTION",flush=True)
        print("PASS_PG18_SQL_RULE_CREATE_PROMOTE_VIGENTE_CORRECT",flush=True)

        # Isolated scoped owner writer: real SQL, synthetic Migration Train OIDC
        # fixture, NOT an actual GitHub OIDC signature or Supabase deployment.
        train="EXEC-IG-PG18-TRAIN-0001"
        asset="LF-IG-PG18-ACTIVO"
        train_code="20261113030000_lf_ig_rule_lifecycle_writer_v2"
        train_repo="cristhianlujan/claude-persona-lf-patch"
        train_path="supabase/migrations/"+train_code+".sql"
        train_manifest={
          "proposer_actor":"LF_IG_ASSET_BACKFILL_PLANNER",
          "producer":"lf-migration-merge-train",
          "head_sha":"e"*40,"train_run_id":"43370424814","pr":"3803",
          "router_authority_receipt":{
            "schema_version":"LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1",
            "router":"ACT-0001","operation_code":"ACTUALIZACION_DB_LF",
            "action_code":"UPDATE","target_repo":train_repo,
            "target_code":train_code,"target_path":train_path,
            "route_eligibility_only":True,"scope_attested":False}}
        self.sql(f"""INSERT INTO public.lf_operation_execution(
            execution_id,operation_code,target_type,target_code,target_repo,
            target_path,request_sha256,idempotency_key,created_by_execution_id,
            manifest)
          VALUES({quote(train)},'ACTUALIZACION_DB_LF','MIGRATION',
            {quote(train_code)},{quote(train_repo)},{quote(train_path)},
            {quote('c'*64)},{quote('ig-pg18-train:'+train)},{quote(train)},
            {jq(train_manifest)});
          INSERT INTO public.lf_operation_execution_steps(
            execution_id,step_order,step_id,status,evidence_payload,created_by_execution_id)
          VALUES({quote(train)},10,'preflight','PASS_CLEAN',
            '{{"source":"PG18_SANDBOX_ONLY"}}'::jsonb,{quote(train)});
          INSERT INTO public.lf_activos(
            id,codigo_activo,nombre_canonico,tipo_activo,estado_documental,estado_operativo,
            owner_name,source_spreadsheet_id,source_spreadsheet_title,source_sheet_name,
            source_row_number,migration_batch_id,created_by_execution_id)
          VALUES(999999,{quote(asset)},'PG18 test asset','CAPABILITY','CANDIDATO',
            'READ_ONLY','OLD_OWNER','PG18_ONLY','PG18_ONLY','PG18_ONLY',1,
            '00000000-0000-4000-8000-000000000991'::uuid,{quote(train)});""")
        assetsha=self.sql(f"""SELECT encode(extensions.digest(
            convert_to((to_jsonb(a)-'updated_at')::text,'UTF8'),'sha256'),'hex')
            FROM public.lf_activos a WHERE codigo_activo={quote(asset)};""")
        # Missing decision, non-matching row preimage and direct anon role.
        self.sql(f"""BEGIN; SET LOCAL ROLE service_role;
           SELECT public.lf_ig_asset_owner_approve_v2({quote(train)},{quote(asset)},
             {quote(assetsha)},'LF_OWNER_PG18','{{}}'::jsonb); ROLLBACK;""",
          expect_fail="LF_IG_ASSET_DECISION_RECORD_REQUIRED")
        bad=self.asset_record(asset,"0"*64)
        self.sql(f"""BEGIN; SET LOCAL ROLE service_role;
           SELECT public.lf_ig_asset_owner_approve_v2({quote(train)},{quote(asset)},
             {quote('0'*64)},'LF_OWNER_PG18',{jq(bad)}); ROLLBACK;""",
          expect_fail="LF_IG_ASSET_PREIMAGE_STALE")
        verified=self.asset_record(asset,assetsha)
        signed=self.sql(f"""BEGIN; SET LOCAL ROLE service_role;
           SELECT public.lf_ig_asset_owner_approve_v2({quote(train)},{quote(asset)},
             {quote(assetsha)},'LF_OWNER_PG18',{jq(verified)})::text; COMMIT;""")
        receipt=json.loads(signed.splitlines()[-1])
        fail_assert(receipt["status"]=="APPROVED" and
                    receipt["decision_record"]==verified and
                    receipt["decisor"]=="Cristhian Luján","ASSET_APPROVAL_MISSING")
        raw=self.sql("SELECT decision_record::text FROM public.lf_ig_asset_owner_receipt_v2 WHERE receipt_id="+
            quote(receipt["receipt_id"])+"::uuid;")
        fail_assert(json.loads(raw)==verified,"ASSET_DECISION_EVIDENCE_READBACK_FAILED")
        # Scope receipt issued by the official approval writer automatically.
        bound=json.loads(self.sql("""SELECT receipt::text
          FROM public.lf_router_scope_receipt_v1 WHERE execution_id="""+
          quote(train)+";"))
        fail_assert(bound["status"]=="SCOPE_ATTESTED_ROUTE_ONLY" and
          bound["effect_authority"] is False and
          bound["negative_scope"]["project_SALY"]=="DENY",
          "OWNER_WRITER_NOT_ROUTER_SCOPE_BOUND")
        # A tampered receipt can never authorize the official apply.
        self.sql(f"""BEGIN;
          UPDATE public.lf_router_scope_receipt_v1
          SET receipt_sha256={quote('f'*64)}
          WHERE execution_id={quote(train)};
          SET LOCAL ROLE service_role;
          SELECT public.lf_ig_asset_owner_apply_v2({quote(receipt['receipt_id'])}::uuid);
          ROLLBACK;""",expect_fail="LF_SCOPE_STORED_RECEIPT_DRIFT")
        # Direct anon invocation must fail; apply is service_role-only.
        self.sql(f"BEGIN; SET LOCAL ROLE anon; SELECT public.lf_ig_asset_owner_apply_v2({quote(receipt['receipt_id'])}::uuid); ROLLBACK;",
          expect_fail="permission denied")
        applied=json.loads(self.sql(f"""BEGIN; SET LOCAL ROLE service_role;
          SELECT public.lf_ig_asset_owner_apply_v2({quote(receipt['receipt_id'])}::uuid)::text; COMMIT;""").splitlines()[-1])
        fail_assert(applied["status"]=="APPLIED_VERIFIED" and applied["old_sha256"]!=applied["new_sha256"],
          "ASSET_READBACK_HASH_FAILED "+str(applied))
        owner=self.sql("SELECT owner_name FROM public.lf_activos WHERE codigo_activo="+quote(asset)+";")
        fail_assert(owner=="LF_OWNER_PG18","ASSET_OWNER_NOT_APPLIED")
        self.sql(f"BEGIN; SET LOCAL ROLE service_role; SELECT public.lf_ig_asset_owner_apply_v2({quote(receipt['receipt_id'])}::uuid); ROLLBACK;",
          expect_fail="LF_IG_ASSET_OWNER_RECEIPT_NOT_APPROVED")
        actualsha=self.sql(f"""SELECT encode(extensions.digest(
            convert_to((to_jsonb(a)-'updated_at')::text,'UTF8'),'sha256'),'hex')
            FROM public.lf_activos a WHERE codigo_activo={quote(asset)};""")
        fail_assert(actualsha==applied["new_sha256"],"ASSET_CANONICAL_HASH_READBACK_MISMATCH")
        print("PASS_PG18_SQL_ASSET_OWNER_DOCUMENTARY_DECISION_AND_READBACK",flush=True)


if __name__=="__main__":
    unittest.main()
