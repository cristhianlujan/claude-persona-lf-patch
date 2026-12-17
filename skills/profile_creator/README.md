# LF Profile Creator Pack

Status: CANDIDATE
Control level: PRODUCCION_CONTROLADA_READ_ONLY
Runtime: DISABLED
Automatic impact: BLOCKED

This pack defines the controlled LF skill used to create complete profile packs. It does not create final profiles directly in production. It produces profile pack candidates that must pass Quality Pack Review, Sandbox Test, and controlled PR review before any operational use.

## Purpose

Create profile packs that are reusable, auditable, and aligned with LF governance. A valid profile pack is more than a prompt: it includes contracts, schemas, judges, checklists, examples, fixtures, validators, evals, handoffs, and adapters.

## Source authority

- ACT-0001 Router is governing authority.
- Supabase `public.v_lf_fuente_operativa` is the primary operational source.
- ACT-0045 is the governing asset for Skill Factory / Skill Creator / Profile Creator / Cards.
- GitHub is the technical repository layer.
- Google Docs remains the human documentation layer.

## Non-goals

- No direct modification of ACT-0045.
- No Supabase writes.
- No runtime enablement.
- No production general enablement.
- No final profile creation without review gates.
- No infinite rule creation; consolidate into reusable mother rules.

## Required gates

1. Router decision.
2. Source verification in Supabase.
3. Applicable active asset verification.
4. Profile Creator operation.
5. Quality Pack Review.
6. Sandbox Test.
7. Controlled PR.
8. Post-merge verification.

## Delivery and initial state

The [delivery checkpoint](validators/prepare_profile_creation_delivery.py) records
whether the candidate is local or matches the source in `main`. The producer
continues through the authorized GitHub route and records the PR and exact
revision. Official creation and registration require governed execution and
catalog readback. A candidate starts as `CANDIDATO / READ_ONLY / NO_HABILITADO / BLOQUEADO`.
Promotion and runtime activation are separate governed operations.

### Process Architect admission rehearsal

The [historical source-only route candidate](contracts/profile_creation_governed_route_candidate_v1.sql)
rehearses the original documentary route. Do not reuse that identity or receipt
for a new creation. The proposed L5B rebind uses `PERFIL-PROCESS-ARCHITECT-LF`
at `profiles/process_architect`, with separate baseline and published-candidate
tree phases. Neither phase grants write authority. The historical rehearsal
remains unchanged. The Router already requires `PROFILE_CREATE` targets to be
absent. The new branch observes that requirement and sends the proposed subject
to the existing semantic-resume checks. The updater branch still requires an
existing asset. The source candidate checks the live readback fingerprint of
the function before editing its definition.

The existing GitHub workflow exposes `process_architect_documentary_preflight`
in the proposed source. GitHub OIDC supplies the identity from `main`. The
runtime reads the exact tree from GitHub and passes the bound request to the
Router. A baseline tree permits preparation only; the published-candidate
phase is documentary readback only, before registration of the target. The action reports a read-only route check and preserves
`downstream_execution_allowed=false`. The active caller record and the authorized
database and Edge rollout are prerequisites for exercising it live. The
official creation run follows through its governed steps.

The [isolated PostgreSQL rehearsal](../../sandbox/lf_contract_gate_test/edge_function_operation/test_process_architect_creation_route_v1.mjs)
loads the exact repository versions of the governed caller and its two
semantic-resume functions. It uses a fixture for the final resolver and verifies
the baseline failure, creation for an absent target, and unchanged update
behavior. Run it from the repository root with Node and PGlite 0.6.1 installed
in a disposable prefix. Set `LF_PGLITE_TEST_ROOT` to that prefix.

```bash
node sandbox/lf_contract_gate_test/edge_function_operation/test_process_architect_creation_route_v1.mjs
```

The [transport test](../../supabase/functions/run-creacion-perfil-lf/process_architect_preflight.test.mjs)
executes both Edge handlers with fixture OIDC claims, GitHub responses and
Router receipts. It verifies the positive route and the failures for an
unregistered caller, source drift, invalid identity and effect claims.

## S26 existing-profile baseline

For `ACTUALIZACION_PERFIL_LF`, first materialize a fresh Learning Preflight bound to the target profile and current HEAD, then run:

```bash
python3 skills/profile_creator/validators/plan_s26_profile_update.py <profile_slug> <preflight_json> <repo_root>
```

The planner is read-only. It returns `BLOCKED_LEARNING_PREFLIGHT` unless the live EKB controls are traced to matched prevention rules and executable prevention evidence and the canonical pre-write execution binding matches the current target revision. Only then can it report `NO_UPDATE_REQUIRED`, `UPDATE_REQUIRED`, or `BLOCKED_AUTHORITY_REQUIRED`.

`write_allowed=true` requires both a PASS Learning Preflight and a repairable structural delta. The baseline evaluator discovers target callables statically with AST and never imports or executes target profile code.

Post-write closure requires a fresh 10/10 baseline result on the exact candidate head plus the existing operation, evidence, readback, semantic and regression gates.

## Transversal output parity (new and evolved profiles)

For `CREACION_PERFIL_LF`, Profile Creator's existing
`validate_candidate_depth.py` invokes the shared structural preflight
`validators/profile_output_shape_preflight_v1.py` on each materialized positive
output example against its output schema. A missing field or invalid enum fails
the creation-depth gate, not merely a document checklist.

For `ACTUALIZACION_PERFIL_LF`, `plan_profile_evolution.py` returns an
explicit `candidate_output_contract_gate` before admission. It is **not
executed** by planning: the governed post-generation consumer must resolve the
**current bound** schema and profile-local validator and then run:

```bash
python3 skills/profile_creator/validators/run_bound_profile_output_validator_v1.py \
  --root <exact-repository-checkout> --binding <source-bound-binding.json>
```

Binding schema: `PROFILE_OUTPUT_VALIDATION_BINDING_V1` with
`operation_code`, `profile_slug`, `expected_valid`, three exact local refs
(`schema_ref`, `validator_ref`, `raw_output_ref`) and matching SHA-256s,
plus `validator_transport` = `STDIN_JSON` or `JSON_FILE_ARGUMENT`.
Only a profile's existing, current authoritative validator is allowed, not
one inferred from filenames. Confirm a positive output and a deliberately
negative counterexample. Any mismatch blocks that candidate; one bounded
repair is possible, followed by a STOP on tie or unresolved gain. Evidence
from this runner is only structural/local; never provider attestation or
cutover approval. No additional pack discovery engine or profile-specific
branching is introduced.

