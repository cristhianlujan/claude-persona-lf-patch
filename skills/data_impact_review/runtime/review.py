"""Revisión determinista del impacto en datos. Solo lee su entrada; no consulta ni escribe nada."""
import json
import re
import sys
from datetime import date
from pathlib import Path

BUSINESSES = {"LF", "SALY"}
# Un identificador del otro negocio delata una mezcla, aunque la entrada declare otra cosa.
FOREIGN = {"LF": re.compile(r"\bsaly\.|\bSALY-"), "SALY": re.compile(r"\blf_ops\.")}
BINDING = {"VIGENTE", "PUBLICADA"}
ADDITIVE = {"SUM", "COUNT", "AVG"}  # Cambian cuando una fila se repite; COUNT_DISTINCT, MIN y MAX no.
CHANGES = {"ADD_COLUMN", "DROP_COLUMN", "RENAME_COLUMN", "CHANGE_TYPE", "ADD_NOT_NULL", "ADD_CHECK", "ADD_UNIQUE"}
BREAKS_READERS = {"DROP_COLUMN", "RENAME_COLUMN", "CHANGE_TYPE"}
CHECKS_ROWS = {"ADD_NOT_NULL", "ADD_CHECK", "ADD_UNIQUE", "CHANGE_TYPE"}
LOSES_DATA = {"DROP_COLUMN", "CHANGE_TYPE"}
INEXACT = re.compile(r"^(?:real|float\d*|double precision)\b", re.I)
CONSUMER_KINDS = ("DATABASE", "CODE", "REPORTS", "ANALYTICS")
SECRET_KEY = re.compile(r"(password|passwd|contrasena|secret|token|api_?key|credential|private_key)(_?(value|hash))?$", re.I)
SECRET_VALUE = re.compile(
    r"eyJ[\w-]{10,}\.[\w-]{10,}\.|-----BEGIN [A-Z ]*PRIVATE KEY|\b(?:sk|sb_secret|ghp|github_pat|AKIA)[_-]?[A-Za-z0-9_]{16,}"
    r"|postgres(?:ql)?://[^\s:]+:[^\s@]+@")
EMAIL = re.compile(r"\b[\w.+-]+@[\w-]+\.[\w.-]+\b")
NOTES = [
    "Analiza la estructura entregada; no ejecuta la consulta ni el cambio.",
    "Solo conoce los consumidores entregados. Los no revisados quedan como NOT_VERIFIED.",
    "Un riesgo de repetición indica que puede ocurrir con esta estructura, no que ya ocurrió.",
]


def problem(code, where, action):
    return {"code": code, "where": where, "action": action}


def walk(value, path="$"):
    pairs = value.items() if isinstance(value, dict) else enumerate(value) if isinstance(value, list) else ()
    for key, item in pairs:
        here = f"{path}.{key}" if isinstance(value, dict) else f"{path}[{key}]"
        yield here, key, item
        yield from walk(item, here)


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


def scope_problems(data):
    out = []
    business = data.get("business")
    if business not in BUSINESSES:
        out.append(problem("BUSINESS_UNRESOLVED", "$.business", "Resolver primero si el pedido es de LF o de SALY."))
    if data.get("effect") != "READ_ONLY":
        out.append(problem("EFFECT_NOT_READ_ONLY", "$.effect", "Llevar el cambio a su operación autorizada."))
    for path, key, item in walk(data):
        if key in ("rows", "sample") and isinstance(item, list) and item:
            out.append(problem("ROW_CONTENT_IN_INPUT", path, "Entregar conteos, no filas."))
        if isinstance(item, str) and item and ((isinstance(key, str) and SECRET_KEY.search(key)) or SECRET_VALUE.search(item)):
            out.append(problem("SECRET_IN_INPUT", path, "Retirar el secreto y rotarlo si fue real."))
        elif isinstance(item, str) and EMAIL.search(item):
            out.append(problem("PERSONAL_DATA_IN_INPUT", path, "Reemplazar el dato personal por un conteo o un rol."))
        elif business in FOREIGN and isinstance(item, str) and not re.search(r"\s", item) and FOREIGN[business].search(item):
            out.append(problem("MIXED_BUSINESS", path, "Retirar la fuente del otro negocio o separar la revisión."))
    for group in ("relations", "definitions", "events"):
        for i, row in enumerate(data.get(group, [])):
            if business in BUSINESSES and row.get("business") in BUSINESSES - {business}:
                out.append(problem("MIXED_BUSINESS", f"$.{group}[{i}].business", "Usar solo fuentes del negocio del pedido."))
    return out


