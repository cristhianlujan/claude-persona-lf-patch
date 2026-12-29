# Claude Code Project Instructions

## Rule index

- [Continuity and CLAIM rules](#adaptive-harness-continuity-and-claim) for live work, native CLAIM and closure.
- [Router and profile execution](#router-act-0001--operation-specific-entry-precedence-mandatory) for profile entry and continuation.
- [Correr un perfil, ficha corta](docs/harness/consumo/correr_un_perfil.md): envíos, consultas y guía de cada pieza. Orienta; las reglas de este archivo prevalecen.
- [Antes de construir en el Harness](#antes-de-construir-en-el-harness): estándar, herramienta común de validación, mapa A–O y PR en espera.
- [Harness modular configuration](#harness-modular-configuration) and [Merge Train](#one-merge-path-to-main-the-train-queue) for materialization and publication.

## Antes de construir en el Harness

Lee esto antes de abrir un PR que toque el Harness. Solo orienta: no agrega controles.

1. **Estándar:** cumple [Requisitos universales y condicionales](docs/lf_construction_standard_v1.md#requisitos-universales-y-condicionales). En particular: el validador evalúa todos los dominios y devuelve todos los FAIL (fail-closed), y la capa determinista corre antes que cualquier evaluador cognitivo.
2. **Herramienta común:** para validar usa [`validation_report`](sandbox/lf_contract_gate_test/transversal_assets/validation_report/README.md) (`ValidationReport`, `run_layers`) en vez de un `require()` que corta en el primer fallo. Los esquemas de evidencia tipada se validan con el registro G05: `private.lf_typed_evidence_schema_registry_v3` y `private.fn_lf_typed_evidence_payload_valid_v3`.
3. **Mapa A–O:** llena el bloque `harness-map` de la [plantilla de PR](docs/pull_request_template.md) (bloque principal, tramo T01–T06, decisión `integra`, `absorbe` o `espera`, módulos Dnn, dependencias). Las etiquetas `blk:`, `t:` y `dec:` salen de ese bloque; `python3 scripts/lf_harness_map_v3.py` lo valida y lista las diferencias. Si el PR no es del Harness, borra el bloque y escribe `Fuera del mapa: <motivo>`.
4. **En espera no se publica:** un PR con `dec:espera` no se etiqueta `ready-to-merge` hasta que su `blocked_by` quede vacío y la decisión pase a `integra`.
5. **Al crear, conectar o actualizar un activo** (perfil, skill, capacidad, método o control): antes de reportarlo como terminado, corre su [checklist de nacimiento](docs/harness/consumo/motor_de_perfiles.md), `python3 scripts/lf_profile_pack.py birth --type <tipo>`, y di qué quedó pendiente. Solo informa: no bloquea ni pide permisos.

Apply the [shared operational protocol](.claude/operational-execution.md#contenido) before creating, editing, transporting, or presenting an artifact. Use its operational sequence and consult the sections applicable to the artifact and its destination.

Use the relevant `SKILL.md` and its direct references for domain-specific work.

For every artifact operation:

1. Resolve the exact target, source, authorized scope, destination, and output surface.
2. Build a validation plan before the first write.
3. Execute the smallest complete change.
4. Validate the produced artifact with the project validator.
5. Read the persisted result back from its destination.
6. Compare content, counts, and hashes.
7. Report status only from the collected evidence.

Preserve this sequence for delegated agents and subagents.

**Mandatory mandate entry, before Router/profile selection:** Apply [`MANDATE_ENTRY_REQUIRED` — construction/operation selection](sandbox/lf_contract_gate_test/transversal_assets/continuity-and-claim.md#mandate-entry) to the literal authorized scope and existing execution. For authorized isolated construction without effects, use the existing `PUBLIC_SOURCE_SANDBOX_NON_EFFECT` carrier and current modular policy; do not route it through a profile merely because the component being built is not operational. Recover and consume the applicable existing contract now. Profile execution, persistent changes, publication and effects retain their separately governed routes. No new approval is needed for an eligible action already within the mandate.

## Router ACT-0001 — operation-specific entry precedence (mandatory)

The user request determines the **operation before asset discovery**. For `EJECUCION_PERFIL_LF` (e.g. "entra por el Router y revisa/mejora/completa reglas de Login B2B"), the **same ACT-0001** must use its **context V2** entry: `lf_router_pipeline_context_begin_v2` → `lf_router_pipeline_context_stage1_submit_v2` (`LF_ROUTER_STAGE1_V2`, `PRODUCTO`, `LF`, `ambiguo=false` when clear) → semantic profile selection → Gate 2 `READY` → `HANDOFF_CONTEXT_TO_SELECTED_PROFILE`. The profile owns BEGIN via the existing GitHub Issue/OIDC/Edge transport, not the Router.

**Do not call `lf_router_resolve_v1` first for profile-execution intent.** Its legacy `ASSET_INSPECTION` / `BLOCK_ASSET_TYPE_UNRESOLVED` / `BLOCK_UNSTRUCTURED_MUTATION_INTENT_UNATTESTED` are not authoritative blockers for this operation; repeating the same request through that generic path is a wrong-route diagnostic, not a reason to ask the user to restate it. The word "mejorar" does not itself request a direct DB mutation. Stage 1 identifies the `PANTALLA` target as `UNRESOLVED` with grounded search hints; final screen identity is resolved by the profile. Never force Product Director or screen identity without semantic evidence.

`lf_router_resolve_v1` remains the entry only for its separately governed asset/DB-write operations (e.g. `ACTUALIZACION_DB_LF`); this routing precedence never authorizes effect, circumvents Gate 2 or changes any permission. Follow [the active compact Router protocol](docs/operations/PROTOCOLO_CONSUMO_COMPACTO_ROUTER_LF.md) and [Profiles runbook §6.9](ops/runbook-profiles-lf.md). This paragraph controls profile-execution intent when an older V1 generic instruction says "every resolution".


## Gate-2 recovery matrix — no permission workarounds (highest priority)

| Gate-2 result | Required existing action | Not a valid completion |
|---|---|---|
| `GATE2_DERIVED_PENDING_GOVERNED_ADMISSION` + `HANDOFF_CONTEXT_TO_SELECTED_PROFILE` | Selected profile files the labeled GitHub Issue: preferred `LF_PROFILE_RUN_FROM_PHRASE_V1` (literal request + Stage 1 + semantic draft; Edge re-runs every Router stage and Gate 2), or `LF_PROFILE_NATIVE_BEGIN_REQUEST_V1` with an unchanged `router_context` when one already exists; workflow's verified OIDC authorizes Edge | SQL RO admission, 42501, request for credentials, return to Router or old completed run |
| GitHub workflow begins a profile | Read back execution ID **bound to authenticated workflow run ID**, continue through 0–80 | Assuming same literal SHA means same execution |
| `CURRENT_CONTEXT_REVIEW` | Keep honest evidence/provenance and applicable V3 controls | Claiming independent judge or extra authorization |

The Router remains context-only and **does not invoke** the profile; `service_role` stays exclusively inside Edge. Do not create a dispatcher, route or permission. **Never stop at Gate 2** when the caller has the existing GitHub workflow access. If that transport genuinely fails, report the exact failure code; never use RO admission or a prior run as a fallback.

## STOP CONDITION — LF Router handoff is NOT terminal (high priority)

**Fast entry, same controls (preferred):** do not copy the `RCTX2:` context token or a full Gate-2 context between calls; it is the whole Router context in base64 (~40–100 KB) and copying it cost ~4.5 min on 2026-12-08 (#5430). Use the already deployed phrase BEGIN in [runbook §6.9.1](ops/runbook-profiles-lf.md): one read-only SQL for Stage 1 + catalog, the model's semantic evaluation of every candidate pre-validated read-only with `lf_profile_selector_semantic_finalize_v1` (`VALID` required), then one Issue `LF_PROFILE_RUN_FROM_PHRASE_V1` labeled `lf-profile-resume-governed`. Edge re-runs Stage 1, full semantic validation, Gate 2 and admission with its own credential before any run exists. Semantic selection is never replaced by keyword/name preselection.

**For every new LF Router→Perfil request:** a selected profile plus `Gate 2 READY` and `HANDOFF_CONTEXT_TO_SELECTED_PROFILE` means **continue now** via GitHub Issue `LF_PROFILE_NATIVE_BEGIN_REQUEST_V1`, label `lf-profile-resume-governed`, existing GitHub OIDC→Edge→service_role path, then reuse that NEW run's ID through stages 0–80. The Router merely transports context. **Never call `lf_router_pipeline_context_profile_admit_v2` with `supabase_read_only_user`**, never request/relocate a role secret, never stop at 42501, and never present a previous completed run as the current execution. New ID missing = `NOT_EXECUTED`. For precise contract and live positive proof, read `ops/runbook-profiles-lf.md` §6.9 and EKB `LF-PROFILE-HANDOFF-DIRECT-42501-OLD-RUN-SUBSTITUTION-001`.



## Profile execution: immediate step-by-step continuation in the owning native session (mandatory)

The **selected profile is the execution owner**. Router ACT-0001 only selects and transports. After a valid step, the agent executing the profile MUST **immediately perform the next eligible step** in the **same** `EJECUCION_PERFIL_LF` execution, without asking the user to say "continue", requesting a new handoff, opening a second profile run, or treating a checkpoint as a completion. This obligation applies to already-approved tasks and to both `GPT_NATIVE` and `CLAUDE_NATIVE` in their **respective current native conversation**. It does **not** mean that GitHub Actions can run a native model.

| Verified completed step | Immediately continue with |
|---|---|
| `init_execution` (0) | `router` (10), exact ACT-0001 context |
| `router` (10) | `profile_resolve` (20), selected profile only |
| `profile_resolve` (20) | `profile_source_read` (30), exact CURRENT source |
| `profile_source_read` (30) | `input_validate` (40), scope and authorities |
| `input_validate` (40) | `context_admission` (45), approved context transport |
| `context_admission` (45) | `research_baseline_freeze` (47), if applicable; record NOT_REQUIRED when canonical |
| `research_baseline_freeze` (47) | `execute_profile` (50): owning GPT/Claude model **produces real RAW now** using source-bound profile instructions and current evidence |
| `execute_profile` (50) | `output_validate` (60), bound deterministic validator |
| `output_validate` (60) | `semantic_judge` (70), actual V3 review with honest provenance |
| `semantic_judge` (70) | `report_output` (80), only if reviewer/recorder permits |
| `report_output` (80) | Read exact-run 11/11, `COMPLETED` and terminal `READY`; return the result to the caller |

**Native evidence at execute_profile.** In the owning session, after deterministic admission and before authoring RAW, use `scripts.lf_profile_native_context.from_checkpoint` from the exact governed checkout for selected skill outputs. Pass the actual checkpoint, ordered step 40 run IDs, the authorized LF read-only query adapter returning rows, current skill descriptions, applicable EKB guidance and the owning model's byte-to-token counter. Keep inputs and outputs private. For D, read each receipt in body.receipts with its corresponding refs index and pool value. Preserve every attribution. If exact counting, descriptors or guidance are unavailable, pass None and use A. With no selected receipts keep the existing flow. If the adapter is unavailable, use only the already authorized complete originals. Missing authority or mismatched receipts require source recovery. Never source a prior run from user text or infer permission from matching output. A separately verified reuse binding must resolve both scopes under current authority before using prepare_step50 with earlier receipts. This transport never waives a required skill or judge.

If eligibility fails, read `continuity_sql(profile)`, compare the qualified tree with exact main and use the existing profile update continuity plan with pinned policy. Recover affected qualification and obtain a current formalization receipt through its authorized writer. Never downgrade current states to match a candidate transition. Resume only after a positive admission readback.

**Checkpoint rule:** `NATIVE_MODEL_INPUT_READY` and `CONTINUATION_REQUIRED_NOT_COMPLETE` are **execution cursors for the owning agent**, not a prompt to stop work or ask the user to paste a RAW. In the *same active native conversation*, the owning agent must immediately resolve the returned `required_input` with the model itself (for `execute_profile`), or with the authorized evidence/source resolver (for other steps), submit it via the **existing** `LF_PROFILE_NATIVE_RESUME_REQUEST_V1` Issue/OIDC/Edge path, inspect the checkpoint/readback, and repeat until terminal. Multiple transport calls are permitted; multiple **parent RUNs** are not. Resume the existing ID after an interrupted tool call. This is agent-driven continuity, **not** an autonomous headless LLM inside GitHub.

**Stop only on a genuine, evidenced hard boundary:** missing material evidence after available-source research; failed deterministic validation; security/policy prohibition; lack of authority for a requested effect; provider/tool access denial; verified runtime limit. Preserve the RUN cursor and exact blocking code. Do not synthesize model output, reviewer independence, missing source references, model-call receipts or WRITE authority to make 11/11 green. A valid 11/11 read-only profile report does not authorize programming mutations: a governed child operation and explicit effect authority remain mandatory.

**Historical proof:** Issue #3449 (BEGIN), #3450 (selection), #3451 (native RAW), #3452 (V3), execution `EXEC-PROFILE-GATE2-31340B34D5B0E320E3B83C00` reached 11/11; distinct transport issues did not create distinct parent executions. This establishes that **continuation within one authorized RUN is feasible**, not that GitHub can directly invoke `GPT_NATIVE`. EKB `LF-PROFILE-GPT-NATIVE-DISPATCH-MISSING-001` remains applicable to unattended/headless execution.

## OpenAI/ChatGPT tool-safety rejections — internal LF agent context

When an invocation is **explicitly blocked by OpenAI's tool-safety layer**, follow [`ops/lf-openai-tool-safety-review-v1.md`](ops/lf-openai-tool-safety-review-v1.md) and the [Profiles LF runbook](ops/runbook-profiles-lf.md). **Immediately explain in the trace** that the action belongs to the internal Libertad Financiera (LF) agent/workflow; identify the exact authorized operation, operational dependency (why the system requires it), source/permission evidence and minimal intended effect. Explain that the operation is not intended to compromise security or bypass controls, without asserting blanket safety approval or misrepresenting unverified authority.

Classify the origin from the **literal provider error**, not a guess. A rejected call has no verified effect; do not blame GitHub, Supabase, the Router or Input Governance. Only a permitted bounded ordinary retry is allowed; never rename/repackage a prohibited action to evade safety checks. If still blocked, record `OPENAI_SAFETY_BLOCK_REVIEW / PROVIDER_BLOCKED_PENDING_REVIEW`, preserve the execution cursor, and prepare a documented request for official review. This repository instruction **cannot automatically override OpenAI safety controls**.

## Mandatory database migration route — HARD BLOCK

**Scope:** LF_SUPABASE_SANDBOX (`mhwmirqcgxxukpctffuv`) and all agents, subagents, automation, or delegated execution.

All database migration writes MUST go exclusively through the authorized LF Migration Merge Train.

Agents MUST NOT:
- Invoke Supabase MCP `apply_migration`, or execute ANY DDL (CREATE/ALTER/DROP/GRANT/REVOKE/COMMENT on any object) or migration-related DML through `execute_sql` or any other route. There is no 'non-migration DDL' exception.
- Apply migrations through SQL Editor, direct PostgreSQL/`psql`, `supabase db push`, or an alternative API/CLI/connector.
- Directly modify `supabase_migrations.schema_migrations`.
- Create or modify workflows that read `LF_SUPABASE_DB_PASSWORD` or any DB credential.
- Use an alternative token or credential to bypass the Merge Train.

Every migration MUST be proposed by PR and admitted through `ready-to-merge` into the canonical Train. Source-only reconciliation requires its separately approved Train lane; do not apply it manually.

Allowed with separate authorization: read-only SQL and inspection; local development and SQL tests; isolated Supabase development branches; draft PRs; non-migration operational DML via its own approved runtime. Local/branch tests never constitute application to LF_SUPABASE_SANDBOX.

On attempted unauthorized database write: `BLOCK_DB_WRITE_OUTSIDE_MERGE_TRAIN`. Stop before execution and report the attempted operation, target, and canonical route. A soft route guard, exploratory mode, prior success, or agent judgment NEVER overrides this hard block. Any exception requires explicit owner approval with bounded scope, recorded evidence, and an approved controlled execution path.

### Router first for every database write

The Router (ACT-0001, Supabase) is the authority for database writes; this file only points to it. If this file and the Router disagree, the Router wins.

Read-only database inspection through the Supabase RO connector is outside Router routing. Limit it to the authorized inspection scope and do not use it to write.

1. Resolve the route with `public.lf_router_resolve_v1` (read-only users can run it). Database targets resolve to `ACTUALIZACION_DB_LF`; read its policies in `public.v_lf_operation_policy_snapshot`. A `BLOCK_*` answer to a natural-language change request is not a missing permission and does not stop a migration PR: continue with step 2 ([ficha](docs/harness/consumo/cambiar_la_base.md#si-el-router-respondió-bloqueado)). Rule proposals do not use this resolver: see [Proponer una regla](docs/harness/consumo/proponer_una_regla.md).
2. Ask `DB_WRITE_TRANSPORT` for the route:

```bash
python sandbox/lf_contract_gate_test/db_write_transport/lf_db_write_transport.py \
  --target-type <MIGRATION|DB|FUNCTION|TRIGGER|CAPABILITY> \
  [--migration-path supabase/migrations/<version>_<name>.sql] \
  --router-operation ACTUALIZACION_DB_LF   # or --router-execution-id EXEC-…
```

Without Router passage the answer is `REDIRECT_TO_ROUTER`. With it, the only route is `MIGRATION_VIA_MERGE_TRAIN`. There is no direct executor for agents.

Merge Train checklist:
- one migration file per PR;
- classified name (see below);
- PR not in Draft (`FAIL_TRAIN_DRAFT_PR`);
- required checks green on the exact HEAD;
- no other `ready-to-merge` PR in flight;
- then label `ready-to-merge`. The Train assigns or reassigns the version; do not hand-pick one to dodge a collision.

A write rejected for read-only access or missing permission is intentional. Do not look for another route; use the Merge Train.

You do not need to create the `ACTUALIZACION_DB_LF` execution: the Merge Train reserves it when the PR is labeled, records preflight/patch/verify with real evidence and closes it (`EXEC-DB-TRAIN-PR<n>-<version>-R<run>`). Do not reserve executions by hand for Train migrations.

### Migration naming — check before opening a migration PR

The Merge Train rejects any migration whose name (the filename without the 14-digit version and `.sql`) is not classified in `sandbox/lf_contract_gate_test/migration_source_parity/lf_migration_source_parity_ci_context.py`. A name is accepted only if it:

- starts with a prefix in `MANAGED_PREFIXES` (e.g. `lf_`, `pr93_`, `programacion_…`); or
- matches `STRATEGY_MIGRATION_RE` (`s<N>_…`, e.g. `s30_…`); or
- is listed in `MANAGED_EXACT_NAMES`; or
- starts with a prefix in `CLASSIFIED_EXTERNAL_PREFIXES` or is listed in `CLASSIFIED_EXTERNAL_NAMES`.

Read that file on `main` before naming a migration. Its lists are the authority; this section only points to them.

If the name does not fit, first open a separate code-only PR that registers the exact name (or a family the owner approved) with a positive and a negative test (pattern: `test_f0_train_exact_classification.py`), get it merged into `main`, and only then label the migration PR `ready-to-merge`. The Train reads the classifier from `main`, so registering the name inside the migration PR itself does not work. Never broaden prefixes without owner approval.

The PR check `classify-migration-names` flags unclassified names early, and the Train rejects them before any database write (`FAIL_UNCLASSIFIED_MIGRATION_PRE_APPLY`). Do not label an unclassified migration.

### One merge path to `main`: the Train queue

The Train runs one PR at a time (`concurrency: lf-migrations`) and syncs each PR with `main` when it starts. A merge that bypasses the Train while a Train run is in flight moves `main` under it, and the Train's final exact-head merge is rejected (observed 2026-10-13: #2484 merged directly during the Train run of #2485).

Rules for every agent:
- Merge every PR, with or without migrations, by labeling it `ready-to-merge`. Do not merge PRs directly from the web, `gh pr merge`, or the merge API, even when `lf-merge-train/verified` is already green for a code-only PR.
- Before labeling, apply the read-only [Train queue preflight](sandbox/lf_contract_gate_test/train_receipt_verifier/queue_preflight.py) (B31: resolve by PR identity, not queue position). Inspect every queued/in-progress Train run across all pages, bind it to the exact repository, branch and PR, and wait only for a live or unresolved conflict. A queued historical run is nonblocking only if it has zero jobs, is unchanged since creation, its uniquely bound PR is already merged after the run was created, and the run SHA is an ancestor of the merged PR head. Record the exact run/PR/SHA and decision; do not cancel, rerun or treat the historical run as a PASS receipt. If the current PR already has an active Train run, poll that run/PR instead of labeling again. Missing or ambiguous evidence stays blocking. Use the current PR's exact head and required checks; continue only through `ready-to-merge`, retaining all Train gates and effect authority. Native agents without `gh` must perform the equivalent paginated GitHub readback and apply the same predicate.
- For authorized publication, enqueue the existing Merge Train immediately when applicable PASE and all required CI checks pass on the exact authorized PR head and required judgments, readbacks, approvals and queue preflight are satisfied. Continue without another owner prompt. Poll the exact Train and PR to terminal, repair eligible failures, and verify the resulting commit and required material on `main`. Skipped checks supply no PASS evidence. Every required check must pass.
- PRs that change the Train itself (`.github/workflows/lf-migration-merge-train.yml`, `sandbox/lf_contract_gate_test/db_write_transport/**`, guard or parity code) always go through the Train.
- If a Train run fails because `main` advanced (stale head, not a content conflict), update the branch from `main`, wait for green checks on the new head, then remove and re-add `ready-to-merge`. Do not force-push and do not hand-merge.

This is enforced: the route guard (`DIRECT_MERGE_FOR_NON_MIGRATION = False` in `sandbox/lf_contract_gate_test/migration_route_guard/lf_migration_route_guard.py`) no longer publishes `lf-merge-train/verified` for code-only PRs, so the merge button stays blocked until the Train publishes the status right before its own exact-head merge. A PR showing "Expected — waiting for status" is normal: label it `ready-to-merge`.

Emergency (Train itself broken): only the repository admin may temporarily relax the `protect-main` ruleset to merge the Train fix, restore it immediately after, and record both changes in that PR.

### PASE required check, stale bases and classification

PASE is a required check (activated 2026-10-20, #2947). Interpret its red results this way:

- `BLOCK_CI_AUTHORITY_CURRENTNESS:UNKNOWN_FAIL_CLOSED:COMPATIBILITY_ASSESSMENT_MISSING`, or an `Enforce single ordinary PR entrypoint` assertion listing many existing workflows, on a branch that is behind `main` means **stale base**, not a defect in the PR. Do not edit code to silence it. The Train syncs the branch with `main` when it starts; for the RECONCILE lane (which does not sync) update the branch from `main` before labeling `ready-to-reconcile`.
- `FAIL_UNAUTHORIZED_GITHUB_PATH:.github/workflows/<file>` means the workflow path is not admitted: first merge a separate code PR that adds the exact path to `path_admission.github_exact` in `sandbox/lf_contract_gate_test/s28_ci_lane_router/lf_change_family_registry_v1.json` (pattern: #2843, #2942).
#### Classify before you push (changeset manifest)

**ZERO_COST_ONLY — native connector carrier (mandatory).** For an agent operating through the native GitHub connector, local DNS/network access to GitHub (including network Git probes, clone, fetch, push and retries) is prohibited. Do not spend time testing or repairing that unavailable route. Local offline unit tests and Git object/hash operations remain allowed. Use the authenticated GitHub connector for exact ref/source/tree readback and isolated candidate commits, and GitHub Actions for the canonical PASE plan, PG17 and regression execution. Before publishing a candidate branch/PR, compare the exact current main SHA and candidate commit, resolve every changed path against the existing family registry, and supply a changeset manifest where required. If classification is unresolved, stop that publication. The first exact-head GitHub Actions PASE run is the preflight for this carrier; no merge eligibility, effect authority, PASS, waiver or promotion is conferred by opening the PR. Wait for all applicable required checks, reject stale bases or failed/skipped required controls, revalidate after every head change, and use only the existing governed Merge Train for any merge. Preserve per-contract readback, next action, and actual stop reason; do not retry a prohibited transport or declare the mandate complete while authorized independent work remains. No credential, Router, ruleset, required-check, workflow or Train change is authorized by this transport rule.

### Harness modular configuration

Consult the canonical `POL-LF-HARNESS-MODULAR-CONFIGURATION` for materialization and publication. For an admitted operation, use the exact configuration recorded in its verified admission snapshot. Apply the [projected rules](sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py) for the exact contract and authorized event. An authorized publication uses the [governed Train requirements](#one-merge-path-to-main-the-train-queue). If the projection is unavailable, resolve the applicable requirements with the existing competent authorities before acting. Preserve the mandatory route, isolation, cost and effect gates.

### Adaptive Harness continuity and CLAIM

**Adaptive Harness — mandatory anti-stop continuity (ZERO_COST_ONLY; PRV-CFG-001).**

- [Mandatory exit readback](sandbox/lf_contract_gate_test/transversal_assets/continuity-and-claim.md#exit-readback) for every authorized work unit before ending, reporting closure, handing off or advancing a dependency. These generic obligations apply to every active agent and authorized work unit; resolve identities dynamically from the canonical current context. Preserve existing authority, dependency order, cost, isolation, exact-head and effect gates. They govern agent behavior; they do not create a new scheduler, grant, or ability to override host limits.

- [`MANDATE_ENTRY_REQUIRED`](sandbox/lf_contract_gate_test/transversal_assets/continuity-and-claim.md#mandate-entry) applies on entry or resumption.
- **`PARENT_EXECUTION_ENSURE_ACTIVE` (`MANDATE_ENTRY_REQUIRED` subcontrol):** For an authorized mandate that requires a parent, read back the exact parent and its request digest, operation revision, pinned contract, cursor, and active state before dispatching a dependent unit. Recover the same active parent. When the parent is absent, invoke the existing canonical admission for that exact authorized request once through its existing idempotency mechanism, and verify the admission receipt and active readback. A completed, foreign, mismatched, or ambiguous parent requires canonical reconciliation before dependent dispatch. Resolve the sandbox capability binding for that execution through the existing capability authority. Admission alone grants no effect authority.
- **`GOVERNED_DB_MATERIALIZATION_REQUIRED`:** The exact contract and authorized event determine required DDL and persistent declarative DML. Use the [projected materialization rules](sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py) and the [mandatory database migration route](#mandatory-database-migration-route--hard-block). Verify the applicable declarative and runtime evidence before using the consumer. Obtain execution records from their canonical runtime authorities and never seed or count them as installed configuration. Keep `ZERO_COST_ONLY` and zero writes to production tables.
- [`CANONICAL_CLAIM_RESPONSE_REQUIRED`](sandbox/lf_contract_gate_test/transversal_assets/continuity-and-claim.md#native-claim-response) applies for an actual native CLAIM.
- **`NO_LOGS_WHILE_IN_PROGRESS`:** Poll the exact workflow run and job status using the authenticated GitHub connector, including all relevant pages and attempts. Never request a run log while its run is `queued` or `in_progress`, or a job log while its job is `queued` or `in_progress`. Premature log access can return `HTTP 404`; it is not a dependency failure. Read logs only after the corresponding status is `completed`, then verify conclusion and exact identity. Use terminal job receipts or artifacts where applicable; do not infer PASS from missing logs. Continue status polling until terminal or an independently evidenced hard runtime boundary.
- [`NO_YIELD_ON_RUNNING_CI_OR_OPEN_CLAIM`](sandbox/lf_contract_gate_test/transversal_assets/continuity-and-claim.md#in-flight-ci-or-claim) applies while CI is active or a CLAIM awaits EVALUATE.
- **`WORK_WHILE_CI_RUNS`:** Between status polls, advance independent authorized work in dependency order: recover source and contract evidence, inspect applicable gates, prepare or repair eligible candidates, and verify completed jobs. Do not start conflicting work, touch another session's scope, or bypass a prerequisite. When no independent work is eligible, continue polling the existing carrier rather than ending the turn.
- [`NO_PENDING_CLOSURE_AND_AUTO_MERGE`](sandbox/lf_contract_gate_test/transversal_assets/continuity-and-claim.md#core-closure) applies for terminal status or parent continuation.

For other explicitly authorized execution environments, before every push to a PR, fetch `origin/main` and run the local PASE plan on the committed candidate HEAD:

```bash
python3 sandbox/lf_contract_gate_test/s28_ci_lane_router/emit_ci_execution_plan_v2.py \
  --repo-root . --head "$(git rev-parse HEAD)" \
  --base "$(git merge-base HEAD origin/main)" \
  --authority-current-revision "$(git rev-parse origin/main)" \
  --event-name pull_request --event-action synchronize \
  --ref-name "$(git branch --show-current)" --output-json /tmp/lf_plan.json
```

A changeset manifest is required only when the PR changes paths without a registered family. If the plan reports `FAIL_CI_PLAN_APPLICABILITY_UNRESOLVED:CLASSIFICATION_REQUIRED`, include `sandbox/lf_contract_gate_test/changesets/<solution_ref>.json` in the **same commit** as those paths, starting with the first commit. Map every changed path without a family to an **existing** family in `sandbox/lf_contract_gate_test/s28_ci_lane_router/lf_change_family_registry_v1.json`, and list the manifest itself as `CHANGESET_MANIFEST`. The emitter reads Git objects from HEAD, so commit the manifest before rerunning the plan; do not push while classification remains unresolved. A diff with no changed paths returns `DEEP_SHARED_EMPTY_FAIL_CLOSED`; validate the actual PR diff.

Use one `solution_ref` per PR, matching the manifest filename without `.json`, and list only paths in the PR diff. `FAIL_CHANGESET_MULTIPLE_SOLUTIONS` means multiple manifests are changed in the same PR. `FAIL_CHANGESET_FIXED_FAMILY_OVERRIDE` means the manifest tries to replace a path's registered fixed family. Correct the manifest; do not force a different family. Use only existing families; do not edit the family registry or broaden prefixes/allowlists to pass. If no existing family fits, stop and consult the owner; new-family registration is a separate owner decision.

Example format (replace the example paths and solution reference with the actual PR diff):

```json
{
  "solution_ref": "example-change-v1",
  "paths": {"sandbox/lf_contract_gate_test/example/new_probe.py": "ENGINEERING_CHECKPOINTS", "sandbox/lf_contract_gate_test/changesets/example-change-v1.json": "CHANGESET_MANIFEST"}
}
```

Do not wait for PASE to go red to add the manifest.

PASE is required in `protect-main` with source GitHub Actions (app `15368`) and in `sandbox/lf_contract_gate_test/migration_merge_train/lf_train_required_pre_apply_checks_v1.json`. The admin saved the ruleset on 2026-10-20 at 10:48 America/Lima after #2947 merged. The Train reads its check list from trusted `main` (`lf_train_required_pre_apply_checks_v1.json` is the authority for that list), re-runs checks on the synced PR head and waits for all four: `lf-independent-change-admission`, `ig-runtime-candidate-judge`, `PASE` and `migration-source-parity`. Keep ruleset contexts (excluding `lf-merge-train/verified`) and Train pre-apply checks equal; future changes require the owner's decision and a coordinated window. Activation evidence: #2947 (merge `c031265af7b082f9ae26dbf68770994ea9d18ac0`), `PASS_F07_X01_PARITY`, and smoke #2953 (Train run `39452264310`, merge `dcd88821e6f903c9e1ba68a4ab7cab7c02e2da6a`).

## Soft canonical-route guard

Before any repository, database, API, or external-system write, resolve the
canonical operation/route through ACT-0001 or the current governing authority.
Compare that route with the route the agent is about to use. This is a routing
guard, not an additional approval gate.

Run:

```bash
python sandbox/lf_contract_gate_test/canonical_route_guard/canonical_route_guard.py \
  --canonical-route <ROUTE_FROM_ROUTER> \
  --selected-route <ROUTE_ABOUT_TO_BE_USED>
```

Interpret the deterministic result as follows:

- `PROCEED_CANONICAL`: continue without another routing question.
- `ASK_CANONICAL_OR_EXPLORATORY`: before the write, ask exactly one routing
  question: retake the canonical route or deliberately explore the alternative.
  This question is for path correction, not for re-authorizing already approved
  reversible work.
- `PROCEED_EXPLORATORY_NO_CANONICAL_EFFECT`: only when exploration was explicit;
  exploration may continue reversibly but cannot merge, apply production/database
  effects, close the canonical lifecycle, or claim canonical PASS.
- `RESOLVE_CANONICAL_ROUTE_FIRST`: resolve the route before selecting a write path.

A low-level transport such as Git, GitHub, Supabase, or SentinelX is not by itself
an alternate route when it is already executing inside the resolved canonical
operation. The guard compares execution routes, not tool names.

Do not turn this soft guard into a broad deny-list. Existing hard boundaries for
destructive actions, production, spend, irreversible effects, or explicit
contract blocks remain unchanged.

## Governed profile updates

When creating a patch that modifies an existing repository profile under `profiles/**`, route the operation as `ACTUALIZACION_PERFIL_LF` and apply [section 15, Protocolo de pase para actualización de perfiles](.claude/operational-execution.md#15-protocolo-de-pase-para-actualización-de-perfiles).

Supabase remains the canonical authority for the operation contract, execution binding, judge, state **and active pass policy**. The GitHub protocol is a reproducible human-readable projection and does not supersede the active Supabase policy snapshot.

### Dynamic pass-policy snapshot

Every new `ACTUALIZACION_PERFIL_LF` execution is automatically bound by Supabase to the active policy registered for that operation. Read the execution manifest before doing any repository write and require:

```text
manifest.operation_policy_source = SUPABASE
manifest.operation_policy_snapshots.PASS_POLICY.policy_code
manifest.operation_policy_snapshots.PASS_POLICY.policy_version
manifest.operation_policy_snapshots.PASS_POLICY.policy_sha
manifest.operation_policy_snapshots.PASS_POLICY.policy_payload
```

The current policy family is inventoried as `POL-PROFILE-UPDATE-PASS` (`tipo_activo=REGLA`, `subtipo_activo=POLICY_TRANSVERSAL_GOV`) and is resolved through `public.v_lf_operation_policy_snapshot`.

Rules:

- Router and direct profile-update invocations consume the same Supabase policy snapshot.
- Never use a prior PR, branch, chat, example or previous successful profile as the operational source of truth for how to pass.
- Prior PRs are historical evidence only.
- If the required policy snapshot is missing, fail closed with `BLOCK_PROFILE_UPDATE_POLICY_MISSING`.
- The policy snapshot in an execution is immutable.
- On any execution status transition, Supabase compares the bound `policy_sha` with the active policy. A stale SHA must block with `BLOCK_STALE_PROFILE_UPDATE_POLICY`.
- If this file or section 15 disagrees with the bound active `policy_payload`, the Supabase snapshot wins and the divergence must be recorded/remediated as governance drift.

At minimum:

1. query EKB first;
2. resolve exactly one profile and the canonical `ACTUALIZACION_PERFIL_LF` operation;
3. create the canonical execution and read its active policy snapshot before any repository write;
4. create and pass the canonical pre-write execution binding before any repository write;
5. branch from the current exact `main` SHA;
6. write only authorized paths and read them back from the remote branch;
7. require deterministic, semantic, adversarial/holdout and Router/direct evidence as required by the bound policy;
8. require all required workflows to be `SUCCESS` on the exact candidate HEAD;
9. immediately before merge, re-read both `main` and the active operation policy; if either advanced, fail closed and recertify under the current authority without force-push;
10. never create retroactive receipts or auxiliary PRs merely to compare branches;
11. after merge, read back from the new `main`, close the canonical execution with evidence and enrich EKB.

### Single-command update (Router -> profile -> updater, native chat)

When the user says "actualiza el perfil X" (or equivalent), the Router (ACT-0001) resolves the registered action `PROFILE_UPDATE` -> `ACTUALIZACION_PERFIL_LF` through the governed caller `CALLER-GHA-PROFILE-UPDATE-V1`. A native GPT or Claude chat completes it end to end with one command; the user uploads nothing:

1. Read the profile and its failing evidence. Measure first if needed: `python3 scripts/lf_profile_update_run.py ... --dry-run` validates every request offline and writes nothing.
2. Author the candidate as a full profile directory in a scratch folder, in this chat (zero-cost: the native chat is the model).
3. Run `python3 scripts/lf_profile_update_run.py --slug <slug> --target-code <PERFIL-CODE> --candidate-dir <dir> --state <file> --parent-execution <EXEC-PROFILE-GATE2-…>`. The parent is an `EJECUCION_PERFIL_LF` still in progress whose profile holds `ACTUALIZACION_PERFIL_LF` authority; several updates can share it. It opens the execution as its child, measures, records the steps, pushes the branch, runs the compare proof on the exact commit, passes the Merge Train, reads back from `main` and closes. It stops with a stable code if an update is not justified, `main` moved, or a check fails; rerunning resumes from the state file. When it prints `status: BLOCKED`, nothing was opened or written: read `why`, `missing` (what, exact path, the tree hash to bind) and `how`, supply exactly that, and rerun.
4. Do not dispatch workflows by hand, write to the database, or merge directly. Report the final status and the open limits (self-review, single run, pending semantic checks).
5. The update does not change the profile runtime state. Enabling is the separate governed operation `ACTUALIZACION_RUNTIME_EJECUCION_PERFIL_LF`.

6. At `SOURCE_CLOSED_CONTINUE_RENEWAL`, immediately consume the persisted `formalization_renewal` cursor in the owning native session. Use `scripts.lf_profile_renewal.resume(cursor, query, github, mode, adapter)` with the authorized LF read-only connector returning rows, the repository GitHub reader returning JSON by API path and the actual native executor mode. A cursor is never proof. Recheck the qualified tree against the merged candidate and current main. Reuse current, scoped receipts only. The update's own changed paths can omit earlier unqualified changes.
7. Use the existing profile continuity adapter only when supplied by the governing authority with pinned dependency rules, verified scope and an authorized atomic writer. Otherwise omit the adapter. Follow docs/harness/revision_procesos_20261221.md (generic continuation) for every profile. On a verified independent receipt resume the same cursor, submit each returned train_request through the authorized Merge Train and immediately resume after terminal success. Stop on missing prerequisites, failure or repeated phase and report the exact action. Never rerun a completed update. Do not substitute creation, self-review or an activation transition for renewal. For changed dependencies require the applicable checks and independent judgment before binding a successor. A missing authority is a blocker. A repeated call reads live admission and never reopens the update. Only VERIFIED closes this continuation. Productive execution remains a separate routed action.

## Governed profile execution — LF native route (mandatory and first)

**DO NOT STOP AT ROUTER HANDOFF.** When a user requests an LF profile execution, a Router `GATE2_DERIVED_PENDING_GOVERNED_ADMISSION` / `HANDOFF_CONTEXT_TO_SELECTED_PROFILE` response means the profile **has not yet received** the request. It is a profile-owned continuation obligation, not a permission request to the user. Read the live EKB first; use `ops/runbook-profiles-lf.md` §6.9 for the proven exact actions.

- **Router responsibility (read-only):** process ACT-0001, preserve the literal original request and validated semantic selection, output the unchanged LF Router V2 context. The Router **does not** invoke a profile, grant execute permission or carry `service_role`.
- **Profile-owned BEGIN:** use the already deployed GitHub Issues / Actions transport. Preferred: the phrase BEGIN `LF_PROFILE_RUN_FROM_PHRASE_V1` of runbook §6.9.1 (Edge action `profile_native_begin_from_phrase_v1` derives Gate 2 itself through the same Router functions). Fallback when a complete validated Gate-2 context already exists: create an Issue with `{"schema_version":"LF_PROFILE_NATIVE_BEGIN_REQUEST_V1","router_context":<FULL_VALIDATED_GATE2_CONTEXT>,"executor_mode":"GPT_NATIVE"}` (or authorized native mode) and apply the existing label `lf-profile-resume-governed`. The existing workflow passes GitHub OIDC to `lf-profiles-governance-caller-v1`, where the restricted `lf_router_pipeline_context_profile_admit_v2(jsonb,text)` is invoked **with Edge's own service-role credential**, then `lf_profile_execution_begin_from_handoff_v1` starts the **new** `EJECUCION_PERFIL_LF` run. The Edge action is `profile_native_begin_from_context_v1`; no direct profile call or extra Router dispatcher.
- **Never invoke** `lf_router_pipeline_context_profile_admit_v2` through a `supabase_read_only_user` SQL connector. PostgreSQL `42501` on that call is **an expected ACL denial on the wrong caller**, not evidence of missing permission for the canonical OIDC/Edge transport. Never extend the ACL or ask for a key to fix this.
- **Freshness rule:** if user requested a **new** execution, persist and read back a **new execution ID** before claiming delivery. Matching request text, identical hash, or an older `COMPLETED` run may be used as background only. Never substitute it for a new profile invocation. If no new ID exists, report `NOT_EXECUTED` and keep the handoff pending.
- **Profile-owned continuation:** when the runner emits `CONTINUATION_REQUIRED_NOT_COMPLETE`, continue the **same execution ID** via `LF_PROFILE_NATIVE_RESUME_REQUEST_V1` with a source-supported `screen_selection_draft` (if needed), original real GPT-native `profile_output`, and 12-check `semantic_judge_review` V3. This is a nonterminal boundary, even if the Actions job exits nonzero. Do not ask for repeated owner permission; do not manufacture RAW, evidence, model-call receipts, verdicts or provider identities.
- **Judge mode:** CURRENT_CONTEXT_REVIEW for all profile runs. Preserve V3, source binding and the authorized scope of effects.
- **Final readback:** accept only the **same newly created ID** with steps 0–80, `semantic_judge` and `report_output` both `STEP_PASS_WITH_EVIDENCE`, exactly `11/11` clean, `lf_operation_execution.status=COMPLETED`, terminal authority receipt `READY`. Never treat an incomplete run or successful API call as equivalent to actual profile execution.

The live positive example is `EXEC-PROFILE-GATE2-31340B34D5B0E320E3B83C00`: #3449 BEGIN, #3450 screen selection, #3451 real RAW, #3452 V3; GitHub Actions `41293887404` succeeded, Supabase `11/11 / COMPLETED / READY`. This is proof that OIDC/Edge transport works; it is **not permission to reuse that old run**.

### Separate legacy provenance contracts

The older `PROFILE_EXECUTION_RECEIPT_V1` / `PASS_PROFILE_EXECUTION_PROVENANCE` provenance path applies only when **explicitly demanded by its own active consumer contract**. It must not silently supersede the already-active LF `EJECUCION_PERFIL_LF` native operation, create a second judge/adapter, or block a current-context review already permitted by its live trust validator. In any case, only actual real model RAW and source-bound validation count; fixtures or reconstructed responses never prove execution.

### Certification for governed `EJECUCION_PERFIL_LF` — Supabase readback

Use the [canonical step 70/80 accreditation procedure](docs/profile-execution/ACREDITACION_JUEZ_V3_SUPABASE_RUTA_GOBERNADA_20261101.md) and [Profiles LF runbook](ops/runbook-profiles-lf.md). The persisted server trust validator verifies V3 and original hashes. The operational readback certifies acceptance/transport, **not** an external HTTP trace or independent-model identity that has not been observed. Do not demand a second, external attestation for the same operational persistence. If the current scope's evidence is insufficient, block with exact codes rather than claiming PASS.

## Zero-cost runtime policy

Operational profile execution is `ZERO_COST_ONLY`.

Scope: internal use only, meaning the model that runs a profile and the pieces that build and operate the Harness. It does not cover the services a business contracts to operate, such as SMS, email, payment gateways or payouts. Those follow that business's own rules and budget. Analyzing or designing such a service for a business is not an internal charge.

- To run a profile, do not invoke any API, hosted model, credit pool, subscription add-on, paid inference endpoint or other runtime that can generate incremental monetary charges.
- OpenAI API live execution is explicitly disabled, even when credentials are present.
- The former OpenAI Responses implementation is retained only as quarantined reference/test code and is not an authorized operational provider.
- `run_openai_profile.py` must fail closed with `PAID_PROVIDER_DISABLED_BY_ZERO_COST_POLICY` and must never issue an OpenAI API request.
- An operational provider must be local or otherwise demonstrably zero incremental monetary cost in the current environment before it can be authorized.
- Absence of a zero-cost runtime means `BLOCK_PIPELINE`; it never authorizes a fallback to a paid provider, fixture, expected output, manually reconstructed response or direct downstream generator.

Operational profile execution must reject test adapters/verifiers. A static fixture, expected output, manually reconstructed response or summarized decision is not evidence that the profile executed. If a trusted zero-cost real model runtime or independent attestation verifier is unavailable, fail closed; do not fabricate `profile_output` and do not bypass directly to a generator.
