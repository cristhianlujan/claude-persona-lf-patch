# SC-17 — Capability discovery and reuse (candidate)
Issue #5126. This is an isolated, non-operative implementation of the structural evidence contract. The validator requires the server-produced discovery snapshot, searches across the seven authorized source families, every hit resolved to a blob/readback, a decision for every capability and hit, and consistent reuse/adapt/new decisions. The same native model's judge must review semantic coverage, including terms, synonyms and partial matches. A structural pass does NOT prove semantic search completeness, authorize writing, or establish that a candidate is operational.

## Remaining activation requirements
- Existing authorized Edge/GitHub carrier must produce and authenticate a snapshot (including authoritative coverage, search result completeness, provenance and LF/SALY scope); never accept a worker-supplied snapshot as trusted. No new host or LLM. Resolve DB/catalog sources with equivalent immutable readback identities, not fake Git blobs. The current prototype's Git-blob-only identity must be extended before DB/catalog integration.
- Bind the snapshot, assessment, native judge review and exact candidate revision across orders 60/90/110/120/150/320/360; require the validated persisted evidence at pre-write, and reject drift or omission at judge/close. Preserve historical records and use governed revalidation for the existing pilot.
- Verified live preimage: lf_creation_factory_trust_validation_v1 MD5 8811f9620760110936fd41c7b620de59; CREACION_SKILL_LF revision 87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72 qualified true. Scoped integration only, exact preimage, PG17 replay and own qualification renewal through Train; no change to CARD/profile creators. No promotion with this PR.
- EKB draft below is a proposal for governed migration only; not an insertion or resolved error. Confirm schema and existing code before applying.

## Evidence
Historical research_pack had nine sources and omitted P0. See #5126 and #5124 comment 7460735248. Tests run in native JS isolate: 12/12 structural cases and historical payload rejection; not a full operational replay.
