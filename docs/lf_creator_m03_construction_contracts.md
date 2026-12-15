# M03 — Creator construction contracts: discovery by interface and contract adaptation

Scope: PUBLIC_SOURCE_SANDBOX_NON_EFFECT, ZERO_COST_ONLY. Source candidate only: no database write, no Router, no profile execution, no activation. Supabase stays the authority for the active contracts; the files below are analysis and a candidate.

## Entry

M03 consumes, once, the program-bound exit of M02 (PR 5981, merged as aa603a9; issue 5687 comment 7743131831, receipt_sha256 a66fd87a0b6f32d78877f0488c460dbd7f20c9f7e7afb8ef88eea34012cd648f, stage_closed=true). It reuses the M02 mapping of obligation families to existing Creator steps.

## Acceptance (plan M03, literal)

- Each required output has owner, input, contract and evidence
- Discover compatible capabilities by interface
- No new shared authority or hardcoded provider selection

## Incumbent readback

Read-only readback of `public.v_lf_operation_steps_with_contracts` for CREACION_PERFIL_LF v0.2 on 2026-12-15: 40 active steps, 38 required, every step with an ACTIVE contract and a mini judge. Server-side sha256 of the ordered readback: 0f078bd0c95664bcccea2b9577e908886a4ab90fda9fd4a2218cc5548eabcf8e. Transcription: `sandbox/lf_contract_gate_test/profile_creator_development/creator_step_contracts_snapshot.v0_2.json`.

Findings, computed by `contract_method.assess_incumbent` (operation-neutral):

| Finding | Steps | Meaning |
|---|---|---|
| OWNER_NAMED_PROVIDER | 13 | The resolver names a provider or function directly (GPT_RUNTIME_WITH_SUPABASE_CONTEXT in 9 steps, GITHUB_API_LF_READER, run-github-write/readback-perfil-lf). Hardcoded provider selection. |
| OWNER_IS_JUDGE_REGISTRY | 18 | The "owner" is the judge binding table: it says who judges, not who produces the output. |
| INPUT_IS_OWN_EVIDENCE | 31 | The third declared input is the step's own result flag (e.g. intake → intake_minimo), so inputs do not chain from earlier steps. |
| EVIDENCE_SINGLE_FLAG | 31 | Evidence is one flag plus step_result and blocking_codes. |

The existing interface discovery (`private.lf_capability_interface_discovery_v1`) only offers two interfaces today, both from SANDBOX_CONSTRUCTION; none covers Creator owners. Its offers match an exact `contract_sha256`, so a changed provider contract is simply not offered: there is no adaptation path.

## Candidate contracts

`creator_construction_contracts.candidate.v1.json` (CANDIDATE_NOT_ACTIVATED) gives each of the 40 steps:

- **owner**: an interface need (11 needs, e.g. LF_NATIVE_REASONING_PRODUCER_V1, LF_REPOSITORY_CANDIDATE_WRITE_V1, LF_STEP_JUDGE_V1) with selection DISCOVER_BY_INTERFACE. No provider is named; GPT or Claude native is whichever compatible capability discovery returns.
- **input**: the request packet plus the outputs of named earlier steps (`from_steps`), so data flow is explicit.
- **contract**: the incumbent contract code, unchanged. No new authority, registry or contract family.
- **evidence**: the incumbent keys plus `owner_binding` (interface, discovered capability version, compatibility state) and `input_receipts`.
- **adaptation_policy**: LF_CONTRACT_ADAPTATION_V1.

`contract_method.validate_candidate` rejects a preselected provider, an owner that is not a declared need, an input from a later step, an unbound or circular input, missing owner evidence, a missing adaptation policy, step coverage gaps and unused needs.

## LF_CONTRACT_ADAPTATION_V1

A consumer binds by interface identity plus a compatibility assessment, not by an exact provider SHA or PR. When a provider (for example a model API) changes its contract:

1. `assess` returns COMPATIBLE, ADAPTATION_REQUIRED (missing or retyped fields) or INTERFACE_MISMATCH.
2. On ADAPTATION_REQUIRED the consumer reads the provider documentation, which must be source-bound (reference and sha256).
3. `adapt` applies documented field mappings and type conversions, re-assesses the adapted contract and records lineage: previous contract sha256, provider contract sha256, documentation reference and sha256, and each change.
4. Rejection (ADAPTATION_UNSUPPORTED) happens only when the documentation does not support the change: a field removed without documented replacement, an undocumented type change, documentation without a source binding, or an adapted contract that is still incompatible.

The module is generic and has no Creator-specific data. Registering the 11 interface needs and wiring adaptation into the discovery function are database changes for a later stage through the Merge Train.

## Ceiling

Self-evaluated in the active native session; no independent judgment. The dependency map (`from_steps`) is a proposal derived from step purposes and needs review in M05/M07. No claim that the Creator runtime consumes these contracts yet.
