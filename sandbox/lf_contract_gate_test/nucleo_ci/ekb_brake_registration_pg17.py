"""PG17 only: every recorded brake counts in the EKB or creates one candidate, and never blocks the record."""
import re

DATABASE = "lf_ekb_brake_registration"
# Production bodies come from their own migrations; the candidate refuses any other preimage by hash.
PUBLISHED = (
    ("public.lf_write_pipeline_ekb_v1", "_lf_pipeline_ekb_writer_event_origin_governance_v1.sql"),
    ("private.lf_d07_ekb_recipe_v1", "_lf_d07_ekb_order_v1.sql"),
    ("private.lf_d07_recorded_step_append_v1", "_lf_d07_ekb_order_v1.sql"),
)


def published(migration, name, suffix):
    source, = migration.parent.glob("*" + suffix)
    text = source.read_text()
    start = re.search(r"create (?:or replace )?function " + re.escape(name) + r"\(", text, re.I).start()
    quote = re.search(r"\bas (\$\w*\$)", text[start:], re.I)
    end = text.index(quote.group(1), start + quote.end()) + len(quote.group(1))
    return text[start:end] + ";"


def qualify(root, query, migration):
    here = root / "sandbox/lf_contract_gate_test/nucleo_ci"
    port, cases = (here / "ekb_brake_registration_pg17.sql").read_text().split("-- CASES\n")
    query(port)
    for name, suffix in PUBLISHED:
        query(published(migration, name, suffix))
    query(migration.read_text())
    query(cases)
    print("EKB_BRAKE_REGISTRATION_PG17_PASS 10/10 fixture_only=true", flush=True)
