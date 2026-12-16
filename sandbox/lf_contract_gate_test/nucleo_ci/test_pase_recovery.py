"""Integration of ordinary PASE factory and native/PASE archive chain.
GitHub run metadata in this test is a transport fixture; SQL and pins are real.
"""
import hashlib
import io
import json
import pathlib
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

    def test_native_transient_read_burst_stays_in_existing_wait(self):
        wait=m["await_native_response"]
        code="NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:503"
        binding={"phase":"EVALUATE","dispatch_id":1,"execution_id":"fixture-parent"}
        for mode in ("recover","exhaust","permanent"):
            with self.subTest(mode=mode):
                clock=[0.0]
                calls=[]
                def sleep(seconds):
                    clock[0]+=seconds
                def comments():
                    calls.append(clock[0])
                    if mode=="permanent":
                        raise RuntimeError("NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:403")
                    if mode=="exhaust" or len(calls)<=3:
                        raise RuntimeError(code)
                    return [{"id":22}]
                receiver=SimpleNamespace(repo="fixture/repo",head_current=lambda:True,comments=comments)
                renewals=[]
                def collect(*args):
                    return [({"id":22},{"material":'{"verdict":"PASS"}',"material_sha256":"fixture"})]
                with patch.object(time,"monotonic",side_effect=lambda:clock[0]), patch.object(time,"sleep",side_effect=sleep), patch.dict(wait.__globals__,{
                    "verify_native_tracking_issue":lambda receiver:7,
                    "renew_native_wait_lease":lambda receiver,binding,ttl:renewals.append((binding,ttl)),
                    "collect_claim_responses":collect}):
                    args=(receiver,{"binding":binding},{"id":21},7,None,None,None,{"owner_rejections":[]},0,
                          {"windows":1,"window":12,"ttl":60,"wait_limit":None,"hard_limit":None})
                    if mode=="recover":
                        rb=wait(*args)
                        self.assertEqual(rb["response_comment_id"],22)
                        self.assertEqual(rb["request_comment_id"],21)
                        self.assertEqual(rb["material"],{"verdict":"PASS"})
                        self.assertEqual(len(calls),4)
                    elif mode=="exhaust":
                        with self.assertRaisesRegex(RuntimeError,code+":NONTERMINAL") as exc:
                            wait(*args)
                        self.assertFalse(exc.exception.wait_evidence["terminal_response_allowed"])
                        self.assertEqual(exc.exception.wait_evidence["repair_attempts_charged"],0)
                        self.assertGreater(exc.exception.wait_evidence["transport_bursts"],0)
                        self.assertEqual(exc.exception.wait_evidence["binding"],binding)
                        self.assertEqual(clock[0],12)
                    else:
                        with self.assertRaisesRegex(RuntimeError,":403") as exc:
                            wait(*args)
                        self.assertFalse(hasattr(exc.exception,"wait_evidence"))
                        self.assertEqual(len(calls),1)
                    self.assertEqual(renewals,[(binding,60)])
        print("LF_NATIVE_TRANSIENT_READ_WINDOW_PASS recovered=true bounded=true permanent_refused=true no_material_charge=true",flush=True)

    def test_external_incident_without_source_path_checkpoint_pg17(self):
        """Provider observation is a fixture; admission, pins and budget are real PG17."""
        consumer=p.load_consumer()
        head=subprocess.check_output(["git","rev-parse","HEAD"],cwd=p.ROOT,text=True).strip()
        identity={"repository":"fixture/recovery","branch":"fixture-recovery",
                  "pr_number":1,"tracking_issue":1}
        logical="sandbox/lf_contract_gate_test/nucleo_ci/test_pase_recovery.py"
        step={"step_id":"investigate_runtime","kind":"BUILD_CANDIDATE",
              "purpose":"Investigate runtime observation without an associated source",
              "criteria":["Preserve the existing cursor and budget"],
              "source_paths":[logical],"allowed_paths":[logical]}
        scope="PUBLIC_SOURCE_SANDBOX_NON_EFFECT"
        def template(policy):
            return consumer["_continuation"]("CONTINUE_CANONICAL_NEXT_CONTRACT","source","readback",
                       policy=policy,authorized_events=())
        with tempfile.TemporaryDirectory() as tmp:
            receiver,db=self.carrier(Path(tmp),str(uuid.uuid4().int%1000000000+1),head,identity)
            mandate=m["direct_mandate_identity"](receiver,{"scope":scope,"steps":[step]})
            eid="fixture-"+uuid.uuid4().hex
            init=m["admit_operation"](receiver,eid,"OP_FIXTURE_"+uuid.uuid4().hex.upper(),
                [step],template,{},scope,mandate)
            init.update(direct_mandate=mandate,prior_recovery=None,mandate_role="child",
                        local_parent_execution_id=eid)
            incident=m["recovery_incident"](mandate=mandate["mandate_sha256"],
                origin="fixture_runtime_observer",literal="RUNTIME_OBSERVATION_WITHOUT_SOURCE",
                artifact_sha256=hashlib.sha256(b"fixture runtime observation").hexdigest(),
                evidence_ref="fixture://runtime/observation",observations={"runtime_fact":"unresolved"})
            self.assertNotIn("source_path",incident["observations"])
            records=[]
            adapter=SimpleNamespace(
                verify_incident=lambda raw,scope:{"verified":True,"terminal":True,"incident":raw,
                                                  "head_sha":head,"production_write":False},
                inspect=lambda inc,key:{"key":key,"state":"UNKNOWN","dependencies_complete":False,
                                        "dependencies":[],"evidence_ref":inc["evidence_ref"]},
                record=records.append)
            before=m["recovery_attempts_readback"](receiver,eid,[])
            self.assertEqual(before,0)
            result=m["admitted_external_recovery"](receiver,eid,init,consumer,incident,adapter)
            self.assertEqual(result["state"],"NEEDS_MORE_EVIDENCE")
            self.assertNotIn("reservation",result)
            self.assertEqual(records,[result])
            rb=result["continuation_readback"]
            material=rb["material"]
            self.assertIsNone(material["source_path"])
            self.assertEqual(material["cursor"],step["step_id"])
            self.assertEqual(material["attempts_used"],before)
            self.assertFalse(material["dispatch_consumed"])
            self.assertFalse(material["terminal_response_allowed"])
            self.assertFalse(material["effect_authority"])
            self.assertEqual(m["recovery_attempts_readback"](receiver,eid,[]),before)
            pin=receiver.sql("""SELECT jsonb_build_object('sha256',pin_sha256,'payload',pin_payload,
                'verified',pin_sha256=private.lf_canonical_sha256_v1(pin_payload))
                FROM private.lf_execution_pins_v1 WHERE execution_id=:'eid'
                AND pin_key LIKE 'native-external-continuation:%';""",eid,"")
            self.assertEqual(pin,{"sha256":rb["pin_sha256"],"payload":material,"verified":True})
            state=receiver.sql("""SELECT jsonb_build_object('status',status,
                'cursor',private.lf_execution_cursor_v1(execution_id)->>'next_step')
                FROM public.lf_operation_execution WHERE execution_id=:'eid';""",eid,"")
            self.assertEqual(state,{"status":"IN_PROGRESS","cursor":step["step_id"]})
            again=m["admitted_external_recovery"](receiver,eid,init,consumer,incident,adapter)
            self.assertEqual(again["continuation_readback"],rb)
            self.assertEqual(m["recovery_attempts_readback"](receiver,eid,[]),before)
            print("LF_D07_NO_SOURCE_CHECKPOINT_PG17_PASS source_null=true cursor_preserved=true budget_preserved=true idempotent=true dispatch_not_consumed=true",flush=True)

    def test_repair_contract_instruction_reference_pg17(self):
        """Actual PG17 admission, CLAIM and append-only pin, with fixture transport."""
        consumer=p.load_consumer()
        head=subprocess.check_output(["git","rev-parse","HEAD"],cwd=p.ROOT,text=True).strip()
        identity={"repository":"fixture/recovery","branch":"fixture-recovery",
                  "pr_number":1,"tracking_issue":1}
        logical="sandbox/lf_contract_gate_test/nucleo_ci/test_pase_recovery.py"
        step={"step_id":"evaluate_runtime","kind":"EVALUATE","purpose":"Verify evidence",
              "criteria":["Verify evidence"],"source_paths":[logical]}
        scope="PUBLIC_SOURCE_SANDBOX_NON_EFFECT"
        def template(policy):
            return consumer["_continuation"]("CONTINUE_CANONICAL_NEXT_CONTRACT","source","readback",
                       policy=policy,authorized_events=())
        with tempfile.TemporaryDirectory() as tmp:
            receiver,db=self.carrier(Path(tmp),str(uuid.uuid4().int%1000000000+1),head,identity)
            mandate=m["direct_mandate_identity"](receiver,{"scope":scope,"steps":[step]})
            eid="fixture-"+uuid.uuid4().hex
            init=m["admit_operation"](receiver,eid,"OP_FIXTURE_"+uuid.uuid4().hex.upper(),
                [step],template,{},scope,mandate)
            offer=init["offer"]
            did=offer["offer"]["dispatch_id"]
            owner="native:fixture:"+receiver.run
            claimed=receiver.sql("SELECT public.lf_native_sandbox_claim_v1(:'eid',:'did'::bigint,:'offer',:'native_owner',:'claim_ref',240);",
                eid,step["step_id"],did=str(did),offer=offer["offer_sha256"],native_owner=owner,
                claim_ref="github://fixture/recovery/issues/comments/1")
            self.assertEqual(claimed["state"],"CLAIMED")
            binding={"execution_id":eid,"cursor_step":step["step_id"],"dispatch_id":did,
                     "contract_pin_sha256":claimed["contract_pin_sha256"],
                     "dispatch_claim_sha256":claimed["dispatch_claim_sha256"],
                     "lease_fence":claimed["dispatch_claim"]["lease_fence"],"repair_refusal_id":1}
            # Deliberately exceed the real column bound with a long instruction.
            # The transport refusal below is a fixture, not a native judgment.
            refusal={"refusal_id":1,"attempt_id":1,"code":"FIXTURE_REFUSAL"}
            contract={"instruction":("Conserva evidencia y revisión. "*1000),
                      "execution_id":eid,"step_id":step["step_id"],"refusal":refusal,
                      "original_contract_pin_sha256":binding["contract_pin_sha256"],
                      "effect_authority":False,"original_judgment":{"verdict":"BLOCKED"}}
            full_bytes=receiver.sql("SELECT to_jsonb(octet_length((:'value'::jsonb)::text));",
                eid,"",value=m["compact"](contract))
            self.assertGreater(full_bytes,24000)
            payload=m["repair_contract_pin_payload"](contract)
            key=m["repair_key"](binding)
            pinned=m["pin_repair"](receiver,binding,key,payload)
            self.assertEqual(pinned["payload"],payload)
            binding["repair_pin_sha256"]=pinned["sha256"]
            verify=m["verify_repair_request"]
            with patch.dict(verify.__globals__,{"repair_readback":lambda *_:refusal}):
                verify(receiver,binding,{"repair_contract":contract})
                with self.assertRaisesRegex(RuntimeError,"NATIVE_REPAIR_CONTRACT_PIN_REQUIRED"):
                    verify(receiver,binding,{"repair_contract":{**contract,"instruction":contract["instruction"]+" DRIFT"}})
                with self.assertRaisesRegex(RuntimeError,"NATIVE_REPAIR_CONTRACT_PIN_REQUIRED"):
                    verify(receiver,binding,{"repair_contract":{**contract,"original_judgment":{"verdict":"PASS"}}})
            stored_bytes=receiver.sql("SELECT to_jsonb(octet_length(pin_payload::text)) FROM private.lf_execution_pins_v1 WHERE execution_id=:'eid' AND pin_key=:'key';",eid,"",key=key)
            self.assertLess(stored_bytes,24000)
            self.assertTrue(m["repair_contract_pin_matches"](contract,contract))
            self.assertFalse(m["repair_contract_pin_matches"](payload,{**contract,"effect_authority":True}))
            print("LF_D07_REPAIR_PIN_REFERENCE_PG17_PASS original_bytes="+str(full_bytes)+" stored_bytes="+str(stored_bytes)+" drift_refused=true legacy_readable=true",flush=True)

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

    def test_train_rename_preserves_literal_mandate_and_exact_content(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            def git(*args):
                return subprocess.check_output(["git",*args],cwd=root,stderr=subprocess.STDOUT).decode().strip()
            git("init","-q")
            git("config","user.name","Fixture")
            git("config","user.email","fixture@example.invalid")
            old="supabase/migrations/20261201000000_lf_example.sql"
            new="supabase/migrations/20261202000000_lf_example.sql"
            (root/old).parent.mkdir(parents=True)
            (root/old).write_text("SELECT 1;\n")
            git("add",old)
            git("commit","-qm","original")
            git("mv",old,new)
            git("commit","-qm","chore(migrations): assign merge-train version")
            renamed=git("rev-parse","HEAD")
            record={"sha":renamed,"author":{"login":"lf-migration-train[bot]","id":338337340},
                    "commit":{"message":"chore(migrations): assign merge-train version",
                              "verification":{"verified":True}}}
            receiver=SimpleNamespace(head=renamed,repo="fixture/repo",branch="fixture",
                pr_number=1,issue=1,gh=lambda endpoint:record)
            steps=[{"step_id":"repair","kind":"BUILD_CANDIDATE","source_paths":[old],
                    "allowed_paths":[old],"governed_source_operation":"ACTUALIZACION_DB_LF"}]
            config={"scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT","steps":steps}
            prior=m["direct_mandate_identity"](receiver,config)
            effective=p.resolve_train_source_paths(receiver,root,steps)
            self.assertEqual(effective[0]["source_paths"],[new])
            self.assertEqual(effective[0]["allowed_paths"],[new])
            self.assertEqual(steps[0]["source_paths"],[old])
            self.assertEqual(m["direct_mandate_identity"](receiver,config),prior)
            record["commit"]["verification"]["verified"]=False
            with self.assertRaisesRegex(RuntimeError,"NATIVE_TRAIN_SOURCE_RENAME_UNVERIFIED"):
                p.resolve_train_source_paths(receiver,root,steps)
            record["commit"]["verification"]["verified"]=True
            (root/new).write_text("SELECT 2;\n")
            git("add",new)
            git("commit","-qm","material change")
            receiver.head=git("rev-parse","HEAD")
            # A later edit at the same authorized identity is a new
            # revision, not inherited approval. prepare_steps pins its bytes.
            self.assertEqual(p.resolve_train_source_paths(receiver,root,steps)[0]["source_paths"],[new])
            self.assertEqual(m["direct_mandate_identity"](receiver,config),prior)
            git("rm",new)
            git("commit","-qm","delete source")
            (root/new).parent.mkdir(parents=True,exist_ok=True)
            (root/new).write_text("SELECT 3;\n")
            git("add",new)
            git("commit","-qm","recreate source")
            receiver.head=git("rev-parse","HEAD")
            with self.assertRaisesRegex(RuntimeError,"NATIVE_TRAIN_SOURCE_RENAME_UNVERIFIED"):
                p.resolve_train_source_paths(receiver,root,steps)
            # Content changes during a rename are not authenticated R100.
            git("reset","--hard",renamed+"^")
            git("mv",old,new)
            (root/new).write_text("SELECT 4;\n")
            git("add",new)
            git("commit","-qm","chore(migrations): assign merge-train version")
            receiver.head=git("rev-parse","HEAD")
            with self.assertRaisesRegex(RuntimeError,"NATIVE_TRAIN_SOURCE_RENAME_UNVERIFIED"):
                p.resolve_train_source_paths(receiver,root,steps)
            print("LF_PASE_TRAIN_RENAME_PARITY_PASS mandate_preserved=true changed_rename_rejected=true later_revision_pinned=true recreation_rejected=true unverified_author_rejected=true",flush=True)

    def test_governed_replay_path_failure_proof_is_step_scoped(self):
        import ast
        source=Path(p.__file__).read_text()
        runner=(p.RUNTIME/"runner.py").read_text()
        def line(src,function,statement):
            node=next(n for n in ast.parse(src).body if isinstance(n,ast.FunctionDef) and n.name==function)
            return next(i for i in range(node.lineno,node.end_lineno+1)
                        if src.splitlines()[i-1].strip()==statement)
        runtime_stmt="eid,init,step=open_carrier(receiver,config,consumer)"
        open_stmt='m["prepare_steps"](receiver,ROOT,steps)'
        guard_stmt='require(p.is_relative_to(root.resolve()) and p.is_file() and not p.is_symlink(),"NATIVE_SOURCE_PATH_INVALID")'
        def frame(src,path,fn,stmt):
            return f'File "/fixture/{path}", line {line(src,fn,stmt)}, in {fn}\n    {stmt}\n'
        head="a"*40
        path="sandbox/lf_contract_gate_test/nucleo_ci/pase_recovery.py"
        trace=('##[group]Run set -euo pipefail\n'
            'python3 sandbox/lf_contract_gate_test/nucleo_ci/run_pg17.py --base "$LF_NUCLEO_BASE_SHA" --head "$LF_NUCLEO_HEAD_SHA"\n'
            '  LF_PASE_RECOVERY_ENABLED: true\n  LF_NUCLEO_HEAD_SHA: '+head+'\n##[endgroup]\n'
            'Traceback (most recent call last):\nFile "/fixture/run_pg17.py", line 1, in <module>\n'
            '    with runtime() as admitted_recovery:\nFile "/fixture/contextlib.py", line 1, in __enter__\n'
            +frame(source,path,"runtime",runtime_stmt)+frame(source,path,"open_carrier",open_stmt)
            +frame(runner,"sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner.py","prepare_steps",guard_stmt)
            +'RuntimeError: NATIVE_SOURCE_PATH_INVALID\n##[error]Process completed with exit code 1.\n'
            '##[group]Run regression fixture\nLF_RECOVERY_INCIDENT={}\n')
        check=m["pase_source_path_failure_before_admission"]
        self.assertTrue(check(source,runner,trace,head))
        self.assertFalse(check(source,runner,trace,"b"*40))
        self.assertFalse(check(source,runner,trace.replace("RuntimeError: NATIVE_SOURCE_PATH_INVALID","RuntimeError: UNKNOWN"),head))
        self.assertFalse(check(source,runner,trace.replace("Traceback (most recent call last):","NATIVE_PG17_ADMISSION_OPEN={}\nTraceback (most recent call last):"),head))
        self.assertFalse(check(source,runner,trace.replace("in prepare_steps","in admit_operation"),head))
        self.assertFalse(check(source,runner,"missing receipt",head))
        print("LF_PASE_PRE_ADMISSION_PATH_FAILURE_PROOF_PASS exact_trace=true later_fixture_ignored=true post_admission_rejected=true",flush=True)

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
            port=p.Factory(second,eid,init,step,consumer,replay.psql,output,root)
            three=repair(db2,port,"SELECT wrong_c FROM (VALUES (9)) AS declared(required_c);\n","REVALIDATED")
            self.assertEqual(three["reservation"]["attempts_used"],3)
            self.assertTrue(port.adapter.continued)
            self.assertEqual(three["revalidation"]["outcome"],"PASS")
            fourth=repair(db2,port,"SELECT wrong_d FROM (VALUES (10)) AS declared(required_d);\n","BUDGET_EXHAUSTED")
            self.assertEqual(fourth["budget"]["remaining"],0)
            self.assertNotIn("reservation",fourth)
            self.assertIsNone(port.adapter.applied)
            self.assertEqual(m["recovery_attempts_readback"](second,eid,[]),3)
            handoff=fourth["continuation_readback"]
            self.assertEqual(handoff["material"]["cursor"],step["step_id"])
            self.assertEqual(handoff["material"]["attempts_used"],3)
            self.assertFalse(handoff["material"]["dispatch_consumed"])
            self.assertFalse(handoff["material"]["terminal_response_allowed"])
            archived=port.receipt()
            self.assertEqual(archived["pending_continuation"],handoff)
            self.assertEqual(archived["pending_causal_graph"],fourth["causal_graph"])
            archive_run,archive_meta,archive_bytes=self.archive(archived,"pase",second)
            archive_run["conclusion"]="failure"
            recovered=helper["read_recovery_archive"](archive_bytes,archive_meta,archive_run,target_mandate)
            self.assertEqual(recovered["pending_continuation"],handoff)
            # Admit a fresh carrier on the same mandate, with the actual prior
            # pin and actual open offer. Read-only delivery must not consume it.
            third,db3=self.carrier(root,str(base_run+2),head,target_identity)
            third.gh=target_gh;third.comments=lambda:list(rows)
            eid3="fixture-"+uuid.uuid4().hex
            init3=m["admit_operation"](third,eid3,"OP_FIXTURE_"+uuid.uuid4().hex.upper(),
                [step],template,{},scope,target_mandate,program=program2)
            m["bind_prior_recovery"](third,eid3,target_mandate,recovered)
            resumed=m["read_pending_recovery_route"](third,eid3,target_mandate,recovered,init3["offer"])
            self.assertEqual(resumed["state"],"CURRENT_OFFER_RECONCILED_NOT_CONSUMED")
            self.assertEqual(resumed["cursor"],step["step_id"])
            self.assertFalse(resumed["dispatch_consumed"])
            self.assertEqual(m["recovery_attempts_readback"](third,eid3,[]),3)
            with self.assertRaisesRegex(RuntimeError,"NATIVE_CONTINUATION_SUCCESSOR_CURSOR_UNVERIFIED"):
                m["read_pending_recovery_route"](third,eid3,target_mandate,recovered,
                    {**init3["offer"],"offer_sha256":"f"*64})
            print("LF_D07_PENDING_CONTINUITY_PIN_READBACK_PASS same_cursor=true no_budget_reset=true dispatch_not_claimed=true",flush=True)
            final=archived["recovery_continuity"]
            self.assertEqual(final["attempts_used"],3)
            self.assertEqual(final["ledger_readback"]["inherited_attempts_used"],2)
            self.assertEqual(final["prior_archive_digest"],art["digest"])
            self.assertFalse(final["historical_approvals_transfer"])
            # Actual read-only PASE event cannot skip program admission.
            with self.assertRaisesRegex(RuntimeError,"PASE_PROGRAM_SUCCESSOR_ADMISSION_ROUTE_REQUIRED"):
                p.open_carrier(second,target_cfg,consumer)
            print("LF_PROGRAM_D07_EXTERNAL_PASE_PG17=2_INHERITED; THIRD_REVALIDATED; FOURTH_REFUSED; UNIQUE_ADMISSION_FIXTURE; NO_GLOBAL_CLOSURE",flush=True)


    def test_pase_readonly_evaluation_admission(self):
        """Real PG17 admission; evaluate source only, never construct or write."""
        head=subprocess.check_output(["git","rev-parse","HEAD"],cwd=p.ROOT,text=True).strip()
        logical="supabase/migrations/20261210030000_lf_harness_lifecycle_generic_v1.sql"
        step={"step_id":"evaluate_pase_exit","kind":"EVALUATE","purpose":"Verify source without effects",
              "criteria":["Verify read-only source"],"source_paths":[logical],
              "governed_source_operation":"ACTUALIZACION_DB_LF"}
        cfg={"scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT","steps":[step]}
        p.validate_pase_step(step)
        for invalid in ({**step,"allowed_paths":[logical]},
                        {**step,"repair_candidate":{"source_path":logical}},
                        {**step,"source_paths":["outside.sql"]},
                        {**step,"source_paths":[]},
                        {**step,"source_paths":[logical,logical]}):
            with self.assertRaisesRegex(RuntimeError,"NATIVE_EVALUATION_WRITE_SCOPE_FORBIDDEN"):
                p.validate_pase_step(invalid)
        p.validate_pase_step({**step,"kind":"BUILD_CANDIDATE","allowed_paths":[logical]})
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            receiver,_=self.carrier(root,str(uuid.uuid4().int%1000000000+1),head,
                {"repository":"fixture/recovery","branch":"fixture-eval","pr_number":1,"tracking_issue":1})
            consumer=p.load_consumer()
            # Only the historical GitHub transport is a fixture; real SQL admission.
            with patch.dict(m,{"previous_recovery_receipt":lambda *a:None}):
                eid,init,effective=p.open_carrier(receiver,cfg,consumer)
            self.assertEqual(effective["kind"],"EVALUATE")
            self.assertFalse(effective.get("allowed_paths"))
            self.assertEqual(init["offer"]["state"],"OPEN")
            factory=p.Factory(receiver,eid,init,effective,consumer,replay.psql,root,root)
            self.assertIsNone(factory("unused",root/logical,None))
            self.assertIsNone(factory.adapter)
            receipt=factory.receipt()
            self.assertEqual(receipt["exit_gate"]["reason"],"PASE_OPEN_NATIVE_CONTRACT_NOT_CONSUMED")
            self.assertIsNone(receipt["candidate"])
            self.assertFalse(receipt["effect_authority"])
            self.assertEqual(receipt["recovery_continuity"]["attempts_used"],0)
            print("LF_PASE_READONLY_EVALUATE_ADMISSION_PG17_PASS no_candidate=true",flush=True)

    def test_pase_open_exit_reconciles_fresh_pg17_offer(self):
        """Real PG17 state/pins; archived transport fixture; no native activation claim."""
        consumer=p.load_consumer()
        helper=runpy.run_path(str(p.RUNTIME/"native_response.py"))
        head=subprocess.check_output(["git","rev-parse","HEAD"],cwd=p.ROOT,text=True).strip()
        identity={"repository":"fixture/recovery","branch":"fixture-recovery","pr_number":1,"tracking_issue":1}
        logical="supabase/migrations/20261216000000_lf_recovery_probe.sql"
        step={"step_id":"repair_migration","kind":"BUILD_CANDIDATE","purpose":"Qualify source repair",
              "criteria":["Verify source"],"source_paths":[logical],"allowed_paths":[logical],
              "governed_source_operation":"ACTUALIZACION_DB_LF"}
        scope="PUBLIC_SOURCE_SANDBOX_NON_EFFECT"
        def template(policy):
            return consumer["_continuation"]("CONTINUE_CANONICAL_NEXT_CONTRACT","source","readback",
                                             policy=policy,authorized_events=())
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp); base_run=uuid.uuid4().int%1000000000+1
            first,db=self.carrier(root,str(base_run),head,identity)
            mandate=m["direct_mandate_identity"](first,{"scope":scope,"steps":[step]})
            eid="fixture-"+uuid.uuid4().hex
            init=m["admit_operation"](first,eid,"OP_FIXTURE_"+uuid.uuid4().hex.upper(),
                [step],template,{},scope,mandate)
            init.update(direct_mandate=mandate,prior_recovery=None,mandate_role="child",local_parent_execution_id=eid)
            factory=p.Factory(first,eid,init,step,consumer,replay.psql,root,root)
            receipt=factory.receipt()
            self.assertEqual(receipt["exit_gate"]["reason"],"PASE_OPEN_NATIVE_CONTRACT_NOT_CONSUMED")
            self.assertIsNone(receipt.get("candidate"))
            run,artifact,raw=self.archive(receipt,"pase",first)
            prior=helper["read_recovery_archive"](raw,artifact,run,mandate)
            pending=prior["pending_pase_exit"]
            self.assertEqual(pending["material"]["cursor"],step["step_id"])
            self.assertEqual(pending["material"]["attempts_used"],0)
            self.assertFalse(pending["material"]["dispatch_consumed"])
            self.assertFalse(pending["material"]["durable_resume_attested"])
            drift=json.loads(json.dumps(receipt))
            drift["exit_gate"]["canonical_readback"]["execution"]["lease"]["held"]=True
            drift["exit_gate"]["canonical_readback"]["offer"]["offer"]["run_id"]="foreign"
            bad_run,bad_artifact,bad_raw=self.archive(drift,"pase",first)
            with self.assertRaises(ValueError) as exc:
                helper["read_recovery_archive"](bad_raw,bad_artifact,bad_run,mandate)
            self.assertIn("execution.lease.held",str(exc.exception))
            self.assertIn("offer.offer.run_id",str(exc.exception))
            self.assertIn("offer.offer_sha256",str(exc.exception))
            second,_=self.carrier(root,str(base_run+1),head,identity)
            eid2="fixture-"+uuid.uuid4().hex
            init2=m["admit_operation"](second,eid2,"OP_FIXTURE_"+uuid.uuid4().hex.upper(),
                [step],template,{},scope,mandate)
            m["bind_prior_recovery"](second,eid2,mandate,prior)
            resumed=m["read_pending_recovery_route"](second,eid2,mandate,prior,init2["offer"])
            self.assertEqual(resumed["kind"],"PASE_OPEN_EXIT")
            self.assertEqual(resumed["state"],"CURRENT_OFFER_RECONCILED_NOT_CONSUMED")
            self.assertEqual(resumed["execution_id"],eid2)
            self.assertEqual(resumed["offer_sha256"],init2["offer"]["offer_sha256"])
            self.assertNotEqual(resumed["offer_sha256"],pending["material"]["offer_sha256"])
            self.assertFalse(resumed["dispatch_consumed"])
            self.assertFalse(resumed["native_executor_activation_attested"])
            self.assertEqual(m["recovery_attempts_readback"](second,eid2,[]),0)
            with self.assertRaisesRegex(RuntimeError,"NATIVE_CONTINUATION_CHECKPOINT_UNVERIFIED"):
                m["read_pending_recovery_route"](second,eid2,{**mandate,"mandate_sha256":"f"*64},
                                                prior,init2["offer"])
            print("LF_D06_D07_PASE_OPEN_EXIT_PG17_PASS accumulated_defects=true fresh_offer=true budget_preserved=true consumed=false transport_fixture=true",flush=True)

    def test_native_pending_wait_archive_reenters_fresh_pg17_offer(self):
        """Actual two-carrier PG17 admission/pin readback; GitHub transport fixture."""
        consumer=p.load_consumer()
        helper=runpy.run_path(str(p.RUNTIME/"native_response.py"))
        head=subprocess.check_output(["git","rev-parse","HEAD"],cwd=p.ROOT,text=True).strip()
        identity={"repository":"fixture/recovery","branch":"fixture-recovery","pr_number":1,"tracking_issue":1}
        step={"step_id":"evaluate_wait","kind":"EVALUATE","purpose":"Verify wait recovery",
              "criteria":["Verify fresh offer"],"source_paths":["sandbox/lf_contract_gate_test/nucleo_ci/test_pase_recovery.py"]}
        scope="PUBLIC_SOURCE_SANDBOX_NON_EFFECT"
        def template(policy):
            return consumer["_continuation"]("CONTINUE_CANONICAL_NEXT_CONTRACT","source","readback",
                       policy=policy,authorized_events=())
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp); base_run=uuid.uuid4().int%1000000000+1
            first,_=self.carrier(root,str(base_run),head,identity)
            mandate=m["direct_mandate_identity"](first,{"scope":scope,"steps":[step]})
            eid="fixture-"+uuid.uuid4().hex
            init=m["admit_operation"](first,eid,"OP_FIXTURE_"+uuid.uuid4().hex.upper(),
                [step],template,{},scope,mandate)
            init.update(direct_mandate=mandate,prior_recovery=None,mandate_role="child",local_parent_execution_id=eid)
            offer=init["offer"]
            binding={"execution_id":eid,"cursor_step":step["step_id"],"phase":"CLAIM",
                     "run_id":first.run,"head_sha":head,"event_sha":head,
                     "dispatch_id":offer["offer"]["dispatch_id"],"offer_sha256":offer["offer_sha256"],
                     "mandate_sha256":mandate["mandate_sha256"],"pr_number":1,"tracking_issue":1,
                     "parent_execution_id":eid}
            reason="NATIVE_RESPONSE_TIMEOUT_NONTERMINAL"
            receipt=m["failure_checkpoint"](first,eid,[],offer,reason)
            receipt["recovery_continuity"]=m["recovery_continuity_checkpoint"](first,eid,[],None,init)
            receipt["wait_readback"]={"binding":binding,"request_comment_id":10,
                "repair_attempts_charged":0,"terminal_response_allowed":False,"effect_authority":False}
            prefix="LF_NATIVE_DISPATCH_REQUEST_V1\n"
            issue_url="https://api.github.com/repos/fixture/recovery/issues/1"
            rows=[{"id":10,"user":{"login":"github-actions[bot]"},"issue_url":issue_url,
                "body":prefix+m["compact"]({"binding":binding,"sandbox":True,"effect_authority":False})}]
            def gh(path,*args):
                if path=="repos/fixture/recovery": return {"owner":{"id":7}}
                if path=="repos/fixture/recovery/issues/1": return {"number":1,"state":"open","user":{"id":7}}
                if path.startswith("repos/fixture/recovery/issues/comments/"):
                    return next(x for x in rows if x["id"]==int(path.rsplit("/",1)[-1]))
                if path=="repos/fixture/recovery/issues/1/comments":
                    row={"id":11,"user":{"login":"github-actions[bot]"},"issue_url":issue_url,"body":args[-1][5:]}
                    rows.append(row)
                    return row
                raise AssertionError(path)
            first.gh=gh;first.comments=lambda:list(rows);first.REQUEST=prefix
            path=root/"receipt.json";path.write_text(m["compact"](receipt)+"\n",encoding="utf-8")
            handoff=m["publish_pending_wait_continuation"](first,receipt,path,mandate)
            run,artifact,raw=self.archive(receipt,"native",first);run["conclusion"]="failure"
            prior=helper["read_recovery_archive"](raw,artifact,run,mandate)
            self.assertEqual(prior["pending_wait_handoff"],handoff)
            drift=json.loads(json.dumps(receipt));drift["reason"]="DRIFT"
            with self.assertRaisesRegex(ValueError,"NATIVE_PENDING_WAIT_ARCHIVE_UNVERIFIED"):
                helper["read_pending_wait_archive"](drift,run,mandate)
            second,_=self.carrier(root,str(base_run+1),head,identity);second.gh=gh
            eid2="fixture-"+uuid.uuid4().hex
            init2=m["admit_operation"](second,eid2,"OP_FIXTURE_"+uuid.uuid4().hex.upper(),
                [step],template,{},scope,mandate)
            m["bind_prior_recovery"](second,eid2,mandate,prior)
            self.assertIsNone(m["read_pending_recovery_route"](second,eid2,mandate,prior,init2["offer"],
                local_parent="other-parent"))
            resumed=m["read_pending_recovery_route"](second,eid2,mandate,prior,init2["offer"],local_parent=eid2)
            self.assertEqual(resumed["state"],"CURRENT_OFFER_RECONCILED_NOT_CONSUMED")
            self.assertEqual(resumed["kind"],"NATIVE_RESPONSE_WAIT")
            self.assertEqual(resumed["prior_phase"],"CLAIM")
            self.assertEqual(resumed["execution_id"],eid2)
            self.assertEqual(resumed["prior_run_id"],first.run)
            self.assertEqual(resumed["offer_sha256"],init2["offer"]["offer_sha256"])
            self.assertFalse(resumed["dispatch_consumed"])
            self.assertFalse(resumed["native_executor_activation_attested"])
            self.assertEqual(m["recovery_attempts_readback"](second,eid2,[]),0)
            self.assertEqual(len(rows),2)
            with self.assertRaisesRegex(RuntimeError,"NATIVE_CONTINUATION_SUCCESSOR_CURSOR_UNVERIFIED"):
                m["read_pending_recovery_route"](second,eid2,mandate,prior,
                    {**init2["offer"],"offer_sha256":"f"*64},local_parent=eid2)
            rows[1]["issue_url"]="https://api.github.com/repos/fixture/recovery/issues/9"
            with self.assertRaisesRegex(RuntimeError,"NATIVE_PENDING_WAIT_TRANSPORT_UNVERIFIED"):
                m["read_pending_recovery_route"](second,eid2,mandate,prior,init2["offer"],local_parent=eid2)
            print("LF_NATIVE_PENDING_WAIT_SUCCESSOR_PG17_PASS fresh_offer=true prior_pin=true wrong_parent_refused=true foreign_transport_refused=true no_activation_claim=true",flush=True)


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

    def test_guard_operand_capture_real_pg17(self):
        head=subprocess.check_output(["git","rev-parse","HEAD"],cwd=p.ROOT,text=True).strip()
        identity={"repository":"fixture/recovery","branch":"fixture-recovery",
                  "pr_number":1,"tracking_issue":1}
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            receiver,db=self.carrier(root,str(uuid.uuid4().int%1000000000+1),head,identity)
            source="""BEGIN;
DO $fixture$
DECLARE expected0 text:='before'; actual0 text; ok0 boolean:=true;
BEGIN
 actual0:='after';
 IF actual0 IS DISTINCT FROM expected0
 OR ok0 IS DISTINCT FROM true
 OR EXISTS(SELECT 1 WHERE false)
 THEN RAISE EXCEPTION 'FIXTURE_GUARD_MISMATCH' USING DETAIL='exact';
 END IF;
END $fixture$;
COMMIT;
"""
            path=root/"fixture.sql";path.write_text(source)
            result,record=replay.replay_governed_migration(db,path,source,source_root=root)
            self.assertNotEqual(result.returncode,0)
            node=record["causal_graph"]["nodes"]["condition:operands"]
            rb=node["operand_readback"]
            self.assertEqual(rb["status"],"OBSERVED")
            self.assertEqual(rb["unobserved_terms"],[2])
            self.assertEqual([r["state"] for r in rb["operands"]],["FAILED","SATISFIED"])
            self.assertNotEqual(rb["operands"][0]["left_sha256"],rb["operands"][0]["right_sha256"])
            self.assertEqual(rb["operands"][1]["left_sha256"],rb["operands"][1]["right_sha256"])
            self.assertTrue(rb["operands"][0]["left_sources"])
            self.assertFalse(record["causal_graph"]["root_cause_verified"])
            self.assertNotIn("reservation",record)
            observed=m["observed_process_failure"](result.stderr)
            prior=source.replace("actual0:='after';","actual0:='before';")
            plan=replay.historical_assignment_intervention(source,prior,rb)
            self.assertIsNotNone(plan)
            self.assertIsNone(replay.historical_assignment_intervention(
                source,prior.replace("expected0 text:='before'","expected0 text:='after'"),rb))
            self.assertIsNone(replay.historical_assignment_intervention(
                source,source.replace("actual0 IS DISTINCT FROM expected0","actual0 IS NOT DISTINCT FROM expected0"),rb))
            experiment=replay.run_assignment_counterfactual(db,source,observed,plan,replay.psql,m["observed_process_failure"])
            self.assertEqual(experiment["status"],"CAUSAL_BOUNDARY_OBSERVED")
            self.assertTrue(experiment["causal_boundary_verified"])
            self.assertFalse(experiment["root_cause_verified"])
            self.assertFalse(experiment["acceptance_revalidated"])
            print("LF_D07_HISTORICAL_ASSIGNMENT_PG17_PASS control_reproduced=true local_intervention=true guard_unchanged=true acceptance_not_claimed=true",flush=True)
            self.assertIsNone(replay.guarded_value_capture(source.replace("COMMIT;","COMMIT; SELECT 1;"),observed))
            self.assertIsNone(replay.guarded_value_capture(source.replace("actual0 IS DISTINCT FROM expected0","lower(actual0) IS DISTINCT FROM expected0").replace("ok0 IS DISTINCT FROM true","false"),observed))
            self.assertIsNone(replay.guarded_value_capture(source.replace("BEGIN;","SELECT 1;"),observed))
            print("LF_D07_GUARD_OPERANDS_PG17_PASS failed_and_satisfied=true unsupported_unknown=true producer_candidates=true no_root_claim=true no_repair_charge=true",flush=True)

    def test_history_comparison_exact_pr_and_terminal_step(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            def git(*args):
                return subprocess.check_output(["git",*args],cwd=root,stderr=subprocess.STDOUT).decode().strip()
            git("init","-q")
            git("config","user.name","Fixture")
            git("config","user.email","fixture@example.invalid")
            old_path="supabase/migrations/20261201000000_lf_history_probe.sql"
            path="supabase/migrations/20261202000000_lf_history_probe.sql"
            (root/old_path).parent.mkdir(parents=True)
            sql="BEGIN; SELECT 1; COMMIT;\n"
            (root/old_path).write_text(sql)
            git("add",old_path); git("commit","-qm","baseline")
            old=git("rev-parse","HEAD")
            git("mv",old_path,path); git("commit","-qm","retimestamp")
            head=git("rev-parse","HEAD")
            run={"id":11,"head_sha":old,"status":"completed","conclusion":"success",
                 "run_attempt":1,"event":"pull_request","head_branch":"fixture",
                 "head_repository":{"full_name":"fixture/repo"},"pull_requests":[{"number":7}],
                 "path":".github/workflows/pase.yml"}
            job={"id":21,"run_id":11,"head_sha":old,"name":"PASE","status":"completed",
                 "conclusion":"success","steps":[{"name":"Run authenticated governed migration replay",
                                                 "status":"completed","conclusion":"success"}]}
            calls=[]
            def gh(endpoint):
                calls.append(endpoint)
                if "/workflows/" in endpoint:
                    return {"workflow_runs":[dict(run,id=12,pull_requests=[{"number":8}]),run]}
                self.assertIn("/runs/11/attempts/1/jobs",endpoint)
                return {"total_count":1,"jobs":[job]}
            receiver=SimpleNamespace(head=head,repo="fixture/repo",branch="fixture",run="13",pr_number=7,gh=gh)
            old_log=('##[group]Run set -euo pipefail\n'
                'python3 sandbox/lf_contract_gate_test/nucleo_ci/run_pg17.py --base "$LF_NUCLEO_BASE_SHA" --head "$LF_NUCLEO_HEAD_SHA"\n'
                '  LF_NUCLEO_HEAD_SHA: '+old+'\n##[endgroup]\n'
                'NUCLEO_CI_REPLAY 20261130000000_lf_unrelated_before.sql\n'
                'NOTICE: FIXTURE_BINDING contract='+"d"*64+' count=8\n'
                'NUCLEO_CI_REPLAY '+pathlib.PurePosixPath(old_path).name+'\n'
                'NOTICE: FIXTURE_BINDING contract='+"a"*64+' count=2\n'
                'NUCLEO_CI_REPLAY 20261203000000_lf_unrelated_after.sql\n'
                'NOTICE: FIXTURE_BINDING contract='+"e"*64+' count=9\n'
                '##[group]Run unrelated regression\nNOTICE: FIXTURE_BINDING contract='+"c"*64+'\n').encode()
            current='NOTICE: FIXTURE_BINDING contract='+"b"*64+' count=2\n'
            rb=replay.source_history_readback(receiver,root,path,sql,current,lambda r,j:old_log)
            self.assertEqual(rb["status"],"VERIFIED_BASELINE")
            self.assertEqual(rb["baseline"]["run_id"],11)
            self.assertEqual(rb["baseline"]["source_path"],old_path)
            self.assertTrue(rb["path_changed"])
            self.assertTrue(rb["source_bytes_equal"])
            changes={x["field"]:x for x in rb["notice_comparison"]}
            self.assertTrue(changes["contract"]["changed"])
            self.assertFalse(changes["count"]["changed"])
            self.assertFalse(rb["root_cause_verified"])
            self.assertFalse(rb["historical_approval_transfer"])
            bad=replay.source_history_readback(receiver,root,path,sql,current,
                lambda r,j:old_log.replace(old.encode(),head.encode()))
            self.assertNotEqual(bad["status"],"VERIFIED_BASELINE")
            bad=replay.source_history_readback(receiver,root,path,sql,current,
                lambda r,j:old_log.replace(b"NUCLEO_CI_REPLAY ",b"NOT_REPLAYED "))
            self.assertNotEqual(bad["status"],"VERIFIED_BASELINE")
            job["steps"][0]["conclusion"]="skipped"
            bad=replay.source_history_readback(receiver,root,path,sql,current,lambda r,j:old_log)
            self.assertNotEqual(bad["status"],"VERIFIED_BASELINE")
            self.assertEqual(replay.stable_notice_fields("NOTICE: FIXTURE_BINDING count=1\nNOTICE: FIXTURE_BINDING count=2\n"),{})
            print("LF_D07_HISTORY_READBACK_PASS exact_pr=true exact_terminal_step=true renamed_source_comparison=true conflicting_values_rejected=true no_authority_transfer=true transport_fixture=true",flush=True)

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
        self.assertEqual(result["stop_readback"]["stop_reason"]["next_action"],"RECOVER_AUTHORIZED_BUDGET_DISPOSITION")
        self.assertFalse(result["stop_readback"]["terminal_response_allowed"])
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
        reissued=m["consolidate_recovery_archives"]([gap,archived],reissues=auth)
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
        later=m["consolidate_recovery_archives"]([gap,archived,newgap],reissues=auth)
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
