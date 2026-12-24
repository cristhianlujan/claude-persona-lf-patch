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


DO $roles$ BEGIN
  IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role NOLOGIN; END IF;
  IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon NOLOGIN; END IF;
  IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated NOLOGIN; END IF;
  IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='supabase_read_only_user') THEN CREATE ROLE supabase_read_only_user NOLOGIN; END IF;
END $roles$;
ALTER TABLE public.lf_capability_registry ADD COLUMN capability_name text, ADD COLUMN capability_kind text,
 ADD COLUMN owner_scope text, ADD COLUMN description text, ADD COLUMN created_by_execution_id text, ADD COLUMN updated_by_execution_id text;
ALTER TABLE public.lf_capability_version_registry ADD COLUMN version_minor int,ADD COLUMN version_patch int,
 ADD COLUMN source_ref text,ADD COLUMN docs_ref text,ADD COLUMN validator_ref text,ADD COLUMN created_by_execution_id text;
ALTER TABLE public.lf_capability_current ADD COLUMN previous_version text,ADD COLUMN promoted_at timestamptz DEFAULT now(),
 ADD COLUMN promoted_by_execution_id text,ADD COLUMN promotion_reason text;
ALTER TABLE public.lf_operation_execution ADD COLUMN target_type text,ADD COLUMN target_repo text,ADD COLUMN target_code text,ADD COLUMN target_path text;
ALTER TABLE public.lf_operation_execution_steps ADD COLUMN step_order int;
ALTER TABLE public.lf_operation_step_judge_bindings ADD COLUMN step_order int;
-- Existing transport authority is an isolated port; the real component Train guard
-- will still inspect exact preflight, reserved digest, actor, path and revision.
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(p_id text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('code',CASE WHEN EXISTS (SELECT FROM public.lf_operation_execution e
   WHERE execution_id=p_id AND operation_code='ACTUALIZACION_DB_LF' AND target_type='MIGRATION'
   AND status='IN_PROGRESS' AND manifest->>'producer'='lf-migration-merge-train')
 THEN 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' ELSE 'BLOCKED' END)$$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,manifest,target_type,target_repo,target_code,target_path)
 VALUES('EXEC-DB-TRAIN-PR6969-20261223043000-R10001','ACTUALIZACION_DB_LF','IN_PROGRESS',
 '{"producer":"lf-migration-merge-train","pr":"6969","train_run_id":"10001"}','MIGRATION',
 'cristhianlujan/claude-persona-lf-patch','20261223043000_lf_profile_typed_context_v1',
 'supabase/migrations/20261223043000_lf_profile_typed_context_v1.sql');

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

-- Real-source stage integration: exact live qualification/promotion function preimages.
-- Synthetic legacy test offers are no longer eligible in this isolated second campaign.
UPDATE public.lf_capability_registry SET status='RETIRED' WHERE capability_code='FIXTURE_NEW_SOURCE';
CREATE TABLE public.lf_operation_effect_guard(execution_id text,effect_scope text,effect_request_sha256 text,dispatch_key text,state text DEFAULT 'RESERVED'::text,receipt jsonb,reserved_at timestamp with time zone DEFAULT now(),resolved_at timestamp with time zone,created_by_execution_id text,updated_by_execution_id text,created_at timestamp with time zone DEFAULT now(),updated_at timestamp with time zone DEFAULT now());
CREATE TABLE public.lf_qualification_receipts(qualification_id uuid DEFAULT gen_random_uuid(),subject_type text,subject_code text,subject_ref text,revision_sha256 text,classification_fingerprint text,lifecycle_state_code text DEFAULT 'QUAL_UNQUALIFIED',suite_set_fingerprint text,suite_run_ids uuid[] DEFAULT '{}'::uuid[],independent_review_ref jsonb DEFAULT '{}'::jsonb,rollback_receipt jsonb DEFAULT '{}'::jsonb,findings jsonb DEFAULT '[]'::jsonb,qualified_at timestamp with time zone,invalidated_at timestamp with time zone,created_at timestamp with time zone DEFAULT now(),updated_at timestamp with time zone DEFAULT now(),created_by_execution_id text DEFAULT 'UNKNOWN'::text,updated_by_execution_id text,qualification_authority text,qualification_input jsonb,qualification_result jsonb,source_execution_id text);
CREATE TABLE public.lf_test_artifacts(artifact_id uuid DEFAULT gen_random_uuid(),suite_run_id uuid,test_run_id uuid,artifact_type text,name text,storage_provider text,storage_ref text,sha256 text,mime_type text,size_bytes bigint,metadata jsonb DEFAULT '{}'::jsonb,created_at timestamp with time zone DEFAULT now(),created_by_execution_id text DEFAULT 'UNKNOWN'::text,updated_by_execution_id text,updated_at timestamp with time zone);
CREATE TABLE public.lf_test_requirement_bindings(binding_code text,subject_type text,subject_code text,characteristic_code text,suite_code text,required boolean DEFAULT true,min_pass_rate numeric(6,5) DEFAULT 1.0,false_pass_tolerance integer DEFAULT 0,independent_review_required boolean DEFAULT false,rollback_required boolean DEFAULT false,currentness_mode text DEFAULT 'EXACT_REVISION'::text,activation_condition jsonb DEFAULT '{"type": "ALWAYS"}'::jsonb,effective_from timestamp with time zone DEFAULT now(),status text DEFAULT 'PENDING'::text,created_at timestamp with time zone DEFAULT now(),updated_at timestamp with time zone DEFAULT now(),created_by_execution_id text DEFAULT 'UNKNOWN'::text,updated_by_execution_id text);
CREATE TABLE public.lf_test_runs(test_run_id uuid DEFAULT gen_random_uuid(),suite_run_id uuid,suite_code text,test_code text,execution_id text,operation_code text,rule_codes text[] DEFAULT '{}'::text[],story_code text,contract_codes text[] DEFAULT '{}'::text[],environment text,application_version text,commit_sha text,rule_set_version text,executor_type text,executor_name text,attempt_no integer DEFAULT 1,status text DEFAULT 'QUEUED'::text,input_payload jsonb DEFAULT '{}'::jsonb,expected_output jsonb DEFAULT '{}'::jsonb,actual_output jsonb DEFAULT '{}'::jsonb,error_code text,error_detail text,severity text DEFAULT 'MEDIUM'::text,started_at timestamp with time zone,completed_at timestamp with time zone,duration_ms bigint,evidence_payload jsonb DEFAULT '{}'::jsonb,metadata jsonb DEFAULT '{}'::jsonb,created_at timestamp with time zone DEFAULT now(),updated_at timestamp with time zone DEFAULT now(),created_by_execution_id text DEFAULT 'UNKNOWN'::text,updated_by_execution_id text);
CREATE TABLE public.lf_test_suite_cases(suite_code text,test_code text,test_order integer,story_code text,rule_codes text[] DEFAULT '{}'::text[],title text,test_type text,execution_mode text DEFAULT 'AUTOMATED'::text,severity text DEFAULT 'MEDIUM'::text,preconditions jsonb DEFAULT '[]'::jsonb,input_payload jsonb DEFAULT '{}'::jsonb,expected_output jsonb DEFAULT '{}'::jsonb,prohibited_output jsonb DEFAULT '{}'::jsonb,status text DEFAULT 'CANDIDATO'::text,metadata jsonb DEFAULT '{}'::jsonb,created_at timestamp with time zone DEFAULT now(),updated_at timestamp with time zone DEFAULT now(),created_by_execution_id text DEFAULT 'UNKNOWN'::text,updated_by_execution_id text);
CREATE TABLE public.lf_test_suite_runs(suite_run_id uuid DEFAULT gen_random_uuid(),suite_code text,execution_id text,environment text,application_version text,commit_sha text,rule_set_version text,executor_type text,executor_name text,status text DEFAULT 'QUEUED'::text,started_at timestamp with time zone,completed_at timestamp with time zone,duration_ms bigint,tests_total integer DEFAULT 0,tests_passed integer DEFAULT 0,tests_failed integer DEFAULT 0,tests_blocked integer DEFAULT 0,tests_review_required integer DEFAULT 0,rules_covered text[] DEFAULT '{}'::text[],stories_covered text[] DEFAULT '{}'::text[],contracts_covered text[] DEFAULT '{}'::text[],manifest jsonb DEFAULT '{}'::jsonb,created_at timestamp with time zone DEFAULT now(),updated_at timestamp with time zone DEFAULT now(),metadata jsonb DEFAULT '{}'::jsonb,created_by_execution_id text DEFAULT 'UNKNOWN'::text,updated_by_execution_id text);
CREATE TABLE public.lf_test_suites(suite_code text,module_code text,name text,version text,status text DEFAULT 'CANDIDATO'::text,rule_set_code text,execution_policy jsonb DEFAULT '{}'::jsonb,metadata jsonb DEFAULT '{}'::jsonb,created_at timestamp with time zone DEFAULT now(),updated_at timestamp with time zone DEFAULT now(),created_by_execution_id text DEFAULT 'UNKNOWN'::text,updated_by_execution_id text);
CREATE TABLE lf_ops.estados_transiciones(entity_type text,from_state_code text,action_code text,to_state_code text,status text);
CREATE TABLE lf_ops.estados_catalogo(entity_type text,state_code text,status text,is_terminal boolean);
INSERT INTO lf_ops.estados_catalogo SELECT 'QUALIFICATION_LIFECYCLE',v,'VIGENTE',false FROM unnest(ARRAY['QUAL_UNQUALIFIED','QUAL_QUALIFYING','QUAL_QUALIFIED','QUAL_STALE','QUAL_FAILED']) v;
INSERT INTO lf_ops.estados_transiciones VALUES
 ('QUALIFICATION_LIFECYCLE','QUAL_UNQUALIFIED','START_QUALIFICATION','QUAL_QUALIFYING','VIGENTE'),
 ('QUALIFICATION_LIFECYCLE','QUAL_QUALIFYING','PASS_QUALIFICATION','QUAL_QUALIFIED','VIGENTE'),
 ('QUALIFICATION_LIFECYCLE','QUAL_QUALIFIED','INVALIDATE_QUALIFICATION','QUAL_STALE','VIGENTE');
CREATE TABLE private.lf_component_types_v1(component_type text,qualification_subject_type text);
CREATE TABLE private.lf_component_revisions_v1(component_type text,component_code text,revision_sha256 text,contract_sha256 text);
SET check_function_bodies=off;
CREATE OR REPLACE FUNCTION public.fn_lf_capability_promote_v1(p_capability_code text, p_version text, p_expected_current_manifest_sha256 text, p_actor_execution_id text, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_version public.lf_capability_version_registry%rowtype;
  v_current public.lf_capability_current%rowtype;
  v_had_current boolean := false;
begin
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_capability_code, 0));
  select * into v_version from public.lf_capability_version_registry where capability_code=p_capability_code and version=p_version;
  if not found then
    return jsonb_build_object('ready',false,'decision','BLOCK_VERSION_NOT_FOUND','capability_code',p_capability_code,'version',p_version);
  end if;
  select * into v_current from public.lf_capability_current where capability_code=p_capability_code;
  v_had_current := found;
  if v_had_current and p_expected_current_manifest_sha256 is not null and v_current.manifest_sha256 <> p_expected_current_manifest_sha256 then
    return jsonb_build_object('ready',false,'decision','BLOCK_CURRENTNESS_MISMATCH','expected',p_expected_current_manifest_sha256,'observed',v_current.manifest_sha256);
  end if;
  insert into public.lf_capability_current as c(capability_code,version,manifest_sha256,previous_version,promoted_at,promoted_by_execution_id,promotion_reason)
  values (p_capability_code,p_version,v_version.manifest_sha256,case when v_had_current then v_current.version else null end,now(),p_actor_execution_id,p_reason)
  on conflict (capability_code) do update set
    previous_version = case when c.version = excluded.version then c.previous_version else c.version end,
    version = excluded.version,
    manifest_sha256 = excluded.manifest_sha256,
    promoted_at = excluded.promoted_at,
    promoted_by_execution_id = excluded.promoted_by_execution_id,
    promotion_reason = excluded.promotion_reason;
  return jsonb_build_object('ready',true,'decision',case when v_had_current and v_current.version=p_version then 'CURRENT_UNCHANGED' else 'PROMOTED_CURRENT' end,'capability_code',p_capability_code,'version',p_version,'manifest_sha256',v_version.manifest_sha256,'previous_version',case when v_had_current then v_current.version else null end);
end;
$function$
;
CREATE OR REPLACE FUNCTION private.lf_component_proof_v1(p_subject_type text, p_subject text, p_revision text, p_contract text, p_suite_runs uuid[])
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  WITH requirements AS MATERIALIZED (
    SELECT b.suite_code, b.independent_review_required, b.rollback_required,
      public.lf_test_suite_revision_sha256_v1(b.suite_code) AS suite_revision
      FROM public.lf_test_requirement_bindings b
     WHERE b.subject_type=p_subject_type AND b.subject_code=p_subject
       AND b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
       AND (p_subject_type<>'CAPABILITY' OR public.lf_test_requirement_applies_v1(b.binding_code,p_subject_type,p_subject,p_revision))
  ), proven AS (
    SELECT s.suite_run_id, s.suite_code
      FROM requirements b JOIN public.lf_test_suite_runs s USING (suite_code)
     WHERE s.suite_run_id=ANY(p_suite_runs)
       AND b.independent_review_required IS FALSE AND b.rollback_required IS FALSE
       AND s.status='PASSED' AND s.tests_total>=2 AND s.tests_passed=s.tests_total
       AND s.tests_failed=0 AND s.tests_blocked=0 AND s.tests_review_required=0
       AND s.executor_type='GITHUB_ACTIONS_NORMALIZED_CI' AND s.commit_sha ~ '^[0-9a-f]{40}$'
       AND s.manifest->'exact_case_set'='true'::jsonb
       AND s.manifest->>'external_ci_evidence_sha256' ~ '^[0-9a-f]{64}$'
       AND s.metadata->>'recorder'='lf_record_external_ci_suite_evidence_v1'
       AND EXISTS (SELECT 1 FROM public.lf_test_artifacts a WHERE a.suite_run_id=s.suite_run_id
         AND a.artifact_type='CI_RUN' AND a.sha256=s.manifest->>'external_ci_evidence_sha256'
         AND a.storage_ref=s.manifest->>'source_ref')
       -- Every active case of the suite must have been executed in this run;
       -- tests_total alone is self-reported by the run.
       AND NOT EXISTS (SELECT 1 FROM public.lf_test_suite_cases c2
         WHERE c2.suite_code=s.suite_code AND c2.status IN ('CANDIDATO','ACTIVE','VIGENTE')
           AND NOT EXISTS (SELECT 1 FROM public.lf_test_runs t2
             WHERE t2.suite_run_id=s.suite_run_id AND t2.suite_code=s.suite_code AND t2.test_code=c2.test_code))
       AND (
         SELECT count(DISTINCT t.test_code)=s.tests_total
           AND count(*)=s.tests_total
           AND bool_and((t.status='PASS' AND t.commit_sha=s.commit_sha
             AND t.actual_output->>'subject_code'=p_subject
             AND t.actual_output->>'revision_sha256'=p_revision
             AND t.actual_output->>'contract_sha256'=p_contract
             AND t.actual_output->>'suite_revision_sha256'=b.suite_revision
             AND t.evidence_payload->>'external_ci_evidence_sha256'=s.manifest->>'external_ci_evidence_sha256') IS TRUE)
           AND bool_or(c.metadata->>'qualification_role'='POSITIVE')
           AND bool_or(c.metadata->>'qualification_role'='NEGATIVE')
         FROM public.lf_test_runs t JOIN public.lf_test_suite_cases c USING (suite_code,test_code)
         WHERE t.suite_run_id=s.suite_run_id AND t.suite_code=s.suite_code
           AND c.status IN ('CANDIDATO','ACTIVE','VIGENTE')
       )
  )
  SELECT EXISTS (SELECT 1 FROM requirements)
    AND cardinality(p_suite_runs)=(SELECT count(*) FROM proven)
    AND NOT EXISTS (SELECT 1 FROM requirements b
      WHERE (SELECT count(*) FROM proven p WHERE p.suite_code=b.suite_code)<>1);
$function$
;
CREATE OR REPLACE FUNCTION private.lf_component_qualification_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE
  old_component text;
  new_component text;
  passed text;
BEGIN
  IF TG_OP <> 'INSERT' THEN
    old_component := private.lf_component_subject_type_v1(OLD.subject_type,OLD.subject_code,OLD.revision_sha256);
  END IF;
  IF TG_OP <> 'DELETE' THEN
    new_component := private.lf_component_subject_type_v1(NEW.subject_type,NEW.subject_code,NEW.revision_sha256);
  END IF;
  IF TG_OP <> 'INSERT' AND old_component IS NULL
     AND (OLD.subject_type='CAPABILITY' OR OLD.subject_type IN (SELECT qualification_subject_type FROM private.lf_component_types_v1)) THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_SUBJECT_UNKNOWN';
  END IF;
  IF TG_OP <> 'DELETE' AND new_component IS NULL
     AND (NEW.subject_type='CAPABILITY' OR NEW.subject_type IN (SELECT qualification_subject_type FROM private.lf_component_types_v1)) THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_SUBJECT_UNKNOWN';
  END IF;
  IF old_component IS NULL AND new_component IS NULL THEN
    RETURN CASE WHEN TG_OP='DELETE' THEN OLD ELSE NEW END;
  END IF;
  IF TG_OP='DELETE' THEN RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_DELETE_FORBIDDEN'; END IF;
  IF TG_OP='INSERT' THEN
    IF NEW.qualification_authority IS DISTINCT FROM 'LF_COMPONENT_QUALIFICATION_V1'
       OR NEW.qualified_at IS NOT NULL OR NEW.invalidated_at IS NOT NULL
       OR NEW.created_by_execution_id IS DISTINCT FROM NEW.source_execution_id
       OR NEW.qualification_input IS DISTINCT FROM jsonb_build_object('schema_version','LF_COMPONENT_QUALIFICATION_INPUT_V1',
            'component_type',new_component,'component_code',NEW.subject_code,'revision_sha256',NEW.revision_sha256,
            'contract_sha256',NEW.classification_fingerprint,'train_execution_id',NEW.created_by_execution_id)
       OR (CASE WHEN new_component='CAPABILITY' THEN
            NEW.subject_ref IS DISTINCT FROM 'supabase://public/lf_capability_version_registry/'||NEW.subject_code
            OR NOT EXISTS (
              SELECT 1 FROM public.lf_capability_version_registry v
              JOIN public.lf_capability_registry c USING (capability_code)
              WHERE v.capability_code=NEW.subject_code AND v.manifest_sha256=NEW.revision_sha256
                AND v.release_state='RELEASED' AND c.status='ACTIVE'
                AND jsonb_typeof(v.manifest->'contract')='object'
                AND private.lf_component_digest_v1(v.manifest->'contract')=NEW.classification_fingerprint)
          ELSE NOT EXISTS (
            SELECT 1 FROM private.lf_component_revisions_v1 r WHERE r.component_type=new_component
              AND r.component_code=NEW.subject_code AND r.revision_sha256=NEW.revision_sha256
              AND r.contract_sha256=NEW.classification_fingerprint)
          END)
       OR EXISTS (SELECT 1 FROM public.lf_qualification_receipts q WHERE q.created_by_execution_id=NEW.created_by_execution_id
            AND q.qualification_authority='LF_COMPONENT_QUALIFICATION_V1')
       OR NOT private.lf_component_train_authorized_v1(NEW.created_by_execution_id,'QUALIFY',new_component,NEW.revision_sha256) THEN
      RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_STAGE_INVALID';
    END IF;
    RETURN NEW;
  END IF;
  IF old_component IS DISTINCT FROM new_component
     OR (to_jsonb(OLD) - ARRAY['lifecycle_state_code','qualified_at','invalidated_at','updated_at','updated_by_execution_id'])
        IS DISTINCT FROM (to_jsonb(NEW) - ARRAY['lifecycle_state_code','qualified_at','invalidated_at','updated_at','updated_by_execution_id']) THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_IMMUTABLE_BINDING';
  END IF;
  IF OLD.invalidated_at IS NOT NULL THEN RAISE EXCEPTION 'LF_COMPONENT_REVOCATION_IRREVERSIBLE'; END IF;
  passed := public.lf_lifecycle_action_target_state_v1('QUALIFICATION_LIFECYCLE','PASS_QUALIFICATION');
  IF NEW.invalidated_at IS NOT NULL THEN
    IF NEW.lifecycle_state_code IS DISTINCT FROM public.lf_lifecycle_action_target_state_v1('QUALIFICATION_LIFECYCLE','INVALIDATE_QUALIFICATION')
       OR NEW.updated_by_execution_id IS NOT DISTINCT FROM OLD.created_by_execution_id
       OR EXISTS (SELECT 1 FROM public.lf_qualification_receipts q WHERE q.updated_by_execution_id=NEW.updated_by_execution_id
            AND q.invalidated_at IS NOT NULL)
       OR NOT private.lf_component_train_authorized_v1(NEW.updated_by_execution_id,'REVOKE',new_component,NEW.revision_sha256) THEN
      RAISE EXCEPTION 'LF_COMPONENT_REVOCATION_AUTHORITY_REQUIRED';
    END IF;
    RETURN NEW;
  END IF;
  IF NEW.updated_by_execution_id IS DISTINCT FROM OLD.created_by_execution_id
     OR NOT private.lf_component_train_authorized_v1(NEW.updated_by_execution_id,'QUALIFY',new_component,NEW.revision_sha256)
     OR (NEW.lifecycle_state_code = passed) IS DISTINCT FROM (NEW.qualified_at IS NOT NULL)
     OR (NEW.lifecycle_state_code = passed AND OLD.lifecycle_state_code <> passed
         AND private.lf_component_proof_v1(NEW.subject_type,NEW.subject_code,NEW.revision_sha256,NEW.classification_fingerprint,NEW.suite_run_ids) IS NOT TRUE) THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_TRANSITION_UNAUTHORIZED';
  END IF;
  RETURN NEW;
END $function$
;
CREATE OR REPLACE FUNCTION private.lf_component_qualify_v1(p_type text, p_code text, p_revision text, p_suite_runs uuid[], p_train text)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE
  contract_sha text;
  subject_ref text;
  subject_type text;
  qualified uuid;
BEGIN
  IF NOT private.lf_component_train_authorized_v1(p_train,'QUALIFY',p_type,p_revision) THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_AUTHORITY_REQUIRED';
  END IF;
  IF p_type='CAPABILITY' THEN
    subject_type := 'CAPABILITY';
    subject_ref := 'supabase://public/lf_capability_version_registry/'||p_code;
    SELECT private.lf_component_digest_v1(v.manifest->'contract') INTO contract_sha
      FROM public.lf_capability_version_registry v
      JOIN public.lf_capability_registry c USING (capability_code)
      WHERE v.capability_code=p_code AND v.manifest_sha256=p_revision
        AND v.release_state='RELEASED' AND c.status='ACTIVE'
        AND jsonb_typeof(v.manifest->'contract')='object';
  ELSE
    subject_ref := 'supabase://private/lf_component_revisions_v1/'||p_type||'/'||p_code;
    SELECT qualification_subject_type INTO STRICT subject_type
      FROM private.lf_component_types_v1 WHERE component_type=p_type;
    SELECT contract_sha256 INTO STRICT contract_sha FROM private.lf_component_revisions_v1
      WHERE component_type=p_type AND component_code=p_code AND revision_sha256=p_revision;
    IF private.lf_component_compatibility_v1(p_type,p_code,p_revision)->'compatible' IS DISTINCT FROM 'true'::jsonb THEN
      RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_PROOF_INVALID';
    END IF;
  END IF;
  IF contract_sha IS NULL
     OR private.lf_component_proof_v1(subject_type,p_code,p_revision,contract_sha,p_suite_runs) IS NOT TRUE THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_PROOF_INVALID';
  END IF;
  INSERT INTO public.lf_qualification_receipts
    (subject_type,subject_code,subject_ref,revision_sha256,classification_fingerprint,
     suite_set_fingerprint,suite_run_ids,source_execution_id,qualification_authority,created_by_execution_id,qualification_input)
    VALUES (subject_type,p_code,subject_ref,p_revision,contract_sha,
      public.lf_required_test_suite_fingerprint_v1(subject_type,p_code,p_revision),p_suite_runs,p_train,'LF_COMPONENT_QUALIFICATION_V1',p_train,
      jsonb_build_object('schema_version','LF_COMPONENT_QUALIFICATION_INPUT_V1','component_type',p_type,'component_code',p_code,
        'revision_sha256',p_revision,'contract_sha256',contract_sha,'train_execution_id',p_train))
    RETURNING qualification_id INTO qualified;
  UPDATE public.lf_qualification_receipts SET lifecycle_state_code=public.lf_lifecycle_resolve_transition_v1(
    'QUALIFICATION_LIFECYCLE',lifecycle_state_code,'START_QUALIFICATION'),updated_by_execution_id=p_train
    WHERE qualification_id=qualified;
  UPDATE public.lf_qualification_receipts SET lifecycle_state_code=public.lf_lifecycle_resolve_transition_v1(
    'QUALIFICATION_LIFECYCLE',lifecycle_state_code,'PASS_QUALIFICATION'),qualified_at=clock_timestamp(),updated_by_execution_id=p_train
    WHERE qualification_id=qualified;
  RETURN qualified;
END $function$
;
CREATE OR REPLACE FUNCTION private.lf_component_subject_type_v1(p_subject_type text, p_code text, p_revision text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
  SELECT r.component_type FROM private.lf_component_revisions_v1 r
    JOIN private.lf_component_types_v1 t USING (component_type)
   WHERE p_subject_type<>'CAPABILITY' AND t.qualification_subject_type=p_subject_type
     AND r.component_code=p_code AND r.revision_sha256=p_revision
  UNION ALL
  SELECT 'CAPABILITY'
    FROM public.lf_capability_version_registry v
   WHERE p_subject_type='CAPABILITY' AND v.capability_code=p_code AND v.manifest_sha256=p_revision;
$function$
;
CREATE OR REPLACE FUNCTION private.lf_component_train_authorized_v1(p_train text, p_action text, p_type text, p_revision text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  SELECT coalesce(p_action IN ('QUALIFY','ACTIVATE','REVOKE') AND p_type ~ '^[A-Z][A-Z0-9_]*$'
    AND p_revision ~ '^[0-9a-f]{64}$'
    AND current_user=(SELECT pg_get_userbyid(relowner) FROM pg_class WHERE oid='public.lf_qualification_receipts'::regclass)
    AND EXISTS (
    SELECT 1 FROM public.lf_operation_execution e
      JOIN public.lf_operation_execution_steps s ON s.execution_id=e.execution_id AND s.step_id='preflight'
      JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=e.operation_code
        AND b.step_id=s.step_id AND b.step_order=s.step_order AND b.status='ACTIVE_ENFORCEMENT' AND b.clean_result_value=s.status
      JOIN public.lf_operation_effect_guard g ON g.execution_id=e.execution_id
        AND g.effect_scope='MIGRATION:'||left(e.target_code,14) AND g.state='RESERVED'
        AND g.effect_request_sha256=s.evidence_payload#>>'{exact_target,source_sha256}'
    WHERE e.execution_id=p_train AND e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
      AND e.status='IN_PROGRESS' AND e.manifest->>'producer'='lf-migration-merge-train'
      AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
      AND substr(e.target_code,15)='_lf_component_'||lower(p_action)||'_'||lower(p_type)||'_'||p_revision
      AND left(e.target_code,14) ~ '^[0-9]{14}$'
      AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
      AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
      AND s.evidence_payload#>>'{exact_target,target_path}'=e.target_path
      AND s.evidence_payload#>>'{exact_target,repository}'=e.target_repo
      AND s.evidence_payload#>>'{exact_target,head_sha}'=e.manifest->>'head_sha'
      AND public.lf_router_downstream_authority_validate_v1(e.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID'
  ), false);
$function$
;
CREATE OR REPLACE FUNCTION public.lf_lifecycle_action_target_state_v1(p_entity_type text, p_action_code text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v_count int; v_state text; BEGIN SELECT count(DISTINCT t.to_state_code),min(t.to_state_code) INTO v_count,v_state FROM lf_ops.estados_transiciones t JOIN lf_ops.estados_catalogo s ON s.state_code=t.to_state_code AND s.entity_type=t.entity_type AND s.status='VIGENTE' WHERE t.entity_type=p_entity_type AND t.action_code=p_action_code AND t.status='VIGENTE'; IF v_count<>1 THEN RAISE EXCEPTION 'LF_LIFECYCLE_ACTION_TARGET_NOT_UNIQUE:%:%:%',p_entity_type,p_action_code,v_count; END IF; RETURN v_state; END $function$
;
CREATE OR REPLACE FUNCTION public.lf_lifecycle_resolve_transition_v1(p_entity_type text, p_from_state text, p_action_code text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$ SELECT public.lf_lifecycle_transition_spec_v1(p_entity_type,p_from_state,p_action_code)->>'to_state_code' $function$
;
CREATE OR REPLACE FUNCTION public.lf_lifecycle_transition_spec_v1(p_entity_type text, p_from_state text, p_action_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v_count int; v_spec jsonb; BEGIN
 SELECT count(*) INTO v_count FROM lf_ops.estados_transiciones t JOIN lf_ops.estados_catalogo s ON s.state_code=t.to_state_code AND s.entity_type=t.entity_type AND s.status='VIGENTE' WHERE t.entity_type=p_entity_type AND t.from_state_code=p_from_state AND t.action_code=p_action_code AND t.status='VIGENTE';
 IF v_count<>1 THEN RAISE EXCEPTION 'LF_LIFECYCLE_ACTION_TRANSITION_NOT_UNIQUE:%:%:%:%',p_entity_type,p_from_state,p_action_code,v_count; END IF;
 SELECT to_jsonb(t)||jsonb_build_object('target_is_terminal',s.is_terminal) INTO v_spec FROM lf_ops.estados_transiciones t JOIN lf_ops.estados_catalogo s ON s.state_code=t.to_state_code AND s.entity_type=t.entity_type AND s.status='VIGENTE' WHERE t.entity_type=p_entity_type AND t.from_state_code=p_from_state AND t.action_code=p_action_code AND t.status='VIGENTE' LIMIT 1; RETURN v_spec;
END $function$
;
CREATE OR REPLACE FUNCTION public.lf_qualification_current_v1(p_subject_type text, p_subject_code text, p_revision_sha256 text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE q public.lf_qualification_receipts%rowtype; qs text; fp text; sid bigint; req_count int;
BEGIN
 qs:=public.lf_lifecycle_action_target_state_v1('QUALIFICATION_LIFECYCLE','PASS_QUALIFICATION');
 SELECT count(*) INTO req_count FROM public.lf_test_requirement_bindings b
 WHERE b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
   AND b.subject_type=p_subject_type AND (b.subject_code='*' OR b.subject_code=p_subject_code)
   AND public.lf_test_requirement_applies_v1(b.binding_code,p_subject_type,p_subject_code,p_revision_sha256);
 IF req_count=0 THEN RETURN false; END IF;
 SELECT * INTO q FROM public.lf_qualification_receipts
 WHERE subject_type=p_subject_type AND subject_code=p_subject_code AND revision_sha256=p_revision_sha256
   AND lifecycle_state_code=qs AND invalidated_at IS NULL
 ORDER BY qualified_at DESC NULLS LAST,created_at DESC LIMIT 1;
 IF NOT FOUND THEN RETURN false; END IF;
 fp:=public.lf_required_test_suite_fingerprint_v1(p_subject_type,p_subject_code,p_revision_sha256);
 IF q.suite_set_fingerprint IS DISTINCT FROM fp THEN RETURN false; END IF;
 -- Normalized component evidence binds identity at case level, not at
 -- suite-run metadata level. Reuse the exact proof predicate used on issuance.
 IF p_subject_type='CAPABILITY' THEN
   IF q.qualification_authority IS DISTINCT FROM 'LF_COMPONENT_QUALIFICATION_V1'
      OR q.qualified_at IS NULL OR q.classification_fingerprint !~ '^[0-9a-f]{64}$'
      OR q.suite_run_ids IS NULL THEN RETURN false; END IF;
   RETURN private.lf_component_proof_v1(p_subject_type,p_subject_code,p_revision_sha256,
     q.classification_fingerprint,q.suite_run_ids) IS TRUE;
 END IF;
 IF p_subject_type='STRATEGY' THEN
   SELECT id INTO sid FROM public.lf_strategy_snapshots WHERE snapshot_code=p_subject_code ORDER BY id DESC LIMIT 1;
   IF sid IS NULL OR q.classification_fingerprint IS DISTINCT FROM public.lf_strategy_classification_fingerprint_v1(sid) THEN RETURN false; END IF;
 END IF;
 IF EXISTS(
   SELECT 1 FROM public.lf_test_requirement_bindings b
   WHERE b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
     AND b.subject_type=p_subject_type AND (b.subject_code='*' OR b.subject_code=p_subject_code)
     AND public.lf_test_requirement_applies_v1(b.binding_code,p_subject_type,p_subject_code,p_revision_sha256)
     AND NOT EXISTS(
       SELECT 1 FROM public.lf_test_suite_runs sr
       WHERE sr.suite_run_id=ANY(q.suite_run_ids) AND sr.suite_code=b.suite_code AND sr.status='PASSED'
         AND sr.metadata->>'subject_type'=p_subject_type
         AND sr.metadata->>'subject_code'=p_subject_code
         AND sr.metadata->>'revision_sha256'=p_revision_sha256
         AND sr.metadata->>'suite_revision_sha256'=public.lf_test_suite_revision_sha256_v1(b.suite_code)
     )
 ) THEN RETURN false; END IF;
 RETURN true;
END $function$
;
CREATE OR REPLACE FUNCTION public.lf_record_external_ci_suite_evidence_v1(p_suite_code text, p_repository text, p_workflow_name text, p_job_name text, p_source_workflow_run_id bigint, p_source_job_id bigint, p_source_commit_sha text, p_results jsonb, p_actor_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
declare
  v_suite public.lf_test_suites%rowtype;
  v_existing public.lf_test_suite_runs%rowtype;
  v_suite_run_id uuid;
  v_now timestamptz := clock_timestamp();
  v_case_count integer;
  v_result_count integer;
  v_distinct_result_count integer;
  v_existing_count integer;
  v_existing_test_count integer;
  v_pass integer;
  v_fail integer;
  v_blocked integer;
  v_review integer;
  v_suite_status text;
  v_normalized_results jsonb;
  v_external_key text;
  v_evidence_sha256 text;
  v_source_ref text;
  v_expected_actor_execution_id text;
  v_rules text[] := '{}'::text[];
  v_stories text[] := '{}'::text[];
  v_test_run_ids jsonb := '[]'::jsonb;
begin
  if btrim(coalesce(p_suite_code,''))='' then
    raise exception 'LF_EXTERNAL_CI_SUITE_CODE_MISSING';
  end if;
  if coalesce(p_repository,'') !~ '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$' then
    raise exception 'LF_EXTERNAL_CI_REPOSITORY_INVALID';
  end if;
  if btrim(coalesce(p_workflow_name,''))='' or btrim(coalesce(p_job_name,''))='' then
    raise exception 'LF_EXTERNAL_CI_WORKFLOW_JOB_MISSING';
  end if;
  if coalesce(p_source_workflow_run_id,0)<=0 or coalesce(p_source_job_id,0)<=0 then
    raise exception 'LF_EXTERNAL_CI_RUN_JOB_ID_INVALID';
  end if;
  if coalesce(p_source_commit_sha,'') !~ '^[0-9a-f]{40}$' then
    raise exception 'LF_EXTERNAL_CI_COMMIT_SHA_INVALID';
  end if;
  if p_results is null or jsonb_typeof(p_results)<>'array' or jsonb_array_length(p_results)=0 then
    raise exception 'LF_EXTERNAL_CI_RESULTS_INVALID';
  end if;

  v_expected_actor_execution_id:=format(
    'GITHUB_ACTIONS:%s:%s:%s',
    p_repository,
    p_source_workflow_run_id,
    p_source_job_id
  );
  if p_actor_execution_id is distinct from v_expected_actor_execution_id then
    raise exception 'LF_EXTERNAL_CI_ACTOR_IDENTITY_MISMATCH expected=% actual=%',
      v_expected_actor_execution_id,p_actor_execution_id;
  end if;

  select * into v_suite
  from public.lf_test_suites
  where suite_code=p_suite_code;
  if not found then
    raise exception 'LF_EXTERNAL_CI_SUITE_NOT_FOUND:%',p_suite_code;
  end if;
  if v_suite.status not in ('CANDIDATO','ACTIVE','VIGENTE') then
    raise exception 'LF_EXTERNAL_CI_SUITE_STATUS_NOT_ELIGIBLE:%',v_suite.status;
  end if;
  if coalesce((v_suite.execution_policy->>'normalized_ci_evidence_required')::boolean,false) is not true
     or coalesce((v_suite.execution_policy->>'db_matrix_runner_applicable')::boolean,true) is not false then
    raise exception 'LF_EXTERNAL_CI_SUITE_POLICY_NOT_EXTERNAL:%',p_suite_code;
  end if;

  select count(*) into v_case_count
  from public.lf_test_suite_cases c
  where c.suite_code=p_suite_code
    and c.status in ('CANDIDATO','ACTIVE','VIGENTE');
  if v_case_count=0 then
    raise exception 'LF_EXTERNAL_CI_SUITE_HAS_NO_ELIGIBLE_CASES:%',p_suite_code;
  end if;

  if exists(
    select 1
    from jsonb_array_elements(p_results) e
    where jsonb_typeof(e)<>'object'
       or btrim(coalesce(e->>'test_code',''))=''
       or upper(coalesce(e->>'status','')) not in ('PASS','FAIL','BLOCKED','REVIEW_REQUIRED')
       or not (e ? 'actual_output')
       or jsonb_typeof(e->'actual_output')<>'object'
       or not (e ? 'evidence_payload')
       or jsonb_typeof(e->'evidence_payload')<>'object'
  ) then
    raise exception 'LF_EXTERNAL_CI_RESULT_SHAPE_INVALID';
  end if;

  select count(*),count(distinct e->>'test_code')
    into v_result_count,v_distinct_result_count
  from jsonb_array_elements(p_results) e;
  if v_result_count<>v_case_count or v_distinct_result_count<>v_result_count then
    raise exception 'LF_EXTERNAL_CI_CASESET_COUNT_OR_DUPLICATE expected=% actual=% distinct=%',
      v_case_count,v_result_count,v_distinct_result_count;
  end if;
  if exists(
    select 1
    from jsonb_array_elements(p_results) e
    left join public.lf_test_suite_cases c
      on c.suite_code=p_suite_code
     and c.test_code=e->>'test_code'
     and c.status in ('CANDIDATO','ACTIVE','VIGENTE')
    where c.test_code is null
  ) then
    raise exception 'LF_EXTERNAL_CI_CASESET_UNEXPECTED_TEST';
  end if;

  select jsonb_agg(
    jsonb_build_object(
      'test_code',e->>'test_code',
      'status',upper(e->>'status'),
      'actual_output',e->'actual_output',
      'evidence_payload',e->'evidence_payload'
    ) order by e->>'test_code'
  ) into v_normalized_results
  from jsonb_array_elements(p_results) e;

  v_source_ref:=format(
    'github://%s@%s/actions/runs/%s/jobs/%s',
    p_repository,p_source_commit_sha,p_source_workflow_run_id,p_source_job_id
  );
  v_external_key:=encode(
    extensions.digest(
      convert_to(
        concat_ws('|','GITHUB_ACTIONS',p_suite_code,p_repository,p_source_workflow_run_id::text,p_source_job_id::text,p_source_commit_sha),
        'UTF8'
      ),
      'sha256'
    ),
    'hex'
  );
  v_evidence_sha256:=encode(
    extensions.digest(
      convert_to(
        jsonb_build_object(
          'suite_code',p_suite_code,
          'repository',p_repository,
          'workflow_name',p_workflow_name,
          'job_name',p_job_name,
          'workflow_run_id',p_source_workflow_run_id,
          'job_id',p_source_job_id,
          'commit_sha',p_source_commit_sha,
          'results',v_normalized_results
        )::text,
        'UTF8'
      ),
      'sha256'
    ),
    'hex'
  );

  perform pg_advisory_xact_lock(hashtextextended('lf_external_ci:'||v_external_key,0));

  select count(*) into v_existing_count
  from public.lf_test_suite_runs
  where metadata->>'external_ci_key'=v_external_key;
  if v_existing_count>1 then
    raise exception 'LF_EXTERNAL_CI_DUPLICATE_EXISTING_KEY:%',v_external_key;
  end if;
  if v_existing_count=1 then
    select * into v_existing
    from public.lf_test_suite_runs
    where metadata->>'external_ci_key'=v_external_key
    limit 1;
    if v_existing.suite_code is distinct from p_suite_code
       or v_existing.commit_sha is distinct from p_source_commit_sha
       or v_existing.metadata->>'external_ci_evidence_sha256' is distinct from v_evidence_sha256 then
      raise exception 'LF_EXTERNAL_CI_REPLAY_CONFLICT:%',v_external_key;
    end if;
    select count(*) into v_existing_test_count
    from public.lf_test_runs
    where suite_run_id=v_existing.suite_run_id;
    if v_existing_test_count<>v_case_count then
      raise exception 'LF_EXTERNAL_CI_REPLAY_INCOMPLETE_TESTSET expected=% actual=%',
        v_case_count,v_existing_test_count;
    end if;
    select coalesce(jsonb_agg(test_run_id order by test_code),'[]'::jsonb)
      into v_test_run_ids
    from public.lf_test_runs
    where suite_run_id=v_existing.suite_run_id;
    return jsonb_build_object(
      'result','EXTERNAL_CI_EVIDENCE_ALREADY_RECORDED_IDENTICAL',
      'suite_run_id',v_existing.suite_run_id,
      'test_run_ids',v_test_run_ids,
      'suite_status',v_existing.status,
      'external_ci_key',v_external_key,
      'evidence_sha256',v_evidence_sha256,
      'source_ref',v_source_ref
    );
  end if;

  select
    count(*) filter (where upper(e->>'status')='PASS'),
    count(*) filter (where upper(e->>'status')='FAIL'),
    count(*) filter (where upper(e->>'status')='BLOCKED'),
    count(*) filter (where upper(e->>'status')='REVIEW_REQUIRED')
    into v_pass,v_fail,v_blocked,v_review
  from jsonb_array_elements(v_normalized_results) e;

  v_suite_status:=case
    when v_fail>0 then 'FAILED'
    when v_blocked>0 then 'BLOCKED'
    when v_review>0 then 'REVIEW_REQUIRED'
    else 'PASSED'
  end;

  select coalesce(array_agg(distinct r order by r),'{}'::text[])
    into v_rules
  from public.lf_test_suite_cases c
  cross join lateral unnest(c.rule_codes) r
  where c.suite_code=p_suite_code
    and c.status in ('CANDIDATO','ACTIVE','VIGENTE');

  select coalesce(
    array_agg(distinct c.story_code order by c.story_code)
      filter (where c.story_code is not null),
    '{}'::text[]
  ) into v_stories
  from public.lf_test_suite_cases c
  where c.suite_code=p_suite_code
    and c.status in ('CANDIDATO','ACTIVE','VIGENTE');

  insert into public.lf_test_suite_runs(
    suite_code,execution_id,environment,commit_sha,executor_type,executor_name,status,
    started_at,completed_at,duration_ms,tests_total,tests_passed,tests_failed,
    tests_blocked,tests_review_required,rules_covered,stories_covered,contracts_covered,
    manifest,metadata,created_by_execution_id
  ) values (
    p_suite_code,
    p_actor_execution_id,
    'REAL_GOVERNED',
    p_source_commit_sha,
    'GITHUB_ACTIONS_NORMALIZED_CI',
    p_workflow_name||'/'||p_job_name,
    v_suite_status,
    v_now,v_now,0,
    v_case_count,v_pass,v_fail,v_blocked,v_review,
    v_rules,v_stories,'{}'::text[],
    jsonb_build_object(
      'evidence_schema_version','lf-external-ci-suite/v1',
      'source_provider','GITHUB_ACTIONS',
      'source_ref',v_source_ref,
      'repository',p_repository,
      'workflow_name',p_workflow_name,
      'job_name',p_job_name,
      'source_workflow_run_id',p_source_workflow_run_id,
      'source_job_id',p_source_job_id,
      'source_commit_sha',p_source_commit_sha,
      'external_ci_evidence_sha256',v_evidence_sha256,
      'exact_case_set',true,
      'append_only',true,
      'no_qualification_or_binding_side_effect',true
    ),
    jsonb_build_object(
      'external_ci_key',v_external_key,
      'external_ci_evidence_sha256',v_evidence_sha256,
      'recorder','lf_record_external_ci_suite_evidence_v1',
      'source_provider','GITHUB_ACTIONS',
      'source_bound_by_ci_context',true,
      'database_remote_attestation',false,
      'claim_ceiling','NORMALIZED_SOURCE_BOUND_CI_EVIDENCE'
    ),
    p_actor_execution_id
  ) returning suite_run_id into v_suite_run_id;

  insert into public.lf_test_runs(
    suite_run_id,suite_code,test_code,execution_id,operation_code,rule_codes,story_code,
    contract_codes,environment,commit_sha,executor_type,executor_name,attempt_no,status,
    input_payload,expected_output,actual_output,error_code,error_detail,severity,
    started_at,completed_at,duration_ms,evidence_payload,metadata,created_by_execution_id
  )
  select
    v_suite_run_id,
    c.suite_code,
    c.test_code,
    p_actor_execution_id,
    nullif(c.metadata->>'operation_code',''),
    c.rule_codes,
    c.story_code,
    '{}'::text[],
    'REAL_GOVERNED',
    p_source_commit_sha,
    'GITHUB_ACTIONS_NORMALIZED_CI',
    p_workflow_name||'/'||p_job_name,
    1,
    upper(r.item->>'status'),
    c.input_payload,
    c.expected_output,
    r.item->'actual_output',
    nullif(r.item->'actual_output'->>'error_code',''),
    nullif(r.item->'actual_output'->>'error_detail',''),
    c.severity,
    v_now,v_now,0,
    (r.item->'evidence_payload') || jsonb_build_object(
      'source_provider','GITHUB_ACTIONS',
      'source_ref',v_source_ref,
      'source_workflow_run_id',p_source_workflow_run_id,
      'source_job_id',p_source_job_id,
      'source_commit_sha',p_source_commit_sha,
      'external_ci_evidence_sha256',v_evidence_sha256
    ),
    c.metadata || jsonb_build_object(
      'evidence_mode','NORMALIZED_EXTERNAL_CI',
      'external_ci_key',v_external_key,
      'recorder','lf_record_external_ci_suite_evidence_v1',
      'source_bound_by_ci_context',true,
      'database_remote_attestation',false
    ),
    p_actor_execution_id
  from public.lf_test_suite_cases c
  join lateral jsonb_array_elements(v_normalized_results) as r(item)
    on r.item->>'test_code'=c.test_code
  where c.suite_code=p_suite_code
    and c.status in ('CANDIDATO','ACTIVE','VIGENTE');

  insert into public.lf_test_artifacts(
    suite_run_id,test_run_id,artifact_type,name,storage_provider,storage_ref,sha256,
    mime_type,metadata,created_by_execution_id
  ) values (
    v_suite_run_id,
    null,
    'CI_RUN',
    'GitHub Actions normalized evidence: '||p_suite_code,
    'GITHUB',
    v_source_ref,
    v_evidence_sha256,
    'application/json',
    jsonb_build_object(
      'source_provider','GITHUB_ACTIONS',
      'repository',p_repository,
      'workflow_name',p_workflow_name,
      'job_name',p_job_name,
      'source_workflow_run_id',p_source_workflow_run_id,
      'source_job_id',p_source_job_id,
      'source_commit_sha',p_source_commit_sha,
      'external_ci_key',v_external_key
    ),
    p_actor_execution_id
  );

  select coalesce(jsonb_agg(test_run_id order by test_code),'[]'::jsonb)
    into v_test_run_ids
  from public.lf_test_runs
  where suite_run_id=v_suite_run_id;

  return jsonb_build_object(
    'result','EXTERNAL_CI_EVIDENCE_RECORDED',
    'suite_run_id',v_suite_run_id,
    'test_run_ids',v_test_run_ids,
    'suite_status',v_suite_status,
    'tests_total',v_case_count,
    'tests_passed',v_pass,
    'tests_failed',v_fail,
    'tests_blocked',v_blocked,
    'tests_review_required',v_review,
    'external_ci_key',v_external_key,
    'evidence_sha256',v_evidence_sha256,
    'source_ref',v_source_ref,
    'no_qualification_or_binding_side_effect',true
  );
end
$function$
;
CREATE OR REPLACE FUNCTION public.lf_required_test_suite_fingerprint_v1(p_subject_type text, p_subject_code text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE v text;
BEGIN
 IF p_subject_type='CAPABILITY' AND EXISTS (SELECT 1 FROM public.lf_test_requirement_bindings b WHERE b.subject_type=p_subject_type AND b.subject_code=p_subject_code AND b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp() AND b.activation_condition->>'type'='COMPONENT_REVISION_EXACT') THEN
   RAISE EXCEPTION 'LF_COMPONENT_REVISION_REQUIRED';
 END IF;
 SELECT string_agg(b.binding_code||':'||b.suite_code||'@'||public.lf_test_suite_revision_sha256_v1(b.suite_code)||':'||b.currentness_mode||':'||b.min_pass_rate::text||':'||b.false_pass_tolerance::text||':'||b.independent_review_required::text,'|' ORDER BY b.binding_code)
 INTO v
 FROM public.lf_test_requirement_bindings b
 WHERE b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
   AND b.subject_type=p_subject_type AND (b.subject_code='*' OR b.subject_code=p_subject_code)
   AND public.lf_test_requirement_applies_v1(b.binding_code,p_subject_type,p_subject_code);
 RETURN encode(extensions.digest(convert_to(coalesce(v,''),'UTF8'),'sha256'),'hex');
END $function$
;
CREATE OR REPLACE FUNCTION public.lf_required_test_suite_fingerprint_v1(p_subject_type text, p_subject_code text, p_revision_sha256 text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE v text;
BEGIN
 SELECT string_agg(b.binding_code||':'||b.suite_code||'@'||public.lf_test_suite_revision_sha256_v1(b.suite_code)||':'||b.currentness_mode||':'||b.min_pass_rate::text||':'||b.false_pass_tolerance::text||':'||b.independent_review_required::text,'|' ORDER BY b.binding_code)
 INTO v
 FROM public.lf_test_requirement_bindings b
 WHERE b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
   AND b.subject_type=p_subject_type AND (b.subject_code='*' OR b.subject_code=p_subject_code)
   AND public.lf_test_requirement_applies_v1(b.binding_code,p_subject_type,p_subject_code,p_revision_sha256);
 RETURN encode(extensions.digest(convert_to(coalesce(v,''),'UTF8'),'sha256'),'hex');
END $function$
;
CREATE OR REPLACE FUNCTION public.lf_test_requirement_applies_v1(p_binding_code text, p_subject_type text, p_subject_code text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE b public.lf_test_requirement_bindings%rowtype; typ text; sid bigint; BEGIN SELECT * INTO b FROM public.lf_test_requirement_bindings WHERE binding_code=p_binding_code; IF NOT FOUND OR b.subject_type<>p_subject_type OR (b.subject_code<>'*' AND b.subject_code<>p_subject_code) THEN RETURN false; END IF; typ:=upper(coalesce(b.activation_condition->>'type','ALWAYS')); IF typ='ALWAYS' THEN RETURN true; END IF; IF typ='CHARACTERISTIC_TRUE' AND p_subject_type='STRATEGY' THEN SELECT id INTO sid FROM public.lf_strategy_snapshots WHERE snapshot_code=p_subject_code ORDER BY id DESC LIMIT 1; IF sid IS NULL THEN RETURN false; END IF; RETURN EXISTS(SELECT 1 FROM public.lf_strategy_test_characteristics c WHERE c.snapshot_id=sid AND c.characteristic_code=coalesce(b.characteristic_code,b.activation_condition->>'characteristic_code') AND c.enabled IS TRUE); END IF; RETURN false; END $function$
;
CREATE OR REPLACE FUNCTION public.lf_test_requirement_applies_v1(p_binding_code text, p_subject_type text, p_subject_code text, p_revision_sha256 text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  SELECT CASE WHEN p_subject_type IS DISTINCT FROM 'CAPABILITY' THEN
    public.lf_test_requirement_applies_v1(p_binding_code,p_subject_type,p_subject_code)
  ELSE (p_revision_sha256 ~ '^[0-9a-f]{64}$' AND EXISTS(
    SELECT 1 FROM public.lf_test_requirement_bindings b
    JOIN public.lf_capability_version_registry v ON v.capability_code=b.subject_code AND v.manifest_sha256=p_revision_sha256
    WHERE b.binding_code=p_binding_code AND b.subject_type=p_subject_type AND b.subject_code=p_subject_code
      AND (b.activation_condition='{"type":"ALWAYS"}'::jsonb OR
        b.activation_condition=jsonb_build_object('type','COMPONENT_REVISION_EXACT','revision_sha256',p_revision_sha256))
  )) IS TRUE END
$function$
;
CREATE OR REPLACE FUNCTION public.lf_test_suite_revision_sha256_v1(p_suite_code text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE payload jsonb; scoped_engine text; source_payload text;
BEGIN
 -- Non-consumers preserve their exact historical source projection only at
 -- the exact delegate anchor. No stored digest override; all other bytes live.
 IF EXISTS(SELECT 1 FROM public.lf_test_suite_cases WHERE suite_code=p_suite_code
   AND input_payload->>'probe_code'='SKILL_FACTORY_ACCEPTANCE_CASE') THEN
   scoped_engine:=encode(extensions.digest(convert_to(jsonb_build_array(
     public.lf_strategy_matrix_engine_sha256_v1(),
     pg_get_functiondef('public.lf_skill_factory_acceptance_probe_v1(jsonb,text,text,text)'::regprocedure)
   )::text,'UTF8'),'sha256'),'hex');
 ELSE
   SELECT string_agg(CASE WHEN p.proname='lf_eval_strategy_matrix_probe_v1'
       AND (length(pg_get_functiondef(p.oid))-length(replace(pg_get_functiondef(p.oid),$dispatch$ when 'SKILL_FACTORY_ACCEPTANCE_CASE' then
   canary:=public.lf_skill_factory_acceptance_probe_v1(p_probe,p_subject_type,p_subject_code,p_revision_sha256);
   actual:=canary->'actual'; ok:=coalesce((canary->>'passed')::boolean,false);
$dispatch$,'')))=length($dispatch$ when 'SKILL_FACTORY_ACCEPTANCE_CASE' then
   canary:=public.lf_skill_factory_acceptance_probe_v1(p_probe,p_subject_type,p_subject_code,p_revision_sha256);
   actual:=canary->'actual'; ok:=coalesce((canary->>'passed')::boolean,false);
$dispatch$)
     THEN replace(pg_get_functiondef(p.oid),$dispatch$ when 'SKILL_FACTORY_ACCEPTANCE_CASE' then
   canary:=public.lf_skill_factory_acceptance_probe_v1(p_probe,p_subject_type,p_subject_code,p_revision_sha256);
   actual:=canary->'actual'; ok:=coalesce((canary->>'passed')::boolean,false);
$dispatch$,$legacy$ when 'SKILL_FACTORY_ACCEPTANCE_CASE' then
   -- Pre-production qualification only. Verify already executed isolated PG17 cases
   -- against the governed SC-07 Train and the exact live runtime implementations.
   -- No fixture rows or handler calls in production; no integral pilot closure claim.
   actual:=jsonb_build_object('case_id',p_probe->>'case_id',
     'fixture_cases',case p_probe->>'case_id'
       when 'A01' then '["lf_ok"]'::jsonb
       when 'A02' then '["saly_ok"]'::jsonb
       when 'A03' then '["both_lf","both_saly"]'::jsonb
       when 'A04' then '["saly_wrong"]'::jsonb
       when 'A06' then '["stale"]'::jsonb
       when 'A07' then '["wrong_profile"]'::jsonb
       when 'A09' then '["write_denied"]'::jsonb
       else null end,
     'evidence','{"kind":"PG17_EXECUTED_CASE_EVIDENCE","source_pr":5086,"ci_run_id":"47607044994","ci_job_id":"145947921292","head":"bc0a662961a4ff80d5f520bfeb41fc67016e84d1","merge_sha":"d5191bc907d1d7f87df25a9d8b5dd3964906fb66","test_blob":"6985848d3fa5dabefdf541fc4082f331759a1db1","migration_blob":"8a53b405871834a8577154310e8473b51fcd4eb9","train_execution_id":"EXEC-DB-TRAIN-PR5086-20261206025000-R47607139001","markers":[{"k":"lf_ok","line":"2026-12-06T04:13:06.5952444Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case lf_ok"},{"k":"saly_ok","line":"2026-12-06T04:13:06.5970943Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case saly_ok"},{"k":"both_lf","line":"2026-12-06T04:13:06.5989918Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case both_lf"},{"k":"both_saly","line":"2026-12-06T04:13:06.6000862Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case both_saly"},{"k":"saly_wrong","line":"2026-12-06T04:13:06.6007261Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case saly_wrong"},{"k":"stale","line":"2026-12-06T04:13:06.6068416Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case stale"},{"k":"wrong_profile","line":"2026-12-06T04:13:06.6013492Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case wrong_profile"},{"k":"write_denied","line":"2026-12-06T04:13:06.6124749Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:709: NOTICE:  PASS write_denied"}],"scope":"DISPOSABLE_PG17_REAL_FUNCTIONS_SYNTHETIC_FIXTURES"}'::jsonb);
   ok:=coalesce(p_subject_type='OPERATION' and p_subject_code='CREACION_SKILL_LF'
     and p_revision_sha256=(SELECT c.metadata#>>'{sc12_revision_binding,revision_sha256}'
       FROM public.lf_test_suite_cases c
       WHERE c.suite_code='TS-SKILL-OP-CREATE-V1' AND c.test_code=p_probe->>'case_id'
         AND c.status='CANDIDATO' AND c.input_payload=p_probe
         AND c.metadata#>>'{sc12_revision_binding,revision_sha256}' ~ '^[0-9a-f]{64}$'
         AND c.metadata#>>'{sc12_revision_binding,guard_md5}'=md5(pg_get_functiondef(to_regprocedure('public.lf_skill_creation_integral_close_step_guard_v1()')))
         AND EXISTS(SELECT 1 FROM public.lf_operation_contracts oc WHERE oc.operation_code=p_subject_code AND oc.contract_code='CONTRATO_SKILL_LF' AND oc.contract_sha=c.metadata#>>'{sc12_revision_binding,contract_sha}')
         AND c.metadata#>>'{sc12_revision_binding,result}'='PASS')
     and actual->'fixture_cases' <> 'null'::jsonb
     and p_probe->>'fixture_case'=(select string_agg(v,',' order by ord) from jsonb_array_elements_text(actual->'fixture_cases') with ordinality x(v,ord))
     and exists(select 1 from public.lf_operation_registry where operation_code=p_subject_code and version='v0.8')
     and exists(select 1 from public.lf_operation_execution e where e.execution_id='EXEC-DB-TRAIN-PR5086-20261206025000-R47607139001'
       and e.operation_code='ACTUALIZACION_DB_LF' and e.status='COMPLETED'
       and e.manifest->>'head_sha'='bc0a662961a4ff80d5f520bfeb41fc67016e84d1'
       and e.manifest#>>'{closure_evidence,parity}'='PASS'
       and e.manifest#>>'{closure_evidence,merge_sha}'='d5191bc907d1d7f87df25a9d8b5dd3964906fb66'
       and e.manifest#>>'{closure_evidence,train_run_id}'='47607139001'
       and e.manifest#>>'{closure_evidence,ledger,name}'='lf_skill_business_scope_guard_v1')
     and md5(pg_get_functiondef(to_regprocedure('public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)')))='5518b63ac3a1707ffeda5989a9f1d5c4'
     and md5(pg_get_functiondef(to_regprocedure('public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)')))='393e593fdbaf1cd37031ebd3ca429aaf'
     and md5(pg_get_functiondef(to_regprocedure('public.lf_skill_invoke_v1(text,text,jsonb)')))='27305b47b6d5d67226e21731f2a036bb'
     ,false);
   actual:=actual||jsonb_build_object('evidence_current',ok,'execution_mode','EXACT_PG17_EVIDENCE_READBACK');
$legacy$)
     ELSE pg_get_functiondef(p.oid) END,E'\n---ENGINE---\n' ORDER BY p.proname,p.oid::regprocedure::text)
   INTO source_payload
   FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
   WHERE n.nspname='public' AND p.oid::regprocedure::text IN (
    'lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)',
    'lf_run_strategy_matrix_suite_v1(text,text,text,text,text)',
    'lf_canary_strategy_unqualified_execution_block_v1(bigint)',
    'lf_canary_strategy_material_change_invalidates_qualification_v1(bigint)',
    'lf_strategy_execution_qualification_guard_v1(bigint,timestamp with time zone)'
   );
   scoped_engine:=encode(extensions.digest(convert_to(coalesce(source_payload,''),'UTF8'),'sha256'),'hex');
 END IF;
 SELECT jsonb_build_object(
   'suite',to_jsonb(s)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'],
   'cases',coalesce((SELECT jsonb_agg(to_jsonb(c)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY c.test_order,c.test_code) FROM public.lf_test_suite_cases c WHERE c.suite_code=s.suite_code),'[]'::jsonb),
   'matrix_engine_sha256',scoped_engine
 ) INTO payload FROM public.lf_test_suites s WHERE s.suite_code=p_suite_code;
 IF payload IS NULL THEN RAISE EXCEPTION 'LF_TEST_SUITE_REVISION_MISSING:%',p_suite_code; END IF;
 RETURN encode(extensions.digest(convert_to(payload::text,'UTF8'),'sha256'),'hex');
END $function$
;
RESET check_function_bodies;
CREATE TRIGGER fixture_real_qualification_guard BEFORE INSERT OR UPDATE OR DELETE ON public.lf_qualification_receipts
 FOR EACH ROW EXECUTE FUNCTION private.lf_component_qualification_guard_v1();
DO $real_stage$
DECLARE
 code constant text:='PROFILE_CONTEXT_SOURCE_SALY_ADMIN_DOCUMENT';
 ref constant text:='docs/harness/consumo/saly_admin_empresas_corporaciones.md';
 suite constant text:='TS-LF-PROFILE-CONTEXT-REAL-SOURCE-PG17';
 repo constant text:='cristhianlujan/claude-persona-lf-patch';
 head constant text:='fa108cacd7a0dca411e46e28fff9f680b84a331e';
 h jsonb; h2 jsonb; m jsonb; rev text; contract_sha text; train text; target text;
 x jsonb; e_id bigint; base jsonb; receipt jsonb; prev jsonb; srev text; norm jsonb; qual uuid;
 err text[]:='{}'; j jsonb; results jsonb; before_body text; step text; id text;
BEGIN
 SELECT manifest,manifest_sha256 INTO STRICT m,rev FROM public.lf_capability_version_registry WHERE capability_code=code AND version='1.0.0';
 contract_sha:=private.lf_component_digest_v1(m->'contract');
 IF public.lf_qualification_current_v1('CAPABILITY',code,rev) OR EXISTS(SELECT FROM public.lf_capability_current WHERE capability_code=code)
 OR m#>>'{contract,context_material,source,git_blob_sha}' IS DISTINCT FROM 'c7b501a48fce95110d870e6b1ee4b27d15e18a0f'
 OR m#>>'{contract,context_material,source,source_sha256}' IS DISTINCT FROM 'dfde869f509e55b74d137aa1a0286e3e516a67ad1d31902aef5e84fed3d4ea7e'
 OR m#>>'{contract,context_material,payload,entries,0,context,source_status}' IS DISTINCT FROM 'DOCUMENTARY_PROPOSAL_ONLY'
 THEN err:=array_append(err,'real source installation hold or provenance'); END IF;
 SELECT prosrc INTO before_body FROM pg_proc WHERE oid='private.lf_profile_stage_channel_context_v1(text,jsonb,jsonb,text)'::regprocedure;
 h:=jsonb_build_object('channel','PRODUCTO','business','SALY','profile_code','PROFILE_TEST_A',
   'scope',jsonb_build_object('target_type','DOCUMENT','target_hint',ref),'effect_authority',false,
   'semantic_request','{"router_action_binding":{"channel_effect_authority":false}}'::jsonb);
 h2:=jsonb_set(jsonb_set(h,'{profile_code}','"PROFILE_TEST_B"'),'{channel}','"PROGRAMACION"');
 -- Existing canonical receipt/step ledger fixture: no source pin is pre-seeded.
 FOR id,step,j IN SELECT * FROM (VALUES ('real-45','context_admission',h),('real-47','research_baseline_freeze',h),
     ('real-50','execute_profile',h2),('real-70','semantic_judge',h2)) v(id,stage,handoff) LOOP
   INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,manifest)
     VALUES(id,'EJECUCION_PERFIL_LF','IN_PROGRESS',jsonb_build_object('router_profile_handoff',j,'no_write',true,'read_only',true,'governed_repair_write',false));
   base:='{"original_context":"preserve","context_budget":{"estimated_tokens":32,"soft_limit_tokens":1500,"hard_limit_tokens":3000,"status":"GREEN"}}'::jsonb;
   INSERT INTO public.lf_eventos(evento_tipo,entidad_tipo,entidad_codigo,descripcion,severidad,payload,origen,created_by_execution_id)
   VALUES('SESION_INICIO','ACTIVO','ACT-0001','Isolated existing context fixture','INFO',
     jsonb_build_object('execution_id',id,'context_receipt',base),'DB_FUNCTION',id) RETURNING lf_eventos.id INTO e_id;
   receipt:=jsonb_build_object('context_event_id',e_id,'context_receipt_ref','supabase://public.lf_eventos/'||e_id::text||'#context_receipt',
     'context_receipt_digest','sha256:'||private.lf_component_digest_v1(base),'soft_limit_tokens',1500,'hard_limit_tokens',3000,'context_capsule',base);
   INSERT INTO public.lf_operation_execution_steps(execution_id,step_id,status,evidence_payload,step_order)
   SELECT id,p.step_id,'STEP_PASS_WITH_EVIDENCE',CASE WHEN p.step_id='context_admission' THEN receipt
      ELSE jsonb_build_object('immutable',p.step_id) END,p.step_order
   FROM public.lf_operation_steps p WHERE p.step_order<(SELECT o.step_order FROM public.lf_operation_steps o WHERE o.operation_code='EJECUCION_PERFIL_LF' AND o.step_id=step);
 END LOOP;
 x:=public.lf_profile_execution_channel_context_v1('real-45','{}',h);
 IF x->>'status' IS DISTINCT FROM 'BLOCKED' THEN err:=array_append(err,'unqualified hold must block 45'); END IF;
 x:=public.lf_profile_execution_channel_context_v1('real-50','{}',h2,'execute_profile');
 IF x->>'status' IS DISTINCT FROM 'BLOCKED' THEN err:=array_append(err,'unqualified hold must block 50'); END IF;
 -- Real canonical suite normalizer and qualifier: isolated CI transport evidence, no live qualification.
 INSERT INTO public.lf_test_suites(suite_code,status,execution_policy,metadata)
 VALUES(suite,'CANDIDATO','{"normalized_ci_evidence_required":true,"db_matrix_runner_applicable":false}','{}');
 INSERT INTO public.lf_test_suite_cases(suite_code,test_code,test_order,status,metadata)
 VALUES(suite,'provenance-exact',1,'CANDIDATO','{"qualification_role":"POSITIVE"}'),
       (suite,'unqualified-hold',2,'CANDIDATO','{"qualification_role":"NEGATIVE"}');
 INSERT INTO public.lf_test_requirement_bindings(binding_code,subject_type,subject_code,suite_code,status,activation_condition)
 VALUES('BIND-LF-PROFILE-CONTEXT-REAL-SOURCE-PG17','CAPABILITY',code,suite,'ACTIVE',jsonb_build_object('type','COMPONENT_REVISION_EXACT','revision_sha256',rev));
 srev:=public.lf_test_suite_revision_sha256_v1(suite);
 SELECT jsonb_agg(jsonb_build_object('test_code',c.test_code,'status',CASE WHEN cardinality(err)=0 THEN 'PASS' ELSE 'FAIL' END,
   'actual_output',jsonb_build_object('subject_code',code,'revision_sha256',rev,'contract_sha256',contract_sha,'suite_revision_sha256',srev),
   'evidence_payload',jsonb_build_object('isolated_pg17_route_test',true,'observed_errors',to_jsonb(err))))
 INTO results FROM public.lf_test_suite_cases c WHERE c.suite_code=suite;
 norm:=public.lf_record_external_ci_suite_evidence_v1(suite,repo,'ISOLATED_PG17_FIXTURE','SOURCE_ROUTE_FIXTURE',10001,10002,head,results,'GITHUB_ACTIONS:'||repo||':10001:10002');
 IF norm->>'suite_status' IS DISTINCT FROM 'PASSED' THEN RAISE EXCEPTION 'PROFILE_CONTEXT_REAL_SOURCE_PREQUALIFICATION_FAIL %',err; END IF;
 target:='20261223043100_lf_component_qualify_capability_'||rev;
 train:='EXEC-DB-TRAIN-PR6969-20261223043100-R10002';
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,manifest,target_type,target_repo,target_code,target_path)
 VALUES(train,'ACTUALIZACION_DB_LF','IN_PROGRESS',jsonb_build_object('producer','lf-migration-merge-train','pr','6969','train_run_id','10002','head_sha',head),
   'MIGRATION',repo,target,'supabase/migrations/'||target||'.sql');
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_id,status,evidence_payload,step_order)
 VALUES(train,'preflight','STEP_PASS_WITH_EVIDENCE',jsonb_build_object('exact_target',jsonb_build_object('target_path','supabase/migrations/'||target||'.sql','repository',repo,'head_sha',head,'source_sha256',repeat('e',64))),1);
 INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_id,clean_result_value,status,step_order)
 VALUES('ACTUALIZACION_DB_LF','preflight','STEP_PASS_WITH_EVIDENCE','ACTIVE_ENFORCEMENT',1);
 INSERT INTO public.lf_operation_effect_guard(execution_id,effect_scope,state,effect_request_sha256)
 VALUES(train,'MIGRATION:20261223043100','RESERVED',repeat('e',64));
 IF NOT private.lf_component_train_authorized_v1(train,'QUALIFY','CAPABILITY',rev)
   OR private.lf_component_train_authorized_v1(train,'QUALIFY','CAPABILITY',repeat('a',64))
 THEN RAISE EXCEPTION 'PROFILE_CONTEXT_QUALIFICATION_SCOPE_FAIL'; END IF;
 qual:=private.lf_component_qualify_v1('CAPABILITY',code,rev,ARRAY[(norm->>'suite_run_id')::uuid],train);
 IF NOT public.lf_qualification_current_v1('CAPABILITY',code,rev) OR qual IS NULL THEN RAISE EXCEPTION 'REAL_SOURCE_QUALIFICATION_FAIL'; END IF;
 -- Actual CAS writer; the isolated test deliberately uses the qualified manifest only.
 x:=public.fn_lf_capability_promote_v1(code,'1.0.0',NULL,train,'ISOLATED_PG17_QUALIFIED_SOURCE');
 IF x->>'decision' IS DISTINCT FROM 'PROMOTED_CURRENT' OR x->>'manifest_sha256' IS DISTINCT FROM rev
 THEN RAISE EXCEPTION 'REAL_SOURCE_PROMOTION_FAIL'; END IF;
 FOR id,step,j IN SELECT * FROM (VALUES ('real-45','context_admission',h),('real-47','research_baseline_freeze',h),
     ('real-50','execute_profile',h2),('real-70','semantic_judge',h2)) v(id,stage,handoff) LOOP
   SELECT jsonb_agg(to_jsonb(st) ORDER BY st.step_id) INTO prev FROM public.lf_operation_execution_steps st WHERE st.execution_id=id;
   IF step='context_admission' THEN
     x:=public.lf_profile_execution_channel_context_v1(id,'{}',j);
     IF x#>>'{context_capsule,channel_context,product_context,subject_ref}' IS DISTINCT FROM ref THEN err:=array_append(err,id||' initial subject'); END IF;
   ELSE
     x:=public.lf_profile_execution_channel_context_v1(id,'{"hard_limit_tokens":999999}',j,step);
     IF x#>>'{context_capsule,stage_context,channel_context,source_context,subject_ref}' IS DISTINCT FROM ref
       OR x#>>'{context_capsule,original_context}' IS DISTINCT FROM 'preserve'
       OR x#>>'{context_capsule,context_budget,hard_limit_tokens}' IS DISTINCT FROM '3000'
       OR x#>>'{context_capsule,stage_context,step_id}' IS DISTINCT FROM step
     THEN err:=array_append(err,id||' stage subject/budget'); END IF;
   END IF;
   IF x->>'status' IS DISTINCT FROM 'READY' OR NOT EXISTS(SELECT FROM public.lf_capability_binding b
     WHERE execution_id=id AND capability_code=code AND bound_manifest_sha256=rev AND binding_state='PINNED')
     OR prev IS DISTINCT FROM (SELECT jsonb_agg(to_jsonb(st) ORDER BY st.step_id) FROM public.lf_operation_execution_steps st WHERE st.execution_id=id)
     OR x->>'context_receipt_digest' IS DISTINCT FROM 'sha256:'||private.lf_component_digest_v1(x->'context_capsule')
   THEN err:=array_append(err,id||' pin/receipt/prior history'); END IF;
 END LOOP;
 x:=public.lf_profile_execution_channel_context_v1('real-50','{}',h2,'semantic_judge');
 IF x->>'blocking_code' IS DISTINCT FROM 'BLOCK_ACTIVE_STAGE_OR_SCOPE' THEN err:=array_append(err,'future-stage binding'); END IF;
 x:=public.lf_profile_execution_channel_context_v1('real-50','{}',jsonb_set(h2,'{business}','"LF"'),'execute_profile');
 IF x->>'status' IS DISTINCT FROM 'BLOCKED' THEN err:=array_append(err,'cross-business stage'); END IF;
 IF has_function_privilege('anon','public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb,text)','EXECUTE')
 OR has_function_privilege('authenticated','public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb,text)','EXECUTE')
 OR NOT has_function_privilege('service_role','public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb,text)','EXECUTE')
 THEN err:=array_append(err,'stage overload ACL'); END IF;
 IF before_body IS DISTINCT FROM (SELECT prosrc FROM pg_proc WHERE oid='private.lf_profile_stage_channel_context_v1(text,jsonb,jsonb,text)'::regprocedure)
 THEN err:=array_append(err,'consumer body changed after registration'); END IF;
 IF cardinality(err)>0 THEN RAISE EXCEPTION 'PROFILE_CONTEXT_REAL_SOURCE_STAGE_FAIL %',err; END IF;
 RAISE NOTICE 'PROFILE_CONTEXT_REAL_SOURCE_STAGE_PG17_PASS manifest=% qualification_route=CANONICAL_WRITER stages=45,47,50,70',rev;
END $real_stage$;

