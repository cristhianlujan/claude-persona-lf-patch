\set ON_ERROR_STOP on
-- Disposable replay. Fixture evidence is synthetic, not a real Actions receipt.
DO $$ BEGIN IF current_database()<>'lf_updater_scope_expansion_sandbox' OR current_setting('server_version_num')::int/10000<>17 THEN RAISE EXCEPTION 'DISPOSABLE_PG17_REQUIRED'; END IF; END $$;
BEGIN;
CREATE SCHEMA private;
CREATE ROLE anon NOLOGIN; CREATE ROLE authenticated NOLOGIN; CREATE ROLE service_role NOLOGIN;
CREATE TABLE public.lf_operation_execution(execution_id text primary key,operation_code text,target_type text,target_code text,target_repo text,target_path text,status text,manifest jsonb,created_by_execution_id text,updated_by_execution_id text,completed_at timestamptz,updated_at timestamptz);
CREATE TABLE public.lf_operation_steps(operation_code text,step_id text,step_order int,execution_order int,required boolean,active boolean);
CREATE TABLE public.lf_operation_step_contracts(operation_code text,step_id text,step_order int,status text,blocking_code text,next_if_pass text);
CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text,step_id text,step_order int,status text,judge_code text,clean_result_value text,blocked_result_value text,return_result_value text,required_evidence_keys jsonb);
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_id text,step_order int,status text,evidence_ref text,evidence_payload jsonb,created_by_execution_id text,notes text,primary key(execution_id,step_order));
CREATE TABLE public.lf_activos(codigo_activo text primary key,tipo_activo text,archived_at timestamptz,metadata jsonb,raw_payload jsonb);
CREATE TABLE public.lf_profile_selection_registry_v1(profile_code text primary key,canonical_profile_key text,descriptor_status text,source_kind text,source_ref text,source_revision text,descriptor jsonb);
CREATE TABLE public.lf_capability_current(capability_code text,version text);
CREATE TABLE public.lf_capability_version_registry(capability_code text,version text,release_state text,manifest jsonb);
CREATE TABLE public.lf_skill_invocation_v1(skill_run_id text primary key,skill_code text,parent_execution_id text,profile_code text,status text,child_execution_id text);
CREATE TABLE public.lf_profile_write_authority_v1(profile_code text,operation_code text,status text,self_update_allowed boolean);
CREATE TABLE private.lf_evidence_ledger_v1(receipt_id uuid,subject_type text,subject_ref text,subject_sha256 text,source_head_sha text,verification_state text,resolver_id text,provider text,verification_method text,provider_ref text,receipt_sha256 text,verified_at timestamptz);
CREATE TABLE private.lf_evidence_resolver_registry_v1(resolver_id text,active boolean,trust_level text,provider text,verification_method text);
-- Original live function definitions, obtained by read-only pg_get_functiondef.
-- lf_profile_update_result_class_v1 MD5 35da74381fbca4bee4f7528aacd05508
CREATE OR REPLACE FUNCTION public.lf_profile_update_result_class_v1(p_value jsonb)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_key text;
  v_value jsonb;
  v_class text;
  v_text text;
  v_saw_pass boolean := false;
