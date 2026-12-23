#!/usr/bin/env python3
import json
import hashlib
import re
import sys

from profile_output_shape_preflight_v1 import validate_shape
from pathlib import Path

CORE_FILES = {
    "SKILL.md",
    "README.md",
    "contracts/main_contract.md",
    "schemas/output.schema.json",
    "judges/score_rubric.md",
    "judges/mini_judge.md",
    "evals/eval_matrix.json",
    "handoffs/to_quality_pack.handoff.json",
    "examples/good_output.json",
    "examples/bad_output.json",
    "manifest.json",
}

TEXT_MINIMUMS = {
    "SKILL.md": 300,
    "contracts/main_contract.md": 350,
    "judges/score_rubric.md": 180,
    "judges/mini_judge.md": 160,
}

# "TODO" solo en mayúsculas y como palabra: en español "todo" y "método" son texto válido.
PLACEHOLDER_PATTERN = re.compile(r"\bTODO\b|(?i:\bTBD\b|PLACEHOLDER|LOREM IPSUM)")
GENERIC_ASSERTIONS = {"ok", "pass", "valid", "true", "yes", "expected", "works", "success"}



# Step 180 producer preflight. Native reviews the substance; this code only
# resolves obligations, binds observations to exact source bytes and detects
# deterministic inconsistencies. It does not execute any candidate code.
ROLE_CRITERIA = {
    "instructions": {
        "PURPOSE": "Purpose, inputs, owner and scope are explicit",
        "REASONING": "Reasoning trajectory resolves domain decisions rather than generic tasks",
        "FAILURE": "Output, failure routes and authority boundaries are explicit",
    },
    "contract": {
        "OBLIGATIONS": "Inputs, outputs and material obligations are defined",
        "OWNERSHIP": "Authority, permitted actions and consumer responsibility are bounded",
        "FAILURE": "Failure, ambiguity and missing evidence have actionable routes",
    },
    "schema": {
        "TYPING": "Required fields and closed domains are represented",
        "INVALID_OUTPUT": "Material invalid output is rejected by the schema or bound validator",
    },
    "evaluation": {
        "COVERAGE": "Cases trace to obligations and risks, including negative and boundary cases",
        "EXECUTABILITY": "Inputs, expected results and observable assertions are linked",
    },
    "judge": {
        "CRITERIA": "Applicable criteria identify evidence and expected patterns",
        "ADMISSION": "Acceptance, failure and overrides have explicit decision conditions",
    },
    "example": {
        "CONTRACT": "Example exercises the intended output mode and source-bound contract",
        "OBSERVABLE": "Behavior and expected acceptance or rejection are testable",
    },
    "fixture": {
        "INPUT": "Scenario supplies or deliberately withholds the inputs and authority it tests",
        "EXPECTED": "Expected behavior is linked to a concrete case and assertions",
    },
    "handoff": {
        "CONSUMER": "Consumer, input artifact and required context are explicit",
        "FAILURE": "Next action, failure routing and authority limits are actionable",
    },
    "validator": {
        "INVARIANTS": "Executable validation checks the material structural invariants",
        "NEGATIVES": "Negative and boundary behavior is testable without claiming semantic execution; where an evidence obligation applies across output modes, verify the actual rejection property in every applicable mode, including early returns and blocks",
    },
    "manifest": {
        "IDENTITY": "Identity, lifecycle and authority boundaries agree with the candidate",
        "INVENTORY": "Required artifacts resolve to actual files",
    },
    "reference": {
        "SOURCE": "Sources or decisions identify their origin and applicability",
        "TRACE": "Learnings map to material obligations, not just a bibliography",
    },
    "checklist": {
        "COVERAGE": "Checks derive from required obligations and risks",
        "ACTION": "A failed check identifies the required corrective action or controlling contract",
    },
    "overview": {
        "PURPOSE": "Purpose and scope agree with the canonical candidate",
        "NAVIGATION": "The reader can resolve the operative instructions and deliverable",
    },
    "extension": {
        "PURPOSE": "Domain extension has a necessary role in the selected pack",
        "INTEGRATION": "Its consumers, source, constraints or expected effect are traceable",
    },
}

def pack_item_role(path):
    if path == "SKILL.md":
        return "instructions"
    if path == "README.md":
        return "overview"
    if path == "manifest.json":
        return "manifest"
    root = path.split("/", 1)[0]
    return {
        "contracts": "contract", "schemas": "schema", "evals": "evaluation",
        "judges": "judge", "examples": "example", "fixtures": "fixture",
        "handoffs": "handoff", "adapters": "handoff", "validators": "validator",
        "references": "reference", "checklists": "checklist",
    }.get(root, "extension")

def git_blob_sha(content):
    raw = content.encode("utf-8")
    return hashlib.sha1(b"blob " + str(len(raw)).encode("ascii") + b"\0" + raw).hexdigest()

def explicit_acceptance(files, blocking):
    path = "judges/score_rubric.md" if "judges/score_rubric.md" in files else "judges/mini_judge.md"
    content = files.get(path)
    if not isinstance(content, str):
        blocking.append("PACK180_ACCEPTANCE_SOURCE_MISSING:" + path)
        return None
    lines = [line for line in content.splitlines() if line.startswith(("PASS_MIN_SCORE:", "PASS_VERDICTS:"))]
    if len(lines) != 1:
        blocking.append("PACK180_ACCEPTANCE_THRESHOLD_MISSING_OR_AMBIGUOUS:" + path)
        return None
    line = lines[0]
    numeric = re.fullmatch(r"PASS_MIN_SCORE: ([0-9]+(?:\.[0-9]+)?)/([0-9]+(?:\.[0-9]+)?)", line)
    valid = False
    if numeric:
        from decimal import Decimal
        score, scale = (Decimal(v) for v in numeric.groups())
        valid = 0 < score <= scale
    elif line.startswith("PASS_VERDICTS: "):
        try:
            verdicts = json.loads(line[len("PASS_VERDICTS: "):])
            valid = (
                isinstance(verdicts, list) and bool(verdicts)
                and all(isinstance(v, str) and re.fullmatch(r"[A-Z][A-Z0-9_]*", v)
                        and not re.search(r"FAIL|BLOCK|RETURN|REJECT|RESTRICTION|PENDING|UNQUALIFIED|^NOT_", v)
                        for v in verdicts)
                and len(set(verdicts)) == len(verdicts)
            )
        except (ValueError, TypeError):
            valid = False
    if not valid:
        blocking.append("PACK180_ACCEPTANCE_THRESHOLD_INVALID:" + path)
        return None
    return {"path": path, "content": content, "threshold_line": line}

