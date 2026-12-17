"""Real native chat transport over the existing isolated GitHub Issue port.
No fake Edge, generated judgment, paid model call or production DB access.
Only public repository source and compact sandbox receipt refs leave PG17.
"""
import hashlib
import json
import os
import re
import runpy
import subprocess
import time
from pathlib import Path

def compact(v):
    return json.dumps(v,ensure_ascii=False,sort_keys=True,separators=(",",":"))

def require(ok,code):
    if not ok:
        raise RuntimeError(code)

# A merge supersedes only the exact source attempt, never the parent mandate.
# The authenticated GitHub API, not a stale event or a comment, supplies proof.
def merged_disposition(receiver):
    p=receiver.gh(f"repos/{receiver.repo}/pulls/{receiver.pr_number}")
    head=p.get("head") or {}
    base=p.get("base") or {}
    merged=p.get("merge_commit_sha")
    if not (p.get("number")==receiver.pr_number and p.get("state")=="closed"
            and p.get("merged") is True and p.get("merged_at")
            and head.get("ref")==receiver.branch
            and (head.get("repo") or {}).get("full_name")==receiver.repo
            and base.get("ref")=="main"
            and (base.get("repo") or {}).get("full_name")==receiver.repo
            and re.fullmatch(r"[a-f0-9]{40}",head.get("sha") or "")
            and re.fullmatch(r"[a-f0-9]{40}",merged or "")):
        return None
    # A Train synchronization may advance the source branch. Do not treat
    # unrelated or rewritten source as superseded by this merge.
    def ancestor(old,new):
        if old==new:
            return True
        comparison=receiver.gh(f"repos/{receiver.repo}/compare/{old}...{new}")
        return (comparison.get("status") in ("ahead","identical")
                and comparison.get("behind_by")==0
                and (comparison.get("merge_base_commit") or {}).get("sha")==old)
    if not ancestor(receiver.head,head["sha"]) or not ancestor(merged,"main"):
        return None
    return {"state":"SUPERSEDED_BY_MERGE","pr_number":receiver.pr_number,
            "candidate_head_sha":receiver.head,"merged_head_sha":head["sha"],
            "merge_commit_sha":merged,"merged_at":p["merged_at"],"run_id":receiver.run,
            "effect_authority":False,"parent_completion_attested":False,
            "terminal_response_allowed":False}


def require_current(receiver, code):
    if receiver.head_current():
        return
    if merged_disposition(receiver) is not None:
        raise RuntimeError("SUPERSEDED_BY_MERGE")
    raise RuntimeError(code)


def reconcile_merged_dispatches(receiver, proof):
    # This port addresses only its existing disposable PG17 container.
    # Close transport dispatches, not executions, judgments or parent mandates.
    return receiver.sql("""WITH scope AS MATERIALIZED (
      SELECT e.execution_id FROM public.lf_operation_execution e
       WHERE e.manifest->>'native_sandbox'='true'
         AND e.manifest->>'cost_mode'='ZERO_COST_ONLY'
         AND e.manifest->>'candidate_head_sha'=:'head'
         AND e.manifest->>'event_sha'=:'event_sha'
         AND e.manifest->>'run_id'=:'run_id'
    ), closed AS (
      UPDATE private.lf_harness_dispatch_v1 d SET status='SUPERSEDED',closed_at=clock_timestamp()
       FROM scope s WHERE d.execution_id=s.execution_id AND d.status IN ('QUEUED','CLAIMED')
       RETURNING d.execution_id,d.dispatch_id,d.status
    )
    SELECT jsonb_build_object('closed',coalesce((SELECT jsonb_agg(to_jsonb(c) ORDER BY c.dispatch_id)
      FROM closed c),'[]'::jsonb),'effect_authority',false);""","","",run_id=proof["run_id"])


def repair_readback(receiver, binding):
    """Read the current refusal and unsuccessful attempt for the exact live claim."""
    return receiver.sql("""SELECT coalesce((SELECT jsonb_build_object(
      'refusal_id',r.refusal_id,'code',r.code,'output_sha256',r.output_sha256,
      'block_sha256',r.block_sha256,'error_sha256',r.block_sha256,
      'step_contract_sha256',r.step_contract_sha256,
      'attempt_id',a.attempt_id,'attempt_outcome',a.outcome,
      'artifact_sha256',a.artifact_sha256,'build_sha256',a.build_sha256,
      'evaluation_sha256',a.evaluation_sha256,'reuse_decision',a.reuse_decision,
      'prior_attempt',CASE WHEN prev.attempt_id IS NOT NULL THEN jsonb_build_object(
        'attempt_id',prev.attempt_id,'outcome',prev.outcome,
        'identity_verifiable',prev.identity_verifiable,'artifact_sha256',prev.artifact_sha256,
        'build_sha256',prev.build_sha256,'evaluation_sha256',prev.evaluation_sha256,
        'error_sha256',prev_error.block_sha256) END)
      FROM public.lf_operation_execution e
      JOIN private.lf_harness_dispatch_v1 d USING(execution_id)
      JOIN private.lf_execution_pins_v1 p ON p.execution_id=e.execution_id
        AND p.pin_key='native-contract:'||d.dispatch_id
      CROSS JOIN LATERAL (SELECT * FROM private.lf_harness_step_refusals_v1 r
        WHERE r.execution_id=e.execution_id AND r.step_id=d.cursor_step
        ORDER BY r.refusal_id DESC LIMIT 1) r
      CROSS JOIN LATERAL (SELECT * FROM private.lf_operation_step_attempts_v1 a
        WHERE a.execution_id=e.execution_id AND a.step_id=d.cursor_step
        ORDER BY a.attempt_id DESC LIMIT 1) a
      LEFT JOIN LATERAL (SELECT prev.attempt_id,prev.outcome,prev.identity_verifiable,
        prev.artifact_sha256,prev.build_sha256,prev.evaluation_sha256
        FROM private.lf_operation_step_attempts_v1 prev
        WHERE prev.execution_id=e.execution_id AND prev.step_id=d.cursor_step
          AND prev.attempt_id<a.attempt_id ORDER BY prev.attempt_id DESC LIMIT 1) prev ON true
      LEFT JOIN LATERAL (
        SELECT old.block_sha256
        FROM private.lf_execution_pins_v1 old_pin
        JOIN private.lf_harness_step_refusals_v1 old ON old.execution_id=old_pin.execution_id
          AND old.refusal_id::text=old_pin.pin_payload#>>'{refusal,refusal_id}'
        WHERE old_pin.execution_id=e.execution_id AND old_pin.pin_key LIKE 'native-repair:%'
          AND old_pin.pin_sha256=private.lf_canonical_sha256_v1(old_pin.pin_payload)
          AND old_pin.pin_payload#>>'{refusal,attempt_id}'=prev.attempt_id::text
          AND old.step_id=d.cursor_step AND old.refused_by='RECORDER'
          AND old.block_sha256=old_pin.pin_payload#>>'{refusal,block_sha256}'
        ORDER BY old.refusal_id DESC LIMIT 1) prev_error ON true
      WHERE e.execution_id=:'eid' AND d.dispatch_id=:'did'::bigint AND d.cursor_step=:'cursor'
        AND e.status='IN_PROGRESS' AND e.manifest->>'native_sandbox'='true'
        AND e.manifest->>'cost_mode'='ZERO_COST_ONLY'
        AND e.manifest->>'candidate_head_sha'=:'head' AND e.manifest->>'run_id'=:'run_id'
        AND d.status='CLAIMED' AND e.lease_owner=d.claimed_by
        AND e.lease_fence=:'fence'::bigint AND e.lease_expires_at>clock_timestamp()
        AND r.lease_owner=e.lease_owner AND r.lease_fence=e.lease_fence
        AND r.refused_by='RECORDER' AND a.identity_verifiable IS TRUE AND a.outcome IN ('BLOCKED','RETURN','FAIL')
        AND p.pin_sha256=:'pin' AND p.pin_sha256=private.lf_canonical_sha256_v1(p.pin_payload)
        AND p.pin_payload->>'dispatch_claim_sha256'=:'claim_sha'
        AND private.lf_execution_cursor_v1(e.execution_id)->>'next_step'=d.cursor_step
        AND public.lf_harness_execution_state_v1(e.execution_id)->>'state'='AWAITING_SELF_REPAIR'
      ),'{}'::jsonb);""", binding["execution_id"],binding["cursor_step"],
      did=str(binding["dispatch_id"]),fence=str(binding["lease_fence"]),
      pin=binding["contract_pin_sha256"],claim_sha=binding["dispatch_claim_sha256"],
      run_id=receiver.run)


def repair_key(binding):
    return "native-repair:"+str(binding["dispatch_id"])+":"+str(binding["repair_refusal_id"])


def pin_repair(receiver, binding, key, payload):
    """Reuse the local append-only execution pin ledger, never a live DB writer."""
    require_current(receiver,"NATIVE_HEAD_CHANGED")
    return receiver.sql("""WITH ins AS (
      INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
      SELECT e.execution_id,'ARTIFACT',:'repair_key',
        private.lf_canonical_sha256_v1(:'payload'::jsonb),:'payload'::jsonb,p.stage
      FROM public.lf_operation_execution e JOIN private.lf_harness_dispatch_v1 d USING(execution_id)
      JOIN private.lf_execution_pins_v1 p ON p.execution_id=e.execution_id
        AND p.pin_key='native-contract:'||d.dispatch_id
      WHERE e.execution_id=:'eid' AND d.dispatch_id=:'did'::bigint
        AND d.cursor_step=:'cursor' AND d.status='CLAIMED' AND e.status='IN_PROGRESS'
        AND e.manifest->>'native_sandbox'='true' AND e.manifest->>'cost_mode'='ZERO_COST_ONLY'
        AND e.manifest->>'candidate_head_sha'=:'head' AND e.manifest->>'run_id'=:'run_id'
        AND e.lease_owner=d.claimed_by AND e.lease_fence=:'fence'::bigint
        AND e.lease_expires_at>clock_timestamp() AND p.pin_sha256=:'pin'
        AND p.pin_sha256=private.lf_canonical_sha256_v1(p.pin_payload)
        AND p.pin_payload->>'dispatch_claim_sha256'=:'claim_sha'
        AND private.lf_execution_cursor_v1(e.execution_id)->>'next_step'=d.cursor_step
        AND NOT EXISTS (SELECT 1 FROM private.lf_execution_pins_v1 x
          WHERE x.execution_id=e.execution_id AND x.pin_key=:'repair_key')
      RETURNING pin_sha256,pin_payload)
      SELECT coalesce((SELECT jsonb_build_object('sha256',pin_sha256,'payload',pin_payload)
        FROM ins),'{}'::jsonb);""",binding["execution_id"],binding["cursor_step"],
      did=str(binding["dispatch_id"]),fence=str(binding["lease_fence"]),
      pin=binding["contract_pin_sha256"],claim_sha=binding["dispatch_claim_sha256"],
      run_id=receiver.run,repair_key=key,payload=compact(payload))


def verify_repair_request(receiver, binding, task):
    require("repair_refusal_id" in binding and "repair_pin_sha256" in binding,
            "NATIVE_REPAIR_BINDING_INCOMPLETE")
    repair=task.get("repair_contract")
    require(isinstance(repair,dict) and repair.get("effect_authority") is False
            and repair.get("refusal")==repair_readback(receiver,binding)
            and repair["refusal"].get("refusal_id")==binding["repair_refusal_id"],
            "NATIVE_REPAIR_REFUSAL_READBACK_REQUIRED")
    rb=receiver.sql("""SELECT coalesce((SELECT jsonb_build_object(
      'sha256',p.pin_sha256,'payload',p.pin_payload)
      FROM private.lf_execution_pins_v1 p WHERE p.execution_id=:'eid'
        AND p.pin_key=:'repair_key' AND p.pin_sha256=:'repair_sha'
        AND p.pin_sha256=private.lf_canonical_sha256_v1(p.pin_payload)),'{}'::jsonb);""",
      binding["execution_id"],binding["cursor_step"],repair_key=repair_key(binding),
      repair_sha=binding["repair_pin_sha256"])
    require(rb.get("sha256")==binding["repair_pin_sha256"] and rb.get("payload")==repair,
            "NATIVE_REPAIR_CONTRACT_PIN_REQUIRED")


def validate_native_recovery_handoff(report, evidence_refs):
    """Shape and evidence-scope gate; the native semantic report is not an independent judgment."""
    fields={"diagnosis_status","requirement_review","alternatives","recommendation","actions","stop_reason"}
    def nonempty(value):
        return isinstance(value,str) and bool(value.strip())
    def refs(value, required=False):
        return (isinstance(value,list) and len(value)<=16 and (not required or bool(value))
                and all(isinstance(ref,str) and ref in evidence_refs for ref in value))
    require(isinstance(report,dict) and set(report)==fields
            and report["diagnosis_status"] in ("PROVISIONAL","REPORTED_WITH_REGISTERED_EVIDENCE")
            and nonempty(report["stop_reason"]),"NATIVE_RECOVERY_ACTIONABLE_READBACK_REQUIRED")
    review=report["requirement_review"]
    dimensions={"necessity","redundancy","contradiction","compatibility","impact"}
    require(isinstance(review,dict) and set(review)==dimensions,
            "NATIVE_RECOVERY_ACTIONABLE_READBACK_REQUIRED")
    for item in review.values():
        require(isinstance(item,dict) and set(item)=={"status","reason","evidence_refs"}
                and item["status"] in ("UNKNOWN","REPORTED","NOT_APPLICABLE_WITH_PROOF")
                and nonempty(item["reason"]) and refs(item["evidence_refs"],item["status"]!="UNKNOWN"),
                "NATIVE_RECOVERY_ACTIONABLE_READBACK_REQUIRED")
    alternatives=report["alternatives"]
    require(isinstance(alternatives,list) and 2<=len(alternatives)<=8,
            "NATIVE_RECOVERY_ACTIONABLE_READBACK_REQUIRED")
    for item in alternatives:
        require(isinstance(item,dict) and set(item)=={"id","assessment","reason","evidence_refs"}
                and nonempty(item["id"]) and item["assessment"] in ("UNKNOWN","VIABLE_REPORTED","REJECTED_REPORTED")
                and nonempty(item["reason"]) and refs(item["evidence_refs"],item["assessment"]!="UNKNOWN"),
                "NATIVE_RECOVERY_ACTIONABLE_READBACK_REQUIRED")
    ids={a["id"] for a in alternatives}
    require(len(ids)==len(alternatives),"NATIVE_RECOVERY_ACTIONABLE_READBACK_REQUIRED")
    recommendation=report["recommendation"]
    require(isinstance(recommendation,dict) and set(recommendation)=={"alternative_id","reason","evidence_refs"}
            and recommendation["alternative_id"] in ids and nonempty(recommendation["reason"])
            and refs(recommendation["evidence_refs"]),"NATIVE_RECOVERY_ACTIONABLE_READBACK_REQUIRED")
    selected=next(a for a in alternatives if a["id"]==recommendation["alternative_id"])
    require(selected["assessment"]!="REJECTED_REPORTED"
            and (selected["assessment"]!="VIABLE_REPORTED" or bool(recommendation["evidence_refs"])),
            "NATIVE_RECOVERY_ACTIONABLE_READBACK_REQUIRED")
    actions=report["actions"]
    require(isinstance(actions,list) and 1<=len(actions)<=12,
            "NATIVE_RECOVERY_ACTIONABLE_READBACK_REQUIRED")
    for action in actions:
        require(isinstance(action,dict) and set(action)=={"action","expected","authority_required","evidence_refs"}
                and all(nonempty(action[k]) for k in ("action","expected","authority_required"))
                and refs(action["evidence_refs"]),"NATIVE_RECOVERY_ACTIONABLE_READBACK_REQUIRED")
    return report


def repair_disposition(material, original, contract, *, require_actionable=False):
    """A repair judgment cannot expand the original immutable evidence scope."""
    fields={"disposition","cause","evidence_ref","corrected_judgment"}
    require(isinstance(material,dict) and fields<=set(material)<=fields|{"diagnostic","actionable"},
            "NATIVE_REPAIR_RESPONSE_INVALID")
    diagnostic=material.get("diagnostic")
    if diagnostic is not None:
        require(isinstance(diagnostic,dict) and set(diagnostic)==
                {"boundary","file","function","rule","patch"}
                and isinstance(diagnostic["boundary"],str) and bool(diagnostic["boundary"].strip())
                and all(v is None or isinstance(v,str) and bool(v.strip())
                        for k,v in diagnostic.items() if k!="boundary"),
                "NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
        # A path is a claimed location, not proof of a fix; it must be one
        # of the original registered source references.
        if diagnostic["file"] is not None:
            require(any(x.startswith("github://") and x.split("@",1)[-1].partition("/")[2]==diagnostic["file"]
                        for x in contract["task"]["evidence_refs"]),
                    "NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
    require(isinstance(material["cause"],str) and bool(material["cause"].strip())
            and material["evidence_ref"] in contract["task"]["evidence_refs"],
            "NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
    action=material["disposition"]
    require(action in {"REVALIDATE_EVIDENCE","NEW_REVISION_REQUIRED","SEPARATE_AUTHORITY_REQUIRED"},
            "NATIVE_REPAIR_DISPOSITION_INVALID")
    corrected=material["corrected_judgment"]
    if material.get("actionable") is not None:
        validate_native_recovery_handoff(material["actionable"],contract["task"]["evidence_refs"])
    if action!="REVALIDATE_EVIDENCE":
        require(corrected is None,"NATIVE_REPAIR_SCOPE_EXPANSION")
        if require_actionable:
            require(diagnostic is not None and material.get("actionable") is not None,
                    "NATIVE_RECOVERY_ACTIONABLE_READBACK_REQUIRED")
        return action,None
    require(contract["task"]["kind"]=="EVALUATE" and isinstance(corrected,dict)
            and set(corrected)=={"verdict","findings"} and corrected.get("verdict")=="PASS"
            and isinstance(corrected.get("findings"),list)
            and len(corrected["findings"])==len(contract["criteria"]),
            "NATIVE_REPAIR_CORRECTED_JUDGMENT_INVALID")
    prior={f["criterion"]:f for f in original.get("findings",[]) if isinstance(f,dict) and "criterion" in f}
    findings=corrected["findings"]
    require(all(isinstance(f,dict) and set(f)=={"criterion","verdict","reason","evidence_ref"}
                and f["verdict"]=="PASS" and isinstance(f["reason"],str) and f["reason"].strip()
                and f["evidence_ref"] in contract["task"]["evidence_refs"] for f in findings)
            and {f["criterion"] for f in findings}==set(contract["criteria"])
            and any(f["criterion"] in prior and f["verdict"]!=prior[f["criterion"]].get("verdict")
                    and f["reason"]!=prior[f["criterion"]].get("reason")
                    and f["evidence_ref"]!=prior[f["criterion"]].get("evidence_ref") for f in findings),
            "NATIVE_REPAIR_NO_MATERIAL_CORRECTION")
    return action,corrected


def native_continuation_events(policy, *, parent_required):
    """Project actual isolated-carrier context, not effect authority.

    The native carrier runs inside its exact CI run. Parent guidance is
    relevant only for the owner-declared parent/child contract. Derive event
    identities from the admitted policy, not run-specific configuration.
    """
    require(type(parent_required) is bool, "NATIVE_PROJECTION_PARENT_SCOPE_UNVERIFIED")
    modules=policy["modules"]
    selected=("ci","parent") if parent_required else ("ci",)
    # Legacy policy without a declared guidance module retains its guarded
    # fallback in the existing consumer. Never invent a missing event name.
    return tuple(modules[name]["when"] for name in selected if name in modules)


def native_repair_projection_context(receiver, eid):
    """Recover the existing verified pin and parent relationship after refusal."""
    policy=modular_policy_readback(receiver,eid)["snapshot"]["policy_payload"]
    context=receiver.sql("""SELECT jsonb_build_object(
      'declared',c.allowed->'native_parent_binding',
      'manifest',e.manifest->'native_parent_binding',
      'verified',CASE WHEN c.allowed->'native_parent_binding'='{}'::jsonb
                      THEN '{}'::jsonb
                      ELSE private.lf_native_sandbox_parent_link_v1(e.execution_id) END)
      FROM public.lf_operation_execution e
      JOIN public.lf_operation_contracts c ON c.operation_code=e.operation_code
        AND c.status='ACTIVE_ENFORCEMENT' AND c.allowed ? 'native_continuation_template'
      WHERE e.execution_id=:'eid';""",eid,"") or {}
    declared=context.get("declared")
    require(isinstance(declared,dict) and context.get("manifest")==declared
            and context.get("verified")==declared,
            "NATIVE_PROJECTION_PARENT_SCOPE_UNVERIFIED")
    return {"policy":policy,
            "authorized_events":native_continuation_events(policy,parent_required=bool(declared)),
            # A refusal does not by itself attest a reusable defect; retain
            # the existing conditional learning advice until that is resolved.
            "unresolved_guidance":("learning",)}



def repeated_failed_identity(current, prior):
    """Shared no-progress predicate for verified, failed material."""
    if not (prior and prior.get("identity_verifiable") is True
            and prior.get("outcome") in ("BLOCKED","RETURN","FAIL")
            and current.get("attempt_outcome",current.get("outcome")) in ("BLOCKED","RETURN","FAIL")):
        return False,False
    def same(key):
        value=current.get(key)
        return isinstance(value,str) and re.fullmatch(r"[0-9a-f]{64}",value) is not None and prior.get(key)==value
    return same("artifact_sha256"),same("error_sha256")


def recovery_incident(*, mandate, origin, literal, artifact_sha256, evidence_ref, observations=None):
    """Normalize any admitted incident; origin is open vocabulary, not a routing switch."""
    require(all(isinstance(v,str) and v.strip() for v in (mandate,origin,literal,evidence_ref))
            and isinstance(artifact_sha256,str) and re.fullmatch(r"[0-9a-f]{64}",artifact_sha256),
            "NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
    observed={} if observations is None else observations
    require(isinstance(observed,dict),"NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
    return {"mandate":mandate,"origin":origin,"literal":literal,"artifact_sha256":artifact_sha256,
            "error_sha256":hashlib.sha256(compact({"literal":literal,"observations":observed}).encode()).hexdigest(),
            "observations":observed,"evidence_ref":evidence_ref,"outcome":"FAIL",
            "identity_verifiable":True,"effect_authority":False}



def observed_process_failure(stderr):
    """Extract terminal process observations, without a dictionary of errors."""
    errors=re.findall(r"(?m)^.*?\b(?:ERROR|FATAL):\s*(.+)$",stderr)
    details=re.findall(r"(?m)^.*?\bDETAIL:\s*(.+)$",stderr)
    context=re.findall(r"(?m)^.*?\bCONTEXT:\s*(.+)$",stderr)
    parsed=[]
    for detail in details:
        try:
            parsed.append(json.loads(detail))
        except (TypeError,ValueError):
            parsed.append(detail)
    return {"literal":errors[-1] if errors else stderr.strip().splitlines()[-1] if stderr.strip() else "nonzero process exit",
            "details":parsed,"context":context}


def sql_emitter_candidates(source, observation):
    """Locate literal emitters in SQL dollar blocks; ambiguity stays explicit.

    Use the observed structured detail keys as discriminators, not error
    names or preselected dependencies. This is localization, not root proof.
    """
    literal=observation["literal"]
    tokens=set(re.findall(r"[A-Za-z_][A-Za-z_0-9]+",literal))
    details=set()
    for d in observation.get("details",[]):
        if isinstance(d,dict):
            details.update(d)
    candidates=[]
    # Locate the actual bounded body containing each literal occurrence.
    # Dollar delimiters are dynamically derived from source.
    blocks=list(re.finditer(r"(?s)(\$[A-Za-z_0-9]*\$)(.*?)\1",source))
    for hit in re.finditer(re.escape(literal),source):
        block=next((b for b in blocks if b.start(2)<=hit.start()<b.end(2)),None)
        if block is None:
            left=source.rfind("\n",0,hit.start())+1
            right=source.find("\n",hit.end())
            if right<0: right=len(source)
        else:
            left,right=block.start(2),block.end(2)
        body=source[left:right]
        line=source.count("\n",0,hit.start())+1
        # Prefer a literal emitter over references in commentary/test text.
        line_text=source[source.rfind("\n",0,hit.start())+1:source.find("\n",hit.end()) if "\n" in source[hit.end():] else len(source)]
        score=sum(1 for k in details if re.search(r"['\"]"+re.escape(k)+r"['\"]",body))
        refs=sorted(set(re.findall(r"\b([a-z_][a-z_0-9]*\.[a-z_][a-z_0-9]*)\b",body,re.I)))
        candidates.append({"line":line,"body_sha256":hashlib.sha256(body.encode()).hexdigest(),
                           "detail_matches":score,"literal_emitter":bool(re.search(r"\bRAISE\b",line_text,re.I)),
                           "references":refs})
    if not candidates and tokens:
        # Natural database errors may not occur literally in source. Leave
        # localization unverified; never choose a name-based guess.
        return []
    if candidates:
        best=max((int(c["literal_emitter"]),c["detail_matches"]) for c in candidates)
        candidates=[c for c in candidates if (int(c["literal_emitter"]),c["detail_matches"])==best]
    return candidates


def causal_frontier(incident, inspect):
    """Traverse actual dependency edges supplied by a competent evidence port.

    The inspector derives questions and discriminating checks from the current
    evidence, not a fixed list of incident names. The graph is open-depth.
    A code locator, missing row or semantic hypothesis alone is not a root proof.
    """
    nodes={}; active=set(); visited=set(); frontier=[]; unresolved=[]
    def walk(key):
        if key in active:
            unresolved.append({"node":key,"reason":"dependency cycle"})
            return
        if key in visited:
            return
        active.add(key)
        row=inspect(incident,key)
        require(isinstance(row,dict) and row.get("key")==key
                and row.get("state") in ("FAILED","SATISFIED","UNKNOWN")
                and isinstance(row.get("evidence_ref"),str) and row["evidence_ref"].strip()
                and type(row.get("dependencies_complete")) is bool
                and isinstance(row.get("dependencies"),list)
                and all(isinstance(d,str) and d for d in row["dependencies"]),
                "NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
        nodes[key]=row
        if row["state"]!="SATISFIED":
            for child in dict.fromkeys(row["dependencies"]):
                walk(child)
            failed_children=[d for d in row["dependencies"]
                             if nodes.get(d,{}).get("state")!="SATISFIED"]
            if row["state"]=="UNKNOWN" or not row["dependencies_complete"]:
                unresolved.append({"node":key,"reason":"causal evidence incomplete"})
            elif not failed_children:
                if (row.get("root_cause_verified") is True
                    and isinstance(row.get("falsifier_ref"),str) and row["falsifier_ref"].strip()
                    and isinstance(row.get("source_ref"),str) and row["source_ref"].strip()):
                    frontier.append(key)
                else:
                    unresolved.append({"node":key,"reason":"causal origin not verified"})
        active.remove(key)
        visited.add(key)
    walk("incident")
    return {"nodes":nodes,"minimum_frontier":frontier,"unresolved":unresolved,
            "root_cause_verified":bool(frontier) and not unresolved,
            "effect_authority":False}


def evidence_rank(kind):
    # Existing evidence precedence; ordinal, not a fabricated probability.
    return ("DIRECT","DECLARED","ANALOGY","RELATED","HISTORY").index(kind)


def investigate_frontier(incident, port):
    """Continue read-only investigation before classifying missing evidence.

    Ports discover executable, scoped probes by reference; no new store,
    paid model call, repair reservation, or copied source packet. The
    ordinal evidence precedence follows the existing SRCR search cascade,
    not uncalibrated probabilities. Each probe is consumed once per artifact.
    """
    graph=causal_frontier(incident,port.inspect)
    discover=getattr(port,"evidence_candidates",None)
    experiment=getattr(port,"experiment",None)
    limit=getattr(port,"investigation_limit",0)
    trace=[]; seen=set()
    if not callable(discover) or not callable(experiment) or not limit:
        return graph,trace
    require(type(limit) is int and limit>0,"NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
    precedence=("DIRECT","DECLARED","ANALOGY","RELATED","HISTORY")
    while not graph["root_cause_verified"] and len(trace)<limit:
        unresolved={x["node"] for x in graph["unresolved"]}
        eligible=[]
        for p in discover(incident,graph):
            require(isinstance(p,dict) and isinstance(p.get("probe_ref"),str)
                    and p["probe_ref"] and isinstance(p.get("basis_ref"),str)
                    and p["basis_ref"] and p.get("evidence_class") in precedence
                    and type(p.get("cost_rank")) is int and p["cost_rank"]>=0
                    and type(p.get("available")) is bool and type(p.get("material")) is bool
                    and type(p.get("read_only")) is bool,
                    "NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
            if p["probe_ref"] not in seen and p.get("node") in unresolved and p["available"] and p["material"] and p["read_only"]:
                eligible.append(p)
        if not eligible:
            break
        # Strongest supported evidence class first; cost then stable ref
        # breaks ties. Recompute after each observation, including rejection.
        selected=min(eligible,key=lambda p:(evidence_rank(p["evidence_class"]),p["cost_rank"],p["probe_ref"]))
        seen.add(selected["probe_ref"])
        result=experiment(incident,selected)
        require(isinstance(result,dict) and result.get("verified") is True
                and result.get("probe_ref")==selected["probe_ref"]
                and result.get("read_only") is True and result.get("production_write") is False
                and result.get("paid_model_api_calls")==0
                and isinstance(result.get("evidence_ref"),str) and result["evidence_ref"],
                "NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
        refreshed=causal_frontier(incident,port.inspect)
        trace.append({"probe_ref":selected["probe_ref"],"basis_ref":selected["basis_ref"],
                      "evidence_class":selected["evidence_class"],"evidence_ref":result["evidence_ref"],
                      "new_causal_evidence":refreshed!=graph})
        graph=refreshed
    return graph,trace


def select_repair_candidate(incident,graph,port):
    """Select a qualified source delta before consuming a material attempt.

    Providers own candidate generation and their actual oracle. Carry only
    exact artifact, delta, frontier and evidence references. No generated
    percentage, caller-granted effect or speculative mutation.
    """
    discover=getattr(port,"repair_candidates",None)
    qualify=getattr(port,"qualify_repair_candidate",None)
    options=discover(incident,graph) if callable(discover) and callable(qualify) else None
    if options is None:
        return port.plan(incident,graph),[]
    require(isinstance(options,list),"NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
    seen=set(); eligible=[]; trace=[]
    for option in options:
        require(isinstance(option,dict)
                and isinstance(option.get("candidate_ref"),str)
                and option["candidate_ref"].strip()
                and option["candidate_ref"] not in seen
                and isinstance(option.get("basis_ref"),str) and option["basis_ref"].strip()
                and option.get("evidence_class") in ("DIRECT","DECLARED","ANALOGY","RELATED","HISTORY")
                and type(option.get("cost_rank")) is int and option["cost_rank"]>=0
                and type(option.get("available")) is bool
                and type(option.get("read_only")) is bool
                and option.get("artifact_sha256")==incident["artifact_sha256"]
                and isinstance(option.get("frontier"),list)
                and set(option["frontier"])==set(graph["minimum_frontier"]),
                "NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
        seen.add(option["candidate_ref"])
        if option["available"] and option["read_only"]:
            eligible.append(option)
    for option in sorted(eligible,key=lambda o:(evidence_rank(o["evidence_class"]),o["cost_rank"],o["candidate_ref"])):
        result=qualify(incident,graph,option)
        require(isinstance(result,dict) and result.get("verified") is True
                and result.get("candidate_ref")==option["candidate_ref"]
                and result.get("artifact_sha256")==incident["artifact_sha256"]
                and result.get("read_only") is True and result.get("production_write") is False
                and result.get("paid_model_api_calls")==0
                and result.get("outcome") in ("PASS","REJECTED")
                and isinstance(result.get("evidence_ref"),str) and result["evidence_ref"].strip(),
                "NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
        trace.append({"candidate_ref":option["candidate_ref"],"basis_ref":option["basis_ref"],
                      "evidence_class":option["evidence_class"],"evidence_ref":result["evidence_ref"],
                      "outcome":result["outcome"]})
        if result["outcome"]=="PASS":
            proposal=result.get("proposal")
            require(isinstance(proposal,dict) and proposal.get("delta_ref")==option["candidate_ref"],
                    "NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
            return proposal,trace
        require(result.get("proposal") is None,"NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
    return None,trace


def recovery_stop_readback(record):
    """Project the observed incident into an actionable, nonterminal D07 handoff.

    This is not a semantic judgment, a change of acceptance or effect authority.
    A missing requirement can be legitimate, redundant, incompatible, or misapplied;
    none of those hypotheses is proven by the failure code alone.
    """
    graph=record["causal_graph"]
    incident=record["incident"]
    nodes=graph["nodes"]
    state=record["state"]
    cause_verified=graph["root_cause_verified"] is True
    frontier=[{"node":key,"source_ref":nodes[key].get("source_ref"),
               "evidence_ref":nodes[key]["evidence_ref"],
               "falsifier_ref":nodes[key].get("falsifier_ref")}
              for key in graph["minimum_frontier"]]
    pending=[{"node":gap["node"],"reason":gap["reason"],
              "source_ref":nodes.get(gap["node"],{}).get("source_ref"),
              "evidence_ref":nodes.get(gap["node"],{}).get("evidence_ref")}
             for gap in graph["unresolved"]]
    source_refs=sorted({n["source_ref"] for n in nodes.values() if n.get("source_ref")})
    evidence_refs=sorted({n["evidence_ref"] for n in nodes.values() if n.get("evidence_ref")})
    next_action=record["sufficiency"]["next_action"]
    return {
        "diagnosis":{"status":"CAUSE_VERIFIED" if cause_verified else "PROVISIONAL",
                     "observed_failure":incident.get("literal"),
                     "incident_evidence_ref":incident.get("evidence_ref"),
                     "causal_frontier":frontier,"unresolved":pending,
                     "requirement_necessity":"NOT_EVALUATED",
                     "impact":"NOT_EVALUATED"},
        "alternatives":[
            {"operator":"REUSE_OR_REPAIR_EXISTING_PATH","status":"NOT_EVALUATED",
             "test":"Trace existing invocation, consumer and independent acceptance; verify data or effect."},
            {"operator":"CORRECT_OR_NARROW_REQUIREMENT","status":"NOT_EVALUATED",
             "test":"Recover exact requirement, purpose, authority, applicability and downstream consumers; compare compatibility."},
            {"operator":"RETIRE_REDUNDANT_REQUIREMENT","status":"NOT_EVALUATED",
             "test":"Demonstrate equivalent controls and no loss of required protection; compare original and counterfactual in isolation."}],
        "recommendation":{"status":"PROVISIONAL",
                          "action":"REVIEW_CAUSE_AND_REQUIREMENT_BEFORE_SELECTING_DELTA",
                          "reason":"An unmet condition alone does not establish that the consumer, producer or condition is defective."},
        "actions":[
            {"action":"RECOVER_EXACT_REQUIREMENT_AND_CONSUMER_PATH",
             "sources":source_refs,"evidence_refs":evidence_refs,
             "expected":"Exact authority/revision, requirement, actual invocation, consumers and observed boundary."},
            {"action":"COMPARE_COMPATIBILITY_AND_ALTERNATIVES",
             "sources":source_refs,"evidence_refs":evidence_refs,
             "expected":"Evidence-backed necessity, equivalence, contradictions, blast radius and independent regression oracle; mark unknowns."},
            {"action":next_action,"sources":source_refs,"evidence_refs":evidence_refs,
             "expected":"Consume the existing recovery contract under its own authority; preserve original acceptance."}],
        "stop_reason":{"state":state,"reason":record["sufficiency"]["reason"],
                       "next_action":next_action},
        "terminal_response_allowed":False,"effect_authority":False,
        "requirement_change_authorized":False,"global_completion_attested":False}


def record_recovery_checkpoint(port,record):
    """D06 recovery exit boundary: never emit a bare nonterminal state."""
    report=recovery_stop_readback(record)
    require(report["diagnosis"]["status"] in ("CAUSE_VERIFIED","PROVISIONAL")
            and bool(report["alternatives"]) and bool(report["recommendation"]["action"])
            and bool(report["actions"]) and report["actions"][-1]["action"]==record["sufficiency"]["next_action"]
            and report["stop_reason"]["state"]==record["state"]
            and report["terminal_response_allowed"] is False
            and report["effect_authority"] is False
            and report["requirement_change_authorized"] is False,
            "NATIVE_RECOVERY_ACTIONABLE_READBACK_REQUIRED")
    record["stop_readback"]=report
    port.record(record)


def resolve_incident(incident,consumer,port,policy=None):
    """Open entry to the existing D07 budget and no-progress enforcement.

    A competent port supplies observed dependency readbacks, mandate attempt
    readback, governed reservation, patch application and terminal validation.
    Its reservation must persist before material changes. No new store, effect
    authority, caller-provided PASS or publication path is created here.
    """
    current=incident
    while True:
        graph,investigation=investigate_frontier(current,port)
        record={"incident":current,"causal_graph":graph,"effect_authority":False,
                "sufficiency":{"status":"INSUFFICIENT","reason":"ORIGINAL_ACCEPTANCE_NOT_REVALIDATED",
                  "unresolved_count":len(graph["unresolved"]),
                  "next_action":"INVESTIGATE_OR_CONSTRUCT_NATIVE_CANDIDATE"}}
        if investigation:
            record["investigation"]=investigation
        # The port is the existing admitted carrier. It must read back the
        # whole mandate, not a per-job counter or a caller's local estimate.
        history=port.attempts_readback(current["mandate"])
        if not (isinstance(history,dict) and history.get("verified") is True
                and history.get("mandate")==current["mandate"]
                and type(history.get("attempts_used")) is int and history["attempts_used"]>=0):
            # A terminal CI process can supply causal evidence before the
            # admitted mandate carrier is reachable. Never invent its budget.
            record["sufficiency"]["next_action"]="ADMIT_EXISTING_RECOVERY_MANDATE"
            record.update(state="NEEDS_MORE_EVIDENCE",attempts_readback=history,
                          authority_verified=False)
            record_recovery_checkpoint(port,record)
            return record
        budget=consumer["bounded_recovery_settings"](policy,attempts_used=history["attempts_used"])
        record["budget"]=budget
        prior=history.get("last_failure")
        if prior is not None:
            require(prior.get("mandate")==current["mandate"],"NATIVE_REPAIR_AUTHORITY_UNVERIFIED")
        if any(repeated_failed_identity(current,prior)):
            record["sufficiency"]["next_action"]="RECONCILE_REPEATED_FAILED_IDENTITY"
            record.update(state="NO_PROGRESS",enforcement="NATIVE_REPAIR_REPEATED_NO_PROGRESS")
            record_recovery_checkpoint(port,record)
            return record
        if not budget["remaining"] or not graph["root_cause_verified"]:
            record["sufficiency"]["next_action"]=("INVESTIGATE_OR_CONSTRUCT_NATIVE_CANDIDATE"
                if budget["remaining"] else "RECOVER_AUTHORIZED_BUDGET_DISPOSITION")
            record.update(state="NEEDS_MORE_EVIDENCE" if budget["remaining"] else "BUDGET_EXHAUSTED")
            record_recovery_checkpoint(port,record)
            return record
        proposal,construction=select_repair_candidate(current,graph,port)
        if construction:
            record["construction"]=construction
        # Planning is not a grant. Only the competent, read-back authority
        # may admit a material delta on this exact current artifact.
        if not (isinstance(proposal,dict) and proposal.get("authority_verified") is True
                and proposal.get("mandate")==current["mandate"]
                and proposal.get("artifact_sha256")==current["artifact_sha256"]
                and proposal.get("production_write") is False and proposal.get("paid_model_api_calls")==0
                and set(proposal.get("frontier",[]))==set(graph["minimum_frontier"])
                and isinstance(proposal.get("delta_ref"),str) and proposal["delta_ref"].strip()
                and isinstance(proposal.get("authority_ref"),str) and proposal["authority_ref"].strip()):
            record["sufficiency"]["next_action"]="CONSTRUCT_AND_QUALIFY_NATIVE_CANDIDATE"
            record.update(state="NEEDS_MORE_EVIDENCE",proposal=proposal)
            record_recovery_checkpoint(port,record)
            return record
        reserved=port.reserve(current,proposal,history)
        require(isinstance(reserved,dict) and reserved.get("verified") is True
                and reserved.get("mandate")==current["mandate"]
                and reserved.get("attempts_used")==history["attempts_used"]+1
                and reserved.get("delta_ref")==proposal["delta_ref"]
                and isinstance(reserved.get("receipt_ref"),str) and reserved["receipt_ref"],
                "NATIVE_REPAIR_CONTRACT_NOT_PINNED")
        applied=port.apply(current,proposal,reserved)
        require(isinstance(applied,dict) and applied.get("verified") is True
                and applied.get("delta_ref")==proposal["delta_ref"]
                and applied.get("production_write") is False and applied.get("paid_model_api_calls")==0
                and isinstance(applied.get("artifact_sha256"),str)
                and re.fullmatch(r"[0-9a-f]{64}",applied["artifact_sha256"])
                and applied["artifact_sha256"]!=current["artifact_sha256"],
                "NATIVE_REPAIR_NO_MATERIAL_CORRECTION")
        validation=port.revalidate(current,applied)
        require(isinstance(validation,dict) and validation.get("terminal") is True
                and validation.get("verified") is True
                and validation.get("artifact_sha256")==applied["artifact_sha256"]
                and isinstance(validation.get("evidence_ref"),str) and validation["evidence_ref"],
                "NATIVE_REPAIR_RECEIPT_NOT_PERSISTED")
        record.update(proposal=proposal,reservation=reserved,applied=applied,revalidation=validation)
        if validation.get("outcome")=="PASS":
            record["sufficiency"]={"status":"SUFFICIENT_FOR_LOCAL_ACCEPTANCE",
                "evidence_ref":validation["evidence_ref"],"artifact_sha256":validation["artifact_sha256"],
                "global_completion_attested":False,"next_action":"CONTINUE_CANONICAL_NEXT_CONTRACT"}
            record.update(state="REVALIDATED")
            port.record(record)
            # Continuation belongs to the same carrier, not an invented
            # grant. Its own acceptance gates still govern publication.
            port.continue_current(current,validation)
            return record
        successor=validation.get("incident")
        require(isinstance(successor,dict) and successor.get("mandate")==current["mandate"]
                and successor.get("artifact_sha256")==applied["artifact_sha256"]
                and successor.get("outcome") in ("FAIL","BLOCKED","RETURN")
                and successor.get("identity_verifiable") is True,
                "NATIVE_REPAIR_RECEIPT_NOT_PERSISTED")
        record["sufficiency"]["next_action"]="INVESTIGATE_REVALIDATION_FAILURE"
        record.update(state="REVALIDATION_FAILED")
        record_recovery_checkpoint(port,record)
        current=successor



def governed_migration_source(path):
    """Managed LF migration source, never a database apply permission."""
    return isinstance(path,str) and re.fullmatch(
        r"supabase/migrations/\d{14}_lf_[a-z0-9_]+\.sql",path) is not None


def recovery_source_path_allowed(path, step, branch):
    if not isinstance(path,str) or ".." in Path(path).parts:
        return False
    if path.startswith("sandbox/lf_contract_gate_test/"):
        return True
    return (governed_migration_source(path)
            and isinstance(branch,str) and bool(branch.strip()) and branch!="main"
            and step.get("governed_source_operation")=="ACTUALIZACION_DB_LF"
            and path in (step.get("source_paths") or []))


def admitted_external_recovery(receiver,eid,init,consumer,incident,adapter,prior_child=None):
    """Bind an external observation to the *existing* admitted no-effect carrier.

    The adapter is runtime code, not a payload from an incident. It provides
    semantic inspection and authorized repair/revalidation in its own sandbox.
    A process error alone cannot establish admission, a budget or write scope.
    """
    require_current(receiver,"NATIVE_HEAD_CHANGED")
    mandate=init.get("direct_mandate")
    require(isinstance(mandate,dict)
            and incident.get("mandate") in (mandate.get("mandate_sha256"),"unadmitted:"+receiver.head)
            and init.get("admission",{}).get("outcome")=="ADMITTED"
            and incident.get("effect_authority") is False,
            "NATIVE_REPAIR_AUTHORITY_UNVERIFIED")
    snapshot=modular_policy_readback(receiver,eid)
    require(snapshot==init["modular_configuration"],"NATIVE_MODULAR_POLICY_READBACK_CHANGED")
    policy=snapshot["snapshot"]["policy_payload"]
    require(policy.get("scope")=="PUBLIC_SOURCE_SANDBOX_NON_EFFECT"
            and all(policy["modules"][x]["activation"]=="DISABLED"
                    for x in ("publication","ddl","declarative_dml","effect_authority")),
            "NATIVE_ENTRY_EFFECT_MODULE_NOT_DISABLED")
    scope=receiver.sql("""SELECT coalesce((SELECT jsonb_build_object(
       'execution_id',e.execution_id,'mandate',e.manifest->'direct_mandate',
       'revision',p.pin_sha256,'verified',p.pin_sha256=public.lf_operation_revision_sha256_v1(e.operation_code),
       'source_paths',r.source_paths,'step_source_paths',c.input_required->'source_paths',
       'allowed_paths',c.input_required->'allowed_paths',
       'governed_source_operation',c.input_required->>'governed_source_operation',
       'repair_candidate',c.input_required->'repair_candidate',
       'cursor',c.step_id)
       FROM public.lf_operation_execution e
       JOIN private.lf_execution_pins_v1 p ON p.execution_id=e.execution_id AND p.pin_kind='OPERATION_REVISION'
       JOIN public.lf_operation_registry r ON r.operation_code=e.operation_code
       JOIN public.lf_operation_step_contracts c ON c.operation_code=e.operation_code
         AND c.step_id=private.lf_execution_cursor_v1(e.execution_id)->>'next_step'
         AND c.status='ACTIVE' AND c.input_required->>'kind'='BUILD_CANDIDATE'
       WHERE e.execution_id=:'eid' AND e.status='IN_PROGRESS'
       AND e.manifest->>'native_sandbox'='true' AND e.manifest->>'cost_mode'='ZERO_COST_ONLY'
       AND e.manifest->>'candidate_head_sha'=:'head' AND e.manifest->>'run_id'=:'run_id'
       AND e.manifest->'direct_mandate'=:'mandate'::jsonb),'{}'::jsonb);""",
       eid,"",run_id=receiver.run,mandate=compact(mandate))
    require(scope.get("verified") is True and scope.get("mandate")==mandate
            and scope.get("revision")==snapshot["operation_revision_sha256"]
            and isinstance(scope.get("allowed_paths"),list) and scope["allowed_paths"]
            and all(recovery_source_path_allowed(
                        p,{**scope,"source_paths":scope.get("step_source_paths")},mandate.get("branch"))
                    for p in scope["allowed_paths"]),
            "NATIVE_REPAIR_AUTHORITY_UNVERIFIED")
    migration_paths={p for p in scope["allowed_paths"] if governed_migration_source(p)}
    if migration_paths:
        require(mandate.get("branch")==getattr(receiver,"branch",None)
                and mandate.get("repository")==receiver.repo
                and migration_paths.issubset(scope.get("source_paths") or []),
                "NATIVE_REPAIR_AUTHORITY_UNVERIFIED")
    replay_candidate=getattr(adapter,"replay_candidate",None)
    require(scope.get("repair_candidate")==getattr(replay_candidate,"spec",None),
            "NATIVE_REPAIR_AUTHORITY_UNVERIFIED")
    # Verify the external terminal observation through the competent adapter
    # before reserving anything. No authority is inherited from a previous run.
    def bind_observation(raw):
        require(raw.get("mandate") in (mandate["mandate_sha256"],"unadmitted:"+receiver.head)
                and raw==recovery_incident(mandate=raw["mandate"],origin=raw["origin"],
                    literal=raw["literal"],artifact_sha256=raw["artifact_sha256"],
                    evidence_ref=raw["evidence_ref"],observations=raw["observations"]),
                "NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
        observed_path=raw.get("observations",{}).get("source_path")
        if governed_migration_source(observed_path):
            require(observed_path in migration_paths,"NATIVE_REPAIR_AUTHORITY_UNVERIFIED")
        proof=adapter.verify_incident(raw,scope)
        require(isinstance(proof,dict) and proof.get("verified") is True
                and proof.get("terminal") is True and proof.get("incident")==raw
                and proof.get("head_sha")==receiver.head and proof.get("production_write") is False,
                "NATIVE_REPAIR_AUTHORITY_UNVERIFIED")
        # The read-only external incident can be rebound only after terminal
        # provider evidence and the existing mandate have both been verified.
        # Preserve the original observation digest. No prior authority transfers.
        bound={**raw,"mandate":mandate["mandate_sha256"]}
        return bound,{**proof,"incident":bound,
                      "source_incident_sha256":hashlib.sha256(compact(raw).encode()).hexdigest()}
    incident,proof=bind_observation(incident)

    def pin(key,payload):
        require_current(receiver,"NATIVE_HEAD_CHANGED")
        rb=receiver.sql("""WITH ins AS (
          INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
          SELECT e.execution_id,'ARTIFACT',:'key',private.lf_canonical_sha256_v1(:'payload'::jsonb),
            :'payload'::jsonb,p.stage
          FROM public.lf_operation_execution e JOIN private.lf_execution_pins_v1 p
            ON p.execution_id=e.execution_id AND p.pin_kind='OPERATION_REVISION'
          WHERE e.execution_id=:'eid' AND e.status='IN_PROGRESS'
            AND e.manifest->>'native_sandbox'='true' AND e.manifest->>'cost_mode'='ZERO_COST_ONLY'
            AND e.manifest->>'candidate_head_sha'=:'head' AND e.manifest->>'run_id'=:'run_id'
            AND e.manifest->'direct_mandate'=:'mandate'::jsonb AND p.pin_sha256=:'revision'
            AND p.pin_sha256=public.lf_operation_revision_sha256_v1(e.operation_code)
            AND NOT EXISTS(SELECT 1 FROM private.lf_execution_pins_v1 x
                 WHERE x.execution_id=e.execution_id AND x.pin_key=:'key')
          RETURNING pin_sha256,pin_payload)
          SELECT coalesce((SELECT jsonb_build_object('sha256',pin_sha256,'payload',pin_payload) FROM ins),'{}'::jsonb);""",
          eid,"",key=key,payload=compact(payload),run_id=receiver.run,
          mandate=compact(mandate),revision=scope["revision"])
        require(rb.get("payload")==payload and re.fullmatch(r"[0-9a-f]{64}",rb.get("sha256","")),
                "NATIVE_REPAIR_CONTRACT_NOT_PINNED")
        # Independent read, not the INSERT RETURNING alone.
        read=receiver.sql("""SELECT coalesce((SELECT jsonb_build_object('sha256',pin_sha256,'payload',pin_payload)
           FROM private.lf_execution_pins_v1 WHERE execution_id=:'eid' AND pin_key=:'key'
             AND pin_sha256=private.lf_canonical_sha256_v1(pin_payload)),'{}'::jsonb);""",
           eid,"",key=key)
        require(read==rb,"NATIVE_REPAIR_RECEIPT_NOT_PERSISTED")
        return rb["sha256"]

    class Port:
        def __init__(self):
            self.active=None
            self.proofs={incident["artifact_sha256"]:proof}
        def inspect(self,inc,key):
            return adapter.inspect(inc,key)
        @property
        def investigation_limit(self):
            return getattr(adapter,"investigation_limit",0)
        def evidence_candidates(self,inc,graph):
            require_current(receiver,"NATIVE_HEAD_CHANGED")
            discover=getattr(adapter,"evidence_candidates",None)
            return discover(inc,graph) if callable(discover) else []
        def experiment(self,inc,probe):
            require_current(receiver,"NATIVE_HEAD_CHANGED")
            return adapter.experiment(inc,probe)
        def attempts_readback(self,mandate_sha):
            require_current(receiver,"NATIVE_HEAD_CHANGED")
            require(mandate_sha==mandate["mandate_sha256"],"NATIVE_REPAIR_AUTHORITY_UNVERIFIED")
            rb=recovery_attempts_readback(receiver,eid,[],prior_child,details=True)
            previous=rb.get("prior_recovery")
            require(previous==init.get("prior_recovery"),"ARTIFACT_CARRIER_SCOPE_UNATTESTED")
            local=receiver.sql("""SELECT coalesce((SELECT jsonb_build_object('incident',p.pin_payload->'incident',
             'resolved',EXISTS(SELECT 1 FROM private.lf_execution_pins_v1 x
               WHERE x.execution_id=p.execution_id AND x.pin_key='native-external-result:'||split_part(p.pin_key,':',2)
               AND x.pin_sha256=private.lf_canonical_sha256_v1(x.pin_payload)
               AND x.pin_payload#>>'{record,state}'='REVALIDATED'))
             FROM private.lf_execution_pins_v1 p WHERE p.execution_id=:'eid'
               AND p.pin_key LIKE 'native-external-repair:%'
               AND p.pin_sha256=private.lf_canonical_sha256_v1(p.pin_payload)
             ORDER BY p.seq DESC LIMIT 1),'{}'::jsonb);""",eid,"")
            last=local.get("incident") if not local.get("resolved") else None
            if not local and previous and not previous.get("program_transfer"):
                last=previous["proof"]["last_failures"].get("external:"+init.get("mandate_role","child"))
            return {"verified":True,"mandate":mandate_sha,
                    "attempts_used":rb["attempts_used"]+rb["inherited_attempts_used"],"last_failure":last}
        def repair_candidates(self,inc,graph):
            require_current(receiver,"NATIVE_HEAD_CHANGED")
            discover=getattr(adapter,"repair_candidates",None)
            qualify=getattr(adapter,"qualify_repair_candidate",None)
            return discover(inc,graph) if callable(discover) and callable(qualify) else None
        def qualify_repair_candidate(self,inc,graph,option):
            require_current(receiver,"NATIVE_HEAD_CHANGED")
            result=adapter.qualify_repair_candidate(inc,graph,option,scope)
            if isinstance(result,dict) and result.get("outcome")=="PASS":
                self.verify_plan_scope(inc,result.get("proposal"))
            return result
        def plan(self,inc,graph):
            return self.verify_plan_scope(inc,adapter.plan(inc,graph,scope))
        def verify_plan_scope(self,inc,plan):
            require(isinstance(plan,dict) and plan.get("authority_verified") is True
                    and plan.get("authority_ref")==scope["revision"]
                    and isinstance(plan.get("changed_paths"),list) and plan["changed_paths"]
                    and all(isinstance(p,str) and p in scope["allowed_paths"] for p in plan["changed_paths"])
                    and all(p==inc.get("observations",{}).get("source_path")
                            for p in plan["changed_paths"] if p in migration_paths)
                    and plan.get("production_write") is False,
                    "NATIVE_REPAIR_AUTHORITY_UNVERIFIED")
            return plan
        def reserve(self,inc,plan,history):
            require(self.active is None,"NATIVE_REPAIR_CONTRACT_NOT_PINNED")
            latest=self.attempts_readback(inc["mandate"])
            require(latest==history and consumer["bounded_recovery_settings"](policy,
                    attempts_used=latest["attempts_used"])["remaining"]>0,
                    "NATIVE_REPAIR_AUTHORITY_UNVERIFIED")
            verified=self.proofs.get(inc["artifact_sha256"])
            require(verified is not None and verified["incident"]==inc,"NATIVE_REPAIR_AUTHORITY_UNVERIFIED")
            payload={"incident":inc,"observation":verified,"mandate":mandate,
                     "revision":scope["revision"],"delta_ref":plan["delta_ref"],
                     "effect_authority":False,"production_write":False}
            key="native-external-repair:"+str(latest["attempts_used"]+1)
            digest=pin(key,payload)
            self.active=(key,digest)
            now=self.attempts_readback(inc["mandate"])
            require(now["attempts_used"]==latest["attempts_used"]+1,"NATIVE_REPAIR_CONTRACT_NOT_PINNED")
            return {"verified":True,"mandate":inc["mandate"],"attempts_used":now["attempts_used"],
                    "delta_ref":plan["delta_ref"],"receipt_ref":"pg17://"+eid+"/receipt/"+digest}
        def apply(self,inc,plan,reservation):
            require_current(receiver,"NATIVE_HEAD_CHANGED")
            require(self.active is not None and reservation["receipt_ref"].endswith(self.active[1]),
                    "NATIVE_REPAIR_CONTRACT_NOT_PINNED")
            applied=adapter.apply(inc,plan,reservation)
            require(isinstance(applied,dict) and applied.get("changed_paths")==plan["changed_paths"],
                    "NATIVE_CANDIDATE_PATH_SCOPE_INVALID")
            return applied
        def revalidate(self,inc,applied):
            result=adapter.revalidate(inc,applied)
            if result.get("outcome")!="PASS" and isinstance(result.get("incident"),dict):
                next_inc,p=bind_observation(result["incident"])
                self.proofs[next_inc["artifact_sha256"]]=p
                result={**result,"incident":next_inc}
            return result
        def record(self,record):
            if self.active is not None:
                key,digest=self.active
                evidence={"error_sha256":record["incident"]["error_sha256"],
                    "artifact_sha256":record["incident"]["artifact_sha256"],
                    "causal_boundary":{"state":"CAUSE_REPORTED",
                        "root_cause_verified":record["causal_graph"]["root_cause_verified"]},
                    "minimum_boundary":record["causal_graph"]["minimum_frontier"],
                    "revalidation":record.get("revalidation"),"learning_promoted":False,
                    "effect_authority":False}
                ref="pg17://"+eid+"/receipt/"+digest
                # Existing Learning Engine candidate surface; no EKB promotion.
                learning=consumer["prepare_learning"]({"state":"JUDGMENT_CONSISTENT","verdict":"FAIL",
                      "recovery_evidence":evidence},ref)
                record["learning_preparation"]=learning
                # Preserve the existing 24 KB pin envelope. The full graph and
                # learning contract travel through the carrier's result port;
                # the append-only pin stores identity, exact digests and refs.
                material_sha=hashlib.sha256(compact(record).encode()).hexdigest()
                validation=record.get("revalidation",{})
                projected={"state":record["state"],"material_sha256":material_sha,
                           "error_sha256":record["incident"]["error_sha256"],
                           "artifact_sha256":record["incident"]["artifact_sha256"],
                           "graph_sha256":hashlib.sha256(compact(record["causal_graph"]).encode()).hexdigest(),
                           "revalidation":{k:validation.get(k) for k in ("terminal","verified","outcome","artifact_sha256","evidence_ref")},
                           "learning":{"phase":learning["phase"],
                                       "input_sha256":hashlib.sha256(compact(learning["input"]).encode()).hexdigest(),
                                       "contract_sha256":hashlib.sha256(compact(learning).encode()).hexdigest(),
                                       "status":"CANDIDATE_ONLY","evidence_ref":ref},
                           "effect_authority":False}
                record["receipt_ref"]="pg17://"+eid+"/receipt/"+pin(
                    "native-external-result:"+key.partition(":")[2],
                    {"reservation_sha256":digest,"record":projected,"effect_authority":False})
                self.active=None
            adapter.record(record)
        def continue_current(self,inc,validation):
            require_current(receiver,"NATIVE_HEAD_CHANGED")
            adapter.continue_current(inc,validation)
    return resolve_incident(incident,consumer,Port(),policy)


def receive_external_incident(incident, *, observer=None, admitted=None):
    """One entry for external producers. A verified carrier is optional for
    observation but indispensable for automatic material repair.

    admitted is runtime dependency injection by the existing carrier, not a
    field interpreted from the failure text or the public incident payload.
    """
    if admitted is None:
        require(observer is not None,"NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
        return resolve_incident(incident,{},observer)
    return admitted_external_recovery(admitted["receiver"],admitted["execution_id"],
        admitted["init"],admitted["consumer"],incident,admitted["adapter"],
        admitted.get("prior_child"))


def resolve_refusal(receiver,native_dispatch,consumer,handoff,settled,original,entry):
    """Consume a new, refusal-bound recovery contract before a legal retry."""
    b=handoff["binding"]
    rb=repair_readback(receiver,b)
    require(rb and rb.get("code")==settled.get("code")
            and settled.get("state")=="BLOCKED" and settled.get("dispatch_id")==b["dispatch_id"]
            and settled.get("contract_pin_sha256")==b["contract_pin_sha256"],
            "NATIVE_REPAIR_AUTHORITY_UNVERIFIED")
    # Read the previous recorded attempt for this exact cursor, not the mutable
    # current step row or a new build SHA. This ledger is run-local in PG17.
    prior=rb.get("prior_attempt") or entry.get("prior_revision_attempt") or {}
    repeated_artifact,repeated_error=repeated_failed_identity(rb,prior)
    if repeated_artifact or repeated_error:
        entry["recovery_block"]={"code":"BLOCKED_NO_PROGRESS",
            "enforcement":"NATIVE_REPAIR_REPEATED_NO_PROGRESS",
            "execution_id":b["execution_id"],"step_id":b["cursor_step"],
            "attempt_id":rb["attempt_id"],"prior_attempt_id":prior["attempt_id"],
            "artifact_sha256":rb.get("artifact_sha256"),"error_sha256":rb.get("error_sha256"),
            "refusal":rb,"repeated_artifact":bool(repeated_artifact),"repeated_error":bool(repeated_error),
            "action":"NO_AUTOMATIC_RETRY","effect_authority":False,
            "recovery_evidence":{"error_sha256":rb.get("error_sha256"),
              "artifact_sha256":rb.get("artifact_sha256"),
              "causal_boundary":{"state":"RECORDER_REFUSAL_OBSERVED","step_id":b["cursor_step"],
                                 "code":rb["code"],"root_cause_verified":False},
              "file":None,"function":None,"rule":"NATIVE_REPAIR_REPEATED_NO_PROGRESS",
              "minimum_boundary":"same recorded failed artifact or error at this cursor",
              "proposed_patch":None,"patch_applied":False,
              "action":"NO_AUTOMATIC_RETRY","revalidation":"NOT_PERFORMED",
              "learning_promoted":False,"effect_authority":False}}
        entry["recovery_block"]["stop_readback"]={
            "diagnosis":{"status":"PROVISIONAL","observed_failure":rb["code"],
                         "causal_origin_verified":False,"requirement_necessity":"NOT_EVALUATED"},
            "alternatives":[{"operator":"RECONCILE_EXISTING_FAILURE_IDENTITY","status":"NOT_EVALUATED"},
                            {"operator":"REVIEW_REQUIREMENT_OR_REPAIR_SCOPE","status":"NOT_EVALUATED"}],
            "recommendation":{"status":"PROVISIONAL","action":"INVESTIGATE_WITHOUT_REPEATING_FAILED_IDENTITY"},
            "actions":[{"action":"COMPARE_PRIOR_AND_CURRENT_FAILURE_READBACK",
                        "expected":"Find a material causal or evidence difference; no automatic retry.",
                        "contract_pin_sha256":b["contract_pin_sha256"]},
                       {"action":"RECOVER_REQUIREMENT_AND_AUTHORIZED_NEXT_CONTRACT",
                        "expected":"Compare necessity, compatibility, alternatives and authority; preserve original acceptance.",
                        "contract_pin_sha256":b["contract_pin_sha256"]}],
            "stop_reason":{"state":"NO_PROGRESS","reason":"NATIVE_REPAIR_REPEATED_NO_PROGRESS"},
            "terminal_response_allowed":False,"effect_authority":False,
            "requirement_change_authorized":False}
        raise RuntimeError("BLOCKED_NO_PROGRESS:NATIVE_REPAIR_REPEATED_NO_PROGRESS")
    history=entry.setdefault("repairs",[])
    require(not any(r["refusal"]["output_sha256"]==rb["output_sha256"]
                    and r["refusal"]["block_sha256"]==rb["block_sha256"] for r in history),
            "NATIVE_REPAIR_REPEATED_NO_PROGRESS")
    contract=consumer["_continuation"]("RESOLVE_CAUSE_REUSE_AND_RESUBMIT",
       "Analiza la negativa exacta y su causa. Usa únicamente las fuentes fijadas. "
       "Recorre desde la observación hasta el emisor exacto, sus dependencias reales, "
       "el origen falsado y la frontera mínima reparable; la profundidad es abierta. "
       "Distingue cada dependencia comprobada, desconocida o fallida y no conviertas "
       "una ausencia de autoridad en defecto de código. "
       "REVALIDATE_EVIDENCE solo si demuestras un error de lectura o juicio con otra referencia "
       "exacta ya registrada del mismo contenido inmutable; cambiar solo el texto no basta. "
       "Un defecto real de código exige NEW_REVISION_REQUIRED, "
       "sin mutar el head activo ni cambiar el juicio para aprobar. Si falta autoridad, "
       "SEPARATE_AUTHORITY_REQUIRED. Entrega frontera causal mínima, archivo, función, regla y parche "
       "propuesto con fuente registrada; usa null si no es verificable. Aplica NO_LITERAL_RETRY_ON_ROUTE_BLOCK "
       "y SCHEMA_SIGNATURE_PRECHECK; si cambia material normativo exige el Bootstrap Parity aplicable "
       "del PG17 vigente, sin sustituir su recibo. No declares independencia ni cierre del mandato padre. "
       "Si la disposición exige nueva revisión o autoridad separada, responde también actionable: "
       "diagnóstico provisional o reportado con evidencia registrada, revisión de necesidad, redundancia, contradicción, compatibilidad e impacto, "
       "alternativas contrastadas, recomendación, acciones concretas ordenadas y motivo exacto. "
       "Explicita UNKNOWN donde no hay evidencia; no autorices cambios de exigencia ni efectos. ",
       "Causa y evidencia verificables, disposición explícita y corrección material cuando corresponda.",
       **native_repair_projection_context(receiver,b["execution_id"]))
    contract.update(execution_id=b["execution_id"],step_id=b["cursor_step"],
                    original_contract_pin_sha256=b["contract_pin_sha256"],refusal=rb,
                    original_judgment=original,original_response_ref=entry.get("native_response_ref"),
                    registered_evidence_refs=handoff["task"]["contract"]["task"]["evidence_refs"])
    rbinding={**b,"repair_refusal_id":rb["refusal_id"]}
    pinned=pin_repair(receiver,rbinding,repair_key(rbinding),contract)
    require(pinned.get("payload")==contract and re.fullmatch(r"[0-9a-f]{64}",pinned.get("sha256","")),
            "NATIVE_REPAIR_CONTRACT_NOT_PINNED")
    rbinding["repair_pin_sha256"]=pinned["sha256"]
    row={"binding":rbinding,"contract":contract,"refusal":rb,"state":"ISSUED_NOT_CONSUMED",
         "failed_settlement":settled,"original_response_ref":entry.get("native_response_ref")}
    history.append(row)
    task={**handoff["task"],"repair_contract":contract}
    request={**handoff,"binding":rbinding,"task":task,"reply_format":{
      "disposition":"REVALIDATE_EVIDENCE | NEW_REVISION_REQUIRED | SEPARATE_AUTHORITY_REQUIRED",
      "cause":"actual cause and evidence","evidence_ref":"exact registered ref",
      "diagnostic":{"boundary":"minimum evidenced causal boundary","file":"registered path or null",
          "function":"observed function or null","rule":"observed rule or null","patch":"proposed repair or null"},
      "actionable":{"diagnosis_status":"PROVISIONAL | REPORTED_WITH_REGISTERED_EVIDENCE",
          "requirement_review":{k:{"status":"UNKNOWN | REPORTED | NOT_APPLICABLE_WITH_PROOF",
            "reason":"observed reasoning or exact gap","evidence_refs":["registered ref if applicable"]}
            for k in ("necessity","redundancy","contradiction","compatibility","impact")},
          "alternatives":[{"id":"distinct option","assessment":"UNKNOWN | VIABLE_REPORTED | REJECTED_REPORTED",
            "reason":"comparison or gap","evidence_refs":[]}],
          "recommendation":{"alternative_id":"one option","reason":"grounded recommendation","evidence_refs":[]},
          "actions":[{"action":"concrete next action","expected":"observable result",
            "authority_required":"competent route or read-only","evidence_refs":[]}],
          "stop_reason":"exact impediment"},
      "corrected_judgment":"full original judgment shape or null"}}
    answer=native_dispatch(request)
    verify_repair_request(receiver,rbinding,task)
    action,corrected=repair_disposition(answer["material"],original,handoff["task"]["contract"],require_actionable=True)
    corrected_sha=receiver.sql("SELECT to_jsonb(private.lf_canonical_sha256_v1(:\'answer\'::jsonb));",
      b["execution_id"],b["cursor_step"],answer=compact(corrected)) if corrected is not None else None
    diagnostic=answer["material"].get("diagnostic") or {}
    receipt={"repair_pin_sha256":pinned["sha256"],"refusal_id":rb["refusal_id"],
             "error_sha256":rb.get("error_sha256"),"artifact_sha256":rb.get("artifact_sha256"),
             "recovery_evidence":{"error_sha256":rb.get("error_sha256"),
                "artifact_sha256":rb.get("artifact_sha256"),
                "causal_boundary":{"state":"CAUSE_REPORTED","code":rb["code"],
                   "step_id":b["cursor_step"],"reported_cause":answer["material"]["cause"],
                   "root_cause_verified":False},
                "evidence_ref":answer["material"]["evidence_ref"],
                "file":diagnostic.get("file"),"function":diagnostic.get("function"),
                "rule":diagnostic.get("rule") or rb["code"],
                "minimum_boundary":diagnostic.get("boundary"),"proposed_patch":diagnostic.get("patch"),
                "patch_applied":False,"action":action,"revalidation":"NOT_YET_RECORDED",
                "learning_promoted":False,"effect_authority":False},
      "corrected_judgment_sha256":corrected_sha,
      "attempt_id":rb["attempt_id"],"disposition":action,"response_ref":answer["response_ref"],
      "response_sha256":answer["material_sha256"],"effect_authority":False}
    if answer["material"].get("actionable") is not None:
        receipt["stop_readback"]={**answer["material"]["actionable"],
            "semantic_independence_attested":False,"terminal_response_allowed":False,
            "requirement_change_authorized":False,"effect_authority":False}
    readback=pin_repair(receiver,rbinding,"native-repair-consumed:"+str(b["dispatch_id"])+":"+str(rb["refusal_id"]),receipt)
    require(readback.get("payload")==receipt and re.fullmatch(r"[0-9a-f]{64}",readback.get("sha256","")),
            "NATIVE_REPAIR_RECEIPT_NOT_PERSISTED")
    row.update(state="CONSUMED",receipt=receipt,receipt_sha256=readback["sha256"])
    print("NATIVE_REPAIR_CONTRACT_CONSUMED="+compact(receipt),flush=True)
    require(action=="REVALIDATE_EVIDENCE","NATIVE_REPAIR_REQUIRES_GOVERNED_HANDOFF:"+action)
    # The existing recorder validates the corrected evidence again; no PASS is manufactured.
    return {"material":corrected,"response_ref":answer["response_ref"],
            "repair_receipt":receipt,"repair_receipt_sha256":readback["sha256"]}


def claim_notice(receiver, public, posted, code, canonical_body, *, rejected_id=None, retry_remaining=1):
    require_current(receiver,"NATIVE_HEAD_CHANGED")
    material={"code":code,"binding":public["binding"],"request_comment_id":posted["id"],
              "response_comment_id":rejected_id,"retry_remaining":retry_remaining,
              "effect_authority":False}
    evaluation=public["binding"]["phase"]=="EVALUATE"
    if retry_remaining:
        if evaluation:
            material["material_max_chars"]=receiver.MATERIAL_MAX_CHARS
            material["response_max_chars"]=receiver.RESPONSE_MAX_CHARS
            material["instruction"]="Use native_response.py build and format_response on the exact live request and actual evaluation; never hash raw material bytes."
        else:
            material["response_body"]=canonical_body
            material["instruction"]="Send the exact native_response.py response_body as the authenticated owner; never hand-build hashes."
    prefix="LF_NATIVE_EVALUATION_TRANSPORT_V1\n" if evaluation else "LF_NATIVE_CLAIM_TRANSPORT_V1\n"
    body=prefix+compact(material)
    receipt=receiver.gh(f"repos/{receiver.repo}/issues/{receiver.issue}/comments",
                        "--method","POST","-f","body="+body)
    require(receipt.get("body")==body and receipt.get("user",{}).get("login")=="github-actions[bot]",
            "NATIVE_CLAIM_NOTICE_UNVERIFIED")
    print("NATIVE_CLAIM_TRANSPORT="+compact({**material,"notice_comment_id":receipt["id"]}),flush=True)
    return receipt


def collect_claim_responses(receiver, public, posted, owner, canonical, canonical_body, helper, state, comments):
    """A correlated invalid owner response receives one bounded corrective retry."""
    binding=public["binding"]
    matches=[]
    for c in sorted(comments,key=lambda item:item.get("id",0)):
        code=(helper["inspect_evaluation_response"](c,binding,posted["id"],owner,receiver)
              if canonical is None else helper["inspect_claim_response"](c,binding,posted["id"],owner,canonical,receiver))
        if code is None:
            continue
        cid=c["id"]
        if code=="ACCEPTED":
            answer=canonical if canonical is not None else receiver.response_material(c,binding,posted["id"],owner)
            require(answer is not None,"NATIVE_EVALUATION_RESPONSE_READBACK_UNVERIFIED")
            matches.append((c,answer))
            continue
        if cid in state["rejected_ids"]:
            continue
        state["rejected_ids"].add(cid)
        if code in {"CLAIM_RESPONSE_REJECTED_AUTHOR_MISMATCH","EVALUATION_RESPONSE_REJECTED_AUTHOR_MISMATCH"}:
            # An untrusted author must not exhaust the owner's retry allowance.
            print("NATIVE_CLAIM_TRANSPORT="+compact({"code":code,"binding":binding,
                  "request_comment_id":posted["id"],"response_comment_id":cid,
                  "retry_allowed":False,"effect_authority":False}),flush=True)
            continue
        state["owner_rejections"]+=1
        remaining=max(0,2-state["owner_rejections"])
        claim_notice(receiver,public,posted,code,canonical_body,rejected_id=cid,
                     retry_remaining=remaining)
        exhausted="NATIVE_EVALUATION_RESPONSE_RETRY_EXHAUSTED" if canonical is None else "NATIVE_CLAIM_RESPONSE_RETRY_EXHAUSTED"
        require(remaining>0,exhausted+":"+code)
    return matches


def poll_native_comments(receiver, deadline):
    """Retry only transient, read-only polling failures; never replay a POST."""
    delays=(1,2)
    for attempt in range(len(delays)+1):
        if time.monotonic()>=deadline:
            raise RuntimeError("NATIVE_RESPONSE_TIMEOUT_NONTERMINAL")
        require_current(receiver,"NATIVE_HEAD_CHANGED")
        try:
            return receiver.comments()
        except RuntimeError as exc:
            if str(exc) not in {
                "NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:502",
                "NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:503",
                "NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:504",
            } or attempt>=len(delays) or time.monotonic()+delays[attempt]>=deadline:
                raise
            print("NATIVE_COMMENT_READ_TRANSIENT_RETRY="+compact({
                "code":str(exc),"retry":attempt+1,"effect_authority":False}),flush=True)
            time.sleep(delays[attempt])


class NativeClaimQualificationPending(RuntimeError):
    """Explicit CI qualification stop, never a live response or completion."""
    def __init__(self, evidence):
        super().__init__("NATIVE_CLAIM_QUALIFICATION_PENDING")
        self.evidence=evidence


def _is_claim_qualification_pending(exc):
    """Stable identity across independent runpy loads of this runner."""
    return (exc.__class__.__name__=="NativeClaimQualificationPending"
            and str(exc)=="NATIVE_CLAIM_QUALIFICATION_PENDING"
            and isinstance(getattr(exc,"evidence",None),dict))


def verify_native_tracking_issue(receiver):
    """Read-only check of the actual transport destination; no claim or admission."""
    issue=receiver.gh(f"repos/{receiver.repo}/issues/{receiver.issue}")
    owner=receiver.gh(f"repos/{receiver.repo}")["owner"]["id"]
    authorized=(issue.get("state")=="open" and issue.get("pull_request") is None
                and issue.get("user",{}).get("id")==owner)
    require(authorized,"NATIVE_TRACKING_ISSUE_NOT_AUTHORIZED")
    return owner


def native_wait_policy():
    """The carrier's transport budget is separate from material D07 repair."""
    window=int(os.environ.get("LF_NATIVE_RESPONSE_TIMEOUT","150"))
    windows=int(os.environ.get("LF_NATIVE_RESPONSE_WINDOWS","1"))
    ttl=int(os.environ.get("LF_NATIVE_LEASE_TTL","240"))
    hard=os.environ.get("LF_NATIVE_CARRIER_DEADLINE_MONOTONIC")
    hard=int(hard) if hard is not None else None
    require(1<=window<=180 and 1<=windows<=3 and window+30<=ttl<=3600
            and (hard is None or hard>0),"NATIVE_WAIT_POLICY_INVALID")
    # Retain time for settlement, checkpoint and artifact export.
    return {"window":window,"windows":windows,"ttl":ttl,
            "wait_limit":hard-45 if hard is not None else None,"hard_limit":hard}


def renew_native_wait_lease(receiver,binding,ttl):
    """Renew only a still-live, exact pinned sandbox claim using the existing lease API.

    Lock execution and dispatch before invoking the lease function. Roll back
    if renewal changed the fence (expiry between the guarded read and write).
    No new claim, dispatch, contract, material attempt or effect is authorized.
    """
    rb=receiver.sql(r"""BEGIN;
      WITH locked AS MATERIALIZED (
        SELECT e.execution_id,d.claimed_by FROM public.lf_operation_execution e
        JOIN private.lf_harness_dispatch_v1 d USING(execution_id)
        JOIN private.lf_execution_pins_v1 p ON p.execution_id=e.execution_id
          AND p.pin_key='native-contract:'||d.dispatch_id
        WHERE e.execution_id=:'eid' AND d.dispatch_id=:'did'::bigint
          AND d.cursor_step=:'cursor' AND d.status='CLAIMED' AND e.status='IN_PROGRESS'
          AND e.lease_owner=d.claimed_by AND e.lease_fence=:'fence'::bigint
          AND e.lease_expires_at>clock_timestamp()
          AND e.manifest->>'native_sandbox'='true' AND e.manifest->>'cost_mode'='ZERO_COST_ONLY'
          AND e.manifest->>'candidate_head_sha'=:'head' AND e.manifest->>'run_id'=:'run_id'
          AND p.pin_sha256=:'pin' AND p.pin_sha256=private.lf_canonical_sha256_v1(p.pin_payload)
          AND p.pin_payload->>'dispatch_claim_sha256'=:'claim_sha'
        FOR UPDATE OF e,d
      ), renewed AS MATERIALIZED (
        SELECT public.fn_lf_operation_acquire_lease_v1(execution_id,claimed_by,:'ttl'::int,execution_id) AS result,
               claimed_by FROM locked
      )
      SELECT coalesce((SELECT result FROM renewed),'{}'::jsonb) AS renewal,
        coalesce((SELECT result->>'result'='LEASE_ACQUIRED'
          AND result->>'execution_id'=:'eid'
          AND result->>'lease_owner'=claimed_by
          AND (result->>'lease_fence')::bigint=:'fence'::bigint FROM renewed),false) AS renewal_ok \gset
      \if :renewal_ok
        COMMIT;
        SELECT :'renewal'::jsonb;
      \else
        ROLLBACK;
        SELECT '{}'::jsonb;
      \endif
      """,binding["execution_id"],binding["cursor_step"],did=str(binding["dispatch_id"]),
        fence=str(binding["lease_fence"]),pin=binding["contract_pin_sha256"],
        claim_sha=binding["dispatch_claim_sha256"],run_id=receiver.run,ttl=str(ttl))
    require(rb.get("result")=="LEASE_ACQUIRED" and rb.get("execution_id")==binding["execution_id"]
            and rb.get("lease_fence")==binding["lease_fence"] and bool(rb.get("lease_owner"))
            and bool(rb.get("lease_expires_at")),"NATIVE_WAIT_BINDING_NO_LONGER_VALID")
    print("LF_NATIVE_WAIT_LEASE_RENEWED="+compact({"binding":binding,"lease_fence":rb["lease_fence"],
          "lease_expires_at":rb["lease_expires_at"],"effect_authority":False}),flush=True)


class NativeResponseWaitPending(RuntimeError):
    """A transport wait can suspend a local carrier but cannot close the mandate."""
    def __init__(self,reason,evidence):
        super().__init__(reason)
        self.wait_evidence=evidence


def await_native_response(receiver,public,posted,owner,canonical,canonical_body,helper,state,started,policy):
    binding=public["binding"]
    wait_started=time.monotonic()
    polls=0
    opened=0
    def pending(reason):
        return NativeResponseWaitPending(reason,{"binding":binding,"request_comment_id":posted["id"],
            "windows_opened":opened,"max_windows":policy["windows"],"window_seconds":policy["window"],
            "polls":polls,"elapsed_ms":round((time.monotonic()-wait_started)*1000),
            "repair_attempts_charged":0,"effect_authority":False,"terminal_response_allowed":False,
            "next_action":"RECONCILE_LIVE_BINDING_OR_REENTER_AUTHORIZED_NATIVE_CARRIER"})
    for index in range(policy["windows"]):
        now=time.monotonic()
        deadline=min(now+policy["window"],policy["wait_limit"]) if policy["wait_limit"] is not None else now+policy["window"]
        if now>=deadline:
            break
        try:
            if index or binding["phase"]=="EVALUATE":
                require_current(receiver,"NATIVE_HEAD_CHANGED")
                require(verify_native_tracking_issue(receiver)==owner,"NATIVE_TRACKING_ISSUE_NOT_AUTHORIZED")
                if binding["phase"]=="CLAIM":
                    offer=receiver.sql("SELECT private.lf_native_sandbox_offer_v1(:'eid');",
                        binding["execution_id"],binding["cursor_step"])
                    require(offer.get("state")=="OPEN" and offer.get("offer_sha256")==binding["offer_sha256"]
                            and offer.get("offer",{}).get("dispatch_id")==binding["dispatch_id"]
                            and offer["offer"].get("status")=="QUEUED","NATIVE_WAIT_BINDING_NO_LONGER_VALID")
                else:
                    ttl=policy["ttl"]
                    if policy["hard_limit"] is not None:
                        ttl=min(ttl,int(policy["hard_limit"]-time.monotonic()))
                    if ttl<5:
                        break
                    renew_native_wait_lease(receiver,binding,ttl)
        except RuntimeError as exc:
            if str(exc)=="NATIVE_WAIT_BINDING_NO_LONGER_VALID":
                raise pending(str(exc)) from exc
            raise
        opened+=1
        print("LF_NATIVE_RESPONSE_WINDOW="+compact({"binding":binding,"request_comment_id":posted["id"],
              "window":opened,"max_windows":policy["windows"],"seconds":max(0,round(deadline-time.monotonic())),
              "repair_attempts_charged":0,"effect_authority":False}),flush=True)
        while time.monotonic()<deadline:
            polls+=1
            try:
                comments=poll_native_comments(receiver,deadline)
            except RuntimeError as exc:
                if str(exc)=="NATIVE_RESPONSE_TIMEOUT_NONTERMINAL":
                    break
                raise
            matches=collect_claim_responses(receiver,public,posted,owner,canonical,canonical_body,helper,state,comments)
            require(len(matches)<=1,"NATIVE_RESPONSE_AMBIGUOUS")
            if matches:
                if time.monotonic()>=deadline:
                    break
                c,a=matches[0]
                require_current(receiver,"NATIVE_HEAD_CHANGED")
                result=json.loads(a["material"])
                require(isinstance(result,dict),"NATIVE_RESPONSE_OBJECT_REQUIRED")
                print("LF_NATIVE_EXCHANGE_TIMING="+compact({
                    "phase":binding["phase"],"dispatch_id":binding["dispatch_id"],
                    "elapsed_ms":round((time.monotonic()-started)*1000),
                    "response_window_ms":round((time.monotonic()-wait_started)*1000),
                    "polls":polls,"windows_opened":opened,"effect_authority":False}),flush=True)
                return {"material":result,"response_ref":f"github://{receiver.repo}/issues/comments/{c['id']}",
                        "request_comment_id":posted["id"],"response_comment_id":c["id"],
                        "owner_id":owner,"material_sha256":a["material_sha256"]}
            remaining=deadline-time.monotonic()
            if remaining>0:
                time.sleep(min(2,remaining))
    if state["owner_rejections"]:
        raise pending("NATIVE_CLAIM_RESPONSE_RETRY_TIMEOUT_NONTERMINAL" if canonical is not None
                      else "NATIVE_EVALUATION_RESPONSE_RETRY_TIMEOUT_NONTERMINAL")
    raise pending("NATIVE_RESPONSE_TIMEOUT_NONTERMINAL")


def exchange(receiver,cp):
    started=time.monotonic()
    policy=native_wait_policy()
    require(cp.get("schema_version")=="LF_HARNESS_NATIVE_OPERATIONAL_HANDOFF_V1"
            and cp.get("effect_authority") is False,"NATIVE_HANDOFF_INVALID")
    require_current(receiver,"NATIVE_HANDOFF_INVALID")
    owner=verify_native_tracking_issue(receiver)
    binding=cp["binding"]
    require(binding["head_sha"]==receiver.head and binding["run_id"]==receiver.run
            and binding["event_sha"]==receiver.event_sha,"NATIVE_EVENT_CHANGED")
    if "mandate_sha256" in binding or "parent_execution_id" in binding:
        scope=receiver.sql("""SELECT coalesce((SELECT jsonb_build_object(
          'mandate_sha256',e.manifest#>>'{direct_mandate,mandate_sha256}',
          'parent_execution_id',CASE WHEN e.manifest->'native_parent_binding'='{}'::jsonb
            THEN e.execution_id ELSE private.lf_native_sandbox_parent_link_v1(e.execution_id)->>'parent_execution_id' END)
          FROM public.lf_operation_execution e
          JOIN private.lf_execution_pins_v1 p ON p.execution_id=e.execution_id AND p.pin_kind='OPERATION_REVISION'
          WHERE e.execution_id=:'eid' AND e.status='IN_PROGRESS'
            AND e.manifest->>'native_sandbox'='true' AND e.manifest->>'cost_mode'='ZERO_COST_ONLY'
            AND e.manifest->>'candidate_head_sha'=:'head' AND e.manifest->>'run_id'=:'run_id'
            AND e.manifest#>>'{direct_mandate,scope}'='PUBLIC_SOURCE_SANDBOX_NON_EFFECT'
            AND p.pin_sha256=public.lf_operation_revision_sha256_v1(e.operation_code)),'{}'::jsonb);""",
          binding["execution_id"],binding["cursor_step"],run_id=receiver.run)
        require(scope=={k:binding.get(k) for k in ("mandate_sha256","parent_execution_id")}
                and re.fullmatch(r"[0-9a-f]{64}",scope.get("mandate_sha256") or "")
                and bool(scope.get("parent_execution_id")),
                "NATIVE_PROJECTION_PARENT_SCOPE_UNVERIFIED")
    if binding["phase"]=="EVALUATE":
        verified=receiver.sql("""SELECT coalesce((SELECT jsonb_build_object('valid',true,'contract',private.lf_native_sandbox_contract_readback_v1(e.execution_id,d.dispatch_id))
          FROM private.lf_harness_dispatch_v1 d JOIN public.lf_operation_execution e USING(execution_id)
          JOIN private.lf_execution_pins_v1 p ON p.execution_id=e.execution_id AND p.pin_key='native-contract:'||d.dispatch_id
          WHERE e.execution_id=:'eid' AND d.dispatch_id=:'did'::bigint AND d.cursor_step=:'cursor'
          AND d.status='CLAIMED' AND e.lease_owner=d.claimed_by AND e.lease_fence=:'fence'::bigint
          AND e.lease_expires_at>clock_timestamp() AND e.status='IN_PROGRESS'
          AND p.pin_sha256=:'pin' AND p.pin_sha256=private.lf_canonical_sha256_v1(p.pin_payload)
          AND p.pin_payload->>'dispatch_claim_sha256'=:'claim_sha'
          AND e.manifest->>'candidate_head_sha'=:'head' AND e.manifest->>'run_id'=:'run_id'),'{}'::jsonb);""",
          binding["execution_id"],binding["cursor_step"],did=str(binding["dispatch_id"]),fence=str(binding["lease_fence"]),
          pin=binding["contract_pin_sha256"],claim_sha=binding["dispatch_claim_sha256"],run_id=receiver.run)
        require(verified.get("valid") is True and verified.get("contract")==cp["task"]["contract"],
                "NATIVE_CONTRACT_CLAIM_READBACK_REQUIRED")
        if "repair_refusal_id" in binding or "repair_pin_sha256" in binding:
            verify_repair_request(receiver,binding,cp["task"])
    elif binding["phase"]=="CLAIM":
        offer=receiver.sql("SELECT private.lf_native_sandbox_offer_v1(:'eid');",binding["execution_id"],binding["cursor_step"])
        require(offer.get("state")=="OPEN" and offer.get("offer_sha256")==binding["offer_sha256"]
                and offer["offer"]["dispatch_id"]==binding["dispatch_id"],"NATIVE_OFFER_READBACK_REQUIRED")
    else:
        raise RuntimeError("NATIVE_PHASE_INVALID")
    for c in receiver.comments():
        if c.get("user",{}).get("login")=="github-actions[bot]" and c.get("body","").startswith(receiver.REQUEST):
            try: previous=json.loads(c["body"][len(receiver.REQUEST):])
            except ValueError: continue
            require(previous.get("binding")!=binding,"NATIVE_HANDOFF_ALREADY_PUBLISHED")
    require(policy["wait_limit"] is None or time.monotonic()<policy["wait_limit"],
            "NATIVE_RESPONSE_TIMEOUT_NONTERMINAL")
    # The exact offer/contract and duplicate-publication checks above, not a
    # wall-clock delay, authorize publication. Recheck the HEAD before POST.
    require_current(receiver,"NATIVE_HEAD_CHANGED")
    public={"binding":binding,"phase":binding["phase"],"task":cp["task"],"effect_authority":False,
            "sandbox":True,"reply_format":cp["reply_format"]}
    body=receiver.REQUEST+compact(public)
    posted=receiver.gh(f"repos/{receiver.repo}/issues/{receiver.issue}/comments","--method","POST","-f","body="+body)
    require(posted.get("body")==body and posted.get("user",{}).get("login")=="github-actions[bot]","NATIVE_PUBLICATION_UNVERIFIED")
    print("NATIVE_OPERATIONAL_PUBLISHED="+compact({"binding":binding,"request_comment_id":posted["id"]}),flush=True)
    helper=runpy.run_path(str(Path(__file__).with_name("native_response.py")))
    canonical=None; canonical_body=None
    state={"owner_rejections":0,"rejected_ids":set()}
    if binding["phase"]=="CLAIM":
        canonical=helper["build"](public,posted["id"],public["reply_format"],receiver)
        canonical_body=helper["format_response"](canonical)
        notice=claim_notice(receiver,public,posted,"CLAIM_RESPONSE_CANONICAL_READY",canonical_body)
        if os.environ.get("LF_NATIVE_CLAIM_QUALIFICATION")=="true":
            # Exact publication and notice readback, plus the still-open offer.
            # No owner response is synthesized and no lease is taken.
            require_current(receiver,"NATIVE_HEAD_CHANGED")
            comments=receiver.comments()
            for expected in (posted,notice):
                matches=[c for c in comments if c.get("id")==expected["id"]]
                require(len(matches)==1 and matches[0].get("body")==expected["body"]
                        and matches[0].get("user",{}).get("login")=="github-actions[bot]",
                        "NATIVE_CLAIM_QUALIFICATION_PUBLICATION_UNVERIFIED")
            current=receiver.sql("SELECT private.lf_native_sandbox_offer_v1(:'eid');",
                                 binding["execution_id"],binding["cursor_step"])
            require(current==offer and current["offer"].get("status")=="QUEUED",
                    "NATIVE_CLAIM_QUALIFICATION_OFFER_CHANGED")
            raise NativeClaimQualificationPending({
                "binding":binding,"request_comment_id":posted["id"],
                "notice_comment_id":notice["id"],"response_comment_id":None,
                "canonical_response_sha256":hashlib.sha256(canonical_body.encode()).hexdigest(),
                "offer":current,"effect_authority":False})
    else:
        claim_notice(receiver,public,posted,"EVALUATION_RESPONSE_CANONICAL_REQUIRED",None)
    return await_native_response(receiver,public,posted,owner,canonical,canonical_body,
                                 helper,state,started,policy)


def verify_candidate(receiver,contract,answer,*,specialized_prior=None):
    sha=answer.get("candidate_sha")
    require(isinstance(sha,str) and re.fullmatch(r"[a-f0-9]{40}",sha) and sha!=receiver.head,"NATIVE_CANDIDATE_SHA_INVALID")
    git=receiver.gh(f"repos/{receiver.repo}/git/commits/{sha}")
    require(git.get("sha")==sha and [x["sha"] for x in git["parents"]]==[receiver.head],
            "NATIVE_CANDIDATE_PARENT_MISMATCH")
    diff=receiver.gh(f"repos/{receiver.repo}/compare/{receiver.head}...{sha}")
    files=diff.get("files",[])
    allowed=set(contract["task"]["allowed_paths"])
    require(diff.get("status")=="ahead" and diff.get("total_commits")==1
            and len(files)>0 and len(files)<=len(allowed)
            and {x["filename"] for x in files}<=allowed
            and all(x.get("status") in {"modified","added"} for x in files),"NATIVE_CANDIDATE_PATH_SCOPE_INVALID")
    candidate = {"candidate_sha":sha,"parent_sha":receiver.head,"tree_sha":git["tree"]["sha"],
            "changed_paths":sorted(x["filename"] for x in files),
            "source_refs":[f"github://{receiver.repo}@{sha}/{x['filename']}" for x in files],
            "verified":True,"branch_updated":False,"effect_authority":False}
    if "specialized_review" in contract["task"]:
        candidate = saly_review_bridge()["verify_candidate_output"](receiver,contract["task"],candidate,prior=specialized_prior)
    return candidate


def saly_review_bridge():
    # Fixed candidate adapter, only entered by an explicit pinned SALY contract.
    return runpy.run_path(str(Path(__file__).resolve().parents[2] /
        "specialist_judges_v1/visual_communication/saly_native_review_bridge_v1.py"))

def terminal_readback(final, history, steps, eid, offer):
    """Fail closed on incomplete or foreign canonical work; do not infer closure from CI."""
    e=final["execution"]
    require(e.get("execution_id")==eid and e.get("status")==e.get("state")==e.get("closed_state")=="COMPLETED"
            and e.get("resumable") is False and e.get("continuation",{}).get("decision")=="NOT_CONTINUABLE"
            and e.get("lease",{}).get("held") is False,"NATIVE_TERMINAL_EXECUTION_NOT_CLOSED")
    require(offer.get("state")=="NO_OPEN_DISPATCH" and offer.get("code")=="EXECUTION_STATUS_COMPLETED",
            "NATIVE_TERMINAL_OFFER_NOT_CLOSED")
    expected=[s["step_id"] for s in steps]
    require(final.get("contracts_issued")==final.get("contracts_consumed")==len(expected)==len(history)
            and e.get("steps_clean")==e.get("steps_total")==len(expected),"NATIVE_TERMINAL_CONTRACTS_PENDING")
    dispatches=final.get("dispatches") or []
    attempts=final.get("attempts") or []
    repairs=[r for h in history for r in h.get("repairs",[])]
    require(len(dispatches)==len(expected) and len(attempts)==len(expected)+len(repairs)
            and e.get("ledger",{}).get("attempts")==len(attempts),
            "NATIVE_TERMINAL_LEDGER_COUNT_MISMATCH")
    repair_pins=final.get("repair_pins") or []
    require(len(repair_pins)==2*len(repairs),"NATIVE_TERMINAL_REPAIR_PIN_COUNT_MISMATCH")
    by_key={p["key"]:p for p in repair_pins}
    require(len(by_key)==len(repair_pins),"NATIVE_TERMINAL_REPAIR_PIN_DUPLICATE")
    attempt_index=0
    for i,(h,d,step) in enumerate(zip(history,dispatches,expected)):
        for repair in h.get("repairs",[]):
            failed=attempts[attempt_index]; attempt_index+=1
            rb=repair["binding"]; refused=repair["refusal"]; rr=repair["receipt"]
            key=repair_key(rb)
            p=by_key.get(key,{})
            rp=by_key.get("native-repair-consumed:"+str(rb["dispatch_id"])+":"+str(rb["repair_refusal_id"]),{})
            require(repair.get("state")=="CONSUMED" and rb.get("execution_id")==eid
                    and rb.get("dispatch_id")==d.get("dispatch_id") and rb.get("cursor_step")==step
                    and rb.get("contract_pin_sha256")==h["binding"].get("contract_pin_sha256")
                    and rb.get("dispatch_claim_sha256")==h["binding"].get("dispatch_claim_sha256")
                    and rb.get("lease_fence")==h["binding"].get("lease_fence")
                    and refused.get("refusal_id")==rb.get("repair_refusal_id")==rr.get("refusal_id")
                    and failed.get("step_id")==step and failed.get("attempt_id")==refused.get("attempt_id")==rr.get("attempt_id")
                    and failed.get("outcome")==refused.get("attempt_outcome") and failed.get("outcome") in {"BLOCKED","RETURN","FAIL"}
                    and rr.get("disposition")=="REVALIDATE_EVIDENCE" and rr.get("effect_authority") is False
                    and p.get("sha256")==rb.get("repair_pin_sha256")==rr.get("repair_pin_sha256")
                    and p.get("payload")==repair.get("contract") and p.get("verified") is True
                    and rp.get("sha256")==repair.get("receipt_sha256") and rp.get("payload")==rr
                    and rp.get("verified") is True,
                    "NATIVE_TERMINAL_REPAIR_READBACK_MISMATCH")
        a=attempts[attempt_index]; attempt_index+=1
        b=h["binding"]; r=h["receipt"]
        if h.get("repairs"):
            last=h["repairs"][-1]["receipt"]
            require(r.get("native_judgment_sha256")==last.get("corrected_judgment_sha256")
                    and r.get("evidence_ref")==last.get("response_ref")
                    and isinstance(last.get("corrected_judgment_sha256"),str)
                    and re.fullmatch(r"[0-9a-f]{64}",last["corrected_judgment_sha256"]),
                    "NATIVE_TERMINAL_REPAIR_CORRECTED_JUDGMENT_MISMATCH")
        require(b.get("execution_id")==r.get("execution_id")==d.get("execution_id")==eid
                and b.get("dispatch_id")==r.get("dispatch_id")==d.get("dispatch_id")
                and b.get("cursor_step")==r.get("step_id")==d.get("cursor_step")==a.get("step_id")==step
                and b.get("lease_fence")==r.get("lease_fence")
                and b.get("contract_pin_sha256")==r.get("contract_pin_sha256")
                and b.get("dispatch_claim_sha256")==r.get("dispatch_claim_sha256")
                and r.get("attempt_id")==a.get("attempt_id")
                and r.get("state")=="CONSUMED" and d.get("status")=="DONE"
                and a.get("outcome")=="CLEAN" and a.get("identity_verifiable") is True
                and h.get("native_response_ref")==r.get("evidence_ref")
                and isinstance(r.get("receipt_sha256"),str) and re.fullmatch(r"[0-9a-f]{64}",r["receipt_sha256"])
                and r.get("next_cursor")== (expected[i+1] if i+1<len(expected) else None),
                "NATIVE_TERMINAL_CONTRACT_READBACK_MISMATCH")
    return {"state":"TERMINAL_READBACK_VERIFIED","execution_id":eid,"contracts_consumed":len(expected),
            "next_cursor":None,"open_dispatches":0,"lease_held":False,"effect_authority":False,
            "repair_contracts_consumed":len(repairs),"scope":"LOCAL_PINNED_OPERATION_ONLY",
            "parent_completion_attested":False,"terminal_response_allowed":False,
            "next_action":"RECOVER_CANONICAL_PARENT_CONTRACT"}

def verify_program_stage(program_api, receiver, config, mandate):
    """Pre-admission, read-only. Any rejection (deterministic PROGRAM_* or a
    transport failure) surfaces as one runner-local terminal code so D07 can
    prove it happened before admission, without inventing a receipt."""
    reason=None
    try:
        return program_api["verify_program_stage"](receiver,config,mandate)
    except RuntimeError as exc:
        reason=str(exc)
    print("NATIVE_PROGRAM_STAGE_REJECTED="+compact({"reason":reason,"effect_authority":False}),flush=True)
    require(False,"NATIVE_PROGRAM_STAGE_REJECTED")


def claim_program_stage(program_api, receiver, program):
    if program is None:
        return None
    program=program_api["claim_program_stage"](receiver,program)
    if program["admission_comment_id"] is not None:
        print("LF_NATIVE_PROGRAM_STAGE_ADMITTED="+compact(program_api["public_view"](program)),flush=True)
    return program


def publish_exit_continuation(receiver, receipt, receipt_path, local_mandate, program=None):
    """Deliver the existing exit obligation to the owning native session.
    A local result cannot attest the original owner plan. No new dispatch,
    lease, parent, or authority is fabricated after local completion.
    """
    gate=receipt.get("exit_gate") or {}
    require(receipt.get("state")=="LOCAL_PG17_NATIVE_OPERATION_COMPLETED"
            and receipt.get("execution_id")==gate.get("execution_id")
            and receipt.get("head_sha")==receiver.head
            and str(receipt.get("run_id"))==str(receiver.run)
            and receipt.get("effect_authority") is False
            and gate.get("state")=="TERMINAL_READBACK_VERIFIED"
            and gate.get("terminal_response_allowed") is False
            and gate.get("effect_authority") is False
            and gate.get("open_dispatches")==0 and gate.get("lease_held") is False
            and gate.get("scope") in {"LOCAL_PINNED_OPERATION_ONLY","PINNED_SANDBOX_MANDATE_ONLY"}
            and ((gate["scope"]=="LOCAL_PINNED_OPERATION_ONLY"
                  and gate.get("parent_completion_attested") is False
                  and gate.get("next_action")=="RECOVER_CANONICAL_PARENT_CONTRACT")
                 or (gate["scope"]=="PINNED_SANDBOX_MANDATE_ONLY"
                     and gate.get("parent_completion_attested") is True
                     and gate.get("next_action")=="RETURN_VERIFIED_SANDBOX_MANDATE_RECEIPT")),
            "NATIVE_EXIT_CONTINUATION_RECEIPT_INVALID")
    require(isinstance(local_mandate,dict)
            and all(local_mandate.get(k)==v for k,v in {
                "repository":receiver.repo,"branch":receiver.branch,
                "pr_number":receiver.pr_number,"tracking_issue":receiver.issue,
                "scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT"}.items())
            and re.fullmatch(r"[0-9a-f]{64}",local_mandate.get("mandate_sha256") or ""),
            "NATIVE_EXIT_CONTINUATION_SCOPE_INVALID")
    proof=receipt.get("recovery_continuity")
    if proof is not None:
        require(proof.get("mandate")==local_mandate,"NATIVE_EXIT_CONTINUATION_SCOPE_INVALID")
    # The published artifact contains the handoff, but its receipt digest is
    # of the exact pre-handoff local receipt. Verify both without mutating it.
    archived="continuation_handoff" in receipt
    archived_handoff=receipt.get("continuation_handoff")
    require(not archived or isinstance(archived_handoff,dict),
            "NATIVE_EXIT_CONTINUATION_RECEIPT_INVALID")
    require(receipt_path.read_bytes()==(compact(receipt)+"\n").encode("utf-8"),
            "NATIVE_EXIT_CONTINUATION_RECEIPT_DRIFT")
    original={k:v for k,v in receipt.items() if k!="continuation_handoff"}
    raw=(compact(original)+"\n").encode("utf-8")
    require_current(receiver,"NATIVE_HEAD_CHANGED")
    owner=receiver.gh(f"repos/{receiver.repo}")["owner"]["id"]
    issue=receiver.gh(f"repos/{receiver.repo}/issues/{receiver.issue}")
    require(issue.get("number")==receiver.issue and issue.get("state")=="open"
            and issue.get("pull_request") is None and issue.get("user",{}).get("id")==owner,
            "NATIVE_TRACKING_ISSUE_NOT_AUTHORIZED")
    # Compact immutable local receipt identity, not a claimed global cursor.
    material={"action":"CONTINUE_CANONICAL_NEXT_CONTRACT",
              "next_action":gate["next_action"],"scope":gate["scope"],
              "local_mandate":local_mandate,"execution_id":receipt["execution_id"],
              "head_sha":receiver.head,"run_id":str(receiver.run),
              "receipt_sha256":hashlib.sha256(raw).hexdigest(),
              "contracts_consumed":gate["contracts_consumed"],
              "parent_completion_attested":gate["parent_completion_attested"],
              "global_completion_attested":False,"terminal_response_allowed":False,
              "user_action_required":False,"effect_authority":False,
              "instruction":"Reconcile this exact receipt with the original owner mandate; "
                "recover its authoritative plan/cursor, consume the next eligible contract through "
                "its existing admission/dispatch route, and verify readback. "
                "Do not reopen local work, infer global completion or wait for another owner prompt."}
    if program is not None:
        # Verified staged-program binding lets exactly one successor carrier
        # consume this exit (program_continuity.py). Identity only, no authority.
        require(isinstance(program,dict) and re.fullmatch(r"[0-9a-f]{64}",program.get("program_sha256") or "")
                and isinstance(program.get("stage_id"),str),"NATIVE_EXIT_CONTINUATION_SCOPE_INVALID")
        material["program"]={k:program[k] for k in ("program_sha256","plan_path","plan_ref",
            "plan_sha256","stage_id","admission_comment_id")}
        # Published only after verified local terminal readback, so a declared
        # stage closure is closed; otherwise the exit admits only continuation.
        material["program"]["stage_closed"]=program.get("closes_stage") is True
    body="LF_NATIVE_EXIT_CONTINUATION_V1\n"+compact(material)
    def exact():
        return [c for c in receiver.comments() if c.get("body")==body
                and c.get("user",{}).get("login")=="github-actions[bot]"]
    matches=exact()
    require(len(matches)<=1,"NATIVE_EXIT_CONTINUATION_AMBIGUOUS")
    # An existing archive is evidence to reconcile, never authority to post
    # a replacement when its authenticated delivery cannot be found.
    require(not archived or len(matches)==1,
            "NATIVE_EXIT_CONTINUATION_READBACK_UNVERIFIED")
    if not matches:
        try:
            posted=receiver.gh(f"repos/{receiver.repo}/issues/{receiver.issue}/comments",
                               "--method","POST","-f","body="+body)
        except (RuntimeError,subprocess.TimeoutExpired):
            # Ambiguous writes are read back, never repeated blindly.
            matches=exact()
            require(len(matches)==1,"NATIVE_EXIT_CONTINUATION_TRANSPORT_UNVERIFIED")
            posted=matches[0]
    else:
        posted=matches[0]
    require(type(posted.get("id")) is int and posted["id"]>0
            and posted.get("body")==body
            and posted.get("user",{}).get("login")=="github-actions[bot]",
            "NATIVE_EXIT_CONTINUATION_TRANSPORT_UNVERIFIED")
    require_current(receiver,"NATIVE_HEAD_CHANGED")
    matches=exact()
    require(len(matches)==1 and matches[0].get("id")==posted["id"],
            "NATIVE_EXIT_CONTINUATION_READBACK_UNVERIFIED")
    # Local completion remains intact. Delivery is not successor consumption.
    handoff={"state":"DELIVERED_NOT_CONSUMED",
        "comment_id":posted["id"],"body_sha256":hashlib.sha256(body.encode()).hexdigest(),
        "material":material}
    if archived:
        require(archived_handoff==handoff,"NATIVE_EXIT_CONTINUATION_RECEIPT_DRIFT")
    else:
        receipt["continuation_handoff"]=handoff
        receipt_path.write_text(compact(receipt)+"\n",encoding="utf-8")
    require(receipt_path.read_bytes()==(compact(receipt)+"\n").encode("utf-8"),
            "NATIVE_EXIT_CONTINUATION_RECEIPT_DRIFT")
    print("LF_NATIVE_EXIT_CONTINUATION="+compact(handoff),flush=True)
    return handoff


def failure_checkpoint(receiver,eid,history,offer,reason):
    # The DB is disposable: an observed cursor is evidence, not a promise of resumability.
    readback=None
    try:
        readback=receiver.sql("""SELECT jsonb_build_object('execution',public.lf_harness_execution_state_v1(:'eid'),
          'offer',private.lf_native_sandbox_offer_v1(:'eid'));""",eid,"")
    except Exception:
        pass
    return {"state":"NATIVE_OPERATION_NOT_COMPLETED","execution_id":eid,"history":history,
            "reason":reason,"head_sha":receiver.head,"run_id":receiver.run,"effect_authority":False,
            "exit_gate":{"state":"NONTERMINAL_OR_UNVERIFIED","reason":reason,
                         "canonical_readback":readback,"last_observed_offer":offer,
                         "durable_resume_attested":False,
                         "next_action":"RECONCILE_CANONICAL_STATE_AND_CONSUME_AUTHORIZED_NEXT_CONTRACT",
                         "parent_completion_attested":False,"terminal_response_allowed":False}}


def prepare_steps(receiver,root,steps):
    require(isinstance(steps,list) and 1<=len(steps)<=8
            and all(isinstance(s,dict) and isinstance(s.get("step_id"),str) for s in steps)
            and len({s["step_id"] for s in steps})==len(steps),"NATIVE_OPERATION_CONFIG_INVALID")
    for step in steps:
        require(re.fullmatch(r"[a-z][a-z0-9_]{1,80}",step["step_id"]) and 1<=len(step["criteria"])<=4
                and all(isinstance(x,str) and 1<=len(x)<=100 for x in step["criteria"]),"NATIVE_STEP_CONFIG_INVALID")
        kind=step.get("kind","EVALUATE")
        require(kind in {"EVALUATE","BUILD_CANDIDATE"},"NATIVE_STEP_KIND_INVALID")
        step["kind"]=kind
        if kind=="BUILD_CANDIDATE":
            allowed=step.get("allowed_paths",[])
            require(isinstance(allowed,list) and 1<=len(allowed)<=8 and len(set(allowed))==len(allowed)
                    and all(recovery_source_path_allowed(x,step,getattr(receiver,"branch",None))
                            and (root/x).resolve().is_relative_to(
                                (root/("supabase/migrations" if governed_migration_source(x)
                                       else "sandbox/lf_contract_gate_test")).resolve())
                            for x in allowed),"NATIVE_CANDIDATE_SCOPE_INVALID")
        else:
            require(not step.get("allowed_paths"),"NATIVE_EVALUATION_WRITE_SCOPE_FORBIDDEN")
        spec=step.get("repair_candidate")
        if spec is not None:
            require(kind=="BUILD_CANDIDATE" and isinstance(spec,dict)
                and set(spec)=={"source_path","candidate_sha","oracle_path"}
                and governed_migration_source(spec["source_path"])
                and spec["source_path"] in step["allowed_paths"]
                and isinstance(spec["candidate_sha"],str) and re.fullmatch(r"[a-f0-9]{40}",spec["candidate_sha"])
                and isinstance(spec["oracle_path"],str) and spec["oracle_path"].endswith(".sql")
                and spec["oracle_path"] in step["source_paths"] and spec["oracle_path"] not in step["allowed_paths"],
                "NATIVE_REPAIR_AUTHORITY_UNVERIFIED")
        refs=[]
        source_hashes={}
        for path in step["source_paths"]:
            p=(root/path).resolve()
            require(p.is_relative_to(root.resolve()) and p.is_file() and not p.is_symlink(),"NATIVE_SOURCE_PATH_INVALID")
            # A sandbox materialization is never evidence of the committed source.
            committed=subprocess.check_output(["git","show",f"{receiver.head}:{path}"],cwd=root)
            require(p.read_bytes()==committed,"NATIVE_SOURCE_WORKTREE_MISMATCH")
            ref=f"github://{receiver.repo}@{receiver.head}/{path}"
            refs.append(ref)
            source_hashes[ref]=hashlib.sha256(committed).hexdigest()
        step["evidence_refs"]=refs
        step["source_sha256"]=source_hashes

def modular_policy_source(receiver, eid, scope):
    """Read the current version for a new admission from the policy registry."""
    rows = receiver.sql("""SELECT coalesce(jsonb_agg(jsonb_build_object(
      'source_ref',v.source_ref,'policy_payload',v.policy_payload,'policy_sha',v.policy_sha)), '[]'::jsonb)
      FROM public.lf_policy_versions v
      WHERE v.policy_code='POL-LF-HARNESS-MODULAR-CONFIGURATION' AND v.status='ACTIVE'
        AND v.policy_payload->>'scope'=:'scope'
        AND v.policy_payload->>'policy_code'=v.policy_code
        AND v.policy_payload->>'policy_version'=v.policy_version
        AND v.policy_sha=private.lf_sha256_jsonb_v1(v.policy_payload);""", eid, "", scope=scope)
    require(len(rows)==1, "NATIVE_MODULAR_POLICY_SOURCE_NOT_UNIQUE")
    # The existing no-effect carrier must not admit a policy that enables effects.
    # Resolve the actual version from the registry; never choose a policy by run identity.
    policy=rows[0].get("policy_payload")
    require(isinstance(policy,dict) and policy.get("scope")==scope
            and scope=="PUBLIC_SOURCE_SANDBOX_NON_EFFECT",
            "NATIVE_ENTRY_SCOPE_MISMATCH")
    modules=policy.get("modules")
    require(isinstance(modules,dict) and all(
        isinstance(modules.get(name),dict) and modules[name].get("activation")=="DISABLED"
        for name in ("publication","ddl","declarative_dml","effect_authority")),
        "NATIVE_ENTRY_EFFECT_MODULE_NOT_DISABLED")
    return rows[0]


def modular_policy_readback(receiver,eid):
    """Recover the policy attached to the existing append-only admission pin."""
    result=receiver.sql("""SELECT jsonb_build_object(
      'execution_id',p.execution_id,'operation_revision_sha256',p.pin_sha256,
      'snapshot',p.pin_payload->'harness_modular_configuration',
      'verified',p.pin_payload#>>'{harness_modular_configuration,policy_sha}' =
        private.lf_sha256_jsonb_v1(p.pin_payload#>'{harness_modular_configuration,policy_payload}'))
      FROM private.lf_execution_pins_v1 p
      WHERE p.execution_id=:'eid' AND p.pin_kind='OPERATION_REVISION';""",eid,"") or {}
    require(result.get("execution_id")==eid and result.get("verified") is True
            and re.fullmatch(r"[0-9a-f]{64}",result.get("operation_revision_sha256") or ""),
            "NATIVE_MODULAR_POLICY_SNAPSHOT_UNVERIFIED")
    return result


def admitted_program_binding(program):
    """Project the already verified program, not a second plan or registry."""
    if program is None:
        return None
    return {k:program[k] for k in ("program_sha256","plan_path","plan_ref","plan_sha256",
        "stage_id","closes_stage","predecessors","entry_stage","acceptance_items_covered")} | {
        "consumer_mandate_sha256":program["_spec"]["consumer_mandate_sha256"],
        "effect_authority":False}


def admit_operation(receiver,eid,op,steps,continuation_template,binding,scope,mandate=None,*,program=None):
    policy_source=modular_policy_source(receiver,eid,scope)
    template=continuation_template(policy_source["policy_payload"])
    observed={"runtime_real_autorizado":True,"costo_cero_acreditado":True,"evidencia_sustituta":False,"bypass_generador":False}
    manifest={"native_sandbox":True,"cost_mode":"ZERO_COST_ONLY","executor_mode":"GPT_NATIVE",
      "execution_mode":"GPT_NATIVE","model_id":"native","candidate_head_sha":receiver.head,"event_sha":receiver.event_sha,
      "run_id":receiver.run,"observed_facts":observed,"native_parent_binding":binding}
    if mandate is not None:
        manifest["direct_mandate"]=mandate
    program_binding=admitted_program_binding(program)
    if program_binding is not None:
        require(mandate is None or program_binding["consumer_mandate_sha256"]==mandate["mandate_sha256"],
                "NATIVE_PROGRAM_ADMISSION_BINDING_MISMATCH")
        manifest["native_program_binding"]=program_binding
    # Registration and admission are actual PG17 transactions. All task names
    # are data supplied by the active event and then resolved from the registry.
    init=receiver.sql(r"""BEGIN;
      -- Re-read and hold the same active row through admission. If it changed
      -- after rendering, \gset aborts this transaction before any writes.
      SELECT policy_sha AS admitted_policy_sha
      FROM public.lf_policy_versions
      WHERE policy_code=(:'policy_source'::jsonb)#>>'{policy_payload,policy_code}'
        AND policy_version=(:'policy_source'::jsonb)#>>'{policy_payload,policy_version}'
        AND policy_sha=(:'policy_source'::jsonb)->>'policy_sha'
        AND policy_payload=(:'policy_source'::jsonb)->'policy_payload'
        AND source_ref IS NOT DISTINCT FROM ((:'policy_source'::jsonb)->>'source_ref')
        AND status='ACTIVE'
      FOR SHARE \gset
      INSERT INTO public.lf_operation_registry(operation_code,version,status,source_repo,source_paths,applies_to_asset_type,lifecycle_state_code)
      VALUES(:'op','v1','ACTIVE',:'repo',:'paths'::jsonb,'OTHER','OP_ACTIVE');
      INSERT INTO private.lf_harness_execution_status_map_v1 VALUES(:'op','IN_PROGRESS','ACTIVE'),(:'op','COMPLETED','COMPLETED');
      INSERT INTO public.lf_operation_steps(operation_code,step_order,step_id,execution_order,evidence_required,source_path)
      SELECT :'op',ord::int,x->>'step_id',ord::int,'NATIVE_JUDGMENT',x#>>'{source_paths,0}' FROM jsonb_array_elements(:'steps'::jsonb) WITH ORDINALITY a(x,ord);
      INSERT INTO public.lf_operation_judges(operation_code,judge_code,judge_path,judge_sha,pass_if,fail_if,result_values,status)
      SELECT :'op','J_'||upper(x->>'step_id'),x#>>'{source_paths,0}',private.lf_canonical_sha256_v1(x),
        x->'criteria','["NATIVE_VERDICT_NOT_PASS"]','["STEP_CLEAN_PASS","BLOCKED","RETURN_TO_WORKER_FOR_SELF_REPAIR"]','ACTIVE'
      FROM jsonb_array_elements(:'steps'::jsonb) x;
      INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,contract_code,purpose,input_required,
       output_payload,blocking_code,mini_judge_code,required_evidence_keys,status)
      SELECT :'op',x->>'step_id',ord::int,ord::int,'CONTRACT_'||upper(x->>'step_id'),x->>'purpose',x,
       '{"native_judgment":"object"}','NATIVE_JUDGMENT_BLOCKED','J_'||upper(x->>'step_id'),'["native_receipt","native_judgment"]','ACTIVE'
      FROM jsonb_array_elements(:'steps'::jsonb) WITH ORDINALITY a(x,ord);
      INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,judge_code,clean_result_value,blocked_result_value,return_result_value,required_evidence_keys,status)
      SELECT operation_code,step_order,step_id,mini_judge_code,'STEP_CLEAN_PASS','BLOCKED','RETURN_TO_WORKER_FOR_SELF_REPAIR',required_evidence_keys,'ACTIVE_ENFORCEMENT'
      FROM public.lf_operation_step_contracts WHERE operation_code=:'op';
      INSERT INTO private.lf_harness_shadow_scope_v1(operation_code,enabled,classification_version,dependency_version,normalization_version,input_locators,mode,reuse_targets)
      VALUES(:'op',true,1,1,(SELECT max(normalization_version) FROM private.lf_harness_normalization_keys_v1),
       '{"EXECUTION_MODE":[["execution_mode"]],"MODEL_ID":[["model_id"]]}','REUSE_GOVERNED',ARRAY[:'head']);
      INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,contract_sha,status,allowed)
      SELECT :'op','NATIVE_OPERATION','event://native-operation',private.lf_canonical_sha256_v1(:'steps'::jsonb),'ACTIVE_ENFORCEMENT',
       jsonb_build_object('harness_durable_recorder',jsonb_build_object('schema_version','LF_HARNESS_DURABLE_RECORDER_BINDING_V1',
        'recorder','lf_record_native_sandbox_step_v1','definition_sha256',encode(sha256(convert_to(pg_get_functiondef('public.lf_record_native_sandbox_step_v1(text,text,text,jsonb,text)'::regprocedure),'UTF8')),'hex')),
        'native_continuation_template',:'template'::jsonb,'native_parent_binding',:'binding'::jsonb,
        'harness_modular_configuration',:'policy_source'::jsonb,
        'harness_reuse_scope_sha256',private.lf_sha256_jsonb_v1(to_jsonb(q)-'updated_at'))
        || CASE WHEN (:'manifest'::jsonb) ? 'native_program_binding'
          THEN jsonb_build_object('native_program_binding',(:'manifest'::jsonb)->'native_program_binding')
          ELSE '{}'::jsonb END
      FROM private.lf_harness_shadow_scope_v1 q WHERE operation_code=:'op';
      INSERT INTO private.lf_harness_step_class_v1(operation_code,classification_version,classified_for_revision_sha256,step_id,effect_class,destination_phase,never_reuse,rationale)
      SELECT operation_code,1,public.lf_operation_revision_sha256_v1(operation_code),step_id,'COGNITIVE_RESULT','PRELIMINARY',true,'native sandbox operation'
      FROM public.lf_operation_steps WHERE operation_code=:'op';
      INSERT INTO private.lf_harness_step_edges_v1(operation_code,dependency_version,step_id,input_kind,derivation)
      SELECT operation_code,1,step_id,'REQUEST','INFERRED_SEMANTIC' FROM public.lf_operation_steps WHERE operation_code=:'op';
      INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,idempotency_key,request_sha256,created_by_execution_id)
      VALUES(:'eid',:'op','OTHER',:'head',:'repo','sandbox/native','IN_PROGRESS',:'manifest'::jsonb,:'eid',private.lf_canonical_sha256_v1(:'steps'::jsonb),:'creator');
      SELECT public.lf_execution_admit_v1(:'eid',:'facts'::jsonb) AS admission \gset
      SELECT public.lf_harness_dispatch_enqueue_v1(50) AS enqueued \gset
      SELECT jsonb_build_object('admission',:'admission'::jsonb,'enqueued',:'enqueued'::jsonb,'offer',private.lf_native_sandbox_offer_v1(:'eid'));
      COMMIT;""",eid,"",op=op,repo=receiver.repo,paths=compact([p for s in steps for p in s["source_paths"]]),
      steps=compact(steps),template=compact(template),manifest=compact(manifest),facts=compact(observed),binding=compact(binding),
      creator=binding.get("parent_execution_id",eid),policy_source=compact(policy_source))
    require(init["admission"]["outcome"]=="ADMITTED","NATIVE_ADMISSION_FAILED:"+compact(init))
    snapshot=modular_policy_readback(receiver,eid)
    revisions=[p["sha256"] for p in init["admission"]["pins"] if p["kind"]=="OPERATION_REVISION"]
    require(revisions==[snapshot["operation_revision_sha256"]]
            and {k:snapshot["snapshot"].get(k) for k in policy_source}==policy_source,
            "NATIVE_MODULAR_POLICY_ADMISSION_MISMATCH")
    require(template==continuation_template(snapshot["snapshot"]["policy_payload"]),
            "NATIVE_CONTINUATION_PROJECTION_READBACK_MISMATCH")
    init["modular_configuration"]=snapshot
    if program_binding is not None:
        init["program_admission_readback"]=program_admission_readback(
            receiver,eid,program_binding,snapshot["operation_revision_sha256"])
    print("NATIVE_PG17_ADMISSION_OPEN="+compact(init),flush=True)
    return init

def program_admission_readback(receiver,eid,expected,revision):
    """Read both persisted program copies under the exact admitted revision."""
    rb=receiver.sql("""SELECT coalesce((SELECT jsonb_build_object(
      'execution_program',e.manifest->'native_program_binding',
      'operation_program',c.allowed->'native_program_binding',
      'operation_revision_sha256',r.pin_sha256)
      FROM public.lf_operation_execution e
      JOIN public.lf_operation_contracts c ON c.operation_code=e.operation_code
        AND c.contract_code='NATIVE_OPERATION' AND c.status='ACTIVE_ENFORCEMENT'
      JOIN private.lf_execution_pins_v1 r ON r.execution_id=e.execution_id AND r.pin_kind='OPERATION_REVISION'
      WHERE e.execution_id=:'eid' AND e.status='IN_PROGRESS'
        AND e.manifest->>'native_sandbox'='true' AND e.manifest->>'cost_mode'='ZERO_COST_ONLY'
        AND e.manifest->>'candidate_head_sha'=:'head' AND e.manifest->>'run_id'=:'run_id'
        AND r.pin_sha256=public.lf_operation_revision_sha256_v1(e.operation_code)),'{}'::jsonb);""",
        eid,"",run_id=receiver.run)
    require(rb=={"execution_program":expected,"operation_program":expected,
                "operation_revision_sha256":revision},
            "NATIVE_PROGRAM_ADMISSION_READBACK_REQUIRED")
    return rb


def resolve_consumed_successor(receiver, eid, settled, steps):
    """A consumed receipt is not a continuation receipt. Reconcile the
    canonical cursor and recover a missing queue offer within this same run."""
    require(settled.get("state")=="CONSUMED" and settled.get("execution_id")==eid
            and re.fullmatch(r"[0-9a-f]{64}",settled.get("receipt_sha256") or ""),
            "NATIVE_SUCCESSOR_RECEIPT_REQUIRED")
    order=[s["step_id"] for s in steps]
    current=settled.get("step_id")
    require(current in order,"NATIVE_SUCCESSOR_STEP_UNBOUND")
    i=order.index(current)
    expected=order[i+1] if i+1<len(order) else None
    require(settled.get("next_cursor")==expected,"NATIVE_SUCCESSOR_CURSOR_MISMATCH")
    def read():
        return receiver.sql("""SELECT jsonb_build_object(
          'execution',public.lf_harness_execution_state_v1(:'eid'),
          'offer',private.lf_native_sandbox_offer_v1(:'eid'));""",eid,"")
    def verify(rb):
        e=rb.get("execution",{}); o=rb.get("offer",{})
        require(e.get("execution_id")==eid and e.get("effect_authority") is False,
                "NATIVE_SUCCESSOR_CANONICAL_READBACK_INVALID")
        require(e.get("cursor_step")==expected,"NATIVE_SUCCESSOR_CANONICAL_CURSOR_MISMATCH")
        require(e.get("lease",{}).get("held") is False,"NATIVE_SUCCESSOR_PREVIOUS_LEASE_HELD")
        return e,o
    e,o=verify(read())
    if expected is None:
        require(e.get("status")=="COMPLETED" and o.get("state")=="NO_OPEN_DISPATCH"
                and o.get("code")=="EXECUTION_STATUS_COMPLETED",
                "NATIVE_SUCCESSOR_LOCAL_TERMINAL_UNVERIFIED")
        return o
    require(e.get("status")=="IN_PROGRESS","NATIVE_SUCCESSOR_EXECUTION_NOT_ACTIVE")
    if o.get("state")=="NO_OPEN_DISPATCH":
        # Use the existing run-local queue, not a synthetic dispatch or receipt.
        require_current(receiver,"NATIVE_SUCCESSOR_HEAD_CHANGED")
        receiver.sql("SELECT public.lf_harness_dispatch_enqueue_v1(50);",eid,expected)
        e,o=verify(read())
    if o.get("state")=="BLOCKED":
        raise RuntimeError("NATIVE_SUCCESSOR_CANONICAL_BLOCK:"+compact(o))
    require(o.get("state")=="OPEN" and o.get("offer",{}).get("execution_id")==eid
            and o["offer"].get("cursor_step")==expected and o.get("effect_authority") is False,
            "NATIVE_SUCCESSOR_OFFER_NOT_RECOVERED")
    print("NATIVE_PG17_SUCCESSOR_READBACK="+compact({"execution_id":eid,
        "consumed_receipt_sha256":settled.get("receipt_sha256"),"next_offer":o}),flush=True)
    return o

def direct_mandate_identity(receiver,config,*,tracking_issue=None):
    # The literal owner event is already authenticated by the existing receiver.
    # Source refs resolved by prepare_steps are revision-local, not mandate identity.
    material={"repository":receiver.repo,"branch":receiver.branch,
              "pr_number":receiver.pr_number,
              "tracking_issue":receiver.issue if tracking_issue is None else tracking_issue,
              "scope":config["scope"],"steps":config["steps"],
              "parent_steps":config.get("parent_steps")}
    # Optional staged-program binding is part of the owner mandate only when
    # declared, so legacy mandate digests are unchanged.
    for key in ("program","predecessors"):
        if key in config:
            material[key]=config[key]
    require(config["scope"]=="PUBLIC_SOURCE_SANDBOX_NON_EFFECT","NATIVE_OPERATION_CONFIG_INVALID")
    return {**{k:material[k] for k in ("repository","branch","pr_number","tracking_issue","scope")},
            "mandate_sha256":hashlib.sha256(compact(material).encode()).hexdigest()}


# The channel is not part of the mandate identity. Both channels use the
# same archive envelope and the same cumulative ledger, never sum snapshots.
RECOVERY_WORKFLOWS={
    ".github/workflows/saly-creative-order-create-pg17.yml":"native",
    ".github/workflows/pase.yml":"pase",
}
PASE_RECOVERY_STEP="Run authenticated governed migration replay"

def recovery_channel(run):
    return RECOVERY_WORKFLOWS.get((run.get("path") or "").split("@",1)[0])

def ordinary_pase_without_recovery(job):
    """The mutually exclusive ordinary lane cannot have a recovery archive.

    A pending conditional recovery step is not a carrier when ordinary PASE
    is already executing. Do not exclude a started recovery step, or infer
    non-admission from a missing receipt or arbitrary cancellation.
    """
    if job.get("name")!="PASE":
        return False
    steps=job.get("steps",[])
    recovery=[s for s in steps if s.get("name")==PASE_RECOVERY_STEP]
    ordinary=[s for s in steps if s.get("name")=="Run LF/SALY nucleus regression on isolated PG17"]
    if len(recovery)==1 and recovery[0].get("conclusion")=="skipped":
        return True
    return (len(ordinary)==1 and
            (ordinary[0].get("status")=="in_progress"
             or ordinary[0].get("conclusion") in ("success","failure"))
            and (not recovery or (len(recovery)==1
                 and recovery[0].get("status") in ("queued","pending")
                 and recovery[0].get("conclusion") is None
                 and recovery[0].get("started_at") is None
                 and recovery[0].get("completed_at") is None)))


def recovery_job(jobs,channel):
    if channel=="native":
        return [j for j in jobs if j.get("name")=="LF Harness isolated active native issue receiver"
                and j.get("conclusion")!="skipped"]
    return [j for j in jobs if j.get("name")=="PASE" and not ordinary_pase_without_recovery(j)
            and any(s.get("name")==PASE_RECOVERY_STEP and s.get("conclusion")!="skipped"
                    for s in j.get("steps",[]))]

def tracking_correction_valid(prior,mandate):
    """The original authenticated receipt stays immutable and charges its own budget.

    Only transport-only failures with no claimed/consumed work and no earlier
    archive may use this explicit owner-event correction; never transfer a
    repair, approval, cursor, lease, program binding or effect.
    """
    proof=prior.get("proof",{})
    source=proof.get("mandate",{})
    correction=prior.get("tracking_transport_correction",{})
    ledger=proof.get("ledger_readback",{})
    fields=("repository","branch","pr_number","scope")
    if not isinstance(source,dict) or not isinstance(mandate,dict) or not isinstance(correction,dict):
        return False
    reason=correction.get("reason")
    tracking_changed=source.get("tracking_issue")!=mandate.get("tracking_issue")
    expected={"source_mandate":source,"target_mandate":mandate,
              "reason":reason,"effect_authority":False}
    if reason=="NATIVE_MANDATE_CONFIG_ZERO_USE_CORRECTION":
        expected.update(source_run_id=prior.get("source_run_id"),archive_digest=prior.get("archive_digest"))
        reason_valid=(not tracking_changed
                      and type(ledger.get("scope_count")) is int and ledger["scope_count"]==1
                      and all(type(ledger.get(k)) is int and ledger[k]==0 for k in ("prior_count","prior_verified"))
                      and isinstance(prior.get("source_run_id"),str)
                      and re.fullmatch(r"[1-9][0-9]*",prior["source_run_id"]) is not None
                      and isinstance(prior.get("archive_digest"),str)
                      and re.fullmatch(r"sha256:[a-f0-9]{64}",prior["archive_digest"]) is not None
                      and all(isinstance(x.get("mandate_sha256"),str)
                              and re.fullmatch(r"[a-f0-9]{64}",x["mandate_sha256"]) is not None
                              for x in (source,mandate)))
    else:
        reason_valid=reason=="NATIVE_TRACKING_ISSUE_NOT_AUTHORIZED" and tracking_changed
    return (all(source.get(k)==mandate.get(k) for k in fields)
            and type(source.get("tracking_issue")) is int
            and type(mandate.get("tracking_issue")) is int
            and source.get("mandate_sha256")!=mandate.get("mandate_sha256")
            and reason_valid and correction==expected
            and "program_transfer" not in prior and "program_binding" not in proof
            and proof.get("attempts_used")==0 and proof.get("last_failures")=={}
            and proof.get("prior_archive_digest") is None
            and all(type(ledger.get(k)) is int and ledger[k]==0
                    for k in ("total","verified","attempts_used","rejudges","inherited_attempts_used"))
            and proof.get("historical_approvals_transfer") is False
            and proof.get("effect_authority") is False and prior.get("effect_authority") is False)


def qualify_tracking_transport_correction(prior,mandate,*,config_correction=None):
    """Verify positive terminal proof from read_recovery_archive(include_receipt=True).
    Explicit configuration reconciliation retains the admitted archive and its
    zero-use ledger; it is not a pre-admission classification.
    """
    receipt=prior.get("receipt",{})
    gate=receipt.get("exit_gate",{})
    canonical=gate.get("canonical_readback") or {}
    execution=canonical.get("execution") or {}
    offered=canonical.get("offer") or {}
    offer=offered.get("offer") or {}
    proof=prior["proof"]
    code="NATIVE_TRACKING_ISSUE_NOT_AUTHORIZED"
    actual_reason=code
    if config_correction is not None:
        code="NATIVE_MANDATE_CONFIG_ZERO_USE_CORRECTION"
        actual_reason=receipt.get("reason")
        require(config_correction=={"source_mandate_sha256":proof["mandate"].get("mandate_sha256"),
                    "target_mandate_sha256":mandate.get("mandate_sha256"),
                    "source_run_id":prior.get("source_run_id"),"archive_digest":prior.get("archive_digest")}
                and proof["mandate"].get("tracking_issue")==mandate.get("tracking_issue")
                and isinstance(actual_reason,str) and bool(actual_reason)
                and actual_reason!="NATIVE_TRACKING_ISSUE_NOT_AUTHORIZED"
                and execution.get("effect_authority") is False
                and execution.get("closed_state")=="ACTIVE"
                and gate.get("parent_completion_attested") is False
                and type(execution.get("lease",{}).get("fence")) is int
                and type(execution.get("ledger",{}).get("attempts")) is int
                and type(execution.get("steps_clean")) is int,
                "ARTIFACT_CARRIER_SCOPE_UNATTESTED")
    require(receipt.get("state")=="NATIVE_OPERATION_NOT_COMPLETED"
            and receipt.get("reason")==actual_reason and receipt.get("history")==[]
            and receipt.get("execution_id")==proof["local_parent_execution_id"]==execution.get("execution_id")
            and gate.get("state")=="NONTERMINAL_OR_UNVERIFIED" and gate.get("reason")==actual_reason
            and gate.get("terminal_response_allowed") is False
            and gate.get("durable_resume_attested") is False
            and execution.get("status")=="IN_PROGRESS"
            and execution.get("lease",{}).get("held") is False
            and execution.get("lease",{}).get("fence")==0
            and execution.get("ledger",{}).get("attempts")==0
            and execution.get("steps_clean")==0
            and offered.get("state")=="OPEN" and offered.get("effect_authority") is False
            and offer.get("status")=="QUEUED" and offer.get("execution_id")==receipt["execution_id"]
            and offer.get("head_sha")==prior["source_head_sha"]
            and str(offer.get("run_id"))==prior["source_run_id"],
            "ARTIFACT_CARRIER_SCOPE_UNATTESTED")
    result={k:v for k,v in prior.items() if k!="receipt"}
    result["tracking_transport_correction"]={"source_mandate":proof["mandate"],
        "target_mandate":mandate,"reason":code,"effect_authority":False}
    if config_correction is not None:
        result["tracking_transport_correction"].update(source_run_id=prior["source_run_id"],
                                                       archive_digest=prior["archive_digest"])
    require(tracking_correction_valid(result,mandate),"ARTIFACT_CARRIER_SCOPE_UNATTESTED")
    return result


def consolidate_recovery_archives(archives,initial=None):
    """Validate the cumulative chain across channels, including zero-use runs."""
    prior=initial
    for item in archives:
        if item.get("continuity_kind")=="VERIFIED_TERMINAL_NO_REPAIR_ARCHIVE_GAP":
            require(initial is None and prior is not None and "program_transfer" not in prior
                    and re.fullmatch(r"sha256:[0-9a-f]{64}",prior.get("archive_digest",""))
                    and item["mandate"]==(prior.get("tracking_transport_correction",{}).get("target_mandate")
                                         or prior["proof"]["mandate"])
                    and item["additional_repair_attempts"]==0 and item["archive_created"] is False
                    and item["historical_approvals_transfer"] is False and item["effect_authority"] is False
                    and item["run_id"] not in [g["run_id"] for g in prior.get("verified_terminal_archive_gaps",[])],
                    "ARTIFACT_CARRIER_SCOPE_UNATTESTED")
            prior={**prior,"verified_terminal_archive_gaps":prior.get("verified_terminal_archive_gaps",[])+[item]}
            continue
        proof=item["proof"]
        ledger=proof["ledger_readback"]
        if "tracking_transport_correction" in item:
            require(prior is None and tracking_correction_valid(item,item["tracking_transport_correction"]["target_mandate"]),
                    "ARTIFACT_CARRIER_SCOPE_UNATTESTED")
        require(proof["prior_archive_digest"]==(prior["archive_digest"] if prior else None)
                and ledger["inherited_attempts_used"]==(prior["proof"]["attempts_used"] if prior else 0)
                and (prior is None or proof["mandate"]==(
                    prior.get("program_transfer",{}).get("target_mandate") or
                    prior.get("tracking_transport_correction",{}).get("target_mandate") or prior["proof"]["mandate"]))
                and proof.get("verified_terminal_archive_gaps",[])==
                    (prior.get("verified_terminal_archive_gaps",[]) if prior else [])
                and proof["attempts_used"]==ledger["inherited_attempts_used"]+ledger["attempts_used"]
                and 0<=proof["attempts_used"]<=3,"ARTIFACT_CARRIER_SCOPE_UNATTESTED")
        prior={**item,"verified_terminal_archive_gaps":proof["verified_terminal_archive_gaps"]} if proof.get("verified_terminal_archive_gaps") else item
    return prior

def pase_setup_failure_before_admission(source,log,run_id):
    """Positive terminal traceback + exact old source, not receipt absence.

    Only failures in catalog bootstrap or read-only historical archive lookup
    before admission may be excluded. A missing admitted archive is fatal.
    """
    import ast
    try:
        if ("in __enter__" not in log or "with runtime() as admitted_recovery:" not in log
                or "NATIVE_PG17_ADMISSION_OPEN=" in log or "LF_RECOVERY_INCIDENT=" in log):
            return False
        tree=ast.parse(source)
        runtime=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=="runtime")
        open_call=[n.lineno for n in ast.walk(runtime) if isinstance(n,ast.Call)
                   and isinstance(n.func,ast.Name) and n.func.id=="open_carrier"]
        def frame(function,statement):
            return re.findall(r'File "[^"\n]+/sandbox/lf_contract_gate_test/nucleo_ci/pase_recovery\.py", line (\d+), in '
                              +function+r'\s*\n[^\n]*'+re.escape(statement),log)
        setup='psql(name,(RUNTIME/(part+".sql")).read_text(encoding="utf-8"))'
        match=frame("runtime",setup)
        if len(match)==1 and len(open_call)==1:
            line=int(match[0])
            calls=[n for n in ast.walk(runtime) if isinstance(n,ast.Call)
                   and n.lineno==line and isinstance(n.func,ast.Name) and n.func.id=="psql"]
            expected=ast.parse(setup).body[0].value
            if (len(calls)==1 and line<open_call[0]
                    and ast.dump(calls[0],include_attributes=False)==ast.dump(expected,include_attributes=False)):
                return re.search(r"subprocess\.CalledProcessError: Command '\[.*'lf-native-"
                                 +re.escape(str(run_id))+r"'.*'psql'.*\]' returned non-zero exit status 3\.",log) is not None
        # A failed read of earlier recovery evidence cannot have reserved a
        # new attempt. Each underlying earlier run is still verified in order.
        open_frame=frame("runtime","eid,init,step=open_carrier(receiver,config,consumer)")
        prior_frame=frame("open_carrier",'prior=m["previous_recovery_receipt"](receiver,mandate)')
        if len(open_frame)!=1 or len(prior_frame)!=1 or open_call!=[int(open_frame[0])]:
            return False
        opener=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=="open_carrier")
        def call_lines(name):
            return [n.lineno for n in ast.walk(opener) if isinstance(n,ast.Call)
                    and isinstance(n.func,ast.Subscript) and isinstance(n.func.value,ast.Name)
                    and n.func.value.id=="m" and isinstance(n.func.slice,ast.Constant)
                    and n.func.slice.value==name]
        prior_line=call_lines("previous_recovery_receipt")
        admit_line=call_lines("admit_operation")
        return (prior_line==[int(prior_frame[0])] and len(admit_line)==1
                and prior_line[0]<admit_line[0]
                and "RuntimeError: ARTIFACT_CARRIER_SCOPE_UNATTESTED" in log)
    except (SyntaxError,StopIteration,ValueError,TypeError):
        return False

def terminal_actions_job_log(receiver,job):
    """Official read-only Actions logs endpoint. Follow its short-lived
    redirect without forwarding the existing GitHub token to the blob host.
    Callers must establish terminal job/run status first.
    """
    import gzip
    import io
    import urllib.error
    import urllib.parse
    import urllib.request
    if job.get("status")!="completed":
        return None
    token=os.environ.get("GH_TOKEN")
    if not token:
        return None
    class NoRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self,*args,**kwargs):
            return None
    url="https://api.github.com/repos/"+receiver.repo+"/actions/jobs/"+str(job["id"])+"/logs"
    request=urllib.request.Request(url,headers={"Authorization":"Bearer "+token,
        "Accept":"application/vnd.github+json","X-GitHub-Api-Version":"2022-11-28"})
    limit=8_000_000
    try:
        try:
            response=urllib.request.build_opener(NoRedirect()).open(request,timeout=30)
        except urllib.error.HTTPError as exc:
            if exc.code not in (301,302,303,307,308):
                print("LF_PASE_TERMINAL_LOG_HTTP_STATUS="+str(exc.code),flush=True)
                return None
            signed=exc.headers.get("Location","")
            parsed=urllib.parse.urlsplit(signed)
            if parsed.scheme!="https" or not parsed.netloc or parsed.username or parsed.password:
                return None
            # The GitHub-authorized signed URL requires no additional credential.
            response=urllib.request.urlopen(urllib.request.Request(signed),timeout=30)
        with response:
            raw=response.read(limit+1)
        if len(raw)>limit:
            return None
        if raw.startswith(b"\x1f\x8b"):
            with gzip.GzipFile(fileobj=io.BytesIO(raw)) as stream:
                raw=stream.read(limit+1)
        return raw if 0<len(raw)<=limit else None
    except (OSError,ValueError,urllib.error.URLError) as exc:
        print("LF_PASE_TERMINAL_LOG_TRANSPORT="+type(exc).__name__,flush=True)
        return None

def verified_pase_bootstrap_failure(receiver,run,job):
    if not (run.get("status")=="completed" and job.get("status")=="completed"
            and job.get("conclusion")=="failure"
            and any(s.get("name")==PASE_RECOVERY_STEP and s.get("conclusion")=="failure"
                    for s in job.get("steps",[]))):
        return False
    root=Path(__file__).resolve().parents[4]
    path="sandbox/lf_contract_gate_test/nucleo_ci/pase_recovery.py"
    source=subprocess.run(["git","show",run["head_sha"]+":"+path],cwd=root,
                          capture_output=True,text=True,timeout=30,check=False)
    if source.returncode!=0:
        print("LF_PASE_PRE_ADMISSION_PROOF source_read_failed=true run_id="+str(run["id"]),flush=True)
        return False
    # The native carrier uses the existing Actions read credential. Use the
    # official endpoint's redirect explicitly instead of relying on gh's
    # handling of signed download locations.
    logs=terminal_actions_job_log(receiver,job)
    if logs is None:
        print("LF_PASE_PRE_ADMISSION_PROOF terminal_log_read_failed=true run_id="+str(run["id"]),flush=True)
        return False
    if not pase_setup_failure_before_admission(source.stdout,logs.decode("utf-8","replace"),run["id"]):
        print("LF_PASE_PRE_ADMISSION_PROOF terminal_trace_unverified=true run_id="+str(run["id"]),flush=True)
        return False
    print("LF_PASE_PRE_ADMISSION_SETUP_FAILURE="+compact({"run_id":run["id"],"job_id":job["id"],
          "head_sha":run["head_sha"],"terminal_log_sha256":hashlib.sha256(logs).hexdigest(),
          "admission_started":False,"attempts_charged":False}),flush=True)
    return True

def native_setup_failure_before_admission(source,log):
    """Prove the old native runner failed before either parent or child admission."""
    import ast
    try:
        if any(marker in log for marker in (
                "NATIVE_PG17_ADMISSION_OPEN=", "NATIVE_PG17_CLAIMED=",
                "NATIVE_PG17_CONSUMED=", "NATIVE_CLAIM_TRANSPORT=",
                "LF_HARNESS_NATIVE_EXIT_NOT_COMPLETE=", "LF_RECOVERY_INCIDENT=",
                "NATIVE_PG17_PARENT_TERMINAL=")):
            return False
        lines=source.splitlines()
        try:
            tree=ast.parse(source)
        except SyntaxError as exc:
            # A source file that cannot be parsed cannot reach any admission.
            # Accept it only when the terminal Actions traceback binds the exact
            # runner path, source line and SyntaxError message.
            if not isinstance(exc.lineno,int) or not (0<exc.lineno<=len(lines)):
                return False
            normalized=re.sub(r'(?m)^\S+Z[ \t]+','',log)
            terminal=normalized.rsplit("Traceback (most recent call last):",1)[-1]
            source_line=lines[exc.lineno-1].strip()
            pattern=(r'File "[^"\n]+/sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner\.py", line '
                     +str(exc.lineno)+r'[ \t]*\n[ \t]*'+re.escape(source_line)+r'[ \t]*\n'
                     +r'(?:[ \t]*[~^]+[ \t]*\n)*SyntaxError: '+re.escape(exc.msg)+r'[ \t]*$')
            return re.search(pattern,terminal,re.M) is not None
        funcs={n.name:n for n in tree.body if isinstance(n,ast.FunctionDef)}
        def frame(function,statement):
            matches=re.findall(r'File "[^"\n]+/sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner\.py", line (\d+), in '
                               +function+r'\s*\n[^\n]*'+re.escape(statement),log)
            if len(matches)!=1:
                return None
            line=int(matches[0])
            if not (0<line<=len(lines) and lines[line-1].strip()==statement
                    and funcs[function].lineno<line<=funcs[function].end_lineno):
                return None
            return line
        runner=funcs["_run"]
        admissions=[n.lineno for n in ast.walk(runner) if isinstance(n,ast.Call)
                    and isinstance(n.func,ast.Name) and n.func.id=="admit_operation"]
        if not admissions or not frame("run","return _run(receiver,native_dispatch)"):
            return False
        # Bind the multiline historical guard to exact terminal source proof.
        # Only the two known pre-admission prepare_steps call sites qualify.
        code="NATIVE_STEP_CONFIG_INVALID"
        if re.search(r'(?m)^(?:\S+Z\s+)?RuntimeError: '+code+r'\s*$',log):
            normalized=re.sub(r'(?m)^\S+Z[ \t]+','',log)
            traceback=normalized.rsplit("Traceback (most recent call last):",1)[-1]
            terminal=re.search(r'(?m)^RuntimeError: '+code+r'[ \t]*$',traceback)
            if terminal is None or "Traceback (most recent call last):" not in normalized:
                return False
            stack=traceback[:terminal.start()]
            if re.search(r'(?m)^RuntimeError:',stack):
                return False
            records=list(re.finditer(
                r'(?m)^[ \t]*File "[^"\n]+/sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner\.py", line (\d+), in (\w+)[ \t]*$',stack))
            if [m.group(2) for m in records]!=["run","_run","prepare_steps","require"]:
                return False
            def exact_excerpt(index,start,end):
                record=records[index]
                if int(record.group(1))!=start or not (0<start<=end<=len(lines)):
                    return False
                stop=records[index+1].start() if index+1<len(records) else len(stack)
                excerpt=[x.strip() for x in stack[record.end():stop].splitlines()
                         if x.strip() and not re.fullmatch(r'[~^]+',x.strip())]
                return excerpt==[x.strip() for x in lines[start-1:end]]
            call_line=int(records[1].group(1))
            sites=[n for n in ast.walk(runner) if isinstance(n,ast.Call)
                   and isinstance(n.func,ast.Name) and n.func.id=="prepare_steps"
                   and len(n.args)==3 and not n.keywords
                   and all(isinstance(a,ast.Name) for a in n.args)
                   and [a.id for a in n.args[:2]]==["receiver","root"]
                   and n.args[2].id in {"steps","parent_steps"} and n.lineno==call_line]
            guards=[n for n in ast.walk(funcs["prepare_steps"]) if isinstance(n,ast.Call)
                    and isinstance(n.func,ast.Name) and n.func.id=="require"
                    and len(n.args)==2 and not n.keywords
                    and isinstance(n.args[1],ast.Constant) and n.args[1].value==code]
            if len(sites)!=1 or len(guards)!=1 or call_line>=min(admissions):
                return False
            guard=guards[0]
            if re.search(r'(?m)^(?:Traceback \(most recent call last\):|RuntimeError:)',traceback[terminal.end():]):
                return False
            return (bool(frame("require","raise RuntimeError(code)"))
                    and exact_excerpt(0,int(records[0].group(1)),int(records[0].group(1)))
                    and exact_excerpt(1,sites[0].lineno,sites[0].end_lineno)
                    and exact_excerpt(2,guard.lineno,guard.end_lineno)
                    and exact_excerpt(3,int(records[3].group(1)),int(records[3].group(1))))
        # A successor HEAD may arrive while the old run is still reading
        # predecessor archives. Prove the exact call chain before admission;
        # a head-change raised after admission must retain its archive.
        normalized=re.sub(r'(?m)^\S+Z[ \t]+','',log)
        if "Traceback (most recent call last):" in normalized:
            final_stack=normalized.rsplit("Traceback (most recent call last):",1)[-1]
            terminal=re.search(r'(?m)^RuntimeError: NATIVE_HEAD_CHANGED[ \t]*$',final_stack)
            if terminal is not None:
                records=list(re.finditer(
                    r'(?m)^[ \t]*File "[^"\n]+/sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner\.py", line (\d+), in (\w+)[ \t]*$',
                    final_stack[:terminal.start()]))
                expected=[("run","return _run(receiver,native_dispatch)"),
                    ("_run",("prior=previous_recovery_receipt(receiver,mandate,config_correction=config_correction)"
                             if len(records)==4 and frame("_run","prior=previous_recovery_receipt(receiver,mandate,config_correction=config_correction)")==int(records[1].group(1))
                             else "prior=previous_recovery_receipt(receiver,mandate)")),
                    ("previous_recovery_receipt",'require_current(receiver,"NATIVE_HEAD_CHANGED")'),
                    ("require_current","raise RuntimeError(code)")]
                return ([x.group(2) for x in records]==[x[0] for x in expected]
                        and all(frame(fn,statement)==int(rec.group(1))
                                for rec,(fn,statement) in zip(records,expected))
                        and int(records[1].group(1))<min(admissions)
                        and not re.search(r'(?m)^(?:Traceback \(most recent call last\):|RuntimeError:)',
                                          final_stack[terminal.end():]))
        checks=(("require_current(receiver,\"NATIVE_OPERATION_CONFIG_INVALID\")",
                 "require_current","NATIVE_OPERATION_CONFIG_INVALID"),
                ("prior=previous_recovery_receipt(receiver,mandate)",
                 "previous_recovery_receipt","ARTIFACT_CARRIER_SCOPE_UNATTESTED"),
                ("prior=previous_recovery_receipt(receiver,mandate,config_correction=config_correction)",
                 "previous_recovery_receipt","ARTIFACT_CARRIER_SCOPE_UNATTESTED"),
                ("verify_native_tracking_issue(receiver)",
                 "verify_native_tracking_issue","NATIVE_TRACKING_ISSUE_NOT_AUTHORIZED"),
                ("program=verify_program_stage(program_api,receiver,config,mandate)",
                 "verify_program_stage","NATIVE_PROGRAM_STAGE_REJECTED"),
                ("prior=verify_program_recovery(receiver,program,mandate)",
                 "verify_program_recovery","NATIVE_PROGRAM_STAGE_REJECTED"))
        for statement,callee,code in checks:
            line=frame("_run",statement)
            if line is None or line>=min(admissions):
                continue
            # Require the actual terminal exception and an exact callee frame;
            # no generic skip for timeout, cancelled, missing, or corrupt archive.
            if not re.search(r'(?m)^(?:\S+Z\s+)?RuntimeError: '+re.escape(code)+r'\s*$',log):
                continue
            if callee=="require_current":
                return bool(frame(callee,"raise RuntimeError(code)"))
            if callee=="verify_native_tracking_issue":
                return (bool(frame(callee,'require(authorized,"NATIVE_TRACKING_ISSUE_NOT_AUTHORIZED")'))
                        and bool(frame("require","raise RuntimeError(code)")))
            if callee in ("verify_program_stage","verify_program_recovery"):
                # Read-only pre-admission rejection: no consumption was recorded.
                return bool(frame(callee,'require(False,"NATIVE_PROGRAM_STAGE_REJECTED")')
                            and frame("require","raise RuntimeError(code)"))
            # A chained archive rejection ("raise RuntimeError(code) from exc") prints
            # the cause first; only the final traceback is the terminal stack.
            last=re.sub(r'(?m)^\S+Z[ \t]+','',log).rsplit("Traceback (most recent call last):",1)[-1]
            matches=re.findall(r'File "[^"\n]+/sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner\.py", line (\d+), in previous_recovery_receipt\s*\n',last)
            if len(matches)!=1:
                return False
            inner=int(matches[0])
            if not funcs[callee].lineno<inner<=funcs[callee].end_lineno:
                return False
            if re.search(r'File "[^"\n]+", line \d+, in require\s*\n',last):
                return bool(frame("require","raise RuntimeError(code)"))
            allowed={"raise RuntimeError(code) from exc","raise RuntimeError(code) from correction_exc"}
            if not 0<inner<=len(lines) or lines[inner-1].strip() not in allowed:
                return False
            chained=re.search(r'line '+str(inner)+r', in previous_recovery_receipt\s*\n[ \t]*'
                              +re.escape(lines[inner-1].strip())+r'[ \t]*\n'
                              r'(?:[ \t]*[~^]+[ \t]*\n)*RuntimeError: '+re.escape(code)+r'[ \t]*
        return False
    except (SyntaxError,KeyError,ValueError,TypeError):
        return False


def native_cancelled_before_runner_assignment(run,job):
    """Positive Actions metadata proof: the exact terminal job never acquired
    a worker. Missing logs or archives alone are not proof. The caller has
    already verified PR, ancestry and archive absence."""
    return (run.get("status")=="completed" and run.get("conclusion")=="cancelled"
            and run.get("run_attempt")==1 and recovery_channel(run)=="native"
            and type(run.get("id")) is int and run["id"]>0
            and type(job.get("id")) is int and job["id"]>0
            and job.get("run_id")==run["id"] and job.get("run_attempt")==1
            and isinstance(run.get("head_sha"),str)
            and re.fullmatch(r"[a-f0-9]{40}",run["head_sha"]) is not None
            and job.get("head_sha")==run["head_sha"]
            and isinstance(run.get("head_branch"),str) and bool(run["head_branch"])
            and job.get("head_branch")==run["head_branch"]
            and job.get("name")=="LF Harness isolated active native issue receiver"
            and job.get("status")=="completed" and job.get("conclusion")=="cancelled"
            and type(job.get("runner_id")) is int and job["runner_id"]==0
            and type(job.get("runner_group_id")) is int and job["runner_group_id"]==0
            and job.get("runner_name")=="" and job.get("runner_group_name")==""
            and job.get("steps")==[])


def native_specialized_dependency_failure_before_admission(source, log, load_source):
    """Exact historical SALY textual dependency failure; not a generic exemption."""
    import ast
    try:
        if any(marker in log for marker in (
                "NATIVE_PG17_ADMISSION_OPEN=", "NATIVE_PG17_CLAIMED=",
                "NATIVE_PG17_CONSUMED=", "NATIVE_CLAIM_TRANSPORT=",
                "LF_HARNESS_NATIVE_EXIT_NOT_COMPLETE=", "LF_RECOVERY_INCIDENT=",
                "NATIVE_PG17_PARENT_TERMINAL=", "LF_NATIVE_PROGRAM_STAGE_ADMITTED=",
                "NATIVE_OPERATIONAL_PUBLISHED=")):
            return False
        normalized = re.sub(r'(?m)^\S+Z[ \t]+', '', log)
        if "Traceback (most recent call last):" not in normalized:
            return False
        terminal = normalized.rsplit("Traceback (most recent call last):", 1)[-1]
        end = re.search(r"(?m)^ModuleNotFoundError: No module named 'PIL'[ \t]*$", terminal)
        if end is None or re.search(r"(?m)^(?:Traceback|RuntimeError:|ModuleNotFoundError:)", terminal[end.end():]):
            return False
        prefix = "sandbox/lf_contract_gate_test/"
        runner = prefix + "adaptive_harness/native_operational_pg17/runner.py"
        bridge = prefix + "specialist_judges_v1/visual_communication/saly_native_review_bridge_v1.py"
        handoff = "scripts/saly_creative_blueprint_handoff_v1.py"
        cognition = "scripts/saly_creative_cognition_v44.py"
        expected = [(runner, "run", "return _run(receiver,native_dispatch)"),
                    (runner, "_run", 'specialized_prior=saly_review_bridge()["prepare_step"](receiver,steps,parent_steps,program,mandate,read_program_predecessor)'),
                    (bridge, "prepare_step", "packet = source_request(receiver, step, spec)"),
                    (bridge, "source_request", "return request_blueprint(strategy, identity, enriched=True, anti_ai=True,"),
                    (handoff, "request_blueprint", 'payload.update(schema="SALY_ART_BLUEPRINT_REQUEST_V2", instruction=ART_ENRICHED, knowledge=creative_knowledge())'),
                    (handoff, "creative_knowledge", "from saly_creative_cognition_v44 import QUESTIONS, THINKING"),
                    (cognition, "<module>", "from PIL import Image")]
        frames = list(re.finditer(r'(?m)^[ \t]*File "([^"\n]+)", line (\d+), in ([^\n]+?)[ \t]*$', terminal[:end.start()]))
        if len(frames) < len(expected):
            return False
        frames = frames[-len(expected):]
        for index, (frame, (path, function, statement)) in enumerate(zip(frames, expected)):
            old = source if path == runner else load_source(path)
            number = int(frame.group(2))
            if not (isinstance(old, str) and frame.group(1).endswith("/"+path)
                    and frame.group(3) == function and 0 < number <= len(old.splitlines())
                    and old.splitlines()[number-1].strip() == statement):
                return False
            stop = frames[index+1].start() if index+1 < len(frames) else end.start()
            excerpt = [line.strip() for line in terminal[frame.end():stop].splitlines()
                       if line.strip() and not re.fullmatch(r'[~^]+',line.strip())]
            if not excerpt or excerpt[0] != statement:
                return False
        ast_runner = next(n for n in ast.parse(source).body if isinstance(n, ast.FunctionDef) and n.name == "_run")
        admission_lines = [n.lineno for n in ast.walk(ast_runner) if isinstance(n, ast.Call)
                           and isinstance(n.func, ast.Name) and n.func.id == "admit_operation"]
        return bool(admission_lines and ast_runner.lineno < int(frames[1].group(2)) < min(admission_lines))
    except (ValueError, TypeError, KeyError, StopIteration, SyntaxError, AttributeError):
        return False


def verified_native_bootstrap_failure(receiver,run,job):
    """Use positive pre-admission proof, never infer from missing logs."""
    if native_cancelled_before_runner_assignment(run,job):
        print("LF_NATIVE_PRE_ADMISSION_CANCELLED_UNASSIGNED="+compact({
            "run_id":run["id"],"job_id":job["id"],"head_sha":run["head_sha"],
            "terminal_job_metadata_sha256":hashlib.sha256(compact(job).encode()).hexdigest(),
            "runner_id":job["runner_id"],"steps_count":len(job["steps"]),
            "admission_started":False,"attempts_charged":False}),flush=True)
        return True
    if not (run.get("status")=="completed" and run.get("conclusion")=="failure"
            and job.get("status")=="completed" and job.get("conclusion")=="failure"
            and any(s.get("name")=="Actual main and active issue polling with real local dispatch claim"
                    and s.get("conclusion")=="failure" for s in job.get("steps",[]))):
        return False
    root=Path(__file__).resolve().parents[4]
    path="sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner.py"
    source=subprocess.run(["git","show",run["head_sha"]+":"+path],cwd=root,
                          capture_output=True,text=True,timeout=30,check=False)
    if source.returncode!=0:
        return False
    logs=terminal_actions_job_log(receiver,job)
    if logs is None:
        return False
    decoded = logs.decode("utf-8","replace")
    def historical_source(path):
        fetched = subprocess.run(["git","show",run["head_sha"]+":"+path],cwd=root,
                                 capture_output=True,text=True,timeout=30,check=False)
        return fetched.stdout if fetched.returncode==0 else None
    if not (native_setup_failure_before_admission(source.stdout,decoded)
            or native_specialized_dependency_failure_before_admission(source.stdout,decoded,historical_source)):
        return False
    print("LF_NATIVE_PRE_ADMISSION_SETUP_FAILURE="+compact({"run_id":run["id"],"job_id":job["id"],
          "head_sha":run["head_sha"],"terminal_log_sha256":hashlib.sha256(logs).hexdigest(),
          "admission_started":False,"attempts_charged":False}),flush=True)
    return True


def terminal_native_archive_gap(source,logs,run,job,mandate):
    """Recover positive completion evidence, not a replacement archive.

    A terminal direct native evaluation can fail during archive readback
    after consuming every original contract. Only a verified zero-additional-
    repair trajectory may preserve the preceding authenticated archive count.
    Unknown histories, parent/program transfers and absent receipts alone
    remain fail-closed.
    """
    import ast
    if not (isinstance(logs,bytes) and run.get("status")=="completed"
            and run.get("conclusion")=="failure" and run.get("run_attempt")==1
            and run.get("event")=="pull_request" and recovery_channel(run)=="native"
            and run.get("head_repository",{}).get("full_name")==mandate["repository"]
            and run.get("head_branch")==mandate["branch"]
            and any(p.get("number")==mandate["pr_number"] for p in run.get("pull_requests",[]))
            and job.get("status")=="completed" and job.get("conclusion")=="failure"
            and job.get("run_id")==run.get("id") and job.get("head_sha")==run.get("head_sha")
            and job.get("name")=="LF Harness isolated active native issue receiver"
            and any(s.get("name")=="Actual main and active issue polling with real local dispatch claim"
                    and s.get("conclusion")=="failure" for s in job.get("steps",[]))):
        return None
    try:
        log=re.sub(r"(?m)^\S+Z[ \t]+","",logs.decode("utf-8","replace"))
        tree=ast.parse(source)
        funcs={n.name:n for n in tree.body if isinstance(n,ast.FunctionDef)}
        consume=funcs["consume_operation"]
        original=next(n for n in consume.body if isinstance(n,ast.Try))
        def assignment(body,name,call):
            return next(n for n in body if isinstance(n,ast.Assign)
                and len(n.targets)==1 and isinstance(n.targets[0],ast.Name) and n.targets[0].id==name
                and isinstance(n.value,ast.Call) and isinstance(n.value.func,ast.Name) and n.value.func.id==call)
        terminal=assignment(original.body,"exit_gate","terminal_readback")
        checkpoint=assignment(original.body,"continuity","recovery_continuity_checkpoint")
        details=assignment(funcs["recovery_continuity_checkpoint"].body,"details","recovery_attempts_readback")
        query=next(n for n in funcs["recovery_attempts_readback"].body if isinstance(n,ast.Assign)
            and len(n.targets)==1 and isinstance(n.targets[0],ast.Name) and n.targets[0].id=="rb"
            and isinstance(n.value,ast.Call) and isinstance(n.value.func,ast.Attribute)
            and n.value.func.attr=="sql")
        if terminal.lineno>=checkpoint.lineno:
            return None
        # The exact successful-settlement branch exits the inner loop
        # before the only material repair invocation. A consumed-only
        # ledger therefore cannot contain local repair attempts.
        repair=[n for n in ast.walk(consume) if isinstance(n,ast.Call)
            and isinstance(n.func,ast.Name) and n.func.id=="resolve_refusal"]
        settled_if=[n for n in ast.walk(consume) if isinstance(n,ast.If)
            and ast.get_source_segment(source,n.test)=='settled["state"]=="CONSUMED"'
            and any(isinstance(x,ast.Break) for x in n.body)]
        if len(repair)!=1 or len(settled_if)!=1 or repair[0].lineno<=settled_if[0].end_lineno:
            return None
        first=log.split("Traceback (most recent call last):",1)[1].split(
            "During handling of the above exception",1)[0]
        lines=source.splitlines()
        def frame(fn,node):
            return bool(re.search(r'(?m)^[ \t]*File "[^"\n]+/sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner\.py", line '
                +str(node.lineno)+r', in '+fn+r'[ \t]*\n[ \t]*'
                +re.escape(lines[node.lineno-1].strip()),first))
        if not (frame("consume_operation",checkpoint) and frame("recovery_continuity_checkpoint",details)
                and frame("recovery_attempts_readback",query)
                and re.search(r"(?m)^RuntimeError: NATIVE_PG17_SQL_FAILED[ \t]*$",first)
                and "No files were found with the provided path:" in log
                and "native-issue-dispatch-receipt.json. No artifacts will be uploaded." in log):
            return None
        def markers(prefix):
            return [json.loads(line[len(prefix):]) for line in log.splitlines() if line.startswith(prefix)]
        admission=markers("NATIVE_PG17_ADMISSION_OPEN=")
        receipts=markers("NATIVE_PG17_CONSUMED=")
        published=markers("NATIVE_OPERATIONAL_PUBLISHED=")
        eid="EXEC-NATIVE-"+str(run["id"])
        if not (len(admission)==1 and admission[0]["admission"]["execution_id"]==eid
                and admission[0]["admission"]["outcome"]=="ADMITTED"
                and 1<=len(receipts)<=8 and len(published)==2*len(receipts)):
            return None
        def sha(value):
            return isinstance(value,str) and re.fullmatch(r"[0-9a-f]{64}",value) is not None
        if len({r["step_id"] for r in receipts})!=len(receipts) or len({r["attempt_id"] for r in receipts})!=len(receipts):
            return None
        refs=[]
        for i,r in enumerate(receipts):
            state=r["execution_state"]
            last=i==len(receipts)-1
            claim,evaluate=published[2*i:2*i+2]
            c,e=claim["binding"],evaluate["binding"]
            if not (r["state"]=="CONSUMED" and r["execution_id"]==eid and r["effect_authority"] is False
                    and r["independence_attested"] is False
                    and all(sha(r.get(k)) for k in ("receipt_sha256","contract_pin_sha256",
                        "dispatch_claim_sha256","native_judgment_sha256"))
                    and state["execution_id"]==eid and state["effect_authority"] is False
                    and state["ledger"]["attempts"]==i+1 and state["steps_clean"]==i+1
                    and state["steps_total"]==len(receipts) and state["lease"]["held"] is False
                    and state["status"]==("COMPLETED" if last else "IN_PROGRESS")
                    and r["next_cursor"]==(None if last else receipts[i+1]["step_id"])
                    and r["next_offer"]["state"]==("NO_OPEN_DISPATCH" if last else "OPEN")
                    and all(b["execution_id"]==eid and b["parent_execution_id"]==eid
                        and b["head_sha"]==run["head_sha"] and str(b["run_id"])==str(run["id"])
                        and b["pr_number"]==mandate["pr_number"]
                        and b["tracking_issue"]==mandate["tracking_issue"]
                        and b["mandate_sha256"]==mandate["mandate_sha256"]
                        and b["cursor_step"]==r["step_id"] and b["dispatch_id"]==r["dispatch_id"]
                        for b in (c,e))
                    and c["phase"]=="CLAIM" and e["phase"]=="EVALUATE"
                    and e["lease_fence"]==r["lease_fence"]
                    and e["contract_pin_sha256"]==r["contract_pin_sha256"]
                    and e["dispatch_claim_sha256"]==r["dispatch_claim_sha256"]
                    and type(claim["request_comment_id"]) is int and type(evaluate["request_comment_id"]) is int
                    and claim["request_comment_id"]<evaluate["request_comment_id"]
                    and r["evidence_ref"].startswith("github://"+mandate["repository"]+"/issues/comments/")
                    and int(r["evidence_ref"].rsplit("/",1)[1])>evaluate["request_comment_id"]):
                return None
            if not last and (r["next_offer"]["offer"]["dispatch_id"]!=receipts[i+1]["dispatch_id"]
                    or r["next_offer"]["offer"]["cursor_step"]!=receipts[i+1]["step_id"]):
                return None
            refs.append({"step_id":r["step_id"],"receipt_sha256":r["receipt_sha256"],
                         "response_ref":r["evidence_ref"],"attempt_id":r["attempt_id"]})
        return {"continuity_kind":"VERIFIED_TERMINAL_NO_REPAIR_ARCHIVE_GAP",
                "mandate":mandate,"run_id":run["id"],"job_id":job["id"],"head_sha":run["head_sha"],
                "terminal_log_sha256":hashlib.sha256(logs).hexdigest(),
                "source_sha256":hashlib.sha256(source.encode()).hexdigest(),
                "consumed_receipts":refs,"additional_repair_attempts":0,
                "archive_created":False,"historical_approvals_transfer":False,"effect_authority":False}
    except (ValueError,KeyError,TypeError,AttributeError,IndexError,StopIteration,SyntaxError):
        return None


def verified_native_terminal_archive_gap(receiver,run,job,mandate):
    root=Path(__file__).resolve().parents[4]
    path="sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner.py"
    source=subprocess.run(["git","show",run["head_sha"]+":"+path],cwd=root,
                          capture_output=True,text=True,timeout=30,check=False)
    if source.returncode!=0:
        return None
    logs=terminal_actions_job_log(receiver,job)
    if logs is None:
        return None
    return terminal_native_archive_gap(source.stdout,logs,run,job,mandate)


def prior_runs_of_current_pr(runs,pr_created_at,current_run):
    """A reused branch keeps earlier PRs' runs, and GitHub may list the newer
    open PR on them. A run created before this PR existed cannot be one of its
    attempts; it is excluded instead of being read as a foreign archive."""
    return [r for r in runs if type(r.get("id")) is int and r["id"]<int(current_run)
            and isinstance(r.get("created_at"),str) and r["created_at"]>=pr_created_at]


def previous_recovery_receipt(receiver,mandate,initial=None,*,tracking_correction=None,config_correction=None):
    """Read all prior eligible native/PASE archives for this exact mandate."""
    import urllib.parse
    started=time.monotonic()
    root=f"repos/{receiver.repo}/actions"
    current=receiver.gh(f"{root}/runs/{receiver.run}")
    code="ARTIFACT_CARRIER_SCOPE_UNATTESTED"
    require(str(current.get("id"))==receiver.run and current.get("head_sha")==receiver.head
            and current.get("event")=="pull_request" and current.get("head_branch")==receiver.branch
            and current.get("run_attempt")==1 and recovery_channel(current) is not None,code)
    def all_rows(endpoint,key):
        pages=receiver.gh(endpoint,"--paginate","--slurp")
        require(isinstance(pages,list) and bool(pages),code)
        rows=[x for page in pages for x in page[key]]
        require(all(page.get("total_count")==len(rows) for page in pages)
                and len({x["id"] for x in rows})==len(rows),code)
        return rows
    q=urllib.parse.urlencode({"branch":receiver.branch,"event":"pull_request","per_page":100})
    runs=all_rows(f"{root}/runs?{q}","workflow_runs")
    pr=receiver.gh(f"repos/{receiver.repo}/pulls/{receiver.pr_number}")
    require(pr.get("number")==receiver.pr_number and isinstance(pr.get("created_at"),str),code)
    older=sorted((r for r in prior_runs_of_current_pr(runs,pr["created_at"],receiver.run)
                  if recovery_channel(r) is not None),key=lambda r:r["id"])
    archives=[]
    proven_pre_admission=0
    helper=runpy.run_path(str(Path(__file__).with_name("native_response.py")))
    for run in older:
        if run.get("head_repository",{}).get("full_name")!=receiver.repo:
            continue
        prs=run.get("pull_requests",[])
        if prs and not any(x.get("number")==receiver.pr_number for x in prs):
            continue
        channel=recovery_channel(run)
        # Historical reruns mutate aggregate metadata to the latest attempt.
        # Preserve ordinary attempt-1 runs as-is (including in-flight fixtures);
        # pin to the immutable attempt-1 endpoint only after a rerun exists.
        if run.get("run_attempt")!=1:
            run=receiver.gh(f"{root}/runs/{run['id']}/attempts/1")
        require(run.get("run_attempt")==1 and recovery_channel(run)==channel,code)
        # Inspect status only until terminal. A skipped opposite channel has
        # no carrier; it must not wait on unrelated jobs in the same workflow.
        while True:
            jobs=all_rows(f"{root}/runs/{run['id']}/attempts/1/jobs?per_page=100","jobs")
            if channel=="native" and any(j.get("name")=="LF Harness isolated active native issue receiver"
                    and j.get("conclusion")=="skipped" for j in jobs):
                break
            # Ordinary PASE may wait for this native carrier's admission.
            # The ordinary regression and governed replay are mutually
            # exclusive in PASE. An observed ordinary execution or explicitly
            # skipped replay proves this run is not a recovery archive carrier.
            # Do not wait for it, or both workflows can wait on one another.
            if channel=="pase" and any(ordinary_pase_without_recovery(j) for j in jobs):
                break
            if run.get("status")=="completed":
                break
            require_current(receiver,"NATIVE_HEAD_CHANGED")
            time.sleep(5)
            refreshed=receiver.gh(f"{root}/runs/{run['id']}")
            run=(receiver.gh(f"{root}/runs/{run['id']}/attempts/1")
                 if refreshed.get("run_attempt")!=1 else refreshed)
        selected=recovery_job(jobs,channel)
        if not selected:
            continue
        require(run.get("status")=="completed" and run.get("run_attempt")==1
                and recovery_channel(run)==channel
                and any(x.get("number")==receiver.pr_number for x in prs)
                and len(selected)==1 and selected[0].get("status")=="completed"
                and selected[0].get("head_sha")==run.get("head_sha")
                and selected[0].get("run_id")==run["id"],code)
        old=run["head_sha"]
        compare=receiver.gh(f"repos/{receiver.repo}/compare/{old}...{receiver.head}")
        require(compare.get("status") in ("ahead","identical") and compare.get("behind_by")==0
                and compare.get("merge_base_commit",{}).get("sha")==old,code)
        artifacts=all_rows(f"{root}/runs/{run['id']}/artifacts?per_page=100","artifacts")
        found=[a for a in artifacts if a.get("name")=="lf-native-issue-receiver-receipt"]
        if not found:
            # Only a positive, exact pre-admission failure proof can explain
            # an absent archive. Both carrier channels preserve earlier
            # admitted archives and the cumulative repair budget.
            verifier=verified_pase_bootstrap_failure if channel=="pase" else verified_native_bootstrap_failure
            if verifier(receiver,run,selected[0]):
                proven_pre_admission+=1
                continue
            gap=verified_native_terminal_archive_gap(receiver,run,selected[0],mandate) if channel=="native" else None
            if gap is not None:
                again=receiver.gh(f"{root}/runs/{run['id']}")
                require(again.get("head_sha")==old and again.get("run_attempt")==1
                        and again.get("status")=="completed" and recovery_channel(again)==channel,code)
                archives.append(gap)
                print("LF_NATIVE_TERMINAL_ARCHIVE_GAP="+compact(gap),flush=True)
                continue
        require(len(found)==1 and type(found[0].get("id")) is int,code)
        downloaded=subprocess.run(["gh","api",f"{root}/artifacts/{found[0]['id']}/zip"],
            capture_output=True,check=False,timeout=30)
        require(downloaded.returncode==0,"NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:COMMAND_FAILED")
        try:
            prior=helper["read_recovery_archive"](downloaded.stdout,found[0],run,mandate)
        except (ValueError,KeyError,TypeError,OSError) as exc:
            source=tracking_correction
            declared=None
            if (config_correction is not None and str(run["id"])==config_correction["source_run_id"]
                    and found[0].get("digest")==config_correction["archive_digest"]):
                source={**mandate,"mandate_sha256":config_correction["source_mandate_sha256"]}
                declared=config_correction
            if source is None or channel!="native" or selected[0].get("conclusion")!="failure":
                raise RuntimeError(code) from exc
            try:
                original=helper["read_recovery_archive"](downloaded.stdout,found[0],run,
                    source,include_receipt=True)
                prior=qualify_tracking_transport_correction(original,mandate,config_correction=declared)
                if declared is not None:
                    print("LF_NATIVE_ZERO_USE_CONFIG_RECONCILED="+compact({
                        "source_run_id":prior["source_run_id"],"archive_digest":prior["archive_digest"],
                        "correction":prior["tracking_transport_correction"],"attempts_used":prior["proof"]["attempts_used"],
                        "historical_approvals_transfer":False,"effect_authority":False}),flush=True)
            except (ValueError,KeyError,TypeError,OSError,RuntimeError) as correction_exc:
                raise RuntimeError(code) from correction_exc
        again=receiver.gh(f"{root}/runs/{run['id']}")
        if again.get("run_attempt")!=1:
            again=receiver.gh(f"{root}/runs/{run['id']}/attempts/1")
        require(again.get("head_sha")==old and again.get("run_attempt")==1
                and again.get("status")=="completed" and recovery_channel(again)==channel,code)
        archives.append(prior)
    if config_correction is not None:
        require(any(a.get("tracking_transport_correction",{}).get("reason")=="NATIVE_MANDATE_CONFIG_ZERO_USE_CORRECTION"
                    and a.get("source_run_id")==config_correction["source_run_id"]
                    and a.get("archive_digest")==config_correction["archive_digest"] for a in archives),code)
    result=consolidate_recovery_archives(archives,initial)
    print("LF_NATIVE_HISTORY_TIMING="+compact({
        "eligible_runs":len(older),"verified_archives":len(archives),
        "proven_pre_admission":proven_pre_admission,
        "elapsed_ms":round((time.monotonic()-started)*1000),
        "effect_authority":False}),flush=True)
    return result


def program_prior_recovery(receiver,program,mandate):
    """Resolve each exact predecessor before admission; no partial consumption."""
    if program is None or not program["predecessors"]:
        return None
    binding=admitted_program_binding(program)
    priors=[read_program_predecessor(receiver,program,mandate,predecessor)
            for predecessor in program["predecessors"]]
    if len(priors)==1:
        return priors[0]
    return combine_program_recovery(priors,binding,mandate)


def combine_program_recovery(priors,binding,mandate):
    """Conservative sum of authenticated cumulative snapshots, not a new ledger.

    Shared ancestry is charged conservatively until attempt-level identity
    can prove deduplication. This can refuse a join, never mint budget.
    """
    code="ARTIFACT_CARRIER_SCOPE_UNATTESTED"
    predecessors=binding["predecessors"]
    require(len(priors)==len(predecessors)>1,code)
    sources=[]
    for prior,predecessor in zip(priors,predecessors):
        proof=prior["proof"]
        transfer=prior["program_transfer"]
        require(transfer=={"target_mandate":mandate,"program_binding":binding,
                           "predecessor":predecessor,"effect_authority":False}
                and proof["mandate"]==predecessor["local_mandate"]
                and proof["effect_authority"] is False
                and proof["historical_approvals_transfer"] is False
                and prior["effect_authority"] is False
                and type(proof["attempts_used"]) is int and 0<=proof["attempts_used"]<=3
                and re.fullmatch(r"sha256:[0-9a-f]{64}",prior["archive_digest"]),code)
        sources.append({"predecessor":predecessor,"archive_digest":prior["archive_digest"],
                        "artifact_id":prior["artifact_id"],"source_run_id":prior["source_run_id"],
                        "source_head_sha":prior["source_head_sha"],"attempts_used":proof["attempts_used"]})
    require(len({x["archive_digest"] for x in sources})==len(sources)
            and len({x["source_run_id"] for x in sources})==len(sources),code)
    used=sum(x["attempts_used"] for x in sources)
    require(used<=3,"PROGRAM_RECOVERY_JOIN_BUDGET_EXHAUSTED")
    transfer={"target_mandate":mandate,"program_binding":binding,"sources":sources,
              "effect_authority":False}
    return {"proof":{"mandate":mandate,"scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT",
                     "attempts_used":used,"last_failures":{},
                     "historical_approvals_transfer":False,"effect_authority":False},
            "archive_digest":"sha256:"+hashlib.sha256(compact(transfer).encode()).hexdigest(),
            "program_transfer":transfer,"effect_authority":False}


def read_program_predecessor(receiver,program,mandate,predecessor,*,include_receipt=False):
    code="ARTIFACT_CARRIER_SCOPE_UNATTESTED"
    api=runpy.run_path(str(Path(__file__).with_name("program_continuity.py")))
    item={k:predecessor[k] for k in ("exit_comment_id","receipt_sha256")}
    material=api["read_exit"](receiver,item)
    run_id=material.get("run_id")
    require(isinstance(run_id,str) and run_id.isdigit() and int(run_id)<int(receiver.run),code)
    root=f"repos/{receiver.repo}/actions"
    source=receiver.gh(f"{root}/runs/{run_id}")
    require(str(source.get("id"))==run_id and source.get("status")=="completed"
            and source.get("conclusion")=="success" and recovery_channel(source) is not None,code)
    def rows(endpoint,key):
        pages=receiver.gh(endpoint,"--paginate","--slurp")
        require(isinstance(pages,list) and bool(pages),code)
        out=[x for page in pages for x in page[key]]
        require(all(page.get("total_count")==len(out) for page in pages)
                and len({x["id"] for x in out})==len(out),code)
        return out
    jobs=recovery_job(rows(f"{root}/runs/{run_id}/attempts/1/jobs?per_page=100","jobs"),recovery_channel(source))
    require(len(jobs)==1 and jobs[0].get("status")=="completed"
            and jobs[0].get("conclusion")=="success" and str(jobs[0].get("run_id"))==run_id
            and jobs[0].get("head_sha")==source.get("head_sha"),code)
    found=[a for a in rows(f"{root}/runs/{run_id}/artifacts?per_page=100","artifacts")
           if a.get("name")=="lf-native-issue-receiver-receipt"]
    require(len(found)==1 and type(found[0].get("id")) is int,code)
    downloaded=subprocess.run(["gh","api",f"{root}/artifacts/{found[0]['id']}/zip"],
        capture_output=True,check=False,timeout=30)
    require(downloaded.returncode==0,code)
    helper=runpy.run_path(str(Path(__file__).with_name("native_response.py")))
    try:
        prior=helper["read_program_recovery_archive"](downloaded.stdout,found[0],source,
            material,predecessor,admitted_program_binding(program),mandate,include_receipt=include_receipt)
    except (ValueError,KeyError,TypeError,OSError) as exc:
        raise RuntimeError(code) from exc
    require(receiver.gh(f"{root}/runs/{run_id}")==source
            and api["read_exit"](receiver,item)==material,code)
    return prior


def verify_program_recovery(receiver,program,mandate):
    """Read-only predecessor/attempt lineage check; preserve D07 pre-entry proof."""
    try:
        seed=program_prior_recovery(receiver,program,mandate)
        return previous_recovery_receipt(receiver,mandate,seed)
    except RuntimeError as exc:
        reason=str(exc)
    print("NATIVE_PROGRAM_STAGE_REJECTED="+compact({"reason":reason,"effect_authority":False}),flush=True)
    require(False,"NATIVE_PROGRAM_STAGE_REJECTED")


def bind_prior_recovery(receiver,eid,mandate,prior):
    """Bind evidence only to a new, already admitted isolated execution.
    This is the direct-construction alternative to the product carrier PIN;
    never import the old cursor, lease, judgment or effect permission.
    """
    if prior is None:
        return
    proof=prior["proof"]
    require(len(compact(prior).encode())<=22000,"ARTIFACT_CARRIER_REQUEST_INVALID")
    transfer=prior.get("program_transfer")
    joined=transfer is not None and "sources" in transfer
    require(((proof["mandate"]==mandate or tracking_correction_valid(prior,mandate)) if transfer is None else
             transfer.get("target_mandate")==mandate
             and transfer.get("effect_authority") is False
             and (proof["mandate"]==mandate if joined else
                  transfer.get("predecessor",{}).get("local_mandate")==proof["mandate"]))
            and proof["effect_authority"] is False
            and proof["historical_approvals_transfer"] is False
            and prior["effect_authority"] is False
            and (joined or (proof["source_head_sha"]==prior["source_head_sha"]
                            and proof["source_run_id"]==prior["source_run_id"])),
            "ARTIFACT_CARRIER_SCOPE_UNATTESTED")
    rb=receiver.sql("""WITH inserted AS (
      INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
      SELECT e.execution_id,'ARTIFACT','native-recovery-prior',
        private.lf_canonical_sha256_v1(:'prior'::jsonb),:'prior'::jsonb,p.stage
      FROM public.lf_operation_execution e
      JOIN private.lf_execution_pins_v1 p ON p.execution_id=e.execution_id AND p.pin_kind='OPERATION_REVISION'
      WHERE e.execution_id=:'eid' AND e.status='IN_PROGRESS'
        AND e.manifest->>'native_sandbox'='true' AND e.manifest->>'cost_mode'='ZERO_COST_ONLY'
        AND e.manifest->>'candidate_head_sha'=:'head' AND e.manifest->>'run_id'=:'run_id'
        AND e.manifest->'direct_mandate'=:'mandate'::jsonb
        AND (NOT (:'prior'::jsonb ? 'program_transfer') OR
          ((:'prior'::jsonb)#>'{program_transfer,target_mandate}'=e.manifest->'direct_mandate'
           AND (:'prior'::jsonb)#>'{program_transfer,program_binding}'=e.manifest->'native_program_binding'
           AND (((:'prior'::jsonb)#>'{program_transfer,predecessor}'=e.manifest#>'{native_program_binding,predecessors,0}'
             AND jsonb_array_length(e.manifest#>'{native_program_binding,predecessors}')=1
             AND (:'prior'::jsonb)#>'{program_transfer,predecessor,local_mandate}'=(:'prior'::jsonb)#>'{proof,mandate}')
             OR (jsonb_array_length(e.manifest#>'{native_program_binding,predecessors}')>1
               AND (:'prior'::jsonb)#>'{proof,mandate}'=e.manifest->'direct_mandate'
               AND (SELECT jsonb_agg(x->'predecessor' ORDER BY n) FROM
                 jsonb_array_elements((:'prior'::jsonb)#>'{program_transfer,sources}') WITH ORDINALITY AS q(x,n))
                 =e.manifest#>'{native_program_binding,predecessors}'
               AND (SELECT sum((x->>'attempts_used')::int) FROM
                 jsonb_array_elements((:'prior'::jsonb)#>'{program_transfer,sources}') AS q(x))
                 =((:'prior'::jsonb)#>>'{proof,attempts_used}')::int
               AND ((:'prior'::jsonb)#>>'{proof,attempts_used}')::int BETWEEN 0 AND 3))))
        AND (NOT (:'prior'::jsonb ? 'tracking_transport_correction') OR
          (NOT (:'prior'::jsonb ? 'program_transfer')
           AND (:'prior'::jsonb)#>'{tracking_transport_correction,target_mandate}'=e.manifest->'direct_mandate'
           AND (:'prior'::jsonb)#>'{tracking_transport_correction,source_mandate}'=(:'prior'::jsonb)#>'{proof,mandate}'
           AND ((:'prior'::jsonb)#>>'{tracking_transport_correction,reason}'='NATIVE_TRACKING_ISSUE_NOT_AUTHORIZED'
             OR ((:'prior'::jsonb)#>>'{tracking_transport_correction,reason}'='NATIVE_MANDATE_CONFIG_ZERO_USE_CORRECTION'
               AND (((:'prior'::jsonb)#>'{proof,mandate}')-'mandate_sha256'::text)=((e.manifest->'direct_mandate')-'mandate_sha256'::text)
               AND (:'prior'::jsonb)#>>'{proof,mandate,mandate_sha256}'<>e.manifest#>>'{direct_mandate,mandate_sha256}'
               AND (:'prior'::jsonb)#>'{tracking_transport_correction,source_run_id}'=(:'prior'::jsonb)->'source_run_id'
               AND (:'prior'::jsonb)#>'{tracking_transport_correction,archive_digest}'=(:'prior'::jsonb)->'archive_digest'))
           AND (:'prior'::jsonb)#>'{tracking_transport_correction,effect_authority}'='false'::jsonb
           AND (:'prior'::jsonb)#>'{proof,attempts_used}'='0'::jsonb
           AND (:'prior'::jsonb)#>'{proof,last_failures}'='{}'::jsonb
           AND (:'prior'::jsonb)#>'{proof,prior_archive_digest}'='null'::jsonb))
        AND p.pin_sha256=public.lf_operation_revision_sha256_v1(e.operation_code)
        AND NOT EXISTS (SELECT 1 FROM private.lf_execution_pins_v1 q
          WHERE q.execution_id=e.execution_id AND q.pin_key='native-recovery-prior')
      RETURNING pin_payload,pin_sha256
    ) SELECT coalesce((SELECT jsonb_build_object('payload',pin_payload,'sha256',pin_sha256)
      FROM inserted),'{}'::jsonb);""",eid,"",prior=compact(prior),mandate=compact(mandate),run_id=receiver.run)
    require(rb.get("payload")==prior and re.fullmatch(r"[0-9a-f]{64}",rb.get("sha256","")),
            "ARTIFACT_CARRIER_SCOPE_UNATTESTED")


def recovery_continuity_checkpoint(receiver,eid,history,prior_child,init):
    """Read current ledger before teardown; evidence for the next revision only."""
    mandate=init.get("direct_mandate")
    if not isinstance(mandate,dict):
        return None
    details=recovery_attempts_readback(receiver,eid,history,prior_child,details=True)
    previous=details.get("prior_recovery")
    prior=previous["proof"] if previous else {}
    inherited=prior.get("attempts_used",0)
    require(previous==init.get("prior_recovery"),"ARTIFACT_CARRIER_SCOPE_UNATTESTED")
    # Cross-operation lineage carries the budget, never the predecessor's
    # judgments, cursor, failed artifact or repair authority.
    last={} if previous and previous.get("program_transfer") else dict(prior.get("last_failures",{}))
    role=init.get("mandate_role","child")
    for h in history:
        key=role+":"+h["binding"]["cursor_step"]
        if h.get("receipt",{}).get("state")=="CONSUMED":
            last.pop(key,None)
        else:
            rb=(h.get("recovery_block") or {}).get("refusal")
            if rb is None and h.get("repairs"):
                rb=h["repairs"][-1].get("refusal")
            if h is history[-1] and h.get("receipt",{}).get("state")=="BLOCKED":
                observed=repair_readback(receiver,h["binding"])
                if observed:
                    rb=observed
            if rb and all(re.fullmatch(r"[0-9a-f]{64}",rb.get(k) or "")
                          for k in ("artifact_sha256","error_sha256")):
                last[key]={**rb,"outcome":rb["attempt_outcome"],"identity_verifiable":True}
    if prior_child is not None:
        child_proof=prior_child.get("recovery_continuity",{})
        for k in list(last):
            if k.startswith("child:"):
                last.pop(k)
        last.update({k:v for k,v in child_proof.get("last_failures",{}).items()
                     if k.startswith("child:")})
    external_key="external:"+role
    # Only query the additional pin family when it exists in the same ledger.
    # The result readback determines whether a failed artifact is still pending.
    external=receiver.sql("""SELECT coalesce((SELECT jsonb_build_object('incident',p.pin_payload->'incident',
      'result',(SELECT x.pin_payload#>>'{record,state}' FROM private.lf_execution_pins_v1 x
          WHERE x.execution_id=p.execution_id AND x.pin_key='native-external-result:'||split_part(p.pin_key,':',2)
          AND x.pin_sha256=private.lf_canonical_sha256_v1(x.pin_payload)))
      FROM private.lf_execution_pins_v1 p WHERE p.execution_id=:'eid'
      AND p.pin_key LIKE 'native-external-repair:%'
      AND p.pin_sha256=private.lf_canonical_sha256_v1(p.pin_payload)
      ORDER BY p.seq DESC LIMIT 1),'{}'::jsonb);""",eid,"")
    if external.get("incident"):
        if external.get("result")=="REVALIDATED":
            last.pop(external_key,None)
        else:
            last[external_key]=external["incident"]
    if prior_child is not None:
        child_last=prior_child.get("recovery_continuity",{}).get("last_failures",{})
        if "external:child" in child_last:
            last["external:child"]=child_last["external:child"]
    parent=init.get("local_parent_execution_id",eid)
    parent_rb=receiver.sql("""SELECT coalesce((SELECT jsonb_build_object(
        'execution_id',p.execution_id,'request_sha256',p.request_sha256,
        'operation_revision_sha256',r.pin_sha256,'scope',p.manifest->'direct_mandate')
      FROM public.lf_operation_execution p
      JOIN private.lf_execution_pins_v1 r ON r.execution_id=p.execution_id AND r.pin_kind='OPERATION_REVISION'
      WHERE p.execution_id=:'parent' AND p.manifest->'direct_mandate'=:'mandate'::jsonb
        AND p.manifest->>'native_sandbox'='true' AND p.manifest->>'cost_mode'='ZERO_COST_ONLY'
        AND p.manifest->>'candidate_head_sha'=:'head' AND p.manifest->>'run_id'=:'run_id'
        AND r.pin_sha256=public.lf_operation_revision_sha256_v1(p.operation_code)
        AND (p.execution_id=:'eid' OR
          private.lf_native_sandbox_parent_link_v1(:'eid')->>'parent_execution_id'=p.execution_id)),'{}'::jsonb);""",
      eid,"",parent=parent,mandate=compact(mandate),run_id=receiver.run)
    require(parent_rb.get("execution_id")==parent and parent_rb.get("scope")==mandate
            and all(re.fullmatch(r"[0-9a-f]{64}",parent_rb.get(k) or "")
                    for k in ("request_sha256","operation_revision_sha256")),
            "NATIVE_PROJECTION_PARENT_SCOPE_UNVERIFIED")
    # Do not nest earlier archives indefinitely; preserve their exact digest and
    # count while the current archive holds the current ledger readback.
    ledger={k:v for k,v in details.items() if k!="prior_recovery"}
    return {"mandate":mandate,"scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT",
            "source_head_sha":receiver.head,"source_run_id":receiver.run,
            "local_parent_execution_id":parent,"parent_readback":parent_rb,
            "attempts_used":inherited+details["attempts_used"],"last_failures":last,
            "ledger_readback":ledger,"prior_archive_digest":previous["archive_digest"] if previous else None,
            "historical_approvals_transfer":False,"effect_authority":False,
            **({"verified_terminal_archive_gaps":previous["verified_terminal_archive_gaps"]}
               if previous and previous.get("verified_terminal_archive_gaps") else {}),
            **({"program_binding":init["program_admission_readback"]["execution_program"]}
               if "program_admission_readback" in init else {})}


def recovery_attempts_readback(receiver,eid,history,prior_child=None,*,details=False):
    """Count issued repair pins in the admitted local parent/child mandate.
    A new workflow must supply its own verified durable carrier; this query
    never adopts a foreign execution or historical approval.
    """
    prior_history=prior_child["history"] if prior_child is not None else []
    if not callable(getattr(receiver,"sql",None)):
        used=sum(len(h.get("repairs",[])) for h in prior_history+history)
        return {"attempts_used":used,"inherited_attempts_used":0,"prior_recovery":None} if details else used
    child=prior_child.get("execution_id") if prior_child is not None else ""
    require(isinstance(child,str) and (prior_child is None or bool(child)),
            "NATIVE_PROJECTION_PARENT_SCOPE_UNVERIFIED")
    rb=receiver.sql("""WITH scope AS (
      SELECT e.execution_id FROM public.lf_operation_execution e
      WHERE e.execution_id=:'eid' AND e.manifest->>'native_sandbox'='true'
        AND e.manifest->>'cost_mode'='ZERO_COST_ONLY'
        AND e.manifest->>'candidate_head_sha'=:'head' AND e.manifest->>'run_id'=:'run_id'
        AND (:'child'='' OR
          (private.lf_native_sandbox_parent_link_v1(e.execution_id)->>'parent_execution_id'=e.execution_id
           AND private.lf_native_sandbox_parent_link_v1(e.execution_id)->>'child_execution_id'=:'child'))
      UNION ALL
      SELECT c.execution_id FROM public.lf_operation_execution c
      WHERE c.execution_id=:'child' AND c.status='COMPLETED'
        AND c.manifest->>'native_sandbox'='true' AND c.manifest->>'cost_mode'='ZERO_COST_ONLY'
        AND c.manifest->>'candidate_head_sha'=:'head' AND c.manifest->>'run_id'=:'run_id'
        AND private.lf_native_sandbox_parent_link_v1(c.execution_id)->>'parent_execution_id'=:'eid'
    ), prior AS (
      SELECT p.pin_payload AS payload,
        p.pin_sha256=private.lf_canonical_sha256_v1(p.pin_payload)
        AND ((NOT (p.pin_payload ? 'program_transfer')
              AND NOT (p.pin_payload ? 'tracking_transport_correction')
              AND p.pin_payload#>'{proof,mandate}'=e.manifest->'direct_mandate')
          OR (NOT (p.pin_payload ? 'program_transfer')
              AND p.pin_payload#>'{tracking_transport_correction,target_mandate}'=e.manifest->'direct_mandate'
              AND p.pin_payload#>'{tracking_transport_correction,source_mandate}'=p.pin_payload#>'{proof,mandate}'
              AND ((p.pin_payload#>>'{tracking_transport_correction,reason}'='NATIVE_TRACKING_ISSUE_NOT_AUTHORIZED'
                     AND p.pin_payload#>>'{proof,mandate,tracking_issue}'<>e.manifest#>>'{direct_mandate,tracking_issue}')
                   OR (p.pin_payload#>>'{tracking_transport_correction,reason}'='NATIVE_MANDATE_CONFIG_ZERO_USE_CORRECTION'
                     AND p.pin_payload#>>'{proof,mandate,tracking_issue}'=e.manifest#>>'{direct_mandate,tracking_issue}'
                     AND p.pin_payload#>>'{proof,mandate,mandate_sha256}'<>e.manifest#>>'{direct_mandate,mandate_sha256}'
                     AND p.pin_payload#>'{tracking_transport_correction,source_run_id}'=p.pin_payload->'source_run_id'
                     AND p.pin_payload#>'{tracking_transport_correction,archive_digest}'=p.pin_payload->'archive_digest'))
              AND p.pin_payload#>'{tracking_transport_correction,effect_authority}'='false'::jsonb
              AND p.pin_payload#>'{proof,attempts_used}'='0'::jsonb
              AND p.pin_payload#>'{proof,last_failures}'='{}'::jsonb
              AND p.pin_payload#>'{proof,prior_archive_digest}'='null'::jsonb
              AND ((p.pin_payload#>'{proof,mandate}')-'tracking_issue'::text-'mandate_sha256'::text)
                  =((e.manifest->'direct_mandate')-'tracking_issue'::text-'mandate_sha256'::text))
          OR (p.pin_payload#>'{program_transfer,target_mandate}'=e.manifest->'direct_mandate'
            AND p.pin_payload#>'{program_transfer,program_binding}'=e.manifest->'native_program_binding'
            AND p.pin_payload#>'{program_transfer,effect_authority}'='false'::jsonb
            AND ((jsonb_array_length(e.manifest#>'{native_program_binding,predecessors}')=1
              AND p.pin_payload#>'{program_transfer,predecessor}'=e.manifest#>'{native_program_binding,predecessors,0}'
              AND p.pin_payload#>'{program_transfer,predecessor,local_mandate}'=p.pin_payload#>'{proof,mandate}')
              OR (jsonb_array_length(e.manifest#>'{native_program_binding,predecessors}')>1
                AND p.pin_payload#>'{proof,mandate}'=e.manifest->'direct_mandate'
                AND (SELECT jsonb_agg(x->'predecessor' ORDER BY n) FROM
                  jsonb_array_elements(p.pin_payload#>'{program_transfer,sources}') WITH ORDINALITY AS q(x,n))
                  =e.manifest#>'{native_program_binding,predecessors}'
                AND (SELECT sum((x->>'attempts_used')::int) FROM
                  jsonb_array_elements(p.pin_payload#>'{program_transfer,sources}') AS q(x))
                  =(p.pin_payload#>>'{proof,attempts_used}')::int
                AND (p.pin_payload#>>'{proof,attempts_used}')::int BETWEEN 0 AND 3))))
        AND p.pin_payload#>>'{proof,scope}'='PUBLIC_SOURCE_SANDBOX_NON_EFFECT'
        AND p.pin_payload#>'{proof,historical_approvals_transfer}'='false'::jsonb
        AND p.pin_payload#>'{proof,effect_authority}'='false'::jsonb
        AND p.pin_payload->'effect_authority'='false'::jsonb AS verified
      FROM scope s JOIN public.lf_operation_execution e USING(execution_id)
      JOIN private.lf_execution_pins_v1 p USING(execution_id)
      WHERE s.execution_id=:'eid' AND p.pin_kind='ARTIFACT' AND p.pin_key='native-recovery-prior'
    ), repair AS (
      SELECT p.pin_sha256=private.lf_canonical_sha256_v1(p.pin_payload)
          AND a.attempt_id IS NOT NULL AND a.identity_verifiable AS verified,
        coalesce(a.reuse_decision='REUSE_ARTIFACT_REJUDGE'
          AND src.identity_verifiable AND a.artifact_equal_to_reuse_source IS TRUE
          AND src.step_id=a.step_id AND src.operation_code=a.operation_code
          AND a.build_sha256=src.build_sha256 AND a.artifact_sha256=src.artifact_sha256
          AND a.evaluation_sha256<>src.evaluation_sha256,false) AS rejudge
      FROM scope s JOIN private.lf_execution_pins_v1 p USING(execution_id)
      LEFT JOIN private.lf_operation_step_attempts_v1 a ON a.execution_id=p.execution_id
        AND a.attempt_id::text=p.pin_payload#>>'{refusal,attempt_id}'
        AND a.step_id=p.pin_payload->>'step_id'
        AND a.outcome IN ('BLOCKED','RETURN','FAIL')
      LEFT JOIN private.lf_operation_step_attempts_v1 src ON src.attempt_id=a.would_reuse_from_attempt_id
      WHERE p.pin_kind='ARTIFACT' AND p.pin_key LIKE 'native-repair:%'
      UNION ALL
      SELECT (p.pin_sha256=private.lf_canonical_sha256_v1(p.pin_payload)
          AND p.pin_payload->'mandate'=e.manifest->'direct_mandate'
          AND p.pin_payload->>'revision'=r.pin_sha256
          AND r.pin_sha256=public.lf_operation_revision_sha256_v1(e.operation_code)
          AND p.pin_payload#>>'{incident,mandate}'=e.manifest#>>'{direct_mandate,mandate_sha256}'
          AND p.pin_payload#>'{incident,identity_verifiable}'='true'::jsonb
          AND p.pin_payload#>'{observation,verified}'='true'::jsonb
          AND p.pin_payload#>'{observation,terminal}'='true'::jsonb
          AND p.pin_payload#>'{observation,incident}'=p.pin_payload->'incident'
          AND p.pin_payload#>>'{observation,head_sha}'=e.manifest->>'candidate_head_sha'
          AND p.pin_payload->'effect_authority'='false'::jsonb
          AND p.pin_payload->'production_write'='false'::jsonb) IS TRUE AS verified,
          false AS rejudge
      FROM scope s JOIN public.lf_operation_execution e USING(execution_id)
      JOIN private.lf_execution_pins_v1 p USING(execution_id)
      JOIN private.lf_execution_pins_v1 r ON r.execution_id=e.execution_id AND r.pin_kind='OPERATION_REVISION'
      WHERE p.pin_kind='ARTIFACT' AND p.pin_key LIKE 'native-external-repair:%'
    ) SELECT jsonb_build_object('scope_count',(SELECT count(*) FROM scope),
      'total',count(*),'verified',count(*) FILTER (WHERE verified IS TRUE),
      'attempts_used',count(*) FILTER (WHERE verified IS TRUE AND NOT rejudge),
      'rejudges',count(*) FILTER (WHERE verified IS TRUE AND rejudge),
      'prior_count',(SELECT count(*) FROM prior),
      'prior_verified',(SELECT count(*) FROM prior WHERE verified IS TRUE),
      'prior_recovery',(SELECT payload FROM prior WHERE verified IS TRUE LIMIT 1)) FROM repair;""",
      eid,"",child=child,run_id=receiver.run)
    require(isinstance(rb,dict) and rb.get("scope_count")== (2 if prior_child is not None else 1)
            and type(rb.get("total")) is int and rb.get("verified")==rb["total"]
            and type(rb.get("attempts_used")) is int and type(rb.get("rejudges")) is int
            and rb["attempts_used"]>=0 and rb["rejudges"]>=0
            and rb["attempts_used"]+rb["rejudges"]==rb["total"],
            "NATIVE_PROJECTION_PARENT_SCOPE_UNVERIFIED")
    prior_count=rb.get("prior_count",0)
    previous=rb.get("prior_recovery")
    require(type(prior_count) is int and prior_count in (0,1)
            and rb.get("prior_verified",0)==prior_count
            and (prior_count==0)==(previous is None),
            "ARTIFACT_CARRIER_SCOPE_UNATTESTED")
    inherited=previous["proof"]["attempts_used"] if previous else 0
    require(type(inherited) is int and 0<=inherited<=3,"ARTIFACT_CARRIER_SCOPE_UNATTESTED")
    rb["inherited_attempts_used"]=inherited
    return rb if details else rb["attempts_used"]+inherited


def require_recovery_budget(consumer,policy,used):
    recovery=consumer["bounded_recovery_settings"](policy,attempts_used=used)
    require(recovery["remaining"]>0,
            "NATIVE_REPAIR_REQUIRES_GOVERNED_HANDOFF:"+
            ("AUTOMATIC_RECOVERY_DISABLED" if not recovery["enabled"]
             else "REPAIR_BUDGET_EXHAUSTED"))
    return recovery


def consume_operation(receiver,native_dispatch,consumer,owner,eid,steps,init,receipt_path,prior_child=None,
                      before_dispatch=None,specialized_prior=None):
    history=[]
    offer=init["offer"]
    inherited=init.get("prior_recovery")
    if inherited:
        bind_prior_recovery(receiver,eid,init["direct_mandate"],inherited)
    try:
        # Post-admission hooks (e.g. staged-program successor claim) run inside
        # the existing checkpoint boundary, so a failure leaves a recovery receipt.
        if before_dispatch is not None:
            before_dispatch()
        d06_ci=None
        # Additive P3 candidate binding. The policy and exact admitted operation
        # determine whether CI is applicable; legacy work without the candidate
        # source retains its original gate. No production path is installed.
        ci_module=init["modular_configuration"]["snapshot"]["policy_payload"]["modules"].get("ci")
        candidate=Path(__file__).resolve().parents[2]/"transversal_assets/d06_live_ci.py"
        if candidate.is_file() and isinstance(ci_module,dict) and ci_module.get("activation")!="DISABLED":
            d06_ci=runpy.run_path(str(candidate))["consume_live_ci"](receiver,eid,init,native_wait_policy())
            if d06_ci["receipt"].get("decision") not in ("LEGACY","PERMITIR"):
                error=RuntimeError("D06_CI_CONTINUATION_REQUIRED:"+compact(d06_ci["receipt"]))
                error.wait_evidence={"next_action":(d06_ci["receipt"].get("wait") or {}).get("next_action")
                    or "RECOVER_AUTHORIZED_CONTINUATION","d06_ci":d06_ci}
                raise error
        while offer["state"]=="OPEN":
            o=offer["offer"]; did=o["dispatch_id"]; cursor=o["cursor_step"]
            binding={"execution_id":eid,"dispatch_id":did,"cursor_step":cursor,"head_sha":receiver.head,
                     "event_sha":receiver.event_sha,"run_id":receiver.run,"pr_number":receiver.pr_number,
                     "tracking_issue":receiver.issue,"phase":"CLAIM","offer_sha256":offer["offer_sha256"]}
            if isinstance(init.get("direct_mandate"),dict):
                binding.update(mandate_sha256=init["direct_mandate"]["mandate_sha256"],
                               parent_execution_id=init["local_parent_execution_id"])
            request={"schema_version":"LF_HARNESS_NATIVE_OPERATIONAL_HANDOFF_V1","binding":binding,
                     "task":{"offer":o,"instruction":"Reclama este despacho exacto en la sesión nativa activa; aún no emitas juicio."},
                     "reply_format":{"intent":"CLAIM","dispatch_id":did,"offer_sha256":offer["offer_sha256"]},"effect_authority":False}
            ack=native_dispatch(request)
            require_current(receiver,"NATIVE_HEAD_CHANGED")
            require(ack["material"]==request["reply_format"],"NATIVE_CLAIM_RESPONSE_MISMATCH")
            claimed=receiver.sql("SELECT public.lf_native_sandbox_claim_v1(:'eid',:'did'::bigint,:'offer',:'native_owner',:'claim_ref',:'ttl'::int);",
              eid,cursor,did=str(did),offer=offer["offer_sha256"],native_owner=owner,claim_ref=ack["response_ref"],ttl=os.environ.get("LF_NATIVE_LEASE_TTL","240"))
            require(claimed["state"]=="CLAIMED" and claimed["dispatch_claim"]["lease_fence"]>0,"NATIVE_CLAIM_NOT_ATTESTED")
            print("NATIVE_PG17_CLAIMED="+compact(claimed),flush=True)
            bind={**binding,"phase":"EVALUATE","contract_pin_sha256":claimed["contract_pin_sha256"],
                  "dispatch_claim_sha256":claimed["dispatch_claim_sha256"],"lease_fence":claimed["dispatch_claim"]["lease_fence"]}
            task={"contract":claimed["contract"],"dispatch_claim":claimed["dispatch_claim"],"prior_receipts":list(history),
                  "instruction":"Evalúa realmente los criterios registrados en la sesión activa, usando los archivos exactos y los recibos anteriores. No declares independencia."}
            history.append({"binding":bind,"contract":claimed["contract"],"claim":claimed["dispatch_claim"],"receipt":{"state":"CLAIMED_NOT_CONSUMED"}})
            reply_format={"verdict":"PASS | FAIL | BLOCKED","findings":[{"criterion":"exact criterion","verdict":"PASS | FAIL | BLOCKED","reason":"actual evidence and conclusion","evidence_ref":"exact registered ref"}]}
            if claimed["contract"]["task"].get("kind")=="BUILD_CANDIDATE":
                reply_format["candidate_sha"]="exact off-branch single-parent candidate commit; do not move active head"
            if "specialized_review" in claimed["contract"]["task"]:
                task["instruction"] += (" Construye el request exacto desde las fuentes fijadas y ejecuta el juez SALY completo. "
                    "Conserva el recibo de ciclo íntegro en output_path mediante un commit candidato de un solo padre, "
                    "usando envelope del bridge. Recobra prior cuando exista; añade una sola evaluación real. "
                    "El PASS del carrier significa recibo válido, no aprobación artística. No publiques imágenes privadas.")
            handoff={"schema_version":"LF_HARNESS_NATIVE_OPERATIONAL_HANDOFF_V1","binding":bind,"task":task,
                     "reply_format":reply_format,"effect_authority":False}
            # Exercise refusal on the *same live dispatch* before publication, not a separate fixture.
            try:
                native_dispatch({**handoff,"binding":{**bind,"lease_fence":bind["lease_fence"]+1}})
            except RuntimeError as exc:
                if str(exc)=="SUPERSEDED_BY_MERGE":
                    raise
                require(str(exc)=="NATIVE_CONTRACT_CLAIM_READBACK_REQUIRED","NATIVE_WRONG_FENCE_REFUSAL_MISMATCH")
            else:
                raise RuntimeError("NATIVE_WRONG_FENCE_NOT_REFUSED")
            history[-1]["wrong_fence_emission_refused"]=True
            answer=native_dispatch(handoff)
            while True:
                ans=answer["material"]; ref=answer["response_ref"]
                digest=receiver.sql("SELECT to_jsonb(private.lf_canonical_sha256_v1(:'answer'::jsonb));",eid,cursor,answer=compact(ans))
                evidence={"native_judgment":ans,"native_receipt":{"dispatch_id":did,"lease_fence":bind["lease_fence"],
                    "contract_pin_sha256":bind["contract_pin_sha256"],"dispatch_claim_sha256":bind["dispatch_claim_sha256"],
                    "response_ref":ref,"judgment_sha256":digest,"native_owner_verified":True,"independence_attested":False}}
                if d06_ci is not None:
                    evidence["d06_ci_receipts"]=d06_ci["records"]
                if "repair_receipt" in answer:
                    require(answer["repair_receipt"]["corrected_judgment_sha256"]==digest,
                            "NATIVE_REPAIR_CORRECTED_DIGEST_MISMATCH")
                    evidence["native_receipt"]["repair_receipt_sha256"]=answer["repair_receipt_sha256"]
                if claimed["contract"]["task"].get("kind")=="BUILD_CANDIDATE":
                    require(ans.get("verdict")=="PASS","NATIVE_BUILD_REQUIRES_ACTUAL_CANDIDATE")
                    candidate=verify_candidate(receiver,claimed["contract"],ans,
                                               specialized_prior=specialized_prior)
                    if "specialized_review_artifact" in candidate:
                        # Keep the full public JSON in the existing receipt archive,
                        # not a large SQL argument or another persistence ledger.
                        history[-1]["specialized_review_artifact"]=candidate.pop("specialized_review_artifact")
                    evidence["candidate_artifact"]=candidate
                    history[-1]["verified_candidate_artifact"]=candidate
                    history[-1]["native_response_ref"]=ref
                require_current(receiver,"NATIVE_HEAD_CHANGED")
                settled=receiver.sql(r"""BEGIN;
                  SET LOCAL ROLE service_role;
                  SELECT public.lf_harness_record_step_leased_v1(:'eid',:'cursor',:'ref',:'evidence'::jsonb,:'eid',:'native_owner',:'fence'::bigint) AS result \gset
                  SELECT public.lf_native_sandbox_settle_v1(:'eid',:'did'::bigint,:'native_owner',:'fence'::bigint,:'result'::jsonb);
                  COMMIT;""",eid,cursor,ref=ref,evidence=compact(evidence),native_owner=owner,fence=str(bind["lease_fence"]),did=str(did))
                print("NATIVE_PG17_CONSUMED="+compact(settled),flush=True)
                history[-1].update({"native_response_ref":ref,"receipt":settled})
                if settled["state"]=="CONSUMED":
                    if d06_ci is not None:
                        read=receiver.sql("SELECT evidence_payload->'d06_ci_receipts' FROM public.lf_operation_execution_steps WHERE execution_id=:'eid' AND step_id=:'cursor';",eid,cursor)
                        require(read==d06_ci["records"],"D06_CI_LEASED_RECORDER_READBACK_MISMATCH")
                        history[-1]["d06_ci_recorder_readback"]=read
                    if "repair_receipt" in answer:
                        proof=answer["repair_receipt"].get("recovery_evidence")
                        if isinstance(proof,dict):
                            recovered={**proof,"revalidation":"CONSUMED",
                                "settlement_receipt_sha256":settled.get("receipt_sha256"),
                                "corrected_judgment_sha256":digest}
                            if callable(consumer.get("prepare_learning")) and recovered.get("error_sha256"):
                                recovered["learning_preparation"]=consumer["prepare_learning"](
                                    {"state":"JUDGMENT_CONSISTENT","verdict":"FAIL",
                                     "recovery_evidence":dict(recovered)},ref)
                            history[-1]["recovery_evidence"]=recovered
                    break
                require(claimed["contract"]["task"]["kind"]=="EVALUATE",
                        "NATIVE_BUILD_REPAIR_REQUIRES_GOVERNED_HANDOFF")
                # The same admitted mandate shares one budget across its steps
                # and its verified child, not a new budget per refusal/dispatch.
                budget=recovery_attempts_readback(receiver,eid,history,prior_child,details=True)
                previous=budget.get("prior_recovery")
                require(previous==inherited,"ARTIFACT_CARRIER_SCOPE_UNATTESTED")
                used=budget["attempts_used"]+budget["inherited_attempts_used"]
                if previous and not previous.get("program_transfer"):
                    prior_failure=previous["proof"]["last_failures"].get(
                        init.get("mandate_role","child")+":"+cursor)
                    if prior_failure and not history[-1].get("repairs"):
                        history[-1]["prior_revision_attempt"]=prior_failure
                require_recovery_budget(consumer,init["modular_configuration"]["snapshot"]["policy_payload"],used)
                answer=resolve_refusal(receiver,native_dispatch,consumer,handoff,settled,ans,history[-1])
            offer=resolve_consumed_successor(receiver,eid,settled,steps)
        final=receiver.sql("""SELECT jsonb_build_object('execution',public.lf_harness_execution_state_v1(:'eid'),
         'dispatches',(SELECT jsonb_agg(to_jsonb(d) ORDER BY dispatch_id) FROM private.lf_harness_dispatch_v1 d WHERE execution_id=:'eid'),
         'attempts',(SELECT jsonb_agg(jsonb_build_object('attempt_id',attempt_id,'step_id',step_id,'outcome',outcome,'identity_verifiable',identity_verifiable) ORDER BY attempt_id) FROM private.lf_operation_step_attempts_v1 WHERE execution_id=:'eid'),
         'contracts_issued',(SELECT count(*) FROM private.lf_execution_pins_v1 WHERE execution_id=:'eid' AND pin_key LIKE 'native-contract:%'),
         'contracts_consumed',(SELECT count(*) FROM private.lf_execution_pins_v1 WHERE execution_id=:'eid' AND pin_key LIKE 'native-consumed:%'),
         'repair_pins',(SELECT coalesce(jsonb_agg(jsonb_build_object('key',pin_key,'sha256',pin_sha256,
           'payload',pin_payload,'verified',pin_sha256=private.lf_canonical_sha256_v1(pin_payload)) ORDER BY seq),'[]'::jsonb)
           FROM private.lf_execution_pins_v1 WHERE execution_id=:'eid'
             AND (pin_key LIKE 'native-repair:%' OR pin_key LIKE 'native-repair-consumed:%')));""",eid,"")
        exit_gate=terminal_readback(final,history,steps,eid,offer)
        snapshot=modular_policy_readback(receiver,eid)
        require(snapshot==init["modular_configuration"],"NATIVE_MODULAR_POLICY_READBACK_CHANGED")
        receipt={"state":"LOCAL_PG17_NATIVE_OPERATION_COMPLETED","execution_id":eid,"history":history,"final":final,"exit_gate":exit_gate,
         "admission":init["admission"],"modular_configuration":snapshot,"head_sha":receiver.head,"run_id":receiver.run,
         "independent_judge_attested":False,"official_edge_oidc_attested":False,"effect_authority":False,
         "production_write":False,"paid_model_api_calls":0,"schema_projection":True}
        if d06_ci is not None:
            receipt["d06_ci"]=d06_ci
        continuity=recovery_continuity_checkpoint(receiver,eid,history,prior_child,init)
        if continuity is not None:
            receipt["recovery_continuity"]=continuity
        receipt_path.write_text(compact(receipt)+"\n")
        print("LF_HARNESS_NATIVE_OPERATIONAL_RECEIPT="+compact(receipt),flush=True)
        return receipt
    except Exception as exc:
        if str(exc)=="SUPERSEDED_BY_MERGE":
            raise
        checkpoint=failure_checkpoint(receiver,eid,history,offer,str(exc))
        wait_evidence=getattr(exc,"wait_evidence",None)
        if isinstance(wait_evidence,dict):
            checkpoint["wait_readback"]=wait_evidence
            checkpoint["exit_gate"]["next_action"]=wait_evidence["next_action"]
        if _is_claim_qualification_pending(exc):
            gate=checkpoint["exit_gate"]
            state=(gate.get("canonical_readback") or {}).get("execution") or {}
            require(state.get("status")=="IN_PROGRESS" and state.get("lease",{}).get("held") is False
                    and state.get("cursor_step")==exc.evidence["binding"]["cursor_step"]
                    and not history,"NATIVE_CLAIM_QUALIFICATION_STATE_UNVERIFIED")
            gate.update(state="NONTERMINAL_CLAIM_PUBLISHED",qualification_only=True,
                        durable_resume_attested=False,
                        next_action="REENTER_AUTHORIZED_NATIVE_CARRIER_AND_CONSUME_FRESH_CLAIM")
            checkpoint["claim_qualification"]=exc.evidence
        for h in history:
            evidence=(h.get("recovery_block") or {}).get("recovery_evidence")
            if evidence and callable(consumer.get("prepare_learning")) and h.get("native_response_ref"):
                evidence["learning_preparation"]=consumer["prepare_learning"](
                    {"state":"JUDGMENT_CONSISTENT","verdict":"FAIL",
                     "recovery_evidence":dict(evidence)},h["native_response_ref"])
        if prior_child is not None:
            checkpoint["child_receipt"]=prior_child
        # A failing continuity readback must not erase the actual observed
        # checkpoint. This provisional archive never claims verified recovery.
        receipt_path.write_text(compact(checkpoint)+"\n")
        continuity=recovery_continuity_checkpoint(receiver,eid,history,prior_child,init)
        if continuity is not None:
            checkpoint["recovery_continuity"]=continuity
        receipt_path.write_text(compact(checkpoint)+"\n")
        print("LF_HARNESS_NATIVE_EXIT_NOT_COMPLETE="+compact(checkpoint["exit_gate"]),flush=True)
        raise

def ensure_active_parent(receiver,parent,binding,first_step,admission):
    """Verify the parent created by the existing disposable admission before admitting its child."""
    readback=receiver.sql("""SELECT jsonb_build_object(
      'state',public.lf_harness_execution_state_v1(e.execution_id),
      'request_sha256',e.request_sha256,
      'parent_binding',e.manifest->'native_parent_binding',
      'revision_sha256',public.lf_operation_revision_sha256_v1(e.operation_code))
      FROM public.lf_operation_execution e WHERE e.execution_id=:'eid';""",parent,"") or {}
    state=readback.get("state") or {}
    revisions=[p.get("sha256") for p in admission.get("pins",[]) if p.get("kind")=="OPERATION_REVISION"]
    revision=readback.get("revision_sha256") or ""
    require(admission.get("outcome")=="ADMITTED"
            and admission.get("execution_id")==parent==binding.get("parent_execution_id")==state.get("execution_id")
            and state.get("status")=="IN_PROGRESS" and state.get("closed_state")=="ACTIVE"
            and state.get("cursor_step")==first_step and state.get("effect_authority") is False
            and re.fullmatch(r"[0-9a-f]{64}",revision) and revisions==[revision]
            and readback.get("parent_binding")==binding
            and readback.get("request_sha256")==binding.get("parent_request_sha256"),
            "PARENT_EXECUTION_ENSURE_ACTIVE_READBACK_REQUIRED")


def parent_activation_readback(bound,binding,child):
    # Authority comes from the same PG17 transaction, never from a percentage
    # or an assertion in a response. This checks the carrier's exact readback.
    gate=child["exit_gate"]
    proof=bound.get("proof") or {}
    offer=bound.get("offer") or {}
    require(bound.get("state") in {"BOUND","REPLAY_BOUND"}
            and bound.get("effect_authority") is False
            and proof.get("effect_authority") is False
            and proof.get("binding")==binding
            and proof.get("child_execution_id")==child.get("execution_id")==binding["child_execution_id"]
            and gate.get("state")=="TERMINAL_READBACK_VERIFIED"
            and gate.get("open_dispatches")==0 and gate.get("lease_held") is False
            and proof.get("child_contracts_consumed")==gate.get("contracts_consumed")
            and proof.get("child_receipt_sha256s")==[h["receipt"]["receipt_sha256"] for h in child["history"]]
            and isinstance(bound.get("proof_sha256"),str)
            and re.fullmatch(r"[0-9a-f]{64}",bound["proof_sha256"])
            and offer.get("state")=="OPEN"
            and offer.get("offer",{}).get("execution_id")==binding["parent_execution_id"],
            "NATIVE_PARENT_CONTINUATION_READBACK_REQUIRED")
    return offer

def _run(receiver,native_dispatch):
    require(os.environ.get("SUPABASE_ENV")=="sandbox" and os.environ.get("LF_COST_MODE")=="ZERO_COST_ONLY"
            and os.environ.get("LF_NATIVE_OPERATIONAL_SANDBOX")=="true","NATIVE_SANDBOX_REQUIRED")
    root=Path.cwd()
    event=json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text())
    raw=event["pull_request"]["body"]
    matches=re.findall(r"(?ms)^<!-- LF_NATIVE_OPERATION_CONFIG\n(.*?)\n-->\s*$",raw)
    require(len(matches)==1,"NATIVE_OPERATION_CONFIG_REQUIRED")
    config=json.loads(matches[0]); steps=config["steps"]
    require(config.get("scope")=="PUBLIC_SOURCE_SANDBOX_NON_EFFECT","NATIVE_OPERATION_CONFIG_INVALID")
    require_current(receiver,"NATIVE_OPERATION_CONFIG_INVALID")
    verify_native_tracking_issue(receiver)
    mandate=direct_mandate_identity(receiver,config)
    tracking_correction=None
    if "tracking_issue_correction" in config:
        old_issue=config["tracking_issue_correction"]
        require(type(old_issue) is int and old_issue>0 and old_issue!=receiver.issue
                and "program" not in config and "parent_steps" not in config,
                "NATIVE_OPERATION_CONFIG_INVALID")
        tracking_correction=direct_mandate_identity(receiver,config,tracking_issue=old_issue)
    config_correction=config.get("mandate_config_correction")
    if "mandate_config_correction" in config:
        require(isinstance(config_correction,dict)
                and set(config_correction)=={"source_mandate_sha256","target_mandate_sha256","source_run_id","archive_digest"}
                and all(isinstance(v,str) for v in config_correction.values())
                and re.fullmatch(r"[a-f0-9]{64}",config_correction["source_mandate_sha256"])
                and config_correction["target_mandate_sha256"]==mandate["mandate_sha256"]
                and config_correction["source_mandate_sha256"]!=mandate["mandate_sha256"]
                and re.fullmatch(r"[1-9][0-9]*",config_correction["source_run_id"])
                and re.fullmatch(r"sha256:[a-f0-9]{64}",config_correction["archive_digest"])
                and tracking_correction is None and not any(k in config for k in ("program","predecessors","parent_steps"))
                and all(isinstance(s,dict) and s.get("kind","EVALUATE")=="EVALUATE" for s in steps),
                "NATIVE_OPERATION_CONFIG_INVALID")
    local_mandate=mandate
    # Generic staged-program successor admission (no-op without "program").
    # Read-only verification now; consumption is recorded only once the local
    # operation is admitted and open (claim_program_stage).
    program_api=runpy.run_path(str(Path(__file__).with_name("program_continuity.py")))
    program=verify_program_stage(program_api,receiver,config,mandate)
    if program is not None:
        print("LF_NATIVE_PROGRAM_STAGE_VERIFIED="+compact(program_api["public_view"](program)),flush=True)
    program_box=[program]
    def claim_hook():
        program_box[0]=claim_program_stage(program_api,receiver,program_box[0])
    prepare_steps(receiver,root,steps)
    parent_steps=config.get("parent_steps")
    if "parent_steps" in config:
        prepare_steps(receiver,root,parent_steps)
        require(len(steps)+len(parent_steps)<=8,"NATIVE_MANDATE_STEP_BUDGET_EXCEEDED")
    specialized_prior=None
    if any("specialized_review" in s for s in steps+(parent_steps or [])):
        specialized_prior=saly_review_bridge()["prepare_step"](receiver,steps,parent_steps,program,mandate,read_program_predecessor)
        program=program_api["enable_exclusive_stage"](receiver,program)
        program_box[0]=program
    # Existing native cognitive contract generator, not a second template.
    consumer_dir=root/"sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction"
    selector_dir=root/"sandbox/lf_contract_gate_test/transversal_assets/capability_selector"
    import sys
    sys.path[:0]=[str(consumer_dir),str(selector_dir)]
    try: consumer=runpy.run_path(str(consumer_dir/"native_evaluation_consumer.py"))
    finally: del sys.path[:2]
    # The owner event has been checked and the carrier is running in CI.
    # The template is pinned at admission, with no effect/publication event.
    def continuation_template(policy):
        return consumer["_continuation"]("CONTINUE_CANONICAL_NEXT_CONTRACT",
           "Consume el contrato del despacho reclamado y evalúa las fuentes exactas; no afirmes independencia ni autoridad de efecto.",
           "Recibo persistido, cursor canónico leído y siguiente despacho atendido.",
           policy=policy,authorized_events=native_continuation_events(
               policy,parent_required=parent_steps is not None))
    eid="EXEC-NATIVE-"+receiver.run
    op="OP_NATIVE_"+receiver.run
    policy=modular_policy_source(receiver,eid,config["scope"])["policy_payload"]
    if consumer["bounded_recovery_settings"](policy)["enabled"]:
        if program is not None and program["predecessors"]:
            prior=verify_program_recovery(receiver,program,mandate)
        elif tracking_correction is not None:
            prior=previous_recovery_receipt(receiver,mandate,tracking_correction=tracking_correction)
            require(prior is not None,"ARTIFACT_CARRIER_SCOPE_UNATTESTED")
        elif config_correction is not None:
            prior=previous_recovery_receipt(receiver,mandate,config_correction=config_correction)
        else:
            prior=previous_recovery_receipt(receiver,mandate)
    else:
        require(config_correction is None and tracking_correction is None and (program is None or not program["predecessors"]),
                "NATIVE_REPAIR_AUTHORITY_UNVERIFIED")
        # The existing single switch preserves the old carrier without any
        # new archive read or inherited retry authority.
        mandate=None
        prior=None
    owner="native:"+str(receiver.gh(f"repos/{receiver.repo}")["owner"]["id"])+":"+receiver.run
    receipt_path=Path(os.environ["TEST_DIR"])/"native-issue-dispatch-receipt.json"
    if parent_steps is None:
        init=admit_operation(receiver,eid,op,steps,continuation_template,{},config["scope"],mandate,program=program)
        init.update(direct_mandate=mandate,prior_recovery=prior,mandate_role="child",local_parent_execution_id=eid)
        require(init["offer"]["state"]=="OPEN","NATIVE_OPEN_FAILED")
        result=consume_operation(receiver,native_dispatch,consumer,owner,eid,steps,init,receipt_path,
                                 before_dispatch=claim_hook,specialized_prior=specialized_prior)
        publish_exit_continuation(receiver,result,receipt_path,local_mandate,program_box[0])
        return 0

    # Both operations and their exact relationship are pinned from the owner
    # event before the first claim. This is an isolated sandbox mandate, not
    # adoption of a historical execution or official effect authority.
    parent=eid+"-PARENT"
    binding=receiver.sql("""SELECT jsonb_build_object(
      'schema_version','LF_NATIVE_SANDBOX_PARENT_BINDING_V1',
      'parent_execution_id',:'parent','child_execution_id',:'eid',
      'parent_request_sha256',private.lf_canonical_sha256_v1(:'parent_steps'::jsonb),
      'child_request_sha256',private.lf_canonical_sha256_v1(:'child_steps'::jsonb),
      'head_sha',:'head','event_sha',:'event_sha','run_id',:'run_id');""",
      eid,"",parent=parent,parent_steps=compact(parent_steps),child_steps=compact(steps),run_id=receiver.run)
    parent_init=admit_operation(receiver,parent,op+"_PARENT",parent_steps,continuation_template,binding,config["scope"],mandate,program=program)
    parent_init.update(direct_mandate=mandate,prior_recovery=prior,mandate_role="parent",local_parent_execution_id=parent)
    ensure_active_parent(receiver,parent,binding,parent_steps[0]["step_id"],parent_init["admission"])
    init=admit_operation(receiver,eid,op,steps,continuation_template,binding,config["scope"],mandate,program=program)
    init.update(direct_mandate=mandate,prior_recovery=prior,mandate_role="child",local_parent_execution_id=parent)
    require(init["offer"]["state"]=="OPEN","NATIVE_CHILD_OPEN_FAILED")
    pre=receiver.sql("""SELECT jsonb_build_object('offer',private.lf_native_sandbox_offer_v1(:'eid'),
      'binding',public.lf_native_sandbox_bind_child_terminal_v1(:'eid',:'child'));""",parent,"",child=eid)
    require(pre["offer"]["code"]=="NATIVE_PARENT_CHILD_TERMINAL_REQUIRED"
            and pre["binding"]["state"]=="BLOCKED","NATIVE_PARENT_EARLY_DISPATCH_NOT_REFUSED")
    print("NATIVE_PARENT_EARLY_GATE="+compact(pre),flush=True)
    # Check that a missing manifest pin cannot be mistaken for an unlinked
    # standalone execution; changes are rolled back in the disposable DB.
    drift=receiver.sql("""BEGIN;
      UPDATE public.lf_operation_execution SET manifest=manifest-'native_parent_binding' WHERE execution_id=:'eid';
      SELECT private.lf_native_sandbox_offer_v1(:'eid');
      ROLLBACK;""",parent,"")
    require(drift.get("code")=="NATIVE_PARENT_BINDING_INVALID","NATIVE_PARENT_DRIFT_NOT_REFUSED")
    child=consume_operation(receiver,native_dispatch,consumer,owner,eid,steps,init,receipt_path,
                            before_dispatch=claim_hook)
    parent_offer=None
    parent_started=False
    result=None
    try:
        wrong=receiver.sql("SELECT public.lf_native_sandbox_bind_child_terminal_v1(:'eid',:'eid');",parent,"")
        require(wrong.get("state")=="BLOCKED","NATIVE_FOREIGN_CHILD_NOT_REFUSED")
        bound=receiver.sql("SELECT public.lf_native_sandbox_bind_child_terminal_v1(:'eid',:'child');",parent,"",child=eid)
        parent_offer=parent_activation_readback(bound,binding,child)
        replay=receiver.sql("SELECT public.lf_native_sandbox_bind_child_terminal_v1(:'eid',:'child');",parent,"",child=eid)
        require(replay.get("state")=="REPLAY_BOUND" and replay.get("proof_sha256")==bound.get("proof_sha256")
                and replay.get("offer")==parent_offer,"NATIVE_PARENT_BINDING_REPLAY_MISMATCH")
        print("NATIVE_PARENT_CONTINUATION_BOUND="+compact(bound),flush=True)
        parent_init["offer"]=parent_offer
        parent_started=True
        result=consume_operation(receiver,native_dispatch,consumer,owner,parent,parent_steps,parent_init,receipt_path,prior_child=child)
        result["child_receipt"]=child
        result["parent_binding_readback"]=bound
        result["exit_gate"].update({"scope":"PINNED_SANDBOX_MANDATE_ONLY",
            "parent_completion_attested":True,"terminal_response_allowed":False,
            "mandate_contracts_consumed":child["exit_gate"]["contracts_consumed"]+result["exit_gate"]["contracts_consumed"],
            "next_action":"RETURN_VERIFIED_SANDBOX_MANDATE_RECEIPT"})
        receipt_path.write_text(compact(result)+"\n")
        print("NATIVE_PG17_PARENT_TERMINAL="+compact(result["exit_gate"]),flush=True)
        publish_exit_continuation(receiver,result,receipt_path,local_mandate,program_box[0])
        return 0
    except Exception as exc:
        if str(exc)=="SUPERSEDED_BY_MERGE":
            raise
        # Do not replace the child's verified receipt with an apparent overall
        # completion if parent activation or execution fails.
        if result is not None and result.get("exit_gate",{}).get("parent_completion_attested") is True:
            # Local parent is verified; do not overwrite it with a false execution failure.
            raise
        if not parent_started or result is not None:
            c=failure_checkpoint(receiver,parent,result["history"] if result else [],parent_offer,str(exc))
            c["child_receipt"]=child
            receipt_path.write_text(compact(c)+"\n")
        raise



def _complete_claim_qualification(receiver,exc):
    # runpy loads this file independently in main() and receiver.__call__().
    # Match the controlled stop semantically, then bind it to the exact receipt;
    # never treat a generic RuntimeError with the same text as qualification.
    require(_is_claim_qualification_pending(exc),
            "NATIVE_CLAIM_QUALIFICATION_EXCEPTION_UNVERIFIED")
    require(os.environ.get("LF_NATIVE_CLAIM_QUALIFICATION")=="true",
            "NATIVE_CLAIM_QUALIFICATION_NOT_AUTHORIZED")
    path=Path(os.environ["TEST_DIR"])/"native-issue-dispatch-receipt.json"
    receipt=json.loads(path.read_text())
    require(receipt.get("state")=="NATIVE_OPERATION_NOT_COMPLETED"
            and receipt.get("claim_qualification")==exc.evidence
            and receipt.get("exit_gate",{}).get("state")=="NONTERMINAL_CLAIM_PUBLISHED"
            and receipt["exit_gate"].get("qualification_only") is True
            and receipt["exit_gate"].get("terminal_response_allowed") is False
            and receipt["exit_gate"].get("durable_resume_attested") is False,
            "NATIVE_CLAIM_QUALIFICATION_RECEIPT_UNVERIFIED")
    print("LF_NATIVE_CLAIM_QUALIFICATION_PASS="+compact(receipt["exit_gate"]),flush=True)
    return 0


def run(receiver,native_dispatch):
    try:
        return _run(receiver,native_dispatch)
    except NativeClaimQualificationPending as exc:
        return _complete_claim_qualification(receiver,exc)
    except RuntimeError as exc:
        if _is_claim_qualification_pending(exc):
            return _complete_claim_qualification(receiver,exc)
        if str(exc)!="SUPERSEDED_BY_MERGE":
            raise
        # Recheck merge evidence before classifying the CI carrier as neutral.
        proof=merged_disposition(receiver)
        require(proof is not None,"NATIVE_MERGE_PROOF_LOST")
        closed=reconcile_merged_dispatches(receiver,proof)
        require(closed.get("effect_authority") is False and isinstance(closed.get("closed"),list)
                and all(x.get("status")=="SUPERSEDED" for x in closed["closed"]),
                "NATIVE_MERGE_DISPATCH_READBACK_INVALID")
        # A separate read confirms the run-scoped dispatches are now terminal.
        remaining=receiver.sql("""SELECT jsonb_build_object('open_dispatches',count(*))
          FROM private.lf_harness_dispatch_v1 d JOIN public.lf_operation_execution e USING(execution_id)
          WHERE e.manifest->>'native_sandbox'='true' AND e.manifest->>'cost_mode'='ZERO_COST_ONLY'
            AND e.manifest->>'candidate_head_sha'=:'head' AND e.manifest->>'event_sha'=:'event_sha'
            AND e.manifest->>'run_id'=:'run_id' AND d.status IN ('QUEUED','CLAIMED');""","","",run_id=receiver.run)
        require(remaining.get("open_dispatches")==0,"NATIVE_MERGE_DISPATCHES_REMAIN_OPEN")
        proof.update({"dispatches_superseded":closed["closed"],"open_dispatches":0,
                      "production_write":False,"paid_model_api_calls":0,
                      "next_action":"RECOVER_CANONICAL_PARENT_CONTRACT"})
        path=Path(os.environ["TEST_DIR"])/"native-issue-dispatch-receipt.json"
        path.write_text(compact(proof)+"\n")
        print("NATIVE_PG17_SUPERSEDED_BY_MERGE="+compact(proof),flush=True)
        return 0
,last,re.M)
            return chained is not None
        return False
    except (SyntaxError,KeyError,ValueError,TypeError):
        return False


def native_cancelled_before_runner_assignment(run,job):
    """Positive Actions metadata proof: the exact terminal job never acquired
    a worker. Missing logs or archives alone are not proof. The caller has
    already verified PR, ancestry and archive absence."""
    return (run.get("status")=="completed" and run.get("conclusion")=="cancelled"
            and run.get("run_attempt")==1 and recovery_channel(run)=="native"
            and type(run.get("id")) is int and run["id"]>0
            and type(job.get("id")) is int and job["id"]>0
            and job.get("run_id")==run["id"] and job.get("run_attempt")==1
            and isinstance(run.get("head_sha"),str)
            and re.fullmatch(r"[a-f0-9]{40}",run["head_sha"]) is not None
            and job.get("head_sha")==run["head_sha"]
            and isinstance(run.get("head_branch"),str) and bool(run["head_branch"])
            and job.get("head_branch")==run["head_branch"]
            and job.get("name")=="LF Harness isolated active native issue receiver"
            and job.get("status")=="completed" and job.get("conclusion")=="cancelled"
            and type(job.get("runner_id")) is int and job["runner_id"]==0
            and type(job.get("runner_group_id")) is int and job["runner_group_id"]==0
            and job.get("runner_name")=="" and job.get("runner_group_name")==""
            and job.get("steps")==[])


def native_specialized_dependency_failure_before_admission(source, log, load_source):
    """Exact historical SALY textual dependency failure; not a generic exemption."""
    import ast
    try:
        if any(marker in log for marker in (
                "NATIVE_PG17_ADMISSION_OPEN=", "NATIVE_PG17_CLAIMED=",
                "NATIVE_PG17_CONSUMED=", "NATIVE_CLAIM_TRANSPORT=",
                "LF_HARNESS_NATIVE_EXIT_NOT_COMPLETE=", "LF_RECOVERY_INCIDENT=",
                "NATIVE_PG17_PARENT_TERMINAL=", "LF_NATIVE_PROGRAM_STAGE_ADMITTED=",
                "NATIVE_OPERATIONAL_PUBLISHED=")):
            return False
        normalized = re.sub(r'(?m)^\S+Z[ \t]+', '', log)
        if "Traceback (most recent call last):" not in normalized:
            return False
        terminal = normalized.rsplit("Traceback (most recent call last):", 1)[-1]
        end = re.search(r"(?m)^ModuleNotFoundError: No module named 'PIL'[ \t]*$", terminal)
        if end is None or re.search(r"(?m)^(?:Traceback|RuntimeError:|ModuleNotFoundError:)", terminal[end.end():]):
            return False
        prefix = "sandbox/lf_contract_gate_test/"
        runner = prefix + "adaptive_harness/native_operational_pg17/runner.py"
        bridge = prefix + "specialist_judges_v1/visual_communication/saly_native_review_bridge_v1.py"
        handoff = "scripts/saly_creative_blueprint_handoff_v1.py"
        cognition = "scripts/saly_creative_cognition_v44.py"
        expected = [(runner, "run", "return _run(receiver,native_dispatch)"),
                    (runner, "_run", 'specialized_prior=saly_review_bridge()["prepare_step"](receiver,steps,parent_steps,program,mandate,read_program_predecessor)'),
                    (bridge, "prepare_step", "packet = source_request(receiver, step, spec)"),
                    (bridge, "source_request", "return request_blueprint(strategy, identity, enriched=True, anti_ai=True,"),
                    (handoff, "request_blueprint", 'payload.update(schema="SALY_ART_BLUEPRINT_REQUEST_V2", instruction=ART_ENRICHED, knowledge=creative_knowledge())'),
                    (handoff, "creative_knowledge", "from saly_creative_cognition_v44 import QUESTIONS, THINKING"),
                    (cognition, "<module>", "from PIL import Image")]
        frames = list(re.finditer(r'(?m)^[ \t]*File "([^"\n]+)", line (\d+), in ([^\n]+?)[ \t]*$', terminal[:end.start()]))
        if len(frames) < len(expected):
            return False
        frames = frames[-len(expected):]
        for index, (frame, (path, function, statement)) in enumerate(zip(frames, expected)):
            old = source if path == runner else load_source(path)
            number = int(frame.group(2))
            if not (isinstance(old, str) and frame.group(1).endswith("/"+path)
                    and frame.group(3) == function and 0 < number <= len(old.splitlines())
                    and old.splitlines()[number-1].strip() == statement):
                return False
            stop = frames[index+1].start() if index+1 < len(frames) else end.start()
            excerpt = [line.strip() for line in terminal[frame.end():stop].splitlines()
                       if line.strip() and not re.fullmatch(r'[~^]+',line.strip())]
            if not excerpt or excerpt[0] != statement:
                return False
        ast_runner = next(n for n in ast.parse(source).body if isinstance(n, ast.FunctionDef) and n.name == "_run")
        admission_lines = [n.lineno for n in ast.walk(ast_runner) if isinstance(n, ast.Call)
                           and isinstance(n.func, ast.Name) and n.func.id == "admit_operation"]
        return bool(admission_lines and ast_runner.lineno < int(frames[1].group(2)) < min(admission_lines))
    except (ValueError, TypeError, KeyError, StopIteration, SyntaxError, AttributeError):
        return False


def verified_native_bootstrap_failure(receiver,run,job):
    """Use positive pre-admission proof, never infer from missing logs."""
    if native_cancelled_before_runner_assignment(run,job):
        print("LF_NATIVE_PRE_ADMISSION_CANCELLED_UNASSIGNED="+compact({
            "run_id":run["id"],"job_id":job["id"],"head_sha":run["head_sha"],
            "terminal_job_metadata_sha256":hashlib.sha256(compact(job).encode()).hexdigest(),
            "runner_id":job["runner_id"],"steps_count":len(job["steps"]),
            "admission_started":False,"attempts_charged":False}),flush=True)
        return True
    if not (run.get("status")=="completed" and run.get("conclusion")=="failure"
            and job.get("status")=="completed" and job.get("conclusion")=="failure"
            and any(s.get("name")=="Actual main and active issue polling with real local dispatch claim"
                    and s.get("conclusion")=="failure" for s in job.get("steps",[]))):
        return False
    root=Path(__file__).resolve().parents[4]
    path="sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner.py"
    source=subprocess.run(["git","show",run["head_sha"]+":"+path],cwd=root,
                          capture_output=True,text=True,timeout=30,check=False)
    if source.returncode!=0:
        return False
    logs=terminal_actions_job_log(receiver,job)
    if logs is None:
        return False
    decoded = logs.decode("utf-8","replace")
    def historical_source(path):
        fetched = subprocess.run(["git","show",run["head_sha"]+":"+path],cwd=root,
                                 capture_output=True,text=True,timeout=30,check=False)
        return fetched.stdout if fetched.returncode==0 else None
    if not (native_setup_failure_before_admission(source.stdout,decoded)
            or native_specialized_dependency_failure_before_admission(source.stdout,decoded,historical_source)):
        return False
    print("LF_NATIVE_PRE_ADMISSION_SETUP_FAILURE="+compact({"run_id":run["id"],"job_id":job["id"],
          "head_sha":run["head_sha"],"terminal_log_sha256":hashlib.sha256(logs).hexdigest(),
          "admission_started":False,"attempts_charged":False}),flush=True)
    return True


def terminal_native_archive_gap(source,logs,run,job,mandate):
    """Recover positive completion evidence, not a replacement archive.

    A terminal direct native evaluation can fail during archive readback
    after consuming every original contract. Only a verified zero-additional-
    repair trajectory may preserve the preceding authenticated archive count.
    Unknown histories, parent/program transfers and absent receipts alone
    remain fail-closed.
    """
    import ast
    if not (isinstance(logs,bytes) and run.get("status")=="completed"
            and run.get("conclusion")=="failure" and run.get("run_attempt")==1
            and run.get("event")=="pull_request" and recovery_channel(run)=="native"
            and run.get("head_repository",{}).get("full_name")==mandate["repository"]
            and run.get("head_branch")==mandate["branch"]
            and any(p.get("number")==mandate["pr_number"] for p in run.get("pull_requests",[]))
            and job.get("status")=="completed" and job.get("conclusion")=="failure"
            and job.get("run_id")==run.get("id") and job.get("head_sha")==run.get("head_sha")
            and job.get("name")=="LF Harness isolated active native issue receiver"
            and any(s.get("name")=="Actual main and active issue polling with real local dispatch claim"
                    and s.get("conclusion")=="failure" for s in job.get("steps",[]))):
        return None
    try:
        log=re.sub(r"(?m)^\S+Z[ \t]+","",logs.decode("utf-8","replace"))
        tree=ast.parse(source)
        funcs={n.name:n for n in tree.body if isinstance(n,ast.FunctionDef)}
        consume=funcs["consume_operation"]
        original=next(n for n in consume.body if isinstance(n,ast.Try))
        def assignment(body,name,call):
            return next(n for n in body if isinstance(n,ast.Assign)
                and len(n.targets)==1 and isinstance(n.targets[0],ast.Name) and n.targets[0].id==name
                and isinstance(n.value,ast.Call) and isinstance(n.value.func,ast.Name) and n.value.func.id==call)
        terminal=assignment(original.body,"exit_gate","terminal_readback")
        checkpoint=assignment(original.body,"continuity","recovery_continuity_checkpoint")
        details=assignment(funcs["recovery_continuity_checkpoint"].body,"details","recovery_attempts_readback")
        query=next(n for n in funcs["recovery_attempts_readback"].body if isinstance(n,ast.Assign)
            and len(n.targets)==1 and isinstance(n.targets[0],ast.Name) and n.targets[0].id=="rb"
            and isinstance(n.value,ast.Call) and isinstance(n.value.func,ast.Attribute)
            and n.value.func.attr=="sql")
        if terminal.lineno>=checkpoint.lineno:
            return None
        # The exact successful-settlement branch exits the inner loop
        # before the only material repair invocation. A consumed-only
        # ledger therefore cannot contain local repair attempts.
        repair=[n for n in ast.walk(consume) if isinstance(n,ast.Call)
            and isinstance(n.func,ast.Name) and n.func.id=="resolve_refusal"]
        settled_if=[n for n in ast.walk(consume) if isinstance(n,ast.If)
            and ast.get_source_segment(source,n.test)=='settled["state"]=="CONSUMED"'
            and any(isinstance(x,ast.Break) for x in n.body)]
        if len(repair)!=1 or len(settled_if)!=1 or repair[0].lineno<=settled_if[0].end_lineno:
            return None
        first=log.split("Traceback (most recent call last):",1)[1].split(
            "During handling of the above exception",1)[0]
        lines=source.splitlines()
        def frame(fn,node):
            return bool(re.search(r'(?m)^[ \t]*File "[^"\n]+/sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner\.py", line '
                +str(node.lineno)+r', in '+fn+r'[ \t]*\n[ \t]*'
                +re.escape(lines[node.lineno-1].strip()),first))
        if not (frame("consume_operation",checkpoint) and frame("recovery_continuity_checkpoint",details)
                and frame("recovery_attempts_readback",query)
                and re.search(r"(?m)^RuntimeError: NATIVE_PG17_SQL_FAILED[ \t]*$",first)
                and "No files were found with the provided path:" in log
                and "native-issue-dispatch-receipt.json. No artifacts will be uploaded." in log):
            return None
        def markers(prefix):
            return [json.loads(line[len(prefix):]) for line in log.splitlines() if line.startswith(prefix)]
        admission=markers("NATIVE_PG17_ADMISSION_OPEN=")
        receipts=markers("NATIVE_PG17_CONSUMED=")
        published=markers("NATIVE_OPERATIONAL_PUBLISHED=")
        eid="EXEC-NATIVE-"+str(run["id"])
        if not (len(admission)==1 and admission[0]["admission"]["execution_id"]==eid
                and admission[0]["admission"]["outcome"]=="ADMITTED"
                and 1<=len(receipts)<=8 and len(published)==2*len(receipts)):
            return None
        def sha(value):
            return isinstance(value,str) and re.fullmatch(r"[0-9a-f]{64}",value) is not None
        if len({r["step_id"] for r in receipts})!=len(receipts) or len({r["attempt_id"] for r in receipts})!=len(receipts):
            return None
        refs=[]
        for i,r in enumerate(receipts):
            state=r["execution_state"]
            last=i==len(receipts)-1
            claim,evaluate=published[2*i:2*i+2]
            c,e=claim["binding"],evaluate["binding"]
            if not (r["state"]=="CONSUMED" and r["execution_id"]==eid and r["effect_authority"] is False
                    and r["independence_attested"] is False
                    and all(sha(r.get(k)) for k in ("receipt_sha256","contract_pin_sha256",
                        "dispatch_claim_sha256","native_judgment_sha256"))
                    and state["execution_id"]==eid and state["effect_authority"] is False
                    and state["ledger"]["attempts"]==i+1 and state["steps_clean"]==i+1
                    and state["steps_total"]==len(receipts) and state["lease"]["held"] is False
                    and state["status"]==("COMPLETED" if last else "IN_PROGRESS")
                    and r["next_cursor"]==(None if last else receipts[i+1]["step_id"])
                    and r["next_offer"]["state"]==("NO_OPEN_DISPATCH" if last else "OPEN")
                    and all(b["execution_id"]==eid and b["parent_execution_id"]==eid
                        and b["head_sha"]==run["head_sha"] and str(b["run_id"])==str(run["id"])
                        and b["pr_number"]==mandate["pr_number"]
                        and b["tracking_issue"]==mandate["tracking_issue"]
                        and b["mandate_sha256"]==mandate["mandate_sha256"]
                        and b["cursor_step"]==r["step_id"] and b["dispatch_id"]==r["dispatch_id"]
                        for b in (c,e))
                    and c["phase"]=="CLAIM" and e["phase"]=="EVALUATE"
                    and e["lease_fence"]==r["lease_fence"]
                    and e["contract_pin_sha256"]==r["contract_pin_sha256"]
                    and e["dispatch_claim_sha256"]==r["dispatch_claim_sha256"]
                    and type(claim["request_comment_id"]) is int and type(evaluate["request_comment_id"]) is int
                    and claim["request_comment_id"]<evaluate["request_comment_id"]
                    and r["evidence_ref"].startswith("github://"+mandate["repository"]+"/issues/comments/")
                    and int(r["evidence_ref"].rsplit("/",1)[1])>evaluate["request_comment_id"]):
                return None
            if not last and (r["next_offer"]["offer"]["dispatch_id"]!=receipts[i+1]["dispatch_id"]
                    or r["next_offer"]["offer"]["cursor_step"]!=receipts[i+1]["step_id"]):
                return None
            refs.append({"step_id":r["step_id"],"receipt_sha256":r["receipt_sha256"],
                         "response_ref":r["evidence_ref"],"attempt_id":r["attempt_id"]})
        return {"continuity_kind":"VERIFIED_TERMINAL_NO_REPAIR_ARCHIVE_GAP",
                "mandate":mandate,"run_id":run["id"],"job_id":job["id"],"head_sha":run["head_sha"],
                "terminal_log_sha256":hashlib.sha256(logs).hexdigest(),
                "source_sha256":hashlib.sha256(source.encode()).hexdigest(),
                "consumed_receipts":refs,"additional_repair_attempts":0,
                "archive_created":False,"historical_approvals_transfer":False,"effect_authority":False}
    except (ValueError,KeyError,TypeError,AttributeError,IndexError,StopIteration,SyntaxError):
        return None


def verified_native_terminal_archive_gap(receiver,run,job,mandate):
    root=Path(__file__).resolve().parents[4]
    path="sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner.py"
    source=subprocess.run(["git","show",run["head_sha"]+":"+path],cwd=root,
                          capture_output=True,text=True,timeout=30,check=False)
    if source.returncode!=0:
        return None
    logs=terminal_actions_job_log(receiver,job)
    if logs is None:
        return None
    return terminal_native_archive_gap(source.stdout,logs,run,job,mandate)


def prior_runs_of_current_pr(runs,pr_created_at,current_run):
    """A reused branch keeps earlier PRs' runs, and GitHub may list the newer
    open PR on them. A run created before this PR existed cannot be one of its
    attempts; it is excluded instead of being read as a foreign archive."""
    return [r for r in runs if type(r.get("id")) is int and r["id"]<int(current_run)
            and isinstance(r.get("created_at"),str) and r["created_at"]>=pr_created_at]


def previous_recovery_receipt(receiver,mandate,initial=None,*,tracking_correction=None,config_correction=None):
    """Read all prior eligible native/PASE archives for this exact mandate."""
    import urllib.parse
    started=time.monotonic()
    root=f"repos/{receiver.repo}/actions"
    current=receiver.gh(f"{root}/runs/{receiver.run}")
    code="ARTIFACT_CARRIER_SCOPE_UNATTESTED"
    require(str(current.get("id"))==receiver.run and current.get("head_sha")==receiver.head
            and current.get("event")=="pull_request" and current.get("head_branch")==receiver.branch
            and current.get("run_attempt")==1 and recovery_channel(current) is not None,code)
    def all_rows(endpoint,key):
        pages=receiver.gh(endpoint,"--paginate","--slurp")
        require(isinstance(pages,list) and bool(pages),code)
        rows=[x for page in pages for x in page[key]]
        require(all(page.get("total_count")==len(rows) for page in pages)
                and len({x["id"] for x in rows})==len(rows),code)
        return rows
    q=urllib.parse.urlencode({"branch":receiver.branch,"event":"pull_request","per_page":100})
    runs=all_rows(f"{root}/runs?{q}","workflow_runs")
    pr=receiver.gh(f"repos/{receiver.repo}/pulls/{receiver.pr_number}")
    require(pr.get("number")==receiver.pr_number and isinstance(pr.get("created_at"),str),code)
    older=sorted((r for r in prior_runs_of_current_pr(runs,pr["created_at"],receiver.run)
                  if recovery_channel(r) is not None),key=lambda r:r["id"])
    archives=[]
    proven_pre_admission=0
    helper=runpy.run_path(str(Path(__file__).with_name("native_response.py")))
    for run in older:
        if run.get("head_repository",{}).get("full_name")!=receiver.repo:
            continue
        prs=run.get("pull_requests",[])
        if prs and not any(x.get("number")==receiver.pr_number for x in prs):
            continue
        channel=recovery_channel(run)
        # Historical reruns mutate aggregate metadata to the latest attempt.
        # Preserve ordinary attempt-1 runs as-is (including in-flight fixtures);
        # pin to the immutable attempt-1 endpoint only after a rerun exists.
        if run.get("run_attempt")!=1:
            run=receiver.gh(f"{root}/runs/{run['id']}/attempts/1")
        require(run.get("run_attempt")==1 and recovery_channel(run)==channel,code)
        # Inspect status only until terminal. A skipped opposite channel has
        # no carrier; it must not wait on unrelated jobs in the same workflow.
        while True:
            jobs=all_rows(f"{root}/runs/{run['id']}/attempts/1/jobs?per_page=100","jobs")
            if channel=="native" and any(j.get("name")=="LF Harness isolated active native issue receiver"
                    and j.get("conclusion")=="skipped" for j in jobs):
                break
            # Ordinary PASE may wait for this native carrier's admission.
            # The ordinary regression and governed replay are mutually
            # exclusive in PASE. An observed ordinary execution or explicitly
            # skipped replay proves this run is not a recovery archive carrier.
            # Do not wait for it, or both workflows can wait on one another.
            if channel=="pase" and any(ordinary_pase_without_recovery(j) for j in jobs):
                break
            if run.get("status")=="completed":
                break
            require_current(receiver,"NATIVE_HEAD_CHANGED")
            time.sleep(5)
            refreshed=receiver.gh(f"{root}/runs/{run['id']}")
            run=(receiver.gh(f"{root}/runs/{run['id']}/attempts/1")
                 if refreshed.get("run_attempt")!=1 else refreshed)
        selected=recovery_job(jobs,channel)
        if not selected:
            continue
        require(run.get("status")=="completed" and run.get("run_attempt")==1
                and recovery_channel(run)==channel
                and any(x.get("number")==receiver.pr_number for x in prs)
                and len(selected)==1 and selected[0].get("status")=="completed"
                and selected[0].get("head_sha")==run.get("head_sha")
                and selected[0].get("run_id")==run["id"],code)
        old=run["head_sha"]
        compare=receiver.gh(f"repos/{receiver.repo}/compare/{old}...{receiver.head}")
        require(compare.get("status") in ("ahead","identical") and compare.get("behind_by")==0
                and compare.get("merge_base_commit",{}).get("sha")==old,code)
        artifacts=all_rows(f"{root}/runs/{run['id']}/artifacts?per_page=100","artifacts")
        found=[a for a in artifacts if a.get("name")=="lf-native-issue-receiver-receipt"]
        if not found:
            # Only a positive, exact pre-admission failure proof can explain
            # an absent archive. Both carrier channels preserve earlier
            # admitted archives and the cumulative repair budget.
            verifier=verified_pase_bootstrap_failure if channel=="pase" else verified_native_bootstrap_failure
            if verifier(receiver,run,selected[0]):
                proven_pre_admission+=1
                continue
            gap=verified_native_terminal_archive_gap(receiver,run,selected[0],mandate) if channel=="native" else None
            if gap is not None:
                again=receiver.gh(f"{root}/runs/{run['id']}")
                require(again.get("head_sha")==old and again.get("run_attempt")==1
                        and again.get("status")=="completed" and recovery_channel(again)==channel,code)
                archives.append(gap)
                print("LF_NATIVE_TERMINAL_ARCHIVE_GAP="+compact(gap),flush=True)
                continue
        require(len(found)==1 and type(found[0].get("id")) is int,code)
        downloaded=subprocess.run(["gh","api",f"{root}/artifacts/{found[0]['id']}/zip"],
            capture_output=True,check=False,timeout=30)
        require(downloaded.returncode==0,"NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:COMMAND_FAILED")
        try:
            prior=helper["read_recovery_archive"](downloaded.stdout,found[0],run,mandate)
        except (ValueError,KeyError,TypeError,OSError) as exc:
            source=tracking_correction
            declared=None
            if (config_correction is not None and str(run["id"])==config_correction["source_run_id"]
                    and found[0].get("digest")==config_correction["archive_digest"]):
                source={**mandate,"mandate_sha256":config_correction["source_mandate_sha256"]}
                declared=config_correction
            if source is None or channel!="native" or selected[0].get("conclusion")!="failure":
                raise RuntimeError(code) from exc
            try:
                original=helper["read_recovery_archive"](downloaded.stdout,found[0],run,
                    source,include_receipt=True)
                prior=qualify_tracking_transport_correction(original,mandate,config_correction=declared)
                if declared is not None:
                    print("LF_NATIVE_ZERO_USE_CONFIG_RECONCILED="+compact({
                        "source_run_id":prior["source_run_id"],"archive_digest":prior["archive_digest"],
                        "correction":prior["tracking_transport_correction"],"attempts_used":prior["proof"]["attempts_used"],
                        "historical_approvals_transfer":False,"effect_authority":False}),flush=True)
            except (ValueError,KeyError,TypeError,OSError,RuntimeError) as correction_exc:
                raise RuntimeError(code) from correction_exc
        again=receiver.gh(f"{root}/runs/{run['id']}")
        if again.get("run_attempt")!=1:
            again=receiver.gh(f"{root}/runs/{run['id']}/attempts/1")
        require(again.get("head_sha")==old and again.get("run_attempt")==1
                and again.get("status")=="completed" and recovery_channel(again)==channel,code)
        archives.append(prior)
    if config_correction is not None:
        require(any(a.get("tracking_transport_correction",{}).get("reason")=="NATIVE_MANDATE_CONFIG_ZERO_USE_CORRECTION"
                    and a.get("source_run_id")==config_correction["source_run_id"]
                    and a.get("archive_digest")==config_correction["archive_digest"] for a in archives),code)
    result=consolidate_recovery_archives(archives,initial)
    print("LF_NATIVE_HISTORY_TIMING="+compact({
        "eligible_runs":len(older),"verified_archives":len(archives),
        "proven_pre_admission":proven_pre_admission,
        "elapsed_ms":round((time.monotonic()-started)*1000),
        "effect_authority":False}),flush=True)
    return result


def program_prior_recovery(receiver,program,mandate):
    """Resolve each exact predecessor before admission; no partial consumption."""
    if program is None or not program["predecessors"]:
        return None
    binding=admitted_program_binding(program)
    priors=[read_program_predecessor(receiver,program,mandate,predecessor)
            for predecessor in program["predecessors"]]
    if len(priors)==1:
        return priors[0]
    return combine_program_recovery(priors,binding,mandate)


def combine_program_recovery(priors,binding,mandate):
    """Conservative sum of authenticated cumulative snapshots, not a new ledger.

    Shared ancestry is charged conservatively until attempt-level identity
    can prove deduplication. This can refuse a join, never mint budget.
    """
    code="ARTIFACT_CARRIER_SCOPE_UNATTESTED"
    predecessors=binding["predecessors"]
    require(len(priors)==len(predecessors)>1,code)
    sources=[]
    for prior,predecessor in zip(priors,predecessors):
        proof=prior["proof"]
        transfer=prior["program_transfer"]
        require(transfer=={"target_mandate":mandate,"program_binding":binding,
                           "predecessor":predecessor,"effect_authority":False}
                and proof["mandate"]==predecessor["local_mandate"]
                and proof["effect_authority"] is False
                and proof["historical_approvals_transfer"] is False
                and prior["effect_authority"] is False
                and type(proof["attempts_used"]) is int and 0<=proof["attempts_used"]<=3
                and re.fullmatch(r"sha256:[0-9a-f]{64}",prior["archive_digest"]),code)
        sources.append({"predecessor":predecessor,"archive_digest":prior["archive_digest"],
                        "artifact_id":prior["artifact_id"],"source_run_id":prior["source_run_id"],
                        "source_head_sha":prior["source_head_sha"],"attempts_used":proof["attempts_used"]})
    require(len({x["archive_digest"] for x in sources})==len(sources)
            and len({x["source_run_id"] for x in sources})==len(sources),code)
    used=sum(x["attempts_used"] for x in sources)
    require(used<=3,"PROGRAM_RECOVERY_JOIN_BUDGET_EXHAUSTED")
    transfer={"target_mandate":mandate,"program_binding":binding,"sources":sources,
              "effect_authority":False}
    return {"proof":{"mandate":mandate,"scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT",
                     "attempts_used":used,"last_failures":{},
                     "historical_approvals_transfer":False,"effect_authority":False},
            "archive_digest":"sha256:"+hashlib.sha256(compact(transfer).encode()).hexdigest(),
            "program_transfer":transfer,"effect_authority":False}


def read_program_predecessor(receiver,program,mandate,predecessor,*,include_receipt=False):
    code="ARTIFACT_CARRIER_SCOPE_UNATTESTED"
    api=runpy.run_path(str(Path(__file__).with_name("program_continuity.py")))
    item={k:predecessor[k] for k in ("exit_comment_id","receipt_sha256")}
    material=api["read_exit"](receiver,item)
    run_id=material.get("run_id")
    require(isinstance(run_id,str) and run_id.isdigit() and int(run_id)<int(receiver.run),code)
    root=f"repos/{receiver.repo}/actions"
    source=receiver.gh(f"{root}/runs/{run_id}")
    require(str(source.get("id"))==run_id and source.get("status")=="completed"
            and source.get("conclusion")=="success" and recovery_channel(source) is not None,code)
    def rows(endpoint,key):
        pages=receiver.gh(endpoint,"--paginate","--slurp")
        require(isinstance(pages,list) and bool(pages),code)
        out=[x for page in pages for x in page[key]]
        require(all(page.get("total_count")==len(out) for page in pages)
                and len({x["id"] for x in out})==len(out),code)
        return out
    jobs=recovery_job(rows(f"{root}/runs/{run_id}/attempts/1/jobs?per_page=100","jobs"),recovery_channel(source))
    require(len(jobs)==1 and jobs[0].get("status")=="completed"
            and jobs[0].get("conclusion")=="success" and str(jobs[0].get("run_id"))==run_id
            and jobs[0].get("head_sha")==source.get("head_sha"),code)
    found=[a for a in rows(f"{root}/runs/{run_id}/artifacts?per_page=100","artifacts")
           if a.get("name")=="lf-native-issue-receiver-receipt"]
    require(len(found)==1 and type(found[0].get("id")) is int,code)
    downloaded=subprocess.run(["gh","api",f"{root}/artifacts/{found[0]['id']}/zip"],
        capture_output=True,check=False,timeout=30)
    require(downloaded.returncode==0,code)
    helper=runpy.run_path(str(Path(__file__).with_name("native_response.py")))
    try:
        prior=helper["read_program_recovery_archive"](downloaded.stdout,found[0],source,
            material,predecessor,admitted_program_binding(program),mandate,include_receipt=include_receipt)
    except (ValueError,KeyError,TypeError,OSError) as exc:
        raise RuntimeError(code) from exc
    require(receiver.gh(f"{root}/runs/{run_id}")==source
            and api["read_exit"](receiver,item)==material,code)
    return prior


def verify_program_recovery(receiver,program,mandate):
    """Read-only predecessor/attempt lineage check; preserve D07 pre-entry proof."""
    try:
        seed=program_prior_recovery(receiver,program,mandate)
        return previous_recovery_receipt(receiver,mandate,seed)
    except RuntimeError as exc:
        reason=str(exc)
    print("NATIVE_PROGRAM_STAGE_REJECTED="+compact({"reason":reason,"effect_authority":False}),flush=True)
    require(False,"NATIVE_PROGRAM_STAGE_REJECTED")


def bind_prior_recovery(receiver,eid,mandate,prior):
    """Bind evidence only to a new, already admitted isolated execution.
    This is the direct-construction alternative to the product carrier PIN;
    never import the old cursor, lease, judgment or effect permission.
    """
    if prior is None:
        return
    proof=prior["proof"]
    require(len(compact(prior).encode())<=22000,"ARTIFACT_CARRIER_REQUEST_INVALID")
    transfer=prior.get("program_transfer")
    joined=transfer is not None and "sources" in transfer
    require(((proof["mandate"]==mandate or tracking_correction_valid(prior,mandate)) if transfer is None else
             transfer.get("target_mandate")==mandate
             and transfer.get("effect_authority") is False
             and (proof["mandate"]==mandate if joined else
                  transfer.get("predecessor",{}).get("local_mandate")==proof["mandate"]))
            and proof["effect_authority"] is False
            and proof["historical_approvals_transfer"] is False
            and prior["effect_authority"] is False
            and (joined or (proof["source_head_sha"]==prior["source_head_sha"]
                            and proof["source_run_id"]==prior["source_run_id"])),
            "ARTIFACT_CARRIER_SCOPE_UNATTESTED")
    rb=receiver.sql("""WITH inserted AS (
      INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
      SELECT e.execution_id,'ARTIFACT','native-recovery-prior',
        private.lf_canonical_sha256_v1(:'prior'::jsonb),:'prior'::jsonb,p.stage
      FROM public.lf_operation_execution e
      JOIN private.lf_execution_pins_v1 p ON p.execution_id=e.execution_id AND p.pin_kind='OPERATION_REVISION'
      WHERE e.execution_id=:'eid' AND e.status='IN_PROGRESS'
        AND e.manifest->>'native_sandbox'='true' AND e.manifest->>'cost_mode'='ZERO_COST_ONLY'
        AND e.manifest->>'candidate_head_sha'=:'head' AND e.manifest->>'run_id'=:'run_id'
        AND e.manifest->'direct_mandate'=:'mandate'::jsonb
        AND (NOT (:'prior'::jsonb ? 'program_transfer') OR
          ((:'prior'::jsonb)#>'{program_transfer,target_mandate}'=e.manifest->'direct_mandate'
           AND (:'prior'::jsonb)#>'{program_transfer,program_binding}'=e.manifest->'native_program_binding'
           AND (((:'prior'::jsonb)#>'{program_transfer,predecessor}'=e.manifest#>'{native_program_binding,predecessors,0}'
             AND jsonb_array_length(e.manifest#>'{native_program_binding,predecessors}')=1
             AND (:'prior'::jsonb)#>'{program_transfer,predecessor,local_mandate}'=(:'prior'::jsonb)#>'{proof,mandate}')
             OR (jsonb_array_length(e.manifest#>'{native_program_binding,predecessors}')>1
               AND (:'prior'::jsonb)#>'{proof,mandate}'=e.manifest->'direct_mandate'
               AND (SELECT jsonb_agg(x->'predecessor' ORDER BY n) FROM
                 jsonb_array_elements((:'prior'::jsonb)#>'{program_transfer,sources}') WITH ORDINALITY AS q(x,n))
                 =e.manifest#>'{native_program_binding,predecessors}'
               AND (SELECT sum((x->>'attempts_used')::int) FROM
                 jsonb_array_elements((:'prior'::jsonb)#>'{program_transfer,sources}') AS q(x))
                 =((:'prior'::jsonb)#>>'{proof,attempts_used}')::int
               AND ((:'prior'::jsonb)#>>'{proof,attempts_used}')::int BETWEEN 0 AND 3))))
        AND (NOT (:'prior'::jsonb ? 'tracking_transport_correction') OR
          (NOT (:'prior'::jsonb ? 'program_transfer')
           AND (:'prior'::jsonb)#>'{tracking_transport_correction,target_mandate}'=e.manifest->'direct_mandate'
           AND (:'prior'::jsonb)#>'{tracking_transport_correction,source_mandate}'=(:'prior'::jsonb)#>'{proof,mandate}'
           AND ((:'prior'::jsonb)#>>'{tracking_transport_correction,reason}'='NATIVE_TRACKING_ISSUE_NOT_AUTHORIZED'
             OR ((:'prior'::jsonb)#>>'{tracking_transport_correction,reason}'='NATIVE_MANDATE_CONFIG_ZERO_USE_CORRECTION'
               AND (((:'prior'::jsonb)#>'{proof,mandate}')-'mandate_sha256'::text)=((e.manifest->'direct_mandate')-'mandate_sha256'::text)
               AND (:'prior'::jsonb)#>>'{proof,mandate,mandate_sha256}'<>e.manifest#>>'{direct_mandate,mandate_sha256}'
               AND (:'prior'::jsonb)#>'{tracking_transport_correction,source_run_id}'=(:'prior'::jsonb)->'source_run_id'
               AND (:'prior'::jsonb)#>'{tracking_transport_correction,archive_digest}'=(:'prior'::jsonb)->'archive_digest'))
           AND (:'prior'::jsonb)#>'{tracking_transport_correction,effect_authority}'='false'::jsonb
           AND (:'prior'::jsonb)#>'{proof,attempts_used}'='0'::jsonb
           AND (:'prior'::jsonb)#>'{proof,last_failures}'='{}'::jsonb
           AND (:'prior'::jsonb)#>'{proof,prior_archive_digest}'='null'::jsonb))
        AND p.pin_sha256=public.lf_operation_revision_sha256_v1(e.operation_code)
        AND NOT EXISTS (SELECT 1 FROM private.lf_execution_pins_v1 q
          WHERE q.execution_id=e.execution_id AND q.pin_key='native-recovery-prior')
      RETURNING pin_payload,pin_sha256
    ) SELECT coalesce((SELECT jsonb_build_object('payload',pin_payload,'sha256',pin_sha256)
      FROM inserted),'{}'::jsonb);""",eid,"",prior=compact(prior),mandate=compact(mandate),run_id=receiver.run)
    require(rb.get("payload")==prior and re.fullmatch(r"[0-9a-f]{64}",rb.get("sha256","")),
            "ARTIFACT_CARRIER_SCOPE_UNATTESTED")


def recovery_continuity_checkpoint(receiver,eid,history,prior_child,init):
    """Read current ledger before teardown; evidence for the next revision only."""
    mandate=init.get("direct_mandate")
    if not isinstance(mandate,dict):
        return None
    details=recovery_attempts_readback(receiver,eid,history,prior_child,details=True)
    previous=details.get("prior_recovery")
    prior=previous["proof"] if previous else {}
    inherited=prior.get("attempts_used",0)
    require(previous==init.get("prior_recovery"),"ARTIFACT_CARRIER_SCOPE_UNATTESTED")
    # Cross-operation lineage carries the budget, never the predecessor's
    # judgments, cursor, failed artifact or repair authority.
    last={} if previous and previous.get("program_transfer") else dict(prior.get("last_failures",{}))
    role=init.get("mandate_role","child")
    for h in history:
        key=role+":"+h["binding"]["cursor_step"]
        if h.get("receipt",{}).get("state")=="CONSUMED":
            last.pop(key,None)
        else:
            rb=(h.get("recovery_block") or {}).get("refusal")
            if rb is None and h.get("repairs"):
                rb=h["repairs"][-1].get("refusal")
            if h is history[-1] and h.get("receipt",{}).get("state")=="BLOCKED":
                observed=repair_readback(receiver,h["binding"])
                if observed:
                    rb=observed
            if rb and all(re.fullmatch(r"[0-9a-f]{64}",rb.get(k) or "")
                          for k in ("artifact_sha256","error_sha256")):
                last[key]={**rb,"outcome":rb["attempt_outcome"],"identity_verifiable":True}
    if prior_child is not None:
        child_proof=prior_child.get("recovery_continuity",{})
        for k in list(last):
            if k.startswith("child:"):
                last.pop(k)
        last.update({k:v for k,v in child_proof.get("last_failures",{}).items()
                     if k.startswith("child:")})
    external_key="external:"+role
    # Only query the additional pin family when it exists in the same ledger.
    # The result readback determines whether a failed artifact is still pending.
    external=receiver.sql("""SELECT coalesce((SELECT jsonb_build_object('incident',p.pin_payload->'incident',
      'result',(SELECT x.pin_payload#>>'{record,state}' FROM private.lf_execution_pins_v1 x
          WHERE x.execution_id=p.execution_id AND x.pin_key='native-external-result:'||split_part(p.pin_key,':',2)
          AND x.pin_sha256=private.lf_canonical_sha256_v1(x.pin_payload)))
      FROM private.lf_execution_pins_v1 p WHERE p.execution_id=:'eid'
      AND p.pin_key LIKE 'native-external-repair:%'
      AND p.pin_sha256=private.lf_canonical_sha256_v1(p.pin_payload)
      ORDER BY p.seq DESC LIMIT 1),'{}'::jsonb);""",eid,"")
    if external.get("incident"):
        if external.get("result")=="REVALIDATED":
            last.pop(external_key,None)
        else:
            last[external_key]=external["incident"]
    if prior_child is not None:
        child_last=prior_child.get("recovery_continuity",{}).get("last_failures",{})
        if "external:child" in child_last:
            last["external:child"]=child_last["external:child"]
    parent=init.get("local_parent_execution_id",eid)
    parent_rb=receiver.sql("""SELECT coalesce((SELECT jsonb_build_object(
        'execution_id',p.execution_id,'request_sha256',p.request_sha256,
        'operation_revision_sha256',r.pin_sha256,'scope',p.manifest->'direct_mandate')
      FROM public.lf_operation_execution p
      JOIN private.lf_execution_pins_v1 r ON r.execution_id=p.execution_id AND r.pin_kind='OPERATION_REVISION'
      WHERE p.execution_id=:'parent' AND p.manifest->'direct_mandate'=:'mandate'::jsonb
        AND p.manifest->>'native_sandbox'='true' AND p.manifest->>'cost_mode'='ZERO_COST_ONLY'
        AND p.manifest->>'candidate_head_sha'=:'head' AND p.manifest->>'run_id'=:'run_id'
        AND r.pin_sha256=public.lf_operation_revision_sha256_v1(p.operation_code)
        AND (p.execution_id=:'eid' OR
          private.lf_native_sandbox_parent_link_v1(:'eid')->>'parent_execution_id'=p.execution_id)),'{}'::jsonb);""",
      eid,"",parent=parent,mandate=compact(mandate),run_id=receiver.run)
    require(parent_rb.get("execution_id")==parent and parent_rb.get("scope")==mandate
            and all(re.fullmatch(r"[0-9a-f]{64}",parent_rb.get(k) or "")
                    for k in ("request_sha256","operation_revision_sha256")),
            "NATIVE_PROJECTION_PARENT_SCOPE_UNVERIFIED")
    # Do not nest earlier archives indefinitely; preserve their exact digest and
    # count while the current archive holds the current ledger readback.
    ledger={k:v for k,v in details.items() if k!="prior_recovery"}
    return {"mandate":mandate,"scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT",
            "source_head_sha":receiver.head,"source_run_id":receiver.run,
            "local_parent_execution_id":parent,"parent_readback":parent_rb,
            "attempts_used":inherited+details["attempts_used"],"last_failures":last,
            "ledger_readback":ledger,"prior_archive_digest":previous["archive_digest"] if previous else None,
            "historical_approvals_transfer":False,"effect_authority":False,
            **({"verified_terminal_archive_gaps":previous["verified_terminal_archive_gaps"]}
               if previous and previous.get("verified_terminal_archive_gaps") else {}),
            **({"program_binding":init["program_admission_readback"]["execution_program"]}
               if "program_admission_readback" in init else {})}


def recovery_attempts_readback(receiver,eid,history,prior_child=None,*,details=False):
    """Count issued repair pins in the admitted local parent/child mandate.
    A new workflow must supply its own verified durable carrier; this query
    never adopts a foreign execution or historical approval.
    """
    prior_history=prior_child["history"] if prior_child is not None else []
    if not callable(getattr(receiver,"sql",None)):
        used=sum(len(h.get("repairs",[])) for h in prior_history+history)
        return {"attempts_used":used,"inherited_attempts_used":0,"prior_recovery":None} if details else used
    child=prior_child.get("execution_id") if prior_child is not None else ""
    require(isinstance(child,str) and (prior_child is None or bool(child)),
            "NATIVE_PROJECTION_PARENT_SCOPE_UNVERIFIED")
    rb=receiver.sql("""WITH scope AS (
      SELECT e.execution_id FROM public.lf_operation_execution e
      WHERE e.execution_id=:'eid' AND e.manifest->>'native_sandbox'='true'
        AND e.manifest->>'cost_mode'='ZERO_COST_ONLY'
        AND e.manifest->>'candidate_head_sha'=:'head' AND e.manifest->>'run_id'=:'run_id'
        AND (:'child'='' OR
          (private.lf_native_sandbox_parent_link_v1(e.execution_id)->>'parent_execution_id'=e.execution_id
           AND private.lf_native_sandbox_parent_link_v1(e.execution_id)->>'child_execution_id'=:'child'))
      UNION ALL
      SELECT c.execution_id FROM public.lf_operation_execution c
      WHERE c.execution_id=:'child' AND c.status='COMPLETED'
        AND c.manifest->>'native_sandbox'='true' AND c.manifest->>'cost_mode'='ZERO_COST_ONLY'
        AND c.manifest->>'candidate_head_sha'=:'head' AND c.manifest->>'run_id'=:'run_id'
        AND private.lf_native_sandbox_parent_link_v1(c.execution_id)->>'parent_execution_id'=:'eid'
    ), prior AS (
      SELECT p.pin_payload AS payload,
        p.pin_sha256=private.lf_canonical_sha256_v1(p.pin_payload)
        AND ((NOT (p.pin_payload ? 'program_transfer')
              AND NOT (p.pin_payload ? 'tracking_transport_correction')
              AND p.pin_payload#>'{proof,mandate}'=e.manifest->'direct_mandate')
          OR (NOT (p.pin_payload ? 'program_transfer')
              AND p.pin_payload#>'{tracking_transport_correction,target_mandate}'=e.manifest->'direct_mandate'
              AND p.pin_payload#>'{tracking_transport_correction,source_mandate}'=p.pin_payload#>'{proof,mandate}'
              AND ((p.pin_payload#>>'{tracking_transport_correction,reason}'='NATIVE_TRACKING_ISSUE_NOT_AUTHORIZED'
                     AND p.pin_payload#>>'{proof,mandate,tracking_issue}'<>e.manifest#>>'{direct_mandate,tracking_issue}')
                   OR (p.pin_payload#>>'{tracking_transport_correction,reason}'='NATIVE_MANDATE_CONFIG_ZERO_USE_CORRECTION'
                     AND p.pin_payload#>>'{proof,mandate,tracking_issue}'=e.manifest#>>'{direct_mandate,tracking_issue}'
                     AND p.pin_payload#>>'{proof,mandate,mandate_sha256}'<>e.manifest#>>'{direct_mandate,mandate_sha256}'
                     AND p.pin_payload#>'{tracking_transport_correction,source_run_id}'=p.pin_payload->'source_run_id'
                     AND p.pin_payload#>'{tracking_transport_correction,archive_digest}'=p.pin_payload->'archive_digest'))
              AND p.pin_payload#>'{tracking_transport_correction,effect_authority}'='false'::jsonb
              AND p.pin_payload#>'{proof,attempts_used}'='0'::jsonb
              AND p.pin_payload#>'{proof,last_failures}'='{}'::jsonb
              AND p.pin_payload#>'{proof,prior_archive_digest}'='null'::jsonb
              AND ((p.pin_payload#>'{proof,mandate}')-'tracking_issue'::text-'mandate_sha256'::text)
                  =((e.manifest->'direct_mandate')-'tracking_issue'::text-'mandate_sha256'::text))
          OR (p.pin_payload#>'{program_transfer,target_mandate}'=e.manifest->'direct_mandate'
            AND p.pin_payload#>'{program_transfer,program_binding}'=e.manifest->'native_program_binding'
            AND p.pin_payload#>'{program_transfer,effect_authority}'='false'::jsonb
            AND ((jsonb_array_length(e.manifest#>'{native_program_binding,predecessors}')=1
              AND p.pin_payload#>'{program_transfer,predecessor}'=e.manifest#>'{native_program_binding,predecessors,0}'
              AND p.pin_payload#>'{program_transfer,predecessor,local_mandate}'=p.pin_payload#>'{proof,mandate}')
              OR (jsonb_array_length(e.manifest#>'{native_program_binding,predecessors}')>1
                AND p.pin_payload#>'{proof,mandate}'=e.manifest->'direct_mandate'
                AND (SELECT jsonb_agg(x->'predecessor' ORDER BY n) FROM
                  jsonb_array_elements(p.pin_payload#>'{program_transfer,sources}') WITH ORDINALITY AS q(x,n))
                  =e.manifest#>'{native_program_binding,predecessors}'
                AND (SELECT sum((x->>'attempts_used')::int) FROM
                  jsonb_array_elements(p.pin_payload#>'{program_transfer,sources}') AS q(x))
                  =(p.pin_payload#>>'{proof,attempts_used}')::int
                AND (p.pin_payload#>>'{proof,attempts_used}')::int BETWEEN 0 AND 3))))
        AND p.pin_payload#>>'{proof,scope}'='PUBLIC_SOURCE_SANDBOX_NON_EFFECT'
        AND p.pin_payload#>'{proof,historical_approvals_transfer}'='false'::jsonb
        AND p.pin_payload#>'{proof,effect_authority}'='false'::jsonb
        AND p.pin_payload->'effect_authority'='false'::jsonb AS verified
      FROM scope s JOIN public.lf_operation_execution e USING(execution_id)
      JOIN private.lf_execution_pins_v1 p USING(execution_id)
      WHERE s.execution_id=:'eid' AND p.pin_kind='ARTIFACT' AND p.pin_key='native-recovery-prior'
    ), repair AS (
      SELECT p.pin_sha256=private.lf_canonical_sha256_v1(p.pin_payload)
          AND a.attempt_id IS NOT NULL AND a.identity_verifiable AS verified,
        coalesce(a.reuse_decision='REUSE_ARTIFACT_REJUDGE'
          AND src.identity_verifiable AND a.artifact_equal_to_reuse_source IS TRUE
          AND src.step_id=a.step_id AND src.operation_code=a.operation_code
          AND a.build_sha256=src.build_sha256 AND a.artifact_sha256=src.artifact_sha256
          AND a.evaluation_sha256<>src.evaluation_sha256,false) AS rejudge
      FROM scope s JOIN private.lf_execution_pins_v1 p USING(execution_id)
      LEFT JOIN private.lf_operation_step_attempts_v1 a ON a.execution_id=p.execution_id
        AND a.attempt_id::text=p.pin_payload#>>'{refusal,attempt_id}'
        AND a.step_id=p.pin_payload->>'step_id'
        AND a.outcome IN ('BLOCKED','RETURN','FAIL')
      LEFT JOIN private.lf_operation_step_attempts_v1 src ON src.attempt_id=a.would_reuse_from_attempt_id
      WHERE p.pin_kind='ARTIFACT' AND p.pin_key LIKE 'native-repair:%'
      UNION ALL
      SELECT (p.pin_sha256=private.lf_canonical_sha256_v1(p.pin_payload)
          AND p.pin_payload->'mandate'=e.manifest->'direct_mandate'
          AND p.pin_payload->>'revision'=r.pin_sha256
          AND r.pin_sha256=public.lf_operation_revision_sha256_v1(e.operation_code)
          AND p.pin_payload#>>'{incident,mandate}'=e.manifest#>>'{direct_mandate,mandate_sha256}'
          AND p.pin_payload#>'{incident,identity_verifiable}'='true'::jsonb
          AND p.pin_payload#>'{observation,verified}'='true'::jsonb
          AND p.pin_payload#>'{observation,terminal}'='true'::jsonb
          AND p.pin_payload#>'{observation,incident}'=p.pin_payload->'incident'
          AND p.pin_payload#>>'{observation,head_sha}'=e.manifest->>'candidate_head_sha'
          AND p.pin_payload->'effect_authority'='false'::jsonb
          AND p.pin_payload->'production_write'='false'::jsonb) IS TRUE AS verified,
          false AS rejudge
      FROM scope s JOIN public.lf_operation_execution e USING(execution_id)
      JOIN private.lf_execution_pins_v1 p USING(execution_id)
      JOIN private.lf_execution_pins_v1 r ON r.execution_id=e.execution_id AND r.pin_kind='OPERATION_REVISION'
      WHERE p.pin_kind='ARTIFACT' AND p.pin_key LIKE 'native-external-repair:%'
    ) SELECT jsonb_build_object('scope_count',(SELECT count(*) FROM scope),
      'total',count(*),'verified',count(*) FILTER (WHERE verified IS TRUE),
      'attempts_used',count(*) FILTER (WHERE verified IS TRUE AND NOT rejudge),
      'rejudges',count(*) FILTER (WHERE verified IS TRUE AND rejudge),
      'prior_count',(SELECT count(*) FROM prior),
      'prior_verified',(SELECT count(*) FROM prior WHERE verified IS TRUE),
      'prior_recovery',(SELECT payload FROM prior WHERE verified IS TRUE LIMIT 1)) FROM repair;""",
      eid,"",child=child,run_id=receiver.run)
    require(isinstance(rb,dict) and rb.get("scope_count")== (2 if prior_child is not None else 1)
            and type(rb.get("total")) is int and rb.get("verified")==rb["total"]
            and type(rb.get("attempts_used")) is int and type(rb.get("rejudges")) is int
            and rb["attempts_used"]>=0 and rb["rejudges"]>=0
            and rb["attempts_used"]+rb["rejudges"]==rb["total"],
            "NATIVE_PROJECTION_PARENT_SCOPE_UNVERIFIED")
    prior_count=rb.get("prior_count",0)
    previous=rb.get("prior_recovery")
    require(type(prior_count) is int and prior_count in (0,1)
            and rb.get("prior_verified",0)==prior_count
            and (prior_count==0)==(previous is None),
            "ARTIFACT_CARRIER_SCOPE_UNATTESTED")
    inherited=previous["proof"]["attempts_used"] if previous else 0
    require(type(inherited) is int and 0<=inherited<=3,"ARTIFACT_CARRIER_SCOPE_UNATTESTED")
    rb["inherited_attempts_used"]=inherited
    return rb if details else rb["attempts_used"]+inherited


def require_recovery_budget(consumer,policy,used):
    recovery=consumer["bounded_recovery_settings"](policy,attempts_used=used)
    require(recovery["remaining"]>0,
            "NATIVE_REPAIR_REQUIRES_GOVERNED_HANDOFF:"+
            ("AUTOMATIC_RECOVERY_DISABLED" if not recovery["enabled"]
             else "REPAIR_BUDGET_EXHAUSTED"))
    return recovery


def consume_operation(receiver,native_dispatch,consumer,owner,eid,steps,init,receipt_path,prior_child=None,
                      before_dispatch=None,specialized_prior=None):
    history=[]
    offer=init["offer"]
    inherited=init.get("prior_recovery")
    if inherited:
        bind_prior_recovery(receiver,eid,init["direct_mandate"],inherited)
    try:
        # Post-admission hooks (e.g. staged-program successor claim) run inside
        # the existing checkpoint boundary, so a failure leaves a recovery receipt.
        if before_dispatch is not None:
            before_dispatch()
        d06_ci=None
        # Additive P3 candidate binding. The policy and exact admitted operation
        # determine whether CI is applicable; legacy work without the candidate
        # source retains its original gate. No production path is installed.
        ci_module=init["modular_configuration"]["snapshot"]["policy_payload"]["modules"].get("ci")
        candidate=Path(__file__).resolve().parents[2]/"transversal_assets/d06_live_ci.py"
        if candidate.is_file() and isinstance(ci_module,dict) and ci_module.get("activation")!="DISABLED":
            d06_ci=runpy.run_path(str(candidate))["consume_live_ci"](receiver,eid,init,native_wait_policy())
            if d06_ci["receipt"].get("decision") not in ("LEGACY","PERMITIR"):
                error=RuntimeError("D06_CI_CONTINUATION_REQUIRED:"+compact(d06_ci["receipt"]))
                error.wait_evidence={"next_action":(d06_ci["receipt"].get("wait") or {}).get("next_action")
                    or "RECOVER_AUTHORIZED_CONTINUATION","d06_ci":d06_ci}
                raise error
        while offer["state"]=="OPEN":
            o=offer["offer"]; did=o["dispatch_id"]; cursor=o["cursor_step"]
            binding={"execution_id":eid,"dispatch_id":did,"cursor_step":cursor,"head_sha":receiver.head,
                     "event_sha":receiver.event_sha,"run_id":receiver.run,"pr_number":receiver.pr_number,
                     "tracking_issue":receiver.issue,"phase":"CLAIM","offer_sha256":offer["offer_sha256"]}
            if isinstance(init.get("direct_mandate"),dict):
                binding.update(mandate_sha256=init["direct_mandate"]["mandate_sha256"],
                               parent_execution_id=init["local_parent_execution_id"])
            request={"schema_version":"LF_HARNESS_NATIVE_OPERATIONAL_HANDOFF_V1","binding":binding,
                     "task":{"offer":o,"instruction":"Reclama este despacho exacto en la sesión nativa activa; aún no emitas juicio."},
                     "reply_format":{"intent":"CLAIM","dispatch_id":did,"offer_sha256":offer["offer_sha256"]},"effect_authority":False}
            ack=native_dispatch(request)
            require_current(receiver,"NATIVE_HEAD_CHANGED")
            require(ack["material"]==request["reply_format"],"NATIVE_CLAIM_RESPONSE_MISMATCH")
            claimed=receiver.sql("SELECT public.lf_native_sandbox_claim_v1(:'eid',:'did'::bigint,:'offer',:'native_owner',:'claim_ref',:'ttl'::int);",
              eid,cursor,did=str(did),offer=offer["offer_sha256"],native_owner=owner,claim_ref=ack["response_ref"],ttl=os.environ.get("LF_NATIVE_LEASE_TTL","240"))
            require(claimed["state"]=="CLAIMED" and claimed["dispatch_claim"]["lease_fence"]>0,"NATIVE_CLAIM_NOT_ATTESTED")
            print("NATIVE_PG17_CLAIMED="+compact(claimed),flush=True)
            bind={**binding,"phase":"EVALUATE","contract_pin_sha256":claimed["contract_pin_sha256"],
                  "dispatch_claim_sha256":claimed["dispatch_claim_sha256"],"lease_fence":claimed["dispatch_claim"]["lease_fence"]}
            task={"contract":claimed["contract"],"dispatch_claim":claimed["dispatch_claim"],"prior_receipts":list(history),
                  "instruction":"Evalúa realmente los criterios registrados en la sesión activa, usando los archivos exactos y los recibos anteriores. No declares independencia."}
            history.append({"binding":bind,"contract":claimed["contract"],"claim":claimed["dispatch_claim"],"receipt":{"state":"CLAIMED_NOT_CONSUMED"}})
            reply_format={"verdict":"PASS | FAIL | BLOCKED","findings":[{"criterion":"exact criterion","verdict":"PASS | FAIL | BLOCKED","reason":"actual evidence and conclusion","evidence_ref":"exact registered ref"}]}
            if claimed["contract"]["task"].get("kind")=="BUILD_CANDIDATE":
                reply_format["candidate_sha"]="exact off-branch single-parent candidate commit; do not move active head"
            if "specialized_review" in claimed["contract"]["task"]:
                task["instruction"] += (" Construye el request exacto desde las fuentes fijadas y ejecuta el juez SALY completo. "
                    "Conserva el recibo de ciclo íntegro en output_path mediante un commit candidato de un solo padre, "
                    "usando envelope del bridge. Recobra prior cuando exista; añade una sola evaluación real. "
                    "El PASS del carrier significa recibo válido, no aprobación artística. No publiques imágenes privadas.")
            handoff={"schema_version":"LF_HARNESS_NATIVE_OPERATIONAL_HANDOFF_V1","binding":bind,"task":task,
                     "reply_format":reply_format,"effect_authority":False}
            # Exercise refusal on the *same live dispatch* before publication, not a separate fixture.
            try:
                native_dispatch({**handoff,"binding":{**bind,"lease_fence":bind["lease_fence"]+1}})
            except RuntimeError as exc:
                if str(exc)=="SUPERSEDED_BY_MERGE":
                    raise
                require(str(exc)=="NATIVE_CONTRACT_CLAIM_READBACK_REQUIRED","NATIVE_WRONG_FENCE_REFUSAL_MISMATCH")
            else:
                raise RuntimeError("NATIVE_WRONG_FENCE_NOT_REFUSED")
            history[-1]["wrong_fence_emission_refused"]=True
            answer=native_dispatch(handoff)
            while True:
                ans=answer["material"]; ref=answer["response_ref"]
                digest=receiver.sql("SELECT to_jsonb(private.lf_canonical_sha256_v1(:'answer'::jsonb));",eid,cursor,answer=compact(ans))
                evidence={"native_judgment":ans,"native_receipt":{"dispatch_id":did,"lease_fence":bind["lease_fence"],
                    "contract_pin_sha256":bind["contract_pin_sha256"],"dispatch_claim_sha256":bind["dispatch_claim_sha256"],
                    "response_ref":ref,"judgment_sha256":digest,"native_owner_verified":True,"independence_attested":False}}
                if d06_ci is not None:
                    evidence["d06_ci_receipts"]=d06_ci["records"]
                if "repair_receipt" in answer:
                    require(answer["repair_receipt"]["corrected_judgment_sha256"]==digest,
                            "NATIVE_REPAIR_CORRECTED_DIGEST_MISMATCH")
                    evidence["native_receipt"]["repair_receipt_sha256"]=answer["repair_receipt_sha256"]
                if claimed["contract"]["task"].get("kind")=="BUILD_CANDIDATE":
                    require(ans.get("verdict")=="PASS","NATIVE_BUILD_REQUIRES_ACTUAL_CANDIDATE")
                    candidate=verify_candidate(receiver,claimed["contract"],ans,
                                               specialized_prior=specialized_prior)
                    if "specialized_review_artifact" in candidate:
                        # Keep the full public JSON in the existing receipt archive,
                        # not a large SQL argument or another persistence ledger.
                        history[-1]["specialized_review_artifact"]=candidate.pop("specialized_review_artifact")
                    evidence["candidate_artifact"]=candidate
                    history[-1]["verified_candidate_artifact"]=candidate
                    history[-1]["native_response_ref"]=ref
                require_current(receiver,"NATIVE_HEAD_CHANGED")
                settled=receiver.sql(r"""BEGIN;
                  SET LOCAL ROLE service_role;
                  SELECT public.lf_harness_record_step_leased_v1(:'eid',:'cursor',:'ref',:'evidence'::jsonb,:'eid',:'native_owner',:'fence'::bigint) AS result \gset
                  SELECT public.lf_native_sandbox_settle_v1(:'eid',:'did'::bigint,:'native_owner',:'fence'::bigint,:'result'::jsonb);
                  COMMIT;""",eid,cursor,ref=ref,evidence=compact(evidence),native_owner=owner,fence=str(bind["lease_fence"]),did=str(did))
                print("NATIVE_PG17_CONSUMED="+compact(settled),flush=True)
                history[-1].update({"native_response_ref":ref,"receipt":settled})
                if settled["state"]=="CONSUMED":
                    if d06_ci is not None:
                        read=receiver.sql("SELECT evidence_payload->'d06_ci_receipts' FROM public.lf_operation_execution_steps WHERE execution_id=:'eid' AND step_id=:'cursor';",eid,cursor)
                        require(read==d06_ci["records"],"D06_CI_LEASED_RECORDER_READBACK_MISMATCH")
                        history[-1]["d06_ci_recorder_readback"]=read
                    if "repair_receipt" in answer:
                        proof=answer["repair_receipt"].get("recovery_evidence")
                        if isinstance(proof,dict):
                            recovered={**proof,"revalidation":"CONSUMED",
                                "settlement_receipt_sha256":settled.get("receipt_sha256"),
                                "corrected_judgment_sha256":digest}
                            if callable(consumer.get("prepare_learning")) and recovered.get("error_sha256"):
                                recovered["learning_preparation"]=consumer["prepare_learning"](
                                    {"state":"JUDGMENT_CONSISTENT","verdict":"FAIL",
                                     "recovery_evidence":dict(recovered)},ref)
                            history[-1]["recovery_evidence"]=recovered
                    break
                require(claimed["contract"]["task"]["kind"]=="EVALUATE",
                        "NATIVE_BUILD_REPAIR_REQUIRES_GOVERNED_HANDOFF")
                # The same admitted mandate shares one budget across its steps
                # and its verified child, not a new budget per refusal/dispatch.
                budget=recovery_attempts_readback(receiver,eid,history,prior_child,details=True)
                previous=budget.get("prior_recovery")
                require(previous==inherited,"ARTIFACT_CARRIER_SCOPE_UNATTESTED")
                used=budget["attempts_used"]+budget["inherited_attempts_used"]
                if previous and not previous.get("program_transfer"):
                    prior_failure=previous["proof"]["last_failures"].get(
                        init.get("mandate_role","child")+":"+cursor)
                    if prior_failure and not history[-1].get("repairs"):
                        history[-1]["prior_revision_attempt"]=prior_failure
                require_recovery_budget(consumer,init["modular_configuration"]["snapshot"]["policy_payload"],used)
                answer=resolve_refusal(receiver,native_dispatch,consumer,handoff,settled,ans,history[-1])
            offer=resolve_consumed_successor(receiver,eid,settled,steps)
        final=receiver.sql("""SELECT jsonb_build_object('execution',public.lf_harness_execution_state_v1(:'eid'),
         'dispatches',(SELECT jsonb_agg(to_jsonb(d) ORDER BY dispatch_id) FROM private.lf_harness_dispatch_v1 d WHERE execution_id=:'eid'),
         'attempts',(SELECT jsonb_agg(jsonb_build_object('attempt_id',attempt_id,'step_id',step_id,'outcome',outcome,'identity_verifiable',identity_verifiable) ORDER BY attempt_id) FROM private.lf_operation_step_attempts_v1 WHERE execution_id=:'eid'),
         'contracts_issued',(SELECT count(*) FROM private.lf_execution_pins_v1 WHERE execution_id=:'eid' AND pin_key LIKE 'native-contract:%'),
         'contracts_consumed',(SELECT count(*) FROM private.lf_execution_pins_v1 WHERE execution_id=:'eid' AND pin_key LIKE 'native-consumed:%'),
         'repair_pins',(SELECT coalesce(jsonb_agg(jsonb_build_object('key',pin_key,'sha256',pin_sha256,
           'payload',pin_payload,'verified',pin_sha256=private.lf_canonical_sha256_v1(pin_payload)) ORDER BY seq),'[]'::jsonb)
           FROM private.lf_execution_pins_v1 WHERE execution_id=:'eid'
             AND (pin_key LIKE 'native-repair:%' OR pin_key LIKE 'native-repair-consumed:%')));""",eid,"")
        exit_gate=terminal_readback(final,history,steps,eid,offer)
        snapshot=modular_policy_readback(receiver,eid)
        require(snapshot==init["modular_configuration"],"NATIVE_MODULAR_POLICY_READBACK_CHANGED")
        receipt={"state":"LOCAL_PG17_NATIVE_OPERATION_COMPLETED","execution_id":eid,"history":history,"final":final,"exit_gate":exit_gate,
         "admission":init["admission"],"modular_configuration":snapshot,"head_sha":receiver.head,"run_id":receiver.run,
         "independent_judge_attested":False,"official_edge_oidc_attested":False,"effect_authority":False,
         "production_write":False,"paid_model_api_calls":0,"schema_projection":True}
        if d06_ci is not None:
            receipt["d06_ci"]=d06_ci
        continuity=recovery_continuity_checkpoint(receiver,eid,history,prior_child,init)
        if continuity is not None:
            receipt["recovery_continuity"]=continuity
        receipt_path.write_text(compact(receipt)+"\n")
        print("LF_HARNESS_NATIVE_OPERATIONAL_RECEIPT="+compact(receipt),flush=True)
        return receipt
    except Exception as exc:
        if str(exc)=="SUPERSEDED_BY_MERGE":
            raise
        checkpoint=failure_checkpoint(receiver,eid,history,offer,str(exc))
        wait_evidence=getattr(exc,"wait_evidence",None)
        if isinstance(wait_evidence,dict):
            checkpoint["wait_readback"]=wait_evidence
            checkpoint["exit_gate"]["next_action"]=wait_evidence["next_action"]
        if _is_claim_qualification_pending(exc):
            gate=checkpoint["exit_gate"]
            state=(gate.get("canonical_readback") or {}).get("execution") or {}
            require(state.get("status")=="IN_PROGRESS" and state.get("lease",{}).get("held") is False
                    and state.get("cursor_step")==exc.evidence["binding"]["cursor_step"]
                    and not history,"NATIVE_CLAIM_QUALIFICATION_STATE_UNVERIFIED")
            gate.update(state="NONTERMINAL_CLAIM_PUBLISHED",qualification_only=True,
                        durable_resume_attested=False,
                        next_action="REENTER_AUTHORIZED_NATIVE_CARRIER_AND_CONSUME_FRESH_CLAIM")
            checkpoint["claim_qualification"]=exc.evidence
        for h in history:
            evidence=(h.get("recovery_block") or {}).get("recovery_evidence")
            if evidence and callable(consumer.get("prepare_learning")) and h.get("native_response_ref"):
                evidence["learning_preparation"]=consumer["prepare_learning"](
                    {"state":"JUDGMENT_CONSISTENT","verdict":"FAIL",
                     "recovery_evidence":dict(evidence)},h["native_response_ref"])
        if prior_child is not None:
            checkpoint["child_receipt"]=prior_child
        # A failing continuity readback must not erase the actual observed
        # checkpoint. This provisional archive never claims verified recovery.
        receipt_path.write_text(compact(checkpoint)+"\n")
        continuity=recovery_continuity_checkpoint(receiver,eid,history,prior_child,init)
        if continuity is not None:
            checkpoint["recovery_continuity"]=continuity
        receipt_path.write_text(compact(checkpoint)+"\n")
        print("LF_HARNESS_NATIVE_EXIT_NOT_COMPLETE="+compact(checkpoint["exit_gate"]),flush=True)
        raise

def ensure_active_parent(receiver,parent,binding,first_step,admission):
    """Verify the parent created by the existing disposable admission before admitting its child."""
    readback=receiver.sql("""SELECT jsonb_build_object(
      'state',public.lf_harness_execution_state_v1(e.execution_id),
      'request_sha256',e.request_sha256,
      'parent_binding',e.manifest->'native_parent_binding',
      'revision_sha256',public.lf_operation_revision_sha256_v1(e.operation_code))
      FROM public.lf_operation_execution e WHERE e.execution_id=:'eid';""",parent,"") or {}
    state=readback.get("state") or {}
    revisions=[p.get("sha256") for p in admission.get("pins",[]) if p.get("kind")=="OPERATION_REVISION"]
    revision=readback.get("revision_sha256") or ""
    require(admission.get("outcome")=="ADMITTED"
            and admission.get("execution_id")==parent==binding.get("parent_execution_id")==state.get("execution_id")
            and state.get("status")=="IN_PROGRESS" and state.get("closed_state")=="ACTIVE"
            and state.get("cursor_step")==first_step and state.get("effect_authority") is False
            and re.fullmatch(r"[0-9a-f]{64}",revision) and revisions==[revision]
            and readback.get("parent_binding")==binding
            and readback.get("request_sha256")==binding.get("parent_request_sha256"),
            "PARENT_EXECUTION_ENSURE_ACTIVE_READBACK_REQUIRED")


def parent_activation_readback(bound,binding,child):
    # Authority comes from the same PG17 transaction, never from a percentage
    # or an assertion in a response. This checks the carrier's exact readback.
    gate=child["exit_gate"]
    proof=bound.get("proof") or {}
    offer=bound.get("offer") or {}
    require(bound.get("state") in {"BOUND","REPLAY_BOUND"}
            and bound.get("effect_authority") is False
            and proof.get("effect_authority") is False
            and proof.get("binding")==binding
            and proof.get("child_execution_id")==child.get("execution_id")==binding["child_execution_id"]
            and gate.get("state")=="TERMINAL_READBACK_VERIFIED"
            and gate.get("open_dispatches")==0 and gate.get("lease_held") is False
            and proof.get("child_contracts_consumed")==gate.get("contracts_consumed")
            and proof.get("child_receipt_sha256s")==[h["receipt"]["receipt_sha256"] for h in child["history"]]
            and isinstance(bound.get("proof_sha256"),str)
            and re.fullmatch(r"[0-9a-f]{64}",bound["proof_sha256"])
            and offer.get("state")=="OPEN"
            and offer.get("offer",{}).get("execution_id")==binding["parent_execution_id"],
            "NATIVE_PARENT_CONTINUATION_READBACK_REQUIRED")
    return offer

def _run(receiver,native_dispatch):
    require(os.environ.get("SUPABASE_ENV")=="sandbox" and os.environ.get("LF_COST_MODE")=="ZERO_COST_ONLY"
            and os.environ.get("LF_NATIVE_OPERATIONAL_SANDBOX")=="true","NATIVE_SANDBOX_REQUIRED")
    root=Path.cwd()
    event=json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text())
    raw=event["pull_request"]["body"]
    matches=re.findall(r"(?ms)^<!-- LF_NATIVE_OPERATION_CONFIG\n(.*?)\n-->\s*$",raw)
    require(len(matches)==1,"NATIVE_OPERATION_CONFIG_REQUIRED")
    config=json.loads(matches[0]); steps=config["steps"]
    require(config.get("scope")=="PUBLIC_SOURCE_SANDBOX_NON_EFFECT","NATIVE_OPERATION_CONFIG_INVALID")
    require_current(receiver,"NATIVE_OPERATION_CONFIG_INVALID")
    verify_native_tracking_issue(receiver)
    mandate=direct_mandate_identity(receiver,config)
    tracking_correction=None
    if "tracking_issue_correction" in config:
        old_issue=config["tracking_issue_correction"]
        require(type(old_issue) is int and old_issue>0 and old_issue!=receiver.issue
                and "program" not in config and "parent_steps" not in config,
                "NATIVE_OPERATION_CONFIG_INVALID")
        tracking_correction=direct_mandate_identity(receiver,config,tracking_issue=old_issue)
    config_correction=config.get("mandate_config_correction")
    if "mandate_config_correction" in config:
        require(isinstance(config_correction,dict)
                and set(config_correction)=={"source_mandate_sha256","target_mandate_sha256","source_run_id","archive_digest"}
                and all(isinstance(v,str) for v in config_correction.values())
                and re.fullmatch(r"[a-f0-9]{64}",config_correction["source_mandate_sha256"])
                and config_correction["target_mandate_sha256"]==mandate["mandate_sha256"]
                and config_correction["source_mandate_sha256"]!=mandate["mandate_sha256"]
                and re.fullmatch(r"[1-9][0-9]*",config_correction["source_run_id"])
                and re.fullmatch(r"sha256:[a-f0-9]{64}",config_correction["archive_digest"])
                and tracking_correction is None and not any(k in config for k in ("program","predecessors","parent_steps"))
                and all(isinstance(s,dict) and s.get("kind","EVALUATE")=="EVALUATE" for s in steps),
                "NATIVE_OPERATION_CONFIG_INVALID")
    local_mandate=mandate
    # Generic staged-program successor admission (no-op without "program").
    # Read-only verification now; consumption is recorded only once the local
    # operation is admitted and open (claim_program_stage).
    program_api=runpy.run_path(str(Path(__file__).with_name("program_continuity.py")))
    program=verify_program_stage(program_api,receiver,config,mandate)
    if program is not None:
        print("LF_NATIVE_PROGRAM_STAGE_VERIFIED="+compact(program_api["public_view"](program)),flush=True)
    program_box=[program]
    def claim_hook():
        program_box[0]=claim_program_stage(program_api,receiver,program_box[0])
    prepare_steps(receiver,root,steps)
    parent_steps=config.get("parent_steps")
    if "parent_steps" in config:
        prepare_steps(receiver,root,parent_steps)
        require(len(steps)+len(parent_steps)<=8,"NATIVE_MANDATE_STEP_BUDGET_EXCEEDED")
    specialized_prior=None
    if any("specialized_review" in s for s in steps+(parent_steps or [])):
        specialized_prior=saly_review_bridge()["prepare_step"](receiver,steps,parent_steps,program,mandate,read_program_predecessor)
        program=program_api["enable_exclusive_stage"](receiver,program)
        program_box[0]=program
    # Existing native cognitive contract generator, not a second template.
    consumer_dir=root/"sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction"
    selector_dir=root/"sandbox/lf_contract_gate_test/transversal_assets/capability_selector"
    import sys
    sys.path[:0]=[str(consumer_dir),str(selector_dir)]
    try: consumer=runpy.run_path(str(consumer_dir/"native_evaluation_consumer.py"))
    finally: del sys.path[:2]
    # The owner event has been checked and the carrier is running in CI.
    # The template is pinned at admission, with no effect/publication event.
    def continuation_template(policy):
        return consumer["_continuation"]("CONTINUE_CANONICAL_NEXT_CONTRACT",
           "Consume el contrato del despacho reclamado y evalúa las fuentes exactas; no afirmes independencia ni autoridad de efecto.",
           "Recibo persistido, cursor canónico leído y siguiente despacho atendido.",
           policy=policy,authorized_events=native_continuation_events(
               policy,parent_required=parent_steps is not None))
    eid="EXEC-NATIVE-"+receiver.run
    op="OP_NATIVE_"+receiver.run
    policy=modular_policy_source(receiver,eid,config["scope"])["policy_payload"]
    if consumer["bounded_recovery_settings"](policy)["enabled"]:
        if program is not None and program["predecessors"]:
            prior=verify_program_recovery(receiver,program,mandate)
        elif tracking_correction is not None:
            prior=previous_recovery_receipt(receiver,mandate,tracking_correction=tracking_correction)
            require(prior is not None,"ARTIFACT_CARRIER_SCOPE_UNATTESTED")
        elif config_correction is not None:
            prior=previous_recovery_receipt(receiver,mandate,config_correction=config_correction)
        else:
            prior=previous_recovery_receipt(receiver,mandate)
    else:
        require(config_correction is None and tracking_correction is None and (program is None or not program["predecessors"]),
                "NATIVE_REPAIR_AUTHORITY_UNVERIFIED")
        # The existing single switch preserves the old carrier without any
        # new archive read or inherited retry authority.
        mandate=None
        prior=None
    owner="native:"+str(receiver.gh(f"repos/{receiver.repo}")["owner"]["id"])+":"+receiver.run
    receipt_path=Path(os.environ["TEST_DIR"])/"native-issue-dispatch-receipt.json"
    if parent_steps is None:
        init=admit_operation(receiver,eid,op,steps,continuation_template,{},config["scope"],mandate,program=program)
        init.update(direct_mandate=mandate,prior_recovery=prior,mandate_role="child",local_parent_execution_id=eid)
        require(init["offer"]["state"]=="OPEN","NATIVE_OPEN_FAILED")
        result=consume_operation(receiver,native_dispatch,consumer,owner,eid,steps,init,receipt_path,
                                 before_dispatch=claim_hook,specialized_prior=specialized_prior)
        publish_exit_continuation(receiver,result,receipt_path,local_mandate,program_box[0])
        return 0

    # Both operations and their exact relationship are pinned from the owner
    # event before the first claim. This is an isolated sandbox mandate, not
    # adoption of a historical execution or official effect authority.
    parent=eid+"-PARENT"
    binding=receiver.sql("""SELECT jsonb_build_object(
      'schema_version','LF_NATIVE_SANDBOX_PARENT_BINDING_V1',
      'parent_execution_id',:'parent','child_execution_id',:'eid',
      'parent_request_sha256',private.lf_canonical_sha256_v1(:'parent_steps'::jsonb),
      'child_request_sha256',private.lf_canonical_sha256_v1(:'child_steps'::jsonb),
      'head_sha',:'head','event_sha',:'event_sha','run_id',:'run_id');""",
      eid,"",parent=parent,parent_steps=compact(parent_steps),child_steps=compact(steps),run_id=receiver.run)
    parent_init=admit_operation(receiver,parent,op+"_PARENT",parent_steps,continuation_template,binding,config["scope"],mandate,program=program)
    parent_init.update(direct_mandate=mandate,prior_recovery=prior,mandate_role="parent",local_parent_execution_id=parent)
    ensure_active_parent(receiver,parent,binding,parent_steps[0]["step_id"],parent_init["admission"])
    init=admit_operation(receiver,eid,op,steps,continuation_template,binding,config["scope"],mandate,program=program)
    init.update(direct_mandate=mandate,prior_recovery=prior,mandate_role="child",local_parent_execution_id=parent)
    require(init["offer"]["state"]=="OPEN","NATIVE_CHILD_OPEN_FAILED")
    pre=receiver.sql("""SELECT jsonb_build_object('offer',private.lf_native_sandbox_offer_v1(:'eid'),
      'binding',public.lf_native_sandbox_bind_child_terminal_v1(:'eid',:'child'));""",parent,"",child=eid)
    require(pre["offer"]["code"]=="NATIVE_PARENT_CHILD_TERMINAL_REQUIRED"
            and pre["binding"]["state"]=="BLOCKED","NATIVE_PARENT_EARLY_DISPATCH_NOT_REFUSED")
    print("NATIVE_PARENT_EARLY_GATE="+compact(pre),flush=True)
    # Check that a missing manifest pin cannot be mistaken for an unlinked
    # standalone execution; changes are rolled back in the disposable DB.
    drift=receiver.sql("""BEGIN;
      UPDATE public.lf_operation_execution SET manifest=manifest-'native_parent_binding' WHERE execution_id=:'eid';
      SELECT private.lf_native_sandbox_offer_v1(:'eid');
      ROLLBACK;""",parent,"")
    require(drift.get("code")=="NATIVE_PARENT_BINDING_INVALID","NATIVE_PARENT_DRIFT_NOT_REFUSED")
    child=consume_operation(receiver,native_dispatch,consumer,owner,eid,steps,init,receipt_path,
                            before_dispatch=claim_hook)
    parent_offer=None
    parent_started=False
    result=None
    try:
        wrong=receiver.sql("SELECT public.lf_native_sandbox_bind_child_terminal_v1(:'eid',:'eid');",parent,"")
        require(wrong.get("state")=="BLOCKED","NATIVE_FOREIGN_CHILD_NOT_REFUSED")
        bound=receiver.sql("SELECT public.lf_native_sandbox_bind_child_terminal_v1(:'eid',:'child');",parent,"",child=eid)
        parent_offer=parent_activation_readback(bound,binding,child)
        replay=receiver.sql("SELECT public.lf_native_sandbox_bind_child_terminal_v1(:'eid',:'child');",parent,"",child=eid)
        require(replay.get("state")=="REPLAY_BOUND" and replay.get("proof_sha256")==bound.get("proof_sha256")
                and replay.get("offer")==parent_offer,"NATIVE_PARENT_BINDING_REPLAY_MISMATCH")
        print("NATIVE_PARENT_CONTINUATION_BOUND="+compact(bound),flush=True)
        parent_init["offer"]=parent_offer
        parent_started=True
        result=consume_operation(receiver,native_dispatch,consumer,owner,parent,parent_steps,parent_init,receipt_path,prior_child=child)
        result["child_receipt"]=child
        result["parent_binding_readback"]=bound
        result["exit_gate"].update({"scope":"PINNED_SANDBOX_MANDATE_ONLY",
            "parent_completion_attested":True,"terminal_response_allowed":False,
            "mandate_contracts_consumed":child["exit_gate"]["contracts_consumed"]+result["exit_gate"]["contracts_consumed"],
            "next_action":"RETURN_VERIFIED_SANDBOX_MANDATE_RECEIPT"})
        receipt_path.write_text(compact(result)+"\n")
        print("NATIVE_PG17_PARENT_TERMINAL="+compact(result["exit_gate"]),flush=True)
        publish_exit_continuation(receiver,result,receipt_path,local_mandate,program_box[0])
        return 0
    except Exception as exc:
        if str(exc)=="SUPERSEDED_BY_MERGE":
            raise
        # Do not replace the child's verified receipt with an apparent overall
        # completion if parent activation or execution fails.
        if result is not None and result.get("exit_gate",{}).get("parent_completion_attested") is True:
            # Local parent is verified; do not overwrite it with a false execution failure.
            raise
        if not parent_started or result is not None:
            c=failure_checkpoint(receiver,parent,result["history"] if result else [],parent_offer,str(exc))
            c["child_receipt"]=child
            receipt_path.write_text(compact(c)+"\n")
        raise



def _complete_claim_qualification(receiver,exc):
    # runpy loads this file independently in main() and receiver.__call__().
    # Match the controlled stop semantically, then bind it to the exact receipt;
    # never treat a generic RuntimeError with the same text as qualification.
    require(_is_claim_qualification_pending(exc),
            "NATIVE_CLAIM_QUALIFICATION_EXCEPTION_UNVERIFIED")
    require(os.environ.get("LF_NATIVE_CLAIM_QUALIFICATION")=="true",
            "NATIVE_CLAIM_QUALIFICATION_NOT_AUTHORIZED")
    path=Path(os.environ["TEST_DIR"])/"native-issue-dispatch-receipt.json"
    receipt=json.loads(path.read_text())
    require(receipt.get("state")=="NATIVE_OPERATION_NOT_COMPLETED"
            and receipt.get("claim_qualification")==exc.evidence
            and receipt.get("exit_gate",{}).get("state")=="NONTERMINAL_CLAIM_PUBLISHED"
            and receipt["exit_gate"].get("qualification_only") is True
            and receipt["exit_gate"].get("terminal_response_allowed") is False
            and receipt["exit_gate"].get("durable_resume_attested") is False,
            "NATIVE_CLAIM_QUALIFICATION_RECEIPT_UNVERIFIED")
    print("LF_NATIVE_CLAIM_QUALIFICATION_PASS="+compact(receipt["exit_gate"]),flush=True)
    return 0


def run(receiver,native_dispatch):
    try:
        return _run(receiver,native_dispatch)
    except NativeClaimQualificationPending as exc:
        return _complete_claim_qualification(receiver,exc)
    except RuntimeError as exc:
        if _is_claim_qualification_pending(exc):
            return _complete_claim_qualification(receiver,exc)
        if str(exc)!="SUPERSEDED_BY_MERGE":
            raise
        # Recheck merge evidence before classifying the CI carrier as neutral.
        proof=merged_disposition(receiver)
        require(proof is not None,"NATIVE_MERGE_PROOF_LOST")
        closed=reconcile_merged_dispatches(receiver,proof)
        require(closed.get("effect_authority") is False and isinstance(closed.get("closed"),list)
                and all(x.get("status")=="SUPERSEDED" for x in closed["closed"]),
                "NATIVE_MERGE_DISPATCH_READBACK_INVALID")
        # A separate read confirms the run-scoped dispatches are now terminal.
        remaining=receiver.sql("""SELECT jsonb_build_object('open_dispatches',count(*))
          FROM private.lf_harness_dispatch_v1 d JOIN public.lf_operation_execution e USING(execution_id)
          WHERE e.manifest->>'native_sandbox'='true' AND e.manifest->>'cost_mode'='ZERO_COST_ONLY'
            AND e.manifest->>'candidate_head_sha'=:'head' AND e.manifest->>'event_sha'=:'event_sha'
            AND e.manifest->>'run_id'=:'run_id' AND d.status IN ('QUEUED','CLAIMED');""","","",run_id=receiver.run)
        require(remaining.get("open_dispatches")==0,"NATIVE_MERGE_DISPATCHES_REMAIN_OPEN")
        proof.update({"dispatches_superseded":closed["closed"],"open_dispatches":0,
                      "production_write":False,"paid_model_api_calls":0,
                      "next_action":"RECOVER_CANONICAL_PARENT_CONTRACT"})
        path=Path(os.environ["TEST_DIR"])/"native-issue-dispatch-receipt.json"
        path.write_text(compact(proof)+"\n")
        print("NATIVE_PG17_SUPERSEDED_BY_MERGE="+compact(proof),flush=True)
        return 0
