# Contract — Quality Gate Contract

Status: CANDIDATE_READ_ONLY / SANDBOX
Applies to: profiles/quality_pack/SKILL.md

## Purpose
Quality Pack validates that an upstream output can safely proceed to Composer, final prompt, render, image generation or document impact.

## Required review areas
1. Contract compliance: Did the worker follow the correct contract?
2. Schema compliance: Does the output match the expected schema or required structure?
3. Evidence integrity: Are claims supported by resolved evidence?
4. Score integrity: Was score calculated with a rubric and resolver-backed criterion evidence?
5. Handoff quality: Can the next worker continue without inventing?
6. Safety/governance: Does it respect LF rules and avoid dark patterns?
7. Prompt/render readiness: Can it be converted into a clean output without internal leakage?

## Evidence rule — GOV-037
A field marked true must have corresponding evidence, and an evidence object is not proven merely because the candidate supplies `observed=true`, `current=true`, `sha_match=true`, `receipt_valid=true`, a non-empty ref, or a syntactically valid hash.

For any gate that may contribute to `PASS_TO_COMPOSER` or `PASS_WITH_RESTRICTIONS`:
- resolve the evidence reference through an independently trusted resolver;
- read the referenced bytes/data from the provider boundary;
- recompute SHA-256 from the resolved representation;
- require the declared digest to match the resolver-derived digest;
- derive currentness from the resolved revision, not from the candidate flag;
- when provenance is required, resolve the receipt independently as a separate evidence object.

The deterministic same-repository GitHub resolver is `validators/trusted_ref_resolver.py`. Steps 50, 60 and 70 of a completed profile execution named in the request and rules cited as `supabase://saly.nucleo_regla_versiones/<CODE>@<version>` (or `lf_ops`) are resolved from what the server read (`ServerEvidenceResolver` in `validators/trusted_ref_resolver.py`). Unsupported providers remain unresolved; they cannot be converted to PASS from payload flags.

## Five gates over a profile execution
`E` is `supabase://public.lf_operation_execution_steps/<EXEC-PROFILE-GATE2-…>` and `H` the `raw_output_sha256` of its step 60. Each evidence object is `{"ref", "sha256": H, "observed": true}` and each ref also appears in `evidence_map`.

| Gate | Evidence | Fields besides `applicable=true` and `status=PASS` |
|---|---|---|
| `structural` | `E#60` | none |
| `provenance` | `E#60` | `receipt_ref=E#60`, `receipt_sha256=H`, `receipt_valid=true`, `raw_output_captured=true`, `execution_origin=GOVERNED_NATIVE_EXECUTION` |
| `semantic` | `E#70` | `judge_mode=CURRENT_CONTEXT_REVIEW`, `producer_independence_proven=false`, `decision_supported=true`, `uncertainty=NONE` |
| `artifact` | `E#50`, equal to `reviewed_artifact` | `exists`, `readback_ok`, `parseable` = true |
| `upstream` | `E#50` of each execution the result depends on | `current=true`, `sha_match=true`, `validator_status=PASS` |

The judge is the existing Harness procedure. Quality Pack does not ask for an independent judge and does not deduct score for its absence. If a specialist did not review the exact version under review, say so as a restriction or return it: that is a gap in the evidence, not in the judge.

If evidence is absent, unresolvable, self-certified, digest-mismatched, stale, or receipt-unverified, Quality Pack must not mark the applicable gate PASS.

## Routing semantics
Quality Pack has two governed activation routes:
- execution: `ACT-0001 -> EJECUCION_PERFIL_LF -> PERFIL-QUALITY-PACK`;
- maintenance: `ACT-0001 -> ACTUALIZACION_PERFIL_LF -> PERFIL-QUALITY-PACK`.

A direct profile invocation and a Router invocation with materially equivalent context must produce the same verdict and normalized redirect. The output records only the activation path difference.

All downstream transitions return through the Orchestrator; Quality Pack does not name or call an arbitrary `target_profile`:
- `PASS_TO_COMPOSER` -> `CONTINUE / COMPOSER` via Orchestrator;
- `PASS_WITH_RESTRICTIONS` -> `CONTINUE_WITH_RESTRICTIONS / COMPOSER` via Orchestrator;
- `RETURN_TO_WORKER_FOR_SELF_REPAIR` -> `RETURN_TO_ORCHESTRATOR / PRODUCER_REPAIR`;
- `RETURN_TO_ORCHESTRATOR` -> `RETURN_TO_ORCHESTRATOR / AUTHORITY_OR_CONTEXT_RESOLUTION`;
- `BLOCK_PIPELINE` -> `BLOCK_PIPELINE / NONE`.

`validators/validate_routing.py` is the deterministic routing gate. A mismatched target, direct `target_profile`, invalid activation path, or bypass of the Orchestrator is invalid even when the underlying quality verdict is otherwise correct.

## Repair routing
- Use `RETURN_TO_WORKER_FOR_SELF_REPAIR` when the input is sufficient but the worker output is incomplete.
- Use `RETURN_TO_ORCHESTRATOR` when upstream context/source readback is insufficient or wrong profile was activated.
- Use `BLOCK_PIPELINE` when the artifact is unsafe, contradictory, self-certified or violates hard constraints.
- Use `PASS_WITH_RESTRICTIONS` only when every applicable gate is PASS with resolved evidence and remaining risks are explicit and non-blocking.

## Required repair action format
Each repair action must include:
- `target_worker`
- `missing_or_failed_item`
- `why_it_fails`
- `required_fix`
- `blocking_code`

## Hard fail
Quality Pack fails if it only says "approved", "looks good" or "ready" without an independently resolvable evidence map, score breakdown and next gate.