# Candidate fragment: insert in the existing validate_candidate_depth.py.
# Pure data checks; no candidate code, model call, or official verdict.
def pack_example_quality_preflight(files, matrix, blocking):
    """Check declared step-190 example pairs, not semantic/native behavior."""
    import copy
    import json
    import re

    if "example_quality" not in matrix:
        return  # Historical packs: native review still required; never implicit PASS.
    rows = matrix["example_quality"]
    cases = matrix.get("cases")
    if not isinstance(rows, list) or not rows or not isinstance(cases, list):
        blocking.append("PACK190_EXAMPLE_CONTRACT_INVALID")
        return
    if any(not isinstance(c, dict) or not isinstance(c.get("id"), str) or not c["id"] for c in cases):
        blocking.append("PACK190_CASE_ID_INVALID")
        return
    case_map = {c["id"]: c for c in cases}
    if len(case_map) != len(cases):
        blocking.append("PACK190_CASE_ID_DUPLICATE")
        return

    def document(path):
        if not isinstance(path, str) or not isinstance(files.get(path), str):
            raise ValueError("unresolved document")
        return json.loads(files[path])

    def parts(pointer):
        if not isinstance(pointer, str) or not pointer.startswith("/") or re.search(r"~(?![01])", pointer):
            raise ValueError("invalid JSON pointer")
        return [p.replace("~1", "/").replace("~0", "~") for p in pointer[1:].split("/")]

    def key_for(value, key):
        if isinstance(value, list):
            if not re.fullmatch(r"0|[1-9][0-9]*", key):
                raise ValueError("invalid array index")
            return int(key)
        if not isinstance(value, dict):
            raise TypeError("not a container")
        return key

    def resolve(value, keys):
        for key in keys:
            value = value[key_for(value, key)]
        return value

    def same(a, b):
        # Canonical serialization distinguishes booleans from numbers recursively.
        return json.dumps(a, sort_keys=True, ensure_ascii=False) == json.dumps(b, sort_keys=True, ensure_ascii=False)

    def fail(code, cid):
        blocking.append("PACK190_" + code + ":" + str(cid))

    seen = set()
    kinds = set()
    for row in rows:
        if not isinstance(row, dict):
            fail("ROW_INVALID", "unknown")
            continue
        cid = row.get("case_id")
        if not isinstance(cid, str) or cid not in case_map or cid in seen:
            fail("CASE_BINDING_INVALID", cid)
            continue
        seen.add(cid)
        case = case_map[cid]
        kind = row.get("kind")
        expected = case.get("expected_status")
        if kind not in ("POSITIVE", "NEGATIVE_INPUT", "NEGATIVE_OUTPUT") or not isinstance(expected, str) or not expected:
            fail("KIND_OR_ORACLE_INVALID", cid)
            continue
        kinds.add(kind)
        if not isinstance(row.get("reviewer_disposition"), str) or row["reviewer_disposition"] != expected:
            fail("ORACLE_DRIFT", cid)
        # Status vocabulary comes from the case, not a universal score or hardcoded domain.
        # Native reviewer remains responsible for whether a disposition is truly negative.
        try:
            inp = row["input_ref"]
            out = row["output_ref"]
            if not isinstance(inp, str) or not inp.startswith("fixtures/") or not isinstance(out, str) or not out.startswith("examples/"):
                raise ValueError("bad locations")
            input_doc, output = document(inp), document(out)
            if not isinstance(input_doc, dict) or not isinstance(output, dict) or case.get("fixture") not in (inp, out):
                raise ValueError("case/input mismatch")
            if inp == out:
                raise ValueError("same artifact")
        except (ValueError, KeyError, TypeError, IndexError):
            fail("INPUT_OUTPUT_UNRESOLVED", cid)
            continue
        source = row.get("source")
        if (not isinstance(source, dict) or not isinstance(source.get("path"), str)
                or not isinstance(source.get("anchor"), str) or len(source["anchor"].strip()) < 12
                or not isinstance(files.get(source["path"]), str)
                or source["anchor"] not in files[source["path"]]):
            fail("SOURCE_ANCHOR_UNRESOLVED", cid)
        assertions = row.get("output_assertions")
        if not isinstance(assertions, list) or not assertions:
            fail("OBSERVABLE_ASSERTION_REQUIRED", cid)
        else:
            used = set()
            for assertion in assertions:
                try:
                    pointer = assertion["pointer"]
                    if pointer in used:
                        raise ValueError("duplicate pointer")
                    used.add(pointer)
                    if not same(resolve(output, parts(pointer)), assertion["equals"]):
                        raise ValueError("oracle mismatch")
                except (ValueError, KeyError, TypeError, IndexError):
                    fail("OUTPUT_ASSERTION_DRIFT", cid)
        if kind != "NEGATIVE_OUTPUT":
            try:
                if not same(resolve(output, parts(row["status_pointer"])), expected):
                    raise ValueError("status mismatch")
                # When the input fixture embeds an oracle, the delivered output must match it.
                if "expected_response" in input_doc and not same(input_doc["expected_response"], output):
                    raise ValueError("fixture response drift")
            except (ValueError, KeyError, TypeError, IndexError):
                fail("RESPONSE_VERDICT_DRIFT", cid)
            if "mutation" in row or "baseline_ref" in row:
                fail("UNEXPECTED_OUTPUT_MUTATION", cid)
        else:
            try:
                base_ref = row["baseline_ref"]
                if not isinstance(base_ref, str) or not base_ref.startswith("examples/") or base_ref == out:
                    raise ValueError("baseline missing")
                base = document(base_ref)
                mutation = row["mutation"]
                keys = parts(mutation["pointer"])
                target = copy.deepcopy(base)
                parent = resolve(target, keys[:-1])
                key = key_for(parent, keys[-1])
                if len(keys) == 1 and isinstance(parent[key], (dict, list)):
                    raise ValueError("top-level envelope mutation too broad")
                if len(keys) == 1 and mutation.get("op") == "replace" and isinstance(mutation.get("value"), (dict, list)):
                    raise ValueError("top-level envelope mutation too broad")
                if mutation["op"] == "remove":
                    del parent[key]
                elif mutation["op"] == "replace":
                    old = parent[key]
                    if same(old, mutation["value"]):
                        raise ValueError("no-op mutation")
                    parent[key] = mutation["value"]
                else:
                    raise ValueError("unsupported op")
                if not same(target, output) or same(base, output):
                    raise ValueError("additional or absent changes")
                # The control must be an accepted positive example for the same exact input.
                controls = [x for x in rows if isinstance(x, dict) and x.get("kind") == "POSITIVE"
                            and x.get("input_ref") == inp and x.get("output_ref") == base_ref]
                if not controls:
                    raise ValueError("unbound positive control")
            except (ValueError, KeyError, TypeError, IndexError):
                fail("NEGATIVE_NOT_ISOLATED", cid)
    if set(case_map) != seen:
        blocking.append("PACK190_EXAMPLE_CASE_COVERAGE_MISMATCH")
    if "POSITIVE" not in kinds or not kinds.intersection({"NEGATIVE_INPUT", "NEGATIVE_OUTPUT"}):
        blocking.append("PACK190_POSITIVE_NEGATIVE_REQUIRED")


def pack_simulation_receipt_regression_preflight(files, matrix, blocking):
    """Require declared negative coverage across output modes when the
    schema explicitly exposes EXECUTED scenarios with receipt_refs.

    This is a structural, source-bound coverage check, not execution of
    candidate code or a semantic verdict. Other representations of an
    unconditional evidence obligation remain subject to native review.
    """
    try:
        schema = json.loads(files.get("schemas/output.schema.json", "null"))
    except (TypeError, ValueError):
        return  # Existing schema preflight reports invalid JSON.
    if not isinstance(schema, dict):
        return
    def properties(node):
        value = node.get("properties") if isinstance(node, dict) else None
        return value if isinstance(value, dict) else {}
    def enum(node):
        value = node.get("enum") if isinstance(node, dict) else None
        return [v for v in value if isinstance(v, str)] if isinstance(value, list) else []
    def receipt_obligation(node):
        if isinstance(node, dict):
            fields = properties(node)
            receipt = fields.get("receipt_refs")
            if ("EXECUTED" in enum(fields.get("status")) and
                    isinstance(receipt, dict) and receipt.get("type") == "array"):
                return True
            return any(receipt_obligation(v) for v in node.values())
        return isinstance(node, list) and any(receipt_obligation(v) for v in node)
    modes = set(enum(properties(schema).get("status")))
    if "READY_FOR_REVIEW" not in modes or not receipt_obligation(schema):
        return
    non_ready = modes - {"READY_FOR_REVIEW"}
    if not non_ready:
        return
    contract = matrix.get("local_regression_contract") if isinstance(matrix, dict) else None
    if not isinstance(contract, dict):
        blocking.append("PACK180_SIMULATION_RECEIPT_REGRESSION_REQUIRED")
        return
    checks = contract.get("checks")
    props = contract.get("check_properties")
    runner = contract.get("runner")
    runner_text = files.get(runner) if isinstance(runner, str) else None
    cases = matrix.get("cases", [])
    case_ids = {c.get("id") for c in cases if isinstance(c, dict) and isinstance(c.get("id"), str)} if isinstance(cases, list) else set()
    if not isinstance(checks, dict) or not isinstance(props, dict) or not isinstance(runner_text, str):
        blocking.append("PACK180_SIMULATION_RECEIPT_REGRESSION_REQUIRED")
        return
    bound = {name for case, names in checks.items() if case in case_ids and isinstance(names, list)
             for name in names if isinstance(name, str)}
    covered = set()
    for name in bound:
        prop = props.get(name)
        if not isinstance(prop, dict):
            continue
        assertion, anchor = prop.get("assertion"), prop.get("runner_anchor")
        if (not isinstance(assertion, str) or not isinstance(anchor, str) or
                not anchor.strip() or anchor not in runner_text):
            continue
        # The property must describe the negative receipt condition, not
        # simply list output modes or a positive simulation. IDs and error
        # codes are not prescribed; the native reviewer checks the actual
        # mutation, implementation and oracle (including all early exits).
        if (not re.search(r"\bEXECUTED\b", assertion) or
                not re.search(r"\breceipt_refs\b", assertion) or
                not re.search(r"\b(?:sin|without|missing|empty|absent|ausente|ausencia|vac[ií]a?s?)\b",
                              assertion, re.IGNORECASE)):
            continue
        covered.update(mode for mode in non_ready
                       if re.search(r"(?<![A-Za-z0-9_])" + re.escape(mode) + r"(?![A-Za-z0-9_])", assertion))
    for mode in sorted(non_ready - covered):
        blocking.append("PACK180_SIMULATION_RECEIPT_NEGATIVE_MODE_UNCOVERED:" + mode)



