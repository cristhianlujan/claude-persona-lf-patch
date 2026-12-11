# LF Harness — direct operation admission and skill update lifecycle

Status: implementation dependency plan; no runtime or effect authority. #5687 / H01–H02. Existing candidate #5781 frozen.

## Causal boundary

The real transition at [run 48850615756](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/48850615756) blocked at E4: missing operation, rule-package and effect-scope pins, historical admission evidence absent; lifecycle contract undeclared. Do not adopt that execution. Direct source publication by PASE/Train is not a native operation admission.

Existing components to compose:
- ACT-0001 registered action/caller resolution `lf_router_governed_caller_route_v1`; its route eligibility is not effect authority.
- `fn_lf_operation_reserve_execution_v1` (idempotent ledger reservation), the existing Router authority and effect-scope checks.
- `lf_execution_admit_v1`, the existing lease, typed artifact carrier, `lf_execution_transition_decide_v1`, recovery plan and canonical recorder.
- Existing SKILL_UPDATE owner/source checks and pre-write, semantic, regression and publication gates. Never replace them by an OIDC identity or a self-declared approval.

H01: introduce no parallel registry or dispatcher. The existing governed caller needs an operation-owned, exact target and owner authorization for a direct root (not a fictitious profile parent). The current opener and recorder require an authorized profile parent and invocation; they remain unchanged until a separately qualified direct-admission producer/recorder is wired. Reuse the current core, route catalog, source-owner verification and reservation. The direct root must start with a fresh execution, an idempotency key bound to the immutable mandate/target/authorized scope, server-authenticated native mode, init receipt and admission pins. Reject missing authorization, mismatched scope, duplicate/mismatched replay, foreign cursor, stale material, and effects before their gates. Verify the owner authority through the existing governed channel; do not infer it from a label or body alone.

H02: current operation revision `6ae9455021c8d35351788e0077de5265e9ed343950af14ef3e16a4f6f9676476` lacks lifecycle and qualification. First freeze it in existing immutable operation history and register the v0.2 lifecycle proposal as CANDIDATO_READ_ONLY. Its five event declarations identify only observed current producers, not the future direct root. Preserve all v0.1 constraints; no effect, stage-map, qualification or live contract changes. Project the exact revision using the existing candidate material resolver only after this Train completes. Before activation, bind the actual direct producer and recorder, map all applicable stages from the existing operation contract, verify the normative occurrence adapter and required qualification suite, and reject undeclared effects. Do not infer a future event or copy a historical judgment.

## Incremental acceptance (native, not CI fixtures)

One direct operation, three distinct authenticated runs: A (baseline/source and exact pin) → A+B (consume only A's necessary artifact and new scope) → B+X (consume B, reuse A only if dependency requires). Supabase must show the same execution ID, clean ledger steps, exact artifacts and receipts, recovery decision/cursor, context reads, and observed consumption; interruption/replay and dependency invalidation measured separately. No user intervention to select the next cursor. Existing PASE/Train remains the sole publication path. ZERO_COST_ONLY.

## H01 private adapter — implementation candidate

The adapter uses the existing operational event ledger for a Train-recorded owner confirmation restricted to one exact public source, operation, target and native mode. The confirmation is documentary, not identity verification. It never grants effect authority. The private adapter re-derives ACT-0001, verifies the canonical existing-skill root, exact qualified live contract and its bound E1 producer, reserves one new root idempotently, records factual init evidence, requests the Harness decision and four admission pins, and returns the canonical recovery plan. The original parent-based opener/recorder remain untouched. Service-role execution is revoked: H02/H03 must bind a qualified direct producer and a verified Edge caller/source readback plus the actual recorder before exposing it. The current source-family adapter is existing Git skill ownership; other operations require compatible registered proof and init contracts, never automatic access. No legacy execution adopted, no source or effect authorization transferred. #5781 spans multiple governed paths; its broader publication authority must remain separately verified; this scoped admission alone cannot authorize those paths.

The approved source anchor is immutable, but unrelated movement of `main` does not invalidate it when the trusted caller independently reads current main and the target and README blobs remain identical. A changed target or README is outside this authorization and must not be silently accepted. The root request digest remains stable across compatible main movement.
