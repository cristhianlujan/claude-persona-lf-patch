# SANDBOX_CONSTRUCTION 1.0.0

This source candidate builds a revision-bound evidence readback in an isolated sandbox. The candidate uses the observed graph, artifact and positive/negative evidence pattern from #5573 at `80678a4c1e34a00e5f6b009f3dfdf250ea8e63b7`. Its consumer is the unchanged Evidence Lineage Reviewer pack, with `SANDBOX_ONLY` confined to the downstream executor. The reviewer reads the artifact.

The governed envelope is `LF_CAPABILITY_EXECUTION_REQUEST_V1` plus `LF_CAPABILITY_EXECUTION_RECEIPT_V1`. Use the existing `fn_lf_orchestrator_dispatch_receipt_v1` issuer and `fn_lf_capability_bind_from_orchestrator_v1` entry guard. The Evidence Ledger remains the authority for durable evidence, with the physical runner supplied by the governed carrier. The contract tests run on exact-head bytes and exercise accepted and crossed receipt bindings in isolation.

The adoption package stays `CANDIDATE_ONLY`. The manifest needs an authorized carrier and release decision before the orchestrator may dispatch it in production. The generic independent-review envelope accepts a capability as its subject. The current LF qualification writer accepts the registered subject types in `lf_qualification_receipts_subject_type_check`. The candidate retains `QUALITY_PENDING` until the authorized qualification lane accepts its exact revision.
