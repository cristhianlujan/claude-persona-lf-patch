#!/usr/bin/env python3
"""Generic OIDC-driven native bridge resume; never selects screens or runs a model.

One invocation follows the existing execution until the next governed semantic,
Input Governance, or native model boundary. It cannot modify product records.
"""
import ast
import hashlib
import datetime as dt
import time
import json
import os
import re
import runpy
import subprocess
import tempfile
import contextlib
from contextvars import ContextVar
from pathlib import Path, PurePosixPath
import sys
import urllib.error
import urllib.parse
import urllib.request

sys.path.insert(0, str(Path(__file__).resolve().parent))
# The workflow runs this file directly, so the repository root is not importable.
sys.path.append(str(Path(__file__).resolve().parents[1]))
import saly_p5_executor_v1  # noqa: E402

EDGE_URL = os.environ["LF_PROFILE_EDGE_URL"].rstrip("/")
AUDIENCE = "lf-profiles-governance-caller-v1"
_PRIVATE_NATIVE_REF = ContextVar("private_native_ref", default=None)
_PRIVATE_NATIVE_DIAGNOSTIC = ContextVar("private_native_diagnostic", default=None)

# Only fixed protocol codes may cross the private worktree boundary. Never
# expose a server detail, exception, unknown code, request, or private artifact.
_PRIVATE_NATIVE_REPLAY_CODES = frozenset({
    "PROFILE_NATIVE_OUTPUT_RECORD_REJECTED", "PROFILE_NATIVE_OUTPUT_SUBMISSION_INVALID",
    "PROFILE_NATIVE_OUTPUT_VALIDATOR_RECEIPT_NOT_PASS", "PRIVATE_NATIVE_OUTPUT_REFERENCE_INVALID",
    "PROFILE_BOUND_VALIDATOR_NON_JSON", "PROFILE_BOUND_VALIDATOR_NOT_PASS", "OUTPUT_SHAPE_INVALID",
    "CANONICAL_VALIDATOR_EXECUTION_FAILED", "CANONICAL_VALIDATOR_OUTPUT_INVALID",
    "CANONICAL_VALIDATOR_RESULT_UNEXPECTED", "TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING",
    "PROFILE_NATIVE_SEMANTIC_FAILURE_RECORDED", "PROFILE_NATIVE_SEMANTIC_FAILURE_ALREADY_RECORDED",
    "PROFILE_NATIVE_SEMANTIC_FAILURE_UNRECORDED", "PROFILE_NATIVE_OUTPUT_PRECHECK_FAILED",
    "PRIVATE_NATIVE_TRAIN_ACTION_SCOPE_INVALID", "PRIVATE_NATIVE_REFERENCE_SUBMISSION_INVALID",
    "PRIVATE_NATIVE_OIDC_SCOPE_UNVERIFIED", "PRIVATE_NATIVE_SEMANTIC_REFERENCE_INVALID",
    "PRIVATE_NATIVE_SEMANTIC_MATERIAL_MISMATCH", "PROFILE_NATIVE_SEMANTIC_SUBMISSION_INVALID",
    "PROFILE_CURRENT_CONTEXT_REQUIRED", "PROFILE_NATIVE_SEMANTIC_RECEIPT_NOT_PASS",
    "PROFILE_NATIVE_SEMANTIC_V3_EVIDENCE_INVALID", "PROFILE_NATIVE_SEMANTIC_V3_CHECK_FAILED",
    "PROFILE_NATIVE_ROUTER_ONLY_APPLICABILITY_INVALID", "PROFILE_NATIVE_ROUTER_DIRECT_COMPARISON_UNPROVEN",
    "PROFILE_NATIVE_SEMANTIC_RECORD_REJECTED", "PROFILE_NATIVE_REPORT_RECORD_REJECTED",
    "PROFILE_CONTINUATION_RPC_TRANSPORT_FAILED", "PROFILE_CONTINUATION_RPC_REJECTED",
    "BLOCK_PROFILE_NATIVE_SEMANTIC_INPUT_INVALID", "BLOCK_PROFILE_NATIVE_SEMANTIC_EXECUTION_INVALID",
    "BLOCK_PROFILE_NATIVE_SEMANTIC_JUDGE_NOT_PASS", "BLOCK_PROFILE_NATIVE_SEMANTIC_RECORD_REJECTED",
    "BLOCK_PROFILE_NATIVE_SEMANTIC_EXISTING_NOT_CLEAN", "BLOCK_PROFILE_NATIVE_SEMANTIC_POST_STEP_COUNT",
    "LF_STEP70_CLEAN_CONTEXT_SCOPE_INVALID", "LF_STEP70_CLEAN_CONTEXT_UPSTREAM_NOT_CLEAN",
    "LF_STEP70_CLEAN_CONTEXT_SOURCE_SHA_DRIFT", "LF_STEP70_CLEAN_CONTEXT_SEQUENCE_DRIFT",
    "LF_STEP70_CLEAN_CONTEXT_RAW_SHA_DRIFT", "LF_STEP70_CLEAN_CONTEXT_CHAIN_DRIFT",
    "LF_STEP70_CLEAN_CONTEXT_BINDING_DRIFT", "LF_STEP70_CLEAN_CONTEXT_PRODUCER_CONFIG_MISSING",
    "LF_STEP70_CLEAN_CONTEXT_JUDGE_CONTEXT_DRIFT", "LF_STEP70_CLEAN_CONTEXT_RECEIPT_NOT_VERIFIED",
    "LF_STEP70_CLEAN_CONTEXT_RAW_JSON_INVALID", "FAMILY_REUSE_SEMANTIC_REVIEW_REQUIRED",
    "PROFILE_NATIVE_LOCAL_SEMANTIC_VALIDATION_FAILED", "PRIVATE_NATIVE_NONTERMINAL",
})


_PRIVATE_REPLAY_SCRIPT = Path(__file__).resolve()


def private_native_replay_diagnostic(stage, status, reply, *, validator_ref=None):
    diagnostic = _PRIVATE_NATIVE_DIAGNOSTIC.get()
    if diagnostic is None or diagnostic:
        return
    if stage == "SEMANTIC_OR_REPORT_RECORD" and isinstance(reply, dict) and reply.get("phase") == "REPORT_RECORD":
        stage = "REPORT_RECORD"
    if stage not in ("SOURCE_BIND", "PREPARE", "OUTPUT_RECORD", "OUTPUT_VALIDATE",
                     "SEMANTIC_REVIEW", "SEMANTIC_OR_REPORT_RECORD", "REPORT_RECORD"):
        return
    # Read public literals from the original checkout, never the disposable
    # worktree containing the candidate. The bound adapter may delegate to its pack.
    sources = [_PRIVATE_REPLAY_SCRIPT]
    if validator_ref is not None:
        root = _PRIVATE_REPLAY_SCRIPT.parents[1]
        adapter = root / validator_ref
        for path in sorted(adapter.parent.glob("*.py")):
            if path.resolve().is_relative_to(adapter.parent.resolve()) and path.resolve().is_relative_to(root):
                sources.append(path)
    known = set(_PRIVATE_NATIVE_REPLAY_CODES)
    for path in sources:
        try:
            tree = ast.parse(path.read_bytes())
        except (OSError, SyntaxError, ValueError):
            continue
        for node in ast.walk(tree):
            if isinstance(node, ast.Constant) and isinstance(node.value, str):
                # Includes the constant prefix of f"CODE:{index}".
                known.add(node.value.removesuffix(":"))

    def public_code(value):
        match = re.fullmatch(r"([A-Z][A-Z0-9_]{2,79})(?::([0-9]{1,3})|:.*)?", value, re.DOTALL) if isinstance(value, str) else None
        if match and match[1] in known:
            # Keep a list index; a longer number may be a private identifier.
            return value if match[2] or ":" not in value else match[1]
        return "PRIVATE_NATIVE_UNCLASSIFIED_FAILURE"

    reason = reply.get("code") if isinstance(reply, dict) else None
    # Only the already classified RPC rejection may carry a SQLSTATE or the name it raised.
    sqlstate = reply.get("sqlstate") if isinstance(reply, dict) else None
    if (status == 409 and isinstance(reason, str) and isinstance(sqlstate, str)
            and re.fullmatch(r"[A-Z0-9]{5}", sqlstate) and reply.get("outcome") == "BLOCKED"
            and (reason == sqlstate or re.fullmatch(r"[A-Z][A-Z0-9]*_[A-Z0-9_]{1,78}", reason))):
        diagnostic.update(stage=stage, code=reason)
    else:
        diagnostic.update(stage=stage, code=public_code(reason))
    if isinstance(reply, dict):
        if stage == "SEMANTIC_REVIEW" and status == 409 and reply.get("phase") == "SEMANTIC_REPAIR_REQUIRED":
            diagnostic["semantic_repair"] = semantic_repair_fields(reply)
        codes = []
        for field in ("blocking_codes", "validator_errors"):
            values = reply.get(field)
            if isinstance(values, list):
                for value in values:
                    code = public_code(value)
                    if code not in codes:
                        codes.append(code)
        if codes:
            diagnostic["blocking_codes"] = codes
    if type(status) is int and 400 <= status <= 599:
        diagnostic["http_status"] = status

# The scoped token is present only in the exact native job; do not inherit it in validators.
_PRIVATE_NATIVE_READ_TOKEN = os.environ.pop("LF_PRIVATE_NATIVE_READ_TOKEN", "")
# Issues opened from Claude Code sessions get this exact footer appended by the platform.
ALLOWED_ISSUE_FOOTER = re.compile(
    r"\s*(---\s*_Generated by \[Claude Code\]\(https://claude\.ai/code\)_\s*)?"
)


def resolve_readback_interface(readback, result):
    """Select a compatible interface from the response of the same OIDC read."""
    selector_dir = Path(__file__).resolve().parents[1] / (
        "sandbox/lf_contract_gate_test/transversal_assets/capability_selector"
    )
    sys.path.insert(0, str(selector_dir))
    try:
        adapter = runpy.run_path(str(selector_dir / "interface_catalog_v1.py"))
    finally:
        sys.path.pop(0)
    selection = adapter["discover_from_readback"](
        readback["modular_context"]["interface"], result["modular_context"].get("discovery"),
        readback["query"]["mode"], readback["authority_execution_id"],
    )
    guidance = result["modular_context"].get("stage_need_guidance")
    stage = readback["modular_context"].get("stage")
    if (isinstance(guidance, dict) and isinstance(stage, dict)
            and readback["query"]["mode"] == "CURRENT"
            and guidance.get("schema_version") == "LF_HARNESS_STAGE_NEED_GUIDANCE_V1"
            and guidance.get("execution_id") == readback["authority_execution_id"]
            and guidance.get("requested_step") == stage.get("step_id")
            and guidance.get("read_only") is True and guidance.get("effect_authority") is False):
        disposition = guidance.get("disposition")
        next_step = guidance.get("required_next_step")
        if disposition == "DUE" and next_step == stage.get("step_id"):
            action = ("CONSUME_COMPATIBLE_MATERIAL" if selection.get("state") == "CLEAR"
                      else "ANALYZE_MISSING_OR_UNRESOLVED_NEED")
        elif disposition == "NOT_CURRENT_REQUIRED_STEP" and isinstance(next_step, str):
            action = "CONTINUE_REQUIRED_STEP_DEFER_DEPENDENCY_ACTION"
        elif disposition == "STEP_UNREGISTERED":
            action = "CORRECT_STEP_REFERENCE"
        elif disposition == "NO_REQUIRED_STEP_PENDING" and next_step is None:
            action = "VERIFY_EXISTING_CLOSURE"
        else:
            action = "REFRESH_STAGE_CONTEXT"
        selection["stage_guidance"] = {**guidance, "next_action": action,
            "mandatory_block": False, "effect_authority": False}
    return selection


def parse_issue_body(raw):
    """Parse exactly one JSON value; allow only whitespace or the known platform footer after it."""
    raw = raw.lstrip(" \t\r\n")
    if raw.startswith("```"):
        raise ValueError("PROFILE_GOVERNED_ISSUE_BODY_MARKDOWN_FORBIDDEN")
    try:
        data, end = json.JSONDecoder().raw_decode(raw)
    except json.JSONDecodeError:
        raise ValueError("PROFILE_GOVERNED_ISSUE_BODY_JSON_INVALID") from None
    if not ALLOWED_ISSUE_FOOTER.fullmatch(raw[end:]):
        raise ValueError("PROFILE_GOVERNED_ISSUE_BODY_TRAILING_DATA")
    return data


def validate_begin_context(context, mode):
    """Use the existing BEGIN builder on both transports; preserve the object."""
    helper = (Path(__file__).resolve().parents[1] / "sandbox" /
              "lf_contract_gate_test" / "profile_execution_runtime" /
              "lf_profile_begin_payload.py")
    prepare = runpy.run_path(str(helper))["prepare"]
    # The server remains responsible for the actual business policy.
    prepare(context, mode, expected_business=None)


# Only official Issue/OIDC/Edge request bodies are checked here.
# This check is pure: no Supabase call, no secret, no RAW-value diagnostic.
_LF_RAW_KEYS = {"raw", "RAW", "raw_payload", "raw_output", "raw_input", "profile_output"}
_LF_RAW_FORBIDDEN = {"semantic_receipt_sha256", "catalog_sha256", "request_sha256"}
_LF_REQUIRED_BY_ACTION = {
    "profile_native_begin_from_phrase_v1": ("request_text", "stage1_decision", "profile_semantic_decision", "executor_mode"),
    "profile_native_begin_from_context_v1": ("context", "executor_mode"),
    "profile_native_source_bind_v1": ("execution_id",),
    "profile_native_skill_invoke_v1": ("execution_id", "skill_code", "input"),
    "profile_native_skill_step_batch_v1": ("execution_id", "child_execution_id", "steps"),
    "profile_native_creator_step_batch_v1": ("execution_id", "steps"),
    "profile_native_continue_v1": ("execution_id", "source_revision", "source_digest"),
    "profile_skill_runtime_v1": ("execution_id", "skill_code"),
    "input_readiness_context_pack_runtime_v1": ("execution_id", "pantalla_id", "consumer"),
}


def transport_preflight_fault(payload):
    """Return exact invalid field path or None. Never return a RAW value."""
    def empty(value):
        return (value is None or
                isinstance(value, str) and value.strip() in ("", "{}") or
                isinstance(value, (dict, list)) and not value)

    if not isinstance(payload, dict) or not payload:
        return "$"
    if empty(payload.get("action")):
        return "action"
    required = _LF_REQUIRED_BY_ACTION.get(payload["action"], ())
    if payload["action"] == "profile_native_creator_step_batch_v1" and "component_readback" in payload:
        if set(payload) != {"action", "execution_id", "component_readback"}:
            return "component_readback"
        required = ("execution_id", "component_readback")
    if payload["action"] == "profile_native_creator_step_batch_v1" and "context_read" in payload:
        if set(payload) != {"action", "execution_id", "context_read"}:
            return "context_read"
        required = ("execution_id", "context_read")
    if payload["action"] == "profile_native_creator_step_batch_v1" and "phase4_checkpoint" in payload:
        if set(payload) != {"action", "execution_id", "phase4_checkpoint"}:
            return "phase4_checkpoint"
        required = ("execution_id", "phase4_checkpoint")
    for field in required:
        if empty(payload.get(field)):
            return field

    def raw_scan(node, path):
        if isinstance(node, dict):
            for key, value in node.items():
                full = f"{path}.{key}"
                if key in _LF_RAW_FORBIDDEN:
                    return full
                bad = raw_scan(value, full)
                if bad:
                    return bad
        elif isinstance(node, list):
            for index, value in enumerate(node):
                bad = raw_scan(value, f"{path}[{index}]")
                if bad:
                    return bad
        return None

    def walk(node, path="", depth=0):
        if depth > 18:
            return path or "$"
        if isinstance(node, dict):
            for key, value in node.items():
                p = f"{path}.{key}" if path else key
                if key in _LF_RAW_KEYS:
                    if empty(value):
                        return p
                    raw = value
                    if isinstance(value, str) and value.strip().startswith(("{", "[")):
                        try:
                            raw = json.loads(value)
                        except ValueError:
                            pass
                    if empty(raw):
                        return p
                    bad = raw_scan(raw, p)
                    if bad:
                        return bad
                elif isinstance(value, (dict, list)):
                    bad = walk(value, p, depth + 1)
                    if bad:
                        return bad
        elif isinstance(node, list):
            for index, value in enumerate(node):
                bad = walk(value, f"{path}[{index}]", depth + 1)
                if bad:
                    return bad
        return None
    return walk(payload)


def call_json(url, payload, headers=None, timeout_seconds=90):
    invalid_field = transport_preflight_fault(payload)
    if invalid_field:
        raise ValueError("PROFILE_TRANSPORT_PRECALL_INVALID:" + invalid_field)
    # Keep the established 3-argument transport contract for existing
    # callers/tests. A selected skill receives the bounded timeout implicitly.
    if isinstance(payload, dict) and payload.get("action") == "profile_skill_runtime_v1":
        timeout_seconds=18 if timeout_seconds == 90 else min(timeout_seconds,18)
    headers = {"content-type": "application/json", **(headers or {})}
    private_request = (isinstance(payload, dict) and payload.get("action") in
        ("profile_native_source_bind_v1", "profile_native_continue_v1")
        and "private_material_ref" in payload)
    temporary = private_request and bool(_PRIVATE_NATIVE_READ_TOKEN)
    if temporary:
        if url != EDGE_URL or not url.startswith("https://"):
            raise ValueError("PRIVATE_NATIVE_TOKEN_DESTINATION_INVALID")
        headers["x-lf-private-native-read-token"] = _PRIVATE_NATIVE_READ_TOKEN
    req = urllib.request.Request(
        url, data=json.dumps(payload).encode("utf-8"), headers=headers, method="POST"
    )
    try:
        # Never forward the short-lived token across an HTTP redirect.
        if temporary:
            class NoRedirect(urllib.request.HTTPRedirectHandler):
                def redirect_request(self, *args, **kwargs):
                    return None
            open_request = urllib.request.build_opener(NoRedirect()).open
        else:
            open_request = urllib.request.urlopen
        with open_request(req, timeout=timeout_seconds) as response:
            return response.status, json.load(response)
    except urllib.error.HTTPError as exc:
        try:
            result = json.load(exc)
        except ValueError:
            result = {"code": "NON_JSON_HTTP_FAILURE"}
        return exc.code, result
    except (TimeoutError, urllib.error.URLError) as exc:
        # Skill runtime is non-blocking: preserve bounded timeout as a finding
        # through the existing DB ticket exhaustion bridge. Never claim READY.
        if timeout_seconds != 90:
            return 0, {
                "outcome": "BLOCKED", "code": "SKILL_RUNTIME_NETWORK_OR_DEADLINE",
                "error_type": type(exc).__name__,
                "production_authorized": False, "promotion_authorized": False
            }
        raise


def oidc():
    request_url = os.environ["ACTIONS_ID_TOKEN_REQUEST_URL"]
    request_token = os.environ["ACTIONS_ID_TOKEN_REQUEST_TOKEN"]
    delim = "&" if "?" in request_url else "?"
    url = f"{request_url}{delim}audience={urllib.parse.quote(AUDIENCE)}"
    req = urllib.request.Request(url, headers={"authorization": f"Bearer {request_token}"})
    with urllib.request.urlopen(req, timeout=30) as response:
        return json.load(response)["value"]



def governed_direct_gate2_dispatch():
    """The already-governed GitHub workflow_dispatch replaces manual Issue entry.

    GitHub Actions obtains its own OIDC. Nothing here mints authority, changes
    Router Gate2, or bypasses the Edge's current DB admission.
    """
    if os.environ.get("GITHUB_EVENT_NAME") != "workflow_dispatch":
        raise ValueError("PROFILE_DIRECT_GATE2_EVENT_INVALID")
    if os.environ.get("GITHUB_REF") != "refs/heads/main":
        raise ValueError("PROFILE_DIRECT_GATE2_MAIN_ONLY")
    event_path = Path(os.environ["GITHUB_EVENT_PATH"])
    event = json.loads(event_path.read_text(encoding="utf-8"))
    inputs = event.get("inputs")
    if (not isinstance(inputs, dict)
        or inputs.get("action") != "begin-native-profile"
        or os.environ.get("PROFILE_EXECUTION_ID", "").strip()
        or inputs.get("execution_id", "").strip()):
        raise ValueError("PROFILE_DIRECT_GATE2_ACTION_OR_RUN_INVALID")
    raw = os.environ.get("PROFILE_ROUTER_GATE2_JSON", "").strip()
    if (not raw or len(raw.encode("utf-8")) > 55000
        or raw != inputs.get("router_context_json")):
        raise ValueError("PROFILE_DIRECT_GATE2_SOURCE_BINDING_INVALID")
    try:
        ctx = json.loads(raw)
    except (TypeError, json.JSONDecodeError) as exc:
        raise ValueError("PROFILE_DIRECT_GATE2_JSON_INVALID") from exc
    try:
        validate_begin_context(ctx, "GPT_NATIVE")
    except ValueError as exc:
        raise ValueError("PROFILE_DIRECT_GATE2_CONTRACT_INVALID:" + str(exc)) from None
    return {"kind": "BEGIN", "router_context": ctx, "executor_mode": "GPT_NATIVE"}


