# Skill Creator Skill Pack — LF

Status: CANDIDATE_READ_ONLY / PRUEBA_SANDBOX_PENDING
Pack ID: SKILL_CREATOR_PACK_001
Operational identity: ACT-0043 — SKILL_CREATOR_LF_20260517_v0.2_CANDIDATO
Operational source: Supabase public.v_lf_fuente_operativa / ACT-0043; CREACION_SKILL_LF / creator_asset.
Historical provenance only: ACT-0045 — SKILL_CREADORA_PERFILES_Y_CARDS_LF_v0.1_CANDIDATO (not the operational identity of this pack).

## Purpose
Create complete, reusable, testable LF skill packs. The output must be a full pack, not a basic prompt or instruction note.

## Activation triggers
Activate when the user asks to create, improve, adapt, repair or standardize a skill.

## Do not activate when
- The request is only simple rewriting, translation or explanation.
- There is no expected reusable skill artifact.
- Source authority or operational scope is missing and cannot be safely assumed.

## Required inputs
- Skill objective
- Source authority
- Operational scope
- Allowed outputs
- Forbidden outputs
- Acceptance criteria
- Blocking criteria
- Expected handoff
- Target repository path when GitHub output is requested

## Required output modes
- `SKILL_PACK_CREATED`
- `RETURN_TO_ORCHESTRATOR`
- `RETURN_TO_WORKER_FOR_SELF_REPAIR`
- `BLOCK_PIPELINE`

## Minimum deliverable
A valid skill pack must include SKILL.md, README.md, contracts, schemas, judges, checklists, examples, fixtures, validators, evals, handoffs and adapters.

## Blocking rule
If the result is prose-only or a single reusable prompt, return `RETURN_TO_WORKER_FOR_SELF_REPAIR` with `BASIC_SKILL_OUTPUT_NOT_ACCEPTABLE`.

## Runtime rule
This pack creates candidates. It does not approve, verify, merge, enable runtime, enable production general or modify official documents by itself.

## Integral acceptance — mandatory, positive outcomes (v0.8)

A05 **PASS** only when at least one intended, authorized consumer profile is actually associated through an enabled, governed policy and the skill is present in the catalog with a CURRENT descriptor.
A08 **PASS** only when a real invocation of this exact skill revision by an authorized associated profile is persisted in the canonical invocation ledger, with a validated output; governed write skills additionally require the child operation's verified effect. A planned or simulated invocation is not PASS.
A10 **PASS** only when the published package, exact readback, governed registration, association and actual invocation demonstrate a usable skill. A documentary candidate alone is not PASS.

Missing, stale, or merely planned evidence means BLOCKED / RETURN_TO_WORKER, never Cumplido. Documentary pack completion is an intermediate milestone, not operation closure. Keep the operation open until the server-derived acceptance gate passes; never fabricate receipts. The separate governed registration, qualification, formalization and association routes remain mandatory. The creator itself cannot grant runtime/production authority. For the Reparador's WRITE_GOVERNED creator invocation, use the official native OIDC invoker and actual child execution receipt, not Step40 semantic selection. Opening the child does not establish its completion.

## SC-17 — discover, evaluate and repair capabilities before writing

Operational authority remains Supabase. Use the current six SC-17 step contracts and judge binding, never activate from this document alone. Preserve the 39-step route and A05/A08/A10.

- At repo_inventory_full, derive capabilities from intake and functional requirements, search synonyms and implementations across all seven domains through the existing native workflow, and read the authenticated snapshot. A file list is not a capability search. Bound result limits are BLOCKED, not absence.
- At generic_vs_specific, read each hit, classify FIT/PARTIAL/INCOMPATIBLE with material evidence and decide REUSE/ADAPT/NEW per capability. CANDIDATE is not operational. NEW is not a default. Compare capability, interface, limitations, business and real readiness.
- Build research-to-rule and decision matrices, coherent pack and executable tests. At rubric/sandbox capture initial evaluation, actual functional cases, test matrix, mutation receipts and correction or clean evidence. Repair the generating cause and repeat original cases without changing criteria.
- At the existing pre-write gate, use PREPARE then SUBMIT of the native V2.7 judge through the same Issue/OIDC path. The same LLM evaluates in a differentiated role against the material packet; the runner derives the receipt, the database binds it to the exact candidate. No self-asserted PASS, no write without server clean readback.
- At contract_judge use the same method and the exact previous receipt plus Git content readback. Do not infer lifecycle acceptance, enablement or promotion. Reparador handles authorized promotion separately. The Creator has no promotion authority.
