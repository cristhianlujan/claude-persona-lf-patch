"""Isolated PG17. Native packs over synthetic LF inputs, with no operational admission."""
import hashlib
import json
import re
import runpy
import subprocess
import sys

from lf_profile_chain_packs import ROOT, ValidationReport, encode, load, nonempty, sha

DATA = ROOT / "profiles/data_architect_lf"
PROGRAM = ROOT / "profiles/programming_analyst_lf"
FIXTURE = DATA / "fixtures/reporte_cargas/input.json"
DATA_SKILL = ROOT / "skills/data_impact_review"
PROGRAM_SKILL = ROOT / "skills/programming_analysis"
# The Data handler pins review.py. Programming pins the entire runtime tree.
PACKS = {
    "DATA_IMPACT_REVIEW": (DATA, DATA_SKILL, "OPERACIONES", "0c8eb8dccbcbb0312a5bd269f59dc2303747c676"),
    "PROGRAMMING_ANALYSIS_LF": (PROGRAM, PROGRAM_SKILL, "PROGRAMACION", "4bac272e8ae8617395caf174776a9802004c275a"),
}
# PG17 hashes the handler's request::text, not the profile's compact JSON.
REQUEST_PINS = {
    "DATA_IMPACT_REVIEW": "0c1af60c3b31174b23e84418156bd3b259ba0643ec8f36983eb020f52b12ba3e",
    "PROGRAMMING_ANALYSIS_LF": "1b1c24a0ac29b69f382b6fdd44ddc3d9529c956ce6d78a6d2bdf9bd8dadfc3b8",
}


def git_id(kind, content):
    header = f"{kind} {len(content)}\0".encode()
    return hashlib.sha1(header + content, usedforsecurity=False).hexdigest()


def runtime_revision(skill):
    runtime = skill / "runtime"
    if skill == DATA_SKILL:
        return git_id("blob", (runtime / "review.py").read_bytes())
    entries = []
    for path in sorted(runtime.iterdir()):
        if path.name != "__pycache__":
            mode = "100755" if path.stat().st_mode & 0o100 else "100644"
            entries.append(f"{mode} {path.name}\0".encode() + bytes.fromhex(git_id("blob", path.read_bytes())))
    return git_id("tree", b"".join(entries))


def data_input():
    from jsonschema import Draft202012Validator
    request = load(DATA_SKILL / "fixtures/reporte_cargas.json")
    result = runpy.run_path(str(DATA_SKILL / "runtime/review.py"))["execute"](request)
    report = ValidationReport(["input", "output", "fixture"], name="lf-data-runtime")
    for domain, value in (("input", request), ("output", result)):
        schema = load(DATA_SKILL / f"schemas/{domain}.schema.json")
        errors = [str(err.json_path) for err in Draft202012Validator(schema).iter_errors(value)]
        report.check(domain, not errors, "DATA_SCHEMA_INVALID", errors)
    report.check("fixture", encode(result) == encode(load(FIXTURE)["skill_output"]), "DATA_FIXTURE_DRIFT")
    report.raise_if_failed()
    return {"request": request, "result": result}


