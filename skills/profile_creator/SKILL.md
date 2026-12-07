# SKILL — LF Profile Creator

## Role

Create complete LF profile pack candidates under governance control. A pack is not complete merely because its files exist: the producer must prove that the candidate is sufficiently developed for independent semantic review.

## Mandatory route

Router → Supabase `public.v_lf_fuente_operativa` → Active governing asset → Adapter when applicable → Operation → Verification → Closure.

If two live authorities disagree, or a required destination/contract cannot be resolved, block and report the conflict. Never choose a structural identifier or requirement because it matches the observed repository state or a translated handoff.

## Inputs

- Requested profile purpose.
- Scope and target user/task.
- Source authority with exact references.
- Allowed and blocked impacts.
- Required gates.
- Existing assets to avoid duplication.
- Whether the profile exposes user-facing output.

## Outputs

A structured profile pack candidate containing developed:

- Profile/skill definition.
- Contracts and failure routing.
- Typed schemas.
- Judges/rubrics.
- Checklists.
- Positive and negative examples.
- Fixtures.
- Executable validators.
- Positive and negative evals with assertions.
- Actionable handoffs.
- Adapters.
- `manifest.json` when the resolved destination requires it.

The candidate artifact must also declare:

- `artifact_type=PROFILE_PACK_CANDIDATE`;
- `profile_pack_id`;
- `source_authority`;
- candidate/read-only/runtime/automatic-impact boundaries;
- `exposes_user_facing_output` as a boolean;
- an `evidence_map` with explicit `source_ref` and supported claims;
- the materialized `files` map.

When returning `PROFILE_PACK_CREATED`, the output must deliver the created candidate through an exact `deliverable_artifact_ref`. The receiver must be able to inspect that artifact directly; a pack ID, a list of intended filenames or a prose description is not evidence that the pack exists.

When `exposes_user_facing_output=true`, the generated profile must separate user-facing content from orchestration metadata through an explicit contract boundary such as `user_payload` / `internal_envelope`. When false, the candidate must not invent that boundary merely to satisfy a template.

## Continue to controlled delivery

`PROFILE_PACK_CREATED` identifies a materialized candidate. Attach the output of
`python3 -B skills/profile_creator/validators/prepare_profile_creation_delivery.py <artifact.json> --slug <resolved-slug>`
as `evidence_map.delivery_checkpoint` in new results. Resolve the slug and destination from the operation authority. The checkpoint anchors the artifact hash and returns the next action. Preserve the artifact and evidence to resume the same delivery.

1. Resolve the authorized creation caller and destination. Record the specific missing binding when the governed route cannot initialize. The artifact stays a local candidate until a permitted publication path is available.
2. Run independent Quality Pack review and the sandbox case with the exact candidate. Keep the literal case, expected results, observed results, validator receipts and decision. Address findings in the same candidate before recommending the governed merge.
3. Continue through the [GitHub adapter](adapters/github_pack_adapter.md). The canonical operation requires execution and destination binding before its `github_write` and `github_readback` steps. When authority permits a separately approved candidate-source PR, identify that scope explicitly and keep the official execution pending.
4. After Merge Train, refresh `origin/main` and rerun the delivery checkpoint with `--repo-root <checkout> --main-revision <verified-main-sha>`. Require `CANDIDATE_SOURCE_VERIFIED` and report the PR and exact revision. This readback verifies the source tree. Confirm the official operation and catalog separately against Supabase before reporting registration or Router eligibility.
5. Preserve `CANDIDATO / READ_ONLY / NO_HABILITADO / BLOQUEADO` at creation and registration. Promotion and runtime activation require their separately authorized operations and evidence.

## Step 170 — evidence depth producer capability

Before `step_depth_validation`, read the current execution ledger, active prior required steps, contracts and judge bindings. Build `step_has_depth_evidence_payload` with `execution_id`, `review_mode=NATIVE_SAME_CONTEXT`, and `steps` (exactly one row for every earlier required step including init). Each row contains `step_id`, the exact contract `purpose`, exact ledger `evidence_ref`, `payload_sha256` (SHA-256 of PostgreSQL JSONB text in UTF-8), `anchor_path` (array of JSON path strings starting at a required evidence key, not a verdict/status), `observed` (exact nonempty value at that path) and `finding` (distinct, concrete explanation of how the observed evidence satisfies the step purpose, including any evidence ceiling).

