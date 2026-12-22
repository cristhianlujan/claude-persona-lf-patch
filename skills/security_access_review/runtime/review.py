"""Comparación determinista de reglas de seguridad y accesos. Solo lee su entrada; no consulta ni escribe nada."""
import itertools
import json
import re
import sys
from datetime import date
from pathlib import Path

BUSINESSES = {"LF", "SALY"}
# Un identificador del otro negocio delata una mezcla, aunque la entrada declare otra cosa.
FOREIGN = {"LF": re.compile(r"\bsaly\.|\bSALY-"), "SALY": re.compile(r"\blf_ops\.")}
BINDING = {"VIGENTE", "PUBLICADA"}
OPPOSED = {"REQUIRE": "NOT_REQUIRE", "ALLOW": "DENY"}
DECISIONS = {"CONTROL": {"REQUIRE", "NOT_REQUIRE"}, "ACCESS": {"ALLOW", "DENY"}}
MAX_STATES = 50000
# Situaciones de abuso que cada tema obliga a mirar. Sin ellas el silencio parecería un buen resultado.
MOMENTS = {
    "AUTHENTICATION": ("RECOGNIZED", "STOLEN_OR_COMPROMISED", "REVOKED", "RECOVERY"),
    "SESSION": ("RECOGNIZED", "STOLEN_OR_COMPROMISED", "REVOKED", "RECOVERY"),
    "TENANT_ISOLATION": ("CROSS_TENANT",),
    "MONEY_MOVEMENT": ("REPEATED_REQUEST", "SELF_APPROVAL", "DESTINATION_CHANGE", "FORMER_USER", "UNAUTHORIZED_ADJUSTMENT"),
    "PERMISSIONS": (), "SECRETS": (),
    "PERSONAL_DATA": ("DATA_EXIT", "DIRECT_DATA_ACCESS"), "EXTERNAL_PROVIDER": ("DATA_EXIT",),
}
# Palabras de la cita que no encajan con la decisión. Solo avisan: el juez lee la regla completa.
NEGATES = {
    "CONTROL": re.compile(r"\bsin (?:desafío|código|exigir|pedir|requerir|depender|necesidad)|\bno (?:se )?(?:exig|requ|pid|pedir|necesit|depend)", re.I),
    "ACCESS": re.compile(r"bloque|deneg|prohíb|prohib|rechaz|imped|impid|\bno (?:se )?(?:pued|acced|permit|deb|habilit|autoriz|tien)|\bnunca\b", re.I),
}
LIMITS = re.compile(r"\b(?:solo|sólo|únicamente|exclusivamente)\b", re.I)
SECRET_KEY = re.compile(r"(password|passwd|contrasena|secret|token|api_?key|credential|private_key)(_?(value|hash))?$", re.I)
SECRET_VALUE = re.compile(
    r"eyJ[\w-]{10,}\.[\w-]{10,}\.|-----BEGIN [A-Z ]*PRIVATE KEY|\b(?:sk|sb_secret|ghp|github_pat|AKIA)[_-]?[A-Za-z0-9_]{16,}"
    r"|postgres(?:ql)?://[^\s:]+:[^\s@]+@")
EMAIL = re.compile(r"\b[\w.+-]+@[\w-]+\.[\w.-]+\b")
NOTES = [
    "Compara solo las lecturas entregadas; no demuestra que estén todas las reglas aplicables.",
    "Compara permisos declarados; no prueba el código ni el comportamiento en ejecución.",
    "No resuelve herencia entre roles; quien arma la entrada debe entregar los permisos efectivos.",
]


def walk(value, path="$"):
    if isinstance(value, dict):
        for key, item in value.items():
            yield f"{path}.{key}", key, item
            yield from walk(item, f"{path}.{key}")
    elif isinstance(value, list):
        for index, item in enumerate(value):
            yield f"{path}[{index}]", None, item
            yield from walk(item, f"{path}[{index}]")


