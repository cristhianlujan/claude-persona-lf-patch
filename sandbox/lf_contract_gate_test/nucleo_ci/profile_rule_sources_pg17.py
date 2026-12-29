"""PG17 only: any running read-only profile reads the rules it cites, only from its own business."""

DATABASE = "lf_profile_rule_sources"


def qualify(root, query, migration):
    # The reader that Datos and Seguridad already use is replayed from its own published migration.
    reader, = migration.parent.glob("*_lf_rule_source_read_v1.sql")
    port, cases = (root / "sandbox/lf_contract_gate_test/nucleo_ci/profile_rule_sources_pg17.sql").read_text(
        encoding="utf-8").split("-- CASES\n")
    query(port)
    query(reader.read_text(encoding="utf-8"))
    query(migration.read_text(encoding="utf-8"))
    query(cases)
    print("PROFILE_RULE_SOURCES_PG17_PASS 9/9 fixture_only=true", flush=True)
