\set ON_ERROR_STOP on
-- Isolated disposable replay for 20261209020000_lf_operation_step_attempts_shadow_v1 and, when :reuse_migration is set,
-- 20261209030000_lf_harness_reuse_pilot_v1 applied on top (every Lote 2 assertion is re-run after it).
-- Stubs are minimal projections; the two PRE_EKB step triggers are the exact live definitions (md5 checked).
-- The Train authority validator is a test double ONLY; no live authority is created.
SELECT current_database()='lf_step_attempts_shadow_sandbox' AND current_setting('server_version_num')::integer >= 160000
 AND to_regclass('public.lf_operation_execution') IS NULL AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
\set vectors `cat sandbox/lf_contract_gate_test/adaptive_harness/lf_jcs_vectors_v1.json`
DO $r$ BEGIN
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon NOLOGIN; END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated NOLOGIN; END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role NOLOGIN; END IF;
END $r$;
CREATE SCHEMA extensions; CREATE SCHEMA private; CREATE SCHEMA transversal;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE TABLE public.lf_operation_execution(execution_id text PRIMARY KEY, operation_code text NOT NULL, target_type text NOT NULL,
 target_code text NOT NULL, target_repo text, target_path text, status text NOT NULL, manifest jsonb NOT NULL DEFAULT '{}',
 request_sha256 text, checkpoint_payload jsonb NOT NULL DEFAULT '{}',
 lease_owner text, lease_expires_at timestamptz, lease_fence bigint NOT NULL DEFAULT 0, checkpoint_seq bigint NOT NULL DEFAULT 0,
 updated_by_execution_id text);
-- Live lease functions (bodies as deployed, 2026-12-09), used by the durable-execution capability.
CREATE FUNCTION public.fn_lf_operation_acquire_lease_v1(p_execution_id text, p_lease_owner text, p_ttl_seconds integer, p_actor_execution_id text)
RETURNS jsonb LANGUAGE plpgsql AS $lease$
declare
  v_now timestamptz := clock_timestamp();
  v_row public.lf_operation_execution%rowtype;
begin
  if btrim(coalesce(p_execution_id,''))='' then raise exception 'INVALID_EXECUTION_ID'; end if;
  if btrim(coalesce(p_lease_owner,''))='' or length(p_lease_owner)>200 then raise exception 'INVALID_LEASE_OWNER'; end if;
  if p_ttl_seconds is null or p_ttl_seconds < 5 or p_ttl_seconds > 3600 then raise exception 'INVALID_LEASE_TTL'; end if;
  if btrim(coalesce(p_actor_execution_id,''))='' then raise exception 'INVALID_ACTOR_EXECUTION_ID'; end if;
  update public.lf_operation_execution
  set lease_fence = case
        when lease_owner=p_lease_owner and lease_expires_at>v_now then lease_fence
        else lease_fence+1
      end,
      lease_owner=p_lease_owner,
      lease_expires_at=v_now+make_interval(secs=>p_ttl_seconds),
      updated_by_execution_id=p_actor_execution_id
  where execution_id=p_execution_id
    and (lease_owner is null or lease_expires_at is null or lease_expires_at<=v_now or lease_owner=p_lease_owner)
  returning * into v_row;
  if v_row.execution_id is not null then
    return jsonb_build_object('result','LEASE_ACQUIRED','execution_id',v_row.execution_id,
      'lease_owner',v_row.lease_owner,'lease_fence',v_row.lease_fence,'lease_expires_at',v_row.lease_expires_at);
  end if;
  select * into v_row from public.lf_operation_execution where execution_id=p_execution_id;
  if v_row.execution_id is null then raise exception 'EXECUTION_NOT_FOUND'; end if;
  return jsonb_build_object('result','BLOCKED','code','LEASE_HELD','execution_id',v_row.execution_id,
    'lease_owner',v_row.lease_owner,'lease_fence',v_row.lease_fence,'lease_expires_at',v_row.lease_expires_at);
end;
$lease$;
CREATE FUNCTION public.fn_lf_operation_release_lease_v1(p_execution_id text, p_lease_owner text, p_lease_fence bigint, p_actor_execution_id text)
RETURNS jsonb LANGUAGE plpgsql AS $lease$
declare
  v_row public.lf_operation_execution%rowtype;
begin
  update public.lf_operation_execution
  set lease_owner=null,lease_expires_at=null,updated_by_execution_id=p_actor_execution_id
  where execution_id=p_execution_id and lease_owner=p_lease_owner and lease_fence=p_lease_fence
  returning * into v_row;
  if v_row.execution_id is null then raise exception 'STALE_OR_MISSING_LEASE_FENCE'; end if;
  return jsonb_build_object('result','LEASE_RELEASED','execution_id',v_row.execution_id,'lease_fence',v_row.lease_fence);
end;
$lease$;
CREATE TABLE public.lf_operation_execution_steps(execution_id text NOT NULL, step_order integer NOT NULL, step_id text NOT NULL,
 status text NOT NULL, evidence_ref text, evidence_payload jsonb NOT NULL, observed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 notes text, created_by_execution_id text NOT NULL DEFAULT 'T', PRIMARY KEY(execution_id, step_order));
CREATE TABLE public.lf_operation_steps(operation_code text,step_id text,step_order int,execution_order int,required boolean,active boolean);
INSERT INTO public.lf_operation_steps SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_steps,$snapshot$[{"active":true,"step_id":"evals_depth_validation","required":true,"step_order":34,"operation_code":"CREACION_PERFIL_LF","execution_order":200},{"active":true,"step_id":"judge_depth_validation","required":true,"step_order":35,"operation_code":"CREACION_PERFIL_LF","execution_order":210},{"active":true,"step_id":"pre_write_execution_binding_gate","required":true,"step_order":30,"operation_code":"CREACION_PERFIL_LF","execution_order":320},{"active":true,"step_id":"schema_depth_validation","required":true,"step_order":36,"operation_code":"CREACION_PERFIL_LF","execution_order":220},{"active":true,"step_id":"output_modes_validation","required":true,"step_order":37,"operation_code":"CREACION_PERFIL_LF","execution_order":230},{"active":true,"step_id":"blocking_overrides_validation","required":true,"step_order":38,"operation_code":"CREACION_PERFIL_LF","execution_order":240},{"active":true,"step_id":"router","required":true,"step_order":1,"operation_code":"CREACION_PERFIL_LF","execution_order":10},{"active":true,"step_id":"operational_source","required":true,"step_order":2,"operation_code":"CREACION_PERFIL_LF","execution_order":20},{"active":true,"step_id":"repo_matrix_read","required":true,"step_order":3,"operation_code":"CREACION_PERFIL_LF","execution_order":40},{"active":true,"step_id":"contract_read","required":true,"step_order":4,"operation_code":"CREACION_PERFIL_LF","execution_order":50},{"active":true,"step_id":"repo_inventory_full","required":true,"step_order":5,"operation_code":"CREACION_PERFIL_LF","execution_order":60},{"active":true,"step_id":"destination_validate","required":true,"step_order":6,"operation_code":"CREACION_PERFIL_LF","execution_order":70},{"active":true,"step_id":"creator_asset","required":true,"step_order":7,"operation_code":"CREACION_PERFIL_LF","execution_order":30},{"active":true,"step_id":"intake","required":true,"step_order":8,"operation_code":"CREACION_PERFIL_LF","execution_order":80},{"active":true,"step_id":"duplicate_check","required":true,"step_order":9,"operation_code":"CREACION_PERFIL_LF","execution_order":90},{"active":true,"step_id":"classification","required":true,"step_order":10,"operation_code":"CREACION_PERFIL_LF","execution_order":100},{"active":true,"step_id":"generic_vs_specific","required":true,"step_order":11,"operation_code":"CREACION_PERFIL_LF","execution_order":110},{"active":true,"step_id":"research_pack","required":true,"step_order":12,"operation_code":"CREACION_PERFIL_LF","execution_order":120},{"active":true,"step_id":"research_to_rules_matrix","required":true,"step_order":13,"operation_code":"CREACION_PERFIL_LF","execution_order":130},{"active":true,"step_id":"decision_matrix","required":true,"step_order":14,"operation_code":"CREACION_PERFIL_LF","execution_order":140},{"active":true,"step_id":"canonical_design","required":true,"step_order":15,"operation_code":"CREACION_PERFIL_LF","execution_order":150},{"active":true,"step_id":"operational_evidence_pack_check","required":true,"step_order":16,"operation_code":"CREACION_PERFIL_LF","execution_order":160},{"active":true,"step_id":"completeness","required":true,"step_order":17,"operation_code":"CREACION_PERFIL_LF","execution_order":250},{"active":true,"step_id":"compatibility","required":true,"step_order":18,"operation_code":"CREACION_PERFIL_LF","execution_order":260},{"active":true,"step_id":"rubric","required":true,"step_order":19,"operation_code":"CREACION_PERFIL_LF","execution_order":270},{"active":true,"step_id":"sandbox","required":true,"step_order":20,"operation_code":"CREACION_PERFIL_LF","execution_order":280},{"active":true,"step_id":"manifest","required":true,"step_order":21,"operation_code":"CREACION_PERFIL_LF","execution_order":290},{"active":true,"step_id":"rule_trace","required":true,"step_order":22,"operation_code":"CREACION_PERFIL_LF","execution_order":300},{"active":true,"step_id":"partial_scope_guard","required":true,"step_order":23,"operation_code":"CREACION_PERFIL_LF","execution_order":310},{"active":true,"step_id":"github_write","required":true,"step_order":24,"operation_code":"CREACION_PERFIL_LF","execution_order":330},{"active":true,"step_id":"github_readback","required":true,"step_order":25,"operation_code":"CREACION_PERFIL_LF","execution_order":340},{"active":true,"step_id":"evidence_log","required":false,"step_order":26,"operation_code":"CREACION_PERFIL_LF","execution_order":350},{"active":true,"step_id":"contract_judge","required":true,"step_order":27,"operation_code":"CREACION_PERFIL_LF","execution_order":360},{"active":true,"step_id":"close","required":true,"step_order":28,"operation_code":"CREACION_PERFIL_LF","execution_order":370},{"active":true,"step_id":"report_output","required":false,"step_order":29,"operation_code":"CREACION_PERFIL_LF","execution_order":380},{"active":true,"step_id":"step_depth_validation","required":true,"step_order":31,"operation_code":"CREACION_PERFIL_LF","execution_order":170},{"active":true,"step_id":"pack_internal_depth_validation","required":true,"step_order":32,"operation_code":"CREACION_PERFIL_LF","execution_order":180},{"active":true,"step_id":"examples_depth_validation","required":true,"step_order":33,"operation_code":"CREACION_PERFIL_LF","execution_order":190},{"active":true,"step_id":"pre_destination_resolution_gate","required":true,"step_order":39,"operation_code":"CREACION_PERFIL_LF","execution_order":315},{"active":true,"step_id":"init_execution","required":true,"step_order":0,"operation_code":"CREACION_PERFIL_LF","execution_order":null}]$snapshot$::jsonb);
CREATE TABLE public.lf_operation_step_contracts(operation_code text, step_id text, step_order int, execution_order int, contract_code text,
 purpose text, input_required jsonb, resolver_ref text, output_payload jsonb, pass_condition jsonb, block_condition jsonb, blocking_code text,
 mini_judge_code text, required_evidence_keys jsonb, next_if_pass text, next_if_blocked text, status text, notes text, execution_sql text, fail_condition jsonb);
INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,purpose,input_required,output_payload,pass_condition,
 block_condition,blocking_code,mini_judge_code,required_evidence_keys,status)
SELECT operation_code,step_id,step_order,execution_order,'Purpose of '||step_id,'["profile_request_packet"]','{"k":"v"}','{"ok":true}','{"bad":true}',
 'BLOCKED_'||upper(step_id)||'_NOT_CLEAN','MINI_JUDGE_CREACION_PERFIL_LF_'||upper(step_id)||'_V1','["step_result"]','ACTIVE'
FROM public.lf_operation_steps;
CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text, step_order int, step_id text, judge_code text, clean_result_value text,
 blocked_result_value text, return_result_value text, required_evidence_keys jsonb, status text);
INSERT INTO public.lf_operation_step_judge_bindings
SELECT operation_code,step_order,step_id,mini_judge_code,'STEP_CLEAN_PASS',blocking_code,'RETURN_TO_WORKER_FOR_SELF_REPAIR','["step_result"]','ACTIVE_ENFORCEMENT'
FROM public.lf_operation_step_contracts;
CREATE TABLE public.lf_operation_judges(operation_code text, judge_code text, judge_path text, judge_sha text, pass_if jsonb, fail_if jsonb, result_values jsonb, status text);
INSERT INTO public.lf_operation_judges SELECT operation_code,mini_judge_code,NULL,md5(mini_judge_code),'["pass"]','["fail"]','["STEP_CLEAN_PASS"]','ACTIVE'
FROM public.lf_operation_step_contracts;
-- Existing pinned-context reader (projection): pinned for every test execution except EXEC-UNPINNED;
-- raises for EXEC-RESOLVER-ERR; EXEC-PIN gets a pinned contract that differs from the live rows.
CREATE FUNCTION public.lf_creator_pinned_context_v1(p_execution_id text) RETURNS jsonb LANGUAGE plpgsql STABLE AS $f$
BEGIN
 IF p_execution_id='EXEC-RESOLVER-ERR' THEN RAISE EXCEPTION 'RESOLVER_TEST_FAILURE'; END IF;
 IF p_execution_id='EXEC-UNPINNED' THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('revision_sha256',repeat('a',64),'revision_payload',jsonb_build_object(
  'steps',(SELECT jsonb_agg(to_jsonb(c)||CASE WHEN p_execution_id='EXEC-PIN' AND c.step_id='intake' THEN '{"purpose":"pinned"}'::jsonb ELSE '{}'::jsonb END)
           FROM public.lf_operation_step_contracts c),
  'judges',(SELECT jsonb_agg(to_jsonb(j)) FROM public.lf_operation_judges j)));
END $f$;
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(p text) RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('code','ROUTER_DOWNSTREAM_AUTHORITY_VALID') $f$;
CREATE TABLE transversal.error_knowledge(id uuid PRIMARY KEY DEFAULT gen_random_uuid(), codigo text UNIQUE, categoria text NOT NULL, titulo text NOT NULL,
 descripcion text, causa_raiz text, patron text, prevencion text, validacion text, severidad text, frecuencia integer NOT NULL DEFAULT 1,
 primera_vez timestamptz NOT NULL DEFAULT now(), ultima_vez timestamptz NOT NULL DEFAULT now(), lote_origen text, pr text, estado text NOT NULL DEFAULT 'activo',
 evidencia text, created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
 lifecycle_phase text NOT NULL DEFAULT 'construction', consumer_role text[] NOT NULL DEFAULT ARRAY['Architect'], root_cause_family text
 CHECK (root_cause_family IS NULL OR root_cause_family IN ('R1_NO_SABE','R2_NO_VE','R3_NO_PRIORIZA','R4_NO_CUESTIONA','R5_EROSION_PROCESO','UNCLASSIFIED_WITH_REASON')),
 detectability text CHECK (detectability IS NULL OR detectability IN ('LOUD_EARLY','LOUD_LATE','SILENT','PROCESS_DEPENDENT')), source_context text, source_ref text);
CREATE VIEW public.lf_error_knowledge AS SELECT id,codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,primera_vez,
 ultima_vez,lote_origen,pr,estado,evidencia,created_at,updated_at,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref
 FROM transversal.error_knowledge;
-- Dependencies of the exact PRE_EKB triggers (projection). Consumer forced true for the Creator to exercise both live paths.
CREATE FUNCTION public.lf_pre_ekb_gate_consumer_v1(p text) RETURNS boolean LANGUAGE sql AS $f$ SELECT p='CREACION_PERFIL_LF' $f$;
CREATE TABLE public.lf_operation_gate_check_results(id bigserial PRIMARY KEY, execution_id text, check_status text);
CREATE TABLE public.lf_eventos(id bigserial PRIMARY KEY, evento_tipo text, entidad_tipo text, entidad_codigo text, descripcion text, severidad text,
 payload jsonb, origen text, created_by_execution_id text);
CREATE FUNCTION public.lf_pre_ekb_step_failure_dispatch_v1(text,text) RETURNS jsonb LANGUAGE plpgsql AS $f$ BEGIN RAISE EXCEPTION 'DISPATCH_UNAVAILABLE_IN_SANDBOX'; END $f$;
CREATE OR REPLACE FUNCTION private.fn_lf_pre_ekb_clean_retry_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'extensions'
AS $function$
declare
  v_operation text;
  v_evidence_sha text;
  v_missing_gate bigint;