def context_problems(data):
    out = []
    if not valid_day(data.get("as_of", "")):
        out.append(problem("AS_OF_INVALID", "$.as_of", "Indicar una fecha real de la lectura."))
    if not data.get("relations"):
        out.append(problem("RELATIONS_MISSING", "$.relations", "Leer las tablas y vistas del pedido."))
    for i, r in enumerate(data.get("relations", [])):
        for field in ("name", "source_ref", "columns"):
            if not r.get(field):
                out.append(problem("RELATION_FIELD_MISSING", f"$.relations[{i}].{field}", "Completar desde el catálogo."))
    for group in ("relations", "definitions", "events"):
        for i, row in enumerate(data.get(group, [])):
            if row.get("business") not in BUSINESSES | {"SHARED"}:
                out.append(problem("SOURCE_BUSINESS_MISSING", f"$.{group}[{i}].business", "Indicar LF, SALY o SHARED."))
    for i, d in enumerate(data.get("definitions", [])):
        if not all(str(d.get(k, "")).strip() for k in ("ref", "status", "statement")):
            out.append(problem("DEFINITION_INCOMPLETE", f"$.definitions[{i}]", "Completar referencia, estado y texto."))
        for field in ("valid_from", "valid_to"):
            if (field == "valid_from" or d.get(field)) and not valid_day(d.get(field, "")):
                out.append(problem("SOURCE_DATE_INVALID", f"$.definitions[{i}].{field}", "Copiar la fecha real de la fuente."))
    if not any(data.get(k) for k in ("queries", "changes", "writers", "metrics", "access")):
        out.append(problem("NOTHING_TO_REVIEW", "$", "Entregar una consulta, cambio, escritura, métrica o acceso."))
    return out


