# M02 — Creator normative reconciliation candidate

Scope: PUBLIC_SOURCE_SANDBOX_NON_EFFECT, ZERO_COST_ONLY. No Router, production, Profile Update, main merge or official activation. No historical PASS transferred. This is analytical evidence, not an operative normative catalog, effect grant or independent qualification.

## Authority and reference consumption

Entry: this M02 carrier consumes, once, the program-bound exit of M01 (PR 5980, merged head fa64bdb; issue 5687 comment 7742623180, receipt_sha256 b249c44c646baa39f9ef39261b5331c3d7f1e3f593b6454c1938b2e65f14a71f, stage_closed=true). Earlier M01/M02 runs (5966, 5968, 5971) are historical evidence only. Live readback at entry (2026-12-15, RO): 43 published current rules, LECTURA_PAQUETE/RELECTURA_PAQUETE bound to nucleo_consumo_paquete_v1/_releer_v1, SOURCE_AUTHORITY_RESOLUTION v3 and ZERO_COST_ONLY v3 current. M02 requirements: exact rule references and version, entity identity versus artifact type, reuse existing controls. [Prior read-only checkpoint](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5687#issuecomment-7724944798). Published construction standard: [lf_construction_standard_v1.md](lf_construction_standard_v1.md).

Supabase readback observed 43 currently published global rules in plataforma, not business lf_ops. The count is an observation, not a fixed requirement or proof of applicability. Rule version and hash come from plataforma.nucleo_regla_versiones. Examples observed: SOURCE_AUTHORITY_RESOLUTION v3, VERSIONED_CONTRACT_BOUNDARY v3, STAGE_APPROPRIATE_GENERIC_CONTRACT v3, NATIVE_EXECUTOR_PROVENANCE v3, ZERO_COST_ONLY v3. No rule content is copied. Canonical package and replay are LECTURA_PAQUETE and RELECTURA_PAQUETE in plataforma.nucleo_contratos, respectively nucleo_consumo_paquete_v1 and nucleo_consumo_paquete_releer_v1. Existing consumer private.lf_normative_consume_receipts_current_v1 binds occurrence, stage, exact receipt and historical references; private.lf_harness_normative_reference_readback_v1 reads pins. Direct consumer source and isolated regressions: sandbox/lf_contract_gate_test/nucleo_ci/normative_direct_consumption_pg17.sql. Use current operation revision, event contract and context to resolve applicability; missing, stale, foreign or undetermined package cannot grant an effect. The RO role has no EXECUTE on these functions; actual Creator-specific consumption remains unverified.

## Existing contract alignment (proposed, not activated)

| Obligation family | Existing Creator step | Required material |
|---|---|---|
| Source authority | contract_read | canonical source version, exact contract and package references |
| Entity identity | classification | resolved profile identity, not artifact type |
| Artifact destination | destination_validate | operation, requested artifact type, active destination/template |
| Scope and contract | canonical_design | exact design and allowed effects |
| Compatibility | compatibility | authority, contract, consumer and candidate identity evidence |
| Provenance | rule_trace | rule/source/step/evidence anchors |
| Required destinations | pre_destination_resolution_gate | all required destination roles and write plan |
| Effect boundary | pre_write_execution_binding_gate | bound packet, candidate and write plan; no inferred authority |

Read-only live destination registry: PROFILE uses SINGLE_FILE; PROFILE_PACK uses MULTI_FILE_PACK and TPL_PROFILE_PACK_STANDARD_DEFAULT. These are outputs, not entity identities. Creator source contract separates CANDIDATO, READ_ONLY, NO_HABILITADO and BLOQUEADO from later formalization. Existing manifest validator checks profile_pack_id, operation and the four state boundaries. Existing SKILL requires authority/contract/consumer tasks for compatibility. Reuse, do not replace those controls. Active lifecycle declarations observed: init_execution ADMIT/EXECUTION_REGISTERED and sandbox PRODUCE/STEP_EVIDENCE with explicit native same-context ceiling; no inference of undeclared events.

## Qualification plan and ceiling

Run existing generated manifest validator on nominal, wrong identity, wrong operation and unauthorized-state mutations using temporary synthetic candidate packs. Check that historical receipt references and package consumer remain separate from effect authority. Existing PG17 direct consumer tests cover wrong execution, event, missing node, historical effect and evidence receipt integrity; do not claim they are Creator-specific runtime evidence. Native M02 assessment must distinguish exact-source references, synthetic compatibility tests, real normative package consumption and independent judgment. An isolated local receipt is not parent closure. M02 cannot close if required applicability or compatibility evidence is missing. No new registry, dispatcher or rule. M03 consumes this mapping only after the applicable M02 receipt is verified.

## Observed pre-admission recovery (historical, PR 5968)

First receiver job failed with NATIVE_STEP_CONFIG_INVALID in prepare_steps before admit_operation: a criterion exceeded the existing 100-character limit. The terminal Actions run and job evidence are recorded in the PR conversation. Shortened all six criteria without changing the obligations; lengths 90, 83, 50, 78, 79, 90. Existing D07 native_setup_failure_before_admission proves this failure using exact historical source and traceback; no attempt or receipt inferred from absence. Local exact-source compatibility regression: 4 unittest methods / 8 cases (1 positive, 7 negative) passed. No production or normative applicability claim.
