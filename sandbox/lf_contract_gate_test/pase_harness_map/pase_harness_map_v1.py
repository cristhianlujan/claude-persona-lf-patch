#!/usr/bin/env python3
"""PASE_HARNESS_MAP carrier: controles del mapa Harness sobre un PR (HM01, HM02).

Código de confianza: corre desde un checkout de main. Las reglas
(lf_pase_harness_map_rules_v1.json) y el clasificador (scripts/lf_harness_map_v3.py)
se leen de ese checkout y no hay opción para leerlos de otro lado. Del PR solo se leen
el cuerpo y las etiquetas, con un GET fresco a la API de GitHub. Nunca se leen ni se
ejecutan archivos del PR.

Cada control tiene modo shadow o blocking en el JSON de reglas. Shadow reporta y no
falla. Solo un control blocking que falla devuelve exit 1; un error de infraestructura
devuelve exit 2.
"""
from __future__ import annotations

import argparse
import importlib.util
import json
import os
import re
import secrets
import sys
from pathlib import Path
from typing import Any
from urllib.request import Request, urlopen

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
RULES_PATH = HERE / "lf_pase_harness_map_rules_v1.json"
CLASSIFIER_PATH = ROOT / "scripts" / "lf_harness_map_v3.py"

RULES_SCHEMA = "lf-pase-harness-map-rules/v1"
RESULT_SCHEMA = "lf-pase-harness-map-result/v1"
CARRIER = "PASE_HARNESS_MAP"
CONTROL_IDS = ("HM01", "HM02", "HM03", "HM04", "HM05")
IMPLEMENTED = ("HM01", "HM02")
# HM03 es solo aviso: nunca bloquea y no entra al orden de activación.
ADVISORY_ONLY = ("HM03",)
MODES = {"shadow", "blocking"}
LABEL_FAMILIES = ("blk:", "t:", "dec:")


class RulesError(ValueError):
    pass


# ---------------------------------------------------------------- trusted inputs

def load_classifier(path: Path = CLASSIFIER_PATH):
    spec = importlib.util.spec_from_file_location("lf_harness_map_v3_trusted", path)
    if spec is None or spec.loader is None:
        raise RulesError("FAIL_HM_CLASSIFIER_LOAD")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def validate_rules(rules: Any) -> dict:
    if not isinstance(rules, dict) or rules.get("schema_version") != RULES_SCHEMA:
        raise RulesError("FAIL_HM_RULES_SCHEMA")
    if rules.get("carrier") != CARRIER:
        raise RulesError("FAIL_HM_RULES_CARRIER")
    controls = rules.get("controls")
    if not isinstance(controls, list):
        raise RulesError("FAIL_HM_RULES_CONTROLS")
    ids = [c.get("control_id") if isinstance(c, dict) else None for c in controls]
    if sorted(ids, key=str) != sorted(CONTROL_IDS):
        raise RulesError("FAIL_HM_RULES_CONTROL_SET:" + ",".join(map(str, ids)))
    for c in controls:
        cid = c["control_id"]
        if c.get("carrier") != CARRIER:
            raise RulesError("FAIL_HM_RULES_CONTROL_CARRIER:" + cid)
        if c.get("mode") not in MODES:
            raise RulesError("FAIL_HM_RULES_MODE:" + cid)
        if c.get("implemented") is not (cid in IMPLEMENTED):
            raise RulesError("FAIL_HM_RULES_IMPLEMENTED_DRIFT:" + cid)
        if cid in ADVISORY_ONLY and (c["mode"] != "shadow" or c.get("allowed_modes") != ["shadow"]):
            raise RulesError("FAIL_HM_RULES_ADVISORY_ONLY_BLOCKING:" + cid)
        if c["mode"] == "blocking" and not c["implemented"]:
            raise RulesError("FAIL_HM_RULES_BLOCKING_WITHOUT_CARRIER:" + cid)
    if rules.get("advisory_only") != list(ADVISORY_ONLY):
        raise RulesError("FAIL_HM_RULES_ADVISORY_ONLY")
    order = rules.get("activation_order")
    expected_order = sorted(set(CONTROL_IDS) - set(ADVISORY_ONLY))
    if not isinstance(order, list) or len(order) != len(set(order)) or sorted(order) != expected_order:
        raise RulesError("FAIL_HM_RULES_ACTIVATION_ORDER")
    scope = rules.get("scope")
    if (not isinstance(scope, dict) or scope.get("status") not in {"PROVISIONAL", "FINAL"}
            or scope.get("applies_when_map_block") is not True
            or not isinstance(scope.get("applies_when_label_prefixes"), list)
            or not set(scope["applies_when_label_prefixes"]) <= set(LABEL_FAMILIES)):
        raise RulesError("FAIL_HM_RULES_SCOPE")
    labels = rules.get("labels")
    if not isinstance(labels, dict) or not all(
            isinstance(labels.get(k), str) and labels[k] for k in ("merge", "out_of_map")):
        raise RulesError("FAIL_HM_RULES_LABELS")
    return rules


