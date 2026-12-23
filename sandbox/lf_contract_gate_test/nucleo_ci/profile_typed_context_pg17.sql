-- Isolated PG17 ports: real dispatcher migrations, no operational rows and no Router writes.
CREATE SCHEMA lf_ops;
CREATE TABLE saly.nucleo_nodos(codigo text,padre text,nivel text,nota text);
CREATE TABLE lf_ops.nucleo_nodos(LIKE saly.nucleo_nodos INCLUDING ALL);
CREATE TABLE saly.fixture_effective(codigo text, regla text, version integer);
CREATE TABLE lf_ops.fixture_effective(LIKE saly.fixture_effective INCLUDING ALL);
CREATE FUNCTION saly.nucleo_reglas_efectivas_v1(p_nodo text) RETURNS TABLE(regla text,version integer)
 LANGUAGE sql AS $$SELECT r.regla,r.version FROM saly.fixture_effective r WHERE codigo=p_nodo$$;
CREATE FUNCTION lf_ops.nucleo_reglas_efectivas_v1(p_nodo text) RETURNS TABLE(regla text,version integer)
 LANGUAGE sql AS $$SELECT r.regla,r.version FROM lf_ops.fixture_effective r WHERE codigo=p_nodo$$;
INSERT INTO saly.nucleo_nodos VALUES ('EMPRESAS',NULL,'PRODUCTO','Portal de empresas'),
 ('ADMIN_EMPRESAS','EMPRESAS','MODULO','Empresas y corporaciones'),('CARGA_MASIVA','EMPRESAS','MODULO','Carga masiva');
INSERT INTO lf_ops.nucleo_nodos VALUES ('B2B',NULL,'PRODUCTO','B2B'),
 ('ADMIN_EMPRESAS','B2B','MODULO','Empresas y corporaciones'),('REPORTES','B2B','MODULO','Reportes');
INSERT INTO saly.fixture_effective VALUES ('ADMIN_EMPRESAS','SALY-001',1);
INSERT INTO lf_ops.fixture_effective VALUES ('ADMIN_EMPRESAS','LF-001',2),('ADMIN_EMPRESAS','LF-002',1);
-- This port deliberately only accepts a test-marked invalid handoff as invalid.
CREATE OR REPLACE FUNCTION public.lf_router_profile_execution_handoff_validate_v1(jsonb,text,text)
 RETURNS jsonb LANGUAGE sql AS $$SELECT jsonb_build_object('valid',coalesce($1->>'fixture_invalid','false')<>'true')$$;

-- Fixture ports mirror the existing discovery PG17 suite. Actual discovery SQL is loaded from
-- the published migration by run_pg17.py; qualification/readback are isolated ports, never live writes.
CREATE TABLE public.lf_capability_registry(capability_code text,status text);
CREATE TABLE public.lf_capability_version_registry(capability_code text,version text,manifest_sha256 text,release_state text,manifest jsonb);
CREATE TABLE public.lf_capability_current(capability_code text,version text,manifest_sha256 text);
CREATE TABLE public.lf_capability_binding(execution_id text,capability_code text,bound_version text,bound_manifest_sha256 text,binding_state text);
CREATE TABLE public.fixture_qualification(revision text PRIMARY KEY);
CREATE FUNCTION private.lf_component_digest_v1(jsonb) RETURNS text LANGUAGE sql IMMUTABLE AS
 $fixture$SELECT encode(sha256(convert_to($1::text,'UTF8')),'hex')$fixture$;
CREATE FUNCTION public.lf_qualification_current_v1(text,text,text) RETURNS boolean LANGUAGE sql STABLE AS
 $fixture$SELECT EXISTS(SELECT FROM public.fixture_qualification WHERE revision=$3)$fixture$;
CREATE FUNCTION private.lf_component_readback_projection_v1(q jsonb) RETURNS jsonb LANGUAGE sql STABLE AS $fixture$
 SELECT jsonb_build_object('components',coalesce(jsonb_agg(jsonb_build_object(
 'key',jsonb_build_object('type','CAPABILITY','code',v.capability_code),
 'revision',jsonb_build_object('version',v.version,'manifest_sha256',v.manifest_sha256))), '[]'::jsonb))
 FROM public.lf_capability_version_registry v
 WHERE EXISTS (SELECT FROM jsonb_array_elements(q->'keys') k WHERE k->>'code'=v.capability_code)
 AND EXISTS (SELECT FROM public.lf_capability_binding b WHERE b.execution_id=q->>'execution_id'
  AND b.capability_code=v.capability_code AND b.bound_manifest_sha256=v.manifest_sha256
  AND b.binding_state IN ('BOUND','PINNED'))
 $fixture$;

