"""PG17 only: the common reader also returns digest and currentness, over its exact published predecessors."""

DATABASE = "lf_common_reader_digest"


def qualify(root, query, migration):
    source = migration.parent
    port, cases = (root / "sandbox/lf_contract_gate_test/nucleo_ci/common_reader_digest_pg17.sql").read_text(
        encoding="utf-8").split("-- CASES\n")
    query(port)
    for name in ("lf_rule_source_read_v1", "lf_profile_rule_sources_read_v1"):
        predecessor, = source.glob("*_" + name + ".sql")
        query(predecessor.read_text(encoding="utf-8"))
    # Only the published reader body: the Train authority block of that migration is out of this fixture.
    readback, = source.glob("*_lf_profile_admitted_evidence_readback_v1.sql")
    text = readback.read_text(encoding="utf-8")
    start = text.index("CREATE OR REPLACE FUNCTION private.lf_profile_reviewed_execution_evidence_v1(")
    query(text[start:text.index("$fn$;", start) + len("$fn$;")])
    candidate = migration.read_text(encoding="utf-8")
    query(candidate)
    query(cases)
    try:
        query(candidate)
    except RuntimeError as error:
        if "COMMON_READER_PREIMAGE_DRIFT" not in str(error):
            raise
    else:
        raise RuntimeError("COMMON_READER_SECOND_APPLY_NOT_STOPPED")
    print("COMMON_READER_DIGEST_PG17_PASS 8/8 fixture_only=true", flush=True)