begin
  if new.status<>'PASS_CLEAN' then
    return new;
  end if;

  select operation_code into v_operation
  from public.lf_operation_execution
  where execution_id=new.execution_id;

  if not public.lf_pre_ekb_gate_consumer_v1(v_operation) then
    return new;
  end if;

  select r.id into v_missing_gate
  from public.lf_operation_gate_check_results r
  where r.execution_id=new.execution_id
    and r.check_status in ('FAIL','BLOCKED')
    and not exists (
      select 1
      from public.lf_eventos e
      where e.evento_tipo='REMEDIACION_GOBERNANZA'
        and e.created_by_execution_id=r.execution_id
        and e.origen='LF_PRE_EKB_GATE_AUTOPERSIST_V1'
        and e.payload->>'persistence_result'='EKB_PERSISTED'
        and (e.payload->>'gate_check_result_id')::bigint=r.id
    )
  order by r.id
  limit 1;

  if v_missing_gate is not null then
    raise exception 'BLOCKED_EKB_PERSISTENCE:GATE_CHECK_RESULT:%',v_missing_gate;
  end if;

  if tg_op='UPDATE'
     and (
       upper(old.status) like 'BLOCK%'
       or upper(old.status) like 'FAIL%'
       or upper(old.status) like 'RETURN%'
     ) then
    v_evidence_sha:=encode(
      extensions.digest(convert_to(coalesce(old.evidence_payload,'{}'::jsonb)::text,'UTF8'),'sha256'),
      'hex'
    );

    if not exists (
      select 1
      from public.lf_eventos e
      where e.evento_tipo='REMEDIACION_GOBERNANZA'
        and e.created_by_execution_id=new.execution_id
        and e.origen='LF_PRE_EKB_GATE_AUTOPERSIST_V1'
        and e.payload->>'persistence_result'='EKB_PERSISTED'
        and e.payload->'writer_receipt' is not null
        and exists (
          select 1
          from public.lf_operation_execution c
          where c.execution_id=e.payload->>'child_execution_id'
            and c.checkpoint_payload->>'finding_fingerprint'=e.payload->>'finding_fingerprint'
        )
        and e.payload->>'finding_fingerprint'=encode(
          extensions.digest(
            convert_to(new.execution_id||'|'||new.step_id||'|'||old.status||'|'||
              coalesce(
                nullif(old.evidence_payload->>'blocked_reason_code',''),
                nullif(old.evidence_payload->'blocking_codes'->>0,''),
                nullif(old.evidence_payload->'blocking_findings'->>0,''),
                old.status
              )||'|'||v_evidence_sha,'UTF8'
            ),
            'sha256'
          ),
          'hex'
        )
    ) then
      raise exception 'BLOCKED_EKB_PERSISTENCE:STEP_FAILURE:%',new.step_id;
    end if;
  end if;

  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION private.fn_lf_pre_ekb_step_failure_autopersist_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
declare
  v_operation text;
  v_receipt jsonb;
  v_err text;
begin
  select operation_code into v_operation
  from public.lf_operation_execution
  where execution_id=new.execution_id;

  if not public.lf_pre_ekb_gate_consumer_v1(v_operation)
     or not (
       upper(new.status) like 'BLOCK%'
       or upper(new.status) like 'FAIL%'
       or upper(new.status) like 'RETURN%'
     ) then
    return new;
  end if;

  begin
    v_receipt:=public.lf_pre_ekb_step_failure_dispatch_v1(new.execution_id,new.step_id);
  exception when others then
    v_err:=sqlstate||':'||sqlerrm;

    insert into public.lf_eventos(
      evento_tipo,entidad_tipo,entidad_codigo,descripcion,severidad,payload,origen,created_by_execution_id
    ) values (
      'REMEDIACION_GOBERNANZA','LF_PRE_EKB_AUTOPERSIST','BLOCKED_EKB_PERSISTENCE',
      'Step failure is durable but EKB autopersistence failed; clean retry remains blocked',
      'WARN',
      jsonb_build_object(
        'evidence_schema_version','operational-event/v2',
        'execution_id',new.execution_id,
        'producer','LF_PRE_EKB_GATE_AUTOPERSIST_V1',
        'purpose','Persist fail-closed evidence that a durable non-pass step could not yet be written to EKB',
        'occurred_at',clock_timestamp(),
        'acceptance_declared',false,
        'persistence_result','BLOCKED_EKB_PERSISTENCE',
        'operation_code',v_operation,
        'step_id',new.step_id,
        'status',new.status,
        'evidence_ref',new.evidence_ref,
        'error',v_err
      ),
      'LF_PRE_EKB_GATE_AUTOPERSIST_V1',
      new.execution_id
    );

    return new;
  end;

  return new;
end;
$function$
;
DO $$ BEGIN
 IF md5(pg_get_functiondef('private.fn_lf_pre_ekb_clean_retry_guard_v1()'::regprocedure))<>'c8bb54253f0c55d240d4c1471313e81b'
 OR md5(pg_get_functiondef('private.fn_lf_pre_ekb_step_failure_autopersist_v1()'::regprocedure))<>'d4bcd623c0a89d1cbb3f45226fcf0af5'
 THEN RAISE EXCEPTION 'PRE_EKB_PREIMAGE_MISMATCH'; END IF; END $$;
CREATE TRIGGER trg_lf_pre_ekb_clean_retry_guard_v1 BEFORE INSERT OR UPDATE OF status ON public.lf_operation_execution_steps
 FOR EACH ROW EXECUTE FUNCTION private.fn_lf_pre_ekb_clean_retry_guard_v1();
CREATE TRIGGER trg_lf_pre_ekb_step_failure_autopersist_v1 AFTER INSERT OR UPDATE OF status ON public.lf_operation_execution_steps
 FOR EACH ROW EXECUTE FUNCTION private.fn_lf_pre_ekb_step_failure_autopersist_v1();
-- Stand-in for the BEFORE authority guards: rejects one sentinel status.
CREATE FUNCTION public.lf_test_before_guard() RETURNS trigger LANGUAGE plpgsql AS $f$
BEGIN IF NEW.status='GUARD_REJECT_TEST' THEN RAISE EXCEPTION 'GUARD_REJECTED'; END IF; RETURN NEW; END $f$;
CREATE TRIGGER trg_lf_db_operation_step_authority_guard_v1 BEFORE INSERT OR UPDATE OF status, evidence_payload ON public.lf_operation_execution_steps
 FOR EACH ROW EXECUTE FUNCTION public.lf_test_before_guard();
-- Pre-existing history whose rows and hashes must not change.
INSERT INTO public.lf_operation_execution VALUES ('EXEC-HIST','CREACION_PERFIL_LF','PERFIL','PERFIL-X',NULL,NULL,'COMPLETED','{}',repeat('1',64),'{}');
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload) VALUES ('EXEC-HIST',1,'router','STEP_CLEAN_PASS','{"x":1.50}');
CREATE TABLE public.test_hist AS SELECT md5(string_agg(t::text, '|' ORDER BY execution_id, step_order)) AS h FROM public.lf_operation_execution_steps t;

-- 1. Rollback: without Train authority the migration must fail and leave nothing behind.
\set ON_ERROR_STOP off
\i :migration
\set ON_ERROR_STOP on
ROLLBACK;
DO $$ BEGIN
 IF to_regclass('private.lf_operation_step_attempts_v1') IS NOT NULL OR to_regprocedure('private.lf_canonical_json_jcs_v1(jsonb)') IS NOT NULL
 OR EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_lf_step_attempt_shadow_capture_v1')
 OR EXISTS (SELECT 1 FROM public.lf_error_knowledge) THEN RAISE EXCEPTION 'ROLLBACK_LEFT_OBJECTS'; END IF;
 RAISE NOTICE 'ROLLBACK_WITHOUT_AUTHORITY_OK';
END $$;

