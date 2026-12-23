-- LF_PROFILE_CONTEXT_SOURCE_V1 schema (UTF-8 compact JSON, SHA256 f47adb96ac46202894c6d522eb4ad9927d4150ad18f9cbf33396bc7c69181940):
-- {"type":"object","required":["schema_version","entries"],"properties":{"schema_version":{"const":"LF_PROFILE_CONTEXT_SOURCE_V1"},"entries":{"type":"array","minItems":1,"maxItems":64,"items":{"type":"object","required":["business","target_type","target_hint","subject_ref","scope_mode","context"],"properties":{"business":{"type":"string","minLength":1},"target_type":{"type":"string","minLength":1},"target_hint":{"type":"string","minLength":1},"subject_ref":{"type":"string","minLength":1},"scope_mode":{"enum":["OBJECT","COLLECTION","DISCOVERY"]},"context":{"type":"object"}}}}}}
-- #6967 · typed Product context dispatch and canonical module lookup. Candidate only.
BEGIN;
SET LOCAL lock_timeout='3s';
DO $guard$
BEGIN
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
      WHERE oid='public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb)'::regprocedure)
      IS DISTINCT FROM 'b4f189ab90725f62e35fd54bdfc0f4adf3ada15d358f0db640264cd8f105d59d'
  THEN RAISE EXCEPTION 'PROFILE_CONTEXT_SOURCE_DRIFT' USING HINT='Recover exact current source and requalify candidate.'; END IF;
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
      WHERE oid='private.fn_lf_capability_bind_core_v1(text,text,text,text)'::regprocedure)
      IS DISTINCT FROM 'ca5da204b716557d8fbc92516de1a7803e5d112cd000a809fbc0a0f360d34f5f' THEN RAISE EXCEPTION 'CAPABILITY_BIND_CORE_DRIFT' USING HINT='Recover exact canonical core and replay all legacy decisions.'; END IF;
END $guard$;
-- A private first-use material path. The ordinary capability binder and its legacy/lease
-- guards are unchanged. Only a trusted existing stage producer can call this function.
CREATE FUNCTION private.lf_profile_context_material_authorize_v1(p_execution_id text,p_step_id text,
  p_handoff jsonb,p_query jsonb,p_record jsonb) RETURNS jsonb
 LANGUAGE plpgsql SET search_path TO 'pg_catalog','public','private'
 AS $material$
DECLARE
  e public.lf_operation_execution%rowtype;
  r public.lf_capability_registry%rowtype;
  c public.lf_capability_current%rowtype;
  b public.lf_capability_binding%rowtype;
  v_discovery jsonb;
  v_code text:=p_record->>'capability_code';
  v_steps integer;
  v_match integer;
  v_total integer;
  v_valid jsonb;
  v_manifest jsonb;
