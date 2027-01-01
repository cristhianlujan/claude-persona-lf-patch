import {validateLfIgTransport} from "./lf_ig_transport_guard_v1.ts";

const isObject = (v: unknown): v is Record<string, unknown> =>
  v !== null && typeof v === "object" && !Array.isArray(v);

// Object support is additive. A mixed object/screen envelope is invalid.
const IDENTITY = ["execution_id", "instancia", "tipo", "codigo", "alcance_ref", "sha256"];
const digest = (v: unknown) => typeof v === "string" && /^[0-9a-f]{64}$/.test(v);
function objectIdentity(v: unknown): v is Record<string, string> {
  return isObject(v) && Object.keys(v).length === IDENTITY.length &&
    IDENTITY.every(k => typeof v[k] === "string" && v[k] !== "" && v[k].trim() === v[k]) &&
    ["MODULE","PROCESS","FLOW","API"].includes(String(v.tipo)) &&
    ["lf_ops","saly","plataforma"].includes(String(v.instancia)) && digest(v.sha256);
}
export function igObjectRequest(body: unknown, ticketPattern: RegExp, validator = false) {
  const fields = validator ? ["objeto","consumer","ticket","propuesta"] : ["objeto","consumer","ticket"];
  if (!isObject(body) || validateLfIgTransport("IG_EDGE_REQUEST", body, fields) ||
      Object.keys(body).length !== fields.length || body.consumer !== "RULE_REVIEW" ||
      typeof body.ticket !== "string" || !ticketPattern.test(body.ticket) ||
      !objectIdentity(body.objeto) || (validator && !isObject(body.propuesta))) {
    return null;
  }
  return {p_objeto: body.objeto, p_consumer: body.consumer, p_ticket: body.ticket};
}
export function checkObjectResult(result: unknown, subject: Record<string,string>,
                                  phase: "execute"|"curator"|"validator") {
  const invalid = () => { throw new Error("IG_OBJECT_RESPONSE_INVALID"); };
  if (!isObject(result)) throw new Error("IG_OBJECT_RESPONSE_INVALID");
  const obj = result.objeto;
  if (!objectIdentity(obj) || !IDENTITY.every(k => subject[k] === obj[k]) ||
      result.consumer !== "RULE_REVIEW" ||
      ["continuation_allowed","production_authorized","promotion_authorized","effect_authority"]
        .some(k => k in result && result[k] !== false)) invalid();
  const base = {objeto: subject, consumer: "RULE_REVIEW", status: result.status};
  if (phase === "execute") {
    if (result.status === "BLOCKED" && result.continuation_allowed === false &&
        Array.isArray(result.failures) && result.failures.length > 0 &&
        result.failures.every(x => typeof x === "string" && x.trim().length > 0)) {
      return {...base, failures: result.failures, continuation_allowed:false};
    }
    if (result.status !== "OBJECT_REVIEW_REQUIRED") invalid();
    return base;
  }
  if (phase === "curator") {
    if (result.status !== "PROPOSED" || !isObject(result.propuesta) ||
        validateLfIgTransport("IG_OBJECT_HANDOFF", result, ["propuesta"])) invalid();
    return {...base, propuesta: result.propuesta};
  }
  if (!["VALIDATED","INTERNAL_REMEDIATION_REQUIRED","BLOCKED"].includes(String(result.status)) ||
      typeof result.status !== "string" || !digest(result.receipt_sha256) ||
      result.continuation_allowed !== false || !Array.isArray(result.failures) ||
      !result.failures.every(x => typeof x === "string" && x.trim().length > 0) ||
      ((result.status === "VALIDATED") !== (result.failures.length === 0))) invalid();
  return {...base, receipt_sha256: result.receipt_sha256,
          failures: result.failures, continuation_allowed: false};
}
export function objectReply(runtime: string, result: unknown, cycles = 1, status = 200) {
  return Response.json({runtime, result, cycles, production_authorized:false,
                        promotion_authorized:false, continuation_allowed:false}, {status});
}
export function objectFailure(status = 409) {
  return Response.json({error: status === 400 ? "IG_OBJECT_REQUEST_INVALID" : "IG_OBJECT_HANDOFF_FAILED",
                        continuation_allowed:false}, {status});
}
