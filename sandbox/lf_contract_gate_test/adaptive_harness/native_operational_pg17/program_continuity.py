"""Generic staged-program continuity between isolated native carriers.

A staged program (any plan whose stages declare ``id`` and ``depends_on``) is
executed as a chain of isolated carriers. Each carrier already publishes an
authenticated ``LF_NATIVE_EXIT_CONTINUATION_V1`` delivery at its verified local
exit. This module lets the next carrier consume exactly that delivery:

* the owner event pins the plan by path, commit and content digest and names
  the stage it executes;
* the predecessor delivery must be the authenticated bot comment on the same
  tracking issue, bound to the same program and to the declared receipt digest;
* the predecessor stage must be a dependency of the current stage, or the same
  stage (continuation of an unfinished stage). Advancing to another stage
  requires that the predecessor carrier was declared ``closes_stage`` and its
  local terminal readback was verified; a partial exit only admits a
  continuation of its own stage;
* consumption is recorded once with ``LF_NATIVE_SUCCESSOR_ADMISSION_V1``. GitHub
  comment ids are monotonic, so the earliest admission citing a predecessor
  wins and any other consumer fails closed. Re-running the same consumer is
  idempotent.

Nothing here creates a dispatcher, registry, lease or effect authority. A
successful admission only proves that this carrier is the unique successor of
a verified local exit; it never attests global completion of the program.
"""
import base64
import hashlib
import json
import re
import subprocess

EXIT_PREFIX = "LF_NATIVE_EXIT_CONTINUATION_V1\n"
ADMISSION_PREFIX = "LF_NATIVE_SUCCESSOR_ADMISSION_V1\n"
BOT = "github-actions[bot]"
HEX64 = re.compile(r"[0-9a-f]{64}")
COMMIT = re.compile(r"[0-9a-f]{40}")
STAGE = re.compile(r"[A-Za-z0-9][A-Za-z0-9_.-]{0,63}")
PATH = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_./-]{0,255}")
MAX_PREDECESSORS = 8


