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

class PaseRecovery(unittest.TestCase):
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

    def test_recovery_workflow_preserves_archive_before_successor(self):
        workflow=(p.ROOT/".github/workflows/pase.yml").read_text(encoding="utf-8")
        concurrency=workflow.split("\nconcurrency:\n",1)[1].split("\njobs:\n",1)[0]
        self.assertIn("cancel-in-progress: ${{ github.event_name == 'pull_request' && !contains(github.event.pull_request.body, '<!-- LF_PASE_RECOVERY -->') }}",concurrency)
        archive=workflow.split("- name: Persist admitted PASE recovery continuity",1)[1].split("- name:",1)[0]
        self.assertIn("if: always() && github.event_name == 'pull_request' && contains(github.event.pull_request.body, '<!-- LF_PASE_RECOVERY -->')",archive)
        self.assertIn("if-no-files-found: error",archive)
        self.assertLess(workflow.index("- name: Run authenticated governed migration replay"),
                        workflow.index("- name: Persist admitted PASE recovery continuity"))
        qualify=workflow.split("- name: Qualify D07 cross-carrier recovery on isolated PG17",1)[1].split("- name:",1)[0]
        self.assertIn("!cancelled() && github.event_name == 'pull_request' && steps.pase_plan.outcome == 'success'",qualify)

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

    def test_cancelled_archive_hold_pg17(self):
        head=subprocess.check_output(["git","rev-parse","HEAD"],cwd=p.ROOT,text=True).strip()
        ident=SimpleNamespace(repo="fixture/recovery",branch="fixture-recovery",
            pr_number=uuid.uuid4().int%1000000+1,issue=uuid.uuid4().int%1000000+1)
        logical="supabase/migrations/"+time.strftime("%Y%m%d%H%M%S",time.gmtime())+"_lf_recovery_probe.sql"
        step={"step_id":"repair_migration","kind":"BUILD_CANDIDATE","purpose":"Qualify cancellation hold",
              "criteria":["Observe real SQL replay"],"source_paths":[logical],"allowed_paths":[logical],
              "governed_source_operation":"ACTUALIZACION_DB_LF"}
        config={"scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT","steps":[step]}
        mandate=m["direct_mandate_identity"](ident,config)
        rid=uuid.uuid4().int%1000000000+1
        old={"id":rid,"head_sha":head,"status":"completed","conclusion":"cancelled","run_attempt":1,
             "event":"pull_request","head_repository":{"full_name":ident.repo},"head_branch":ident.branch,
             "pull_requests":[{"number":ident.pr_number}],"path":".github/workflows/pase.yml",
             "created_at":"2026-01-01T00:00:00Z"}
        job={"id":rid,"name":"PASE","status":"completed","conclusion":"cancelled","head_sha":head,
             "run_id":rid,"steps":[{"name":m["PASE_RECOVERY_STEP"],"conclusion":"cancelled"}]}
        gap=m["cancelled_archive_gap"](old,job,mandate)
        for foreign in (dict(old,head_branch="foreign"),dict(old,conclusion="failure"),
                        dict(old,head_repository={"full_name":"foreign/repo"})):
            with self.assertRaisesRegex(RuntimeError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
                m["cancelled_archive_gap"](foreign,job,mandate)
        receiver,container=self.carrier(p.ROOT,str(rid+1),head,mandate)
        current={**old,"id":rid+1,"status":"in_progress","conclusion":None}
        root_api="repos/"+receiver.repo+"/actions"
        def page(key,rows): return [{"total_count":len(rows),key:rows}]
        def gh(url,*args):
            if url=="repos/"+receiver.repo+"/pulls/"+str(receiver.pr_number):
                return {"number":receiver.pr_number,"created_at":"2000-01-01T00:00:00Z"}
            if url==root_api+"/runs/"+receiver.run:return current
            if url.startswith(root_api+"/runs?"):return page("workflow_runs",[current,old])
            if url==root_api+"/runs/"+str(rid):return old
            if "/attempts/1/jobs?" in url:return page("jobs",[job])
            if "/compare/" in url:return {"status":"identical","behind_by":0,"merge_base_commit":{"sha":head}}
            if "/artifacts?" in url:return page("artifacts",[])
            raise AssertionError(url)
        receiver.gh=gh
        prior=m["previous_recovery_receipt"](receiver,mandate)
        self.assertEqual(prior,m["consolidate_recovery_archives"]([gap]))
        self.assertIsNone(prior["archive_digest"])
        self.assertIsNone(prior["archive_gaps"][0]["attempts_charged"])
        consumer=p.load_consumer()
        def template(policy):
            return consumer["_continuation"]("CONTINUE_CANONICAL_NEXT_CONTRACT","source","readback",
                       policy=policy,authorized_events=())
        eid="fixture-"+uuid.uuid4().hex
        init=m["admit_operation"](receiver,eid,"OP_FIXTURE_"+uuid.uuid4().hex.upper(),
                [step],template,{},config["scope"],mandate)
        init.update(direct_mandate=mandate,prior_recovery=prior,mandate_role="child",local_parent_execution_id=eid)
        m["bind_prior_recovery"](receiver,eid,mandate,prior)
        rb=m["recovery_attempts_readback"](receiver,eid,[],details=True)
        self.assertEqual(rb["attempts_used"],0)
        self.assertEqual(rb["inherited_attempts_used"],0)
        self.assertTrue(rb["repair_budget_held"])
        self.assertEqual(m["recovery_attempts_readback"](receiver,eid,[]),0)
        class HeldPort:
            investigation_limit=0
            def inspect(self,inc,key):
                return {"key":key,"state":"FAILED","dependencies":[],
                        "dependencies_complete":True,"root_cause_verified":True,
                        "evidence_ref":"fixture://readback","source_ref":"fixture://source",
                        "falsifier_ref":"fixture://falsifier"}
            def attempts_readback(self,key):
                return {"verified":True,"mandate":key,"attempts_used":0,"repair_budget_held":True}
            def record(self,record):
                self.recorded=record
        # No reservation or material repair method exists on this port.
        result=m["resolve_incident"]({"mandate":mandate["mandate_sha256"]},consumer,HeldPort())
        self.assertEqual(result["state"],"NEEDS_MORE_EVIDENCE")
        self.assertTrue(result["repair_budget_held"])
        self.assertEqual(result["attempts_readback"]["attempts_used"],0)
        self.assertNotIn("budget",result)
        receipt=p.Factory(receiver,eid,init,step,consumer,replay.psql,p.ROOT).receipt()
        proof=receipt["recovery_continuity"]
        self.assertEqual(proof["attempts_used"],0)
        self.assertEqual(proof["archive_gaps"],[gap])
        self.assertFalse(proof["historical_approvals_transfer"])
        self.assertFalse(proof["effect_authority"])
        run,art,raw=self.archive(receipt,"pase",receiver)
        helper=runpy.run_path(str(p.RUNTIME/"native_response.py"))
        archived=helper["read_recovery_archive"](raw,art,run,mandate)
        carried=m["consolidate_recovery_archives"]([gap,archived])
        self.assertEqual(carried["archive_gaps"],[gap])
        with self.assertRaisesRegex(RuntimeError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
            m["consolidate_recovery_archives"]([archived])
        print("LF_D07_CANCELLED_ARCHIVE_HOLD_PG17 admission=PASS budget=HELD approval_transfer=false",flush=True)
        # Reissue the exact same scope, not the missing receipt. An authenticated
        # owner comment is the explicit authority; the known budget is inherited.
        owner=uuid.uuid4().int%1000000+1
        req={"schema_version":"LF_RECOVERY_REISSUE_V1","mandate_sha256":mandate["mandate_sha256"],
             "gap_refs":m["recovery_gap_refs"]([gap]),"authorized_head_sha":head,
             "scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT","max_verified_attempts":3,
             "historical_attempts_unknown":True,"historical_approvals_transfer":False,"effect_authority":False}
        comment={"id":uuid.uuid4().int%1000000+1,"user":{"id":owner},"author_association":"OWNER",
                 "created_at":"2026-01-02T00:00:00Z","updated_at":"2026-01-02T00:00:00Z",
                 "body":"LF_RECOVERY_REISSUE_V1\n"+m["compact"](req)}
        def auth_gh(url,*args):
            if url=="repos/"+receiver.repo:return {"owner":{"id":owner}}
            return gh(url,*args)
        receiver.gh=auth_gh
        current["created_at"]="2026-01-03T00:00:00Z"
        receiver.comments=lambda:[dict(comment,user={"id":owner+1})]
        self.assertEqual(m["recovery_reissue_readback"](receiver,mandate,[gap],current),[])
        receiver.comments=lambda:[comment,dict(comment,id=comment["id"]+1)]
        self.assertEqual(m["recovery_reissue_readback"](receiver,mandate,[gap],current),[])
        receiver.comments=lambda:[comment]
        auth=m["recovery_reissue_readback"](receiver,mandate,[gap],current)
        self.assertEqual(len(auth),1)
        reissued=m["consolidate_recovery_archives"]([gap,archived],auth)
        self.assertEqual(reissued["proof"]["attempts_used"],0)
        self.assertIsNone(reissued["archive_gaps"][0]["attempts_charged"])
        self.assertEqual(reissued["reissue_authorization"],auth[0])
        eid2="fixture-"+uuid.uuid4().hex
        init2=m["admit_operation"](receiver,eid2,"OP_FIXTURE_"+uuid.uuid4().hex.upper(),
                [step],template,{},config["scope"],mandate)
        init2.update(direct_mandate=mandate,prior_recovery=reissued,mandate_role="child",local_parent_execution_id=eid2)
        m["bind_prior_recovery"](receiver,eid2,mandate,reissued)
        rb2=m["recovery_attempts_readback"](receiver,eid2,[],details=True)
        self.assertFalse(rb2.get("repair_budget_held",False))
        self.assertTrue(rb2["historical_attempts_unknown"])
        self.assertEqual(rb2["inherited_attempts_used"],0)
        proof2=p.Factory(receiver,eid2,init2,step,consumer,replay.psql,p.ROOT).receipt()["recovery_continuity"]
        self.assertEqual(proof2["reissue_authorization"],auth[0])
        self.assertFalse(proof2["effect_authority"])
        # An additional cancellation cannot be covered by an earlier comment.
        newgap={**gap,"run_id":gap["run_id"]+2,"job_id":gap["job_id"]+2}
        later=m["consolidate_recovery_archives"]([gap,archived,newgap],auth)
        self.assertNotIn("reissue_authorization",later)
        self.assertEqual(later["archive_gaps"],[gap,newgap])
        print("LF_D07_CANCELLED_ARCHIVE_REISSUE_PG17 admission=PASS budget=VERIFIED_COUNT_PRESERVED historical_unknown=true effect_authority=false",flush=True)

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