def valid_private_native_ref(ref):
    return (isinstance(ref,dict) and set(ref)=={"repository","repository_id","commit","sha256","kind"}
            and isinstance(ref.get("repository"),str)
            and bool(re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+",ref["repository"]))
            and all(x not in (".","..") for x in ref["repository"].split("/"))
            and type(ref.get("repository_id")) is int and 0<ref["repository_id"]<=9007199254740991
            and isinstance(ref.get("commit"),str) and bool(re.fullmatch(r"[0-9a-f]{40}",ref["commit"]))
            and isinstance(ref.get("sha256"),str) and bool(re.fullmatch(r"[0-9a-f]{64}",ref["sha256"]))
            and ref.get("kind") in ("profile_output","semantic_judge_review"))


def private_source_repository(request, canonical_repository):
    """Select only an exact same-owner reference; never request a broad App token."""
    if not isinstance(request, dict) or request.get("kind") != "PRIVATE_NATIVE_REFERENCE":
        return ""
    ref = request.get("ref")
    if not valid_private_native_ref(ref):
        raise ValueError("PRIVATE_NATIVE_REFERENCE_INVALID")
    owner, name = ref["repository"].split("/")
    if owner != canonical_repository.split("/")[0] or ref["repository"] == canonical_repository:
        raise ValueError("PRIVATE_NATIVE_OWNER_MISMATCH")
    return name


def private_native_evidence_ref(execution_id, ref):
    filename=("profile-native-output.json" if ref["kind"]=="profile_output"
              else "profile-semantic-judge.json")
    return f'github-private://{ref["repository"]}@{ref["commit"]}/native-evidence/{execution_id}/{filename}#sha256={ref["sha256"]}'


def run_private_native_reference(request):
    """Reuse the original runner inside a disposable exact checkout.
    No private bytes, validator logs, plan, or semantic receipt reach the workflow's
    predefined public artifact paths. Only a bounded status crosses that boundary.
    """
    eid,ref=request["execution_id"],request["ref"]
    root=Path.cwd().resolve()
    diagnostic={}
    def status(code,rc=1):
        receipt={"phase":"PRIVATE_NATIVE_REFERENCE","execution_id":eid,"code":code,
                 "source_sha256":ref.get("sha256") if isinstance(ref,dict) else None,"workflow_run_id":os.getenv("GITHUB_RUN_ID"),
                 "workflow_sha":os.getenv("GITHUB_SHA"),"material_public":False,
                 "effect_authority":False}
        if rc != 0 and diagnostic:
            if "next_step" in diagnostic:
                receipt.update(code="PRIVATE_NATIVE_CONTINUATION_REQUIRED", next_step=diagnostic["next_step"])
            elif diagnostic.get("code") == "PRIVATE_NATIVE_NONTERMINAL":
                receipt["code"] = "PRIVATE_NATIVE_NONTERMINAL"
            elif diagnostic.get("http_status", 0) >= 500:
                # The server or its transport failed: nobody judged the submission.
                receipt.update(code="PRIVATE_NATIVE_REPLAY_BLOCKED", replay_diagnostic=diagnostic)
            else:
                # A rejected 70 may direct a retry at 50. Keep it distinct from normal continuation.
                receipt.update(diagnostic.pop("semantic_repair", {}))
                receipt["replay_diagnostic"] = diagnostic
                step = {"SOURCE_BIND":30, "PREPARE":40, "OUTPUT_RECORD":50, "OUTPUT_VALIDATE":50,
                        "SEMANTIC_REVIEW":70, "SEMANTIC_OR_REPORT_RECORD":70, "REPORT_RECORD":80}[diagnostic["stage"]]
                receipt.update(code="PRIVATE_NATIVE_REJECTED", failed_step=step)
        (root/"profile-native-continuation.json").write_text(json.dumps(receipt,sort_keys=True)+"\n")
        print(json.dumps(receipt,sort_keys=True))
        return rc
    if not valid_private_native_ref(ref):
        return status("PRIVATE_NATIVE_REFERENCE_INVALID")
    if os.getenv("LF_PRIVATE_NATIVE_TEMPORARY_REQUIRED") == "true" and not _PRIVATE_NATIVE_READ_TOKEN:
        return status("GITHUB_INSTALLATION_TOKEN_UNAVAILABLE")
    try:
        code,reply=call_json(EDGE_URL,{"action":"profile_native_source_bind_v1",
            "execution_id":eid,"private_material_ref":ref},{"authorization":f"Bearer {oidc()}"})
    except Exception:
        return status("PRIVATE_NATIVE_REFERENCE_READBACK_UNAVAILABLE")
    expected=private_native_evidence_ref(eid,ref)
    if (code!=200 or not isinstance(reply,dict) or reply.get("outcome")!="PRIVATE_NATIVE_MATERIAL_READY"
        or reply.get("execution_id")!=eid or reply.get("ref")!=ref or reply.get("evidence_ref")!=expected
        or reply.get("effect_authority") is not False or not isinstance(reply.get("material"),dict)):
        known={"PRIVATE_NATIVE_OIDC_SCOPE_UNVERIFIED","PRIVATE_NATIVE_TEMPORARY_TOKEN_SCOPE_INVALID","PRIVATE_NATIVE_REFERENCE_INVALID",
               "PRIVATE_NATIVE_REFERENCE_READBACK_UNAVAILABLE","PRIVATE_NATIVE_REFERENCE_REQUEST_INVALID",
               "GITHUB_INSTALLATION_TOKEN_UNAVAILABLE","GITHUB_INSTALLATION_REPOSITORY_UNVERIFIED",
               "GITHUB_INSTALLATION_REPOSITORY_MISMATCH","GITHUB_INSTALLATION_TOKEN_SCOPE_MISMATCH","PRIVATE_NATIVE_REPOSITORY_UNVERIFIED","PRIVATE_NATIVE_OWNER_MISMATCH",
               "PRIVATE_NATIVE_CONTENT_INVALID","PRIVATE_NATIVE_DIGEST_MISMATCH","PRIVATE_NATIVE_MATERIAL_INVALID",
               "PRIVATE_NATIVE_CONTENT_403","PRIVATE_NATIVE_CONTENT_404","GITHUB_AUTH_READBACK_401","GITHUB_AUTH_READBACK_403"}
        reason=reply.get("code") if isinstance(reply,dict) else None
        return status(reason if isinstance(reason,str) and reason in known else "PRIVATE_NATIVE_REFERENCE_READBACK_UNAVAILABLE")
    # Worktree uses only the workflow's already checked-out commit; no remote Git
    # and no private Actions. The upload action uses paths under the public cwd.
    result=1
    try:
        sha=os.environ["GITHUB_SHA"]
        head=subprocess.run(["git","rev-parse","HEAD"],cwd=root,stdout=subprocess.PIPE,
                            stderr=subprocess.DEVNULL,check=True,text=True).stdout.strip()
        if head!=sha or not re.fullmatch(r"[0-9a-f]{40}",sha):
            return status("PRIVATE_NATIVE_CHECKOUT_MISMATCH")
        with tempfile.TemporaryDirectory(prefix="lf-private-native-",dir=os.getenv("RUNNER_TEMP")) as tmp:
            checkout=Path(tmp)/"checkout"
            if checkout.is_relative_to(root):
                return status("PRIVATE_NATIVE_CHECKOUT_NOT_ISOLATED")
            subprocess.run(["git","worktree","add","--detach",str(checkout),sha],cwd=root,
                           stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,check=True)
            old_umask=os.umask(0o077)
            try:
                os.chdir(checkout)
                # Exception text and subprocess output may contain protected material.
                # Both Python and inherited file descriptors are silenced during replay.
                with open(os.devnull,"w") as sink:
                    sys.stdout.flush(); sys.stderr.flush()
                    saved=(os.dup(1),os.dup(2))
                    try:
                        os.dup2(sink.fileno(),1); os.dup2(sink.fileno(),2)
                        with contextlib.redirect_stdout(sink),contextlib.redirect_stderr(sink):
                            material=reply["material"]
                            private_token=_PRIVATE_NATIVE_REF.set(ref)
                            diagnostic_token=_PRIVATE_NATIVE_DIAGNOSTIC.set(diagnostic)
                            try:
                                result=main((eid,"",material if ref["kind"]=="profile_output" else None,
                                             material if ref["kind"]=="semantic_judge_review" else None))
                            finally:
                                _PRIVATE_NATIVE_DIAGNOSTIC.reset(diagnostic_token)
                                _PRIVATE_NATIVE_REF.reset(private_token)
                    finally:
                        os.dup2(saved[0],1); os.dup2(saved[1],2)
                        os.close(saved[0]); os.close(saved[1])
            finally:
                os.chdir(root); os.umask(old_umask)
                subprocess.run(["git","worktree","remove","--force",str(checkout)],cwd=root,
                               stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,check=True)
    except Exception:
        return status("PRIVATE_NATIVE_REPLAY_BLOCKED")
    return status("PRIVATE_NATIVE_REPLAY_COMPLETED" if result==0 else "PRIVATE_NATIVE_REPLAY_BLOCKED",result)


def governed_request():
    """Accept only explicit, bounded issue data or authorized dispatch inputs."""
    mode = os.getenv("LF_PROFILE_RESUME_REQUEST_MODE")
    if mode == "DISPATCH_BEGIN":
        return governed_direct_gate2_dispatch()
    if mode == "DISPATCH":
        raw_output = os.getenv("PROFILE_OUTPUT_JSON", "").strip()
        parsed_output = json.loads(raw_output) if raw_output else None
        if parsed_output is not None and not isinstance(parsed_output, dict):
            raise ValueError("PROFILE_GOVERNED_DISPATCH_OUTPUT_INVALID")
        raw_semantic = os.getenv("PROFILE_SEMANTIC_REVIEW_JSON", "").strip()
        parsed_semantic = json.loads(raw_semantic) if raw_semantic else None
        if parsed_semantic is not None and not isinstance(parsed_semantic, dict):
            raise ValueError("PROFILE_GOVERNED_DISPATCH_SEMANTIC_INVALID")
        return (
            os.environ["PROFILE_EXECUTION_ID"],
            os.getenv("PROFILE_SCREEN_SELECTION_DRAFT_JSON", "").strip(),
            parsed_output,
            parsed_semantic,
        )
    if mode != "ISSUE":
        raise ValueError("PROFILE_GOVERNED_REQUEST_MODE_INVALID")

    event_path = os.environ["GITHUB_EVENT_PATH"]
    event = json.loads(Path(event_path).read_text(encoding="utf-8"))
    issue = event.get("issue", {})
    label = event.get("label", {})
    expected_url = "https://api.github.com/repos/" + os.environ["GITHUB_REPOSITORY"]
    if (
        os.environ.get("GITHUB_EVENT_NAME") != "issues"
        or event.get("action") != "labeled"
        or label.get("name") != "lf-profile-resume-governed"
        or issue.get("state") != "open"
        or issue.get("pull_request") is not None
        or issue.get("repository_url") != expected_url
    ):
        raise ValueError("PROFILE_GOVERNED_ISSUE_TRIGGER_INVALID")

    raw = issue.get("body")
    if not isinstance(raw, str) or len(raw) > 65536:  # GitHub's own Issue body maximum
        raise ValueError("PROFILE_GOVERNED_ISSUE_REQUEST_BODY_INVALID")
    data = parse_issue_body(raw)
    # SALY P5 is not an operation of the profile Issue transport.
    if saly_p5_executor_v1.is_p5(data):
        raise ValueError("SALY_P5_ISSUE_TRANSPORT_RETIRED")
    # The selected profile may BEGIN through this EXISTING governed workflow.
    # Router never dispatches this. Carry only validated context, never a
    # Supabase service_role secret or any credential in the issue payload.
    if isinstance(data, dict) and data.get("schema_version") == "LF_PROFILE_NATIVE_BEGIN_REQUEST_V1":
        if set(data) != {"schema_version", "router_context", "executor_mode"}:
            raise ValueError("PROFILE_NATIVE_BEGIN_SCHEMA_INVALID")
        context = data.get("router_context")
        mode = data.get("executor_mode")
        if (not isinstance(context, dict)
            or context.get("schema_version") != "LF_ROUTER_EXECUTION_PIPELINE_V1"
            or context.get("status") != "GATE2_DERIVED_PENDING_GOVERNED_ADMISSION"
            or context.get("transport_mode") != "CONTEXT_TRANSPORT"
            or mode not in {"GPT_NATIVE", "CLAUDE_NATIVE"}
            or len(json.dumps(context)) > 55000):
            raise ValueError("PROFILE_NATIVE_BEGIN_CONTEXT_INVALID")
        validate_begin_context(context, mode)
        return {"kind": "BEGIN", "router_context": context, "executor_mode": mode}
    if isinstance(data, dict) and data.get("schema_version") == "LF_PROFILE_RUN_FROM_PHRASE_V1":
        # The only Issue entry is the literal owner phrase plus semantic
        # judgments authored by the native Router context, NOT a Gate2 blob.
        required = {"schema_version", "request_text", "stage1_decision",
                    "profile_semantic_decision", "executor_mode"}
        allowed = required | {"screen_semantic_decision"}
        if not required.issubset(data) or not set(data).issubset(allowed):
            raise ValueError("PROFILE_PHRASE_SCHEMA_INVALID")
        text = data["request_text"]
        stage1 = data["stage1_decision"]
        semantic = data["profile_semantic_decision"]
        mode = data["executor_mode"]
        if (not isinstance(text,str) or not 1 <= len(text.strip()) <= 8000
            or not isinstance(stage1,dict) or len(json.dumps(stage1)) > 12000
            or stage1.get("schema_version") != "LF_ROUTER_STAGE1_V2"
            or stage1.get("texto_original") != text
            or not isinstance(stage1.get("negocio_codigo"), str)
            or not stage1["negocio_codigo"].strip()
            or stage1.get("downstream_execution_allowed") is not False
            or not isinstance(semantic,dict) or len(json.dumps(semantic)) > 12000
            or semantic.get("decision") != "SELECTED"
            or not isinstance(semantic.get("selected_profile_code"),str)
            or mode not in {"GPT_NATIVE","CLAUDE_NATIVE"}):
            raise ValueError("PROFILE_PHRASE_SEMANTIC_INVALID")
        # The screen judgment is authored in the same native Issue as the
        # Router semantic judgment. The canonical DB selector still validates
        # source/currentness; this is NOT a deterministic selection by hint.
        screen = data.get("screen_semantic_decision")
        if screen is not None:
            if not isinstance(screen,dict) or set(screen)-{
                    "decision","selected_screen_code","ambiguous_screen_codes",
                    "material_ambiguities","reason","evidence_refs"}:
                raise ValueError("PROFILE_PHRASE_SCREEN_DECISION_SHAPE_INVALID")
            decision = screen.get("decision")
            if (decision not in ("SELECTED","NO_MATCH")
                or not isinstance(screen.get("reason"),str)
                or not screen["reason"].strip()
                or not isinstance(screen.get("evidence_refs"),list)
                or not isinstance(screen.get("ambiguous_screen_codes",[]),list)
                or not isinstance(screen.get("material_ambiguities",[]),list)):
                raise ValueError("PROFILE_PHRASE_SCREEN_DECISION_INVALID")
            if decision=="SELECTED":
                code = screen.get("selected_screen_code")
                hint = stage1.get("alcance",{}).get("target_hint") if isinstance(stage1.get("alcance"),dict) else None
                if (not isinstance(code,str) or not re.fullmatch(r"[A-Z0-9]+(?:-[A-Z0-9]+)+",code)
                    or code not in text or code != hint
                    or not screen["evidence_refs"]
                    or any(not isinstance(x,dict) or x.get("screen_code") != code
                           or x.get("evidence_field") not in ("screen_code","screen_name","module_code","app_shell_code","match")
                           for x in screen["evidence_refs"])
                    or screen.get("ambiguous_screen_codes",[])!=[]
                    or screen.get("material_ambiguities",[])!=[]):
                    raise ValueError("PROFILE_PHRASE_SCREEN_SELECTION_UNSUPPORTED")
            elif (screen.get("selected_screen_code") not in (None,"")
                  or screen.get("ambiguous_screen_codes",[])!=[]):
                raise ValueError("PROFILE_PHRASE_SCREEN_NO_MATCH_INVALID")
        return {"kind":"PHRASE_BEGIN", "request_text":text,
            "stage1_decision":stage1, "profile_semantic_decision":semantic,
            "screen_semantic_decision":screen, "executor_mode":mode}
    # A read-only profile invokes a governed skill through its own route. The server uses the
    # authenticated execution as the parent and the skill invoker checks authority and inputs.
    if isinstance(data, dict) and data.get("schema_version") == "LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1":
        if set(data) - {"schema_version", "execution_id", "skill_code", "input", "skill_semantic_decision"} or not {"schema_version", "execution_id", "skill_code", "input"}.issubset(data):
            raise ValueError("PROFILE_SKILL_INVOKE_SCHEMA_INVALID")
        execution_id, skill, skill_input = data["execution_id"], data["skill_code"], data["input"]
        if (not isinstance(execution_id, str) or not re.fullmatch(r"EXEC-PROFILE-GATE2-[A-Za-z0-9]{8,64}", execution_id)
                or not isinstance(skill, str) or not re.fullmatch(r"[A-Z][A-Z0-9_]{2,63}", skill)
                or not isinstance(skill_input, dict) or len(json.dumps(skill_input)) > 50000):
            raise ValueError("PROFILE_SKILL_INVOKE_REQUEST_INVALID")
        semantic = data.get("skill_semantic_decision")
        if semantic is not None and (not isinstance(semantic, dict) or len(json.dumps(semantic)) > 12000):
            raise ValueError("PROFILE_SKILL_INVOKE_SEMANTIC_INVALID")
        return {"kind": "SKILL_INVOKE", "execution_id": execution_id, "skill_code": skill,
                "input": skill_input, "skill_semantic_decision": semantic}
    # Reuse the SAME profile Issue/OIDC/Edge lane for one bounded,
    # sequential batch of the ALREADY OPENED governed skill child.
    # This never opens another RUN and cannot provide signer/role credentials.
    # Adaptive Harness lifecycle (claim, owner, status, stage context, transition decision) through the
    # same native lane. Edge binds the OIDC run as authority and hashes the request; the body cannot.
    if isinstance(data, dict) and data.get("schema_version") == "LF_NUCLEO_RULE_REQUEST_V1":
        helper = runpy.run_path(str(Path(__file__).resolve().parents[1] / "sandbox/lf_contract_gate_test/transversal_assets/validation_report/validation_report.py"))
        batch = "reglas" in data
        domains = ["envelope", "negocio", "payload"]
        if not batch:
            domains.extend(["operation", "rule", "version", "hash"])
        report = helper["ValidationReport"](domains, name="nucleo_rule_issue")
        report.check("negocio", data.get("negocio", "plataforma") in ("plataforma", "lf_ops", "saly"),
                     "NUCLEO_BUSINESS_INVALID", "Indicar plataforma, lf_ops o saly.")
        fields = set(data) - {"negocio"}
        bounded = len(json.dumps(data, ensure_ascii=False, separators=(",", ":")).encode("utf-8")) <= 65536
        if batch:
            # The RPC owns per-row G05 and recovery. A bad row cannot suppress its siblings.
            report.check("envelope", fields == {"schema_version", "reglas"},
                         "NUCLEO_REQUEST_SCHEMA_INVALID", "Indicar un negocio para todo el lote.")
            report.check("payload", bounded and isinstance(data["reglas"], list) and bool(data["reglas"]),
                         "NUCLEO_REQUEST_PAYLOAD_INVALID", "Enviar una lista no vacía dentro del límite.")
        else:
            report.check("envelope", fields - {"catalogo"} == {"schema_version","op","regla","expected_version","expected_hash","payload"},
                         "NUCLEO_REQUEST_SCHEMA_INVALID", "Corregir campos del Issue.")
            report.check("operation", data.get("op") in ("proponer","promover","deprecar","juzgar","modulo_proponer","modulo_aprobar"), "NUCLEO_REQUEST_OP_INVALID", "Usar la puerta autorizada.")
            report.check("rule", isinstance(data.get("regla"),str) and bool(re.fullmatch(r"[A-Z][A-Z0-9_-]{1,159}",data["regla"])), "NUCLEO_REQUEST_RULE_INVALID", "Indicar código de regla.")
            version = data.get("expected_version")
            report.check("version", type(version) is int and 0 <= version <= 999999999, "NUCLEO_REQUEST_VERSION_INVALID", "Indicar revisión vigente.")
            h = data.get("expected_hash")
            report.check("hash", (version==0 and h is None) or (type(version) is int and version>0 and isinstance(h,str) and bool(re.fullmatch(r"[0-9a-f]{64}",h))), "NUCLEO_REQUEST_HASH_INVALID", "Recuperar hash de paquete vigente.")
            report.check("payload", isinstance(data.get("payload"), dict) and bounded,
                         "NUCLEO_REQUEST_PAYLOAD_INVALID", "Enviar objeto de puerta dentro del límite.")
        report.raise_if_failed()
        return {"kind":"NUCLEO_RULE","payload":data}
    if isinstance(data, dict) and data.get("schema_version") == "LF_HARNESS_LIFECYCLE_REQUEST_V1":
        if data.get("op") == "recorded_step_repair_claim":
            if (set(data) != {"schema_version","op","execution_id","step_id","source_receipt_sha256"}
                    or any(not isinstance(data.get(k),str) or not re.fullmatch(p,data[k]) for k,p in (
                        ("execution_id",r"[A-Za-z0-9:._-]{3,200}"),("step_id",r"[a-z][a-z0-9_]{1,80}"),
                        ("source_receipt_sha256",r"[a-f0-9]{64}")))):
                raise ValueError("PROFILE_GOVERNED_ISSUE_BODY_HARNESS_LIFECYCLE_INVALID")
            return {"kind":"HARNESS_LIFECYCLE","payload":{k:v for k,v in data.items() if k!="schema_version"}}
        if data.get("op") in ("agent_bind", "agent_claim", "agent_result"):
            keys = {"schema_version","op","execution_id","lane","owner"}
            if data["op"] == "agent_result":
                keys.add("agent_result")
            if (set(data) != keys or any(not isinstance(data.get(k), str) or not re.fullmatch(p, data[k]) for k,p in (
                        ("execution_id",r"[A-Za-z0-9:._-]{3,200}"), ("lane",r"[A-Za-z0-9_:@./-]{1,160}"),
                        ("owner",r"[A-Za-z0-9:._#-]{3,160}")))
                    or len(json.dumps(data,ensure_ascii=False).encode("utf-8"))>30000
                    or (data["op"]=="agent_result" and not isinstance(data.get("agent_result"),dict))):
                raise ValueError("PROFILE_GOVERNED_ISSUE_BODY_HARNESS_LIFECYCLE_INVALID")
            return {"kind":"HARNESS_LIFECYCLE","payload":{k:v for k,v in data.items() if k!="schema_version"}}
        if data.get("op") == "agent_resolve":
            if (set(data) != {"schema_version","op","execution_id","lane","owner"}
                    or any(not isinstance(data.get(k), str) or not re.fullmatch(p, data[k]) for k,p in (
                        ("execution_id",r"[A-Za-z0-9:._-]{3,200}"), ("lane",r"[A-Za-z0-9_:@./-]{1,160}"),
                        ("owner",r"[A-Za-z0-9:._#-]{3,160}")))):
                raise ValueError("PROFILE_GOVERNED_ISSUE_BODY_HARNESS_LIFECYCLE_INVALID")
            return {"kind":"HARNESS_LIFECYCLE","payload":{k:v for k,v in data.items() if k!="schema_version"}}
        if data.get("op") == "artifact_ref":
            ref = data.get("artifact_ref")
            if (set(data) != {"schema_version","op","execution_id","artifact_ref"}
                    or not isinstance(data.get("execution_id"), str)
                    or not re.fullmatch(r"[A-Za-z0-9:._-]{3,200}", data["execution_id"])
                    or not isinstance(ref, dict) or set(ref) != {"key","sha256"}
                    or not isinstance(ref.get("key"), str) or not re.fullmatch(r"typed:[A-Za-z0-9_.:-]{1,194}", ref["key"])
                    or not isinstance(ref.get("sha256"), str) or not re.fullmatch(r"[0-9a-f]{64}", ref["sha256"])):
                raise ValueError("PROFILE_GOVERNED_ISSUE_BODY_HARNESS_LIFECYCLE_INVALID")
            return {"kind":"HARNESS_LIFECYCLE","payload":{k:v for k,v in data.items() if k!="schema_version"}}
        allowed = {"schema_version", "op", "execution_id", "step_id", "event", "lane", "owner",
                   "facts", "evidence_refs", "event_id", "ci_run_id"}
        if set(data) - allowed or data.get("op") not in (
                "dispatch_status", "dispatch_claim", "owner_declare", "stage_context", "transition_decide"):
            raise ValueError("PROFILE_GOVERNED_ISSUE_BODY_HARNESS_LIFECYCLE_INVALID")
        if ("ci_run_id" in data and (data.get("op") != "transition_decide"
                or type(data["ci_run_id"]) not in (str, int)
                or not re.fullmatch(r"[1-9][0-9]{0,14}", str(data["ci_run_id"])))) or (
                isinstance(data.get("facts"),dict) and set(data["facts"]) &
                {"ci_run_observation","d06_ci_server","ci_run_id","verified","source_verified","expected_subject","admitted_recovery","recovery_handoff","successor_proof"}):
            raise ValueError("PROFILE_GOVERNED_ISSUE_BODY_HARNESS_LIFECYCLE_INVALID")
        if len(json.dumps(data)) > 30000:
            raise ValueError("PROFILE_GOVERNED_ISSUE_BODY_HARNESS_LIFECYCLE_TOO_LARGE")
        return {"kind": "HARNESS_LIFECYCLE",
                "payload": {k: v for k, v in data.items() if k != "schema_version"}}
    if isinstance(data, dict) and data.get("schema_version") == "LF_CREATOR_PHASE4_CHECKPOINT_REQUEST_V1":
        if set(data) != {"schema_version", "execution_id", "checkpoint"}:
            raise ValueError("CREATOR_PHASE4_CHECKPOINT_SCHEMA_INVALID")
        execution_id, checkpoint = data["execution_id"], data["checkpoint"]
        if (not isinstance(execution_id, str) or not re.fullmatch(r"EXEC-[A-Za-z0-9_-]{10,123}", execution_id)
                or not isinstance(checkpoint, dict) or len(json.dumps(checkpoint, ensure_ascii=False)) > 40000):
            raise ValueError("CREATOR_PHASE4_CHECKPOINT_INPUT_INVALID")
        return {"kind": "CREATOR_PHASE4_CHECKPOINT", "execution_id": execution_id, "checkpoint": checkpoint}
    if isinstance(data, dict) and data.get("schema_version") == "LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1":
        if "component_readback" in data:
            execution_id, readback = data.get("execution_id"), data["component_readback"]
            if (set(data) != {"schema_version", "execution_id", "component_readback"}
                    or not isinstance(execution_id, str) or not re.fullmatch(r"EXEC-[A-Za-z0-9_-]{10,123}", execution_id)
                    or not isinstance(readback, dict) or not readback
                    or len(json.dumps(readback, ensure_ascii=False).encode("utf-8")) > 52000):
                raise ValueError("CREATOR_COMPONENT_READBACK_INPUT_INVALID")
            return {"kind": "CREATOR_COMPONENT_READBACK", "execution_id": execution_id, "component_readback": readback}
        if "context_read" in data:
            execution_id, context = data.get("execution_id"), data["context_read"]
            if (set(data) != {"schema_version", "execution_id", "context_read"}
                    or not isinstance(execution_id, str) or not re.fullmatch(r"EXEC-[A-Za-z0-9_-]{10,123}", execution_id)
                    or not isinstance(context, dict) or not set(context) <= {"for_step_id", "source_step_ids", "keys"}
                    or not {"for_step_id", "source_step_ids"} <= set(context)
                    or len(json.dumps(context, ensure_ascii=False).encode("utf-8")) > 12000):
                raise ValueError("CREATOR_CONTEXT_READ_INPUT_INVALID")
            return {"kind": "CREATOR_CONTEXT_READ", "execution_id": execution_id, "context_read": context}
        required = {"schema_version", "execution_id", "steps"}
        if not required <= set(data) or set(data) - required - {"continuation_batches"}:
            raise ValueError("CREATOR_STEP_BATCH_SCHEMA_INVALID")
        execution_id, steps = data["execution_id"], data["steps"]
        extra = data.get("continuation_batches", [])
        if (not isinstance(execution_id, str) or not re.fullmatch(r"EXEC-[A-Za-z0-9_-]{10,123}", execution_id)
                or not isinstance(extra, list) or len(extra) > 2
                or any(not isinstance(batch, list) or not 1 <= len(batch) <= 7
                       for batch in [steps, *extra])
                or len(json.dumps([steps, *extra], ensure_ascii=False)) > 52000):
            raise ValueError("CREATOR_STEP_BATCH_INVALID")
        names = []
        for step in [item for batch in [steps, *extra] for item in batch]:
            if not isinstance(step, dict) or set(step) != {"step_id", "evidence_ref", "evidence_payload"}:
                raise ValueError("CREATOR_STEP_BATCH_ITEM_INVALID")
            name, ref, payload = step["step_id"], step["evidence_ref"], step["evidence_payload"]
            if (not isinstance(name, str) or not re.fullmatch(r"[a-z][a-z0-9_]{0,95}", name)
                    or name == "init_execution" or not isinstance(ref, str) or not 1 <= len(ref) <= 1500
                    or not isinstance(payload, dict) or len(json.dumps(payload, ensure_ascii=False)) > 44000
                    or any(key in payload for key in ("server_assertions", "server_hard_fails", "trust_validation",
                        "derived_result", "derived_by_judge", "step_result", "mini_judge_result"))):
                raise ValueError("CREATOR_STEP_BATCH_ITEM_UNSAFE")
            names.append(name)
        if len(set(names)) != len(names):
            raise ValueError("CREATOR_STEP_BATCH_OUT_OF_ORDER")
        return {"kind": "CREATOR_STEP_BATCH", "execution_id": execution_id, "steps": steps,
                **({"continuation_batches": extra} if extra else {})}
    if isinstance(data, dict) and data.get("schema_version") == "LF_PROFILE_NATIVE_SKILL_STEP_BATCH_REQUEST_V1":
        required = {"schema_version", "execution_id", "child_execution_id", "steps"}
        optional = {"profile_output", "semantic_judge_review"}
        if not required <= set(data) or set(data) - required - optional - {"continuation_batches"}:
            raise ValueError("SKILL_STEP_BATCH_SCHEMA_INVALID")
        parent, child, steps = data["execution_id"], data["child_execution_id"], data["steps"]
        allowed = [
            "router", "skill_resolve", "baseline_read", "change_scope",
            "regression_plan", "pre_write_execution_binding_gate",
            "github_write", "github_readback", "deterministic_validation",
            "semantic_judge", "regression_after", "close", "report_output",
        ]
        if (not isinstance(parent, str) or not re.fullmatch(r"EXEC-PROFILE-GATE2-[A-Za-z0-9]{8,64}", parent)
                or not isinstance(child, str) or not re.fullmatch(r"EXEC-SKILL-[A-Za-z0-9]{12,40}", child)
                or not isinstance(steps, list) or not 1 <= len(steps) <= 7
                or len(json.dumps(steps, ensure_ascii=False)) > 52000):
            raise ValueError("SKILL_STEP_BATCH_INVALID")
        positions = []
        for step in steps:
            if not isinstance(step, dict) or set(step) != {"step_id", "evidence_ref", "evidence_payload"}:
                raise ValueError("SKILL_STEP_BATCH_ITEM_INVALID")
            name, ref, payload = step["step_id"], step["evidence_ref"], step["evidence_payload"]
            if (not isinstance(name, str) or not re.fullmatch(r"[a-z][a-z0-9_]{0,95}", name)
                    or name == "init_execution" or not isinstance(ref, str) or not 1 <= len(ref) <= 1500
                    or not isinstance(payload, dict) or len(json.dumps(payload, ensure_ascii=False)) > 44000
                    or any(key in payload for key in (
                        "server_assertions", "server_hard_fails", "trust_validation",
                        "derived_result", "derived_by_judge", "step_result", "mini_judge_result"))):
                raise ValueError("SKILL_STEP_BATCH_ITEM_UNSAFE")
            positions.append(allowed.index(name) if name in allowed else -1)
        names = [step["step_id"] for step in steps]
        # Preserve known update preflight; the Edge resolves the actual child's
        # operation and validates creation steps against active SQL contracts.
        if len(set(names)) != len(names) or (-1 not in positions and (
                positions != sorted(set(positions)) or (positions[0] < 6 <= positions[-1]))):
            raise ValueError("SKILL_STEP_BATCH_OUT_OF_ORDER")
        supplied = {key: data[key] for key in optional if key in data}
        # Native evidence is optional and may only travel with the final update
        # batch; it is never an authority to close a child or bypass validation.
        if supplied and (names[-1] != "report_output"
                or any(not isinstance(value, dict) or not value for value in supplied.values())
                or ("semantic_judge_review" in supplied and "profile_output" not in supplied)):
            raise ValueError("SKILL_UPDATE_PARENT_EVIDENCE_INVALID")
        extra = data.get("continuation_batches", [])
        if (not isinstance(extra, list) or len(extra) > 37 or (extra and supplied)
                or any(not isinstance(batch, list) or not 1 <= len(batch) <= 7 for batch in extra)
                or len(json.dumps([steps, *extra], ensure_ascii=False)) > 52000):
            raise ValueError("SKILL_CREATION_CONTINUATION_PLAN_INVALID")
        all_names = list(names)
        for batch in extra:
            if not skill_dispatch_batch_valid(batch):
                raise ValueError("SKILL_STEP_BATCH_ITEM_UNSAFE")
            all_names.extend(item["step_id"] for item in batch)
        if len(all_names) > 38 or len(set(all_names)) != len(all_names):
            raise ValueError("SKILL_CREATION_CONTINUATION_PLAN_INVALID")
        return {"kind": "SKILL_STEP_BATCH", "execution_id": parent,
                "child_execution_id": child, "steps": steps, **supplied,
                **({"continuation_batches": extra} if extra else {})}
    # Governed Step70 chain only; the reviewer RAW is produced elsewhere.
    # A single authenticated Issue executes ONE REQUEST, EXECUTOR or JUDGE append.
    if isinstance(data, dict) and data.get("schema_version") == "LF_NATIVE_CHAT_RECEIPT_APPEND_REQUEST_V1":
        if set(data) != {"schema_version", "execution_id", "kind", "event"}:
            raise ValueError("LF_NATIVE_CHAT_APPEND_ISSUE_SCHEMA_DRIFT")
        execution_id, kind, event = data["execution_id"], data["kind"], data["event"]
        if (not isinstance(execution_id, str)
            or not re.fullmatch(r"EXEC-PROFILE-GATE2-[A-Za-z0-9]{8,64}", execution_id)
            or kind not in ("REQUEST", "EXECUTOR", "JUDGE")
            or not isinstance(event, dict)
            or len(json.dumps(event, ensure_ascii=False)) > 44000):
            raise ValueError("LF_NATIVE_CHAT_APPEND_ISSUE_INPUT_DRIFT")
        reserved = {"stage", "execution_id", "nonce", "candidate_sha256",
                    "scope_packet_sha256", "frozen_bundle_sha256", "seq",
                    "raw_text", "raw_sha256", "prev_sha256", "chain_sha256",
                    "writer_receipt_sha256", "writer_receipt_ref", "recorded_at"}
        if reserved.intersection(event):
            raise ValueError("LF_NATIVE_CHAT_APPEND_ISSUE_PROVENANCE_FORBIDDEN")
        required = {
            "REQUEST": set(),
            "EXECUTOR": {"executor_context_ref", "producer_schema_id",
                         "producer_eval_id", "producer_profile_id"},
            "JUDGE": {"review_mode", "reviewer_context_ref",
                      "reviewer_schema_id", "reviewer_eval_id", "reviewer_profile_id",
                      "reviewer_context_cleared", "eval_status", "review_payload"},
        }[kind]
        if set(event) != required or (kind == "REQUEST" and event):
            raise ValueError("LF_NATIVE_CHAT_APPEND_ISSUE_EVENT_FIELDS_DRIFT")
        return {"kind": "NATIVE_CHAT_RECEIPT_APPEND", "execution_id": execution_id,
                "receipt_kind": kind, "event": event}

    # Same profile-owned Issue/OIDC/Edge lane; this bounded first slice is
    # effect-free. Never infer write authority from a skill name or payload.
    if isinstance(data, dict) and data.get("schema_version") == "LF_PROFILE_NATIVE_SKILL_PLAN_REQUEST_V1":
        if set(data) != {"schema_version", "execution_id", "calls"}:
            raise ValueError("PROFILE_SKILL_PLAN_SCHEMA_INVALID")
        execution_id = data["execution_id"]
        calls = data["calls"]
        if (not isinstance(execution_id, str)
            or not re.fullmatch(r"EXEC-PROFILE-GATE2-[A-Za-z0-9]{8,64}", execution_id)
            or not isinstance(calls, list) or not 1 <= len(calls) <= 8
            or len(json.dumps(calls, ensure_ascii=False)) > 45000):
            raise ValueError("PROFILE_SKILL_PLAN_INPUT_INVALID")
        seen = set()
        for item in calls:
            if (not isinstance(item, dict) or set(item) != {"skill_code", "input"}
                or item["skill_code"] not in ("SCREEN_RULES_SNAPSHOT", "RULE_UPDATE_PROPOSE")
                or not isinstance(item["input"], dict)
                or len(json.dumps(item["input"], ensure_ascii=False)) > 10000):
                raise ValueError("PROFILE_SKILL_PLAN_UNSAFE_OR_INVALID_CALL")
            key = (item["skill_code"], json.dumps(item["input"], sort_keys=True, separators=(",", ":")))
            if key in seen:
                raise ValueError("PROFILE_SKILL_PLAN_DUPLICATE_CALL")
            seen.add(key)
        return {"kind": "SKILL_PLAN", "execution_id": execution_id, "calls": calls}
    if isinstance(data, dict) and "private_material_ref" in data:
        ref=data["private_material_ref"]
        if (set(data)!={"schema_version","execution_id","private_material_ref"}
            or data.get("schema_version")!="LF_PROFILE_NATIVE_RESUME_REQUEST_V1"
            or not isinstance(data.get("execution_id"),str)
            or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_-]{10,127}",data["execution_id"])
            or not valid_private_native_ref(ref)):
            raise ValueError("PROFILE_GOVERNED_ISSUE_BODY_PRIVATE_REFERENCE_INVALID")
        return {"kind":"PRIVATE_NATIVE_REFERENCE","execution_id":data["execution_id"],"ref":ref}
    if not isinstance(data, dict) or set(data) - {
        "schema_version", "execution_id", "screen_selection_draft", "profile_output", "semantic_judge_review",
        "skill_semantic_decision", "skill_selection_decision", "baseline_envelope"
    } or data.get("schema_version") != "LF_PROFILE_NATIVE_RESUME_REQUEST_V1":
        raise ValueError("PROFILE_GOVERNED_ISSUE_REQUEST_SCHEMA_INVALID")
    execution_id = data.get("execution_id")
    if not isinstance(execution_id, str):
        raise ValueError("PROFILE_GOVERNED_ISSUE_EXECUTION_ID_INVALID")
    # Semantic skill selection is a continuation of the SAME profile RUN.
    # It comes from the native chat, not from the Router and not from an API producer.
    if "skill_semantic_decision" in data and "skill_selection_decision" in data:
        raise ValueError("SKILL_SELECTION_AMBIGUOUS_FIELD_CONTRACT")
    skill_decision = data.get("skill_selection_decision", data.get("skill_semantic_decision"))
    if skill_decision is not None:
        screen_draft = data.get("screen_selection_draft")
        if (not isinstance(skill_decision, dict) or
            len(json.dumps(skill_decision, ensure_ascii=False)) > 12000 or
            not set(data).issubset({"schema_version", "execution_id", "skill_semantic_decision",
                                    "skill_selection_decision", "screen_selection_draft"}) or
            ("screen_selection_draft" in data and (
                not isinstance(screen_draft, dict) or
                len(json.dumps(screen_draft, ensure_ascii=False)) > 12000 or
                any(k in screen_draft for k in ("schema_version","request_sha256","catalog_sha256",
                    "candidate_screen_count","semantic_receipt_sha256","operation_code",
                    "route_authority","effect_authority","downstream_execution_allowed"))))):
            raise ValueError("PROFILE_GOVERNED_SKILL_SEMANTIC_SELECTION_INVALID")
        # Both independent semantic decisions belong to the SAME Router-admitted
        # execution. The Edge validates each against current DB descriptors/catalog.
        legacy_selection_field = "skill_selection_decision" not in data
        return {"kind": "SKILL_SEMANTIC_CONTINUATION" if legacy_selection_field
                else "SKILL_SELECTION_CONTINUATION", "execution_id": execution_id,
                **({"skill_semantic_decision": skill_decision} if legacy_selection_field
                   else {"skill_selection_decision": skill_decision}),
                **({"screen_selection_draft": screen_draft}
                   if "screen_selection_draft" in data else {})}
    if "baseline_envelope" in data:
        envelope=data["baseline_envelope"]
        if (set(data)!={"schema_version","execution_id","baseline_envelope"}
            or not isinstance(envelope,dict)
            or len(json.dumps(envelope,ensure_ascii=False))>200000):
            raise ValueError("PROFILE_BASELINE_GOVERNED_REQUEST_INVALID")
        return {"kind":"BASELINE_CONTINUATION","execution_id":execution_id,
                "baseline_envelope":envelope}
    selection = data.get("screen_selection_draft")
    if selection is not None and not isinstance(selection, dict):
        raise ValueError("PROFILE_GOVERNED_ISSUE_SEMANTIC_DRAFT_INVALID")
    profile_output = data.get("profile_output")
    if profile_output is not None and not isinstance(profile_output, dict):
        raise ValueError("PROFILE_GOVERNED_ISSUE_OUTPUT_INVALID")
    semantic_review = data.get("semantic_judge_review")
    if semantic_review is not None and not isinstance(semantic_review, dict):
        raise ValueError("PROFILE_GOVERNED_ISSUE_SEMANTIC_INVALID")
    return execution_id, json.dumps(selection) if selection is not None else "", profile_output, semantic_review


def harness_blocker_evidence(reply, execution_id, step_id):
    """Project existing recorder/refusal evidence; no step-specific diagnosis or permission."""
    def obj(x):
        return x if isinstance(x, dict) else {}
    def code(x):
        return x if isinstance(x, str) and re.fullmatch(r"[A-Z0-9_]{1,160}", x) else None
    def codes(x):
        return list(dict.fromkeys(v for v in x[:32] if code(v))) if isinstance(x, list) else []
    durable = obj(reply.get("harness_durable"))
    state = obj(reply.get("execution_state"))
    # The recorder's execution state is authoritative for durable metadata.
    # Never associate a refusal belonging to another execution or cursor.
    verified = (state.get("schema_version") == "LF_HARNESS_EXECUTION_STATE_V1"
                and state.get("execution_id") == execution_id and state.get("cursor_step") == step_id
                and state.get("operation_code") == reply.get("operation_code"))
    diagnostic = {"blocking_codes": codes(reply.get("blocking_codes")),
                  "durable_evidence_verified": verified, "effect_authority": False}
    if not verified:
        return diagnostic
    previous = obj(durable.get("previous_refusal"))
    prior_result = obj(previous.get("result"))
    prior_code = code(previous.get("code"))
    if (type(previous.get("refusal_id")) is int and previous["refusal_id"] > 0
            and prior_code and prior_result.get("code") == prior_code):
        diagnostic["previous_refusal"] = {
            "refusal_id": previous["refusal_id"], "code": prior_code,
            "blocking_codes": codes(prior_result.get("blocking_codes")),
        }
    for key in ("step_contract_sha256", "output_sha256", "artifact_sha256", "evaluation_sha256"):
        val = durable.get(key)
        if isinstance(val, str) and re.fullmatch(r"[0-9a-f]{64}", val):
            diagnostic[key] = val
    return diagnostic


