BEGIN;
-- Candidate: step 45, optional family reuse; no Router or publication change.
DO $predecessor$
BEGIN
 IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
     WHERE oid=to_regprocedure('public.lf_profile_execution_context_admission_v1(text)'))
     IS DISTINCT FROM '332c3c73865be7af3419ce1e1c7fc4077206a1f95f2da80087e83bb381f92b91' THEN
   RAISE EXCEPTION 'Rebase context admission against its current definition before retrying';
 END IF;
END
$predecessor$;
CREATE OR REPLACE FUNCTION public.lf_profile_execution_context_admission_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'extensions'
AS $function$
declare
  e public.lf_operation_execution%rowtype;
  prior public.lf_operation_execution_steps%rowtype;
  prior_binding public.lf_operation_step_judge_bindings%rowtype;
  existing public.lf_operation_execution_steps%rowtype;
  context_binding public.lf_operation_step_judge_bindings%rowtype;
  family jsonb;
  target_kind text;
  compiled jsonb;
  receipt jsonb;
  event_id bigint;
  budget_event_id bigint;
  digest text;
  resolver_version text;
begin
  if nullif(btrim(coalesce(p_execution_id,'')),'') is null then
    raise exception 'BLOCK_PROFILE_CONTEXT_EXECUTION_ID_REQUIRED';
  end if;

  select * into e
  from public.lf_operation_execution
  where execution_id=p_execution_id;

  if not found
     or e.operation_code<>'EJECUCION_PERFIL_LF'
     or e.target_type<>'PERFIL'
     or e.status<>'IN_PROGRESS' then
    raise exception 'BLOCK_PROFILE_CONTEXT_EXECUTION_BINDING_INVALID:%',p_execution_id;
  end if;

  select * into context_binding
  from public.lf_operation_step_judge_bindings
  where operation_code='EJECUCION_PERFIL_LF'
    and step_id='context_admission'
    and status='ACTIVE_ENFORCEMENT';

  select * into existing
  from public.lf_operation_execution_steps
  where execution_id=p_execution_id and step_id='context_admission';

  if found and existing.status=context_binding.clean_result_value then
    return existing.evidence_payload||jsonb_build_object('replay',true);
  end if;

  select * into prior_binding
  from public.lf_operation_step_judge_bindings
  where operation_code='EJECUCION_PERFIL_LF'
    and step_id='input_validate'
    and status='ACTIVE_ENFORCEMENT';

  select * into prior
  from public.lf_operation_execution_steps
  where execution_id=p_execution_id and step_id='input_validate';

  if not found or prior.status<>prior_binding.clean_result_value then
    raise exception 'BLOCK_PROFILE_CONTEXT_INPUT_VALIDATE_NOT_CLEAN:%',p_execution_id;
  end if;

  select version_normalizada into resolver_version
  from public.v_lf_fuente_operativa
  where codigo_activo='EVIDENCE_RESOLVER_REGISTRY'
    and estado_operativo='ACTIVO';

  if resolver_version is null then
    raise exception 'BLOCK_PROFILE_CONTEXT_JIT_RESOLVER_NOT_CURRENT';
  end if;

  target_kind:=upper(nullif(btrim(prior.evidence_payload#>>'{resolved_scope,target_type}'),''));
  IF target_kind IS NOT NULL AND EXISTS (
    SELECT FROM public.lf_skill_selector_policy_v1 p
    WHERE p.applicability_contract->>'context_catalog'='family_reuse_catalog' AND p.required_operation=e.operation_code
      AND p.enabled AND jsonb_typeof(p.applicability_contract->'target_types')='array'
      GROUP BY p.required_operation HAVING NOT bool_or((p.applicability_contract->'target_types') ? target_kind)
  ) THEN
    family:=jsonb_build_object('schema_version','LF_FAMILY_SOURCE_CATALOG_REFERENCE_V1',
      'status','SKIPPED','reason','TARGET_TYPE_NOT_APPLICABLE','target_type',target_kind,
      'execution_id',p_execution_id,'source_count',0,'sources','[]'::jsonb,'family_closure_verified',false);
  ELSE
    family:=public.lf_input_family_catalog_context_for_run_v1(p_execution_id);
    IF family->>'status'='SCREEN_NOT_RESOLVED' AND target_kind IN ('PANTALLA','SCREEN')
       -- The catalog is an optional source of reuse, not the authority for a
       -- new/unregistered subject. Only accept the recorded, validated finding.
       AND EXISTS (
         SELECT 1 FROM public.lf_skill_selector_policy_v1 p
         WHERE p.required_operation=e.operation_code AND p.profile_code=e.target_code
           AND p.enabled
           AND p.applicability_contract @> '{"context_catalog":"family_reuse_catalog","no_content_block_of_profile":true}'::jsonb
           AND (p.applicability_contract->'target_types') ? target_kind
       )
       AND NOT EXISTS (
         SELECT 1 FROM public.lf_skill_selector_policy_v1 p
         WHERE p.required_operation=e.operation_code AND p.profile_code=e.target_code
           AND p.enabled AND p.applicability_contract->>'context_catalog'='family_reuse_catalog'
           AND (p.applicability_contract->'target_types') ? target_kind
           AND p.applicability_contract->'no_content_block_of_profile' IS DISTINCT FROM 'true'::jsonb
       )
       AND prior.evidence_payload @> '{"server_validated":true,"mutation_authorized":false,"production_authorized":false,"promotion_authorized":false,"resolved_scope":{"resolution_status":"NO_MATCH","resolution_method":"GOVERNED_SEMANTIC_NO_MATCH_FINDING","resolved_screen_code":null}}'::jsonb
       AND e.manifest @> '{"read_only":true,"no_write":true,"governed_repair_write":false,"router_profile_handoff":{"effect_authority":false},"screen_selection_result":{"decision":"NO_MATCH","selected_screen_code":null,"material_ambiguities":[]},"screen_selection_validation":{"status":"VALID","decision":"NO_MATCH","route_authority":false,"effect_authority":false,"selected_screen_code":null,"blocking_codes":[]}}'::jsonb
       AND e.manifest#>'{screen_selection_result,material_ambiguities}'='[]'::jsonb
       AND e.manifest#>'{screen_selection_validation,blocking_codes}'='[]'::jsonb
       AND e.manifest->>'screen_selection_bound_by'=p_execution_id
       AND (e.manifest#>>'{screen_selection_result,semantic_receipt_sha256}') ~ '^[0-9a-f]{64}$'
       AND (e.manifest#>>'{screen_selection_result,catalog_sha256}') ~ '^[0-9a-f]{64}$'
       AND (e.manifest#>>'{screen_selection_result,request_sha256}') ~ '^[0-9a-f]{64}$'
       AND e.manifest#>>'{screen_selection_result,catalog_sha256}'=e.manifest#>>'{screen_selection_validation,catalog_sha256}'
       AND e.manifest#>>'{screen_selection_result,request_sha256}'=e.manifest#>>'{screen_selection_validation,request_sha256}'
       AND e.manifest#>>'{screen_selection_result,catalog_sha256}'=e.manifest->>'screen_selection_catalog_sha256'
       AND e.manifest#>>'{screen_selection_result,request_sha256}'=e.manifest->>'screen_selection_request_sha256'
       AND prior.evidence_payload#>'{resolved_scope,screen_selection_findings}' @>
           jsonb_build_array(jsonb_build_object('code','SCREEN_SEMANTIC_NO_MATCH',
             'evidence',e.manifest->'screen_selection_result',
             'production_authorized',false,'owner_decision_required',false))
       AND jsonb_typeof(prior.evidence_payload#>'{resolved_scope,screen_selection_findings}')='array'
       AND jsonb_array_length(CASE WHEN jsonb_typeof(prior.evidence_payload#>'{resolved_scope,screen_selection_findings}')='array'
           THEN prior.evidence_payload#>'{resolved_scope,screen_selection_findings}' ELSE '[]'::jsonb END)=1
       -- JSON containment of an object alone is not equality; bind exact receipt.
       AND prior.evidence_payload#>'{resolved_scope,screen_selection_findings,0,evidence}'=e.manifest->'screen_selection_result'
    THEN
      family:=jsonb_build_object('schema_version','LF_FAMILY_SOURCE_CATALOG_REFERENCE_V1',
        'status','SKIPPED','reason','GOVERNED_SCREEN_NO_MATCH','target_type',target_kind,
        'execution_id',p_execution_id,'source_count',0,'sources','[]'::jsonb,'family_closure_verified',false,
        'screen_selection_receipt_sha256',e.manifest#>>'{screen_selection_result,semantic_receipt_sha256}');
    ELSIF family->>'status'='SCREEN_NOT_RESOLVED' OR family IS NULL THEN
      RETURN jsonb_build_object('status','BLOCKED','blocking_code','SCREEN_NOT_RESOLVED',
        'next_action','RESOLVE_SCREEN_AND_RETRY_SAME_STEP','server_validated',false,'family_reuse_catalog',family);
    END IF;
  END IF;

  compiled:=public.fn_lf_router_preflight_v1(p_execution_id);

  if coalesce(compiled->>'status','')<>'READY'
     or compiled->>'blocking_code' is not null
     or coalesce(compiled#>>'{context_budget,status}','')='RED'
     or coalesce((compiled#>>'{delivery,jit_only}')::boolean,false) is not true
     or coalesce((compiled#>>'{delivery,policy_payloads}')::boolean,true) is not false
     or coalesce((compiled#>>'{delivery,full_ekb_entries}')::boolean,true) is not false
     or coalesce((compiled#>>'{delivery,full_readmes}')::boolean,true) is not false
     or jsonb_typeof(compiled->'lazy_refs')<>'object'
  then
    return jsonb_build_object(
      'status','BLOCKED',
      'blocking_code',coalesce(compiled->>'blocking_code','BLOCK_PROFILE_CONTEXT_ADMISSION_NOT_READY'),
      'compiled_context',compiled,
      'server_validated',false
    );
  end if;

  event_id:=(compiled->>'evento_id')::bigint;
  budget_event_id:=(compiled->>'context_budget_event_id')::bigint;

  select payload->'context_receipt' into receipt
  from public.lf_eventos
  where id=event_id
    and created_by_execution_id=p_execution_id
    and payload->>'producer'='fn_lf_router_preflight_v1';

  if receipt is null then
    raise exception 'BLOCK_PROFILE_CONTEXT_EVENT_READBACK_MISSING:%',event_id;
  end if;

  if not exists (
    select 1
    from private.lf_context_budget_events_v2
    where id=budget_event_id
      and execution_id=p_execution_id
      and evidence_event_id=event_id
      and context_status in ('GREEN','YELLOW')
  ) then
    raise exception 'BLOCK_PROFILE_CONTEXT_BUDGET_READBACK_MISSING:%',budget_event_id;
  end if;

  digest:='sha256:'||encode(
    extensions.digest(convert_to(receipt::text,'UTF8'),'sha256'),'hex'
  );

  return jsonb_build_object(
    'status','READY',
    'blocking_code',null,
    'server_validated',true,
    'compiler_ref','public.fn_lf_router_preflight_v1',
    'context_event_id',event_id,
    'context_budget_event_id',budget_event_id,
    'context_receipt_ref','supabase://public.lf_eventos/'||event_id::text||'#context_receipt',
    'context_receipt_digest',digest,
    'context_budget_status',receipt#>>'{context_budget,status}',
    'context_capsule_estimated_tokens',(receipt#>>'{context_budget,estimated_tokens}')::bigint,
    'context_capsule_bytes',octet_length(receipt::text),
    'soft_limit_tokens',(receipt#>>'{context_budget,soft_limit_tokens}')::bigint,
    'hard_limit_tokens',(receipt#>>'{context_budget,hard_limit_tokens}')::bigint,
    'family_reuse_catalog',family,
    'delivery',receipt->'delivery',
    'lazy_refs',receipt->'lazy_refs',
    'profile_source_mode','JIT_BY_REF',
    'jit_resolver_ref','supabase://public.v_lf_fuente_operativa/EVIDENCE_RESOLVER_REGISTRY',
    'jit_resolver_version',resolver_version,
    'context_capsule',receipt,
    'replay',false
  );
end
$function$
;
COMMIT;
