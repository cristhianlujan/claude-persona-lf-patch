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
CREATE TABLE public.lf_capability_registry(capability_code text PRIMARY KEY,status text,entry_guard_required boolean DEFAULT false);
CREATE TABLE public.lf_capability_version_registry(capability_code text,version text,manifest_sha256 text,release_state text,manifest jsonb,version_major integer DEFAULT 1,PRIMARY KEY(capability_code,version));
CREATE TABLE public.lf_capability_current(capability_code text PRIMARY KEY,version text,manifest_sha256 text);
CREATE TABLE public.lf_capability_binding(execution_id text,capability_code text,bound_version text,bound_manifest_sha256 text,binding_state text,
 binding_mode text,step_count_at_bind integer DEFAULT 0,rebind_count integer DEFAULT 0,
 bound_by_execution_id text,last_checked_by_execution_id text,bound_at timestamptz DEFAULT now(),last_checked_at timestamptz DEFAULT now(),
 PRIMARY KEY(execution_id,capability_code));
ALTER TABLE public.lf_operation_execution ADD PRIMARY KEY(execution_id), ADD COLUMN lease_owner text,ADD COLUMN lease_expires_at timestamptz;
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_id text,status text,evidence_payload jsonb,PRIMARY KEY(execution_id,step_id));
CREATE TABLE public.lf_operation_steps(operation_code text,step_id text,step_order integer,execution_order integer,active boolean,required boolean);
CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text,step_id text,clean_result_value text,status text);
INSERT INTO public.lf_operation_steps SELECT 'EJECUCION_PERFIL_LF',v,i,i,true,true FROM unnest(ARRAY['init_execution','router','profile_resolve','profile_source_read','input_validate','context_admission','research_baseline_freeze','execute_profile','output_validate','semantic_judge','report_output']) WITH ORDINALITY a(v,i);
-- Exact current cursor, clean-step and ordinary binder definitions, read back from the canonical runtime.
CREATE OR REPLACE FUNCTION private.lf_step_is_clean_v1(p_operation_code text, p_step_id text, p_status text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce((SELECT bool_or(b.clean_result_value=p_status) FROM public.lf_operation_step_judge_bindings b
  WHERE b.operation_code=p_operation_code AND b.step_id=p_step_id AND b.status='ACTIVE_ENFORCEMENT'),
  p_status IN ('STEP_CLEAN_PASS','STEP_PASS_WITH_EVIDENCE')) $function$
;
CREATE OR REPLACE FUNCTION private.lf_execution_cursor_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 WITH e AS (SELECT * FROM public.lf_operation_execution WHERE execution_id=p_execution_id),
 req AS (SELECT s.step_id,s.step_order,s.execution_order FROM public.lf_operation_steps s,e
   WHERE s.operation_code=e.operation_code AND s.active AND s.required),
 pend AS (SELECT r.* FROM req r,e WHERE NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps x
   WHERE x.execution_id=e.execution_id AND x.step_id=r.step_id AND private.lf_step_is_clean_v1(e.operation_code,x.step_id,x.status)))
 SELECT jsonb_build_object('required',(SELECT count(*) FROM req),'pending',(SELECT count(*) FROM pend),
  'next_step',(SELECT p.step_id FROM pend p ORDER BY p.execution_order,p.step_order LIMIT 1),
  'pending_steps',(SELECT coalesce(jsonb_agg(p.step_id ORDER BY p.execution_order,p.step_order),'[]'::jsonb) FROM pend p)) $function$
