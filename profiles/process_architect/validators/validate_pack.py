#!/usr/bin/env python3
"""Check the candidate output shape and the functional graph."""

import argparse
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


def check_shape(schema, value, path, errors):
    types = {"object": dict, "array": list, "string": str}
    if not isinstance(value, types[schema["type"]]):
        errors.append(f"INVALID_TYPE:{path}")
        return
    if "enum" in schema and value not in schema["enum"]:
        errors.append(f"INVALID_VALUE:{path}")
    if isinstance(value, dict):
        fields = schema["properties"]
        if value.keys() - fields.keys() or set(schema.get("required", fields)) - value.keys():
            errors.append(f"INVALID_FIELDS:{path}")
        for name in value.keys() & fields.keys():
            check_shape(fields[name], value[name], f"{path}.{name}", errors)
    elif isinstance(value, list):
        if len(value) < schema.get("minItems", 0):
            errors.append(f"TOO_FEW_ITEMS:{path}")
        for index, child in enumerate(value):
            check_shape(schema["items"], child, f"{path}[{index}]", errors)
    elif not any(character.isalnum() for character in value):
        errors.append(f"EMPTY_TEXT:{path}")
    elif "pattern" in schema and not re.fullmatch(schema["pattern"], value):
        errors.append(f"INVALID_PATTERN:{path}")


def reachable(start, edges):
    seen = set(start)
    pending = list(start)
    while pending:
        node = pending.pop()
        for target in edges[node] - seen:
            seen.add(target)
            pending.append(target)
    return seen


def validate_graph(process, evidence, errors):
    nodes = {node["id"]: node for node in process["nodes"]}
    starts = {key for key, node in nodes.items() if node["kind"] == "START"}
    ends = {key for key, node in nodes.items() if node["kind"] == "END"}
    if len(nodes) != len(process["nodes"]) or len(starts) != 1 or not ends:
        errors.append("INVALID_NODE_IDENTITIES_OR_TERMINALS")
    edges = {key: set() for key in nodes}
    reverse = {key: set() for key in nodes}
    recovery = set()
    for edge in process["transitions"]:
        origin, target = edge["from"], edge["to"]
        if origin not in nodes or target not in nodes or origin in ends or target in starts:
            errors.append("INVALID_TRANSITION")
            continue
        edges[origin].add(target)
        reverse[target].add(origin)
        if edge["route"] == "EXCEPTION":
            recovery.add(origin)
    if not recovery:
        errors.append("EXCEPTION_ROUTE_REQUIRED")
    # A fallback that promises a return needs its own exception route; another node's route does not cover it.
    for key, node in nodes.items():
        if "retorn" in node.get("fallback", "").lower() and key not in recovery and key not in ends:
            errors.append(f"EXCEPTION_ROUTE_REQUIRED:{key}")
    if set(nodes) != reachable(starts, edges) or set(nodes) != reachable(ends, reverse):
        errors.append("UNREACHABLE_OR_NONTERMINATING_PATH")

    decisions = {item["node_id"]: item for item in process["decisions"]}
    decision_nodes = {key for key, node in nodes.items() if node["kind"] == "DECISION"}
    if decisions.keys() != decision_nodes or len(decisions) != len(process["decisions"]):
        errors.append("DECISION_BINDING_MISMATCH")
    for key, decision in decisions.items():
        if decision["rule_ref"] not in evidence or decision["default_to"] not in edges.get(key, set()):
            errors.append(f"DECISION_AUTHORITY_OR_DEFAULT_UNRESOLVED:{key}")
    for key, node in nodes.items():
        if node["mode"] == "AI_ASSISTED":
            if node["kind"] != "ACTIVITY" or not any(nodes[target]["mode"] == "HUMAN" for target in edges[key]):
                errors.append(f"AI_WITHOUT_HUMAN_CONTROL:{key}")


def resolve_path(value, parts):
    for part in parts:
        if isinstance(value, dict) and part in value:
            value = value[part]
        elif isinstance(value, list) and part.isdecimal() and int(part) < len(value):
            value = value[int(part)]
        else:
            return None
    return value


def source_ref_resolved(ref, resolved_source_refs, inline=None):
    # Only resolve local, versioned JSON fixtures here; other exact references
    # must come from the already resolved authoritative input context.
    if ref.startswith("inline://output#") and inline is not None:
        pointer = ref.split("#", 1)[1]
        return pointer.startswith("/") and bool(resolve_path(inline, pointer[1:].split("/")))
    if "://" in ref:
        return ref in resolved_source_refs
    filename, separator, fragment = ref.partition("#")
    source = (ROOT / filename).resolve()
    if not source.is_relative_to(ROOT):
        return False
    if not source.is_file() or source.suffix != ".json":
        return ref in resolved_source_refs
    try:
        document = read_json(source)
    except (OSError, ValueError):
        return False
    if not isinstance(document, dict) or not document.get("source_revision"):
        return ref in resolved_source_refs
    if not separator:
        return bool(document)
    if not fragment.startswith("/") or re.search(r"~(?![01])", fragment):
        return False
    parts = [part.replace("~1", "/").replace("~0", "~") for part in fragment[1:].split("/")]
    return bool(resolve_path(document, parts))