BEGIN
  SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR NO KEY UPDATE;
  IF NOT FOUND OR e.status<>'IN_PROGRESS' OR e.operation_code<>'EJECUCION_PERFIL_LF'
     OR e.manifest->'router_profile_handoff' IS DISTINCT FROM p_handoff
     OR NOT (e.manifest @> '{"no_write":true,"read_only":true,"governed_repair_write":false}'::jsonb)
     OR p_handoff->'effect_authority' IS DISTINCT FROM 'false'::jsonb
     OR p_handoff#>'{semantic_request,router_action_binding,channel_effect_authority}' IS DISTINCT FROM 'false'::jsonb
     OR (private.lf_execution_cursor_v1(p_execution_id)->>'next_step') IS DISTINCT FROM p_step_id
     OR p_step_id IS NULL
     OR (e.lease_owner IS NOT NULL AND (e.lease_expires_at IS NULL OR e.lease_expires_at>now())) THEN
    RETURN jsonb_build_object('ready',false,'decision','BLOCK_ACTIVE_STAGE_OR_SCOPE');
  END IF;
  v_valid:=public.lf_router_profile_execution_handoff_validate_v1(p_handoff,p_handoff->>'literal_request',p_handoff->>'profile_code');
  IF (v_valid->>'valid') IS DISTINCT FROM 'true' AND NOT private.lf_existing_profile_read_v1(p_execution_id,p_handoff,v_valid) THEN
    RETURN jsonb_build_object('ready',false,'decision','BLOCK_HANDOFF');
  END IF;
  IF p_query->>'execution_id' IS DISTINCT FROM p_execution_id OR p_query->>'mode' IS DISTINCT FROM 'CURRENT'
     OR p_query#>>'{need,purpose_code}' IS DISTINCT FROM 'HYDRATE_PROFILE_CONTEXT'
     OR p_query#>>'{need,material_type}' IS DISTINCT FROM 'CONTEXT_SOURCE'
     OR p_query#>>'{need,compatibility,schema_code}' IS DISTINCT FROM 'LF_PROFILE_CONTEXT_SOURCE_V1'
     OR p_query#>>'{need,compatibility,schema_sha256}' IS DISTINCT FROM 'f47adb96ac46202894c6d522eb4ad9927d4150ad18f9cbf33396bc7c69181940'
     OR nullif(v_code,'') IS NULL THEN
    RETURN jsonb_build_object('ready',false,'decision','BLOCK_MATERIAL_NEED');
  END IF;
  -- Same lock key as fn_lf_capability_bind_core_v1. No existing binding is replaced.
  PERFORM pg_advisory_xact_lock(hashtextextended(p_execution_id||':'||v_code,0));
  SELECT * INTO b FROM public.lf_capability_binding WHERE execution_id=p_execution_id AND capability_code=v_code;
  IF FOUND THEN RETURN jsonb_build_object('ready',false,'decision','BLOCK_EXISTING_BINDING_USE_PINNED'); END IF;
  SELECT * INTO r FROM public.lf_capability_registry WHERE capability_code=v_code FOR SHARE;
  IF NOT FOUND OR r.status<>'ACTIVE' OR r.entry_guard_required IS DISTINCT FROM false THEN
    RETURN jsonb_build_object('ready',false,'decision','BLOCK_ORCHESTRATOR_ENTRY_GUARD_REQUIRED');
  END IF;
  SELECT * INTO c FROM public.lf_capability_current WHERE capability_code=v_code FOR SHARE;
  IF NOT FOUND OR c.version IS DISTINCT FROM p_record->>'version' OR c.manifest_sha256 IS DISTINCT FROM p_record->>'manifest_sha256' THEN
    RETURN jsonb_build_object('ready',false,'decision','BLOCK_CURRENTNESS_MISMATCH');
  END IF;
  SELECT manifest INTO v_manifest FROM public.lf_capability_version_registry
    WHERE capability_code=v_code AND version=c.version AND manifest_sha256=c.manifest_sha256 FOR SHARE;
  -- A late pin must not implicitly bind an executable or multi-interface capability.
  IF jsonb_typeof(v_manifest#>'{compatibility,provided_interfaces}') IS DISTINCT FROM 'array'
     OR jsonb_array_length(v_manifest#>'{compatibility,provided_interfaces}')<>1
     OR coalesce(v_manifest#>'{compatibility,deferred_interfaces}','[]'::jsonb)<>'[]'::jsonb THEN
    RETURN jsonb_build_object('ready',false,'decision','BLOCK_NOT_SINGLE_MATERIAL_INTERFACE');
  END IF;
  v_discovery:=private.lf_capability_interface_discovery_v1(p_query);
  IF v_discovery->>'state' IS DISTINCT FROM 'PRESENT'
     OR v_discovery#>>'{context,execution_id}' IS DISTINCT FROM p_execution_id
     OR v_discovery#>>'{context,consumer_scope}' IS DISTINCT FROM 'OPERATION/'||e.operation_code THEN
    RETURN jsonb_build_object('ready',false,'decision','BLOCK_MATERIAL_DISCOVERY');
  END IF;
  -- Recheck global uniqueness and selected authoritative record, never caller-provided payload.
  SELECT count(*) INTO v_total FROM jsonb_array_elements(v_discovery->'records') rec
    CROSS JOIN LATERAL jsonb_array_elements(rec#>'{material_projection,payload,entries}') entry
    WHERE entry->>'business'=p_handoff->>'business'
      AND entry->>'target_type'=upper(p_handoff#>>'{scope,target_type}')
      AND entry->>'target_hint'=p_handoff#>>'{scope,target_hint}';
  SELECT count(*) INTO v_match FROM jsonb_array_elements(v_discovery->'records') rec
    CROSS JOIN LATERAL jsonb_array_elements(rec#>'{material_projection,payload,entries}') entry
    WHERE rec->>'capability_code'=v_code AND rec->>'version'=c.version
      AND rec->>'manifest_sha256'=c.manifest_sha256
      AND rec->'material_projection'=p_record->'material_projection'
      AND entry->>'business'=p_handoff->>'business'
      AND entry->>'target_type'=upper(p_handoff#>>'{scope,target_type}')
      AND entry->>'target_hint'=p_handoff#>>'{scope,target_hint}';
  IF v_match<>1 OR v_total<>1 THEN RETURN jsonb_build_object('ready',false,'decision','BLOCK_EXACT_MATERIAL_SCOPE'); END IF;
  SELECT count(*)::integer INTO v_steps FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id;
  IF v_steps=0 THEN RETURN jsonb_build_object('ready',false,'decision','BLOCK_NO_PRIOR_STAGE_EVIDENCE'); END IF;
  RETURN jsonb_build_object('ready',true,'decision','AUTHORIZED_FIRST_MATERIAL_USE','step_count_at_bind',v_steps);
END
$material$;
REVOKE ALL ON FUNCTION private.lf_profile_context_material_authorize_v1(text,text,jsonb,jsonb,jsonb) FROM PUBLIC;
CREATE FUNCTION private.fn_lf_capability_bind_core_v1(p_execution_id text, p_capability_code text, p_expected_manifest_sha256 text, p_actor_execution_id text,p_material jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $core$
declare
  v_exec public.lf_operation_execution%rowtype;
  v_current public.lf_capability_current%rowtype;
  v_binding public.lf_capability_binding%rowtype;
  v_step_count integer := 0;
  v_lease_active boolean := false;
  v_current_major integer;
  v_bound_major integer;
  v_gate jsonb;
begin
  -- Only the exact guarded material admission may use the late first-bind branch.
  if p_material is not null then
    if p_actor_execution_id is distinct from p_execution_id
       or p_material#>>'{record,capability_code}' is distinct from p_capability_code
       or p_material#>>'{record,manifest_sha256}' is distinct from p_expected_manifest_sha256 then
      return jsonb_build_object('ready',false,'decision','BLOCK_MATERIAL_BINDING_IDENTITY');
    end if;
    v_gate:=private.lf_profile_context_material_authorize_v1(p_execution_id,p_material->>'step_id',
      p_material->'handoff',p_material->'query',p_material->'record');
    if v_gate->>'ready' is distinct from 'true' then return v_gate; end if;
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_execution_id || ':' || p_capability_code,0));
  select * into v_exec from public.lf_operation_execution where execution_id=p_execution_id;
  if not found then return jsonb_build_object('ready',false,'decision','BLOCK_UNKNOWN_EXECUTION'); end if;
  select count(*)::int into v_step_count from public.lf_operation_execution_steps where execution_id=p_execution_id;
  if p_material is not null and v_step_count is distinct from (v_gate->>'step_count_at_bind')::integer then
    return jsonb_build_object('ready',false,'decision','BLOCK_STAGE_EVIDENCE_CHANGED');
  end if;
  v_lease_active := v_exec.lease_owner is not null and (v_exec.lease_expires_at is null or v_exec.lease_expires_at > now());
  select * into v_current from public.lf_capability_current where capability_code=p_capability_code;
  if not found then return jsonb_build_object('ready',false,'decision','BLOCK_NO_CURRENT_CAPABILITY'); end if;
  if p_expected_manifest_sha256 is null or p_expected_manifest_sha256 <> v_current.manifest_sha256 then
    return jsonb_build_object('ready',false,'decision','BLOCK_CURRENTNESS_MISMATCH','expected',p_expected_manifest_sha256,'observed',v_current.manifest_sha256);
  end if;
  select * into v_binding from public.lf_capability_binding where execution_id=p_execution_id and capability_code=p_capability_code;
  if not found then
    if v_step_count<>0 and p_material is null then return jsonb_build_object('ready',false,'decision','LEGACY_EXECUTION_MIGRATION_GATE','step_count',v_step_count); end if;
    if v_lease_active then return jsonb_build_object('ready',false,'decision','BLOCK_ACTIVE_LEASE_UNBOUND'); end if;
    insert into public.lf_capability_binding(execution_id,capability_code,bound_version,bound_manifest_sha256,binding_mode,binding_state,step_count_at_bind,rebind_count,bound_by_execution_id,last_checked_by_execution_id)
    values(p_execution_id,p_capability_code,v_current.version,v_current.manifest_sha256,
      case when p_material is null then 'INITIAL' else 'PINNED' end,
      case when p_material is null then 'BOUND' else 'PINNED' end,
      v_step_count,0,p_actor_execution_id,p_actor_execution_id);
    return jsonb_build_object('ready',true,'decision',case when p_material is null then 'BOUND_CURRENT' else 'PINNED_FIRST_MATERIAL_USE' end,'version',v_current.version,'manifest_sha256',v_current.manifest_sha256);
  end if;
  if p_material is not null then return jsonb_build_object('ready',false,'decision','BLOCK_EXISTING_BINDING_USE_PINNED'); end if;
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
end; $core$
;
-- Match the existing private core's invoker ACL. Non-null material requires the
-- owner-only authorizer above; the ordinary four-argument callers retain access.
CREATE OR REPLACE FUNCTION private.fn_lf_capability_bind_core_v1(p_execution_id text,p_capability_code text,p_expected_manifest_sha256 text,p_actor_execution_id text)
 RETURNS jsonb LANGUAGE plpgsql SET search_path TO ''
 AS $compat$
BEGIN
  RETURN private.fn_lf_capability_bind_core_v1(p_execution_id,p_capability_code,p_expected_manifest_sha256,p_actor_execution_id,NULL::jsonb);
END
$compat$;
CREATE FUNCTION private.lf_profile_context_material_bind_v1(p_execution_id text,p_step_id text,p_handoff jsonb,p_query jsonb,p_record jsonb)
 RETURNS jsonb LANGUAGE plpgsql SET search_path TO 'pg_catalog','public','private'
 AS $material_bind$
DECLARE
  v_result jsonb;
  v_discovery jsonb;
BEGIN
  -- The canonical binding core is the only writer; a negative readback rolls its insert back.
  BEGIN
    v_result:=private.fn_lf_capability_bind_core_v1(p_execution_id,p_record->>'capability_code',
      p_record->>'manifest_sha256',p_execution_id,jsonb_build_object('step_id',p_step_id,
      'handoff',p_handoff,'query',p_query,'record',p_record));
    IF v_result->>'ready' IS DISTINCT FROM 'true' THEN RETURN v_result; END IF;
    v_discovery:=private.lf_capability_interface_discovery_v1(jsonb_set(p_query,'{mode}','"PINNED"'));
    IF v_discovery->>'state' IS DISTINCT FROM 'PRESENT' OR NOT EXISTS (
      SELECT FROM jsonb_array_elements(v_discovery->'records') rec
      WHERE rec->>'capability_code'=p_record->>'capability_code' AND rec->>'version'=p_record->>'version'
        AND rec->>'manifest_sha256'=p_record->>'manifest_sha256' AND rec->'material_projection'=p_record->'material_projection')
    THEN RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='PROFILE_MATERIAL_PIN_READBACK'; END IF;
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM<>'PROFILE_MATERIAL_PIN_READBACK' THEN RAISE; END IF;
    RETURN jsonb_build_object('ready',false,'decision','BLOCK_PIN_READBACK');
  END;
  RETURN v_result;
END
$material_bind$;
REVOKE ALL ON FUNCTION private.lf_profile_context_material_bind_v1(text,text,jsonb,jsonb,jsonb) FROM PUBLIC;
CREATE FUNCTION private.lf_profile_stage_channel_context_v1(p_execution_id text, p_base_context jsonb, p_handoff jsonb, p_step_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'extensions', 'saly'
AS $function$
DECLARE
  v_valid jsonb;
  v_discovery jsonb;
  v_query jsonb;
  v_mode text;
  v_late boolean:=false;
  v_bind jsonb;
  v_match jsonb;
  v_invalid bigint;
  v_kind text:=upper(coalesce(p_handoff#>>'{scope,target_type}',''));
  v_match_count bigint;
  v_node jsonb;
  v_count bigint;
  v_rules_digest text;
  v_module boolean:=upper(p_handoff#>>'{scope,target_type}')='MODULE';
  v_piece boolean:=upper(p_handoff#>>'{scope,target_type}')='PIEZA_PUBLICITARIA';
  v_sealed boolean;
  v_parts text[];
  v_missing text[];
  v_sources jsonb;
  v_order text;
  a record;
  v_pc jsonb;
  v_capsule jsonb;
  v_bytes bigint;
  v_tokens bigint;
  v_soft bigint;
  v_hard bigint;
  v_status text;
  v_event_id bigint;
  v_budget_event_id bigint;
  v_digest text;
  v_stage_receipt jsonb;
  v_stage_capsule jsonb;
BEGIN
  IF p_step_id IS DISTINCT FROM 'context_admission' THEN
    -- Later trusted stage consumers must use the current cursor, not a guessed step.
    -- The initial clean receipt is the authority for the cumulative context budget.
    PERFORM 1 FROM public.lf_operation_execution e
      WHERE e.execution_id=p_execution_id AND e.status='IN_PROGRESS'
        AND e.operation_code='EJECUCION_PERFIL_LF'
        AND e.manifest->'router_profile_handoff'=p_handoff
        AND e.manifest @> '{"no_write":true,"read_only":true,"governed_repair_write":false}'::jsonb
        AND (e.lease_owner IS NULL OR e.lease_expires_at<=now()) FOR NO KEY UPDATE;
    IF NOT FOUND OR p_step_id IS NULL
       OR private.lf_execution_cursor_v1(p_execution_id)->>'next_step' IS DISTINCT FROM p_step_id
       OR NOT EXISTS (SELECT FROM public.lf_operation_execution_steps st
          WHERE st.execution_id=p_execution_id AND st.step_id='input_validate'
            AND private.lf_step_is_clean_v1('EJECUCION_PERFIL_LF',st.step_id,st.status))
    THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_ACTIVE_STAGE_OR_SCOPE','server_validated',false,
      'action','Recover the current required stage, clean scope and execution fence.'); END IF;
    SELECT st.evidence_payload,ev.payload->'context_receipt'
      INTO v_stage_receipt,v_stage_capsule
      FROM public.lf_operation_execution_steps st JOIN public.lf_eventos ev
        ON ev.id::text=st.evidence_payload->>'context_event_id'
       AND ev.created_by_execution_id=st.execution_id
       AND ev.payload->>'execution_id'=st.execution_id
      WHERE st.execution_id=p_execution_id AND st.step_id='context_admission'
        AND private.lf_step_is_clean_v1('EJECUCION_PERFIL_LF',st.step_id,st.status)
        AND st.evidence_payload->>'context_receipt_ref'='supabase://public.lf_eventos/'||ev.id::text||'#context_receipt'
        AND st.evidence_payload->>'context_receipt_digest'='sha256:'||encode(extensions.digest(convert_to((ev.payload->'context_receipt')::text,'UTF8'),'sha256'),'hex');
    IF NOT FOUND OR jsonb_typeof(v_stage_capsule) IS DISTINCT FROM 'object'
       OR v_stage_receipt->>'soft_limit_tokens' !~ '^[0-9]+$'
       OR v_stage_receipt->>'hard_limit_tokens' !~ '^[0-9]+$'
       OR v_stage_receipt->>'soft_limit_tokens' IS NULL OR v_stage_receipt->>'hard_limit_tokens' IS NULL
       OR (v_stage_receipt->>'soft_limit_tokens')::bigint>(v_stage_receipt->>'hard_limit_tokens')::bigint
    THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_STAGE_CONTEXT_RECEIPT_INVALID','server_validated',false,
      'action','Recover the same execution canonical context receipt and budget.'); END IF;
    -- Use the stored capsule, never caller-provided material or a larger budget.
    p_base_context:=v_stage_receipt||jsonb_build_object('context_capsule',v_stage_capsule);
  END IF;
  IF p_step_id='context_admission' AND (p_handoff->>'channel' IS DISTINCT FROM 'PRODUCTO'
     OR (p_handoff->>'business'='LF' AND v_kind='PANTALLA')) THEN
    RETURN public.lf_profile_execution_channel_context_lf_v1(p_execution_id,p_base_context,p_handoff);
  END IF;

  v_valid:=public.lf_router_profile_execution_handoff_validate_v1(
    p_handoff,p_handoff->>'literal_request',p_handoff->>'profile_code');
  IF (coalesce((v_valid->>'valid')::boolean,false) IS NOT TRUE
      AND NOT private.lf_existing_profile_read_v1(p_execution_id,p_handoff,v_valid)) THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_CHANNEL_CONTEXT_HANDOFF_INVALID',
      'handoff_validation',v_valid,'server_validated',false);
  END IF;

  -- Shared by the sealed read-only scopes: no effect authority and the exact active execution.
  v_sealed:=p_handoff->'effect_authority' IS NOT DISTINCT FROM 'false'::jsonb
    AND p_handoff#>'{semantic_request,router_action_binding,channel_effect_authority}' IS NOT DISTINCT FROM 'false'::jsonb
    AND EXISTS(SELECT FROM public.lf_operation_execution e
      WHERE e.execution_id=p_execution_id AND e.operation_code='EJECUCION_PERFIL_LF'
       AND e.status='IN_PROGRESS' AND e.manifest->'router_profile_handoff'=p_handoff
       AND e.manifest @> '{"no_write":true,"read_only":true,"governed_repair_write":false}'::jsonb);

  -- Resolve PINNED first; otherwise discover a qualified CURRENT material for first use.
  -- The returned material is the authoritative published snapshot, not a claim of live external readback.
  -- Never execute provider-supplied SQL or accept identifiers from caller-provided evidence.
  IF v_sealed IS TRUE THEN
    v_query:=jsonb_build_object(
      'schema_version','LF_CAPABILITY_INTERFACE_QUERY_V1','mode','PINNED',
      'execution_id',p_execution_id,'need',jsonb_build_object(
        'purpose_code','HYDRATE_PROFILE_CONTEXT','material_type','CONTEXT_SOURCE',
        'compatibility',jsonb_build_object('schema_code','LF_PROFILE_CONTEXT_SOURCE_V1',
          'schema_sha256','f47adb96ac46202894c6d522eb4ad9927d4150ad18f9cbf33396bc7c69181940','payload_member','payload')));
    -- Serialize a first-use admission on the execution row, also used by the runtime fence.
    PERFORM 1 FROM public.lf_operation_execution e WHERE e.execution_id=p_execution_id AND e.status='IN_PROGRESS' FOR NO KEY UPDATE;
    IF NOT FOUND THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED','action','Recover active execution.','server_validated',false); END IF;
    FOR v_mode IN SELECT unnest(ARRAY['PINNED','CURRENT']) LOOP
    v_query:=jsonb_set(v_query,'{mode}',to_jsonb(v_mode));
    v_discovery:=private.lf_capability_interface_discovery_v1(v_query);
    IF v_discovery->>'state'='PRESENT' THEN
      IF v_discovery#>>'{context,execution_id}' IS DISTINCT FROM p_execution_id
         OR v_discovery#>>'{context,mode}' IS DISTINCT FROM v_mode
         OR v_discovery#>>'{context,consumer_scope}' IS DISTINCT FROM 'OPERATION/EJECUCION_PERFIL_LF' THEN
        RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED',
          'action','Recover exact capability binding and discovery readback.','server_validated',false);
      END IF;
      -- Match only an explicit, qualified catalog entry. Validate entire offered payload before use.
      WITH offered AS (
        SELECT r.value AS rec,r.value#>'{material_projection,payload}' AS material
        FROM jsonb_array_elements(v_discovery->'records') r(value)
      ), checked AS (
        SELECT o.*, CASE WHEN jsonb_typeof(o.material)='object'
            AND o.material->>'schema_version'='LF_PROFILE_CONTEXT_SOURCE_V1'
            AND jsonb_typeof(o.material->'entries')='array'
          THEN jsonb_array_length(o.material->'entries') BETWEEN 1 AND 64
            AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(o.material->'entries') j(value)
              WHERE (jsonb_typeof(j.value)='object'
                AND jsonb_typeof(j.value->'business')='string' AND nullif(j.value->>'business','') IS NOT NULL
                AND jsonb_typeof(j.value->'target_type')='string' AND nullif(j.value->>'target_type','') IS NOT NULL
                AND jsonb_typeof(j.value->'target_hint')='string' AND nullif(j.value->>'target_hint','') IS NOT NULL
                AND jsonb_typeof(j.value->'subject_ref')='string' AND nullif(j.value->>'subject_ref','') IS NOT NULL
                AND j.value->>'scope_mode' IN ('OBJECT','COLLECTION','DISCOVERY')
                AND jsonb_typeof(j.value->'context')='object') IS NOT TRUE)
          ELSE false END AS valid
        FROM offered o
      ), matches AS (
        SELECT o.rec,j.value AS entry FROM checked o
        CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN o.valid THEN o.material->'entries' ELSE '[]'::jsonb END) j(value)
        WHERE j.value->>'business'=p_handoff->>'business'
          AND j.value->>'target_type'=v_kind
          AND j.value->>'target_hint'=p_handoff#>>'{scope,target_hint}'
      )
      SELECT (SELECT count(*) FROM checked WHERE valid IS NOT TRUE),count(*),
        min(jsonb_build_object('record',rec,'entry',entry)::text)::jsonb
        INTO v_invalid,v_match_count,v_match FROM matches;
      IF v_invalid<>0 OR v_match_count>1 THEN
        RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED',
          'server_validated',false,'invalid_sources',v_invalid,'exact_matches',v_match_count,
          'action','Reconcile malformed or ambiguous qualified context material; never choose a provider by approximation.');
      END IF;
      IF v_match_count=1 THEN
        v_late:=v_mode='CURRENT';
        v_pc:=jsonb_build_object('schema_version','LF_PROFILE_CONTEXT_SOURCE_V1','status','RESOLVED',
          'business',p_handoff->>'business','target_type',v_kind,'subject_ref',v_match#>>'{entry,subject_ref}',
          'scope_mode',v_match#>>'{entry,scope_mode}','source',v_match#>>'{record,material_projection,source,ref}',
          'resolution_method','PINNED_QUALIFIED_CONTEXT_MATERIAL',
          'capability_code',v_match#>>'{record,capability_code}','version',v_match#>>'{record,version}',
          'manifest_sha256',v_match#>>'{record,manifest_sha256}',
          'material_sha256',v_match#>>'{record,material_projection,material_jsonb_sha256}',
          'source_provenance',v_match#>'{record,material_projection,source}',
          'context',v_match#>'{entry,context}','canonical_read_only',true,
          'effect_authority',false,'downstream_execution_allowed',false);
        EXIT;
      END IF;
    ELSIF v_discovery->>'code' IS DISTINCT FROM 'INTERFACE_EVIDENCE_MISSING' THEN
      RETURN jsonb_build_object('status','BLOCKED','server_validated',false,
        'blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED',
        'discovery_code',v_discovery->>'code',
        'action','Recover qualified exact pinned source readback before retrying.');
    END IF;
    END LOOP;
  END IF;
  IF v_pc IS NULL AND p_step_id IS DISTINCT FROM 'context_admission' THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_STAGE_CONTEXT_SOURCE_NOT_RESOLVED',
      'server_validated',false,'action','Recover an exact qualified context source for the current stage; do not replay an earlier stage.');
  END IF;
  IF v_pc IS NULL THEN
  -- Never treat an unsupported subject or another business as an LF screen.
  IF (p_handoff->>'business' IN ('LF','SALY') AND v_module) IS NOT TRUE
     AND (p_handoff->>'business'='SALY' AND v_kind IN ('PEDIDO_GRAFICO','PIEZA_PUBLICITARIA')) IS NOT TRUE THEN
    RETURN jsonb_build_object('status','BLOCKED','server_validated',false,
      'blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED',
      'product_context_summary',jsonb_build_object(
        'status','TYPED_SOURCE_BINDING_REQUIRED','business',p_handoff->>'business',
        'target_type_hint',v_kind,'downstream_execution_allowed',false),
      'action','Resolve the exact source under the sealed business and source authority; do not substitute a screen or change the handoff.');
  END IF;

  IF v_piece THEN
    IF NOT v_sealed THEN
      RETURN jsonb_build_object('status','BLOCKED','server_validated',false,
        'blocking_code','BLOCK_SALY_AD_PIECE_SCOPE','action','Recover the sealed read-only advertising piece scope.');
    END IF;
    v_pc:=private.lf_saly_ad_piece_context_v1(p_handoff#>>'{scope,target_hint}');
    IF v_pc->>'status' IS DISTINCT FROM 'RESOLVED' THEN RETURN v_pc; END IF;
  ELSIF v_module THEN
    -- Read the sealed source set, never infer an LF screen from a SALY module.
    v_parts:=regexp_match(p_handoff#>>'{scope,target_hint}',
      '^([^,]+),[[:space:]]*fuentes[[:space:]]+([A-Z0-9_]+(/[A-Z0-9_]+)*)$');
    IF NOT v_sealed THEN
      RETURN jsonb_build_object('status','BLOCKED','server_validated',false,
        'blocking_code','BLOCK_SALY_MODULE_SCOPE','action','Recover the exact sealed read-only module scope.');
    END IF;
    IF p_handoff->>'business'='SALY' AND v_parts IS NOT NULL
       AND nullif(btrim(v_parts[1]),'') IS NOT NULL THEN
    WITH requested AS (
      SELECT unnest(string_to_array(v_parts[2],'/')) AS family
    ), inventory AS (
      SELECT f.family,r.codigo,r.estado,v.version,v.hash
      FROM requested f
      LEFT JOIN saly.nucleo_reglas r ON split_part(r.codigo,'-',1)='SALY'
        AND split_part(r.codigo,'-',2)=f.family AND r.estado='CANDIDATA'
      LEFT JOIN saly.nucleo_regla_versiones v ON v.regla=r.codigo AND v.estado=r.estado
        AND v.vigente_hasta IS NULL
    ), grouped AS (
      SELECT family,count(*) n,
        count(*)=count(DISTINCT codigo) AND count(*)=count(version)
          AND count(*)=count(hash) AND bool_and(hash ~ '^[a-f0-9]{64}$') complete,
        encode(sha256(convert_to(jsonb_agg(jsonb_build_array(codigo,estado,version,hash)
          ORDER BY codigo)::text,'UTF8')),'hex') fingerprint
      FROM inventory GROUP BY family
    )
    SELECT jsonb_agg(jsonb_build_object('family',family,'count',n,'snapshot_sha256',fingerprint)
      ORDER BY family),array_agg(family ORDER BY family) FILTER (WHERE complete IS NOT TRUE)
    INTO v_sources,v_missing FROM grouped;
    IF v_sources IS NULL OR v_missing IS NOT NULL THEN
      RETURN jsonb_build_object('status','BLOCKED','server_validated',false,
        'blocking_code','BLOCK_SALY_MODULE_SOURCE_SET','families',v_missing,
        'action','Reconcile missing or duplicate candidate versions and hashes before retrying the same step.');
    END IF;
    v_pc:=jsonb_build_object('schema_version','SALY_MODULE_SOURCE_CONTEXT_V1',
      'status','RESOLVED','business','SALY','subject_ref',v_parts[1],
      'source','saly.nucleo_reglas + saly.nucleo_regla_versiones',
      'resolution_method','SEALED_MODULE_SOURCE_FAMILIES','source_sets',v_sources,
      'source_status','CANDIDATA','canonical_read_only',true,'effect_authority',false);
    ELSE
      -- Reuse the canonical Nucleo module/parent catalogue and effective-rule resolver.
      -- A unique full code or name is required. Do not use fuzzy substring matches.
      WITH module_catalog AS (
        SELECT 'SALY' AS business,'saly' AS ns,n.codigo,n.padre,n.nota,parent_node.nota AS parent_note
        FROM saly.nucleo_nodos n JOIN saly.nucleo_nodos parent_node ON parent_node.codigo=n.padre
        WHERE n.nivel='MODULO' AND p_handoff->>'business'='SALY'
        UNION ALL
        SELECT 'LF','lf_ops',n.codigo,n.padre,n.nota,parent_node.nota
        FROM lf_ops.nucleo_nodos n JOIN lf_ops.nucleo_nodos parent_node ON parent_node.codigo=n.padre
        WHERE n.nivel='MODULO' AND p_handoff->>'business'='LF'
      ), matches AS (
        SELECT * FROM module_catalog m
        WHERE upper(btrim(p_handoff#>>'{scope,target_hint}')) IN
          (upper(m.codigo),upper(replace(m.codigo,'_',' ')),
           upper(replace(m.codigo,'_',' ')||' '||m.business),upper(btrim(m.nota)),
           upper(m.padre||'/'||m.codigo))
      )
      SELECT count(*),min(to_jsonb(matches)::text)::jsonb INTO v_match_count,v_node FROM matches;
      IF v_match_count IS DISTINCT FROM 1 THEN
        RETURN jsonb_build_object('status','BLOCKED','server_validated',false,
          'blocking_code',CASE WHEN p_handoff->>'business'='SALY' THEN 'BLOCK_SALY_MODULE_SCOPE'
                              ELSE 'BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED' END,
          'business',p_handoff->>'business','target_type','MODULE','exact_matches',v_match_count,
          'action','Recover an exact canonical module or governed subject binding; never choose a screen or change the sealed request.');
      END IF;
      IF v_node->>'ns'='saly' THEN
        SELECT count(*),encode(sha256(convert_to(coalesce(jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)::text),'[]'::jsonb)::text,'UTF8')),'hex')
          INTO v_count,v_rules_digest
        FROM saly.nucleo_reglas_efectivas_v1(v_node->>'codigo') r;
      ELSE
        SELECT count(*),encode(sha256(convert_to(coalesce(jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)::text),'[]'::jsonb)::text,'UTF8')),'hex')
          INTO v_count,v_rules_digest
        FROM lf_ops.nucleo_reglas_efectivas_v1(v_node->>'codigo') r;
      END IF;
      v_pc:=jsonb_build_object('schema_version','LF_PRODUCT_MODULE_CONTEXT_V1',
        'status','RESOLVED','business',v_node->>'business','subject_ref',v_node->>'codigo',
        'parent',v_node->>'padre','source',v_node->>'ns'||'.nucleo_nodos',
        'source_refs',jsonb_build_array('supabase://'||(v_node->>'ns')||'.nucleo_nodos/'||(v_node->>'codigo'),
          'supabase://'||(v_node->>'ns')||'.nucleo_nodos/'||(v_node->>'padre'),
          'supabase://'||(v_node->>'ns')||'.nucleo_reglas_efectivas_v1/'||(v_node->>'codigo')),
        'module_snapshot_sha256',encode(sha256(convert_to(v_node::text,'UTF8')),'hex'),
        'effective_rules_count',v_count,'effective_rules_snapshot_sha256',v_rules_digest,
        'resolution_method','EXACT_CANONICAL_MODULE','canonical_read_only',true,
        'effect_authority',false,'downstream_execution_allowed',false);
    END IF;
  ELSE
  v_order:=(regexp_match(p_handoff->>'literal_request',
     'pedido(?:\s+gr[aá]fico)?\s+(?:n[°ºo.]*\s*)?([0-9]{1,9})','i'))[1];
  SELECT x.order_id,x.item_id,x.layout INTO a
  FROM saly.creative_render_authorizations_v1 x
  WHERE v_order IS NOT NULL AND x.order_id=v_order::bigint;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_SALY_ORDER_CONTEXT_NOT_RESOLVED',
      'order_ref',v_order,'server_validated',false);
  END IF;

  v_pc:=jsonb_build_object(
    'schema_version','SALY_CREATIVE_ORDER_CONTEXT_V1','status','RESOLVED','business','SALY',
    'subject_ref','SALY-PEDIDO-'||a.order_id,'order_id',a.order_id,'item_id',a.item_id,
    'layout',a.layout,'source','saly.creative_render_authorizations_v1',
    'resolution_method','ORDER_NUMBER_IN_LITERAL_REQUEST','canonical_read_only',true);
  END IF;
  END IF; -- Preserve canonical legacy readers when no qualified material matches.
  v_capsule:=coalesce(p_base_context->'context_capsule','{}'::jsonb)
    ||jsonb_build_object('channel_context',jsonb_build_object(
      'channel','PRODUCTO','screen_selection_receipt_sha256',null,
      'source',v_pc->>'source','product_context',v_pc));

  IF p_step_id IS DISTINCT FROM 'context_admission' THEN
    v_capsule:=v_stage_capsule||jsonb_build_object('stage_context',jsonb_build_object(
      'step_id',p_step_id,'channel_context',jsonb_build_object('channel',p_handoff->>'channel','source',v_pc->>'source','source_context',v_pc)));
  END IF;
  v_bytes:=octet_length(v_capsule::text);
  v_tokens:=ceil(v_bytes/4.0)::bigint;
  v_soft:=coalesce((p_base_context->>'soft_limit_tokens')::bigint,1500);
  v_hard:=coalesce((p_base_context->>'hard_limit_tokens')::bigint,3000);
  v_status:=case when v_tokens>v_hard then 'RED' when v_tokens>v_soft then 'YELLOW' else 'GREEN' end;
  IF v_status='RED' THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_BUDGET_RED',
      'context_projection_schema',v_pc->>'schema_version','estimated_tokens',v_tokens,
      'hard_limit_tokens',v_hard,'server_validated',false);
  END IF;
  v_capsule:=jsonb_set(v_capsule,'{context_budget}',jsonb_build_object('estimated_tokens',v_tokens,
    'soft_limit_tokens',v_soft,'hard_limit_tokens',v_hard,'status',v_status),true);

  -- The candidate is not a binding until the same source has passed scope and budget.
  IF v_late THEN
    v_bind:=private.lf_profile_context_material_bind_v1(p_execution_id,p_step_id,p_handoff,
      v_query,v_match->'record');
    IF v_bind->>'ready' IS DISTINCT FROM 'true' THEN
      RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED',
        'binding',v_bind,'action','Recover current qualified source and active pending stage; do not change prior pins.','server_validated',false);
    END IF;
  END IF;

  INSERT INTO public.lf_eventos(evento_tipo,entidad_tipo,entidad_codigo,descripcion,severidad,payload,origen,
    created_by_execution_id)
  VALUES ('SESION_INICIO','ACTIVO','ACT-0001',
    'Channel-specific context hydration for governed profile execution.','INFO',
    jsonb_build_object('evidence_schema_version','operational-event/v2',
      'producer','lf_profile_execution_channel_context_v1',
      'purpose','Hydrate bounded channel-specific Product context for governed profile execution.',
      'occurred_at',clock_timestamp(),'execution_id',p_execution_id,'acceptance_declared',false,
      'channel',p_handoff->>'channel','context_stage_id',p_step_id,'base_context_receipt_ref',p_base_context->>'context_receipt_ref',
      'context_receipt',v_capsule),
    'DB_FUNCTION',p_execution_id)
  RETURNING id INTO v_event_id;

  INSERT INTO private.lf_context_budget_events_v2(execution_id,estimated_tokens,context_status,source,
    recommendation,evidence_event_id)
  VALUES (p_execution_id,v_tokens,v_status,'lf_profile_execution_channel_context_v1',
    case when v_status='YELLOW' then 'Prefer lazy reads for any additional Product detail.' else null end,
    v_event_id)
  RETURNING id INTO v_budget_event_id;

  v_digest:='sha256:'||encode(extensions.digest(convert_to(v_capsule::text,'UTF8'),'sha256'),'hex');
  RETURN p_base_context||jsonb_build_object(
    'status','READY','blocking_code',null,'server_validated',true,'channel',p_handoff->>'channel',
    'channel_context_mode','HYDRATED_BY_EXECUTION','context_event_id',v_event_id,
    'context_budget_event_id',v_budget_event_id,
    'context_receipt_ref','supabase://public.lf_eventos/'||v_event_id::text||'#context_receipt',
    'context_receipt_digest',v_digest,'context_budget_status',v_status,
    'context_capsule_estimated_tokens',v_tokens,'context_capsule_bytes',v_bytes,
    'context_capsule',v_capsule)||CASE WHEN p_step_id IS DISTINCT FROM 'context_admission' THEN jsonb_build_object('context_stage_id',p_step_id) ELSE '{}'::jsonb END;
