"""Third/fourth source groups: exact authority policy and profile classification."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from scripts.lf_profile_native_context import (declared_profile_authority_source_readback,
                                               profile_source_authority_projection_sql)


def policy_definition():
    text = (ROOT / "supabase/migrations/20260910051203_lf_source_authority_visual_support_exception_v2.sql").read_text()
    start = text.index("with p as (")
    end = text.index("\ninsert into public.lf_policy_versions", start)
    print(text[start:end] + """
      INSERT INTO public.lf_policy_versions(policy_code,policy_version,policy_payload,policy_sha,status)
      SELECT 'POL-LF-SOURCE-RESOLUTION',p.payload->>'version',p.payload,
        encode(sha256(convert_to(p.payload::text,'UTF8')),'hex'),'ACTIVE' FROM p;""")


def projection_definition():
    # Disposable wrapper over the exact query that the owning reader now uses.
    print("CREATE FUNCTION public.fixture_profile_authority_projection_v1(p_profile_code text) "
          "RETURNS jsonb LANGUAGE sql STABLE AS $projection$ "
          + profile_source_authority_projection_sql("p_profile_code") + " $projection$;")


def pg17():
    c = json.loads(os.environ["LF_AUTHORITY_SOURCE_INPUT"])
    source = c["source"]
    assert source["source_revision_required"] == subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    ref = "supabase://public.v_lf_fuente_operativa/" + source["profile_code"]
    raw = c["readback"].encode()
    def reader(execution, locator):
        return raw if (execution, locator) == (source["execution_id"], ref) else None
    base = dict(prepared=c["prepared"], binding=c["binding"], output_code="PROFILE_AUTHORITY_SOURCE",
                source=source, expected_digest=c["digest"], read_step=reader)
    positive = declared_profile_authority_source_readback(**base)
    assert positive["validation"]["verdict"] == "PASS", positive
    assert set(positive["producer_readback"]["facts"]) == {"source_authority_supabase", "source_family_classified"}
    cases = [
        {"read_step": lambda *_: None},
        {"expected_digest": "sha256:"+"0"*64},
        {"source": {**source, "execution_id": "FOREIGN"}},
        {"source": {**source, "profile_code": "FOREIGN"}},
        {"source": {**source, "target_type": "IMAGE_ASSET"}},
        {"source": {**source, "policy_sha": "0"*64}},
        {"binding": {**c["binding"], "normative_outputs": []}},
    ]
    for result in c["negative_readbacks"]:
        data = result.encode()
        cases.append({"read_step": lambda *_, data=data: data,
                      "expected_digest": "sha256:"+hashlib.sha256(data).hexdigest()})
    negatives = [declared_profile_authority_source_readback(**{**base, **d}) for d in cases]
    for n in negatives:
        assert n["validation"]["verdict"] == "FAIL" and n["producer_readback"] is None, n
        assert not n["validation"]["domains_not_run"]
    print(json.dumps(dict(positive=positive, negatives=negatives, provider_ref=ref), separators=(",", ":")))


if __name__ == "__main__":
    if "--policy" in sys.argv:
        policy_definition()
    elif "--projection" in sys.argv:
        projection_definition()
    else:
        pg17()
