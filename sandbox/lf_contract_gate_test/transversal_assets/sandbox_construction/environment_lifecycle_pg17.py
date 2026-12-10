#!/usr/bin/env python3
"""F2 isolated environment lifecycle. Trusted CI test adapter, NOT a runtime carrier.
No arbitrary SQL/shell, host mounts, credentials, network or production connections.
"""
import hashlib
import json
import re
import subprocess
import time
import uuid
from pathlib import Path
import sys

def digest(obj):
    return hashlib.sha256(json.dumps(obj,sort_keys=True,separators=(",",":"),ensure_ascii=False).encode()).hexdigest()

def call(args, data=None, check=True, timeout=30):
    return subprocess.run(args,input=data,text=True,capture_output=True,check=check,timeout=timeout)

class Environment:
    def __init__(self,image):
        if not re.fullmatch(r"postgres@sha256:[0-9a-f]{64}",image):
            raise ValueError("EXACT_IMAGE_REQUIRED")
        self.image=image
        self.name="lf-sandbox-"+uuid.uuid4().hex
        self.closed=False
    def create(self):
        call(["docker","run","-d","--name",self.name,"--network","none",
              "--memory","384m","--cpus","1","--pids-limit","128",
              "--security-opt","no-new-privileges","--tmpfs","/var/lib/postgresql/data:rw,nosuid,nodev,size=160m",
              "-e","POSTGRES_HOST_AUTH_METHOD=trust",self.image])
        for _ in range(60):
            if call(["docker","exec",self.name,"pg_isready","-h","127.0.0.1","-U","postgres"],check=False,timeout=5).returncode==0: break
            time.sleep(0.5)
        else: raise RuntimeError("ENVIRONMENT_NOT_READY")
        c=json.loads(call(["docker","inspect",self.name]).stdout)[0]
        h=c["HostConfig"]
        assert h["NetworkMode"]=="none" and not h["Privileged"] and not h.get("Binds")
        assert not h.get("PortBindings") and not h.get("PidMode") and not h.get("IpcMode","").startswith("host")
        assert all(m["Type"]!="bind" for m in c["Mounts"])
        assert "no-new-privileges" in h["SecurityOpt"] and h["Memory"]==384*1024*1024 and h["PidsLimit"]==128
        self._sql("CREATE TABLE workspace (item_id text PRIMARY KEY, material jsonb NOT NULL);")
        return {"network":"none","host_mounts":False,"privileged":False,"image":self.image,"container_id":c["Id"],"memory_bytes":h["Memory"],"pids_limit":h["PidsLimit"]}
    def _sql(self,sql):
        if self.closed: raise RuntimeError("ENVIRONMENT_RELEASED")
        return call(["docker","exec","-i",self.name,"psql","-h","127.0.0.1","-U","postgres","-d","postgres","-X","-Atq","-v","ON_ERROR_STOP=1"],sql).stdout.strip()
    def inspect(self):
        rows=json.loads(self._sql("SELECT coalesce(jsonb_agg(jsonb_build_object('id',item_id,'material',material) ORDER BY item_id),'[]'::jsonb) FROM workspace;"))
        return {"rows":rows,"sha256":digest(rows)}
    @staticmethod
    def _validate(rows):
        if not isinstance(rows,list) or len(rows)>20: raise ValueError("BOUNDED_DATASET_REQUIRED")
        ids=set()
        for row in rows:
            if not isinstance(row,dict) or set(row)!={"id","material"} or not isinstance(row["id"],str) or not re.fullmatch(r"[A-Za-z0-9_-]{1,80}",row["id"]) or row["id"] in ids:
                raise ValueError("INVALID_DATASET_ROW")
            ids.add(row["id"])
        raw=json.dumps(rows,ensure_ascii=True,separators=(",",":"))
        if len(raw.encode())>65536: raise ValueError("DATASET_LIMIT")
        return raw
    def replace(self,rows,expected):
        raw=self._validate(rows)
        base=self.inspect()
        if base["sha256"]!=expected: raise ValueError("STALE_ENVIRONMENT_STATE")
        # Fixed SQL; hex transport is data only. Recheck the exact observed base
        # under a table lock before mutation, to deny concurrent stale updates.
        literal=raw.encode().hex()
        prior=json.dumps(base["rows"],ensure_ascii=True,separators=(",",":")).encode().hex()
        statement=("BEGIN; LOCK TABLE workspace IN ACCESS EXCLUSIVE MODE; "
            "DO $guard$ BEGIN IF (SELECT coalesce(jsonb_agg(jsonb_build_object('id',item_id,'material',material) ORDER BY item_id),'[]'::jsonb) FROM workspace) "
            "IS DISTINCT FROM convert_from(decode('"+prior+"','hex'),'UTF8')::jsonb "
            "THEN RAISE EXCEPTION 'STALE_ENVIRONMENT_STATE'; END IF; END $guard$; "
            "DELETE FROM workspace; INSERT INTO workspace SELECT r.id,r.material FROM jsonb_to_recordset(convert_from(decode('"+literal+"','hex'),'UTF8')::jsonb) r(id text,material jsonb); COMMIT;")
        try: self._sql(statement)
        except subprocess.CalledProcessError as exc:
            if "STALE_ENVIRONMENT_STATE" in (exc.stderr or ""):
                raise ValueError("STALE_ENVIRONMENT_STATE") from exc
            raise
        return self.inspect()

    def update(self,delta,expected):
        # Only typed dataset changes; preserve a checkpoint of the exact base.
        if not isinstance(delta,dict) or set(delta)!={"upserts","remove_ids"}:
            raise ValueError("INVALID_TYPED_DELTA")
        self._validate(delta["upserts"])
        removals=delta["remove_ids"]
        if (not isinstance(removals,list) or len(removals)>20
            or any(not isinstance(x,str) or not re.fullmatch(r"[A-Za-z0-9_-]{1,80}",x) for x in removals)
            or len(set(removals))!=len(removals)):
            raise ValueError("INVALID_TYPED_DELTA")
        base=self.checkpoint()
        if base["sha256"]!=expected:
            raise ValueError("STALE_ENVIRONMENT_STATE")
        rows={r["id"]:r for r in base["rows"]}
        upserts={r["id"]:r for r in delta["upserts"]}
        if set(removals)&set(upserts) or any(x not in rows for x in removals):
            raise ValueError("DELTA_CONFLICT_OR_UNKNOWN_ROW")
        for key in removals: del rows[key]
        rows.update(upserts)
        candidate=[rows[key] for key in sorted(rows)]
        self._validate(candidate)
        if digest(candidate)==expected:
            raise ValueError("NO_MATERIAL_CHANGE")
        result=self.replace(candidate,expected)
        return {"state":"UPDATED_ISOLATED","base_checkpoint":base,
                "state_sha256":result["sha256"],"rows":result["rows"],
                "publication_authorized":False}
    def close(self,expected):
        # Do not release the environment when the intended export is stale.
        result=self.export(expected)
        self.release()
        return {"state":"CLOSED_ISOLATED","environment_ref":self.name,
                "artifact":result["artifact"],"artifact_sha256":result["sha256"],
                "verified_absent":self.closed,"quality_verified":False,
                "publication_authorized":False,"effect_authority":False}
    def checkpoint(self):
        current=self.inspect()
        return {"environment_ref":self.name,"rows":current["rows"],"sha256":current["sha256"]}
    def restore(self,snapshot,expected):
        if snapshot.get("environment_ref")!=self.name or digest(snapshot.get("rows"))!=snapshot.get("sha256"):
            raise ValueError("SNAPSHOT_SCOPE_OR_DIGEST_DENIED")
        return self.replace(snapshot["rows"],expected)
    def export(self,expected):
        current=self.inspect()
        if current["sha256"]!=expected: raise ValueError("EXPORT_STATE_DRIFT")
        return {"artifact":current["rows"],"sha256":current["sha256"],"publication_authorized":False}
    def release(self):
        call(["docker","rm","-f","-v",self.name],check=False)
        # Verify absence through a successful daemon query, not any inspect error.
        names=call(["docker","ps","-a","--filter","name=^/"+self.name+"$","--format","{{.Names}}"]).stdout.splitlines()
        assert self.name not in names
        self.closed=True

