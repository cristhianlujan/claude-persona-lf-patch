-- Isolated ports: only the columns that the registered-object view reads.
ALTER TABLE saly.nucleo_regla_versiones ADD COLUMN titulo text;
CREATE TABLE lf_ops.nucleo_regla_versiones(LIKE saly.nucleo_regla_versiones);
ALTER TABLE saly.reglas ADD COLUMN codigo text, ADD COLUMN titulo text;
ALTER TABLE saly.decisiones ADD COLUMN codigo text, ADD COLUMN titulo text;
ALTER TABLE lf_ops.pantallas ADD COLUMN nombre text;
-- CASES
INSERT INTO saly.nucleo_reglas VALUES('SALY-ONB-018','VIGENTE'),('SALY-ONB-041','VIGENTE'),('SALY-TES-901','VIGENTE'),('SALY-TES-902','VIGENTE');
INSERT INTO saly.nucleo_regla_versiones(regla,estado,version,hash,titulo) VALUES
 ('SALY-ONB-018','DESCARTADA',3,repeat('9',64),'Descartada'),('SALY-ONB-018','PUBLICADA',2,repeat('8',64),'Reutilizar evidencia'),
 ('SALY-ONB-041','PUBLICADA',1,repeat('7',64),'Otra'),('SALY-TES-901','PUBLICADA',1,repeat('6',64),'Título gemelo'),('SALY-TES-902','PUBLICADA',1,repeat('5',64),'Título gemelo');
INSERT INTO saly.reglas(codigo,titulo,estado,vigente) VALUES('SALY-ONB-018','Copia antigua','VALIDADO',true),('SALY-RGL-900','Solo en la tabla antigua','VALIDADO',true);
INSERT INTO saly.decisiones(codigo,titulo,estado,vigente) VALUES('SALY-DEC-900','Dos modelos de fondeo','VALIDADO',true);
INSERT INTO lf_ops.nucleo_reglas VALUES('B2B-ACC-001','VIGENTE');
INSERT INTO lf_ops.nucleo_regla_versiones(regla,estado,version,hash,titulo) VALUES('B2B-ACC-001','PUBLICADA',1,repeat('4',64),'Acceso');
DO $subjects$
DECLARE
 base jsonb:='{"status":"READY","context_capsule":{"delivery":{"jit_only":true}},"soft_limit_tokens":1500,"hard_limit_tokens":3000}';
 h jsonb; x jsonb; pc jsonb; n bigint; err text[]:='{}'; t record;
