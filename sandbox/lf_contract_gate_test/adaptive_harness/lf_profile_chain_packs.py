"""Consume the server-projected map and validate the isolated Process Architect case."""

import hashlib
import json
from pathlib import Path
import re
import runpy
import sys

ROOT = Path(__file__).resolve().parents[3]
PROFILE = ROOT / "profiles/process_architect"
REPORT = ROOT / "sandbox/lf_contract_gate_test/transversal_assets/validation_report/validation_report.py"
ValidationReport = runpy.run_path(str(REPORT))["ValidationReport"]


def encode(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def sha(text):
    return hashlib.sha256(text.encode()).hexdigest()


def load(path):
    return json.loads(path.read_text(encoding="utf-8"))


def nonempty(value):
    return isinstance(value, str) and bool(value.strip())


def projection_matches(use, evidence, output):
    """Check the server's reference and text, without choosing a fallback screen."""
    if not isinstance(use, dict) or not nonempty(use.get("as_is")):
        return False
    pin = {key: use[key] for key in ("screen_code", "source_ref", "output_sha256")}
    if evidence.get("map_use") != pin:
        return False
    scope = evidence["map_scope"]
    collection = "supabase://lf_ops.pantallas?module_code=" + scope["module_code"]
    transitions = "supabase://lf_ops.estados_transiciones?entity_type=" + scope["entity_type"]
    if [item["ref"] for item in output["source_refs"]] != [collection, transitions]:
        return False
    rows = output["screens"]
    edges = output["transitions"]
    limit = scope["maximum_rows_per_source"]
    if any(not isinstance(items, list) or not 1 <= len(items) <= limit for items in (rows, edges)):
        return False
    seen = set()
    for edge in edges:
        code = edge["transition_code"]
        if (not nonempty(code) or code in seen or edge["entity_type"] != scope["entity_type"]
                or edge["source_ref"] != transitions + "#" + code):
            return False
        seen.add(code)
    if "map_screen_code" not in evidence:
        return False
    by_code = {}
    for row in rows:
        code = row["screen_code"]
        if not nonempty(code) or code in by_code or row["source_ref"] != collection + "#" + code:
            return False
        by_code[code] = row
    selected = evidence.get("map_screen_code")
    if selected is not None or len(rows) == 1:
        code = pin["screen_code"]
        if selected is not None and selected != code:
            return False
        row = by_code.get(code)
        return (row is not None and pin["source_ref"] == row["source_ref"]
                and use["as_is"] == row["description"])
    # Verify the complete collection in the server's COLLATE "C" order. Only
    # the returned as_is, never this comparison value, flows into the profile.
    return (pin["screen_code"] is None and pin["source_ref"] == collection
            and use["as_is"] == "\n".join(
                f"{code}: {row['description']}" for code, row in sorted(by_code.items())
                if nonempty(row.get("description"))))


def checked_projection(receipt):
    report = ValidationReport(["invocation", "authority", "digest", "projection"], name="lf-map")
    output = receipt.get("output") if isinstance(receipt.get("output"), dict) else {}
    selection = receipt.get("selection_receipt") if isinstance(receipt.get("selection_receipt"), dict) else {}
    evidence = selection.get("selection_evidence")
    use = receipt.get("map_use")
    run = receipt.get("skill_run_id")
    digest = use.get("output_sha256") if isinstance(use, dict) else None
    report.check("invocation", receipt.get("status") == "COMPLETED" and nonempty(run)
                 and selection.get("skill_code") == "LF_PROCESS_FLOW_MAP"
                 and nonempty(selection.get("execution_id"))
                 and selection["execution_id"] == receipt.get("parent_execution_id"), "MAP_INVOCATION_NOT_BOUND")
    report.check("authority", output.get("status") in ("MAP_READY", "MAP_READY_WITH_FINDINGS")
                 and output.get("no_write") is True and output.get("production_verified") is False
                 and receipt.get("effect_authorized", False) is False, "MAP_READ_ONLY_REQUIRED")
    # This is the PostgreSQL jsonb::text digest, checked by the server. The
    # pack uses a different encoding for its own resolved-source manifest.
    report.check("digest", isinstance(digest, str) and re.fullmatch("[0-9a-f]{64}", digest)
                 and receipt.get("evidence_ref") == f"SKILLRUN:{run}:{digest}", "MAP_OUTPUT_PIN_MISMATCH")
    report.run_domain("projection", lambda check: check.check(
        "projection", projection_matches(use, evidence, output), "MAP_USE_NOT_BOUND"))
    report.raise_if_failed()
    return use


def process_fixture():
    candidate = load(PROFILE / "examples/good_output.json")
    candidate["business"] = "LF"
    # Reuse the graph shape with a separate LF fixture. The original example's
    # business-specific references must never be carried into this case.
    policy_ref = "fixture://LF/loading-policy"
    policy = {
        "business": "LF", "execution_authority": "NONE", "source_revision": "TEST-1",
        "owner_role": candidate["process"]["owner_role"],
        "facts": {"RULE": "Revisar manualmente el formato válido y la huella nueva. "
                         "Devolver duplicados sin efectos. Ante ambigüedad revisa una persona.",
                  "METRIC": "Faltan mediciones de revisión manual y tiempos."},
    }
    candidate["process"]["decisions"][0]["rule_ref"] = policy_ref
    candidate["evidence_map"] = [{"source_ref": policy_ref,
                                  "supports": ["process.decisions", "process.transitions",
                                               "process.metrics", "scenarios"]}]
    return candidate, policy_ref, policy


def transition_condition(edge):
    # The existing shape accepts one string. Keep the full transition code
    # and explicit controls, including non-current definitions.
    def boolean(field):
        if type(edge[field]) is not bool:
            raise ValueError("MAP_CONTROL_NOT_BOOLEAN")
        return "true" if edge[field] else "false"

    permission = edge["required_permission_code"]
    return (f"{edge['transition_code']} · {edge['action_code']}"
            f" · permiso {permission if permission is not None else 'sin especificar'}"
            f" · comentario {boolean('requires_comment')}"
            f" · idempotencia {boolean('requires_idempotency_key')}"
            f" · auditoría {boolean('audit_required')} · {edge['status']}")


def project_graph(candidate, policy, receipt, context):
    """Use the module graph only. Screen order and allowed profiles confer no roles."""
    if receipt["selection_receipt"]["selection_evidence"]["map_screen_code"] is not None:
        raise ValueError("MAP_SCREEN_NOT_A_GRAPH")
    edges = receipt["output"]["transitions"]
    codes = {e["transition_code"] for e in edges}
    nodes = {e[k] for e in edges for k in ("from_state_code", "to_state_code")}
    if (not codes or set(context["routes"]) != codes
            or {n["id"] for n in context["nodes"]} != nodes):
        raise ValueError("MAP_GRAPH_CONTEXT_NOT_BOUND")

    # A separate versioned test source, never the map, supplies the route,
    # actors, and handling of exceptions. The native validator checks the graph.
    policy["graph_context"] = context
    policy_claims = candidate["evidence_map"][0]["supports"]
    policy_claims.remove("process.transitions")
    policy_claims.extend(["process.nodes", "process.owner_role"])
    process = candidate["process"]
    process["nodes"] = context["nodes"]
    process["decisions"] = [{**row, "rule_ref": candidate["evidence_map"][0]["source_ref"]}
                            for row in context["decisions"]]
    process["transitions"] = []
    for n, edge in enumerate(edges):
        process["transitions"].append({
            "from": edge["from_state_code"], "to": edge["to_state_code"],
            "condition": transition_condition(edge),
            "route": context["routes"][edge["transition_code"]],
        })
        policy_claims.append(f"process.transitions.{n}.route")


def consume(receipt, graph_context=None):
    use = checked_projection(receipt)
    output = receipt["output"]
    reference = "supabase://public.lf_skill_invocation_v1/" + receipt["skill_run_id"]
    candidate, policy_ref, policy = process_fixture()
    candidate["process"]["as_is"] = use["as_is"]
    supports = ["process.as_is"]
    if graph_context is not None:
        project_graph(candidate, policy, receipt, graph_context)
        supports.append("process.transitions")
    findings = output.get("findings")
    if not isinstance(findings, list) or not all(nonempty(f) for f in findings):
        raise ValueError("MAP_FINDINGS_INVALID")
    for finding in findings:
        supports.append(f"risks.{len(candidate['risks'])}")
        candidate["risks"].append(finding)
    candidate["evidence_map"].append({"source_ref": reference, "supports": supports})
    binding = load(PROFILE / "contracts/runtime_binding.json")["canonical_validator"]
    if binding["path"] != "validators/runtime_output.py" or binding["callable"] != "validate":
        raise ValueError("Native binding drift")
    native = runpy.run_path(str(PROFILE / binding["path"]))
    content = encode(output)
    sources = {reference: {"content": content, "sha256": sha(content)}}
    sources[policy_ref] = {"content": encode(policy), "sha256": sha(encode(policy))}
    # The native digest is over compact sorted JSON. The ledger hashes PG jsonb::text.
    gate = native["validate"](candidate, resolved_source_refs=sources, raw_output_sha256=sha(encode(candidate)))
    missing = native["validate"](candidate, resolved_source_refs={policy_ref: sources[policy_ref]})
    report = ValidationReport(["native", "trace", "negative"], name="lf-map-profile")
    report.check("native", gate.get("valid") is True, "INVALID_PROFILE", gate.get("errors"))
    report.check("trace", gate.get("raw_output_sha256") == sha(encode(candidate)), "OUTPUT_DRIFT")
    report.check("negative", missing.get("valid") is False and any(
        error.startswith("EVIDENCE_SOURCE_UNRESOLVED:") for error in missing.get("errors", [])
    ), "UNRESOLVED_RECEIPT_ACCEPTED")
    report.raise_if_failed()
    if native["evaluate"](candidate, gate)["status"] != "PASS":
        raise ValueError("Native profile review failed")
    return {"candidate": candidate, "native": gate, "missing_source": missing["status"]}


if __name__ == "__main__":
    data = json.load(sys.stdin)
    print(encode(consume(data["receipt"], data.get("graph_context"))))