def checkpoint_envelope(environment,snapshot,source_sha,fixture_scope):
    return {"schema_version":"LF_SANDBOX_DURABLE_CHECKPOINT_FIXTURE_V1",
            "scope":"DISPOSABLE_PG17_CI_ONLY","fixture_scope":fixture_scope,
            "source_sha":source_sha,"image":environment.image,
            "source_environment_ref":snapshot["environment_ref"],
            "rows":snapshot["rows"],"state_sha256":snapshot["sha256"]}

def read_checkpoint(path,expected_sha,expected_scope,expected_source,expected_image):
    raw=Path(path).read_bytes()
    if len(raw)>100000 or hashlib.sha256(raw).hexdigest()!=expected_sha:
        raise ValueError("CHECKPOINT_ARTIFACT_DIGEST_DENIED")
    envelope=json.loads(raw)
    if (set(envelope)!={"schema_version","scope","fixture_scope","source_sha","image","source_environment_ref","rows","state_sha256"}
        or envelope["schema_version"]!="LF_SANDBOX_DURABLE_CHECKPOINT_FIXTURE_V1"
        or envelope["scope"]!="DISPOSABLE_PG17_CI_ONLY"
        or envelope["fixture_scope"]!=expected_scope or envelope["source_sha"]!=expected_source
        or envelope["image"]!=expected_image
        or not re.fullmatch(r"lf-sandbox-[0-9a-f]{32}",envelope["source_environment_ref"])):
        raise ValueError("CHECKPOINT_LINEAGE_DENIED")
    Environment._validate(envelope["rows"])
    if digest(envelope["rows"])!=envelope["state_sha256"]:
        raise ValueError("CHECKPOINT_STATE_DIGEST_DENIED")
    return envelope

