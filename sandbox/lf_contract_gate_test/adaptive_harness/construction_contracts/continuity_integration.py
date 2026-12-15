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


def validate_manifest(manifest: dict, exists: Callable[[dict], bool], program_new_paths: set[str]) -> list[str]:
    """exists(engine_ref) checks the engine is present; program_new_paths are files this program added."""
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
    for concern in set(bound) - set(CONCERNS):
        errors.append(f"CONCERN_UNKNOWN:{concern}")
    return errors


# --- 2. Resume the exact pinned operation without rerunning clean work ----------------

def resume_point(readback: dict, revision_steps: Callable[[str], list[dict] | None]) -> dict:
    """revision_steps(revision_sha256) reads the persisted step contracts of that revision.

    The cursor is the first step, in the pinned revision's execution order, without a
    clean record. Clean records are kept as-is: they are listed in skip, never rerun.
    """
    pin = (readback.get("pin") or {}).get("revision_sha256")
    if not pin:
        return {"state": "BLOCKED", "errors": ["PIN_MISSING"]}
    steps = revision_steps(pin)
    if not steps:
        return {"state": "BLOCKED", "errors": ["PINNED_REVISION_UNREADABLE"]}
    order = sorted(steps, key=lambda s: s["execution_order"])
    known = {s["step_id"]: s for s in steps}
    errors, seen = [], set()
    for r in readback.get("recorded") or []:
        sid = r.get("step_id")
        if sid not in known:
            errors.append(f"CURSOR_FOREIGN_STEP:{sid}")
        elif sid in seen:
            errors.append(f"CURSOR_DUPLICATE_STEP:{sid}")
        elif r.get("step_order") != known[sid].get("step_order"):
            errors.append(f"CURSOR_ORDER_MISMATCH:{sid}")
        seen.add(sid)
    if errors:
        return {"state": "BLOCKED", "errors": errors}
    status = {r["step_id"]: r.get("status") for r in readback.get("recorded") or []}
    skip = [s["step_id"] for s in order if status.get(s["step_id"]) == CLEAN]
    pending = [s["step_id"] for s in order if status.get(s["step_id"]) != CLEAN]
    if not pending:
        return {"state": "COMPLETE", "errors": [], "skip": skip, "revision_sha256": pin}
    nxt = pending[0]
    return {"state": "RESUME", "errors": [], "resume_step": nxt,
            "resume_kind": "RETRY" if status.get(nxt) in RETRYABLE else "FIRST_RUN",
            "skip": skip, "revision_sha256": pin,
            "current_revision_differs": readback.get("current_revision_sha256") != pin}


# --- 3. Bounded repair through the existing D07 engine --------------------------------

def repair_state(archives: list[dict], policy: dict | None, consolidate: Callable, settings: Callable) -> dict:
    """Use the existing archive chain and budget; never reset or extend them."""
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
