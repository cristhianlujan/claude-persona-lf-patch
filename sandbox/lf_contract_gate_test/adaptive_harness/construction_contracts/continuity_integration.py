"""Operation-neutral integration of Harness continuity, recovery and learning.

No engine is reimplemented here. Each concern is bound to exactly one existing
engine; the functions below only read that engine's state or call it:

* resume: the execution's pinned operation revision (persisted revision history)
  and the step records already written by the existing recorder;
* bounded repair: the existing D07 archive chain (runner.consolidate_recovery_archives)
  and the shared budget (native_evaluation_consumer.bounded_recovery_settings);
* learning: the existing EKB rows, or a governed candidate awaiting its Train write.
"""
from __future__ import annotations

import ast
import hashlib
import json
import re
from pathlib import Path
from typing import Callable

CLEAN = "STEP_CLEAN_PASS"
RETRYABLE = {"STEP_RETURN", "STEP_BLOCKED", "RETURN_TO_WORKER_FOR_SELF_REPAIR", "BLOCKED"}
CONCERNS = ("RESUME_PINNED_OPERATION", "STAGE_CONTINUITY", "BOUNDED_RECOVERY_D07",
            "EVALUATION_CONSUMPTION", "LEARNING_EKB")


def digest(obj) -> str:
    return hashlib.sha256(json.dumps(obj, sort_keys=True, ensure_ascii=False, separators=(",", ":")).encode()).hexdigest()


# --- 1. Integration manifest: one existing engine per concern ---------------------------

def symbol_exists(repo: Path, path: str, symbol: str) -> bool:
    target = repo / path
    if not target.is_file():
        return False
    if path.endswith(".py"):
        tree = ast.parse(target.read_text(encoding="utf-8"))
        return any(isinstance(n, (ast.FunctionDef, ast.ClassDef)) and n.name == symbol for n in ast.walk(tree))
    return symbol in target.read_text(encoding="utf-8")


def validate_manifest(manifest: dict, exists: Callable[[dict], bool], program_new_paths: set[str],
                      trace_verified: Callable[[dict], bool]) -> list[str]:
    """exists(engine_ref) checks the engine is present; program_new_paths are files this program added;
    trace_verified(trace) checks the consumption trace: a test that actually calls the engine, or a
    readback of the engine's own records whose digest matches."""
    errors = []
    bound: dict[str, list] = {}
    for b in manifest.get("bindings") or []:
        bound.setdefault(b.get("concern"), []).append(b)
    for concern in CONCERNS:
        rows = bound.get(concern, [])
        if not rows:
            errors.append(f"CONCERN_UNBOUND:{concern}")
            continue
        if len(rows) > 1:
            errors.append(f"DUPLICATE_ENGINE:{concern}")
        for b in rows:
            ref = b.get("engine") or {}
            if not exists(ref):
                errors.append(f"ENGINE_MISSING:{concern}")
            if ref.get("kind") == "REPO_SYMBOL" and ref.get("path") in program_new_paths and not b.get("program_owned"):
                errors.append(f"NEW_ENGINE_FOR_EXISTING_CONCERN:{concern}")
            if not b.get("consumers") or not b.get("evidence"):
                errors.append(f"CONSUMER_UNWIRED:{concern}")
            traces = b.get("consumption_traces") or []
            if not traces or not all(trace_verified(t) for t in traces):
                errors.append(f"CONSUMPTION_UNPROVEN:{concern}")
    for concern in set(bound) - set(CONCERNS):
        errors.append(f"CONCERN_UNKNOWN:{concern}")
    return errors


# --- 2. Resume the exact pinned operation without rerunning clean work ----------------

def steps_projection_sha256(steps: list[dict]) -> str:
    ordered = sorted(steps, key=lambda s: s["execution_order"])
    return hashlib.sha256(",".join(f'{s["execution_order"]}:{s["step_id"]}:{s["step_order"]}'
                                   for s in ordered).encode()).hexdigest()


def verified_revision_steps(revision: dict | None, rev: str) -> tuple[list[dict] | None, bool]:
    """Steps of a pinned revision and whether their content is verified here.

    Only the persisted payload text, hashed against the pin (the same rule as the
    revision history CHECK), verifies content. A projection readback (CHECK result plus
    a steps projection digest) is internally consistent but its provenance is the
    reader's: it yields a resume candidate, never an actionable resume.
    """
    if not isinstance(revision, dict):
        return None, False
    text = revision.get("payload_text")
    if isinstance(text, str):
        if hashlib.sha256(text.encode("utf-8")).hexdigest() != rev:
            return None, False
        try:
            steps = json.loads(text).get("steps")
        except (ValueError, AttributeError):
            return None, False
        return (steps, True) if isinstance(steps, list) and steps else (None, False)
    steps = revision.get("steps")
    if (revision.get("revision_sha256") != rev or revision.get("content_matches_revision") is not True
            or not isinstance(steps, list) or not steps):
        return None, False
    try:
        ok = steps_projection_sha256(steps) == revision.get("steps_projection_sha256")
    except (KeyError, TypeError):
        return None, False
    return (steps, False) if ok else (None, False)


