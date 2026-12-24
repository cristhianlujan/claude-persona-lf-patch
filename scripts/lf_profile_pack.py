#!/usr/bin/env python3
"""Motor común de perfiles: crea paquetes completos y recorre todos los existentes.

  create  definición (JSON) -> paquete completo, medido con el estándar del Actualizador.
  birth   checklist de nacimiento: consulta de lectura y, con sus filas, qué le falta a cada activo.
  fleet   mide todos los perfiles de profiles/, prepara la reparación común de cada uno y dice qué
          falta donde hace falta una decisión. Con --apply entrega cada candidato, uno por uno, a
          scripts/lf_profile_update_run.py, que conserva todos sus controles.

La parte común vive en skills/profile_creator/kit/. No hay nombres de perfiles en este archivo.
create y fleet sin --apply no escriben en profiles/, GitHub ni la base de datos.
"""
import argparse
import copy
import json
import re
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CREATOR = ROOT / "skills/profile_creator"
KIT = CREATOR / "kit"
sys.dont_write_bytecode = True
sys.path[:0] = [str(CREATOR / "validators"), str(KIT)]
import evaluate_s26_profile_baseline as standard  # noqa: E402
from jsonschema import Draft202012Validator  # noqa: E402
from runtime_output import values  # noqa: E402
from validate_candidate_depth import validate_candidate  # noqa: E402

CODE = re.compile(r"^(?:PERFIL-[A-Z0-9-]+|ACT-[0-9]{4})$")
BINDING, COMMON = "contracts/runtime_binding.json", "validators/common_runtime.py"
RETIRED = "skills/profile_creator/kit/retired_profiles.json"  # conservan sus archivos; el recorrido no los lee
REGISTRY_SQL = ("select codigo_activo, ruta_esperada from public.lf_activos "
                "where tipo_activo='PERFIL' and archived_at is null order by 1")


def kit():
    return json.loads((KIT / "kit.json").read_text(encoding="utf-8"))


def dump(value):
    return json.dumps(value, ensure_ascii=False, indent=2) + "\n"


def write(folder, files):
    for rel, content in files.items():
        path = folder / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")


def measure(folder, slug):
    """Mide una carpeta con el mismo evaluador que usa el Actualizador."""
    with tempfile.TemporaryDirectory(prefix="lf-pack-") as tmp:
        root = Path(tmp)
        shutil.copytree(folder, root / "profiles" / slug, ignore=shutil.ignore_patterns("__pycache__"))
        target = root / standard.BASELINE_REL
        target.parent.mkdir(parents=True)
        shutil.copyfile(ROOT / standard.BASELINE_REL, target)
        return standard.evaluate(root, slug)


def max_context():
    """Tope común de texto que un perfil carga al modelo. El límite no crece con el contenido."""
    return json.loads((ROOT / standard.BASELINE_REL).read_text(encoding="utf-8"))["model_context_max_chars"]


def failed(result):
    return [k for k, v in result["dimensions"].items() if not v["pass"]]


def text_fields(schema, value, path="", required=True):
    """Campos de texto libre obligatorios y con contenido en el ejemplo, como `lista[].campo`."""
    if isinstance(value, dict):
        props, needed = schema.get("properties", {}), schema.get("required", [])
        return [f for k, v in value.items() if isinstance(props.get(k), dict)
                for f in text_fields(props[k], v, f"{path}.{k}" if path else k, k in needed)]
    if isinstance(value, list):
        items = schema.get("items", {})
        return list(dict.fromkeys(f for v in value if isinstance(items, dict) for f in text_fields(items, v, path + "[]", required)))
    free = not any(k in schema for k in ("enum", "const", "pattern", "format", "$ref", "oneOf", "anyOf"))
    return [path] if isinstance(value, str) and value.strip() and required and free else []


def suite(schema, example_ref, example, phrases):
    fields = text_fields(schema, example)
    if not fields:
        return None
    # El control correcto alarga la explicación más larga; un texto que se repite es una referencia y no se toca.
    text = json.dumps(example, ensure_ascii=False)
    first = {f: str(values(example, f)[0]) for f in fields}
    own = [f for f in fields if text.count(json.dumps(first[f], ensure_ascii=False)) == 1] or fields
    control = max(own, key=lambda f: len(first[f]))
    return {"schema": "LF_PROFILE_ADVERSARIAL_SUITE_V1", "base_example": example_ref, "min_cases": 20, "min_catch_rate": 1,
            "blank_fields": fields, "injections": [{"fields": fields, "phrases": phrases, "match": "exact"}],
            "case_duplicate_ids": [],
            "valid_controls": [{"name": "Texto con más detalle", "set": {control: first[control] + " Detalle adicional."}}]}


def partition(schema, classes, default):
    return {"schema": "LF_PROFILE_EXECUTION_PARTITION_V1",
            "field_classes": {k: classes.get(k, default) for k in schema["properties"]},
            "deterministic_materialization": {}, "generation_limits": {}}


# ---------------------------------------------------------------- crear
NEEDS = {"profile_code": str, "slug": str, "title": str, "purpose": str, "activation": str, "do_not_activate": str,
         "role": str, "business": list, "inputs": list, "workflow": list, "decision_rules": list, "failure": dict,
         "fields": dict, "judge_checks": list, "research": list, "cases": list, "operation": dict, "design": dict}