def reference_problems(data):
    out = []
    rel = {r["name"]: r for r in data["relations"]}
    if len(rel) != len(data["relations"]):
        out.append(problem("DUPLICATE_RELATION", "$.relations", "Dejar una fila por relación."))

    def column(name, col, where):
        if name not in rel:
            out.append(problem("UNKNOWN_RELATION", where, f"Agregar {name} a relations."))
        elif col is not None and col not in rel[name]["columns"]:
            out.append(problem("UNKNOWN_COLUMN", where, f"Confirmar {col} en {name}."))

    for i, r in enumerate(data["relations"]):
        for key in r.get("unique_keys", []):
            for col in key:
                column(r["name"], col, f"$.relations[{i}].unique_keys")
        for f in r.get("foreign_keys", []):
            spot = f"$.relations[{i}].foreign_keys"
            if f["from"] != r["name"] or len(f["columns"]) != len(f.get("to_columns", [])):
                out.append(problem("FOREIGN_KEY_INCOMPLETE", spot, "Copiar origen y destino, columna por columna."))
            for col in f["columns"]:
                column(r["name"], col, spot)
            for col in f.get("to_columns", []) if f["to"] in rel else []:
                column(f["to"], col, spot)
    for i, q in enumerate(data.get("queries", [])):
        where = f"$.queries[{i}]"
        column(q["base"], None, where + ".base")
        present = {q["base"]}
        for j, join in enumerate(q.get("joins", [])):
            spot = f"{where}.joins[{j}]"
            if join.get("type") not in ("INNER", "LEFT"):
                out.append(problem("JOIN_TYPE_UNSUPPORTED", spot, "Usar INNER o LEFT; reescribir otros tipos."))
            if join["left"] not in present:
                out.append(problem("JOIN_ORDER_INVALID", spot, "Unir contra una relación ya presente."))
            if join["relation"] in present:
                out.append(problem("REPEATED_RELATION", spot, "Dar un nombre distinto a cada aparición de la tabla."))
            if not join.get("on"):
                out.append(problem("JOIN_WITHOUT_CONDITION", spot, "Indicar las columnas de la unión."))
            for a, b in join.get("on", []):
                column(join["left"], a, spot)
                column(join["relation"], b, spot)
            present.add(join["relation"])
        for name in q.get("required_match", []):
            if name not in present:
                out.append(problem("UNKNOWN_RELATION", where + ".required_match", "Nombrar una relación de la consulta."))
        for m in q.get("measures", []):
            column(m["relation"], m.get("column"), where + ".measures")
            if m["relation"] not in present:
                out.append(problem("MEASURE_OUTSIDE_QUERY", where + ".measures", "Unir la relación o quitar la medida."))
        if q.get("time_bucket"):
            column(q["time_bucket"]["relation"], q["time_bucket"]["column"], where + ".time_bucket")
    for i, c in enumerate(data.get("changes", [])):
        where = f"$.changes[{i}]"
        if c.get("action") not in CHANGES:
            out.append(problem("CHANGE_UNSUPPORTED", where, "Usar una acción de la lista del contrato."))
        for col in c.get("columns", []):
            column(c["relation"], None if c.get("action") == "ADD_COLUMN" else col, where)
    for i, w in enumerate(data.get("writers", [])):
        for col in w.get("one_row_per", []):
            column(w["relation"], col, f"$.writers[{i}]")
        money = w.get("money")
        if money is not None:
            for key in ("external_effect", "checks_a_limit"):
                if not isinstance(money.get(key), bool):
                    out.append(problem("MONEY_FIELD_MISSING", f"$.writers[{i}].money.{key}", "Responder true o false."))
    events = {e["code"] for e in data.get("events", [])}
    definitions = {d["ref"] for d in data.get("definitions", [])}
    for i, m in enumerate(data.get("metrics", [])):
        for code in m.get("events", []):
            if code not in events:
                out.append(problem("UNKNOWN_EVENT", f"$.metrics[{i}]", f"Agregar la definición de {code}."))
        if m.get("definition_ref") and m["definition_ref"] not in definitions:
            out.append(problem("UNKNOWN_DEFINITION", f"$.metrics[{i}].definition_ref", "Entregar la definición citada en definitions."))
    for i, a in enumerate(data.get("access", [])):
        column(a["relation"], None, f"$.access[{i}]")
    return out


def binds(source, as_of):
    day = as_of[:10]
    return (source["status"] in BINDING and source["valid_from"][:10] <= day
            and (not source.get("valid_to") or source["valid_to"][:10] > day))


def unique_on(relation, columns):
    """Una clave única parcial o con nulos no garantiza una sola fila."""
    return any(key and set(key) <= set(columns) and not any(relation["columns"][c].get("nullable") for c in key)
               for key in relation.get("unique_keys", []))