def program_input():
    """Check the native delivery with synthetic external signals and a local readback."""
    native = runpy.run_path(str(PROGRAM_SKILL / "runtime/entregar.py"))
    controls = native["controles"]
    example = load(PROGRAM / "examples/good_output.json")
    requirement, = (x for x in example["requirements"] if x["id"] == "R3")
    rule = {"regla": "EJ-R1", "version": 1, "hash": sha(requirement["outcome"])}
    module = {"negocio": example["business"], "modulo": requirement["owner_module"]}
    ficha = {
        "screen_contract.json": {"contract": {"context": {}, "errors": [
            {"error_code": "E-RED", "severity": "NETWORK", "message": "Reintenta la consulta."}]}},
        "direct_rules.json": {"linked_rules": [{"code": "R3"}],
                              "valor_config": [{"code": "R3", "valor_config": {"method": "GET"}}]},
        "effective_rules.json": {"rules": [{"code": "R3", "config": {}}]}, "policies.json": {},
    }
    nucleo = {**module, "vigentes": [rule], "pendientes": [],
              "ficha_modulo": {"version": 1, "hace": [requirement["outcome"]]}}
    gap = {"codigo": "PANTALLA_SIN_RUTA", "motivo": "Falta la ruta de consulta.", "define": "Programador"}
    traces = {**module, "reglas": [{"codigo_ficha": "R3", **rule}], "sin_definir": [gap],
              "dimensiones": [{"codigo": d["codigo"], "respuesta": "FALTA", "pendientes": [gap["codigo"]],
                               **({"caso": "PANTALLA_EXISTENTE"} if d.get("casos") else {})}
                              for d in controls.DIMENSIONES]}
    gaps = controls.buscar_vacios(ficha, [])
    defects = (native["entrada_invalida"](ficha, traces, nucleo) + controls.revisar(ficha, traces, nucleo)
               + controls.vacios_declarados(gaps, traces))
    if defects or gaps != [gap["codigo"]]:
        raise ValueError(("PROGRAM_FIXTURE_DRIFT", defects, gaps))
    # Exercise the delivery and hash the sorted map of file checksums as documented
    # in analista_ficha.md. Only the external validator and the five answers are
    # synthetic. This local test never submits a review or grants authority.
    import tempfile
    from pathlib import Path
    from unittest.mock import patch

    nucleo["leido_en"] = example["as_of"]
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        for name, value in ficha.items():
            (folder / name).write_text(encode(value), encoding="utf-8")
        first = native["armar"](folder, traces, nucleo, folder, completa=True)
        if first["validador_externo"]["ejecutado"] or first["estado"] != "CON_CORRECCIONES":
            raise ValueError("MISSING_EXTERNAL_VALIDATOR_ACCEPTED")
        with patch.object(native["validador_externo"], "ejecutar", return_value=([], None)):
            waiting = native["armar"](folder, traces, nucleo, folder)
            if waiting["estado"] != "FALTA_REVISION":
                raise ValueError(("UNREVIEWED_DELIVERY", waiting["estado"], waiting["controles"]))
            answers = [{"pregunta": i, "resultado": "CUMPLE", "evidencia": f"Ensayo local R3, pregunta {i}"}
                       for i in range(1, 6)]
            response = {"huella": waiting["juez"]["huella"], "respuestas": answers}
            delivered = native["armar"](folder, traces, nucleo, folder, response)
        actual = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in folder.glob("*.json")}
        if delivered["estado"] != "CON_VACIOS" or delivered["ficha_sha256"] != actual:
            raise ValueError("DELIVERY_READBACK_MISMATCH")
    pending = {}
    for item in delivered["sin_definir"]:
        pending[item["define"]] = pending.get(item["define"], 0) + 1
    summary = {name: delivered[name] for name in ("estado", "negocio", "modulo", "leido_en")}
    summary.update(
        ficha_sha256=sha(encode(actual)),
        reglas=[{k: v[k] for k in ("regla", "version", "hash")} for v in delivered["versiones"]],
        fuera=[v["regla"] for v in delivered["fuera"]],
        en_espera=[v["regla"] for v in delivered["cambios"]["en_espera"]],
        cambia=[v["regla"] for v in delivered["cambios"]["cambia"]],
        pendientes=[{"define": k, "cantidad": v} for k, v in sorted(pending.items())],
        puentes=len(delivered["puentes"]), preguntas=len(delivered["preguntas"]),
        juez={"fixture_only": True, "completo": delivered["juez"]["falta"] is None,
              "huella": delivered["juez"]["huella"]},
        validador={"fixture_only": True, **{k: delivered["validador_externo"][k] for k in ("version", "ejecutado")}},
    )
    return {"entrega": summary}


def prepare(code):
    pack, skill, _, pin = PACKS[code]
    if runtime_revision(skill) != pin:
        raise ValueError("RUNTIME_NOT_CURRENT")
    payload = data_input() if pack == DATA else program_input()
    payload["runtime"] = {"blob_sha": pin, "executor_mode": "GPT_NATIVE"}
    return {"input": payload, "source_revision": "gitblob:" + git_id("blob", (skill / "SKILL.md").read_bytes())}