def operation_errors(operation):
    """Lo que el perfil necesita para operar desde que nace; la base de datos lo aplica después."""
    errors = [f"FALTA:operation.{f}" for f in ("channels", "responsibilities") if not operation.get(f)]
    if operation.get("entry_policy") not in ("DIRECT", "DERIVATION_ONLY"):
        errors.append("INVALIDO:operation.entry_policy (DIRECT o DERIVATION_ONLY)")
    if not isinstance(operation.get("skills"), list):
        errors.append("FALTA:operation.skills (lista; vacía si solo usa las comunes)")
    return errors


def design_errors(design):
    """Las decisiones previas a crear: por qué este perfil, por qué no otro y a cuáles se parece."""
    errors = [f"FALTA:design.{f}" for f in ("domain", "naming_reason", "profile_reason") if not design.get(f)]
    options = design.get("alternatives") or []
    if len(options) < 2 or [o.get("decision") for o in options].count("SELECT") != 1 or any(
            not o.get(f) for o in options for f in ("option", "decision", "reason")):
        errors.append("INVALIDO:design.alternatives (mínimo 2, una sola con SELECT; option, decision y reason)")
    near = design.get("adjacent")
    if not isinstance(near, list) or any(not n.get(f) for n in near for f in ("path", "material_difference")):
        errors.append("INVALIDO:design.adjacent (path y material_difference; vacía si no hay perfiles cercanos)")
    return errors


def definition_errors(d):
    """Devuelve todo lo que falta de una vez, para completar la definición en una sola pasada."""
    if not isinstance(d, dict):
        return ["DEFINITION_NOT_OBJECT"]
    errors = [f"FALTA:{k}" for k, t in NEEDS.items() if not isinstance(d.get(k), t) or not d[k]]
    if errors:
        return errors
    k = kit()
    if not CODE.fullmatch(d["profile_code"]):
        errors.append("INVALIDO:profile_code")
    if not re.fullmatch(r"[a-z0-9][a-z0-9_]{1,63}", d["slug"]):
        errors.append("INVALIDO:slug")
    errors += operation_errors(d["operation"]) + design_errors(d["design"])
    errors += [f"CAMPO_COMUN_REDEFINIDO:{f}" for f in d["fields"] if f in k["common_fields"]]
    if any(not isinstance(t, str) or not t.strip() for t in d.get("sections", {}).values()):
        errors.append("INVALIDO:sections (título y texto)")
    errors += [f"CAMPO_SIN_ESQUEMA:{f}" for f, v in d["fields"].items() if not isinstance(v, dict) or not isinstance(v.get("schema"), dict)]
    errors += [f"FALTA:failure.{s}" for s in k["statuses"][2:] if not d["failure"].get(s)]
    errors += [f"FALTA:research[{i}].{f}" for i, r in enumerate(d["research"]) for f in ("source", "finding", "rule", "where", "exception") if not r.get(f)]
    if len(d["judge_checks"]) < 4:
        errors.append("FALTA:judge_checks (mínimo 4)")
    kinds, ids = [], []
    for i, case in enumerate(d["cases"]):
        kinds.append(case.get("kind"))
        ids.append(case.get("id"))
        need = ["id", "kind", "rule", "assertions"] + (["baseline", "mutation"] if case.get("kind") == "NEGATIVE_OUTPUT" else ["input", "output"])
        errors += [f"FALTA:cases[{i}].{f}" for f in need if not case.get(f)]
        if case.get("kind") not in ("POSITIVE", "NEGATIVE_INPUT", "NEGATIVE_OUTPUT"):
            errors.append(f"INVALIDO:cases[{i}].kind")
    positives = {c.get("id") for c in d["cases"] if c.get("kind") == "POSITIVE"}
    errors += [f"BASELINE_NO_POSITIVO:{c.get('id')}" for c in d["cases"] if c.get("kind") == "NEGATIVE_OUTPUT" and c.get("baseline") not in positives]
    if len(set(ids)) != len(ids):
        errors.append("CASO_REPETIDO")
    if "POSITIVE" not in kinds or kinds.count("NEGATIVE_INPUT") + kinds.count("NEGATIVE_OUTPUT") < 2 or len(kinds) < 4:
        errors.append("FALTA:cases (mínimo 4, con uno correcto y dos negativos)")
    return errors


def bullets(rows):
    return "\n".join(f"- {r}" for r in rows)


def numbered(rows):
    return "\n".join(f"{i}. {r}" for i, r in enumerate(rows, 1))


def mutate(document, mutation):
    out = copy.deepcopy(document)
    parts = [p.replace("~1", "/").replace("~0", "~") for p in mutation["pointer"][1:].split("/")]
    node = out
    for part in parts[:-1]:
        node = node[int(part) if isinstance(node, list) else part]
    key = int(parts[-1]) if isinstance(node, list) else parts[-1]
    if mutation["op"] == "remove":
        del node[key]
    else:
        node[key] = mutation["value"]
    return out


