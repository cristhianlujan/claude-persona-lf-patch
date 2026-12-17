-- One existing selector: scope currentness to the candidate set.
-- No new runtime function, entrypoint, policy or permission.
BEGIN;
DO $selector_scope$
DECLARE
  d text:=pg_get_functiondef('public.lf_profile_selector_semantic_prepare_v2(text,text,jsonb,jsonb)'::regprocedure);
  n integer;
  actor text;
  before_outputs jsonb;
  after_outputs jsonb;
BEGIN
  SELECT count(*),min(e.execution_id) INTO n,actor FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
    AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_profile_selector_scoped_currentness_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
  IF n<>1 OR public.lf_router_downstream_authority_validate_v1(actor)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
    RAISE EXCEPTION 'SELECTOR_SCOPE_TRAIN_REQUIRED';
  END IF;
  IF md5(d) IS DISTINCT FROM '2b853cb6d9d9da13c364b96d6842fca5' THEN RAISE EXCEPTION 'SELECTOR_SCOPE_PREIMAGE_DRIFT'; END IF;
  -- Healthy-catalog parity must be exact, not just an equal count.
  IF public.lf_profile_selector_catalog_v1()->>'all_canonical_descriptors_complete' IS DISTINCT FROM 'true' THEN
    RAISE EXCEPTION 'SELECTOR_SCOPE_HEALTHY_BASELINE_REQUIRED';
  END IF;
  before_outputs:=jsonb_build_array(
      public.lf_profile_selector_semantic_prepare_v2('J18: actualizar juez existente','PROGRAMACION',NULL::jsonb,NULL::jsonb),
      public.lf_profile_selector_semantic_prepare_v2('Revisar reglas de producto LF','PRODUCTO',NULL::jsonb,NULL::jsonb),
      public.lf_profile_selector_semantic_prepare_v2('Revisar trazabilidad operativa LF','OPERACIONES',NULL::jsonb,NULL::jsonb),
      public.lf_profile_selector_semantic_prepare_v2('Evaluar la solicitud y proponer ruta',NULL::text,NULL::jsonb,NULL::jsonb));
  EXECUTE $new_selector$