END
$function$;
 
REVOKE ALL ON FUNCTION private.lf_profile_stage_channel_context_v1(text,jsonb,jsonb,text) FROM PUBLIC;
CREATE OR REPLACE FUNCTION public.lf_profile_execution_channel_context_v1(p_execution_id text, p_base_context jsonb, p_handoff jsonb)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'pg_catalog','public','private'
AS $compat_context$
BEGIN
  RETURN private.lf_profile_stage_channel_context_v1(p_execution_id,p_base_context,p_handoff,'context_admission');
END
$compat_context$;
-- Existing trusted service RPC, explicit stage overload. No new route, no caller-supplied
-- source or effective budget. A stage consumer opts in only when it requires material.
CREATE FUNCTION public.lf_profile_execution_channel_context_v1(p_execution_id text,p_base_context jsonb,p_handoff jsonb,p_step_id text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'pg_catalog','public','private'
AS $stage_context$
BEGIN
  IF p_step_id IS NULL OR p_step_id='context_admission' THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_STAGE_CONTEXT_SCOPE','server_validated',false,
      'action','Use the existing initial admission route or identify the current later stage.');
  END IF;
  RETURN private.lf_profile_stage_channel_context_v1(p_execution_id,p_base_context,p_handoff,p_step_id);
END
$stage_context$;
REVOKE ALL ON FUNCTION public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb,text) FROM PUBLIC,anon,authenticated,supabase_read_only_user;
GRANT EXECUTE ON FUNCTION public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb,text) TO service_role;


