#!/usr/bin/env python3
from __future__ import annotations

import ast
import hashlib
import json
import re
import sys
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent))
import s26_adversarial_suite as adversarial  # noqa: E402  (trusted sibling module)

BASELINE_REL = Path("skills/profile_creator/contracts/s26_profile_baseline_v1.json")
RUNTIME_BINDING_REL = Path("contracts/runtime_binding.json")
PROFILE_SLUG_RE = re.compile(r"^[a-z0-9][a-z0-9_]{0,79}$")
PROFILE_CODE_RE = re.compile(r"^[A-Z0-9][A-Z0-9_-]{0,119}$")


def _load_json(path: Path) -> dict[str, Any]:
    value = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(value, dict):
        raise ValueError(f"JSON_ROOT_NOT_OBJECT:{path}")
    return value


def _safe_profile_path(profile_dir: Path, raw: object, *, code: str) -> Path:
    if not isinstance(raw, str) or not raw or raw.startswith("/"):
        raise ValueError(code)
    rel = Path(raw)
    if ".." in rel.parts:
        raise ValueError(code)
    resolved = (profile_dir / rel).resolve()
    try:
        resolved.relative_to(profile_dir.resolve())
    except ValueError as exc:
        raise ValueError(code) from exc
    return resolved


def _model_context_chars(repo_root: Path, profile_dir: Path, model_context: dict[str, Any]) -> tuple[int, int]:
    """Characters the profile loads always, and in the worst case with every conditional source and section."""
    sections: dict[str, int] = {}
    current = None
    for line in (profile_dir / "SKILL.md").read_text(encoding="utf-8").splitlines(keepends=True):
        if line.startswith("## "):
            current = line[3:].strip()
        if current is not None:
            sections[current] = sections.get(current, 0) + len(line)

    def size(names: set[str], refs: set[str]) -> int:
        files = [repo_root / ref for ref in refs if isinstance(ref, str) and not ref.endswith("/SKILL.md")]
        return sum(sections.get(n, 0) for n in names) + sum(len(f.read_text(encoding="utf-8")) for f in files if f.is_file())

    names = set(model_context["source_projection"]["include_sections"])
    refs = set(model_context.get("required_source_refs") or [])
    always = size(names, refs)
    for rule in model_context.get("conditional_sections") or []:
        names.update(rule["include_sections"])
        refs.add(rule["when_source_ref"])
    return always, size(names, refs)


def _declares_callable(path: Path, callable_name: object) -> bool:
    """Read-only structural callable check. Never imports or executes target profile code."""
    if not path.is_file() or not isinstance(callable_name, str) or not callable_name:
        return False
    try:
        tree = ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
    except (OSError, UnicodeDecodeError, SyntaxError):
        return False
    return any(isinstance(node, ast.FunctionDef) and node.name == callable_name for node in tree.body)


_SKILL_SCHEMA_REF_RE = re.compile(r"schemas/([A-Za-z0-9_.-]+\.schema\.json)")


