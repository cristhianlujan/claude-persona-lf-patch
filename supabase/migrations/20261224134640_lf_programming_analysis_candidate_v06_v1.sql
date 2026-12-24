-- Actualiza el registro de la skill PROGRAMMING_ANALYSIS_LF a la v0.6 ya fusionada en main (PR #7429).
-- Solo cambia versión, descripción y procedencia. Sigue candidata, de solo lectura y sin habilitar.
-- Vuelta atrás: los valores de la v0.5 quedan en metadata.previous (los de la v0.1, en la migración 20261224050905).
DO $$
DECLARE
  v_updated integer;
BEGIN
  UPDATE public.lf_activos a
     SET version = 'v0.6-candidate',
         rol_arquitectura = 'Skill del Analista: llena la ficha para programar con módulo y cambios, la controla y la revisa con su juez, en cinco pasos. Registro de inventario sin runtime.',
         raw_payload = a.raw_payload || jsonb_build_object(
           'source_pr', 7429,
           'source_merge_sha', '35bfbab8176f1432158b87aff0619d03b00beec3',
           'source_blob_sha1', '6e823287bf1cd30200511827d6c372acd108544e',
           'manifest_blob_sha1', '523b24a9a39974ae50ddb222f246c9698c73cac9'),
         metadata = a.metadata || jsonb_build_object(
           'skill_step_model', 'ONE_SKILL_WITH_FIVE_STEPS',
           'internal_step_count', 5,
           'source_merge_sha', '35bfbab8176f1432158b87aff0619d03b00beec3',
           'source_blob_sha1', '6e823287bf1cd30200511827d6c372acd108544e',
           'previous', jsonb_build_object(
             'version', a.version,
             'rol_arquitectura', a.rol_arquitectura,
             'skill_step_model', a.metadata->'skill_step_model',
             'internal_step_count', a.metadata->'internal_step_count',
             'source_pr', a.raw_payload->'source_pr',
             'source_merge_sha', a.raw_payload->'source_merge_sha',
             'source_blob_sha1', a.raw_payload->'source_blob_sha1',
             'manifest_blob_sha1', a.raw_payload->'manifest_blob_sha1')),
         updated_at = now(),
         updated_by_execution_id = 'MIG-LF-PROGRAMMING-ANALYSIS-CANDIDATE-V06-V1'
   WHERE a.codigo_activo = 'PROGRAMMING_ANALYSIS_LF'
     AND a.tipo_activo = 'SKILL'
     AND a.version = 'v0.5-candidate'
     AND a.estado_documental = 'CANDIDATO'
     AND a.estado_operativo = 'READ_ONLY'
     AND a.runtime_estado = 'CANDIDATE_READ_ONLY'
     AND a.metadata->>'runtime_binding_enabled' = 'false'
     AND a.archived_at IS NULL;

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> 1 THEN
    RAISE EXCEPTION 'Se esperaba actualizar 1 registro y fueron %', v_updated;
  END IF;
END
$$;
