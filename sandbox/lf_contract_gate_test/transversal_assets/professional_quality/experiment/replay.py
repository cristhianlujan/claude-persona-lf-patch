"""Offline probe of two fixed Creator acceptance pipelines, not a generation benchmark."""
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parent
PROFILE = ROOT / "profiles/process_architect"


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def replay(revision):
    path = ROOT / revision / "s26_adversarial_suite.py"
    spec = importlib.util.spec_from_file_location("suite", path)
    suite = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(suite)
    binding = read(PROFILE / "contracts/runtime_binding.json")
    base = read(PROFILE / binding["adversarial_suite"]["base_example"])
    schema = Draft202012Validator(read(PROFILE / binding["runtime_schema"]["default"]))

    def resolve(name):
        config = binding[name]
        return getattr(suite._load(name, PROFILE / config["path"]), config["callable"])

    validate, semantic = resolve("canonical_validator"), resolve("semantic_utility")
    observed = []
    for field, value, _ in read(ROOT / "cases.json"):
        candidate = copy.deepcopy(base)
        if field:
            candidate["process"][field] = value
        observed.append(suite._accepts(schema.is_valid, validate, semantic, candidate))
    return {"module_sha256": hashlib.sha256(path.read_bytes()).hexdigest(), "accepted": observed}


if __name__ == "__main__":
    for version in ("A", "B"):
        print(json.dumps(replay(version)))
