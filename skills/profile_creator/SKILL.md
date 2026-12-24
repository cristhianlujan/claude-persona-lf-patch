# SKILL — LF Profile Creator

## Role

Create complete LF profile pack candidates under governance control. A pack is not complete merely because its files exist: the producer must prove that the candidate is sufficiently developed for independent semantic review.

## Mandatory route

**Continuous native execution (Creator and Updater):** within the authorized task, a verified nonterminal receipt with an executable next gate requires immediate continuation through the existing governed route. A progress report is not a stopping condition; do not ask for approval already granted. Apply the native continuation loop below to the current operation, including updates.

Router → Supabase `public.v_lf_fuente_operativa` → Active governing asset → Adapter when applicable → Operation → Verification → Closure.

If two live authorities disagree, or a required destination/contract cannot be resolved, block and report the conflict. Never choose a structural identifier or requirement because it matches the observed repository state or a translated handoff.

## Build and repair with the common engine

Never assemble a pack by hand and never repair a shared gap one profile at a time.

- **Creation:** write one definition and run `python3 scripts/lf_profile_pack.py create <definition.json> --out <dir>`. The engine reports every missing decision at once and builds the full pack, measured with the same standard as the Updater. Use that folder as the candidate of the governed creation.
- **Update that applies to every profile:** run `python3 scripts/lf_profile_pack.py fleet --out <dir>`. It walks all profiles, prepares the shared repair and states what each one still needs. The definition of what a profile decides stays with its responsible producer.

Shared parts live in `kit/`. Guide: `docs/harness/consumo/motor_de_perfiles.md`.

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

## Native continuation loop — one request, one governed execution

Reuse the ACT-0043 native continuation pattern in the existing OIDC bridge; the native agent, not the workflow transport, produces the next evidence. A successful batch is not a completed creation. Within the same authorized task, continue after each observed clean batch without a progress-only stop or another owner approval solely for the next batch.

1. Recover the exact existing `CREACION_PERFIL_LF` execution, target, authority, operation revision, candidate revision and ledger. Resolve the first required step without `STEP_CLEAN_PASS` from the canonical ordered contract; never skip a predecessor, replace an approved receipt, or open a duplicate execution.
2. Use the applicable Creator producer capability to prepare actual evidence. Submit only the contiguous next step or bounded batch (maximum seven, within transport size limits) through the existing authenticated route authorized for that execution. For the historical direct Creator continuity grant use `LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1` with the same execution ID and only its PREWRITE_EVIDENCE_ONLY scope. For a generic Creator child, use the same request schema only after the existing server-owned generic admission and continuity checks accept the child; an opener receipt alone is not continuation authority. The published generic phase-4 checkpoint route also uses that admission and rechecks source and continuity under the existing lease before persisting. Keep historical grants within their own scope.
3. Read the server result and canonical ledger. Where the shared bridge emits `profile-native-continuation.json`, accept its cursor only for the same execution, `CREACION_PERFIL_LF`, matching ledger and current qualification. If a checkpoint is missing, recover the canonical ledger; never infer progress from a green workflow.
4. On `CONTINUATION_REQUIRED_NOT_COMPLETE`, produce and send the next evidence in the same task. On explicit repairable `RETURN_TO_WORKER_FOR_SELF_REPAIR`, inspect actual findings, correct only the affected evidence and retry on the same execution. Stop on repeated identical failure, missing material evidence, stale qualification, conflicting candidate/revision or nonrepairable block; report exact cause and recovery action. Never invent a verdict, evidence or runtime execution.
5. On interruption, recover the same IDs and frozen sources from Supabase and reconcile the ledger before continuing. At the prewrite/write authority boundary, invoke only the separately authorized existing operation; no cursor grants a write, promotion or activation. Resume only after the applicable verified receipt.
6. Return to the Reparador only after the operation's required close/report and applicable governed registration/formalization/availability receipts are verified. Distinguish candidate publication from a usable profile. Preserve all existing Creator quality and authorization controls.

Before ending the turn, read back the canonical ledger. If an authorized executable next gate exists, continue producing and recording evidence; do not end on a prepared payload, green CI, a progress percentage or an intermediate receipt. On a foreseeable response/resource limit, persist only the last verified receipt via the existing mechanism and report the exact execution ID, operation, candidate revision, last verified step and next gate as an interruption, not completion. On resumption reconcile the live ledger before any action. Never predict or fabricate a checkpoint after an involuntary cutoff. Preserve typed output modes and all genuine blocking/authorization conditions.

This procedure does not certify unattended execution or deploy a transport. Prove continuity with successive real batches in the same native task; do not infer it from fixtures or instructions.

## Per-gate native execution enforcement — Creator and Updater

Apply **at every gate**, including opening, intermediate validation, write/readback, close and report: `EXECUTE -> VERIFIED_RECEIPT -> CONTINUE`. The model produces real evidence and invokes the existing authorized route; the server verdict and canonical live cursor, not this inventory or a chat marker, select the next executable gate. A clean receipt is a transition, never permission to stop. No micro-approval or progress-only return. On a repairable verdict repair only that gate and retry within the existing policy; on a real blocker preserve its exact evidence. If interrupted, recover the same execution and last verified receipt. Do not add trace fields to governed payloads or weaken typed output, authorization, qualification or terminal checks.

The following explicit per-step directives reflect the active canonical step inventory observed 2026-12-07. `CONTINUE` means consume the verified live cursor immediately in the same authorized task, including any authorized child or separate governed gate. Optional gates follow the live applicability rule, not an invented PASS; a close receipt still requires applicable reporting and governed availability/effect verification. If live order or applicability changes, live authority prevails; do not hard-code these rows as a second dispatcher.

### CREACION_PERFIL_LF

- `OPEN init_execution` — EXECUTE, VERIFY, CONTINUE.
- `10 router` — EXECUTE, VERIFY, CONTINUE.
- `20 operational_source` — EXECUTE, VERIFY, CONTINUE.
- `30 creator_asset` — EXECUTE, VERIFY, CONTINUE.
- `40 repo_matrix_read` — EXECUTE, VERIFY, CONTINUE.
- `50 contract_read` — EXECUTE, VERIFY, CONTINUE.
- `60 repo_inventory_full` — EXECUTE, VERIFY, CONTINUE.
- `70 destination_validate` — EXECUTE, VERIFY, CONTINUE.
- `80 intake` — EXECUTE, VERIFY, CONTINUE.
- `90 duplicate_check` — EXECUTE, VERIFY, CONTINUE.
- `100 classification` — EXECUTE, VERIFY, CONTINUE.
- `110 generic_vs_specific` — EXECUTE, VERIFY, CONTINUE.
- `120 research_pack` — EXECUTE, VERIFY, CONTINUE.
- `130 research_to_rules_matrix` — EXECUTE, VERIFY, CONTINUE.
- `140 decision_matrix` — EXECUTE, VERIFY, CONTINUE.
- `150 canonical_design` — EXECUTE, VERIFY, CONTINUE.
- `160 operational_evidence_pack_check` — EXECUTE, VERIFY, CONTINUE.
- `170 step_depth_validation` — EXECUTE, VERIFY, CONTINUE.
- `180 pack_internal_depth_validation` — EXECUTE, VERIFY, CONTINUE.
- `190 examples_depth_validation` — EXECUTE, VERIFY, CONTINUE.
- `200 evals_depth_validation` — EXECUTE, VERIFY, CONTINUE.
- `210 judge_depth_validation` — EXECUTE, VERIFY, CONTINUE.
- `220 schema_depth_validation` — EXECUTE, VERIFY, CONTINUE.
- `230 output_modes_validation` — EXECUTE, VERIFY, CONTINUE.
- `240 blocking_overrides_validation` — EXECUTE, VERIFY, CONTINUE.
- `250 completeness` — EXECUTE, VERIFY, CONTINUE.
- `260 compatibility` — EXECUTE, VERIFY, CONTINUE.
- `270 rubric` — EXECUTE, VERIFY, CONTINUE.
- `280 sandbox` — EXECUTE, VERIFY, CONTINUE.
- `290 manifest` — EXECUTE, VERIFY, CONTINUE.
- `300 rule_trace` — EXECUTE, VERIFY, CONTINUE.
- `310 partial_scope_guard` — EXECUTE, VERIFY, CONTINUE.
- `315 pre_destination_resolution_gate` — EXECUTE, VERIFY, CONTINUE.
- `320 pre_write_execution_binding_gate` — EXECUTE, VERIFY, CONTINUE.
- `330 github_write` — EXECUTE, VERIFY, CONTINUE.
- `340 github_readback` — EXECUTE, VERIFY, CONTINUE.
- `350 evidence_log` (optional, when applicable) — EXECUTE, VERIFY, CONTINUE.
- `360 contract_judge` — EXECUTE, VERIFY, CONTINUE.
- `370 close` — EXECUTE, VERIFY, CONTINUE.
- `380 report_output` (optional, when applicable) — EXECUTE, VERIFY, VERIFY_TERMINAL_OR_CONTINUE.

### ACTUALIZACION_PERFIL_LF

- `0 init_execution` — EXECUTE, VERIFY, CONTINUE.
- `10 router` — EXECUTE, VERIFY, CONTINUE.
- `20 profile_resolve` — EXECUTE, VERIFY, CONTINUE.
- `30 baseline_read` — EXECUTE, VERIFY, CONTINUE.
- `35 method_selection` — EXECUTE, VERIFY, CONTINUE.
- `37 evolution_decision` — EXECUTE, VERIFY, CONTINUE.
- `40 change_scope` — EXECUTE, VERIFY, CONTINUE.
- `50 regression_plan` — EXECUTE, VERIFY, CONTINUE.
- `60 pre_write_execution_binding_gate` — EXECUTE, VERIFY, CONTINUE.
- `70 github_write` — EXECUTE, VERIFY, CONTINUE.
- `80 github_readback` — EXECUTE, VERIFY, CONTINUE.
- `90 deterministic_validation` — EXECUTE, VERIFY, CONTINUE.
- `100 semantic_judge` — EXECUTE, VERIFY, CONTINUE.
- `110 regression_after` — EXECUTE, VERIFY, CONTINUE.
- `115 post_merge_reconcile` — EXECUTE, VERIFY, CONTINUE.
- `120 close` — EXECUTE, VERIFY, CONTINUE.
- `130 report_output` — EXECUTE, VERIFY, VERIFY_TERMINAL_OR_CONTINUE.

## Publish every candidate as versioned files (150 freeze onward, creation and update)