BEGIN
 -- Registered objects of both businesses, by code or by name, keep their identity.
 FOR t IN SELECT * FROM (VALUES
  ('reg-code','SALY','REGLA','SALY-ONB-018','SALY-ONB-018','saly.nucleo_reglas'),
  ('reg-name','SALY','RULE',' reutilizar evidencia ','SALY-ONB-018','saly.nucleo_reglas'),
  ('reg-old','SALY','REGLA','SALY-RGL-900','SALY-RGL-900','saly.reglas'),
  ('reg-decision','SALY','DECISION','dos modelos de fondeo','SALY-DEC-900','saly.decisiones'),
  ('reg-lf','LF','REGLA','b2b-acc-001','B2B-ACC-001','lf_ops.nucleo_reglas')) f(id,business,kind,hint,code,source) LOOP
  h:=public.fixture_run(t.id,'PRODUCTO',t.business,t.kind,t.hint);
  x:=public.lf_profile_execution_channel_context_v1(t.id,base,h); pc:=x#>'{context_capsule,channel_context,product_context}';
  IF x->>'status' IS DISTINCT FROM 'READY' OR pc->>'status' IS DISTINCT FROM 'RESOLVED' OR pc->>'subject_ref' IS DISTINCT FROM t.code
   OR pc->>'source' IS DISTINCT FROM t.source OR pc->>'effect_authority' IS DISTINCT FROM 'false'
   OR x#>>'{context_capsule,business_context,status}' IS DISTINCT FROM 'READY' THEN err:=array_append(err,t.id||' '||coalesce(pc::text,x::text)); END IF;
  IF t.id='reg-code' AND (pc#>>'{object,version}' IS DISTINCT FROM '2' OR pc#>>'{object,sha256}' IS DISTINCT FROM repeat('8',64)) THEN err:=array_append(err,'published version'); END IF;
 END LOOP;
 -- Subjects that really do not exist are still admitted to be defined, and say where they were looked for.
 FOR t IN SELECT * FROM (VALUES
  ('abs-rule','SALY','REGLA','SALY-ONB-999','["saly.nucleo_reglas", "saly.reglas"]'),
  ('abs-process','SALY','PROCESO','Cobranza por convenio','[]'),
  ('abs-screen','SALY','PANTALLA','Detalle de adelanto','[]'),
  ('abs-other-business','LF','REGLA','SALY-ONB-018','["lf_ops.nucleo_reglas"]')) f(id,business,kind,hint,searched) LOOP
  h:=public.fixture_run(t.id,'PRODUCTO',t.business,t.kind,t.hint);
  x:=public.lf_profile_execution_channel_context_v1(t.id,base,h); pc:=x#>'{context_capsule,channel_context,product_context}';
  IF x->>'status' IS DISTINCT FROM 'READY' OR pc->>'status' IS DISTINCT FROM 'NO_EXACT_MATCH' OR pc->'searched_sources' IS DISTINCT FROM t.searched::jsonb
   OR pc ? 'registered_mentions' THEN err:=array_append(err,t.id||' '||coalesce(pc::text,x::text)); END IF;
 END LOOP;
 -- A new subject that names registered objects shows them, without taking their identity.
 h:=public.fixture_run('mentions','PRODUCTO','SALY','REGLA','Excepción a SALY-ONB-018 y SALY-ONB-041');
 pc:=public.lf_profile_execution_channel_context_v1('mentions',base,h)#>'{context_capsule,channel_context,product_context}';
 IF pc->>'status' IS DISTINCT FROM 'NO_EXACT_MATCH' OR pc->>'registered_mentions_total' IS DISTINCT FROM '2'
  OR pc#>>'{registered_mentions,0,code}' IS DISTINCT FROM 'SALY-ONB-018' THEN err:=array_append(err,'mentions '||coalesce(pc::text,'null')); END IF;
 -- A repeated name stops, lists the candidates and writes no receipt. The exact code is the way out.
 SELECT count(*) INTO n FROM public.lf_eventos;
 h:=public.fixture_run('twin','PRODUCTO','SALY','REGLA','título gemelo');
 x:=public.lf_profile_execution_channel_context_v1('twin',base,h);
 IF x->>'blocking_code' IS DISTINCT FROM 'BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED' OR x->'candidates' IS DISTINCT FROM '["SALY-TES-901","SALY-TES-902"]'
  OR (SELECT count(*) FROM public.lf_eventos)<>n THEN err:=array_append(err,'twin '||x::text); END IF;
 h:=public.fixture_run('twin-code','PRODUCTO','SALY','REGLA','SALY-TES-902');
 IF public.lf_profile_execution_channel_context_v1('twin-code',base,h)#>>'{context_capsule,channel_context,product_context,subject_ref}' IS DISTINCT FROM 'SALY-TES-902' THEN err:=array_append(err,'twin by code'); END IF;
 -- Modules keep their own resolver and the same receipt.
 h:=public.fixture_run('mod-same','PRODUCTO','SALY','MODULE','Módulo de prueba nuevo');
 pc:=public.lf_profile_execution_channel_context_v1('mod-same',base,h)#>'{context_capsule,channel_context,product_context}';
 IF pc->>'status' IS DISTINCT FROM 'NO_EXACT_MATCH' OR pc ? 'searched_sources' THEN err:=array_append(err,'module receipt'); END IF;
 IF cardinality(err)>0 THEN RAISE EXCEPTION 'PROFILE_REGISTERED_SUBJECTS_FAIL %',err; END IF;
END $subjects$;
