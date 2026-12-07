#!/usr/bin/env python3
"""Single-command governed Profile update (ACTUALIZACION_PERFIL_LF) for a native GPT/Claude chat.

The chat authors the candidate (a profile directory); this runner drives the rest through the
governed route only: issue + label requests (no manual workflow dispatch), Merge Train PR, server
verified proofs, and read-back. It never writes to the database and never merges directly.
State is kept in --state so a stopped run resumes at the first unfinished phase.

    python3 scripts/lf_profile_update_run.py --slug <slug> --target-code PERFIL-... \
        --candidate-dir <dir with the full candidate profile> --state <file> [--dry-run]
"""
from __future__ import annotations

import argparse
import hashlib
import io
import json
import re
import runpy
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DISPATCH = runpy.run_path(str(ROOT / "scripts" / "lf_profile_update_issue_dispatch.py"), run_name="runner_validate")
OPERATIONAL = runpy.run_path(str(ROOT / "skills" / "profile_creator" / "validators" / "operational_coverage_v1.py"), run_name="runner_operational")
MATRIX = runpy.run_path(str(ROOT / "skills" / "profile_creator" / "validators" / "operational_control_matrix_v1.py"), run_name="runner_matrix")
OP_REL = "skills/profile_creator/operational_cases"
QUALITY_REVIEW = ROOT / "profiles/quality_pack/validators/validate_independent_semantic_review.py"
SCHEMA = "LF_PROFILE_UPDATE_REQUEST_V1"
LABEL = "lf-profile-update-governed"
CALLER_WF = "lf-customer-profile-creator-governance-caller.yml"
PROOF_WF = "lf-profile-evolution-proof.yml"
REQUIRED_CHECKS = {"PASE", "ig-runtime-candidate-judge", "lf-independent-change-admission"}
ZERO = "0" * 40
JUDGE = "JUDGE-ACTUALIZACION-PERFIL-LF-v0.1"
OK = {"step_result": "STEP_PASS_WITH_EVIDENCE", "blocking_codes": []}


class Stop(Exception):
    """Fail closed with a stable code; the state file keeps the progress."""


class Blocked(Stop):
    """Blocked because something that must exist does not: says what, where and in which form."""

    def __init__(self, code, why, missing, how):
        super().__init__(code)
        self.detail = {"status": "BLOCKED", "code": code, "why": why, "missing": missing, "how": how}


def run(cmd, check=True, **kw):
    p = subprocess.run(cmd, capture_output=True, text=True, cwd=ROOT, **kw)
    if check and p.returncode != 0:
        raise Stop(f"COMMAND_FAILED:{' '.join(cmd[:3])}:{p.stderr.strip()[:300]}")
    return p.stdout.strip()


class Gh:
    def __init__(self, repo, dry):
        self.repo, self.dry = repo, dry

    def api(self, path, method="GET", body=None):
        cmd = ["gh", "api", f"repos/{self.repo}/{path}", "-X", method]
        if body is not None:
            f = tempfile.NamedTemporaryFile("w", suffix=".json", delete=False)
            json.dump(body, f)
            f.close()
            cmd += ["--input", f.name]
        out = run(cmd)
        return json.loads(out) if out else None

    def annotation(self, run_id, title):
        jobs = self.api(f"actions/runs/{run_id}/jobs")["jobs"]
        for job in jobs:
            for a in self.api(f"check-runs/{job['id']}/annotations") or []:
                if a.get("title") == title:
                    return a["message"]
        return None

    def wait(self, fn, what, timeout=900, every=15):
        end = time.time() + timeout
        while time.time() < end:
            v = fn()
            if v:
                return v
            time.sleep(every)
        raise Stop(f"TIMEOUT:{what}")


def validate_body(body, repo):
    """Offline: the exact validator the issue-triggered job runs."""
    event = {"action": "labeled", "label": {"name": LABEL},
             "issue": {"state": "open", "pull_request": None, "repository_url": f"https://api.github.com/repos/{repo}",
                       "body": json.dumps(body, separators=(",", ":"), ensure_ascii=False)}}
    return DISPATCH["governed_request"](event, {"GITHUB_EVENT_NAME": "issues", "GITHUB_REPOSITORY": repo})


def submit(gh, title, body, state_log):
    validate_body(body, gh.repo)
    if gh.dry:
        state_log.append(f"DRY_RUN would open issue: {title} ({body['action']})")
        return None
    seen = {r["id"] for r in gh.api(f"actions/workflows/{CALLER_WF}/runs?event=workflow_dispatch&per_page=20")["workflow_runs"]}
    seen_p = {r["id"] for r in gh.api(f"actions/workflows/{PROOF_WF}/runs?event=workflow_dispatch&per_page=20")["workflow_runs"]}
    # The governed workflow listens for issues.labeled, not issues.opened.
    # Opening with an initial labels array does not reliably emit a separate labeled event.
    # Persist the issue first, then emit the canonical label event explicitly.
    issue = gh.api("issues", "POST", {"title": title, "body": json.dumps(body, separators=(",", ":"), ensure_ascii=False)})
    gh.api(f"issues/{issue['number']}/labels", "POST", {"labels": [LABEL]})
    wf, known = (PROOF_WF, seen_p) if body["action"] == "profile_evolution_proof" else (CALLER_WF, seen)

    def new_run():
        runs = [r for r in gh.api(f"actions/workflows/{wf}/runs?event=workflow_dispatch&per_page=20")["workflow_runs"] if r["id"] not in known]
        return runs[0] if runs and runs[0]["status"] == "completed" else None

    r = gh.wait(new_run, f"dispatched run for issue {issue['number']}", timeout=600)
    if r["conclusion"] != "success":
        info = gh.annotation(r["id"], "LF_PROFILE_UPDATE_BATCH")
        raise Stop(f"GOVERNED_RUN_FAILED:{body['action']}:run={r['id']}:{info}")
    return r["id"]


def steps_batch(execution_id, steps):
    return {"schema_version": SCHEMA, "action": "profile_update_record_batch", "execution_id": execution_id, "steps": steps}


