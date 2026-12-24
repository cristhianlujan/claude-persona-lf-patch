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
import re
import io
import json
import runpy
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path

# Insert into the existing Profile Updater runner. Only invoked on a stale first
# step in the existing governed batch workflow. The batch recorder is unchanged.
import json
import os
import sys
import urllib.error
import urllib.request

_UPDATE_RESUME_METHOD = "GITHUB_ACTIONS_OIDC_EXACT_PROFILE_UPDATE_V1"
_UPDATE_RESUME_ENDPOINT = "https://mhwmirqcgxxukpctffuv.supabase.co/functions/v1/lf-profile-creator-governance-caller-v1"


def resume_interrupted_batch(request, failure, call):
    """Reconcile a proven clean prefix once, then submit only the pending suffix.

    No new run, no writes to previous steps, no bypass of the batch recorder.
    call(payload) -> (HTTP status, response). The original caller is authoritative.
    """
    execution_id = request.get("execution_id")
    steps = request.get("steps")
    def blocked(code):
        return {"outcome": "BLOCKED", "code": code, "execution_id": execution_id}
    def exact_caller(reply):
        return (isinstance(reply, dict) and reply.get("execution_id") == execution_id
                and (reply.get("caller") or {}).get("method") == _UPDATE_RESUME_METHOD)
    if (request.get("action") != "profile_operation_record_batch_v1" or not execution_id
            or not isinstance(steps, list) or not steps or not all(isinstance(s, dict) for s in steps)):
        return blocked("UPDATE_RESUME_REQUEST_INVALID")
    ids = [s.get("step_id") for s in steps]
    if any(not isinstance(s, str) or not s for s in ids) or len(set(ids)) != len(ids):
        return blocked("UPDATE_RESUME_STEP_IDS_INVALID")
    if (not exact_caller(failure) or failure.get("code") != "PROFILE_OPERATION_BATCH_STEP_NOT_CURRENT"
            or failure.get("recorded_count") != 0 or failure.get("requested_count") != len(steps)
            or failure.get("blocked_step_id") != ids[0]):
        return blocked("UPDATE_RESUME_NOT_A_STALE_PREFIX")
    status, reply = call({"action": "profile_operation_next_step_v1", "execution_id": execution_id})
    if (status != 200 or not isinstance(reply, dict)
            or (reply.get("caller") or {}).get("method") != _UPDATE_RESUME_METHOD):
        return blocked("UPDATE_RESUME_CURSOR_READ_FAILED")
    inner = reply.get("result") or {}
    view = inner.get("snapshot") or {}
    if (inner.get("execution_id") != execution_id or view.get("operation_code") != "ACTUALIZACION_PERFIL_LF"
            or reply.get("outcome") not in ("NEXT_STEP_RESOLVED", "NO_REQUIRED_STEP_REMAINING")):
        return blocked("UPDATE_RESUME_CURSOR_IDENTITY_MISMATCH")
    next_step = view.get("next_step")
    remaining = view.get("remaining_required_count")
    if (type(remaining) is not int or remaining < 0 or (next_step is None) != (remaining == 0)
            or (next_step is not None and (not isinstance(next_step, dict) or not isinstance(next_step.get("step_id"), str)
                                           or type(next_step.get("execution_order")) is not int))):
        return blocked("UPDATE_RESUME_CURSOR_INVALID")
    clean = view.get("verified_clean_step_refs")
    if not isinstance(clean, dict):
        return blocked("UPDATE_RESUME_VERIFIED_READBACK_UNAVAILABLE")
    next_id = next_step.get("step_id") if next_step else None
    # Only reconcile a contiguous prefix of the submitted batch. No traversal of
    # the operation's earlier steps, and no second read to walk that history.
    prefix = ids.index(next_id) if next_id in ids else len(ids)
    if prefix == 0:
        return blocked("UPDATE_RESUME_CURSOR_CHANGED_RETRY_NORMALLY")
    last_order = -1
    for item in steps[:prefix]:
        row = clean.get(item["step_id"])
        if (not isinstance(row, dict) or not isinstance(item.get("evidence_ref"), str)
                or not item["evidence_ref"] or row.get("evidence_ref") != item["evidence_ref"]
                or type(row.get("execution_order")) is not int or row["execution_order"] <= last_order
                or (next_step and row["execution_order"] >= next_step["execution_order"])):
            return blocked("UPDATE_RESUME_PREFIX_NOT_VERIFIED")
        last_order = row["execution_order"]
    suffix = steps[prefix:]
    if any(item["step_id"] in clean for item in suffix):
        return blocked("UPDATE_RESUME_NONCONTIGUOUS_PREFIX")
    if suffix:
        if view.get("execution_status") != "IN_PROGRESS":
            return blocked("UPDATE_RESUME_EXECUTION_NOT_OPEN")
        status, result = call({**request, "steps": suffix})
        if (status != 200 or not exact_caller(result) or result.get("outcome") != "BATCH_RECORDED"
                or result.get("recorded_count") != len(suffix) or result.get("requested_count") != len(suffix)
                or result.get("blocked_step_id") is not None):
            # Preserve a real rejection if present; no speculative retries.
            return blocked((result or {}).get("code") or "UPDATE_RESUME_SUFFIX_NOT_CONFIRMED")
        receipts = result.get("receipts")
        if not isinstance(receipts, list) or [r.get("step_id") for r in receipts] != ids[prefix:]:
            return blocked("UPDATE_RESUME_SUFFIX_RECEIPTS_MISMATCH")
        if any(r.get("outcome") != "STEP_RECORDED" or r.get("operation_code") != "ACTUALIZACION_PERFIL_LF" for r in receipts):
            return blocked("UPDATE_RESUME_SUFFIX_RECEIPTS_INVALID")
    else:
        receipts = []
    return {"outcome": "BATCH_RECONCILED", "execution_id": execution_id, "caller": reply["caller"],
            "recorded_count": len(suffix), "reconciled_count": prefix, "requested_count": len(steps),
            "blocked_step_id": None,
            "reconciled_step_ids": ids[:prefix], "receipts": receipts}


def _resume_batch_cli(request_file, failure_file):
    token = os.environ.get("OIDC_TOKEN")
    if not token:
        raise SystemExit("UPDATE_RESUME_OIDC_REQUIRED")
    def call(payload):
        req = urllib.request.Request(_UPDATE_RESUME_ENDPOINT, method="POST", data=json.dumps(payload).encode(),
                headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=60) as response:
                return response.status, json.load(response)
        except urllib.error.HTTPError as exc:
            try:
                return exc.code, json.load(exc)
            except (OSError, ValueError):
                return exc.code, {}
        except (OSError, ValueError, TimeoutError):
            return 0, {}
    with open(request_file, encoding="utf-8") as f:
        request = json.load(f)
    with open(failure_file, encoding="utf-8") as f:
        failure = json.load(f)
    result = resume_interrupted_batch(request, failure, call)
    print(json.dumps(result, separators=(",", ":")))
    return 0 if result["outcome"] == "BATCH_RECONCILED" else 2


if __name__ == "__main__" and sys.argv[1:2] == ["--resume-interrupted-batch"]:
    if len(sys.argv) != 4:
        raise SystemExit("UPDATE_RESUME_ARGUMENTS_INVALID")
    sys.exit(_resume_batch_cli(sys.argv[2], sys.argv[3]))


ROOT = Path(__file__).resolve().parents[1]
DISPATCH = runpy.run_path(str(ROOT / "scripts" / "lf_profile_update_issue_dispatch.py"), run_name="runner_validate")
OPERATIONAL = runpy.run_path(str(ROOT / "skills" / "profile_creator" / "validators" / "operational_coverage_v1.py"), run_name="runner_operational")
MATRIX = runpy.run_path(str(ROOT / "skills" / "profile_creator" / "validators" / "operational_control_matrix_v1.py"), run_name="runner_matrix")
OP_REL = "skills/profile_creator/operational_cases"
SCHEMA = "LF_PROFILE_UPDATE_REQUEST_V1"
LABEL = "lf-profile-update-governed"
CALLER_WF = "lf-customer-profile-creator-governance-caller.yml"
PROOF_WF = "lf-profile-evolution-proof.yml"
PROFILE_LABEL, PROFILE_WF = "lf-profile-resume-governed", "lf-edge-deploy-credential-readback.yml"
PARENT_RE = r"EXEC-PROFILE-GATE2-[A-Za-z0-9]{8,64}"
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


