-- Isolated port of the published module map: same columns, synthetic rows.
CREATE TABLE saly.nucleo_modulo_mapa_v1(modulo text,estado text,version integer,hash text,ficha jsonb,recibe jsonb,entrega jsonb);
CREATE TABLE lf_ops.nucleo_modulo_mapa_v1(LIKE saly.nucleo_modulo_mapa_v1);
DO $role$BEGIN CREATE ROLE anon; EXCEPTION WHEN duplicate_object THEN NULL; END$role$;
DO $role$BEGIN CREATE ROLE authenticated; EXCEPTION WHEN duplicate_object THEN NULL; END$role$;
-- CANDIDATE
DO $modules$
DECLARE
 base jsonb:='{"status":"READY","context_capsule":{"delivery":{"jit_only":true}},"soft_limit_tokens":1500,"hard_limit_tokens":3000}';
 h jsonb; x jsonb; m jsonb; err text[]:='{}';
BEGIN
 -- A business without any map keeps the same context as before.
 h:=public.fixture_run('mod-none','PRODUCTO','LF','MODULE','Módulo de prueba');
 x:=public.lf_profile_execution_channel_context_v1('mod-none',base,h)#>'{context_capsule,business_context}';
 IF x->>'status' IS DISTINCT FROM 'READY' OR x ? 'module_map' THEN err:=array_append(err,'no map'); END IF;
 INSERT INTO saly.nucleo_modulo_mapa_v1 VALUES
  ('CARGA_MASIVA','PUBLICADA',2,repeat('c',64),'{"proposito":"Cargar personas","objeto_propio":["Lote"]}','[{"entrega":"EMPRESA"},{"entrega":"EMPRESA"}]','[{"recibe":"TRABAJADORES"}]'),
  ('ADMIN_EMPRESAS','CANDIDATA',1,repeat('d',64),'{"proposito":"Registrar empresas","objeto_propio":["Empresa"]}',NULL,NULL),
  ('SIN_DEFINIR','SIN_FICHA',NULL,NULL,NULL,NULL,NULL),('PARTE','AGRUPADO',NULL,NULL,NULL,NULL,NULL);
 INSERT INTO lf_ops.nucleo_modulo_mapa_v1 VALUES('LF_PENDIENTE','SIN_FICHA',NULL,NULL,NULL,NULL,NULL);
 -- The exact module brings only its card, and what is still undefined.
 h:=public.fixture_run('mod-exact','OPERACIONES','SALY','MODULE','carga masiva');
 x:=public.lf_profile_execution_channel_context_v1('mod-exact',base,h)#>'{context_capsule,business_context}'; m:=x->'module_map';
 IF jsonb_array_length(m->'cards') IS DISTINCT FROM 1 OR m#>'{cards,0}' IS DISTINCT FROM jsonb_build_object('module','CARGA_MASIVA','state','PUBLICADA','version',2,'sha256',repeat('c',64),
   'purpose','Cargar personas','owns','["Lote"]'::jsonb,'from','["EMPRESA"]'::jsonb,'to','["TRABAJADORES"]'::jsonb)
  OR m->'pending' IS DISTINCT FROM '["SIN_DEFINIR"]' OR m->>'defined' IS DISTINCT FROM '2'
  OR x#>>'{refs,module}' IS DISTINCT FROM 'supabase://saly.nucleo_modulo_mapa_v1/{modulo}' OR NOT x->'contract' ? 'MODULOS' THEN err:=array_append(err,'exact '||coalesce(m::text,'null')); END IF;
 -- A related request brings the closest cards; an unrelated one brings none but keeps the pending list.
 h:=public.fixture_run('mod-related','PROGRAMACION','SALY','PROCESO','alta de empresas por archivo masiva');
 m:=public.lf_profile_execution_channel_context_v1('mod-related',base,h)#>'{context_capsule,business_context,module_map}';
 IF jsonb_array_length(m->'cards') IS DISTINCT FROM 2 THEN err:=array_append(err,'related '||coalesce(m::text,'null')); END IF;
 h:=public.fixture_run('mod-lf','PRODUCTO','LF','PROCESO','cobro externo');
 m:=public.lf_profile_execution_channel_context_v1('mod-lf',base,h)#>'{context_capsule,business_context,module_map}';
 IF m IS DISTINCT FROM '{"source":"lf_ops.nucleo_modulo_mapa_v1","defined":0,"pending":["LF_PENDIENTE"]}' THEN err:=array_append(err,'other business '||coalesce(m::text,'null')); END IF;
 IF cardinality(err)>0 THEN RAISE EXCEPTION 'PROFILE_BUSINESS_MODULES_FAIL %',err; END IF;
END $modules$;
