# D11 L02 acquisition and bounded L05 interface — sandbox candidate

Status: SANDBOX_CANDIDATE / NOT RECORDER_ACCEPTED / NO EFFECT. Source revision f7274065e7e3f9a644ec36c1a9537ed9f1aeda8a. No runtime or published schema changed. No independent judgment asserted.

## Flow
Signal → typed envelope → existing discovery/currentness/evidence authority → separate observations and assertions → applicability/novelty/uncertainty decision → reuse/enrich/new/defer → receiver and next gate. The schema describes references, not authenticated receipts. Missing input must be retrieved from admitted sources; unresolved material uncertainty remains explicit. Success is not causal proof; failures are learning signals, not repair orders. Research and feedback retain conflicting evidence and scope. Known-knowledge requests may return an existing reference and explanation without a new Card. No new writer or Router in construction.

| Signal | Required payload | Decision focus |
|---|---|---|
| SUCCESS | outcome ref, expected outcome | conditions, alternatives, transfer |
| FAILURE | failure ref, expected outcome | verified cause vs observation; D07 owns repair |
| RESEARCH | source ref, research question | currentness, competing claims, scope |
| FEEDBACK | application ref, observed outcome | counterexample, usefulness, scope |
| KNOWLEDGE_REQUEST | question, intended use | applicable existing knowledge, no duplication |

Reuse existing CAPABILITY_SELECTOR, TARGETED_EVIDENCE_ACQUISITION, CURRENTNESS_AUTHORITY, EVIDENCE_LEDGER, EVIDENCE_RESOLVER_REGISTRY, version compatibility and consumer admission. Presence of a reference is not proof of admission or semantic correctness. Schema validation cannot enforce reference resolution, authority, authenticity, semantic equivalence or applicability. Verify evidence IDs and currentness, claim evidence ceiling and permission non-transfer via existing authorities before operational use. Do not treat stale or conflicting sources as verified. No direct official EKB write or promotion.

## L05 incumbent mapping (design only)
Current output.schema.json requires status, learning_candidate_id, classification, source_authority, evidence_map, proposed_next_action, handoff_target, blocking_codes, next_gate. Preserve all required fields with actual canonical identities when generating a legacy envelope. Do not invent candidate IDs, next gates, or authorities. Evidence_map must be projected from verified source references; L02 claim-level provenance stays in a companion candidate payload when supported. A source receipt is not a semantic or behavioral PASS.

| L02 disposition | Legacy boundary | Consumer |
|---|---|---|
| REUSE | No dedicated legacy known-answer status; return via proposed L02 interface to caller, do not generate a Card or fabricate legacy ID. Compatibility adapter needed before operational integration. | Calling worker; retains domain decision |
| ENRICH | Existing identity required. Use existing governed candidate/handoff only after materialization and applicable authorization; no direct mutation. | Existing writer/receiver after gate |
| NEW_CANDIDATE | LEARNING_CARD_CANDIDATE_CREATED only when an actual Card artifact exists and artifact_id equals learning_candidate_id; otherwise route to existing applicable gate. | Exact registered receiver |
| DEFER | Existing returned/blocked state only with actual required fields, real blocker and applicable gate; no fabricated candidate. | Orchestrator or worker according to actual dependency |

Quality Pack deterministic intake requires machine-readable context, evidence, material artifact and matching identity. A known-answer result is not automatically a Quality Pack artifact. Intake READY would mean SEMANTIC_QUALITY_REVIEW still not executed; no semantic or full handoff PASS inferred. Operational ACT-0046 still uses its incumbent governed route; isolated construction does not invoke Router.

## Gaps and verification
Existing native_evaluation_consumer.prepare_learning is negative-finding oriented, not a five-family operational entry. The newer generic D07 incident recovery emits learning preparation, not a five-family Learning Engine receiver. L02 proposes shape only; genuine integration needs producer/consumer registration, evidence resolution, compatible known-query route, actual receiver run and independent cases. The attached synthetic structural fixtures were checked locally with Draft 2020-12; no real engine invocation, semantic judgment or receiver execution is claimed. Rebuild threshold remains unchanged; the carrier SQL failure is not a verified structural cognitive defect.