begin
  if p_value is null or p_value = 'null'::jsonb then return 'UNPROVEN'; end if;
  case jsonb_typeof(p_value)
    when 'string' then
      v_text := upper(btrim(p_value #>> '{}'));
      if v_text = '' then return 'UNPROVEN'; end if;
      if v_text ~ '^(FAIL|FAILED|BLOCK|BLOCKED|ERROR|NOT_EXECUTED|NOT EXECUTED|DEFERRED|NOT_COVERED|NOT COVERED)' then return 'FAIL'; end if;
      if v_text ~ '^(PASS|SUCCESS|SUCCEEDED|VERIFIED)' or v_text ~ '(^|[^A-Z])(PASS|SUCCESS|SUCCEEDED|VERIFIED)([^A-Z]|$)' then return 'PASS'; end if;
      return 'UNPROVEN';
    when 'boolean' then
      if p_value = 'true'::jsonb then return 'PASS'; else return 'FAIL'; end if;
    when 'object' then
      for v_key, v_value in
        select key, value from jsonb_each(p_value)
        where lower(key) in ('result','status','verdict','conclusion','outcome','state','semantic_quality_review','behavioral_execution_status','behavioral_proof_status')
      loop
        v_class := public.lf_profile_update_result_class_v1(v_value);
        if v_class = 'FAIL' then return 'FAIL'; end if;
        if v_class = 'PASS' then v_saw_pass := true; end if;
      end loop;
      if v_saw_pass then return 'PASS'; end if;
      return 'UNPROVEN';
    else
      return 'UNPROVEN';
  end case;
end;
$function$;

-- lf_profile_update_effective_route_v1 MD5 8afd9e817801dd154da755b170734e02
CREATE OR REPLACE FUNCTION public.lf_profile_update_effective_route_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
    e public.lf_operation_execution%rowtype;
    frozen jsonb;
    routes jsonb;
    prefix jsonb;
    update_steps jsonb;
    no_change_steps jsonb;
    decision_row public.lf_operation_execution_steps%rowtype;
    selected jsonb;
    outcome text;
BEGIN
    SELECT * INTO e
      FROM public.lf_operation_execution
     WHERE execution_id = p_execution_id;
    IF NOT FOUND OR e.operation_code <> 'ACTUALIZACION_PERFIL_LF' THEN
        RETURN jsonb_build_object('outcome','BLOCKED','code','PROFILE_UPDATE_EXECUTION_UNRESOLVED');
    END IF;
    frozen := e.manifest#>'{operation_policy_snapshots,PASS_POLICY,policy_payload,required_steps}';
    IF frozen IS NULL THEN
        RETURN jsonb_build_object('outcome','LEGACY_NO_SNAPSHOT','effective_steps',null);
    END IF;
    IF coalesce(jsonb_typeof(frozen),'') <> 'array' THEN
        RETURN jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID');
    END IF;
    IF jsonb_array_length(frozen)=0
       OR EXISTS (
         SELECT 1 FROM jsonb_array_elements(frozen) a
          WHERE jsonb_typeof(a.value) <> 'string'
       )
       OR (SELECT count(*) FROM jsonb_array_elements_text(frozen))
           <> (SELECT count(DISTINCT value) FROM jsonb_array_elements_text(frozen) a(value))
       OR EXISTS (
         SELECT 1 FROM jsonb_array_elements_text(frozen) a(value)
          WHERE NULLIF(btrim(a.value),'') IS NULL
             OR NOT EXISTS (
                SELECT 1 FROM public.lf_operation_steps s
                 WHERE s.operation_code=e.operation_code AND s.step_id=a.value
                   AND s.required AND s.active
             )
       )
    THEN RETURN jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID'); END IF;

    routes := e.manifest#>'{operation_policy_snapshots,PASS_POLICY,policy_payload,required_steps_by_outcome}';
    IF routes IS NULL THEN
        RETURN jsonb_build_object('outcome','LEGACY_FROZEN','effective_steps',frozen);
    END IF;
    prefix := e.manifest#>'{operation_policy_snapshots,PASS_POLICY,policy_payload,required_steps_before_decision}';
    update_steps := routes->'UPDATE';
    no_change_steps := routes->'NO_CHANGE';
    -- Type-check before array operations: malformed JSON must fail closed,
    -- never yield a successful or ambiguous NULL boolean.
    IF coalesce(jsonb_typeof(routes),'') <> 'object'
       OR coalesce(jsonb_typeof(prefix),'') <> 'array'
       OR coalesce(jsonb_typeof(update_steps),'') <> 'array'
       OR coalesce(jsonb_typeof(no_change_steps),'') <> 'array'
    THEN
        RETURN jsonb_build_object('outcome','BLOCKED','code','PROFILE_EVOLUTION_FROZEN_ROUTES_INVALID');
    END IF;
    IF update_steps <> frozen
       OR jsonb_array_length(prefix) <> 6
       OR jsonb_array_length(no_change_steps) < 6
       OR prefix <> (
            SELECT jsonb_agg(value ORDER BY ordinality)
              FROM jsonb_array_elements(update_steps) WITH ORDINALITY a(value,ordinality)
             WHERE ordinality <= 6
       )
       OR prefix <> (
            SELECT jsonb_agg(value ORDER BY ordinality)
              FROM jsonb_array_elements(no_change_steps) WITH ORDINALITY a(value,ordinality)
             WHERE ordinality <= 6
       )
       OR prefix->>4 <> 'method_selection'
       OR prefix->>5 <> 'evolution_decision'
       OR (SELECT count(*) FROM jsonb_array_elements_text(no_change_steps))
          <> (SELECT count(DISTINCT a.value) FROM jsonb_array_elements_text(no_change_steps) a(value))
       OR EXISTS (
         SELECT 1 FROM jsonb_array_elements(no_change_steps) a(value)
         WHERE jsonb_typeof(a.value) <> 'string'
       )
       -- NO_CHANGE must be the same ordered subsequence of frozen UPDATE;
       -- never let the recorder and cursor interpret different step orders.
       OR no_change_steps IS DISTINCT FROM (
            SELECT jsonb_agg(a.value ORDER BY a.ordinality)
              FROM jsonb_array_elements_text(update_steps)
                   WITH ORDINALITY a(value,ordinality)
             WHERE no_change_steps ? a.value
       )
       OR no_change_steps ? 'github_write'
       OR no_change_steps ? 'github_readback'
       OR no_change_steps ? 'pre_write_execution_binding_gate'
       OR no_change_steps ? 'post_merge_reconcile'
       OR NOT (no_change_steps ?& ARRAY['deterministic_validation','semantic_judge','close','report_output'])
       OR NOT (update_steps ?& ARRAY['change_scope','regression_plan','pre_write_execution_binding_gate',
                                      'github_write','github_readback','deterministic_validation',
                                      'semantic_judge','regression_after','post_merge_reconcile','close','report_output'])
       OR EXISTS (
         SELECT 1 FROM jsonb_array_elements_text(no_change_steps) b(value)
          WHERE NOT EXISTS (
            SELECT 1 FROM jsonb_array_elements_text(frozen) f(value)
             WHERE f.value=b.value
          )
       )
    THEN
        RETURN jsonb_build_object('outcome','BLOCKED','code','PROFILE_EVOLUTION_FROZEN_ROUTES_INVALID');
    END IF;

    SELECT * INTO decision_row
      FROM public.lf_operation_execution_steps
     WHERE execution_id=p_execution_id AND step_id='evolution_decision';
    IF NOT FOUND OR decision_row.status IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE' THEN
        RETURN jsonb_build_object('outcome','AWAITING_EVOLUTION_DECISION','effective_steps',prefix);
    END IF;
    IF decision_row.evidence_payload->>'recorded_by_rpc' IS DISTINCT FROM 'lf_record_profile_operation_step_v1'
       OR decision_row.evidence_payload->>'mini_judge_result' IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE' THEN
        RETURN jsonb_build_object('outcome','BLOCKED','code','EVOLUTION_DECISION_UNVERIFIED_RECORDER');
    END IF;
    outcome := decision_row.evidence_payload->>'decision';
    IF outcome NOT IN ('UPDATE','NO_CHANGE') OR outcome IS NULL THEN
        RETURN jsonb_build_object('outcome','BLOCKED','code','EVOLUTION_DECISION_NOT_ADMITTED');
    END IF;
    IF (outcome='NO_CHANGE' AND decision_row.evidence_payload->>'evolution_mode' IS DISTINCT FROM 'NO_CHANGE')
       OR (outcome='UPDATE' AND (
         decision_row.evidence_payload->>'evolution_mode' IS NULL
         OR decision_row.evidence_payload->>'evolution_mode' NOT IN
              ('PATCH','SPECIALIZE','ADAPT','REARCHITECT','OPTIMIZE')
       ))
    THEN RETURN jsonb_build_object('outcome','BLOCKED','code','EVOLUTION_DECISION_MODE_MISMATCH'); END IF;
    selected := routes->outcome;
    RETURN jsonb_build_object('outcome',outcome,'effective_steps',selected);
END;
$function$;

-- lf_profile_update_verified_receipt_v1 MD5 afaee8a72c8d8e35360ba685487600d6
CREATE OR REPLACE FUNCTION public.lf_profile_update_verified_receipt_v1(p_subject_type text, p_subject_ref text, p_receipt_id text, p_subject_sha256 text, p_source_head_sha text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE
    v_id uuid;
BEGIN
    IF p_subject_type NOT IN ('PROFILE_ASSESSMENT', 'METHOD_QUALIFICATION')
       OR NULLIF(btrim(p_subject_ref), '') IS NULL
       OR p_receipt_id IS NULL
       OR p_receipt_id !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
       OR p_subject_sha256 IS NULL
       OR p_subject_sha256 !~ '^[0-9a-f]{64}$'
       OR p_source_head_sha IS NULL
       OR p_source_head_sha !~ '^[0-9a-f]{40}$'
    THEN RETURN false; END IF;
    v_id := p_receipt_id::uuid;

    RETURN EXISTS (
        SELECT 1
          FROM private.lf_evidence_ledger_v1 l
          JOIN private.lf_evidence_resolver_registry_v1 rr
            ON rr.resolver_id=l.resolver_id
           AND rr.active IS TRUE
           AND rr.trust_level='TRUSTED_PROVIDER_BOUND'
           AND rr.provider=l.provider
           AND rr.verification_method=l.verification_method
         WHERE l.receipt_id = v_id
           AND l.subject_type = p_subject_type
           AND l.subject_ref = p_subject_ref
           AND l.subject_sha256 = p_subject_sha256
           AND l.source_head_sha = p_source_head_sha
           AND l.verification_state = 'VERIFIED'
           AND l.resolver_id IN ('LF_GITHUB_SOURCE_READBACK_V1','LF_SUPABASE_READBACK_V1')
           AND NULLIF(btrim(l.provider_ref),'') IS NOT NULL
           AND l.receipt_sha256 ~ '^[0-9a-f]{64}$'
           AND l.verified_at IS NOT NULL
    );
END;
$function$;

-- lf_profile_update_evolution_step_guard_v1 MD5 33d6a17bcb424d2cf7fa27b4e90aa45d
CREATE OR REPLACE FUNCTION public.lf_profile_update_evolution_step_guard_v1(p_execution_id text, p_step_id text, p_payload jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  e public.lf_operation_execution%rowtype;
  recorded public.lf_operation_execution_steps%rowtype;
  portfolio jsonb;
  r record;
  m record;
  method_data jsonb;
  slug text;
  decision text;
  mode text;
  v_governed boolean;
  ctx jsonb;
BEGIN
  IF p_step_id NOT IN ('method_selection','evolution_decision') THEN RETURN NULL; END IF;
  SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
  IF NOT FOUND OR e.operation_code<>'ACTUALIZACION_PERFIL_LF'
     OR e.manifest#>'{operation_policy_snapshots,PASS_POLICY,policy_payload,required_steps_by_outcome}' IS NULL
  THEN RETURN 'EVOLUTION_OPERATION_CONTEXT_INVALID'; END IF;
  IF jsonb_typeof(p_payload) <> 'object' THEN RETURN 'EVOLUTION_EVIDENCE_NOT_OBJECT'; END IF;
  v_governed := coalesce(e.manifest->>'router_semantic_receipt_sha256','') <> '';
  slug:=split_part(e.target_path,'/',2);
  IF NULLIF(slug,'') IS NULL OR p_payload->>'profile_slug' IS DISTINCT FROM slug THEN
    RETURN 'EVOLUTION_PROFILE_IDENTITY_MISMATCH';
  END IF;
  IF p_payload->>'source_head_sha' IS DISTINCT FROM coalesce(e.manifest->>'initial_main_revision','')
     OR p_payload->>'source_head_sha' !~ '^[0-9a-f]{40}$'
  THEN RETURN 'EVOLUTION_SOURCE_REVISION_MISMATCH'; END IF;

  IF v_governed THEN
    -- Governed executions: the assessment is the structural measurement of the bound revision, read back from a
    -- GitHub Actions run by run-creacion-perfil-lf. The ledger receipt is not used on this route.
    IF p_step_id='method_selection' THEN
      ctx := p_payload->'server_trust_context';
      IF coalesce(p_payload->'server_trust_context_valid','false'::jsonb) <> 'true'::jsonb
         OR p_payload->>'server_trust_context_source' IS DISTINCT FROM 'run-creacion-perfil-lf'
         OR jsonb_typeof(ctx) <> 'object'
         OR ctx->>'resolver' IS DISTINCT FROM 'GITHUB_ACTIONS_EVOLUTION_PROOF_V1'
         OR ctx->>'mode' IS DISTINCT FROM 'measure'
         OR ctx->>'profile_slug' IS DISTINCT FROM slug
         OR ctx->>'base_sha' IS DISTINCT FROM p_payload->>'source_head_sha'
         OR coalesce(ctx->>'proof_sha256','') !~ '^[0-9a-f]{64}$'
         OR ctx->>'proof_sha256' IS DISTINCT FROM p_payload->>'profile_assessment_sha256'
         OR coalesce(ctx->>'run_id','') = ''
         OR ctx->>'run_id' IS DISTINCT FROM p_payload->>'profile_assessment_receipt_id'
      THEN RETURN 'EVOLUTION_PROFILE_ASSESSMENT_NOT_VERIFIED'; END IF;
    ELSE
      SELECT * INTO recorded FROM public.lf_operation_execution_steps
       WHERE execution_id=p_execution_id AND step_id='method_selection';
      IF NOT FOUND OR recorded.evidence_payload->>'profile_assessment_sha256'
           IS DISTINCT FROM p_payload->>'profile_assessment_sha256'
      THEN RETURN 'EVOLUTION_PROFILE_ASSESSMENT_NOT_VERIFIED'; END IF;
    END IF;
  ELSIF NOT public.lf_profile_update_verified_receipt_v1(
       'PROFILE_ASSESSMENT',slug,
       p_payload->>'profile_assessment_receipt_id',
       p_payload->>'profile_assessment_sha256',
       p_payload->>'source_head_sha'
  ) THEN RETURN 'EVOLUTION_PROFILE_ASSESSMENT_NOT_VERIFIED'; END IF;

  IF p_step_id='method_selection' THEN
    IF p_payload->>'selector_version' IS DISTINCT FROM (
      SELECT version FROM public.lf_capability_current
       WHERE capability_code='CAPABILITY_SELECTOR'
    ) THEN RETURN 'EVOLUTION_SELECTOR_VERSION_STALE'; END IF;
    SELECT v.manifest#>'{contract,qualified_method_portfolio}' INTO portfolio
      FROM public.lf_capability_current c
      JOIN public.lf_capability_version_registry v
        ON v.capability_code=c.capability_code AND v.version=c.version
     WHERE c.capability_code='METHOD_PACK_REGISTRY'
       AND v.release_state='RELEASED';
    IF coalesce(jsonb_typeof(portfolio),'')<>'array'
       OR coalesce(jsonb_typeof(p_payload->'selected_methods'),'')<>'array'
    THEN RETURN 'EVOLUTION_METHOD_PORTFOLIO_INVALID'; END IF;

    IF jsonb_array_length(p_payload->'selected_methods')=0 THEN
      IF p_payload->'no_additional_method_needed' IS DISTINCT FROM 'true'::jsonb
         OR nullif(btrim(p_payload->>'empty_selection_reason'),'') IS NULL
      THEN RETURN 'EVOLUTION_EMPTY_METHOD_UNJUSTIFIED'; END IF;
    ELSE
      IF p_payload->'no_additional_method_needed'='true'::jsonb THEN
        RETURN 'EVOLUTION_METHOD_SELECTION_CONTRADICTORY';
      END IF;
    END IF;
    FOR r IN SELECT value AS item FROM jsonb_array_elements(p_payload->'selected_methods')
    LOOP
      IF jsonb_typeof(r.item)<>'object' OR
         nullif(btrim(r.item->>'method_id'),'') IS NULL OR
         nullif(btrim(r.item->>'exact_version'),'') IS NULL OR
         nullif(btrim(r.item->>'receipt_id'),'') IS NULL
      THEN RETURN 'EVOLUTION_METHOD_RECORD_INVALID'; END IF;
      SELECT elem.value INTO method_data
        FROM jsonb_array_elements(portfolio) AS elem(value)
       WHERE elem.value->>'method_id'=r.item->>'method_id'
         AND elem.value->>'exact_version'=r.item->>'exact_version'
         AND elem.value->>'qualification_state'='QUALIFIED'
       LIMIT 1;
      IF method_data IS NULL THEN RETURN 'EVOLUTION_METHOD_NOT_QUALIFIED'; END IF;
      IF NOT public.lf_profile_update_verified_receipt_v1(
        'METHOD_QUALIFICATION',
        (r.item->>'method_id')||'@'||(r.item->>'exact_version'),
        r.item->>'receipt_id',
        r.item->>'subject_sha256',
        r.item->>'source_head_sha'
      ) THEN RETURN 'EVOLUTION_METHOD_QUALIFICATION_UNVERIFIED'; END IF;
    END LOOP;
    IF p_payload->'method_execution_permitted' IS DISTINCT FROM 'false'::jsonb
    THEN RETURN 'EVOLUTION_SELECTION_ILLEGAL_EXECUTION_PERMISSION'; END IF;
    RETURN NULL;
  END IF;

  SELECT * INTO recorded FROM public.lf_operation_execution_steps
   WHERE execution_id=p_execution_id AND step_id='method_selection';
  IF NOT FOUND OR recorded.status IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE'
     OR recorded.evidence_payload->>'recorded_by_rpc' IS DISTINCT FROM 'lf_record_profile_operation_step_v1'
     OR recorded.evidence_payload->>'mini_judge_result' IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE'
  THEN RETURN 'EVOLUTION_SELECTION_STEP_NOT_CLEAN'; END IF;
  IF recorded.evidence_payload->>'profile_assessment_receipt_id'
     IS DISTINCT FROM p_payload->>'profile_assessment_receipt_id'
  THEN RETURN 'EVOLUTION_DECISION_ASSESSMENT_RECEIPT_MISMATCH'; END IF;
  decision:=p_payload->>'decision';
  mode:=p_payload->>'evolution_mode';
  IF decision='NO_CHANGE' AND mode IS DISTINCT FROM 'NO_CHANGE' THEN
    RETURN 'EVOLUTION_NO_CHANGE_MODE_INVALID';
  ELSIF decision='UPDATE' AND (mode IS NULL OR mode NOT IN ('PATCH','SPECIALIZE','ADAPT','REARCHITECT','OPTIMIZE'))
  THEN RETURN 'EVOLUTION_UPDATE_MODE_INVALID';
  ELSIF decision IS NULL OR decision NOT IN ('NO_CHANGE','UPDATE')
  THEN RETURN 'EVOLUTION_DECISION_NOT_ADMITTED';
  END IF;
  IF nullif(btrim(p_payload->>'decision_evidence_ref'),'') IS NULL THEN
    RETURN 'EVOLUTION_DECISION_EVIDENCE_MISSING';
  END IF;
  IF p_payload->'github_write_permitted' IS DISTINCT FROM 'false'::jsonb THEN
    RETURN 'EVOLUTION_DECISION_CANNOT_AUTHORIZE_WRITE';
  END IF;
  RETURN NULL;
END;
$function$;

-- lf_profile_update_substantive_block_v1 MD5 c3e06a003320e568157dbf93244cd0b4
CREATE OR REPLACE FUNCTION public.lf_profile_update_substantive_block_v1(p_execution_id text, p_step_id text, p_payload jsonb, p_manifest jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_golden boolean := coalesce(p_manifest->>'graduation_contract','') = 'GOLDEN_CAPABLE_V1';
  v_governed boolean := coalesce(p_manifest->>'router_semantic_receipt_sha256','') <> '';
  v_fixture jsonb;
  v_grad jsonb;
  v_receipt jsonb;
  v_readback_head text;
  v_write_commit text;
  v_write jsonb;
  v_bound text;
  v_declared integer;
  v_delivered integer;
begin
  if v_governed and p_step_id in ('github_write','github_readback') then
    if coalesce(p_payload->'server_trust_context_valid','false'::jsonb) <> 'true'::jsonb
       or p_payload->>'server_trust_context_source' <> 'run-creacion-perfil-lf'
       or jsonb_typeof(p_payload->'server_trust_context') <> 'object'
       or p_payload->'server_trust_context'->>'resolver' <> 'GITHUB_PUBLIC_API_EXACT_COMMIT_V1'
       or coalesce(p_payload->'server_trust_context'->>'commit_sha','') !~ '^[0-9a-f]{40}$'
       or (p_step_id = 'github_write' and jsonb_typeof(p_payload->'written_files') is distinct from 'array')
       or (p_step_id = 'github_readback' and jsonb_typeof(p_payload->'readback_files') is distinct from 'array')
    then return 'PROFILE_UPDATE_GITHUB_EVIDENCE_NOT_SERVER_VERIFIED'; end if;
    if p_step_id = 'github_readback' then
      select evidence_payload->'server_trust_context'->>'commit_sha' into v_write_commit
        from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='github_write';
      if v_write_commit is null or p_payload->>'exact_head' is distinct from v_write_commit
         or p_payload->'server_trust_context'->>'commit_sha' is distinct from v_write_commit
      then return 'PROFILE_UPDATE_READBACK_HEAD_NOT_WRITE_COMMIT'; end if;
    end if;
  end if;

  if p_step_id = 'github_write' and coalesce(p_payload->'identity_preserved','false'::jsonb) <> 'true'::jsonb then return 'PROFILE_UPDATE_IDENTITY_NOT_PRESERVED'; end if;
  if p_step_id = 'github_readback' then
    if coalesce(p_payload->'sha_match','false'::jsonb) <> 'true'::jsonb then return 'PROFILE_UPDATE_READBACK_SHA_MISMATCH'; end if;
    if coalesce(p_payload->'identity_preserved','false'::jsonb) <> 'true'::jsonb then return 'PROFILE_UPDATE_READBACK_IDENTITY_MISMATCH'; end if;
  end if;

  if v_governed and p_step_id = 'deterministic_validation' then
    select evidence_payload into v_write from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='github_write';
    if v_write is not null then
      select evidence_payload->>'bound_revision' into v_bound from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='pre_write_execution_binding_gate';
      if coalesce(p_payload->'server_trust_context_valid','false'::jsonb) <> 'true'::jsonb
         or p_payload->>'server_trust_context_source' is distinct from 'run-creacion-perfil-lf'
         or jsonb_typeof(p_payload->'server_trust_context') <> 'object'
         or p_payload->'server_trust_context'->>'resolver' is distinct from 'GITHUB_ACTIONS_EVOLUTION_PROOF_V1'
         or p_payload->'server_trust_context'->>'mode' is distinct from 'compare'
         or v_bound is null or p_payload->'server_trust_context'->>'base_sha' is distinct from v_bound
         or p_payload->'server_trust_context'->>'candidate_sha' is distinct from v_write->'server_trust_context'->>'commit_sha'
         or coalesce(p_payload->'evolution_proof_verified','false'::jsonb) <> 'true'::jsonb
      then return 'PROFILE_UPDATE_EVOLUTION_PROOF_NOT_SERVER_VERIFIED'; end if;
    end if;
  end if;

  if p_step_id = 'deterministic_validation' then
    if public.lf_profile_update_result_class_v1(p_payload->'validator_result') = 'FAIL' then return 'PROFILE_UPDATE_VALIDATOR_RESULT_FAILED'; end if;
    if public.lf_profile_update_result_class_v1(p_payload->'malformed_input_result') = 'FAIL' then return 'PROFILE_UPDATE_MALFORMED_INPUT_GATE_FAILED'; end if;
    if v_golden then
      if public.lf_profile_update_result_class_v1(p_payload->'validator_result') <> 'PASS' then return 'PROFILE_UPDATE_GOLDEN_VALIDATOR_PASS_UNPROVEN'; end if;
      if public.lf_profile_update_result_class_v1(p_payload->'malformed_input_result') <> 'PASS' then return 'PROFILE_UPDATE_GOLDEN_FAIL_CLOSED_PROOF_UNPROVEN'; end if;
      v_fixture := p_payload->'fixture_completeness';
      if jsonb_typeof(v_fixture) <> 'object' or public.lf_profile_update_result_class_v1(v_fixture) <> 'PASS' then return 'PROFILE_UPDATE_GOLDEN_FIXTURE_COMPLETENESS_UNPROVEN'; end if;
      if jsonb_typeof(v_fixture->'missing_cases') <> 'array' or jsonb_array_length(v_fixture->'missing_cases') <> 0 then return 'PROFILE_UPDATE_GOLDEN_FIXTURE_CASES_MISSING'; end if;
      begin
        v_declared := (v_fixture->>'declared_case_count')::integer;
        v_delivered := (v_fixture->>'delivered_fixture_count')::integer;
      exception when others then return 'PROFILE_UPDATE_GOLDEN_FIXTURE_COUNTS_INVALID'; end;
      if v_declared <= 0 or v_declared <> v_delivered then return 'PROFILE_UPDATE_GOLDEN_FIXTURE_COUNTS_MISMATCH'; end if;
    end if;
  end if;

  if p_step_id = 'semantic_judge' then
    if public.lf_profile_update_result_class_v1(p_payload->'semantic_judge_result') = 'FAIL' then return 'PROFILE_UPDATE_SEMANTIC_JUDGE_FAILED'; end if;
    if v_golden then
      if public.lf_profile_update_result_class_v1(p_payload->'semantic_judge_result') <> 'PASS' then return 'PROFILE_UPDATE_GOLDEN_SEMANTIC_PASS_UNPROVEN'; end if;
      if public.lf_profile_update_result_class_v1(p_payload->'independent_semantic_evaluation') <> 'PASS' then return 'PROFILE_UPDATE_GOLDEN_INDEPENDENT_SEMANTIC_UNPROVEN'; end if;
    end if;
  end if;

  if p_step_id = 'regression_after' then
    if public.lf_profile_update_result_class_v1(p_payload->'adversarial_result') = 'FAIL' then return 'PROFILE_UPDATE_ADVERSARIAL_FAILED'; end if;
    if public.lf_profile_update_result_class_v1(p_payload->'holdout_result') = 'FAIL' then return 'PROFILE_UPDATE_HOLDOUT_FAILED'; end if;
    if v_golden then
      if public.lf_profile_update_result_class_v1(p_payload->'adversarial_result') <> 'PASS' then return 'PROFILE_UPDATE_GOLDEN_ADVERSARIAL_PASS_UNPROVEN'; end if;
      if public.lf_profile_update_result_class_v1(p_payload->'holdout_result') <> 'PASS' then return 'PROFILE_UPDATE_GOLDEN_HOLDOUT_PASS_UNPROVEN'; end if;
      v_grad := p_payload->'graduation_evidence';
      if jsonb_typeof(v_grad) <> 'object' then return 'PROFILE_UPDATE_GOLDEN_GRADUATION_EVIDENCE_MISSING'; end if;
      if jsonb_typeof(v_grad->'raw_governed_execution_refs') <> 'array' or jsonb_array_length(v_grad->'raw_governed_execution_refs') = 0 then return 'PROFILE_UPDATE_GOLDEN_RAW_GOVERNED_RUNS_MISSING'; end if;
      if coalesce(v_grad->'adversarial_executed','false'::jsonb) <> 'true'::jsonb then return 'PROFILE_UPDATE_GOLDEN_ADVERSARIAL_NOT_EXECUTED'; end if;
      if coalesce(v_grad->'unseen_holdout_executed','false'::jsonb) <> 'true'::jsonb then return 'PROFILE_UPDATE_GOLDEN_UNSEEN_HOLDOUT_NOT_EXECUTED'; end if;
      if coalesce(v_grad->'independent_semantic_evaluation','false'::jsonb) <> 'true'::jsonb then return 'PROFILE_UPDATE_GOLDEN_INDEPENDENT_EVALUATION_MISSING'; end if;
      if coalesce(v_grad->'no_aggregate_masking','false'::jsonb) <> 'true'::jsonb then return 'PROFILE_UPDATE_GOLDEN_NO_AGGREGATE_MASKING_UNPROVEN'; end if;
    end if;
  end if;

  if p_step_id = 'close' then
    if coalesce(p_payload->'all_required_steps_clean','false'::jsonb) <> 'true'::jsonb then return 'PROFILE_UPDATE_CLOSE_REQUIRED_STEPS_NOT_CLEAN'; end if;
    if coalesce(p_payload->'runtime_unchanged','false'::jsonb) <> 'true'::jsonb then return 'PROFILE_UPDATE_CLOSE_RUNTIME_CHANGED'; end if;
    if coalesce(p_payload->'no_auto_promotion','false'::jsonb) <> 'true'::jsonb then return 'PROFILE_UPDATE_CLOSE_AUTO_PROMOTION_NOT_BLOCKED'; end if;
    if jsonb_typeof(p_payload->'open_blockers') <> 'array' or jsonb_array_length(p_payload->'open_blockers') <> 0 then return 'PROFILE_UPDATE_CLOSE_OPEN_BLOCKERS'; end if;
    if v_golden then
      if coalesce(p_payload->'server_contract_receipt_verified','false'::jsonb) <> 'true'::jsonb then return 'PROFILE_UPDATE_GOLDEN_CONTRACT_RECEIPT_UNVERIFIED'; end if;
      if p_payload->>'graduation_receipt_source' <> 'run-creacion-perfil-lf' then return 'PROFILE_UPDATE_GOLDEN_RECEIPT_SOURCE_INVALID'; end if;
      v_receipt := p_payload->'server_contract_receipt';
      if jsonb_typeof(v_receipt) <> 'object' then return 'PROFILE_UPDATE_GOLDEN_CONTRACT_RECEIPT_MISSING'; end if;
      if v_receipt->>'receipt_type' <> 'LF_OPERATION_CONTRACT_RECEIPT' then return 'PROFILE_UPDATE_GOLDEN_RECEIPT_TYPE_INVALID'; end if;
      if v_receipt->>'operation_code' <> 'ACTUALIZACION_PERFIL_LF' then return 'PROFILE_UPDATE_GOLDEN_RECEIPT_OPERATION_MISMATCH'; end if;
      if v_receipt->>'execution_id' <> p_execution_id then return 'PROFILE_UPDATE_GOLDEN_RECEIPT_EXECUTION_MISMATCH'; end if;
      if public.lf_profile_update_result_class_v1(to_jsonb(v_receipt->>'result')) <> 'PASS' then return 'PROFILE_UPDATE_GOLDEN_RECEIPT_RESULT_NOT_PASS'; end if;
      if coalesce(v_receipt->'all_required_steps_pass','false'::jsonb) <> 'true'::jsonb then return 'PROFILE_UPDATE_GOLDEN_RECEIPT_STEPS_NOT_PASS'; end if;
      if jsonb_typeof(v_receipt->'blocking_codes') <> 'array' or jsonb_array_length(v_receipt->'blocking_codes') <> 0 then return 'PROFILE_UPDATE_GOLDEN_RECEIPT_BLOCKERS_PRESENT'; end if;
      select evidence_payload->>'exact_head' into v_readback_head from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='github_readback';
      if v_readback_head is null or v_readback_head !~ '^[0-9a-f]{40}$' or v_receipt->>'exact_head' <> v_readback_head then return 'PROFILE_UPDATE_GOLDEN_RECEIPT_HEAD_MISMATCH'; end if;
    end if;
  end if;

  if p_step_id = 'report_output' and (jsonb_typeof(p_payload->'open_blockers') <> 'array' or jsonb_array_length(p_payload->'open_blockers') <> 0) then return 'PROFILE_UPDATE_REPORT_OPEN_BLOCKERS'; end if;
  return null;
end;
$function$;

-- lf_record_profile_operation_step_v1 MD5 2f66b2beabca36ebd2e1b804675d9d49
CREATE OR REPLACE FUNCTION public.lf_record_profile_operation_step_v1(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_execution public.lf_operation_execution%rowtype;
  v_step public.lf_operation_steps%rowtype;
  v_contract public.lf_operation_step_contracts%rowtype;
  v_binding public.lf_operation_step_judge_bindings%rowtype;
  v_existing public.lf_operation_execution_steps%rowtype;
  v_key text;
  v_missing_keys text[] := array[]::text[];
  v_prior_missing integer := 0;
  v_prior_bad integer := 0;
  v_required_not_clean integer := 0;
  v_blocking_codes jsonb := '[]'::jsonb;
  v_payload jsonb;
  v_attempt_history jsonb := '[]'::jsonb;
  v_existing_retryable boolean := false;
  v_block_code text;
  v_block_details jsonb := '{}'::jsonb;
  v_snapshot_steps jsonb;
  v_snapshot_applies boolean := false;
  v_trust jsonb;
  v_route_resolution jsonb;
  v_has_evolved_route boolean := false;
  v_descriptor_asset_meta jsonb;
  v_descriptor_asset_raw jsonb;
  v_descriptor_expected text;
begin
  if p_execution_id is null or btrim(p_execution_id) = '' or p_step_id is null or btrim(p_step_id) = '' then return jsonb_build_object('outcome','BLOCKED','code','STEP_IDENTITY_MISSING','durable',false); end if;
  if p_step_id = 'init_execution' then return jsonb_build_object('outcome','BLOCKED','code','INIT_STEP_IMMUTABLE','durable',false); end if;
  if p_evidence_payload is null or jsonb_typeof(p_evidence_payload) <> 'object' then return jsonb_build_object('outcome','BLOCKED','code','EVIDENCE_PAYLOAD_INVALID','durable',false); end if;
  select * into v_execution from public.lf_operation_execution where execution_id = p_execution_id for update;
  if not found or v_execution.target_type <> 'PERFIL' or v_execution.operation_code not in ('CREACION_PERFIL_LF','ACTUALIZACION_PERFIL_LF') then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_IDENTITY_INVALID','durable',false); end if;
  if v_execution.status <> 'IN_PROGRESS' then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status,'durable',false); end if;

  -- Resolve immutable PASS_POLICY requirements from execution, not today's catalog.
  -- Absent snapshots retain the original current-catalog enforcement.
  v_snapshot_steps:=v_execution.manifest#>'{operation_policy_snapshots,PASS_POLICY,policy_payload,required_steps}';
  IF v_snapshot_steps IS NOT NULL THEN
    IF jsonb_typeof(v_snapshot_steps)<>'array'
       OR jsonb_array_length(v_snapshot_steps)=0
       OR EXISTS (SELECT 1 FROM jsonb_array_elements(v_snapshot_steps) x WHERE jsonb_typeof(x.value)<>'string')
       OR (SELECT count(*) FROM jsonb_array_elements_text(v_snapshot_steps))
          <> (SELECT count(DISTINCT value) FROM jsonb_array_elements_text(v_snapshot_steps) t(value))
       OR EXISTS (
          SELECT 1 FROM jsonb_array_elements_text(v_snapshot_steps) t(value)
          WHERE nullif(btrim(t.value),'') IS NULL
             OR NOT EXISTS (
                SELECT 1 FROM public.lf_operation_steps st
                WHERE st.operation_code=v_execution.operation_code
                  AND st.step_id=t.value AND st.required AND st.active
             )
       ) THEN
      RETURN jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID','durable',false);
    END IF;
    v_snapshot_applies:=true;
  END IF;

  -- PE10_C6: no effect on historical v0.1 executions. Route authority is
  -- the immutable policy snapshot attached to THIS execution.
  v_has_evolved_route := v_execution.operation_code='ACTUALIZACION_PERFIL_LF'
    and v_execution.manifest#>'{operation_policy_snapshots,PASS_POLICY,policy_payload,required_steps_by_outcome}' IS NOT NULL;
  IF v_has_evolved_route THEN
    v_route_resolution := public.lf_profile_update_effective_route_v1(p_execution_id);
    IF v_route_resolution->>'outcome' NOT IN ('AWAITING_EVOLUTION_DECISION','UPDATE','NO_CHANGE')
      OR coalesce(jsonb_typeof(v_route_resolution->'effective_steps'),'')<>'array'
      OR jsonb_array_length(v_route_resolution->'effective_steps')=0
    THEN RETURN jsonb_build_object('outcome','BLOCKED','code','PROFILE_UPDATE_EVOLUTION_ROUTE_UNRESOLVED','durable',false,'route',v_route_resolution); END IF;
    v_snapshot_steps := v_route_resolution->'effective_steps';
    v_snapshot_applies := true;
    IF NOT (v_snapshot_steps ? p_step_id) THEN
      RETURN jsonb_build_object('outcome','BLOCKED','code','PROFILE_UPDATE_STEP_NOT_ON_FROZEN_ROUTE','durable',false,'step_id',p_step_id);
    END IF;
  END IF;

  -- Source UPDATE terminality is verified by the server, including clean replay.
  -- No new step, no global catalog gate and no runtime promotion.
  IF v_has_evolved_route AND v_route_resolution->>'outcome'='UPDATE'
     AND v_snapshot_steps ? 'post_merge_reconcile'
     AND p_step_id IN ('close','report_output') THEN
    SELECT a.metadata, a.raw_payload INTO v_descriptor_asset_meta,v_descriptor_asset_raw
    FROM public.lf_activos a WHERE a.codigo_activo=v_execution.target_code
      AND a.tipo_activo='PERFIL' AND a.archived_at IS NULL FOR SHARE;
    IF NOT FOUND THEN
      RETURN jsonb_build_object('outcome','BLOCKED','code','PROFILE_UPDATE_DESCRIPTOR_ASSET_MISSING','durable',false,'retryable',true);
    END IF;
    IF nullif(v_descriptor_asset_meta->>'canonical_profile_key','') IS NOT NULL THEN
      SELECT es.evidence_payload->>'entrypoint_sha' INTO v_descriptor_expected
      FROM public.lf_operation_execution_steps es
      JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=v_execution.operation_code
       AND b.step_id=es.step_id AND b.status='ACTIVE_ENFORCEMENT' AND b.clean_result_value=es.status
      WHERE es.execution_id=p_execution_id AND es.step_id='post_merge_reconcile';
      IF coalesce(v_descriptor_expected,'') !~ '^[0-9a-f]{40}$'
         OR v_descriptor_asset_meta->>'entrypoint_sha' IS DISTINCT FROM v_descriptor_expected
         OR v_descriptor_asset_raw->>'skill_sha' IS DISTINCT FROM v_descriptor_expected
         OR v_descriptor_asset_meta->>'last_update_execution_id' IS DISTINCT FROM p_execution_id THEN
        RETURN jsonb_build_object('outcome','BLOCKED','code','PROFILE_UPDATE_DESCRIPTOR_SOURCE_NOT_RECONCILED','durable',false,'retryable',true,'next_action','RECONCILE_EXACT_CURRENT_SOURCE');
      END IF;
      PERFORM 1 FROM public.lf_profile_selection_registry_v1 r
      WHERE r.profile_code=v_execution.target_code
        AND r.canonical_profile_key=v_descriptor_asset_meta->>'canonical_profile_key'
        AND r.descriptor_status='CURRENT' AND r.source_kind='GITHUB_SKILL'
        AND r.source_revision=v_descriptor_expected
        AND split_part(r.source_ref,'@',1)='github://'||v_execution.target_repo
        AND split_part(split_part(r.source_ref,'@',2),'/',1) ~ '^[0-9a-f]{40}$'
        AND substring(split_part(r.source_ref,'@',2) from 42)=v_descriptor_asset_meta->>'repo_path'||'/SKILL.md'
        AND jsonb_typeof(r.descriptor)='object'
        AND nullif(btrim(r.descriptor->>'description'),'') IS NOT NULL
        AND jsonb_typeof(r.descriptor->'selection_evidence')='array'
      FOR SHARE;
      IF NOT FOUND THEN
        RETURN jsonb_build_object('outcome','BLOCKED','code','PROFILE_UPDATE_DESCRIPTOR_RESYNC_REQUIRED','durable',false,'retryable',true,'profile_code',v_execution.target_code,'expected_source_revision',v_descriptor_expected,'next_action','RESYNC_DESCRIPTOR_VIA_EXISTING_MERGE_TRAIN');
      END IF;
    END IF;
  END IF;

  select * into v_step from public.lf_operation_steps where operation_code=v_execution.operation_code and step_id=p_step_id and active is true;
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_NOT_ACTIVE','durable',false); end if;
  select * into v_contract from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and status=case when v_execution.operation_code='ACTUALIZACION_PERFIL_LF' then 'ACTIVE_ENFORCEMENT' else 'ACTIVE' end;
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_CONTRACT_MISSING','durable',false); end if;
  select * into v_binding from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and status='ACTIVE_ENFORCEMENT';
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_BINDING_MISSING','durable',false); end if;
  select * into v_existing from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id=p_step_id;
  if found then
    if v_existing.status=v_binding.clean_result_value and v_existing.evidence_ref=p_evidence_ref and v_existing.evidence_payload @> p_evidence_payload then
      if v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='report_output' then
        select count(*) into v_required_not_clean
        from public.lf_operation_steps s
        left join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_id=s.step_id
        left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_id=s.step_id and b.status='ACTIVE_ENFORCEMENT'
        where s.operation_code=v_execution.operation_code and s.required is true and s.active is true and (not v_snapshot_applies or exists (select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id) where frozen.step_id=s.step_id))
          and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);
        if v_required_not_clean>0 then return jsonb_build_object('outcome','BLOCKED','code','PROFILE_UPDATE_COMPLETION_NOT_CLEAN','required_not_clean',v_required_not_clean,'durable',false); end if;
        update public.lf_operation_execution
        set status='COMPLETED',
            completed_at=coalesce(completed_at,now()),
            manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('operation_closed',true,'next_gate',coalesce(p_evidence_payload->'next_gate',manifest->'next_gate')),
            updated_by_execution_id=p_actor_execution_id,
            updated_at=now()
        where execution_id=p_execution_id and status='IN_PROGRESS';
      end if;
      return jsonb_build_object('outcome','STEP_RECORDED','replay',true,'step_id',p_step_id,'status',v_existing.status,'execution_status',case when v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='report_output' then 'COMPLETED' else v_execution.status end);
    end if;
    if v_existing.status in (v_binding.blocked_result_value,v_binding.return_result_value) then v_existing_retryable:=true; if jsonb_typeof(v_existing.evidence_payload->'attempt_history')='array' then v_attempt_history:=v_existing.evidence_payload->'attempt_history'; end if; else return jsonb_build_object('outcome','BLOCKED','code','STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE','status',v_existing.status,'durable',true); end if;
  end if;
  select count(*) into v_prior_missing from public.lf_operation_steps s where s.operation_code=v_execution.operation_code and s.required is true and s.active is true and (not v_snapshot_applies or exists (select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id) where frozen.step_id=s.step_id)) and coalesce(s.execution_order,0)<coalesce(v_step.execution_order,0) and not exists(select 1 from public.lf_operation_execution_steps es where es.execution_id=p_execution_id and es.step_id=s.step_id);
  select count(*) into v_prior_bad from public.lf_operation_steps s join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_id=s.step_id left join public.lf_operation_step_judge_bindings pb on pb.operation_code=s.operation_code and pb.step_id=s.step_id and pb.status='ACTIVE_ENFORCEMENT' where s.operation_code=v_execution.operation_code and s.required is true and s.active is true and (not v_snapshot_applies or exists (select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id) where frozen.step_id=s.step_id)) and coalesce(s.execution_order,0)<coalesce(v_step.execution_order,0) and (pb.clean_result_value is null or es.status<>pb.clean_result_value);
  if v_prior_missing>0 or v_prior_bad>0 then v_block_code:='PRIOR_REQUIRED_STEP_NOT_CLEAN'; v_block_details:=jsonb_build_object('prior_missing',v_prior_missing,'prior_bad',v_prior_bad); end if;
  if v_block_code is null then for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop if not (p_evidence_payload ? v_key) or p_evidence_payload->v_key is null or p_evidence_payload->v_key='null'::jsonb or (jsonb_typeof(p_evidence_payload->v_key)='string' and btrim(p_evidence_payload->>v_key)='') then v_missing_keys:=array_append(v_missing_keys,v_key); end if; end loop; if cardinality(v_missing_keys)>0 then v_block_code:='REQUIRED_EVIDENCE_MISSING'; v_block_details:=jsonb_build_object('missing_keys',to_jsonb(v_missing_keys)); end if; end if;
  if v_block_code is null and p_evidence_payload ? 'blocking_codes' then if jsonb_typeof(p_evidence_payload->'blocking_codes')<>'array' then v_block_code:='BLOCKING_CODES_INVALID'; else v_blocking_codes:=p_evidence_payload->'blocking_codes'; if jsonb_array_length(v_blocking_codes)>0 then v_block_code:=coalesce(v_contract.blocking_code,'STEP_BLOCKED'); v_block_details:=jsonb_build_object('caller_blocking_codes',v_blocking_codes); end if; end if; end if;
  if v_block_code is null and v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='pre_write_execution_binding_gate' then
    v_trust:=p_evidence_payload->'server_trust_context';
    if coalesce(p_evidence_payload->'server_trust_context_valid','false'::jsonb) <> 'true'::jsonb or p_evidence_payload->>'server_trust_context_source'<>'run-creacion-perfil-lf' or jsonb_typeof(v_trust)<>'object' or v_trust->>'resolver'<>'GITHUB_PUBLIC_API_EXACT_REF_V1' or v_trust->>'repository'<>coalesce(v_execution.target_repo,'') or v_trust->>'ref'<>'main' or v_trust->>'target_path'<>coalesce(v_execution.target_path,'') or v_trust->>'bound_revision'<>p_evidence_payload->>'bound_revision' or v_trust->>'continuity_state' not in ('CURRENT_BOUND','STALE_REBOUND_CURRENT') or (v_trust->>'revision_sha') !~ '^[0-9a-f]{40}$' or (v_trust->>'target_blob_sha') !~ '^[0-9a-f]{40}$' or (v_trust->>'baseline_revision') !~ '^[0-9a-f]{40}$' then v_block_code:='PROFILE_UPDATE_SERVER_TRUST_CONTEXT_NOT_MATERIALIZED'; v_block_details:=jsonb_build_object('reason','Validated server-derived trust context required'); end if;
  end if;
  IF v_block_code IS NULL AND v_has_evolved_route
    AND p_step_id IN ('method_selection','evolution_decision') THEN
    v_block_code := public.lf_profile_update_evolution_step_guard_v1(
      p_execution_id,p_step_id,p_evidence_payload);
    IF v_block_code IS NOT NULL THEN
      v_block_details:=jsonb_build_object('reason','Verified evolution step evidence required; caller assertions alone do not grant authority');
    END IF;
  END IF;
  if v_block_code is null and v_execution.operation_code='ACTUALIZACION_PERFIL_LF' then
    v_block_code:=public.lf_profile_update_substantive_block_v1(p_execution_id,p_step_id,p_evidence_payload,v_execution.manifest);
    if v_block_code is not null then v_block_details:=jsonb_build_object('reason','Substantive Profile update/graduation evidence did not satisfy fail-closed contract','graduation_contract',v_execution.manifest->>'graduation_contract'); end if;
  end if;
  if v_block_code is not null then
    v_payload:=p_evidence_payload; for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop if not (v_payload ? v_key) then v_payload:=v_payload||jsonb_build_object(v_key,null); end if; end loop;
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','BLOCKED','code',v_block_code,'evidence_ref',p_evidence_ref,'details',v_block_details));
    v_payload:=v_payload||jsonb_build_object('step_result',v_binding.blocked_result_value,'blocking_findings',jsonb_build_array(v_block_code),'blocking_codes',jsonb_build_array(v_block_code),'return_to_worker_reasons','[]'::jsonb,'assertions_checked',coalesce(v_payload->'assertions_checked','[]'::jsonb),'hard_fails_checked',coalesce(v_payload->'hard_fails_checked','[]'::jsonb),'blocked_by_recorder',true,'blocked_reason_code',v_block_code,'blocked_details',v_block_details,'attempt_history',v_attempt_history,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_binding.blocked_result_value,'recorded_by_rpc','lf_record_profile_operation_step_v1');
    if v_existing_retryable then update public.lf_operation_execution_steps set status=v_binding.blocked_result_value,evidence_ref=p_evidence_ref,evidence_payload=v_payload,notes='Blocked attempt persisted transactionally; retry remains allowed on same row.' where execution_id=p_execution_id and step_id=p_step_id; else insert into public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id) values(p_execution_id,v_step.step_order,p_step_id,v_binding.blocked_result_value,p_evidence_ref,v_payload,'Blocked attempt persisted transactionally by common governed Profile operation recorder.',p_actor_execution_id); end if;
    return jsonb_build_object('outcome','BLOCKED','code',v_block_code,'durable',true,'execution_id',p_execution_id,'operation_code',v_execution.operation_code,'step_id',p_step_id,'status',v_binding.blocked_result_value,'retryable',true,'attempt_count',jsonb_array_length(v_attempt_history))||v_block_details;
  end if;
  v_payload:=p_evidence_payload||jsonb_build_object('step_result',v_binding.clean_result_value,'blocking_codes','[]'::jsonb,'blocking_findings','[]'::jsonb,'return_to_worker_reasons','[]'::jsonb,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_binding.clean_result_value,'recorded_by_rpc','lf_record_profile_operation_step_v1','attempt_history',v_attempt_history);
  if v_existing_retryable then update public.lf_operation_execution_steps set status=v_binding.clean_result_value,evidence_ref=p_evidence_ref,evidence_payload=v_payload,notes='Clean retry accepted transactionally; prior blocked attempts preserved in attempt_history.' where execution_id=p_execution_id and step_id=p_step_id; else insert into public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id) values(p_execution_id,v_step.step_order,p_step_id,v_binding.clean_result_value,p_evidence_ref,v_payload,'Recorded transactionally by common governed Profile operation recorder.',p_actor_execution_id); end if;
  if v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='report_output' then
    select count(*) into v_required_not_clean
    from public.lf_operation_steps s
    left join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_id=s.step_id
    left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_id=s.step_id and b.status='ACTIVE_ENFORCEMENT'
    where s.operation_code=v_execution.operation_code and s.required is true and s.active is true and (not v_snapshot_applies or exists (select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id) where frozen.step_id=s.step_id))
      and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);
    if v_required_not_clean>0 then raise exception 'PROFILE_UPDATE_COMPLETION_NOT_CLEAN execution=% required_not_clean=%',p_execution_id,v_required_not_clean; end if;
    update public.lf_operation_execution
    set status='COMPLETED',
        completed_at=coalesce(completed_at,now()),
        manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('operation_closed',true,'next_gate',coalesce(p_evidence_payload->'next_gate',manifest->'next_gate')),
        updated_by_execution_id=p_actor_execution_id,
        updated_at=now()
    where execution_id=p_execution_id and status='IN_PROGRESS';
  end if;

  -- Use the already validated frozen route for the successful step receipt.
  -- The decision is persisted above, so resolve its conditional route only now.
  IF v_execution.operation_code='ACTUALIZACION_PERFIL_LF' AND v_snapshot_applies THEN
    IF v_has_evolved_route AND p_step_id='evolution_decision' THEN
      v_route_resolution := public.lf_profile_update_effective_route_v1(p_execution_id);
      IF v_route_resolution->>'outcome' NOT IN ('UPDATE','NO_CHANGE')
         OR coalesce(jsonb_typeof(v_route_resolution->'effective_steps'),'')<>'array' THEN
        RAISE EXCEPTION 'PROFILE_UPDATE_NEXT_ROUTE_UNRESOLVED';
      END IF;
      v_snapshot_steps := v_route_resolution->'effective_steps';
    END IF;
    -- This also preserves frozen legacy sequences and the NO_CHANGE close path.
    SELECT following.value INTO v_contract.next_if_pass
      FROM jsonb_array_elements_text(v_snapshot_steps) WITH ORDINALITY AS current_step(value,ord)
      LEFT JOIN jsonb_array_elements_text(v_snapshot_steps) WITH ORDINALITY AS following(value,ord)
        ON following.ord=current_step.ord+1
      WHERE current_step.value=p_step_id;
  END IF;
  return jsonb_build_object('outcome','STEP_RECORDED','replay',false,'execution_id',p_execution_id,'operation_code',v_execution.operation_code,'step_id',p_step_id,'step_order',v_step.step_order,'execution_order',v_step.execution_order,'status',v_binding.clean_result_value,'execution_status',case when v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='report_output' then 'COMPLETED' else v_execution.status end,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_binding.clean_result_value,'next_gate',v_contract.next_if_pass,'resumed_from_blocked',v_existing_retryable,'prior_attempt_count',jsonb_array_length(v_attempt_history));
