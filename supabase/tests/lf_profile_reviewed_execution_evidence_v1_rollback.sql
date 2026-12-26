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

-- Same parent, no IDs in the literal request and no skill receipts. A clean
-- Step45 event admits an exact completed deliverable by its pinned RAW hash.
DO $regression$
DECLARE
 owner text:='EXEC-PROFILE-GATE2-'||repeat('A',24);
 good text:='EXEC-PROFILE-GATE2-'||repeat('F',24);
 bad text:='EXEC-PROFILE-GATE2-'||repeat('B',24);
 foreign_id text:='EXEC-PROFILE-GATE2-'||repeat('D',24);
 p text:='supabase://public.lf_operation_execution_steps/';
 ownref text:='supabase://public.lf_operation_execution/'||owner||'#manifest';
 ev bigint; cap jsonb; digest text; r jsonb;
BEGIN
 UPDATE public.lf_operation_execution SET manifest='{"read_only":true,"no_write":true,"router_profile_handoff":{"literal_request":"Review the admitted design","business":"SALY","scope":{"target_type":"DESIGN_SYSTEM"},"effect_authority":false}}'::jsonb WHERE execution_id=owner;
 UPDATE public.lf_operation_execution SET manifest='{"router_profile_handoff":{"business":"SALY"}}'::jsonb WHERE execution_id IN (good,bad);
 UPDATE public.lf_operation_execution SET manifest='{"router_profile_handoff":{"business":"LF"}}'::jsonb WHERE execution_id=foreign_id;
 UPDATE public.lf_operation_execution_steps
   SET evidence_payload=jsonb_build_object('server_validated',true,'scope_authority_packet',jsonb_build_object('source_refs',jsonb_build_array(ownref)))
   WHERE execution_id=owner AND step_order=40;
 cap:=jsonb_build_object('execution_id',owner,'status','READY','target',jsonb_build_object('target_code','PERFIL-A'),
  'business_context',jsonb_build_object('business','SALY','deliverables',jsonb_build_array(
    jsonb_build_object('execution_id',good,'profile','PERFIL-F','kind','DESIGN_SYSTEM','output_sha256',repeat('8c',32)),
    jsonb_build_object('execution_id',bad,'profile','PERFIL-B','kind','DESIGN_SYSTEM','output_sha256',repeat('2a',32)),
    jsonb_build_object('execution_id',foreign_id,'profile','PERFIL-D','kind','DESIGN_SYSTEM','output_sha256',repeat('8c',32)),
    jsonb_build_object('execution_id','EXEC-PROFILE-GATE2-'||repeat('C',24),'profile','PERFIL-C','kind','DESIGN_SYSTEM','output_sha256',repeat('8c',32)))),
  'ekb_controles',jsonb_build_array(jsonb_build_object('codigo','GOV-010')),
  'lazy_refs',jsonb_build_object('ekb','supabase://public.lf_error_knowledge/{codigo}'));
 digest:='sha256:'||encode(sha256(convert_to(cap::text,'UTF8')),'hex');
 INSERT INTO public.lf_eventos(evento_tipo,entidad_tipo,entidad_codigo,descripcion,origen,payload,created_by_execution_id)
 VALUES ('SESION_INICIO','ACTIVO','ACT-0001','synthetic admitted context regression','DB_FUNCTION',
   jsonb_build_object('execution_id',owner,'context_receipt',cap),owner) RETURNING id INTO ev;
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload)
 VALUES (owner,45,'context_admission','STEP_PASS_WITH_EVIDENCE',jsonb_build_object(
   'server_validated',true,'context_event_id',ev,'context_receipt_ref','supabase://public.lf_eventos/'||ev||'#context_receipt',
   'context_receipt_digest',digest,'context_capsule',cap));
 r:=private.lf_profile_reviewed_execution_evidence_v1(owner,'{}');
 ASSERT r ? (p||good||'#50') AND r ? (p||good||'#60') AND r ? (p||good||'#70'),'Admitted deliverable was not propagated';
 ASSERT NOT r ? (p||bad||'#50'),'Mismatched output hash accepted';
 ASSERT NOT r ? (p||foreign_id||'#50'),'Cross-business context accepted';
 ASSERT NOT r ? (p||'EXEC-PROFILE-GATE2-'||repeat('C',24)||'#50'),'Open upstream execution accepted';
 ASSERT r ? ownref,'Bound own manifest missing';
 ASSERT r ? ('supabase://public.lf_eventos/'||ev||'#context_receipt'),'Verified Step45 receipt missing';
 IF EXISTS (SELECT 1 FROM public.lf_error_knowledge WHERE codigo='GOV-010' AND upper(estado) IN ('ACTIVO','ACTIVE','ABIERTO','OPEN')) THEN
   ASSERT r ? 'supabase://public.lf_error_knowledge/GOV-010','Admitted EKB missing';
 END IF;
 ASSERT NOT r ? 'supabase://public.lf_error_knowledge/AUD-038','Unbound EKB accepted';
 UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_set(evidence_payload,'{context_receipt_digest}',to_jsonb('sha256:wrong'::text))
 WHERE execution_id=owner AND step_order=45;
 ASSERT private.lf_profile_reviewed_execution_evidence_v1(owner,'{}')='{}'::jsonb,'Tampered context accepted';
 RAISE NOTICE 'ADMITTED_PROFILE_EVIDENCE_PASS';
END $regression$;

ROLLBACK;