def evidence(value):
    content = encode(value)
    return {"content": content, "sha256": sha(content)}


def data_review(candidate, ref, output):
    result = output["result"]
    fixture = load(FIXTURE)
    run, = candidate["skill_runs"]
    receipt, = (x for x in candidate["evidence_map"] if x["source_ref"] == run["receipt_ref"])
    run.update(receipt_ref=ref, result_status=result["status"])
    finding, = (f for f in candidate["findings"] if f["kind"] == "DOUBLE_COUNT")
    item, = (f for f in result["findings"] if f["kind"] == finding["kind"])
    finding["source_refs"].append(ref)
    finding.update(skill_finding_refs=[item["id"]], statement=item["statement"])
    receipt.update(source_ref=ref, quote=item["statement"], revision=output["runtime_blob_sha"],
                   supports=[f["id"] for f in result["findings"]] + [finding["id"]])
    sources = {ref: evidence(result)}
    for name, fact in fixture["facts"].items():
        key = "fixtures/reporte_cargas/input.json#/facts/" + name
        sources[key] = evidence({"business": fixture["business"], **fact})
    return sources


def programming_review(candidate, ref, output):
    result = output["result"]
    pending, = result["findings"]
    statement = (f"La ficha de {result['modulo']} deja {pending['count']} pendiente "
                 f"a cargo de {pending['owner']}.")
    requirement, = (item for item in candidate["requirements"] if item["id"] == "R3")
    delivery, = (item for item in candidate["delivery"] if requirement["id"] in item["requirement_refs"])
    if requirement["owner_module"] != result["modulo"] or delivery["readiness"] != "BLOCKED":
        raise ValueError("PENDING_REQUIREMENT_NOT_BOUND")
    candidate["evidence_map"].insert(0, {
        "source_ref": ref, "business": result["business"], "state": "RECIBO",
        "quote": "Ficha sha256 " + result["ficha_sha256"] + ".",
        "supports": ["FICHA", pending["kind"], requirement["id"]],
    })
    candidate["findings"].insert(0, {
        "id": pending["kind"], "claim": "DECISION_PENDIENTE", "statement": statement,
        "who_notices": pending["owner"], "materiality": "HIGH", "source_refs": [ref],
    })
    requirement["finding_refs"].append(pending["kind"])
    requirement["source_refs"].append(ref)
    delivery["waiting_for"] = ", ".join(delivery["depends_on"]) + ". " + statement
    return {ref: evidence(result)}


def sources_match(payload, output):
    checks, sources = output["server_checks"], output["sources"]
    if checks["request_sha256"] != REQUEST_PINS[output["skill_code"]] or checks["refs_not_checked"] != []:
        return False
    if "request" in payload:
        request = payload["request"]
        refs = {"supabase://" + row["source_ref"] for row in request["relations"] + request["dependents"]}
        return (set(sources) == refs and checks["objects_found"] == len(refs) and checks["rules_matched"] == 0
                and all(s["business"] == request["business"] and nonempty(s["text"]) for s in sources.values()))
    rule, = payload["entrega"]["reglas"]
    rule_ref = f"supabase://lf_ops.nucleo_regla_versiones/{rule['regla']}@{rule['version']}"
    return (checks["rules_matched"] == checks["module_rules"] == 1 and checks["objects_found"] == 0
            and sources == {rule_ref: {"business": payload["entrega"]["negocio"], "state": "PUBLICADA",
                                       "sha256": rule["hash"]}})


def result_matches(payload, result):
    if "request" in payload:
        return encode(result) == encode(payload["result"])
    summary = payload["entrega"]
    pending, = summary["pendientes"]
    return (result["review_id"] == result["modulo"] == summary["modulo"]
            and result["as_of"] == summary["leido_en"] and result["estado"] == summary["estado"]
            and result["ficha_sha256"] == summary["ficha_sha256"]
            and result["cambia"] == summary["cambia"] and result["en_espera"] == summary["en_espera"]
            and encode(result["findings"]) == encode([{"kind": "PENDIENTE", "owner": pending["define"],
                                                       "count": pending["cantidad"]}]))