def pack_return_fallback_regression_preflight(files, matrix, blocking):
    """Source-bound, per-node negative coverage for explicit graph examples.

    Only recognize explicit node/fallback/transition representations and
    affirmative return actions. Do not infer that every node needs an
    exception, prescribe a profile, node ID or error code, execute candidate
    code, or replace native review of the mutation and actual oracle.
    """
    obligations = set()

    def visit(value):
        if isinstance(value, dict):
            nodes, edges = value.get("nodes"), value.get("transitions")
            if (isinstance(nodes, list) and isinstance(edges, list)
                    and all(isinstance(e, dict) and {"from", "to", "route"} <= e.keys()
                            for e in edges)):
                for node in nodes:
                    if not isinstance(node, dict) or node.get("kind") in ("END", "TERMINAL"):
                        continue
                    ident, fallback = node.get("id"), node.get("fallback")
                    if (isinstance(ident, str) and ident.strip()
                            and isinstance(fallback, str)
                            and re.match(r"^\s*(?:retornar|retorno|devolver|return|send\s+back)\b",
                                         fallback, re.IGNORECASE)):
                        obligations.add(ident)
            for child in value.values():
                visit(child)
        elif isinstance(value, list):
            for child in value:
                visit(child)

    for path, raw in files.items():
        if not path.startswith("examples/") or not path.endswith(".json") or not isinstance(raw, str):
            continue
        try:
            visit(json.loads(raw))
        except ValueError:
            continue  # Existing example validation reports malformed JSON.
    if not obligations:
        return

    contract = matrix.get("local_regression_contract") if isinstance(matrix, dict) else None
    if not isinstance(contract, dict):
        contract = {}
    checks, props = contract.get("checks"), contract.get("check_properties")
    runner = contract.get("runner")
    runner_text = files.get(runner) if isinstance(runner, str) and runner.startswith("validators/") else None
    cases = matrix.get("cases", []) if isinstance(matrix, dict) else []
    case_ids = {c["id"] for c in cases if isinstance(c, dict) and isinstance(c.get("id"), str)} if isinstance(cases, list) else set()
    covered = set()

    def mentions(text, node):
        return re.search(r"(?<![\w-])" + re.escape(node) + r"(?![\w-])", text) is not None

    if isinstance(checks, dict) and isinstance(props, dict) and isinstance(runner_text, str):
        bound = {name for case, names in checks.items() if case in case_ids and isinstance(names, list)
                 for name in names if isinstance(name, str)}
        for name in bound:
            prop = props.get(name)
            if not isinstance(prop, dict):
                continue
            assertion, anchor = prop.get("assertion"), prop.get("runner_anchor")
            if (not isinstance(assertion, str) or not isinstance(anchor, str)
                    or not anchor.strip() or anchor not in runner_text):
                continue
            # An isolated negative must describe removal/absence of an exception,
            # not merely claim global route coverage or presence of a fallback.
            if not (re.search(r"\b(?:excepci[oó]n|exception)\b", assertion, re.IGNORECASE)
                    and re.search(r"\b(?:quitar|eliminar|remove|delete|omit|missing|without|sin|ausencia|absent)\b",
                                  assertion, re.IGNORECASE)
                    and re.search(r"\b(?:solo|s[oó]lo|[uú]nicamente|aislad[oa]|only|isolated|individually)\b",
                                  assertion, re.IGNORECASE)):
                continue
            targets = {node for node in obligations if mentions(anchor, node)}
            if len(targets) == 1:
                node = next(iter(targets))
                if mentions(assertion, node):
                    covered.add(node)
    for node in sorted(obligations - covered):
        blocking.append("PACK180_RETURN_FALLBACK_NEGATIVE_NODE_UNCOVERED:" + node)


def pack_regression_preflight(files, blocking):
    """Check explicit fixture oracles and local coverage, not native semantics.

    Existing packs without the new declaration retain their prior contract.
    The producer must introduce it for newly generated/updated packs where
    applicable. Never execute untrusted candidate code in this preflight.
    """
    def parsed(path):
        raw = files.get(path)
        try:
            return json.loads(raw) if isinstance(raw, str) else None
        except ValueError:
            return None

    matrix = parsed("evals/eval_matrix.json")
    pack_simulation_receipt_regression_preflight(files, matrix, blocking)
    pack_return_fallback_regression_preflight(files, matrix, blocking)
    if not isinstance(matrix, dict) or not isinstance(matrix.get("cases"), list):
        return
    pack_example_quality_preflight(files, matrix, blocking)
    cases = [c for c in matrix["cases"] if isinstance(c, dict)]
    for case in cases:
        fixture = parsed(case.get("fixture")) if isinstance(case.get("fixture"), str) else None
        if isinstance(fixture, dict) and isinstance(fixture.get("expected_response"), dict):
            expected = fixture["expected_response"].get("status")
            if isinstance(expected, str) and expected != case.get("expected_status"):
                blocking.append("PACK180_FIXTURE_VERDICT_DRIFT:" + str(case.get("id")))
    contract = matrix.get("local_regression_contract")
    if contract is None:
        return  # Legacy only; native producer evaluates applicability.
    if not isinstance(contract, dict):
        blocking.append("PACK180_LOCAL_REGRESSION_CONTRACT_INVALID")
        return
    runner = contract.get("runner")
    if not isinstance(runner, str) or runner not in files or not runner.startswith("validators/"):
        blocking.append("PACK180_LOCAL_RUNNER_NOT_DELIVERED")
    if contract.get("scope") != "STRUCTURAL_AND_LOCAL_REFERENCE_MODEL_ONLY":
        blocking.append("PACK180_LOCAL_SCOPE_INVALID")
    ids = [c.get("id") for c in cases]
    checks = contract.get("checks")
    if (not isinstance(checks, dict) or any(not isinstance(x, str) or not x for x in ids)
            or len(ids) != len(set(ids)) or set(checks) != set(ids)):
        blocking.append("PACK180_LOCAL_CASE_COVERAGE_MISMATCH")
    else:
        all_checks = []
        for cid, names in checks.items():
            if not isinstance(names, list) or not names or any(not isinstance(x, str) or not x for x in names):
                blocking.append("PACK180_LOCAL_CHECK_IDS_REQUIRED:" + cid)
            else:
                all_checks.extend(names)
        if len(all_checks) != len(set(all_checks)):
            blocking.append("PACK180_LOCAL_CHECK_ID_DUPLICATE")
        properties = contract.get("check_properties")
        if not isinstance(properties, dict) or set(properties) != set(all_checks):
            blocking.append("PACK180_LOCAL_PROPERTY_COVERAGE_MISMATCH")
        else:
            runner_text = files.get(runner) if isinstance(runner, str) else None
            for check_id, prop in properties.items():
                if (not isinstance(prop, dict)
                        or not isinstance(prop.get("assertion"), str)
                        or len(prop["assertion"].strip()) < 12
                        or not isinstance(prop.get("runner_anchor"), str)
                        or not prop["runner_anchor"].strip()):
                    blocking.append("PACK180_LOCAL_PROPERTY_INVALID:" + check_id)
                elif not isinstance(runner_text, str) or prop["runner_anchor"] not in runner_text:
                    blocking.append("PACK180_LOCAL_PROPERTY_ANCHOR_UNRESOLVED:" + check_id)
    assertions = contract.get("artifact_assertions")
    if not isinstance(assertions, list) or not assertions:
        blocking.append("PACK180_ARTIFACT_ORACLES_REQUIRED")
        return
    seen = set()
    for i, assertion in enumerate(assertions):
        if (not isinstance(assertion, dict) or not isinstance(assertion.get("path"), str)
                or not isinstance(assertion.get("pointer"), str) or "equals" not in assertion):
            blocking.append("PACK180_ARTIFACT_ORACLE_INVALID:" + str(i))
            continue
        path, pointer = assertion["path"], assertion["pointer"]
        tag = path + "#" + pointer
        if tag in seen:
            blocking.append("PACK180_ARTIFACT_ORACLE_DUPLICATE:" + tag)
            continue
        seen.add(tag)
        try:
            value = parsed(path)
            if value is None or not pointer.startswith("/"):
                raise ValueError(pointer)
            for part in pointer[1:].split("/"):
                if re.search(r"~(?![01])", part):
                    raise ValueError(part)
                key = part.replace("~1", "/").replace("~0", "~")
                if isinstance(value, list):
                    if not re.fullmatch(r"0|[1-9][0-9]*", key):
                        raise ValueError(key)
                    value = value[int(key)]
                elif isinstance(value, dict):
                    value = value[key]
                else:
                    raise TypeError(key)
            if type(value) is not type(assertion["equals"]) or value != assertion["equals"]:
                blocking.append("PACK180_ARTIFACT_ORACLE_DRIFT:" + tag)
        except (ValueError, KeyError, IndexError, TypeError):
            blocking.append("PACK180_ARTIFACT_ORACLE_UNRESOLVED:" + tag)


def pack_content_preflight(files, blocking):
    """Run before candidate freeze; no source publication or semantic verdict."""
    if not isinstance(files, dict):
        return
    for path, content in files.items():
        if (not isinstance(path, str) or not path or "\\" in path
                or any(part in ("", ".", "..") for part in path.split("/"))):
            blocking.append("PACK180_UNSAFE_PATH:" + str(path))
            continue
        if not isinstance(content, str) or not content.strip():
            blocking.append("PACK180_EMPTY_COMPONENT:" + path)
            continue
        if path.endswith(".json"):
            try:
                parsed = json.loads(content)
                if parsed in ({}, [], None, ""):
                    blocking.append("PACK180_EMPTY_JSON_COMPONENT:" + path)
            except ValueError:
                blocking.append("PACK180_INVALID_JSON_COMPONENT:" + path)
        elif not any(c.isalnum() for c in content):
            blocking.append("PACK180_EMPTY_COMPONENT:" + path)
    manifest = files.get("manifest.json")
    if isinstance(manifest, str):
        try:
            required = json.loads(manifest).get("required_files")
            if isinstance(required, list):
                for path in required:
                    if not isinstance(path, str) or path not in files:
                        blocking.append("PACK180_MANIFEST_FILE_NOT_DELIVERED:" + str(path))
        except (ValueError, AttributeError):
            pass  # Existing manifest validator reports malformed manifest.
    explicit_acceptance(files, blocking)
    pack_regression_preflight(files, blocking)

