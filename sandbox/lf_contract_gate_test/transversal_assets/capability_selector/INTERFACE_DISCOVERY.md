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

## Discovery from a typed need

Send the following object as `component_readback.modular_context.interface`
through the existing native readback transport. It is an alternative to the
exact `interface_code` and `contract_sha256` object.

```json
{
  "need": {
    "purpose_code": "ASSESS_REQUIREMENTS",
    "material_type": "CRITERIA",
    "compatibility": {
      "schema_code": "LF_EVALUATION_CRITERIA_MATERIAL_V1",
      "schema_sha256": "2bc60418f84c93e151cefd510d237abf361f6583a93ab6a1199fdac85ca5e6cb",
      "payload_member": "criteria"
    }
  }
}
```

A published manifest declares an exact interface and its operation scopes in
`compatibility.provided_interfaces`. For need discovery, add one entry per
exact `interface_code` and `contract_sha256` to
`compatibility.interface_discovery`. Each entry has `purpose_codes` (1–16
uppercase codes), `material_type`, `compatibility` (the exact object above),
and `material_key` (a lower snake case key under `contract`). The target
record is covered by the manifest hash and revision qualification. It uses
`LF_CAPABILITY_INTERFACE_MATERIAL_V1`, carries the exact interface pair,
`payload` (object or array), `payload_member` (`payload` by default or
`criteria` for an array of 1–64 criteria), `source` with `ref`,
`git_blob_sha` and `source_sha256`, plus `material_digest_basis`,
`material_sha256` and `material_jsonb_sha256`. The existing criteria record
format is also accepted with `payload_member: "criteria"` in compatibility.
The two digests cover the content, using sorted compact UTF-8 JSON and
PostgreSQL JSONB respectively.

Readback derives the operation scope and exact eligible revision from the
authenticated execution. It matches all three need fields literally and
returns `requirements[]` containing the exact signatures, with per-record
`matched_requirement`. The adapter sends each signature to the existing
selector and returns `candidates[]`, `material[]` and `historical_refs[]`.
A material row carries the exact `offer`, source, digests, compatibility,
type, and the named content member. There is no ordering by semantic
preference. Missing compatible evidence, mismatched continuity, invalid
material or the existing 20-offer limit return `UNDETERMINED`. A retired pin
can be referenced historically. Exact reads of older manifests retain their
original contract. A pin does not fall forward to a current revision.

The consumer chooses the typed need from its authorized context and uses
these outputs in its own plan and recovery. This read grants no effect
authority. Adding a compatible provider takes a qualified manifest with the
same compatibility declaration. It does not require a selector or transport
change.
