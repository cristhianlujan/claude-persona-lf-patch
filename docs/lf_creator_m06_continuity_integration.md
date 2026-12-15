# M06 — Integrate Harness continuity, recovery, context and learning without duplicate engines

Stage M06 of `sandbox/lf_contract_gate_test/profile_creator_development/plan.v1.json` (plan_ref 75f39c3, plan_sha256 476653ff…). Sandbox candidate, not activated: no database write, no EKB write, no effect authority.

## Acceptance (plan M06)

- Resume exact pinned operation without rerunning clean work
- Repair material failure with bounded D07 budget
- Verify actual consumption, enforcement and EKB disposition

## One existing engine per concern

`creator_harness_integration.candidate.v1.json` binds each concern to exactly one engine that already exists; `continuity_integration.validate_manifest` rejects an unbound concern, a second engine for the same concern (DUPLICATE_ENGINE), an engine that is not present in the repository (ENGINE_MISSING), a concern served by a new module of this program instead of the existing engine (NEW_ENGINE_FOR_EXISTING_CONCERN) and a binding without consumers or evidence (CONSUMER_UNWIRED).

| Concern | Existing engine |
|---|---|
| RESUME_PINNED_OPERATION | per-execution revision pin and immutable revision history (`lf_creator_execution_revision_pin_v1`, migration 20261208175200) plus the recorder's step rows |
| STAGE_CONTINUITY | `program_continuity.admit_program_stage` (successor admission and stage exit) |
| BOUNDED_RECOVERY_D07 | `runner.consolidate_recovery_archives` with `native_evaluation_consumer.bounded_recovery_settings` |
| EVALUATION_CONSUMPTION | `judge_consumer.evaluate` (built in M05, program-owned) |
| LEARNING_EKB | `native_evaluation_consumer.prepare_learning`; persistent EKB only through the Merge Train |

`continuity_integration.py` holds no engine: it reads the engines' state or calls them.

## Resume (live readback)

`creator_resume_readback.v1.json` is a read-only snapshot (2026-12-15 23:02Z) of the live Creator execution EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-006: its pin (revision b94a8999…, pinned 2026-12-09), the pinned revision's 40 step contracts read from the revision history, and the 26 recorded steps. The current operation revision is 0f026118…, so the revision moved after the pin.

`resume_point` reads the pinned revision's steps, checks every recorded row belongs to them with the pinned `step_order` (CURSOR_FOREIGN_STEP, CURSOR_DUPLICATE_STEP, CURSOR_ORDER_MISMATCH), keeps the 26 clean rows as they are and returns the first step without a clean record in the pinned execution order: `compatibility` (FIRST_RUN). A RETURN/BLOCKED row is a RETRY point, not a new execution. Without a pin or with an unreadable revision the result is BLOCKED; the current revision never replaces the pin.

## Bounded repair (D07)

`repair_state` calls the existing archive chain and budget. Tests show the cumulative count (1, 2, 3 attempts), BUDGET_EXHAUSTED at the limit, and rejection of a chain that forgets its prior archive, changes mandate or exceeds 3. An owner policy can only lower the budget. PR #5987 is the live case: a rejected run did not reset the budget and the next run recovered the earlier archive.

## Learning and EKB disposition

Read-only EKB readback found no row for the material failures of this program. `creator_ekb_candidates.v1.json` holds four candidates (route MIGRATION_VIA_MERGE_TRAIN, `written: false`): step retry with different evidence, chained archive rejection, missing tracking marker at bootstrap, and native self-evaluation that missed real blockers. `ekb_disposition` gives PRESENT when an EKB row names the code, PENDING_TRAIN for one unwritten governed candidate with evidence, and EKB_DISPOSITION_MISSING otherwise (including a candidate that claims to be written while readback shows nothing).

## Findings

- The live execution 006 has been IN_PROGRESS since 2026-12-09 at `compatibility`; nothing resumes it automatically. The cursor is readable, but no carrier consumes it.
- Each pinned step has two orders: `step_order` (recorder index) and `execution_order`; for 28 of 40 steps the recorder index differs from the position in execution order (for example `completeness` is step_order 17 but execution_order 250). Resume must use execution_order.
- None of the program's material failures reached the EKB; the candidates above are the disposition, pending a Train write.
- The pinned revision does not mark steps as required; the current snapshot marks `evidence_log` and `report_output` optional. Resume treats every pinned step as required.

## Ceiling

Self-evaluated in the active native session; tests run locally. The resume and EKB results are readbacks and dispositions, not a resumed execution or an EKB write.
