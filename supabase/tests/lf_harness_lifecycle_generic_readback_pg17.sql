-- Disposable PG17 proof for Macrolote 1b: component readback of a creation admitted by the generic lifecycle.
-- Reuses the Macrolote 1 proof (-v migration=<1>) as fixture, stubs the readback's own dependencies with the production
-- preimage shape, then applies 1b exactly as committed (-v migration_readback=<1b>).
\i supabase/tests/lf_harness_lifecycle_generic_pg17.sql
CREATE TABLE public.qual(rev text PRIMARY KEY);
CREATE FUNCTION public.lf_qualification_current_v1(t text,c text,r text) RETURNS boolean LANGUAGE sql STABLE AS
 $$ SELECT t='OPERATION' AND c='CREACION_PERFIL_LF' AND EXISTS(SELECT 1 FROM public.qual WHERE rev=r) $$;
CREATE FUNCTION public.lf_profile_continuity_qualification_read_v1(e text,r text) RETURNS boolean LANGUAGE sql STABLE AS
 $$ SELECT EXISTS(SELECT 1 FROM public.lf_operation_execution x WHERE x.execution_id=e AND x.manifest#>>'{creator_continuity_binding,operation_revision_sha256}'=r) $$;
CREATE FUNCTION private.lf_component_readback_projection_v1(q jsonb) RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT '{"projected":true}'::jsonb $$;
-- Preimage shape: binding-only scope (as deployed before 1b).
CREATE FUNCTION public.lf_component_readback_v1(p_authority_execution_id text,p_caller jsonb,p_query jsonb) RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT CASE WHEN public.lf_profile_continuity_qualification_read_v1(p_authority_execution_id,
   (SELECT manifest#>>'{creator_continuity_binding,operation_revision_sha256}' FROM public.lf_operation_execution WHERE execution_id=p_authority_execution_id))
 THEN '{"outcome":"COMPONENT_READBACK_READY"}'::jsonb ELSE '{"outcome":"BLOCKED","code":"READBACK_SCOPE_REQUIRED"}'::jsonb END
 /* creator_continuity_binding */ $$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
SELECT 'EXEC-DB-TRAIN-PR2-'||left(:'migration_readback_code',14)||'-R9','ACTUALIZACION_DB_LF','MIGRATION',:'migration_readback_code',
 'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'migration_readback_code'||'.sql','IN_PROGRESS',
 jsonb_build_object('producer','lf-migration-merge-train','pr','2','train_run_id','9');
UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE execution_id LIKE 'EXEC-DB-TRAIN-PR1-%';

\i :migration_readback

DO $t$
DECLARE r jsonb; wf text := 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main';
 caller jsonb; q jsonb := '{"mode":"PINNED","execution_id":"EXEC-CREATE","keys":[{"type":"OPERATION","code":"CREACION_PERFIL_LF"}],"checks":[],"comparisons":[],"include":["PINNED_REVISION"],"page":{"after":[],"size":"20"}}';
BEGIN
 caller := jsonb_build_object('repository','cristhianlujan/claude-persona-lf-patch','method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1',
  'workflow_ref',wf,'run_id','12345','workflow_sha',repeat('a',40));
 INSERT INTO public.rev VALUES ('CREACION_PERFIL_LF',repeat('7',64));
 INSERT INTO public.lf_operation_steps VALUES ('CREACION_PERFIL_LF',0,'init_execution',true,true,0),('CREACION_PERFIL_LF',10,'intake',true,true,10);
 INSERT INTO public.lf_operation_step_contracts VALUES ('CREACION_PERFIL_LF','init_execution',0,'ACTIVE','{}'),('CREACION_PERFIL_LF','intake',10,'ACTIVE','{"v":1}');
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest) VALUES
  ('EXEC-CREATE','CREACION_PERFIL_LF','PERFIL','PERFIL-NUEVO-LF','cristhianlujan/claude-persona-lf-patch','profiles/nuevo_lf','IN_PROGRESS',
   jsonb_build_object('governed_caller_method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1','caller_repository','cristhianlujan/claude-persona-lf-patch',
    'caller_workflow_ref',wf,'production_authorized',false,'runtime_enabled',false,'promotion_authorized',false,'github_write_executed',false));
 INSERT INTO public.lf_operation_execution_steps VALUES ('EXEC-CREATE',0,'init_execution','STEP_CLEAN_PASS','r','{}');
 -- Not admitted yet: no pin, no scope.
 r := public.lf_component_readback_v1('EXEC-CREATE',caller,q); PERFORM pg_temp.ok(r->>'code'='READBACK_SCOPE_REQUIRED','before admit '||r::text);
 PERFORM public.lf_execution_admit_v1('EXEC-CREATE');
 -- Admitted but revision not qualified: proof only.
 r := public.lf_component_readback_v1('EXEC-CREATE',caller,q);
 PERFORM pg_temp.ok(r->>'outcome'='COMPONENT_READBACK_PROOF' AND r->>'revision_sha256'=repeat('7',64),'unqualified '||r::text);
 INSERT INTO public.qual VALUES (repeat('7',64));
 r := public.lf_component_readback_v1('EXEC-CREATE',caller,q);
 PERFORM pg_temp.ok(r->>'outcome'='COMPONENT_READBACK_READY' AND (r->>'qualification_valid')::boolean AND r#>>'{projection,projected}'='true','ready '||r::text);
 -- Wrong caller workflow / method / repository: no scope.
 r := public.lf_component_readback_v1('EXEC-CREATE',caller||'{"workflow_ref":"other/x.yml@refs/heads/main"}',q); PERFORM pg_temp.ok(r->>'code'='READBACK_SCOPE_REQUIRED','workflow');
 r := public.lf_component_readback_v1('EXEC-CREATE',caller||'{"method":"OTHER"}',q); PERFORM pg_temp.ok(r->>'code'='READBACK_SCOPE_REQUIRED','method');
 -- Incompatible drift (pending step contract changed) → successor required → not qualified.
 UPDATE public.rev SET sha=repeat('6',64) WHERE op='CREACION_PERFIL_LF';
 UPDATE public.lf_operation_step_contracts SET pass_condition='{"v":2}' WHERE operation_code='CREACION_PERFIL_LF' AND step_id='intake';
 r := public.lf_component_readback_v1('EXEC-CREATE',caller,q); PERFORM pg_temp.ok(r->>'outcome'='COMPONENT_READBACK_PROOF','successor drift '||r::text);
 UPDATE public.lf_operation_step_contracts SET pass_condition='{"v":1}' WHERE operation_code='CREACION_PERFIL_LF' AND step_id='intake';
 UPDATE public.rev SET sha=repeat('7',64) WHERE op='CREACION_PERFIL_LF';
 -- Effect authority present → not qualified.
 UPDATE public.lf_operation_execution SET manifest=manifest||'{"promotion_authorized":true}' WHERE execution_id='EXEC-CREATE';
 r := public.lf_component_readback_v1('EXEC-CREATE',caller,q); PERFORM pg_temp.ok(r->>'outcome'='COMPONENT_READBACK_PROOF','effect authority');
 UPDATE public.lf_operation_execution SET manifest=manifest||'{"promotion_authorized":false}' WHERE execution_id='EXEC-CREATE';
 -- Binding route unchanged: an execution with a binding is judged by the binding qualification only.
 UPDATE public.lf_operation_execution SET manifest=manifest||jsonb_build_object('creator_continuity_binding',jsonb_build_object('caller_method',caller->>'method',
  'workflow_ref',wf,'scope','PREWRITE_EVIDENCE_ONLY','operation_revision_sha256',repeat('8',64))) WHERE execution_id='EXEC-CREATE';
 r := public.lf_component_readback_v1('EXEC-CREATE',caller,q);
 PERFORM pg_temp.ok(r->>'outcome'='COMPONENT_READBACK_READY' AND r->>'revision_sha256'=repeat('8',64),'binding route '||r::text);
 PERFORM pg_temp.ok(NOT has_function_privilege('anon','public.lf_component_readback_v1(text,jsonb,jsonb)','EXECUTE')
  AND has_function_privilege('service_role','public.lf_component_readback_v1(text,jsonb,jsonb)','EXECUTE')
  AND NOT has_function_privilege('anon','private.lf_lifecycle_creator_generic_qualified_v1(text,text,jsonb)','EXECUTE'),'grants');
END $t$;
\echo LF_HARNESS_LIFECYCLE_GENERIC_READBACK_PG17_PASS