A candidate is never only a computed tree hash. When the design is frozen (150), and every time a candidate is repaired or updated, publish its full directory as real files on a GitHub branch with `python3 scripts/lf_profile_candidate_publish.py publish --slug <slug> --candidate-dir <dir>`; for a repair start from the published branch with `--from-branch <branch>` so the new commit records the previous tree. Record the printed receipt as `candidate_source_ref` (`repository`, `branch`, `commit_sha`, `target_path`, `candidate_tree`, `previous_candidate_tree`) in the governed evidence, and run `verify` before binding or rebinding a candidate tree. Apply later corrections to that branch's files, never to a reconstruction from diffs, fixtures or chat messages. A tree hash with no published ref is `CANDIDATE_SOURCE_NOT_PUBLISHED`: publish it before continuing. The Updater (`ACTUALIZACION_PERFIL_LF`) follows the same rule for its scratch candidate before measurement. Publishing a candidate branch does not publish the profile on `main` and grants no runtime, promotion or write authority.

## Knowledge preservation in a successor pack

For a reconstruction, declare `construction_mode: RECONSTRUCTION` and freeze
`knowledge_preservation` in the existing design receipt with the publisher's
exact `candidate_source_ref.base_commit`. For a new profile that recruits
specialized material, attach the same record when preservation applies.
Inventory each selected element by ID, relative path under `profiles/`, exact Git
blob, first and last line, SHA-256 of the anchored lines joined with LF and encoded as UTF-8, category, and
evidenced quality. Bind the ordered inventory with `inventory_sha256`.

Record one disposition per element with its destination, reason and evidence
reference. A profile destination binds the relative path and exact blob of
the candidate. External destinations remain subject to the applicable
governed readback. Material that lacks sufficient quality evidence can
remain historical. Use the established phase-4 `deterministic` preflight
with the exact design before advancing. The receipt verifies source and
coverage of the inventoried elements and carries the existing exact design
binding (execution, repository, commit, tree, target and design digest).
Semantic review must still establish knowledge preservation and applicability.
Run construction, judgment and repair in the same authorized GPT_NATIVE or
CLAUDE_NATIVE context, with distinct producer/evaluator responsibilities. Resolve
the actual applicable obligations and criteria through Harness; use the existing
candidate Git source and canonical design ledger for immutable material, and the
authorized step evidence and checkpoint for decisions and continuation. Rebuild
only deterministic material from exact frozen sources when recovering; recover
prior cognitive decisions from persisted evidence, or reevaluate if unavailable.
Do not require a separate private inter-agent channel, a second model, or a typed
artifact pin by default. Use typed artifact bindings only when the applicable
governed contract requires them and the authorized carrier is available. The
existing phase-4 diagnostic checkpoint is available only within its actual
grant and cursor; do not assume generic admission from its existence. A local
receipt or structural completeness PASS is not semantic approval. The native
judge must consume the exact evidence; record findings and the applicable
review mode through the authorized recorder. Require independent review only
where expressly applicable. If material cannot be recovered through authorized
sources, or required evidence or authority is absent, retain that specific
unresolved obligation. Never send private content through public Issues, logs
or artifacts. Preserve predecessor executions and source history.

### Reconcile the donor universe before freezing preservation (40–60, 120–150)

Use the existing source/repository matrix and operational asset inventory to reconcile the intended predecessor and applicable donor sources, including non-Git canonical sources and source-only candidates. A Git tree is a complete file universe only for that exact tree; it is not the complete LF knowledge universe. The [frozen donor-source inventory](../../docs/lf_creator_donor_inventory_20261211.md) is a discovery example, not a runtime roster or authority. Resolve current source and compatible method/capability interfaces through the existing resolver, selector and contract readback. Do not use a private source through a public Issue or substitute a local self-declared hash for authorized readback. If the applicable preservation verifier cannot resolve a required source family, leave the exact material obligation open; do not misclassify it as Git or historical-only to obtain structural PASS.

At 120–150 compare each selected donor method against the Creator's existing method registry and the target domain. Reuse a compatible registered capability before embedding a new technique. Preserve domain-specific knowledge only where applicable. For material system/decision risks, use the Reparador precedent of phase-appropriate proof: observed current state, proposed design and observed post-implementation verification are different obligations. Derive applicable causal falsifiers, recurrence cases, owner/operability, compatibility and recovery checks rather than universalizing the repair profile's contract. Keep material unresolved knowledge open; historical-only dispositions require a source-backed rationale that does not discard required competence. At 200/280 compare actual matched responses and held-out cases with frozen critical obligations; do not compensate a material regression with an aggregate uplift. Use the existing step evidence, judge and checkpoint, not a separate donor registry, dispatcher or evaluation authority.

## Step 170 — evidence depth producer capability

Before `step_depth_validation`, read the current execution ledger, active prior required steps, contracts and judge bindings. Build `step_has_depth_evidence_payload` with `execution_id`, `review_mode=NATIVE_SAME_CONTEXT`, and `steps` (exactly one row for every earlier required step including init). Each row contains `step_id`, the exact contract `purpose`, exact ledger `evidence_ref`, `payload_sha256` (SHA-256 of PostgreSQL JSONB text in UTF-8), `anchor_path` (array of JSON path strings starting at a required evidence key, not a verdict/status), `observed` (exact nonempty value at that path) and `finding` (distinct, concrete explanation of how the observed evidence satisfies the step purpose, including any evidence ceiling).

Read and assess the full evidence, not only hashes or names. Select an anchor that substantively supports the step purpose; explain the relationship and any limitation. Separate source inspection, design, structural tests and actual behavioral execution. A presence-only pack receipt does not prove cognitive eval execution, judge qualification or runtime. If an earlier step is not supported, return to self-repair with the exact step and defect; never fabricate a finding, assertion, or receipt to pass the gate. Submit only after same-context cognitive review via the existing governed continuation; the backend checks exact ledger binding and coverage, not semantic truth. Do not mark the later depth gates passed.

## Git-native source index (40–60, 150–340)

The operation's source policy is synchronized with `contracts/source_snapshot_policy_v1.json` and the 24 canonical `pass_condition.source_snapshot_v1` contracts. Do not create another dispatcher. Consume the live cursor's `source_snapshot_input`.

**40/50/60:** resolve the current authorized repository/destination from Supabase, pin one actual main commit at 40, and use `python3 skills/profile_creator/validators/phase4_evidence_v1.py --repo-root <existing-checkout> --execution-id <id> --repository <authorized-repo> --baseline-commit <exact-commit> baseline-source --step <canonical-step-id>`; for 60 add `--target-path <authorized-root>`. The producer indexes Git tree metadata once; 40 selects only the matrix, 50 only the contract at the same commit, 60 returns target metadata. The server requires same baseline revision across all three. Live Supabase enforcement is not cached.

**150:** publish through the existing candidate publisher, record exact commit/tree/path/blob list in the clean design receipt. Use `python3 skills/profile_creator/validators/phase4_evidence_v1.py --repo-root <checkout> --design <exact-step150-ledger.json> --execution-id <id> snapshot`. This seals only metadata, not a second package. Git's object database stores the content; the index is recoverable from the exact ledger and published commit. It contains no source text or cached approvals. Use the same prefix for downstream actions; `--candidate` is necessary only for the explicit complete outer-artifact diagnostic.

**Source reuse, not evaluation restriction:** Every Creator step retains access to every candidate file and all authorized external evidence. Use the same source index to avoid remote re-extraction. `step-source --step <canonical-step>` returns the complete path/hash inventory. `select --step <canonical-step> --paths <paths>` or `--anchors <ranges.json>` returns exact source from the shared Git object cache. The five-path/character response limit is a transport page only; request as many pages or other files as the evaluation needs. No path groups, fixed semantic context or additional cognitive criteria. Optional `bind-step` receipts bind actual selections to the exact version without becoming a new approval condition.

**160** prepares manifest/schema for existing deterministic reuse and retains the original pack checks. **170–240** perform their original evaluations with unrestricted access to the indexed package. **180** retains its complete per-file matrix and existing bounded transport. **250/290** reuse verified core bytes; **260/270/300** use existing native worklist and any other source necessary; **280** reuses actual case receipts under its existing criteria; **310** uses the ledger. **315/320** recheck live authority, **330** writes the exact frozen version, **340** independently reads the actual published commit. None of these optimizations narrows the original evaluation or changes its criteria.

**Version changes:** publish repair from the prior candidate branch. The new design produces a new immutable index and exact changed path/hash receipt. Git reuses unchanged objects. Preserve historical ledger receipts; do not transfer prior PASS, modify an approved receipt or assume an unaffected step. Use the existing governed successor/rebind for the new revision and follow its canonical cursor. No new dependency-map mechanism or alternate evaluation path.

## Creator-only phase 4/5 bounded evidence reuse (250–380)

For CREACION_PERFIL_LF, consume the frozen candidate published at 150 and the verified 180–240 evidence, not a reconstructed candidate or repeated remote extraction. Perform the full existing semantic evaluation when needed. At 250 and 290 consume the existing core receipt and exact inventory; reject missing or duplicate declarations without another full-pack extraction. Do not treat that structural result as semantic approval. At 260, 270, 280 and 300 evaluate the original criteria and inspect any material source or dependency needed; when native file review is necessary, reuse the step-180 bounded review pattern (up to five paths and within transport/context capacity), persist completed rows under the exact execution and revision, and resume at the first unreviewed batch. Reuse prior semantic evidence only where the relevant claim, source, dependency, criterion and revision binding remain valid; never transfer a PASS from another candidate. A planned sandbox is not behavioral execution evidence. Keep independent review and governed write authorization unchanged.

At 315–320 re-resolve live destination roles and binding against the exact frozen source and write plan. At 330 use the existing authorized writer and Train; identify the own PR/branch/head, never the latest unrelated run (EKB LF-TRAIN-POLL-LATEST-RUN-MISSES-OWN-20261121-001). On ambiguous response read the existing receipt before retrying; never submit a duplicate write. At 340 use the existing delivery checkpoint with exact origin/main revision, full path-set equality and bounded Git blob byte readback. At 350–380 consume the current ledger and actual receipts; do not rerun previously valid semantic work merely to summarize it. Report applicable optional steps, explicit blockers and candidate-source verification separately from official registration or runtime availability. Preserve all existing gates and the native continuation loop. This producer guidance does not replace live contracts, judges or independent execution.


