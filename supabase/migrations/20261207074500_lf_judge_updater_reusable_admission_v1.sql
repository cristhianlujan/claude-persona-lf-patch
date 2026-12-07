-- #5226: reusable J18 candidate admission. No judge mutation, promotion, or new authority.
BEGIN;
DO $repair$
DECLARE source text; patched text; acl aclitem[]; tr text; n int;
 fn constant regprocedure:='public.lf_skill_h_lf_judge_updater_v1(jsonb)'::regprocedure;
BEGIN
 SELECT count(*),min(execution_id) INTO n,tr FROM public.lf_operation_execution
 WHERE operation_code='ACTUALIZACION_DB_LF' AND target_type='MIGRATION' AND status='IN_PROGRESS'
 AND target_repo='cristhianlujan/claude-persona-lf-patch' AND target_code~'^[0-9]{14}_lf_judge_updater_reusable_admission_v1$'
 AND target_path='supabase/migrations/'||target_code||'.sql'
 AND manifest->>'producer'='lf-migration-merge-train'
 AND execution_id=concat('EXEC-DB-TRAIN-PR',manifest->>'pr','-',left(target_code,14),'-R',manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->'valid' IS DISTINCT FROM 'true'::jsonb
 THEN RAISE EXCEPTION 'J18_REUSABLE_TRAIN_REQUIRED'; END IF;
 SELECT pg_get_functiondef(fn),proacl INTO STRICT source,acl FROM pg_proc WHERE oid=fn;
 IF md5(source) IS DISTINCT FROM '74b19cb784a98672ccc1b100be202b14' THEN RAISE EXCEPTION 'J18_REUSABLE_HANDLER_DRIFT'; END IF;
 patched:=source;
 patched:=replace(patched,$old$p_input->>'execution_id' IS DISTINCT FROM 'EXEC-PROFILE-GATE2-07FFAD080D384B8065B55A21'$old$,$new$coalesce(p_input->>'execution_id','') !~ '^EXEC-PROFILE-GATE2-[A-Za-z0-9]{8,64}$'$new$);
 patched:=replace(patched,$old$OR e.request_sha256 IS DISTINCT FROM '7a8b2ff1f9131abdf8dc4ca83b1101f4a1cd9e9d9d3269b720d1738f0cfff46a'$old$,$new$OR e.request_sha256 IS DISTINCT FROM h->>'request_sha256'
 OR coalesce(e.manifest->>'executor_mode','') NOT IN ('GPT_NATIVE','CLAUDE_NATIVE')
 OR public.lf_router_profile_execution_handoff_validate_v1(h,h->>'literal_request',e.target_code)->'valid' IS DISTINCT FROM 'true'::jsonb
 OR NOT coalesce(((h#>>'{scope,target_type}'='COMPONENTE' AND h#>>'{scope,target_hint}'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1') OR (h#>>'{scope,target_type}'='SKILL' AND h#>>'{scope,target_hint}' IN ('JUDGE_UPDATER_LF','LF_JUDGE_UPDATER') AND EXISTS(SELECT 1 FROM public.lf_operation_execution ch WHERE ch.created_by_execution_id=e.execution_id AND ch.operation_code='CREACION_SKILL_LF' AND ch.target_code='LF_JUDGE_UPDATER' AND ch.request_sha256=e.request_sha256 AND ch.status IN ('IN_PROGRESS','CONTROLLED_READ_ONLY_PASS','COMPLETED')))),false)$new$);
 patched:=replace(patched,$old$source_revision='gitblob:b1731f835e32dddfbe5d4481531e42e0127860bc'$old$,$new$source_revision='gitblob:'||(p_input->>'skill_source_blob') AND source_ref='github://cristhianlujan/claude-persona-lf-patch/skills/lf_judge_updater/SKILL.md'$new$);
 patched:=replace(patched,$old$coalesce((p_input->>'skill_source_blob'='b1731f835e32dddfbe5d4481531e42e0127860bc'),false)$old$,$new$coalesce((p_input->>'skill_source_blob' ~ '^[0-9a-f]{40}$'),false)$new$);
 patched:=replace(patched,$old$'skill_source_revision','gitblob:b1731f835e32dddfbe5d4481531e42e0127860bc'$old$,$new$'skill_source_revision','gitblob:'||(p_input->>'skill_source_blob')$new$);
 IF patched=source OR position('EXEC-PROFILE-GATE2-07FFAD080D384B8065B55A21' in patched)>0
 OR position('7a8b2ff1f9131abdf8dc4ca83b1101f4a1cd9e9d9d3269b720d1738f0cfff46a' in patched)>0
 THEN RAISE EXCEPTION 'J18_REUSABLE_ANCHOR_FAILURE'; END IF;
 EXECUTE patched;
 IF pg_get_functiondef(fn) IS DISTINCT FROM patched OR (SELECT proacl FROM pg_proc WHERE oid=fn) IS DISTINCT FROM acl
 THEN RAISE EXCEPTION 'J18_REUSABLE_HANDLER_READBACK'; END IF;
 RAISE NOTICE 'J18_REUSABLE_ADMISSION_PATCHED';
END $repair$;
COMMIT;