def build(d):
    """Paquete completo como {ruta: contenido}. Lo específico sale de la definición y lo común, del kit."""
    k, slug, code = kit(), d["slug"], d["profile_code"]
    pack_id = f"PROFILE_{slug.upper()}_V0_1_CANDIDATE"
    fields = {**copy.deepcopy(k["common_fields"]), **d["fields"]}
    fields["status"]["schema"]["enum"] = k["statuses"]
    fields["business"]["schema"]["enum"] = d["business"]
    schema = {"$schema": "https://json-schema.org/draft/2020-12/schema", "type": "object", "additionalProperties": False,
              "required": list(fields), "properties": {f: v["schema"] for f, v in fields.items()}}
    failure = bullets(f"`{s}`: {t}" for s, t in d["failure"].items())
    sections = {
        "Purpose": d["purpose"], "Activation triggers": d["activation"], "Do not activate when": d["do_not_activate"],
        "Role and ownership": d["role"], "Required inputs": bullets(d["inputs"]), "Workflow": numbered(d["workflow"]),
        "Business context": k["business_context"], "Decision rules": bullets(d["decision_rules"]), **d.get("sections", {}),
        "Outputs": "Objeto conforme a `schemas/output.schema.json`.\n\n" + bullets(
            f"`{f}`: {v.get('description', 'campo común del estándar')}" for f, v in fields.items()) + "\n\n" + k["handoff_rule"],
        "Failure behavior": failure, "Authority limits": " ".join([k["authority"], d.get("limits", "")]).strip()}
    files = {
        "SKILL.md": f"# SKILL — {d['title']}\n\n" + "\n\n".join(f"## {h}\n{t}" for h, t in sections.items()) + "\n",
        "README.md": f"# {d['title']}\n\n{d['purpose']}\n\nPaquete candidato de `{code}`, generado con `scripts/lf_profile_pack.py`. "
                     "Comprobar con `python3 validators/validate_pack.py`.\n",
        "contracts/main_contract.md": (
            f"# Contrato principal — {d['title']}\n\n## Inputs\n{bullets(d['inputs'])}\n\n## Decision scope\n{d['role']}\n\n"
            "## Evidence contract\nToda conclusión cita su fuente en `evidence_map`, con `source_ref` y lo que sostiene en `supports`. "
            "Una fuente de un negocio no sostiene una conclusión de otro.\n\n"
            f"## Case rules\n{bullets(dict.fromkeys(c['rule'] for c in d['cases']))}\n\n## Failure routing\n{failure}\n\n"
            f"## Output contract\nEl resultado cumple `schemas/output.schema.json` y `contracts/output_rules.json`.\n\n"
            f"## Authority limits\n{k['authority']}\n\n{k['maintenance']}"),
        "contracts/output_rules.json": dump({"schema_version": "LF_PROFILE_OUTPUT_RULES_V1", "rules": k["common_rules"] + d.get("output_rules", [])}),
        "schemas/output.schema.json": dump(schema),
        "judges/mini_judge.md": f"# Mini juez — {d['title']}\n\nRevisar el resultado (output) contra su fuente (source) y la evidencia. Un fallo devuelve RETURN o BLOCK.\n\n{numbered(d['judge_checks'])}\n",
        "judges/score_rubric.md": ("# Rúbrica\n\n## Pass\nPASS_VERDICTS: [\"READY_FOR_REVIEW\"]\n\nTodas las comprobaciones del mini juez se cumplen y cada conclusión tiene evidencia (evidence) abierta y leída.\n\n"
                                   "## Return or block\nFalta evidencia o una comprobación falla: RETURN. Conflicto de autoridad o de seguridad: BLOCK.\n"),
        "references/research_to_rules_matrix.md": "# De la investigación a las reglas\n\n| Fuente | Hallazgo | Regla |\n|---|---|---|\n" + "".join(
            f"| {r['source']} | {r['finding']} | {r['rule']} |\n" for r in d["research"]),
        "references/decision_matrix.md": f"# Decisiones de diseño\n\n{d['design']['profile_reason']}\n\n| Opción | Decisión | Motivo |\n|---|---|---|\n" + "".join(
            f"| {o['option']} | {o['decision']} | {o['reason']} |\n" for o in d["design"]["alternatives"]),
        "checklists/preflight_checklist.md": "# Antes de entregar\n\n" + "\n".join(f"- [ ] {c}" for c in d["judge_checks"]) + "\n",
        "handoffs/to_quality_pack.handoff.json": dump({"from": code, **k["quality_handoff"]}),
        "adapters/github_pack_adapter.md": f"# Adaptador de GitHub\n\nDestino: `profiles/{slug}`. Se publica solo por la operación gobernada y se comprueba leyendo la revisión exacta en `main`.\n",
        "validators/runtime_output.py": (KIT / "runtime_output.py").read_text(encoding="utf-8"),
        "validators/validate_pack.py": (KIT / "validate_pack.py").read_text(encoding="utf-8")}

    outputs = {c["id"]: c["output"] for c in d["cases"] if c["kind"] != "NEGATIVE_OUTPUT"}
    first = next(c["id"] for c in d["cases"] if c["kind"] == "POSITIVE")
    first_bad = next((c["id"] for c in d["cases"] if c["kind"] == "NEGATIVE_OUTPUT"), None)
    cases, quality, checks, props, oracles = [], [], {}, {}, []
    for case in d["cases"]:
        cid, negative = case["id"], case["kind"] == "NEGATIVE_OUTPUT"
        origin = case["baseline"] if negative else cid
        name = "good_output" if cid == first else "bad_output" if cid == first_bad else f"{cid}_output"
        out_ref, in_ref = f"examples/{name}.json", f"fixtures/{origin}/input.json"
        document = mutate(outputs[origin], case["mutation"]) if negative else case["output"]
        files[out_ref] = dump(document)
        if not negative:
            files[in_ref] = dump(case["input"])
        expected = "RETURN_TO_WORKER_FOR_SELF_REPAIR" if negative else document.get("status")
        cases.append({"id": cid, "fixture": in_ref, "expected_status": expected, "assertions": case["assertions"]})
        pointer = case["mutation"]["pointer"] if negative and case["mutation"]["op"] == "replace" else "/status"
        value = case["mutation"]["value"] if negative and case["mutation"]["op"] == "replace" else document.get("status")
        row = {"case_id": cid, "kind": case["kind"], "reviewer_disposition": expected, "input_ref": in_ref, "output_ref": out_ref,
               "source": {"path": "contracts/main_contract.md", "anchor": case["rule"]},
               "output_assertions": [{"pointer": pointer, "equals": value}]}
        if negative:
            row.update(baseline_ref="examples/good_output.json" if origin == first else f"examples/{origin}_output.json", mutation=case["mutation"])
        else:
            row["status_pointer"] = "/status"
        quality.append(row)
        checks[cid] = [f"case_{cid}"]
        props[f"case_{cid}"] = {"assertion": f"Comprobación local del caso {cid}: {case['assertions'][0]}", "runner_anchor": "def check_case("}
        oracles.append({"path": out_ref, "pointer": pointer, "equals": value})
    files["evals/eval_matrix.json"] = dump({
        "profile_pack_id": pack_id, "cases": cases, "example_quality": quality,
        "pending_native_cases": ["Ejecución real del perfil", "Revisión semántica"],
        "local_regression_contract": {"runner": "validators/validate_pack.py", "scope": "STRUCTURAL_AND_LOCAL_REFERENCE_MODEL_ONLY",
                                      "checks": checks, "check_properties": props, "artifact_assertions": oracles}})
    files[BINDING] = dump({
        "schema": "LF_PROFILE_RUNTIME_BINDING_V1", "profile_slug": slug, "profile_code": code,
        "runtime_schema": {"default": "schemas/output.schema.json", "output_modes": {}},
        "canonical_validator": {"path": "validators/runtime_output.py", "callable": "validate", "transport": "STDIN_JSON"},
        "semantic_utility": {"path": "validators/runtime_output.py", "callable": "evaluate"}, "governance": k["governance"],
        "operation": d["operation"],
        "model_context": {"full_source_to_model": False, "required_source_refs": [f"profiles/{slug}/SKILL.md"], "allow_additional_sources": True,
                          "source_projection": {"mode": "MARKDOWN_SECTIONS", "include_sections": list(sections), "max_chars": max_context()}},
        "execution_partition": partition(schema, {f: v["class"] for f, v in fields.items() if v.get("class")}, k["field_class_default"]),
        "execution_budget": k["execution_budget"],
        "adversarial_suite": suite(schema, "examples/good_output.json", outputs[first], k["placeholder_phrases"])})
    for i, row in enumerate(d["research"]):
        path, _, text = row["where"].partition("#")
        if not text or text not in files.get(path, ""):
            raise ValueError(f"research[{i}].where no aparece en el paquete: {row['where']}")
    manifest = {"schema_version": "lf-profile-pack-manifest/v1", "profile_pack_id": pack_id, "profile_slug": slug, "proposed_profile_code": code,
                "operation": "CREACION_PERFIL_LF", "document_status": "CANDIDATO", "operational_status": "READ_ONLY",
                "runtime": "NO_HABILITADO", "automatic_impact": "BLOQUEADO"}
    files["manifest.json"] = dump({**manifest, "required_files": sorted([*files, "manifest.json"])})
    return files


