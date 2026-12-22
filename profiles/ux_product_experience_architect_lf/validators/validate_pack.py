"""Exercise the declared schema and both review layers."""
import json

from runtime_output import CHECK, ROOT, SCHEMA, evaluate, validate


def main():
    CHECK.check_schema(SCHEMA)
    sample = json.loads((ROOT / "examples/good_output.json").read_text(encoding="utf-8"))
    failures = evaluate(sample, validate(sample))["errors"]
    invalid = dict(sample, status="VIGENTE", source_refs=[], diagnosis=" ")
    if len(validate(invalid)["errors"]) < 3:
        failures.append("Reject promotion, missing sources and blank diagnosis together")
    duplicate = dict(sample, priorities=[dict(sample["priorities"][0], acceptance=sample["priorities"][0]["action"])])
    if evaluate(duplicate, validate(duplicate))["valid"]:
        failures.append("Require acceptance distinct from the action")
    if failures:
        raise SystemExit(json.dumps(failures))
    print("PASS")


if __name__ == "__main__":
    main()
