"""A1, exact production recorder and P4 transition on the existing isolated clone."""
import json
import runpy


def qualify(root, query, migration, occurrence=None):
    here = root / "sandbox/lf_contract_gate_test"
    campaign = (here / "nucleo_ci/d06_recorder_shadow_pg17.sql").read_text()
    p4_sql = (here / "adaptive_harness/native_operational_pg17/d06_live_validation_pg17.sql").read_text()
    common = runpy.run_path(str(here / "transversal_assets/validation_report/validation_report.py"))
    report = common["ValidationReport"](name="d06-recorder-shadow-pg17")

    def run_campaign(prelude=""):
        return json.loads(query("BEGIN;\n" + prelude + "\n" + campaign + "\nROLLBACK;").splitlines()[-1])

    baseline = run_campaign()
    query("""INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
     VALUES('EXEC-DB-TRAIN-PR1-'||left(:'code',14)||'-R1','ACTUALIZACION_DB_LF','MIGRATION',:'code',
      'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'code'||'.sql','IN_PROGRESS',
      '{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1","fixture_only":true}');""",code=migration.stem)
    count_before = query("SELECT count(*) FROM private.lf_execution_transition_receipts_v1;")
    query(migration.read_text())
    candidate = run_campaign()
    receipts = candidate["receipts"]
    report.check("legacy_outputs", baseline["outputs"] == candidate["outputs"] and
                 [v["outcome"] for v in candidate["outputs"]] ==
                 ["STEP_RECORDED","STEP_RECORDED","BLOCKED","STEP_RECORDED","BLOCKED","BLOCKED"],
                 "D06_A1_OUTPUT_DRIFT", {"action":"Compare exact baseline recorder outcomes."})
    report.check("legacy_rows", baseline["steps"] == candidate["steps"] and len(candidate["steps"]) == 2,
                 "D06_A1_LEDGER_DRIFT", {"action":"Compare all persisted fields except attempt timestamps."})
    report.check("receipt_each_attempt", not baseline["receipts"] and
                 [(v["step"],v["event"]) for v in receipts] ==
                 [("stage","ENTER"),("local","ENTER"),("local","RETRY")],
                 "D06_A1_RECEIPT_MISSING", {"action":"Inspect official transition receipt for each new attempt."})
    report.check("shadow_only", bool(receipts) and all(
        v["integrity"] and v["observed"]["mode"] == "SHADOW" and v["observed"]["applied"] is False
        and v["authority"] is False and v["occurrence"] is None and v["d07"] is None for v in receipts),
        "D06_A1_SHADOW_AUTHORITY", {"action":"Do not let a recorder observation grant authority or dispatch repair."})
    report.check("no_rules", bool(receipts) and all(v["live"].get("state") == "SKIPPED"
        and not v["live"]["plan"]["DUE"] and not v["live"]["plan"]["SHADOW"] for v in receipts),
        "D06_A1_RULE_FREE_PARITY", {"action":"Verify exact empty P4 validator plan."})

    # Reuse the actual P4 fixture publication path, not a simulated decision.
    # Prime the same isolated VALIDATOR revisions and two real rule applications.
    source = p4_sql.split("-- APPLY P4 HERE",1)[1]
    setup = source[:source.index("CREATE TEMP TABLE results")]
    request = json.loads((here / "nucleo_ci/r_p2b/ci_rejected.json").read_text())
    due = setup.replace("SET LOCAL lf.p4_request=:'request';","") + """
    SELECT pg_temp.publish_p4('P4_SHADOW','ETAPA.ADMISION','live_evidence_valid','TESTING_OBLIGATIONS_LIVE_SHAPE',14,true);
    SELECT pg_temp.publish_p4('P4_SHAPE','GLOBAL','live_evidence_valid','TESTING_OBLIGATIONS_LIVE_SHAPE',0,true);
    """
    # SET LOCAL accepts a psql variable, and the entire campaign rolls back.
    observed = json.loads(query("BEGIN;\nSET LOCAL lf.p4_request=:'request';\n"+due+"\n"+campaign+"\nROLLBACK;",
                                request=json.dumps(request)).splitlines()[-1])
    first = next((v for v in observed["receipts"] if v["step"] == "stage"), {})
    report.check("node_selected", first.get("node") == "MODULO.D06" and
        first.get("live",{}).get("validation_report",{}).get("verdict") == "FAIL" and
        first.get("live",{}).get("shadow_report",{}).get("verdict") == "FAIL" and
        observed["outputs"][0]["outcome"] == "STEP_RECORDED",
        "D06_A1_NODE_SHADOW_FAILED", {"action":"Observe the rule by node without applying a block."})
    report.check("rollback", count_before == query("SELECT count(*) FROM private.lf_execution_transition_receipts_v1;"),
        "D06_A1_FIXTURE_RESIDUE", {"action":"Roll back all fixture attempts and transition receipts."})
    print("D06_A1_SHADOW_PG17 " + json.dumps({"baseline": baseline, "candidate": candidate, "rule_due": first}),flush=True)
    if occurrence is not None:
        query("""INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
          VALUES('EXEC-DB-TRAIN-PR1-'||left(:'code',14)||'-R1','ACTUALIZACION_DB_LF','MIGRATION',:'code',
          'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'code'||'.sql','IN_PROGRESS',
          '{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1","fixture_only":true}');""", code=occurrence.stem)
        query(occurrence.read_text())
        identity = """
        UPDATE public.lf_operation_execution SET target_repo='fixture/repo' WHERE execution_id='ZZT-P4';
        SET LOCAL request.jwt.claims='{"role":"service_role"}';
        SET LOCAL request.headers='{"x-lf-oidc-repository":"fixture/repo","x-lf-oidc-run":"123456","x-lf-rpc-sha256":"%s"}';
        """ % ("a" * 64)
        for label, prelude, expected in (
            ("absent", "", False), ("bound", identity, True),
            ("wrong_role", identity.replace("service_role", "anon"), False),
            ("wrong_repo", identity.replace('"fixture/repo"', '"other/repo"'), False)):
            sample = run_campaign(prelude)
            rows = sample["receipts"]
            report.check("occurrence_" + label, len(rows) == 3 and sample["outputs"] == candidate["outputs"]
                and sample["steps"] == candidate["steps"] and all(
                    r["authority"] is False and r["integrity"] and r["d07"] is None and
                    r["observed"]["applied"] is False and
                    ((r["occurrence"] is None) if not expected else
                     (r["occurrence"] or {}).get("authority_receipt_ref") == "github-oidc://fixture/repo/actions/runs/123456"
                     and r["occurrence"]["request_sha256"] == "a"*64
                     and r["occurrence"]["step_id"] == r["step"]
                     and r["occurrence"]["harness_action"] == r["event"])
                    for r in rows), "D06_C1_OCCURRENCE_DRIFT",
                    {"action":"Reconcile the verified RPC, occurrence and unchanged recorder output."})
        report.check("occurrence_rollback", count_before == query("SELECT count(*) FROM private.lf_execution_transition_receipts_v1;"),
            "D06_A1_FIXTURE_RESIDUE", {"action":"Roll back C1 fixture receipts."})
    report.raise_if_failed()
    if occurrence is not None:
        print("D06_C1_OCCURRENCE_PG17_PASS fixture_only=true", flush=True)
    print("D06_A1_SHADOW_PG17_PASS 7/7 fixture_only=true",flush=True)