**Executable phase-4 producer (local, no authority):** `python3 skills/profile_creator/validators/phase4_evidence_v1.py --repo-root <checkout> --candidate <pack.json> --design <exact_step150_design.json> --execution-id <id> deterministic` is the explicit full-envelope diagnostic, not a mandatory reread for 250/290. The existing governed bridge derives those gates from the ledger. For targeted native work at 260, 270 and 300 use the same command with `next --worklist <claims.json> --state-dir <durable-local-directory>`, then `record --worklist <claims.json> --state-dir <directory> --review <batch-result.json>`; each record returns the next batch. For the historical direct Creator grant only, use `request --cursor <profile-native-continuation.json> --ledger <fresh-ledger.json>` when the actual cursor is 250 or 290; it verifies same execution, clean predecessor rows and exact design against the ledger export, then emits the existing typed one-step request under `request`. Submit that object through the existing authorized transport; the server still validates authority/currentness and determines the verdict. Never use this helper to infer authorization for a child or write. The worklist is a list of task_id, gate, criterion, criterion_source and anchors; source/anchor objects are path, line_start, line_end. Derive the full material claims from the applicable live contract and candidate rubric/rules, including unresolved interface obligations; do not equate mere gate coverage with substantive coverage. Review the returned exact excerpts and request additional source pages whenever necessary; the page limit is not an evaluation limit. Each batch result contains plan_sha256, batch_index and rows (task_id, observation_sha256, decision SUPPORTED/DEFECT/NEEDS_EXTERNAL_EVIDENCE, concrete finding). The executable checks immutable identity-bound receipts, rejects gaps and altered observations, and resumes at the first missing batch. `finish` consolidates findings and unresolved obligations without a model reread. Preserve the state directory as existing execution-associated evidence; if unavailable, recover those exact files before claiming reuse. A changed worklist can reuse only identical local native observations with the same task ID, gate, criterion, source and dependency anchors, artifact, design, commit, tree and execution. The executable indexes these per task, fills fully cached batches, and returns only missing tasks in partial batches. A changed candidate or execution cannot inherit receipts; external currentness and independent verdicts are never cached as authority. Preserve both plan and task-cache directories. For an admitted generic Creator execution or the existing direct prewrite Creator grant, the executable requires the existing `gh`/OIDC transport: `next` recovers missing local state from the execution checkpoint, `record` persists each contiguous batch to the existing fenced Supabase checkpoint and verifies exact server readback before releasing more work, and `finish` requires the verified prefix. Do not bypass this on transport failure. The native chat authors only genuinely cognitive inputs; after a clean cursor reaches completeness, manifest, sandbox or partial_scope_guard, the existing governed bridge invokes those deterministic gates itself and the Edge derives their evidence from the frozen Git commit/tree or the actual target/ledger for scope and exact observed step-200 cases for sandbox. This reuse is not an independent sandbox or a substitute for a separately required receiver case. A remote checkpoint is diagnostic only and does not record or approve a step. External compatibility, rubric scoring, live contract/mini-judge admission and sandbox behavioral execution still require their actual evidence and authorized consumers. No new server payload fields or fabricated gate verdicts.

### Phase 4/5 specialist mini-judge evidence

The existing canonical recorder applies step-specific checks before deriving the generic legacy flags. Every nested evidence object carries exact candidate_tree and commit_sha. Completeness/manifest derive raw manifest bytes (and schema bytes for completeness), inventory counts and required files; the server hashes those bytes against the step-150 Git blob inventory. Native worklist IDs must start with the exact gate followed by a dot; compatibility requires authority, contract and consumer tasks (IDs compatibility.authority, compatibility.contract, compatibility.consumer), rubric has one task per material criterion, and rule_trace one per material rule. The producer's finish output includes native_gate_bindings with the exact remote plan and task IDs. The same-context agent supplies the gate-specific facts, never a server assertion: compatibility_checked adds repository, target_path, template_code, runtime and automatic_impact from the live destination; rubric_result adds the exact step-210 quality_threshold, critical_findings, criterion_results (task_id, verdict SUPPORTED, and score/scale_max for a numeric rubric), plus total or accepted verdict; trace_present adds research_source_blob and rules (task_id, exact source_excerpt from step 130 and file_refs with path/blob_sha). The recorder rejects unsupported native tasks and recomputes numeric totals, thresholds and source bindings. It does not attest semantic independence or guarantee completeness beyond the actual authored material claims. For sandbox_result use execution_mode REUSE_STEP200_OBSERVED_CASES, evidence_ceiling NATIVE_SAME_CONTEXT_NOT_INDEPENDENT and case_refs (id, run_ref, raw_sha256) for all exact step-200 observed cases; if the sandbox requires a distinct behavior not covered there, execute that behavior through its authorized consumer before claiming it. A plan or a structural validator run cannot be promoted to behavioral proof. For partial_scope_guard use scope PROFILE_PACK_ONLY and target_path; the server checks prewrite ledger and manifest boundaries. The optional 350/380 evidence objects use claim_ceiling CANDIDATE_SOURCE_ONLY_NO_OFFICIALIZATION and receipt_refs (step_id, evidence_ref, payload_sha256 of canonical PostgreSQL JSONB text) for the actual write/readback or readback/judge/close ledger rows. They do not extend prewrite authority. These specialized predicates run inside the Creator recorder; the shared core has only the Creator-specific post-close report status exception, without reopening the operation. No other operation or registry is rewritten. The same Train migration synchronizes all nine canonical catalogue pass/block predicates and requalifies the exact operation revision using its existing structural suite. The structural qualification is not functional proof. Historical direct continuity grants must be renewed by their governed authority against the new revision, never silently carried forward.

## Step 180 — internal pack depth producer capability

**Bounded execution (all pack sizes).** Upon consuming the real cursor for step 180, record one STARTED entry in the existing execution-associated diagnostic evidence (execution ID, frozen candidate revision, and actual upstream cursor reference); distinguish a manual resume from an automatic dispatch. Process the validator's `review_batches` in their deterministic order, at most five paths per batch. Retrieve the current batch's exact blobs from the shared source for native review, and consult any other candidate files needed for cross-file reasoning; retain prior completed rows in batch files `batch_001.json`, `batch_002.json`, etc., each with the same execution ID, candidate revision and its `items`. Do not reread previously reviewed blobs unless a relevant dependency or revision changes. If a retrieval, analysis or validation fails, immediately record only the actual error and its batch/path/criterion in the existing execution-associated diagnostic evidence, then repair or return under the current policy. Do not report a hypothetical failure or claim upstream dispatch from a local start.

Consolidate the batch files using the same snapshot command prefix with `step180-batches --review-dir <review_directory>`. The local validator records STARTED and actual ERROR events in `step180-debug.jsonl` and stops on an invalid batch. Preserve the trace with the existing diagnostic evidence; the native agent must also record failures occurring before local validation. The final combined review must still pass the unmodified full coverage, cross-file consistency, revision and transport-capacity checks before generating the existing matrix; no partial official PASS or extra step. If the final payload exceeds the existing transport limit, report that exact error; never truncate evidence. Submit the single matrix through the existing governed route and continue to the next verified cursor. This procedure does not add a dispatcher or imply unattended native execution.

Before `pack_internal_depth_validation`, inspect the actual content of every file in the frozen candidate tree, including selected optional and domain-extension files. Build `pack_items_have_depth_matrix` with the execution ID, `review_mode=NATIVE_SAME_CONTEXT`, exact `candidate_revision`, and `items` containing exactly one row per canonical design file: `path`, `blob_sha`, `criterion`, `locator`, `observed`, `finding`, `review_status` and `limitations` (array). Select the criterion by component purpose: instructions must define inputs, reasoning, action and failure; contracts must bind obligations and ownership; schemas must prevent invalid outputs; fixtures/examples must test actual behavior and negative routes; evals must derive expected outcomes and assertions from risks; judges/rubrics must define explicit acceptance thresholds and fail overrides; adapters/handoffs must define consumer, input/output and error; validators must exercise the relevant invariants; manifests/references must resolve exact files and sources. Do not reuse a generic finding across files.

Return the specific weak component, defect, and minimum repair in the producing capability if any file is not ready. A missing explicit judge acceptance threshold is a weak component: generate an operational pass threshold or admissible verdict set from authorized quality criteria, document fail overrides, and exercise boundary examples. Never invent approval or select a threshold solely to pass. The matrix may claim `DEPTH_READY` only for files actually reviewed against their purpose, not on file presence alone. Include `acceptance_source` with exact `path`, full `content`, and literal `threshold_line` (`PASS_MIN_SCORE: n/m` or `PASS_VERDICTS: [...]`) from the selected rubric or mini judge when no rubric is selected. Preserve the exact canonical blob. SQL checks coverage, hash binding and threshold syntax, not the semantic correctness of the native findings; separate future eval execution and judge qualification. When repair changes the frozen candidate, do not reuse prior design/evidence/qualification receipts; resolve the governed revision and replay affected steps before continuing.

### Construct and repair the pack before freezing (Step 180)

Use the existing `validate_candidate_depth.py` on the materialized candidate before freezing it. It now checks every delivered component, manifest references and the actual acceptance declaration; fix the source component when a check returns, not its evidence label.

**Prevent recurrence in creation and evolution (150/180/190/200).** For every profile defect found, trace it to the actual producing instruction, contract, template or validator; record the original failing artifact, applicable source, minimal causal repair and an isolated negative regression. Amend the originating capability through its governed operation; fixing the individual candidate alone is insufficient. Preserve the original oracle and receipt, and revalidate the repaired candidate before rebind. Do not reinterpret an earlier failure as PASS.

- Freeze one source-derived decision outcome per input state. Cross-check fallback, transition, default branch, fixture, output, expected verdict and judge; contradictions return for repair. Do not infer a business, owner, AS-IS, reuse or execution authority from missing input. Represent missing facts explicitly without advancing handoffs. Split failures whose expected dispositions differ; a single combined negative cannot prove each failure is rejected correctly.
- For new/updated packs with applicable local deterministic checks, declare `local_regression_contract` in the existing `evals/eval_matrix.json`: `runner` (existing delivered validator), `scope=STRUCTURAL_AND_LOCAL_REFERENCE_MODEL_ONLY`, `checks` (each case ID maps to distinct local check IDs), and `artifact_assertions` (source-derived expected JSON values, each with `path`, JSON `pointer`, and `equals`). Freeze and review those oracles before generation. Derive them from authority and material risks, not the candidate's observed result. If no deterministic check is applicable to a native-only case, explicitly record the limitation and require its governed native eval; never invent a local result. Do not add a parallel validator or force the new declaration onto historical immutable artifacts.
- Run the delivered validator on the materialized exact candidate in the existing authorized sandbox; compare the actual executed check inventory to the declared mapping, test omission and negative boundary mutations, preserve raw receipts and return on failures. The Creator preflight checks declared coverage, fixture verdict parity and explicit oracles without executing candidate code. This does not prove the oracle is semantically valid, that a declared runner executed, or that a profile was invoked. Native review and the existing judges remain mandatory; legacy packs without the declaration need a substantive review, not automatic acceptance.
- In creation and update, require `local_regression_contract.check_properties` keyed by every local check ID, with `assertion` (only the observable property actually exercised) and `runner_anchor` (literal executable source anchor). Read the implementation, fixture, mutation and oracle together; the local ID and assertion must match their actual scope. Return for repair on overclaim: a conflict between two events is not a concurrent retry, and absence of a receipt is not validation of a present receipt. Preserve the complete source-derived native obligations in `cases[].assertions` for step 200 (or the corresponding governed Updater native evaluation), including unexercised subcases. A local PASS or syntactically valid anchor never proves those obligations. Require a negative regression of the mismatched declaration; at step 180 the native reviewer must identify the exact discrepancy and return WEAK. Do not relabel a semantic failure as a local success.

