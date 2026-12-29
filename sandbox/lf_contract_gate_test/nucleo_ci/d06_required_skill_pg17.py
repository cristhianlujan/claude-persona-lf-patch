"""PG17 only: a server-computed fact decides in the profile recorder, then repairs the same step."""
import json
import re
import runpy

# Published bodies the candidate builds on. The clone stops at the D07 port of
# 2026-12-19; each later body is installed from its own migration and checked.
PUBLISHED = (
    ("public.lf_execution_transition_decide_v1", "_lf_d06_step_failure_v1.sql"),
    ("public.lf_record_operation_step_core_v1", "_lf_d06_step_failure_v1.sql"),
    ("private.lf_recorder_revision_matches_v1", "_lf_profile_revision_compatibility_v1.sql"),
    ("private.lf_d06_validation_plan_v1", "_lf_profile_revision_compatibility_v1.sql"),
    ("private.lf_harness_normative_reference_snapshot_v1", "_lf_harness_normative_producer_materialization_v1.sql"),
)

# The two skill tables are not in the clone: only the columns the fact reads.
SKILL_TABLES = """CREATE TABLE IF NOT EXISTS public.lf_skill_invocation_v1(skill_run_id text PRIMARY KEY,parent_execution_id text,child_execution_id text,status text,output jsonb);
ALTER TABLE public.lf_skill_invocation_v1 ADD COLUMN IF NOT EXISTS skill_code text;
CREATE TABLE IF NOT EXISTS public.lf_profile_skill_selection_receipt_v1(skill_run_id text,parent_execution_id text,skill_code text,selection_evidence jsonb,selection_sha256 text);
ALTER TABLE public.lf_skill_invocation_v1 ADD COLUMN IF NOT EXISTS evidence_ref text,ADD COLUMN IF NOT EXISTS blocking_code text,ADD COLUMN IF NOT EXISTS created_at timestamptz DEFAULT now();
CREATE TABLE IF NOT EXISTS public.lf_profile_skill_late_receipt_v1(parent_execution_id text,skill_code text,receipt_kind text,cause text,selection_sha256 text,
 selection_receipt jsonb,invocation_status text,invocation_result jsonb);"""

# The bridge the governed runner calls and the late reconciliation of its skill.
BRIDGE = (
    ("public.lf_profile_native_bridge_record_output_v1", "_lf_profile_same_context_judge_v1.sql"),
    ("public.lf_profile_skill_reconcile_late_v1", "_lf_profile_skill_scope_v1.sql"),
)
BRIDGE_PATCHES = ("_lf_profile_skill_auto_selected_receipt_v1.sql", "_lf_profile_step50_repair_same_run_v1.sql")

# The D07 port reads a copy of the Núcleo; production reads plataforma itself.
REPOINT = """DO $repoint$ DECLARE f regprocedure; BEGIN
 FOR f IN SELECT p.oid::regprocedure FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname IN ('public','private') AND p.prosrc LIKE '%native_catalog.%' LOOP
  EXECUTE replace(pg_get_functiondef(f),'native_catalog.','plataforma.'); END LOOP; END $repoint$;"""


def published(migration, name, suffix):
    source, = migration.parent.glob("*" + suffix)
    text = source.read_text()
    start = list(re.finditer(r"CREATE (?:OR REPLACE )?FUNCTION " + re.escape(name) + r"\(", text))[-1].start()
    quote = re.search(r"\bAS (\$\w*\$)", text[start:])
    end = text.index(quote.group(1), start + quote.end()) + len(quote.group(1))
    return re.sub(r"^CREATE FUNCTION", "CREATE OR REPLACE FUNCTION", text[start:end]) + ";"


