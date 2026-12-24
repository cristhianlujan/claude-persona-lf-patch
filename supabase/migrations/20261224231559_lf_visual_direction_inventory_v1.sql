-- Registra VISUAL_DIRECTION en el inventario (lf_activos). No la conecta ni la habilita.
-- Vuelta atrás: archived_at y archived_reason en la fila; no se borra.
BEGIN;
INSERT INTO public.lf_activos(codigo_activo,nombre_canonico,tipo_activo,subtipo_activo,estado_documental,estado_operativo,nivel_control,runtime_estado,impacto_automatico,accion_migracion,version,ruta_esperada,url,rol_arquitectura,source_spreadsheet_id,source_spreadsheet_title,source_sheet_name,source_row_number,migration_batch_id,raw_payload,metadata,created_by_execution_id,updated_by_execution_id)
VALUES('VISUAL_DIRECTION','visual_direction','SKILL','DESIGN_DIRECTION','CANDIDATO','READ_ONLY','CONTROLADO','CANDIDATE_READ_ONLY','BLOQUEADO','REGISTER_SKILL_CANDIDATE','v0.1','skills/visual_direction/SKILL.md','supabase://public/lf_activos/VISUAL_DIRECTION',
'Skill de UI Architect: abre direcciones distintas, propone ideas propias, elige con motivos y revisa en frío.','GITHUB_MAIN_CONTROLLED_ENTRY','LF_OPERATION_CONTROLLED_CANDIDATES','VISUAL_DIRECTION_SKILL_SOURCE',1,gen_random_uuid(),
jsonb_build_object('path','skills/visual_direction/SKILL.md','repository','cristhianlujan/claude-persona-lf-patch','source_kind','GITHUB_MAIN','manifest_path','skills/visual_direction/manifest.json','source_pr',7610,'source_merge_sha','71ab8ce04aa7d68841fe6002715e1e47c3dd549e','source_blob_sha1','a8ad9e725f577ddaaa3b8252a8e44e44e9d1d03d','manifest_blob_sha1','62e4ccec3cfaf790b2a58d02bfaddcc77effaf17'),
jsonb_build_object('approval_status','NOT_APPROVED','inventory_status','CANDIDATE_PENDING_QUALIFICATION','source_blob_sha1','a8ad9e725f577ddaaa3b8252a8e44e44e9d1d03d','production_authorized',false,'internal_step_count',6,'intended_consumer','PERFIL-UI-ARCHITECT'),
'MIG-LF-VISUAL-DIRECTION-INVENTORY-V1','MIG-LF-VISUAL-DIRECTION-INVENTORY-V1');
DO $post$ BEGIN
 IF (SELECT count(*) FROM public.lf_activos a WHERE a.codigo_activo='VISUAL_DIRECTION' AND a.tipo_activo='SKILL' AND a.archived_at IS NULL AND a.raw_payload->>'source_merge_sha' ~ '^[0-9a-f]{40}$')<>1
 THEN RAISE EXCEPTION 'VISUAL_DIRECTION_INVENTORY_READBACK_FAILED'; END IF; END $post$;
COMMIT;