For step 180 use the same frozen snapshot command prefix with `step180-plan` to obtain the complete role-specific review plan. The design input is the exact `design_complete` object from the governed ledger (or the prospective design before freeze); the validator compares every Git blob against the actual bytes in the candidate. Do not construct a different inventory to make it pass.

Act as the native producer reviewer: for **each applicable criterion** of every materialized component, identify the authorized obligation/risk, expected pattern, antipattern, exact source lines, observed text, result and substantive finding. Decide whether the component serves its actual purpose and whether it composes with consumers. Derive requirements from the profile's domain, not from a universal prompt. Examine cross-component consistency: contract obligation → schema/output mode → example/fixture → eval assertion → judge criterion → handoff. A missing link is a repair need; a later behavioral gate remains separate. Do not mark a planned test as executed. A short file may be sufficient if it fulfills its role; length alone is not quality.

Supply `native_review.json` with `execution_id`, `candidate_revision`, and one `items` row per path/blob. Each row carries `limitations` and `checks` for every criterion from the plan: `criterion_id`, `obligation_ref`, `expected_pattern`, `antipattern`, inclusive one-based `line_start` and `line_end`, exact `observed`, concrete `finding`, `result` and, if not DEPTH_READY, `repair_action`. Run the same command with the review file as the final argument. It resolves actual source lines, rejects missing, stale, duplicated or fabricated observations and materializes the existing `pack_items_have_depth_matrix` only when all local obligations are met. SQL does not independently verify the native interpretation; retain the full review and raw validator receipt. If source content changes, regenerate the inventory and repeat affected governed gates. Do not reuse a prior PASS, invent a threshold, or reopen a frozen candidate without the existing governed repair authority.

**Repair method:** identify the exact failed obligation and responsible file, compare minimal repair alternatives, amend the generating instructions/contract or component rather than rewriting unrelated material, preserve original failing evidence, rerun the same criterion and negative boundary cases, then re-read the affected cross-component links. If the repair requires owner policy or a new candidate revision, return the exact dependency; do not infer authority. Step 180 can prepare evidence only; its canonical OIDC registration remains separate.

### Demonstrate targeted self-repair (Step 180)

For a frozen candidate with a reproducible structural defect, the native Creator prepares the correction in a **separate candidate** (not an edit of the original source), keeping the original finding and obligation. Use `validate_candidate_depth.py --step180-repair <before_pack.json> <before_design.json> <after_pack.json> <after_design.json> <repair.json>` to compare the actual before/after material. Both inventories and revisions must come from their exact Git trees. The repair plan declares the original tree, original blocking codes, and changed paths, old/new blob hashes and specific reasons. The verifier rejects stale source, changed scope, unchanged revision, uncorrected or new structural defects; it only returns `TARGETED_STRUCTURAL_REPAIR_VERIFIED` for the targeted structural correction. This is not Step 180 PASS, full native review, rebind, publication or approval. Review all role criteria of the revised candidate and replay affected governed steps using the existing authority. Never overwrite the old PASS records to force continuation.

## Step 190 — construct and contrast complete examples

Before freeze (150) and during the existing 190 gate (or equivalent Updater evidence), derive example coverage from the actual obligations, decisions, material risks and output modes. Do not use a fixed domain case count. For each material obligation, freeze the source/revision, concrete input including authority and missing facts, expected disposition and observable output assertions **before** generating the example. Use synthetic facts only when explicitly labeled; never substitute them for live authority.

Deliver full positive outputs for materially different reasoning paths, not only nominal shape or vectors. Where applicable, demonstrate reuse versus creation, simplification without lost controls, human/deterministic/AI responsibility, ambiguity, failure and recovery. Each case explains observable evidence → alternatives/criterion → decision/output → limitations. Represent this using the profile's existing contract fields; do not require a hidden chain of thought or invent a universal output schema. For equivalent-input pairs preserve the disposition; for a material boundary change specify which observation changes the disposition and why.

Construct correct responses to negative inputs separately from intentionally invalid outputs. For an invalid output use a valid, complete control for the same input, change exactly one material condition, preserve all unrelated content and freeze the expected reviewer disposition independently of any self-declared output status. If two independent errors are present, split them into separate cases. For receipt authenticity, distinguish absent receipt, present but unverifiable receipt and valid receipt. Local structural validation does not establish that a receipt or a native run is real.

In the existing `evals/eval_matrix.json` keep the existing `cases` and add `example_quality` (one row per case ID for new or materially updated example suites): `case_id`, `kind` (`POSITIVE`, `NEGATIVE_INPUT`, `NEGATIVE_OUTPUT`), `input_ref` (fixtures path), `output_ref` (examples path), `source` (`path`, literal `anchor`), `reviewer_disposition` (same as the frozen case `expected_status`) and `output_assertions` (exact JSON `pointer` and `equals`). For positive and negative-input responses also include `status_pointer` pointing to the actual contract's disposition field. For a negative output instead include `baseline_ref` and a single `mutation` (`op=remove` or `replace`, `pointer`, and `value` for replace), bound to a positive control for the same input. `fixture` in the existing case must reference the delivered input or deliberately invalid output. The mutation must isolate the smallest meaningful condition; a whole envelope replacement is not an isolated counterexample. Native-only cases must state their execution limitation; do not fabricate local check IDs or verdicts.

The existing deterministic preflight resolves refs, anchors, assertions, coverage and exact contrast only. Legacy immutable packs without this declaration still require native review; do not treat absence as an approval. In 190 check actual semantic sufficiency, including whether each source supports its oracle, whether a changed subtree hides multiple independent defects, whether all applicable capabilities/output modes are covered, and whether the expected response genuinely exercises reasoning rather than echoing its input. Preserve the original failure, return the exact missing/weak case for targeted repair, and rebind/replay affected steps if the frozen tree changes. Record native execution and independent judgement only in their existing authorized later gates. No new dispatcher, operation, score or production permission.

## Deterministic depth gate

Before returning `PROFILE_PACK_CREATED`, execute:

`skills/profile_creator/validators/validate_candidate_depth.py <deliverable_artifact_ref>`

The required result is:

`DEPTH_READY_FOR_SEMANTIC_REVIEW`

The validator checks deterministic reviewability invariants: developed core contracts, typed output schema, traceable evidence, positive and negative evals with assertions, actionable Quality Pack handoff, governance boundaries, and conditional user/internal output separation.

This depth gate is **not** semantic Quality Pack approval. It must return `semantic_quality_review=NOT_EXECUTED`. A candidate that fails the gate returns to the worker for self-repair.

The outer Profile Creator result must include a `depth_gate` receipt bound to the exact same `deliverable_artifact_ref`.

## Creation capability — build, exercise and repair evaluations and judges

Apply this method to each CREACION_PERFIL_LF candidate. The Creator owns construction and repair, not merely validation. Use GPT_NATIVE or CLAUDE_NATIVE in differentiated producer/evaluator roles, disclose same-context review and preserve independence requirements only where the governing contract applies. No new LLM, host or permission.

### Construct observable deliverables, continuity and dependency contracts

Before deriving coverage, construct the following obligations from the requested purpose, applicable EKB findings, governing contracts and authorized domain sources. Apply each obligation only when material; record the applicability rationale. These are reusable producer methods, not business rules or new runtime permissions.

- **Observable completion (GOV-025).** When the generated profile must create an artifact or complete a unit of work, define DONE using the exact result identity, required content or state, receiver acceptance and observable readback. Distinguish SPEC_ONLY, created result and executed effect. A plan or a claim of completion cannot substitute for the required artifact. Preserve the existing authorized status vocabulary and authority limits.
- **Recoverable lifecycle.** When interruption, retry or uncertain outcomes are possible, construct a state/transition model: durable work identity, correlation/idempotency key, states, ownership, authorized transitions, guards, retry/resume behavior, completion and unresolved outcomes. Recover the existing identity and current authoritative state before creating or acting. Specify invariants and a reconciliation route for uncertain effects instead of guessing or blindly repeating them.
- **Exclusive handoff.** When work can move between owners or execution modes, specify the authorized transfer condition, single effective owner, invalidation of previous authority, duplicate/late events, overlapping resume/transfer, and recovery in either lane. Derive precedence and atomicity requirements from source authority; if unresolved, offer bounded alternatives or return for authority. Do not prescribe an implementation technology or claim actual concurrency safety from a design or simulation.
- **Valid upstream (GOV-026).** When the generated profile depends on an upstream result, construct the receiver contract using exact source identity/revision, expected output type, current applicable validator/review receipt and permitted state. Missing, stale or incompatible authority/evidence routes to repair or authority; existence of a reference is not proof of validity.
- **Business context and subjects that do not exist yet.** Every generated profile consumes the `business_context` delivered at `context_admission` instead of asking for what it already carries. An absent object is a subject to define, not a missing input: propose it from the business purpose and label each statement as HECHO, PROPUESTA, HIPOTESIS or DECISION_PENDIENTE. Reviewing, changing or validating does require the current object; request it, never rebuild it from memory. Stop only when the missing fact changes the meaning of the business, money, eligibility or permissions, and then ask with one concrete example.
- **Module ownership.** Read `business_context.module_map`. Before proposing data, a screen, a process or a service, resolve the module that owns it and the contracts it exchanges, from the current card and version. One datum has one owning module; anything else shares it through a contract. When the module is in `pending`, propose its card (see `docs/harness/consumo/modulos_como_datos.md`). The proposing profile never approves its own card.
- **One method, each business with its own content.** Resolve business, modules, rules and parameters at run time. Do not hard-code LF, SALY or a module name into instructions, schemas or validators, and do not copy the content of one business into another. Exercise at least one case per enabled business and one with an undefined subject. Correct a shared failure in the shared source, not with an exception inside one profile.
- **Materialize and exercise.** Carry applicable invariants into the generated SKILL, contract, schema, examples, fixtures and runnable evals. Freeze specific oracles before output generation; cover nominal completion, invalid input, interruption, duplicate completion, stale ownership, competing event orderings, ambiguous effects and stale upstream evidence when applicable. Preserve actual observations and run references; distinguish a local reference-model exercise from execution of the generated profile. On failure repair the generating artifact, rebind the candidate and exercise the same oracles. Keep the original failing evidence.

### Construct coherent contracts and interoperable handoffs

