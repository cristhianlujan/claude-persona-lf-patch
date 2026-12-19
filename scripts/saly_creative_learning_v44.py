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

# Chat-only dual memory. The existing V4.4 proposal writer requires a governed
# order/item and its own evidence pack; a native sandbox has neither. The
# adapter is therefore read-only, and capture produces candidates, not rows.
CREATIVE_MEMORY = "SALY_P5_CREATIVE_MEMORY_V1"
MEMORY_MAX_RECENT = 10
MEMORY_MAX_ROWS = 30
MEMORY_READ_CONTRACT = {
    "modules": "visual.knowledge_module_versions (business_code, module_code, version, state, document_sha256; document content by verified hash)",
    "proposals": "saly.visual_learning_proposals_v44 (state, proposal_sha256, proposal_text; SALY order scope)",
    "history": "same-brand prior accepted or rejected image receipts, observed motives, source hashes",
    "limit": MEMORY_MAX_ROWS,
    "authority": "READ_ONLY_NON_EFFECT",
}


def read_creative_memory(business_code, reader=None, recent=()):
    """Call the host's existing read-only connector once; no network/write here.

    reader(business_code, contract) returns normalized rows, including verified
    module document text when available. CANDIDATE/pending knowledge is not
    guidance. The current SQL tables allow candidates only; the active-document
    projection is dormant until the competent source supplies an active version.
    """
    require(isinstance(business_code, str) and business_code.strip(), "CREATIVE_MEMORY_BRAND")
    require(isinstance(recent, (list, tuple)) and len(recent) <= MEMORY_MAX_RECENT,
            "CREATIVE_MEMORY_HISTORY_LIMIT")
    history = []
    def add_history(row):
        exact(row, ("business_code","source_sha256","motifs","observation"), "CREATIVE_MEMORY_HISTORY_FIELDS")
        require(row["business_code"] == business_code and hash_ok(row["source_sha256"])
                and isinstance(row["motifs"],list) and row["motifs"]
                and all(note(x) for x in row["motifs"]) and note(row["observation"]),
                "CREATIVE_MEMORY_HISTORY_INVALID")
        matches=[prior for prior in history if prior["source_sha256"]==row["source_sha256"]]
        require(not matches or matches[0]==row,"CREATIVE_MEMORY_HISTORY_CONFLICT")
        if not matches:
            history.append(deepcopy(row))
    for row in recent:
        add_history(row)
    availability, modules, proposals, strategy, caution = "UNAVAILABLE", [], [], [], []
    if reader is not None:
        require(callable(reader), "CREATIVE_MEMORY_READER")
        try:
            rows = reader(business_code, deepcopy(MEMORY_READ_CONTRACT))
        except (ConnectionError, TimeoutError, OSError, PermissionError):
            rows = None
        if rows is not None:
            require(isinstance(rows,dict) and set(rows) in ({"modules","proposals"},{"modules","proposals","recent_motifs"}),
                    "CREATIVE_MEMORY_READ_FIELDS")
            require(all(isinstance(rows[k],list) and len(rows[k]) <= MEMORY_MAX_ROWS for k in rows),
                    "CREATIVE_MEMORY_READ_LIMIT")
            # Optional observed history projection from the competent read-only
            # source; caller history is the fallback in unpersisted chat.
            for row in rows.get("recent_motifs",[]):
                add_history(row)
            history=history[-MEMORY_MAX_RECENT:]
            for row in rows["modules"]:
                exact(row, ("business_code","module_code","version","state","document_sha256","document_text"),
                      "CREATIVE_MEMORY_MODULE_FIELDS")
                require(row["business_code"] == business_code and hash_ok(row["document_sha256"])
                        and all(isinstance(row[k],str) and row[k].strip() for k in ("module_code","version","state")),
                        "CREATIVE_MEMORY_MODULE_INVALID")
                modules.append({k:v for k,v in row.items() if k!="document_text"})
                if row["state"] != "ACTIVE":
                    continue
                # A future active version must provide a machine-readable,
                # hash-verified projection; fail closed on malformed authority.
                import hashlib,json
                raw=row["document_text"]
                require(isinstance(raw,str) and hashlib.sha256(raw.encode("utf-8")).hexdigest()==row["document_sha256"],
                        "CREATIVE_MEMORY_ACTIVE_DOCUMENT_HASH")
                doc=json.loads(raw)
                exact(doc, ("strategy_bullets","caution_bullets"), "CREATIVE_MEMORY_ACTIVE_DOCUMENT_FIELDS")
                for key,target in (("strategy_bullets",strategy),("caution_bullets",caution)):
                    require(isinstance(doc[key],list) and len(doc[key])<=MEMORY_MAX_ROWS and all(note(v) for v in doc[key]),
                            "CREATIVE_MEMORY_ACTIVE_BULLET_INVALID")
                    target.extend({"guidance":v,"source_sha256":row["document_sha256"],"module_code":row["module_code"]}
                                  for v in doc[key])
            for row in rows["proposals"]:
                exact(row, ("business_code","state","proposal_sha256"), "CREATIVE_MEMORY_PROPOSAL_FIELDS")
                require(row["business_code"]==business_code and hash_ok(row["proposal_sha256"])
                        and isinstance(row["state"],str), "CREATIVE_MEMORY_PROPOSAL_INVALID")
                proposals.append(deepcopy(row))
            availability="ACTIVE_GUIDANCE" if strategy or caution else "NO_ACTIVE_GUIDANCE"
    return seal_payload({"schema":CREATIVE_MEMORY,"business_code":business_code,"availability":availability,
                         "history_scope":"HOST_DECLARED_RECEIPTS_ONLY" if history else "NO_HISTORY",
                         "recent_motifs":history,"module_pins":modules,"proposal_pins":proposals,
                         "strategy_bullets":strategy[:MEMORY_MAX_ROWS],"caution_bullets":caution[:MEMORY_MAX_ROWS],
                         "active_guidance_used":bool(strategy or caution),"effect_authority":False})


