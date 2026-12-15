# M05 — Judges, mini-judges and validators as specialized consumers

Stage M05 of `sandbox/lf_contract_gate_test/profile_creator_development/plan.v1.json` (plan_ref 75f39c3, plan_sha256 476653ff…). Sandbox candidate, not activated: no database write, no judge publication, no effect authority.

## Acceptance (plan M05)

- Criteria discovered from applicable authority
- Missing, foreign and stale evidence rejected
- Independent evaluation not replaced by self-assessment

## Incumbent judges (read-only snapshot)

`creator_judge_snapshot.v1.json` records the 40 ACTIVE step bindings of CREACION_PERFIL_LF (public.lf_operation_step_judge_bindings + public.lf_operation_judges, read-only, 2026-12-15 22:35Z).

| Finding | Count | Meaning |
|---|---:|---|
| JUDGE_GENERIC_TEMPLATE | 21 | pass_if only has the four generic keys (pass_condition_met, step_contract_present, generic_payload_rejected, required_evidence_keys_present): the judge does not know what its step must prove |
| JUDGE_NOT_CONTENT_BOUND | 31 | judge_sha is a label or empty, not a content digest: a changed judge body is not detectable |
| Specialized with blocked_if | 8 | J18-style judges with step-specific conditions |

## Recomposition candidate

`creator_judge_recomposition.candidate.v1.json` keeps one judge per step (40/40) and changes where criteria come from and how the review is qualified:

- `criteria_from: DISCOVERED_MATERIAL_PLUS_STEP_CONTRACT` — criteria are not stored in the judge.
- `content_binding_required: true` — every judge must be bound by content digest.
- `review_mode`: DETERMINISTIC 19 (structural and transport steps), CURRENT_CONTEXT_ALLOWED 19 (design and depth steps, honest self-review allowed on read-only runs), INDEPENDENT_REQUIRED 2 (`contract_judge`, `close`: the certification steps).

## Consumer (operation-neutral)

`adaptive_harness/construction_contracts/judge_consumer.py`:

1. Discovers the criteria provider itself through the existing `interface_catalog_v1.discover_interface` (EVALUATION_CRITERIA_MATERIAL_V1, the execution's consumer scope, exact execution). Zero providers or a provider for another execution: CRITERIA_NOT_FROM_AUTHORITY. Two providers: CRITERIA_AUTHORITY_AMBIGUOUS. The caller cannot hand criteria in.
2. Reads the material through a reader and binds it to the discovered capability and consumer scope (CRITERIA_NOT_FROM_AUTHORITY) and to its manifest digest (STALE_CRITERIA). Only criteria whose `applies_to` names the step are used.
3. Adds the pinned step contract's evidence keys as criteria; a step contract that does not match the pinned code and digest is STALE_STEP_CONTRACT.
4. Rejects missing evidence (MISSING_EVIDENCE:key), evidence of another execution or step (FOREIGN_EVIDENCE) and evidence of another operation revision (STALE_EVIDENCE).
5. Binds the review to the exact evidence digest (REVIEW_NOT_BOUND_TO_EVIDENCE) and each finding's anchor to the criterion's own evidence keys.
6. Independence comes only from a receipt verified by an existing authority (`verify_receipt`): distinct reviewer and producer, same execution, step and evidence digest, at least one model call, same findings digest. Fields the reviewer declares about itself never qualify (NOT_QUALIFIED / INDEPENDENT_REVIEW_REQUIRED). Outside an attested receipt every review must declare itself as self-review (MISREPRESENTED_PROVENANCE otherwise), and a DETERMINISTIC gate rejects model judgment.

## Tests

`adaptive_harness/test_creator_m05_judges_as_consumers.py`: coverage 40/40, incumbent findings counts, independent mode on certification steps, plan acceptance in this document, and positive and negative controls for every rejection above using synthetic authoritative records through the existing discovery.

## Findings

- The live registry has no EVALUATION_CRITERIA_MATERIAL_V1 offer scoped to OPERATION/CREACION_PERFIL_LF (only SANDBOX_CONSTRUCTION offers it); the consumer is proven with synthetic records, so live criteria discovery stays OPEN for activation.
- There is no existing authority that attests an independent review receipt for these steps; INDEPENDENT_REQUIRED steps therefore stay NOT_QUALIFIED until one exists. This is the honest result, not a defect to hide.
- 31 of 40 incumbent judges are not content-bound; publishing a changed judge today is not detectable from the binding alone.
- Semantic equivalence of M04 substitutions and inapplicability justifications (review observation) is a criterion for the semantic steps; it needs the criteria material above and is not asserted here.

## Ceiling

Self-evaluated in the active native session; tests run locally. Structural consumer proof only: no judge is published or activated, and no live criteria material exists yet.