def load_rules(path: Path = RULES_PATH) -> dict:
    return validate_rules(json.loads(path.read_text(encoding="utf-8")))


# ---------------------------------------------------------------- PR data (GET only)

def fetch_pr(repo: str, number: int, token: str, opener=urlopen) -> dict:
    if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repo or ""):
        raise ValueError("FAIL_HM_REPOSITORY")
    if not isinstance(number, int) or number < 1:
        raise ValueError("FAIL_HM_PR_NUMBER")
    req = Request(f"https://api.github.com/repos/{repo}/pulls/{number}",
                  headers={"Accept": "application/vnd.github+json",
                           "Authorization": "Bearer " + token,
                           "X-GitHub-Api-Version": "2022-11-28",
                           "User-Agent": "lf-pase-harness-map-v1"}, method="GET")
    with opener(req, timeout=30) as response:
        pr = json.load(response)
    if not isinstance(pr, dict) or pr.get("number") != number:
        raise ValueError("FAIL_HM_PR_READBACK")
    return pr


def pr_view(pr: dict) -> dict:
    """The only PR data the controls see: number, head SHA, body and label names."""
    labels = sorted({x["name"] for x in pr.get("labels", []) if isinstance(x, dict)
                     and isinstance(x.get("name"), str)})
    return {"number": pr.get("number"), "head_sha": (pr.get("head") or {}).get("sha"),
            "body": pr.get("body") or "", "labels": labels}


# ---------------------------------------------------------------- controls

def _finding(control: str, code: str, target: str, fix: str) -> dict:
    return {"control": control, "code": code, "target": target, "fix": fix}


def _raw_block(mod, body: str) -> tuple[Any, str | None]:
    """Raw JSON of the block plus a structural problem, or (None, reason)."""
    if body.count(mod.START) != 1 or body.count(mod.END) != 1 or \
            body.index(mod.START) > body.index(mod.END):
        return None, f"usa un solo bloque, con {mod.START} antes de {mod.END}"
    raw, trailing = body.split(mod.START, 1)[1].split(mod.END, 1)
    try:
        data = json.loads(raw, object_pairs_hook=mod.no_duplicate_keys)
    except json.JSONDecodeError as exc:
        return None, "JSON inválido: " + exc.msg
    except ValueError as exc:
        return None, str(exc)
    return data, ("el bloque debe ser lo último del cuerpo" if trailing.strip() else None)


def check_hm01(mod, view: dict, rules: dict) -> tuple[list[dict], Any]:
    """El PR declara bloque, tramo y decisión; las etiquetas coinciden (manda el bloque)."""
    body = view["body"]
    out: list[dict] = []
    if mod.START not in body and mod.END not in body:
        fields = ", ".join(sorted(mod.FIELDS))
        out.append(_finding("HM01", "PASE_HM01_MAP_BLOCK_MISSING", "cuerpo del PR",
                            f"Agrega al final del cuerpo {mod.START} {{...}} {mod.END} con: {fields}."))
        return out, None
    data, reason = _raw_block(mod, body)
    if data is None or not isinstance(data, dict):
        out.append(_finding("HM01", "PASE_HM01_MAP_INVALID", "bloque harness-map",
                            "Corrige el bloque harness-map: " + (reason or "debe ser un objeto JSON") + "."))
        return out, None
    if reason:
        out.append(_finding("HM01", "PASE_HM01_MAP_INVALID", "bloque harness-map",
                            "Corrige el bloque harness-map: " + reason + "."))
    for field in sorted(mod.FIELDS - set(data)):
        out.append(_finding("HM01", "PASE_HM01_FIELD_MISSING", "harness-map." + field,
                            f"Agrega el campo {field} al bloque harness-map."))
    for field in sorted(set(data) - mod.FIELDS - mod.OPTIONAL_FIELDS):
        out.append(_finding("HM01", "PASE_HM01_FIELD_UNKNOWN", "harness-map." + field,
                            f"Quita el campo {field} del bloque harness-map."))
    if "tramo" in data and data["tramo"] not in mod.TRAMOS:
        out.append(_finding("HM01", "PASE_HM01_FIELD_INVALID", "harness-map.tramo",
                            "Usa en tramo uno de: " + ", ".join(sorted(mod.TRAMOS)) + "."))
    if "decision" in data and data["decision"] not in mod.DECISIONS:
        out.append(_finding("HM01", "PASE_HM01_FIELD_INVALID", "harness-map.decision",
                            "Usa en decision uno de: " + ", ".join(sorted(mod.DECISIONS)) + "."))
    blocks = data.get("blocks")
    if "blocks" in data and (not mod.string_list(blocks) or not blocks
                             or not set(blocks) <= mod.BLOCKS):
        out.append(_finding("HM01", "PASE_HM01_FIELD_INVALID", "harness-map.blocks",
                            "Usa en blocks una lista no vacía, sin repetir, de letras A-O."))
    elif "blocks" in data and "primary_block" in data and data["primary_block"] != blocks[0]:
        out.append(_finding("HM01", "PASE_HM01_FIELD_INVALID", "harness-map.primary_block",
                            f"Pon primary_block igual al primer elemento de blocks ({blocks[0]})."))
    if out:
        return out, data
    try:
        parsed = mod.parse(body)
    except (ValueError, TypeError, KeyError) as exc:
        return [_finding("HM01", "PASE_HM01_MAP_INVALID", "bloque harness-map",
                         f"Corrige el bloque harness-map: {exc}.")], data
    expected = mod.expected_labels(parsed)
    current = {x for x in view["labels"] if x.startswith(LABEL_FAMILIES)}
    for prefix in LABEL_FAMILIES:
        missing = sorted(x for x in expected - current if x.startswith(prefix))
        extra = sorted(x for x in current - expected if x.startswith(prefix))
        if len(missing) == 1 and len(extra) == 1:
            out.append(_finding("HM01", "PASE_HM01_LABEL_MISMATCH", "etiqueta " + extra[0],
                                f"Cambia la etiqueta {extra[0]} por {missing[0]} (manda el bloque harness-map)."))
            continue
        for label in missing:
            out.append(_finding("HM01", "PASE_HM01_LABEL_MISSING", "etiqueta " + label,
                                f"Agrega la etiqueta {label} (manda el bloque harness-map)."))
        for label in extra:
            out.append(_finding("HM01", "PASE_HM01_LABEL_EXTRA", "etiqueta " + label,
                                f"Quita la etiqueta {label} (manda el bloque harness-map)."))
    return out, parsed


