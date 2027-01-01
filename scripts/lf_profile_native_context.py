"""Step 40 -> 50 in the owning native session. No model calls or persistent cache."""
import re
import json

from scripts.lf_profile_evidence_transport import native_context


def execution_context(execution, profile, rows, descriptors, lesson, count_tokens,
                      *, resolve_reuse=None, _proposal=None):
    """Read authoritative rows again; caller supplies live, permission-scoped resolvers.

    rows is the exact admitted snapshot from prepare_step50.
    resolve_reuse(execution, profile, run) resolves both effective scopes from the
    current authority, or None. Never take either resolver from a request payload.
    """
    if not execution or not profile:
        raise ValueError("Resolve the current execution and its authorized source first")
    failures, receipts, seen = [], [], set()
    for index, row in enumerate(rows):
        run = row.get("skill_run_id") if isinstance(row, dict) else None
        if not isinstance(run, str) or not run or run in seen:
            failures.append((index, "restore a unique run ID"))
            continue
        seen.add(run)
        if (row.get("profile_code") != profile or row.get("status") != "COMPLETED"
                or not row.get("skill_code") or not row.get("parent_execution_id")
                or not isinstance(row.get("output"), dict)
                or not re.fullmatch(r"[0-9a-f]{64}", row.get("input_sha256") or "")
                or not re.fullmatch("SKILLRUN:" + re.escape(run) + ":[0-9a-f]{64}",
                                    row.get("evidence_ref") or "")):
            failures.append((index, "resolve complete bound receipt"))
            continue
        if row["parent_execution_id"] != execution:
            binding = resolve_reuse(execution, profile, run) if resolve_reuse else None
            source = binding.get("source") if isinstance(binding, dict) else None
            target = binding.get("target") if isinstance(binding, dict) else None
            required = ("tenant", "purpose", "revision", "authority", "skill_code",
                        "input_sha256", "scope", "policy_revision")
            if (not isinstance(source, dict) or not isinstance(target, dict)
                    or any(not isinstance(source.get(k), str) or not source[k].strip()
                           or source[k] != target.get(k) for k in required)
                    or source["skill_code"] != row["skill_code"]
                    or source["input_sha256"] != row["input_sha256"]
                    or binding.get("origin") != row["parent_execution_id"]
                    or binding.get("destination") != execution
                    or binding.get("evidence_ref") != row["evidence_ref"]):
                failures.append((index, "revalidate scope or request fresh evidence"))
                continue
        receipts.append({k: row[k] for k in ("skill_run_id", "skill_code",
                                            "parent_execution_id", "evidence_ref", "output")})
    if failures:
        raise ValueError(failures)
    original = {"receipts": receipts}
    if _proposal is not None:
        original["input_governance_proposal"] = _proposal
    if not isinstance(descriptors, dict) or any(not descriptors.get(r["skill_code"]) for r in receipts):
        return original
    if not isinstance(lesson, dict) or not all(lesson.get(k) for k in ("codigo", "prevencion", "validacion")):
        return original
    if not callable(count_tokens):
        return original

    def measure(data):
        value = count_tokens(data)
        if type(value) is not int or value <= 0:
            raise ValueError("Token count unavailable")
        return value

    try:
        return native_context(original, descriptors, lesson, measure)
    except (ValueError, LookupError, TypeError, NotImplementedError):
        return original