def valid_day(value):
    """Acepta solo fechas que existen; 2026-02-31 no es una fecha."""
    text = str(value)
    if not re.fullmatch(r"\d{4}-\d{2}-\d{2}([T ].*)?", text):
        return False
    try:
        date.fromisoformat(text[:10])
    except ValueError:
        return False
    return True


def flat(text):
    return " ".join(str(text).split())


def problem(code, where, action):
    return {"code": code, "where": where, "action": action}


def scope_problems(data):
    out = []
    business = data.get("business")
    if business not in BUSINESSES:
        out.append(problem("BUSINESS_UNRESOLVED", "$.business", "Resolver primero si el pedido es de LF o de SALY."))
    if data.get("effect") != "READ_ONLY":
        out.append(problem("EFFECT_NOT_READ_ONLY", "$.effect", "Llevar el cambio a su operación autorizada."))
    dims = data.get("dimensions") if isinstance(data.get("dimensions"), dict) else {}
    for path, key, item in walk(data):
        # Una condición como "antiguedad_contrasena" lleva una categoría declarada, no una contraseña.
        if key in dims and isinstance(dims[key], dict) and item in dims[key].get("values", []):
            continue
        if isinstance(item, str) and item and ((key and SECRET_KEY.search(key)) or SECRET_VALUE.search(item)):
            out.append(problem("SECRET_IN_INPUT", path, "Retirar el secreto y rotarlo si fue real."))
        elif isinstance(item, str) and EMAIL.search(item):
            out.append(problem("PERSONAL_DATA_IN_INPUT", path, "Reemplazar el dato personal por un rol o identificador."))
        elif business in FOREIGN and isinstance(item, str) and not re.search(r"\s", item) and FOREIGN[business].search(item):
            out.append(problem("MIXED_BUSINESS", path, "Retirar la fuente del otro negocio o separar la revisión."))
    for i, source in enumerate(data.get("sources", [])):
        if business in BUSINESSES and source.get("business") in BUSINESSES - {business}:
            out.append(problem("MIXED_BUSINESS", f"$.sources[{i}].business", "Usar solo fuentes del negocio del pedido."))
    return out


def context_problems(data):
    out = []
    if not valid_day(data.get("as_of", "")):
        out.append(problem("AS_OF_INVALID", "$.as_of", "Indicar una fecha real para decidir qué regla está vigente."))
    signals = data.get("signals", [])
    if not signals or set(signals) - set(MOMENTS):
        out.append(problem("SIGNALS_MISSING", "$.signals", "Indicar los temas de la revisión con los valores del contrato."))
    if not data.get("sources"):
        out.append(problem("SOURCES_MISSING", "$.sources", "Leer las reglas del núcleo, incluidas las de BACKEND."))
    for i, source in enumerate(data.get("sources", [])):
        for field in ("ref", "business", "status", "valid_from", "authority", "statement", "revision"):
            if not source.get(field):
                out.append(problem("SOURCE_FIELD_MISSING", f"$.sources[{i}].{field}", "Completar desde la fuente oficial."))
        if source.get("business") and source["business"] not in BUSINESSES | {"SHARED"}:
            out.append(problem("SOURCE_BUSINESS_INVALID", f"$.sources[{i}].business", "Usar LF, SALY o SHARED."))
        for field in ("valid_from", "valid_to"):
            if source.get(field) and not valid_day(source[field]):
                out.append(problem("SOURCE_DATE_INVALID", f"$.sources[{i}].{field}", "Copiar la fecha real de la fuente."))
    if not data.get("readings"):
        out.append(problem("READINGS_MISSING", "$.readings", "Entregar al menos una lectura con cita literal."))
    return out


def when_problems(when, dims, where):
    for name, values in when.items():
        if name not in dims:
            yield problem("UNKNOWN_DIMENSION", f"{where}.{name}", "Declarar la condición en dimensions.")
        elif not values or set(values) - set(dims[name]["values"]):
            yield problem("UNKNOWN_VALUE", f"{where}.{name}", "Usar valores declarados en la dimensión.")