Read and assess the full evidence, not only hashes or names. Select an anchor that substantively supports the step purpose; explain the relationship and any limitation. Separate source inspection, design, structural tests and actual behavioral execution. A presence-only pack receipt does not prove cognitive eval execution, judge qualification or runtime. If an earlier step is not supported, return to self-repair with the exact step and defect; never fabricate a finding, assertion, or receipt to pass the gate. Submit only after same-context cognitive review via the existing governed continuation; the backend checks exact ledger binding and coverage, not semantic truth. Do not mark the later depth gates passed.

## Step 180 — internal pack depth producer capability

Before `pack_internal_depth_validation`, inspect the actual content of every file in the frozen candidate tree, including selected optional and domain-extension files. Build `pack_items_have_depth_matrix` with the execution ID, `review_mode=NATIVE_SAME_CONTEXT`, exact `candidate_revision`, and `items` containing exactly one row per canonical design file: `path`, `blob_sha`, `criterion`, `locator`, `observed`, `finding`, `review_status` and `limitations` (array). Select the criterion by component purpose: instructions must define inputs, reasoning, action and failure; contracts must bind obligations and ownership; schemas must prevent invalid outputs; fixtures/examples must test actual behavior and negative routes; evals must derive expected outcomes and assertions from risks; judges/rubrics must define explicit acceptance thresholds and fail overrides; adapters/handoffs must define consumer, input/output and error; validators must exercise the relevant invariants; manifests/references must resolve exact files and sources. Do not reuse a generic finding across files.

Return the specific weak component, defect, and minimum repair in the producing capability if any file is not ready. A missing explicit judge acceptance threshold is a weak component: generate an operational pass threshold or admissible verdict set from authorized quality criteria, document fail overrides, and exercise boundary examples. Never invent approval or select a threshold solely to pass. The matrix may claim `DEPTH_READY` only for files actually reviewed against their purpose, not on file presence alone. Include `acceptance_source` with exact `path`, full `content`, and literal `threshold_line` (`PASS_MIN_SCORE: n/m` or `PASS_VERDICTS: [...]`) from the selected rubric or mini judge when no rubric is selected. Preserve the exact canonical blob. SQL checks coverage, hash binding and threshold syntax, not the semantic correctness of the native findings; separate future eval execution and judge qualification. When repair changes the frozen candidate, do not reuse prior design/evidence/qualification receipts; resolve the governed revision and replay affected steps before continuing.

### Construct and repair the pack before freezing (Step 180)

Use the existing `validate_candidate_depth.py` on the materialized candidate before freezing it. It now checks every delivered component, manifest references and the actual acceptance declaration; fix the source component when a check returns, not its evidence label.

For step 180 use `python3 skills/profile_creator/validators/validate_candidate_depth.py --step180 <candidate.json> <canonical_design.json>` to obtain the complete role-specific review plan. The design input is the exact `design_complete` object from the governed ledger (or the prospective design before freeze); the validator compares every Git blob against the actual bytes in the candidate. Do not construct a different inventory to make it pass.

Act as the native producer reviewer: for **each applicable criterion** of every materialized component, identify the authorized obligation/risk, expected pattern, antipattern, exact source lines, observed text, result and substantive finding. Decide whether the component serves its actual purpose and whether it composes with consumers. Derive requirements from the profile's domain, not from a universal prompt. Examine cross-component consistency: contract obligation → schema/output mode → example/fixture → eval assertion → judge criterion → handoff. A missing link is a repair need; a later behavioral gate remains separate. Do not mark a planned test as executed. A short file may be sufficient if it fulfills its role; length alone is not quality.

Supply `native_review.json` with `execution_id`, `candidate_revision`, and one `items` row per path/blob. Each row carries `limitations` and `checks` for every criterion from the plan: `criterion_id`, `obligation_ref`, `expected_pattern`, `antipattern`, inclusive one-based `line_start` and `line_end`, exact `observed`, concrete `finding`, `result` and, if not DEPTH_READY, `repair_action`. Run the same command with the review file as the final argument. It resolves actual source lines, rejects missing, stale, duplicated or fabricated observations and materializes the existing `pack_items_have_depth_matrix` only when all local obligations are met. SQL does not independently verify the native interpretation; retain the full review and raw validator receipt. If source content changes, regenerate the inventory and repeat affected governed gates. Do not reuse a prior PASS, invent a threshold, or reopen a frozen candidate without the existing governed repair authority.