def prepare_step50(execution, profile, read_authorized, descriptors, lesson, count_tokens,
                   *, resolve_reuse=None):
    """Owning-session entry. A single live snapshot prevents mixed revisions.

    read_authorized is the existing trusted resolver after G05, not model output.
    It returns the exact admitted selection, never a scan of historical runs.
    """
    snapshot = read_authorized(execution, profile)
    if not isinstance(snapshot, dict) or snapshot.get("execution_id") != execution or (
        snapshot.get("profile_code") != profile or snapshot.get("phase") != "NATIVE_MODEL_INPUT_READY"
        or snapshot.get("eligible") is not True or not isinstance(snapshot.get("receipts"), list)
        or not isinstance(snapshot.get("required_runs"), list)
    ):
        raise ValueError("Refresh source eligibility and the current step 40 selection")
    rows = snapshot["receipts"]
    expected = snapshot["required_runs"]
    if any(not isinstance(r, dict) for r in rows) or [
        r.get("skill_run_id") for r in rows
    ] != expected:
        raise ValueError("Resolve missing, reordered or extra receipts before step 50")
    # Only the owning Step40 can propose a review. A checkpoint is a cursor,
    # never a source of decisions, permissions or skill execution receipts.
    proposals = snapshot.get("ig_proposals", [])
    proposal = None
    if proposals != []:
        if not isinstance(proposals, list) or len(proposals) != 1:
            raise ValueError("Resolve the unique Step40 Input Governance proposal")
        item = proposals[0]
        if (not isinstance(item, dict) or item.get("bound") is not True
                or item.get("target_type") not in ("MODULE", "PROCESS", "FLOW", "API")
                or not isinstance(item.get("candidate_set_sha256"), str)
                or not re.fullmatch("[0-9a-f]{64}", item["candidate_set_sha256"])):
            raise ValueError("Reconcile the Step40 Input Governance binding before review")
        proposal = {"policy_code": "LF-IG-OBJECT-REVIEW-V1",
                    "target_type": item["target_type"],
                    "candidate_set_sha256": item["candidate_set_sha256"],
                    "action": "REVIEW_INPUT_GOVERNANCE_APPLICABILITY",
                    "effect_authority": False, "production_authorized": False}
    rendered = execution_context(execution, profile, rows, descriptors, lesson, count_tokens,
                                 resolve_reuse=resolve_reuse, _proposal=proposal)
    if snapshot.get("module_resolution"):
        # Preserve transport D and the frozen Step40 scope. Hints confer no authority.
        from scripts.lf_profile_evidence_transport import expand
        return {**expand(rendered), "module_resolution": snapshot["module_resolution"]}
    return rendered