def meaningful(value, minimum):
    return (isinstance(value, str) and len(value.strip()) >= minimum
            and value.strip().lower() not in GENERIC_ASSERTIONS
            and any(c.isalnum() for c in value))

def _step180_source_plan(pack, design):
    """Build plan or validate a native assessment against canonical files.
    The full review remains local; the compact output uses the existing
    step 180 matrix. A successful result is NOT an independent semantic PASS.
    """
    blocking = []
    if not isinstance(pack, dict) or not isinstance(pack.get("files"), dict):
        return None, None, ["PACK180_FILES_REQUIRED"]
    files = pack["files"]
    pack_content_preflight(files, blocking)
    if not isinstance(design, dict) or not isinstance(design.get("files"), list):
        return None, None, blocking + ["PACK180_CANONICAL_DESIGN_REQUIRED"]
    revision = design.get("candidate_tree")
    if not isinstance(revision, str) or not re.fullmatch(r"[0-9a-f]{40}", revision):
        blocking.append("PACK180_CANDIDATE_REVISION_INVALID")
    expected = {}
    for entry in design["files"]:
        if not isinstance(entry, dict) or not isinstance(entry.get("path"), str):
            blocking.append("PACK180_CANONICAL_FILE_INVALID")
            continue
        path = entry["path"]
        if path in expected:
            blocking.append("PACK180_DUPLICATE_CANONICAL_FILE:" + path)
        expected[path] = entry.get("blob_sha")
    for path in sorted(set(files) ^ set(expected)):
        blocking.append("PACK180_INVENTORY_DRIFT:" + path)
    plan = []
    for path, sha in sorted(expected.items()):
        raw = files.get(path)
        if not isinstance(raw, str) or git_blob_sha(raw) != sha:
            blocking.append("PACK180_BLOB_MISMATCH:" + path)
            continue
        role = pack_item_role(path)
        plan.append({"path": path, "blob_sha": sha, "role": role,
                     "criteria": ROLE_CRITERIA[role], "source_line_count": len(raw.splitlines())})
    # Bound the native review workload without creating additional official steps.
    review_batches = [[{"path": item["path"], "blob_sha": item["blob_sha"]}
                       for item in plan[i:i + 5]] for i in range(0, len(plan), 5)]
    base = {"candidate_revision": revision, "source_inventory_count": len(expected),
            "plan": plan, "review_batches": review_batches,
            "semantic_quality_review": "NOT_EXECUTED",
            "native_semantic_review_independently_verified": False}
    return base, expected, blocking


def step180_review(pack, design, review=None, *, batch_paths=None):
    base, expected, blocking = _step180_source_plan(pack, design)
    if base is None:
        return {"status": "BLOCKED", "blocking_codes": blocking}
    return _step180_review_prepared(pack, base, expected, blocking, review, batch_paths)


def _step180_review_prepared(pack, base, expected, source_blocking, review, batch_paths=None):
    # Internal only: reuse the same already-bound immutable source map within
    # this invocation. Never accept a cached verdict from a caller.
    blocking = list(source_blocking)
    files = pack["files"]
    revision = base["candidate_revision"]
    plan = base["plan"]
    if review is None:
        return {**base, "status": "RETURN_TO_WORKER_FOR_SELF_REPAIR" if blocking else "NATIVE_REVIEW_REQUIRED",
                "blocking_codes": blocking}
    if not isinstance(review, dict) or review.get("candidate_revision") != revision:
        return {**base, "status": "BLOCKED", "blocking_codes": blocking + ["PACK180_REVIEW_REVISION_MISMATCH"]}
    execution = review.get("execution_id")
    if not isinstance(execution, str) or not execution.startswith("EXEC-"):
        blocking.append("PACK180_EXECUTION_REQUIRED")
    supplied = {}
    if not isinstance(review.get("items"), list):
        blocking.append("PACK180_REVIEW_ITEMS_REQUIRED")
    else:
        for row in review["items"]:
            if not isinstance(row, dict) or not isinstance(row.get("path"), str):
                blocking.append("PACK180_REVIEW_ITEM_INVALID")
                continue
            path = row["path"]
            if path in supplied:
                blocking.append("PACK180_DUPLICATE_REVIEW:" + path)
            supplied[path] = row
    review_paths = set(expected) if batch_paths is None else set(batch_paths)
    if batch_paths is not None and (not review_paths or len(review_paths) > 5 or not review_paths <= set(expected)):
        blocking.append("PACK180_BATCH_SELECTION_INVALID")
    for path in sorted(review_paths ^ set(supplied)):
        blocking.append("PACK180_REVIEW_COVERAGE:" + path)
    items, repairs = [], []
    all_findings = set()
    for target in plan:
        path, sha = target["path"], target["blob_sha"]
        if path not in review_paths:
            continue
        row = supplied.get(path)
        if row is None:
            continue
        before = len(blocking)
        if row.get("blob_sha") != sha:
            blocking.append("PACK180_REVIEW_BLOB_MISMATCH:" + path)
        criteria = target["criteria"]
        checks = row.get("checks")
        seen = set()
        excerpts, findings, locators = [], [], []
        limits = row.get("limitations", [])
        if not isinstance(limits, list) or any(not isinstance(v, str) for v in limits):
            blocking.append("PACK180_LIMITATIONS_INVALID:" + path)
            limits = []
        if not isinstance(checks, list):
            blocking.append("PACK180_CHECKS_REQUIRED:" + path)
            checks = []
        source_lines = files[path].splitlines()
        for check in checks:
            if not isinstance(check, dict):
                blocking.append("PACK180_CHECK_INVALID:" + path)
                continue
            cid = check.get("criterion_id")
            tag = path + ":" + str(cid)
            if not isinstance(cid, str) or cid not in criteria or cid in seen:
                blocking.append("PACK180_CHECK_ID_INVALID:" + tag)
                continue
            seen.add(cid)
            start, end = check.get("line_start"), check.get("line_end")
            if (type(start) is not int or type(end) is not int or not 1 <= start <= end <= len(source_lines)):
                blocking.append("PACK180_SOURCE_LOCATOR_INVALID:" + tag)
                continue
            observed = "\n".join(source_lines[start - 1:end])
            if observed != check.get("observed") or not meaningful(observed, 12):
                blocking.append("PACK180_OBSERVATION_NOT_IN_SOURCE:" + tag)
                continue
            finding = check.get("finding")
            if (not meaningful(finding, 20) or not meaningful(check.get("obligation_ref"), 8)
                    or not meaningful(check.get("expected_pattern"), 12)
                    or not meaningful(check.get("antipattern"), 12)):
                blocking.append("PACK180_NATIVE_REASONING_INCOMPLETE:" + tag)
                continue
            if finding.strip().casefold() in all_findings:
                blocking.append("PACK180_REUSED_FINDING:" + tag)
                continue
            all_findings.add(finding.strip().casefold())
            result = check.get("result")
            if result != "DEPTH_READY":
                blocking.append("PACK180_WEAK_CRITERION:" + tag)
                action = check.get("repair_action")
                if not meaningful(action, 20):
                    blocking.append("PACK180_REPAIR_ACTION_MISSING:" + tag)
                repairs.append({"path": path, "criterion_id": cid, "finding": finding,
                                "repair_action": action, "source_locator": f"L{start}-L{end}",
                                "previous_blob_sha": sha})
            excerpts.append(observed)
            findings.append(cid + ": " + finding)
            locators.append(f"{cid}:L{start}-L{end}")
        for missing in sorted(set(criteria) - seen):
            blocking.append("PACK180_MISSING_CRITERION:" + path + ":" + missing)
        items.append({"path": path, "blob_sha": sha, "criterion": "; ".join(criteria.values()),
                      "locator": "; ".join(locators), "observed": "\n".join(excerpts),
                      "finding": "; ".join(findings),
                      "review_status": "DEPTH_READY" if len(blocking) == before else "WEAK",
                      "limitations": limits})
    if batch_paths is not None:
        return {"status": "RETURN_TO_WORKER_FOR_SELF_REPAIR" if blocking else "STEP180_BATCH_VERIFIED",
                "blocking_codes": blocking, "repair_actions": repairs,
                "candidate_revision": revision, "execution_id": execution,
                "reviewed_paths": sorted(review_paths)}
    acceptance = explicit_acceptance(files, [])
    payload = {"execution_id": execution, "candidate_revision": revision,
               "review_mode": "NATIVE_SAME_CONTEXT", "items": items, "acceptance_source": acceptance}
    # The canonical transport has a 44,000 JSON-character evidence cap.
    # Do not truncate or invent a smaller receipt if the review cannot fit.
    if len(json.dumps({"pack_items_have_depth_matrix": payload}, ensure_ascii=False, separators=(",", ":"))) > 42000:
        blocking.append("PACK180_EXISTING_TRANSPORT_CAPACITY_EXCEEDED")
    return {**base, "status": "RETURN_TO_WORKER_FOR_SELF_REPAIR" if blocking else "STEP180_EVIDENCE_PREPARED",
            "blocking_codes": blocking, "repair_actions": repairs,
            "pack_items_have_depth_matrix": payload if not blocking else None}




