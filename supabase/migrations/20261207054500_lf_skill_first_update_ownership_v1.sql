-- #5226 first update ownership bootstrap (two exact assets only).
-- No judge update, runtime activation, permission or promotion. Train-only.
BEGIN;
DO $owner$
DECLARE
 tr text; n int; acc jsonb; rb jsonb; creator_proof jsonb; updater_proof jsonb;
 source text; patched text; acl aclitem[]; v_asset_id bigint;
 opener constant regprocedure:='public.lf_skill_o_skill_update_v1(text,jsonb,text,text,text)'::regprocedure;
 stepfn constant regprocedure:='public.lf_skill_update_child_step_v1(text,text,text,text,jsonb,jsonb)'::regprocedure;
 c_id constant text:='EXEC-SKILL-4F7370443A29DBD6';
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_skill_first_update_ownership_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN RAISE EXCEPTION 'SKILL_FIRST_UPDATE_TRAIN_REQUIRED'; END IF;
 IF md5(pg_get_functiondef(opener)) IS DISTINCT FROM 'ddd80456a91ba6665c3933c0aed28a16'
 OR md5(pg_get_functiondef(stepfn)) IS DISTINCT FROM 'd5347234a7fbccc8f3b4dfc74d823fe9'
 OR md5(pg_get_functiondef('public.lf_skill_creation_integral_acceptance_v1(text)'::regprocedure)) IS DISTINCT FROM 'f5a7a03a8362ea3ac05c7f52b8f21442'
 THEN RAISE EXCEPTION 'SKILL_FIRST_UPDATE_PREIMAGE_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM public.lf_activos WHERE codigo_activo='LF_JUDGE_UPDATER')
 OR NOT EXISTS(SELECT 1 FROM public.lf_activos WHERE codigo_activo='ACT-0043' AND tipo_activo='SKILL' AND archived_at IS NULL
 AND estado_operativo='APROBADO' AND runtime_estado='APROBADO_PRODUCCION_CONTROLADA_READ_ONLY'
 AND NOT(metadata?'governed_skill_owner_v1'))
 OR EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE operation_code='ACTUALIZACION_SKILL_LF' AND target_code IN ('ACT-0043','LF_JUDGE_UPDATER') AND status IN ('IN_PROGRESS','COMPLETED'))
 THEN RAISE EXCEPTION 'SKILL_FIRST_UPDATE_OWNER_PREIMAGE_DRIFT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=c_id
 AND e.target_code='LF_JUDGE_UPDATER' AND e.target_type='SKILL' AND e.operation_code='CREACION_SKILL_LF'
 AND e.status='CONTROLLED_READ_ONLY_PASS' AND e.manifest->>'operation_closed'='true'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_path='skills/lf_judge_updater')
 OR (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id=c_id AND status='STEP_CLEAN_PASS')<>39
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=c_id AND step_id='close' AND status='STEP_CLEAN_PASS'
 AND evidence_payload#>>'{server_positive_acceptance,valid}'='true'
 AND evidence_payload#>>'{server_positive_acceptance,source_revision}'='gitblob:b1731f835e32dddfbe5d4481531e42e0127860bc')
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=c_id AND step_id='report_output' AND status='STEP_CLEAN_PASS'
 AND evidence_payload#>>'{report_generated,execution_id}'=c_id
 AND evidence_payload#>>'{report_generated,skill_code}'='LF_JUDGE_UPDATER'
 AND evidence_payload#>>'{report_generated,source_revision}'='gitblob:b1731f835e32dddfbe5d4481531e42e0127860bc')
 THEN RAISE EXCEPTION 'SKILL_FIRST_UPDATE_CREATION_NOT_VERIFIED'; END IF;
 acc:=public.lf_skill_creation_integral_acceptance_v1(c_id);
 IF acc->>'valid' IS DISTINCT FROM 'true' OR acc->>'source_revision' IS DISTINCT FROM 'gitblob:b1731f835e32dddfbe5d4481531e42e0127860bc'
 THEN RAISE EXCEPTION 'SKILL_FIRST_UPDATE_ACCEPTANCE_DRIFT'; END IF;
 SELECT evidence_payload INTO STRICT rb FROM public.lf_operation_execution_steps WHERE execution_id=c_id AND step_id='github_readback' AND status='STEP_CLEAN_PASS';
 IF rb->>'sha_match_status' IS DISTINCT FROM 'PASS'
 OR (SELECT count(*) FROM jsonb_array_elements(rb->'readback_files') f WHERE f->>'path'='skills/lf_judge_updater/README.md' AND f->>'file_sha'='31bbc41b863dc9ffdf07aeae788cdd367f2b3319')<>1
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=c_id AND step_id='creator_asset' AND status='STEP_CLEAN_PASS'
 AND evidence_payload#>>'{act0043_checked,operational_identity}'='ACT-0043'
 AND evidence_payload#>>'{act0043_checked,pack_path}'='skills/skill_creator/SKILL.md')
 THEN RAISE EXCEPTION 'SKILL_FIRST_UPDATE_SOURCE_PROOF_MISSING'; END IF;
 creator_proof:=jsonb_build_object('schema_version','LF_GOVERNED_SKILL_OWNER_V1','asset_code','ACT-0043',
 'root_path','skills/skill_creator','skill_blob_sha','8d95368e07608d6173feb1d1eafb66c6fa5a24ee',
 'readme_blob_sha','f1e27d68ad593ce48a4ff9fc0b5146cdbf830fa2',
 'source_kind','LEGACY_REGISTERED_CREATOR','source_pr',5184,'source_merge_sha','5db43a528108e3942f4bfd5cd547824a09143949',
 'registration_execution_id',tr,'owner_execution_id',tr);
 updater_proof:=jsonb_build_object('schema_version','LF_GOVERNED_SKILL_OWNER_V1','asset_code','LF_JUDGE_UPDATER',
 'root_path','skills/lf_judge_updater','skill_blob_sha','b1731f835e32dddfbe5d4481531e42e0127860bc',
 'readme_blob_sha','31bbc41b863dc9ffdf07aeae788cdd367f2b3319','source_kind','INTEGRAL_CREATION_READBACK',
 'creation_execution_id',c_id,'registration_execution_id',tr,'owner_execution_id',c_id);
 UPDATE public.lf_activos SET metadata=metadata||jsonb_build_object('governed_skill_owner_v1',creator_proof),updated_by_execution_id=tr
 WHERE codigo_activo='ACT-0043' AND archived_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'SKILL_FIRST_UPDATE_LEGACY_OWNER_MISSING'; END IF;
 INSERT INTO public.lf_activos(codigo_activo,nombre_canonico,tipo_activo,subtipo_activo,
 estado_documental,estado_operativo,nivel_control,runtime_estado,impacto_automatico,accion_migracion,version,ruta_esperada,url,owner_name,rol_arquitectura,
 source_spreadsheet_id,source_spreadsheet_title,source_sheet_name,source_row_number,migration_batch_id,raw_payload,metadata,created_by_execution_id,updated_by_execution_id)
 VALUES('LF_JUDGE_UPDATER','lf_judge_updater','SKILL','JUDGE_REPAIR',
 'CANDIDATO','READ_ONLY','CONTROLADO','CANDIDATE_READ_ONLY','BLOQUEADO','REGISTER_SKILL_CANDIDATE','v0.3',
 'skills/lf_judge_updater/SKILL.md','supabase://public/lf_activos/LF_JUDGE_UPDATER','LF_GOVERNANCE','Existing skill inventory registration only; no activation',
 'GITHUB_MAIN_CONTROLLED_ENTRY','LF_OPERATION_CONTROLLED_CANDIDATES','LF_JUDGE_UPDATER_INTEGRAL_CREATION',1,pg_catalog.gen_random_uuid(),
 jsonb_build_object('repository','cristhianlujan/claude-persona-lf-patch','creation_execution_id',c_id,'source_blob_sha1',updater_proof->>'skill_blob_sha','source_kind','GITHUB_MAIN','asset_registration_only',true),
 jsonb_build_object('governed_skill_owner_v1',updater_proof,'production_authorized',false,'automatic_promotion',false,'source_governance',jsonb_build_object('operational_authority','SUPABASE','operational_source_ref','supabase://public/lf_activos/LF_JUDGE_UPDATER')),
 tr,tr) RETURNING lf_activos.id INTO v_asset_id;
 IF NOT EXISTS(SELECT 1 FROM public.lf_activos a WHERE a.id=v_asset_id AND a.codigo_activo='LF_JUDGE_UPDATER' AND a.impacto_automatico='BLOQUEADO' AND a.metadata->'governed_skill_owner_v1'=updater_proof)
 THEN RAISE EXCEPTION 'SKILL_FIRST_UPDATE_INVENTORY_READBACK'; END IF;

 -- The historical verified-owner lane remains unchanged. The initial fallback
 -- is available only for the exact immutable source pair registered above.
 SELECT pg_get_functiondef(opener),proacl INTO STRICT source,acl FROM pg_proc WHERE oid=opener;
 patched:=replace(source,$old$  IF v_hist_count<1 OR v_root_count<>1 OR v_canonical_root IS DISTINCT FROM v_root
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_CANONICAL_OWNER_NOT_VERIFIED'; END IF;$old$,$new$  IF v_hist_count=0 AND v_root_count=0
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
  IF v_owner_execution IS NULL THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_CANONICAL_OWNER_NOT_VERIFIED'; END IF;$new$);
 IF patched=source THEN RAISE EXCEPTION 'SKILL_FIRST_UPDATE_OPENER_ANCHOR'; END IF;
 EXECUTE patched;
 IF pg_get_functiondef(opener) IS DISTINCT FROM patched OR (SELECT proacl FROM pg_proc WHERE oid=opener) IS DISTINCT FROM acl
 THEN RAISE EXCEPTION 'SKILL_FIRST_UPDATE_OPENER_READBACK'; END IF;

 SELECT pg_get_functiondef(stepfn),proacl INTO STRICT source,acl FROM pg_proc WHERE oid=stepfn;
 patched:=replace(source,$old$AND target_type='SKILL' AND target_code='ACT-0045'$old$,$new$AND target_type='SKILL' AND (target_code='ACT-0045' OR
       (target_code='ACT-0043' AND target_path='skills/skill_creator/SKILL.md') OR
       (target_code='LF_JUDGE_UPDATER' AND target_path='skills/lf_judge_updater/SKILL.md'))$new$);
 patched:=replace(patched,$old$OR v_child.target_path NOT LIKE 'skills/profile_creator/%'$old$,$new$OR NOT ((v_child.target_code='ACT-0045' AND v_child.target_path LIKE 'skills/profile_creator/%')
       OR (v_child.target_code='ACT-0043' AND v_child.target_path='skills/skill_creator/SKILL.md')
       OR (v_child.target_code='LF_JUDGE_UPDATER' AND v_child.target_path='skills/lf_judge_updater/SKILL.md'))$new$);
 patched:=replace(patched,$old$OR p_evidence->>'skill_identity' IS DISTINCT FROM 'PROFILE_CREATOR'$old$,$new$OR p_evidence->>'skill_identity' IS DISTINCT FROM
         (CASE v_child.target_code WHEN 'ACT-0045' THEN 'PROFILE_CREATOR'
         WHEN 'ACT-0043' THEN 'SKILL_CREATOR' WHEN 'LF_JUDGE_UPDATER' THEN 'LF_JUDGE_UPDATER' END)$new$);
 IF patched=source OR position('SKILL_CREATOR' in patched)=0 OR position('skills/lf_judge_updater/SKILL.md' in patched)=0
 THEN RAISE EXCEPTION 'SKILL_FIRST_UPDATE_STEP_ANCHOR'; END IF;
 EXECUTE patched;
 IF pg_get_functiondef(stepfn) IS DISTINCT FROM patched OR (SELECT proacl FROM pg_proc WHERE oid=stepfn) IS DISTINCT FROM acl
 THEN RAISE EXCEPTION 'SKILL_FIRST_UPDATE_STEP_READBACK'; END IF;
 RAISE NOTICE 'SKILL_FIRST_UPDATE_OWNER_BOOTSTRAP_PASS';
END $owner$;
COMMIT;
