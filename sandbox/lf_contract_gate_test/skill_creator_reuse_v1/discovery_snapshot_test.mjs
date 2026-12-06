import {mergeDiscovery, assessDiscovery} from './discovery_snapshot_v1.mjs';
import {validate} from './reuse_validator.mjs';
import {createHash} from 'node:crypto';
function canonical(v){
 if(v===null||typeof v!=="object")return JSON.stringify(v);
 if(Array.isArray(v))return "["+v.map(canonical).join(",")+"]";
 return "{"+Object.keys(v).sort().map(k=>JSON.stringify(k)+":"+canonical(v[k])).join(",")+"}";
}
function requireThat(ok,code){if(!ok)throw Error(code)}
const hash=s=>createHash('sha256').update(s,'utf8').digest('hex');
const testSuite=async function testSuite(merge,assess,validate,hash,cat){
 const copy=v=>JSON.parse(JSON.stringify(v)), seal=v=>{const a=copy(v);delete a.discovery_sha256;a.discovery_sha256=hash(canonical(a));return a};
 const rev="a".repeat(40),ctx={operation_code:"CREACION_SKILL_LF",execution_id:"FIXTURE",revision:rev},caps=[{id:"VISUAL",need:"Read visible text in rendered PNG",terms:["OCR","PNG"]}];
 const gitHits=[{path:"scripts/factory.py",blob_sha:"b".repeat(40),source_kind:"GIT_BLOB"},{path:"sandbox/p0_reader.py",blob_sha:"c".repeat(40),source_kind:"GIT_BLOB"}].map(h=>({...h,id:hash(canonical({path:h.path,blob:h.blob_sha})),readback_ref:`git:${rev}:${h.path}:${h.blob_sha}`}));
 const domains=["skills","profiles","scripts","services","migrations","sandbox"];
 const searches=domains.flatMap(domain=>caps[0].terms.map(query=>{const hit_ids=gitHits.filter(h=>h.path.startsWith(domain+"/")).map(h=>h.id),e={capability_id:"VISUAL",domain,query,revision:rev,tree_file_count:1,hit_ids,query_executed_completely:true};return {...e,receipt_sha256:hash(canonical(e))}}));
 const raw=seal({revision:rev,capabilities:caps,searches,hits:gitHits,semantic_completeness_certified:false,write_authorized:false});
 const snapshot=await merge(raw,cat,ctx,hash);
 const decisions=[{capability_id:"VISUAL",action:"ADAPT",rationale:"Fixture: partial OCR producer and visual reader.",candidates:snapshot.hits.map(h=>({hit_id:h.id,readback_ref:h.readback_ref,fit:"PARTIAL",finding:"Fixture only",validation_ref:"fixture://review",claims_operational:false}))}];
 const assessment={execution_id:ctx.execution_id,revision:rev,snapshot_sha256:snapshot.snapshot_sha256,decisions};
 const result=[];
 async function ok(name,fn){await fn();result.push({name,pass:true})}
 async function reject(name,fn,code){await ok(name,async()=>{let observed;try{await fn()}catch(e){observed=e.message}requireThat(observed===code,name+":"+observed)})}
 await ok("seven-domain integration",async()=>{requireThat(new Set(snapshot.searches.map(s=>s.domain)).size===7,"domain coverage");requireThat(snapshot.catalog_row_count===cat.total,"catalog count");requireThat(snapshot.hits.some(h=>h.source_kind==="DB_ROW"),"catalog match")});
 await ok("catalog identity never fake blob",async()=>{requireThat(snapshot.hits.filter(h=>h.source_kind==="DB_ROW").every(h=>!h.blob_sha&&h.row_sha256.length===64&&h.state!=="ACTIVE"),"row identity")});
 await ok("assessment bound to snapshot",async()=>{requireThat((await assess(snapshot,assessment,hash,validate)).valid,"assessment")});
 await reject("modified raw digest",()=>merge({...raw,write_authorized:true},cat,ctx,hash),"DISCOVERY_UNAUTHORIZED_CLAIM");
 await reject("changed content under same digest",()=>merge({...raw,hits:[]},cat,ctx,hash),"DISCOVERY_DIGEST_MISMATCH");
 await reject("catalog incomplete",()=>merge(raw,{...cat,total:cat.total+1},ctx,hash),"DISCOVERY_CATALOG_INCOMPLETE");
 await reject("missing query",()=>merge(seal({...raw,searches:raw.searches.slice(1)}),cat,ctx,hash),"DISCOVERY_QUERY_COVERAGE_MISSING");
 await reject("revision mismatch",()=>merge(raw,cat,{...ctx,revision:"d".repeat(40)},hash),"DISCOVERY_CONTEXT_UNBOUND");
 await ok("omit P0",async()=>{const a=copy(assessment);a.decisions[0].candidates=a.decisions[0].candidates.filter(h=>h.hit_id!==gitHits[1].id);requireThat((await assess(snapshot,a,hash,validate)).code==="REUSE_HIT_UNASSESSED","P0 omission")});
 await ok("READY not runtime proof",async()=>{const a=copy(assessment);a.decisions[0].candidates.find(h=>snapshot.hits.find(x=>x.id===h.hit_id).source_kind==="DB_ROW").claims_operational=true;requireThat((await assess(snapshot,a,hash,validate)).code==="REUSE_CANDIDATE_NOT_OPERATIONAL","false operational claim")});
 await ok("snapshot modified",async()=>{requireThat((await assess({...snapshot,hits:[]},assessment,hash,validate)).code==="REUSE_SNAPSHOT_DIGEST_MISMATCH","changed snapshot")});
 await ok("wrong assessment binding",async()=>{requireThat((await assess(snapshot,{...assessment,snapshot_sha256:"0".repeat(64)},hash,validate)).code==="REUSE_SNAPSHOT_UNBOUND","wrong binding")});
 return {result,snapshot_summary:{catalog_row_count:snapshot.catalog_row_count,catalog_matches:snapshot.hits.filter(h=>h.source_kind==="DB_ROW").map(h=>({path:h.path,status:h.source_status})),git_fixture_hits:gitHits.length,semantic_completeness_certified:snapshot.semantic_completeness_certified}};
};
console.log(JSON.stringify(await testSuite(mergeDiscovery,assessDiscovery,validate,hash,{"relation":"public.lf_skill_catalog_v1","total":2,"rows":[{"skill_code":"SALY_CREATIVE_FACTORY","status":"READY","handler_fn":"lf_skill_h_saly_creative_factory_v1","description":"PNG render","required_operation":"EJECUCION_PERFIL_LF","effect":"READ_ONLY"},{"skill_code":"FIXTURE_DRAFT","status":"DRAFT","handler_fn":"fixture_handler","description":"OCR candidate","required_operation":"FIXTURE","effect":"READ_ONLY"}]}),null,2));