def recover_job(image,report,checkpoint_path,expected_sha,expected_scope):
    source=call(["git","rev-parse","HEAD"]).stdout.strip()
    cases=[]
    def record(name): cases.append({"case":name,"status":"PASS"})
    def deny(name,fn,expected):
        try: fn()
        except ValueError as e: assert str(e)==expected,(name,str(e))
        else: raise AssertionError(name)
        record(name)
    envelope=read_checkpoint(checkpoint_path,expected_sha,expected_scope,source,image)
    record("PERSISTED_ARTIFACT_EXACT_DIGEST_AND_LINEAGE")
    deny("ARTIFACT_DIGEST_MISMATCH_DENIED",lambda:read_checkpoint(checkpoint_path,"0"*64,expected_scope,source,image),"CHECKPOINT_ARTIFACT_DIGEST_DENIED")
    deny("CROSS_EXECUTION_CHECKPOINT_DENIED",lambda:read_checkpoint(checkpoint_path,expected_sha,expected_scope+"-other",source,image),"CHECKPOINT_LINEAGE_DENIED")
    deny("SOURCE_REVISION_DRIFT_DENIED",lambda:read_checkpoint(checkpoint_path,expected_sha,expected_scope,"0"*40,image),"CHECKPOINT_LINEAGE_DENIED")
    a=Environment(image)
    try:
        iso=a.create()
        assert a.name!=envelope["source_environment_ref"]
        empty=a.inspect()
        assert empty["rows"]==[]
        # Successor is an isolated test fixture allocated by this exact CI job.
        # In production, a canonical authenticated successor receipt is required;
        # an artifact or matching digest does not establish that authority.
        state=a.replace(envelope["rows"],empty["sha256"])
        assert state["sha256"]==envelope["state_sha256"]
        record("RESTORE_IN_NEW_CONTAINER_AND_PROCESS")
        exported=a.export(state["sha256"])
        assert exported["sha256"]==envelope["state_sha256"]
        record("RECOVERED_EXPORT_READBACK")
    finally: a.release()
    record("SUCCESSOR_RELEASE_VERIFIED")
    result={"scope":"DISPOSABLE_PG17_CI_ONLY","source_sha":source,"fixture_scope":expected_scope,
            "checkpoint_sha256":expected_sha,"predecessor_environment":envelope["source_environment_ref"],
            "successor_environment":a.name,"observed_isolation":iso,"cases":cases,
            "live_writes":0,"runtime_carrier_authorized":False,"successor_authority":"CI_FIXTURE_ONLY"}
    Path(report).write_text(json.dumps(result,indent=2)+"\n")
    print(json.dumps(result))

