// Candidate structural validator. The snapshot MUST originate in a trusted server producer; this module does not authenticate its caller or prove search completeness.
export function validate(snapshot,assessment){
 const fail=code=>({valid:false,code});
 const arr=Array.isArray, obj=x=>x!==null&&typeof x==="object"&&!arr(x), str=x=>typeof x==="string"&&x.trim().length>0, sha=x=>typeof x==="string"&&/^[a-f0-9]{40}$/.test(x);
 const unique=xs=>new Set(xs).size===xs.length;
 const domains=["catalog","skills","profiles","scripts","services","migrations","sandbox"];
 if(!obj(snapshot)||!sha(snapshot.revision)||!str(snapshot.execution_id)||!arr(snapshot.capabilities)||!snapshot.capabilities.length||!snapshot.capabilities.every(c=>obj(c)&&str(c.id)&&str(c.need))||!unique(snapshot.capabilities.map(c=>c.id)))return fail("DISCOVERY_SNAPSHOT_INVALID");
 if(!arr(snapshot.searches)||!snapshot.searches.every(s=>obj(s)&&str(s.id)&&str(s.capability_id)&&domains.includes(s.domain)&&str(s.query)&&str(s.receipt_ref)&&arr(s.hit_ids)&&s.complete===true&&snapshot.capabilities.some(c=>c.id===s.capability_id))||!unique(snapshot.searches.map(s=>s.id)))return fail("DISCOVERY_SEARCH_INVALID");
 if(snapshot.capabilities.some(c=>domains.some(d=>!snapshot.searches.some(s=>s.capability_id===c.id&&s.domain===d))))return fail("DISCOVERY_DOMAIN_MISSING");
 if(!arr(snapshot.hits)||!snapshot.hits.every(h=>obj(h)&&str(h.id)&&str(h.path)&&((h.source_kind==="DB_ROW"&&/^[a-f0-9]{64}$/.test(h.row_sha256??"")&&!h.blob_sha)||((h.source_kind===undefined||h.source_kind==="GIT_BLOB")&&sha(h.blob_sha)&&!h.row_sha256))&&str(h.readback_ref)&&["ACTIVE","CANDIDATE","HISTORICAL","UNKNOWN"].includes(h.state))||!unique(snapshot.hits.map(h=>h.id)))return fail("DISCOVERY_HITS_INVALID");
 if(snapshot.searches.some(s=>!unique(s.hit_ids)||s.hit_ids.some(id=>!snapshot.hits.some(h=>h.id===id)))||snapshot.hits.some(h=>!snapshot.searches.some(s=>s.hit_ids.includes(h.id))))return fail("DISCOVERY_HIT_CHAIN_INVALID");
 if(!obj(assessment)||assessment.execution_id!==snapshot.execution_id||assessment.revision!==snapshot.revision||!arr(assessment.decisions)||!unique(assessment.decisions.map(d=>d?.capability_id)))return fail("REUSE_ASSESSMENT_UNBOUND");
 if(assessment.decisions.length!==snapshot.capabilities.length)return fail("REUSE_CAPABILITY_UNASSESSED");
 for(const c of snapshot.capabilities){
 const d=assessment.decisions.find(d=>d?.capability_id===c.id);
 if(!obj(d)||!["REUSE","ADAPT","NEW"].includes(d.action)||!str(d.rationale)||!arr(d.candidates))return fail("REUSE_DECISION_INVALID");
 const ids=[...new Set(snapshot.searches.filter(s=>s.capability_id===c.id).flatMap(s=>s.hit_ids))];
 if(!unique(d.candidates.map(v=>v?.hit_id))||d.candidates.length!==ids.length||ids.some(id=>!d.candidates.some(v=>v?.hit_id===id)))return fail("REUSE_HIT_UNASSESSED");
 for(const a of d.candidates){
 const h=snapshot.hits.find(h=>h.id===a.hit_id);
 if(!obj(a)||!h||a.readback_ref!==h.readback_ref||!["FIT","PARTIAL","INCOMPATIBLE"].includes(a.fit)||!str(a.finding)||!str(a.validation_ref)||typeof a.claims_operational!=="boolean")return fail("REUSE_EVIDENCE_INVALID");
 if(a.claims_operational&&h.state!=="ACTIVE")return fail("REUSE_CANDIDATE_NOT_OPERATIONAL");
 }
 if(d.action==="NEW"&&d.candidates.some(a=>a.fit!=="INCOMPATIBLE"))return fail("REUSE_NEW_WITH_COMPATIBLE_CANDIDATE");
 if(d.action==="REUSE"&&!d.candidates.some(a=>a.fit==="FIT"))return fail("REUSE_NO_FIT");
 if(d.action==="ADAPT"&&!d.candidates.some(a=>a.fit==="FIT"||a.fit==="PARTIAL"))return fail("REUSE_NO_ADAPTABLE");
 }
 return {valid:true,code:"REUSE_STRUCTURE_VALID",semantic_judgment_required:true,write_authorized:false};
}
