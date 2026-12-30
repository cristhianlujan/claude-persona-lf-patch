# External currentness detector — exact checkout tree qualification

Scope: PUBLIC_SOURCE_SANDBOX_NON_EFFECT. Candidate only; no currentness observation or baseline APPLY invoked, no publication, no change to OIDC, gateway, database, scope policy or permissions.

## Origin and existing contract

The existing detector workflow already fetches an exact main checkout with history (actions/checkout, fetch-depth 0). A second, unauthenticated recursive Git Trees HTTP request then retries 403/429 four times, with 2+4+8 seconds of backoff. A 403 response alone does not establish whether the cause is primary quota, secondary throttling or another access constraint. This candidate removes that redundant request rather than adding retries, credentials, a cache or an authority.

Consumers of the tree snapshot use the observed commit in the legacy `sha` field, the truncation flag, and all blob path/type/OID tuples. The later baseline builder already validates checkout HEAD and rechecks exact blob identities. The new variant obtains the root tree via the same commit object; derives all recursive entries, including directories, symlink blobs and gitlinks without following them; and preserves `sha` as the exact commit binding while recording the distinct `root_tree_sha` as input evidence. The detector and existing digest algorithm are unchanged. A different serialization has a different input digest and must not masquerade as the historic REST response; the existing writer binds full report and inputs, and the detector revision is still pinned. No replay, snapshot overwrite, or consumer migration is authorized.

The snapshot command refuses invalid commit identifiers, checkout/commit mismatches, missing/incomplete tree traversal, invalid UTF-8 or entry types, malformed records and duplicate paths. NUL framing preserves valid whitespace/Unicode paths. It reads Git objects, not untracked or modified worktree files. Full-tree traversal is not limited to the existing scope prefixes or a fixed number of entries; it is O(number of tree entries), uses bounded-by-tree transient memory and the already-fetched Git object database. No additional durable state is needed.

## Qualification (deterministic before existing judge)

- Run the existing `test_detect_external_currentness_v1.py` test module: original five cases unchanged; six new tests across real temporary Git object trees and negative fixtures. Verify all path types, SHA equality, no worktree leakage, exact-head failure, missing root and nested tree object failures, Git replace ref cannot substitute the pinned commit, malformed records/non-UTF8/duplicates, and classifier equivalence with the historic REST-shaped input (different digest retained).
- Exercise the actual new CLI against the isolated synthetic tree. A 5,000-blob fixture provides a bounded-volume demonstration; report traversal coverage, measured duration and external HTTP call count, not a production speed promise.
- Run existing exact-head PASE and native PG17 source qualification with the same authenticated carrier. This is code-only and does not exercise database or gateway effects. Existing post-push workflow is not dispatched manually for the candidate. Its canonical effectful observation remains subject to owner-authorized publication and subsequent readback; no simulated run is attributed to production.
- Rollback restores the previous fetch step and detector source; none of the existing persisted observations or contracts changes. Comparable snapshots require equal actual input digests, which are never fabricated across transports.

No other control, workflow, credential, Router, database writer or scheduler is introduced.
