"""P3 live candidate adapter for the existing authenticated isolated carrier.

No provider credential is introduced. GitHub GET supplies CALLER_EVIDENCE;
PG17 runs the same G05 projector and package SQL as PASE. The existing
execution pin ledger and leased recorder preserve the observation and result.
This candidate is not an installation in the official Edge/production path.
"""
from datetime import datetime, timezone, timedelta
import json
from pathlib import Path
import re
import runpy
import sys
import time
from urllib.parse import urlencode

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]

def compact(v):
    return json.dumps(v,sort_keys=True,separators=(",",":"),ensure_ascii=False)

def require(ok,code):
    if not ok:
        raise RuntimeError(code)

def paged(receiver, endpoint, key):
    pages=receiver.gh(endpoint,"--paginate","--slurp")
    require(isinstance(pages,list) and bool(pages),"D06_CI_READBACK_UNAVAILABLE")
    rows=[row for page in pages for row in page[key]]
    require(all(page.get("total_count")==len(rows) for page in pages)
            and len({row["id"] for row in rows})==len(rows),"D06_CI_PAGINATION_INCOMPLETE")
    return rows

class ActionsObservation:
    """Expected identity originates in the authenticated PR and run lookup.
    Once found, the run/attempt cannot be silently replaced by a newer one.
    A missing or mismatched provider observation is represented as None.
    """
    def __init__(self, receiver, descriptor, event_base):
        self.receiver=receiver
        self.descriptor=descriptor
        self.base=event_base
        self.subject=None
        self.latest=None
        self.refs=[]
        self.fault=None
        self.root=f"repos/{receiver.repo}/actions"
        path=descriptor["workflow_ref"]
        require(re.fullmatch(r"\.github/workflows/[A-Za-z0-9_.-]+\.ya?ml",path) is not None
                and isinstance(descriptor["check_name"],str) and bool(descriptor["check_name"]),
                "D06_CI_DESCRIPTOR_INVALID")
        w=receiver.gh(f"{self.root}/workflows/{Path(path).name}")
        require(w.get("path")==path and type(w.get("id")) is int,"D06_CI_WORKFLOW_UNRESOLVED")
        self.workflow_id=w["id"]
    def matches(self,run):
        r=self.receiver
        return (run.get("head_sha")==r.head and run.get("head_branch")==r.branch
            and run.get("head_repository",{}).get("full_name")==r.repo
            and run.get("workflow_id")==self.workflow_id and run.get("event")=="pull_request"
            and (run.get("path") or "").split("@",1)[0]==self.descriptor["workflow_ref"]
            and any(p.get("number")==r.pr_number and p.get("head",{}).get("sha")==r.head
                and p.get("base",{}).get("sha")==self.base for p in run.get("pull_requests",[])))
    def expected(self):
        if self.subject is not None:
            return dict(self.subject)
        r=self.receiver
        q=urlencode({"event":"pull_request","head_sha":r.head,"per_page":100})
        partial={"repository":r.repo,"pr":r.pr_number,"head_sha":r.head,
                 "workflow_ref":self.descriptor["workflow_ref"],"check_name":self.descriptor["check_name"],
                 "run_id":None,"run_attempt":None}
        try:
            rows=paged(r,f"{self.root}/workflows/{self.workflow_id}/runs?{q}","workflow_runs")
            matches=[x for x in rows if self.matches(x)]
        except (RuntimeError,OSError,ValueError,KeyError,TypeError) as exc:
            self.fault=type(exc).__name__+":"+str(exc)[:240]
            return partial
        if len(matches)==1:
            x=matches[0]
            require(type(x.get("id")) is int and type(x.get("run_attempt")) is int,
                    "D06_CI_SUBJECT_INVALID")
            self.subject={**partial,"run_id":str(x["id"]),"run_attempt":x["run_attempt"]}
            return dict(self.subject)
        return partial
    def observe(self,subject):
        self.latest=None
        self.refs=[]
        if subject.get("run_id") is None:
            return None
        r=self.receiver
        run_path=f"{self.root}/runs/{subject['run_id']}/attempts/{subject['run_attempt']}"
        self.refs=["https://api.github.com/"+run_path]
        try:
            run=r.gh(run_path)
        except (RuntimeError,OSError,ValueError,KeyError,TypeError) as exc:
            self.fault=type(exc).__name__+":"+str(exc)[:240]
            return None
        if not self.matches(run) or str(run.get("id"))!=subject["run_id"] or run.get("run_attempt")!=subject["run_attempt"]:
            return None
        try:
            jobs=paged(r,run_path+"/jobs?per_page=100","jobs")
        except (RuntimeError,OSError,ValueError,KeyError,TypeError) as exc:
            self.fault=type(exc).__name__+":"+str(exc)[:240]
            return None
        matches=[x for x in jobs if x.get("name")==subject["check_name"]]
        if len(matches)!=1:
            return None
        job=matches[0]
        if str(job.get("run_id"))!=subject["run_id"] or job.get("head_sha")!=r.head:
            return None
        self.refs.append("https://api.github.com/"+self.root+"/jobs/"+str(job["id"]))
        status=job.get("status")
        if not isinstance(status,str):
            return None
        # No reconstruction of validation_report from a job conclusion. Until
        # an exact original report is available through the declared artifact
        # route, a terminal failure is UNDETERMINED, not PASE_REJECTED.
        self.fault=None
        self.latest={**subject,"evidence_schema_version":"ci-run-observation/v1",
                     "status":status,"conclusion":job.get("conclusion") if status=="completed" else None,
                     "created_at":run.get("created_at"),"observed_at":datetime.now(timezone.utc).isoformat(),
                     "validation_report":None}
        return self.latest