def qualify(root, query, migration):
    here = root / "sandbox/lf_contract_gate_test"
    common = runpy.run_path(str(here / "transversal_assets/validation_report/validation_report.py"))
    report = common["ValidationReport"](name="d06-required-skill-pg17")
    for name, suffix in PUBLISHED:
        query(published(migration, name, suffix))
    enforced, = migration.parent.glob("*_lf_d07_enforced_receipts_v1.sql")
    query("DO $patch$" + enforced.read_text().split("DO $patch$", 1)[1].split("END $patch$;", 1)[0] + "END $patch$;")
    query("""INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
     VALUES('EXEC-DB-TRAIN-PR1-'||left(:'code',14)||'-R1','ACTUALIZACION_DB_LF','MIGRATION',:'code',
      'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'code'||'.sql','IN_PROGRESS',
      '{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1","fixture_only":true}');""", code=migration.stem)
    query(REPOINT)
    query(SKILL_TABLES)
    query(migration.read_text())
    for name, suffix in BRIDGE:
        query(published(migration, name, suffix))
    for suffix in BRIDGE_PATCHES:
        patch, = migration.parent.glob("*" + suffix)
        query(patch.read_text())
    semantic_migration, = migration.parent.glob("*_lf_profile_private_semantic_rejection_v1.sql")
    retry, = migration.parent.glob("*_lf_profile_semantic_retry_v1.sql")
    gate, = migration.parent.glob("*_fix_operation_judge_jsonb_shape_compatibility.sql")
    before = query("SELECT count(*) FROM private.lf_execution_transition_receipts_v1;")
    request = json.loads((here / "nucleo_ci/r_p2b/ci_rejected.json").read_text())
    r = json.loads(query("BEGIN;\nSET LOCAL lf.p4_request=:'request';\n" + (here / "nucleo_ci/d06_required_skill_pg17.sql").read_text().replace(
        "-- SEMANTIC_REJECTION_CANDIDATE", semantic_migration.read_text()).replace(
        "-- SEMANTIC_RETRY_CANDIDATE", retry.read_text() + "\n" + gate.read_text())
                         + "\nROLLBACK;", request=json.dumps(request)).splitlines()[-1])
    code = "TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING"
    verdict = lambda key: ((r[key] or {}).get("validation_report") or {}).get("verdict")
    codes = lambda key: [f["code"] for f in ((r[key] or {}).get("validation_report") or {}).get("failures", [])]
    order = r["blocked"].get("d07_step_recovery", {}).get("order", {})
    done = r["repaired"].get("d07_step_recovery", {}).get("order", {})
    for name, ok, action in (
        ("admitted_before_rule", r["old_pin"] is False and r["old"]["outcome"] == "STEP_RECORDED"
         and r["old_live"]["reason"] == "NO_VALIDATOR_RULES", "Keep the package pinned at admission."),
        ("snapshot", r["admit"]["outcome"] == "ADMITTED" and r["scopes"] == ["E4"],
         "Pin only the stages whose node has a rule with a server fact."),
        ("pass_without_skill", r["none"]["outcome"] == "STEP_RECORDED" and verdict("none_live") == "PASS",
         "A profile without a deferred skill must pass."),
        ("pass_with_skill", r["done"]["outcome"] == "STEP_RECORDED" and verdict("done_live") == "PASS",
         "Read the COMPLETED invocation and its receipt."),
        ("block", r["blocked"]["outcome"] == "BLOCKED" and codes("blocked_live") == [code]
         and r["blocked_live"]["decision"] == "CORREGIR", "Block on the server fact, not on the caller payload or its size."),
        ("order", order.get("state") == "OFFERED" and order.get("code") == code and order["budget"]["remaining"] > 0
         and r["claim"].get("outcome") == "CLAIMED", "Offer the repair of the same step with action, deadline and budget."),
        ("repair_and_continue", r["repaired"]["outcome"] == "STEP_RECORDED" and verdict("repaired_live") == "PASS"
         and done.get("state") == "STEP_REVALIDATED" and r["executions"] == 1, "Revalidate the same step in the same execution."),
        ("unavailable", r["lost"]["outcome"] == "BLOCKED" and codes("lost_live") == ["TESTING_OBLIGATIONS_LIVE_UNAVAILABLE"],
         "A missing source is reported, never passed."),
        ("bridge_block", r["bridge_blocked"].get("status") == "BLOCKED" and r["bridge_blocked"].get("blocking_code") == code
         and r["bridge_blocked"].get("d07_step_recovery", {}).get("order", {}).get("state") == "OFFERED"
         and r["bridge_steps"] == {"execute_profile": "FAIL"} and r["bridge_claim"].get("outcome") == "CLAIMED",
         "Return the durable rejection and its order; do not attempt the next step."),
        ("bridge_repair", len(r["bridge_late"]["receipts"]) == 1 and r["bridge_repaired"].get("status") == "NATIVE_PRODUCER_VALIDATED"
         and verdict("bridge_live") == "PASS" and r["bridge_order"].get("state") == "STEP_REVALIDATED"
         and r["bridge_closed"]["receipts"] == [], "Deliver the skill receipt to the retry and continue in the same execution."),
        ("private_semantic_failure", r["private_semantic_failure"] == {"blocked": True, "claimed": True, "preserved_upstream": True, "duplicate_no_attempt": True}, "Record and claim the same failed semantic step without replacing prior evidence."),
        ("semantic_retry", all(r[k]["required"] == 11 and r[k]["pending"] == pending
         for k, pending in (("ZZT-RS-RETRY", 0), ("ZZT-RS-FIRST", 0), ("ZZT-RS-LIMIT", 2))),
         "Retry the rejected candidate in the same execution and respect the D07 budget."),
        ("rollback", before == query("SELECT count(*) FROM private.lf_execution_transition_receipts_v1;"), "Roll back every fixture receipt."),
    ):
        report.check(name, ok, "D06_REQUIRED_SKILL_CASE", {"action": action, "observed": json.dumps(r)[:4000] if not ok else ""})
    report.raise_if_failed()
    print("D06_REQUIRED_SKILL_PG17_PASS 12/12 fixture_only=true", flush=True)
