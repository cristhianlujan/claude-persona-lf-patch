# Early deterministic dimension gate: sandbox qualification

Observed generic failure shape: admitted dimensions may be omitted from a deliverable that passes step 50, then rejected at 70 after the candidate is pinned. A retry of the same 70 evidence cannot correct the omitted fields. Do not overwrite a clean step or bypass the judge.

Existing trust validation v2 calls the published resolver at step 70 behind the Núcleo DELIVERABLE_NOT_DUE condition. Candidate reuses the same resolver and condition at 50 before pinning and preserves 70. No new dimension registry, schema, profile, skill, workflow or judge. Exact published migrations are reconstructed by the existing PG17 projection; all fixture content synthetic.

The prior candidate revision 4747be84dc8acd03bddd42b3333909e161fea7a7 passed PASE run 52215127731 and PROFILE_DIMENSIONS_STEP70_PG17 PASS rollback=true. This revision adds this qualification note and manifest path only; require fresh exact-head PASE. The test reproduces the defect and covers two omissions, a partial answer, valid NO_APLICA, valid FALTA, invalid answer shape, legitimate non-delivery, NEEDS_ADJUSTMENT without answers, unchanged stored candidate, retained step70 check, and no admitted dimensions.

Boundary: isolated trust and clean-judge verifier projection are not an operational D06/D07 receipt. A historical run with already clean 50/60 and 70 rejected before the recorder requires authorized evidence succession and exact readback, not a restart or bypass. This PR does not implement that recovery. No production deployment, migration, business publication or Router modification.

Native carrier criteria constrained to its existing 100-character contract; no evaluation criteria removed.
