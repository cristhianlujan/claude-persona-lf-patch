"""Pruebas locales del comparador. No acreditan una invocación gobernada."""
import copy
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "runtime"))
from review import execute  # noqa: E402

LOGIN = json.loads((ROOT / "fixtures/portal_ejemplo.json").read_text(encoding="utf-8"))
SALY = json.loads((ROOT / "fixtures/abono_saly.json").read_text(encoding="utf-8"))
TABLE = json.loads((ROOT / "fixtures/tabla_nueva.json").read_text(encoding="utf-8"))
C01, C03 = "lf_ops.nucleo_regla_versiones/EJ-R01@1", "lf_ops.nucleo_regla_versiones/EJ-R03@1"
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


def kinds(out, kind):
    return [f for f in out["findings"] if f["kind"] == kind]


def codes(out):
    return {p["code"] for p in out["problems"]}


def scenario(out, name):
    return next(s["result"] for s in out["scenarios"] if s["id"] == name)


def source(data, ref):
    return next(s for s in data["sources"] if s["ref"] == ref)


def reading(data, name):
    return next(r for r in data["readings"] if r["id"] == name)


base = run(LOGIN)
clash = kinds(base, "CONTRADICTION")
case("login-encuentra-un-solo-choque", len(clash) == 1 and clash[0]["source_refs"] == [C01, C03])
case("login-ubica-el-choque", clash[0]["where"]["antiguedad_contrasena"] == ["3_MESES_O_MAS"]
     and clash[0]["where"]["dias_sin_uso"] == ["MENOS_DE_30"] and clash[0]["where_is_exact"])
case("login-choque-no-alcanza-administradores", clash[0]["subjects"] == ["3", "4", "5", "6"])
case("treinta-dias-no-es-choque", scenario(base, "treinta-dias-sin-uso") == "CONTROL_REQUIRED")
case("choque-va-al-dueno", clash[0]["resolution"] == "OWNER_DECISION_REQUIRED")
case("codigo-repetido-en-cada-ingreso", [f["reading_id"] for f in kinds(base, "REPEATED_DEMAND")] == ["C01-CONTRASENA"])
case("equipo-robado-sin-segunda-barrera", [f["scenario_id"] for f in kinds(base, "ADVERSE_CASE_WITHOUT_CONTROL")]
     == ["equipo-robado-aun-reconocido", "correo-comprometido-recupera-contrasena"])
case("candidata-que-trata-el-caso", next(f for f in kinds(run(SALY), "ADVERSE_CASE_WITHOUT_CONTROL"))["non_binding_refs"]
     == ["saly.nucleo_regla_versiones/SALY-EJ-02@1"])
case("equipo-revocado-pide-codigo", scenario(base, "equipo-revocado") == "CONTROL_REQUIRED")
case("administrador-sin-regla-entregada", scenario(base, "administrador-en-equipo-conocido") == "NO_RULE_APPLIES")
case("candidata-no-obliga", "lf_ops.politicas_seguridad/9002" in base["non_binding_sources"])
case("vigente-que-depende-de-candidata", len(kinds(base, "DEPENDS_ON_NON_BINDING")) == 1)
case("cliente-sin-permiso-directo", {c["result"] for c in base["access_checks"]} == {"ALIGNED"})

out = run(LOGIN, lambda d: source(d, C03).update(status="CANDIDATO"))
case("si-una-regla-es-candidata-no-hay-choque", not kinds(out, "CONTRADICTION") and C03 in out["non_binding_sources"])
out = run(LOGIN, lambda d: source(d, C01).update(valid_to="2026-12-01"))
case("regla-vencida-no-obliga", not kinds(out, "CONTRADICTION"))
out = run(LOGIN, lambda d: source(d, C01).update(valid_from="2027-01-01"))
case("regla-futura-no-obliga", C01 in out["non_binding_sources"])
out = run(LOGIN, lambda d: d.update(derivations=d["derivations"][1:]))
case("sin-la-regla-de-30-dias-aparece-otro-choque", len(kinds(out, "CONTRADICTION")) == 2)
out = run(LOGIN, lambda d: reading(d, "C01-CONTRASENA").update(quote="pedir código siempre"))
case("cita-inventada", out["status"] == "RETURN_TO_WORKER" and codes(out) == {"QUOTE_NOT_IN_SOURCE"} and not out["findings"])
out = run(LOGIN, lambda d: d["scenarios"][0]["state"].pop("confianza"))
case("situacion-incompleta", codes(out) == {"SCENARIO_STATE_INVALID"})
out = run(LOGIN, lambda d: d["scenarios"][5]["state"].update(dispositivo="RECONOCIDO"))
case("situacion-imposible-segun-reglas", scenario(out, "treinta-dias-sin-uso") == "IMPOSSIBLE_UNDER_RULES")
out = run(LOGIN, lambda d: source(d, "lf_ops.politicas_seguridad/9001").pop("not_compared_reason"))
case("fuente-omitida-queda-a-la-vista", len(kinds(out, "SOURCE_NOT_COMPARED")) == 1)


