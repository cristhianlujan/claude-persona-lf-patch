-- Creator #5687 H01/H02: bind the published direct E1 producer in a prospective
-- skill-update contract. Preserve the existing parent route and all authority.
BEGIN;
DO $guard$
BEGIN
 IF NOT EXISTS (SELECT FROM public.lf_operation_execution e
   WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
    AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
    AND e.target_code ~ '^[0-9]{14}_lf_creator_direct_e1_contract_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
    AND public.lf_router_downstream_authority_validate_v1(e.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID')
 THEN RAISE EXCEPTION 'CREATOR_DIRECT_E1_TRAIN_REQUIRED'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.lf_operation_stage_contract_readback_v1(jsonb)'::regprocedure)
    IS DISTINCT FROM '2efe75455c1fa4ce23b63a6383af0a2b'
 THEN RAISE EXCEPTION 'CREATOR_DIRECT_E1_READER_DRIFT'; END IF;
END $guard$;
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
), event_declaration AS MATERIALIZED (
  SELECT item.value AS declaration
  FROM operation o CROSS JOIN proven_step s CROSS JOIN binding_contract c
  CROSS JOIN LATERAL jsonb_array_elements(
    CASE WHEN jsonb_typeof(c.lifecycle->'events')='array' THEN c.lifecycle->'events' ELSE '[]'::jsonb END
  ) item(value)
  WHERE item.value->>'step_id'=s.step_id AND item.value->>'event_code'=o.event_code
), event_ref AS MATERIALIZED (
  -- A schema identity is not a producer grant. Multiple distinct producers may
  -- declare the same exact event contract; duplicate, missing or conflicting
  -- declarations fail closed. Producer admission is checked independently.
  SELECT DISTINCT e.event_type,e.contract_version,e.contract_sha256
  FROM event_declaration d
  JOIN private.lf_event_type_contracts_v2 e
    ON e.event_type=d.declaration->>'event_code' AND e.active
    AND e.contract_sha256=d.declaration->>'event_contract_sha256'
  WHERE (SELECT count(*)=1 OR (
    count(*)=count(DISTINCT nullif(btrim(declaration->>'producer_ref'),''))
    AND count(*)=count(declaration->>'event_contract_sha256')
    AND count(DISTINCT declaration->>'event_contract_sha256')=1
  ) FROM event_declaration)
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
$function$;
DO $candidate$
DECLARE
 op constant text:='ACTUALIZACION_SKILL_LF';
 prior_code constant text:='CONTRACT-ACTUALIZACION-SKILL-LF-v0.1';
 source_code constant text:='CONTRACT-ACTUALIZACION-SKILL-LF-v0.2';
 candidate_code constant text:='CONTRACT-ACTUALIZACION-SKILL-LF-v0.3';
 baseline constant text:='6ae9455021c8d35351788e0077de5265e9ed343950af14ef3e16a4f6f9676476';
 producer constant text:='private.lf_operation_direct_root_admit_v1(bigint,jsonb,jsonb)';
 producer_sha constant text:='8c8cdadb006002008aa299132e5a825b7860a0b2cac380381c6d55556efbe7cf';
 prior_sha constant text:='91e4bbf4fddeb5efe9d1040568f256bcc122d227eb1e74fba633b563d5913bd7';
 excluded constant text[]:=ARRAY['contract_sha','created_at','updated_at','created_by_execution_id','updated_by_execution_id'];
 previous public.lf_operation_contracts%ROWTYPE; source_row public.lf_operation_contracts%ROWTYPE;
 proposal public.lf_operation_contracts%ROWTYPE; train text; step_set jsonb; entry jsonb; new_entry jsonb;
BEGIN
 SELECT e.execution_id INTO STRICT train FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_creator_direct_e1_contract_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 SELECT * INTO STRICT previous FROM public.lf_operation_contracts c WHERE c.operation_code=op
 AND c.contract_code=prior_code AND c.status='ACTIVE_ENFORCEMENT' FOR SHARE;
 SELECT * INTO STRICT source_row FROM public.lf_operation_contracts c WHERE c.operation_code=op
 AND c.contract_code=source_code AND c.status='CANDIDATO_READ_ONLY' AND c.contract_sha=prior_sha FOR SHARE;
 IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM baseline
 OR private.lf_component_digest_v1(to_jsonb(source_row)-excluded) IS DISTINCT FROM prior_sha
 OR source_row.allowed-'lifecycle' IS DISTINCT FROM previous.allowed
 OR source_row.required_before_write IS DISTINCT FROM previous.required_before_write
 OR source_row.required_after_write IS DISTINCT FROM previous.required_after_write
 OR source_row.blocked IS DISTINCT FROM previous.blocked
 OR EXISTS(SELECT FROM public.lf_operation_contracts c WHERE c.operation_code=op
 AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO') AND c.allowed ? 'lifecycle')
 OR NOT EXISTS(SELECT FROM public.lf_operation_execution e WHERE e.execution_id=source_row.created_by_execution_id
 AND e.operation_code='ACTUALIZACION_DB_LF' AND e.status='COMPLETED' AND e.manifest->>'producer'='lf-migration-merge-train')
 THEN RAISE EXCEPTION 'CREATOR_DIRECT_E1_CANDIDATE_DRIFT'; END IF;
 IF NOT EXISTS(SELECT FROM public.lf_eventos e JOIN public.lf_operation_execution t ON t.execution_id=e.created_by_execution_id
 WHERE e.id=22981 AND e.entidad_codigo='ACT-0045' AND e.evento_tipo='PLAN_SNAPSHOT_DETALLADO'
 AND e.payload->>'decision_record_key'='LF-5687-H01-CREATOR-ADMISSION-20261211'
 AND e.payload#>>'{scope,operation_code}'=op AND e.payload#>>'{scope,target_path}'='skills/profile_creator/SKILL.md'
 AND e.payload#>>'{scope,execution_ceiling}'='ADMISSION_AND_READ_ONLY_PREWRITE'
 AND e.payload#>>'{scope,source,kind}'='EXACT_GIT_EXISTING_SKILL_OWNER'
 AND e.payload->'effect_authority'='false'::jsonb AND t.status='COMPLETED'
 AND t.operation_code='ACTUALIZACION_DB_LF' AND t.manifest->>'producer'='lf-migration-merge-train')
 THEN RAISE EXCEPTION 'CREATOR_DIRECT_E1_SCOPE_UNATTESTED'; END IF;
 IF to_regprocedure(producer) IS NULL OR encode(extensions.digest(convert_to(pg_get_functiondef(to_regprocedure(producer)),'UTF8'),'sha256'),'hex') IS DISTINCT FROM producer_sha
 OR has_function_privilege('service_role',producer,'EXECUTE') OR has_function_privilege('anon',producer,'EXECUTE')
 THEN RAISE EXCEPTION 'CREATOR_DIRECT_E1_PRODUCER_DRIFT'; END IF;
 step_set:=private.lf_step_contract_set_v1(op);
 SELECT value INTO STRICT entry FROM jsonb_array_elements(source_row.allowed#>'{lifecycle,events}')
 WHERE value->>'step_id'='init_execution' AND value->>'harness_action'='ADMIT';
 IF entry->>'step_contract_sha256' IS DISTINCT FROM step_set->>'init_execution'
 OR entry->>'event_code' IS DISTINCT FROM 'EXECUTION_REGISTERED'
 OR private.lf_step_stage_v1(op,'init_execution') IS DISTINCT FROM 'E1'
 OR NOT EXISTS(SELECT FROM private.lf_event_type_contracts_v2 e WHERE e.event_type=entry->>'event_code' AND e.active
 AND e.contract_sha256=entry->>'event_contract_sha256')
 THEN RAISE EXCEPTION 'CREATOR_DIRECT_E1_EVENT_DRIFT'; END IF;
 new_entry:=entry||jsonb_build_object('producer_ref',producer,'producer_definition_sha256',producer_sha);
 proposal:=source_row;
 proposal.contract_code:=candidate_code;
 proposal.contract_path:='public.lf_operation_contracts/'||op||'/'||candidate_code;
 proposal.allowed:=jsonb_set(source_row.allowed,'{lifecycle,events}',(source_row.allowed#>'{lifecycle,events}')||jsonb_build_array(new_entry))
 ||jsonb_build_object('direct_admission',jsonb_build_object('scope_kind','TRAIN_APPROVED_OPERATION_ADMISSION',
 'source_kind','EXACT_GIT_EXISTING_SKILL_OWNER','execution_ceiling','ADMISSION_AND_READ_ONLY_PREWRITE','effect_authority',false));
 proposal.created_by_execution_id:=train; proposal.updated_by_execution_id:=train;
 proposal.created_at:=clock_timestamp(); proposal.updated_at:=proposal.created_at;
 proposal.contract_sha:=private.lf_component_digest_v1(to_jsonb(proposal)-excluded);
 INSERT INTO public.lf_operation_contracts SELECT (proposal).*;
 IF NOT EXISTS(SELECT FROM public.lf_operation_contracts c WHERE c.operation_code=op AND c.contract_code=candidate_code
 AND c.status='CANDIDATO_READ_ONLY' AND c.contract_sha=proposal.contract_sha AND to_jsonb(c)-excluded=to_jsonb(proposal)-excluded)
 OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM baseline
 OR private.lf_step_contract_set_v1(op) IS DISTINCT FROM step_set
 THEN RAISE EXCEPTION 'CREATOR_DIRECT_E1_READBACK_FAILED'; END IF;
 RAISE NOTICE 'CREATOR_DIRECT_E1_CANDIDATE_REGISTERED sha=% effect_authority=false',proposal.contract_sha;
END $candidate$;
COMMIT;
