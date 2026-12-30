# ZERO_COST_ONLY — successor proposal, sandbox only

Base de26c9e6d9631829f83ab3c5ab26ab41e20b32f6. Existing published ZERO_COST_ONLY@4 (60a9540838c555b9b3cbf6ef8489712ae619bfd3918879259ea1998619b744e6) remains UNBOUND. No v5 is published, no change to rule body, Router, component activation, ACL, CI/workflow or existing operation. Historical #6026 R49935336538 produced ALLOW_WITH_UNDETERMINED / NUCLEO_EVAL_HECHO_SIN_VALOR for the attestation fact under @3.

## Candidate contract and migration boundary

The existing PIP interface LF_EXECUTION_FACTS_V1 retains input execution_id/stage, schema, original resolved fields and unknown=null. The candidate successor calls the current minor producer, adding only five missing runtime facts. openai_api_live remains supplied by the predecessor; contradictory source data is rejected rather than overriding it. Under a future compatible activation, qualify the source revision with the existing FACT_PRODUCER registry/qualification/activation route; do not activate this SQL file. The exact operation revision must pin the future admission contract material. The candidate requires a unique declared pre-invocation step/stage/action/output and a mode-specific requirement disposition; no runtime profile is invoked by this test.

Proposed metadata under allowed.zero_cost_runtime_v1:
- schema_version: LF_ZERO_COST_RUNTIME_ADMISSION_CANDIDATE_V1
- pre_invocation: exact lifecycle_stage, step_id, harness_action (ADMIT or ENTER), output_code
- modes: exact GPT_NATIVE or CLAUDE_NATIVE entries, each with attestation_requirement REQUIRED/NOT_REQUIRED and requirement_authority_ref to the competent decision.
- REQUIRED: the existing verified source readback contains six facts, including actual availability of a required verifier, true/false. Missing, null, non-boolean, mismatched or unverified evidence is unknown.
- NOT_REQUIRED: explicit contract disposition plus verified five-fact source tuple; the attestation fact is then true *because the contract states no verifier requirement*, not because a provider or reviewer was attested. Absence of a mode clause is not absence of requirement.
- Unknown: no safe tuple; do not invoke runtime subject to the rule. Do not infer NOT_DUE for sandbox or business services. No runtime provider is instantiated.
- Existing admission writer must provide its exact own receipt, not caller material; admission asserts mode compatibility only. A separately accredited pre-invocation observation producer must provide the five/six facts through the existing D03 VERIFIED_LEDGER_READBACK path and declared source writer. An existing SUPABASE resolver proves row bytes and binding, not an external provider identity; producer qualification remains necessary.
- Explicit proposal only: the owner/competent normative authority must settle which verifier is required by each actual runtime mode and operation, then a successor normative version may bind the six facts as one group with exact moments and resolver refs. Future no-effect/non-runtime NOT_DUE moments require their own proven declaration. Published @4 and pinned @3/@4 stay unchanged pending approval, qualification and readback. No policy activation or registration attempted.

## Validation

Existing D03 generic lifecycle PG17 job includes the new tests in its rolled-back transaction (same SQL source reader and ledger writer used by prior D03 tests). All source data are synthetic; no official facts/receipt, provider request or effect authority. Test three cases: explicit NOT_REQUIRED with five observations; REQUIRED with available=true; REQUIRED with unavailable=false. Test no source, undeclared mode, stage mismatch, unverified ledger, compatibility of prior fields and canonical rule-condition semantics. Missing input remains null; a required false must violate the original six-fact condition. The fixture's old Núcleo evaluator is reused only to test the @4 condition, not claimed as current @4 normative binding. Existing D03/PASE and native judge evidence must be consulted on exact candidate HEAD. Production applicability remains INTEGRATION_BINDING_PENDING; no substitute for real admission/qualification.