def create(definition, out):
    errors = definition_errors(definition)
    if errors:
        return {"status": "FALTAN_DATOS", "missing": errors}
    if out.exists() and any(out.iterdir()):
        return {"status": "DESTINO_OCUPADO", "missing": [str(out)]}
    slug = definition["slug"]
    try:
        files = build(definition)
    except (KeyError, IndexError, TypeError, ValueError) as exc:
        return {"status": "FALTAN_DATOS", "missing": [f"DEFINICION_INCOHERENTE:{type(exc).__name__}:{exc}"]}
    write(out, files)
    if slug in json.loads((KIT / "dimension_answers.json").read_text(encoding="utf-8"))["profiles"]:
        install_dimension_answers(out, slug)
        files = {name: (out / name).read_text(encoding="utf-8") for name in files}
    manifest = json.loads(files["manifest.json"])
    depth, _ = validate_candidate({
        "artifact_type": "PROFILE_PACK_CANDIDATE", "source_authority": "ACT-0001 / ACT-0045", "runtime_enabled": False,
        "exposes_user_facing_output": bool(definition.get("exposes_user_facing_output")), "files": files,
        "evidence_map": [{"source_ref": "supabase://public/v_lf_fuente_operativa/ACT-0045", "supports": ["governance authority"]}],
        **{f: manifest[f] for f in ("profile_pack_id", "document_status", "operational_status", "runtime", "automatic_impact")}})
    local = subprocess.run([sys.executable, "-B", str(out / "validators/validate_pack.py")], capture_output=True, text=True)
    result = measure(out, slug)
    ok = not failed(result) and not depth and local.returncode == 0
    return {"status": "PAQUETE_COMPLETO" if ok else "PAQUETE_CON_FALLAS", "profile_code": definition["profile_code"], "path": str(out),
            "files": len(files), "standard": f"{result['score']}/{result['required']}", "failed_dimensions": failed(result),
            "depth": depth, "local": json.loads(local.stdout or "{}").get("errors", [local.stderr[-300:]]),
            "pending": ["Revisión semántica del contenido", "Creación gobernada CREACION_PERFIL_LF"],
            "birth": birth_row(recipe("perfil"), {"code": definition["profile_code"], "PAQUETE": ok})}


# ---------------------------------------------------------------- checklist de nacimiento
def recipe(kind):
    return json.loads((KIT / "birth" / f"{kind}.json").read_text(encoding="utf-8"))


