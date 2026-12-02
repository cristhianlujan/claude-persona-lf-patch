"""V4.4 deterministic evidence extraction and semantic proposal admission.
No model invocation, EKB activation or persistence is simulated here.
Production source adapter must obtain rows from the governed SQL/Edge route.
"""
from copy import deepcopy
from saly_creative_contract_v4 import require
from saly_creative_cognition_v44 import (digest,hash_ok,exact,note,seal_payload,unseal,extract,QUESTIONS)

PACK="VISUAL_LEARNING_EVIDENCE_V1"
ANALYSIS="VISUAL_LEARNING_ANALYSIS_V1"
SCOPES=("TRANSVERSAL","SALY","LF")
PHASES=("DESIGN","RENDER","QA")

def evidence_pack(order_id,item_id,reviews,render_rows,owner_rows,run_rows):
    """Normalize only observed facts. Do not infer a cause or bind item feedback to an image."""
    require(type(order_id) is int and order_id>0 and type(item_id) is int and item_id>0,
            "LEARNING_SCOPE_INVALID")
    require(all(isinstance(x,list) for x in (reviews,render_rows,owner_rows,run_rows)),
            "LEARNING_SOURCE_LIST_REQUIRED")
    events={}
    def add(kind,source_key,payload):
        event_id=digest([kind,source_key,payload])
        event={"event_id":event_id,"kind":kind,"source_key":source_key,"payload":deepcopy(payload)}
        require(event_id not in events or events[event_id]==event,"LEARNING_EVENT_CONFLICT")
        events[event_id]=event
    for rev in reviews:
        r=unseal(rev)
        require(r["order_id"]==order_id,"LEARNING_FOREIGN_REVIEW")
        for event in extract(rev):
            add("JUDGE_OBSERVATION",event["event_id"],event)
        add("TECHNICAL_QA",rev["sha256"],{"order_id":order_id,"candidate_sha256":r["candidate_sha256"],
             "attempt":r["attempt"],"qa":r["technical_qa"],"blocked":r["technical_block"]})
    for row in render_rows:
        exact(row,("id","order_id","item_id","layout","spec_sha256","png_sha256","width","height",
                   "evidence_source","workflow_run_id","created_at","engine","final_ocr"),"LEARNING_RENDER_SCHEMA")
        require(row["order_id"]==order_id and row["item_id"]==item_id and type(row["id"]) is int
                and row["evidence_source"]=="EDGE_COMPUTED_FROM_BYTES" and hash_ok(row["spec_sha256"])
                and hash_ok(row["png_sha256"]),"LEARNING_RENDER_SOURCE")
        # The source is the DB receipt, not an independently observed visual approval.
        add("RENDER_RECEIPT","saly.creative_renders_v1:"+str(row["id"]),row)
    for row in owner_rows:
        exact(row,("order_id","item_id","decision","comment","decided_at"),"LEARNING_OWNER_SCHEMA")
        require(row["order_id"]==order_id and row["item_id"]==item_id and isinstance(row["decision"],str)
                and bool(row["decision"].strip()) and isinstance(row["decided_at"],str),"LEARNING_OWNER_SOURCE")
        add("OWNER_DECISION","saly.creative_owner_decisions_v1:"+str(item_id)+":"+row["decided_at"],
            {**row,"artifact_binding":"ITEM_ONLY_UNLESS_SEPARATELY_VERIFIED"})
    for row in run_rows:
        exact(row,("id","order_id","item_id","attempt_number","state","error_code","finished_at"),"LEARNING_RUN_SCHEMA")
        require(row["order_id"]==order_id and row["item_id"]==item_id and type(row["id"]) is int,
                "LEARNING_RUN_SOURCE")
        add("EXECUTION_RESULT","saly.creative_runs:"+str(row["id"]),row)
    # Same facts in a different input order, or a duplicate retry, produce the same pack.
    return seal_payload({"schema":PACK,"order_id":order_id,"item_id":item_id,
            "events":[events[k] for k in sorted(events)]})

