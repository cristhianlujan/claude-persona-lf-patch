-- Exact live function-definition projection for the existing disposable declaration PG17 fixture.
-- Only schema and current published rule/event bytes; no live executions or production authority.
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE SCHEMA IF NOT EXISTS plataforma;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;
CREATE TABLE private.lf_event_type_contracts_v2(event_type text,active boolean,contract_version int,contract_sha256 text);
CREATE TABLE private.lf_operation_step_stages_v1(operation_code text,step_id text,stage text);
CREATE TABLE private.lf_execution_pins_v1(execution_id text,pin_kind text,pin_key text,pin_sha256 text,pin_payload jsonb,seq bigint);
CREATE TABLE private.lf_component_revisions_v1(component_type text,component_code text,revision_sha256 text,contract_sha256 text,contract jsonb,implementation jsonb);
CREATE TABLE plataforma.nucleo_regla_versiones(regla text,version int,condicion jsonb,ficha jsonb,estado text,vigente_hasta timestamptz);
INSERT INTO private.lf_event_type_contracts_v2 VALUES('STEP_EVIDENCE',true,1,'8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde');
INSERT INTO plataforma.nucleo_regla_versiones VALUES('VERSIONED_CONTRACT_BOUNDARY',2,'{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"operation_effect_mode_contract_valid"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"execution_pinned_required_contract_preserved"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"contract_structured_output_quality_separated"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"contract_canonical_vocabulary_and_binding_valid"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"contract_version_compatibility_valid"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"contract_required_output_valid"}},"izq":{"op":"!=","der":{"lit":true},"izq":{"hecho":"contract_input_shape_valid"}}}}}}}}'::jsonb,'{"modo":"FIJA","tipo":"CAMBIO","clase":"TRANSVERSAL","clave":"versioned_contract_boundary","dueno":"LF_GOVERNANCE","codigo":"VERSIONED_CONTRACT_BOUNDARY","efecto":"BLOQUEAR","origen":{"ref":"https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5663","tipo":"CHAT","solicitante":"Cristhian Lujan"},"titulo":"Contratos versionados y validación antes de efectos","alcance":"GLOBAL","familia":"API_DATA_CONTRACT","impacto":"IMPLEMENTAR","autoridad":"POL-LF-CONSTRUCTION-SAFEGUARDS","condicion":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"operation_effect_mode_contract_valid"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"execution_pinned_required_contract_preserved"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"contract_structured_output_quality_separated"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"contract_canonical_vocabulary_and_binding_valid"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"contract_version_compatibility_valid"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"contract_required_output_valid"}},"izq":{"op":"!=","der":{"lit":true},"izq":{"hecho":"contract_input_shape_valid"}}}}}}}},"naturaleza":"CONDUCTA","plazo_dias":0,"descripcion":"Validar forma completa, campos requeridos y tipos antes de inspeccionar contenido o producir efectos. Rechazar campos obligatorios ausentes o vacíos con código claro, sin defaults inventados. Validar salida y abortar recorridos recursivos ante estructura inválida. Un cambio incompatible requiere versión nueva; conservar contrato anterior. Fuente: A1, B26; EKB LF-NUCLEO-CONDITION-AS-STRING-BYPASS-20261120-001. Validar tipos y valores desde catálogo canónico, sin inventar enums, contratos de eventos ni valores de estado; mantener los vocabularios de productor y consumidor compatibles. Un binding ausente o inválido no habilita efectos. Para salidas gobernadas, aplicar schema y validación posterior según contrato; transporte exitoso o contenido no vacío no acredita calidad. Referencias: ARC-001, SQL-008, GOV-023, PRV-PROFILE-QP-VERDICT-CONSISTENCY-002. Homologación de obligación existente, exigible desde publicación; no acredita consumo. Los pasos y políticas requeridos se resuelven desde el snapshot fijado a la ejecución y su contrato, no se agregan retroactivamente; una revisión incompatible requiere sucesora gobernada. Diferenciar contrato de lectura sin mutación, prueba y efecto material; no inventar checkpoint ni destino. Referencias: GOV-POLICY-SNAPSHOT-INSERT-TIME-001, LF-PE10-C4-SNAPSHOT-STEPSET-NO-RETROACTIVE-POSTMERGE-20261013-001, POL-LF-POLICY-CONSUMPTION; A1/B26.","aplicabilidad":{"groups":[{"requirements":[{"fact_code":"contract_input_shape_valid","value_type":"boolean","when_due_semantic":"antes de procesar o producir efecto"}],"condition_path":["izq","izq","izq","izq","izq","izq"],"required_facts":["contract_input_shape_valid"]},{"requirements":[{"fact_code":"contract_required_output_valid","value_type":"boolean","when_due_semantic":"al validar salida"}],"condition_path":["izq","izq","izq","izq","izq","der"],"required_facts":["contract_required_output_valid"]},{"requirements":[{"fact_code":"contract_version_compatibility_valid","value_type":"boolean","when_due_semantic":"al cambiar versión"}],"condition_path":["izq","izq","izq","izq","der"],"required_facts":["contract_version_compatibility_valid"]},{"requirements":[{"fact_code":"contract_canonical_vocabulary_and_binding_valid","value_type":"boolean","when_due_semantic":"al resolver tipos, estado o binding"}],"condition_path":["izq","izq","izq","der"],"required_facts":["contract_canonical_vocabulary_and_binding_valid"]},{"requirements":[{"fact_code":"contract_structured_output_quality_separated","value_type":"boolean","when_due_semantic":"al interpretar salida gobernada"}],"condition_path":["izq","izq","der"],"required_facts":["contract_structured_output_quality_separated"]},{"requirements":[{"fact_code":"execution_pinned_required_contract_preserved","value_type":"boolean","when_due_semantic":"al continuar ejecución o revisar contrato"}],"condition_path":["izq","der"],"required_facts":["execution_pinned_required_contract_preserved"]},{"requirements":[{"fact_code":"operation_effect_mode_contract_valid","value_type":"boolean","when_due_semantic":"al clasificar lectura, prueba o efecto"}],"condition_path":["der"],"required_facts":["operation_effect_mode_contract_valid"]}],"binding_state":"UNBOUND","schema_version":"NUCLEO_APPLICABILITY_V1","scope_semantic":"Admisión, salida, cambio de contrato o transición de ejecución."}}'::jsonb,'PUBLICADA',NULL);
CREATE OR REPLACE FUNCTION private.lf_component_digest_v1(p_value jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE STRICT
 SET search_path TO 'pg_catalog', 'extensions'
AS $function$
  SELECT encode(extensions.digest(convert_to(p_value::text, 'UTF8'), 'sha256'), 'hex');
$function$;
CREATE OR REPLACE FUNCTION private.lf_execution_pin_current_v1(p_execution_id text, p_kind text, p_key text DEFAULT NULL::text)
 RETURNS private.lf_execution_pins_v1
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT p.* FROM private.lf_execution_pins_v1 p WHERE p.execution_id=p_execution_id AND p.pin_kind=p_kind
 AND (p_key IS NULL OR p.pin_key=p_key) ORDER BY p.seq DESC LIMIT 1 $function$;
CREATE OR REPLACE FUNCTION private.lf_step_contract_set_v1(p_operation_code text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce(jsonb_object_agg(c.step_id,private.lf_sha256_jsonb_v1(jsonb_build_object('c',to_jsonb(c)-'created_at'-'updated_at'
   -'created_by_execution_id'-'updated_by_execution_id','j',(SELECT jsonb_agg(to_jsonb(b)-'created_at'-'updated_at'-'created_by_execution_id'
   -'updated_by_execution_id' ORDER BY b.judge_code) FROM public.lf_operation_step_judge_bindings b
   WHERE b.operation_code=c.operation_code AND b.step_id=c.step_id AND b.status='ACTIVE_ENFORCEMENT')))),'{}'::jsonb)
 FROM public.lf_operation_step_contracts c WHERE c.operation_code=p_operation_code AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT') $function$;
CREATE OR REPLACE FUNCTION private.lf_step_stage_v1(p_operation_code text, p_step_id text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce((SELECT s.stage FROM private.lf_operation_step_stages_v1 s WHERE s.operation_code=p_operation_code AND s.step_id=p_step_id),
  CASE WHEN p_step_id='init_execution' THEN 'E1' ELSE 'E4' END) $function$;
CREATE OR REPLACE FUNCTION private.lf_operation_revision_material_v1(p_operation_code text)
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
CREATE OR REPLACE FUNCTION private.lf_operation_revision_material_ref_v1(p_operation_code text, p_revision text, p_mode text, p_pin_source text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
  WITH candidate AS MATERIALIZED (
    SELECT r.revision_sha256 AS record_sha256,r.implementation AS descriptor
    FROM private.lf_component_revisions_v1 r
    WHERE p_mode='CANDIDATE' AND p_pin_source IS NULL
      AND r.component_type='OPERATION' AND r.component_code=p_operation_code
      AND r.contract_sha256=p_revision
      AND private.lf_component_digest_v1(r.contract)=p_revision
      AND r.implementation->>'schema_version'='LF_OPERATION_CANDIDATE_REVISION_MATERIAL_V1'
  ), source AS MATERIALIZED (
    SELECT CASE
      WHEN p_revision IS NULL OR p_revision !~ '^[a-f0-9]{64}$' THEN NULL
      WHEN p_mode='CANDIDATE' THEN CASE WHEN (SELECT count(*) FROM candidate)=1 THEN 'CANDIDATE_EXACT' END
      WHEN p_mode IS NULL OR p_mode NOT IN ('CURRENT','PINNED') THEN NULL
      WHEN p_mode='PINNED' AND p_pin_source IS DISTINCT FROM 'OPERATION_REVISION_AT_ADMISSION' THEN NULL
      WHEN p_mode='CURRENT' AND NOT EXISTS (SELECT FROM public.lf_operation_registry r
        WHERE r.operation_code=p_operation_code AND public.lf_operation_revision_sha256_v1(r.operation_code)=p_revision) THEN NULL
      WHEN EXISTS (SELECT FROM private.lf_component_revisions_v1 r
                   WHERE r.component_type='OPERATION' AND r.component_code=p_operation_code
                     AND r.contract_sha256=p_revision
                     AND r.implementation='{"schema_version":"LF_OPERATION_REVISION_MATERIAL_V1"}'::jsonb) THEN 'ARCHIVED_EXACT'
      WHEN EXISTS (SELECT FROM public.lf_operation_registry r WHERE r.operation_code=p_operation_code
        AND public.lf_operation_revision_sha256_v1(p_operation_code)=p_revision) THEN 'LIVE_EXACT'
      END AS source_kind
  )
  SELECT jsonb_build_object(
    'schema_version','LF_OPERATION_REVISION_MATERIAL_REF_V1',
    'state',CASE WHEN source_kind IS NOT NULL THEN 'PRESENT' ELSE 'UNDETERMINED' END,
    'code',CASE WHEN p_revision IS NULL OR p_revision !~ '^[a-f0-9]{64}$' THEN 'OPERATION_REVISION_UNATTESTED'
                WHEN p_mode='PINNED' AND p_pin_source IS DISTINCT FROM 'OPERATION_REVISION_AT_ADMISSION'
                  THEN 'OPERATION_REVISION_MATERIAL_SOURCE_UNATTESTED'
                WHEN p_mode='CANDIDATE' AND source_kind IS NULL THEN 'OPERATION_CANDIDATE_MATERIAL_UNATTESTED'
                WHEN source_kind IS NULL THEN 'OPERATION_REVISION_MATERIAL_UNATTESTED'
                ELSE 'OPERATION_REVISION_MATERIAL_RESOLVED' END,
    'operation_code',p_operation_code,'revision_sha256',p_revision,'source_kind',source_kind,
    'material_ref',CASE source_kind
      WHEN 'CANDIDATE_EXACT' THEN 'supabase://private/lf_component_revisions_v1/OPERATION/'||p_operation_code||'/'||(SELECT record_sha256 FROM candidate)
      WHEN 'ARCHIVED_EXACT' THEN 'supabase://private/lf_component_revisions_v1/OPERATION/'||p_operation_code||'/'||p_revision
      WHEN 'LIVE_EXACT' THEN 'supabase://public/lf_operation_registry/'||p_operation_code END
  ) || CASE WHEN p_mode='CANDIDATE' THEN jsonb_build_object(
    'component_revision_sha256',CASE WHEN source_kind='CANDIDATE_EXACT' THEN (SELECT record_sha256 FROM candidate) END,
    'candidate_descriptor',CASE WHEN source_kind='CANDIDATE_EXACT' THEN (SELECT descriptor FROM candidate) END,
    'evaluation_only',true,'execution_authority',false,'qualification_authority',false,'effect_authority',false
  ) ELSE '{}'::jsonb END
  FROM source
$function$;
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
$function$;
CREATE OR REPLACE FUNCTION plataforma.nucleo_contexto_consumo_v1(p_stage jsonb, p_effect_scope text)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE s jsonb;e jsonb;ctx jsonb;o jsonb;
BEGIN
 IF jsonb_typeof(p_stage) IS DISTINCT FROM 'object' OR p_stage->>'schema_version' IS DISTINCT FROM 'LF_OPERATION_STAGE_CONTEXT_V1'
 OR p_stage->>'state' IS DISTINCT FROM 'PRESENT' OR p_stage->>'mode' IS DISTINCT FROM 'CURRENT'
 OR coalesce(p_stage->>'operation_revision_sha256','') !~ '^[0-9a-f]{64}$'
 OR nullif(btrim(p_stage->>'operation_code'),'') IS NULL OR nullif(btrim(p_stage->>'domain'),'') IS NULL
 OR (nullif(btrim(p_stage->>'execution_id'),'') IS NULL AND nullif(btrim(p_stage->>'request_ref'),'') IS NULL)
 OR nullif(btrim(p_effect_scope),'') IS NULL
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','STAGE_CONTEXT_UNATTESTED','effect_authority',false);END IF;
 s:=p_stage->'stage';e:=p_stage->'event';
 IF jsonb_typeof(s) IS DISTINCT FROM 'object' OR nullif(btrim(s->>'lifecycle_stage'),'') IS NULL
 OR nullif(btrim(s->>'step_id'),'') IS NULL OR nullif(btrim(s->>'contract_code'),'') IS NULL
 OR nullif(btrim(s->>'contract_ref'),'') IS NULL OR coalesce(s->>'contract_sha256','') !~ '^[0-9a-f]{64}$'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','STEP_CONTRACT_UNATTESTED','effect_authority',false);END IF;
 IF jsonb_typeof(e) IS DISTINCT FROM 'object' OR e->>'state' IS DISTINCT FROM 'PRESENT'
 OR nullif(btrim(e->>'event_code'),'') IS NULL OR nullif(btrim(e->>'contract_ref'),'') IS NULL
 OR coalesce(e->>'contract_sha256','') !~ '^[0-9a-f]{64}$'
 OR coalesce(e->>'contract_version','') !~ '^[1-9][0-9]*$'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','EVENT_CONTRACT_UNATTESTED','effect_authority',false);END IF;
 ctx:=jsonb_build_object('operation_code',p_stage->>'operation_code','operation_revision_sha256',p_stage->>'operation_revision_sha256',
 'lifecycle_stage',s->>'lifecycle_stage','event_contract_ref',e->>'contract_ref','effect_scope',p_effect_scope,
 'event_contract_sha256',e->>'contract_sha256','event_contract_version',e->'contract_version','domain',p_stage->>'domain');
 -- Action is an optional extension. Its source is the recovered Harness
 -- occurrence; this pure mapper checks identity consistency, never authority.
 IF p_stage ? 'occurrence' THEN
  o:=p_stage->'occurrence';
  IF jsonb_typeof(o) IS DISTINCT FROM 'object'
   OR o->>'schema_version' IS DISTINCT FROM 'LF_HARNESS_OCCURRENCE_BINDING_V1'
   OR coalesce(o->>'harness_action','') !~ '^[A-Z][A-Z_]*$'
   OR nullif(btrim(o->>'event_id'),'') IS NULL
   OR nullif(btrim(p_stage->>'execution_id'),'') IS NULL
   OR o->>'execution_id' IS DISTINCT FROM p_stage->>'execution_id'
   OR o->>'operation_revision_sha256' IS DISTINCT FROM p_stage->>'operation_revision_sha256'
   OR o->>'step_id' IS DISTINCT FROM s->>'step_id'
   OR o->>'step_contract_sha256' IS DISTINCT FROM s->>'contract_sha256'
   OR o->>'event_contract_ref' IS DISTINCT FROM e->>'contract_ref'
   OR o->>'event_contract_sha256' IS DISTINCT FROM e->>'contract_sha256'
   OR o->'event_contract_version' IS DISTINCT FROM e->'contract_version'
   OR o->>'domain' IS DISTINCT FROM p_stage->>'domain'
   OR o->>'effect_scope' IS DISTINCT FROM p_effect_scope
   OR (e->>'event_id' IS NOT NULL AND e->>'event_id' IS DISTINCT FROM o->>'event_id')
  THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','HARNESS_OCCURRENCE_CONTEXT_MISMATCH','effect_authority',false);END IF;
  ctx:=ctx||jsonb_build_object('harness_action',o->>'harness_action','occurrence_schema_version',o->>'schema_version');
 END IF;
 RETURN jsonb_build_object('status','CONTEXT_MAPPED','context',ctx,'step_contract_ref',s->>'contract_ref','step_contract_sha256',s->>'contract_sha256',
 'request_ref',p_stage->'request_ref','execution_id',p_stage->'execution_id','event_id',e->'event_id',
 'context_authority_verified',false,'effect_authority',false);
END $function$;
CREATE OR REPLACE FUNCTION plataforma.nucleo_particion_condicion_valida_v1(p_condicion jsonb, p_paths jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
DECLARE x jsonb;k jsonb;
BEGIN
 IF jsonb_typeof(p_condicion) IS DISTINCT FROM 'object' OR jsonb_typeof(p_paths) IS DISTINCT FROM 'array' THEN RETURN false; END IF;
 IF jsonb_array_length(p_paths)=0 THEN RETURN false; END IF;
 FOR x IN SELECT value FROM jsonb_array_elements(p_paths) LOOP
  IF jsonb_typeof(x) IS DISTINCT FROM 'array' THEN RETURN false; END IF;
  FOR k IN SELECT value FROM jsonb_array_elements(x) LOOP
   IF k NOT IN ('"izq"'::jsonb,'"der"'::jsonb) THEN RETURN false; END IF;
  END LOOP;
 END LOOP;
 RETURN (WITH RECURSIVE tree(path,ast) AS (
 SELECT ARRAY[]::text[],p_condicion UNION ALL
 SELECT t.path||e.k,t.ast->e.k FROM tree t CROSS JOIN (VALUES ('izq'),('der')) e(k) WHERE t.ast->>'op'='o'
 ), leaves AS (SELECT path FROM tree WHERE ast->>'op' IS DISTINCT FROM 'o'),
 b AS (SELECT ARRAY(SELECT jsonb_array_elements_text(x.p)) path FROM jsonb_array_elements(p_paths) x(p))
 SELECT NOT EXISTS(SELECT 1 FROM tree WHERE jsonb_typeof(ast) IS DISTINCT FROM 'object')
 AND NOT EXISTS(SELECT 1 FROM b WHERE NOT EXISTS(SELECT 1 FROM tree t WHERE t.path=b.path))
 AND NOT EXISTS(SELECT 1 FROM leaves l WHERE (SELECT count(*) FROM b WHERE cardinality(b.path)=0 OR l.path[1:cardinality(b.path)]=b.path)<>1));
END $function$;
CREATE OR REPLACE FUNCTION plataforma.nucleo_momento_coincide_v1(p_selector jsonb, p_contexto jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE required0 text[]:=ARRAY['lifecycle_stage','event_contract_ref','event_contract_sha256','domain','effect_scope'];
BEGIN
 IF jsonb_typeof(p_selector) IS DISTINCT FROM 'object' OR jsonb_typeof(p_contexto) IS DISTINCT FROM 'object' THEN RETURN false;END IF;
 IF NOT p_selector ? 'selector_kind' THEN RETURN p_selector=p_contexto;END IF;
 IF p_selector->>'selector_kind'='SHARED_EVENT_ACTION_CONTRACT' THEN
  required0:=required0||ARRAY['harness_action','occurrence_schema_version'];
  IF p_selector->>'occurrence_schema_version' IS DISTINCT FROM 'LF_HARNESS_OCCURRENCE_BINDING_V1'
   OR coalesce(p_selector->>'harness_action','') !~ '^[A-Z][A-Z_]*$' THEN RETURN false;END IF;
 ELSIF p_selector->>'selector_kind' IS DISTINCT FROM 'SHARED_EVENT_CONTRACT' THEN RETURN false;END IF;
 IF NOT p_selector ?& required0 OR (SELECT count(*) FROM jsonb_object_keys(p_selector))<>cardinality(required0)+1
 OR EXISTS(SELECT 1 FROM unnest(required0) k WHERE jsonb_typeof(p_selector->k) IS DISTINCT FROM 'string' OR nullif(btrim(p_selector->>k),'') IS NULL)
 OR coalesce(p_selector->>'event_contract_sha256','') !~ '^[0-9a-f]{64}$'
 OR coalesce(p_contexto->>'operation_revision_sha256','') !~ '^[0-9a-f]{64}$'
 OR nullif(btrim(p_contexto->>'operation_code'),'') IS NULL THEN RETURN false;END IF;
 RETURN NOT EXISTS(SELECT 1 FROM unnest(required0) k WHERE p_selector->k IS DISTINCT FROM p_contexto->k);
END $function$;
CREATE OR REPLACE FUNCTION plataforma.nucleo_aplicabilidad_grupos_v1(p_condicion jsonb, p_metadata jsonb, p_contexto jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
DECLARE g jsonb;m jsonb;paths jsonb;sub jsonb;hechos jsonb;bindings jsonb;
        ctx jsonb;matches int;disposition text;outcome jsonb:='[]'::jsonb;
        required_keys text[]:=ARRAY['operation_code','operation_revision_sha256','lifecycle_stage','event_contract_ref','effect_scope'];
BEGIN
 IF jsonb_typeof(p_metadata) IS DISTINCT FROM 'object'
 OR jsonb_typeof(p_metadata->'groups') IS DISTINCT FROM 'array'
 OR jsonb_typeof(p_contexto) IS DISTINCT FROM 'object'
 OR p_metadata->>'schema_version' IS DISTINCT FROM 'NUCLEO_APPLICABILITY_V1'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','INVALID_CONTRACT_OR_CONTEXT');END IF;
 -- Internal normative definition may be complete before the integration binding.
 -- Unbound never selects an event, asserts NOT_DUE or grants effect authority.
 IF p_metadata->>'binding_state'='UNBOUND' THEN
  RETURN jsonb_build_object('status','UNDETERMINED','reason','INTEGRATION_BINDING_PENDING','effect_authority',false);
 END IF;
 IF NOT p_contexto ?& required_keys OR EXISTS(SELECT 1 FROM unnest(required_keys) k
 WHERE jsonb_typeof(p_contexto->k) IS DISTINCT FROM 'string' OR btrim(p_contexto->>k)='')
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','INCOMPLETE_CONTEXT');END IF;
 IF (p_contexto->>'operation_revision_sha256') !~ '^[0-9a-f]{64}$' THEN
 RETURN jsonb_build_object('status','UNDETERMINED','reason','INVALID_REVISION');END IF;
 SELECT jsonb_agg(value->'condition_path') INTO paths FROM jsonb_array_elements(p_metadata->'groups');
 -- Use the same structural partition helper tested in MN2-B.
 IF NOT plataforma.nucleo_particion_condicion_valida_v1(p_condicion,paths) THEN
 RETURN jsonb_build_object('status','UNDETERMINED','reason','INVALID_PARTITION');END IF;
 FOR g IN SELECT value FROM jsonb_array_elements(p_metadata->'groups') LOOP
  sub:=p_condicion#>ARRAY(SELECT jsonb_array_elements_text(g->'condition_path'));
  SELECT coalesce(jsonb_agg(DISTINCT value),'[]'::jsonb) INTO hechos
  FROM jsonb_path_query(sub,'$.**.hecho') x(value);
  bindings:=g->'fact_resolver_refs';
  IF jsonb_typeof(bindings) IS DISTINCT FROM 'object' OR
    EXISTS(SELECT 1 FROM jsonb_array_elements_text(hechos) h WHERE NOT bindings ? h) OR
    EXISTS(SELECT 1 FROM jsonb_each(bindings) x WHERE NOT hechos ? x.key
       OR jsonb_typeof(x.value) IS DISTINCT FROM 'string' OR btrim(x.value#>>'{}')='')
  THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','FACT_RESOLVER_BINDING_INVALID');END IF;
  IF jsonb_typeof(g->'moments') IS DISTINCT FROM 'array' OR jsonb_array_length(g->'moments')=0 THEN
  RETURN jsonb_build_object('status','UNDETERMINED','reason','MOMENTS_MISSING');END IF;
  matches:=0;disposition:='UNDETERMINED';
  FOR m IN SELECT value FROM jsonb_array_elements(g->'moments') LOOP
   ctx:=m->'context';
   IF jsonb_typeof(ctx) IS DISTINCT FROM 'object' OR coalesce(m->>'disposition','') NOT IN ('APPLICABLE_DUE','NOT_DUE')
   THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','MOMENT_INVALID');END IF;
   IF ctx ? 'selector_kind' THEN
    -- Validate declared selector shape without relying on the current caller.
    IF NOT plataforma.nucleo_momento_coincide_v1(ctx,ctx||jsonb_build_object('operation_code','SHAPE_ONLY','operation_revision_sha256',repeat('0',64)))
    THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','MOMENT_INVALID');END IF;
   ELSIF NOT ctx ?& required_keys OR EXISTS(SELECT 1 FROM unnest(required_keys) k WHERE jsonb_typeof(ctx->k) IS DISTINCT FROM 'string' OR btrim(ctx->>k)='')
     OR (ctx->>'operation_revision_sha256') !~ '^[0-9a-f]{64}$'
   THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','MOMENT_INVALID');END IF;
   IF plataforma.nucleo_momento_coincide_v1(ctx,p_contexto) THEN matches:=matches+1;disposition:=m->>'disposition';END IF;
  END LOOP;
  IF matches<>1 THEN disposition:='UNDETERMINED';END IF;
  outcome:=outcome||jsonb_build_array(jsonb_build_object('condition_path',g->'condition_path',
    'disposition',disposition,'required_facts',CASE WHEN disposition='APPLICABLE_DUE' THEN hechos ELSE '[]'::jsonb END,
    'fact_resolver_refs',CASE WHEN disposition='APPLICABLE_DUE' THEN bindings ELSE '{}'::jsonb END));
 END LOOP;
 RETURN jsonb_build_object('status',CASE WHEN EXISTS(SELECT 1 FROM jsonb_array_elements(outcome) x
 WHERE x->>'disposition'='UNDETERMINED') THEN 'UNDETERMINED' ELSE 'SELECTED' END,
 'groups',outcome,'effect_authority',false);
END $function$;
-- The exact producer definition is fingerprinted only. Its runtime tables and invocation are not in this stage-only fixture.
SET check_function_bodies=off;
CREATE OR REPLACE FUNCTION public.lf_execution_facts_v1(p_execution_id text, p_stage text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; st private.lf_lifecycle_stages_v1%ROWTYPE; cont jsonb; cur jsonb;
 cand private.lf_execution_pins_v1; val private.lf_execution_pins_v1; ev private.lf_execution_pins_v1; art private.lf_execution_pins_v1;
 scope private.lf_execution_pins_v1; d private.lf_harness_dispatch_v1; lease_live boolean; mode text; k text;
 pins_ok boolean := true; same_target integer; f jsonb := '{}'::jsonb;
 lane0 text; owner_pin private.lf_execution_pins_v1; revision_pin private.lf_execution_pins_v1; step_pin private.lf_execution_pins_v1;
 cursor0 text; contract0 text; pin_contract0 text; claim_exact boolean; lease_bound boolean;
 dispatched boolean; executor_bound boolean; terminal_valid boolean; terminal_readback boolean;
 blocker0 jsonb; judge0 record; report0 jsonb; dispatch_reason text; owner_reason text; terminal_reason text;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('schema_version','LF_EXECUTION_FACTS_V1','outcome','EXECUTION_NOT_FOUND','resolved','{}'::jsonb); END IF;
 IF p_stage IS NOT NULL THEN SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=p_stage; END IF;
 cont := public.lf_execution_continuation_decide_v1(p_execution_id);
 cur := private.lf_execution_cursor_v1(p_execution_id);
 cand := private.lf_execution_pin_current_v1(p_execution_id,'CANDIDATE');
 val := private.lf_execution_pin_current_v1(p_execution_id,'VALIDATION_RECEIPT');
 ev := private.lf_execution_pin_current_v1(p_execution_id,'EVALUATION_RECEIPT');
 art := private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT');
 scope := private.lf_execution_pin_current_v1(p_execution_id,'EFFECT_SCOPE');
 SELECT * INTO d FROM private.lf_harness_dispatch_v1 x WHERE x.execution_id=p_execution_id AND x.status IN ('QUEUED','CLAIMED');
 lease_live := e.lease_expires_at IS NOT NULL AND e.lease_expires_at>clock_timestamp();
 mode := e.manifest->>'executor_mode';
 -- Distinguish durable dequeue evidence from executor and terminal authority.
 lane0:=private.lf_execution_lane_v1(p_execution_id);
 cursor0:=cur->>'next_step';
 owner_pin:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
 revision_pin:=private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION');
 step_pin:=private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET');
 contract0:=private.lf_step_contract_set_v1(e.operation_code)->>cursor0;
 pin_contract0:=step_pin.pin_payload->'steps'->>cursor0;
 claim_exact:=d.status='CLAIMED' AND d.operation_code=e.operation_code AND cursor0 IS NOT NULL
   AND d.cursor_step=cursor0 AND d.lane=lane0 AND lane0 IN ('GPT_NATIVE','CLAUDE_NATIVE')
   AND nullif(btrim(d.claimed_by),'') IS NOT NULL AND d.claimed_at IS NOT NULL AND d.claimed_at>=d.created_at;
 lease_bound:=lease_live AND nullif(btrim(e.lease_owner),'') IS NOT NULL AND e.lease_fence>0
   AND e.lease_owner=d.claimed_by;
 dispatch_reason:='DISPATCH_ACK_UNATTESTED';
 owner_reason:='NATIVE_OWNER_RECEIPT_UNATTESTED';
 terminal_reason:='TERMINAL_OR_BLOCKER_RETURN_UNATTESTED';
 IF d.status='CLAIMED' THEN
  IF d.operation_code IS DISTINCT FROM e.operation_code
    OR d.cursor_step IS DISTINCT FROM cursor0 OR cursor0 IS NULL
    OR d.lane IS DISTINCT FROM lane0 THEN
   dispatched:=false; dispatch_reason:='DISPATCH_CURSOR_OR_LANE_MISMATCH';
  ELSIF claim_exact IS TRUE AND lease_bound IS TRUE
    AND e.status='IN_PROGRESS' AND cont->>'decision'='SAME_EXECUTION'
    AND revision_pin.seq IS NOT NULL
    AND coalesce(contract0,'') ~ '^[0-9a-f]{64}$' AND pin_contract0=contract0 THEN
   -- The destination pulled the exact queue item and holds the corresponding
   -- live fenced lease. This is dequeue/dispatch evidence, not native identity.
   dispatched:=true; dispatch_reason:='EXACT_CLAIM_AND_FENCED_LEASE_READBACK';
  END IF;
  IF d.lane IS DISTINCT FROM lane0
     OR (lease_live AND e.lease_owner IS DISTINCT FROM d.claimed_by)
     OR (owner_pin.seq IS NOT NULL AND (owner_pin.pin_key IS DISTINCT FROM d.lane
          OR owner_pin.pin_payload->>'owner' IS DISTINCT FROM d.claimed_by)) THEN
   executor_bound:=false; owner_reason:='DISPATCH_OWNER_OR_LEASE_CONTRADICTED';
  END IF;
 END IF;
 -- Owner labels, lane and a lease are insufficient to attest the authenticated
 -- receiver and exact resume receipt. Leave unknown until the existing ledger
 -- has a qualified producer/occurrence binding; do not invent a positive.
 SELECT jsonb_build_object('step_id',x.step_id,'status',x.status,
   'blocking_code',coalesce(nullif(btrim(x.evidence_payload->>'blocking_code'),''),
    nullif(btrim(x.evidence_payload#>>'{step_result,blocking_codes,0}'),''),
    nullif(btrim(x.evidence_payload#>>'{blocking_codes,0}'),''),
    nullif(btrim(x.evidence_payload->>'code'),'')),
   'evidence_ref',x.evidence_ref)
 INTO blocker0 FROM public.lf_operation_execution_steps x WHERE x.execution_id=p_execution_id
 AND x.step_id=cursor0 AND x.status ~ '^(BLOCKED|RETURN_TO_)'
 ORDER BY x.observed_at DESC NULLS LAST LIMIT 1;
 IF e.status='COMPLETED' THEN
  SELECT j.required_steps,j.required_steps_pass,j.fail_count,j.blocked_count,j.judge_result
   INTO judge0 FROM public.v_lf_operation_execution_judge j WHERE j.execution_id=p_execution_id;
  IF coalesce((cur->>'required')::int,0)>0 THEN
   IF (cur->>'pending')::int>0 OR (judge0.judge_result IS NOT NULL AND
      (judge0.judge_result<>'PASS' OR judge0.required_steps_pass IS DISTINCT FROM judge0.required_steps
       OR judge0.required_steps IS DISTINCT FROM (cur->>'required')::bigint
       OR coalesce(judge0.fail_count,0)>0 OR coalesce(judge0.blocked_count,0)>0)) THEN
    terminal_readback:=false; terminal_valid:=false; terminal_reason:='TERMINAL_READBACK_CONTRADICTED';
   ELSIF e.completed_at IS NOT NULL AND (cur->>'pending')::int=0 AND judge0.judge_result='PASS'
    AND judge0.required_steps=(cur->>'required')::bigint AND judge0.required_steps_pass=judge0.required_steps
    AND judge0.fail_count=0 AND judge0.blocked_count=0 THEN
    terminal_readback:=true; terminal_reason:='TERMINAL_READBACK_PRESENT_RETURN_UNATTESTED';
   END IF;
  END IF;
 ELSIF blocker0 IS NOT NULL THEN
  IF blocker0->>'blocking_code' IS NULL OR nullif(btrim(blocker0->>'evidence_ref'),'') IS NULL THEN
   terminal_valid:=false; terminal_reason:='BLOCKER_EVIDENCE_INCOMPLETE';
  ELSE terminal_reason:='BLOCKER_READBACK_PRESENT_RETURN_UNATTESTED'; END IF;
 END IF;
 report0:=jsonb_build_object('execution_id',p_execution_id,'operation_code',e.operation_code,
   'cursor',cursor0,'operation_revision_pin_sha256',revision_pin.pin_sha256,
   'step_contract_sha256',contract0,'pinned_step_contract_sha256',pin_contract0,
   'dispatch',jsonb_build_object('dispatch_id',d.dispatch_id,'status',d.status,'cursor_step',d.cursor_step,
     'lane',d.lane,'claimed_by',d.claimed_by,'claimed_at',d.claimed_at,'claim_exact',claim_exact,'reason',dispatch_reason),
   'owner',jsonb_build_object('declared_lane',lane0,'owner_pin_sha256',owner_pin.pin_sha256,'lease_owner',e.lease_owner,
     'lease_fence',e.lease_fence,'lease_expires_at',e.lease_expires_at,'lease_bound',lease_bound,'reason',owner_reason),
   'terminal',jsonb_build_object('status',e.status,'completed_at',e.completed_at,'cursor_readback',cur,
     'canonical_terminal_readback',terminal_readback,'blocker',blocker0,'reason',terminal_reason),
   'occurrence_authority_verified',false,'fact_authority_verified',false,'evidence_registered',false);
 IF e.target_code IS NOT NULL THEN
  SELECT count(*) INTO same_target FROM public.lf_operation_execution x
  WHERE x.operation_code=e.operation_code AND x.target_code=e.target_code AND x.status='IN_PROGRESS';
 END IF;
 IF st.stage IS NOT NULL THEN
  FOREACH k IN ARRAY st.required_pins LOOP
   IF (private.lf_execution_pin_current_v1(p_execution_id,k)).seq IS NULL THEN pins_ok := false; END IF;
  END LOOP;
 END IF;
 f := jsonb_build_object(
  -- continuity and contract pinning
  'execution_pinned_required_contract_preserved',CASE WHEN cont->>'decision'='SUCCESSOR_REQUIRED' THEN false
    WHEN cont->>'decision'='SAME_EXECUTION' AND (private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET')).seq IS NOT NULL THEN true END,
  'recovery_cursor_and_revision_valid',CASE WHEN cont->>'decision'='SUCCESSOR_REQUIRED' THEN false
    WHEN cont->>'decision'='SAME_EXECUTION' AND (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NOT NULL THEN true END,
  'lot_durable_cursor_current',CASE WHEN cur IS NOT NULL AND (cur->>'required')::int>0 THEN true END,
  -- dispatch and single writer
  'recovery_single_writer_idempotent',CASE WHEN lease_live AND d.status='CLAIMED' AND d.claimed_by IS DISTINCT FROM e.lease_owner THEN false
    WHEN lease_live OR d.dispatch_id IS NOT NULL THEN true END,
  'next_eligible_step_dispatched',dispatched,
  'authorized_executor_and_resume_bound',executor_bound,
  'queue_claim_atomic_valid',CASE WHEN d.status='CLAIMED' THEN true END,
  'terminal_or_blocker_claim_valid',terminal_valid,
  -- produced artifacts and receipts bound to the current candidate
  'durable_artifact_and_state_bound',CASE WHEN cand.seq IS NOT NULL OR art.seq IS NOT NULL THEN true END,
  'durable_readback_verified',CASE WHEN art.seq IS NULL OR art.pin_payload->>'readback_sha256' IS NULL THEN NULL
    ELSE art.pin_payload->>'readback_sha256'=art.pin_sha256 END,
  'effective_verdict_current_evidence',CASE WHEN ev.seq IS NULL OR cand.seq IS NULL THEN NULL ELSE ev.pin_payload->>'candidate_sha256'=cand.pin_sha256 END,
  'judgment_exact_subject_and_evidence_valid',CASE WHEN ev.seq IS NULL OR cand.seq IS NULL THEN NULL ELSE ev.pin_payload->>'candidate_sha256'=cand.pin_sha256 END,
  'invalidation_material_graph_propagated',CASE WHEN cand.seq IS NULL OR (val.seq IS NULL AND ev.seq IS NULL) THEN NULL
    ELSE coalesce(val.pin_payload->>'candidate_sha256'=cand.pin_sha256,true) AND coalesce(ev.pin_payload->>'candidate_sha256'=cand.pin_sha256,true) END,
  -- effect scope and identity
  'mutation_target_explicit_and_read_only_preserved',CASE WHEN scope.seq IS NULL THEN NULL
    ELSE scope.pin_sha256=private.lf_sha256_jsonb_v1(private.lf_effect_scope_v1(e)) END,
  'canonical_task_identity_owner_unique',CASE WHEN same_target IS NULL THEN NULL WHEN e.status='IN_PROGRESS' THEN same_target=1 END,
  -- lifecycle layers and terminal readback
  'operation_lifecycle_layers_valid',CASE WHEN st.stage IS NULL THEN NULL ELSE pins_ok AND e.status=ANY(st.allowed_status) END,
  'operation_terminal_readback_valid',CASE WHEN e.status='COMPLETED' THEN (cur->>'pending')::int=0 END,
  -- runtime facts declared by the governed manifest
  'native_executor_mode',to_jsonb(mode),
  'openai_api_live',CASE WHEN mode IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN false END,
  'source_authority_supabase',true);
 RETURN jsonb_build_object('schema_version','LF_EXECUTION_FACTS_V1','outcome','RESOLVED','execution_id',p_execution_id,
  'stage',p_stage,'continuity_readback',report0,'continuity_readback_sha256',private.lf_sha256_jsonb_v1(report0),'resolved',f,'resolved_count',(SELECT count(*) FROM jsonb_each(f) x WHERE x.value<>'null'::jsonb));
END $function$;
SET check_function_bodies=on;
