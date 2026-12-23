"""PROGRAMMING_ANALYSIS_STEPS: un paso por llamada. Prepara la hoja, comprueba la respuesta y registra lo que decidió el Analista.

Nunca abre el paso siguiente. Cada llamada vuelve a comprobar todo lo aceptado; un cambio anterior invalida lo que venía después.
"""
import copy
import hashlib
import json
import re
import sys
from datetime import date
from pathlib import Path

try:
    from .steps import CHECKS, READINESS, Facts, depth, prepare
except ImportError:
    from steps import CHECKS, READINESS, Facts, depth, prepare

ROOT = Path(__file__).resolve().parents[1]
SCHEMA = json.loads((ROOT / "schemas/input.schema.json").read_text(encoding="utf-8"))
CODE = "PROGRAMMING_ANALYSIS_STEPS"
GROUPS = {"G1": ("A1", "A2", "A3"), "G2": ("A4", "A5", "A6"), "G3": ("A7", "A8", "A9")}
STEPS = [s for group in GROUPS.values() for s in group]
SHORT = [s for s in STEPS if s not in ("A5", "A7", "A8")]
TYPES = {"object": dict, "array": list, "string": str, "boolean": bool, "null": type(None)}
SENSITIVE = re.compile(r"eyJ[\w-]{10,}\.[\w-]{10,}\.|-----BEGIN [A-Z ]*PRIVATE KEY|\b(?:sk|sb_secret|ghp|github_pat|AKIA)[_-]?[A-Za-z0-9_]{16,}"
                       r"|postgres(?:ql)?://[^\s:]+:[^\s@]+@|\b[\w.+-]+@[\w-]+\.[a-z]{2,}\b")
ACTIONS = {"RETURN_TO_WORKER": "Corregir la respuesta de este paso y volver a comprobar", "WAITING": "Completar lo que falta antes de abrir este paso",
           "BLOCKED_SCOPE": "Corregir el caso; ningún paso puede abrirse así"}


def sha(value):
    return hashlib.sha256(json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()).hexdigest()


def shape(rule, value, path):
    names = rule["type"] if isinstance(rule["type"], list) else [rule["type"]]
    if not any(isinstance(value, TYPES[n]) for n in names):
        return [("TYPE", path)]
    errors = []
    if "enum" in rule and value not in rule["enum"]:
        errors.append(("VALUE_NOT_ALLOWED", path))
    if isinstance(value, dict):
        errors += [("MISSING", f"{path}.{k}") for k in rule["required"] if k not in value]
        errors += [("UNKNOWN_FIELD", f"{path}.{k}") for k in value if k not in rule["properties"]]
        for key in rule["properties"].keys() & value.keys():
            errors += shape(rule["properties"][key], value[key], f"{path}.{key}")
    elif isinstance(value, list):
        if len(value) < rule.get("minItems", 0):
            errors.append(("TOO_FEW", path))
        for i, item in enumerate(value):
            errors += shape(rule["items"], item, f"{path}[{i}]")
    elif isinstance(value, str) and not re.search(r"\w", value):
        errors.append(("EMPTY_TEXT", path))
    return errors


def repeated_ids(value, path="$"):
    """Un identificador repetido dentro de una lista haría que un hallazgo tape a otro."""
    errors = []
    if isinstance(value, dict):
        for key, child in value.items():
            errors += repeated_ids(child, f"{path}.{key}")
    elif isinstance(value, list):
        ids = [v["id"] for v in value if isinstance(v, dict) and "id" in v]
        errors += [("DUPLICATE_ID", path)] * (len(ids) != len(set(ids)))
        for i, child in enumerate(value):
            errors += repeated_ids(child, f"{path}[{i}]")
    return errors


def valid_day(value):
    try:
        return date.fromisoformat(value).isoformat() == value
    except ValueError:
        return False


def owners(case, ref):
    """Negocios dueños de una fuente, según los prefijos que resolvió el catálogo para este caso."""
    text = ref.casefold()
    return {row["business"] for row in case["business_scope"] for p in row["source_prefixes"] if re.search(rf"(?<![a-z0-9_]){re.escape(p.casefold())}", text)}


