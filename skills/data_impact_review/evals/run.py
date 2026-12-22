"""Pruebas locales de la revisión de datos. No acreditan una invocación gobernada."""
import copy
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "runtime"))
from review import execute  # noqa: E402

REPORT, LOGIN, CHANGE, SALY = (json.loads((ROOT / f"fixtures/{n}.json").read_text(encoding="utf-8"))
                         for n in ("reporte_cargas", "portal_equipos", "cambio_tabla", "abono_saly"))
LOADS, ERRORS = "lf_ops.cargas_ejemplo", "lf_ops.errores_ejemplo"
MAIN, VIEW = "reporte-por-empresa-y-dia", "lf_ops.v_ejemplo_error_carga"
results = []


def case(name, ok):
    results.append({"case": name, "pass": bool(ok)})


def run(source, change=None):
    data = copy.deepcopy(source)
    if change:
        change(data)
    before = copy.deepcopy(data)
    out = execute(data)
    if data != before:
        case("no-modifica-la-entrada", False)
    return out


def kinds(out, kind, query=None):
    return [f for f in out["findings"] if f["kind"] == kind and (query is None or f.get("query") == query)]


def codes(out):
    return {p["code"] for p in out["problems"]}


def relation(data, name):
    return next(r for r in data["relations"] if r["name"] == name)


def effective(out, subject):
    return next(a["effective"] for a in out["effective_access"] if a["subject"] == subject)


# Caso normal: reporte con estructura y conteos reales.
base = run(REPORT)
case("reporte-infla-solo-los-registros", [f["measure"] for f in kinds(base, "DOUBLE_COUNT")] == ["total_registros"])
lost = kinds(base, "ROWS_LOST")
case("vista-pierde-todos-los-errores", [(f["query"], f["observed_affected"], f["observed_total"]) for f in lost] == [(VIEW, 325, 325)])
case("errores-sin-carga-fuera-del-reporte", [f["observed_affected"] for f in kinds(base, "ROWS_OUTSIDE_BASE", MAIN)] == [325])
case("corte-de-dia-con-conteo", [f["observed_affected"] for f in kinds(base, "TIME_BOUNDARY")] == [71])
case("quien-lee-la-vista-hereda-el-problema", [c["object"] for c in base["consumers"]] == ["lf_ops.v_ejemplo_relaciones"])
case("lugares-sin-revisar", "CODE, REPORTS, ANALYTICS" in kinds(base, "CONSUMERS_NOT_VERIFIED")[0]["statement"])

# Trampas: parecidas al problema, con otra respuesta.
out = run(REPORT, lambda d: relation(d, ERRORS)["unique_keys"].append(["load_id"]))
case("clave-unica-con-vacios-no-protege", len(kinds(out, "DOUBLE_COUNT")) == 1)


def one_error_per_load(d):
    relation(d, ERRORS)["unique_keys"].append(["load_id"])
    relation(d, ERRORS)["columns"]["load_id"]["nullable"] = False


out = run(REPORT, one_error_per_load)
case("clave-unica-real-evita-el-doble-conteo", not kinds(out, "DOUBLE_COUNT"))
case("sin-vacios-no-se-pierden-filas", not kinds(out, "ROWS_LOST"))
out = run(REPORT, lambda d: (one_error_per_load(d), relation(d, ERRORS).update(foreign_keys=[])))
case("sin-relacion-declarada-puede-perder-filas", len(kinds(out, "ROWS_LOST", VIEW)) == 1)
out = run(REPORT, lambda d: d["queries"][0]["measures"][0].update(function="MAX"))
case("maximo-no-se-infla", not kinds(out, "DOUBLE_COUNT"))
out = run(REPORT, lambda d: d["queries"][0].update(required_match=[ERRORS]))
case("filtro-posterior-descarta-cargas-sin-error", [f["relation"] for f in kinds(out, "ROWS_LOST", MAIN)] == [LOADS])
out = run(REPORT, lambda d: d["queries"][0]["measures"][1].pop("column"))
case("conteo-de-filas-vacias", len(kinds(out, "COUNTS_EMPTY_ROWS")) == 1)
out = run(REPORT, lambda d: d["queries"][0]["time_bucket"].update(timezone="America/Lima"))
case("zona-correcta-sin-hallazgo", not kinds(out, "TIME_BOUNDARY"))
out = run(REPORT, lambda d: d.update(row_facts=[]))
case("sin-conteo-no-dice-cero", kinds(out, "ROWS_LOST")[0]["observed_affected"] is None)