def _pack_schema_authority(root: Path, files: list[str]) -> dict[str, Any] | None:
    """Corroborate a declared inventory, never select a runtime mode or run pack code."""
    def read(rel: str) -> str:
        path = root / rel
        if path.resolve() != root.resolve() / rel or not path.is_file():
            raise ValueError(rel)
        return path.read_text(encoding="utf-8")

    def inventory(items: list[str]) -> bool:
        if not isinstance(items, list) or not all(isinstance(p, str) for p in items):
            return False
        return (sorted(p for p in items if p.endswith(".schema.json")) == paths
                and {"SKILL.md", "contracts/main_contract.md", "validators/validate_pack.py"} <= set(items))

    paths = ["schemas/" + name for name in files]
    try:
        manifest = json.loads(read("manifest.json"))
        if (manifest.get("schema_version") != "lf-profile-pack-manifest/v1"
                or manifest.get("profile_slug") != root.name or not inventory(manifest.get("files"))):
            return None
        tree = ast.parse(read("validators/validate_pack.py"))
        literals = {}
        for name in ("REQUIRED", "STATUSES"):
            writes = [n for n in ast.walk(tree) if isinstance(n, ast.Name)
                      and isinstance(n.ctx, ast.Store) and n.id == name]
            if len(writes) != 1:
                return None
            assignment = next(n for n in tree.body if isinstance(n, ast.Assign) and n.targets == writes)
            literals[name] = ast.literal_eval(assignment.value)
        if not inventory(literals["REQUIRED"]):
            return None
        statuses = literals["STATUSES"]
        if not isinstance(statuses, set) or not statuses or not all(isinstance(v, str) for v in statuses):
            return None
        for rel in ("SKILL.md", "contracts/main_contract.md"):
            tokens = set(re.findall(r"\b[A-Z][A-Z0-9_]+\b", read(rel)))
            if not statuses <= tokens:
                return None
        # Every schema must actually require a decision declared by both sources.
        covered = set()
        for rel in paths:
            schema = json.loads(read(rel))
            if schema.get("type") != "object" or not isinstance(schema.get("required"), list):
                return None
            matches = []
            for key in schema["required"]:
                field = schema["properties"][key]
                if "enum" in field and "const" in field:
                    return None
                values = field.get("enum", [field.get("const")])
                if isinstance(values, list) and values and set(values) <= statuses:
                    matches.append(set(values))
            if len(matches) != 1:
                return None
            covered.update(matches[0])
        if covered != statuses:
            return None
    except (OSError, ValueError, TypeError, SyntaxError, AttributeError, KeyError, StopIteration, RecursionError):
        return None
    return {"status": "DERIVED_FROM_PACK", "schemas": files,
            "source": "manifest.json + validators/validate_pack.py + SKILL.md + contracts/main_contract.md",
            "requires_semantic_confirmation": True}


def schema_authority_derivation(profile_dir: Path) -> dict[str, Any] | None:
    """Derive the schema inventory from exact skill references or corroborated pack declarations.

    A partial or conflicting skill inventory never falls back to the pack.

    Deterministic and conservative: no binding, several schemas and no runtime_output.schema.json normally
    block (the binding is the thing a write would create). When the SKILL.md of the profile references every
    schema file under schemas/ and nothing else, the schema set is declared by the source itself, so the
    binding may be authored in the candidate. Which schema is the default and the mode mapping are NOT
    proven here; the semantic judge must still confirm them (`authority_resolution_valid`).
    """
    schema_dir = profile_dir / "schemas"
    skill = profile_dir / "SKILL.md"
    if not schema_dir.is_dir() or not skill.is_file():
        return None
    files = sorted(f.name for f in schema_dir.glob("*.schema.json"))
    if len(files) < 2:
        return None
    try:
        refs = sorted(set(_SKILL_SCHEMA_REF_RE.findall(skill.read_text(encoding="utf-8"))))
    except (OSError, UnicodeDecodeError):
        return None
    if not refs:
        return _pack_schema_authority(profile_dir, files)
    if refs != files:
        return None
    return {"status": "DERIVED_FROM_SKILL", "schemas": files, "source": "SKILL.md",
            "requires_semantic_confirmation": True}



def dimension_answers_state(profile_dir: Path, profile_slug: str, binding: Any) -> tuple[bool, str]:
    listed = json.loads((Path(__file__).resolve().parents[1] / "kit/dimension_answers.json").read_text(encoding="utf-8"))["profiles"]
    if profile_slug not in listed:
        return True, "NOT_ASSIGNED"
    try:
        refs = [binding["runtime_schema"]["default"], *listed[profile_slug]]
        for ref in refs:
            if "dimension_answers" not in json.loads((profile_dir / ref).read_text(encoding="utf-8"))["properties"]:
                return False, "DIMENSION_ANSWERS_NOT_DECLARED"
        sections = binding["model_context"]["source_projection"]["include_sections"]
        text = (profile_dir / "SKILL.md").read_text(encoding="utf-8")
    except (OSError, KeyError, TypeError, ValueError):
        return False, "DIMENSION_ANSWERS_UNREADABLE"
    sent = [part for part in re.split(r"(?m)^(?=## )", text) if part.split("\n", 1)[0][3:].strip() in sections]
    return (True, "PASS") if any("dimension_answers" in part for part in sent) else (False, "DIMENSION_ANSWERS_NOT_EXPLAINED")