def record_pin(receiver,eid,revision,payload):
    """Existing append-only ARTIFACT ledger in the authorized native sandbox.
    Require current admission, revision, run and exact head before recording.
    The caller independently reads back the persisted canonical digest.
    """
    key="native-d06-ci:"+payload["receipt"]["receipt_sha256"]
    args={"key":key,"payload":compact(payload),"revision":revision,"run_id":receiver.run}
    rb=receiver.sql("""WITH ins AS (
      INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
      SELECT e.execution_id,'ARTIFACT',:'key',private.lf_canonical_sha256_v1(:'payload'::jsonb),
       :'payload'::jsonb,p.stage
      FROM public.lf_operation_execution e JOIN private.lf_execution_pins_v1 p
        ON p.execution_id=e.execution_id AND p.pin_kind='OPERATION_REVISION'
      WHERE e.execution_id=:'eid' AND e.status='IN_PROGRESS'
       AND e.manifest->>'native_sandbox'='true' AND e.manifest->>'cost_mode'='ZERO_COST_ONLY'
       AND e.manifest->>'candidate_head_sha'=:'head' AND e.manifest->>'run_id'=:'run_id'
       AND p.pin_sha256=:'revision' AND p.pin_sha256=public.lf_operation_revision_sha256_v1(e.operation_code)
       AND NOT EXISTS(SELECT 1 FROM private.lf_execution_pins_v1 x WHERE x.execution_id=e.execution_id AND x.pin_key=:'key')
      RETURNING pin_sha256,pin_payload)
      SELECT coalesce((SELECT jsonb_build_object('sha256',pin_sha256,'payload',pin_payload) FROM ins),'{}'::jsonb);""",
      eid,"",**args)
    require(rb.get("payload")==payload and re.fullmatch(r"[a-f0-9]{64}",rb.get("sha256","")),
            "D06_CI_RECEIPT_NOT_RECORDED")
    read=receiver.sql("""SELECT coalesce((SELECT jsonb_build_object('sha256',pin_sha256,'payload',pin_payload)
      FROM private.lf_execution_pins_v1 WHERE execution_id=:'eid' AND pin_key=:'key'
      AND pin_sha256=private.lf_canonical_sha256_v1(pin_payload)),'{}'::jsonb);""",eid,"",key=key)
    require(read==rb,"D06_CI_RECEIPT_READBACK_MISMATCH")
    return {"key":key,"sha256":rb["sha256"],"receipt_sha256":payload["receipt"]["receipt_sha256"],
            "package_digest":payload["receipt"]["package_digest"],"decision":payload["receipt"]["decision"],
            "effect_authority":False}

def read_bootstrap_catalog(container,psql,proofs,lookup):
    """Read the existing replay database, never the dispatcher's credentials."""
    class Reader:
        def sql(self,query,eid,step,**params):
            require(not eid and not step and set(params)<= {"diagnostics"},
                    "NATIVE_SQL_PARAMETER_INVALID")
            if params:
                # Pass only hex to the psql script, including for unusual family names.
                encoded=params["diagnostics"].encode("utf-8").hex()
                query=query.replace(":'diagnostics'",f"convert_from(decode('{encoded}','hex'),'UTF8')")
            return json.loads(psql(container,query).stdout)
    codes=sorted({proof["error_code"] for proof in proofs.values() if proof["error_code"]})
    return {code:lookup(Reader(),code) for code in codes}