;
CREATE OR REPLACE FUNCTION private.fn_lf_capability_bind_core_v1(p_execution_id text, p_capability_code text, p_expected_manifest_sha256 text, p_actor_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_exec public.lf_operation_execution%rowtype;
  v_current public.lf_capability_current%rowtype;
  v_binding public.lf_capability_binding%rowtype;
  v_step_count integer := 0;
  v_lease_active boolean := false;
  v_current_major integer;
  v_bound_major integer;
begin
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_execution_id || ':' || p_capability_code,0));
  select * into v_exec from public.lf_operation_execution where execution_id=p_execution_id;
  if not found then return jsonb_build_object('ready',false,'decision','BLOCK_UNKNOWN_EXECUTION'); end if;
  select count(*)::int into v_step_count from public.lf_operation_execution_steps where execution_id=p_execution_id;
  v_lease_active := v_exec.lease_owner is not null and (v_exec.lease_expires_at is null or v_exec.lease_expires_at > now());
  select * into v_current from public.lf_capability_current where capability_code=p_capability_code;
  if not found then return jsonb_build_object('ready',false,'decision','BLOCK_NO_CURRENT_CAPABILITY'); end if;
  if p_expected_manifest_sha256 is null or p_expected_manifest_sha256 <> v_current.manifest_sha256 then
    return jsonb_build_object('ready',false,'decision','BLOCK_CURRENTNESS_MISMATCH','expected',p_expected_manifest_sha256,'observed',v_current.manifest_sha256);
  end if;
  select * into v_binding from public.lf_capability_binding where execution_id=p_execution_id and capability_code=p_capability_code;
  if not found then
    if v_step_count<>0 then return jsonb_build_object('ready',false,'decision','LEGACY_EXECUTION_MIGRATION_GATE','step_count',v_step_count); end if;
    if v_lease_active then return jsonb_build_object('ready',false,'decision','BLOCK_ACTIVE_LEASE_UNBOUND'); end if;
    insert into public.lf_capability_binding(execution_id,capability_code,bound_version,bound_manifest_sha256,binding_mode,binding_state,step_count_at_bind,rebind_count,bound_by_execution_id,last_checked_by_execution_id)
    values(p_execution_id,p_capability_code,v_current.version,v_current.manifest_sha256,'INITIAL','BOUND',0,0,p_actor_execution_id,p_actor_execution_id);
    return jsonb_build_object('ready',true,'decision','BOUND_CURRENT','version',v_current.version,'manifest_sha256',v_current.manifest_sha256);
  end if;
  if v_binding.bound_version=v_current.version and v_binding.bound_manifest_sha256=v_current.manifest_sha256 then
    update public.lf_capability_binding set last_checked_at=now(),last_checked_by_execution_id=p_actor_execution_id where execution_id=p_execution_id and capability_code=p_capability_code;
    return jsonb_build_object('ready',true,'decision','READY_CURRENT','version',v_current.version,'manifest_sha256',v_current.manifest_sha256);
  end if;
  if v_step_count=0 and not v_lease_active then
    update public.lf_capability_binding set bound_version=v_current.version,bound_manifest_sha256=v_current.manifest_sha256,binding_mode='REBIND_SAFE',binding_state='BOUND',step_count_at_bind=0,rebind_count=rebind_count+1,bound_at=now(),last_checked_at=now(),bound_by_execution_id=p_actor_execution_id,last_checked_by_execution_id=p_actor_execution_id where execution_id=p_execution_id and capability_code=p_capability_code;
    return jsonb_build_object('ready',true,'decision','REBOUND_CURRENT','version',v_current.version,'manifest_sha256',v_current.manifest_sha256);
  end if;
  if v_lease_active then return jsonb_build_object('ready',false,'decision','BLOCK_ACTIVE_LEASE_STALE_BINDING'); end if;
  select version_major into v_current_major from public.lf_capability_version_registry where capability_code=p_capability_code and version=v_current.version;
  select version_major into v_bound_major from public.lf_capability_version_registry where capability_code=p_capability_code and version=v_binding.bound_version;
  if v_current_major=v_bound_major then
    update public.lf_capability_binding set binding_mode='PINNED',binding_state='PINNED',last_checked_at=now(),last_checked_by_execution_id=p_actor_execution_id where execution_id=p_execution_id and capability_code=p_capability_code;
    return jsonb_build_object('ready',true,'decision','PIN_BOUND_VERSION','bound_version',v_binding.bound_version,'current_version',v_current.version);
  end if;
  return jsonb_build_object('ready',false,'decision','MIGRATION_REQUIRED','bound_version',v_binding.bound_version,'current_version',v_current.version,'step_count',v_step_count);
end; $function$
;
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
 AND ((q->>'mode'='CURRENT' AND EXISTS (SELECT FROM public.lf_capability_current c WHERE c.capability_code=v.capability_code AND c.manifest_sha256=v.manifest_sha256)) OR (q->>'mode'='PINNED' AND EXISTS (SELECT FROM public.lf_capability_binding b WHERE b.execution_id=q->>'execution_id'
  AND b.capability_code=v.capability_code AND b.bound_manifest_sha256=v.manifest_sha256
  AND b.binding_state IN ('BOUND','PINNED'))))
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

-- Verify every ordinary binder decision after the compatibility entry delegates to the single writer.
DO $ordinary$
DECLARE e text:='ordinary-binding'; cap text:='ORDINARY_CAP'; h1 text:=repeat('1',64);
 h2 text:=repeat('2',64); h3 text:=repeat('3',64); h4 text:=repeat('4',64); x jsonb; err text[]:='{}';
