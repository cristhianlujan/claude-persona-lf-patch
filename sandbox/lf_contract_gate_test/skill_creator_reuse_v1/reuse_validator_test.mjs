import {validate} from './reuse_validator.mjs';
function suite(v){
 const domains=["catalog","skills","profiles","scripts","services","migrations","sandbox"],clone=x=>JSON.parse(JSON.stringify(x));
 const s={revision:"a".repeat(40),execution_id:"FIXTURE",capabilities:[{id:"OCR",need:"Read visible text across the full screen"}],searches:domains.map((d,i)=>({id:"S"+i,capability_id:"OCR",domain:d,query:"OCR full-screen",receipt_ref:"fixture://search/"+i,complete:true,hit_ids:d==="scripts"?["factory"]:d==="sandbox"?["p0"]:[]})),hits:[{id:"factory",path:"scripts/factory.py",blob_sha:"b".repeat(40),readback_ref:"fixture://blob/factory",state:"ACTIVE"},{id:"p0",path:"sandbox/p0.py",blob_sha:"c".repeat(40),readback_ref:"fixture://blob/p0",state:"CANDIDATE"}]};
 const a={execution_id:s.execution_id,revision:s.revision,decisions:[{capability_id:"OCR",action:"ADAPT",rationale:"Combine targeted crop OCR and screen-wide observations; candidate requires qualification.",candidates:s.hits.map(h=>({hit_id:h.id,readback_ref:h.readback_ref,fit:"PARTIAL",finding:"Partial capability",validation_ref:"fixture://test/"+h.id,claims_operational:h.state==="ACTIVE"}))}]};
 let results=[];
 function test(name,expected,mutate){const x=clone(s),y=clone(a);mutate(x,y);let r=v(x,y);if(r.code!==expected)throw Error(name+": "+JSON.stringify(r));results.push({name,code:r.code});}
 test("P01 complementary components","REUSE_STRUCTURE_VALID",()=>{});
 test("P02 exact reuse","REUSE_STRUCTURE_VALID",(x,y)=>{y.decisions[0].action="REUSE";y.decisions[0].candidates[0].fit="FIT"});
 test("P03 justified NEW","REUSE_STRUCTURE_VALID",(x,y)=>{y.decisions[0].action="NEW";y.decisions[0].candidates.forEach(c=>c.fit="INCOMPATIBLE")});
 test("N01 names only","DISCOVERY_DOMAIN_MISSING",x=>{x.searches=x.searches.filter(z=>z.domain==="skills")});
 test("N02 omitted P0 assessment","REUSE_HIT_UNASSESSED",(x,y)=>{y.decisions[0].candidates.pop()});
 test("N03 reference not bound","REUSE_EVIDENCE_INVALID",(x,y)=>{y.decisions[0].candidates[0].readback_ref="invented"});
 test("N04 false active","REUSE_CANDIDATE_NOT_OPERATIONAL",(x,y)=>{y.decisions[0].candidates[1].claims_operational=true});
 test("N05 NEW with available partial","REUSE_NEW_WITH_COMPATIBLE_CANDIDATE",(x,y)=>{y.decisions[0].action="NEW"});
 test("N06 flag only","REUSE_CAPABILITY_UNASSESSED",(x,y)=>{y.decisions=[];y.pass=true});
 test("N07 revision drift","REUSE_ASSESSMENT_UNBOUND",(x,y)=>{y.revision="d".repeat(40)});
 test("N08 truncated search","DISCOVERY_SEARCH_INVALID",x=>{x.searches[0].complete=false});
 test("N09 missing hit","DISCOVERY_HIT_CHAIN_INVALID",x=>{x.hits.pop()});
 return results;
}
console.log(JSON.stringify(suite(validate),null,2));
