"""Step 40 -> 50 in the owning native session. No model calls or persistent cache."""
import re
import json

from scripts.lf_profile_evidence_transport import native_context


def execution_context(execution, profile, rows, descriptors, lesson, count_tokens,
                      *, resolve_reuse=None):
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
    rendered = execution_context(execution, profile, rows, descriptors, lesson, count_tokens,
                                 resolve_reuse=resolve_reuse)
    if snapshot.get("module_resolution"):
        # Preserve transport D and the frozen Step40 scope. Hints confer no authority.
        from scripts.lf_profile_evidence_transport import expand
        return {**expand(rendered), "module_resolution": snapshot["module_resolution"]}
    return rendered


def profile_source_authority_projection_sql(profile_expression):
    """Single bounded projection used by the authorized native selection reader.

    The expression is supplied only by the fixed owning-query call site, not
    by model input. Policy and source rows are read in the same DB snapshot.
    """
    if profile_expression not in ("e.target_code", "p_profile_code"):
        raise ValueError("Recover the fixed source projection call site")
    return f"""
      SELECT jsonb_build_object(
        'source_rows', coalesce((SELECT jsonb_agg(jsonb_build_object(
          'codigo_activo', a.codigo_activo, 'tipo_activo', a.tipo_activo,
          'estado_operativo', a.estado_operativo, 'runtime_estado', a.runtime_estado)
          || CASE WHEN a.tipo_activo='DOC' THEN jsonb_build_object(
            'subtipo_activo', a.subtipo_activo, 'estado_documental', a.estado_documental,
            'url', a.url) ELSE '{{}}'::jsonb END)
          FROM public.v_lf_fuente_operativa a WHERE a.codigo_activo={profile_expression}), '[]'::jsonb),
        'policy_rows', coalesce((SELECT jsonb_agg(jsonb_build_object(
          'policy_code', p.policy_code, 'policy_version', p.policy_version,
          'policy_sha', p.policy_sha,
          'recomputed_sha', encode(sha256(convert_to(p.policy_payload::text,'UTF8')),'hex'),
          'authority', p.policy_payload->'operational_authority_contract',
          'rules', p.policy_payload->'rules',
          'resolution_order', p.policy_payload->'resolution_order'))
          FROM public.lf_policy_versions p
          WHERE p.policy_code='POL-LF-SOURCE-RESOLUTION' AND p.status='ACTIVE'
            AND p.superseded_at IS NULL), '[]'::jsonb))
    """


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
           e.admission->'eligible' AS eligible, e.admission AS source_eligibility,
           ({profile_source_authority_projection_sql('e.target_code')}) AS source_authority_projection,
           '{ids}'::jsonb AS required_runs,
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