def submit(gh, title, body, state_log, exact_native=False):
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
        for candidate in runs:
            if candidate.get("status") != "completed":
                continue
            if body["action"] == "profile_evolution_proof":
                title = " ".join(["profile-evolution-proof", *(str(body.get(k) or "") for k in ("mode", "profile_slug", "base_sha", "candidate_sha"))]).strip()
                if candidate.get("display_title", "").strip() == title and candidate.get("head_branch") == "main":
                    return candidate
            elif body["action"] == "profile_update_record_batch":
                if native_run_request_matches(gh, candidate["id"], body):
                    return candidate
        return None

    r = gh.wait(new_run, f"dispatched run for issue {issue['number']}", timeout=600)
    if r["conclusion"] != "success":
        info = gh.annotation(r["id"], "LF_PROFILE_UPDATE_BATCH")
        raise Stop(f"GOVERNED_RUN_FAILED:{body['action']}:run={r['id']}:{info}")
    if exact_native and body["action"] == "profile_update_record_batch" and not verify_native_run(gh, r["id"], body):
        raise Stop(f"NATIVE_UPDATE_RECEIPT_NOT_VERIFIED:{r['id']}")
    return r["id"]


def open_child(gh, parent, code, target_path, state_log, skill="PROFILE_UPDATE_APPLY"):
    """Abre la operación como hija de una ejecución de perfil con autoridad; una misma madre sirve a varios perfiles."""
    import re
    if not parent and not gh.dry:
        raise Blocked("BLOCKED_PARENT_EXECUTION_REQUIRED",
                      "ACTUALIZACION_PERFIL_LF only opens as the child of a profile execution whose profile holds that authority.",
                      [{"what": "an EJECUCION_PERFIL_LF still IN_PROGRESS", "where": "public.lf_profile_write_authority_v1 names the authorized profiles"}],
                      "Start that profile through the Router and pass its id with --parent-execution. Several updates can share it.")
    if parent and not re.fullmatch(PARENT_RE, parent):
        raise Stop("PARENT_EXECUTION_ID_INVALID")
    if gh.dry:
        state_log.append(f"DRY_RUN would open {code} as a child of {parent or 'a profile execution (--parent-execution)'}")
        return None
    body = {"schema_version": "LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1", "execution_id": parent, "skill_code": skill,
            "input": {"target_code": code, "target_path": target_path}}
    title = f"{skill} {code} {parent[-8:]} {datetime.now(timezone.utc):%Y%m%d%H%M%S}"
    issue = gh.api("issues", "POST", {"title": title, "body": json.dumps(body, separators=(",", ":"))})
    gh.api(f"issues/{issue['number']}/labels", "POST", {"labels": [PROFILE_LABEL]})

    def finished():
        runs = gh.api(f"actions/workflows/{PROFILE_WF}/runs?event=issues&per_page=30")["workflow_runs"]
        return next((r for r in runs if r["display_title"] == title and r["status"] == "completed" and r["conclusion"] != "skipped"), None)
    done = gh.wait(finished, f"child opening for issue {issue['number']}", timeout=600)
    for job in gh.api(f"actions/runs/{done['id']}/jobs")["jobs"]:
        if job["conclusion"] == "skipped":
            continue
        reply = child_reply(run(["gh", "api", f"repos/{gh.repo}/actions/jobs/{job['id']}/logs"]), parent, skill)
        if reply:
            child = (reply.get("result") or {}).get("child_execution_id")
            if reply.get("outcome") != "SKILL_INVOKED" or not child:
                raise Stop(f"CHILD_UPDATE_NOT_OPENED:{reply.get('code')}:{str(reply.get('detail'))[:300]}:run={done['id']}")
            return child
    raise Stop(f"CHILD_UPDATE_RECEIPT_MISSING:run={done['id']}")


def child_reply(log, parent, skill="PROFILE_UPDATE_APPLY"):
    """La última respuesta de esa ejecución: el registro también trae las pruebas del propio flujo."""
    found = None
    for line in log.splitlines():
        at = line.find('{"phase": "PROFILE_SKILL_INVOKE"')
        if at >= 0:
            try:
                value = json.JSONDecoder().raw_decode(line[at:])[0]
            except ValueError:
                continue
            if value.get("execution_id") == parent and value.get("skill_code") == skill:
                found = value
    return found


def steps_batch(execution_id, steps):
    return {"schema_version": SCHEMA, "action": "profile_update_record_batch", "execution_id": execution_id, "steps": steps}


def measured_patch_request(code, slug, candidate, files):
    """Offer an intent for any update. The live catalog, contract and pins decide eligibility."""
    if not code or not re.fullmatch(r"[a-z0-9][a-z0-9_]*", slug):
        return None
    baseline = {row["path"]: row["blob_sha"] for row in files}
    changes = []
    for src in sorted(candidate.rglob("*")):
        if not src.is_file() or "__pycache__" in src.parts:
            continue
        key = "profiles/" + slug + "/" + src.relative_to(candidate).as_posix()
        data = src.read_bytes()
        blob = hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
        if blob != baseline.get(key):
            changes.append([key, hashlib.sha256(data).hexdigest()])
    if not changes:
        return None
    identity = json.dumps([code, slug, changes], separators=(",", ":"), ensure_ascii=False)
    return {"mode": "MEASURED_PATCH_V1", "patch_sha256": hashlib.sha256(identity.encode()).hexdigest()}


def build_pre_steps(slug, code, main, measure_run, proof, files, unmet, measured_patch=None, bound=None):
    ref = f"actions:profile-evolution-proof:{measure_run}"
    keep = {k: proof[k] for k in ("score", "schema", "decision", "required", "profile_slug", "proof_sha256", "blocking_codes", "failed_dimensions") if k in proof}
    keep["update_basis"] = proof.get("update_basis")
    bound = bound or main
    moved = bound != main
    return [
        {"step_id": "router", "evidence_ref": "router:ACT-0001:PROFILE_UPDATE", "evidence_payload": {"action": "PROFILE_UPDATE", "router_read": True, "operation_code": "ACTUALIZACION_PERFIL_LF", **OK}},
        {"step_id": "profile_resolve", "evidence_ref": f"catalog:{code}", "evidence_payload": {"repo_path": f"profiles/{slug}/SKILL.md", "profile_slug": slug, "codigo_activo": code, "exact_profile_resolved": True, **OK}},
        {"step_id": "baseline_read", "evidence_ref": f"git:{main}", "evidence_payload": {"baseline_files": files, "baseline_revision": main, "before_evidence": {"source": "git ls-tree origin/main", "file_count": len(files)}, **OK}},
        {"step_id": "method_selection", "evidence_ref": ref, "evidence_payload": {**({"measured_patch": measured_patch} if measured_patch else {}), "proof": keep, "proof_mode": "measure", "proof_run_id": measure_run, "baseline_proof_run_id": measure_run, "profile_slug": slug, "source_head_sha": main, "selected_methods": [], "selector_version": "1.0.0", "assessment_source": "ACTIONS_EVOLUTION_PROOF", "mini_judge_code": "JUDGE-PE10-V02-METHOD-SELECTION", "assertions_checked": ["verified_assessment", "qualified_method_receipts_or_reasoned_empty", "current_selector", "method_execution_permitted_false"], "hard_fails_checked": [], "method_execution_permitted": False, "no_additional_method_needed": True, "empty_selection_reason": f"Measurer reports {proof.get('decision')} by {proof.get('update_basis')}; {len(unmet)} bound operational checks unmet. Addressed by direct edits to the profile; no qualified method needed.", **OK}},
        {"step_id": "evolution_decision", "evidence_ref": ref, "evidence_payload": {"decision": "UPDATE", "evolution_mode": "PATCH", "profile_slug": slug, "source_head_sha": main, "mini_judge_code": "JUDGE-PE10-V02-EVOLUTION-DECISION", "assertions_checked": ["verified_assessment", "clean_method_selection", "typed_decision_mode", "frozen_route_consistency"], "hard_fails_checked": [], "github_write_permitted": False, "decision_evidence_ref": ref, **OK}},
        {"step_id": "change_scope", "evidence_ref": ref, "evidence_payload": {"measured_worker": measured_patch["mode"], **OK} if measured_patch else {"defect": f"{len(unmet)} trusted operational checks unmet: " + ", ".join(unmet)[:600], "root_cause": "Derived from the unmet operational checks of the measurer; see candidate diff.", "minimal_patch_scope": [f"profiles/{slug}/** (candidate authored in the native chat)"], "preserved_constraints": ["profile identity and runtime state unchanged", "S26 structural score must not regress", "no promotion or runtime activation"], **OK}},
        {"step_id": "regression_plan", "evidence_ref": ref, "evidence_payload": {"measured_worker": measured_patch["mode"], **OK} if measured_patch else {"holdout": "Compare proof on the exact candidate commit: S26 with no regressed dimension plus operational coverage bound to the exact profile trees.", "negative_cases": ["a bound operational check that passed on base must still pass on candidate"], "positive_cases": [f"unmet checks become met: {', '.join(unmet)[:400]}"], "adversarial_cases": ["compare proof must show no regressed S26 dimension and no regressed operational check"], **OK}},
        {"step_id": "pre_write_execution_binding_gate", "evidence_ref": f"git:{bound}", "evidence_payload": {"write_plan": f"Single commit descending from bound revision {bound[:8]}; only files under profiles/{slug}.", "target_code": code, "target_path": f"profiles/{slug}/SKILL.md", "bound_revision": {"revision_sha": bound}, "rebind_performed": moved, "reread_performed": moved, **({"rebound_from_revision": main} if moved else {}), "execution_bound_to_target_before_change": True, "pre_write_gate_passed": True, "baseline_revision_observed": main, **OK}},
    ]


