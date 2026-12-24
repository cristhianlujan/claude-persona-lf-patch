"""Continuation of a merged update. No database writes or self-issued authority."""
import hashlib
import json
import re
import subprocess
import sys
import tarfile
import tempfile
from io import BytesIO
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SUITE = "skills/profile_creator/validators/s26_adversarial_suite.py"


def identity(value):
    data = json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False)
    return hashlib.sha256(data.encode()).hexdigest()


def checkpoint(profile, slug, state):
    """A cursor is not evidence. Resolve its inputs again in the owning session."""
    read = state["continuity_readback"]
    return dict(profile=profile, slug=slug, execution=state["execution_id"],
                candidate=state["commit"], merge=state["merge_sha"],
                tree=read["trees"]["merged"], run=str(state["compare_run"]),
                proof=state["compare"].get("proof_sha256"),
                updated_paths=read["changed_paths"],
                next_action="READ_LIVE_FORMALIZATION", status="PENDING_READBACK")


def canary(cursor, root=ROOT):
    """Run the profile's own adversarial suite on the exact merged tree, never on the working copy."""
    folder = "profiles/" + cursor["slug"]
    git = lambda *a: subprocess.run(["git", "-C", str(root), *a], check=True, capture_output=True).stdout
    if git("rev-parse", cursor["merge"] + ":" + folder).decode().strip() != cursor["tree"]:
        raise ValueError("Recover the merged tree before its canary")
    with tempfile.TemporaryDirectory() as tmp:
        with tarfile.open(fileobj=BytesIO(git("archive", cursor["merge"], folder))) as tar:
            tar.extractall(tmp, filter="data")
        done = subprocess.run([sys.executable, "-B", str(root / SUITE), str(Path(tmp) / folder), cursor["merge"]],
                              check=True, capture_output=True, text=True)
    result = json.loads(done.stdout)
    if result.get("status") != "PASS" or not result.get("controls"):
        raise ValueError(["The merged revision did not pass its canary", *result.get("blocking_codes", [])])
    return {**result, "merge_sha": cursor["merge"], "tree_sha": cursor["tree"]}