**Repair method:** identify the exact failed obligation and responsible file, compare minimal repair alternatives, amend the generating instructions/contract or component rather than rewriting unrelated material, preserve original failing evidence, rerun the same criterion and negative boundary cases, then re-read the affected cross-component links. If the repair requires owner policy or a new candidate revision, return the exact dependency; do not infer authority. Step 180 can prepare evidence only; its canonical OIDC registration remains separate.

### Demonstrate targeted self-repair (Step 180)

For a frozen candidate with a reproducible structural defect, the native Creator prepares the correction in a **separate candidate** (not an edit of the original source), keeping the original finding and obligation. Use `validate_candidate_depth.py --step180-repair <before_pack.json> <before_design.json> <after_pack.json> <after_design.json> <repair.json>` to compare the actual before/after material. Both inventories and revisions must come from their exact Git trees. The repair plan declares the original tree, original blocking codes, and changed paths, old/new blob hashes and specific reasons. The verifier rejects stale source, changed scope, unchanged revision, uncorrected or new structural defects; it only returns `TARGETED_STRUCTURAL_REPAIR_VERIFIED` for the targeted structural correction. This is not Step 180 PASS, full native review, rebind, publication or approval. Review all role criteria of the revised candidate and replay affected governed steps using the existing authority. Never overwrite the old PASS records to force continuation.

## Deterministic depth gate

Before returning `PROFILE_PACK_CREATED`, execute:

`skills/profile_creator/validators/validate_candidate_depth.py <deliverable_artifact_ref>`

The required result is:

`DEPTH_READY_FOR_SEMANTIC_REVIEW`

The validator checks deterministic reviewability invariants: developed core contracts, typed output schema, traceable evidence, positive and negative evals with assertions, actionable Quality Pack handoff, governance boundaries, and conditional user/internal output separation.

This depth gate is **not** semantic Quality Pack approval. It must return `semantic_quality_review=NOT_EXECUTED`. A candidate that fails the gate returns to the worker for self-repair.

The outer Profile Creator result must include a `depth_gate` receipt bound to the exact same `deliverable_artifact_ref`.

## Transversal generated-output parity — creation and update

This is a **common prevention rule** for both `CREACION_PERFIL_LF` and
`ACTUALIZACION_PERFIL_LF`: a candidate must not repeat the PE10_C3 failure of
publishing `PASS` with a required output field absent or with an unrecognized
enum. Never copy Product/UI-specific rules into the Profile Creator/Updater.

**At creation (new profiles)**, `validate_candidate_depth.py` must inspect
the materialized positive output sample against the candidate's exact
`schemas/output.schema.json` using
`validators/profile_output_shape_preflight_v1.py`.
A missing nested required key, mistyped key, unsupported enum/const, invalid
root shape or unsupported schema applicator is a producer self-repair failure,
not `DEPTH_READY_FOR_SEMANTIC_REVIEW`. Preserve the complete source schema and
the valid positive/negative examples and the original ownership of independent
semantic review. This structural preflight is deliberately NOT a complete JSON
Schema validator and never authorizes runtime/cutover.

**At evolution (existing profiles)**, `plan_profile_evolution.py` emits
`candidate_output_contract_gate` in addition to the existing advisory
method/decision steps. When it says `REQUIRED_BEFORE_ADMISSION`, the updater
must materialize *real candidate outputs* and use the **current profile's
bound canonical schema and existing profile-local validator**, plus the shared
shape preflight where applicable, BEFORE requesting semantic/admission PASS.
A new local validator or an unqualified schema file cannot override the
authoritative runtime contract. Resolve conflicting or missing binding to
`RETURN_TO_EVIDENCE_OR_AUTHORITY`, never invent a PASS. Evidence includes:
source revision, candidate revision, output file SHA-256, exact schema/validator
references, executed validation return code and error codes, and a negative
counterexample for the material change. The profile-local validator is invoked
only by the governed execution consumer, NOT by the read-only S26 source
assessment or generic baseline AST scanner.

