-- #5462 / EXEC-PROFILE-GATE2-0AFA638FB4DACB34C5798A8B
-- DRAFT: exact preimage, no J18 criteria mutation, no existing Creator ledger/manifest mutation.
-- Do not admit Train until isolated PG17 integration and Edge companion are verified.
BEGIN;
-- Canonical DB_WRITE_TRANSPORT / Train authority, not a direct SQL publication.
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_profile_creator_execution_revision_pin_v1 (
 revision_sha256 text PRIMARY KEY CHECK(revision_sha256 ~ '^[0-9a-f]{64}$'),
 revision_payload jsonb NOT NULL CHECK(jsonb_typeof(revision_payload)='object'),
 structure_sha256 text NOT NULL CHECK(structure_sha256 ~ '^[0-9a-f]{64}$'),
 captured_at timestamptz NOT NULL DEFAULT now(),
 CHECK(revision_sha256=encode(extensions.digest(convert_to(revision_payload::text,'UTF8'),'sha256'),'hex'))
);
CREATE TABLE public.lf_creator_execution_revision_pin_v1 (
 execution_id text PRIMARY KEY REFERENCES public.lf_operation_execution(execution_id) ON DELETE RESTRICT,
 revision_sha256 text NOT NULL REFERENCES public.lf_creator_revision_history_v1(revision_sha256) ON DELETE RESTRICT,
 identity_sha256 text NOT NULL CHECK(identity_sha256 ~ '^[0-9a-f]{64}$'),
 pin_source text NOT NULL CHECK(pin_source IN ('NEW_EXECUTION','HISTORICAL_AUTHENTICATED_GRANT')),
 pinned_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.lf_creator_revision_history_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.lf_creator_execution_revision_pin_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.lf_creator_revision_history_v1,public.lf_creator_execution_revision_pin_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.lf_creator_revision_immutable_guard_v1() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog,public AS $fn$
BEGIN RAISE EXCEPTION 'CREATOR_REVISION_HISTORY_IMMUTABLE'; END $fn$;
REVOKE ALL ON FUNCTION public.lf_creator_revision_immutable_guard_v1() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER creator_history_immutable BEFORE UPDATE OR DELETE OR TRUNCATE ON public.lf_creator_revision_history_v1 FOR EACH STATEMENT EXECUTE FUNCTION public.lf_creator_revision_immutable_guard_v1();
CREATE TRIGGER creator_pin_immutable BEFORE UPDATE OR DELETE OR TRUNCATE ON public.lf_creator_execution_revision_pin_v1 FOR EACH STATEMENT EXECUTE FUNCTION public.lf_creator_revision_immutable_guard_v1();

-- Same canonical payload as lf_operation_revision_sha256_v1; one statement snapshot.
CREATE FUNCTION public.lf_creator_current_revision_material_v1() RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,public,extensions AS $fn$
WITH r AS (SELECT * FROM public.lf_operation_registry WHERE operation_code='CREACION_PERFIL_LF'),
 p AS (SELECT jsonb_build_object('registry',to_jsonb(r)-ARRAY['status','lifecycle_state_code','version','notes','created_at','updated_at','created_by_execution_id','updated_by_execution_id'],'contracts',coalesce((SELECT jsonb_agg(to_jsonb(c)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY c.contract_code) FROM public.lf_operation_contracts c WHERE c.operation_code='CREACION_PERFIL_LF' AND c.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),'steps',coalesce((SELECT jsonb_agg(to_jsonb(s)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY coalesce(s.execution_order,s.step_order),s.step_id) FROM public.lf_operation_step_contracts s WHERE s.operation_code='CREACION_PERFIL_LF' AND s.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),'judges',coalesce((SELECT jsonb_agg(to_jsonb(j)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY j.judge_code) FROM public.lf_operation_judges j WHERE j.operation_code='CREACION_PERFIL_LF' AND j.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),'router',coalesce((SELECT jsonb_agg(to_jsonb(a)-ARRAY['created_at','updated_at'] ORDER BY a.asset_type,a.action_code) FROM public.lf_router_action_registry a WHERE a.operation_code='CREACION_PERFIL_LF' AND a.status='ACTIVE'),'[]'::jsonb)) AS payload FROM r),
 shape AS (
 SELECT payload, jsonb_build_object(
 'nonjudge_revision',payload-'judges',
 'operational_steps',coalesce((SELECT jsonb_agg(to_jsonb(s)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY s.step_order,s.step_id) FROM public.lf_operation_steps s WHERE s.operation_code='CREACION_PERFIL_LF' AND s.active),'[]'::jsonb),
 'bindings',coalesce((SELECT jsonb_agg(to_jsonb(b)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY b.step_order,b.step_id,b.judge_code) FROM public.lf_operation_step_judge_bindings b WHERE b.operation_code='CREACION_PERFIL_LF' AND b.status='ACTIVE_ENFORCEMENT'),'[]'::jsonb)
 ) AS structure FROM p
 )
SELECT jsonb_build_object('revision_payload',payload,'revision_sha256',encode(extensions.digest(convert_to(payload::text,'UTF8'),'sha256'),'hex'),
 'structure_sha256',encode(extensions.digest(convert_to(structure::text,'UTF8'),'sha256'),'hex')) FROM shape;
$fn$;
REVOKE ALL ON FUNCTION public.lf_creator_current_revision_material_v1() FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.lf_creator_execution_identity_v1(e public.lf_operation_execution) RETURNS text
LANGUAGE sql IMMUTABLE SET search_path=pg_catalog,public,extensions AS $fn$
SELECT encode(extensions.digest(convert_to(jsonb_build_object(
'execution_id',e.execution_id,'operation_code',e.operation_code,'target_type',e.target_type,'target_code',e.target_code,
'target_repo',e.target_repo,'target_path',e.target_path,'request_sha256',e.request_sha256,'created_by_execution_id',e.created_by_execution_id
)::text,'UTF8'),'sha256'),'hex');
$fn$;
REVOKE ALL ON FUNCTION public.lf_creator_execution_identity_v1(public.lf_operation_execution) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.lf_creator_pin_bind_v1(p_execution_id text,p_revision text,p_source text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; m jsonb; h public.lf_creator_revision_history_v1%ROWTYPE; k public.lf_creator_execution_revision_pin_v1%ROWTYPE;
BEGIN
 SELECT * INTO STRICT e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF e.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF' OR e.target_type IS DISTINCT FROM 'PERFIL' OR e.status IS DISTINCT FROM 'IN_PROGRESS'
 OR p_source NOT IN ('NEW_EXECUTION','HISTORICAL_AUTHENTICATED_GRANT') OR p_revision IS NULL
 OR (e.manifest ? 'creator_continuity_binding' AND e.manifest#>>'{creator_continuity_binding,operation_revision_sha256}' IS DISTINCT FROM p_revision)
 THEN RAISE EXCEPTION 'CREATOR_EXECUTION_REVISION_INVALID'; END IF;
 m:=public.lf_creator_current_revision_material_v1();
 IF m->>'revision_sha256' IS DISTINCT FROM p_revision OR public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') IS DISTINCT FROM p_revision
 OR public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',p_revision) IS NOT TRUE
 THEN RAISE EXCEPTION 'CREATOR_EXECUTION_REVISION_INVALID'; END IF;
 INSERT INTO public.lf_creator_revision_history_v1(revision_sha256,revision_payload,structure_sha256)
 VALUES(p_revision,m->'revision_payload',m->>'structure_sha256') ON CONFLICT(revision_sha256) DO NOTHING;
 SELECT * INTO STRICT h FROM public.lf_creator_revision_history_v1 WHERE revision_sha256=p_revision;
 IF h.revision_payload IS DISTINCT FROM m->'revision_payload' OR h.structure_sha256 IS DISTINCT FROM m->>'structure_sha256' THEN RAISE EXCEPTION 'CREATOR_REVISION_HISTORY_CONFLICT'; END IF;
 INSERT INTO public.lf_creator_execution_revision_pin_v1(execution_id,revision_sha256,identity_sha256,pin_source)
 VALUES(e.execution_id,p_revision,public.lf_creator_execution_identity_v1(e),p_source) ON CONFLICT(execution_id) DO NOTHING;
 SELECT * INTO STRICT k FROM public.lf_creator_execution_revision_pin_v1 WHERE execution_id=e.execution_id;
 IF k.revision_sha256 IS DISTINCT FROM p_revision OR k.identity_sha256 IS DISTINCT FROM public.lf_creator_execution_identity_v1(e)
 THEN RAISE EXCEPTION 'CREATOR_EXECUTION_REPIN_FORBIDDEN'; END IF;
END $fn$;
REVOKE ALL ON FUNCTION public.lf_creator_pin_bind_v1(text,text,text) FROM PUBLIC,anon,authenticated,service_role;

-- Seed only authenticated grants for existing active executions. No UPDATE on execution or ledger.
-- Fail closed if a historical payload cannot be reconstructed exactly.
DO $seed$
DECLARE e record; rev text;
BEGIN
 FOR e IN SELECT execution_id,manifest FROM public.lf_operation_execution WHERE operation_code='CREACION_PERFIL_LF' AND status='IN_PROGRESS' LOOP
  rev:=e.manifest#>>'{creator_continuity_binding,operation_revision_sha256}';
  IF public.lf_profile_continuity_qualification_read_v1(e.execution_id,rev) IS NOT TRUE THEN
   RAISE EXCEPTION 'CREATOR_HISTORICAL_GRANT_NOT_VERIFIED:%',e.execution_id; END IF;
  PERFORM public.lf_creator_pin_bind_v1(e.execution_id,rev,'HISTORICAL_AUTHENTICATED_GRANT');
 END LOOP;
END $seed$;

CREATE FUNCTION public.lf_creator_pin_after_insert_v1() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $fn$
BEGIN
 PERFORM public.lf_creator_pin_bind_v1(NEW.execution_id,public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF'),'NEW_EXECUTION');
 RETURN NEW;
END $fn$;
REVOKE ALL ON FUNCTION public.lf_creator_pin_after_insert_v1() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER trg_creator_revision_pin_after_insert_v1 AFTER INSERT ON public.lf_operation_execution
FOR EACH ROW WHEN (NEW.operation_code='CREACION_PERFIL_LF' AND NEW.status='IN_PROGRESS') EXECUTE FUNCTION public.lf_creator_pin_after_insert_v1();

CREATE FUNCTION public.lf_creator_pinned_context_v1(p_execution_id text) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; k public.lf_creator_execution_revision_pin_v1%ROWTYPE; h public.lf_creator_revision_history_v1%ROWTYPE; m jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF' OR e.target_type IS DISTINCT FROM 'PERFIL' OR NOT (
 e.status='IN_PROGRESS' OR (e.status='CONTROLLED_READ_ONLY_PASS' AND EXISTS(
 SELECT 1 FROM public.lf_operation_execution_steps es WHERE es.execution_id=e.execution_id AND es.step_id='close' AND es.status='STEP_CLEAN_PASS'))
 ) THEN RETURN NULL; END IF;
 -- The original recorders restrict CONTROLLED_READ_ONLY_PASS to report_output only.
 -- Legacy unpinned records fail closed; no fabricated historical revision.
 SELECT * INTO k FROM public.lf_creator_execution_revision_pin_v1 WHERE execution_id=p_execution_id;
 IF NOT FOUND OR k.identity_sha256 IS DISTINCT FROM public.lf_creator_execution_identity_v1(e) THEN RETURN NULL; END IF;
 IF e.manifest ? 'creator_continuity_binding' AND e.manifest#>>'{creator_continuity_binding,operation_revision_sha256}' IS DISTINCT FROM k.revision_sha256 THEN RETURN NULL; END IF;
 SELECT * INTO h FROM public.lf_creator_revision_history_v1 WHERE revision_sha256=k.revision_sha256;
 IF NOT FOUND OR h.revision_sha256 IS DISTINCT FROM encode(extensions.digest(convert_to(h.revision_payload::text,'UTF8'),'sha256'),'hex') THEN RETURN NULL; END IF;
 m:=public.lf_creator_current_revision_material_v1();
 IF h.structure_sha256 IS DISTINCT FROM m->>'structure_sha256' OR public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',h.revision_sha256) IS NOT TRUE THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('revision_sha256',h.revision_sha256,'revision_payload',h.revision_payload);
END $fn$;
REVOKE ALL ON FUNCTION public.lf_creator_pinned_context_v1(text) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.lf_creator_pinned_revision_read_v1(p_execution_id text) RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $fn$
SELECT public.lf_creator_pinned_context_v1(p_execution_id)->>'revision_sha256';
$fn$;
REVOKE ALL ON FUNCTION public.lf_creator_pinned_revision_read_v1(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.lf_creator_pinned_revision_read_v1(text) TO service_role;

CREATE FUNCTION public.lf_creator_pinned_judges_v1(p_execution_id text) RETURNS SETOF public.lf_operation_judges
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $fn$
SELECT jsonb_populate_record(NULL::public.lf_operation_judges,j.value)
FROM jsonb_array_elements(coalesce(public.lf_creator_pinned_context_v1(p_execution_id)#>'{revision_payload,judges}','[]'::jsonb)) j(value);
$fn$;
REVOKE ALL ON FUNCTION public.lf_creator_pinned_judges_v1(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.lf_creator_pinned_judges_v1(text) TO service_role;

-- Keep original grants/owners and all unrelated code. Abort if exact live preimage differs.
DO $patch$
DECLARE d text;
BEGIN
  d:=pg_get_functiondef('public.lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)'::regprocedure);
  IF encode(extensions.digest(convert_to(d,'UTF8'),'sha256'),'hex') IS DISTINCT FROM '81e74d235977b92657f28f637e90901a3f87114083d36b9ab7df37980978e53b' THEN RAISE EXCEPTION 'CREATOR_PIN_PREIMAGE_DRIFT:public.lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)'; END IF;
  IF (length(d)-length(replace(d,$old$  perform public.lf_operation_execution_qualification_guard_v1('CREACION_PERFIL_LF',x.started_at);$old$,'')))/length($old$  perform public.lf_operation_execution_qualification_guard_v1('CREACION_PERFIL_LF',x.started_at);$old$)<>1 THEN RAISE EXCEPTION 'CREATOR_PIN_ANCHOR_DRIFT:public.lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)'; END IF;
  d:=replace(d,$old$  perform public.lf_operation_execution_qualification_guard_v1('CREACION_PERFIL_LF',x.started_at);$old$,$new$  if public.lf_creator_pinned_revision_read_v1(x.execution_id) is null then raise exception 'CREATOR_EXECUTION_REVISION_INVALID'; end if;$new$);
  EXECUTE d;
  d:=pg_get_functiondef('public.lf_profile_continuity_qualification_read_v1(text,text)'::regprocedure);
  IF encode(extensions.digest(convert_to(d,'UTF8'),'sha256'),'hex') IS DISTINCT FROM '92c4e6c289de1a837ee57252848e1df4859f76a158930234a86ae6469466ab3b' THEN RAISE EXCEPTION 'CREATOR_PIN_PREIMAGE_DRIFT:public.lf_profile_continuity_qualification_read_v1(text,text)'; END IF;
  IF (length(d)-length(replace(d,$old$ IF public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') IS DISTINCT FROM p_revision_sha256
 THEN RETURN false; END IF;$old$,'')))/length($old$ IF public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') IS DISTINCT FROM p_revision_sha256
 THEN RETURN false; END IF;$old$)<>1 THEN RAISE EXCEPTION 'CREATOR_PIN_ANCHOR_DRIFT:public.lf_profile_continuity_qualification_read_v1(text,text)'; END IF;
  d:=replace(d,$old$ IF public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') IS DISTINCT FROM p_revision_sha256
 THEN RETURN false; END IF;$old$,$new$ IF public.lf_creator_pinned_revision_read_v1(p_execution_id) IS DISTINCT FROM p_revision_sha256
 THEN RETURN false; END IF;$new$);
  EXECUTE d;
  d:=pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure);
  IF encode(extensions.digest(convert_to(d,'UTF8'),'sha256'),'hex') IS DISTINCT FROM '0fa232e55835e2ac9b0b570d68c924a8c5e5a76d9e66d7273c3b80973cca2f34' THEN RAISE EXCEPTION 'CREATOR_PIN_PREIMAGE_DRIFT:public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'; END IF;
  IF (length(d)-length(replace(d,$old$  select * into v_judge from public.lf_operation_judges
    where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status='ACTIVE_ENFORCEMENT';$old$,'')))/length($old$  select * into v_judge from public.lf_operation_judges
    where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status='ACTIVE_ENFORCEMENT';$old$)<>1 THEN RAISE EXCEPTION 'CREATOR_PIN_ANCHOR_DRIFT:public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'; END IF;
  d:=replace(d,$old$  select * into v_judge from public.lf_operation_judges
    where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status='ACTIVE_ENFORCEMENT';$old$,$new$  select * into v_judge from public.lf_creator_pinned_judges_v1(p_execution_id)
    where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status='ACTIVE_ENFORCEMENT';$new$);
  EXECUTE d;
  d:=pg_get_functiondef('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure);
  IF encode(extensions.digest(convert_to(d,'UTF8'),'sha256'),'hex') IS DISTINCT FROM '8af211e02799d6844c04877282cb6e75acbff089597c0745da4e96fd58ab4e34' THEN RAISE EXCEPTION 'CREATOR_PIN_PREIMAGE_DRIFT:public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'; END IF;
  IF (length(d)-length(replace(d,$old$  select count(*) into v_judge_count from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;$old$,'')))/length($old$  select count(*) into v_judge_count from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;$old$)<>1 THEN RAISE EXCEPTION 'CREATOR_PIN_ANCHOR_DRIFT:public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'; END IF;
  d:=replace(d,$old$  select count(*) into v_judge_count from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;$old$,$new$  if v_execution.operation_code='CREACION_PERFIL_LF' then
  select count(*) into v_judge_count from public.lf_creator_pinned_judges_v1(p_execution_id) where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;
  else
  select count(*) into v_judge_count from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;
  end if;$new$);
  IF (length(d)-length(replace(d,$old$  select * into v_judge from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;$old$,'')))/length($old$  select * into v_judge from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;$old$)<>1 THEN RAISE EXCEPTION 'CREATOR_PIN_ANCHOR_DRIFT:public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'; END IF;
  d:=replace(d,$old$  select * into v_judge from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;$old$,$new$  if v_execution.operation_code='CREACION_PERFIL_LF' then
  select * into v_judge from public.lf_creator_pinned_judges_v1(p_execution_id) where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;
  else
  select * into v_judge from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;
  end if;$new$);
  EXECUTE d;
END $patch$;

-- Migration-time readback; integration testing in isolated PG17 is mandatory before Train.
DO $post$
DECLARE e record; v text;
BEGIN
 IF public.lf_creator_current_revision_material_v1()->>'revision_sha256' IS DISTINCT FROM public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') THEN RAISE EXCEPTION 'CREATOR_REVISION_CANONICAL_PARITY_FAILED'; END IF;
 FOR e IN SELECT execution_id,manifest FROM public.lf_operation_execution WHERE operation_code='CREACION_PERFIL_LF' AND status='IN_PROGRESS' LOOP
  v:=public.lf_creator_pinned_revision_read_v1(e.execution_id);
  IF v IS DISTINCT FROM e.manifest#>>'{creator_continuity_binding,operation_revision_sha256}' OR v IS NULL
  OR public.lf_profile_continuity_qualification_read_v1(e.execution_id,v) IS NOT TRUE
  OR NOT EXISTS (SELECT 1 FROM public.lf_creator_pinned_judges_v1(e.execution_id))
  THEN RAISE EXCEPTION 'CREATOR_PIN_POSTFLIGHT_FAILED:%',e.execution_id; END IF;
 END LOOP;
END $post$;
COMMIT;

 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'CREATOR_PIN_TRAIN_AUTHORITY_REQUIRED'; END IF;
END $authority$;
CREATE TABLE public.lf_creator_revision_history_v1 (
 revision_sha256 text PRIMARY KEY CHECK(revision_sha256 ~ '^[0-9a-f]{64}$'),
 revision_payload jsonb NOT NULL CHECK(jsonb_typeof(revision_payload)='object'),
 structure_sha256 text NOT NULL CHECK(structure_sha256 ~ '^[0-9a-f]{64}$'),
 captured_at timestamptz NOT NULL DEFAULT now(),
 CHECK(revision_sha256=encode(extensions.digest(convert_to(revision_payload::text,'UTF8'),'sha256'),'hex'))
);
CREATE TABLE public.lf_creator_execution_revision_pin_v1 (
 execution_id text PRIMARY KEY REFERENCES public.lf_operation_execution(execution_id) ON DELETE RESTRICT,
 revision_sha256 text NOT NULL REFERENCES public.lf_creator_revision_history_v1(revision_sha256) ON DELETE RESTRICT,
 identity_sha256 text NOT NULL CHECK(identity_sha256 ~ '^[0-9a-f]{64}$'),
 pin_source text NOT NULL CHECK(pin_source IN ('NEW_EXECUTION','HISTORICAL_AUTHENTICATED_GRANT')),
 pinned_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.lf_creator_revision_history_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.lf_creator_execution_revision_pin_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.lf_creator_revision_history_v1,public.lf_creator_execution_revision_pin_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.lf_creator_revision_immutable_guard_v1() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog,public AS $fn$
BEGIN RAISE EXCEPTION 'CREATOR_REVISION_HISTORY_IMMUTABLE'; END $fn$;
REVOKE ALL ON FUNCTION public.lf_creator_revision_immutable_guard_v1() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER creator_history_immutable BEFORE UPDATE OR DELETE OR TRUNCATE ON public.lf_creator_revision_history_v1 FOR EACH STATEMENT EXECUTE FUNCTION public.lf_creator_revision_immutable_guard_v1();
CREATE TRIGGER creator_pin_immutable BEFORE UPDATE OR DELETE OR TRUNCATE ON public.lf_creator_execution_revision_pin_v1 FOR EACH STATEMENT EXECUTE FUNCTION public.lf_creator_revision_immutable_guard_v1();

-- Same canonical payload as lf_operation_revision_sha256_v1; one statement snapshot.
CREATE FUNCTION public.lf_creator_current_revision_material_v1() RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,public,extensions AS $fn$
WITH r AS (SELECT * FROM public.lf_operation_registry WHERE operation_code='CREACION_PERFIL_LF'),
 p AS (SELECT jsonb_build_object('registry',to_jsonb(r)-ARRAY['status','lifecycle_state_code','version','notes','created_at','updated_at','created_by_execution_id','updated_by_execution_id'],'contracts',coalesce((SELECT jsonb_agg(to_jsonb(c)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY c.contract_code) FROM public.lf_operation_contracts c WHERE c.operation_code='CREACION_PERFIL_LF' AND c.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),'steps',coalesce((SELECT jsonb_agg(to_jsonb(s)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY coalesce(s.execution_order,s.step_order),s.step_id) FROM public.lf_operation_step_contracts s WHERE s.operation_code='CREACION_PERFIL_LF' AND s.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),'judges',coalesce((SELECT jsonb_agg(to_jsonb(j)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY j.judge_code) FROM public.lf_operation_judges j WHERE j.operation_code='CREACION_PERFIL_LF' AND j.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),'router',coalesce((SELECT jsonb_agg(to_jsonb(a)-ARRAY['created_at','updated_at'] ORDER BY a.asset_type,a.action_code) FROM public.lf_router_action_registry a WHERE a.operation_code='CREACION_PERFIL_LF' AND a.status='ACTIVE'),'[]'::jsonb)) AS payload FROM r),
 shape AS (
 SELECT payload, jsonb_build_object(
 'nonjudge_revision',payload-'judges',
 'operational_steps',coalesce((SELECT jsonb_agg(to_jsonb(s)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY s.step_order,s.step_id) FROM public.lf_operation_steps s WHERE s.operation_code='CREACION_PERFIL_LF' AND s.active),'[]'::jsonb),
 'bindings',coalesce((SELECT jsonb_agg(to_jsonb(b)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY b.step_order,b.step_id,b.judge_code) FROM public.lf_operation_step_judge_bindings b WHERE b.operation_code='CREACION_PERFIL_LF' AND b.status='ACTIVE_ENFORCEMENT'),'[]'::jsonb)
 ) AS structure FROM p
 )
SELECT jsonb_build_object('revision_payload',payload,'revision_sha256',encode(extensions.digest(convert_to(payload::text,'UTF8'),'sha256'),'hex'),
 'structure_sha256',encode(extensions.digest(convert_to(structure::text,'UTF8'),'sha256'),'hex')) FROM shape;
$fn$;
REVOKE ALL ON FUNCTION public.lf_creator_current_revision_material_v1() FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.lf_creator_execution_identity_v1(e public.lf_operation_execution) RETURNS text
LANGUAGE sql IMMUTABLE SET search_path=pg_catalog,public,extensions AS $fn$
SELECT encode(extensions.digest(convert_to(jsonb_build_object(
'execution_id',e.execution_id,'operation_code',e.operation_code,'target_type',e.target_type,'target_code',e.target_code,
'target_repo',e.target_repo,'target_path',e.target_path,'request_sha256',e.request_sha256,'created_by_execution_id',e.created_by_execution_id
)::text,'UTF8'),'sha256'),'hex');
$fn$;
REVOKE ALL ON FUNCTION public.lf_creator_execution_identity_v1(public.lf_operation_execution) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.lf_creator_pin_bind_v1(p_execution_id text,p_revision text,p_source text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; m jsonb; h public.lf_creator_revision_history_v1%ROWTYPE; k public.lf_creator_execution_revision_pin_v1%ROWTYPE;
BEGIN
 SELECT * INTO STRICT e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF e.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF' OR e.target_type IS DISTINCT FROM 'PERFIL' OR e.status IS DISTINCT FROM 'IN_PROGRESS'
 OR p_source NOT IN ('NEW_EXECUTION','HISTORICAL_AUTHENTICATED_GRANT') OR p_revision IS NULL
 OR (e.manifest ? 'creator_continuity_binding' AND e.manifest#>>'{creator_continuity_binding,operation_revision_sha256}' IS DISTINCT FROM p_revision)
 THEN RAISE EXCEPTION 'CREATOR_EXECUTION_REVISION_INVALID'; END IF;
 m:=public.lf_creator_current_revision_material_v1();
 IF m->>'revision_sha256' IS DISTINCT FROM p_revision OR public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') IS DISTINCT FROM p_revision
 OR public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',p_revision) IS NOT TRUE
 THEN RAISE EXCEPTION 'CREATOR_EXECUTION_REVISION_INVALID'; END IF;
 INSERT INTO public.lf_creator_revision_history_v1(revision_sha256,revision_payload,structure_sha256)
 VALUES(p_revision,m->'revision_payload',m->>'structure_sha256') ON CONFLICT(revision_sha256) DO NOTHING;
 SELECT * INTO STRICT h FROM public.lf_creator_revision_history_v1 WHERE revision_sha256=p_revision;
 IF h.revision_payload IS DISTINCT FROM m->'revision_payload' OR h.structure_sha256 IS DISTINCT FROM m->>'structure_sha256' THEN RAISE EXCEPTION 'CREATOR_REVISION_HISTORY_CONFLICT'; END IF;
 INSERT INTO public.lf_creator_execution_revision_pin_v1(execution_id,revision_sha256,identity_sha256,pin_source)
 VALUES(e.execution_id,p_revision,public.lf_creator_execution_identity_v1(e),p_source) ON CONFLICT(execution_id) DO NOTHING;
 SELECT * INTO STRICT k FROM public.lf_creator_execution_revision_pin_v1 WHERE execution_id=e.execution_id;
 IF k.revision_sha256 IS DISTINCT FROM p_revision OR k.identity_sha256 IS DISTINCT FROM public.lf_creator_execution_identity_v1(e)
 THEN RAISE EXCEPTION 'CREATOR_EXECUTION_REPIN_FORBIDDEN'; END IF;
END $fn$;
REVOKE ALL ON FUNCTION public.lf_creator_pin_bind_v1(text,text,text) FROM PUBLIC,anon,authenticated,service_role;

-- Seed only authenticated grants for existing active executions. No UPDATE on execution or ledger.
-- Fail closed if a historical payload cannot be reconstructed exactly.
DO $seed$
DECLARE e record; rev text;
BEGIN
 FOR e IN SELECT execution_id,manifest FROM public.lf_operation_execution WHERE operation_code='CREACION_PERFIL_LF' AND status='IN_PROGRESS' LOOP
  rev:=e.manifest#>>'{creator_continuity_binding,operation_revision_sha256}';
  IF public.lf_profile_continuity_qualification_read_v1(e.execution_id,rev) IS NOT TRUE THEN
   RAISE EXCEPTION 'CREATOR_HISTORICAL_GRANT_NOT_VERIFIED:%',e.execution_id; END IF;
  PERFORM public.lf_creator_pin_bind_v1(e.execution_id,rev,'HISTORICAL_AUTHENTICATED_GRANT');
 END LOOP;
END $seed$;

CREATE FUNCTION public.lf_creator_pin_after_insert_v1() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $fn$
BEGIN
 PERFORM public.lf_creator_pin_bind_v1(NEW.execution_id,public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF'),'NEW_EXECUTION');
 RETURN NEW;
END $fn$;
REVOKE ALL ON FUNCTION public.lf_creator_pin_after_insert_v1() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER trg_creator_revision_pin_after_insert_v1 AFTER INSERT ON public.lf_operation_execution
FOR EACH ROW WHEN (NEW.operation_code='CREACION_PERFIL_LF' AND NEW.status='IN_PROGRESS') EXECUTE FUNCTION public.lf_creator_pin_after_insert_v1();

CREATE FUNCTION public.lf_creator_pinned_context_v1(p_execution_id text) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; k public.lf_creator_execution_revision_pin_v1%ROWTYPE; h public.lf_creator_revision_history_v1%ROWTYPE; m jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF' OR e.target_type IS DISTINCT FROM 'PERFIL' OR NOT (
 e.status='IN_PROGRESS' OR (e.status='CONTROLLED_READ_ONLY_PASS' AND EXISTS(
 SELECT 1 FROM public.lf_operation_execution_steps es WHERE es.execution_id=e.execution_id AND es.step_id='close' AND es.status='STEP_CLEAN_PASS'))
 ) THEN RETURN NULL; END IF;
 -- The original recorders restrict CONTROLLED_READ_ONLY_PASS to report_output only.
 -- Legacy unpinned records fail closed; no fabricated historical revision.
 SELECT * INTO k FROM public.lf_creator_execution_revision_pin_v1 WHERE execution_id=p_execution_id;
 IF NOT FOUND OR k.identity_sha256 IS DISTINCT FROM public.lf_creator_execution_identity_v1(e) THEN RETURN NULL; END IF;
 IF e.manifest ? 'creator_continuity_binding' AND e.manifest#>>'{creator_continuity_binding,operation_revision_sha256}' IS DISTINCT FROM k.revision_sha256 THEN RETURN NULL; END IF;
 SELECT * INTO h FROM public.lf_creator_revision_history_v1 WHERE revision_sha256=k.revision_sha256;
 IF NOT FOUND OR h.revision_sha256 IS DISTINCT FROM encode(extensions.digest(convert_to(h.revision_payload::text,'UTF8'),'sha256'),'hex') THEN RETURN NULL; END IF;
 m:=public.lf_creator_current_revision_material_v1();
 IF h.structure_sha256 IS DISTINCT FROM m->>'structure_sha256' OR public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',h.revision_sha256) IS NOT TRUE THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('revision_sha256',h.revision_sha256,'revision_payload',h.revision_payload);
END $fn$;
REVOKE ALL ON FUNCTION public.lf_creator_pinned_context_v1(text) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.lf_creator_pinned_revision_read_v1(p_execution_id text) RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $fn$
SELECT public.lf_creator_pinned_context_v1(p_execution_id)->>'revision_sha256';
$fn$;
REVOKE ALL ON FUNCTION public.lf_creator_pinned_revision_read_v1(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.lf_creator_pinned_revision_read_v1(text) TO service_role;

CREATE FUNCTION public.lf_creator_pinned_judges_v1(p_execution_id text) RETURNS SETOF public.lf_operation_judges
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $fn$
SELECT jsonb_populate_record(NULL::public.lf_operation_judges,j.value)
FROM jsonb_array_elements(coalesce(public.lf_creator_pinned_context_v1(p_execution_id)#>'{revision_payload,judges}','[]'::jsonb)) j(value);
$fn$;
REVOKE ALL ON FUNCTION public.lf_creator_pinned_judges_v1(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.lf_creator_pinned_judges_v1(text) TO service_role;

-- Keep original grants/owners and all unrelated code. Abort if exact live preimage differs.
DO $patch$
DECLARE d text;
BEGIN
  d:=pg_get_functiondef('public.lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)'::regprocedure);
  IF encode(extensions.digest(convert_to(d,'UTF8'),'sha256'),'hex') IS DISTINCT FROM '81e74d235977b92657f28f637e90901a3f87114083d36b9ab7df37980978e53b' THEN RAISE EXCEPTION 'CREATOR_PIN_PREIMAGE_DRIFT:public.lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)'; END IF;
  IF (length(d)-length(replace(d,$old$  perform public.lf_operation_execution_qualification_guard_v1('CREACION_PERFIL_LF',x.started_at);$old$,'')))/length($old$  perform public.lf_operation_execution_qualification_guard_v1('CREACION_PERFIL_LF',x.started_at);$old$)<>1 THEN RAISE EXCEPTION 'CREATOR_PIN_ANCHOR_DRIFT:public.lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)'; END IF;
  d:=replace(d,$old$  perform public.lf_operation_execution_qualification_guard_v1('CREACION_PERFIL_LF',x.started_at);$old$,$new$  if public.lf_creator_pinned_revision_read_v1(x.execution_id) is null then raise exception 'CREATOR_EXECUTION_REVISION_INVALID'; end if;$new$);
  EXECUTE d;
  d:=pg_get_functiondef('public.lf_profile_continuity_qualification_read_v1(text,text)'::regprocedure);
  IF encode(extensions.digest(convert_to(d,'UTF8'),'sha256'),'hex') IS DISTINCT FROM '92c4e6c289de1a837ee57252848e1df4859f76a158930234a86ae6469466ab3b' THEN RAISE EXCEPTION 'CREATOR_PIN_PREIMAGE_DRIFT:public.lf_profile_continuity_qualification_read_v1(text,text)'; END IF;
  IF (length(d)-length(replace(d,$old$ IF public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') IS DISTINCT FROM p_revision_sha256
 THEN RETURN false; END IF;$old$,'')))/length($old$ IF public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') IS DISTINCT FROM p_revision_sha256
 THEN RETURN false; END IF;$old$)<>1 THEN RAISE EXCEPTION 'CREATOR_PIN_ANCHOR_DRIFT:public.lf_profile_continuity_qualification_read_v1(text,text)'; END IF;
  d:=replace(d,$old$ IF public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') IS DISTINCT FROM p_revision_sha256
 THEN RETURN false; END IF;$old$,$new$ IF public.lf_creator_pinned_revision_read_v1(p_execution_id) IS DISTINCT FROM p_revision_sha256
 THEN RETURN false; END IF;$new$);
  EXECUTE d;
  d:=pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure);
  IF encode(extensions.digest(convert_to(d,'UTF8'),'sha256'),'hex') IS DISTINCT FROM '0fa232e55835e2ac9b0b570d68c924a8c5e5a76d9e66d7273c3b80973cca2f34' THEN RAISE EXCEPTION 'CREATOR_PIN_PREIMAGE_DRIFT:public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'; END IF;
  IF (length(d)-length(replace(d,$old$  select * into v_judge from public.lf_operation_judges
    where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status='ACTIVE_ENFORCEMENT';$old$,'')))/length($old$  select * into v_judge from public.lf_operation_judges
    where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status='ACTIVE_ENFORCEMENT';$old$)<>1 THEN RAISE EXCEPTION 'CREATOR_PIN_ANCHOR_DRIFT:public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'; END IF;
  d:=replace(d,$old$  select * into v_judge from public.lf_operation_judges
    where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status='ACTIVE_ENFORCEMENT';$old$,$new$  select * into v_judge from public.lf_creator_pinned_judges_v1(p_execution_id)
    where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status='ACTIVE_ENFORCEMENT';$new$);
  EXECUTE d;
  d:=pg_get_functiondef('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure);
  IF encode(extensions.digest(convert_to(d,'UTF8'),'sha256'),'hex') IS DISTINCT FROM '8af211e02799d6844c04877282cb6e75acbff089597c0745da4e96fd58ab4e34' THEN RAISE EXCEPTION 'CREATOR_PIN_PREIMAGE_DRIFT:public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'; END IF;
  IF (length(d)-length(replace(d,$old$  select count(*) into v_judge_count from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;$old$,'')))/length($old$  select count(*) into v_judge_count from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;$old$)<>1 THEN RAISE EXCEPTION 'CREATOR_PIN_ANCHOR_DRIFT:public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'; END IF;
  d:=replace(d,$old$  select count(*) into v_judge_count from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;$old$,$new$  if v_execution.operation_code='CREACION_PERFIL_LF' then
  select count(*) into v_judge_count from public.lf_creator_pinned_judges_v1(p_execution_id) where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;
  else
  select count(*) into v_judge_count from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;
  end if;$new$);
  IF (length(d)-length(replace(d,$old$  select * into v_judge from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;$old$,'')))/length($old$  select * into v_judge from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;$old$)<>1 THEN RAISE EXCEPTION 'CREATOR_PIN_ANCHOR_DRIFT:public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'; END IF;
  d:=replace(d,$old$  select * into v_judge from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;$old$,$new$  if v_execution.operation_code='CREACION_PERFIL_LF' then
  select * into v_judge from public.lf_creator_pinned_judges_v1(p_execution_id) where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;
  else
  select * into v_judge from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;
  end if;$new$);
  EXECUTE d;
END $patch$;

-- Migration-time readback; integration testing in isolated PG17 is mandatory before Train.
DO $post$
DECLARE e record; v text;
BEGIN
 IF public.lf_creator_current_revision_material_v1()->>'revision_sha256' IS DISTINCT FROM public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') THEN RAISE EXCEPTION 'CREATOR_REVISION_CANONICAL_PARITY_FAILED'; END IF;
 FOR e IN SELECT execution_id,manifest FROM public.lf_operation_execution WHERE operation_code='CREACION_PERFIL_LF' AND status='IN_PROGRESS' LOOP
  v:=public.lf_creator_pinned_revision_read_v1(e.execution_id);
  IF v IS DISTINCT FROM e.manifest#>>'{creator_continuity_binding,operation_revision_sha256}' OR v IS NULL
  OR public.lf_profile_continuity_qualification_read_v1(e.execution_id,v) IS NOT TRUE
  OR NOT EXISTS (SELECT 1 FROM public.lf_creator_pinned_judges_v1(e.execution_id))
  THEN RAISE EXCEPTION 'CREATOR_PIN_POSTFLIGHT_FAILED:%',e.execution_id; END IF;
 END LOOP;
END $post$;
COMMIT;
