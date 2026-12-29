"""Canonical source-family pilot; no production receipt or authority."""
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from scripts.lf_profile_native_context import declared_profile_canonical_source_readback


def definition():
    migrations = ROOT / "supabase/migrations"
    original = (migrations / "20261031044000_lf_profile_execution_source_eligibility_and_continuation_v1.sql").read_text()
    start = original.index("CREATE OR REPLACE FUNCTION public.lf_profile_execution_source_eligibility_v1(")
    end = original.index("$function$;", original.index("AS $function$", start)) + len("$function$;")
    body = original[start:end]
    patch = (migrations / "20261206064000_lf_profile_formalization_support_v1.sql").read_text()
    old, new = re.search(r"anchor:=\$a\$(.*?)\$a\$;\s*replacement:=\$b\$(.*?)\$b\$;", patch, re.S).groups()
    assert body.count(old) == 1
    print(body.replace(old, new))


def pg17():
    c = json.loads(os.environ["LF_CANONICAL_SOURCE_INPUT"])
    source = c["source"]
    assert source["source_revision_required"] == subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    ref = "supabase://public.lf_profile_execution_source_eligibility_v1/" + source["profile_code"]
    raw = c["readback"].encode()
    def reader(execution, locator):
        return raw if (execution, locator) == (source["execution_id"], ref) else None
    base = dict(prepared=c["prepared"], binding=c["binding"], output_code="PROFILE_CANONICAL_SOURCE",
                source=source, expected_digest=c["digest"], read_step=reader)
    positive = declared_profile_canonical_source_readback(**base)
    assert positive["validation"]["verdict"] == "PASS", positive
    cases = [
        {"read_step": lambda *_: None},
        {"expected_digest": "sha256:"+"0"*64},
        {"source": {**source, "execution_id": "FOREIGN"}},
        {"source": {**source, "profile_code": "FOREIGN"}},
        {"source": {**source, "target_path": "profiles/foreign/SKILL.md"}},
        {"binding": {**c["binding"], "normative_outputs": []}},
    ]
    for result in c["negative_readbacks"]:
        data = result.encode()
        cases.append({"read_step": lambda *_, data=data: data,
                      "expected_digest": "sha256:"+hashlib.sha256(data).hexdigest()})
    negatives = [declared_profile_canonical_source_readback(**{**base, **delta}) for delta in cases]
    for n in negatives:
        assert n["validation"]["verdict"] == "FAIL" and n["producer_readback"] is None, n
        assert not n["validation"]["domains_not_run"]
    print(json.dumps(dict(positive=positive, negatives=negatives, provider_ref=ref), separators=(",", ":")))


if __name__ == "__main__":
    if "--definition" in sys.argv:
        definition()
    else:
        pg17()
