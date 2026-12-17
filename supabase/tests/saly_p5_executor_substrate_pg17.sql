-- Disposable PG17 substrate for the SALY P5 executor migration. No Supabase credentials.
-- Tables keep the production columns, constraints and indexes read on 2026-12-17. The
-- triggers that fire for a new candidate operation are copied from production
-- (execution gate, policy snapshot attach and guard, router insert, provenance guard,
-- lifecycle initial state, reservation, sha). The step gate is copied up to the judge
-- binding branch; a P5 step has no judge binding, so that branch is replaced by a block.
-- Everything else that production scopes to other operations is left out.
DO $r$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role NOLOGIN; END IF;
END $r$;
CREATE SCHEMA private;
CREATE SCHEMA lf_ops;

CREATE FUNCTION private.lf_sha256_jsonb_v1(p jsonb) RETURNS text LANGUAGE sql IMMUTABLE
SET search_path TO 'pg_catalog' AS $f$ SELECT encode(sha256(convert_to(p::text,'UTF8')),'hex') $f$;

CREATE TABLE lf_ops.estados_catalogo(state_code text PRIMARY KEY, entity_type text, status text, is_initial boolean);
INSERT INTO lf_ops.estados_catalogo VALUES
 ('OP_CANDIDATE','OPERATION_LIFECYCLE','VIGENTE',true),('OP_OPERATIONAL','OPERATION_LIFECYCLE','VIGENTE',false);

CREATE TABLE public.lf_operation_registry(
 operation_code text PRIMARY KEY, version text NOT NULL, status text NOT NULL,
 source_model text NOT NULL DEFAULT 'GIT_FIRST_YAML', source_repo text NOT NULL,
 source_paths jsonb NOT NULL DEFAULT '[]'::jsonb, notes text,
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
 operation_family text, operation_domain text, operation_type text, applies_to_asset_type text,
 created_by_execution_id text NOT NULL DEFAULT 'UNKNOWN', updated_by_execution_id text,
 lifecycle_state_code text NOT NULL REFERENCES lf_ops.estados_catalogo(state_code)
   CONSTRAINT lf_operation_registry_lifecycle_prefix_ck CHECK (lifecycle_state_code LIKE 'OP_%'));

CREATE TABLE public.lf_operation_steps(
 operation_code text NOT NULL REFERENCES public.lf_operation_registry(operation_code) ON DELETE CASCADE,
 step_order integer NOT NULL, step_id text NOT NULL, required boolean NOT NULL DEFAULT true,
 evidence_required text NOT NULL, source_path text NOT NULL, source_sha text,
 active boolean NOT NULL DEFAULT true, created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(), execution_order integer,
 created_by_execution_id text NOT NULL DEFAULT 'UNKNOWN', updated_by_execution_id text,
 PRIMARY KEY(operation_code,step_order), UNIQUE(operation_code,step_id));

CREATE TABLE public.lf_operation_execution(
 execution_id text PRIMARY KEY,
 operation_code text NOT NULL REFERENCES public.lf_operation_registry(operation_code) ON DELETE RESTRICT,
 target_type text NOT NULL, target_code text NOT NULL, target_repo text, target_path text,
 status text NOT NULL DEFAULT 'IN_PROGRESS', started_at timestamptz NOT NULL DEFAULT now(),
 completed_at timestamptz, manifest jsonb NOT NULL DEFAULT '{}'::jsonb,
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
 created_by_execution_id text NOT NULL DEFAULT 'UNKNOWN', updated_by_execution_id text,
 idempotency_key text, request_sha256 text, lease_owner text, lease_expires_at timestamptz,
 lease_fence bigint NOT NULL DEFAULT 0, checkpoint_seq bigint NOT NULL DEFAULT 0,
 checkpoint_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
 CONSTRAINT lf_operation_execution_idempotency_pair_ck CHECK (((idempotency_key IS NULL) AND (request_sha256 IS NULL)) OR ((idempotency_key IS NOT NULL) AND (btrim(idempotency_key) <> '') AND (length(idempotency_key) <= 200) AND (request_sha256 ~ '^[0-9a-f]{64}$'))),
 CONSTRAINT lf_operation_execution_lease_pair_ck CHECK (((lease_owner IS NULL) AND (lease_expires_at IS NULL)) OR ((lease_owner IS NOT NULL) AND (btrim(lease_owner) <> '') AND (lease_expires_at IS NOT NULL))),
 CONSTRAINT lf_operation_execution_nonnegative_control_ck CHECK ((lease_fence >= 0) AND (checkpoint_seq >= 0)));