-- CANDIDATE
DO $test$
DECLARE
 h jsonb:='{"channel":"PRODUCTO","business":"SALY","profile_code":"PROFILE_TEST_A","scope":{"target_type":"MODULE","target_hint":"ADMIN_EMPRESAS"},"effect_authority":false,"semantic_request":{"router_action_binding":{"channel_effect_authority":false}}}';
 hlf jsonb; h2 jsonb; x jsonb; pc jsonb; y jsonb; n bigint; err text[]:='{}'; t record;
BEGIN
 hlf:=h||'{"business":"LF","profile_code":"PROFILE_TEST_B"}';
 h2:=jsonb_set(h,'{scope,target_hint}','"CARGA_MASIVA"');
 -- Same module identity across the two businesses has different authority and rule counts.
 INSERT INTO public.lf_operation_execution VALUES
 ('module-saly','EJECUCION_PERFIL_LF','IN_PROGRESS',jsonb_build_object('router_profile_handoff',h,'no_write',true,'read_only',true,'governed_repair_write',false)),
 ('module-lf','EJECUCION_PERFIL_LF','IN_PROGRESS',jsonb_build_object('router_profile_handoff',hlf,'no_write',true,'read_only',true,'governed_repair_write',false)),
 ('other-module','EJECUCION_PERFIL_LF','IN_PROGRESS',jsonb_build_object('router_profile_handoff',h2,'no_write',true,'read_only',true,'governed_repair_write',false)),
 ('closed-module','EJECUCION_PERFIL_LF','COMPLETED',jsonb_build_object('router_profile_handoff',h,'no_write',true,'read_only',true,'governed_repair_write',false)),
 ('writable','EJECUCION_PERFIL_LF','IN_PROGRESS',jsonb_build_object('router_profile_handoff',h,'no_write',false,'read_only',false,'governed_repair_write',true));
 SELECT count(*) INTO n FROM public.lf_eventos;
 x:=public.lf_profile_execution_channel_context_v1('module-saly','{}',h);
 pc:=x#>'{context_capsule,channel_context,product_context}';
 IF x->>'status' IS DISTINCT FROM 'READY' OR pc->>'subject_ref' IS DISTINCT FROM 'ADMIN_EMPRESAS'
 OR pc->>'business' IS DISTINCT FROM 'SALY' OR pc->>'effective_rules_count' IS DISTINCT FROM '1'
 OR pc->>'source' IS DISTINCT FROM 'saly.nucleo_nodos'
 OR pc->>'effect_authority' IS DISTINCT FROM 'false'
 OR pc->>'downstream_execution_allowed' IS DISTINCT FROM 'false'
 OR x->>'context_receipt_digest' IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to((x->'context_capsule')::text,'UTF8')),'hex')
 THEN err:=array_append(err,'SALY module and receipt'); END IF;
 y:=public.lf_profile_execution_channel_context_v1('module-lf','{}',hlf);
 IF y->>'status' IS DISTINCT FROM 'READY' OR y#>>'{context_capsule,channel_context,product_context,business}' IS DISTINCT FROM 'LF'
 OR y#>>'{context_capsule,channel_context,product_context,effective_rules_count}' IS DISTINCT FROM '2'
 OR y#>>'{context_capsule,channel_context,product_context,source}' IS DISTINCT FROM 'lf_ops.nucleo_nodos'
 THEN err:=array_append(err,'LF same code, isolated source'); END IF;
 y:=public.lf_profile_execution_channel_context_v1('other-module','{}',h2);
 IF y->>'status' IS DISTINCT FROM 'READY'
 OR y#>>'{context_capsule,channel_context,product_context,effective_rules_count}' IS DISTINCT FROM '0'
 OR y#>>'{context_capsule,channel_context,product_context,subject_ref}' IS DISTINCT FROM 'CARGA_MASIVA'
 THEN err:=array_append(err,'new module, valid empty published rule set'); END IF;
 UPDATE saly.fixture_effective SET version=2 WHERE codigo='ADMIN_EMPRESAS';
 y:=public.lf_profile_execution_channel_context_v1('module-saly','{}',h);
 IF y#>>'{context_capsule,channel_context,product_context,effective_rules_snapshot_sha256}'
   IS NOT DISTINCT FROM pc->>'effective_rules_snapshot_sha256'
 OR y#>>'{context_capsule,channel_context,product_context,module_snapshot_sha256}'
   IS DISTINCT FROM pc->>'module_snapshot_sha256' THEN err:=array_append(err,'rule revision drift'); END IF;
 IF (SELECT count(*) FROM public.lf_eventos)<>n+4 OR (SELECT count(*) FROM private.lf_context_budget_events_v2 WHERE execution_id='module-saly')<>2
 THEN err:=array_append(err,'receipt row counts'); END IF;
 SELECT count(*) INTO n FROM public.lf_eventos;

 FOR t IN SELECT * FROM (VALUES
 ('closed-module',h,'BLOCK_SALY_MODULE_SCOPE'),('writable',h,'BLOCK_SALY_MODULE_SCOPE'),
 ('foreign',h,'BLOCK_SALY_MODULE_SCOPE'),('module-lf',h,'BLOCK_SALY_MODULE_SCOPE'),
 ('module-saly',h||'{"effect_authority":true}','BLOCK_SALY_MODULE_SCOPE'),
 ('module-saly',h||'{"fixture_invalid":true}','BLOCK_CHANNEL_CONTEXT_HANDOFF_INVALID'),
 ('module-saly',h||'{"scope":{"target_type":"DOCUMENT","target_hint":"H-021"}}','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED'),
 ('module-saly',h||'{"scope":{"target_type":"FUENTE","target_hint":"tablas de cargas, errores y empresas"}}','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED'),
 ('module-lf',hlf||'{"scope":{"target_type":"PIEZA_PUBLICITARIA","target_hint":"SALY_P5_20261216_publicidad_prueba_01.png"}}','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED'),
 ('module-saly',h||'{"scope":{"target_type":"PANTALLA","target_hint":"HOME_001"}}','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED')
 ) f(id,scope,code) LOOP
   y:=public.lf_profile_execution_channel_context_v1(t.id,'{}',t.scope);
   IF y->>'blocking_code' IS DISTINCT FROM t.code OR y->>'status' IS DISTINCT FROM 'BLOCKED' THEN
       err:=array_append(err,'negative '||t.id||':'||(t.scope#>>'{scope,target_type}'));
   END IF;
 END LOOP;
 IF public.lf_profile_execution_channel_context_v1('module-saly','{"hard_limit_tokens":1}',h)->>'blocking_code' IS DISTINCT FROM 'BLOCK_PRODUCT_CHANNEL_CONTEXT_BUDGET_RED'
 THEN err:=array_append(err,'red budget'); END IF;

 -- Exact original natural-language scope does not magically become a canonical identity.
 FOR t IN SELECT * FROM (VALUES
 ('4A89E9F9','definición funcional genérica de los módulos SALY'),
 ('D1FF66EA','SALY ADMINISTRACION Registro de empresas y corporaciones')
 ) f(id,hint) LOOP
   h2:=jsonb_set(h,'{scope,target_hint}',to_jsonb(t.hint));
   INSERT INTO public.lf_operation_execution VALUES(t.id,'EJECUCION_PERFIL_LF','IN_PROGRESS',
      jsonb_build_object('router_profile_handoff',h2,'no_write',true,'read_only',true,'governed_repair_write',false));
   y:=public.lf_profile_execution_channel_context_v1(t.id,'{}',h2);
   IF y->>'blocking_code' IS DISTINCT FROM 'BLOCK_SALY_MODULE_SCOPE'
      OR y->>'exact_matches' IS DISTINCT FROM '0' THEN err:=array_append(err,'ambiguous original '||t.id); END IF;
 END LOOP;
 -- Catalogue ambiguity must block even if the name would otherwise match.
 INSERT INTO saly.nucleo_nodos VALUES('OTHER_ADMIN','EMPRESAS','MODULO','Empresas y corporaciones');
 h2:=jsonb_set(h,'{scope,target_hint}','"Empresas y corporaciones"');
 INSERT INTO public.lf_operation_execution VALUES('ambiguous','EJECUCION_PERFIL_LF','IN_PROGRESS',
  jsonb_build_object('router_profile_handoff',h2,'no_write',true,'read_only',true,'governed_repair_write',false));
 y:=public.lf_profile_execution_channel_context_v1('ambiguous','{}',h2);
 IF y->>'blocking_code' IS DISTINCT FROM 'BLOCK_SALY_MODULE_SCOPE' OR y->>'exact_matches' IS DISTINCT FROM '2'
 THEN err:=array_append(err,'ambiguous name guard'); END IF;
 IF (SELECT count(*) FROM public.lf_eventos)<>n THEN err:=array_append(err,'blocked call wrote receipt'); END IF;
 IF public.lf_profile_execution_channel_context_v1('module-lf','{}',hlf||'{"scope":{"target_type":"PANTALLA"}}')->>'status' IS DISTINCT FROM 'LF'
 OR public.lf_profile_execution_channel_context_v1('module-lf','{}',hlf||'{"channel":"PROGRAMACION"}')->>'status' IS DISTINCT FROM 'LF'
 THEN err:=array_append(err,'existing routes delegate unchanged'); END IF;
 IF cardinality(err)>0 THEN RAISE EXCEPTION 'PROFILE_TYPED_CONTEXT_FAIL %',err; END IF;
 RAISE NOTICE 'PROFILE_TYPED_CONTEXT_PG17_PASS: exact module, alternate business, source drift, original blocks, custody, budget, and routing';
END $test$;

-- New compatible source is introduced only by declaring and pinning a qualified fixture revision.
-- Compare central consumer body before and after registration, with two distinct profile codes.
DO $dynamic$
DECLARE
 i integer;
 h jsonb:='{"channel":"PRODUCTO","business":"LF","profile_code":"PROFILE_TEST_A","scope":{"target_type":"DOCUMENT","target_hint":"DOC-NOVEL-2026"},"effect_authority":false,"semantic_request":{"router_action_binding":{"channel_effect_authority":false}}}';
 h2 jsonb; h3 jsonb; body_before text; body_after text; payload jsonb; m jsonb; v_revision text;
 x jsonb; err text[]:='{}'; n bigint; cap text:='FIXTURE_NEW_SOURCE'; signature text:='f47adb96ac46202894c6d522eb4ad9927d4150ad18f9cbf33396bc7c69181940';
BEGIN
 h2:=jsonb_set(h,'{profile_code}','"PROFILE_TEST_B"');
 h3:=jsonb_set(h,'{business}','"SALY"');
 INSERT INTO public.lf_operation_execution VALUES
 ('dynamic-a','EJECUCION_PERFIL_LF','IN_PROGRESS',jsonb_build_object('router_profile_handoff',h,'no_write',true,'read_only',true,'governed_repair_write',false)),
 ('dynamic-b','EJECUCION_PERFIL_LF','IN_PROGRESS',jsonb_build_object('router_profile_handoff',h2,'no_write',true,'read_only',true,'governed_repair_write',false)),
 ('dynamic-other','EJECUCION_PERFIL_LF','IN_PROGRESS',jsonb_build_object('router_profile_handoff',h3,'no_write',true,'read_only',true,'governed_repair_write',false));
 SELECT prosrc INTO body_before FROM pg_proc WHERE oid='public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb)'::regprocedure;
 x:=public.lf_profile_execution_channel_context_v1('dynamic-a','{}',h);
 IF x->>'status' IS DISTINCT FROM 'BLOCKED' THEN err:=array_append(err,'no source must block'); END IF;
 payload:='{"schema_version":"LF_PROFILE_CONTEXT_SOURCE_V1","entries":[{"business":"LF","target_type":"DOCUMENT","target_hint":"DOC-NOVEL-2026","subject_ref":"DOC-NOVEL-2026","scope_mode":"OBJECT","context":{"description":"New published fixture material"}}]}'::jsonb;
 m:=jsonb_build_object('capability_code',cap,'version','1.0.0',
 'compatibility',jsonb_build_object('provided_interfaces',jsonb_build_array(jsonb_build_object(
 'interface_code','LF_PROFILE_CONTEXT_SOURCE_V1','contract_sha256',signature,'consumer_scopes',jsonb_build_array('OPERATION/EJECUCION_PERFIL_LF'))),
 'interface_discovery',jsonb_build_array(jsonb_build_object('interface_code','LF_PROFILE_CONTEXT_SOURCE_V1',
 'contract_sha256',signature,'material_key','context_material','material_type','CONTEXT_SOURCE',
 'purpose_codes',jsonb_build_array('HYDRATE_PROFILE_CONTEXT'),'compatibility',jsonb_build_object(
 'schema_code','LF_PROFILE_CONTEXT_SOURCE_V1','schema_sha256',signature,'payload_member','payload')))),
 'contract',jsonb_build_object('context_material',jsonb_build_object('schema_version','LF_CAPABILITY_INTERFACE_MATERIAL_V1',
 'payload_member','payload','interface_code','LF_PROFILE_CONTEXT_SOURCE_V1','contract_sha256',signature,
 'material_digest_basis','SORTED_COMPACT_UTF8_JSON_V1','material_sha256',private.lf_component_digest_v1(payload),
 'material_jsonb_sha256',private.lf_component_digest_v1(payload),'source',jsonb_build_object(
 'ref','github://fixture/context@'||repeat('a',40)||'/document.json','git_blob_sha',repeat('b',40),'source_sha256',repeat('c',64)),
 'payload',payload)));
 v_revision:=private.lf_component_digest_v1(m);
 INSERT INTO public.lf_capability_registry VALUES(cap,'ACTIVE');
 INSERT INTO public.lf_capability_version_registry VALUES(cap,'1.0.0',v_revision,'RELEASED',m);
 INSERT INTO public.lf_capability_current VALUES(cap,'1.0.0',v_revision);
 INSERT INTO public.fixture_qualification VALUES(v_revision);
 x:=public.lf_profile_execution_channel_context_v1('dynamic-a','{}',h);
 IF x->>'status' IS DISTINCT FROM 'BLOCKED' THEN err:=array_append(err,'current source without execution binding'); END IF;
 INSERT INTO public.lf_capability_binding VALUES
 ('dynamic-a',cap,'1.0.0',v_revision,'PINNED'),('dynamic-b',cap,'1.0.0',v_revision,'PINNED'),
 ('dynamic-other',cap,'1.0.0',v_revision,'PINNED');
 FOR i IN 1..2 LOOP
   x:=public.lf_profile_execution_channel_context_v1(CASE i WHEN 1 THEN 'dynamic-a' ELSE 'dynamic-b' END,'{}',CASE i WHEN 1 THEN h ELSE h2 END);
   IF x->>'status' IS DISTINCT FROM 'READY' OR x#>>'{context_capsule,channel_context,product_context,subject_ref}' IS DISTINCT FROM 'DOC-NOVEL-2026'
      OR x#>>'{context_capsule,channel_context,product_context,manifest_sha256}' IS DISTINCT FROM v_revision
      OR x#>>'{context_capsule,channel_context,product_context,effect_authority}' IS DISTINCT FROM 'false'
      OR x#>>'{context_capsule,channel_context,product_context,material_sha256}' IS DISTINCT FROM private.lf_component_digest_v1(payload)
   THEN err:=array_append(err,'dynamic source admission profile '||i||' '||(x->>'status')); END IF;
 END LOOP;
 SELECT prosrc INTO body_after FROM pg_proc WHERE oid='public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb)'::regprocedure;
 IF body_after IS DISTINCT FROM body_before THEN err:=array_append(err,'central consumer mutated'); END IF;
 SELECT count(*) INTO n FROM public.lf_eventos;
 x:=public.lf_profile_execution_channel_context_v1('dynamic-other','{}',h3);
 IF x->>'status' IS DISTINCT FROM 'BLOCKED' THEN err:=array_append(err,'cross-business source'); END IF;
 x:=public.lf_profile_execution_channel_context_v1('dynamic-a','{"hard_limit_tokens":1}',h);
 IF x->>'blocking_code' IS DISTINCT FROM 'BLOCK_PRODUCT_CHANNEL_CONTEXT_BUDGET_RED' THEN err:=array_append(err,'dynamic budget'); END IF;
 DELETE FROM public.fixture_qualification WHERE fixture_qualification.revision=v_revision;
 x:=public.lf_profile_execution_channel_context_v1('dynamic-a','{}',h);
 IF x->>'status' IS DISTINCT FROM 'BLOCKED' THEN err:=array_append(err,'unqualified revision'); END IF;
 INSERT INTO public.fixture_qualification VALUES(v_revision);
 UPDATE public.lf_capability_version_registry SET manifest=jsonb_set(manifest,'{contract,context_material,payload,entries,0,context,description}','"tampered"') WHERE capability_code=cap;
 x:=public.lf_profile_execution_channel_context_v1('dynamic-a','{}',h);
 IF x->>'status' IS DISTINCT FROM 'BLOCKED' THEN err:=array_append(err,'manifest digest drift'); END IF;
 UPDATE public.lf_capability_version_registry SET manifest=m WHERE capability_code=cap;
 IF (SELECT count(*) FROM public.lf_eventos)<>n THEN err:=array_append(err,'negative wrote receipt'); END IF;
 IF cardinality(err)>0 THEN RAISE EXCEPTION 'PROFILE_DYNAMIC_CONTEXT_FAIL %',err; END IF;
 RAISE NOTICE 'PROFILE_DYNAMIC_CONTEXT_PG17_PASS: new declaration after block; two profiles, identical central body, pin, qualification, scope, budget, tamper';
END $dynamic$;
