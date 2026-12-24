-- Paso 45 con dimensiones por perfil. Funciones publicadas, lista y perfiles de prueba.
CREATE SCHEMA IF NOT EXISTS plataforma;
CREATE TABLE IF NOT EXISTS plataforma.config_global(scope text,config_key text,config_value text,value_type text,value_status text,
 description text,valid_from timestamptz DEFAULT now());
CREATE TABLE IF NOT EXISTS private.lf_profile_capability_registry_v1(profile_code text,capability_code text,status text,source_ref text,
 updated_at timestamptz,PRIMARY KEY(profile_code,capability_code));
INSERT INTO private.lf_profile_capability_registry_v1(profile_code,capability_code,status) VALUES
 ('PROFILE_PRODUCTO','ACCESSIBILITY_DEFINITION','CURRENT'),('PROFILE_PRODUCTO','VISUAL_DEFINITION','CURRENT'),
 ('PROFILE_OPERACIONES','DATA_ANALYSIS','CURRENT'),('PROFILE_OPERACIONES','SECURITY_ANALYSIS','DEPRECATED'),
 ('PROFILE_PROGRAMACION','PROGRAMMING_ANALYSIS','CURRENT');
-- CANDIDATE
DO $off$
DECLARE h jsonb; x jsonb; base jsonb:='{"status":"READY","context_capsule":{"delivery":{"jit_only":true}},"soft_limit_tokens":1500,"hard_limit_tokens":3000}';
BEGIN
 -- La lista nace apagada: nada cambia.
 h:=public.fixture_run('dim-off','PROGRAMACION','SALY','FLUJO','Ingreso de prueba');
 x:=public.lf_profile_execution_channel_context_v1('dim-off',base,h);
 ASSERT x->>'status'='READY' AND NOT x#>'{context_capsule,business_context}' ? 'dimensions',x::text;
END $off$;
-- Encendido: la misma lista, en una fila nueva.
INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,valid_from)
 SELECT scope,config_key,(config_value::jsonb||'{"version":2,"enabled":true}')::text,value_type,value_status,clock_timestamp()
 FROM plataforma.config_global WHERE config_key='ANALYSIS_DIMENSIONS';
CREATE OR REPLACE FUNCTION public.lf_profile_execution_channel_context_lf_v1(p_execution_id text,p_base_context jsonb,p_handoff jsonb) RETURNS jsonb
LANGUAGE sql AS $$ SELECT CASE WHEN p_handoff->>'channel'='PRODUCTO'
 THEN p_base_context||'{"status":"READY"}'||jsonb_build_object('context_capsule',(p_base_context->'context_capsule')||
  jsonb_build_object('channel_context',jsonb_build_object('source','lf_ops.pantallas','relleno',repeat('x',coalesce((p_base_context->>'relleno')::int,0)))))
 ELSE p_base_context END $$;
DO $on$
DECLARE h jsonb; x jsonb; d jsonb; base jsonb:='{"status":"READY","context_capsule":{"delivery":{"jit_only":true}},"soft_limit_tokens":1500,"hard_limit_tokens":3000}';
BEGIN
 -- El Analista recibe las diez con su responsable.
 h:=public.fixture_run('dim-all','PROGRAMACION','SALY','FLUJO','Ingreso de prueba');
 d:=public.lf_profile_execution_channel_context_v1('dim-all',base,h)#>'{context_capsule,business_context,dimensions}';
 ASSERT jsonb_array_length(d)=10 AND NOT EXISTS(SELECT FROM jsonb_array_elements(d) i WHERE NOT i ? 'owner'),d::text;
 ASSERT octet_length(d::text)<2000,'dimensiones muy largas: '||octet_length(d::text);
 -- Un especialista recibe solo la suya; una responsabilidad retirada no cuenta.
 h:=public.fixture_run('dim-one','OPERACIONES','SALY','FLUJO','Ingreso de prueba');
 d:=public.lf_profile_execution_channel_context_v1('dim-one',base,h)#>'{context_capsule,business_context,dimensions}';
 ASSERT jsonb_array_length(d)=1 AND d#>>'{0,dimension}'='DATOS',d::text;
 -- Una pantalla registrada de LF conserva su contexto y suma solo las dimensiones.
 h:=public.fixture_run('dim-screen','PRODUCTO','LF','PANTALLA','Pantalla de prueba');
 x:=public.lf_profile_execution_channel_context_v1('dim-screen',base,h);
 ASSERT x->>'status'='READY' AND x#>>'{context_capsule,channel_context,source}'='lf_ops.pantallas'
  AND x#>>'{context_capsule,business_context,projection}'='DIMENSIONS_ONLY' AND NOT x#>'{context_capsule,business_context}' ? 'modules'
  AND (SELECT jsonb_agg(i->>'dimension') FROM jsonb_array_elements(x#>'{context_capsule,business_context,dimensions}') i)='["VISUAL","ACCESIBILIDAD"]',x::text;
 -- Si no caben, la pantalla se admite igual que antes.
 h:=public.fixture_run('dim-full','PRODUCTO','LF','PANTALLA','Pantalla de prueba');
 x:=public.lf_profile_execution_channel_context_v1('dim-full',base||'{"relleno":11800}',h);
 ASSERT x->>'status'='READY' AND NOT x->'context_capsule' ? 'business_context',left(x::text,300);
END $on$;
-- Apagado otra vez.
INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,valid_from)
 SELECT scope,config_key,(config_value::jsonb||'{"version":3,"enabled":false}')::text,value_type,value_status,clock_timestamp()
 FROM plataforma.config_global WHERE config_key='ANALYSIS_DIMENSIONS' ORDER BY valid_from DESC LIMIT 1;
DO $$BEGIN ASSERT private.lf_profile_dimensions_v1('PROFILE_PROGRAMACION') IS NULL,'apagado'; END$$;