def two_children(d):
    files = {"name": "demo.archivos", "business": "LF", "source_ref": "fixture", "columns": {"file_id": {"nullable": False}, "load_id": {"nullable": False}},
             "unique_keys": [["file_id"]], "foreign_keys": []}
    d["relations"].append(files)
    d["queries"][0]["joins"].append({"type": "LEFT", "left": LOADS, "relation": "demo.archivos", "on": [["load_id", "load_id"]]})


out = run(REPORT, two_children)
case("dos-tablas-hijas-se-multiplican", {f["measure"] for f in kinds(out, "DOUBLE_COUNT")} == {"total_registros", "total_errores"})
out = run(REPORT, lambda d: (two_children(d), d["queries"][0]["measures"].append(
    {"name": "archivos", "function": "COUNT", "relation": "demo.archivos", "column": "file_id"})))
case("segunda-tabla-hija-tambien-se-repite", "archivos" in {f["measure"] for f in kinds(out, "DOUBLE_COUNT")})


def inner_after_left(d):
    d["relations"].append({"name": "demo.catalogo", "business": "LF", "source_ref": "fixture", "columns": {"error_id": {"nullable": False}},
                           "unique_keys": [["error_id"]], "foreign_keys": []})
    relation(d, ERRORS)["foreign_keys"].append({"from": ERRORS, "columns": ["error_id"], "to": "demo.catalogo", "to_columns": ["error_id"]})
    d["queries"][0]["joins"].append({"type": "INNER", "left": ERRORS, "relation": "demo.catalogo", "on": [["error_id", "error_id"]]})


out = run(REPORT, inner_after_left)
case("union-obligatoria-despues-de-opcional", [f["relation"] for f in kinds(out, "ROWS_LOST", MAIN)] == [ERRORS])

# Login: datos, métrica y permiso real.
login = run(LOGIN)
case("login-sin-filas-que-incumplan", not kinds(login, "EXISTING_ROWS_FAIL") and not kinds(login, "EXISTING_ROWS_NOT_VERIFIED"))
case("login-metrica-no-medible", len(kinds(login, "METRIC_NOT_MEASURABLE")) == 1 and len(kinds(login, "METRIC_WITHOUT_DEFINITION")) == 1)
case("login-evento-candidato", len(kinds(login, "EVENT_NOT_CURRENT")) == 1)
case("cliente-y-servicio-sin-acceso", {effective(login, s) for s in ("anon", "authenticated", "service_role")} == {"DENIED"})
case("dueno-salta-reglas-por-fila", effective(login, "postgres") == "ALL_ROWS")
out = run(LOGIN, lambda d: d["access"][1].update(granted=True))
case("permiso-con-politica-que-niega", effective(out, "authenticated") == "NO_ROWS")
out = run(LOGIN, lambda d: d["access"][0].update(granted=True))
case("permiso-sin-esquema", effective(out, "anon") == "DENIED")
out = run(LOGIN, lambda d: d["access"][3].update(bypass_rls=False, force_rls=True))
case("dueno-con-reglas-forzadas", effective(out, "postgres") == "NO_ROWS")
policies = [({"permissive": True, "allows": "SOME"}, None, "SOME_ROWS"), ({"permissive": True, "allows": "ALL"}, None, "ALL_ROWS"),
            ({"permissive": True, "allows": "ALL"}, {"permissive": False, "allows": "SOME"}, "SOME_ROWS"),
            ({"permissive": True, "allows": "ALL"}, {"permissive": False, "allows": "NONE"}, "NO_ROWS")]