-- Register a real documentary offer at an immutable repository source. Installation only.
-- The existing qualification + CURRENT promotion are separate Train steps; never
-- make a source discoverable before the exact qualification receipt exists.
DO $register_context_source$
DECLARE
  train text; n integer; manifest_data jsonb; revision text;
  code constant text:='PROFILE_CONTEXT_SOURCE_SALY_ADMIN_DOCUMENT';
  source_ref constant text:='github://cristhianlujan/claude-persona-lf-patch@fa108cacd7a0dca411e46e28fff9f680b84a331e/docs/harness/consumo/saly_admin_empresas_corporaciones.md';
  signature constant text:='f47adb96ac46202894c6d522eb4ad9927d4150ad18f9cbf33396bc7c69181940';
  payload constant jsonb:=$payload${"entries":[{"business":"SALY","context":{"boundaries":["La ficha creativa simulada no acredita convenio operativo.","La fuente operativa y los campos obligatorios siguen sin acreditar.","No hay alta ni publicación de reglas."],"module_ref":"ADMIN_EMPRESAS","scope":"Distinguir identidad de empresa y pertenencia corporativa; no deducir permisos de la pertenencia.","section_refs":["Qué se verificó","Recorrido propuesto para revisión","Casos de aceptación propuestos","Decisiones y ciclo de vida"],"source_ref":"github://cristhianlujan/claude-persona-lf-patch@fa108cacd7a0dca411e46e28fff9f680b84a331e/docs/harness/consumo/saly_admin_empresas_corporaciones.md","source_status":"DOCUMENTARY_PROPOSAL_ONLY","title":"SALY · Administración · Empresas y corporaciones"},"scope_mode":"OBJECT","subject_ref":"docs/harness/consumo/saly_admin_empresas_corporaciones.md","target_hint":"docs/harness/consumo/saly_admin_empresas_corporaciones.md","target_type":"DOCUMENT"}],"schema_version":"LF_PROFILE_CONTEXT_SOURCE_V1"}$payload$::jsonb;