def current_selection_sql(execution, profile, required_runs):
    """For the authorized owner only, with IDs from the current admitted selection."""
    if (not isinstance(required_runs, list) or len(set(required_runs)) != len(required_runs)
            or not all(isinstance(v, str) and re.fullmatch(r"[A-Za-z0-9_-]+", v)
                       for v in [execution, profile, *required_runs])):
        raise ValueError("Recover the exact native execution, profile and selected run IDs")
    ids = json.dumps(required_runs)
    return f"""
    WITH owner_run AS (
      SELECT execution_id, target_code, manifest->'router_profile_handoff' AS handoff,
             public.lf_profile_execution_source_eligibility_v1(target_code) AS admission
      FROM public.lf_operation_execution
      WHERE operation_code='EJECUCION_PERFIL_LF' AND execution_id='{execution}'
        AND target_code='{profile}' AND status='IN_PROGRESS'
    ), module_catalog AS (
      SELECT 'SALY' AS business, 'saly' AS namespace, n.codigo, n.padre, a.nota
      FROM saly.nucleo_nodos n JOIN saly.nucleo_nodos a ON a.codigo=n.padre
      WHERE n.nivel='MODULO'
      UNION ALL
      SELECT 'LF', 'lf_ops', n.codigo, n.padre, a.nota
      FROM lf_ops.nucleo_nodos n JOIN lf_ops.nucleo_nodos a ON a.codigo=n.padre
      WHERE n.nivel='MODULO'
    ), module_match AS (
      SELECT m.*, count(*) OVER () AS matches
      FROM owner_run e JOIN module_catalog m ON m.business=e.handoff->>'business'
      CROSS JOIN LATERAL (SELECT substring(m.nota from '([[:upper:][:digit:]]+)$') AS parent_token) t
      WHERE e.admission->'eligible'='true'::jsonb
        AND e.handoff#>>'{{scope,target_type}}'='MODULE'
        AND e.handoff#>>'{{scope,resolution_status}}'='UNRESOLVED'
        AND upper(trim(e.handoff#>>'{{scope,target_hint}}')) IN (
          m.codigo,replace(m.codigo,'_',' '),replace(m.codigo,'_',' ')||' '||m.business,
          replace(m.codigo,'_',' ')||' '||upper(parent_token)||' '||m.business)
    )
    SELECT e.execution_id, e.target_code AS profile_code,
           coalesce((
             SELECT jsonb_agg(jsonb_build_object(
               'target_type', f->>'target_type',
               'candidate_set_sha256', f->'candidate_set_sha256',
               'bound', s.evidence_payload->'skill_selection_closed'='true'::jsonb
                 AND f->>'execution_id'=e.execution_id AND f->>'profile_code'=e.target_code
                 AND e.handoff->>'profile_code'=e.target_code
                 AND e.handoff->'profile_execution_allowed'='true'::jsonb
                 AND f->>'target_type'=e.handoff#>>'{{scope,target_type}}'
                 AND f->>'target_type'=s.evidence_payload#>>'{{resolved_scope,target_type}}'
                 AND f->>'skill_code'='SKILL_SELECTION' AND f->>'status'='SKILL_CONTENT_FINDING'
                 AND f->>'remediation_action'='REVIEW_INPUT_GOVERNANCE_APPLICABILITY'
                 AND f->'effect_authority'='false'::jsonb AND f->'production_authorized'='false'::jsonb
                 AND f#>>'{{policy,policy_code}}'='LF-IG-OBJECT-REVIEW-V1'
                 AND f#>'{{policy,required}}'='false'::jsonb
                 AND f#>'{{policy,execution_constraints}}' @>
                   '["PROPOSAL_ONLY","NO_RUNTIME_AUTHORITY","NO_SCREEN_FALLBACK"]'::jsonb))
             FROM public.lf_operation_execution_steps s
             CROSS JOIN LATERAL jsonb_array_elements(
               nullif(s.evidence_payload->'skill_selection_findings','null'::jsonb)) f
             WHERE s.execution_id=e.execution_id AND s.step_id='input_validate'
               AND s.status='STEP_PASS_WITH_EVIDENCE' AND f->>'finding_code'='INPUT_GOVERNANCE_PROPOSED'
           ), '[]'::jsonb) AS ig_proposals,
           CASE WHEN e.handoff#>>'{{scope,target_type}}'='MODULE'
                 AND e.handoff#>>'{{scope,resolution_status}}'='UNRESOLVED'
             THEN coalesce((SELECT jsonb_build_object(
                      'status','RESOLVED','resolved_target_type','MODULE',
                      'business',m.business,'module_code',m.codigo,'parent',m.padre,
                      'effect_authority',false,
                      'related_context_refs',jsonb_build_array(
                        'supabase://'||m.namespace||'.nucleo_nodos/'||m.codigo,
                        'supabase://'||m.namespace||'.nucleo_nodos/'||m.padre),
                      'effective_rules',CASE m.namespace
                        WHEN 'saly' THEN (SELECT count(*) FROM saly.nucleo_reglas_efectivas_v1(m.codigo))
                        WHEN 'lf_ops' THEN (SELECT count(*) FROM lf_ops.nucleo_reglas_efectivas_v1(m.codigo))
                      END) FROM module_match m WHERE matches=1),
                   (SELECT jsonb_build_object(
                      'status',resolution->'status',
                      'resolved_target_type',resolution->'resolved_target_type',
                      'blocking_code',resolution#>'{{router_resolve,blocking_code}}',
                      'related_context_refs',resolution->'related_context_refs')
                   FROM public.lf_router_product_context_v1(
                     e.handoff->>'literal_request', e.handoff->'scope') AS r(resolution)))
           END AS module_resolution,
           e.admission->'eligible' AS eligible, '{ids}'::jsonb AS required_runs,
           coalesce((
             SELECT jsonb_agg(to_jsonb(i) ORDER BY selected.pos)
             FROM jsonb_array_elements_text('{ids}'::jsonb) WITH ORDINALITY selected(id,pos)
             JOIN public.lf_skill_invocation_v1 i ON i.skill_run_id=selected.id
             JOIN public.lf_profile_skill_selection_receipt_v1 s
               USING(skill_run_id, parent_execution_id, profile_code, skill_code)
             WHERE i.parent_execution_id=e.execution_id AND i.profile_code=e.target_code
               AND i.status='COMPLETED' AND e.admission->'eligible'='true'::jsonb
               AND s.selection_sha256=encode(extensions.digest(convert_to(
                     s.selection_evidence::text,'UTF8'),'sha256'),'hex')
               AND i.evidence_ref='SKILLRUN:'||i.skill_run_id||':'||encode(
                   extensions.digest(convert_to(i.output::text,'UTF8'),'sha256'),'hex')
           ), '[]'::jsonb) AS receipts
    FROM owner_run e
    """