def evaluate(repo_root: Path, profile_slug: str, seed: str | None = None, dynamic: bool = True) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    baseline = _load_json(repo_root / BASELINE_REL)
    profiles_root = (repo_root / "profiles").resolve()
    raw_profile_dir = repo_root / "profiles" / profile_slug
    dimensions: dict[str, dict[str, Any]] = {}
    repairs: list[dict[str, Any]] = []
    blockers: list[str] = []

    def set_dim(dim: str, passed: bool, code: str, evidence: Any = None, repair: str | None = None, authority_required: bool = False) -> None:
        dimensions[dim] = {"pass": bool(passed), "code": code, "evidence": evidence}
        if not passed and repair:
            item = {"action": repair, "dimension": dim, "authority_required": authority_required}
            if item not in repairs:
                repairs.append(item)
        if not passed and authority_required:
            blockers.append(code)

    invalid_target = None
    if not PROFILE_SLUG_RE.fullmatch(profile_slug):
        invalid_target = "PROFILE_TARGET_INVALID"
    elif raw_profile_dir.is_symlink():
        invalid_target = "PROFILE_TARGET_SYMLINK_FORBIDDEN"
    else:
        profile_dir = raw_profile_dir.resolve()
        try:
            profile_dir.relative_to(profiles_root)
        except ValueError:
            invalid_target = "PROFILE_TARGET_PATH_ESCAPE"
        if invalid_target is None and not profile_dir.is_dir():
            invalid_target = "PROFILE_TARGET_INVALID"

    if invalid_target is not None:
        return {
            "schema": "S26_PROFILE_BASELINE_EVALUATION_V1", "profile_slug": profile_slug,
            "decision": "BLOCKED_AUTHORITY_REQUIRED", "score": 0, "required": len(baseline["dimensions"]),
            "dimensions": {}, "repair_actions": [], "blocking_codes": [invalid_target],
            "automatic_impact_authorized": False, "runtime_activation_authorized": False,
            "target_code_execution_performed": False,
        }

    profile_dir = raw_profile_dir.resolve()
    skill = profile_dir / "SKILL.md"
    set_dim("B01_PROFILE_IDENTITY", skill.is_file(), "PASS" if skill.is_file() else "SKILL_MISSING",
            str(skill.relative_to(repo_root)) if skill.is_file() else None, "MATERIALIZE_PROFILE_SKILL", True)

    route_sources = []
    for candidate in [skill, *sorted((profile_dir / "contracts").glob("*.md"))]:
        if candidate.is_file() and "ACTUALIZACION_PERFIL_LF" in candidate.read_text(encoding="utf-8"):
            route_sources.append(str(candidate.relative_to(repo_root)))
    update_route = bool(route_sources)
    set_dim("B02_UPDATE_GOVERNANCE", update_route, "PASS" if update_route else "UPDATE_ROUTE_NOT_DECLARED",
            route_sources if update_route else None, "DECLARE_GOVERNED_UPDATE_ROUTE")

    binding_path = profile_dir / RUNTIME_BINDING_REL
    binding: dict[str, Any] | None = None
    try:
        if binding_path.is_file():
            binding = _load_json(binding_path)
    except Exception:
        binding = None
    valid_binding = bool(
        binding
        and binding.get("schema") == "LF_PROFILE_RUNTIME_BINDING_V1"
        and binding.get("profile_slug") == profile_slug
        and PROFILE_CODE_RE.fullmatch(str(binding.get("profile_code") or ""))
    )
    set_dim("B03_RUNTIME_BINDING", valid_binding, "PASS" if valid_binding else "RUNTIME_BINDING_MISSING_OR_INVALID",
            str(binding_path.relative_to(repo_root)) if valid_binding else None, "MATERIALIZE_RUNTIME_BINDING")

    schema_pass = False
    schema_evidence = None
    validator_pass = False
    validator_evidence = None
    semantic_pass = False
    semantic_evidence = None
    gov = binding.get("governance") if isinstance(binding, dict) else None

    if valid_binding and isinstance(binding, dict):
        rs = binding.get("runtime_schema")
        default = rs.get("default") if isinstance(rs, dict) else None
        modes = rs.get("output_modes") if isinstance(rs, dict) else None
        try:
            schema_root = (profile_dir / "schemas").resolve()
            schema_path = _safe_profile_path(profile_dir, default, code="RUNTIME_SCHEMA_PATH_INVALID")
            schema_path.relative_to(schema_root)
            schema_obj = _load_json(schema_path)
            schema_pass = isinstance(modes, dict) and bool(schema_obj)
            if schema_pass:
                for mode, raw in modes.items():
                    mode_path = _safe_profile_path(profile_dir, raw, code="RUNTIME_MODE_SCHEMA_PATH_INVALID")
                    mode_path.relative_to(schema_root)
                    if not isinstance(mode, str) or not mode or not mode_path.is_file():
                        schema_pass = False
                        break
            schema_evidence = str(schema_path.relative_to(repo_root)) if schema_pass else None
        except Exception:
            schema_pass = False

        cv = binding.get("canonical_validator")
        if isinstance(cv, dict):
            try:
                vp = _safe_profile_path(profile_dir, cv.get("path"), code="CANONICAL_VALIDATOR_PATH_INVALID")
                validator_pass = _declares_callable(vp, cv.get("callable"))
                validator_evidence = str(vp.relative_to(repo_root)) if validator_pass else None
            except Exception:
                validator_pass = False

        su = binding.get("semantic_utility")
        if isinstance(su, dict):
            try:
                sp = _safe_profile_path(profile_dir, su.get("path"), code="SEMANTIC_UTILITY_PATH_INVALID")
                semantic_pass = _declares_callable(sp, su.get("callable"))
                semantic_evidence = str(sp.relative_to(repo_root)) if semantic_pass else None
            except Exception:
                semantic_pass = False

    schema_files = list((profile_dir / "schemas").glob("*.schema.json")) if (profile_dir / "schemas").is_dir() else []
    schema_count = len(schema_files)
    explicit_runtime = (profile_dir / "schemas/runtime_output.schema.json").is_file()
    schema_authority_required = (not valid_binding) and schema_count > 1 and not explicit_runtime
    authority_derivation = schema_authority_derivation(profile_dir) if schema_authority_required else None
    if authority_derivation is not None:
        schema_authority_required = False
    schema_code = (
        "PASS" if schema_pass else
        "RUNTIME_SCHEMA_EXPLICIT_BINDING_REQUIRED" if schema_authority_required else
        "RUNTIME_SCHEMA_BINDING_DERIVED_FROM_PACK" if (authority_derivation or {}).get("status") == "DERIVED_FROM_PACK" else
        "RUNTIME_SCHEMA_BINDING_DERIVED_FROM_SKILL" if authority_derivation is not None else
        "RUNTIME_SCHEMA_DESCRIPTOR_MISSING_EXPLICIT_RUNTIME_OUTPUT_AVAILABLE" if explicit_runtime else
        "RUNTIME_SCHEMA_NOT_BOUND"
    )
    set_dim("B04_RUNTIME_SCHEMA", schema_pass, schema_code, schema_evidence, "BIND_CANONICAL_RUNTIME_SCHEMA", schema_authority_required)
    set_dim("B05_CANONICAL_VALIDATOR", validator_pass, "PASS" if validator_pass else "CANONICAL_VALIDATOR_NOT_BOUND",
            validator_evidence, "MATERIALIZE_CANONICAL_RUNTIME_VALIDATOR_ADAPTER")
    set_dim("B06_SEMANTIC_UTILITY_FLOOR", semantic_pass, "PASS" if semantic_pass else "SEMANTIC_UTILITY_NOT_BOUND",
            semantic_evidence, "MATERIALIZE_PROFILE_SEMANTIC_UTILITY")

    ci = (profile_dir / "validators/validate_pack.py").is_file()
    set_dim("B07_CI_PACK_VALIDATOR", ci, "PASS" if ci else "PROFILE_CI_VALIDATOR_NOT_DISCOVERABLE",
            "validators/validate_pack.py" if ci else None, "MATERIALIZE_GENERIC_PROFILE_PACK_ENTRYPOINT")

    sf = isinstance(gov, dict) and gov.get("source_first_required") is True and gov.get("schema_invention_allowed") is False
    set_dim("B08_SOURCE_FIRST_NO_INVENTION", sf, "PASS" if sf else "SOURCE_FIRST_NO_INVENTION_NOT_BOUND",
            gov if sf else None, "BIND_SOURCE_FIRST_NO_INVENTION")
    fc = isinstance(gov, dict) and gov.get("fail_closed") is True
    set_dim("B09_FAIL_CLOSED", fc, "PASS" if fc else "FAIL_CLOSED_NOT_BOUND",
            True if fc else None, "BIND_FAIL_CLOSED")
    ec = isinstance(gov, dict) and gov.get("exact_head_evidence_required") is True and gov.get("post_update_baseline_required") is True
    set_dim("B10_EVIDENCE_CLOSURE", ec, "PASS" if ec else "POST_UPDATE_EVIDENCE_CLOSURE_NOT_BOUND",
            gov if ec else None, "BIND_EXACT_HEAD_AND_POST_UPDATE_BASELINE")

    model_context = binding.get("model_context") if isinstance(binding, dict) else None
    projection = model_context.get("source_projection") if isinstance(model_context, dict) else None
    declared_sections = projection.get("include_sections") if isinstance(projection, dict) else None
    skill_sections = {
        line[3:].strip()
        for line in skill.read_text(encoding="utf-8").splitlines()
        if skill.is_file() and line.startswith("## ")
    } if skill.is_file() else set()
    mc = bool(
        isinstance(model_context, dict)
        and model_context.get("full_source_to_model") is False
        and isinstance(projection, dict)
        and projection.get("mode") == "MARKDOWN_SECTIONS"
        and isinstance(declared_sections, list)
        and bool(declared_sections)
        and all(isinstance(v, str) and v.strip() and v in skill_sections for v in declared_sections)
        and isinstance(projection.get("max_chars"), int)
        and projection.get("max_chars") >= 256
    )
    mc_code = "PASS" if mc else "MODEL_CONTEXT_TRANSPORT_NOT_BOUND"
    if mc:
        limit, standard = projection["max_chars"], baseline["model_context_max_chars"]
        always, worst = _model_context_chars(repo_root, profile_dir, model_context)
        if worst > standard:
            mc, mc_code = False, f"MODEL_CONTEXT_TOO_LARGE:{worst}>{standard}"
        elif always > limit:
            mc, mc_code = False, f"MODEL_CONTEXT_ABOVE_OWN_LIMIT:{always}>{limit}"
        elif limit > standard:
            mc, mc_code = False, f"MODEL_CONTEXT_LIMIT_ABOVE_STANDARD:{limit}>{standard}"
    set_dim("B11_MODEL_CONTEXT_TRANSPORT", mc, mc_code,
            model_context if mc else None, "BIND_MODEL_CONTEXT_TRANSPORT")

    partition = binding.get("execution_partition") if isinstance(binding, dict) else None
    partition_ok = False
    partition_evidence = None
    if isinstance(partition, dict) and partition.get("schema") == "LF_PROFILE_EXECUTION_PARTITION_V1":
        classes = partition.get("field_classes")
        materialization = partition.get("deterministic_materialization")
        try:
            rs = binding.get("runtime_schema") if isinstance(binding, dict) else None
            default = rs.get("default") if isinstance(rs, dict) else None
            canonical_path = _safe_profile_path(profile_dir, default, code="RUNTIME_SCHEMA_PATH_INVALID")
            canonical_schema = _load_json(canonical_path)
            properties = canonical_schema.get("properties")
            deterministic = {k for k, v in (classes or {}).items() if v == "DETERMINISTIC"} if isinstance(classes, dict) else set()
            partition_ok = bool(
                isinstance(classes, dict)
                and isinstance(properties, dict)
                and set(classes) == set(properties)
                and all(v in {"DETERMINISTIC", "SEMANTIC", "HYBRID"} for v in classes.values())
                and isinstance(materialization, dict)
                and deterministic == set(materialization)
                and isinstance(partition.get("generation_limits"), dict)
                and all(
                    isinstance(spec, dict)
                    and spec.get("source") in {"literal", "profile_code", "profile_slug"}
                    and (spec.get("source") != "literal" or "value" in spec)
                    for spec in materialization.values()
                )
            )
            if partition_ok:
                partition_evidence = {
                    "classified_fields": len(classes),
                    "deterministic_fields": sorted(deterministic),
                }
        except Exception:
            partition_ok = False
    set_dim("B12_EXECUTION_PARTITION", partition_ok, "PASS" if partition_ok else "EXECUTION_PARTITION_NOT_BOUND",
            partition_evidence, "BIND_EXECUTION_PARTITION")

    budget = binding.get("execution_budget") if isinstance(binding, dict) else None
    budget_ok = bool(
        isinstance(budget, dict)
        and budget.get("resource_class") in {"STANDARD", "HEAVY_SEMANTIC"}
        and isinstance(budget.get("max_prompt_tokens"), int) and budget.get("max_prompt_tokens") > 0
        and isinstance(budget.get("max_output_tokens"), int) and budget.get("max_output_tokens") > 0
        and isinstance(budget.get("min_available_memory_mb"), int) and budget.get("min_available_memory_mb") >= 0
        and isinstance(budget.get("max_swap_used_pct"), (int, float)) and 0 <= budget.get("max_swap_used_pct") <= 100
    )
    set_dim("B13_EXECUTION_BUDGET", budget_ok, "PASS" if budget_ok else "EXECUTION_BUDGET_NOT_BOUND",
            budget if budget_ok else None, "BIND_EXECUTION_BUDGET")

    # B14: the declaration is read statically; the suite then runs the profile's own validators in an isolated child.
    suite_decl = binding.get("adversarial_suite") if isinstance(binding, dict) else None
    suite_errors = adversarial.declaration_errors(suite_decl)
    suite_result: dict[str, Any] | None = None
    executed = False
    if not suite_errors and dynamic and valid_binding:
        suite_seed = seed or hashlib.sha256(
            b"".join(p.read_bytes() for p in sorted(profile_dir.rglob("*")) if p.is_file())).hexdigest()
        suite_result = adversarial.run_isolated(profile_dir, suite_seed)
        executed = True
    suite_pass = bool(suite_result and suite_result.get("status") == "PASS")
    if suite_errors:
        suite_code = suite_errors[0]
    elif not dynamic:
        suite_code = "SUITE_NOT_EXECUTED"
    elif suite_result is None:
        suite_code = "RUNTIME_BINDING_MISSING_OR_INVALID"
    else:
        suite_code = "PASS" if suite_pass else (suite_result.get("blocking_codes") or ["SUITE_FAILED"])[0]
    set_dim("B14_DYNAMIC_ADVERSARIAL_SUITE", suite_pass, suite_code,
            {k: suite_result.get(k) for k in ("catch_rate", "caught", "invalid_cases", "controls", "seed_sha256")} if suite_pass else None,
            "DECLARE_AND_PASS_DYNAMIC_ADVERSARIAL_SUITE")

    # B15: universal text-integrity battery, fabricated by the measurer inside the same isolated run as B14.
    battery = suite_result.get("text_integrity_battery") if isinstance(suite_result, dict) else None
    battery_pass = bool(battery and battery.get("status") == "PASS")
    if suite_errors:
        battery_code = suite_errors[0]
    elif not dynamic:
        battery_code = "SUITE_NOT_EXECUTED"
    elif suite_result is None:
        battery_code = "RUNTIME_BINDING_MISSING_OR_INVALID"
    elif not isinstance(battery, dict):
        battery_code = (suite_result.get("blocking_codes") or ["TEXT_BATTERY_NOT_RUN"])[0]
    else:
        battery_code = "PASS" if battery_pass else "TEXT_INTEGRITY_BATTERY_BELOW_MIN"
    set_dim("B15_TEXT_INTEGRITY_BATTERY", battery_pass, battery_code,
            {k: battery.get(k) for k in ("catch_rate", "caught", "invalid_cases")} if battery_pass else None,
            "REJECT_INVISIBLE_FILLER_AND_PUNCTUATION_ONLY_TEXT")

    # B16: a profile that answers for analysis dimensions declares where it answers and tells the model how.
    answers_ok, answers_code = dimension_answers_state(profile_dir, profile_slug, binding)
    set_dim("B16_DIMENSION_ANSWERS", answers_ok, answers_code, None, "DECLARE_DIMENSION_ANSWERS")

    score = sum(1 for item in dimensions.values() if item["pass"])
    if score == len(baseline["dimensions"]):
        decision = "NO_UPDATE_REQUIRED"
    elif blockers:
        decision = "BLOCKED_AUTHORITY_REQUIRED"
    else:
        decision = "UPDATE_REQUIRED"

    return {
        "schema": "S26_PROFILE_BASELINE_EVALUATION_V1", "baseline_schema": baseline["schema"],
        "profile_slug": profile_slug, "decision": decision, "score": score, "required": len(baseline["dimensions"]),
        "compatibility_pct": round(score * 100 / len(baseline["dimensions"]), 1), "dimensions": dimensions,
        "repair_actions": repairs, "blocking_codes": sorted(set(blockers)),
        **({"authority_derivation": authority_derivation} if authority_derivation is not None else {}),
        "post_update_rule": f"RERUN_AND_REQUIRE_{len(baseline['dimensions'])}_OF_{len(baseline['dimensions'])}_BEFORE_PROFILE_UPDATE_CLOSURE",
        "automatic_impact_authorized": False, "runtime_activation_authorized": False,
        "target_code_execution_performed": executed,
        "target_code_execution_mode": "ISOLATED_CHILD_NO_NETWORK_CLEARED_ENV" if executed else "NONE",
        "callable_discovery_mode": "STATIC_AST_NO_IMPORT",
        "adversarial_suite": suite_result,
    }


def main() -> int:
    if len(sys.argv) not in (2, 3):
        print("usage: evaluate_s26_profile_baseline.py <profile_slug> [repo_root]", file=sys.stderr)
        return 2
    slug = sys.argv[1]
    repo = Path(sys.argv[2]).resolve() if len(sys.argv) == 3 else Path(__file__).resolve().parents[3]
    result = evaluate(repo, slug)
    print(json.dumps(result, indent=2, sort_keys=True))
    return 0 if result["decision"] in {"NO_UPDATE_REQUIRED", "UPDATE_REQUIRED"} else 3


if __name__ == "__main__":
    raise SystemExit(main())