case("politicas-que-suman-y-que-limitan", all(effective(run(LOGIN, lambda d: d["access"][1].update(
    granted=True, policies=[p for p in (a, b) if p])), "authenticated") == want for a, b, want in policies))
out = run(LOGIN, lambda d: d.update(row_facts=[]))
case("filas-no-contadas", len(kinds(out, "EXISTING_ROWS_NOT_VERIFIED")) == 1)

# Cambio de tabla.
change = run(CHANGE)
case("filas-actuales-incumplen", "12 de 400" in kinds(change, "EXISTING_ROWS_FAIL")[0]["statement"])
effects = {(c["object"], c["effect"]) for c in change["consumers"] if c["change"].startswith("DROP")}
case("consumidores-por-columna", effects == {("demo.v_pagos", "AFFECTED"), ("demo.v_montos", "NOT_AFFECTED"), ("demo.reporte_canal", "POSSIBLE")})
case("consumidor-no-afectado-sin-hallazgo", len(kinds(change, "CONSUMER_AFFECTED")) == 2)
case("cambio-sin-retorno", len(kinds(change, "NO_REVERSAL")) == 1)
case("escritura-actual-rechazada", len(kinds(change, "WRITER_MUST_COMPLY")) == 1)
case("doble-escritura", len(kinds(change, "DUPLICATES_POSSIBLE")) == 1)
out = run(CHANGE, lambda d: d["relations"][0]["unique_keys"].append(["operacion"]))
case("clave-unica-evita-duplicado", not kinds(out, "DUPLICATES_POSSIBLE"))
case("reglas-por-fila-sin-politica", effective(change, "portal") == "NO_ROWS" and kinds(change, "ACCESS_DIFFERS")[0]["owner"] == "SEGURIDAD")
case("todo-revisado", not kinds(change, "CONSUMERS_NOT_VERIFIED"))
out = run(CHANGE, lambda d: d["dependents"].append({"object": "demo.pagos", "kind": "VIEW", "depends_on": "demo.reporte_canal", "source_ref": "x"}))
case("dependencia-circular-termina", len(out["consumers"]) == len(change["consumers"]))


def clean(d):
    for key in ("changes", "writers", "access", "dependents", "row_facts"):
        d.pop(key)
    d["queries"] = [{"id": "simple", "base": "demo.pagos", "measures": [{"name": "total", "function": "SUM", "relation": "demo.pagos", "column": "monto"}]}]


out = run(CHANGE, clean)
case("consulta-correcta-queda-limpia", out["status"] == "REVIEW_READY" and not out["findings"])


# Dinero en SALY: la clave única no alcanza.
saly = run(SALY)
case("saly-se-revisa", saly["status"] == "REVIEW_READY_WITH_FINDINGS" and saly["business"] == "SALY")
case("saly-saldo-usado-dos-veces", len(kinds(saly, "BALANCE_RACE")) == 1)
case("saly-abono-sin-respuesta-ni-correccion", len(kinds(saly, "UNCERTAIN_OUTCOME")) == 1 and len(kinds(saly, "NO_COMPENSATION")) == 1)
case("saly-conciliacion-declarada", not kinds(saly, "NOT_RECONCILED"))
case("saly-importe-que-redondea", len(kinds(saly, "INEXACT_AMOUNT")) == 1)
case("saly-metrica-con-regla-publicada", not kinds(saly, "METRIC_WITHOUT_DEFINITION"))
case("saly-adelantos-y-descuentos-se-multiplican", {f["measure"] for f in kinds(saly, "DOUBLE_COUNT")} == {"adelantado", "descontado"})


def money(**values):
    return lambda d: d["writers"][0]["money"].update(values)


