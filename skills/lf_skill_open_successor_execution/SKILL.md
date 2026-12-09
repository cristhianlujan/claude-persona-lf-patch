# LF Skill — open successor execution

Skill code: LF_SKILL_OPEN_SUCCESSOR_EXECUTION
Version: v0.1
Effect: WRITE_GOVERNED
Operation: CREACION_PERFIL_LF
Business: LF
Consumer: PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF / PROGRAMACION

## Purpose and activation
Open the next pre-write execution of an existing profile creation when its candidate or qualified revision needs rebinding. Only an active Router-admitted Reparador may invoke it. It is not initial profile creation, a profile update, a profile activation, or a runtime/promotion route. The owner requirement is issue #5530; no pilot-specific identity is embedded.

## Inputs and authority
Read contracts/main_contract.md and schemas/input.schema.json. The input is exactly predecessor_execution_id, candidate {branch, commit_sha, tree}, and reason. The target, original profile request, lifecycle decision and successor identity are derived by the server from the predecessor. Never accept a client-provided new execution ID, target, authority, trusted receipt or operation revision.

## Procedure
1. Invoke through the existing LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1 labeled issue / OIDC transport, after validating the Router-admitted parent, LF business, PROGRAMACION channel, active write authority and enabled skill association.
2. The Edge strips caller-supplied _trusted and reads the exact predecessor and GitHub refs. Verify complete main and candidate tree paths, exact branch head, commit, target subtree and unchanged refs. A pre-existing main baseline directory is not a published asset; accept only the predecessor-bound baseline or an already attested absence, never an unrelated tree.
3. The existing skill invoker records the exact input and calls the governed successor opener. Derive the numeric successor on the server; lock the predecessor/target and reject competing reservations, existing write steps, invalid lifecycle authority, stale or mismatched proof, or any authorized effect beyond pre-write.
4. Re-derive the canonical PROFILE_CREATE route, invoke the existing profile creation begin operation, pin the qualified current revision, and bind the new candidate in documentary_preflight and creator_continuity_binding. Preserve the predecessor's original request digest and lifecycle decision. Do not copy its approvals or policy snapshot. In the same transaction mark the predecessor SUPERSEDED and emit ARTIFACT_RECONCILED with its unchanged ledger hash.
5. Read back the exact successor and invocation. The successful opening is an intermediate effect: return SUCCESSOR_OPENED_REPLAY_REQUIRED, with no claim that the profile has completed. Reuse scripts/lf_profile_creator_replay.py to rebuild and submit steps 10–170 for this successor, with the actual candidate commit/tree and successor manifest. Never replay onto the predecessor or transfer approvals.
6. Verify the canonical successor ledger through execution_order 170, pinned qualified revision, matching candidate and predecessor hash, and exact reconciliation event. The requested terminal effect is SUCCESSOR_OPENED_REPLAY_VERIFIED. Return the receipt to the Reparador. Leave the profile IN_PROGRESS; no promotion, runtime, production, GitHub profile write, or subsequent operation steps are authorized.

## Output modes
SUCCESSOR_OPENED_REPLAY_REQUIRED; SUCCESSOR_OPENED_REPLAY_VERIFIED; IDEMPOTENT_READBACK; BLOCKED_PREDECESSOR_SCOPE; BLOCKED_CANDIDATE_OR_ROUTE; BLOCKED_IDENTITY_OR_CONFLICT; BLOCKED_ATOMIC_POSTCONDITION. The actual invoker and opener error codes are preserved in the blocked output. Missing receipts mean not verified.

## Evaluation
Use validators/validate_pack.py and evals/evaluate.py for the documentary contract and input fixtures. Functional acceptance additionally requires isolated PostgreSQL 17 and Edge tests of the exact implementation, existing suite regression, qualified registration, actual invocation and replay readback. A planned test or a green unrelated workflow is not acceptance.