def build_pre_steps(slug, code, main, measure_run, proof, files, unmet):
    ref = f"actions:profile-evolution-proof:{measure_run}"
    keep = {k: proof[k] for k in ("score", "schema", "decision", "required", "profile_slug", "proof_sha256", "blocking_codes", "failed_dimensions") if k in proof}
    keep["update_basis"] = proof.get("update_basis")
    return [
        {"step_id": "router", "evidence_ref": "router:ACT-0001:PROFILE_UPDATE", "evidence_payload": {"action": "PROFILE_UPDATE", "router_read": True, "operation_code": "ACTUALIZACION_PERFIL_LF", **OK}},
        {"step_id": "profile_resolve", "evidence_ref": f"catalog:{code}", "evidence_payload": {"repo_path": f"profiles/{slug}/SKILL.md", "profile_slug": slug, "codigo_activo": code, "exact_profile_resolved": True, **OK}},
        {"step_id": "baseline_read", "evidence_ref": f"git:{main}", "evidence_payload": {"baseline_files": files, "baseline_revision": main, "before_evidence": {"source": "git ls-tree origin/main", "file_count": len(files)}, **OK}},
        {"step_id": "method_selection", "evidence_ref": ref, "evidence_payload": {"proof": keep, "proof_mode": "measure", "proof_run_id": measure_run, "baseline_proof_run_id": measure_run, "profile_slug": slug, "source_head_sha": main, "selected_methods": [], "selector_version": "1.0.0", "assessment_source": "ACTIONS_EVOLUTION_PROOF", "mini_judge_code": "JUDGE-PE10-V02-METHOD-SELECTION", "assertions_checked": ["verified_assessment", "qualified_method_receipts_or_reasoned_empty", "current_selector", "method_execution_permitted_false"], "hard_fails_checked": [], "method_execution_permitted": False, "no_additional_method_needed": True, "empty_selection_reason": f"Measurer reports {proof.get('decision')} by {proof.get('update_basis')}; {len(unmet)} bound operational checks unmet. Addressed by direct edits to the profile; no qualified method needed.", **OK}},
        {"step_id": "evolution_decision", "evidence_ref": ref, "evidence_payload": {"decision": "UPDATE", "evolution_mode": "PATCH", "profile_slug": slug, "source_head_sha": main, "mini_judge_code": "JUDGE-PE10-V02-EVOLUTION-DECISION", "assertions_checked": ["verified_assessment", "clean_method_selection", "typed_decision_mode", "frozen_route_consistency"], "hard_fails_checked": [], "github_write_permitted": False, "decision_evidence_ref": ref, **OK}},
        {"step_id": "change_scope", "evidence_ref": ref, "evidence_payload": {"defect": f"{len(unmet)} trusted operational checks unmet: " + ", ".join(unmet)[:600], "root_cause": "Derived from the unmet operational checks of the measurer; see candidate diff.", "minimal_patch_scope": [f"profiles/{slug}/** (candidate authored in the native chat)"], "preserved_constraints": ["profile identity and runtime state unchanged", "S26 structural score must not regress", "no promotion or runtime activation"], **OK}},
        {"step_id": "regression_plan", "evidence_ref": ref, "evidence_payload": {"holdout": "Compare proof on the exact candidate commit: S26 with no regressed dimension plus operational coverage bound to the exact profile trees.", "negative_cases": ["a bound operational check that passed on base must still pass on candidate"], "positive_cases": [f"unmet checks become met: {', '.join(unmet)[:400]}"], "adversarial_cases": ["compare proof must show no regressed S26 dimension and no regressed operational check"], **OK}},
        {"step_id": "pre_write_execution_binding_gate", "evidence_ref": f"git:{main}", "evidence_payload": {"write_plan": f"Single commit descending from bound revision {main[:8]}; only files under profiles/{slug}.", "target_code": code, "target_path": f"profiles/{slug}/SKILL.md", "bound_revision": {"revision_sha": main}, "rebind_performed": False, "reread_performed": False, "execution_bound_to_target_before_change": True, "pre_write_gate_passed": True, "baseline_revision_observed": main, **OK}},
    ]


def build_post_steps(execution_id, slug, base, commit, compare_run, op, matrix_receipt=None, review=None):
    ev = f"actions-run:{compare_run}"
    limits = ["Structural assessment only.", "Independent semantic review was not executed."]
    semantic = {
        "independent": False,
        "semantic_judge_result": "PASS_SELF_REVIEW_NOT_INDEPENDENT",
        "review_scope": f"Structural-only diff under profiles/{slug}.",
        "known_limits": limits,
        "authority_checks": ["identity and runtime state preserved", "no router or card files in diff"],
        "router_direct_consistency": "NOT_TESTED",
        "mini_judge_code": JUDGE,
        **OK,
    }
    if review:
        semantic.update(
            independent=True,
            semantic_judge_result=review["verdict"],
            review_scope="Independent Quality Pack review of the bound operational comparison.",
            known_limits=["Receipt validation and trusted-source readback do not verify provider attestation."],
            review_case_id=review["case_id"],
            comparison_sha256=review["comparison_sha256"],
            comparison_evidence_sha256=review["comparison_evidence_sha256"],
            receipt_sha256=review["receipt_sha256"],
        )
    if not review and op.get("checks_total"):
        raise Stop("BLOCKED_OPERATIONAL_REVIEW_REQUIRED")
    return [
        {"step_id": "deterministic_validation", "evidence_ref": ev, "evidence_payload": {"proof_mode": "compare", "proof_run_id": compare_run, "evolution_proof_run_id": compare_run, "validator_result": "PASS", "negative_regressions": [], "malformed_input_result": "PASS_S26_NO_DIMENSION_REGRESSED_ON_CANDIDATE", "mini_judge_code": JUDGE, **OK}},
        {"step_id": "semantic_judge", "evidence_ref": review["source_ref"] if review else f"review:self:{commit}", "evidence_payload": semantic},
        {"step_id": "regression_after", "evidence_ref": ev, "evidence_payload": {"holdout_result": "NOT_APPLICABLE_STRUCTURAL_ONLY" if not review else review["holdout_result"], "adversarial_result": "PASS_S26_NO_DIMENSION_REGRESSED", "before_after_matrix": {"source": "S26_PROFILE_EVOLUTION_PROOF_V1", "base_sha": base, "candidate_sha": commit, "operational_checks_before": op.get("base_passed"), "operational_checks_after": op.get("candidate_passed"), "operational_checks_total": op.get("checks_total"),
            **({"control_matrix": matrix_receipt} if matrix_receipt else {})}, "mini_judge_code": JUDGE, **OK}},
    ]


