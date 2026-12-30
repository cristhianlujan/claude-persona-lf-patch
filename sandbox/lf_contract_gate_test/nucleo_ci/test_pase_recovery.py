"""Integration of ordinary PASE factory and native/PASE archive chain.
GitHub run metadata in this test is a transport fixture; SQL and pins are real.
"""
import hashlib
import io
import json
import runpy
import subprocess
import tempfile
import time
import unittest
import uuid
import zipfile
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch
import pase_recovery as p
import run_pg17 as replay

m=p.m

class CreatorRegistryReplay(unittest.TestCase):
    def test_shared_pg17_and_standalone_rollback(self):
        import os
        from contextlib import redirect_stdout
        base, head = (os.getenv("LF_RECOVERY_TEST_" + key) for key in ("BASE", "HEAD"))
        if base and head:
            paths = replay.git("diff", "--name-only", base, head).splitlines()
            if not any(str(Path(src).relative_to(replay.ROOT)) in paths
                       for src in (replay.__file__, __file__)):
                self.skipTest("Creator registry runner and test unchanged")
        paths = [str(path.relative_to(replay.ROOT)) for piece in ("r02", "r03", "r04")
                 for path in replay.MIG.glob("*_lf_creator_flexible_" + piece + "_v1.sql")]
        self.assertEqual(len(paths), 3)
        def evidence(buffer):
            return sorted(line for line in buffer.getvalue().splitlines()
                          if line.startswith(("R02_CREATOR_FLEXIBLE_", "R03_CREATOR_FLEXIBLE_",
                                              "R04_CREATOR_FLEXIBLE_")))
        shared, previous, restored = io.StringIO(), io.StringIO(), io.StringIO()
        with patch.object(replay, "_creator_registry_pg17", wraps=replay._creator_registry_pg17) as execute:
            replay.run_creator_registry_checks([])
            self.assertEqual(execute.call_count, 0)
            with redirect_stdout(shared):
                replay.run_creator_registry_checks(paths)
            self.assertEqual(execute.call_count, 1, shared.getvalue()[-1200:])
            # Restore lot 1: one R02/R03 suite, standalone R04 on a fresh PG17.
            with redirect_stdout(previous):
                replay.run_creator_registry_checks(paths[:2])
                replay.run_creator_flexible_r04(paths)
            self.assertEqual(execute.call_count, 3)
            with redirect_stdout(restored), patch.object(replay, "_creator_changed_paths", return_value=paths):
                replay.run_creator_flexible_r02()
                replay.run_creator_flexible_r03()
                replay.run_creator_flexible_r04()
            self.assertEqual(execute.call_count, 6)
        self.assertEqual(len(evidence(shared)), 3)
        self.assertEqual(evidence(shared), evidence(previous))
        self.assertEqual(evidence(shared), evidence(restored))
        print("F12_PG17 shared=1 rollback=2 standalone=3 unrelated=0", *evidence(shared), flush=True)


