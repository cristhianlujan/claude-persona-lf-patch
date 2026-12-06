-- Runs only inside pinned SC07 isolated PG17 replay, after its existing trusted-child test.
-- Router, reservation and OIDC trust fixture boundaries are inherited, not live proof.
DO $baseline$
DECLARE inp jsonb; result jsonb;
BEGIN
 inp:=jsonb_build_object('target_code','ACT-0045','target_path','skills/profile_creator/SKILL.md','_trusted',jsonb_build_object('main_sha',repeat('a',40),'target_blob_sha',repeat('b',40),'caller',jsonb_build_object('method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1','repository','cristhianlujan/claude-persona-lf-patch','run_id','1234567890','workflow_sha',repeat('d',40),'workflow_ref','cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main'),'github_owner',jsonb_build_object('asset_code','ACT-0045','root_path','skills/profile_creator','readme_path','skills/profile_creator/README.md','readme_blob_sha',repeat('e',40),'main_sha',repeat('a',40))));
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest,request_sha256)
 SELECT 'FIXTURE-UPDATE-OLD-CANONICAL',operation_code,target_type,target_code,status,
 manifest||'{"no_promotion":false,"promotion_allowed":false}'::jsonb,request_sha256
 FROM public.lf_operation_execution WHERE execution_id='FIXTURE-REPARADOR-TRUSTED';
 result:=public.lf_skill_invoke_v1('SKILL_UPDATE_APPLY','FIXTURE-UPDATE-OLD-CANONICAL',inp);
 IF result->>'blocking_code' IS DISTINCT FROM 'SKILL_UPDATE_CHILD_PARENT_NOT_AUTHORIZED' THEN
  RAISE EXCEPTION 'BASELINE_NOT_REPRODUCED %',result;
 END IF;
 RAISE NOTICE 'PASS LF5082_OLD_PARENT_BLOCK_REPRODUCED';
END $baseline$;

-- Exact Train-shaped receipt, synthetic and restricted to rollback fixture.
INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_type,target_code,target_repo,target_path,manifest)
SELECT e,'ACTUALIZACION_DB_LF','IN_PROGRESS','MIGRATION',c,'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||c||'.sql',
 jsonb_build_object('producer','lf-migration-merge-train','pr',0,'train_run_id','1','router_authority_receipt',jsonb_build_object('schema_version','LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1','producer_ref','public.lf_router_operation_catalog_match_v1','router','ACT-0001','operation_code','ACTUALIZACION_DB_LF','action_code','UPDATE','execution_id',e,'target_repo','cristhianlujan/claude-persona-lf-patch','target_code',c,'target_type','MIGRATION','target_path','supabase/migrations/'||c||'.sql','route_eligibility_only',true,'fingerprint_sha256',repeat('a',64)))
FROM (SELECT :'update_migration_code' c,concat('EXEC-DB-TRAIN-PR0-',left(:'update_migration_code',14),'-R1') e) f;
\i :update_migration_path

DO $verify$
DECLARE inp jsonb; result jsonb; replay jsonb; child text; p text; r record; base jsonb;
BEGIN
 inp:=jsonb_build_object('target_code','ACT-0045','target_path','skills/profile_creator/SKILL.md','_trusted',jsonb_build_object('main_sha',repeat('a',40),'target_blob_sha',repeat('b',40),'caller',jsonb_build_object('method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1','repository','cristhianlujan/claude-persona-lf-patch','run_id','1234567890','workflow_sha',repeat('d',40),'workflow_ref','cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main'),'github_owner',jsonb_build_object('asset_code','ACT-0045','root_path','skills/profile_creator','readme_path','skills/profile_creator/README.md','readme_blob_sha',repeat('e',40),'main_sha',repeat('a',40))));
 SELECT manifest INTO STRICT base FROM public.lf_operation_execution WHERE execution_id='FIXTURE-REPARADOR-TRUSTED';
 FOR r IN SELECT * FROM (VALUES
 ('canonical_false', '{"no_promotion":false,"promotion_allowed":false}'::jsonb,true),
 ('legacy_true','{"no_promotion":true}'::jsonb,true),
 ('canonical_true_legacy_true','{"no_promotion":true,"promotion_allowed":true}'::jsonb,false),
 ('missing_both','{}'::jsonb,false),
 ('legacy_false','{"no_promotion":false}'::jsonb,false),
 ('null_permission','{"no_promotion":true,"promotion_allowed":null}'::jsonb,false),
 ('string_permission','{"no_promotion":true,"promotion_allowed":"false"}'::jsonb,false),
 ('invalid_permission','{"promotion_allowed":{}}'::jsonb,false),
 ('write_allowed','{"promotion_allowed":false,"no_write":false}'::jsonb,false),
 ('not_readonly','{"promotion_allowed":false,"read_only":false}'::jsonb,false)
 ) x(label,patch,expected)
 LOOP
  p:='FIXTURE-UPDATE-'||r.label;
  INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest,request_sha256)
  VALUES(p,'EJECUCION_PERFIL_LF','PERFIL','PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','IN_PROGRESS',(base-'no_promotion'-'promotion_allowed')||r.patch,repeat('a',64));
  result:=public.lf_skill_invoke_v1('SKILL_UPDATE_APPLY',p,inp); child:=result->>'child_execution_id';
  IF r.expected THEN
   IF result->>'status' IS DISTINCT FROM 'COMPLETED' OR child IS NULL
    OR (SELECT count(*) FROM public.lf_operation_execution WHERE created_by_execution_id=p AND operation_code='ACTUALIZACION_SKILL_LF' AND status='IN_PROGRESS' AND manifest->>'github_write_executed'='false' AND manifest->>'runtime_write_executed'='false')<>1
    OR (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id=child AND step_id='init_execution' AND status='STEP_PASS_WITH_EVIDENCE')<>1
    OR (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id=child)<>1
   THEN RAISE EXCEPTION 'LF5082_POSITIVE_FAILED % %',r.label,result; END IF;
   replay:=public.lf_skill_invoke_v1('SKILL_UPDATE_APPLY',p,inp);
   IF replay->>'child_execution_id' IS DISTINCT FROM child OR replay->>'replay' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'LF5082_REPLAY_FAILED % %',r.label,replay; END IF;
  ELSE
   IF result->>'blocking_code' IS DISTINCT FROM 'SKILL_UPDATE_CHILD_PARENT_NOT_AUTHORIZED'
    OR EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE created_by_execution_id=p)
   THEN RAISE EXCEPTION 'LF5082_NEGATIVE_FAILED % %',r.label,result; END IF;
  END IF;
  RAISE NOTICE 'PASS LF5082_UPDATE_PARENT_CASE %',r.label;
 END LOOP;
END $verify$;