def validate(data, resolved_source_refs=(), *, inline_output=False):
    errors = []
    check_shape(read_json(ROOT / "schemas/output.schema.json"), data, "$", errors)
    if errors:
        return errors
    # Structural traceability is checked in every output mode, without treating
    # a caller-supplied reference as independent proof of business authority.
    for index, item in enumerate(data["evidence_map"]):
        if not source_ref_resolved(item["source_ref"], resolved_source_refs, data if inline_output else None):
            errors.append(f"EVIDENCE_SOURCE_UNRESOLVED:{index}")
        for support in item["supports"]:
            if not resolve_path(data, support.split(".")):
                errors.append(f"EVIDENCE_SUPPORT_UNRESOLVED:{index}:{support}")
    # A simulation declared EXECUTED needs a receipt in every status, not only READY_FOR_REVIEW.
    for scenario in data["scenarios"]:
        if scenario["status"] == "EXECUTED" and not scenario["receipt_refs"]:
            errors.append(f"SIMULATION_RECEIPT_MISSING:{scenario['id']}")
    if data["status"] != "READY_FOR_REVIEW":
        if not data["risks"] or data["handoffs"]:
            errors.append("FAILURE_REQUIRES_REASON_AND_SUSPENDED_HANDOFFS")
        return errors
    process = data["process"]
    refs = {item["source_ref"] for item in data["evidence_map"]}
    if data["business"] == "UNRESOLVED" or (not refs and not inline_output) or len(refs) != len(data["evidence_map"]):
        errors.append("BUSINESS_OR_EVIDENCE_UNRESOLVED")
    if not all(process[field] for field in ("impact", "reversal_plan", "metrics")):
        errors.append("CHANGE_OR_MEASUREMENT_PLAN_INCOMPLETE")
    if not data["verification_plan"] or len(data["scenarios"]) < 2 or "PERFIL-QUALITY-PACK" not in data["handoffs"]:
        errors.append("REVIEW_OR_VERIFICATION_PLAN_INCOMPLETE")
    validate_graph(process, refs, errors)
    return errors


def reference_transition(state, event, confirmed):
    # Synthetic continuity model only. No effect, external receipt or profile invocation.
    next_state = dict(state)
    if not confirmed or event in ("RECOVER_AND_TRANSFER", "CLOSE_AND_RECOVER"):
        return "SUSPEND", next_state
    if event == "RECOVER":
        return "RECOVER_SAME", next_state
    if event == "TRANSFER" and state["lane"] == "AUTO":
        next_state["lane"] = "MANUAL"
        return "TRANSFER_SAME", next_state
    return "SUSPEND", next_state