out = run(SALY, lambda d: relation(d, "propuesta.ordenes_abono")["unique_keys"].append(["solicitud_id", "intento"]))
case("clave-unica-no-protege-el-saldo", not kinds(out, "DUPLICATES_POSSIBLE") and len(kinds(out, "BALANCE_RACE")) == 1)
case("saldo-reservado", not kinds(run(SALY, money(limit_guard="Bloquea la solicitud y revalida lo acreditado")), "BALANCE_RACE"))
case("sin-limite-no-hay-carrera", not kinds(run(SALY, money(checks_a_limit=False)), "BALANCE_RACE"))
case("sin-conciliacion", len(kinds(run(SALY, money(reconciles_with=" ")), "NOT_RECONCILED")) == 1)
out = run(SALY, money(external_effect=False))
case("movimiento-interno", not kinds(out, "UNCERTAIN_OUTCOME") and not kinds(out, "NO_COMPENSATION"))
case("dinero-incompleto", codes(run(SALY, lambda d: d["writers"][0]["money"].pop("checks_a_limit"))) == {"MONEY_FIELD_MISSING"})

# Dos negocios, nunca mezclados.
case("tablas-lf-en-pedido-saly", codes(run(REPORT, lambda d: d.update(business="SALY"))) == {"MIXED_BUSINESS"})
case("definicion-saly-en-pedido-lf", codes(run(LOGIN, lambda d: d.update(definitions=SALY["definitions"]))) == {"MIXED_BUSINESS"})
case("fuente-saly-etiquetada-como-lf", codes(run(LOGIN, lambda d: d.update(definitions=[{**SALY["definitions"][0], "business": "LF"}])))
     == {"MIXED_BUSINESS"})
case("etiqueta-de-otro-negocio", codes(run(CHANGE, lambda d: d["relations"][0].update(business="SALY"))) == {"MIXED_BUSINESS"})
case("relacion-sin-negocio", codes(run(CHANGE, lambda d: d["relations"][0].pop("business"))) == {"SOURCE_BUSINESS_MISSING"})
case("tabla-compartida-se-acepta", run(CHANGE, lambda d: d["relations"][0].update(business="SHARED"))["findings"] == change["findings"])

# Fechas, claves y definiciones.
case("fecha-que-no-existe", all(codes(run(LOGIN, lambda d: d.update(as_of=v))) == {"AS_OF_INVALID"} for v in ("2026-02-31", "20261222")))
case("vigencia-que-no-existe", codes(run(SALY, lambda d: d["definitions"][0].update(valid_from="2026-02-31"))) == {"SOURCE_DATE_INVALID"})
case("definicion-incompleta", codes(run(SALY, lambda d: d["definitions"][0].update(statement=""))) == {"DEFINITION_INCOMPLETE"})
case("definicion-inventada", codes(run(LOGIN, lambda d: d["metrics"][0].update(definition_ref="no/existe"))) == {"UNKNOWN_DEFINITION"})
out = run(SALY, lambda d: d["definitions"][0].update(status="CANDIDATA"))
case("definicion-candidata-no-obliga", len(kinds(out, "METRIC_WITHOUT_DEFINITION")) == 1)
for change_dates in ({"valid_to": "2026-12-01"}, {"valid_from": "2027-01-01"}):
    out = run(SALY, lambda d: d["definitions"][0].update(change_dates))
    case(f"definicion-fuera-de-vigencia-{next(iter(change_dates))}", len(kinds(out, "METRIC_WITHOUT_DEFINITION")) == 1)


def other_target(d):
    relation(d, LOADS)["columns"]["otro_id"] = {"nullable": False}
    d["queries"][1]["joins"][0]["on"] = [["load_id", "otro_id"]]


out = run(REPORT, other_target)
case("union-a-otra-columna-destino", len(kinds(out, "JOIN_DIFFERS_FROM_KEY", VIEW)) == 1 and not kinds(base, "JOIN_DIFFERS_FROM_KEY"))
case("clave-foranea-incompleta", codes(run(REPORT, lambda d: relation(d, ERRORS)["foreign_keys"][0].pop("to_columns"))) == {"FOREIGN_KEY_INCOMPLETE"})
case("clave-foranea-a-columna-inexistente", codes(run(REPORT, lambda d: relation(d, ERRORS)["foreign_keys"][0].update(to_columns=["x"])))
     == {"UNKNOWN_COLUMN"})