end;
$function$;
REVOKE ALL ON FUNCTION public.lf_profile_update_evolution_step_guard_v1(text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_profile_update_evolution_step_guard_v1(text,text,jsonb) TO service_role;
REVOKE ALL ON FUNCTION public.lf_record_profile_operation_step_v1(text,text,text,jsonb,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_record_profile_operation_step_v1(text,text,text,jsonb,text) TO service_role;
\i :migration
DO $$ BEGIN
 IF has_function_privilege('anon','public.lf_profile_update_evolution_step_guard_v1(text,text,jsonb)','EXECUTE')
 OR has_function_privilege('authenticated','public.lf_record_profile_operation_step_v1(text,text,text,jsonb,text)','EXECUTE')
 OR NOT has_function_privilege('service_role','public.lf_profile_update_evolution_step_guard_v1(text,text,jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'ACL_REGRESSION'; END IF;
END $$;
INSERT INTO public.lf_operation_steps VALUES
('ACTUALIZACION_PERFIL_LF','init_execution',0,0,true,true),
('ACTUALIZACION_PERFIL_LF','router',10,10,true,true),
('ACTUALIZACION_PERFIL_LF','profile_resolve',20,20,true,true),
('ACTUALIZACION_PERFIL_LF','baseline_read',30,30,true,true),
('ACTUALIZACION_PERFIL_LF','method_selection',35,35,true,true),
('ACTUALIZACION_PERFIL_LF','evolution_decision',37,37,true,true),
('ACTUALIZACION_PERFIL_LF','change_scope',40,40,true,true),
('ACTUALIZACION_PERFIL_LF','regression_plan',50,50,true,true),
('ACTUALIZACION_PERFIL_LF','pre_write_execution_binding_gate',60,60,true,true),
('ACTUALIZACION_PERFIL_LF','github_write',70,70,true,true),
('ACTUALIZACION_PERFIL_LF','github_readback',80,80,true,true),
('ACTUALIZACION_PERFIL_LF','deterministic_validation',90,90,true,true),
('ACTUALIZACION_PERFIL_LF','semantic_judge',100,100,true,true),
('ACTUALIZACION_PERFIL_LF','regression_after',110,110,true,true),
('ACTUALIZACION_PERFIL_LF','post_merge_reconcile',115,115,true,true),
('ACTUALIZACION_PERFIL_LF','close',120,120,true,true),
('ACTUALIZACION_PERFIL_LF','report_output',130,130,true,true);
INSERT INTO public.lf_operation_step_contracts SELECT operation_code,step_id,step_order,'ACTIVE_ENFORCEMENT','BLOCK','NEXT' FROM public.lf_operation_steps;
INSERT INTO public.lf_operation_step_judge_bindings VALUES
('ACTUALIZACION_PERFIL_LF','init_execution',0,'ACTIVE_ENFORCEMENT','JUDGE-ACTUALIZACION-PERFIL-LF-v0.1','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER','["execution_id_created","target_code","target_path"]'),
('ACTUALIZACION_PERFIL_LF','router',10,'ACTIVE_ENFORCEMENT','JUDGE-ACTUALIZACION-PERFIL-LF-v0.1','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER','["router_read","action"]'),
('ACTUALIZACION_PERFIL_LF','profile_resolve',20,'ACTIVE_ENFORCEMENT','JUDGE-ACTUALIZACION-PERFIL-LF-v0.1','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER','["codigo_activo","profile_slug","repo_path","exact_profile_resolved"]'),
('ACTUALIZACION_PERFIL_LF','baseline_read',30,'ACTIVE_ENFORCEMENT','JUDGE-ACTUALIZACION-PERFIL-LF-v0.1','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER','["baseline_revision","baseline_files","before_evidence"]'),
('ACTUALIZACION_PERFIL_LF','method_selection',35,'ACTIVE_ENFORCEMENT','JUDGE-PE10-V02-METHOD-SELECTION','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER','["profile_slug","source_head_sha","profile_assessment_receipt_id","profile_assessment_sha256","selector_version","selected_methods","method_execution_permitted"]'),
('ACTUALIZACION_PERFIL_LF','evolution_decision',37,'ACTIVE_ENFORCEMENT','JUDGE-PE10-V02-EVOLUTION-DECISION','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER','["profile_slug","source_head_sha","profile_assessment_receipt_id","profile_assessment_sha256","decision","evolution_mode","decision_evidence_ref","github_write_permitted"]'),
('ACTUALIZACION_PERFIL_LF','change_scope',40,'ACTIVE_ENFORCEMENT','JUDGE-ACTUALIZACION-PERFIL-LF-v0.1','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER','["defect","root_cause","minimal_patch_scope","preserved_constraints"]'),
('ACTUALIZACION_PERFIL_LF','regression_plan',50,'ACTIVE_ENFORCEMENT','JUDGE-ACTUALIZACION-PERFIL-LF-v0.1','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER','["positive_cases","negative_cases","adversarial_cases","holdout"]'),
('ACTUALIZACION_PERFIL_LF','pre_write_execution_binding_gate',60,'ACTIVE_ENFORCEMENT','JUDGE-ACTUALIZACION-PERFIL-LF-PREWRITE-BINDING-v1','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER','["execution_id","target_code","target_path","write_plan","pre_write_gate_passed","bound_revision","execution_bound_to_target_before_change"]'),
('ACTUALIZACION_PERFIL_LF','github_write',70,'ACTIVE_ENFORCEMENT','JUDGE-ACTUALIZACION-PERFIL-LF-v0.1','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER','["branch","written_files","commit_sha","identity_preserved"]'),
('ACTUALIZACION_PERFIL_LF','github_readback',80,'ACTIVE_ENFORCEMENT','JUDGE-ACTUALIZACION-PERFIL-LF-v0.1','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER','["exact_head","readback_files","sha_match","identity_preserved"]'),
('ACTUALIZACION_PERFIL_LF','deterministic_validation',90,'ACTIVE_ENFORCEMENT','JUDGE-ACTUALIZACION-PERFIL-LF-v0.1','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER','["validator_result","malformed_input_result","negative_regressions"]'),
('ACTUALIZACION_PERFIL_LF','semantic_judge',100,'ACTIVE_ENFORCEMENT','JUDGE-ACTUALIZACION-PERFIL-LF-v0.1','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER','["semantic_judge_result","authority_checks","router_direct_consistency"]'),
('ACTUALIZACION_PERFIL_LF','regression_after',110,'ACTIVE_ENFORCEMENT','JUDGE-ACTUALIZACION-PERFIL-LF-v0.1','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER','["before_after_matrix","adversarial_result","holdout_result"]'),
('ACTUALIZACION_PERFIL_LF','post_merge_reconcile',115,'ACTIVE_ENFORCEMENT','JUDGE-ACTUALIZACION-PERFIL-LF-v0.1','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER','["reconciliation_disposition","merge_sha","entrypoint_sha","manifest_sha","profile_pack_id","runtime_state_before","runtime_state_after","operational_state_preserved","automatic_impact_preserved","next_gate"]'),
('ACTUALIZACION_PERFIL_LF','close',120,'ACTIVE_ENFORCEMENT','JUDGE-ACTUALIZACION-PERFIL-LF-v0.1','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER','["all_required_steps_clean","open_blockers","runtime_unchanged","no_auto_promotion"]'),
('ACTUALIZACION_PERFIL_LF','report_output',130,'ACTIVE_ENFORCEMENT','JUDGE-ACTUALIZACION-PERFIL-LF-v0.1','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER','["result","exact_head","evidence_refs","open_blockers","next_gate"]');
INSERT INTO public.lf_capability_current VALUES ('CAPABILITY_SELECTOR','1.0.0'),('METHOD_PACK_REGISTRY','1.0.0');
INSERT INTO public.lf_capability_version_registry VALUES ('METHOD_PACK_REGISTRY','1.0.0','RELEASED','{"contract":{"qualified_method_portfolio":[]}}');
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest) VALUES
('EXEC-PARENT','EJECUCION_PERFIL_LF','PERFIL','PERFIL-FIXTURE','cristhianlujan/claude-persona-lf-patch','profiles/fixture_profile/SKILL.md','IN_PROGRESS','{"read_only":true,"no_write":true,"promotion_allowed":false,"automatic_impact":false,"governed_repair_write":false,"no_promotion":false,"executor_admission_receipt":{"admitted":true,"profile_code":"PERFIL-FIXTURE"},"router_profile_handoff":{"profile_code":"PERFIL-FIXTURE","request_sha256":"dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd","literal_request":"Extend the profile responsibility in isolated sandbox.","profile_execution_allowed":true,"effect_authority":false,"semantic_request":{"literal_request":"Extend the profile responsibility in isolated sandbox."},"semantic_result":{"decision":"RESOLVED","request_sha256":"dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd","allowed_scope":["PERFIL-FIXTURE"],"excluded_target_refs":[],"semantic_receipt_sha256":"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee"},"router_authorization_receipt":{"schema_version":"LF_ROUTER_PROFILE_AUTHORIZATION_RECEIPT_V1","profile_code":"PERFIL-FIXTURE","request_sha256":"dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd","profile_execution_allowed":true,"effect_authority":false,"gate2_semantic_receipt_sha256":"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee"}}}'),
('EXEC-CHILD','ACTUALIZACION_PERFIL_LF','PERFIL','PERFIL-FIXTURE','cristhianlujan/claude-persona-lf-patch','profiles/fixture_profile/SKILL.md','IN_PROGRESS','{"production_authorized":false,"github_write_executed":false,"initial_main_revision":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","router_semantic_receipt_sha256":"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee","profile_handoff":{"via":"SKILL_INVOKER","source_execution_id":"EXEC-PARENT","skill_run_id":"RUN-FIXTURE"},"operation_policy_snapshots":{"PASS_POLICY":{"policy_payload":{"required_steps":["init_execution","router","profile_resolve","baseline_read","method_selection","evolution_decision","change_scope","regression_plan","pre_write_execution_binding_gate","github_write","github_readback","deterministic_validation","semantic_judge","regression_after","post_merge_reconcile","close","report_output"],"required_steps_before_decision":["init_execution","router","profile_resolve","baseline_read","method_selection","evolution_decision"],"required_steps_by_outcome":{"UPDATE":["init_execution","router","profile_resolve","baseline_read","method_selection","evolution_decision","change_scope","regression_plan","pre_write_execution_binding_gate","github_write","github_readback","deterministic_validation","semantic_judge","regression_after","post_merge_reconcile","close","report_output"],"NO_CHANGE":["init_execution","router","profile_resolve","baseline_read","method_selection","evolution_decision","deterministic_validation","semantic_judge","close","report_output"]}}}}}');
INSERT INTO public.lf_skill_invocation_v1 VALUES ('RUN-FIXTURE','PROFILE_UPDATE_APPLY','EXEC-PARENT','PERFIL-FIXTURE','COMPLETED','EXEC-CHILD');
INSERT INTO public.lf_profile_write_authority_v1 VALUES ('PERFIL-FIXTURE','ACTUALIZACION_PERFIL_LF','ACTIVE',true);
INSERT INTO public.lf_operation_execution_steps(execution_id,step_id,step_order,status,evidence_ref,evidence_payload)
SELECT 'EXEC-CHILD',step_id,step_order,'STEP_PASS_WITH_EVIDENCE','fixture:prior','{}' FROM public.lf_operation_steps WHERE step_order<35;
DO $test$
DECLARE
 sel jsonb := '{"profile_slug":"fixture_profile","source_head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","profile_assessment_receipt_id":"123","profile_assessment_sha256":"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee","selector_version":"1.0.0","selected_methods":[],"method_execution_permitted":false,"no_additional_method_needed":true,"empty_selection_reason":"No additional qualified method.","server_trust_context_valid":true,"server_trust_context_source":"run-creacion-perfil-lf","server_trust_context":{"resolver":"GITHUB_ACTIONS_EVOLUTION_PROOF_V1","mode":"measure","profile_slug":"fixture_profile","base_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","proof_sha256":"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee","run_id":"123"},"proof":{"decision":"NO_UPDATE_REQUIRED","operational":{"status":"UNMEASURED","profile_tree_sha256":"cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"}},"recorded_by_rpc":"lf_record_profile_operation_step_v1","mini_judge_result":"STEP_PASS_WITH_EVIDENCE"}'::jsonb;
 d jsonb := '{"profile_slug":"fixture_profile","source_head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","profile_assessment_receipt_id":"123","profile_assessment_sha256":"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee","decision":"UPDATE","evolution_mode":"ADAPT","decision_evidence_ref":"fixture:review","github_write_permitted":false,"scope_expansion_context":{"resolver":"GITHUB_ACTIONS_EVOLUTION_PROOF_V1","source":"run-creacion-perfil-lf","child_execution_id":"EXEC-CHILD","parent_execution_id":"EXEC-PARENT","skill_run_id":"RUN-FIXTURE","target_code":"PERFIL-FIXTURE","profile_slug":"fixture_profile","base_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","baseline_tree_sha256":"cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc","baseline_receipt_id":"123","baseline_receipt_sha256":"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee","supplemental_run_id":"456","supplemental_proof_sha256":"ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff","trusted_main_sha":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","case_id":"NEW-001","case_sha256":"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee","request_sha256":"dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd","review_kind":"NATIVE_REASONING_NOT_INDEPENDENT_ATTESTATION","write_authorized":false,"semantic_qualification_pending":true,"case_git_blob_sha":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","baseline_profile_git_tree_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},"scope_expansion_proof_run_id":"456","scope_expansion_review":{"case_id":"NEW-001","case_sha256":"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee","request_sha256":"dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd","mode":"GPT_NATIVE_CURRENT_CONTEXT","necessity":"New responsibility is required by the owner.","architecture_fit":"Reuse existing components and controls.","preserved_constraints":["No production effects."],"acceptance_checks":["Actual candidate run and regression."],"source_refs":["router:request:dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd","git:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa:profiles/fixture_profile/SKILL.md","git:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb:skills/profile_creator/operational_cases/fixture_profile/NEW-001.case.json"]},"blocking_codes":[]}'::jsonb;
 plain jsonb := d - 'scope_expansion_context' - 'scope_expansion_proof_run_id' - 'scope_expansion_review';
 r jsonb;
 prior jsonb;
 code text;
BEGIN
 -- A real recorder call for the original selection; server proof is fixture.
 r := public.lf_record_profile_operation_step_v1('EXEC-CHILD','method_selection','fixture:baseline',sel,'EXEC-CHILD');
 IF r->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' THEN RAISE EXCEPTION 'SELECTION_FAILED %',r; END IF;
 SELECT evidence_payload INTO prior FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-CHILD' AND step_id='method_selection';
 -- Unmeasured baseline cannot authorize either ordinary UPDATE or NO_CHANGE.
 code := public.lf_profile_update_evolution_step_guard_v1('EXEC-CHILD','evolution_decision',plain);
 IF code IS DISTINCT FROM 'EVOLUTION_UPDATE_BASIS_UNVERIFIED' THEN RAISE EXCEPTION 'ORDINARY_UPDATE_BAD %',code; END IF;
 code := public.lf_profile_update_evolution_step_guard_v1('EXEC-CHILD','evolution_decision',plain||'{"decision":"NO_CHANGE","evolution_mode":"NO_CHANGE"}');
 IF code IS DISTINCT FROM 'EVOLUTION_NO_CHANGE_EVIDENCE_INCOMPLETE' THEN RAISE EXCEPTION 'NO_CHANGE_BAD %',code; END IF;
 -- Negative server-derived context/authority checks.
 FOR code IN SELECT public.lf_profile_update_evolution_step_guard_v1('EXEC-CHILD','evolution_decision',v)
 FROM (VALUES
   (jsonb_set(d,'{scope_expansion_context,child_execution_id}','"EXEC-OTHER"')),
   (jsonb_set(d,'{scope_expansion_context,baseline_receipt_sha256}',to_jsonb(repeat('9',64)))),
   (jsonb_set(d,'{scope_expansion_context,write_authorized}','true')),
   (jsonb_set(d,'{scope_expansion_context,supplemental_run_id}','"999"'))
 ) x(v)
 LOOP IF code IS DISTINCT FROM 'SCOPE_EXPANSION_DECISION_CONTEXT_INVALID' THEN RAISE EXCEPTION 'CONTEXT_NEGATIVE_FAILED %',code; END IF; END LOOP;
 UPDATE public.lf_profile_write_authority_v1 SET status='INACTIVE';
 r := public.lf_record_profile_operation_step_v1('EXEC-CHILD','evolution_decision','fixture:denied',d,'EXEC-CHILD');
 IF r->>'code' IS DISTINCT FROM 'SCOPE_EXPANSION_SKILL_AUTHORITY_INVALID' THEN RAISE EXCEPTION 'REVOKED_AUTHORITY_FAILED %',r; END IF;
 UPDATE public.lf_profile_write_authority_v1 SET status='ACTIVE';
 UPDATE public.lf_operation_execution SET manifest=jsonb_set(manifest,'{promotion_allowed}','true') WHERE execution_id='EXEC-PARENT';
 code := public.lf_profile_update_evolution_step_guard_v1('EXEC-CHILD','evolution_decision',d);
 IF code IS DISTINCT FROM 'SCOPE_EXPANSION_PARENT_AUTHORITY_INVALID' THEN RAISE EXCEPTION 'PARENT_PROMOTION_FAILED %',code; END IF;
 UPDATE public.lf_operation_execution SET manifest=jsonb_set(manifest,'{promotion_allowed}','false') WHERE execution_id='EXEC-PARENT';
 code := public.lf_profile_update_evolution_step_guard_v1('EXEC-CHILD','evolution_decision',jsonb_set(d,'{scope_expansion_review,necessity}','""'));
 IF code IS DISTINCT FROM 'SCOPE_EXPANSION_REVIEW_INCOMPLETE' THEN RAISE EXCEPTION 'EMPTY_REVIEW_FAILED %',code; END IF;
 -- Existing governed measured update/no-change remain valid.
 UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_set(prior,'{proof,decision}','"UPDATE_REQUIRED"') WHERE execution_id='EXEC-CHILD' AND step_id='method_selection';
 IF public.lf_profile_update_evolution_step_guard_v1('EXEC-CHILD','evolution_decision',plain) IS NOT NULL THEN RAISE EXCEPTION 'MEASURED_UPDATE_REGRESSION'; END IF;
 UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_set(jsonb_set(prior,'{proof,decision}','"NO_UPDATE_REQUIRED"'),'{proof,operational,status}','"MEASURED"') WHERE execution_id='EXEC-CHILD' AND step_id='method_selection';
 IF public.lf_profile_update_evolution_step_guard_v1('EXEC-CHILD','evolution_decision',plain||'{"decision":"NO_CHANGE","evolution_mode":"NO_CHANGE"}') IS NOT NULL THEN RAISE EXCEPTION 'MEASURED_NO_CHANGE_REGRESSION'; END IF;
 UPDATE public.lf_operation_execution_steps SET evidence_payload=prior WHERE execution_id='EXEC-CHILD' AND step_id='method_selection';
 r := public.lf_record_profile_operation_step_v1('EXEC-CHILD','evolution_decision','fixture:scope',d,'EXEC-CHILD');
 IF r->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' OR r->>'next_gate' IS DISTINCT FROM 'change_scope' OR r->>'resumed_from_blocked' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'SCOPE_RETRY_FAILED %',r; END IF;
 IF (SELECT evidence_payload FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-CHILD' AND step_id='method_selection') IS DISTINCT FROM prior THEN RAISE EXCEPTION 'BASELINE_MUTATED'; END IF;
 IF (SELECT manifest->>'github_write_executed' FROM public.lf_operation_execution WHERE execution_id='EXEC-CHILD') IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'WRITE_EFFECT'; END IF;
 r := public.lf_record_profile_operation_step_v1('EXEC-CHILD','github_write','fixture:forbidden','{}','EXEC-CHILD');
 IF r->>'code' IS DISTINCT FROM 'PRIOR_REQUIRED_STEP_NOT_CLEAN' THEN RAISE EXCEPTION 'WRITE_BYPASS %',r; END IF;
 RAISE NOTICE 'LF_PROFILE_UPDATE_SCOPE_EXPANSION_PG17_PASS';
END;
$test$;
ROLLBACK;