def build_post_steps(execution_id, slug, base, commit, compare_run, op, matrix_receipt=None):
    ev = f"actions-run:{compare_run}"
    pending = op.get("semantic_pending") or []
    limits = ["SAME_CONTEXT_NON_INDEPENDENT: review bound to this candidate and the evidence below",
              "operational evidence is one run per profile tree without attestation",
              f"{len(pending)} semantic checks are pending and were not evaluated",
              "the profile keeps its runtime state; enabling is a separate governed transition"]
    return [
        {"step_id": "deterministic_validation", "evidence_ref": ev, "evidence_payload": {"proof_mode": "compare", "proof_run_id": compare_run, "evolution_proof_run_id": compare_run, "validator_result": "PASS", "negative_regressions": [], "malformed_input_result": "PASS_S26_NO_DIMENSION_REGRESSED_ON_CANDIDATE", "mini_judge_code": JUDGE, **OK}},
        {"step_id": "semantic_judge", "evidence_ref": f"review:self:{commit}", "evidence_payload": {"independent": False, "review_mode": "SAME_CONTEXT_NON_INDEPENDENT", "independence_claimed": False, "semantic_judge_result": "PASS_SELF_REVIEW_NOT_INDEPENDENT", "review_scope": f"Diff of the candidate commit under profiles/{slug}, reviewed by its author.", "known_limits": limits, "authority_checks": ["identity and runtime state preserved", "no router or card files in diff"], "router_direct_consistency": "PASS_NO_ROUTING_CHANGE_DIFF_LIMITED_TO_PROFILE_PACKAGE", "mini_judge_code": JUDGE, **OK}},
        {"step_id": "regression_after", "evidence_ref": ev, "evidence_payload": {"holdout_result": f"PASS_OPERATIONAL_{op.get('base_passed')}_OF_{op.get('checks_total')}_TO_{op.get('candidate_passed')}_OF_{op.get('checks_total')}_NO_CHECK_REGRESSED", "adversarial_result": "PASS_S26_NO_DIMENSION_REGRESSED", "before_after_matrix": {"source": "S26_PROFILE_EVOLUTION_PROOF_V1", "base_sha": base, "candidate_sha": commit, "operational_checks_before": op.get("base_passed"), "operational_checks_after": op.get("candidate_passed"), "operational_checks_total": op.get("checks_total"),
            **({"control_matrix": matrix_receipt} if matrix_receipt else {})}, "mini_judge_code": JUDGE, **OK}},
    ]


def build_close_steps(slug, merge, commit, compare_run, manifest_sha, entry_sha, pack_id, runtime, matrix_receipt=None, pr_number=None):
    return [
        {"step_id": "post_merge_reconcile", "evidence_ref": f"git:{merge}", "evidence_payload": {"merge_sha": merge, "pr_number": pr_number, "manifest_sha": manifest_sha, "entrypoint_sha": entry_sha, "profile_pack_id": pack_id, "runtime_state_before": runtime, "runtime_state_after": runtime, "automatic_impact_preserved": True, "operational_state_preserved": True, "reconciliation_disposition": f"MERGED_VIA_MERGE_TRAIN_PROFILE_DIR_IDENTICAL_TO_CANDIDATE_{commit[:8]}", "next_gate": "governed renewal and runtime transition (not executed)", "mini_judge_code": JUDGE, **OK}},
        {"step_id": "close", "evidence_ref": f"git:{merge}", "evidence_payload": {"open_blockers": [], "no_auto_promotion": True, "runtime_unchanged": True, "all_required_steps_clean": True, "mini_judge_code": JUDGE, **OK}},
        {"step_id": "report_output", "evidence_ref": f"actions:{compare_run}", "evidence_payload": {"result": f"UPDATED_{slug}", "exact_head": commit, "evidence_refs": [f"actions:{compare_run}"], "open_blockers": [],
            **({"control_matrix_report": matrix_receipt} if matrix_receipt else {}),
            "next_gate": "governed renewal and runtime transition (not executed)", "mini_judge_code": JUDGE, **OK}},
    ]


def current_anchor(slug, base):
    """main avanza mientras se mide. Si el perfil sigue igual, la misma ejecución continúa sobre el main vigente."""
    run(["git", "fetch", "-q", "origin", "main"])
    main = run(["git", "rev-parse", "origin/main"])
    if main != base and len({run(["git", "rev-parse", f"{ref}:profiles/{slug}"]) for ref in (base, main)}) != 1:
        raise Stop(f"PROFILE_CHANGED_IN_MAIN_SINCE_EXECUTION_ANCHOR:{base[:8]}->{main[:8]}:open a new execution")
    return main


def pack_identity(slug, tree, read):
    """Identidad del paquete: el manifiesto o, en los paquetes anteriores que no lo tienen, la que declara su SKILL.md."""
    path = f"profiles/{slug}/manifest.json"
    if path in tree:
        return json.loads(read(path))
    found = re.search(r"^Profile Pack ID:\s*(\S+)", read(f"profiles/{slug}/SKILL.md"), re.M)
    if not found:
        raise Stop("PROFILE_PACK_ID_UNDECLARED")
    return {"profile_pack_id": found.group(1)}


def continuity_readback(slug, base, candidate, merge):
    """Compare the complete profile subtree at close, including modes and deletions."""
    path = f"profiles/{slug}"
    main = run(["git", "rev-parse", "origin/main"])
    trees = {name: run(["git", "rev-parse", "--verify", f"{ref}:{path}"])
             for name, ref in (("baseline", base), ("candidate", candidate),
                               ("merged", merge), ("current", main))}
    failures = []
    if trees["merged"] != trees["candidate"]:
        failures.append("POST_MERGE_PROFILE_DIR_DIFFERS_FROM_CANDIDATE")
    if trees["current"] != trees["merged"]:
        failures.append("PROFILE_MAIN_MOVED_REBIND_CURRENT_PROFILE_BEFORE_CLOSE")
    changed = run(["git", "diff", "--no-renames", "--name-only", "-z", base, merge, "--", path])
    return {"trees": trees, "observed_main": main,
            "changed_paths": changed.rstrip("\0").split("\0") if changed else [],
            "failures": failures}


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


def plan_missing(slug, cases, runs, base_tree, cand_tree, expansion=None):
    """Pure evidence preflight: only a matching native ADAPT request may waive a new-case baseline."""
    missing = []
    for case_id in sorted(cases):
        bound_base = any(r["case_id"] == case_id and r["profile_tree_sha256"] == base_tree for r in runs)
        bound_candidate = any(r["case_id"] == case_id and r["profile_tree_sha256"] == cand_tree for r in runs)
        if expansion is not None:
            if case_id == expansion["case_id"]:
                # New responsibility: candidate proof only; never create a fictitious base failure.
                required = (("CANDIDATE", cand_tree),)
            elif not bound_base and not bound_candidate:
                # Historical unknown stays unknown; native regression review must resolve applicable obligations.
                continue
            else:
                required = (("BASE", base_tree), ("CANDIDATE", cand_tree))
        else:
            required = (("BASE", base_tree), ("CANDIDATE", cand_tree))
        for label, tree in required:
            if not any(r["case_id"] == case_id and r["profile_tree_sha256"] == tree for r in runs):
                missing.append({"case_id": case_id, "side": label, "what": f"{label} run of case {case_id}", "where": f"{OP_REL}/{slug}/runs/RUN-{case_id}-{label}-<yyyymmdd>.json",
                                "bind_to": {"profile_tree_sha256": tree}, "required_fields": RUN_FIELDS})
    return missing


