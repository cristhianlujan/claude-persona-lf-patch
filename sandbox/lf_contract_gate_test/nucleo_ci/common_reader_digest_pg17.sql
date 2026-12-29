-- Reduced fixture: only the columns that the three readers use.
CREATE SCHEMA private; CREATE SCHEMA lf_ops; CREATE SCHEMA saly;
DO $$ DECLARE r text; BEGIN FOREACH r IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=r) THEN EXECUTE 'CREATE ROLE '||r||' NOLOGIN'; END IF;
END LOOP; END $$;
CREATE TABLE saly.nucleo_regla_versiones(regla text,version integer,estado text,titulo text,descripcion text,hash text,vigente_hasta timestamptz);
CREATE TABLE lf_ops.nucleo_regla_versiones(LIKE saly.nucleo_regla_versiones);
CREATE TABLE public.lf_operation_execution(execution_id text PRIMARY KEY,target_code text,operation_code text,status text,manifest jsonb);
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_order integer,status text,evidence_payload jsonb);
CREATE TABLE public.lf_eventos(id bigint,created_by_execution_id text,payload jsonb);
CREATE TABLE public.lf_policy_versions(policy_code text,policy_version text,policy_sha text,policy_payload jsonb);
CREATE TABLE private.lf_evidence_resolver_registry_v1(resolver_id text,provider text,trust_level text,active boolean);
CREATE TABLE public.lf_error_knowledge(codigo text,estado text,titulo text,prevencion text,validacion text);
INSERT INTO saly.nucleo_regla_versiones VALUES
 ('EJ',1,'PUBLICADA','T','D',repeat('1',64),now()-interval '1 day'),('EJ',2,'PUBLICADA','T','D',repeat('2',64),NULL),
 ('EJ',3,'CANDIDATA','T','D',repeat('3',64),NULL),('EJ',4,'PUBLICADA','T','D',repeat('4',64),now()+interval '1 day');
INSERT INTO lf_ops.nucleo_regla_versiones VALUES('EJ',2,'PUBLICADA','T','LF',repeat('5',64),NULL);
INSERT INTO public.lf_operation_execution VALUES
 ('EXEC-PROFILE-GATE2-AAAAAAAAAAAAAAAAAAAAAAAA','P','EJECUCION_PERFIL_LF','IN_PROGRESS','{"read_only":true,"no_write":true,"router_profile_handoff":{"business":"SALY","literal_request":"revisar EXEC-PROFILE-GATE2-BBBBBBBBBBBBBBBBBBBBBBBB y EXEC-PROFILE-GATE2-CCCCCCCCCCCCCCCCCCCCCCCC"}}'),
 ('EXEC-PROFILE-GATE2-BBBBBBBBBBBBBBBBBBBBBBBB','P','EJECUCION_PERFIL_LF','COMPLETED','{}'),
 ('EXEC-PROFILE-GATE2-CCCCCCCCCCCCCCCCCCCCCCCC','P','EJECUCION_PERFIL_LF','IN_PROGRESS','{}'),
 ('EXEC-PROFILE-GATE2-DDDDDDDDDDDDDDDDDDDDDDDD','P','EJECUCION_PERFIL_LF','COMPLETED','{}');
INSERT INTO public.lf_operation_execution_steps
 SELECT e.execution_id,s.o,'STEP_PASS_WITH_EVIDENCE',s.p FROM public.lf_operation_execution e,(VALUES
  (45,jsonb_build_object('context_receipt_digest','sha256:'||repeat('5',64),'context_receipt_ref','r')),
  (50,jsonb_build_object('raw_output_sha256',repeat('6',64))),
  (60,jsonb_build_object('raw_output_sha256',repeat('6',64),'output_contract_result','PASS')),
  (70,jsonb_build_object('semantic_judge_result',jsonb_build_object('candidate_sha256',repeat('6',64))))) s(o,p)
 WHERE e.execution_id NOT LIKE '%AAAA';
-- CASES
DO $cases$
DECLARE
 run text:='EXEC-PROFILE-GATE2-AAAAAAAAAAAAAAAAAAAAAAAA';
 k text:='supabase://saly.nucleo_regla_versiones/EJ@';
 s text:='supabase://public.lf_operation_execution_steps/EXEC-PROFILE-GATE2-BBBBBBBBBBBBBBBBBBBBBBBB#';
 v jsonb; e jsonb;
BEGIN
 v:=public.lf_profile_rule_sources_read_v1(run,jsonb_build_array(k||'1',k||'2',k||'3',k||'4',k||'9','supabase://lf_ops.nucleo_regla_versiones/EJ@2'));
 ASSERT (SELECT count(*) FROM jsonb_object_keys(v))=4,'1 only existing rules of the same business: '||v;
 ASSERT v#>>ARRAY[k||'1','state']='PUBLICADA' AND v#>ARRAY[k||'1','current']='false'::jsonb,'2 a replaced version keeps its state but is not current';
 ASSERT v#>ARRAY[k||'2','current']='true'::jsonb AND v#>ARRAY[k||'4','current']='true'::jsonb,'3 published and not replaced is current';
 ASSERT v#>ARRAY[k||'3','current']='false'::jsonb,'4 a candidate is not current';
 ASSERT v#>>ARRAY[k||'2','sha256']=repeat('2',64),'5 the digest is the one stored with the version';
 e:=private.lf_profile_reviewed_execution_evidence_v1(run,'{}');
 ASSERT (SELECT count(*) FROM jsonb_object_keys(e))=4 AND e ?& ARRAY[s||'45',s||'50',s||'60',s||'70'],'6 only the named and finished execution: '||e;
 ASSERT e#>>ARRAY[s||'45','candidate_sha256']=repeat('5',64) AND e#>>ARRAY[s||'45','context_receipt_ref']='r'
  AND e#>>ARRAY[s||'50','candidate_sha256']=repeat('6',64),'7 step 45 digest, other steps unchanged';
 ASSERT has_function_privilege('service_role','public.lf_profile_rule_sources_read_v1(text,jsonb)','EXECUTE')
  AND NOT has_function_privilege('anon','public.lf_profile_rule_sources_read_v1(text,jsonb)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.lf_profile_rule_sources_read_v1(text,jsonb)','EXECUTE')
  AND NOT has_function_privilege('anon','private.lf_rule_source_read_v1(text,text)','EXECUTE'),'8 grants unchanged';
END $cases$;