def record_skill_creation_checkpoint(request, reply, http_status, success, *, transport_metrics=None):
    """Persist a bounded, identity-bound handoff; a batch PASS is not child completion."""
    direct_creator = request.get("kind") == "CREATOR_STEP_BATCH"
    operation = "CREACION_PERFIL_LF" if direct_creator else "CREACION_SKILL_LF"
    child_id = request["execution_id"] if direct_creator else request["child_execution_id"]
    if not isinstance(reply, dict) or reply.get("operation_code") != operation:
        return not direct_creator  # Preserve legacy skill update; reject unbound Creator receipts.
    if (reply.get("execution_id") != request["execution_id"]
            or reply.get("child_execution_id") != child_id):
        return False
    next_step = reply.get("next_step")
    if next_step is not None and (not isinstance(next_step, str) or not re.fullmatch(
            r"[a-z][a-z0-9_]{0,95}|github_write_SEPARATE_GOVERNED_GATE|RETURN_TO_PARENT_PROFILE", next_step)):
        return False
    disposition = reply.get("continuation_disposition")
    complete = success and reply.get("child_completed") is True
    if direct_creator and (reply.get("child_completed") is True or next_step == "RETURN_TO_PARENT_PROFILE"):
        return False  # The direct grant is prewrite-only.
    harness_cursor = None
    if success:
        cursor_source = reply.get("cursor_source")
        if (not next_step or disposition != ("RETURN_TO_PARENT_PROFILE" if complete else "CONTINUE")
                or ((next_step == "RETURN_TO_PARENT_PROFILE") != complete)):
            return False
        if cursor_source == "HARNESS_RECOVERY_PLAN_AND_LEDGER_READBACK" and direct_creator:
            # The authenticated Edge reconciles the recovery plan against the
            # canonical ledger. Keep that exact next request, not a locally
            # inferred cursor or a second dispatcher. No effect/approval transfer.
            plan = reply.get("recovery_plan")
            if (not isinstance(plan, dict) or plan.get("schema_version") != "LF_HARNESS_RECOVERY_VIEW_V1"
                    or plan.get("recovery_action") != "CONTINUE_SAME_EXECUTION"
                    or plan.get("judge_required_for_every_build") is not True
                    or plan.get("approvals_transferred") is not False):
                return False
            cursor = plan.get("cursor")
            pending = plan.get("pending_steps")
            expected = "github_write" if next_step == "github_write_SEPARATE_GOVERNED_GATE" else next_step
            if (cursor != expected or not isinstance(pending, list) or not pending
                    or not isinstance(pending[0], dict) or pending[0].get("step_id") != cursor
                    or any(item["step_id"] == cursor for item in request["steps"])):
                return False
            execute = pending[0].get("execute")
            if (not isinstance(execute, dict) or execute.get("step_id") != cursor
                    or execute.get("judge_evidence_required") is not True):
                return False
            if cursor == "github_write":
                if (execute.get("action") != "github_write_SEPARATE_GOVERNED_GATE"
                        or execute.get("mode") != "SEPARATE_GOVERNED_GATE"
                        or execute.get("effect_authority") is not False
                        or "request" in execute):
                    return False
            else:
                hint = execute.get("request")
                if (execute.get("action") != "profile_native_creator_step_batch_v1"
                        or execute.get("mode") not in {"BUILD_AND_SUBMIT", "RERUN_AND_SUBMIT", "SUBMIT_REUSE_CLAIM"}
                        or execute.get("request_label") != "lf-profile-resume-governed"
                        or not isinstance(hint, dict)
                        or set(hint) != {"schema_version", "execution_id", "steps"}
                        or hint.get("schema_version") != "LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1"
                        or hint.get("execution_id") != child_id
                        or not isinstance(hint.get("steps"), list) or len(hint["steps"]) != 1
                        or not isinstance(hint["steps"][0], dict)
                        or set(hint["steps"][0]) != {"step_id", "evidence_ref", "evidence_payload"}
                        or hint["steps"][0]["step_id"] != cursor
                        or hint["steps"][0]["evidence_ref"] is not None
                        or not isinstance(hint["steps"][0]["evidence_payload"], dict)):
                    return False
                evidence = hint["steps"][0]["evidence_payload"]
                if execute["mode"] == "SUBMIT_REUSE_CLAIM":
                    claim = evidence.get("harness_reuse_claim")
                    if (set(evidence) != {"harness_reuse_claim"} or not isinstance(claim, dict)
                            or claim != execute.get("harness_reuse_claim")
                            or set(claim) != {"source_attempt_id", "build_sha256", "artifact_sha256"}
                            or type(claim["source_attempt_id"]) is not int or claim["source_attempt_id"] <= 0
                            or not all(isinstance(claim[k], str) and re.fullmatch(r"[0-9a-f]{64}", claim[k])
                                       for k in ("build_sha256", "artifact_sha256"))):
                        return False
                elif evidence:
                    return False
            harness_cursor = {
                "schema_version": "LF_HARNESS_RECOVERY_VIEW_V1",
                "recovery_action": "CONTINUE_SAME_EXECUTION",
                "cursor": cursor, "judge_required_for_every_build": True,
                "approvals_transferred": False,
                "next_step": {"step_id": cursor, "decision": pending[0].get("decision"),
                              "execute": execute},
            }
            refs = pending[0].get("pinned_artifact_refs", [])
            if (not isinstance(refs, list) or any(not isinstance(ref, dict)
                    or set(ref) != {"key", "sha256", "seq"}
                    or not isinstance(ref["key"], str) or not re.fullmatch(r"typed:[A-Za-z0-9_.:-]{1,194}", ref["key"])
                    or not isinstance(ref["sha256"], str) or not re.fullmatch(r"[0-9a-f]{64}", ref["sha256"])
                    or type(ref["seq"]) is not int or ref["seq"] <= 0 for ref in refs)):
                return False
            if refs:
                harness_cursor["next_step"]["pinned_artifact_refs"] = refs
        elif cursor_source != "CANONICAL_STEP_LEDGER_READBACK":
            return False
    elif disposition == "RETURN_TO_WORKER_FOR_SELF_REPAIR":
        if next_step != reply.get("failed_step") or not any(
                item["step_id"] == next_step for item in request["steps"]):
            return False
    else:
        disposition, next_step = "BLOCKED", None
    checkpoint = {
        "schema_version": ("LF_PROFILE_CREATION_CONTINUATION_CHECKPOINT_V1" if direct_creator
                           else "LF_SKILL_CREATION_CONTINUATION_CHECKPOINT_V1"),
        "operation_code": operation,
        "execution_id": request["execution_id"],
        "child_execution_id": child_id,
        "http_status": http_status,
        "status": ("CHILD_COMPLETED_RETURN_TO_PARENT" if complete else
                   "CONTINUATION_REQUIRED_NOT_COMPLETE" if success else disposition),
        "next_step": next_step,
        "continuation_disposition": disposition,
        "child_completed": complete,
        "profile_completed": False,
        "ledger_readback_required": not success,
        "reuse_execution_id": True,
        "request_schema_version": ("LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1" if direct_creator
                                   else "LF_PROFILE_NATIVE_SKILL_STEP_BATCH_REQUEST_V1"),
        "issue_label": "lf-profile-resume-governed",
        "transport": "EXISTING_GITHUB_ISSUE_OIDC_EDGE",
    }
    if direct_creator and not success:
        # A refusal is not a successful continuation. Preserve the server's
        # exact blocker and only a reconciled cursor; never turn the recovery
        # plan's build hint into permission to retry a hard block.
        failed = reply.get("failed_step")
        code = reply.get("code")
        if (isinstance(failed, str) and any(item["step_id"] == failed for item in request["steps"])
                and isinstance(code, str) and re.fullmatch(r"[A-Z0-9_]{1,160}", code)):
            reason = reply.get("repair_reason")
            if not isinstance(reason, str) or not re.fullmatch(r"[A-Z0-9_]{1,160}", reason):
                reason = None
            plan = reply.get("recovery_plan")
            pending = plan.get("pending_steps") if isinstance(plan, dict) else None
            cursor_verified = (
                isinstance(plan, dict)
                and plan.get("schema_version") == "LF_HARNESS_RECOVERY_VIEW_V1"
                and plan.get("recovery_action") == "CONTINUE_SAME_EXECUTION"
                and plan.get("cursor") == failed
                and plan.get("judge_required_for_every_build") is True
                and plan.get("approvals_transferred") is False
                and isinstance(pending, list) and bool(pending)
                and isinstance(pending[0], dict) and pending[0].get("step_id") == failed
            )
            checkpoint["blocked_handoff"] = {
                "failed_step": failed, "code": code, "repair_reason": reason,
                "cursor": failed if cursor_verified else None,
                "cursor_source": "HARNESS_RECOVERY_PLAN" if cursor_verified else "READBACK_REQUIRED",
                "retry_allowed": reply.get("retry_allowed") is True,
                "automatic_retry": False, "effect_authority": False,
                "next_action": ("REPAIR_EVIDENCE_AND_REVALIDATE"
                                if disposition == "RETURN_TO_WORKER_FOR_SELF_REPAIR" and cursor_verified
                                else "READBACK_AND_RESOLVE_BLOCKER"),
            }
            diagnostic = harness_blocker_evidence(reply, child_id, failed)
            checkpoint["blocked_handoff"]["diagnostic"] = diagnostic
            if cursor_verified:
                # The Creator adapter supplies its existing read-only component
                # query. The neutral diagnostic above knows no transport or
                # business step. The authority and material are resolved by LF.
                checkpoint["blocked_handoff"]["contract_readback_request"] = {
                    "schema_version": "LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1",
                    "execution_id": child_id,
                    "component_readback": {
                        "schema_version": "LF_COMPONENT_READBACK_V1",
                        "authority_execution_id": child_id,
                        "query": {"mode": "PINNED", "execution_id": child_id,
                                  "components": [{"type": "OPERATION", "code": operation}],
                                  "include": ["PINNED_REVISION"]},
                        "modular_context": {"stage": {"step_id": failed, "include_revision_material": False}},
                    },
                }
            # A blocked cursor locates the obstruction, not an executable
            # approval. Keep top-level next_step null on a hard refusal.
            checkpoint["owning_chat_continuation"] = {
                "owner": "CURRENT_ACTIVE_NATIVE_CHAT",
                "action": checkpoint["blocked_handoff"]["next_action"],
                "failed_step": failed, "ledger_readback_required": True,
                "terminal_response_allowed": False,
                "automatic_retry": False, "effect_authority": False,
            }
    if harness_cursor is not None:
        checkpoint["cursor_source"] = "HARNESS_RECOVERY_PLAN_AND_LEDGER_READBACK"
        checkpoint["recovery_plan"] = harness_cursor
        checkpoint["owning_chat_continuation"] = {
            "owner": "CURRENT_ACTIVE_NATIVE_CHAT",
            "action": harness_cursor["next_step"]["execute"]["action"],
            "user_action_required": False, "terminal_response_allowed": False,
            "next_step": next_step,
        }
    if direct_creator and success and "source_snapshot_input" in reply:
        source = reply["source_snapshot_input"]
        if (not isinstance(source, dict) or source.get("execution_id") != child_id
                or not isinstance(source.get("policy"), dict)
                or source["policy"].get("step_id") != next_step
                or not isinstance(source.get("next_action"), str)):
            return False
        context = source.get("source_context")
        mode = source["policy"].get("mode")
        baseline_mode = mode in {"PIN_BASELINE_SOURCE", "REUSE_BASELINE_SOURCE", "REUSE_BASELINE_INVENTORY"}
        if baseline_mode:
            if (not isinstance(source.get("repository"), str)
                    or (mode != "PIN_BASELINE_SOURCE" and not re.fullmatch(
                        r"[0-9a-f]{40}", str(source.get("baseline_commit", ""))))
                    or (mode == "PIN_BASELINE_SOURCE" and source.get("baseline_commit") is not None)):
                return False
        elif mode != "SEAL_FROZEN_SOURCE" and (
                not isinstance(context, dict) or context.get("execution_id") != child_id
                or context.get("step_id") != next_step
                or not re.fullmatch(r"[0-9a-f]{40}", str(context.get("candidate_tree", "")))
                or not re.fullmatch(r"[0-9a-f]{40}", str(context.get("commit_sha", "")))):
            return False
        checkpoint["source_snapshot_input"] = source
        checkpoint["owning_chat_continuation"] = {
            "owner": "CURRENT_ACTIVE_NATIVE_CHAT",
            "action": source["next_action"],
            "user_action_required": False,
            "terminal_response_allowed": False,
            "next_step": next_step,
            "snapshot_source": ("EXACT_STEP40_BASELINE_RECEIPT" if baseline_mode else "EXACT_CANONICAL_DESIGN_RECEIPT"),
            "source_producer": "skills/profile_creator/validators/phase4_evidence_v1.py",
        }
    if direct_creator:
        # The active chat consumes this existing contract, not a process exit
        # code. Attach readable enforcement to every emitted Creator handoff.
        # Applicability and authority remain in the pinned governed sources.
        owner = checkpoint.setdefault("owning_chat_continuation", {
            "owner": "CURRENT_ACTIVE_NATIVE_CHAT",
            "action": "READBACK_AND_RESOLVE_BLOCKER" if not success else "RECOVER_CANONICAL_NEXT_CONTRACT",
            "next_step": next_step,
        })
        owner.update(execution_id=child_id, operation_code=operation,
                     terminal_response_allowed=False, user_action_required=False,
                     continuity_required=True, ledger_readback_required=True,
                     effect_authority=False, continue_independent_work=True)
        # Three layers are composed once; instruction is the readable contract.
        # The adapter does not invent a policy version, applicability receipt,
        # budget, lifecycle status or authority. Those come from governed readback.
        permanent = (
            "EJECUCIÓN CONTINUA GOBERNADA. Ejecuta este contrato ahora en el chat nativo que posee "
            "la corrida; no lo conviertas en un resumen ni solicites que el usuario diga continuar. "
            "Mantén activa la continuidad hasta cierre gobernado, bloqueo material acreditado "
            "o suspensión durable por dependencia real. Conserva la identidad, cursor, recibos y "
            "checkpoint de esta ejecución; ante interrupción recupera los mismos por la ruta autorizada. "
            "Una ejecución nueva no hereda estados, permisos ni aprobaciones. No inventes hechos, "
            "hashes o evidencia ni desactives invariantes de seguridad. Verifica lease/fence cuando "
            "corresponda al tramo autorizado; no retengas el lease del servidor fuera de su vigencia. "
            "Conserva pasos limpios y continúa trabajo independiente autorizado. ZERO_COST_ONLY. "
            "ANTES DE DETENER: consume el contrato de resolución de causa; consulta capacidades, "
            "procesos, skills y soluciones verificadas existentes, evalúa alternativas y su aplicabilidad, "
            "repara la brecha y revalida. Reemite la solicitud original autorizada, verifica respuesta "
            "y continúa todos los pasos elegibles. Una falla de transporte no acredita bloqueo material. "
            "LOTE COMPLETO: inventaría todas las fallas conocidas y corrige en el mismo ciclo "
            "todas las causas independientes dentro del alcance acreditado; no pares tras una sola. "
            "Agrupa cambios y revalida el lote completo; respeta dependencias y controles obligatorios. "
            "CI EN CURSO: queued/in_progress no es una salida válida. Consulta el resultado "
            "hasta conclusión y mientras tanto ejecuta trabajo independiente autorizado. Solo "
            "suspende al agotar el techo vigente o ante dependencia real indispensable, con "
            "checkpoint, causa y mecanismo de reanudación acreditados; no simules un cierre. "
            "ALCANCE: separa la edición y pruebas de la rama/sandbox ya autorizada de publicación, "
            "producción y efectos sujetos a otras autoridades. Una brecha de otra etapa o ámbito "
            "no detiene trabajo independiente dentro de la autorización vigente. No amplíes alcance. "
            "RESOLUCIÓN DINÁMICA DE PR: si el contrato requiere trabajo en GitHub, resuelve PR, "
            "rama, SHA y tracking desde el evento activo y el claim autorizado; contrasta ambos "
            "con el repositorio. No fijes números ni transfieras permisos a otro PR. "
            "Si la cola carece de un objetivo autorizado, listar PRs abiertos solo descubre candidatos. "
            "La fusión requiere autorización específica, todos los checks obligatorios y el Train vigente; "
            "un PASS técnico no concede permiso de fusión. "
            "SIGUIENTE CONTRATO: registrarlo no es ejecutarlo. Consúmelo de inmediato en el mismo "
            "chat, sin devolver el turno con acciones elegibles pendientes. En cada corrida registra "
            "contrato emitido, recibido, acción consumida, resultado, recibo, causa exacta de detención "
            "y siguiente acción. TABLA DE ENFORCEMENT: muestra al usuario una fila por cada contrato consumido, con texto literal emitido, alcance, acción recibida y ejecutada, evidencia y resultado, motivo exacto de detención y siguiente contrato; no sustituyas el texto por un resumen. Toda nueva acción es un nuevo contrato. Si no se consumió, identifícalo explícitamente y no lo cuentes como ejecutado. "
            "Solo declara cierre, bloqueo acreditado o suspensión durable con "
            "readback verificable; nunca PENDIENTE como salida terminal."
        )
        adaptive = (
            "CONTROL ADAPTATIVO. Recupera la revisión fijada y los controles vigentes según etapa, "
            "material, riesgo y fallas conocidas por el catálogo y contratos gobernados; conserva "
            "el pin normativo y resuelve divergencias por autoridad. Usa el índice de contexto "
            "y lee solo artefactos necesarios. Descubre dependencias compatibles y difiere las futuras; "
            "solicita construcción o autorización competente solo cuando sea aplicable. "
            "Registra versión, justificación, activación y evidencia de los controles. Antes de juzgar, "
            "valida forma y contrato aplicables; selecciona e invoca jueces especializados según criterios base "
            "y contextuales. No impongas revisión independiente ni controles fuera del contrato aplicable. "
            "Persiste recibos e intentos por sus escritores oficiales; mide avance, tiempo, reutilización "
            "y consumo observable, identifica estimaciones. Aplica límites vigentes de reparación y "
            "recursos; al techo autorizado, conserva checkpoint y escala la causa sin inventar umbrales. "
            "Si hay dependencia externa indispensable, acredita causa, persiste checkpoint, "
            "libera lease por autoridad y vincula reanudación antes de suspender; no simules suspensión. "
            "PREVENCIÓN APLICABLE: antes de actuar recupera las reglas activas pertinentes a la firma "
            "de la tarea por el catálogo vigente; vincula cada una con su control, prueba negativa "
            "y evidencia. Si una prevención obligatoria no está cubierta, resuelve esa brecha antes "
            "del tramo afectado; no conviertas la ausencia en una aprobación. "
            "GENERALIDAD: separa la lógica permanente de parámetros variables del contexto y de "
            "configuración versionada. Resuelve identidades, destinos, versiones, límites y selección "
            "por su fuente competente; no guardes datos de una corrida como reglas. Conserva los "
            "identificadores estables de protocolo y las invariantes de seguridad. Contexto ausente, "
            "ambiguo, ajeno o desactualizado no permite elegir un objetivo por defecto. "
            "INTEGRACIÓN MATERIAL: acredita productor, invocación, consumidor, recibo y resultado "
            "posterior por la entrada canónica. Si falta un enlace, no declares integrado ni operativo. "
            "Verifica dependencias y alcance antes de editar; no dupliques una capacidad existente "
            "ni incorpores otra autoridad sin necesidad y autorización acreditadas. "
            "REGRESIÓN SEMÁNTICA: valida comportamiento en contextos distintos y rechazos por "
            "contexto inválido. No cambies el oráculo para conseguir PASS; si hay acoplamiento "
            "obsoleto, demuestra el defecto de la prueba y conserva o refuerza su protección. "
            "EVIDENCIA DE ESTADO: distingue candidato, prueba aislada, integración sandbox, "
            "ejecución nativa real, publicación y readback posterior. Vincula evidencia a la revisión "
            "exacta y a cada control obligatorio; un fixture o PASS de CI no prueba consumo real. "
            "APRENDIZAJE PREVENTIVO: conserva ocurrencia y causa acreditadas; identifica equivalencia "
            "semántica y evita duplicados. Solicita validación por el juez especializado, dueño competente y "
            "registro versionado por las capacidades existentes. Un defecto estructural justifica "
            "cambio de código; un patrón adaptativo pertenece al dato gobernado. Verifica impacto "
            "y reincidencia antes de declarar prevención efectiva. No inventes reglas activas ni "
            "afirmes que una propuesta se registró sin recibo. "
            "PERSISTENCIA MÍNIMA: usa el RUN canónico y registra intentos sobre la misma ejecución; "
            "conserva recibos, pines y referencias verificables sin duplicar material. No confundas "
            "un ensayo de transporte con un RUN cognitivo persistido. Consolida al cierre métricas "
            "observadas, resultados y aprendizaje relevante. Mantén el tránsito temporal según "
            "política vigente; sin política, cierre consolidado, dependencias y autoridad acreditadas, "
            "no depures. La limpieza usa el procedimiento gobernado existente y readback de impacto. "
            "El cierre exige gate y readback oficiales; no basta PASS."
        )
        situation = ""
        base_instruction = permanent + "\n" + adaptive + "\nACCIÓN OBLIGATORIA. "
        if not success:
            h = checkpoint.get("blocked_handoff", {})
            owner["failure_code"] = h.get("code")
            owner["repair_reason"] = h.get("repair_reason")
            owner["failed_step"] = h.get("failed_step")
            owner["readback_source"] = "blocked_handoff"
            failure_plan = reply.get("recovery_plan")
            guidance = failure_plan.get("failure_guidance") if isinstance(failure_plan, dict) else None
            if (isinstance(guidance, dict) and h.get("cursor") is not None
                    and guidance.get("schema_version") == "LF_HARNESS_FAILURE_GUIDANCE_V1"
                    and guidance.get("step_id") == h["cursor"]
                    and type(guidance.get("attempt_id")) is int and guidance["attempt_id"] > 0
                    and guidance.get("effect_authority") is False
                    and guidance.get("repair_authorized") is False
                    and guidance.get("judge_required") is True
                    and guidance.get("next_action") in {
                        "READ_REGISTERED_PATTERN_AND_VALIDATE_APPLICABILITY",
                        "ANALYZE_ORIGINAL_FAILURE", "RECOVER_ORIGINAL_FAILURE_EVIDENCE",
                        "RECONCILE_ATTEMPT_IDENTITY"}):
                # The existing producer resolves the exact attempt and EKB
                # references. Preserve their provenance, not just a status/code.
                owner["failure_guidance"] = {
                    "attempt_id": guidance["attempt_id"], "next_action": guidance["next_action"],
                    "judge_required": True, "effect_authority": False, "repair_authorized": False,
                    **{k:guidance[k] for k in ("step_id","step_contract_sha256","attempt_ref",
                       "state","evidence_ref","reported_codes","registered_patterns","learning_route")
                       if k in guidance}}
                owner["failure_guidance"]["source"] = "CANONICAL_HARNESS_RECOVERY_PLAN_READBACK"
            repairable = (h.get("cursor") is not None
                          and h.get("next_action") == "REPAIR_EVIDENCE_AND_REVALIDATE"
                          and h.get("retry_allowed") is True
                          and h["cursor"] not in {"pre_write_execution_binding_gate", "github_write",
                                                "github_write_SEPARATE_GOVERNED_GATE", "RETURN_TO_PARENT_PROFILE"})
            owner["enforcement_case"] = "REPAIR" if repairable else "RESOLVE_REFUSAL"
            owner["instruction"] = base_instruction + (
                "La falla es recuperable: no cierres ni te detengas por este primer FAIL. "
                "Lee el contrato fijado del paso fallido mediante contract_readback_request y "
                "el intento original del ledger. Consume la orientación de recuperación vigente y los patrones EKB aplicables, "
                "validando su correspondencia; si faltan, investiga la causa con evidencia. "
                "Resuelve la política vigente de reparación y límites; corrige únicamente lo afectado "
                "y sus dependencias autorizadas. Genera evidencia nueva, ejecuta el juez/control vigente "
                "y vuelve a presentar el mismo paso por la ruta gobernada existente. "
                "Verifica el nuevo recibo y cursor. Si PASS, lee y ejecuta de inmediato el siguiente "
                "contrato; si FAIL recuperable, consume el nuevo contrato de reparación. "
                "Nunca reenvíes evidencia idéntica ni simules un PASS. No modifiques contratos, "
                "jueces, rúbricas o pruebas para aprobar el artefacto. Evalúa progreso real con "
                "historial y evidencia: un código de error repetido por sí solo no prueba estancamiento. "
                "Dos intentos con el mismo diff o error exacto de CI, sin cambio material verificable "
                "en las condiciones ni progreso, activan el cortacircuito del punto afectado; "
                "registra la evidencia y escala por el mecanismo vigente, no inventes un bloqueo "
                "ni reenvíes el mismo intento. Una prueba defectuosa solo se corrige bajo alcance "
                "expreso y evidencia de su defecto, preservando o reforzando el oráculo original. "
                "Respeta el cortacircuito acreditado y los límites vigentes; si procede, escala y "
                "propón aprendizaje por la autoridad EKB existente, sin escritura directa."
                if repairable else
                "No confundas el bloqueo con autorización para reintentar. Recupera el contrato, "
                "cursor, intento original y causa mediante la vía de lectura existente. Consume "
                "la orientación de recuperación y EKB si aplica; resuelve la evidencia o autoridad faltante según las reglas vigentes. "
                "Si el control competente habilita reparación, consume su nuevo contrato y revalida. "
                "No reenvíes el paso ni ejecutes efectos sin esa habilitación. Solo reporta impedimento "
                "material cuando esté acreditado y no exista otra acción autorizada para resolverlo."
            )
            owner["acceptance"] = (
                "Misma ejecución; causa y controles aplicables acreditados; evidencia corregida; "
                "nuevo juicio y recibo verificable; siguiente contrato consumido o nuevo contrato "
                "de reparación emitido, o impedimento material acreditado."
            )
        else:
            owner["readback_source"] = ("source_snapshot_input" if "source_snapshot_input" in checkpoint
                                        else "recovery_plan" if "recovery_plan" in checkpoint
                                        else "CANONICAL_STEP_LEDGER_READBACK")
            next_contract = (harness_cursor or {}).get("next_step", {})
            decision = next_contract.get("decision")
            mode = next_contract.get("execute", {}).get("mode")
            if mode == "SEPARATE_GOVERNED_GATE":
                owner["enforcement_case"] = "SEPARATE_AUTHORITY"
                situation = ("Resuelve la autoridad competente y el mecanismo de efecto cuando "
                             "corresponda; jamás reutilices aprobaciones ni conviertas este contrato en un permiso. ")
            elif decision in {"REUSE_READY", "REUSE_EXPECTED"}:
                owner["enforcement_case"] = "REUSE_VERIFICATION"
                situation = ("Verifica vigencia de fuente, compatibilidad, material y claim exacto "
                             "en el plan autorizado. REUSE_EXPECTED no es permiso de reutilizar. "
                             "Si la reutilización está acreditada, conserva artifact_sha256 y reevalúa "
                             "con los criterios aplicables al contexto actual; no reconstruyas. "
                             "Si no está acreditada, recupera el plan actualizado y construye solo lo "
                             "invalidado por la decisión oficial. ")
            elif mode == "RERUN_AND_SUBMIT":
                owner["enforcement_case"] = "RERUN"
                situation = ("Reejecuta el control exigido por el plan vigente, sin transferir "
                             "aprobaciones ni saltar el gate de autorización. ")
            elif mode == "BUILD_AND_SUBMIT" and decision == "BUILD":
                owner["enforcement_case"] = "BUILD"
                situation = ("Construye solo el paso afectado con alcance acreditado; si requiere "
                             "escritura, verifica autorización y destino antes del efecto. "
                             "No reconstruyas dependencias limpias. ")
            elif "source_snapshot_input" in checkpoint:
                owner["enforcement_case"] = "SOURCE_READBACK"
                situation = ("Consume la política de fuente y el recibo exacto de este paso; "
                             "no confundas reutilización de fuente con aprobación del resultado. ")
            else:
                owner["enforcement_case"] = "RECOVER_NEXT"
                situation = ("Recupera la decisión exacta del plan canónico para el cursor antes "
                             "de construir, reutilizar o reejecutar. ")
            owner["instruction"] = base_instruction + situation + (
                "El PASS del paso no cierra la corrida. Consume la acción y el siguiente paso de "
                "este contrato con la evidencia requerida; recupera el plan canónico cuando falte. "
                "Si corresponde un gate de autorización o escritor separado, usa únicamente su ruta "
                "oficial. No inventes evidencia ni autoridad. Lee el recibo resultante y ejecuta el "
                "nuevo contrato; si hay falla, consume el contrato de reparación que se emita."
            )
            owner["acceptance"] = (
                "Siguiente paso canónico ejecutado y recibo verificado, o nueva acción obligatoria "
                "acreditada; cierre solo cuando el control oficial confirme todos los requisitos."
            )
    if direct_creator:
        judgment = consume_creator_judgment_readback(request, reply, checkpoint)
        canonical = consume_creator_specialized_step_readbacks(request, reply, checkpoint)
        if canonical is not None:
            checkpoint["specialized_step_readbacks"] = canonical
            if not canonical["advance"]:
                judgment = canonical
        if judgment is not None:
            checkpoint["native_evaluation_continuation"] = judgment
            if not judgment["advance"]:
                owner = checkpoint.setdefault("owning_chat_continuation", {})
                owner.update(action=judgment["action"], terminal_response_allowed=False,
                             user_action_required=False, ledger_readback_required=True,
                             enforcement_case="COGNITIVE_READBACK_REQUIRED")
                owner["instruction"] = base_instruction + (
                    "Si el paso ya fue registrado, recupera su recibo por lectura; no vuelvas a construir ni a enviar evidencia. "
                    "Consume el contrato cognitivo indicado por la decisión verificada. "
                    "Recupera el recibo y la evidencia por sus autoridades vigentes; resuelve "
                    "la discrepancia o causa de reparación antes de avanzar. El cursor del "
                    "recorder se conserva como readback, no como autorización para ejecutar "
                    "el siguiente paso mientras la evaluación esté sin resolver. "
                    "La reparación requiere la habilitación vigente del mismo cursor; "
                    "no inventes un retroceso ni repitas evidencia.")
                owner["acceptance"] = (
                    "Decisión cognitiva reconciliada, evidencia y recibo verificados; "
                    "reparación autorizada y reevaluada si aplica, o impedimento acreditado.")
                checkpoint.update(next_action=judgment["action"], terminal_response_allowed=False,
                                  user_action_required=False, ledger_readback_required=True,
                                  dispatch_status="ACTION_REQUIRED")
    if direct_creator and transport_metrics is not None:
        checkpoint["creator_transport_metrics"] = dict(transport_metrics)
    (Path.cwd() / "profile-native-continuation.json").write_text(
        json.dumps(checkpoint, ensure_ascii=False, sort_keys=True, indent=2) + "\n",
        encoding="utf-8",
    )
    print(json.dumps(checkpoint, ensure_ascii=False, sort_keys=True))
    return True


def record_incomplete_continuation(execution_id, profile_code, phase, next_step, required_input, parent_handoff=None, owner_wait=None, required_skills=()):
    """Persist a bounded cursor, never report an incomplete governed execution as success.

    This does not run a semantic model or open a new route. The LF agent that
    owns the review must supply real V3 evidence via the existing OIDC bridge.
    """
    if next_step not in {
        "screen_selection", "skill_selection", "input_governance", "execute_profile", "semantic_judge",
        "research_baseline_freeze",
    }:
        raise ValueError("PROFILE_NATIVE_CONTINUATION_UNRECOGNIZED_STEP")
    checkpoint = {
        "schema_version": "LF_PROFILE_NATIVE_CONTINUATION_CHECKPOINT_V1",
        "execution_id": execution_id,
        "profile_code": profile_code,
        "status": "CONTINUATION_REQUIRED_NOT_COMPLETE",
        "phase": phase,
        "last_run_completed": False,
        "next_step": next_step,
        "required_input": required_input,
        "reuse_execution_id": True,
        "transport": "EXISTING_GITHUB_ISSUE_OIDC_EDGE",
        "request_schema_version": "LF_PROFILE_NATIVE_RESUME_REQUEST_V1",
        "issue_label": "lf-profile-resume-governed",
        "credential_route": "GITHUB_OIDC_TO_EDGE_ONLY",
        "next_action": "PRODUCE_REAL_REQUIRED_INPUT_AND_RESUME_GOVERNED",
        "owner_reauthorization_required": False,
    }
    if required_skills:
        checkpoint.update(
            required_skill_codes=required_skills,
            request_schema_version="LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1",
            next_action="PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT",
            remediation="En la misma ejecución, envía una solicitud por skill con execution_id, "
                        "skill_code e input según su contrato. Confirma el recibo COMPLETED antes del entregable.",
        )
    if owner_wait is not None:
        checkpoint.update({key: owner_wait[key] for key in (
            "step_id", "skill_code", "owner_question", "decision", "until", "next_action")})
        checkpoint.update(user_action_required=True, terminal_response_allowed=False)
    # This is an executable handoff to the model already running in the
    # owning conversation, not a user-facing terminal response or a new model
    # dispatch. Preserve the existing checkpoint and transport contract.
    if next_step in ("execute_profile", "semantic_judge"):
        checkpoint["owning_chat_continuation"] = {
            "owner": "CURRENT_ACTIVE_NATIVE_CHAT",
            "action": "EXECUTE_REQUIRED_INPUT_AND_RESUME_NOW",
            "user_action_required": False,
            "terminal_response_allowed": False,
            "ledger_readback_required": True,
            "required_request_field": ("profile_output" if next_step == "execute_profile"
                                       else "semantic_judge_review"),
            "resume_request": {
                "schema_version": "LF_PROFILE_NATIVE_RESUME_REQUEST_V1",
                "execution_id": execution_id,
            },
            "terminal_readback": {"status": "COMPLETED", "operation_closed": True,
                                  "required_clean_steps": "ALL_CANONICAL_REQUIRED_STEPS"},
        }
    if parent_handoff is not None:
        if (parent_handoff.get("execution_id") != execution_id
                or parent_handoff.get("child_completed") is not True
                or not parent_handoff.get("child_execution_id")
                or parent_handoff.get("child_execution_id") == execution_id):
            raise ValueError("PROFILE_NATIVE_PARENT_HANDOFF_IDENTITY_INVALID")
        checkpoint["parent_handoff"] = parent_handoff
    (Path.cwd() / "profile-native-continuation.json").write_text(
        json.dumps(checkpoint, ensure_ascii=False, sort_keys=True, indent=2) + "\n",
        encoding="utf-8",
    )
    # The owner question belongs in the existing continuation artifact only.
    print(json.dumps({k: v for k, v in checkpoint.items() if k != "owner_question"},
                     ensure_ascii=False, sort_keys=True))
    diagnostic = _PRIVATE_NATIVE_DIAGNOSTIC.get()
    if diagnostic is not None:
        diagnostic["next_step"] = {"screen_selection":40, "skill_selection":40, "input_governance":40,
                                   "research_baseline_freeze":47, "execute_profile":50, "semantic_judge":70}[next_step]
    # Nonzero is deliberate: an incomplete 9/11 run must never make CI green.
    return 1