def birth_types():
    return sorted(p.stem for p in (KIT / "birth").glob("*.json"))


def birth_sql(r):
    """Una sola consulta de lectura para todos los activos del tipo."""
    base = [i for i in r["items"] if i["source"] == "BASE"]
    rows = r["rows"]
    columns = [f"({i['sql']}) as \"{i['id']}\"" for i in base]
    columns += [f"({i['applies']}) as \"{i['id']}:aplica\"" for i in r["items"] if "applies" in i]
    columns += [f"{i['declared']['sql']} as \"{i['declared']['field']}\"" for i in base if "declared" in i]
    columns += [f"{sql} as \"{name}\"" for name, sql in rows.get("columns", {}).items()]
    return f"select {rows['code']} as code, {rows['path']} as path, {', '.join(columns)} from {rows['from']} where {rows['where']} order by 1"


def birth_row(r, facts):
    """Lo que no se comprobó cuenta como pendiente, nunca como cumplido. Lo que la receta dice que no aplica no cuenta."""
    items = [i for i in r["items"] if facts.get(f"{i['id']}:aplica") is not False]
    pending = [{"id": i["id"], "title": i["title"], "resolved_by": i["resolved_by"]} for i in items if facts.get(i["id"]) is not True]
    total = len(items)
    return {"code": facts["code"], "state": "NACIMIENTO_INCOMPLETO" if pending else "NACIMIENTO_COMPLETO",
            "done": f"{total - len(pending)}/{total}", "pending": pending}


def repo_path(ref):
    """Ruta del repositorio dentro de una referencia github://dueño/repo[@versión]/ruta[#parte]."""
    ref = re.sub(r"^github://[^/]+/[^/]+/", "", str(ref or "")).split("#")[0].strip()
    ref = re.sub(r"^blob/[^/]+/", "", ref)
    return ref if ref and "://" not in ref and not ref.startswith("/") and ".." not in ref else ""


def files_ok(check, folder, facts):
    """Comprueba en el repositorio lo que pide la receta; cada clave es un requisito y se exigen todas."""
    ok = []
    if "exists" in check:
        ok.append(bool(folder) and all((folder / f).is_file() for f in check["exists"]))
    if "manifest" in check and folder and (folder / check["manifest"]).is_file():
        declared = json.loads((folder / check["manifest"]).read_text(encoding="utf-8")).get("files", [])
        ok.append(all((folder / f).is_file() for f in declared))
    if "any" in check:
        ok.append(bool(folder) and any(next(folder.glob(g), None) for g in check["any"]))
    if "ref" in check:
        value = facts.get(check["ref"])
        path = repo_path(value) if isinstance(value, str) else ""
        ok.append(value is True or bool(path) and (ROOT / path).exists())
    if "mentioned_in" in check:
        names = [n for n in (facts["code"], folder and folder.relative_to(ROOT).as_posix()) if n]
        found = re.compile(r"(?<![\w-])(?:" + "|".join(map(re.escape, names)) + r")(?![\w-])")
        ok.append(any(found.search(p.read_text(encoding="utf-8")) for p in ROOT.glob(check["mentioned_in"])))
    return bool(ok) and all(ok)


def birth_assets(kind, rows):
    """Suma a cada fila de la base lo que se mide en los archivos del activo y lo que su paquete declara."""
    r, result, rows = recipe(kind), [], [dict(row) for row in rows]
    paths = [re.sub(r"/SKILL\.md$", "", row.get("path") or "").rstrip("/") for row in rows]
    if "folders" in r["rows"]:  # una carpeta que la base no conoce también es un activo sin terminar de nacer
        for f in sorted(ROOT.glob(r["rows"]["folders"])):
            rel = f.relative_to(ROOT).as_posix()
            if f.is_dir() and not f.name.startswith("_") and not any(p == rel or p.startswith(rel + "/") for p in paths):
                rows.append({"code": f.name, "path": rel})
                paths.append(rel)
    for facts, path in zip(rows, paths):
        folder = ROOT / path if path else None
        if any(i["source"] == "PAQUETE" for i in r["items"]) and folder and (folder / "SKILL.md").is_file():
            facts["PAQUETE"] = not failed(measure(folder, folder.name))
        for item in (i for i in r["items"] if i["source"] == "ARCHIVOS"):
            facts[item["id"]] = files_ok(item["files"], folder, facts)
        binding = folder / BINDING if folder else None
        operation = json.loads(binding.read_text(encoding="utf-8")).get("operation", {}) if binding and binding.is_file() else {}
        for item in (i for i in r["items"] if "declared" in i):
            field = item["declared"]["field"]
            if set(operation.get(field, [])) - set(facts.get(field) or []):
                facts[item["id"]] = False
        result.append(birth_row(r, facts))
    return result


# ---------------------------------------------------------------- recorrer y reparar todos
def profile_code(folder, slug, registry):
    for row in registry:
        if re.sub(r"/SKILL\.md$", "", row.get("ruta_esperada") or "").rstrip("/") == f"profiles/{slug}":
            return row["codigo_activo"], "REGISTRO"
    for rel, key in ((BINDING, "profile_code"), ("manifest.json", "proposed_profile_code")):
        path = folder / rel
        if path.is_file():
            code = json.loads(path.read_text(encoding="utf-8")).get(key)
            if isinstance(code, str) and CODE.fullmatch(code):
                return code, "PAQUETE"
    return None, None


