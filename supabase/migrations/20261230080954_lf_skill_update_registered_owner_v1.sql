-- General first-update provenance, no change to caller/parent/14 steps.
-- Rollback: restore the previous function body; no table changes.
BEGIN;
DO $migration$
DECLARE f regprocedure:='public.lf_skill_o_skill_update_v1(text,jsonb,text,text,text)'::regprocedure;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM '8934649fffe6e9c0a091d70d2cb6cef1' THEN RAISE EXCEPTION 'SKILL_UPDATE_OPENER_CHANGED'; END IF;
 EXECUTE replace(pg_get_functiondef(f),$old$  IF v_hist_count=0 AND v_root_count=0
    AND ((v_target='ACT-0043' AND v_path='skills/skill_creator/SKILL.md')
       OR (v_target='LF_JUDGE_UPDATER' AND v_path='skills/lf_judge_updater/SKILL.md'))
    AND v_asset.metadata#>>'{governed_skill_owner_v1,schema_version}'='LF_GOVERNED_SKILL_OWNER_V1'
    AND v_asset.metadata#>>'{governed_skill_owner_v1,asset_code}'=v_target
    AND v_asset.metadata#>>'{governed_skill_owner_v1,root_path}'=v_root
    AND v_asset.metadata#>>'{governed_skill_owner_v1,skill_blob_sha}'=v_t->>'target_blob_sha'
    AND v_asset.metadata#>>'{governed_skill_owner_v1,readme_blob_sha}'=v_owner->>'readme_blob_sha'
    AND EXISTS(SELECT 1 FROM public.lf_operation_execution r
      WHERE r.execution_id=v_asset.metadata#>>'{governed_skill_owner_v1,registration_execution_id}'
      AND r.operation_code='ACTUALIZACION_DB_LF' AND r.target_type='MIGRATION' AND r.status='COMPLETED'
      AND r.target_code~'^[0-9]{14}_lf_skill_first_update_ownership_v1$'
      AND r.manifest->>'producer'='lf-migration-merge-train')
  THEN
    -- This is first-update provenance, not fabricated historical counts.
    v_owner_execution:=v_asset.metadata#>>'{governed_skill_owner_v1,owner_execution_id}';
  ELSIF v_hist_count<1 OR v_root_count<>1 OR v_canonical_root IS DISTINCT FROM v_root
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_CANONICAL_OWNER_NOT_VERIFIED'; END IF;
$old$,$new$  -- First update: use the existing active asset and exact registered source.
  -- Named exceptions are replaced by two forms of existing provenance.
  IF v_owner ? 'declared_asset_code' AND v_owner->>'declared_asset_code' IS NOT NULL
      AND v_owner->>'declared_asset_code' IS DISTINCT FROM v_target
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_CURRENT_OWNER_PROOF_INVALID'; END IF;
  IF v_hist_count=0 AND v_root_count=0 THEN
    IF coalesce(v_asset.estado_operativo,'') NOT IN ('READ_ONLY','APROBADO')
    THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_CANONICAL_OWNER_NOT_VERIFIED'; END IF;
    IF v_asset.metadata#>>'{governed_skill_owner_v1,schema_version}'='LF_GOVERNED_SKILL_OWNER_V1'
      AND v_asset.metadata#>>'{governed_skill_owner_v1,asset_code}'=v_target
      AND v_asset.metadata#>>'{governed_skill_owner_v1,root_path}'=v_root
      AND v_asset.metadata#>>'{governed_skill_owner_v1,skill_blob_sha}'=
          coalesce(v_owner->>'skill_blob_sha',CASE WHEN v_path=v_root||'/SKILL.md' THEN v_t->>'target_blob_sha' END)
      AND v_asset.metadata#>>'{governed_skill_owner_v1,readme_blob_sha}'=v_owner->>'readme_blob_sha'
      AND EXISTS(SELECT 1 FROM public.lf_operation_execution r
        WHERE r.execution_id=v_asset.metadata#>>'{governed_skill_owner_v1,registration_execution_id}'
          AND r.operation_code='ACTUALIZACION_DB_LF' AND r.target_type='MIGRATION' AND r.status='COMPLETED'
          AND r.manifest->>'producer'='lf-migration-merge-train')
    THEN
      v_owner_execution:=v_asset.metadata#>>'{governed_skill_owner_v1,owner_execution_id}';
    ELSIF v_owner->>'declared_asset_code'=v_target
      AND v_asset.ruta_esperada IN (v_root||'/SKILL.md',v_root,v_root||'/')
      AND coalesce(v_owner->>'skill_blob_sha','') ~ '^[0-9a-f]{40}$'
      AND EXISTS(SELECT 1 FROM public.lf_skill_selection_registry_v1 d
        JOIN public.lf_skill_catalog_v1 c USING(skill_code)
        WHERE d.skill_code=v_target AND d.descriptor_status='CURRENT' AND c.status='READY'
          AND d.source_ref='github://'||v_repo||'/'||v_root||'/SKILL.md'
          AND d.source_revision='gitblob:'||(v_owner->>'skill_blob_sha'))
    THEN
      SELECT r.execution_id INTO v_owner_execution FROM public.lf_operation_execution r
       WHERE r.execution_id IN (v_asset.created_by_execution_id,v_asset.metadata->>'governed_migration_execution_id')
         AND r.status='COMPLETED' AND ((r.operation_code='ACTUALIZACION_DB_LF' AND r.target_type='MIGRATION'
             AND r.manifest->>'producer'='lf-migration-merge-train')
          OR (r.operation_code='CREACION_SKILL_LF' AND r.target_type='SKILL' AND r.target_code=v_target
             AND r.target_repo=v_repo AND rtrim(r.target_path,'/')=v_root))
       ORDER BY r.execution_id LIMIT 1;
    END IF;
  ELSIF v_hist_count<1 OR v_root_count<>1 OR v_canonical_root IS DISTINCT FROM v_root
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_CANONICAL_OWNER_NOT_VERIFIED';
  ELSIF v_owner ? 'declared_asset_code' AND v_owner->>'declared_asset_code' IS DISTINCT FROM v_target
    AND NOT coalesce((v_asset.metadata#>>'{governed_skill_owner_v1,asset_code}'=v_target
      AND v_asset.metadata#>>'{governed_skill_owner_v1,root_path}'=v_root
      AND v_asset.metadata#>>'{governed_skill_owner_v1,readme_blob_sha}'=v_owner->>'readme_blob_sha'),false)
    AND NOT EXISTS(SELECT 1 FROM public.lf_skill_selection_registry_v1 d
      JOIN public.lf_skill_catalog_v1 c USING(skill_code)
      WHERE d.skill_code=v_target AND d.descriptor_status='CURRENT' AND c.status='READY'
        AND d.source_ref='github://'||v_repo||'/'||v_root||'/SKILL.md'
        AND d.source_revision='gitblob:'||(v_owner->>'skill_blob_sha'))
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_CANONICAL_OWNER_NOT_VERIFIED'; END IF;
  IF v_path=v_root||'/SKILL.md' AND v_owner ? 'skill_blob_sha'
    AND v_owner->>'skill_blob_sha' IS DISTINCT FROM v_t->>'target_blob_sha'
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_CURRENT_OWNER_PROOF_INVALID'; END IF;
$new$);
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM 'eb91cb9389182f7449fd3d99fb05fd5e' THEN RAISE EXCEPTION 'SKILL_UPDATE_OPENER_READBACK_FAILED'; END IF;
END $migration$;
COMMIT;
