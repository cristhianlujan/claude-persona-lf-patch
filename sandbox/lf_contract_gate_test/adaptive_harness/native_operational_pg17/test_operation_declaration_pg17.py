"""Exact declaration migration on the existing disposable PG17 service.

The actual source SQL runs unmodified. This is a fixture-scoped qualification
of declaration, idempotence, provenance and denial, NOT a Train admission,
live policy/trigger integration, effect grant or live sandbox write.
"""
import hashlib
import json
import os
import re
import secrets
import subprocess
from pathlib import Path


def qualify(testcase):
    root = Path(__file__).resolve().parents[4]
    runtime = Path(__file__).resolve().parent
    candidates = list((root / "supabase/migrations").glob("*_lf_harness_sandbox_operation_v1.sql"))
    if not candidates:
        testcase.skipTest("declaration migration not present")
    testcase.assertEqual(len(candidates), 1)
    migration = candidates[0]
    candidate = json.loads((runtime.parent / "harness_sandbox_audit_contract_candidate.json").read_text(encoding="utf-8"))
    op = candidate["operation_code"]
    contract_code = candidate["contract_code"]
    # Use the already provisioned Actions PG17 service only.
    if not (os.environ.get("GITHUB_ACTIONS") == "true" and
            os.environ.get("PGHOST") == "127.0.0.1" and
            os.environ.get("PGDATABASE") == "lf_harness_lifecycle_sandbox"):
        testcase.skipTest("requires existing disposable Actions PG17 service")
    db = "lf_decl_" + secrets.token_hex(8)
    base = ["psql", "-X", "-Atq", "-h", "127.0.0.1", "-U", "postgres", "-v", "ON_ERROR_STOP=1"]
    def run(query=None, *, path=None, database=db, error=None):
        cmd = base + ["-d", database]
        if path is not None:
            cmd += ["-f", str(path)]
        result = subprocess.run(cmd, input=query, capture_output=True, text=True,
                                encoding="utf-8", cwd=root, timeout=45)
        if error is None:
            testcase.assertEqual(result.returncode, 0, result.stderr)
        else:
            testcase.assertNotEqual(result.returncode, 0, result.stdout)
            testcase.assertIn(error, result.stderr)
        return result.stdout.strip()
    def literal(value):
        return "'" + str(value).replace("'", "''") + "'"
    testcase.assertTrue(db.startswith("lf_decl_") and len(db) == 24)
    version = run("SELECT current_setting('server_version_num');", database="postgres")
    testcase.assertTrue(170000 <= int(version) <= 179999)
    run("CREATE DATABASE " + db + ";", database="postgres")
    try:
        # Reuse the exact existing schema projection for the four affected tables.
        schema = (runtime / "schema.sql").read_text(encoding="utf-8")
        names = ("lf_operation_registry", "lf_operation_contracts",
                 "lf_operation_execution", "lf_operation_execution_steps")
        definitions = []
        for name in names:
            matches = re.findall(r'CREATE TABLE "public"\."' + re.escape(name) + r'" \([\s\S]*?\n\);', schema)
            testcase.assertEqual(len(matches), 1, name)
            definitions.extend(matches)
        for line in schema.splitlines():
            if any(line.startswith('ALTER TABLE "public"."' + name + '" ADD CONSTRAINT ') for name in names):
                definitions.append(line)
            elif line.startswith("CREATE UNIQUE INDEX lf_operation_execution_idempotency_uq "):
                definitions.append(line)
        run("CREATE SCHEMA private; CREATE SCHEMA lf_ops;\n" + "\n".join(definitions))
        run("INSERT INTO public.lf_operation_registry(operation_code,version,status,source_repo,lifecycle_state_code) VALUES "
            "('ACTUALIZACION_DB_LF','fixture','SANDBOX_ACTIVE','fixture/repo','OP_CANDIDATE'),"
            "('VULNERABILITY_COVERAGE_REPAIR_LF','fixture','SANDBOX_ACTIVE','fixture/repo','OP_CANDIDATE');")
        run(path=runtime / "operation_declaration_fixture.sql")
        declared = json.dumps(candidate, ensure_ascii=False, separators=(",", ":"))
        sha = run("SELECT private.lf_sha256_jsonb_v1(" + literal(declared) + "::jsonb);")
        testcase.assertIn(sha, migration.read_text(encoding="utf-8"))
        cases = []
        def expect_empty():
            testcase.assertEqual(run("SELECT count(*) FROM public.lf_operation_registry WHERE operation_code=" + literal(op) + ";"), "0")
            testcase.assertEqual(run("SELECT count(*) FROM public.lf_operation_contracts WHERE operation_code=" + literal(op) + ";"), "0")
        expect_empty()
        run(path=migration, error="query returned no rows")
        expect_empty()
        cases.append("missing_train")
        pr = str(secrets.randbelow(900000) + 100000)
        run_id = str(secrets.randbelow(900000000) + 100000000)
        eid = "EXEC-DB-TRAIN-PR" + pr + "-" + migration.stem[:14] + "-R" + run_id
        manifest = json.dumps({"producer":"lf-migration-merge-train","pr":pr,"train_run_id":run_id})
        source_sha = hashlib.sha256(migration.read_bytes()).hexdigest()
        run("INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,"
            "status,manifest,idempotency_key,request_sha256,created_by_execution_id) VALUES (" + ",".join(
            [literal(eid),"'ACTUALIZACION_DB_LF'","'MIGRATION'",literal(migration.stem),"'fixture/repo'",
             literal("supabase/migrations/"+migration.name),"'IN_PROGRESS'",literal(manifest)+"::jsonb",
             literal("fixture:"+run_id),literal(source_sha),literal(eid)]) + ");")
        run(path=migration,error="query returned no rows")
        expect_empty()
        cases.append("missing_preflight")
        run("INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status) VALUES ("+
            literal(eid)+",1,'preflight','PASS_CLEAN'); INSERT INTO public.declaration_train_fixture VALUES ("+literal(eid)+",false);")
        run(path=migration,error="HARNESS_DB_MATERIALIZATION_TRAIN_AUTHORITY_REQUIRED")
        expect_empty()
        cases.append("invalid_train_authority")
        run("UPDATE public.declaration_train_fixture SET valid=true WHERE execution_id="+literal(eid)+";")
        run(path=migration)
        def snapshot():
            result = run("SELECT jsonb_build_object('registry_count',(SELECT count(*) FROM public.lf_operation_registry WHERE operation_code="+literal(op)+"),"
                         "'contract_count',(SELECT count(*) FROM public.lf_operation_contracts WHERE operation_code="+literal(op)+"),"
                         "'bootstrap_count',(SELECT count(*) FROM public.lf_operation_execution WHERE target_code="+literal(op)+"),"
                         "'registry_status',r.status,'lifecycle',r.lifecycle_state_code,'contract_status',c.status,'sha',c.contract_sha,"
                         "'allowed',c.allowed,'origin',b.created_by_execution_id,'bootstrap_operation',b.operation_code,"
                         "'bootstrap_status',b.status,'source_train',b.manifest->>'source_train_execution_id') "
                         "FROM public.lf_operation_registry r JOIN public.lf_operation_contracts c USING(operation_code) "
                         "JOIN public.lf_operation_execution b ON b.execution_id=r.created_by_execution_id WHERE r.operation_code="+literal(op)+" AND c.contract_code="+literal(contract_code)+";")
            return json.loads(result)
        first = snapshot()
        testcase.assertEqual((first["registry_count"],first["contract_count"],first["bootstrap_count"]),(1,1,1))
        testcase.assertEqual((first["registry_status"],first["contract_status"],first["lifecycle"]),("CANDIDATO_READ_ONLY","CANDIDATO_READ_ONLY","OP_CANDIDATE"))
        testcase.assertEqual(first["sha"],sha)
        testcase.assertEqual(first["allowed"],candidate["allowed"])
        testcase.assertIs(first["allowed"]["runtime_effect_enabled"],False)
        testcase.assertIs(first["allowed"]["production_allowed"],False)
        testcase.assertEqual((first["origin"],first["source_train"],first["bootstrap_operation"],first["bootstrap_status"]),
                             (eid,eid,"VULNERABILITY_COVERAGE_REPAIR_LF","IN_PROGRESS"))
        cases.append("exact_candidate_provenance")
        run(path=migration)
        testcase.assertEqual(snapshot(),first)
        cases.append("idempotent_replay")
        run("UPDATE public.lf_operation_registry SET created_by_execution_id="+literal(eid)+" WHERE operation_code="+literal(op)+";",
            error="LF_OPERATION_PROVENANCE_CREATED_SCOPE_MISMATCH")
        testcase.assertEqual(snapshot(),first)
        cases.append("foreign_provenance_rejected")
        run("UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{runtime_effect_enabled}','true') WHERE operation_code="+literal(op)+";")
        run(path=migration,error="HARNESS_SANDBOX_DECLARATION_DRIFT")
        testcase.assertIs(snapshot()["allowed"]["runtime_effect_enabled"],True)
        run("UPDATE public.lf_operation_contracts SET allowed="+literal(json.dumps(candidate["allowed"]))+"::jsonb WHERE operation_code="+literal(op)+";")
        testcase.assertEqual(snapshot(),first)
        cases.append("drift_denied_without_overwrite")
        run("INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,status) VALUES ("+
            literal(op)+","+literal(contract_code+"-fixture-duplicate")+",'fixture/duplicate','CANDIDATO_READ_ONLY');")
        run(path=migration,error="HARNESS_SANDBOX_DECLARATION_DRIFT")
        testcase.assertEqual(snapshot()["contract_count"],2)
        cases.append("duplicate_denied")
        print("LF_HARNESS_SANDBOX_DECLARATION_PG17_PASS fixture_only=true cases="+str(len(cases))+" "+",".join(cases))
        # Reuse the original declaration and actual reservation/registry guards.
        # New closure candidate uses only a controlled repair Train fixture.
        run("DELETE FROM public.lf_operation_contracts WHERE contract_code="+literal(contract_code+"-fixture-duplicate")+";")
        testcase.assertEqual(snapshot(),first)
        run("CREATE TABLE public.lf_operation_effect_guard(execution_id text NOT NULL, state text NOT NULL);")
        run(path=runtime/"bootstrap_reconciliation_candidate.sql")
        boot=run("SELECT created_by_execution_id FROM public.lf_operation_registry WHERE operation_code="+literal(op)+";")
        repair_pr=str(secrets.randbelow(900000)+100000)
        repair_run=str(secrets.randbelow(900000000)+100000000)
        repair_code=migration.stem[:14]+"_lf_governance_bootstrap_reconciliation_v1"
        repair="EXEC-DB-TRAIN-PR"+repair_pr+"-"+migration.stem[:14]+"-R"+repair_run
        repair_manifest=json.dumps({"producer":"lf-migration-merge-train","pr":repair_pr,"train_run_id":repair_run})
        run("INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,created_by_execution_id) VALUES ("+",".join(
            [literal(repair),"'ACTUALIZACION_DB_LF'","'MIGRATION'",literal(repair_code),"'fixture/repo'",
             literal("supabase/migrations/"+repair_code+".sql"),"'IN_PROGRESS'",literal(repair_manifest)+"::jsonb",literal(repair)])+");")
        run("INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status) VALUES ("+literal(repair)+",1,'preflight','PASS_CLEAN');"
            " INSERT INTO public.declaration_train_fixture VALUES ("+literal(repair)+",false);")
        def close(error=None, doc=declared):
            raw=run("SELECT private.lf_governed_bootstrap_reconcile_candidate_v1("+literal(boot)+","+literal(repair)+","+literal(doc)+"::jsonb);",error=error)
            return json.loads(raw) if error is None else None
        close(error="BOOTSTRAP_RECONCILIATION_AUTHORITY_REQUIRED")
        testcase.assertEqual(snapshot(),first)
        run("UPDATE public.declaration_train_fixture SET valid=true WHERE execution_id="+literal(repair)+";")
        close(error="BOOTSTRAP_SOURCE_TRAIN_UNPROVEN")
        testcase.assertEqual(snapshot(),first)
        closure={"pr":pr,"train_run_id":run_id,"ledger":{"version":migration.stem[:14],"name":migration.stem[15:]},"parity":"PASS","merge_sha":secrets.token_hex(20)}
        run("INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status) VALUES ("+literal(eid)+",2,'patch','PASS_CLEAN'),("+literal(eid)+",3,'verify','PASS_CLEAN');"
            " UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=now(),manifest=manifest||"+literal(json.dumps({"operation_closed":True,"closed_by":"lf_close_db_operation_execution_v1","closure_evidence":closure}))+"::jsonb WHERE execution_id="+literal(eid)+";")
        close(error="BOOTSTRAP_DECLARATION_INVALID",doc="{}")
        run("UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{runtime_effect_enabled}','true') WHERE contract_code="+literal(contract_code)+";")
        close(error="BOOTSTRAP_MATERIALIZATION_DRIFT")
        run("UPDATE public.lf_operation_contracts SET allowed="+literal(json.dumps(candidate["allowed"]))+"::jsonb WHERE contract_code="+literal(contract_code)+";")
        run("UPDATE public.lf_operation_execution SET lease_owner='fixture',lease_expires_at=now()+interval '1 minute',lease_fence=1 WHERE execution_id="+literal(boot)+";")
        close(error="BOOTSTRAP_HAS_OPERATIONAL_WORK")
        run("UPDATE public.lf_operation_execution SET lease_owner=NULL,lease_expires_at=NULL,lease_fence=0 WHERE execution_id="+literal(boot)+";")
        run("INSERT INTO public.lf_operation_effect_guard VALUES ("+literal(boot)+",'RESERVED');")
        close(error="BOOTSTRAP_HAS_OPERATIONAL_WORK")
        run("DELETE FROM public.lf_operation_effect_guard WHERE execution_id="+literal(boot)+";")
        proof=close()
        testcase.assertEqual(proof["result"],"BOOTSTRAP_DECLARATION_COMPLETED")
        testcase.assertFalse(proof["effect_authority"])
        testcase.assertFalse(proof["parent_completion_attested"])
        after=snapshot()
        testcase.assertEqual(after,dict(first,bootstrap_status="COMPLETED"))
        replay=close()
        testcase.assertEqual(replay["result"],"REPLAY_ALREADY_COMPLETED")
        testcase.assertEqual(proof["receipt_sha256"],replay["receipt_sha256"])
        testcase.assertEqual(run("SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id="+literal(boot)+";"),"0")
        print("LF_BOOTSTRAP_RECONCILIATION_CANDIDATE_PASS fixture_only=true cases=8 effect_authority=false")
        # Actual D03 stage registration migration, same governed declaration fixture.
        next_candidates=list((root/"supabase/migrations").glob("*_lf_harness_d03_readonly_stage_binding_v1.sql"))
        testcase.assertEqual(len(next_candidates),1)
        nxt=next_candidates[0]
        names2=("lf_operation_steps","lf_operation_step_contracts","lf_operation_judges","lf_operation_step_judge_bindings","lf_router_action_registry")
        definitions2=[]
        for name in names2:
            matches=re.findall(r'CREATE TABLE "public"\."'+re.escape(name)+r'" \([\s\S]*?\n\);',schema)
            testcase.assertEqual(len(matches),1,name)
            definitions2.extend(matches)
        for line in schema.splitlines():
            if any(line.startswith('ALTER TABLE "public"."' + name + '" ADD CONSTRAINT ') for name in names2):
                definitions2.append(line)
        run("\n".join(definitions2))
        for name in names2[:4]:
            run("CREATE TRIGGER d03_provenance_guard BEFORE INSERT OR UPDATE ON public."+name+
                " FOR EACH ROW EXECUTE FUNCTION public.fn_lf_operation_provenance_guard_v1();")
        run(path=runtime/"d03_stage_context_readback_fixture.sql")
        pr2=str(secrets.randbelow(900000)+100000)
        run2=str(secrets.randbelow(900000000)+100000000)
        tr2="EXEC-DB-TRAIN-PR"+pr2+"-"+nxt.stem[:14]+"-R"+run2
        m2=json.dumps({"producer":"lf-migration-merge-train","pr":pr2,"train_run_id":run2})
        run("INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,idempotency_key,request_sha256,created_by_execution_id) VALUES ("+",".join(
            [literal(tr2),"'ACTUALIZACION_DB_LF'","'MIGRATION'",literal(nxt.stem),"'fixture/repo'",literal("supabase/migrations/"+nxt.name),
             "'IN_PROGRESS'",literal(m2)+"::jsonb",literal("fixture:"+run2),literal(hashlib.sha256(nxt.read_bytes()).hexdigest()),literal(tr2)])+");")
        run("INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status) VALUES ("+
             literal(tr2)+",1,'preflight','PASS_CLEAN'); INSERT INTO public.declaration_train_fixture VALUES ("+literal(tr2)+",false);")
        run(path=nxt,error="D03_STAGE_TRAIN_AUTHORITY_REQUIRED")
        testcase.assertEqual(run("SELECT count(*) FROM public.lf_operation_steps WHERE operation_code="+literal(op)+";"),"0")
        run("UPDATE public.declaration_train_fixture SET valid=true WHERE execution_id="+literal(tr2)+";")
        run(path=nxt)
        proof2=json.loads(run("SELECT manifest->'stage_declaration_readback' FROM public.lf_operation_execution WHERE created_by_execution_id="+literal(tr2)+" AND target_code="+literal(op)+" AND status='COMPLETED';"))
        testcase.assertEqual(proof2["stage_output"]["state"],"PRESENT")
        testcase.assertEqual(proof2["normative_evaluation"],"PENDING_COMPETENT_CONSUMER")
        # The Harness declares the stage; the actual normative consumer evaluates it
        # in the provisioned integration fixture, not in the standalone declaration.
        mapped=json.loads(run("SELECT plataforma.nucleo_contexto_consumo_v1("+literal(json.dumps(proof2["stage_output"]))+"::jsonb,'NO_EFFECT');"))
        testcase.assertEqual(mapped["status"],"CONTEXT_MAPPED")
        testcase.assertFalse(mapped["effect_authority"])
        testcase.assertFalse(mapped["context_authority_verified"])
        norm=json.loads(run("SELECT plataforma.nucleo_aplicabilidad_grupos_v1(condicion,ficha->'aplicabilidad',"+literal(json.dumps(mapped["context"]))+"::jsonb) FROM plataforma.nucleo_regla_versiones WHERE regla='VERSIONED_CONTRACT_BOUNDARY' AND estado='PUBLICADA' AND vigente_hasta IS NULL;"))
        testcase.assertEqual(norm["reason"],"INTEGRATION_BINDING_PENDING")
        testcase.assertFalse(norm["effect_authority"])
        testcase.assertFalse(proof2["effect_authority"])
        testcase.assertFalse(proof2["runtime_activation"])
        testcase.assertEqual(run("SELECT count(*) FROM public.lf_operation_execution WHERE operation_code="+literal(op)+";"),"0")
        testcase.assertEqual(run("SELECT count(*) FROM public.lf_operation_step_judge_bindings WHERE operation_code="+literal(op)+" AND status='ACTIVE_ENFORCEMENT';"),"0")
        testcase.assertEqual(run("SELECT status FROM public.lf_operation_registry WHERE operation_code="+literal(op)+";"),"CANDIDATO_READ_ONLY")
        testcase.assertEqual(run("SELECT count(*) FROM public.lf_operation_contracts WHERE operation_code="+literal(op)+" AND status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO') AND allowed ? 'sandbox_construction';"),"0")
        run(path=nxt,error="D03_STAGE_DECLARATION_PREIMAGE_DRIFT")
        print("LF_D03_READONLY_STAGE_DECLARATION_PASS context=MAPPED normative=INTEGRATION_BINDING_PENDING effect_authority=false fixture_train=true")


    finally:
        run("DROP DATABASE " + db + ";", database="postgres")
