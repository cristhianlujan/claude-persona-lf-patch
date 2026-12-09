/**
 * Server-verified evidence from the read-only Profile evolution proof workflow.
 *
 * The caller only names a workflow run id. The run, its inputs (bound through the run title), its
 * conclusion and the published result are read back from the GitHub API and cross-checked against the
 * values the execution already holds. Pure module with an injected `gh` reader.
 */
export const PROOF_RESOLVER = "GITHUB_ACTIONS_EVOLUTION_PROOF_V1";
export const PROOF_SERVER_SOURCE = "run-creacion-perfil-lf";
export const PROOF_WORKFLOW_PATH = ".github/workflows/lf-profile-evolution-proof.yml";
const ANNOTATION_TITLE = "LF_PROFILE_EVOLUTION_PROOF";
const SHA40 = /^[0-9a-f]{40}$/;
const SHA64 = /^[0-9a-f]{64}$/;
const SLUG = /^[a-z0-9][a-z0-9_]{0,79}$/;
const ZERO40 = "0".repeat(40);

export type GitHubReader = (path: string) => Promise<any>;
export type ProofVerified = { ok: true; evidence: Record<string, unknown> } | { ok: false; code: string };
type Input = {
  repository: string;
  mode: "measure" | "compare";
  profileSlug: string;
  baseSha: string;
  candidateSha?: string;
  runId: unknown;
  /** ISO time; the run must have been created at or after it. */
  notBefore: string;
  gh: GitHubReader;
  now?: () => string;
  requireCurrentMain?: boolean;
};

/** Step 90: technical floor and observed non-regression only. No gain is required. */
function technicalValidation(proof: any): boolean {
  const op = proof.operational;
  const binding = proof.runtime_validator_binding?.candidate;
  return proof.technical_validation === "PASS"
    && ["EVOLUTION_DEMONSTRATED", "NO_DEMONSTRATED_IMPROVEMENT"].includes(proof.verdict)
    && Number.isInteger(proof.required) && proof.required > 0
    && proof.candidate_score === proof.required
    && Array.isArray(proof.technical_failed_dimensions) && proof.technical_failed_dimensions.length === 0
    && Array.isArray(proof.regressed_dimensions) && proof.regressed_dimensions.length === 0
    && !!op && ["MEASURED", "UNMEASURED", "NOT_APPLICABLE"].includes(op.status)
    && Array.isArray(op.regressed_checks) && op.regressed_checks.length === 0
    && (op.status === "NOT_APPLICABLE" && op.candidate_validator_schema_contradictions === undefined
        || Array.isArray(op.candidate_validator_schema_contradictions) && op.candidate_validator_schema_contradictions.length === 0)
    && binding?.check_source === "TRUSTED_RUNTIME_BINDING_STATIC_INSPECTION"
    && binding.status === "PASS" && binding.valid === true
    && Array.isArray(binding.issues) && binding.issues.length === 0
    && binding.model_run_executed === false && SHA64.test(String(binding.binding_sha256 ?? ""));
}

