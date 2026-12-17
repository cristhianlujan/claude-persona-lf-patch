# M04 — Preserve verified donor knowledge and exact artifacts

Scope: PUBLIC_SOURCE_SANDBOX_NON_EFFECT, ZERO_COST_ONLY. Source candidate only: no database write, no Router, no profile execution, no activation.

## Entry

M04 consumes, once, the program-bound exit of M03 (PR 5985, merged as 12d997f; issue 5687 comment 7749884233 from head 17ad12a, receipt_sha256 9a1e2db0760fda51ade89ca07302564a1ed8f9eb0225de7a636402bca0c5e3f1, stage_closed=true). The Train-synced head 83ec2dc did not publish another exit: the receiver reported NATIVE_PG17_SUPERSEDED_BY_MERGE.

## Acceptance (plan M04, literal)

- Every relevant item has an evidenced disposition
- Preserve provenance, destination and material binding
- Retain historical evidence without transferring judgments

## Donor sources

- Donor candidate: PR 5781 (branch codex/lf-creator-knowledge-preservation-v1, head 962c632), GPT's earlier M04/M05 preservation work in the phase-4 producer. CI on its head: 28 success, 0 failures.
- Frozen donor universe fbc65f4: 11 profile pack trees (303 files). All 11 tree identities are unchanged on main.
- SRCR v0.6 additional sources: closure proof V2, dynamic method catalog, and a historical pre-quality receipt.

## Preservation inventory

`sandbox/lf_contract_gate_test/profile_creator_development/creator_preservation_inventory.v1.json` lists 22 elements, bound by `inventory_sha256`. Each element has a source anchor (exact Git object at an exact commit), one disposition with reason and evidence, a destination bound to steps of the M03 candidate contracts, and `judgment_transferred: false`.

| Disposition | Count | What it means |
|---|---:|---|
| PRESERVED | 13 | 11 donor packs as exact-tree source references and 2 SRCR method sources, each bound to Creator steps |
| PRESERVED_EXACT_ARTIFACT | 3 | The PR 5781 blobs carried byte-for-byte into this source: donor inventory, successor contract declaration, SKILL.md preservation guidance |
| PRESERVED_REPAIRED | 2 | The phase-4 preservation verifier and its tests: carried from PR 5781 and repaired for review blocker B02 (VERIFIED knowledge cannot be parked as HISTORICAL_ONLY without a substitute or justified inapplicability); the donor blob stays as source anchor, the repair records defect, review and test |
| SUPERSEDED | 1 | The donor changeset manifest, replaced by this stage's manifest (one manifest per PR) |
| HISTORICAL_ONLY | 1 | SRCR v0.6 pre-quality receipt: its methods are retested; its PASS is not imported |
| OPEN | 2 | Full semantic extraction of the 258 core pack files (owner M05); activation of the successor contract declaration (owner M07, separate governed operation) |

`preservation_inventory.validate` (operation-neutral) rejects transferred judgments (verdict/pass/score fields), a source anchor that does not resolve to the recorded object, a destination outside the candidate steps, an artifact whose HEAD blob differs from the donor blob, a repair that is not materialized or not evidenced, any donor source of the independently derived universe that no element anchors (exact object or its direct directory; a broad root does not count), HISTORICAL_ONLY on anything but a historical receipt or superseded transport, OPEN without an owner stage, an unevidenced disposition, and an inventory whose digest does not match.

The donor universe is not taken from the inventory: it is derived from the links of the donor inventory document and the donor change set (20 sources). Removing an element and recomputing the digest therefore fails with UNIVERSE_SOURCE_UNCOVERED (review blocker B01).

## Semantic review handoff

Structural PASS is not semantic approval. M05 must derive judge criteria from applicable authority and decide whether each PRESERVED knowledge item is actually applied by the Creator method. The phase-4 verifier carried here gives the structural receipt (authority NONE) that M05 judges consume.

## Findings

- The donor inventory links its historical pre-quality receipt to commit cb45502, which is not reachable from any branch fetched by default; it resolves only by fetching that exact commit (blob dc3e84e).
- On main, `skills/profile_creator/validators` has one failing test (test_s26_schema_authority_derivation_v1, ui_architect expects UPDATE_REQUIRED), independent of this change; no workflow runs that suite.

- The two native PASS verdicts on head 07dc5cb did not catch B01/B02; the review did. Coverage checked only against the presented inventory is a recurring pattern to avoid.
- Editing the PR's native operation config between pushes changes the mandate; the next run then rejects the earlier run's archive (ARTIFACT_CARRIER_SCOPE_UNATTESTED). That fail-closed is correct (the repair budget cannot be reset by editing criteria), but the chained form of that rejection ("raise ... from exc") was not recognized as a pre-admission failure, so a single such run blocked every later run of the PR. The runner now recognizes it from the final traceback only; admission markers still disqualify it (test_chained_archive_rejection_is_pre_admission).

## Ceiling

Self-evaluated in the active native session; donor tests 11/11 and M04 tests run locally. Preserving a source reference does not prove the knowledge is applied.
