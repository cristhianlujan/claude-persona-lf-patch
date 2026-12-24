-- Regresión de lf_profile_reviewed_execution_evidence_v1. Se corre después de la migración y revierte todo.
\set ON_ERROR_STOP on
BEGIN;
SET LOCAL session_replication_role=replica;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest)
SELECT 'EXEC-PROFILE-GATE2-'||repeat(k,24),op,'PERFIL','PERFIL-'||k,st,m::jsonb FROM (VALUES
 ('A','EJECUCION_PERFIL_LF','IN_PROGRESS','{"router_profile_handoff":{"literal_request":"Revisar EXEC-PROFILE-GATE2-BBBBBBBBBBBBBBBBBBBBBBBB, EXEC-PROFILE-GATE2-CCCCCCCCCCCCCCCCCCCCCCCC, EXEC-PROFILE-GATE2-EEEEEEEEEEEEEEEEEEEEEEEE y EXEC-PROFILE-GATE2-AAAAAAAAAAAAAAAAAAAAAAAA"}}'),
 ('B','EJECUCION_PERFIL_LF','COMPLETED','{}'),('C','EJECUCION_PERFIL_LF','IN_PROGRESS','{}'),
 ('D','EJECUCION_PERFIL_LF','COMPLETED','{}'),('E','ACTUALIZACION_PERFIL_LF','COMPLETED','{}'),
 ('F','EJECUCION_PERFIL_LF','COMPLETED','{}')) v(k,op,st,m);
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload)
SELECT 'EXEC-PROFILE-GATE2-'||repeat(k,24),o,'step'||o,
 CASE WHEN k='D' AND o=70 THEN 'FAIL' ELSE 'STEP_PASS_WITH_EVIDENCE' END,
 jsonb_build_object('raw_output_sha256',repeat('8c',32),'output_contract_result','PASS','blocking_codes','[]'::jsonb,
  'profile_output','{"status":"READY_FOR_REVIEW","texto":"privado"}'::jsonb,
  'semantic_judge_result',jsonb_build_object('candidate_sha256',repeat('8c',32),'verdict','PASS_REVIEWED_CURRENT_CONTEXT','review_mode','CURRENT_CONTEXT_REVIEW'))
FROM unnest(ARRAY['A','B','C','D','E','F']) k, unnest(ARRAY[40,50,60,70]) o;
DO $$
DECLARE r jsonb:=private.lf_profile_reviewed_execution_evidence_v1('EXEC-PROFILE-GATE2-'||repeat('A',24),
 jsonb_build_object('resolved_scope',jsonb_build_object('source_execution_id','EXEC-PROFILE-GATE2-'||repeat('D',24))));
 p text:='supabase://public.lf_operation_execution_steps/EXEC-PROFILE-GATE2-'; keys text[];
BEGIN
 SELECT array_agg(right(k,28) ORDER BY k) INTO keys FROM jsonb_object_keys(r) k;
 -- Nombradas y cerradas: B (texto) y D (alcance, sin su paso 70 fallido). Fuera: abierta, otra operación, propia y no nombrada.
 ASSERT (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(r) k)=
  ARRAY[p||repeat('B',24)||'#50',p||repeat('B',24)||'#60',p||repeat('B',24)||'#70',p||repeat('D',24)||'#50',p||repeat('D',24)||'#60'],keys::text;
 ASSERT r#>>ARRAY[p||repeat('B',24)||'#70','verdict']='PASS_REVIEWED_CURRENT_CONTEXT';
 ASSERT r#>>ARRAY[p||repeat('B',24)||'#60','output_contract_result']='PASS';
 ASSERT (SELECT bool_and(v->>'candidate_sha256'=repeat('8c',32)) FROM jsonb_each(r) x(k,v));
 ASSERT position('privado' in r::text)=0,'No copia el contenido del resultado revisado';
 ASSERT private.lf_profile_reviewed_execution_evidence_v1('NO-EXISTE','{}')='{}'::jsonb;
 ASSERT pg_get_functiondef('public.lf_profile_native_bridge_prepare_v1'::regproc) NOT LIKE '%INDEPENDENT_CONTEXT_REQUIRED%';
 ASSERT NOT has_function_privilege('anon','private.lf_profile_reviewed_execution_evidence_v1(text,jsonb)','EXECUTE');
 RAISE NOTICE 'REVIEWED_EXECUTION_EVIDENCE_PASS';
END $$;
ROLLBACK;
