# M1 — Candidate interface discovery (#5687)

An adapter to the existing CAPABILITY_SELECTOR, not a second selector. The provider is unchanged.
A consumer declares the required interface code and exact contract SHA; the versioned provider manifest declares compatible signatures and explicit consumer scopes under proposed `compatibility.provided_interfaces`. Compatibility is explicit, not inferred from semantic version or owner_scope. Existing manifests without this optional metadata remain readable; discovery is undetermined for them. A future producer can provide a new compatible signature without changing consumers.

Authoritative records must be assembled server-side from the existing capability registry, version registry, CURRENT pointer or execution-specific PINNED binding, and LF_COMPONENT_READBACK_V1. The adapter does not authenticate caller-supplied records or calculate the canonical database manifest digest. Do not expose it as an authorization boundary. Transport must bind the readback and scope to the authenticated execution. Discovery is not admission; use the existing compatibility/binding/entry guard and effect owner before invoking; dependencies and qualification must be evaluated there. MULTI is not authorization to invoke every match. No fallback to an incompatible provider.

## Candidate contract coordination
- Operation lifecycle metadata belongs inside the versioned operation/step contract. Stage and event identities are explicit, with required inputs and produced outputs resolved in the current stage only. No fixed sequence across all operations. New metadata must not silently alter the SHA of existing historical operation revisions (current SHA includes to_jsonb of active steps).
- Claude owns transition/admission and pin-on-produce, so this PR does not change them.
- Sandbox owns effect contract, scope, activation and operational carrier. Its current RELEASED isolated revision has no CURRENT pointer; do not activate through discovery.
- Núcleo owns normative applicability and package identity; pass only source instance, node, version references and digest. No normative projection or new registry.
- Existing CAPABILITY_VERSION_COMPATIBILITY currently exposes a PROGRAMACION_CONTRACT source resolver; no claim of universal compatibility. Reuse the capability registry and existing bind guard rather than a replacement writer.

## Validation
Run `python sandbox/lf_contract_gate_test/transversal_assets/capability_selector/test_interface_catalog_v1.py` in the repository. Synthetic fixture only. M1 still needs source-adapter integration in the existing authenticated transport, contract agreement and qualified publication. No DB migration, activation, production effect or paid API in this candidate.

## Shared interface agreement (#5687)
`consumer_scope` is `OPERATION/<operation_code>` derived server-side from the authenticated execution, never accepted as authorization from an LLM or caller. The source adapter in #5691 must provide the exact manifest, revision and attested readback record, not a second selector or separate catalog. RETIRED revisions may only appear as historical references in PINNED mode with exact historical evidence; they never appear in selection candidates. The existing live readback filters RETIRED, so this fixture path remains unverified end to end until the canonical reader provides that evidence. The Sandbox effect interface is owned by #5680; no hardcoded provider or interface in the consumer.

## Evaluation criteria material

Request `EVALUATION_CRITERIA_MATERIAL_V1` through the same discovery envelope using
the SHA-256 of the PostgreSQL JSONB serialization of
`lf_evaluation_criteria_material_v1.schema.json`. The first published scope is
`OPERATION/CREACION_PERFIL_LF`.

The exact qualified manifest anchors the source and the projected criterion
locators. The client returns `material` rows with the exact `offer`, `criteria`
and `material_sha256` expected by the existing consumer. A required-evidence
locator identifies a requirement in the immutable source. It is separate from
the evidence that satisfies it. The Python-compatible compact JSON digest and
the PostgreSQL JSONB digest are separate. Neither grants execution authority.