export async function verifyEvolutionProofRun(input: Input): Promise<ProofVerified> {
  const { repository, mode, profileSlug, baseSha, gh } = input;
  const candidate = mode === "compare" ? String(input.candidateSha ?? "") : ZERO40;
  const runId = typeof input.runId === "number" ? String(input.runId) : typeof input.runId === "string" ? input.runId.trim() : "";
  if (!/^[0-9]{1,15}$/.test(runId)) return { ok: false, code: "PROOF_RUN_ID_INVALID" };
  if (!SLUG.test(profileSlug) || !SHA40.test(baseSha) || !SHA40.test(candidate) || (mode === "compare" && candidate === ZERO40)) {
    return { ok: false, code: "PROOF_EXPECTATION_INVALID" };
  }

  const run = await gh(`/actions/runs/${runId}`);
  if (run?.path !== PROOF_WORKFLOW_PATH || run?.event !== "workflow_dispatch") return { ok: false, code: "PROOF_RUN_NOT_PROOF_WORKFLOW" };
  if (run?.head_branch !== "main" || run?.repository?.full_name !== repository || run?.head_repository?.full_name !== repository) {
    return { ok: false, code: "PROOF_RUN_NOT_TRUSTED_SOURCE" };
  }
  if (run?.status !== "completed" || run?.conclusion !== "success") return { ok: false, code: "PROOF_RUN_NOT_SUCCESSFUL" };
  const expectedTitle = `profile-evolution-proof ${mode} ${profileSlug} ${baseSha} ${candidate}`;
  if (run?.display_title !== expectedTitle) return { ok: false, code: "PROOF_RUN_INPUTS_MISMATCH" };
  const created = Date.parse(String(run?.created_at ?? ""));
  const notBefore = Date.parse(input.notBefore);
  if (!Number.isFinite(created) || !Number.isFinite(notBefore) || created < notBefore) return { ok: false, code: "PROOF_RUN_STALE" };

  if (input.requireCurrentMain) {
    const current = await gh("/git/ref/heads/main");
    if (!SHA40.test(String(run?.head_sha ?? "")) || run.head_sha !== current?.object?.sha) {
      return { ok: false, code: "PROOF_TRUSTED_SOURCE_STALE" };
    }
  }

  const jobs = await gh(`/actions/runs/${runId}/jobs`);
  const list = Array.isArray(jobs?.jobs) ? jobs.jobs : [];
  if (list.length !== 1 || list[0]?.name !== "proof" || list[0]?.conclusion !== "success" || !Number.isInteger(list[0]?.id)) {
    return { ok: false, code: "PROOF_JOB_NOT_SUCCESSFUL" };
  }
  const annotations = await gh(`/check-runs/${list[0].id}/annotations`);
  const matches = (Array.isArray(annotations) ? annotations : []).filter((a: any) => a?.title === ANNOTATION_TITLE);
  if (matches.length !== 1) return { ok: false, code: "PROOF_ANNOTATION_MISSING_OR_AMBIGUOUS" };
  let envelope: any;
  try { envelope = JSON.parse(String(matches[0].message)); } catch { return { ok: false, code: "PROOF_ANNOTATION_UNPARSEABLE" }; }
  const proof = envelope?.proof;
  if (envelope?.schema !== "LF_PROFILE_EVOLUTION_PROOF_ANNOTATION_V1" || envelope?.mode !== mode || envelope?.profile_slug !== profileSlug
      || envelope?.base_sha !== baseSha || envelope?.candidate_sha !== candidate || !proof || typeof proof !== "object"
      || !SHA64.test(String(proof.proof_sha256 ?? "")) || proof.profile_slug !== profileSlug
      || !Array.isArray(proof.blocking_codes) || proof.blocking_codes.length !== 0) {
    return { ok: false, code: "PROOF_ANNOTATION_MISMATCH" };
  }
  if (mode === "measure") {
    if (proof.schema !== "S26_PROFILE_MEASUREMENT_V1" || proof.decision === "BLOCKED" || !Number.isInteger(proof.score) || !Number.isInteger(proof.required)) {
      return { ok: false, code: "PROOF_MEASUREMENT_INVALID" };
    }
  } else if (proof.schema !== "S26_PROFILE_EVOLUTION_PROOF_V1" || !technicalValidation(proof)) {
    return { ok: false, code: "PROOF_TECHNICAL_VALIDATION_FAILED" };
  }

  return {
    ok: true,
    evidence: {
      proof_run_id: runId,
      proof_mode: mode,
      proof,
      server_trust_context_valid: true,
      server_trust_context_source: PROOF_SERVER_SOURCE,
      server_trust_context: {
        resolver: PROOF_RESOLVER,
        repository,
        run_id: runId,
        mode,
        profile_slug: profileSlug,
        base_sha: baseSha,
        candidate_sha: candidate,
        proof_sha256: proof.proof_sha256,
        ...(input.requireCurrentMain ? { trusted_main_sha: run.head_sha } : {}),
        observed_at: (input.now ?? (() => new Date().toISOString()))(),
      },
    },
  };
}


/** Supplementary scope review for the existing evolution_decision, not a new
 * assessment registry or a write authority. All rows/proofs are host readback.
 * The native reviewer supplies reasoning, not trust flags or an attestation. */