BEGIN
 INSERT INTO public.lf_operation_execution VALUES(e,'EJECUCION_PERFIL_LF','IN_PROGRESS','{}');
 INSERT INTO public.lf_capability_registry VALUES(cap,'ACTIVE',false);
 INSERT INTO public.lf_capability_version_registry VALUES(cap,'1.0.0',h1,'RELEASED','{}',1),
   (cap,'1.1.0',h2,'RELEASED','{}',1),(cap,'1.2.0',h3,'RELEASED','{}',1),(cap,'2.0.0',h4,'RELEASED','{}',2);
 INSERT INTO public.lf_capability_current VALUES(cap,'1.0.0',h1);
 IF private.fn_lf_capability_bind_core_v1('missing',cap,h1,e)->>'decision'<>'BLOCK_UNKNOWN_EXECUTION' THEN err:=array_append(err,'unknown run'); END IF;
 IF private.fn_lf_capability_bind_core_v1(e,'missing',h1,e)->>'decision'<>'BLOCK_NO_CURRENT_CAPABILITY' THEN err:=array_append(err,'missing current'); END IF;
 IF private.fn_lf_capability_bind_core_v1(e,cap,h2,e)->>'decision'<>'BLOCK_CURRENTNESS_MISMATCH' THEN err:=array_append(err,'currentness'); END IF;
 UPDATE public.lf_operation_execution SET lease_owner='owner' WHERE execution_id=e;
 IF private.fn_lf_capability_bind_core_v1(e,cap,h1,e)->>'decision'<>'BLOCK_ACTIVE_LEASE_UNBOUND' THEN err:=array_append(err,'leased initial'); END IF;
 UPDATE public.lf_operation_execution SET lease_owner=NULL WHERE execution_id=e;
 IF private.fn_lf_capability_bind_core_v1(e,cap,h1,e)->>'decision'<>'BOUND_CURRENT' THEN err:=array_append(err,'initial'); END IF;
 IF private.fn_lf_capability_bind_core_v1(e,cap,h1,e)->>'decision'<>'READY_CURRENT' THEN err:=array_append(err,'current replay'); END IF;
 UPDATE public.lf_capability_current SET version='1.1.0',manifest_sha256=h2 WHERE capability_code=cap;
 IF private.fn_lf_capability_bind_core_v1(e,cap,h2,e)->>'decision'<>'REBOUND_CURRENT' THEN err:=array_append(err,'safe rebind'); END IF;
 INSERT INTO public.lf_operation_execution_steps VALUES(e,'init_execution','STEP_PASS_WITH_EVIDENCE','{}');
 UPDATE public.lf_capability_current SET version='1.2.0',manifest_sha256=h3 WHERE capability_code=cap;
 UPDATE public.lf_operation_execution SET lease_owner='owner' WHERE execution_id=e;
 IF private.fn_lf_capability_bind_core_v1(e,cap,h3,e)->>'decision'<>'BLOCK_ACTIVE_LEASE_STALE_BINDING' THEN err:=array_append(err,'stale lease'); END IF;
 UPDATE public.lf_operation_execution SET lease_owner=NULL WHERE execution_id=e;
 IF private.fn_lf_capability_bind_core_v1(e,cap,h3,e)->>'decision'<>'PIN_BOUND_VERSION' THEN err:=array_append(err,'compatible pin'); END IF;
 UPDATE public.lf_capability_current SET version='2.0.0',manifest_sha256=h4 WHERE capability_code=cap;
 IF private.fn_lf_capability_bind_core_v1(e,cap,h4,e)->>'decision'<>'MIGRATION_REQUIRED' THEN err:=array_append(err,'major migration'); END IF;
 IF NOT EXISTS(SELECT FROM public.lf_capability_binding WHERE execution_id=e AND capability_code=cap AND bound_manifest_sha256=h2 AND rebind_count=1) THEN err:=array_append(err,'canonical pin changed'); END IF;
 IF cardinality(err)>0 THEN RAISE EXCEPTION 'ORDINARY_BINDING_REGRESSION_FAIL %',err; END IF;
END $ordinary$;