def step180_review_batches(pack, design, execution_id, load_batch, trace):
    """Verify bounded native reviews and consolidate through the existing gate."""
    revision = design.get("candidate_tree") if isinstance(design, dict) else None
    def log(event, **details):
        trace({"event": event, "step_id": "pack_internal_depth_validation",
               "execution_id": execution_id, "candidate_revision": revision, **details})
    # This is the actual local reviewer invocation, not proof of an upstream dispatch.
    log("STARTED", stage="local_batch_validation")
    def failed(stage, codes, **details):
        log("ERROR", stage=stage, blocking_codes=codes, **details)
        return {"status": "RETURN_TO_WORKER_FOR_SELF_REPAIR", "blocking_codes": codes,
                "pack_items_have_depth_matrix": None}
    # Freeze the in-memory source mapping; no repeated whole-pack preflight
    # or Git/remote read for each batch. String contents are immutable.
    if isinstance(pack, dict) and isinstance(pack.get("files"), dict):
        pack = {**pack, "files": dict(pack["files"])}
    base, expected, source_blocking = _step180_source_plan(pack, design)
    if base is None or source_blocking:
        return failed("plan", source_blocking or ["PACK180_PLAN_INVALID"])
    plan = base
    combined = []
    for index, batch in enumerate(plan["review_batches"], 1):
        paths = [item["path"] for item in batch]
        try:
            review = load_batch(index)
        except (OSError, ValueError, TypeError) as exc:
            return failed("batch_input", ["PACK180_BATCH_INPUT_ERROR:" + type(exc).__name__],
                          batch=index, paths=paths, error=str(exc))
        if not isinstance(review, dict) or review.get("execution_id") != execution_id:
            return failed("batch_identity", ["PACK180_BATCH_EXECUTION_MISMATCH"], batch=index, paths=paths)
        checked = _step180_review_prepared(pack, base, expected, source_blocking, review, paths)
        if checked["status"] != "STEP180_BATCH_VERIFIED":
            return failed("batch_review", checked.get("blocking_codes", ["PACK180_BATCH_INVALID"]),
                          batch=index, paths=paths)
        combined.extend(review["items"])
    result = _step180_review_prepared(pack, base, expected, source_blocking,
                            {"execution_id": execution_id, "candidate_revision": revision, "items": combined})
    if result["status"] != "STEP180_EVIDENCE_PREPARED":
        log("ERROR", stage="final_consolidation", blocking_codes=result.get("blocking_codes", []))
    return result


def step180_repair_compare(before_pack, before_design, after_pack, after_design, repair):
    """Verify a native repair in the same producer, without changing the ledger.

    This is a before/after structural receipt, not a cognitive verdict or a
    permission to replace a frozen candidate. All historical evidence remains.
    """
    errors = []
    old = step180_review(before_pack, before_design)
    new = step180_review(after_pack, after_design)
    result = {"status": "RETURN_TO_WORKER_FOR_SELF_REPAIR",
              "before_revision": old.get("candidate_revision"),
              "after_revision": new.get("candidate_revision"),
              "before_blocking_codes": old.get("blocking_codes", []),
              "after_blocking_codes": new.get("blocking_codes", []),
              "changed_files": [], "semantic_quality_review": "NOT_EXECUTED",
              "native_semantic_review_required": True,
              "official_step180_pass": False, "rebind_authorized": False,
              "source_publication_authorized": False}
    if not isinstance(repair, dict):
        result["blocking_codes"] = ["PACK180_REPAIR_PLAN_REQUIRED"]
        return result
    if repair.get("base_candidate_tree") != result["before_revision"]:
        errors.append("PACK180_REPAIR_BASE_DRIFT")
    if not result["after_revision"] or result["after_revision"] == result["before_revision"]:
        errors.append("PACK180_REPAIR_NEW_REVISION_REQUIRED")
    old_codes = result["before_blocking_codes"]
    targets = repair.get("repair_codes")
    if (not isinstance(targets, list) or not targets
            or any(not isinstance(code, str) or code not in old_codes for code in targets)):
        errors.append("PACK180_REPAIR_ORIGINAL_FAILURE_NOT_REPRODUCED")
        targets = []
    # Structural repair comparison must not be used to conceal unrelated errors
    # in inventory/source identity, or any remaining original/new defects.
    if not old_codes or old.get("status") != "RETURN_TO_WORKER_FOR_SELF_REPAIR":
        errors.append("PACK180_REPAIR_BEFORE_NOT_BLOCKED")
    if new.get("status") != "NATIVE_REVIEW_REQUIRED" or result["after_blocking_codes"]:
        errors.append("PACK180_REPAIR_AFTER_STILL_BLOCKED")
    if any(code in result["after_blocking_codes"] for code in targets):
        errors.append("PACK180_REPAIR_TARGET_NOT_RESOLVED")
    old_files = before_pack.get("files") if isinstance(before_pack, dict) else None
    new_files = after_pack.get("files") if isinstance(after_pack, dict) else None
    changes = repair.get("changes")
    if not isinstance(old_files, dict) or not isinstance(new_files, dict) or not isinstance(changes, list) or not changes:
        errors.append("PACK180_REPAIR_FILES_REQUIRED")
    else:
        if set(old_files) != set(new_files):
            errors.append("PACK180_REPAIR_INVENTORY_CHANGED")
        actual = {path for path in set(old_files) & set(new_files) if old_files[path] != new_files[path]}
        declared = {}
        for item in changes:
            if not isinstance(item, dict) or not isinstance(item.get("path"), str):
                errors.append("PACK180_REPAIR_INVALID_ITEM")
                continue
            path = item["path"]
            if path in declared:
                errors.append("PACK180_REPAIR_DUPLICATE_FILE:" + path)
            declared[path] = item
        if not actual or actual != set(declared):
            errors.append("PACK180_REPAIR_CHANGE_SCOPE_DRIFT")
        for path, item in sorted(declared.items()):
            old_raw, new_raw = old_files.get(path), new_files.get(path)
            if not isinstance(old_raw, str) or not isinstance(new_raw, str):
                errors.append("PACK180_REPAIR_FILE_NOT_RESOLVED:" + path)
                continue
            old_sha, new_sha = git_blob_sha(old_raw), git_blob_sha(new_raw)
            if (old_sha != item.get("previous_blob_sha") or new_sha != item.get("expected_new_blob_sha")
                    or old_sha == new_sha or not meaningful(item.get("reason"), 20)):
                errors.append("PACK180_REPAIR_HASH_OR_REASON_INVALID:" + path)
            result["changed_files"].append({"path": path, "previous_blob_sha": old_sha,
                                            "new_blob_sha": new_sha, "reason": item.get("reason")})
        # Any extra structural defect in either inventory blocks comparison.
        identity_errors = ("PACK180_BLOB_MISMATCH", "PACK180_INVENTORY_DRIFT", "PACK180_DUPLICATE_CANONICAL_FILE",
                           "PACK180_CANONICAL_FILE_INVALID", "PACK180_CANDIDATE_REVISION_INVALID")
        if any(code.startswith(identity_errors) for code in old_codes):
            errors.append("PACK180_REPAIR_BEFORE_IDENTITY_INVALID")
        if len(old.get("plan", [])) != len(old_files) or len(new.get("plan", [])) != len(new_files):
            errors.append("PACK180_REPAIR_SOURCE_COVERAGE_INCOMPLETE")
    result["blocking_codes"] = errors
    if not errors:
        result["status"] = "TARGETED_STRUCTURAL_REPAIR_VERIFIED"
    return result


def parse_json_text(files, path, blocking):
    raw = files.get(path)
    if not isinstance(raw, str) or not raw.strip():
        blocking.append(f"MISSING_OR_EMPTY:{path}")
        return None
    try:
        return json.loads(raw)
    except Exception as exc:
        blocking.append(f"INVALID_JSON:{path}:{exc}")
        return None


def has_any(text, words):
    low = text.lower()
    return any(word in low for word in words)


def markdown_headings(text):
    return [
        re.sub(r"\s+", " ", match.group(1).strip().lower())
        for match in re.finditer(r"^\s*#{1,6}\s+(.+?)\s*$", text, re.MULTILINE)
    ]


def heading_group_present(headings, options):
    return any(any(option in heading for option in options) for heading in headings)


def validate_text_contract(files, path, minimum, keyword_groups, heading_groups, blocking):
    raw = files.get(path)
    if not isinstance(raw, str) or not raw.strip():
        blocking.append(f"MISSING_OR_EMPTY:{path}")
        return
    if len(raw.strip()) < minimum:
        blocking.append(f"UNDERDEVELOPED_TEXT:{path}")
    if PLACEHOLDER_PATTERN.search(raw):
        blocking.append(f"PLACEHOLDER_CONTENT:{path}")
    for code, words in keyword_groups:
        if not has_any(raw, words):
            blocking.append(f"{code}:{path}")
    headings = markdown_headings(raw)
    for code, options in heading_groups:
        if not heading_group_present(headings, options):
            blocking.append(f"{code}:{path}")


def authority_evidence_present(evidence_map):
    for item in evidence_map:
        if not isinstance(item, dict):
            continue
        ref = str(item.get("source_ref", "")).strip().lower()
        supports = " ".join(str(v).lower() for v in item.get("supports", []) if isinstance(v, str))
        if (
            ref.startswith(("ekb://", "lf://authority/", "supabase://", "github://"))
            or "act-" in ref
            or "authority" in ref
            or "authority" in supports
            or "governance" in supports
        ):
            return True
    return False