export function verifyScopeExpansionDecision(input: {
  child: any; parent: any; invocation: any; authority: any;
  selection: any; supplement: Record<string, unknown>; review: any;
}): ProofVerified {
  const { child, parent, invocation, authority, selection, review } = input;
  const blocked = (code: string): ProofVerified => ({ ok: false, code });
  const evidence: any = input.supplement;
  const context = evidence?.server_trust_context;
  const proof = evidence?.proof;
  const handoff = child?.manifest?.profile_handoff;
  const route = parent?.manifest?.router_profile_handoff;
  const receipt = route?.router_authorization_receipt;
  const target = child?.target_code;
  const base = child?.manifest?.initial_main_revision;
  const slug = String(child?.target_path ?? "").split("/")[1];
  if (child?.operation_code !== "ACTUALIZACION_PERFIL_LF" || child?.status !== "IN_PROGRESS"
      || child?.manifest?.production_authorized !== false || handoff?.via !== "SKILL_INVOKER"
      || parent?.execution_id !== handoff?.source_execution_id
      || parent?.operation_code !== "EJECUCION_PERFIL_LF" || parent?.status !== "IN_PROGRESS"
      || parent?.target_code !== target || route?.profile_code !== target
      || parent?.manifest?.read_only !== true || parent?.manifest?.no_write !== true
      || parent?.manifest?.promotion_allowed !== false || parent?.manifest?.automatic_impact !== false
      || parent?.manifest?.governed_repair_write !== false
      || route?.profile_execution_allowed !== true || route?.effect_authority !== false
      || route?.semantic_result?.decision !== "RESOLVED"
      || route?.semantic_result?.request_sha256 !== route?.request_sha256
      || !Array.isArray(route?.semantic_result?.allowed_scope) || !route.semantic_result.allowed_scope.includes(target)
      || route?.semantic_result?.excluded_target_refs?.includes(target)
      || receipt?.schema_version !== "LF_ROUTER_PROFILE_AUTHORIZATION_RECEIPT_V1"
      || receipt?.profile_code !== target || receipt?.request_sha256 !== route?.request_sha256
      || receipt?.profile_execution_allowed !== true || receipt?.effect_authority !== false
      || receipt?.gate2_semantic_receipt_sha256 !== route?.semantic_result?.semantic_receipt_sha256
      || parent?.manifest?.executor_admission_receipt?.admitted !== true
      || parent?.manifest?.executor_admission_receipt?.profile_code !== target
      || !SHA64.test(String(route?.request_sha256 ?? ""))
      || typeof route?.literal_request !== "string" || !route.literal_request.trim()
      || route?.semantic_request?.literal_request !== route.literal_request) {
    return blocked("SCOPE_EXPANSION_PARENT_AUTHORITY_INVALID");
  }
  if (invocation?.skill_run_id !== handoff.skill_run_id
      || invocation?.skill_code !== "PROFILE_UPDATE_APPLY" || invocation?.status !== "COMPLETED"
      || invocation?.parent_execution_id !== parent.execution_id
      || invocation?.child_execution_id !== child.execution_id || invocation?.profile_code !== target
      || authority?.profile_code !== target || authority?.operation_code !== child.operation_code
      || authority?.status !== "ACTIVE" || authority?.self_update_allowed !== true) {
    return blocked("SCOPE_EXPANSION_SKILL_AUTHORITY_INVALID");
  }
  const recorded = selection?.evidence_payload;
  const priorTree = recorded?.proof?.operational?.profile_tree_sha256;
  if (selection?.status !== "STEP_PASS_WITH_EVIDENCE"
      || recorded?.recorded_by_rpc !== "lf_record_profile_operation_step_v1"
      || recorded?.mini_judge_result !== "STEP_PASS_WITH_EVIDENCE"
      || recorded?.source_head_sha !== base || !SHA40.test(String(base ?? ""))
      || !SLUG.test(String(slug ?? ""))
      || !SHA64.test(String(priorTree ?? ""))
      || !SHA64.test(String(recorded?.profile_assessment_sha256 ?? ""))
      || !/^[0-9]{1,15}$/.test(String(recorded?.profile_assessment_receipt_id ?? ""))) {
    return blocked("SCOPE_EXPANSION_BASELINE_NOT_BOUND");
  }
  if (evidence?.server_trust_context_valid !== true
      || evidence?.server_trust_context_source !== PROOF_SERVER_SOURCE
      || context?.resolver !== PROOF_RESOLVER || context?.mode !== "measure"
      || context?.base_sha !== base || context?.profile_slug !== slug
      || !SHA40.test(String(context?.trusted_main_sha ?? ""))
      || context?.proof_sha256 !== proof?.proof_sha256
      || !SHA64.test(String(proof?.proof_sha256 ?? ""))
      || proof?.decision !== "SCOPE_EXPANSION_REVIEW_REQUIRED"
      || proof?.operational?.profile_tree_sha256 !== priorTree
      || (proof?.operational?.problems ?? []).length !== 0) {
    return blocked("SCOPE_EXPANSION_PROOF_NOT_VERIFIED");
  }
  const candidates = proof?.operational?.scope_expansion_candidates;
  if (!Array.isArray(candidates) || candidates.length !== 1) {
    return blocked("SCOPE_EXPANSION_CASE_AMBIGUOUS");
  }
  const item = candidates[0];
  if (!/^[A-Za-z0-9_-]{1,100}$/.test(String(item?.case_id ?? ""))
      || !SHA64.test(String(item?.case_sha256 ?? ""))
      || item?.target_code !== target || item?.parent_execution_id !== parent.execution_id
      || item?.request_sha256 !== route.request_sha256 || item?.baseline_tree_sha256 !== priorTree
      || !(proof?.operational?.unmeasured_cases ?? []).includes(item.case_id)) {
    return blocked("SCOPE_EXPANSION_CASE_IDENTITY_MISMATCH");
  }
  // Typed native reasoning is still reviewed by the existing step judge and
  // later semantic gate. Shape does not prove necessity/compatibility by itself.
  const text = (x: unknown): x is string => typeof x === "string" && x.trim().length >= 12 && x.length <= 4000;
  const strings = (x: unknown) => Array.isArray(x) && x.length > 0 && x.length <= 12 && x.every(text);
  if (review?.case_id !== item.case_id || review?.case_sha256 !== item.case_sha256
      || review?.request_sha256 !== item.request_sha256
      || review?.mode !== "GPT_NATIVE_CURRENT_CONTEXT"
      || !text(review?.necessity) || !text(review?.architecture_fit)
      || !strings(review?.preserved_constraints) || !strings(review?.acceptance_checks)
      || !strings(review?.source_refs)
      || ![
        "router:request:" + route.request_sha256,
        "git:" + base + ":profiles/" + slug + "/SKILL.md",
        "git:" + context.trusted_main_sha + ":skills/profile_creator/operational_cases/" + slug + "/" + item.case_id + ".case.json",
      ].every(ref => review.source_refs.includes(ref))) {
    return blocked("SCOPE_EXPANSION_REVIEW_INCOMPLETE");
  }
  return { ok: true, evidence: {
    scope_expansion_context: {
      resolver: PROOF_RESOLVER, source: PROOF_SERVER_SOURCE,
      child_execution_id: child.execution_id, parent_execution_id: parent.execution_id,
      skill_run_id: handoff.skill_run_id, target_code: target,
      profile_slug: slug, base_sha: base, baseline_tree_sha256: priorTree,
      baseline_receipt_id: recorded.profile_assessment_receipt_id,
      baseline_receipt_sha256: recorded.profile_assessment_sha256,
      supplemental_run_id: context.run_id, supplemental_proof_sha256: proof.proof_sha256,
      trusted_main_sha: context.trusted_main_sha, case_id: item.case_id,
      case_sha256: item.case_sha256, request_sha256: item.request_sha256,
      review_kind: "NATIVE_REASONING_NOT_INDEPENDENT_ATTESTATION",
      write_authorized: false, semantic_qualification_pending: true,
    },
    scope_expansion_review: {
      case_id: review.case_id, case_sha256: review.case_sha256, request_sha256: review.request_sha256,
      mode: review.mode, necessity: review.necessity, architecture_fit: review.architecture_fit,
      preserved_constraints: review.preserved_constraints, acceptance_checks: review.acceptance_checks,
      source_refs: review.source_refs,
    },
  } };
}

