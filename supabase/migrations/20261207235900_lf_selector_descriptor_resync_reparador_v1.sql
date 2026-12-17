-- Source-bound resynchronization using the existing selector sync operation.
-- No Router, profile source, runtime, permissions or other profile modification.
BEGIN;
DO $resync$
DECLARE
  n integer;
  actor text;
  v jsonb;
BEGIN
  SELECT count(*),min(e.execution_id) INTO n,actor FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
    AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_selector_descriptor_resync_reparador_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
  IF n<>1 OR public.lf_router_downstream_authority_validate_v1(actor)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
    RAISE EXCEPTION 'SELECTOR_RESYNC_TRAIN_REQUIRED';
  END IF;
  IF md5(pg_get_functiondef('public.lf_profile_selector_descriptor_sync_v1(text,jsonb,text,text,text,text)'::regprocedure)) IS DISTINCT FROM '060677f3ce9656700c41cbc6c9fd02a3' THEN RAISE EXCEPTION 'SELECTOR_RESYNC_WRITER_DRIFT'; END IF;
  SELECT count(*) INTO n FROM public.lf_profile_selection_registry_v1
   WHERE profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND descriptor_status='STALE_SOURCE_CHANGED' AND source_revision='9d5ee3218da43b8de46bbbd32be065a3f6827c79';
  IF n<>1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_PRESTATE_DRIFT'; END IF;
  SELECT count(*) INTO n FROM public.lf_activos
   WHERE codigo_activo='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND tipo_activo='PERFIL' AND archived_at IS NULL
     AND raw_payload->>'skill_sha'='6b807068294da6e589e2f69b3329249e8bf5a6fe' AND metadata->>'entrypoint_sha'='6b807068294da6e589e2f69b3329249e8bf5a6fe';
  IF n<>1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_SOURCE_SHA_MISMATCH'; END IF;
  v:=public.lf_profile_selector_descriptor_sync_v1(
    'PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF',
    '{"description":"Resolve recurrent or architecturally material incidents with evidence-grounded systemic root-cause reasoning and produce the minimum sufficient, implementable repair specification that eliminates the failure class rather than the first plausible local fix.","schema_version":"LF_PROFILE_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"Resolve recurrent or architecturally material incidents with evidence-grounded systemic root-cause reasoning and produce the minimum sufficient, implementable repair specification that eliminates the failure class rather than the first plausible local fix.","source_section":"Purpose"},{"kind":"ACTIVATION","value":"Use for recurrent failures, repeated local repairs, cross-run regressions, bypasses, replay/duplicate failures, partial-failure recovery defects, stale-state defects, authority/source contradictions, or incidents whose immediate cause is not sufficient to explain recurrence.","source_section":"Activation"},{"kind":"ACTIVATION","value":"When ACT-0001 selects this profile for an LF profile update request, the profile MAY select and invoke only `PROFILE_UPDATE_APPLY`, exclusively for operation `ACTUALIZACION_PERFIL_LF`. This is a governed skill invocation, not a direct invocation of another profile and not authorization to write or activate any asset.","source_section":"Governed profile update skill invocation"},{"kind":"EXCLUSION","value":"Do not use for simple deterministic defects whose cause and repair are already classified and covered by an existing EKB rule.","source_section":"Activation"},{"kind":"BOUNDARY","value":"The profile designs and specifies the repair. By default it remains read-only. When the Router-selected execution carries a valid `repair_execution_authority` for an in-scope governed repair, the profile may also implement the minimum sufficient repair, perform required readback, and return control to the Router. It never self-authorizes writes, broadens scope, promotes/activates the repaired asset, or claims verification that was not observed.","source_section":"Purpose"},{"kind":"ACTIVATION","source_section":"Runtime method capsule","value":"Resolve literal task, exact target, owner, active operation/step/binding and revision from authority. Preserve signed Router scope/authority packet; bind separate narrowing to parent/request/packet digest/current source."}]}'::jsonb,
    'GITHUB_SKILL',
    'github://cristhianlujan/claude-persona-lf-patch@f990c1615607b5806a402039d6552587fdc1d3ab/profiles/systemic_root_cause_repair_lf/SKILL.md',
    '6b807068294da6e589e2f69b3329249e8bf5a6fe',actor);
  IF v->>'outcome' IS DISTINCT FROM 'SYNCED' THEN RAISE EXCEPTION 'SELECTOR_RESYNC_FAILED:%',v; END IF;
  v:=public.lf_profile_selector_catalog_v1();
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v->'profiles') p
      WHERE p->>'profile_code'='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND p->>'descriptor_status'='CURRENT'
      AND p->>'descriptor_source_revision'='6b807068294da6e589e2f69b3329249e8bf5a6fe' AND p->>'selection_eligible'='true') THEN
    RAISE EXCEPTION 'SELECTOR_RESYNC_PROFILE_NOT_ELIGIBLE';
  END IF;
END
$resync$;
COMMIT;
