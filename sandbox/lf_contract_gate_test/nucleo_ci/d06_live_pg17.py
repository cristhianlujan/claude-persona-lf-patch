"""P4 on the disposable #6058 clone, using the registered SQL entry points."""
import json
import runpy


def qualify(root, query, migration):
    here = root / "sandbox/lf_contract_gate_test"
    sql = (here / "adaptive_harness/native_operational_pg17/d06_live_validation_pg17.sql").read_text()
    setup, tests = sql.split("-- APPLY P4 HERE")
    source, = migration.parent.glob("*_lf_evaluator_independent_revision_v1.sql")
    catalog = source.read_text()
    digest = catalog[catalog.index("CREATE FUNCTION private.lf_component_digest_v1"):
                     catalog.index("CREATE TABLE private.lf_component_types_v1")]
    tables = catalog[catalog.index("CREATE TABLE private.lf_component_types_v1"):
                     catalog.index("CREATE INDEX lf_component_activation_scope_v1")]
    succession, = migration.parent.glob("*_lf_component_revision_succession_v1.sql")
    successor = succession.read_text().split("CREATE FUNCTION private.lf_component_successor_activation_v1", 1)[1]
    successor = "CREATE FUNCTION private.lf_component_successor_activation_v1" + successor.split("-- Keep the pinned", 1)[0]
    pin = catalog[catalog.index("CREATE FUNCTION private.lf_component_pin_valid_v1"):
                  catalog.index("-- Publication requires, in addition")]
    setup = setup.replace("-- COMPONENT SOURCES", digest + tables).replace("-- PIN SOURCES", pin + successor)
    # The native clone relocates its historical catalog. Restore the real
    # reference reader against the Núcleo replay before capturing the pins.
    producer, = migration.parent.glob("*_lf_harness_normative_producer_materialization_v1.sql")
    body = producer.read_text()
    setup = body[body.index("CREATE OR REPLACE FUNCTION private.lf_harness_normative_reference_readback_v1"):
                 body.index("REVOKE ALL ON FUNCTION private.lf_harness_normative_reference_readback_v1")] + setup
    request = json.loads((here / "nucleo_ci/r_p2b/ci_rejected.json").read_text())
    query(setup, code=migration.stem, request=json.dumps(request))
    query(migration.read_text())
    before = query("SELECT count(*) FROM private.lf_execution_transition_receipts_v1")
    result = json.loads(query("BEGIN;\n" + tests + "\nROLLBACK;", request=json.dumps(request)))
    common = runpy.run_path(str(here / "transversal_assets/validation_report/validation_report.py"))
    report = common["ValidationReport"](name="d06-live-pg17")
    for key in ("legacy", "pinned", "inheritance", "local", "not_due", "shadow", "two_failures",
                "reuse", "unavailable", "isolation", "replay", "parity", "positive", "block"):
        report.check(key, result.get(key) is True, "P4_CASE_FAILED",
                     {"action": "Inspect the recorded plan and report for " + key})
    report.check("rollback", before == query("SELECT count(*) FROM private.lf_execution_transition_receipts_v1"),
                 "P4_RESIDUE", {"action": "Roll back the fixture receipts."})
    for case, expected in (("negative_report", 0), ("positive_report", 1)):
        observed = result[case]
        calls = []

        def deterministic():
            check = common["ValidationReport"](observed["domains"])
            for domain, status in observed["domains"].items():
                if status == "PASS":
                    check.check(domain, True, "")
            for failure in observed["failures"]:
                check.check(failure["domain"], False, failure["code"], failure["detail"])
            return check

        layered = common["run_layers"](deterministic, lambda _: calls.append(case))
        report.check(case, len(calls) == expected and layered["deterministic"]["verdict"] == observed["verdict"]
                     and layered["deterministic"]["failure_count"] == observed["failure_count"],
                     "P4_LAYER_ORDER", {"action": "Keep the cognitive callback behind the deterministic verdict."})
    print("D06_P4_PG17 " + json.dumps(result, ensure_ascii=False), flush=True)
    report.raise_if_failed()
    print("D06_P4_PG17_PASS", flush=True)