def gather_operational(slug, cand_dir):
    """Read the trusted cases/runs and profile tree from origin/main; compute the tree the update would produce."""
    tmp = Path(tempfile.mkdtemp(prefix="lf_op_"))
    paths = [f"profiles/{slug}"]
    if run(["git", "ls-tree", "-r", "--name-only", "origin/main", f"{OP_REL}/{slug}"]):
        paths.append(f"{OP_REL}/{slug}")
    data = subprocess.run(["git", "archive", "origin/main", *paths], capture_output=True, cwd=ROOT)
    if data.returncode != 0:
        raise Stop("COMMAND_FAILED:git archive:" + data.stderr.decode()[:200])
    tarfile.open(fileobj=io.BytesIO(data.stdout)).extractall(tmp)
    base = tmp / "profiles" / slug
    base_tree = OPERATIONAL["tree_sha256"](base)
    overlay = tmp / "overlay"
    shutil.copytree(base, overlay)
    for src in cand_dir.rglob("*"):
        if src.is_file() and "__pycache__" not in src.parts:
            t = overlay / src.relative_to(cand_dir)
            t.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(src, t)
    cand_tree = OPERATIONAL["tree_sha256"](overlay)
    cases, problems = OPERATIONAL["load_cases"](tmp / OP_REL, slug)
    runs, rejected = OPERATIONAL["load_runs"](tmp / OP_REL, slug, cases)
    shutil.rmtree(tmp, ignore_errors=True)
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


def preflight_operational(slug, cand_dir, native_plan=None, capture_pending=False):
    cases, runs, base_tree, cand_tree, problems = gather_operational(slug, cand_dir)
    if cand_tree == base_tree:
        raise Blocked("BLOCKED_CANDIDATE_EQUALS_CURRENT_PROFILE", "The candidate does not change the profile on main, so there is nothing to update.",
                      [{"what": "a candidate that differs from profiles/" + slug, "where": "--candidate-dir"}],
                      "Edit the candidate directory so it contains the change, then rerun.")
    if not cases:
        return {"operational_cases": 0, "note": "no operational case defined: only a structural (S26) gap can justify an update"}
    # Native review is input, not authorization. Step 37 is always admitted by
    # the existing server, with its original parent / request / baseline checks.
    pending_expansion = [
        d for cid, case in sorted(cases.items())
        if not any(r["case_id"] == cid and r["profile_tree_sha256"] == base_tree for r in runs)
        and (d := OPERATIONAL["scope_expansion_declaration"](case, base_tree)) is not None
    ]
    expansion = None
    if pending_expansion:
        review = native_plan and native_plan["decision"].get("scope_expansion_review")
        if (not native_plan or native_plan["mode"] != "ADAPT" or len(pending_expansion) != 1
                or not isinstance(review, dict)
                or any(review.get(k) != pending_expansion[0][k]
                       for k in ("case_id", "case_sha256", "request_sha256"))
                or pending_expansion[0]["target_code"] != native_plan["target_code"]):
            raise Blocked("BLOCKED_SCOPE_EXPANSION_REVIEW_REQUIRED",
                          "New responsibility requires the exact native review and existing governed child.",
                          pending_expansion,
                          "Supply the actual step 37 ADAPT evidence through --native-plan; the server must admit it.")
        expansion = pending_expansion[0]
    elif native_plan and native_plan["decision"].get("scope_expansion_review") is not None:
        raise Stop("NATIVE_SCOPE_EXPANSION_SOURCE_MISSING_OR_STALE")
    if native_plan and problems:
        raise Blocked("BLOCKED_OPERATIONAL_SOURCE_INVALID", "Trusted case or run files are invalid.",
                      problems, "Repair the exact evidence source; do not fabricate a run.")
    missing = plan_missing(slug, cases, runs, base_tree, cand_tree, expansion)
    if missing and not capture_pending:
        raise Blocked("BLOCKED_MISSING_OPERATIONAL_RUNS",
                      "The applicable operational cases need real, exact-tree runs according to the selected update mode. A new ADAPT responsibility requires candidate evidence, not an invented baseline.",
                      missing + ([{"what": "invalid case/run files on main", "where": f"{OP_REL}/{slug}/", "detail": problems}] if problems else []),
                      "For each applicable missing run, execute the bound profile with the model and canonical validator, persist PROFILE_OPERATIONAL_RUN_V1 through the existing Merge Train, and resume the same task.")
    return {"operational_cases": len(cases), "base_tree": base_tree, "candidate_tree": cand_tree,
            "scope_expansion": expansion, **({"missing_runs": missing} if capture_pending else {})}



# Conditional continuation of the existing updater, not a second operation.
# The native agent supplies actual gate evidence; this runner never generates a
# semantic PASS or a base run for a new responsibility. The same server owns
# admission, continuity, source/currentness and all effects.
NATIVE_MODES = {"PATCH", "SPECIALIZE", "ADAPT", "REARCHITECT", "OPTIMIZE"}



def native_operational_run(plan, obligation, case, observed):
    """Seal an already executed native result, without manufacturing a model or validator verdict.

    The existing case/run contract and its non-attested evidence ceiling are unchanged.
    Neither this function nor a source PR grants a profile write or a quality PASS.
    """
    case_id, side = obligation["case_id"], obligation["side"]
    revision = plan["commit_sha"] if side == "CANDIDATE" else plan["bound_revision"]
    tree = obligation["bind_to"]["profile_tree_sha256"]
    case_digest = OPERATIONAL["canonical_sha256"](case)
    if (not isinstance(observed, dict) or observed.get("case_id") != case_id
            or observed.get("profile_slug") != plan["profile_slug"]
            or observed.get("execution_id") != plan["execution_id"]
            or observed.get("profile_revision") != revision
            or observed.get("profile_tree_sha256") != tree
            or observed.get("case_sha256") != case_digest
            or observed.get("attestation", "NONE") != "NONE"):
        raise Stop("NATIVE_OPERATIONAL_OBSERVATION_BINDING_INVALID")
    executor = observed.get("executor")
    validator = observed.get("validator")
    if (not isinstance(executor, dict)
            or executor.get("mode") not in {"GPT_NATIVE", "GPT_NATIVE_CURRENT_CONTEXT", "CLAUDE_NATIVE", "CLAUDE_NATIVE_ISOLATED_SUBAGENT"}
            or not str(executor.get("note", "")).strip()
            or not isinstance(validator, dict) or not str(validator.get("tool", "")).strip()
            or type(validator.get("valid")) is not bool or not isinstance(validator.get("errors"), list)
            or (validator["valid"] and validator["errors"])
            or not isinstance(observed.get("output"), dict)
            or not isinstance(observed.get("input_literal"), str) or not observed["input_literal"].strip()
            or not isinstance(observed.get("conditions"), str) or not observed["conditions"].strip()):
        raise Stop("NATIVE_OPERATIONAL_OBSERVATION_INCOMPLETE")
    try:
        timestamp = datetime.fromisoformat(observed["recorded_at"].replace("Z", "+00:00"))
        if timestamp.tzinfo is None:
            raise ValueError("timezone")
    except (KeyError, AttributeError, TypeError, ValueError):
        raise Stop("NATIVE_OPERATIONAL_OBSERVATION_TIME_INVALID")
    output_digest = OPERATIONAL["canonical_sha256"](observed["output"])
    if observed.get("output_sha256", output_digest) != output_digest:
        raise Stop("NATIVE_OPERATIONAL_OBSERVATION_OUTPUT_MISMATCH")
    # Keep the native observations, including failure results and optional raw
    # receipts/manifest. Compute all identities instead of trusting a claimed RUN id.
    row = {**observed, "schema_version": "PROFILE_OPERATIONAL_RUN_V1", "attestation": "NONE",
           "output_sha256": output_digest,
           "input_sha256": hashlib.sha256(observed["input_literal"].encode()).hexdigest()}
    row.pop("run_id", None)
    identity = OPERATIONAL["canonical_sha256"](row)
    if not re.fullmatch(r"[A-Za-z0-9_-]{1,100}", case_id):
        raise Stop("NATIVE_OPERATIONAL_CASE_ID_INVALID")
    row["run_id"] = f"RUN-{case_id}-{side}-{identity[:20]}"
    path = f"{OP_REL}/{plan['profile_slug']}/runs/{row['run_id']}.json"
    return path, row


