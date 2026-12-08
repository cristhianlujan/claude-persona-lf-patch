-- Isolated PG17 regression. Actual live selector preimage; synthetic catalog only.
-- Never execute this fixture against a shared or production database.
\set ON_ERROR_STOP on
DO $$ BEGIN
  IF current_database()<>'lf_selector_scope_sandbox' OR current_setting('server_version_num')::int/10000<>17 THEN
    RAISE EXCEPTION 'DISPOSABLE_PG17_REQUIRED';
  END IF;
END $$;
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE TABLE public.lf_operation_execution (
  execution_id text PRIMARY KEY, operation_code text, status text, request_sha256 text,
  target_code text, target_type text, target_repo text, target_path text, manifest jsonb
);
CREATE TABLE public.lf_operation_execution_steps (execution_id text, step_id text, status text, evidence_payload jsonb);
CREATE TABLE public.lf_profile_selector_policy_v1 (profile_code text, entry_policy text);
CREATE TABLE public.lf_profile_write_authority_v1 (profile_code text, operation_code text, status text);
CREATE TABLE public.lf_router_action_registry (operation_code text, asset_type text, write_allowed boolean, status text);
CREATE TABLE public.fixture_profiles (profile_code text PRIMARY KEY, channels jsonb, entry_policy text, descriptor_status text);
INSERT INTO public.fixture_profiles VALUES
 ('PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','["PRODUCTO","PROGRAMACION","OPERACIONES"]','DERIVATION_ONLY','CURRENT'),
 ('P-PRODUCTO','["PRODUCTO"]','DIRECT','CURRENT'),
 ('P-OPERACIONES','["OPERACIONES"]','DIRECT','CURRENT'),
 ('P-UI','["PRODUCTO","PROGRAMACION"]','DIRECT','CURRENT');
INSERT INTO public.lf_profile_selector_policy_v1 SELECT profile_code,entry_policy FROM public.fixture_profiles;
INSERT INTO public.lf_profile_write_authority_v1 VALUES ('PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','EJECUCION_PERFIL_LF','ACTIVE');
CREATE FUNCTION public.lf_profile_selector_catalog_v1() RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT jsonb_build_object('schema_version','LF_PROFILE_SELECTOR_CATALOG_V1',
    'selection_mode','DETERMINISTIC_DISCOVERY_ONLY','semantic_selection_performed',false,
    'selectable_profile_count',count(*) FILTER(WHERE descriptor_status='CURRENT'),
    'all_canonical_descriptors_complete',bool_and(descriptor_status='CURRENT'),
    'profiles',jsonb_agg(jsonb_build_object('profile_code',profile_code,
      'canonical_profile_key',lower(profile_code),'channels',channels,'entry_policy',entry_policy,
      'descriptor_status',descriptor_status,'selection_eligible',descriptor_status='CURRENT',
      'descriptor',CASE WHEN descriptor_status='DESCRIPTOR_MISSING' THEN NULL ELSE jsonb_build_object('description','synthetic test descriptor') END)
      ORDER BY profile_code))
  FROM public.fixture_profiles;
$$;
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(p_actor text) RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT jsonb_build_object('code',CASE WHEN EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=p_actor AND manifest->>'producer'='lf-migration-merge-train') THEN 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' ELSE 'INVALID' END)
$$;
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
  if coalesce((v_catalog->>'all_canonical_descriptors_complete')::boolean,false) is not true
     or coalesce((v_catalog->>'selectable_profile_count')::integer,0)<=0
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
  from jsonb_array_elements(v_all) p
  where (v_channel is null or (p->'channels') ? v_channel)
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
;
DO $$ BEGIN
  IF md5(pg_get_functiondef('public.lf_profile_selector_semantic_prepare_v2(text,text,jsonb,jsonb)'::regprocedure))<>'2b853cb6d9d9da13c364b96d6842fca5' THEN RAISE EXCEPTION 'FIXTURE_PREIMAGE_MISMATCH'; END IF;