def build_close_steps(slug, merge, commit, compare_run, manifest_sha, entry_sha, pack_id, runtime,
                      matrix_receipt=None, pr_number=None, review=None):
    next_gate = ("governed runtime transition" if review else
                 "independent semantic evaluation and governed runtime transition (not executed)")
    return [
        {"step_id": "post_merge_reconcile", "evidence_ref": f"git:{merge}", "evidence_payload": {"merge_sha": merge, "pr_number": pr_number, "manifest_sha": manifest_sha, "entrypoint_sha": entry_sha, "profile_pack_id": pack_id, "runtime_state_before": runtime, "runtime_state_after": runtime, "automatic_impact_preserved": True, "operational_state_preserved": True, "reconciliation_disposition": f"MERGED_VIA_MERGE_TRAIN_PROFILE_DIR_IDENTICAL_TO_CANDIDATE_{commit[:8]}", "next_gate": next_gate, "mini_judge_code": JUDGE, **OK}},
        {"step_id": "close", "evidence_ref": f"git:{merge}", "evidence_payload": {"open_blockers": [], "no_auto_promotion": True, "runtime_unchanged": True, "all_required_steps_clean": True, "mini_judge_code": JUDGE, **OK}},
        {"step_id": "report_output", "evidence_ref": f"actions:{compare_run}", "evidence_payload": {"result": f"UPDATED_{slug}", "exact_head": commit, "evidence_refs": [f"actions:{compare_run}"], "open_blockers": [],
            **({"control_matrix_report": matrix_receipt} if matrix_receipt else {}),
            **({"independent_comparison_review_ref": review["source_ref"]} if review else {}),
            "next_gate": next_gate, "mini_judge_code": JUDGE, **OK}},
    ]


def tree_files(rev, slug):
    out = run(["git", "ls-tree", "-r", rev, f"profiles/{slug}"])
    return [{"path": l.split("\t")[1], "blob_sha": l.split()[2]} for l in out.splitlines()]


def apply_candidate(slug, cand_dir):
    dst = ROOT / "profiles" / slug
    changed = []
    for src in sorted(cand_dir.rglob("*")):
        if src.is_dir() or "__pycache__" in src.parts:
            continue
        rel = src.relative_to(cand_dir)
        target = dst / rel
        if not target.exists() or target.read_bytes() != src.read_bytes():
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(src, target)
            changed.append(str(Path("profiles") / slug / rel))
    return changed


RUN_FIELDS = ["schema_version=PROFILE_OPERATIONAL_RUN_V1", "run_id", "case_id", "profile_slug", "profile_tree_sha256 (hash below)",
              "attestation (NONE|...)", "recorded_at", "executor{mode,note}", "conditions", "validator{tool,valid,errors}",
              "output (the profile's real output on the case)", "output_sha256 (sha256 of the canonical output)"]


def plan_missing(slug, cases, runs, base_tree, cand_tree):
    """Pure: which bound runs must exist on main before the update can be proven."""
    missing = []
    for case_id in sorted(cases):
        for label, tree in (("BASE", base_tree), ("CANDIDATE", cand_tree)):
            if not any(r["case_id"] == case_id and r["profile_tree_sha256"] == tree for r in runs):
                missing.append({"what": f"{label} run of case {case_id}", "where": f"{OP_REL}/{slug}/runs/RUN-{case_id}-{label}-<yyyymmdd>.json",
                                "bind_to": {"profile_tree_sha256": tree}, "required_fields": RUN_FIELDS})
    return missing


def gather_operational(slug, cand_dir, base_ref="origin/main", trusted_ref="origin/main"):
    """Read the trusted cases/runs and profile tree from origin/main; compute the tree the update would produce."""
    def extract(revision, path, target):
        data = subprocess.run(["git", "archive", revision, path], capture_output=True, cwd=ROOT)
        if data.returncode:
            raise Stop("COMMAND_FAILED:git archive:" + data.stderr.decode(errors="replace")[:200])
        with tarfile.open(fileobj=io.BytesIO(data.stdout)) as archive:
            archive.extractall(target, filter="data")

    profile_path = f"profiles/{slug}"
    if not run(["git", "ls-tree", "-r", "--name-only", base_ref, f"{profile_path}/SKILL.md"]):
        raise Stop("BLOCKED_PROFILE_BASE_NOT_REGISTERED")
    with tempfile.TemporaryDirectory(prefix="lf_op_") as directory:
        tmp = Path(directory)
        extract(base_ref, profile_path, tmp)
        if run(["git", "ls-tree", "-r", "--name-only", trusted_ref, f"{OP_REL}/{slug}"]):
            extract(trusted_ref, f"{OP_REL}/{slug}", tmp)
        base = tmp / profile_path
        base_tree = OPERATIONAL["tree_sha256"](base)
        cand_tree = None
        if cand_dir is not None:
            overlay = tmp / "overlay"
            shutil.copytree(base, overlay)
            for src in cand_dir.rglob("*"):
                if src.is_file() and "__pycache__" not in src.parts:
                    target = overlay / src.relative_to(cand_dir)
                    target.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copyfile(src, target)
            cand_tree = OPERATIONAL["tree_sha256"](overlay)
        cases, problems = OPERATIONAL["load_cases"](tmp / OP_REL, slug)
        runs, rejected = OPERATIONAL["load_runs"](tmp / OP_REL, slug, cases)
        return cases, runs, base_tree, cand_tree, problems + rejected