def readback_sql(cursor, mode):
    """Read the exact completed source update, never the newest unrelated execution."""
    profile, execution = cursor["profile"], cursor["execution"]
    if not all(isinstance(v, str) and re.fullmatch(r"[A-Za-z0-9_-]+", v)
               for v in (profile, execution, mode)):
        raise ValueError("Resolve the exact profile, execution and executor")
    tree = cursor["tree"]
    if not re.fullmatch("[0-9a-f]{40}", tree):
        raise ValueError("Recover the current tree")
    return f"""
    SELECT scope.rev AS renewal_revision,
           (SELECT count(*) FROM public.lf_operation_execution_steps z
             JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=e.operation_code
             AND b.step_id=z.step_id AND b.clean_result_value=z.status AND b.status='ACTIVE_ENFORCEMENT'
             WHERE z.execution_id=e.execution_id AND z.step_id='semantic_judge'
             AND nullif(btrim(z.evidence_ref),'') IS NOT NULL
             AND z.evidence_payload->>'recorded_by_rpc'='lf_record_profile_operation_step_v1'
             AND z.evidence_payload->>'derived_result'=z.status
             AND z.evidence_payload->>'mini_judge_result'=z.status
             AND z.evidence_payload->>'mini_judge_code'=z.evidence_payload->>'derived_by_judge'
             AND (z.evidence_payload->'independent'='false'::jsonb OR
               (z.evidence_payload->>'review_mode'='SAME_CONTEXT_NON_INDEPENDENT'
                AND z.evidence_payload->'independence_claimed'='false'::jsonb))
             AND z.evidence_payload->>'semantic_judge_result' IN ('PASS_SELF_REVIEW_NOT_INDEPENDENT','PASS_REVIEWED_CURRENT_CONTEXT','PASS')
             AND z.evidence_payload->'blocking_codes'='[]'::jsonb
             AND z.evidence_payload->'blocking_findings'='[]'::jsonb) AS reviews,
           EXISTS(SELECT FROM public.lf_decisiones_gov d WHERE d.estado_normalizado='VIGENTE'
             AND d.raw_payload->'renewal_binding'=binding.s AND d.raw_payload->>'decision'='APPROVE') AS authorized,
           EXISTS(SELECT FROM public.lf_qualification_receipts q WHERE q.subject_code=e.target_code
             AND q.revision_sha256=scope.rev AND q.source_execution_id=e.execution_id
             AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL) AS successor,
           EXISTS(SELECT FROM private.lf_evidence_ledger_v1 v WHERE v.subject_ref=e.target_code
             AND v.subject_sha256=scope.rev AND v.receipt_payload->'renewal_binding'=binding.s
             AND v.receipt_kind='PROFILE_FORMALIZATION_AUTHORIZATION' AND v.verification_state='VERIFIED') AS issued,
           e.target_code AS profile, e.execution_id AS execution,
           a.metadata->>'profile_slug' AS slug,
           coalesce(a.metadata#>>'{{integral_renewal,plan,source_binding,merge_sha}}',
                    a.raw_payload#>>'{{source_binding,commit_sha}}') AS qualified_commit,
           coalesce(a.metadata#>>'{{integral_renewal,plan,source_binding,tree_sha}}',
                    a.raw_payload#>>'{{source_binding,tree_sha}}') AS qualified_tree,
           coalesce(a.metadata#>>'{{integral_renewal,plan,qualification_id}}',
                    a.metadata#>>'{{integral_creation,qualification_id}}') AS qualification,
           a.metadata->>'last_update_execution_id' AS current_update,
           a.metadata->>'post_merge_next_gate' AS runtime_gate,
           public.lf_profile_execution_source_eligibility_v1(e.target_code) AS eligibility,
           public.lf_profile_execution_executor_admission_v1(e.target_code,'{mode}') AS executor,
           r.source_ref AS selector, r.descriptor_status AS descriptor,
           r.source_revision AS entry, a.metadata->>'entrypoint_sha' AS asset_entry,
           (SELECT jsonb_object_agg(s.step_id,jsonb_build_object(
               'clean',s.status=j.clean_result_value, 'ref',s.evidence_ref,
               'commit',s.evidence_payload->>'commit_sha',
               'merge',s.evidence_payload->>'merge_sha',
               'proof',s.evidence_payload#>>'{{proof,proof_sha256}}',
               'independent',s.evidence_payload->'independent',
               'technical',s.evidence_payload#>>'{{proof,technical_validation}}'))
            FROM public.lf_operation_execution_steps s
            JOIN public.lf_operation_step_judge_bindings j
              ON j.operation_code=e.operation_code AND j.step_id=s.step_id
             AND j.status='ACTIVE_ENFORCEMENT'
            WHERE s.execution_id=e.execution_id
              AND s.step_id IN ('github_readback','deterministic_validation','semantic_judge',
                'regression_after','post_merge_reconcile','close','report_output')) AS steps
    FROM public.lf_operation_execution e
    JOIN public.lf_activos a ON a.codigo_activo=e.target_code
      AND a.tipo_activo='PERFIL' AND a.archived_at IS NULL
    CROSS JOIN LATERAL (SELECT jsonb_build_object('profile_code',e.target_code,
      'update_execution_id',e.execution_id,'creation_execution_id',a.metadata#>>'{{integral_creation,creation_execution_id}}',
      'merge_sha',(SELECT evidence_payload->>'merge_sha' FROM public.lf_operation_execution_steps
                    WHERE execution_id=e.execution_id AND step_id='post_merge_reconcile'),
      'tree_sha','{tree}','entrypoint_sha',a.metadata->>'entrypoint_sha','manifest_sha',a.metadata->>'manifest_sha',
      'proof_sha256',(SELECT evidence_payload#>>'{{proof,proof_sha256}}' FROM public.lf_operation_execution_steps
                    WHERE execution_id=e.execution_id AND step_id='deterministic_validation')) s) binding
    CROSS JOIN LATERAL (SELECT encode(extensions.digest(convert_to(binding.s::text,'UTF8'),'sha256'),'hex') rev) scope
    LEFT JOIN public.lf_profile_selection_registry_v1 r ON r.profile_code=e.target_code
    WHERE e.operation_code='ACTUALIZACION_PERFIL_LF' AND e.status='COMPLETED'
      AND e.completed_at IS NOT NULL AND e.target_code='{profile}' AND e.execution_id='{execution}'
    """