def _declared_source_context(prepared, binding, output_code, fact, expected_resolver):
    """Shared G05 envelope controls; payload authority stays with each producer."""
    from sandbox.lf_contract_gate_test.transversal_assets.validation_report.validation_report import ValidationReport

    report = ValidationReport(("occurrence", "declaration", "source", "digest"),
                              name="profile-source-producer")
    obj = lambda value: value if isinstance(value, dict) else {}
    prepared, binding = map(obj, (prepared, binding))
    occurrence = obj(prepared.get("occurrence"))
    is_sha = lambda v, n: isinstance(v, str) and re.fullmatch(
        r"[0-9a-f]{" + str(n) + "}", v) is not None
    execution = occurrence.get("execution_id")
    sealed = (obj(prepared.get("occurrence_binding")).get("phase") == "PREPARED"
              and is_sha(prepared.get("receipt_sha256"), 64)
              and occurrence.get("schema_version") == "LF_HARNESS_OCCURRENCE_BINDING_V1"
              and occurrence.get("effect_scope") == "NO_EFFECT"
              and isinstance(execution, str) and bool(execution)
              and isinstance(occurrence.get("event_id"), str)
              and bool(occurrence["event_id"]))
    report.check("occurrence", sealed, "SOURCE_READBACK_OCCURRENCE_REQUIRED",
                 "Recover the same sealed no-effect occurrence.")
    pins = ("operation_revision_sha256", "step_contract_sha256", "event_contract_sha256")
    report.check("occurrence", all(is_sha(occurrence.get(k), 64)
                 and occurrence[k] == binding.get(k) for k in pins),
                 "SOURCE_READBACK_OCCURRENCE_DRIFT", "Recover the exact contract pins.")
    report.check("declaration", binding.get("state") == "DECLARATION_VERIFIED"
                 and binding.get("effect_authority") is False
                 and is_sha(binding.get("producer_definition_sha256"), 64),
                 "SOURCE_READBACK_PRODUCER_UNDECLARED", "Resolve the existing producer declaration.")
    outputs = binding.get("normative_outputs")
    selected = [d for d in outputs if isinstance(d, dict) and d.get("output_code") == output_code] \
        if isinstance(outputs, list) else []
    declaration = obj(selected[0]) if len(selected) == 1 else {}
    refs = obj(declaration.get("fact_resolver_refs"))
    resolver = declaration.get("resolver_id")
    material = obj(declaration.get("material_source"))
    facts = (fact,) if isinstance(fact, str) else fact
    report.check("declaration", len(selected) == 1 and set(refs) == set(facts)
                 and all(isinstance(refs.get(f), str) and bool(refs[f].strip()) for f in facts)
                 and resolver == expected_resolver
                 and material.get("mode") == "VERIFIED_LEDGER_READBACK"
                 and all(isinstance(material.get(k), str) and bool(material[k].strip())
                         for k in ("gate_code", "receipt_kind", "subject_type"))
                 and material.get("receipt_kind") != "NORMATIVE_FACT_MATERIAL",
                 "SOURCE_READBACK_OUTPUT_UNDECLARED", "Use the exact declared source output.")
    return report, occurrence, binding, refs, resolver, sealed, is_sha


def _finish_declared_source(report, occurrence, binding, output_code, resolver, rev, fact, refs):
    report.write_report()
    if not report.passed:
        return {"validation": report.result(), "producer_readback": None}
    return {"validation": report.result(), "producer_readback": {
        "schema_version": "LF_DECLARED_PRODUCER_READBACK_V1",
        "occurrence": occurrence, "output_code": output_code,
        "producer_revision": binding["operation_revision_sha256"],
        "producer_digest": binding["producer_definition_sha256"],
        "resolver_id": resolver, "source_head_sha": rev,
        "fixture_only": False, "effect_authority": False,
        "facts": {f: {"resolver_ref": refs[f], "value": True}
                  for f in ((fact,) if isinstance(fact, str) else fact)},
    }}

def declared_profile_source_readback(*, prepared, binding, output_code, source,
                                     expected_digest, read_blob):
    """Candidate producer for the declared repository-binding fact.

    All arguments are recovered by the owning carrier from the sealed PREPARED
    occurrence, verified producer declaration and pinned provider readback.
    They must never be supplied by the model or its evidence manifest. This
    returns material for the existing Ledger writer, not a Ledger receipt,
    permission, activation or proof that a caller is authorized.
    """
    fact = "source_repository_binding_valid"
    report, occurrence, binding, refs, resolver, sealed, is_sha = _declared_source_context(
        prepared, binding, output_code, fact, "LF_GITHUB_SOURCE_READBACK_V1")
    source = source if isinstance(source, dict) else {}
    execution = occurrence.get("execution_id")
    repo, rev, path = (source.get(k) for k in ("target_repo", "source_revision_required", "target_path"))
    source_ok = (source.get("execution_id") == execution and isinstance(execution, str)
                 and isinstance(repo, str) and re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repo)
                 and is_sha(rev, 40) and isinstance(path, str)
                 and re.fullmatch(r"profiles/[a-z0-9][a-z0-9_-]*/SKILL[.]md", path))
    report.check("source", source_ok, "SOURCE_READBACK_BINDING_MISMATCH",
                 "Recover the admitted profile repository, revision and canonical entrypoint.")
    ref = f"github://{repo}@{rev}/{path}" if source_ok else None
    # Never read a foreign or malformed source. The reader is the existing
    # execution-bound provider callback; no URI/pin comes from model output.
    item = resolved_evidence(execution, [ref], read_artifact=lambda *_: None,
                             read_step=lambda *_: None, read_blob=read_blob).get(ref) \
        if source_ok and sealed and callable(read_blob) else None
    report.check("source", item is not None, "SOURCE_READBACK_MATERIAL_MISSING",
                 "Read the actual admitted bytes through the existing provider.")
    report.check("digest", isinstance(expected_digest, str)
                 and expected_digest.startswith("sha256:") and is_sha(expected_digest[7:], 64)
                 and item is not None and expected_digest == "sha256:" + item["sha256"],
                 "SOURCE_READBACK_DIGEST_MISMATCH", "Use the independently pinned provider digest.")
    return _finish_declared_source(report, occurrence, binding, output_code, resolver, rev, fact, refs)