def several(d):
    reading(d, "C01-CONTRASENA").update(quote="inventada")
    reading(d, "C03-RECONOCIDO").update(subjects=[])
    reading(d, "C07-CLIENTE").update(decision="REQUIRE")


out = run(LOGIN, several)
case("informa-todos-los-problemas", codes(out) == {"QUOTE_NOT_IN_SOURCE", "SUBJECTS_MISSING", "INVALID_DECISION"})
out = run(LOGIN, lambda d: d.update(sources=[], as_of=""))
case("sin-reglas-ni-fecha", out["status"] == "NEEDS_SOURCE_CONTEXT" and {"AS_OF_INVALID", "SOURCES_MISSING"} <= codes(out))

# Dos negocios, nunca mezclados.
saly = run(SALY)
case("saly-se-revisa", saly["status"] == "REVIEW_READY_WITH_FINDINGS" and saly["business"] == "SALY")
case("saly-candidatas-no-obligan", not saly["binding_sources"] and len(kinds(saly, "NON_BINDING_SOURCE")) == 6)
case("saly-dinero-sin-regla-que-obligue", len(kinds(saly, "ADVERSE_CASE_WITHOUT_CONTROL")) == 5)
out = run(SALY, lambda d: [s.update(status="PUBLICADA") for s in d["sources"]])
case("saly-si-se-publican-queda-una-sola-persona", [f["scenario_id"] for f in kinds(out, "ADVERSE_CASE_WITHOUT_CONTROL")]
     == ["misma-persona-solicita-y-confirma"])
out = run(LOGIN, lambda d: d.update(business="SALY"))
case("reglas-lf-en-pedido-saly", out["status"] == "BLOCKED_SCOPE" and codes(out) == {"MIXED_BUSINESS"} and not out["findings"])
out = run(SALY, lambda d: d.update(business="LF"))
case("reglas-saly-en-pedido-lf", out["status"] == "BLOCKED_SCOPE" and codes(out) == {"MIXED_BUSINESS"})
out = run(LOGIN, lambda d: d["sources"].append({**SALY["sources"][0], "business": "LF"}))
case("fuente-saly-etiquetada-como-lf", codes(out) == {"MIXED_BUSINESS"})
out = run(TABLE, lambda d: d["sources"][0].update(business="SALY"))
case("etiqueta-de-otro-negocio", codes(out) == {"MIXED_BUSINESS"})
out = run(TABLE, lambda d: d["sources"][0].update(business="SHARED"))
case("fuente-compartida-se-acepta", out["status"] == "REVIEW_READY_WITH_FINDINGS")
case("fuente-sin-negocio", codes(run(TABLE, lambda d: d["sources"][0].pop("business"))) == {"SOURCE_FIELD_MISSING"})
case("fuente-con-negocio-desconocido", codes(run(TABLE, lambda d: d["sources"][0].update(business="OTRO"))) == {"SOURCE_BUSINESS_INVALID"})
case("negocio-sin-resolver", all(codes(run(LOGIN, lambda d: d.update(business=b))) == {"BUSINESS_UNRESOLVED"} for b in ("OTRO", None)))

