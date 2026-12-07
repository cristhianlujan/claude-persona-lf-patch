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

## Native continuation loop — one request, one governed execution (candidate)

The native agent owning the Creator call must continue within the same authorized task. A successful batch is not a completed creation. Do not return a progress-only response or request another owner approval solely because a batch has ended.

1. Resolve the existing parent/child execution IDs and current operation contract through the governed source. Read the exact child step ledger and recover the evidence for the first outstanding step. Never open a replacement execution to avoid a failed gate.
2. Produce the evidence for the next executable step using the applicable Creator capability and the authoritative inputs. Submit the exact next step or bounded batch through the existing authenticated `LF_PROFILE_NATIVE_SKILL_STEP_BATCH_REQUEST_V1` route. Preserve execution identity, input and evidence references.
3. Read the result of that invocation and its `profile-native-continuation.json` artifact. Accept a cursor only when its parent/child IDs match the invocation, its operation is `CREACION_SKILL_LF`, and the canonical ledger confirms the recorded verdict. Do not trust a workflow conclusion alone.
4. For `CONTINUATION_REQUIRED_NOT_COMPLETE`, continue with the next ledger step in the same task. For `RETURN_TO_WORKER_FOR_SELF_REPAIR`, read the actual judge findings, correct only the identified evidence, and re-submit the affected step through the same governed route. Do not invent evidence, rewrite a clean historical step, or bypass a required predecessor. On repeated identical failure or conflicting evidence, stop with the exact blocker and recovery action rather than retry indefinitely.
5. For an interruption, recover the same execution from Supabase; a lost or stale local checkpoint does not authorize a replay or new execution. Reconcile the ledger before issuing any further request.
6. The cursor `github_write_SEPARATE_GOVERNED_GATE` means invoke only the existing separately authorized write/qualification/registration route. It grants no write or promotion authority. If a capability or reserved authorization is missing, report that exact blocker. Resume when the canonical receipt is available.
7. Return the child result to the Reparador only after the server verifies integral closure, including A05/A08/A10. Do not infer completion from candidate publication, a passed documentary review or a green CI run. Report the exact verified terminal status and evidence references.

The workflow transport records and validates evidence; it does not itself perform native LLM reasoning. The native agent is responsible for consuming the checkpoint and continuing. This procedure is a candidate until exercised with a real uninterrupted native execution; a mock or fixture cannot establish unattended operation.
