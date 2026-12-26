"""PG17 isolated case through the existing nucleo_ci runner; no new workflow."""
import hashlib
from pathlib import Path

DATABASE = "lf_profile_context_family_no_match_sandbox"
PREVIOUS_BODY_SHA = "332c3c73865be7af3419ce1e1c7fc4077206a1f95f2da80087e83bb381f92b91"
SIGNATURE = "CREATE OR REPLACE FUNCTION public.lf_profile_execution_context_admission_v1("


def preimage(migration_dir):
    source, = Path(migration_dir).glob("*_lf_profile_catalog_policy_v1.sql")
    text = source.read_text(encoding="utf8")
    if text.count(SIGNATURE) != 1:
        raise RuntimeError("STEP45_PREIMAGE_NOT_UNIQUE")
    body = text.split(SIGNATURE, 1)[1].split("$function$")
    if len(body) != 3 or hashlib.sha256(body[1].encode()).hexdigest() != PREVIOUS_BODY_SHA:
        raise RuntimeError("STEP45_PREIMAGE_SHA_MISMATCH")
    return SIGNATURE + "$function$".join(body[:2]) + "$function$;\n"


def qualify(root, query, migration):
    """Execute real patched function and restore preimage in a disposable PG17 DB."""
    previous = preimage(migration.parent)
    if migration.name.endswith("_lf_profile_context_family_no_match_v1.sql") is False:
        raise RuntimeError("STEP45_WRONG_CANDIDATE_PATH")
    candidate = migration.read_text(encoding="utf8")
    if not candidate.startswith("BEGIN;") or not candidate.rstrip().endswith("COMMIT;"):
        raise RuntimeError("STEP45_TRANSACTION_REQUIRED")
    # Use only the final transaction terminator for the rollback rehearsal.
    rollback = candidate[:candidate.rindex("COMMIT;")] + "ROLLBACK;\n"
    rollback_probe = f"""DO $rollback$ BEGIN
    IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid='public.lf_profile_execution_context_admission_v1(text)'::regprocedure)
      IS DISTINCT FROM '{PREVIOUS_BODY_SHA}' THEN RAISE EXCEPTION 'STEP45_TX_ROLLBACK_SHA'; END IF;
    IF public.lf_profile_execution_context_admission_v1('run-a')->>'blocking_code' IS DISTINCT FROM 'SCREEN_NOT_RESOLVED'
      THEN RAISE EXCEPTION 'STEP45_TX_ROLLBACK_BEHAVIOR'; END IF;
    END $rollback$;
    """
    fixture = (root / "sandbox/lf_contract_gate_test/nucleo_ci/profile_context_family_no_match_pg17.sql").read_text(encoding="utf8")
    if fixture.count(r"\ir predecessor.sql") != 2 or fixture.count(r"\ir candidate.sql") != 1:
        raise RuntimeError("STEP45_FIXTURE_ANCHOR_MISMATCH")
    sql = fixture.replace(r"\ir predecessor.sql", previous).replace(r"\ir candidate.sql", rollback + rollback_probe + candidate)
    if r"\ir " in sql:
        raise RuntimeError("STEP45_UNRESOLVED_FIXTURE_INCLUDE")
    result = query(sql)
    if "STEP45_ISOLATED_TEST_PASS" not in result.splitlines():
        raise RuntimeError("STEP45_PG17_TERMINAL_MARKER_MISSING")
    print("PROFILE_CONTEXT_FAMILY_NO_MATCH_PG17_PASS", flush=True)