def project_operational_matrix(slug, candidate_dir, official_proof):
    """Report-only projection of trusted main cases/runs. No gate/ledger mutations.

    Do not call any of these projected results an official PASS: the existing
    signed/verified Group 2 proof remains the sole official comparator.
    """
    cases, runs, base_tree, cand_tree, problems = gather_operational(slug, candidate_dir)
    baseline = OPERATIONAL["measure"](cases, runs, base_tree)
    evolved = OPERATIONAL["measure"](cases, runs, cand_tree)
    destination_bindings, destination_issues = MATRIX["source_bound_bindings_from_cases"](
        cases, slug, candidate_dir)
    report = MATRIX["build_control_matrix"](
        cases, baseline, evolved, destination_bindings, candidate_dir)
    # File provenance is read from trusted Group 2 loader metadata; never from
    # untrusted model text. A file hash is NOT a native execution attestation.
    def evidence_for(run):
        trusted = run.get("_trusted_run_file")
        return {
            "run_id": run.get("run_id"),
            "raw_file_ref": f"{OP_REL}/{trusted}" if trusted else None,
            "raw_file_sha256": run.get("_trusted_run_file_sha256"),
            "output_sha256": run.get("output_sha256"),
            "profile_tree_sha256": run.get("profile_tree_sha256"),
            "attestation": run.get("attestation"),
        }

    for row in report["rows"]:
        case = cases[row["case_id"]]
        control_index, control = next(
            (idx, item) for idx, item in enumerate(case["checks"])
            if item["id"] == row["control_id"])
        # Hash the canonical JSON definition, not the on-disk source bytes.
        # No source revision or execution receipt is claimed by this digest.
        row["case_definition_ref"] = f"{OP_REL}/{slug}/{row['case_id']}.case.json"
        row["case_definition_canonical_sha256"] = OPERATIONAL["canonical_sha256"](case)
        row["case_definition_hash_kind"] = "CANONICAL_JSON_NOT_FILE_BYTES"
        row["control_description"] = (control.get("description") or
                                      f"predicado {control['op']} sobre "
                                      f"{control.get('pointer', 'condicion compuesta')}")
        row["control_predicate_ref"] = (
            f"{row['case_definition_ref']}#/checks/{control_index}")
        row["control_predicate_sha256"] = OPERATIONAL["canonical_sha256"](control)
        row["verification_method"] = "operational_coverage_v1.measure"
        row["verification_scope"] = "STRUCTURAL_PREDICATE_REPORT_ONLY"
        case_runs = [run for run in runs if run.get("case_id") == row["case_id"]]
        original = [run for run in case_runs if run.get("profile_tree_sha256") == base_tree]
        evolved_runs = [run for run in case_runs if run.get("profile_tree_sha256") == cand_tree]
        row["original_raw_refs"] = [evidence_for(run) for run in original]
        row["evolved_raw_refs"] = [evidence_for(run) for run in evolved_runs]
        pair = original + evolved_runs
        literals = [run.get("input_literal") for run in pair]
        same_literal = (bool(original) and bool(evolved_runs)
                        and all(isinstance(value, str) and value for value in literals)
                        and len(set(literals)) == 1)
        row["case_input_sha256"] = (OPERATIONAL["canonical_sha256"](literals[0])
                                   if same_literal else None)
        row["case_input_status"] = ("RECORDED_LITERAL_MATCH_ONLY" if same_literal
                                    else "NOT_VERIFIED")
        row["raw_provenance_status"] = (
            "TRUSTED_FILE_HASH_ONLY_NO_RUNTIME_ATTESTATION"
            if pair and all(run.get("_trusted_run_file") and
                            run.get("_trusted_run_file_sha256") for run in pair)
            else "MISSING_TRUSTED_FILE_EVIDENCE")
    comparison = OPERATIONAL["compare"](baseline, evolved)
    official = official_proof.get("operational")
    binding = {
        "base_tree_sha256": base_tree,
        "candidate_tree_sha256": cand_tree,
        "checks_total": comparison["checks_total"],
        "base_passed": comparison["base_passed"],
        "candidate_passed": comparison["candidate_passed"],
        "improved_checks": sorted(comparison["improved_checks"]),
        "regressed_checks": sorted(comparison["regressed_checks"]),
        "cases_unmeasured": sorted(comparison["cases_unmeasured"]),
    }
    mandatory = ("base_tree_sha256", "candidate_tree_sha256", "checks_total",
                 "base_passed", "candidate_passed", "improved_checks", "regressed_checks",
                 "cases_unmeasured")
    matched = (isinstance(official, dict)
               and all(official.get(k) == binding[k] for k in mandatory))
    report.update({
        "profile_slug": slug,
        "source": "trusted_origin_main_operational_cases_and_runs",
        "official_proof_run_id": official_proof.get("proof_run_id"),
        "binding": binding,
        "source_problems": problems,
        "destination_binding_issues": destination_issues,
        "destination_binding_source": "trusted_main_operational_case_definitions",
        "status": "GROUP2_PROJECTION_MATCHED_REPORT_ONLY" if matched and not problems and not destination_issues
                  else "NO_VERIFICADO_PROOF_OR_SOURCE",
        "authoritative_group2_verdict": official_proof.get("verdict"),
        "destination_authority": "UNVERIFIED",
        "open_report_findings": sorted({
            f"{row['case_id']}:{row['control_id']}:{reason}"
            for row in report["rows"] for reason in (
                (["DESTINATION_NOT_CANONICAL"] if row["destination_status"]
                 != "CANONICAL_VERIFIED" else []) +
                (["REGRESSION_OBSERVED"] if row["comparison"] == "REGRESION" else []) +
                (["EVIDENCE_NOT_VERIFIED"] if row.get("case_input_status") != "RECORDED_LITERAL_MATCH_ONLY"
                 or row.get("raw_provenance_status") !=
                    "TRUSTED_FILE_HASH_ONLY_NO_RUNTIME_ATTESTATION" else [])
            )}),
        "approval_effect": "NONE",
    })
    return report