def declared_document_source_readback(*, prepared, binding, output_code, source,
                                      scope, catalogue, provider_receipt, read_blob):
    """DOC variant of the existing repository-binding producer (candidate only).

    Inputs come from the admitted RUN, authoritative catalogue and authenticated
    existing GitHub provider. A model/Issue may not manufacture any of them.
    The returned material is input to Ledger/D03, not a Ledger receipt.
    """
    fact = "source_repository_binding_valid"
    report, occurrence, binding, refs, resolver, sealed, is_sha = _declared_source_context(
        prepared, binding, output_code, fact, "LF_GITHUB_SOURCE_READBACK_V1")
    obj = lambda x: x if isinstance(x, dict) else {}
    source, scope, catalogue, provider_receipt = map(obj, (source, scope, catalogue, provider_receipt))
    declared = obj(catalogue.get("source_binding"))
    context_keys = ("business", "module", "profile_code", "skill_code")
    pin_keys = ("repository", "repository_id", "commit", "path", "version", "sha256", "asset_code")
    execution = occurrence.get("execution_id")
    repo, rev, path, digest = (source.get(k) for k in ("repository", "commit", "path", "sha256"))
    scope_ok = (scope.get("resolution_status") == source.get("resolution_status") == "RESOLVED"
                and scope.get("execution_id") == source.get("execution_id") == execution
                and all(isinstance(scope.get(k), str) and bool(scope[k])
                        and scope[k] == source.get(k) == declared.get(k) for k in context_keys))
    path_ok = (isinstance(path, str) and re.fullmatch(r"[A-Za-z0-9_.-]+(?:/[A-Za-z0-9_.-]+)*", path)
               and all(k not in (".", "..") for k in path.split("/")))
    repo_ok = (isinstance(repo, str) and re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repo)
               and all(k not in (".", "..") for k in repo.split("/")))
    ref = f"github://{repo}@{rev}/{path}" if repo_ok and path_ok and is_sha(rev, 40) else None
    report.check("source", scope_ok, "DOCUMENT_RUN_SCOPE_MISMATCH",
                 "Recover the exact resolved module, profile, skill and RUN from its admitted context.")
    report.check("source", ref is not None and catalogue.get("url") == ref
                 and catalogue.get("tipo_activo") == "DOC"
                 and catalogue.get("subtipo_activo") == "PROGRAMMING_SPEC"
                 and catalogue.get("estado_documental") == "CANDIDATO"
                 and catalogue.get("estado_operativo") == "READ_ONLY"
                 and catalogue.get("runtime_estado") == "CANDIDATE_READ_ONLY"
                 and catalogue.get("codigo_activo") == source.get("asset_code")
                 and isinstance(source.get("asset_code"), str) and bool(source["asset_code"])
                 and isinstance(source.get("version"), str) and bool(source["version"].strip())
                 and catalogue.get("version_normalizada") == source.get("version")
                 and type(source.get("repository_id")) is int and 0 < source["repository_id"] <= 9007199254740991
                 and all(declared.get(k) == source.get(k) for k in pin_keys),
                 "DOCUMENT_CATALOGUE_BINDING_MISMATCH",
                 "Resolve the exact candidate DOC declaration; never use a caller path or version.")
    report.check("digest", is_sha(digest, 64), "DOCUMENT_SHA_PIN_REQUIRED",
                 "Recover the independently admitted SHA-256 from the catalogue.")
    receipt_keys = (*context_keys, *pin_keys, "execution_id", "resolution_status")
    report.check("source", provider_receipt.get("resolver_id") == resolver
                 and provider_receipt.get("source_ref") == ref
                 and provider_receipt.get("effect_authority") is False
                 and all(provider_receipt.get(k) == source.get(k) for k in receipt_keys),
                 "DOCUMENT_PROVIDER_RECEIPT_MISMATCH",
                 "Use the authenticated provider readback for the same exact RUN and declaration.")
    item = resolved_evidence(execution, [ref], read_artifact=lambda *_: None,
                             read_step=lambda *_: None, read_blob=read_blob).get(ref) \
        if sealed and not report.failures and callable(read_blob) else None
    report.check("source", item is not None, "DOCUMENT_BYTES_UNAVAILABLE",
                 "Read through the authorized provider only; do not synthesize material.")
    report.check("digest", item is not None and digest == item["sha256"],
                 "DOCUMENT_BYTES_DIGEST_MISMATCH", "Recompute SHA-256 on the exact source bytes.")
    out = _finish_declared_source(report, occurrence, binding, output_code, resolver, rev, fact, refs)
    if out["producer_readback"] is not None:
        out["producer_readback"]["source_readback"] = {
            "ref": ref, "sha256": digest, "repository_id": source["repository_id"],
            "version": source["version"], "asset_code": source["asset_code"],
            "scope": "PROGRAMMING_SPEC_REVIEW", "programming_authorized": False}
    return out