# Fechas, abuso y lecturas.
case("fecha-que-no-existe", all(codes(run(LOGIN, lambda d: d.update(as_of=v))) == {"AS_OF_INVALID"} for v in ("2026-02-31", "20261222", "2026-13-01")))
case("vigencia-que-no-existe", codes(run(LOGIN, lambda d: d["sources"][0].update(valid_to="2026-02-31"))) == {"SOURCE_DATE_INVALID"})
case("sin-temas", codes(run(LOGIN, lambda d: d.update(signals=[]))) == {"SIGNALS_MISSING"})
case("abuso-completo-sin-aviso", not kinds(base, "ABUSE_CASE_NOT_COVERED") and not kinds(saly, "ABUSE_CASE_NOT_COVERED"))
out = run(LOGIN, lambda d: d.update(scenarios=[]))
case("sin-situaciones-de-abuso-avisa", {f["moment"] for f in kinds(out, "ABUSE_CASE_NOT_COVERED")}
     == {"RECOGNIZED", "STOLEN_OR_COMPROMISED", "REVOKED", "RECOVERY"})
out = run(LOGIN, lambda d: d.update(scenarios=[], moments_not_applicable=[
    {"moment": m, "reason": "No hay equipos en este acceso."} for m in ("RECOGNIZED", "STOLEN_OR_COMPROMISED", "REVOKED", "RECOVERY")]))
case("situacion-excluida-con-motivo", not kinds(out, "ABUSE_CASE_NOT_COVERED"))
out = run(LOGIN, lambda d: d.update(moments_not_applicable=[{"moment": "REVOKED", "reason": " "}]))
case("situacion-excluida-sin-motivo", codes(out) == {"EXCLUSION_WITHOUT_REASON"})
out = run(LOGIN, lambda d: reading(d, "C03-RECONOCIDO").update(decision="REQUIRE"))
case("lectura-invertida-avisa", [f["reading_id"] for f in kinds(out, "READING_TO_CONFIRM")] == ["C03-RECONOCIDO"])
out = run(TABLE, lambda d: reading(d, "CLIENTE").update(decision="ALLOW"))
case("prohibicion-leida-como-permiso-avisa", [f["reading_id"] for f in kinds(out, "READING_TO_CONFIRM")] == ["CLIENTE"])
out = run(TABLE, lambda d: (d["sources"][0].update(statement="Solo el servicio lee reportes."),
                            d.update(readings=[{**d["readings"][1], "quote": "Solo el servicio lee reportes"}])))
case("solo-uno-puede-es-una-prohibicion", not kinds(out, "READING_TO_CONFIRM"))
case("lecturas-correctas-sin-aviso", not kinds(base, "READING_TO_CONFIRM") and not kinds(run(TABLE), "READING_TO_CONFIRM"))
case("lectura-y-cita-llegan-al-juez", len(base["readings"]) == len(LOGIN["readings"]) and base["readings"][0]["quote"])
out = run(LOGIN, lambda d: d.update(effect="WRITE"))
case("pedido-de-escritura", codes(out) == {"EFFECT_NOT_READ_ONLY"})
out = run(LOGIN, lambda d: d["observed_access"].update(token="valor-de-prueba"))
blocked = out
case("secreto-en-la-entrada", codes(out) == {"SECRET_IN_INPUT"} and "valor-de-prueba" not in json.dumps(out))
out = run(LOGIN, lambda d: d.update(request="acceso de persona@example.com"))
case("dato-personal-en-la-entrada", codes(out) == {"PERSONAL_DATA_IN_INPUT"} and "persona@" not in json.dumps(out))
case("entrada-mal-formada", execute({**LOGIN, "sources": "x"})["status"] == "RETURN_TO_WORKER"
     and execute([])["status"] == "NEEDS_SOURCE_CONTEXT")

table = run(TABLE)
case("tabla-permiso-prohibido", len(kinds(table, "FORBIDDEN_GRANT")) == 1)
case("tabla-permiso-que-falta", len(kinds(table, "MISSING_GRANT")) == 1)
case("tabla-permiso-sin-regla", len(kinds(table, "GRANT_WITHOUT_RULE")) == 1)
out = run(TABLE, lambda d: d["observed_access"].update(grants=[
    {"subject": "PUBLIC", "resource": "demo.reportes", "action": "SELECT", "source_ref": "fixture/catalogo"}]))
case("permiso-publico-alcanza-a-todos", {c["subject"] for c in out["access_checks"] if c["result"] == "FORBIDDEN_GRANT"}
     == {"anon", "authenticated"})
out = run(TABLE, lambda d: d.update(observed_access={}))
case("sin-permisos-observados-no-aprueba", {c["result"] for c in out["access_checks"]} == {"NOT_VERIFIED"}
     and out["status"] == "REVIEW_READY_WITH_FINDINGS")