def review_query(q, rel, facts, add):
    """Sigue cuántas veces puede aparecer cada fila a medida que se agregan uniones."""
    repeated, present, optional_side = {}, [q["base"]], set()
    for join in q.get("joins", []):
        left, right = join["left"], join["relation"]
        left_repeats = left in repeated  # Antes de esta unión; la propia unión no repite a la relación que entra.
        a, b = [p[0] for p in join["on"]], [p[1] for p in join["on"]]
        if not unique_on(rel[right], b):
            for name in present:
                repeated.setdefault(name, right)
        if not unique_on(rel[left], a) or left_repeats:
            repeated.setdefault(right, left)
        present.append(right)

        inner = join["type"] == "INNER" or right in q.get("required_match", [])
        optional = [c for c in a if rel[left]["columns"][c].get("nullable")]
        keys = [f for f in rel[left].get("foreign_keys", []) if f["to"] == right and set(f["columns"]) & set(a)]
        linked = any(sorted(zip(f["columns"], f["to_columns"])) == sorted(zip(a, b)) for f in keys)
        if keys and not linked:
            add("JOIN_DIFFERS_FROM_KEY", [rel[left]["source_ref"], rel[right]["source_ref"]],
                f"La unión de {left} con {right} no usa las mismas columnas que su relación declarada.", query=q["id"], relation=left)
        if inner and (optional or not linked or left in optional_side):
            add("ROWS_LOST", [rel[left]["source_ref"], rel[right]["source_ref"]],
                f"La consulta descarta filas de {left} que no tienen pareja en {right}.",
                query=q["id"], relation=left, **observed(facts, left, a, optional))
        if not inner:
            optional_side.add(right)
        outside = [c for c in b if rel[right]["columns"][c].get("nullable")]
        if outside:
            add("ROWS_OUTSIDE_BASE", [rel[right]["source_ref"]],
                f"Las filas de {right} sin {', '.join(outside)} no aparecen, porque la consulta parte de {q['base']}.",
                query=q["id"], relation=right, **observed(facts, right, b, outside))
    for m in q.get("measures", []):
        if m["function"] in ADDITIVE and m["relation"] in repeated:
            add("DOUBLE_COUNT", [rel[m["relation"]]["source_ref"], rel[repeated[m["relation"]]]["source_ref"]],
                f"{m['name']} puede contar varias veces la misma fila de {m['relation']}, por la unión con {repeated[m['relation']]}.",
                query=q["id"], measure=m["name"])
        if m["function"] == "COUNT" and not m.get("column") and any(j["type"] == "LEFT" for j in q.get("joins", [])):
            add("COUNTS_EMPTY_ROWS", [rel[m["relation"]]["source_ref"]],
                f"{m['name']} cuenta 1 aunque no exista pareja en la unión opcional.", query=q["id"], measure=m["name"])
    bucket = q.get("time_bucket")
    if bucket and bucket.get("timezone") != bucket.get("required_timezone"):
        add("TIME_BOUNDARY", [rel[bucket["relation"]]["source_ref"]],
            f"El corte por {bucket['unit']} usa {bucket.get('timezone') or 'una zona no indicada'} y el negocio requiere "
            f"{bucket.get('required_timezone') or 'una zona por definir'}.", query=q["id"],
            **observed(facts, bucket["relation"], [bucket["column"]], [bucket["column"]], "OTHER_DAY"))
    return {"query": q["id"], "rows_can_repeat": sorted(repeated), "relations": present}


def observed(facts, relation, columns, relevant, kind="NULL"):
    for f in facts:
        if f["relation"] == relation and f["kind"] == kind and set(f["columns"]) & set(relevant or columns):
            return {"observed_affected": f["affected"], "observed_total": f["total"]}
    return {"observed_affected": None, "observed_total": None}


def review_money(w, relation, add):
    """Una clave única evita la fila repetida; no evita gastar dos veces el mismo saldo ni pagar dos veces."""
    money = w.get("money")
    if money is None:
        return
    refs, name = [relation["source_ref"], w["source_ref"]], w["id"]
    if money["checks_a_limit"] and w["can_run_twice"] and not money.get("limit_guard"):
        add("BALANCE_RACE", refs, f"Dos ejecuciones simultáneas de {name} pueden usar el mismo saldo, porque nada lo reserva.", writer=name)
    if money["external_effect"]:
        for field, kind, text in (
                ("unknown_outcome", "UNCERTAIN_OUTCOME", "no dice qué hacer si el proveedor no confirma el resultado"),
                ("compensation", "NO_COMPENSATION", "no dice cómo corregir un movimiento ya realizado, incluso después del cierre"),
                ("reconciles_with", "NOT_RECONCILED", "no dice con qué fuente externa se cuadra")):
            if not str(money.get(field) or "").strip():
                add(kind, refs, f"{name} mueve dinero y {text}.", writer=name)


def effective_access(a):
    """Permiso real: esquema, permiso, dueño y reglas por fila juntos."""
    if not a["schema_usage"] or not (a["granted"] or a["is_owner"]):
        return "DENIED"
    if a["bypass_rls"] or not a["rls"] or (a["is_owner"] and not a["force_rls"]):
        return "ALL_ROWS"
    base = {p["allows"] for p in a["policies"] if p["permissive"]}
    limits = {p["allows"] for p in a["policies"] if not p["permissive"]}
    if not base - {"NONE"} or "NONE" in limits:
        return "NO_ROWS"
    return "ALL_ROWS" if "ALL" in base and not limits - {"ALL"} else "SOME_ROWS"