/** Check the original trusted declaration has not disappeared or changed
 * between decision, candidate write binding, and technical qualification. */
export async function readScopeExpansionSources(input: {
  gh: GitHubReader; baseSha: string; trustedMainSha: string; profileSlug: string;
  caseId: string; caseSha256: string; digestCase: (value: unknown) => Promise<string>;
}): Promise<ProofVerified> {
  const { gh, baseSha, trustedMainSha, profileSlug, caseId, caseSha256, digestCase } = input;
  const blocked = (code: string): ProofVerified => ({ ok: false, code });
  if (!SHA40.test(baseSha) || !SHA40.test(trustedMainSha) || !SLUG.test(profileSlug)
      || !/^[A-Za-z0-9_-]{1,100}$/.test(caseId) || !SHA64.test(caseSha256)) return blocked("SCOPE_EXPANSION_SOURCE_ID_INVALID");
  const tree = async (ref: string) => {
    const items = await gh("/contents/profiles?ref=" + ref);
    const matches = Array.isArray(items) ? items.filter((x: any) => x.name === profileSlug && x.type === "dir") : [];
    return matches.length === 1 ? matches[0].sha : null;
  };
  const path = "/contents/skills/profile_creator/operational_cases/" + profileSlug + "/" + caseId + ".case.json?ref=";
  const [baseTree, currentTree, file] = await Promise.all([
    tree(baseSha), tree(trustedMainSha), gh(path + trustedMainSha),
  ]);
  if (!SHA40.test(String(baseTree ?? "")) || baseTree !== currentTree) {
    return blocked("SCOPE_EXPANSION_BASELINE_PROFILE_CHANGED");
  }
  if (file?.type !== "file" || !SHA40.test(String(file?.sha ?? ""))
      || file?.encoding !== "base64" || typeof file.content !== "string" || file.content.length > 1500000) {
    return blocked("SCOPE_EXPANSION_CASE_SOURCE_MISSING");
  }
  try {
    const bytes = Uint8Array.from(atob(file.content), c => c.charCodeAt(0));
    const parsed = JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(bytes));
    if (parsed?.case_id !== caseId || parsed?.profile_slug !== profileSlug
        || parsed?.schema_version !== "PROFILE_OPERATIONAL_CASE_V1"
        || await digestCase(parsed) !== caseSha256) return blocked("SCOPE_EXPANSION_CASE_DIGEST_MISMATCH");
  } catch {
    return blocked("SCOPE_EXPANSION_CASE_DIGEST_MISMATCH");
  }
  return { ok: true, evidence: { baseline_profile_git_tree_sha: baseTree, case_git_blob_sha: file.sha } };
}