def case_problems(case):
    errors = shape(SCHEMA["case"], case, "$.case")
    if errors:
        return errors
    if not all(valid_day(d) for d in [case["as_of"]] + [s[k] for s in case["sources"] for k in ("enforceable_from", "valid_until") if s[k]]):
        errors.append(("DATE_INVALID", "$.case"))
    enabled = [row["business"] for row in case["business_scope"]]
    if case["business"] not in enabled or len(enabled) != len(set(enabled)):
        errors.append(("BUSINESS_NOT_RESOLVED", "$.case.business"))
    prefixes = [p.casefold() for row in case["business_scope"] for p in row["source_prefixes"]]
    if len(prefixes) != len(set(prefixes)):
        errors.append(("PREFIX_WITH_TWO_OWNERS", "$.case.business_scope"))
    refs = [s["source_ref"] for s in case["sources"]]
    if len(refs) != len(set(refs)):
        errors.append(("DUPLICATE_SOURCE", "$.case.sources"))
    for i, row in enumerate(case["sources"]):
        named = owners(case, row["source_ref"])
        if row["business"] not in (case["business"], "SHARED") or named - {case["business"]}:
            errors.append(("MIXED_BUSINESS", f"$.case.sources[{i}]"))
        elif row["business"] != "SHARED" and not named and row["state"] not in ("CODIGO", "CONTEXTO"):
            errors.append(("SOURCE_OWNER_UNKNOWN", f"$.case.sources[{i}]"))
    errors += [("MIXED_BUSINESS", f"$.case.specialists[{i}]") for i, r in enumerate(case["specialists"]) if r["business"] != case["business"]]
    names = [r["responsibility"] for r in case["specialists"]]
    if len(names) != len(set(names)):
        errors.append(("DUPLICATE_SPECIALIST", "$.case.specialists"))
    if SENSITIVE.search(json.dumps(case, ensure_ascii=False)):
        errors.append(("SECRET_OR_PERSONAL_DATA", "$.case"))
    return errors


def inputs_of(case, answers, step):
    """Lo que el paso leyó. Si algo cambia, su aceptación deja de valer. A1 y A2 no dependen de las fuentes."""
    used = {"request": sha([case["business"], case["business_scope"], case["as_of"], case["request"]])}
    if step not in ("A1", "A2"):
        used["sources"] = sha([case["sources"], case["map"]])
    if step not in ("A1", "A2", "A3"):
        used["specialists"] = sha(case["specialists"])
    return {**used, **{s: sha(a) for s, a in answers.items() if STEPS.index(s) < STEPS.index(step)}}


def check_answer(case, answers, step, answer):
    errors = shape(SCHEMA["answers"][step], answer, f"$.{step}")
    if errors:
        return errors
    errors = repeated_ids(answer, f"$.{step}")
    if SENSITIVE.search(json.dumps(answer, ensure_ascii=False)):
        errors.append(("SECRET_OR_PERSONAL_DATA", f"$.{step}"))
    if errors:
        return errors
    CHECKS[step](Facts(case, answers), answer, lambda code, where: errors.append((code, where)))
    return errors


def group_problems(case, answers, group):
    """Comprobación grande: sigue el pedido a través del grupo, no solo cada paso por separado."""
    f, errors = Facts(case, answers), []
    outcomes = [o["id"] for o in answers["A1"]["desired_outcomes"]]
    if group == "G1":
        about = {ref for row in list(f.evidence.values()) + list(f.gaps.values()) for ref in row["about"]}
        errors += [("OUTCOME_WITHOUT_EVIDENCE", o) for o in outcomes if o not in about]
    if group == "G2":
        reached = {ref for r in f.requirements.values() for ref in r["outcome_ids"]}
        errors += [("OUTCOME_WITHOUT_REQUIREMENT", o) for o in outcomes if o not in reached]
        used = {ref for r in f.requirements.values() for ref in r["decision_ids"]}
        errors += [("DECISION_WITHOUT_REQUIREMENT", d) for d in f.decisions if d not in used]
    if group == "G3":
        final = package(case, answers)
        text = json.dumps(final["steps"], ensure_ascii=False)
        ids = list(f.specialists) + list(f.clashes) + list(f.decisions) + list(f.requirements) + list(f.unknowns) + list(f.gaps)
        errors += [("LOST_IN_PACKAGE", ref) for ref in ids if json.dumps(ref) not in text]
    return errors


