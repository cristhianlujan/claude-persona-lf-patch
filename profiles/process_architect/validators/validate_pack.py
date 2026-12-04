#!/usr/bin/env python3
"""Check the candidate output shape and the functional graph."""

import argparse
import json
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
        if value.keys() != fields.keys():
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


def validate(data):
    errors = []
    check_shape(read_json(ROOT / "schemas/output.schema.json"), data, "$", errors)
    if errors:
        return errors
    if data["status"] != "READY_FOR_REVIEW":
        if not data["risks"] or data["handoffs"]:
            errors.append("FAILURE_REQUIRES_REASON_AND_SUSPENDED_HANDOFFS")
        return errors
    process = data["process"]
    refs = {item["source_ref"] for item in data["evidence_map"]}
    if data["business"] == "UNRESOLVED" or not refs or len(refs) != len(data["evidence_map"]):
        errors.append("BUSINESS_OR_EVIDENCE_UNRESOLVED")
    if not all(process[field] for field in ("impact", "reversal_plan", "metrics")):
        errors.append("CHANGE_OR_MEASUREMENT_PLAN_INCOMPLETE")
    if not data["verification_plan"] or len(data["scenarios"]) < 2 or "PERFIL-QUALITY-PACK" not in data["handoffs"]:
        errors.append("REVIEW_OR_VERIFICATION_PLAN_INCOMPLETE")
    validate_graph(process, refs, errors)
    for scenario in data["scenarios"]:
        if scenario["status"] == "EXECUTED" and not scenario["receipt_refs"]:
            errors.append(f"SIMULATION_RECEIPT_MISSING:{scenario['id']}")
    return errors


def check_pack():
    manifest = read_json(ROOT / "manifest.json")
    errors = [f"MISSING_FILE:{path}" for path in manifest["required_files"] if not (ROOT / path).is_file()]
    if errors:
        return errors
    for path in ("examples/good_output.json", "examples/blocked_output.json"):
        errors.extend(f"{path}:{error}" for error in validate(read_json(ROOT / path)))
    for path in ("fixtures/missing_inputs/input.json", "fixtures/unsafe_or_blocked/input.json"):
        errors.extend(f"{path}:{error}" for error in validate(read_json(ROOT / path)["expected_response"]))
    negative = validate(read_json(ROOT / "examples/bad_output.json"))
    for expected in ("EXCEPTION_ROUTE_REQUIRED", "SIMULATION_RECEIPT_MISSING:nominal"):
        if expected not in negative:
            errors.append(f"NEGATIVE_WAS_NOT_REJECTED:{expected}")
    proposed = read_json(ROOT / "examples/good_output.json")
    proposed["process"]["nodes"][1]["mode"] = "AI_ASSISTED"
    if "AI_WITHOUT_HUMAN_CONTROL:CHECK" not in validate(proposed):
        errors.append("UNAUTHORIZED_AI_DECISION_WAS_NOT_REJECTED")
    return errors


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", nargs="?", type=Path)
    args = parser.parse_args()
    try:
        errors = validate(read_json(args.output)) if args.output else check_pack()
    except (OSError, ValueError, KeyError, TypeError) as exc:
        errors = [f"PACK_OR_OUTPUT_UNREADABLE:{type(exc).__name__}"]
    print(json.dumps({"status": "FAIL" if errors else "PASS", "errors": errors}))
    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