def inventory(tree, slug):
    if tree.get("truncated") is not False:
        raise ValueError("Retrieve the complete Git tree")
    root = "profiles/" + slug
    files = {}
    roots = []
    for item in tree["tree"]:
        path = item["path"]
        if path == root and item["type"] == "tree":
            roots.append(item["sha"])
        if path.startswith(root + "/") and item["type"] != "tree":
            if item["type"] != "blob" or item["mode"] not in ("100644", "100755"):
                raise ValueError("Resolve unsupported profile entry " + path)
            files[path[len(root)+1:]] = (item["mode"], item["sha"])
    if len(roots) != 1 or not {"SKILL.md", "manifest.json"} <= files.keys():
        raise ValueError("Restore the exact profile inventory")
    return roots[0], files


def resolve(cursor, query, github, mode):
    """Return a live bounded continuation. No local flag can confer eligibility."""
    rows = query(readback_sql(cursor, mode))
    if not isinstance(rows, list) or len(rows) != 1:
        raise ValueError("Recover the completed update and its unique active asset")
    row = rows[0]
    steps = row.get("steps") or {}
    errors = []
    if "current_update" in row and row["current_update"] != cursor["execution"]:
        errors.append("Resolve the latest governed update")
    for k in ("profile", "execution", "slug"):
        if row.get(k) != cursor[k]:
            errors.append("Refresh identity " + k)
    for k in ("github_readback", "deterministic_validation", "semantic_judge",
              "regression_after", "post_merge_reconcile", "close", "report_output"):
        if (steps.get(k) or {}).get("clean") is not True:
            errors.append("Recover clean governed receipt " + k)
    proof = steps.get("deterministic_validation") or {}
    if (proof.get("technical") != "PASS" or proof.get("proof") != cursor["proof"]
            or not re.fullmatch("[0-9a-f]{64}", cursor["proof"] or "")
            or proof.get("ref") != "actions-run:" + cursor["run"]):
        errors.append("Recover exact evolution proof")
    if (steps.get("github_readback", {}).get("commit") != cursor["candidate"]
            or steps.get("post_merge_reconcile", {}).get("merge") != cursor["merge"]):
        errors.append("Rebind the committed candidate and merge")
    if not row.get("qualification") or not row.get("qualified_commit"):
        errors.append("Resolve previous qualification authority")
    if errors:
        raise ValueError(errors)
    def read(ref):
        if not re.fullmatch("[0-9a-f]{40}", ref):
            raise ValueError("Resolve immutable commit")
        return inventory(github("git/trees/" + ref + "?recursive=1"), cursor["slug"])
    prior, before = read(row["qualified_commit"])
    latest = github("branches/main")["commit"]["sha"]
    current, after = read(latest)
    if prior != row["qualified_tree"]:
        errors.append("Restore the qualified inventory")
    for key in ("candidate", "merge"):
        if read(cursor[key])[0] != current:
            errors.append("Reconcile current main with " + key)
    if current != cursor["tree"]:
        errors.append("Refresh the update checkpoint")
    run = github("actions/runs/" + cursor["run"])
    if (run.get("conclusion") != "success"
            or run.get("path") != ".github/workflows/lf-profile-evolution-proof.yml"
            or not run.get("name", "").endswith(" " + cursor["candidate"])):
        errors.append("Recover successful exact candidate proof")
    if errors:
        raise ValueError(errors)
    affected = sorted(k for k in before.keys() | after.keys() if before.get(k) != after.get(k))
    pending = []
    if affected:
        pending.append("QUALIFY_CHANGED_DEPENDENCIES")
        if row.get("reviews") != 1:
            pending.append("RECOVER_BOUND_SEMANTIC_JUDGE_STEP")
    if prior != current or (row.get("eligibility") or {}).get("eligible") is not True:
        pending.append("RENEW_FORMALIZATION_WITH_AUTHORITY")
    if (row.get("descriptor") != "CURRENT" or row.get("entry") != after["SKILL.md"][1]
            or row.get("entry") != row.get("asset_entry")):
        pending.append("RECONCILE_DESCRIPTOR")
    if (row.get("executor") or {}).get("admitted") is not True:
        pending.append("VERIFY_EXECUTOR_ADMISSION")
    if github("branches/main")["commit"]["sha"] != latest:
        raise ValueError("Refresh current source after concurrent merge")
    return dict(status="RENEWAL_REQUIRED" if pending else "VERIFIED",
                key=identity([cursor["profile"], row["qualification"], current, cursor["proof"]]),
                affected=affected, unchanged=len(before.keys() & after.keys() - set(affected)),
                evidence={k: v["ref"] for k, v in steps.items()}, pending=pending,
                renewal_revision=row.get("renewal_revision"),
                phase=("RECOVER_BOUND_SEMANTIC_JUDGE_STEP" if row.get("reviews") != 1 else
                       "WAIT_AUTHORITY" if row.get("authorized") is not True else
                       "QUALIFICATION" if row.get("successor") is not True else
                       "EVIDENCE" if row.get("issued") is not True else "FORMALIZATION"),
                runtime_gate=row.get("runtime_gate"))


