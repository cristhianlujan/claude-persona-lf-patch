"""Regression of the actual isolated runner exit predicate, not a native attestation."""
import copy
import json
import runpy
import unittest
from pathlib import Path

m=runpy.run_path(str(Path(__file__).with_name("runner.py")))
check=m["terminal_readback"]
# Staged-program successor admission runs in this same CI step.
_program_tests=runpy.run_path(str(Path(__file__).with_name("test_program_continuity.py")))
ProgramAdmission=_program_tests["ProgramAdmission"]
ProgramRunnerBinding=_program_tests["RunnerBinding"]
import sys
# PASE loads this test with runpy; resolve the sibling by its exact directory.
_sibling_dir=str(Path(__file__).resolve().parent)
sys.path.insert(0,_sibling_dir)
try:
    CompositionCandidate=runpy.run_path(str(Path(__file__).with_name("test_composition_c_candidate.py")))["CompositionCandidate"]
finally:
    sys.path.pop(0)
checkpoint=m["failure_checkpoint"]

class CIRecoveryBoundary(unittest.TestCase):
    def test_pre_admission_observation(self):
        from types import SimpleNamespace
        from contextlib import redirect_stdout
        from io import StringIO
        import hashlib
        receiver=SimpleNamespace(repo="fixture/repo")
        run=dict(id=42,head_sha="a"*40,status="completed",run_attempt=1)
        job=dict(id=7,run_id=42,head_sha=run["head_sha"],status="completed",conclusion="failure")
        log=b"RuntimeError: NATIVE_SOURCE_WORKTREE_MISMATCH\n"
        with redirect_stdout(StringIO()) as out:
            result=m["observe_bootstrap_failure"](receiver,run,job,log)
        self.assertEqual(json.loads(out.getvalue().split("=",1)[1]),result)
        self.assertEqual(result["incident"]["artifact_sha256"],hashlib.sha256(log).hexdigest())
        self.assertEqual(result["incident"]["literal"],"NATIVE_SOURCE_WORKTREE_MISMATCH")
        self.assertEqual(result["state"],"NEEDS_MORE_EVIDENCE")
        self.assertNotIn("budget",result)
        self.assertFalse(result["authority_verified"])
        for change in (dict(run_id=43),dict(head_sha="b"*40),dict(run_attempt=2),dict(status="queued")):
            with self.assertRaisesRegex(RuntimeError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
                m["observe_bootstrap_failure"](receiver,run,{**job,**change},log)

    def test_knowledge_readback(self):
        from types import SimpleNamespace
        helper=Path(__file__).resolve().parents[2]/"transversal_assets/d07_ci_repair_order.py"
        lookup=runpy.run_path(str(helper))["lookup_ci_knowledge"]
        def read(rows):
            def sql(query,eid,step,**params):
                if isinstance(rows,Exception):
                    raise rows
                self.assertEqual(json.loads(params["diagnostics"])["codes"],["ERR"])
                return rows
            return lookup(SimpleNamespace(sql=sql),"exec","step",["ERR","ERR"],"R2_NO_VE")
        self.assertEqual(read([])["status"],"NO_MATCH")
        for invalid in (None,{},[{}],RuntimeError("unavailable")):
            with self.assertRaisesRegex(RuntimeError,"DEPENDENCIES_D07_EKB_LOOKUP_FAILED"):
                read(invalid)
        with self.assertRaisesRegex(ValueError,"API_DATA_CONTRACT_D07_CI_DIAGNOSTICS_REQUIRED"):
            lookup(None,"exec","step",["ERR"],None)



class ClosedForeignMandateArchive(unittest.TestCase):
    def test_distinct_closed_only(self):
        import hashlib
        import io
        import zipfile
        helper=runpy.run_path(str(Path(__file__).with_name("native_response.py")))
        canonical=lambda x:json.dumps(x,ensure_ascii=False,sort_keys=True,separators=(",",":"))
        sha=lambda s:hashlib.sha256(s).hexdigest()
        source={"repository":"fixture/repo","branch":"candidate","pr_number":1,"tracking_issue":2,
                "scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT","mandate_sha256":"a"*64}
        target={**source,"mandate_sha256":"b"*64}
        run={"id":42,"head_sha":"c"*40,"status":"completed","run_attempt":1,"event":"pull_request",
             "head_repository":{"full_name":source["repository"]},"head_branch":source["branch"],
             "pull_requests":[{"number":1}],"conclusion":"failure"}
        job={"name":"LF Harness isolated active native issue receiver","status":"completed",
             "conclusion":"success","head_sha":run["head_sha"],"run_id":42}
        proof={"mandate":source,"scope":source["scope"],"source_head_sha":run["head_sha"],"source_run_id":"42",
               "effect_authority":False,"historical_approvals_transfer":False,"attempts_used":0,
               "last_failures":{},"local_parent_execution_id":"root","prior_archive_digest":None,
               "parent_readback":{"execution_id":"root","scope":source,"request_sha256":"d"*64,
                                  "operation_revision_sha256":"e"*64},
               "ledger_readback":{"scope_count":1,"scope_execution_ids":["root"],"total":0,"verified":0,
                                  "attempts_used":0,"rejudges":0,"inherited_attempts_used":0}}
        gate={"state":"TERMINAL_READBACK_VERIFIED","scope":"PINNED_SANDBOX_MANDATE_ONLY",
              "next_action":"RETURN_VERIFIED_SANDBOX_MANDATE_RECEIPT","parent_completion_attested":True,
              "terminal_response_allowed":False,"effect_authority":False,"next_cursor":None,
              "open_dispatches":0,"lease_held":False,"execution_id":"root","contracts_consumed":1}
        receipt={"state":"LOCAL_PG17_NATIVE_OPERATION_COMPLETED","execution_id":"root","head_sha":run["head_sha"],
                 "run_id":"42","effect_authority":False,"production_write":False,"paid_model_api_calls":0,
                 "recovery_continuity":proof,"exit_gate":gate,
                 "final":{"execution":{"execution_id":"root","status":"COMPLETED","state":"COMPLETED",
                     "closed_state":"COMPLETED","resumable":False,"lease":{"held":False},
                     "continuation":{"decision":"NOT_CONTINUABLE"},"steps_clean":1,"steps_total":1}}}
        def pack(data,*,alter_handoff=False):
            original=copy.deepcopy(data)
            material={"receipt_sha256":sha((canonical(original)+"\n").encode()),"local_mandate":source,
                      "execution_id":"root","head_sha":run["head_sha"],"run_id":"42","scope":gate["scope"],
                      "next_action":gate["next_action"],"contracts_consumed":1,"parent_completion_attested":True,
                      "global_completion_attested":False,"effect_authority":False}
            body="LF_NATIVE_EXIT_CONTINUATION_V1\n"+canonical(material)
            original["continuation_handoff"]={"state":"DELIVERED_NOT_CONSUMED","comment_id":3,
                      "material":material,"body_sha256":"0"*64 if alter_handoff else sha(body.encode())}
            buf=io.BytesIO()
            with zipfile.ZipFile(buf,"w") as z:
                z.writestr("native-issue-dispatch-receipt.json",canonical(original))
            archive=buf.getvalue()
            return archive,{"id":4,"digest":"sha256:"+sha(archive),"expired":False,
                     "name":"lf-native-issue-receiver-receipt","workflow_run":{"id":42,"head_sha":run["head_sha"]}}
        check=helper["read_closed_foreign_mandate_archive"]
        b,a=pack(receipt)
        out=check(b,a,run,job,target)
        self.assertEqual(out["disposition"],"CLOSED_DISTINCT_MANDATE_NOT_INHERITED")
        self.assertFalse(out["historical_approvals_transfer"])
        self.assertNotIn("proof",out)
        self.assertNotIn("attempts_used",out)
        for change in ({"open_dispatches":1},{"lease_held":True},{"next_cursor":"pending"},
                       {"parent_completion_attested":False},{"scope":"LOCAL_PINNED_OPERATION_ONLY"}):
            bad=copy.deepcopy(receipt);bad["exit_gate"].update(change)
            with self.assertRaisesRegex(ValueError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
                check(*pack(bad),run,job,target)
        for bad in ({**target,"tracking_issue":99},source):
            with self.assertRaisesRegex(ValueError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
                check(b,a,run,job,bad)
        for change in ({"conclusion":"failure"},{"head_sha":"f"*40}):
            with self.assertRaisesRegex(ValueError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
                check(b,a,run,{**job,**change},target)
        for change in ({"prior_archive_digest":"sha256:"+"f"*64},{"program_binding":{"stage_id":"a"}}):
            bad=copy.deepcopy(receipt);bad["recovery_continuity"].update(change)
            with self.assertRaisesRegex(ValueError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
                check(*pack(bad),run,job,target)
        with self.assertRaisesRegex(ValueError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
            check(*pack(receipt,alter_handoff=True),run,job,target)
        with self.assertRaisesRegex(ValueError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
            check(b+b"corrupt",a,run,job,target)

class NativePreAdmissionProof(unittest.TestCase):
    def setUp(self):
        import ast
        self.source=Path(__file__).with_name("runner.py").read_text(encoding="utf-8")
        self.funcs={n.name:n for n in ast.parse(self.source).body if isinstance(n,ast.FunctionDef)}
        self.check=m["native_setup_failure_before_admission"]
        self.path="/fixture/sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner.py"

    def frame(self,fn,statement):
        f=self.funcs[fn]
        lines=self.source.splitlines()
        line=next(i for i in range(f.lineno,f.end_lineno+1) if lines[i-1].strip()==statement)
        return f'File "{self.path}", line {line}, in {fn}\n    {statement}\n'

    def trace(self,prior=False):
        prefix="Traceback (most recent call last):\n"+self.frame("run","return _run(receiver,native_dispatch)")
        if prior:
            return (prefix+self.frame("_run","prior=previous_recovery_receipt(receiver,mandate)")
                    +self.frame("previous_recovery_receipt",'require(len(found)==1 and type(found[0].get("id")) is int,code)')
                    +self.frame("require","raise RuntimeError(code)")
                    +"RuntimeError: ARTIFACT_CARRIER_SCOPE_UNATTESTED\n")
        return (prefix+self.frame("_run",'require_current(receiver,"NATIVE_OPERATION_CONFIG_INVALID")')
                +self.frame("require_current","raise RuntimeError(code)")
                +"RuntimeError: NATIVE_OPERATION_CONFIG_INVALID\n")

    def test_exact_worktree_mismatch_is_pre_admission(self):
        trace=("Traceback (most recent call last):\n"
               +self.frame("run","return _run(receiver,native_dispatch)")
               +self.frame("_run","prepare_steps(receiver,root,steps)")
               +self.frame("prepare_steps",'require(p.read_bytes()==committed,"NATIVE_SOURCE_WORKTREE_MISMATCH")')
               +self.frame("require","raise RuntimeError(code)")
               +"RuntimeError: NATIVE_SOURCE_WORKTREE_MISMATCH\n")
        timestamped="\n".join("2000-01-01T00:00:00.0000000Z "+x for x in trace.splitlines())
        self.assertTrue(self.check(self.source,timestamped))
        self.assertTrue(self.check(self.source,trace))
        for marker in ("NATIVE_PG17_ADMISSION_OPEN=", "NATIVE_PG17_CLAIMED=",
                       "NATIVE_PG17_CONSUMED=", "NATIVE_CLAIM_TRANSPORT=",
                       "LF_RECOVERY_INCIDENT=", "NATIVE_OPERATIONAL_PUBLISHED=",
                       "LF_NATIVE_PROGRAM_STAGE_ADMITTED="):
            self.assertFalse(self.check(self.source,trace+marker+"{}"))
        self.assertFalse(self.check(self.source,trace.replace(
            "p.read_bytes()==committed","p.read_bytes()!=committed")))
        self.assertFalse(self.check(self.source,trace.replace(
            "in prepare_steps","in foreign")))
        self.assertFalse(self.check(self.source,"RuntimeError: NATIVE_SOURCE_WORKTREE_MISMATCH"))
        self.assertFalse(self.check(self.source,trace+"RuntimeError: OTHER_FAILURE\n"))

    def test_exact_native_pre_admission_head_failure(self):
        self.assertTrue(self.check(self.source,self.trace()))

    def test_exact_native_pre_admission_historical_lookup_failure(self):
        self.assertTrue(self.check(self.source,self.trace(prior=True)))

    def chained_trace(self):
        cause=("Traceback (most recent call last):\n"
               +self.frame("previous_recovery_receipt",'prior=helper["read_recovery_archive"](downloaded.stdout,found[0],run,mandate)')
               +'File "/fixture/native_response.py", line 92, in need\n    raise ValueError(code)\n'
               +"ValueError: ARTIFACT_CARRIER_SCOPE_UNATTESTED\n\n"
               +"The above exception was the direct cause of the following exception:\n\n")
        return (cause+"Traceback (most recent call last):\n"
                +self.frame("run","return _run(receiver,native_dispatch)")
                +self.frame("_run","prior=previous_recovery_receipt(receiver,mandate)")
                +self.frame("previous_recovery_receipt","raise RuntimeError(code) from exc")
                +"RuntimeError: ARTIFACT_CARRIER_SCOPE_UNATTESTED\n"
                +"##[error]Process completed with exit code 1.\n")

    def test_chained_archive_rejection_is_pre_admission(self):
        log="\n".join("2000-01-01T00:00:00.0000000Z "+x for x in self.chained_trace().splitlines())
        self.assertTrue(self.check(self.source,log))
        self.assertFalse(self.check(self.source,self.chained_trace()+"NATIVE_PG17_ADMISSION_OPEN={}"))
        self.assertFalse(self.check(self.source,self.chained_trace().replace(
            "RuntimeError: ARTIFACT_CARRIER_SCOPE_UNATTESTED","RuntimeError: NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED")))
        self.assertFalse(self.check(self.source,self.chained_trace().replace(
            "raise RuntimeError(code) from exc","raise RuntimeError(other) from exc")))

    def test_foreign_archive_rejection_is_pre_admission_only(self):
        trace=self.chained_trace().replace(
            self.frame("previous_recovery_receipt","raise RuntimeError(code) from exc"),
            self.frame("previous_recovery_receipt","raise RuntimeError(code) from foreign_exc"))
        self.assertTrue(self.check(self.source,trace))
        self.assertFalse(self.check(self.source,trace+"NATIVE_PG17_ADMISSION_OPEN={}"))

    def test_config_correction_rejection_is_pre_admission_only(self):
        trace=self.chained_trace().replace(
            self.frame("_run","prior=previous_recovery_receipt(receiver,mandate)"),
            self.frame("_run","prior=previous_recovery_receipt(receiver,mandate,config_correction=config_correction)")).replace(
            self.frame("previous_recovery_receipt","raise RuntimeError(code) from exc"),
            self.frame("previous_recovery_receipt","raise RuntimeError(code) from correction_exc"))
        self.assertTrue(self.check(self.source,trace))
        self.assertFalse(self.check(self.source,trace+"NATIVE_PG17_ADMISSION_OPEN={}"))
        self.assertFalse(self.check(self.source,trace+"NATIVE_PG17_CONSUMED={}"))

    def test_timestamped_terminal_log(self):
        # Actions prefixes every traceback line with a timestamp.
        log="\n".join("2000-01-01T00:00:00.0000000Z "+x for x in self.trace().splitlines())
        self.assertTrue(self.check(self.source,log))

    def test_exact_syntax_failure_is_pre_admission(self):
        import ast
        bad=self.source.replace("def program_prior_recovery(receiver,program,mandate):",
                                "def program_prior_recovery(receiver,program,mandate)")
        with self.assertRaises(SyntaxError) as raised:
            ast.parse(bad)
        exc=raised.exception
        line=bad.splitlines()[exc.lineno-1].strip()
        log=("Traceback (most recent call last):\n"
             +f'File "{self.path}", line {exc.lineno}\n    {line}\n'
             +"    ^\n"
             +f"SyntaxError: {exc.msg}\n")
        self.assertTrue(self.check(bad,log))
        self.assertFalse(self.check(bad,log+"NATIVE_PG17_ADMISSION_OPEN={}"))
        self.assertFalse(self.check(bad,log.replace(f"line {exc.lineno}",f"line {exc.lineno+1}")))

    def program_trace(self):
        return ("Traceback (most recent call last):\n"
                +self.frame("run","return _run(receiver,native_dispatch)")
                +self.frame("_run","program=verify_program_stage(program_api,receiver,config,mandate)")
                +self.frame("verify_program_stage",'require(False,"NATIVE_PROGRAM_STAGE_REJECTED")')
                +self.frame("require","raise RuntimeError(code)")
                +"RuntimeError: NATIVE_PROGRAM_STAGE_REJECTED\n")

    def test_program_stage_rejection_is_pre_admission(self):
        self.assertTrue(self.check(self.source,self.program_trace()))
        self.assertFalse(self.check(self.source,self.program_trace()+"NATIVE_PG17_ADMISSION_OPEN={}"))
        self.assertFalse(self.check(self.source,self.program_trace().replace(
            "RuntimeError: NATIVE_PROGRAM_STAGE_REJECTED","RuntimeError: PROGRAM_PREDECESSOR_REQUIRED")))

    def test_program_recovery_rejection_is_pre_admission(self):
        log=("Traceback (most recent call last):\n"
             +self.frame("run","return _run(receiver,native_dispatch)")
             +self.frame("_run","prior=verify_program_recovery(receiver,program,mandate)")
             +self.frame("verify_program_recovery",'require(False,"NATIVE_PROGRAM_STAGE_REJECTED")')
             +self.frame("require","raise RuntimeError(code)")
             +"RuntimeError: NATIVE_PROGRAM_STAGE_REJECTED\n")
        self.assertTrue(self.check(self.source,log))
        self.assertFalse(self.check(self.source,log+"NATIVE_PG17_ADMISSION_OPEN={}"))
        self.assertFalse(self.check(self.source,log.replace("in verify_program_recovery","in foreign")))

    def test_transport_requires_exact_pre_admission_compare(self):
        import os
        import subprocess
        from functools import lru_cache
        @lru_cache(None)
        def load(path):
            # On Windows a restored os.environ can contain empty values that
            # the inherited process environment drops after patch.dict.
            return subprocess.check_output(["git","show","HEAD:"+path],env=os.environ.copy(),
                cwd=Path(__file__).resolve().parents[4]).decode("utf-8")
        locations=m["historical_transport_lines"](load)
        def line(fn):
            return next(i for i,(scope,stmt) in locations.items() if
                (scope,stmt)=={"<module>":((),"sys.exit(main())"),
                "main":(("main",),'return adapter["run"](receiver,native_dispatch=receiver)'),
                "gh":(("GitHubIssueDispatchReceiver","gh"),'raise RuntimeError("NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:"+(code.group(1) if code else "COMMAND_FAILED"))'),
                "head_current":(("GitHubIssueDispatchReceiver","head_current"),'p = self.gh(f"repos/{self.repo}/pulls/{self.pr_number}")')}[fn])
        check=lambda src,log:self.check(src,log,load)
        # Model the previous version's direct GET, using source-derived lines.
        current=self.source
        old='compare=receiver.gh(f"repos/{receiver.repo}/compare/{old}...{receiver.head}")'
        self.source=self.source.replace("\n        compare=read_ancestry(receiver,old)\n","\n        "+old+"\n")
        script='/fixture/scripts/lf_profile_native_resume.py'
        trace=("Traceback (most recent call last):\n"
               f'File "{script}", line {line("<module>")}, in <module>\n    sys.exit(main())\n'
               f'File "{script}", line {line("main")}, in main\n    return adapter["run"](receiver,native_dispatch=receiver)\n'
               +self.frame("run","return _run(receiver,native_dispatch)")
               +self.frame("_run","prior=previous_recovery_receipt(receiver,mandate)")
               +self.frame("previous_recovery_receipt",old)
               +f'File "{script}", line {line("gh")}, in gh\n'
               '    raise RuntimeError("NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:"+(code.group(1) if code else "COMMAND_FAILED"))\n'
               'RuntimeError: NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:500\n'
               '##[error]Process completed with exit code 1.\n')
        self.assertTrue(check(self.source,trace))
        self.assertFalse(self.check(self.source,trace))
        for fn in ("<module>","main","gh"):
            altered=trace.replace(f"line {line(fn)}, in {fn}",f"line 8888, in {fn}")
            self.assertNotEqual(altered,trace)
            self.assertFalse(check(self.source,altered))
        for bad_path in ("scripts/lf_profile_native_resume.py","native_resume_candidate.patch",
                         "saly-creative-order-create-pg17.yml"):
            self.assertFalse(self.check(self.source,trace,lambda p:None if p.endswith(bad_path) else load(p)))
        for invalid in (trace.replace(":500",":403"),trace.replace(old,"receiver.post(body)"),
                        "NATIVE_PG17_CLAIMED={}\n"+trace,trace.replace("in gh","in send"),
                        trace.replace("in _run","in consume_operation"),trace+trace):
            self.assertFalse(check(self.source,invalid))

        # The checkpoint alone cannot account for a missing archive. The
        # successor must still prove the complete exhausted GET stack.
        import ast
        direct=self.frame("previous_recovery_receipt",old)
        self.source=current
        self.funcs["compare_get"]=next(n for n in self.funcs["read_ancestry"].body
                                       if isinstance(n,ast.FunctionDef) and n.name=="compare_get")
        frames=(self.frame("previous_recovery_receipt","compare=read_ancestry(receiver,old)")
                +self.frame("read_ancestry",'result=bounded_native_read(receiver,deadline,compare_get,"NATIVE_ANCESTRY_READ")')
                +self.frame("bounded_native_read","return read()")
                +self.frame("compare_get",'return receiver.gh(f"repos/{receiver.repo}/compare/{old}...{receiver.head}")'))
        mark="LF_NATIVE_PRE_ADMISSION_CHECKPOINT={}\n"
        exhausted=mark+trace.replace(direct,frames)
        self.assertTrue(check(current,exhausted))
        guard=exhausted.replace(self.frame("bounded_native_read","return read()")
                +self.frame("compare_get",'return receiver.gh(f"repos/{receiver.repo}/compare/{old}...{receiver.head}")'),
                self.frame("bounded_native_read",'require_current(receiver,"NATIVE_HEAD_CHANGED")')
                +self.frame("require_current","if receiver.head_current():")
                +f'File "{script}", line {line("head_current")}, in head_current\n'
                +'    p = self.gh(f"repos/{self.repo}/pulls/{self.pr_number}")\n')
        self.assertNotEqual(guard,exhausted)
        self.assertTrue(check(current,guard))
        for invalid in (guard.replace(f'line {line("head_current")},','line 8888,'),
                        guard.replace(":500",":429"),guard.replace(":500",":403"),
                        guard.replace("in head_current","in compare_get"),"NATIVE_PG17_CLAIMED={}\n"+guard):
            self.assertFalse(check(current,invalid))
        for invalid in (mark,exhausted.replace("in compare_get","in head_current"),
                        exhausted.replace("return read()","return write()"),
                        "NATIVE_PG17_CONSUMED={}\n"+exhausted):
            self.assertFalse(check(current,invalid))

    def test_atomic_initial_admission_abort_is_source_bound(self):
        import ast
        import subprocess
        from functools import lru_cache
        @lru_cache(None)
        def load(path):
            return subprocess.check_output(["git","show","HEAD:"+path],
                cwd=Path(__file__).resolve().parents[4]).decode("utf-8")
        locations=m["historical_transport_lines"](load)
        script="/fixture/scripts/lf_profile_native_resume.py"
        def transport(scope,fn,stmt):
            line=next(i for i,v in locations.items() if v==(scope,stmt))
            return f'File "{script}", line {line}, in {fn}\n    {stmt}\n'
        call=next(n.value for n in self.funcs["admit_operation"].body if isinstance(n,ast.Assign)
                  and any(isinstance(t,ast.Name) and t.id=="init" for t in n.targets))
        excerpt=self.source.splitlines()[call.lineno-1:call.end_lineno]
        first='init=admit_operation(receiver,eid,op,steps,continuation_template,{},config["scope"],mandate,program=program)'
        parent='parent_init=admit_operation(receiver,parent,op+"_PARENT",parent_steps,continuation_template,binding,config["scope"],mandate,program=program)'
        def trace(reason,op,caller=first):
            return ("PG17_NATIVE_SQL_ERROR: ERROR:  "+reason+"\n"
              +"DETAIL:  Failing row contains ("+op+", field_a, null).\n"
              +"Traceback (most recent call last):\n"
              +transport((),"<module>","sys.exit(main())")
              +transport(("main",),"main",'return adapter["run"](receiver,native_dispatch=receiver)')
              +self.frame("run","return _run(receiver,native_dispatch)")
              +self.frame("_run",caller)
              +f'File "{self.path}", line {call.lineno}, in admit_operation\n'
              +"\n".join(excerpt[:2])+f"\n    ...<{len(excerpt)-4} lines>...\n"
              +"\n".join(excerpt[-2:])+"\n"
              +transport(("GitHubIssueDispatchReceiver","sql"),"sql",'raise RuntimeError("NATIVE_PG17_SQL_FAILED")')
              +"RuntimeError: NATIVE_PG17_SQL_FAILED\n"
              +"##[error]Process completed with exit code 1.\n")
        check=lambda log,source=self.source,run=42,loader=load: m["native_atomic_admission_abort"](source,log,loader,run)
        a=trace('null value in column "field_a" of relation "lf_operation_step_contracts" violates not-null constraint',"OP_NATIVE_42")
        b=trace('new row for relation "lf_operation_registry" violates check constraint "fixture_check"',"OP_NATIVE_42")
        c=trace('duplicate key value violates unique constraint "fixture_key"',"OP_NATIVE_42_PARENT",parent)
        dynamic_parent='parent_init=admit_operation(receiver,parent,op+"_PARENT",parent_steps,continuation_template,{},config["scope"],mandate,dynamic_envelope=envelope)'
        d=trace('duplicate key value violates unique constraint "fixture_key"',"OP_NATIVE_42_PARENT",dynamic_parent)
        for log in (a,b,c,d):
            self.assertTrue(check(log))
            self.assertTrue(check("\n".join("2000-01-01T00:00:00.0000000Z "+l for l in log.splitlines())))
        for invalid in (a.replace("OP_NATIVE_42","OP_NATIVE_420"),
                        a.replace("null value", "connection lost"),
                        a.replace("DETAIL:", "NOTICE:"),
                        a.replace("NATIVE_PG17_SQL_FAILED","NATIVE_RESPONSE_TIMEOUT_NONTERMINAL"),
                        a.replace(first,'init=admit_operation(receiver,eid,op,steps,continuation_template,binding,config["scope"],mandate,program=program)'),
                        a.replace("in admit_operation","in foreign"),
                        a.replace(f"...<{len(excerpt)-4} lines>...", f"...<{len(excerpt)-5} lines>..."),
                        d.replace("OP_NATIVE_42_PARENT","OP_NATIVE_42_CHILD"),
                        "NATIVE_PG17_ADMISSION_OPEN={}\n"+d,
                        a+a,"missing archive",
                        a+"NATIVE_PG17_ADMISSION_OPEN={}","NATIVE_PG17_CLAIMED={}\n"+a,
                        "LF_NATIVE_PROGRAM_STAGE_ADMITTED={}\n"+a,
                        a+"NATIVE_PG17_CONSUMED={}",a.replace("exit code 1","exit code 2")):
            self.assertFalse(check(invalid))
        self.assertFalse(check(a,run=43))
        self.assertFalse(check(a,source=self.source.replace('COMMIT;""",eid,"",op=op', 'COMMIT; SELECT 1;""",eid,"",op=op',1)))
        self.assertFalse(check(a,source=self.source.replace(first, "other()\n        "+first,1)))
        self.assertFalse(check(a,loader=lambda path:None))
        def different_transport(path):
            material=load(path)
            if path.endswith("native_resume_candidate.patch"):
                material=material.replace('check=False, text=True, timeout=20','check=False, text=True, timeout=21')
            return material
        self.assertFalse(check(a,loader=different_transport))

    def test_purpose_rejected_before_admission(self):
        from types import SimpleNamespace
        for purpose in (None,"","   ",7):
            step={"step_id":"fixture","criteria":["Evidence"],"source_paths":[],"purpose":purpose}
            with self.assertRaisesRegex(RuntimeError,"NATIVE_STEP_CONFIG_INVALID"):
                m["prepare_steps"](SimpleNamespace(),Path("."),[step])

    def test_missing_archive_is_not_proof(self):
        self.assertFalse(self.check(self.source,"missing receipt"))

    def test_native_response_timeout_still_requires_archive(self):
        self.assertFalse(self.check(self.source,self.trace().replace(
            "RuntimeError: NATIVE_OPERATION_CONFIG_INVALID","RuntimeError: NATIVE_RESPONSE_TIMEOUT_NONTERMINAL")))

    def test_observed_admission_or_claim_never_excluded(self):
        for marker in ("NATIVE_PG17_ADMISSION_OPEN=", "NATIVE_PG17_CLAIMED=",
                       "LF_HARNESS_NATIVE_EXIT_NOT_COMPLETE=", "LF_RECOVERY_INCIDENT="):
            with self.subTest(marker=marker):
                self.assertFalse(self.check(self.source,self.trace(prior=True)+marker+"{}"))

    def test_wrong_trace_line_refused(self):
        log=self.trace().replace('in _run\n','in run\n')
        self.assertFalse(self.check(self.source,log))

    def test_source_order_drift_refused(self):
        source=self.source.replace('    require_current(receiver,"NATIVE_OPERATION_CONFIG_INVALID")',
            '    init=admit_operation(receiver)\n    require_current(receiver,"NATIVE_OPERATION_CONFIG_INVALID")',1)
        self.assertFalse(self.check(source,self.trace()))


    def step_trace(self,parent=False):
        import ast
        source=self.source.splitlines()
        guard=next(n for n in ast.walk(self.funcs["prepare_steps"])
                   if isinstance(n,ast.Call) and isinstance(n.func,ast.Name)
                   and n.func.id=="require" and len(n.args)==2
                   and isinstance(n.args[1],ast.Constant)
                   and n.args[1].value=="NATIVE_STEP_CONFIG_INVALID")
        excerpt="\n".join("    "+x.strip() for x in source[guard.lineno-1:guard.end_lineno])
        call="prepare_steps(receiver,root,parent_steps)" if parent else "prepare_steps(receiver,root,steps)"
        return ("Traceback (most recent call last):\n"
                +self.frame("run","return _run(receiver,native_dispatch)")
                +self.frame("_run",call)
                +f'File "{self.path}", line {guard.lineno}, in prepare_steps\n{excerpt}\n'
                +self.frame("require","raise RuntimeError(code)")
                +"RuntimeError: NATIVE_STEP_CONFIG_INVALID\n")

    def test_child_and_parent_prepare_steps(self):
        for parent in (False,True):
            with self.subTest(parent=parent):
                self.assertTrue(self.check(self.source,self.step_trace(parent)))

    def test_prepare_steps_timestamp_and_caret(self):
        trace=self.step_trace()
        lines=trace.splitlines()
        pos=next(i for i,x in enumerate(lines) if x.startswith("    require(re.fullmatch"))
        lines.insert(pos+1,"    ~~~~~~~^^^^^^^^")
        log="\n".join("2000-01-01T00:00:00.0000000Z "+x for x in lines)
        self.assertTrue(self.check(self.source,log))

    def test_prepare_steps_requires_exact_multiline_guard(self):
        for trace in (self.step_trace().replace(' and all(isinstance(x,str)', ' and all(isinstance(x,int)'),
                      self.step_trace().replace('in prepare_steps\n','in other\n'),
                      self.step_trace().replace('RuntimeError: NATIVE_STEP_CONFIG_INVALID','RuntimeError: NATIVE_STEP_KIND_INVALID'),
                      self.step_trace().replace('    raise RuntimeError(code)\n',''),
                      "RuntimeError: NATIVE_STEP_CONFIG_INVALID\n"):
            with self.subTest(trace=trace):
                self.assertFalse(self.check(self.source,trace))

    def test_prepare_steps_observed_admission_never_excluded(self):
        for marker in ("NATIVE_PG17_ADMISSION_OPEN=", "NATIVE_PG17_CLAIMED=",
                       "NATIVE_PG17_CONSUMED=", "NATIVE_CLAIM_TRANSPORT=",
                       "LF_HARNESS_NATIVE_EXIT_NOT_COMPLETE=", "LF_RECOVERY_INCIDENT=",
                       "NATIVE_PG17_PARENT_TERMINAL="):
            with self.subTest(marker=marker):
                self.assertFalse(self.check(self.source,self.step_trace()+marker+"{}"))

    def test_prepare_steps_post_admission_source_refused(self):
        source=self.source.replace("    prepare_steps(receiver,root,steps)",
                                   "    admit_operation(receiver); prepare_steps(receiver,root,steps)",1)
        self.assertFalse(self.check(source,self.step_trace()))

    def test_prepare_steps_nonterminal_or_ambiguous_trace_refused(self):
        log=self.step_trace()
        self.assertFalse(self.check(self.source,log+"Traceback (most recent call last):\nRuntimeError: other\n"))
        self.assertFalse(self.check(self.source,log.replace(
            self.frame("require","raise RuntimeError(code)"),
            self.frame("require","raise RuntimeError(code)")*2)))


class ClaimQualificationRunpyBoundary(unittest.TestCase):
    def receipt(self,evidence):
        return {"state":"NATIVE_OPERATION_NOT_COMPLETED","claim_qualification":evidence,
                "exit_gate":{"state":"NONTERMINAL_CLAIM_PUBLISHED","qualification_only":True,
                             "terminal_response_allowed":False,"durable_resume_attested":False}}

    def test_foreign_runpy_pending_is_verified_and_nonterminal_pass(self):
        import json
        import os
        import tempfile
        from unittest.mock import patch
        evidence={"binding":{"execution_id":"E","cursor_step":"s"},"effect_authority":False}
        foreign=type("NativeClaimQualificationPending",(RuntimeError,),{})(
            "NATIVE_CLAIM_QUALIFICATION_PENDING")
        foreign.evidence=evidence
        def raise_foreign(*_args,**_kwargs):
            raise foreign
        with tempfile.TemporaryDirectory() as td:
            Path(td,"native-issue-dispatch-receipt.json").write_text(
                json.dumps(self.receipt(evidence)),encoding="utf-8")
            with patch.dict(os.environ,{"LF_NATIVE_CLAIM_QUALIFICATION":"true","TEST_DIR":td},clear=False):
                with patch.dict(m["run"].__globals__,{"_run":raise_foreign}):
                    self.assertEqual(m["run"](object(),None),0)

    def test_generic_runtimeerror_same_text_is_not_qualification(self):
        from unittest.mock import patch
        def raise_generic(*_args,**_kwargs):
            raise RuntimeError("NATIVE_CLAIM_QUALIFICATION_PENDING")
        with patch.dict(m["run"].__globals__,{"_run":raise_generic}):
            with self.assertRaisesRegex(RuntimeError,"NATIVE_CLAIM_QUALIFICATION_PENDING"):
                m["run"](object(),None)



class NativeExchangeLatency(unittest.TestCase):
    """Immediate publication keeps all provenance and HEAD checks."""
    def scenario(self, *, changed=False, invalid_offer=False):
        from unittest.mock import Mock, patch
        import os
        f=m["exchange"]
        receiver=Mock()
        receiver.repo="owner/repo"
        receiver.issue=1
        receiver.head="head"
        receiver.run="run"
        receiver.event_sha="event"
        receiver.REQUEST="REQUEST:"
        receiver.comments.return_value=[]
        binding={"phase":"CLAIM","head_sha":"head","run_id":"run",
                 "event_sha":"event","execution_id":"exec","cursor_step":"step",
                 "dispatch_id":1,"offer_sha256":"offer"}
        cp={"schema_version":"LF_HARNESS_NATIVE_OPERATIONAL_HANDOFF_V1",
            "effect_authority":False,"binding":binding,"task":{},"reply_format":{}}
        receiver.sql.return_value={"state":"OPEN" if not invalid_offer else "CLOSED",
            "offer_sha256":"offer","offer":{"dispatch_id":1}}
        def gh(path,*args):
            if path.endswith("/comments"):
                return {"id":10,"body":args[-1][5:],"user":{"login":"github-actions[bot]"}}
            if path.endswith("/issues/1"):
                return {"state":"open","user":{"id":7}}
            return {"owner":{"id":7}}
        receiver.gh.side_effect=gh
        clock=Mock()
        clock.monotonic.return_value=0
        guard=Mock(side_effect=[None,None,None,RuntimeError("NATIVE_HEAD_CHANGED")]
                   if changed else None)
        helper={"build":Mock(return_value={}),"format_response":Mock(return_value="canonical")}
        runpy_port=Mock()
        runpy_port.run_path.return_value=helper
        collect=Mock(return_value=[({"id":11},{"material":"{}","material_sha256":"digest"})])
        self.receiver,self.clock,self.guard=receiver,clock,guard
        with patch.dict(os.environ,{"LF_NATIVE_CLAIM_QUALIFICATION":"false"}):
            with patch.dict(f.__globals__,{"require_current":guard,"time":clock,
                    "runpy":runpy_port,"claim_notice":Mock(),"collect_claim_responses":collect}):
                return f(receiver,cp)

    def test_immediate_claim_no_fixed_wait_or_duplicate_head_read(self):
        result=self.scenario()
        self.assertEqual(result["response_comment_id"],11)
        self.clock.sleep.assert_not_called()
        self.assertEqual(self.guard.call_count,4)
        self.assertEqual(self.receiver.comments.call_count,2)

    def test_invalid_offer_blocks_before_publication(self):
        with self.assertRaisesRegex(RuntimeError,"NATIVE_OFFER_READBACK_REQUIRED"):
            self.scenario(invalid_offer=True)
        self.assertFalse(any("--method" in call.args for call in self.receiver.gh.call_args_list))

    def test_head_change_still_blocks_response_acceptance(self):
        with self.assertRaisesRegex(RuntimeError,"NATIVE_HEAD_CHANGED"):
            self.scenario(changed=True)
        self.assertEqual(self.guard.call_count,4)


class BoundedNativeResponseWindows(unittest.TestCase):
    def scenario(self, *, phase="CLAIM", response_at=None, limit=None, stale=False, renewal_fails=False):
        from unittest.mock import Mock, patch
        from types import SimpleNamespace
        f=m["await_native_response"]
        clock=SimpleNamespace(now=0)
        clock.monotonic=lambda:clock.now
        clock.sleep=lambda secs:setattr(clock,"now",clock.now+secs)
        receiver=Mock()
        receiver.repo="fixture/recovery"
        receiver.run="fixture"
        b={"phase":phase,"execution_id":"exec","cursor_step":"step","dispatch_id":1,
           "offer_sha256":"offer","lease_fence":7,"contract_pin_sha256":"pin","dispatch_claim_sha256":"claim"}
        receiver.sql.return_value={"state":"OPEN" if not stale else "CLOSED",
            "offer_sha256":"offer","offer":{"dispatch_id":1,"status":"QUEUED"}}
        renew=Mock(side_effect=RuntimeError("NATIVE_WAIT_BINDING_NO_LONGER_VALID") if renewal_fails else None)
        collect=Mock(side_effect=lambda *args: [({"id":11},{"material":"{}","material_sha256":"digest"})]
                     if response_at is not None and clock.now>=response_at else [])
        policy={"window":180,"windows":3,"ttl":240,"wait_limit":limit,
                "hard_limit":limit+45 if limit is not None else None}
        self.clock,self.receiver,self.renew=clock,receiver,renew
        with patch.dict(f.__globals__,{"time":clock,"require_current":Mock(),
                "verify_native_tracking_issue":Mock(return_value=7),
                "poll_native_comments":Mock(return_value=[]),"collect_claim_responses":collect,
                "renew_native_wait_lease":renew}):
            return f(receiver,{"binding":b},{"id":10},7,None,None,{},{"owner_rejections":0},0,policy)

    def test_claim_response_in_third_window_same_request_no_repost(self):
        result=self.scenario(response_at=362)
        self.assertEqual(result["request_comment_id"],10)
        self.assertEqual(result["response_comment_id"],11)
        self.assertEqual(self.clock.now,362)
        self.assertEqual(self.receiver.sql.call_count,2)
        self.receiver.gh.assert_not_called()
        self.renew.assert_not_called()

    def test_silence_exhausts_three_windows_without_material_attempt(self):
        with self.assertRaisesRegex(RuntimeError,"NATIVE_RESPONSE_TIMEOUT_NONTERMINAL") as ctx:
            self.scenario()
        self.assertEqual(self.clock.now,540)
        self.assertEqual(ctx.exception.wait_evidence["windows_opened"],3)
        self.assertEqual(ctx.exception.wait_evidence["repair_attempts_charged"],0)
        self.assertFalse(ctx.exception.wait_evidence["terminal_response_allowed"])

    def test_carrier_deadline_caps_total_wait(self):
        with self.assertRaisesRegex(RuntimeError,"NATIVE_RESPONSE_TIMEOUT_NONTERMINAL") as ctx:
            self.scenario(limit=200)
        self.assertEqual(self.clock.now,200)
        self.assertEqual(ctx.exception.wait_evidence["windows_opened"],2)

    def test_stale_offer_refused_without_repost(self):
        with self.assertRaisesRegex(RuntimeError,"NATIVE_WAIT_BINDING_NO_LONGER_VALID"):
            self.scenario(stale=True)
        self.assertEqual(self.clock.now,180)
        self.receiver.gh.assert_not_called()

    def test_evaluate_renews_exact_live_fence_per_window(self):
        self.scenario(phase="EVALUATE",response_at=182)
        self.assertEqual(self.renew.call_count,2)
        self.assertTrue(all(c.args[1]["lease_fence"]==7 and c.args[2]==240
                            for c in self.renew.call_args_list))

    def test_expired_evaluation_lease_never_reclaimed(self):
        with self.assertRaisesRegex(RuntimeError,"NATIVE_WAIT_BINDING_NO_LONGER_VALID"):
            self.scenario(phase="EVALUATE",renewal_fails=True)
        self.assertEqual(self.clock.now,0)
        self.assertEqual(self.renew.call_count,1)


class NativeAncestryRead(unittest.TestCase):
    def setUp(self):
        from unittest.mock import Mock,patch
        self.read=m["read_ancestry"]
        self.receiver=Mock(repo="owner/repo",head="a"*40,run="21",pr_number=17)
        self.clock=Mock()
        self.clock.monotonic.return_value=0
        patcher=patch.dict(self.read.__globals__,{"time":self.clock})
        patcher.start()
        self.addCleanup(patcher.stop)
        self.old="b"*40
        self.error=RuntimeError("NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:500")

    def test_same_get_recovers(self):
        from unittest.mock import call
        ok={"status":"ahead","behind_by":0,"merge_base_commit":{"sha":self.old}}
        self.receiver.gh.side_effect=[self.error,ok]
        self.assertEqual(self.read(self.receiver,self.old),ok)
        self.assertEqual(self.receiver.gh.call_args_list,
            [call(f"repos/owner/repo/compare/{self.old}...{self.receiver.head}")]*2)
        self.clock.sleep.assert_called_once_with(1)
        self.receiver.sql.assert_not_called()

    def test_persistent_failure_is_terminal_for_this_read(self):
        from unittest.mock import call
        self.receiver.gh.side_effect=self.error
        checkpoint=self.stopped(RuntimeError,"TRANSPORT_FAILED:500",3)
        self.assertEqual(checkpoint["reason"],str(self.error))
        self.assertEqual(checkpoint["wait_readback"]["failure_kind"],"TRANSPORT_FAILURE")
        self.assertEqual(self.receiver.gh.call_count,3)
        self.assertEqual(self.clock.sleep.call_args_list,[call(1),call(2)])

    def stopped(self,error,pattern,count):
        from contextlib import redirect_stdout
        from io import StringIO
        out=StringIO()
        with redirect_stdout(out), self.assertRaisesRegex(error,pattern):
            self.read(self.receiver,self.old)
        lines=[l for l in out.getvalue().splitlines() if l.startswith("LF_NATIVE_PRE_ADMISSION_CHECKPOINT=")]
        self.assertEqual(len(lines),1)
        checkpoint=json.loads(lines[0].split("=",1)[1])
        gate=checkpoint["exit_gate"]
        wait=checkpoint["wait_readback"]
        self.assertEqual(checkpoint["state"],"NATIVE_OPERATION_NOT_COMPLETED")
        self.assertIsNone(checkpoint["execution_id"])
        self.assertFalse(checkpoint["effect_authority"])
        self.assertFalse(gate["durable_resume_attested"])
        self.assertFalse(gate["terminal_response_allowed"])
        self.assertIsNone(gate["canonical_readback"])
        self.assertNotIn("decision",checkpoint)
        self.assertEqual(wait["next_action"],"RECONCILE_LIVE_BINDING_OR_REENTER_AUTHORIZED_NATIVE_CARRIER")
        self.assertEqual(wait["attempts"],count)
        self.assertEqual(self.receiver.gh.call_count,count)
        self.assertEqual(wait["repair_attempts_charged"],0)
        self.assertIsNone(wait["remaining_repair_budget"])
        self.assertFalse(wait["automatic_retry"])
        self.assertEqual(wait["binding"]["base_sha"],self.old)
        self.assertEqual(wait["method"],"GET")
        self.assertIn("deadline_monotonic",wait)
        self.receiver.sql.assert_not_called()
        return checkpoint

    def test_server_errors_recover_with_same_read(self):
        ok={"status":"ahead","behind_by":0,"merge_base_commit":{"sha":self.old}}
        for status in (500,502,503,504):
            with self.subTest(status=status):
                self.receiver.reset_mock()
                self.receiver.gh.side_effect=[RuntimeError(f"NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:{status}"),ok]
                self.assertEqual(self.read(self.receiver,self.old),ok)
                self.assertEqual(self.receiver.gh.call_count,2)
                self.receiver.head_current.assert_called_once_with()
                self.assertEqual(*self.receiver.gh.call_args_list)

    def test_non_transient_and_rate_limit_never_replayed(self):
        for status in (400,401,403,404,408,422,429,501,"COMMAND_FAILED"):
            with self.subTest(status=status):
                self.receiver.reset_mock()
                self.receiver.gh.side_effect=RuntimeError(f"NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:{status}")
                self.stopped(RuntimeError,f"TRANSPORT_FAILED:{status}",1)
                self.clock.sleep.assert_not_called()

    def test_failed_guard_is_not_a_second_compare(self):
        self.receiver.gh.side_effect=self.error
        self.receiver.head_current.side_effect=RuntimeError(str(self.error))
        wait=self.stopped(RuntimeError,"TRANSPORT_FAILED:500",1)["wait_readback"]
        self.assertEqual(wait["failed_operation"],"head_current")
        self.assertEqual(wait["path"],"repos/owner/repo/pulls/17")
        self.assertEqual(wait["planned_path"],f"repos/owner/repo/compare/{self.old}...{self.receiver.head}")
        self.receiver.head_current.assert_called_once_with()
        self.clock.sleep.assert_called_once_with(1)

    def test_invalid_json_reports_the_actual_read(self):
        for guard in (False,True):
            with self.subTest(guard=guard):
                self.receiver.reset_mock()
                error=json.JSONDecodeError("invalid","",0)
                self.receiver.gh.side_effect=self.error if guard else error
                self.receiver.head_current.side_effect=error
                wait=self.stopped(json.JSONDecodeError,"invalid",1)["wait_readback"]
                self.assertEqual(wait["response_error"],"JSONDecodeError")
                self.assertEqual(wait["failure_kind"],"INVALID_RESPONSE")
                self.assertEqual(wait["failed_operation"],"head_current" if guard else "compare")
                self.assertEqual(wait["path"],"repos/owner/repo/pulls/17" if guard else wait["planned_path"])

    def test_invalid_comparison_shape_stops_before_archive(self):
        for bad in (None,[],{},{"status":"ahead","merge_base_commit":None}):
            self.receiver.reset_mock()
            self.receiver.gh.return_value=bad
            self.stopped(RuntimeError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED",1)

    def test_partial_success_after_transient_is_checkpointed_once(self):
        self.receiver.gh.side_effect=[self.error,{"status":"ahead"}]
        cp=self.stopped(RuntimeError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED",2)
        self.assertEqual(cp["wait_readback"]["failure_kind"],"INVALID_RESPONSE")
        self.assertEqual({f["domain"] for f in cp["validation_report"]["failures"]},
                         {"behind_by","merge_base_commit","merge_base_commit.sha"})
        self.clock.sleep.assert_called_once_with(1)

    def test_identity_change_during_successful_get_preserves_original_pin(self):
        head=self.receiver.head
        def changed(path):
            self.receiver.head="f"*40
            return {"status":"ahead","behind_by":0,"merge_base_commit":{"sha":self.old}}
        self.receiver.gh.side_effect=changed
        cp=self.stopped(RuntimeError,"NATIVE_HEAD_CHANGED",1)
        self.assertEqual(cp["head_sha"],head)
        self.assertEqual(cp["wait_readback"]["failure_kind"],"IDENTITY")
        self.assertEqual(cp["wait_readback"]["binding"]["head_sha"],head)
        self.clock.sleep.assert_not_called()

    def test_exact_json_contract_collects_every_invalid_field(self):
        ok={"status":"ahead","behind_by":0,"merge_base_commit":{"sha":self.old}}
        cases=[(k,{name:v for name,v in ok.items() if name!=k}) for k in ok]
        for field,values in (
                ("status",[None,False,1,[],{},"","AHEAD","unknown","identical"]),
                ("behind_by",[None,False,True,0.0,"0",-1,1,[],{}]),
                ("merge_base_commit",[None,False,1,[],self.old,{}])):
            cases.extend((field,{**ok,field:value}) for value in values)
        for sha in (None,True,0,[],{},"","b"*39,"b"*41,"z"*40,"c"*40,self.old.upper()):
            cases.append(("merge_base_commit.sha",{**ok,"merge_base_commit":{"sha":sha}}))
        for field,bad in cases:
            with self.subTest(field=field,bad=bad):
                self.receiver.reset_mock()
                self.receiver.gh.return_value=bad
                cp=self.stopped(RuntimeError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED",1)
                self.assertEqual(cp["wait_readback"]["failure_kind"],"INVALID_RESPONSE")
                report=cp["validation_report"]
                self.assertEqual(report["verdict"],"FAIL")
                self.assertEqual(report["domains_not_run"],[])
                self.assertTrue(any(field in f["domain"] for f in report["failures"]))
                self.clock.sleep.assert_not_called()

    def test_divergent_history_is_not_invalid_transport(self):
        for status,sha in (("diverged","c"*40),("behind",self.receiver.head)):
            with self.subTest(status=status):
                self.receiver.reset_mock()
                self.receiver.gh.return_value={"status":status,"behind_by":2,"merge_base_commit":{"sha":sha}}
                cp=self.stopped(RuntimeError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED",1)
                self.assertEqual(cp["wait_readback"]["failure_kind"],"DIVERGENT_ANCESTRY")
                self.assertEqual(cp["validation_report"]["failures"][0]["detail"]["status"],status)
                self.clock.sleep.assert_not_called()

    def test_valid_comparisons_preserve_extra_fields(self):
        for status,head in (("ahead","a"*40),("identical",self.old)):
            with self.subTest(status=status):
                self.receiver.head=head
                ok={"status":status,"behind_by":0,"merge_base_commit":{"sha":self.old,"url":"fixture"},"files":[]}
                self.receiver.gh.return_value=ok
                self.assertIs(self.read(self.receiver,self.old),ok)

    def test_timeout_or_missing_client_no_blind_replay(self):
        import subprocess
        for failure in (subprocess.TimeoutExpired("gh",30),FileNotFoundError("gh")):
            with self.subTest(error=type(failure).__name__):
                self.receiver.reset_mock()
                self.receiver.gh.side_effect=failure
                self.assertEqual(self.stopped(type(failure),"",1)["reason"],type(failure).__name__)
                self.clock.sleep.assert_not_called()

    def test_late_success_cannot_extend_window(self):
        self.clock.monotonic.side_effect=[0,0,31,31]
        self.receiver.gh.return_value={"status":"ahead","behind_by":0,"merge_base_commit":{"sha":self.old}}
        checkpoint=self.stopped(RuntimeError,"NATIVE_RESPONSE_TIMEOUT_NONTERMINAL",1)
        self.assertEqual(checkpoint["wait_readback"]["deadline_monotonic"],30)

    def test_expired_carrier_no_request(self):
        import os
        from unittest.mock import patch
        with patch.dict(os.environ,{"LF_NATIVE_CARRIER_DEADLINE_MONOTONIC":"45"}):
            checkpoint=self.stopped(RuntimeError,"NATIVE_RESPONSE_TIMEOUT_NONTERMINAL",0)
        self.assertEqual(checkpoint["wait_readback"]["window_ms"],0)

    def test_identity_drift_stops_before_second_get(self):
        self.receiver.gh.side_effect=self.error
        self.clock.sleep.side_effect=lambda _:setattr(self.receiver,"pr_number",18)
        with self.assertRaisesRegex(RuntimeError,"NATIVE_HEAD_CHANGED"):
            self.read(self.receiver,self.old)
        self.assertEqual(self.receiver.gh.call_count,1)

    def test_unavailable_dependency_is_not_an_archive(self):
        self.receiver.gh.side_effect=RuntimeError("NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:COMMAND_FAILED")
        with self.assertRaisesRegex(RuntimeError,"COMMAND_FAILED"):
            self.read(self.receiver,self.old)
        self.clock.sleep.assert_not_called()

    def test_carrier_deadline_reserves_settlement(self):
        from unittest.mock import patch
        import os
        with patch.dict(os.environ,{"LF_NATIVE_CARRIER_DEADLINE_MONOTONIC":"46"}):
            self.receiver.gh.side_effect=self.error
            with self.assertRaisesRegex(RuntimeError,"TRANSPORT_FAILED:500"):
                self.read(self.receiver,self.old)
        self.receiver.gh.assert_called_once()
        self.clock.sleep.assert_not_called()


class TransientNativeCommentRead(unittest.TestCase):
    def scan(self, outcomes, deadline=100, clocks=None, guard=None):
        from unittest.mock import Mock, patch
        f=m["poll_native_comments"]
        receiver=Mock()
        receiver.comments.side_effect=outcomes
        clock=Mock()
        clock.monotonic.side_effect=clocks if clocks is not None else lambda: 0
        guard=guard or Mock()
        with patch.dict(f.__globals__,{"require_current":guard,"time":clock}):
            try:
                return f(receiver,deadline),receiver,clock,guard
            finally:
                self.receiver=receiver
                self.clock=clock
                self.guard=guard

    def test_503_recovers_same_poll_without_post(self):
        result,receiver,clock,guard=self.scan([
            RuntimeError("NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:503"),[{"id":1}]])
        self.assertEqual(result,[{"id":1}])
        self.assertEqual(receiver.comments.call_count,2)
        self.assertEqual(guard.call_count,2)
        clock.sleep.assert_called_once_with(1)
        receiver.gh.assert_not_called()

    def test_transient_attempt_limit(self):
        with self.assertRaisesRegex(RuntimeError,"TRANSPORT_FAILED:503"):
            self.scan([RuntimeError("NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:503")]*3)
        self.assertEqual(self.receiver.comments.call_count,3)
        self.assertEqual(self.clock.sleep.call_count,2)

    def test_auth_and_rate_limit_are_not_retried(self):
        for code in ("401","403","404","429","COMMAND_FAILED"):
            with self.subTest(code=code):
                with self.assertRaisesRegex(RuntimeError,"TRANSPORT_FAILED:"+code):
                    self.scan([RuntimeError("NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:"+code)])
                self.assertEqual(self.receiver.comments.call_count,1)
                self.clock.sleep.assert_not_called()

    def test_retry_cannot_extend_deadline(self):
        with self.assertRaisesRegex(RuntimeError,"TRANSPORT_FAILED:503"):
            self.scan([RuntimeError("NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:503")],
                      deadline=2,clocks=[0,1])
        self.assertEqual(self.receiver.comments.call_count,1)
        self.clock.sleep.assert_not_called()

    def test_changed_head_refuses_retry(self):
        from unittest.mock import Mock
        with self.assertRaisesRegex(RuntimeError,"NATIVE_HEAD_CHANGED"):
            self.scan([RuntimeError("NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:503")],
                      guard=Mock(side_effect=[None,RuntimeError("NATIVE_HEAD_CHANGED")]))
        self.assertEqual(self.receiver.comments.call_count,1)


class ClaimTransport(unittest.TestCase):
    def setUp(self):
        import hashlib
        import json
        self.helper=runpy.run_path(str(Path(__file__).with_name("native_response.py")))
        self.binding={"phase":"CLAIM","dispatch_id":7}
        self.public={"binding":self.binding,"phase":"CLAIM","sandbox":True,"effect_authority":False,
                     "reply_format":{"intent":"CLAIM","dispatch_id":7}}
        self.posted={"id":10}
        self.owner=13
        self.state={"owner_rejections":0,"rejected_ids":set()}
        class Receiver:
            repo="fixture/repo"; issue=1
            MATERIAL_MAX_CHARS=4096; RESPONSE_MAX_CHARS=12000
            def __init__(self): self.notices=[]
            def digest(self,v):
                return hashlib.sha256(json.dumps(v,sort_keys=True,ensure_ascii=False,separators=(",",":")).encode()).hexdigest()
            def response_material(self,c,b,r,o):
                a=json.loads(c["body"].split("\n",1)[1])
                return a if a["material_sha256"]==self.digest(a["material"]) else None
            def gh(self,path,*args):
                body=args[-1].split("body=",1)[1]
                self.notices.append(json.loads(body.split("\n",1)[1]))
                return {"body":body,"user":{"login":"github-actions[bot]"},"id":100+len(self.notices)}
        self.receiver=Receiver()
        self.canonical=self.helper["build"](self.public,10,self.public["reply_format"],self.receiver)
        self.body=self.helper["format_response"](self.canonical)
    def comment(self,cid,answer=None,owner=None):
        return {"id":cid,"user":{"id":self.owner if owner is None else owner},"author_association":"OWNER",
                "body":self.helper["format_response"](self.canonical if answer is None else answer)}
    def scan(self,comments):
        from unittest.mock import patch
        f=m["collect_claim_responses"]
        with patch.dict(f.__globals__,{"require_current":lambda *a:None}):
            return f(self.receiver,self.public,self.posted,self.owner,self.canonical,self.body,self.helper,self.state,comments)
    def test_hash_rejection_notice_and_same_request_retry(self):
        bad=self.comment(11,dict(self.canonical,material_sha256="invalid"))
        self.assertEqual(self.scan([bad]),[])
        receipt=self.receiver.notices[0]
        self.assertEqual(receipt["code"],"CLAIM_RESPONSE_REJECTED_HASH_MISMATCH")
        self.assertEqual(receipt["response_body"],self.body)
        self.assertEqual(receipt["request_comment_id"],self.posted["id"])
        self.assertEqual(receipt["response_comment_id"],11)
        self.assertEqual(receipt["retry_remaining"],1)
        self.assertFalse(receipt["effect_authority"])
        self.assertEqual(len(self.scan([bad,self.comment(12)])),1)
        self.assertEqual(len(self.receiver.notices),1)
    def test_second_bad_response_exhausts_retry(self):
        bad=dict(self.canonical,material_sha256="invalid")
        self.scan([self.comment(11,bad)])
        with self.assertRaisesRegex(RuntimeError,"NATIVE_CLAIM_RESPONSE_RETRY_EXHAUSTED"):
            self.scan([self.comment(11,bad),self.comment(12,bad)])
        self.assertEqual(self.receiver.notices[-1]["retry_remaining"],0)
        self.assertNotIn("response_body",self.receiver.notices[-1])
    def test_foreign_author_does_not_consume_retry(self):
        self.assertEqual(self.scan([self.comment(11,owner=self.owner+1)]),[])
        self.assertEqual(self.state["owner_rejections"],0)
        self.assertEqual(len(self.scan([self.comment(12)])),1)


    def evaluation(self):
        self.binding={"phase":"EVALUATE","dispatch_id":7}
        self.public.update(binding=self.binding,phase="EVALUATE")
        return self.helper["build"](self.public,10,{"verdict":"PASS","findings":[]},self.receiver)

    def scan_evaluation(self,comments):
        from unittest.mock import patch
        f=m["collect_claim_responses"]
        with patch.dict(f.__globals__,{"require_current":lambda *a:None}):
            return f(self.receiver,self.public,self.posted,self.owner,None,None,self.helper,self.state,comments)

    def test_evaluation_raw_hash_rejected_then_canonical_retry(self):
        import hashlib
        correct=self.evaluation()
        bad=dict(correct,material_sha256=hashlib.sha256(correct["material"].encode()).hexdigest())
        self.assertEqual(self.scan_evaluation([self.comment(11,bad)]),[])
        notice=self.receiver.notices[-1]
        self.assertEqual(notice["code"],"EVALUATION_RESPONSE_REJECTED_HASH_MISMATCH")
        self.assertEqual(notice["retry_remaining"],1)
        self.assertEqual(notice["material_max_chars"],self.receiver.MATERIAL_MAX_CHARS)
        self.assertNotIn("response_body",notice)
        self.assertFalse(notice["effect_authority"])
        self.assertEqual(self.scan_evaluation([self.comment(11,bad),self.comment(12,correct)])[0][1],correct)
        self.assertEqual(len(self.receiver.notices),1)

    def test_evaluation_material_limit_and_bounded_retry(self):
        correct=self.evaluation()
        payload="x"*(self.receiver.MATERIAL_MAX_CHARS+1)
        bad=dict(correct,material=payload,material_sha256=self.receiver.digest(payload))
        self.assertEqual(self.scan_evaluation([self.comment(11,bad)]),[])
        self.assertEqual(self.receiver.notices[-1]["code"],"EVALUATION_RESPONSE_REJECTED_MATERIAL_INVALID")
        with self.assertRaisesRegex(RuntimeError,"NATIVE_EVALUATION_RESPONSE_RETRY_EXHAUSTED"):
            self.scan_evaluation([self.comment(11,bad),self.comment(12,bad)])
        self.assertEqual(self.receiver.notices[-1]["retry_remaining"],0)

    def test_evaluation_foreign_author_cannot_exhaust_retry(self):
        correct=self.evaluation()
        self.assertEqual(self.scan_evaluation([self.comment(11,correct,owner=self.owner+1)]),[])
        self.assertEqual(self.state["owner_rejections"],0)
        self.assertEqual(self.scan_evaluation([self.comment(12,correct)])[0][1],correct)


class ExitGate(unittest.TestCase):
    def setUp(self):
        self.eid="test-fresh-execution"
        self.steps=[{"step_id":s} for s in ("first","second")]
        self.offer={"state":"NO_OPEN_DISPATCH","code":"EXECUTION_STATUS_COMPLETED"}
        self.history=[]; ds=[]; attempts=[]
        for i,s in enumerate(self.steps,1):
            step=s["step_id"]
            b={"execution_id":self.eid,"dispatch_id":i,"cursor_step":step,"lease_fence":i,
               "contract_pin_sha256":"a"*64,"dispatch_claim_sha256":"b"*64}
            ref="fixture://response/"+str(i)
            r={**b,"step_id":step,"attempt_id":i,"state":"CONSUMED","evidence_ref":ref,
               "receipt_sha256":"c"*64,"next_cursor":self.steps[i]["step_id"] if i<len(self.steps) else None}
            self.history.append({"binding":b,"receipt":r,"native_response_ref":ref})
            ds.append({"execution_id":self.eid,"dispatch_id":i,"cursor_step":step,"status":"DONE"})
            attempts.append({"step_id":step,"attempt_id":i,"outcome":"CLEAN","identity_verifiable":True})
        self.final={"execution":{"execution_id":self.eid,"status":"COMPLETED","state":"COMPLETED",
          "closed_state":"COMPLETED","resumable":False,"continuation":{"decision":"NOT_CONTINUABLE"},
          "lease":{"held":False},"steps_clean":2,"steps_total":2,"ledger":{"attempts":2}},
          "contracts_issued":2,"contracts_consumed":2,"dispatches":ds,"attempts":attempts}
    def verify(self):
        return check(self.final,self.history,self.steps,self.eid,self.offer)
    def reject(self,code):
        with self.assertRaisesRegex(RuntimeError,code): self.verify()
    def test_clean(self):
        result=self.verify()
        self.assertEqual(result["state"],"TERMINAL_READBACK_VERIFIED")
        self.assertFalse(result["terminal_response_allowed"])
        self.assertFalse(result["parent_completion_attested"])
        self.assertEqual(result["next_action"],"RECOVER_CANONICAL_PARENT_CONTRACT")
    def test_generated_anti_stop_contract_preserves_authority(self):
        import sys
        assets=Path(__file__).resolve().parents[2]/"transversal_assets"
        sys.path[:0]=[str(assets/"sandbox_construction"),str(assets/"capability_selector")]
        try:
            make=runpy.run_path(str(assets/"sandbox_construction/native_evaluation_consumer.py"))["_continuation"]
            for action in ("CONTINUE_CANONICAL_NEXT_CONTRACT","ACCEPT_JUDGMENT"):
                contract=make(action,"fixture","fixture")
                for rule in ("MANDATE_ENTRY_REQUIRED","PARENT_EXECUTION_ENSURE_ACTIVE","CANONICAL_CLAIM_RESPONSE_REQUIRED","NO_LOGS_WHILE_IN_PROGRESS","NO_YIELD_ON_RUNNING_CI_OR_OPEN_CLAIM",
                             "WORK_WHILE_CI_RUNS","NO_PENDING_CLOSURE_AND_AUTO_MERGE",
                             "CONTRACT_SEED_BEFORE_CONSUMER","GOVERNED_DB_MATERIALIZATION_REQUIRED"):
                    self.assertIn(rule,contract["instruction"])
                for invariant in ("Un plan o comentario no es RUN", "primer hop faltante o fallido",
                                  "No adoptes RUN ajeno/histórico", "suspensión no terminal",
                                  "misma admisión canónica", "binding de capacidad para esa ejecución",
                                  "DDL y DML declarativo persistente", "No siembres registros dinámicos por migración",
                                  "leases, fences, despachos y recibos",
                                  "native_response.py", "CLAIM_RESPONSE_REJECTED_HASH_MISMATCH"):
                    self.assertIn(invariant,contract["instruction"])
                self.assertFalse(contract["effect_authority"])
                self.assertFalse(contract["terminal_response_allowed"])
                self.assertTrue(contract["continue_independent_work"])
        finally:
            del sys.path[:2]
    def test_scoped_instruction_projection_keeps_mandatory_rules(self):
        import os
        import sys
        policy = {
            "policy_code": "POL-LF-HARNESS-MODULAR-CONFIGURATION",
            "policy_version": "baseline-test",
            "modules": {
                "ddl": {"when": "REQUIRED_PERSISTENT_DDL", "required": True, "activation": "DISABLED"},
                "declarative_dml": {"when": "REQUIRED_PERSISTENT_DECLARATION", "required": True, "activation": "DISABLED"},
                "publication": {"when": "AUTHORIZED_PUBLICATION", "required": True, "activation": "DISABLED"},
            },
        }
        assets=Path(__file__).resolve().parents[2]/"transversal_assets"
        sys.path[:0]=[str(assets/"sandbox_construction"),str(assets/"capability_selector")]
        try:
            make=runpy.run_path(str(assets/"sandbox_construction/native_evaluation_consumer.py"))["_continuation"]
            args=("CONTINUE_CANONICAL_NEXT_CONTRACT","instruction","acceptance")
            legacy=make(*args)
            projected=make(*args,policy=policy,authorized_events=())
            successor = dict(policy, policy_version="successor-test")
            self.assertEqual(projected, make(*args, policy=successor, authorized_events=()))
            if (os.environ.get("GITHUB_ACTIONS") == "true"
                    and os.environ.get("PGHOST") == "127.0.0.1"
                    and os.environ.get("PGDATABASE") == "lf_harness_lifecycle_sandbox"):
                self.verify_pg17_policy_recovery(make)
            optional=(
                ("ddl","GOVERNED_DB_MATERIALIZATION_REQUIRED:","DDL persistente requerido"),
                ("declarative_dml","CONTRACT_SEED_BEFORE_CONSUMER:","DML declarativo persistente requerido"),
                ("publication","Con PASE y todos los checks aplicables PASS","encola de inmediato el Merge Train"),
            )
            for key,marker,detail in optional:
                with self.subTest(module=key):
                    event=policy["modules"][key]["when"]
                    applicable=make(*args,policy=policy,authorized_events=(event,))["instruction"]
                    self.assertIn(marker,legacy["instruction"])
                    self.assertNotIn(marker,projected["instruction"])
                    self.assertIn(marker,applicable)
                    self.assertIn(detail,applicable)
                    for other,other_marker,_ in optional:
                        if other!=key and not (key=="declarative_dml" and other=="ddl"):
                            self.assertNotIn(other_marker,applicable)
                    if key=="declarative_dml":
                        self.assertIn("GOVERNED_DB_MATERIALIZATION_REQUIRED:",applicable)
                    if key=="ddl":
                        self.assertNotIn("DML declarativo persistente requerido",applicable)
            for core in ("Exige cierre canónico o BLOCKED_*","No confundas el cierre local con el mandato padre.",
                         "CANONICAL_CLAIM_RESPONSE_REQUIRED","NO_YIELD_ON_RUNNING_CI_OR_OPEN_CLAIM",
                         "lease del destino","APRENDIZAJE PREVENTIVO","TABLA DE ENFORCEMENT"):
                self.assertIn(core,projected["instruction"])
            self.assertEqual({k:v for k,v in projected.items() if k!="instruction"},
                             {k:v for k,v in legacy.items() if k!="instruction"})
            with self.assertRaisesRegex(ValueError,"CONTINUATION_PROJECTION_EVENT_UNKNOWN"):
                make(*args,policy=policy,authorized_events=("UNRECOGNIZED",))
        finally:
            del sys.path[:2]
    def test_native_carrier_projects_observed_events_without_effect_authority(self):
        import sys
        from unittest.mock import patch
        assets=Path(__file__).resolve().parents[2]/"transversal_assets"
        sys.path[:0]=[str(assets/"sandbox_construction"),str(assets/"capability_selector")]
        try:
            make=runpy.run_path(str(assets/"sandbox_construction/native_evaluation_consumer.py"))["_continuation"]
            # Event identities are configuration values, deliberately different
            # from the current policy to check that they are not hardcoded.
            modules={name:{"when":name.upper()+"_FIXTURE_EVENT","required":True,
                           "activation":"DISABLED" if name in ("ddl","declarative_dml","publication")
                           else "CONDITIONAL"}
                     for name in ("ddl","declarative_dml","publication","ci","parent","learning")}
            policy={"policy_code":"POL-LF-HARNESS-MODULAR-CONFIGURATION",
                    "policy_version":"fixture","modules":modules}
            args=("CONTINUE_CANONICAL_NEXT_CONTRACT","instruction","acceptance")
            events=m["native_continuation_events"]
            self.assertEqual(events(policy,parent_required=False),(modules["ci"]["when"],))
            self.assertEqual(events(policy,parent_required=True),
                             (modules["ci"]["when"],modules["parent"]["when"]))
            full=make(*args,policy=policy,authorized_events=())
            standalone=make(*args,policy=policy,authorized_events=events(policy,parent_required=False))
            linked=make(*args,policy=policy,authorized_events=events(policy,parent_required=True))
            for projected in (standalone,linked):
                self.assertFalse(projected["effect_authority"])
                self.assertFalse(projected["terminal_response_allowed"])
                self.assertIn("NO_LOGS_WHILE_IN_PROGRESS:",projected["instruction"])
                self.assertIn("ZERO_COST_ONLY",projected["instruction"])
                self.assertIn("CANONICAL_CLAIM_RESPONSE_REQUIRED",projected["instruction"])
                self.assertIn("Prepara aprendizaje y deduplica",projected["instruction"])
                for marker in ("GOVERNED_DB_MATERIALIZATION_REQUIRED:","CONTRACT_SEED_BEFORE_CONSUMER:",
                               "encola de inmediato el Merge Train","APRENDIZAJE PREVENTIVO:"):
                    self.assertNotIn(marker,projected["instruction"])
                self.assertEqual({k:v for k,v in projected.items() if k!="instruction"},
                                 {k:v for k,v in full.items() if k!="instruction"})
            self.assertNotIn("CIERRE JERÁRQUICO:",standalone["instruction"])
            self.assertIn("CIERRE JERÁRQUICO:",linked["instruction"])
            self.assertLess(len(standalone["instruction"]),len(linked["instruction"]))
            self.assertLess(len(linked["instruction"]),len(full["instruction"]))
            repair=m["native_repair_projection_context"]
            class Receiver:
                def __init__(self, value): self.value=value
                def sql(self,*args,**kwargs): return self.value
            for declaration in ({},{"parent_execution_id":"fixture-parent","child_execution_id":"fixture-child"}):
                row={"declared":declaration,"manifest":declaration,"verified":declaration}
                with patch.dict(repair.__globals__,{"modular_policy_readback":lambda *a:{"snapshot":{"policy_payload":policy}}}):
                    kwargs=repair(Receiver(row),"fixture")
                    result=make(*args,**kwargs)
                    self.assertIn("APRENDIZAJE PREVENTIVO:",result["instruction"])
                    self.assertEqual("CIERRE JERÁRQUICO:" in result["instruction"],bool(declaration))
                    self.assertFalse(result["effect_authority"])
                    with self.assertRaisesRegex(RuntimeError,"NATIVE_PROJECTION_PARENT_SCOPE_UNVERIFIED"):
                        repair(Receiver({**row,"verified":None}),"fixture")
            with self.assertRaisesRegex(ValueError,"CONTINUATION_PROJECTION_GUIDANCE_UNKNOWN"):
                make(*args,policy=policy,authorized_events=events(policy,parent_required=False),
                     unresolved_guidance=("publication",))
            with self.assertRaisesRegex(RuntimeError,"NATIVE_PROJECTION_PARENT_SCOPE_UNVERIFIED"):
                events(policy,parent_required=None)
            print("NATIVE_PROJECTION_BYTES",len(full["instruction"].encode("utf-8")),
                  len(standalone["instruction"].encode("utf-8")),
                  len(linked["instruction"].encode("utf-8")))
        finally:
            del sys.path[:2]

    def verify_pg17_policy_recovery(self, make):
        import json
        import subprocess
        from types import SimpleNamespace

        # This is the existing generic lifecycle job's disposable PG17 service.
        # Its separate default database is reserved here for the native projection.
        root = Path(__file__).resolve().parents[4]
        runtime = Path(__file__).resolve().parent
        psql = ["psql", "-X", "-Atq", "-h", "127.0.0.1", "-U", "postgres", "-d", "postgres",
                "-v", "ON_ERROR_STOP=1"]
        for part in ("schema", "lifecycle", "recorder", "catalog", "operational"):
            subprocess.run([*psql, "-f", str(runtime / f"{part}.sql")], cwd=root, check=True,
                           capture_output=True, timeout=30)

        def sql(query, eid="", cursor="", **params):
            command = psql.copy()
            for key, value in {"eid": eid, "cursor": cursor, "head": head, "event_sha": head, **params}.items():
                command.extend(["-v", f"{key}={value}"])
            result = subprocess.run(command, input=query, capture_output=True, text=True,
                                    encoding="utf-8", cwd=root, timeout=30)
            self.assertEqual(result.returncode, 0, result.stderr)
            return json.loads(result.stdout)

        head = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True, cwd=root).strip()
        carrier = SimpleNamespace(sql=sql, repo="sandbox/policy-probe", head=head, event_sha=head,
                                  run="policy-probe")
        scope = "PUBLIC_SOURCE_SANDBOX_NON_EFFECT"
        source = m["modular_policy_source"](carrier, "policy-probe", scope)
        policy = source["policy_payload"]
        successor = dict(policy, policy_version="successor-test")
        template = lambda payload: make("CONTINUE_CANONICAL_NEXT_CONTRACT", "instruction", "acceptance",
                                        policy=payload, authorized_events=())
        self.verify_native_flow_durable_pg17(carrier,template,scope)
        path = "sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/operational.sql"
        steps = [{"step_id": "policy_readback", "purpose": "Read the registry and pin",
                  "criteria": ["Read the same pinned payload"], "source_paths": [path]}]
        before = m["admit_operation"](carrier, "POLICY-PROBE-OLD", "OP_POLICY_PROBE_OLD", steps,
                                      template, {}, scope)["modular_configuration"]
        self.assertEqual(before["snapshot"], source)

        # Exact database boundary: a long Unicode continuation must be
        # losslessly referenced, while the full contract remains readable.
        long_instruction="Continuidad íntegra áéí — "*1100
        compact_steps=[{**steps[0],"kind":"EVALUATE","evidence_refs":["fixture://source"]}]
        long_template=lambda payload:{**template(payload),"instruction":long_instruction}
        compact_eid="POLICY-PROBE-COMPACT"
        compact_init=m["admit_operation"](carrier,compact_eid,"OP_POLICY_PROBE_COMPACT",
            compact_steps,long_template,{},scope)
        offer=compact_init["offer"]
        claimed=sql("""SELECT public.lf_native_sandbox_claim_v1(:'eid',:'did'::bigint,
            :'offer','native:fixture','github://sandbox/policy-probe/issues/comments/123',240);""",
            compact_eid,did=offer["offer"]["dispatch_id"],offer=offer["offer_sha256"])
        self.assertEqual(claimed["contract"]["instruction"],long_instruction+" TAREA REGISTRADA: "+steps[0]["purpose"])
        stored=sql("""SELECT jsonb_build_object('bytes',octet_length(pin_payload::text),
           'ref',pin_payload#>'{contract,instruction_ref}',
           'inline',pin_payload#>'{contract,instruction}',
           'recovered',private.lf_native_sandbox_contract_readback_v1(:'eid',:'did'::bigint))
           FROM private.lf_execution_pins_v1 WHERE execution_id=:'eid' AND pin_key='native-contract:'||:'did';""",
           compact_eid,did=offer["offer"]["dispatch_id"])
        self.assertLessEqual(stored["bytes"],24000)
        self.assertIsNone(stored["inline"])
        self.assertIsInstance(stored["ref"],dict)
        self.assertEqual(stored["recovered"],claimed["contract"])
        self.assertIsNone(sql("SELECT coalesce(private.lf_native_sandbox_contract_readback_v1(:'eid',-1),'null'::jsonb);",compact_eid))
        print("LF_NATIVE_COMPACT_PIN_PG17_BYTES="+str(stored["bytes"]),flush=True)

        # Reuse the canonical staged-program verifier from main. GitHub event
        # metadata is a fixture; the admission and operation revision are real PG17.
        import base64
        import hashlib
        import uuid
        nonce=uuid.uuid4().hex
        plan_bytes=json.dumps({"stages":[{"id":"origin","depends_on":[],
            "acceptance":steps[0]["criteria"]},{"id":"next","depends_on":["origin"]}]}).encode()
        plan_sha=hashlib.sha256(plan_bytes).hexdigest()
        origin=SimpleNamespace(sql=sql,repo=carrier.repo,head=head,event_sha=head,
            run="program-"+nonce,branch="fixture-"+nonce,pr_number=1,issue=2)
        def origin_gh(path):
            self.assertEqual(path,f"repos/{origin.repo}/contents/fixture-plan.json?ref={head}")
            return {"type":"file","encoding":"base64","content":base64.b64encode(plan_bytes).decode()}
        origin.gh=origin_gh
        cfg={"scope":scope,"steps":copy.deepcopy(steps),
            "program":{"plan_path":"fixture-plan.json","plan_ref":head,
                       "plan_sha256":plan_sha,"stage_id":"origin","closes_stage":True}}
        mandate=m["direct_mandate_identity"](origin,cfg)
        api=runpy.run_path(str(runtime/"program_continuity.py"))
        program=api["verify_program_stage"](origin,cfg,mandate)
        pin=m["admitted_program_binding"](program)
        self.assertEqual(pin["consumer_mandate_sha256"],mandate["mandate_sha256"])
        eid="PROGRAM-PROBE-"+nonce
        op="OP_PROGRAM_PROBE_"+nonce.upper()
        admitted=m["admit_operation"](origin,eid,op,cfg["steps"],template,{},scope,mandate,program=program)
        revision=admitted["modular_configuration"]["operation_revision_sha256"]
        readback=m["program_admission_readback"]
        expected={"execution_program":pin,"operation_program":pin,
                  "operation_revision_sha256":revision}
        self.assertEqual(admitted["admission"]["outcome"],"ADMITTED")
        self.assertEqual(admitted["program_admission_readback"],expected)
        self.assertEqual(readback(origin,eid,pin,revision),expected)
        with self.assertRaisesRegex(RuntimeError,"NATIVE_PROGRAM_ADMISSION_READBACK_REQUIRED"):
            readback(origin,"POLICY-PROBE-OLD",pin,revision)
        wrong=copy.deepcopy(pin)
        wrong["stage_id"]="next"
        with self.assertRaisesRegex(RuntimeError,"NATIVE_PROGRAM_ADMISSION_READBACK_REQUIRED"):
            readback(origin,eid,wrong,revision)
        with self.assertRaisesRegex(RuntimeError,"NATIVE_PROGRAM_ADMISSION_READBACK_REQUIRED"):
            readback(origin,eid,pin,"f"*64)
        foreign=SimpleNamespace(sql=sql,run=origin.run+"-foreign")
        with self.assertRaisesRegex(RuntimeError,"NATIVE_PROGRAM_ADMISSION_READBACK_REQUIRED"):
            readback(foreign,eid,pin,revision)
        self.assertEqual(readback(origin,eid,pin,revision),expected)
        print("LF_PROGRAM_ORIGIN_PG17=ADMITTED_PINNED_READBACK; NEGATIVES=4/4; AUTHORITY_FIXTURE=true",flush=True)

        # Real PG17 origin and different admitted successor. The authenticated
        # GitHub exit/terminal fixture models transport only, not a live judgment.
        import io
        import zipfile
        def sha(value):
            return hashlib.sha256(value.encode()).hexdigest()
        # Material repair pins in the origin's actual admitted execution.
        for number in (1,2,3):
            sql("""WITH a AS (
              INSERT INTO private.lf_operation_step_attempts_v1
                (execution_id,step_id,step_order,attempt_no,tg_op,step_status,operation_code,
                 target_code,contract_source,identity_verifiable,effect_class,outcome,
                 build_sha256,artifact_sha256,evaluation_sha256,build_inputs,build_inputs_complete,
                 reuse_decision,harness_overhead_ms)
              VALUES(:'eid',:'cursor',1,:'n'::int,'INSERT','BLOCKED',:'op',:'head',
                'PINNED_REVISION',true,'COGNITIVE_RESULT','FAIL',:'hash',:'hash',:'hash',
                '{}'::jsonb,true,'FULL_BUILD_AND_JUDGE',0) RETURNING attempt_id
            ), p AS (
              SELECT attempt_id,jsonb_build_object('step_id',:'cursor',
                'refusal',jsonb_build_object('attempt_id',attempt_id)) AS payload FROM a
            ) INSERT INTO private.lf_execution_pins_v1
                (execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
              SELECT :'eid','ARTIFACT','native-repair:'||attempt_id,
                private.lf_canonical_sha256_v1(payload),payload,
                (SELECT stage FROM private.lf_lifecycle_stages_v1 WHERE code='RECOVERY') FROM p;
              SELECT to_jsonb(true);""",eid,steps[0]["step_id"],n=str(number),op=op,hash=sha(nonce+str(number)))
        origin_init={**admitted,"direct_mandate":mandate,"local_parent_execution_id":eid}
        proof=m["recovery_continuity_checkpoint"](origin,eid,[],None,origin_init)
        self.assertEqual(proof["attempts_used"],3)
        self.assertEqual(proof["program_binding"],pin)
        receipt={"state":"LOCAL_PG17_NATIVE_OPERATION_COMPLETED","execution_id":eid,
            "head_sha":head,"run_id":origin.run,"effect_authority":False,
            "recovery_continuity":proof,"exit_gate":{"state":"TERMINAL_READBACK_VERIFIED",
                "execution_id":eid,"open_dispatches":0,"lease_held":False,"effect_authority":False}}
        receipt_sha=sha(m["compact"](receipt)+"\n")
        exit_material={"action":"CONTINUE_CANONICAL_NEXT_CONTRACT","execution_id":eid,
            "head_sha":head,"run_id":origin.run,"receipt_sha256":receipt_sha,
            "local_mandate":mandate,"global_completion_attested":False,"effect_authority":False,
            "program":{**{k:pin[k] for k in ("program_sha256","plan_path","plan_ref","plan_sha256","stage_id")},
                       "stage_closed":True}}
        exit_body=api["EXIT_PREFIX"]+m["compact"](exit_material)
        comment_id=1
        receipt["continuation_handoff"]={"state":"DELIVERED_NOT_CONSUMED","comment_id":comment_id,
            "body_sha256":sha(exit_body),"material":exit_material}
        raw=io.BytesIO()
        with zipfile.ZipFile(raw,"w",compression=zipfile.ZIP_DEFLATED) as z:
            z.writestr("native-issue-dispatch-receipt.json",m["compact"](receipt)+"\n")
        archive=raw.getvalue()
        # Fixture run id must be numeric for the existing archive transport.
        # Use the exact origin run string in both metadata and receipt.
        run_meta={"id":origin.run,"head_sha":head,"status":"completed","conclusion":"success",
            "run_attempt":1,"event":"pull_request","head_repository":{"full_name":origin.repo},
            "head_branch":origin.branch,"pull_requests":[{"number":origin.pr_number}]}
        artifact_meta={"id":1,"name":"lf-native-issue-receiver-receipt","expired":False,
            "digest":"sha256:"+hashlib.sha256(archive).hexdigest(),
            "workflow_run":{"id":origin.run,"head_sha":head}}
        target=SimpleNamespace(sql=sql,repo=origin.repo,head=head,event_sha=head,
            run=origin.run+"-next",branch=origin.branch+"-next",pr_number=origin.pr_number+1,issue=origin.issue)
        def target_gh(path):
            if path==f"repos/{target.repo}/issues/comments/{comment_id}":
                return {"id":comment_id,"user":{"login":"github-actions[bot]"},
                    "issue_url":f"https://api.github.com/repos/{target.repo}/issues/{target.issue}","body":exit_body}
            return origin_gh(path)
        target.gh=target_gh
        successor_cfg=copy.deepcopy(cfg)
        successor_cfg["program"].update(stage_id="next",closes_stage=False)
        successor_cfg["predecessors"]=[{"exit_comment_id":comment_id,"receipt_sha256":receipt_sha}]
        successor_mandate=m["direct_mandate_identity"](target,successor_cfg)
        successor_program=api["verify_program_stage"](target,successor_cfg,successor_mandate)
        successor_pin=m["admitted_program_binding"](successor_program)
        predecessor=successor_program["predecessors"][0]
        helper=runpy.run_path(str(runtime/"native_response.py"))
        verify=helper["read_program_recovery_archive"]
        prior=verify(archive,artifact_meta,run_meta,exit_material,predecessor,successor_pin,successor_mandate)
        self.assertEqual(prior["proof"],proof)
        self.assertEqual(prior["proof"]["attempts_used"],3)
        self.assertEqual(m["consolidate_recovery_archives"]([],prior),prior)
        with self.assertRaisesRegex(ValueError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
            verify(archive+b"bad",artifact_meta,run_meta,exit_material,predecessor,successor_pin,successor_mandate)
        with self.assertRaisesRegex(ValueError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
            verify(archive,artifact_meta,run_meta,exit_material,predecessor,
                   dict(successor_pin,program_sha256="f"*64),successor_mandate)
        with self.assertRaisesRegex(ValueError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
            verify(archive,artifact_meta,run_meta,dict(exit_material,receipt_sha256="f"*64),
                   predecessor,successor_pin,successor_mandate)
        target_eid=eid+"-NEXT"
        target_op=op+"_NEXT"
        target_init=m["admit_operation"](target,target_eid,target_op,successor_cfg["steps"],template,{},scope,
                                         successor_mandate,program=successor_program)
        self.assertEqual(m["recovery_attempts_readback"](target,target_eid,[]),0)
        with self.assertRaisesRegex(RuntimeError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
            m["bind_prior_recovery"](target,target_eid,successor_mandate,
                {**prior,"program_transfer":{**prior["program_transfer"],"program_binding":dict(successor_pin,stage_id="foreign")}})
        m["bind_prior_recovery"](target,target_eid,successor_mandate,prior)
        used=m["recovery_attempts_readback"](target,target_eid,[])
        self.assertEqual(used,3)
        # The same guard invoked by consume_operation before any repair dispatch.
        policy_consumer=make.__globals__
        with self.assertRaisesRegex(RuntimeError,"REPAIR_BUDGET_EXHAUSTED"):
            m["require_recovery_budget"](policy_consumer,target_init["modular_configuration"]["snapshot"]["policy_payload"],used)
        self.assertEqual(m["recovery_attempts_readback"](target,target_eid,[]),3)
        target_proof=m["recovery_continuity_checkpoint"](target,target_eid,[],None,
            {**target_init,"direct_mandate":successor_mandate,"local_parent_execution_id":target_eid,
             "prior_recovery":prior})
        self.assertEqual(target_proof["attempts_used"],3)
        self.assertEqual(target_proof["ledger_readback"]["inherited_attempts_used"],3)
        self.assertEqual(target_proof["prior_archive_digest"],artifact_meta["digest"])
        self.assertFalse(target_proof["historical_approvals_transfer"])
        print("LF_PROGRAM_D07_PG17=3_INHERITED; FOURTH_REPAIR_REFUSED; EXACT_ARCHIVE; AUTHORITY_FIXTURE=true",flush=True)

        # Use the complete admitted PG17 snapshot for both native call shapes.
        # Neither the ordinary contract nor its repair receives an event list.
        pinned = m["modular_policy_readback"](carrier, "POLICY-PROBE-OLD")["snapshot"]["policy_payload"]
        markers = {
            "ci": ("CI EN CURSO:", "NO_LOGS_WHILE_IN_PROGRESS:", "WORK_WHILE_CI_RUNS:"),
            "parent": ("PARENT_EXECUTION_ENSURE_ACTIVE", "CIERRE JERÁRQUICO:"),
            "learning": ("APRENDIZAJE PREVENTIVO:",),
        }
        minimum = copy.deepcopy(pinned)
        for key in markers:
            minimum["modules"][key]["activation"] = "DISABLED"
        for action in ("CONTINUE_CANONICAL_NEXT_CONTRACT", "RESOLVE_CAUSE_REUSE_AND_RESUBMIT"):
            def render(payload, events=()):
                return make(action, "instruction", "acceptance", policy=payload, authorized_events=events)

            original = render(pinned)
            legacy = copy.deepcopy(pinned)
            for key in markers:
                del legacy["modules"][key]
            if all(pinned["modules"][k]["activation"] == "CONDITIONAL" for k in markers):
                self.assertEqual(original, render(legacy))
            off = render(minimum)
            self.assertLess(len(off["instruction"]), len(render(legacy)["instruction"]))
            self.assertFalse(off["effect_authority"])
            for invariant in ("INTEGRACIÓN MATERIAL:", "La admisión no otorga autoridad de efecto.",
                              "CANONICAL_CLAIM_RESPONSE_REQUIRED", "CLAIM sin EVALUATE no es",
                              "valida claim, fence, pin y head", "No confundas el cierre local",
                              "Exige cierre canónico o BLOCKED_*", "ZERO_COST_ONLY"):
                self.assertIn(invariant, off["instruction"])
            for key in markers:
                with self.subTest(action=action, module=key):
                    enabled = copy.deepcopy(minimum)
                    enabled["modules"][key]["activation"] = "ENABLED"
                    on = render(enabled)
                    self.assertFalse(on["effect_authority"])
                    for other, other_labels in markers.items():
                        for label in other_labels:
                            self.assertNotIn(label, off["instruction"])
                            self.assertEqual(label in on["instruction"], other == key)
                            self.assertEqual(label in original["instruction"],
                                             pinned["modules"][other]["activation"] != "DISABLED")
                    if minimum["modules"][key]["required"]:
                        self.assertEqual(on, render(minimum, (minimum["modules"][key]["when"],)))
                    enabled["modules"][key]["activation"] = "DISABLED"
                    self.assertEqual(off, render(enabled))
        self.assertEqual(pinned, source["policy_payload"])
        code = policy["policy_code"]
        sql("""BEGIN;
          UPDATE public.lf_policy_versions SET status='SUPERSEDED'
            WHERE policy_code=:'code' AND status='ACTIVE';
          INSERT INTO public.lf_policy_versions
            (policy_code,policy_version,policy_payload,policy_sha,status,source_ref)
          SELECT :'code',p->>'policy_version',p,private.lf_sha256_jsonb_v1(p),
            'ACTIVE','sandbox://policy-revision-probe'
          FROM (VALUES (:'payload'::jsonb)) AS data(p);
          SELECT to_jsonb(true);
          COMMIT;""", code=code, payload=json.dumps(successor))
        after = m["admit_operation"](carrier, "POLICY-PROBE-NEW", "OP_POLICY_PROBE_NEW", steps,
                                     template, {}, scope)["modular_configuration"]
        self.assertEqual(after["snapshot"]["policy_payload"], successor)
        self.assertNotEqual(after["snapshot"]["policy_sha"], before["snapshot"]["policy_sha"])
        self.assertEqual(template(successor), template(policy))
        self.assertEqual(m["modular_policy_readback"](carrier, "POLICY-PROBE-OLD"), before)
        sql("""BEGIN;
          UPDATE public.lf_policy_versions SET status='RETIRED'
            WHERE policy_code=:'code' AND status='ACTIVE';
          UPDATE public.lf_policy_versions SET status='ACTIVE'
            WHERE policy_code=:'code' AND policy_version=:'stable';
          SELECT to_jsonb(true);
          COMMIT;""", code=code, stable=policy["policy_version"])
        self.assertEqual(m["modular_policy_source"](carrier, "policy-probe", scope), source)
        self.assertEqual(m["modular_policy_readback"](carrier, "POLICY-PROBE-NEW"), after)
        # D03: capture real historical references at a fresh no-effect admission.
        subprocess.run([*psql, "-f", str(runtime / "d03_pinned_reference_fixture.sql")],
                       cwd=root, check=True, capture_output=True, timeout=30)
        old_pin=sql("""SELECT private.lf_harness_normative_reference_readback_v1(:'eid','E4');""",
                    "POLICY-PROBE-OLD")
        self.assertEqual(old_pin["reason"],"PINNED_NORMATIVE_REFERENCE_SNAPSHOT_MISSING")
        new_eid="POLICY-PROBE-PINNED-NORMATIVE"
        declared=sql("""BEGIN;
          UPDATE public.lf_operation_contracts SET allowed=allowed||jsonb_build_object(
            'lifecycle',jsonb_build_object('domain','plataforma','events',jsonb_build_array(
             jsonb_build_object('step_id','policy_readback','event_code','STEP_EVIDENCE','harness_action','PRODUCE',
              'event_contract_sha256',repeat('e',64),'step_contract_sha256',private.lf_step_contract_set_v1(operation_code)->>'policy_readback'))))
          WHERE operation_code='OP_POLICY_PROBE_OLD' AND allowed ? 'native_continuation_template';
          INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,idempotency_key,request_sha256,created_by_execution_id)
          SELECT :'eid',operation_code,target_type,:'eid',target_repo,target_path,'IN_PROGRESS',manifest,:'eid',request_sha256,:'eid'
          FROM public.lf_operation_execution WHERE execution_id='POLICY-PROBE-OLD';
          SELECT public.lf_execution_admit_v1(:'eid',(SELECT manifest->'observed_facts'
            FROM public.lf_operation_execution WHERE execution_id=:'eid'));
          COMMIT;""",new_eid)
        self.assertEqual(declared["outcome"],"ADMITTED",declared)
        query="""SELECT private.lf_harness_normative_reference_readback_v1(:'eid',:'stage');"""
        refs=sql(query,new_eid,stage="E4")
        self.assertEqual(refs["state"],"PINNED_REFERENCES_RESOLVED",refs)
        self.assertEqual(refs["historical_readback"]["status"],"REPLAYABLE_REFERENCES")
        self.assertFalse(refs["normative_calculated"])
        self.assertFalse(refs["effect_authority"])
        self.assertTrue(any(r["rule_code"]=="ZERO_COST_ONLY" and
                            r["applicability"]=="UNDETERMINED" for r in refs["manifest"]["rules"]))
        self.assertEqual(sql(query,new_eid,stage="E9")["state"],"UNDETERMINED")
        self.assertEqual(sql(query,new_eid,stage="E4"),refs)
        # Real published calculator, evaluated at the frozen timestamp.
        # Event declaration is a local fixture, not live producer/PEP authority.
        ctx=sql("""SELECT jsonb_build_object('operation_code',operation_code,
          'operation_revision_sha256',(private.lf_execution_pin_current_v1(:'eid','OPERATION_REVISION')).pin_sha256,
          'lifecycle_stage','E4','event_contract_ref','supabase://private/lf_event_type_contracts_v2/STEP_EVIDENCE',
          'event_contract_sha256',repeat('e',64),'event_contract_version',1,'effect_scope','NO_EFFECT',
          'domain','plataforma','harness_action','PRODUCE','occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
          'step_contract_sha256',(private.lf_execution_pin_current_v1(:'eid','STEP_CONTRACT_SET')).pin_payload->'steps'->>'policy_readback')
          FROM public.lf_operation_execution WHERE execution_id=:'eid';""",new_eid)
        occ={k:v for k,v in ctx.items() if k in ("operation_revision_sha256","event_contract_ref",
             "event_contract_sha256","event_contract_version","effect_scope","domain","harness_action","step_contract_sha256")}
        occ.update(schema_version="LF_HARNESS_OCCURRENCE_BINDING_V1",execution_id=new_eid,
                   step_id="policy_readback",event_id="sandbox://pinned-calculation-probe",
                   authority_receipt_ref="sandbox://fixture-authority",request_sha256="a"*64)
        context={k:v for k,v in ctx.items() if k!="step_contract_sha256"}
        evaluate="""SELECT private.lf_harness_normative_calculate_pinned_v1(:'eid','E4',:'context'::jsonb,:'occ'::jsonb,'[]'::jsonb);"""
        pinned=sql(evaluate,new_eid,context=json.dumps(context),occ=json.dumps(occ))
        self.assertEqual(pinned["basis"],"PINNED")
        self.assertEqual(pinned["status"],"UNDETERMINED",pinned)
        self.assertEqual(pinned["calculation"]["manifest"]["at_utc"],refs["manifest"]["at_utc"])
        self.assertEqual(pinned["calculation"]["manifest"]["rules"][0]["digest"],refs["manifest"]["rules"][0]["digest"])
        self.assertEqual(pinned["historical_readback"]["status"],"REPLAYABLE_REFERENCES")
        self.assertFalse(pinned["fact_authority_verified"])
        self.assertFalse(pinned["effect_authority"])
        self.assertFalse(pinned["evidence_registered"])
        self.assertEqual(pinned["observation_readback"]["observations"],[])
        self.assertEqual(pinned["evidence_material"]["occurrence"],occ)
        injected=sql(evaluate.replace("'[]'::jsonb",":'refs'::jsonb"),new_eid,context=json.dumps(context),
                     occ=json.dumps(occ),refs=json.dumps([{"facts":{"contract_input_shape_valid":True}}]))
        self.assertEqual(injected["status"],"UNDETERMINED",injected)
        self.assertIn(injected["reason"],("PINNED_EVIDENCE_UNRESOLVED","PINNED_OBSERVATION_READER_UNAVAILABLE"))
        wrong=dict(occ,step_contract_sha256="f"*64)
        self.assertEqual(sql(evaluate,new_eid,context=json.dumps(context),occ=json.dumps(wrong))["reason"],"PINNED_NORMATIVE_CONTEXT_MISMATCH")
        drift=sql("""BEGIN;
          DELETE FROM plataforma.nucleo_aplicaciones WHERE regla='ZERO_COST_ONLY';
          SELECT private.lf_harness_normative_calculate_pinned_v1(:'eid','E4',:'context'::jsonb,:'occ'::jsonb,'[]'::jsonb);
          ROLLBACK;""",new_eid,context=json.dumps(context),occ=json.dumps(occ))
        self.assertEqual(drift["reason"],"PINNED_NORMATIVE_REFERENCE_DRIFT",drift)
        self.assertEqual(sql(evaluate,new_eid,context=json.dumps(context),occ=json.dumps(occ)),pinned)
        print("D03_PINNED_CALCULATION_READBACK="+json.dumps(pinned),flush=True)
        print("D03_PINNED_REFERENCE_READBACK="+json.dumps(refs),flush=True)
        print("NATIVE_PG17_POLICY_REPLAY=" + json.dumps({
            "stable": policy["policy_version"], "stable_sha": before["snapshot"]["policy_sha"],
            "successor": successor["policy_version"], "successor_sha": after["snapshot"]["policy_sha"],
            "old_pin_verified_after_switch": True, "new_pin_verified_after_restore": True,
            "identical_projection": True, "stable_restored": True,
        }), flush=True)


        # Real external recovery on this same isolated PG17 service, through
        # actual admission, operation revision and the existing pin ledger.
        # The adapter materializes only a disposable source candidate, never
        # changes a committed file, actual registry, or productive database.
        self.verify_external_recovery_pg17(carrier, psql, template, root)

    def verify_native_flow_durable_pg17(self,carrier,template,scope):
        # Same real sandbox schema, admission and dispatch; two distinct
        # mandate identities exercise the generic budget, not profile grants.
        policy={"max_children":2,"max_depth":2,"max_steps":4,"max_open_dispatches":4,
                "max_inflight":1,"max_waiting":1,"batch_size":1,"min_start_interval_ms":1,
                "max_wait_seconds":5,"max_exchanges":4,"max_cognitive_requests":2,
                "max_request_bytes":1000,"max_read_retries":1,"backoff_base_ms":1000,
                "backoff_cap_ms":2000,"circuit_failures":1}
        path="sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/operational.sql"
        def setup(label,sha,flow_policy=policy,target=carrier):
            eid="FLOW-PROBE-"+label.upper()
            mandate={"scope":scope,"mandate_sha256":sha,"repository":target.repo,
                     "branch":"candidate","pr_number":1,"tracking_issue":1}
            steps=[{"step_id":"discover","purpose":label+" discovers a dependency",
                    "criteria":["Select the required method"],"source_paths":[path]},
                   {"step_id":"integrate","purpose":"Return required evidence",
                    "criteria":["Retain responsibility"],"source_paths":[path]}]
            leaf={"step_id":"method","purpose":"Bounded work unit","criteria":["Return result"],"source_paths":[path]}
            for step in steps+[leaf]:
                step.update(kind="EVALUATE",evidence_refs=["fixture://flow-probe"])
            env,_=m["dynamic_dependency_envelope"](target,eid,
                [{"discovery_step":"discover","criterion":"Select the required method","choices":["method"]}],
                [leaf],steps,flow_policy=flow_policy)
            init=m["admit_operation"](target,eid,"OP_"+eid.replace("-","_"),steps,template,{},scope,
                                      mandate,dynamic_envelope=env)
            offer=init["offer"]
            binding={"execution_id":eid,"parent_execution_id":eid,"dispatch_id":offer["offer"]["dispatch_id"],
                "cursor_step":"discover","phase":"CLAIM","head_sha":target.head,"run_id":target.run,
                "mandate_sha256":sha,"offer_sha256":offer["offer_sha256"]}
            return eid,mandate,binding
        make=lambda: m["NativeFlowGate"](policy)
        root,mandate,binding=setup("profile_task","1"*64)
        alt,alt_mandate,alt_binding=setup("skill_capacity","2"*64)
        gate=make();gate.attach(carrier,root,mandate)
        # Reserve before the effect; discard the Python gate without settlement.
        # The real PG17 row and its request digest stay unchanged.
        from concurrent.futures import ThreadPoolExecutor
        peer=make();peer.attach(carrier,root,mandate)
        with ThreadPoolExecutor(max_workers=2) as pool:
            outcomes=list(pool.map(lambda g:g.durable_call("RESERVE",binding,size=3),(gate,peer)))
        self.assertCountEqual([v["state"] for v in outcomes],["VERIFIED","BLOCKED"])
        self.assertEqual(next(v for v in outcomes if v["state"]=="BLOCKED")["code"],
                         "NATIVE_FLOW_RESERVATION_ALREADY_EXISTS")
        lost=make();lost.attach(carrier,root,mandate)
        self.assertEqual(lost.snapshot()["request_bytes_reserved"],3)
        self.assertEqual(lost.snapshot()["durable_readback"]["unsettled_reservations"],1)
        self.assertEqual(lost.durable_call("RESERVE",binding,size=3)["code"],"NATIVE_FLOW_RESERVATION_ALREADY_EXISTS")
        self.assertEqual(lost.durable_call("RESERVE",alt_binding,size=3)["code"],"NATIVE_FLOW_DURABLE_BINDING_REQUIRED")
        self.assertEqual(lost.durable_call("SETTLE",binding,outcome="TRANSPORT_FAILURE")["state"],"VERIFIED")
        resumed=make();resumed.attach(carrier,root,mandate)
        self.assertTrue(resumed.snapshot()["circuit_open"])
        self.assertEqual(resumed.snapshot()["exchanges_reserved"],1)
        self.assertEqual(resumed.snapshot()["durable_readback"]["unsettled_reservations"],1)
        self.assertEqual(resumed.durable_call("SETTLE",binding,outcome="SUCCESS")["code"],"NATIVE_FLOW_DURABLE_SETTLEMENT_REQUIRED")
        self.assertEqual(resumed.durable_call("RECONCILE",binding)["code"],"NATIVE_FLOW_RECONCILIATION_CANONICAL_PROOF_REQUIRED")
        def canonical_claim(eid,binding):
            return carrier.sql("""SELECT public.lf_native_sandbox_claim_v1(:'eid',:'did'::bigint,:'offer',
                  'native:flow-probe','github://sandbox/policy-probe/issues/comments/111',240);""",
                  eid,"",did=str(binding["dispatch_id"]),offer=binding["offer_sha256"])
        claimed=canonical_claim(root,binding)
        self.assertEqual(claimed["state"],"CLAIMED")
        reconciled=resumed.reconcile(binding)
        self.assertEqual(reconciled["canonical_proof_sha256"],claimed["contract_pin_sha256"])
        self.assertEqual(reconciled["unsettled_reservations"],0)
        self.assertEqual(reconciled["request_bytes_reserved"],3)
        self.assertTrue(reconciled["circuit_open"])
        self.assertEqual(resumed.durable_call("RECONCILE",binding)["code"],"NATIVE_FLOW_RECONCILIATION_RESERVATION_REQUIRED")
        with self.assertRaisesRegex(RuntimeError,"NATIVE_FLOW_CIRCUIT_OPEN"):
            resumed.slot(binding,lambda:self.fail("open circuit cannot dispatch"),None)
        with self.assertRaisesRegex(RuntimeError,"NATIVE_FLOW_PRIOR_CARRIER_RECONCILIATION_REQUIRED"):
            make().attach(carrier,alt,alt_mandate,prior={"lost_database":True})
        other=make();other.attach(carrier,alt,alt_mandate)
        self.assertEqual(other.snapshot()["exchanges_reserved"],0)
        self.assertFalse(other.snapshot()["circuit_open"])
        other.slot(alt_binding,lambda:other.publication(alt_binding,"xyz",None,emit=lambda:"ok"),None)
        fresh=make();fresh.attach(carrier,alt,alt_mandate)
        self.assertEqual(fresh.snapshot()["request_bytes_reserved"],3)
        self.assertEqual(fresh.snapshot()["durable_readback"]["unsettled_reservations"],0)
        other_claim=canonical_claim(alt,alt_binding)
        eval_binding={**alt_binding,"phase":"EVALUATE","contract_pin_sha256":other_claim["contract_pin_sha256"],
                      "dispatch_claim_sha256":other_claim["dispatch_claim_sha256"],
                      "lease_fence":other_claim["dispatch_claim"]["lease_fence"]}
        self.assertEqual(fresh.durable_call("RESERVE",eval_binding,size=4)["state"],"VERIFIED")
        self.assertEqual(fresh.durable_call("SETTLE",eval_binding,outcome="ISOLATED")["unsettled_reservations"],1)
        self.assertEqual(fresh.durable_call("RECONCILE",eval_binding)["code"],"NATIVE_FLOW_RECONCILIATION_CANONICAL_PROOF_REQUIRED")
        # Deterministic fixture material, not a new model call or a real profile
        # approval. Exercise the existing leased recorder and settlement in PG17.
        answer={"verdict":"PASS","findings":[{"criterion":"Select the required method","verdict":"PASS",
                   "reason":"SELECT method: fixture contract requires the bounded work unit",
                   "evidence_ref":"fixture://flow-probe"}]}
        digest=carrier.sql("SELECT to_jsonb(private.lf_canonical_sha256_v1(:'answer'::jsonb));",alt,"",
                           answer=json.dumps(answer))
        ref="github://sandbox/policy-probe/issues/comments/112"
        evidence={"native_judgment":answer,"native_receipt":{"dispatch_id":eval_binding["dispatch_id"],
            "lease_fence":eval_binding["lease_fence"],"contract_pin_sha256":eval_binding["contract_pin_sha256"],
            "dispatch_claim_sha256":eval_binding["dispatch_claim_sha256"],"response_ref":ref,
            "judgment_sha256":digest,"native_owner_verified":True,"independence_attested":False}}
        consumed=carrier.sql(r"""BEGIN;
            SET LOCAL ROLE service_role;
            SELECT public.lf_harness_record_step_leased_v1(:'eid',:'cursor',:'ref',:'evidence'::jsonb,:'eid',
                'native:flow-probe',:'fence'::bigint) AS result \gset
            SELECT public.lf_native_sandbox_settle_v1(:'eid',:'did'::bigint,'native:flow-probe',:'fence'::bigint,:'result'::jsonb);
            COMMIT;""",alt,"discover",ref=ref,evidence=json.dumps(evidence),
            fence=str(eval_binding["lease_fence"]),did=str(eval_binding["dispatch_id"]))
        self.assertEqual(consumed["state"],"CONSUMED")
        eval_reconciled=fresh.reconcile(eval_binding)
        self.assertEqual(eval_reconciled["canonical_proof_sha256"],consumed["receipt_sha256"])
        self.assertEqual(eval_reconciled["unsettled_reservations"],0)
        self.assertEqual(eval_reconciled["exchanges_reserved"],2)
        self.assertEqual(eval_reconciled["cognitive_requests_reserved"],1)
        self.assertEqual(eval_reconciled["request_bytes_reserved"],7)
        self.assertEqual(fresh.durable_call("RECONCILE",eval_binding)["code"],"NATIVE_FLOW_RECONCILIATION_RESERVATION_REQUIRED")
        pooled={**policy,"shared_pool":{"max_roots":3,"max_inflight":1,"max_exchanges":2,
                                         "max_cognitive_requests":2,"max_request_bytes":100}}
        pool_cases=[]
        for i,symbol in enumerate(("3","4","5")):
            eid,md,bind=setup("pool_"+str(i),symbol*64,pooled)
            g=m["NativeFlowGate"](pooled);g.attach(carrier,eid,md)
            pool_cases.append((g,eid,bind))
        # Reuse the disposable PG17 image already used by RecoveryLedgerPG17.
        # Two independent databases cannot share advisory locks; prove the
        # boundary and physical restore without simulating a global authority.
        import hashlib
        import subprocess
        import time
        import uuid
        from types import SimpleNamespace
        def docker(*args,input=None):
            result=subprocess.run(["docker",*args],input=input,capture_output=True,timeout=60)
            self.assertEqual(result.returncode,0,result.stderr.decode(errors="replace")[-4000:])
            return result.stdout
        source_ids=docker("ps","--filter","ancestor=postgres:17","--format","{{.ID}}").decode().splitlines()
        candidates=[]
        for cid in source_ids:
            probe=subprocess.run(["docker","exec",cid,"psql","-U","postgres","-d","postgres",
                  "-X","-Atq","-c","SELECT count(*) FROM public.lf_operation_execution WHERE execution_id='FLOW-PROBE-POOL_0'"],
                  capture_output=True,timeout=10)
            if probe.returncode==0 and probe.stdout.strip()==b"1":
                candidates.append(cid)
        self.assertEqual(len(candidates),1,"exact isolated source container required")
        def dump(cid):
            return docker("exec",cid,"pg_dump","-U","postgres","-d","postgres","-Fc")
        def open_copy(archive,digest):
            self.assertEqual(hashlib.sha256(archive).hexdigest(),digest)
            name="lf-flow-fixture-"+uuid.uuid4().hex
            docker("run","-d","--rm","--network","none","--pull","never","--name",name,
                   "-e","POSTGRES_PASSWORD=fixture-only","postgres:17")
            self.addCleanup(lambda:subprocess.run(["docker","rm","-f",name],capture_output=True,timeout=30))
            cmd=["docker","exec","-i","-e","PGPASSWORD=fixture-only",name,"psql","-h","127.0.0.1","-U","postgres","-d","postgres","-X","-Atq","-v","ON_ERROR_STOP=1"]
            for _ in range(60):
                probe=subprocess.run(cmd+["-c","SELECT 1"],capture_output=True,timeout=10)
                if probe.returncode==0 and probe.stdout.strip()==b"1":
                    break
                time.sleep(1)
            else:
                self.fail("isolated flow copy not ready")
            subprocess.run(cmd+["-c","CREATE ROLE anon NOLOGIN; CREATE ROLE authenticated NOLOGIN; CREATE ROLE service_role NOLOGIN;"],
                           check=True,capture_output=True,timeout=30)
            docker("exec","-i","-e","PGPASSWORD=fixture-only",name,"pg_restore","-h","127.0.0.1","-U","postgres","-d","postgres","--exit-on-error",input=archive)
            def copy_sql(query,eid="",cursor="",**extra):
                args=cmd.copy()
                for k,v in {"eid":eid,"cursor":cursor,"head":carrier.head,"event_sha":carrier.head,**extra}.items():
                    args.extend(["-v",k+"="+str(v)])
                result=subprocess.run(args,input=query,text=True,capture_output=True,timeout=30)
                self.assertEqual(result.returncode,0,result.stderr[-4000:])
                return json.loads(result.stdout)
            return name,SimpleNamespace(sql=copy_sql,repo=carrier.repo,head=carrier.head,event_sha=carrier.head,run=carrier.run)
        snapshot=dump(candidates[0])
        snapshot_sha=hashlib.sha256(snapshot).hexdigest()
        clone_name,clone=open_copy(snapshot,snapshot_sha)
        clone_gate=m["NativeFlowGate"](pooled)
        clone_root,clone_binding=pool_cases[0][1:]
        clone_mandate=pool_cases[0][0].durable[2]
        # A prior carrier is not a new execution authority, even with a
        # digest-matching backup; current governed entry must still refuse.
        with self.assertRaisesRegex(RuntimeError,"NATIVE_FLOW_PRIOR_CARRIER_RECONCILIATION_REQUIRED"):
            clone_gate.attach(clone,clone_root,clone_mandate,prior={"archive_sha256":snapshot_sha})
        # Deliberately exercise the low-level ledger in the disconnected
        # fixture to measure split-brain; no POST or model call is emitted.
        clone_gate=m["NativeFlowGate"](pooled)
        clone_gate.attach(clone,clone_root,clone_mandate)
        clone_reserved=clone_gate.durable_call("RESERVE",clone_binding,size=5)
        self.assertEqual(clone_reserved["state"],"VERIFIED")
        self.assertEqual(clone_reserved["unsettled_reservations"],1)
        def reserve(case): return case[0].durable_call("RESERVE",case[2],size=5)
        with ThreadPoolExecutor(max_workers=2) as pool:
            results=list(pool.map(reserve,pool_cases[:2]))
        self.assertCountEqual([r["state"] for r in results],["VERIFIED","BLOCKED"])
        win=next(i for i,r in enumerate(results) if r["state"]=="VERIFIED")
        self.assertEqual(results[win]["shared_pool_readback"]["unsettled_reservations"],1)
        self.assertEqual(clone_gate.durable_call("READ",{})["unsettled_reservations"],1)
        self.assertEqual(results[1-win]["code"],"NATIVE_FLOW_SHARED_POOL_INFLIGHT_LIMIT")
        g,eid,bind=pool_cases[win]
        self.assertEqual(g.durable_call("SETTLE",bind,outcome="ISOLATED")["unsettled_reservations"],1)
        self.assertEqual(reserve(pool_cases[1-win])["code"],"NATIVE_FLOW_SHARED_POOL_INFLIGHT_LIMIT")
        claimed_pool=canonical_claim(eid,bind)
        self.assertEqual(g.reconcile(bind)["canonical_proof_sha256"],claimed_pool["contract_pin_sha256"])
        h,_,next_binding=pool_cases[1-win]
        next_res=reserve(pool_cases[1-win])
        self.assertEqual(next_res["state"],"VERIFIED")
        self.assertEqual(next_res["shared_pool_readback"]["exchanges_reserved"],2)
        self.assertEqual(next_res["shared_pool_readback"]["request_bytes_reserved"],10)
        self.assertEqual(h.durable_call("SETTLE",next_binding,outcome="SUCCESS")["state"],"VERIFIED")
        exhausted=reserve(pool_cases[2])
        self.assertEqual(exhausted["code"],"NATIVE_FLOW_SHARED_POOL_EXCHANGE_LIMIT")
        # At least one independent reservation coexisted with the original
        # pool's winning reservation. This is a negative distributed-limit
        # result, not a claim of global coordination.
        self.assertEqual(clone_gate.durable_call("READ",{})["unsettled_reservations"],1)
        checkpoint=dump(clone_name)
        checkpoint_sha=hashlib.sha256(checkpoint).hexdigest()
        before_loss=clone_gate.durable_call("READ",{})
        docker("rm","-f",clone_name)
        with self.assertRaises(AssertionError):
            open_copy(checkpoint+b"corrupt",checkpoint_sha)
        restored_name,restored=open_copy(checkpoint,checkpoint_sha)
        recovered=m["NativeFlowGate"](pooled)
        recovered.attach(restored,clone_root,clone_mandate)
        after_loss=recovered.durable_call("READ",{})
        self.assertEqual(after_loss,before_loss)
        self.assertEqual(recovered.durable_call("RESERVE",clone_binding,size=5)["code"],
                         "NATIVE_FLOW_SHARED_POOL_INFLIGHT_LIMIT")
        print("NATIVE_FLOW_PHYSICAL_RESTORE_PG17="+json.dumps({
            "checkpoint_sha256":checkpoint_sha,"local_digest_verified":True,
            "source_container_removed":True,"same_root_readback":after_loss==before_loss,
            "unsettled_reservations":after_loss["unsettled_reservations"],
            "charged_exchanges":after_loss["exchanges_reserved"],
            "charged_bytes":after_loss["request_bytes_reserved"],
            "corrupt_archive_refused":True,"prior_carrier_entry_refused":True,
            "independent_pool_overcommit_reproduced":True,"global_limit_verified":False,
            "archive_authority":"LOCAL_FIXTURE_DIGEST_NOT_GOVERNED_ARTIFACT",
            "effect_authority":False}))
        print("NATIVE_FLOW_DURABLE_PG17="+json.dumps({
            "profile_task":resumed.snapshot(),"skill_capacity":fresh.snapshot(),
            "reconciliation":reconciled,"evaluation_reconciliation":eval_reconciled,"shared_pool":exhausted,
            "cross_mandate_refused":True,"replay_refused":True,"lost_db_reconciliation_required":True}))

        # Matched workload matrix using the same canonical admit/claim/leased
        # recorder/settle path and the same immutable global quota. Separate
        # run namespaces model independent budget authorities; the preceding
        # physical-container regression independently proves that boundary.
        # No actual POST, model, production profile, or token count.
        common={"max_roots":2,"max_inflight":2,"max_exchanges":4,
                "max_cognitive_requests":2,"max_request_bytes":12}
        def comparison(variant,workload):
            targets=[]
            for pos in range(2):
                suffix=str(pos) if variant=="DISTRIBUTED" else "common"
                target=SimpleNamespace(sql=carrier.sql,repo=carrier.repo,head=carrier.head,
                    event_sha=carrier.event_sha,run="matrix-"+variant+"-"+workload+"-"+suffix)
                local={**policy,"shared_pool":common,
                       "max_request_bytes":6 if variant=="HYBRID" else 12}
                label="matrix_"+variant+"_"+workload+"_"+str(pos)
                eid,md,bind=setup(label,hashlib.sha256(label.encode()).hexdigest(),local,target)
                g=m["NativeFlowGate"](local)
                g.attach(target,eid,md)
                targets.append((g,eid,bind))
            timings=[]
            def reserve_timed(g,bind,size):
                started=time.perf_counter()
                result=g.durable_call("RESERVE",bind,size=size)
                timings.append(round((time.perf_counter()-started)*1000,3))
                return result
            def work(case,eval_bytes):
                g,eid,bind=case
                claim_res=reserve_timed(g,bind,3)
                if claim_res["state"]!="VERIFIED":
                    return {"completed":False,"blocked_phase":"CLAIM","code":claim_res["code"]}
                proof=canonical_claim(eid,bind)
                self.assertEqual(proof["state"],"CLAIMED")
                self.assertEqual(g.reconcile(bind)["canonical_proof_sha256"],proof["contract_pin_sha256"])
                ev={**bind,"phase":"EVALUATE","contract_pin_sha256":proof["contract_pin_sha256"],
                    "dispatch_claim_sha256":proof["dispatch_claim_sha256"],"lease_fence":proof["dispatch_claim"]["lease_fence"]}
                result=reserve_timed(g,ev,eval_bytes)
                if result["state"]!="VERIFIED":
                    return {"completed":False,"blocked_phase":"EVALUATE","code":result["code"]}
                fixture_evidence={"native_judgment":answer,"native_receipt":{"dispatch_id":ev["dispatch_id"],
                    "lease_fence":ev["lease_fence"],"contract_pin_sha256":ev["contract_pin_sha256"],
                    "dispatch_claim_sha256":ev["dispatch_claim_sha256"],"response_ref":ref,
                    "judgment_sha256":digest,"native_owner_verified":True,"independence_attested":False}}
                recorded=carrier.sql(r"""BEGIN;
                    SET LOCAL ROLE service_role;
                    SELECT public.lf_harness_record_step_leased_v1(:'eid',:'cursor',:'ref',:'evidence'::jsonb,:'eid',
                        'native:flow-probe',:'fence'::bigint) AS result \gset
                    SELECT public.lf_native_sandbox_settle_v1(:'eid',:'did'::bigint,'native:flow-probe',:'fence'::bigint,:'result'::jsonb);
                    COMMIT;""",eid,"discover",ref=ref,evidence=json.dumps(fixture_evidence),
                    fence=str(ev["lease_fence"]),did=str(ev["dispatch_id"]))
                self.assertEqual(recorded["state"],"CONSUMED")
                self.assertEqual(g.reconcile(ev)["canonical_proof_sha256"],recorded["receipt_sha256"])
                return {"completed":True,"receipt_sha256":recorded["receipt_sha256"]}
            # Deliberately skew A first; B is not cancelled when A is blocked.
            # A's larger fixture payload is not silently shortened to fit.
            a=work(targets[0],9 if workload=="SKEW" else 3)
            b=work(targets[1],3)
            states=[case[0].durable_call("READ",{}) for case in targets]
            self.assertTrue(all(v["state"]=="VERIFIED" for v in states))
            charge=sum(v["request_bytes_reserved"] for v in states)
            return {"workers":[a,b],"completed_steps":int(a["completed"])+int(b["completed"]),
                    "reserved_bytes":charge,"overcommitted":charge>common["max_request_bytes"],
                    "reserved_exchanges":sum(v["exchanges_reserved"] for v in states),
                    "reserved_cognitive":sum(v["cognitive_requests_reserved"] for v in states),
                    "unsettled":sum(v["unsettled_reservations"] for v in states),
                    "reservation_attempts":len(timings),"reservation_wall_ms":timings}
        matrix={v:{w:comparison(v,w) for w in ("BALANCED","SKEW")}
                for v in ("CENTRAL","DISTRIBUTED","HYBRID")}
        for v in matrix:
            self.assertEqual(matrix[v]["BALANCED"]["completed_steps"],2)
            self.assertEqual(matrix[v]["BALANCED"]["reserved_bytes"],12)
        central=matrix["CENTRAL"]["SKEW"]
        distributed=matrix["DISTRIBUTED"]["SKEW"]
        hybrid=matrix["HYBRID"]["SKEW"]
        self.assertEqual([central["completed_steps"],central["reserved_bytes"],central["overcommitted"]],[1,12,False])
        self.assertEqual([distributed["completed_steps"],distributed["reserved_bytes"],distributed["overcommitted"]],[2,18,True])
        self.assertEqual([hybrid["completed_steps"],hybrid["reserved_bytes"],hybrid["overcommitted"]],[1,9,False])
        self.assertTrue(central["workers"][0]["completed"])
        self.assertEqual(central["workers"][1]["code"],"NATIVE_FLOW_SHARED_POOL_BYTES_LIMIT")
        self.assertEqual(hybrid["workers"][0]["code"],"NATIVE_FLOW_REQUEST_BYTES_EXHAUSTED")
        self.assertTrue(hybrid["workers"][1]["completed"])
        self.assertTrue(all(row["unsettled"]==0 for cases in matrix.values() for row in cases.values()))
        print("NATIVE_FLOW_ARCHITECTURE_MATRIX_PG17="+json.dumps({
            "quota":common,"matrix":matrix,"local_ceiling_is_pinned":True,
            "global_authority_per_run_only":True,"autonomous_partitions_not_qualified":True,
            "fixture_payload_bytes_not_tokens":True,"completed_unit":"discover_step_not_parent",
            "physical_split_brain_precedent":True,"effect_authority":False}))

    def verify_external_recovery_pg17(self, carrier, psql, template, root, ci_transition=None):
        import os
        import hashlib
        import json
        import subprocess
        import sys
        import tempfile
        import uuid

        assets=root/"sandbox/lf_contract_gate_test/transversal_assets"
        sys.path[:0]=[str(assets/"sandbox_construction"),str(assets/"capability_selector")]
        try:
            consumer=runpy.run_path(str(assets/"sandbox_construction/native_evaluation_consumer.py"))
        finally:
            del sys.path[:2]
        carrier.head_current=lambda: subprocess.check_output(["git","rev-parse","HEAD"],cwd=root,text=True).strip()==carrier.head
        carrier.branch="isolated-recovery-test"
        carrier.pr_number=37 if ci_transition else uuid.uuid4().int
        carrier.issue=uuid.uuid4().int
        logical=str(Path(__file__).resolve().relative_to(root))
        scope="PUBLIC_SOURCE_SANDBOX_NON_EFFECT"
        step={"step_id":"repair_external","purpose":"Repair the isolated material candidate",
              "criteria":["Actual gate revalidation"],"source_paths":[logical],
              "kind":"BUILD_CANDIDATE","allowed_paths":[logical]}
        config={"scope":scope,"steps":[step]}
        mandate=m["direct_mandate_identity"](carrier,config)
        eid="fixture-"+uuid.uuid4().hex
        init=m["admit_operation"](carrier,eid,"OP_EXTERNAL_"+uuid.uuid4().hex.upper(),[step],template,{},scope,mandate)
        init.update(direct_mandate=mandate,local_parent_execution_id=eid)
        def count():
            return m["recovery_attempts_readback"](carrier,eid,[])
        self.assertEqual(count(),0)
        digest=lambda value:hashlib.sha256(value.encode()).hexdigest()
        case={"field":"required_component","expected":"ready","literal":"FIXTURE_DECLARATION_INCOMPLETE"}
        if ci_transition:
            # Replay of #6128, run 50436965442. Local declaration only.
            case={"field":"7ff5b29cf2923a9f279639db858d878657645e0a5ed7ef0c2f99d0ebd74f9cd1",
                  "expected":"2174/2219","literal":"PASE_RECOVERY_TRACKING_SUBPROCESS_PRE_ADMISSION_SOURCE_PIN_MISMATCH"}
        class SQLAdapter:
            def __init__(self,path,descriptor,repair_enabled):
                self.path=path;self.desc=descriptor;self.repair_enabled=repair_enabled
                self.observed={};self.records=[];self.continued=[];self.applied=0
                self.path.write_text("{}",encoding="utf-8")
            def document(self): return json.loads(self.path.read_text(encoding="utf-8"))
            def execute_gate(self):
                data=self.path.read_text(encoding="utf-8")
                # Parameterize the gate from the declared expected value. The
                # database itself emits the refusal; no injected FAIL/PASS.
                field=self.desc["field"]; expected=self.desc["expected"]
                gate="""SELECT CASE WHEN (:'doc'::jsonb->>:'field') IS NOT DISTINCT FROM :'expected'
                  THEN 'PASS' ELSE 'FAIL' END;"""
                run=subprocess.run([*psql,"-v","doc="+data,"-v","field="+field,"-v","expected="+expected],
                    input=gate,text=True,capture_output=True,timeout=30)
                if run.returncode: raise RuntimeError(run.stderr)
                observed=run.stdout.strip()
                if observed=="PASS": return None,run
                if observed!="FAIL": raise RuntimeError("unexpected gate output")
                # Exact literal is emitted by PostgreSQL, not the adapter.
                failed=subprocess.run([*psql,"-v","doc="+data,"-v","field="+field,"-v","expected="+expected],
                    input="SELECT 1/(CASE WHEN (:'doc'::jsonb->>:'field') IS NOT DISTINCT FROM :'expected' THEN 1 ELSE 0 END);",
                    text=True,capture_output=True,timeout=30)
                if failed.returncode==0: raise RuntimeError("gate failure not reproduced")
                observation=m["observed_process_failure"](failed.stderr)
                inc=m["recovery_incident"](mandate="unadmitted:"+carrier.head,origin=self.desc["origin"],
                    literal=observation["literal"],artifact_sha256=digest(data),
                    evidence_ref="pg17://terminal/"+digest(failed.stderr),
                    observations={"field":field,"expected":expected,"actual":self.document().get(field)})
                self.observed[inc["artifact_sha256"]]=(inc,failed.returncode)
                return inc,failed
            def verify_incident(self,inc,authority):
                row=self.observed.get(inc["artifact_sha256"])
                return {"verified":bool(row and row==(inc,row[1]) and row[1]!=0),
                        "terminal":True,"incident":inc,"head_sha":carrier.head,"production_write":False}
            def inspect(self,inc,key):
                deps={"incident":["gate"],"gate":["declaration"],"declaration":[]}
                actual=self.document().get(self.desc["field"])
                return {"key":key,"state":"FAILED" if actual!=self.desc["expected"] else "SATISFIED",
                        "dependencies":deps[key],"dependencies_complete":True,
                        "evidence_ref":inc["evidence_ref"],"source_ref":logical,
                        "falsifier_ref":inc["evidence_ref"],"root_cause_verified":not deps[key]}
            def evaluate_knowledge(self,inc,hit):
                return {"applicable":hit["basis"]=="PATTERN" and self.desc["field"] not in self.document(),
                        "reason":"Missing reviewed successor pair for the verified transport hash"}
            def plan(self,inc,graph,authority):
                document=self.document()
                selection={}
                if ci_transition and self.repair_enabled:
                    recipe,=graph["ekb_guidance"]
                    # Take the frame pair from the case, never from the gate oracle.
                    import re
                    pair=re.search(self.desc["field"][:8]+r" y líneas verificadas (\d+/\d+)",recipe["evidence"])
                    if not pair or "conservar la versión anterior" not in recipe["prevention"]:
                        raise AssertionError("Missing reviewed successor evidence")
                    document[self.desc["field"]]=pair.group(1)
                    selection={"ekb_sha256":recipe["knowledge_sha256"]}
                elif self.repair_enabled: document[self.desc["field"]]=self.desc["expected"]
                else: document["independent_material_change"]=True
                self.candidate=json.dumps(document,sort_keys=True)
                return {**selection,"authority_verified":True,"mandate":inc["mandate"],"artifact_sha256":inc["artifact_sha256"],
                        "production_write":False,"paid_model_api_calls":0,"frontier":graph["minimum_frontier"],
                        "changed_paths":[logical],"delta_ref":"sha256:"+digest(self.candidate),
                        "authority_ref":authority["revision"]}
            def apply(self,inc,plan,reservation):
                self.path.write_text(self.candidate,encoding="utf-8")
                self.applied+=1
                return {"verified":self.path.read_text(encoding="utf-8")==self.candidate,
                        "delta_ref":plan["delta_ref"],"changed_paths":plan["changed_paths"],
                        "production_write":False,"paid_model_api_calls":0,
                        "artifact_sha256":digest(self.path.read_text(encoding="utf-8"))}
            def revalidate(self,inc,applied):
                failure,process=self.execute_gate()
                return {"terminal":True,"verified":True,"artifact_sha256":applied["artifact_sha256"],
                        "outcome":"FAIL" if failure else "PASS","incident":failure,
                        "evidence_ref":"pg17://terminal/"+digest(process.stdout+process.stderr)}
            def record(self,record): self.records.append(record)
            def continue_current(self,inc,validation): self.continued.append(validation)
        with tempfile.TemporaryDirectory() as tmp:
            first=SQLAdapter(Path(tmp)/"declaration.json",dict(case,origin="PASE"),True)
            incident,_=first.execute_gate()
            self.assertIsNotNone(incident)
            if ci_transition:
                from unittest.mock import patch
                runner=root/"scripts/lf_profile_native_resume.py"
                with patch.dict(os.environ,{"LF_PROFILE_EDGE_URL":"http://127.0.0.1:1"}):
                    ticks=runpy.run_path(str(runner))["harness_ci_dispatch_ticks"]
                material=incident["observations"]
                def derive(order):
                    bound=m["recovery_incident"](mandate=incident["mandate"],origin=incident["origin"],
                        literal=incident["literal"],artifact_sha256=incident["artifact_sha256"],
                        evidence_ref=incident["evidence_ref"],observations={
                        **material,**subject,"job_id":42,"conclusion":"failure","d06_repair_order":order,
                        "error_code":case["literal"],"root_cause_family":"R2_NO_VE"})
                    original,exit_code=first.observed[bound["artifact_sha256"]]
                    self.assertEqual(original,incident)
                    self.assertNotEqual(exit_code,0)
                    first.observed[bound["artifact_sha256"]]=(bound,exit_code)
                    return bound
                first.ci_incident=derive
                subject={"pr":carrier.pr_number,"head_sha":carrier.head,"repository":carrier.repo,
                         "run_id":"9001","run_attempt":1,"workflow_ref":".github/workflows/pase.yml","check_name":"PASE"}
                transitions=[]
                def send(request,headers):
                    self.assertLess(len(transitions),2)
                    failure,run=first.execute_gate()
                    observation=dict(subject,evidence_schema_version="ci-run-observation/v1",
                        status="completed",conclusion="failure" if failure else "success",
                        validation_report=None)
                    if failure:
                        self.assertEqual(failure,incident)
                        observation["validation_report"]={"verdict":"FAIL","failure_count":1,"domains_not_run":[],
                           "failures":[{"domain":"github_actions","code":"TESTING_OBLIGATIONS_CI_JOB_FAILED",
                           "action":"Correct the failed declaration","job_name":"declaration","job_id":42,"conclusion":"failure"}]}
                    else:
                        self.assertEqual(first.applied,1)
                        self.assertEqual(len(first.continued),1)
                        self.assertEqual(first.records[0]["revalidation"]["outcome"],"PASS")
                    reply=ci_transition(request,subject,observation)
                    transitions.append(reply)
                    return 200,{"result":reply,"outcome":"OK","effect_authority":False}
                status,reply=ticks({"execution_id":eid,"step_id":step["step_id"],"event":"ENTER",
                    "ci_run_id":subject["run_id"]},{},send=send,refresh=lambda:{},
                    admitted_recovery={"receiver":carrier,"execution_id":eid,"init":init,"consumer":consumer,"adapter":first})
                self.assertEqual(status,200,str(reply)[:750])
                self.assertEqual([x["decision"] for x in transitions],["REPAIR","ALLOW_WITH_UNDETERMINED"])
                self.assertEqual(transitions[0]["d06_ci"]["decision"],"CORREGIR")
                self.assertEqual(transitions[0]["occurrence"],transitions[1]["occurrence"])
                self.assertEqual(transitions[1]["occurrence_binding"]["phase"],"REUSED")
                self.assertNotEqual(transitions[0]["receipt_sha256"],transitions[1]["receipt_sha256"])
                rb,=reply["d07_readbacks"]
                self.assertEqual(rb["state"],"REVALIDATED")
                self.assertEqual(rb["budget_readback"]["attempts_used"],1)
                self.assertEqual(rb["ekb_used"]["code"],"NATIVE-REVIEWED-TRANSPORT-SUCCESSOR-PIN-MISMATCH-001")
                self.assertEqual(rb["ekb_used"]["delta_ref"],"sha256:"+digest(first.candidate))
                self.assertEqual(rb["ekb_used"]["knowledge_sha256"],rb["ekb"]["selected"]["knowledge_sha256"])
                print("D07_EKB_REPLAY",json.dumps(rb["ekb_used"]),flush=True)
                self.assertEqual(transitions[0]["d06_ci"]["applied"][0]["rule_code"],"ENF_CI_REJECTED")
                continuation=carrier.sql("SELECT public.lf_execution_continuation_decide_v1(:'eid');",eid,"")
                self.assertEqual((continuation["execution_id"],continuation["decision"]),(eid,"SAME_EXECUTION"))
                self.assertEqual(carrier.sql("SELECT private.lf_native_sandbox_offer_v1(:'eid');",eid,""),init["offer"])
                self.assertEqual(rb["order"]["transition_receipt_sha256"],transitions[0]["receipt_sha256"])
                print("D07_PG17_RETURN",json.dumps({"before":transitions[0]["receipt_sha256"],
                    "repair":rb["receipt_ref"],"after":transitions[1]["receipt_sha256"],
                    "event_id":rb["order"]["event_id"],"attempts_used":1}),flush=True)
                result=first.records[0]
            else:
                result=m["receive_external_incident"](incident,admitted={"receiver":carrier,"execution_id":eid,
                    "init":init,"consumer":consumer,"adapter":first})
            self.assertEqual(result["state"],"REVALIDATED")
            self.assertEqual(count(),1)
            self.assertEqual(first.applied,1)
            self.assertEqual(len(first.continued),1)
            self.assertEqual(result["learning_preparation"]["phase"],"PROPOSE_GOVERNED_LEARNING")
            # Different actual dependency and origin, same resolver/budget.
            second=SQLAdapter(Path(tmp)/"contract.json",
                              {"field":"provider_binding","expected":"bound","origin":"PG17"},False)
            incident,_=second.execute_gate()
            result=m["receive_external_incident"](incident,admitted={"receiver":carrier,"execution_id":eid,
                "init":init,"consumer":consumer,"adapter":second})
            self.assertEqual(result["state"],"NO_PROGRESS")
            self.assertEqual(result["enforcement"],"NATIVE_REPAIR_REPEATED_NO_PROGRESS")
            self.assertEqual(count(),2)
            self.assertEqual(second.applied,1)
            self.assertEqual(second.continued,[])
            self.assertEqual(second.records[0]["state"],"REVALIDATION_FAILED")
            proof=m["recovery_continuity_checkpoint"](carrier,eid,[],None,init)
            self.assertEqual(proof["attempts_used"],2)
            self.assertIn("external:child",proof["last_failures"])
            print("LF_EXTERNAL_RECOVERY_PG17 admitted=true material_repair=true revalidation=PASS budget=1,2 no_progress=true learning_candidate=true",flush=True)
        if not ci_transition:
            self.verify_governed_migration_recovery_pg17(carrier,psql,template,root,consumer)

    def verify_governed_migration_recovery_pg17(self,carrier,psql,template,root,consumer):
        import hashlib
        import json
        import re
        import subprocess
        import sys
        import tempfile
        import time
        import uuid

        replay_dir=root/"sandbox/lf_contract_gate_test/nucleo_ci"
        sys.path.insert(0,str(replay_dir))
        try:
            replay=runpy.run_path(str(replay_dir/"run_pg17.py"))["replay_governed_migration"]
        finally:
            del sys.path[0]
        digest=lambda text:hashlib.sha256(text.encode()).hexdigest()
        scope="PUBLIC_SOURCE_SANDBOX_NON_EFFECT"
        name=time.strftime("%Y%m%d%H%M%S",time.gmtime())+"_lf_recovery_probe.sql"
        logical="supabase/migrations/"+name
        step={"step_id":"repair_migration","purpose":"Qualify governed migration source only",
              "criteria":["Actual isolated SQL replay and terminal revalidation"],
              "source_paths":[logical],"kind":"BUILD_CANDIDATE","allowed_paths":[logical],
              "governed_source_operation":"ACTUALIZACION_DB_LF"}
        check=m["recovery_source_path_allowed"]
        self.assertTrue(check(logical,step,carrier.branch))
        self.assertFalse(check(logical,{k:v for k,v in step.items() if k!="governed_source_operation"},carrier.branch))
        self.assertFalse(check(logical,step,"main"))
        self.assertFalse(check(logical,dict(step,source_paths=[]),carrier.branch))
        self.assertFalse(check("supabase/migrations/../"+name,step,carrier.branch))
        self.assertFalse(check("supabase/functions/"+name,step,carrier.branch))
        self.assertTrue(check("sandbox/lf_contract_gate_test/probe.sql",{},carrier.branch))
        # Validate the real native step preparation against a tracked LF source.
        tracked=next(p for p in sorted((root/"supabase/migrations").glob("*_lf_*.sql"))
                     if m["governed_migration_source"](p.relative_to(root).as_posix()))
        tracked_ref=tracked.relative_to(root).as_posix()
        prepared=dict(step,source_paths=[tracked_ref],allowed_paths=[tracked_ref])
        m["prepare_steps"](carrier,root,[prepared])
        self.assertEqual(len(prepared["source_sha256"]),1)
        mandate=m["direct_mandate_identity"](carrier,{"scope":scope,"steps":[step]})
        eid="fixture-"+uuid.uuid4().hex
        init=m["admit_operation"](carrier,eid,"OP_EXTERNAL_"+uuid.uuid4().hex.upper(),
                                  [step],template,{},scope,mandate)
        init.update(direct_mandate=mandate,local_parent_execution_id=eid)
        self.assertEqual(m["recovery_attempts_readback"](carrier,eid,[]),0)

        def sql_runner(_container,sql,*,check=True):
            return subprocess.run(psql,input=sql,text=True,capture_output=True,
                                  check=check,timeout=30)

        with tempfile.TemporaryDirectory() as tmp:
            workspace=Path(tmp)
            path=workspace/logical
            path.parent.mkdir(parents=True)
            original="SELECT missing_value FROM (VALUES (7)) AS declared(required_value);\n"
            path.write_text(original,encoding="utf-8")
            class MigrationAdapter:
                def __init__(self):
                    self.failure=None;self.records=[];self.continued=[];self.applied=0
                def verify_incident(self,inc,authority):
                    observation=m["observed_process_failure"](self.failure.stderr)
                    actual=path.read_text(encoding="utf-8")
                    verified=(self.failure.returncode!=0
                              and inc["artifact_sha256"]==digest(actual)
                              and inc["literal"]==observation["literal"]
                              and inc["evidence_ref"]=="pg17://terminal-process/"+digest(self.failure.stderr)
                              and inc["observations"]["source_path"]==logical
                              and authority["governed_source_operation"]=="ACTUALIZACION_DB_LF")
                    return {"verified":verified,"terminal":True,"incident":inc,
                            "head_sha":carrier.head,"production_write":False}
                def inspect(self,inc,key):
                    actual=path.read_text(encoding="utf-8")
                    match=re.fullmatch(r"SELECT (\w+) FROM \(VALUES \(7\)\) AS declared\((\w+)\);\n",actual)
                    mismatch=bool(match and match[1]!=match[2] and match[1] in inc["literal"])
                    probe=sql_runner(None,"SELECT required_value FROM (VALUES (7)) AS declared(required_value);",check=False)
                    verified=mismatch and probe.returncode==0 and probe.stdout.strip()=="7"
                    deps=["source"] if key=="incident" else []
                    return {"key":key,"state":"FAILED" if mismatch else "UNKNOWN","dependencies":deps,
                            "dependencies_complete":verified,"root_cause_verified":verified and not deps,
                            "source_ref":logical,"evidence_ref":inc["evidence_ref"],
                            "falsifier_ref":"pg17://probe/"+digest(probe.stdout+probe.stderr)}
                def plan(self,inc,graph,authority):
                    actual=path.read_text(encoding="utf-8")
                    match=re.fullmatch(r"SELECT (\w+) FROM \(VALUES \(7\)\) AS declared\((\w+)\);\n",actual)
                    self.candidate=actual[:match.start(1)]+match[2]+actual[match.end(1):]
                    return {"authority_verified":True,"mandate":inc["mandate"],
                            "artifact_sha256":inc["artifact_sha256"],"production_write":False,
                            "paid_model_api_calls":0,"frontier":graph["minimum_frontier"],
                            "changed_paths":[logical],"delta_ref":"sha256:"+digest(self.candidate),
                            "authority_ref":authority["revision"]}
                def apply(self,inc,plan,reservation):
                    path.write_text(self.candidate,encoding="utf-8")
                    self.applied+=1
                    return {"verified":path.read_text(encoding="utf-8")==self.candidate,
                            "artifact_sha256":digest(path.read_text(encoding="utf-8")),
                            "delta_ref":plan["delta_ref"],"changed_paths":plan["changed_paths"],
                            "production_write":False,"paid_model_api_calls":0}
                def revalidate(self,inc,applied):
                    result=sql_runner(None,path.read_text(encoding="utf-8"),check=False)
                    if result.returncode!=0 or result.stdout.strip()!="7":
                        raise RuntimeError("governed migration probe revalidation failed")
                    return {"terminal":True,"verified":True,"outcome":"PASS",
                            "artifact_sha256":applied["artifact_sha256"],
                            "evidence_ref":"pg17://terminal/"+digest(result.stdout+result.stderr)}
                def record(self,record): self.records.append(record)
                def continue_current(self,inc,validation): self.continued.append(validation)
            adapter=MigrationAdapter()
            def admitted(container,source,result):
                self.assertEqual(source,path)
                self.assertNotEqual(result.returncode,0)
                adapter.failure=result
                return {"receiver":carrier,"execution_id":eid,"init":init,
                        "consumer":consumer,"adapter":adapter}
            failed,result=replay(None,path,original,admitted=admitted,
                                 source_root=workspace,sql_runner=sql_runner)
            self.assertNotEqual(failed.returncode,0)
            self.assertEqual(result["state"],"REVALIDATED")
            self.assertEqual(result["reservation"]["attempts_used"],1)
            self.assertEqual(m["recovery_attempts_readback"](carrier,eid,[]),1)
            self.assertEqual(adapter.applied,1)
            self.assertEqual(len(adapter.continued),1)
            self.assertTrue(result["revalidation"]["terminal"])
            self.assertEqual(result["revalidation"]["outcome"],"PASS")
            self.assertNotEqual(digest(original),digest(path.read_text(encoding="utf-8")))
            self.assertEqual(subprocess.check_output(["git","rev-parse","HEAD"],cwd=root,text=True).strip(),carrier.head)
            self.assertFalse((root/logical).exists())
            print("LF_GOVERNED_MIGRATION_RECOVERY_PG17 failed_source=true admitted=true budget=1/3 material_repair=true revalidation=PASS continuation=true original_head_unchanged=true",flush=True)

    def test_open_offer(self):
        self.offer={"state":"OPEN"}; self.reject("OFFER_NOT_CLOSED")
    def test_unconsumed(self):
        self.final["contracts_consumed"]=1; self.reject("CONTRACTS_PENDING")
    def test_foreign_execution(self):
        self.history[0]["receipt"]["execution_id"]="foreign"; self.reject("READBACK_MISMATCH")
    def test_wrong_fence(self):
        self.history[0]["receipt"]["lease_fence"]=0; self.reject("READBACK_MISMATCH")
    def test_unverified_attempt(self):
        self.final["attempts"][0]["identity_verifiable"]=False; self.reject("READBACK_MISMATCH")
    def test_next_cursor(self):
        self.history[-1]["receipt"]["next_cursor"]="pending"; self.reject("READBACK_MISMATCH")
    def test_live_lease(self):
        self.final["execution"]["lease"]["held"]=True; self.reject("EXECUTION_NOT_CLOSED")
    def test_missing_attempt(self):
        self.final["attempts"].pop(); self.reject("LEDGER_COUNT_MISMATCH")
    def test_wrong_contract(self):
        self.history[0]["receipt"]["contract_pin_sha256"]="d"*64; self.reject("READBACK_MISMATCH")
    def test_unconsumed_history(self):
        self.history[0]["receipt"]["state"]="CLAIMED_NOT_CONSUMED"; self.reject("READBACK_MISMATCH")
    def test_failure_checkpoint(self):
        class Receiver:
            head="candidate"; run="active"
            def sql(self,*args): return {"execution":{"status":"IN_PROGRESS"},"offer":{"state":"OPEN"}}
        c=checkpoint(Receiver(),self.eid,[],{"state":"OPEN"},"transport")
        self.assertEqual(c["exit_gate"]["state"],"NONTERMINAL_OR_UNVERIFIED")
        self.assertFalse(c["exit_gate"]["durable_resume_attested"])
        self.assertEqual(c["exit_gate"]["canonical_readback"]["offer"]["state"],"OPEN")
    def test_readback_unavailable(self):
        class Receiver:
            head="candidate"; run="active"
            def sql(self,*args): raise RuntimeError("unavailable")
        c=checkpoint(Receiver(),self.eid,[],{"state":"OPEN"},"timeout")
        self.assertIsNone(c["exit_gate"]["canonical_readback"])
        self.assertFalse(c["exit_gate"]["durable_resume_attested"])

class TrackingTransportCorrection(unittest.TestCase):
    def test_destination_must_be_an_open_owner_issue_not_a_pr(self):
        from types import SimpleNamespace
        issue={"state":"open","user":{"id":7}}
        receiver=SimpleNamespace(repo="fixture/recovery",issue=8,
            gh=lambda path: issue if "/issues/" in path else {"owner":{"id":7}})
        self.assertEqual(m["verify_native_tracking_issue"](receiver),7)
        for invalid in ({"pull_request":{}},{"state":"closed"},{"user":{"id":9}}):
            original=dict(issue)
            issue.update(invalid)
            with self.assertRaisesRegex(RuntimeError,"NATIVE_TRACKING_ISSUE_NOT_AUTHORIZED"):
                m["verify_native_tracking_issue"](receiver)
            issue.clear()
            issue.update(original)

    def test_only_exact_zero_progress_transport_archive_can_change_destination(self):
        from types import SimpleNamespace
        from copy import deepcopy
        import hashlib
        receiver=SimpleNamespace(repo="fixture/recovery",branch="fixture",pr_number=7,issue=8)
        config={"scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT","steps":[{"step_id":"review_source"}]}
        old=m["direct_mandate_identity"](receiver,config,tracking_issue=7)
        new=m["direct_mandate_identity"](receiver,config)
        head=hashlib.sha256(b"fixture head").hexdigest()[:40]
        digest="sha256:"+hashlib.sha256(b"fixture archive").hexdigest()
        run="41"
        reason="NATIVE_TRACKING_ISSUE_NOT_AUTHORIZED"
        proof={"mandate":old,"attempts_used":0,"last_failures":{},"prior_archive_digest":None,
               "local_parent_execution_id":"fixture-execution","effect_authority":False,
               "historical_approvals_transfer":False,
               "ledger_readback":dict.fromkeys(("total","verified","attempts_used","rejudges","inherited_attempts_used"),0)}
        prior={"proof":proof,"source_head_sha":head,"source_run_id":run,
               "archive_digest":digest,"effect_authority":False,
               "receipt":{"state":"NATIVE_OPERATION_NOT_COMPLETED","reason":reason,"history":[],
                          "execution_id":"fixture-execution",
                          "exit_gate":{"state":"NONTERMINAL_OR_UNVERIFIED","reason":reason,
                              "terminal_response_allowed":False,"durable_resume_attested":False,
                              "canonical_readback":{"execution":{"execution_id":"fixture-execution",
                                  "status":"IN_PROGRESS","lease":{"held":False,"fence":0},
                                  "ledger":{"attempts":0},"steps_clean":0},
                                  "offer":{"state":"OPEN","effect_authority":False,
                                      "offer":{"status":"QUEUED","execution_id":"fixture-execution",
                                               "head_sha":head,"run_id":run}}}}}}
        qualify=m["qualify_tracking_transport_correction"]
        corrected=qualify(prior,new)
        self.assertEqual(corrected["proof"],proof)
        self.assertEqual(corrected["archive_digest"],digest)
        self.assertEqual(corrected["tracking_transport_correction"]["target_mandate"],new)
        self.assertEqual(m["consolidate_recovery_archives"]([corrected]),corrected)
        successor={"proof":dict(proof,mandate=new,prior_archive_digest=digest),"archive_digest":"next"}
        self.assertEqual(m["consolidate_recovery_archives"]([corrected,successor]),successor)
        for mutation in ("attempt","claim","history","cause","predecessor","different_scope","same_issue"):
            bad=deepcopy(prior)
            target=deepcopy(new)
            if mutation=="attempt": bad["proof"]["attempts_used"]=1
            if mutation=="claim": bad["receipt"]["exit_gate"]["canonical_readback"]["offer"]["offer"]["status"]="CLAIMED"
            if mutation=="history": bad["receipt"]["history"]=[{"state":"CONSUMED"}]
            if mutation=="cause": bad["receipt"]["reason"]="OTHER"
            if mutation=="predecessor": bad["proof"]["prior_archive_digest"]=digest
            if mutation=="different_scope": target["branch"]="foreign"
            if mutation=="same_issue": target=old
            with self.subTest(mutation=mutation), self.assertRaisesRegex(RuntimeError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
                qualify(bad,target)


    def test_explicit_zero_use_config_correction_preserves_admitted_archive(self):
        from copy import deepcopy
        from types import SimpleNamespace
        import hashlib
        receiver=SimpleNamespace(repo="fixture/recovery",branch="fixture",pr_number=7,issue=8)
        old=m["direct_mandate_identity"](receiver,{"scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT",
                                                "steps":[{"step_id":"review_old"}]})
        new=m["direct_mandate_identity"](receiver,{"scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT",
                                                "steps":[{"step_id":"review_new"}]})
        head=hashlib.sha256(b"head").hexdigest()[:40]
        digest="sha256:"+hashlib.sha256(b"archive").hexdigest()
        run="41"
        reason="historical replay failed before claim"
        proof={"mandate":old,"attempts_used":0,"last_failures":{},"prior_archive_digest":None,
               "local_parent_execution_id":"fixture-execution","effect_authority":False,
               "historical_approvals_transfer":False,
               "ledger_readback":dict(dict.fromkeys(("total","verified","attempts_used","rejudges",
                   "inherited_attempts_used","prior_count","prior_verified"),0),scope_count=1)}
        prior={"proof":proof,"source_head_sha":head,"source_run_id":run,
               "archive_digest":digest,"effect_authority":False,
               "receipt":{"state":"NATIVE_OPERATION_NOT_COMPLETED","reason":reason,"history":[],
                          "execution_id":"fixture-execution",
                          "exit_gate":{"state":"NONTERMINAL_OR_UNVERIFIED","reason":reason,
                              "parent_completion_attested":False,
                              "terminal_response_allowed":False,"durable_resume_attested":False,
                              "canonical_readback":{"execution":{"execution_id":"fixture-execution",
                                  "effect_authority":False,"closed_state":"ACTIVE",
                                  "status":"IN_PROGRESS","lease":{"held":False,"fence":0},
                                  "ledger":{"attempts":0},"steps_clean":0},
                                  "offer":{"state":"OPEN","effect_authority":False,
                                      "offer":{"status":"QUEUED","execution_id":"fixture-execution",
                                               "head_sha":head,"run_id":run}}}}}}
        declared={"source_mandate_sha256":old["mandate_sha256"],"target_mandate_sha256":new["mandate_sha256"],
                  "source_run_id":run,"archive_digest":digest}
        qualify=m["qualify_tracking_transport_correction"]
        corrected=qualify(prior,new,config_correction=declared)
        self.assertEqual(corrected["proof"],proof)
        self.assertEqual(corrected["archive_digest"],digest)
        self.assertEqual(corrected["tracking_transport_correction"]["target_mandate"],new)
        self.assertEqual(m["consolidate_recovery_archives"]([corrected]),corrected)
        successor={"proof":dict(proof,mandate=new,prior_archive_digest=digest),"archive_digest":"next"}
        self.assertEqual(m["consolidate_recovery_archives"]([corrected,successor]),successor)
        for mutation in ("attempt","claim","history","lease","prior_count","predecessor","foreign",
                         "target_hash","source_hash","archive_digest","source_run","effect","program"):
            bad=deepcopy(prior); target=deepcopy(new); declaration=deepcopy(declared)
            if mutation=="attempt": bad["proof"]["ledger_readback"]["attempts_used"]=1
            if mutation=="claim": bad["receipt"]["exit_gate"]["canonical_readback"]["offer"]["offer"]["status"]="CLAIMED"
            if mutation=="history": bad["receipt"]["history"]=[{"state":"CONSUMED"}]
            if mutation=="lease": bad["receipt"]["exit_gate"]["canonical_readback"]["execution"]["lease"]["fence"]=1
            if mutation=="prior_count": bad["proof"]["ledger_readback"]["prior_count"]=1
            if mutation=="predecessor": bad["proof"]["prior_archive_digest"]=digest
            if mutation=="foreign": target["branch"]="other"
            if mutation=="target_hash": declaration["target_mandate_sha256"]="a"*64
            if mutation=="source_hash": declaration["source_mandate_sha256"]="a"*64
            if mutation=="archive_digest": declaration["archive_digest"]="sha256:"+"a"*64
            if mutation=="source_run": declaration["source_run_id"]="42"
            if mutation=="effect": bad["proof"]["effect_authority"]=True
            if mutation=="program": bad["proof"]["program_binding"]={}
            with self.subTest(mutation=mutation), self.assertRaisesRegex(RuntimeError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
                qualify(bad,target,config_correction=declaration)
        with self.assertRaisesRegex(RuntimeError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
            qualify(prior,new)

    def test_terminal_archive_gap_requires_positive_consumption_and_exact_failure_frame(self):
        from copy import deepcopy
        import ast
        import hashlib
        from types import SimpleNamespace
        src=Path(__file__).with_name("runner.py").read_text(encoding="utf-8")
        funcs={n.name:n for n in ast.parse(src).body if isinstance(n,ast.FunctionDef)}
        consume=funcs["consume_operation"]
        t=next(n for n in consume.body if isinstance(n,ast.Try))
        def line_in(body,name):
            return next(n.lineno for n in body if isinstance(n,ast.Assign)
                and isinstance(n.targets[0],ast.Name) and n.targets[0].id==name)
        def frame(fn,line):
            return ('  File "/fixture/sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner.py", line '
                    +str(line)+', in '+fn+'\n    '+src.splitlines()[line-1].strip()+'\n')
        trace=("Traceback (most recent call last):\n"
            +frame("consume_operation",line_in(t.body,"continuity"))
            +frame("recovery_continuity_checkpoint",line_in(funcs["recovery_continuity_checkpoint"].body,"details"))
            +frame("recovery_attempts_readback",line_in(funcs["recovery_attempts_readback"].body,"rb"))
            +"RuntimeError: NATIVE_PG17_SQL_FAILED\n"
            +"No files were found with the provided path: /fixture/native-issue-dispatch-receipt.json. No artifacts will be uploaded.\n")
        receiver=SimpleNamespace(repo="fixture/recovery",branch="fixture",pr_number=7,issue=8)
        mandate=m["direct_mandate_identity"](receiver,{"scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT","steps":[{"step_id":"evaluate"}]})
        head=hashlib.sha256(b"fixture head").hexdigest()[:40]
        digest=lambda label:hashlib.sha256(label.encode()).hexdigest()
        run={"id":41,"head_sha":head,"status":"completed","conclusion":"failure","run_attempt":1,
            "event":"pull_request","path":next(k for k,v in m["RECOVERY_WORKFLOWS"].items() if v=="native"),
            "head_repository":{"full_name":receiver.repo},"head_branch":receiver.branch,
            "pull_requests":[{"number":receiver.pr_number}]}
        job={"id":42,"run_id":41,"head_sha":head,"status":"completed","conclusion":"failure",
            "name":"LF Harness isolated active native issue receiver","steps":[
                {"name":"Actual main and active issue polling with real local dispatch claim","conclusion":"failure"}]}
        eid="EXEC-NATIVE-41"
        binding={"execution_id":eid,"parent_execution_id":eid,"head_sha":head,"run_id":"41",
            "pr_number":7,"tracking_issue":8,"mandate_sha256":mandate["mandate_sha256"],
            "cursor_step":"evaluate","dispatch_id":1}
        claim={"binding":dict(binding,phase="CLAIM"),"request_comment_id":51}
        evaluate={"binding":dict(binding,phase="EVALUATE",lease_fence=1,
            contract_pin_sha256=digest("contract"),dispatch_claim_sha256=digest("claim")),"request_comment_id":52}
        receipt={"state":"CONSUMED","execution_id":eid,"effect_authority":False,"independence_attested":False,
            "step_id":"evaluate","dispatch_id":1,"attempt_id":1,"lease_fence":1,
            "receipt_sha256":digest("receipt"),"contract_pin_sha256":digest("contract"),
            "dispatch_claim_sha256":digest("claim"),"native_judgment_sha256":digest("judgment"),
            "execution_state":{"execution_id":eid,"effect_authority":False,"ledger":{"attempts":1},
                "steps_clean":1,"steps_total":1,"lease":{"held":False},"status":"COMPLETED"},
            "next_cursor":None,"next_offer":{"state":"NO_OPEN_DISPATCH"},
            "evidence_ref":"github://fixture/recovery/issues/comments/53"}
        def log(r=receipt,e=evaluate,s=trace):
            return ("NATIVE_PG17_ADMISSION_OPEN="+json.dumps({"admission":{"execution_id":eid,"outcome":"ADMITTED"}})+"\n"
                    +"NATIVE_OPERATIONAL_PUBLISHED="+json.dumps(claim)+"\n"
                    +"NATIVE_OPERATIONAL_PUBLISHED="+json.dumps(e)+"\n"
                    +"NATIVE_PG17_CONSUMED="+json.dumps(r)+"\n"+s).encode()
        verify=m["terminal_native_archive_gap"]
        gap=verify(src,log(),run,job,mandate)
        self.assertEqual(gap["additional_repair_attempts"],0)
        self.assertFalse(gap["archive_created"])
        self.assertEqual(gap["consumed_receipts"][0]["receipt_sha256"],receipt["receipt_sha256"])
        for altered in (dict(receipt,state="BLOCKED"),
                        dict(receipt,execution_state=dict(receipt["execution_state"],ledger={"attempts":2})),
                        dict(receipt,next_cursor="remaining"),
                        dict(receipt,execution_state=dict(receipt["execution_state"],lease={"held":True}))):
            self.assertIsNone(verify(src,log(altered),run,job,mandate))
        self.assertIsNone(verify(src,log(e=dict(evaluate,binding=dict(evaluate["binding"],head_sha="foreign"))),run,job,mandate))
        self.assertIsNone(verify(src,log(s=trace.replace("NATIVE_PG17_SQL_FAILED","OTHER")),run,job,mandate))
        with self.assertRaisesRegex(RuntimeError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
            m["consolidate_recovery_archives"]([gap])
        proof={"mandate":mandate,"attempts_used":2,"prior_archive_digest":None,
            "ledger_readback":{"inherited_attempts_used":0,"attempts_used":2}}
        prior={"proof":proof,"archive_digest":"sha256:"+digest("prior")}
        result=m["consolidate_recovery_archives"]([prior,gap])
        self.assertEqual(result["archive_digest"],prior["archive_digest"])
        self.assertEqual(result["proof"]["attempts_used"],2)
        self.assertEqual(result["verified_terminal_archive_gaps"],[gap])
        successor={"proof":dict(proof,prior_archive_digest=prior["archive_digest"],
            ledger_readback={"inherited_attempts_used":2,"attempts_used":0},
            verified_terminal_archive_gaps=[gap]),"archive_digest":"sha256:"+digest("successor")}
        self.assertEqual(m["consolidate_recovery_archives"]([prior,gap,successor])["verified_terminal_archive_gaps"],[gap])
        del successor["proof"]["verified_terminal_archive_gaps"]
        with self.assertRaisesRegex(RuntimeError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
            m["consolidate_recovery_archives"]([prior,gap,successor])


class RefusalRecovery(unittest.TestCase):
    def setUp(self):
        self.ref="github://fixture/repo@revision/source.py"
        self.ref2="github://fixture/repo@revision/other_source.py"
        self.contract={"criteria":["proof"],"task":{"kind":"EVALUATE","evidence_refs":[self.ref,self.ref2]}}
        self.original={"verdict":"FAIL","findings":[{"criterion":"proof","verdict":"FAIL",
          "reason":"Wrong source read","evidence_ref":self.ref}]}
        self.answer={"disposition":"REVALIDATE_EVIDENCE","cause":"Exact pinned source proves reading error",
          "evidence_ref":self.ref,"corrected_judgment":{"verdict":"PASS","findings":[{"criterion":"proof",
          "verdict":"PASS","reason":"Corrected evidence on immutable source","evidence_ref":self.ref2}]}}
    def test_durable_repeated_artifact_stops_before_dispatch(self):
        # Exercise the actual refusal boundary with a deterministic readback double.
        # This is not a cross-workflow or live native attestation.
        import hashlib
        from unittest.mock import Mock, patch
        sha=lambda value:hashlib.sha256(value.encode()).hexdigest()
        binding={"execution_id":"fixture-execution","cursor_step":"fixture-step",
                 "dispatch_id":1,"contract_pin_sha256":sha("contract")}
        settled={"state":"BLOCKED","code":"fixture-failure","dispatch_id":1,
                 "contract_pin_sha256":binding["contract_pin_sha256"]}
        rb={"code":settled["code"],"attempt_id":2,"refusal_id":2,
            "output_sha256":sha("new output"),"block_sha256":sha("new block"),
            "artifact_sha256":sha("unchanged artifact"),"build_sha256":sha("revision two"),
            "evaluation_sha256":sha("evaluation two"),"attempt_outcome":"FAIL",
            "prior_attempt":{"attempt_id":1,"outcome":"FAIL","identity_verifiable":True,
                             "artifact_sha256":sha("unchanged artifact"),
                             "build_sha256":sha("revision one"),
                             "evaluation_sha256":sha("evaluation one")}}
        handoff={"binding":binding,"task":{"contract":self.contract}}
        dispatch=Mock()
        consumer={"_continuation":Mock(side_effect=AssertionError("Repair must not be dispatched"))}
        resolver=m["resolve_refusal"]
        with patch.dict(resolver.__globals__,{"repair_readback":lambda *_:rb}):
            with self.assertRaisesRegex(RuntimeError,"BLOCKED_NO_PROGRESS"):
                resolver(Mock(),dispatch,consumer,handoff,settled,self.original,{})
        dispatch.assert_not_called()
        consumer["_continuation"].assert_not_called()

    def test_same_canonical_error_new_artifact_stops(self):
        import hashlib
        from unittest.mock import Mock, patch
        sha=lambda value:hashlib.sha256(value.encode()).hexdigest()
        binding={"execution_id":"fixture-execution","cursor_step":"fixture-step",
                 "dispatch_id":1,"contract_pin_sha256":sha("contract")}
        settled={"state":"BLOCKED","code":"fixture-failure","dispatch_id":1,
                 "contract_pin_sha256":binding["contract_pin_sha256"]}
        rb={"code":settled["code"],"attempt_id":2,"refusal_id":2,
            "output_sha256":sha("new output"),"block_sha256":sha("same normalized error"),
            "error_sha256":sha("same normalized error"),"artifact_sha256":sha("new artifact"),
            "build_sha256":sha("new build"),"evaluation_sha256":sha("new evaluation"),
            "attempt_outcome":"FAIL","prior_attempt":{"attempt_id":1,"outcome":"FAIL",
                "identity_verifiable":True,"artifact_sha256":sha("old artifact"),
                "error_sha256":sha("same normalized error")}}
        resolver=m["resolve_refusal"]
        consumer={"_continuation":Mock(side_effect=AssertionError("Do not dispatch"))}
        entry={}
        with patch.dict(resolver.__globals__,{"repair_readback":lambda *_:rb}):
            with self.assertRaisesRegex(RuntimeError,"BLOCKED_NO_PROGRESS"):
                resolver(Mock(),Mock(),consumer,{"binding":binding,"task":{"contract":self.contract}},
                         settled,self.original,entry)
        self.assertTrue(entry["recovery_block"]["repeated_error"])
        report=entry["recovery_block"]["stop_readback"]
        self.assertEqual(report["stop_reason"]["state"],"NO_PROGRESS")
        self.assertFalse(report["terminal_response_allowed"])
        self.assertFalse(report["requirement_change_authorized"])
        self.assertFalse(entry["recovery_block"]["repeated_artifact"])
        self.assertEqual(entry["recovery_block"]["recovery_evidence"]["error_sha256"],rb["error_sha256"])
        consumer["_continuation"].assert_not_called()

    def test_prior_revision_failure_stops_without_new_dispatch(self):
        import hashlib
        from unittest.mock import Mock, patch
        sha=lambda value:hashlib.sha256(value.encode()).hexdigest()
        binding={"execution_id":"fixture-successor","cursor_step":"fixture-step",
                 "dispatch_id":1,"contract_pin_sha256":sha("contract")}
        settled={"state":"BLOCKED","code":"fixture-failure","dispatch_id":1,
                 "contract_pin_sha256":binding["contract_pin_sha256"]}
        rb={"code":settled["code"],"attempt_id":2,"refusal_id":2,
            "output_sha256":sha("new output"),"block_sha256":sha("new block"),
            "error_sha256":sha("same error"),"artifact_sha256":sha("new artifact"),
            "attempt_outcome":"FAIL","prior_attempt":None}
        entry={"prior_revision_attempt":{"attempt_id":1,"outcome":"FAIL",
            "identity_verifiable":True,"error_sha256":rb["error_sha256"],
            "artifact_sha256":sha("old artifact")}}
        resolver=m["resolve_refusal"]
        consumer={"_continuation":Mock(side_effect=AssertionError("Do not dispatch"))}
        with patch.dict(resolver.__globals__,{"repair_readback":lambda *_:rb}):
            with self.assertRaisesRegex(RuntimeError,"BLOCKED_NO_PROGRESS"):
                resolver(Mock(),Mock(),consumer,{"binding":binding,"task":{"contract":self.contract}},
                         settled,self.original,entry)
        self.assertTrue(entry["recovery_block"]["repeated_error"])
        consumer["_continuation"].assert_not_called()

    def test_diagnostic_scope_does_not_expand_registered_source(self):
        answer=dict(self.answer,diagnostic={"boundary":"fixture boundary","file":"source.py",
                    "function":"fixture_function","rule":None,"patch":"evidence correction"})
        self.assertEqual(m["repair_disposition"](answer,self.original,self.contract)[0],
                         "REVALIDATE_EVIDENCE")
        answer["diagnostic"]["file"]="outside.py"
        with self.assertRaisesRegex(RuntimeError,"NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED"):
            m["repair_disposition"](answer,self.original,self.contract)

    def test_changed_evidence_revalidation(self):
        action,judgment=m["repair_disposition"](self.answer,self.original,self.contract)
        self.assertEqual(action,"REVALIDATE_EVIDENCE")
        self.assertEqual(judgment,self.answer["corrected_judgment"])
    def test_source_repair_never_claims_corrected_pass(self):
        self.answer.update(disposition="NEW_REVISION_REQUIRED",corrected_judgment=None)
        self.assertEqual(m["repair_disposition"](self.answer,self.original,self.contract),("NEW_REVISION_REQUIRED",None))
        self.answer["corrected_judgment"]=self.original
        with self.assertRaisesRegex(RuntimeError,"SCOPE_EXPANSION"):
            m["repair_disposition"](self.answer,self.original,self.contract)
    def test_actionable_governed_handoff_requires_complete_registered_report(self):
        answer=dict(self.answer,disposition="SEPARATE_AUTHORITY_REQUIRED",corrected_judgment=None,
                    diagnostic={"boundary":"fixture boundary","file":"source.py","function":None,
                                "rule":None,"patch":None})
        with self.assertRaisesRegex(RuntimeError,"NATIVE_RECOVERY_ACTIONABLE_READBACK_REQUIRED"):
            m["repair_disposition"](answer,self.original,self.contract,require_actionable=True)
        report={"diagnosis_status":"PROVISIONAL",
                "requirement_review":{k:{"status":"UNKNOWN","reason":"unresolved",
                    "evidence_refs":[]} for k in ("necessity","redundancy","contradiction","compatibility","impact")},
                "alternatives":[{"id":x,"assessment":"UNKNOWN","reason":"needs test","evidence_refs":[]}
                                for x in ("existing_path","requirement_revision")],
                "recommendation":{"alternative_id":"existing_path","reason":"inspect first","evidence_refs":[]},
                "actions":[{"action":"read pinned source","expected":"exact boundary",
                    "authority_required":"read-only","evidence_refs":[self.ref]}],
                "stop_reason":"separate authority absent"}
        answer["actionable"]=report
        self.assertEqual(m["repair_disposition"](answer,self.original,self.contract,require_actionable=True),
                         ("SEPARATE_AUTHORITY_REQUIRED",None))
        report["actions"][0]["evidence_refs"]=["foreign"]
        with self.assertRaisesRegex(RuntimeError,"NATIVE_RECOVERY_ACTIONABLE_READBACK_REQUIRED"):
            m["repair_disposition"](answer,self.original,self.contract,require_actionable=True)
        report["actions"][0]["evidence_refs"]=[self.ref]
        selected=report["alternatives"][0]
        selected.update(assessment="REJECTED_REPORTED",evidence_refs=[self.ref])
        with self.assertRaisesRegex(RuntimeError,"NATIVE_RECOVERY_ACTIONABLE_READBACK_REQUIRED"):
            m["repair_disposition"](answer,self.original,self.contract,require_actionable=True)
        selected.update(assessment="VIABLE_REPORTED",evidence_refs=[self.ref])
        with self.assertRaisesRegex(RuntimeError,"NATIVE_RECOVERY_ACTIONABLE_READBACK_REQUIRED"):
            m["repair_disposition"](answer,self.original,self.contract,require_actionable=True)
        report["recommendation"]["evidence_refs"]=[self.ref]
        self.assertEqual(m["repair_disposition"](answer,self.original,self.contract,require_actionable=True),
                         ("SEPARATE_AUTHORITY_REQUIRED",None))
        del report["requirement_review"]["impact"]
        with self.assertRaisesRegex(RuntimeError,"NATIVE_RECOVERY_ACTIONABLE_READBACK_REQUIRED"):
            m["repair_disposition"](answer,self.original,self.contract,require_actionable=True)

    def test_foreign_source_rejected(self):
        self.answer["corrected_judgment"]["findings"][0]["evidence_ref"]="foreign"
        with self.assertRaisesRegex(RuntimeError,"NO_MATERIAL_CORRECTION"):
            m["repair_disposition"](self.answer,self.original,self.contract)
    def test_same_reason_rejected(self):
        self.answer["corrected_judgment"]["findings"][0]["reason"]=self.original["findings"][0]["reason"]
        with self.assertRaisesRegex(RuntimeError,"NO_MATERIAL_CORRECTION"):
            m["repair_disposition"](self.answer,self.original,self.contract)
    def test_same_source_rejected(self):
        self.answer["corrected_judgment"]["findings"][0]["evidence_ref"]=self.ref
        with self.assertRaisesRegex(RuntimeError,"NO_MATERIAL_CORRECTION"):
            m["repair_disposition"](self.answer,self.original,self.contract)
    def test_build_not_reclassified_as_evaluation(self):
        self.contract["task"]["kind"]="BUILD_CANDIDATE"
        with self.assertRaisesRegex(RuntimeError,"CORRECTED_JUDGMENT_INVALID"):
            m["repair_disposition"](self.answer,self.original,self.contract)

class RepairedExitGate(unittest.TestCase):
    verify=ExitGate.verify
    reject=ExitGate.reject
    def setUp(self):
        ExitGate.setUp(self)
        h=self.history[0]; binding={**h["binding"],"repair_refusal_id":17,"repair_pin_sha256":"e"*64}
        refusal={"refusal_id":17,"attempt_id":1,"attempt_outcome":"BLOCKED"}
        h["receipt"]["attempt_id"]=2
        h["receipt"]["native_judgment_sha256"]="9"*64
        self.history[1]["receipt"]["attempt_id"]=3
        self.final["attempts"][0]["attempt_id"]=2
        self.final["attempts"][1]["attempt_id"]=3
        contract={"refusal":refusal,"effect_authority":False}
        receipt={"refusal_id":17,"attempt_id":1,"disposition":"REVALIDATE_EVIDENCE",
          "effect_authority":False,"repair_pin_sha256":"e"*64,
          "response_ref":h["receipt"]["evidence_ref"],"corrected_judgment_sha256":"9"*64}
        h["repairs"]=[{"binding":binding,"contract":contract,"refusal":refusal,"state":"CONSUMED",
          "receipt":receipt,"receipt_sha256":"f"*64}]
        self.final["attempts"].insert(0,{"step_id":"first","attempt_id":1,"outcome":"BLOCKED","identity_verifiable":True})
        self.final["execution"]["ledger"]["attempts"]=3
        self.final["repair_pins"]=[{"key":"native-repair:1:17","sha256":"e"*64,"payload":contract,"verified":True},
          {"key":"native-repair-consumed:1:17","sha256":"f"*64,"payload":receipt,"verified":True}]
    def test_repair_readback(self):
        result=self.verify()
        self.assertEqual(result["repair_contracts_consumed"],1)
        self.assertFalse(result["parent_completion_attested"])
        self.assertFalse(result["terminal_response_allowed"])
    def test_missing_repair_pin(self):
        self.final["repair_pins"].pop()
        self.reject("REPAIR_PIN_COUNT_MISMATCH")
    def test_unconsumed_repair(self):
        self.history[0]["repairs"][0]["state"]="ISSUED_NOT_CONSUMED"
        self.reject("REPAIR_READBACK_MISMATCH")
    def test_wrong_corrected_judgment(self):
        self.history[0]["receipt"]["native_judgment_sha256"]="0"*64
        self.reject("REPAIR_CORRECTED_JUDGMENT_MISMATCH")


class ParentEntry(unittest.TestCase):
    def test_existing_admission_requires_exact_active_parent_readback(self):
        from unittest.mock import Mock
        parent="parent"
        binding={"parent_execution_id":parent,"parent_request_sha256":"a"*64}
        admission={"outcome":"ADMITTED","execution_id":parent,
                   "pins":[{"kind":"OPERATION_REVISION","sha256":"b"*64}]}
        readback={"state":{"execution_id":parent,"status":"IN_PROGRESS","closed_state":"ACTIVE",
                           "cursor_step":"first","effect_authority":False},
                  "request_sha256":"a"*64,"revision_sha256":"b"*64,"parent_binding":binding}
        receiver=Mock()
        receiver.sql.return_value=readback
        check=m["ensure_active_parent"]
        check(receiver,parent,binding,"first",admission)
        for tampered in (
            None,
            {**readback,"state":{**readback["state"],"status":"COMPLETED"}},
            {**readback,"state":{**readback["state"],"execution_id":"foreign"}},
            {**readback,"state":{**readback["state"],"cursor_step":"other"}},
            {**readback,"request_sha256":"c"*64},
            {**readback,"revision_sha256":"c"*64},
        ):
            with self.subTest(readback=tampered):
                receiver.sql.return_value=tampered
                with self.assertRaisesRegex(RuntimeError,"PARENT_EXECUTION_ENSURE_ACTIVE_READBACK_REQUIRED"):
                    check(receiver,parent,binding,"first",admission)


class ParentActivation(unittest.TestCase):
    def setUp(self):
        self.binding={"parent_execution_id":"parent","child_execution_id":"child"}
        self.child={"execution_id":"child","exit_gate":{"state":"TERMINAL_READBACK_VERIFIED",
                    "open_dispatches":0,"lease_held":False,"contracts_consumed":2},
                    "history":[{"receipt":{"receipt_sha256":"a"*64}},{"receipt":{"receipt_sha256":"b"*64}}]}
        self.bound={"state":"BOUND","effect_authority":False,
                    "proof":{"binding":self.binding,"child_execution_id":"child","child_contracts_consumed":2,"effect_authority":False,
                             "child_receipt_sha256s":["a"*64,"b"*64]},
                    "proof_sha256":"c"*64,"offer":{"state":"OPEN","offer":{"execution_id":"parent"}}}
    def check(self):
        return m["parent_activation_readback"](self.bound,self.binding,self.child)
    def reject(self):
        with self.assertRaisesRegex(RuntimeError,"NATIVE_PARENT_CONTINUATION_READBACK_REQUIRED"): self.check()
    def test_two_child_contracts_do_not_complete_parent(self):
        self.assertEqual(self.check()["offer"]["execution_id"],"parent")
    def test_child_lease_still_live(self):
        self.child["exit_gate"]["lease_held"]=True; self.reject()
    def test_child_receipt_mismatch(self):
        self.bound["proof"]["child_receipt_sha256s"]=["a"*64,"f"*64]; self.reject()
    def test_wrong_parent_offer(self):
        self.bound["offer"]["offer"]["execution_id"]="foreign"; self.reject()
    def test_blocked_parent(self):
        self.bound["state"]="BLOCKED"; self.reject()
    def test_effect_authority_not_transferred(self):
        self.bound["effect_authority"]=True; self.reject()
    def test_child_proof_no_effect(self):
        self.bound["proof"]["effect_authority"]=True; self.reject()
    def test_unconsumed_child(self):
        self.child["exit_gate"]["contracts_consumed"]=1; self.reject()
    def test_parent_missing(self):
        self.bound["offer"]={}; self.reject()
    def test_exact_replay(self):
        self.bound["state"]="REPLAY_BOUND"; self.assertEqual(self.check()["state"],"OPEN")



class MandateExitDelivery(unittest.TestCase):
    """Behavioral transport/receipt test; no fabricated global successor."""
    def setUp(self):
        import tempfile
        from types import SimpleNamespace
        self.tmp=tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.path=Path(self.tmp.name)/"receipt.json"
        self.mandate={"repository":"fixture/repo","branch":"fixture","pr_number":1,
                      "tracking_issue":2,"scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT",
                      "mandate_sha256":"a"*64}
        self.receipt={"state":"LOCAL_PG17_NATIVE_OPERATION_COMPLETED","execution_id":"local",
                      "head_sha":"b"*40,"run_id":"fixture-run","effect_authority":False,
                      "exit_gate":{"state":"TERMINAL_READBACK_VERIFIED","execution_id":"local",
                        "scope":"LOCAL_PINNED_OPERATION_ONLY","terminal_response_allowed":False,
                        "effect_authority":False,"parent_completion_attested":False,
                        "next_action":"RECOVER_CANONICAL_PARENT_CONTRACT",
                        "open_dispatches":0,"lease_held":False,"contracts_consumed":2}}
        self.rows=[]; self.posts=0; self.ambiguous=False; self.drop=False
        self.receiver=SimpleNamespace(repo="fixture/repo",branch="fixture",pr_number=1,
            issue=2,head="b"*40,run="fixture-run",head_current=lambda:True,
            comments=lambda:list(self.rows),gh=self.gh)
        self.save()
    def save(self):
        self.path.write_text(m["compact"](self.receipt)+"\n",encoding="utf-8")
    def gh(self,path,*args):
        if path=="repos/fixture/repo":
            return {"owner":{"id":7}}
        if path=="repos/fixture/repo/issues/2":
            return {"number":2,"state":"open","user":{"id":7}}
        if path=="repos/fixture/repo/issues/2/comments":
            self.posts+=1
            row={"id":9,"body":args[-1][5:],"user":{"login":"github-actions[bot]"}}
            if not self.drop:
                self.rows.append(row)
            if self.ambiguous:
                raise RuntimeError("fixture ambiguous POST")
            return row
        raise AssertionError(path)
    def deliver(self):
        return m["publish_exit_continuation"](self.receiver,self.receipt,self.path,self.mandate)
    def test_local_terminal_handoff_is_delivered_and_read_back(self):
        import json, hashlib
        digest=hashlib.sha256(self.path.read_bytes()).hexdigest()
        h=self.deliver()
        self.assertEqual(self.posts,1)
        self.assertEqual(h["state"],"DELIVERED_NOT_CONSUMED")
        self.assertEqual(h["material"]["receipt_sha256"],digest)
        self.assertFalse(h["material"]["terminal_response_allowed"])
        self.assertFalse(h["material"]["global_completion_attested"])
        self.assertFalse(h["material"]["user_action_required"])
        self.assertEqual(json.loads(self.path.read_text())["continuation_handoff"],h)
    def test_parent_terminal_does_not_close_global_mandate(self):
        self.receipt["exit_gate"].update(scope="PINNED_SANDBOX_MANDATE_ONLY",
            parent_completion_attested=True,next_action="RETURN_VERIFIED_SANDBOX_MANDATE_RECEIPT")
        self.save()
        h=self.deliver()
        self.assertTrue(h["material"]["parent_completion_attested"])
        self.assertFalse(h["material"]["global_completion_attested"])
    def test_ambiguous_post_reconciles_without_second_post(self):
        self.ambiguous=True
        self.assertEqual(self.deliver()["comment_id"],9)
        self.assertEqual(self.posts,1)
    def test_exact_existing_handoff_reused(self):
        original=copy.deepcopy(self.receipt)
        self.deliver()
        self.receipt=original; self.save()
        self.assertEqual(self.deliver()["comment_id"],9)
        self.assertEqual(self.posts,1)
    def test_persisted_archive_replay_preserves_exact_receipt_and_comment(self):
        first=copy.deepcopy(self.deliver())
        archived=self.path.read_bytes()
        self.assertEqual(self.deliver(),first)
        self.assertEqual(self.path.read_bytes(),archived)
        self.assertEqual(self.posts,1)
    def test_persisted_archive_with_tampered_handoff_is_rejected(self):
        self.deliver()
        self.receipt["continuation_handoff"]["comment_id"]=12345
        self.save()
        with self.assertRaisesRegex(RuntimeError,"NATIVE_EXIT_CONTINUATION_RECEIPT_DRIFT"):
            self.deliver()
        self.assertEqual(self.posts,1)
    def test_persisted_archive_without_original_delivery_cannot_repost(self):
        self.deliver()
        self.rows.clear()
        with self.assertRaisesRegex(RuntimeError,"NATIVE_EXIT_CONTINUATION_READBACK_UNVERIFIED"):
            self.deliver()
        self.assertEqual(self.posts,1)
    def test_persisted_archive_with_changed_local_identity_cannot_repost(self):
        self.deliver()
        self.receipt["exit_gate"]["contracts_consumed"]+=1
        self.save()
        with self.assertRaisesRegex(RuntimeError,"NATIVE_EXIT_CONTINUATION_READBACK_UNVERIFIED"):
            self.deliver()
        self.assertEqual(self.posts,1)
    def test_missing_transport_readback_cannot_claim_delivery(self):
        self.drop=True
        with self.assertRaisesRegex(RuntimeError,"NATIVE_EXIT_CONTINUATION_READBACK_UNVERIFIED"):
            self.deliver()
        self.assertNotIn("continuation_handoff",self.receipt)
        self.assertEqual(self.receipt["state"],"LOCAL_PG17_NATIVE_OPERATION_COMPLETED")
    def test_foreign_mandate_rejected(self):
        self.mandate["pr_number"]=999
        with self.assertRaisesRegex(RuntimeError,"NATIVE_EXIT_CONTINUATION_SCOPE_INVALID"):
            self.deliver()
        self.assertEqual(self.posts,0)
    def test_local_receipt_drift_rejected(self):
        self.path.write_text("{}")
        with self.assertRaisesRegex(RuntimeError,"NATIVE_EXIT_CONTINUATION_RECEIPT_DRIFT"):
            self.deliver()
        self.assertEqual(self.posts,0)
    def test_premature_global_close_rejected(self):
        self.receipt["exit_gate"]["terminal_response_allowed"]=True
        self.save()
        with self.assertRaisesRegex(RuntimeError,"NATIVE_EXIT_CONTINUATION_RECEIPT_INVALID"):
            self.deliver()
        self.assertEqual(self.posts,0)


class SuccessorReadback(unittest.TestCase):
    def setUp(self):
        self.eid="fixture-current"
        self.steps=[{"step_id":"inspect"},{"step_id":"apply"}]
        self.receipt={"state":"CONSUMED","execution_id":self.eid,"step_id":"inspect",
                      "receipt_sha256":"c"*64,"next_cursor":"apply"}
        self.active={"execution_id":self.eid,"status":"IN_PROGRESS","cursor_step":"apply",
                     "effect_authority":False,"lease":{"held":False}}
        self.open={"state":"OPEN","effect_authority":False,
                   "offer":{"execution_id":self.eid,"cursor_step":"apply"}}
    def call(self,readbacks,**kwargs):
        class Receiver:
            def __init__(self,rows):
                self.rows=iter(rows); self.enqueues=0
            def head_current(self): return True
            def sql(self,q,*args):
                if "lf_harness_dispatch_enqueue_v1" in q:
                    self.enqueues+=1; return {"enqueued":1}
                return next(self.rows)
        r=Receiver(readbacks)
        return m["resolve_consumed_successor"](r,self.eid,self.receipt,self.steps,**kwargs),r.enqueues
    def test_existing_offer(self):
        self.assertEqual(self.call([{"execution":self.active,"offer":self.open}]),(self.open,0))
    def test_recover_missing_offer(self):
        self.assertEqual(self.call([{"execution":self.active,"offer":{"state":"NO_OPEN_DISPATCH"}},
                                    {"execution":self.active,"offer":self.open}]),(self.open,1))
    def test_foreign_offer(self):
        o=copy.deepcopy(self.open);o["offer"]["execution_id"]="foreign"
        with self.assertRaisesRegex(RuntimeError,"OFFER_NOT_RECOVERED"):
            self.call([{"execution":self.active,"offer":o}])
    def test_false_local_close(self):
        self.receipt["next_cursor"]=None
        with self.assertRaisesRegex(RuntimeError,"CURSOR_MISMATCH"):
            self.call([])
    def test_canonical_block_is_preserved(self):
        with self.assertRaisesRegex(RuntimeError,"CANONICAL_BLOCK.*NATIVE_PARENT_BINDING_INVALID"):
            self.call([{"execution":self.active,"offer":{"state":"BLOCKED","code":"NATIVE_PARENT_BINDING_INVALID"}}])
    def test_dynamic_child_returns_to_identical_cursor(self):
        seen=[]
        blocked={"state":"BLOCKED","code":"NATIVE_DYNAMIC_CHILD_REQUIRED"}
        result=self.call([{"execution":self.active,"offer":blocked},{"execution":self.active,"offer":self.open}],
                         on_dynamic_child=lambda receipt,cursor:seen.append((receipt,cursor)))
        self.assertEqual(result,(self.open,0))
        self.assertEqual(seen,[(self.receipt,"apply")])
    def test_dynamic_child_cannot_override_other_blocks(self):
        seen=[]
        with self.assertRaisesRegex(RuntimeError,"CANONICAL_BLOCK"):
            self.call([{"execution":self.active,"offer":{"state":"BLOCKED","code":"NATIVE_PARENT_BINDING_INVALID"}}],
                      on_dynamic_child=lambda *_:seen.append(True))
        self.assertEqual(seen,[])
    def test_dynamic_child_cannot_change_parent_cursor(self):
        blocked={"state":"BLOCKED","code":"NATIVE_DYNAMIC_CHILD_REQUIRED"}
        with self.assertRaisesRegex(RuntimeError,"NATIVE_SUCCESSOR_CANONICAL_CURSOR_MISMATCH"):
            self.call([{"execution":self.active,"offer":blocked},
                       {"execution":{**self.active,"cursor_step":"foreign"},"offer":self.open}],
                      on_dynamic_child=lambda *_:None)
    def test_dynamic_child_without_callback_cannot_proceed(self):
        with self.assertRaisesRegex(RuntimeError,"CANONICAL_BLOCK"):
            self.call([{"execution":self.active,"offer":{"state":"BLOCKED","code":"NATIVE_DYNAMIC_CHILD_REQUIRED"}}])
    def test_missing_receipt_digest(self):
        self.receipt["receipt_sha256"]=""
        with self.assertRaisesRegex(RuntimeError,"RECEIPT_REQUIRED"):
            self.call([])
    def test_offer_still_absent_after_queue(self):
        rb={"execution":self.active,"offer":{"state":"NO_OPEN_DISPATCH"}}
        with self.assertRaisesRegex(RuntimeError,"OFFER_NOT_RECOVERED"):
            self.call([rb,rb])
    def test_completed_scope_only(self):
        self.receipt.update(step_id="apply",next_cursor=None)
        e={**self.active,"status":"COMPLETED","cursor_step":None}
        o={"state":"NO_OPEN_DISPATCH","code":"EXECUTION_STATUS_COMPLETED"}
        self.assertEqual(self.call([{"execution":e,"offer":o}]),(o,0))



class PostMergeReconciliation(unittest.TestCase):
    def setUp(self):
        self.head="a"*40
        self.synced="b"*40
        self.merge="c"*40
        self.repo="fixture/repository"
        self.branch="fixture-branch"
        self.pr={"number":len(self.branch),"state":"closed","merged":True,"merged_at":"fixture-time",
                 "merge_commit_sha":self.merge,
                 "head":{"ref":self.branch,"sha":self.synced,"repo":{"full_name":self.repo}},
                 "base":{"ref":"main","repo":{"full_name":self.repo}}}
    def receiver(self):
        test=self
        class Receiver:
            repo=test.repo
            branch=test.branch
            head=test.head
            run="fixture-run"
            pr_number=test.pr["number"]
            def head_current(self): return False
            def gh(self,path):
                if "/pulls/" in path:
                    return test.pr
                old=path.split("/compare/")[1].split("...")[0]
                return {"status":"ahead","behind_by":0,"merge_base_commit":{"sha":old}}
        return Receiver()
    def test_verified_merge_is_neutral(self):
        with self.assertRaisesRegex(RuntimeError,"^SUPERSEDED_BY_MERGE$"):
            m["require_current"](self.receiver(),"NATIVE_HEAD_CHANGED")
        proof=m["merged_disposition"](self.receiver())
        self.assertFalse(proof["parent_completion_attested"])
        self.assertFalse(proof["effect_authority"])
        self.assertFalse(proof["terminal_response_allowed"])
    def test_closed_unmerged_is_not_neutral(self):
        self.pr["merged"]=False
        with self.assertRaisesRegex(RuntimeError,"^NATIVE_HEAD_CHANGED$"):
            m["require_current"](self.receiver(),"NATIVE_HEAD_CHANGED")
    def test_foreign_base_is_not_neutral(self):
        self.pr["base"]["ref"]="foreign"
        self.assertIsNone(m["merged_disposition"](self.receiver()))
    def test_foreign_source_is_not_neutral(self):
        self.pr["head"]["repo"]["full_name"]="other/repo"
        self.assertIsNone(m["merged_disposition"](self.receiver()))
    def test_rewritten_head_is_not_neutral(self):
        r=self.receiver()
        orig=r.gh
        r.gh=lambda path: {"status":"diverged","behind_by":1} if "/compare/" in path else orig(path)
        self.assertIsNone(m["merged_disposition"](r))
    def test_boolean_behind_count_cannot_attest_merge(self):
        r=self.receiver()
        original=r.gh
        r.gh=lambda path: {**original(path),"behind_by":False} if "/compare/" in path else original(path)
        self.assertIsNone(m["merged_disposition"](r))
    def test_late_dispatch_returns_zero_without_attesting_completion(self):
        import json
        import tempfile
        from unittest.mock import patch
        r=self.receiver()
        def sql(query,*args,**kwargs):
            if "UPDATE private.lf_harness_dispatch_v1" in query:
                return {"closed":[{"status":"SUPERSEDED"}],"effect_authority":False}
            return {"open_dispatches":0}
        r.sql=sql
        with tempfile.TemporaryDirectory() as tmp:
            def superseded(*args):
                m["require_current"](r,"NATIVE_HEAD_CHANGED")
            with patch.dict(m["run"].__globals__,{"_run":superseded}), patch.dict("os.environ",{"TEST_DIR":tmp}):
                self.assertEqual(m["run"](r,None),0)
                receipt=json.loads((Path(tmp)/"native-issue-dispatch-receipt.json").read_text())
                self.assertEqual(receipt["state"],"SUPERSEDED_BY_MERGE")
                self.assertFalse(receipt["parent_completion_attested"])
                self.assertEqual(receipt["open_dispatches"],0)
    def test_unrelated_failure_still_raises(self):
        from unittest.mock import patch
        def failure(*args): raise RuntimeError("UNRELATED_FAILURE")
        with patch.dict(m["run"].__globals__,{"_run":failure}):
            with self.assertRaisesRegex(RuntimeError,"UNRELATED_FAILURE"):
                m["run"](self.receiver(),None)


class GovernedMaterialization(unittest.TestCase):
    def test_exact_sandbox_operation_declaration_pg17(self):
        runpy.run_path(str(Path(__file__).with_name('test_operation_declaration_pg17.py')))["qualify"](self)

    def test_migration_exact_candidate_and_no_effect_grants(self):
        root=Path(__file__).resolve().parents[4]
        candidates=list((root/"supabase/migrations").glob("*_lf_harness_governed_db_materialization_v1.sql"))
        self.assertEqual(len(candidates),1)
        migration=candidates[0].read_text(encoding="utf-8")
        candidate=(Path(__file__).resolve().parents[1]/"harness_producer_binding_candidate.sql").read_text(encoding="utf-8")
        marker="CREATE FUNCTION private.lf_harness_sandbox_contract_binding_v1("
        expected=candidate[candidate.index(marker):].strip().replace(
            "CREATE FUNCTION private.lf_harness_sandbox_","CREATE OR REPLACE FUNCTION private.lf_harness_sandbox_")
        actual=migration.split("-- BEGIN EXACT CANDIDATE DEFINITIONS",1)[1].split("-- END EXACT CANDIDATE DEFINITIONS",1)[0].strip()
        self.assertEqual(actual,expected)
        self.assertIn("ROUTER_DOWNSTREAM_AUTHORITY_VALID",migration)
        self.assertIn("GOVERNED_DB_MATERIALIZATION_REQUIRED",migration)
        self.assertIn("SANDBOX_PRE_RESERVATION_AUTHORITY_NOT_CONNECTED",migration)
        self.assertNotIn("GRANT EXECUTE",migration)
        self.assertNotIn("INSERT INTO public.",migration)
        self.assertNotIn("UPDATE public.",migration)

class GlobalGuidance(unittest.TestCase):
    def test_governed_route_resolution_is_core_without_effect_module(self):
        import sys
        root=Path(__file__).resolve().parents[4]
        assets=root/"sandbox/lf_contract_gate_test/transversal_assets"
        rules=(assets/"continuity-and-claim.md").read_text(encoding="utf-8")
        self.assertIn("Governed route resolution for every next action",rules)
        self.assertIn("In development and execution alike",rules)
        sys.path[:0]=[str(assets/"sandbox_construction"),str(assets/"capability_selector")]
        try:
            make=runpy.run_path(str(assets/"sandbox_construction/native_evaluation_consumer.py"))["_continuation"]
            policy={"policy_code":"POL-LF-HARNESS-MODULAR-CONFIGURATION","policy_version":"fixture",
                    "modules":{k:{"activation":"DISABLED","required":True,"when":k}
                               for k in ("ddl","declarative_dml","publication")}}
            for events in ((),("publication",),("ddl",),("declarative_dml",)):
                for action in ("CONTINUE_CANONICAL_NEXT_CONTRACT","ACCEPT_JUDGMENT"):
                    c=make(action,"fixture","fixture",policy=policy,authorized_events=events)
                    for marker in ("RESOLUCIÓN DE RUTA GOBERNADA","en desarrollo y ejecución",
                                   "ruta registrada, carrier competente", "rechazo esperado del conector RO",
                                   "ni concede efectos", "registra ruta, invocación, resultado y readback"):
                        self.assertIn(marker,c["instruction"])
                    self.assertFalse(c["effect_authority"])
                    self.assertFalse(c["terminal_response_allowed"])
                    self.assertFalse(c["user_action_required"])
                    if not events:
                        self.assertNotIn("encola de inmediato el Merge Train",c["instruction"])
                        self.assertNotIn("GOVERNED_DB_MATERIALIZATION_REQUIRED:",c["instruction"])
        finally:
            del sys.path[:2]

    def test_governed_route_block_requires_supported_semantic_preflight(self):
        import sys
        root=Path(__file__).resolve().parents[4]
        assets=root/"sandbox/lf_contract_gate_test/transversal_assets"
        rules=(assets/"continuity-and-claim.md").read_text(encoding="utf-8")
        for marker in ("NO_LITERAL_RETRY_ON_ROUTE_BLOCK", "42501", "explicit_target_intent",
                       "BLOCK_EXPLICIT_TARGET_INTENT_ATTESTATION_REQUIRED", "BLOCK_ASSET_TYPE_UNRESOLVED",
                       "not an invented argument", "a denial alone never authorizes a migration",
                       "No new authority is created"):
            self.assertIn(marker,rules)
        sys.path[:0]=[str(assets/"sandbox_construction"),str(assets/"capability_selector")]
        try:
            make=runpy.run_path(str(assets/"sandbox_construction/native_evaluation_consumer.py"))["_continuation"]
            for action in ("CONTINUE_CANONICAL_NEXT_CONTRACT","ACCEPT_JUDGMENT"):
                c=make(action,"fixture","fixture")
                for marker in ("NO_LITERAL_RETRY_ON_ROUTE_BLOCK","asset_type","explicit_target_intent",
                               "42501 permission denied","ACTUALIZACION_DB_LF","PASE exacto y Merge Train",
                               "La denegación no autoriza migración","BLOCK_EXPLICIT_TARGET_INTENT_ATTESTATION_REQUIRED",
                               "BLOCK_ASSET_TYPE_UNRESOLVED","no reintento literal","handoff semántico existente"):
                    self.assertIn(marker,c["instruction"])
                self.assertFalse(c["effect_authority"])
                self.assertFalse(c["terminal_response_allowed"])
                self.assertFalse(c["user_action_required"])
        finally:
            del sys.path[:2]

    def test_schema_signature_and_immutable_successor_preflight(self):
        import sys
        root=Path(__file__).resolve().parents[4]
        assets=root/"sandbox/lf_contract_gate_test/transversal_assets"
        rules=(assets/"continuity-and-claim.md").read_text(encoding="utf-8")
        for marker in ("SCHEMA_SIGNATURE_PRECHECK","IMMUTABLE_RULE_VERSION_SUCCESSOR_REQUIRED",
                       "argument names/types","constraints and triggers","promotion of a successor",
                       "A registered resolver is not proof of a producer","cannot become BOUND or PASS"):
            self.assertIn(marker,rules)
        sys.path[:0]=[str(assets/"sandbox_construction"),str(assets/"capability_selector")]
        try:
            make=runpy.run_path(str(assets/"sandbox_construction/native_evaluation_consumer.py"))["_continuation"]
            for action in ("CONTINUE_CANONICAL_NEXT_CONTRACT","ACCEPT_JUDGMENT"):
                c=make(action,"fixture","fixture")
                for marker in ("SCHEMA_SIGNATURE_PRECHECK","IMMUTABLE_RULE_VERSION_SUCCESSOR_REQUIRED",
                               "no UPDATE","promoción de sucesora","no BOUND ni PASS",
                               "candidato integrado bloqueado"):
                    self.assertIn(marker,c["instruction"])
                self.assertFalse(c["effect_authority"])
                self.assertFalse(c["terminal_response_allowed"])
        finally:
            del sys.path[:2]

    def test_bounded_recovery_policy_and_projection(self):
        import sys
        root=Path(__file__).resolve().parents[4]
        assets=root/"sandbox/lf_contract_gate_test/transversal_assets"
        sys.path[:0]=[str(assets/"sandbox_construction"),str(assets/"capability_selector")]
        try:
            m=runpy.run_path(str(assets/"sandbox_construction/native_evaluation_consumer.py"))
            settings=m["bounded_recovery_settings"]
            make=m["_continuation"]
            modules={k:{"activation":"DISABLED","required":True,"when":k}
                     for k in ("ddl","declarative_dml","publication")}
            policy={"policy_code":"POL-LF-HARNESS-MODULAR-CONFIGURATION",
                    "policy_version":"fixture","modules":modules}
            for used in range(4):
                self.assertEqual(settings(policy,attempts_used=used)["remaining"],3-used)
            for enabled,limit in ((True,2),(False,3)):
                scoped={**policy,"modules":{**modules,"recorder":{
                    "recovery":{"enabled":enabled,"max_attempts":limit}}}}
                for used in range(4):
                    self.assertEqual(settings(scoped,attempts_used=used)["remaining"],
                                     max(0,limit-used) if enabled else 0)
                c=make("CONTINUE_CANONICAL_NEXT_CONTRACT","fixture","fixture",
                       policy=scoped,authorized_events=())
                self.assertIn("RECUPERACIÓN ACOTADA",c["instruction"])
                self.assertEqual("ejecuta hasta 2 intentos" in c["instruction"],enabled)
                self.assertEqual("automatización desactivada" in c["instruction"],not enabled)
                self.assertIn("MANDATE_ENTRY_REQUIRED",c["instruction"])
                self.assertIn("NO_LITERAL_RETRY_ON_ROUTE_BLOCK",c["instruction"])
                self.assertFalse(c["effect_authority"])
                self.assertFalse(c["terminal_response_allowed"])
            for bad in (0,4,True,"3"):
                scoped={**policy,"modules":{**modules,"recorder":{
                    "recovery":{"enabled":True,"max_attempts":bad}}}}
                with self.assertRaisesRegex(ValueError,"CONTINUATION_PROJECTION_POLICY_INVALID"):
                    settings(scoped)
        finally:
            del sys.path[:2]

    def test_recursive_causal_diagnosis_delivered_without_authority_expansion(self):
        import sys
        root=Path(__file__).resolve().parents[4]
        assets=root/"sandbox/lf_contract_gate_test/transversal_assets"
        rules=(assets/"continuity-and-claim.md").read_text(encoding="utf-8")
        method=rules.split("**Recursive causal diagnosis",1)[1].split("**Internal-message attribution",1)[0]
        for marker in ("dynamic method catalog","case-specific questions","not a fixed questionnaire",
                       "Follow upstream dependency edges","before designing a corrective patch",
                       "Only after the applicable causal origin is established",
                       "held-out or historical cases","existing EKB process",
                       "not diagnostic effectiveness"):
            self.assertIn(marker.casefold(),method.casefold())
        self.assertNotIn("Ask the following questions",method)
        self.assertTrue((root/"profiles/systemic_root_cause_repair_lf/contracts/dynamic_method_catalog.v1.json").is_file())
        sys.path[:0]=[str(assets/"sandbox_construction"),str(assets/"capability_selector")]
        try:
            make=runpy.run_path(str(assets/"sandbox_construction/native_evaluation_consumer.py"))["_continuation"]
            for action in ("CONTINUE_CANONICAL_NEXT_CONTRACT","ACCEPT_JUDGMENT"):
                c=make(action,"fixture","fixture")
                for marker in ("DIAGNOSTICO_CAUSAL_RECURSIVO","genera semánticamente preguntas",
                               "no cuestionario fijo","retrocede y ramifica",
                               "CIERRE_CAUSAL","DISEÑO_POST_ORIGEN",
                               "retorna a investigación","oráculo independiente",
                               "aprendizaje EKB verificado"):
                    self.assertIn(marker,c["instruction"])
                self.assertLess(c["instruction"].index("CIERRE_CAUSAL"),c["instruction"].index("DISEÑO_POST_ORIGEN"))
                self.assertFalse(c["effect_authority"])
                self.assertFalse(c["terminal_response_allowed"])
                self.assertFalse(c["user_action_required"])
        finally:
            del sys.path[:2]

    def test_internal_message_attribution_preserves_platform_and_recipient_boundaries(self):
        import sys
        root=Path(__file__).resolve().parents[4]
        assets=root/"sandbox/lf_contract_gate_test/transversal_assets"
        rules=(assets/"continuity-and-claim.md").read_text(encoding="utf-8")
        for marker in ("Internal-message attribution","orchestrator/decision_logic.md",
                       "ORIGIN_UNVERIFIED","ops/lf-openai-tool-safety-review-v1.md",
                       "does not establish safety clearance","no disguised payload"):
            self.assertIn(marker,rules)
        self.assertTrue((root/"ops/lf-openai-tool-safety-review-v1.md").is_file())
        self.assertTrue((root/"orchestrator/decision_logic.md").is_file())
        sys.path[:0]=[str(assets/"sandbox_construction"),str(assets/"capability_selector")]
        try:
            make=runpy.run_path(str(assets/"sandbox_construction/native_evaluation_consumer.py"))["_continuation"]
            for action in ("CONTINUE_CANONICAL_NEXT_CONTRACT","ACCEPT_JUDGMENT"):
                c=make(action,"fixture","fixture")
                for marker in ("ATRIBUCIÓN DE MENSAJE INTERNO","ni autoridad adicional",
                               "ORIGIN_UNVERIFIED","ops/lf-openai-tool-safety-review-v1.md",
                               "no acredita permiso ni aprobación de seguridad",
                               "sin payload disfrazado, ruta de evasión, reintento automático ni reanudación automática"):
                    self.assertIn(marker,c["instruction"])
                self.assertFalse(c["effect_authority"])
                self.assertFalse(c["terminal_response_allowed"])
        finally:
            del sys.path[:2]

    def test_active_lifecycle_reconciliation_is_core_without_ci_or_parent(self):
        import sys
        root=Path(__file__).resolve().parents[4]
        assets=root/"sandbox/lf_contract_gate_test/transversal_assets"
        rules=(assets/"continuity-and-claim.md").read_text(encoding="utf-8")
        for marker in ("Active lifecycle reconciliation", "bootstrap/provenance reservations",
                       "never fabricate steps, force a status", "independently proven nonconflicting history"):
            self.assertIn(marker,rules)
        sys.path[:0]=[str(assets/"sandbox_construction"),str(assets/"capability_selector")]
        try:
            make=runpy.run_path(str(assets/"sandbox_construction/native_evaluation_consumer.py"))["_continuation"]
            policy={"policy_code":"POL-LF-HARNESS-MODULAR-CONFIGURATION","policy_version":"fixture",
                    "modules":{k:{"activation":"DISABLED","required":True,"when":k}
                               for k in ("ci","parent","publication","ddl","declarative_dml")}}
            for events in ((),("publication",),("ddl",)):
                for action in ("CONTINUE_CANONICAL_NEXT_CONTRACT","ACCEPT_JUDGMENT"):
                    c=make(action,"fixture","fixture",policy=policy,authorized_events=events)
                    for marker in ("RECONCILIACIÓN DE CICLO ACTIVO", "bootstrap/procedencia",
                                   "Train, padre o job exitoso no cierra", "registro huérfano",
                                   "No fuerces estados", "primer hop", "No repitas PASS",
                                   "candidato de aprendizaje no sustituye corrección preventiva",
                                   "Aplica aun sin módulo CI o parent"):
                        self.assertIn(marker,c["instruction"])
                    self.assertFalse(c["effect_authority"])
                    self.assertFalse(c["terminal_response_allowed"])
                    self.assertFalse(c["user_action_required"])
        finally:
            del sys.path[:2]

    def test_cross_process_continuity_is_core_even_without_parent_projection(self):
        import sys
        root=Path(__file__).resolve().parents[4]
        assets=root/"sandbox/lf_contract_gate_test/transversal_assets"
        rules=(assets/"continuity-and-claim.md").read_text(encoding="utf-8")
        self.assertIn("Continuation between processes is mandatory",rules)
        self.assertIn("Do not advance to a process excluded by the mandate",rules)
        sys.path[:0]=[str(assets/"sandbox_construction"),str(assets/"capability_selector")]
        try:
            make=runpy.run_path(str(assets/"sandbox_construction/native_evaluation_consumer.py"))["_continuation"]
            policy={"policy_code":"POL-LF-HARNESS-MODULAR-CONFIGURATION","policy_version":"fixture",
                    "modules":{k:{"activation":"DISABLED","required":True,"when":k}
                               for k in ("ddl","declarative_dml","publication")}}
            with_parent=copy.deepcopy(policy)
            with_parent["modules"]["parent"]={"activation":"CONDITIONAL","required":True,"when":"parent"}
            cases=({}, {"policy":policy,"authorized_events":()},
                   {"policy":with_parent,"authorized_events":("publication",)},
                   {"policy":with_parent,"authorized_events":("parent",)})
            for args in cases:
                for action in ("CONTINUE_CANONICAL_NEXT_CONTRACT","ACCEPT_JUDGMENT"):
                    c=make(action,"fixture","fixture",**args)
                    for marker in ("CONTINUIDAD ENTRE PROCESOS","mandato original autorizado",
                                   "siguiente proceso u obligación elegible","aun sin módulo parent",
                                   "ni pidas otra aprobación vigente","avances fuera del alcance",
                                   "cursor de reanudación","distingue suspensión de cierre"):
                        self.assertIn(marker,c["instruction"])
                    self.assertTrue(c["continuity_required"])
                    self.assertFalse(c["terminal_response_allowed"])
                    self.assertFalse(c["effect_authority"])
                    self.assertFalse(c["user_action_required"])
        finally:
            del sys.path[:2]

    def test_mandate_entry_precedes_router_and_projects_to_contract(self):
        import sys
        root=Path(__file__).resolve().parents[4]
        assets=root/"sandbox/lf_contract_gate_test/transversal_assets"
        for file,marker in (("AGENTS.md","**LF Router stage continuity"),("CLAUDE.md","## Router ACT-0001")):
            source=(root/file).read_text(encoding="utf-8")
            self.assertLess(source.index("**Mandatory mandate entry, before Router/profile selection:**"),source.index(marker))
            self.assertIn("continuity-and-claim.md#mandate-entry",source)
        rules=(assets/"continuity-and-claim.md").read_text(encoding="utf-8")
        self.assertIn("PUBLIC_SOURCE_SANDBOX_NON_EFFECT",rules)
        self.assertIn("retain ACT-0001 and Gate 2",rules)
        self.assertIn("before the child",rules)
        sys.path[:0]=[str(assets/"sandbox_construction"),str(assets/"capability_selector")]
        try:
            make=runpy.run_path(str(assets/"sandbox_construction/native_evaluation_consumer.py"))["_continuation"]
            policy={"policy_code":"POL-LF-HARNESS-MODULAR-CONFIGURATION","policy_version":"fixture",
                    "modules":{k:{"activation":"DISABLED","required":True,"when":k}
                               for k in ("ddl","declarative_dml","publication")}}
            for args in ({},{"policy":policy,"authorized_events":()}):
                c=make("CONTINUE_CANONICAL_NEXT_CONTRACT","instruction","acceptance",**args)
                for marker in ("SELECCIÓN DE ENTRADA (MANDATE_ENTRY_REQUIRED)","PUBLIC_SOURCE_SANDBOX_NON_EFFECT",
                               "conserva Router/Gate 2","antes del hijo","No inventes autoridad",
                               "siguiente contrato elegible ya autorizado"):
                    self.assertIn(marker,c["instruction"])
                self.assertFalse(c["effect_authority"])
                self.assertFalse(c["terminal_response_allowed"])
        finally:
            del sys.path[:2]

    def test_no_effect_entry_rejects_wrong_scope_and_enabled_effects(self):
        from types import SimpleNamespace
        scope="PUBLIC_SOURCE_SANDBOX_NON_EFFECT"
        policy={"scope":scope,"modules":{k:{"activation":"DISABLED"}
                for k in ("publication","ddl","declarative_dml","effect_authority")}}
        row={"policy_payload":policy,"policy_sha":"fixture"}
        def check(candidate):
            return m["modular_policy_source"](SimpleNamespace(sql=lambda *a,**kw:[candidate]),"fixture",scope)
        self.assertEqual(check(row),row)
        wrong=copy.deepcopy(row)
        wrong["policy_payload"]["scope"]="OPERATION"
        with self.assertRaisesRegex(RuntimeError,"NATIVE_ENTRY_SCOPE_MISMATCH"):
            check(wrong)
        for name in policy["modules"]:
            with self.subTest(module=name):
                bad=copy.deepcopy(row)
                bad["policy_payload"]["modules"][name]["activation"]="ENABLED"
                with self.assertRaisesRegex(RuntimeError,"NATIVE_ENTRY_EFFECT_MODULE_NOT_DISABLED"):
                    check(bad)
                del bad["policy_payload"]["modules"][name]
                with self.assertRaisesRegex(RuntimeError,"NATIVE_ENTRY_EFFECT_MODULE_NOT_DISABLED"):
                    check(bad)

    def test_core_closure_and_publication_guidance_have_distinct_owners(self):
        root = Path(__file__).resolve().parents[4]
        agents = (root / "AGENTS.md").read_text(encoding="utf-8")
        claude = (root / "CLAUDE.md").read_text(encoding="utf-8")
        rules = (root / "sandbox/lf_contract_gate_test/transversal_assets/continuity-and-claim.md").read_text(encoding="utf-8")
        closure = next(line for line in rules.splitlines()
                       if line.startswith("- **`NO_PENDING_CLOSURE_AND_AUTO_MERGE`"))
        self.assertIn("open_dispatches == 0", closure)
        self.assertIn("canonical admission/dispatch route", closure)
        self.assertIn("evidenced `BLOCKED_*`", closure)
        self.assertNotIn("Merge Train", closure)
        for guidance in (agents, claude):
            with self.subTest(guidance=guidance.splitlines()[0]):
                self.assertIn("[`NO_PENDING_CLOSURE_AND_AUTO_MERGE`](sandbox/lf_contract_gate_test/transversal_assets/continuity-and-claim.md#core-closure)", guidance)
                self.assertIn("`GOVERNED_DB_MATERIALIZATION_REQUIRED`", guidance)
        self.assertIn("CLAUDE.md#harness-modular-configuration", agents)
        self.assertIn("exact configuration recorded in its verified admission snapshot", claude)
        self.assertIn("exact contract and authorized event", claude)
        self.assertIn("never seed or count them as installed configuration", claude)
        self.assertEqual(claude.count("Poll the exact Train and PR to terminal"), 1)




class OpenCausalRecovery(unittest.TestCase):
    """Same open incident entry for distinct causal graphs, not live effect authority."""
    def setUp(self):
        import sys
        root=Path(__file__).resolve().parents[4]
        assets=root/"sandbox/lf_contract_gate_test/transversal_assets"
        sys.path[:0]=[str(assets/"sandbox_construction"),str(assets/"capability_selector")]
        try:
            self.consumer=runpy.run_path(str(assets/"sandbox_construction/native_evaluation_consumer.py"))
        finally:
            del sys.path[:2]

    def scenario(self, origin, chain, *, unknown=False, repeat=False, used=0):
        import hashlib
        key=lambda s:hashlib.sha256(s.encode()).hexdigest()
        make=m["recovery_incident"]
        incident=make(mandate="fixture-mandate",origin=origin,literal="observed rejection",
                      artifact_sha256=key("before"),evidence_ref="fixture://terminal",
                      observations={"material":chain[0]})
        graph={}
        for i,node in enumerate(["incident"]+chain):
            next_node=(["incident"]+chain)[i+1:i+2]
            graph[node]={"key":node,"state":"FAILED" if next_node or not unknown else "UNKNOWN",
                         "dependencies":next_node,"dependencies_complete":True,
                         "evidence_ref":"fixture://readback/"+node,"source_ref":"fixture://source/"+node,
                         "falsifier_ref":"fixture://probe/"+node,"root_cause_verified":not next_node and not unknown}
        class Port:
            def __init__(self): self.used=used;self.records=[];self.applied=[];self.continued=[]
            def inspect(self,inc,node): return graph[node]
            def attempts_readback(self,mandate):
                return {"verified":True,"mandate":mandate,"attempts_used":self.used,
                        "last_failure":incident if repeat else None}
            def plan(self,inc,trace):
                return {"authority_verified":True,"mandate":inc["mandate"],"artifact_sha256":inc["artifact_sha256"],
                        "production_write":False,"paid_model_api_calls":0,"frontier":trace["minimum_frontier"],
                        "delta_ref":"fixture://delta","authority_ref":"fixture://authority"}
            def reserve(self,inc,plan,history):
                self.used+=1
                return {"verified":True,"mandate":inc["mandate"],"attempts_used":self.used,
                        "delta_ref":plan["delta_ref"],"receipt_ref":"fixture://reservation"}
            def apply(self,inc,plan,res):
                self.applied.append(plan["frontier"])
                return {"verified":True,"delta_ref":plan["delta_ref"],"production_write":False,
                        "paid_model_api_calls":0,"artifact_sha256":key("after")}
            def revalidate(self,inc,applied):
                return {"terminal":True,"verified":True,"artifact_sha256":applied["artifact_sha256"],
                        "outcome":"PASS","evidence_ref":"fixture://terminal-pass"}
            def record(self,r): self.records.append(r)
            def continue_current(self,inc,validation): self.continued.append(validation)
        port=Port()
        result=m["resolve_incident"](incident,self.consumer,port)
        return result,port

    def test_sql_gate_recovers_at_data_origin(self):
        result,port=self.scenario("PASE",["emitter","predicate","relation","missing seed"])
        self.assertEqual(result["state"],"REVALIDATED")
        self.assertEqual(port.applied,[["missing seed"]])
        self.assertEqual(port.used,1)
        self.assertEqual(len(port.continued),1)

    def test_future_origin_recovers_at_contract_dependency(self):
        result,port=self.scenario("future consumer",["receiver","contract","binding","provider","signature"])
        self.assertEqual(result["state"],"REVALIDATED")
        self.assertEqual(port.applied,[["signature"]])
        self.assertEqual(len(port.continued),1)

    def test_unknown_repeated_and_exhausted_never_apply(self):
        for options,expected in (({"unknown":True},"NEEDS_MORE_EVIDENCE"),
                                 ({"repeat":True},"NO_PROGRESS"),({"used":3},"BUDGET_EXHAUSTED")):
            result,port=self.scenario("PG17",["dependency"],**options)
            self.assertEqual(result["state"],expected)
            self.assertEqual(port.applied,[])
            self.assertEqual(port.continued,[])
            self.assertFalse(result["effect_authority"])

    def test_terminal_literal_emitter_disambiguation(self):
        source="""DO $one$ BEGIN
 IF false THEN RAISE EXCEPTION 'OBSERVED_FAILURE'; END IF;
 END $one$;
 DO $two$ BEGIN
 IF true THEN RAISE EXCEPTION 'OBSERVED_FAILURE'
 USING DETAIL=jsonb_build_object('missing_rows',0)::text; END IF;
 END $two$;"""
        observed=m["observed_process_failure"]('ERROR: OBSERVED_FAILURE\nDETAIL: {"missing_rows":0}\nCONTEXT: inline_code_block')
        candidates=m["sql_emitter_candidates"](source,observed)
        self.assertEqual(len(candidates),1)
        self.assertEqual(candidates[0]["detail_matches"],1)
        self.assertIn("missing_rows",observed["details"][0])
        self.assertEqual(m["sql_emitter_candidates"](source,{"literal":"unrelated engine error"}),[])

    def test_unadmitted_ci_observation_is_not_a_repair_budget(self):
        class Port:
            def inspect(self,inc,key):
                return {"key":key,"state":"UNKNOWN","dependencies":[],"dependencies_complete":False,
                        "evidence_ref":"fixture://terminal"}
            def attempts_readback(self,mandate): return {"verified":False,"mandate":mandate}
            def record(self,r): self.recorded=r
        p=Port()
        result=m["resolve_incident"]({"mandate":"fixture-mandate"},self.consumer,p)
        self.assertEqual(result["state"],"NEEDS_MORE_EVIDENCE")
        self.assertFalse(result["authority_verified"])
        self.assertNotIn("budget",result)

    def test_branching_and_cycles(self):
        graph={"incident":["left","right"],"left":["origin"],"right":["origin"],"origin":[]}
        def inspect(incident,key):
            return {"key":key,"state":"FAILED","dependencies":graph[key],"dependencies_complete":True,
                    "evidence_ref":"fixture://readback/"+key,"source_ref":"fixture://source/"+key,
                    "falsifier_ref":"fixture://probe/"+key,"root_cause_verified":not graph[key]}
        result=m["causal_frontier"]({},inspect)
        self.assertEqual(result["minimum_frontier"],["origin"])
        self.assertTrue(result["root_cause_verified"])
        graph["origin"]=["incident"]
        self.assertFalse(m["causal_frontier"]({},inspect)["root_cause_verified"])


class BoundedRecoveryLoop(unittest.TestCase):
    """Exercise the existing runner loop with deterministic boundary doubles.
    This is not live native, semantic diagnosis, or production attestation.
    """
    def run_scenario(self, settlements, *, enabled=True, limit=3, child_repairs=0,
                     expected_error=None):
        import json
        import sys
        from unittest.mock import Mock, patch
        root=Path(__file__).resolve().parents[4]
        assets=root/"sandbox/lf_contract_gate_test/transversal_assets"
        sys.path[:0]=[str(assets/"sandbox_construction"),str(assets/"capability_selector")]
        try:
            consumer=runpy.run_path(str(assets/"sandbox_construction/native_evaluation_consumer.py"))
        finally:
            del sys.path[:2]
        policy={"modules":{"recorder":{"recovery":{"enabled":enabled,"max_attempts":limit}}}}
        snapshot={"snapshot":{"policy_payload":policy}}
        steps=[{"step_id":s} for s in ("first","second")]
        def opened(index):
            return {"state":"OPEN","offer":{"dispatch_id":index+1,
                    "cursor_step":steps[index]["step_id"]},"offer_sha256":"fixture-offer"}
        init={"offer":opened(0),"modular_configuration":snapshot,"admission":{}}
        pending=iter(settlements)
        claims=[]; repairs=[]; successors=[]; observed=[]
        receiver=Mock()
        receiver.head=receiver.event_sha=receiver.run="fixture"
        receiver.pr_number=receiver.issue=None
        def sql(query,eid,cursor,**kwargs):
            if "'attempts_used'" in query:
                total=child_repairs+len(repairs)
                return {"scope_count":2 if child_repairs else 1,"total":total,
                        "verified":total,"attempts_used":total,"rejudges":0}
            if "lf_native_sandbox_claim_v1" in query:
                return {"state":"CLAIMED","dispatch_claim":{"lease_fence":1},
                        "contract_pin_sha256":"fixture-pin","dispatch_claim_sha256":"fixture-claim",
                        "contract":{"task":{"kind":"EVALUATE"}}}
            if "lf_canonical_sha256_v1" in query and "lf_native_sandbox_settle_v1" not in query:
                return "fixture-digest"
            if "lf_native_sandbox_settle_v1" in query:
                state=next(pending)
                observed.append((cursor,state))
                return {"state":state}
            if "'repair_pins'" in query:
                return {}
            self.fail("Unexpected receiver query: "+query)
        receiver.sql.side_effect=sql
        def dispatch(request):
            b=request["binding"]
            if b["phase"]=="CLAIM":
                claims.append(b["cursor_step"])
                return {"material":request["reply_format"],"response_ref":"fixture-claim"}
            if b["lease_fence"]!=1:
                raise RuntimeError("NATIVE_CONTRACT_CLAIM_READBACK_REQUIRED")
            return {"material":{"verdict":"FAIL"},"response_ref":"fixture-judgment"}
        def repair(receiver, dispatch, consumer, handoff, settled, original, entry):
            cursor=handoff["binding"]["cursor_step"]
            repairs.append(cursor)
            entry.setdefault("repairs",[]).append({"state":"CONSUMED"})
            return {"material":{"verdict":"PASS"},"response_ref":"fixture-repair"}
        def successor(receiver,eid,settled,steps):
            successors.append(claims[-1])
            return opened(1) if len(successors)==1 else {"state":"NO_OPEN_DISPATCH"}
        def checkpoint(receiver,eid,history,offer,reason):
            return {"exit_gate":{"reason":reason,"terminal_response_allowed":False},"history":history}
        output=Mock()
        prior={"execution_id":"fixture-child","history":[{"repairs":[{} for _ in range(child_repairs)]}]} if child_repairs else None
        runner=m["consume_operation"]
        with patch.dict(runner.__globals__,{"require_current":lambda *a:None,
                 "resolve_refusal":repair,"resolve_consumed_successor":successor,
                 "terminal_readback":lambda *a:{"fixture_only":True},
                 "modular_policy_readback":lambda *a:snapshot,"failure_checkpoint":checkpoint}):
            if expected_error:
                with self.assertRaisesRegex(RuntimeError,expected_error):
                    runner(receiver,dispatch,consumer,"fixture-owner","fixture-execution",
                           steps,init,output,prior_child=prior)
            else:
                runner(receiver,dispatch,consumer,"fixture-owner","fixture-execution",
                       steps,init,output,prior_child=prior)
        self.assertIsNone(next(pending,None),"Unused settlement: runner did not follow expected path")
        record=json.loads(output.write_text.call_args.args[0])
        self.assertFalse(record.get("effect_authority",False))
        return claims,repairs,successors,observed,record

    def test_budget_uses_verified_pin_readback_not_python_history(self):
        from unittest.mock import Mock
        receiver=Mock(run="fixture-run")
        receiver.sql.return_value={"scope_count":2,"total":3,"verified":3,
                                   "attempts_used":2,"rejudges":1}
        self.assertEqual(m["recovery_attempts_readback"](receiver,"fixture-parent",[],
                         {"execution_id":"fixture-child","history":[]}),2)
        receiver.sql.return_value["verified"]=2
        with self.assertRaisesRegex(RuntimeError,"NATIVE_PROJECTION_PARENT_SCOPE_UNVERIFIED"):
            m["recovery_attempts_readback"](receiver,"fixture-parent",[],
                         {"execution_id":"fixture-child","history":[]})

    def test_repair_then_continue_next_step(self):
        claims,repairs,successors,observed,record=self.run_scenario(
            ["BLOCKED","CONSUMED","CONSUMED"])
        self.assertEqual(claims,["first","second"])
        self.assertEqual(repairs,["first"])
        self.assertEqual(successors,claims)
        self.assertEqual(observed,[("first","BLOCKED"),("first","CONSUMED"),("second","CONSUMED")])
        self.assertEqual(record["exit_gate"],{"fixture_only":True})

    def test_budget_shared_across_steps(self):
        claims,repairs,successors,_,record=self.run_scenario(
            ["BLOCKED","CONSUMED","BLOCKED"],limit=1,expected_error="REPAIR_BUDGET_EXHAUSTED")
        self.assertEqual(claims,["first","second"])
        self.assertEqual(repairs,["first"])
        self.assertEqual(successors,["first"])
        self.assertFalse(record["exit_gate"]["terminal_response_allowed"])

    def test_budget_shared_with_child(self):
        _,repairs,successors,_,record=self.run_scenario(
            ["BLOCKED"],child_repairs=3,expected_error="REPAIR_BUDGET_EXHAUSTED")
        self.assertEqual(repairs,[])
        self.assertEqual(successors,[])
        self.assertEqual(len(record["child_receipt"]["history"][0]["repairs"]),3)

    def test_off_preserves_block_and_no_retry(self):
        _,repairs,successors,_,record=self.run_scenario(
            ["BLOCKED"],enabled=False,expected_error="AUTOMATIC_RECOVERY_DISABLED")
        self.assertEqual(repairs,[])
        self.assertEqual(successors,[])
        self.assertEqual(record["history"][0]["receipt"]["state"],"BLOCKED")
        self.assertFalse(record["exit_gate"]["terminal_response_allowed"])



class RecoveryLedgerPG17(unittest.TestCase):
    """Real PostgreSQL query regression over sandbox fixture rows, not a native judgment."""
    def test_material_budget_and_fresh_container_boundary(self):
        import hashlib
        import json
        import os
        import subprocess
        import time
        import uuid

        if not (os.environ.get("GITHUB_ACTIONS")=="true"
                and os.environ.get("PGDATABASE")=="lf_harness_lifecycle_sandbox"
                and os.environ.get("PGHOST")=="127.0.0.1"):
            self.skipTest("isolated PG17 workflow only")
        root=Path(__file__).resolve().parents[4]
        runtime=Path(__file__).resolve().parent.relative_to(root)
        sha=lambda value:hashlib.sha256(value.encode()).hexdigest()
        nonce=uuid.uuid4().hex
        eid="fixture-"+nonce
        op="OP_FIXTURE_"+nonce.upper()
        step="fixture_step"

        def open_container():
            name="lf-recovery-fixture-"+uuid.uuid4().hex
            subprocess.run(["docker","run","-d","--rm","--network","none","--pull","never",
                "--name",name,"-e","POSTGRES_PASSWORD=fixture-only",
                "-v",str(root)+":/work:ro","-w","/work","postgres:17"],
                check=True,capture_output=True,text=True,timeout=30)
            self.addCleanup(lambda:subprocess.run(["docker","rm","-f",name],
                capture_output=True,timeout=30))
            command=["docker","exec","-i","-e","PGPASSWORD=fixture-only",name,
                "psql","-h","127.0.0.1","-U","postgres","-d","postgres",
                "-X","-Atq","-v","ON_ERROR_STOP=1"]
            for _ in range(60):
                ready=subprocess.run(command+["-c","SELECT 1"],capture_output=True,
                                     text=True,timeout=10)
                if ready.returncode==0 and ready.stdout.strip()=="1":
                    break
                time.sleep(1)
            else:
                self.fail("isolated PG17 not ready")
            for part in ("schema","lifecycle","recorder","catalog","operational"):
                result=subprocess.run(command+["-f",str(runtime/(part+".sql"))],
                    capture_output=True,text=True,timeout=45)
                self.assertEqual(result.returncode,0,result.stderr[-5000:])
            return name,command

        class Receiver:
            def __init__(self,command,revision):
                self.command=command
                self.head=sha(nonce+revision)[:40]
                self.run=str(uuid.uuid4().int)
            def sql(self,query,eid,cursor,**extra):
                values={"eid":eid,"cursor":cursor,"head":self.head,**extra}
                args=self.command.copy()
                for key,value in values.items():
                    args.extend(("-v",key+"="+str(value)))
                result=subprocess.run(args,input=query,capture_output=True,text=True,timeout=30)
                if result.returncode:
                    raise AssertionError(result.stderr[-5000:])
                return json.loads(result.stdout)

        first_name,command=open_container()
        # Existing exit fixture, replayed through a transaction on the same isolated PG17.
        sample=ExitGate("test_clean")
        sample.setUp()
        replay=subprocess.run(command+["-v","receipt="+json.dumps(sample.final)],input="""
BEGIN;
CREATE TEMP VIEW exit_sample AS SELECT :'receipt'::jsonb AS data;
SELECT data FROM exit_sample;
SAVEPOINT original;
CREATE OR REPLACE TEMP VIEW exit_sample AS
 SELECT jsonb_set(jsonb_set(jsonb_set(:'receipt'::jsonb,'{execution,lease,held}','true'),
        '{contracts_consumed}','1'),'{attempts,0,identity_verifiable}','false') AS data;
SELECT data FROM exit_sample;
ROLLBACK TO original;
SELECT data FROM exit_sample;
ROLLBACK;
""",capture_output=True,text=True,timeout=30,check=True)
        original,altered,restored=map(json.loads,replay.stdout.splitlines())
        sample.final=original
        expected_exit=sample.verify()
        sample.final=altered
        with self.assertRaisesRegex(RuntimeError,"^NATIVE_TERMINAL_EXECUTION_NOT_CLOSED$") as err:
            sample.verify()
        self.assertEqual([x["domain"] for x in err.exception.failures],
                         ["execution","contracts","step.0.contract"])
        self.assertTrue(all(x["detail"]["action"] for x in err.exception.failures))
        self.assertEqual(restored,original)
        sample.final=restored
        self.assertEqual(sample.verify(),expected_exit)
        print("F12_EXIT_PG17 failures=3 rollback=identical authority=false",flush=True)
        successor=SuccessorReadback("test_existing_offer")
        successor.setUp()
        snapshot={"execution":successor.active,"offer":successor.open}
        probe=subprocess.run(command+["-v","snapshot="+json.dumps(snapshot)],input="""
BEGIN;
CREATE TEMP VIEW successor_sample AS SELECT :'snapshot'::jsonb AS data;
SELECT data FROM successor_sample;
SAVEPOINT before_damage;
CREATE OR REPLACE TEMP VIEW successor_sample AS
 SELECT jsonb_set(jsonb_set(:'snapshot'::jsonb,'{execution,cursor_step}','"inspect"'),
                  '{execution,lease,held}','true') AS data;
SELECT data FROM successor_sample;
ROLLBACK TO before_damage;
SELECT data FROM successor_sample;
ROLLBACK;
""",capture_output=True,text=True,timeout=30,check=True)
        before,damaged,after=map(json.loads,probe.stdout.splitlines())
        self.assertEqual(successor.call([before]),(successor.open,0))
        with self.assertRaisesRegex(RuntimeError,"^NATIVE_SUCCESSOR_CANONICAL_CURSOR_MISMATCH$") as problem:
            successor.call([damaged])
        self.assertEqual([f["domain"] for f in problem.exception.failures],["cursor","lease"])
        self.assertTrue(all(f["detail"]["action"] for f in problem.exception.failures))
        self.assertEqual(after,before)
        self.assertEqual(successor.call([after]),(successor.open,0))
        print("F12_SUCCESSOR_PG17 failures=2 rollback=identical enqueues=0",flush=True)
        first=Receiver(command,"first")
        first.repo="fixture/recovery"; first.branch="fixture-branch"
        first.pr_number=int(uuid.uuid4().int % 1_000_000)+1
        first.issue=int(uuid.uuid4().int % 1_000_000)+1
        config={"scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT","steps":[{"step_id":step}]}
        mandate=m["direct_mandate_identity"](first,config)
        first.sql("""INSERT INTO public.lf_operation_registry
          (operation_code,version,status,source_repo,source_paths,applies_to_asset_type,lifecycle_state_code)
          VALUES(:'op','v1','ACTIVE','fixture/recovery','[]'::jsonb,'OTHER','OP_ACTIVE');
          INSERT INTO public.lf_operation_execution
          (execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,
           idempotency_key,request_sha256)
          VALUES(:'eid',:'op','OTHER',:'head','fixture/recovery','sandbox/native','IN_PROGRESS',
            jsonb_build_object('native_sandbox',true,'cost_mode','ZERO_COST_ONLY',
              'candidate_head_sha',:'head','run_id',:'run_id','fixture_only',true,
              'direct_mandate',:'mandate'::jsonb),:'eid',:'request_sha');
          INSERT INTO private.lf_execution_pins_v1
            (execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
          SELECT :'eid','OPERATION_REVISION','',public.lf_operation_revision_sha256_v1(:'op'),'{}'::jsonb,
            (SELECT stage FROM private.lf_lifecycle_stages_v1 WHERE code='ADMISSION');
          SELECT jsonb_build_object('execution_id',:'eid');""",eid,step,op=op,run_id=first.run,
            mandate=json.dumps(mandate),request_sha=sha(nonce+"request"))

        def add_attempt(number,build,artifact,evaluation,rejudge_source=None,receiver=None,execution=None):
            receiver=receiver or first; execution=execution or eid
            return receiver.sql("""WITH a AS (
              INSERT INTO private.lf_operation_step_attempts_v1
                (execution_id,step_id,step_order,attempt_no,tg_op,step_status,operation_code,
                 target_code,contract_source,identity_verifiable,effect_class,outcome,
                 build_sha256,artifact_sha256,evaluation_sha256,build_inputs,build_inputs_complete,
                 reuse_decision,would_reuse_from_attempt_id,artifact_equal_to_reuse_source,harness_overhead_ms)
              VALUES(:'eid',:'cursor',1,:'attempt_no'::int,'INSERT','BLOCKED',:'op',
                :'head','PINNED_REVISION',true,'COGNITIVE_RESULT','FAIL',
                :'build',:'artifact',:'evaluation','{}'::jsonb,true,
                CASE WHEN :'source'='' THEN 'FULL_BUILD_AND_JUDGE' ELSE 'REUSE_ARTIFACT_REJUDGE' END,
                nullif(:'source','')::bigint,:'source'<>'',0)
              RETURNING attempt_id
            ), material AS (
              SELECT attempt_id,jsonb_build_object('step_id',:'cursor',
                'refusal',jsonb_build_object('attempt_id',attempt_id)) AS payload FROM a
            ), pin AS (
              INSERT INTO private.lf_execution_pins_v1
                (execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
              SELECT :'eid','ARTIFACT','native-repair:'||attempt_id,
                private.lf_canonical_sha256_v1(payload),payload,
                (SELECT stage FROM private.lf_lifecycle_stages_v1 WHERE code='RECOVERY')
              FROM material RETURNING seq
            ) SELECT jsonb_build_object('attempt_id',a.attempt_id,'pin',pin.seq)
              FROM a CROSS JOIN pin;""",execution,step,op=op,attempt_no=number,
                build=build,artifact=artifact,evaluation=evaluation,
                source="" if rejudge_source is None else rejudge_source)["attempt_id"]

        add_attempt(1,sha(nonce+"build-a"),sha(nonce+"artifact-a"),sha(nonce+"eval-a"))
        self.assertEqual(m["recovery_attempts_readback"](first,eid,[]),1)
        # Export one real ledger count from container A. The archive metadata is
        # a transport fixture; no claim of a live GitHub run or native judgment.
        proof=m["recovery_continuity_checkpoint"](first,eid,[],None,
            {"direct_mandate":mandate,"local_parent_execution_id":eid})
        self.assertEqual(proof["attempts_used"],1)
        import io
        import zipfile
        raw=io.BytesIO()
        receipt={"head_sha":first.head,"run_id":first.run,"effect_authority":False,
                 "recovery_continuity":proof}
        with zipfile.ZipFile(raw,"w",compression=zipfile.ZIP_DEFLATED) as z:
            z.writestr("native-issue-dispatch-receipt.json",json.dumps(receipt))
        archive=raw.getvalue()
        run={"id":int(first.run),"head_sha":first.head,"status":"completed",
             "run_attempt":1,"event":"pull_request","head_repository":{"full_name":first.repo},
             "head_branch":first.branch,"pull_requests":[{"number":first.pr_number}]}
        artifact_meta={"id":uuid.uuid4().int,"digest":"sha256:"+hashlib.sha256(archive).hexdigest(),
            "expired":False,"name":"lf-native-issue-receiver-receipt",
            "workflow_run":{"id":run["id"],"head_sha":first.head}}
        helper=runpy.run_path(str(Path(__file__).with_name("native_response.py")))
        prior=helper["read_recovery_archive"](archive,artifact_meta,run,mandate)
        self.assertEqual(prior["proof"]["attempts_used"],1)
        with self.assertRaisesRegex(ValueError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
            helper["read_recovery_archive"](archive+b"corrupt",artifact_meta,run,mandate)
        with self.assertRaisesRegex(ValueError,"ARTIFACT_CARRIER_SCOPE_UNATTESTED"):
            helper["read_recovery_archive"](archive,artifact_meta,run,dict(mandate,branch="foreign"))
        build,artifact=sha(nonce+"build-b"),sha(nonce+"artifact-b")
        previous=add_attempt(2,build,artifact,sha(nonce+"eval-b"))
        self.assertEqual(m["recovery_attempts_readback"](first,eid,[]),2)
        add_attempt(3,build,artifact,sha(nonce+"eval-c"),previous)
        self.assertEqual(m["recovery_attempts_readback"](first,eid,[]),2)
        # Compile and execute the exact refusal readback against the real schema.
        # No dispatch is admitted by this fixture, so the result must be empty.
        self.assertEqual(m["repair_readback"](first,{"execution_id":eid,"cursor_step":step,
            "dispatch_id":previous,"lease_fence":previous,
            "contract_pin_sha256":sha(nonce+"contract"),
            "dispatch_claim_sha256":sha(nonce+"claim")}),{})
        print("LF_D07_PG17_LOCAL_REPAIR_BUDGET=1,2,2; REJUDGE_NOT_CHARGED",flush=True)
        # Destroy the first carrier, then actually open a fresh database and
        # different run/head. An old ID is not an admitted execution here.
        subprocess.run(["docker","rm","-f",first_name],check=True,capture_output=True,timeout=30)
        _,command=open_container()
        second=Receiver(command,"second")
        self.assertNotEqual(first.head,second.head)
        self.assertNotEqual(first.run,second.run)
        with self.assertRaisesRegex(RuntimeError,"^NATIVE_PROJECTION_PARENT_SCOPE_UNVERIFIED$") as gate:
            m["recovery_attempts_readback"](second,eid,[])
        print("LF_D07_PG17_FRESH_CONTAINER_REFUSAL="+str(gate.exception),flush=True)
        second.repo=first.repo; second.branch=first.branch; second.pr_number=first.pr_number
        second.issue=first.issue
        self.assertEqual(m["direct_mandate_identity"](second,config),mandate)
        successor="fixture-"+uuid.uuid4().hex
        second.sql("""INSERT INTO public.lf_operation_registry
          (operation_code,version,status,source_repo,source_paths,applies_to_asset_type,lifecycle_state_code)
          VALUES(:'op','v1','ACTIVE','fixture/recovery','[]'::jsonb,'OTHER','OP_ACTIVE');
          INSERT INTO public.lf_operation_execution
          (execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,
           idempotency_key,request_sha256)
          VALUES(:'eid',:'op','OTHER',:'head','fixture/recovery','sandbox/native','IN_PROGRESS',
            jsonb_build_object('native_sandbox',true,'cost_mode','ZERO_COST_ONLY',
              'candidate_head_sha',:'head','run_id',:'run_id','fixture_only',true,
              'direct_mandate',:'mandate'::jsonb),:'eid',:'request_sha');
          INSERT INTO private.lf_execution_pins_v1
            (execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
          SELECT :'eid','OPERATION_REVISION','',public.lf_operation_revision_sha256_v1(:'op'),'{}'::jsonb,
            (SELECT stage FROM private.lf_lifecycle_stages_v1 WHERE code='ADMISSION');
          SELECT jsonb_build_object('execution_id',:'eid');""",successor,step,op=op,run_id=second.run,
            mandate=json.dumps(mandate),request_sha=sha(nonce+"request"))
        m["bind_prior_recovery"](second,successor,mandate,prior)
        self.assertEqual(m["recovery_attempts_readback"](second,successor,[]),1)
        new_attempt=add_attempt(1,build,artifact,sha(nonce+"new-eval"),receiver=second,execution=successor)
        self.assertEqual(m["recovery_attempts_readback"](second,successor,[]),2)
        add_attempt(2,build,artifact,sha(nonce+"new-rejudge"),new_attempt,receiver=second,execution=successor)
        self.assertEqual(m["recovery_attempts_readback"](second,successor,[]),2)
        final_proof=m["recovery_continuity_checkpoint"](second,successor,[],None,
            {"direct_mandate":mandate,"prior_recovery":prior,"local_parent_execution_id":successor})
        self.assertEqual(final_proof["attempts_used"],2)
        self.assertEqual(final_proof["prior_archive_digest"],artifact_meta["digest"])
        self.assertFalse(final_proof["historical_approvals_transfer"])
        print("LF_D07_PG17_DIRECT_MANDATE_CONTINUITY=1,2,2; ARCHIVE_DIGEST_VERIFIED",flush=True)

class D06P3IndependentCandidate(unittest.TestCase):
    def test_descriptor_is_independent_of_installation(self):
        assets = Path(__file__).resolve().parents[2] / "transversal_assets"
        descriptor = json.loads((assets / "d06_p3_contract_candidate_v1.json").read_text())
        self.assertEqual(descriptor["node"], "MODULO.D06")
        self.assertEqual(descriptor["inherits"], "ETAPA.ADMISION")
        self.assertEqual(descriptor["status"], "CANDIDATE_NOT_ACTIVATED")
        self.assertFalse(descriptor["live_ci"]["production_write"])
        self.assertNotIn("d06_installation_contract_candidate_v1.json",
                         (assets / "d06_live_ci.py").read_text())
        self.assertTrue((assets / "d06_package_enforcement_v1.sql").is_file())

    def test_invalid_receipt_accumulates_all_domains(self):
        assets = Path(__file__).resolve().parents[2] / "transversal_assets"
        validate = runpy.run_path(str(assets / "d06_package_enforcement.py"))["validate_receipt"]
        report = validate({}, {"head_sha": "test"})
        self.assertFalse(report.passed)
        self.assertEqual({x["domain"] for x in report.failures},
                         {"identity", "package", "decision", "authority"})
        self.assertTrue(all(x.get("detail", {}).get("action") or x.get("action")
                            or "action" in str(x) for x in report.failures))


class DynamicDependencyGroups(unittest.TestCase):
    def test_group_envelope_bounds_and_multiple_checkpoints(self):
        from types import SimpleNamespace
        rd=SimpleNamespace(sql=lambda *a,**k:{"security":"a"*64,"data":"b"*64})
        steps=[{"step_id":"security"},{"step_id":"data"}]
        parents=[{"step_id":"discover","criteria":["security need","data need"]},
                 {"step_id":"review","criteria":["later need"]},{"step_id":"integrate","criteria":[]}]
        specs=[{"discovery_step":"discover","criterion":"security need","choices":["security"]},
               {"discovery_step":"discover","criterion":"data need","choices":["data"]},
               {"discovery_step":"review","criterion":"later need","choices":["security","data"]}]
        env,_=m["dynamic_dependency_envelope"](rd,"parent",specs,steps,parents)
        self.assertEqual([d["resume_step"] for d in env["dependencies"]],["review","review","integrate"])
        self.assertNotIn("child_execution_id",json.dumps(env))
        for bad in (specs+[specs[0]], [{**specs[0],"choices":["foreign"]}],
                    [{**specs[0],"discovery_step":"integrate"}]):
            with self.assertRaises(RuntimeError):
                m["dynamic_dependency_envelope"](rd,"parent",bad,steps,parents)
    def test_parallel_group_waits_and_recovers_without_false_parent_pass(self):
        from types import SimpleNamespace
        from threading import Barrier
        from tempfile import TemporaryDirectory
        from unittest.mock import patch
        fn=m["consume_dependency_groups"]
        for fail in (False,True):
            with self.subTest(fail=fail), TemporaryDirectory() as tmp:
                ids=["child-a","child-b"]; barrier=Barrier(2,timeout=3); bound=set()
                bindings=[{"child_execution_id":c,"dependency_key":k*64,"discovery_sha256":"a"*64,
                           "resume_step":"apply","parent_execution_id":"parent","dynamic_choice":k}
                          for c,k in zip(ids,["a","b"])]
                def wait():
                    return {"state":"BLOCKED","dependency_wait":True,"code":"NATIVE_PARENT_CHILD_TERMINAL_REQUIRED"}
                def sql(q,*args,**kw):
                    if "count(*)" in q: return {"children":0,"early":{"state":"BLOCKED"}}
                    if "bind_group" in q:
                        state="REPLAY_BOUND" if getattr(rd,"selected",False) else "BOUND";rd.selected=True
                        return {"state":state,"bindings":bindings,"effect_authority":False}
                    if "'revision_current'" in q:
                        return {"execution_id":"parent","cursor":"apply","status":"IN_PROGRESS","revision_current":True,
                                "revision_sha256":"a"*64,"dependencies":[{"binding":b,"discovery_verified":True,
                                "child_status":"COMPLETED" if b["child_execution_id"] in finished else None,
                                "lineage_verified":True,"terminal_verified":True,
                                "terminal_proof":{"child_execution_id":b["child_execution_id"]} if b["child_execution_id"] in bound else None}
                                for b in bindings]}
                    if "offer_v1" in q: return wait()
                    child=kw.get("child")
                    if child is None or child not in finished: return {"state":"BLOCKED"}
                    state="REPLAY_BOUND" if child in bound else "BOUND";bound.add(child)
                    b=next(x for x in bindings if x["child_execution_id"]==child)
                    return {"state":state,"effect_authority":False,"proof_sha256":"b"*64,
                            "proof":{"binding":b,"child_execution_id":child,"effect_authority":False,
                                     "child_contracts_consumed":1,"child_receipt_sha256s":["c"*64]},
                            "offer":wait() if len(bound)<2 else {"state":"OPEN","offer":{"execution_id":"parent"}}}
                finished=set();rd=SimpleNamespace(sql=sql)
                def consume(receiver,dispatch,consumer,owner,eid,steps,init,path,**kwargs):
                    if eid=="parent":
                        children=kwargs["dynamic_child"]({"receipt_sha256":"a"*64},"apply",[],[])
                        return {"child_receipts":children,"exit_gate":{"contracts_consumed":2}}
                    barrier.wait()
                    if fail and eid=="child-b":
                        path.write_text(json.dumps({"execution_id":eid,"history":[]}))
                        raise RuntimeError("NATIVE_RESPONSE_TIMEOUT_NONTERMINAL")
                    finished.add(eid)
                    return {"execution_id":eid,"history":[{"receipt":{"receipt_sha256":"c"*64}}],
                            "exit_gate":{"state":"TERMINAL_READBACK_VERIFIED","open_dispatches":0,
                                         "lease_held":False,"contracts_consumed":1}}
                with patch.dict(fn.__globals__,{"admit_operation":lambda *a,**kw:{"offer":{"state":"OPEN"}},
                                               "consume_operation":consume}):
                    args=(rd,None,None,"owner","parent","op",[],{},{"dependencies":[{"resume_step":"apply"}]*2},
                          {"a":[],"b":[]},None,"scope",{},None,Path(tmp)/"receipt.json",None)
                    if fail:
                        with self.assertRaisesRegex(RuntimeError,"NATIVE_DEPENDENCY_CONTINUATION_REQUIRED") as caught:
                            fn(*args)
                        self.assertEqual(caught.exception.dependency_checkpoints[0]["execution_id"],"child-b")
                        self.assertEqual(bound,{"child-a"})
                        self.assertFalse((Path(tmp)/"receipt.json").exists())
                    else:
                        result=fn(*args)
                        self.assertEqual(bound,set(ids))
                        self.assertEqual(result["exit_gate"]["mandate_contracts_consumed"],4)
                        self.assertTrue(result["exit_gate"]["parent_completion_attested"])
                        group=result["dynamic_group_readback"]["groups"][0]
                        self.assertTrue(group["children"][0]["terminal_binding"]["offer"]["dependency_wait"])
                        self.assertEqual(group["children"][1]["terminal_binding"]["offer"]["state"],"OPEN")


class NestedOptionalDependencyQualification(unittest.TestCase):
    def test_pinned_nested_choice_and_optional_selection_budget(self):
        from types import SimpleNamespace
        import hashlib
        def digest(v):
            return hashlib.sha256(json.dumps(v,sort_keys=True,separators=(",",":")).encode()).hexdigest()
        def sql(q,*a,**k):
            if "jsonb_each" in q: return {key:digest(v) for key,v in json.loads(k["choices"]).items()}
            return digest(json.loads(k["value"]))
        receiver=SimpleNamespace(sql=sql)
        steps=[{"step_id":"middle","criteria":["need"]},{"step_id":"integrate","criteria":[]},
               {"step_id":"leaf","criteria":[]}]
        parents=[{"step_id":"discover","criteria":["required","optional"]},{"step_id":"close","criteria":[]}]
        leaf_spec={"discovery_step":"middle","criterion":"need","choices":["leaf"]}
        nested={"middle":{"steps":["middle","integrate"],"dependencies":[leaf_spec]}}
        specs=[{"discovery_step":"discover","criterion":"required","choices":["middle"]},
               {"discovery_step":"discover","criterion":"optional","choices":["leaf"],"optional":True}]
        plans={}
        env,choices=m["dynamic_dependency_envelope"](receiver,"root",specs,steps,parents,nested_choices=nested,plans=plans)
        self.assertEqual(env["dependencies"][0]["choice_envelopes"]["middle"],digest(plans["middle"][0]))
        self.assertEqual(plans["middle"][1],3)
        self.assertEqual(len(choices["middle"]),2)
        self.assertTrue(env["dependencies"][1]["optional"])
        self.assertNotIn("child_execution_id",json.dumps(env))
        bad={"middle":{"steps":["middle","integrate"],"dependencies":[{**leaf_spec,"choices":["middle"]}]}}
        with self.assertRaisesRegex(RuntimeError,"NATIVE_DYNAMIC_CYCLE"):
            m["dynamic_dependency_envelope"](receiver,"root",specs,steps,parents,nested_choices=bad,plans={})
        with self.assertRaises(RuntimeError):
            m["dynamic_dependency_envelope"](receiver,"root",[specs[0],{**specs[1],"optional":"yes"}],steps,parents)
    def test_optional_skip_has_no_execution_and_replays_exact_pin(self):
        from types import SimpleNamespace
        from tempfile import TemporaryDirectory
        from unittest.mock import patch
        fn=m["consume_dependency_groups"]; seen=[]
        skip={"disposition":"SKIPPED","dependency_key":"c"*64,"parent_execution_id":"root",
              "discovery_sha256":"a"*64,"resume_step":"close","reason":"SKIP: no UI decision","effect_authority":False}
        def sql(q,*a,**k):
            if "count(*)" in q: return {"children":0,"early":{"state":"BLOCKED"}}
            if "bind_group" in q:
                state="REPLAY_BOUND" if seen else "BOUND";seen.append(state)
                return {"state":state,"bindings":[skip],"effect_authority":False}
            if "'revision_current'" in q:
                return {"execution_id":"root","cursor":"close","status":"IN_PROGRESS","revision_current":True,
                        "revision_sha256":"a"*64,"dependencies":[{"binding":skip,"discovery_verified":True,
                        "child_status":None,"terminal_proof":None}]}
            if "offer_v1" in q: return {"state":"OPEN","offer":{"execution_id":"root"}}
            raise AssertionError(q)
        def consume(*a,**k):
            children=k["dynamic_child"]({"receipt_sha256":"a"*64},"close",[],[])
            return {"child_receipts":children,"exit_gate":{"contracts_consumed":2}}
        def forbidden(*a,**k): raise AssertionError("optional skip cannot admit a child")
        with TemporaryDirectory() as tmp, patch.dict(fn.__globals__,{"consume_operation":consume,"admit_operation":forbidden}):
            result=fn(SimpleNamespace(sql=sql),None,None,"owner","root","op",[],{},
                     {"dependencies":[{"resume_step":"close","optional":True}]},{},None,"scope",{},None,
                     Path(tmp)/"receipt.json",None)
            self.assertEqual(result["child_receipts"],[])
            self.assertEqual(result["exit_gate"]["mandate_contracts_consumed"],2)
            self.assertEqual(result["dynamic_group_readback"]["groups"][0]["optional_dispositions"],[skip])
            self.assertEqual(seen,["BOUND","REPLAY_BOUND"])


class DurableDependencyCheckpointQualification(unittest.TestCase):
    def test_recover_from_ledger_without_worker_history(self):
        from types import SimpleNamespace
        from copy import deepcopy
        binding={"parent_execution_id":"p","resume_step":"70","dependency_key":"x",
                 "child_execution_id":"c"}
        row={"binding":binding,"discovery_verified":True,"child_status":None,
             "lineage_verified":None,"terminal_verified":None,"terminal_proof":None}
        snapshot={"execution_id":"p","cursor":"70","status":"IN_PROGRESS","revision_current":True,
                  "revision_sha256":"a"*64,"dependencies":[row]}
        q=[]
        def read(sql,*args):
            q.append(sql)
            return deepcopy(snapshot)
        rd=SimpleNamespace(sql=read)
        recover=m["recover_dependency_checkpoint"]
        for changes,action in (
            ({}, "ADMIT_EXACT_CHILD"),
            ({"child_status":"IN_PROGRESS","lineage_verified":True},"RECOVER_EXISTING_CHILD"),
            ({"child_status":"COMPLETED","lineage_verified":True},"BIND_TERMINAL"),
            ({"child_status":"COMPLETED","lineage_verified":True,"terminal_verified":True,
               "terminal_proof":{"child_execution_id":"c"}},"CONSUME_TERMINAL")):
            original=deepcopy(row);row.update(changes)
            result=recover(rd,"p","70")
            self.assertEqual(result["dependencies"][0]["action"],action)
            self.assertFalse(result["effect_authority"])
            row.clear();row.update(original)
        for bad in ({"discovery_verified":False},{"child_status":"IN_PROGRESS","lineage_verified":False},
                    {"child_status":"COMPLETED","lineage_verified":True,"terminal_verified":False,
                     "terminal_proof":{"child_execution_id":"foreign"}}):
            original=deepcopy(row);row.update(bad)
            with self.assertRaisesRegex(RuntimeError,"NATIVE_DEPENDENCY_CHECKPOINT_INVALID"):
                recover(rd,"p","70")
            row.clear();row.update(original)
        with self.assertRaisesRegex(RuntimeError,"NATIVE_DEPENDENCY_CHECKPOINT_PARENT_INVALID"):
            recover(rd,"p","80")
        self.assertTrue(all(sql.lstrip().startswith("SELECT") for sql in q))

class NativeFlowControlQualification(unittest.TestCase):
    def policy(self,**override):
        return dict({"max_children":3,"max_depth":2,"max_steps":8,"max_open_dispatches":8,
                     "max_inflight":1,"max_waiting":1,"batch_size":2,"min_start_interval_ms":1,
                     "max_wait_seconds":2,"max_exchanges":12,"max_cognitive_requests":6,
                     "max_request_bytes":1000000,"max_read_retries":2,"backoff_base_ms":1000,
                     "backoff_cap_ms":2000,"circuit_failures":2},**override)

    def test_all_invalid_domains_and_legacy_compatibility(self):
        p=self.policy(max_depth=0,max_waiting=0,max_cognitive_requests=0,backoff_cap_ms=1)
        with self.assertRaises(RuntimeError) as caught:
            m["validate_native_flow_policy"](p)
        self.assertEqual({x["domain"] for x in caught.exception.failures},
                         {"topology","flow","budget","relationships"})
        from unittest.mock import Mock
        self.assertIsNone(m["native_flow_gate"](Mock()))
        self.assertEqual(m["validate_native_flow_policy"](self.policy()),self.policy())

    def test_concurrency_backpressure_and_no_silent_drop(self):
        from threading import Event,Thread
        import time
        g=m["NativeFlowGate"](self.policy())
        entered=Event();release=Event();out=[]
        def first(): entered.set();release.wait(3);return "a"
        t1=Thread(target=lambda:out.append(g.slot({"execution_id":"a"},first,None)))
        t2=Thread(target=lambda:out.append(g.slot({"execution_id":"b"},lambda:"b",None)))
        t1.start()
        try:
            self.assertTrue(entered.wait(1))
            t2.start()
            end=time.monotonic()+1
            while g.snapshot()["waiting_exchanges"]!=1 and time.monotonic()<end: time.sleep(.005)
            with self.assertRaisesRegex(RuntimeError,"NATIVE_FLOW_BACKPRESSURE_QUEUE_FULL") as caught:
                g.slot({"execution_id":"c","dispatch_id":9},lambda:self.fail("must not dispatch"),None)
            self.assertEqual(caught.exception.wait_evidence["binding"]["dispatch_id"],9)
            self.assertFalse(caught.exception.wait_evidence["terminal_response_allowed"])
        finally:
            release.set();t1.join(3)
            if t2.ident is not None:t2.join(3)
        self.assertCountEqual(out,["a","b"])
        self.assertEqual(g.snapshot()["peak_active"],1)
        self.assertEqual(g.snapshot()["peak_waiting"],1)
        self.assertEqual(g.snapshot()["active_exchanges"],0)

    def test_request_limits_and_circuit(self):
        g=m["NativeFlowGate"](self.policy(max_cognitive_requests=1,max_request_bytes=10))
        b={"phase":"EVALUATE","execution_id":"a","dispatch_id":1}
        g.publication(b,"abc",None)
        with self.assertRaisesRegex(RuntimeError,"NATIVE_FLOW_COGNITIVE_BUDGET_EXHAUSTED"):
            g.publication({**b,"dispatch_id":2},"abc",None)
        self.assertIsNone(g.snapshot()["actual_model_tokens"])
        with self.assertRaisesRegex(RuntimeError,"NATIVE_FLOW_REQUEST_BYTES_EXHAUSTED"):
            g.publication({**b,"phase":"CLAIM"},"12345678",None)
        self.assertEqual(g.snapshot()["request_bytes_reserved"],3)
        def fail(): raise RuntimeError("NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:503")
        for _ in range(2):
            with self.assertRaisesRegex(RuntimeError,"503"):g.slot(b,fail,None)
        with self.assertRaisesRegex(RuntimeError,"NATIVE_FLOW_CIRCUIT_OPEN"):
            g.slot(b,lambda:self.fail("open circuit must not call"),None)
        self.assertTrue(g.snapshot()["circuit_open"])

    def test_rate_and_exponential_read_backoff(self):
        import time
        from unittest.mock import patch
        g=m["NativeFlowGate"](self.policy(min_start_interval_ms=20))
        b={"phase":"CLAIM","execution_id":"a"}
        g.publication(b,"a",None);begin=time.monotonic()
        g.publication(b,"b",None)
        self.assertGreaterEqual(time.monotonic()-begin,.015)
        with patch("random.uniform",return_value=.75):
            self.assertEqual(g.read_delays(),(.75,1.5))
        self.assertEqual(m["NativeFlowGate"](self.policy(max_read_retries=0)).read_delays(),())

    def test_tree_bound_and_queue_readback(self):
        from types import SimpleNamespace
        g=m["NativeFlowGate"](self.policy(max_open_dispatches=3))
        seen=[]
        def sql(q,*a,**kw):
            if "jsonb_each" in q:return {"a":"a"*64,"b":"b"*64}
            seen.append(kw);return {"open_dispatches":3}
        receiver=SimpleNamespace(sql=sql,run="1")
        parents=[{"step_id":"start","criteria":["a","b"]},{"step_id":"end","criteria":[]}]
        steps=[{"step_id":"a"},{"step_id":"b"}]
        specs=[{"discovery_step":"start","criterion":k,"choices":[k]} for k in ("a","b")]
        with self.assertRaisesRegex(RuntimeError,"NATIVE_FLOW_QUEUE_ENVELOPE_EXCEEDED"):
            m["dynamic_dependency_envelope"](receiver,"r",specs,steps,parents,flow_policy=g.policy)
        m["dynamic_dependency_envelope"](receiver,"r",specs[:1],steps,parents,flow_policy=g.policy)
        self.assertEqual(g.observed_queue(receiver,"r",{"mandate_sha256":"x"}),{"open_dispatches":3})
        self.assertEqual(json.loads(seen[-1]["mandate"]),{"mandate_sha256":"x"})
        receiver.sql=lambda *a,**k:{"open_dispatches":4}
        with self.assertRaisesRegex(RuntimeError,"NATIVE_FLOW_OPEN_DISPATCH_BOUND"):
            g.observed_queue(receiver,"r",{})
        self.assertEqual(g.snapshot()["peak_open_dispatches"],3)


if __name__=="__main__": unittest.main()