def prepare_native_operational_capture(plan, obligations, cases):
    """Only missing, applicable exact-tree runs are captured; reuse all existing runs."""
    observed = plan.get("operational_runs", [])
    if not isinstance(observed, list) or any(not isinstance(x, dict) for x in observed):
        raise Stop("NATIVE_OPERATIONAL_OBSERVATIONS_INVALID")
    files = {}
    remaining = []
    for item in obligations:
        cid, side = item["case_id"], item["side"]
        revision = plan["commit_sha"] if side == "CANDIDATE" else plan["bound_revision"]
        found = [x for x in observed if x.get("case_id") == cid and x.get("profile_revision") == revision]
        if not found:
            remaining.append(item)
            continue
        if len(found) != 1 or cid not in cases:
            raise Stop("NATIVE_OPERATIONAL_OBSERVATION_AMBIGUOUS")
        path, row = native_operational_run(plan, item, cases[cid], found[0])
        files[path] = json.dumps(row, indent=2, ensure_ascii=False, sort_keys=True) + "\n"
    return files, remaining


def publish_native_operational_capture(gh, plan, files, state, save, log):
    """One deterministic, evidence-only source PR via the same Merge Train.

    Reconcile by branch/PR on retries. No direct main/DB write and no candidate
    branch modification. The publication itself does not prove model behavior.
    """
    if not files:
        return
    digest = OPERATIONAL["canonical_sha256"](files)
    solution = "profile-operational-capture-" + digest[:20]
    branch = "lf/evidence/" + solution
    manifest = f"sandbox/lf_contract_gate_test/changesets/{solution}.json"
    files = {**files, manifest: json.dumps({"solution_ref": solution,
              "paths": {**{p: "RUNTIME_TESTING" for p in files}, manifest: "CHANGESET_MANIFEST"}},
              indent=2, sort_keys=True) + "\n"}
    if gh.dry:
        log.append("DRY_RUN would capture " + str(len(files) - 1) + " actual operational run(s)")
        return
    def exact_content(ref):
        import base64
        for path, expected in files.items():
            result = gh.api(f"contents/{path}?ref={ref}")
            if base64.b64decode(result["content"]).decode("utf-8") != expected:
                raise Stop("NATIVE_OPERATIONAL_CAPTURE_CONTENT_DRIFT:" + path)
    owner = gh.repo.split("/", 1)[0]
    prs = gh.api(f"pulls?state=all&head={owner}:{branch}&base=main&per_page=20")
    if len(prs) > 1:
        raise Stop("NATIVE_OPERATIONAL_CAPTURE_PR_AMBIGUOUS")
    if prs:
        pr = prs[0]
    else:
        # GitHub ref/commit APIs use the existing authenticated source writer.
        # A deterministic branch lets a crash after push resume without another PR.
        existing = run(["git", "ls-remote", "--heads", "origin", f"refs/heads/{branch}"])
        if existing:
            head = existing.split()[0]
            exact_content(head)
        else:
            current = gh.api("git/ref/heads/main")["object"]["sha"]
            parent = gh.api(f"git/commits/{current}")
            tree = gh.api("git/trees", "POST", {"base_tree": parent["tree"]["sha"], "tree": [
                {"path": path, "mode": "100644", "type": "blob", "content": content}
                for path, content in sorted(files.items())]})["sha"]
            head = gh.api("git/commits", "POST", {"message": f"Record native operational evidence {solution}",
                          "tree": tree, "parents": [current]})["sha"]
            gh.api("git/refs", "POST", {"ref": f"refs/heads/{branch}", "sha": head})
            exact_content(head)
        pr = gh.api("pulls", "POST", {"title": f"LF operational evidence: {plan['profile_slug']}",
                    "head": branch, "base": "main", "body":
                    f"Existing execution {plan['execution_id']}, mode {plan['mode']}. Actual native runs; attestation NONE. Evidence only; no profile or runtime effect."})
    number = pr["number"]
    pr = gh.api(f"pulls/{number}")
    state.setdefault("operational_capture_prs", {})[digest] = number
    save()
    if pr.get("state") == "closed" and not pr.get("merged"):
        raise Stop("NATIVE_OPERATIONAL_CAPTURE_PR_CLOSED")
    changed = gh.api(f"pulls/{number}/files?per_page=100")
    if {x["filename"] for x in changed} != set(files) or any(x.get("status") != "added" for x in changed):
        raise Stop("NATIVE_OPERATIONAL_CAPTURE_PR_SCOPE_MISMATCH")
    head = pr["head"]["sha"]
    exact_content(head)
    if not pr.get("merged"):
        def checks_ok():
            live = gh.api(f"pulls/{number}")
            if live.get("merged"):
                return True
            if live["head"]["sha"] != head:
                raise Stop("NATIVE_OPERATIONAL_CAPTURE_HEAD_DRIFT")
            checks = gh.api(f"commits/{head}/check-runs?per_page=100")["check_runs"]
            latest = {}
            for check in sorted(checks, key=lambda x: x.get("id", 0)):
                latest[check["name"]] = check
            bad = [name for name in REQUIRED_CHECKS if latest.get(name, {}).get("status") == "completed"
                   and latest[name].get("conclusion") != "success"]
            if bad:
                raise Stop("NATIVE_OPERATIONAL_CAPTURE_CHECK_FAILED:" + ",".join(sorted(bad)))
            return all(latest.get(name, {}).get("conclusion") == "success" for name in REQUIRED_CHECKS)
        gh.wait(checks_ok, "operational evidence exact-head checks", timeout=1200)
        if not gh.api(f"pulls/{number}").get("merged"):
            def train_free():
                queued = json.loads(run(["gh", "pr", "list", "--repo", gh.repo, "--state", "open",
                                         "--label", "ready-to-merge", "--json", "number"]))
                return all(x["number"] == number for x in queued)
            gh.wait(train_free, "Merge Train queue", timeout=1800)
            live = gh.api(f"pulls/{number}")
            if not live.get("merged"):
                if live["head"]["sha"] != head:
                    raise Stop("NATIVE_OPERATIONAL_CAPTURE_HEAD_DRIFT")
                if not any(x.get("name") == "ready-to-merge" for x in live.get("labels", [])):
                    gh.api(f"issues/{number}/labels", "POST", {"labels": ["ready-to-merge"]})
        def merged():
            live = gh.api(f"pulls/{number}")
            if live.get("state") == "closed" and not live.get("merged"):
                raise Stop("NATIVE_OPERATIONAL_CAPTURE_PR_CLOSED")
            return live.get("merge_commit_sha") if live.get("merged") else None
        gh.wait(merged, "operational evidence Merge Train", timeout=1800, every=30)
    # Never infer availability from a green workflow: read the exact bytes on main.
    exact_content("main")
    run(["git", "fetch", "-q", "origin", "main"])
    log.append(f"OPERATIONAL_EVIDENCE_CAPTURED_AND_VERIFIED PR#{number}")


def ensure_native_operational_evidence(gh, plan, candidate, state, save, log):
    """Inside the existing update, after verified 70/80 and before proof 90."""
    pre = preflight_operational(plan["profile_slug"], candidate, plan, capture_pending=True)
    missing = pre.get("missing_runs", [])
    if not missing:
        return pre
    slug = plan["profile_slug"]
    if run(["git", "ls-tree", "-r", plan["bound_revision"], f"profiles/{slug}"]) != run(["git", "ls-tree", "-r", "origin/main", f"profiles/{slug}"]):
        raise Stop("NATIVE_OPERATIONAL_BASE_TREE_DRIFT")
    cases, _, _, _, problems = gather_operational(slug, candidate)
    if problems:
        raise Stop("NATIVE_OPERATIONAL_CAPTURE_SOURCE_INVALID")
    files, remaining = prepare_native_operational_capture(plan, missing, cases)
    publish_native_operational_capture(gh, plan, files, state, save, log)
    if remaining:
        # Native agent continues here in the same task with the applicable case
        # and exact profile tree. No owner approval, ZIP recovery, or new execution.
        raise Blocked("NATIVE_EXECUTE_APPLICABLE_CASES_REQUIRED",
                      "The existing updater needs actual native execution outcomes, not a supplied PASS.",
                      remaining, "Execute only these cases with the bound profile in the current native context; pass actual observed runs in the existing native plan and resume the same state.")
    if gh.dry:
        return pre
    return preflight_operational(plan["profile_slug"], candidate, plan)


