/**
 * Adaptive Harness, capability 6 (typed validation) for Creator step evidence. The check itself runs in the database,
 * inside the leased recorder's admission (private.lf_harness_typed_check_v1), against the step contract fixed for the
 * execution (pinned revision when it resolves). There is a single source: the Edge never re-derives it from live rows.
 * This module only projects that verdict: a malformed submission returns to the worker as a closed list of typed
 * errors, nothing is recorded, and the judge and recorder still run in full on every submission that passes.
 */
export const TYPED_CHECK_SCHEMA = "LF_HARNESS_TYPED_EVIDENCE_CHECK_V1";
export const TYPED_INVALID_CODE = "HARNESS_TYPED_EVIDENCE_INVALID";

export type TypedError = { code: string; path: string; expected: string; observed: string };

/** The typed refusal carried by a leased-recorder result, or null when the submission was well-typed. */
export function typedRefusal(result: unknown): { stepId: string; errors: TypedError[]; contractSource: string | null } | null {
  const r = result as Record<string, any> | null;
  if (!r || r.code !== TYPED_INVALID_CODE) return null;
  const d = r.harness_durable ?? {};
  const errors = Array.isArray(d.typed_check?.errors) ? d.typed_check.errors as TypedError[] : [];
  return { stepId: String(r.step_id ?? ""), errors, contractSource: typeof d.contract_source === "string" ? d.contract_source : null };
}

/** Response fields for a rejected submission: nothing was recorded and the worker repairs the same step. */
export function typedRejection(stepId: string, errors: TypedError[], contractSource: string | null = null): Record<string, unknown> {
  return { outcome: "BLOCKED", code: TYPED_INVALID_CODE, failed_step: stepId,
    continuation_disposition: "RETURN_TO_WORKER_FOR_SELF_REPAIR", next_step: stepId,
    typed_check: { schema_version: TYPED_CHECK_SCHEMA, valid: false, errors, contract_source: contractSource }, write_executed: false };
}