class PaseRecovery(unittest.TestCase):
    def test_tracking_subprocess_pre_admission(self):
        # Disposable metadata; source is read from the reviewed checkout.
        head="a"*40
        run=dict(id=12,run_attempt=1,head_sha=head,event="pull_request",status="completed",
                 path=".github/workflows/saly-creative-order-create-pg17.yml",conclusion="failure")
        job=dict(id=23,run_id=12,head_sha=head,run_attempt=1,status="completed",conclusion="failure",
                 name="LF Harness isolated active native issue receiver",
                 steps=[dict(name="Actual main and active issue polling with real local dispatch claim",
                             conclusion="failure")])
        trace=f"""LF_COST_MODE: ZERO_COST_ONLY
TRACKING_ISSUE:
ACTIVE_PR: 7
HEAD_SHA: {head}
##[endgroup]
Traceback (most recent call last):
  File "<stdin>", line 3, in <module>
  File "scripts/lf_profile_native_resume.py", line 2512, in from_environment
    return cls()
  File "scripts/lf_profile_native_resume.py", line 2557, in __init__
    raise ValueError("NATIVE_ISSUE_EVENT_BINDING_INVALID") from None
ValueError: NATIVE_ISSUE_EVENT_BINDING_INVALID
##[error]Process completed with exit code 1.
"""
        read=lambda path:(p.ROOT/path).read_text(encoding="utf-8")
        check=m["native_tracking_bootstrap_failure"]
        self.assertTrue(check(trace,read,run,job,7))
        # Preserve reviewed historical workflow pins as the exact source allow-set
        # grows. The current checkout exercises actual byte-level acceptance and
        # the mutations below; old full sources are retained by commit reference.
        import ast
        import inspect
        import re
        tree=ast.parse(inspect.getsource(check))
        assignment=next(n for n in ast.walk(tree) if isinstance(n,ast.Assign)
                        and any(isinstance(k,ast.Name) and k.id=="pins" for k in n.targets))
        workflow_pins=ast.literal_eval(assignment.value)[run["path"]]
        self.assertIsInstance(workflow_pins,tuple)
        self.assertTrue({
            "fc49641005e8875218ad5f7b0a9e79a20a0c6d00a7b7d3fb447dc4915fa1cbd1",
            "557d5dede3dd978bf74dc5e41661e8d1ab33c7d66a9b3c6d52345ac19544b616",
            "4423666d83c057bdb6c632e1394fc78be2b229d9c8af7b32571c3ddbfbc58a27",
        }.issubset(workflow_pins))
        self.assertTrue(all(re.fullmatch(r"[0-9a-f]{64}",h) for h in workflow_pins))
        self.assertEqual(len(workflow_pins),len(set(workflow_pins)))
        self.assertIn(hashlib.sha256(read(run["path"]).encode("utf-8")).hexdigest(),workflow_pins)
        self.assertFalse(check(trace,lambda path:read(path).replace("Actual main and active issue polling","Changed evidence label") if path==run["path"] else read(path),run,job,7))
        for bad in ("",trace+trace,trace.replace("2512","2199"),trace.replace("2557","2244"),trace.replace("HEAD_SHA","OTHER"),
                    trace.replace("TRACKING_ISSUE:","TRACKING_ISSUE: 4"),
                    trace.replace("return cls()","return other()"),trace.replace("exit code 1","exit code 0"),
                    trace.replace("ValueError:","RuntimeError:"),trace.split("##[error]")[0]):
            self.assertFalse(check(bad,read,run,job,7))
        for marker in ("NATIVE_PG17_ADMISSION_OPEN","NATIVE_PG17_CLAIMED","NATIVE_PG17_CONSUMED",
                       "LF_RECOVERY_INCIDENT","LF_NATIVE_PROGRAM_STAGE_ADMITTED","NATIVE_OPERATIONAL_PUBLISHED"):
            self.assertFalse(check(trace+marker+"={}\n",read,run,job,7))
        for changes in (dict(head_sha="b"*40),dict(run_attempt=2),dict(run_id=42),
                        dict(status="in_progress"),dict(conclusion="cancelled"),dict(name="other")):
            self.assertFalse(check(trace,read,run,{**job,**changes},7))
        self.assertFalse(check(trace,read,run,job,8))
        self.assertFalse(check(trace,read,dict(run,event="push"),job,7))
        self.assertFalse(check(trace,lambda path:None,run,job,7))
        for changed in (run["path"],"scripts/lf_profile_native_resume.py",
                        "sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/native_resume_candidate.patch"):
            self.assertFalse(check(trace,lambda path:read(path)+(" " if path==changed else ""),run,job,7))

        # Exercise the actual absent-archive path. Only I/O and the D07 observer are isolated.
        receiver=SimpleNamespace(repo="fixture/repo",branch="test",head="b"*40,run="13",pr_number=7)
        run.update(created_at="2026-01-01",pull_requests=[{"number":7}],head_repository={"full_name":receiver.repo})
        def gh(path,*args):
            if path.endswith("/runs/13"):
                return dict(run,id=13,head_sha=receiver.head,head_branch=receiver.branch)
            if path.endswith("/pulls/7"):
                return dict(number=7,created_at="2025-01-01")
            if "/compare/" in path:
                return dict(status="ahead",behind_by=0,merge_base_commit={"sha":head})
            for key,segment,rows in (("workflow_runs","runs?",[run]),("jobs","jobs?",[job]),("artifacts","artifacts?",[])):
                if segment in path:
                    return [{key:rows,"total_count":len(rows)}]
            raise AssertionError(path)
        receiver.gh=gh
        def git(args,**kwargs):
            self.assertEqual(args[:2],["git","show"])
            self.assertTrue(args[2].startswith(head+":"))
            return SimpleNamespace(returncode=0,stdout=read(args[2].split(":",1)[1]))
        prior={"archive_digest":"sha256:"+"1"*64,"proof":{"attempts_used":2}}
        history=m["previous_recovery_receipt"]
        seen=[]
        with patch.object(subprocess,"run",side_effect=git), patch.dict(history.__globals__,{
                "observe_bootstrap_failure":lambda *args:seen.append(args[1]["id"]),
                "terminal_actions_job_log":lambda *args:trace.encode()}):
            self.assertIs(history(receiver,{},initial=prior),prior)
            self.assertEqual(prior["proof"]["attempts_used"],2)
            self.assertEqual(seen,[12])
            with patch.dict(history.__globals__,{"terminal_actions_job_log":lambda *args:None}):
                with self.assertRaisesRegex(RuntimeError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
                    history(receiver,{},initial=prior)
        print("LF_TRACKING_BOOTSTRAP_PASS prior_attempts=2 archive_preserved=true")

    def carrier(self,root,run,head,mandate):
        name="lf-recovery-probe-"+uuid.uuid4().hex
        subprocess.run(["docker","run","-d","--network","none","--name",name,
                        "-e","POSTGRES_HOST_AUTH_METHOD=trust","-v",str(p.ROOT)+":/work:ro","-w","/work",
                        "postgres:17"],check=True,capture_output=True,timeout=60)
        self.addCleanup(lambda:subprocess.run(["docker","rm","-f",name],capture_output=True,timeout=30))
        for _ in range(60):
            if subprocess.run(["docker","exec",name,"pg_isready","-h","127.0.0.1","-U","postgres"],capture_output=True,timeout=10).returncode==0:
                break
            time.sleep(1)
        else:
            self.fail("PG17 not ready")
        for part in ("schema","lifecycle","recorder","catalog","operational"):
            replay.psql(name,(p.RUNTIME/(part+".sql")).read_text())
        def sql(query,eid="",cursor="",**extra):
            cmd=["docker","exec","-i",name,"psql","-X","-U","postgres","-Atq","-v","ON_ERROR_STOP=1"]
            for k,v in {"eid":eid,"cursor":cursor,"head":head,"event_sha":head,**extra}.items():
                cmd+=["-v",k+"="+v]
            out=subprocess.run(cmd,input=query,text=True,capture_output=True,timeout=30)
            self.assertEqual(out.returncode,0,out.stderr)
            return json.loads(out.stdout)
        receiver=SimpleNamespace(repo=mandate["repository"],branch=mandate["branch"],
            pr_number=mandate["pr_number"],issue=mandate["tracking_issue"],run=run,head=head,event_sha=head,
            sql=sql,head_current=lambda:True)
        return receiver,name

    def archive(self,receipt,channel,receiver):
        buf=io.BytesIO()
        with zipfile.ZipFile(buf,"w",compression=zipfile.ZIP_DEFLATED) as z:
            z.writestr("native-issue-dispatch-receipt.json",json.dumps(receipt))
        raw=buf.getvalue()
        run={"id":int(receiver.run),"head_sha":receiver.head,"status":"completed","run_attempt":1,
            "event":"pull_request","head_repository":{"full_name":receiver.repo},
            "head_branch":receiver.branch,"pull_requests":[{"number":receiver.pr_number}],
            "created_at":"2026-01-01T00:00:00Z",
            "path":next(k for k,v in m["RECOVERY_WORKFLOWS"].items() if v==channel)}
        artifact={"id":uuid.uuid4().int,"digest":"sha256:"+hashlib.sha256(raw).hexdigest(),
            "expired":False,"name":"lf-native-issue-receiver-receipt",
            "workflow_run":{"id":run["id"],"head_sha":receiver.head}}
        return run,artifact,raw

    def test_terminal_log_redirect_preserves_read_only_token_boundary(self):
        import urllib.error
        import urllib.request
        from unittest.mock import MagicMock
        receiver=SimpleNamespace(repo="fixture/recovery")
        job={"id":uuid.uuid4().int%1000000+1,"status":"completed"}
        signed="https://fixture.invalid/short-lived-log"
        redirect=urllib.error.HTTPError("https://api.github.com/",302,"Found",{"Location":signed},None)
        response=MagicMock()
        response.__enter__.return_value=response
        response.read.return_value=b"terminal trace"
        opener=MagicMock()
        opener.open.side_effect=redirect
        token=uuid.uuid4().hex
        with patch.dict("os.environ",{"GH_TOKEN":token}), patch.object(urllib.request,"build_opener",return_value=opener), patch.object(urllib.request,"urlopen",return_value=response) as download:
            self.assertIsNone(m["terminal_actions_job_log"](receiver,dict(job,status="in_progress")))
            opener.open.assert_not_called()
            self.assertEqual(m["terminal_actions_job_log"](receiver,job),b"terminal trace")
            request=opener.open.call_args.args[0]
            self.assertEqual(request.get_header("Authorization"),"Bearer "+token)
            redirected=download.call_args.args[0]
            self.assertEqual(redirected.full_url,signed)
            self.assertIsNone(redirected.get_header("Authorization"))

    def test_positive_pre_admission_failure_proof(self):
        import ast
        source=(Path(p.__file__)).read_text()
        f=next(n for n in ast.parse(source).body if isinstance(n,ast.FunctionDef) and n.name=="runtime")
        line=next(n.lineno for n in ast.walk(f) if isinstance(n,ast.Call)
                  and isinstance(n.func,ast.Name) and n.func.id=="psql")
        run=uuid.uuid4().int%1000000+1
        log=('File "/fixture/run_pg17.py", line 1, in <module>\n'
             '    with runtime() as admitted_recovery:\n'
             'File "/fixture/contextlib.py", line 1, in __enter__\n'
             f'File "/fixture/sandbox/lf_contract_gate_test/nucleo_ci/pase_recovery.py", line {line}, in runtime\n'
             '    psql(name,(RUNTIME/(part+".sql")).read_text(encoding="utf-8"))\n'
             "subprocess.CalledProcessError: "+str(subprocess.CalledProcessError(
                 3,["docker","exec","-i","lf-native-"+str(run),"psql"])))
        check=m["pase_setup_failure_before_admission"]
        self.assertTrue(check(source,log,run))
        self.assertFalse(check(source,log+"\nNATIVE_PG17_ADMISSION_OPEN={}",run))
        self.assertFalse(check(source,log,run+1))
        self.assertFalse(check(source,log.replace("in runtime","in open_carrier"),run))
        self.assertFalse(check(source,"missing receipt",run))
        opener=next(n for n in ast.parse(source).body if isinstance(n,ast.FunctionDef) and n.name=="open_carrier")
        call=next(n.lineno for n in ast.walk(f) if isinstance(n,ast.Call)
                  and isinstance(n.func,ast.Name) and n.func.id=="open_carrier")
        prior=next(n.lineno for n in ast.walk(opener) if isinstance(n,ast.Call)
                  and isinstance(n.func,ast.Subscript) and isinstance(n.func.slice,ast.Constant)
                  and n.func.slice.value=="previous_recovery_receipt")
        history=('File "/fixture/run_pg17.py", line 1, in <module>\n'
                 '    with runtime() as admitted_recovery:\n'
                 'File "/fixture/contextlib.py", line 1, in __enter__\n'
                 f'File "/fixture/sandbox/lf_contract_gate_test/nucleo_ci/pase_recovery.py", line {call}, in runtime\n'
                 '    eid,init,step=open_carrier(receiver,config,consumer)\n'
                 f'File "/fixture/sandbox/lf_contract_gate_test/nucleo_ci/pase_recovery.py", line {prior}, in open_carrier\n'
                 '    prior=m["previous_recovery_receipt"](receiver,mandate)\n'
                 'RuntimeError: ARTIFACT_CARRIER_SCOPE_UNATTESTED')
        self.assertTrue(check(source,history,run))
        self.assertFalse(check(source,history+"\nLF_RECOVERY_INCIDENT={}",run))
        self.assertFalse(check(source,history.replace("ARTIFACT_CARRIER_SCOPE_UNATTESTED","UNKNOWN"),run))

    def test_cancelled_native_job_requires_positive_unassigned_proof(self):
        head="a"*40
        run={"id":123,"status":"completed","conclusion":"cancelled","run_attempt":1,
             "head_sha":head,"head_branch":"fixture-native",
             "path":next(k for k,v in m["RECOVERY_WORKFLOWS"].items() if v=="native")}
        job={"id":456,"run_id":run["id"],"run_attempt":1,"head_sha":head,
             "head_branch":run["head_branch"],"name":"LF Harness isolated active native issue receiver",
             "status":"completed","conclusion":"cancelled","runner_id":0,"runner_group_id":0,
             "runner_name":"","runner_group_name":"","steps":[]}
        check=m["native_cancelled_before_runner_assignment"]
        self.assertTrue(check(run,job))
        self.assertTrue(m["verified_native_bootstrap_failure"](SimpleNamespace(),run,job))
        for altered in (dict(job,runner_id=7),dict(job,runner_name="assigned"),
                        dict(job,steps=[{"name":"Set up job","status":"completed"}]),
                        dict(job,run_id=124),dict(job,head_sha="b"*40),
                        dict(job,run_attempt=2),dict(job,runner_group_id=3),
                        {k:v for k,v in job.items() if k!="runner_id"}):
            self.assertFalse(check(run,altered))
        self.assertFalse(check(dict(run,status="in_progress"),job))
        self.assertFalse(check(dict(run,conclusion="failure"),job))
        self.assertFalse(check(dict(run,run_attempt=2),job))
        print("LF_D07_PRE_ADMISSION_UNASSIGNED_CANCEL_PASS exact_metadata=true assigned_rejected=true",flush=True)

    def test_head_change_during_pre_admission_archive_read(self):
        source=(p.RUNTIME/"runner.py").read_text(encoding="utf-8")
        import ast
        funcs={n.name:n for n in ast.parse(source).body if isinstance(n,ast.FunctionDef)}
        lines=source.splitlines()
        def frame(fn,stmt):
            matches=[i+1 for i,l in enumerate(lines)
                     if funcs[fn].lineno<i+1<=funcs[fn].end_lineno and l.strip()==stmt]
            self.assertEqual(len(matches),1)
            return ('  File "/fixture/sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner.py", line '
                    +str(matches[0])+', in '+fn+'\n    '+stmt+'\n')
        prefix="Traceback (most recent call last):\n"
        call=frame("run","return _run(receiver,native_dispatch)")
        prior=frame("_run","prior=previous_recovery_receipt(receiver,mandate)")
        wait=frame("previous_recovery_receipt",'require_current(receiver,"NATIVE_HEAD_CHANGED")')
        guard=frame("require_current","raise RuntimeError(code)")
        trace=prefix+call+prior+wait+guard+"RuntimeError: NATIVE_HEAD_CHANGED\n"
        check=m["native_setup_failure_before_admission"]
        self.assertTrue(check(source,trace))
        self.assertFalse(check(source,trace+"NATIVE_PG17_ADMISSION_OPEN={}\n"))
        self.assertFalse(check(source,trace.replace(wait,"")))
        self.assertFalse(check(source,trace.replace(prior,prior.replace("previous_recovery_receipt","other_call"))))
        self.assertFalse(check(source,trace.replace("RuntimeError: NATIVE_HEAD_CHANGED","RuntimeError: UNKNOWN")))
        self.assertFalse(check(source,trace.replace("in previous_recovery_receipt","in consume_operation")))
        print("LF_D07_PRE_ADMISSION_HEAD_CHANGE_PASS exact_stack=true admitted_rejected=true",flush=True)

    def test_ranked_investigation_recalibrates_without_repair_charge(self):
        # Port doubles exercise orchestration independently of PG17. The
        # separate PG17 test below verifies the actual source-falsifier path.
        class Port:
            investigation_limit=3
            def __init__(self):
                self.executed=[]
                self.confirmed=False
            def inspect(self,inc,key):
                return {"key":key,"state":"FAILED" if key=="incident" or self.confirmed else "UNKNOWN",
                    "dependencies":["leaf"] if key=="incident" else [],
                    "dependencies_complete":key=="incident" or self.confirmed,
                    "root_cause_verified":key=="leaf" and self.confirmed,
                    "source_ref":"fixture://source/"+key,"evidence_ref":"fixture://observation/"+key,
                    **({"falsifier_ref":"fixture://probe-confirmed"} if self.confirmed else {})}
            def evidence_candidates(self,inc,graph):
                def candidate(ref,kind,cost):
                    return {"probe_ref":ref,"basis_ref":"fixture://basis/"+ref,"node":"leaf",
                        "evidence_class":kind,"cost_rank":cost,"available":True,
                        "material":True,"read_only":True}
                return [candidate("history","HISTORY",0),candidate("declared","DECLARED",0),
                        candidate("direct","DIRECT",9)]
            def experiment(self,inc,probe):
                self.executed.append(probe["probe_ref"])
                self.confirmed=probe["probe_ref"]=="declared"
                return {"verified":True,"probe_ref":probe["probe_ref"],
                    "evidence_ref":"fixture://result/"+probe["probe_ref"],"read_only":True,
                    "production_write":False,"paid_model_api_calls":0}
            def attempts_readback(self,mandate):
                return {"verified":False,"mandate":mandate}
            def record(self,record):
                self.recorded=record
        port=Port()
        result=m["resolve_incident"]({"mandate":"fixture-mandate"}, {}, port)
        self.assertEqual(port.executed,["direct","declared"])
        self.assertTrue(result["causal_graph"]["root_cause_verified"])
        self.assertFalse(result["investigation"][0]["new_causal_evidence"])
        self.assertTrue(result["investigation"][1]["new_causal_evidence"])
        self.assertEqual(result["state"],"NEEDS_MORE_EVIDENCE")
        self.assertNotIn("budget",result)
        self.assertFalse(result["effect_authority"])
        report=result["stop_readback"]
        self.assertEqual(report["diagnosis"]["status"],"CAUSE_VERIFIED")
        self.assertEqual(report["diagnosis"]["requirement_necessity"],"NOT_EVALUATED")
        self.assertFalse(report["terminal_response_allowed"])
        self.assertFalse(report["requirement_change_authorized"])
        self.assertEqual(report["actions"][-1]["action"],"ADMIT_EXISTING_RECOVERY_MANDATE")

    def test_generic_recovery_stop_readback_is_nonterminal_and_evidence_bound(self):
        for state,next_action in (
            ("NEEDS_MORE_EVIDENCE","INVESTIGATE_OR_CONSTRUCT_NATIVE_CANDIDATE"),
            ("NO_PROGRESS","RECONCILE_REPEATED_FAILED_IDENTITY"),
            ("BUDGET_EXHAUSTED","RECOVER_AUTHORIZED_BUDGET_DISPOSITION"),
            ("REVALIDATION_FAILED","INVESTIGATE_REVALIDATION_FAILURE")):
            with self.subTest(state=state):
                record={"incident":{"literal":"arbitrary contract refusal","evidence_ref":"fixture://incident"},
                        "causal_graph":{"root_cause_verified":False,"minimum_frontier":[],
                            "nodes":{"dependency":{"source_ref":"fixture://source",
                                                 "evidence_ref":"fixture://observed"}},
                            "unresolved":[{"node":"dependency","reason":"unknown"}]},
                        "state":state,"sufficiency":{"next_action":next_action,
                            "reason":"ORIGINAL_ACCEPTANCE_NOT_REVALIDATED"}}
                port=SimpleNamespace(record=lambda r:None)
                m["record_recovery_checkpoint"](port,record)
                report=record["stop_readback"]
                self.assertEqual(report["diagnosis"]["status"],"PROVISIONAL")
                self.assertEqual(report["diagnosis"]["unresolved"][0]["evidence_ref"],"fixture://observed")
                self.assertEqual(report["stop_reason"]["next_action"],next_action)
                self.assertEqual(report["actions"][-1]["action"],next_action)
                self.assertEqual(report["diagnosis"]["impact"],"NOT_EVALUATED")
                self.assertTrue(all(a["status"]=="NOT_EVALUATED" for a in report["alternatives"]))
                self.assertFalse(report["effect_authority"])
                self.assertFalse(report["terminal_response_allowed"])
                self.assertFalse(report["requirement_change_authorized"])
                self.assertFalse(report["global_completion_attested"])

    def test_ranked_investigation_exhausts_unique_safe_probes(self):
        class Port:
            investigation_limit=3
            def __init__(self): self.executed=[]
            def inspect(self,inc,key):
                return {"key":key,"state":"UNKNOWN","dependencies":[],
                    "dependencies_complete":False,"root_cause_verified":False,
                    "evidence_ref":"fixture://observation"}
            def evidence_candidates(self,inc,graph):
                return [{"probe_ref":ref,"basis_ref":"fixture://basis","node":"incident",
                    "evidence_class":"DIRECT","cost_rank":cost,"available":True,
                    "material":True,"read_only":safe}
                    for ref,cost,safe in [("first",0,True),("second",1,True),("unsafe",0,False)]]
            def experiment(self,inc,probe):
                self.executed.append(probe["probe_ref"])
                return {"verified":True,"probe_ref":probe["probe_ref"],
                    "evidence_ref":"fixture://result/"+probe["probe_ref"],"read_only":True,
                    "production_write":False,"paid_model_api_calls":0}
        port=Port()
        graph,trace=m["investigate_frontier"]({},port)
        self.assertEqual(port.executed,["first","second"])
        self.assertEqual(len(trace),2)
        self.assertFalse(graph["root_cause_verified"])

    def test_constructor_selects_first_verified_alternative(self):
        incident={"artifact_sha256":p.digest("original")}
        graph={"minimum_frontier":["leaf"]}
        class Port:
            def __init__(self): self.tested=[]
            def repair_candidates(self,inc,graph):
                def option(ref,kind,cost,read_only=True):
                    return {"candidate_ref":ref,"basis_ref":"fixture://basis/"+ref,
                            "evidence_class":kind,"cost_rank":cost,"available":True,
                            "read_only":read_only,"artifact_sha256":inc["artifact_sha256"],
                            "frontier":graph["minimum_frontier"]}
                return [option("history","HISTORY",0),option("declared","DECLARED",0),
                        option("direct","DIRECT",9),option("unsafe","DIRECT",0,False)]
            def qualify_repair_candidate(self,inc,graph,option):
                ref=option["candidate_ref"]
                self.tested.append(ref)
                passed=ref=="declared"
                return {"verified":True,"candidate_ref":ref,"artifact_sha256":inc["artifact_sha256"],
                        "read_only":True,"production_write":False,"paid_model_api_calls":0,
                        "evidence_ref":"fixture://oracle/"+ref,"outcome":"PASS" if passed else "REJECTED",
                        "proposal":{"delta_ref":ref} if passed else None}
        port=Port()
        proposal,trace=m["select_repair_candidate"](incident,graph,port)
        self.assertEqual(port.tested,["direct","declared"])
        self.assertEqual(proposal,{"delta_ref":"declared"})
        self.assertEqual([x["outcome"] for x in trace],["REJECTED","PASS"])

    def test_constructor_refuses_cross_artifact_or_unverified_oracle(self):
        incident={"artifact_sha256":p.digest("current")}
        graph={"minimum_frontier":["leaf"]}
        class Port:
            def __init__(self): self.foreign=True; self.tested=0
            def repair_candidates(self,inc,graph):
                return [{"candidate_ref":"delta","basis_ref":"fixture://basis","evidence_class":"DIRECT",
                         "cost_rank":0,"available":True,"read_only":True,"frontier":graph["minimum_frontier"],
                         "artifact_sha256":p.digest("old") if self.foreign else inc["artifact_sha256"]}]
            def qualify_repair_candidate(self,inc,graph,option):
                self.tested+=1
                return {"verified":False}
        port=Port()
        with self.assertRaisesRegex(RuntimeError,"NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED"):
            m["select_repair_candidate"](incident,graph,port)
        self.assertEqual(port.tested,0)
        port.foreign=False
        with self.assertRaisesRegex(RuntimeError,"NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED"):
            m["select_repair_candidate"](incident,graph,port)
        self.assertEqual(port.tested,1)

    def test_evaluate_successor_readonly_admission(self):
        """Exercise the actual EVALUATE reservation reader and native publisher."""
        import base64
        api=runpy.run_path(str(p.RUNTIME/"program_continuity.py"))
        plan=json.dumps({"stages":[{"id":"origin","depends_on":[]},
            {"id":"evaluate","depends_on":["origin"]}]}).encode()
        head=hashlib.sha256(plan).hexdigest()[:40]
        nonce=uuid.uuid4().int%1000000+1
        repo="fixture/recovery"
        issue=nonce
        cfg={"scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT",
            "steps":[{"step_id":"evaluate_source","kind":"EVALUATE","criteria":["Read source"]}],
            "program":{"plan_path":"plan.json","plan_ref":head,
                "plan_sha256":hashlib.sha256(plan).hexdigest(),"stage_id":"evaluate"}}
        rows=[]
        writes=[]
        def gh(url,*args):
            if url.endswith("/contents/plan.json?ref="+head):
                return {"type":"file","encoding":"base64","content":base64.b64encode(plan).decode()}
            if url.endswith("/issues/comments/"+str(nonce)):
                return rows[0]
            if url==f"repos/{repo}/issues/{issue}/comments":
                self.assertEqual(args[:3],("--method","POST","-f"))
                writes.append(args)
                item={"id":nonce+len(rows),"user":{"login":"github-actions[bot]"},
                    "body":args[-1][5:],"issue_url":rows[0]["issue_url"]}
                rows.append(item)
                return item
            self.fail("Unexpected transport "+url)
        native=SimpleNamespace(repo=repo,issue=issue,branch="fixture-evaluate",pr_number=nonce+1,
            gh=gh,comments=lambda:list(rows))
        identity=api["program_identity"](native,cfg["program"])
        digest=hashlib.sha256(b"origin receipt").hexdigest()
        origin={"repository":repo,"tracking_issue":issue,"pr_number":nonce,
                "branch":"fixture-origin","scope":cfg["scope"],
                "mandate_sha256":hashlib.sha256(b"origin").hexdigest()}
        material={"action":"CONTINUE_CANONICAL_NEXT_CONTRACT","receipt_sha256":digest,
            "local_mandate":origin,"effect_authority":False,"global_completion_attested":False,
            "program":{**identity,"stage_id":"origin","stage_closed":True}}
        rows.append({"id":nonce,"user":{"login":"github-actions[bot]"},
            "issue_url":f"https://api.github.com/repos/{repo}/issues/{issue}",
            "body":api["EXIT_PREFIX"]+api["compact"](material)})
        cfg["predecessors"]=[{"exit_comment_id":nonce,"receipt_sha256":digest}]
        def readonly(url,*args):
            self.assertFalse(args,"PASE must not publish")
            return gh(url)
        reader=SimpleNamespace(**{**vars(native),"gh":readonly})
        def verified(receiver,config=cfg):
            return api["verify_program_stage"](receiver,config,m["direct_mandate_identity"](receiver,config))
        def read(receiver,program):
            return api["read_predecessor_admission"](receiver,program["_identity"],
                program["_spec"],program["predecessors"])
        program=verified(reader)
        self.assertIsNone(read(reader,program))
        self.assertEqual(writes,[])
        admitted=api["claim_program_stage"](native,verified(native))
        receipt=read(reader,program)
        self.assertEqual(receipt["comment_id"],admitted["admission_comment_id"])
        self.assertEqual(receipt["state"],"SUCCESSOR_ADMITTED_NOT_COMPLETE")
        self.assertFalse(receipt["material"]["global_completion_attested"])
        self.assertFalse(receipt["material"]["effect_authority"])
        self.assertEqual(read(reader,program),receipt)
        self.assertEqual(len(writes),1)
        foreign=SimpleNamespace(**{**vars(reader),"pr_number":nonce+2})
        with self.assertRaisesRegex(RuntimeError,"PROGRAM_PREDECESSOR_ALREADY_CONSUMED"):
            read(foreign,verified(foreign))
        changed={**cfg,"steps":[{**cfg["steps"][0],"criteria":["Different mandate"]}]}
        with self.assertRaisesRegex(RuntimeError,"PROGRAM_PREDECESSOR_ALREADY_CONSUMED"):
            read(reader,verified(reader,changed))
        with self.assertRaisesRegex(RuntimeError,"PROGRAM_PREDECESSOR_RECEIPT_MISMATCH"):
            verified(reader,{**cfg,"predecessors":[{"exit_comment_id":nonce,"receipt_sha256":"0"*64}]})
        rows[1]["user"]["login"]="foreign-user"
        self.assertIsNone(read(reader,program))
        self.assertEqual(len(writes),1)

    def test_ordinary_pase_does_not_wait_for_native_admission_itself(self):
        """Run the real historical lookup with an in-flight ordinary PASE."""
        nonce=uuid.uuid4().int%1000000+1
        head=hashlib.sha256(str(nonce).encode()).hexdigest()[:40]
        repo="fixture/recovery"
        branch="fixture-evaluate"
        root=f"repos/{repo}/actions"
        mandate={"repository":repo,"branch":branch,"pr_number":nonce}
        common={"head_sha":head,"event":"pull_request","head_branch":branch,
            "head_repository":{"full_name":repo},"run_attempt":1,
            "pull_requests":[{"number":nonce}],"created_at":"2026-01-02T00:00:00Z"}
        current={**common,"id":nonce+1,"path":next(k for k,v in m["RECOVERY_WORKFLOWS"].items() if v=="native")}
        ordinary={**common,"id":nonce,"path":next(k for k,v in m["RECOVERY_WORKFLOWS"].items() if v=="pase"),
            "status":"in_progress"}
        ordinary_step={"name":"Run LF/SALY nucleus regression on isolated PG17",
                       "status":"in_progress","conclusion":None}
        recovery_step={"name":m["PASE_RECOVERY_STEP"],"status":"pending","conclusion":None,
                       "started_at":None,"completed_at":None}
        def gh(url,*args):
            if url==f"{root}/runs/{nonce+1}": return current
            if url.startswith(f"{root}/runs?"): return [{"total_count":2,"workflow_runs":[ordinary,current]}]
            if url==f"repos/{repo}/pulls/{nonce}":
                return {"number":nonce,"created_at":"2026-01-01T00:00:00Z"}
            if url.startswith(f"{root}/runs/{nonce}/attempts/1/jobs?"):
                return [{"total_count":1,"jobs":[{"id":nonce,"name":"PASE","steps":[
                    ordinary_step,recovery_step,
                    {"name":"Read authenticated native EVALUATE successor admission","status":"pending"}]}]}]
            self.fail("Unexpected wait/archive request "+url)
        receiver=SimpleNamespace(repo=repo,branch=branch,pr_number=nonce,head=head,
            run=str(nonce+1),gh=gh,head_current=lambda:True)
        with patch.object(time,"sleep",side_effect=AssertionError("circular wait")):
            self.assertIsNone(m["previous_recovery_receipt"](receiver,mandate))
            ordinary_step.update(status="completed",conclusion="success")
            recovery_step.update(status="completed",conclusion="skipped")
            self.assertIsNone(m["previous_recovery_receipt"](receiver,mandate))
        # A started recovery must never be discarded by ordinary-lane metadata.
        recovery_step.update(status="in_progress",conclusion=None,started_at="2026-01-02T00:00:01Z")
        job={"name":"PASE","steps":[ordinary_step,recovery_step]}
        self.assertEqual(m["recovery_job"]([job],"pase"),[job])
        self.assertFalse(m["ordinary_pase_without_recovery"](job))
        print("LF_D07_PASE_PENDING_CONDITIONAL_EXCLUDED_PASS started_recovery_retained=true",flush=True)

    def test_multi_predecessor_budget_sum_and_exclusive_join(self):
        api=runpy.run_path(str(p.RUNTIME/"program_continuity.py"))
        scope="PUBLIC_SOURCE_SANDBOX_NON_EFFECT"
        nonce=uuid.uuid4().int%1000000+1
        receiver=SimpleNamespace(repo="fixture/recovery",branch="fixture-join",issue=nonce,
                                 pr_number=nonce+3)
        mandate={"repository":receiver.repo,"branch":receiver.branch,"pr_number":receiver.pr_number,
                 "tracking_issue":receiver.issue,"scope":scope,"mandate_sha256":"a"*64}
        predecessors=[{"exit_comment_id":nonce+i,"receipt_sha256":str(i)*64,"stage_id":f"origin{i}",
                       "local_mandate":{**mandate,"pr_number":nonce+i,"mandate_sha256":str(i)*64}}
                      for i in (1,2)]
        binding={"predecessors":predecessors,"program_sha256":"b"*64,"stage_id":"join",
                 "consumer_mandate_sha256":mandate["mandate_sha256"]}
        def prior(i,used):
            predecessor=predecessors[i-1]
            return {"proof":{"mandate":predecessor["local_mandate"],"attempts_used":used,
                             "effect_authority":False,"historical_approvals_transfer":False},
                    "archive_digest":"sha256:"+str(i)*64,"artifact_id":nonce+i,
                    "source_run_id":str(nonce+i),"source_head_sha":str(i)*40,"effect_authority":False,
                    "program_transfer":{"target_mandate":mandate,"program_binding":binding,
                                        "predecessor":predecessor,"effect_authority":False}}
        combine=m["combine_program_recovery"]
        joined=combine([prior(1,1),prior(2,2)],binding,mandate)
        self.assertEqual(joined["proof"]["attempts_used"],3)
        self.assertEqual(joined,combine([prior(1,1),prior(2,2)],binding,mandate))
        with self.assertRaisesRegex(RuntimeError,"PROGRAM_RECOVERY_JOIN_BUDGET_EXHAUSTED"):
            combine([prior(1,2),prior(2,2)],binding,mandate)
        with self.assertRaisesRegex(RuntimeError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
            combine([prior(1,1),prior(1,1)],binding,mandate)
        rows=[]
        def gh(url,*args):
            item={"id":nonce+10+len(rows),"user":{"login":"github-actions[bot]"},"body":args[-1][5:]}
            rows.append(item)
            return item
        receiver.gh=gh
        receiver.comments=lambda:list(rows)
        identity={"program_sha256":binding["program_sha256"]}
        spec={"stage_id":"join","consumer_mandate_sha256":mandate["mandate_sha256"]}
        receipt=api["claim_predecessors"](receiver,identity,spec,predecessors)
        self.assertEqual(api["claim_predecessors"](receiver,identity,spec,predecessors),receipt)
        foreign=SimpleNamespace(**{**vars(receiver),"pr_number":nonce+4})
        for predecessor in predecessors:
            with self.assertRaisesRegex(RuntimeError,"PROGRAM_PREDECESSOR_ALREADY_CONSUMED"):
                api["claim_predecessors"](foreign,identity,spec,[predecessor])
        self.assertEqual(len(rows),1)

    def test_program_budget_in_external_pase_port(self):
        """Distinct admitted operations and fresh DBs; GitHub terminal exit is a fixture.
        Actual PASE external repair, reservation and revalidation use the same ledger.
        """
        import base64
        consumer=p.load_consumer()
        head=subprocess.check_output(["git","rev-parse","HEAD"],cwd=p.ROOT,text=True).strip()
        nonce=uuid.uuid4().hex
        plan_bytes=json.dumps({"stages":[{"id":"origin","depends_on":[],"acceptance":["Observe real SQL replay"]},
            {"id":"external","depends_on":["origin"]}]}).encode()
        plan_sha=hashlib.sha256(plan_bytes).hexdigest()
        identity={"repository":"fixture/recovery","branch":"fixture-origin-"+nonce,
                  "pr_number":uuid.uuid4().int%1000000+1,"tracking_issue":uuid.uuid4().int%1000000+1}
        base_run=uuid.uuid4().int%1000000000+1
        logical="supabase/migrations/"+time.strftime("%Y%m%d%H%M%S",time.gmtime())+"_lf_recovery_probe.sql"
        step={"step_id":"repair_migration","kind":"BUILD_CANDIDATE","purpose":"Qualify external source repair",
              "criteria":["Observe real SQL replay"],"source_paths":[logical],"allowed_paths":[logical],
              "governed_source_operation":"ACTUALIZACION_DB_LF"}
        scope="PUBLIC_SOURCE_SANDBOX_NON_EFFECT"
        api=runpy.run_path(str(p.RUNTIME/"program_continuity.py"))
        helper=runpy.run_path(str(p.RUNTIME/"native_response.py"))
        sha=lambda value:hashlib.sha256(value.encode()).hexdigest()
        def template(policy):
            return consumer["_continuation"]("CONTINUE_CANONICAL_NEXT_CONTRACT","source","readback",
                       policy=policy,authorized_events=())
        def plan_gh(url,*args):
            self.assertEqual(url,"repos/"+identity["repository"]+"/contents/plan.json?ref="+head)
            return {"type":"file","encoding":"base64","content":base64.b64encode(plan_bytes).decode()}
        cfg={"scope":scope,"steps":[step],"program":{"plan_path":"plan.json","plan_ref":head,
              "plan_sha256":plan_sha,"stage_id":"origin","closes_stage":True}}
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp); path=root/logical; path.parent.mkdir(parents=True)
            output=root/"out";output.mkdir()
            first,db1=self.carrier(root,str(base_run),head,identity)
            first.gh=plan_gh
            origin_mandate=m["direct_mandate_identity"](first,cfg)
            program=api["verify_program_stage"](first,cfg,origin_mandate)
            origin_eid="fixture-"+uuid.uuid4().hex
            origin_init=m["admit_operation"](first,origin_eid,"OP_FIXTURE_"+uuid.uuid4().hex.upper(),
                [step],template,{},scope,origin_mandate,program=program)
            origin_init.update(direct_mandate=origin_mandate,prior_recovery=None,mandate_role="child",
                               local_parent_execution_id=origin_eid)
            factory=p.Factory(first,origin_eid,origin_init,step,consumer,replay.psql,output,root)
            def repair(container,port,source,expected):
                path.write_text(source)
                result,record=replay.replay_governed_migration(container,path,source,admitted=port,source_root=root)
                self.assertNotEqual(result.returncode,0)
                self.assertEqual(record["state"],expected,record)
                self.assertEqual(path.read_text(),source)
                return record
            one=repair(db1,factory,"SELECT wrong_a FROM (VALUES (7)) AS declared(required_a);\n","REVALIDATED")
            two=repair(db1,factory,"SELECT wrong_b FROM (VALUES (8)) AS declared(required_b);\n","REVALIDATED")
            self.assertEqual(one["reservation"]["attempts_used"],1)
            self.assertEqual(two["reservation"]["attempts_used"],2)
            proof=factory.receipt()["recovery_continuity"]
            self.assertEqual(proof["attempts_used"],2)
            pin=proof["program_binding"]
            # Fixture terminal transport for the real exported origin ledger.
            receipt={"state":"LOCAL_PG17_NATIVE_OPERATION_COMPLETED","execution_id":origin_eid,
                "head_sha":head,"run_id":first.run,"effect_authority":False,"recovery_continuity":proof,
                "exit_gate":{"state":"TERMINAL_READBACK_VERIFIED","execution_id":origin_eid,
                    "open_dispatches":0,"lease_held":False,"effect_authority":False}}
            receipt_sha=sha(m["compact"](receipt)+"\n")
            exit_material={"action":"CONTINUE_CANONICAL_NEXT_CONTRACT","execution_id":origin_eid,
                "head_sha":head,"run_id":first.run,"receipt_sha256":receipt_sha,
                "local_mandate":origin_mandate,"global_completion_attested":False,"effect_authority":False,
                "program":{**{k:pin[k] for k in ("program_sha256","plan_path","plan_ref","plan_sha256","stage_id")},
                           "stage_closed":True}}
            body=api["EXIT_PREFIX"]+m["compact"](exit_material)
            receipt["continuation_handoff"]={"state":"DELIVERED_NOT_CONSUMED","comment_id":1,
                "body_sha256":sha(body),"material":exit_material}
            run,art,raw=self.archive(receipt,"native",first)
            run["conclusion"]="success"
            target_identity={**identity,"branch":"fixture-external-"+nonce,"pr_number":identity["pr_number"]+1}
            second,db2=self.carrier(root,str(base_run+1),head,target_identity)
            rows=[{"id":1,"user":{"login":"github-actions[bot]"},"body":body,
                   "issue_url":f"https://api.github.com/repos/{second.repo}/issues/{second.issue}"}]
            def target_gh(url,*args):
                if url.endswith("/issues/comments/1"): return rows[0]
                if url==f"repos/{second.repo}/issues/{second.issue}/comments":
                    item={"id":len(rows)+1,"user":{"login":"github-actions[bot]"},"body":args[-1][5:],
                          "issue_url":rows[0]["issue_url"]}
                    rows.append(item);return item
                return plan_gh(url,*args)
            second.gh=target_gh;second.comments=lambda:list(rows)
            target_cfg={**cfg,"program":{**cfg["program"],"stage_id":"external","closes_stage":False},
                        "predecessors":[{"exit_comment_id":1,"receipt_sha256":receipt_sha}]}
            target_mandate=m["direct_mandate_identity"](second,target_cfg)
            # INV: malformed declarations fail before any external read or reservation.
            malformed={**target_cfg,"program":{**target_cfg["program"],"plan_ref":"x","plan_sha256":"bad"},
                       "predecessors":target_cfg["predecessors"]+[{"exit_comment_id":1,"receipt_sha256":"bad"}]}
            with patch.object(second,"gh",side_effect=AssertionError("unexpected read")):
                with self.assertRaisesRegex(RuntimeError,"^PROGRAM_SPEC_INVALID$") as failure:
                    api["verify_program_stage"](second,malformed,target_mandate)
            errors=failure.exception.failures
            self.assertEqual([e["domain"] for e in errors],
                             ["plan_ref","plan_sha256","predecessors.1.unique","predecessors.1.receipt_sha256"])
            self.assertTrue(all(e["detail"]["action"] for e in errors))
            self.assertEqual(len(rows),1)
            # Check the pinned plan itself independently from the declaration.
            bad_plan=json.dumps({"stages":[{"id":"origin","depends_on":[]},
                {"id":"origin","depends_on":[{},"missing"]}]}).encode()
            bad_spec={**api["program_spec"](target_cfg),"plan_sha256":hashlib.sha256(bad_plan).hexdigest()}
            bad_file={"type":"file","encoding":"base64","content":base64.b64encode(bad_plan).decode()}
            with patch.object(second,"gh",return_value=bad_file) as fetch:
                with self.assertRaisesRegex(RuntimeError,"^PROGRAM_PLAN_INVALID$") as plan_error:
                    api["load_plan"](second,bad_spec)
                fetch.assert_called_once()
            findings=plan_error.exception.failures
            self.assertEqual([f["domain"] for f in findings],
                ["stages.1.id","stages.1.depends_on.0","stages.1.depends_on.1","stage_id"])
            self.assertEqual(findings[-1]["code"],"PROGRAM_STAGE_UNKNOWN")
            self.assertTrue(all(f["detail"]["action"] for f in findings))
            self.assertEqual(len(rows),1)
            program2=api["verify_program_stage"](second,target_cfg,target_mandate)
            prior=helper["read_program_recovery_archive"](raw,art,run,exit_material,
                program2["predecessors"][0],m["admitted_program_binding"](program2),target_mandate)
            self.assertNotEqual(origin_mandate,target_mandate)
            self.assertEqual(prior["proof"],proof)
            eid="fixture-"+uuid.uuid4().hex
            init=m["admit_operation"](second,eid,"OP_FIXTURE_"+uuid.uuid4().hex.upper(),
                [step],template,{},scope,target_mandate,program=program2)
            init.update(direct_mandate=target_mandate,prior_recovery=prior,mandate_role="child",
                        local_parent_execution_id=eid)
            m["bind_prior_recovery"](second,eid,target_mandate,prior)
            claimed=api["claim_program_stage"](second,program2)
            self.assertEqual(claimed["admission_comment_id"],2)
            self.assertEqual(api["claim_program_stage"](second,program2)["admission_comment_id"],2)
            self.assertEqual(len(rows),2)
            # Ordinary PASE observes the same exclusive reservation, not a new budget.
            read=api["read_predecessor_admission"](second,program2["_identity"],
                program2["_spec"],program2["predecessors"])
            self.assertEqual(read["comment_id"],claimed["admission_comment_id"])
            self.assertFalse(read["material"]["effect_authority"])
            self.assertEqual(len(rows),2)
            self.assertEqual(m["recovery_attempts_readback"](second,eid,[]),2)
            # Two authenticated exits from one producer cannot cover a missing dependency.
            duplicate={**program2["_spec"],"predecessors":[target_cfg["predecessors"][0],
                       {"exit_comment_id":3,"receipt_sha256":receipt_sha}]}
            join={"external":{"depends_on":["origin","other"]}}
            def verify_join(module):
                with patch.object(second,"gh",side_effect=[rows[0],{**rows[0],"id":3}]):
                    with self.assertRaisesRegex(RuntimeError,"^PROGRAM_PREDECESSOR_DUPLICATE_PRODUCER$") as rejected:
                        module["verify_predecessors"](second,duplicate,join,program2["_identity"])
                return rejected.exception
            join_errors=verify_join(api).failures
            self.assertEqual([e["code"] for e in join_errors],
                ["PROGRAM_PREDECESSOR_DUPLICATE_PRODUCER","PROGRAM_PREDECESSOR_REQUIRED"])
            self.assertTrue(all(e["detail"]["action"] for e in join_errors))
            # Replay the previous declaration reader from PASE's trusted base on this same PG17 admission.
            import os
            base=os.environ.get("LF_RECOVERY_TEST_BASE")
            if base:
                runtime=(p.RUNTIME/"runner.py").relative_to(p.ROOT)
                if str(runtime) in replay.git("diff","--name-only",base,head).splitlines():
                    ledger=m["recovery_attempts_readback"]
                    live=ledger(second,eid,[],details=True)
                    broken={**live,"scope_count":0,"prior_verified":0}
                    with patch.object(second,"sql",return_value=broken) as query:
                        with self.assertRaisesRegex(RuntimeError,"^NATIVE_PROJECTION_PARENT_SCOPE_UNVERIFIED$") as failure:
                            ledger(second,eid,[])
                        query.assert_called_once()
                    self.assertEqual([f["domain"] for f in failure.exception.failures],["local","prior"])
                    self.assertTrue(all(f["detail"]["action"] for f in failure.exception.failures))
                    baseline=root/runtime
                    baseline.parent.mkdir(parents=True,exist_ok=True)
                    baseline.write_text(replay.git("show",f"{base}:{runtime}"),encoding="utf-8")
                    common=Path("sandbox/lf_contract_gate_test/transversal_assets/validation_report/validation_report.py")
                    (root/common).parent.mkdir(parents=True,exist_ok=True)
                    (root/common).write_text(replay.git("show",f"{base}:{common}"),encoding="utf-8")
                    restored=runpy.run_path(str(baseline))["recovery_attempts_readback"]
                    self.assertEqual(restored(second,eid,[],details=True),live)
                    self.assertEqual(restored(second,eid,[]),2)
                    self.assertEqual(len(rows),2)
                    print("F12_ATTEMPTS_PG17 failures=2 reads=1 rollback=BASE inherited=2",flush=True)
                relative=(p.RUNTIME/"program_continuity.py").relative_to(p.ROOT)
                if str(relative) in replay.git("diff","--name-only",base,head).splitlines():
                    previous=root/relative
                    previous.parent.mkdir(parents=True,exist_ok=True)
                    previous.write_text(replay.git("show",f"{base}:{relative}"),encoding="utf-8")
                    common=Path("sandbox/lf_contract_gate_test/transversal_assets/validation_report/validation_report.py")
                    (root/common).parent.mkdir(parents=True,exist_ok=True)
                    (root/common).write_text(replay.git("show",f"{base}:{common}"),encoding="utf-8")
                    old=runpy.run_path(str(previous))
                    verify_join(old)
                    with self.assertRaisesRegex(RuntimeError,"^PROGRAM_SPEC_INVALID$"):
                        old["program_spec"](malformed)
                    with patch.object(second,"gh",return_value=bad_file):
                        with self.assertRaisesRegex(RuntimeError,"^PROGRAM_PLAN_INVALID$"):
                            old["load_plan"](second,bad_spec)
                    restored=old["verify_program_stage"](second,target_cfg,target_mandate)
                    self.assertEqual(restored,program2)
                    self.assertEqual(old["claim_program_stage"](second,restored),claimed)
                    self.assertEqual(len(rows),2)
                    self.assertEqual(m["recovery_attempts_readback"](second,eid,[]),2)
                    print("F12_JOIN_PG17 failures=2 rollback=BASE admission=2 inherited=2",flush=True)
                    print("F12_INV_PLAN_PG17 failures=4 reads=1 rollback=BASE admission=2 inherited=2",flush=True)
                    print("F12_INV_PG17 failures=4 rollback=BASE admission=2 inherited=2",flush=True)
            port=p.Factory(second,eid,init,step,consumer,replay.psql,output,root)
            # Race two real PG sessions for the last inherited reservation.
            # Hold the winner open after INSERT so the other sees the
            # uncommitted window. Reuse the exact SQL supplied by the port.
            original_sql=second.sql
            contested=[]
            def race_last(sql,*args,**kwargs):
                if kwargs.get("key")!="native-external-repair:3" or "INSERT INTO" not in sql:
                    return original_sql(sql,*args,**kwargs)
                from concurrent.futures import ThreadPoolExecutor
                marker="p5b_"+uuid.uuid4().hex
                with ThreadPoolExecutor(max_workers=2) as pool:
                    held=sql.removesuffix("COMMIT;")+"SELECT pg_sleep(1); COMMIT;"
                    first=pool.submit(original_sql,"SET application_name='"+marker+"';"+held,*args,**kwargs)
                    deadline=time.monotonic()+3
                    while not original_sql("SELECT to_jsonb(EXISTS(SELECT FROM pg_stat_activity WHERE application_name='"+
                                           marker+"' AND wait_event='PgSleep'));"):
                        if first.done() or time.monotonic()>deadline:
                            self.fail("Repetir con dos sesiones PG17 solapadas y revisar la reserva inicial.")
                        time.sleep(.02)
                    other=pool.submit(original_sql,sql,*args,**kwargs)
                    winner,loser=first.result(),other.result()
                copies=original_sql("""SELECT to_jsonb(count(*)) FROM private.lf_execution_pins_v1
                    WHERE execution_id=:'eid' AND pin_key='native-external-repair:3';""",eid)
                self.assertEqual((bool(winner),bool(loser),copies),(True,False,1))
                contested.append(copies)
                return winner
            second.sql=race_last
            three=repair(db2,port,"SELECT wrong_c FROM (VALUES (9)) AS declared(required_c);\n","REVALIDATED")
            second.sql=original_sql
            self.assertEqual(contested,[1])
            self.assertEqual(three["reservation"]["attempts_used"],3)
            self.assertTrue(port.adapter.continued)
            self.assertEqual(three["revalidation"]["outcome"],"PASS")
            fourth=repair(db2,port,"SELECT wrong_d FROM (VALUES (10)) AS declared(required_d);\n","BUDGET_EXHAUSTED")
            self.assertEqual(fourth["budget"]["remaining"],0)
            self.assertNotIn("reservation",fourth)
            self.assertIsNone(port.adapter.applied)
            self.assertEqual(m["recovery_attempts_readback"](second,eid,[]),3)
            final=port.receipt()["recovery_continuity"]
            self.assertEqual(final["attempts_used"],3)
            self.assertEqual(final["ledger_readback"]["inherited_attempts_used"],2)
            self.assertEqual(final["prior_archive_digest"],art["digest"])
            self.assertFalse(final["historical_approvals_transfer"])
            # Actual read-only PASE event cannot skip program admission.
            with self.assertRaisesRegex(RuntimeError,"PASE_PROGRAM_SUCCESSOR_ADMISSION_ROUTE_REQUIRED"):
                p.open_carrier(second,target_cfg,consumer)
            # PG17 round-trip of the existing program input: ordinary recovery must never take it.
            sql=r"""\set QUIET 1
BEGIN;
CREATE TEMP VIEW pase_declaration AS SELECT :'cfg'::jsonb AS cfg;
SAVEPOINT valid_program;
CREATE OR REPLACE TEMP VIEW pase_declaration AS
 SELECT jsonb_set(jsonb_set(:'cfg'::jsonb,'{scope}','"invalid"'),'{steps,0,kind}','"invalid"') AS cfg;
SELECT cfg FROM pase_declaration;
ROLLBACK TO valid_program;
SELECT cfg FROM pase_declaration;
ROLLBACK;"""
            saved=replay.psql(db2,sql.replace(":'cfg'",replay.sql_literal(json.dumps(target_cfg))))
            damaged,restored_cfg=map(json.loads,saved.stdout.splitlines())
            for declaration,expected_domains in ((damaged,["route","scope","kind"]),(restored_cfg,["route"])):
                with self.assertRaisesRegex(RuntimeError,"^PASE_PROGRAM_SUCCESSOR_ADMISSION_ROUTE_REQUIRED$") as stopped:
                    p.open_carrier(second,declaration,consumer)
                self.assertEqual([x["domain"] for x in stopped.exception.failures],expected_domains)
            self.assertEqual(restored_cfg,target_cfg)
            self.assertEqual(m["recovery_attempts_readback"](second,eid,[]),3)
            self.assertEqual(len(rows),2)
            print("F12_PASE_ADMISSION_PG17 failures=3 rollback=identical route=preserved attempts=3",flush=True)
            print("LF_PROGRAM_D07_EXTERNAL_PASE_PG17=2_INHERITED; THIRD_REVALIDATED; FOURTH_REFUSED; UNIQUE_ADMISSION_FIXTURE; NO_GLOBAL_CLOSURE",flush=True)


    def test_native_candidate_repairs_non_alias_against_independent_oracle(self):
        import base64
        head=subprocess.check_output(["git","rev-parse","HEAD"],cwd=p.ROOT,text=True).strip()
        logical="supabase/migrations/"+time.strftime("%Y%m%d%H%M%S",time.gmtime())+"_lf_recovery_candidate_probe.sql"
        oracle_path="sandbox/lf_contract_gate_test/fixture_acceptance.sql"
        source="BEGIN; INSERT INTO fixture_target VALUES(-1); COMMIT;\n"
        candidate="BEGIN; INSERT INTO fixture_target VALUES(7); COMMIT;\n"
        wrong="BEGIN; INSERT INTO fixture_target VALUES(0); COMMIT;\n"
        oracle="DO $acceptance$ BEGIN IF (SELECT count(*) FROM fixture_target WHERE value=7)<>1 THEN RAISE EXCEPTION 'FIXTURE_ACCEPTANCE_FAILED'; END IF; END $acceptance$;"
        identity={"repository":"fixture/recovery","branch":"fixture-recovery","pr_number":1,"tracking_issue":1}
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp); path=root/logical; path.parent.mkdir(parents=True);path.write_text(source)
            oracle_file=root/oracle_path;oracle_file.parent.mkdir(parents=True);oracle_file.write_text(oracle)
            output=root/"out";output.mkdir()
            for candidate_text,expected_state in ((wrong,"NEEDS_MORE_EVIDENCE"),(candidate,"REVALIDATED")):
                candidate_sha=p.digest(candidate_text)[:40]
                step={"step_id":"repair_migration","kind":"BUILD_CANDIDATE","purpose":"Recover exact failing acceptance",
                      "criteria":["Original acceptance must pass"],"source_paths":[logical,oracle_path],
                      "allowed_paths":[logical],"governed_source_operation":"ACTUALIZACION_DB_LF",
                      "repair_candidate":{"source_path":logical,"candidate_sha":candidate_sha,"oracle_path":oracle_path},
                      "source_sha256":{f"github://{identity['repository']}@{head}/{logical}":p.digest(source),
                                       f"github://{identity['repository']}@{head}/{oracle_path}":p.digest(oracle)}}
                config={"scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT","steps":[step]}
                receiver0=SimpleNamespace(repo=identity["repository"],branch=identity["branch"],
                                          pr_number=1,issue=1)
                mandate=m["direct_mandate_identity"](receiver0,config)
                receiver,db=self.carrier(root,str(uuid.uuid4().int%1000000000+1),head,mandate)
                replay.psql(db,"CREATE TABLE fixture_target(value integer CHECK(value>=0));")
                raw=candidate_text.encode()
                def gh(url,*args):
                    if url.endswith("/git/commits/"+candidate_sha):
                        return {"sha":candidate_sha,"parents":[{"sha":head}],"tree":{"sha":"f"*40}}
                    if url.endswith("/compare/"+head+"..."+candidate_sha):
                        return {"status":"ahead","total_commits":1,"files":[{"filename":logical,"status":"modified"}]}
                    if url.endswith("/contents/"+logical+"?ref="+candidate_sha):
                        return {"path":logical,"type":"file","encoding":"base64","size":len(raw),
                            "content":base64.b64encode(raw).decode(),
                            "sha":hashlib.sha1(b"blob "+str(len(raw)).encode()+b"\x00"+raw).hexdigest()}
                    raise AssertionError(url)
                receiver.gh=gh
                consumer=p.load_consumer()
                def template(policy):
                    return consumer["_continuation"]("CONTINUE_CANONICAL_NEXT_CONTRACT","source","readback",
                                 policy=policy,authorized_events=())
                eid="fixture-"+uuid.uuid4().hex
                init=m["admit_operation"](receiver,eid,"OP_FIXTURE_"+uuid.uuid4().hex.upper(),
                           [step],template,{},config["scope"],mandate)
                init.update(direct_mandate=mandate,prior_recovery=None,mandate_role="child",local_parent_execution_id=eid)
                factory=p.Factory(receiver,eid,init,step,consumer,replay.psql,output,root)
                result,record=replay.replay_governed_migration(db,path,source,admitted=factory,source_root=root)
                self.assertNotEqual(result.returncode,0)
                self.assertEqual(record["state"],expected_state)
                self.assertEqual(path.read_text(),source)
                self.assertEqual(replay.psql(db,"SELECT count(*) FROM fixture_target;").stdout.strip(),"0")
                if expected_state=="REVALIDATED":
                    self.assertEqual(record["reservation"]["attempts_used"],1)
                    self.assertEqual(record["sufficiency"]["status"],"SUFFICIENT_FOR_LOCAL_ACCEPTANCE")
                    self.assertEqual(record["revalidation"]["acceptance_readback"]["acceptance"]["returncode"],0)
                    self.assertTrue(factory.adapter.continued)
                else:
                    self.assertNotIn("reservation",record)
                    self.assertEqual(record["sufficiency"]["status"],"INSUFFICIENT")
                    self.assertFalse(factory.adapter.continued)
                print("LF_D07_NATIVE_CANDIDATE_ORACLE="+expected_state+" original_head_unchanged=true",flush=True)

    def test_structured_producer_obligation_readback(self):
        head=subprocess.check_output(["git","rev-parse","HEAD"],cwd=p.ROOT,text=True).strip()
        identity={"repository":"fixture/recovery","branch":"fixture-recovery",
                  "pr_number":1,"tracking_issue":1}
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            receiver,db=self.carrier(root,str(uuid.uuid4().int%1000000000+1),head,identity)
            replay.psql(db,"""CREATE FUNCTION public.fixture_fact_source() RETURNS int LANGUAGE sql AS 'SELECT 1';
              INSERT INTO public.lf_operation_registry(operation_code,version,status,source_repo,source_paths,
                 applies_to_asset_type,lifecycle_state_code)
              VALUES('FIXTURE_PRODUCER','v1','ACTIVE','fixture/recovery','[]','OTHER','OP_ACTIVE');
              INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,status,allowed)
              VALUES('FIXTURE_PRODUCER','FIXTURE_CONTRACT','fixture.sql','ACTIVE_ENFORCEMENT',
                '{"producer_accreditation":{"resolver_id":"FIXTURE_RESOLVER","fact_resolver_definitions":
                {"supabase://public/fixture_fact_source#resolved/registered_fact":"fixture-digest"}}}');
            """)
            base={"context":{"lifecycle_stage":"E9","harness_action":"ENTER","effect_scope":"EFFECT"},
                  "reason":"PRODUCER_ACCREDITATION_MISSING"}
            missing={**base,"fact":"missing_fact","resolver_ref":"supabase://public/fixture_fact_source#resolved/missing_fact"}
            registered={**base,"fact":"registered_fact","resolver_ref":"supabase://public/fixture_fact_source#resolved/registered_fact"}
            foreign={**base,"fact":"foreign_fact","resolver_ref":registered["resolver_ref"]}
            data={"unresolved_rules":[{"rule":"FIXTURE_RULE","version":7,"evaluation":{"motivos":[
              {"gaps":[missing,registered,missing,foreign,{"reason":"unrelated"}]}]}}]}
            gaps=replay.structured_producer_gaps([data])
            self.assertEqual(len(gaps),2)
            self.assertTrue(all(g["rule"]=="FIXTURE_RULE" and g["version"]==7 for g in gaps))
            self.assertEqual(replay.structured_producer_gaps([str(data)]),[])
            # Actual terminal PostgreSQL exception, not a synthesized result.
            source="DO $fixture$ BEGIN RAISE EXCEPTION 'FIXTURE_RELEASE_INCOMPLETE' USING DETAIL="+replay.sql_literal(json.dumps(data))+"; END $fixture$;\n"
            path=root/"fixture.sql";path.write_text(source)
            result,record=replay.replay_governed_migration(db,path,source,source_root=root)
            self.assertNotEqual(result.returncode,0)
            self.assertEqual(record["state"],"NEEDS_MORE_EVIDENCE")
            self.assertEqual(record["investigation"][0]["evidence_class"],"DIRECT")
            self.assertEqual(record["investigation"][0]["probe_ref"],"pg17://producer-accreditation/obligations")
            node=record["causal_graph"]["nodes"]["obligations:producer_accreditation"]
            rb=node["producer_readback"]
            self.assertEqual(rb["basis"],"POST_TERMINAL_REPLAY_READBACK")
            self.assertFalse(rb["accreditation_verified"])
            self.assertFalse(node["root_cause_verified"])
            self.assertFalse(rb["effect_authority"])
            rows={row["obligation"]["fact"]:row for row in rb["obligations"]}
            self.assertEqual(rows["missing_fact"]["declarations"],[])
            self.assertEqual(rows["registered_fact"]["declarations"][0]["operation_code"],"FIXTURE_PRODUCER")
            self.assertEqual(rows["registered_fact"]["routine_count"],1)
            self.assertEqual(rows["missing_fact"]["next_action"],"RESOLVE_PRODUCER_HOMOLOGATION")
            self.assertEqual(rows["registered_fact"]["next_action"],"RECONCILE_EXISTING_PRODUCER_DECLARATION_AND_REVISION")
            self.assertFalse(record["authority_verified"])
            self.assertFalse(record["attempts_readback"]["verified"])
            self.assertNotIn("reservation",record)
            self.assertNotIn("budget",record)  # No admitted mandate; do not invent one.
            self.assertEqual(rb["next_action"],"RESOLVE_EXISTING_PRODUCER_AND_ACCREDITATION_ROUTE")
            report=record["stop_readback"]
            self.assertEqual(report["diagnosis"]["status"],"PROVISIONAL")
            self.assertEqual(report["diagnosis"]["observed_failure"],"FIXTURE_RELEASE_INCOMPLETE")
            self.assertEqual(report["diagnosis"]["requirement_necessity"],"NOT_EVALUATED")
            self.assertIn(node["evidence_ref"],report["actions"][0]["evidence_refs"])
            self.assertEqual(report["actions"][1]["action"],"COMPARE_COMPATIBILITY_AND_ALTERNATIVES")
            self.assertFalse(report["requirement_change_authorized"])
            self.assertFalse(report["terminal_response_allowed"])
            print("LF_D07_STRUCTURED_PRODUCER_READBACK_PG17_PASS direct_probe=true missing_and_declared=true "
                  "malformed_ref_rejected=true no_authority=true no_repair_charge=true",flush=True)

    def test_pase_material_repair_and_cross_channel_budget(self):
        consumer=p.load_consumer()
        head=subprocess.check_output(["git","rev-parse","HEAD"],cwd=p.ROOT,text=True).strip()
        nonce=uuid.uuid4().hex
        logical="supabase/migrations/"+time.strftime("%Y%m%d%H%M%S",time.gmtime())+"_lf_recovery_probe.sql"
        identity={"repository":"fixture/recovery","branch":"fixture-recovery",
                  "pr_number":uuid.uuid4().int%1000000+1,"tracking_issue":uuid.uuid4().int%1000000+1}
        step={"step_id":"repair_migration","kind":"BUILD_CANDIDATE","purpose":"Qualify source repair",
              "criteria":["Observe real SQL replay"],"source_paths":[logical],"allowed_paths":[logical],
              "governed_source_operation":"ACTUALIZACION_DB_LF"}
        config={"scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT","steps":[step]}
        carrier0=SimpleNamespace(repo=identity["repository"],branch=identity["branch"],
                  pr_number=identity["pr_number"],issue=identity["tracking_issue"])
        mandate=m["direct_mandate_identity"](carrier0,config)
        base_run=uuid.uuid4().int%1000000000+1
        def template(policy):
            return consumer["_continuation"]("CONTINUE_CANONICAL_NEXT_CONTRACT","source","readback",
                       policy=policy,authorized_events=())
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp); path=root/logical; path.parent.mkdir(parents=True)
            output=root/"out";output.mkdir()
            def qualify(receiver,container,prior,source):
                eid="fixture-"+uuid.uuid4().hex
                init=m["admit_operation"](receiver,eid,"OP_FIXTURE_"+uuid.uuid4().hex.upper(),
                        [step],template,{},config["scope"],mandate)
                init.update(direct_mandate=mandate,prior_recovery=prior,mandate_role="child",local_parent_execution_id=eid)
                m["bind_prior_recovery"](receiver,eid,mandate,prior)
                factory=p.Factory(receiver,eid,init,step,consumer,replay.psql,output,root)
                path.write_text(source)
                result,record=replay.replay_governed_migration(container,path,source,admitted=factory,source_root=root)
                self.assertNotEqual(result.returncode,0)
                self.assertEqual(record["state"],"REVALIDATED")
                self.assertEqual(len(record["investigation"]),1)
                self.assertEqual(record["investigation"][0]["evidence_class"],"DIRECT")
                self.assertTrue(record["investigation"][0]["new_causal_evidence"])
                self.assertEqual(len(factory.adapter.candidate_options(record["incident"])),2)
                self.assertEqual(len(factory.adapter.alias_probes[record["incident"]["artifact_sha256"]]),1)
                self.assertEqual(len(record["construction"]),1)
                self.assertEqual(record["construction"][0]["evidence_class"],"DIRECT")
                self.assertEqual(record["construction"][0]["outcome"],"PASS")
                self.assertEqual(record["construction"][0]["evidence_ref"],
                                 record["investigation"][0]["evidence_ref"])
                self.assertEqual(record["revalidation"]["outcome"],"PASS")
                self.assertTrue(factory.adapter.continued)
                self.assertEqual(path.read_text(),source)
                self.assertNotEqual(factory.adapter.applied.read_text(),source)
                return factory.receipt(),record
            first,db1=self.carrier(root,str(base_run),head,mandate)
            native_receipt,one=qualify(first,db1,None,"SELECT wrong_a FROM (VALUES (7)) AS declared(required_a);\n")
            self.assertEqual(one["reservation"]["attempts_used"],1)
            run1,art1,raw1=self.archive(native_receipt,"native",first)
            helper=runpy.run_path(str(p.RUNTIME/"native_response.py"))
            # Actual authenticated archive resolver with mocked GitHub transport,
            # not an assertion of two live Actions runs.
            second,db2=self.carrier(root,str(base_run+1),head,mandate)
            current={**run1,"id":base_run+1,"path":".github/workflows/pase.yml"}
            root_api="repos/"+second.repo+"/actions"
            def page(key,rows): return [{"total_count":len(rows),key:rows}]
            def gh(url,*args):
                if url=="repos/"+second.repo+"/pulls/"+str(second.pr_number):
                    # Both runs belong to this PR: it predates them.
                    return {"number":second.pr_number,"created_at":"2000-01-01T00:00:00Z"}
                if url==root_api+"/runs/"+second.run:return current
                if url.startswith(root_api+"/runs?"):return page("workflow_runs",[current,run1])
                if url==root_api+"/runs/"+first.run:return run1
                if "/attempts/1/jobs?" in url:return page("jobs",[{"id":base_run,"name":"LF Harness isolated active native issue receiver",
                    "status":"completed","conclusion":"success","head_sha":head,"run_id":base_run}])
                if "/compare/" in url:return {"status":"identical","behind_by":0,"merge_base_commit":{"sha":head}}
                if "/artifacts?" in url:return page("artifacts",[art1])
                raise AssertionError(url)
            second.gh=gh
            resolver=m["previous_recovery_receipt"]
            with patch.object(resolver.__globals__["subprocess"],"run",return_value=SimpleNamespace(returncode=0,stdout=raw1)):
                prior=resolver(second,mandate)
            self.assertEqual(prior,helper["read_recovery_archive"](raw1,art1,run1,mandate))
            self.assertEqual(prior["proof"]["attempts_used"],1)
            pase_receipt,two=qualify(second,db2,prior,"SELECT wrong_b FROM (VALUES (8)) AS declared(required_b);\n")
            self.assertEqual(two["reservation"]["attempts_used"],2)
            self.assertEqual(pase_receipt["recovery_continuity"]["attempts_used"],2)
            run2,art2,raw2=self.archive(pase_receipt,"pase",second)
            newer=helper["read_recovery_archive"](raw2,art2,run2,mandate)
            self.assertEqual(m["consolidate_recovery_archives"]([prior,newer]),newer)
            third=SimpleNamespace(repo=second.repo,branch=second.branch,pr_number=second.pr_number,
                issue=second.issue,run=str(base_run+2),head=head,head_current=lambda:True)
            current3={**run1,"id":base_run+2}
            def gh3(url,*args):
                if url==root_api+"/runs/"+third.run:return current3
                if url.startswith(root_api+"/runs?"):return page("workflow_runs",[current3,run2,run1])
                if url==root_api+"/runs/"+second.run:return run2
                if url==root_api+"/runs/"+first.run:return run1
                if "/attempts/1/jobs?" in url and "/runs/"+second.run+"/" in url:
                    return page("jobs",[{"id":base_run+1,"name":"PASE","status":"completed",
                        "conclusion":"failure","head_sha":head,"run_id":base_run+1,
                        "steps":[{"name":m["PASE_RECOVERY_STEP"],"conclusion":"failure"}]}])
                if "/artifacts?" in url and "/runs/"+second.run+"/" in url:return page("artifacts",[art2])
                return gh(url,*args)
            third.gh=gh3
            def download(args,**kwargs):
                return SimpleNamespace(returncode=0,stdout=raw2 if str(art2["id"]) in args[-1] else raw1)
            with patch.object(resolver.__globals__["subprocess"],"run",side_effect=download):
                self.assertEqual(resolver(third,mandate),newer)
            with self.assertRaisesRegex(RuntimeError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
                m["consolidate_recovery_archives"]([newer])
            self.assertEqual(len(m["recovery_job"]([{"name":"PASE","steps":[{"name":m["PASE_RECOVERY_STEP"],"conclusion":"failure"}]}],"pase")),1)
            self.assertEqual(m["recovery_job"]([{"name":"PASE","steps":[{"name":m["PASE_RECOVERY_STEP"],"conclusion":"skipped"}]}],"pase"),[])
            self.assertEqual(subprocess.check_output(["git","rev-parse","HEAD"],cwd=p.ROOT,text=True).strip(),head)
            print("LF_D07_PASE_CROSS_CHANNEL_PG17 native=1/3 pase=2/3 chain=VERIFIED material_repair=PASS original_head_unchanged=true transport_fixture=true",flush=True)

if __name__=="__main__":
    unittest.main()