-- 2. Apply with Train authority.
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
VALUES (concat('EXEC-DB-TRAIN-PR1-',left(:'migration_code',14),'-R1'),'ACTUALIZACION_DB_LF','MIGRATION',:'migration_code',
 'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'migration_code'||'.sql','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1"}');
\i :migration
\if :{?reuse_migration}
-- 2b. Lote 3 pilot: rollback without its own Train authority, then apply on top of Lote 2.
\set ON_ERROR_STOP off
\i :reuse_migration
\set ON_ERROR_STOP on
ROLLBACK;
DO $$ BEGIN
 IF to_regprocedure('public.lf_harness_reuse_candidate_v1(text,text)') IS NOT NULL
 OR EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_lf_harness_reuse_claim_guard_v1')
 OR (SELECT mode FROM private.lf_harness_shadow_scope_v1 WHERE operation_code='CREACION_PERFIL_LF')<>'SHADOW'
 OR EXISTS (SELECT 1 FROM private.lf_harness_normalization_keys_v1 WHERE normalization_version=2) THEN RAISE EXCEPTION 'REUSE_ROLLBACK_LEFT_OBJECTS'; END IF;
 RAISE NOTICE 'REUSE_ROLLBACK_WITHOUT_AUTHORITY_OK';
END $$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
VALUES (concat('EXEC-DB-TRAIN-PR2-',left(:'reuse_migration_code',14),'-R2'),'ACTUALIZACION_DB_LF','MIGRATION',:'reuse_migration_code',
 'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'reuse_migration_code'||'.sql','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":"2","train_run_id":"2"}');
\i :reuse_migration
\if :{?selfref_migration}
-- 2c. Lote 3b: rollback without its own Train authority, then apply on top of Lote 3.
\set ON_ERROR_STOP off
\i :selfref_migration
\set ON_ERROR_STOP on
ROLLBACK;
DO $$ BEGIN
 IF to_regprocedure('private.lf_harness_artifact_v1(jsonb,text,integer)') IS NOT NULL
 OR (SELECT normalization_version FROM private.lf_harness_shadow_scope_v1 WHERE operation_code='CREACION_PERFIL_LF')<>2
 OR EXISTS (SELECT 1 FROM private.lf_harness_normalization_keys_v1 WHERE normalization_version=3) THEN RAISE EXCEPTION 'SELFREF_ROLLBACK_LEFT_OBJECTS'; END IF;
 RAISE NOTICE 'SELFREF_ROLLBACK_WITHOUT_AUTHORITY_OK';
END $$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
VALUES (concat('EXEC-DB-TRAIN-PR3-',left(:'selfref_migration_code',14),'-R3'),'ACTUALIZACION_DB_LF','MIGRATION',:'selfref_migration_code',
 'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'selfref_migration_code'||'.sql','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":"3","train_run_id":"3"}');
\i :selfref_migration
\if :{?recovery_migration}
-- 2d. Capability 5 (recovery plan): rollback without its own Train authority, then apply on top of Lote 3b.
\set ON_ERROR_STOP off
\i :recovery_migration
\set ON_ERROR_STOP on
ROLLBACK;
DO $$ BEGIN
 IF to_regprocedure('public.lf_harness_recovery_plan_v1(text)') IS NOT NULL THEN RAISE EXCEPTION 'RECOVERY_ROLLBACK_LEFT_OBJECTS'; END IF;
 RAISE NOTICE 'RECOVERY_ROLLBACK_WITHOUT_AUTHORITY_OK';
END $$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
VALUES (concat('EXEC-DB-TRAIN-PR5-',left(:'recovery_migration_code',14),'-R5'),'ACTUALIZACION_DB_LF','MIGRATION',:'recovery_migration_code',
 'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'recovery_migration_code'||'.sql','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":"5","train_run_id":"5"}');
\i :recovery_migration
\endif
\if :{?context_migration}
-- 2e. Capability 7 (adaptive context): rollback without its own Train authority, then apply on top of Lote 3b.
\set ON_ERROR_STOP off
\i :context_migration
\set ON_ERROR_STOP on
ROLLBACK;
DO $$ BEGIN
 IF to_regclass('private.lf_harness_context_reads_v1') IS NOT NULL OR to_regprocedure('public.lf_harness_context_index_v1(text,text)') IS NOT NULL THEN RAISE EXCEPTION 'CONTEXT_ROLLBACK_LEFT_OBJECTS'; END IF;
 RAISE NOTICE 'CONTEXT_ROLLBACK_WITHOUT_AUTHORITY_OK';
END $$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
VALUES (concat('EXEC-DB-TRAIN-PR7-',left(:'context_migration_code',14),'-R7'),'ACTUALIZACION_DB_LF','MIGRATION',:'context_migration_code',
 'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'context_migration_code'||'.sql','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":"7","train_run_id":"7"}');
\i :context_migration
\endif
\endif
\endif
CREATE TEMP TABLE jcs_vectors AS SELECT :'vectors'::jsonb AS doc;

DO $t$
DECLARE v jsonb; got text; failed boolean;
BEGIN
 -- 3. Shared RFC 8785 vectors (same file as the Python twin).
 FOR v IN SELECT jsonb_array_elements(doc->'vectors') FROM jcs_vectors LOOP
  IF (v->>'error')::boolean IS TRUE THEN
   failed := false;
   BEGIN PERFORM private.lf_canonical_json_jcs_v1((v->>'input')::jsonb); EXCEPTION WHEN OTHERS THEN failed := true; END;
   IF NOT failed THEN RAISE EXCEPTION 'JCS_VECTOR_NOT_REJECTED:%', v->>'name'; END IF;
  ELSE
   got := private.lf_canonical_json_jcs_v1((v->>'input')::jsonb);
   IF got IS DISTINCT FROM v->>'expected' THEN RAISE EXCEPTION 'JCS_VECTOR_FAIL:% got=% expected=%', v->>'name', got, v->>'expected'; END IF;
  END IF;
 END LOOP;
 IF private.lf_canonical_sha256_v1('{"a":1.0}') <> encode(extensions.digest('{"a":1}','sha256'),'hex') THEN RAISE EXCEPTION 'JCS_SHA'; END IF;
 RAISE NOTICE 'JCS_VECTORS_OK:%', (SELECT jsonb_array_length(doc->'vectors') FROM jcs_vectors);
END $t$;

-- Helper: run a full 40-step Creator execution in execution order.
-- With p_reuse the worker asks for a reuse candidate first (as the Creator snapshot will) and, when offered,
-- submits that artifact with its claim instead of producing; the step is still judged and recorded as usual.
CREATE FUNCTION pg_temp.run_exec(p_exec text, p_tree text, p_extra jsonb DEFAULT '{}', p_target text DEFAULT 'PERFIL-T',
 p_reuse boolean DEFAULT false) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE s record; c jsonb; ev jsonb;
BEGIN
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest,request_sha256)
 VALUES (p_exec,'CREACION_PERFIL_LF','PERFIL',p_target,'IN_PROGRESS',
  jsonb_build_object('execution_mode','GPT_NATIVE','creator_continuity_binding',jsonb_build_object('candidate_tree',p_tree)),repeat('9',64));
 FOR s IN SELECT step_id, step_order FROM public.lf_operation_steps ORDER BY coalesce(execution_order,-1) LOOP
  ev := jsonb_build_object('result_for', s.step_id, 'score', 1.50, 'execution_id', p_exec,
    'attempt_history', jsonb_build_array(p_exec), 'mini_judge_result','STEP_CLEAN_PASS') || coalesce(p_extra->s.step_id,'{}');
  IF p_reuse THEN
   c := public.lf_harness_reuse_candidate_v1(p_exec, s.step_id);
   IF c->>'status'='CANDIDATE' THEN ev := (c->'evidence_payload') || jsonb_build_object('harness_reuse', c->'claim'); END IF;
  END IF;
  INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload)
  VALUES (p_exec, s.step_order, s.step_id, 'STEP_CLEAN_PASS', ev);
 END LOOP;
END $f$;

DO $t$
DECLARE n integer; r record; t0 timestamptz; with_ms numeric; without_ms numeric;
BEGIN
 -- 4. First execution: 40 attempts, three identities, nothing reusable yet.
 PERFORM pg_temp.run_exec('EXEC-A','tree-1');
 SELECT count(*) INTO n FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-A';
 IF n<>40 THEN RAISE EXCEPTION 'A_ATTEMPTS:%',n; END IF;
 IF EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-A' AND reuse_decision<>'FULL_BUILD_AND_JUDGE') THEN RAISE EXCEPTION 'A_REUSE'; END IF;
 IF (SELECT count(*) FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-A' AND build_inputs_complete AND effect_class='COGNITIVE_RESULT' AND step_id<>'sandbox')<>(SELECT count(*) FROM private.lf_harness_step_class_v1 WHERE effect_class='COGNITIVE_RESULT' AND step_id<>'sandbox') THEN
  RAISE EXCEPTION 'A_INPUTS_INCOMPLETE:%', (SELECT jsonb_agg(jsonb_build_object(step_id,missing_inputs)) FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-A' AND NOT build_inputs_complete AND effect_class='COGNITIVE_RESULT' AND step_id<>'sandbox'); END IF;

 -- 5. Same request/candidate in a new execution: cognitive steps would be reused (artifact equal), judge still required;
 --    effects/authorizations/reads never; repeated effects detected by idempotency key; report_output never.
 PERFORM pg_temp.run_exec('EXEC-B','tree-1');
 SELECT count(*) INTO n FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-B' AND reuse_decision='WOULD_REUSE_SHADOW' AND artifact_equal_to_reuse_source;
 -- All cognitive steps except report_output (never reused) and sandbox (no consumed_refs in this run).
 -- With the Lote 3 pilot applied, steps with an always-rerun facet (duplicate_check) are rebuilt as well.
 IF n<>(SELECT count(*)-2 FROM private.lf_harness_step_class_v1 WHERE effect_class='COGNITIVE_RESULT')
   - (SELECT count(*) FROM private.lf_harness_step_class_v1 c WHERE to_regprocedure('public.lf_harness_reuse_candidate_v1(text,text)') IS NOT NULL
      AND c.effect_class='COGNITIVE_RESULT' AND EXISTS (SELECT 1 FROM jsonb_array_elements(c.facets) f WHERE (f->>'always_rerun')::boolean))
 THEN RAISE EXCEPTION 'B_WOULD_REUSE:%',n; END IF;
 IF EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-B' AND effect_class IN ('EFFECT','AUTHORIZATION','DETERMINISTIC_READ') AND reuse_decision<>'FULL_BUILD_AND_JUDGE') THEN RAISE EXCEPTION 'B_EFFECT_TRANSFERRED'; END IF;
 IF (SELECT reuse_reason FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-B' AND step_id='report_output')<>'STEP_NEVER_REUSED' THEN RAISE EXCEPTION 'B_REPORT'; END IF;
 IF (SELECT count(*) FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-B' AND effect_class='EFFECT' AND effect_repeat_of_attempt_id IS NOT NULL)<>4 THEN RAISE EXCEPTION 'B_EFFECT_REPEAT'; END IF;
 IF (SELECT count(DISTINCT artifact_sha256) FROM private.lf_operation_step_attempts_v1 WHERE step_id='intake')<>1 THEN RAISE EXCEPTION 'NORMALIZATION_IGNORED_EXECUTION_ID'; END IF;

 -- 6. Candidate tree changes: only steps whose inputs reach the candidate are rebuilt.
 PERFORM pg_temp.run_exec('EXEC-C','tree-2');
 IF (SELECT reuse_decision FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-C' AND step_id='classification')<>'WOULD_REUSE_SHADOW' THEN RAISE EXCEPTION 'C_CLASSIFICATION'; END IF;
 IF (SELECT reuse_decision FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-C' AND step_id='canonical_design')<>'FULL_BUILD_AND_JUDGE' THEN RAISE EXCEPTION 'C_CANONICAL'; END IF;
 IF (SELECT reuse_decision FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-C' AND step_id='rule_trace')<>'WOULD_REUSE_SHADOW' THEN RAISE EXCEPTION 'C_RULE_TRACE_SHOULD_FOLLOW_UPSTREAM_ARTIFACT'; END IF;
 RAISE NOTICE 'C_GRANULAR: rebuilt=% would_reuse=%',
  (SELECT count(*) FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-C' AND effect_class='COGNITIVE_RESULT' AND reuse_decision='FULL_BUILD_AND_JUDGE'),
  (SELECT count(*) FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-C' AND reuse_decision='WOULD_REUSE_SHADOW');

 -- 7. Sandbox dependencies: observed consumption vs fallback; duplicate_check lookup facet always re-runs.
 PERFORM pg_temp.run_exec('EXEC-D','tree-1','{"sandbox":{"consumed_refs":["evals_depth_validation",{"step_id":"canonical_design"}]},"canonical_design":{"standard_refs":["https://` www.omg.org/spec/"]}}');
 SELECT * INTO r FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-D' AND step_id='sandbox';
 IF r.dependency_source<>'OBSERVED_CONSUMPTION' OR (SELECT count(*) FROM jsonb_object_keys(r.build_inputs->'upstream'))<>2 THEN RAISE EXCEPTION 'D_SANDBOX:%',r.build_inputs; END IF;
 -- Case 3: sandbox without consumed_refs never closes its dependencies.
 SELECT * INTO r FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-A' AND step_id='sandbox';
 IF r.dependency_source<>'CONSUMPTION_UNVERIFIABLE' OR r.build_inputs_complete OR r.reuse_decision<>'FULL_BUILD_AND_JUDGE' THEN RAISE EXCEPTION 'A_SANDBOX_CLOSED_WITHOUT_REFS'; END IF;
 IF (SELECT reuse_reason FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-B' AND step_id='sandbox')<>'BUILD_INPUTS_UNRESOLVED' THEN RAISE EXCEPTION 'B_SANDBOX_REUSED_WITHOUT_REFS'; END IF;
 -- Case 3: empty refs, an unknown ref, a later step and a non-step test ref are all unverifiable.
 PERFORM pg_temp.run_exec('EXEC-S1','tree-1','{"sandbox":{"consumed_refs":[]}}');
 PERFORM pg_temp.run_exec('EXEC-S2','tree-1','{"sandbox":{"consumed_refs":["evals_depth_validation","no_such_step"]}}');
 PERFORM pg_temp.run_exec('EXEC-S3','tree-1','{"sandbox":{"consumed_refs":["manifest"]}}');
 PERFORM pg_temp.run_exec('EXEC-S4','tree-1','{"sandbox":{"consumed_refs":[{"test":"tests/x.py"}]}}');
 IF (SELECT count(*) FROM private.lf_operation_step_attempts_v1 WHERE execution_id IN ('EXEC-S1','EXEC-S2','EXEC-S3','EXEC-S4') AND step_id='sandbox'
   AND dependency_source='CONSUMPTION_UNVERIFIABLE' AND NOT build_inputs_complete AND missing_inputs ? 'consumed_refs:UNVERIFIABLE'
   AND reuse_decision='FULL_BUILD_AND_JUDGE')<>4 THEN RAISE EXCEPTION 'SANDBOX_UNVERIFIABLE_REFS_CLOSED'; END IF;
 IF (SELECT rerun_required_facets FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-D' AND step_id='duplicate_check')<>'["duplicate_lookup"]' THEN RAISE EXCEPTION 'D_FACETS'; END IF;
 IF (SELECT evidence_integrity_findings->0->>'occurrences' FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-D' AND step_id='canonical_design')<>'1' THEN RAISE EXCEPTION 'D_INTEGRITY'; END IF;

 -- 8. Retry overwrite on the same row: both attempts are kept (attempt_no 1 and 2) and the exact PRE_EKB autopersist path still runs.
 UPDATE public.lf_operation_execution_steps SET status='RETURN_TO_WORKER_FOR_SELF_REPAIR', evidence_payload=evidence_payload||'{"v":2}' WHERE execution_id='EXEC-D' AND step_id='rubric';
 UPDATE public.lf_operation_execution_steps SET status='STEP_CLEAN_PASS', evidence_payload=evidence_payload||'{"v":3}' WHERE execution_id='EXEC-D' AND step_id='rubric';
 IF (SELECT array_agg(attempt_no ORDER BY attempt_id)::text FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-D' AND step_id='rubric')<>'{1,2,3}' THEN RAISE EXCEPTION 'D_RETRY_ATTEMPTS'; END IF;
 IF NOT EXISTS (SELECT 1 FROM public.lf_eventos WHERE created_by_execution_id='EXEC-D' AND payload->>'step_id'='rubric') THEN RAISE EXCEPTION 'PRE_EKB_AUTOPERSIST_NOT_RUN'; END IF;
 -- A notes-only update is not a new attempt.
 UPDATE public.lf_operation_execution_steps SET notes='x' WHERE execution_id='EXEC-D' AND step_id='rubric';
 IF (SELECT count(*) FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-D' AND step_id='rubric')<>3 THEN RAISE EXCEPTION 'NOTES_ONLY_CAPTURED'; END IF;

 -- 9. Shadow never blocks: a capture error (number outside double range) leaves the step write intact and no ledger row.
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload)
 VALUES ('EXEC-A',1000,'intake','STEP_CLEAN_PASS','{"n":1e400}');
 IF NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-A' AND step_order=1000) THEN RAISE EXCEPTION 'SHADOW_BLOCKED_WRITE'; END IF;
 IF EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-A' AND step_order=1000) THEN RAISE EXCEPTION 'FAILED_CAPTURE_IN_LEDGER'; END IF;

 -- 10. Rejected writes leave no attempt: a BEFORE guard rejection and the exact PRE_EKB clean-retry guard.
 n := (SELECT count(*) FROM private.lf_operation_step_attempts_v1);
 BEGIN
  UPDATE public.lf_operation_execution_steps SET status='GUARD_REJECT_TEST' WHERE execution_id='EXEC-A' AND step_id='intake' AND step_order<>1000;
 EXCEPTION WHEN OTHERS THEN NULL; END;
 BEGIN
  UPDATE public.lf_operation_execution_steps SET status='PASS_CLEAN' WHERE execution_id='EXEC-D' AND step_id='compatibility';
  UPDATE public.lf_operation_execution_steps SET status='RETURN_TO_WORKER_FOR_SELF_REPAIR' WHERE execution_id='EXEC-D' AND step_id='compatibility';
  UPDATE public.lf_operation_execution_steps SET status='PASS_CLEAN' WHERE execution_id='EXEC-D' AND step_id='compatibility';
  RAISE EXCEPTION 'CLEAN_RETRY_GUARD_DID_NOT_FIRE';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM NOT LIKE 'BLOCKED_EKB_PERSISTENCE:STEP_FAILURE:%' THEN RAISE; END IF;
 END;
 IF (SELECT count(*) FROM private.lf_operation_step_attempts_v1)<>n THEN RAISE EXCEPTION 'REJECTED_WRITE_LEFT_ATTEMPT'; END IF;

 -- 11. Case 1: pinned revision resolved statically; unverifiable identity is recorded and excluded from reuse.
 IF EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-A' AND (contract_source<>'PINNED_REVISION' OR NOT identity_verifiable OR operation_revision_sha256<>repeat('a',64))) THEN RAISE EXCEPTION 'PIN_SOURCE'; END IF;
 PERFORM pg_temp.run_exec('EXEC-PIN','tree-1');
 IF (SELECT reuse_decision FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-PIN' AND step_id='intake')<>'FULL_BUILD_AND_JUDGE' THEN RAISE EXCEPTION 'PINNED_CONTRACT_CHANGE_NOT_SEEN'; END IF;
 IF (SELECT reuse_decision FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-PIN' AND step_id='research_pack')<>'WOULD_REUSE_SHADOW' THEN RAISE EXCEPTION 'PINNED_CONTRACT_OVER_INVALIDATED'; END IF;
 PERFORM pg_temp.run_exec('EXEC-UNPINNED','tree-1');
 PERFORM pg_temp.run_exec('EXEC-RESOLVER-ERR','tree-1');
 IF (SELECT count(*) FROM private.lf_operation_step_attempts_v1 WHERE execution_id IN ('EXEC-UNPINNED','EXEC-RESOLVER-ERR')
   AND contract_source='UNVERIFIABLE_REVISION' AND NOT identity_verifiable)<>80 THEN RAISE EXCEPTION 'UNVERIFIABLE_NOT_RECORDED'; END IF;
 IF EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 WHERE execution_id IN ('EXEC-UNPINNED','EXEC-RESOLVER-ERR') AND reuse_decision<>'FULL_BUILD_AND_JUDGE') THEN RAISE EXCEPTION 'UNVERIFIABLE_REUSED'; END IF;
 IF (SELECT reuse_reason FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-UNPINNED' AND step_id='intake')<>'REVISION_IDENTITY_UNVERIFIABLE' THEN RAISE EXCEPTION 'UNVERIFIABLE_REASON'; END IF;
 -- An unverifiable attempt is never a reuse source: the next run of the same identity finds only verifiable sources.
 IF EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 x JOIN private.lf_operation_step_attempts_v1 src ON src.attempt_id=x.would_reuse_from_attempt_id
   WHERE NOT src.identity_verifiable) THEN RAISE EXCEPTION 'UNVERIFIABLE_USED_AS_SOURCE'; END IF;
 -- A manifest revision that disagrees with the pinned one is unverifiable.
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest,request_sha256)
 VALUES ('EXEC-REV-MISMATCH','CREACION_PERFIL_LF','PERFIL','PERFIL-T','IN_PROGRESS','{"operation_revision_sha256":"bbbb"}',repeat('9',64));
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload) VALUES ('EXEC-REV-MISMATCH',8,'intake','STEP_CLEAN_PASS','{"result_for":"intake","score":1.50}');
 IF (SELECT contract_source FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-REV-MISMATCH')<>'UNVERIFIABLE_REVISION' THEN RAISE EXCEPTION 'REV_MISMATCH_ACCEPTED'; END IF;

 -- Case 2: a later failed attempt of a dependency invalidates its earlier PASS, for dependents and as a reuse source.
 PERFORM pg_temp.run_exec('EXEC-F','tree-1');
 UPDATE public.lf_operation_execution_steps SET status='RETURN_TO_WORKER_FOR_SELF_REPAIR' WHERE execution_id='EXEC-F' AND step_id='classification';
 UPDATE public.lf_operation_execution_steps SET evidence_payload=evidence_payload||'{"v":2}' WHERE execution_id='EXEC-F' AND step_id='generic_vs_specific';
 SELECT * INTO r FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-F' AND step_id='generic_vs_specific' ORDER BY attempt_id DESC LIMIT 1;
 IF r.build_inputs_complete OR NOT r.missing_inputs ? 'step:classification' OR r.reuse_decision<>'FULL_BUILD_AND_JUDGE' THEN RAISE EXCEPTION 'STALE_PASS_ACCEPTED:%', r.missing_inputs; END IF;
 PERFORM pg_temp.run_exec('EXEC-G','tree-1');
 IF EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 g JOIN private.lf_operation_step_attempts_v1 src ON src.attempt_id=g.would_reuse_from_attempt_id
   WHERE g.execution_id='EXEC-G' AND src.execution_id='EXEC-F' AND src.step_id='classification') THEN RAISE EXCEPTION 'SUPERSEDED_PASS_USED_AS_SOURCE'; END IF;
 IF (SELECT reuse_decision FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-G' AND step_id='classification')<>'WOULD_REUSE_SHADOW' THEN RAISE EXCEPTION 'G_CLASSIFICATION'; END IF;

 -- 12. Out-of-scope operations are not captured.
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status) VALUES ('EXEC-OTHER','OTRA_OPERACION','X','X','IN_PROGRESS');
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload) VALUES ('EXEC-OTHER',1,'router','STEP_CLEAN_PASS','{}');
 IF EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-OTHER') THEN RAISE EXCEPTION 'OUT_OF_SCOPE_CAPTURED'; END IF;

 -- 13. Append-only.
 BEGIN UPDATE private.lf_operation_step_attempts_v1 SET step_status='X'; RAISE EXCEPTION 'UPDATE_ALLOWED'; EXCEPTION WHEN OTHERS THEN IF SQLERRM NOT LIKE 'LF_HARNESS_APPEND_ONLY%' THEN RAISE; END IF; END;
 BEGIN DELETE FROM private.lf_operation_step_attempts_v1; RAISE EXCEPTION 'DELETE_ALLOWED'; EXCEPTION WHEN OTHERS THEN IF SQLERRM NOT LIKE 'LF_HARNESS_APPEND_ONLY%' THEN RAISE; END IF; END;
 BEGIN TRUNCATE private.lf_operation_step_attempts_v1; RAISE EXCEPTION 'TRUNCATE_ALLOWED'; EXCEPTION WHEN OTHERS THEN IF SQLERRM NOT LIKE 'LF_HARNESS_APPEND_ONLY%' THEN RAISE; END IF; END;
 BEGIN DELETE FROM private.lf_harness_step_class_v1; RAISE EXCEPTION 'CLASS_DELETE_ALLOWED'; EXCEPTION WHEN OTHERS THEN IF SQLERRM NOT LIKE 'LF_HARNESS_APPEND_ONLY%' THEN RAISE; END IF; END;

 -- 14. Overhead: in-trigger self-measurement plus end-to-end delta for 40 step writes with and without the trigger.
 t0 := clock_timestamp(); PERFORM pg_temp.run_exec('EXEC-T1','tree-1'); with_ms := extract(epoch FROM clock_timestamp()-t0)*1000;
 ALTER TABLE public.lf_operation_execution_steps DISABLE TRIGGER trg_lf_step_attempt_shadow_capture_v1;
 t0 := clock_timestamp(); PERFORM pg_temp.run_exec('EXEC-T2','tree-1'); without_ms := extract(epoch FROM clock_timestamp()-t0)*1000;
 ALTER TABLE public.lf_operation_execution_steps ENABLE TRIGGER trg_lf_step_attempt_shadow_capture_v1;
 -- Largest live Creator evidence is ~20 KB per step (2026-12-09 read): measure at that size too.
 PERFORM pg_temp.run_exec('EXEC-T3','tree-1', (SELECT jsonb_object_agg(step_id, jsonb_build_object('blob',
   (SELECT jsonb_agg(jsonb_build_object('id', i, 'ref', 'https://example.org/'||i, 'score', i/7.0, 'text', repeat('x', 30))) FROM generate_series(1,230) i)))
   FROM public.lf_operation_steps));
 RAISE NOTICE 'OVERHEAD 40 steps: with=%ms without=%ms delta_per_step=%ms self_measured avg=%ms p95=%ms max=%ms',
  round(with_ms,1), round(without_ms,1), round((with_ms-without_ms)/40,2),
  (SELECT round(avg(harness_overhead_ms),2) FROM private.lf_operation_step_attempts_v1),
  (SELECT round(percentile_cont(0.95) WITHIN GROUP (ORDER BY harness_overhead_ms)::numeric,2) FROM private.lf_operation_step_attempts_v1),
  (SELECT max(harness_overhead_ms) FROM private.lf_operation_step_attempts_v1);
 RAISE NOTICE 'OVERHEAD 20KB evidence: avg=%ms max=%ms artifact_bytes_avg=%',
  (SELECT round(avg(harness_overhead_ms),2) FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-T3'),
  (SELECT max(harness_overhead_ms) FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-T3'),
  (SELECT round(avg(artifact_bytes)) FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-T3');
END $t$;

\if :{?reuse_migration}
-- 16. Lote 3 pilot through the REAL Creator recorder (exact live definitions, md5 checked). Only its two outer
--     dependencies are projections: the operation registry row and the live pinned-judges reader over this suite's
--     pinned-context stub. Steps are written only by public.lf_record_creacion_perfil_step_v1.
CREATE TABLE public.lf_operation_registry(operation_code text PRIMARY KEY, applies_to_asset_type text NOT NULL);
INSERT INTO public.lf_operation_registry VALUES ('CREACION_PERFIL_LF','PERFIL');
\i supabase/tests/fixtures/lf_creator_recorder_live_v1.sql
-- Exact live text (20261208211000).
CREATE OR REPLACE FUNCTION public.lf_creator_pinned_judges_v1(p_execution_id text)
RETURNS SETOF public.lf_operation_judges
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $fn$
  WITH pinned AS MATERIALIZED (SELECT public.lf_creator_pinned_context_v1(p_execution_id) AS context)
  SELECT jsonb_populate_record(NULL::public.lf_operation_judges, judges.value)
    FROM pinned, jsonb_array_elements(coalesce(context->'effective_judges', context#>'{revision_payload,judges}', '[]'::jsonb)) judges(value);
$fn$;
DO $$ BEGIN
 IF md5(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure))<>'c637dea759452e3fbf85e5b812f551e0'
 OR md5(pg_get_functiondef('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure))<>'f4ae5d7e7d7ce5478270366e53bd6851'
 THEN RAISE EXCEPTION 'LIVE_RECORDER_PREIMAGE_MISMATCH'; END IF;
END $$;
-- The eight reusable steps (intake..canonical_design) run under their current live contracts, bindings and judges:
-- exact snapshot read from LF_SUPABASE_SANDBOX on 2026-12-09, md5 of each ordered projection checked below.
CREATE TEMP TABLE live_reusable_steps AS SELECT $live${"contracts":[{"status":"ACTIVE","purpose":"Validar formulario mínimo y transformar la solicitud en payload operativo completo.","step_id":"intake","blocking_code":"BLOCKED_INTAKE_NOT_CLEAN","input_required":["profile_request_packet","operation_steps","intake_minimo"],"output_payload":["intake_minimo","step_result","blocking_codes","next_gate"],"pass_condition":{"must_have_evidence":"intake_minimo","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"intake_minimo","invented_source_or_destination":true},"mini_judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_INTAKE_V1","required_evidence_keys":["intake_minimo","step_result","blocking_codes"]},{"status":"ACTIVE","purpose":"Buscar duplicidad o perfil aplicable antes de crear un nuevo candidato.","step_id":"duplicate_check","blocking_code":"BLOCKED_DUPLICATE_CHECK_NOT_CLEAN","input_required":["profile_request_packet","operation_steps","duplicate_checked"],"output_payload":["duplicate_checked","step_result","blocking_codes","next_gate"],"pass_condition":{"must_have_evidence":"duplicate_checked","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"duplicate_checked","invented_source_or_destination":true},"mini_judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_DUPLICATE_CHECK_V1","required_evidence_keys":["duplicate_checked","step_result","blocking_codes"]},{"status":"ACTIVE","purpose":"Clasificar el tipo de perfil, dominio, alcance y roles de destino requeridos.","step_id":"classification","blocking_code":"BLOCKED_CLASSIFICATION_NOT_CLEAN","input_required":["profile_request_packet","operation_steps","perfil_lf_classified"],"output_payload":["perfil_lf_classified","step_result","blocking_codes","next_gate"],"pass_condition":{"must_have_evidence":"perfil_lf_classified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"perfil_lf_classified","invented_source_or_destination":true},"mini_judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_CLASSIFICATION_V1","required_evidence_keys":["perfil_lf_classified","step_result","blocking_codes"]},{"status":"ACTIVE","purpose":"Validar nombre y alcance para evitar perfiles genéricos o demasiado específicos sin justificación.","step_id":"generic_vs_specific","blocking_code":"BLOCKED_GENERIC_VS_SPECIFIC_NOT_CLEAN","input_required":["profile_request_packet","operation_steps","naming_validated"],"output_payload":["naming_validated","step_result","blocking_codes","next_gate"],"pass_condition":{"must_have_evidence":"naming_validated","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"naming_validated","invented_source_or_destination":true},"mini_judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_GENERIC_VS_SPECIFIC_V1","required_evidence_keys":["naming_validated","step_result","blocking_codes"]},{"status":"ACTIVE","purpose":"Reunir insumos internos/externos confiables o declarar gaps sin inventar evidencia.","step_id":"research_pack","blocking_code":"BLOCKED_RESEARCH_PACK_NOT_CLEAN","input_required":["profile_request_packet","operation_steps","internal_public_trusted_sources"],"output_payload":["internal_public_trusted_sources","step_result","blocking_codes","next_gate"],"pass_condition":{"must_have_evidence":"internal_public_trusted_sources","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"internal_public_trusted_sources","invented_source_or_destination":true},"mini_judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_RESEARCH_PACK_V1","required_evidence_keys":["internal_public_trusted_sources","step_result","blocking_codes"]},{"status":"ACTIVE","purpose":"Convertir investigación en reglas trazables, no recomendaciones sueltas.","step_id":"research_to_rules_matrix","blocking_code":"BLOCKED_RESEARCH_TO_RULES_MATRIX_NOT_CLEAN","input_required":["profile_request_packet","operation_steps","research_to_rules_matrix_present"],"output_payload":["research_to_rules_matrix_present","step_result","blocking_codes","next_gate"],"pass_condition":{"must_have_evidence":"research_to_rules_matrix_present","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"research_to_rules_matrix_present","invented_source_or_destination":true},"mini_judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_RESEARCH_TO_RULES_MATRIX_V1","required_evidence_keys":["research_to_rules_matrix_present","step_result","blocking_codes"]},{"status":"ACTIVE","purpose":"Definir decisiones operativas, criterios y tradeoffs trazables.","step_id":"decision_matrix","blocking_code":"BLOCKED_DECISION_MATRIX_NOT_CLEAN","input_required":["profile_request_packet","operation_steps","decision_matrix_present"],"output_payload":["decision_matrix_present","step_result","blocking_codes","next_gate"],"pass_condition":{"must_have_evidence":"decision_matrix_present","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"decision_matrix_present","invented_source_or_destination":true},"mini_judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_DECISION_MATRIX_V1","required_evidence_keys":["decision_matrix_present","step_result","blocking_codes"]},{"status":"ACTIVE","purpose":"Diseñar el perfil/pack candidato con estructura canónica y límites explícitos.","step_id":"canonical_design","blocking_code":"BLOCKED_CANONICAL_DESIGN_NOT_CLEAN","input_required":["profile_request_packet","operation_steps","design_complete"],"output_payload":["design_complete","step_result","blocking_codes","next_gate"],"pass_condition":{"must_have_evidence":"design_complete","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true,"source_snapshot_v1":{"mode":"SEAL_FROZEN_SOURCE","step_id":"canonical_design","guidance":"Pin exact published Git commit, tree and path/blob inventory; never copy the full candidate into a snapshot.","execution_order":150,"revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"}},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"design_complete","invented_source_or_destination":true,"snapshot_source_stale":"CREATOR_SNAPSHOT_SOURCE_STALE_OR_INVALID"},"mini_judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_CANONICAL_DESIGN_V1","required_evidence_keys":["design_complete","step_result","blocking_codes"]}],"bindings":[{"status":"ACTIVE_ENFORCEMENT","step_id":"intake","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_INTAKE_V1","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_INTAKE_NOT_CLEAN","required_evidence_keys":["intake_minimo","step_result","blocking_codes"]},{"status":"ACTIVE_ENFORCEMENT","step_id":"duplicate_check","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_DUPLICATE_CHECK_V1","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_DUPLICATE_CHECK_NOT_CLEAN","required_evidence_keys":["duplicate_checked","step_result","blocking_codes"]},{"status":"ACTIVE_ENFORCEMENT","step_id":"classification","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_CLASSIFICATION_V1","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_CLASSIFICATION_NOT_CLEAN","required_evidence_keys":["perfil_lf_classified","step_result","blocking_codes"]},{"status":"ACTIVE_ENFORCEMENT","step_id":"generic_vs_specific","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_GENERIC_VS_SPECIFIC_V1","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_GENERIC_VS_SPECIFIC_NOT_CLEAN","required_evidence_keys":["naming_validated","step_result","blocking_codes"]},{"status":"ACTIVE_ENFORCEMENT","step_id":"research_pack","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_RESEARCH_PACK_V1","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_RESEARCH_PACK_NOT_CLEAN","required_evidence_keys":["internal_public_trusted_sources","step_result","blocking_codes"]},{"status":"ACTIVE_ENFORCEMENT","step_id":"research_to_rules_matrix","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_RESEARCH_TO_RULES_MATRIX_V1","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_RESEARCH_TO_RULES_MATRIX_NOT_CLEAN","required_evidence_keys":["research_to_rules_matrix_present","step_result","blocking_codes"]},{"status":"ACTIVE_ENFORCEMENT","step_id":"decision_matrix","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_DECISION_MATRIX_V1","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_DECISION_MATRIX_NOT_CLEAN","required_evidence_keys":["decision_matrix_present","step_result","blocking_codes"]},{"status":"ACTIVE_ENFORCEMENT","step_id":"canonical_design","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_CANONICAL_DESIGN_V1","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_CANONICAL_DESIGN_NOT_CLEAN","required_evidence_keys":["design_complete","step_result","blocking_codes"]}],"judges":[{"status":"ACTIVE_ENFORCEMENT","fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"judge_sha":"CONTRACT_CREACION_PERFIL_LF_INTAKE_V1","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_INTAKE_V1","result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_INTAKE_NOT_CLEAN"}},{"status":"ACTIVE_ENFORCEMENT","fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"judge_sha":"CONTRACT_CREACION_PERFIL_LF_DUPLICATE_CHECK_V1","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_DUPLICATE_CHECK_V1","result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_DUPLICATE_CHECK_NOT_CLEAN"}},{"status":"ACTIVE_ENFORCEMENT","fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"judge_sha":"CONTRACT_CREACION_PERFIL_LF_CLASSIFICATION_V1","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_CLASSIFICATION_V1","result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CLASSIFICATION_NOT_CLEAN"}},{"status":"ACTIVE_ENFORCEMENT","fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"judge_sha":"CONTRACT_CREACION_PERFIL_LF_GENERIC_VS_SPECIFIC_V1","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_GENERIC_VS_SPECIFIC_V1","result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_GENERIC_VS_SPECIFIC_NOT_CLEAN"}},{"status":"ACTIVE_ENFORCEMENT","fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"judge_sha":"CONTRACT_CREACION_PERFIL_LF_RESEARCH_PACK_V1","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_RESEARCH_PACK_V1","result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_RESEARCH_PACK_NOT_CLEAN"}},{"status":"ACTIVE_ENFORCEMENT","fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"judge_sha":"CONTRACT_CREACION_PERFIL_LF_RESEARCH_TO_RULES_MATRIX_V1","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_RESEARCH_TO_RULES_MATRIX_V1","result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_RESEARCH_TO_RULES_MATRIX_NOT_CLEAN"}},{"status":"ACTIVE_ENFORCEMENT","fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"judge_sha":"CONTRACT_CREACION_PERFIL_LF_DECISION_MATRIX_V1","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_DECISION_MATRIX_V1","result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_DECISION_MATRIX_NOT_CLEAN"}},{"status":"ACTIVE_ENFORCEMENT","fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"judge_sha":"CONTRACT_CREACION_PERFIL_LF_CANONICAL_DESIGN_V1","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_CANONICAL_DESIGN_V1","result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CANONICAL_DESIGN_NOT_CLEAN"}}]}$live$::jsonb AS v;
DO $l$ DECLARE v jsonb := (SELECT v FROM live_reusable_steps); BEGIN
 IF md5((v->'contracts')::text)<>'d250a36d68695dc3fe1698c6d30112b6' OR md5((v->'bindings')::text)<>'afc5452f2deffae2949d576009545258'
  OR md5((v->'judges')::text)<>'3feeec612776bfffec7f93d7ef1da9f4' THEN RAISE EXCEPTION 'LIVE_STEP_SNAPSHOT_MISMATCH'; END IF;
 UPDATE public.lf_operation_step_contracts c SET purpose=x->>'purpose', input_required=x->'input_required', output_payload=x->'output_payload',
  pass_condition=x->'pass_condition', block_condition=x->'block_condition', blocking_code=x->>'blocking_code', mini_judge_code=x->>'mini_judge_code',
  required_evidence_keys=x->'required_evidence_keys', status=x->>'status'
  FROM jsonb_array_elements(v->'contracts') x WHERE c.operation_code='CREACION_PERFIL_LF' AND c.step_id=x->>'step_id';
 UPDATE public.lf_operation_step_judge_bindings b SET judge_code=x->>'judge_code', clean_result_value=x->>'clean_result_value',
  blocked_result_value=x->>'blocked_result_value', return_result_value=x->>'return_result_value', required_evidence_keys=x->'required_evidence_keys', status=x->>'status'
  FROM jsonb_array_elements(v->'bindings') x WHERE b.operation_code='CREACION_PERFIL_LF' AND b.step_id=x->>'step_id';
 UPDATE public.lf_operation_judges j SET judge_sha=x->>'judge_sha', pass_if=x->'pass_if', fail_if=x->'fail_if', result_values=x->'result_values', status=x->>'status'
  FROM jsonb_array_elements(v->'judges') x WHERE j.operation_code='CREACION_PERFIL_LF' AND j.judge_code=x->>'judge_code';
 IF (SELECT count(*) FROM public.lf_operation_judges WHERE pass_if ? 'pass_condition_met')<>8 THEN RAISE EXCEPTION 'LIVE_JUDGES_NOT_LOADED'; END IF;
END $l$;
-- Steps outside the reuse pilot keep a minimal fixture judge (their own contracts are not under test here); the three
-- baseline-source contracts make the recorder inject its per-execution envelope (baseline_source).
UPDATE public.lf_operation_judges SET status='ACTIVE_ENFORCEMENT', pass_if='{"build_reviewed":true,"pass_minimum":["build_reviewed"]}', fail_if='{"build_broken":true}',
 result_values='["STEP_CLEAN_PASS","RETURN_TO_WORKER_FOR_SELF_REPAIR","STEP_BLOCKED"]' WHERE operation_code='CREACION_PERFIL_LF' AND NOT (pass_if ? 'pass_condition_met');
UPDATE public.lf_operation_step_judge_bindings SET required_evidence_keys='["result_for"]', blocked_result_value='STEP_BLOCKED'
 WHERE operation_code='CREACION_PERFIL_LF' AND judge_code NOT IN (SELECT judge_code FROM public.lf_operation_judges WHERE pass_if ? 'pass_condition_met');
UPDATE public.lf_operation_step_contracts SET pass_condition=pass_condition||'{"source_snapshot_v1":{"mode":"PINNED_READ"}}'
 WHERE operation_code='CREACION_PERFIL_LF' AND step_id IN ('repo_matrix_read','contract_read','repo_inventory_full');

-- Worker output per step. Live-contract steps produce the evidence key their contract requires, about this target.
CREATE FUNCTION pg_temp.build(p_step text, p_tree text, p_exec text DEFAULT NULL) RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE c record; v jsonb;
BEGIN
 SELECT * INTO c FROM public.lf_operation_step_contracts WHERE operation_code='CREACION_PERFIL_LF' AND step_id=p_step;
 IF c.pass_condition ? 'must_have_evidence' THEN
  v := jsonb_build_object('target_code','PERFIL-PROCESS-ARCHITECT-LF','target_path','profiles/process_architect','step_purpose',c.purpose,
   'findings', jsonb_build_array(p_step||': process architect scope finding 1', p_step||': process architect scope finding 2'), 'score', 1.50);
  -- As the live worker does (005: intake successor_execution_id, duplicate_check inventory_receipt, decision_matrix
  -- comparison_receipt), the build cites its own execution and a prior one. Only with normalization v3 (Lote 3b).
  IF p_exec IS NOT NULL AND p_step IN ('intake','duplicate_check','decision_matrix')
   AND (SELECT normalization_version FROM private.lf_harness_shadow_scope_v1 WHERE operation_code='CREACION_PERFIL_LF')>=3 THEN
   v := v || jsonb_build_object('successor_execution_id',p_exec,'previous_execution_id','EXEC-R0',
    'self_receipt','supabase://public/lf_operation_execution_steps/'||p_exec||'/'||p_step);
  END IF;
  IF p_step='canonical_design' THEN
   v := v || jsonb_build_object('package_root','profiles/process_architect','candidate_tree',p_tree,
    'candidate_source_ref', jsonb_build_object('repository','cristhianlujan/claude-persona-lf-patch','target_path','profiles/process_architect','candidate_tree',p_tree,'commit_sha',repeat('f',40)),
    'files', jsonb_build_array(jsonb_build_object('path','manifest.json','blob_sha',repeat('1',40))));
  END IF;
  RETURN jsonb_build_object(c.pass_condition->>'must_have_evidence', v);
 END IF;
 RETURN jsonb_build_object('result_for', p_step, 'score', 1.50, 'rules', jsonb_build_array(p_step||':r1', p_step||':r2')) || CASE p_step
  WHEN 'repo_matrix_read' THEN jsonb_build_object('matriz_repos_lf_yaml_read', jsonb_build_object('repo','cristhianlujan/claude-persona-lf-patch',
   'github_matrix_ref','github://cristhianlujan/claude-persona-lf-patch@'||repeat('c',40)||'/gobernanza/repositorios/matriz_repos_lf.yaml','github_blob_sha',repeat('d',40)))
  WHEN 'contract_read' THEN jsonb_build_object('contrato_perfil_lf_yaml_read', jsonb_build_object(
   'github_contract_ref','github://cristhianlujan/claude-persona-lf-patch@'||repeat('c',40)||'/gobernanza/contratos/contrato_perfil_lf.yaml','github_blob_sha',repeat('e',40)))
  WHEN 'repo_inventory_full' THEN jsonb_build_object('repo_inventory_operational_report', jsonb_build_object('current_main_sha',repeat('c',40),'tree_truncated',false))
  WHEN 'destination_validate' THEN jsonb_build_object('repo','cristhianlujan/claude-persona-lf-patch','base_folder','profiles','package_root','profiles/process_architect',
   'artifact_type','PERFIL','destination_source','artifact_destination_registry')
  ELSE '{}'::jsonb END;
END $f$;
-- Native judge of this execution (same-context, as in the live Creator). It reads the step's current contract, binding and
-- pinned judge and evaluates the artifact actually submitted (reused or new) against this execution's target. It returns
-- only its own findings plus the judge envelope the binding requires (step_result, blocking_codes); the recorder derives
-- the result. p_withhold simulates the judge not granting one criterion.
CREATE FUNCTION pg_temp.judge(p_exec text, p_step text, p_artifact jsonb, p_withhold text DEFAULT NULL, p_note text DEFAULT NULL) RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE ex record; c record; b record; j record; k text; v jsonb; facts jsonb; fails jsonb; a jsonb := '[]'; hf jsonb := '[]'; why jsonb := '[]';
BEGIN
 SELECT * INTO ex FROM public.lf_operation_execution WHERE execution_id=p_exec;
 SELECT * INTO c FROM public.lf_operation_step_contracts WHERE operation_code='CREACION_PERFIL_LF' AND step_id=p_step AND status='ACTIVE';
 SELECT * INTO b FROM public.lf_operation_step_judge_bindings WHERE operation_code='CREACION_PERFIL_LF' AND step_id=p_step AND status='ACTIVE_ENFORCEMENT';
 SELECT * INTO j FROM public.lf_creator_pinned_judges_v1(p_exec) x WHERE x.judge_code=b.judge_code AND x.status='ACTIVE_ENFORCEMENT';
 IF c.pass_condition ? 'must_have_evidence' THEN
  k := c.pass_condition->>'must_have_evidence'; v := p_artifact->k;
  facts := jsonb_build_object(
   'step_contract_present', c.step_id IS NOT NULL AND c.mini_judge_code=b.judge_code AND j.judge_code IS NOT NULL,
   'required_evidence_keys_present', NOT EXISTS (SELECT 1 FROM jsonb_array_elements_text(b.required_evidence_keys) r
      WHERE r NOT IN ('step_result','blocking_codes') AND jsonb_typeof(p_artifact->r) IS DISTINCT FROM 'object'),
   'pass_condition_met', jsonb_typeof(v)='object' AND v->>'step_purpose'=c.purpose AND jsonb_array_length(coalesce(v->'findings','[]'))>0,
   'generic_payload_rejected', v->>'target_code'=ex.target_code AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements_text(coalesce(v->'findings','[]')) f
      WHERE f !~ 'process architect' OR f ~* '\m(todo|tbd|lorem|placeholder)\M'));
  fails := jsonb_build_object('invented_source_or_destination', v->>'target_path' IS DISTINCT FROM ex.target_path
      OR (v ? 'candidate_source_ref' AND v#>>'{candidate_source_ref,repository}' IS DISTINCT FROM ex.target_repo));
 ELSE
  facts := jsonb_build_object('build_reviewed', p_artifact->>'result_for'=p_step);
  fails := jsonb_build_object('build_broken', NOT (p_artifact ? 'result_for'));
 END IF;
 SELECT coalesce(jsonb_agg(key ORDER BY key),'[]') INTO a FROM jsonb_each(j.pass_if) p WHERE p.value='true' AND (facts->>key)::boolean AND key IS DISTINCT FROM p_withhold;
 SELECT coalesce(jsonb_agg(key ORDER BY key),'[]') INTO hf FROM jsonb_each(j.fail_if) p WHERE p.value='true' AND coalesce((fails->>key)::boolean,false);
 SELECT coalesce(jsonb_agg(key ORDER BY key),'[]') INTO why FROM jsonb_each(j.pass_if) p WHERE p.value='true' AND key<>'pass_minimum' AND NOT a ? key;
 IF p_note IS NOT NULL THEN a := a || to_jsonb(p_note); END IF;
 RETURN jsonb_build_object('assertions_checked',a,'hard_fails_checked',hf,'blocking_findings','[]'::jsonb,'return_to_worker_reasons',why,
  'step_result', CASE WHEN jsonb_array_length(hf)=0 AND jsonb_array_length(why)=0 THEN b.clean_result_value ELSE b.return_result_value END,
  'blocking_codes','[]'::jsonb);
END $f$;
-- One Creator execution on the pilot target up to p_upto, step by step through the real recorder. With p_reuse the
-- worker first asks for a reuse candidate (as the Edge snapshot does) and, when offered, submits that artifact with its
-- claim instead of producing. The judge always evaluates the artifact being submitted, for this execution.
CREATE FUNCTION pg_temp.rec_run(p_exec text, p_tree text, p_reuse boolean, p_upto text, p_tel jsonb DEFAULT NULL, p_note text DEFAULT NULL) RETURNS integer LANGUAGE plpgsql AS $f$
DECLARE s record; c jsonb; art jsonb; ev jsonb; r jsonb; n integer := 0;
BEGIN
 IF NOT EXISTS (SELECT 1 FROM public.lf_operation_execution WHERE execution_id=p_exec) THEN
  INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,request_sha256)
  VALUES (p_exec,'CREACION_PERFIL_LF','PERFIL','PERFIL-PROCESS-ARCHITECT-LF','cristhianlujan/claude-persona-lf-patch','profiles/process_architect','IN_PROGRESS',
   jsonb_build_object('execution_mode','GPT_NATIVE','creator_continuity_binding',jsonb_build_object('candidate_tree',p_tree)),repeat('9',64));
  -- init_execution is written by the Edge initializer, never by the step recorder.
  INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload) VALUES (p_exec,0,'init_execution','STEP_CLEAN_PASS','{"result_for":"init_execution"}');
 END IF;
 FOR s IN SELECT st.step_id FROM public.lf_operation_steps st WHERE st.execution_order IS NOT NULL
   AND st.execution_order <= (SELECT execution_order FROM public.lf_operation_steps WHERE step_id=p_upto)
   AND NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps e WHERE e.execution_id=p_exec AND e.step_id=st.step_id)
   ORDER BY st.execution_order LOOP
  art := pg_temp.build(s.step_id, p_tree, p_exec); ev := art;
  IF p_reuse THEN
   c := public.lf_harness_reuse_candidate_v1(p_exec, s.step_id);
   IF c->>'status'='CANDIDATE' THEN art := c->'evidence_payload'; ev := art || jsonb_build_object('harness_reuse', c->'claim'); END IF;
  END IF;
  ev := ev || pg_temp.judge(p_exec, s.step_id, art, NULL, p_note) || CASE WHEN p_tel IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('harness_telemetry', p_tel) END;
  r := public.lf_record_creacion_perfil_step_v1(p_exec, s.step_id, 'fixture://'||p_exec||'/'||s.step_id, ev, p_exec);
  IF r->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' OR r->>'status' IS DISTINCT FROM 'STEP_CLEAN_PASS' THEN
   RAISE EXCEPTION 'REAL_RECORDER_REJECTED:%:%:%', p_exec, s.step_id, r; END IF;
  n := n + 1;
 END LOOP;
 RETURN n;
END $f$;

DO $t$
DECLARE n integer; r record; c jsonb; res jsonb; t0 timestamptz; cand_ms numeric; ok boolean; v_norm text[];
 pilot text := 'PERFIL-PROCESS-ARCHITECT-LF'; tree1 text := repeat('a',40); tree2 text := repeat('b',40);
 prefix text[]; reusable integer;
BEGIN
 IF NOT has_function_privilege('service_role','public.lf_harness_reuse_candidate_v1(text,text)','EXECUTE')
  OR has_function_privilege('anon','public.lf_harness_reuse_candidate_v1(text,text)','EXECUTE')
  OR has_function_privilege('authenticated','public.lf_harness_reuse_candidate_v1(text,text)','EXECUTE')
  OR has_function_privilege('service_role','private.lf_harness_reuse_candidate_core_v1(text,text)','EXECUTE') THEN RAISE EXCEPTION 'P_GRANTS'; END IF;
 SELECT array_agg(key_name) INTO v_norm FROM private.lf_harness_normalization_keys_v1 WHERE normalization_version=2;
 SELECT array_agg(step_id ORDER BY execution_order) INTO prefix FROM public.lf_operation_steps WHERE execution_order IS NOT NULL AND execution_order<=150;
 SELECT count(*) INTO reusable FROM private.lf_harness_step_class_v1 c WHERE c.step_id=ANY(prefix) AND c.effect_class='COGNITIVE_RESULT' AND NOT c.never_reuse
  AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(c.facets) f WHERE (f->>'always_rerun')::boolean);

 -- R1: first build, judged with its own assertions. Nothing to reuse yet.
 n := pg_temp.rec_run('EXEC-R1', tree1, true, 'canonical_design',
   '{"worker":{"tokens_in":4000,"tokens_out":1500,"model_calls":1,"ms":9000},"judge":{"tokens_in":2500,"tokens_out":300,"model_calls":1,"ms":2500}}', 'r1_reviewer_note');
 IF EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-R1' AND reuse_decision<>'FULL_BUILD_AND_JUDGE') THEN RAISE EXCEPTION 'R1_REUSED'; END IF;
 -- The real recorder injects per-execution envelopes; they are recorder envelopes, not build content.
 IF NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-R1' AND step_id='contract_read' AND evidence_payload ? 'baseline_source')
  OR NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-R1' AND step_id='canonical_design' AND evidence_payload ? 'snapshot_source')
  THEN RAISE EXCEPTION 'R1_RECORDER_ENVELOPES_ABSENT'; END IF;

 -- Condition 2: the candidate carries the build only; no judge assertion, finding or result from R1 is offered.
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,request_sha256)
 VALUES ('EXEC-R2','CREACION_PERFIL_LF','PERFIL',pilot,'cristhianlujan/claude-persona-lf-patch','profiles/process_architect','IN_PROGRESS',
  jsonb_build_object('execution_mode','GPT_NATIVE','creator_continuity_binding',jsonb_build_object('candidate_tree',tree1)),repeat('9',64));
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload) VALUES ('EXEC-R2',0,'init_execution','STEP_CLEAN_PASS','{"result_for":"init_execution"}');
 PERFORM pg_temp.rec_run('EXEC-R2', tree1, false, 'destination_validate',
   '{"judge":{"tokens_in":2500,"tokens_out":280,"model_calls":1,"ms":2400}}');
 c := public.lf_harness_reuse_candidate_v1('EXEC-R2','intake');
 IF c->>'status'<>'CANDIDATE' OR (c->>'judge_required')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'R2_NO_CANDIDATE:%',c; END IF;
 IF (c->'evidence_payload') ?| v_norm OR (c->'evidence_payload')::text LIKE '%r1_reviewer_note%' OR (c->'evidence_payload')::text LIKE '%EXEC-R1%' THEN
  RAISE EXCEPTION 'R2_CANDIDATE_CARRIES_JUDGE_OR_EXECUTION_DATA:%', c->'evidence_payload'; END IF;
 -- The judge reads the reused artifact itself: with all live criteria granted it would pass the contract.
 res := pg_temp.judge('EXEC-R2','intake',c->'evidence_payload');
 IF NOT (res->'assertions_checked') @> '["pass_condition_met","step_contract_present","generic_payload_rejected","required_evidence_keys_present"]'
  OR res->>'step_result'<>'STEP_CLEAN_PASS' THEN RAISE EXCEPTION 'R2_JUDGE_CANNOT_EVALUATE_REUSED_ARTIFACT:%',res; END IF;
 -- The judge still decides: when it does not grant a live criterion for the reused build, the recorder does not pass it.
 res := public.lf_record_creacion_perfil_step_v1('EXEC-R2','intake','fixture://EXEC-R2/intake',
   (c->'evidence_payload')||jsonb_build_object('harness_reuse',c->'claim')||pg_temp.judge('EXEC-R2','intake',c->'evidence_payload','generic_payload_rejected'),'EXEC-R2');
 IF res->>'outcome' IS DISTINCT FROM 'BLOCKED' OR res->>'code' IS DISTINCT FROM 'PROFILE_CREATION_NATIVE_FINDINGS_NOT_CLEAN'
  OR EXISTS (SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-R2' AND step_id='intake') THEN
  RAISE EXCEPTION 'R2_JUDGE_BYPASSED:%',res; END IF;
 -- Without the judge envelope the binding requires, the reused build is not recorded either.
 res := public.lf_record_creacion_perfil_step_v1('EXEC-R2','intake','fixture://EXEC-R2/intake',
   (c->'evidence_payload')||jsonb_build_object('harness_reuse',c->'claim')||(pg_temp.judge('EXEC-R2','intake',c->'evidence_payload')-'step_result'-'blocking_codes'),'EXEC-R2');
 IF res->>'code' IS DISTINCT FROM 'REQUIRED_EVIDENCE_MISSING' THEN RAISE EXCEPTION 'R2_REQUIRED_EVIDENCE_NOT_ENFORCED:%',res; END IF;
 -- Forged claims never reach the ledger: the guard rejects them inside the real recorder's write.
 FOR r IN SELECT * FROM (VALUES
   ('WRONG_SOURCE', (c->'evidence_payload')||jsonb_build_object('harness_reuse',jsonb_set(c->'claim','{source_attempt_id}','1'))),
   ('WRONG_BUILD', (c->'evidence_payload')||jsonb_build_object('harness_reuse',jsonb_set(c->'claim','{build_sha256}','"00"'))),
   ('EDITED_ARTIFACT', (c->'evidence_payload')||'{"score":2}'||jsonb_build_object('harness_reuse',c->'claim')),
   ('EMPTY_CLAIM', (c->'evidence_payload')||'{"harness_reuse":{}}')) v(label, ev) LOOP
  ok := false;
  BEGIN
   res := public.lf_record_creacion_perfil_step_v1('EXEC-R2','intake','fixture://EXEC-R2/intake', r.ev||pg_temp.judge('EXEC-R2','intake',c->'evidence_payload'),'EXEC-R2');
  EXCEPTION WHEN OTHERS THEN ok := SQLERRM LIKE 'LF_HARNESS_REUSE_CLAIM_INVALID:intake:%'; END;
  IF NOT ok THEN RAISE EXCEPTION 'R2_FORGED_CLAIM_ACCEPTED:%:%', r.label, res; END IF;
 END LOOP;
 IF EXISTS (SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-R2' AND step_id='intake')
  OR EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-R2' AND step_id='intake') THEN RAISE EXCEPTION 'R2_REJECTED_LEFT_TRACE'; END IF;

 -- R2: same identity. Condition 1: every reusable cognitive step goes through the real recorder with the prior build.
 t0 := clock_timestamp();
 PERFORM pg_temp.rec_run('EXEC-R2', tree1, true, 'canonical_design',
   '{"judge":{"tokens_in":2500,"tokens_out":280,"model_calls":1,"ms":2400}}');
 SELECT count(*) INTO n FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-R2' AND reuse_decision='REUSE_ARTIFACT_REJUDGE'
  AND artifact_equal_to_reuse_source AND step_status='STEP_CLEAN_PASS';
 IF n<>reusable THEN RAISE EXCEPTION 'R2_REUSED:% expected % detail=%', n, reusable,
  (SELECT jsonb_object_agg(step_id, reuse_reason) FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-R2' AND effect_class='COGNITIVE_RESULT'); END IF;
 -- Condition 2: each reused row holds this execution's judge evidence under the live judge, derived anew by the recorder.
 IF EXISTS (SELECT 1 FROM public.lf_operation_execution_steps s JOIN private.lf_operation_step_attempts_v1 a ON a.execution_id=s.execution_id AND a.step_id=s.step_id
   JOIN public.lf_operation_step_judge_bindings b ON b.operation_code='CREACION_PERFIL_LF' AND b.step_id=s.step_id
   WHERE s.execution_id='EXEC-R2' AND a.reuse_decision='REUSE_ARTIFACT_REJUDGE'
   AND (s.evidence_payload->'assertions_checked' IS DISTINCT FROM '["generic_payload_rejected","pass_condition_met","required_evidence_keys_present","step_contract_present"]'::jsonb
     OR s.evidence_payload->>'derived_by_judge' IS DISTINCT FROM b.judge_code OR b.judge_code NOT LIKE 'MINI_JUDGE_CREACION_PERFIL_LF_%'
     OR s.evidence_payload->>'step_result' IS DISTINCT FROM 'STEP_CLEAN_PASS' OR s.evidence_payload->'blocking_codes' IS DISTINCT FROM '[]'::jsonb
     OR EXISTS (SELECT 1 FROM jsonb_array_elements_text(b.required_evidence_keys) k WHERE NOT (s.evidence_payload ? k))
     OR s.evidence_payload->>'recorded_by_rpc' IS DISTINCT FROM 'lf_record_creacion_perfil_step_v1' OR jsonb_array_length(s.evidence_payload->'attempt_history')<>0
     OR s.evidence_payload::text LIKE '%r1_reviewer_note%' OR s.evidence_payload->>'evidence_ref' IS NOT NULL OR s.evidence_ref NOT LIKE 'fixture://EXEC-R2/%'))
  THEN RAISE EXCEPTION 'R2_JUDGE_EVIDENCE_NOT_FRESH'; END IF;
 -- Condition 3: duplicate_check is rebuilt (its deterministic lookup runs again); its unchanged result keeps dependents reusable.
 SELECT * INTO r FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-R2' AND step_id='duplicate_check';
 IF r.reuse_decision<>'FULL_BUILD_AND_JUDGE' OR r.reuse_reason<>'FACET_RERUN_REQUIRED' THEN RAISE EXCEPTION 'R2_DUPLICATE_CHECK_NOT_RERUN:%', r.reuse_reason; END IF;
 IF (SELECT reuse_decision FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-R2' AND step_id='classification')<>'REUSE_ARTIFACT_REJUDGE' THEN RAISE EXCEPTION 'R2_CLASSIFICATION'; END IF;
 -- Lote 3b (v3): builds citing their own execution are reused and re-bound to the receiving execution; other
 -- executions they cite stay as they were. Under v2 these self-references would block reuse after intake.
 IF (SELECT normalization_version FROM private.lf_harness_shadow_scope_v1 WHERE operation_code='CREACION_PERFIL_LF')>=3 THEN
  IF EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-R2' AND step_id IN ('intake','decision_matrix')
    AND reuse_decision<>'REUSE_ARTIFACT_REJUDGE') THEN RAISE EXCEPTION 'SELFREF_NOT_REUSED'; END IF;
  IF EXISTS (SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-R2' AND step_id IN ('intake','duplicate_check','decision_matrix')
    AND (evidence_payload::text LIKE '%EXEC-R1%' OR evidence_payload::text NOT LIKE '%"successor_execution_id": "EXEC-R2"%'
     OR evidence_payload::text NOT LIKE '%/lf_operation_execution_steps/EXEC-R2/'||step_id||'"%' OR evidence_payload::text NOT LIKE '%"previous_execution_id": "EXEC-R0"%'))
   OR (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-R2' AND step_id IN ('intake','duplicate_check','decision_matrix'))<>3
   THEN RAISE EXCEPTION 'SELFREF_NOT_REBOUND'; END IF;
  IF EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 WHERE execution_id IN ('EXEC-R1','EXEC-R2') AND normalization_version<>3) THEN RAISE EXCEPTION 'SELFREF_LEDGER_VERSION'; END IF;
  RAISE NOTICE 'LF_HARNESS_SELF_REFERENCE_V3_PASS';
 END IF;
 c := public.lf_harness_reuse_candidate_v1('EXEC-R1','duplicate_check');
 IF c->>'reason'<>'FACET_RERUN_REQUIRED' THEN RAISE EXCEPTION 'R_DUPLICATE_CANDIDATE:%',c; END IF;
 -- Effects, authorizations and deterministic reads always run again; identities match the first build step by step.
 IF EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-R2' AND effect_class<>'COGNITIVE_RESULT' AND reuse_decision<>'FULL_BUILD_AND_JUDGE') THEN RAISE EXCEPTION 'R2_EFFECT_REUSED'; END IF;
 IF EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 a JOIN private.lf_operation_step_attempts_v1 b USING (step_id)
   WHERE a.execution_id='EXEC-R1' AND b.execution_id='EXEC-R2' AND (a.build_sha256<>b.build_sha256 OR a.artifact_sha256<>b.artifact_sha256)) THEN RAISE EXCEPTION 'R2_IDENTITY_DRIFT'; END IF;
 -- Condition 4: worker and judge consumption are separate; zero build tokens never means zero evaluation tokens.
 SELECT * INTO r FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-R2' AND step_id='classification';
 IF r.tokens_out<>0 OR r.model_calls<>0 OR r.judge_tokens_out<>280 OR r.judge_model_calls<>1 OR r.judge_ms<>2400 THEN RAISE EXCEPTION 'R2_CONSUMPTION_NOT_SPLIT:% % % % %', r.tokens_out, r.model_calls, r.judge_tokens_out, r.judge_model_calls, r.judge_ms; END IF;
 SELECT * INTO r FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-R1' AND step_id='classification';
 IF r.tokens_out<>1500 OR r.model_calls<>1 OR r.worker_ms<>9000 OR r.judge_tokens_out<>300 OR r.telemetry_source<>'MEASURED' THEN RAISE EXCEPTION 'R1_CONSUMPTION'; END IF;
 IF (SELECT judge_tokens_out FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-R2' AND step_id='duplicate_check')<>280
  OR (SELECT tokens_out FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-R2' AND step_id='duplicate_check')=0 THEN RAISE EXCEPTION 'R2_REBUILT_CONSUMPTION'; END IF;

 -- Candidate tree changes: only steps reached by it are rebuilt.
 PERFORM pg_temp.rec_run('EXEC-R3', tree2, true, 'canonical_design');
 IF (SELECT reuse_decision FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-R3' AND step_id='classification')<>'REUSE_ARTIFACT_REJUDGE'
  OR (SELECT reuse_decision FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-R3' AND step_id='canonical_design')<>'FULL_BUILD_AND_JUDGE' THEN RAISE EXCEPTION 'R3_GRANULAR'; END IF;

 -- Condition 5: rows are re-read; a source or upstream row that changed after its capture (capture failed or was
 -- bypassed, ledger still says CLEAN) withdraws the candidate.
 PERFORM pg_temp.rec_run('EXEC-R4', tree1, true, 'duplicate_check');
 c := public.lf_harness_reuse_candidate_v1('EXEC-R4','classification');
 IF c->>'status'<>'CANDIDATE' THEN RAISE EXCEPTION 'R4_PRECONDITION:%',c; END IF;
 ALTER TABLE public.lf_operation_execution_steps DISABLE TRIGGER trg_lf_step_attempt_shadow_capture_v1;
 UPDATE public.lf_operation_execution_steps SET status='RETURN_TO_WORKER_FOR_SELF_REPAIR' WHERE execution_id=c->>'source_execution_id' AND step_id='classification';
 ALTER TABLE public.lf_operation_execution_steps ENABLE TRIGGER trg_lf_step_attempt_shadow_capture_v1;
 c := public.lf_harness_reuse_candidate_v1('EXEC-R4','classification');
 IF c->>'reason' IS DISTINCT FROM 'SOURCE_ARTIFACT_NOT_VERIFIABLE' THEN RAISE EXCEPTION 'R4_STALE_SOURCE_OFFERED:%',c; END IF;
 ALTER TABLE public.lf_operation_execution_steps DISABLE TRIGGER trg_lf_step_attempt_shadow_capture_v1;
 UPDATE public.lf_operation_execution_steps SET status='STEP_CLEAN_PASS' WHERE execution_id='EXEC-R3' AND step_id='classification';
 UPDATE public.lf_operation_execution_steps SET status='RETURN_TO_WORKER_FOR_SELF_REPAIR' WHERE execution_id='EXEC-R4' AND step_id='intake';
 ALTER TABLE public.lf_operation_execution_steps ENABLE TRIGGER trg_lf_step_attempt_shadow_capture_v1;
 c := public.lf_harness_reuse_candidate_v1('EXEC-R4','classification');
 IF c->>'reason' IS DISTINCT FROM 'UPSTREAM_ROW_NOT_VERIFIABLE' OR c->>'step'<>'intake' THEN RAISE EXCEPTION 'R4_STALE_UPSTREAM_ACCEPTED:%',c; END IF;
 -- A failed ledger capture leaves a CLEAN source usable: it is revalidated from the row, not from the missing ledger entry.
 ALTER TABLE public.lf_operation_execution_steps DISABLE TRIGGER trg_lf_step_attempt_shadow_capture_v1;
 UPDATE public.lf_operation_execution_steps SET status='STEP_CLEAN_PASS' WHERE execution_id='EXEC-R4' AND step_id='intake';
 UPDATE public.lf_operation_execution_steps SET notes='later write whose capture failed' WHERE execution_id='EXEC-R3' AND step_id='classification';
 ALTER TABLE public.lf_operation_execution_steps ENABLE TRIGGER trg_lf_step_attempt_shadow_capture_v1;
 c := public.lf_harness_reuse_candidate_v1('EXEC-R4','classification');
 IF c->>'status'<>'CANDIDATE' OR c->>'source_execution_id'<>'EXEC-R3' THEN RAISE EXCEPTION 'R4_CLEAN_SOURCE_LOST:%',c; END IF;

 -- Scope: out-of-pilot executions get no candidate and any claim is rejected; unverifiable revisions get none.
 c := public.lf_harness_reuse_candidate_v1('EXEC-B','intake');
 IF c->>'reason'<>'NOT_IN_PILOT_SCOPE' THEN RAISE EXCEPTION 'P_OUT_OF_SCOPE:%',c; END IF;
 ok := false;
 BEGIN
  UPDATE public.lf_operation_execution_steps SET evidence_payload=evidence_payload||jsonb_build_object('harness_reuse',jsonb_build_object('source_attempt_id',1,'build_sha256','x','artifact_sha256','y')) WHERE execution_id='EXEC-B' AND step_id='intake';
 EXCEPTION WHEN OTHERS THEN ok := SQLERRM LIKE 'LF_HARNESS_REUSE_CLAIM_INVALID:intake:NOT_IN_PILOT_SCOPE'; END;
 IF NOT ok THEN RAISE EXCEPTION 'P_OUT_OF_SCOPE_CLAIM_ACCEPTED'; END IF;
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest,request_sha256)
 VALUES ('EXEC-P-REV','CREACION_PERFIL_LF','PERFIL',pilot,'IN_PROGRESS','{"operation_revision_sha256":"bbbb","execution_mode":"GPT_NATIVE"}',repeat('9',64));
 c := public.lf_harness_reuse_candidate_v1('EXEC-P-REV','intake');
 IF c->>'reason'<>'REVISION_IDENTITY_UNVERIFIABLE' THEN RAISE EXCEPTION 'P_UNVERIFIABLE:%',c; END IF;
 -- Back to SHADOW stops candidates; the pilot holds exactly one target.
 UPDATE private.lf_harness_shadow_scope_v1 SET mode='SHADOW', reuse_targets='{}' WHERE operation_code='CREACION_PERFIL_LF';
 c := public.lf_harness_reuse_candidate_v1('EXEC-R4','classification');
 IF c->>'reason'<>'NOT_IN_PILOT_SCOPE' THEN RAISE EXCEPTION 'P_SHADOW_SWITCH:%',c; END IF;
 UPDATE private.lf_harness_shadow_scope_v1 SET mode='REUSE_PILOT', reuse_targets=ARRAY[pilot] WHERE operation_code='CREACION_PERFIL_LF';
 BEGIN UPDATE private.lf_harness_shadow_scope_v1 SET reuse_targets=ARRAY[pilot,'PERFIL-T']; RAISE EXCEPTION 'P_TWO_TARGETS_ALLOWED';
 EXCEPTION WHEN check_violation THEN NULL; END;

 -- Full cost, new build (R1) vs reuse (R2), same steps, from the ledger plus the candidate query itself.
 t0 := clock_timestamp();
 FOR r IN SELECT unnest(prefix) AS step_id LOOP PERFORM public.lf_harness_reuse_candidate_v1('EXEC-R4', r.step_id); END LOOP;
 cand_ms := extract(epoch FROM clock_timestamp()-t0)*1000/cardinality(prefix);
 RAISE NOTICE 'REUSE_COST % | candidate_query avg=%ms/step', (SELECT jsonb_object_agg(execution_id, x) FROM (
   SELECT execution_id, jsonb_build_object('steps',count(*),'reused',count(*) FILTER (WHERE reuse_decision='REUSE_ARTIFACT_REJUDGE'),
    'judge_evaluations',count(*),'worker_model_calls',sum(model_calls),'worker_tokens_out',sum(tokens_out),
    'judge_model_calls',sum(judge_model_calls),'judge_tokens_out',sum(judge_tokens_out),'artifact_bytes',sum(artifact_bytes),
    'capture_ms',round(sum(harness_overhead_ms),2)) x
   FROM private.lf_operation_step_attempts_v1 WHERE execution_id IN ('EXEC-R1','EXEC-R2') AND step_id<>'init_execution' GROUP BY execution_id) q), round(cand_ms,2);
 RAISE NOTICE 'LF_HARNESS_REUSE_PILOT_PG17_PASS';
END $t$;
-- In the integrated candidate, context reads (19) run before the recovery plan executes EXEC-R4 to the end (18).
\if :{?context_migration}
-- 19. Capability 7: adaptive context. Index first, on-demand reads of earlier clean builds of the same execution, logged.
DO $t$
DECLARE p jsonb; x jsonb; n integer; ok boolean;
BEGIN
 IF NOT has_function_privilege('service_role','public.lf_harness_context_read_v1(text,text,text[],text[])','EXECUTE')
  OR has_function_privilege('anon','public.lf_harness_context_index_v1(text,text)','EXECUTE')
  OR has_function_privilege('authenticated','public.lf_harness_context_read_v1(text,text,text[],text[])','EXECUTE')
  OR has_table_privilege('service_role','private.lf_harness_context_reads_v1','SELECT') THEN RAISE EXCEPTION 'CTX_GRANTS'; END IF;
 p := public.lf_harness_context_index_v1('EXEC-R4','classification');
 IF p->>'status'<>'OK' THEN RAISE EXCEPTION 'CTX_INDEX:%',p; END IF;
 -- Every earlier clean step is listed once, without envelope keys, with the ledger's identity hash.
 IF (SELECT count(*) FROM jsonb_array_elements(p->'entries'))<>(SELECT count(*) FROM public.lf_operation_execution_steps s JOIN public.lf_operation_steps st USING (step_id)
   WHERE s.execution_id='EXEC-R4' AND s.status='STEP_CLEAN_PASS' AND st.execution_order<(SELECT execution_order FROM public.lf_operation_steps WHERE step_id='classification'))
  THEN RAISE EXCEPTION 'CTX_INDEX_ENTRIES:%', p->'entries'; END IF;
 IF EXISTS (SELECT 1 FROM jsonb_array_elements(p->'entries') e, jsonb_array_elements(e->'keys') k
   WHERE k->>'key' IN (SELECT key_name FROM private.lf_harness_normalization_keys_v1 WHERE reason IN ('JUDGE_ENVELOPE','RECORDER_ENVELOPE'))) THEN RAISE EXCEPTION 'CTX_INDEX_ENVELOPE'; END IF;
 SELECT e INTO x FROM jsonb_array_elements(p->'entries') e WHERE e->>'step_id'='duplicate_check';
 IF x->>'artifact_sha256' IS DISTINCT FROM (SELECT artifact_sha256 FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-R4' AND step_id='duplicate_check' ORDER BY attempt_id DESC LIMIT 1)
  THEN RAISE EXCEPTION 'CTX_INDEX_HASH:%',x; END IF;
 IF p->'suggested_reads' IS DISTINCT FROM coalesce((SELECT jsonb_agg(DISTINCT depends_on_step_id) FROM private.lf_harness_step_edges_v1 e JOIN private.lf_harness_shadow_scope_v1 s
   ON s.operation_code=e.operation_code AND s.dependency_version=e.dependency_version WHERE e.step_id='classification' AND e.input_kind='STEP'),'[]') THEN RAISE EXCEPTION 'CTX_SUGGESTED:%',p->'suggested_reads'; END IF;
 IF jsonb_array_length(p->'reads_logged')<>0 THEN RAISE EXCEPTION 'CTX_READS_BEFORE'; END IF;
 -- Whole read and key-selected read; both logged with the hash of what was read.
 p := public.lf_harness_context_read_v1('EXEC-R4','classification',ARRAY['intake','duplicate_check']);
 IF p->>'status'<>'OK' OR jsonb_array_length(p->'reads')<>2 OR NOT (p#>'{reads,0,content}') ? 'intake_minimo' OR (p#>'{reads,0,content}') ? 'assertions_checked'
  THEN RAISE EXCEPTION 'CTX_READ:%',p; END IF;
 p := public.lf_harness_context_read_v1('EXEC-R4','classification',ARRAY['intake'],ARRAY['intake_minimo']);
 IF (SELECT array_agg(k) FROM jsonb_object_keys(p#>'{reads,0,content}') k)<>ARRAY['intake_minimo'] THEN RAISE EXCEPTION 'CTX_READ_KEYS:%',p; END IF;
 SELECT count(*) INTO n FROM private.lf_harness_context_reads_v1 WHERE execution_id='EXEC-R4' AND for_step_id='classification';
 IF n<>3 OR EXISTS (SELECT 1 FROM private.lf_harness_context_reads_v1 r WHERE r.execution_id='EXEC-R4' AND r.source_step_id='intake' AND r.keys IS NOT NULL AND r.keys<>ARRAY['intake_minimo'])
  THEN RAISE EXCEPTION 'CTX_LOG:%',n; END IF;
 IF public.lf_harness_context_index_v1('EXEC-R4','classification')->'reads_logged'<>'["duplicate_check","intake"]' THEN RAISE EXCEPTION 'CTX_READS_LOGGED'; END IF;
 -- Later, unbuilt or foreign builds are not readable; finished steps and closed executions get no context.
 IF public.lf_harness_context_read_v1('EXEC-R4','classification',ARRAY['canonical_design'])->>'code'<>'SOURCE_NOT_READABLE'
  OR public.lf_harness_context_read_v1('EXEC-R4','classification',ARRAY['no_such_step'])->>'code'<>'SOURCE_NOT_READABLE'
  OR public.lf_harness_context_read_v1('EXEC-R4','intake',ARRAY['router'])->>'code'<>'STEP_ALREADY_CLEAN'
  OR public.lf_harness_context_read_v1('EXEC-R4','classification',ARRAY[]::text[])->>'code'<>'SOURCE_STEPS_REQUIRED'
  OR public.lf_harness_context_index_v1('EXEC-NOPE','intake')->>'code'<>'EXECUTION_NOT_FOUND' THEN RAISE EXCEPTION 'CTX_BOUNDS'; END IF;
 UPDATE public.lf_operation_execution SET status='SUPERSEDED' WHERE execution_id='EXEC-R1';
 IF public.lf_harness_context_index_v1('EXEC-R1','completeness')->>'code'<>'EXECUTION_NOT_IN_PROGRESS' THEN RAISE EXCEPTION 'CTX_CLOSED'; END IF;
 IF (SELECT count(*) FROM private.lf_harness_context_reads_v1)<>3 THEN RAISE EXCEPTION 'CTX_BLOCKED_LOGGED'; END IF;
 ok := false; BEGIN DELETE FROM private.lf_harness_context_reads_v1; EXCEPTION WHEN OTHERS THEN ok := SQLERRM LIKE 'LF_HARNESS_CONTEXT_READS_APPEND_ONLY%'; END;
 IF NOT ok THEN RAISE EXCEPTION 'CTX_APPEND_ONLY'; END IF;
 RAISE NOTICE 'LF_HARNESS_ADAPTIVE_CONTEXT_PG17_PASS';
END $t$;
\endif
\if :{?recovery_migration}
-- 18. Capability 5: recovery plan. Read-only; only dirty nodes are rebuilt; every offered build is re-judged.
DO $t$
DECLARE p jsonb; x jsonb; res jsonb; n_steps bigint; n_att bigint; tree3 text := repeat('c',40);
BEGIN
 IF NOT has_function_privilege('service_role','public.lf_harness_recovery_plan_v1(text)','EXECUTE')
  OR has_function_privilege('anon','public.lf_harness_recovery_plan_v1(text)','EXECUTE')
  OR has_function_privilege('authenticated','public.lf_harness_recovery_plan_v1(text)','EXECUTE') THEN RAISE EXCEPTION 'RP_GRANTS'; END IF;
 -- R4 stopped after duplicate_check: the next step has a verified prior build; later ones are expected to be offered.
 p := public.lf_harness_recovery_plan_v1('EXEC-R4');
 IF p->>'status'<>'PLANNED' OR p->>'recovery_action'<>'CONTINUE_SAME_EXECUTION' OR p->>'cursor'<>'classification' THEN RAISE EXCEPTION 'RP_R4:%', p - 'steps'; END IF;
 SELECT y INTO x FROM jsonb_array_elements(p->'steps') y WHERE y->>'step_id'='classification';
 IF x->>'decision'<>'REUSE_READY' OR x->>'source_execution_id'<>'EXEC-R3' OR (x->>'judge_required')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'RP_R4_CLASSIFICATION:%',x; END IF;
 -- The plan is executable with the existing pieces: its claim is the candidate's, and the real recorder with this
 -- execution's own judge accepts it (guard re-verifies at write time).
 IF x->'reuse_claim' IS DISTINCT FROM public.lf_harness_reuse_candidate_v1('EXEC-R4','classification')->'claim' THEN RAISE EXCEPTION 'RP_CLAIM:%',x; END IF;
 IF EXISTS (SELECT 1 FROM jsonb_array_elements(p->'steps') y JOIN public.lf_operation_steps s ON s.step_id=y->>'step_id'
   WHERE s.execution_order<=(SELECT execution_order FROM public.lf_operation_steps WHERE step_id='canonical_design')
   AND y->>'decision' NOT IN ('DONE','REUSE_READY','REUSE_EXPECTED','RERUN_ALWAYS')) OR jsonb_array_length(p->'rebuild_steps')<>
   (SELECT count(*) FROM jsonb_array_elements(p->'steps') y WHERE y->>'decision'='BUILD') THEN RAISE EXCEPTION 'RP_R4_DIRTY:%', p->'steps'; END IF;
 IF (SELECT y->>'decision' FROM jsonb_array_elements(p->'steps') y WHERE y->>'step_id'='duplicate_check')<>'DONE' THEN RAISE EXCEPTION 'RP_R4_DONE'; END IF;
 -- A new candidate tree dirties only the steps that read it (and what depends on them).
 PERFORM pg_temp.rec_run('EXEC-RP', tree3, true, 'duplicate_check');
 SELECT count(*) INTO n_steps FROM public.lf_operation_execution_steps; SELECT count(*) INTO n_att FROM private.lf_operation_step_attempts_v1;
 p := public.lf_harness_recovery_plan_v1('EXEC-RP');
 SELECT y INTO x FROM jsonb_array_elements(p->'steps') y WHERE y->>'step_id'='canonical_design';
 IF x->>'decision'<>'BUILD' OR NOT (x->'reasons') ? 'DIRTY_INPUT:candidate_tree' THEN RAISE EXCEPTION 'RP_TREE_NOT_DIRTY:%',x; END IF;
 IF (SELECT y->>'decision' FROM jsonb_array_elements(p->'steps') y WHERE y->>'step_id'='classification')<>'REUSE_READY' THEN RAISE EXCEPTION 'RP_TREE_OVERDIRTY:%', p->'steps'; END IF;
 IF EXISTS (SELECT 1 FROM jsonb_array_elements(p->'steps') y JOIN private.lf_operation_step_attempts_v1 a ON a.step_id=y->>'step_id' AND a.execution_id='EXEC-R2'
   WHERE (a.build_inputs->'upstream') ? 'step:canonical_design' AND y->>'decision' IN ('REUSE_READY','REUSE_EXPECTED')) THEN RAISE EXCEPTION 'RP_PROPAGATION:%', p->'steps'; END IF;
 -- A changed step contract dirties that step and its dependents.
 UPDATE public.lf_operation_step_contracts SET purpose=purpose||' (rev)' WHERE operation_code='CREACION_PERFIL_LF' AND step_id='classification';
 p := public.lf_harness_recovery_plan_v1('EXEC-R4');
 SELECT y INTO x FROM jsonb_array_elements(p->'steps') y WHERE y->>'step_id'='classification';
 IF x->>'decision'<>'BUILD' OR NOT (x->'reasons') ? 'DIRTY_CONTRACT' THEN RAISE EXCEPTION 'RP_CONTRACT_NOT_DIRTY:%',x; END IF;
 IF EXISTS (SELECT 1 FROM jsonb_array_elements(p->'steps') y JOIN private.lf_operation_step_attempts_v1 a ON a.step_id=y->>'step_id' AND a.execution_id='EXEC-R2'
   WHERE (a.build_inputs->'upstream') ? 'step:classification' AND NOT (y->'reasons') ? 'DIRTY_UPSTREAM:classification') THEN RAISE EXCEPTION 'RP_CONTRACT_PROPAGATION:%', p->'steps'; END IF;
 UPDATE public.lf_operation_step_contracts SET purpose=left(purpose,length(purpose)-6) WHERE operation_code='CREACION_PERFIL_LF' AND step_id='classification';
 IF (SELECT y->>'decision' FROM jsonb_array_elements(public.lf_harness_recovery_plan_v1('EXEC-R4')->'steps') y WHERE y->>'step_id'='classification')<>'REUSE_READY' THEN RAISE EXCEPTION 'RP_CONTRACT_RESTORE'; END IF;
 -- Unverifiable revision identity: rebuild; a pinned revision that no longer resolves goes to the existing successor route.
 p := public.lf_harness_recovery_plan_v1('EXEC-P-REV');
 IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(p->'steps') y WHERE y->'reasons' ? 'REVISION_IDENTITY_UNVERIFIABLE') THEN RAISE EXCEPTION 'RP_UNVERIFIABLE:%', p; END IF;
 UPDATE public.lf_operation_execution SET manifest=manifest||'{"operation_revision_sha256":"cccc"}', status='IN_PROGRESS' WHERE execution_id='EXEC-UNPINNED';
 p := public.lf_harness_recovery_plan_v1('EXEC-UNPINNED');
 IF p->>'revision_state'<>'STALE' OR p->>'recovery_action'<>'OPEN_SUCCESSOR_EXECUTION' OR p->>'recovery_route'<>'LF_SKILL_OPEN_SUCCESSOR_EXECUTION' THEN RAISE EXCEPTION 'RP_STALE:%', p - 'steps'; END IF;
 IF public.lf_harness_recovery_plan_v1('EXEC-NOPE')->>'status'<>'NOT_FOUND' THEN RAISE EXCEPTION 'RP_NOT_FOUND'; END IF;
 p := public.lf_harness_recovery_plan_v1('EXEC-B');
 IF p->>'in_reuse_scope'<>'false' OR EXISTS (SELECT 1 FROM jsonb_array_elements(p->'steps') y WHERE y->>'decision' NOT IN ('DONE','BUILD')) THEN RAISE EXCEPTION 'RP_OUT_OF_SCOPE:%', p - 'steps'; END IF;
 -- Read-only: the plans wrote nothing.
 IF (SELECT count(*) FROM public.lf_operation_execution_steps)<>n_steps OR (SELECT count(*) FROM private.lf_operation_step_attempts_v1)<>n_att THEN RAISE EXCEPTION 'RP_NOT_READ_ONLY'; END IF;
 -- Executing the plan with existing capabilities only: follow the cursor until no reusable step is ready. Each
 -- REUSE_READY step is submitted with the plan's claim plus this execution's own judge, through the real recorder.
 FOR i IN 1..10 LOOP
  p := public.lf_harness_recovery_plan_v1('EXEC-R4');
  SELECT y INTO x FROM jsonb_array_elements(p->'steps') y WHERE y->>'step_id'=p->>'cursor';
  EXIT WHEN x->>'decision' IS DISTINCT FROM 'REUSE_READY';
  res := public.lf_harness_reuse_candidate_v1('EXEC-R4', x->>'step_id');
  res := public.lf_record_creacion_perfil_step_v1('EXEC-R4', x->>'step_id', 'fixture://EXEC-R4/'||(x->>'step_id'),
    (res->'evidence_payload')||jsonb_build_object('harness_reuse',x->'reuse_claim')||pg_temp.judge('EXEC-R4',x->>'step_id',res->'evidence_payload'),'EXEC-R4');
  IF res->>'status' IS DISTINCT FROM 'STEP_CLEAN_PASS' THEN RAISE EXCEPTION 'RP_EXECUTE:%:%', x->>'step_id', res; END IF;
 END LOOP;
 IF (SELECT count(*) FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-R4' AND reuse_decision='REUSE_ARTIFACT_REJUDGE')<2
  OR (SELECT y->>'decision' FROM jsonb_array_elements(public.lf_harness_recovery_plan_v1('EXEC-R4')->'steps') y WHERE y->>'step_id'='classification')<>'DONE'
  THEN RAISE EXCEPTION 'RP_EXECUTE_NOT_ADVANCED:%', public.lf_harness_recovery_plan_v1('EXEC-R4')->'summary'; END IF;
 RAISE NOTICE 'RECOVERY_EXECUTED %', public.lf_harness_recovery_plan_v1('EXEC-R4')->'summary';
 RAISE NOTICE 'LF_HARNESS_RECOVERY_PLAN_PG17_PASS';
END $t$;
\endif
\endif

\if :{?durable_migration}
-- 17a. Capability 4 (durable execution) applies on the live recorder: rollback without its own Train authority, then apply.
\set ON_ERROR_STOP off
\i :durable_migration
\set ON_ERROR_STOP on
ROLLBACK;
DO $$ BEGIN
 IF to_regclass('private.lf_harness_step_refusals_v1') IS NOT NULL OR EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_lf_harness_lease_guard_v1')
 THEN RAISE EXCEPTION 'DURABLE_ROLLBACK_LEFT_OBJECTS'; END IF;
 RAISE NOTICE 'DURABLE_ROLLBACK_WITHOUT_AUTHORITY_OK';
END $$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
VALUES (concat('EXEC-DB-TRAIN-PR4-',left(:'durable_migration_code',14),'-R4'),'ACTUALIZACION_DB_LF','MIGRATION',:'durable_migration_code',
 'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'durable_migration_code'||'.sql','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":"4","train_run_id":"4"}');
\i :durable_migration
-- 17. Capability 4: durable execution with the real recorder, the live contracts and the native judge of section 16.
DO $t$
DECLARE l jsonb; l2 jsonb; r jsonb; st jsonb; ev jsonb; step text; ok boolean; fence bigint; n integer;
 tree1 text := repeat('a',40); own text := 'edge:test:run-1';
BEGIN
 IF has_function_privilege('anon','public.lf_creator_record_step_leased_v1(text,text,text,jsonb,text,text,bigint)','EXECUTE')
  OR has_function_privilege('authenticated','public.lf_harness_execution_state_v1(text)','EXECUTE')
  OR NOT has_function_privilege('service_role','public.lf_creator_record_step_leased_v1(text,text,text,jsonb,text,text,bigint)','EXECUTE')
  THEN RAISE EXCEPTION 'D_GRANTS'; END IF;
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,request_sha256)
 VALUES ('EXEC-D1','CREACION_PERFIL_LF','PERFIL','PERFIL-PROCESS-ARCHITECT-LF','cristhianlujan/claude-persona-lf-patch','profiles/process_architect','IN_PROGRESS',
  jsonb_build_object('execution_mode','GPT_NATIVE','creator_continuity_binding',jsonb_build_object('candidate_tree',tree1)),repeat('9',64));
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload) VALUES ('EXEC-D1',0,'init_execution','STEP_CLEAN_PASS','{"result_for":"init_execution"}');
 st := public.lf_harness_execution_state_v1('EXEC-D1');
 IF st->>'state'<>'READY' OR (st->>'resumable')::boolean IS NOT TRUE OR st->>'cursor_step'<>'router' THEN RAISE EXCEPTION 'D_INITIAL_STATE:%',st; END IF;

 -- Lease and single writer.
 l := public.fn_lf_operation_acquire_lease_v1('EXEC-D1', own, 600, 'EXEC-D1'); fence := (l->>'lease_fence')::bigint;
 IF l->>'result'<>'LEASE_ACQUIRED' THEN RAISE EXCEPTION 'D_LEASE:%',l; END IF;
 step := 'router'; ev := pg_temp.build(step, tree1, 'EXEC-D1'); ev := ev || pg_temp.judge('EXEC-D1', step, ev);
 r := public.lf_creator_record_step_leased_v1('EXEC-D1', step, 'fixture://EXEC-D1/router', ev, 'EXEC-D1', own, fence);
 IF r->>'outcome'<>'STEP_RECORDED' OR r->>'status'<>'STEP_CLEAN_PASS' OR r#>>'{execution_state,cursor_step}'='router'
  OR (r#>>'{execution_state,lease,held}')::boolean IS NOT TRUE OR (r#>>'{execution_state,resumable}')::boolean THEN RAISE EXCEPTION 'D_LEASED_RECORD:%',r; END IF;
 IF NOT EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-D1' AND step_id='router') THEN RAISE EXCEPTION 'D_LEDGER'; END IF;
 -- Export only the exact readback fields of the existing leased recorder
 -- while the fixture holds its fence. No new row, writer, or evaluator.
 RAISE NOTICE 'LF_SPECIALIZED_RECORDER_READBACK=%', (
   SELECT jsonb_build_object('fixture_only',true,'effect_authority',false,
     'execution_id',x.execution_id,'operation_code','CREACION_PERFIL_LF','step_id',x.step_id,
     'evidence_ref',x.evidence_ref,'result',r,
     'attempt_telemetry',(SELECT coalesce(jsonb_agg(jsonb_build_object(
       'attempt_id',a.attempt_id,'execution_id',a.execution_id,'telemetry_source',a.telemetry_source,
       'worker_ms',a.worker_ms,'tokens_in',a.tokens_in,'tokens_out',a.tokens_out,'model_calls',a.model_calls,
       'judge_ms',a.judge_ms,'judge_tokens_in',a.judge_tokens_in,'judge_tokens_out',a.judge_tokens_out,
       'judge_model_calls',a.judge_model_calls,'harness_overhead_ms',a.harness_overhead_ms,
       'artifact_bytes',a.artifact_bytes,'artifact_equal_to_reuse_source',a.artifact_equal_to_reuse_source)
       ORDER BY a.attempt_id),'[]'::jsonb) FROM private.lf_operation_step_attempts_v1 a
       WHERE a.execution_id=x.execution_id),
     'rows',jsonb_build_array(jsonb_build_object('execution_id',x.execution_id,'step_id',x.step_id,
       'status',x.status,'evidence_ref',x.evidence_ref,'judge_code',x.evidence_payload->>'mini_judge_code',
       'judge_result',x.evidence_payload->>'mini_judge_result','derived_by_judge',x.evidence_payload->>'derived_by_judge',
       'derived_result',x.evidence_payload->>'derived_result','recorder',x.evidence_payload->>'recorded_by_rpc')))
   FROM public.lf_operation_execution_steps x WHERE x.execution_id='EXEC-D1' AND x.step_id=step);
 step := r#>>'{execution_state,cursor_step}';
 ev := pg_temp.build(step, tree1, 'EXEC-D1'); ev := ev || pg_temp.judge('EXEC-D1', step, ev);
 ok := false;
 BEGIN PERFORM public.lf_record_creacion_perfil_step_v1('EXEC-D1', step, 'fixture://x', ev, 'EXEC-D1');
 EXCEPTION WHEN OTHERS THEN ok := SQLERRM LIKE 'LF_HARNESS_LEASE_HELD:EXEC-D1:%'; END;
 IF NOT ok THEN RAISE EXCEPTION 'D_UNLEASED_WRITER_ACCEPTED'; END IF;
 r := public.lf_creator_record_step_leased_v1('EXEC-D1', step, 'fixture://x', ev, 'EXEC-D1', own, fence + 1);
 IF r->>'code'<>'LF_HARNESS_STALE_OR_MISSING_LEASE' OR (r->>'write_executed')::boolean THEN RAISE EXCEPTION 'D_STALE_FENCE:%',r; END IF;
 l2 := public.fn_lf_operation_acquire_lease_v1('EXEC-D1', 'edge:test:run-2', 600, 'EXEC-D1');
 IF l2->>'code'<>'LEASE_HELD' THEN RAISE EXCEPTION 'D_SECOND_OWNER:%',l2; END IF;

 -- Typed validation against the effective contract: a malformed envelope is stopped before the recorder.
 ev := pg_temp.build(step, tree1, 'EXEC-D1'); ev := ev || pg_temp.judge('EXEC-D1', step, ev) || '{"blocking_codes":"none"}';
 r := public.lf_creator_record_step_leased_v1('EXEC-D1', step, 'fixture://x', ev, 'EXEC-D1', own, fence);
 IF r->>'code'<>'HARNESS_TYPED_EVIDENCE_INVALID' OR r#>>'{harness_durable,typed_check,errors,0,path}'<>'$.blocking_codes'
  OR r#>>'{harness_durable,contract_source}'<>'PINNED_REVISION' OR (r->>'write_executed')::boolean THEN RAISE EXCEPTION 'D_TYPED:%',r; END IF;
 -- No progress: the judge withholds a criterion; the exact same submission again is stopped before the judge.
 ev := pg_temp.build(step, tree1, 'EXEC-D1'); ev := ev || pg_temp.judge('EXEC-D1', step, ev, 'build_reviewed');
 r := public.lf_creator_record_step_leased_v1('EXEC-D1', step, 'fixture://x', ev, 'EXEC-D1', own, fence);
 IF r->>'outcome'='STEP_RECORDED' AND r->>'status'='STEP_CLEAN_PASS' THEN RAISE EXCEPTION 'D_WITHHELD_PASSED:%',r; END IF;
 IF r#>>'{execution_state,state}'<>'AWAITING_SELF_REPAIR' THEN RAISE EXCEPTION 'D_AWAITING:%',r->'execution_state'; END IF;
 r := public.lf_creator_record_step_leased_v1('EXEC-D1', step, 'fixture://x', ev, 'EXEC-D1', own, fence);
 IF r->>'code'<>'LF_HARNESS_NO_PROGRESS_REPEATED_SUBMISSION' THEN RAISE EXCEPTION 'D_REPEAT:%',r; END IF;
 -- A materially different output is judged; the same block twice marks the step stalled but never closes it.
 ev := pg_temp.build(step, tree1, 'EXEC-D1') || '{"repair_note":"attempt 2"}'; ev := ev || pg_temp.judge('EXEC-D1', step, ev, 'build_reviewed');
 r := public.lf_creator_record_step_leased_v1('EXEC-D1', step, 'fixture://x', ev, 'EXEC-D1', own, fence);
 IF r->>'code' LIKE 'LF_HARNESS_%' THEN RAISE EXCEPTION 'D_DIFFERENT_OUTPUT_NOT_JUDGED:%',r; END IF;
 IF r#>>'{execution_state,state}'<>'STALLED_NO_PROGRESS' OR NOT (r#>'{execution_state,stall,admits}') ? 'JUDGMENT_CORRECTION' THEN RAISE EXCEPTION 'D_STALLED_STATE:%',r->'execution_state'; END IF;
 r := public.lf_creator_record_step_leased_v1('EXEC-D1', step, 'fixture://x', ev, 'EXEC-D1', own, fence);
 IF r->>'code'<>'LF_HARNESS_NO_PROGRESS_REPEATED_SUBMISSION' OR r#>>'{harness_durable,previous_refusal,code}' IS NULL THEN RAISE EXCEPTION 'D_REPEAT_2:%',r; END IF;
 -- A change in the step contract is new input: the same submission is judged again.
 UPDATE public.lf_operation_step_contracts SET notes=coalesce(notes,'')||' rev2' WHERE operation_code='CREACION_PERFIL_LF' AND step_id=step;
 r := public.lf_creator_record_step_leased_v1('EXEC-D1', step, 'fixture://x', ev, 'EXEC-D1', own, fence);
 IF r->>'code' LIKE 'LF_HARNESS_%' OR r->>'status'='STEP_CLEAN_PASS' THEN RAISE EXCEPTION 'D_CONTRACT_CHANGE:%',r; END IF;
 SELECT count(*) INTO n FROM private.lf_harness_step_refusals_v1 WHERE execution_id='EXEC-D1' AND step_id=step;
 IF n<>6 OR (SELECT count(*) FROM private.lf_harness_step_refusals_v1 WHERE execution_id='EXEC-D1' AND refused_by='RECORDER')<>3
  OR (SELECT count(*) FROM private.lf_harness_step_refusals_v1 WHERE execution_id='EXEC-D1' AND refused_by='HARNESS_TYPED')<>1 THEN RAISE EXCEPTION 'D_REFUSAL_LOG:%',n; END IF;
 -- A corrected judgement of the same artifact is admitted while stalled, and the step passes.
 ev := pg_temp.build(step, tree1, 'EXEC-D1') || '{"repair_note":"attempt 2"}'; ev := ev || pg_temp.judge('EXEC-D1', step, ev);
 r := public.lf_creator_record_step_leased_v1('EXEC-D1', step, 'fixture://x', ev, 'EXEC-D1', own, fence);
 IF r->>'outcome'<>'STEP_RECORDED' OR r->>'status'<>'STEP_CLEAN_PASS' OR r#>>'{execution_state,state}'<>'READY' THEN RAISE EXCEPTION 'D_JUDGMENT_CORRECTION:%',r; END IF;
 -- Controls use the contract fixed for the execution: a pinned revision wins over the live row.
 IF private.lf_harness_effective_step_contract_v1(jsonb_populate_record(NULL::public.lf_operation_execution,'{"execution_id":"EXEC-PIN","operation_code":"CREACION_PERFIL_LF"}'),'intake')#>>'{contract,purpose}'<>'pinned'
  OR private.lf_harness_effective_step_contract_v1(jsonb_populate_record(NULL::public.lf_operation_execution,'{"execution_id":"EXEC-UNPINNED","operation_code":"CREACION_PERFIL_LF"}'),'intake')->>'source'<>'LIVE_CONTRACT'
  OR private.lf_harness_step_contract_sha256_v1(jsonb_populate_record(NULL::public.lf_operation_execution,'{"execution_id":"EXEC-PIN","operation_code":"CREACION_PERFIL_LF"}'),'intake')
   = private.lf_harness_step_contract_sha256_v1(jsonb_populate_record(NULL::public.lf_operation_execution,'{"execution_id":"EXEC-UNPINNED","operation_code":"CREACION_PERFIL_LF"}'),'intake')
  THEN RAISE EXCEPTION 'D_PINNED_CONTRACT'; END IF;

 -- Release: resumable again; without a live lease the existing writers are unchanged.
 PERFORM public.fn_lf_operation_release_lease_v1('EXEC-D1', own, fence, 'EXEC-D1');
 st := public.lf_harness_execution_state_v1('EXEC-D1');
 IF (st->>'resumable')::boolean IS NOT TRUE OR (st#>>'{lease,held}')::boolean THEN RAISE EXCEPTION 'D_RELEASED:%',st; END IF;
 step := st->>'cursor_step'; ev := pg_temp.build(step, tree1, 'EXEC-D1'); ev := ev || pg_temp.judge('EXEC-D1', step, ev);
 r := public.lf_record_creacion_perfil_step_v1('EXEC-D1', step, 'fixture://x', ev, 'EXEC-D1');
 IF r->>'status'<>'STEP_CLEAN_PASS' THEN RAISE EXCEPTION 'D_BACK_COMPAT:%',r; END IF;
 -- An expired lease no longer blocks, and a new owner takes over with a new fence.
 UPDATE public.lf_operation_execution SET lease_owner='edge:test:crashed', lease_expires_at=clock_timestamp()-interval '1 second' WHERE execution_id='EXEC-D1';
 l2 := public.fn_lf_operation_acquire_lease_v1('EXEC-D1', 'edge:test:run-3', 600, 'EXEC-D1');
 IF l2->>'result'<>'LEASE_ACQUIRED' OR (l2->>'lease_fence')::bigint <= fence THEN RAISE EXCEPTION 'D_TAKEOVER:%',l2; END IF;
 PERFORM public.fn_lf_operation_release_lease_v1('EXEC-D1', 'edge:test:run-3', (l2->>'lease_fence')::bigint, 'EXEC-D1');

 -- Closed states: mapped statuses, unknown ones never resumable.
 UPDATE public.lf_operation_execution SET status='SUPERSEDED' WHERE execution_id='EXEC-D1';
 IF public.lf_harness_execution_state_v1('EXEC-D1')->>'state'<>'SUPERSEDED' OR (public.lf_harness_execution_state_v1('EXEC-D1')->>'resumable')::boolean THEN RAISE EXCEPTION 'D_SUPERSEDED'; END IF;
 UPDATE public.lf_operation_execution SET status='SOMETHING_NEW' WHERE execution_id='EXEC-D1';
 IF public.lf_harness_execution_state_v1('EXEC-D1')->>'state'<>'UNMAPPED' THEN RAISE EXCEPTION 'D_UNMAPPED'; END IF;
 UPDATE public.lf_operation_execution SET status='IN_PROGRESS' WHERE execution_id='EXEC-D1';
 ok := false;
 BEGIN UPDATE private.lf_harness_step_refusals_v1 SET code='x'; EXCEPTION WHEN OTHERS THEN ok := SQLERRM='LF_HARNESS_REFUSALS_APPEND_ONLY'; END;
 IF NOT ok THEN RAISE EXCEPTION 'D_APPEND_ONLY'; END IF;
 RAISE NOTICE 'LF_HARNESS_DURABLE_EXECUTION_PG17_PASS';
END $t$;
\endif

\if :{?durable_migration}
\if :{?recovery_migration}
\if :{?context_migration}
-- 20. Integrated candidate, end to end: an interrupted Creator execution resumes under a new lease, reads its context on
-- demand, follows the recovery plan (reuse re-judged, the rest built) through the leased recorder, survives a malformed
-- submission, a withheld criterion, an exact repeat and a judgment correction, and ends with every step clean.
DO $t$
DECLARE l jsonb; fence bigint; own text := 'native-continuation:e2e:run-2'; st jsonb; p jsonb; x jsonb; c jsonb; ix jsonb; rd jsonb;
 ev jsonb; art jsonb; r jsonb; step text; tree1 text := repeat('a',40); n_reuse integer := 0; prior_reuse bigint; n_build integer := 0; i integer; first boolean := true;
 -- Up to the step after canonical_design: the reusable prefix plus a step that must be built.
 upto integer := (SELECT execution_order FROM public.lf_operation_steps WHERE execution_order > (SELECT execution_order FROM public.lf_operation_steps WHERE step_id='canonical_design')
   ORDER BY execution_order LIMIT 1);
BEGIN
 -- An earlier run built up to duplicate_check and crashed holding the lease.
 PERFORM pg_temp.rec_run('EXEC-E2E', tree1, true, 'duplicate_check');
 UPDATE public.lf_operation_execution SET lease_owner='native-continuation:e2e:run-1', lease_fence=coalesce(lease_fence,0)+1,
  lease_expires_at=clock_timestamp()-interval '1 second' WHERE execution_id='EXEC-E2E';
 SELECT count(*) INTO prior_reuse FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-E2E' AND reuse_decision='REUSE_ARTIFACT_REJUDGE';
 st := public.lf_harness_execution_state_v1('EXEC-E2E');
 IF (st->>'resumable')::boolean IS NOT TRUE OR st->>'cursor_step'<>'classification' THEN RAISE EXCEPTION 'E2E_RESUMABLE:%',st; END IF;
 l := public.fn_lf_operation_acquire_lease_v1('EXEC-E2E', own, 600, 'EXEC-E2E'); fence := (l->>'lease_fence')::bigint;
 IF l->>'result'<>'LEASE_ACQUIRED' THEN RAISE EXCEPTION 'E2E_LEASE:%',l; END IF;
 FOR i IN 1..60 LOOP
  st := public.lf_harness_execution_state_v1('EXEC-E2E'); step := st->>'cursor_step';
  EXIT WHEN step IS NULL OR (SELECT execution_order FROM public.lf_operation_steps WHERE step_id=step) > upto;
  p := public.lf_harness_recovery_plan_v1('EXEC-E2E');
  IF p->>'cursor' IS DISTINCT FROM step THEN RAISE EXCEPTION 'E2E_PLAN_CURSOR:%:%',p->>'cursor',step; END IF;
  SELECT y INTO x FROM jsonb_array_elements(p->'steps') y WHERE y->>'step_id'=step;
  -- Context on demand for the step: index first, then a logged read of what the index suggests.
  ix := public.lf_harness_context_index_v1('EXEC-E2E', step);
  IF ix->>'status'<>'OK' THEN RAISE EXCEPTION 'E2E_CTX_INDEX:%:%',step,ix; END IF;
  IF jsonb_array_length(coalesce(ix->'suggested_reads','[]'))>0 THEN
   rd := public.lf_harness_context_read_v1('EXEC-E2E', step, ARRAY(SELECT jsonb_array_elements_text(ix->'suggested_reads')), NULL);
   IF rd->>'status'<>'OK' THEN RAISE EXCEPTION 'E2E_CTX_READ:%:%',step,rd; END IF;
  END IF;
  IF x->>'decision'='REUSE_READY' THEN
   c := public.lf_harness_reuse_candidate_v1('EXEC-E2E', step);
   IF c->'claim' IS DISTINCT FROM x->'reuse_claim' THEN RAISE EXCEPTION 'E2E_CLAIM:%',step; END IF;
   art := c->'evidence_payload'; ev := art || jsonb_build_object('harness_reuse', x->'reuse_claim'); n_reuse := n_reuse + 1;
  ELSE art := pg_temp.build(step, tree1, 'EXEC-E2E'); ev := art; n_build := n_build + 1; END IF;
  IF first THEN
   -- Malformed envelope: stopped by typed admission against the execution's contract, nothing recorded.
   r := public.lf_creator_record_step_leased_v1('EXEC-E2E', step, 'fixture://e2e', ev || pg_temp.judge('EXEC-E2E', step, art) || '{"blocking_codes":[1]}', 'EXEC-E2E', own, fence);
   IF r->>'code'<>'HARNESS_TYPED_EVIDENCE_INVALID' THEN RAISE EXCEPTION 'E2E_TYPED:%',r; END IF;
   -- The judge withholds a criterion; the exact repeat is stopped; the corrected judgement passes below.
   r := public.lf_creator_record_step_leased_v1('EXEC-E2E', step, 'fixture://e2e', ev || pg_temp.judge('EXEC-E2E', step, art, 'pass_condition_met'), 'EXEC-E2E', own, fence);
   IF r->>'status'='STEP_CLEAN_PASS' OR r->>'code' LIKE 'LF_HARNESS_%' THEN RAISE EXCEPTION 'E2E_WITHHELD:%',r; END IF;
   r := public.lf_creator_record_step_leased_v1('EXEC-E2E', step, 'fixture://e2e', ev || pg_temp.judge('EXEC-E2E', step, art, 'pass_condition_met'), 'EXEC-E2E', own, fence);
   IF r->>'code'<>'LF_HARNESS_NO_PROGRESS_REPEATED_SUBMISSION' THEN RAISE EXCEPTION 'E2E_REPEAT:%',r; END IF;
   first := false;
  END IF;
  r := public.lf_creator_record_step_leased_v1('EXEC-E2E', step, 'fixture://e2e/'||step, ev || pg_temp.judge('EXEC-E2E', step, art), 'EXEC-E2E', own, fence);
  IF r->>'outcome'<>'STEP_RECORDED' OR r->>'status'<>'STEP_CLEAN_PASS' THEN RAISE EXCEPTION 'E2E_STEP:%:%:%',step,x->>'decision',r; END IF;
 END LOOP;
 PERFORM public.fn_lf_operation_release_lease_v1('EXEC-E2E', own, fence, 'EXEC-E2E');
 p := public.lf_harness_recovery_plan_v1('EXEC-E2E');
 IF EXISTS (SELECT 1 FROM jsonb_array_elements(p->'steps') y JOIN public.lf_operation_steps s ON s.step_id=y->>'step_id'
   WHERE s.execution_order<=upto AND y->>'decision'<>'DONE') THEN RAISE EXCEPTION 'E2E_NOT_DONE:%',p->'summary'; END IF;
 IF n_reuse < 1 OR n_build < 1 OR (SELECT count(*) FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-E2E' AND step_status='STEP_CLEAN_PASS'
   AND reuse_decision='REUSE_ARTIFACT_REJUDGE') <> n_reuse + prior_reuse
  THEN RAISE EXCEPTION 'E2E_REUSE:% % %',n_reuse,n_build,(SELECT jsonb_agg(jsonb_build_array(step_id,step_status,reuse_decision) ORDER BY attempt_id) FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-E2E'); END IF;
 IF (SELECT count(*) FROM private.lf_harness_step_refusals_v1 WHERE execution_id='EXEC-E2E' GROUP BY execution_id) <> 3
  OR (SELECT count(DISTINCT refused_by) FROM private.lf_harness_step_refusals_v1 WHERE execution_id='EXEC-E2E') <> 3 THEN RAISE EXCEPTION 'E2E_REFUSALS'; END IF;
 IF NOT EXISTS (SELECT 1 FROM private.lf_harness_context_reads_v1 WHERE execution_id='EXEC-E2E') THEN RAISE EXCEPTION 'E2E_CTX_LOG'; END IF;
 st := public.lf_harness_execution_state_v1('EXEC-E2E');
 IF (st->>'resumable')::boolean IS NOT TRUE OR (st#>>'{lease,held}')::boolean THEN RAISE EXCEPTION 'E2E_FINAL_STATE:%',st; END IF;
 RAISE NOTICE 'LF_HARNESS_INTEGRATED_E2E % ', jsonb_build_object('reused',n_reuse,'built',n_build,'summary',p->'summary',
  'context_reads',(SELECT count(*) FROM private.lf_harness_context_reads_v1 WHERE execution_id='EXEC-E2E'),'cursor',st->>'cursor_step');
 RAISE NOTICE 'LF_HARNESS_INTEGRATED_E2E_PG17_PASS';
END $t$;
\endif
\endif
\endif

-- 15. History untouched, EKB present, exact trigger inventory.
DO $t$ BEGIN
 IF (SELECT h FROM public.test_hist) IS DISTINCT FROM (SELECT md5(string_agg(t::text, '|' ORDER BY execution_id, step_order)) FROM public.lf_operation_execution_steps t WHERE execution_id='EXEC-HIST') THEN RAISE EXCEPTION 'HISTORY_CHANGED'; END IF;
 IF (SELECT count(*) FROM public.lf_error_knowledge WHERE codigo='EVID-HOST-BACKTICK-URL-CORRUPTION-001' AND detectability='SILENT')<>1 THEN RAISE EXCEPTION 'EKB'; END IF;
 IF (SELECT count(*) FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-HIST')<>0 THEN RAISE EXCEPTION 'HISTORY_BACKFILLED'; END IF;
 RAISE NOTICE 'LF_OPERATION_STEP_ATTEMPTS_SHADOW_PG17_PASS';
END $t$;