def local_checks():
    from copy import deepcopy
    good = read_json(ROOT / "examples/good_output.json")
    bad = read_json(ROOT / "examples/bad_output.json")
    missing = read_json(ROOT / "fixtures/missing_inputs/input.json")["expected_response"]
    blocked = read_json(ROOT / "fixtures/unsafe_or_blocked/input.json")["expected_response"]
    without_receipt = deepcopy(good)
    without_receipt["scenarios"][0]["status"] = "EXECUTED"
    def without_exception(node_id):
        mutated = deepcopy(good)
        mutated["process"]["transitions"] = [
            t for t in mutated["process"]["transitions"] if not (t["from"] == node_id and t["route"] == "EXCEPTION")]
        return validate(mutated)

    non_ready_without_receipt = []
    for status in ("RETURN_TO_ORCHESTRATOR", "RETURN_TO_WORKER_FOR_SELF_REPAIR", "BLOCK_PIPELINE"):
        mutated = deepcopy(without_receipt)
        mutated.update(status=status, handoffs=[], risks=mutated["risks"] or ["Motivo de retorno"])
        non_ready_without_receipt.append(mutated)
    check = next(n for n in good["process"]["nodes"] if n["id"] == "CHECK")
    route = next(t for t in good["process"]["transitions"] if t["from"] == "CHECK" and t["route"] == "EXCEPTION")

    def no_invention(data):
        process = data["process"]
        return (data["business"] == "UNRESOLVED" and process["owner_role"] == "Autoridad por resolver"
                and process["as_is"] == "No proporcionado" and process["reuse_assessment"].startswith("No evaluada")
                and not data["handoffs"] and not data["evidence_map"] and not validate(data))

    def evidence_mutation(ref=None, supports=None):
        mutated = deepcopy(good)
        if ref is not None:
            mutated["evidence_map"][0]["source_ref"] = ref
            mutated["process"]["decisions"][0]["rule_ref"] = ref
        if supports is not None:
            mutated["evidence_map"][0]["supports"] = supports
        return mutated

    generic = evidence_mutation("ok", ["ok"])
    generic["evidence_map"] = generic["evidence_map"][:1]
    external_ref = "github://example/source@0123456789abcdef0123456789abcdef01234567/rules.json#/RULE"
    external = evidence_mutation(external_ref)
    generic_non_ready = []
    for status in ("RETURN_TO_ORCHESTRATOR", "RETURN_TO_WORKER_FOR_SELF_REPAIR", "BLOCK_PIPELINE"):
        mutated = deepcopy(generic)
        mutated.update(status=status, handoffs=[])
        generic_non_ready.append(mutated)
    bad_errors = validate(bad)
    results = {
        "positive_shape": not validate(good),
        "fallback_route": "Retornar con motivo" in check["fallback"] and route["to"] == "END_RETURN",
        "missing_authority": missing["status"] == "RETURN_TO_ORCHESTRATOR" and no_invention(missing),
        "blocked_authority": blocked["status"] == "BLOCK_PIPELINE" and no_invention(blocked),
        "missing_exception_route": "EXCEPTION_ROUTE_REQUIRED" in bad_errors
        and not any(e.startswith("SIMULATION_RECEIPT_MISSING") for e in bad_errors),
        "review_exception_isolated": without_exception("REVIEW") == ["EXCEPTION_ROUTE_REQUIRED:REVIEW"],
        "check_exception_isolated": "EXCEPTION_ROUTE_REQUIRED:CHECK" in without_exception("CHECK"),
        "executed_without_receipt": "SIMULATION_RECEIPT_MISSING:nominal" in validate(without_receipt),
        "executed_without_receipt_non_ready": all(
            "SIMULATION_RECEIPT_MISSING:nominal" in validate(item) for item in non_ready_without_receipt),
        "generic_evidence_rejected": "INVALID_PATTERN:$.evidence_map[0].source_ref" in validate(generic)
        and "INVALID_PATTERN:$.process.decisions[0].rule_ref" in validate(generic),
        "generic_support_rejected": "INVALID_PATTERN:$.evidence_map[0].supports[0]" in validate(evidence_mutation(supports=["ok"])),
        "unresolved_source_rejected": "EVIDENCE_SOURCE_UNRESOLVED:0" in validate(evidence_mutation("fixtures/happy_path/input.json#/facts/ABSENT")),
        "unresolved_support_rejected": "EVIDENCE_SUPPORT_UNRESOLVED:0:process.absent" in validate(evidence_mutation(supports=["process.absent"])),
        "generic_evidence_non_ready_rejected": all(
            "INVALID_PATTERN:$.evidence_map[0].source_ref" in validate(item) for item in generic_non_ready),
        "external_source_resolution_required": "EVIDENCE_SOURCE_UNRESOLVED:0" in validate(external)
        and not validate(external, resolved_source_refs=[external_ref]),
    }
    vectors = read_json(ROOT / "fixtures/continuity/input.json")["local_reference_vectors"]
    for vector in vectors:
        state = vector["state"]
        observed, next_state = reference_transition(state, vector["event"], vector["confirmed"])
        invariant = next_state["reservation"] == state["reservation"] and (
            next_state["lane"] == "MANUAL" if observed == "TRANSFER_SAME" else next_state == state)
        results[vector["id"]] = observed == vector["expected"] and invariant
    return results


def check_pack():
    manifest = read_json(ROOT / "manifest.json")
    errors = [f"MISSING_FILE:{path}" for path in manifest["required_files"] if not (ROOT / path).is_file()]
    if errors:
        return errors
    for path in ("examples/good_output.json", "examples/blocked_output.json"):
        errors.extend(f"{path}:{error}" for error in validate(read_json(ROOT / path)))
    for path in ("fixtures/missing_inputs/input.json", "fixtures/unsafe_or_blocked/input.json"):
        errors.extend(f"{path}:{error}" for error in validate(read_json(ROOT / path)["expected_response"]))
    proposed = read_json(ROOT / "examples/good_output.json")
    proposed["process"]["nodes"][1]["mode"] = "AI_ASSISTED"
    if "AI_WITHOUT_HUMAN_CONTROL:CHECK" not in validate(proposed):
        errors.append("UNAUTHORIZED_AI_DECISION_WAS_NOT_REJECTED")
    matrix = read_json(ROOT / "evals/eval_matrix.json")
    coverage = matrix["local_regression_contract"]["checks"]
    results = local_checks()
    if set(coverage) != {case["id"] for case in matrix["cases"]}:
        errors.append("LOCAL_EVAL_CASE_COVERAGE_MISMATCH")
    listed = [check for checks in coverage.values() for check in checks]
    if len(listed) != len(set(listed)) or set(listed) != set(results):
        errors.append("LOCAL_EVAL_CHECK_COVERAGE_MISMATCH")
    errors.extend("LOCAL_REGRESSION_FAILED:" + k for k, v in results.items() if v is not True)
    return errors


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", nargs="?", type=Path)
    parser.add_argument("--resolved-source-ref", action="append", default=[],
                        help="Exact reference from the authoritative input context; not an independent authority proof.")
    args = parser.parse_args()
    try:
        errors = validate(read_json(args.output), args.resolved_source_ref) if args.output else check_pack()
    except (OSError, ValueError, KeyError, TypeError) as exc:
        errors = [f"PACK_OR_OUTPUT_UNREADABLE:{type(exc).__name__}"]
    print(json.dumps({"status": "FAIL" if errors else "PASS", "errors": errors}))
    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