def from_checkpoint(checkpoint, selected_runs, query, descriptors, lesson, count_tokens):
    """Invoke in the owning session with the live bridge cursor and authorized SQL reader."""
    if (checkpoint.get("phase") != "NATIVE_MODEL_INPUT_READY"
            or checkpoint.get("next_step") != "execute_profile"
            or checkpoint.get("required_input") != "NATIVE_PROFILE_RAW_OUTPUT"):
        raise ValueError("Resume the original native checkpoint before rendering step 50")
    execution, profile = checkpoint["execution_id"], checkpoint["profile_code"]

    def read(e, p):
        results = query(current_selection_sql(e, p, selected_runs))
        if not isinstance(results, list) or len(results) != 1:
            raise ValueError("Refresh the active execution and admission in LF")
        return {**results[0], "phase": checkpoint["phase"]}

    return prepare_step50(execution, profile, read, descriptors, lesson, count_tokens)


def continuity_sql(profile):
    """Read-only diagnostics. A candidate transition cannot grant execution."""
    if not isinstance(profile, str) or not re.fullmatch(r"[A-Za-z0-9_-]+", profile):
        raise ValueError("Resolve the canonical profile code")
    return f"""
    SELECT a.codigo_activo,
           public.lf_profile_execution_source_eligibility_v1(a.codigo_activo) AS admission,
           a.metadata->>'post_merge_next_gate' AS pending_gate,
           a.raw_payload#>>'{{source_binding,tree_sha}}' AS qualified_tree,
           a.raw_payload#>>'{{source_binding,commit_sha}}' AS qualified_commit,
           r.source_ref AS selector_source,
           r.source_revision AS selector_entry,
           a.metadata->>'entrypoint_sha' AS asset_entry,
           c.status AS contract_status,
           c.allowed->'production_enablement' AS production_enablement,
           (SELECT jsonb_object_agg(k, jsonb_build_object(
                'actual',to_jsonb(a)->k,'expected',v))
            FROM jsonb_each(c.allowed->'from') mismatch(k,v)
            WHERE to_jsonb(a)->k IS DISTINCT FROM v) AS state_drift
    FROM public.lf_activos a
    LEFT JOIN public.lf_profile_selection_registry_v1 r ON r.profile_code=a.codigo_activo
    LEFT JOIN public.lf_operation_contracts c
      ON c.operation_code='TRANSICION_RUNTIME_PERFIL_READ_ONLY_LF'
     AND c.status='CANDIDATO_READ_ONLY'
    WHERE a.codigo_activo='{profile}' AND a.tipo_activo='PERFIL' AND a.archived_at IS NULL
    """


def resolved_evidence(execution, refs, *, read_artifact, read_step, read_blob):
    """Native session only. Inject authorized readers, never data from the RAW.
    Each reader receives (execution, exact URI) and returns bytes or None.
    Missing content remains unresolved for the pack's per-item diagnostics.
    """
    import hashlib
    readers = {"actions": read_artifact, "supabase": read_step, "github": read_blob}
    result = {}
    for ref in dict.fromkeys(refs):
        scheme, _, _ = ref.partition("://")
        reader = readers.get(scheme)
        if reader is None:
            continue
        try:
            content = reader(execution, ref)
            if content:
                result[ref] = {"content": content.decode("utf-8"),
                               "sha256": hashlib.sha256(content).hexdigest()}
        except (LookupError, OSError, ValueError):
            continue
    return result