def validate_evidence_schema(schema, blocking):
    properties = schema.get("properties")
    if not isinstance(properties, dict):
        return
    evidence_spec = properties.get("evidence_map")
    if not isinstance(evidence_spec, dict) or evidence_spec.get("type") != "array":
        blocking.append("OUTPUT_SCHEMA_EVIDENCE_MAP_MUST_BE_ARRAY")
        return
    items = evidence_spec.get("items")
    if not isinstance(items, dict) or items.get("type") != "object":
        blocking.append("OUTPUT_SCHEMA_EVIDENCE_ITEM_MUST_BE_OBJECT")
        return
    required = set(items.get("required", []))
    if not {"source_ref", "supports"} <= required:
        blocking.append("OUTPUT_SCHEMA_EVIDENCE_REQUIRED_FIELDS_MISSING")
    item_props = items.get("properties")
    if not isinstance(item_props, dict):
        blocking.append("OUTPUT_SCHEMA_EVIDENCE_PROPERTIES_MISSING")
        return
    source_ref = item_props.get("source_ref")
    supports = item_props.get("supports")
    if not isinstance(source_ref, dict) or source_ref.get("type") != "string" or source_ref.get("minLength", 0) < 1:
        blocking.append("OUTPUT_SCHEMA_SOURCE_REF_NOT_STRICT")
    if not isinstance(supports, dict) or supports.get("type") != "array" or supports.get("minItems", 0) < 1:
        blocking.append("OUTPUT_SCHEMA_SUPPORTS_NOT_STRICT")