def declared_profile_canonical_source_readback(*, prepared, binding, output_code, source,
                                               expected_digest, read_step):
    """Project the actual Supabase profile eligibility result for the owning occurrence.

    The carrier supplies the admitted profile and exact source ref/pin, never
    model output. Eligibility is not effect authority or proof of GitHub bytes.
    """
    fact = "source_canonical_resolution_valid"
    report, occurrence, binding, refs, resolver, sealed, is_sha = _declared_source_context(
        prepared, binding, output_code, fact, "LF_SUPABASE_READBACK_V1")
    source = source if isinstance(source, dict) else {}
    execution = occurrence.get("execution_id")
    profile, rev, path = (source.get(k) for k in ("profile_code", "source_revision_required", "target_path"))
    source_ok = (source.get("execution_id") == execution and isinstance(execution, str)
                 and isinstance(profile, str) and re.fullmatch(r"[A-Za-z0-9_-]+", profile)
                 and isinstance(path, str) and re.fullmatch(r"profiles/[a-z0-9][a-z0-9_/-]*/SKILL[.]md", path)
                 and is_sha(rev, 40))
    report.check("source", source_ok, "CANONICAL_SOURCE_BINDING_MISMATCH",
                 "Recover the admitted profile, source revision and entrypoint.")
    ref = f"supabase://public.lf_profile_execution_source_eligibility_v1/{profile}" if source_ok else None
    item = resolved_evidence(execution, [ref], read_artifact=lambda *_: None,
                             read_step=read_step, read_blob=lambda *_: None).get(ref) \
        if source_ok and sealed and callable(read_step) else None
    try:
        result = json.loads(item["content"]) if item else {}
    except (ValueError, TypeError):
        result = {}
    result = result if isinstance(result, dict) else {}
    report.check("source", result.get("eligible") is True
                 and result.get("reason") == "PROFILE_EXECUTION_SOURCE_READY"
                 and result.get("profile_code") == profile
                 and result.get("descriptor_status") == "CURRENT"
                 and result.get("entrypoint_path") == path,
                 "CANONICAL_SOURCE_NOT_RESOLVED",
                 "Use the actual current eligibility result for this profile; do not infer from a path.")
    report.check("digest", isinstance(expected_digest, str)
                 and expected_digest.startswith("sha256:") and is_sha(expected_digest[7:], 64)
                 and item is not None and expected_digest == "sha256:" + item["sha256"],
                 "SOURCE_READBACK_DIGEST_MISMATCH", "Recover the provider's independently pinned digest.")
    return _finish_declared_source(report, occurrence, binding, output_code, resolver, rev, fact, refs)


