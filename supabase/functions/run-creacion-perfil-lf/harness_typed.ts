/**
 * Adaptive Harness, capability 6 (typed validation at the edge) for Creator step evidence. Deterministic, structural,
 * derived only from the step's live contract (required_evidence_keys, pass_condition.must_have_evidence): no
 * per-step code, no semantic judgement and no size or cognitive limits. It runs before the recorder, so malformed
 * evidence comes back to the worker as a closed list of typed errors instead of a judge round; the judge and the
 * recorder still run in full on every submission that passes (this check never grants anything).
 */
export const TYPED_CHECK_SCHEMA = "LF_HARNESS_TYPED_EVIDENCE_CHECK_V1";
export const TYPED_INVALID_CODE = "HARNESS_TYPED_EVIDENCE_INVALID";

export type TypedError = { code: string; path: string; expected: string; observed: string };
export type StepContractView = { step_id: string; required_evidence_keys?: unknown; pass_condition?: unknown };

function jsonType(v: unknown): string {
  if (v === undefined) return "absent";
  if (v === null) return "null";
  if (Array.isArray(v)) return "array";
  return typeof v === "object" ? "object" : typeof v;
}

const TELEMETRY_NUMBERS = ["tokens_in", "tokens_out", "model_calls", "ms"];

export function primaryEvidenceKey(contract: StepContractView): string | null {
  const pc = contract.pass_condition;
  const k = pc && typeof pc === "object" && !Array.isArray(pc) ? (pc as Record<string, unknown>).must_have_evidence : undefined;
  return typeof k === "string" && k.length > 0 ? k : null;
}

/** Closed, ordered list of structural errors; empty means the evidence is well-typed for this contract. */
export function typecheckStepEvidence(contract: StepContractView, evidence: unknown): TypedError[] {
  const errors: TypedError[] = [];
  const push = (code: string, path: string, expected: string, v: unknown) => errors.push({ code, path, expected, observed: jsonType(v) });
  if (jsonType(evidence) !== "object") { push("EVIDENCE_NOT_OBJECT", "$", "object", evidence); return errors; }
  const e = evidence as Record<string, unknown>;
  const required = Array.isArray(contract.required_evidence_keys) ? contract.required_evidence_keys.filter((k) => typeof k === "string") as string[] : [];
  for (const k of required) if (!(k in e) || e[k] === null) push("REQUIRED_KEY_MISSING", `$.${k}`, "present", e[k]);
  // The primary evidence named by the contract is structured content: an object or array with at least one entry.
  // A bare flag (true, "ok") is the generic payload the pass condition already rejects; reject it before the judge.
  const primary = primaryEvidenceKey(contract);
  if (primary !== null && primary in e && e[primary] !== null) {
    const v = e[primary], t = jsonType(v);
    if (t !== "object" && t !== "array") push("PRIMARY_EVIDENCE_NOT_STRUCTURED", `$.${primary}`, "object|array", v);
    else if ((t === "array" ? (v as unknown[]).length : Object.keys(v as object).length) === 0) push("PRIMARY_EVIDENCE_EMPTY", `$.${primary}`, "non-empty", v);
  }
  if ("step_result" in e && typeof e.step_result !== "string") push("ENVELOPE_TYPE", "$.step_result", "string", e.step_result);
  if ("blocking_codes" in e) {
    if (!Array.isArray(e.blocking_codes)) push("ENVELOPE_TYPE", "$.blocking_codes", "array<string>", e.blocking_codes);
    else e.blocking_codes.forEach((c, i) => { if (typeof c !== "string") push("ENVELOPE_TYPE", `$.blocking_codes[${i}]`, "string", c); });
  }
  if ("consumed_refs" in e) {
    if (!Array.isArray(e.consumed_refs)) push("CONSUMED_REFS_TYPE", "$.consumed_refs", "array", e.consumed_refs);
    else e.consumed_refs.forEach((r, i) => {
      const ok = typeof r === "string" ? r.length > 0
        : jsonType(r) === "object" && typeof (r as Record<string, unknown>).step_id === "string" && ((r as Record<string, unknown>).step_id as string).length > 0;
      if (!ok) push("CONSUMED_REFS_TYPE", `$.consumed_refs[${i}]`, "step_id string|{step_id}", r);
    });
  }
  if ("harness_telemetry" in e) {
    const t = e.harness_telemetry;
    if (jsonType(t) !== "object") push("TELEMETRY_TYPE", "$.harness_telemetry", "object", t);
    else for (const side of ["worker", "judge"]) {
      const s = (t as Record<string, unknown>)[side];
      if (s === undefined) continue;
      if (jsonType(s) !== "object") { push("TELEMETRY_TYPE", `$.harness_telemetry.${side}`, "object", s); continue; }
      for (const n of TELEMETRY_NUMBERS) {
        const v = (s as Record<string, unknown>)[n];
        if (v !== undefined && !(typeof v === "number" && Number.isFinite(v) && v >= 0)) push("TELEMETRY_TYPE", `$.harness_telemetry.${side}.${n}`, "number>=0", v);
      }
    }
  }
  return errors;
}

/** Response fields for a rejected submission: nothing was recorded and the worker repairs the same step. */
export function typedRejection(stepId: string, errors: TypedError[]): Record<string, unknown> {
  return { outcome: "BLOCKED", code: TYPED_INVALID_CODE, failed_step: stepId,
    continuation_disposition: "RETURN_TO_WORKER_FOR_SELF_REPAIR", next_step: stepId,
    typed_check: { schema_version: TYPED_CHECK_SCHEMA, valid: false, errors }, write_executed: false };
}