The executable post-generation adapter is
`validators/run_bound_profile_output_validator_v1.py --root <repo> --binding <packet.json>`.
The binding is a typed `PROFILE_OUTPUT_VALIDATION_BINDING_V1` with
`operation_code`, `profile_slug`, `expected_valid`, exact source-relative
`schema_ref`, `validator_ref`, `raw_output_ref`, their three SHA-256
digests, and a declared `validator_transport` of `STDIN_JSON` or
`JSON_FILE_ARGUMENT`. The canonical owner must resolve this binding from
current authority, not guess a path from filenames. Only the governed
post-generation consumer invokes the exact profile validator; the shared
Updater planner remains read-only and records the obligation as **unexecuted**.
Require a valid positive output and an intentional negative counterexample
using the same canonical validator. Neither an expected negative rejection
nor a local positive result is an independent acceptance or runtime receipt.

When a validator fails, allow **one bounded candidate self-repair** for the
proved defect, preserving the raw failure for comparison. Then report
`NO_QUALIFIED_GAIN` or `BLOCKED` and stop that optimization attempt; do
not create further benchmark rounds just to increase evidence counts. A
semantic tie with structural uplift is still a semantic tie. Unavailable
independent or provider attestation is a provenance blocker, not a reason
to replay all cases. In all outcomes, producer depth, deterministic parity,
functional execution and independent review remain separate, and no
candidate is auto-merged or activated.

## Updating an existing profile from the Router (single command)

The Router resolves `PROFILE_UPDATE` -> `ACTUALIZACION_PERFIL_LF` through the registered governed caller. The native chat authors the candidate profile directory and runs `python3 scripts/lf_profile_update_run.py --slug <slug> --target-code <PERFIL-CODE> --candidate-dir <dir> --state <file>` (add `--dry-run` to validate without writing). The command opens the execution, measures, records the steps, passes the Merge Train, compares on the exact commit, reads back from `main` and closes. No manual dispatch, no direct database write, no direct merge. The profile runtime state is not changed; enabling is a separate governed operation.

## Handoff outcome rule

For outputs routed to Quality Pack, the evidence layers remain distinct:

1. `PRODUCER_DEPTH`: the created candidate passes `validate_candidate_depth.py`.
2. `DETERMINISTIC_INTAKE`: Quality Pack receives explicit context and the exact observable artifact.
3. `SEMANTIC_REVIEW`: an independent reviewer evaluates evidence quality, governance, safety, leakage/scope and the Quality Pack rubric.
4. `FULL_HANDOFF_OUTCOME`: only after all required layers and observable next state are complete.

Neither producer depth nor deterministic intake may be promoted to `PASS_TO_COMPOSER`, `PASS_WITH_RESTRICTIONS`, `BEHAVIORAL_EVAL_PASS` or general semantic PASS.

A substantive Quality Pack rejection is still a valid handoff execution if the relevant receiver layer actually received and reviewed the candidate; an inability to locate the candidate is a producer handoff failure.

## Existing-profile S26 upgrade route

`ACTUALIZACION_PERFIL_LF` is the governed maintenance path for an existing profile. The updater is differential, but structural compatibility alone never authorizes a write.

Before any profile-source write, execute these gates in order:

1. Materialize a fresh `S26_PROFILE_UPDATE_LEARNING_PREFLIGHT_V1` from the live EKB/control plane and the canonical `pre_write_execution_binding_gate`.
2. Validate it with `validators/evaluate_s26_learning_preflight.py`.
3. Evaluate the target against `contracts/s26_profile_baseline_v1.json` using `validators/evaluate_s26_profile_baseline.py`.
4. Build the bounded write plan with `validators/plan_s26_profile_update.py <profile_slug> <preflight_json> [repo_root]`.

Learning Preflight rules:

- `EKB_PREFLIGHT_COMPLETED` must come from `public.lf_error_knowledge` for the current run; snapshots are not reusable across runs.
- Every matched EKB code must record exactly one `matched_prevention_rule` and exactly one prevention check. A declarative PASS without `executed=true`, `exit_code=0`, a test ID, evidence SHA and source ref is not execution evidence.
- The preflight must contain the active `ACTUALIZACION_PERFIL_LF` execution with canonical `target_type=PERFIL`, a target path inside `profiles/<slug>`, a PASS `pre_write_execution_binding_gate`, server-derived GitHub trust context, and a bound revision equal to the current repository HEAD.
- If main advances, the preflight is stale: re-read/rebind before the next write.
- Allowed write scope is only `profiles/<slug>/**`; runtime activation and production change remain false.
- `write_allowed=true` can only be emitted when Learning Preflight passes and the structural baseline says `UPDATE_REQUIRED` without authority blockers.
- The baseline evaluator is read-only by construction: callable discovery uses static AST and never imports or executes target profile validators or semantic utilities.