def validate_candidate(pack):
    blocking = []
    warnings = []

    if not isinstance(pack, dict):
        return ["CANDIDATE_NOT_OBJECT"], warnings

    if pack.get("artifact_type") != "PROFILE_PACK_CANDIDATE":
        blocking.append("ARTIFACT_TYPE_INVALID")
    if not isinstance(pack.get("profile_pack_id"), str) or not pack.get("profile_pack_id", "").strip():
        blocking.append("PROFILE_PACK_ID_MISSING")
    if not isinstance(pack.get("source_authority"), str) or not pack.get("source_authority", "").strip():
        blocking.append("SOURCE_AUTHORITY_MISSING")
    if pack.get("document_status") != "CANDIDATO":
        blocking.append("DOCUMENT_STATUS_MUST_BE_CANDIDATO")
    if pack.get("operational_status") != "READ_ONLY":
        blocking.append("OPERATIONAL_STATUS_MUST_BE_READ_ONLY")
    if pack.get("runtime_enabled") is not False:
        blocking.append("RUNTIME_ENABLED_MUST_BE_FALSE")
    if pack.get("runtime") not in (None, "NO_HABILITADO"):
        blocking.append("RUNTIME_MUST_BE_NO_HABILITADO")
    if pack.get("automatic_impact") not in ("BLOQUEADO", "BLOCKED"):
        blocking.append("AUTOMATIC_IMPACT_MUST_BE_BLOCKED")
    if pack.get("production_authorization") not in (None, False):
        blocking.append("PRODUCTION_AUTHORIZATION_MUST_BE_FALSE")
    if not isinstance(pack.get("exposes_user_facing_output"), bool):
        blocking.append("EXPOSES_USER_FACING_OUTPUT_MUST_BE_BOOLEAN")

    evidence_map = pack.get("evidence_map")
    if not isinstance(evidence_map, list) or not evidence_map:
        blocking.append("EVIDENCE_MAP_REQUIRED")
    else:
        for idx, item in enumerate(evidence_map):
            if not isinstance(item, dict):
                blocking.append(f"EVIDENCE_ITEM_INVALID:{idx}")
                continue
            ref = item.get("source_ref")
            if not isinstance(ref, str) or not ref.strip():
                blocking.append(f"EVIDENCE_SOURCE_REF_MISSING:{idx}")
            supports = item.get("supports")
            if not isinstance(supports, list) or not supports:
                blocking.append(f"EVIDENCE_SUPPORTS_MISSING:{idx}")
            elif any(not isinstance(value, str) or len(value.strip()) < 4 for value in supports):
                blocking.append(f"EVIDENCE_SUPPORTS_WEAK:{idx}")
        if not authority_evidence_present(evidence_map):
            blocking.append("SOURCE_AUTHORITY_NOT_EVIDENCED")

    files = pack.get("files")
    if not isinstance(files, dict):
        blocking.append("CANDIDATE_FILES_MISSING")
        return blocking, warnings

    pack_content_preflight(files, blocking)

    for path in sorted(CORE_FILES):
        if path not in files or not isinstance(files.get(path), str) or not files.get(path, "").strip():
            blocking.append(f"CORE_FILE_MISSING_OR_EMPTY:{path}")

    validate_text_contract(
        files,
        "SKILL.md",
        TEXT_MINIMUMS["SKILL.md"],
        [
            ("SKILL_ROLE_MISSING", ("role", "purpose")),
            ("SKILL_INPUTS_MISSING", ("input", "source authority", "source")),
            ("SKILL_TRAJECTORY_MISSING", ("workflow", "route", "trajectory", "steps")),
            ("SKILL_FAILURE_BEHAVIOR_MISSING", ("failure", "block", "return")),
            ("SKILL_AUTHORITY_LIMITS_MISSING", ("limit", "must not", "cannot", "forbidden")),
        ],
        [
            ("SKILL_ROLE_SECTION_MISSING", ("role", "purpose")),
            ("SKILL_INPUT_SECTION_MISSING", ("input", "required input")),
            ("SKILL_ROUTE_SECTION_MISSING", ("route", "workflow", "trajectory", "steps")),
            ("SKILL_FAILURE_SECTION_MISSING", ("failure", "blocking")),
            ("SKILL_LIMITS_SECTION_MISSING", ("authority limit", "limits", "boundaries")),
        ],
        blocking,
    )
    validate_text_contract(
        files,
        "contracts/main_contract.md",
        TEXT_MINIMUMS["contracts/main_contract.md"],
        [
            ("CONTRACT_INPUTS_MISSING", ("input contract", "required input", "inputs")),
            ("CONTRACT_EVIDENCE_MISSING", ("evidence", "source ref", "source authority")),
            ("CONTRACT_SCOPE_MISSING", ("scope", "may decide", "must not", "forbidden")),
            ("CONTRACT_FAILURE_ROUTING_MISSING", ("failure", "reject", "block", "return")),
            ("CONTRACT_OUTPUT_MISSING", ("output", "decision", "result")),
        ],
        [
            ("CONTRACT_INPUT_SECTION_MISSING", ("input contract", "inputs")),
            ("CONTRACT_SCOPE_SECTION_MISSING", ("decision scope", "scope")),
            ("CONTRACT_EVIDENCE_SECTION_MISSING", ("evidence contract", "evidence")),
            ("CONTRACT_FAILURE_SECTION_MISSING", ("failure routing", "failure")),
            ("CONTRACT_OUTPUT_SECTION_MISSING", ("output contract", "output")),
            ("CONTRACT_LIMITS_SECTION_MISSING", ("authority limit", "limits", "boundaries")),
        ],
        blocking,
    )
    validate_text_contract(
        files,
        "judges/score_rubric.md",
        TEXT_MINIMUMS["judges/score_rubric.md"],
        [
            ("RUBRIC_PASS_MISSING", ("pass", "ready")),
            ("RUBRIC_FAIL_MISSING", ("fail", "block", "return")),
            ("RUBRIC_EVIDENCE_MISSING", ("evidence", "source")),
        ],
        [
            ("RUBRIC_PASS_SECTION_MISSING", ("pass", "ready")),
            ("RUBRIC_FAIL_SECTION_MISSING", ("return", "fail", "block")),
        ],
        blocking,
    )
    validate_text_contract(
        files,
        "judges/mini_judge.md",
        TEXT_MINIMUMS["judges/mini_judge.md"],
        [
            ("MINI_JUDGE_SOURCE_MISSING", ("source", "authority", "evidence")),
            ("MINI_JUDGE_FAILURE_MISSING", ("block", "return", "fail")),
            ("MINI_JUDGE_OUTPUT_MISSING", ("output", "artifact", "result")),
        ],
        [],
        blocking,
    )
    mini_judge = files.get("judges/mini_judge.md", "")
    numbered_checks = re.findall(r"^\s*\d+\.\s+\S+", mini_judge, re.MULTILINE)
    if len(numbered_checks) < 4:
        blocking.append("MINI_JUDGE_INSUFFICIENT_DECISION_CHECKS")

    manifest = parse_json_text(files, "manifest.json", blocking)
    if manifest is not None:
        if manifest.get("profile_pack_id") != pack.get("profile_pack_id"):
            blocking.append("MANIFEST_PROFILE_PACK_ID_MISMATCH")
        if manifest.get("operation") != "CREACION_PERFIL_LF":
            blocking.append("MANIFEST_OPERATION_INVALID")
        if manifest.get("document_status") != "CANDIDATO":
            blocking.append("MANIFEST_DOCUMENT_STATUS_INVALID")
        if manifest.get("operational_status") != "READ_ONLY":
            blocking.append("MANIFEST_OPERATIONAL_STATUS_INVALID")
        if manifest.get("runtime") != "NO_HABILITADO":
            blocking.append("MANIFEST_RUNTIME_INVALID")
        if manifest.get("automatic_impact") != "BLOQUEADO":
            blocking.append("MANIFEST_AUTOMATIC_IMPACT_INVALID")
        declared = manifest.get("required_files")
        required_files = set()
        if not isinstance(declared, list) or any(not isinstance(path, str) or not path.strip() for path in declared):
            blocking.append("MANIFEST_REQUIRED_FILES_INVALID")
        else:
            required_files = set(declared)
            if len(required_files) != len(declared):
                blocking.append("MANIFEST_REQUIRED_FILES_DUPLICATE")
            for path in sorted(required_files):
                if not isinstance(files.get(path), str) or not files[path].strip():
                    blocking.append(f"MANIFEST_REQUIRED_FILE_NOT_MATERIALIZED:{path}")
        for path in sorted(CORE_FILES - required_files):
            blocking.append(f"MANIFEST_REQUIRED_FILE_NOT_DECLARED:{path}")

    schema = parse_json_text(files, "schemas/output.schema.json", blocking)
    if schema is not None:
        if schema.get("type") != "object":
            blocking.append("OUTPUT_SCHEMA_TYPE_MUST_BE_OBJECT")
        if schema.get("additionalProperties") is not False:
            blocking.append("OUTPUT_SCHEMA_ADDITIONAL_PROPERTIES_MUST_BE_FALSE")
        properties = schema.get("properties")
        required = schema.get("required")
        if not isinstance(properties, dict) or not properties:
            blocking.append("OUTPUT_SCHEMA_PROPERTIES_REQUIRED")
        if not isinstance(required, list) or not required:
            blocking.append("OUTPUT_SCHEMA_REQUIRED_FIELDS_REQUIRED")
        if isinstance(properties, dict) and isinstance(required, list):
            for field in required:
                if field not in properties:
                    blocking.append(f"OUTPUT_SCHEMA_REQUIRED_PROPERTY_UNDEFINED:{field}")
            typed = sum(
                1
                for spec in properties.values()
                if isinstance(spec, dict) and any(k in spec for k in ("type", "enum", "const", "oneOf", "anyOf", "allOf"))
            )
            if typed < max(1, len(properties) // 2):
                blocking.append("OUTPUT_SCHEMA_INSUFFICIENTLY_TYPED")
            status_spec = properties.get("status")
            if not isinstance(status_spec, dict) or not any(k in status_spec for k in ("enum", "const", "oneOf")):
                blocking.append("OUTPUT_SCHEMA_STATUS_NOT_CLOSED")
        validate_evidence_schema(schema, blocking)
        if pack.get("exposes_user_facing_output") is True:
            if not isinstance(properties, dict) or "user_payload" not in properties or "internal_envelope" not in properties:
                blocking.append("USER_INTERNAL_OUTPUT_BOUNDARY_MISSING")
            else:
                for name in ("user_payload", "internal_envelope"):
                    spec = properties.get(name)
                    if not isinstance(spec, dict) or spec.get("type") != "object":
                        blocking.append(f"USER_INTERNAL_BOUNDARY_NOT_TYPED:{name}")
            contract_text = files.get("contracts/main_contract.md", "")
            if "user_payload" not in contract_text or "internal_envelope" not in contract_text:
                blocking.append("USER_INTERNAL_CONTRACT_BOUNDARY_MISSING")

    # Creation and evolution share the same source-based shape preflight.
    # Do not infer from the presence of a schema that a sample obeys its
    # required fields, enums or explicit authority. This is NOT semantic PASS.
    positive_sample = parse_json_text(files, "examples/good_output.json", blocking)
    if schema is not None and positive_sample is not None:
        shape = validate_shape(schema, positive_sample)
        for issue in shape["blocking_codes"]:
            blocking.append("GOOD_OUTPUT_CONTRACT_DRIFT:" + issue["path"] + ":" + issue["code"])
    # An intentionally bad semantic example may validly be schema-correct.
    # It is not a positive sample, so do not require it to validate as good.

    evals = parse_json_text(files, "evals/eval_matrix.json", blocking)
    if evals is not None:
        cases = evals.get("cases")
        if not isinstance(cases, list) or len(cases) < 4:
            blocking.append("EVAL_MINIMUM_CASES_NOT_MET")
        else:
            positive = 0
            negative = 0
            seen = set()
            for idx, case in enumerate(cases):
                if not isinstance(case, dict):
                    blocking.append(f"EVAL_CASE_INVALID:{idx}")
                    continue
                cid = case.get("id")
                if not isinstance(cid, str) or not cid:
                    blocking.append(f"EVAL_CASE_ID_MISSING:{idx}")
                elif cid in seen:
                    blocking.append(f"EVAL_CASE_DUPLICATE:{cid}")
                else:
                    seen.add(cid)
                fixture = case.get("fixture")
                if not isinstance(fixture, str) or fixture not in files:
                    blocking.append(f"EVAL_FIXTURE_NOT_DELIVERED:{cid}:{fixture}")
                expected = case.get("expected_status")
                if not isinstance(expected, str) or not expected:
                    blocking.append(f"EVAL_EXPECTED_STATUS_MISSING:{cid}")
                else:
                    upper = expected.upper()
                    if any(token in upper for token in ("BLOCK", "FAIL", "RETURN", "REJECT")):
                        negative += 1
                    else:
                        positive += 1
                assertions = case.get("assertions")
                if not isinstance(assertions, list) or not assertions:
                    blocking.append(f"EVAL_ASSERTIONS_REQUIRED:{cid}")
                else:
                    for assertion in assertions:
                        if (
                            not isinstance(assertion, str)
                            or len(assertion.strip()) < 5
                            or assertion.strip().lower() in GENERIC_ASSERTIONS
                        ):
                            blocking.append(f"EVAL_ASSERTION_NOT_BEHAVIORAL:{cid}")
                            break
            if positive < 1:
                blocking.append("EVAL_POSITIVE_CASE_REQUIRED")
            if negative < 2:
                blocking.append("EVAL_NEGATIVE_CASES_REQUIRED")

    handoff = parse_json_text(files, "handoffs/to_quality_pack.handoff.json", blocking)
    if handoff is not None:
        target = handoff.get("to") or handoff.get("target_profile")
        if not isinstance(target, str) or not target.strip():
            blocking.append("HANDOFF_TARGET_MISSING")
        if not (handoff.get("requires_artifact") is True or handoff.get("artifact_identity_required") is True):
            blocking.append("HANDOFF_ARTIFACT_IDENTITY_NOT_REQUIRED")
        context = handoff.get("required_receiver_context") or handoff.get("required_evidence")
        if not isinstance(context, list) or not context:
            blocking.append("HANDOFF_REQUIRED_CONTEXT_MISSING")
        else:
            exact_context = {value for value in context if isinstance(value, str)}
            required_context = {
                "deliverable_artifact_ref",
                "main_contract_ref",
                "output_schema_ref",
                "evidence_map",
                "score_rubric_ref",
                "blocking_codes",
                "remaining_risks",
            }
            for missing in sorted(required_context - exact_context):
                blocking.append(f"HANDOFF_REQUIRED_CONTEXT_ITEM_MISSING:{missing}")
        failure_routing = handoff.get("failure_routing")
        if not isinstance(failure_routing, dict) or not failure_routing:
            blocking.append("HANDOFF_FAILURE_ROUTING_REQUIRED")
        else:
            keys = " ".join(str(k).lower() for k in failure_routing)
            if "artifact" not in keys:
                blocking.append("HANDOFF_FAILURE_ARTIFACT_ROUTE_MISSING")
            if not any(token in keys for token in ("evidence", "depth", "context", "incomplete")):
                blocking.append("HANDOFF_FAILURE_REPAIR_ROUTE_MISSING")
            if not any(token in keys for token in ("authority", "safety", "governance")):
                blocking.append("HANDOFF_FAILURE_AUTHORITY_ROUTE_MISSING")
        if not isinstance(handoff.get("next_gate"), str) or not handoff.get("next_gate"):
            blocking.append("HANDOFF_NEXT_GATE_MISSING")

    if not blocking:
        warnings.append("DETERMINISTIC_DEPTH_GATE_IS_NOT_SEMANTIC_QUALITY_APPROVAL")
        warnings.append("INDEPENDENT_SEMANTIC_REVIEW_REMAINS_REQUIRED")

    return blocking, warnings


def validate_file(path):
    try:
        pack = json.loads(Path(path).read_text(encoding="utf-8"))
    except Exception as exc:
        return {
            "status": "RETURN_TO_WORKER_FOR_SELF_REPAIR",
            "blocking_codes": [f"CANDIDATE_READ_ERROR:{exc}"],
            "warnings": [],
        }
    blocking, warnings = validate_candidate(pack)
    return {
        "status": "DEPTH_READY_FOR_SEMANTIC_REVIEW" if not blocking else "RETURN_TO_WORKER_FOR_SELF_REPAIR",
        "validation_scope": "DETERMINISTIC_DEPTH_ONLY",
        "semantic_quality_review": "NOT_EXECUTED",
        "blocking_codes": blocking,
        "warnings": warnings,
    }


def self_test(root):
    root = Path(root)
    negative = root / "fixtures/handoff_outcome/candidate_pack.json"
    positive = root / "fixtures/semantic_depth/positive_candidate_pack.json"
    failures = []
    import io
    import unittest
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from test_pack_regression_preflight import Regression
    regression = unittest.TextTestRunner(stream=io.StringIO()).run(
        unittest.defaultTestLoader.loadTestsFromTestCase(Regression))
    if not regression.wasSuccessful():
        failures.append("PACK180_CAUSAL_REGRESSION_SELF_TEST_FAILED")
    neg_result = validate_file(negative)
    pos_result = validate_file(positive)
    if neg_result["status"] != "RETURN_TO_WORKER_FOR_SELF_REPAIR":
        failures.append("HISTORICAL_STUB_PACK_WAS_NOT_REJECTED")
    if pos_result["status"] != "DEPTH_READY_FOR_SEMANTIC_REVIEW":
        failures.append("POSITIVE_DEPTH_PACK_DID_NOT_PASS")

    try:
        creator_schema = json.loads((root / "schemas/output.schema.json").read_text(encoding="utf-8"))
        depth_spec = creator_schema.get("properties", {}).get("depth_gate")
        if not isinstance(depth_spec, dict):
            failures.append("PROFILE_CREATOR_OUTPUT_SCHEMA_DEPTH_GATE_MISSING")
        schema_text = json.dumps(creator_schema, sort_keys=True)
        if "DEPTH_READY_FOR_SEMANTIC_REVIEW" not in schema_text:
            failures.append("PROFILE_CREATOR_OUTPUT_SCHEMA_DEPTH_STATUS_MISSING")
        conditional_text = json.dumps(creator_schema.get("allOf", []), sort_keys=True)
        if "depth_gate" not in conditional_text:
            failures.append("PROFILE_PACK_CREATED_DOES_NOT_REQUIRE_DEPTH_GATE")
    except Exception as exc:
        failures.append(f"PROFILE_CREATOR_OUTPUT_SCHEMA_READ_ERROR:{exc}")

    try:
        good = json.loads((root / "examples/good_output.json").read_text(encoding="utf-8"))
        if good.get("status") != "PROFILE_PACK_CREATED":
            failures.append("GOOD_OUTPUT_STATUS_INVALID")
        depth_gate = good.get("depth_gate")
        if not isinstance(depth_gate, dict) or depth_gate.get("status") != "DEPTH_READY_FOR_SEMANTIC_REVIEW":
            failures.append("GOOD_OUTPUT_DEPTH_GATE_INVALID")
        if good.get("deliverable_artifact_ref") != "fixtures/semantic_depth/positive_candidate_pack.json":
            failures.append("GOOD_OUTPUT_NOT_BOUND_TO_POSITIVE_DEPTH_FIXTURE")
    except Exception as exc:
        failures.append(f"GOOD_OUTPUT_READ_ERROR:{exc}")

    try:
        skill_text = (root / "SKILL.md").read_text(encoding="utf-8")
        contract_text = (root / "contracts/main_contract.md").read_text(encoding="utf-8")
        for label, body in (("SKILL", skill_text), ("CONTRACT", contract_text)):
            if "validate_candidate_depth.py" not in body:
                failures.append(f"{label}_DEPTH_VALIDATOR_BINDING_MISSING")
            if "DEPTH_READY_FOR_SEMANTIC_REVIEW" not in body:
                failures.append(f"{label}_DEPTH_STATUS_MISSING")
            if "independent semantic" not in body.lower():
                failures.append(f"{label}_INDEPENDENT_SEMANTIC_BOUNDARY_MISSING")
    except Exception as exc:
        failures.append(f"CREATOR_CONTRACT_READ_ERROR:{exc}")

    try:
        creator_handoff = json.loads((root / "handoffs/to_quality_pack.handoff.json").read_text(encoding="utf-8"))
        context = creator_handoff.get("required_receiver_context", [])
        if "depth_gate" not in context:
            failures.append("CREATOR_HANDOFF_DEPTH_GATE_CONTEXT_MISSING")
        if creator_handoff.get("next_gate") != "SEMANTIC_QUALITY_REVIEW":
            failures.append("CREATOR_HANDOFF_NEXT_GATE_NOT_SEMANTIC_REVIEW")
    except Exception as exc:
        failures.append(f"CREATOR_HANDOFF_READ_ERROR:{exc}")

    try:
        creator_evals = json.loads((root / "evals/eval_matrix.json").read_text(encoding="utf-8"))
        ids = {case.get("id") for case in creator_evals.get("cases", []) if isinstance(case, dict)}
        if "semantic_stub_pack_rejected" not in ids:
            failures.append("SEMANTIC_STUB_REGRESSION_CASE_MISSING")
        if "semantic_depth_positive_pack" not in ids:
            failures.append("SEMANTIC_DEPTH_POSITIVE_CASE_MISSING")
    except Exception as exc:
        failures.append(f"CREATOR_EVAL_MATRIX_READ_ERROR:{exc}")

    return {
        "status": "PASS" if not failures else "FAIL",
        "validation_scope": "DETERMINISTIC_DEPTH_SELF_TEST",
        "historical_stub_status": neg_result["status"],
        "historical_stub_blocking_codes": neg_result["blocking_codes"],
        "positive_status": pos_result["status"],
        "positive_blocking_codes": pos_result["blocking_codes"],
        "blocking_codes": failures,
        "semantic_quality_review": "NOT_EXECUTED",
    }


def main():
    if len(sys.argv) >= 2 and sys.argv[1] == "--step180-batches":
        if len(sys.argv) != 6:
            print("usage: validate_candidate_depth.py --step180-batches <candidate.json> <canonical_design.json> <review_directory> <execution_id>", file=sys.stderr)
            return 2
        directory = Path(sys.argv[4])
        execution_id = sys.argv[5]
        def trace(event):
            with (directory / "step180-debug.jsonl").open("a", encoding="utf-8") as stream:
                stream.write(json.dumps(event, ensure_ascii=False) + "\n")
        try:
            pack, design = [json.loads(Path(name).read_text(encoding="utf-8")) for name in sys.argv[2:4]]
            result = step180_review_batches(pack, design, execution_id,
                lambda index: json.loads((directory / f"batch_{index:03d}.json").read_text(encoding="utf-8")), trace)
        except (OSError, ValueError, TypeError) as exc:
            event = {"event": "ERROR", "step_id": "pack_internal_depth_validation",
                     "execution_id": execution_id, "stage": "local_input_or_trace", "error": str(exc)}
            print(json.dumps(event, ensure_ascii=False), file=sys.stderr)
            try:
                trace(event)
            except OSError:
                pass
            result = {"status": "BLOCKED", "blocking_codes": ["PACK180_BATCH_INPUT_ERROR:" + type(exc).__name__]}
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return 0 if result["status"] == "STEP180_EVIDENCE_PREPARED" else 1
    if len(sys.argv) >= 2 and sys.argv[1] == "--step180-repair":
        if len(sys.argv) != 7:
            print("usage: validate_candidate_depth.py --step180-repair <before_pack.json> <before_design.json> <after_pack.json> <after_design.json> <repair.json>", file=sys.stderr)
            return 2
        try:
            inputs = [json.loads(Path(name).read_text(encoding="utf-8")) for name in sys.argv[2:]]
            result = step180_repair_compare(*inputs)
        except (OSError, ValueError, TypeError) as exc:
            result = {"status": "BLOCKED", "blocking_codes": ["PACK180_REPAIR_INPUT_ERROR:" + type(exc).__name__]}
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return 0 if result["status"] == "TARGETED_STRUCTURAL_REPAIR_VERIFIED" else 1
    if len(sys.argv) >= 2 and sys.argv[1] == "--step180":
        if len(sys.argv) not in (4, 5):
            print("usage: validate_candidate_depth.py --step180 <candidate.json> <canonical_design.json> [native_review.json]", file=sys.stderr)
            return 2
        try:
            inputs = [json.loads(Path(name).read_text(encoding="utf-8")) for name in sys.argv[2:]]
            result = step180_review(*inputs)
        except (OSError, ValueError, TypeError) as exc:
            result = {"status": "BLOCKED", "blocking_codes": ["PACK180_INPUT_ERROR:" + type(exc).__name__]}
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return 0 if result["status"] in ("NATIVE_REVIEW_REQUIRED", "STEP180_EVIDENCE_PREPARED") else 1
    if len(sys.argv) >= 2 and sys.argv[1] == "--self-test":
        root = Path(sys.argv[2]) if len(sys.argv) >= 3 else Path.cwd()
        result = self_test(root)
        print(json.dumps(result, indent=2))
        return 0 if result["status"] == "PASS" else 1
    if len(sys.argv) < 2:
        print("usage: validate_candidate_depth.py <candidate.json> | --self-test <profile_creator_root>", file=sys.stderr)
        return 2
    result = validate_file(Path(sys.argv[1]))
    print(json.dumps(result, indent=2))
    return 0 if result["status"] == "DEPTH_READY_FOR_SEMANTIC_REVIEW" else 1


if __name__ == "__main__":
    raise SystemExit(main())