CREATE UNIQUE INDEX lf_operation_execution_idempotency_uq ON public.lf_operation_execution (operation_code, idempotency_key) WHERE idempotency_key IS NOT NULL;

CREATE TABLE public.lf_operation_execution_steps(
 execution_id text NOT NULL REFERENCES public.lf_operation_execution(execution_id) ON DELETE CASCADE,
 step_order integer NOT NULL, step_id text NOT NULL, status text NOT NULL, evidence_ref text,
 evidence_payload jsonb NOT NULL DEFAULT '{}'::jsonb, observed_at timestamptz NOT NULL DEFAULT now(),
 notes text, created_by_execution_id text NOT NULL DEFAULT 'UNKNOWN',
 created_at timestamptz NOT NULL DEFAULT now(), updated_by_execution_id text, updated_at timestamptz,
 PRIMARY KEY(execution_id,step_order));
CREATE UNIQUE INDEX uq_lf_operation_execution_steps_execution_step ON public.lf_operation_execution_steps (execution_id, step_id);

CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text, step_order int, step_id text, judge_code text, status text);
CREATE TABLE public.lf_policy_versions(policy_code text, policy_version text, policy_sha text, effective_at timestamptz, superseded_at timestamptz, status text);
-- Production view filtered to its output columns; a candidate with no Router action and no
-- binding has zero rows there (read on 2026-12-17), which this view reproduces.
CREATE VIEW public.v_lf_operation_policy_snapshot AS
 SELECT NULL::text operation_code, NULL::text policy_role, NULL::boolean required, NULL::text[] distribution_modes,
        NULL::text policy_code, NULL::text policy_version, NULL::text policy_sha, NULL::jsonb policy_payload,
        NULL::timestamptz effective_at, NULL::text source_ref, NULL::timestamptz binding_updated_at
 WHERE false;

-- lf_assign_initial_lifecycle_state_v1 / lf_lifecycle_initial_state_v1 (production copy)
CREATE FUNCTION public.lf_lifecycle_initial_state_v1(p_entity_type text) RETURNS text LANGUAGE plpgsql STABLE
SET search_path TO 'pg_catalog','public' AS $f$ DECLARE v_count int; v_state text; BEGIN
 SELECT count(*),min(state_code) INTO v_count,v_state FROM lf_ops.estados_catalogo WHERE entity_type=p_entity_type AND status='VIGENTE' AND is_initial;
 IF v_count<>1 THEN RAISE EXCEPTION 'LF_LIFECYCLE_INITIAL_STATE_NOT_UNIQUE:%:%',p_entity_type,v_count; END IF; RETURN v_state; END $f$;
CREATE FUNCTION public.lf_assign_initial_lifecycle_state_v1() RETURNS trigger LANGUAGE plpgsql
SET search_path TO 'pg_catalog','public' AS $f$ DECLARE v_entity_type text:=TG_ARGV[0]; v_initial text; BEGIN
 v_initial:=public.lf_lifecycle_initial_state_v1(v_entity_type);
 IF NEW.lifecycle_state_code IS NULL OR btrim(NEW.lifecycle_state_code)='' THEN NEW.lifecycle_state_code:=v_initial;
 ELSIF NEW.lifecycle_state_code<>v_initial THEN RAISE EXCEPTION 'LF_LIFECYCLE_INSERT_MUST_START_INITIAL:%:%:%',v_entity_type,NEW.lifecycle_state_code,v_initial; END IF;
 RETURN NEW; END $f$;