def reading_problems(data):
    out = []
    dims = data.get("dimensions", {})
    sources = {s["ref"]: s for s in data["sources"]}
    if len(sources) != len(data["sources"]):
        out.append(problem("DUPLICATE_SOURCE", "$.sources", "Dejar una fila por fuente y versión."))
    ids = [r.get("id") for r in data["readings"]]
    if len(set(ids)) != len(ids) or not all(ids):
        out.append(problem("DUPLICATE_READING_ID", "$.readings", "Dar un identificador único a cada lectura."))
    quoted = [("readings", i, r) for i, r in enumerate(data["readings"])]
    quoted += [("derivations", i, r) for i, r in enumerate(data.get("derivations", []))]
    for name, d in dims.items():
        if not d.get("values"):
            out.append(problem("EMPTY_DIMENSION", f"$.dimensions.{name}", "Declarar sus valores posibles."))
        if d.get("cleared_by") is not None:
            quoted.append(("dimensions", name, d))
    for group, i, row in quoted:
        where = f"$.{group}[{i}]"
        source = sources.get(row.get("source_ref"))
        if source is None:
            out.append(problem("UNKNOWN_SOURCE", where, "Citar una fuente incluida en sources."))
        elif not row.get("quote") or flat(row["quote"]) not in flat(source["statement"]):
            out.append(problem("QUOTE_NOT_IN_SOURCE", where, "Citar el texto literal de la regla."))
    for i, r in enumerate(data["readings"]):
        where = f"$.readings[{i}]"
        if r.get("decision") not in DECISIONS.get(r.get("kind"), ()):
            out.append(problem("INVALID_DECISION", where, "CONTROL usa REQUIRE o NOT_REQUIRE; ACCESS usa ALLOW o DENY."))
        if not r.get("subjects"):
            out.append(problem("SUBJECTS_MISSING", where, "Indicar a qué perfiles o roles alcanza."))
        needed = ("control",) if r.get("kind") == "CONTROL" else ("resource", "actions")
        if not all(r.get(k) for k in needed):
            out.append(problem("READING_INCOMPLETE", where, "Completar " + " y ".join(needed) + "."))
        out.extend(when_problems(r.get("when", {}), dims, where + ".when"))
    for i, d in enumerate(data.get("derivations", [])):
        for side in ("when", "then"):
            if not d.get(side):
                out.append(problem("DERIVATION_INCOMPLETE", f"$.derivations[{i}].{side}", "Completar la consecuencia."))
            out.extend(when_problems(d.get(side, {}), dims, f"$.derivations[{i}].{side}"))
    size = 1
    for d in dims.values():
        size *= max(1, len(d.get("values", [])))
    if size > MAX_STATES:
        out.append(problem("TOO_MANY_STATES", "$.dimensions", "Dividir la revisión en partes más pequeñas."))
    for i, s in enumerate(data.get("scenarios", [])):
        where = f"$.scenarios[{i}]"
        if not s.get("id") or not s.get("subject") or not s.get("control"):
            out.append(problem("SCENARIO_INCOMPLETE", where, "Indicar id, subject y control."))
        state = s.get("state", {})
        if set(state) != set(dims) or any(state[k] not in dims[k]["values"] for k in set(state) & set(dims)):
            out.append(problem("SCENARIO_STATE_INVALID", where + ".state", "Dar un valor válido a cada dimensión."))
    for i, m in enumerate(data.get("moments_not_applicable", [])):
        if not m.get("moment") or not str(m.get("reason", "")).strip():
            out.append(problem("EXCLUSION_WITHOUT_REASON", f"$.moments_not_applicable[{i}]", "Explicar por qué no aplica."))
    return out