def record_blocked_ig_receipt(http_status, response, execution_id, profile_code):
    """Record only a bound, digested IG BLOCKED response; never promote it to PASS.

    This runs inside the existing OIDC GitHub Actions caller. Full IG response
    and context may contain sensitive material; preserve hashes, not raw data.
    """
    if (http_status != 409 or not isinstance(response, dict)
        or response.get("outcome") != "BLOCKED"
        or response.get("phase") != "BLOCKED"
        or response.get("code") != "BLOCK_PROFILE_INPUT_GOVERNANCE"
        or response.get("execution_id") != execution_id
        or response.get("profile_code") != profile_code
        or not isinstance(execution_id, str)
        or not re.fullmatch(r"EXEC-PROFILE-GATE2-[A-Za-z0-9]{8,64}", execution_id)
        or not isinstance(profile_code, str) or not profile_code):
        return False
    bridge = response.get("result")
    if (not isinstance(bridge, dict)
        or bridge.get("execution_id") != execution_id
        or bridge.get("status") != "BLOCKED"
        or bridge.get("blocking_code") != "BLOCK_PROFILE_INPUT_GOVERNANCE"):
        return False
    validate = bridge.get("input_validate")
    if (not isinstance(validate, dict)
        or validate.get("status") != "BLOCKED"
        or validate.get("blocking_code") != "BLOCK_PROFILE_INPUT_GOVERNANCE"):
        return False
    ig = validate.get("input_governance")
    if (not isinstance(ig, dict)
        or ig.get("applicable") is not True
        or ig.get("status") != "BLOCKED"
        or ig.get("decision") != "BLOCKED"
        or ig.get("continuation_allowed") is not False
        or ig.get("profile_code") != profile_code
        or ig.get("consumer") != "CONTEXT_PACK"
        or not isinstance(ig.get("pantalla_id"), int)
        or isinstance(ig.get("pantalla_id"), bool)
        or ig["pantalla_id"] <= 0):
        return False
    governance = ig.get("governance_result")
    if (not isinstance(governance, dict)
        or governance.get("status") != "BLOCKED"
        or governance.get("consumer") != "CONTEXT_PACK"
        or governance.get("pantalla_id") != ig["pantalla_id"]
        or not isinstance(governance.get("output_sha256"), str)
        or not re.fullmatch(r"[0-9a-f]{64}", governance["output_sha256"])):
        return False

    # Hash canonicalized parsed JSON, never claim it hashes original wire bytes.
    def digest(value):
        canonical = json.dumps(value, ensure_ascii=False, sort_keys=True,
                               separators=(",", ":"), allow_nan=False)
        return hashlib.sha256(canonical.encode("utf-8")).hexdigest()

    receipt = {
        "schema_version": "LF_PROFILE_NATIVE_IG_BLOCKED_EVIDENCE_V1",
        "execution_id": execution_id,
        "profile_code": profile_code,
        "phase": "INPUT_GOVERNANCE_BLOCKED",
        "status": "BLOCKED_NOT_COMPLETE",
        "source_http_status": 409,
        "blocking_code": "BLOCK_PROFILE_INPUT_GOVERNANCE",
        "consumer": "CONTEXT_PACK",
        "pantalla_id": ig["pantalla_id"],
        "governance_run_id": governance.get("run_id") if type(governance.get("run_id")) is int else None,
        "governance_declared_output_sha256": governance["output_sha256"],
        "governance_result_canonical_sha256": digest(governance),
        "edge_response_canonical_sha256": digest(response),
        "hash_scope": "PARSED_JSON_CANONICAL_NOT_WIRE_BYTES",
        "evidence_quality": "RECEIVED_WITHOUT_SEMANTIC_APPROVAL",
        "next_step": "input_validate",
        "last_run_completed": False,
        "continuation_allowed": False,
        "pass_claimed": False,
        "router_reentry_required": False,
        "raw_payload_persisted": False,
        "reused_transport": "EXISTING_GITHUB_ISSUE_OIDC_EDGE",
    }
    # The existing workflow uploads this already-declared artifact path.
    (Path.cwd() / "profile-native-continuation.json").write_text(
        json.dumps(receipt, ensure_ascii=False, sort_keys=True, indent=2) + "\n",
        encoding="utf-8",
    )
    print(json.dumps({
        "phase": "INPUT_GOVERNANCE_BLOCKED",
        "execution_id": execution_id,
        "status": "BLOCKED_NOT_COMPLETE",
        "receipt": "profile-native-continuation.json",
        "pass_claimed": False,
    }, sort_keys=True))
    return True


def is_direct_validator_continuation(status, response, execution_id=None,
                                     pantalla_id=None, skill_code=None):
    """One SQL-ticket-bound Validator continuation, not a failed-runtime retry.

    Accept the actual Edge envelopes (skill and context-pack). Verify identity
    and screen against the *consumed ticket's* request_body, not the model.
    """
    if (status != 202 or not isinstance(response, dict)
        or response.get("outcome") != "CONTINUATION_REQUIRED"
        or response.get("code") not in (
            "IG_CONTEXT_PACK_VALIDATOR_RESUME_REQUIRED",
            "SKILL_RUNTIME_VALIDATOR_RESUME_REQUIRED")
        or response.get("transport") != "DIRECT_EDGE_INVOCATION"
        or response.get("queue_required") is not False
        or response.get("polling_required") is not False
        or not isinstance(response.get("result"), dict)):
        return False
    result = response["result"]
    nested = result.get("result")
    if (result.get("status") != "VALIDATOR_RESUME_REQUIRED"
        and not (isinstance(nested, dict)
                 and nested.get("status") == "VALIDATOR_RESUME_REQUIRED")):
        return False
    if execution_id is not None and response.get("execution_id") != execution_id:
        return False
    if response.get("code") == "IG_CONTEXT_PACK_VALIDATOR_RESUME_REQUIRED":
        if response.get("consumer") not in (None, "CONTEXT_PACK"):
            return False
        if execution_id is not None and (
            type(pantalla_id) is not int or pantalla_id <= 0):
            return False
        if pantalla_id is not None and response.get("pantalla_id") != pantalla_id:
            return False
    else:
        if skill_code is not None and response.get("skill_code") != skill_code:
            return False
        if type(pantalla_id) is int and response.get("pantalla_id") != pantalla_id:
            return False
    return True