CREATE OR REPLACE FUNCTION public.lf_profile_selector_semantic_prepare_v2(p_literal_request text, p_channel text, p_derivation jsonb, p_stage1 jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
declare
  v_catalog jsonb; v_all jsonb; v_profiles jsonb; v_request_sha text; v_catalog_sha text;
  v_channel text:=nullif(btrim(coalesce(p_channel,'')),'');
  v_src text:=nullif(btrim(coalesce(p_derivation->>'source_execution_id','')),'');
  v_ok boolean; v_deriv jsonb:=NULL;
  v_asset text:=upper(nullif(btrim(coalesce(p_stage1#>>'{alcance,target_type}','')),''));
  v_entry text[]:='{}';
  v_next_stage jsonb:=NULL;
  v_source_output jsonb;
  v_source_profile text;
  v_redirect jsonb;
  v_fallback text;
begin
  if nullif(btrim(coalesce(p_literal_request,'')),'') is null then
    raise exception 'LF_PROFILE_SELECTOR_LITERAL_REQUEST_REQUIRED';
  end if;
  if v_channel is not null and v_channel not in ('PRODUCTO','PROGRAMACION','OPERACIONES') then
    raise exception 'LF_PROFILE_SELECTOR_CHANNEL_INVALID';
  end if;
  v_catalog:=public.lf_profile_selector_catalog_v1();
  if coalesce((v_catalog->>'selectable_profile_count')::integer,0)<=0
     or v_catalog->>'selection_mode'<>'DETERMINISTIC_DISCOVERY_ONLY'
     or coalesce((v_catalog->>'semantic_selection_performed')::boolean,true) is true
  then
    raise exception 'LF_PROFILE_SELECTOR_CATALOG_NOT_READY:%',left(v_catalog::text,1200);
  end if;
  v_request_sha:=encode(extensions.digest(convert_to(p_literal_request,'UTF8'),'sha256'),'hex');
  if v_src is not null then
    select true into v_ok
    from public.lf_operation_execution e
    join public.lf_profile_selector_policy_v1 sp on sp.profile_code=e.target_code
    where e.execution_id=v_src and e.operation_code='EJECUCION_PERFIL_LF' and e.status='COMPLETED'
      and e.request_sha256=v_request_sha
      and (
        sp.entry_policy='DIRECT'
        OR (
          sp.entry_policy='DERIVATION_ONLY'
          AND e.manifest#>>'{router_profile_handoff,profile_code}'=e.target_code
          AND e.manifest#>>'{router_profile_handoff,request_sha256}'=e.request_sha256
          AND e.manifest#>>'{router_profile_handoff,return_to_router_after_profile_result}'='true'
          AND e.manifest#>>'{router_profile_handoff,router_authorization_receipt,authority_ref}'='ROUTER_PROFILE_EXECUTION_AUTHORIZATION'
          AND e.manifest#>>'{router_profile_handoff,router_authorization_receipt,profile_code}'=e.target_code
          AND e.manifest#>>'{router_profile_handoff,router_authorization_receipt,request_sha256}'=e.request_sha256
          AND e.manifest#>>'{router_profile_handoff,router_authorization_receipt,fingerprint_sha256}'=
            encode(extensions.digest(convert_to(
              ((e.manifest#>'{router_profile_handoff,router_authorization_receipt}')-'fingerprint_sha256')::text,
              'UTF8'),'sha256'),'hex')
          AND e.manifest#>>'{router_profile_handoff,semantic_result,decision}'='RESOLVED'
          AND e.manifest#>>'{router_profile_handoff,semantic_result,positive_target_refs,0}'=e.target_code
        )
      );
    -- Only a source-bound completed run, with DIRECT or verified Router-derived authority.
    IF v_ok IS TRUE AND jsonb_typeof(p_derivation)='object'
       AND (SELECT count(*) FROM jsonb_object_keys(p_derivation))=1
    THEN
      v_deriv:=jsonb_build_object('source_execution_id',v_src);
    END IF;
  end if;
  -- Source identity was already checked above: COMPLETED, DIRECT and same request SHA.
  IF v_deriv IS NOT NULL THEN
    SELECT e.target_code,s.evidence_payload->'profile_output'
      INTO v_source_profile,v_source_output
    FROM public.lf_operation_execution e
    JOIN public.lf_operation_execution_steps s
      ON s.execution_id=e.execution_id AND s.step_id='execute_profile'
     AND s.status='STEP_PASS_WITH_EVIDENCE'
    WHERE e.execution_id=v_src AND e.status='COMPLETED';
    IF jsonb_typeof(v_source_output)='object' THEN
      v_redirect:=public.lf_profile_result_router_return_classify_v1(
        v_source_output,p_literal_request,v_src,v_source_profile);
      IF v_redirect->>'status'='RETURN_TO_ROUTER'
         AND v_redirect->>'redirect_kind'='PRODUCT_EXECUTOR_HANDOFF'
      THEN
        v_next_stage:=jsonb_build_object(
          'phase','EXECUTOR_BEFORE_QUALITY',
          'source_execution_id',v_src,
          'source_profile_code',v_source_profile,
          'solution_readiness',
          v_redirect#>>'{router_return_request,unresolved_payload,solution_readiness}',
          'source_output_sha256',
          v_redirect#>>'{router_return_request,unresolved_payload,upstream_profile_output_sha256}',
          'executor_selection_instruction','SELECT_SPECIALIST_IF_CURRENT_AND_APPLICABLE_ELSE_CONFIGURED_FALLBACK',
          'quality_allowed',false,
          'automatic_promotion_allowed',false
        );
        SELECT value->>'profile_code' INTO v_fallback
          FROM public.lf_router_architecture_config_v1
          WHERE config_key='FALLBACK_PROFILE';
        IF nullif(v_fallback,'') IS NULL THEN
          RAISE EXCEPTION 'PD_EXECUTOR_FALLBACK_CONFIG_MISSING';
        END IF;
      ELSIF v_redirect->>'status'='RETURN_TO_ROUTER'
            AND v_redirect->>'redirect_kind'='SYSTEMIC_REPAIR_EXECUTED_WITH_READBACK'
      THEN
        v_next_stage:=jsonb_build_object(
          'phase','QUALITY_ON_EXECUTED_ARTIFACT',
          'source_execution_id',v_src,
          'source_profile_code',v_source_profile,
          'quality_required',true,
          'automatic_promotion_allowed',false
        );
      END IF;
    END IF;
  END IF;
  select coalesce(jsonb_agg(p order by p->>'profile_code'),'[]'::jsonb) into v_all
  from jsonb_array_elements(v_catalog->'profiles') p
  where coalesce((p->>'selection_eligible')::boolean,false) is true
    and p->>'descriptor_status'='CURRENT' and jsonb_typeof(p->'descriptor')='object'
    and nullif(btrim(coalesce(p#>>'{descriptor,description}','')),'') is not null;
  if jsonb_array_length(v_all)<>coalesce((v_catalog->>'selectable_profile_count')::integer,-1) then
    raise exception 'LF_PROFILE_SELECTOR_PREPARE_CARDINALITY_DRIFT';
  end if;
  -- Perfiles que entran por AUTORIDAD: el tipo de activo que pide la solicitud tiene operaciones de escritura
  -- activas en la tabla de rutas, y NINGUN perfil de entrada directa tiene esa operacion en la matriz de autoridad.
  -- Entonces se ofrecen los perfiles de solo derivacion que si la tienen.
  if v_asset is not null and v_deriv is null then
    select coalesce(array_agg(distinct a.profile_code),'{}') into v_entry
    from public.lf_profile_write_authority_v1 a
    join public.lf_router_action_registry r on r.operation_code=a.operation_code
    join public.lf_profile_selector_policy_v1 sp on sp.profile_code=a.profile_code
    where a.status='ACTIVE' and r.status='ACTIVE' and r.write_allowed is true
      and r.asset_type=v_asset and sp.entry_policy='DERIVATION_ONLY'
      and not exists (
        select 1 from public.lf_profile_write_authority_v1 a2
        join public.lf_profile_selector_policy_v1 sp2 on sp2.profile_code=a2.profile_code
        where a2.operation_code=a.operation_code and a2.status='ACTIVE' and sp2.entry_policy='DIRECT');
  end if;
  select coalesce(jsonb_agg(p order by p->>'profile_code'),'[]'::jsonb) into v_profiles
  from jsonb_array_elements(v_catalog->'profiles') p
  where nullif(p->>'canonical_profile_key','') is not null
    and nullif(p->>'entry_policy','') is not null
    and (v_channel is null or (p->'channels') ? v_channel)
    and (
      v_next_stage IS NULL
      OR (
        v_next_stage->>'phase'='EXECUTOR_BEFORE_QUALITY'
        AND (
          (v_next_stage->>'solution_readiness'='MISSING_EXECUTABLE_PACKAGE'
           AND p->>'profile_code'=v_fallback)
          OR
          (v_next_stage->>'solution_readiness'='PROPOSED_IMPLEMENTATION_PACKAGE'
           AND p->>'canonical_profile_key' NOT IN ('product_director_lf','quality_pack'))
        )
      )
      OR (v_next_stage->>'phase'='QUALITY_ON_EXECUTED_ARTIFACT'
          AND p->>'canonical_profile_key'='quality_pack')
    )
    and (
      -- Temporary owner for INITIAL programming requests only, not a new
      -- entrypoint. Preserve the actual DERIVATION_ONLY policy; admission and
      -- every business/write action are still governed by their own contracts.
      (v_channel='PROGRAMACION' AND v_deriv IS NULL
        AND p->>'profile_code'='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF'
        AND p->>'entry_policy'='DERIVATION_ONLY'
        AND EXISTS (
          SELECT 1 FROM public.lf_profile_write_authority_v1 a
          WHERE a.profile_code=p->>'profile_code'
            AND a.operation_code='EJECUCION_PERFIL_LF'
            AND a.status='ACTIVE'
        )
      )
      OR
      -- Do not intercept valid derived returns or change other channels.
      ((v_channel IS DISTINCT FROM 'PROGRAMACION' OR v_deriv IS NOT NULL)
        AND (p->>'entry_policy'='DIRECT' OR v_deriv IS NOT NULL
             OR (p->>'profile_code')=ANY(v_entry))
      )
    );
  -- Apply the existing route/policy filters once, then fail closed only for
  -- relevant canonical descriptors. Never offer a stale candidate or use
  -- another profile as a substitute when a relevant competitor is unknown.
  if exists (select 1 from jsonb_array_elements(v_profiles) p
             where p->>'descriptor_status' is distinct from 'CURRENT'
                or jsonb_typeof(p->'descriptor') is distinct from 'object'
                or nullif(btrim(coalesce(p#>>'{descriptor,description}','')),'') is null)
  then
    raise exception 'LF_PROFILE_SELECTOR_CATALOG_NOT_READY:%',
      (select jsonb_build_object('scope','RELEVANT_PROFILE_SET','channel',v_channel,
         'profiles',jsonb_agg(jsonb_build_object('profile_code',p->>'profile_code',
                                                'descriptor_status',p->>'descriptor_status')
                              order by p->>'profile_code'))
       from jsonb_array_elements(v_profiles) p
       where p->>'descriptor_status' is distinct from 'CURRENT'
          or jsonb_typeof(p->'descriptor') is distinct from 'object'
          or nullif(btrim(coalesce(p#>>'{descriptor,description}','')),'') is null);
  end if;
  -- Preserve the original eligibility and source-currentness check without
  -- duplicating the route/policy predicates or introducing another selector.
  select coalesce(jsonb_agg(p order by p->>'profile_code'),'[]'::jsonb) into v_profiles
  from jsonb_array_elements(v_profiles) p
  where p in (select a from jsonb_array_elements(v_all) a);
  v_catalog_sha:=encode(extensions.digest(convert_to(v_profiles::text,'UTF8'),'sha256'),'hex');
  return jsonb_build_object(
    'schema_version','LF_PROFILE_SELECTOR_SEMANTIC_REQUEST_V1','selector','PROFILE_SELECTOR_LF',
    'literal_request',p_literal_request,'request_sha256',v_request_sha,'channel',v_channel,'derivation',v_deriv,
    'catalog_schema_version',v_catalog->>'schema_version','catalog_sha256',v_catalog_sha,
    'catalog_profile_count',jsonb_array_length(v_profiles),'candidate_profiles',v_profiles,
    'authority_entry_profiles',to_jsonb(v_entry),'authority_asset_type',v_asset,
    'allowed_decisions',jsonb_build_array('SELECTED','AMBIGUOUS','NO_MATCH'),
    'semantic_rules',jsonb_build_array('COMPARE_LITERAL_REQUEST_AGAINST_ALL_CANDIDATE_DESCRIPTORS','DO_NOT_PRESELECT_BY_KEYWORD_OR_PROFILE_NAME','USE_ONLY_DECLARED_DESCRIPTOR_EVIDENCE','SELECTED_REQUIRES_ONE_PROFILE','AMBIGUOUS_REQUIRES_TWO_OR_MORE_MATERIAL_CANDIDATES','NO_MATCH_WHEN_NO_DECLARED_PROFILE_CAPABILITY_FITS','NO_ROUTE_OR_EFFECT_AUTHORITY','CANDIDATES_ALREADY_FILTERED_BY_CHANNEL_AND_ENTRY_POLICY','MUTATION_REQUESTS_SELECT_ANALYSIS_PROFILE_FIRST'),
    'semantic_output_contract',jsonb_build_object('decision','SELECTED|AMBIGUOUS|NO_MATCH','selected_profile_code','string|null','ambiguous_profile_codes','array<string>','reason','non-empty string',
      'evidence_refs',jsonb_build_array(jsonb_build_object('profile_code','candidate profile code','kind','selection_evidence.kind','source_section','selection_evidence.source_section')),'material_ambiguities','array<object>'),
    'derivation_next_stage',v_next_stage,
    'configured_fallback_profile',CASE WHEN v_next_stage->>'phase'='EXECUTOR_BEFORE_QUALITY'
      THEN v_fallback ELSE NULL END,
    'route_authority',false,'effect_authority',false,'downstream_execution_allowed',false);
end $function$

$new_selector$;
  after_outputs:=jsonb_build_array(
      public.lf_profile_selector_semantic_prepare_v2('J18: actualizar juez existente','PROGRAMACION',NULL::jsonb,NULL::jsonb),
      public.lf_profile_selector_semantic_prepare_v2('Revisar reglas de producto LF','PRODUCTO',NULL::jsonb,NULL::jsonb),
      public.lf_profile_selector_semantic_prepare_v2('Revisar trazabilidad operativa LF','OPERACIONES',NULL::jsonb,NULL::jsonb),
      public.lf_profile_selector_semantic_prepare_v2('Evaluar la solicitud y proponer ruta',NULL::text,NULL::jsonb,NULL::jsonb));
  IF before_outputs IS DISTINCT FROM after_outputs THEN
    RAISE EXCEPTION 'SELECTOR_SCOPE_HEALTHY_PARITY_FAILED';
  END IF;
END
$selector_scope$;
COMMIT;