END $$;
CREATE TEMP TABLE baseline AS
SELECT public.lf_profile_selector_semantic_prepare_v2('request',c,NULL::jsonb,NULL::jsonb) r,c
FROM (VALUES ('PROGRAMACION'::text),('PRODUCTO'),('OPERACIONES'),(NULL)) s(c);
-- Bind a synthetic Train execution to the exact candidate basename, even after retimestamping.
INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_type,target_repo,target_code,target_path,manifest)
VALUES (concat('EXEC-DB-TRAIN-PR1-',left(:'migration_code',14),'-R1'),'ACTUALIZACION_DB_LF','IN_PROGRESS','MIGRATION','cristhianlujan/claude-persona-lf-patch',:'migration_code','supabase/migrations/'||:'migration_code'||'.sql','{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1"}');
\i :migration
DO $tests$
DECLARE r jsonb; row record; blocked boolean;
BEGIN
  FOR row IN SELECT * FROM baseline LOOP
    IF public.lf_profile_selector_semantic_prepare_v2('request',row.c,NULL::jsonb,NULL::jsonb) IS DISTINCT FROM row.r THEN
      RAISE EXCEPTION 'HEALTHY_PARITY_FAILED:%',row.c;
    END IF;
  END LOOP;
  RAISE NOTICE 'PASS_HEALTHY_PARITY_4';
  UPDATE public.fixture_profiles SET descriptor_status='STALE_SOURCE_CHANGED' WHERE profile_code='P-PRODUCTO';
  r:=public.lf_profile_selector_semantic_prepare_v2('request','PROGRAMACION',NULL::jsonb,NULL::jsonb);
  IF r IS DISTINCT FROM (SELECT b.r FROM baseline b WHERE c='PROGRAMACION') THEN RAISE EXCEPTION 'UNRELATED_PRODUCT_STALE_CHANGED_PROGRAMMING'; END IF;
  r:=public.lf_profile_selector_semantic_prepare_v2('request','OPERACIONES',NULL::jsonb,NULL::jsonb);
  IF r IS DISTINCT FROM (SELECT b.r FROM baseline b WHERE c='OPERACIONES') THEN RAISE EXCEPTION 'UNRELATED_PRODUCT_STALE_CHANGED_OPERATIONS'; END IF;
  blocked:=false;
  BEGIN PERFORM public.lf_profile_selector_semantic_prepare_v2('request','PRODUCTO',NULL::jsonb,NULL::jsonb);
  EXCEPTION WHEN raise_exception THEN
    blocked:=SQLERRM LIKE 'LF_PROFILE_SELECTOR_CATALOG_NOT_READY:%' AND SQLERRM LIKE '%P-PRODUCTO%' AND SQLERRM LIKE '%RELEVANT_PROFILE_SET%';
  END;
  IF NOT blocked THEN RAISE EXCEPTION 'RELEVANT_STALE_NOT_BLOCKED'; END IF;
  RAISE NOTICE 'PASS_ISOLATE_UNRELATED_AND_BLOCK_RELEVANT';
  UPDATE public.fixture_profiles SET descriptor_status='CURRENT' WHERE profile_code='P-PRODUCTO';
  UPDATE public.fixture_profiles SET descriptor_status='STALE_SOURCE_CHANGED' WHERE profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF';
  r:=public.lf_profile_selector_semantic_prepare_v2('request','PRODUCTO',NULL::jsonb,NULL::jsonb);
  IF r IS DISTINCT FROM (SELECT b.r FROM baseline b WHERE c='PRODUCTO') THEN RAISE EXCEPTION 'REPAIRER_STALE_CHANGED_DIRECT_PRODUCT'; END IF;
  blocked:=false;
  BEGIN PERFORM public.lf_profile_selector_semantic_prepare_v2('request','PROGRAMACION',NULL::jsonb,NULL::jsonb);
  EXCEPTION WHEN raise_exception THEN blocked:=SQLERRM LIKE 'LF_PROFILE_SELECTOR_CATALOG_NOT_READY:%' AND SQLERRM LIKE '%PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF%'; END;
  IF NOT blocked THEN RAISE EXCEPTION 'REPAIRER_STALE_WRONG_SUBSTITUTE_ALLOWED'; END IF;
  RAISE NOTICE 'PASS_REPAIRER_STALE_NO_WRONG_SUBSTITUTE';
  -- An authentic same-request derived return can make the Reparador relevant.
  INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,request_sha256,target_code,manifest)
  VALUES ('EXEC-DERIVED','EJECUCION_PERFIL_LF','COMPLETED',encode(extensions.digest(convert_to('request','UTF8'),'sha256'),'hex'),'P-UI','{}');
  blocked:=false;
  BEGIN PERFORM public.lf_profile_selector_semantic_prepare_v2('request','PRODUCTO','{"source_execution_id":"EXEC-DERIVED"}'::jsonb,NULL::jsonb);
  EXCEPTION WHEN raise_exception THEN blocked:=SQLERRM LIKE 'LF_PROFILE_SELECTOR_CATALOG_NOT_READY:%' AND SQLERRM LIKE '%PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF%'; END;
  IF NOT blocked THEN RAISE EXCEPTION 'DERIVED_RELEVANT_STALE_NOT_BLOCKED'; END IF;
  r:=public.lf_profile_selector_semantic_prepare_v2('request altered','PRODUCTO','{"source_execution_id":"EXEC-DERIVED"}'::jsonb,NULL::jsonb);
  IF r->'derivation' IS DISTINCT FROM 'null'::jsonb OR r->>'effect_authority'<>'false' THEN RAISE EXCEPTION 'FORGED_DERIVATION_OR_AUTHORITY'; END IF;
  RAISE NOTICE 'PASS_DERIVATION_BOUND_AND_NO_AUTHORITY';
  UPDATE public.fixture_profiles SET descriptor_status='CURRENT' WHERE profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF';
  UPDATE public.fixture_profiles SET descriptor_status='DESCRIPTOR_MISSING' WHERE profile_code='P-OPERACIONES';
  blocked:=false;
  BEGIN PERFORM public.lf_profile_selector_semantic_prepare_v2('request','OPERACIONES',NULL::jsonb,NULL::jsonb);
  EXCEPTION WHEN raise_exception THEN blocked:=SQLERRM LIKE 'LF_PROFILE_SELECTOR_CATALOG_NOT_READY:%' AND SQLERRM LIKE '%P-OPERACIONES%'; END;
  IF NOT blocked THEN RAISE EXCEPTION 'MISSING_RELEVANT_NOT_BLOCKED'; END IF;
  IF public.lf_profile_selector_semantic_prepare_v2('request','PROGRAMACION',NULL::jsonb,NULL::jsonb) IS DISTINCT FROM (SELECT b.r FROM baseline b WHERE c='PROGRAMACION') THEN RAISE EXCEPTION 'MISSING_UNRELATED_BLOCKED'; END IF;
  UPDATE public.fixture_profiles SET descriptor_status='CURRENT' WHERE profile_code='P-OPERACIONES';
  FOR row IN SELECT * FROM baseline LOOP
    IF public.lf_profile_selector_semantic_prepare_v2('request',row.c,NULL::jsonb,NULL::jsonb) IS DISTINCT FROM row.r THEN RAISE EXCEPTION 'RECOVERY_PARITY_FAILED'; END IF;
  END LOOP;
  RAISE NOTICE 'PASS_MISSING_AND_RECOVERY';
  RAISE NOTICE 'LF_SELECTOR_SCOPED_CURRENTNESS_PG17_PASS';
END
$tests$;
