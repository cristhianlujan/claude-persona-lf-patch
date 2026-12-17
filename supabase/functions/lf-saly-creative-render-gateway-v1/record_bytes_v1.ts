// Shared byte-evidence core of the existing creative RECORD gateway.
// This module has no credentials, network, grants or storage side effects.
export const BUCKET = "saly-creative-renders";
export const MAX_PNG_BYTES = 5 * 1024 * 1024;
export class GatewayError extends Error {
  constructor(code: string, public status = 409) { super(code); }
}
function pngInfo(bytes: Uint8Array): { width: number; height: number } {
  const sig = [137, 80, 78, 71, 13, 10, 26, 10];
  if (bytes.length < 33 || sig.some((b, i) => bytes[i] !== b)) throw new GatewayError("PNG_SIGNATURE_INVALID", 400);
  const dv = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  if (String.fromCharCode(...bytes.slice(12, 16)) !== "IHDR") throw new GatewayError("PNG_IHDR_MISSING", 400);
  return { width: dv.getUint32(16), height: dv.getUint32(20) };
}

async function sha256Hex(bytes: Uint8Array): Promise<string> {
  const d = await crypto.subtle.digest("SHA-256", new Uint8Array(bytes));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

export async function computePngEvidence(bytes: Uint8Array) {
  if (bytes.length === 0 || bytes.length > MAX_PNG_BYTES) throw new GatewayError("PNG_SIZE_INVALID", 400);
  const { width, height } = pngInfo(bytes);
  return { png_sha256: await sha256Hex(bytes), png_bytes: bytes.length, width, height };
}

// Candidate only: prepare P5 metadata from actual original and final bytes
// and the exact checkpoint readback. The host must independently authenticate
// that readback and dispatch; this helper cannot confer either authority.
type Obj = Record<string, unknown>;
function obj(v: unknown): Obj {
  if (v === null || typeof v !== "object" || Array.isArray(v)) throw new GatewayError("P5_RECORD_SHAPE_INVALID",400);
  return v as Obj;
}
function need(ok: boolean, code: string): asserts ok {
  if (!ok) throw new GatewayError(code);
}
function canonical(v: unknown): string {
  if (Array.isArray(v)) return "[" + v.map(canonical).join(",") + "]";
  if (v !== null && typeof v === "object") {
    const o = v as Obj;
    return "{" + Object.keys(o).sort().map(k => JSON.stringify(k)+":"+canonical(o[k])).join(",") + "}";
  }
  return JSON.stringify(v);
}
function eq(a: unknown,b: unknown): boolean { return canonical(a)===canonical(b); }
function sha(v: unknown): boolean { return typeof v === "string" && /^[0-9a-f]{64}$/.test(v); }

export async function prepareP5Record(readback: unknown, sourceBytes: Uint8Array, finalBytes: Uint8Array) {
  const row=obj(readback), cp=obj(row.checkpoint_payload);
  const id=row.execution_id;
  need(typeof id==="string" && /^EXEC-SALY-P5-[0-9]{1,20}-[0-9a-f]{12}$/.test(id) &&
       Number.isSafeInteger(row.checkpoint_seq) && Number(row.checkpoint_seq)>1 &&
       row.status==="IN_PROGRESS" && cp.next_stage==="EVIDENCE_READBACK" &&
       obj(cp.state).schema==="SALY_P5_RUN_STATE_V2_CANDIDATE", "P5_RECORD_CHECKPOINT_INVALID");
  const qa=obj(cp.image_qa), handoff=obj(qa.handoff), request=obj(qa.qa_request), receipt=obj(qa.qa_receipt);
  const h=obj(handoff.payload), q=obj(request.payload), r=obj(receipt.payload);
  const tech=obj(r.technical), t=obj(tech.payload), norm=obj(obj(t.normalization).payload);
  const history=cp.image_qa_history;
  need(Array.isArray(history) && history.length>=1 && history.length<=3 &&
       eq(history[history.length-1],qa) && eq(cp.next_request,receipt), "P5_RECORD_HISTORY_INVALID");
  need(h.schema==="SALY_P5_NATIVE_IMAGE_HANDOFF_V1" && q.schema==="SALY_P5_NATIVE_IMAGE_QA_REQUEST_V1" &&
       r.schema==="SALY_P5_NATIVE_IMAGE_QA_RECEIPT_V1" &&
       h.execution_id===id && q.execution_id===id && r.execution_id===id &&
       h.checkpoint_seq===Number(row.checkpoint_seq)-1 && q.checkpoint_seq===h.checkpoint_seq &&
       r.checkpoint_seq===h.checkpoint_seq && h.image_attempt===history.length && h.max_image_attempts===3 &&
       sha(handoff.sha256) && sha(request.sha256) && sha(receipt.sha256) &&
       q.handoff_sha256===handoff.sha256 && r.handoff_sha256===handoff.sha256 &&
       r.request_sha256===request.sha256 && eq(h.image_prompt,cp.image_prompt) &&
       eq(q.image_prompt,cp.image_prompt) && eq(q.technical,tech), "P5_RECORD_BINDING_INVALID");
  need(r.state==="REVIEW_ACCEPTED_CANDIDATE" && Array.isArray(r.unresolved) && r.unresolved.length===0 &&
       r.operation_closed===false && r.effect_authority===false && r.dispatch_attested===false &&
       r.independent_judge_attested===false && h.effect_authority===false && h.dispatch_attested===false &&
       q.effect_authority===false && t.effect_authority===false && t.dispatch_attested===false &&
       norm.effect_authority===false && norm.dispatch_attested===false, "P5_RECORD_QA_REQUIRED");
  const source=await computePngEvidence(sourceBytes), final=await computePngEvidence(finalBytes);
  need(t.dimensions_match===true && final.width===1080 && final.height===1350 &&
       eq(h.dimensions,[1080,1350]) && eq(t.dimensions,[final.width,final.height]) &&
       t.image_sha256===final.png_sha256 && t.source_image_sha256===source.png_sha256 &&
       t.size_bytes===final.png_bytes && q.image_sha256===final.png_sha256 && r.image_sha256===final.png_sha256 &&
       norm.schema==="SALY_P5_NATIVE_IMAGE_NORMALIZATION_V1" &&
       norm.source_sha256===source.png_sha256 && norm.final_sha256===final.png_sha256 &&
       norm.source_size_bytes===source.png_bytes && norm.final_size_bytes===final.png_bytes &&
       eq(norm.source_dimensions,[source.width,source.height]) &&
       eq(norm.final_dimensions,[final.width,final.height]) &&
       eq(norm.target_dimensions,h.dimensions) &&
       (norm.method==="IDENTITY" || norm.method==="PROPORTIONAL_LANCZOS_CENTER_CROP") &&
       (norm.method!=="IDENTITY" || source.png_sha256===final.png_sha256),
       "P5_RECORD_BYTES_MISMATCH");
  return {
    schema:"SALY_P5_RECORD_PREPARED_V1", status:"PREPARED_NOT_STORED",
    execution_id:id,checkpoint_seq:row.checkpoint_seq,qa_sha256:receipt.sha256,
    bucket:BUCKET, source, final,
    // Content-addressed paths in the existing private bucket; no invented order ID.
    source_path:"p5/"+id+"/"+source.png_sha256+".png",
    final_path:"p5/"+id+"/"+final.png_sha256+".png",
    evidence_source:"COMPUTED_FROM_BYTES_CANDIDATE",
    storage_written:false,dispatch_attested:false,independent_judge_attested:false,
    operation_closed:false,effect_authority:false,
  };
}