def analysis_context(pack,known_knowledge):
    p=unseal(pack)
    require(p["schema"]==PACK and isinstance(known_knowledge,list),"LEARNING_CONTEXT_SCHEMA")
    known={}
    for k in known_knowledge:
        exact(k,("key","guidance","source_sha256"),"LEARNING_KNOWLEDGE_SCHEMA")
        require(isinstance(k["key"],str) and k["key"].strip() and note(k["guidance"])
                and hash_ok(k["source_sha256"]),"LEARNING_KNOWLEDGE_SOURCE")
        require(k["key"] not in known or known[k["key"]]==k,"LEARNING_KNOWLEDGE_CONFLICT")
        known[k["key"]]=deepcopy(k)
    return seal_payload({"schema":ANALYSIS,"evidence_pack_sha256":pack["sha256"],
            "order_id":p["order_id"],"item_id":p["item_id"],"events":p["events"],
            "known_knowledge":[known[k] for k in sorted(known)],
            "instruction":"Separate observations from hypotheses. Propose reusable principles, not component-specific patches. Check recurring causes and possible duplicates. Never auto-promote."})

def admit_semantic_analysis(context,answer):
    """Validate GPT's semantic proposals, not the correctness of its causal reasoning."""
    c=unseal(context)
    require(c["schema"]==ANALYSIS,"LEARNING_CONTEXT_SCHEMA")
    exact(answer,("schema","context_sha256","findings","unclassified_events"),"LEARNING_ANALYSIS_SCHEMA")
    require(answer["schema"]==ANALYSIS and answer["context_sha256"]==context["sha256"]
            and isinstance(answer["findings"],list) and isinstance(answer["unclassified_events"],list),
            "LEARNING_ANALYSIS_BINDING")
    event_ids={e["event_id"] for e in c["events"]}
    known={k["key"] for k in c["known_knowledge"]}
    used=set()
    candidates={}
    for f in answer["findings"]:
        exact(f,("dimension","scope","phase","kind","evidence_ids","observation","root_cause","certainty",
                 "principle","validation_plan","duplicate_keys"),"LEARNING_FINDING_SCHEMA")
        require(f["dimension"] in QUESTIONS and f["scope"] in SCOPES and f["phase"] in PHASES
                and f["kind"] in ("ERROR_PREVENTION","BEST_PRACTICE")
                and f["certainty"] in ("HYPOTHESIS","SUPPORTED","UNRESOLVED"),"LEARNING_FINDING_ENUM")
        require(all(note(f[k]) for k in ("observation","root_cause","principle","validation_plan")),
                "LEARNING_FINDING_INCOMPLETE")
        ev=f["evidence_ids"]; dup=f["duplicate_keys"]
        require(isinstance(ev,list) and bool(ev) and all(hash_ok(x) for x in ev) and len(set(ev))==len(ev)
                and set(ev)<=event_ids,"LEARNING_FINDING_EVIDENCE")
        require(isinstance(dup,list) and all(isinstance(x,str) for x in dup) and len(set(dup))==len(dup)
                and set(dup)<=known,"LEARNING_DUPLICATE_UNKNOWN")
        used.update(ev)
        # Fingerprint exact normalized principle; semantic duplicates require homologation.
        fingerprint=digest([f["kind"],f["dimension"],f["scope"]," ".join(f["principle"].casefold().split())])
        require(fingerprint not in candidates,"LEARNING_FINDING_DUPLICATE")
        candidates[fingerprint]={"candidate_code":"VISUAL-LEARNING-"+fingerprint[:24].upper(),
            "fingerprint":fingerprint,"domain":"VISUAL_DESIGN","state":"HOMOLOGATION_REQUIRED",
            "analysis_context_sha256":context["sha256"],"source_evidence_ids":sorted(ev),**deepcopy(f)}
    residual=set()
    for e in answer["unclassified_events"]:
        exact(e,("event_id","reason"),"LEARNING_RESIDUAL_SCHEMA")
        require(e["event_id"] in event_ids and note(e["reason"]) and e["event_id"] not in residual,
                "LEARNING_RESIDUAL_INVALID")
        residual.add(e["event_id"])
    require(not used.intersection(residual) and used.union(residual)==event_ids,"LEARNING_EVENT_COVERAGE")
    return seal_payload({"schema":ANALYSIS,"analysis_context_sha256":context["sha256"],
            "order_id":c["order_id"],"item_id":c["item_id"],
            "candidates":[candidates[k] for k in sorted(candidates)],
            "unclassified_events":sorted(deepcopy(answer["unclassified_events"]),key=lambda e:e["event_id"]),
            "state":"PENDING_GOVERNED_HOMOLOGATION"})