def validate_creative_memory(memory,business_code):
    p=unseal(memory)
    require(p["schema"]==CREATIVE_MEMORY and p["business_code"]==business_code and p["effect_authority"] is False,
            "CREATIVE_MEMORY_BINDING")
    require(p["availability"] in ("UNAVAILABLE","NO_ACTIVE_GUIDANCE","ACTIVE_GUIDANCE") and
            p["active_guidance_used"]==bool(p["strategy_bullets"] or p["caution_bullets"]) and
            (p["availability"]=="ACTIVE_GUIDANCE")==p["active_guidance_used"], "CREATIVE_MEMORY_AVAILABILITY")
    require(len(p["recent_motifs"])<=MEMORY_MAX_RECENT and all(x["business_code"]==business_code
            and hash_ok(x["source_sha256"]) for x in p["recent_motifs"]), "CREATIVE_MEMORY_HISTORY_BINDING")
    active={row["document_sha256"] for row in p["module_pins"] if row["state"]=="ACTIVE"
            and row["business_code"]==business_code}
    require(all(b["source_sha256"] in active for k in ("strategy_bullets","caution_bullets") for b in p[k]),
            "CREATIVE_MEMORY_ACTIVE_SOURCE")
    return memory


def capture_creative_memory(business_code, plan_sha256, review_sha256, review, *, image_qa=None):
    """Prepare dual candidates using the existing learning taxonomy; no fake
    order/item, no SQL writer call. Positive plan findings are hypotheses until
    final visual/owner validation; negatives retain the actual review evidence.
    """
    require(hash_ok(plan_sha256) and hash_ok(review_sha256) and isinstance(review,dict),
            "CREATIVE_CAPTURE_BINDING")
    candidates=[]
    for key,row in review.items():
        require(row["status"] in ("PASS","ADJUST","NOT_ASSESSABLE") and note(row["evidence"]) and note(row["action"]),
                "CREATIVE_CAPTURE_REVIEW")
        # A PASS on an absent anti-pattern is not by itself a winning
        # graphic resource. Keep positive proposals from the actual creative
        # comparison facets, not repetitive absence-of-decoration evidence.
        if row["status"]=="PASS" and key not in ("alternative_divergence","language_distance","accent_function","brand_substitution"):
            continue
        kind="BEST_PRACTICE" if row["status"]=="PASS" else "ERROR_PREVENTION"
        candidates.append({"kind":kind,"scope":business_code,"dimension":key,"phase":"DESIGN",
                           "observation":row["evidence"],"principle":row["action"],"certainty":"HYPOTHESIS",
                           "source_evidence_ids":[plan_sha256,review_sha256],"state":"HOMOLOGATION_REQUIRED",
                           "validation_plan":"Contrastar con PNG real, revisión visual del dueño y piezas posteriores."})
    if image_qa is not None:
        q=unseal(image_qa)
        require(q["schema"]=="SALY_P5_NATIVE_IMAGE_QA_RECEIPT_V1" and hash_ok(q["image_sha256"]),
                "CREATIVE_CAPTURE_IMAGE_QA")
        for key,row in q["review"]["criteria"].items():
            # Preserve actual observed defects. A PASS does not establish a
            # winner or commercial efficacy; the plan candidate remains so.
            if row["status"]!="PASS":
                candidates.append({"kind":"ERROR_PREVENTION","scope":business_code,"dimension":key,"phase":"QA",
                                   "observation":row["observation"],"principle":row["correction"],"certainty":"HYPOTHESIS",
                                   "source_evidence_ids":[q["image_sha256"],image_qa["sha256"]],
                                   "state":"HOMOLOGATION_REQUIRED","validation_plan":"Reproducir y contrastar reparación en QA real."})
    # Stable evidence-bound candidate fingerprint, using the existing
    # learning principle taxonomy; homologation still decides duplicates.
    unique={}
    for candidate in candidates:
        fp=digest([candidate["kind"],candidate["dimension"],candidate["scope"]," ".join(candidate["principle"].casefold().split())])
        candidate.update(fingerprint=fp,candidate_code="VISUAL-LEARNING-"+fp[:24].upper(),domain="VISUAL_DESIGN")
        if fp in unique:
            unique[fp]["source_evidence_ids"]=sorted(set(unique[fp]["source_evidence_ids"]+candidate["source_evidence_ids"]))
        else:
            unique[fp]=candidate
    candidates=[unique[k] for k in sorted(unique)]
    return seal_payload({"schema":"SALY_P5_CREATIVE_CAPTURE_V1","state":"PENDING_GOVERNED_HOMOLOGATION",
                         "business_code":business_code,"strategy_bullets":[x for x in candidates if x["kind"]=="BEST_PRACTICE"],
                         "caution_bullets":[x for x in candidates if x["kind"]=="ERROR_PREVENTION"],
                         "storage_written":False,"effect_authority":False})