def read_native_evidence(data):
    if isinstance(data, dict) and data.get("transport") == "LF_PROFILE_EVIDENCE_D_V1":
        codec = runpy.run_path(str(ROOT / "scripts" / "lf_profile_evidence_transport.py"))
        try:
            return codec["expand"](data)
        except ValueError as exc:
            raise Stop(str(exc)) from exc
    return data


def validate_native_plan(data, slug, code):
    data = read_native_evidence(data)
    import re
    if (not isinstance(data, dict) or data.get("schema_version") != "LF_PROFILE_UPDATE_NATIVE_PLAN_V1"
            or data.get("mode") not in NATIVE_MODES or data.get("target_code") != code
            or data.get("profile_slug") != slug
            or not re.fullmatch(r"EXEC-[A-Za-z0-9_-]{8,172}", str(data.get("execution_id", "")))
            or not re.fullmatch(r"[0-9a-f]{40}", str(data.get("bound_revision", "")))
            or not re.fullmatch(r"[0-9a-f]{40}", str(data.get("commit_sha", "")))
            or not re.fullmatch(r"lf/[A-Za-z0-9._/-]{1,120}", str(data.get("branch", "")))
            or type(data.get("pr_number")) is not int or data["pr_number"] < 1):
        raise Stop("NATIVE_UPDATE_PLAN_INVALID")
    batches = data.get("pre_batches")
    write = data.get("write_batch")
    post = data.get("semantic_steps")
    if not isinstance(batches, list) or not batches or not isinstance(write, dict) or not isinstance(post, list):
        raise Stop("NATIVE_UPDATE_PLAN_EVIDENCE_REQUIRED")
    def valid_steps(items):
        if not isinstance(items, list) or not items:
            raise Stop("NATIVE_UPDATE_PLAN_STEPS_INVALID")
        for item in items:
            if (not isinstance(item, dict) or not isinstance(item.get("evidence_ref"), str)
                    or not item["evidence_ref"].strip() or not isinstance(item.get("evidence_payload"), dict)
                    or item["evidence_payload"].get("step_result") != "STEP_PASS_WITH_EVIDENCE"
                    or item["evidence_payload"].get("blocking_codes") != []):
                raise Stop("NATIVE_UPDATE_PLAN_EVIDENCE_INVALID")
        return items
    pre = []
    for batch in batches:
        if not isinstance(batch, dict):
            raise Stop("NATIVE_UPDATE_PLAN_BATCH_INVALID")
        pre.extend(valid_steps(batch.get("steps")))
    ids = [x.get("step_id") for x in pre]
    if len(set(ids)) != len(ids) or ids[-4:] != ["evolution_decision", "change_scope", "regression_plan", "pre_write_execution_binding_gate"]:
        raise Stop("NATIVE_UPDATE_PLAN_PREWRITE_SEQUENCE_INVALID")
    decision = pre[-4]["evidence_payload"]
    binding = pre[-1]["evidence_payload"].get("bound_revision")
    if isinstance(binding, dict):
        binding = binding.get("revision_sha")
    if (decision.get("decision") != "UPDATE" or decision.get("evolution_mode") != data["mode"]
            or decision.get("github_write_permitted") is not False or binding != data["bound_revision"]):
        raise Stop("NATIVE_UPDATE_PLAN_DECISION_BINDING_INVALID")
    review = decision.get("scope_expansion_review")
    if review is not None or decision.get("scope_expansion_proof_run_id") is not None:
        if (data["mode"] != "ADAPT" or not isinstance(review, dict)
                or review.get("mode") != "GPT_NATIVE_CURRENT_CONTEXT"
                or not str(decision.get("scope_expansion_proof_run_id", "")).isdigit()):
            raise Stop("NATIVE_UPDATE_PLAN_SCOPE_MODE_INVALID")
    w = valid_steps(write.get("steps"))
    if ([x.get("step_id") for x in w] != ["github_write", "github_readback"]
            or w[0]["evidence_payload"].get("branch") != data["branch"]
            or w[0]["evidence_payload"].get("commit_sha") != data["commit_sha"]):
        raise Stop("NATIVE_UPDATE_PLAN_WRITE_BINDING_INVALID")
    if [x.get("step_id") for x in valid_steps(post)] != ["semantic_judge", "regression_after"]:
        raise Stop("NATIVE_UPDATE_PLAN_NATIVE_POST_EVIDENCE_REQUIRED")
    # These payloads must be authored from actual candidate observations. No
    # placeholder/default PASS or structural proof substitutes for either gate.
    if any(data["commit_sha"] not in json.dumps(x, ensure_ascii=False) for x in post):
        raise Stop("NATIVE_UPDATE_PLAN_POST_CANDIDATE_BINDING_REQUIRED")
    return {**data, "decision": decision}


def native_batch_request_matches(log, body):
    """The logged original execution and step array must both match exactly."""
    execution_match = False
    steps_match = False
    for line in log.splitlines():
        if "EXECUTION_ID: " in line:
            execution_match = execution_match or line.split("EXECUTION_ID: ", 1)[1].strip() == body["execution_id"]
        if "STEPS_JSON: " in line:
            try:
                value, _ = json.JSONDecoder().raw_decode(line.split("STEPS_JSON: ", 1)[1].lstrip())
                steps_match = steps_match or value == body["steps"]
            except ValueError:
                pass
    return execution_match and steps_match


def native_batch_matches(log, run_id, body):
    """Match the exact original request and the verified OIDC response, not the newest workflow."""
    if not native_batch_request_matches(log, body):
        return False
    steps = body["steps"]
    response = None
    for line in log.splitlines():
        marker = line.find('{"outcome":')
        if marker >= 0:
            try:
                value, _ = json.JSONDecoder().raw_decode(line[marker:])
                if (isinstance(value, dict) and value.get("execution_id") == body["execution_id"]
                        and (value.get("caller") or {}).get("method") == _UPDATE_RESUME_METHOD
                        and str((value.get("caller") or {}).get("run_id")) == str(run_id)):
                    response = value
            except ValueError:
                pass
    if response is None:
        return False
    n = len(steps)
    if (response.get("outcome") not in ("BATCH_RECORDED", "BATCH_RECONCILED")
            or response.get("requested_count") != n or response.get("blocked_step_id") is not None):
        return False
    ids = [x["step_id"] for x in steps]
    prefix = response.get("reconciled_step_ids", [])
    receipts = response.get("receipts")
    return (isinstance(prefix, list) and isinstance(receipts, list)
            and response.get("recorded_count") == len(receipts)
            and response.get("reconciled_count", 0) == len(prefix)
            and prefix + [r.get("step_id") for r in receipts] == ids
            and all(r.get("outcome") == "STEP_RECORDED" and r.get("operation_code") == "ACTUALIZACION_PERFIL_LF"
                    and (r.get("result") or {}).get("result", {}).get("status") == "STEP_PASS_WITH_EVIDENCE"
                    for r in receipts))


def native_run_log(gh, rid, successful=False):
    if not str(rid).isdigit():
        raise Stop("NATIVE_UPDATE_RUN_ID_INVALID")
    info = gh.api(f"actions/runs/{rid}")
    if (info.get("event") != "workflow_dispatch" or info.get("head_branch") != "main"
            or info.get("status") != "completed"
            or (successful and info.get("conclusion") != "success")
            or not str(info.get("path", "")).split("@")[0].endswith("/" + CALLER_WF)):
        return None
    return "\n".join(run(["gh", "api", f"repos/{gh.repo}/actions/jobs/{job['id']}/logs"])
                     for job in gh.api(f"actions/runs/{rid}/jobs")["jobs"] if job["conclusion"] != "skipped")


def native_run_request_matches(gh, rid, body):
    log = native_run_log(gh, rid)
    return log is not None and native_batch_request_matches(log, body)


def verify_native_run(gh, rid, body):
    log = native_run_log(gh, rid, successful=True)
    return log is not None and native_batch_matches(log, rid, body)