def check_hm02(view: dict, rules: dict, data: Any) -> list[dict]:
    """Con dec:espera (en el bloque o en la etiqueta) no puede haber ready-to-merge."""
    merge = rules["labels"]["merge"]
    if merge not in view["labels"]:
        return []
    sources = []
    if isinstance(data, dict) and data.get("decision") == "espera":
        sources.append("el bloque")
    if "dec:espera" in view["labels"]:
        sources.append("la etiqueta dec:espera")
    if not sources:
        return []
    return [_finding("HM02", "PASE_HM02_ESPERA_WITH_READY_TO_MERGE", "etiqueta " + merge,
                     f"La decisión es espera ({' y '.join(sources)}): quita {merge}, o cambia "
                     "decision en el bloque harness-map (y su etiqueta dec:) a integra o absorbe.")]


# ---------------------------------------------------------------- evaluation

def evaluate(pr: dict, rules: dict, mod) -> dict:
    validate_rules(rules)
    view = pr_view(pr)
    scope = rules["scope"]
    has_block = mod.START in view["body"] or mod.END in view["body"]
    prefixes = tuple(scope["applies_when_label_prefixes"])
    harness_labels = [x for x in view["labels"] if x.startswith(prefixes)]
    in_scope = (scope["applies_when_map_block"] and has_block) or bool(harness_labels)
    marked = mod.out_of_map({"body": view["body"],
                             "labels": [{"name": x} for x in view["labels"]]})
    notices: list[dict] = []
    if marked is not None and marked["reason"] is None:
        notices.append({"code": "PASE_HM_OUT_OF_MAP_REASON_MISSING", "target": "cuerpo del PR",
                        "fix": "Agrega una línea 'fuera-de-mapa: <motivo>' al cuerpo (aviso, no bloquea)."})
    if marked is not None and in_scope:
        notices.append({"code": "PASE_HM_OUT_OF_MAP_CONFLICT", "target": "etiqueta fuera-de-mapa",
                        "fix": "El PR declara harness-map y lleva fuera-de-mapa: quita una de las dos "
                               "(se aplican los controles porque manda el bloque)."})

    modes = {c["control_id"]: c["mode"] for c in rules["controls"]}
    controls: dict[str, dict] = {}
    if in_scope:
        hm01, data = check_hm01(mod, view, rules)
        results = {"HM01": hm01, "HM02": check_hm02(view, rules, data)}
    else:
        results = {}
    for c in rules["controls"]:
        cid = c["control_id"]
        if not in_scope:
            verdict, findings = "NOT_APPLICABLE", []
        elif not c["implemented"]:
            verdict, findings = "NOT_IMPLEMENTED", []
        else:
            findings = results[cid]
            verdict = "FAIL" if findings else "PASS"
        controls[cid] = {"mode": modes[cid], "verdict": verdict, "findings": findings}
    blocking = sorted(cid for cid, r in controls.items()
                      if r["verdict"] == "FAIL" and r["mode"] == "blocking")
    shadow = sorted(cid for cid, r in controls.items()
                    if r["verdict"] == "FAIL" and r["mode"] == "shadow")
    if not in_scope:
        status = "NOT_APPLICABLE_OUT_OF_MAP" if marked is not None else "NOT_APPLICABLE"
    elif blocking:
        status = "FAIL_BLOCKING"
    elif shadow:
        status = "FAIL_SHADOW"
    else:
        status = "PASS"
    return {
        "schema_version": RESULT_SCHEMA,
        "carrier": CARRIER,
        "pr": view["number"],
        "head_sha": view["head_sha"],
        "scope_status": scope["status"],
        "in_scope": in_scope,
        "out_of_map": marked,
        "status": status,
        "blocking_failed": blocking,
        "shadow_failed": shadow,
        "controls": controls,
        "notices": notices,
    }