BEGIN
  SELECT count(*),min(e.execution_id) INTO n,train FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
    AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
    AND e.target_code ~ '^[0-9]{14}_lf_profile_typed_context_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
  IF n<>1 OR public.lf_router_downstream_authority_validate_v1(train)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
  THEN RAISE EXCEPTION 'PROFILE_CONTEXT_SOURCE_INSTALL_TRAIN_REQUIRED'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(code,0));
  IF EXISTS(SELECT FROM public.lf_capability_registry WHERE capability_code=code)
     OR EXISTS(SELECT FROM public.lf_capability_current WHERE capability_code=code)
  THEN RAISE EXCEPTION 'PROFILE_CONTEXT_SOURCE_ALREADY_REGISTERED' USING HINT='Resolve the exact source revision and qualification; do not overwrite it.'; END IF;
  manifest_data:=jsonb_build_object(
    'schema_version','LF_CAPABILITY_MANIFEST_V1','capability_code',code,'version','1.0.0',
    'contract',jsonb_build_object('authority','READ_ONLY_DOCUMENTARY_PROPOSAL_NO_EFFECT','context_material',jsonb_build_object(
      'schema_version','LF_CAPABILITY_INTERFACE_MATERIAL_V1','payload_member','payload',
      'interface_code','LF_PROFILE_CONTEXT_SOURCE_V1','contract_sha256',signature,
      'material_digest_basis','SORTED_COMPACT_UTF8_JSON_V1','material_sha256','15df852ca443a9619ce055a102ca176699504ca6e806ba731d543ef08da235fa',
      'material_jsonb_sha256',private.lf_component_digest_v1(payload),
      'source',jsonb_build_object('ref',source_ref,'git_blob_sha','c7b501a48fce95110d870e6b1ee4b27d15e18a0f',
        'source_sha256','dfde869f509e55b74d137aa1a0286e3e516a67ad1d31902aef5e84fed3d4ea7e'),'payload',payload)),
    'delivery',jsonb_build_object('mode','IMMUTABLE_DATA_ONLY','source_ref',source_ref,'effect_authority',false),
    'installation',jsonb_build_object('state','INSTALLATION_HOLD','qualification_required',true),
    'dependencies',jsonb_build_object('capabilities','[]'::jsonb,'governance','[]'::jsonb),
    'compatibility',jsonb_build_object('provided_interfaces',jsonb_build_array(jsonb_build_object(
      'interface_code','LF_PROFILE_CONTEXT_SOURCE_V1','contract_sha256',signature,
      'consumer_scopes',jsonb_build_array('OPERATION/EJECUCION_PERFIL_LF'))),
      'interface_discovery',jsonb_build_array(jsonb_build_object('interface_code','LF_PROFILE_CONTEXT_SOURCE_V1',
      'contract_sha256',signature,'material_key','context_material','material_type','CONTEXT_SOURCE',
      'purpose_codes',jsonb_build_array('HYDRATE_PROFILE_CONTEXT'),'compatibility',jsonb_build_object(
        'schema_code','LF_PROFILE_CONTEXT_SOURCE_V1','schema_sha256',signature,'payload_member','payload')))),
    'migration',jsonb_build_object('mode','ADDITIVE_NO_EXISTING_BINDING_CHANGE'),
    'rollback',jsonb_build_object('rule','DO_NOT_ACTIVATE_UNQUALIFIED; RETAIN_IMMUTABLE_REVISION_AND_EXISTING_PINS'),
    'usage',jsonb_build_object('source_ref',source_ref,'consumer','QUALIFIED_CONTEXT_SOURCE_INTERFACE'),
    'currentness',jsonb_build_object('mode','EXACT_MANIFEST_QUALIFICATION_AND_PINNED_READBACK'));
  revision:=private.lf_component_digest_v1(manifest_data);
  INSERT INTO public.lf_capability_registry(capability_code,capability_name,capability_kind,owner_scope,status,description,
    created_by_execution_id,updated_by_execution_id,entry_guard_required)
  VALUES(code,'SALY Administration documentary proposal context','TRANSVERSAL','LF_GOVERNANCE','ACTIVE',
    'Immutable read-only proposal material; not an operational company register or rule authority.',train,train,false);
  INSERT INTO public.lf_capability_version_registry(capability_code,version,version_major,version_minor,version_patch,release_state,
    manifest,manifest_sha256,source_ref,docs_ref,validator_ref,created_by_execution_id)
  VALUES(code,'1.0.0',1,0,0,'RELEASED',manifest_data,revision,source_ref,source_ref,
    'sandbox/lf_contract_gate_test/nucleo_ci/profile_typed_context_pg17.sql',train);
  IF NOT EXISTS(SELECT FROM public.lf_capability_version_registry v
      WHERE v.capability_code=code AND v.version='1.0.0' AND v.manifest_sha256=revision AND v.manifest=manifest_data)
     OR EXISTS(SELECT FROM public.lf_capability_current WHERE capability_code=code)
  THEN RAISE EXCEPTION 'PROFILE_CONTEXT_SOURCE_INSTALL_READBACK_INVALID'; END IF;
  RAISE NOTICE 'PROFILE_CONTEXT_REAL_SOURCE_REGISTERED_HOLD % %',code,revision;