-- New compatible source is introduced by declaring a qualified fixture revision, without seeding its pin.
-- Compare central consumer body before and after registration, with two distinct profile codes.
DO $dynamic$
DECLARE
 i integer;
 h jsonb:='{"channel":"PRODUCTO","business":"LF","profile_code":"PROFILE_TEST_A","scope":{"target_type":"DOCUMENT","target_hint":"DOC-NOVEL-2026"},"effect_authority":false,"semantic_request":{"router_action_binding":{"channel_effect_authority":false}}}';
 h2 jsonb; h3 jsonb; body_before text; body_after text; payload jsonb; m jsonb; v_revision text;
 x jsonb; err text[]:='{}'; n bigint; before_steps jsonb; before_binding jsonb; history jsonb; cap text:='FIXTURE_NEW_SOURCE'; signature text:='f47adb96ac46202894c6d522eb4ad9927d4150ad18f9cbf33396bc7c69181940';
BEGIN
 h2:=jsonb_set(h,'{profile_code}','"PROFILE_TEST_B"');
 h3:=jsonb_set(h,'{business}','"SALY"');
 INSERT INTO public.lf_operation_execution VALUES
 ('dynamic-a','EJECUCION_PERFIL_LF','IN_PROGRESS',jsonb_build_object('router_profile_handoff',h,'no_write',true,'read_only',true,'governed_repair_write',false)),
 ('dynamic-b','EJECUCION_PERFIL_LF','IN_PROGRESS',jsonb_build_object('router_profile_handoff',h2,'no_write',true,'read_only',true,'governed_repair_write',false)),
 ('dynamic-other','EJECUCION_PERFIL_LF','IN_PROGRESS',jsonb_build_object('router_profile_handoff',h3,'no_write',true,'read_only',true,'governed_repair_write',false)),
 ('dynamic-race','EJECUCION_PERFIL_LF','IN_PROGRESS',jsonb_build_object('router_profile_handoff',h,'no_write',true,'read_only',true,'governed_repair_write',false)),
 ('dynamic-lease','EJECUCION_PERFIL_LF','IN_PROGRESS',jsonb_build_object('router_profile_handoff',h,'no_write',true,'read_only',true,'governed_repair_write',false)),
 ('dynamic-history','EJECUCION_PERFIL_LF','COMPLETED',jsonb_build_object('router_profile_handoff',h,'no_write',true,'read_only',true,'governed_repair_write',false));
 INSERT INTO public.lf_operation_execution_steps
 SELECT e.execution_id,p.step_id,'STEP_PASS_WITH_EVIDENCE',jsonb_build_object('immutable',p.step_id)
 FROM public.lf_operation_execution e CROSS JOIN public.lf_operation_steps p
 WHERE e.execution_id LIKE 'dynamic-%' AND (p.step_order<=5 OR e.execution_id='dynamic-history');
 INSERT INTO public.lf_operation_execution_steps VALUES('dynamic-a','context_admission','STEP_FAIL','{"diagnosis":"missing source"}');
 SELECT jsonb_agg(to_jsonb(st) ORDER BY step_id) INTO before_steps FROM public.lf_operation_execution_steps st WHERE execution_id='dynamic-a' AND step_id<>'context_admission';
 SELECT to_jsonb(e) INTO history FROM public.lf_operation_execution e WHERE execution_id='dynamic-history';
 INSERT INTO public.lf_capability_binding(execution_id,capability_code,bound_version,bound_manifest_sha256,binding_state,binding_mode) VALUES ('dynamic-a','PRIOR_CAPABILITY','1.0.0',repeat('f',64),'PINNED','PINNED');
 SELECT to_jsonb(b) INTO before_binding FROM public.lf_capability_binding b WHERE execution_id='dynamic-a' AND capability_code='PRIOR_CAPABILITY';
 UPDATE public.lf_operation_execution SET lease_owner='OTHER_ACTOR',lease_expires_at=now()+interval '1 hour' WHERE execution_id='dynamic-lease';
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
 IF private.fn_lf_capability_bind_core_v1('dynamic-a',cap,v_revision,'dynamic-a')->>'decision' IS DISTINCT FROM 'LEGACY_EXECUTION_MIGRATION_GATE'
 THEN err:=array_append(err,'ordinary legacy gate weakened'); END IF;
 -- Negative first-use cases must never create a binding.
 UPDATE public.lf_capability_registry SET entry_guard_required=true WHERE capability_code=cap;
 x:=public.lf_profile_execution_channel_context_v1('dynamic-a','{}',h);
 IF x#>>'{binding,decision}' IS DISTINCT FROM 'BLOCK_ORCHESTRATOR_ENTRY_GUARD_REQUIRED' THEN err:=array_append(err,'entry guard'); END IF;
 UPDATE public.lf_capability_registry SET entry_guard_required=false WHERE capability_code=cap;
 x:=public.lf_profile_execution_channel_context_v1('dynamic-lease','{}',h);
 IF x#>>'{binding,decision}' IS DISTINCT FROM 'BLOCK_ACTIVE_STAGE_OR_SCOPE' THEN err:=array_append(err,'lease guard'); END IF;
 x:=public.lf_profile_execution_channel_context_v1('dynamic-a','{"hard_limit_tokens":1}',h);
 IF x->>'blocking_code' IS DISTINCT FROM 'BLOCK_PRODUCT_CHANNEL_CONTEXT_BUDGET_RED' THEN err:=array_append(err,'first-use budget'); END IF;
 IF EXISTS(SELECT FROM public.lf_capability_binding WHERE capability_code=cap) THEN err:=array_append(err,'negative wrote pin'); END IF;
 -- No fixture pin: the real candidate discovers and binds after five clean steps and one failure.
 FOR i IN 1..2 LOOP
   x:=public.lf_profile_execution_channel_context_v1(CASE i WHEN 1 THEN 'dynamic-a' ELSE 'dynamic-b' END,'{}',CASE i WHEN 1 THEN h ELSE h2 END);
   IF x->>'status' IS DISTINCT FROM 'READY' OR x#>>'{context_capsule,channel_context,product_context,subject_ref}' IS DISTINCT FROM 'DOC-NOVEL-2026'
      OR x#>>'{context_capsule,channel_context,product_context,manifest_sha256}' IS DISTINCT FROM v_revision
      OR x#>>'{context_capsule,channel_context,product_context,effect_authority}' IS DISTINCT FROM 'false'
      OR x#>>'{context_capsule,channel_context,product_context,material_sha256}' IS DISTINCT FROM private.lf_component_digest_v1(payload)
   THEN err:=array_append(err,'dynamic source admission profile '||i||' '||(x->>'status')); END IF;
   IF NOT EXISTS(SELECT FROM public.lf_capability_binding WHERE execution_id=CASE i WHEN 1 THEN 'dynamic-a' ELSE 'dynamic-b' END
      AND capability_code=cap AND bound_manifest_sha256=v_revision AND binding_state='PINNED'
      AND step_count_at_bind=CASE i WHEN 1 THEN 6 ELSE 5 END AND rebind_count=0)
   THEN err:=array_append(err,'missing exact late pin '||i); END IF;
 END LOOP;
 -- Same run's persisted predecessor rows and existing pin are not rewritten.
 IF before_steps IS DISTINCT FROM (SELECT jsonb_agg(to_jsonb(st) ORDER BY step_id) FROM public.lf_operation_execution_steps st WHERE execution_id='dynamic-a' AND step_id<>'context_admission')
 OR before_binding IS DISTINCT FROM (SELECT to_jsonb(b) FROM public.lf_capability_binding b WHERE execution_id='dynamic-a' AND capability_code='PRIOR_CAPABILITY')
 THEN err:=array_append(err,'prior evidence or pin mutated'); END IF;
 -- Model the existing recorder boundary explicitly: use the real event and digest, then
 -- exercise the published cursor. This isolated port is not a production recorder receipt.
 SELECT public.lf_profile_execution_channel_context_v1('dynamic-a','{}',h) INTO x;
 UPDATE public.lf_operation_execution_steps SET status='STEP_PASS_WITH_EVIDENCE',evidence_payload=x
 WHERE execution_id='dynamic-a' AND step_id='context_admission';
 IF private.lf_execution_cursor_v1('dynamic-a')->>'next_step' IS DISTINCT FROM 'research_baseline_freeze'
   OR x->>'context_receipt_digest' IS DISTINCT FROM 'sha256:'||private.lf_component_digest_v1(x->'context_capsule')
 THEN err:=array_append(err,'same cursor and receipt'); END IF;
 x:=public.lf_profile_execution_channel_context_v1('dynamic-history','{}',h);
 IF x->>'status' IS DISTINCT FROM 'BLOCKED' OR history IS DISTINCT FROM (SELECT to_jsonb(e) FROM public.lf_operation_execution e WHERE execution_id='dynamic-history')
 OR EXISTS(SELECT FROM public.lf_capability_binding WHERE execution_id='dynamic-history') THEN err:=array_append(err,'terminal history modified'); END IF;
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
 RAISE NOTICE 'PROFILE_PROGRESSIVE_CONTEXT_PG17_PASS: 1 first-use, 2 same cursor/receipt port, 3 prior evidence/pin, 5 scope/qualification/lease/guard/budget, 6 terminal history';
END $dynamic$;
