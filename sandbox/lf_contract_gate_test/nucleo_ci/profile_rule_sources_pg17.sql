-- Reduced fixture: only the columns that the reader and the candidate use.
CREATE SCHEMA private; CREATE SCHEMA lf_ops; CREATE SCHEMA saly;
DO $$ DECLARE r text; BEGIN FOREACH r IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=r) THEN EXECUTE 'CREATE ROLE '||r||' NOLOGIN'; END IF;
END LOOP; END $$;
CREATE TABLE public.lf_operation_execution(execution_id text PRIMARY KEY,operation_code text,status text,manifest jsonb);
CREATE TABLE lf_ops.nucleo_regla_versiones(regla text,version integer,estado text,titulo text,descripcion text);
CREATE TABLE saly.nucleo_regla_versiones(regla text,version integer,estado text,titulo text,descripcion text);
INSERT INTO saly.nucleo_regla_versiones VALUES('EJ-1',4,'PUBLICADA','Titulo','Texto'),('EJ-2',1,'CANDIDATA','Titulo','Otro');
INSERT INTO lf_ops.nucleo_regla_versiones VALUES('EJ-3',1,'PUBLICADA','Titulo','LF');
INSERT INTO public.lf_operation_execution
 SELECT id,op,st,jsonb_build_object('read_only',ro,'no_write',true,'router_profile_handoff',jsonb_build_object('business','SALY'))
 FROM (VALUES('RUN','EJECUCION_PERFIL_LF','IN_PROGRESS',true),('CLOSED','EJECUCION_PERFIL_LF','COMPLETED',true),
  ('WRITES','EJECUCION_PERFIL_LF','IN_PROGRESS',false),('OTHER-OP','CREACION_SKILL_LF','IN_PROGRESS',true)) v(id,op,st,ro);
-- CASES
DO $cases$
DECLARE
 k text:='supabase://saly.nucleo_regla_versiones/';
 refs jsonb:=jsonb_build_array(k||'EJ-1@4',k||'EJ-2@1',k||'EJ-1@9',k||'NO-EXISTE@1',
  'supabase://lf_ops.nucleo_regla_versiones/EJ-3@1','inline://output#/a');
 v jsonb; run text;
BEGIN
 v:=public.lf_profile_rule_sources_read_v1('RUN',refs);
 ASSERT (SELECT count(*) FROM jsonb_object_keys(v))=2,'1 only existing rules of the same business: '||v;
 ASSERT v->(k||'EJ-1@4')=jsonb_build_object('schema','LF_RULE_SOURCE_V1','ref',k||'EJ-1@4','consumer_execution_id','RUN',
  'business','SALY','state','PUBLICADA','text','Titulo Texto'),'2 exact content';
 ASSERT v#>>ARRAY[k||'EJ-2@1','state']='CANDIDATA','3 the state is reported, not decided';
 FOREACH run IN ARRAY ARRAY['CLOSED','WRITES','OTHER-OP','ABSENT'] LOOP
  ASSERT public.lf_profile_rule_sources_read_v1(run,refs)='{}'::jsonb,'4-7 no content for '||run;
 END LOOP;
 ASSERT public.lf_profile_rule_sources_read_v1('RUN','"x"')='{}'::jsonb,'8 malformed request';
 ASSERT NOT has_function_privilege('anon','public.lf_profile_rule_sources_read_v1(text,jsonb)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.lf_profile_rule_sources_read_v1(text,jsonb)','EXECUTE')
  AND has_function_privilege('service_role','public.lf_profile_rule_sources_read_v1(text,jsonb)','EXECUTE'),'9 service_role only';
END $cases$;