CREATE TRIGGER trg_lf_operation_registry_initial_lifecycle_v1 BEFORE INSERT ON public.lf_operation_registry
 FOR EACH ROW EXECUTE FUNCTION public.lf_assign_initial_lifecycle_state_v1('OPERATION_LIFECYCLE');

-- fn_lf_operation_provenance_guard_v1 (production copy)
CREATE FUNCTION public.fn_lf_operation_provenance_guard_v1() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'pg_catalog' AS $function$ declare v_created_operation text; v_updated_operation text; v_created_status text; v_updated_status text; v_created_manifest jsonb; v_updated_manifest jsonb; v_validate_created boolean; v_validate_updated boolean; v_target_status text; v_created_bootstrap_allowed boolean := false; v_updated_bootstrap_allowed boolean := false; v_created_runtime_update_allowed boolean := false; v_updated_runtime_update_allowed boolean := false; begin if tg_op = 'UPDATE' and new.operation_code is distinct from old.operation_code then raise exception 'LF_OPERATION_PROVENANCE_OPERATION_CODE_IMMUTABLE:%:%', old.operation_code, new.operation_code using errcode = '23514'; end if; v_validate_created := tg_op = 'INSERT' or (tg_op = 'UPDATE' and new.created_by_execution_id is distinct from old.created_by_execution_id); v_validate_updated := tg_op = 'INSERT' or (tg_op = 'UPDATE' and new.updated_by_execution_id is distinct from old.updated_by_execution_id); if tg_table_name = 'lf_operation_registry' then v_target_status := new.status; else select r.status into v_target_status from public.lf_operation_registry r where r.operation_code = new.operation_code; end if; if v_validate_created then if new.created_by_execution_id is null or btrim(new.created_by_execution_id) = '' or new.created_by_execution_id = 'UNKNOWN' then raise exception 'LF_OPERATION_PROVENANCE_CREATED_EXECUTION_REQUIRED' using errcode = '23514'; end if; select e.operation_code,e.status,e.manifest into v_created_operation,v_created_status,v_created_manifest from public.lf_operation_execution e where e.execution_id = new.created_by_execution_id; if v_created_operation is null then raise exception 'LF_OPERATION_PROVENANCE_CREATED_EXECUTION_MISSING:%', new.created_by_execution_id using errcode = '23503'; end if; v_created_bootstrap_allowed := v_created_operation = 'VULNERABILITY_COVERAGE_REPAIR_LF' and v_created_status = 'IN_PROGRESS' and coalesce((v_created_manifest->>'governance_bootstrap')::boolean,false) = true and v_created_manifest->>'bootstrap_operation_code' = new.operation_code and coalesce(v_created_manifest->>'bootstrap_status_ceiling','') = 'SANDBOX_ACTIVE' and v_target_status in ('SANDBOX_ACTIVE','CANDIDATO_READ_ONLY'); v_created_runtime_update_allowed := v_created_operation = 'ACTUALIZACION_RUNTIME_EJECUCION_PERFIL_LF' and v_created_status = 'IN_PROGRESS' and coalesce((v_created_manifest->>'runtime_update_governed')::boolean,false) = true and v_created_manifest->>'target_operation' = new.operation_code; if v_created_operation <> new.operation_code and not v_created_bootstrap_allowed and not v_created_runtime_update_allowed then raise exception 'LF_OPERATION_PROVENANCE_CREATED_SCOPE_MISMATCH:%:%:%', new.created_by_execution_id, v_created_operation, new.operation_code using errcode = '23514'; end if; end if; if v_validate_updated and new.updated_by_execution_id is not null and btrim(new.updated_by_execution_id) <> '' then select e.operation_code,e.status,e.manifest into v_updated_operation,v_updated_status,v_updated_manifest from public.lf_operation_execution e where e.execution_id = new.updated_by_execution_id; if v_updated_operation is null then raise exception 'LF_OPERATION_PROVENANCE_UPDATED_EXECUTION_MISSING:%', new.updated_by_execution_id using errcode = '23503'; end if; v_updated_bootstrap_allowed := v_updated_operation = 'VULNERABILITY_COVERAGE_REPAIR_LF' and v_updated_status = 'IN_PROGRESS' and coalesce((v_updated_manifest->>'governance_bootstrap')::boolean,false) = true and v_updated_manifest->>'bootstrap_operation_code' = new.operation_code and coalesce(v_updated_manifest->>'bootstrap_status_ceiling','') = 'SANDBOX_ACTIVE' and v_target_status in ('SANDBOX_ACTIVE','CANDIDATO_READ_ONLY'); v_updated_runtime_update_allowed := v_updated_operation = 'ACTUALIZACION_RUNTIME_EJECUCION_PERFIL_LF' and v_updated_status = 'IN_PROGRESS' and coalesce((v_updated_manifest->>'runtime_update_governed')::boolean,false) = true and v_updated_manifest->>'target_operation' = new.operation_code; if v_updated_operation <> new.operation_code and not v_updated_bootstrap_allowed and not v_updated_runtime_update_allowed then raise exception 'LF_OPERATION_PROVENANCE_UPDATED_SCOPE_MISMATCH:%:%:%', new.updated_by_execution_id, v_updated_operation, new.operation_code using errcode = '23514'; end if; end if; return new; end; $function$;
CREATE TRIGGER trg_lf_operation_registry_provenance_guard_v1 BEFORE INSERT OR UPDATE OF operation_code, created_by_execution_id, updated_by_execution_id ON public.lf_operation_registry FOR EACH ROW EXECUTE FUNCTION public.fn_lf_operation_provenance_guard_v1();
CREATE TRIGGER trg_lf_operation_steps_provenance_guard_v1 BEFORE INSERT OR UPDATE OF operation_code, created_by_execution_id, updated_by_execution_id ON public.lf_operation_steps FOR EACH ROW EXECUTE FUNCTION public.fn_lf_operation_provenance_guard_v1();