END $register_context_source$;

DO $readback$
BEGIN
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid='public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb,text)'::regprocedure)
      IS DISTINCT FROM '15139c52a14a93083096ac618b15c08b08b100a42725b7844e5967eec79e1dee' THEN RAISE EXCEPTION 'PROFILE_CONTEXT_BIND_READBACK_MISMATCH:public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb,text)'; END IF;
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid='private.lf_profile_stage_channel_context_v1(text,jsonb,jsonb,text)'::regprocedure)
      IS DISTINCT FROM 'edfa945f4477d9ab7a6de7d858bd2071efbae840ecad6fc46cabeca24859eb37' THEN RAISE EXCEPTION 'PROFILE_CONTEXT_BIND_READBACK_MISMATCH:private.lf_profile_stage_channel_context_v1(text,jsonb,jsonb,text)'; END IF;
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid='public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb)'::regprocedure)
      IS DISTINCT FROM '0de5203845a61b11fc63576a04e718082b7c0b294bcc167cd3bc6c356e51d4f0' THEN RAISE EXCEPTION 'PROFILE_CONTEXT_BIND_READBACK_MISMATCH:public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb)'; END IF;
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid='private.lf_profile_context_material_authorize_v1(text,text,jsonb,jsonb,jsonb)'::regprocedure)
      IS DISTINCT FROM 'b27a1f004fdb42522c62b3bc895c937b74157c2f26fb8da5d5ab081145627478' THEN RAISE EXCEPTION 'PROFILE_CONTEXT_BIND_READBACK_MISMATCH:private.lf_profile_context_material_authorize_v1(text,text,jsonb,jsonb,jsonb)'; END IF;
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid='private.fn_lf_capability_bind_core_v1(text,text,text,text,jsonb)'::regprocedure)
      IS DISTINCT FROM 'a0a745a00c2d9b1673aa63bd95d93f053f333cad91f0e46f2da60d92f6469e2c' THEN RAISE EXCEPTION 'PROFILE_CONTEXT_BIND_READBACK_MISMATCH:private.fn_lf_capability_bind_core_v1(text,text,text,text,jsonb)'; END IF;
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid='private.fn_lf_capability_bind_core_v1(text,text,text,text)'::regprocedure)
      IS DISTINCT FROM '9d763acce1c33c3c8c638fe8f73e2b4224fcbd150bdea5735f4bc5c51ea98432' THEN RAISE EXCEPTION 'PROFILE_CONTEXT_BIND_READBACK_MISMATCH:private.fn_lf_capability_bind_core_v1(text,text,text,text)'; END IF;
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid='private.lf_profile_context_material_bind_v1(text,text,jsonb,jsonb,jsonb)'::regprocedure)
      IS DISTINCT FROM '670ace17905bb77d7cf8fb08a34490f6951908b1d300a30a657312ab433f670a' THEN RAISE EXCEPTION 'PROFILE_CONTEXT_BIND_READBACK_MISMATCH:private.lf_profile_context_material_bind_v1(text,text,jsonb,jsonb,jsonb)'; END IF;
END $readback$;
COMMIT;