def accepts(folder, ref, spec):
    """Ejecuta el validador del perfil fuera de este proceso."""
    probe = ("import json,sys,importlib.util as u;p,c,e=sys.argv[1:];sys.path.insert(0,p.rsplit('/',1)[0]);"
             "s=u.spec_from_file_location('v',p);m=u.module_from_spec(s);s.loader.exec_module(m);r=getattr(m,c)(json.load(open(e)));"
             "sys.exit(0 if r.get('valid') is True or r.get('status')=='PASS' else 1)")
    return subprocess.run([sys.executable, "-B", "-c", probe, str(folder / spec["path"]), spec["callable"], str(folder / ref)],
                          capture_output=True, timeout=30).returncode == 0


def documents(node):
    """Todos los objetos contenidos en un JSON, del más externo al más interno."""
    if isinstance(node, dict):
        yield node
    for child in node.values() if isinstance(node, dict) else node if isinstance(node, list) else []:
        yield from documents(child)


def install_shared(folder, path):
    """El paquete lleva los módulos comunes que su validador importa: así se mide y corre sin depender de otra carpeta."""
    code = (folder / path).read_text(encoding="utf-8")
    for name in re.findall(r"^\s*(?:from|import)\s+(\w+)", code, re.MULTILINE):
        shared, local = CREATOR / "validators" / f"{name}.py", (folder / path).parent / f"{name}.py"
        if shared.is_file() and not local.exists():
            write(folder, {local.relative_to(folder).as_posix(): shared.read_text(encoding="utf-8")})


def correct_example(folder, slug, schema, validator):
    """Una salida que el esquema y el validador del perfil aceptan: de sus ejemplos o de sus casos ya registrados."""
    recorded = CREATOR / "operational_cases" / slug
    for source in sorted((folder / "examples").glob("*.json")) + sorted(recorded.glob("runs/*.json")):
        own = source.is_relative_to(folder)
        ref = source.relative_to(folder).as_posix() if own else "examples/complete_output.json"
        for document in documents(json.loads(source.read_text(encoding="utf-8"))) if not own else [json.loads(source.read_text(encoding="utf-8"))]:
            if not Draft202012Validator(schema).is_valid(document):
                continue
            if not own:
                write(folder, {ref: dump(document)})
            if accepts(folder, ref, validator):
                return ref, document
            if not own:
                (folder / ref).unlink()
    return None, None


def install_dimension_answers(folder, slug):
    """Agrega el espacio común de respuesta: esquema, clase del campo, ejemplo y explicación para el modelo."""
    spec = json.loads((KIT / "dimension_answers.json").read_text(encoding="utf-8"))
    binding = json.loads((folder / BINDING).read_text(encoding="utf-8"))
    for ref in [binding["runtime_schema"]["default"], *spec["profiles"][slug]]:
        current = (folder / ref).read_bytes()
        schema = json.loads(current)
        schema["properties"]["dimension_answers"] = spec["field"]
        write(folder, {f.relative_to(folder).as_posix(): dump(schema) for f in (folder / ref).parent.glob("*.json") if f.read_bytes() == current})
    binding["execution_partition"]["field_classes"]["dimension_answers"] = "SEMANTIC"
    suite_spec = binding["adversarial_suite"]
    example = json.loads((folder / suite_spec["base_example"]).read_text(encoding="utf-8"))
    example["dimension_answers"] = spec["example"]
    suite_spec["blank_fields"] = [*suite_spec.get("blank_fields", []), "dimension_answers[].detail"]
    write(folder, {BINDING: dump(binding), suite_spec["base_example"]: dump(example)})
    # Un ejemplo negativo difiere del correcto solo en su defecto: recibe la misma respuesta.
    matrix = folder / "evals/eval_matrix.json"
    rows = json.loads(matrix.read_text(encoding="utf-8")).get("example_quality", []) if matrix.is_file() else []
    for ref in {row["output_ref"] for row in rows if row.get("baseline_ref") == suite_spec["base_example"]}:
        write(folder, {ref: dump({**json.loads((folder / ref).read_text(encoding="utf-8")), "dimension_answers": spec["example"]})})
    parts = re.split(r"(?m)^(?=## )", (folder / "SKILL.md").read_text(encoding="utf-8"))
    sent = binding["model_context"]["source_projection"]["include_sections"]
    titles = [part.split("\n", 1)[0][3:].strip() for part in parts]
    at = next(titles.index(name) for name in spec["sections"] if name in sent and name in titles)
    intro, mark, rest = parts[at].partition("\n### ")
    parts[at] = intro.rstrip() + "\n\n" + spec["instruction"] + "\n\n" + ("### " + rest if mark else "")
    write(folder, {"SKILL.md": "".join(parts)})