-- lf_attach_operation_policy_snapshot_v1 (production copy)
CREATE FUNCTION public.lf_attach_operation_policy_snapshot_v1() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO '' AS $function$ declare v_required_count integer := 0; v_resolved_required_count integer := 0; v_snapshots jsonb; begin select count(*) filter (where p.required), count(*) filter (where p.required and p.policy_sha is not null) into v_required_count,v_resolved_required_count from public.v_lf_operation_policy_snapshot p where p.operation_code=new.operation_code; if v_required_count > v_resolved_required_count then raise exception 'BLOCK_OPERATION_POLICY_MISSING operation=% required=% resolved=%', new.operation_code,v_required_count,v_resolved_required_count; end if; select jsonb_object_agg( p.policy_role, case when p.binding_updated_at is null then jsonb_build_object( 'policy_code',p.policy_code, 'policy_version',p.policy_version, 'policy_sha',p.policy_sha, 'effective_at',p.effective_at ) else jsonb_build_object( 'policy_code',p.policy_code, 'policy_version',p.policy_version, 'policy_sha',p.policy_sha, 'policy_payload',p.policy_payload, 'distribution_modes',to_jsonb(p.distribution_modes), 'effective_at',p.effective_at, 'source_ref',p.source_ref ) end ) into v_snapshots from public.v_lf_operation_policy_snapshot p where p.operation_code=new.operation_code and p.policy_sha is not null; if v_snapshots is not null then new.manifest := coalesce(new.manifest,'{}'::jsonb) || jsonb_build_object( 'operation_policy_snapshots',v_snapshots, 'operation_policy_snapshot_at',now(), 'operation_policy_source','SUPABASE' ); end if; return new; end; $function$;
CREATE TRIGGER trg_00_lf_operation_policy_snapshot_v1 BEFORE INSERT ON public.lf_operation_execution FOR EACH ROW EXECUTE FUNCTION public.lf_attach_operation_policy_snapshot_v1();