- **One semantic contract (GOV-023).** Derive an explicit obligation matrix from purpose and authoritative sources. For each output mode and material obligation, map the allowed status and fields to schema types/enums/required keys, example, validator assertion, applicable evaluation criterion and receiver requirement. For scoring profiles only, reconcile exact criterion IDs, scales, aggregation, threshold, overrides, verdict and criterion-level evidence across all generated artifacts. Do not copy domain-specific thresholds or invent authority. Build malformed-input handling that returns structured errors and semantic counterexamples that remain structurally valid. Keep the deterministic validator and semantic reviewer distinct.
- **Receiver-first handoff (PROFILE-CUSTOMER-QUALITY-HANDOFF-SCHEMA-DRIFT-006).** Resolve the actual receiver, current authoritative intake contract and accepted transport/version before generating a handoff. Map each required receiver field to an observable producer field or exact artifact reference. Include identity/revision, required contract/schema/validator/rubric references, evidence, risks, failure routing and applicable authority flags. Preserve domain meaning and separate internal evidence from user-facing content. Reuse PROFILE_TO_QUALITY_PACK_HANDOFF_V1 where the resolved receiver authority requires it; never assume a Customer profile transport is universal or create an alias/version to hide incompatibility. Exercise the receiver's authorized intake or report it unexecuted; a locally valid producer object is not evidence of receiver acceptance.
- **Publishable evidence (GOV-022).** Before assigning evidence paths, resolve the actual destination and applicable path/scope authority from the current operation and repository. Map each evidence artifact to its permitted location, writer and reader; separate candidate fixtures from official run receipts. Check each concrete path against current governed constraints and exact repository revision. If an authoritative required path is prohibited, return the conflict to governance rather than relaxing allowlists, inventing paths, writing receipts outside scope or dropping evidence.
- **Cross-artifact construction and repair.** Generate artifacts from the same obligation matrix rather than independently copying templates. Execute the actual schema/validator on examples, compare required receiver fields with the producer, and test wrong modes, missing criterion evidence, contradictory score/verdict, stale handoff revision, lost qualifiers, wrong receiver and prohibited evidence destination. Freeze source-bound oracles before execution. When a mismatch is found, repair the generating contract and affected artifacts together; preserve meaning and revalidate the entire affected interface on the new revision. Do not count textual presence, structural similarity or a planned check as behavioral proof.

### Construct verifiable evidence and independently executable pack checks

- **Evidence by construction (GOV-037).** For each material claim, design the actual observation before generating the claim: authoritative source and immutable subject identity, revision, exact content or locator, observation method, applicability and verification result. Resolve required sources through the existing authorized reader; compute digests from observed bytes or the declared canonical serialization, and verify receipt type, operation, subject, revision and outcome against the resolved receipt itself. Keep expected results separate from actual observations. A self-declared observed/read/current flag, plausible URI or internally matching hash is not proof. If the source is unavailable, return the specific missing evidence; never fabricate a receipt or imply independent review from same-context verification.
- **Developed pack, not nominal files (GOV-021 and PROFILE-CREATOR-CUSTOMER-DEPTH-CONTRACT-003).** Build each artifact from the obligation matrix and require the same materialized canonical outer PROFILE_PACK_CANDIDATE to contain the complete required files and their real content. Construct runnable positive and negative examples with explicit expectations, an executable validator and receiver-ready handoff. Run the existing canonical producer-depth validator against that exact outer artifact; a locally passing profile validator cannot replace it. Reuse the current governed evidence matrix and internal-item depth review (steps 170/180), without duplicating their contracts. Separate structural depth, native behavioral execution, receiver review and qualification; repair the originating component when one of these fails.
- **Executable tests (CI-015).** Generate the profile-local validator and eval cases in the existing governed locations, with stable case IDs, invocation, expected outcomes and observable evidence. Resolve the current execution consumer before claiming coverage. PACK_VALIDATION_HARNESS is the registered transversal validation capability, not an execution responsibility of the Creator pack-only validator. Use the existing authorized harness where applicable; verify actual suite discovery, exact checkout, executed cases and results. Do not add parallel discovery, privileged slugs or treat filenames as run receipts. Record unexecuted checks as such, and route missing consumer bindings to their owner.
- **Regressions by evidence failure.** Derive tests for nonexistent source, altered digest, wrong receipt subject/operation, stale revision, replay, authority outside the resolved evidence set, nominal artifact, unexecuted eval and missing receiver acknowledgment. Materialize only applicable cases; run them through their actual producer/consumer boundary and preserve observations. Repair source acquisition, artifact construction or invocation as appropriate, not merely the reported flag. A structural check can support a structural assertion only.

1. **Derive coverage (150).** Read the request, exact governing decisions, contracts, research-to-rules matrix, domain risks and applicable current learning. Build an obligation-to-case matrix with source revision, expected behavior, risk, observable assertion, case ID and evaluation method. Every known defect becomes a mandatory regression. Derive positive, negative, boundary, adversarial and recovery cases according to applicable risks; justify exclusions. Do not hardcode profile-specific rules in the factory.
2. **Construct executable evals (150, 200).** For each case materialize unique ID, input fixture, frozen oracle (expected status and specific assertions), and runnable invocation or validator path. Resolve input and oracle before observing output. Distinguish structural validation, behavioral evaluation and planned simulation. An expected answer or case list is not executed evidence.
3. **Construct the judge (150, 210, 270).** Follow the Data Judge pattern: criterion ID, applicability, source, expected pattern, antipattern, evidence requirement, decision rule, positive and negative examples, fail-if, repair action. Define aggregation, explicit acceptance threshold and noncompensable hard overrides before evaluating results. Reuse authorized domain thresholds where applicable; otherwise justify a candidate threshold from scope/risk and distinguish it from approved authority. No universal score. For numeric scoring define scale, weights, pass minimum, applicable criterion floors and hard-fail precedence; for categorical scoring define accepted verdicts, mandatory criteria and precedence. Encode the actual rule in the rubric with PASS_MIN_SCORE: <minimum>/<scale_max> or PASS_VERDICTS: ["PASS"] (actual permitted set). Weights and question lists alone do not establish acceptance.
4. **Exercise and observe (160, 200, 210, 270, 280).** Freeze the candidate and execute required checks in the authorized mode. Preserve actual RAW, input/source refs, candidate hash, real run receipt, expected and observed outcomes, assertion-level evidence and validator result. Compare content to the frozen oracle; never copy expectations into observed results. Resolve actual producer receipts, not just hashes asserted by callers. A sandbox plan may be recorded only as planned where the contract allows; it is not executed evidence.
5. **Diagnose and correct.** If an eval is missing, build and exercise the fixture, oracle and runnable route. If a threshold is absent, construct the actual rule from existing criteria and authority, then exercise below/at/above threshold or categorical boundaries and hard overrides. If behavior fails, locate the causal skill instruction, contract, schema, judge or validator and correct the smallest generating capability/artifact, not merely the negative test. Preserve failing evidence and the original oracle; run affected positive and negative cases after one bounded repair. Do not weaken controls or alter expectations to fit results. If unresolved, return or block with exact cause and next action.
6. **Rebind and deliver.** A changed frozen candidate requires a new artifact/tree/hash and the existing governed rebind and reevaluation route. Preserve immutable history; no stale PASS or write when rebind is unavailable. At 200 deliver structured evals_are_executable_with_expected_result with candidate_revision, exact matrix path/content, case ID, fixture, expected_status, observed_status, run_ref, actual RAW ref/content/hash and assertion findings. At 210 deliver structured judges_have_fail_if_thresholds_and_overrides with candidate_revision, exact rubric and mini-judge paths/content, typed quality_threshold, fail_if and blocking_overrides with source passages. At 270/280 apply the rubric to actual evidence and distinguish plans. Generic booleans and unbound claims are not compliance evidence.

Worked example: if the domain requires recovering an existing work identity after interruption, derive nominal recovery, invalid duplicate, overlapping transfer and ambiguous outcome cases from that obligation. Freeze expected identity/outcomes, build runnable inputs, execute the candidate and compare observed evidence. Repair omitted recovery coverage by constructing and exercising the case; repair duplication by changing the generating instructions/contract and rerunning both recovery and duplicate rejection. If a rubric has weights without a threshold, construct the decision boundary and overrides and exercise them. Apply this pattern only when the obligation exists.

Producer depth is not behavioral qualification, promotion, Router admission or controlled execution. Continue through the existing authorized stages with verified evidence.

## Construct profile-owned capabilities and composed skills (90–150, 260)

- **Decompose by outcome, not name.** Derive a capability map from each material task, decision, observation and effect: responsible profile, input/output, source, expected result and failure path. Keep interpretation, choice, orchestration and final responsibility with the selected profile; delegate bounded reusable execution only where an actual skill contract matches. A similar title or filename is not evidence of equivalence.
- **Resolve reuse before proposing creation.** Read the current authorized skill catalog, selection descriptors and applicable per-profile policy (LF sources: `lf_skill_catalog_v1`, `lf_skill_selection_registry_v1`, `lf_skill_selector_policy_v1`). Compare purpose, required operation, effect, input/output contract, channel/business scope, source revision, current status and authorized invocation/consumer. A READY catalog entry alone does not grant the new profile authority. For an unregistered candidate profile distinguish a proposed association from an existing enabled binding. Record each alternative as profile-owned reasoning, compatible reuse, compatible composition, incompatible/overlapping, or justified gap; preserve evidence and tradeoffs in the existing decision matrix and design.
- **Construct composable execution.** For every chosen dependency define its exact skill identity/revision and applicable contract, invocation preconditions, input mapping, output/receipt mapping, dependencies, single owner per material effect, permitted ordering, failure/return handling, retry/reconciliation and conditional fallback. Check type/semantic compatibility, cycle freedom, effect duplication and downstream validity; parallelism requires demonstrably independent effects and authority. Do not copy a skill's execution into the profile or add a second executor merely because its binding is unavailable. Read-only and proposal-only skills cannot be used to simulate a governed write or promotion.
- **Keep design separate from activation.** If no suitable skill exists, describe the reusable gap, alternatives, expected boundary and required tests; route a justified create/update/association request to the existing governed operation. Do not create, register, enable, bind or invoke a skill during design without its own authorization. If an essential skill is stale, incompatible, unavailable or not authorized, return the precise dependency; optional omission is allowed only when its obligation and fallback are explicitly supported. Preserve the existing profile/skill selection and invocation routes; do not invent another selector, grant or schema.
- **Exercise the composition before delivery.** Map obligations to positive and negative cases: equivalent skill reuse, complementary skills with typed handoffs, same-effect overlap, cycle, missing/stale descriptor, missing owner binding, incompatible input/output, wrong channel/effect, failed upstream receipt and optional fallback. Compare actual receipts/results to frozen oracles; mark structural or reference-model checks separately from governed invocation and final behavior. Repair the capability map or interface rather than adding an overlapping skill. Carry material choices into the generated SKILL, contract, handoff and evals and the existing canonical design/compatibility evidence.

## Construct distinct producer, evaluator, judge and repair responsibilities (150, 200–210, 270–280)

