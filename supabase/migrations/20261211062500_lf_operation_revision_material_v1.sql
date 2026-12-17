-- Record immutable operation material in the existing modular registry. Pins still carry exact compact hashes.
BEGIN;
DO $guard$
BEGIN
  IF NOT EXISTS (
    SELECT FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF'
      AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
      AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
      AND e.target_code ~ '^[0-9]{14}_lf_operation_revision_material_v1$'
      AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
      AND e.manifest->>'producer'='lf-migration-merge-train'
      AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
      AND public.lf_router_downstream_authority_validate_v1(e.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID'
  ) THEN RAISE EXCEPTION 'OPERATION_REVISION_MATERIAL_TRAIN_REQUIRED'; END IF;
  IF
    (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_operation_revision_sha256_v1(text)'::regprocedure) IS DISTINCT FROM '7fb14f8a6aac26c7ca838b93510646f9'
 OR     (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.lf_operation_stage_contract_readback_v1(jsonb)'::regprocedure) IS DISTINCT FROM '1beb6b478d3ec96e228b642c7af45786'
 OR     (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.lf_component_type_bound_v1(text)'::regprocedure) IS DISTINCT FROM 'f24731d2891f76bc2a5bfabb0786640f'
 OR     (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.lf_component_revision_admit_v1()'::regprocedure) IS DISTINCT FROM '6d64d4737931d8a01d8223bdfad1e6fb'
 OR     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_component_readback_v1(text,jsonb,jsonb)'::regprocedure) IS DISTINCT FROM '48d6a943a3880d2b367274dccc364791'
  THEN RAISE EXCEPTION 'OPERATION_REVISION_MATERIAL_SOURCE_DRIFT'; END IF;
END $guard$;

CREATE FUNCTION private.lf_operation_revision_material_v1(p_operation_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  r public.lf_operation_registry%rowtype;
BEGIN
  SELECT * INTO r FROM public.lf_operation_registry WHERE operation_code=p_operation_code;
  IF NOT FOUND THEN RAISE EXCEPTION 'LF_OPERATION_REVISION_TARGET_MISSING:%',p_operation_code; END IF;
  RETURN jsonb_build_object(
    'registry',to_jsonb(r)-ARRAY['status','lifecycle_state_code','version','notes','created_at','updated_at',
      'created_by_execution_id','updated_by_execution_id'],
    'contracts',coalesce((SELECT jsonb_agg(to_jsonb(c)-ARRAY['created_at','updated_at','created_by_execution_id',
      'updated_by_execution_id'] ORDER BY c.contract_code) FROM public.lf_operation_contracts c
      WHERE c.operation_code=p_operation_code AND c.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),
    'steps',coalesce((SELECT jsonb_agg(to_jsonb(s)-ARRAY['created_at','updated_at','created_by_execution_id',
      'updated_by_execution_id'] ORDER BY coalesce(s.execution_order,s.step_order),s.step_id)
      FROM public.lf_operation_step_contracts s
      WHERE s.operation_code=p_operation_code AND s.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),
    'judges',coalesce((SELECT jsonb_agg(to_jsonb(j)-ARRAY['created_at','updated_at','created_by_execution_id',
      'updated_by_execution_id'] ORDER BY j.judge_code) FROM public.lf_operation_judges j
      WHERE j.operation_code=p_operation_code AND j.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),
    'router',coalesce((SELECT jsonb_agg(to_jsonb(a)-ARRAY['created_at','updated_at'] ORDER BY a.asset_type,a.action_code)
      FROM public.lf_router_action_registry a WHERE a.operation_code=p_operation_code AND a.status='ACTIVE'),'[]'::jsonb)
  );
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_operation_revision_sha256_v1(p_operation_code text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
BEGIN
  RETURN encode(extensions.digest(convert_to(private.lf_operation_revision_material_v1(p_operation_code)::text,'UTF8'),'sha256'),'hex');
END
$function$;

-- Archive component material without taking part in executable component dispatch.
ALTER TABLE private.lf_component_types_v1
  ADD COLUMN execution_supported boolean NOT NULL DEFAULT true,
  ALTER COLUMN qualification_subject_type DROP NOT NULL,
  ALTER COLUMN contract_resolver DROP NOT NULL,
  ALTER COLUMN implementation_validator DROP NOT NULL,
  ALTER COLUMN consumer_scope_resolver DROP NOT NULL,
  ALTER COLUMN pin_adapter DROP NOT NULL,
  ADD CONSTRAINT lf_component_types_dispatch_shape_v1 CHECK (
    (execution_supported AND qualification_subject_type IS NOT NULL AND contract_resolver IS NOT NULL
      AND implementation_validator IS NOT NULL AND consumer_scope_resolver IS NOT NULL AND pin_adapter IS NOT NULL)
    OR (NOT execution_supported AND qualification_subject_type IS NULL AND contract_resolver IS NULL
      AND implementation_validator IS NULL AND consumer_scope_resolver IS NULL AND pin_adapter IS NULL)
  );
INSERT INTO private.lf_component_types_v1(component_type,execution_supported) VALUES ('OPERATION',false);

CREATE OR REPLACE FUNCTION private.lf_component_type_bound_v1(p_type text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE t private.lf_component_types_v1;
BEGIN
  SELECT * INTO t FROM private.lf_component_types_v1 WHERE component_type = p_type;
  IF NOT FOUND OR NOT t.execution_supported THEN RETURN NULL; END IF;
  IF p_type = 'EVALUATOR'
     AND t.contract_resolver = 'private.lf_evaluator_contract_v1(text)'::regprocedure
     AND t.implementation_validator = 'private.lf_evaluator_implementation_valid_v1(jsonb)'::regprocedure
     AND t.consumer_scope_resolver = 'private.lf_evaluator_scope_v1(text)'::regprocedure
     AND t.pin_adapter = 'private.lf_evaluator_apply_v1(jsonb,text,jsonb)'::regprocedure THEN
    RETURN true;
  END IF;
  RAISE EXCEPTION 'LF_COMPONENT_DISPATCH_UNBOUND:%', p_type;
END $function$
;

CREATE OR REPLACE FUNCTION private.lf_component_revision_admit_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE ok boolean;
BEGIN
  IF NEW.component_type='OPERATION'
     AND EXISTS (SELECT FROM private.lf_component_types_v1 WHERE component_type='OPERATION' AND NOT execution_supported)
  THEN
    IF NEW.implementation IS DISTINCT FROM '{"schema_version":"LF_OPERATION_REVISION_MATERIAL_V1"}'::jsonb
       OR NEW.contract IS DISTINCT FROM private.lf_operation_revision_material_v1(NEW.component_code)
    THEN RAISE EXCEPTION 'OPERATION_REVISION_ARCHIVE_PREIMAGE_MISMATCH:%',NEW.component_code; END IF;
    RETURN NEW;
  END IF;
  IF private.lf_component_type_bound_v1(NEW.component_type) IS NULL THEN
    RAISE EXCEPTION 'LF_COMPONENT_TYPE_UNKNOWN:%', NEW.component_type;
  END IF;
  CASE NEW.component_type
    WHEN 'EVALUATOR' THEN ok := private.lf_evaluator_implementation_valid_v1(NEW.implementation);
  END CASE;
  IF ok IS NOT TRUE THEN RAISE EXCEPTION 'LF_COMPONENT_IMPLEMENTATION_INVALID:%', NEW.component_code; END IF;
  IF private.lf_component_contract_v1(NEW.component_type, NEW.component_code) IS DISTINCT FROM NEW.contract THEN
    RAISE EXCEPTION 'LF_COMPONENT_CONTRACT_NOT_LIVE:%', NEW.component_code;
  END IF;
  RETURN NEW;
END $function$
;

CREATE FUNCTION private.lf_operation_revision_archive_v1(p_operation_code text,p_expected_revision text,p_train text)
RETURNS text LANGUAGE plpgsql SET search_path TO 'pg_catalog','public','private'
AS $function$
DECLARE material jsonb; revision text;
BEGIN
  IF NOT EXISTS (
    SELECT FROM public.lf_operation_execution e
    WHERE e.execution_id=p_train AND e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
      AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
      AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
      AND e.manifest->>'producer'='lf-migration-merge-train'
      AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
      AND public.lf_router_downstream_authority_validate_v1(e.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID'
  ) THEN RAISE EXCEPTION 'OPERATION_REVISION_ARCHIVE_TRAIN_REQUIRED'; END IF;
  material:=private.lf_operation_revision_material_v1(p_operation_code);
  revision:=private.lf_component_digest_v1(material);
  IF revision IS DISTINCT FROM p_expected_revision OR public.lf_operation_revision_sha256_v1(p_operation_code) IS DISTINCT FROM revision
  THEN RAISE EXCEPTION 'OPERATION_REVISION_ARCHIVE_EXPECTED_DIGEST_MISMATCH:%',p_operation_code; END IF;
  INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
  VALUES('OPERATION',p_operation_code,material,'{"schema_version":"LF_OPERATION_REVISION_MATERIAL_V1"}')
  ON CONFLICT (component_type,component_code,revision_sha256) DO NOTHING;
  RETURN revision;
END $function$;

CREATE FUNCTION private.lf_operation_revision_material_ref_v1(p_operation_code text,p_revision text,p_mode text,p_pin_source text)
RETURNS jsonb LANGUAGE sql STABLE SET search_path TO 'pg_catalog','public','private'
AS $function$
  WITH source AS MATERIALIZED (
    SELECT CASE
      WHEN p_revision IS NULL OR p_revision !~ '^[a-f0-9]{64}$' THEN NULL
      WHEN p_mode='PINNED' AND p_pin_source IS DISTINCT FROM 'OPERATION_REVISION_AT_ADMISSION' THEN NULL
      WHEN EXISTS (SELECT FROM private.lf_component_revisions_v1 r
                   WHERE r.component_type='OPERATION' AND r.component_code=p_operation_code
                     AND r.contract_sha256=p_revision
                     AND r.implementation='{"schema_version":"LF_OPERATION_REVISION_MATERIAL_V1"}'::jsonb) THEN 'ARCHIVED_EXACT'
      WHEN p_mode='CURRENT' THEN 'LIVE_EXACT'
      WHEN EXISTS (SELECT FROM public.lf_operation_registry r WHERE r.operation_code=p_operation_code)
        AND public.lf_operation_revision_sha256_v1(p_operation_code)=p_revision THEN 'LIVE_EXACT'
      END AS source_kind
  )
  SELECT jsonb_build_object(
    'schema_version','LF_OPERATION_REVISION_MATERIAL_REF_V1',
    'state',CASE WHEN source_kind IS NOT NULL THEN 'PRESENT' ELSE 'UNDETERMINED' END,
    'code',CASE WHEN p_revision IS NULL OR p_revision !~ '^[a-f0-9]{64}$' THEN 'OPERATION_REVISION_UNATTESTED'
                WHEN p_mode='PINNED' AND p_pin_source IS DISTINCT FROM 'OPERATION_REVISION_AT_ADMISSION'
                  THEN 'OPERATION_REVISION_MATERIAL_SOURCE_UNATTESTED'
                WHEN source_kind IS NULL THEN 'OPERATION_REVISION_MATERIAL_UNATTESTED'
                ELSE 'OPERATION_REVISION_MATERIAL_RESOLVED' END,
    'operation_code',p_operation_code,'revision_sha256',p_revision,'source_kind',source_kind,
    'material_ref',CASE source_kind
      WHEN 'ARCHIVED_EXACT' THEN 'supabase://private/lf_component_revisions_v1/OPERATION/'||p_operation_code||'/'||p_revision
      WHEN 'LIVE_EXACT' THEN 'supabase://public/lf_operation_registry/'||p_operation_code END
  )
  FROM source
$function$;

REVOKE ALL ON FUNCTION private.lf_operation_revision_material_v1(text),
  private.lf_operation_revision_material_ref_v1(text,text,text,text),
  private.lf_operation_revision_archive_v1(text,text,text)
  FROM PUBLIC,anon,authenticated,service_role,supabase_read_only_user;
-- The digest remains invoker-scoped. These roles already have SELECT on the five underlying sources.
GRANT EXECUTE ON FUNCTION private.lf_operation_revision_material_v1(text) TO service_role,supabase_read_only_user;

CREATE OR REPLACE FUNCTION private.lf_operation_stage_contract_readback_v1(p_query jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
WITH input AS MATERIALIZED (
  SELECT p_query->>'mode' AS mode,p_query->>'operation_code' AS operation_code,
    p_query->>'execution_id' AS execution_id,
    p_query->>'request_ref' AS request_ref,p_query->>'step_id' AS step_id,
    p_query->>'operation_contract_code' AS operation_contract_code,p_query->>'event_code' AS event_code,
    (jsonb_typeof(p_query)='object' AND p_query->>'schema_version'='LF_OPERATION_STAGE_QUERY_V1'
      AND p_query->>'mode' IN ('CURRENT','PINNED')
      AND nullif(btrim(p_query->>'operation_code'),'') IS NOT NULL
      AND ((nullif(btrim(p_query->>'execution_id'),'') IS NOT NULL
          AND nullif(btrim(p_query->>'step_id'),'') IS NOT NULL)
        OR (p_query->>'mode'='CURRENT' AND p_query->>'execution_id' IS NULL
          AND nullif(btrim(p_query->>'request_ref'),'') IS NOT NULL))
      AND octet_length(p_query::text)<=4096) IS TRUE AS valid
), operation AS MATERIALIZED (
  SELECT i.*,r.version,
    CASE WHEN i.mode='PINNED' THEN
      (private.lf_execution_pin_current_v1(i.execution_id,'OPERATION_REVISION')).pin_sha256
    ELSE public.lf_operation_revision_sha256_v1(r.operation_code) END AS revision_sha256,
    private.lf_step_contract_set_v1(r.operation_code) AS current_step_contracts,
    CASE WHEN i.mode='PINNED' THEN
      (private.lf_execution_pin_current_v1(i.execution_id,'STEP_CONTRACT_SET')).pin_payload->'steps' END AS pinned_step_contracts
  FROM input i JOIN public.lf_operation_registry r USING (operation_code)
  WHERE i.valid AND (
    i.execution_id IS NULL OR EXISTS (
      SELECT 1 FROM public.lf_operation_execution e
      WHERE e.execution_id=i.execution_id AND e.operation_code=i.operation_code
    )
  )
), steps AS MATERIALIZED (
  SELECT s.step_id,s.contract_code,s.step_order,s.execution_order,
    o.current_step_contracts->>s.step_id AS current_step_sha256,
    dense_rank() OVER (ORDER BY coalesce(s.execution_order,s.step_order)) AS position
  FROM operation o JOIN public.lf_operation_step_contracts s USING (operation_code)
  WHERE s.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
    AND (o.step_id IS NULL OR s.step_id=o.step_id)
), selected AS MATERIALIZED (
  SELECT * FROM steps WHERE position=1
), proven_step AS MATERIALIZED (
  SELECT s.* FROM selected s CROSS JOIN operation o
  WHERE s.current_step_sha256 ~ '^[0-9a-f]{64}$'
    AND (o.mode='CURRENT' OR o.pinned_step_contracts->>s.step_id=s.current_step_sha256)
), binding_contract AS MATERIALIZED (
  SELECT c.contract_code,c.contract_sha,c.allowed->'lifecycle' AS lifecycle
  FROM operation o JOIN public.lf_operation_contracts c USING (operation_code)
  WHERE c.contract_code=o.operation_contract_code AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
    AND c.contract_sha ~ '^[0-9a-f]{64}$' AND o.mode='CURRENT'
), event_ref AS MATERIALIZED (
  SELECT e.event_type,e.contract_version,e.contract_sha256
  FROM operation o CROSS JOIN proven_step s CROSS JOIN binding_contract c
  CROSS JOIN LATERAL jsonb_array_elements(
    CASE WHEN jsonb_typeof(c.lifecycle->'events')='array' THEN c.lifecycle->'events' ELSE '[]'::jsonb END
  ) item(value)
  JOIN private.lf_event_type_contracts_v2 e
    ON e.event_type=item.value->>'event_code' AND e.active
    AND e.contract_sha256=item.value->>'event_contract_sha256'
  WHERE item.value->>'step_id'=s.step_id AND e.event_type=o.event_code
)
SELECT jsonb_build_object(
  'schema_version','LF_OPERATION_STAGE_CONTEXT_V1',
  'state',CASE WHEN NOT i.valid THEN 'BLOCKED'
    WHEN (SELECT count(*) FROM proven_step)<>1 OR coalesce(o.revision_sha256,'') !~ '^[0-9a-f]{64}$'
      THEN 'UNDETERMINED' ELSE 'PRESENT' END,
  'code',CASE WHEN NOT i.valid THEN 'STAGE_QUERY_INVALID'
    WHEN o.operation_code IS NULL THEN 'OPERATION_CONTEXT_UNATTESTED'
    WHEN coalesce(o.revision_sha256,'') !~ '^[0-9a-f]{64}$' THEN 'OPERATION_REVISION_UNATTESTED'
    WHEN (SELECT count(*) FROM proven_step)<>1 THEN 'STEP_CONTRACT_UNRESOLVED'
    ELSE 'STEP_CONTRACT_RESOLVED' END,
  'mode',i.mode,'operation_code',o.operation_code,
  'operation_version',CASE WHEN i.mode='CURRENT' THEN o.version END,
  'execution_id',o.execution_id,'request_ref',o.request_ref,
  'operation_revision_sha256',o.revision_sha256,
  'pinned_step_contract_sha256',o.pinned_step_contracts->>o.step_id,
  'stage',CASE WHEN (SELECT count(*) FROM proven_step)=1 THEN (
    SELECT jsonb_build_object('step_id',s.step_id,'contract_code',s.contract_code,
       'contract_sha256',s.current_step_sha256,
       'lifecycle_stage',CASE WHEN o.mode='CURRENT' THEN private.lf_step_stage_v1(o.operation_code,s.step_id) END,
       'execution_order',coalesce(s.execution_order,s.step_order),
       'contract_ref','supabase://public/lf_operation_step_contracts/'||o.operation_code||'/'||s.step_id)
    FROM proven_step s) END,
  'domain',(SELECT CASE WHEN count(*)=1 THEN min(lifecycle->>'domain') END FROM binding_contract),
  'event',CASE WHEN o.event_code IS NOT NULL THEN CASE WHEN (SELECT count(*) FROM event_ref)=1 THEN (
    SELECT jsonb_build_object('state','PRESENT','event_code',e.event_type,
      'contract_version',e.contract_version,'contract_sha256',e.contract_sha256,
      'contract_ref','supabase://private/lf_event_type_contracts_v2/'||e.event_type) FROM event_ref e
    ) ELSE jsonb_build_object('state','UNDETERMINED','code','EVENT_CONTRACT_UNATTESTED') END END
) || CASE WHEN p_query->'include_revision_material'='true'::jsonb AND i.valid THEN jsonb_build_object(
  'operation_revision_material',private.lf_operation_revision_material_ref_v1(o.operation_code,o.revision_sha256,i.mode,
    CASE WHEN i.mode='PINNED' THEN
      (private.lf_execution_pin_current_v1(i.execution_id,'OPERATION_REVISION')).pin_payload->>'source' END)
) ELSE '{}'::jsonb END FROM input i LEFT JOIN operation o ON true;
$function$
;

CREATE OR REPLACE FUNCTION public.lf_component_readback_v1(p_authority_execution_id text, p_caller jsonb, p_query jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
  WITH valid_input AS MATERIALIZED (
    SELECT CASE WHEN jsonb_typeof(p_query)='object' AND jsonb_typeof(p_caller)='object'
      AND p_query->>'mode' IN ('CURRENT','PINNED')
      AND jsonb_typeof(p_query->'keys')='array'
      AND jsonb_typeof(p_query->'checks')='array'
      AND jsonb_typeof(p_query->'comparisons')='array'
      AND jsonb_typeof(p_query->'include')='array'
      AND jsonb_typeof(p_query#>'{page,after}')='array'
      AND p_query#>>'{page,size}' ~ '^([1-9]|1[0-9]|20)$'
      THEN jsonb_array_length(p_query->'keys')<=48
        AND jsonb_array_length(p_query->'checks')<=32
        AND jsonb_array_length(p_query->'comparisons')<=8
        AND jsonb_array_length(p_query->'include')<=5
        AND jsonb_array_length(p_query#>'{page,after}')<=41
        AND octet_length(p_query::text)<=131072
        AND CASE
          WHEN NOT (p_query ? 'modular_context') THEN true
          WHEN jsonb_typeof(p_query->'modular_context')='object' THEN
            ((p_query->'modular_context') - ARRAY['stage','interface'])='{}'::jsonb
            AND ((p_query->'modular_context') ?| ARRAY['stage','interface'])
            AND CASE
              WHEN NOT (p_query->'modular_context' ? 'stage') THEN true
              WHEN jsonb_typeof(p_query#>'{modular_context,stage}')='object' THEN
                ((p_query#>'{modular_context,stage}') - ARRAY['step_id','operation_contract_code','event_code','include_revision_material'])='{}'::jsonb
                AND (NOT ((p_query#>'{modular_context,stage}') ? 'include_revision_material')
                  OR jsonb_typeof(p_query#>'{modular_context,stage,include_revision_material}')='boolean')
                AND jsonb_typeof(p_query#>'{modular_context,stage,step_id}')='string'
                AND p_query#>>'{modular_context,stage,step_id}' ~ '^[a-z][a-z0-9_]{0,95}$'
                AND (
                  NOT ((p_query#>'{modular_context,stage}') ?| ARRAY['operation_contract_code','event_code'])
                  OR (
                    jsonb_typeof(p_query#>'{modular_context,stage,operation_contract_code}')='string'
                    AND length(btrim(p_query#>>'{modular_context,stage,operation_contract_code}')) BETWEEN 1 AND 256
                    AND jsonb_typeof(p_query#>'{modular_context,stage,event_code}')='string'
                    AND length(btrim(p_query#>>'{modular_context,stage,event_code}')) BETWEEN 1 AND 256
                  ) IS TRUE
                )
              ELSE false END
            AND CASE
              WHEN NOT (p_query->'modular_context' ? 'interface') THEN true
              WHEN jsonb_typeof(p_query#>'{modular_context,interface}')='object'
                AND (p_query#>'{modular_context,interface}') ? 'need' THEN
                ((p_query#>'{modular_context,interface}') - 'need')='{}'::jsonb
                AND private.lf_capability_interface_need_valid_v1(p_query#>'{modular_context,interface,need}')
              WHEN jsonb_typeof(p_query#>'{modular_context,interface}')='object' THEN
                ((p_query#>'{modular_context,interface}') - ARRAY['interface_code','contract_sha256'])='{}'::jsonb
                AND jsonb_typeof(p_query#>'{modular_context,interface,interface_code}')='string'
                AND length(p_query#>>'{modular_context,interface,interface_code}') BETWEEN 1 AND 256
                AND p_query#>>'{modular_context,interface,interface_code}'=btrim(p_query#>>'{modular_context,interface,interface_code}')
                AND jsonb_typeof(p_query#>'{modular_context,interface,contract_sha256}')='string'
                AND p_query#>>'{modular_context,interface,contract_sha256}' ~ '^[0-9a-f]{64}$'
              ELSE false END
          ELSE false END
        AND (p_query->>'execution_id' IS NULL OR p_query->>'execution_id'=p_authority_execution_id)
        AND (p_query->>'mode'<>'PINNED' AND NOT (p_query->'include' ? 'CHECKPOINT')
          OR p_query->>'execution_id'=p_authority_execution_id)
      ELSE false END IS TRUE AS valid
  ), creator_keys AS MATERIALIZED (
    SELECT key
    FROM valid_input v
    CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN v.valid THEN p_query->'keys' END) AS k(key)
    UNION ALL
    SELECT comparison->'component'
    FROM valid_input v
    CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN v.valid THEN p_query->'comparisons' END) AS c(comparison)
  ), scoped AS MATERIALIZED (
    SELECT e.execution_id, e.operation_code, e.target_repo, e.manifest->'creator_continuity_binding' AS binding, e.manifest
    FROM valid_input v
    JOIN public.lf_operation_execution e ON e.execution_id=p_authority_execution_id
    WHERE v.valid
      AND e.target_repo=p_caller->>'repository'
      AND p_caller->>'run_id' ~ '^[1-9][0-9]{4,19}$'
      AND p_caller->>'workflow_sha' ~ '^[0-9a-f]{40}$'
      AND NOT EXISTS (
        SELECT FROM creator_keys k WHERE (
          (k.key->>'type'='OPERATION' AND k.key->>'code'='CREACION_PERFIL_LF')
          OR (k.key->>'type'='EVALUATOR' AND k.key->>'code' ~ '^CREACION_PERFIL_LF/[^/]+$')
        ) IS NOT TRUE
      )
      AND NOT EXISTS (
        SELECT FROM jsonb_array_elements(CASE WHEN v.valid THEN p_query->'checks' END) c WHERE (
          c#>>'{to,type}'='OPERATION_STEP' AND c#>>'{to,code}' ~ '^CREACION_PERFIL_LF/[^/]+$'
        ) IS NOT TRUE
      )
  ), bound AS MATERIALIZED (
    SELECT s.binding->>'operation_revision_sha256' AS revision, false AS generic, s.operation_code
    FROM scoped s
    WHERE s.binding->>'caller_method'=p_caller->>'method'
      AND s.binding->>'workflow_ref'=p_caller->>'workflow_ref'
      AND s.binding->>'scope'='PREWRITE_EVIDENCE_ONLY'
      AND NOT (p_query ? 'modular_context')
    UNION ALL
    SELECT (private.lf_execution_pin_current_v1(s.execution_id,'OPERATION_REVISION')).pin_sha256, true, s.operation_code
    FROM scoped s
    WHERE s.binding IS NULL
      AND s.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1'
      AND s.manifest->>'caller_workflow_ref'=p_caller->>'workflow_ref'
      AND p_caller->>'method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
  ), verified AS MATERIALIZED (
    SELECT revision, operation_code, CASE WHEN generic
      THEN private.lf_lifecycle_creator_generic_qualified_v1(p_authority_execution_id,revision,p_caller)
      ELSE public.lf_profile_continuity_qualification_read_v1(p_authority_execution_id,revision) END IS TRUE AS qualified
    FROM bound WHERE revision IS NOT NULL
  )
  SELECT CASE
    WHEN NOT v.valid THEN jsonb_build_object('outcome','BLOCKED','code','READBACK_QUERY_INVALID')
    WHEN q.revision IS NULL THEN jsonb_build_object('outcome','BLOCKED','code','READBACK_SCOPE_REQUIRED')
    WHEN NOT q.qualified THEN jsonb_build_object('outcome','COMPONENT_READBACK_PROOF',
      'revision_sha256',q.revision,'qualification_valid',false)
    ELSE jsonb_build_object('outcome','COMPONENT_READBACK_READY',
      'revision_sha256',q.revision,'qualification_valid',true,
      'projection',private.lf_component_readback_projection_v1(p_query))
      || CASE WHEN p_query ? 'modular_context' THEN jsonb_build_object(
        'modular_context',jsonb_build_object(
          'stage',CASE WHEN p_query->'modular_context' ? 'stage' THEN
            private.lf_operation_stage_contract_readback_v1(
              (p_query#>'{modular_context,stage}') || jsonb_build_object(
                'schema_version','LF_OPERATION_STAGE_QUERY_V1','mode',p_query->>'mode',
                'execution_id',p_authority_execution_id,'operation_code',q.operation_code))
          END,
          'discovery',CASE WHEN p_query->'modular_context' ? 'interface' THEN
            private.lf_capability_interface_discovery_v1(
              (p_query#>'{modular_context,interface}') || jsonb_build_object(
                'schema_version','LF_CAPABILITY_INTERFACE_QUERY_V1','mode',p_query->>'mode',
                'execution_id',p_authority_execution_id))
          END
        )) ELSE '{}'::jsonb END
  END
  FROM valid_input v LEFT JOIN verified q ON true;
$function$
;

COMMIT;