def repair(folder, gaps, slug, size=""):
    """Aplica en la copia lo que se resuelve sin decidir nada del perfil. Devuelve lo hecho y lo que falta decidir."""
    k, done, pending = kit(), [], []
    path = folder / BINDING
    if "B02_UPDATE_GOVERNANCE" in gaps:
        contract = folder / "contracts/main_contract.md"
        previous = contract.read_text(encoding="utf-8").rstrip() + "\n\n" if contract.is_file() else ""
        write(folder, {"contracts/main_contract.md" if previous else "contracts/maintenance.md": previous + k["maintenance"]})
        done.append("B02_UPDATE_GOVERNANCE")
    if size.startswith("MODEL_CONTEXT_TOO_LARGE:"):
        return done, [f"B11: {size}. Pasar detalle de SKILL.md a archivos que se lean solo cuando hagan falta"]
    if size.startswith(("MODEL_CONTEXT_ABOVE_OWN_LIMIT:", "MODEL_CONTEXT_LIMIT_ABOVE_STANDARD:")):  # el texto cabe en el tope común
        binding = json.loads(path.read_text(encoding="utf-8"))
        binding["model_context"]["source_projection"]["max_chars"] = max_context()
        write(folder, {BINDING: dump(binding)})
        done.append("B11_TAMANO")
        gaps = [g for g in gaps if g != "B11_MODEL_CONTEXT_TRANSPORT"]
    if {"B03_RUNTIME_BINDING", "B04_RUNTIME_SCHEMA", "B05_CANONICAL_VALIDATOR", "B06_SEMANTIC_UTILITY_FLOOR", "B11_MODEL_CONTEXT_TRANSPORT"} & set(gaps) or not path.is_file():
        return done, ["NECESITA_DEFINICION: no declara qué entrega ni cómo se valida. Escribir su definición y generar el paquete con create"]
    binding = json.loads(path.read_text(encoding="utf-8"))
    schema = json.loads((folder / binding["runtime_schema"]["default"]).read_text(encoding="utf-8"))
    binding["governance"] = {**(binding.get("governance") or {}), **k["governance"]}
    if "B12_EXECUTION_PARTITION" in gaps:
        if isinstance(schema.get("properties"), dict):
            binding["execution_partition"] = partition(schema, {}, k["field_class_default"])
            done.append("B12_EXECUTION_PARTITION")
        else:
            pending.append("B12: el esquema principal no declara sus campos")
    if "B13_EXECUTION_BUDGET" in gaps:
        binding["execution_budget"] = k["execution_budget"]
        done.append("B13_EXECUTION_BUDGET")
    if {"B14_DYNAMIC_ADVERSARIAL_SUITE", "B15_TEXT_INTEGRITY_BATTERY"} & set(gaps):
        current, declared = binding["canonical_validator"], binding.get("adversarial_suite")
        install_shared(folder, current["path"])
        if isinstance(schema.get("properties"), dict) and "additionalProperties" not in schema:
            main = folder / binding["runtime_schema"]["default"]
            same = [f for f in main.parent.glob("*.json") if f.read_bytes() == main.read_bytes()]  # copias que deben seguir idénticas
            schema["additionalProperties"] = False  # un campo que el perfil no declara no es una salida válida
            write(folder, {f.relative_to(folder).as_posix(): dump(schema) for f in same})
            done.append("ESQUEMA_CERRADO")
        if not declared:
            ref, document = correct_example(folder, slug, schema, current)
            declared = suite(schema, ref, document, k["placeholder_phrases"]) if ref else None
        if declared:
            binding["adversarial_suite"] = declared
            common = (KIT / "runtime_output.py").read_text(encoding="utf-8")
            if (folder / current["path"]).read_text(encoding="utf-8") != common and current["path"] != COMMON:
                binding["wrapped_validator"] = {x: current[x] for x in ("path", "callable")}
                binding["canonical_validator"] = {**current, "path": COMMON, "callable": "validate"}
                write(folder, {COMMON: common})
            done.append("B14_B15_TEXTO_Y_CASOS_ADVERSOS")
        else:
            pending.append("B14/B15: ningún ejemplo del paquete es una salida correcta completa; agregar uno a examples/")
    if "B07_CI_PACK_VALIDATOR" in gaps:
        if binding.get("adversarial_suite"):
            write(folder, {"validators/validate_pack.py": (KIT / "validate_pack.py").read_text(encoding="utf-8")})
            done.append("B07_CI_PACK_VALIDATOR")
        else:
            pending.append("B07: depende del ejemplo correcto de B14/B15")
    write(folder, {BINDING: dump(binding)})
    if "B16_DIMENSION_ANSWERS" in gaps:
        install_dimension_answers(folder, slug)
        done.append("B16_DIMENSION_ANSWERS")
    manifest = folder / "manifest.json"
    if manifest.is_file():
        data = json.loads(manifest.read_text(encoding="utf-8"))
        if isinstance(data.get("required_files"), list) and COMMON not in data["required_files"] and (folder / COMMON).is_file():
            data["required_files"].append(COMMON)
            write(folder, {"manifest.json": dump(data)})
    return done, pending


def local_check(folder):
    script = folder / "validators/validate_pack.py"
    if not script.is_file():
        return None
    return subprocess.run([sys.executable, "-B", str(script)], capture_output=True, timeout=90).returncode == 0


def prepare(slug, out, registry, patches=()):
    source, target = ROOT / "profiles" / slug, out / "profiles" / slug
    if target.exists():
        shutil.rmtree(target)
    shutil.copytree(source, target, ignore=shutil.ignore_patterns("__pycache__"))
    code, origin = profile_code(source, slug, registry)
    before = measure(source, slug)
    row = {"slug": slug, "profile_code": code, "code_source": origin, "before": f"{before['score']}/{before['required']}", "gaps": failed(before)}
    rejected = []
    for change in patches:  # primero el cambio transversal, escrito contra main; luego la reparación
        applied = subprocess.run(["git", "apply", f"--include=profiles/{slug}/*", str(change.resolve())], cwd=out, capture_output=True, text=True)
        if applied.returncode:
            rejected.append(f"PATCH_NO_APLICA:{change.name}: " + applied.stderr.strip()[-200:])
    done, pending = repair(target, row["gaps"], slug, before["dimensions"].get("B11_MODEL_CONTEXT_TRANSPORT", {}).get("code", "")) if row["gaps"] else ([], [])
    pending += rejected
    after = measure(target, slug)
    changed = sorted(p.relative_to(target).as_posix() for p in target.rglob("*") if p.is_file()
                     and (not (source / p.relative_to(target)).is_file() or (source / p.relative_to(target)).read_bytes() != p.read_bytes()))
    if local_check(source) and local_check(target) is False:
        pending.append("REGRESION: el validador del perfil dejó de pasar con el candidato")
    if set(failed(after)) - set(row["gaps"]):
        pending.append("REGRESION: " + ",".join(sorted(set(failed(after)) - set(row["gaps"]))))
    if code is None:
        pending.append("SIN_CODIGO: no está en el registro ni declara su código")
    if not changed:
        shutil.rmtree(target)
    row.update(after=f"{after['score']}/{after['required']}", repaired=done, pending=pending, changed=changed)
    if not row["gaps"] and not changed:
        row["state"] = "AL_DIA"
    elif changed and not pending and not failed(after):
        row["state"] = "LISTO"
        row["candidate_dir"] = str(target)
    else:
        row["state"] = "NECESITA_DECISION"
    return row