def compact(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def require(ok, code):
    if not ok:
        raise RuntimeError(code)


def _program_report(name):
    import runpy
    from pathlib import Path

    common = Path(__file__).resolve().parents[2] / "transversal_assets/validation_report/validation_report.py"
    return runpy.run_path(str(common))["ValidationReport"](name=name)


def program_spec(config):
    """Keep the first error code and report all independent declaration failures."""
    if "program" not in config and "predecessors" not in config:
        return None
    report = _program_report("program-spec")
    spec_code = "PROGRAM_SPEC_INVALID"
    pred_code = "PROGRAM_PREDECESSOR_INVALID"
    p = config.get("program")
    if "program" not in config:
        report.check("program", False, "PROGRAM_PREDECESSOR_WITHOUT_PROGRAM",
                     {"action": "Declare the program or remove predecessors."})
    elif not isinstance(p, dict):
        report.check("program", False, spec_code, {"action": "Supply a program object."})
    else:
        report.check("keys", set(p) - {"closes_stage"} == {"plan_path", "plan_ref", "plan_sha256", "stage_id"},
                     spec_code, {"action": "Use only the four required fields and optional closes_stage."})
        report.check("closes_stage", isinstance(p.get("closes_stage", False), bool),
                     spec_code, {"action": "Use a boolean for closes_stage."})
        path = p.get("plan_path")
        report.check("plan_path", isinstance(path, str) and PATH.fullmatch(path)
                     and ".." not in path.split("/") and not path.startswith("/"),
                     spec_code, {"action": "Use a relative plan path without parent traversal."})
        for field, pattern, action in (
            ("plan_ref", COMMIT, "Pin the commit with 40 lowercase hex digits."),
            ("plan_sha256", HEX64, "Supply the 64 lowercase hex digits of the plan digest."),
            ("stage_id", STAGE, "Use a stage identifier matching " + STAGE.pattern),
        ):
            value = p.get(field)
            report.check(field, isinstance(value, str) and pattern.fullmatch(value),
                         spec_code, {"action": action})
    preds = config.get("predecessors", [])
    if report.check("predecessors", isinstance(preds, list) and len(preds) <= MAX_PREDECESSORS,
                    pred_code, {"action": f"Supply a list of at most {MAX_PREDECESSORS} predecessors."}):
        seen = set()
        for index, item in enumerate(preds):
            domain = f"predecessors.{index}"
            if not report.check(domain, isinstance(item, dict), pred_code,
                                {"action": "Supply a predecessor object."}):
                continue
            report.check(domain + ".keys", set(item) == {"exit_comment_id", "receipt_sha256"},
                         pred_code, {"action": "Supply only exit_comment_id and receipt_sha256."})
            cid = item.get("exit_comment_id")
            if report.check(domain + ".exit_comment_id", type(cid) is int and cid > 0, pred_code,
                            {"action": "Supply a positive integer comment ID."}):
                report.check(domain + ".unique", cid not in seen, pred_code,
                             {"action": "Remove the duplicate exit comment."})
                seen.add(cid)
            digest = item.get("receipt_sha256")
            report.check(domain + ".receipt_sha256", isinstance(digest, str) and HEX64.fullmatch(digest),
                         pred_code, {"action": "Supply the 64 lowercase hex digits of the receipt digest."})
    report.raise_if_failed()
    return {**p, "closes_stage": p.get("closes_stage", False),
            "predecessors": sorted(preds, key=lambda x: x["exit_comment_id"])}


def load_plan(receiver, spec):
    """Read the pinned plan bytes from the repository at the exact commit."""
    raw = receiver.gh(f"repos/{receiver.repo}/contents/{spec['plan_path']}?ref={spec['plan_ref']}")
    require(isinstance(raw, dict) and raw.get("type") == "file" and raw.get("encoding") == "base64",
            "PROGRAM_PLAN_UNREADABLE")
    data = base64.b64decode(raw.get("content") or "")
    require(hashlib.sha256(data).hexdigest() == spec["plan_sha256"], "PROGRAM_PLAN_DIGEST_MISMATCH")
    report = _program_report("program-plan")
    invalid = "PROGRAM_PLAN_INVALID"
    try:
        plan = json.loads(data.decode("utf-8"))
    except ValueError:
        report.check("plan", False, invalid, {"action": "Supply UTF-8 JSON for the pinned plan."})
        report.raise_if_failed()
    stages = plan.get("stages") if isinstance(plan, dict) else None
    if not report.check("stages", isinstance(stages, list) and stages, invalid,
                        {"action": "Supply a nonempty list of stages."}):
        report.raise_if_failed()
    index = {}
    for i, stage in enumerate(stages):
        domain = f"stages.{i}"
        if not report.check(domain, isinstance(stage, dict), invalid,
                            {"action": "Supply a stage object."}):
            continue
        key = stage.get("id")
        if report.check(domain + ".id", isinstance(key, str) and key not in index, invalid,
                        {"action": "Supply a unique string ID for the stage."}):
            index[key] = stage
    # Resolve forward references only after all declared IDs are known.
    for i, stage in enumerate(stages):
        if not isinstance(stage, dict):
            continue
        deps = stage.get("depends_on")
        domain = f"stages.{i}.depends_on"
        if report.check(domain, isinstance(deps, list), invalid,
                        {"action": "Supply a list of dependencies, empty for an initial stage."}):
            for j, dep in enumerate(deps):
                report.check(f"{domain}.{j}", isinstance(dep, str) and dep in index, invalid,
                             {"action": "Reference a declared stage by its string ID."})
    report.check("stage_id", spec["stage_id"] in index, "PROGRAM_STAGE_UNKNOWN",
                 {"action": "Select a stage declared in the pinned plan."})
    report.raise_if_failed()
    return index


def program_identity(receiver, spec):
    """Transversal identity: same plan content on the same repository and tracker."""
    material = {"repository": receiver.repo, "tracking_issue": receiver.issue,
                "plan_path": spec["plan_path"], "plan_sha256": spec["plan_sha256"]}
    return {**material, "program_sha256": hashlib.sha256(compact(material).encode()).hexdigest()}


def read_exit(receiver, item):
    c = receiver.gh(f"repos/{receiver.repo}/issues/comments/{item['exit_comment_id']}")
    body = c.get("body") if isinstance(c, dict) else None
    require(c.get("id") == item["exit_comment_id"]
            and str(c.get("issue_url", "")).endswith(f"/repos/{receiver.repo}/issues/{receiver.issue}")
            and c.get("user", {}).get("login") == BOT
            and isinstance(body, str) and body.startswith(EXIT_PREFIX),
            "PROGRAM_PREDECESSOR_NOT_AUTHENTICATED")
    try:
        material = json.loads(body[len(EXIT_PREFIX):])
    except ValueError:
        raise RuntimeError("PROGRAM_PREDECESSOR_NOT_AUTHENTICATED")
    require(isinstance(material, dict) and material.get("action") == "CONTINUE_CANONICAL_NEXT_CONTRACT"
            and material.get("effect_authority") is False
            and material.get("global_completion_attested") is False,
            "PROGRAM_PREDECESSOR_NOT_AUTHENTICATED")
    require(material.get("receipt_sha256") == item["receipt_sha256"], "PROGRAM_PREDECESSOR_RECEIPT_MISMATCH")
    return material


def verify_predecessors(receiver, spec, stages, identity):
    """Every dependency of the stage must be satisfied by a verified exit.

    A predecessor of the same stage is a continuation of unfinished work; its
    exit only carries this program identity if it was itself admitted under
    these rules, so its own dependencies were already verified.
    """
    stage = stages[spec["stage_id"]]
    verified = []
    for item in spec["predecessors"]:
        material = read_exit(receiver, item)
        prog = material.get("program")
        require(isinstance(prog, dict) and prog.get("program_sha256") == identity["program_sha256"],
                "PROGRAM_PREDECESSOR_FOREIGN_PROGRAM")
        prev = prog.get("stage_id")
        require(prev == spec["stage_id"] or prev in stage["depends_on"], "PROGRAM_STAGE_NOT_ELIGIBLE")
        # A different stage only advances from a verified stage closure.
        require(prev == spec["stage_id"] or prog.get("stage_closed") is True, "PROGRAM_PREDECESSOR_STAGE_NOT_CLOSED")
        verified.append({"exit_comment_id": item["exit_comment_id"], "receipt_sha256": item["receipt_sha256"],
                         "stage_id": prev, "local_mandate": material.get("local_mandate")})
    # Two exits from the same producing stage/PR are not two predecessors.
    keys=[stage_key(identity["program_sha256"],v) for v in verified]
    report = _program_report("program-predecessors")
    report.check("producers", len(keys)==len(set(keys)), "PROGRAM_PREDECESSOR_DUPLICATE_PRODUCER",
                 {"action": "Keep one exit per producing stage and pull request."})
    covered = {v["stage_id"] for v in verified}
    continuation = spec["stage_id"] in covered
    report.check("dependencies", continuation or set(stage["depends_on"]) <= covered,
                 "PROGRAM_PREDECESSOR_REQUIRED",
                 {"action": "Supply verified exits for every missing dependency or a same-stage continuation."})
    report.raise_if_failed()
    return verified


def _admissions(receiver):
    out = []
    for c in receiver.comments():
        body = c.get("body")
        if (c.get("user", {}).get("login") != BOT or not isinstance(body, str)
                or not body.startswith(ADMISSION_PREFIX) or type(c.get("id")) is not int):
            continue
        try:
            material = json.loads(body[len(ADMISSION_PREFIX):])
        except ValueError:
            continue
        if isinstance(material, dict):
            out.append((c, material))
    return sorted(out, key=lambda x: x[0]["id"])


def _keys(material):
    """Ownership keys of an admission: each exact exit, plus one key per
    (program, predecessor stage, producing PR). The stage key makes reruns of
    one producer (several exits) a single consumable unit, so a chain cannot fork."""
    ids = material.get("predecessor_exit_comment_ids")
    if not isinstance(ids, list):
        return []
    stage_keys = material.get("predecessor_stage_keys") or []
    keys = [f"exit:{i}" for i in ids] + [k for k in stage_keys if isinstance(k, str)] if ids else []
    # Opt-in exclusive stage reservation: unlike a predecessor key, this
    # belongs to the whole program stage, including the origin. Reuse the
    # same authenticated admission stream and all-or-nothing winner rule.
    slot = material.get("exclusive_stage_key")
    if slot is not None:
        program, stage = material.get("program_sha256"), material.get("stage_id")
        consumer = material.get("consumer") or {}
        if (isinstance(program, str) and HEX64.fullmatch(program)
                and isinstance(stage, str) and STAGE.fullmatch(stage)
                and slot == f"exclusive-stage:{program}:{stage}"
                and isinstance(consumer.get("run_id"), str) and consumer["run_id"].isdigit()):
            keys.append(slot)
        else:
            return []
    return keys


def _owners(admissions):
    """All-or-nothing ownership: in id order, an admission wins only if every
    key it holds is still unowned; a losing admission owns nothing."""
    owners = {}
    for c, material in admissions:
        keys = _keys(material)
        if keys and all(k not in owners for k in keys):
            for k in keys:
                owners[k] = c
    return owners


def _owner(admissions, exit_id):
    return _owners(admissions).get(f"exit:{exit_id}")


def stage_key(program_sha256, verified_item):
    producer = (verified_item.get("local_mandate") or {}).get("pr_number")
    require(type(producer) is int and producer > 0, "PROGRAM_PREDECESSOR_NOT_AUTHENTICATED")
    return f"stage:{program_sha256}:{verified_item['stage_id']}:pr{producer}"


def admission_material(receiver, identity, spec, verified):
    """Shared canonical reservation identity for publisher and read-only consumer."""
    ids = [v["exit_comment_id"] for v in verified]
    material = {"program_sha256": identity["program_sha256"], "stage_id": spec["stage_id"],
                "predecessor_exit_comment_ids": ids,
                "predecessor_receipt_sha256s": [v["receipt_sha256"] for v in verified],
                "predecessor_stage_keys": sorted({stage_key(identity["program_sha256"], v) for v in verified}),
                "consumer": {"repository": receiver.repo, "pr_number": receiver.pr_number,
                             "branch": receiver.branch,
                             # Same PR with a changed owner mandate is a different consumer.
                             "mandate_sha256": spec.get("consumer_mandate_sha256")},
                "state": "SUCCESSOR_ADMITTED_NOT_COMPLETE",
                "global_completion_attested": False, "effect_authority": False}
    run = spec.get("exclusive_stage_run")
    if run is not None:
        require(isinstance(run, str) and run.isdigit() and run == str(receiver.run),
                "PROGRAM_EXCLUSIVE_STAGE_RUN_INVALID")
        material["exclusive_stage_key"] = f"exclusive-stage:{identity['program_sha256']}:{spec['stage_id']}"
        material["consumer"]["run_id"] = run
    return material


def enable_exclusive_stage(receiver, program):
    """Internal opt-in after a specialized contract is verified, never owner input.

    A different run of the same mandate is a competing consumer. A failed
    reservation requires explicit recovery; it cannot mint another evaluation.
    """
    require(isinstance(program, dict) and isinstance(program.get("_spec"), dict)
            and program.get("admission_comment_id") is None
            and str(receiver.run).isdigit(), "PROGRAM_EXCLUSIVE_STAGE_RUN_INVALID")
    return {**program, "_spec": {**program["_spec"], "exclusive_stage_run": str(receiver.run)}}


ORIGIN_RECOVERY_PREFIX = "LF_NATIVE_EXCLUSIVE_STAGE_RECOVERY_V1\n"


def origin_recovery_rows(receiver, origin_id):
    out=[]
    for c in receiver.comments():
        body=c.get("body") or ""
        if c.get("user",{}).get("login")!=BOT or not body.startswith(ORIGIN_RECOVERY_PREFIX):
            continue
        material=json.loads(body[len(ORIGIN_RECOVERY_PREFIX):])
        if material.get("origin_comment_id")==origin_id:
            require(type(c.get("id")) is int,"PROGRAM_EXCLUSIVE_ORIGIN_RECOVERY_UNVERIFIED")
            out.append(c)
    return sorted(out,key=lambda c:c["id"])


def check_origin_recovery_available(receiver, origin_id):
    require(not origin_recovery_rows(receiver,origin_id),"PROGRAM_EXCLUSIVE_ORIGIN_RECOVERY_ALREADY_USED")


def claim_origin_recovery(receiver, program, proof):
    """Append one authenticated continuation of the existing reservation.
    Never release the original ownership key; ordinary admissions remain refused.
    """
    code="PROGRAM_EXCLUSIVE_ORIGIN_RECOVERY_UNVERIFIED"
    require(program["entry_stage"] is True and not program["predecessors"]
            and proof.get("rollback_before_evaluate") is True
            and proof.get("attempts_used")==0 and proof.get("effect_authority") is False,code)
    spec=program["_spec"]
    verified=verify_predecessors(receiver,spec,load_plan(receiver,spec),program["_identity"])
    require(verified==program["predecessors"],code)
    material=admission_material(receiver,program["_identity"],spec,verified)
    slot=material["exclusive_stage_key"]
    owner=_owners(_admissions(receiver)).get(slot)
    require(owner is not None and owner["id"]==proof["origin_comment_id"],code)
    old=json.loads(owner["body"][len(ADMISSION_PREFIX):])
    require(old=={**material,"consumer":{**material["consumer"],"run_id":proof["source_run_id"]}}
            and int(proof["source_run_id"])<int(receiver.run),code)
    for key in ("source_head_sha","archive_digest","terminal_log_sha256"):
        require(isinstance(proof.get(key),str),code)
    require(COMMIT.fullmatch(proof["source_head_sha"]) and
            re.fullmatch(r"sha256:[0-9a-f]{64}",proof["archive_digest"])
            and HEX64.fullmatch(proof["terminal_log_sha256"])
            and type(proof.get("artifact_id")) is int,code)
    body=ORIGIN_RECOVERY_PREFIX+compact({**proof,"reservation":material,
        "state":"ORIGIN_RESERVATION_RECOVERED_NOT_COMPLETE"})
    rows=origin_recovery_rows(receiver,owner["id"])
    if not rows:
        try:
            receiver.gh(f"repos/{receiver.repo}/issues/{receiver.issue}/comments",
                        "--method","POST","-f","body="+body)
        except (RuntimeError,subprocess.TimeoutExpired):
            pass
    rows=origin_recovery_rows(receiver,owner["id"])
    require(bool(rows) and rows[0]["body"]==body
            and sum(c["body"]==body for c in rows)==1,
            "PROGRAM_EXCLUSIVE_ORIGIN_RECOVERY_ALREADY_USED")
    require(_owners(_admissions(receiver)).get(slot,{}).get("id")==owner["id"],code)
    return {**program,"admission_comment_id":owner["id"],"origin_recovery_comment_id":rows[0]["id"]}


def read_predecessor_admission(receiver, identity, spec, verified):
    """Read the existing native publisher's exclusive reservation, never POST.

    A replay of the exact mandate is valid ownership, not a new execution
    receipt. An absent unowned reservation is the only retryable state.
    """
    material = admission_material(receiver, identity, spec, verified)
    body = ADMISSION_PREFIX + compact(material)
    keys = _keys(material)
    require(bool(keys), "PROGRAM_PREDECESSOR_REQUIRED")
    admissions = _admissions(receiver)
    exact = [c for c, _ in admissions if c.get("body") == body]
    require(len(exact) <= 1, "PROGRAM_SUCCESSOR_ADMISSION_AMBIGUOUS")
    owners = _owners(admissions)
    if not exact:
        require(all(k not in owners for k in keys), "PROGRAM_PREDECESSOR_ALREADY_CONSUMED")
        return None
    posted = exact[0]
    require(all(owners.get(k, {}).get("id") == posted["id"] for k in keys),
            "PROGRAM_PREDECESSOR_ALREADY_CONSUMED")
    return {"state": "SUCCESSOR_ADMITTED_NOT_COMPLETE", "comment_id": posted["id"],
            "body_sha256": hashlib.sha256(body.encode()).hexdigest(), "material": material}


def claim_predecessors(receiver, identity, spec, verified):
    """Record single consumption; the earliest admission citing an exit wins."""
    material = admission_material(receiver, identity, spec, verified)
    body = ADMISSION_PREFIX + compact(material)

    keys = _keys(material)

    def winner_check(admissions, mine):
        owners = _owners(admissions)
        for k in keys:
            first = owners.get(k)
            require(first is not None and first.get("id") == mine,
                    "PROGRAM_PREDECESSOR_ALREADY_CONSUMED")

    admissions = _admissions(receiver)
    exact = [c for c, _ in admissions if c.get("body") == body]
    require(len(exact) <= 1, "PROGRAM_SUCCESSOR_ADMISSION_AMBIGUOUS")
    if exact:
        posted = exact[0]
    else:
        owners = _owners(admissions)
        for k in keys:
            require(k not in owners, "PROGRAM_PREDECESSOR_ALREADY_CONSUMED")
        try:
            posted = receiver.gh(f"repos/{receiver.repo}/issues/{receiver.issue}/comments",
                                 "--method", "POST", "-f", "body=" + body)
        except (RuntimeError, subprocess.TimeoutExpired):
            # Ambiguous write: read back, never repeat blindly.
            posted = None
    admissions = _admissions(receiver)
    exact = [c for c, _ in admissions if c.get("body") == body]
    require(len(exact) == 1 and (posted is None or exact[0].get("id") == posted.get("id")),
            "PROGRAM_SUCCESSOR_ADMISSION_UNVERIFIED")
    winner_check(admissions, exact[0]["id"])
    return {"state": "SUCCESSOR_ADMITTED_NOT_COMPLETE", "comment_id": exact[0]["id"],
            "body_sha256": hashlib.sha256(body.encode()).hexdigest(), "material": material}


def acceptance_coverage(stage, config):
    """A declared stage closure must evaluate every acceptance item of the
    plan stage verbatim among the carrier's step criteria."""
    acceptance = stage.get("acceptance")
    require(isinstance(acceptance, list) and acceptance and all(isinstance(a, str) for a in acceptance),
            "PROGRAM_STAGE_ACCEPTANCE_UNDECLARED")
    criteria = set()
    for key in ("steps", "parent_steps"):
        for step in config.get(key) or []:
            for c in (step.get("criteria") or []) if isinstance(step, dict) else []:
                if isinstance(c, str):
                    criteria.add(c)
    missing = [a for a in acceptance if a not in criteria]
    require(not missing, "PROGRAM_STAGE_ACCEPTANCE_NOT_COVERED")
    return len(acceptance)


def verify_program_stage(receiver, config, mandate=None):
    """Read-only check before local setup. No consumption is recorded here.

    Returns None when the owner event declares no program (legacy carriers).
    """
    spec = program_spec(config)
    if spec is None:
        return None
    stages = load_plan(receiver, spec)
    covered = acceptance_coverage(stages[spec["stage_id"]], config) if spec["closes_stage"] else 0
    identity = program_identity(receiver, spec)
    verified = verify_predecessors(receiver, spec, stages, identity)
    mandate_sha = (mandate or {}).get("mandate_sha256")
    require(mandate_sha is None or (isinstance(mandate_sha, str) and HEX64.fullmatch(mandate_sha)),
            "PROGRAM_SPEC_INVALID")
    spec = {**spec, "consumer_mandate_sha256": mandate_sha}
    return {"acceptance_items_covered": covered, "program_sha256": identity["program_sha256"], "plan_path": spec["plan_path"],
            "plan_ref": spec["plan_ref"], "plan_sha256": spec["plan_sha256"],
            "stage_id": spec["stage_id"], "closes_stage": spec["closes_stage"],
            "predecessors": verified, "admission_comment_id": None, "entry_stage": not verified,
            "_spec": spec, "_identity": identity}


def claim_program_stage(receiver, program):
    """Record consumption only after the local operation is admitted and open.
    A later local failure keeps the reservation with this same consumer, which
    can re-run idempotently; no other carrier can take it over."""
    if program is None or (not program["predecessors"] and
                           "exclusive_stage_run" not in program["_spec"]):
        return program
    # Re-verify at claim time: the exits must be unchanged since setup.
    verified = verify_predecessors(receiver, program["_spec"],
                                   load_plan(receiver, program["_spec"]), program["_identity"])
    require(verified == program["predecessors"], "PROGRAM_PREDECESSOR_CHANGED")
    admission = claim_predecessors(receiver, program["_identity"], program["_spec"], verified)
    return {**program, "admission_comment_id": admission["comment_id"]}


def public_view(program):
    return {k: v for k, v in program.items() if not k.startswith("_")}


def admit_program_stage(receiver, config, mandate=None):
    """Verify and claim in one call (used by tests and non-runner callers)."""
    return claim_program_stage(receiver, verify_program_stage(receiver, config, mandate))


def governed_train_queue_readback(event, expected_head, preflight):
    """Reuse canonical B31 in the authenticated read-only PASE carrier."""
    pr = event.get("pull_request") or {}
    if "<!-- LF_TRAIN_QUEUE_PREFLIGHT -->" not in (pr.get("body") or ""):
        return None
    repo = (event.get("repository") or {}).get("full_name")
    if (not isinstance(repo, str) or not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repo)
            or type(pr.get("number")) is not int or pr["number"] <= 0
            or not isinstance(expected_head, str) or not re.fullmatch(r"[0-9a-f]{40}", expected_head)
            or pr.get("head", {}).get("sha") != expected_head
            or pr.get("head", {}).get("repo", {}).get("full_name") != repo
            or pr.get("base", {}).get("repo", {}).get("full_name") != repo
            or pr.get("author_association") != "OWNER"):
        return {"decision": "BLOCK_TARGET_NOT_CURRENT", "merge_allowed": False, "runs": []}
    try:
        report = preflight(repo, pr["number"], expected_head)
    except (OSError, ValueError, KeyError, TypeError, IndexError, subprocess.SubprocessError) as exc:
        report = {"decision":"BLOCK_READBACK_UNAVAILABLE","merge_allowed":False,"reason":type(exc).__name__,"runs":[]}
    return {**report, "repository": repo, "pr": pr["number"], "head_sha": expected_head,
            "effect_authority": False}