class Run:
    """Reconstruye el estado desde el registro. No confía en marcas de aprobación: las vuelve a calcular."""

    def __init__(self, case, log):
        self.case, self.log = case, log or {"steps": [], "groups": [], "history": []}
        self.answers, self.stale = {}, None
        for entry in self.log["steps"]:
            if entry["step"] != self.next_step():
                self.stale = entry["step"]
                break
            sound = entry["inputs"] == inputs_of(case, self.answers, entry["step"]) and entry["sha256"] == sha(entry["answer"])
            if not sound or check_answer(case, self.answers, entry["step"], entry["answer"]):
                self.stale = entry["step"]
                break
            self.answers[entry["step"]] = entry["answer"]
        self.closed = [g["group"] for g in self.log["groups"] if self.group_done(g["group"]) and g["steps_sha256"] == self.group_sha(g["group"])]

    def path(self):
        return SHORT if Facts(self.case, self.answers).simple() else STEPS

    def next_step(self):
        return next((s for s in self.path() if s not in self.answers), None)

    def group_done(self, group):
        return all(s in self.answers for s in GROUPS[group] if s in self.path())

    def group_sha(self, group):
        last = STEPS.index(GROUPS[group][-1])
        return sha({s: a for s, a in self.answers.items() if STEPS.index(s) <= last})

    def next_allowed(self):
        for group in GROUPS:
            if group not in self.closed:
                return [f"CLOSE_GROUP {group}"] if self.group_done(group) else [f"PREPARE {self.next_step()}"]
        return ["RECEIPT"]


def package(case, answers):
    """Une los pasos sin resumirlos. El Analista responde por el contenido; la skill, por que no falte nada."""
    f = Facts(case, answers)
    later = [{"source_ref": s["source_ref"], "enforceable_from": s["enforceable_from"]} for s in case["sources"]
             if s["enforceable_from"] and s["enforceable_from"] > case["as_of"] and s["source_ref"] in {e["source_ref"] for e in f.evidence.values()}]
    return {"schema_version": "ANALYSIS_IMPLEMENTATION_PACKAGE_V1", "projection": "CANDIDATE_NOT_QUALIFIED_WITH_PG01", "case_id": case["case_id"],
            "business": case["business"], "as_of": case["as_of"], "request": case["request"], "depth": depth(f)[0],
            "not_yet_enforceable": later, "source_refs": [{k: s[k] for k in ("source_ref", "revision", "state")} for s in case["sources"]],
            "specialist_results": case["specialists"], "steps": {**answers, "specialist_ids": sorted(f.specialists)}}


def receipt(case, answers, closed):
    """Resumen que viaja como evidencia. Lista lo que el perfil no puede perder."""
    f, found = Facts(case, answers), []

    def add(kind, subject, statement, refs=()):
        found.append({"id": f"PAN-{len(found) + 1:02d}", "kind": kind, "subject": subject, "statement": statement, "source_refs": list(refs)})

    ref = lambda ids: [f.evidence[i]["source_ref"] for i in ids if i in f.evidence]
    for cid, row in f.clashes.items():
        if row["real"]:
            add("CLASH", cid, row["explanation"], ref(row["evidence_ids"]))
    for gid, row in f.gaps.items():
        add("GAP", gid, row["what"])
    for uid, row in f.unknowns.items():
        add("UNKNOWN", uid, row["what"])
    for did, row in f.decisions.items():
        if row["status"] != "STABLE":
            add("OPEN_DECISION", did, row["question"], ref(row["evidence_ids"]))
    for sid, row in f.specialists.items():
        if row["blocks"] != "NONE":
            add("SPECIALIST_BLOCK", sid, row["statement"], [s["receipt_ref"] for s in case["specialists"] if s["responsibility"] == row["responsibility"]])
    final = package(case, answers)
    for row in final["not_yet_enforceable"]:
        add("NOT_YET_ENFORCEABLE", row["source_ref"], f"{row['source_ref']} se exige desde {row['enforceable_from']}.", [row["source_ref"]])
    scopes = [{k: s[k] for k in ("id", "requirement_ids", "readiness")} for s in answers["A9"]["scopes"]]
    states = {s["readiness"] for s in scopes}
    overall = "READY" if states == {"READY"} else "PARTIAL_READY" if "READY" in states else max(states, key=READINESS.index)
    return {"skill_code": CODE, "business": case["business"], "business_scope": case["business_scope"], "as_of": case["as_of"], "case_id": case["case_id"], "request_sha256": sha(case["request"]),
            "status": "REVIEW_READY_WITH_FINDINGS" if found else "REVIEW_READY", "findings": found, "depth": depth(f)[0], "groups_closed": closed,
            "steps": {s: sha(a) for s, a in answers.items()}, "specialists": [{k: s[k] for k in ("responsibility", "resolved_profile")} for s in case["specialists"]],
            "skipped_by_short_path": [s for s in STEPS if s not in answers], "scopes": scopes,
            "package_readiness": overall, "package_sha256": sha(final), "no_write": True, "runtime_verified": False}