def sha256_file(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def prepare_product_director_raw(target_path, profile_output):
    """Bounded pre-submit origin repair, never a new runtime stage or write route."""
    if target_path != "profiles/product_director_lf/SKILL.md":
        return profile_output
    root = Path.cwd().resolve()
    helper = root / "profiles/product_director_lf/validators/prepare_output_for_submission.py"
    if not helper.is_file():
        raise ValueError("PROFILE_ORIGIN_PREFLIGHT_UNAVAILABLE")
    original = json.dumps(
        profile_output, ensure_ascii=False, sort_keys=True, separators=(",", ":")
    ).encode("utf-8")
    proc = subprocess.run(
        [sys.executable, str(helper)],
        input=original, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        cwd=root, timeout=30, check=False,
    )
    try:
        preflight = json.loads(proc.stdout)
    except ValueError:
        raise ValueError("PROFILE_ORIGIN_PREFLIGHT_UNREADABLE")
    if (proc.returncode != 0 or not isinstance(preflight, dict)
            or preflight.get("status") not in {"UNCHANGED_VALID", "SELF_REPAIRED_HANDOFF_QUALIFIERS"}
            or not isinstance(preflight.get("profile_output"), dict)):
        codes = preflight.get("original_blocking_codes", []) if isinstance(preflight, dict) else []
        raise ValueError("PROFILE_ORIGIN_PREFLIGHT_NOT_PASS:" + ",".join(map(str, codes)))
    prepared = preflight["profile_output"]
    if preflight["status"] == "SELF_REPAIRED_HANDOFF_QUALIFIERS":
        corrected = json.dumps(
            prepared, ensure_ascii=False, sort_keys=True, separators=(",", ":")
        ).encode("utf-8")
        (root / "profile-native-output-original.json").write_bytes(original)
        repair_receipt = {
            "schema_version": "LF_PRODUCT_DIRECTOR_ORIGIN_REPAIR_V1",
            "status": "LOSSLESS_EXACT_QUALIFIER_APPEND",
            "original_output_sha256": hashlib.sha256(original).hexdigest(),
            "candidate_output_sha256": hashlib.sha256(corrected).hexdigest(),
            "added_qualifiers": preflight["added_qualifiers"],
            "original_blocking_codes": preflight["original_blocking_codes"],
            "source": "ISSUE_SUBMITTED_RAW",
            "model_invoked_by_repair": False,
            "semantic_claims_rewritten": False,
        }
        (root / "profile-native-origin-repair.json").write_text(
            json.dumps(repair_receipt, ensure_ascii=False, sort_keys=True, separators=(",", ":")),
            encoding="utf-8",
        )
        print(json.dumps({
            "phase": "PROFILE_ORIGIN_SELF_REPAIR",
            "status": repair_receipt["status"],
            "original_output_sha256": repair_receipt["original_output_sha256"],
            "candidate_output_sha256": repair_receipt["candidate_output_sha256"],
            "added_qualifier_count": len(repair_receipt["added_qualifiers"]),
        }))
    return prepared


def unwrap_profile_native_evidence(target_path, profile_output):
    """Keep the model candidate separate from its external provenance manifest.

    The repair profile's V0.6 proof validator needs both objects. This envelope
    is transport-only; its candidate alone is recorded as the original RAW.
    Other profiles retain the unchanged plain-object contract.
    """
    if target_path != "profiles/systemic_root_cause_repair_lf/SKILL.md":
        return profile_output, None
    if not isinstance(profile_output, dict) or set(profile_output) != {"candidate", "evidence_manifest"}:
        raise ValueError("PROFILE_NATIVE_EVIDENCE_ENVELOPE_REQUIRED")
    candidate = profile_output["candidate"]
    manifest = profile_output["evidence_manifest"]
    if not isinstance(candidate, dict) or not isinstance(manifest, dict):
        raise ValueError("PROFILE_NATIVE_EVIDENCE_ENVELOPE_INVALID")
    if manifest.get("manifest_version") != "SRCR_EVIDENCE_MANIFEST_V1":
        raise ValueError("PROFILE_NATIVE_EVIDENCE_MANIFEST_VERSION_INVALID")
    if not isinstance(manifest.get("evidence"), list) or not manifest["evidence"]:
        raise ValueError("PROFILE_NATIVE_EVIDENCE_MANIFEST_EMPTY")
    encoded = json.dumps(manifest, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8")
    if len(encoded) > 24000:
        raise ValueError("PROFILE_NATIVE_EVIDENCE_MANIFEST_TOO_LARGE")
    return candidate, manifest


def attach_bound_evidence_manifest(repo_root, packet, evidence_manifest):
    """Store genuine supplied evidence beside RAW; bind bytes for canonical runner."""
    if evidence_manifest is None:
        return
    encoded = json.dumps(evidence_manifest, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8")
    # A manifest supplied in the Issue is bounded in unwrap_profile_native_evidence. The one built
    # here holds the sources the server read, stays on this runner and grows with the case.
    manifest_path = repo_root / "profile-native-evidence-manifest.json"
    manifest_path.write_bytes(encoded)
    packet["evidence_manifest_ref"] = manifest_path.relative_to(repo_root).as_posix()
    packet["evidence_manifest_sha256"] = hashlib.sha256(encoded).hexdigest()


def require_step50_verified_effect_shape(target_path, profile_output, prepare_result):
    """Local preflight, not attestation: the DB writer verifies actual Train and snapshots.

    Only server-derived prepare_result may enable this gate. Never use a flag
    authored in the Issue/model RAW as promotion or write authority.
    """
    if target_path != "profiles/systemic_root_cause_repair_lf/SKILL.md":
        return
    if not isinstance(prepare_result, dict):
        raise ValueError("STEP50_SERVER_AUTHORITY_NOT_BOUND")
    authority = prepare_result.get("repair_execution_authority")
    mode = prepare_result.get("execution_write_mode")
    if mode not in ("READ_ONLY", "GOVERNED_REPAIR_WRITE"):
        raise ValueError("STEP50_SERVER_AUTHORITY_NOT_BOUND")
    repair = profile_output.get("repair_execution") if isinstance(profile_output, dict) else None
    requested_mode = repair.get("mode") if isinstance(repair, dict) else None
    if mode == "READ_ONLY":
        # Step 50 has no repair effect authority in read-only runs. In particular,
        # SQL legitimately returns null here; never demand GOVERNED_REPAIR_WRITE.
        if authority is not None and (not isinstance(authority, dict)
                                      or authority.get("promotion_allowed") not in (None, False)):
            raise ValueError("STEP50_PROMOTION_REPAIR_AUTHORITY_MISMATCH")
        if (requested_mode == "EXECUTED_WITH_READBACK"
                or (isinstance(repair, dict) and
                    (repair.get("rule_receipts") or repair.get("changes")))):
            raise ValueError("STEP50_READ_ONLY_EFFECT_FORBIDDEN")
        return
    # The governed write path is unchanged: its exact SQL-issued authority is
    # mandatory, and promotion still requires real Train receipts + snapshots.
    if not isinstance(authority, dict):
        raise ValueError("STEP50_SERVER_AUTHORITY_NOT_BOUND")
    promotion_allowed = authority.get("promotion_allowed") is True
    if requested_mode == "AUTHORIZED_NOT_EXECUTED" and promotion_allowed:
        raise ValueError("STEP50_AUTHORIZED_NOT_EXECUTED_FORBIDDEN")
    if not promotion_allowed:
        return
    if mode != "GOVERNED_REPAIR_WRITE" or authority.get("mode") != "GOVERNED_REPAIR_WRITE":
        raise ValueError("STEP50_PROMOTION_REPAIR_AUTHORITY_MISMATCH")
    if requested_mode != "EXECUTED_WITH_READBACK":
        raise ValueError("STEP50_VERIFIED_EFFECT_MODE_REQUIRED")
    receipts = repair.get("rule_receipts")
    changes = repair.get("changes")
    if not isinstance(receipts, list) or not receipts:
        raise ValueError("STEP50_RULE_RECEIPTS_REQUIRED")
    if not isinstance(changes, list) or len(changes) != len(receipts):
        raise ValueError("STEP50_EFFECT_CHANGES_NOT_BOUND")
    codes = set()
    sha = re.compile(r"^[a-f0-9]{64}$")
    for receipt in receipts:
        if not isinstance(receipt, dict):
            raise ValueError("STEP50_RULE_RECEIPT_SOURCE_REF_MISMATCH")
        rule = receipt.get("rule_code")
        if (not isinstance(rule, str) or not re.fullmatch(r"[A-Za-z0-9_-]+", rule)
                or receipt.get("source_ref") != "supabase://lf_ops.reglas/" + rule):
            raise ValueError("STEP50_RULE_RECEIPT_SOURCE_REF_MISMATCH")
        if rule in codes:
            raise ValueError("STEP50_RULE_RECEIPT_DUPLICATE")
        codes.add(rule)
        before = receipt.get("before_sha256")
        after = receipt.get("after_sha256")
        if (not isinstance(before, str) or not sha.fullmatch(before)
                or not isinstance(after, str) or not sha.fullmatch(after)
                or before == after):
            raise ValueError("STEP50_EFFECT_HASH_PAIR_REQUIRED")
        if not any(isinstance(c, dict)
                   and c.get("target_ref") == receipt["source_ref"]
                   and isinstance(c.get("before_ref"), str)
                   and isinstance(c.get("after_ref"), str)
                   for c in changes):
            raise ValueError("STEP50_EFFECT_CHANGES_NOT_BOUND")
        for key in ("train_execution_id", "train_run_id", "migration_version",
                    "migration_name", "merge_sha"):
            if not isinstance(receipt.get(key), str) or not receipt[key]:
                raise ValueError("STEP50_TRAIN_RECEIPT_FIELDS_REQUIRED")
        if type(receipt.get("train_pr")) is not int or receipt["train_pr"] < 1:
            raise ValueError("STEP50_TRAIN_RECEIPT_FIELDS_REQUIRED")
    # Structural only: the canonical writer checks DB snapshots, ledger and
    # the completed Step20/Step30 Train before it records execute_profile.


def run_bound_validator(target_path, profile_code, profile_output, evidence_manifest=None,
                        execution_id=None, *, source_readers=None):
    """Run only the validator declared by the exact profile runtime binding."""
    source_path = PurePosixPath(target_path)
    slug = source_path.parts[1]
    repo_root = Path.cwd().resolve()
    binding_path = repo_root / "profiles" / slug / "contracts" / "runtime_binding.json"
    if not binding_path.is_file():
        raise ValueError("PROFILE_RUNTIME_BINDING_REQUIRED")
    try:
        binding = json.loads(binding_path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        raise ValueError("PROFILE_RUNTIME_BINDING_UNREADABLE")
    if (binding.get("profile_slug") != slug
        or binding.get("profile_code") != profile_code):
        raise ValueError("PROFILE_RUNTIME_BINDING_IDENTITY_INVALID")

    runtime_schema = binding.get("runtime_schema")
    validator = binding.get("canonical_validator")
    if (not isinstance(runtime_schema, dict)
        or not isinstance(runtime_schema.get("default"), str)
        or not isinstance(validator, dict)
        or not isinstance(validator.get("path"), str)
        or validator.get("callable") != "validate"
        or validator.get("transport") not in {"STDIN_JSON", "JSON_FILE_ARGUMENT"}):
        raise ValueError("PROFILE_RUNTIME_BINDING_VALIDATOR_INVALID")

    # Import the same pure selector used by RepositoryBindings.runtime_schema.
    # Loading from this checked-out source avoids copying a divergent mode map.
    import importlib.util
    selector_path = Path(__file__).resolve().parents[1] / (
        "services/profile_runtime_api/profile_runtime_api/runtime_schema_selection.py"
    )
    if not selector_path.is_file():
        raise ValueError("PROFILE_RUNTIME_SCHEMA_SELECTOR_REQUIRED")
    selector_spec = importlib.util.spec_from_file_location("lf_native_schema_selector", selector_path)
    if selector_spec is None or selector_spec.loader is None:
        raise ValueError("PROFILE_RUNTIME_SCHEMA_SELECTOR_INVALID")
    selector_module = importlib.util.module_from_spec(selector_spec)
    selector_spec.loader.exec_module(selector_module)
    try:
        schema_rel = selector_module.select_schema_relative(
            runtime_schema, payload=profile_output
        )
    except selector_module.RuntimeSchemaSelectionError as exc:
        raise ValueError("PROFILE_OUTPUT_MODE_UNDECLARED") from exc
    if not isinstance(schema_rel, str) or not schema_rel.strip():
        raise ValueError("PROFILE_RUNTIME_BINDING_SCHEMA_MODE_INVALID")
    schema_ref = f"profiles/{slug}/{schema_rel}"
    validator_ref = f"profiles/{slug}/{validator['path']}"
    for ref in (schema_ref, validator_ref):
        ref_path = PurePosixPath(ref)
        if ref_path.is_absolute() or ".." in ref_path.parts:
            raise ValueError("PROFILE_RUNTIME_BINDING_PATH_UNSAFE")
    schema_path = (repo_root / schema_ref).resolve()
    validator_path = (repo_root / validator_ref).resolve()
    profile_root = (repo_root / "profiles" / slug).resolve()
    if (not schema_path.is_file() or not validator_path.is_file()
        or not schema_path.is_relative_to(profile_root)
        or not validator_path.is_relative_to(profile_root)):
        raise ValueError("PROFILE_RUNTIME_BINDING_SOURCE_UNRESOLVED")

    raw_path = repo_root / "profile-native-output.json"
    raw_bytes = json.dumps(
        profile_output, ensure_ascii=False, sort_keys=True, separators=(",", ":")
    ).encode("utf-8")
    raw_path.write_bytes(raw_bytes)

    packet = {
        "schema": "PROFILE_OUTPUT_VALIDATION_BINDING_V1",
        "operation_code": "EJECUCION_PERFIL_LF",
        "profile_slug": slug,
        "validator_transport": validator["transport"],
        "expected_valid": True,
        "runtime_binding_sha256": sha256_file(binding_path),
        "schema_ref": schema_ref,
        "schema_sha256": sha256_file(schema_path),
        "validator_ref": validator_ref,
        "validator_sha256": sha256_file(validator_path),
        "raw_output_ref": raw_path.relative_to(repo_root).as_posix(),
        "raw_output_sha256": hashlib.sha256(raw_bytes).hexdigest(),
    }
    # Reader capabilities belong to the admitted owning session. Never obtain
    # them or an external reference allowlist from a candidate or an Issue.
    if validator.get("inline_output") and evidence_manifest is None:
        # The existing runner passes the exact candidate once beside this digest.
        # Keep content out of the bounded sidecar and out of the Issue.
        evidence_manifest = {"raw_output_sha256": packet["raw_output_sha256"],
                             "execution_id": execution_id, "resolved_source_refs": {}}
    if source_readers and execution_id and validator.get("inline_output"):
        from scripts.lf_profile_native_context import resolved_evidence
        refs = [row["source_ref"] for row in (profile_output.get("evidence_map") or [])
                if isinstance(row, dict) and isinstance(row.get("source_ref"), str)]
        evidence_manifest["resolved_source_refs"] = resolved_evidence(
            execution_id, refs, **source_readers)
    attach_bound_evidence_manifest(repo_root, packet, evidence_manifest)
    packet_path = repo_root / "profile-native-validation-binding.json"
    packet_path.write_text(
        json.dumps(packet, ensure_ascii=False, sort_keys=True, separators=(",", ":")),
        encoding="utf-8",
    )

    runner = repo_root / "skills" / "profile_creator" / "validators" / "run_bound_profile_output_validator_v1.py"
    proc = subprocess.run(
        [sys.executable, str(runner), "--root", str(repo_root), "--binding", str(packet_path)],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, cwd=repo_root, timeout=30, check=False,
    )
    validation_path = repo_root / "profile-native-validation.json"
    validation_path.write_bytes(proc.stdout)
    try:
        receipt = json.loads(proc.stdout)
    except ValueError:
        private_native_replay_diagnostic("OUTPUT_VALIDATE", None, {"code":"PROFILE_BOUND_VALIDATOR_NON_JSON"})
        raise ValueError("PROFILE_BOUND_VALIDATOR_NON_JSON")
    if (proc.returncode != 0
        or not isinstance(receipt, dict)
        or receipt.get("status") != "CANDIDATE_OUTPUT_PARITY_OBSERVED"
        or receipt.get("structural_check_executed") is not True
        or receipt.get("profile_validator_executed") is not True
        or receipt.get("source_readback_matched") is not True
        or receipt.get("blocking_codes") != []):
        private_native_replay_diagnostic("OUTPUT_VALIDATE", None, {
            "code":"PROFILE_BOUND_VALIDATOR_NOT_PASS",
            "blocking_codes":receipt.get("blocking_codes") if isinstance(receipt, dict) else None,
            "validator_errors":receipt.get("validator_errors") if isinstance(receipt, dict) else None,
        }, validator_ref=validator_ref)
        raise ValueError("PROFILE_BOUND_VALIDATOR_NOT_PASS")

    run_id = os.environ.get("GITHUB_RUN_ID", "UNKNOWN")
    repository = os.environ["GITHUB_REPOSITORY"]
    artifact = f"profile-native-output-{run_id}"
    raw_ref = f"actions://{repository}/runs/{run_id}/artifact/{artifact}/profile-native-output.json"
    validator_ref_evidence = (
        f"actions://{repository}/runs/{run_id}/artifact/{artifact}/profile-native-validation.json"
    )
    return receipt, raw_ref, validator_ref_evidence


SEMANTIC_CHECKS = (
    "context_resolution_valid", "evidence_supported", "decision_resolves_objective",
    "authority_resolution_valid", "constraints_preserved", "claims_authorized",
    "materiality_handled_correctly", "tradeoff_defensible",
    "acceptance_detects_wrong_implementation", "handoff_implementation_ready",
    "router_direct_consistency", "counterfactual_trajectory",
)


def semantic_repair_fields(reply):
    fields = {}
    checks = reply.get("failed_checks")
    if isinstance(checks, list):
        fields["failed_checks"] = [key for key in checks if key in SEMANTIC_CHECKS]
    if reply.get("next_step") in ("execute_profile", "semantic_judge"):
        fields["next_step"] = reply["next_step"]
    # Only the existing bridge and D07 actions may cross the private boundary.
    if reply.get("next_action") in (
        "RESUME_SAME_RUN_VIA_D07",
        "Reconcile the recorded budget or deadline; do not restart or grant authority.",
        "Recover the original authenticated carrier; do not transfer authority.",
        "Reconcile the original repair deadline; do not restart.",
        "Consume the existing CI order before claiming recorded evidence.",
        "Reconsult the exact order when the current lease releases; preserve deadline and budget.",
        "Reconcile the exact queue and order; no reservation committed.",
    ):
        fields["next_action"] = reply["next_action"]
    return fields


def validate_independent_semantic_review(review):
    mode = review.get("review_mode")
    if mode != "CURRENT_CONTEXT_REVIEW":
        raise ValueError("PROFILE_SEMANTIC_REVIEW_MODE_INVALID")
    expected_verdict = "PASS_REVIEWED_CURRENT_CONTEXT"
    if review.get("verdict") != expected_verdict:
        raise ValueError("PROFILE_SEMANTIC_REVIEW_NOT_PASS")
    checks = review.get("decision_checks")
    if not isinstance(checks, dict) or set(checks) != set(SEMANTIC_CHECKS):
        raise ValueError("PROFILE_SEMANTIC_REVIEW_CHECKS_INVALID")
    route_status = review.get("router_direct_consistency")
    if route_status not in ("NOT_TESTED", "PASS"):
        raise ValueError("PROFILE_SEMANTIC_REVIEW_ROUTER_DIRECT_INVALID")
    for name, check in checks.items():
        if (not isinstance(check, dict)
            or not isinstance(check.get("reason"), str) or not check["reason"].strip()
            or not isinstance(check.get("source_refs"), list) or not check["source_refs"]):
            raise ValueError("PROFILE_SEMANTIC_REVIEW_CHECK_FAILED:" + name)
        if name == "router_direct_consistency" and route_status == "NOT_TESTED":
            if check.get("result") != "not_applicable" or check.get("applicability") != "ROUTER_ONLY":
                raise ValueError("PROFILE_SEMANTIC_ROUTER_ONLY_APPLICABILITY_INVALID")
        elif name == "router_direct_consistency":
            router_ref = check.get("router_execution_ref")
            direct_ref = check.get("direct_execution_ref")
            if (check.get("result") not in (True, "true")
                or check.get("applicability") != "AUTHORIZED_COMPARISON"
                or not isinstance(router_ref, str) or not router_ref.strip()
                or not isinstance(direct_ref, str) or not direct_ref.strip()
                or direct_ref == router_ref
                or router_ref not in check["source_refs"]
                or direct_ref not in check["source_refs"]):
                raise ValueError("PROFILE_SEMANTIC_ROUTER_DIRECT_COMPARISON_UNPROVEN")
        elif check.get("result") not in (True, "true"):
            raise ValueError("PROFILE_SEMANTIC_REVIEW_CHECK_FAILED:" + name)
    if (review.get("producer_independence_proven") is not False
            or review.get("reviewer_is_producer") is not True
            or review.get("model_call_count") != 0):
        raise ValueError("PROFILE_CURRENT_CONTEXT_REVIEW_PROVENANCE_INVALID")
    if review.get("unsupported_claims") != [] or review.get("blocking_codes") != []:
        raise ValueError("PROFILE_SEMANTIC_REVIEW_BLOCKED")
    if not isinstance(review.get("source_refs"), list) or not review["source_refs"]:
        raise ValueError("PROFILE_SEMANTIC_REVIEW_SOURCE_REFS_REQUIRED")
    if not isinstance(review.get("resolved_context_refs"), list) or not review["resolved_context_refs"]:
        raise ValueError("PROFILE_SEMANTIC_REVIEW_CONTEXT_REFS_REQUIRED")
    if not review.get("counterfactual_result"):
        raise ValueError("PROFILE_SEMANTIC_REVIEW_COUNTERFACTUAL_REQUIRED")
    if mode == "CURRENT_CONTEXT_REVIEW":
        normalize_current_context_counterfactual(review)
    for key in ("candidate_sha256", "scope_packet_sha256"):
        if not isinstance(review.get(key), str) or not re.fullmatch(r"[0-9a-f]{64}", review[key]):
            raise ValueError("PROFILE_SEMANTIC_REVIEW_HASH_INVALID:" + key)


def normalize_current_context_counterfactual(review):
    """Match the deployed V2 trust contract while preserving real counterfactual evidence."""
    if review.get("review_mode") != "CURRENT_CONTEXT_REVIEW":
        return review
    counterfactual = review.get("counterfactual_result")
    if isinstance(counterfactual, dict):
        examples = counterfactual.get("counterfactuals")
        if counterfactual.get("status") != "PASS" or not isinstance(examples, list) or not examples:
            raise ValueError("PROFILE_CURRENT_CONTEXT_COUNTERFACTUAL_NOT_PASS")
        return {**review, "counterfactual_result": "PASS", "counterfactual_details": counterfactual}
    if counterfactual != "PASS":
        raise ValueError("PROFILE_CURRENT_CONTEXT_COUNTERFACTUAL_NOT_PASS")
    return review


def build_semantic_receipt(review):
    review = normalize_current_context_counterfactual(review)
    validate_independent_semantic_review(review)
    verdict = review["verdict"]
    return {
        "status": "PASS",
        "verdict": verdict,
        "validator_status": "PASS",
        "review_mode": "CURRENT_CONTEXT_REVIEW",
        "reviewer_is_producer": True,
        "producer_independence_proven": False,
        "model_call_count": 0,
        "candidate_sha256": review["candidate_sha256"],
        "scope_packet_sha256": review["scope_packet_sha256"],
        "result": {
            "verdict": verdict,
            "candidate_sha256": review["candidate_sha256"],
            "scope_packet_sha256": review["scope_packet_sha256"],
            "unsupported_claims": [],
            "blocking_codes": [],
        },
        "judge_v3_evidence": review,
        "content_findings": [],
    }


def complete_native_profile_semantic_and_report(execution_id, source, semantic_review, source_revision, digest, headers, parent_handoff=None, *, private_ref=None):
    """Same EJECUCION_PERFIL_LF run; validated Step50/60 must precede recorded V3/80."""
    phase = "SEMANTIC_JUDGE_REQUIRED"
    if semantic_review is None:
        return record_incomplete_continuation(
            execution_id, source.get("profile_code"), phase,
            "semantic_judge", "SOURCE_SUPPORTED_V3_REVIEW", parent_handoff=parent_handoff,
        )
    if semantic_review.get("verdict") != "PASS_REVIEWED_CURRENT_CONTEXT":
        from lf_semantic_fail_feedback import persist_feedback
        try:
            feedback = persist_feedback(
                semantic_review, execution_id, source.get("profile_code"),
                Path.cwd() / "profile-semantic-judge.json",
            )
        except (ValueError, TypeError) as exc:
            print(json.dumps({"phase": "SEMANTIC_REVIEW", "code": str(exc)}))
            return 1
        if private_ref is not None:
            if private_ref["kind"] != "semantic_judge_review":
                raise ValueError("PRIVATE_NATIVE_SEMANTIC_REFERENCE_REQUIRED")
            # Keep the full review in its immutable private source. The same
            # Edge continuation re-reads it and binds the rejection to 40/50/60.
            code, reply = call_json(EDGE_URL, {
                "action": "profile_native_continue_v1",
                "execution_id": execution_id,
                "source_revision": source_revision,
                "source_digest": digest,
                "semantic_judge_result": {
                    "status": "FAIL", "verdict": feedback["verdict"],
                    "candidate_sha256": feedback["candidate_sha256"],
                    "scope_packet_sha256": feedback["scope_packet_sha256"],
                },
                "semantic_evidence_ref": private_native_evidence_ref(execution_id, private_ref),
                "private_material_ref": private_ref,
            }, headers)
            private_native_replay_diagnostic("SEMANTIC_REVIEW", code, reply)
            repair = semantic_repair_fields(reply) if code == 409 and reply.get("phase") == "SEMANTIC_REPAIR_REQUIRED" else {}
            print(json.dumps({"phase": "SEMANTIC_REPAIR_REQUIRED", "status": code,
                              "code": reply.get("code"), "execution_id": execution_id, **repair}))
            return 1  # A durable BLOCK is never completion.
        print(json.dumps({
            "phase": feedback["phase"], "outcome": feedback["outcome"],
            "verdict": feedback["verdict"],
            "execution_id": feedback["execution_id"],
            "next_action": feedback["next_action"],
        }, ensure_ascii=False))
        return 1
    try:
        validate_independent_semantic_review(semantic_review)
    except ValueError as exc:
        private_native_replay_diagnostic("SEMANTIC_REVIEW", None, {"code":"PROFILE_NATIVE_LOCAL_SEMANTIC_VALIDATION_FAILED"})
        print(json.dumps({"phase":"SEMANTIC_REVIEW","code":str(exc)}))
        return 1
    semantic_path = Path.cwd() / "profile-semantic-judge.json"
    semantic_path.write_text(
        json.dumps(semantic_review, ensure_ascii=False, sort_keys=True, separators=(",", ":")),
        encoding="utf-8",
    )
    run_id = os.environ.get("GITHUB_RUN_ID", "UNKNOWN")
    repository = os.environ["GITHUB_REPOSITORY"]
    artifact = f"profile-native-output-{run_id}"
    semantic_ref = (
        f"actions://{repository}/runs/{run_id}/artifact/{artifact}/profile-semantic-judge.json"
    )
    submit = {
        "action": "profile_native_continue_v1",
        "execution_id": execution_id,
        "source_revision": source_revision,
        "source_digest": digest,
        "semantic_judge_result": build_semantic_receipt(semantic_review),
        "semantic_evidence_ref": semantic_ref,
    }
    if private_ref is not None:
        if private_ref["kind"]!="semantic_judge_review":
            raise ValueError("PRIVATE_NATIVE_SEMANTIC_REFERENCE_REQUIRED")
        submit["private_material_ref"]=private_ref
        submit["semantic_evidence_ref"]=private_native_evidence_ref(execution_id,private_ref)
    code, closed = call_json(EDGE_URL, submit, headers)
    if code != 200:
        private_native_replay_diagnostic("SEMANTIC_OR_REPORT_RECORD", code, closed)
        print(json.dumps({
            "phase":"SEMANTIC_OR_REPORT_RECORD","status":code,
            "code":closed.get("code"),"details":(closed.get("result") or {}).get("details"),"open_child_operations":(closed.get("result") or {}).get("open_child_operations"),
        }, ensure_ascii=False))
        return 1
    print(json.dumps({
        "execution_id": execution_id,
        "profile_code": closed.get("profile_code"),
        "phase": closed.get("phase"),
        "next_gate": closed.get("next_gate"),
    }, ensure_ascii=False))
    if closed.get("phase") != "PROFILE_EXECUTION_COMPLETED":
        private_native_replay_diagnostic("SEMANTIC_OR_REPORT_RECORD", None, {"code":"PRIVATE_NATIVE_NONTERMINAL"})
        return 1
    return 0



# Explicit nonterminal result; a batch PASS is not completion of the skill.
SKILL_CREATION_NATIVE_ACTION_REQUIRED = 75

def skill_dispatch_batch_valid(batch):
    return (isinstance(batch, list) and 1 <= len(batch) <= 7
            and all(isinstance(s, dict) and set(s) == {"step_id", "evidence_ref", "evidence_payload"}
                    and isinstance(s["step_id"], str) and re.fullmatch(r"[a-z][a-z0-9_]{0,95}", s["step_id"])
                    and s["step_id"] != "init_execution"
                    and isinstance(s["evidence_ref"], str) and 1 <= len(s["evidence_ref"]) <= 1500
                    and isinstance(s["evidence_payload"], dict)
                    and len(json.dumps(s["evidence_payload"], ensure_ascii=False)) <= 44000
                    and not any(k in s["evidence_payload"] for k in ("server_assertions", "server_hard_fails",
                        "trust_validation", "derived_result", "derived_by_judge", "step_result", "mini_judge_result"))
                    for s in batch)
            and len({s["step_id"] for s in batch}) == len(batch)
            and len(json.dumps(batch, ensure_ascii=False)) <= 52000)

def run_skill_creation_dispatch(request, first_reply, *, native_dispatch=None):
    """Dispatch canonical next steps with actual evidence, not status text.

    The optional callable belongs to the authorized in-process native worker.
    It is never read from an issue or executed as arbitrary code. The current
    CLI has no callable cognitive worker: it consumes only supplied evidence.
    A missing worker or separate write authority is a nonterminal handoff.
    """
    reply = first_reply
    pending = list(request.get("continuation_batches", []))
    sent = {s["step_id"] for s in request["steps"]}
    repair_attempts = {}
    parent, child = request["execution_id"], request["child_execution_id"]
    for _ in range(76):
        cursor = reply.get("next_step")
        disposition = reply.get("continuation_disposition")
        if reply.get("child_completed") is True:
            return 0 if cursor == "RETURN_TO_PARENT_PROFILE" and not pending else 1
        if disposition not in ("CONTINUE", "RETURN_TO_WORKER_FOR_SELF_REPAIR"):
            return 1
        cp_path = Path.cwd() / "profile-native-continuation.json"
        checkpoint = json.loads(cp_path.read_text(encoding="utf-8"))
        if (checkpoint.get("execution_id") != parent or checkpoint.get("child_execution_id") != child
                or checkpoint.get("operation_code") != "CREACION_SKILL_LF"
                or checkpoint.get("next_step") != cursor or checkpoint.get("child_completed") is not False):
            return 1
        separate = cursor in ("github_write", "github_write_SEPARATE_GOVERNED_GATE")
        repair = disposition == "RETURN_TO_WORKER_FOR_SELF_REPAIR"
        checkpoint.update(next_action="INVOKE_EXISTING_SEPARATE_GOVERNED_WRITE_ROUTE" if separate else
                          "REPAIR_AND_RESUBMIT_EXACT_STEP" if repair else "EXECUTE_AND_SUBMIT_EXACT_NEXT_STEP",
                          terminal_response_allowed=False, user_action_required=False,
                          dispatch_status="ACTION_REQUIRED")
        cp_path.write_text(json.dumps(checkpoint, sort_keys=True, ensure_ascii=False) + "\n", encoding="utf-8")
        if separate:
            print(json.dumps({"phase": "SKILL_CREATION_DISPATCH", "status": "SEPARATE_GOVERNED_ACTION_REQUIRED",
                              "next_step": cursor, "child_execution_id": child}))
            return SKILL_CREATION_NATIVE_ACTION_REQUIRED
        if repair:
            if native_dispatch is None or repair_attempts.get(cursor, 0) >= 1:
                return SKILL_CREATION_NATIVE_ACTION_REQUIRED
            repair_attempts[cursor] = 1
            batch = native_dispatch(checkpoint)
            if not isinstance(batch, list) or len(batch) != 1:
                return 1
        elif pending:
            batch = pending.pop(0)
        elif native_dispatch is not None:
            batch = native_dispatch(checkpoint)
        else:
            print(json.dumps({"phase": "SKILL_CREATION_DISPATCH", "status": "NATIVE_EXECUTOR_REQUIRED",
                              "next_step": cursor, "child_execution_id": child}))
            return SKILL_CREATION_NATIVE_ACTION_REQUIRED
        if not skill_dispatch_batch_valid(batch) or batch[0]["step_id"] != cursor:
            return 1
        names = {s["step_id"] for s in batch}
        if "github_write" in names or (not repair and names & sent):
            return 1
        current = {**request, "steps": batch}
        code, reply = call_json(EDGE_URL, {"action": "profile_native_skill_step_batch_v1",
            "execution_id": parent, "child_execution_id": child, "steps": batch},
            {"authorization": f"Bearer {oidc()}"})
        if not isinstance(reply, dict) or reply.get("operation_code") != "CREACION_SKILL_LF":
            return 1
        success = (code == 200 and reply.get("outcome") == "SKILL_CHILD_STEP_BATCH_RECORDED"
                   and reply.get("steps_recorded") == len(batch)
                   and reply.get("execution_id") == parent and reply.get("child_execution_id") == child)
        if not record_skill_creation_checkpoint(current, reply, code, success):
            return 1
        if success:
            sent.update(names)
        elif reply.get("continuation_disposition") != "RETURN_TO_WORKER_FOR_SELF_REPAIR":
            return 1
    return 1


def github_actions_read_receipt(api, read_job_log, *, repository, run_id, head_sha, job_name, marker,
                                artifact_name=None, read_artifact=None):
    """Read all jobs of the exact run/attempt, without granting effect authority.
    api is the existing authenticated GitHub transport; no fixed run/PR/SHA.
    """
    if (not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+",repository)
            or type(run_id) is not int or run_id<=0 or not re.fullmatch(r"[0-9a-f]{40}",head_sha)
            or not isinstance(job_name,str) or not job_name.strip()
            or not isinstance(marker,str) or not marker.strip()):
        raise ValueError("CI_RECEIPT_IDENTITY_INVALID")
    root=f"repos/{repository}/actions/runs/{run_id}"
    run=api(root)
    attempt=run.get("run_attempt")
    if (run.get("id")!=run_id or run.get("head_sha")!=head_sha or type(attempt) is not int
            or attempt<=0):
        raise ValueError("CI_RECEIPT_RUN_MISMATCH")
    pages=api(f"{root}/attempts/{attempt}/jobs?per_page=100","--paginate","--slurp")
    if not isinstance(pages,list) or not pages:
        raise ValueError("CI_RECEIPT_PAGES_MISSING")
    jobs={}
    for page in pages:
        if not isinstance(page,dict) or not isinstance(page.get("jobs"),list):
            raise ValueError("CI_RECEIPT_PAGE_INVALID")
        for job in page["jobs"]:
            if type(job.get("id")) is not int or job["id"] in jobs:
                raise ValueError("CI_RECEIPT_DUPLICATE_JOB")
            jobs[job["id"]]=job
    if any(p.get("total_count")!=len(jobs) for p in pages):
        raise ValueError("CI_RECEIPT_PAGINATION_INCOMPLETE")
    matched=[j for j in jobs.values() if j.get("name")==job_name]
    if len(matched)!=1:
        raise ValueError("CI_RECEIPT_JOB_NOT_UNIQUE")
    job=matched[0]
    if (job.get("run_id")!=run_id or job.get("head_sha")!=head_sha
            or job.get("run_attempt")!=attempt or job.get("status")!="completed"
            or job.get("conclusion")!="success"):
        raise ValueError("CI_RECEIPT_JOB_NOT_VERIFIED")
    artifact_ref=None
    if artifact_name is not None:
        # Active workflow: completed jobs can have published artifacts before
        # their aggregate run log is available. Resolve exactly one indexed
        # artifact from this run; no polling cycle on our own workflow.
        if (not callable(read_artifact) or not isinstance(artifact_name,str)
                or not artifact_name.endswith("-"+head_sha)):
            raise ValueError("CI_RECEIPT_ARTIFACT_IDENTITY_INVALID")
        query=urllib.parse.urlencode({"name":artifact_name,"per_page":100})
        artifact_pages=api(f"{root}/artifacts?{query}","--paginate","--slurp")
        artifacts=[item for page in artifact_pages for item in page["artifacts"]]
        if (not artifact_pages or any(page["total_count"]!=len(artifacts) for page in artifact_pages)):
            raise ValueError("CI_RECEIPT_ARTIFACT_PAGINATION_INCOMPLETE")
        matches=[x for x in artifacts if x.get("name")==artifact_name and x.get("expired") is False
                 and x.get("workflow_run",{}).get("id")==run_id
                 and x["workflow_run"].get("head_sha")==head_sha
                 and type(x.get("id")) is int and re.fullmatch(r"sha256:[a-f0-9]{64}",x.get("digest",""))]
        if len(matches)!=1:
            raise ValueError("CI_RECEIPT_ARTIFACT_NOT_UNIQUE")
        artifact=matches[0]
        # The caller uses the existing authenticated artifact downloader,
        # which verifies archive digest. Bind content to exact run attempt.
        payload=read_artifact(artifact)
        if (not isinstance(payload,dict) or payload.get("head_sha")!=head_sha
                or payload.get("run_id")!=run_id or payload.get("run_attempt")!=attempt):
            raise ValueError("CI_RECEIPT_ARTIFACT_CONTENT_MISMATCH")
        artifact_ref={"artifact_id":artifact["id"],"name":artifact_name,"archive_digest":artifact["digest"]}
    else:
        if run.get("status")!="completed":
            raise ValueError("CI_RECEIPT_TERMINAL_LOG_UNAVAILABLE_USE_ARTIFACT")
        log=read_job_log(job["id"])
        rows=[line.split(marker,1)[1].strip() for line in log.splitlines()
              if marker in line and not line.split(marker,1)[0].strip().endswith('"')
              and line.split(marker,1)[1].strip().startswith("{")]
        if len(rows)!=1:
            raise ValueError("CI_RECEIPT_MARKER_NOT_UNIQUE")
        payload=json.loads(rows[0])
    # Re-read run identity after all pages and log retrieval.
    again=api(root)
    if again.get("head_sha")!=head_sha or again.get("run_attempt")!=attempt:
        raise ValueError("CI_RECEIPT_RUN_CHANGED")
    return {"schema_version":"LF_HARNESS_CI_RECEIPT_V1","repository":repository,
            "head_sha":head_sha,"run_id":run_id,"run_attempt":attempt,"job_id":job["id"],
            "job_name":job_name,"pages":len(pages),"jobs_read":len(jobs),
            "marker":marker,"payload":payload,"artifact":artifact_ref,
            "source":"EXACT_SHA_ARTIFACT" if artifact_ref else "TERMINAL_JOB_LOG",
            "job_started_at":job.get("started_at"),"job_completed_at":job.get("completed_at"),
            "payload_sha256":hashlib.sha256(json.dumps(payload,sort_keys=True,ensure_ascii=False,
                separators=(",",":")).encode()).hexdigest(),
            "effect_authority":False}


def summarize_attempt_telemetry(*, execution_id, trusted_attempts):
    """Consolidate exact ledger rows; count coverage per field/source.
    Unknown native usage never becomes zero. No new telemetry writer or RUN.
    """
    fields=("worker_ms","tokens_in","tokens_out","model_calls","judge_ms",
            "judge_tokens_in","judge_tokens_out","judge_model_calls","harness_overhead_ms","artifact_bytes")
    rows={};groups={}
    for row in trusted_attempts:
        if (not isinstance(row,dict) or row.get("execution_id")!=execution_id
                or type(row.get("attempt_id")) is not int or row["attempt_id"]<=0
                or row["attempt_id"] in rows or row.get("telemetry_source") not in ("MEASURED","ESTIMATED")):
            raise ValueError("ATTEMPT_TELEMETRY_IDENTITY_INVALID")
        rows[row["attempt_id"]]=row
        group=groups.setdefault(row["telemetry_source"],{"attempts":0,"fields":
            {k:{"count":0,"sum":None,"unknown":0} for k in fields},"reuse_matches":0})
        group["attempts"]+=1
        group["reuse_matches"]+=int(row.get("artifact_equal_to_reuse_source") is True)
        for key in fields:
            value=row.get(key);field=group["fields"][key]
            if value is None:
                field["unknown"]+=1;continue
            if type(value) not in (int,float) or value<0 or not __import__("math").isfinite(value):
                raise ValueError("ATTEMPT_TELEMETRY_VALUE_INVALID")
            field["count"]+=1
            field["sum"]=(field["sum"] or 0)+value
    # SQL-captured overhead and artifact bytes are observed quantities even
    # when the worker token count in the same row is marked ESTIMATED.
    return {"schema_version":"LF_HARNESS_ATTEMPT_TELEMETRY_SUMMARY_V1","execution_id":execution_id,
            "attempt_count":len(rows),"groups":groups,
            "observed_fields":["harness_overhead_ms","artifact_bytes"],
            "native_provider_usage_attested":False,
            "effect_authority":False,"new_persistent_registry":False}


def github_actions_find_run(api, *, repository, workflow_id, head_sha):
    """Resolve the exact earlier PR run dynamically, never via a fixed ID."""
    if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+",repository) or type(workflow_id) is not int or not re.fullmatch(r"[0-9a-f]{40}",head_sha):
        raise ValueError("CI_RECEIPT_SEARCH_INVALID")
    pages=api(f"repos/{repository}/actions/workflows/{workflow_id}/runs?event=pull_request&head_sha={head_sha}&per_page=100",
              "--paginate","--slurp")
    runs=[run for page in pages for run in page["workflow_runs"]]
    if not pages or any(page["total_count"]!=len(runs) for page in pages):
        raise ValueError("CI_RECEIPT_RUN_PAGINATION_INCOMPLETE")
    matches=[run for run in runs if run.get("head_sha")==head_sha and run.get("workflow_id")==workflow_id
             and run.get("status")=="completed"]  # individual receipt job, not workflow merge approval
    if not matches:
        raise ValueError("CI_RECEIPT_PREDECESSOR_NOT_FOUND")
    return max(matches,key=lambda row:row["id"])["id"]


class GitHubIssueDispatchReceiver:
    """Native port: callable(checkpoint) -> one evidence batch or None.

    No model or authority is supplied by this port. GitHub transports public
    sandbox references; the existing runner and Edge still validate evidence.
    A future authenticated receiver can implement the same callable without
    changing run_creator_continuation. Verify event/target/authority, repair
    known independent failures within scope, poll required CI to conclusion,
    use only the governed Train with explicit merge authority, and consume
    the next exact claim,
    with timer and SHA/cursor deduplication. Open PR discovery is not
    authorization. This port never selects or merges unrelated pull requests.
    This adapter is sandbox-only until an
    actual isolated native authority is registered. Never publish private data.
    """
    REQUEST = "LF_NATIVE_DISPATCH_REQUEST_V1\n"
    RESPONSE = "LF_NATIVE_DISPATCH_RESPONSE_V1\n"

    @staticmethod
    def digest(value):
        return hashlib.sha256(json.dumps(value, sort_keys=True, ensure_ascii=False,
                                        separators=(",", ":")).encode("utf-8")).hexdigest()

    @classmethod
    def from_environment(cls):
        if os.environ.get("LF_NATIVE_DISPATCH_RECEIVER") != "GITHUB_ISSUE_SANDBOX":
            return None
        return cls()

    def __init__(self):
        self.repo = os.environ.get("GITHUB_REPOSITORY", "")
        self.run = os.environ.get("GITHUB_RUN_ID", "")
        self.head = os.environ.get("HEAD_SHA", "")
        self.event_sha = os.environ.get("GITHUB_SHA", "")
        self.branch = os.environ.get("GITHUB_HEAD_REF") or os.environ.get("GITHUB_REF_NAME", "")
        self.pr_number = 0
        self.issue = 0
        if (os.environ.get("SUPABASE_ENV") != "sandbox"
                or EDGE_URL != "http://127.0.0.1:1"
                or os.environ.get("GITHUB_EVENT_NAME") != "pull_request"
                or os.environ.get("GITHUB_REF") == "refs/heads/main"
                or os.environ.get("GITHUB_RUN_ATTEMPT") != "1"
                or not re.fullmatch(r"[0-9]+", self.run)
                or not re.fullmatch(r"[a-f0-9]{40}", self.head)
                or not re.fullmatch(r"[a-f0-9]{40}", self.event_sha)
                or not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", self.repo)
                or not os.environ.get("GH_TOKEN")
                or not self.branch or self.branch == "main"
                or os.environ.get("LF_COST_MODE") != "ZERO_COST_ONLY"):
            raise ValueError("NATIVE_ISSUE_SANDBOX_TARGET_REQUIRED")
        # Resolve active PR from the actual event, not a branch-name convention.
        try:
            event = json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text(encoding="utf-8"))
            active = event["pull_request"]
            self.pr_number = active["number"]
            configured = os.environ.get("TRACKING_ISSUE", "").strip()
            markers = re.findall(r"(?m)^<!-- LF_SANDBOX_TRACKING_ISSUE=([1-9][0-9]*) -->\s*$", active.get("body") or "")
            if (len(markers)>1 or (configured and not re.fullmatch(r"[1-9][0-9]*",configured))
                    or (configured and markers and configured!=markers[0])
                    or (not configured and not markers)):
                raise ValueError("tracking configuration missing or ambiguous")
            self.issue = int(configured or markers[0])
            if (type(self.pr_number) is not int or self.pr_number <= 0 or self.issue <= 0
                    or event.get("number") != self.pr_number
                    or active["head"]["sha"] != self.head
                    or active["head"]["ref"] != self.branch
                    or active["head"]["repo"]["full_name"] != self.repo
                    or active["base"]["repo"]["full_name"] != self.repo
                    or active.get("state") != "open"
                    or active.get("author_association") != "OWNER"):
                raise ValueError("invalid binding")
        except (ValueError, TypeError, KeyError, OSError):
            raise ValueError("NATIVE_ISSUE_EVENT_BINDING_INVALID") from None
        self.owner = "timer:" + self.run
        self.seen = set()

    def gh(self, path, *args):
        result=subprocess.run(["gh", "api", path, *args], check=False,
            capture_output=True, text=True, timeout=30)
        if result.returncode:
            code=re.search(r"HTTP\s+([1-5][0-9]{2})",result.stderr)
            raise RuntimeError("NATIVE_ISSUE_GITHUB_TRANSPORT_FAILED:"+(code.group(1) if code else "COMMAND_FAILED"))
        return json.loads(result.stdout)

    def discover_open_prs(self):
        """Discovery only. Open PRs do not grant dispatch or merge authority."""
        result=subprocess.run(["gh","pr","list","--repo",self.repo,"--state","open",
            "--json","number,headRefName,headRefOid,isDraft","--limit","50"],
            capture_output=True,text=True,timeout=30,check=False)
        if result.returncode:
            print("OPEN_PR_DISCOVERY_UNAVAILABLE",flush=True)
            return []
        rows=json.loads(result.stdout)
        return [{"pr_number":r["number"],"head_sha":r["headRefOid"],
                 "branch":r["headRefName"],"draft":r["isDraft"],
                 "effect_authority":False} for r in rows
                if type(r.get("number")) is int and r.get("number")>0
                and re.fullmatch(r"[a-f0-9]{40}",r.get("headRefOid",""))
                and isinstance(r.get("headRefName"),str)
                and type(r.get("isDraft")) is bool]

    def comments(self):
        pages = self.gh(f"repos/{self.repo}/issues/{self.issue}/comments?per_page=100",
                        "--paginate", "--slurp")
        return [c for page in pages for c in page]

    def head_current(self):
        p = self.gh(f"repos/{self.repo}/pulls/{self.pr_number}")
        return (p.get("state") == "open" and p.get("head", {}).get("sha") == self.head
                and p["head"].get("ref") == self.branch
                and p["head"].get("repo", {}).get("full_name") == self.repo)

    def sql(self, query, eid, cursor):
        # Only the disposable carrier's exact run-local container is addressable.
        # psql variables are quoted by psql, never by shell interpolation.
        args = ["docker", "exec", "-i", "-e", "PGPASSWORD=fixture-only",
                "lf-native-" + self.run, "psql", "-h", "127.0.0.1", "-U", "postgres",
                "-d", "postgres", "-X", "-Atq", "-v", "ON_ERROR_STOP=1"]
        for k, v in {"eid":eid,"cursor":cursor,"head":self.head,
                     "event_sha":self.event_sha,"owner":self.owner,
                     "pr_number":str(self.pr_number),"tracking_issue":str(self.issue),"branch":self.branch}.items():
            args += ["-v", k+"="+v]
        return json.loads(subprocess.run(args, input=query, capture_output=True,
                                         check=True, text=True, timeout=20).stdout)

    def claim_readback(self, eid, cursor):
        return self.sql("""SELECT COALESCE(jsonb_agg(jsonb_build_object(
            'dispatch_id',d.dispatch_id,'execution_id',d.execution_id,'cursor_step',d.cursor_step,
            'lane',d.lane,'status',d.status,'claimed_by',d.claimed_by,'claimed_at',d.claimed_at,
            'head_sha',e.manifest->>'candidate_head_sha','event_sha',e.manifest->>'event_sha',
            'pr_number',e.manifest->'pr_number','tracking_issue',e.manifest->'tracking_issue',
            'branch',e.manifest->>'branch')), '[]')
            FROM private.lf_harness_dispatch_v1 d JOIN public.lf_operation_execution e USING(execution_id)
            WHERE d.execution_id=:'eid' AND d.cursor_step=:'cursor' AND d.status='CLAIMED'
            AND d.claimed_by=:'owner' AND e.status='IN_PROGRESS'
            AND e.manifest->>'fixture_only'='true' AND e.manifest->>'candidate_head_sha'=:'head'
            AND e.manifest->>'event_sha'=:'event_sha' AND e.manifest->>'pr_number'=:'pr_number'
            AND e.manifest->>'tracking_issue'=:'tracking_issue' AND e.manifest->>'branch'=:'branch'
            AND e.manifest->>'cost_mode'='ZERO_COST_ONLY';""", eid, cursor)

    @classmethod
    def response_material(cls, comment, binding, request_id, owner_id):
        # An issue comment is untrusted data. Require exact author and immutable
        # correlation to this request, not a claimed identity inside the body.
        raw = comment.get("body", "")
        if (comment.get("user", {}).get("id") != owner_id
                or comment.get("author_association") != "OWNER"
                or type(comment.get("id")) is not int or comment["id"] <= request_id
                or not isinstance(raw, str) or not raw.startswith(cls.RESPONSE)
                or len(raw) > 8000):
            return None
        try:
            answer = json.loads(raw[len(cls.RESPONSE):])
        except (ValueError, TypeError):
            return None
        if (not isinstance(answer, dict) or set(answer) != {"binding","request_comment_id","material","material_sha256"}
                or answer["binding"] != binding or answer["request_comment_id"] != request_id
                or not isinstance(answer["material"], str)
                or not 1 <= len(answer["material"]) <= 1000
                or cls.digest(answer["material"]) != answer["material_sha256"]):
            return None
        return answer

    def __call__(self, cp):
        eid, cursor = cp.get("execution_id"), cp.get("next_step")
        plan = cp.get("recovery_plan", {})
        contract = plan.get("next_step", {}).get("execute", {})
        # Only explicitly synthetic non-effect material may cross
        # this PUBLIC issue boundary. Never export arbitrary checkpoint data.
        if (not isinstance(eid, str) or not re.fullmatch(r"[A-Za-z0-9:._-]{3,200}",eid)
                or not isinstance(cursor,str) or not re.fullmatch(r"[a-z][a-z0-9_]{0,95}",cursor)
                or cp.get("child_execution_id") != eid
                or cp.get("cursor_source") != "HARNESS_RECOVERY_PLAN_AND_LEDGER_READBACK"
                or cp.get("terminal_response_allowed") is not False
                or cp.get("owning_chat_continuation", {}).get("effect_authority") is not False
                or contract.get("action") != "profile_native_creator_step_batch_v1"
                or contract.get("mode") not in {"BUILD_AND_SUBMIT","RERUN_AND_SUBMIT"}
                or contract.get("step_id") != cursor
                or (eid,cursor) in self.seen):
            return None
        # A read-only preflight refusal has not consumed the claim or issued
        # an effect. Allow the existing recovery contract to recheck it.
        if not self.head_current():
            return None
        issue = self.gh(f"repos/{self.repo}/issues/{self.issue}")
        owner_id = self.gh("repos/"+self.repo)["owner"]["id"]
        if (issue.get("number") != self.issue or issue.get("state") != "open"
                or issue.get("pull_request") is not None
                or issue.get("user",{}).get("id") != owner_id):
            print("NATIVE_TRACKING_ISSUE_NOT_AUTHORIZED",flush=True)
            return None
        # No replay: previous publications for the same head/run/step are refused.
        for comment in self.comments():
            raw = comment.get("body","")
            if (comment.get("user",{}).get("login")=="github-actions[bot]"
                    and isinstance(raw,str) and raw.startswith(self.REQUEST)):
                try:
                    old = json.loads(raw[len(self.REQUEST):])
                except ValueError:
                    continue
                previous_binding = old.get("binding") if isinstance(old,dict) else None
                if (isinstance(previous_binding,dict)
                        and previous_binding.get("pr_number")==self.pr_number
                        and previous_binding.get("head_sha")==self.head
                        and previous_binding.get("cursor_step")==cursor):
                    return None
        before = self.sql("""SELECT jsonb_build_object(
            'eligible',count(*) FILTER (WHERE d.status='QUEUED' AND d.lane='GPT_NATIVE'),
            'exact',count(*) FILTER (WHERE d.status='QUEUED' AND d.lane='GPT_NATIVE'
                AND d.execution_id=:'eid' AND d.cursor_step=:'cursor'
                AND e.manifest->>'fixture_only'='true' AND e.manifest->>'candidate_head_sha'=:'head'
                AND e.manifest->>'event_sha'=:'event_sha'
                AND e.manifest->>'pr_number'=:'pr_number' AND e.manifest->>'tracking_issue'=:'tracking_issue'
                AND e.manifest->>'branch'=:'branch' AND e.manifest->>'cost_mode'='ZERO_COST_ONLY'),
            'previous',count(*) FILTER (WHERE d.execution_id=:'eid' AND d.cursor_step=:'cursor' AND d.claimed_at IS NOT NULL))
            FROM private.lf_harness_dispatch_v1 d JOIN public.lf_operation_execution e USING(execution_id);""",eid,cursor)
        if before != {"eligible":1,"exact":1,"previous":0}:
            if before.get("eligible")==0:
                candidates=self.discover_open_prs()
                print("OPEN_PR_DISCOVERY_ONLY="+json.dumps(candidates,sort_keys=True),flush=True)
            print("EXACT_AUTHORIZED_DISPATCH_UNAVAILABLE",flush=True)
            return None
        print("NATIVE_ACTION_REQUIRED=75; TIMER_START", flush=True)
        started = time.monotonic()
        time.sleep(15)
        elapsed = round((time.monotonic()-started)*1000)
        if elapsed < 15000 or not self.head_current():
            return None
        # From this point a claim may have taken effect, even if transport
        # fails. No blind repetition of the claim/publication is allowed.
        self.seen.add((eid,cursor))
        claim = self.sql("""BEGIN;
            LOCK TABLE private.lf_harness_dispatch_v1 IN SHARE ROW EXCLUSIVE MODE;
            SELECT CASE WHEN
              (SELECT count(*) FROM private.lf_harness_dispatch_v1 WHERE status='QUEUED' AND lane='GPT_NATIVE')=1
              AND EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 d JOIN public.lf_operation_execution e USING(execution_id)
                WHERE d.status='QUEUED' AND d.lane='GPT_NATIVE' AND d.execution_id=:'eid'
                  AND d.cursor_step=:'cursor' AND e.status='IN_PROGRESS'
                  AND e.manifest->>'fixture_only'='true' AND e.manifest->>'candidate_head_sha'=:'head'
                  AND e.manifest->>'event_sha'=:'event_sha' AND e.manifest->>'pr_number'=:'pr_number'
                  AND e.manifest->>'tracking_issue'=:'tracking_issue' AND e.manifest->>'branch'=:'branch'
                  AND e.manifest->>'cost_mode'='ZERO_COST_ONLY')
              THEN public.lf_harness_dispatch_claim_v1('GPT_NATIVE',:'owner')
              ELSE jsonb_build_object('outcome','BLOCKED','code','EXACT_DISPATCH_NO_LONGER_ELIGIBLE') END;
            COMMIT;""",eid,cursor)
        rows = self.claim_readback(eid,cursor)
        if (claim.get("outcome")!="CLAIMED" or claim.get("execution_id")!=eid
                or claim.get("cursor_step")!=cursor or claim.get("lane")!="GPT_NATIVE"
                or len(rows)!=1 or rows[0].get("dispatch_id")!=claim.get("dispatch_id")):
            return None
        row = rows[0]
        binding = {"execution_id":eid,"cursor_step":cursor,"dispatch_id":row["dispatch_id"],
                   "head_sha":self.head,"event_sha":self.event_sha,"run_id":self.run,
                   "pr_number":self.pr_number,"tracking_issue":self.issue,
                   "claim_sha256":self.digest(row),"contract_sha256":self.digest(contract)}
        public = {"binding":binding,"branch":self.branch,"claim_readback":row,
                  "action":contract["action"],"mode":contract["mode"],"timer_ms":elapsed,
                  "fixture_only":True,"effect_authority":False,
                  "task":"Propose a short, concrete three-step plan to validate an isolated sandbox build without production writes. Return material only, not a judgment or authorization."}
        body = self.REQUEST+json.dumps(public,sort_keys=True,ensure_ascii=False)
        try:
            posted = self.gh(f"repos/{self.repo}/issues/{self.issue}/comments","--method","POST","-f","body="+body)
        except (RuntimeError,subprocess.TimeoutExpired) as exc:
            # An ambiguous POST is reconciled by exact body and bot identity;
            # never blindly repeat a dispatch.
            print("NATIVE_DISPATCH_POST_UNCONFIRMED:"+type(exc).__name__,flush=True)
            found=[c for c in self.comments() if c.get("body")==body
                   and c.get("user",{}).get("login")=="github-actions[bot]"]
            if len(found)!=1:
                return None
            posted=found[0]
        if (posted.get("body")!=body or posted.get("user",{}).get("login")!="github-actions[bot]"
                or type(posted.get("id")) is not int):
            return None
        print("NATIVE_DISPATCH_PUBLISHED="+json.dumps({"request_comment_id":posted["id"],"binding":binding}),flush=True)
        deadline = time.monotonic()+150
        while time.monotonic()<deadline:
            matches=[]
            for comment in self.comments():
                answer = self.response_material(comment,binding,posted["id"],owner_id)
                if answer is not None:
                    matches.append((comment,answer))
            if len(matches)>1:
                return None
            if len(matches)==1:
                comment,answer=matches[0]
                if not self.head_current() or self.claim_readback(eid,cursor)!=rows:
                    return None
                # Material is not evaluated or certified here. The existing
                # consumer must submit it to its own recorder/judge.
                receipt={"binding":binding,"request_comment_id":posted["id"],
                         "response_comment_id":comment["id"],"material_sha256":answer["material_sha256"],
                         "timer_ms":elapsed,"fixture_only":True,"production_write":False,
                         "effect_authority":False}
                Path("native-issue-dispatch-receipt.json").write_text(json.dumps(receipt,sort_keys=True)+"\n",encoding="utf-8")
                print("NATIVE_DISPATCH_CONSUMED="+json.dumps(receipt),flush=True)
                return [{"step_id":cursor,
                         "evidence_ref":f"github://{self.repo}/issues/comments/{comment['id']}",
                         "evidence_payload":{"sandbox_material":answer["material"],
                                             "artifact_sha256":answer["material_sha256"]}}]
            time.sleep(3)
        print("NATIVE_RECEIVER_TIMEOUT_NONTERMINAL",flush=True)
        return None



def consume_creator_specialized_step_readbacks(request, reply, checkpoint):
    """Accept the authenticated recorder's compact specialized judge projection.
    No new writer, second evaluator, or inference of contextual D09 completion.
    """
    failure = {"state":"UNDETERMINED","code":"CREATOR_SPECIALIZED_JUDGMENT_READBACK_REQUIRED",
               "action":"RECOVER_SPECIALIZED_JUDGMENT_READBACK","advance":False}
    if reply.get("code") == failure["code"]:
        return failure
    rows = reply.get("specialized_judgment_readbacks")
    if rows is None and reply.get("specialized_judgment_readback_required") is not True:
        return None  # compatibility: old deployed caller only
    try:
        expected = [item["step_id"] for item in request["steps"]]
        if (not isinstance(rows,list) or len(rows)!=len(expected) or len(set(expected))!=len(expected)
                or reply.get("specialized_judgment_readback_required") is not True
                or checkpoint["execution_id"]!=request["execution_id"]):
            return failure
        fields={"schema_version","execution_id","operation_code","step_id","judge_code","result","source","replay","effect_authority"}
        for step,row in zip(expected,rows):
            if (not isinstance(row,dict) or set(row)!=fields
                    or row["schema_version"]!="LF_CREATOR_SPECIALIZED_STEP_READBACK_V1"
                    or row["execution_id"]!=request["execution_id"] or row["step_id"]!=step
                    or row["operation_code"]!=checkpoint["operation_code"]
                    or not isinstance(row["judge_code"],str) or not row["judge_code"].strip()
                    or row["result"]!="STEP_CLEAN_PASS" or row["source"]!="CANONICAL_STEP_LEDGER_READBACK"
                    or type(row["replay"]) is not bool or row["effect_authority"] is not False):
                return failure
        return {"state":"VERIFIED_SPECIALIZED_STEP_READBACK","advance":True,
                "action":"CONTINUE_CANONICAL_NEXT_CONTRACT","steps":rows}
    except (KeyError,TypeError,AttributeError,ValueError):
        return failure


def consume_creator_judgment_readback(request, reply, checkpoint):
    """Consume authenticated recorder readback, never issue-body evidence.
    Consume specialized judgment only; no independent audit is a Creator prerequisite.
    Raw audit material stays out of public checkpoints.
    """
    declared = reply.get("native_evaluation_required") is True
    packet = reply.get("native_evaluation_readback")
    if packet is None and not declared:
        return None
    failure = {"state":"UNDETERMINED","code":"NATIVE_EVALUATION_READBACK_REQUIRED",
               "action":"RECOVER_SPECIALIZED_JUDGMENT_READBACK","advance":False}
    try:
        fields = {"receipt_candidate","trusted_receipt_readback"}
        if (not isinstance(packet,dict) or set(packet) != fields | {"step_id"}
                or len(request["steps"]) != 1 or packet["step_id"] != request["steps"][0]["step_id"]
                or packet["receipt_candidate"]["execution_id"] != request["execution_id"]
                or packet["receipt_candidate"]["context"]["step_id"] != packet["step_id"]
                or packet["receipt_candidate"]["context"]["operation"] != checkpoint["operation_code"]
                or checkpoint["execution_id"] != request["execution_id"]):
            return failure
        assets = Path(__file__).resolve().parents[1] / "sandbox/lf_contract_gate_test/transversal_assets"
        saved = list(sys.path)
        try:
            sys.path[:0] = [str(assets/"sandbox_construction"),str(assets/"capability_selector")]
            consumer = runpy.run_path(str(assets/"sandbox_construction/native_evaluation_consumer.py"))
        finally:
            sys.path[:] = saved
        outcome = consumer["accept_specialized_judgment_readback"](**{k:packet[k] for k in fields})
        follow = outcome["next_contract"]
        if (follow.get("effect_authority") is not False
                or follow.get("terminal_response_allowed") is not False
                or follow.get("continuity_required") is not True):
            return failure
        action = follow["action"]
        projection = {"state":outcome["state"],"action":action,
            "advance":outcome["state"] == "VERIFIED_SPECIALIZED_JUDGMENT_READBACK" and action == "CONTINUE_CANONICAL_NEXT_CONTRACT",
            "evaluated_step":packet["step_id"],"code":outcome.get("code"),
            "judgment_receipt_sha256":outcome.get("judgment_receipt_sha256")}
        # A same-cursor refusal from the existing recorder is required for
        # repair. Never invent a cursor rewind after an accepted step.
        guidance = reply.get("recovery_plan",{}).get("failure_guidance")
        h = checkpoint.get("blocked_handoff",{})
        if (action == "RESOLVE_REPAIR_AUTHORITY"
                and reply.get("continuation_disposition") == "RETURN_TO_WORKER_FOR_SELF_REPAIR"
                and h.get("cursor") == packet["step_id"] and h.get("retry_allowed") is True
                and isinstance(guidance,dict)
                and guidance.get("schema_version") == "LF_HARNESS_FAILURE_GUIDANCE_V1"
                and guidance.get("step_id") == packet["step_id"]
                and type(guidance.get("attempt_id")) is int and guidance["attempt_id"] > 0
                and guidance.get("repair_authorized") is False
                and guidance.get("effect_authority") is False and guidance.get("judge_required") is True):
            projection["same_cursor_repair"] = True
            projection["attempt_id"] = guidance["attempt_id"]
        return projection
    except (KeyError,TypeError,AttributeError,ValueError,OSError,ImportError):
        return failure


def harness_pre_stop_resolution(checkpoint, reason, *, request_sha256=None, receiver_available=False):
    """Existing enforcement, expressed as a nonterminal recovery contract.

    A transport failure is not a canonical blocker or permission. This contract
    identifies the work to resolve it; it never authorizes a replay of a write.
    """
    owner = checkpoint.get("owning_chat_continuation") or {}
    return {
        "schema_version": "LF_HARNESS_PRE_STOP_RESOLUTION_V1",
        "execution_id": checkpoint.get("execution_id"),
        "child_execution_id": checkpoint.get("child_execution_id"),
        "operation_code": checkpoint.get("operation_code"),
        "cursor": checkpoint.get("next_step"),
        "failure_reason": reason,
        "original_action": owner.get("action") or checkpoint.get("next_action"),
        "request_sha256": request_sha256,
        "receiver_available": receiver_available,
        "analysis_route": "EXISTING_CONTEXTUAL_SPECIALIZED_JUDGMENT",
        "claim_acceptance": "SOURCE_BOUND_PRE_STOP_ANALYSIS_AND_EXISTING_GOVERNED_READBACK",
        "recovery_guidance": owner.get("failure_guidance"),
        "analysis_instruction": (
            "Antes de afirmar agotamiento o bloqueo, vincula al plan fijado el recibo exacto "
            "de esta resolución como pre_stop_resolution_ref. Entrega al juez especializado "
            "la evaluación de cada control y de cada alternativa recuperada del descubrimiento "
            "existente, con referencias de evidencia y resultado. Una alternativa viable o "
            "sin resolver impide declarar bloqueo definitivo. La consistencia estructural "
            "no sustituye el juicio ni la autoridad del cierre."
        ),
        "action": "RESOLVE_CAUSE_REUSE_AND_RESUBMIT",
        "required_checks": ["READ_CURRENT_CONTRACT_AND_FIRST_CAUSE",
                            "DISCOVER_EXISTING_CAPABILITIES_AND_VERIFIED_SOLUTIONS",
                            "ASSESS_COMPATIBILITY_SCOPE_AND_ALTERNATIVES",
                            "REPAIR_ONLY_AFFECTED_DEPENDENCY_AND_VERIFY",
                            "RECONCILE_ORIGINAL_REQUEST_AND_RESUBMIT_IF_AUTHORIZED",
                            "CONSUME_NEXT_ELIGIBLE_CONTRACT_AND_INDEPENDENT_WORK"],
        "instruction": (
            "No conviertas una falla, ausencia o diagnóstico en bloqueo definitivo. "
            "Consulta primero el inventario vigente de reglas, procesos, skills, capacidades, "
            "recibos y reparaciones anteriores pertinentes a la causa; verifica sus versiones y "
            "compatibilidad. Demuestra qué alternativas fueron evaluadas y por qué son viables o no. "
            "Si existe solución reutilizable, invócala, corrige solo la brecha y verifica su efecto. "
            "Reemite la solicitud original con la misma identidad y cursor solo cuando el control "
            "competente habilite el reintento; si ya hubo efecto, recupera su recibo sin repetirlo. "
            "Consume el nuevo resultado y todos los contratos independientes autorizados. "
            "TABLA DE ENFORCEMENT: muestra al usuario una fila por cada contrato consumido, con texto literal emitido, alcance, acción recibida y ejecutada, evidencia y resultado, motivo exacto de detención y siguiente contrato; no sustituyas el texto por un resumen. Toda nueva acción es un nuevo contrato. Si no se consumió, identifícalo explícitamente y no lo cuentes como ejecutado. "
            "Solo un cierre o impedimento material acreditado por la autoridad aplicable permite "
            "detener el tramo afectado. No amplíes alcance, no inventes recibos, no repitas material."
        ),
        "terminal_response_allowed": False, "user_action_required": False,
        "effect_authority": False, "continue_independent_work": True,
        "blocker_accredited": False, "state": "RESOLUTION_REQUIRED",
    }


def run_creator_continuation(request, headers, *, native_dispatch=None):
    """Consume existing canonical gates and successive authorized in-process repairs.
    The optional native worker is supplied by trusted in-process code, never by
    an issue. No model invocation, authority grant, or replay of a failed batch.
    Further eligible repairs remain nonterminal; the server owns retry policy.
    """
    # D10: one bounded summary per invocation in the existing checkpoint.
    # Transport duration includes the network/recorder; it is NOT judge time.
    # No model provider usage information is available to this runner.
    metrics = {"schema_version":"LF_HARNESS_CREATOR_TRANSPORT_METRICS_V1",
               "scope":"CURRENT_RUNNER_INVOCATION_ONLY","transport_calls":0,
               "request_bytes":0,"transport_ms":0.0,"repair_submissions":0,
               "worker_handoffs":0,"worker_handoff_ms":0.0,"submitted_steps":0,
               "recorder_reported_steps":0,"reuse_claim_submissions":0,
               "native_model_calls":None,"native_tokens_in":None,"native_tokens_out":None,
               "judge_ms":None,"paid_model_api_calls_by_runner":0,
               "new_persistent_registry":False,"pre_stop_resolution_count":0,
               "pre_stop_delivery_recovered_count":0,"last_pre_stop_resolution":None}
    def creator_call(payload, headers, *, repair=False):
        metrics["transport_calls"] += 1
        metrics["request_bytes"] += len(json.dumps(payload).encode("utf-8"))
        metrics["submitted_steps"] += len(payload["steps"])
        metrics["repair_submissions"] += int(repair)
        metrics["reuse_claim_submissions"] += sum(
            "harness_reuse_claim" in step.get("evidence_payload",{}) for step in payload["steps"])
        started = time.perf_counter()
        try:
            status, reply = call_json(EDGE_URL, payload, headers)
            n = reply.get("steps_recorded") if isinstance(reply,dict) and reply.get("execution_id")==request["execution_id"] else None
            if type(n) is int and 0 <= n <= len(payload["steps"]):
                metrics["recorder_reported_steps"] += n
            return status, reply
        finally:
            metrics["transport_ms"] = round(metrics["transport_ms"] + (time.perf_counter()-started)*1000, 3)

    def dispatch_worker(cp):
        metrics["worker_handoffs"] += 1
        started = time.perf_counter()
        try:
            return native_dispatch(cp)
        finally:
            metrics["worker_handoff_ms"] = round(metrics["worker_handoff_ms"]+(time.perf_counter()-started)*1000,3)

    def judgment_allows_progress():
        cp = json.loads((Path.cwd() / "profile-native-continuation.json").read_text(encoding="utf-8"))
        judgment = cp.get("native_evaluation_continuation")
        return judgment is None or judgment.get("advance") is True or judgment.get("same_cursor_repair") is True

    def action_required(reason):
        # Local transport diagnostic only; the canonical server owns the
        # execution's status, retry limit, and suspension authority.
        path = Path.cwd() / "profile-native-continuation.json"
        cp = json.loads(path.read_text(encoding="utf-8"))
        cp.update(dispatch_status="ACTION_REQUIRED", dispatch_stop_reason=reason,
                  terminal_response_allowed=False, user_action_required=False,
                  creator_transport_metrics=dict(metrics),
                  pre_stop_resolution=harness_pre_stop_resolution(cp, reason,
                      request_sha256=(cp.get("pre_stop_resolution") or {}).get("request_sha256"),
                      receiver_available=native_dispatch is not None))
        owner = cp.get("owning_chat_continuation")
        if isinstance(owner, dict):
            owner.update(dispatch_stop_reason=reason, terminal_response_allowed=False,
                         user_action_required=False,
                         pre_stop_analysis_required_for_blocker_claim=True,
                         pre_stop_analysis_action=cp["pre_stop_resolution"]["action"])
        path.write_text(json.dumps(cp, sort_keys=True, ensure_ascii=False) + "\n", encoding="utf-8")
        print(json.dumps({"phase":"CREATOR_CONTINUATION_CHECKPOINT","status":"NATIVE_ACTION_REQUIRED",
                          "execution_id":request["execution_id"],"reason":reason,
                          "terminal_response_allowed":False}))
        return SKILL_CREATION_NATIVE_ACTION_REQUIRED

    def request_native_material(cp, validate, *, request_material):
        """Use the same native port to resolve an invalid/missing delivery and
        resend the exact material request. Never resend Edge effects here.
        A repeat without material change ends this transport attempt only.
        """
        request_sha = hashlib.sha256(json.dumps(request_material, sort_keys=True,
                     ensure_ascii=False, separators=(",",":")).encode("utf-8")).hexdigest()
        observed = set()
        working = dict(cp)
        while True:
            material = dispatch_worker(working)
            reason = validate(material)
            if reason is None:
                if observed:
                    metrics["pre_stop_delivery_recovered_count"] += 1
                    metrics["last_pre_stop_resolution"] = {
                        **metrics["last_pre_stop_resolution"],
                        "delivery_recovered":True,
                        "corrected_material_sha256":hashlib.sha256(json.dumps(material,sort_keys=True,
                            ensure_ascii=False,separators=(",",":")).encode("utf-8")).hexdigest(),
                        "causal_analysis_attested":False,"effect_authority":False}
                return material, None
            fingerprint = hashlib.sha256(json.dumps(material, sort_keys=True,
                          ensure_ascii=False, separators=(",",":"),default=str).encode("utf-8")).hexdigest()
            if fingerprint in observed:
                return None, reason
            observed.add(fingerprint)
            resolution = harness_pre_stop_resolution(cp, reason,
                request_sha256=request_sha, receiver_available=True)
            resolution["failed_delivery_sha256"] = fingerprint
            metrics["pre_stop_resolution_count"] += 1
            metrics["last_pre_stop_resolution"] = {
                "request_sha256":request_sha,"failure_reason":reason,
                "failed_delivery_sha256":fingerprint,"delivery_recovered":False,
                "causal_analysis_attested":False,"effect_authority":False}
            working = {**cp, "pre_stop_resolution": resolution,
                       "creator_transport_metrics":dict(metrics)}
            # Keep the original action/cursor and plan; the existing receiver
            # may now resolve its defect instead of blindly repeating material.
            path = Path.cwd() / "profile-native-continuation.json"
            path.write_text(json.dumps(working, sort_keys=True, ensure_ascii=False)+"\n",
                            encoding="utf-8")

    def repair_current(current, result):
        cp_path = Path.cwd() / "profile-native-continuation.json"
        failed = result.get("failed_step")
        # Evidence identity excludes the transport locator: a new URL for the
        # same payload is not a material repair. Track only this in-process
        # invocation; the durable server ledger remains authoritative.
        seen = {hashlib.sha256(json.dumps(item["evidence_payload"], sort_keys=True,
                 ensure_ascii=False, separators=(",",":")).encode("utf-8")).hexdigest()
                for item in current["steps"] if item["step_id"] == failed}
        while True:
            cp = json.loads(cp_path.read_text(encoding="utf-8"))
            handoff = cp.get("blocked_handoff", {})
            owner = cp.get("owning_chat_continuation", {})
            if (result.get("continuation_disposition") != "RETURN_TO_WORKER_FOR_SELF_REPAIR"
                    or result.get("failed_step") != failed
                    or cp.get("execution_id") != request["execution_id"]
                    or cp.get("child_execution_id") != request["execution_id"]
                    or handoff.get("cursor") != failed
                    or handoff.get("next_action") != "REPAIR_EVIDENCE_AND_REVALIDATE"
                    or owner.get("terminal_response_allowed") is not False
                    or handoff.get("effect_authority") is not False):
                return 1, result
            # The durable cursor identifies the failed unit; never replay other
            # accepted steps or cross a separate governed writer boundary.
            cp.update(next_action="REPAIR_AND_RESUBMIT_EXACT_STEP",
                      terminal_response_allowed=False, user_action_required=False,
                      dispatch_status="ACTION_REQUIRED")
            cp_path.write_text(json.dumps(cp, sort_keys=True, ensure_ascii=False) + "\n", encoding="utf-8")
            if handoff.get("retry_allowed") is not True:
                return action_required("REPAIR_NOT_AUTHORIZED_BY_RECORDER"), result
            if len(current["steps"]) != 1 or failed in {"pre_write_execution_binding_gate", "github_write",
                    "github_write_SEPARATE_GOVERNED_GATE", "RETURN_TO_PARENT_PROFILE"}:
                return action_required("REPAIR_REQUIRES_SEPARATE_SCOPE_OR_AUTHORITY"), result
            if native_dispatch is None:
                return action_required("NATIVE_RECEIVER_NOT_CONNECTED"), result
            def validate_repair(candidate):
                if (not skill_dispatch_batch_valid(candidate) or len(candidate) != 1
                        or candidate[0]["step_id"] != failed):
                    return "REPAIR_WORKER_EVIDENCE_INVALID"
                digest = hashlib.sha256(json.dumps(candidate[0]["evidence_payload"],sort_keys=True,
                          ensure_ascii=False,separators=(",",":")).encode("utf-8")).hexdigest()
                return "REPAIR_EVIDENCE_REPEATED_NO_MATERIAL_CHANGE" if digest in seen else None
            corrected, reason = request_native_material(cp, validate_repair,
                request_material={"execution_id":request["execution_id"],"step_id":failed,
                                  "action":"REPAIR_AND_RESUBMIT_EXACT_STEP",
                                  "original_steps":current["steps"]})
            if reason:
                return action_required(reason), result
            payload_sha = hashlib.sha256(json.dumps(corrected[0]["evidence_payload"],sort_keys=True,
                          ensure_ascii=False,separators=(",",":")).encode("utf-8")).hexdigest()
            seen.add(payload_sha)
            retry_request = {**request, "steps": corrected}
            status, retry = creator_call({
                "action": "profile_native_creator_step_batch_v1",
                "execution_id": request["execution_id"], "steps": corrected,
            }, {"authorization": f"Bearer {oidc()}"}, repair=True)
            accepted = (status == 200 and isinstance(retry, dict)
                        and retry.get("outcome") == "CREATOR_STEP_BATCH_RECORDED"
                        and retry.get("execution_id") == request["execution_id"]
                        and retry.get("steps_recorded") == 1 and retry.get("next_step") != failed)
            if not record_skill_creation_checkpoint(retry_request, retry, status, accepted, transport_metrics=metrics):
                return 1, result
            if not judgment_allows_progress():
                return action_required("SPECIALIZED_JUDGMENT_READBACK_REQUIRED"), retry
            if accepted:
                return 0, retry
            # An additional authorized repair is another contract, not a
            # terminal return. Reconcile the next server refusal in this loop.
            current, result = retry_request, retry if isinstance(retry, dict) else {}

    batches = [request["steps"], *request.get("continuation_batches", [])]
    # Use the existing receiver seam, not a second scheduler. Each dynamic
    # batch is constructed after the server's exact cursor/readback, never
    # from a precomputed step list. The CLI has no cognitive callback.
    accepted_steps = set()
    for index, steps in enumerate(batches):
        if index:
            headers = {"authorization": f"Bearer {oidc()}"}
        current = {**request, "steps": steps}
        code, reply = creator_call({
            "action": "profile_native_creator_step_batch_v1",
            "execution_id": request["execution_id"], "steps": steps,
        }, headers)
        success = (code == 200 and isinstance(reply, dict)
                   and reply.get("outcome") == "CREATOR_STEP_BATCH_RECORDED"
                   and reply.get("execution_id") == request["execution_id"]
                   and reply.get("steps_recorded") == len(steps))
        result = reply if isinstance(reply, dict) else {}
        print(json.dumps({"phase": "PROFILE_CREATOR_STEP_BATCH", "http_status": code,
            "execution_id": request["execution_id"], "outcome": result.get("outcome"),
            "code": result.get("code"), "steps_recorded": result.get("steps_recorded", 0),
            "batch_index": index + 1, "batch_count": len(batches),
            "no_file_write": True}, ensure_ascii=False))
        if not record_skill_creation_checkpoint(current, reply, code, success, transport_metrics=metrics):
            print(json.dumps({"phase": "CREATOR_CONTINUATION_CHECKPOINT", "outcome": "BLOCKED",
                              "code": "CREATOR_CONTINUATION_CHECKPOINT_INVALID"}))
            return 1
        if not judgment_allows_progress():
            return action_required("SPECIALIZED_JUDGMENT_READBACK_REQUIRED")
        if not success:
            disposition, result = repair_current(current, result)
            if disposition:
                return disposition
        # Consume deterministic gates in the same authorized run, only after the
        # preceding canonical readback; never fabricate the next semantic input.
        auto_consumed = set()
        while (result.get("next_step") in {"completeness", "manifest", "sandbox", "partial_scope_guard"}
               and not (index + 1 < len(batches) and result.get("next_step") == batches[index + 1][0]["step_id"])):
            name = result["next_step"]
            if name in accepted_steps or name in auto_consumed or any(s["step_id"] == name for s in steps):
                return 1
            auto_step = {"step_id": name, "evidence_ref": "server://creator-phase4/frozen-source",
                         "evidence_payload": {"blocking_codes": []}}
            current = {**request, "steps": [auto_step]}
            code, reply = creator_call({"action": "profile_native_creator_step_batch_v1",
                 "execution_id": request["execution_id"], "steps": [auto_step]},
                 {"authorization": f"Bearer {oidc()}"})
            result = reply if isinstance(reply, dict) else {}
            success = (code == 200 and result.get("outcome") == "CREATOR_STEP_BATCH_RECORDED"
                       and result.get("execution_id") == request["execution_id"]
                       and result.get("steps_recorded") == 1 and result.get("next_step") != name)
            if not record_skill_creation_checkpoint(current, reply, code, success, transport_metrics=metrics):
                return 1
            if not judgment_allows_progress():
                return action_required("SPECIALIZED_JUDGMENT_READBACK_REQUIRED")
            if not success:
                disposition, result = repair_current(current, result)
                if disposition:
                    return disposition
            auto_consumed.add(name)
        accepted_steps.update(s["step_id"] for s in steps)
        # Include any deterministic steps just consumed before the next handoff.
        accepted_steps.update(auto_consumed)
        cursor = result.get("next_step")
        boundary = cursor in {"pre_write_execution_binding_gate", "github_write",
                              "github_write_SEPARATE_GOVERNED_GATE", "RETURN_TO_PARENT_PROFILE"}
        if index + 1 < len(batches):
            expected = batches[index + 1][0]["step_id"]
            if cursor != expected or boundary or cursor in accepted_steps:
                print(json.dumps({"phase": "CREATOR_CONTINUATION_CHECKPOINT",
                    "outcome": "BLOCKED", "code": "CREATOR_NEXT_BATCH_CURSOR_MISMATCH_OR_AUTHORITY_BOUNDARY",
                    "next_step": cursor, "planned_step": expected}))
                return 1
            continue
        cp_path = Path.cwd() / "profile-native-continuation.json"
        cp = json.loads(cp_path.read_text(encoding="utf-8"))
        owner = cp.get("owning_chat_continuation", {})
        if (cp.get("execution_id") != request["execution_id"]
                or cp.get("child_execution_id") != request["execution_id"]
                or cp.get("next_step") != cursor
                or cp.get("continuation_disposition") != "CONTINUE"
                or cp.get("child_completed") is not False
                or owner.get("terminal_response_allowed") is not False
                or owner.get("effect_authority") is not False
                or not cursor or cursor in accepted_steps):
            return 1
        cp.update(next_action=owner["action"], terminal_response_allowed=False,
                  user_action_required=False, dispatch_status="ACTION_REQUIRED")
        cp_path.write_text(json.dumps(cp, sort_keys=True, ensure_ascii=False) + "\n", encoding="utf-8")
        # Only a fully reconciled Harness contract can drive an automatic
        # cognitive submission. Legacy cursors remain a recoverable handoff.
        plan = cp.get("recovery_plan", {})
        contract = plan.get("next_step", {}).get("execute", {})
        if (boundary or native_dispatch is None
                or cp.get("cursor_source") != "HARNESS_RECOVERY_PLAN_AND_LEDGER_READBACK"
                or plan.get("cursor") != cursor or contract.get("step_id") != cursor
                or contract.get("action") != "profile_native_creator_step_batch_v1"
                or contract.get("mode") not in {"BUILD_AND_SUBMIT", "RERUN_AND_SUBMIT", "SUBMIT_REUSE_CLAIM"}):
            print(json.dumps({"phase": "CREATOR_CONTINUATION_CHECKPOINT",
                "status": "NATIVE_ACTION_REQUIRED", "execution_id": request["execution_id"],
                "next_step": cursor, "receiver_connected": native_dispatch is not None,
                "terminal_response_allowed": False}))
            return action_required("SEPARATE_GOVERNED_AUTHORITY_REQUIRED" if boundary else
                "NATIVE_RECEIVER_NOT_CONNECTED" if native_dispatch is None else "CANONICAL_NEXT_CONTRACT_UNVERIFIED")
        def validate_next(candidate):
            if (not skill_dispatch_batch_valid(candidate) or len(candidate) != 1
                    or candidate[0]["step_id"] != cursor):
                return "NEXT_WORKER_EVIDENCE_INVALID_OR_ABSENT"
            payload = candidate[0]["evidence_payload"]
            if (contract["mode"] == "SUBMIT_REUSE_CLAIM"
                    and payload.get("harness_reuse_claim") != contract.get("harness_reuse_claim")):
                return "REUSE_CLAIM_MISMATCH"
            if contract["mode"] != "SUBMIT_REUSE_CLAIM" and "harness_reuse_claim" in payload:
                return "UNAUTHORIZED_REUSE_CLAIM"
            return None
        produced, reason = request_native_material(cp, validate_next, request_material=contract)
        if reason:
            return action_required(reason)
        batches.append(produced)
    return action_required("CANONICAL_NEXT_CONTRACT_REQUIRED")


class NativeOwnerRepairPort:
    """Operational D07 port on the existing authenticated Issue/Edge lane.

    The admitted owner, not this transport, corrects the authorized source.
    The successor is submitted through the same transition request with the
    exact event_id; Edge independently verifies ancestry, paths and CI/G05.
    No model, effect lease, new execution or budget is created here.
    """
    def __init__(self, send=None):
        self.send = send or (lambda payload, headers: call_json(EDGE_URL, payload, headers))

    def claim(self, request, result, handoff, headers):
        c = handoff["carrier"]
        payload = {"action":"harness_lifecycle_v1","op":"dispatch_claim_exact",
                   "execution_id":request["execution_id"],"dispatch_id":c["dispatch_id"],
                   "lane":c["lane"],"owner":c["owner"],
                   "order_receipt_sha256":result["receipt_sha256"]}
        status, envelope = self.send(payload,headers)
        x = envelope.get("result") if isinstance(envelope,dict) else None
        if status != 200 or not isinstance(envelope,dict) or envelope.get("outcome")!="OK":
            return {"state":"NOT_CLAIMED","code":(envelope or {}).get("code","DEPENDENCIES_D07_DISPATCH_EXACT_READBACK_UNAVAILABLE"),
                    "action":(envelope or {}).get("action","Reconsult the same recorded order before its deadline."),
                    "effect_authority":False}
        if (envelope.get("op")!="dispatch_claim_exact" or envelope.get("effect_authority") is not False
            or not isinstance(x,dict) or x.get("schema_version")!="LF_D07_EXACT_CLAIM_V1" or x.get("outcome")!="CLAIMED"
            or x.get("effect_authority") is not False or x.get("repair_order")!=handoff
            or x.get("repair_order_receipt_sha256")!=result["receipt_sha256"]
            or any(x.get(k)!=c[v] for k,v in (("execution_id","execution_id"),("cursor_step","step_id"),
                ("dispatch_id","dispatch_id"),("lane","lane"),("owner","owner")))
            or not isinstance(x.get("resume"),dict) or not isinstance(x.get("allowed_paths"),list)
            or not x["allowed_paths"] or any(not isinstance(p,str) or not p for p in x["allowed_paths"])):
            raise RuntimeError("API_DATA_CONTRACT_D07_DISPATCH_EXACT_READBACK_INVALID")
        resume=x["resume"]
        if (any(resume.get(k)!=c[k] for k in ("execution_id","step_id","event_id","event")) or
            resume.get("same_execution") is not True or resume.get("approvals_transferred") is not False or
            resume.get("ci_run_id")!=str(handoff["source"]["expected_subject"]["run_id"]) or
            resume.get("decide_with")!="lf_execution_transition_decide_v1"):
            raise RuntimeError("API_DATA_CONTRACT_D07_DISPATCH_EXACT_RESUME_INVALID")
        # Preserve original facts/references; the owner supplies ONLY the opaque
        # successor run identifier. No caller-supplied CI evidence or authority.
        reenter={k:v for k,v in request.items() if k not in ("action","ci_run_id","event_id")}
        reenter.update(schema_version="LF_HARNESS_LIFECYCLE_REQUEST_V1",event_id=c["event_id"])
        return {"state":"CLAIMED","claim":x,"budget":handoff["budget"],"deadline":handoff["deadline"],
                "owner_continuation":{"owner":c["owner"],"lane":c["lane"],"execution_id":c["execution_id"],
                    "next_action":"REPAIR_PUSH_AND_RECONSULT_VERIFIED_SUCCESSOR",
                    "source":handoff["source"],"allowed_paths":x["allowed_paths"],"actions":handoff["actions"],"ekb":handoff["ekb"],
                    "request":reenter,"required_input":"ci_run_id (new run for actual authorized correction)",
                    "route":"lf-profile-resume-governed","timeout_action":"RECONSULT_SAME_OCCURRENCE_OR_EXISTING_SWEEP",
                    "terminal_response_allowed":False,"effect_authority":False},
                "effect_authority":False}


def harness_ci_dispatch_ticks(payload, headers, *, send=None, now=None, sleep=None, refresh=None, persist=None,
                              admitted_recovery=None):
    """Existing dispatch invocation consumes all bounded WAIT ticks.
    No new workflow, no manual Issue, no change to effect authority.
    The SQL receipt owns the deadline and the next tick; the runner never
    extends it or substitutes a local clock for a canonical decision.
    """
    send = send or (lambda p,h: call_json(EDGE_URL,p,h))
    now = now or (lambda: dt.datetime.now(dt.timezone.utc))
    sleep = sleep or time.sleep
    refresh = refresh or (lambda: {"authorization": f"Bearer {oidc()}"})
    persist = persist or (lambda _r: None)
    request = dict(payload)
    deadline = None
    bound_run = str(request["ci_run_id"]) if request.get("ci_run_id") is not None else None
    receipt_refs = []
    previous_tick = None
    repair_readbacks = []
    repaired_subject = None
    last_order = None
    transport_retry_used = False
    recovery_reconsult_used = False

    def checkpoint(reason, action, status=409, detail=None):
        value = {"outcome":"BLOCKED","code":reason,"action":action,
                 "effect_authority":False,"terminal_response_allowed":False,
                 "next_action":"RECOVER_AUTHORIZED_CONTINUATION",
                 "execution_id":request.get("execution_id"),
                 "event_id":request.get("event_id"),"repair_order":last_order,
                 "ci_tick_receipts":list(receipt_refs),"d07_readbacks":list(repair_readbacks),
                 "deadline":deadline.isoformat() if deadline is not None else None}
        if deadline is not None and now() >= deadline:
            # A transport failure is a recovery checkpoint, never a decision.
            value.update(canonical_block_attested=False)
        if detail is not None:
            value["detail"] = detail
        persist({"phase":"HARNESS_CI_RECOVERY_CHECKPOINT","execution_id":request.get("execution_id"),
                 "reply":value,"effect_authority":False})
        return status,value

    while True:
        try:
            code, reply = send(request, headers)
        except (TimeoutError, urllib.error.URLError) as exc:
            # Only a previously recorded occurrence permits a bounded
            # idempotent reconsult. A first-send timeout cannot invent an event.
            if (not transport_retry_used and request.get("event_id") and
                    deadline is not None and now() <= deadline):
                transport_retry_used = True
                persist({"phase":"HARNESS_CI_TRANSPORT_RECONSULT","execution_id":request.get("execution_id"),
                         "event_id":request["event_id"],"deadline":deadline.isoformat(),
                         "ci_tick_receipts":list(receipt_refs),"d07_readbacks":list(repair_readbacks),
                         "effect_authority":False})
                try:
                    headers=refresh()
                except (RuntimeError, OSError, ValueError) as auth:
                    return checkpoint("CI_TRANSITION_TRANSPORT_UNAVAILABLE",
                        "Recover the authenticated transport and recorded occurrence; preserve the deadline and budget.",
                        502,{"error_type":type(auth).__name__})
                continue
            return checkpoint("CI_TRANSITION_TRANSPORT_UNAVAILABLE",
                "Recover the authenticated transport and recorded occurrence; preserve the deadline and budget.",
                502,{"error_type":type(exc).__name__})
        result = reply.get("result") if isinstance(reply,dict) else None
        ci = result.get("d06_ci") if isinstance(result,dict) else None
        if not isinstance(ci,dict):
            # Legacy requests are unchanged. Losing a previously bound CI
            # receipt cannot be mistaken for a legacy transition.
            if receipt_refs:
                return checkpoint("CI_TICK_RECEIPT_MISSING",
                    "Recover the exact recorded CI transition; do not discard prior repair evidence.")
            return code, reply
        def invalid(reason):
            return checkpoint(reason,"Reconcile the canonical occurrence, receipt and fixed deadline; preserve all prior evidence.")
        if (code!=200 or reply.get("outcome")!="OK" or reply.get("effect_authority") is not False
                or ci.get("effect_authority") is not False or ci.get("terminal_response_allowed") is not False
                or ci.get("legacy_gate_preserved") is not True
                or not re.fullmatch(r"[0-9a-f]{64}",str(result.get("receipt_sha256") or ""))
                or not re.fullmatch(r"[0-9a-f]{64}",str(ci.get("receipt_sha256") or ""))):
            return invalid("CI_TICK_RECEIPT_INVALID")
        current_run = str(ci.get("requested_run_id") or "")
        if not re.fullmatch(r"[1-9][0-9]{0,14}",current_run) or (bound_run is not None and current_run!=bound_run):
            return invalid("CI_TICK_SUBJECT_CHANGED")
        expected_reconsult_subject=(last_order or {}).get("source",{}).get("expected_subject")
        if (repair_readbacks or recovery_reconsult_used) and (
                (repair_readbacks and ci.get("expected_subject")!=repaired_subject)
                or (recovery_reconsult_used and expected_reconsult_subject is not None
                    and ci.get("expected_subject")!=expected_reconsult_subject)
                or result.get("execution_id")!=request["execution_id"]
                or result.get("step_id")!=request["step_id"] or result.get("event")!=request["event"]
                or not isinstance(result.get("occurrence"),dict)
                or result["occurrence"].get("event_id")!=request["event_id"]):
            return invalid("CI_TICK_SUBJECT_CHANGED")
        if (repair_readbacks or recovery_reconsult_used) and result.get("decision") not in ("REPAIR","WAIT","BLOCK"):
            observation = (ci.get("package_evaluation") or {}).get("observation_projection") or {}
            facts = observation.get("facts") or {}
            # A local material PASS is not a GitHub CI PASS. Require a fresh
            # recorder response and its independently verified G05 observation.
            if (ci.get("source_verified") is not True or ci.get("g05_verified") is not True
                    or facts.get("ci_observation_state")!="TERMINAL_PASS"
                    or any(x["transition_receipt_sha256"]==result["receipt_sha256"] or
                           x["ci_receipt_sha256"]==ci["receipt_sha256"] for x in receipt_refs)):
                return invalid("FRESHNESS_INVALIDATION_D07_CI_RETURN_UNVERIFIED")
        bound_run=current_run
        receipt_refs.append({"transition_receipt_sha256":result["receipt_sha256"],
                             "ci_receipt_sha256":ci["receipt_sha256"],"decision":result.get("decision"),
                             "run_id":current_run,"deadline":ci.get("deadline")})
        persist({"phase":"HARNESS_CI_DISPATCH_TICK","execution_id":payload.get("execution_id"),
                 "reply":reply,"ci_tick_receipts":list(receipt_refs),"effect_authority":False})
        if recovery_reconsult_used:
            if result.get("decision")=="WAIT" and now()>=deadline:
                return invalid("CI_WAIT_AFTER_DEADLINE")
            try:
                next_deadline=dt.datetime.fromisoformat(ci["deadline"].replace("Z","+00:00"))
                if next_deadline.tzinfo is None or next_deadline>deadline:
                    return invalid("CI_WAIT_BUDGET_EXTENDED")
            except (KeyError,TypeError,ValueError,AttributeError):
                return invalid("CI_WAIT_DEADLINE_INVALID")
        if result.get("decision")=="REPAIR" and ci.get("decision")!="LEGACY":
            # Trusted runtime dependency only. Never derive a recovery port,
            # budget, or actuator from the Issue body or CI response.
            base=Path(__file__).resolve().parents[1]/"sandbox/lf_contract_gate_test"
            project=runpy.run_path(str(base/"transversal_assets/d07_ci_repair_order.py"))["project_ci_repair_order"]
            def blocked(reason,action,order=None,detail=None):
                value={"outcome":"BLOCKED","code":reason,"action":action,
                    "effect_authority":False,"terminal_response_allowed":False,
                    "next_action":"RECOVER_AUTHORIZED_CONTINUATION","repair_order":order,
                    "ci_tick_receipts":receipt_refs,"d07_readbacks":repair_readbacks,
                    "canonical_block_attested":False,
                    "execution_id":request.get("execution_id"),"event_id":(order or {}).get("event_id") or ((order or {}).get("carrier") or {}).get("event_id"),
                    "deadline":(order or {}).get("deadline")}
                if detail is not None:value["detail"]=detail
                persist({"phase":"HARNESS_D07_REPAIR_HANDOFF","execution_id":request.get("execution_id"),
                         "reply":value,"effect_authority":False})
                return 409,value
            try:
                order=project(request,result)
                last_order=order
            except RuntimeError as exc:
                return blocked("API_DATA_CONTRACT_D07_CI_ORDER_INVALID","Recover the exact normative receipt.",
                               detail={"failures":getattr(exc,"failures",[])})
            # OIDC JSON is evidence, never a Python runtime dependency.
            # Only the already admitted host may supply receiver/init/adapter.
            if "admitted_recovery" in reply:
                return blocked("GOVERNANCE_APPROVAL_D07_ADMITTED_RECOVERY_UNVERIFIED",
                    "Reject serialized recovery authority; recover the trusted runtime port.",order)
            handoff=reply.get("recovery_handoff")
            if isinstance(handoff,dict) and handoff.get("state")=="DISPATCHED":
                carrier=handoff.get("carrier") or {}
                budget=handoff.get("budget") or {}
                if (handoff!=result.get("d07_recovery") or handoff.get("effect_authority") is not False
                    or handoff.get("schema_version")!="LF_D07_OWNER_REPAIR_ORDER_V1"
                    or any(carrier.get(k)!=order[k] for k in ("execution_id","step_id","event_id"))
                    or handoff.get("last_ci_receipt_sha256")!=order["ci_receipt_sha256"]
                    or handoff.get("package_digest")!=order["package_digest"]
                    or type(carrier.get("dispatch_id")) is not int or carrier["dispatch_id"]<1
                    or not isinstance(carrier.get("owner"),str) or not carrier["owner"]
                    or not isinstance(carrier.get("lane"),str) or not carrier["lane"]
                    or type(budget.get("attempts_used")) is not int
                    or type(budget.get("max_attempts")) is not int
                    or type(budget.get("remaining")) is not int
                    or not 1<=budget["attempts_used"]<=budget["max_attempts"]
                    or budget["remaining"]!=budget["max_attempts"]-budget["attempts_used"]
                    or (handoff.get("ekb") or {}).get("status") not in ("MATCHES","NO_MATCH")
                    or handoff.get("actions")!=order["actions"]):
                    return blocked("GOVERNANCE_APPROVAL_D07_ADMITTED_RECOVERY_UNVERIFIED",
                        "Read the exact owner order from the official transition and claim.",order)
                persist({"phase":"HARNESS_D07_OWNER_REPAIR_DISPATCHED","execution_id":request["execution_id"],
                         "order":handoff,"ci_tick_receipts":list(receipt_refs),"effect_authority":False,
                         "terminal_response_allowed":False})
                if isinstance(admitted_recovery,NativeOwnerRepairPort):
                    try:
                        repair_deadline=dt.datetime.fromisoformat(handoff["deadline"].replace("Z","+00:00"))
                        if repair_deadline.tzinfo is None or now()>=repair_deadline:
                            return blocked("TIMEOUT_RETRY_D07_DISPATCH_EXACT_DEADLINE_EXPIRED",
                                "Reconsult the same recorded occurrence or existing canonical expiry sweep.",handoff)
                        # At most one transport reconsult after an uncertain
                        # exact claim; the SQL readback is idempotent and the
                        # canonical repair budget is not charged again.
                        for claim_attempt in range(2):
                            try:
                                rb=admitted_recovery.claim(request,result,handoff,headers)
                            except (TimeoutError, urllib.error.URLError, OSError) as exc:
                                rb={"state":"NOT_CLAIMED","code":"DEPENDENCIES_D07_DISPATCH_EXACT_READBACK_UNAVAILABLE",
                                    "action":"Reconsult the exact recorded order; no alternate claim.",
                                    "error_type":type(exc).__name__}
                            if rb["state"]=="CLAIMED" or rb.get("code") not in (
                                    "IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_BUSY","DEPENDENCIES_D07_DISPATCH_EXACT_READBACK_UNAVAILABLE") or claim_attempt!=0:
                                break
                            if now()+dt.timedelta(seconds=1)>=repair_deadline:
                                break
                            persist({"phase":"HARNESS_D07_EXACT_CLAIM_RECONSULT","execution_id":request["execution_id"],
                                "repair_order":handoff,"readback":rb,"effect_authority":False})
                            sleep(1)
                            headers=refresh()
                    except (RuntimeError, KeyError, TypeError, ValueError, AttributeError, OSError, urllib.error.URLError) as exc:
                        return blocked("DEPENDENCIES_D07_DISPATCH_EXACT_READBACK_UNAVAILABLE",
                            "Reconsult the exact recorded order before its deadline; no alternate claim.",handoff,
                            {"error_type":type(exc).__name__})
                    if rb["state"]!="CLAIMED":
                        return blocked(rb["code"],rb["action"],handoff)
                    repair_readbacks.append(rb)
                    persist({"phase":"HARNESS_D07_OWNER_REPAIR_CLAIMED","execution_id":request["execution_id"],
                        "readback":rb,"ci_tick_receipts":list(receipt_refs),"effect_authority":False,
                        "terminal_response_allowed":False})
                    # The owning native chat performs the material correction.
                    # Durable claim and the existing deadline sweep survive this
                    # transport invocation. The next exact OIDC re-entry runs
                    # the existing verified-successor code, never a local PASS.
                    return code,{**reply,"ci_tick_receipts":receipt_refs,"d07_readbacks":repair_readbacks,
                        "owning_chat_continuation":rb["owner_continuation"],"terminal_response_allowed":False,
                        "next_action":"REPAIR_PUSH_AND_RECONSULT_VERIFIED_SUCCESSOR"}
                return code,{**reply,"ci_tick_receipts":receipt_refs,"terminal_response_allowed":False,
                             "next_action":"CLAIM_EXISTING_OWNER_LANE_REPAIR"}
            if handoff is not None:
                expected={k:order[k] for k in ("execution_id","step_id","event_id","run_id",
                          "transition_receipt_sha256","ci_receipt_sha256","deadline")}
                if (not isinstance(handoff,dict) or any(handoff.get(k)!=v for k,v in expected.items())
                    or handoff.get("state")!="NOT_ADMITTED" or handoff.get("effect_authority") is not False
                    or handoff.get("code")!="DEPENDENCIES_D07_RECOVERY_PORT_UNAVAILABLE"
                    or handoff.get("budget") is not None
                    or handoff.get("plan_state") not in ("UNAVAILABLE","SAME_CURSOR_READ_ONLY","NOT_ELIGIBLE")
                    or handoff.get("ekb_state") not in ("NOT_ATTESTED","CURRENT_STEP_GUIDANCE_ONLY")):
                    return blocked("GOVERNANCE_APPROVAL_D07_ADMITTED_RECOVERY_UNVERIFIED",
                        "Reconcile the server handoff with the exact normative receipt.",order)
            if admitted_recovery is None or isinstance(admitted_recovery,NativeOwnerRepairPort):
                # Reconsult the same occurrence once at the fixed deadline.
                # Older Edge responses retain their original fail-closed behavior.
                if handoff is not None and not recovery_reconsult_used:
                    try:
                        fixed=dt.datetime.fromisoformat(order["deadline"].replace("Z","+00:00"))
                        if fixed.tzinfo is None or (deadline is not None and fixed>deadline):
                            return invalid("CI_WAIT_DEADLINE_INVALID")
                        deadline=fixed
                    except (KeyError,TypeError,ValueError,AttributeError):
                        return invalid("CI_WAIT_DEADLINE_INVALID")
                    if now()<deadline:
                        recovery_reconsult_used=True
                        request["event_id"]=order["event_id"]
                        request["ci_run_id"]=bound_run
                        persist({"phase":"HARNESS_D07_RECOVERY_RECONSULT","execution_id":request["execution_id"],
                                 "event_id":request["event_id"],"deadline":deadline.isoformat(),
                                 "repair_order":order,"ci_tick_receipts":list(receipt_refs),"effect_authority":False})
                        sleep(max(0,(deadline-now()).total_seconds()))
                        try:
                            headers=refresh()
                        except (RuntimeError,OSError,ValueError) as exc:
                            return checkpoint("CI_TRANSITION_TRANSPORT_UNAVAILABLE",
                                "Recover authenticated transport for the same recorded occurrence.",502,
                                {"error_type":type(exc).__name__})
                        continue
                return blocked("DEPENDENCIES_D07_RECOVERY_PORT_UNAVAILABLE",
                    "Recover the existing admitted D07 carrier and its authoritative budget; "
                    "do not infer repair from an OIDC transition receipt.",order)
            if repair_readbacks:
                # A fresh transition is indispensable, but another REPAIR is
                # not proof of a new material delta or authorized successor.
                return blocked("TIMEOUT_RETRY_D07_CI_REVALIDATION_REPAIR_REQUIRED",
                    "Reconcile the persisted recovery receipt and authorized successor; "
                    "never repeat a repair on the old run/attempt pin.",order)
            engine=runpy.run_path(str(base/"adaptive_harness/native_operational_pg17/runner.py"))
            try:
                rb=engine["consume_d06_ci_repair_order"](admitted_recovery,request,result,order)
            except (RuntimeError,KeyError,ValueError) as exc:
                return blocked("GOVERNANCE_APPROVAL_D07_ADMITTED_RECOVERY_UNVERIFIED",
                    "Recover the competent same-carrier port and readback; do not reset the budget.",order,
                    {"code":str(exc)})
            repair_readbacks.append(rb)
            if rb.get("state")!="REVALIDATED":
                exhausted=rb.get("state")=="BUDGET_EXHAUSTED"
                return blocked("TIMEOUT_RETRY_D07_REPAIR_BUDGET_EXHAUSTED" if exhausted else "FRESHNESS_INVALIDATION_D07_REPAIR_NOT_REVALIDATED",
                    "Recover the governed budget disposition; do not retry." if exhausted
                    else "Consume the recorded recovery checkpoint; no terminal success is attested.",order)
            persist({"phase":"HARNESS_D07_REVALIDATED","execution_id":request["execution_id"],
                     "order":order,"readback":rb,"effect_authority":False})
            # Only the official transition can decide the next state. The
            # existing attempt/run binding is preserved, never overwritten.
            repaired_subject=dict(order["source"]["expected_subject"])
            try:
                fixed=dt.datetime.fromisoformat(order["deadline"].replace("Z","+00:00"))
                if fixed.tzinfo is None or (deadline is not None and fixed>deadline):
                    return invalid("CI_WAIT_DEADLINE_INVALID")
                deadline=fixed
            except (KeyError, TypeError, ValueError, AttributeError):
                return invalid("CI_WAIT_DEADLINE_INVALID")
            request["event_id"]=order["event_id"]
            request["ci_run_id"]=bound_run
            headers=refresh()
            continue
        if result.get("decision")!="WAIT":
            # A later governed re-entry after D07 must be backed by the
            # recorder's fresh successor and unchanged occurrence, not a
            # transport-local success assertion.
            recovery=result.get("d07_recovery")
            if isinstance(recovery,dict) and recovery.get("state")=="CI_REVALIDATED":
                occurrence=result.get("occurrence") or {}
                facts=((ci.get("package_evaluation") or {}).get("observation_projection") or {}).get("facts") or {}
                if (not request.get("event_id") or occurrence.get("event_id")!=request["event_id"] or
                    result.get("execution_id")!=request["execution_id"] or result.get("step_id")!=request["step_id"] or
                    result.get("event")!=request["event"] or ci.get("source_verified") is not True or
                    ci.get("g05_verified") is not True or facts.get("ci_observation_state")!="TERMINAL_PASS" or
                    result.get("decision") not in ("ALLOW","ALLOW_WITH_UNDETERMINED")):
                    return invalid("FRESHNESS_INVALIDATION_D07_CI_RETURN_UNVERIFIED")
                persist({"phase":"HARNESS_D07_OWNER_CI_REVALIDATED","execution_id":request["execution_id"],
                    "reply":reply,"ci_tick_receipts":list(receipt_refs),"effect_authority":False})
            return code, {**reply,"ci_tick_receipts":receipt_refs,
                          **({"d07_readbacks":repair_readbacks} if repair_readbacks else {})}
        wait=ci.get("wait")
        try:
            if not isinstance(wait,dict) or wait.get("retry_allowed") is not True or wait.get("next_action")!="RECONSULT_SAME_SUBJECT" or not wait.get("timeout_action"):
                return invalid("CI_WAIT_WITHOUT_EXIT")
            until=dt.datetime.fromisoformat(wait["until"].replace("Z","+00:00"))
            tick=dt.datetime.fromisoformat(wait["next_tick_at"].replace("Z","+00:00"))
            if until.tzinfo is None or tick.tzinfo is None or tick>until:
                return invalid("CI_WAIT_DEADLINE_INVALID")
            if deadline is not None and until>deadline:
                return invalid("CI_WAIT_BUDGET_EXTENDED")
            deadline=until
            current=now()
            # After the scheduled deadline tick the server must return REPAIR
            # (or a protective/terminal CI outcome), not another WAIT.
            if previous_tick is not None and tick<=previous_tick and current>=tick:
                return invalid("CI_WAIT_AFTER_DEADLINE")
            if current<tick:
                sleep((tick-current).total_seconds())
            previous_tick=tick
        except (KeyError,TypeError,ValueError,AttributeError):
            return invalid("CI_WAIT_DEADLINE_INVALID")
        # Reuse the exact occurrence if the canonical recorder prepared it.
        occurrence=result.get("occurrence")
        if isinstance(occurrence,dict) and isinstance(occurrence.get("event_id"),str):
            request["event_id"]=occurrence["event_id"]
        request["ci_run_id"]=bound_run
        headers=refresh()


def srcr_ready_readback(candidate, manifest, execution_id, source, source_bytes, bridge):
    """G05 evidence readback for a new ready repair design; no effect or ref authority.

    The bridge owns admitted Supabase projections; the exact source-bind owns
    only the checked-out profile file. Other locators stay unresolved. Never
    obtain material or reader grants from the candidate/manifest.
    """
    if (not isinstance(candidate, dict) or candidate.get("status") != "SYSTEMIC_REPAIR_SPEC"
            or candidate.get("profile_pack_id") != "SYSTEMIC_ROOT_CAUSE_REPAIR_LF_V0_6"):
        return
    from scripts.lf_profile_native_context import resolved_evidence, receipt_reader
    from sandbox.lf_contract_gate_test.transversal_assets.validation_report.validation_report import ValidationReport

    report = ValidationReport(("origin", "digest"), name="srcr-readback")
    rows = [(i, row) for i, row in enumerate(manifest["evidence"])
            if isinstance(row, dict) and row.get("state") == "CURRENT"]
    refs = [row["source_locator"] for _, row in rows
            if isinstance(row.get("source_locator"), str) and row["source_locator"]]
    source_bound = source.get("execution_id") == execution_id
    pinned_ref = f"github://{source['target_repo']}@{source['source_revision_required']}/{source['target_path']}"
    def read_blob(owner, ref):
        return source_bytes if source_bound and owner == execution_id and ref == pinned_ref else None

    bridge_bound = isinstance(bridge, dict) and bridge.get("execution_id") == execution_id
    read_step = receipt_reader(bridge.get("late_skill_execution_receipts"),
                               bridge.get("reviewed_execution_evidence")) if bridge_bound else lambda *_: None
    material = resolved_evidence(execution_id, refs, read_artifact=lambda *_: None,
                                 read_step=read_step, read_blob=read_blob)
    report.check("origin", bool(rows), "SRCR_CURRENT_EVIDENCE_REQUIRED", "Acquire current evidence.")
    report.check("digest", True, "SRCR_READBACK_DIGEST_CHECKED")
    for index, row in rows:
        ref = row.get("source_locator")
        item = material.get(ref) if isinstance(ref, str) else None
        report.check("origin", item is not None, "SRCR_REFERENCE_UNRESOLVED",
                     f"evidence[{index}]: obtain admitted readback for the exact locator.")
        if item is not None:
            report.check("digest", row.get("digest") == "sha256:" + item["sha256"],
                         "SRCR_REFERENCE_DIGEST_MISMATCH",
                         f"evidence[{index}]: use the digest of the actual admitted bytes.")
    report.write_report()
    if not report.passed:
        # Only fixed codes and index-only guidance, never source data or locators.
        raise ValueError("SRCR_EVIDENCE_READBACK_REQUIRED:" + json.dumps(report.failures,
                                                                        ensure_ascii=False))


def main(request=None, parent_handoff=None):
    # Internal re-entry is restricted to a verified child terminal receipt
    # below. External requests still enter through the existing strict parser.
    if request is None:
        try:
            request = governed_request()
        except ValueError as exc:
            code = str(exc)
            if (not re.fullmatch(r"[A-Z0-9_]+(?::[A-Z0-9_]+)?", code)
                or not code.startswith(("PROFILE_GOVERNED_ISSUE_BODY_",
                                        "LF_PROFILE_NATIVE_BEGIN_",
                                        "PROFILE_DIRECT_GATE2_CONTRACT_INVALID",
                                        "CREATOR_COMPONENT_READBACK_",
                                        "CREATOR_CONTEXT_READ_",
                                        "PROFILE_NATIVE_BEGIN_",
                                        "SALY_P5_"))):
                raise
            receipt = {"phase": "PROFILE_TRANSPORT_PREFLIGHT", "status": "BLOCKED",
                       "code": code, "execution_id": None, "write_performed": False,
                       "profile_completed": False}
            (Path.cwd() / "profile-native-continuation.json").write_text(
                json.dumps(receipt, sort_keys=True) + "\n", encoding="utf-8")
            print(json.dumps(receipt, sort_keys=True))
            return 1
    private_ref=_PRIVATE_NATIVE_REF.get()
    if isinstance(request,dict) and request.get("kind")=="PRIVATE_NATIVE_REFERENCE":
        return run_private_native_reference(request)
    if isinstance(request, dict) and request.get("kind") in ("SALY_P5_RUN", "SALY_P5_STEP"):
        receipt = {"phase":"PROFILE_TRANSPORT_PREFLIGHT","status":"BLOCKED",
                   "code":"SALY_P5_ISSUE_TRANSPORT_RETIRED","execution_id":None,
                   "write_performed":False,"profile_completed":False}
        (Path.cwd() / "profile-native-continuation.json").write_text(
            json.dumps(receipt, ensure_ascii=False, sort_keys=True) + "\n", encoding="utf-8")
        print(json.dumps(receipt, ensure_ascii=False, sort_keys=True))
        return 1
    token = oidc()
    headers = {"authorization": f"Bearer {token}"}
    if isinstance(request, dict) and request.get("kind") == "NUCLEO_RULE":
        code, reply = call_json(EDGE_URL, {"action":"nucleo_rule_governed_v1","request":request["payload"]}, headers)
        response = reply if isinstance(reply,dict) else {}
        payload = request["payload"]
        rows = payload.get("reglas", [payload])
        results = response.get("results") if "reglas" in payload else [response]
        valid = (code == 200 and response.get("outcome") == "OK"
                 and isinstance(results, list) and len(results) == len(rows))
        for index, (row, result) in enumerate(zip(rows, results if isinstance(results, list) else []), 1):
            receipt = result.get("receipt") if isinstance(result, dict) else None
            if not isinstance(receipt, dict) or not isinstance(receipt.get("identity"), dict):
                valid = False
                continue
            identity = receipt["identity"]
            matches = (isinstance(row, dict) and receipt.get("op") == row.get("op")
                       and receipt.get("regla") == row.get("regla"))
            rejected = (receipt.get("op") == "rechazo_fila" and receipt.get("disposition") == "RECHAZADA"
                        and receipt.get("regla") is None and "reglas" in payload)
            valid &= bool((matches or rejected)
                          and identity.get("negocio") == payload.get("negocio", "plataforma")
                          and identity.get("indice") == index
                          and identity.get("run_id") == os.environ.get("GITHUB_RUN_ID")
                          and identity.get("workflow_sha") == os.environ.get("GITHUB_SHA")
                          and isinstance(receipt.get("receipt_sha256"), str)
                          and re.fullmatch(r"[0-9a-f]{64}", receipt["receipt_sha256"]))
        audit = {"phase":"NUCLEO_RULE","http_status":code,"verified":valid,"reply":response}
        (Path.cwd()/"profile-native-continuation.json").write_text(json.dumps(audit,ensure_ascii=False,sort_keys=True)+"\n",encoding="utf-8")
        print(json.dumps(audit,ensure_ascii=False,sort_keys=True))
        return 0 if valid else 1
    if isinstance(request, dict) and request.get("kind") == "HARNESS_LIFECYCLE":
        payload = {"action": "harness_lifecycle_v1", **request["payload"]}
        if payload.get("op") == "transition_decide":
            def persist_ci_tick(value):
                (Path.cwd() / "profile-native-continuation.json").write_text(
                    json.dumps(value, ensure_ascii=False, sort_keys=True) + "\n", encoding="utf-8")
            code, reply = harness_ci_dispatch_ticks(payload,headers,persist=persist_ci_tick,
                admitted_recovery=NativeOwnerRepairPort())
        else:
            code, reply = call_json(EDGE_URL, payload, headers)
        result = reply if isinstance(reply, dict) else {}
        valid = code == 200 and result.get("outcome") == "OK" and result.get("effect_authority") is False
        if payload.get("op") in ("agent_bind","agent_claim","agent_result"):
            x=result.get("result")
            op=payload["op"]
            outcome=result.get("outcome")
            valid=(code==200 and result.get("op")==op and result.get("effect_authority") is False
                   and isinstance(x,dict) and x.get("effect_authority") is False and x.get("outcome")==outcome)
            valid=valid and ((op=="agent_bind" and outcome=="BOUND" and type(x.get("idempotent")) is bool)
                 or (op=="agent_claim" and outcome=="CLAIMED" and isinstance(x.get("packet"),dict)
                     and x["packet"].get("binding",{}).get("execution_id")==payload["execution_id"]
                     and x["packet"].get("binding",{}).get("owner")==payload["owner"]
                     and x["packet"].get("binding",{}).get("lane")==payload["lane"]
                     and bool(re.fullmatch(r"[0-9a-f]{64}",str(x.get("packet_sha256")))))
                 or (op=="agent_result" and outcome=="CONSUMED" and x.get("execution_id")==payload["execution_id"]
                     and x.get("packet_sha256")==payload["agent_result"].get("packet_sha256")
                     and x.get("material_sha256")==payload["agent_result"].get("material_sha256")
                     and all(bool(re.fullmatch(r"[0-9a-f]{64}",str(x.get(k)))) for k in
                             ("receipt_sha256","recorder_row_sha256","transition_receipt_sha256")))
                 or (outcome=="WAIT" and isinstance(x.get("deadline"),str) and bool(x.get("action"))))
            rejected=(code==409 and outcome=="FAIL" and isinstance(x,dict) and x.get("effect_authority") is False
                      and bool(x.get("code")) and bool(x.get("action")))
            if not valid and not rejected:
                result={"outcome":"FAIL","code":"AUDIT_P5_READBACK_REQUIRED","action":"Recover exact SQL receipt.","effect_authority":False}
        if payload.get("op") == "agent_resolve":
            x = result.get("result")
            valid = (code == 200 and result.get("outcome") == "RESOLVED" and result.get("op") == "agent_resolve"
                     and result.get("effect_authority") is False and isinstance(x,dict)
                     and x.get("schema_version") == "LF_HARNESS_AGENT_RESOLUTION_V1"
                     and x.get("execution_id") == payload["execution_id"] and x.get("lane") == payload["lane"]
                     and x.get("effect_authority") is False and isinstance(x.get("component"),dict)
                     and isinstance(x.get("validation_report"),dict) and x["validation_report"].get("verdict") == "PASS")
            rejected = (code == 409 and result.get("outcome") == "FAIL" and result.get("effect_authority") is False
                        and isinstance(x,dict) and x.get("execution_id") == payload["execution_id"]
                        and x.get("lane") == payload["lane"] and x.get("component") is None
                        and isinstance(x.get("code"),str) and isinstance(x.get("action"),str))
            if not valid and not rejected:
                result = {"outcome":"FAIL","code":"DEPENDENCIES_AGENT_COMPONENT_UNAVAILABLE",
                          "action":"Recover the exact resolver readback; do not dispatch.","effect_authority":False}
        if payload.get("op") == "artifact_ref":
            # Defense in depth: a stale or malformed Edge reply must not be
            # published in the public workflow artifact or log.
            x = result.get("result")
            ref = payload["artifact_ref"]
            valid = (valid and result.get("op") == "artifact_ref" and isinstance(x, dict)
                     and x.get("key") == ref["key"] and x.get("sha256") == ref["sha256"]
                     and (x.get("state") == "ABSENT" or (x.get("state") == "PRESENT"
                          and type(x.get("seq")) is int and x["seq"] > 0)))
            result = ({"outcome":"OK","op":"artifact_ref","effect_authority":False,
                       "result":{"state":x["state"],**ref,**({"seq":x["seq"]} if x["state"]=="PRESENT" else {})}}
                      if valid else {"outcome":"BLOCKED","code":"ARTIFACT_REFERENCE_UNAVAILABLE","effect_authority":False})
        receipt = {"phase": "HARNESS_LIFECYCLE", "op": payload.get("op"), "http_status": code, "verified": valid,
                   "execution_id": payload.get("execution_id"),
                   "workflow_run_id": os.environ.get("GITHUB_RUN_ID"), "workflow_sha": os.environ.get("GITHUB_SHA"),
                   "reply": result}
        (Path.cwd() / "profile-native-continuation.json").write_text(
            json.dumps(receipt, ensure_ascii=False, sort_keys=True) + "\n", encoding="utf-8")
        print(json.dumps(receipt, ensure_ascii=False, sort_keys=True))
        return 0 if valid else 1
    if isinstance(request, dict) and request.get("kind") == "CREATOR_COMPONENT_READBACK":
        payload = {"action": "profile_native_creator_step_batch_v1",
                   "execution_id": request["execution_id"], "component_readback": request["component_readback"]}
        started = time.perf_counter()
        code, reply = call_json(EDGE_URL, payload, headers)
        elapsed_ms = round((time.perf_counter() - started) * 1000, 2)
        result = reply if isinstance(reply, dict) else {}
        transport = result.get("transport")
        modular = "modular_context" in payload["component_readback"]
        valid = (code == 200 and result.get("outcome") == "COMPONENT_READBACK_READY"
                 and result.get("execution_id") == request["execution_id"]
                 and result.get("write_executed") is False
                 and isinstance(result.get("component_readback"), dict)
                 and (not modular or isinstance(result.get("modular_context"), dict))
                 and isinstance(transport, dict) and transport.get("database_queries") == (2 if modular else 3)
                 and transport.get("projection_rpcs") == 1 and transport.get("additional_model_calls") == 0)
        receipt = {"phase": "CREATOR_COMPONENT_READBACK", "http_status": code,
                   "execution_id": request["execution_id"], "verified": valid,
                   "workflow_run_id": os.environ.get("GITHUB_RUN_ID"), "workflow_sha": os.environ.get("GITHUB_SHA"),
                   "request_bytes": len(json.dumps(payload).encode("utf-8")), "transport_ms": elapsed_ms,
                   "reply": result}
        readback = payload["component_readback"]
        if valid and "interface" in readback.get("modular_context", {}):
            receipt["interface_selection"] = resolve_readback_interface(readback, result)
        (Path.cwd() / "profile-native-continuation.json").write_text(
            json.dumps(receipt, ensure_ascii=False, sort_keys=True) + "\n", encoding="utf-8")
        print(json.dumps({k: v for k, v in receipt.items() if k not in {"reply", "interface_selection"}}))
        return 0 if valid else 1
    if isinstance(request, dict) and request.get("kind") == "CREATOR_CONTEXT_READ":
        # Adaptive Harness context on demand through the same native lane: read-only, logged by LF.
        payload = {"action": "profile_native_creator_step_batch_v1",
                   "execution_id": request["execution_id"], "context_read": request["context_read"]}
        started = time.perf_counter()
        code, reply = call_json(EDGE_URL, payload, headers)
        result = reply if isinstance(reply, dict) else {}
        valid = (code == 200 and result.get("outcome") == "CREATOR_CONTEXT_READ_READY"
                 and result.get("execution_id") == request["execution_id"] and result.get("write_executed") is False
                 and isinstance(result.get("context_read"), dict) and result["context_read"].get("status") == "OK")
        receipt = {"phase": "CREATOR_CONTEXT_READ", "http_status": code, "execution_id": request["execution_id"],
                   "verified": valid, "workflow_run_id": os.environ.get("GITHUB_RUN_ID"),
                   "workflow_sha": os.environ.get("GITHUB_SHA"), "request_bytes": len(json.dumps(payload).encode("utf-8")),
                   "transport_ms": round((time.perf_counter() - started) * 1000, 2), "reply": result}
        (Path.cwd() / "profile-native-continuation.json").write_text(
            json.dumps(receipt, ensure_ascii=False, sort_keys=True) + "\n", encoding="utf-8")
        print(json.dumps({k: v for k, v in receipt.items() if k != "reply"}))
        return 0 if valid else 1
    if isinstance(request, dict) and request.get("kind") == "CREATOR_PHASE4_CHECKPOINT":
        code, reply = call_json(EDGE_URL, {"action": "profile_native_creator_step_batch_v1",
             "execution_id": request["execution_id"], "phase4_checkpoint": request["checkpoint"]}, headers)
        valid = (code == 200 and isinstance(reply, dict)
                 and reply.get("outcome") == "CREATOR_PHASE4_CHECKPOINT_VERIFIED"
                 and reply.get("execution_id") == request["execution_id"]
                 and reply.get("plan_sha256") == request["checkpoint"].get("plan_sha256")
                 and reply.get("candidate_tree") == request["checkpoint"].get("candidate_tree")
                 and reply.get("commit_sha") == request["checkpoint"].get("commit_sha")
                 and reply.get("no_step_recorded") is True and reply.get("semantic_pass") is False
                 and isinstance(reply.get("batches"), list))
        result = {"issue_number": json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text())["issue"]["number"],
                  "http_status": code, "verified": valid, "reply": reply}
        Path("profile-native-phase4-checkpoint.json").write_text(json.dumps(result, ensure_ascii=False), encoding="utf-8")
        print(json.dumps({"phase":"CREATOR_PHASE4_CHECKPOINT","verified":valid,"http_status":code,
                          "execution_id":request["execution_id"],"code":reply.get("code") if isinstance(reply,dict) else None}))
        return 0 if valid else 1
    if isinstance(request, dict) and request.get("kind") == "NATIVE_CHAT_RECEIPT_APPEND":
        # Preserve the caller event intact. Edge derives writer_receipt_ref
        # from the VERIFIED OIDC run; SQL owns the nonce and all SHA linkage.
        # Satisfy the SAME canonical transport preflight as every other
        # native-profile continuation. Never send a made-up digest or role.
        source_revision = os.environ["GITHUB_SHA"]
        exact_source = Path.cwd() / "profiles/systemic_root_cause_repair_lf/SKILL.md"
        if (not re.fullmatch(r"[a-f0-9]{40}", source_revision)
            or not exact_source.is_file()
            or not exact_source.resolve().is_relative_to(Path.cwd().resolve())):
            raise ValueError("LF_NATIVE_CHAT_APPEND_SOURCE_FILE_UNRESOLVED")
        source_digest = "sha256:" + hashlib.sha256(exact_source.read_bytes()).hexdigest()
        code, reply = call_json(EDGE_URL, {
            "action": "profile_native_continue_v1",
            "execution_id": request["execution_id"],
            "source_revision": source_revision,
            "source_digest": source_digest,
            "native_chat_receipt": {
                "kind": request["receipt_kind"],
                "event": request["event"],
            },
        }, headers)
        result = reply.get("result") if isinstance(reply, dict) else {}
        valid = (code == 200 and isinstance(reply, dict)
                 and reply.get("outcome") == "NATIVE_CHAT_RECEIPT_RECORDED"
                 and reply.get("execution_id") == request["execution_id"]
                 and reply.get("kind") == request["receipt_kind"]
                 and isinstance(result, dict)
                 and result.get("status") in ("RECEIPT_APPENDED", "ALREADY_RECORDED")
                 and result.get("execution_id") == request["execution_id"]
                 and result.get("kind") == request["receipt_kind"]
                 and isinstance(result.get("nonce"), str)
                 and re.fullmatch(r"[a-f0-9]{48}", result["nonce"])
                 and isinstance(result.get("frozen_bundle_sha256"), str)
                 and re.fullmatch(r"[a-f0-9]{64}", result["frozen_bundle_sha256"]))
        receipt = {
            "schema_version": "LF_NATIVE_CHAT_GOVERNED_APPEND_READBACK_V1",
            "execution_id": request["execution_id"],
            "kind": request["receipt_kind"],
            "phase": "STEP70_CONTEXT_PROVENANCE",
            "status": "RECORDED_NOT_SEMANTIC_PASS" if valid else "BLOCKED",
            "outcome": reply.get("outcome") if isinstance(reply, dict) else None,
            "blocking_code": None if valid else (
                reply.get("code") if isinstance(reply, dict) else "TRANSPORT_INVALID"
            ),
            "writer_result": result if valid else None,
            "step70_completed": False,
            "profile_completed": False,
        }
        (Path.cwd() / "profile-native-continuation.json").write_text(
            json.dumps(receipt, ensure_ascii=False, sort_keys=True, indent=2) + "\n",
            encoding="utf-8",
        )
        print(json.dumps(receipt, ensure_ascii=False, sort_keys=True))
        return 0 if valid else 1
    if isinstance(request, dict) and request.get("kind") == "SKILL_PLAN":
        # This is an invocation batch, NOT the semantic agent or a new
        # orchestration boundary. The signed Edge checks each parent and skill.
        # Only two known non-effecting skills are supported until the current
        # catalog effect + idempotency are server-attested.
        parent_id = request["execution_id"]
        observed = []
        phase = "PROFILE_SKILL_PLAN"
        for item in request["calls"]:
            code, reply = call_json(EDGE_URL, {
                "action": "profile_native_skill_invoke_v1",
                "execution_id": parent_id,
                "skill_code": item["skill_code"],
                "input": item["input"],
            }, headers)
            result = reply.get("result") if isinstance(reply, dict) else None
            ok = (
                code == 200 and isinstance(reply, dict)
                and reply.get("outcome") == "SKILL_INVOKED"
                and isinstance(result, dict)
                and result.get("status") == "COMPLETED"
                and isinstance(result.get("skill_run_id"), str)
                and result["skill_run_id"].startswith("RUN-")
                and isinstance(result.get("evidence_ref"), str)
                and result["evidence_ref"].startswith("SKILLRUN:")
                and not result.get("child_execution_id")
            )
            observed.append({
                "skill_code": item["skill_code"],
                "input_sha256": hashlib.sha256(json.dumps(
                    item["input"], sort_keys=True, ensure_ascii=False,
                    separators=(",", ":")).encode("utf-8")).hexdigest(),
                "skill_run_id": result.get("skill_run_id") if ok else None,
                "evidence_ref": result.get("evidence_ref") if ok else None,
                "status": "EVIDENCE_RECEIVED" if ok else "BLOCKED",
            })
            if not ok:
                phase = "BLOCKED"
                break
        receipt = {
            "schema_version": "LF_PROFILE_SKILL_PLAN_CONTINUATION_V1",
            "execution_id": parent_id,
            "status": "SKILL_PLAN_EVIDENCE_READY" if phase != "BLOCKED" else "BLOCKED",
            "profile_execution_complete": False,
            "business_write_performed": False,
            "child_operation_completed": False,
            "same_parent_execution": True,
            "next_step": "execute_profile" if phase != "BLOCKED" else "skill_plan_repair",
            "required_input": "REAL_PROFILE_NATIVE_OUTPUT" if phase != "BLOCKED" else "FIX_DENIED_SKILL_CALL",
            "transport": "EXISTING_GITHUB_ISSUE_OIDC_EDGE",
            "calls": observed,
        }
        (Path.cwd() / "profile-native-continuation.json").write_text(
            json.dumps(receipt, ensure_ascii=False, sort_keys=True, indent=2) + "\n",
            encoding="utf-8",
        )
        print(json.dumps({"phase": phase, "execution_id": parent_id,
                          "status": receipt["status"], "calls_attempted": len(observed),
                          "next_step": receipt["next_step"]}, ensure_ascii=False))
        # A successful skill plan is not profile terminality, hence nonzero.
        return 1
    if isinstance(request, dict) and request.get("kind") == "CREATOR_STEP_BATCH":
        return run_creator_continuation(request, headers,
                                        native_dispatch=GitHubIssueDispatchReceiver.from_environment())
    if isinstance(request, dict) and request.get("kind") == "SKILL_STEP_BATCH":
        code, reply = call_json(EDGE_URL, {
            "action": "profile_native_skill_step_batch_v1",
            "execution_id": request["execution_id"],
            "child_execution_id": request["child_execution_id"],
            "steps": request["steps"],
        }, headers)
        success = (code == 200 and isinstance(reply, dict)
                   and reply.get("outcome") == "SKILL_CHILD_STEP_BATCH_RECORDED"
                   and reply.get("child_execution_id") == request["child_execution_id"]
                   and reply.get("execution_id") == request["execution_id"]
                   and reply.get("steps_recorded") == len(request["steps"]))
        print(json.dumps({
            "phase": "PROFILE_SKILL_CHILD_STEP_BATCH",
            "http_status": code,
            "outcome": reply.get("outcome") if isinstance(reply, dict) else None,
            "code": reply.get("code") if isinstance(reply, dict) else None,
            "failed_step": reply.get("failed_step") if isinstance(reply, dict) else None,
            "execution_id": request["execution_id"],
            "child_execution_id": request["child_execution_id"],
            "steps_recorded": reply.get("steps_recorded", 0) if isinstance(reply, dict) else 0,
            "no_file_write": True,
        }, ensure_ascii=False))
        if not record_skill_creation_checkpoint(request, reply, code, success):
            print(json.dumps({"phase": "SKILL_CREATION_CHECKPOINT", "outcome": "BLOCKED",
                              "code": "SKILL_CREATION_CHECKPOINT_INVALID"}))
            return 1
        if isinstance(reply, dict) and reply.get("operation_code") == "CREACION_SKILL_LF":
            if success or reply.get("continuation_disposition") == "RETURN_TO_WORKER_FOR_SELF_REPAIR":
                return run_skill_creation_dispatch(request, reply)
            return 1
        if request.get("continuation_batches"):
            return 1  # Never dispatch a creation plan into an update child.
        if not success:
            return 1
        # The update child recorder reports its terminal state only after
        # canonical report_output recording and step readback. Do not treat
        # an ordinary batch PASS as terminal or replay the child on failure.
        update_receipt = reply.get("operation_code") in (None, "ACTUALIZACION_SKILL_LF")
        terminal_requested = request["steps"][-1]["step_id"] == "report_output"
        terminal_reported = (reply.get("child_completed") is True
                             or reply.get("next_step") == "RETURN_TO_PARENT_PROFILE")
        if update_receipt and (terminal_requested or terminal_reported):
            if (not terminal_requested or reply.get("child_completed") is not True
                    or reply.get("next_step") != "RETURN_TO_PARENT_PROFILE"):
                print(json.dumps({"phase": "SKILL_UPDATE_PARENT_CONTINUATION",
                                  "code": "SKILL_UPDATE_PARENT_TERMINAL_RECEIPT_INVALID"}))
                return 1
            print(json.dumps({"phase": "SKILL_UPDATE_PARENT_CONTINUATION",
                              "execution_id": request["execution_id"],
                              "child_execution_id": request["child_execution_id"],
                              "child_completed": True, "profile_completed": False,
                              "next_action": "RESUME_SAME_PARENT_GOVERNED"}))
            # Reuse the existing source bind, canonical native RAW validator,
            # semantic gate and report sequence with fresh signed OIDC. No
            # additional Issue, new execution, fake RAW or semantic PASS.
            # If real evidence is absent, main persists the current native
            # checkpoint and returns nonterminal, rather than a green closure.
            return main((request["execution_id"], "",
                         request.get("profile_output"), request.get("semantic_judge_review")),
                        parent_handoff={"execution_id": request["execution_id"],
                                        "child_execution_id": request["child_execution_id"],
                                        "child_completed": True,
                                        "next_gate": "RETURN_TO_PARENT_PROFILE"})
        return 0
    if isinstance(request, dict) and request.get("kind") == "SKILL_INVOKE":
        code, invoked = call_json(EDGE_URL, {
            "action": "profile_native_skill_invoke_v1",
            "execution_id": request["execution_id"],
            "skill_code": request["skill_code"],
            "input": request["input"],
            "skill_selection_decision": request.get("skill_selection_decision",request.get("skill_semantic_decision")),
        }, headers)
        result = invoked.get("result") if isinstance(invoked.get("result"), dict) else {}
        ok = code == 200 and invoked.get("outcome") == "SKILL_INVOKED"
        # Bounded evidence only: never echo the skill input.
        print(json.dumps({"phase": "PROFILE_SKILL_INVOKE", "http_status": code, "outcome": invoked.get("outcome"),
                          "code": invoked.get("code"), "detail": invoked.get("detail"),
                          "skill_code": request["skill_code"], "execution_id": request["execution_id"],
                          "result": result if ok else None}, ensure_ascii=False))
        return 0 if ok else 1
    # Source revision is required only for profile BEGIN/RESUME, not for
    # profile-owned skill invocations: OIDC + server-side parent authority
    # already bind the call to an existing execution.
    source_revision = os.environ["GITHUB_SHA"]
    if isinstance(request, dict) and request.get("kind") in ("BEGIN","PHRASE_BEGIN"):
        # Profile invokes its own existing governed operation. Server-side
        # Edge authenticates OIDC and applies service_role at the canonical
        # writer. No credential is serialized to Router/profile context.
        begin_payload = ({"action":"profile_native_begin_from_phrase_v1",
                          "request_text":request["request_text"],
                          "stage1_decision":request["stage1_decision"],
                          "profile_semantic_decision":request["profile_semantic_decision"],
                          "executor_mode":request["executor_mode"]}
                         if request["kind"]=="PHRASE_BEGIN" else
                         {"action":"profile_native_begin_from_context_v1",
                          "context":request["router_context"],
                          "executor_mode":request["executor_mode"]})
        code, started = call_json(EDGE_URL, begin_payload, headers)
        result = started.get("result") if isinstance(started.get("result"), dict) else {}
        execution_id = result.get("execution_id")
        if (code != 200 or started.get("outcome") != "NATIVE_EXECUTION_READY"
            or result.get("status") != "NATIVE_EXECUTION_READY"
            or not isinstance(execution_id, str)
            or not execution_id.startswith("EXEC-PROFILE-GATE2-")):
            print(json.dumps({"phase":"PROFILE_NATIVE_BEGIN",
                "http_status":code,"code":started.get("code"),
                "outcome":started.get("outcome")}))
            return 1
        raw_draft = (json.dumps(request["screen_semantic_decision"],ensure_ascii=False)
                     if request["kind"]=="PHRASE_BEGIN"
                     and request.get("screen_semantic_decision") is not None else "")
        profile_output = None
        semantic_review = None
        print(json.dumps({"phase":"PROFILE_NATIVE_BEGIN",
            "execution_id":execution_id,
            "profile_code":result.get("profile_code"),
            "status":"NATIVE_EXECUTION_READY"},ensure_ascii=False))
    elif isinstance(request, dict) and request.get("kind") == "BASELINE_CONTINUATION":
        execution_id = request["execution_id"]
        raw_draft,profile_output,semantic_review = "",None,None
    elif isinstance(request, dict) and request.get("kind") in ("SKILL_SEMANTIC_CONTINUATION", "SKILL_SELECTION_CONTINUATION"):
        execution_id = request["execution_id"]
        # Source-bind handles skill-only continuations. When both screen and
        # skill are supplied, native-continue binds screen then skill before Step40.
        raw_draft = (json.dumps(request["screen_selection_draft"], ensure_ascii=False)
                     if "screen_selection_draft" in request else "")
        profile_output, semantic_review = None, None
    else:
        execution_id, raw_draft, profile_output, semantic_review = request

    source_request = {"action":"profile_native_source_bind_v1", "execution_id":execution_id}
    if (isinstance(request, dict)
        and request.get("kind") in ("SKILL_SEMANTIC_CONTINUATION", "SKILL_SELECTION_CONTINUATION")
        and "screen_selection_draft" not in request):
        # With a screen draft, the screen is not yet bound: defer skill binding
        # to native_continue, AFTER the semantic screen submit and BEFORE Step40.
        source_request["skill_semantic_decision" if request["kind"]=="SKILL_SEMANTIC_CONTINUATION"
                       else "skill_selection_decision"] = request.get("skill_selection_decision",request.get("skill_semantic_decision"))
    code, source = call_json(EDGE_URL, source_request, headers)
    # Optional skill omission is a finding on the SAME execution, never
    # a reason to stop the Router-admitted profile at step 30.
    # The authoritative plan is returned with the current RUN context and
    # selected_skill_codes (0..2); a judge may submit later by governed Issue.
    if code != 200 or source.get("outcome") != "SOURCE_BINDING_REQUIRED":
        private_native_replay_diagnostic("SOURCE_BIND", code, source)
        print(json.dumps({"phase": "SOURCE_BIND", "status": code, "code": source.get("code")}))
        return 1
    # The owning profile must consume its operation definition from DB, not
    # a user-written step list or a Router-selected skill name.
    plan = source.get("operation_plan")
    if (not isinstance(plan, dict) or plan.get("status") != "READY"
        or plan.get("operation_code") != "EJECUCION_PERFIL_LF"
        or plan.get("profile_code") != source.get("profile_code")
        or not isinstance(plan.get("steps"), list) or len(plan["steps"]) != 11
        or not isinstance(plan.get("skills"), list)):
        print("PROFILE_OPERATION_DB_PLAN_NOT_READY")
        return 1
    (Path.cwd() / "profile-native-operation-plan.json").write_text(
        json.dumps(plan, ensure_ascii=False, sort_keys=True, indent=2) + "\\n",
        encoding="utf-8",
    )
    print(json.dumps({"phase":"OPERATION_DB_PLAN_BOUND",
        "execution_id":execution_id,
        "step_count":len(plan["steps"]),
        "skill_count":len(plan["skills"]),
        "skill_invocation_complete":False},ensure_ascii=False))
    target_path = source.get("target_path")
    if (source.get("execution_id") != execution_id
        or source.get("source_revision_required") != source_revision
        or source.get("target_repo") != os.environ["GITHUB_REPOSITORY"]
        or not isinstance(target_path, str)):
        print("SOURCE_BINDING_MISMATCH")
        return 1

    path = PurePosixPath(target_path)
    if (len(path.parts) != 3 or path.parts[0] != "profiles"
        or path.parts[-1] != "SKILL.md" or ".." in path.parts
        or path.is_absolute()):
        print("SOURCE_PATH_NOT_CANONICAL")
        return 1
    file = (Path.cwd() / str(path)).resolve()
    root = (Path.cwd() / "profiles").resolve()
    if not file.is_file() or not file.is_relative_to(root):
        print("PROFILE_SOURCE_NOT_IN_EXACT_CHECKOUT")
        return 1

    source_bytes = file.read_bytes()
    digest = "sha256:" + hashlib.sha256(source_bytes).hexdigest()
    payload = {
        "action": "profile_native_continue_v1",
        "execution_id": execution_id,
        "source_revision": source_revision,
        "source_digest": digest,
    }
    # SRCR's envelope is transport-only. Ask for the same authorized JIT
    # projections as other profiles, including manifest locator names.
    reference_output = profile_output
    if target_path == "profiles/systemic_root_cause_repair_lf/SKILL.md" and isinstance(profile_output, dict):
        candidate, manifest = profile_output.get("candidate"), profile_output.get("evidence_manifest")
        if isinstance(candidate, dict) and isinstance(manifest, dict):
            rows = candidate.get("evidence_map")
            refs = list(rows) if isinstance(rows, list) else []
            entries = manifest.get("evidence")
            if isinstance(entries, list):
                refs.extend({"source_ref": row.get("source_locator")} for row in entries
                            if isinstance(row, dict) and row.get("state") == "CURRENT")
            reference_output = {"evidence_map": refs}
    # Public native lane only: ask for exact EKB references, never their content.
    # The authorized bridge and pinned JIT policy decide which reads are allowed.
    if private_ref is None and isinstance(profile_output, dict):
        from scripts.lf_profile_native_context import jit_ekb_refs
        requested_ekb = jit_ekb_refs(reference_output)
        if requested_ekb:
            payload["jit_ekb_refs"] = requested_ekb
    # Both lanes and every profile: rule names only, never the RAW nor its text.
    if isinstance(profile_output, dict):
        from scripts.lf_profile_native_context import rule_refs
        requested_rules = rule_refs(reference_output)
        if requested_rules:
            payload["rule_refs"] = requested_rules
    if isinstance(request, dict) and request.get("kind") == "BASELINE_CONTINUATION":
        payload["baseline_envelope"] = request["baseline_envelope"]
    if raw_draft:
        draft = json.loads(raw_draft)
        if not isinstance(draft, dict):
            print("SCREEN_SELECTION_DRAFT_NOT_JSON_OBJECT")
            return 1
        payload["screen_selection_draft"] = draft
        if (isinstance(request, dict)
            and request.get("kind") in ("SKILL_SEMANTIC_CONTINUATION", "SKILL_SELECTION_CONTINUATION")):
            # One continuation carries both decisions; SQL binds them in order.
            decision_field = ("skill_semantic_decision" if request["kind"] == "SKILL_SEMANTIC_CONTINUATION"
                              else "skill_selection_decision")
            payload[decision_field] = request.get("skill_selection_decision",request.get("skill_semantic_decision"))

    code, result = call_json(EDGE_URL, payload, headers)
    if code != 200:
        private_native_replay_diagnostic("PREPARE", code, result)
        # The server returned a full fail-closed IG payload. Keep a bounded,
        # non-sensitive, hash-bound receipt in the existing Actions artifact.
        # Never retry, authorize downstream, or print its raw governance data.
        if record_blocked_ig_receipt(code, result, execution_id, source.get("profile_code")):
            return 1
        print(json.dumps({"phase": "PREPARE", "status": code,
                          "code": "BLOCKED_IG_RESPONSE_UNVERIFIED"
                          if code == 409 and isinstance(result, dict)
                          and result.get("code") == "BLOCK_PROFILE_INPUT_GOVERNANCE"
                          else result.get("code") if isinstance(result, dict) else "UNKNOWN"}))
        return 1

    # Selected skills own Step40. Runtime dispatch stays in the current
    # Issue/OIDC/Edge lane; a failed worker only affects READ_ONLY findings.
    # No runtime ticket, timeout or authority is accepted from the Issue body.
    runtime_deadline = None
    terminal_blocked_replayed = False
    # Two independent, one-use DB tickets MAX per parent+skill. The DB
    # handler records an IG finding after exhaustion, instead of keeping
    # the native workflow running until the short-lived OIDC token expires.
    attempt = 0
    validator_resumes = 0
    while attempt < 2:
        if result.get("phase") not in ("SKILL_RUNTIME_REQUIRED",
                                        "INPUT_GOVERNANCE_RUNTIME_REQUIRED"):
            break
        runtime = result.get("result", {}).get("input_governance_runtime_request", {})
        ticket = runtime.get("request_headers", {}).get("X-LF-Profile-Runtime-Ticket")
        body = runtime.get("request_body")
        expiry = runtime.get("ticket_expires_at")
        if (runtime.get("transport") != "DIRECT_EDGE_INVOCATION"
            or runtime.get("queue_required") is not False
            or runtime.get("polling_required") is not False
            or not isinstance(ticket, str) or not isinstance(body, dict)
            or body.get("action") != "profile_skill_runtime_v1"
            or body.get("execution_id") != execution_id
            or body.get("skill_code") != result.get("result",{}).get("skill_code")
            or not isinstance(expiry, str)):
            print("PROFILE_SELECTED_SKILL_RUNTIME_TICKET_INVALID")
            return 1
        try:
            expires_at = dt.datetime.fromisoformat(expiry.replace("Z","+00:00"))
            if expires_at.tzinfo is None:
                raise ValueError("ticket timezone absent")
        except ValueError:
            print("PROFILE_SELECTED_SKILL_DB_TIMEOUT_INVALID")
            return 1
        # The FIRST ticket expiry is authoritative: repeated issue never extends
        # the same RUN's bounded automatic retry horizon.
        if runtime_deadline is None:
            runtime_deadline = expires_at
        else:
            runtime_deadline = min(runtime_deadline, expires_at)
        now = dt.datetime.now(dt.timezone.utc)
        if now < runtime_deadline:
            ig_code, ig = call_json(
                EDGE_URL, body, {"X-LF-Profile-Runtime-Ticket": ticket})
        else:
            ig_code, ig = 0, {"outcome":"RUNTIME_TICKET_DEADLINE"}
        # The worker may legitimately be CURATING/VALIDATING, or fail during
        # validation. NEVER fabricate a terminal IG READY or production grant.
        governed = ig.get("result", {}).get("result") if isinstance(ig.get("result"), dict) else None
        predecision = governed.get("predecision_crosscheck") if isinstance(governed, dict) else None
        blocked_terminal = (
            not terminal_blocked_replayed
            and ig_code == 409 and ig.get("outcome") == "BLOCKED"
            and ig.get("code") in ("IG_CONTEXT_PACK_BLOCKED",
                                   "SKILL_RUNTIME_BLOCKED_AS_FINDING")
            and (ig.get("skill_code") == body.get("skill_code")
                 if ig.get("code") == "SKILL_RUNTIME_BLOCKED_AS_FINDING"
                 else True)
            and ig.get("terminal_status") == "BLOCKED"
            and ig.get("execution_id") == execution_id
            and type(body.get("pantalla_id")) is int
            and body["pantalla_id"] > 0
            and ig.get("pantalla_id") == body["pantalla_id"]
            and (ig.get("consumer") == "CONTEXT_PACK"
                 if ig.get("code") == "IG_CONTEXT_PACK_BLOCKED"
                 else True)
            and isinstance(governed, dict)
            and governed.get("status") == "BLOCKED"
            and governed.get("consumer") == "CONTEXT_PACK"
            and governed.get("pantalla_id") == body.get("pantalla_id")
            and governed.get("remediation_state") == "INTERNAL_REMEDIATION_REQUIRED"
            and governed.get("owner_interruption_required") is False
            and governed.get("promotion_authorized") is False
            and governed.get("production_authorized") is False
            and governed.get("execution_mode") == "REUSE_COMPLETED_CURRENT_RUN"
            and isinstance(governed.get("output_sha256"), str)
            and bool(re.fullmatch(r"[0-9a-f]{64}", governed["output_sha256"]))
            and isinstance(predecision, dict)
            and predecision.get("status") == "CANONICAL_READBACK_ONLY"
            and predecision.get("run_id") == governed.get("run_id")
            and isinstance(predecision.get("deterministic_finding_count"), int)
            and predecision["deterministic_finding_count"] > 0
        )
        normal_ready = (
            ig_code == 200 and ig.get("outcome") == "TERMINAL"
            and ig.get("terminal_status") == "READY"
            and (ig.get("pantalla_id") == body.get("pantalla_id")
                 if type(body.get("pantalla_id")) is int else True)
        )
        validator_resume = is_direct_validator_continuation(
            ig_code, ig, execution_id=execution_id,
            pantalla_id=body.get("pantalla_id"),
            skill_code=body.get("skill_code"))
        if validator_resume:
            validator_resumes += 1
            if validator_resumes > 3:
                print("PROFILE_SELECTED_SKILL_VALIDATOR_RESUME_LIMIT")
                return 1
        else:
            # Only real terminal/error outcomes consume the two-attempt budget.
            attempt += 1
        if not (normal_ready or blocked_terminal or validator_resume):
            # The full worker error may contain sensitive source; do not log it.
            print(json.dumps({"phase":"SKILL_RUNTIME_RETRY",
                "execution_id":execution_id,"attempt":attempt,
                "http_status":ig_code,
                "outcome":ig.get("outcome"),
                "code":str(ig.get("code") or "")[:120],
                "production_authorized":False}))
        if not (normal_ready or blocked_terminal or validator_resume):
            remaining = (runtime_deadline-dt.datetime.now(dt.timezone.utc)).total_seconds()
            if remaining>0 and ig_code != 0:
                time.sleep(min(2.0,remaining))
        payload.pop("screen_selection_draft",None)
        code, result = call_json(EDGE_URL,payload,headers)
        if code == 401:
            # Refresh only through the existing GitHub OIDC identity. No
            # API key/service-role fallback; one re-auth attempt, fail closed.
            try:
                headers = {"authorization": f"Bearer {oidc()}"}
                code, result = call_json(EDGE_URL,payload,headers)
            except (KeyError, OSError, urllib.error.URLError) as exc:
                print(json.dumps({"phase":"SELECTED_SKILL_OIDC_REFRESH_BLOCKED",
                    "error_type":type(exc).__name__}))
                return 1
        if code != 200:
            print(json.dumps({"phase":"SELECTED_SKILL_PREPARE_RETRY",
                "http_status":code,"code":result.get("code")}))
            return 1
        if result.get("phase") == "HUMAN_DECISION_REQUIRED":
            break
        if blocked_terminal:
            terminal_blocked_replayed = True
            bridge_result = result.get("result") if isinstance(result.get("result"), dict) else {}
            result_ig = bridge_result.get("input_governance") if isinstance(bridge_result.get("input_governance"), dict) else {}
            if (result.get("phase") != "NATIVE_MODEL_INPUT_READY"
                or result.get("execution_id") != execution_id
                or bridge_result.get("execution_write_mode") != "READ_ONLY"
                or result_ig.get("status") != "BLOCKED"
                or not isinstance(bridge_result.get("skill_findings"), list)
                or not any(
                    isinstance(f,dict) and f.get("skill_code") == body.get("skill_code")
                    for f in bridge_result["skill_findings"])
                or result_ig.get("analysis_scope") != "READ_ONLY_WITH_IG_FINDINGS"
                or not isinstance(result_ig.get("governance_result"), dict)
                or result_ig["governance_result"].get("run_id") != governed.get("run_id")
                or result_ig["governance_result"].get("output_sha256") != governed.get("output_sha256")):
                print("PROFILE_SELECTED_SKILL_BLOCKED_TERMINAL_NOT_ATTESTED")
                return 1
            print(json.dumps({"phase":"SKILL_BLOCKED_AS_FINDING",
                "execution_id":execution_id,"skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK"}))
    if result.get("phase") in ("SKILL_RUNTIME_REQUIRED","INPUT_GOVERNANCE_RUNTIME_REQUIRED"):
        print("PROFILE_SELECTED_SKILL_DB_BOUNDED_RETRY_EXHAUSTED")
        return 1

    phase = result.get("phase")
    if phase == "HUMAN_DECISION_REQUIRED":
        wait = result.get("result") or {}
        if (result.get("execution_id") == execution_id and wait.get("execution_id") == execution_id
                and wait.get("decision") == "ESPERAR" and wait.get("until")
                and wait.get("owner_question") and wait.get("step_id") in ("input_validate", "context_admission")
                and wait.get("skill_code") and wait.get("next_action")):
            return record_incomplete_continuation(
                execution_id, source.get("profile_code"), phase, "skill_selection",
                "OWNER_BUSINESS_DECISION", owner_wait=wait)
    if phase == "SKILL_SELECTION_REQUIRED":
        plan = result.get("result", {}).get("operation_plan")
        if (result.get("execution_id") != execution_id or not isinstance(plan, dict)
            or plan.get("profile_code") != source.get("profile_code")
            or plan.get("skill_selection_status") != "SKILL_SELECTION_PENDING_FINDING"):
            raise ValueError("SKILL_SELECTION_CHECKPOINT_INVALID")
        # Replace the earlier source-bind plan with the post-scope candidates.
        (Path.cwd() / "profile-native-operation-plan.json").write_text(
            json.dumps(plan, ensure_ascii=False, sort_keys=True, indent=2) + "\n", encoding="utf-8",
        )
        return record_incomplete_continuation(
            execution_id, source.get("profile_code"), phase,
            "skill_selection", "SKILL_SELECTION_DECISION_OR_EXPLICIT_NONE",
        )
    if phase == "RESEARCH_BASELINE_REQUIRED":
        return record_incomplete_continuation(
            execution_id,source.get("profile_code"),phase,
            "research_baseline_freeze","SOURCE_BOUND_BASELINE_ENVELOPE",
        )
    # Deliberately do not print context packs or runtime tickets in CI logs.
    print(json.dumps({
        "execution_id": execution_id,
        "profile_code": result.get("profile_code"),
        "phase": phase,
        "next_action": result.get("next_action"),
    }, ensure_ascii=False))
    if phase == "SEMANTIC_JUDGE_REQUIRED":
        return complete_native_profile_semantic_and_report(
            execution_id, source, semantic_review, source_revision, digest, headers,
            parent_handoff=parent_handoff, private_ref=private_ref,
        )

    if phase == "REPORT_OUTPUT_REQUIRED":
        submit = {
            "action": "profile_native_continue_v1",
            "execution_id": execution_id,
            "source_revision": source_revision,
            "source_digest": digest,
            "finalize_report": True,
        }
        code, closed = call_json(EDGE_URL, submit, headers)
        if code != 200:
            private_native_replay_diagnostic("REPORT_RECORD", code, closed)
            print(json.dumps({
                "phase":"REPORT_RECORD","status":code,
                "code":closed.get("code"),
                "open_child_operations":(closed.get("result") or {}).get("open_child_operations"),
            }))
            return 1
        print(json.dumps({
            "execution_id": execution_id,
            "profile_code": closed.get("profile_code"),
            "phase": closed.get("phase"),
            "next_gate": closed.get("next_gate"),
        }, ensure_ascii=False))
        return 0 if closed.get("phase") == "PROFILE_EXECUTION_COMPLETED" else 1
    if phase == "NATIVE_MODEL_INPUT_READY":
        if profile_output is None:
            # Project only the pending codes from the bridge, never the native contracts.
            pending = [row["skill_code"] for row in ((result.get("result") or {}).get("late_skill_findings") or [])
                       if row.get("finding_code") == "SKILL_NATIVE_SPEC_REQUIRED"
                       and re.fullmatch(r"[A-Z][A-Z0-9_]{2,63}", row.get("skill_code") or "")]
            if pending:
                return record_incomplete_continuation(
                    execution_id, source.get("profile_code"), phase, "skill_selection",
                    "SKILL_NATIVE_SPEC_REQUIRED", parent_handoff=parent_handoff, required_skills=pending,
                )
        if profile_output is None:
            return record_incomplete_continuation(
                execution_id, source.get("profile_code"), phase,
                "execute_profile", "NATIVE_PROFILE_RAW_OUTPUT", parent_handoff=parent_handoff,
            )
        try:
            profile_output, evidence_manifest = unwrap_profile_native_evidence(target_path, profile_output)
            profile_output = prepare_product_director_raw(target_path, profile_output)
            require_step50_verified_effect_shape(
                target_path, profile_output,
                result.get("result") if isinstance(result.get("result"), dict) else None,
            )
            # The skill receipts come from the governed bridge response for this
            # execution. The Issue and the RAW never supply evidence content.
            bridge = result.get("result") if isinstance(result.get("result"), dict) else {}
            receipts = bridge.get("late_skill_execution_receipts")
            readers = {}
            reviewed = bridge.get("reviewed_execution_evidence")
            if target_path == "profiles/systemic_root_cause_repair_lf/SKILL.md":
                srcr_ready_readback(profile_output, evidence_manifest, execution_id,
                                    source, source_bytes, bridge)
            if evidence_manifest is None and (receipts or reviewed):
                from scripts.lf_profile_native_context import receipt_reader
                readers["source_readers"] = {"read_step": receipt_reader(receipts, reviewed),
                                             "read_artifact": lambda *_: None,
                                             "read_blob": lambda *_: None}
            validation, raw_ref, validator_ref = run_bound_validator(
                target_path, source.get("profile_code"), profile_output, evidence_manifest,
                execution_id, **readers,
            )
        except ValueError as exc:
            private_native_replay_diagnostic("OUTPUT_RECORD", None, {"code":"PROFILE_NATIVE_OUTPUT_PRECHECK_FAILED"})
            print(json.dumps({"phase":"STEP50_EFFECT_PRECHECK_OR_BOUND_VALIDATOR","code":str(exc)}))
            return 1
        submit = {
            "action": "profile_native_continue_v1",
            "execution_id": execution_id,
            "source_revision": source_revision,
            "source_digest": digest,
            "profile_output": profile_output,
            "validation_result": validation,
            "raw_evidence_ref": raw_ref,
            "validator_evidence_ref": validator_ref,
        }
        if private_ref is not None:
            if private_ref["kind"]!="profile_output":
                raise ValueError("PRIVATE_NATIVE_OUTPUT_REFERENCE_REQUIRED")
            submit["private_material_ref"]=private_ref
            submit["raw_evidence_ref"]=private_native_evidence_ref(execution_id,private_ref)
            submit["validator_evidence_ref"]=f"supabase://public.lf_operation_execution_steps/{execution_id}/output_validate"
        code, recorded = call_json(EDGE_URL, submit, headers)
        if code != 200:
            private_native_replay_diagnostic("OUTPUT_RECORD", code, recorded)
            print(json.dumps({
                "phase":"OUTPUT_RECORD","status":code,
                "code":recorded.get("code"),
            }))
            return 1
        print(json.dumps({
            "execution_id": execution_id,
            "profile_code": recorded.get("profile_code"),
            "phase": recorded.get("phase"),
            "next_action": recorded.get("next_action"),
        }, ensure_ascii=False))
        if recorded.get("phase") == "SEMANTIC_JUDGE_REQUIRED":
            # A single already-governed resume payload can carry BOTH authentic
            # native RAW and source-supported V3. Edge records 50/60 first;
            # only then this call records 70/80 on the SAME execution_id.
            return complete_native_profile_semantic_and_report(
                execution_id, source, semantic_review, source_revision, digest, headers,
                parent_handoff=parent_handoff, private_ref=private_ref,
            )
        return 1
    if phase in ("SCREEN_SELECTION_REQUIRED", "INPUT_GOVERNANCE_RUNTIME_REQUIRED"):
        return record_incomplete_continuation(
            execution_id, source.get("profile_code"), phase,
            "screen_selection" if phase == "SCREEN_SELECTION_REQUIRED" else "input_governance",
            "AUTHORIZED_SCREEN_SELECTION" if phase == "SCREEN_SELECTION_REQUIRED"
            else "GOVERNED_INPUT_READINESS_RESULT",
        )
    print("PROFILE_NATIVE_BRIDGE_BLOCKED_OR_MANUAL_DECISION_REQUIRED")
    return 1


if __name__ == "__main__":
    if sys.argv[1:] == ["--private-source-repository"]:
        repository = private_source_repository(governed_request(), os.environ["GITHUB_REPOSITORY"])
        if repository:
            with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as output:
                output.write("repository=" + repository + "\n")
        sys.exit(0)
    sys.exit(main())