out = run(TABLE, lambda d: d["observed_access"]["resources"][0].update(rls=False))
case("sin-seguridad-por-filas", len(kinds(out, "ROW_SECURITY_OFF")) == 1)


def clean(d):
    rows = d["observed_access"]
    rows["grants"] = [{"subject": "service_role", "resource": "demo.reportes", "action": a, "source_ref": "fixture/catalogo"}
                      for a in ("SELECT", "INSERT")]


out = run(TABLE, clean)
case("tabla-correcta-sin-hallazgos", out["status"] == "REVIEW_READY" and not out["findings"])
out = run(TABLE, lambda d: d["observed_access"]["resources"][0].update(force_rls=False))
case("dueno-salta-la-seguridad-por-filas", len(kinds(out, "OWNER_BYPASSES_ROW_SECURITY")) == 1)

# Cada referencia incompleta se devuelve con su código.
broken = [
    ("READINGS_MISSING", lambda d: d.update(readings=[])),
    ("DUPLICATE_SOURCE", lambda d: d["sources"].append(d["sources"][0])),
    ("DUPLICATE_READING_ID", lambda d: d["readings"].append(d["readings"][0])),
    ("EMPTY_DIMENSION", lambda d: d["dimensions"].update(vacia={"values": []})),
    ("QUOTE_NOT_IN_SOURCE", lambda d: d["dimensions"]["dispositivo"].update(quote="inventada")),
    ("UNKNOWN_SOURCE", lambda d: d["readings"][0].update(source_ref="no/existe")),
    ("READING_INCOMPLETE", lambda d: reading(d, "C07-CLIENTE").pop("resource")),
    ("UNKNOWN_DIMENSION", lambda d: d["readings"][0].update(when={"no_existe": ["x"]})),
    ("UNKNOWN_VALUE", lambda d: d["readings"][0].update(when={"dispositivo": ["OTRO"]})),
    ("DERIVATION_INCOMPLETE", lambda d: d["derivations"][0].update(then={})),
    ("SCENARIO_INCOMPLETE", lambda d: d["scenarios"][0].pop("subject")),
    ("TOO_MANY_STATES", lambda d: d["dimensions"].update({f"x{i}": {"values": list("abcdefghij")} for i in range(5)})),
]
for code, change in broken:
    case("devuelve-" + code.lower(), code in codes(run(LOGIN, change)))
out = run(LOGIN, lambda d: reading(d, "C03-RECONOCIDO").update(control="OTRO_CONTROL"))
case("controles-distintos-no-chocan", not kinds(out, "CONTRADICTION"))


def opposite_on_other_table(d):
    d["readings"][1] = {**d["readings"][1], "subjects": ["service_role"], "resource": "demo.otra"}


case("tablas-distintas-no-chocan", not kinds(run(TABLE, opposite_on_other_table), "CONTRADICTION"))
out = run(TABLE, lambda d: d["readings"][1].update(subjects=["service_role"], actions=["SELECT"]))
case("misma-tabla-si-choca", len(kinds(out, "CONTRADICTION")) == 1)
out = run(LOGIN, lambda d: reading(d, "C03-RECONOCIDO").update(when={"antiguedad_contrasena": ["3_MESES_O_MAS"]}))
case("lo-que-no-se-exige-no-se-repite", [f["reading_id"] for f in kinds(out, "REPEATED_DEMAND")] == ["C01-CONTRASENA"])
out = run(SALY, lambda d: d.update(signals=["PERSONAL_DATA", "EXTERNAL_PROVIDER"]))
case("datos-personales-exigen-mirar-la-salida", {f["moment"] for f in kinds(out, "ABUSE_CASE_NOT_COVERED")} == {"DATA_EXIT", "DIRECT_DATA_ACCESS"})
case("nunca-dice-que-funciona-en-ejecucion", not base["runtime_verified"] and base["no_write"])

if "--write-examples" in sys.argv:
    for name, value in (("portal_ejemplo_output", base), ("tabla_nueva_output", table), ("abono_saly_output", saly), ("blocked_output", blocked)):
        (ROOT / f"examples/{name}.json").write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
passed = sum(r["pass"] for r in results)
print(json.dumps({"passed": passed, "total": len(results), "failed": [r["case"] for r in results if not r["pass"]],
                  "proof": "LOCAL_REFERENCE_ONLY"}, ensure_ascii=False))
sys.exit(passed != len(results))