def is_binding(source, as_of):
    day = as_of[:10]
    return (source["status"] in BINDING and source["valid_from"][:10] <= day
            and (not source.get("valid_to") or source["valid_to"][:10] > day))


def matches(when, state):
    return all(state[k] in v for k, v in when.items())


def possible(state, derivations):
    return all(matches(d["then"], state) for d in derivations if matches(d["when"], state))


def region(states, dims):
    """Describe los estados en conflicto; exact dice si la descripción no abarca de más."""
    where, size = {}, 1
    for name, d in dims.items():
        seen = [v for v in d["values"] if any(s[name] == v for s in states)]
        size *= len(seen)
        if len(seen) < len(d["values"]):
            where[name] = seen
    return where, size == len(states)


def empty(data):
    data = data if isinstance(data, dict) else {}
    text = {k: data.get(k) if isinstance(data.get(k), str) else None for k in ("review_id", "as_of")}
    return {"skill_code": "SECURITY_ACCESS_REVIEW", **text, "business": data.get("business") if data.get("business") in BUSINESSES else None, "status": None, "problems": [], "binding_sources": [],
            "non_binding_sources": [], "readings": [], "states_compared": 0, "findings": [], "scenarios": [], "access_checks": [],
            "limitations": NOTES, "no_write": True, "runtime_verified": False}


def execute(data):
    try:
        return review(data)
    except (AttributeError, KeyError, TypeError, ValueError) as exc:
        return {**empty(data), "status": "RETURN_TO_WORKER", "problems": [
            problem("MALFORMED_INPUT", type(exc).__name__, "Ajustar la entrada a schemas/input.schema.json.")]}