def selection_matches(receipt, code, revision, context=None):
    detail = receipt["selection_evidence"]
    if receipt["selection_mode"] == "DETERMINISTIC_INPUT_UNIQUE":
        return detail.get("source_revision") == revision
    if code != "PROGRAMMING_ANALYSIS_LF" or receipt["selection_mode"] != "SEMANTIC_DESCRIPTOR":
        return False
    source = "github://cristhianlujan/claude-persona-lf-patch/skills/programming_analysis/SKILL.md"
    sections = {"PURPOSE": ("Para qué sirve", "description"), "ACTIVATION": ("Cuándo se usa",),
                "BOUNDARY": ("De quién es cada cosa",)}
    refs = detail.get("evidence_refs")
    if not (detail.get("descriptor_revision") == revision and detail.get("source_ref") == source
            and detail.get("review_mode") == "CURRENT_CONTEXT_REVIEW" and nonempty(detail.get("reason"))
            and isinstance(refs, list) and refs):
        return False
    catalog = {code: (source, revision, {(k, v) for k, names in sections.items() for v in names})}
    if context is not None:
        decision = context["decision"]
        choices = decision["selected_skill_codes"]
        if not (context["execution_id"] == receipt["execution_id"] and code in choices
                and len(choices) == len(set(choices)) <= 2 and decision["descriptor_revisions"][code] == revision
                and decision["evidence_refs"] == refs and decision["review_mode"] == detail["review_mode"]
                and decision["reason"].strip() == detail["reason"]):
            return False
        for peer in context["peers"]:
            name, pin, desc = peer["skill_code"], peer["source_revision"], peer["descriptor"]
            if name in catalog or name not in choices or pin != decision["descriptor_revisions"][name]:
                return False
            anchors = {(x["kind"], x["source_section"]) for x in desc["selection_evidence"] if nonempty(x.get("value"))}
            if nonempty(desc.get("description")):
                anchors.add(("PURPOSE", "description"))
            catalog[name] = (peer["source_ref"], pin, anchors)
        if set(catalog) != set(choices):
            return False
    def matches(ref, entry):
        uri, pin, anchors = catalog[entry]
        return ref == uri or (isinstance(ref, dict) and ref.get("skill_code") == entry
                and (ref.get("kind"), ref.get("source_section")) in anchors
                and ref.get("source_ref", uri) == uri and ref.get("descriptor_revision", pin) == pin
                and ref.get("source_revision", pin) == pin)

    return any(matches(ref, code) for ref in refs) and all(any(matches(ref, k) for k in catalog) for ref in refs)



