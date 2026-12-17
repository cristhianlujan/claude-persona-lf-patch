-- #5399 / #5401: repeat updates of governed skills must resolve the historical
-- repository root, not confuse it with the exact file updated in that run.
-- Train-only. No changes to grants, owner metadata, receipts, or judge behavior.
BEGIN;
DO $patch$
DECLARE
 tr text; n int; source text; patched text; acl aclitem[];
 opener constant regprocedure := 'public.lf_skill_o_skill_update_v1(text,jsonb,text,text,text)'::regprocedure;
 old_a constant text := 'SELECT e.execution_id,e.target_path';
 new_a constant text := 'SELECT e.execution_id,sr.evidence_payload->>''repo_path'' AS target_path';
 old_b constant text := 'AND sr.evidence_payload->>''repo_path''=e.target_path';
 new_b constant text := $replacement$AND e.target_repo=v_repo
      AND sr.evidence_payload->>'repo_path' ~ '^skills/[a-z0-9_-]+$'
      AND e.target_path ~ '^skills/[a-z0-9_-]+(/[A-Za-z0-9_.-]+)*$'
      AND position('..' in e.target_path)=0
      AND (e.target_path=sr.evidence_payload->>'repo_path'
        OR starts_with(e.target_path,(sr.evidence_payload->>'repo_path')||'/'))$replacement$;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_skill_update_owner_root_normalization_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'SKILL_OWNER_ROOT_TRAIN_REQUIRED'; END IF;
 SELECT pg_get_functiondef(opener),proacl INTO STRICT source,acl FROM pg_proc WHERE oid=opener;
 IF md5(source) IS DISTINCT FROM 'ea45db3ef56ddd529d32b4291f604810'
 THEN RAISE EXCEPTION 'SKILL_OWNER_ROOT_PREIMAGE_DRIFT'; END IF;
 IF (length(source)-length(replace(source,old_a,'')))/length(old_a)<>1
 OR (length(source)-length(replace(source,old_b,'')))/length(old_b)<>1
 THEN RAISE EXCEPTION 'SKILL_OWNER_ROOT_ANCHOR_MISMATCH'; END IF;
 -- Check the same predicate used by the replacement against valid and invalid paths.
 IF EXISTS (
 SELECT 1 FROM (VALUES
 ('skills/lf_judge_updater','skills/lf_judge_updater',true),
 ('skills/lf_judge_updater','skills/lf_judge_updater/SKILL.md',true),
 ('skills/profile_creator','skills/profile_creator/validators/check.py',true),
 ('skills/lf_judge_updater','skills/lf_judge_updater_other/SKILL.md',false),
 ('skills/lf_judge_updater','skills/lfXjudge_updater/SKILL.md',false),
 ('skills/lf_judge_updater','skills/lf_judge_updater/../other/SKILL.md',false),
 ('skills/lf_judge_updater','skills/lf_judge_updater//SKILL.md',false),
 ('skills/lf_judge_updater/SKILL.md','skills/lf_judge_updater/SKILL.md',false),
 ('skills/lf_judge_updater','skills/other/SKILL.md',false)
 ) AS cases(root_path,actual_path,expected)
 WHERE (root_path ~ '^skills/[a-z0-9_-]+$'
  AND actual_path ~ '^skills/[a-z0-9_-]+(/[A-Za-z0-9_.-]+)*$'
  AND position('..' in actual_path)=0
  AND (actual_path=root_path OR starts_with(actual_path,root_path||'/'))) IS DISTINCT FROM expected
 ) THEN RAISE EXCEPTION 'SKILL_OWNER_ROOT_PATH_REGRESSION'; END IF;
 patched:=replace(replace(source,old_a,new_a),old_b,new_b);
 EXECUTE patched;
 IF pg_get_functiondef(opener) IS DISTINCT FROM patched
 OR (SELECT proacl FROM pg_proc WHERE oid=opener) IS DISTINCT FROM acl
 THEN RAISE EXCEPTION 'SKILL_OWNER_ROOT_READBACK_MISMATCH'; END IF;
 RAISE NOTICE 'SKILL_OWNER_ROOT_NORMALIZATION_PASS';
END $patch$;
COMMIT;