def main():
    if len(sys.argv)>1 and sys.argv[1]=="recover":
        recover_job(*sys.argv[2:])
        return
    image,report,checkpoint_path,fixture_scope=sys.argv[1:]
    a,b=Environment(image),Environment(image)
    cases=[]
    def record(name): cases.append({"case":name,"status":"PASS"})
    def denied(name,fn,expected):
        try: fn()
        except ValueError as e: assert str(e)==expected,(name,str(e))
        else: raise AssertionError(name)
        record(name)
    try:
        iso=a.create(); b.create();record("CREATE_ISOLATED_NO_NETWORK_OR_HOST_MOUNT")
        initial=a.inspect()["sha256"]
        loaded=a.replace([{"id":"candidate","material":{"kind":"CAPABILITY","version":"0.1.0"}}],initial)
        assert b.inspect()["rows"]==[];record("LOAD_AND_ENVIRONMENT_ISOLATION")
        snap=a.checkpoint();assert snap["sha256"]==loaded["sha256"];record("CHECKPOINT_EXACT_BYTES")
        source=call(["git","rev-parse","HEAD"]).stdout.strip()
        envelope=checkpoint_envelope(a,snap,source,fixture_scope)
        raw=json.dumps(envelope,sort_keys=True,separators=(",",":"),ensure_ascii=False).encode()
        Path(checkpoint_path).write_bytes(raw)
        checkpoint_sha=hashlib.sha256(raw).hexdigest()
        assert read_checkpoint(checkpoint_path,checkpoint_sha,fixture_scope,source,image)==envelope
        record("DURABLE_CHECKPOINT_SERIALIZED")
        updated=a.update({"upserts":[{"id":"candidate","material":{"kind":"CAPABILITY","version":"0.2.0"}},{"id":"new","material":{"kind":"OTHER_SOLUTION"}}],"remove_ids":[]},loaded["sha256"])
        assert updated["state_sha256"]!=snap["sha256"] and updated["base_checkpoint"]==snap
        assert not updated["publication_authorized"];record("UPDATE_NEW_KIND_NO_ADAPTER_CHANGE")
        updated={"sha256":updated["state_sha256"],"rows":updated["rows"]}
        denied("TYPED_DELTA_CONFLICT_DENIED",lambda:a.update({"upserts":[{"id":"new","material":0}],"remove_ids":["new"]},updated["sha256"]),"DELTA_CONFLICT_OR_UNKNOWN_ROW")
        denied("UNKNOWN_REMOVAL_DENIED",lambda:a.update({"upserts":[],"remove_ids":["absent"]},updated["sha256"]),"DELTA_CONFLICT_OR_UNKNOWN_ROW")
        denied("NOOP_UPDATE_DENIED",lambda:a.update({"upserts":[],"remove_ids":[]},updated["sha256"]),"NO_MATERIAL_CHANGE")
        assert a.inspect()==updated;record("REJECTED_DELTA_PRESERVES_STATE")
        reduced=a.update({"upserts":[],"remove_ids":["new"]},updated["sha256"])
        assert [x["id"] for x in reduced["rows"]]==["candidate"];record("TYPED_REMOVE_ISOLATED_ROW")
        restored_update=a.restore(reduced["base_checkpoint"],reduced["state_sha256"])
        assert restored_update==updated;record("REVERT_TYPED_DELTA_EXACT_BASE")
        denied("STALE_UPDATE_DENIED",lambda:a.replace([],initial),"STALE_ENVIRONMENT_STATE")
        denied("CROSS_ENVIRONMENT_RESTORE_DENIED",lambda:b.restore(snap,b.inspect()["sha256"]),"SNAPSHOT_SCOPE_OR_DIGEST_DENIED")
        denied("TAMPERED_SNAPSHOT_DENIED",lambda:a.restore({**snap,"rows":[]},updated["sha256"]),"SNAPSHOT_SCOPE_OR_DIGEST_DENIED")
        restored=a.restore(snap,updated["sha256"]);assert restored["sha256"]==snap["sha256"];record("RESTORE_EXACT_STATE")
        exported=a.export(restored["sha256"]);assert digest(exported["artifact"])==exported["sha256"] and not exported["publication_authorized"];record("EXPORT_VERIFIED_UNPUBLISHED")
        denied("INVALID_DATASET_DENIED",lambda:a.replace([{"id":"../escape","material":1}],restored["sha256"]),"INVALID_DATASET_ROW")
        denied("STALE_CLOSE_PRESERVES_ENVIRONMENT",lambda:a.close(updated["sha256"]),"EXPORT_STATE_DRIFT")
        assert a.inspect()==restored
        terminal=a.close(restored["sha256"])
        assert terminal["state"]=="CLOSED_ISOLATED" and terminal["verified_absent"]
        assert terminal["artifact_sha256"]==snap["sha256"] and digest(terminal["artifact"])==snap["sha256"]
        assert not terminal["quality_verified"] and not terminal["publication_authorized"] and not terminal["effect_authority"]
        record("CLOSE_EXPORT_AND_RELEASE_VERIFIED")
        try: a.inspect()
        except RuntimeError as exc: assert str(exc)=="ENVIRONMENT_RELEASED"
        else: raise AssertionError("closed environment readable")
        record("CLOSED_ENVIRONMENT_DENIED")
    finally:
        try: a.release()
        finally: b.release()
    record("RELEASE_BOTH_ENVIRONMENTS")
    output={"scope":"DISPOSABLE_PG17_CI_ONLY","source_sha":call(["git","rev-parse","HEAD"]).stdout.strip(),"observed_isolation":iso,"cases":cases,"checkpoint_sha256":checkpoint_sha,"fixture_scope":fixture_scope,"live_writes":0,"runtime_carrier_authorized":False,"additional_model_calls":0}
    Path(report).write_text(json.dumps(output,indent=2)+"\n")
    print(json.dumps(output))
if __name__=="__main__": main()