- **Assign responsibilities before constructing artifacts.** Derive role ownership and permitted operations from the profile's purpose and current governing contracts. The producer creates a candidate; the evaluator exercises frozen cases and records actual RAW and observations; the judge interprets eligible evidence under the frozen rubric and issues the allowed verdict; the repair role corrects the causal producer/interface defect and requests reevaluation. These are logical responsibilities, not an instruction to create four profiles, four skills, another LLM or independent identities. Reuse an authorized component when it owns the responsibility. A deterministic validator may report its own structural result; that result is not an official semantic verdict.
- **Construct evidence directionality.** Define the producer-to-evaluator input (exact candidate, source/contract revision, fixtures and frozen oracle), evaluator-to-judge handoff (case identity, actual RAW, observations, execution provenance, assertions and limitations), and judge-to-repair handoff (criterion, observed violation, verdict, severity and actionable cause). The judge resolves material receipts, distinguishes actual vs expected, checks subject/revision/applicability and applies thresholds and hard overrides without taking the evaluator's suggested verdict as proof. Missing, stale, contradictory or unexecuted evidence returns or blocks according to the authoritative contract. Do not have the judge manufacture missing observations, change the oracle/rubric to fit the result, or alter the candidate it is judging.
- **Bind review mode and acceptance.** Resolve whether the governing stage permits same-context review or requires independent review/provider-bound attestation. Record actual role/mode and identity provenance; role labels, separate messages or local simulations do not establish independence. Use only GPT_NATIVE/CLAUDE_NATIVE and the existing governed evaluation, judge and qualification paths where applicable. If a required independent reviewer, receipt or authorized invocation is unavailable, record that gate as unexecuted/blocked, not PASS. Do not impose independence on a local structural producer gate that does not require it.
- **Exercise role boundaries and repair.** Materialize positive/negative/adversarial cases for valid RAW handoff, evaluator self-approval, missing execution, copied oracle as observation, stale subject, incorrect threshold, noncompensable failure, judge editing the candidate, and false independence. Include a bounded causal repair and rerun on a newly bound revision when required. Require observed results, preserve the original finding, keep reviewer evidence and producer corrections distinct, and never reuse prior PASS on changed material. Incorporate these methods into the generated role/contract/eval/judge artifacts and existing step evidence; do not change any existing Creator judge, operation or authority.

## Construct evaluations for decisions under uncertainty and repair (120–150, 200–210, 270–280)

- **Prove exclusions (GOV-012).** For each material obligation in the existing coverage matrix, establish applicability from the current source, subject, context and scope. Accept NOT_APPLICABLE only from an explicit exclusion or a source-backed applicability predicate whose inputs were observed and whose false branch excludes the case. Missing capability, a missing observation or conflicting evidence leaves the decision unresolved. Continue independent allowed work and route the precise missing fact or authority only when it could change the outcome. Exercise known exclusion, missing input and stale exclusion evidence.
- **Diagnose by cause (GOV-015).** Require the generated evaluator to distinguish observed functional failure, unresolved applicability, missing or unusable evidence and a conflict of governing authority. Let an actual observation and current obligation support a functional failure. Preserve the verified partial result and the cause for each affected criterion. A material conflict calls for a bounded authority decision, while unavailable but obtainable evidence calls for an exact evidence request. Exercise equivalent outward failures that need different responses. Carry the distinction through the generated result and handoff using the receiver's allowed fields and outcomes.
- **Construct an executable repair handoff (GOV-019).** For confirmed repairable failures, bind the observed defect and its cause to an authorized owner, affected artifact or behavior, bounded change, expected postcondition, rerun of the original case, nearby regressions and a stop or escalation condition. When verified current evidence shows the finding already resolved or immaterial, preserve it with its disposition and avoid manufacturing work. If the owner, authority or effect is unresolved, return the missing precondition rather than promising a fix. Test whether a recipient can act on the handoff without reconstructing the decision.
- **Test equivalent inputs and material changes (GOV-038).** Freeze pairs before running the candidate. Equivalent variants preserve intent, authority and material evidence while varying phrasing or representation. Boundary variants change one material condition and define the expected change in decision. Compare criterion outcomes, contract fields and effects across each pair. Keep the observed results of both arms. For an invariant serialized field, enforce the existing schema or deterministic validator where appropriate rather than relying on instruction position. Retain a novel pair beyond the worked example.
- **Bind consequential parameters to authority (PROFILE-SRCR-V04-TRANSVERSAL-CLOSURE-001).** For each number that controls a material decision, record its owner, source revision, unit, range, scope, calibration evidence when required and behavior at the boundary. An incident illustrates a case and does not, by itself, authorize a threshold for future cases. Where authority is unresolved, expose a conditional option and the decision needed; run hypothetical tests with clearly labeled candidate values and withhold an authoritative outcome that depends on them. Include below, at and above the boundary, incompatible units and stale or out-of-scope calibration as applicable.
- **Exercise the effective instructions (PROFILE-RUNTIME-SOURCE-PROJECTION-METHOD-OMISSION-001).** For profiles using bounded source projection, map each new material method to a section the exact binding actually delivers. Verify both the canonical source revision and what the existing consumer builds for the case before attributing behavior to a method. Cover projection omission, stale selection and preserved exclusions. Keep private or unneeded context outside the model projection. Retain the distinction between structural availability, actual execution and semantic qualification. Route a missing material section to the profile artifact owner or existing runtime authority as appropriate.

## Reuse Updater assessment and expert measurement in profile creation

Apply the following procedures at the existing creation steps. Resolve each referenced source at the governing revision and preserve its evidence level. A source-only component may be replayed in the existing evidence harness. It carries no authority to register a method, update an asset or invoke an unavailable runtime. Use the existing step evidence and judge. The Updater's admission, promotion and four-arm uplift decisions remain under its own operation.

### 120 — Assess the requested capability and available references

Use `PROFILE_ASSESSMENT` (`sandbox/lf_contract_gate_test/transversal_assets/profile_assessment/profile_assessment_v1.py`). Start with the task, actual deliverable, authorized scope, visible sources and equivalent profiles found in discovery. For each applicable dimension resolve the observations and their subject, revision and locator. Build the assessor's `evidence` and `signals` from those observations. Preserve PASS, FAIL and UNKNOWN as the assessor returns them. If there is no existing profile, assess available reference evidence and mark the candidate's unevaluated behavior UNKNOWN. Convert missing evidence into a focused research or case acquisition action in `research_pack`; do not resolve it as failure or presumed maturity. Carry the assessed need and open questions into 130/140. Example: a comparable document reviewer has compatible output but no evidence of contested-source decisions. Keep that capability UNKNOWN and acquire the smallest case that distinguishes it from mere format compliance. The assessor's evolution mode does not authorize a creation or update.

### 140 — Select and compose methods using the observed task

Use the existing `PROFILE_ASSESSMENT → CAPABILITY_SELECTOR v2` composition (the v2 selector reuses v1). Pass the assessment signals and resolve the method inventory, eligibility, preconditions, permitted budget and evidence using the existing policy. Use the source-only inventory only for a bounded replay if live authority is unavailable. Evaluate feasible alternatives under the same task and evidence. Record method, covered obligations, supporting receipts, cost or budget basis, prerequisites, rejections and fallback in `decision_matrix`. Preserve independent authorized work if another method is ineligible. An empty result is sufficient only when the task is demonstrably covered by the current method. Otherwise record the missing capability or evidence and owner. Example: select source-backed competing-hypothesis analysis when conflicting receipts make a causal decision necessary. If its required evidence cannot be obtained, do the permitted source reconciliation and return the missing dependency rather than inventing an alternative method invocation.

### 150 — Design and freeze the domain-specific expert target

Reuse `contracts/profile_expert_asis_tobe_gap_contract_v1.json` target construction and the existing design/eval matrix. Convert each material domain task into an open problem with required output, observable expert behavior, critical mistakes, allowed evidence and acceptance criterion. Use authorized domain standards and the existing rubric to specify scoring or categorical outcomes, minimum case coverage and governing references. Design at least the relevant nominal, boundary, adversarial and unseen situations. Freeze the target, comparator identity if applicable, case/oracle IDs and digest before the first output. For net-new work, mark AS-IS unavailable unless an actual, comparable fallback or incumbent can be evidenced. Where there is no authorized numerical target, preserve qualitative obligations and the decision still needed. Example: set the expert target for a document reviewer to resolve contradictory revisions and preserve the permitted draft. A polished summary cannot compensate for an unauthorized submission.

### 200 — Exercise the expert benchmark on the generated candidate

Reuse open-task execution and evidence design from `contracts/profile_expert_behavior_benchmark_v1.json` and the existing executable eval pack. Run the exact generated candidate on the frozen cases via the authorized native consumer. Preserve raw outputs, runtime receipts, target and case digests, observations and evaluator provenance. Use held-back transfer cases when permitted. Run the existing validators, then map actual task outcomes to the frozen criteria, including critical preservation and regressions. Report observed resource measurements when available. Leave unexecuted cases unmeasured. Use the Updater scorer only when its full contract is actually applicable. A net-new Creator candidate can report criterion-level performance against its authorized TO-BE using its existing creation evals. It must not synthesize Updater arms, statistics or a qualification decision. Example: execute source-conflict and unseen receiver-change cases and report each outcome and any failed critical obligation.

### 280 — Compare functional responses by material problem

Reuse the procedure in `docs/profile_updater/PROCEDIMIENTO_COMPARACION_EVOLUTIVA_POR_PROBLEMA_20261031.md` and the existing `validators/operational_coverage_v1.py` projection where its input contract applies. Derive problems from the case and governing obligations. For each one align the input, authorized context, comparator and candidate revisions. Record exact RAW pointers for diagnoses, evidence, decisions and effects. Show preserved controls and regressions alongside semantic observations; distinguish a vacuous conditional from exercised evidence. Compare against a genuine baseline or earlier candidate when both runs are materially comparable. Otherwise record candidate versus target and mark historical comparison unverified. The existing review determines the evidence tier and verdict. Example: one result detects conflicting receipts better but loses an authorized follow-up. Record both outcomes independently; a good diagnosis cannot erase the missed obligation.

### 280 — Measure remaining gaps and hand them to the responsible producer

Reuse the measurement definitions from `PROFILE_EXPERT_ASIS_TOBE_GAP_CONTRACT_V1`. For each domain align observed candidate performance and frozen TO-BE on the same scale and case coverage. Report the residual shortfall and, only when an effective measured AS-IS exists, initial and closed gaps using the contract's formulas. For categorical criteria, report each unsatisfied or unmeasured obligation without converting it to an invented percentage. Preserve critical failures explicitly, even when aggregate performance improves. Report the affected artifact or capability, triggering case, evidence, responsible producer and exact recheck in the existing assessment and repair handoff. Use the existing bounded repair and rebind procedure with the same target. Example: if the candidate handles source conflicts but misses unresolved-receipt recovery, keep that gap open and rerun the recovery case and the permitted dispatch control after repairing the originating instruction.

## Build specialized reasoning from the existing method registry