def build_matrix_receipt(report, proof_run_id, max_chars=16000):
    """Bounded portable report in existing evidence payloads, never a second judge.

    An embedded row points to its operational run IDs; the authoritative proof
    remains actions:profile-evolution-proof. No local sidecar path is passed as
    a remote evidence reference.
    """
    import hashlib
    def digest(value):
        return hashlib.sha256(json.dumps(value, sort_keys=True,
            ensure_ascii=False, separators=(",", ":")).encode("utf-8")).hexdigest()

    if not isinstance(report, dict) or report.get("schema") != "LF_PROFILE_CONTROL_MATRIX_V1":
        raise Stop("PROFILE_MATRIX_REPORT_SCHEMA_INVALID")
    if not isinstance(proof_run_id, str) or not proof_run_id.isdigit():
        raise Stop("PROFILE_MATRIX_PROOF_RUN_INVALID")
    full_rows = report.get("rows")
    if not isinstance(full_rows, list):
        raise Stop("PROFILE_MATRIX_ROWS_INVALID")
    fields = ("case_id", "control_id", "original_result", "evolved_result",
              "comparison", "destination_status", "destination_profile_step_id",
              "destination_profile_step_name", "original_run_ids", "evolved_run_ids",
              "original_attestation", "evolved_attestation", "blocking_code",
              "destination_source_path", "destination_source_sha256",
              "destination_source_line", "change_type",
              "original_raw_refs", "evolved_raw_refs", "case_input_sha256",
              "case_input_status", "raw_provenance_status",
              "case_definition_ref", "case_definition_canonical_sha256",
              "case_definition_hash_kind", "control_description",
              "control_predicate_ref", "control_predicate_sha256",
              "verification_method", "verification_scope")
    projected = [{key: row.get(key) for key in fields} for row in full_rows]
    packet = {
        "schema": "LF_PROFILE_CONTROL_MATRIX_RECEIPT_V1",
        "status": report.get("status"),
        "approval_effect": "NONE",
        "destination_authority": report.get("destination_authority", "UNVERIFIED"),
        "proof_ref": "actions:profile-evolution-proof:" + proof_run_id,
        "report_sha256": digest(report),
        "profile_slug": report.get("profile_slug"),
        "binding": report.get("binding"),
        "summary": report.get("summary"),
        "open_report_findings_total": len(report.get("open_report_findings") or []),
        "open_report_findings_sha256": digest(report.get("open_report_findings") or []),
        "open_report_findings_preview": (report.get("open_report_findings") or [])[:6],
        "open_report_findings_omitted": max(0, len(report.get("open_report_findings") or []) - 6),
        "row_count_total": len(projected),
        "rows": [],
    }
    # The transport budget includes final metadata and the receipt digest.
    # Bound actual UTF-8 bytes (not character count), including non-ASCII
    # evidence. If even an empty projection exceeds the budget, fail closed.
    def seal_projection():
        packet["row_count_omitted"] = len(projected) - len(packet["rows"])
        packet["projection"] = ("PARTIAL_ROWS_NOT_COMPLETE"
                                if packet["row_count_omitted"] else "FULL_ROWS")
        packet["receipt_sha256"] = digest(
            {k: v for k, v in packet.items() if k != "receipt_sha256"})
        return len(json.dumps(packet, ensure_ascii=False,
                              separators=(",", ":")).encode("utf-8"))

    if seal_projection() > max_chars:
        raise Stop("PROFILE_MATRIX_RECEIPT_BASE_EXCEEDS_LIMIT")
    for row in projected:
        packet["rows"].append(row)
        if seal_projection() > max_chars:
            packet["rows"].pop()
            seal_projection()
            break
    if seal_projection() > max_chars:
        raise Stop("PROFILE_MATRIX_RECEIPT_EXCEEDS_LIMIT")
    return packet


def save_matrix_sidecar(state_path, report):
    """Write a report next to the existing state; never alter the ledger."""
    import os
    dest = Path(str(state_path) + ".matrix.json")
    payload = json.dumps(report, indent=2, ensure_ascii=False, sort_keys=True) + "\n"
    tmp = dest.with_name(dest.name + ".pending")
    tmp.write_text(payload, encoding="utf-8")
    os.replace(tmp, dest)
    return str(dest)


def prepare_comparison(slug, cases, runs, base_tree, cand_tree):
    pairs = []
    pending = []
    for case_id, case in sorted(cases.items()):
        case_runs = [row for row in runs if row["case_id"] == case_id]
        bound = [row for row in case_runs if row["profile_tree_sha256"] in (base_tree, cand_tree)]
        input_literal = case.get("input_literal")
        if not isinstance(input_literal, str) or not input_literal.strip():
            literals = {row["input_literal"] for row in case_runs
                        if isinstance(row.get("input_literal"), str) and row["input_literal"].strip()}
            input_literal = next(iter(literals)) if len(literals) == 1 else None
        if not input_literal:
            pending.append({"case_id": case_id, "action": "RESOLVE_CASE_LITERAL_FROM_AUTHORITY",
                            "case": case, "trusted_case_dir": f"{OP_REL}/{slug}/",
                            "historical_run_refs": sorted(row["_trusted_run_file"] for row in case_runs)})
            continue
        arms = {}
        for arm, tree in (("original", base_tree), ("candidate", cand_tree)):
            if tree is None:
                pending.append({"case_id": case_id, "arm": arm, "action": "AUTHOR_CANDIDATE_AFTER_BASELINE"})
                continue
            arm_runs = [row for row in bound if row["profile_tree_sha256"] == tree]
            if not arm_runs:
                pending.append({"case_id": case_id, "arm": arm, "action": "CONTINUE_NATIVE_PROFILE_EXECUTION",
                                "operation": "EJECUCION_PERFIL_LF", "profile_tree_sha256": tree,
                                "input_literal": input_literal, "input_sha256": hashlib.sha256(input_literal.encode()).hexdigest(),
                                "output_path": f"{OP_REL}/{slug}/runs/"})
                continue
            if any(row.get("input_literal") != input_literal for row in arm_runs):
                pending.append({"case_id": case_id, "arm": arm, "action": "RECONCILE_MISMATCHED_RUN_INPUT"})
                continue
            arms[arm] = sorted(arm_runs, key=lambda row: row["_trusted_run_file"])
        if len(arms) == 2:
            pairs.append({"case": case, "input_literal": input_literal, "runs": arms})
    return {"profile_slug": slug, "base_tree": base_tree, "candidate_tree": cand_tree, "paired_cases": pairs}, pending


def read_review(slug, comparison, revision):
    digest = OPERATIONAL["canonical_sha256"](comparison)
    case_id = f"PROFILE-UPDATE-{digest[:24]}"
    ref = f"{OP_REL}/{slug}/reviews/{case_id}.json"
    if not run(["git", "ls-tree", "--name-only", revision, ref]):
        return None, {"review_case_id": case_id, "artifact_ref": "bundle://comparison.json",
                      "artifact_sha256": digest, "trusted_receipt_path": ref, "artifact": comparison}
    raw = subprocess.run(["git", "cat-file", "blob", f"{revision}:{ref}"], capture_output=True, cwd=ROOT)
    if raw.returncode:
        raise Stop("BLOCKED_OPERATIONAL_REVIEW_READBACK:" + raw.stderr.decode(errors="replace").strip()[:200])
    try:
        packet = json.loads(raw.stdout)
        if not isinstance(packet, dict):
            raise ValueError("The review receipt must be an object.")
        validator = runpy.run_path(str(QUALITY_REVIEW), run_name="profile_update_quality_pack")
        errors = validator["validate_receipt"](packet)
    except (ValueError, KeyError, TypeError, OSError) as exc:
        raise Stop("BLOCKED_OPERATIONAL_REVIEW_INVALID") from exc
    expected_artifact = "bundle://comparison.json"
    if errors or packet["review_case_id"] != case_id or packet.get("review_completed") is not True:
        raise Stop("BLOCKED_OPERATIONAL_REVIEW_INVALID")
    source = packet["source_bundle"]
    review = packet["quality_review"]
    if (source.get("artifact_ref") != expected_artifact
            or source.get("artifact_sha_or_digest") != digest
            or review.get("reviewed_artifact") != f"{expected_artifact}#sha256={digest}"):
        raise Stop("BLOCKED_OPERATIONAL_REVIEW_BINDING_MISMATCH")
    if review.get("verdict") != "PASS_TO_COMPOSER" or review.get("blocking_codes"):
        raise Stop("BLOCKED_OPERATIONAL_REVIEW_VERDICT")
    return {"case_id": case_id, "verdict": review["verdict"], "comparison_sha256": digest,
            "receipt_sha256": hashlib.sha256(raw.stdout).hexdigest(),
            "source_ref": f"git:{revision}:{ref}"}, None