def submit_native_batch(gh, execution_id, batch, title, log):
    body = steps_batch(execution_id, batch["steps"])
    if batch.get("run_id") and not gh.dry:
        if not verify_native_run(gh, batch["run_id"], body):
            raise Stop("NATIVE_UPDATE_PRIOR_RECEIPT_NOT_VERIFIED")
        log.append(f"REUSED_VERIFIED_BATCH {batch['run_id']}")
        return str(batch["run_id"])
    return submit(gh, title, body, log, exact_native=True)


def native_post_steps(slug, base, commit, proof_run, proof, plan):
    if proof.get("technical_validation") != "PASS" or proof.get("blocking_codes"):
        raise Stop("NATIVE_UPDATE_TECHNICAL_PROOF_FAILED")
    op = proof.get("operational") or {}
    review = plan["decision"].get("scope_expansion_review")
    if review is not None:
        qualified = [x for x in op.get("scope_expansion", [])
                     if x.get("case_id") == review["case_id"] and x.get("case_sha256") == review["case_sha256"]]
        if (len(qualified) != 1 or qualified[0].get("status") != "STRUCTURAL_CHECKS_MET"
                or qualified[0].get("checks_passed") != qualified[0].get("checks_total")
                or op.get("scope_expansion_regression_evidence_missing")
                or op.get("regressed_checks")):
            raise Stop("NATIVE_UPDATE_SCOPE_QUALIFICATION_INCOMPLETE")
    deterministic = build_post_steps(plan["execution_id"], slug, base, commit, proof_run, op)[0]
    # Discard the legacy generated self-review and generic regression result.
    # Only the native evidence packet may satisfy 100/110 on this path.
    return [deterministic, *plan["semantic_steps"]]