def resume_point(readback: dict, read_revision: Callable[[str], dict | None]) -> dict:
    """read_revision(revision_sha256) is the authorized readback of the persisted revision
    ({revision_sha256, steps}); recorder rows must belong to the pinned execution.

    The cursor is the first step, in the pinned revision's execution order, without a
    clean record. Clean records are kept as-is: they are listed in skip, never rerun.
    """
    execution = readback.get("execution_id")
    pin = readback.get("pin") or {}
    rev = pin.get("revision_sha256")
    if not rev or not execution or pin.get("execution_id") != execution:
        return {"state": "BLOCKED", "errors": ["PIN_MISSING"]}
    steps, content_verified = verified_revision_steps(read_revision(rev), rev)
    if steps is None:
        return {"state": "BLOCKED", "errors": ["PINNED_REVISION_UNREADABLE"]}
    order = sorted(steps, key=lambda s: s["execution_order"])
    known = {s["step_id"]: s for s in steps}
    errors, seen = [], set()
    for r in readback.get("recorded") or []:
        sid = r.get("step_id")
        if r.get("execution_id") != execution:
            errors.append(f"CURSOR_FOREIGN_EXECUTION:{sid}")
        elif sid not in known:
            errors.append(f"CURSOR_FOREIGN_STEP:{sid}")
        elif sid in seen:
            errors.append(f"CURSOR_DUPLICATE_STEP:{sid}")
        elif r.get("step_order") != known[sid].get("step_order"):
            errors.append(f"CURSOR_ORDER_MISMATCH:{sid}")
        elif r.get("status") == CLEAN and not re.fullmatch(r"[0-9a-f]{64}", str(r.get("evidence_sha256", ""))):
            errors.append(f"CURSOR_EVIDENCE_UNBOUND:{sid}")
        seen.add(sid)
    if errors:
        return {"state": "BLOCKED", "errors": errors}
    status = {r["step_id"]: r.get("status") for r in readback.get("recorded") or []}
    skip = [s["step_id"] for s in order if status.get(s["step_id"]) == CLEAN]
    pending = [s["step_id"] for s in order if status.get(s["step_id"]) != CLEAN]
    if not pending:
        return {"state": "COMPLETE" if content_verified else "COMPLETE_CANDIDATE", "errors": [], "skip": skip,
                "revision_sha256": rev, "content_verified": content_verified}
    nxt = pending[0]
    # Only a content-verified revision yields an actionable cursor.
    return {"state": "RESUME" if content_verified else "RESUME_CANDIDATE", "errors": [], "resume_step": nxt,
            "content_verified": content_verified,
            "resume_kind": "RETRY" if status.get(nxt) in RETRYABLE else "FIRST_RUN",
            "skip": skip, "revision_sha256": rev,
            "current_revision_differs": readback.get("current_revision_sha256") != rev}


# --- 3. Bounded repair through the existing D07 engine --------------------------------

def repair_state(archives: list[dict], prior_runs: list[int] | None, excluded: list[dict],
                 policy: dict | None, consolidate: Callable, settings: Callable,
                 verify_excluded: Callable[[dict, dict], bool]) -> dict:
    """Use the existing archive chain and budget; never reset or extend them.

    prior_runs is the existing discovery of this PR's earlier runs
    (runner.prior_runs_of_current_pr). A run without archive is excluded only when the
    existing verifier (runner.verified_native_bootstrap_failure) accepts that exact run
    and its own job: the verifier fetches the terminal log by job id and the source at the
    run's head, so a log cannot be brought from another run. Every other prior run must
    contribute its archive, so an incomplete history cannot reopen the initial budget.
    """
    if prior_runs is None:
        return {"state": "BLOCKED", "errors": ["HISTORY_UNATTESTED"]}
    proven = set()
    errors = []
    for item in excluded:
        run, job = item.get("run") or {}, item.get("job") or {}
        rid = run.get("id")
        ok = (rid in prior_runs and job.get("run_id") == rid and job.get("head_sha") == run.get("head_sha")
              and run.get("run_attempt") == job.get("run_attempt") == 1
              and set(item) == {"run", "job"} and verify_excluded(run, job))
        if ok:
            proven.add(rid)
        else:
            errors.append(f"EXCLUSION_UNPROVEN:{rid}")
    archived = {a.get("run_id") for a in archives}
    errors += [f"HISTORY_INCOMPLETE:{r}" for r in sorted(set(prior_runs) - proven - archived)]
    errors += [f"HISTORY_FOREIGN_ARCHIVE:{r}" for r in sorted(archived - set(prior_runs))]
    if errors:
        return {"state": "BLOCKED", "errors": errors}
    try:
        last = consolidate(archives)
    except RuntimeError as exc:
        return {"state": "BLOCKED", "errors": [str(exc)]}
    used = last["proof"]["attempts_used"] if last else 0
    budget = settings(policy, attempts_used=used)
    return {"state": "REPAIR_ALLOWED" if budget["remaining"] > 0 else "BUDGET_EXHAUSTED",
            "errors": [], "attempts_used": used, "remaining": budget["remaining"]}


# --- 4. Learning: every material failure has an EKB disposition -----------------------

def ekb_disposition(failures: list[dict], ekb_rows: list[dict], candidates: list[dict]) -> dict:
    """PRESENT when an existing EKB row names the code; PENDING_TRAIN when a governed
    candidate exists for it (not written); otherwise EKB_DISPOSITION_MISSING."""
    out, errors = [], []
    for f in failures:
        code = f["code"]
        if any(code in " ".join(str(r.get(k, "")) for k in ("codigo", "titulo", "patron", "descripcion")) for r in ekb_rows):
            out.append({"code": code, "disposition": "PRESENT"})
            continue
        cand = [c for c in candidates if code in c.get("failure_codes", []) and c.get("route") == "MIGRATION_VIA_MERGE_TRAIN"]
        if len(cand) == 1 and cand[0].get("written") is False and cand[0].get("evidence"):
            out.append({"code": code, "disposition": "PENDING_TRAIN", "candidate": cand[0]["codigo"]})
        else:
            errors.append(f"EKB_DISPOSITION_MISSING:{code}")
    return {"dispositions": out, "errors": errors}