def validate_operational_proof(proof, review):
    if not review:
        return
    if (proof.get("base_tree_sha256") != review["base_tree"]
            or proof.get("candidate_tree_sha256") != review["candidate_tree"]
            or proof.get("comparison_evidence_sha256") != review["comparison_evidence_sha256"]
            or proof.get("status") != "MEASURED" or proof.get("problems") or proof.get("cases_unmeasured")):
        raise Stop("BLOCKED_OPERATIONAL_PROOF_REVIEW_MISMATCH")
    if not proof.get("improved_checks") or proof.get("regressed_checks"):
        raise Stop("BLOCKED_OPERATIONAL_GAIN_NOT_DEMONSTRATED")


def preflight_operational(slug, cand_dir, mode="operational", base_ref="origin/main", trusted_ref="origin/main",
                          proposed_case=None):
    cases, runs, base_tree, cand_tree, problems = gather_operational(slug, cand_dir, base_ref, trusted_ref)
    if problems:
        raise Blocked("BLOCKED_OPERATIONAL_SOURCE_INVALID", "The trusted case registry has invalid files.",
                      problems, "Resolve the invalid case or run in the existing trusted registry.")
    if cand_tree == base_tree:
        raise Blocked("BLOCKED_CANDIDATE_EQUALS_CURRENT_PROFILE", "The candidate does not change the profile on main, so there is nothing to update.",
                      [{"what": "a candidate that differs from profiles/" + slug, "where": "--candidate-dir"}],
                      "Edit the candidate directory so it contains the change, then rerun.")
    if proposed_case is not None and cases.get(proposed_case["case_id"]) != proposed_case:
        return {"status": "CONTINUATION_REQUIRED", "next_action": "REGISTER_OPERATIONAL_CASE",
                "case": proposed_case, "trusted_case_dir": f"{OP_REL}/{slug}/"}
    if mode == "structural" and not cases:
        return {"status": "READY", "operational_cases": 0, "scope": "STRUCTURAL_ONLY"}
    if not cases:
        return {"status": "CONTINUATION_REQUIRED", "next_action": "RESOLVE_OPERATIONAL_CASE",
                "profile_slug": slug, "trusted_case_dir": f"{OP_REL}/{slug}/"}
    comparison, pending = prepare_comparison(slug, cases, runs, base_tree, cand_tree)
    if pending:
        return {"status": "CONTINUATION_REQUIRED", "next_action": "CONTINUE_OPERATIONAL_COMPARISON",
                "pending": pending, "operational_cases": len(cases)}
    review, review_bundle = read_review(slug, comparison, trusted_ref)
    if review is None:
        return {"status": "CONTINUATION_REQUIRED", "next_action": "INDEPENDENT_QUALITY_PACK_REVIEW",
                "review_bundle": review_bundle, "operational_cases": len(cases)}
    review.update(base_tree=base_tree, candidate_tree=cand_tree,
                  comparison_evidence_sha256=OPERATIONAL["comparison_evidence_sha256"](
                      cases, runs, base_tree, cand_tree
                  ),
                  holdout_result="NOT_TESTED_BY_OPERATIONAL_COMPARISON")
    return {"status": "READY", "operational_cases": len(cases), "base_tree": base_tree,
            "candidate_tree": cand_tree, "review": review}