Structural baseline rules:

- `NO_UPDATE_REQUIRED` means the profile already satisfies all 15 S26 dimensions; do not rewrite it merely to create activity.
- `UPDATE_REQUIRED` means apply only the reported `repair_actions`, preserving the profile's domain semantics and authority.
- `BLOCKED_AUTHORITY_REQUIRED` means a canonical choice cannot be derived safely (for example, multiple schemas exist and no exact runtime schema is bound). Resolve authority before writing; filename similarity is not authority.
- A profile update cannot close until the baseline is rerun on the post-write exact head and returns 14/14, in addition to the existing operation contract, validator, evidence, readback and semantic gates.
- The standard runtime integration surface is `profiles/<slug>/contracts/runtime_binding.json` (`LF_PROFILE_RUNTIME_BINDING_V1`). It binds exact profile identity, canonical runtime schema, canonical validator, profile-local deterministic semantic utility, source-first/no-invention, fail-closed, exact-head evidence and post-update baseline requirements.
- Every created or updated runtime-bound profile must also declare `model_context`, `execution_partition` and `execution_budget`. The profile owns the semantic classification; the shared Profile Runtime owns projection, transport, deterministic materialization and resource preflight.
- B14 (`B14_DYNAMIC_ADVERSARIAL_SUITE`) measures quality, not only structure. The profile declares in `runtime_binding.adversarial_suite` (`LF_PROFILE_ADVERSARIAL_SUITE_V1`) where its output can be attacked: `base_example`, `blank_fields`, `case_duplicate_ids`, `injections` (its own risk lexicon, e.g. pressure phrases per language) and `valid_controls`. The trusted measurer (`validators/s26_adversarial_suite.py`), not the profile, fabricates the mutants from a seed derived from the candidate tree, so base and candidate see the same cases and a profile cannot memorise them. It runs the profile's own validators in an isolated child (cleared environment, no network, CPU/memory/file limits, timeout) and requires `min_catch_rate` of invalid cases caught and every valid control accepted. Cases differ per profile; only the method is common.
- B15 (`B15_TEXT_INTEGRITY_BATTERY`) measures one failure class every profile shares: text that looks present but carries nothing. In the same isolated run as B14 the trusted measurer injects its own list of universal attacks (invisible, filler, bidi, combining-only, punctuation-only and repeated-symbol strings) into the profile's declared `blank_fields` and requires at least 95% to be rejected by the profile's own validators. The profile declares nothing extra and cannot choose the attacks; a validator that only strips a few zero-width characters or compares against a short placeholder list fails B15 while still passing B14.
- `model_context.full_source_to_model` must be `false`; canonical full source remains authority/receipt evidence while the model sees only the declared bounded projection.
- `execution_partition` must classify every canonical root output field as `DETERMINISTIC`, `SEMANTIC` or `HYBRID`. Every deterministic root field must have a declarative materialization source; callers and canaries must never reconstruct this split.
- `execution_budget` must declare the bounded model input/output budget and resource class. Heavy semantic inference must fail closed before model invocation when the runtime host cannot satisfy its declared resource preflight.
- Profile-local specializations belong behind this common interface. Do not add new slug-specific branches to the shared runtime when the behavior can be expressed by the runtime binding.
- The update route never activates runtime, production, automatic promotion or business effects. Those remain separate governed operations.

This flow is: live learnings -> executable prevention checks -> canonical binding -> measure -> repair only the demonstrated delta -> rerun -> close only at the common S26 compatibility floor.

## CI profile-validator discovery contract

The repository's existing `Validate LF Packs` workflow invokes `skills/profile_creator/validators/validate_pack.py`. That validator is therefore the reusable discovery boundary for profile-local deterministic pack validation; no profile slug may be hardcoded as a privileged canary.

Rules:

