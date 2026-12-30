# M06 — Integrate Harness continuity, recovery, context and learning without duplicate engines

Stage M06 of `sandbox/lf_contract_gate_test/profile_creator_development/plan.v1.json` (plan_ref 75f39c3, plan_sha256 476653ff…). Sandbox candidate, not activated: no database write, no EKB write, no effect authority.

## Acceptance (plan M06)

- Resume exact pinned operation without rerunning clean work
- Repair material failure with bounded D07 budget
- Verify actual consumption, enforcement and EKB disposition

## One existing engine per concern

`creator_harness_integration.candidate.v1.json` binds each concern to exactly one engine that already exists; `continuity_integration.validate_manifest` rejects an unbound concern, a second engine for the same concern (DUPLICATE_ENGINE), an engine that is not present in the repository (ENGINE_MISSING), a concern served by a new module of this program instead of the existing engine (NEW_ENGINE_FOR_EXISTING_CONCERN) and a binding without consumers or evidence (CONSUMER_UNWIRED). Consumption must be proven, not declared (CONSUMPTION_UNPROVEN): every binding carries traces that are either a readback of the engine's own records whose file digest matches, or a named test whose own body invokes the engine symbol (checked by reading the test's syntax tree).

| Concern | Existing engine |
|---|---|
| RESUME_PINNED_OPERATION | per-execution revision pin and immutable revision history (`lf_creator_execution_revision_pin_v1`, migration 20261208175200) plus the recorder's step rows |
| STAGE_CONTINUITY | `program_continuity.admit_program_stage` (successor admission and stage exit) |
| BOUNDED_RECOVERY_D07 | `runner.consolidate_recovery_archives` with `native_evaluation_consumer.bounded_recovery_settings` |
| EVALUATION_CONSUMPTION | `judge_consumer.evaluate` (built in M05, program-owned) |
| LEARNING_EKB | `native_evaluation_consumer.prepare_learning`; persistent EKB only through the Merge Train |

`continuity_integration.py` holds no engine: it reads the engines' state or calls them.

## Stage continuity (live readback)

`creator_stage_chain_readback.v1.json` holds the bot-authored admission and exit comments of this program on tracking issue 5687, each with its body digest. The existing ownership engine (`program_continuity._owners`) applied to them links M00→M01→…→M06: every admission owns the exact exit it consumed and every consumed exit has `stage_closed=true`. A later admission citing the same exit owns nothing, so the chain cannot fork.

## Resume (live readback)

`creator_resume_readback.v1.json` is a read-only snapshot (2026-12-15 23:02Z) of the live Creator execution EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-006: its pin (revision b94a8999…, pinned 2026-12-09), the pinned revision's 40 step contracts read from the revision history, and the 26 recorded steps. The current operation revision is 0f026118…, so the revision moved after the pin.

`resume_point` requires the pin to belong to the execution, reads the pinned revision through the authorized readback. Only the persisted payload text, hashed against the pin (the same rule as the revision history CHECK), verifies content and yields an actionable RESUME. A projection readback (the CHECK result plus a steps projection digest from the same statement) is internally checked (altered or unchecked steps are PINNED_REVISION_UNREADABLE) but its provenance is the reader's, so it yields only RESUME_CANDIDATE. Then it checks every recorded row belongs to the same execution (CURSOR_FOREIGN_EXECUTION) and to the pinned steps with the pinned `step_order` (CURSOR_FOREIGN_STEP, CURSOR_DUPLICATE_STEP, CURSOR_ORDER_MISMATCH), requires a 64-hex evidence digest on every clean row (CURSOR_EVIDENCE_UNBOUND), keeps the 26 clean rows as they are and returns the first step without a clean record in the pinned execution order: `compatibility` (FIRST_RUN). For the live snapshot this is a RESUME_CANDIDATE, because the 147 KB payload was not read here; with the payload text the same cursor is an actionable RESUME (tested). A RETURN/BLOCKED row is a RETRY point, not a new execution. Without a pin or with an unreadable revision the result is BLOCKED; the current revision never replaces the pin.

## Bounded repair (D07)

The isolated fixture supplies the receiver repository, PR and first attempt for both the run and its job. This lets the existing observer bind the incident to the log reference. A foreign run, different head or different attempt must leave the exclusion unproven. The fixture exercises the production verifier without granting an operational effect.

`repair_state` first requires the complete history: the PR's earlier runs from the existing discovery (`prior_runs_of_current_pr`), must each contribute their archive (HISTORY_UNATTESTED, HISTORY_INCOMPLETE, HISTORY_FOREIGN_ARCHIVE); a run is excluded only when the existing verifier `verified_native_bootstrap_failure` accepts that exact run and its own job; the verifier fetches the terminal log by job id and the source at the run's head, so a valid log of another run cannot be borrowed (EXCLUSION_UNPROVEN otherwise), so an empty or partial list cannot reopen the initial budget. Then it calls the existing archive chain and budget. Tests show the cumulative count (1, 2, 3 attempts), BUDGET_EXHAUSTED at the limit, and rejection of a chain that forgets its prior archive, changes mandate or exceeds 3. An owner policy can only lower the budget. PR #5987 is the live case: a rejected run did not reset the budget and the next run recovered the earlier archive.

## Learning and EKB disposition

Read-only EKB readback found no row for the material failures of this program. `creator_ekb_candidates.v1.json` holds four candidates (route MIGRATION_VIA_MERGE_TRAIN, `written: false`): step retry with different evidence, chained archive rejection, missing tracking marker at bootstrap, and native self-evaluation that missed real blockers. `ekb_disposition` gives PRESENT when an EKB row names the code, PENDING_TRAIN for one unwritten governed candidate with evidence, and EKB_DISPOSITION_MISSING otherwise (including a candidate that claims to be written while readback shows nothing).

## Findings

- Third review (head 983ac48) left 2 provenance residuals: a projection readback could be recomputed by the reader, and an exclusion log was not bound to its run. The projection now yields only a candidate, and exclusions go through the existing run/job-bound verifier.
- Second review (head 0dcda72) left 2 residuals: revision content not verified against the pin, and D07 exclusions accepted without proof. Both now reuse the canonical check and the existing pre-admission verifier.
- The live readback verifies the pinned revision through the database CHECK and a steps projection digest, not by hashing the 147 KB payload here; a live consumer can pass the payload text and get the full-content check.
- First review (GPT, head f0a4986) found 3 blockers: resume did not bind rows to the execution and pinned revision, consumption was declared rather than proven, and an empty archive list returned the full budget. All three are fixed above with negative controls.
- The tracking issue also carries exits from PR 5970 posted by another session during this program; the ownership engine ignores them because they carry no program binding.

- The live execution 006 has been IN_PROGRESS since 2026-12-09 at `compatibility`; nothing resumes it automatically. The cursor is readable, but no carrier consumes it.
- Each pinned step has two orders: `step_order` (recorder index) and `execution_order`; for 28 of 40 steps the recorder index differs from the position in execution order (for example `completeness` is step_order 17 but execution_order 250). Resume must use execution_order.
- None of the program's material failures reached the EKB; the candidates above are the disposition, pending a Train write.
- The pinned revision does not mark steps as required; the current snapshot marks `evidence_log` and `report_output` optional. Resume treats every pinned step as required.

## Ceiling

Self-evaluated in the active native session; tests run locally. The resume and EKB results are readbacks and dispositions, not a resumed execution or an EKB write.