def bind_native_candidate(gh, plan, slug, candidate_dir):
    pr = gh.api(f"pulls/{plan['pr_number']}")
    if (pr.get("state") != "open" and not pr.get("merged")) or pr["base"]["ref"] != "main" or pr["head"]["ref"] != plan["branch"] or pr["head"]["repo"]["full_name"] != gh.repo:
        raise Stop("NATIVE_UPDATE_PR_IDENTITY_MISMATCH")
    if not pr.get("merged") and pr["head"]["sha"] != plan["commit_sha"]:
        raise Stop("NATIVE_UPDATE_PR_HEAD_DRIFT")
    if pr.get("merged"):
        merge = pr.get("merge_commit_sha")
        if not merge:
            raise Stop("NATIVE_UPDATE_MERGE_RECEIPT_MISSING")
        run(["git", "fetch", "-q", "origin", merge])
        if run(["git", "ls-tree", "-r", merge, f"profiles/{slug}"]) != run(["git", "ls-tree", "-r", plan["commit_sha"], f"profiles/{slug}"]):
            raise Stop("NATIVE_UPDATE_MERGED_TREE_DRIFT")
    run(["git", "fetch", "-q", "origin", plan["commit_sha"]])
    # Exact source tree, not merely the PR title or a candidate's claimed hash.
    with tempfile.TemporaryDirectory(prefix="lf_native_candidate_") as td:
        data = subprocess.run(["git", "archive", plan["commit_sha"], f"profiles/{slug}"], capture_output=True, cwd=ROOT)
        if data.returncode:
            raise Stop("NATIVE_UPDATE_CANDIDATE_ARCHIVE_FAILED")
        with tarfile.open(fileobj=io.BytesIO(data.stdout)) as archive:
            archive.extractall(td)
        # The plan must point to the same full candidate directory reviewed by the agent.
        actual = OPERATIONAL["tree_sha256"](Path(td) / "profiles" / slug)
        with tempfile.TemporaryDirectory(prefix="lf_native_input_") as inp:
            shutil.copytree(candidate_dir, Path(inp) / "candidate", ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
            if OPERATIONAL["tree_sha256"](Path(inp) / "candidate") != actual:
                raise Stop("NATIVE_UPDATE_CANDIDATE_TREE_MISMATCH")
    return pr


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--slug", required=True)
    ap.add_argument("--target-code", required=True)
    ap.add_argument("--candidate-dir", required=True)
    ap.add_argument("--state", required=True)
    ap.add_argument("--repo", default="cristhianlujan/claude-persona-lf-patch")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--parent-execution", help="EJECUCION_PERFIL_LF en curso de un perfil con autoridad ACTUALIZACION_PERFIL_LF; varias actualizaciones pueden compartirla")
    ap.add_argument("--native-plan", help="Actual native evidence for an existing Router/Skill Invoker child; mode-specific, no new execution")
    a = ap.parse_args(argv)
    slug, code, dry = a.slug, a.target_code, a.dry_run
    cand = Path(a.candidate_dir).resolve()
    sp = Path(a.state)
    st = json.loads(sp.read_text()) if sp.exists() and not dry else {}
    log: list[str] = []
    gh = Gh(a.repo, dry)
    native = None

    def save():
        if not dry:
            sp.write_text(json.dumps(st, indent=1))

    try:
        if not dry and st.get("closed") and st.get("formalization_renewal"):
            cursor = st["formalization_renewal"]
            if (cursor["profile"], cursor["slug"]) != (code, slug):
                raise Stop("RENEWAL_RESUME_PROFILE_MISMATCH")
            print(json.dumps({"status": "SOURCE_CLOSED_CONTINUE_RENEWAL",
                              "formalization_renewal": cursor}))
            return 0
        if a.native_plan:
            native = validate_native_plan(json.loads(Path(a.native_plan).read_text()), slug, code)
            plan_digest = OPERATIONAL["canonical_sha256"]({k: v for k, v in native.items() if k != "operational_runs"})
            if st and st.get("native_plan_sha256") != plan_digest:
                raise Stop("NATIVE_UPDATE_STATE_PLAN_MISMATCH")
        run(["git", "fetch", "-q", "origin", "main"])
        if run(["git", "status", "--porcelain", "--untracked-files=no"]):
            raise Stop("PREFLIGHT_WORKTREE_NOT_CLEAN")
        main_sha = run(["git", "rev-parse", "origin/main"])
        if not st.get("branch") and run(["git", "rev-parse", "HEAD"]) != main_sha:
            raise Stop("PREFLIGHT_LOCAL_MAIN_NOT_ORIGIN_MAIN")
        if not cand.is_dir() or not (cand / "SKILL.md").is_file():
            raise Stop("CANDIDATE_DIR_INVALID")
        target_path = f"profiles/{slug}/SKILL.md"
        if native:
            # Refuse stale/unbound native state before any new effect.
            if st and any(st.get(k) not in (None, v) for k, v in {
                    "execution_id": native["execution_id"], "anchor": native["bound_revision"],
                    "branch": native["branch"], "commit": native["commit_sha"], "pr": native["pr_number"]}.items()):
                raise Stop("NATIVE_UPDATE_STATE_IDENTITY_MISMATCH")
            if dry:
                log.append("DRY_RUN native plan validation only; no gate, write or merge receipt")
            else:
                pr = bind_native_candidate(gh, native, slug, cand)
                if pr.get("merged"):
                    if st.get("merge_sha") not in (None, pr["merge_commit_sha"]):
                        raise Stop("NATIVE_UPDATE_MERGE_RECEIPT_MISMATCH")
                    st["merge_sha"] = pr["merge_commit_sha"]
                elif st.get("merge_sha"):
                    raise Stop("NATIVE_UPDATE_UNVERIFIED_MERGE_STATE")
            st.update(execution_id=native["execution_id"], anchor=native["bound_revision"],
                      branch=native["branch"], commit=native["commit_sha"], pr=native["pr_number"],
                      native_plan_sha256=plan_digest)
            # Never trust local flags as authorization. On every entry verify
            # the exact earlier native batch receipts or submit the existing
            # governed request; the server handles a clean stale prefix.
            completed_batches = st.setdefault("native_batch_runs", {})
            for i, batch in enumerate([*native["pre_batches"], native["write_batch"]]):
                key = str(i)
                effective = {**batch}
                if key in completed_batches:
                    effective["run_id"] = completed_batches[key]
                rid = submit_native_batch(gh, native["execution_id"], effective,
                                          f"Native {native['mode']} {slug} batch {i}", log)
                if rid:
                    completed_batches[key] = str(rid)
                    save()
            st["pre_steps"] = True
            save()
            if not st.get("merge_sha"):
                log.append("PREFLIGHT_OPERATIONAL " + json.dumps(ensure_native_operational_evidence(gh, native, cand, st, save, log)))
        elif "execution_id" not in st:
            log.append("PREFLIGHT_OPERATIONAL " + json.dumps(preflight_operational(slug, cand)))

        # 1. open the governed execution, then measure after it exists (the proof must be newer than the execution)
        if "execution_id" not in st:
            child = open_child(gh, a.parent_execution, code, target_path, log)
            if child:
                st.update(execution_id=child, parent_execution_id=a.parent_execution, anchor=main_sha)
                save()
        execution_id = st.get("execution_id", "EXEC-DRY-RUN-0000")
        base = st.get("anchor", main_sha)
        if native and not dry and main_sha != base and "branch" not in st:
            raise Stop(f"MAIN_ADVANCED_SINCE_EXECUTION_ANCHOR:{base[:8]}->{main_sha[:8]}:open a new execution")

        # 2. measure (server-side, trusted) and require an update to be justified
        if not native and "measure_run" not in st:
            m = {"schema_version": SCHEMA, "action": "profile_evolution_proof", "mode": "measure", "profile_slug": slug, "base_sha": base, "candidate_sha": ZERO}
            rid = submit(gh, f"Evolution proof measure {slug} @ {base[:8]}", m, log)
            if rid:
                ann = json.loads(gh.annotation(rid, "LF_PROFILE_EVOLUTION_PROOF"))
                proof = ann["proof"]
                if proof.get("decision") in {"NEEDS_MORE_EVIDENCE", "SCOPE_EXPANSION_REVIEW_REQUIRED"}:
                    raise Blocked("BLOCKED_" + proof["decision"],
                                  "The trusted measurement does not justify NO_CHANGE or an automatic write.",
                                  [{"what": "missing operational evidence or verified review of a new responsibility",
                                    "detail": proof.get("operational")}],
                                  "Resolve the existing governed assessment/decision gate; do not fabricate a baseline failure.")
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
            baseline_files = tree_files(base, slug)
            patch = measured_patch_request(code, slug, cand, baseline_files) if not dry else None
            bound = base if dry else current_anchor(slug, base)
            steps = build_pre_steps(slug, code, base, st.get("measure_run", "0"), proof, baseline_files, unmet, patch, bound)
            if submit(gh, f"Record update steps {slug} (router..pre_write) {execution_id[-8:]}", steps_batch(execution_id, steps), log) or dry:
                st["pre_steps"] = True
                if bound != base:
                    base = st["anchor"] = bound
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
            rid = submit(gh, f"Evolution proof compare {slug} {base[:8]}..{commit[:8]}", c, log, exact_native=bool(native))
            if rid:
                cp = json.loads(gh.annotation(rid, "LF_PROFILE_EVOLUTION_PROOF"))["proof"]
                if cp.get("technical_validation") != "PASS":
                    raise Stop(f"TECHNICAL_VALIDATION_FAILED:{cp.get('technical_failed_dimensions')}:regressed={cp.get('regressed_dimensions')}")
                st.update(compare_run=str(rid), compare=cp)
                save()
        cp = st.get("compare") or {"operational": {}}
        # Advisory sidecar only: original Group 2 proof and governed gate remain unchanged.
        # This does not publish a canonical destination or attest the actual execution.
        if ("matrix_report_path" not in st and not dry and st.get("compare_run")
                and not (native and (native["decision"].get("scope_expansion_review") is not None or st.get("merge_sha")))):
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
        if native:
            if dry:
                log.append("DRY_RUN native proof and actual semantic/regression inputs would be sent through the existing recorder")
            else:
                # State is a pointer, not authority. Re-read the exact trusted
                # proof annotation and the actual 90/100/110 receipt before any label.
                ann = json.loads(gh.annotation(st["compare_run"], "LF_PROFILE_EVOLUTION_PROOF") or "{}")
                if (ann.get("mode") != "compare" or ann.get("profile_slug") != slug
                        or ann.get("base_sha") != base or ann.get("candidate_sha") != commit
                        or not isinstance(ann.get("proof"), dict)):
                    raise Stop("NATIVE_UPDATE_PROOF_IDENTITY_MISMATCH")
                ps = native_post_steps(slug, base, commit, st["compare_run"], ann["proof"], native)
                rid = submit_native_batch(gh, execution_id,
                    {"steps": ps, "run_id": st.get("native_post_run")},
                    f"Native {native['mode']} {slug} validation, judge, regression", log)
                st["native_post_run"] = str(rid)
                st["post_steps"] = True
                save()
        elif "post_steps" not in st:
            ps = build_post_steps(execution_id, slug, base, commit, st.get("compare_run", "0"), cp.get("operational") or {},
                                  st.get("matrix_receipt"))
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
            if native:
                # Publication follows the same existing Train, never direct merge.
                if gh.api(f"pulls/{st['pr']}").get("draft"):
                    run(["gh", "pr", "ready", str(st["pr"]), "--repo", gh.repo])
                def train_free():
                    queued = json.loads(run(["gh", "pr", "list", "--repo", gh.repo, "--state", "open",
                                             "--label", "ready-to-merge", "--json", "number"]))
                    return all(x["number"] == st["pr"] for x in queued)
                gh.wait(train_free, "Merge Train queue", timeout=1800, every=15)
            gh.api(f"issues/{st['pr']}/labels", "POST", {"labels": ["ready-to-merge"]})

            def merged():
                p = gh.api(f"pulls/{st['pr']}")
                if p["state"] == "closed" and not p["merged"]:
                    raise Stop("PR_CLOSED_WITHOUT_MERGE")
                return p["merged"] and p["merge_commit_sha"]
            st["merge_sha"] = gh.wait(merged, "Merge Train merge", timeout=1800, every=30)
            save()

        # 7. read back from the new main, then close
        if ("closed" not in st or native) and not dry:
            run(["git", "fetch", "-q", "origin", "main"])
            merge = st["merge_sha"]
            if native:
                merged_pr = gh.api(f"pulls/{st['pr']}")
                if not merged_pr.get("merged") or merged_pr.get("merge_commit_sha") != merge:
                    raise Stop("NATIVE_UPDATE_MERGE_RECEIPT_MISMATCH")
            st["continuity_readback"] = continuity_readback(slug, base, commit, merge)
            save()
            if st["continuity_readback"]["failures"]:
                raise Stop(",".join(st["continuity_readback"]["failures"]))
            tree = {f["path"]: f["blob_sha"] for f in tree_files(merge, slug)}
            manifest = pack_identity(slug, tree, lambda path: run(["git", "show", f"{merge}:{path}"]))
            cs = build_close_steps(slug, merge, commit, st["compare_run"], tree.get(f"profiles/{slug}/manifest.json"), tree.get(f"profiles/{slug}/SKILL.md"), manifest.get("profile_pack_id"), manifest.get("runtime", "NO_HABILITADO"), st.get("matrix_receipt"), st.get("pr"))
            if native:
                rid = submit_native_batch(gh, execution_id,
                    {"steps": cs, "run_id": st.get("native_close_run")},
                    f"Native {native['mode']} {slug} reconcile, close, report", log)
                st["native_close_run"] = str(rid)
            else:
                submit(gh, f"Record update steps {slug} (post-merge, close, report) {execution_id[-8:]}", steps_batch(execution_id, cs), log)
            # Same durable state as the source update, before any checkout.
            # The owning session resolves authority using the read-only LF connector.
            renewal = runpy.run_path(str(ROOT / "scripts" / "lf_profile_renewal.py"))
            st["formalization_renewal"] = renewal["checkpoint"](code, slug, st)
            st["closed"] = True
            save()
            run(["git", "checkout", "-q", "main"])
            run(["git", "merge", "-q", "--ff-only", "origin/main"])
        print(json.dumps({"status": "DRY_RUN_OK" if dry else ("SOURCE_CLOSED_CONTINUE_RENEWAL" if st.get("formalization_renewal") else "COMPLETED"), "execution_id": execution_id, "log": log, "state": {k: v for k, v in st.items() if k not in ("measure", "compare")}}, indent=1))
        return 0
    except Blocked as e:
        print(json.dumps({**e.detail, "state_file": str(sp)}, indent=1, ensure_ascii=False))
        return 2
    except Stop as e:
        print(json.dumps({"status": "STOPPED", "code": str(e), "state_file": str(sp)}, indent=1))
        return 2


if __name__ == "__main__":
    sys.exit(main())