def _authority_projection(report, execution, sealed, ref, source, expected_digest, read_step):
    """Shared G05 policy and digest checks for declared source producers."""
    item = resolved_evidence(execution, [ref], read_artifact=lambda *_: None,
                             read_step=read_step, read_blob=lambda *_: None).get(ref) \
        if ref and sealed and callable(read_step) else None
    try:
        result = json.loads(item["content"]) if item else {}
    except (ValueError, TypeError):
        result = {}
    result = result if isinstance(result, dict) else {}
    policies = result.get("policy_rows")
    policy = policies[0] if isinstance(policies, list) and len(policies) == 1 and isinstance(policies[0], dict) else {}
    authority = policy.get("authority")
    authority = authority if isinstance(authority, dict) else {}
    report.check("source", policy.get("policy_code") == "POL-LF-SOURCE-RESOLUTION"
                 and policy.get("policy_version") == source.get("policy_version")
                 and policy.get("policy_sha") == source.get("policy_sha")
                 and policy.get("recomputed_sha") == source.get("policy_sha")
                 and authority.get("authority_system") == "SUPABASE"
                 and authority.get("operational_source") == "public.v_lf_fuente_operativa"
                 and all(isinstance(authority.get(k), dict) and authority[k].get("authority") is False
                         for k in ("github", "google_drive", "google_docs_sheets")),
                 "SOURCE_AUTHORITY_POLICY_UNPROVEN", "Use the exact active policy, never storage as authority.")
    rules = policy.get("rules")
    order = policy.get("resolution_order")
    report.check("source", isinstance(rules, list)
                 and "CLASSIFY_SOURCE_FAMILY_BEFORE_HYDRATION" in rules
                 and isinstance(order, list)
                 and order[:3] == ["ACT-0001", "public.v_lf_fuente_operativa", "CANONICAL_ID"],
                 "SOURCE_CLASSIFICATION_POLICY_UNPROVEN", "Recover the policy's classification order.")
    report.check("digest", isinstance(expected_digest, str)
                 and re.fullmatch(r"sha256:[0-9a-f]{64}", expected_digest) is not None
                 and item is not None and expected_digest == "sha256:" + item["sha256"],
                 "SOURCE_READBACK_DIGEST_MISMATCH", "Recover the provider's independently pinned digest.")
    return result, authority


