"""Regression of the actual isolated runner exit predicate, not a native attestation."""
import copy
import runpy
import unittest
from pathlib import Path

m=runpy.run_path(str(Path(__file__).with_name("runner.py")))
check=m["terminal_readback"]
checkpoint=m["failure_checkpoint"]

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

    def test_exact_native_pre_admission_head_failure(self):
        self.assertTrue(self.check(self.source,self.trace()))

    def test_exact_native_pre_admission_historical_lookup_failure(self):
        self.assertTrue(self.check(self.source,self.trace(prior=True)))

    def test_timestamped_terminal_log(self):
        # Actions prefixes every traceback line with a timestamp.
        log="\n".join("2000-01-01T00:00:00.0000000Z "+x for x in self.trace().splitlines())
        self.assertTrue(self.check(self.source,log))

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
        path = "sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/operational.sql"
        steps = [{"step_id": "policy_readback", "purpose": "Read the registry and pin",
                  "criteria": ["Read the same pinned payload"], "source_paths": [path]}]
        before = m["admit_operation"](carrier, "POLICY-PROBE-OLD", "OP_POLICY_PROBE_OLD", steps,
                                      template, {}, scope)["modular_configuration"]
        self.assertEqual(before["snapshot"], source)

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
        # Actual PG17 claim/pin regression for long variable task material.
        # Preserve the table's original limit, complete task and hashes.
        long_eid = "POLICY-PROBE-BOUNDED-PIN"
        long_task = [{
            "step_id": "bounded_pin_probe", "kind": "BUILD_CANDIDATE",
            "purpose": "Acreditar la procedencia de evidencia y preservar el alcance de la tarea. " * 47,
            "criteria": ["Preserve the exact registered task", "Read all source references",
                         "Preserve the complete instruction", "No effect authority"],
            "source_paths": [path]+[
                str((runtime / name).relative_to(root))
                for name in ("schema.sql","lifecycle.sql","recorder.sql","catalog.sql",
                             "runner.py","test_terminal_readback.py")],
            "allowed_paths": ["sandbox/lf_contract_gate_test/fixture_bounded_pin_candidate.json"],
        }]
        m["prepare_steps"](carrier, root, long_task)
        long_template = lambda payload: make(
            "CONTINUE_CANONICAL_NEXT_CONTRACT",
            "Consume el contrato del despacho reclamado y evalúa las fuentes exactas; no afirmes independencia ni autoridad de efecto.",
            "Recibo persistido, cursor canónico leído y siguiente despacho atendido.",
            policy=payload,
            authorized_events=m["native_continuation_events"](payload, parent_required=True),
        )
        offer = m["admit_operation"](carrier, long_eid, "OP_POLICY_PROBE_BOUNDED_PIN",
                                     long_task, long_template, {}, scope)["offer"]
        self.assertEqual(offer["state"], "OPEN")
        proof = sql(r"""BEGIN;
          SELECT public.lf_native_sandbox_claim_v1(:'eid',:'did'::bigint,:'offer',
            'native:policy-probe','github://sandbox/policy-probe/issues/comments/1',240) AS claimed \gset
          SELECT (:'claimed'::jsonb)->>'contract_pin_sha256' AS pin,
                 (:'claimed'::jsonb)->>'dispatch_claim_sha256' AS claim_sha,
                 (:'claimed'::jsonb)#>>'{dispatch_claim,lease_fence}' AS fence \gset
          """+m["NATIVE_CLAIM_CONTRACT_READBACK_SQL"]+r""" AS verified \gset
          SELECT :'fence'::bigint+1 AS fence \gset
          """+m["NATIVE_CLAIM_CONTRACT_READBACK_SQL"]+r""" AS wrong_fence \gset
          SELECT (:'claimed'::jsonb)#>>'{dispatch_claim,lease_fence}' AS fence \gset
          SELECT repeat('0',64) AS pin \gset
          """+m["NATIVE_CLAIM_CONTRACT_READBACK_SQL"]+r""" AS wrong_pin \gset
          SELECT (:'claimed'::jsonb)->>'contract_pin_sha256' AS pin \gset
          UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,
              '{native_continuation_template,instruction}',to_jsonb('drift fixture'::text))
            WHERE operation_code='OP_POLICY_PROBE_BOUNDED_PIN' AND allowed ? 'native_continuation_template';
          """+m["NATIVE_CLAIM_CONTRACT_READBACK_SQL"]+r""" AS wrong_instruction \gset
          SELECT jsonb_build_object(
            'claimed',(:'claimed'::jsonb)->>'state',
            'fence',(:'claimed'::jsonb)#>'{dispatch_claim,lease_fence}',
            'effect_authority',p.pin_payload->'effect_authority',
            'instruction',(:'claimed'::jsonb)#>>'{contract,instruction}',
            'readback',:'verified'::jsonb,
            'wrong_fence',:'wrong_fence'::jsonb,
            'wrong_pin',:'wrong_pin'::jsonb,
            'wrong_instruction',:'wrong_instruction'::jsonb,
            'claimed_contract',(:'claimed'::jsonb)->'contract',
            'instruction_ref_verified',NOT (p.pin_payload->'contract' ? 'instruction')
               AND p.pin_payload#>>'{contract,instruction_sha256}'=
                   private.lf_canonical_sha256_v1((:'claimed'::jsonb)#>'{contract,instruction}'),
            'task',p.pin_payload#>'{contract,task}',
            'criteria',p.pin_payload#>'{contract,criteria}',
            'pin_bytes',octet_length(p.pin_payload::text),
            'legacy_bytes',octet_length((p.pin_payload||jsonb_build_object(
               'contract',(:'claimed'::jsonb)->'contract'))::text),
            'pin_verified',p.pin_sha256=private.lf_canonical_sha256_v1(p.pin_payload)
                AND p.pin_sha256=(:'claimed'::jsonb)->>'contract_pin_sha256')
          FROM private.lf_execution_pins_v1 p WHERE p.execution_id=:'eid'
             AND p.pin_key='native-contract:'||:'did';
          ROLLBACK;""", long_eid, cursor=long_task[0]["step_id"], run_id=carrier.run,
              did=str(offer["offer"]["dispatch_id"]), offer=offer["offer_sha256"])
        self.assertEqual(proof["claimed"], "CLAIMED", proof)
        self.assertGreater(proof["fence"], 0)
        self.assertTrue(proof["pin_verified"])
        self.assertFalse(proof["effect_authority"])
        self.assertEqual(proof["instruction"], long_template(policy)["instruction"])
        self.assertTrue(proof["instruction_ref_verified"])
        self.assertEqual(proof["readback"],{"valid":True,"contract":proof["claimed_contract"]})
        self.assertEqual(proof["wrong_fence"],{})
        self.assertEqual(proof["wrong_pin"],{})
        self.assertEqual(proof["wrong_instruction"],{})
        self.assertEqual(len(long_task[0]["source_paths"]),7)
        self.assertEqual(proof["task"], long_task[0])
        self.assertEqual(proof["criteria"], long_task[0]["criteria"])
        self.assertLessEqual(proof["pin_bytes"], 24000)
        self.assertGreater(proof["legacy_bytes"], 24000)
        print("LF_NATIVE_BOUNDED_PIN_PG17=" + json.dumps({
            "pin_bytes": proof["pin_bytes"], "legacy_bytes": proof["legacy_bytes"],
            "pin_verified": True, "effect_authority": False, "rollback": True,
        }), flush=True)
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

    def verify_external_recovery_pg17(self, carrier, psql, template, root):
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
        carrier.pr_number=uuid.uuid4().int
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
            def plan(self,inc,graph,authority):
                document=self.document()
                if self.repair_enabled: document[self.desc["field"]]=self.desc["expected"]
                else: document["independent_material_change"]=True
                self.candidate=json.dumps(document,sort_keys=True)
                return {"authority_verified":True,"mandate":inc["mandate"],"artifact_sha256":inc["artifact_sha256"],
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
    def call(self,readbacks):
        class Receiver:
            def __init__(self,rows):
                self.rows=iter(rows); self.enqueues=0
            def head_current(self): return True
            def sql(self,q,*args):
                if "lf_harness_dispatch_enqueue_v1" in q:
                    self.enqueues+=1; return {"enqueued":1}
                return next(self.rows)
        r=Receiver(readbacks)
        return m["resolve_consumed_successor"](r,self.eid,self.receipt,self.steps),r.enqueues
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

class D11LearningReceiverIntake(unittest.TestCase):
    """Exercise the incumbent CLI with actual L04 bytes, not a receiver mock."""
    def test_l04_material_to_existing_quality_pack(self):
        import hashlib
        import json
        import subprocess
        import sys
        import tempfile

        root=Path(__file__).resolve().parents[4]
        base="sandbox/lf_contract_gate_test/transversal_assets/learning_engine/"
        paths=[base+"KNOWLEDGE_CONSOLIDATION_CANDIDATE.md",
               base+"consolidation_trial_actual.json"]
        receiver="profiles/quality_pack/validators/run_handoff_intake.py"
        source_contract="skills/learning_engine/contracts/main_contract.md"
        handoff="skills/learning_engine/handoffs/to_quality_pack.handoff.json"
        schema="skills/learning_engine/schemas/output.schema.json"
        head=subprocess.check_output(["git","rev-parse","HEAD"],cwd=root,text=True).strip()

        def source(rel):
            content=subprocess.check_output(["git","show",f"{head}:{rel}"],cwd=root)
            self.assertEqual((root/rel).read_bytes(),content,rel)
            return content

        sources={rel:source(rel) for rel in paths+[receiver,source_contract,handoff,schema]}
        digests={rel:hashlib.sha256(data).hexdigest() for rel,data in sources.items()}
        files={rel:sources[rel].decode("utf-8") for rel in paths}
        cases=json.loads(files[paths[1]])["cases"]
        self.assertEqual(len(cases),7)
        self.assertEqual(len({c["id"] for c in cases}),7)
        self.assertTrue(all(c["official_write"] is False and c["effect_authority"] is False
                            and c["independent_review"]=="NOT_EXECUTED" for c in cases))
        # Content-addressed local identity only: no invented official Card ID.
        artifact_id="sha256:"+hashlib.sha256(json.dumps(
            {p:digests[p] for p in paths},sort_keys=True,separators=(",",":")).encode()).hexdigest()
        refs=[f"git:{head}:{p}:sha256:{digests[p]}" for p in paths]
        target=json.loads(sources[handoff])["to"]
        # Explicit sandbox projection; not an incumbent production output,
        # not a Card, not an operational ACT-0046 or ACT-0045 invocation.
        envelope={
            "upstream_worker":"skills/learning_engine",
            "upstream_output":{
                "deliverable_created":True,"artifact_id":artifact_id,
                "files_created":paths,"evidence_map":refs,
                "candidate_artifact":{"artifact_id":artifact_id,
                    "artifact_type":"SANDBOX_KNOWLEDGE_CONSOLIDATION",
                    "content":{"source_sha256":{p:digests[p] for p in paths},
                               "case_count":len(cases)},"files":files},
                "handoff_target":target,
                "proposed_next_action":"Review delivered bytes; do not recreate or write knowledge.",
            },
            "worker_contract_ref":source_contract,
            "expected_output_format":"SANDBOX_KNOWLEDGE_CONSOLIDATION",
            "acceptance_criteria":["Exact delivered artifact, identity and all components"],
            "blocking_criteria":["Missing evidence, artifact, identity or component"],
            "case_context":"Actual L04 author candidate; isolated deterministic intake only",
            "lf_governance_constraints":["ZERO_COST_ONLY","NO_EFFECT","No official Card or writer",
                                         "No operational ACT-0046 admission or semantic claim"],
            "declared_worker_score":None,"declared_worker_evidence":refs,
        }
        # Existing production envelope does not represent this reference-only path.
        self.assertNotIn("REUSE",json.loads(sources[schema])["properties"]["status"]["enum"])
        self.assertNotIn("learning_candidate_id",envelope["upstream_output"])

        def invoke(label,data,expected,code=None,gate=None):
            before=json.dumps(data,ensure_ascii=False,sort_keys=True).encode()
            with tempfile.TemporaryDirectory() as tmp:
                fixture=Path(tmp)/"intake.json"
                fixture.write_bytes(before)
                proc=subprocess.run([sys.executable,str(root/receiver),str(fixture)],
                    cwd=root,capture_output=True,text=True,encoding="utf-8",timeout=30)
                self.assertEqual(proc.returncode,0,proc.stderr)
                self.assertEqual(fixture.read_bytes(),before)
                actual=json.loads(proc.stdout)
            self.assertEqual(actual["intake_status"],expected)
            self.assertEqual(actual["semantic_quality_review_status"],"NOT_EXECUTED")
            self.assertIsNone(actual["quality_pack_verdict"])
            if code: self.assertIn(code,actual["blocking_codes"])
            if gate: self.assertEqual(actual["next_gate"],gate)
            return {"case":label,"input_sha256":hashlib.sha256(before).hexdigest(),"actual":actual}

        results=[invoke("actual_l04",envelope,"QUALITY_INTAKE_READY",
                        gate="SEMANTIC_QUALITY_REVIEW")]
        for key,label,expected,code in [
            ("candidate_artifact","missing_artifact","RETURN_TO_WORKER_FOR_SELF_REPAIR",
             "CREATED_ARTIFACT_NOT_DELIVERED"),
            ("evidence_map","missing_evidence","RETURN_TO_WORKER_FOR_SELF_REPAIR",
             "UPSTREAM_EVIDENCE_NOT_DELIVERED")]:
            bad=copy.deepcopy(envelope); del bad["upstream_output"][key]
            results.append(invoke(label,bad,expected,code))
        bad=copy.deepcopy(envelope)
        bad["upstream_output"]["candidate_artifact"]["artifact_id"]="mismatched-test-identity"
        results.append(invoke("wrong_identity",bad,"RETURN_TO_WORKER_FOR_SELF_REPAIR",
                              "CREATED_ARTIFACT_ID_MISMATCH"))
        bad=copy.deepcopy(envelope)
        del bad["upstream_output"]["candidate_artifact"]["files"][paths[1]]
        results.append(invoke("missing_component",bad,"RETURN_TO_WORKER_FOR_SELF_REPAIR",
                              "CREATED_ARTIFACT_COMPONENT_NOT_DELIVERED"))
        bad=copy.deepcopy(envelope); del bad["worker_contract_ref"]
        results.append(invoke("missing_context",bad,"RETURN_TO_ORCHESTRATOR",
                              "QUALITY_INTAKE_CONTEXT_INCOMPLETE"))
        known=next(c for c in cases if c["disposition"]=="REUSE")
        self.assertTrue(known["existing_identity"])
        bad=copy.deepcopy(envelope)
        bad["upstream_output"]={"deliverable_created":False,
            "evidence_map":refs,"existing_identity":known["existing_identity"],
            "knowledge":known["knowledge"],"disposition":"REUSE"}
        results.append(invoke("known_reference_no_card",bad,"RETURN_TO_ORCHESTRATOR",
                              "QUALITY_INTAKE_NO_CREATED_DELIVERABLE_CLAIM"))
        # Run preserved receiver regressions via its own CLI as well.
        legacy=subprocess.run([sys.executable,str(root/receiver),"--self-test"],
                              cwd=root,capture_output=True,text=True,encoding="utf-8",timeout=30)
        self.assertEqual(legacy.returncode,0,legacy.stderr)
        legacy_result=json.loads(legacy.stdout)
        self.assertEqual(legacy_result["status"],"PASS")
        print("LF_D11_L05_RECEIVER_INTAKE="+json.dumps({
            "head":head,"receiver":receiver,"source_sha256":digests,
            "artifact_id":artifact_id,"cases":results,
            "legacy_cases":legacy_result["cases"],
            "operational_handoff_claim":False,"independence_attested":False,
            "effect_authority":False,"official_card_created":False,
            "next_gate":"SEMANTIC_QUALITY_REVIEW",
            "known_reference_route":"UNRESOLVED_INCUMBENT_COMPATIBILITY",
        },ensure_ascii=False,sort_keys=True),flush=True)


class D11KnownReferenceReturn(unittest.TestCase):
    def test_existing_reference_projection(self):
        import json
        import hashlib
        import subprocess
        root=Path(__file__).resolve().parents[4]
        base="sandbox/lf_contract_gate_test/transversal_assets/learning_engine/"
        paths=[base+n for n in ("known_reference_return_candidate.json",
                                "consolidation_trial_actual.json","acquisition_interface.schema.json")]
        head=subprocess.check_output(["git","rev-parse","HEAD"],cwd=root,text=True).strip()
        data={}
        digests={}
        for path in paths:
            raw=subprocess.check_output(["git","show",f"{head}:{path}"],cwd=root)
            self.assertEqual(raw,(root/path).read_bytes())
            data[path]=json.loads(raw)
            digests[path]=hashlib.sha256(raw).hexdigest()
        packet,trial,schema=[data[p] for p in paths]
        case=next(c for c in trial["cases"] if c["disposition"]=="REUSE")
        self.assertEqual(set(packet),set(schema["required"]))
        inp,out=packet["input"],packet["result"]
        self.assertEqual(set(inp),set(schema["properties"]["input"]["required"]))
        self.assertEqual(set(out),set(schema["properties"]["result"]["required"]))
        self.assertEqual(inp["signal_family"],"KNOWLEDGE_REQUEST")
        self.assertEqual(out["disposition"],"REUSE")
        self.assertEqual(out["known_knowledge_refs"],[inp["evidence"][0]["reference"]])
        ref=out["known_knowledge_refs"][0]
        self.assertEqual(ref["locator"],case["existing_identity"])
        self.assertIn(ref["revision"],case["evidence_refs"][0]["observation"])
        self.assertEqual(out["assertions"][0]["claim"],case["knowledge"])
        self.assertEqual(out["scope"],case["scope"])
        self.assertEqual(inp["evidence"][0]["currentness"],"UNKNOWN")
        self.assertEqual(out["evidence_ceiling"],"STRUCTURAL_ONLY")
        self.assertFalse(inp["effect_authority"]); self.assertFalse(out["effect_authority"])
        self.assertNotIn("candidate",out)
        self.assertNotIn("learning_candidate_id",out)
        self.assertIn("deferred",out["reason"])
        self.assertIn("Caller evaluates",out["next_action"])
        # These are bounded source/shape invariants, not an operational caller
        # or full JSON Schema validator. The actual parent carrier is separate.
        print("LF_D11_L05_REFERENCE_PROJECTION="+json.dumps({
            "head":head,"source_sha256":digests,"disposition":out["disposition"],
            "reference":ref,"effect_authority":False,"official_card_created":False,
            "operational_application":"DEFERRED","independence_attested":False,
            "validation_scope":"SOURCE_AND_SHAPE_INVARIANTS_ONLY"
        },sort_keys=True),flush=True)


class D11TransversalLearningDiscovery(unittest.TestCase):
    def test_one_interface_multiple_authorized_scopes(self):
        import hashlib
        import json
        import os
        import subprocess
        from unittest.mock import patch
        root=Path(__file__).resolve().parents[4]
        base="sandbox/lf_contract_gate_test/transversal_assets/learning_engine/"
        head=subprocess.check_output(["git","rev-parse","HEAD"],cwd=root,text=True).strip()
        def source(rel):
            raw=subprocess.check_output(["git","show",f"{head}:{rel}"],cwd=root)
            self.assertEqual(raw,(root/rel).read_bytes())
            return raw
        offer=json.loads(source(base+"learning_interface_offer_candidate.json"))
        raw=source(offer["contract_source"])
        schema=json.loads(raw)
        digest=hashlib.sha256(raw).hexdigest()
        self.assertEqual(set(offer["purpose_codes"]),set(schema["properties"]["input"]["properties"]["signal_family"]["enum"]))
        self.assertFalse(offer["effect_authority"])
        self.assertNotIn("consumer_scopes",offer)
        self.assertEqual(offer["status"],"CANDIDATE_NON_EFFECT_NOT_REGISTERED")
        with patch.dict(os.environ,{"LF_PROFILE_EDGE_URL":"https://fixture.invalid"}):
            resolve=runpy.run_path(str(root/"scripts/lf_profile_native_resume.py"))["resolve_readback_interface"]
        signature={"interface_code":offer["interface_code"],"contract_sha256":digest}
        compatibility={"schema_code":offer["schema_code"],"schema_sha256":digest,"payload_member":offer["payload_member"]}
        # Synthetic authority projection: no live registration or caller admission.
        # New scopes are data in the existing manifest, never a code branch.
        def canonical(v):
            return json.dumps(v,ensure_ascii=False,sort_keys=True,separators=(",",":")).encode()
        def sha(v): return hashlib.sha256(canonical(v)).hexdigest()
        def receipt(operation,execution,admitted,purpose="KNOWLEDGE_REQUEST"):
            need={"purpose_code":purpose,"material_type":offer["material_type"],"compatibility":compatibility}
            requirement={"need":need}
            manifest={"capability_code":"FIXTURE_LEARNING","version":"1.0.0",
                      "compatibility":{"provided_interfaces":[{**signature,
                          "consumer_scopes":["OPERATION/"+x for x in admitted]}]}}
            mh=sha(manifest)
            row={"capability_code":manifest["capability_code"],"version":manifest["version"],
                "manifest_sha256":mh,"release_state":"RELEASED","mode":"CURRENT",
                "execution_id":execution,"manifest":manifest,"matched_requirement":signature,
                "readback":{"key":{"type":"CAPABILITY","code":manifest["capability_code"]},
                    "identity":{"state":"PRESENT"},"revision":{"state":"KNOWN","kind":"CAPABILITY_VERSION",
                    "version":manifest["version"],"manifest_sha256":mh},
                    "activation":{"state":"ACTIVE","source":"lf_capability_current"}},
                "material_projection":{"payload":schema,"material_type":offer["material_type"],
                    "compatibility":compatibility,"payload_member":"payload",
                    "material_sha256":sha(schema),"material_jsonb_sha256":sha(schema),
                    "material_digest_basis":"SORTED_COMPACT_UTF8_JSON_V1",
                    "source":{"source_sha256":digest}}}
            readback={"authority_execution_id":execution,"query":{"mode":"CURRENT"},
                      "modular_context":{"interface":requirement}}
            source_envelope={"schema_version":"LF_CAPABILITY_INTERFACE_SOURCE_V1","state":"PRESENT",
                "context":{"execution_id":execution,"mode":"CURRENT","consumer_scope":"OPERATION/"+operation,"need":need},
                "requirements":[signature],"records":[row],"historical_references":[]}
            return readback,{"modular_context":{"discovery":source_envelope}}
        def run(operation,execution,admitted,purpose="KNOWLEDGE_REQUEST",mutate=None):
            q,a=receipt(operation,execution,admitted,purpose)
            if mutate: mutate(q,a["modular_context"]["discovery"])
            actual=resolve(q,a)
            self.assertFalse(actual["effect_authority"])
            return actual
        scopes=["FIXTURE_PROFILE_OPERATION","FIXTURE_SKILL_OPERATION","FIXTURE_PROCESS_OPERATION"]
        results=[]
        for i,operation in enumerate(scopes):
            for purpose in offer["purpose_codes"]:
                actual=run(operation,"fixture-exec-"+str(i),scopes,purpose)
                self.assertEqual(actual["state"],"CLEAR")
                self.assertEqual(actual["material"][0]["payload"],schema)
                self.assertEqual(actual["candidates"][0]["contract_sha256"],digest)
                results.append({"scope":operation,"purpose":purpose,"state":actual["state"]})
        added="FIXTURE_FUTURE_OPERATION"
        self.assertNotEqual(run(added,"future",scopes)["state"],"CLEAR")
        future=run(added,"future",scopes+[added])
        self.assertEqual(future["state"],"CLEAR")
        self.assertEqual(future["material"][0]["payload"],schema)
        negatives=[
            ("wrong_execution",lambda q,s:s["context"].update(execution_id="unrelated")),
            ("wildcard",lambda q,s:s["records"][0]["manifest"]["compatibility"]["provided_interfaces"][0].update(consumer_scopes=["*"])),
            ("missing_activation",lambda q,s:s["records"][0]["readback"]["activation"].update(state="UNDETERMINED")),
            ("candidate_not_released",lambda q,s:s["records"][0].update(release_state="CANDIDATE")),
            ("wrong_material_digest",lambda q,s:s["records"][0]["material_projection"].update(material_sha256="0"*64)),
            ("unrelated_need",lambda q,s:s["context"].update(need={**s["context"]["need"],"purpose_code":"OTHER_NEED"})),
        ]
        for label,mutate in negatives:
            actual=run(scopes[0],"fixture-exec",scopes,mutate=mutate)
            self.assertNotEqual(actual["state"],"CLEAR",label)
            self.assertFalse(actual["candidates"],label)
        # This is execution of the real selector against synthetic readback,
        # not an authenticated live registry receipt or Learning Engine inference.
        print("LF_D11_L05_TRANSVERSAL_DISCOVERY="+json.dumps({
            "head":head,"contract_sha256":digest,"same_interface":True,
            "positive_cases":results,"new_scope_without_code_change":True,
            "negative_cases":[label for label,_ in negatives]+["unadmitted_future_scope"],
            "source":"SYNTHETIC_AUTHORITY_PROJECTION",
            "registry_registered":False,"actual_operational_invocation":False,
            "effect_authority":False,"independence_attested":False
        },sort_keys=True),flush=True)


class D11TransversalAdmissionPG17(unittest.TestCase):
    """Actual isolated admission + existing SQL discovery; no live authority."""
    def test_admitted_distinct_operations_discover_same_learning_interface(self):
        import hashlib
        import json
        import os
        import re
        import subprocess
        import sys
        import time
        import uuid
        from unittest.mock import patch

        if not (os.environ.get("GITHUB_ACTIONS")=="true"
                and os.environ.get("PGDATABASE")=="lf_harness_lifecycle_sandbox"
                and os.environ.get("PGHOST")=="127.0.0.1"):
            self.skipTest("isolated PG17 workflow only")
        root=Path(__file__).resolve().parents[4]
        runtime=Path(__file__).resolve().parent.relative_to(root)
        assets="sandbox/lf_contract_gate_test/transversal_assets/"
        base=assets+"learning_engine/"
        head=subprocess.check_output(["git","rev-parse","HEAD"],cwd=root,text=True).strip()
        def git(path):
            raw=subprocess.check_output(["git","show",f"{head}:{path}"],cwd=root)
            self.assertEqual(raw,(root/path).read_bytes(),path)
            return raw
        def migration(suffix):
            paths=sorted((root/"supabase/migrations").glob("*_"+suffix+".sql"))
            self.assertEqual(len(paths),1,suffix)
            return git(str(paths[0].relative_to(root))).decode()
        def canonical(v):
            return json.dumps(v,sort_keys=True,ensure_ascii=False,separators=(",",":"))
        def digest(raw):
            return hashlib.sha256(raw).hexdigest()

        name="lf-learning-admission-"+uuid.uuid4().hex
        subprocess.run(["docker","run","-d","--rm","--network","none","--pull","never",
            "--name",name,"-e","POSTGRES_PASSWORD=fixture-only",
            "-v",str(root)+":/work:ro","-w","/work","postgres:17"],
            check=True,capture_output=True,text=True,timeout=30)
        self.addCleanup(lambda:subprocess.run(["docker","rm","-f",name],capture_output=True,timeout=30))
        command=["docker","exec","-i","-e","PGPASSWORD=fixture-only",name,
                 "psql","-h","127.0.0.1","-U","postgres","-d","postgres","-X","-Atq","-v","ON_ERROR_STOP=1"]
        for _ in range(60):
            ready=subprocess.run(command+["-c","SELECT 1"],capture_output=True,text=True,timeout=10)
            if ready.returncode==0 and ready.stdout.strip()=="1": break
            time.sleep(1)
        else: self.fail("isolated PG17 not ready")
        for part in ("schema","lifecycle","recorder","catalog","operational"):
            result=subprocess.run(command+["-f",str(runtime/(part+".sql"))],
                                  capture_output=True,text=True,timeout=45)
            self.assertEqual(result.returncode,0,result.stderr[-5000:])
        class Receiver:
            repo=os.environ["GITHUB_REPOSITORY"]
            run=os.environ["GITHUB_RUN_ID"]
            event_sha=os.environ["GITHUB_SHA"]
            def sql(self,sql_text,eid,cursor,**extra):
                values={"eid":eid,"cursor":cursor,"head":self.head,
                        "event_sha":self.event_sha,"repo":self.repo,**extra}
                args=command.copy()
                for key,value in values.items(): args.extend(("-v",key+"="+str(value)))
                result=subprocess.run(args,input=sql_text,capture_output=True,text=True,timeout=45)
                if result.returncode: raise AssertionError(result.stderr[-5000:])
                return json.loads(result.stdout) if result.stdout.strip() else None
        receiver=Receiver()
        receiver.head=head
        # Reuse the existing PG17 registry projection and qualification fixture.
        # No production registry, OIDC credential or qualification is created.
        fixture=git("supabase/tests/lf_capability_interface_need_pg17.mjs").decode()
        definitions=re.findall(r"CREATE TABLE public\.lf_capability_(?:registry|version_registry|current|binding)\([\s\S]*?\);",fixture)
        self.assertEqual(len(definitions),4)
        definitions+=re.findall(r"CREATE TABLE public\.fixture_qualification\([\s\S]*?\);",fixture)
        for fn in ("private.lf_component_digest_v1","public.lf_qualification_current_v1",
                   "private.lf_component_readback_projection_v1"):
            match=re.search(r"CREATE FUNCTION "+re.escape(fn)+r"\([\s\S]*?\$\$;",fixture)
            self.assertIsNotNone(match,fn)
            definitions.append(match.group())
        self.assertEqual(len(definitions),8)
        receiver.sql("\n".join(definitions),"","")
        source=migration("lf_capability_interface_need_v1")
        compact_source=migration("lf_capability_interface_need_compact_v1")
        need=re.search(r"CREATE FUNCTION private\.lf_capability_interface_need_valid_v1\([\s\S]*?\$function\$;",source).group()
        discover=re.search(r"CREATE OR REPLACE FUNCTION private\.lf_capability_interface_discovery_v1\([\s\S]*?\$function\$;",source).group()
        old=re.search(r"\$old\$([\s\S]*?)\$old\$",compact_source).group(1)
        new=re.search(r"\$new\$([\s\S]*?)\$new\$",compact_source).group(1)
        self.assertEqual(discover.count(old),1)
        receiver.sql(need+"\n"+discover.replace(old,new),"","")
        observed=receiver.sql("""SELECT to_jsonb(md5(prosrc)) FROM pg_proc
            WHERE oid='private.lf_capability_interface_discovery_v1(jsonb)'::regprocedure;""","","")
        expected=re.findall(r"IS DISTINCT FROM '([0-9a-f]{32})'",compact_source)[-1]
        self.assertEqual(observed,expected)
        # Actual Creator qualifier, without its privileged grants. It must not
        # be repurposed as authority for a different operation.
        creator=migration("lf_harness_lifecycle_generic_readback_v1")
        creator_guard=re.search(r"CREATE FUNCTION private\.lf_lifecycle_creator_generic_qualified_v1\([\s\S]*?\$fn\$;",creator).group()
        receiver.sql(creator_guard,"","")
        consumer_dir=root/(assets+"sandbox_construction")
        selector_dir=root/(assets+"capability_selector")
        sys.path[:0]=[str(consumer_dir),str(selector_dir)]
        try: consumer=runpy.run_path(str(consumer_dir/"native_evaluation_consumer.py"))
        finally: del sys.path[:2]
        def template(policy):
            return consumer["_continuation"]("CONTINUE_CANONICAL_NEXT_CONTRACT",
                "Consume the pinned sandbox knowledge request; preserve caller decision and no-effect scope.",
                "Read the exact candidate and record the observed evidence.",
                policy=policy,authorized_events=m["native_continuation_events"](policy,parent_required=False))
        offer=json.loads(git(base+"learning_interface_offer_candidate.json"))
        schema_raw=git(offer["contract_source"])
        schema=json.loads(schema_raw)
        packet_path=base+"known_reference_return_candidate.json"
        packet_raw=git(packet_path)
        packet=json.loads(packet_raw)
        schema_hash=digest(schema_raw)
        signature={"interface_code":offer["interface_code"],"contract_sha256":schema_hash}
        compat={"schema_code":offer["schema_code"],"schema_sha256":schema_hash,"payload_member":"payload"}
        purpose=packet["input"]["signal_family"]
        need_query={"need":{"purpose_code":purpose,"material_type":offer["material_type"],"compatibility":compat}}
        scope="PUBLIC_SOURCE_SANDBOX_NON_EFFECT"

        def new_request(label):
            nonce=uuid.uuid4().hex
            return {"label":label,"eid":"fixture-"+nonce,"op":"OP_FIXTURE_"+nonce.upper()}
        def admit(item):
            steps=[{"step_id":"request_learning","kind":"EVALUATE",
                "purpose":"Request advisory knowledge using the same material contract.",
                "criteria":["Preserve the reference and scope"],
                "source_paths":[offer["contract_source"],packet_path]}]
            m["prepare_steps"](receiver,root,steps)
            init=m["admit_operation"](receiver,item["eid"],item["op"],steps,template,{},scope)
            self.assertEqual(init["admission"]["outcome"],"ADMITTED")
            self.assertEqual(init["offer"]["state"],"OPEN")
            self.assertEqual(len(init["admission"]["pins"]),4)
            rb=receiver.sql("""SELECT jsonb_build_object('operation',e.operation_code,
              'continuation',public.lf_execution_continuation_decide_v1(e.execution_id)->>'decision',
              'revision',(private.lf_execution_pin_current_v1(e.execution_id,'OPERATION_REVISION')).pin_sha256,
              'creator_qualified',private.lf_lifecycle_creator_generic_qualified_v1(e.execution_id,
                (private.lf_execution_pin_current_v1(e.execution_id,'OPERATION_REVISION')).pin_sha256,'{}'::jsonb))
              FROM public.lf_operation_execution e WHERE e.execution_id=:'eid';""",item["eid"],"")
            self.assertEqual(rb["operation"],item["op"])
            self.assertEqual(rb["continuation"],"SAME_EXECUTION")
            self.assertFalse(rb["creator_qualified"])
            item.update(revision=rb["revision"],admission=init["admission"]["outcome"],offer=init["offer"])
            return item

        # These are separately admitted operations, not copies of caller text
        # inside a fabricated discovery envelope. The label is test metadata.
        callers=[admit(new_request(label)) for label in ("profile","skill","process")]
        future=new_request("future")
        capability="FIXTURE_LEARNING_"+uuid.uuid4().hex.upper()
        blob=subprocess.check_output(["git","rev-parse",head+":"+offer["contract_source"]],cwd=root,text=True).strip()
        material={**signature,"schema_version":"LF_CAPABILITY_INTERFACE_MATERIAL_V1",
                  "payload":schema,"payload_member":"payload","material_sha256":digest(canonical(schema).encode()),
                  "material_digest_basis":"SORTED_COMPACT_UTF8_JSON_V1",
                  "source":{"ref":f"github://{receiver.repo}@{head}/{offer['contract_source']}",
                            "git_blob_sha":blob,"source_sha256":schema_hash}}
        material["material_jsonb_sha256"]=receiver.sql("SELECT to_jsonb(private.lf_component_digest_v1(:'data'::jsonb));","","",data=canonical(schema))
        metadata={**signature,"purpose_codes":offer["purpose_codes"],"material_type":offer["material_type"],
                  "compatibility":compat,"material_key":offer["material_key"]}

        def seed(version,admitted,previous=None):
            # Derive scopes from the admitted execution ledger and pins.
            ids=[x["eid"] for x in admitted]
            scopes=receiver.sql("""SELECT coalesce(jsonb_agg('OPERATION/'||e.operation_code ORDER BY e.operation_code),'[]'::jsonb)
              FROM public.lf_operation_execution e
              WHERE e.execution_id IN (SELECT jsonb_array_elements_text(:'ids'::jsonb))
                AND e.status='IN_PROGRESS'
                AND public.lf_execution_continuation_decide_v1(e.execution_id)->>'decision'='SAME_EXECUTION'
                AND (private.lf_execution_pin_current_v1(e.execution_id,'OPERATION_REVISION')).seq IS NOT NULL;""","","",ids=canonical(ids))
            self.assertEqual(len(scopes),len(admitted))
            manifest={"capability_code":capability,"version":version,
                "compatibility":{"provided_interfaces":[{**signature,"consumer_scopes":scopes}],
                    "interface_discovery":[metadata]},
                "contract":{offer["material_key"]:material}}
            mh=receiver.sql("SELECT to_jsonb(private.lf_component_digest_v1(:'data'::jsonb));","","",data=canonical(manifest))
            receiver.sql("""INSERT INTO public.lf_capability_registry VALUES (:'cap','ACTIVE') ON CONFLICT DO NOTHING;""","","",cap=capability) if previous is None else None
            receiver.sql("""INSERT INTO public.lf_capability_version_registry VALUES
              (:'cap',:'ver',1,:'minor'::integer,0,'RELEASED',nullif(:'prior',''),:'manifest'::jsonb,:'hash','fixture','fixture','fixture','fixture');
              INSERT INTO public.fixture_qualification VALUES (:'hash');
              ""","","",cap=capability,ver=version,minor=version.split(".")[1],prior=previous or "",manifest=canonical(manifest),hash=mh)
            if previous is None:
                receiver.sql("INSERT INTO public.lf_capability_current VALUES (:'cap',:'ver',:'hash');","","",cap=capability,ver=version,hash=mh)
            else:
                receiver.sql("UPDATE public.lf_capability_current SET version=:'ver',manifest_sha256=:'hash' WHERE capability_code=:'cap';","","",cap=capability,ver=version,hash=mh)
            return mh

        with patch.dict(os.environ,{"LF_PROFILE_EDGE_URL":"https://fixture.invalid"}):
            resolve=runpy.run_path(str(root/"scripts/lf_profile_native_resume.py"))["resolve_readback_interface"]
        def discover_for(item,mode="CURRENT"):
            query={**need_query,"schema_version":"LF_CAPABILITY_INTERFACE_QUERY_V1","mode":mode,"execution_id":item["eid"]}
            source=receiver.sql("SELECT private.lf_capability_interface_discovery_v1(:'query'::jsonb);",item["eid"],"",query=canonical(query))
            # Invoke the existing selector on the actual SQL readback, not a
            # fabricated source envelope. This is private sandbox SQL only.
            result=resolve({"authority_execution_id":item["eid"],"query":{"mode":mode},
                            "modular_context":{"interface":need_query}},{"modular_context":{"discovery":source}})
            self.assertFalse(result["effect_authority"])
            return source,result
        # No published/qualified fixture yet -> no discovery.
        self.assertEqual(discover_for(callers[0])[0]["code"],"INTERFACE_EVIDENCE_MISSING")
        first=seed("1.0.0",callers)
        results=[]
        for item in callers:
            actual,selection=discover_for(item)
            self.assertEqual(actual["state"],"PRESENT")
            self.assertEqual(actual["context"]["consumer_scope"],"OPERATION/"+item["op"])
            self.assertEqual(selection["state"],"CLEAR")
            self.assertEqual(selection["material"][0]["payload"],schema)
            self.assertEqual(selection["candidates"][0]["contract_sha256"],schema_hash)
            self.assertEqual(selection["candidates"][0]["manifest_sha256"],first)
            results.append({"label":item["label"],"execution":item["eid"],
                "operation":item["op"],"admission":item["admission"],"revision":item["revision"],
                "discovery":actual["state"],"selected":selection["state"]})
        self.assertEqual(discover_for(future)[0]["code"],"DISCOVERY_CONTEXT_UNATTESTED")
        admit(future)
        self.assertEqual(discover_for(future)[0]["code"],"INTERFACE_EVIDENCE_MISSING")
        # Only a new immutable metadata revision, no new consumer code.
        second=seed("1.1.0",callers+[future],"1.0.0")
        self.assertNotEqual(first,second)
        actual,selection=discover_for(future)
        self.assertEqual(selection["state"],"CLEAR")
        self.assertEqual(selection["material"][0]["payload"],schema)
        receiver.sql("DELETE FROM public.fixture_qualification WHERE revision=:'hash';","","",hash=second)
        self.assertEqual(discover_for(future)[0]["code"],"DISCOVERY_READBACK_UNATTESTED")
        receiver.sql("INSERT INTO public.fixture_qualification VALUES (:'hash');","","",hash=second)
        self.assertEqual(discover_for(future)[1]["state"],"CLEAR")
        self.assertEqual(discover_for({"eid":"unrelated-"+uuid.uuid4().hex})[0]["code"],"DISCOVERY_CONTEXT_UNATTESTED")
        # Existing dispatch is tied to the exact execution, not another
        # authorized caller. Do not manufacture native owner verification.
        claim=callers[0]["offer"]
        other=callers[1]
        with self.assertRaisesRegex(AssertionError,"NATIVE_EXACT_OPEN_CLAIM_REQUIRED"):
            receiver.sql("""SELECT public.lf_native_sandbox_claim_v1(:'eid',:'dispatch'::bigint,
                :'offer','fixture-owner','github://fixture/repo/issues/comments/1',60);""",other["eid"],"",
                dispatch=claim["offer"]["dispatch_id"],offer=claim["offer_sha256"])
        # No fake EVALUATE or settled receipt for these fixture callers.
        self.assertFalse(packet["result"]["effect_authority"])
        self.assertEqual(packet["result"]["disposition"],"REUSE")
        self.assertNotIn("candidate",packet["result"])
        print("LF_D11_L05_ADMITTED_DISCOVERY="+canonical({
            "head":head,"actual_postgres":"17","selector_body_md5":observed,
            "schema_sha256":schema_hash,"knowledge_packet_sha256":digest(packet_raw),
            "admitted_callers":results,"future_admitted":future["admission"],
            "future_scope_without_code_change":True,"negative_checks":6,
            "creator_guard_rejected_all":True,"cross_execution_claim_rejected":True,
            "fixture_capability_qualification":True,"live_oidc":False,
            "actual_learning_inference":False,"effect_authority":False,
            "database_disposition":"DISPOSABLE_CONTAINER_REMOVED_BY_CLEANUP"
        }),flush=True)


if __name__=="__main__": unittest.main()
