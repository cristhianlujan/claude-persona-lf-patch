"""Bound the existing proof annotation without losing gate evidence.

The full trusted proof remains in the job summary; only non-adjudicated
diagnostic text may be projected. The server still receives every structural,
scope, identity, blocking and regression field, including the original digest.
"""
import copy
import hashlib
import json

MAX_BYTES = 4000


def _json(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


def _digest(value):
    return hashlib.sha256(_json(value).encode("utf-8")).hexdigest()


def project(proof, mode, slug, base, candidate):
    envelope = {"schema": "LF_PROFILE_EVOLUTION_PROOF_ANNOTATION_V1", "mode": mode,
                "profile_slug": slug, "base_sha": base, "candidate_sha": candidate,
                "proof": copy.deepcopy(proof)}
    full = _json(envelope)
    def fits(line):
        return len(line.encode("utf-8")) <= MAX_BYTES
    line = full
    if fits(line):
        return line, full
    op = envelope["proof"].get("operational")
    if isinstance(op, dict):
        if "functional_problem_comparison" in op:
            report = op["functional_problem_comparison"]
            op["functional_problem_comparison"] = {
                "schema": "LF_PROFILE_PROBLEM_SIDE_BY_SIDE_REPORT_V1",
                "omitted_from_annotation": True,
                "full_report_sha256": _digest(report),
                "full_report_location": "job summary"}
            line = _json(envelope)
        if not fits(line) and isinstance(op.get("semantic_pending"), list):
            pending = op["semantic_pending"]
            # Preserve cardinality for existing consumers, not a semantic verdict.
            # The precise obligations remain in the full proof, not in these pointers.
            op["semantic_pending"] = [f"job-summary:semantic_pending:{i}"
                                      for i in range(len(pending))]
            op["semantic_pending_projection"] = {
                "omitted_from_annotation": True,
                "full_report_location": "job summary",
                "full_list_sha256": _digest(pending),
                "count": len(pending)}
            line = _json(envelope)
    return (line if fits(line) else None), full
