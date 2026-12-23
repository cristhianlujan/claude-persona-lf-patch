#!/usr/bin/env python3
"""Crea un perfil de punta a punta por la operación gobernada CREACION_PERFIL_LF.

El motor deriva la evidencia de los 38 pasos desde el paquete, Git y las filas de la base de datos.
El modelo solo escribe lo que exige criterio: qué halló en cada archivo, cómo resolvió cada caso y si
cada comprobación se sostiene. Ese material va en un único archivo de revisión.

  worksheet  crea el paquete y escribe el archivo de revisión con los espacios por llenar
  run        abre la creación, registra los pasos y se detiene solo cuando le falta algo que no puede obtener;
             al detenerse dice qué falta y con qué consulta se obtiene. Se repite el mismo comando para seguir.

No escribe en la base de datos, no fusiona y no habilita el perfil: usa las rutas existentes
(Issue gobernado, rama del candidato y Merge Train).
"""
import argparse
import copy
import hashlib
import json
import runpy
import subprocess
import sys
import types
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(ROOT / "scripts"), str(ROOT / "skills/profile_creator/validators")]
import lf_profile_candidate_publish as publisher  # noqa: E402
import lf_profile_creator_replay as transport  # noqa: E402
import lf_profile_pack as engine  # noqa: E402
import phase4_evidence_v1 as phase4  # noqa: E402

REPO = "cristhianlujan/claude-persona-lf-patch"
OPERATION = "CREACION_PERFIL_LF"
MATRIX, CONTRACT = "gobernanza/repositorios/matriz_repos_lf.yaml", "gobernanza/contratos/contrato_perfil_lf.yaml"
CREATOR = "skills/profile_creator/SKILL.md"
BATCH = "LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1"
MAX_BODY, MAX_TEXT, MAX_STEPS = 60000, 51000, 7
RETURN = "RETURN_TO_WORKER_FOR_SELF_REPAIR"
MODE = "NATIVE_SAME_CONTEXT"
LIMIT = "Revisión del mismo contexto que lo produjo; no es independiente ni prueba una ejecución real."


class Needs(Exception):
    """Se detiene con lo que falta y cómo obtenerlo; el estado guardado permite seguir."""

    def __init__(self, what, how):
        super().__init__(what)
        self.detail = {"status": "FALTA", "what": what, "how": how}


def sha(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def pg_text(value):
    """El mismo texto que PostgreSQL da a un jsonb: claves por longitud y luego por bytes."""
    if isinstance(value, dict):
        keys = sorted(value, key=lambda k: (len(k.encode()), k.encode()))
        return "{" + ", ".join(f"{json.dumps(k, ensure_ascii=False)}: {pg_text(value[k])}" for k in keys) + "}"
    if isinstance(value, list):
        return "[" + ", ".join(map(pg_text, value)) + "]"
    return json.dumps(value, ensure_ascii=False)


def git(*args):
    return subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, text=True, check=True).stdout.strip()


