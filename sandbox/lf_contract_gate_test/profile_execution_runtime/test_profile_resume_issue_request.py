import json
import os
from pathlib import Path
import runpy
import tempfile
import unittest
from unittest.mock import patch

SCRIPT = Path(__file__).resolve().parents[3] / "scripts" / "lf_profile_native_resume.py"
SCHEMA = "LF_PROFILE_NATIVE_RESUME_REQUEST_V1"
LABEL = "lf-profile-resume-governed"
valid_gate2 = runpy.run_path(str(Path(__file__).with_name("test_lf_profile_begin_payload.py")))["valid"]


class NativeProfileIssueRequestTest(unittest.TestCase):
    def test_selected_native_skills_before_output(self):
        root = Path(self.tmp.name)
        target = root / "profiles/example/SKILL.md"
        target.parent.mkdir(parents=True)
        target.write_text("synthetic")
        run = "EXEC-PROFILE-GATE2-EXAMPLE"
        request = dict(kind="SKILL_SELECTION_CONTINUATION", execution_id=run,
                       skill_selection_decision={"selected_skill_codes":["EXAMPLE_REVIEW"]})
        source = dict(outcome="SOURCE_BINDING_REQUIRED", execution_id=run, profile_code="P",
                      target_repo=self.env["GITHUB_REPOSITORY"], source_revision_required="a"*40,
                      target_path="profiles/example/SKILL.md", operation_plan=dict(
                          status="READY", operation_code="EJECUCION_PERFIL_LF",
                          profile_code="P", steps=list(range(11)), skills=[]))
        runner = self.get_request.__globals__["main"]
        for codes in (["EXAMPLE_REVIEW"], ["EXAMPLE_REVIEW", "OTHER_REVIEW"], []):
            findings = [dict(finding_code="SKILL_NATIVE_SPEC_REQUIRED", skill_code=c,
                             native_spec_contract="PRIVATE-MARKER") for c in codes]
            findings.append(dict(finding_code="SKILL_SELECTION_LATE", skill_code="DONE"))
            def edge(url, body, headers):
                if body["action"] == "profile_native_source_bind_v1":
                    return 200, source
                return 200, dict(phase="NATIVE_MODEL_INPUT_READY", execution_id=run,
                                 result=dict(late_skill_findings=findings))
            with self.subTest(codes=codes), patch.dict(os.environ, self.env, GITHUB_SHA="a"*40), \
                    patch.dict(runner.__globals__, {"oidc":lambda:"fixture", "call_json":edge}), \
                    patch.object(Path, "cwd", return_value=root), patch("builtins.print") as log:
                self.assertEqual(runner(request), 1)
                raw = (root / "profile-native-continuation.json").read_text()
                self.assertNotIn("PRIVATE-MARKER", raw + str(log.call_args_list))
                receipt = json.loads(raw)
                if codes:
                    self.assertEqual(receipt["required_skill_codes"], codes)
                    self.assertEqual(receipt["request_schema_version"], "LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1")
                    self.assertNotIn("owning_chat_continuation", receipt)
                else:
                    self.assertEqual(receipt["required_input"], "NATIVE_PROFILE_RAW_OUTPUT")
                    self.assertNotIn("required_skill_codes", receipt)

    def test_owner_decision_checkpoint_preserves_subject_without_logging_question(self):
        with patch.dict(os.environ, self.env, clear=True):
            record = runpy.run_path(str(SCRIPT), run_name="owner_wait")["record_incomplete_continuation"]
        wait = dict(step_id="input_validate", skill_code="S", owner_question="¿Qué tope aplica?",
                    until="2026-12-22T00:00:00Z", decision="ESPERAR",
                    next_action="ASK_OWNER_AND_RECONSULT_SAME_SUBJECT", private_payload="discard")
        with patch.object(Path, "cwd", return_value=Path(self.tmp.name)), patch("builtins.print") as log:
            self.assertEqual(1, record("run", "P", "HUMAN_DECISION_REQUIRED", "skill_selection",
                                       "OWNER_BUSINESS_DECISION", owner_wait=wait))
            receipt = json.loads((Path(self.tmp.name) / "profile-native-continuation.json").read_text())
            self.assertEqual(("run", "input_validate", wait["until"], wait["owner_question"]),
                             tuple(receipt[k] for k in ("execution_id", "step_id", "until", "owner_question")))
            self.assertFalse(receipt["last_run_completed"])
            self.assertNotIn("private_payload", receipt)
            self.assertNotIn(wait["owner_question"], str(log.call_args))

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.event_path = Path(self.tmp.name) / "event.json"
        self.event = {
            "action": "labeled",
            "label": {"name": LABEL},
            "issue": {
                "state": "open",
                "repository_url": "https://api.github.com/repos/test-owner/test-repo",
                "body": json.dumps({"schema_version": SCHEMA, "execution_id": "EXEC-PROFILE-GATE2-EXAMPLE"}),
            },
        }
        self.env = {
            "LF_PROFILE_EDGE_URL": "https://example.supabase.co/functions/v1/example",
            "LF_PROFILE_RESUME_REQUEST_MODE": "ISSUE",
            "GITHUB_EVENT_NAME": "issues",
            "GITHUB_REPOSITORY": "test-owner/test-repo",
            "GITHUB_EVENT_PATH": str(self.event_path),
            "PROFILE_EXECUTION_ID": "",
        }
        with patch.dict(os.environ, self.env, clear=True):
            mod = runpy.run_path(str(SCRIPT), run_name="native_resume_test")
            self.get_request = mod["governed_request"]
            self.validator_continuation = mod["is_direct_validator_continuation"]
            self.blocked_ig_receipt = mod["record_blocked_ig_receipt"]
            self.unwrap_profile_native_evidence = mod["unwrap_profile_native_evidence"]
            self.attach_bound_evidence_manifest = mod["attach_bound_evidence_manifest"]

    def check(self):
        self.event_path.write_text(json.dumps(self.event), encoding="utf-8")
        with patch.dict(os.environ, self.env, clear=True):
            return self.get_request()

    def test_private_reference_only_resume_contract(self):
        ref={"repository":"test-owner/private-store","repository_id":42,"commit":"a"*40,
             "sha256":"b"*64,"kind":"profile_output"}
        body={"schema_version":SCHEMA,"execution_id":"EXEC-PROFILE-GATE2-EXAMPLE",
              "private_material_ref":ref}
        self.event["issue"]["body"]=json.dumps(body)
        self.assertEqual(self.check(),{"kind":"PRIVATE_NATIVE_REFERENCE",
                                      "execution_id":body["execution_id"],"ref":ref})
        for bad in ({**body,"profile_output":{"secret":"not permitted"}},
                    {**body,"private_material_ref":{**ref,"path":"arbitrary"}},
                    {**body,"private_material_ref":{**ref,"commit":"main"}},
                    {**body,"private_material_ref":{**ref,"repository_id":True}},
                    {**body,"private_material_ref":{**ref,"kind":"arbitrary"}},
                    {**body,"execution_id":"../foreign"}):
            with self.subTest(bad=list(bad)):
                self.event["issue"]["body"]=json.dumps(bad)
                with self.assertRaisesRegex(ValueError,"PRIVATE_REFERENCE_INVALID"):
                    self.check()

    def test_temporary_private_source_selection_is_exact_same_owner(self):
        ref={"repository":"test-owner/private-store","repository_id":42,"commit":"a"*40,
             "sha256":"b"*64,"kind":"profile_output"}
        fn=self.get_request.__globals__["private_source_repository"]
        self.assertEqual(fn(("normal",), "test-owner/test-repo"), "")
        req={"kind":"PRIVATE_NATIVE_REFERENCE","ref":ref}
        self.assertEqual(fn(req,"test-owner/test-repo"),"private-store")
        for repository in ("other/private-store","test-owner/test-repo"):
            with self.assertRaisesRegex(ValueError,"PRIVATE_NATIVE_OWNER_MISMATCH"):
                fn({**req,"ref":{**ref,"repository":repository}},"test-owner/test-repo")

    def test_private_reference_rejected_read_keeps_only_bounded_receipt(self):
        ref={"repository":"test-owner/private-store","repository_id":42,"commit":"a"*40,
             "sha256":"b"*64,"kind":"profile_output"}
        g=self.get_request.__globals__
        with patch.dict(g,{"oidc":lambda:"test","call_json":lambda *a:(409,{
            "code":"PRIVATE_NATIVE_REFERENCE_READBACK_UNAVAILABLE","material":{"secret":"PRIVATE-MARKER"}})}), \
            patch.object(Path,"cwd",return_value=Path(self.tmp.name)), patch("builtins.print") as log:
            rc=g["run_private_native_reference"]({"execution_id":"EXEC-PROFILE-GATE2-EXAMPLE","ref":ref})
            self.assertEqual(rc,1)
            receipt=(Path(self.tmp.name)/"profile-native-continuation.json").read_text()
            self.assertNotIn("PRIVATE-MARKER",receipt+str(log.call_args))
            self.assertEqual(json.loads(receipt)["code"],"PRIVATE_NATIVE_REFERENCE_READBACK_UNAVAILABLE")
            self.assertFalse((Path(self.tmp.name)/"profile-native-output.json").exists())

    def test_private_reference_replay_does_not_publish_raw_or_validator(self):
        import subprocess
        root=Path(self.tmp.name)/"repo"
        root.mkdir()
        subprocess.run(["git","init","-q",str(root)],check=True)
        (root/"source.txt").write_text("synthetic")
        subprocess.run(["git","-C",str(root),"-c","user.email=test@example.invalid","-c","user.name=Test",
                        "add","source.txt"],check=True)
        subprocess.run(["git","-C",str(root),"-c","user.email=test@example.invalid","-c","user.name=Test",
                        "commit","-qm","fixture"],check=True)
        sha=subprocess.check_output(["git","-C",str(root),"rev-parse","HEAD"],text=True).strip()
        ref={"repository":"test-owner/private-store","repository_id":42,"commit":"a"*40,
             "sha256":"b"*64,"kind":"profile_output"}
        eid="EXEC-PROFILE-GATE2-EXAMPLE"
        g=self.get_request.__globals__
        evidence=g["private_native_evidence_ref"](eid,ref)
        def replay(request):
            self.assertEqual(g["_PRIVATE_NATIVE_REF"].get(),ref)
            self.assertEqual(request[2],{"secret":"PRIVATE-FIXTURE"})
            self.assertFalse(Path.cwd().is_relative_to(root))
            (Path.cwd()/"profile-native-output.json").write_text("PRIVATE-FIXTURE")
            (Path.cwd()/"profile-native-validation.json").write_text("PRIVATE-FIXTURE")
            print("PRIVATE-FIXTURE")
            return 0
        reply={"outcome":"PRIVATE_NATIVE_MATERIAL_READY","execution_id":eid,"ref":ref,
               "material":{"secret":"PRIVATE-FIXTURE"},"evidence_ref":evidence,"effect_authority":False}
        old=Path.cwd()
        try:
            os.chdir(root)
            with patch.dict(g,{"oidc":lambda:"fixture","call_json":lambda *a:(200,reply),"main":replay}), \
                patch.dict(os.environ,{"GITHUB_SHA":sha,"RUNNER_TEMP":self.tmp.name}):
                self.assertEqual(g["run_private_native_reference"]({"execution_id":eid,"ref":ref}),0)
            self.assertFalse((root/"profile-native-output.json").exists())
            self.assertFalse((root/"profile-native-validation.json").exists())
            receipt=(root/"profile-native-continuation.json").read_text()
            self.assertNotIn("PRIVATE-FIXTURE",receipt)
            self.assertEqual(json.loads(receipt)["code"],"PRIVATE_NATIVE_REPLAY_COMPLETED")
            self.assertNotIn("replay_diagnostic",json.loads(receipt))
            for reason, expected in (("PROFILE_NATIVE_SEMANTIC_RECORD_REJECTED", "PROFILE_NATIVE_SEMANTIC_RECORD_REJECTED"),
                                     ("PRIVATE-FIXTURE", "PRIVATE_NATIVE_UNCLASSIFIED_FAILURE")):
                def blocked_replay(request):
                    replay(request)
                    g["private_native_replay_diagnostic"]("SEMANTIC_OR_REPORT_RECORD",409,
                        {"code":reason,"details":{"private":"PRIVATE-FIXTURE"}})
                    return 1
                with patch.dict(g,{"oidc":lambda:"fixture","call_json":lambda *a:(200,reply),"main":blocked_replay}), \
                    patch.dict(os.environ,{"GITHUB_SHA":sha,"RUNNER_TEMP":self.tmp.name}):
                    self.assertEqual(g["run_private_native_reference"]({"execution_id":eid,"ref":ref}),1)
                receipt=(root/"profile-native-continuation.json").read_text()
                self.assertNotIn("PRIVATE-FIXTURE",receipt)
                self.assertEqual(json.loads(receipt)["replay_diagnostic"],
                    {"stage":"SEMANTIC_OR_REPORT_RECORD","http_status":409,"code":expected})
                self.assertIsNone(g["_PRIVATE_NATIVE_DIAGNOSTIC"].get())
                self.assertFalse((root/"profile-native-output.json").exists())
            # Real pack error before step 50, plus untrusted text and a nonnumeric suffix.
            profile = SCRIPT.parents[1] / "profiles/process_architect"
            validate = runpy.run_path(str(profile / "validators/validate_pack.py"))["validate"]
            candidate = json.loads((profile / "examples/good_output.json").read_text())
            candidate["evidence_map"][0]["source_ref"] = "fixtures/happy_path/input.json#/facts/ABSENT"
            errors = validate(candidate)
            self.assertIn("EVIDENCE_SOURCE_UNRESOLVED:0", errors)

            def rejected_output(request):
                g["private_native_replay_diagnostic"]("OUTPUT_VALIDATE", None, {
                    "code":"PROFILE_BOUND_VALIDATOR_NOT_PASS",
                    "validator_errors":errors + ["PRIVATE-MARKER", "UNKNOWN_PRIVATE_TOKEN:0",
                                                 "EVIDENCE_SOURCE_UNRESOLVED:PRIVATE-MARKER"],
                }, validator_ref="profiles/process_architect/validators/runtime_output.py")
                return 1

            with patch.dict(g, {"oidc":lambda:"fixture", "call_json":lambda *a:(200,reply),
                                "main":rejected_output}), patch.dict(os.environ, {"GITHUB_SHA":sha,"RUNNER_TEMP":self.tmp.name}):
                self.assertEqual(g["run_private_native_reference"]({"execution_id":eid,"ref":ref}),1)
            raw = (root/"profile-native-continuation.json").read_text()
            self.assertNotIn("PRIVATE-MARKER", raw)
            self.assertNotIn("UNKNOWN_PRIVATE_TOKEN", raw)
            result = json.loads(raw)
            self.assertEqual((result["code"], result["failed_step"]), ("PRIVATE_NATIVE_REJECTED", 50))
            self.assertIn("EVIDENCE_SOURCE_UNRESOLVED:0", result["replay_diagnostic"]["blocking_codes"])
            self.assertIn("PRIVATE_NATIVE_UNCLASSIFIED_FAILURE", result["replay_diagnostic"]["blocking_codes"])
            # Row ids and paths follow most codes, and some packs keep codes in sibling validators.
            for ref_path, error, public in (
                ("security_architect_lf/validators/runtime_output.py", "ACCESS_WITHOUT_RULE:PRIVATE-MARKER", "ACCESS_WITHOUT_RULE"),
                ("process_architect/validators/runtime_output.py", "EMPTY_TEXT:$.PRIVATE-MARKER", "EMPTY_TEXT"),
                ("process_architect/validators/runtime_output.py", "SIMULATION_RECEIPT_MISSING:73190486", "SIMULATION_RECEIPT_MISSING"),
                ("ui_architect/validators/runtime_validate.py", "ACCEPTANCE_CHECK_MISSING", "ACCEPTANCE_CHECK_MISSING"),
            ):
                found = {}
                token = g["_PRIVATE_NATIVE_DIAGNOSTIC"].set(found)
                try:
                    g["private_native_replay_diagnostic"]("OUTPUT_VALIDATE", None, {
                        "code":"PROFILE_BOUND_VALIDATOR_NOT_PASS", "validator_errors":[error],
                    }, validator_ref="profiles/" + ref_path)
                finally:
                    g["_PRIVATE_NATIVE_DIAGNOSTIC"].reset(token)
                with self.subTest(error=error):
                    self.assertEqual(found["blocking_codes"], [public])
            # A server or transport failure is not a rejection of the submission.
            def unavailable(request):
                g["private_native_replay_diagnostic"]("OUTPUT_RECORD", 502, {"code":"PROFILE_CONTINUATION_RPC_TRANSPORT_FAILED"})
                return 1
            with patch.dict(g, {"oidc":lambda:"fixture", "call_json":lambda *a:(200,reply),
                                "main":unavailable}), patch.dict(os.environ, {"GITHUB_SHA":sha,"RUNNER_TEMP":self.tmp.name}):
                self.assertEqual(g["run_private_native_reference"]({"execution_id":eid,"ref":ref}),1)
            result = json.loads((root/"profile-native-continuation.json").read_text())
            self.assertEqual(result["code"], "PRIVATE_NATIVE_REPLAY_BLOCKED")
            self.assertNotIn("failed_step", result)
            self.assertEqual(result["replay_diagnostic"]["code"], "PROFILE_CONTINUATION_RPC_TRANSPORT_FAILED")
            for reason, sqlstate in (("23505","23505"), ("REPAIR_PROFILE_NOT_CURRENT","P0001")):
                def rpc_rejection(request):
                    g["private_native_replay_diagnostic"]("OUTPUT_RECORD", 409, {
                        "outcome":"BLOCKED", "code":reason, "sqlstate":sqlstate, "message":"PRIVATE-MARKER"})
                    return 1
                with patch.dict(g, {"oidc":lambda:"fixture", "call_json":lambda *a:(200,reply),
                                    "main":rpc_rejection}), patch.dict(os.environ, {"GITHUB_SHA":sha,"RUNNER_TEMP":self.tmp.name}):
                    self.assertEqual(g["run_private_native_reference"]({"execution_id":eid,"ref":ref}),1)
                raw = (root/"profile-native-continuation.json").read_text()
                self.assertNotIn("PRIVATE-MARKER", raw)
                result = json.loads(raw)
                self.assertEqual((result["code"],result["failed_step"],result["replay_diagnostic"]["code"]),
                                 ("PRIVATE_NATIVE_REJECTED",50,reason))
            def semantic_repair(request):
                g["private_native_replay_diagnostic"]("SEMANTIC_REVIEW", 409, {
                    "phase":"SEMANTIC_REPAIR_REQUIRED", "code":"PROFILE_NATIVE_SEMANTIC_FAILURE_RECORDED",
                    "failed_checks":["evidence_supported","PRIVATE-MARKER",{"reason":"PRIVATE-MARKER"}],
                    "next_step":"execute_profile", "next_action":"RESUME_SAME_RUN_VIA_D07",
                    "source_refs":["PRIVATE-MARKER"]})
                return 1
            with patch.dict(g, {"oidc":lambda:"fixture", "call_json":lambda *a:(200,reply),
                                "main":semantic_repair}), patch.dict(os.environ, {"GITHUB_SHA":sha,"RUNNER_TEMP":self.tmp.name}):
                self.assertEqual(g["run_private_native_reference"]({"execution_id":eid,"ref":ref}),1)
            raw = (root/"profile-native-continuation.json").read_text()
            self.assertNotIn("PRIVATE-MARKER",raw)
            result = json.loads(raw)
            self.assertEqual((result["code"],result["failed_step"],result["failed_checks"],
                              result["next_step"],result["next_action"]),
                             ("PRIVATE_NATIVE_REJECTED",70,["evidence_supported"],"execute_profile","RESUME_SAME_RUN_VIA_D07"))
            # Synthetic equivalents of the four rejected private submissions.
            for stage, reason, step in (
                ("OUTPUT_RECORD", "PROFILE_NATIVE_OUTPUT_RECORD_REJECTED", 50),
                ("OUTPUT_VALIDATE", "OUTPUT_SHAPE_INVALID", 50),
                ("SEMANTIC_OR_REPORT_RECORD", "PROFILE_NATIVE_SEMANTIC_RECORD_REJECTED", 70),
                ("SEMANTIC_OR_REPORT_RECORD", "PRIVATE-MARKER", 70),
                (None, None, 70),
            ):
                def resume(request):
                    if stage is None:
                        return g["complete_native_profile_semantic_and_report"](eid, {}, None, "", "", {})
                    g["private_native_replay_diagnostic"](stage, 409, {
                        "code":reason, "details":"PRIVATE-MARKER",
                        "blocking_codes":["OUTPUT_SHAPE_INVALID","PRIVATE-MARKER",{}],
                    })
                    return 1
                with self.subTest(stage=stage, reason=reason), patch.dict(g, {
                    "oidc":lambda:"fixture","call_json":lambda *a:(200,reply),"main":resume
                }), patch.dict(os.environ,{"GITHUB_SHA":sha,"RUNNER_TEMP":self.tmp.name}):
                    self.assertEqual(g["run_private_native_reference"]({"execution_id":eid,"ref":ref}),1)
                    raw=(root/"profile-native-continuation.json").read_text()
                    self.assertNotIn("PRIVATE-MARKER",raw)
                    result=json.loads(raw)
                    self.assertEqual(result["code"],"PRIVATE_NATIVE_REJECTED" if stage else "PRIVATE_NATIVE_CONTINUATION_REQUIRED")
                    self.assertEqual(result["failed_step" if stage else "next_step"],step)
                    if stage:
                        self.assertEqual(result["replay_diagnostic"]["blocking_codes"],
                            ["OUTPUT_SHAPE_INVALID","PRIVATE_NATIVE_UNCLASSIFIED_FAILURE"])
                        self.assertEqual(result["replay_diagnostic"]["code"],
                            "PRIVATE_NATIVE_UNCLASSIFIED_FAILURE" if reason=="PRIVATE-MARKER" else reason)
            self.assertEqual(list(Path(self.tmp.name).glob("lf-private-native-*")),[])
        finally:
            os.chdir(old)

    def test_nucleo_rule_issue_transport(self):
        data = {"schema_version":"LF_NUCLEO_RULE_REQUEST_V1","op":"proponer",
                "regla":"R_P2_PROBE","expected_version":0,"expected_hash":None,
                "payload":{"codigo":"R_P2_PROBE"}}
        self.event["issue"]["body"] = json.dumps(data)
        self.assertEqual(self.check(), {"kind":"NUCLEO_RULE","payload":data})
        self.event["issue"]["body"] = json.dumps({**data,"authority":"forged","op":"wrong","expected_version":-1})
        with self.assertRaises(RuntimeError) as ctx:
            self.check()
        self.assertGreaterEqual(len(ctx.exception.failures),3)
        self.assertIn("NUCLEO_REQUEST_SCHEMA_INVALID",{x["code"] for x in ctx.exception.failures})

    def test_nucleo_business_batch(self):
        row = {"op":"proponer", "regla":"R_PROBE", "expected_version":0,
               "expected_hash":None, "payload":{"codigo":"R_PROBE"}, "catalogo":{"nodos":[]}}
        base = {"schema_version":"LF_NUCLEO_RULE_REQUEST_V1", "negocio":"saly"}
        for data in ({**base, **row}, {**base, "reglas":[{}, row]}):
            self.event["issue"]["body"] = json.dumps(data)
            self.assertEqual(self.check(), {"kind":"NUCLEO_RULE","payload":data})
        self.event["issue"]["body"] = json.dumps({**base,"negocio":"otro","reglas":[]})
        with self.assertRaises(RuntimeError) as ctx:
            self.check()
        self.assertEqual(len(ctx.exception.failures), 2)

    def test_nucleo_judgement_issue_transport(self):
        data = {"schema_version":"LF_NUCLEO_RULE_REQUEST_V1","op":"juzgar",
                "regla":"R_P2A_PROBE","expected_version":1,"expected_hash":"a"*64,
                "payload":{"regla":"R_P2A_PROBE","hash_evaluado":"a"*64,"juez":"CLAUDE"}}
        self.event["issue"]["body"] = json.dumps(data)
        self.assertEqual(self.check(), {"kind":"NUCLEO_RULE","payload":data})

    def test_nucleo_module_issue_transport(self):
        for op, version, digest in (("modulo_proponer", 0, None), ("modulo_aprobar", 1, "a"*64)):
            data = {"schema_version":"LF_NUCLEO_RULE_REQUEST_V1","negocio":"lf_ops","op":op,"regla":"MODULO_PROBE",
                    "expected_version":version,"expected_hash":digest,"payload":{"perfil":"PERFIL-QUALITY-PACK"}}
            self.event["issue"]["body"] = json.dumps(data)
            self.assertEqual(self.check(), {"kind":"NUCLEO_RULE","payload":data})

    def test_recorded_step_repair_claim_uses_exact_issue_binding(self):
        data={"schema_version":"LF_HARNESS_LIFECYCLE_REQUEST_V1","op":"recorded_step_repair_claim",
              "execution_id":"EXEC-SKILL-FIXTURE","step_id":"contract_judge","source_receipt_sha256":"a"*64}
        self.event["issue"]["body"]=json.dumps(data)
        req=self.check()
        self.assertEqual(req,{"kind":"HARNESS_LIFECYCLE","payload":{k:v for k,v in data.items() if k!="schema_version"}})
        for bad in ({**data,"repository":"foreign/repo"},{**data,"source_receipt_sha256":"bad"},
                    {**data,"step_id":"!"}):
            self.event["issue"]["body"]=json.dumps(bad)
            with self.assertRaisesRegex(ValueError,"PROFILE_GOVERNED_ISSUE_BODY_HARNESS_LIFECYCLE_INVALID"):
                self.check()

    def test_harness_artifact_ref_public_transport(self):
        import contextlib
        import io
        ref = {"key":"typed:design:1","sha256":"b"*64}
        data = {"schema_version":"LF_HARNESS_LIFECYCLE_REQUEST_V1","op":"artifact_ref",
                "execution_id":"EXEC-ARTIFACT-TEST","artifact_ref":ref}
        self.event["issue"]["body"] = json.dumps(data)
        req = self.check()
        self.assertEqual(req["kind"],"HARNESS_LIFECYCLE")
        with patch.dict(os.environ,self.env,clear=True):
            mod=runpy.run_path(str(SCRIPT),run_name="artifact_ref_test")
            def edge(url,body,headers):
                self.assertEqual(body,{"action":"harness_lifecycle_v1",**req["payload"]})
                return 200,{"outcome":"OK","op":"artifact_ref","effect_authority":False,
                            "result":{"state":"PRESENT",**ref,"seq":2,"material":"PRIVATE_FIXTURE"},
                            "raw":"PRIVATE_FIXTURE"}
            with (patch.dict(mod["main"].__globals__,{"call_json":edge,"oidc":lambda:"fixture-token"}),
                  patch.object(Path,"cwd",return_value=Path(self.tmp.name)),contextlib.redirect_stdout(io.StringIO()) as log):
                self.assertEqual(mod["main"](req),0)
                raw=(Path(self.tmp.name)/"profile-native-continuation.json").read_text()
                self.assertNotIn("PRIVATE_FIXTURE",raw)
                self.assertNotIn("PRIVATE_FIXTURE",log.getvalue())
                self.assertTrue(json.loads(raw)["verified"])
        for bad in ({**data,"material":{}},{**data,"artifact_ref":{**ref,"content":"PRIVATE_FIXTURE"}},
                    {**data,"artifact_ref":{**ref,"sha256":"bad"}}):
            self.event["issue"]["body"]=json.dumps(bad)
            with self.assertRaisesRegex(ValueError,"PROFILE_GOVERNED_ISSUE_BODY_HARNESS_LIFECYCLE_INVALID"):
                self.check()

    def test_p5a_agent_resolution_issue_transport(self):
        import contextlib
        import io
        data={"schema_version":"LF_HARNESS_LIFECYCLE_REQUEST_V1","op":"agent_resolve",
              "execution_id":"EXEC-P5A","lane":"lane:variant","owner":"owner:variant"}
        self.event["issue"]["body"]=json.dumps(data)
        req=self.check()
        self.assertEqual(req["payload"],{k:v for k,v in data.items() if k!="schema_version"})
        with patch.dict(os.environ,self.env,clear=True):
            mod=runpy.run_path(str(SCRIPT),run_name="agent_resolve_test")
            def edge(url,body,headers):
                self.assertEqual(body,{"action":"harness_lifecycle_v1",**req["payload"]})
                return 200,{"outcome":"RESOLVED","op":"agent_resolve","effect_authority":False,
                    "result":{"schema_version":"LF_HARNESS_AGENT_RESOLUTION_V1","outcome":"RESOLVED",
                    "execution_id":data["execution_id"],"lane":data["lane"],"effect_authority":False,
                    "component":{"component_code":"fixture"},"validation_report":{"verdict":"PASS"}}}
            with (patch.dict(mod["main"].__globals__,{"call_json":edge,"oidc":lambda:"fixture-token"}),
                  patch.object(Path,"cwd",return_value=Path(self.tmp.name)),contextlib.redirect_stdout(io.StringIO())):
                self.assertEqual(mod["main"](req),0)
                self.assertTrue(json.loads((Path(self.tmp.name)/"profile-native-continuation.json").read_text())["verified"])
        for extra in ({"p_caller":{}},{"activation_id":1},{"lane":"!bad"},{"owner":"?"}):
            self.event["issue"]["body"]=json.dumps({**data,**extra})
            with self.assertRaisesRegex(ValueError,"PROFILE_GOVERNED_ISSUE_BODY_HARNESS_LIFECYCLE_INVALID"):
                self.check()

    def test_p5b_receiver_issue_transport(self):
        base={"schema_version":"LF_HARNESS_LIFECYCLE_REQUEST_V1","execution_id":"EXEC-P5B","lane":"fixture:lane","owner":"fixture:owner"}
        for op in ("agent_bind","agent_claim","agent_result"):
            data={**base,"op":op,**({"agent_result":{"binding":{},"material":{}}} if op=="agent_result" else {})}
            self.event["issue"]["body"]=json.dumps(data)
            self.assertEqual(self.check()["payload"],{k:v for k,v in data.items() if k!="schema_version"})
            self.event["issue"]["body"]=json.dumps({**data,"p_caller":{}})
            with self.assertRaisesRegex(ValueError,"PROFILE_GOVERNED_ISSUE_BODY_HARNESS_LIFECYCLE_INVALID"):
                self.check()
    def test_p3b_ci_tick_parser_only_run_id(self):
        data={"schema_version":"LF_HARNESS_LIFECYCLE_REQUEST_V1","op":"transition_decide",
              "execution_id":"EXEC-P3B","step_id":"intake","event":"ENTER","ci_run_id":"9001"}
        self.event["issue"]["body"]=json.dumps(data)
        self.assertEqual(self.check()["payload"]["ci_run_id"],"9001")
        for extra in ({"facts":{"ci_run_observation":{"verified":True}}},
                      {"facts":{"d06_ci_server":{"verified":True}}},{"facts":{"admitted_recovery":{}}},{"ci_run_id":"not-a-run"}):
            self.event["issue"]["body"]=json.dumps({**data,**extra})
            with self.assertRaisesRegex(ValueError,"PROFILE_GOVERNED_ISSUE_BODY_HARNESS_LIFECYCLE_INVALID"):
                self.check()

    def test_p3b_ci_tick_automatic_same_occurrence_and_deadline(self):
        import datetime as dt
        with patch.dict(os.environ,self.env,clear=True):
            helper=runpy.run_path(str(SCRIPT),run_name="ci_tick_test")["harness_ci_dispatch_ticks"]
        initial=dt.datetime(2026,12,17,2,0,0,tzinfo=dt.timezone.utc)
        now=[initial];calls=[];records=[];sleeps=[]
        end=(initial+dt.timedelta(seconds=15)).isoformat()
        def send(payload,headers):
            calls.append(dict(payload));i=len(calls)
            ci={"requested_run_id":"9001","deadline":end,"receipt_sha256":"a"*64,"effect_authority":False,
                "terminal_response_allowed":False,"legacy_gate_preserved":True}
            if i<3:
                ci["wait"]={"until":end,"retry_allowed":True,"next_action":"RECONSULT_SAME_SUBJECT",
                            "next_tick_at":(initial+dt.timedelta(seconds=5 if i==1 else 15)).isoformat(),
                            "timeout_action":"D07: recuperar lectura"}
            else:
                ci.update(schema_version="LF_D06_TRANSITION_CI_V1",decision="CORREGIR",transition_decision="REPAIR",
                    legacy_decision="ALLOW_WITH_UNDETERMINED",package_digest="c"*64,source_verified=False,
                    g05_verified=False,source_refs=[],read_failures=[{"code":"CI_READER_UNAVAILABLE"}],
                    repair={"next_action":"D07_CORRECT_SAME_CARRIER","effect_authority":False,
                            "actions":[{"code":"TIMEOUT_RETRY_CI_READER_EXHAUSTED","action":"Recuperar lector"}]})
            return 200,{"outcome":"OK","effect_authority":False,"result":{
                "execution_id":"EXEC-P3B","step_id":"intake","event":"ENTER",
                "decision":"WAIT" if i<3 else "REPAIR","receipt_sha256":"b"*64,"d06_ci":ci,
                "occurrence":{"event_id":"lf-harness://transition/fixture"},"effect_authority":False}}
        def sleep(n):
            sleeps.append(n);now[0]+=dt.timedelta(seconds=n)
        code,reply=helper({"op":"transition_decide","execution_id":"EXEC-P3B","step_id":"intake",
                           "event":"ENTER","ci_run_id":"9001"},{"authorization":"Bearer fixture"},
                          send=send,now=lambda:now[0],sleep=sleep,refresh=lambda:{},persist=records.append)
        self.assertEqual((code,reply["code"]),(409,"DEPENDENCIES_D07_RECOVERY_PORT_UNAVAILABLE"))
        self.assertFalse(reply["terminal_response_allowed"])
        self.assertEqual(reply["repair_order"]["actions"][0]["code"],"TIMEOUT_RETRY_CI_READER_EXHAUSTED")
        self.assertEqual(reply["d07_readbacks"],[])
        self.assertEqual(sleeps,[5,10]);self.assertEqual(len(records),4)
        self.assertTrue(all(c["ci_run_id"]=="9001" for c in calls))
        self.assertTrue(all(c["event_id"]=="lf-harness://transition/fixture" for c in calls[1:]))
        self.assertEqual(len(reply["ci_tick_receipts"]),3)

    def test_p3b_ci_tick_rejects_wait_without_exit_and_extension(self):
        import datetime as dt
        with patch.dict(os.environ,self.env,clear=True):
            helper=runpy.run_path(str(SCRIPT),run_name="ci_tick_test")["harness_ci_dispatch_ticks"]
        now=[dt.datetime(2026,12,17,2,0,0,tzinfo=dt.timezone.utc)]
        def make(wait):
            return 200,{"outcome":"OK","effect_authority":False,"result":{"decision":"WAIT","receipt_sha256":"b"*64,
                "d06_ci":{"requested_run_id":"9001","deadline":wait.get("until"),"receipt_sha256":"a"*64,
                          "effect_authority":False,"terminal_response_allowed":False,"legacy_gate_preserved":True,"wait":wait}}}
        code,reply=helper({"ci_run_id":"9001"},{},send=lambda p,h:make({"retry_allowed":True}),
                         now=lambda:now[0],sleep=lambda n:None,refresh=lambda:{})
        self.assertEqual((code,reply["code"]),(409,"CI_WAIT_WITHOUT_EXIT"))
        start=now[0];seen=[]
        def send(p,h):
            seen.append(1)
            return make({"retry_allowed":True,"next_action":"RECONSULT_SAME_SUBJECT","timeout_action":"D07",
                         "until":(start+dt.timedelta(seconds=5 if len(seen)==1 else 10)).isoformat(),
                         "next_tick_at":(start+dt.timedelta(seconds=1 if len(seen)==1 else 2)).isoformat()})
        def sleep(n):now[0]+=dt.timedelta(seconds=n)
        code,reply=helper({"ci_run_id":"9001"},{},send=send,now=lambda:now[0],sleep=sleep,refresh=lambda:{})
        self.assertEqual((code,reply["code"]),(409,"CI_WAIT_BUDGET_EXTENDED"))

    def test_p3b_ci_transport_reconsult_and_terminal_checkpoint(self):
        import datetime as dt
        with patch.dict(os.environ,self.env,clear=True):
            ticks=runpy.run_path(str(SCRIPT),run_name="ci_tick_transport_test")["harness_ci_dispatch_ticks"]
        initial=dt.datetime(2026,12,17,2,0,0,tzinfo=dt.timezone.utc)
        end=(initial+dt.timedelta(seconds=5)).isoformat()
        event="lf-harness://transition/fixture"
        payload={"execution_id":"EXEC-P3B","step_id":"intake","event":"ENTER","ci_run_id":"9001"}
        for recover in (True,False):
            clock=[initial]; calls=[]; records=[]
            def send(request,headers):
                calls.append(dict(request))
                if len(calls)>1:
                    if len(calls)==2 or not recover:
                        raise TimeoutError("fixture transport outage")
                    return 200,{"outcome":"OK","effect_authority":False,"result":{
                        "decision":"BLOCK","receipt_sha256":"c"*64,"d06_ci":{
                        "requested_run_id":"9001","receipt_sha256":"d"*64,
                        "effect_authority":False,"terminal_response_allowed":False,"legacy_gate_preserved":True}}}
                return 200,{"outcome":"OK","effect_authority":False,"result":{
                    "decision":"WAIT","receipt_sha256":"b"*64,"occurrence":{"event_id":event},
                    "d06_ci":{"requested_run_id":"9001","receipt_sha256":"a"*64,
                        "effect_authority":False,"terminal_response_allowed":False,"legacy_gate_preserved":True,
                        "deadline":end,"wait":{"until":end,"next_tick_at":end,
                            "retry_allowed":True,"next_action":"RECONSULT_SAME_SUBJECT","timeout_action":"D07"}}}}
            def sleep(n): clock[0]+=dt.timedelta(seconds=n)
            code,reply=ticks(payload,{},send=send,now=lambda:clock[0],sleep=sleep,
                refresh=lambda:{},persist=records.append)
            self.assertEqual(len(calls),3)
            self.assertEqual(calls[1],calls[2])
            self.assertEqual(calls[2]["event_id"],event)
            self.assertEqual(records[1]["phase"],"HARNESS_CI_TRANSPORT_RECONSULT")
            self.assertEqual(records[1]["deadline"],end)
            if recover:
                self.assertEqual((code,reply["result"]["decision"]),(200,"BLOCK"))
                self.assertEqual(len(reply["ci_tick_receipts"]),2)
            else:
                self.assertEqual((code,reply["code"]),(502,"CI_TRANSITION_TRANSPORT_UNAVAILABLE"))
                self.assertFalse(reply["terminal_response_allowed"])
                self.assertEqual(reply["event_id"],event)
                self.assertEqual(reply["deadline"],end)
                self.assertEqual(len(reply["ci_tick_receipts"]),1)
                self.assertEqual(records[-1]["reply"],reply)
        records=[]
        def missing(request,headers): raise TimeoutError("no known occurrence")
        code,reply=ticks(payload,{},send=missing,persist=records.append)
        self.assertEqual((code,reply["code"]),(502,"CI_TRANSITION_TRANSPORT_UNAVAILABLE"))
        self.assertIsNone(reply["event_id"])
        self.assertEqual(len(records),1)

    def test_d07_oidc_handoff_reconsults_exact_occurrence_and_blocks_without_port(self):
        import datetime as dt
        with patch.dict(os.environ,self.env,clear=True):
            ticks=runpy.run_path(str(SCRIPT),run_name="ci_handoff_test")["harness_ci_dispatch_ticks"]
        initial=dt.datetime(2026,12,17,18,0,0,tzinfo=dt.timezone.utc)
        deadline=(initial+dt.timedelta(seconds=5)).isoformat()
        clock=[initial]; calls=[]; records=[]
        req={"execution_id":"EXEC-P3B","step_id":"intake","event":"ENTER","ci_run_id":"9001"}
        event="lf-harness://transition/fixture"
        ci={"schema_version":"LF_D06_TRANSITION_CI_V1","decision":"CORREGIR","transition_decision":"REPAIR",
            "legacy_decision":"ALLOW_WITH_UNDETERMINED","legacy_gate_preserved":True,"receipt_sha256":"a"*64,
            "package_digest":"c"*64,"requested_run_id":"9001","source_verified":False,"g05_verified":False,
            "source_refs":[],"read_failures":[{"code":"CI_READER_UNAVAILABLE"}],"deadline":deadline,
            "terminal_response_allowed":False,"effect_authority":False,
            "repair":{"next_action":"D07_CORRECT_SAME_CARRIER","effect_authority":False,
                      "actions":[{"code":"TIMEOUT_RETRY_CI_READER_EXHAUSTED","action":"Recover the reader"}]}}
        result={"execution_id":req["execution_id"],"step_id":req["step_id"],"event":"ENTER",
                "decision":"REPAIR","receipt_sha256":"b"*64,"d06_ci":ci,
                "occurrence":{"event_id":event},"effect_authority":False}
        handoff={"state":"NOT_ADMITTED","code":"DEPENDENCIES_D07_RECOVERY_PORT_UNAVAILABLE",
                 "execution_id":req["execution_id"],"step_id":req["step_id"],"event_id":event,
                 "run_id":"9001","deadline":deadline,"transition_receipt_sha256":"b"*64,
                 "ci_receipt_sha256":"a"*64,"plan_state":"SAME_CURSOR_READ_ONLY",
                 "budget":None,"ekb_state":"NOT_ATTESTED","effect_authority":False}
        def send(p,h):
            calls.append(dict(p))
            return 200,{"outcome":"OK","effect_authority":False,"result":result,"recovery_handoff":handoff}
        def sleep(n):clock[0]+=dt.timedelta(seconds=n)
        code,reply=ticks(req,{},send=send,now=lambda:clock[0],sleep=sleep,refresh=lambda:{},persist=records.append)
        self.assertEqual((code,reply.get("decision"),reply["canonical_block_attested"]),(409,None,False))
        self.assertEqual(reply["code"],"DEPENDENCIES_D07_RECOVERY_PORT_UNAVAILABLE")
        self.assertFalse(reply["terminal_response_allowed"])
        self.assertEqual(clock[0].isoformat(),deadline)
        self.assertEqual(len(calls),2);self.assertEqual(calls[1],{**req,"event_id":event})
        self.assertEqual(len(reply["ci_tick_receipts"]),2)
        self.assertEqual(records[1]["phase"],"HARNESS_D07_RECOVERY_RECONSULT")
        self.assertEqual(reply["d07_readbacks"],[])
        # A missing-port reconsult cannot pass with stale/foreign or unverified CI.
        for bad in ({**result,"execution_id":"OTHER"},{**result,"decision":"ALLOW_WITH_UNDETERMINED"}):
            clock[0]=initial;calls.clear()
            def changed(p,h):
                calls.append(dict(p))
                return 200,{"outcome":"OK","effect_authority":False,
                    "result":result if len(calls)==1 else bad,"recovery_handoff":handoff}
            code,reply=ticks(req,{},send=changed,now=lambda:clock[0],sleep=sleep,refresh=lambda:{})
            self.assertEqual(code,409)
            self.assertIn(reply["code"],("CI_TICK_SUBJECT_CHANGED","FRESHNESS_INVALIDATION_D07_CI_RETURN_UNVERIFIED"))
        owner_order={"schema_version":"LF_D07_OWNER_REPAIR_ORDER_V1","state":"DISPATCHED","effect_authority":False,
          "carrier":{"execution_id":req["execution_id"],"step_id":req["step_id"],"event_id":event,"owner":"fixture-owner","lane":"GPT_NATIVE","dispatch_id":1},
          "source":{"ci_receipt_sha256":"a"*64},"last_ci_receipt_sha256":"a"*64,"package_digest":"c"*64,
          "budget":{"attempts_used":1,"max_attempts":3,"remaining":2},"ekb":{"status":"NO_MATCH"},"actions":ci["repair"]["actions"]}
        code,reply=ticks(req,{},send=lambda p,h:(200,{"outcome":"OK","effect_authority":False,
            "result":{**result,"d07_recovery":owner_order},"recovery_handoff":owner_order}),now=lambda:initial)
        self.assertEqual((code,reply["next_action"]),(200,"CLAIM_EXISTING_OWNER_LANE_REPAIR"))
        self.assertFalse(reply["terminal_response_allowed"])
        canonical={**result,"decision":"BLOCK","d06_ci":{**ci,"decision":"BLOQUEAR","transition_decision":"BLOCK"},"d07_recovery":{**owner_order,"state":"BLOCKED"}}
        code,reply=ticks(req,{},send=lambda p,h:(200,{"outcome":"OK","effect_authority":False,"result":canonical}),now=lambda:initial)
        self.assertEqual((code,reply["result"]["decision"]),(200,"BLOCK"))
        self.assertEqual(reply["result"]["d07_recovery"]["state"],"BLOCKED")
        # A serialized object or mismatched binding cannot become the runtime port.
        for extra in ({"admitted_recovery":{}},{"recovery_handoff":{**handoff,"event_id":"other"}}):
            code,reply=ticks(req,{},send=lambda p,h:(200,{"outcome":"OK","effect_authority":False,
                "result":result,**extra}),now=lambda:initial,persist=lambda x:None)
            self.assertEqual((code,reply["code"]),(409,"GOVERNANCE_APPROVAL_D07_ADMITTED_RECOVERY_UNVERIFIED"))
        # Budget exhaustion only from the admitted runtime; no fabricated D06 receipt.
        real_runpy=ticks.__globals__["runpy"].run_path
        def fake_engine(path,*a,**kw):
            if str(path).endswith("native_operational_pg17/runner.py"):
                return {"consume_d06_ci_repair_order":lambda *args:{"state":"BUDGET_EXHAUSTED","budget":{"remaining":0},"effect_authority":False}}
            return real_runpy(path,*a,**kw)
        with patch.object(ticks.__globals__["runpy"],"run_path",side_effect=fake_engine):
            code,reply=ticks(req,{},send=lambda p,h:(200,{"outcome":"OK","effect_authority":False,"result":result}),
                             admitted_recovery=object(),now=lambda:initial)
        self.assertEqual((code,reply["code"],reply.get("decision")),(409,"TIMEOUT_RETRY_D07_REPAIR_BUDGET_EXHAUSTED",None))
        self.assertFalse(reply["canonical_block_attested"])
        self.assertEqual(reply["d07_readbacks"][0]["budget"]["remaining"],0)
        legacy={**result,"decision":"ALLOW_WITH_UNDETERMINED","d06_ci":{**ci,"decision":"LEGACY"}}
        original={"outcome":"OK","effect_authority":False,"result":legacy}
        code,reply=ticks(req,{},send=lambda p,h:(200,original))
        self.assertEqual(code,200)
        self.assertEqual({k:v for k,v in reply.items() if k!="ci_tick_receipts"},original)

    def test_d07_operational_exact_claim_and_successor_reentry(self):
        import datetime as dt
        with patch.dict(os.environ,self.env,clear=True):
            ns=runpy.run_path(str(SCRIPT),run_name="ci_exact_owner_test")
        ticks=ns["harness_ci_dispatch_ticks"]
        initial=dt.datetime(2026,12,18,18,0,0,tzinfo=dt.timezone.utc)
        deadline=(initial+dt.timedelta(seconds=60)).isoformat()
        event="lf-harness://transition/fixture"
        req={"action":"harness_lifecycle_v1","op":"transition_decide","execution_id":"EXEC-P3B",
             "step_id":"intake","event":"ENTER","ci_run_id":"9001"}
        actions=[{"code":"TESTING_OBLIGATIONS_CI_JOB_FAILED","action":"Correct declared source"}]
        subject={"repository":"fixture/repo","head_sha":"1"*40,"run_id":"9001","run_attempt":1}
        ci={"schema_version":"LF_D06_TRANSITION_CI_V1","decision":"CORREGIR","transition_decision":"REPAIR",
            "legacy_decision":"ALLOW_WITH_UNDETERMINED","legacy_gate_preserved":True,"receipt_sha256":"a"*64,
            "package_digest":"c"*64,"requested_run_id":"9001","source_verified":True,"g05_verified":True,
            "expected_subject":subject,"server_source":"SERVER_GITHUB_PUBLIC","source_refs":["github://fixture/repo/actions/runs/9001"],"read_failures":[],
            "deadline":deadline,"terminal_response_allowed":False,"effect_authority":False,
            "repair":{"next_action":"D07_CORRECT_SAME_CARRIER","effect_authority":False,"actions":actions}}
        base={"execution_id":req["execution_id"],"step_id":req["step_id"],"event":"ENTER",
              "decision":"REPAIR","receipt_sha256":"b"*64,"d06_ci":ci,"occurrence":{"event_id":event},"effect_authority":False}
        handoff={"schema_version":"LF_D07_OWNER_REPAIR_ORDER_V1","state":"DISPATCHED","effect_authority":False,
          "carrier":{"execution_id":req["execution_id"],"step_id":req["step_id"],"event_id":event,"event":"ENTER",
                     "owner":"fixture-owner","lane":"GPT_NATIVE","dispatch_id":7},
          "source":{"expected_subject":subject},"deadline":deadline,
          "last_ci_receipt_sha256":"a"*64,"package_digest":"c"*64,
          "budget":{"attempts_used":1,"max_attempts":3,"remaining":2},"ekb":{"status":"NO_MATCH"},"actions":actions}
        result={**base,"d07_recovery":handoff}
        reply={"outcome":"OK","effect_authority":False,"result":result,"recovery_handoff":handoff}
        claim={"schema_version":"LF_D07_EXACT_CLAIM_V1","outcome":"CLAIMED","execution_id":req["execution_id"],
          "cursor_step":req["step_id"],"dispatch_id":7,"owner":"fixture-owner","lane":"GPT_NATIVE",
          "repair_order":handoff,"repair_order_receipt_sha256":"b"*64,"allowed_paths":["src/fixture.py"],"effect_authority":False,
          "resume":{"execution_id":req["execution_id"],"step_id":req["step_id"],"event_id":event,"event":"ENTER",
                    "ci_run_id":"9001","same_execution":True,"approvals_transferred":False,
                    "decide_with":"lf_execution_transition_decide_v1"}}
        envelope={"outcome":"OK","op":"dispatch_claim_exact","result":claim,"effect_authority":False}
        calls=[]; records=[]
        def run(claim_reply, now=initial):
            calls.clear();records.clear()
            def send(p,h):
                calls.append(p)
                return claim_reply if p.get("op")=="dispatch_claim_exact" else (200,reply)
            return ticks(req,{},send=send,now=lambda:now,persist=records.append,
                         admitted_recovery=ns["NativeOwnerRepairPort"](send))
        code,got=run((200,envelope))
        self.assertEqual((code,got["next_action"]),(200,"REPAIR_PUSH_AND_RECONSULT_VERIFIED_SUCCESSOR"))
        self.assertEqual(calls[1],{"action":"harness_lifecycle_v1","op":"dispatch_claim_exact","execution_id":"EXEC-P3B",
            "dispatch_id":7,"lane":"GPT_NATIVE","owner":"fixture-owner","order_receipt_sha256":"b"*64})
        self.assertFalse(got["terminal_response_allowed"])
        self.assertEqual(got["d07_readbacks"][0]["budget"],handoff["budget"])
        reentry=got["owning_chat_continuation"]["request"]
        self.assertEqual(reentry["event_id"],event)
        self.assertNotIn("ci_run_id",reentry)
        self.assertEqual(got["owning_chat_continuation"]["allowed_paths"],["src/fixture.py"])
        self.assertEqual(records[-1]["phase"],"HARNESS_D07_OWNER_REPAIR_CLAIMED")
        code,got=run((409,{"outcome":"BLOCKED","code":"IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_LEASE_LIVE","action":"Recover lease"}))
        self.assertEqual((code,got["code"]),(409,"IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_LEASE_LIVE"))
        code,got=run((200,{**envelope,"result":{**claim,"dispatch_id":8}}))
        self.assertEqual((code,got["code"]),(409,"DEPENDENCIES_D07_DISPATCH_EXACT_READBACK_UNAVAILABLE"))
        code,got=run((200,envelope),initial+dt.timedelta(seconds=60))
        self.assertEqual((code,got["code"],len(calls)),(409,"TIMEOUT_RETRY_D07_DISPATCH_EXACT_DEADLINE_EXPIRED",1))
        # One exact reconsult on loss of claim readback; no new claim identity,
        # deadline, or budget. Exhaustion remains a nonterminal checkpoint.
        for recovers in (True,False):
            attempts=[]; saved=[]; clock=[initial]
            def uncertain(p,h):
                if p.get("op")!="dispatch_claim_exact":
                    return 200,reply
                attempts.append(dict(p))
                if len(attempts)==1 or not recovers:
                    raise TimeoutError("transport fixture")
                return 200,envelope
            def sleep(seconds):
                clock[0]+=dt.timedelta(seconds=seconds)
            code,got=ticks(req,{},send=uncertain,now=lambda:clock[0],sleep=sleep,refresh=lambda:{},
                           persist=saved.append,admitted_recovery=ns["NativeOwnerRepairPort"](uncertain))
            self.assertEqual(len(attempts),2); self.assertEqual(attempts[0],attempts[1])
            self.assertEqual(clock[0],initial+dt.timedelta(seconds=1))
            self.assertTrue(any(x["phase"]=="HARNESS_D07_EXACT_CLAIM_RECONSULT" for x in saved))
            self.assertEqual(code,200 if recovers else 409)
            if recovers:
                self.assertEqual(got["d07_readbacks"][0]["budget"],handoff["budget"])
            else:
                self.assertEqual(got["repair_order"],handoff)
                self.assertFalse(got["terminal_response_allowed"])
                self.assertFalse(got["canonical_block_attested"])
        # Real owner action is external; only its independently verified run
        # returns to the same event. This is transport qualification, not GitHub CI.
        resumed={k:v for k,v in reentry.items() if k!="schema_version"}
        resumed.update(action="harness_lifecycle_v1",ci_run_id="9002")
        green={**base,"decision":"ALLOW","receipt_sha256":"e"*64,"d07_recovery":{**handoff,"state":"CI_REVALIDATED"},
               "d06_ci":{**ci,"decision":"PERMITIR","receipt_sha256":"d"*64,"requested_run_id":"9002",
                  "expected_subject":{**subject,"run_id":"9002","head_sha":"2"*40},
                  "package_evaluation":{"observation_projection":{"facts":{"ci_observation_state":"TERMINAL_PASS"}}}}}
        for verified in (True,False):
            green["d06_ci"]["source_verified"]=verified
            code,got=ticks(resumed,{},send=lambda p,h:(200,{"outcome":"OK","effect_authority":False,"result":green}),
                           now=lambda:initial,admitted_recovery=ns["NativeOwnerRepairPort"]())
            self.assertEqual(code,200 if verified else 409)

    def test_p3b_ci_tick_d07_order_accumulates_failures(self):
        base=SCRIPT.parents[1]/"sandbox/lf_contract_gate_test/transversal_assets"
        project=runpy.run_path(str(base/"d07_ci_repair_order.py"))["project_ci_repair_order"]
        r={"decision":"REPAIR","execution_id":"OTHER","step_id":"other","event":"ENTER",
           "receipt_sha256":"bad","effect_authority":True,"occurrence":{"event_id":"other"},
           "d06_ci":{"decision":"CORREGIR","requested_run_id":"9999","source_verified":True,
                     "g05_verified":False,"repair":{"actions":[{},{"code":"B"}]}}}
        with self.assertRaises(RuntimeError) as err:
            project({"execution_id":"EXEC-P3B","step_id":"intake","event":"ENTER",
                     "ci_run_id":"9001","event_id":"lf-harness://transition/fixture"},r)
        failures=err.exception.failures
        self.assertEqual({x["domain"] for x in failures},{"identity","receipt","normative","source","actions"})
        self.assertTrue(all(x["detail"]["action"] for x in failures))
        self.assertGreaterEqual(len(failures),7)

    def test_p3b_ci_tick_d07_order_refuses_unverified_carrier(self):
        from types import SimpleNamespace
        base=SCRIPT.parents[1]/"sandbox/lf_contract_gate_test"
        runner=runpy.run_path(str(base/"adaptive_harness/native_operational_pg17/runner.py"))
        project=runpy.run_path(str(base/"transversal_assets/d07_ci_repair_order.py"))["project_ci_repair_order"]
        req={"execution_id":"EXEC-P3B","step_id":"intake","event":"ENTER","ci_run_id":"9001"}
        ci={"schema_version":"LF_D06_TRANSITION_CI_V1","decision":"CORREGIR","transition_decision":"REPAIR",
            "legacy_decision":"ALLOW_WITH_UNDETERMINED","legacy_gate_preserved":True,"receipt_sha256":"a"*64,
            "package_digest":"c"*64,"requested_run_id":"9001","source_verified":True,"g05_verified":True,
            "expected_subject":{"run_id":"9001"},"server_source":"SERVER_GITHUB_PUBLIC","source_refs":["fixture://run"],
            "read_failures":[],"terminal_response_allowed":False,"effect_authority":False,
            "repair":{"next_action":"D07_CORRECT_SAME_CARRIER","effect_authority":False,
                      "actions":[{"code":"TESTING_OBLIGATIONS_CI_JOB_FAILED","action":"Correct the job"}]}}
        reply={**req,"decision":"REPAIR","receipt_sha256":"b"*64,"d06_ci":ci,
               "occurrence":{"event_id":"lf-harness://transition/fixture"},"effect_authority":False}
        order=project(req,reply)
        calls=[]
        receiver=SimpleNamespace(head_current=lambda:True,sql=lambda *a,**kw:calls.append(a) or {})
        admitted={"receiver":receiver,"execution_id":"EXEC-P3B","init":{"admission":{"outcome":"ADMITTED"}},
                  "consumer":{},"adapter":object()}
        with self.assertRaisesRegex(RuntimeError,"NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED"):
            runner["consume_d06_ci_repair_order"](admitted,req,reply,order)
        self.assertEqual(len(calls),1)

    def test_harness_diagnostic_uses_durable_evidence_for_unknown_step(self):
        eid = "EXEC-SKILL-A7D85021C204E8EE"
        step = "new_business_step"
        reply = {"operation_code": "UNKNOWN_OPERATION",
                 "blocking_codes": ["NEW_CONSTRAINT", "not a code", "NEW_CONSTRAINT"],
                 "execution_state": {"schema_version": "LF_HARNESS_EXECUTION_STATE_V1",
                     "execution_id": eid, "operation_code": "UNKNOWN_OPERATION", "cursor_step": step},
                 "harness_durable": {"step_contract_sha256": "a" * 64,
                     "previous_refusal": {"refusal_id": 4, "code": "ORIGINAL_BLOCK",
                         "result": {"code": "ORIGINAL_BLOCK", "blocking_codes": ["NEED_NEW_EVIDENCE"],
                                    "private_payload": "DO_NOT_EXPORT"}}}}
        with patch.dict(os.environ, self.env, clear=True):
            fn = runpy.run_path(str(SCRIPT), run_name="harness_diagnostic")["harness_blocker_evidence"]
            d = fn(reply, eid, step)
            self.assertTrue(d["durable_evidence_verified"])
            self.assertEqual(d["blocking_codes"], ["NEW_CONSTRAINT"])
            self.assertEqual(d["previous_refusal"], {"refusal_id": 4, "code": "ORIGINAL_BLOCK",
                                                    "blocking_codes": ["NEED_NEW_EVIDENCE"]})
            self.assertEqual(d["step_contract_sha256"], "a" * 64)
            self.assertNotIn("DO_NOT_EXPORT", json.dumps(d))
            self.assertFalse(d["effect_authority"])
            wrong = fn(reply, "EXEC-OTHER", step)
            self.assertFalse(wrong["durable_evidence_verified"])
            self.assertNotIn("previous_refusal", wrong)

    def test_creator_blocked_handoff_retains_reason_without_retry_authority(self):
        import copy
        eid = "EXEC-SKILL-A7D85021C204E8EE"
        request = {"kind": "CREATOR_STEP_BATCH", "execution_id": eid,
                   "steps": [{"step_id": "destination_validate", "evidence_ref": "fixture://destination",
                              "evidence_payload": {}}]}
        reply = {"outcome": "BLOCKED", "operation_code": "CREACION_PERFIL_LF",
                 "execution_id": eid, "child_execution_id": eid, "steps_recorded": 0,
                 "failed_step": "destination_validate", "next_step": None, "child_completed": False,
                 "continuation_disposition": "BLOCKED", "code": "BLOCKED_DESTINATION_VALIDATE_NOT_CLEAN",
                 "retry_allowed": False, "recovery_plan": {
                     "schema_version": "LF_HARNESS_RECOVERY_VIEW_V1",
                     "recovery_action": "CONTINUE_SAME_EXECUTION", "cursor": "destination_validate",
                     "judge_required_for_every_build": True, "approvals_transferred": False,
                     "pending_steps": [{"step_id": "destination_validate", "decision": "RESUME_PENDING",
                                        "execute": {"action": "profile_native_creator_step_batch_v1"}}]}}
        with patch.dict(os.environ, self.env, clear=True):
            m = runpy.run_path(str(SCRIPT), run_name="creator_blocked_handoff")
            fn = m["record_skill_creation_checkpoint"]
            with patch.object(Path, "cwd", return_value=Path(self.tmp.name)):
                self.assertTrue(fn(request, reply, 409, False))
                path = Path(self.tmp.name) / "profile-native-continuation.json"
                ck = json.loads(path.read_text())
                self.assertEqual(ck["status"], "BLOCKED")
                self.assertIsNone(ck["next_step"])
                self.assertEqual(ck["blocked_handoff"]["code"], reply["code"])
                self.assertEqual(ck["blocked_handoff"]["cursor"], "destination_validate")
                self.assertEqual(ck["blocked_handoff"]["next_action"], "READBACK_AND_RESOLVE_BLOCKER")
                self.assertFalse(ck["blocked_handoff"]["automatic_retry"])
                self.assertFalse(ck["blocked_handoff"]["effect_authority"])
                self.assertNotIn("execute", ck["blocked_handoff"])
                self.assertIn("No confundas el bloqueo", ck["owning_chat_continuation"]["instruction"])
                self.assertEqual(ck["owning_chat_continuation"]["enforcement_case"], "RESOLVE_REFUSAL")
                self.assertNotIn("vuelve a presentar el mismo paso", ck["owning_chat_continuation"]["instruction"])
                readback = ck["blocked_handoff"]["contract_readback_request"]
                self.assertEqual(readback["execution_id"], eid)
                self.assertEqual(readback["component_readback"]["query"]["mode"], "PINNED")
                self.assertEqual(readback["component_readback"]["modular_context"]["stage"]["step_id"], "destination_validate")
                self.assertNotIn("steps", readback)
                for mutate in (
                    lambda x: x.pop("recovery_plan"),
                    lambda x: x["recovery_plan"].update(cursor="github_write"),
                    lambda x: x["recovery_plan"].update(approvals_transferred=True),
                    lambda x: x["recovery_plan"]["pending_steps"][0].update(step_id="github_write"),
                ):
                    bad = copy.deepcopy(reply)
                    mutate(bad)
                    self.assertTrue(fn(request, bad, 409, False))
                    ck = json.loads(path.read_text())
                    self.assertIsNone(ck["blocked_handoff"]["cursor"])
                    self.assertEqual(ck["blocked_handoff"]["cursor_source"], "READBACK_REQUIRED")
                    self.assertFalse(ck["blocked_handoff"]["automatic_retry"])
                repair = dict(reply, continuation_disposition="RETURN_TO_WORKER_FOR_SELF_REPAIR",
                              next_step="destination_validate", retry_allowed=True,
                              repair_reason="MISSING_EVIDENCE")
                self.assertTrue(fn(request, repair, 409, False))
                ck = json.loads(path.read_text())
                self.assertEqual(ck["blocked_handoff"]["next_action"], "REPAIR_EVIDENCE_AND_REVALIDATE")
                self.assertEqual(ck["blocked_handoff"]["repair_reason"], "MISSING_EVIDENCE")
                owner = ck["owning_chat_continuation"]
                self.assertEqual(owner["execution_id"], eid)
                self.assertEqual(owner["failure_code"], reply["code"])
                self.assertTrue(owner["continuity_required"])
                self.assertFalse(owner["user_action_required"])
                self.assertFalse(owner["terminal_response_allowed"])
                self.assertFalse(owner["effect_authority"])
                self.assertIn("no cierres ni te detengas", owner["instruction"])
                self.assertIn("contract_readback_request", owner["instruction"])
                self.assertIn("orientación de recuperación vigente", owner["instruction"])
                self.assertIn("patrones EKB aplicables", owner["instruction"])
                self.assertIn("APRENDIZAJE PREVENTIVO", owner["instruction"])
                self.assertIn("INTEGRACIÓN MATERIAL", owner["instruction"])
                self.assertIn("REGRESIÓN SEMÁNTICA", owner["instruction"])
                self.assertEqual(owner["enforcement_case"], "REPAIR")
                self.assertIn("un código de error repetido por sí solo", owner["instruction"])
                self.assertIn("Dos intentos con el mismo diff o error exacto de CI", owner["instruction"])
                self.assertIn("sin cambio material verificable", owner["instruction"])
                self.assertIn("preservando o reforzando el oráculo original", owner["instruction"])
                self.assertIn("No modifiques contratos", owner["instruction"])
                self.assertIn("nuevo juicio", owner["acceptance"])
                self.assertIn("siguiente contrato", owner["instruction"])
                self.assertFalse(ck["blocked_handoff"]["automatic_retry"])
                self.assertFalse(ck["child_completed"])
                self.assertFalse(fn(request, dict(reply, child_execution_id="EXEC-OTHER"), 409, False))

    def test_creator_source_policy_dispatch_does_not_depend_on_step_name(self):
        eid = "EXEC-SKILL-A7D85021C204E8EE"
        step = "new_documentary_read"
        req = {"kind": "CREATOR_STEP_BATCH", "execution_id": eid,
               "steps": [{"step_id": "previous_step"}]}
        reply = {"operation_code": "CREACION_PERFIL_LF", "execution_id": eid,
                 "child_execution_id": eid, "next_step": step, "child_completed": False,
                 "continuation_disposition": "CONTINUE", "cursor_source": "CANONICAL_STEP_LEDGER_READBACK",
                 "source_snapshot_input": {"execution_id": eid,
                     "policy": {"step_id": step, "mode": "REUSE_BASELINE_SOURCE"},
                     "next_action": "REUSE_PINNED_BASELINE_SOURCE",
                     "repository": "owner/repo", "baseline_commit": "a" * 40}}
        with patch.dict(os.environ, self.env, clear=True):
            m = runpy.run_path(str(SCRIPT), run_name="creator_source_policy_dispatch")
            fn = m["record_skill_creation_checkpoint"]
            with patch.object(Path, "cwd", return_value=Path(self.tmp.name)):
                self.assertTrue(fn(req, reply, 200, True))
                ck = json.loads((Path(self.tmp.name) / "profile-native-continuation.json").read_text())
                self.assertEqual(ck["owning_chat_continuation"]["next_step"], step)
                self.assertEqual(ck["owning_chat_continuation"]["snapshot_source"], "EXACT_STEP40_BASELINE_RECEIPT")
                reply["source_snapshot_input"]["baseline_commit"] = "bad"
                self.assertFalse(fn(req, reply, 200, True))

    def test_creator_harness_recovery_cursor_checkpoint_contract(self):
        # Reproduce the native Creator failure after a clean router step:
        # Edge now emits HARNESS_RECOVERY_PLAN_AND_LEDGER_READBACK, not legacy.
        import copy
        eid = "EXEC-SKILL-A7D85021C204E8EE"
        request = {"kind": "CREATOR_STEP_BATCH", "execution_id": eid,
                   "steps": [{"step_id": "router", "evidence_ref": "fixture://router",
                              "evidence_payload": {}}]}
        next_request = {"schema_version": "LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1",
                        "execution_id": eid, "steps": [{"step_id": "operational_source",
                            "evidence_ref": None, "evidence_payload": {}}]}
        reply = {"outcome": "CREATOR_STEP_BATCH_RECORDED", "operation_code": "CREACION_PERFIL_LF",
                 "execution_id": eid, "child_execution_id": eid, "steps_recorded": 1,
                 "next_step": "operational_source", "child_completed": False,
                 "continuation_disposition": "CONTINUE",
                 "cursor_source": "HARNESS_RECOVERY_PLAN_AND_LEDGER_READBACK",
                 "recovery_plan": {"schema_version": "LF_HARNESS_RECOVERY_VIEW_V1",
                     "recovery_action": "CONTINUE_SAME_EXECUTION", "cursor": "operational_source",
                     "judge_required_for_every_build": True, "approvals_transferred": False,
                     "pending_steps": [{"step_id": "operational_source", "decision": "RESUME_PENDING",
                         "execute": {"action": "profile_native_creator_step_batch_v1",
                             "mode": "BUILD_AND_SUBMIT", "step_id": "operational_source",
                             "judge_evidence_required": True, "request_label": "lf-profile-resume-governed",
                             "request": next_request}}]}}
        with patch.dict(os.environ, self.env, clear=True):
            m = runpy.run_path(str(SCRIPT), run_name="creator_harness_recovery_cursor")
            fn = m["record_skill_creation_checkpoint"]
            with patch.object(Path, "cwd", return_value=Path(self.tmp.name)):
                self.assertTrue(fn(request, reply, 200, True))
                path = Path(self.tmp.name) / "profile-native-continuation.json"
                checkpoint = json.loads(path.read_text())
                self.assertEqual(checkpoint["next_step"], "operational_source")
                self.assertEqual(checkpoint["status"], "CONTINUATION_REQUIRED_NOT_COMPLETE")
                self.assertEqual(checkpoint["recovery_plan"]["next_step"]["execute"]["request"], next_request)
                owner = checkpoint["owning_chat_continuation"]
                self.assertFalse(owner["terminal_response_allowed"])
                self.assertEqual(owner["enforcement_case"], "RECOVER_NEXT")
                self.assertIn("EJECUCIÓN CONTINUA GOBERNADA", owner["instruction"])
                self.assertIn("CONTROL ADAPTATIVO", owner["instruction"])
                self.assertIn("ACCIÓN OBLIGATORIA", owner["instruction"])
                self.assertIn("ZERO_COST_ONLY", owner["instruction"])
                for required in ("LOTE COMPLETO", "CI EN CURSO", "ALCANCE:", "SIGUIENTE CONTRATO",
                                 "no detiene trabajo independiente", "nunca PENDIENTE"):
                    self.assertIn(required, owner["instruction"])
                preventive_sections = ("PREVENCIÓN APLICABLE", "GENERALIDAD", "INTEGRACIÓN MATERIAL",
                    "REGRESIÓN SEMÁNTICA", "EVIDENCIA DE ESTADO", "APRENDIZAJE PREVENTIVO", "PERSISTENCIA MÍNIMA")
                for section in preventive_sections:
                    self.assertIn(section, owner["instruction"])
                self.assertIn("no permite elegir un objetivo por defecto", owner["instruction"])
                self.assertIn("no prueba consumo real", owner["instruction"])
                self.assertIn("No inventes reglas activas", owner["instruction"])
                for decision, mode, case in (
                    ("BUILD", "BUILD_AND_SUBMIT", "BUILD"),
                    ("RERUN_ALWAYS", "RERUN_AND_SUBMIT", "RERUN"),
                    ("REUSE_EXPECTED", "BUILD_AND_SUBMIT", "REUSE_VERIFICATION"),
                    ("REUSE_READY", "SUBMIT_REUSE_CLAIM", "REUSE_VERIFICATION"),
                ):
                    variant = copy.deepcopy(reply)
                    pending = variant["recovery_plan"]["pending_steps"][0]
                    pending["decision"] = decision
                    pending["execute"]["mode"] = mode
                    if mode == "SUBMIT_REUSE_CLAIM":
                        claim = {"source_attempt_id": 1, "build_sha256": "a"*64,
                                 "artifact_sha256": "b"*64}
                        pending["execute"]["harness_reuse_claim"] = claim
                        pending["execute"]["request"]["steps"][0]["evidence_payload"] = {"harness_reuse_claim": claim}
                    self.assertTrue(fn(request, variant, 200, True))
                    contract = json.loads(path.read_text())["owning_chat_continuation"]
                    self.assertEqual(contract["enforcement_case"], case)
                    for section in preventive_sections:
                        self.assertIn(section, contract["instruction"])
                    if case == "REUSE_VERIFICATION":
                        self.assertIn("REUSE_EXPECTED no es permiso", contract["instruction"])
                        self.assertIn("conserva artifact_sha256", contract["instruction"])
                for mutate in (
                    lambda x: x.pop("recovery_plan"),
                    lambda x: x["recovery_plan"].update(cursor="router"),
                    lambda x: x["recovery_plan"].update(approvals_transferred=True),
                    lambda x: x["recovery_plan"]["pending_steps"][0]["execute"]["request"].update(execution_id="EXEC-FOREIGN"),
                    lambda x: x["recovery_plan"]["pending_steps"][0]["execute"].update(judge_evidence_required=False),
                    lambda x: x["recovery_plan"]["pending_steps"][0]["execute"]["request"]["steps"][0].update(evidence_payload={"step_result": "PASS"}),
                ):
                    bad = copy.deepcopy(reply)
                    mutate(bad)
                    path.unlink(missing_ok=True)
                    self.assertFalse(fn(request, bad, 200, True))
                    self.assertFalse(path.exists())
                writer = copy.deepcopy(reply)
                writer["next_step"] = "github_write_SEPARATE_GOVERNED_GATE"
                writer["recovery_plan"]["cursor"] = "github_write"
                writer["recovery_plan"]["pending_steps"] = [{"step_id": "github_write",
                    "decision": "RESUME_PENDING", "execute": {"step_id": "github_write",
                    "action": "github_write_SEPARATE_GOVERNED_GATE", "mode": "SEPARATE_GOVERNED_GATE",
                    "judge_evidence_required": True, "effect_authority": False}}]
                self.assertTrue(fn(request, writer, 200, True))
                self.assertEqual(json.loads(path.read_text())["owning_chat_continuation"]["enforcement_case"], "SEPARATE_AUTHORITY")
                writer["recovery_plan"]["pending_steps"][0]["execute"]["effect_authority"] = True
                self.assertFalse(fn(request, writer, 200, True))

    def test_creator_continuation_parser_preserves_existing_execution(self):
        payload = {
            "schema_version": "LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1",
            "execution_id": "EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001",
            "steps": [{"step_id": "operational_evidence_pack_check",
                       "evidence_ref": "fixture://transport-only",
                       "evidence_payload": {"required_files": ["fixture.md"]}}],
        }
        self.event["issue"]["body"] = json.dumps(payload)
        request = self.check()
        self.assertEqual(request["kind"], "CREATOR_STEP_BATCH")
        self.assertEqual(request["execution_id"], payload["execution_id"])
        self.assertEqual(request["steps"], payload["steps"])
        self.assertNotIn("child_execution_id", request)
        payload["steps"][0]["evidence_payload"]["server_assertions"] = ["forged"]
        self.event["issue"]["body"] = json.dumps(payload)
        with self.assertRaisesRegex(ValueError, "CREATOR_STEP_BATCH_ITEM_UNSAFE"):
            self.check()

    def test_creator_readback_consumes_one_native_call(self):
        for modular in (False, True):
            with self.subTest(modular=modular):
                self.assert_creator_readback(modular)

    def assert_creator_readback(self, modular):
        execution_id = "EXEC-NATIVE-CREATOR-FIXTURE-005"
        readback = {
            "schema_version": "LF_COMPONENT_READBACK_V1",
            "authority_execution_id": execution_id,
            "query": {"mode": "PINNED", "execution_id": execution_id, "components": [],
                      "include": ["PINNED_REVISION", "CHECKPOINT"]},
        }
        if modular:
            readback["modular_context"] = {"stage": {"step_id": "init_execution"}}
        self.event["issue"]["body"] = json.dumps({
            "schema_version": "LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1",
            "execution_id": execution_id, "component_readback": readback,
        })
        request = self.check()
        self.assertEqual(request["kind"], "CREATOR_COMPONENT_READBACK")
        self.assertEqual(request["component_readback"], readback)
        with patch.dict(os.environ, self.env, clear=True):
            module = runpy.run_path(str(SCRIPT), run_name="creator_component_readback")
            calls = []

            def edge(url, body, headers):
                calls.append((body, headers))
                self.assertEqual(body, {"action": "profile_native_creator_step_batch_v1",
                                        "execution_id": execution_id, "component_readback": readback})
                self.assertIsNone(module["transport_preflight_fault"](body))
                return 200, {"outcome": "COMPONENT_READBACK_READY", "execution_id": execution_id,
                             "component_readback": {"mode": "PINNED", "checkpoint": {"seq": "0"}},
                             **({"modular_context": {"stage": {"state": "PRESENT"}}} if modular else {}),
                             "transport": {"database_queries": 2 if modular else 3, "projection_rpcs": 1,
                                           "context_bytes": 55, "additional_model_calls": 0},
                             "write_executed": False}

            with (
                patch.dict(module["main"].__globals__, {"call_json": edge, "oidc": lambda: "fixture-token"}),
                patch.object(Path, "cwd", return_value=Path(self.tmp.name)),
            ):
                self.assertEqual(module["main"](request), 0)
                self.assertEqual(len(calls), 1)
                result = json.loads((Path(self.tmp.name) / "profile-native-continuation.json").read_text())
                self.assertTrue(result["verified"])
                self.assertGreaterEqual(result["transport_ms"], 0)
                self.assertEqual(result["reply"]["component_readback"]["checkpoint"]["seq"], "0")

    def test_creator_readback_rejects_mixed_inputs(self):
        base = {"schema_version": "LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1",
                "execution_id": "EXEC-NATIVE-CREATOR-FIXTURE-005",
                "component_readback": {"schema_version": "LF_COMPONENT_READBACK_V1"}}
        for extra in ("steps", "phase4_checkpoint", "continuation_batches"):
            self.event["issue"]["body"] = json.dumps({**base, extra: []})
            with self.subTest(extra=extra), self.assertRaisesRegex(ValueError, "CREATOR_COMPONENT_READBACK_INPUT_INVALID"):
                self.check()

    def test_creator_phase4_checkpoint_uses_existing_transport_preflight(self):
        execution_id = "EXEC-NATIVE-CREATOR-FIXTURE-005"
        checkpoint = {"mode": "READ", "plan_sha256": "a"*64,
                      "candidate_tree": "b"*40, "commit_sha": "c"*40}
        for value in (checkpoint, {**checkpoint, "mode": "APPEND", "batch_index": 1,
                                   "rows": [{"task_id": "compatibility.authority"}],
                                   "tasks": [{"task_id": "compatibility.authority"}]}):
            self.event["issue"]["body"] = json.dumps({
                "schema_version": "LF_CREATOR_PHASE4_CHECKPOINT_REQUEST_V1",
                "execution_id": execution_id, "checkpoint": value})
            self.assertEqual(self.check(), {"kind": "CREATOR_PHASE4_CHECKPOINT",
                                           "execution_id": execution_id, "checkpoint": value})
            with patch.dict(os.environ, self.env, clear=True):
                module = runpy.run_path(str(SCRIPT), run_name="creator_phase4_transport")
                payload = {"action": "profile_native_creator_step_batch_v1",
                           "execution_id": execution_id, "phase4_checkpoint": value}
                fault = module["transport_preflight_fault"]
                self.assertIsNone(fault(payload))
                self.assertEqual(fault({**payload, "steps": []}), "phase4_checkpoint")
                self.assertEqual(fault({**payload, "context_read": {}}), "context_read")
                self.assertEqual(fault({**payload, "phase4_checkpoint": {}}), "phase4_checkpoint")
                self.assertEqual(fault({**payload, "execution_id": ""}), "execution_id")
                self.assertEqual(fault({"action": payload["action"], "execution_id": execution_id}), "steps")

    def test_creator_context_read_uses_the_same_native_call(self):
        execution_id = "EXEC-NATIVE-CREATOR-FIXTURE-005"
        context = {"for_step_id": "canonical_design", "source_step_ids": ["intake", "classification"]}
        self.event["issue"]["body"] = json.dumps({"schema_version": "LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1",
                                                  "execution_id": execution_id, "context_read": context})
        request = self.check()
        self.assertEqual(request["kind"], "CREATOR_CONTEXT_READ")
        with patch.dict(os.environ, self.env, clear=True):
            module = runpy.run_path(str(SCRIPT), run_name="creator_context_read")
            calls = []

            def edge(url, body, headers):
                calls.append(body)
                self.assertEqual(body, {"action": "profile_native_creator_step_batch_v1",
                                        "execution_id": execution_id, "context_read": context})
                self.assertIsNone(module["transport_preflight_fault"](body))
                return 200, {"outcome": "CREATOR_CONTEXT_READ_READY", "execution_id": execution_id,
                             "context_read": {"schema_version": "LF_HARNESS_CONTEXT_READ_V1", "status": "OK"},
                             "write_executed": False, "additional_model_calls": 0}

            with (
                patch.dict(module["main"].__globals__, {"call_json": edge, "oidc": lambda: "fixture-token"}),
                patch.object(Path, "cwd", return_value=Path(self.tmp.name)),
            ):
                self.assertEqual(module["main"](request), 0)
                self.assertEqual(len(calls), 1)
                result = json.loads((Path(self.tmp.name) / "profile-native-continuation.json").read_text())
                self.assertTrue(result["verified"])
        for bad in ({**context, "steps": []}, {"for_step_id": "x"}):
            self.event["issue"]["body"] = json.dumps({"schema_version": "LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1",
                                                      "execution_id": execution_id, "context_read": bad})
            with self.subTest(bad=bad), self.assertRaisesRegex(ValueError, "CREATOR_CONTEXT_READ_INPUT_INVALID"):
                self.check()


    def _mock_operation_plan(self, profile_code):
        # Transport-only fixture; DB resolution is independently tested in PG.
        return {
            "status": "READY", "operation_code": "EJECUCION_PERFIL_LF",
            "profile_code": profile_code,
            "steps": [{"step_order": i * 10, "step_id": "fixture_step_" + str(i)}
                      for i in range(11)],
            "skills": [],
        }

    def test_same_profile_preserves_request_business_in_both_lanes(self):
        for mode in ("GPT_NATIVE", "CLAUDE_NATIVE"):
            for business in ("LF", "SALY", "FUTURE_TEST", None, "", " ", 3, ["LF"]):
                with self.subTest(mode=mode, business=business):
                    text = f"Revisar la navegación del portal de {business}"
                    stage = {"schema_version": "LF_ROUTER_STAGE1_V2", "texto_original": text,
                             "negocio_codigo": business, "downstream_execution_allowed": False}
                    self.event["issue"]["body"] = json.dumps({
                        "schema_version": "LF_PROFILE_RUN_FROM_PHRASE_V1",
                        "request_text": text, "executor_mode": mode, "stage1_decision": stage,
                        "profile_semantic_decision": {"decision": "SELECTED",
                            "selected_profile_code": "PERFIL-UI-ARCHITECT"}})
                    if isinstance(business, str) and business.strip():
                        self.assertEqual(self.check()["stage1_decision"], stage)
                    else:
                        with self.assertRaisesRegex(ValueError, "PROFILE_PHRASE_SEMANTIC_INVALID"):
                            self.check()

    def test_native_phrase_issue_parser_preserves_text_no_gate2(self):
        literal = ("Probar la carga masiva B2B (pantalla B2B-CARGA-002, "
                   "wizard de nueva carga; relacionadas B2B-CARGA-001 y "
                   "B2B-CARGA-007) entrando por el Router ACT-0001")
        stage1 = {
          "schema_version":"LF_ROUTER_STAGE1_V2",
          "texto_original":literal,"es_operacion":True,"ambiguo":False,
          "respuesta_directa":False,"sujeto":"carga masiva B2B",
          "accion":"ejecutar perfil sobre B2B-CARGA-002",
          "formas_busqueda":["carga masiva B2B","wizard de nueva carga","B2B-CARGA-002"],
          "alternativas":[],"correcciones":[],
          "downstream_execution_allowed":False,
          "canal_candidato":"PRODUCTO","negocio_codigo":"LF",
          "razon_seleccion":"alcance y aceptación de nueva carga",
          "alcance":{"target_type":"PANTALLA","target_hint":"B2B-CARGA-002",
                     "resolution_status":"UNRESOLVED"},
        }
        semantic = {"decision":"SELECTED",
          "selected_profile_code":"PERFIL-PRODUCT-DIRECTOR-LF",
          "ambiguous_profile_codes":[],"material_ambiguities":[],
          "reason":"La tarea es de producto y requiere criterios de aceptación",
          "evidence_refs":[{"kind":"ACTIVATION",
            "profile_code":"PERFIL-PRODUCT-DIRECTOR-LF",
            "source_section":"Activation triggers"},
            {"kind":"PURPOSE","profile_code":"PERFIL-PRODUCT-DIRECTOR-LF",
             "source_section":"Purpose"}]}
        request={"schema_version":"LF_PROFILE_RUN_FROM_PHRASE_V1",
          "request_text":literal,"stage1_decision":stage1,
          "profile_semantic_decision":semantic,"executor_mode":"GPT_NATIVE"}
        self.event["issue"]["body"] = json.dumps(request,ensure_ascii=False)
        read=self.check()
        self.assertEqual(read["kind"],"PHRASE_BEGIN")
        self.assertEqual(read["request_text"],literal)
        self.assertEqual(read["stage1_decision"],stage1)
        self.assertNotIn("router_context",read)
        # No invented Gate2 allowed at input boundary.
        request["router_context"]={"status":"GATE2_DERIVED_PENDING_GOVERNED_ADMISSION"}
        self.event["issue"]["body"]=json.dumps(request)
        with self.assertRaisesRegex(ValueError,"PROFILE_PHRASE_SCHEMA_INVALID"):
            self.check()
        request.pop("router_context")
        request["stage1_decision"]["texto_original"]="Different owner sentence"
        self.event["issue"]["body"]=json.dumps(request)
        with self.assertRaisesRegex(ValueError,"PROFILE_PHRASE_SEMANTIC_INVALID"):
            self.check()

    def test_native_phrase_begin_routes_oidc_then_fails_closed_before_source(self):
        literal = "Probar la carga masiva B2B B2B-CARGA-002"
        request={"schema_version":"LF_PROFILE_RUN_FROM_PHRASE_V1",
          "request_text":literal,"executor_mode":"GPT_NATIVE",
          "stage1_decision":{
            "schema_version":"LF_ROUTER_STAGE1_V2","texto_original":literal,
            "negocio_codigo":"LF","downstream_execution_allowed":False},
          "profile_semantic_decision":{
            "decision":"SELECTED","selected_profile_code":"PERFIL-PRODUCT-DIRECTOR-LF"}}
        self.event["issue"]["body"]=json.dumps(request)
        self.event_path.write_text(json.dumps(self.event))
        calls=[]
        execution_id="EXEC-PROFILE-GATE2-"+"F"*24
        def fake(_url,body,_headers):
            calls.append(body.copy())
            if body["action"]=="profile_native_begin_from_phrase_v1":
                self.assertEqual(body["request_text"],literal)
                self.assertNotIn("router_context",body)
                return 200,{"outcome":"NATIVE_EXECUTION_READY","result":{
                  "status":"NATIVE_EXECUTION_READY",
                  "execution_id":execution_id,
                  "profile_code":"PERFIL-PRODUCT-DIRECTOR-LF"}}
            if body["action"]=="profile_native_source_bind_v1":
                return 409,{"outcome":"BLOCKED","code":"SOURCE_BIND_EXPECTED_FIXTURE"}
            raise AssertionError("no further step without source")
        env={**self.env,"GITHUB_SHA":"a"*40,"GITHUB_RUN_ID":"123"}
        with patch.dict(os.environ,env,clear=True):
            runner=runpy.run_path(str(SCRIPT),run_name="phrase_issue_test")["main"]
            with patch.dict(runner.__globals__,{"oidc":lambda:"test-oidc",
                  "call_json":fake}):
                self.assertEqual(runner(),1)
        self.assertEqual([x["action"] for x in calls],[
          "profile_native_begin_from_phrase_v1","profile_native_source_bind_v1"
        ])

    def _blocked_ig_edge_reply(self):
        execution_id = "EXEC-PROFILE-GATE2-" + "A" * 24
        profile_code = "PERFIL-PRODUCT-DIRECTOR-LF"
        return execution_id, profile_code, {
            "outcome": "BLOCKED",
            "phase": "BLOCKED",
            "code": "BLOCK_PROFILE_INPUT_GOVERNANCE",
            "execution_id": execution_id,
            "profile_code": profile_code,
            "result": {
                "execution_id": execution_id,
                "status": "BLOCKED",
                "blocking_code": "BLOCK_PROFILE_INPUT_GOVERNANCE",
                "input_validate": {
                    "status": "BLOCKED",
                    "blocking_code": "BLOCK_PROFILE_INPUT_GOVERNANCE",
                    "input_governance": {
                        "applicable": True,
                        "status": "BLOCKED",
                        "decision": "BLOCKED",
                        "continuation_allowed": False,
                        "profile_code": profile_code,
                        "pantalla_id": 51,
                        "consumer": "CONTEXT_PACK",
                        "governance_result": {
                            "status": "BLOCKED",
                            "consumer": "CONTEXT_PACK",
                            "pantalla_id": 51,
                            "run_id": 949,
                            "output_sha256": "a" * 64,
                            "raw_sensitive_data": {
                                "service_role_key": "SECRET_NEVER_ARTIFACT",
                                "original_producer_json": "PRIVATE_RAW_NEVER_ARTIFACT",
                            },
                        },
                    },
                },
            },
        }

    def test_semantic_skill_resume_payload_requires_one_bounded_decision(self):
        execution_id = "EXEC-PROFILE-GATE2-" + "A" * 24
        decision = {"selected_skill_code": "FICTICIA_SEMANTICA",
                    "reason": "source-bound", "evidence_refs": ["fixture://source/a"],
                    "descriptor_revision": "fixture-sem-1",
                    "review_mode": "CURRENT_CONTEXT_REVIEW"}
        self.event["issue"]["body"] = json.dumps({
            "schema_version": SCHEMA, "execution_id": execution_id,
            "skill_semantic_decision": decision,
        })
        self.assertEqual(self.check(), {
            "kind": "SKILL_SEMANTIC_CONTINUATION",
            "execution_id": execution_id,
            "skill_semantic_decision": decision,
        })
        screen = {"decision":"SELECTED","selected_screen_code":"B2B-CARGA-002",
                  "ambiguous_screen_codes":[],"material_ambiguities":[],
                  "reason":"Literal matches screen and wizard name against three current candidates",
                  "evidence_refs":[{"screen_code":"B2B-CARGA-002","evidence_field":"match"}]}
        self.event["issue"]["body"] = json.dumps({
            "schema_version": SCHEMA, "execution_id": execution_id,
            "skill_semantic_decision": decision,
            "screen_selection_draft": screen,
        })
        self.assertEqual(self.check(), {
            "kind": "SKILL_SEMANTIC_CONTINUATION",
            "execution_id": execution_id,
            "skill_semantic_decision": decision,
            "screen_selection_draft": screen,
        })
        for forbidden in ("schema_version","request_sha256","catalog_sha256",
                          "semantic_receipt_sha256","effect_authority","operation_code"):
            self.event["issue"]["body"] = json.dumps({
                "schema_version": SCHEMA, "execution_id": execution_id,
                "skill_semantic_decision": decision,
                "screen_selection_draft": {**screen,forbidden:"FORGED"},
            })
            with self.assertRaisesRegex(ValueError,"PROFILE_GOVERNED_SKILL_SEMANTIC_SELECTION_INVALID"):
                self.check()
        self.event["issue"]["body"] = json.dumps({
            "schema_version": SCHEMA, "execution_id": execution_id,
            "skill_semantic_decision": decision, "profile_output": {"forged": True},
        })
        with self.assertRaisesRegex(ValueError, "PROFILE_GOVERNED_SKILL_SEMANTIC_SELECTION_INVALID"):
            self.check()

    def test_native_optional_skill_absence_continues_same_run_to_model(self):
        execution_id = "EXEC-PROFILE-GATE2-" + "A" * 24
        self.event["issue"]["body"] = json.dumps({
            "schema_version": SCHEMA, "execution_id": execution_id,
        })
        self.event_path.write_text(json.dumps(self.event), encoding="utf-8")
        skill = Path(self.tmp.name) / "profiles" / "test_profile" / "SKILL.md"
        skill.parent.mkdir(parents=True)
        skill.write_text("# current governed test profile\n", encoding="utf-8")
        calls = []
        def fake_call(_url, body, _headers):
            calls.append(body.copy())
            if body["action"] == "profile_native_source_bind_v1":
                return 200, {
                    "outcome": "SOURCE_BINDING_REQUIRED",
                    "execution_id": execution_id,
                    "profile_code": "PERFIL-TEST",
                    "source_revision_required": "a" * 40,
                    "target_repo": self.env["GITHUB_REPOSITORY"],
                    "target_path": "profiles/test_profile/SKILL.md",
                    "operation_plan": {
                        "status":"READY","operation_code":"EJECUCION_PERFIL_LF",
                        "profile_code":"PERFIL-TEST",
                        "steps":[{"step_order":i,"step_id":"test_step_"+str(i)} for i in range(11)],
                        "skills":[],"content_findings":[{
                            "finding_code":"SKILL_SEMANTIC_SELECTION_NOT_SUBMITTED",
                            "continuation_allowed":True}],
                    },
                }
            if body["action"] == "profile_native_continue_v1":
                return 200, {"outcome":"CONTINUATION_REQUIRED",
                    "phase":"NATIVE_MODEL_INPUT_READY","execution_id":execution_id}
            raise AssertionError("Unexpected request action: "+body["action"])
        env = {**self.env, "GITHUB_SHA": "a" * 40}
        with patch.dict(os.environ, env, clear=True), patch("pathlib.Path.cwd", return_value=Path(self.tmp.name)):
            main = runpy.run_path(str(SCRIPT), run_name="native_optional_omission_test")["main"]
            with patch.dict(main.__globals__, {"oidc": lambda: "opaque-oidc", "call_json": fake_call}):
                self.assertEqual(main(), 1)
        self.assertEqual([x["action"] for x in calls],
                         ["profile_native_source_bind_v1", "profile_native_continue_v1"])
        checkpoint = json.loads((Path(self.tmp.name) / "profile-native-continuation.json").read_text())
        self.assertEqual(checkpoint["next_step"], "execute_profile")
        self.assertEqual(checkpoint["execution_id"], execution_id)
        self.assertFalse(checkpoint["last_run_completed"])

    def test_readonly_ig_blocked_ticket_continues_only_after_step40_readback(self):
        """Generic policy-selected runtime ticket; never let a worker 409 alone bypass Step40."""
        from datetime import datetime, timezone, timedelta
        execution_id = "EXEC-PROFILE-GATE2-" + "A" * 24
        profile_code = "PERFIL-PRODUCT-DIRECTOR-LF"
        skill_code = "INPUT_GOVERNANCE_CONTEXT_PACK"
        expiry = (datetime.now(timezone.utc)+timedelta(minutes=3)).isoformat()
        self.event["issue"]["body"] = json.dumps({
            "schema_version": SCHEMA, "execution_id": execution_id})
        self.event_path.write_text(json.dumps(self.event), encoding="utf-8")
        p = Path(self.tmp.name) / "profiles" / "test_profile" / "SKILL.md"
        p.parent.mkdir(parents=True)
        p.write_text("# profile test source\n", encoding="utf-8")
        calls = []
        def fake_call(_url, data, headers):
            calls.append((data.copy(), headers.copy()))
            if data["action"] == "profile_native_source_bind_v1":
                return 200, {"outcome": "SOURCE_BINDING_REQUIRED",
                    "execution_id": execution_id, "profile_code": profile_code,
                    "source_revision_required": "a" * 40,
                    "target_repo": "test-owner/test-repo",
                    "target_path": "profiles/test_profile/SKILL.md",
                    "operation_plan": self._mock_operation_plan(profile_code)}
            if data["action"] == "profile_skill_runtime_v1":
                self.assertEqual(data["skill_code"],skill_code)
                return 409, {"outcome":"BLOCKED",
                    "code":"SKILL_RUNTIME_BLOCKED_AS_FINDING",
                    "terminal_status":"BLOCKED",
                    "execution_id":execution_id,
                    "skill_code":skill_code,"pantalla_id":51,
                    "result":{"result":{"status":"BLOCKED","consumer":"CONTEXT_PACK",
                        "pantalla_id":51,"run_id":951,
                        "remediation_state":"INTERNAL_REMEDIATION_REQUIRED",
                        "owner_interruption_required":False,
                        "promotion_authorized":False,
                        "production_authorized":False,
                        "execution_mode":"REUSE_COMPLETED_CURRENT_RUN",
                        "output_sha256":"5"*64,
                        "predecision_crosscheck":{
                            "status":"CANONICAL_READBACK_ONLY","run_id":951,
                            "deterministic_finding_count":3}}}}
            if data["action"] == "profile_native_continue_v1":
                if sum(k[0]["action"] == "profile_native_continue_v1" for k in calls) == 1:
                    return 200, {"outcome":"CONTINUATION_REQUIRED",
                        "phase":"SKILL_RUNTIME_REQUIRED",
                        "result":{
                            "skill_code":skill_code,
                            "input_governance_runtime_request":{
                                "transport":"DIRECT_EDGE_INVOCATION",
                                "queue_required":False,"polling_required":False,
                                "ticket_expires_at":expiry,
                                "request_headers":{"X-LF-Profile-Runtime-Ticket":"fixture-ticket"},
                                "request_body":{"action":"profile_skill_runtime_v1",
                                                "execution_id":execution_id,
                                                "skill_code":skill_code,"pantalla_id":51}}}}
                return 200, {"outcome":"CONTINUATION_REQUIRED",
                    "phase":"NATIVE_MODEL_INPUT_READY",
                    "execution_id":execution_id,"profile_code":profile_code,
                    "result":{"execution_write_mode":"READ_ONLY",
                        "skill_findings":[{"skill_code":skill_code,
                            "status":"SKILL_FAILED_AS_FINDING"}],
                        "input_governance":{"status":"BLOCKED",
                            "analysis_scope":"READ_ONLY_WITH_IG_FINDINGS",
                            "governance_result":{"run_id":951,
                                "output_sha256":"5"*64,
                                "predecision_crosscheck":{
                                    "deterministic_finding_count":3}}}}}
            raise AssertionError("unrecognized mocked Edge action")
        env = {**self.env,"GITHUB_SHA":"a"*40,"GITHUB_RUN_ID":"42"}
        with patch.dict(os.environ,env,clear=True), patch("pathlib.Path.cwd",return_value=Path(self.tmp.name)):
            main = runpy.run_path(str(SCRIPT),run_name="read_only_ticket_test")["main"]
            with patch.dict(main.__globals__, {"oidc":lambda:"opaque-oidc",
                                                  "call_json":fake_call}):
                self.assertEqual(main(),1)
        steps=[x[0]["action"] for x in calls]
        self.assertEqual(steps,["profile_native_source_bind_v1",
                                "profile_native_continue_v1",
                                "profile_skill_runtime_v1",
                                "profile_native_continue_v1"])
        checkpoint=json.loads((Path(self.tmp.name)/"profile-native-continuation.json").read_text())
        self.assertEqual(checkpoint["execution_id"],execution_id)
        self.assertEqual(checkpoint["next_step"],"execute_profile")
        self.assertFalse(checkpoint["last_run_completed"])

    def test_native_profile_single_resume_automatically_chains_50_60_70_80(self):
        """One Issue carries native RAW+V3; mock only transport, never claim live SQL."""
        import hashlib
        execution_id = "EXEC-PROFILE-GATE2-" + "A" * 24
        profile_code = "PERFIL-TEST"
        native_raw = {"result": "fixture-native-output"}
        review = {"verdict": "PASS_REVIEWED_CURRENT_CONTEXT"}
        self.event["issue"]["body"] = json.dumps({
            "schema_version": SCHEMA, "execution_id": execution_id,
            "profile_output": native_raw, "semantic_judge_review": review,
        })
        self.event_path.write_text(json.dumps(self.event), encoding="utf-8")
        self.assertEqual(self.check()[2:], (native_raw, review))
        path = Path(self.tmp.name) / "profiles" / "test_profile" / "SKILL.md"
        path.parent.mkdir(parents=True)
        path.write_text("# Test native source\\n", encoding="utf-8")
        steps = []
        def fake_call(_url, body, _headers):
            steps.append((body["action"], body.copy()))
            if body["action"] == "profile_native_source_bind_v1":
                return 200, {
                    "outcome": "SOURCE_BINDING_REQUIRED", "execution_id": execution_id,
                    "source_revision_required": "a" * 40, "target_repo": "test-owner/test-repo",
                    "target_path": "profiles/test_profile/SKILL.md", "profile_code": profile_code, "operation_plan": self._mock_operation_plan(profile_code),
                }
            if "profile_output" in body:
                return 200, {"phase": "SEMANTIC_JUDGE_REQUIRED", "profile_code": profile_code}
            if "semantic_judge_result" in body:
                return 200, {"phase": "PROFILE_EXECUTION_COMPLETED", "profile_code": profile_code}
            return 200, {"phase": "NATIVE_MODEL_INPUT_READY", "profile_code": profile_code}
        import sys
        env = {**self.env, "GITHUB_SHA": "a" * 40, "GITHUB_RUN_ID": "12345"}
        # runpy does not add SCRIPT.parent to sys.path as executing the script does.
        # Reproduce the real CLI import boundary, without mocking the Step70 validator.
        with (patch.dict(os.environ, env, clear=True),
              patch("pathlib.Path.cwd", return_value=Path(self.tmp.name)),
              patch.object(sys, "path", [str(SCRIPT.parent), *sys.path])):
            module = runpy.run_path(str(SCRIPT), run_name="same_run_test")
            main = module["main"]
            with patch.dict(main.__globals__, {
                "oidc": lambda: "fake-oidc-not-sent", "call_json": fake_call,
                "run_bound_validator": lambda *_: (
                    {"schema": "PROFILE_OUTPUT_VALIDATION_RESULT_V1"}, "actions://raw", "actions://validator"),
                "validate_independent_semantic_review": lambda _: None,
                "build_semantic_receipt": lambda _: {"status": "PASS", "verdict": review["verdict"]},
            }):
                self.assertEqual(main(), 0)
        self.assertEqual([a for a, _ in steps], [
            "profile_native_source_bind_v1", "profile_native_continue_v1",
            "profile_native_continue_v1", "profile_native_continue_v1",
        ])
        self.assertEqual(steps[2][1]["profile_output"], native_raw)
        self.assertEqual(steps[3][1]["semantic_judge_result"]["verdict"], review["verdict"])
        self.assertEqual({body["execution_id"] for _, body in steps}, {execution_id})
        self.assertTrue((Path(self.tmp.name) / "profile-semantic-judge.json").is_file())

    def test_blocked_ig_records_only_bound_hash_receipt_and_remains_nonpass(self):
        execution_id, profile_code, response = self._blocked_ig_edge_reply()
        with patch("pathlib.Path.cwd", return_value=Path(self.tmp.name)):
            self.assertTrue(self.blocked_ig_receipt(409, response, execution_id, profile_code))
        output = Path(self.tmp.name) / "profile-native-continuation.json"
        self.assertTrue(output.is_file())
        raw = output.read_text(encoding="utf-8")
        artifact = json.loads(raw)
        self.assertEqual(artifact["schema_version"], "LF_PROFILE_NATIVE_IG_BLOCKED_EVIDENCE_V1")
        self.assertEqual(artifact["execution_id"], execution_id)
        self.assertEqual(artifact["profile_code"], profile_code)
        self.assertEqual(artifact["status"], "BLOCKED_NOT_COMPLETE")
        self.assertEqual(artifact["governance_run_id"], 949)
        self.assertEqual(artifact["governance_declared_output_sha256"], "a" * 64)
        self.assertRegex(artifact["edge_response_canonical_sha256"], r"^[0-9a-f]{64}$")
        self.assertRegex(artifact["governance_result_canonical_sha256"], r"^[0-9a-f]{64}$")
        self.assertFalse(artifact["last_run_completed"])
        self.assertFalse(artifact["continuation_allowed"])
        self.assertFalse(artifact["pass_claimed"])
        self.assertFalse(artifact["raw_payload_persisted"])
        self.assertNotIn("SECRET_NEVER_ARTIFACT", raw)
        self.assertNotIn("PRIVATE_RAW_NEVER_ARTIFACT", raw)
        self.assertNotIn('"governance_result":', raw)

    def test_main_409_from_governed_edge_writes_evidence_and_never_continues(self):
        execution_id, profile_code, blocked = self._blocked_ig_edge_reply()
        source_file = Path(self.tmp.name) / "profiles" / "product_director_lf" / "SKILL.md"
        source_file.parent.mkdir(parents=True)
        source_file.write_text("# Profile source fixture\n", encoding="utf-8")
        self.event_path.write_text(json.dumps(self.event), encoding="utf-8")
        # The test executes the same main() branch as GitHub Actions but never
        # requests a real OIDC token or calls Supabase.
        with patch.dict(os.environ, {**self.env, "GITHUB_SHA": "a" * 40},
                        clear=True), patch("pathlib.Path.cwd",
                                           return_value=Path(self.tmp.name)):
            module = runpy.run_path(str(SCRIPT), run_name="ig_blocked_bridge_test")
            calls = []
            def fake_call(url, body, headers):
                calls.append(body["action"])
                if body["action"] == "profile_native_source_bind_v1":
                    return 200, {
                        "outcome": "SOURCE_BINDING_REQUIRED",
                        "execution_id": execution_id,
                        "source_revision_required": "a" * 40,
                        "target_repo": "test-owner/test-repo",
                        "target_path": "profiles/product_director_lf/SKILL.md",
                        "profile_code": profile_code, "operation_plan": self._mock_operation_plan(profile_code),
                    }
                return 409, blocked
            # Issue request references the same execution, not a new BEGIN.
            self.event["issue"]["body"] = json.dumps({
                "schema_version": SCHEMA,
                "execution_id": execution_id,
            })
            self.event_path.write_text(json.dumps(self.event), encoding="utf-8")
            main = module["main"]
            with patch.dict(main.__globals__,
                            {"oidc": lambda: "test-token", "call_json": fake_call}):
                self.assertEqual(main(), 1)
        self.assertEqual(calls, [
            "profile_native_source_bind_v1", "profile_native_continue_v1",
        ])
        receipt_path = Path(self.tmp.name) / "profile-native-continuation.json"
        self.assertTrue(receipt_path.is_file())
        receipt = json.loads(receipt_path.read_text())
        self.assertEqual(receipt["execution_id"], execution_id)
        self.assertEqual(receipt["status"], "BLOCKED_NOT_COMPLETE")
        self.assertFalse(receipt["pass_claimed"])
        self.assertNotIn("SECRET_NEVER_ARTIFACT", receipt_path.read_text())

    def test_blocked_ig_canonical_receipt_digest_detects_body_changes(self):
        execution_id, profile_code, response = self._blocked_ig_edge_reply()
        with patch("pathlib.Path.cwd", return_value=Path(self.tmp.name)):
            self.assertTrue(self.blocked_ig_receipt(409, response, execution_id, profile_code))
            original = json.loads((Path(self.tmp.name) / "profile-native-continuation.json").read_text())
            response["result"]["input_validate"]["input_governance"]["governance_result"]["run_id"] = 950
            self.assertTrue(self.blocked_ig_receipt(409, response, execution_id, profile_code))
            updated = json.loads((Path(self.tmp.name) / "profile-native-continuation.json").read_text())
        self.assertNotEqual(original["governance_result_canonical_sha256"],
                            updated["governance_result_canonical_sha256"])
        self.assertNotEqual(original["edge_response_canonical_sha256"],
                            updated["edge_response_canonical_sha256"])

    def test_blocked_ig_fails_closed_on_unrelated_or_untrusted_responses(self):
        execution_id, profile_code, response = self._blocked_ig_edge_reply()
        invalid = []
        invalid.append((200, response))
        for mutate in [
            lambda x: x.update(execution_id="EXEC-PROFILE-GATE2-" + "B" * 24),
            lambda x: x["result"].update(execution_id="EXEC-PROFILE-GATE2-" + "B" * 24),
            lambda x: x.update(profile_code="PERFIL-OTHER"),
            lambda x: x.update(code="UNRELATED_409"),
            lambda x: x["result"].update(status="READY"),
            lambda x: x["result"]["input_validate"].update(status="READY"),
            lambda x: x["result"]["input_validate"]["input_governance"].update(
                continuation_allowed=True),
            lambda x: x["result"]["input_validate"]["input_governance"].update(
                consumer="STORY_CREATOR"),
            lambda x: x["result"]["input_validate"]["input_governance"].update(
                pantalla_id=52),
            lambda x: x["result"]["input_validate"]["input_governance"][
                "governance_result"].update(status="READY"),
            lambda x: x["result"]["input_validate"]["input_governance"][
                "governance_result"].update(output_sha256="INVALID"),
            lambda x: x["result"]["input_validate"]["input_governance"].pop(
                "governance_result"),
        ]:
            copy = json.loads(json.dumps(response))
            mutate(copy)
            invalid.append((409, copy))
        with patch("pathlib.Path.cwd", return_value=Path(self.tmp.name)):
            for code, bad in invalid:
                with self.subTest(code=code, invalid=bad):
                    self.assertFalse(self.blocked_ig_receipt(
                        code, bad, execution_id, profile_code))
                    self.assertFalse((Path(self.tmp.name) /
                                      "profile-native-continuation.json").exists())

    def test_reparador_v06_manifest_is_separate_from_raw_and_sha_bound(self):
        profile = "profiles/systemic_root_cause_repair_lf/SKILL.md"
        manifest = {"manifest_version": "SRCR_EVIDENCE_MANIFEST_V1",
                    "bundle_id": "evidence-current-case",
                    "evidence": [{"evidence_id": "EV-CURRENT",
                                  "source_locator": "supabase://public/lf_operation_execution/EXAMPLE",
                                  "state": "CURRENT"}]}
        candidate = {"status": "NEEDS_MORE_EVIDENCE", "profile_pack_id": "SYSTEMIC_ROOT_CAUSE_REPAIR_LF_V0_6"}
        envelope = {"candidate": candidate, "evidence_manifest": manifest}
        self.event["issue"]["body"] = json.dumps({
            "schema_version": SCHEMA, "execution_id": "EXEC-PROFILE-GATE2-EXAMPLE",
            "profile_output": envelope})
        self.assertEqual(self.check()[2], envelope)
        actual, source = self.unwrap_profile_native_evidence(profile, envelope)
        self.assertEqual(actual, candidate)
        self.assertEqual(source, manifest)
        packet = {"schema": "PROFILE_OUTPUT_VALIDATION_BINDING_V1"}
        import hashlib
        root = Path(self.tmp.name)
        self.attach_bound_evidence_manifest(root, packet, source)
        stored = root / packet["evidence_manifest_ref"]
        self.assertEqual(stored.name, "profile-native-evidence-manifest.json")
        self.assertEqual(packet["evidence_manifest_sha256"], hashlib.sha256(stored.read_bytes()).hexdigest())
        self.assertEqual(json.loads(stored.read_text()), manifest)

    def test_srcr_ready_manifest_readback_reuses_only_bound_sources(self):
        import hashlib
        verifier = self.get_request.__globals__["srcr_ready_readback"]
        run = "EXEC-PROFILE-GATE2-EXAMPLE"
        path = "profiles/systemic_root_cause_repair_lf/SKILL.md"
        source = dict(execution_id=run, target_repo="test-owner/test-repo",
                      source_revision_required="a"*40, target_path=path)
        blob = b"exact pinned source"
        uri = f"github://test-owner/test-repo@{'a'*40}/{path}"
        e_ref = f"supabase://public.lf_operation_execution/{run}#manifest"
        projection = dict(schema="LF_ADMITTED_PROFILE_MANIFEST_V1", consumer_execution_id=run)
        bridge = dict(execution_id=run, reviewed_execution_evidence={e_ref: projection})
        def row(ref, data):
            return dict(state="CURRENT", source_locator=ref,
                        digest="sha256:"+hashlib.sha256(data).hexdigest())
        good = row(uri, blob)
        owned = row(e_ref, json.dumps(projection, ensure_ascii=False, sort_keys=True).encode())
        ready = dict(status="SYSTEMIC_REPAIR_SPEC", profile_pack_id="SYSTEMIC_ROOT_CAUSE_REPAIR_LF_V0_6")
        def verify(rows, bridge_arg=bridge):
            return verifier(ready, {"evidence": rows}, run, source, blob, bridge_arg)
        self.assertIsNone(verify([good, owned]))
        fake = row(uri+"/missing", blob)
        stale = row(uri.replace("a"*40, "b"*40), blob)
        tampered = row(uri, b"forged")
        with self.assertRaisesRegex(ValueError, "SRCR_EVIDENCE_READBACK_REQUIRED") as err:
            verify([fake, stale, tampered, owned], {**bridge, "execution_id": "FOREIGN"})
        failures = json.loads(str(err.exception).split(":", 1)[1])
        self.assertEqual([f["code"] for f in failures],
                         ["SRCR_REFERENCE_UNRESOLVED", "SRCR_REFERENCE_UNRESOLVED",
                          "SRCR_REFERENCE_DIGEST_MISMATCH", "SRCR_REFERENCE_UNRESOLVED"])
        self.assertNotIn(uri, str(err.exception))
        self.assertNotIn(e_ref, str(err.exception))
        self.assertIsNone(verifier({**ready, "status":"NEEDS_MORE_EVIDENCE"},
                                   {"evidence":[fake]}, run, source, blob, bridge))

    def test_srcr_manifest_cannot_bypass_reader_at_step50(self):
        """Regression at the actual consumer boundary, not only the helper."""
        import hashlib
        run = "EXEC-PROFILE-GATE2-" + "A" * 24
        profile = "PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF"
        target = "profiles/systemic_root_cause_repair_lf/SKILL.md"
        root = Path(self.tmp.name)
        path = root / target
        path.parent.mkdir(parents=True)
        source_bytes = b"exact frozen source"
        path.write_bytes(source_bytes)
        source = dict(outcome="SOURCE_BINDING_REQUIRED", execution_id=run,
                      profile_code=profile, target_repo=self.env["GITHUB_REPOSITORY"],
                      source_revision_required="a"*40, target_path=target,
                      operation_plan=self._mock_operation_plan(profile))
        uri = f"github://{source['target_repo']}@{'a'*40}/{target}"
        ready = dict(status="SYSTEMIC_REPAIR_SPEC", profile_pack_id="SYSTEMIC_ROOT_CAUSE_REPAIR_LF_V0_6")
        runner = self.get_request.__globals__["main"]
        for ref, material, expected in ((uri, source_bytes, True),
                                        (uri+"/missing", source_bytes, False),
                                        (uri, b"forged", False)):
            row = dict(state="CURRENT", source_locator=ref,
                       digest="sha256:"+hashlib.sha256(material).hexdigest())
            manifest = dict(manifest_version="SRCR_EVIDENCE_MANIFEST_V1", evidence=[row])
            self.event["issue"]["body"] = json.dumps(dict(schema_version=SCHEMA, execution_id=run,
                profile_output=dict(candidate=ready, evidence_manifest=manifest)))
            self.event_path.write_text(json.dumps(self.event), encoding="utf-8")
            calls = []
            def edge(_url, body, _headers):
                calls.append(body)
                if body["action"] == "profile_native_source_bind_v1":
                    return 200, source
                if "profile_output" in body:
                    return 200, dict(phase="PROFILE_EXECUTION_COMPLETED", profile_code=profile)
                return 200, dict(phase="NATIVE_MODEL_INPUT_READY", execution_id=run,
                                 profile_code=profile, result=dict(execution_id=run, execution_write_mode="READ_ONLY"))
            def validate(*args, **kwargs):
                return {"schema":"PROFILE_OUTPUT_VALIDATION_RESULT_V1"}, "actions://raw", "actions://validator"
            with self.subTest(ref=ref, material=material), patch.dict(os.environ, self.env, GITHUB_SHA="a"*40, clear=True), \
                    patch.dict(runner.__globals__, {"oidc":lambda:"fixture", "call_json":edge,
                                                   "run_bound_validator":validate}), \
                    patch.object(Path, "cwd", return_value=root), patch("builtins.print") as log:
                runner()
            writes = [body for body in calls if "profile_output" in body]
            self.assertEqual(bool(writes), expected, str(log.call_args_list))
            if not expected:
                self.assertIn("SRCR_EVIDENCE_READBACK_REQUIRED", str(log.call_args_list))

    def test_v06_missing_or_malformed_manifest_fails_closed(self):
        profile = "profiles/systemic_root_cause_repair_lf/SKILL.md"
        candidate = {"status": "NEEDS_MORE_EVIDENCE"}
        valid = {"manifest_version": "SRCR_EVIDENCE_MANIFEST_V1",
                 "evidence": [{"evidence_id": "EV-A"}]}
        cases = [
            candidate,
            {"candidate": candidate},
            {"candidate": candidate, "evidence_manifest": None},
            {"candidate": [], "evidence_manifest": valid},
            {"candidate": candidate, "evidence_manifest": {"manifest_version": "BAD", "evidence": [{"evidence_id": "EV-A"}]}},
            {"candidate": candidate, "evidence_manifest": {"manifest_version": "SRCR_EVIDENCE_MANIFEST_V1", "evidence": []}},
            {"candidate": candidate, "evidence_manifest": valid, "extra": "surplus"},
        ]
        for case in cases:
            with self.subTest(case=case), self.assertRaises(ValueError):
                self.unwrap_profile_native_evidence(profile, case)
        other = "profiles/product_director_lf/SKILL.md"
        self.assertEqual(self.unwrap_profile_native_evidence(other, candidate), (candidate, None))
        oversized = {**valid, "evidence": [{"evidence_id": "x" * 25000}]}
        with self.assertRaisesRegex(ValueError, "PROFILE_NATIVE_EVIDENCE_MANIFEST_TOO_LARGE"):
            self.unwrap_profile_native_evidence(profile, {"candidate": candidate, "evidence_manifest": oversized})

    def test_server_read_evidence_grows_with_the_case(self):
        """Many rules read by the server must not block the result: that manifest never travels in the Issue."""
        sources = {f"supabase://saly.nucleo_regla_versiones/R-{i}@1": {"content": "x" * 1200} for i in range(60)}
        packet, root = {}, Path(self.tmp.name)
        self.attach_bound_evidence_manifest(root, packet, {"resolved_source_refs": sources})
        stored = json.loads((root / packet["evidence_manifest_ref"]).read_text())
        self.assertEqual(stored["resolved_source_refs"], sources)

    def test_valid_issue_payload(self):
        self.assertEqual(self.check(), ("EXEC-PROFILE-GATE2-EXAMPLE", "", None, None))

    def test_router_profile_entry_is_v2_and_not_generic_asset_lookup(self):
        """Prevent reintroducing the wrong V1 asset resolver for profile execution."""
        root = SCRIPT.parents[1]
        agent = (root / "AGENTS.md").read_text(encoding="utf-8")
        claude = (root / "CLAUDE.md").read_text(encoding="utf-8")
        compact = (root / "docs/operations/PROTOCOLO_CONSUMO_COMPACTO_ROUTER_LF.md").read_text(encoding="utf-8")
        historical = (root / "docs/programming-agent/LF_ROUTER_FLOW_V1.md").read_text(encoding="utf-8")
        for doc in (agent, claude, compact):
            self.assertIn("lf_router_pipeline_context_begin_v2", doc)
            self.assertIn("EJECUCION_PERFIL_LF", doc)
            self.assertIn("lf_router_resolve_v1", doc)
            self.assertIn("HANDOFF_CONTEXT_TO_SELECTED_PROFILE", doc)
        self.assertIn("Do **not** run `lf_router_resolve_v1` first", agent)
        self.assertIn("Do not call `lf_router_resolve_v1` first", claude)
        self.assertNotIn("Toda resolución entra por `public.lf_router_resolve_v1`", compact)
        self.assertIn("No es la entrada de `EJECUCION_PERFIL_LF`", compact)
        self.assertIn("Referencia histórica", historical)
        self.assertIn("LF_PROFILE_NATIVE_BEGIN_REQUEST_V1", claude)
        self.assertIn("lf-profile-resume-governed", claude)

    def test_profile_owned_begin_uses_existing_governed_issue_label(self):
        context = valid_gate2()
        self.event["issue"]["body"] = json.dumps({
            "schema_version": "LF_PROFILE_NATIVE_BEGIN_REQUEST_V1",
            "router_context": context, "executor_mode": "GPT_NATIVE"})
        self.assertEqual(self.check(), {
            "kind": "BEGIN", "router_context": context, "executor_mode": "GPT_NATIVE"})

    def test_begin_rejects_markdown_and_skipped_stages_before_oidc(self):
        payload = {"schema_version": "LF_PROFILE_NATIVE_BEGIN_REQUEST_V1",
                   "router_context": valid_gate2(), "executor_mode": "GPT_NATIVE"}
        raw = json.dumps(payload)
        self.event["issue"]["body"] = "```json\n" + raw + "\n```"
        with self.assertRaisesRegex(ValueError, "PROFILE_GOVERNED_ISSUE_BODY_MARKDOWN_FORBIDDEN"):
            self.check()
        self.event_path.write_text(json.dumps(self.event), encoding="utf-8")
        with patch.dict(os.environ, self.env, clear=True), patch("pathlib.Path.cwd", return_value=Path(self.tmp.name)):
            runner = runpy.run_path(str(SCRIPT), run_name="invalid_begin_test")["main"]
            with patch.dict(runner.__globals__, {"oidc": lambda: self.fail("OIDC must not run") }):
                self.assertEqual(runner(), 1)
        receipt = json.loads((Path(self.tmp.name) / "profile-native-continuation.json").read_text())
        self.assertEqual(receipt["code"], "PROFILE_GOVERNED_ISSUE_BODY_MARKDOWN_FORBIDDEN")
        self.assertIsNone(receipt["execution_id"])
        self.assertFalse(receipt["write_performed"])
        self.event["issue"]["body"] = "{"
        with self.assertRaisesRegex(ValueError, "PROFILE_GOVERNED_ISSUE_BODY_JSON_INVALID"):
            self.check()
        self.event["issue"]["body"] = " \n" + raw
        self.assertEqual(self.check()["router_context"], payload["router_context"])
        del payload["router_context"]["transition"]
        self.event["issue"]["body"] = json.dumps(payload)
        with self.assertRaisesRegex(ValueError, "STAGE_CHAIN_INCOMPLETE"):
            self.check()

    def test_profile_begin_calls_only_native_writer_then_source_bind(self):
        context = valid_gate2()
        self.event["issue"]["body"] = json.dumps({
            "schema_version": "LF_PROFILE_NATIVE_BEGIN_REQUEST_V1",
            "router_context": context, "executor_mode": "GPT_NATIVE"})
        self.event_path.write_text(json.dumps(self.event), encoding="utf-8")
        with patch.dict(os.environ, {**self.env, "GITHUB_SHA": "a" * 40}, clear=True):
            m = runpy.run_path(str(SCRIPT), run_name="native_begin_test")
            main = m["main"]
            calls = []
            def fake_call(url, body, headers):
                calls.append(body["action"])
                if body["action"] == "profile_native_begin_from_context_v1":
                    self.assertEqual(body["context"], context)
                    return 200, {"outcome": "NATIVE_EXECUTION_READY", "result": {
                        "status": "NATIVE_EXECUTION_READY",
                        "execution_id": "EXEC-PROFILE-GATE2-" + "A" * 24,
                        "profile_code": "PERFIL-PRODUCT-DIRECTOR-LF"}}
                return 403, {"outcome": "BLOCKED", "code": "TEST_STOP_AFTER_SOURCE_BIND"}
            with patch.dict(main.__globals__, {
                "oidc": lambda: "test-oidc-token",
                "call_json": fake_call,
            }):
                self.assertEqual(main(), 1)
            self.assertEqual(calls, [
                "profile_native_begin_from_context_v1",
                "profile_native_source_bind_v1",
            ])

    def test_begin_rejects_role_secret_mode_or_context_bypass(self):
        context = valid_gate2()
        valid = {"schema_version": "LF_PROFILE_NATIVE_BEGIN_REQUEST_V1",
                 "router_context": context, "executor_mode": "GPT_NATIVE"}
        for bad in [
            {**valid, "service_role": "injected-secret"},
            {**valid, "service_role_key": "injected-secret"},
            {**valid, "executor_mode": "REMOTE_API"},
            {**valid, "router_context": {**context, "status": "READY"}},
            {**valid, "router_context": {"schema_version": "WRONG"}},
            {**valid, "router_context": "untrusted"},
        ]:
            self.event["issue"]["body"] = json.dumps(bad)
            with self.assertRaises(ValueError):
                self.check()

    def _skill_body(self, **over):
        body = {"schema_version": "LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1",
                "execution_id": "EXEC-PROFILE-GATE2-" + "A" * 24, "skill_code": "PROFILE_UPDATE_APPLY",
                "input": {"target_code": "PERFIL-X-LF", "target_path": "profiles/x/SKILL.md"}}
        body.update(over)
        return body

    def test_skill_invoke_request_is_parsed_with_bounded_fields(self):
        self.event["issue"]["body"] = json.dumps(self._skill_body())
        got = self.check()
        self.assertEqual(got["kind"], "SKILL_INVOKE")
        self.assertEqual(got["skill_code"], "PROFILE_UPDATE_APPLY")
        self.assertEqual(got["input"]["target_code"], "PERFIL-X-LF")

    def test_skill_invoke_request_rejects_extra_fields_and_bad_values(self):
        for body in (self._skill_body(parent_execution_id="EXEC-ATTACKER"), self._skill_body(skill_code="profile_update_apply"),
                     self._skill_body(skill_code="X; DROP"), self._skill_body(execution_id="EXEC-ATTACKER-0000"),
                     self._skill_body(input="text"), self._skill_body(input=[1]), self._skill_body(input={"x": "a" * 60000})):
            self.event["issue"]["body"] = json.dumps(body)
            with self.assertRaises(ValueError):
                self.check()
        missing = self._skill_body(); del missing["skill_code"]
        self.event["issue"]["body"] = json.dumps(missing)
        with self.assertRaises(ValueError):
            self.check()

    def test_skill_invoke_calls_only_the_skill_action_and_fails_closed(self):
        self.event["issue"]["body"] = json.dumps(self._skill_body())
        self.event_path.write_text(json.dumps(self.event), encoding="utf-8")
        for code, reply, expected_rc in (
            (200, {"outcome": "SKILL_INVOKED", "result": {"status": "CHILD_OPENED"}}, 0),
            (409, {"outcome": "BLOCKED", "code": "PROFILE_SKILL_INVOKE_REJECTED", "detail": "falta autoridad"}, 1),
            (200, {"outcome": "BLOCKED"}, 1),
        ):
            with patch.dict(os.environ, {**self.env, "GITHUB_SHA": "a" * 40}, clear=True):
                main = runpy.run_path(str(SCRIPT), run_name="native_skill_test")["main"]
                calls = []
                def fake_call(url, body, headers):
                    calls.append(body)
                    return code, reply
                with patch.dict(main.__globals__, {"oidc": lambda: "t", "call_json": fake_call}):
                    self.assertEqual(main(), expected_rc)
            self.assertEqual([c["action"] for c in calls], ["profile_native_skill_invoke_v1"])
            self.assertEqual(calls[0]["execution_id"], "EXEC-PROFILE-GATE2-" + "A" * 24)

    def test_exact_platform_footer_allowed_other_trailing_data_rejected(self):
        payload = json.dumps({"schema_version": SCHEMA, "execution_id": "EXEC-PROFILE-GATE2-EXAMPLE"})
        footer = "\n\n---\n_Generated by [Claude Code](https://claude.ai/code)_"
        self.event["issue"]["body"] = payload + footer
        self.assertEqual(self.check(), ("EXEC-PROFILE-GATE2-EXAMPLE", "", None, None))
        for tail in ("\nextra", "\n\n---\n_Generated by [Other](https://evil.example)_", footer + "\nmore"):
            self.event["issue"]["body"] = payload + tail
            with self.assertRaises(ValueError):
                self.check()

    def test_semantic_decision_passed_as_data(self):
        decision = {"decision": "SELECTED", "selected_screen_code": "NOT_HARDCODED"}
        self.event["issue"]["body"] = json.dumps({
            "schema_version": SCHEMA, "execution_id": "EXEC-PROFILE-GATE2-EXAMPLE",
            "screen_selection_draft": decision,
        })
        raw_id, raw_draft, raw_output, semantic_review = self.check()
        self.assertEqual(raw_id, "EXEC-PROFILE-GATE2-EXAMPLE")
        self.assertEqual(json.loads(raw_draft), decision)
        self.assertIsNone(raw_output)
        self.assertIsNone(semantic_review)

    def test_profile_output_passed_as_untrusted_raw_only(self):
        output = {"worker": "product_director_lf", "traceability": {"ig_open_work_resolution": []}}
        self.event["issue"]["body"] = json.dumps({
            "schema_version": SCHEMA,
            "execution_id": "EXEC-PROFILE-GATE2-EXAMPLE",
            "profile_output": output,
        })
        raw_id, raw_draft, raw_output, semantic_review = self.check()
        self.assertEqual(raw_id, "EXEC-PROFILE-GATE2-EXAMPLE")
        self.assertEqual(raw_draft, "")
        self.assertEqual(raw_output, output)
        self.assertIsNone(semantic_review)

    def test_semantic_review_passed_as_separate_untrusted_data(self):
        review = {"verdict": "PASS_INDEPENDENT_SEMANTIC"}
        self.event["issue"]["body"] = json.dumps({
            "schema_version": SCHEMA,
            "execution_id": "EXEC-PROFILE-GATE2-EXAMPLE",
            "semantic_judge_review": review,
        })
        raw_id, raw_draft, raw_output, semantic_review = self.check()
        self.assertEqual(raw_id, "EXEC-PROFILE-GATE2-EXAMPLE")
        self.assertEqual(raw_draft, "")
        self.assertIsNone(raw_output)
        self.assertEqual(semantic_review, review)

    def test_reject_wrong_label_or_event(self):
        for update in ({"label": {"name": "not-governed"}},
                       {"action": "opened"},
                       {"issue": {**self.event["issue"], "state": "closed"}},
                       {"issue": {**self.event["issue"], "repository_url": "https://api.github.com/repos/foreign/repo"}}):
            old = self.event.copy()
            try:
                self.event.update(update)
                with self.assertRaises(ValueError):
                    self.check()
            finally:
                self.event = old

    def test_reject_unrecognized_fields(self):
        body = json.loads(self.event["issue"]["body"])
        body["profile_code"] = "HARDCODE_ATTEMPT"
        self.event["issue"]["body"] = json.dumps(body)
        with self.assertRaises(ValueError):
            self.check()

    def test_reject_invalid_schema_and_draft(self):
        for bad in [
            {"schema_version": "V0", "execution_id": "EXEC-PROFILE-GATE2-EXAMPLE"},
            {"schema_version": SCHEMA, "execution_id": 123},
            {"schema_version": SCHEMA, "execution_id": "EXEC-PROFILE-GATE2-EXAMPLE", "screen_selection_draft": "AUTO"},
            {"schema_version": SCHEMA, "execution_id": "EXEC-PROFILE-GATE2-EXAMPLE", "profile_output": "SELF_ASSERTED_PASS"},
            {"schema_version": SCHEMA, "execution_id": "EXEC-PROFILE-GATE2-EXAMPLE", "semantic_judge_review": "SELF_ASSERTED_PASS"},
        ]:
            self.event["issue"]["body"] = json.dumps(bad)
            with self.assertRaises(ValueError):
                self.check()

    def test_incomplete_semantic_checkpoint_is_not_success_or_new_authorization(self):
        with patch.dict(os.environ, self.env, clear=True):
            module = runpy.run_path(str(SCRIPT), run_name="continuation_checkpoint_test")
            with patch("pathlib.Path.cwd", return_value=Path(self.tmp.name)):
                code = module["record_incomplete_continuation"](
                    "EXEC-PROFILE-GATE2-EXAMPLE", "PERFIL-PRODUCT-DIRECTOR-LF",
                    "SEMANTIC_JUDGE_REQUIRED", "semantic_judge",
                    "SOURCE_SUPPORTED_V3_REVIEW",
                )
        self.assertNotEqual(code, 0)
        checkpoint = json.loads((Path(self.tmp.name) / "profile-native-continuation.json").read_text())
        self.assertEqual(checkpoint["status"], "CONTINUATION_REQUIRED_NOT_COMPLETE")
        self.assertFalse(checkpoint["last_run_completed"])
        self.assertEqual(checkpoint["next_step"], "semantic_judge")
        self.assertEqual(checkpoint["execution_id"], "EXEC-PROFILE-GATE2-EXAMPLE")
        self.assertEqual(checkpoint["request_schema_version"], SCHEMA)
        self.assertEqual(checkpoint["issue_label"], LABEL)
        self.assertTrue(checkpoint["reuse_execution_id"])
        self.assertFalse(checkpoint["owner_reauthorization_required"])
        self.assertEqual(checkpoint["credential_route"], "GITHUB_OIDC_TO_EDGE_ONLY")
        self.assertNotIn("service_role", json.dumps(checkpoint))
        handoff = checkpoint["owning_chat_continuation"]
        self.assertEqual(handoff["owner"], "CURRENT_ACTIVE_NATIVE_CHAT")
        self.assertFalse(handoff["user_action_required"])
        self.assertFalse(handoff["terminal_response_allowed"])
        self.assertTrue(handoff["ledger_readback_required"])
        self.assertEqual(handoff["required_request_field"], "semantic_judge_review")
        self.assertEqual(handoff["resume_request"], {"schema_version": SCHEMA,
                         "execution_id": checkpoint["execution_id"]})
        self.assertEqual(handoff["terminal_readback"]["status"], "COMPLETED")
        self.assertTrue(handoff["terminal_readback"]["operation_closed"])

    def test_parent_handoff_rejects_foreign_identity_without_checkpoint(self):
        with patch.dict(os.environ, self.env, clear=True):
            m = runpy.run_path(str(SCRIPT), run_name="parent_handoff_negative")
            with patch.object(Path, "cwd", return_value=Path(self.tmp.name)):
                with self.assertRaisesRegex(ValueError, "PROFILE_NATIVE_PARENT_HANDOFF_IDENTITY_INVALID"):
                    m["record_incomplete_continuation"](
                        "EXEC-PARENT", "PERFIL-TEST", "NATIVE_MODEL_INPUT_READY",
                        "execute_profile", "NATIVE_PROFILE_RAW_OUTPUT",
                        parent_handoff={"execution_id": "EXEC-FOREIGN",
                                        "child_execution_id": "EXEC-CHILD",
                                        "child_completed": True})
        self.assertFalse((Path(self.tmp.name) / "profile-native-continuation.json").exists())

    def test_all_preterminal_boundaries_cannot_report_success(self):
        with patch.dict(os.environ, self.env, clear=True):
            module = runpy.run_path(str(SCRIPT), run_name="preterminal_checkpoint_test")
            with patch("pathlib.Path.cwd", return_value=Path(self.tmp.name)):
                for next_step in ("screen_selection", "input_governance", "execute_profile", "semantic_judge"):
                    code = module["record_incomplete_continuation"](
                        "EXEC-PROFILE-GATE2-EXAMPLE", "PERFIL-PRODUCT-DIRECTOR-LF",
                        "CONTINUATION_REQUIRED", next_step, "REQUIRED_EVIDENCE",
                    )
                    self.assertNotEqual(code, 0)
                    checkpoint = json.loads((Path(self.tmp.name) / "profile-native-continuation.json").read_text())
                    self.assertEqual(checkpoint["next_step"], next_step)
                    self.assertEqual(checkpoint["status"], "CONTINUATION_REQUIRED_NOT_COMPLETE")

    def test_unknown_continuation_step_blocks_without_writing_artifact(self):
        with patch.dict(os.environ, self.env, clear=True):
            module = runpy.run_path(str(SCRIPT), run_name="bad_continuation_test")
            with patch("pathlib.Path.cwd", return_value=Path(self.tmp.name)):
                with self.assertRaisesRegex(ValueError, "PROFILE_NATIVE_CONTINUATION_UNRECOGNIZED_STEP"):
                    module["record_incomplete_continuation"](
                        "EXEC-PROFILE-GATE2-EXAMPLE", "PERFIL-PRODUCT-DIRECTOR-LF",
                        "CONTINUATION_REQUIRED", "arbitrary_write", "UNAUTHORIZED",
                    )
        self.assertFalse((Path(self.tmp.name) / "profile-native-continuation.json").exists())

    def test_cli_no_longer_returns_zero_on_missing_v3_or_raw(self):
        source = SCRIPT.read_text(encoding="utf-8")
        self.assertIn('def complete_native_profile_semantic_and_report(', source)
        self.assertIn('if semantic_review is None:\n        return record_incomplete_continuation(', source)
        self.assertIn('if profile_output is None:\n            return record_incomplete_continuation(', source)
        self.assertNotIn('print("PROFILE_NATIVE_POST_MODEL_CONTINUATION_REQUIRED_NOT_COMPLETE")\n            return 0', source)
        self.assertNotIn('print("PROFILE_NATIVE_PRE_MODEL_PREPARATION_PASS_MODEL_OUTPUT_NOT_PRODUCED")\n            return 0', source)

    def test_only_exact_governed_202_allows_direct_resume(self):
        valid = {
            "outcome": "CONTINUATION_REQUIRED",
            "code": "IG_CONTEXT_PACK_VALIDATOR_RESUME_REQUIRED",
            "transport": "DIRECT_EDGE_INVOCATION",
            "queue_required": False,
            "polling_required": False,
            "result": {"status": "VALIDATOR_RESUME_REQUIRED"},
        }
        self.assertTrue(self.validator_continuation(202, valid))
        self.assertFalse(self.validator_continuation(200, valid))
        self.assertFalse(self.validator_continuation(409, valid))
        for field, wrong in [
            ("code", "UNRELATED"), ("transport", "QUEUED"),
            ("queue_required", True), ("polling_required", True),
            ("outcome", "BLOCKED"), ("result", {"status": "BLOCKED"}),
        ]:
            self.assertFalse(self.validator_continuation(202, {**valid, field: wrong}))
        self.assertFalse(self.validator_continuation(202, {}))



    def _skill_plan_issue(self, calls):
        self.event["issue"]["body"] = json.dumps({
            "schema_version": "LF_PROFILE_NATIVE_SKILL_PLAN_REQUEST_V1",
            "execution_id": "EXEC-PROFILE-GATE2-" + "A" * 24,
            "calls": calls,
        })
        return self.check()

    def test_skill_plan_accepts_dynamic_targets_only_for_non_effecting_skills(self):
        request = self._skill_plan_issue([
            {"skill_code": "SCREEN_RULES_SNAPSHOT", "input": {"pantalla_codigo": "B2B-AUTH-001"}},
            {"skill_code": "RULE_UPDATE_PROPOSE", "input": {"regla_codigo": "B2B-RULE-AUTH-047"}},
        ])
        self.assertEqual(request["kind"], "SKILL_PLAN")
        self.assertEqual(len(request["calls"]), 2)
        self.assertTrue(request["execution_id"].startswith("EXEC-PROFILE-GATE2-"))

    def test_skill_plan_rejects_write_and_duplicate_or_unbounded_calls(self):
        valid = [{"skill_code": "SCREEN_RULES_SNAPSHOT", "input": {"pantalla_codigo": "HOME-001"}}]
        for calls in (
            [{"skill_code": "RULE_UPDATE_APPLY", "input": {"regla_codigo": "X"}}],
            valid * 2,
            [],
            valid * 9,
            [{"skill_code": "SCREEN_RULES_SNAPSHOT", "input": {"pantalla_codigo": "X"}, "authority": "FAKE"}],
            [{"skill_code": "SCREEN_RULES_SNAPSHOT", "input": "not_an_object"}],
        ):
            with self.subTest(calls=calls), self.assertRaises(ValueError):
                self._skill_plan_issue(calls)

    def test_skill_plan_calls_existing_edge_sequentially_and_never_closes_parent(self):
        calls = [
            {"skill_code": "SCREEN_RULES_SNAPSHOT", "input": {"pantalla_codigo": "B2B-AUTH-001"}},
            {"skill_code": "RULE_UPDATE_PROPOSE", "input": {"regla_codigo": "B2B-RULE-AUTH-047"}},
        ]
        self._skill_plan_issue(calls)
        with patch.dict(os.environ, self.env, clear=True), patch(
            "pathlib.Path.cwd", return_value=Path(self.tmp.name)
        ):
            m = runpy.run_path(str(SCRIPT), run_name="skill_plan_runtime_test")
            observed = []
            def fake_edge(url, body, headers):
                observed.append(body)
                self.assertEqual(body["action"], "profile_native_skill_invoke_v1")
                self.assertEqual(body["execution_id"], "EXEC-PROFILE-GATE2-" + "A" * 24)
                self.assertNotIn("service_role", json.dumps(body).lower())
                i = len(observed)
                return 200, {"outcome": "SKILL_INVOKED", "result": {
                    "status": "COMPLETED", "skill_run_id": "RUN-" + str(i),
                    "evidence_ref": "SKILLRUN:RUN-" + str(i) + ":digest",
                    "next_action": "CONTINUE_PROFILE",
                }}
            with patch.dict(m["main"].__globals__, {
                "oidc": lambda: "test-token", "call_json": fake_edge,
            }):
                self.assertEqual(m["main"](), 1)
        self.assertEqual([c["skill_code"] for c in observed],
                         ["SCREEN_RULES_SNAPSHOT", "RULE_UPDATE_PROPOSE"])
        receipt = json.loads((Path(self.tmp.name) / "profile-native-continuation.json").read_text())
        self.assertEqual(receipt["status"], "SKILL_PLAN_EVIDENCE_READY")
        self.assertEqual(len(receipt["calls"]), 2)
        self.assertEqual(receipt["next_step"], "execute_profile")
        self.assertFalse(receipt["profile_execution_complete"])
        self.assertFalse(receipt["business_write_performed"])
        self.assertTrue(receipt["same_parent_execution"])

    def test_skill_plan_denial_and_unexpected_child_fail_closed(self):
        call_items = [
            {"skill_code": "SCREEN_RULES_SNAPSHOT", "input": {"pantalla_codigo": "B2B-AUTH-001"}},
            {"skill_code": "RULE_UPDATE_PROPOSE", "input": {"regla_codigo": "B2B-RULE-AUTH-047"}},
        ]
        for denied in (True, False):
            with self.subTest(denied=denied):
                self._skill_plan_issue(call_items)
                with patch.dict(os.environ, self.env, clear=True), patch(
                    "pathlib.Path.cwd", return_value=Path(self.tmp.name)
                ):
                    m = runpy.run_path(str(SCRIPT), run_name="skill_plan_blocked_test")
                    observed = []
                    def fake_edge(url, body, headers):
                        observed.append(body)
                        if denied:
                            return 403, {"outcome": "BLOCKED", "code": "DENIED"}
                        return 200, {"outcome": "SKILL_INVOKED", "result": {
                            "status": "COMPLETED", "skill_run_id": "RUN-1",
                            "evidence_ref": "SKILLRUN:RUN-1:digest",
                            "child_execution_id": "EXEC-SKILL-UNEXPECTED",
                        }}
                    with patch.dict(m["main"].__globals__, {
                        "oidc": lambda: "test-token", "call_json": fake_edge,
                    }):
                        self.assertEqual(m["main"](), 1)
                self.assertEqual(len(observed), 1)
                receipt = json.loads((Path(self.tmp.name) / "profile-native-continuation.json").read_text())
                self.assertEqual(receipt["status"], "BLOCKED")
                self.assertEqual(receipt["next_step"], "skill_plan_repair")
                self.assertFalse(receipt["profile_execution_complete"])


    def _child_step_body(self):
        return {
            "schema_version": "LF_PROFILE_NATIVE_SKILL_STEP_BATCH_REQUEST_V1",
            "execution_id": "EXEC-PROFILE-GATE2-" + "A" * 24,
            "child_execution_id": "EXEC-SKILL-49797550002EE84C",
            "steps": [
                {"step_id": "router", "evidence_ref": "git:verified-router",
                 "evidence_payload": {"router_read": "c" * 64,
                                      "action": "SKILL_UPDATE", "blocking_codes": []}},
                {"step_id": "skill_resolve", "evidence_ref": "git:owner-readback",
                 "evidence_payload": {"codigo_activo": "ACT-0045",
                                      "repo_path": "skills/profile_creator",
                                      "exact_skill_resolved": True, "blocking_codes": []}},
            ],
        }

    def test_child_step_batch_parses_under_same_parent_without_credentials(self):
        body = self._child_step_body()
        self.event["issue"]["body"] = json.dumps(body)
        result = self.check()
        self.assertEqual(result["kind"], "SKILL_STEP_BATCH")
        self.assertEqual(result["execution_id"], body["execution_id"])
        self.assertEqual(result["child_execution_id"], body["child_execution_id"])
        self.assertEqual(len(result["steps"]), 2)

    def test_child_step_batch_rejects_forged_pass_wrong_order_and_write_step(self):
        original = self._child_step_body()
        for mutate in [
            lambda x: x.update(service_role="FAKE"),
            lambda x: x.update(child_execution_id="EXEC-ATTACKER"),
            lambda x: x["steps"].reverse(),
            lambda x: x["steps"].append(x["steps"][0]),
            lambda x: x["steps"][1].update(step_id="github_write"),
            lambda x: x["steps"][0]["evidence_payload"].update(server_assertions=["PASS"]),
            lambda x: x["steps"][0]["evidence_payload"].update(step_result="STEP_PASS_WITH_EVIDENCE"),
        ]:
            item = json.loads(json.dumps(original))
            mutate(item)
            self.event["issue"]["body"] = json.dumps(item)
            with self.subTest(mutate=mutate), self.assertRaises(ValueError):
                self.check()

    def test_post60_batch_uses_same_request_schema_and_run(self):
        body = self._child_step_body()
        names = ["github_write", "github_readback", "deterministic_validation",
                 "semantic_judge", "regression_after", "close", "report_output"]
        body["steps"] = [
            {"step_id": step, "evidence_ref": "git:verified:" + step,
             "evidence_payload": {"pr_number": 3746, "blocking_codes": []}}
            for step in names
        ]
        self.event["issue"]["body"] = json.dumps(body)
        result = self.check()
        self.assertEqual(result["kind"], "SKILL_STEP_BATCH")
        self.assertEqual(result["execution_id"], body["execution_id"])
        self.assertEqual(result["child_execution_id"], body["child_execution_id"])
        self.assertEqual([s["step_id"] for s in result["steps"]], names)

    def test_post60_rejects_mixed_phase_and_forged_judge(self):
        body = self._child_step_body()
        cases = [
            [{"step_id": "pre_write_execution_binding_gate", "evidence_ref": "git:gate",
              "evidence_payload": {}},
             {"step_id": "github_write", "evidence_ref": "git:write",
              "evidence_payload": {}}],
            [{"step_id": "semantic_judge", "evidence_ref": "git:review",
              "evidence_payload": {"derived_result": "STEP_PASS_WITH_EVIDENCE"}}],
            [{"step_id": "github_readback", "evidence_ref": "git:readback",
              "evidence_payload": {}},
             {"step_id": "github_write", "evidence_ref": "git:write",
              "evidence_payload": {}}],
        ]
        for steps in cases:
            item = json.loads(json.dumps(body))
            item["steps"] = steps
            self.event["issue"]["body"] = json.dumps(item)
            with self.subTest(steps=steps), self.assertRaises(ValueError):
                self.check()

    def test_creation_step_names_transport_to_existing_edge_for_db_validation(self):
        body = self._child_step_body()
        body["steps"][1]["step_id"] = "operational_source"
        self.event["issue"]["body"] = json.dumps(body)
        self.assertEqual(self.check()["steps"], body["steps"])
        body["steps"][1]["step_id"] = "../unsafe"
        self.event["issue"]["body"] = json.dumps(body)
        with self.assertRaises(ValueError):
            self.check()

    def test_child_step_batch_uses_existing_oidc_edge_action_only(self):
        body = self._child_step_body()
        self.event["issue"]["body"] = json.dumps(body)
        self.event_path.write_text(json.dumps(self.event), encoding="utf-8")
        with patch.dict(os.environ, self.env, clear=True):
            m = runpy.run_path(str(SCRIPT), run_name="skill_child_step_test")
            requests = []
            def edge(url, b, headers):
                requests.append(b)
                self.assertEqual(b["action"], "profile_native_skill_step_batch_v1")
                self.assertEqual(b["execution_id"], body["execution_id"])
                self.assertEqual(b["child_execution_id"], body["child_execution_id"])
                self.assertNotIn("service_role", json.dumps(b).lower())
                return 200, {"outcome": "SKILL_CHILD_STEP_BATCH_RECORDED",
                    "execution_id": b["execution_id"],
                    "child_execution_id": b["child_execution_id"], "steps_recorded": 2}
            with patch.dict(m["main"].__globals__, {
                "oidc": lambda: "test-oidc-token", "call_json": edge,
            }):
                self.assertEqual(m["main"](), 0)
        self.assertEqual(len(requests), 1)


    def test_skill_update_parent_resume_after_verified_child_close(self):
        body = self._child_step_body()
        body["steps"] = [{"step_id": "report_output", "evidence_ref": "git:verified",
                          "evidence_payload": {"pr_number": 5405, "blocking_codes": []}}]
        execution_id = body["execution_id"]
        profile_code = "PERFIL-TEST"
        path = Path(self.tmp.name) / "profiles" / "test_profile" / "SKILL.md"
        path.parent.mkdir(parents=True)
        path.write_text("# Test native source\n", encoding="utf-8")
        import sys
        for mode in ("native_required", "semantic_required", "native_supplied", "foreign_receipt", "not_closed", "denied"):
            with self.subTest(mode=mode):
                candidate = json.loads(json.dumps(body))
                if mode in ("native_supplied", "semantic_required"):
                    candidate["profile_output"] = {"result": "fixture-native-output"}
                if mode == "native_supplied":
                    candidate["semantic_judge_review"] = {"verdict": "PASS_REVIEWED_CURRENT_CONTEXT"}
                self.event["issue"]["body"] = json.dumps(candidate)
                self.event_path.write_text(json.dumps(self.event), encoding="utf-8")
                calls = []
                def edge(url, b, headers):
                    calls.append(b.copy())
                    if b["action"] == "profile_native_skill_step_batch_v1":
                        return (403 if mode == "denied" else 200), {
                            "outcome": "SKILL_CHILD_STEP_BATCH_RECORDED",
                            "execution_id": execution_id if mode != "foreign_receipt" else "EXEC-FOREIGN",
                            "child_execution_id": body["child_execution_id"], "steps_recorded": 1,
                            "child_completed": mode != "not_closed",
                            "next_step": "RETURN_TO_PARENT_PROFILE"}
                    if b["action"] == "profile_native_source_bind_v1":
                        return 200, {"outcome": "SOURCE_BINDING_REQUIRED",
                            "execution_id": execution_id, "source_revision_required": "a" * 40,
                            "target_repo": "test-owner/test-repo", "target_path": "profiles/test_profile/SKILL.md",
                            "profile_code": profile_code, "operation_plan": self._mock_operation_plan(profile_code)}
                    if "profile_output" in b:
                        return 200, {"phase": "SEMANTIC_JUDGE_REQUIRED", "profile_code": profile_code}
                    if "semantic_judge_result" in b:
                        return 200, {"phase": "PROFILE_EXECUTION_COMPLETED", "profile_code": profile_code}
                    return 200, {"phase": "NATIVE_MODEL_INPUT_READY", "profile_code": profile_code}
                env = {**self.env, "GITHUB_SHA": "a" * 40, "GITHUB_RUN_ID": "12345"}
                with (patch.dict(os.environ, env, clear=True),
                      patch.object(Path, "cwd", return_value=Path(self.tmp.name)),
                      patch.object(sys, "path", [str(SCRIPT.parent), *sys.path])):
                    m = runpy.run_path(str(SCRIPT), run_name="child_parent_resume")
                    with patch.dict(m["main"].__globals__, {
                        "oidc": lambda: "test-oidc", "call_json": edge,
                        "run_bound_validator": lambda *_: ({"schema": "PROFILE_OUTPUT_VALIDATION_RESULT_V1"},
                                                          "actions://raw", "actions://validator"),
                        "validate_independent_semantic_review": lambda _: None,
                        "build_semantic_receipt": lambda _: {"status": "PASS", "verdict": "PASS_REVIEWED_CURRENT_CONTEXT"},
                    }):
                        self.assertEqual(m["main"](), 0 if mode == "native_supplied" else 1)
                if mode in ("foreign_receipt", "not_closed", "denied"):
                    self.assertEqual(len(calls), 1)
                else:
                    self.assertEqual([b["action"] for b in calls[:3]], [
                        "profile_native_skill_step_batch_v1", "profile_native_source_bind_v1",
                        "profile_native_continue_v1"])
                    self.assertTrue(all(b["execution_id"] == execution_id for b in calls))
                    self.assertEqual(len(calls), 5 if mode == "native_supplied" else
                                     4 if mode == "semantic_required" else 3)
                    if mode in ("native_required", "semantic_required"):
                        checkpoint = json.loads((Path(self.tmp.name) / "profile-native-continuation.json").read_text())
                        self.assertEqual(checkpoint["next_step"],
                                         "execute_profile" if mode == "native_required" else "semantic_judge")
                        self.assertFalse(checkpoint["last_run_completed"])
                        self.assertEqual(checkpoint["parent_handoff"], {
                            "execution_id": execution_id, "child_execution_id": body["child_execution_id"],
                            "child_completed": True, "next_gate": "RETURN_TO_PARENT_PROFILE"})
                        handoff = checkpoint["owning_chat_continuation"]
                        self.assertEqual(handoff["owner"], "CURRENT_ACTIVE_NATIVE_CHAT")
                        self.assertFalse(handoff["user_action_required"])
                        self.assertFalse(handoff["terminal_response_allowed"])
                        self.assertEqual(handoff["resume_request"]["execution_id"], execution_id)
                        self.assertEqual(handoff["required_request_field"],
                                         "profile_output" if mode == "native_required" else "semantic_judge_review")
                    else:
                        self.assertEqual(calls[3]["profile_output"], candidate["profile_output"])
                        self.assertEqual(calls[4]["semantic_judge_result"]["verdict"], "PASS_REVIEWED_CURRENT_CONTEXT")

    def test_skill_update_parent_evidence_rejected_before_terminal_batch(self):
        for field in ("profile_output", "semantic_judge_review"):
            body = self._child_step_body()
            body[field] = {"fixture": True}
            self.event["issue"]["body"] = json.dumps(body)
            with self.assertRaisesRegex(ValueError, "SKILL_UPDATE_PARENT_EVIDENCE_INVALID"):
                self.check()

    def test_skill_creation_checkpoint_is_bound_and_not_terminal_on_batch_pass(self):
        body = self._child_step_body()
        self.event["issue"]["body"] = json.dumps(body)
        self.event_path.write_text(json.dumps(self.event), encoding="utf-8")
        with patch.dict(os.environ, self.env, clear=True):
            m = runpy.run_path(str(SCRIPT), run_name="skill_creation_checkpoint_test")
            def edge(url, b, headers):
                return 200, {"outcome": "SKILL_CHILD_STEP_BATCH_RECORDED",
                    "operation_code": "CREACION_SKILL_LF", "execution_id": b["execution_id"],
                    "child_execution_id": b["child_execution_id"], "steps_recorded": 2,
                    "next_step": "canonical_design", "child_completed": False,
                    "continuation_disposition": "CONTINUE", "cursor_source": "CANONICAL_STEP_LEDGER_READBACK"}
            with patch.dict(m["main"].__globals__, {"oidc": lambda: "test-oidc", "call_json": edge}), \
                    patch.object(Path, "cwd", return_value=Path(self.tmp.name)):
                self.assertEqual(m["main"](), 75)
            p = Path(self.tmp.name) / "profile-native-continuation.json"
            receipt = json.loads(p.read_text(encoding="utf-8"))
            self.assertEqual(receipt["child_execution_id"], body["child_execution_id"])
            self.assertEqual(receipt["next_step"], "canonical_design")
            self.assertEqual(receipt["status"], "CONTINUATION_REQUIRED_NOT_COMPLETE")
            self.assertFalse(receipt["child_completed"])
            self.assertFalse(receipt["profile_completed"])
            self.assertEqual(receipt["dispatch_status"], "ACTION_REQUIRED")
            self.assertFalse(receipt["terminal_response_allowed"])

    def test_skill_creation_checkpoint_rejects_wrong_binding_and_fake_completion(self):
        body = self._child_step_body()
        with patch.dict(os.environ, self.env, clear=True):
            m = runpy.run_path(str(SCRIPT), run_name="skill_creation_checkpoint_negative")
            fn = m["record_skill_creation_checkpoint"]
            reply = {"operation_code": "CREACION_SKILL_LF", "execution_id": body["execution_id"],
                     "child_execution_id": body["child_execution_id"], "next_step": "router",
                     "child_completed": False, "continuation_disposition": "CONTINUE",
                     "cursor_source": "CANONICAL_STEP_LEDGER_READBACK"}
            with patch.object(Path, "cwd", return_value=Path(self.tmp.name)):
                self.assertFalse(fn(body, dict(reply, child_execution_id="EXEC-OTHER"), 200, True))
                self.assertFalse(fn(body, dict(reply, child_completed=True), 200, True))
                self.assertFalse(fn(body, dict(reply, next_step=None), 200, True))
                self.assertFalse((Path(self.tmp.name) / "profile-native-continuation.json").exists())
                step = body["steps"][0]["step_id"]
                rejected = dict(reply, next_step=step, failed_step=step,
                                continuation_disposition="RETURN_TO_WORKER_FOR_SELF_REPAIR")
                self.assertTrue(fn(body, rejected, 409, False))
                receipt = json.loads((Path(self.tmp.name) / "profile-native-continuation.json").read_text())
                self.assertEqual(receipt["status"], "RETURN_TO_WORKER_FOR_SELF_REPAIR")
                self.assertTrue(receipt["ledger_readback_required"])
                self.assertFalse(receipt["child_completed"])


    def test_skill_creation_dispatch_all_canonical_steps_without_repeating_clean_steps(self):
        # Transport-only fixture: init and separate writer retain their owners.
        names = ["init_execution","router","operational_source","creator_asset","repo_matrix_read","contract_read","repo_inventory_full","destination_validate","intake","duplicate_check","classification","generic_vs_specific","research_pack","research_to_rules_matrix","decision_matrix","canonical_design","operational_evidence_pack_check","step_depth_validation","pack_internal_depth_validation","examples_depth_validation","evals_depth_validation","judge_depth_validation","schema_depth_validation","output_modes_validation","blocking_overrides_validation","completeness","compatibility","rubric","sandbox","manifest","rule_trace","partial_scope_guard","pre_write_execution_binding_gate","github_write","github_readback","evidence_log","contract_judge","close","report_output"]
        parent = "EXEC-PROFILE-GATE2-AAAAAAAAAAAAAAAAAAAAAAAA"
        child = "EXEC-SKILL-49797550002EE84C"
        def item(name):
            return {"step_id": name, "evidence_ref": "fixture://transport-only/"+name,
                    "evidence_payload": {"fixture": name}}
        def reply(next_step, count=1):
            complete = next_step == "RETURN_TO_PARENT_PROFILE"
            return {"outcome": "SKILL_CHILD_STEP_BATCH_RECORDED",
                    "operation_code": "CREACION_SKILL_LF", "execution_id": parent,
                    "child_execution_id": child, "steps_recorded": count,
                    "next_step": next_step, "child_completed": complete,
                    "continuation_disposition": "RETURN_TO_PARENT_PROFILE" if complete else "CONTINUE",
                    "cursor_source": "CANONICAL_STEP_LEDGER_READBACK"}
        calls, produced = [], []
        def edge(url, body, headers):
            self.assertEqual(body["execution_id"], parent)
            self.assertEqual(body["child_execution_id"], child)
            name = body["steps"][0]["step_id"]
            calls.append(name)
            i = names.index(name)
            return 200, reply(names[i+1] if i+1 < len(names) else "RETURN_TO_PARENT_PROFILE")
        def dispatch(cp):
            self.assertFalse(cp["terminal_response_allowed"])
            produced.append(cp["next_step"])
            return [item(cp["next_step"])]
        with patch.dict(os.environ, self.env, clear=True):
            m = runpy.run_path(str(SCRIPT), run_name="skill_dispatch_all_steps")
            with patch.dict(m["main"].__globals__, {"oidc": lambda: "test-oidc", "call_json": edge}), patch.object(Path, "cwd", return_value=Path(self.tmp.name)):
                request = {"execution_id": parent, "child_execution_id": child, "steps": [item("router")]}
                first = reply("operational_source")
                self.assertTrue(m["record_skill_creation_checkpoint"](request, first, 200, True))
                self.assertEqual(m["run_skill_creation_dispatch"](request, first, native_dispatch=dispatch), 75)
                self.assertEqual(calls, names[2:33])
                self.assertEqual(produced, names[2:33])
                cp = json.loads((Path(self.tmp.name)/"profile-native-continuation.json").read_text())
                self.assertEqual(cp["next_step"], "github_write")
                self.assertEqual(cp["next_action"], "INVOKE_EXISTING_SEPARATE_GOVERNED_WRITE_ROUTE")
                request["steps"] = [item("github_write")]
                first = reply("github_readback")
                self.assertTrue(m["record_skill_creation_checkpoint"](request, first, 200, True))
                self.assertEqual(m["run_skill_creation_dispatch"](request, first, native_dispatch=dispatch), 0)
                self.assertEqual(calls, names[2:33]+names[34:])
                self.assertEqual(len(set(calls)), len(calls))
                cp = json.loads((Path(self.tmp.name)/"profile-native-continuation.json").read_text())
                self.assertTrue(cp["child_completed"])

    def test_skill_creation_dispatch_rejects_wrong_cursor_before_call(self):
        body = self._child_step_body()
        with patch.dict(os.environ, self.env, clear=True):
            m = runpy.run_path(str(SCRIPT), run_name="skill_dispatch_wrong_cursor")
            response = {"operation_code": "CREACION_SKILL_LF", "execution_id": body["execution_id"],
                        "child_execution_id": body["child_execution_id"], "next_step": "canonical_design",
                        "child_completed": False, "continuation_disposition": "CONTINUE",
                        "cursor_source": "CANONICAL_STEP_LEDGER_READBACK"}
            def forbidden(*args):
                self.fail("A mismatched cursor must not call Edge")
            with patch.dict(m["main"].__globals__, {"call_json": forbidden}), patch.object(Path, "cwd", return_value=Path(self.tmp.name)):
                self.assertTrue(m["record_skill_creation_checkpoint"](body, response, 200, True))
                self.assertEqual(m["run_skill_creation_dispatch"](body, response, native_dispatch=lambda cp: [{"step_id": "close", "evidence_ref":"fixture://wrong", "evidence_payload":{}}]), 1)

    def test_creator_first_repairable_failure_keeps_same_run_and_consumes_next(self):
        eid = "EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001"
        step, successor = "pack_internal_depth_validation", "examples_depth_validation"
        def item(name, value):
            return {"step_id": name, "evidence_ref": "fixture://transport",
                    "evidence_payload": {"fixture": value}}
        first, fixed, twice, second = item(step, "bad"), item(step, "corrected"), item(step, "corrected-again"), item(successor, "next")
        request = {"kind": "CREATOR_STEP_BATCH", "execution_id": eid,
                   "steps": [first], "continuation_batches": [[second]]}
        for mode in ("repair", "repair_twice", "no_worker", "unchanged", "hard_block", "wrong_cursor", "repair_fails", "server_limit"):
            with self.subTest(mode=mode), patch.dict(os.environ, self.env, clear=True):
                m = runpy.run_path(str(SCRIPT), run_name="creator_first_failure")
                calls, dispatched = [], []
                def edge(url, body, headers):
                    self.assertEqual(body["execution_id"], eid)
                    self.assertEqual(body["action"], "profile_native_creator_step_batch_v1")
                    calls.append(body["steps"])
                    reply = {"execution_id": eid, "child_execution_id": eid,
                             "operation_code": "CREACION_PERFIL_LF", "child_completed": False}
                    if len(calls) == 1 or (mode in ("repair_fails", "repair_twice", "server_limit") and len(calls) == 2):
                        cursor = "foreign_step" if mode == "wrong_cursor" else step
                        reply.update(outcome="BLOCKED", code="DEPTH_EVIDENCE_INCOMPLETE",
                                     repair_reason="MISSING_EVIDENCE", failed_step=step, steps_recorded=0,
                                     retry_allowed=mode != "hard_block" and not (mode=="server_limit" and len(calls)==2),
                                     continuation_disposition="BLOCKED" if mode == "hard_block" else "RETURN_TO_WORKER_FOR_SELF_REPAIR",
                                     next_step=None if mode == "hard_block" else step,
                                     recovery_plan={"schema_version": "LF_HARNESS_RECOVERY_VIEW_V1",
                                         "recovery_action": "CONTINUE_SAME_EXECUTION", "cursor": cursor,
                                         "judge_required_for_every_build": True, "approvals_transferred": False,
                                         "pending_steps": [{"step_id": cursor}]})
                        return 409, reply
                    reply.update(outcome="CREATOR_STEP_BATCH_RECORDED", steps_recorded=1,
                                 next_step=successor if body["steps"][0]["step_id"]==step else "evals_depth_validation",
                                 continuation_disposition="CONTINUE", cursor_source="CANONICAL_STEP_LEDGER_READBACK")
                    return 200, reply
                def worker(cp):
                    dispatched.append(cp)
                    self.assertEqual(cp["execution_id"], eid)
                    self.assertEqual(cp["blocked_handoff"]["cursor"], step)
                    self.assertFalse(cp["terminal_response_allowed"])
                    self.assertFalse(cp["blocked_handoff"]["effect_authority"])
                    return [first if mode == "unchanged" else twice if mode=="repair_twice" and len(dispatched)==2 else fixed]
                with patch.dict(m["main"].__globals__, {"call_json": edge, "oidc": lambda: "fixture-token"}), \
                        patch.object(Path, "cwd", return_value=Path(self.tmp.name)):
                    rc = m["run_creator_continuation"](request, {"authorization": "fixture"},
                        native_dispatch=None if mode == "no_worker" else worker)
                expected = 1 if mode in ("hard_block", "wrong_cursor") else m["SKILL_CREATION_NATIVE_ACTION_REQUIRED"]
                self.assertEqual(rc, expected)
                self.assertEqual(calls, [[first], [fixed], [second]] if mode == "repair"
                                 else [[first], [fixed], [twice], [second]] if mode=="repair_twice"
                                 else [[first], [fixed]] if mode in ("repair_fails","server_limit") else [[first]])
                self.assertEqual(len(dispatched), 3 if mode=="repair_fails" else 2 if mode in ("repair_twice","unchanged") else int(mode in ("repair", "server_limit")))
                checkpoint = json.loads((Path(self.tmp.name) / "profile-native-continuation.json").read_text())
                self.assertFalse(checkpoint["child_completed"])
                metric=checkpoint["creator_transport_metrics"]
                self.assertEqual(metric["transport_calls"],len(calls))
                self.assertEqual(metric["submitted_steps"],sum(len(batch) for batch in calls))
                self.assertEqual(metric["worker_handoffs"],len(dispatched))
                self.assertEqual(metric["repair_submissions"],len(calls)-1-int(mode in ("repair","repair_twice")))
                self.assertGreater(metric["request_bytes"],0)
                self.assertIsNone(metric["judge_ms"])
                self.assertIsNone(metric["native_model_calls"])
                self.assertIsNone(metric["native_tokens_in"])
                self.assertEqual(metric["paid_model_api_calls_by_runner"],0)
                if mode in ("repair","repair_twice"):
                    self.assertEqual(checkpoint["next_step"], "evals_depth_validation")
                    self.assertIn("El PASS del paso no cierra", checkpoint["owning_chat_continuation"]["instruction"])
                    self.assertTrue(checkpoint["owning_chat_continuation"]["continuity_required"])
                elif mode not in ("hard_block", "wrong_cursor"):
                    self.assertFalse(checkpoint["owning_chat_continuation"]["terminal_response_allowed"])
                    expected_reason={"no_worker":"NATIVE_RECEIVER_NOT_CONNECTED","unchanged":"REPAIR_EVIDENCE_REPEATED_NO_MATERIAL_CHANGE","repair_fails":"REPAIR_EVIDENCE_REPEATED_NO_MATERIAL_CHANGE","server_limit":"REPAIR_NOT_AUTHORIZED_BY_RECORDER"}
                    self.assertEqual(checkpoint["dispatch_stop_reason"],expected_reason[mode])

    def test_creator_automation_chains_only_canonical_next_batch(self):
        eid = "EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001"
        def item(name):
            return {"step_id": name, "evidence_ref": "fixture://transport-only",
                    "evidence_payload": {"fixture": name}}
        first, second = item("pack_internal_depth_validation"), item("examples_depth_validation")
        payload = {"schema_version": "LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1",
                   "execution_id": eid, "steps": [first], "continuation_batches": [[second]]}
        self.event["issue"]["body"] = json.dumps(payload)
        self.assertEqual(self.check()["continuation_batches"], [[second]])
        for mode in ("clean", "wrong_cursor", "repairable", "boundary", "bad_identity"):
            self.event_path.write_text(json.dumps(self.event), encoding="utf-8")
            with self.subTest(mode=mode), patch.dict(os.environ, self.env, clear=True):
                m = runpy.run_path(str(SCRIPT), run_name="creator_automation")
                calls, tokens = [], []
                def token():
                    tokens.append("token-" + str(len(tokens) + 1))
                    return tokens[-1]
                def edge(url, body, headers):
                    calls.append((body, headers))
                    self.assertEqual(body["execution_id"], eid)
                    self.assertEqual(body["action"], "profile_native_creator_step_batch_v1")
                    next_step = second["step_id"] if len(calls) == 1 else "evals_depth_validation"
                    reply = {"outcome": "CREATOR_STEP_BATCH_RECORDED",
                             "execution_id": eid, "child_execution_id": eid,
                             "operation_code": "CREACION_PERFIL_LF",
                             "steps_recorded": 1, "next_step": next_step,
                             "child_completed": False, "continuation_disposition": "CONTINUE",
                             "cursor_source": "CANONICAL_STEP_LEDGER_READBACK"}
                    if mode == "wrong_cursor":
                        reply["next_step"] = "other_step"
                    if mode == "boundary":
                        reply["next_step"] = "pre_write_execution_binding_gate"
                    if mode == "bad_identity":
                        reply["child_execution_id"] = "WRONG"
                    if mode == "repairable":
                        reply.update(outcome="BLOCKED", failed_step=first["step_id"],
                                     next_step=first["step_id"], steps_recorded=0,
                                     continuation_disposition="RETURN_TO_WORKER_FOR_SELF_REPAIR")
                        return 409, reply
                    return 200, reply
                with patch.dict(m["main"].__globals__, {"oidc": token, "call_json": edge}), \
                        patch.object(Path, "cwd", return_value=Path(self.tmp.name)):
                    self.assertEqual(m["main"](), m["SKILL_CREATION_NATIVE_ACTION_REQUIRED"] if mode == "clean" else 1)
                self.assertEqual(len(calls), 2 if mode == "clean" else 1)
                self.assertEqual(len(tokens), len(calls))
                if mode == "clean":
                    self.assertEqual(calls[1][0]["steps"], [second])
                    self.assertNotEqual(calls[0][1], calls[1][1])
                    receipt = json.loads((Path(self.tmp.name) / "profile-native-continuation.json").read_text())
                    self.assertEqual(receipt["next_step"], "evals_depth_validation")
                    self.assertFalse(receipt["child_completed"])
        payload["continuation_batches"] = [[first]]
        self.event["issue"]["body"] = json.dumps(payload)
        with self.assertRaisesRegex(ValueError, "CREATOR_STEP_BATCH_OUT_OF_ORDER"):
            self.check()
        payload["continuation_batches"] = [[second], [second], [second]]
        self.event["issue"]["body"] = json.dumps(payload)
        with self.assertRaisesRegex(ValueError, "CREATOR_STEP_BATCH_INVALID"):
            self.check()

    def test_public_issue_receiver_strict_correlation_and_isolation(self):
        with patch.dict(os.environ, self.env, clear=True):
            m=runpy.run_path(str(SCRIPT),run_name="issue_receiver_test")
            cls=m["GitHubIssueDispatchReceiver"]
            self.assertIsNone(cls.from_environment())
            with patch.dict(os.environ,{"LF_NATIVE_DISPATCH_RECEIVER":"GITHUB_ISSUE_SANDBOX"}):
                with self.assertRaisesRegex(ValueError,"NATIVE_ISSUE_SANDBOX_TARGET_REQUIRED"):
                    cls.from_environment()
            binding={"execution_id":"EXEC-FIXTURE","cursor_step":"build","head_sha":"a"*40,
                     "dispatch_id":7,"claim_sha256":"b"*64,"contract_sha256":"c"*64}
            material="Synthetic isolated evidence"
            answer={"binding":binding,"request_comment_id":100,"material":material,
                    "material_sha256":cls.digest(material)}
            def comment(payload, **kw):
                return {"id":101,"user":{"id":42},"author_association":"OWNER",
                        "body":cls.RESPONSE+json.dumps(payload),**kw}
            self.assertEqual(cls.response_material(comment(answer),binding,100,42),answer)
            for bad in (comment(answer,user={"id":43}),comment(answer,author_association="NONE"),
                        comment(answer,id=99),comment(dict(answer,request_comment_id=99)),
                        comment(dict(answer,binding={**binding,"head_sha":"d"*40})),
                        comment(dict(answer,material_sha256="0"*64)),
                        comment(dict(answer,effect_authority=True))):
                self.assertIsNone(cls.response_material(bad,binding,100,42))

    def test_historical_identity_audit(self):
        import re
        root=SCRIPT.parents[1]
        receiver=SCRIPT.read_text().split("class GitHubIssueDispatchReceiver:",1)[1].split("def run_creator_continuation",1)[0]
        lines=(root/".github/workflows/saly-creative-order-create-pg17.yml").read_text().splitlines()
        start=lines.index("  lf-harness-native-issue-receiver:")
        end=lines.index("  lf-harness-sandbox-oidc-boundary:")
        job="\n".join(lines[start:end])
        # Reject literal issue/PR routing regardless of the historical numbers.
        fixed = re.compile(r"(?i)(?:/(?:issues|pulls?)/[1-9]\d*\b|(?:pr_number|tracking_issue)\s*[=:]\s*[\"']?[1-9]\d*\b|TRACKING_ISSUE\s*=\s*[\"']?[1-9]\d*\b|\bgh\s+pr\s+(?:view|merge|checkout)\s+[1-9]\d*\b)")
        # Positive controls prevent a vacuous matcher; fixture numbers are generated.
        example = str(len(lines) + 1)
        for literal in ("/issues/"+example, "/pulls/"+example,
                        "TRACKING_ISSUE="+example, "gh pr merge "+example):
            self.assertIsNotNone(fixed.search(literal))
        # Scan the full runtime and cognitive consumer, not just one adapter.
        # Stable source paths are protocol assets, not per-run target choices.
        consumer = root/"sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py"
        for path, source in ((str(SCRIPT), SCRIPT.read_text()),
                             (str(consumer), consumer.read_text()),
                             ("workflow", "\n".join(lines))):
            with self.subTest(path=path):
                self.assertIsNone(fixed.search(source))
                self.assertIsNone(re.search(r"#\d{3,}\b", source))
        # The focused consumer job must not select a historical branch.
        focus = next(i for i,line in enumerate(lines) if line.strip()=="lf-sandbox-native-judge-consumer-v1:")
        condition = next(line for line in lines[focus+1:] if line.strip().startswith("if:"))
        self.assertNotRegex(condition, r"github\.(?:head_ref|ref_name)\s*==")
        self.assertNotRegex(condition, r"github\.event\.pull_request\.number\s*==")
        self.assertIn("pulls/{self.pr_number}",receiver)
        self.assertIn("TRACKING_ISSUE",receiver)
        self.assertIn("TRACKING_ISSUE",job)
        self.assertNotIn("  lf-harness-timer-dispatch:",lines)
        print("GENERIC_RECEIVER_IDENTITY_STATIC_PASS")

    def test_issue_receiver_resolves_event_and_tracking_configuration(self):
        for number, issue, branch in ((7,21,"lf/alpha"),(42,99,"lf/beta"),(80,None,"fix/other")):
            with self.subTest(number=number), patch.dict(os.environ,self.env,clear=True):
                env={"LF_PROFILE_EDGE_URL":"http://127.0.0.1:1","SUPABASE_ENV":"sandbox",
                     "LF_COST_MODE":"ZERO_COST_ONLY","LF_NATIVE_DISPATCH_RECEIVER":"GITHUB_ISSUE_SANDBOX",
                     "GITHUB_EVENT_NAME":"pull_request","GITHUB_REF":f"refs/pull/{number}/merge",
                     "GITHUB_RUN_ID":"1234","GITHUB_RUN_ATTEMPT":"1","HEAD_SHA":"a"*40,
                     "GITHUB_SHA":"b"*40,"GITHUB_HEAD_REF":branch,"GH_TOKEN":"fixture"}
                if issue is not None:
                    env["TRACKING_ISSUE"]=str(issue)
                event={"number":number,"pull_request":{"number":number,"state":"open","author_association":"OWNER",
                       "body":"" if issue is not None else "<!-- LF_SANDBOX_TRACKING_ISSUE=61 -->",
                       "head":{"ref":branch,"sha":"a"*40,"repo":{"full_name":"test-owner/test-repo"}},
                       "base":{"repo":{"full_name":"test-owner/test-repo"}}}}
                self.event_path.write_text(json.dumps(event))
                with patch.dict(os.environ,env):
                    m=runpy.run_path(str(SCRIPT),run_name="generic_issue_binding")
                    receiver=m["GitHubIssueDispatchReceiver"].from_environment()
                    self.assertEqual((receiver.pr_number,receiver.issue,receiver.branch),(number,issue or 61,branch))
                    with patch.object(receiver,"gh",return_value=event["pull_request"]) as gh:
                        self.assertTrue(receiver.head_current())
                        gh.assert_called_once_with(f"repos/test-owner/test-repo/pulls/{number}")
                    if issue is None:
                        bad={**event,"pull_request":{**event["pull_request"],"body":""}}
                        self.event_path.write_text(json.dumps(bad))
                        with self.assertRaisesRegex(ValueError,"NATIVE_ISSUE_EVENT_BINDING_INVALID"):
                            m["GitHubIssueDispatchReceiver"].from_environment()
                        self.event_path.write_text(json.dumps(event))
                    else:
                        bad={**event,"pull_request":{**event["pull_request"],"body":"<!-- LF_SANDBOX_TRACKING_ISSUE=61 -->"}}
                        self.event_path.write_text(json.dumps(bad))
                        with self.assertRaisesRegex(ValueError,"NATIVE_ISSUE_EVENT_BINDING_INVALID"):
                            m["GitHubIssueDispatchReceiver"].from_environment()
                        self.event_path.write_text(json.dumps(event))
                    with patch.dict(os.environ,{"HEAD_SHA":"c"*40}):
                        with self.assertRaisesRegex(ValueError,"NATIVE_ISSUE_EVENT_BINDING_INVALID"):
                            m["GitHubIssueDispatchReceiver"].from_environment()
                    with patch.dict(os.environ,{"SUPABASE_ENV":"production"}):
                        with self.assertRaisesRegex(ValueError,"NATIVE_ISSUE_SANDBOX_TARGET_REQUIRED"):
                            m["GitHubIssueDispatchReceiver"].from_environment()

    def test_native_cognitive_readback_gates_runner_and_preserves_authority(self):
        with patch.dict(os.environ,self.env,clear=True):
            m=runpy.run_path(str(SCRIPT),run_name="native_audit_runner")
            root=SCRIPT.parents[1]/"sandbox/lf_contract_gate_test/transversal_assets"
            import sys
            saved=list(sys.path)
            try:
                sys.path[:0]=[str(root/"sandbox_construction"),str(root/"capability_selector")]
                f=runpy.run_path(str(root/"sandbox_construction/test_sandbox_native_judge_consumer_v1.py"))
            finally:
                sys.path[:]=saved
            fixture=f["specialized_readback_fixture"]
            for original,action in (("PASS","CONTINUE_CANONICAL_NEXT_CONTRACT"),
                    ("FAIL","RESOLVE_REPAIR_AUTHORITY"),("BLOCKED","RESOLVE_MISSING_EVIDENCE")):
                args=fixture(original)
                eid=args["receipt_candidate"]["execution_id"]
                step="dynamic_evaluation_step"
                req={"kind":"CREATOR_STEP_BATCH","execution_id":eid,
                     "steps":[{"step_id":step,"evidence_ref":"fixture://step","evidence_payload":{}}]}
                cp={"execution_id":eid,"operation_code":"CREACION_PERFIL_LF","blocked_handoff":{"cursor":step,"retry_allowed":True}}
                reply={"native_evaluation_required":True,"native_evaluation_readback":dict(args,step_id=step)}
                out=m["consume_creator_judgment_readback"](req,reply,cp)
                self.assertEqual(out["action"],action)
                self.assertEqual(out["advance"],original=="PASS")
                self.assertFalse(out.get("same_cursor_repair",False))
                if original=="FAIL":
                    reply.update(continuation_disposition="RETURN_TO_WORKER_FOR_SELF_REPAIR",
                        recovery_plan={"failure_guidance":{"schema_version":"LF_HARNESS_FAILURE_GUIDANCE_V1",
                            "step_id":step,"attempt_id":1,"effect_authority":False,
                            "repair_authorized":False,"judge_required":True}})
                    self.assertTrue(m["consume_creator_judgment_readback"](req,reply,cp)["same_cursor_repair"])
                # A valid receipt from another step of the same RUN is not interchangeable.
                reply["native_evaluation_readback"]=dict(fixture(original,eid,"another_step"),step_id=step)
                self.assertFalse(m["consume_creator_judgment_readback"](req,reply,cp)["advance"])
                reply["native_evaluation_readback"]=dict(fixture(original,eid,step),step_id=step)
                reply["native_evaluation_readback"]["trusted_receipt_readback"]["candidate_sha256"]="0"*64
                self.assertFalse(m["consume_creator_judgment_readback"](req,reply,cp)["advance"])
                reply["native_evaluation_readback"]["step_id"]="foreign_step"
                self.assertFalse(m["consume_creator_judgment_readback"](req,reply,cp)["advance"])
                self.assertFalse(m["consume_creator_judgment_readback"](req,{"native_evaluation_required":True},cp)["advance"])
                self.assertIsNone(m["consume_creator_judgment_readback"](req,{},cp))

    def test_harness_pre_stop_is_generic_and_never_grants_authority(self):
        with patch.dict(os.environ,self.env,clear=True):
            m=runpy.run_path(str(SCRIPT),run_name="pre_stop_generic")
            fn=m["harness_pre_stop_resolution"]
            for operation,cursor,cause in (("OPERATION_A","first","MISSING_RECEIVER"),
                    ("OPERATION_B","next","UNKNOWN_DEPENDENCY"),("OPERATION_C",None,"AUTHORITY_REQUIRED")):
                cp={"execution_id":"fixture:"+operation,"child_execution_id":"fixture:"+operation,
                    "operation_code":operation,"next_step":cursor,"next_action":"ORIGINAL"}
                out=fn(cp,cause,request_sha256="a"*64,receiver_available=True)
                self.assertEqual(out["operation_code"],operation)
                self.assertEqual(out["cursor"],cursor)
                self.assertEqual(out["failure_reason"],cause)
                self.assertEqual(out["request_sha256"],"a"*64)
                self.assertEqual(out["original_action"],"ORIGINAL")
                self.assertEqual(out["analysis_route"],"EXISTING_CONTEXTUAL_SPECIALIZED_JUDGMENT")
                self.assertIn("pre_stop_resolution_ref",out["analysis_instruction"])
                self.assertIn("TABLA DE ENFORCEMENT:",out["instruction"])
                self.assertIn("texto literal emitido",out["instruction"])
                self.assertFalse(out["terminal_response_allowed"])
                self.assertFalse(out["blocker_accredited"])
                self.assertFalse(out["effect_authority"])
                self.assertTrue(out["continue_independent_work"])

    def test_creator_canonical_specialist_receipt_no_extra_review(self):
        with patch.dict(os.environ,self.env,clear=True):
            m=runpy.run_path(str(SCRIPT),run_name="specialist_receipt")
            fn=m["consume_creator_specialized_step_readbacks"]
            eid="EXEC-SPECIALIST-FIXTURE"
            req={"execution_id":eid,"steps":[{"step_id":"first"},{"step_id":"second"}]}
            cp={"execution_id":eid,"operation_code":"CREACION_PERFIL_LF"}
            rows=[{"schema_version":"LF_CREATOR_SPECIALIZED_STEP_READBACK_V1","execution_id":eid,
                   "operation_code":"CREACION_PERFIL_LF","step_id":step,"judge_code":"SPECIALIST_"+step,
                   "result":"STEP_CLEAN_PASS","source":"CANONICAL_STEP_LEDGER_READBACK",
                   "replay":False,"effect_authority":False} for step in ("first","second")]
            reply={"specialized_judgment_readback_required":True,"specialized_judgment_readbacks":rows}
            self.assertTrue(fn(req,reply,cp)["advance"])
            for changed in ([rows[0]],[rows[1],rows[0]],[rows[0],dict(rows[1],execution_id="FOREIGN")],
                            [rows[0],dict(rows[1],result="BLOCKED")],[rows[0],dict(rows[1],effect_authority=True)]):
                self.assertFalse(fn(req,dict(reply,specialized_judgment_readbacks=changed),cp)["advance"])
            self.assertFalse(fn(req,{"code":"CREATOR_SPECIALIZED_JUDGMENT_READBACK_REQUIRED"},cp)["advance"])

    def test_creator_consumes_verified_dynamic_contract_not_presupplied_batch(self):
        eid = "EXEC-NATIVE-CREATOR-FIXTURE-005"
        first = {"step_id": "router", "evidence_ref": "fixture://first", "evidence_payload": {}}
        successor = "operational_source"
        root=SCRIPT.parents[1]/"sandbox/lf_contract_gate_test/transversal_assets"
        import sys
        saved=list(sys.path)
        try:
            sys.path[:0]=[str(root/"sandbox_construction"),str(root/"capability_selector")]
            fixture=runpy.run_path(str(root/"sandbox_construction/test_sandbox_native_judge_consumer_v1.py"))["specialized_readback_fixture"]
        finally:
            sys.path[:]=saved
        for mode in ("connected", "specialized_pass", "canonical_specialized", "canonical_missing", "no_receiver", "wrong_cursor", "recover_delivery", "authority", "reuse_mismatch", "missing_judgment"):
            with self.subTest(mode=mode), patch.dict(os.environ, self.env, clear=True):
                m = runpy.run_path(str(SCRIPT), run_name="creator_dynamic_contract")
                calls, received = [], []
                def edge(url, body, headers):
                    self.assertEqual(body["execution_id"], eid)
                    calls.append(body["steps"])
                    cursor = ("github_write" if mode == "authority" else successor) if len(calls) == 1 else "github_write"
                    separate = cursor == "github_write"
                    claim = {"source_attempt_id": 1, "build_sha256": "a"*64, "artifact_sha256": "b"*64}
                    reuse = mode == "reuse_mismatch" and not separate
                    execute = {"step_id": cursor, "judge_evidence_required": True,
                               "action": "github_write_SEPARATE_GOVERNED_GATE" if separate else "profile_native_creator_step_batch_v1",
                               "mode": "SEPARATE_GOVERNED_GATE" if separate else "SUBMIT_REUSE_CLAIM" if reuse else "BUILD_AND_SUBMIT"}
                    if separate:
                        execute["effect_authority"] = False
                    else:
                        execute.update(request_label="lf-profile-resume-governed",
                            request={"schema_version": "LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1",
                                     "execution_id": eid, "steps": [{"step_id": cursor, "evidence_ref": None,
                                         "evidence_payload": {"harness_reuse_claim": claim} if reuse else {}}]})
                        if reuse:
                            execute["harness_reuse_claim"] = claim
                    readback={"native_evaluation_required":True} if mode=="missing_judgment" else {}
                    if mode=="specialized_pass":
                        step=body["steps"][0]["step_id"]
                        readback={"native_evaluation_required":True,"native_evaluation_readback":dict(fixture("PASS",eid,step),step_id=step)}
                    if mode in ("canonical_specialized","canonical_missing"):
                        step=body["steps"][0]["step_id"]
                        readback={"specialized_judgment_readback_required":True,"specialized_judgment_readbacks":([] if mode=="canonical_missing" else [{"schema_version":"LF_CREATOR_SPECIALIZED_STEP_READBACK_V1","execution_id":eid,"operation_code":"CREACION_PERFIL_LF","step_id":step,"judge_code":"SPECIALIST_"+step,"result":"STEP_CLEAN_PASS","source":"CANONICAL_STEP_LEDGER_READBACK","replay":False,"effect_authority":False}])}
                    return 200, {**readback,
                        "outcome": "CREATOR_STEP_BATCH_RECORDED", "operation_code": "CREACION_PERFIL_LF",
                        "execution_id": eid, "child_execution_id": eid, "steps_recorded": 1,
                        "next_step": "github_write_SEPARATE_GOVERNED_GATE" if separate else cursor,
                        "child_completed": False, "continuation_disposition": "CONTINUE",
                        "cursor_source": "HARNESS_RECOVERY_PLAN_AND_LEDGER_READBACK",
                        "recovery_plan": {"schema_version": "LF_HARNESS_RECOVERY_VIEW_V1",
                            "recovery_action": "CONTINUE_SAME_EXECUTION", "cursor": cursor,
                            "judge_required_for_every_build": True, "approvals_transferred": False,
                            "pending_steps": [{"step_id": cursor, "decision": "REUSE_READY" if reuse else "BUILD",
                                               "execute": execute}]}}
                def worker(cp):
                    received.append(cp)
                    self.assertEqual(cp["execution_id"], eid)
                    self.assertEqual(cp["next_step"], successor)
                    self.assertFalse(cp["terminal_response_allowed"])
                    if mode == "recover_delivery" and len(received)==1:
                        return None
                    if mode in ("recover_delivery","wrong_cursor","reuse_mismatch") and len(received)==2:
                        recovery=cp["pre_stop_resolution"]
                        self.assertEqual(recovery["action"],"RESOLVE_CAUSE_REUSE_AND_RESUBMIT")
                        self.assertEqual(recovery["execution_id"],eid)
                        self.assertEqual(recovery["cursor"],successor)
                        self.assertIn("DISCOVER_EXISTING_CAPABILITIES_AND_VERIFIED_SOLUTIONS",recovery["required_checks"])
                        self.assertFalse(recovery["effect_authority"])
                        self.assertFalse(recovery["blocker_accredited"])
                    return [{"step_id": "wrong_step" if mode == "wrong_cursor" else successor,
                             "evidence_ref": "fixture://new-evidence",
                             "evidence_payload": {"fixture": "new"}}]
                with patch.dict(m["main"].__globals__, {"call_json": edge, "oidc": lambda: "fixture-token"}), \
                        patch.object(Path, "cwd", return_value=Path(self.tmp.name)):
                    rc = m["run_creator_continuation"]({"kind": "CREATOR_STEP_BATCH", "execution_id": eid, "steps": [first]},
                        {"authorization": "fixture"}, native_dispatch=None if mode == "no_receiver" else worker)
                self.assertEqual(rc, m["SKILL_CREATION_NATIVE_ACTION_REQUIRED"])
                self.assertEqual(len(calls), 2 if mode in ("connected", "specialized_pass", "canonical_specialized","recover_delivery") else 1)
                self.assertEqual(len(received), 0 if mode in ("no_receiver", "authority", "missing_judgment", "canonical_missing") else 2 if mode in ("wrong_cursor","reuse_mismatch","recover_delivery") else 1)
                cp = json.loads((Path(self.tmp.name)/"profile-native-continuation.json").read_text())
                self.assertEqual(cp["dispatch_status"], "ACTION_REQUIRED")
                self.assertFalse(cp["terminal_response_allowed"])
                if mode == "recover_delivery":
                    metrics=cp["creator_transport_metrics"]
                    self.assertEqual(metrics["pre_stop_resolution_count"],1)
                    self.assertEqual(metrics["pre_stop_delivery_recovered_count"],1)
                    self.assertTrue(metrics["last_pre_stop_resolution"]["delivery_recovered"])
                    self.assertFalse(metrics["last_pre_stop_resolution"]["causal_analysis_attested"])
                    self.assertEqual(metrics["transport_calls"],2)
                if mode == "specialized_pass":
                    self.assertTrue(cp["native_evaluation_continuation"]["advance"])
                    self.assertEqual(cp["next_step"],"github_write_SEPARATE_GOVERNED_GATE")
                if mode == "missing_judgment":
                    self.assertTrue(cp["ledger_readback_required"])
                    self.assertFalse(cp["user_action_required"])
                    self.assertFalse(cp["native_evaluation_continuation"]["advance"])
                    self.assertEqual(cp["next_action"], "RECOVER_SPECIALIZED_JUDGMENT_READBACK")
                    owner = cp["owning_chat_continuation"]
                    self.assertEqual(owner["enforcement_case"], "COGNITIVE_READBACK_REQUIRED")
                    self.assertEqual(owner["action"], cp["next_action"])
                    self.assertIn("no como autorización", owner["instruction"])

    def test_direct_creator_checkpoint_reuses_existing_execution_and_cannot_close(self):
        with patch.dict(os.environ, self.env, clear=True):
            m = runpy.run_path(str(SCRIPT), run_name="creator_checkpoint")
            fn = m["record_skill_creation_checkpoint"]
            eid = "EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001"
            request = {"kind": "CREATOR_STEP_BATCH", "execution_id": eid,
                       "steps": [{"step_id": "pack_internal_depth_validation"}]}
            reply = {"operation_code": "CREACION_PERFIL_LF", "execution_id": eid,
                     "child_execution_id": eid, "next_step": "examples_depth_validation",
                     "child_completed": False, "continuation_disposition": "CONTINUE",
                     "cursor_source": "CANONICAL_STEP_LEDGER_READBACK"}
            with patch.object(Path, "cwd", return_value=Path(self.tmp.name)):
                self.assertFalse(fn(request, dict(reply, child_execution_id="WRONG"), 200, True))
                self.assertFalse(fn(request, dict(reply, child_completed=True), 200, True))
                self.assertFalse(fn(request, dict(reply, operation_code="CREACION_SKILL_LF"), 200, True))
                self.assertTrue(fn(request, reply, 200, True))
                p = Path(self.tmp.name) / "profile-native-continuation.json"
                receipt = json.loads(p.read_text(encoding="utf-8"))
                self.assertEqual(receipt["operation_code"], "CREACION_PERFIL_LF")
                self.assertEqual(receipt["child_execution_id"], eid)
                self.assertEqual(receipt["status"], "CONTINUATION_REQUIRED_NOT_COMPLETE")
                self.assertEqual(receipt["next_step"], "examples_depth_validation")
                self.assertFalse(receipt["child_completed"])
                rejected = dict(reply, failed_step="pack_internal_depth_validation",
                                next_step="pack_internal_depth_validation",
                                continuation_disposition="RETURN_TO_WORKER_FOR_SELF_REPAIR")
                self.assertTrue(fn(request, rejected, 409, False))
                self.assertTrue(json.loads(p.read_text())["ledger_readback_required"])

    def test_phrase_inline_semantic_screen_is_source_bound_and_needs_no_owner_selection(self):
        """One phrase Issue carries native semantic screen; DB validates against live catalog."""
        import hashlib
        literal = ("Probar la carga masiva B2B (pantalla B2B-CARGA-002, "
                   "wizard de nueva carga; relacionadas B2B-CARGA-001 y "
                   "B2B-CARGA-007) entrando por el Router ACT-0001")
        screen = {
            "decision": "SELECTED", "selected_screen_code": "B2B-CARGA-002",
            "ambiguous_screen_codes": [], "material_ambiguities": [],
            "reason": "Wizard de nueva carga es pantalla principal; otras son relacionadas",
            "evidence_refs": [{"screen_code": "B2B-CARGA-002",
                               "evidence_field": "screen_name"},
                              {"screen_code": "B2B-CARGA-002",
                               "evidence_field": "screen_code"}],
        }
        payload = {
            "schema_version": "LF_PROFILE_RUN_FROM_PHRASE_V1",
            "request_text": literal, "executor_mode": "GPT_NATIVE",
            "stage1_decision": {"schema_version": "LF_ROUTER_STAGE1_V2",
                "texto_original": literal,"negocio_codigo":"LF",
                "es_operacion": True, "downstream_execution_allowed": False,
                "alcance": {"target_type": "PANTALLA",
                            "target_hint": "B2B-CARGA-002",
                            "resolution_status": "UNRESOLVED"}},
            "profile_semantic_decision": {"decision": "SELECTED",
                "selected_profile_code": "PERFIL-PRODUCT-DIRECTOR-LF"},
            "screen_semantic_decision": screen,
        }
        self.event["issue"]["body"] = json.dumps(payload)
        self.event_path.write_text(json.dumps(self.event), encoding="utf-8")
        self.assertEqual(self.check()["screen_semantic_decision"], screen)
        path = Path(self.tmp.name) / "profiles" / "test_profile" / "SKILL.md"
        path.parent.mkdir(parents=True)
        path.write_text("# Governed test source\n", encoding="utf-8")
        execution_id = "EXEC-PROFILE-GATE2-" + "A"*24
        actions = []
        def fake(_url, body, _headers):
            actions.append(body.copy())
            if body["action"] == "profile_native_begin_from_phrase_v1":
                self.assertNotIn("router_context", body)
                return 200, {"outcome":"NATIVE_EXECUTION_READY",
                    "result":{"status":"NATIVE_EXECUTION_READY",
                              "execution_id": execution_id,
                              "profile_code":"PERFIL-PRODUCT-DIRECTOR-LF"}}
            if body["action"] == "profile_native_source_bind_v1":
                return 200, {"outcome":"SOURCE_BINDING_REQUIRED",
                    "execution_id":execution_id,
                    "profile_code":"PERFIL-PRODUCT-DIRECTOR-LF",
                    "source_revision_required":"a"*40,
                    "target_repo":"test-owner/test-repo",
                    "target_path":"profiles/test_profile/SKILL.md",
                    "operation_plan":self._mock_operation_plan("PERFIL-PRODUCT-DIRECTOR-LF")}
            if body["action"] == "profile_native_continue_v1":
                self.assertEqual(body["screen_selection_draft"],screen)
                return 200, {"outcome":"CONTINUATION_REQUIRED",
                    "phase":"NATIVE_MODEL_INPUT_READY",
                    "execution_id":execution_id,
                    "profile_code":"PERFIL-PRODUCT-DIRECTOR-LF"}
            raise AssertionError("unexpected bridge action")
        env = {**self.env, "GITHUB_SHA":"a"*40,"GITHUB_RUN_ID":"995"}
        with patch.dict(os.environ, env, clear=True), patch("pathlib.Path.cwd",return_value=Path(self.tmp.name)):
            runner=runpy.run_path(str(SCRIPT),run_name="native_phrase_screen_test")["main"]
            with patch.dict(runner.__globals__,{"oidc":lambda:"opaque-oidc",
                                                "call_json":fake}):
                self.assertEqual(runner(),1)  # Step50 remains unproduced, not PASS
        self.assertEqual([x["action"] for x in actions],[
            "profile_native_begin_from_phrase_v1",
            "profile_native_source_bind_v1","profile_native_continue_v1"])
        cp = json.loads((Path(self.tmp.name)/"profile-native-continuation.json").read_text())
        self.assertEqual(cp["next_step"],"execute_profile")
        self.assertFalse(cp["last_run_completed"])

        # Negative: primary code must be explicitly supported by phrase AND scope.
        invalid = json.loads(json.dumps(payload))
        invalid["screen_semantic_decision"]["selected_screen_code"]="B2B-CARGA-007"
        self.event["issue"]["body"]=json.dumps(invalid)
        self.event_path.write_text(json.dumps(self.event))
        with self.assertRaisesRegex(ValueError,"SCREEN_SELECTION_UNSUPPORTED"):
            self.check()

    def test_phrase_semantic_no_match_remains_a_finding_without_screen_fabrication(self):
        phrase = "Probar una pantalla B2B no catalogada"
        request = {
            "schema_version":"LF_PROFILE_RUN_FROM_PHRASE_V1",
            "request_text":phrase,"executor_mode":"GPT_NATIVE",
            "stage1_decision":{"schema_version":"LF_ROUTER_STAGE1_V2",
                "texto_original":phrase,"negocio_codigo":"LF",
                "downstream_execution_allowed":False},
            "profile_semantic_decision":{"decision":"SELECTED",
                "selected_profile_code":"PERFIL-PRODUCT-DIRECTOR-LF"},
            "screen_semantic_decision":{
                "decision":"NO_MATCH","selected_screen_code":None,
                "ambiguous_screen_codes":[],"material_ambiguities":[],
                "reason":"Sin correspondencia semántica confirmada en catálogo",
                "evidence_refs":[]},
        }
        self.event["issue"]["body"]=json.dumps(request)
        self.assertEqual(self.check()["screen_semantic_decision"]["decision"],"NO_MATCH")


    def test_bounded_ig_409_then_step40_finding_and_no_third_ticket(self):
        """Mock native transport only; SQL authority is verified in PG fixture."""
        import datetime as dt
        literal = "Probar la carga masiva B2B"
        run = "EXEC-PROFILE-GATE2-" + "A"*24
        self.event["issue"]["body"] = json.dumps({
            "schema_version":SCHEMA,"execution_id":run})
        self.event_path.write_text(json.dumps(self.event))
        target = Path(self.tmp.name)/"profiles"/"product_director_lf"/"SKILL.md"
        target.parent.mkdir(parents=True,exist_ok=True)
        target.write_text("# Real source-bound fixture\n",encoding="utf-8")
        expires = (dt.datetime.now(dt.timezone.utc)+dt.timedelta(minutes=5)).isoformat()
        calls = []
        prepare = 0
        def fake(_url, body, _headers):
            nonlocal prepare
            calls.append(body["action"])
            if body["action"]=="profile_native_source_bind_v1":
                return 200,{"outcome":"SOURCE_BINDING_REQUIRED",
                    "execution_id":run,"profile_code":"PERFIL-PRODUCT-DIRECTOR-LF",
                    "source_revision_required":"a"*40,"target_repo":"test-owner/test-repo",
                    "target_path":"profiles/product_director_lf/SKILL.md",
                    "operation_plan":self._mock_operation_plan("PERFIL-PRODUCT-DIRECTOR-LF")}
            if body["action"]=="profile_native_continue_v1":
                prepare+=1
                if prepare<=2:
                    return 200,{"outcome":"CONTINUATION_REQUIRED",
                        "phase":"SKILL_RUNTIME_REQUIRED","execution_id":run,
                        "result":{"skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK",
                            "input_governance_runtime_request":{
                                "transport":"DIRECT_EDGE_INVOCATION",
                                "queue_required":False,"polling_required":False,
                                "ticket_expires_at":expires,
                                "request_headers":{"X-LF-Profile-Runtime-Ticket":
                                    "11111111-1111-4111-8111-111111111111"},
                                "request_body":{"action":"profile_skill_runtime_v1",
                                    "execution_id":run,"skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK"}}}}
                return 200,{"outcome":"CONTINUATION_REQUIRED",
                    "phase":"NATIVE_MODEL_INPUT_READY","execution_id":run,
                    "profile_code":"PERFIL-PRODUCT-DIRECTOR-LF",
                    "result":{"execution_write_mode":"READ_ONLY",
                              "skill_findings":[{"skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK",
                                                  "status":"SKILL_FAILED_AS_FINDING"}]}}
            if body["action"]=="profile_skill_runtime_v1":
                return 409,{"outcome":"BLOCKED",
                            "code":"IG_CONTEXT_PACK_WORKER_409"}
            raise AssertionError("Unexpected action "+body["action"])
        env={**self.env,"GITHUB_SHA":"a"*40,"GITHUB_RUN_ID":"9001"}
        with patch.dict(os.environ,env,clear=True):
            module=runpy.run_path(str(SCRIPT),run_name="bounded_ig_e2e_test")
            with patch.dict(module["main"].__globals__,{
                "oidc":lambda:"signed-oidc-test-only",
                "call_json":fake,
            }):
                with patch("pathlib.Path.cwd",return_value=Path(self.tmp.name)), \
                     patch("time.sleep",return_value=None):
                    rc=module["main"]()
        self.assertEqual(rc,1)  # No fake Step50, only native continuation
        self.assertEqual(calls.count("profile_skill_runtime_v1"),2)
        self.assertEqual(calls.count("profile_native_continue_v1"),3)
        self.assertEqual(prepare,3)
        checkpoint=json.loads((Path(self.tmp.name)/"profile-native-continuation.json").read_text())
        self.assertEqual(checkpoint["next_step"],"execute_profile")
        self.assertFalse(checkpoint["last_run_completed"])

    def test_ig_bounded_retry_and_single_refresh_guard(self):
        text = SCRIPT.read_text(encoding="utf-8")
        self.assertIn("while attempt < 2:",text)
        self.assertIn("validator_resumes > 3:",text)
        self.assertNotIn("for attempt in range(64):",text)
        self.assertIn('if code == 401:',text)
        self.assertIn('headers = {"authorization": f"Bearer {oidc()}"}',text)


if __name__ == "__main__":
    unittest.main()
