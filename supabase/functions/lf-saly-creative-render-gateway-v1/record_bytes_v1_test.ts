import { assert, assertEquals, assertRejects } from "jsr:@std/assert@1";
import { BUCKET, computePngEvidence, prepareP5Record } from "./record_bytes_v1.ts";

// Test the existing byte-evidence core with a header fixture. Full PNG integrity
// belongs to the prior P5 byte validator; these tests do not claim real rendering.
function header(w:number,h:number) {
  const b=new Uint8Array(33);
  b.set([137,80,78,71,13,10,26,10,0,0,0,13,73,72,68,82]);
  const dv=new DataView(b.buffer);dv.setUint32(16,w);dv.setUint32(20,h);
  return b;
}
async function fixture() {
  const bytes=header(1080,1350), evidence=await computePngEvidence(bytes);
  const id="EXEC-SALY-P5-1-123456789abc";
  const prompt={payload:{schema:"fixture"},sha256:"a".repeat(64)};
  const handoff={sha256:"b".repeat(64),payload:{
    schema:"SALY_P5_NATIVE_IMAGE_HANDOFF_V1",execution_id:id,checkpoint_seq:8,
    image_prompt:prompt,image_attempt:1,max_image_attempts:3,dimensions:[1080,1350],
    dispatch_attested:false,effect_authority:false}};
  const tech={payload:{source_image_sha256:evidence.png_sha256,image_sha256:evidence.png_sha256,
    dimensions:[1080,1350],dimensions_match:true,size_bytes:evidence.png_bytes,
    dispatch_attested:false,effect_authority:false,normalization:{payload:{
      schema:"SALY_P5_NATIVE_IMAGE_NORMALIZATION_V1",method:"IDENTITY",
      source_sha256:evidence.png_sha256,final_sha256:evidence.png_sha256,
      source_dimensions:[1080,1350],final_dimensions:[1080,1350],target_dimensions:[1080,1350],
      source_size_bytes:evidence.png_bytes,final_size_bytes:evidence.png_bytes,
      dispatch_attested:false,effect_authority:false}}}};
  const request={sha256:"c".repeat(64),payload:{schema:"SALY_P5_NATIVE_IMAGE_QA_REQUEST_V1",
    handoff_sha256:handoff.sha256,execution_id:id,checkpoint_seq:8,image_prompt:prompt,
    technical:tech,image_sha256:evidence.png_sha256,effect_authority:false}};
  const receipt={sha256:"d".repeat(64),payload:{schema:"SALY_P5_NATIVE_IMAGE_QA_RECEIPT_V1",
    execution_id:id,checkpoint_seq:8,handoff_sha256:handoff.sha256,request_sha256:request.sha256,
    state:"REVIEW_ACCEPTED_CANDIDATE",unresolved:[],technical:tech,image_sha256:evidence.png_sha256,
    operation_closed:false,effect_authority:false,dispatch_attested:false,independent_judge_attested:false}};
  const qa={handoff,qa_request:request,qa_receipt:receipt};
  return {bytes,evidence,row:{execution_id:id,checkpoint_seq:9,status:"IN_PROGRESS",checkpoint_payload:{
    state:{schema:"SALY_P5_RUN_STATE_V2_CANDIDATE"},next_stage:"EVIDENCE_READBACK",
    image_prompt:prompt,next_request:receipt,image_qa:qa,image_qa_history:[qa]}}};
}
Deno.test("shared RECORD computes digest and dimensions from bytes",async()=>{
  const b=header(390,844), e=await computePngEvidence(b);
  assertEquals([e.width,e.height,e.png_bytes],[390,844,33]);
  assertEquals(e.png_sha256.length,64);
  await assertRejects(()=>computePngEvidence(new Uint8Array()),Error,"PNG_SIZE_INVALID");
  await assertRejects(()=>computePngEvidence(new Uint8Array(33)),Error,"PNG_SIGNATURE_INVALID");
});
Deno.test("P5 uses same private bucket, no order, no effects",async()=>{
  const {row,bytes,evidence}=await fixture();
  const r=await prepareP5Record(row,bytes,bytes);
  assertEquals(r.final,evidence);assertEquals(r.bucket,BUCKET);
  assertEquals(r.source_path,r.final_path);assert(r.final_path.startsWith("p5/"+row.execution_id+"/"));
  assertEquals(r.status,"PREPARED_NOT_STORED");
  assertEquals([r.storage_written,r.dispatch_attested,r.operation_closed,r.effect_authority],[false,false,false,false]);
});
Deno.test("P5 rejects altered bytes, bad checkpoint, invented authority",async()=>{
  const {row,bytes}=await fixture();
  await assertRejects(()=>prepareP5Record(row,bytes,header(1081,1350)),Error,"P5_RECORD_BYTES_MISMATCH");
  await assertRejects(()=>prepareP5Record({...row,checkpoint_seq:10},bytes,bytes),Error,"P5_RECORD_BINDING_INVALID");
  await assertRejects(()=>prepareP5Record({...row,status:"COMPLETED"},bytes,bytes),Error,"P5_RECORD_CHECKPOINT_INVALID");
  row.checkpoint_payload.image_qa.qa_receipt.payload.operation_closed=true;
  await assertRejects(()=>prepareP5Record(row,bytes,bytes),Error,"P5_RECORD_QA_REQUIRED");
});