export function verifyScopeExpansionQualification(proof: any, context: any): boolean {
  const op = proof?.operational;
  const list = op?.scope_expansion;
  const historical = op?.scope_expansion_historical_unmeasured_cases;
  const existing = op?.scope_expansion_unmeasured_existing_cases;
  const missing = op?.scope_expansion_regression_evidence_missing;
  const allUnmeasured = op?.cases_unmeasured;
  // No missing measured regression is waived. The only unpaired cases
  // admitted to the technical floor are explicitly never-measured history
  // and this new task. Later semantic/regression gates remain mandatory.
  if (!context || context.write_authorized !== false || !Array.isArray(list) || list.length !== 1
      || (op?.scope_expansion_problems ?? []).length || (op?.problems ?? []).length
      || !Array.isArray(historical) || !Array.isArray(existing) || !Array.isArray(missing)
      || missing.length !== 0 || !Array.isArray(allUnmeasured)
      || !historical.every((id: unknown) => typeof id === "string" && id !== context.case_id)
      || new Set(historical).size !== historical.length
      || new Set(existing).size !== existing.length
      || new Set(allUnmeasured).size !== allUnmeasured.length
      || existing.length !== historical.length || !existing.every((id: unknown) => historical.includes(id))
      || allUnmeasured.length !== historical.length + 1
      || !allUnmeasured.includes(context.case_id)
      || !historical.every((id: unknown) => allUnmeasured.includes(id))
      || op?.base_tree_sha256 !== context.baseline_tree_sha256) return false;
  const item = list[0];
  return item.case_id === context.case_id && item.case_sha256 === context.case_sha256
      && item.parent_execution_id === context.parent_execution_id && item.request_sha256 === context.request_sha256
      && item.target_code === context.target_code && item.baseline_tree_sha256 === context.baseline_tree_sha256
      && item.status === "STRUCTURAL_CHECKS_MET" && Number.isInteger(item.checks_total)
      && item.checks_total > 0 && item.checks_passed === item.checks_total && item.admission_required === true;
}
