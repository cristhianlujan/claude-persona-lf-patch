#!/usr/bin/env python3
"""Prepare exact-arm native test packets; never execute or impersonate GPT/Claude.

Uses the existing operational case format and canonical source projection.
No provider dispatch, DB write, case-result fabrication, or comparison bypass.
An owning isolated native session must produce its actual RAW independently.
"""
import argparse
import hashlib
import io
import json
from pathlib import Path
import subprocess
import sys
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[1]
SLUG = "systemic_root_cause_repair_lf"
PROFILE = "profiles/" + SLUG
CASES = ROOT / "skills/profile_creator/operational_cases" / SLUG
ARMS = {
    "BASE": ("5aab50edde76d94e19fe19d90855049be394077b", "0bba30376058b2bc2e523bb5126754a78bdf14a42e0530cebb130f349d2d26ff"),
    "CANDIDATE": ("f26f0b40ea837191d3f89038abc3ac7ad3991c33", "c30fae84a48ed700af1b31f6c4197bc41778ce4fb78a5e5418b5558997cbaf7c"),
}
sys.path.insert(0, str(ROOT / "skills/profile_creator/validators"))
from operational_coverage_v1 import canonical_sha256, load_cases, tree_sha256
sys.path.insert(0, str(ROOT / "services/profile_runtime_api"))
from profile_runtime_api.repository import RepositoryBindings


def exact_tree(arm, tmp):
    commit, expected = ARMS[arm]
    archive = subprocess.check_output(["git", "archive", commit, PROFILE], cwd=ROOT)
    with tarfile.open(fileobj=io.BytesIO(archive)) as t:
        t.extractall(tmp, filter="data")
    p = Path(tmp) / PROFILE
    if tree_sha256(p) != expected:
        raise ValueError("J18_EXACT_PROFILE_TREE_MISMATCH")
    return p


def packet(arm, case_id):
    cases, errors = load_cases(CASES.parent, SLUG)
    if errors or case_id not in cases or not case_id.startswith("J18-"):
        raise ValueError("J18_CASE_NOT_RESOLVED")
    case = cases[case_id]
    with tempfile.TemporaryDirectory() as tmp:
        p = exact_tree(arm, tmp)
        binding = json.loads((p / "contracts/runtime_binding.json").read_text())
        projection = binding["model_context"]["source_projection"]
        skill = (p / "SKILL.md").read_text()
        projected = RepositoryBindings._markdown_section_projection(skill, projection["include_sections"])
        if len(projected) > projection["max_chars"]:
            raise ValueError("J18_RUNTIME_CONTEXT_BUDGET_EXCEEDED")
        body = {
            "schema_version": "LF_J18_NATIVE_PAIR_REQUEST_V1",
            "case_id": case_id,
            "profile_slug": SLUG,
            "profile_commit": ARMS[arm][0],
            "profile_tree_sha256": ARMS[arm][1],
            "input_literal": case["input_literal"],
            "input_sha256": hashlib.sha256(case["input_literal"].encode()).hexdigest(),
            "model_source": projected,
            "model_source_chars": len(projected),
            "canonical_sources": [
                {"ref": PROFILE + "/" + str(f.relative_to(p)), "sha256": hashlib.sha256(f.read_bytes()).hexdigest()}
                for f in sorted(p.rglob("*")) if f.is_file()
            ],
            "execution_mode": "GPT_NATIVE",
            "isolation_required": True,
            "provider_dispatch_available": False,
            "runtime_attested": False,
            "effect_authority": False,
            "instruction": "Execute this one packet only in a fresh isolated native chat. Do not see the other arm or oracle. Retrieve additional canonical sources only at profile_commit. Preserve exact actual RAW, including any genuine block. No live calls or mutations of historical parent. Do not simulate a provider or claim receipt verification."
        }
    body["request_sha256"] = canonical_sha256(body)
    return body


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--arm", choices=ARMS, required=True)
    p.add_argument("--case", required=True)
    p.add_argument("--out", type=Path, required=True)
    args = p.parse_args()
    out = packet(args.arm, args.case)
    # Exclusive write prevents accidental overwrite of a frozen packet.
    with args.out.open("x", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(json.dumps({"status": "NATIVE_EXECUTION_REQUIRED", "request_sha256": out["request_sha256"],
                      "input_sha256": out["input_sha256"], "model_source_chars": out["model_source_chars"],
                      "provider_dispatch_available": False, "runtime_attested": False}))


if __name__ == "__main__":
    main()