-- lf_operation_policy_snapshot_guard_v1 (production copy)
CREATE FUNCTION public.lf_operation_policy_snapshot_guard_v1() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO '' AS $function$ DECLARE r record; v_ok boolean; BEGIN IF OLD.manifest ? 'operation_policy_snapshots' AND (OLD.manifest->'operation_policy_snapshots') IS DISTINCT FROM (NEW.manifest->'operation_policy_snapshots') THEN RAISE EXCEPTION 'BLOCK_POLICY_SNAPSHOT_IMMUTABLE execution=% operation=%',NEW.execution_id,NEW.operation_code; END IF; IF NEW.status IS DISTINCT FROM OLD.status AND NOT (NEW.status='ABANDONED' AND OLD.status='IN_PROGRESS' AND NEW.manifest ? 'abandoned_reason') THEN IF NOT (NEW.manifest ? 'operation_policy_snapshots') THEN RAISE EXCEPTION 'BLOCK_OPERATION_POLICY_MISSING execution=% operation=%',NEW.execution_id,NEW.operation_code; END IF; FOR r IN SELECT key AS policy_role,value AS snapshot FROM jsonb_each(NEW.manifest->'operation_policy_snapshots') LOOP SELECT EXISTS(SELECT 1 FROM public.lf_policy_versions p WHERE p.policy_code=r.snapshot->>'policy_code' AND p.policy_version=r.snapshot->>'policy_version' AND p.policy_sha=r.snapshot->>'policy_sha' AND p.effective_at<=OLD.started_at AND (p.superseded_at IS NULL OR p.superseded_at>OLD.started_at)) INTO v_ok; IF NOT v_ok THEN RAISE EXCEPTION 'BLOCK_OPERATION_POLICY_START_SNAPSHOT_INVALID execution=% role=% policy=% version=%',NEW.execution_id,r.policy_role,r.snapshot->>'policy_code',r.snapshot->>'policy_version'; END IF; END LOOP; END IF; RETURN NEW; END $function$;
CREATE TRIGGER trg_01_lf_operation_policy_snapshot_guard_v1 BEFORE UPDATE OF status, manifest ON public.lf_operation_execution FOR EACH ROW EXECUTE FUNCTION public.lf_operation_policy_snapshot_guard_v1();

