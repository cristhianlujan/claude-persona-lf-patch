"""Reference pure mapper; canonical read/auth belongs to authenticated caller."""
import re
def execute(p):
    out={"status":"MAP_READY","no_write":True,"production_verified":False,"source_refs":[],"screens":[],"transitions":[],"findings":[]}
    def stop(status, finding):
        out["status"]=status; out["findings"]=[finding]; return out
    if not isinstance(p,dict) or p.get("business")!="LF" or p.get("mutate",False) is not False:
        return stop("BLOCKED_SCOPE","LF read-only only")
    refs=p.get("source_refs")
    screens=p.get("screens"); edges=p.get("transitions")
    if not p.get("module_code") or not p.get("entity_type") or not isinstance(refs,list) or len(refs)!=2 or not all(isinstance(r,dict) and isinstance(r.get("ref"),str) and re.fullmatch(r"[0-9a-f]{64}",str(r.get("sha256",""))) for r in refs) or not isinstance(screens,list) or not screens or not isinstance(edges,list) or not edges:
        return stop("NEEDS_SOURCE_CONTEXT","exact module/entity and both source snapshots required")
    out["source_refs"]=refs
    seen=set(); screens_out=[]; edges_out=[]
    for row in screens:
        if not isinstance(row,dict) or not row.get("codigo") or row["codigo"] in seen or not row.get("estado") or not isinstance(row.get("allowed_profiles"),list):
            return stop("RETURN_TO_WORKER","invalid or duplicate screen")
        seen.add(row["codigo"])
        screens_out.append({"screen_code":row["codigo"],"name":row.get("nombre"),"description":row.get("descripcion"),"definition_status":row["estado"],"allowed_profiles":row["allowed_profiles"],"responsible_owner":"NOT_DOCUMENTED","source_ref":refs[0]["ref"]+"#"+row["codigo"]})
    seen=set()
    keys=("transition_code","entity_type","from_state_code","to_state_code","action_code","required_permission_code","requires_comment","requires_idempotency_key","audit_required","status")
    for row in edges:
        if not isinstance(row,dict) or any(k not in row for k in keys) or row["entity_type"]!=p["entity_type"] or not all(isinstance(row[k],str) and row[k] for k in ("transition_code","from_state_code","to_state_code","action_code","status")) or row["transition_code"] in seen or not all(type(row[k]) is bool for k in ("requires_comment","requires_idempotency_key","audit_required")):
            return stop("RETURN_TO_WORKER","invalid, duplicate or wrong-entity transition")
        seen.add(row["transition_code"])
        edges_out.append({**{k:row[k] for k in keys},"source_ref":refs[1]["ref"]+"#"+row["transition_code"]})
    out["screens"]=screens_out; out["transitions"]=edges_out
    if any(x["definition_status"]!="VIGENTE" for x in screens_out) or any(x["status"]!="VIGENTE" for x in edges_out):
        out["findings"].append("Source contains non-VIGENTE definitions; not production evidence")
    out["findings"].append("Allowed profiles are not responsible owners; owner not documented")
    out["status"]="MAP_READY_WITH_FINDINGS" if out["findings"] else "MAP_READY"
    return out

