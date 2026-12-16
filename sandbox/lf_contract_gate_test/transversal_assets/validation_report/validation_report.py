"""Shared validation report: every domain runs, every FAIL is kept.

Standard rules (docs/lf_construction_standard_v1.md, Requisitos universales):
1. A validator evaluates all declared domains in one run and returns the full
   set of failures (domain + code). The verdict stays fail-closed.
2. The deterministic layer (schema, types, hashes, authority, transitions)
   runs first, in code and at zero tokens. Cognitive evaluators run only if it
   passes.

This module is additive and has no consumers yet. Existing validators keep
their behavior until they migrate in their own PR.

Optional file output: when LF_VALIDATION_REPORT_DIR is set, raise_if_failed()
(or write_report()) writes the result as JSON in that directory, so a CI
carrier can read the report as data. Unset, nothing is written.
"""
from __future__ import annotations

import json
import os
import re
import uuid
from pathlib import Path
from typing import Any, Callable, Iterable

PASS = "PASS"
FAIL = "FAIL"
NOT_RUN = "NOT_RUN"
DOMAIN_CHECK_ERROR = "DOMAIN_CHECK_ERROR"
DETERMINISTIC_LAYER_FAILED = "DETERMINISTIC_LAYER_FAILED"
REPORT_DIR_ENV = "LF_VALIDATION_REPORT_DIR"
REPORT_SCHEMA = "lf-validation-report/v1"
_NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9_.-]{0,79}")


class ValidationFailed(RuntimeError):
    """Fail-closed error. str() is the first code, like the legacy require()."""

    def __init__(self, failures: list[dict[str, Any]]):
        self.failures = failures
        super().__init__(failures[0]["code"] if failures else "VALIDATION_FAILED")


class ValidationReport:
    def __init__(self, domains: Iterable[str] = (), name: str = "report"):
        if not isinstance(name, str) or not _NAME.fullmatch(name):
            raise ValueError("INVALID_REPORT_NAME")
        self.name = name
        self._domains: dict[str, str] = {d: NOT_RUN for d in domains}
        self._failures: list[dict[str, Any]] = []

    def _touch(self, domain: str) -> None:
        if self._domains.get(domain, NOT_RUN) == NOT_RUN:
            self._domains[domain] = PASS

    def check(self, domain: str, ok: Any, code: str, detail: Any = None) -> bool:
        """Record one condition. Never raises."""
        self._touch(domain)
        if not ok:
            self._domains[domain] = FAIL
            item = {"domain": domain, "code": code}
            if detail is not None:
                item["detail"] = detail
            self._failures.append(item)
            return False
        return True

    def run_domain(self, domain: str, fn: Callable[["ValidationReport"], Any]) -> None:
        """Run a domain's checks; an exception there fails only that domain."""
        self._touch(domain)
        try:
            fn(self)
        except Exception as exc:  # noqa: BLE001 - isolate one domain's crash
            self.check(domain, False, DOMAIN_CHECK_ERROR, type(exc).__name__ + ": " + str(exc))

    def check_typed(self, domain: str, payload: Any,
                    validator: Callable[[Any], Any], code: str) -> bool:
        """Typed-schema check. validator returns bool or a list of error strings."""
        try:
            res = validator(payload)
        except Exception as exc:  # noqa: BLE001
            return self.check(domain, False, code, type(exc).__name__ + ": " + str(exc))
        if isinstance(res, bool):
            return self.check(domain, res, code)
        errors = list(res or [])
        if not errors:
            return self.check(domain, True, code)
        for err in errors:
            self.check(domain, False, code, err)
        return False

    @property
    def passed(self) -> bool:
        return not self._failures and NOT_RUN not in self._domains.values()

    @property
    def failures(self) -> list[dict[str, Any]]:
        return list(self._failures)

    def result(self) -> dict[str, Any]:
        missing = [d for d, s in self._domains.items() if s == NOT_RUN]
        return {
            "verdict": PASS if self.passed else FAIL,
            "domains": dict(self._domains),
            "failures": self.failures,
            "failure_count": len(self._failures),
            "domains_not_run": missing,
        }

    def write_report(self) -> Path | None:
        """Write the result to $LF_VALIDATION_REPORT_DIR; no-op when unset.

        One new file per call (<name>-<random>.json), written atomically.
        A write error propagates: a CI run that asked for the report must not
        silently lose it.
        """
        target = os.environ.get(REPORT_DIR_ENV)
        if not target:
            return None
        directory = Path(target)
        directory.mkdir(parents=True, exist_ok=True)
        path = directory / f"{self.name}-{uuid.uuid4().hex[:12]}.json"
        tmp = path.with_suffix(".json.tmp")
        payload = {"schema_version": REPORT_SCHEMA, "name": self.name, **self.result()}
        tmp.write_text(json.dumps(payload, sort_keys=True, ensure_ascii=False, default=str) + "\n",
                       encoding="utf-8")
        os.replace(tmp, path)
        return path

    def raise_if_failed(self) -> dict[str, Any]:
        """Fail closed with every failure attached; return the result on PASS."""
        self.write_report()
        res = self.result()
        if res["verdict"] != PASS:
            failures = self.failures or [
                {"domain": d, "code": "DOMAIN_NOT_EVALUATED"} for d in res["domains_not_run"]]
            raise ValidationFailed(failures)
        return res


def run_layers(deterministic: Callable[[], ValidationReport],
               cognitive: Callable[[ValidationReport], Any]) -> dict[str, Any]:
    """Deterministic layer first; the cognitive evaluator runs only on PASS."""
    report = deterministic()
    det = report.result()
    if det["verdict"] != PASS:
        return {"verdict": FAIL, "deterministic": det, "cognitive": None,
                "cognitive_invoked": False, "code": DETERMINISTIC_LAYER_FAILED}
    cog = cognitive(report)
    return {"verdict": None, "deterministic": det, "cognitive": cog,
            "cognitive_invoked": True, "code": None}