# Incompletos.
def several(d):
    d["queries"][0]["joins"][0]["type"] = "FULL"
    d["queries"][0]["measures"][0]["column"] = "no_existe"
    d["queries"][1]["base"] = "demo.no_existe"


out = run(REPORT, several)
case("informa-todos-los-problemas", out["status"] == "RETURN_TO_WORKER"
     and {"JOIN_TYPE_UNSUPPORTED", "UNKNOWN_COLUMN", "UNKNOWN_RELATION"} <= codes(out) and not out["findings"])
bad_joins = [({"on": []}, "JOIN_WITHOUT_CONDITION"), ({"left": ERRORS}, "JOIN_ORDER_INVALID"), ({"relation": LOADS}, "REPEATED_RELATION")]
case("uniones-invalidas", all(code in codes(run(REPORT, lambda d: d["queries"][0]["joins"][0].update(v))) for v, code in bad_joins))
case("relacion-incompleta", codes(run(REPORT, lambda d: d["relations"][0].pop("source_ref"))) == {"RELATION_FIELD_MISSING"})
case("relacion-duplicada", codes(run(REPORT, lambda d: d["relations"].append(d["relations"][0]))) == {"DUPLICATE_RELATION"})
case("filtro-sobre-tabla-ausente", codes(run(REPORT, lambda d: d["queries"][1].update(required_match=["demo.x"]))) == {"UNKNOWN_RELATION"})
case("medida-fuera-de-la-consulta", codes(run(REPORT, lambda d: d["queries"][1]["measures"].append(
    {"name": "x", "function": "SUM", "relation": "lf_ops.empresas", "column": "company_id"}))) == {"MEASURE_OUTSIDE_QUERY"})
case("fecha-inexistente", codes(run(REPORT, lambda d: d["queries"][0]["time_bucket"].update(column="no_existe"))) == {"UNKNOWN_COLUMN"})
case("evento-sin-definicion", codes(run(LOGIN, lambda d: d["metrics"][0].update(events=["OTRO"]))) == {"UNKNOWN_EVENT"})
case("cambio-no-soportado", codes(run(CHANGE, lambda d: d["changes"][0].update(action="TRUNCATE"))) == {"CHANGE_UNSUPPORTED"})
out = run(REPORT, lambda d: d.update(relations=[], queries=[], as_of=""))
case("sin-estructura-ni-fecha", out["status"] == "NEEDS_SOURCE_CONTEXT" and codes(out) == {"AS_OF_INVALID", "RELATIONS_MISSING", "NOTHING_TO_REVIEW"})
case("entrada-mal-formada", execute({**REPORT, "queries": [{"id": 1}]})["status"] == "RETURN_TO_WORKER" and
     execute([])["status"] == "NEEDS_SOURCE_CONTEXT")

# Rechazo.
case("negocio-sin-resolver", all(codes(run(REPORT, lambda d: d.update(business=b))) == {"BUSINESS_UNRESOLVED"} for b in ("OTRO", None)))
case("pedido-de-escritura", codes(run(REPORT, lambda d: d.update(effect="WRITE"))) == {"EFFECT_NOT_READ_ONLY"})
out = run(REPORT, lambda d: d.update(note="persona@example.com", api_key="valor-de-prueba", rows=[{"id": 1}]))
case("filas-secretos-y-datos-personales", out["status"] == "BLOCKED_SCOPE"
     and codes(out) == {"PERSONAL_DATA_IN_INPUT", "SECRET_IN_INPUT", "ROW_CONTENT_IN_INPUT"}
     and "persona@" not in json.dumps(out) and "valor-de-prueba" not in json.dumps(out))

failed = [r["case"] for r in results if not r["pass"]]
print(json.dumps({"status": "FAIL" if failed else "PASS", "passed": len(results) - len(failed), "total": len(results),
                  "failed": failed, "proof": "LOCAL_REFERENCE_ONLY"}, ensure_ascii=False))
sys.exit(bool(failed))