def qualify(receipt, output_text, selection_receipt, selection_context=None):
    code = receipt["skill_code"]
    pack, _, channel, pin = PACKS[code]
    # Reconstruct the expected sample independently. Only the late receipt
    # delivered by the ledger supplies the actual findings to the profile.
    prepared = prepare(code)
    binding = load(pack / "contracts/runtime_binding.json")
    candidate = load(pack / "examples/good_output.json")
    output = receipt.get("result") if isinstance(receipt.get("result"), dict) else {}
    result = output.get("result") if isinstance(output.get("result"), dict) else {}
    run = receipt.get("skill_run_id")
    report = ValidationReport(["receipt", "selection", "revision", "business", "authority", "sources", "content", "binding"],
                              name="lf-native-review")
    report.check("receipt", receipt.get("status") == output.get("status") == "COMPLETED"
                 and output.get("schema_version") == "LF_SKILL_NATIVE_REVIEW_OUTPUT_V1"
                 and output.get("skill_code") == result.get("skill_code") == code
                 and nonempty(run) and re.fullmatch("RUN-[A-Z0-9]+", run), "NATIVE_RECEIPT_INVALID")
    # Preserve PG jsonb::text bytes for the SKILLRUN hash. Native validators
    # separately use the compact, sorted JSON encoding of the candidate.
    report.run_domain("receipt", lambda r: r.check("receipt", encode(json.loads(output_text)) == encode(output)
                      and receipt.get("receipt_ref") == f"SKILLRUN:{run}:{sha(output_text)}", "OUTPUT_DIGEST_MISMATCH"))
    report.run_domain("selection", lambda r: r.check("selection",
                      selection_receipt["skill_code"] == code and selection_receipt["channel"] == channel
                      and nonempty(selection_receipt["execution_id"])
                      and selection_matches(selection_receipt, code, prepared["source_revision"], selection_context),
                      "NATIVE_SELECTION_MISMATCH"))
    report.check("revision", output.get("runtime_blob_sha") == pin and output.get("server_recomputed") is False
                 and output.get("computed_by") == prepared["input"]["runtime"]["executor_mode"],
                 "NATIVE_RUNTIME_MISMATCH")
    report.check("business", output.get("business") == result.get("business") == candidate["business"] == "LF",
                 "NATIVE_BUSINESS_MISMATCH")
    report.check("authority", receipt.get("effect_authorized") is False and result.get("no_write") is True
                 and output.get("effect_authority") is False and output.get("write_performed") is False
                 and output.get("native_judge_required") is True, "NATIVE_AUTHORITY_MISMATCH")
    report.run_domain("sources", lambda r: r.check("sources", sources_match(prepared["input"], output),
                      "NATIVE_SOURCE_MISMATCH"))
    report.run_domain("content", lambda r: r.check("content", result.get("status") == "REVIEW_READY_WITH_FINDINGS"
                      and result.get("problems") == [] and result_matches(prepared["input"], result),
                      "NATIVE_CONTENT_MISMATCH"))
    spec = binding["canonical_validator"]
    utility = binding["semantic_utility"]
    report.check("binding", (spec["path"], spec["callable"], spec["transport"]) ==
                 ("validators/runtime_output.py", "validate", "STDIN_JSON")
                 and (utility["path"], utility["callable"]) == (spec["path"], "evaluate"),
                 "NATIVE_BINDING_DRIFT")
    report.raise_if_failed()
    ref = "supabase://public.lf_skill_invocation_v1/" + run
    build = data_review if pack == DATA else programming_review
    sources = build(candidate, ref, output)
    digest = sha(encode(candidate))
    runtime = pack / spec["path"]

    def validate(raw, manifest):
        envelope = {"candidate": candidate, "evidence_manifest": {
            "raw_output_sha256": raw, "resolved_source_refs": manifest}}
        process = subprocess.run([sys.executable, "-B", str(runtime)], input=encode(envelope),
                                 capture_output=True, text=True, timeout=6)
        gate = json.loads(process.stdout)
        if process.returncode != (0 if gate["valid"] else 1):
            raise ValueError("Validator returned an inconsistent exit code")
        return gate

    gate = validate(digest, sources)
    native = ValidationReport(["validator", "digest"], name="lf-native-review-gate")
    native.check("validator", gate.get("valid") is True, "NATIVE_PROFILE_REJECTED", gate.get("errors"))
    native.check("digest", "SOURCE_SHA_MISMATCH:raw_output" in validate("0" * 64, sources)["errors"],
                 "NATIVE_RAW_DIGEST_ACCEPTED")
    if pack == DATA:
        missing = validate(digest, {k: row for k, row in sources.items() if k != ref})
        native.check("validator", "SKILL_RUN_UNRESOLVED:0" in missing["errors"], "MISSING_DATA_RECEIPT_ACCEPTED")
    native.raise_if_failed()
    if runpy.run_path(str(runtime))["evaluate"](candidate, gate)["status"] != "PASS":
        raise ValueError("NATIVE_UTILITY_REJECTED")
    return {"candidate": candidate, "native": gate, "sha": digest}


if __name__ == "__main__":
    request = json.load(sys.stdin)
    response = prepare(request["prepare"]) if "prepare" in request else qualify(**request)
    print(encode(response))