def review(data):
    base = empty(data)
    if not isinstance(data, dict):
        return {**base, "status": "NEEDS_SOURCE_CONTEXT",
                "problems": [problem("INPUT_NOT_OBJECT", "$", "Entregar un objeto JSON.")]}
    # Cada nivel informa todos sus problemas; el siguiente solo corre si el anterior quedó limpio.
    for status, check in (("BLOCKED_SCOPE", scope_problems), ("NEEDS_SOURCE_CONTEXT", context_problems),
                          ("RETURN_TO_WORKER", reading_problems)):
        problems = check(data)
        if problems:
            return {**base, "status": status, "problems": problems}

    dims, sources = data.get("dimensions", {}), {s["ref"]: s for s in data["sources"]}
    binding = {ref for ref, s in sources.items() if is_binding(s, data["as_of"])}
    readings = [r for r in data["readings"] if r["source_ref"] in binding]
    derivations = [d for d in data.get("derivations", []) if d["source_ref"] in binding]
    findings = []

    def add(kind, refs, statement, **extra):
        findings.append({"id": f"SAR-{len(findings) + 1:02d}", "kind": kind, "source_refs": sorted(set(refs)),
                         "statement": statement, **extra})

    # 1. Autoridad: qué fuentes obligan hoy.
    compared = {r["source_ref"] for r in data["readings"] + data.get("derivations", [])}
    compared |= {d["source_ref"] for d in dims.values() if d.get("cleared_by") is not None}
    for ref, s in sources.items():
        if ref not in binding:
            add("NON_BINDING_SOURCE", [ref], f"{ref} está en estado {s['status']} o fuera de vigencia. No se usó como regla.")
        for dep in s.get("depends_on", []):
            if ref in binding and dep not in binding:
                state = sources[dep]["status"] if dep in sources else "NO_ENTREGADA"
                add("DEPENDS_ON_NON_BINDING", [ref, dep], f"{ref} obliga, pero remite a {dep}, que está en estado {state}.")
        if ref not in compared and not s.get("not_compared_reason"):
            add("SOURCE_NOT_COMPARED", [ref], f"{ref} se entregó sin lectura ni motivo para excluirla.")

    # La cita puede ser real y la lectura decir lo contrario. Aquí solo se avisa cuando las palabras no encajan.
    for r in data["readings"]:
        denies = r["decision"] in ("NOT_REQUIRE", "DENY")
        negates = bool(NEGATES[r["kind"]].search(r["quote"]))
        if denies != negates and not (denies and LIMITS.search(r["quote"])):
            add("READING_TO_CONFIRM", [r["source_ref"]],
                f"La lectura {r['id']} dice {r['decision']} y su cita no lo muestra con claridad. Leer la regla completa.",
                reading_id=r["id"])

    # 2. Choques por significado: dos reglas vigentes que piden lo contrario en la misma situación.
    states = [dict(zip(dims, values)) for values in itertools.product(*(d["values"] for d in dims.values()))]
    states = [s for s in states if possible(s, derivations)]
    groups = {}
    for a in readings:
        for b in readings:
            if OPPOSED.get(a["decision"]) != b["decision"]:
                continue
            if a["kind"] == "CONTROL" and a["control"] != b["control"]:
                continue
            if a["kind"] == "ACCESS" and (a["resource"] != b["resource"] or not set(a["actions"]) & set(b["actions"])):
                continue
            subjects = [x for x in a["subjects"] if x in b["subjects"]]
            hit = [s for s in states if matches(a.get("when", {}), s) and matches(b.get("when", {}), s)]
            if subjects and hit:
                groups[a["id"], b["id"]] = (a, b, subjects, hit)
    for a, b, subjects, hit in groups.values():
        where, exact = region(hit, dims)
        target = a.get("control") or a["resource"]
        add("CONTRADICTION", [a["source_ref"], b["source_ref"]],
            f"{a['source_ref']} y {b['source_ref']} piden lo contrario sobre {target}.",
            subjects=subjects, where=where, where_is_exact=exact, states_in_conflict=len(hit),
            sides=[{"source_ref": r["source_ref"], "reading_id": r["id"], "decision": r["decision"], "quote": r["quote"],
                    "authority": sources[r["source_ref"]]["authority"]} for r in (a, b)],
            resolution="OWNER_DECISION_REQUIRED")

    # 3. Tiempo: controles que se vuelven a pedir porque cumplirlos no cambia la condición.
    for r in readings:
        if r["decision"] != "REQUIRE":
            continue
        sticky = [k for k in r.get("when", {}) if dims[k].get("cleared_by") is not None
                  and dims[k]["source_ref"] in binding and r["control"] not in dims[k]["cleared_by"]]
        if sticky:
            add("REPEATED_DEMAND", [r["source_ref"]],
                f"Cumplir {r['control']} no cambia {', '.join(sticky)}; se pedirá en cada intento hasta que cambie.",
                reading_id=r["id"], cleared_by=sorted({c for k in sticky for c in dims[k]["cleared_by"]}))

    # 4. Situaciones de abuso y ciclo de vida.
    scenarios = []
    for s in data.get("scenarios", []):
        if not possible(s["state"], derivations):
            scenarios.append({"id": s["id"], "result": "IMPOSSIBLE_UNDER_RULES", "source_refs": []})
            continue
        hits = [r for r in readings if r["kind"] == "CONTROL" and r["control"] == s["control"]
                and s["subject"] in r["subjects"] and matches(r.get("when", {}), s["state"])]
        decisions = {r["decision"] for r in hits}
        result = ("CONFLICT" if len(decisions) == 2 else "CONTROL_REQUIRED" if "REQUIRE" in decisions
                  else "CONTROL_NOT_REQUIRED" if decisions else "NO_RULE_APPLIES")
        refs = sorted({r["source_ref"] for r in hits})
        scenarios.append({"id": s["id"], "result": result, "source_refs": refs})
        if result in ("CONTROL_NOT_REQUIRED", "NO_RULE_APPLIES") and s.get("adverse"):
            unbound = sorted({r["source_ref"] for r in data["readings"] if r["source_ref"] not in binding and r.get("control") == s["control"]})
            add("ADVERSE_CASE_WITHOUT_CONTROL", refs, f"En {s['id']} ninguna regla que obligue exige {s['control']}."
                + (f" Solo lo trata {', '.join(unbound)}, que no obliga." if unbound else ""), scenario_id=s["id"], non_binding_refs=unbound)

    covered = {s.get("moment") for s in data.get("scenarios", []) if s.get("adverse")}
    covered |= {m["moment"] for m in data.get("moments_not_applicable", [])}
    for moment in sorted({m for signal in data["signals"] for m in MOMENTS[signal]} - covered):
        add("ABUSE_CASE_NOT_COVERED", [], f"Falta revisar la situación {moment} que exige este tema.", moment=moment)

    # 5. Accesos: lo permitido por regla frente a lo observado.
    access = data.get("observed_access") or {}
    seen = {r["resource"]: r for r in access.get("resources", [])}
    grants = access.get("grants", [])
    checks = []
    rules = [r for r in readings if r["kind"] == "ACCESS"]
    for r in rules:
        for subject, action in itertools.product(r["subjects"], r["actions"]):
            got = [g for g in grants if g["resource"] == r["resource"] and g["action"] == action
                   and g["subject"] in (subject, "PUBLIC")]
            if r["resource"] not in seen:
                result = "NOT_VERIFIED"
            elif r["decision"] == "DENY":
                result = "FORBIDDEN_GRANT" if got else "ALIGNED"
            else:
                result = "ALIGNED" if got else "MISSING_GRANT"
            checks.append({"subject": subject, "resource": r["resource"], "action": action, "rule": r["decision"],
                           "source_ref": r["source_ref"], "result": result})
    for result, text in (("FORBIDDEN_GRANT", "Hay permisos que la regla prohíbe"),
                         ("MISSING_GRANT", "La regla permite accesos que no se observan"),
                         ("NOT_VERIFIED", "No se entregaron los permisos observados")):
        for resource in sorted({c["resource"] for c in checks if c["result"] == result}):
            rows = [c for c in checks if c["result"] == result and c["resource"] == resource]
            add(result, [c["source_ref"] for c in rows], f"{text}: {resource}.", rows=len(rows))
    for g in grants:
        if not any(r["decision"] == "ALLOW" and r["resource"] == g["resource"] and g["action"] in r["actions"]
                   and g["subject"] in r["subjects"] for r in rules) and not any(
                r["decision"] == "DENY" and r["resource"] == g["resource"] and g["action"] in r["actions"]
                and (g["subject"] in r["subjects"] or g["subject"] == "PUBLIC") for r in rules):
            add("GRANT_WITHOUT_RULE", [g["source_ref"]],
                f"{g['subject']} tiene {g['action']} en {g['resource']} sin una regla entregada que lo respalde.")
    for name, r in seen.items():
        if r.get("rls") is False:
            add("ROW_SECURITY_OFF", [r["source_ref"]], f"{name} no tiene seguridad por filas.")
        elif r.get("rls") and r.get("force_rls") is False:
            add("OWNER_BYPASSES_ROW_SECURITY", [r["source_ref"]],
                f"La seguridad por filas de {name} no alcanza a su propietario ({r.get('owner', 'NO_INFORMADO')}).")

    return {**base, "status": "REVIEW_READY_WITH_FINDINGS" if findings else "REVIEW_READY",
            "binding_sources": sorted(binding), "non_binding_sources": sorted(set(sources) - binding),
            "readings": [{**{k: r[k] for k in ("id", "source_ref", "kind", "decision", "quote")}, "binding": r["source_ref"] in binding}
                         for r in data["readings"]],
            "states_compared": len(states), "findings": findings, "scenarios": scenarios, "access_checks": checks}


if __name__ == "__main__":
    raw = Path(sys.argv[1]).read_text(encoding="utf-8") if len(sys.argv) > 1 else sys.stdin.read()
    print(json.dumps(execute(json.loads(raw)), ensure_ascii=False, indent=2))