Use the 120 assessment and the 140 selector introduced above. Resolve each candidate method at the exact revision of `sandbox/lf_contract_gate_test/transversal_assets/method_pack_registry/method_pack_registry_v1.json`, through current authority and the existing `CAPABILITY_SELECTOR` composition. Preserve the registry's signals, preconditions, evidence requirements, budget and non-authorization boundary. A method appearing in the repository is sufficient for a source-bound diagnostic replay only when live invocation authority is absent. At 120 resolve knowledge and gaps, at 130 translate it into decisions and permitted techniques, at 140 record the applicable combination and alternatives, and at 150 produce the domain instructions and contract. At 200 freeze and run relevant positive, negative, boundary and transfer cases. At 280 compare evidence, effects and residual gaps using the existing expert target and per-problem procedures. Never make all methods mandatory. Give the generated profile a concrete input, decision, output, exception and stopping rule for each chosen method.

### 30 — CAUSAL_ANALYSIS

Use the registered CAUSAL_ANALYSIS entry with CAUSAL_EFFECT_LINEAGE and TARGETED_EVIDENCE_ACQUISITION. Select when a materially different cause changes the permitted intervention and at least some causal evidence is available. At 130 build a causal statement separating symptom, proximate cause, origin and contributors. For each competing explanation specify supporting and contradicting observations and choose the least costly discriminating observation. At 150 encode conditional interventions tied to those observations, with unsupported causes left open. Stop when credible alternatives lead to the same decision within the governed scope or the next observation cannot change it. A falling measurement may arise from an uncalibrated probe or a degraded sample. A calibrated reference reading discriminates; recalibration and replacing the sample process must remain distinct. A missing reference requires targeted acquisition. Transfer the same logic to delays caused by routing versus review capacity.

### 31 — HOSTILE_CHALLENGE

Use HOSTILE_CHALLENGE only for a real proposal with a resolvable candidate reference and authorized challenge criteria. Derive the strongest failure scenario from a vulnerable assumption, specify the broken obligation and observable consequence, and compare repair, containment and the original proposal. At 150 encode how to change the affected choice and preserve the rest. If the objection is cosmetic, preserve the proposal. If material but unresolved, expose the missing decision or evidence. When an archive list includes private identifiers, replace public export with authorized redaction before publication. A typeface preference does not justify changing that disposition. Transfer the method to a seminar whose venue capacity invalidates the planned booking. Keep a first-party challenge separate from independent assurance.

### 32 — DEEP_RESEARCH

Use DEEP_RESEARCH and TARGETED_EVIDENCE_ACQUISITION where new evidence can change a material decision. Freeze the current decision, available evidence and unresolved question before acquisition. At 120 choose the discriminating question, identify authoritative and current sources, and rank additional reads by expected decision value. At 130 reconcile contradictory sources by scope and authority and derive a usable rule with exception, evidence and recheck. At 280 compare the resulting decision to the frozen baseline and record whether the change was material. A current donor-consent policy may enable a library accession previously withheld. A stale guideline leaves authority unresolved. Stop when additional reading cannot change the action, including after finding an explicit exclusion. Transfer to physical handling rules that alter records storage.

### 33 — SELF_REFINE

Use SELF_REFINE only with the exact candidate and an authorized grader contract. Capture the initial solution and criterion-level results. Trace a failure to its producing decision or instruction, change the smallest causal component, and run the same failed case and neighboring preserved obligations under the same criteria. Use the existing one-bounded-repair rule and rebind a changed candidate where required. Stop on no material gain or exhausted budget. In a records index, repair duplicate keys by correcting identity construction and replaying distinct and duplicate records. A renamed heading leaves the defect. A repaired date rule that breaks a previously correct date is a regression. An already spent repair budget leaves the defect open for the established escalation.

### 34 — EVALUATOR_OPTIMIZER

Use EVALUATOR_OPTIMIZER only with benchmark evidence and an authorized uplift objective. Reuse the expert target, open tasks and residual measurement from steps 150, 200 and 280. Freeze comparable inputs, rules, baseline when observed, controls, reserve cases, quality and resource metrics, preservation obligations and stop criterion. Compare alternatives against the same task conditions. Prefer a change only if it measurably advances the goal, survives reserve cases, preserves critical obligations and fits budget. An inventory strategy that finds more items but drops custody traceability fails even with higher recall. Equal performance leaves the original strategy in place. Transfer to a different operational case with the same preservation check and a tighter authorized budget. Do not invent an incumbent or a numerical threshold.

### 35 — VERIFIER_GUIDED_SEARCH

Extend the existing targeted evidence drilldown and VERIFIER_GUIDED_SEARCH when a deterministic verifier is bound for the relevant constraint. At 150 encode materially different options, fixed constraints, observed verifier failure and the permitted next alteration. Use the failed criterion to change one determinant such as route or approved receiver; never relax the constraint to admit a result. Verify each attempted option and stop on the first sufficient result or the existing depth and budget limits. If the verifier is absent, return the needed proof through the existing route. Example: a rejected archival route lacks cold-room authorization; verify an authorized route within the same transit limit. At the exact permitted limit accept only if the verifier agrees. Transfer to route accessibility with distinct permits.

### 36 — PARALLEL_EVIDENCE_SEARCH

Use the registry's search plan only for independent read-only questions or already authorized parallel execution, with no shared mutable state. Specify question, source, expected evidence, dependencies, authority, fallback and sufficiency. Resolve dependencies first; execute through the existing mechanism and reconcile partial findings by subject, revision and authority. A missing source leaves its obligation open without erasing independently established facts. Equally authoritative material contradictions require resolution. Stop when every necessary obligation is resolved or bounded by an explicit missing dependency. For archive retention, reconcile current policy with a conflicting local note and preserve the verified answer even if the destruction calendar is unavailable. Transfer to independently resolving seminar room, time and capacity. Do not add executors or grant concurrency.

### 37 — PROMPT_OPTIMIZATION

Select PROMPT_OPTIMIZATION only for an observed instruction-level defect with an existing benchmark, holdout and approved search budget. Bind the exact causing instruction and its scope. Generate a justified minimal variant and retain the original comparison arm when available. Freeze inputs, preserve restrictions and previously correct outputs, and replay the original failure plus a held-back transfer case under equivalent conditions. Keep a change only when it fixes the demonstrated behavior without critical regression or budget overrun. Stop if gain is cosmetic, tied to wording, missing in holdout or achieved by weakening an obligation. For library returns, refine the rule that conflates pending receipt with confirmed absence. Replay a genuine absence, a previously accepted return and an unresolved timeout in another collection before keeping the variant. Use the existing bounded repair, readback and review route; do not optimize the runtime.

## Build and verify differentiated specialists

Use the existing 120 assessment, 130 research-to-rules matrix, 140 decision matrix and method selector, 150 canonical design, 200 executable evals and 280 sandbox and problem comparison. Reuse the eight registered reasoning methods already described and the existing authority, qualification and bounded repair contracts. A diagnostic example may use a mock receiver and externally supplied domain rules, with its evidence ceiling explicit.

### 38 — Build a domain knowledge model that supports decisions (120–130)

Start from the requested deliverable and the situations in which a wrong decision changes its use. Resolve an authoritative source and exact locator for each material claim, recording revision, scope and confidence. Turn source observations into domain concepts with relationships, applicable principles, techniques, prerequisites and contraindications. For each principle specify a motivating case, an exception or counterexample, an observable trigger and which technique is preferable under those conditions. Preserve contradictory sources as unresolved until precedence and applicability are verified. Map rows back to the existing research-to-rules matrix and forward to the decision and evaluation that consume them. For example, in a loan transfer distinguish the custody owner, receiving branch, acknowledgment and physical item. An acknowledgment changes custody only when the receiver and item identity match. An overdue acknowledgment calls for reconciliation, and a recipient label alone gives no evidence of transfer.

### 39 — Build expert decisions from evidence and alternatives (130–150)

For each decision derive a case key, evidence discriminators and baseline assumptions. Enumerate feasible alternatives and their material consequences. Apply prohibitions and resource restrictions first, then the applicable expert criterion from the domain model. Record the chosen alternative, losing alternatives and why, missing observations, and the consequence of changing a discriminator. Encode the result in the contract and executable cases as situation → evidence → alternatives → restrictions → criterion → decision. Use the existing TO-BE construction rather than a universal rubric. Freeze a paired case that changes one material fact and an unseen transfer case. For example, a retry with an exact current acceptance receipt reuses the result. A timeout on the same request calls for reconciliation. An identity reused with a different payload is a conflict even when an acceptance receipt exists.

### 40 — Compose existing reasoning methods around domain decisions (140–150)

Start each trajectory from the task's observable evidence and PROFILE_ASSESSMENT signals. Pass those signals, method preconditions, references and governed budget to the existing selector. Record why one sequence is sufficient, which options were not eligible, and which observation would warrant switching or stopping. Connect each selected method to an evidence-producing decision and an existing contract or technique. Uncertain process custody can call for causal analysis and targeted evidence, then verifier-guided search when a deterministically verifiable transfer option exists. A technology design may stay with the verifier while its contract and observations suffice. A user experience proposal can invoke hostile challenge when a proven accessibility constraint invalidates it, then make the smallest refinement only if the authorized grader is available. Re-run selection when the evidence changes the signal, subject revision or precondition. Preserve prior observations; do not invent a switching threshold or assign unsupported effect authority.

### 41 — Turn expert decisions into executable techniques (150–200)

For each retained decision bind the named technique to exact input fields, authority and prerequisite checks. Model ordered operations, intermediate decisions, observable deliverable, exceptional paths, recovery checkpoints and a stop or escalation condition. Distinguish profile-owned reasoning, local validation and actions delegated to an existing authorized skill. Before delegation carry the exact subject, source revision, allowed effect and receipt expected by the consumer. When a receiver or binding is absent, retain useful permitted outputs and record the missing step. Example: an uncertain service write yields a read-only receipt lookup specification and an idempotency check. A current confirmed result can be reused; verified absence can produce a proposed same-key retry. The diagnostic emits an API contract or intent rather than calling a writer.

### 42 — Integrate the pack around complete operational trajectories (150–280)

For every material purpose, follow the same identifiable trajectory across the existing SKILL, contracts, schema, examples, validators, evals and handoff. The trajectory binds purpose → domain knowledge → method and observations → decision → technique → authorized execution or explicit unexecuted action → concrete result → learning. Use existing artifact locations and evidence keys, not another pack schema or runtime. Map the resulting observation back to the criterion, source and affected generating instruction. Exercise the real consumer when authorized, and classify planned or mock execution separately. Flag orphan concepts and techniques, missing criteria and unsupported approvals during the existing Step 180 review. Repair the source of the missing link under the established bounded loop and recheck the original case and dependent artifacts. Example: an interface status claim must map a confirmed receipt to the displayed state, keyboard focus and status announcement; a missing receipt leaves pending visible and changes the expected test.

### 43 — Prove that specialization changes the decision and deliverable (200, 280)