def _declared_catalog_authority_readback(*, prepared, binding, output_code, source,
                                         expected_digest, read_step, family):
    """One catalogue projection, separate declared uses; never grants visual access."""
    facts = ("source_authority_supabase", "source_family_classified")
    report, occurrence, binding, refs, resolver, sealed, is_sha = _declared_source_context(
        prepared, binding, output_code, facts, "LF_SUPABASE_READBACK_V1")
    source = source if isinstance(source, dict) else {}
    execution = occurrence.get("execution_id")
    asset = source.get("profile_code" if family == "PERFIL" else "asset_code")
    rev = source.get("source_revision_required")
    source_ok = (source.get("execution_id") == execution and isinstance(execution, str)
                 and isinstance(asset, str) and re.fullmatch(r"[A-Za-z0-9_-]+", asset)
                 and source.get("target_type") == family and is_sha(rev, 40)
                 and is_sha(source.get("policy_sha"), 64)
                 and isinstance(source.get("policy_version"), str)
                 and bool(source["policy_version"]))
    report.check("source", source_ok, "SOURCE_AUTHORITY_BINDING_MISMATCH",
                 "Recover the admitted source identity, revision and active policy pin.")
    ref = f"supabase://public.v_lf_fuente_operativa/{asset}" if source_ok else None
    result, authority = _authority_projection(report, execution, sealed, ref, source, expected_digest, read_step)
    rows = result.get("source_rows")
    row = rows[0] if isinstance(rows, list) and len(rows) == 1 and isinstance(rows[0], dict) else {}
    report.check("source", row.get("codigo_activo") == asset
                 and row.get("tipo_activo") == source.get("target_type") == family
                 and isinstance(row.get("estado_operativo"), str)
                 and row["estado_operativo"] not in ("ELIMINADO", "ARCHIVADO", "BLOQUEADO", ""),
                 "SOURCE_FAMILY_NOT_CLASSIFIED", "Resolve one official row of the declared family, not a similar URL.")
    if family == "IMAGE_ASSET":
        drive = authority.get("google_drive") if isinstance(authority.get("google_drive"), dict) else {}
        report.check("source", source.get("source_use") == "VISUAL_SUPPORT"
                     and row.get("estado_operativo") == "APROBADO"
                     and row.get("runtime_estado") == "APROBADO_PRODUCCION_CONTROLADA_READ_ONLY"
                     and drive.get("visual_support_read") is True
                     and drive.get("visual_support_requires_asset_type") == family
                     and drive.get("visual_support_requires_supabase_binding") is True
                     and drive.get("operational_read") is False
                     and drive.get("hydrate_for_operational_decision") is False,
                     "VISUAL_CATALOG_SCOPE_UNPROVEN", "Use approved catalogue identity only; require separate authorized visual receipt.")
    if family == "DOC":
        github = authority.get("github") if isinstance(authority.get("github"), dict) else {}
        repo, path = source.get("target_repo"), source.get("target_path")
        path_ok = (isinstance(path, str) and re.fullmatch(r"[A-Za-z0-9_.-]+(?:/[A-Za-z0-9_.-]+)*", path)
                   and all(p not in (".", "..") for p in path.split("/")))
        repo_ok = isinstance(repo, str) and re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repo)
        declared_ref = f"github://{repo}@{rev}/{path}" if repo_ok and path_ok and is_sha(rev, 40) else None
        report.check("source", source.get("source_use") == "PROGRAMMING_SPEC_REVIEW"
                     and row.get("subtipo_activo") == "PROGRAMMING_SPEC"
                     and row.get("estado_documental") == "CANDIDATO"
                     and row.get("estado_operativo") == "READ_ONLY"
                     and row.get("runtime_estado") == "CANDIDATE_READ_ONLY"
                     and declared_ref is not None and row.get("url") == declared_ref
                     and github.get("authority") is False
                     and github.get("role") == "TECHNICAL_IMPLEMENTATION_ARTIFACT"
                     and github.get("requires_supabase_binding") is True,
                     "DOCUMENT_CANDIDATE_BINDING_UNPROVEN",
                     "Recover the exact catalogued candidate repository, revision and path; do not grant programming authority.")
    out = _finish_declared_source(report, occurrence, binding, output_code, resolver, rev, facts, refs)
    if family == "DOC" and out["producer_readback"] is not None:
        out["producer_readback"]["source_readback"] = {
            "ref": ref, "sha256": expected_digest, "policy_sha256": source["policy_sha"],
            "scope": "PROGRAMMING_SPEC_CANDIDATE_CATALOGUE_ONLY",
            "document_ref": declared_ref, "bytes_attested": False, "programming_authorized": False}
    if family == "IMAGE_ASSET" and out["producer_readback"] is not None:
        out["producer_readback"]["source_readback"] = {
            "ref": ref, "sha256": expected_digest, "policy_sha256": source["policy_sha"],
            "scope": "CATALOGUE_METADATA_ONLY", "visual_support_attested": False}
    return out


def declared_profile_authority_source_readback(*, prepared, binding, output_code, source,
                                               expected_digest, read_step):
    """Preserve the original PERFIL contract and its exact fact coverage."""
    return _declared_catalog_authority_readback(prepared=prepared, binding=binding, output_code=output_code,
        source=source, expected_digest=expected_digest, read_step=read_step, family="PERFIL")


def declared_visual_catalog_source_readback(*, prepared, binding, output_code, source,
                                            expected_digest, read_step):
    """IMAGE_ASSET catalogue authority/classification, never bytes, permission or visual support."""
    return _declared_catalog_authority_readback(prepared=prepared, binding=binding, output_code=output_code,
        source=source, expected_digest=expected_digest, read_step=read_step, family="IMAGE_ASSET")


