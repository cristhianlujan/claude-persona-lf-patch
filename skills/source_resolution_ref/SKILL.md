---
name: source_resolution_ref
description: Resolve official source references in the exact admitted execution context without granting authority to use them.
version: 0.3.0
status: CANDIDATO
---

# SOURCE_RESOLUTION_REF

## Contract
Purpose: read one official declared source per business using the same provider and its exact pinned policy. Activate only when the existing selecting parent admits the source contract, request and expected version IDs in its execution manifest. Boundary: no source override, cross-business access, effect, asset-byte attestation, rule publication, medium approval or generation. The existing R06/R09 invocation route owns selection and receipts; the handler is not a public entry point.

Input: execution_id and request (business, project, source_ref, channel, audience, as_of, medium, purpose, target, operation_code). The admitted execution manifest must bind source_resolution_context (request, source_contract, version_ids, SALY item_id). This is a candidate binding shape for the existing producer, NOT an authority claimed to exist today. The handler rejects absent, foreign or mismatched binding; producer D03/G05 must supply the exact admitted reference. No new table or caller grant.

Output: COMPLETED read with resolved rows, medium_selection, medium_error, manifest_sha256, source_contract, false effect_authority and generation_authorized; BLOCKED for context/pin mismatch or version-set drift. SALY uses saly.resolve_identity and the existing creative_item_context_medium_v3. LF uses that same identity provider and returns SIN_CLASIFICAR for read rows because no LF medium-use authority is admitted; no implied permission even for GLOBAL/ALL. Resolve source data, not creative selection or image bytes.

## Reuse and succession (step 110)
The existing SALY_VISUAL_CONTEXT_INVENTORY handler is bound to active UI Architect, SALY, PRODUCTO and APP_SCREEN/APP_MOCKUP. It reads saly.v_identity_current plus saly.brand_assets, returns SOURCE_INVENTORY_ONLY and diagnostics about visual.standard_activations, and always refuses generation. Its active selector is SEMANTIC_OPTIONAL, selection_business=SALY. It does not resolve channel/audience/as_of or preserve per-context exact resolver version IDs, does not support LF or P5. Broadening that handler directly would change the existing output contract, scope and pinned historical behavior.

Keep its inventory and standard-diagnostic contract for historical and currently admitted consumers. Following approval and parity, adapt its identity/asset projection to consume SOURCE_RESOLUTION_REF / existing official catalog references (no second independent identity reader); it may retain the standard diagnostic only. If no consumer needs the distinct output after parity, retire the subscription by the existing governed route. No simultaneous equivalent reader for new consumers after cutover. Preserve old receipts and rollback to prior subscription if parity fails. This candidate does not alter the live inventory or claim the asset catalog is admitted.

## Qualification
Historical #8490 PG17 loaded handler.sql inside the existing test savepoint; P5/Home traverse existing R06/R09 and replay prior receipts; LF test exercises the same manifest-bound handler, 109 synthetic shape rows matching RO counts, no use grant, crossed contract/project rejected. No real LF invocation or authority claimed. The official resolver and medium policy unchanged; P5 requests 11 contextual elements, not all 57 (11 of 11 authorized REDES_SOCIALES by #8503 (versions 7, 8, 67, 68, 71, 74, 75, 76, 77, 78, 86); the other 46 rows have no social-medium authority); Home requests 52, WEB not admitted. The owner authorized these 11 only for PROTOTIPO_APP and REDES_SOCIALES; no WEB, IMPRESION, PAPEL, module accents, LF or generation authority. P5 gas needs logo.primary.transparent only; external catalog bindings remain candidate. No publication of this candidate; the owner authorized registration with selector disabled.

## Delivery
Use the existing birth recipe, formalization and contract v0.8. Write plan and migration are candidates for registration with selector enabled=false. The migration is not applied until the Train and explicit review. A05/A08/A10 remain pending; actual per-business invocation requires owner authorization, exact source catalog readback and competent existing route. See docs/harness/consumo/source_resolution_ref.md.