def fleet(out, registry, only=None, patches=()):
    listed = ROOT / RETIRED
    retired = json.loads(listed.read_text(encoding="utf-8"))["profiles"] if listed.is_file() else {}
    slugs = sorted(p.name for p in (ROOT / "profiles").iterdir() if p.is_dir() and standard.PROFILE_SLUG_RE.fullmatch(p.name)
                   and p.name not in retired and (not only or p.name in only))
    with ThreadPoolExecutor(4) as pool:
        rows = list(pool.map(lambda s: prepare(s, out, registry, patches), slugs))
    present = {f"profiles/{s}" for s in [*slugs, *retired]}
    orphan = [r["codigo_activo"] for r in registry if re.sub(r"/SKILL\.md$", "", r.get("ruta_esperada") or "").rstrip("/") not in present] if not only else []
    return {"profiles": rows, "registered_without_files": orphan, "retired": sorted(retired),
            "summary": {s: sum(r["state"] == s for r in rows) for s in ("AL_DIA", "LISTO", "NECESITA_DECISION")}}


def apply(report, out, registry, parent, patches=()):
    """Un perfil bloqueado no detiene a los demás. Se retoma con el mismo --out."""
    results = []
    for row in report["profiles"]:
        if row["state"] != "LISTO" or row["code_source"] != "REGISTRO":
            continue
        state = out / f"{row['slug']}.state.json"
        for command in (["git", "fetch", "-q", "origin", "main"], ["git", "checkout", "-q", "--detach", "origin/main"]):
            subprocess.run(command, cwd=ROOT, check=True)
        if not state.exists():  # main pudo avanzar con el perfil anterior
            row = prepare(row["slug"], out, registry, patches)
            if row["state"] != "LISTO":
                results.append({"slug": row["slug"], "status": row["state"], "detail": row["pending"]})
                continue
        run = subprocess.run([sys.executable, str(ROOT / "scripts/lf_profile_update_run.py"), "--slug", row["slug"], "--target-code", row["profile_code"],
                              "--candidate-dir", str(out / "profiles" / row["slug"]), "--state", str(state), "--parent-execution", parent], cwd=ROOT, capture_output=True, text=True)
        results.append({"slug": row["slug"], "status": "ENVIADO" if run.returncode == 0 else "DETENIDO", "detail": (run.stdout or run.stderr).strip()[-1500:]})
    return results


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="command", required=True)
    c = sub.add_parser("create")
    c.add_argument("definition", type=Path)
    c.add_argument("--out", type=Path, required=True)
    f = sub.add_parser("fleet")
    f.add_argument("--out", type=Path, required=True)
    f.add_argument("--registry", type=Path, help="Filas JSON de: " + REGISTRY_SQL)
    f.add_argument("--only", nargs="+", metavar="SLUG")
    f.add_argument("--patch", type=Path, nargs="+", default=[], help="Cambio transversal en formato git diff; cada perfil recibe solo su parte")
    f.add_argument("--apply", action="store_true", help="Publicar los LISTO con código registrado por el Actualizador gobernado")
    f.add_argument("--parent-execution", help="Ejecución en curso de un perfil con autoridad para actualizar; sirve a todo el recorrido")
    b = sub.add_parser("birth")
    b.add_argument("--type", choices=birth_types(), default="perfil", help="Receta de kit/birth/ que se usa")
    b.add_argument("--rows", type=Path, help="Filas JSON de la consulta que muestra birth sin --rows")
    b.add_argument("--only", nargs="+", metavar="CODIGO", help="Mostrar solo estos activos")
    a = ap.parse_args(argv)
    if a.command == "birth":
        if not a.rows:
            print(birth_sql(recipe(a.type)))
            return 0
        report = birth_assets(a.type, json.loads(a.rows.read_text(encoding="utf-8")))
        print(dump([x for x in report if not a.only or x["code"] in a.only]))
        return 0
    if a.command == "create":
        result = create(json.loads(a.definition.read_text(encoding="utf-8")), a.out)
        print(dump(result), end="")
        return 0 if result["status"] == "PAQUETE_COMPLETO" else 1
    if a.apply and not (a.registry and a.parent_execution):
        ap.error("--apply necesita --registry y --parent-execution")
    registry = json.loads(a.registry.read_text(encoding="utf-8")) if a.registry else []
    a.out.mkdir(parents=True, exist_ok=True)
    report = fleet(a.out, registry, a.only, a.patch)
    if a.apply:
        report["applied"] = apply(report, a.out, registry, a.parent_execution, a.patch)
    print(dump(report), end="")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