def exit_code(result: dict) -> int:
    return 1 if result["blocking_failed"] else 0


# ---------------------------------------------------------------- output

def _escape(value: str) -> str:
    return value.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")


def render_markdown(result: dict) -> str:
    lines = [f"### PASE / harness-map — {result['status']}",
             f"- PR #{result['pr']} head `{result['head_sha']}`; alcance `{result['scope_status']}`"]
    if result["out_of_map"] is not None:
        lines.append(f"- fuera-de-mapa: {result['out_of_map']['reason'] or '(sin motivo)'}")
    lines += ["", "| control | modo | resultado | código | afecta | corrección |",
              "|---|---|---|---|---|---|"]
    def cell(text: str) -> str:
        return text.replace("|", "\\|").replace("\n", " ")
    for cid, r in result["controls"].items():
        if not r["findings"]:
            lines.append(f"| {cid} | {r['mode']} | {r['verdict']} | | | |")
        for f in r["findings"]:
            lines.append(f"| {cid} | {r['mode']} | {r['verdict']} | `{f['code']}` | "
                         f"{cell(f['target'])} | {cell(f['fix'])} |")
    for n in result["notices"]:
        lines.append(f"\n> aviso `{n['code']}`: {cell(n['fix'])}")
    return "\n".join(lines) + "\n"


def emit(result: dict, stream=sys.stdout) -> None:
    # PR text never reaches the runner as a workflow command.
    token = secrets.token_hex(16)
    print(f"::stop-commands::{token}", file=stream)
    print(json.dumps(result, ensure_ascii=False, indent=2, sort_keys=True), file=stream)
    print(f"::{token}::", file=stream)
    for cid, r in result["controls"].items():
        level = "error" if r["mode"] == "blocking" else "warning"
        for f in r["findings"]:
            print(f"::{level} title={cid} {f['code']} ({r['mode']})::"
                  + _escape(f"{f['target']}: {f['fix']}"), file=stream)
    for n in result["notices"]:
        print("::notice title=" + n["code"] + "::" + _escape(n["fix"]), file=stream)


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--repo", default=os.environ.get("GITHUB_REPOSITORY"))
    ap.add_argument("--pr", type=int, required=True)
    ap.add_argument("--pr-json", help="fixture del PR (pruebas); sin esto se hace GET a la API")
    ap.add_argument("--output-json")
    ap.add_argument("--summary", default=os.environ.get("GITHUB_STEP_SUMMARY"))
    args = ap.parse_args(argv)
    try:
        rules = load_rules()
        mod = load_classifier()
        if args.pr_json:
            pr = json.loads(Path(args.pr_json).read_text(encoding="utf-8"))
        else:
            token = os.environ.get("GH_TOKEN")
            if not token:
                raise ValueError("FAIL_HM_TOKEN_MISSING")
            pr = fetch_pr(args.repo, args.pr, token)
        if pr.get("number") != args.pr:
            raise ValueError("FAIL_HM_PR_NUMBER_MISMATCH")
        result = evaluate(pr, rules, mod)
    except (RulesError, ValueError, OSError) as exc:
        print("FAIL_HM_INFRASTRUCTURE " + type(exc).__name__ + ": " + str(exc))
        return 2
    emit(result)
    if args.output_json:
        Path(args.output_json).parent.mkdir(parents=True, exist_ok=True)
        Path(args.output_json).write_text(json.dumps(result, ensure_ascii=False, indent=2,
                                                     sort_keys=True) + "\n", encoding="utf-8")
    if args.summary:
        with open(args.summary, "a", encoding="utf-8") as handle:
            handle.write(render_markdown(result))
    return exit_code(result)


if __name__ == "__main__":
    sys.exit(main())
