#!/usr/bin/env python3
"""Fail-closed exact-head gate for Train-required check runs.

The workflow invokes this script from its trusted checkout of current main, so
both this code and its versioned check list come from main, never the PR head.

Each required check is accepted only from its expected emitter, versioned in the
same file (required_check_emitters: GitHub App slug + workflow path). The
workflow path is resolved by joining the check run's check_suite.id with the
workflow runs of the exact head (actions/runs?head_sha=...). A check run with
the right name from any other app or workflow blocks.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any, Mapping

FIX_EMITTER = (
    " fix=si el check se movio a otro workflow o app legitimo, actualiza required_check_emitters "
    "en lf_train_required_pre_apply_checks_v1.json con un PR previo a main; si no, renombra el job "
    "del otro emisor para que no use el nombre de un check obligatorio"
)
FIX_UNRESOLVED = (
    " fix=quita y vuelve a poner ready-to-merge cuando el workflow del check figure en "
    "actions/runs?head_sha=<head>; si el workflow no corrio en este head, relanzalo"
)
FIX_RUNS = " fix=reintenta el Train; si persiste, revisa que el job tenga permiso actions: read"
FIX_CONFIG = (
    " fix=cada check de required_checks necesita una entrada en required_check_emitters con "
    "app_slug y workflow_path (.github/workflows/...); corrige el JSON por PR"
)

DEFAULT_CHECKS_FILE = Path(__file__).with_name("lf_train_required_pre_apply_checks_v1.json")
WAIT = 10
BLOCK = 2


def load_required_checks(path: Path = DEFAULT_CHECKS_FILE) -> tuple[str, ...]:
    try:
        document = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise ValueError(f"FAIL_TRAIN_REQUIRED_CHECKS_CONFIG_INVALID path={path}") from exc
    checks = document.get("required_checks") if isinstance(document, dict) else None
    if not isinstance(document, dict) or document.get("schema_version") != "lf-train-required-pre-apply-checks/v1":
        raise ValueError("FAIL_TRAIN_REQUIRED_CHECKS_CONFIG_SCHEMA")
    if (not isinstance(checks, list) or not checks
            or any(not isinstance(name, str) or not name.strip() for name in checks)
            or len(set(checks)) != len(checks)):
        raise ValueError("FAIL_TRAIN_REQUIRED_CHECKS_CONFIG_INVALID")
    return tuple(checks)


def load_required_check_emitters(path: Path = DEFAULT_CHECKS_FILE) -> dict[str, dict[str, str]]:
    """Expected emitter per required check; every required check must have exactly one."""
    required = load_required_checks(path)
    document = json.loads(path.read_text(encoding="utf-8"))
    emitters = document.get("required_check_emitters")
    if not isinstance(emitters, dict) or set(emitters) != set(required):
        raise ValueError("FAIL_TRAIN_REQUIRED_CHECK_EMITTERS_CONFIG_INVALID" + FIX_CONFIG)
    for name, emitter in emitters.items():
        if (not isinstance(emitter, dict) or set(emitter) != {"app_slug", "workflow_path"}
                or not all(isinstance(v, str) and v.strip() for v in emitter.values())
                or not emitter["workflow_path"].startswith(".github/workflows/")):
            raise ValueError(f"FAIL_TRAIN_REQUIRED_CHECK_EMITTERS_CONFIG_INVALID check={name}" + FIX_CONFIG)
    return {name: dict(emitter) for name, emitter in emitters.items()}


def _workflow_paths_by_suite(workflow_runs: Any, expected_head: str) -> dict[Any, str] | None:
    pages = workflow_runs if isinstance(workflow_runs, list) else [workflow_runs]
    if not pages or any(not isinstance(p, dict) or not isinstance(p.get("workflow_runs"), list) for p in pages):
        return None
    paths: dict[Any, str] = {}
    for page in pages:
        for run in page["workflow_runs"]:
            if (isinstance(run, dict) and run.get("head_sha") == expected_head
                    and run.get("check_suite_id") is not None and isinstance(run.get("path"), str)):
                paths[run["check_suite_id"]] = run["path"]
    return paths


def _emitter_of(row: dict[str, Any], suite_paths: dict[Any, str]) -> tuple[str | None, str | None]:
    app = row.get("app") if isinstance(row.get("app"), dict) else {}
    suite = row.get("check_suite") if isinstance(row.get("check_suite"), dict) else {}
    return app.get("slug"), suite_paths.get(suite.get("id"))


def evaluate(payload: Any, expected_head: str, required_checks: tuple[str, ...], *, final: bool = False,
             emitters: Mapping[str, Mapping[str, str]] | None = None,
             workflow_runs: Any = None) -> tuple[int, str]:
    pages = payload if isinstance(payload, list) else [payload]
    if not pages or any(not isinstance(page, dict) or not isinstance(page.get("check_runs"), list) for page in pages):
        return BLOCK, "FAIL_TRAIN_PASE_CHECKS_INVALID"
    suite_paths: dict[Any, str] = {}
    if emitters is not None:
        if set(emitters) != set(required_checks):
            return BLOCK, "FAIL_TRAIN_REQUIRED_CHECK_EMITTERS_CONFIG_INVALID" + FIX_CONFIG
        resolved = _workflow_paths_by_suite(workflow_runs, expected_head)
        if resolved is None:
            return BLOCK, "FAIL_TRAIN_WORKFLOW_RUNS_INVALID" + FIX_RUNS
        suite_paths = resolved

    runs = [row for page in pages for row in page["check_runs"]]
    for name in required_checks:
        matching = [row for row in runs if isinstance(row, dict) and row.get("name") == name]
        if not matching:
            code = "FAIL" if final else "WAIT"
            return (BLOCK if final else WAIT), f"{code}_TRAIN_REQUIRED_CHECK_MISSING check={name}"

        exact_head = [row for row in matching if row.get("head_sha") == expected_head]
        if not exact_head:
            latest = max(matching, key=_run_recency_key)
            observed_head = latest.get("head_sha")
            return BLOCK, (
                f"FAIL_TRAIN_REQUIRED_CHECK_HEAD_MISMATCH check={name} "
                f"expected={expected_head} observed={observed_head or 'NOT_OBSERVED'}"
            )

        if emitters is not None:
            want = emitters[name]
            expected_rows, unresolved = [], []
            for row in exact_head:
                app_slug, workflow_path = _emitter_of(row, suite_paths)
                if app_slug != want["app_slug"]:
                    return BLOCK, (
                        f"FAIL_TRAIN_REQUIRED_CHECK_UNEXPECTED_EMITTER check={name} "
                        f"app={app_slug or 'NOT_OBSERVED'} expected_app={want['app_slug']}" + FIX_EMITTER
                    )
                if workflow_path is None:
                    unresolved.append(row)
                elif workflow_path != want["workflow_path"]:
                    return BLOCK, (
                        f"FAIL_TRAIN_REQUIRED_CHECK_UNEXPECTED_EMITTER check={name} "
                        f"workflow={workflow_path} expected_workflow={want['workflow_path']}" + FIX_EMITTER
                    )
                else:
                    expected_rows.append(row)
            if unresolved:
                # The workflow-runs readback can lag behind check runs.
                code = "FAIL" if final else "WAIT"
                return (BLOCK if final else WAIT), (
                    f"{code}_TRAIN_REQUIRED_CHECK_EMITTER_UNRESOLVED check={name} "
                    f"expected_workflow={want['workflow_path']}" + (FIX_UNRESOLVED if final else "")
                )
            exact_head = expected_rows

        # Multiple attempts can exist for the same check and head. Only the
        # newest exact-head attempt governs; older attempts may be cancelled
        # when the workflow uses cancel-in-progress.
        latest = max(exact_head, key=_run_recency_key)

        if latest.get("status") != "completed":
            if final:
                return BLOCK, (
                    f"FAIL_TRAIN_REQUIRED_CHECK_NOT_COMPLETED check={name} "
                    f"status={latest.get('status') or 'NOT_OBSERVED'}"
                )
            return WAIT, (
                f"WAIT_TRAIN_REQUIRED_CHECK_PENDING check={name} "
                f"status={latest.get('status') or 'NOT_OBSERVED'}"
            )

        conclusion = latest.get("conclusion")
        if conclusion != "success":
            return BLOCK, (
                f"FAIL_TRAIN_REQUIRED_CHECK_NOT_SUCCESS check={name} "
                f"conclusion={conclusion or 'NOT_OBSERVED'}"
            )

    return 0, "PASS_TRAIN_REQUIRED_PASE_CHECKS"


def _run_recency_key(row: dict[str, Any]) -> tuple[int, int | str, str]:
    """Order API check runs by numeric id, falling back to started_at."""
    run_id = row.get("id")
    try:
        if run_id is not None:
            return (1, int(run_id), str(row.get("started_at") or ""))
    except (TypeError, ValueError):
        pass
    return (0, str(row.get("started_at") or ""), "")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--head-sha", required=True)
    parser.add_argument("--checks-file", type=Path, default=DEFAULT_CHECKS_FILE)
    parser.add_argument("--final", action="store_true")
    parser.add_argument("--workflow-runs-file", type=Path, required=True,
                        help="actions/runs?head_sha=<head> (paginated, slurped) to resolve check emitters")
    args = parser.parse_args()
    try:
        required_checks = load_required_checks(args.checks_file)
        emitters = load_required_check_emitters(args.checks_file)
        payload = json.load(sys.stdin)
    except ValueError as exc:
        print(str(exc))
        return BLOCK
    except (json.JSONDecodeError, UnicodeDecodeError):
        print("FAIL_TRAIN_PASE_CHECKS_INVALID")
        return BLOCK
    try:
        workflow_runs = json.loads(args.workflow_runs_file.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError, UnicodeDecodeError):
        print("FAIL_TRAIN_WORKFLOW_RUNS_INVALID" + FIX_RUNS)
        return BLOCK
    code, message = evaluate(payload, args.head_sha, required_checks, final=args.final,
                             emitters=emitters, workflow_runs=workflow_runs)
    print(message)
    return code


if __name__ == "__main__":
    raise SystemExit(main())
