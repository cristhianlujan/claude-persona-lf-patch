"""PASE runtime binding to the authenticated, no-effect native carrier.

The ordinary check keeps the original failed HEAD red. Only a separate,
disposable candidate may be repaired. No GitHub write token, external DB,
model API or automatic publication is used.
"""
import contextlib
import hashlib
import json
import os
import re
import runpy
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT=Path(__file__).resolve().parents[3]
RUNTIME=ROOT/"sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17"
m=runpy.run_path(str(RUNTIME/"runner.py"))
require=m["require"]

def digest(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()

class MigrationAdapter:
    """Competent deterministic repair for a uniquely proved read-only SQL
    alias mismatch. Unsupported incidents keep the real causal observation;
    no synthetic root, general SQL rewrite or effect authority.
    """
    def __init__(self,receiver,container,path,failed,sql_runner,output,root=ROOT):
        self.receiver,self.container,self.path=receiver,container,path
        self.failed,self.sql_runner,self.output=failed,sql_runner,output
        self.logical=path.relative_to(root).as_posix()
        self.original=path.read_text(encoding="utf-8")
        self.observer=None
        self.investigator=None
        self.alias_probes={}
        self.candidate=None
        self.applied=None
        self.recorded=None
        self.continued=False
        self.source_path=path

    def bind_observer(self,observer):
        self.observer=observer

    def verify_incident(self,inc,authority):
        observed=self.failure_observation(self.failed)
        verified=(self.failed.returncode!=0 or
                  (hasattr(self,"expected") and self.failed.stdout.strip()!=self.expected))
        verified=(verified and inc["artifact_sha256"]==digest(self.original)
                  and self.path.read_text(encoding="utf-8")==self.original
                  and inc["literal"]==observed["literal"]
                  and inc["evidence_ref"]=="pg17://terminal-process/"+digest(self.failed.stderr)
                  and inc["observations"]["source_path"]==self.logical
                  and authority["governed_source_operation"]=="ACTUALIZACION_DB_LF")
        return {"verified":verified,"terminal":True,"incident":inc,
                "head_sha":self.receiver.head,"production_write":False}

    def failure_observation(self,result):
        if result.returncode==0:
            return {"literal":"SQL result differs from validated expectation",
                    "details":[{"expected":self.expected,"actual":result.stdout.strip()}],"context":[]}
        return m["observed_process_failure"](result.stderr)

    def bind_investigator(self,investigator):
        self.investigator=investigator

    @property
    def investigation_limit(self):
        # Existing catalog ceiling plus the two source-derived alternatives.
        return 2+getattr(self.investigator,"investigation_limit",0)

    def alias_match(self,inc):
        match=re.fullmatch(r"(?i)\s*SELECT\s+([a-z_][a-z_0-9]*)\s+FROM\s+\(VALUES\s+\((-?[0-9]{1,9})\)\)\s+AS\s+([a-z_][a-z_0-9]*)\s*\(([a-z_][a-z_0-9]*)\)\s*;\s*",self.original)
        if (match and inc["artifact_sha256"]==digest(self.original)
            and match[1].lower()!=match[4].lower()
            and inc["literal"]=='column "'+match[1].lower()+'" does not exist'):
            return match
        return None

    def candidate_options(self,inc):
        match=self.alias_match(inc)
        if not match:
            return {}
        # Derive both alternatives from the actual source, not error-name
        # routing. Prefer preserving the declared producer over changing it.
        alternatives=[
            (self.original[:match.start(1)]+match[4]+self.original[match.end(1):],"DIRECT"),
            (self.original[:match.start(4)]+match[1]+self.original[match.end(4):],"DECLARED"),
        ]
        return {"sha256:"+digest(candidate):{"text":candidate,"evidence_class":kind,
                "expected":str(int(match[2]))} for candidate,kind in alternatives}

    def inspect(self,inc,key):
        options=self.candidate_options(inc)
        proofs=self.alias_probes.get(inc["artifact_sha256"],{})
        proof=next((p for p in proofs.values() if p["confirmed"]),None)
        if options and (proof is not None or len(proofs)<len(options)):
            verified=proof is not None
            return {"key":key,"state":"FAILED" if key=="incident" or verified else "UNKNOWN",
                    "dependencies":["source"] if key=="incident" else [],
                    "dependencies_complete":key=="incident" or verified,
                    "root_cause_verified":key!="incident" and verified,
                    "source_ref":self.logical,"evidence_ref":inc["evidence_ref"],
                    **({"falsifier_ref":proof["evidence_ref"]} if verified else {})}
        if self.observer is not None:
            return self.observer(inc,key)
        return {"key":key,"state":"UNKNOWN","dependencies":[],"dependencies_complete":False,
                "evidence_ref":inc["evidence_ref"],"root_cause_verified":False}

    def evidence_candidates(self,inc,graph):
        options=self.candidate_options(inc)
        proofs=self.alias_probes.get(inc["artifact_sha256"],{})
        probes=[{"probe_ref":ref,"basis_ref":inc["evidence_ref"],"node":"source",
                 "evidence_class":item["evidence_class"],"cost_rank":0,
                 "available":True,"material":True,"read_only":True}
                for ref,item in options.items() if ref not in proofs]
        if probes and not any(p["confirmed"] for p in proofs.values()):
            return probes
        return self.investigator.evidence_candidates(inc,graph) if self.investigator is not None else []

    def verify_option(self,inc,ref):
        options=self.candidate_options(inc)
        require(ref in options,"NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
        proofs=self.alias_probes.setdefault(inc["artifact_sha256"],{})
        if ref not in proofs:
            option=options[ref]
            observed=self.sql_runner(self.container,option["text"],check=False)
            evidence_ref="pg17://probe/"+digest(observed.stdout+observed.stderr)
            confirmed=observed.returncode==0 and observed.stdout.strip()==option["expected"]
            proofs[ref]={"confirmed":confirmed,"evidence_ref":evidence_ref}
        return proofs[ref]

    def experiment(self,inc,probe):
        ref=probe["probe_ref"]
        if ref in self.candidate_options(inc):
            proof=self.verify_option(inc,ref)
            return {"verified":True,"probe_ref":ref,"evidence_ref":proof["evidence_ref"],
                    "read_only":True,"production_write":False,"paid_model_api_calls":0}
        require(self.investigator is not None,"NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
        return self.investigator.experiment(inc,probe)

    def repair_candidates(self,inc,graph):
        options=self.candidate_options(inc)
        return [{"candidate_ref":ref,"basis_ref":inc["evidence_ref"],
                 "evidence_class":item["evidence_class"],"cost_rank":0,
                 "available":True,"read_only":True,"artifact_sha256":inc["artifact_sha256"],
                 "frontier":graph["minimum_frontier"]}
                for ref,item in options.items()]

    def qualify_repair_candidate(self,inc,graph,option,authority):
        ref=option["candidate_ref"]
        proof=self.verify_option(inc,ref)
        proposal=None
        if proof["confirmed"]:
            selected=self.candidate_options(inc)[ref]
            self.candidate=selected["text"]
            self.expected=selected["expected"]
            proposal=self.plan(inc,graph,authority)
        return {"verified":True,"candidate_ref":ref,"artifact_sha256":inc["artifact_sha256"],
                "read_only":True,"production_write":False,"paid_model_api_calls":0,
                "evidence_ref":proof["evidence_ref"],
                "outcome":"PASS" if proof["confirmed"] else "REJECTED","proposal":proposal}

    def plan(self,inc,graph,authority):
        require(self.candidate is not None,"NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
        return {"authority_verified":True,"mandate":inc["mandate"],
                "artifact_sha256":inc["artifact_sha256"],"production_write":False,
                "paid_model_api_calls":0,"frontier":graph["minimum_frontier"],
                "changed_paths":[self.logical],"delta_ref":"sha256:"+digest(self.candidate),
                "authority_ref":authority["revision"]}

    def apply(self,inc,plan,reservation):
        # Only a new artifact in RUNNER_TEMP; never mutate the checked-out HEAD.
        require(self.path.read_text(encoding="utf-8")==self.original
                and plan["delta_ref"]=="sha256:"+digest(self.candidate),
                "NATIVE_SOURCE_WORKTREE_MISMATCH")
        directory=Path(tempfile.mkdtemp(prefix="lf-recovery-",dir=self.output))
        self.applied=directory/Path(self.logical).name
        self.applied.write_text(self.candidate,encoding="utf-8")
        actual=self.applied.read_text(encoding="utf-8")
        return {"verified":actual==self.candidate,"artifact_sha256":digest(actual),
                "delta_ref":plan["delta_ref"],"changed_paths":plan["changed_paths"],
                "production_write":False,"paid_model_api_calls":0}

    def revalidate(self,inc,applied):
        actual=self.applied.read_text(encoding="utf-8")
        result=self.sql_runner(self.container,actual,check=False)
        require(digest(actual)==applied["artifact_sha256"],"NATIVE_SOURCE_WORKTREE_MISMATCH")
        ref="pg17://terminal/"+digest(result.stdout+result.stderr)
        validation={"terminal":True,"verified":True,"artifact_sha256":digest(actual),"evidence_ref":ref}
        if result.returncode==0 and result.stdout.strip()==self.expected:
            return {**validation,"outcome":"PASS"}
        # A failed candidate cannot be reported as successful or reused as
        # exact-HEAD evidence. Preserve the literal terminal observation.
        observation=self.failure_observation(result)
        self.path,self.original,self.failed=self.applied,actual,result
        self.candidate=None
        return {**validation,"outcome":"FAIL","incident":m["recovery_incident"](
            mandate=inc["mandate"],origin=inc["origin"],literal=observation["literal"],
            artifact_sha256=digest(actual),evidence_ref="pg17://terminal-process/"+digest(result.stderr),
            observations={"details":observation["details"],"context":observation["context"],"source_path":self.logical})}

    def record(self,record):
        self.recorded=record
        print("LF_RECOVERY_INCIDENT="+m["compact"](record),flush=True)

    def continue_current(self,inc,validation):
        # Return the same carrier's candidate receipt to PASE. The canonical
        # BUILD cursor is not consumed by a local SQL check or claimed complete.
        self.continued=True

def load_consumer():
    assets=ROOT/"sandbox/lf_contract_gate_test/transversal_assets"
    sys.path[:0]=[str(assets/"sandbox_construction"),str(assets/"capability_selector")]
    try:
        return runpy.run_path(str(assets/"sandbox_construction/native_evaluation_consumer.py"))
    finally:
        del sys.path[:2]

def open_carrier(receiver,config,consumer):
    """Use the exact owner event, registered policy and existing admission."""
    m["require_current"](receiver,"NATIVE_HEAD_CHANGED")
    require("program" not in config and "predecessors" not in config,
            "PASE_PROGRAM_SUCCESSOR_ADMISSION_ROUTE_REQUIRED")
    require(config.get("scope")=="PUBLIC_SOURCE_SANDBOX_NON_EFFECT"
            and "parent_steps" not in config and len(config.get("steps",[]))==1,
            "NATIVE_OPERATION_CONFIG_INVALID")
    steps=config["steps"]
    require(steps[0].get("kind")=="BUILD_CANDIDATE"
            and steps[0].get("governed_source_operation")=="ACTUALIZACION_DB_LF"
            and all(m["governed_migration_source"](p) for p in steps[0].get("allowed_paths",[])),
            "NATIVE_CANDIDATE_SCOPE_INVALID")
    mandate=m["direct_mandate_identity"](receiver,config)
    m["prepare_steps"](receiver,ROOT,steps)
    eid="EXEC-NATIVE-"+receiver.run
    policy=m["modular_policy_source"](receiver,eid,config["scope"])["policy_payload"]
    require(consumer["bounded_recovery_settings"](policy)["enabled"],"NATIVE_REPAIR_AUTHORITY_UNVERIFIED")
    prior=m["previous_recovery_receipt"](receiver,mandate)
    def template(policy):
        return consumer["_continuation"]("CONTINUE_CANONICAL_NEXT_CONTRACT",
            "Resolve the exact admitted migration source in disposable PG17.",
            "Candidate readback, no effect or publication authority.",
            policy=policy,authorized_events=m["native_continuation_events"](policy,parent_required=False))
    init=m["admit_operation"](receiver,eid,"OP_NATIVE_"+receiver.run,steps,template,{},config["scope"],mandate)
    init.update(direct_mandate=mandate,prior_recovery=prior,mandate_role="child",local_parent_execution_id=eid)
    m["bind_prior_recovery"](receiver,eid,mandate,prior)
    require(init["offer"]["state"]=="OPEN","NATIVE_OPEN_FAILED")
    return eid,init,steps[0]

class Factory:
    def __init__(self,receiver,eid,init,step,consumer,sql_runner,output,root=ROOT):
        self.receiver,self.eid,self.init,self.step=receiver,eid,init,step
        self.consumer,self.sql_runner,self.output,self.root=consumer,sql_runner,output,root
        self.adapter=None

    def __call__(self,container,path,result):
        logical=path.relative_to(self.root).as_posix()
        if logical not in self.step["allowed_paths"]:
            return None
        m["require_current"](self.receiver,"NATIVE_HEAD_CHANGED")
        require(m["recovery_source_path_allowed"](logical,self.step,self.receiver.branch),
                "NATIVE_CANDIDATE_SCOPE_INVALID")
        self.adapter=MigrationAdapter(self.receiver,container,path,result,self.sql_runner,self.output,self.root)
        return {"receiver":self.receiver,"execution_id":self.eid,"init":self.init,
                "consumer":self.consumer,"adapter":self.adapter}

    def receipt(self):
        proof=m["recovery_continuity_checkpoint"](self.receiver,self.eid,[],None,self.init)
        candidate=None
        if self.adapter is not None and self.adapter.applied is not None:
            actual=self.adapter.applied.read_text(encoding="utf-8")
            candidate={"source_path":self.adapter.logical,
                       "candidate_path":self.adapter.applied.relative_to(self.output).as_posix(),
                       "artifact_sha256":digest(actual),
                       "revalidation":(self.adapter.recorded or {}).get("revalidation"),
                       "effect_authority":False}
        return {"state":"PASE_RECOVERY_CANDIDATE_ONLY","execution_id":self.eid,"candidate":candidate,
                "head_sha":self.receiver.head,"run_id":self.receiver.run,
                "recovery_continuity":proof,"effect_authority":False,
                "production_write":False,"paid_model_api_calls":0}

@contextlib.contextmanager
def runtime():
    if os.environ.get("LF_PASE_RECOVERY_ENABLED")!="true":
        yield None
        return
    require(os.environ.get("SUPABASE_ENV")=="sandbox" and os.environ.get("LF_COST_MODE")=="ZERO_COST_ONLY"
            and os.environ.get("LF_NATIVE_OPERATIONAL_SANDBOX")=="true","NATIVE_SANDBOX_REQUIRED")
    from run_pg17 import psql
    receiver_class=runpy.run_path(str(ROOT/"scripts/lf_profile_native_resume.py"),
                                  run_name="pase_receiver")["GitHubIssueDispatchReceiver"]
    class Receiver(receiver_class):
        # Same authenticated receiver, same run-local SQL protocol. No issue
        # writes or remote DB credentials are required by the external port.
        def sql(self,query,eid,cursor,**extra):
            params={"eid":eid,"cursor":cursor,"head":self.head,"event_sha":self.event_sha,
                    "owner":self.owner,"pr_number":str(self.pr_number),"tracking_issue":str(self.issue),
                    "branch":self.branch}
            require(not set(params)&set(extra) and all(re.fullmatch(r"[a-z_][a-z0-9_]*",k) for k in extra),
                    "NATIVE_SQL_PARAMETER_INVALID")
            args=["docker","exec","-i","lf-native-"+self.run,"psql","-U","postgres","-d","postgres","-X","-Atq","-v","ON_ERROR_STOP=1"]
            for k,v in {**params,**extra}.items():
                args+=["-v",k+"="+v]
            result=subprocess.run(args,input=query,capture_output=True,text=True,check=True,timeout=30)
            return json.loads(result.stdout)
    receiver=Receiver.from_environment()
    require(receiver is not None,"NATIVE_SANDBOX_RECEIVER_REQUIRED")
    event=json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text(encoding="utf-8"))
    body=event["pull_request"]["body"]
    matches=re.findall(r"(?ms)^<!-- LF_NATIVE_OPERATION_CONFIG\n(.*?)\n-->\s*$",body)
    require(len(matches)==1 and body.count("<!-- LF_PASE_RECOVERY -->")==1
            and "<!-- LF_NATIVE_DISPATCH_SANDBOX_PROBE -->" not in body,
            "NATIVE_OPERATION_CONFIG_REQUIRED")
    config=json.loads(matches[0])
    name="lf-native-"+receiver.run
    receipt=Path(os.environ["LF_RECOVERY_RECEIPT"])
    receipt.parent.mkdir(parents=True,exist_ok=True)
    subprocess.run(["docker","run","-d","--network","none","--name",name,
                    "-e","POSTGRES_HOST_AUTH_METHOD=trust","-v",str(ROOT)+":/work:ro","-w","/work",
                    "postgres:17"],check=True,capture_output=True,timeout=60)
    try:
        for _ in range(60):
            ready=subprocess.run(["docker","exec",name,"pg_isready","-h","127.0.0.1","-U","postgres"],capture_output=True,timeout=10)
            if ready.returncode==0:
                break
            time.sleep(1)
        else:
            raise RuntimeError("NUCLEO_CI_PG17_NOT_READY")
        for part in ("schema","lifecycle","recorder","catalog","operational"):
            try:
                psql(name,(RUNTIME/(part+".sql")).read_text(encoding="utf-8"))
            except subprocess.CalledProcessError as exc:
                print("PG17 carrier setup failed in "+part+": "+(exc.stderr or "")[-4000:],flush=True)
                raise
        consumer=load_consumer()
        eid,init,step=open_carrier(receiver,config,consumer)
        factory=Factory(receiver,eid,init,step,consumer,psql,receipt.parent)
        try:
            yield factory
        finally:
            receipt.write_text(m["compact"](factory.receipt())+"\n",encoding="utf-8")
    finally:
        subprocess.run(["docker","rm","-f",name],capture_output=True,timeout=30)