def declared_programming_spec_source_readback(*, prepared, binding, output_code, source,
                                              expected_digest, read_step):
    """DOC catalogue binding only; the existing provider must separately verify private bytes."""
    return _declared_catalog_authority_readback(prepared=prepared, binding=binding, output_code=output_code,
        source=source, expected_digest=expected_digest, read_step=read_step, family="DOC")


def declared_saly_identity_source_readback(*, prepared, binding, output_code, source,
                                           expected_digest, read_step):
    """Accredit the existing SOURCE_RESOLUTION_REF identity declaration, not its live admission.

    The competent carrier supplies the R09 source contract and exact context,
    and reads the existing identity producer. Since no operational source
    binding is attested, only the family fact is produced, never authority.
    """
    facts = ("source_family_classified",)
    report, occurrence, binding, refs, resolver, sealed, is_sha = _declared_source_context(
        prepared, binding, output_code, facts, "LF_SUPABASE_READBACK_V1")
    source = source if isinstance(source, dict) else {}
    execution, rev = occurrence.get("execution_id"), source.get("source_revision_required")
    contract = source.get("source_contract") if isinstance(source.get("source_contract"), dict) else {}
    context = source.get("source_context") if isinstance(source.get("source_context"), dict) else {}
    policy = contract.get("source_policy") if isinstance(contract.get("source_policy"), dict) else {}
    ref = "supabase://saly.resolve_identity"
    context_keys = ("project", "channel", "audience", "as_of", "medium", "purpose", "target", "operation_code")
    source_ok = (source.get("execution_id") == execution and isinstance(execution, str)
                 and is_sha(rev, 40) and is_sha(source.get("policy_sha"), 64)
                 and isinstance(source.get("policy_version"), str) and bool(source["policy_version"])
                 and source.get("skill_code") == "SOURCE_RESOLUTION_REF"
                 and contract.get("source_ref") == ref and contract.get("provider") == "saly.resolve_identity"
                 and contract.get("business") == context.get("business") == "SALY"
                 and context.get("source_ref") == ref
                 and all(isinstance(context.get(k), str) and bool(context[k]) for k in context_keys)
                 and policy.get("capability_code") == "SOURCE_RESOLUTION_POLICY"
                 and policy.get("authority") == "SUPABASE_POLICY_AUTHORITY"
                 and is_sha(policy.get("manifest_sha256"), 64)
                 and policy.get("manifest_sha256") == source.get("policy_manifest_sha256")
                 and policy.get("version") == source.get("policy_capability_version")
                 and policy.get("policy_sha256") == source.get("policy_sha")
                 and binding.get("producer_ref") == "saly.resolve_identity(text,text,text,timestamptz)")
    report.check("source", source_ok, "IDENTITY_SOURCE_CONTRACT_MISMATCH",
                 "Recover the exact R09 source declaration, business, context and producer pin.")
    result, _ = _authority_projection(report, execution, sealed, ref if source_ok else None,
                                     source, expected_digest, read_step)
    rows = result.get("resolved_rows")
    rows_ok = (isinstance(rows, list) and bool(rows)
               and all(isinstance(r, dict) and isinstance(r.get("element_code"), str)
                       and bool(r["element_code"]) and isinstance(r.get("family"), str)
                       and bool(r["family"]) and type(r.get("version_id")) is int and r["version_id"] > 0
                       for r in rows))
    report.check("source", result.get("source_contract") == contract
                 and result.get("source_context") == context
                 and result.get("producer_definition_sha256") == binding.get("producer_definition_sha256")
                 and rows_ok and len({r["element_code"] for r in rows}) == len(rows),
                 "IDENTITY_PRODUCER_READBACK_MISMATCH", "Use the context-bound identity producer's exact classified rows.")
    out = _finish_declared_source(report, occurrence, binding, output_code, resolver, rev, facts, refs)
    if out["producer_readback"] is not None:
        out["producer_readback"]["source_readback"] = {
            "ref": ref, "sha256": expected_digest, "policy_sha256": source["policy_sha"],
            "scope": "DECLARED_IDENTITY_FAMILY_ONLY", "operational_authority_attested": False}
    return out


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