def consumers_of(name, dependents):
    """Consumidores directos e indirectos, con la distancia y la ruta."""
    found, frontier = {}, [(name, 0, [name])]
    while frontier:
        current, depth, path = frontier.pop(0)
        for d in dependents:
            if d["depends_on"] == current and d["object"] not in found and d["object"] != name:
                found[d["object"]] = {**d, "depth": depth + 1, "path": path + [d["object"]]}
                frontier.append((d["object"], depth + 1, path + [d["object"]]))
    return found


def empty(data):
    data = data if isinstance(data, dict) else {}
    text = {k: data.get(k) if isinstance(data.get(k), str) else None for k in ("review_id", "as_of")}
    return {"skill_code": "DATA_IMPACT_REVIEW", **text, "business": data.get("business") if data.get("business") in BUSINESSES else None, "status": None, "problems": [], "findings": [], "queries": [],
            "consumers": [], "effective_access": [], "limitations": NOTES, "no_write": True, "runtime_verified": False}


def execute(data):
    try:
        return review(data)
    except (AttributeError, KeyError, IndexError, TypeError, ValueError) as exc:
        return {**empty(data), "status": "RETURN_TO_WORKER", "problems": [
            problem("MALFORMED_INPUT", type(exc).__name__, "Ajustar la entrada a schemas/input.schema.json.")]}


