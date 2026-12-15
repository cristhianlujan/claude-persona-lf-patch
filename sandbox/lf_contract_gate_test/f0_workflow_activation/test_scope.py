#!/usr/bin/env python3
from pathlib import Path
p=Path(".github/workflows")
train=(p/"lf-migration-merge-train.yml").read_text()
m93=(p/"ig-m93-shadow-readonly.yml").read_text()
admission=(p/"lf-independent-change-admission.yml").read_text()
judge=(p/"lf-ig-runtime-candidate-judge.yml").read_text()
assert train.count("environment: lf-merge-train") == 2
assert m93.count("environment: lf-merge-train") == 2
assert "LF_SUPABASE_DB_READONLY_PASSWORD: ${{ secrets.LF_SUPABASE_DB_READONLY_PASSWORD }}" in admission
assert "environment: lf-ci-readonly" in admission
assert judge.count("    name: ig-runtime-candidate-judge") == 1
assert "environment: lf-ig-judge" in judge
assert "if: ${{ always() }}" in judge
assert "RESULT=NOT_APPLICABLE" in judge and "RESULT=APPLICABLE_PASS" in judge
assert "LF_SUPABASE_DB_PASSWORD" not in (p/"pase-merge-gate.yml").read_text()
assert "LF_SUPABASE_DB_PASSWORD: ${{ secrets." not in (p/"lf-migration-source-parity-core.yml").read_text()
assert "environment: lf-runtime-readback" in (p/"lf-runtime-independent-readback.yml").read_text()
assert "environment: lf-s30-broker" in (p/"profile-driven-screen-generation.yml").read_text()
print("PASS_F0_STATIC_ENV_SEPARATION")

# Stale-base rejection must happen ONLY when N9 request is applicable.
classify=judge.split("  classify-ig-n9-applicability:",1)[1].split("  run-ig-n9-when-applicable:",1)[0]
assert classify.index('HEAD_REPOSITORY') < classify.index('git fetch --no-tags') < classify.index('git diff --quiet') < classify.index('BLOCK_IG_N9_STALE_BASE')
import json
config=json.loads(Path("sandbox/lf_contract_gate_test/ci_db_target/lf_ci_db_target_v1.json").read_text())
assert config["credential_sources"]["lf-independent-change-admission"]=="GITHUB_ACTIONS_SECRET_LF_SUPABASE_DB_READONLY_PASSWORD"
assert config["credential_sources"]["ig-runtime-candidate-judge"]=="GITHUB_ACTIONS_SECRET_LF_SUPABASE_DB_PASSWORD"
print("PASS_F0_N9_NONAPPLICABLE_BEFORE_STALE_AND_PER_CONSUMER_SECRETS")

# Same-PR ordinary PASE refresh cancels superseded work; admitted recovery
# preserves its terminal archive. No cross-PR or main cancellation.
pase = (p / "pase.yml").read_text()
prefix, sep, _ = pase.partition("\njobs:")
assert sep, "missing PASE jobs anchor"
assert pase.count("\nconcurrency:\n") == 1
assert "  group: lf-pase-${{ github.event_name }}-${{ github.event.pull_request.number || github.run_id }}" in prefix
assert prefix.count("  cancel-in-progress:")==1
assert "  cancel-in-progress: ${{ github.event_name == 'pull_request' && !contains(github.event.pull_request.body, '<!-- LF_PASE_RECOVERY -->') }}" in prefix
archive=pase.split("- name: Persist admitted PASE recovery continuity",1)[1].split("- name:",1)[0]
assert "if: always() && github.event_name == 'pull_request' && contains(github.event.pull_request.body, '<!-- LF_PASE_RECOVERY -->')" in archive
assert "if-no-files-found: error" in archive
assert "github.ref" not in prefix.split("concurrency:", 1)[-1], "non-PR runs must use a unique run ID"
assert "  pull_request:\n" in prefix and "  push:\n" in prefix and "  workflow_call:\n" in prefix
print("PASS_F0_PASE_SUPERSEDED_PR_ONLY_AND_RECOVERY_ARCHIVE_PROTECTED")