- A governed profile opts into this CI boundary by materializing `profiles/<slug>/validators/validate_pack.py`.
- Profile Creator discovers every such entrypoint under `profiles/`, excluding template/private underscore directories.
- Each discovered validator executes exactly once and its stdout/stderr remains visible in CI evidence.
- A discovered validator failure fails Profile Creator validation; a later PASS cannot mask it.
- A profile without the entrypoint is not silently treated as validated; it is simply outside this deterministic CI contract until the profile publishes the entrypoint through its own governed update.
- Symlinked or out-of-tree validators are rejected.
- Discovery must remain generic: a future profile that publishes the contract is picked up without changing `.github/workflows/**` or adding its slug to Profile Creator.

This boundary proves only deterministic/profile-local validation at the exact checkout. It does not replace semantic judge execution, Router/direct behavioral evidence, runtime receipts, post-merge smoke, independent audit, runtime authorization or promotion.

## Blocking rules

Block or return when:

- Source authority is missing, contradictory or unresolved.
- ACT-0045 or the applicable asset is not verified.
- A required destination contract cannot be resolved.
- The request tries to create a final operational profile directly.
- The request enables runtime or production general.
- The output is only prose, filenames or prompt text.
- `PROFILE_PACK_CREATED` is claimed without a resolvable created candidate artifact.
- The resolved destination requires `manifest.json` and the candidate does not materialize it.
- The manifest contradicts profile identity, operation, candidate/read-only status, runtime or automatic-impact boundaries.
- The candidate lacks developed contract/schema/judge/evals/handoff/evidence required by the deterministic depth gate.
- A user-facing profile exposes internal orchestration metadata without a protected output boundary.
- `depth_gate.candidate_ref` differs from `deliverable_artifact_ref`.
- Producer depth or deterministic intake is presented as semantic Quality Pack approval.
- A full handoff outcome is claimed while a required receiver layer remains unexecuted.
- A profile update lacks a fresh Learning Preflight or canonical pre-write execution binding.
- A matched EKB prevention is unmapped, unexecuted, duplicated, stale or outside the exact target scope.
- Read-only profile evaluation would require importing or executing target profile code.
- The request creates narrow one-off rules instead of reusable mother rules.

## Expected statuses

- PROFILE_PACK_CREATED
- RETURN_TO_ORCHESTRATOR
- RETURN_TO_WORKER_FOR_SELF_REPAIR
- BLOCK_PIPELINE

## Targeted evidence drilldown — shared creator/updater candidate (PE10)

Before concluding a material diagnosis in `CREACION_PERFIL_LF` or `ACTUALIZACION_PERFIL_LF`, apply the conditional read-only protocol in `contracts/targeted_evidence_drilldown_v1.md` with `TARGETED_EVIDENCE_ACQUISITION` and `VERIFIER_GUIDED_SEARCH`. Perform one discriminating descent per unresolved material limit, go deeper only for a newly observed material uncertainty (up to three levels), and stop on resolution, falsification, or no marginal new evidence. Do not force a full inventory or all modules on every request.

Before choosing any repair, inspect the exact current/authorized evidence for every material surface that repair would touch, separating declaration, textual mention, static call-site, observed execution, historical/as-of, and independent authority. The local nonexecuting planner `validators/evidence_drilldown_v1.py` emits `new_probes`, `blocking_codes`, and `repair_selection_admissible` (DESIGN ONLY). A blocked or unverified material surface cannot be silently included in the chosen repair.

This is a candidate method for both operations, not a runtime cutover or a replacement for S26/EKB learning preflight, current source bindings, bound output-validator parity, Quality Pack or Merge Train. No auto-execution, provider attestation, READY/DONE or profile write follows from a planner result.

## Medición de consumidores y lecturas de definición — Creator/Updater

Ante cambios materialmente vinculados a funciones, ejecutar el análisis de fuentes read-only de validators/measure_dependencies_v1.py conforme a contracts/dependency_consumer_measurement_v1.md. Diferenciar llamada de lectura de definición, arista declarada de arista léxica, y no equiparar 0 consumidores con bajo riesgo. No obliga a un censo global en cambios locales; la adquisición es focal y sujeta a EKB/autoridad. Esta capacidad es candidata, no habilita runtime ni reemplaza el planificador de profundización o los gates existentes.