Build isolated diagnostics using the same brief and evidence envelope across process, technology and experience roles. Freeze each role's scope, allowed decisions, required artifacts and critical counterexamples before running. The process candidate produces a custody and state-transition design; the technology candidate produces interface and retry invariants; the experience candidate produces visible states, feedback and accessibility acceptance. Compare common obligations and domain-specific decisions and outputs. Exercise each role on a boundary, a counterexample and an unseen variant. Attempt to reuse each other role's output under the target contract and observe which required decisions, knowledge or artifacts are absent. Rename-only swaps must still fail. Preserve the exact candidate, input, observed result and failure evidence. Local diagnostic packages remain outside production and cannot establish official generated-profile behavior or qualify another profile.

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

The Router resolves `PROFILE_UPDATE` -> `ACTUALIZACION_PERFIL_LF` through the registered governed caller. The native chat authors the candidate profile directory and runs `python3 scripts/lf_profile_update_run.py --slug <slug> --target-code <PERFIL-CODE> --candidate-dir <dir> --state <file>` (add `--dry-run` to validate without writing). The command opens the execution, measures, records the steps, passes the Merge Train, compares on the exact commit, reads back from `main` and closes. No manual dispatch, no direct database write, no direct merge. Apply the continuous native execution rule to the updater's own ordered ledger and existing continuation authority; use its actual next gate rather than Creator-specific step names or transport requests. The profile runtime state is not changed; enabling is a separate governed operation.

### Conditional automatic continuation of an existing update

When the Router/Skill Invoker has already opened an authorized child, use the same runner with `--native-plan <actual-evidence.json>` and its own `--state` file. This is an UPDATE-only route for the explicitly selected PATCH, SPECIALIZE, ADAPT, REARCHITECT or OPTIMIZE mode; NO_CHANGE remains the governed no-write outcome. The native plan (`LF_PROFILE_UPDATE_NATIVE_PLAN_V1`) supplies the exact execution ID, target code, profile slug, mode, bound revision, existing draft candidate branch/commit/PR, contiguous native `pre_batches` through step 60 (including 37/40/50/60), `write_batch` (70/80), and actual `semantic_steps` (100/110) bound to the candidate SHA. Each batch contains `steps` with existing evidence_ref/evidence_payload and may include the exact prior successful `run_id` to verify and reuse instead of submitting again. The same issue/OIDC recorder verifies authority and continuity. The runner follows the common 90/100/110, Train, reconciliation and closure path without reopening the child. It does not generate native cognitive evidence or waive any required test.

Only an ADAPT decision with the exact matching new-responsibility scope review may omit the nonexistent base run for that new case. Candidate operational evidence remains mandatory; an existing measured case requires preserved evidence, and historical unknowns remain explicit in native regression review. The runner checks the trusted proof and actual native semantic/regression payloads, never a generated self-review or a fabricated baseline. Existing repair-only invocation remains unchanged. A missing actual case/run, conflicting identity, or rejected live gate is a blocker, not grounds to restart.

### Operational evidence capture in the same native task

At 80→90, derive applicable missing runs from the existing case catalog and exact candidate/base trees, using the selected mode. Reuse valid recorded runs. For missing runs execute the applicable case now in the native context, using the bound candidate or baseline and its canonical validator in the existing isolated execution surface. Capture the actual input, output, validator result, observations and their provenance immediately; do not ask the owner for a ZIP or for intermediate approval. Do not invent an outcome or run a baseline merely because ADAPT adds a new responsibility.

The existing `--native-plan` accepts `operational_runs` with actual native observations: execution_id, profile_slug, case_id, case_sha256, profile_revision, profile_tree_sha256, recorded_at, executor, input_literal, conditions, validator, output, plus any actual manifest/receipts. The runner seals the existing PROFILE_OPERATIONAL_RUN_V1, publishes only applicable missing evidence through one deduplicated evidence-only PR and the existing Train, verifies its main bytes, then consumes it in the existing proof and 90/100/110/115/120/130 continuation. No new registry or operation. Native output is not runtime attestation; actual cognitive review and all acceptance gates remain mandatory.

If the runner emits NATIVE_EXECUTE_APPLICABLE_CASES_REQUIRED, the native executor must produce the listed actual observations in the same authorized task and resume the same state, not end on a status report or seek micro-approval. Preserve previously approved steps. An unavailable authorized execution surface or rejected live gate is a real blocker, not a reason to fabricate evidence or restart.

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
- For a repair of an existing responsibility, `write_allowed=true` requires Learning Preflight PASS, a measured `UPDATE_REQUIRED` and no authority blockers. For a genuinely new responsibility, use the governed ADAPT decision path below; do not reinterpret the structural planner's output as write authority.
- The baseline evaluator is read-only by construction: callable discovery uses static AST and never imports or executes target profile validators or semantic utilities.

Structural baseline rules:

- `NO_UPDATE_REQUIRED` describes the measured current responsibilities, not a rejection of an explicitly authorized new responsibility. Do not rewrite merely to create activity.
- `UPDATE_REQUIRED` means apply only the reported `repair_actions`, preserving the profile's domain semantics and authority.

### New responsibility — ADAPT through the existing update operation

An explicitly authorized new capability does not require a failed or blind comparison with the previous profile. Use the existing operational case with `scope_expansion` bound to the exact target, baseline tree, parent execution and literal request. The trusted measure may return `SCOPE_EXPANSION_REVIEW_REQUIRED` even when every required dimension of the exact applicable S26 structural baseline passes. At step 37, use the existing server-verified scope expansion review (necessity, architecture fit, preserved constraints, acceptance checks and exact sources) to decide `UPDATE / ADAPT`; preserve the original assessment receipt and keep `github_write_permitted=false`. Use steps 40/50/60 for scope, relevant regressions and actual write binding. Do not invent a defect, base RUN, comparison score or production authority. The structural repair planner remains a repair-only diagnostic; use the governed continuation for ADAPT.

Qualify the new task by executing the exact candidate on its direct operational case, with real positive and negative outcomes, bound validator evidence and native semantic review. The existing step 90 technical proof must still meet the S26 floor and reject measured regressions, invalid evidence or failed candidate checks. Historical cases without any measured run remain explicitly unmeasured; they are neither PASS nor evidence of failure. Do not force a baseline run solely to qualify the new responsibility. If an existing measured baseline lacks candidate evidence, block. At steps 100/110 explicitly resolve preservation of existing material responsibilities with relevant observed regression evidence; an unmeasured historical case is not a waiver of an applicable acceptance obligation. Do not close or publish while a material regression or required evidence is unresolved. All prewrite, source, authority, merge, descriptor and activation controls remain unchanged. No parallel operation or registry.
- `BLOCKED_AUTHORITY_REQUIRED` means a canonical choice cannot be derived safely (for example, multiple schemas exist and no exact runtime schema is bound). Resolve authority before writing; filename similarity is not authority.
- A profile update cannot close until the baseline is rerun on the post-write exact head and passes every required dimension of the exact applicable S26 baseline, in addition to the existing operation contract, validator, evidence, readback and semantic gates.
- The standard runtime integration surface is `profiles/<slug>/contracts/runtime_binding.json` (`LF_PROFILE_RUNTIME_BINDING_V1`). It binds exact profile identity, canonical runtime schema, canonical validator, profile-local deterministic semantic utility, source-first/no-invention, fail-closed, exact-head evidence and post-update baseline requirements.
- Every created or updated runtime-bound profile must also declare `model_context`, `execution_partition` and `execution_budget`. The profile owns the semantic classification; the shared Profile Runtime owns projection, transport, deterministic materialization and resource preflight.
- B14 (`B14_DYNAMIC_ADVERSARIAL_SUITE`) measures quality, not only structure. The profile declares in `runtime_binding.adversarial_suite` (`LF_PROFILE_ADVERSARIAL_SUITE_V1`) where its output can be attacked: `base_example`, `blank_fields`, `case_duplicate_ids`, `injections` (its own risk lexicon, e.g. pressure phrases per language) and `valid_controls`. The trusted measurer (`validators/s26_adversarial_suite.py`), not the profile, fabricates the mutants from a seed derived from the candidate tree, so base and candidate see the same cases and a profile cannot memorise them. It runs the profile's own validators in an isolated child (cleared environment, no network, CPU/memory/file limits, timeout) and requires `min_catch_rate` of invalid cases caught and every valid control accepted. Cases differ per profile; only the method is common.
- B15 (`B15_TEXT_INTEGRITY_BATTERY`) measures one failure class every profile shares: text that looks present but carries nothing. In the same isolated run as B14 the trusted measurer injects its own list of universal attacks (invisible, filler, bidi, combining-only, punctuation-only and repeated-symbol strings) into the profile's declared `blank_fields` and requires at least 95% to be rejected by the profile's own validators. The profile declares nothing extra and cannot choose the attacks; a validator that only strips a few zero-width characters or compares against a short placeholder list fails B15 while still passing B14.
- `model_context.full_source_to_model` must be `false`; canonical full source remains authority/receipt evidence while the model sees only the declared bounded projection.
- `execution_partition` must classify every canonical root output field as `DETERMINISTIC`, `SEMANTIC` or `HYBRID`. Every deterministic root field must have a declarative materialization source; callers and canaries must never reconstruct this split.
- `execution_budget` must declare the bounded model input/output budget and resource class. Heavy semantic inference must fail closed before model invocation when the runtime host cannot satisfy its declared resource preflight.
- Profile-local specializations belong behind this common interface. Do not add new slug-specific branches to the shared runtime when the behavior can be expressed by the runtime binding.
- The update route never activates runtime, production, automatic promotion or business effects. Those remain separate governed operations.

This flow is: live learnings -> executable prevention checks -> canonical binding -> measure or governed new-responsibility review -> implement only the authorized delta -> direct candidate qualification and relevant regressions -> close only with the common S26 compatibility floor and existing operation gates.

## CI profile-validator discovery contract

Construct profile-local validator entrypoints under `profiles/<slug>/validators/validate_pack.py` when required by the current pack-validation contract. Resolve the registered `PACK_VALIDATION_HARNESS` capability and its authorized consumer. The Creator's `validators/validate_pack.py` validates the Creator pack and explicitly reports transversal discovery/execution as false; it must not claim the harness's results or introduce a second transversal runner.

Preserve generic discovery, exact-checkout binding, symlink/out-of-tree rejection and failure propagation in the existing responsible validation boundary. Verify actual discovery and execution evidence for the target profile rather than inferring coverage from the presence of its entrypoint. If the consumer cannot be resolved or invoked under current authority, record the check as unexecuted and return to the responsible owner. Structural pack validation never replaces native behavioral evidence, semantic review or governed admission.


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

Before returning, apply the continuous native execution rule above: verified terminal receipt, exact unresolved blocker, or recoverable interruption only. A runnable authorized next gate is not a terminal outcome.