def pase_evaluate_admission_readback():
    """Ordinary PASE consumes the native carrier's reservation in read-only mode.

    The owner event independently selects the existing native receiver job.
    That job remains the only publisher, and retains PG17 admission, D07
    inheritance and native EVALUATE dispatch. This check attests ownership,
    never current-run execution completion or permission to merge.
    """
    import os
    import runpy
    import time
    from pathlib import Path

    event = json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text(encoding="utf-8"))
    body = event["pull_request"]["body"] or ""
    matches = re.findall(r"(?ms)^<!-- LF_NATIVE_OPERATION_CONFIG\n(.*?)\n-->\s*$", body)
    require(len(matches) == 1 and "<!-- LF_PASE_RECOVERY -->" not in body
            and "<!-- LF_NATIVE_DISPATCH_SANDBOX_PROBE -->" not in body,
            "NATIVE_OPERATION_CONFIG_REQUIRED")
    config = json.loads(matches[0])
    if "<!-- LF_TRAIN_QUEUE_PREFLIGHT -->" in body:
        canonical = runpy.run_path(str(Path.cwd() / "sandbox/lf_contract_gate_test/train_receipt_verifier/queue_preflight.py"))
        report = governed_train_queue_readback(event, os.environ.get("HEAD_SHA"), canonical["preflight"])
        print("LF_TRAIN_QUEUE_B31_READBACK=" + compact(report), flush=True)
    spec = program_spec(config)
    if spec is None or not spec["predecessors"]:
        print("SKIP_PASE_EVALUATE_NO_PROGRAM_SUCCESSOR", flush=True)
        return
    steps = config.get("steps")
    parents = config.get("parent_steps", [])
    require(isinstance(steps, list) and bool(steps) and isinstance(parents, list)
            and all(isinstance(s, dict) for s in steps + parents),
            "NATIVE_OPERATION_CONFIG_INVALID")
    if not any(s.get("kind", "EVALUATE") == "EVALUATE" for s in steps + parents):
        print("SKIP_PASE_NO_EVALUATE_SUCCESSOR", flush=True)
        return
    root = Path.cwd()
    receiver_class = runpy.run_path(str(root / "scripts/lf_profile_native_resume.py"),
                                    run_name="pase_evaluate_receiver")["GitHubIssueDispatchReceiver"]

    class ReadOnlyReceiver(receiver_class):
        def gh(self, path, *args):
            require(all(a in ("--paginate", "--slurp") for a in args),
                    "PASE_EVALUATE_READ_ONLY_REQUIRED")
            return super().gh(path, *args)

        def sql(self, *args, **kwargs):
            raise RuntimeError("PASE_EVALUATE_READ_ONLY_REQUIRED")

    receiver = ReadOnlyReceiver.from_environment()
    require(receiver is not None, "NATIVE_SANDBOX_RECEIVER_REQUIRED")
    runner = runpy.run_path(str(Path(__file__).with_name("runner.py")))
    runner["require_current"](receiver, "NATIVE_HEAD_CHANGED")
    mandate = runner["direct_mandate_identity"](receiver, config)
    owner = receiver.gh(f"repos/{receiver.repo}")["owner"]["id"]
    issue = receiver.gh(f"repos/{receiver.repo}/issues/{receiver.issue}")
    require(issue.get("number") == receiver.issue and issue.get("state") == "open"
            and issue.get("pull_request") is None and issue.get("user", {}).get("id") == owner,
            "NATIVE_TRACKING_ISSUE_NOT_AUTHORIZED")
    program = verify_program_stage(receiver, config, mandate)
    deadline = time.monotonic() + 600
    while True:
        runner["require_current"](receiver, "NATIVE_HEAD_CHANGED")
        # Re-read the exact predecessor material; a changed exit is not an
        # eligible reservation even when an earlier comment still exists.
        verified = verify_predecessors(receiver, program["_spec"],
                                       load_plan(receiver, program["_spec"]), program["_identity"])
        require(verified == program["predecessors"], "PROGRAM_PREDECESSOR_CHANGED")
        receipt = read_predecessor_admission(receiver, program["_identity"],
                                             program["_spec"], verified)
        if receipt is not None:
            runner["require_current"](receiver, "NATIVE_HEAD_CHANGED")
            print("LF_PASE_EVALUATE_SUCCESSOR_ADMISSION_READBACK=" + compact({
                "reservation": receipt, "head_sha": receiver.head,
                "pase_run_id": receiver.run, "current_execution_completed": False,
                "global_completion_attested": False, "effect_authority": False}), flush=True)
            return
        require(time.monotonic() < deadline, "PASE_EVALUATE_SUCCESSOR_ADMISSION_NOT_DELIVERED")
        time.sleep(5)


if __name__ == "__main__":
    pase_evaluate_admission_readback()