def consume_live_ci(receiver,eid,init,wait_policy,*,bootstrap_lookup=None):
    descriptor=json.loads((HERE/"d06_p3_contract_candidate_v1.json").read_text())["live_ci"]
    event=json.loads(Path(__import__("os").environ["GITHUB_EVENT_PATH"]).read_text())
    base=event["pull_request"]["base"]["sha"]
    revision=init["modular_configuration"]["operation_revision_sha256"]
    context=receiver.sql("""SELECT jsonb_build_object('operation_code',e.operation_code,
      'operation_revision_sha256',p.pin_sha256,'lifecycle_stage',p.stage,
      'event_contract_ref',c.contract_path,'event_contract_sha256',c.contract_sha,
      'effect_scope','NO_EFFECT','domain','PLATAFORMA')
      FROM public.lf_operation_execution e JOIN private.lf_execution_pins_v1 p
       ON p.execution_id=e.execution_id AND p.pin_kind='OPERATION_REVISION'
      JOIN public.lf_operation_contracts c ON c.operation_code=e.operation_code AND c.status='ACTIVE_ENFORCEMENT'
      WHERE e.execution_id=:'eid' AND e.status='IN_PROGRESS' AND p.pin_sha256=:'revision'
       AND e.manifest->>'native_sandbox'='true' AND e.manifest->>'candidate_head_sha'=:'head';""",eid,"",revision=revision)
    require(context.get("operation_revision_sha256")==revision and context.get("effect_scope")=="NO_EFFECT",
            "D06_CI_CONTEXT_UNVERIFIED")
    adapter=ActionsObservation(receiver,descriptor,base)
    source=(HERE/"d06_package_enforcement_v1.sql").read_text()
    poll=runpy.run_path(str(HERE/"d06_package_enforcement.py"))["poll_current"]
    refs=[]
    def live(name,psql,*,catalog_db=None):
        # Real replay without fixture publications. The same source executes
        # here and in the ordinary PASE tests; all effects remain isolated.
        if psql(name,"SELECT to_regprocedure('private.lf_d06_package_enforcement_v1(jsonb,jsonb,jsonb,timestamptz,timestamptz)') IS NULL;").stdout.strip()=="t":
            psql(name,source)
        deadline=min(wait_policy["wait_limit"] or float("inf"),
                     time.monotonic()+wait_policy["window"]*wait_policy["windows"])
        until=(datetime.now(timezone.utc)+timedelta(seconds=max(0,deadline-time.monotonic()))).isoformat()
        def literal(x):
            return "'"+compact(x).replace("'","''")+"'::jsonb"
        def consume(observation,subject):
            sql=("SELECT jsonb_build_object('receipt',r,'verified',r->>'receipt_sha256'="
                 "encode(sha256(convert_to((r-'receipt_sha256')::text,'UTF8')),'hex')) FROM "
                 "(SELECT private.lf_d06_package_enforcement_v1("+literal(context)+","+literal(observation)+","+
                 literal(subject)+",clock_timestamp(),'"+until+"'::timestamptz) r) q;")
            got=json.loads(psql(name,sql).stdout)
            require(got.get("verified") is True,"D06_CI_CANONICAL_RECEIPT_MISMATCH")
            return got["receipt"]
        def record(receipt):
            require(receiver.head_current(),"NATIVE_HEAD_CHANGED")
            require(receipt.get("schema_version")=="LF_D06_PACKAGE_ENFORCEMENT_CANDIDATE_V1",
                    "D06_CI_RECEIPT_NOT_RECORDABLE")
            payload={"execution_id":eid,"head_sha":receiver.head,"provider_observation":adapter.latest,
                     "source_refs":adapter.refs,"source_fault":adapter.fault,"receipt":receipt,"effect_authority":False}
            refs.append(record_pin(receiver,eid,revision,payload))
            print("D06_LIVE_CI_READBACK="+compact({"receipt":receipt,"recorder":refs[-1],
                                                  "source_refs":adapter.refs}),flush=True)
        knowledge={}
        if bootstrap_lookup is not None:
            require(bool(catalog_db),"DEPENDENCIES_D07_EKB_LOOKUP_FAILED")
            def catalog(container,query):
                return psql(container,query,database=catalog_db)
            knowledge=read_bootstrap_catalog(name,catalog,receiver._bootstrap_refs,bootstrap_lookup)
        result=poll(observe=adapter.observe,consume=consume,record=record,
                    expected_subject=adapter.expected,legacy=lambda r:r,deadline=deadline,interval=5)
        return {"receipt":result,"records":refs,**({"bootstrap_ekb":knowledge} if knowledge else {})}
    live.needs_catalog=bootstrap_lookup is not None
    sys.path.insert(0,str(HERE.parent/"nucleo_ci"))
    try:
        replayer=runpy.run_path(str(HERE.parent/"nucleo_ci/run_pg17.py"),run_name="d06_live_nucleo")
        result=replayer["main"](argv=["--base",base,"--head",receiver.head],live_ci=live)
    finally:
        sys.path.pop(0)
    require(isinstance(result,dict) and bool(result["records"]),"D06_CI_LIVE_RECEIPT_REQUIRED")
    return result