def jit_ekb_refs(profile_output):
    """Request exact reference names only; authority/content remain on the server."""
    if not isinstance(profile_output, dict) or not isinstance(profile_output.get("evidence_map"), list):
        return []
    refs = (row.get("source_ref") for row in profile_output["evidence_map"] if isinstance(row, dict))
    return list(dict.fromkeys(ref for ref in refs if isinstance(ref, str) and
        re.fullmatch(r"supabase://public\.lf_error_knowledge/[A-Za-z0-9][A-Za-z0-9_.-]{0,255}", ref)))


RULE_REF = r"supabase://(?:lf_ops|saly)\.nucleo_regla_versiones/[A-Za-z0-9][A-Za-z0-9_.-]{0,127}@[0-9]{1,6}"


def rule_refs(profile_output):
    """Exact published rule names cited by any profile. The server reads the content."""
    rows = profile_output.get("evidence_map") if isinstance(profile_output, dict) else None
    refs = (row.get("source_ref") for row in rows if isinstance(row, dict)) if isinstance(rows, list) else ()
    return list(dict.fromkeys(ref for ref in refs if isinstance(ref, str) and re.fullmatch(RULE_REF, ref)))


def receipt_reader(receipts, reviewed=None):
    """Reader over the skill receipts that the server returned for this same execution.

    reviewed is reviewed_execution_evidence of the same response: completed
    steps named in the request or bound by the verified context admission,
    plus typed, consumer-bound projections of the owning context.

    Pass only late_skill_execution_receipts from the governed bridge response,
    never data from the Issue or the RAW. It serves the exact skill result and
    the sources that the skill handler verified in the database.
    """
    contents = {ref: row for ref, row in (reviewed.items() if isinstance(reviewed, dict) else ())
                if ref.startswith("supabase://public.lf_operation_execution_steps/") and isinstance(row, dict)}
    # Extra families have been read by the private server reader from Step45
    # and the scope packet. Never treat an arbitrary Supabase URI as a grant.
    # The same reader must not replay these projections into another execution.
    context = {}
    for ref, row in (reviewed.items() if isinstance(reviewed, dict) else ()):
        if not isinstance(ref, str) or not isinstance(row, dict):
            continue
        owner = row.get("consumer_execution_id")
        if not isinstance(owner, str) or not owner:
            continue
        schema = row.get("schema")
        if (schema == "LF_ADMITTED_PROFILE_CONTEXT_V1"
                and re.fullmatch(r"supabase://public\.lf_eventos/[0-9]+#context_receipt", ref)
                and isinstance(row.get("context_receipt"), dict)
                and row["context_receipt"].get("execution_id") == owner):
            context[ref] = row
        elif (schema == "LF_ADMITTED_PROFILE_MANIFEST_V1"
                and ref == f"supabase://public.lf_operation_execution/{owner}#manifest"):
            context[ref] = row
        elif (schema == "LF_ADMITTED_PROFILE_EKB_V1"
                and isinstance(row.get("codigo"), str)
                and ref == f"supabase://public.lf_error_knowledge/{row['codigo']}"):
            context[ref] = row
        elif schema == "LF_RULE_SOURCE_V1" and row.get("ref") == ref and re.fullmatch(RULE_REF, ref):
            context[ref] = row
    for row in receipts if isinstance(receipts, list) else []:
        if not isinstance(row, dict) or row.get("status") != "COMPLETED":
            continue
        run, output = row.get("skill_run_id"), row.get("result")
        if not isinstance(run, str) or not run or not isinstance(output, dict):
            continue
        if isinstance(output.get("result"), dict):
            contents[f"supabase://public/lf_skill_invocation_v1/{run}"] = output["result"]
        sources = output.get("sources")
        for ref, source in (sources.items() if isinstance(sources, dict) else ()):
            if ref.startswith("supabase://") and isinstance(source, dict):
                contents[ref] = source

    def read(execution, ref):
        if ref in context and ref not in contents:
            row = context[ref]
            if row.get("consumer_execution_id") != execution:
                return None
        else:
            row = contents.get(ref)
            if row is None:
                return None
        return json.dumps(row, ensure_ascii=False, sort_keys=True).encode("utf-8")

    return read