def review(data):
    base = empty(data)
    if not isinstance(data, dict):
        return {**base, "status": "NEEDS_SOURCE_CONTEXT",
                "problems": [problem("INPUT_NOT_OBJECT", "$", "Entregar un objeto JSON.")]}
    # Cada nivel informa todos sus problemas; el siguiente solo corre si el anterior quedó limpio.
    for status, check in (("BLOCKED_SCOPE", scope_problems), ("NEEDS_SOURCE_CONTEXT", context_problems),
                          ("RETURN_TO_WORKER", reference_problems)):
        problems = check(data)
        if problems:
            return {**base, "status": status, "problems": problems}

    rel, facts, findings = {r["name"]: r for r in data["relations"]}, data.get("row_facts", []), []

    def add(kind, refs, statement, **extra):
        findings.append({"id": f"DIR-{len(findings) + 1:02d}", "kind": kind, "source_refs": sorted(set(refs)),
                         "statement": statement, **extra})

    queries = [review_query(q, rel, facts, add) for q in data.get("queries", [])]

    consumers, checked = [], data.get("consumers_checked", [])
    for name in sorted({f["query"] for f in findings}):
        for d in consumers_of(name, data.get("dependents", [])).values():
            consumers.append({"object": d["object"], "kind": d["kind"], "change": f"consulta {name}", "depth": d["depth"],
                              "path": d["path"], "effect": "POSSIBLE"})
            add("CONSUMER_AFFECTED", [d["source_ref"]], f"{d['object']} lee {name} y puede heredar sus hallazgos.", path=d["path"])
    touched = {c["relation"] for c in data.get("changes", [])}
    for c in data.get("changes", []):
        name, action, ref = c["relation"], c["action"], rel[c["relation"]]["source_ref"]
        label = f"{action} en {name}.{', '.join(c['columns'])}"
        for d in consumers_of(name, data.get("dependents", [])).values():
            cols = d.get("columns")
            # Solo la lectura directa permite descartar por columna; en cadena puede haber cambiado de nombre.
            if action not in BREAKS_READERS or (d["depth"] == 1 and cols is not None and not set(cols) & set(c["columns"])):
                effect = "NOT_AFFECTED" if action not in BREAKS_READERS or d["depth"] == 1 else "POSSIBLE"
            else:
                effect = "AFFECTED" if d["depth"] == 1 and cols is not None else "POSSIBLE"
            consumers.append({"object": d["object"], "kind": d["kind"], "change": label, "depth": d["depth"],
                              "path": d["path"], "effect": effect})
            if effect != "NOT_AFFECTED":
                add("CONSUMER_AFFECTED", [d["source_ref"]], f"{d['object']} depende de {name}: {effect}.", change=label,
                    path=d["path"])
        if action in CHECKS_ROWS:
            fact = next((f for f in facts if f["relation"] == name and f["kind"] == "FAILS_" + action
                         and set(f["columns"]) == set(c["columns"])), None)
            if fact is None:
                add("EXISTING_ROWS_NOT_VERIFIED", [ref], f"No se contó cuántas filas actuales incumplen {label}.", change=label)
            elif fact["affected"]:
                add("EXISTING_ROWS_FAIL", [ref], f"{fact['affected']} de {fact['total']} filas actuales incumplen {label}.",
                    change=label)
        if action.startswith("ADD_") and action != "ADD_COLUMN":
            for w in data.get("writers", []):
                if w["relation"] == name:
                    add("WRITER_MUST_COMPLY", [w["source_ref"]], f"{w['id']} será rechazado si no cumple {label}.", change=label)
        if action in LOSES_DATA and not c.get("reversal"):
            add("NO_REVERSAL", [ref], f"{label} puede perder datos y no indica cómo recuperarlos.", change=label)
    if touched or queries:
        missing = [k for k in CONSUMER_KINDS if k not in checked]
        if missing:
            add("CONSUMERS_NOT_VERIFIED", [], "No se revisaron consumidores en: " + ", ".join(missing) + ".")

    for w in data.get("writers", []):
        r = rel[w["relation"]]
        if w.get("one_row_per") and w["can_run_twice"] and not unique_on(r, w["one_row_per"]):
            add("DUPLICATES_POSSIBLE", [r["source_ref"], w["source_ref"]],
                f"{w['id']} puede crear dos filas para el mismo {', '.join(w['one_row_per'])}. No hay una clave única que lo impida.")

        review_money(w, r, add)
    for r in data["relations"]:
        for name, col in r["columns"].items():
            if col.get("amount") and INEXACT.search(col.get("type", "")):
                add("INEXACT_AMOUNT", [r["source_ref"]], f"{r['name']}.{name} guarda un importe en {col['type']}, que redondea.")

    events = {e["code"]: e for e in data.get("events", [])}
    definitions = {d["ref"]: d for d in data.get("definitions", [])}
    for m in data.get("metrics", []):
        definition = definitions.get(m.get("definition_ref"))
        if definition is None or not binds(definition, data["as_of"]):
            add("METRIC_WITHOUT_DEFINITION", [definition["ref"]] if definition else [],
                f"{m['id']} no tiene una definición de negocio que obligue hoy.", metric=m["id"])
        for code in m.get("events", []):
            e = events[code]
            absent = sorted(set(m.get("needs", [])) - set(e["parameters"]))
            if absent:
                add("METRIC_NOT_MEASURABLE", [e["source_ref"]], f"{m['id']} necesita {', '.join(absent)}, y {code} no lo registra.",
                    metric=m["id"])
            if e["status"] not in BINDING:
                add("EVENT_NOT_CURRENT", [e["source_ref"]], f"{code} está en estado {e['status']}.", metric=m["id"])

    access = []
    for a in data.get("access", []):
        result = effective_access(a)
        access.append({k: a[k] for k in ("subject", "relation", "action")} | {"effective": result, "source_ref": a["source_ref"]})
        if a.get("expected") and a["expected"] != result:
            add("ACCESS_DIFFERS", [a["source_ref"]],
                f"{a['subject']} obtiene {result} en {a['relation']}; se esperaba {a['expected']}.", owner="SEGURIDAD")

    return {**base, "status": "REVIEW_READY_WITH_FINDINGS" if findings else "REVIEW_READY", "findings": findings,
            "queries": queries, "consumers": consumers, "effective_access": access}


if __name__ == "__main__":
    raw = Path(sys.argv[1]).read_text(encoding="utf-8") if len(sys.argv) > 1 else sys.stdin.read()
    print(json.dumps(execute(json.loads(raw)), ensure_ascii=False, indent=2))