def resume(cursor, query, github, mode, adapter=None, *, train=None):
    """Use only the authority-owned continuity adapter, never an update plan's claims."""
    result = resolve(cursor, query, github, mode)
    if not result["pending"]:
        return result
    if adapter is None:
        for phase in ("QUALIFICATION", "EVIDENCE", "FORMALIZATION"):
            if not result["pending"] or result["pending"] == ["VERIFY_EXECUTOR_ADMISSION"]:
                return result
            if result["phase"] != phase:
                continue
            request = train_request(cursor, phase, canary(cursor) if phase == "EVIDENCE" else None)
            if train is None:
                return {**result, "train_request": request}
            train(request)  # owning session waits for terminal Merge Train
            result = resolve(cursor, query, github, mode)
        return result
    # A missing bound judge receipt cannot be replaced by a status supplied by the caller.
    from sandbox.lf_contract_gate_test.profile_update_continuity.continuity import reconcile
    outcome = reconcile(adapter, cursor["execution"], cursor["profile"])
    # A transaction or an adapter result alone is not a terminal readback.
    latest = resolve(cursor, query, github, mode)
    return {**latest, "continuity_result": outcome}


def train_request(cursor, phase="FORMALIZATION", evidence=None):
    """Generate only the fixed Train call. No flags, verdict or credentials accepted."""
    code, update, tree = (cursor[k] for k in ("profile", "execution", "tree"))
    if not (all(isinstance(v, str) and re.fullmatch(r"[A-Za-z0-9_-]+", v)
                for v in (code, update)) and re.fullmatch("[0-9a-f]{40}", tree)):
        raise ValueError("Recover the exact profile, execution and tree")
    if phase not in ("QUALIFICATION", "EVIDENCE", "FORMALIZATION"):
        raise ValueError("Resolve the next governed phase")
    record = ""
    if phase == "EVIDENCE":
        if not evidence:
            raise ValueError("Run the canary of the merged revision first")
        data = json.dumps(evidence, sort_keys=True, ensure_ascii=True, allow_nan=False).replace("'", "''")
        record = f" PERFORM private.lf_profile_renewal_canary_v1('{code}','{update}','{tree}',tr,'{data}'::jsonb);\n"
    name = "lf_profile_" + phase.lower() + "_apply_" + identity([code, update, tree])[:24]
    call = (f"private.lf_profile_renewal_issue_v1('{code}','{update}','{tree}',tr)"
            if phase == "FORMALIZATION" else
            f"private.lf_profile_renewal_emit_v1('{code}','{update}','{tree}',tr,'{phase}')")
    accepted = {"QUALIFICATION": "'QUALIFIED','READY'", "EVIDENCE": "'READY'",
                "FORMALIZATION": "'ISSUED_TRAIN_CLOSE_PENDING','ALREADY_VERIFIED'"}[phase]
    sql = f"""DO $apply$
DECLARE tr text; result jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution
 WHERE target_code ~ '^[0-9]{{14}}_{name}$' AND status='IN_PROGRESS'
 AND private.lf_profile_support_train_v1(execution_id,'{phase}');
{record} result:={call};
 IF coalesce(result->>'status','') NOT IN ({accepted})
 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_PENDING:%',result->'actions'
   USING HINT='Complete only the listed evidence and resume the same update.'; END IF;
END $apply$;
"""
    return {"migration_name": name, "sql": sql}
