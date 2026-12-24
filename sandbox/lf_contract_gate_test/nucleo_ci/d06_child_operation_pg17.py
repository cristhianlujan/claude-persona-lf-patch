"""PG17 only: a profile closes when its child operations are done, replaced or retired."""
import json
import runpy

REPORT = "public.lf_profile_native_bridge_record_report_v1"
RETIRED = ("EXEC-SKILL-8168FF733293B0AF", "EXEC-SKILL-378E78E56AD2238C", "EXEC-SKILL-6A282DDB5D153BE6")


def qualify(root, query, migration):
    here = root / "sandbox/lf_contract_gate_test"
    common = runpy.run_path(str(here / "transversal_assets/validation_report/validation_report.py"))
    skill = runpy.run_path(str(here / "nucleo_ci/d06_required_skill_pg17.py"))
    report = common["ValidationReport"](name="d06-child-operation-pg17")
    # Runs after d06_required_skill_pg17, whose published bodies stay installed.
    query(skill["published"](migration, REPORT, "_lf_profile_same_context_judge_v1.sql"))
    source, = migration.parent.glob("*_lf_generic_rule_engine_and_abandon_v1.sql")
    if query("SELECT to_regprocedure('public.lf_execution_mark_abandoned_v1(text,text)') IS NULL;").strip() == "t":
        query(skill["published"](migration, "public.lf_execution_mark_abandoned_v1", source.name))
    query("""INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
     VALUES('EXEC-DB-TRAIN-PR1-'||left(:'code',14)||'-R1','ACTUALIZACION_DB_LF','MIGRATION',:'code',
      'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'code'||'.sql','IN_PROGRESS',
      '{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1","fixture_only":true}');""", code=migration.stem)
    # The three real children, idle for more than a day when the migration runs.
    query("SET session_replication_role=replica;" + "".join(
        f"INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest,created_at,updated_at)"
        f" VALUES('{c}','CREACION_SKILL_LF','SKILL','{c}','IN_PROGRESS','{{}}',now()-interval '2 days',now()-interval '2 days');" for c in RETIRED))
    query(migration.read_text())
    retired = json.loads(query("SELECT jsonb_object_agg(execution_id,status||'|'||(manifest->>'abandoned_reason')) FROM public.lf_operation_execution"
                               " WHERE execution_id IN ('" + "','".join(RETIRED) + "');"))
    before = query("SELECT count(*) FROM private.lf_execution_transition_receipts_v1;")
    # Same real admission, recorder and publication gates as the first server fact.
    base = (here / "nucleo_ci/d06_required_skill_pg17.sql").read_text()
    preamble = base.split("CREATE FUNCTION pg_temp.rs_skill", 1)[0]
    request = json.loads((here / "nucleo_ci/r_p2b/ci_rejected.json").read_text())
    r = json.loads(query("BEGIN;\nSET LOCAL lf.p4_request=:'request';\n" + preamble + (here / "nucleo_ci/d06_child_operation_pg17.sql").read_text()
                         + "\nROLLBACK;", request=json.dumps(request)).splitlines()[-1])
    code = "DEPENDENCIES_CHILD_OPERATION_OPEN"
    closed = lambda key: r[key].get("status") == "PROFILE_EXECUTION_COMPLETED"
    verdict = lambda key: ((r[key] or {}).get("validation_report") or {}).get("verdict")
    blocked = lambda key: r[key].get("status") == "BLOCKED" and r[key].get("blocking_code") == code \
        and r[key].get("next_action") == "REPAIR_AND_RESUME_SAME_STEP"
    children = lambda key: [c["execution_id"] for c in r[key].get("open_child_operations") or []]
    for name, ok, action in (
        ("admitted_before_rule", closed("old") and r["old_live"]["reason"] == "NO_VALIDATOR_RULES", "Keep the package pinned at admission."),
        ("snapshot", r["scopes"] == ["E6"], "Pin only the stage whose node has the rule."),
        ("judge_not_blocked", r["judge"]["outcome"] == "STEP_RECORDED" and verdict("judge_live") == "PASS",
         "A child may need the parent judge: decide only when the parent closes."),
        ("pass_without_child", closed("none") and verdict("none_live") == "PASS", "A profile without children must close."),
        ("block", blocked("open") and children("open") == ["ZZT-RS-OPEN-CHILD"] and r["open_live"]["decision"] == "CORREGIR"
         and r["open_state"] == {"parent": "IN_PROGRESS", "child": "IN_PROGRESS", "report": "FAIL"},
         "Do not close with an open child; name it and keep the same execution."),
        ("order", r["open"].get("d07_step_recovery", {}).get("order", {}).get("state") == "OFFERED"
         and r["open_claim"].get("outcome") == "CLAIMED", "Offer the repair of the same step."),
        ("retry_still_open", blocked("again") and r["again_child"] == "IN_PROGRESS", "A child with recent progress is never retired."),
        ("repair_and_close", closed("repaired") and verdict("repaired_live") == "PASS" and r["repaired_child"] == "COMPLETED",
         "Finish the child and close in the same execution."),
        ("claimed_repair", closed("claimed") and r["claimed_order"].get("state") == "STEP_REVALIDATED", "Revalidate the claimed order."),
        ("replaced", closed("replaced"), "A later sibling that finished well replaces the child."),
        ("replaced_badly", blocked("replaced_badly"), "A sibling that did not finish well replaces nothing."),
        ("idle_warned_first", blocked("idle") and r["idle_child"] == "IN_PROGRESS", "Warn before retiring an idle child."),
        ("idle_retired_on_retry", closed("idle_retry") and r["idle_retry_child"] == "ABANDONED|PARENT_CLOSE_RETRIED_WITHOUT_CHILD_PROGRESS:ZZT-RS-IDLE",
         "The retry retires a child without progress for 24 hours."),
        ("unknown_execution", r["unknown"] is None and r["acl"] is False, "Unknown is never a pass; keep the fact private."),
        ("retired", sorted(retired) == sorted(RETIRED) and all(v.startswith("ABANDONED|") for v in retired.values()), "Retire the three children left open."),
        ("rollback", before == query("SELECT count(*) FROM private.lf_execution_transition_receipts_v1;"), "Roll back every fixture receipt."),
    ):
        report.check(name, ok, "D06_CHILD_OPERATION_CASE", {"action": action, "observed": json.dumps(r)[:6000] if not ok else ""})
    report.raise_if_failed()
    print("D06_CHILD_OPERATION_PG17_PASS 16/16 fixture_only=true", flush=True)