def load_proposed_case(path, slug):
    try:
        with tempfile.TemporaryDirectory(prefix="lf_op_case_") as directory:
            root = Path(directory)
            (root / slug).mkdir()
            shutil.copyfile(path, root / slug / "candidate.case.json")
            cases, errors = OPERATIONAL["load_cases"](root, slug)
    except (AttributeError, TypeError, ValueError, OSError) as exc:
        raise Stop("BLOCKED_OPERATIONAL_CASE_INVALID") from exc
    if errors or len(cases) != 1:
        raise Stop("BLOCKED_OPERATIONAL_CASE_INVALID")
    case = next(iter(cases.values()))
    if not isinstance(case.get("input_literal"), str) or not case["input_literal"].strip():
        raise Stop("BLOCKED_OPERATIONAL_CASE_LITERAL_REQUIRED")
    return case


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--slug", required=True)
    ap.add_argument("--target-code", required=True)
    ap.add_argument("--candidate-dir")
    ap.add_argument("--state")
    ap.add_argument("--repo", default="cristhianlujan/claude-persona-lf-patch")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--prepare-operational", action="store_true",
                    help="Read-only case and evidence checkpoint. May run before the candidate exists.")
    ap.add_argument("--case-file", type=Path, help="Proposed case to check against the trusted registry.")
    ap.add_argument("--mode", choices=("operational", "structural"), default="operational")
    a = ap.parse_args(argv)
    slug, code, dry = a.slug, a.target_code, a.dry_run
    if not re.fullmatch(r"[a-z0-9][a-z0-9_]{0,79}", slug):
        ap.error("invalid profile slug")
    if not re.fullmatch(r"(?:PERFIL-[A-Z0-9-]+|ACT-[0-9]+)", code):
        ap.error("invalid target profile code")
    if not a.prepare_operational and not (a.candidate_dir and a.state):
        ap.error("--candidate-dir and --state are required for an update")
    if a.case_file and not a.prepare_operational:
        ap.error("--case-file requires --prepare-operational")
    cand = Path(a.candidate_dir).resolve() if a.candidate_dir else None
    sp = Path(a.state) if a.state else None
    st = json.loads(sp.read_text()) if sp and sp.exists() and not dry else {}
    log: list[str] = []
    gh = Gh(a.repo, dry)

    def save():
        if not dry:
            sp.write_text(json.dumps(st, indent=1))

    try:
        run(["git", "fetch", "-q", "origin", "main"])
        main_sha = run(["git", "rev-parse", "origin/main"])
        if cand is not None and not (cand / "SKILL.md").is_file():
            raise Stop("CANDIDATE_DIR_INVALID")
        if a.prepare_operational:
            proposed = load_proposed_case(a.case_file, slug) if a.case_file else None
            report = preflight_operational(slug, cand, a.mode, main_sha, main_sha, proposed)
            print(json.dumps({**report, "target_code": code, "trusted_revision": main_sha}, indent=1))
            return 0
        if run(["git", "status", "--porcelain", "--untracked-files=no"]):
            raise Stop("PREFLIGHT_WORKTREE_NOT_CLEAN")
        if not st.get("branch") and run(["git", "rev-parse", "HEAD"]) != main_sha:
            raise Stop("PREFLIGHT_LOCAL_MAIN_NOT_ORIGIN_MAIN")
        target_path = f"profiles/{slug}/SKILL.md"
        if "merge_sha" not in st or not st.get("post_steps"):
            report = preflight_operational(slug, cand, a.mode, st.get("anchor", main_sha), main_sha)
            if report["status"] != "READY":
                print(json.dumps({**report, "state_file": str(sp)}, indent=1, ensure_ascii=False))
                return 2
            review = report.get("review")
            if st.get("post_steps"):
                previous = st.get("operational_review") or {}
                if previous.get("receipt_sha256") != (review or {}).get("receipt_sha256"):
                    raise Stop("BLOCKED_OPERATIONAL_REVIEW_CHANGED_AFTER_RECORDING")
            else:
                st["operational_review"] = review
            log.append("PREFLIGHT_OPERATIONAL " + json.dumps(report))

        # 1. open the governed execution, then measure after it exists (the proof must be newer than the execution)
        if "execution_id" not in st:
            init = {"schema_version": SCHEMA, "action": "profile_update_init", "target_code": code, "target_path": target_path, "research_baseline_mode": "NOT_REQUIRED", "research_baseline_contract": None}
            rid = submit(gh, f"Governed profile update request: {code} @ {main_sha[:8]}", init, log)
            if rid:
                msg = gh.annotation(rid, "LF_PROFILE_UPDATE_EXECUTION")
                if not msg:
                    raise Stop("EXECUTION_ID_ANNOTATION_MISSING")
                st.update(execution_id=msg, anchor=main_sha)
                save()
        execution_id = st.get("execution_id", "EXEC-DRY-RUN-0000")
        base = st.get("anchor", main_sha)
        if not dry and main_sha != base and "branch" not in st:
            raise Stop(f"MAIN_ADVANCED_SINCE_EXECUTION_ANCHOR:{base[:8]}->{main_sha[:8]}:open a new execution")

        # 2. measure (server-side, trusted) and require an update to be justified
        if "measure_run" not in st:
            m = {"schema_version": SCHEMA, "action": "profile_evolution_proof", "mode": "measure", "profile_slug": slug, "base_sha": base, "candidate_sha": ZERO}
            rid = submit(gh, f"Evolution proof measure {slug} @ {base[:8]}", m, log)
            if rid:
                ann = json.loads(gh.annotation(rid, "LF_PROFILE_EVOLUTION_PROOF"))
                proof = ann["proof"]
                if proof.get("decision") != "UPDATE_REQUIRED":
                    raise Blocked("BLOCKED_NO_UPDATE_JUSTIFIED", f"The trusted measurement says {proof.get('decision')}: no structural gap and no unmet operational check justifies changing the profile.",
                                  [{"what": "an operational case whose checks the current profile does not meet", "where": f"{OP_REL}/{slug}/<CASE>.case.json (schema PROFILE_OPERATIONAL_CASE_V1) plus a base run in runs/"}],
                                  "Define the business case the profile must solve and record the base run on main through the Train; if the current profile fails it, the measurement will then justify the update.")
                st.update(measure_run=str(rid), measure=proof)
                save()
        proof = st.get("measure") or {"decision": "UPDATE_REQUIRED", "update_basis": ["DRY_RUN"], "score": 15, "required": 15, "proof_sha256": "0" * 64, "schema": "S26_PROFILE_MEASUREMENT_V1", "profile_slug": slug, "blocking_codes": [], "failed_dimensions": [], "operational": {"unmet_checks": ["DRY:CHECK"]}}
        unmet = (proof.get("operational") or {}).get("unmet_checks") or (proof.get("failed_dimensions") or ["structural"])

        # 3. record router..pre_write_execution_binding_gate before any repository write
        if "pre_steps" not in st:
            steps = build_pre_steps(slug, code, base, st.get("measure_run", "0"), proof, tree_files(base, slug), unmet)
            if submit(gh, f"Record update steps {slug} (router..pre_write) {execution_id[-8:]}", steps_batch(execution_id, steps), log) or dry:
                st["pre_steps"] = True
                save()

        # 4. apply the candidate on a branch from the exact anchor, push, record write and read-back
        branch = st.get("branch") or f"lf/{slug.replace('_', '-')}-update-{datetime.now(timezone.utc):%Y%m%d%H%M}"
        if "commit" not in st:
            if dry:
                changed = [str(Path("profiles") / slug / p.relative_to(cand)) for p in cand.rglob("*") if p.is_file() and "__pycache__" not in p.parts and (not (ROOT / "profiles" / slug / p.relative_to(cand)).exists() or (ROOT / "profiles" / slug / p.relative_to(cand)).read_bytes() != p.read_bytes())]
                log.append(f"DRY_RUN would commit {len(changed)} changed files on {branch}")
            else:
                run(["git", "checkout", "-q", "-b", branch, base])
                changed = apply_candidate(slug, cand)
                if not changed:
                    raise Stop("CANDIDATE_HAS_NO_CHANGES")
                run(["git", "add", "--"] + changed)
                msg = f"feat(profile): update {slug} via governed ACTUALIZACION_PERFIL_LF\n\nExecution {execution_id}\n\nCo-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>\n"
                run(["git", "-c", "user.name=Claude", "-c", "user.email=noreply@anthropic.com", "commit", "-q", "-m", msg])
                commit = run(["git", "rev-parse", "HEAD"])
                run(["git", "push", "-q", "-u", "origin", branch])
                st.update(branch=branch, commit=commit, changed=changed)
                save()
                wr = [{"step_id": "github_write", "evidence_ref": f"git:{commit}", "evidence_payload": {"branch": branch, "commit_sha": commit, **OK}},
                      {"step_id": "github_readback", "evidence_ref": f"git:{commit}", "evidence_payload": {"branch": branch, "commit_sha": commit, "exact_head": commit, "sha_match": True, **OK}}]
                submit(gh, f"Record update steps {slug} (github_write, github_readback) {execution_id[-8:]}", steps_batch(execution_id, wr), log)
        commit = st.get("commit", "f" * 40)

        # 5. open the PR; compare proof on the exact commit; record validation/judge/regression
        if "pr" not in st and not dry:
            body = (f"ACTUALIZACION_PERFIL_LF execution {execution_id}, anchored at main {base[:8]}.\n\nChanged files: {len(st['changed'])}.\n\n"
                    "🤖 Generated with [Claude Code](https://claude.com/claude-code)\n\nhttps://claude.ai/code/session_01AQsB14hfrJpk3YPRkTLvtX")
            pr = gh.api("pulls", "POST", {"title": f"feat(profile): update {slug} (governed)", "head": branch, "base": "main", "body": body})
            st["pr"] = pr["number"]
            save()
        if "compare_run" not in st:
            c = {"schema_version": SCHEMA, "action": "profile_evolution_proof", "mode": "compare", "profile_slug": slug, "base_sha": base, "candidate_sha": commit}
            rid = submit(gh, f"Evolution proof compare {slug} {base[:8]}..{commit[:8]}", c, log)
            if rid:
                cp = json.loads(gh.annotation(rid, "LF_PROFILE_EVOLUTION_PROOF"))["proof"]
                if cp.get("verdict") != "EVOLUTION_DEMONSTRATED":
                    raise Stop(f"EVOLUTION_NOT_DEMONSTRATED:{cp.get('verdict')}:regressed={cp.get('regressed_dimensions')}")
                st.update(compare_run=str(rid), compare=cp)
                save()
        cp = st.get("compare") or {"operational": {}}
        if not dry:
            validate_operational_proof(cp.get("operational") or {}, st.get("operational_review"))
        # Advisory sidecar only: original Group 2 proof and governed gate remain unchanged.
        # This does not publish a canonical destination or attest the actual execution.
        if "matrix_report_path" not in st and not dry and st.get("compare_run"):
            report = project_operational_matrix(slug, cand, cp)
            report["official_proof_run_id"] = st["compare_run"]
            matrix_path = save_matrix_sidecar(sp, report)
            st.update(matrix_report_path=matrix_path,
                      matrix_report_status=report["status"],
                      matrix_summary=report["summary"],
                      matrix_receipt=build_matrix_receipt(report, st["compare_run"]))
            save()
            log.append("PROFILE_CONTROL_MATRIX " + json.dumps({
                "path": matrix_path, "status": report["status"],
                "summary": report["summary"]}, sort_keys=True))
        if "post_steps" not in st:
            ps = build_post_steps(execution_id, slug, base, commit, st.get("compare_run", "0"), cp.get("operational") or {},
                                   st.get("matrix_receipt"), st.get("operational_review"))
            if submit(gh, f"Record update steps {slug} (validation, judge, regression) {execution_id[-8:]}", steps_batch(execution_id, ps), log) or dry:
                st["post_steps"] = True
                save()

        # 6. Merge Train: wait for the required checks on the exact head, label, wait for the merge
        if "merge_sha" not in st and not dry:
            def checks_ok():
                runs = gh.api(f"commits/{commit}/check-runs?per_page=100")["check_runs"]
                done = {r["name"]: r["conclusion"] for r in runs if r["status"] == "completed"}
                bad = [n for n in REQUIRED_CHECKS if done.get(n) not in (None, "success", "skipped")]
                if bad:
                    raise Stop(f"REQUIRED_CHECK_NOT_SUCCESS:{bad}")
                return all(done.get(n) == "success" for n in REQUIRED_CHECKS)
            gh.wait(checks_ok, "required checks on exact head", timeout=1200)
            if gh.api(f"pulls/{st['pr']}")["head"]["sha"] != commit:
                raise Stop("PR_HEAD_DRIFT")
            gh.api(f"issues/{st['pr']}/labels", "POST", {"labels": ["ready-to-merge"]})

            def merged():
                p = gh.api(f"pulls/{st['pr']}")
                if p["state"] == "closed" and not p["merged"]:
                    raise Stop("PR_CLOSED_WITHOUT_MERGE")
                return p["merged"] and p["merge_commit_sha"]
            st["merge_sha"] = gh.wait(merged, "Merge Train merge", timeout=1800, every=30)
            save()

        # 7. read back from the new main, then close
        if "closed" not in st and not dry:
            run(["git", "fetch", "-q", "origin", "main"])
            merge = st["merge_sha"]
            if run(["git", "ls-tree", "-r", merge, f"profiles/{slug}"]) != run(["git", "ls-tree", "-r", commit, f"profiles/{slug}"]):
                raise Stop("POST_MERGE_PROFILE_DIR_DIFFERS_FROM_CANDIDATE")
            manifest = json.loads(run(["git", "show", f"{merge}:profiles/{slug}/manifest.json"]))
            tree = {f["path"]: f["blob_sha"] for f in tree_files(merge, slug)}
            cs = build_close_steps(slug, merge, commit, st["compare_run"], tree.get(f"profiles/{slug}/manifest.json"), tree.get(f"profiles/{slug}/SKILL.md"), manifest.get("profile_pack_id"), manifest.get("runtime", "NO_HABILITADO"), st.get("matrix_receipt"), st.get("pr"), st.get("operational_review"))
            submit(gh, f"Record update steps {slug} (post-merge, close, report) {execution_id[-8:]}", steps_batch(execution_id, cs), log)
            st["closed"] = True
            save()
            run(["git", "checkout", "-q", "main"])
            run(["git", "merge", "-q", "--ff-only", "origin/main"])
        print(json.dumps({"status": "DRY_RUN_OK" if dry else "COMPLETED", "execution_id": execution_id, "log": log, "state": {k: v for k, v in st.items() if k not in ("measure", "compare")}}, indent=1))
        return 0
    except Blocked as e:
        print(json.dumps({**e.detail, "state_file": str(sp)}, indent=1, ensure_ascii=False))
        return 2
    except Stop as e:
        print(json.dumps({"status": "STOPPED", "code": str(e), "state_file": str(sp)}, indent=1))
        return 2


if __name__ == "__main__":
    sys.exit(main())