def execute(call):
    """call: {call, where, case, log, answer, decision}. Devuelve el registro nuevo; nunca modifica el recibido."""
    kind, where, case = call.get("call"), call.get("where", ""), call.get("case")
    log = copy.deepcopy(call.get("log")) or {"steps": [], "groups": [], "history": []}
    out = {"skill_code": CODE, "call": kind, "where": where, "status": None, "problems": [], "sheet": {}, "next_allowed": [], "log": log, "no_write": True}

    def finish(status, errors=()):
        out["status"] = status
        out["problems"] = [{"code": c, "where": w, "action": ACTIONS.get(status, "")} for c, w in errors]
        if status != "BLOCKED_SCOPE":
            out["next_allowed"] = Run(case, log).next_allowed()
        return out

    errors = case_problems(case)
    if errors:
        return finish("BLOCKED_SCOPE", errors)
    run = Run(case, log)
    if kind == "REOPEN":
        if where not in run.answers and where != run.stale:
            return finish("WAITING", [("STEP_NOT_ACCEPTED", where)])
        reason = call.get("reason", "")
        mark = {"step": where, "reason": reason, "seen": sha([case["sources"], case["map"], case["specialists"], case["request"]])}
        if not reason.strip() or any(h["step"] == where and h["seen"] == mark["seen"] and h["reason"] == reason for h in log["history"]):
            return finish("RETURN_TO_WORKER", [("REOPEN_WITHOUT_NEW_REASON", where)])
        log["history"].append({**mark, "dropped": [e["step"] for e in log["steps"] if STEPS.index(e["step"]) >= STEPS.index(where)]})
        log["steps"] = [e for e in log["steps"] if STEPS.index(e["step"]) < STEPS.index(where)]
        log["groups"] = [g for g in log["groups"] if STEPS.index(GROUPS[g["group"]][-1]) < STEPS.index(where)]
        return finish("STEP_REOPENED")
    if run.stale:
        return finish("WAITING", [("ACCEPTED_STEP_NO_LONGER_VALID", run.stale)])
    if kind == "RECEIPT":
        if run.next_allowed() != ["RECEIPT"]:
            return finish("WAITING", [("ANALYSIS_NOT_CLOSED", run.next_allowed()[0])])
        out["sheet"] = {"receipt": receipt(case, run.answers, run.closed), "package": package(case, run.answers)}
        return finish("ANALYSIS_READY")
    expected = run.next_allowed()[0]
    decision = call.get("decision")
    if kind == "DECIDE" or kind == "CLOSE_GROUP":
        errors = shape(SCHEMA["decision"], decision, "$.decision")
        if errors:
            return finish("RETURN_TO_WORKER", errors)
    if kind == "CLOSE_GROUP":
        if expected != f"CLOSE_GROUP {where}":
            return finish("WAITING", [("GROUP_NOT_READY", expected)])
        errors = group_problems(case, run.answers, where)
        if errors:
            return finish("RETURN_TO_WORKER", errors)
        if decision["value"] != "CONTINUE":
            return finish("WAITING", [("ANALYST_DID_NOT_CONTINUE", decision["value"])])
        log["groups"].append({"group": where, "steps_sha256": run.group_sha(where), "decision": decision})
        return finish("GROUP_CLOSED")
    if kind not in ("PREPARE", "CHECK", "DECIDE") or expected != f"PREPARE {where}":
        return finish("WAITING", [("STEP_OUT_OF_ORDER", expected)])
    out["sheet"] = prepare(Facts(case, run.answers), where)
    if kind == "PREPARE":
        return finish("STEP_READY")
    errors = check_answer(case, run.answers, where, call.get("answer"))
    if errors:
        return finish("RETURN_TO_WORKER", errors)
    if where == "A2":
        level, why = depth(Facts(case, {**run.answers, "A2": call["answer"]}))
        out["sheet"]["depth"] = {"level": level, "why": why}
    if kind == "CHECK":
        return finish("STEP_READY")
    if decision["value"] != "CONTINUE" or (where == "A8" and call["answer"]["decision"] == "CONTINUE"):
        return finish("WAITING", [("ANALYST_DID_NOT_CONTINUE", decision["value"])])
    log["steps"].append({"step": where, "inputs": inputs_of(case, run.answers, where), "answer": call["answer"], "sha256": sha(call["answer"]), "decision": decision})
    return finish("STEP_ACCEPTED")


if __name__ == "__main__":
    data = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8")) if len(sys.argv) > 1 else json.load(sys.stdin)
    print(json.dumps(execute(data), ensure_ascii=False, indent=2))
