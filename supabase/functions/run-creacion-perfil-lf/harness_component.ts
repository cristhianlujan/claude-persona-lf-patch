/**
 * Adaptive Harness client of the LF component readback (LF_COMPONENT_READBACK_V1, contract shared with LF). LF owns
 * the identities, revisions, effective judge fingerprint and dependencies; this client never recomputes them and keeps
 * every value as it arrives. It only derives what the harness needs to plan: whether the execution's revision can
 * back reuse (PRESENT only; ABSENT and UNDETERMINED are UNVERIFIABLE_REVISION), where to resume (a checkpoint without a
 * payload reference resumes from the ledger cursor; no state is invented), and which facts stay UNDETERMINED.
 */
export const CONSUMPTION_SCHEMA = "LF_HARNESS_COMPONENT_CONSUMPTION_V1";

type J = Record<string, any>;
const obj = (v: unknown): J | null => v && typeof v === "object" && !Array.isArray(v) ? v as J : null;

function undeterminedPaths(value: unknown, path: string, out: Array<{ path: string; reason: string | null }>): void {
  const o = obj(value);
  if (o) {
    if (o.state === "UNDETERMINED") out.push({ path, reason: typeof o.reason === "string" ? o.reason : null });
    for (const [k, v] of Object.entries(o)) if (k !== "state" && k !== "reason") undeterminedPaths(v, `${path}.${k}`, out);
  } else if (Array.isArray(value)) value.forEach((v, i) => undeterminedPaths(v, `${path}[${i}]`, out));
}

/** Null when the payload is not a readback of this execution (the caller then plans without it). */
export function consumeComponentReadback(view: unknown, executionId: string): J | null {
  const v = obj(view);
  if (!v || v.version !== 1 || (v.mode !== "CURRENT" && v.mode !== "PINNED") || !Array.isArray(v.components)
    || (v.execution_id !== undefined && v.execution_id !== executionId)) return null;
  // LF values are carried verbatim; the client only adds what planning needs next to them.
  const components = v.components;
  const planning = v.components.map((raw: unknown) => {
    const c = obj(raw) ?? {};
    const deps = obj(c.dependencies);
    const rev = obj(c.revision), qualification = obj(c.qualification), key = obj(c.key);
    const exactKind = key?.type === "EVALUATOR" || key?.type === "OPERATION";
    const exactRevision = typeof rev?.sha256 === "string" && /^[0-9a-f]{64}$/.test(rev.sha256)
      && qualification?.revision_sha256 === rev.sha256;
    const qualified = qualification?.state === "QUALIFIED" && (!exactKind || (exactRevision &&
      typeof qualification.receipt_id === "string" && qualification.receipt_id.length > 0));
    const qualificationState = qualified ? "QUALIFIED" : qualification?.state === "QUALIFIED" ? "EXACT_QUALIFICATION_UNVERIFIED" : qualification?.state ?? "UNDETERMINED";
    return { key: c.key ?? null, revision_sha256: rev?.sha256 ?? null,
      effective_judge_sha: obj(obj(c.evidence)?.effective_judge)?.state === "PRESENT" ? obj(obj(c.evidence)?.effective_judge)?.judge_sha : null,
      qualified, qualification_state: qualificationState,
      ...(key?.type === "EVALUATOR" ? { evaluator_quality: {
        qualification_receipt_id: qualified ? qualification?.receipt_id ?? null : null,
        qualification_ceiling: "EXACT_REVISION_QUALIFICATION_NOT_SEMANTIC_ACCURACY",
        semantic_false_pass_rate: null, semantic_false_fail_rate: null,
        accuracy_state: "BENCHMARK_EVIDENCE_NOT_RETURNED",
        next_action: qualified ? "CONSUME_SPECIALIZED_JUDGE" : "RESOLVE_APPLICABLE_SPECIALIZED_JUDGE_QUALIFICATION",
        new_block: false, effect_authority: false
      } } : {}),
      dependencies: deps ? (deps.truncated === true ? "MORE_PAGES" : "COMPLETE_PAGE") : "NOT_RETURNED",
      ...(deps?.truncated === true && typeof deps.next_cursor === "string" ? { dependencies_next_cursor: deps.next_cursor } : {}) };
  });
  const pr = obj(v.pinned_revision);
  const revision = pr ? { ...pr, reuse_basis: pr.state === "PRESENT" ? "VERIFIED_REVISION" : "UNVERIFIABLE_REVISION" } : null;
  const cp = obj(v.checkpoint);
  let checkpoint: J | null = null;
  if (cp?.state === "KNOWN") {
    const ref = obj(cp.payload_ref);
    checkpoint = { ...cp, payload: ref ? "REFERENCED" : "ABSENT", resume_from: ref ? "CHECKPOINT_PAYLOAD" : "LEDGER_CURSOR" };
  } else if (cp) {
    checkpoint = { ...cp, payload: "ABSENT", resume_from: "LEDGER_CURSOR" };
  }
  const undetermined: Array<{ path: string; reason: string | null }> = [];
  undeterminedPaths(v.components, "components", undetermined);
  undeterminedPaths(v.dependency_checks, "dependency_checks", undetermined);
  undeterminedPaths(v.comparisons, "comparisons", undetermined);
  if (pr) undeterminedPaths(pr, "pinned_revision", undetermined);
  if (cp) undeterminedPaths(cp, "checkpoint", undetermined);
  return { schema_version: CONSUMPTION_SCHEMA, execution_id: executionId, mode: v.mode, components, planning,
    dependency_checks: Array.isArray(v.dependency_checks) ? v.dependency_checks : [],
    ...(revision ? { pinned_revision: revision } : {}), ...(checkpoint ? { checkpoint } : {}),
    undetermined, lf_values_recomputed: false, state_invented: false };
}