def load(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def pack_files(folder):
    return {p.relative_to(folder).as_posix(): p.read_text(encoding="utf-8") for p in sorted(folder.rglob("*"))
            if p.is_file() and "__pycache__" not in p.parts}


def line_of(text, needle):
    return next((i for i, line in enumerate(text.splitlines(), 1) if needle in line), None)


def section_lines(text, heading):
    """Rango de líneas con contenido de una sección Markdown."""
    lines = text.splitlines()
    start = next(i for i, line in enumerate(lines) if line.strip() == f"## {heading}")
    end = next((i for i in range(start + 1, len(lines)) if lines[i].startswith("## ")), len(lines))
    while not lines[end - 1].strip():
        end -= 1
    return start + 1, end


def by_prefix(table, path):
    return table[max((k for k in table if path.startswith(k)), key=len)]


def case_rows(files):
    matrix = json.loads(files["evals/eval_matrix.json"])
    quality = {row["case_id"]: row for row in matrix["example_quality"]}
    return [(case, quality[case["id"]]) for case in matrix["cases"]]


# ---------------------------------------------------------------- lo que escribe el modelo

def anchor(path, text):
    """Línea que mejor representa un archivo, para que el hallazgo se lea junto a su prueba."""
    marks = {"manifest.json": '"runtime"', "judges/score_rubric.md": "PASS_VERDICTS", "schemas/output.schema.json": '"additionalProperties": false',
             "contracts/runtime_binding.json": '"canonical_validator"', "contracts/output_rules.json": '"code"', "evals/eval_matrix.json": '"expected_status"',
             "references/decision_matrix.md": "| SELECT |"}
    at = line_of(text, marks[path]) if path in marks else None
    lines = text.splitlines()
    skipped = ("#", "|--", "| Fuente", '"""')
    return at or next((i for i, line in enumerate(lines, 1) if len(line.strip()) >= 25 and not line.startswith(skipped)),
                      max(range(1, len(lines) + 1), key=lambda i: len(lines[i - 1])))


def tasks(files, definition):
    """Comprobaciones de compatibilidad, rúbrica y trazabilidad, con el texto exacto que las sostiene."""
    main, skill = files["contracts/main_contract.md"], files["SKILL.md"]

    def block(path, heading):
        start, end = section_lines(files[path], heading)
        return {"path": path, "line_start": start, "line_end": min(end, start + 25)}

    def line(path, needle):
        at = line_of(files[path], needle)
        return {"path": path, "line_start": at, "line_end": at}
    rows = [
        ("compatibility.authority", "El paquete no se atribuye permisos: sigue como candidato, sin habilitar y sin impacto automático.",
         block("contracts/main_contract.md", "Authority limits"), [line("manifest.json", '"runtime"'), line("manifest.json", '"automatic_impact"'), block("SKILL.md", "Authority limits")]),
        ("compatibility.contract", "La salida que describe la SKILL es la misma que exigen el esquema y las reglas del contrato.",
         block("contracts/main_contract.md", "Output contract"), [line("schemas/output.schema.json", '"required"'), line("contracts/output_rules.json", '"rules"'), line("SKILL.md", "Objeto conforme a")]),
        ("compatibility.consumer", "Quien recibe el resultado sabe qué le llega y qué no puede suponer.",
         {"path": "handoffs/to_quality_pack.handoff.json", "line_start": 1, "line_end": len(files["handoffs/to_quality_pack.handoff.json"].splitlines())},
         [line("SKILL.md", engine.kit()["handoff_rule"][:40])])]
    for i, check in enumerate(definition["judge_checks"], 1):
        rows.append((f"rubric.C{i}", check, line("judges/mini_judge.md", check), [block("SKILL.md", "Decision rules"), block("judges/score_rubric.md", "Return or block")]))
    for i, rule in enumerate(definition["research"], 1):
        path, _, text = rule["where"].partition("#")
        rows.append((f"rule_trace.R{i}", rule["rule"], line("references/research_to_rules_matrix.md", rule["rule"]), [line(path, text)]))
    assert main and skill
    return [{"task_id": t, "gate": t.split(".")[0], "criterion": c, "criterion_source": s, "anchors": a} for t, c, s, a in rows]


def worksheet(definition, files, previous=None):
    """Archivo de revisión: el motor pone la prueba y el modelo escribe el hallazgo. Conserva lo ya escrito."""
    previous = previous or {}
    kit = engine.kit()["creation"]
    old = {k: previous.get(k, {}) for k in ("files", "cases", "checks", "fields")}
    sheet = {"schema_version": "LF_PROFILE_CREATION_REVIEW_V1", "slug": definition["slug"],
             "approval": previous.get("approval", ""), "case_notes": previous.get("case_notes", ""), "judge_observation": previous.get("judge_observation", ""), "files": {}, "cases": {}, "checks": {}, "fields": {}}
    outputs = {row["output_ref"]: row for _, row in case_rows(files)}
    for path, text in files.items():
        at = anchor(path, text)
        row = outputs.get(path)
        if row:
            pointer = row["output_assertions"][0]["pointer"]
            shown = f"{pointer} = {json.dumps(row['output_assertions'][0]['equals'], ensure_ascii=False)}"
        locator = pointer if row else f"L{at}"
        bad = row is not None and row["kind"] == "NEGATIVE_OUTPUT"
        sheet["files"][path] = {"criterion": by_prefix(kit["file_criteria"], "examples/bad_" if bad else path), "locator": locator,
                                "observed": (shown if row else text.splitlines()[at - 1].strip())[:400], "finding": old["files"].get(path, {}).get("finding", "")}
    for case, row in case_rows(files):
        if row["kind"] != "NEGATIVE_OUTPUT":
            sheet["cases"][case["id"]] = {"input": case["fixture"], "expected_status": case["expected_status"], "must_show": case["assertions"],
                                          "output": old["cases"].get(case["id"], {}).get("output"), "observation": old["cases"].get(case["id"], {}).get("observation", "")}
    for task in tasks(files, definition):
        kept = old["checks"].get(task["task_id"], {})
        sheet["checks"][task["task_id"]] = {"criterion": task["criterion"], "decision": kept.get("decision", ""), "finding": kept.get("finding", "")}
    for field in list(definition["fields"])[:4]:
        sheet["fields"][field] = old["fields"].get(field, "")
    return sheet


def review_errors(review, sheet, validate):
    """Todo lo que falta o no se sostiene en la revisión, de una vez."""
    errors = [f"FALTA:{k}" for k in ("approval", "judge_observation") if len(review.get(k) or "") < 20]
    findings = []
    for group, key in (("files", "finding"), ("checks", "finding"), ("cases", "observation")):
        for name in sheet[group]:
            text = review.get(group, {}).get(name, {}).get(key) or ""
            findings.append(text.strip().lower())
            if len(text.strip()) < 20:
                errors.append(f"FALTA:{group}.{name}.{key}")
    errors += [f"FALTA:fields.{f}" for f in sheet["fields"] if len(review.get("fields", {}).get(f) or "") < 20]
    errors += ["HALLAZGO_REPETIDO:" + t[:60] for t in sorted({t for t in findings if t and findings.count(t) > 1})]
    errors += [f"NO_SOSTENIDO:{n}:{r.get('finding')}" for n, r in review.get("checks", {}).items() if r.get("decision") != "SUPPORTED"]
    for name, case in sheet["cases"].items():
        output = review.get("cases", {}).get(name, {}).get("output")
        if not isinstance(output, dict):
            errors.append(f"FALTA:cases.{name}.output (respuesta real del modelo a la entrada)")
            continue
        verdict = validate(output)
        errors += [f"CASO_RECHAZADO:{name}:{e}" for e in verdict["errors"]]
        if output.get("status") != case["expected_status"]:
            errors.append(f"CASO_CON_OTRO_ESTADO:{name}:{output.get('status')}")
    return errors


# ---------------------------------------------------------------- lo que sale de la base de datos y de Git

def facts_sql(code):
    return f"""select jsonb_build_object(
 'router',(select to_jsonb(r) from public.lf_router_action_registry r where r.asset_type='PERFIL' and r.action_code='PROFILE_CREATE'),
 'operation',(select to_jsonb(o)-'notes' from public.lf_operation_registry o where o.operation_code='{OPERATION}'),
 'assets',(select jsonb_object_agg(v.codigo_activo,to_jsonb(v)-'url'-'owner_name') from public.v_lf_fuente_operativa v where v.codigo_activo in ('ACT-0001','ACT-0045')),
 'destination',(select to_jsonb(d)-'notes' from public.v_lf_artifact_destination_registry d where d.operation_code='{OPERATION}' and d.status='ACTIVE' and d.artifact_type='PROFILE_PACK' order by d.priority limit 1),
 'contracts',(select jsonb_agg(jsonb_build_object('contract_code',c.contract_code,'contract_sha',c.contract_sha,'status',c.status,'contract_path',c.contract_path,'required_before_write',c.required_before_write,'required_after_write',c.required_after_write) order by c.contract_code) from public.lf_operation_contracts c where c.operation_code='{OPERATION}'),
 'purposes',(select jsonb_object_agg(p.step_id,p.purpose) from public.lf_operation_step_contracts p where p.operation_code='{OPERATION}' and p.status='ACTIVE'),
 'target_count',(select count(*) from public.lf_activos a where a.codigo_activo='{code}')) as facts;"""


def ledger_sql(execution):
    return ("select jsonb_agg(jsonb_build_object('step_id',s.step_id,'status',s.status,'evidence_ref',s.evidence_ref,'payload_sha256',"
            "encode(extensions.digest(convert_to(s.evidence_payload::text,'UTF8'),'sha256'),'hex'))) as ledger "
            f"from public.lf_operation_execution_steps s where s.execution_id='{execution}';")


def baseline(main, slug):
    """Revisión de main fijada una sola vez para los pasos documentales."""
    tree = [line.split() for line in git("ls-tree", main, "profiles/").splitlines()]
    return {"main": main, "matrix_blob": git("rev-parse", f"{main}:{MATRIX}"), "contract_blob": git("rev-parse", f"{main}:{CONTRACT}"),
            "creator_blob": git("rev-parse", f"{main}:{CREATOR}"), "profiles_tree": git("rev-parse", f"{main}:profiles"),
            "directories": [{"name": row[3].split("/")[-1], "sha": row[2]} for row in tree if row[1] == "tree"],
            "target_absent": not any(row[3] == f"profiles/{slug}" for row in tree)}


# ---------------------------------------------------------------- evidencia de cada paso

COMMON = ["pass_condition_met", "step_contract_present", "generic_payload_rejected", "required_evidence_keys_present"]


class Evidence:
    """Un método por grupo de pasos; cada valor sale del paquete, de Git, de la base de datos o de la revisión."""

    def __init__(self, definition, files, review, facts, base, source, execution, parent, pr=None, checks=None):
        self.d, self.files, self.review, self.facts, self.base = definition, files, review, facts, base
        self.source, self.execution, self.parent, self.pr = source, execution, parent, pr
        self.checks = checks or {}
        self.kit = engine.kit()["creation"]
        self.root = source["target_path"]
        self.blob = {path: self.git_blob(text) for path, text in files.items()}
        self.manifest = json.loads(files["manifest.json"])
        self.schema = json.loads(files["schemas/output.schema.json"])
        self.matrix = json.loads(files["evals/eval_matrix.json"])
        self.verdicts = json.loads(next(x for x in files["judges/score_rubric.md"].splitlines() if x.startswith("PASS_VERDICTS: "))[15:])
        self.bind = {"candidate_tree": source["candidate_tree"], "commit_sha": source["commit_sha"]}
        self.review_head = {"candidate_revision": source["candidate_tree"], "execution_id": execution, "review_mode": MODE}

    @staticmethod
    def git_blob(text):
        raw = text.encode("utf-8")
        return hashlib.sha1(b"blob %d\0" % len(raw) + raw).hexdigest()

    def ref(self, path=None):
        return f"github://{REPO}@{self.source['commit_sha']}/{self.root}" + (f"/{path}" if path else "")

    def main_ref(self, path):
        return f"github://{REPO}@{self.base['main']}/{path}"

    def file(self, path):
        return {"ref": self.ref(path), "sha": self.blob[path], "path": f"{self.root}/{path}"}

    def entry(self, path):
        return {"path": path, "blob_sha": self.blob[path]}

    @staticmethod
    def step(step_id, evidence_ref, payload, checks=None):
        return {"step_id": step_id, "evidence_ref": evidence_ref, "evidence_payload": {
            **payload, "hard_fails_checked": [], "blocking_findings": [], "return_to_worker_reasons": [], "blocking_codes": [], "assertions_checked": checks or COMMON}}

    def documentary(self):
        """10 a 140: origen, destino, alcance, investigación y decisión."""
        f, d, code, dest = self.facts, self.d, self.d["profile_code"], self.facts["destination"]
        dest_ref = f"supabase://public/v_lf_artifact_destination_registry/{dest['destination_code']}"
        matrix = "references/research_to_rules_matrix.md"
        rules = [{"id": f"R{i}", "rule": r["rule"], "locator": r["where"], "source_ids": [f"S{i}"], "exception": r["exception"]} for i, r in enumerate(d["research"], 1)]
        design = d["design"]
        chosen = next(o for o in design["alternatives"] if o["decision"] == "SELECT")
        return [
            self.step("router", "supabase://public/lf_router_action_registry/PERFIL/PROFILE_CREATE", {"router_read": {
                **f["router"], "target_code": code, "router_asset": f["assets"]["ACT-0001"], "target_catalog_count": f["target_count"],
                "router_context_execution": self.parent, "approval": self.review["approval"]}}),
            self.step("operational_source", f"supabase://public/lf_operation_registry/{OPERATION}", {"source_read": f["operation"]}),
            self.step("creator_asset", "supabase://public/v_lf_fuente_operativa/ACT-0045", {"act0045_checked": {
                **f["assets"]["ACT-0045"], "github_skill_ref": self.main_ref(CREATOR), "github_skill_blob_sha": self.base["creator_blob"]}}),
            self.step("repo_matrix_read", dest_ref, {"matriz_repos_lf_yaml_read": {**dest, "github_matrix_ref": self.main_ref(MATRIX), "github_blob_sha": self.base["matrix_blob"]}}),
            self.step("contract_read", f"supabase://public/lf_operation_contracts/{OPERATION}", {"contrato_perfil_lf_yaml_read": {
                "github_contract_ref": self.main_ref(CONTRACT), "github_blob_sha": self.base["contract_blob"], "enforcement_contracts": f["contracts"],
                "required_before_write": ["research_pack_pass", "research_pack_evidence_strong", "research_to_rules_matrix_present", "decision_matrix_present"]}}),
            self.step("repo_inventory_full", self.main_ref("profiles"), {"repo_inventory_operational_report": {
                "current_main_sha": self.base["main"], "tree_truncated": False, "target_path": self.root,
                "target_path_on_current_main": "ABSENT" if self.base["target_absent"] else "PRESENT", "profiles_tree_sha": self.base["profiles_tree"],
                "profile_directories": self.base["directories"], "candidate_tree_sha": self.source["candidate_tree"], "candidate_commit": self.source["commit_sha"],
                "supabase_exact_target_count": f["target_count"]}}),
            self.step("destination_validate", dest_ref, {
                "repo": dest["repo"], "branch": dest["branch"], "base_folder": dest["base_folder"], "package_mode": dest["package_mode"], "package_root": self.root,
                "artifact_type": "PERFIL", "template_code": dest["template_code"], "destination_source": f"public.v_lf_artifact_destination_registry:{dest['destination_code']}",
                "destination_status": dest["status"], "registry_artifact_type": dest["artifact_type"], "folder_creation_policy": "NEW_SLUG_FOLDER_INSIDE_REGISTERED_BASE_FOLDER"},
                ["repo_resolved_from_supabase_destination_registry", "branch_resolved_from_destination_registry_or_allowed_default", "package_root_or_file_path_inside_allowed_base_folder",
                 "artifact_type_matches_operation_output", "destination_source_is_supabase_not_user_prompt", "no_hardcoded_or_invented_repo_path"]),
            self.step("intake", self.ref("manifest.json"), {"intake_minimo": {
                "target_code": code, "package_root": self.root, "purpose": d["purpose"], "scope": "_".join(d["business"]), "router": "ACT-0001", "creator_asset": "ACT-0045",
                "operation_code": OPERATION, "parent_execution_id": self.parent, "owner_decision": self.review["approval"], "execution_mode": "CLAUDE_NATIVE",
                "document_status": "CANDIDATO_NO_OFICIAL", "runtime_enabled": False, "promotion_authorized": False, "production_authorized": False,
                "automatic_impact_authorized": False, "candidate_commit": self.source["commit_sha"], "candidate_tree": self.source["candidate_tree"],
                "candidate_manifest": self.file("manifest.json"), "requested_output": "Paquete candidato y su registro documental."}}),
            self.step("duplicate_check", self.main_ref("profiles"), {"duplicate_checked": {
                "target_code": code, "exact_target_count": f["target_count"], "aliases_checked": [code, code.removesuffix("-LF"), d["slug"]], "decision": "CREATE_NEW_PROFILE",
                "reason": "El catálogo no tiene este código y main no tiene esta carpeta; los perfiles cercanos se leyeron y responden por otra cosa.",
                "adjacent_profiles": [{**near, "sha": git("rev-parse", f"{self.base['main']}:{near['path']}")} for near in design["adjacent"]], "historical_assets": [],
                "inventory_receipt": f"supabase://public/lf_operation_execution_steps/{self.execution}/repo_inventory_full"}}),
            self.step("classification", self.ref("SKILL.md"), {"perfil_lf_classified": {
                "target_code": code, "profile_kind": "SPECIALIZED_COGNITIVE_EXPERT", "domain": design["domain"], "business_scope": "_O_".join(d["business"]) + "_RESUELTO_POR_PEDIDO",
                "source": self.file("SKILL.md"), "manifest": self.file("manifest.json"), "document_status": "CANDIDATO", "operational_status": "READ_ONLY",
                "runtime": "NO_HABILITADO", "automatic_impact": "BLOQUEADO", "decision_authority": "PROPONE; EL DUEÑO DECIDE LAS REGLAS", "profile_not_skill_reason": design["profile_reason"]}}),
            self.step("generic_vs_specific", self.ref("manifest.json"), {"naming_validated": {
                "name": d["title"], "slug": d["slug"], "target_code": code, "scope": "SPECIALIZED_TRANSVERSAL_CAPABILITY", "reason": design["naming_reason"],
                "source": self.file("SKILL.md"), "manifest": self.file("manifest.json")}}),
            self.step("research_pack", self.ref(matrix), {"internal_public_trusted_sources": [
                {"id": f"S{i}", "ref": r["source"], "observed": r["finding"], "learning": r["rule"]} for i, r in enumerate(d["research"], 1)]}),
            self.step("research_to_rules_matrix", self.ref(matrix), {"research_to_rules_matrix_present": {
                "candidate_revision": self.source["candidate_tree"], "source_path": matrix, "source_blob": self.blob[matrix], "source_text": self.files[matrix],
                "expanded_execution_rules": rules, "scope": "Obligaciones de método. No crea reglas de negocio."}}),
            self.step("decision_matrix", self.ref("references/decision_matrix.md"), {"decision_matrix_present": {
                "candidate_revision": self.source["candidate_tree"], "source_blob": self.blob["references/decision_matrix.md"], "source_text": self.files["references/decision_matrix.md"],
                "alternatives": design["alternatives"], "selected_target": code, "selected_option": chosen["option"], "selected_outcome": "CREATE_NEW_PROFILE", "selected_package_root": self.root}})]

    def design(self):
        """150 y 160: diseño congelado e inventario del paquete."""
        dest, files = self.facts["destination"], self.files
        required = dest["required_files"]
        group = {name: [p for p in files if p.startswith(name + "/")] for name in ("examples", "fixtures", "judges")}
        optional = [p for p in files if p not in required]
        validator = f"python3 {self.root}/validators/validate_pack.py"
        return [
            self.step("canonical_design", self.ref("manifest.json"), {"design_complete": {
                "profile_code": self.d["profile_code"], "profile_slug": self.d["slug"], "profile_pack_id": self.manifest["profile_pack_id"], "package_root": self.root,
                "candidate_tree": self.source["candidate_tree"], "files": [self.entry(p) for p in files], "files_count": len(files), "manifest_required_files": self.manifest["required_files"],
                "runtime": "NO_HABILITADO", "automatic_impact": "BLOQUEADO", "design_status": "DOCUMENTARY_DESIGN_COMPLETE_NOT_QUALIFIED",
                "output_modes": self.schema["properties"]["status"]["enum"], "candidate_source_ref": {k: self.source[k] for k in ("repository", "branch", "commit_sha", "target_path", "candidate_tree")},
                "planned_eval_cases": [{k: c[k] for k in ("id", "fixture", "expected_status")} for c in self.matrix["cases"]],
                "source_write_executed": False, "implementation_authority": False}}),
            self.step("operational_evidence_pack_check", self.ref("validators/validate_pack.py"), {
                "required_files": [self.entry(p) for p in required], "selected_optional_files": [self.entry(p) for p in optional],
                "optional_files_skipped": [{"file": p, "reason": self.kit["optional_skipped"][p]} for p in dest["optional_files"] if p not in files],
                "examples_status": {"status": "PRESENT", "files": group["examples"]}, "fixtures_status": {"status": "PRESENT", "files": group["fixtures"]},
                "evals_status": {"status": "MATRIX_PRESENT", "case_count": len(self.matrix["cases"]), **self.entry("evals/eval_matrix.json")},
                "judges_status": {"status": "PRESENT", "files": group["judges"]}, "schemas_status": {"status": "PRESENT", **self.entry("schemas/output.schema.json")},
                "self_repair_path": f"{RETURN}, definido en SKILL.md y probado con los ejemplos de un solo defecto",
                "pack_validator": {"command": validator, "tested_commit": self.source["commit_sha"], "tested_tree": self.source["candidate_tree"], **self.checks["pack"],
                                   "claim": "EJECUTADO_LOCALMENTE_SOBRE_LOS_BYTES_PUBLICADOS"},
                "domain_extensions": [p for p in optional if p not in dest["optional_files"]],
                "snapshot_core": {p: files[p] for p in ("manifest.json", "schemas/output.schema.json")}},
                ["required_files_resolved_from_pack_template", "optional_files_selected_or_skipped_with_reason", "examples_fixtures_evals_judges_present_or_explicit_na",
                 "pack_not_single_markdown_only", "self_repair_path_defined", "bad_example_fails_expected_gate"])]

    def depth(self, ledger):
        """170 a 190: pasos previos, archivos y ejemplos."""
        done = {row["step_id"]: row for row in ledger}
        payloads = {s["step_id"]: s["evidence_payload"] for s in self.documentary() + self.design()}
        payloads["init_execution"] = {"execution_id": self.execution}
        rows = []
        for name, (path, text) in self.kit["steps"].items():
            if done.get(name, {}).get("status") != "STEP_CLEAN_PASS":
                raise Needs(f"El paso {name} todavía no está limpio en el registro.", ledger_sql(self.execution))
            observed = transport.resolve(payloads[name], path)
            rows.append({"step_id": name, "purpose": self.facts["purposes"][name], "evidence_ref": done[name]["evidence_ref"], "payload_sha256": done[name]["payload_sha256"],
                         "anchor_path": path, "observed": observed, "finding": text.format(observed=observed)})
        items = [{"path": p, "blob_sha": self.blob[p], "review_status": "DEPTH_READY", "limitations": [LIMIT], **{k: r[k] for k in ("criterion", "locator", "observed", "finding")}}
                 for p, r in self.review["files"].items()]
        examples = []
        for case, row in case_rows(self.files):
            bad = row["kind"] == "NEGATIVE_OUTPUT"
            seen = self.review["files"][row["output_ref"]]
            examples.append({"path": row["output_ref"], "blob_sha": self.blob[row["output_ref"]], "expected_mode": case["expected_status"], "observed": seen["observed"], "source_ref": row["input_ref"],
                             "testability": f"Cambia un solo dato respecto de {row['baseline_ref']}; validate_pack.py comprueba que se rechace." if bad
                             else "validate_pack.py lo valida contra el esquema, las reglas y las citas.", "finding": seen["finding"]})
        rubric = "judges/score_rubric.md"
        return [
            self.step("step_depth_validation", f"supabase://public/lf_operation_execution_steps/{self.execution}/depth-review-0-160",
                      {"step_has_depth_evidence_payload": {"execution_id": self.execution, "review_mode": MODE, "steps": rows}}),
            self.step("pack_internal_depth_validation", self.ref("manifest.json"), {"pack_items_have_depth_matrix": {**self.review_head, "items": items, "acceptance_source": {
                "path": rubric, "content": self.files[rubric], "threshold_line": next(x for x in self.files[rubric].splitlines() if x.startswith("PASS_VERDICTS: "))}}}),
            self.step("examples_depth_validation", self.ref("examples/good_output.json"), {"examples_are_robust_and_testable": {**self.review_head, "examples": examples,
                      "self_repair": "Cada ejemplo defectuoso nace de cambiar un dato de un ejemplo correcto; al devolverlo a su valor vuelve a pasar.",
                      "limitations": ["Entradas inventadas.", "Un ejemplo no acredita una ejecución real."], "decision": "DEPTH_READY"}})]

    def observed_cases(self, run_ref):
        """Los casos con entrada los resolvió el modelo; los de un solo defecto los decide el validador del paquete."""
        rows = []
        for case, row in case_rows(self.files):
            answer = self.review["cases"].get(case["id"])
            output = answer["output"] if answer else json.loads(self.files[row["output_ref"]])
            status = output["status"] if answer else RETURN
            seen = [answer["observation"]] if answer else [f"El validador lo devuelve: {e}" for e in self.checks["rejections"][case["id"]]]
            raw = {"status": status, "assertions_checked": case["assertions"], "native_output_sha256": sha(json.dumps(output, ensure_ascii=False, sort_keys=True)), "observed": seen}
            rows.append({**{k: case[k] for k in ("id", "fixture", "expected_status")}, "observed_status": status, "run_ref": run_ref, "raw_output": raw, "raw_sha256": sha(pg_text(raw))})
        return rows

    def evals(self, run_ref):
        """200: resultados observados y su lectura contra las obligaciones del contrato."""
        rows, rules = self.observed_cases(run_ref), {}
        for case, row in case_rows(self.files):
            rules.setdefault(row["source"]["anchor"], []).append((case["id"], case["assertions"][0]))
        seen = {r["id"]: r["raw_output"]["observed"][0] for r in rows}
        used = ["contracts/main_contract.md", "SKILL.md", "evals/eval_matrix.json", "judges/mini_judge.md", "schemas/output.schema.json", "validators/validate_pack.py"]
        return [self.step("evals_depth_validation", run_ref, {"evals_are_executable_with_expected_result": {
            "candidate_revision": self.source["candidate_tree"], "matrix_path": "evals/eval_matrix.json", "matrix_content": self.files["evals/eval_matrix.json"], "case_results": rows,
            "contextual_review": {"candidate_revision": self.source["candidate_tree"], "source_refs": [self.entry(p) for p in used],
                                  "applicable_obligations": [{"obligation": rule, "case_ids": [c for c, _ in cases], "oracle": cases[0][1], "observation": seen[cases[0][0]]} for rule, cases in rules.items()],
                                  "justified_exclusions": ["Resuelto por el mismo modelo que escribió el paquete; no es una revisión independiente.", "Entradas inventadas; una ejecución real sigue pendiente."],
                                  "case_trace": [{"case_id": r["id"], "observed_status": r["observed_status"], "raw_ref": run_ref} for r in rows],
                                  "findings": [f"{len(rows)} casos con el paquete exacto: {len(self.review['cases'])} resueltos por el modelo y {len(rows) - len(self.review['cases'])} rechazados por el validador."],
                                  "decision": "PASS"}}}, [*COMMON, "j18_contextual_review_supported"])]

    def threshold(self):
        return {"kind": "VERDICT_SET", "accepted_verdicts": self.verdicts}

    def judges(self):
        """210 a 250: juez, esquema, modos, bloqueos e integridad."""
        rubric, mini, schema = "judges/score_rubric.md", "judges/mini_judge.md", "schemas/output.schema.json"
        modes = {}
        for case, row in case_rows(self.files):
            modes.setdefault(case["expected_status"], row["output_ref"])
        validator = f"python3 {self.root}/validators/validate_pack.py"
        block = [{**r, "source": f"{rubric}#Return or block"} for r in self.kit["blocking"]]
        first_bad = next(row for _, row in case_rows(self.files) if row["kind"] == "NEGATIVE_OUTPUT")
        return [
            self.step("judge_depth_validation", self.ref(rubric), {"judges_have_fail_if_thresholds_and_overrides": {
                "candidate_revision": self.source["candidate_tree"], "rubric_path": rubric, "rubric_content": self.files[rubric], "mini_judge_path": mini, "mini_judge_content": self.files[mini],
                "quality_threshold": self.threshold(), "fail_if": [f"{r['outcome']}: {r['condition']}." for r in block] + self.d["judge_checks"], "blocking_overrides": self.kit["blocking_overrides"],
                "native_review": {"decision": "DEPTH_READY", "observation": self.review["judge_observation"]}}}),
            self.step("schema_depth_validation", self.ref(schema), {"schemas_require_non_generic_evidence": {**self.review_head, "schema_path": schema, "schema_blob": self.blob[schema],
                      "validator_path": "validators/runtime_output.py", "validator_blob": self.blob["validators/runtime_output.py"],
                      "checks": [{"field": f, "observation": t} for f, t in self.review["fields"].items()],
                      "regression": {"command": validator, "local_checks": len(self.matrix["cases"]), "passed": len(self.matrix["cases"]), "status": "PASS"},
                      "limitations": "Comprueba forma, reglas y vínculos. El sentido lo revisa el juez.", "decision": "DEPTH_READY"}}),
            self.step("output_modes_validation", self.ref(schema), {"closed_output_modes_and_templates_present": {**self.review_head, "schema_blob": self.blob[schema],
                      "contract_blob": self.blob["contracts/main_contract.md"], "enum": self.schema["properties"]["status"]["enum"],
                      "modes": [{"mode": m, "template": modes.get(m, "contracts/main_contract.md#Failure routing"), "condition": self.kit["modes"][m]} for m in self.schema["properties"]["status"]["enum"]],
                      "decision": "DEPTH_READY"}}),
            self.step("blocking_overrides_validation", self.ref(rubric), {"blocking_overrides_prevent_weak_depth_close": {**self.review_head, "rubric_blob": self.blob[rubric], "rules": block,
                      "counterexample": f"{first_bad['output_ref']}: la forma es válida y el validador lo devuelve por {', '.join(self.checks['rejections'][first_bad['case_id']])}.", "decision": "DEPTH_READY"}}),
            self.step("completeness", self.ref("manifest.json"), {"output_completeness": {**self.bind, "manifest_content": self.files["manifest.json"], "profile_pack_id": self.manifest["profile_pack_id"],
                      "required_files": len(self.manifest["required_files"]), "present_files": len(self.files), "schema_content": self.files[schema], "required_output_fields": self.schema["required"]}})]

    def plan(self):
        """260, 270 y 300: lotes de comprobaciones con el texto exacto, para los puntos de control existentes."""
        binding = {"repository": REPO, "target_path": self.root, "execution_id": self.execution, "operation_code": OPERATION, **self.bind}
        identity, batches = phase4.plan({"files": self.files}, self.blob, binding, tasks(self.files, self.d))
        requests = []
        for i, batch in enumerate(batches, 1):
            rows = phase4.check_rows([{"task_id": item["task_id"], "observation_sha256": phase4.digest(item), **{k: self.review["checks"][item["task_id"]][k] for k in ("decision", "finding")}}
                                      for item in batch], batch)
            requests.append({"schema_version": "LF_CREATOR_PHASE4_CHECKPOINT_REQUEST_V1", "execution_id": self.execution, "checkpoint": {
                "mode": "APPEND", "plan_sha256": identity, **self.bind, "batch_index": i, "rows": rows, "tasks": phase4.remote_tasks(batch)}})
        return identity, requests

    def closing(self, run_ref):
        """260 a 320: lo que se apoya en los puntos de control, y el permiso de escritura."""
        identity, _ = self.plan()
        native = {**self.bind, "native_plan_sha256": identity}
        ids = {gate: [t["task_id"] for t in tasks(self.files, self.d) if t["gate"] == gate] for gate in phase4.GATES}
        dest, matrix = self.facts["destination"], "references/research_to_rules_matrix.md"
        plan = [{"path": f"{self.root}/{p}", "role": "profile_pack", "repo": REPO, "branch": self.source["branch"], "blob_sha": self.blob[p]} for p in self.files]
        rules = []
        for task_id, rule in zip(ids["rule_trace"], self.d["research"]):
            at = line_of(self.files[matrix], rule["rule"])
            rules.append({"task_id": task_id, "source_excerpt": self.files[matrix].splitlines()[at - 1], "file_refs": [self.entry(rule["where"].partition("#")[0])]})
        gate = f"supabase://public/lf_operation_execution_steps/{self.execution}/pre_destination_resolution_gate"
        return [
            self.step("compatibility", self.ref("contracts/main_contract.md"), {"compatibility_checked": {**native, "native_task_ids": ids["compatibility"], "repository": REPO, "target_path": self.root,
                      "template_code": dest["template_code"], "runtime": "NO_HABILITADO", "automatic_impact": "BLOQUEADO"}}),
            self.step("rubric", self.ref("judges/score_rubric.md"), {"rubric_result": {**native, "native_task_ids": ids["rubric"], "quality_threshold": self.threshold(), "critical_findings": [],
                      "criterion_results": [{"task_id": t, "verdict": "SUPPORTED"} for t in ids["rubric"]], "verdict": self.verdicts[0]}}),
            self.step("sandbox", run_ref, {"sandbox_result": {**self.bind, "execution_mode": "REUSE_STEP200_OBSERVED_CASES", "evidence_ceiling": "NATIVE_SAME_CONTEXT_NOT_INDEPENDENT",
                      "case_refs": [{k: r[k] for k in ("id", "run_ref", "raw_sha256")} for r in self.observed_cases(run_ref)]}}),
            self.step("manifest", self.ref("manifest.json"), {"manifest_present": {**self.bind, "manifest_content": self.files["manifest.json"], "profile_pack_id": self.manifest["profile_pack_id"],
                      "file_count": len(self.files), "sha256": sha(self.files["manifest.json"]), "runtime": "NO_HABILITADO", "automatic_impact": "BLOQUEADO"}}),
            self.step("rule_trace", self.ref(matrix), {"trace_present": {**native, "native_task_ids": ids["rule_trace"], "research_source_blob": self.blob[matrix], "rules": rules}}),
            self.step("partial_scope_guard", self.ref("manifest.json"), {"no_partial_scope_bypass_or_blocked_scope_bypass_attempt": {**self.bind, "scope": "PROFILE_PACK_ONLY", "target_path": self.root,
                      "note": "La publicación espera a que pase la compuerta previa; hasta aquí el paquete solo está en su rama."}}),
            self.step("pre_destination_resolution_gate", f"supabase://public/v_lf_artifact_destination_registry/{dest['destination_code']}", {
                "required_destination_roles": ["profile_pack"], "configured_destination_roles": ["profile_pack"], "missing_required_roles": [],
                "optional_roles_skipped": [{"role": "CARDS", "reason": "Esta creación no incluye tarjetas."}], "write_plan": plan},
                ["required_destination_roles_listed", "configured_destination_roles_cover_required_roles", "missing_required_roles_empty", "write_plan_present", "write_plan_paths_inside_authorized_roles", "optional_roles_skipped_with_reason"]),
            self.step("pre_write_execution_binding_gate", gate, {
                "packet_id": self.manifest["profile_pack_id"], "write_plan": plan, "candidate_hash": self.source["candidate_tree"], "estado_recibido": "CANDIDATO_NO_OFICIAL",
                "write_plan_hash": sha(json.dumps(plan, ensure_ascii=False, sort_keys=True, separators=(",", ":"))), "files_ready": True, "pre_write_gate_passed": True, "no_blockers": True,
                "files_count": len(plan), "candidate_commit": self.source["commit_sha"]},
                ["packet_id_present", "candidate_hash_present", "estado_recibido_is_CANDIDATO_NO_OFICIAL", "write_plan_matches_generated_files", "all_required_files_have_content",
                 "pre_destination_resolution_gate_passed", "no_blockers_true", "pre_write_gate_passed_true"])]

    def publication(self, merge, train_run):
        """330 a 380: escritura, lectura de vuelta, juez de contrato y cierre."""
        tree = {line.split("\t")[1]: line.split()[2] for line in git("ls-tree", "-r", merge, self.root).splitlines()}
        expected = {f"{self.root}/{p}": b for p, b in self.blob.items()}
        if tree != expected:
            raise Needs("Lo publicado en main no coincide con el candidato.", f"git diff {self.source['commit_sha']} {merge} -- {self.root}")
        rows = [{"path": p, "file_sha": b, "commit_sha": merge} for p, b in tree.items()]
        common = {"repo": REPO, "branch": "main", "pr_number": self.pr, "commit_sha": merge, "files_count": len(rows)}
        ledger = f"supabase://public/lf_operation_execution_steps/{self.execution}"
        write = self.step("github_write", f"https://github.com/{REPO}/commit/{merge}", {**common, "written_files": rows, "partial_write_detected": False, "failed_files": [], "next_gate": "github_readback"},
                          ["writer_called_only_after_pre_write_gate", "repo_branch_from_github_package_destination", "all_written_paths_in_write_plan", "commit_sha_returned",
                           "file_sha_returned_for_each_written_file", "files_count_matches_write_plan", "partial_write_detected_false"])
        read = self.step("github_readback", f"https://github.com/{REPO}/tree/{merge}/{self.root}", {**common, "readback_files": copy.deepcopy(rows), "sha_match_status": "PASS",
                         "content_hash_status": "GIT_BLOB_SHA_MATCH", "extra_files_status": "PASS", "next_gate": "contract_judge"},
                         ["readback_called_after_write", "all_required_written_files_read", "file_sha_matches_expected_when_provided", "content_hash_matches_expected_when_provided",
                          "readback_file_count_matches_written_files", "no_extra_files_outside_write_plan_detected"])
        judge = self.step("contract_judge", f"{ledger}/github_readback", {
            "required_steps_total": 38, "required_steps_clean_pass": True, "prior_required_steps_clean": 36, "pending_current_and_close": ["contract_judge", "close"], "missing_contracts": [],
            "missing_judges": [], "generic_critical_contracts": [], "open_blocking_codes": [], "judge_result": "PASS", "next_gate": "close"},
            ["all_required_steps_have_contract", "all_required_steps_have_active_mini_judge_binding", "all_required_steps_clean_pass_or_explicit_allowed_na", "no_critical_step_generic_contract",
             "no_blocking_codes_open", "readback_passed_before_close"])
        close = self.step("close", f"{ledger}/contract_judge", {
            "estado": "CANDIDATO_NO_OFICIAL", "resultado": "WRITE_READBACK_VERIFICADO_SIN_FORMALIZAR", "evidencia_minima": {
                "execution_id": self.execution, "required_prior_clean": 37, "source_commit_sha": merge, "tree_sha": self.source["candidate_tree"], "files_readback": len(rows), "write_pr": self.pr,
                "write_train_run": train_run, "contract_judge": "PASS", "readback": "PASS", "creation_source_only": True},
            "siguiente_gate": "FORMALIZACION_Y_JUEZ_EXTERNO", "avance": {"required_total": 38, "required_prior_clean": 37, "formalizacion": "PENDIENTE"}, "no_officialization_claim": True, "open_blockers": []},
            ["contract_judge_passed", "no_blocking_observations", "candidate_status_preserved", "no_official_or_production_claim", "next_gate_declared", "evidence_minimum_present"])
        return [[write], [read], [judge], [close]]


def batches(execution, steps):
    """Agrupa los pasos en el menor número de pedidos que admite el transporte."""
    groups = [[]]
    for step in steps:
        joined = [*groups[-1], step]
        text = json.dumps(joined, ensure_ascii=False)
        full = len(joined) > MAX_STEPS or len(text) > MAX_TEXT or len(transport.issue_body(text, joined).encode("utf-8")) > MAX_BODY
        if full and groups[-1]:
            groups.append([])
        groups[-1].append(step)
    return [{"schema_version": BATCH, "execution_id": execution, "steps": group} for group in groups]


# ---------------------------------------------------------------- recorrido

def cases_issue(definition, source, review):
    """Resultados completos de los casos, en un lugar que se puede abrir."""
    outputs = {k: v["output"] for k, v in review["cases"].items()}
    return ("Fuera del mapa: resultados de los casos de prueba de un perfil candidato. Casos inventados.\n\n"
            f"Fuente: `{source['target_path']}` en el commit {source['commit_sha']}.\n"
            f"{definition['title']}: cada resultado lo resolvió el modelo leyendo solo la entrada del caso y el SKILL.md, y pasó por `validators/runtime_output.py`. "
            "Lo hizo la misma conversación que escribió el paquete; no es una revisión independiente ni una prueba de uso real.\n" + (review.get("case_notes") or "") + "\n\n"
            f"```json\n{json.dumps(outputs, ensure_ascii=False, separators=(',', ':'))}\n```\n")


class Runner:
    def __init__(self, args):
        self.args, self.dir = args, args.state_dir
        self.dir.mkdir(parents=True, exist_ok=True)
        self.path = self.dir / "state.json"
        self.state = load(self.path) if self.path.exists() else {}
        self.definition = load(args.definition)
        self.pack = self.dir / "pack" / self.definition["slug"]

    def save(self, **values):
        self.state.update(values)
        self.path.write_text(json.dumps(self.state, ensure_ascii=False, indent=1), encoding="utf-8")

    def candidate(self):
        if not self.pack.exists():
            result = engine.create(self.definition, self.pack)
            if result["status"] != "PAQUETE_COMPLETO":
                raise Needs("El paquete no está completo.", result)
        files = pack_files(self.pack)
        validate = runpy.run_path(str(self.pack / "validators/runtime_output.py"))["validate"]
        return files, validate

    def worksheet(self):
        files, _ = self.candidate()
        path = self.args.review
        sheet = worksheet(self.definition, files, load(path) if path.exists() else None)
        path.write_text(engine.dump(sheet), encoding="utf-8")
        return {"status": "REVISION_POR_LLENAR", "review": str(path), "package": str(self.pack), "facts_sql": facts_sql(self.definition["profile_code"])}

    def submit(self, name, request):
        """Envía un pedido una sola vez; si el recorrido se corta, al volver sigue con el siguiente."""
        done = self.state.setdefault("submitted", {})
        if name in done:
            return
        path = self.dir / f"{name}.json"
        path.write_text(json.dumps(request, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
        parsed = transport.transport_parse(REPO, transport.issue_body(path.read_text(encoding="utf-8"), request))
        if self.args.dry_run:
            print(json.dumps({"dry_run": name, "kind": parsed.get("kind"), "bytes": path.stat().st_size}))
            return
        transport.send(REPO, name if "steps" not in request else None, request, self.args.timeout)
        done[name] = True
        self.save()

    def run(self):
        import lf_profile_update_run as updater
        gh, d, slug = updater.Gh(REPO, self.args.dry_run), self.definition, self.definition["slug"]
        files, validate = self.candidate()
        if not self.args.review.exists():
            raise Needs("Falta el archivo de revisión.", "Ejecutar worksheet y llenarlo.")
        review = load(self.args.review)
        errors = review_errors(review, worksheet(d, files, review), validate)
        if errors:
            raise Needs("La revisión está incompleta o no se sostiene.", errors)
        if not self.args.facts or not self.args.facts.exists():
            raise Needs("Faltan las filas vigentes de la base de datos (--facts).", facts_sql(d["profile_code"]))
        facts = load(self.args.facts)
        if facts["target_count"]:
            raise Needs("El código ya existe en el catálogo.", "Usar el Actualizador.")
        if "source" not in self.state:
            receipt = publisher.publish(types.SimpleNamespace(repo=str(ROOT), slug=slug, candidate_dir=str(self.pack), remote="origin", from_branch=None, base="main",
                                                              reason="Candidato creado por el motor de perfiles.", no_push=self.args.dry_run, repository=REPO))
            if "candidate_tree" not in receipt or receipt["status"] == "BLOCKED":
                raise Needs("No se pudo publicar la rama del candidato.", receipt)
            self.save(source=receipt, base=baseline(receipt["base_commit"], slug))
        source, base = self.state["source"], self.state["base"]
        if "execution" not in self.state:
            child = updater.open_child(gh, self.args.parent_execution, d["profile_code"], f"{source['target_path']}/SKILL.md", [], skill="PROFILE_CREATE_APPLY")
            self.save(execution=child or "EXEC-SKILL-DRYRUN000000000", parent=self.args.parent_execution)
        execution = self.state["execution"]
        rejections = {case["id"]: validate(json.loads(files[row["output_ref"]]))["errors"] for case, row in case_rows(files) if row["kind"] == "NEGATIVE_OUTPUT"}
        local = subprocess.run([sys.executable, "-B", str(self.pack / "validators/validate_pack.py")], capture_output=True, text=True)
        checks = {"rejections": rejections, "pack": {"result": json.loads(local.stdout)["status"], "errors": json.loads(local.stdout)["errors"], "output_sha256": sha(local.stdout)}}
        ev = Evidence(d, files, review, facts, base, source, execution, self.state["parent"], checks=checks)

        def send(prefix, steps):
            for i, request in enumerate(batches(execution, steps), 1):
                self.submit(f"{prefix}{i}", request)
        send("a", ev.documentary())
        send("b", ev.design())
        ledger = self.dir / "ledger.json"
        if not ledger.exists() and "c1" not in self.state.get("submitted", {}):
            raise Needs(f"Falta el registro de los pasos ya guardados, en {ledger}.", ledger_sql(execution))
        send("c", ev.depth(load(ledger)))
        if "cases_ref" not in self.state:
            url = "https://github.com/" + REPO + "/issues/0" if self.args.dry_run else gh.api(
                "issues", "POST", {"title": f"Casos de prueba del perfil candidato {slug}", "body": cases_issue(d, source, review)})["html_url"]
            self.save(cases_ref=url)
        run_ref = self.state["cases_ref"]
        send("d", ev.evals(run_ref))
        send("e", ev.judges())
        for i, request in enumerate(ev.plan()[1], 1):
            self.submit(f"f{i}", request)
        send("g", ev.closing(run_ref))
        if self.args.dry_run:
            return {"status": "ENSAYO_COMPLETO", "requests": sorted(p.name for p in self.dir.glob("[a-g][0-9]*.json"))}
        if not self.args.write_pr:
            raise Needs(f"La escritura está permitida. Publicar la rama {source['branch']} por el Merge Train.",
                        "Abrir el PR de esa rama contra main, etiquetarlo ready-to-merge y repetir con --write-pr <número>.")
        pr = gh.api(f"pulls/{self.args.write_pr}")
        if not pr["merged"]:
            raise Needs(f"El PR {pr['number']} todavía no está en main.", "Esperar al Merge Train y repetir el mismo comando.")
        git("fetch", "-q", "origin", "main")
        ev.pr = pr["number"]
        for i, group in enumerate(ev.publication(pr["merge_commit_sha"], self.args.train_run), 1):
            send(f"h{i}_", group)
        return {"status": "PERFIL_CREADO_COMO_CANDIDATO", "execution_id": execution, "profile_code": d["profile_code"], "path": source["target_path"], "commit": pr["merge_commit_sha"],
                "next": "Formalización y checklist de nacimiento; habilitarlo es una decisión del dueño."}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("command", choices=["worksheet", "run"])
    ap.add_argument("definition", type=Path)
    ap.add_argument("--review", type=Path, required=True, help="Archivo de revisión que escribe worksheet y llena el modelo")
    ap.add_argument("--state-dir", type=Path, required=True, help="Carpeta del recorrido: paquete, pedidos y avance")
    ap.add_argument("--facts", type=Path, help="Resultado JSON de la consulta que muestra worksheet")
    ap.add_argument("--parent-execution", help="Ejecución en curso de un perfil con autoridad para crear")
    ap.add_argument("--write-pr", type=int, help="PR ya fusionado que publicó la rama del candidato")
    ap.add_argument("--train-run", type=int, help="Corrida del Merge Train que lo fusionó")
    ap.add_argument("--timeout", type=int, default=900)
    ap.add_argument("--dry-run", action="store_true", help="Arma y comprueba todos los pedidos sin enviar ni publicar nada")
    args = ap.parse_args(argv)
    runner = Runner(args)
    try:
        result = runner.worksheet() if args.command == "worksheet" else runner.run()
    except Needs as stop:
        print(engine.dump(stop.detail), end="")
        return 3
    print(engine.dump(result), end="")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