-- Router insert trigger (production copy); P5 is not a listed consumer, so the consumer
-- check is the production result for it.
CREATE FUNCTION public.lf_router_downstream_authority_consumer_v1(p_operation_code text) RETURNS boolean LANGUAGE sql STABLE AS $f$ SELECT false $f$;
CREATE FUNCTION public.lf_router_downstream_authority_execution_insert_v1() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'pg_catalog','public' AS $function$ begin if public.lf_router_downstream_authority_consumer_v1(new.operation_code) then raise exception 'ROUTER_DOWNSTREAM_AUTHORITY_INSERT_BLOCKED:SUBSTRATE'; else new.manifest := coalesce(new.manifest,'{}'::jsonb) - 'router_authority_receipt'; end if; return new; end; $function$;
CREATE TRIGGER trg_lf_router_downstream_authority_insert_v1 BEFORE INSERT ON public.lf_operation_execution FOR EACH ROW EXECUTE FUNCTION public.lf_router_downstream_authority_execution_insert_v1();
-- The Train's own authority check; the Train execution below is the valid one.
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(p text) RETURNS jsonb LANGUAGE sql STABLE AS
$f$ SELECT jsonb_build_object('code',CASE WHEN p LIKE 'EXEC-DB-TRAIN-PR%' THEN 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' ELSE 'INVALID' END) $f$;

-- lf_prod_enforcement_execution_gate_v01 (production copy)
CREATE FUNCTION public.lf_prod_enforcement_execution_gate_v01() RETURNS trigger LANGUAGE plpgsql
SET search_path TO 'pg_catalog','public' AS $function$ declare v_registry_exists boolean; v_is_final boolean; v_proof jsonb; v_required text[] := array[ 'operation_code', 'execution_id', 'target_asset', 'phase', 'step_id', 'input_refs', 'output_refs', 'evidence_refs', 'source_sha_or_row_id', 'contract_sha', 'judge_sha', 'assertions_checked', 'hard_fails_checked', 'scope_validates', 'scope_does_not_validate', 'state_ceiling', 'next_allowed_operation', 'next_blocked_operation', 'result', 'readback_refs_if_apply' ]; v_key text; v_missing text[] := array[]::text[]; begin select exists ( select 1 from public.lf_operation_registry r where r.operation_code = new.operation_code ) into v_registry_exists; if not v_registry_exists then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: operation_code % not found in registry', new.operation_code using errcode = 'P0001'; end if; if upper(coalesce(new.status, '')) in ('PASS','OK','DONE','VALIDATED','CLOSED') then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: symbolic execution status % is not allowed', new.status using errcode = 'P0001'; end if; v_is_final := upper(coalesce(new.status, '')) like '%CONTROLLED_IMPACT_EXECUTED%' or upper(coalesce(new.status, '')) like '%READBACK_PASS%' or upper(coalesce(new.status, '')) like '%QA_PASS%' or upper(coalesce(new.status, '')) like '%VERIFIED%' or upper(coalesce(new.status, '')) like '%CLOSED_WITH_VERIFIED_EVIDENCE%' or upper(coalesce(new.status, '')) like '%ERROR_CLOSED%' or upper(coalesce(new.status, '')) like '%PRODUCCION_GENERAL%' or upper(coalesce(new.status, '')) like '%NO_READ_ONLY%' or upper(coalesce(new.status, '')) like '%NON_READ_ONLY%'; if v_is_final then if new.manifest is null or jsonb_typeof(new.manifest) <> 'object' then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: final execution status requires manifest object' using errcode = 'P0001'; end if; v_proof := new.manifest -> 'proof_object'; if v_proof is null or jsonb_typeof(v_proof) <> 'object' then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: final execution status requires manifest.proof_object object' using errcode = 'P0001'; end if; foreach v_key in array v_required loop if not (v_proof ? v_key) then v_missing := array_append(v_missing, v_key); end if; end loop; if array_length(v_missing, 1) is not null then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: proof_object missing required keys %', array_to_string(v_missing, ',') using errcode = 'P0001'; end if; if jsonb_typeof(v_proof -> 'assertions_checked') <> 'array' or jsonb_array_length(v_proof -> 'assertions_checked') = 0 then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: proof_object.assertions_checked must be non-empty array' using errcode = 'P0001'; end if; if jsonb_typeof(v_proof -> 'hard_fails_checked') <> 'array' or jsonb_array_length(v_proof -> 'hard_fails_checked') = 0 then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: proof_object.hard_fails_checked must be non-empty array' using errcode = 'P0001'; end if; if jsonb_typeof(v_proof -> 'evidence_refs') <> 'array' or jsonb_array_length(v_proof -> 'evidence_refs') = 0 then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: proof_object.evidence_refs must be non-empty array' using errcode = 'P0001'; end if; if jsonb_typeof(v_proof -> 'readback_refs_if_apply') <> 'array' or jsonb_array_length(v_proof -> 'readback_refs_if_apply') = 0 then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: final execution status requires readback_refs_if_apply non-empty array' using errcode = 'P0001'; end if; if not exists ( select 1 from public.lf_operation_execution_steps st where st.execution_id = new.execution_id ) then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: final execution status requires at least one execution step' using errcode = 'P0001'; end if; end if; return new; end; $function$;
CREATE TRIGGER trg_lf_prod_enforcement_execution_v01 BEFORE INSERT OR UPDATE ON public.lf_operation_execution FOR EACH ROW EXECUTE FUNCTION public.lf_prod_enforcement_execution_gate_v01();

-- lf_prod_enforcement_step_gate_v01, production copy up to the judge-binding branch.
CREATE FUNCTION public.lf_prod_enforcement_step_gate_v01() RETURNS trigger LANGUAGE plpgsql
SET search_path TO 'pg_catalog','public' AS $function$ declare v_operation_code text; v_manifest jsonb; v_canonical_exists boolean; v_max_step integer; begin select e.operation_code, e.manifest into v_operation_code, v_manifest from public.lf_operation_execution e where e.execution_id = new.execution_id; if v_operation_code is null then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: execution_id % does not exist for step gate', new.execution_id using errcode = 'P0001'; end if; select max(s.step_order) into v_max_step from public.lf_operation_steps s where s.operation_code = v_operation_code and s.active is true; if v_max_step is null then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: operation_code % has no active canonical steps', v_operation_code using errcode = 'P0001'; end if; if new.step_order > v_max_step then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: step_order % exceeds canonical max % for operation %', new.step_order, v_max_step, v_operation_code using errcode = 'P0001'; end if; select exists (select 1 from public.lf_operation_steps s where s.operation_code=v_operation_code and s.step_order=new.step_order and s.step_id=new.step_id and s.active is true) into v_canonical_exists; if not v_canonical_exists then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: non-canonical step %.% for operation %', new.step_order,new.step_id,v_operation_code using errcode='P0001'; end if; if upper(coalesce(new.status,'')) in ('PASS','OK','DONE','VALIDATED','PASS_WITH_RESTRICTIONS') then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: symbolic step status % is not allowed',new.status using errcode='P0001'; end if; if exists (select 1 from public.lf_operation_step_judge_bindings b where b.operation_code=v_operation_code and b.step_order=new.step_order and b.step_id=new.step_id and b.status='ACTIVE_ENFORCEMENT') then raise exception 'SUBSTRATE_JUDGE_BINDING_NOT_REPRODUCED'; end if; return new; end; $function$;
CREATE TRIGGER trg_lf_prod_enforcement_step_v01 BEFORE INSERT OR UPDATE ON public.lf_operation_execution_steps FOR EACH ROW EXECUTE FUNCTION public.lf_prod_enforcement_step_gate_v01();

-- fn_lf_operation_reserve_execution_v1 (production copy)
CREATE FUNCTION public.fn_lf_operation_reserve_execution_v1(p_execution_id text, p_operation_code text, p_target_type text, p_target_code text, p_idempotency_key text, p_request_sha256 text, p_actor_execution_id text, p_target_repo text DEFAULT NULL::text, p_target_path text DEFAULT NULL::text, p_manifest jsonb DEFAULT '{}'::jsonb) RETURNS jsonb LANGUAGE plpgsql
SET search_path TO 'pg_catalog','public' AS $function$ declare v_row public.lf_operation_execution%rowtype; v_inserted boolean := false; begin if btrim(coalesce(p_execution_id,''))='' then raise exception 'INVALID_EXECUTION_ID'; end if; if btrim(coalesce(p_operation_code,''))='' then raise exception 'INVALID_OPERATION_CODE'; end if; if btrim(coalesce(p_target_type,''))='' or btrim(coalesce(p_target_code,''))='' then raise exception 'INVALID_TARGET'; end if; if btrim(coalesce(p_idempotency_key,''))='' or length(p_idempotency_key)>200 then raise exception 'INVALID_IDEMPOTENCY_KEY'; end if; if coalesce(p_request_sha256,'') !~ '^[0-9a-f]{64}$' then raise exception 'INVALID_REQUEST_SHA256'; end if; if btrim(coalesce(p_actor_execution_id,''))='' then raise exception 'INVALID_ACTOR_EXECUTION_ID'; end if; if p_manifest is null or jsonb_typeof(p_manifest)<>'object' then raise exception 'INVALID_MANIFEST'; end if; insert into public.lf_operation_execution( execution_id,operation_code,target_type,target_code,target_repo,target_path, idempotency_key,request_sha256,manifest,created_by_execution_id ) values ( p_execution_id,p_operation_code,p_target_type,p_target_code,p_target_repo,p_target_path, p_idempotency_key,p_request_sha256,p_manifest,p_actor_execution_id ) on conflict (operation_code,idempotency_key) where idempotency_key is not null do nothing returning * into v_row; if v_row.execution_id is not null then v_inserted := true; else select * into v_row from public.lf_operation_execution where operation_code=p_operation_code and idempotency_key=p_idempotency_key; end if; if v_row.execution_id is null then raise exception 'IDEMPOTENCY_RESERVATION_UNAVAILABLE'; end if; if v_row.request_sha256 is distinct from p_request_sha256 then raise exception 'IDEMPOTENCY_KEY_REUSED_WITH_DIFFERENT_REQUEST'; end if; if v_row.target_type is distinct from p_target_type or v_row.target_code is distinct from p_target_code or v_row.target_repo is distinct from p_target_repo or v_row.target_path is distinct from p_target_path then raise exception 'IDEMPOTENCY_REPLAY_TARGET_MISMATCH'; end if; return jsonb_build_object( 'result',case when v_inserted then 'RESERVED_NEW_EXECUTION' else 'REPLAY_EXISTING_EXECUTION' end, 'execution_id',v_row.execution_id, 'operation_code',v_row.operation_code, 'idempotency_key',v_row.idempotency_key, 'request_sha256',v_row.request_sha256, 'status',v_row.status, 'dispatch_permitted',v_inserted ); end; $function$;

-- Existing operations the migration relies on, and the Train's own execution for it.
-- Registry rows are seeded with triggers off: in production they already exist.
ALTER TABLE public.lf_operation_registry DISABLE TRIGGER USER;
INSERT INTO public.lf_operation_registry(operation_code,version,status,source_repo,lifecycle_state_code,created_by_execution_id) VALUES
 ('ACTUALIZACION_DB_LF','v1','PRODUCCION_CONTROLADA','cristhianlujan/claude-persona-lf-patch','OP_OPERATIONAL','SEED'),
 ('VULNERABILITY_COVERAGE_REPAIR_LF','v1','PRODUCCION_CONTROLADA','cristhianlujan/claude-persona-lf-patch','OP_OPERATIONAL','SEED');
ALTER TABLE public.lf_operation_registry ENABLE TRIGGER USER;
ALTER TABLE public.lf_operation_steps DISABLE TRIGGER USER;
INSERT INTO public.lf_operation_steps(operation_code,step_order,step_id,evidence_required,source_path,created_by_execution_id) VALUES
 ('ACTUALIZACION_DB_LF',0,'preflight','x','x','SEED');
ALTER TABLE public.lf_operation_steps ENABLE TRIGGER USER;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,manifest,idempotency_key,request_sha256,created_by_execution_id)
VALUES ('EXEC-DB-TRAIN-PR9999-20261217170000-R4242','ACTUALIZACION_DB_LF','MIGRATION','20261217170000_lf_saly_p5_executor_v1',
 'cristhianlujan/claude-persona-lf-patch','supabase/migrations/20261217170000_lf_saly_p5_executor_v1.sql',
 '{"producer":"lf-migration-merge-train","pr":"9999","train_run_id":"4242"}','train:9999',repeat('a',64),'SEED');
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,created_by_execution_id)
VALUES ('EXEC-DB-TRAIN-PR9999-20261217170000-R4242',0,'preflight','PASS_CLEAN','SEED');
