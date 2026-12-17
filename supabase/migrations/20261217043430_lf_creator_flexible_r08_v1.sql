-- R08: read-only capability subscriptions and profile-node template.
-- No promotion, activation, binding write or profile/node materialization.
-- CAPABILITY is not yet a registered L09 component type. The native promoted
-- version lineage is the only existing authority for fresh discovery here;
-- this projection does not certify L09 compatibility or authorize execution.
BEGIN;
CREATE FUNCTION private.capability_resolve_v1(p_profile_spec jsonb) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,public,private AS $fn$
 WITH RECURSIVE
 spec AS (
 SELECT p_profile_spec->>'profile_code' profile_code,p_profile_spec->>'execution_id' execution_id,
  p_profile_spec->'capabilities' refs,
  (jsonb_typeof(p_profile_spec)='object' AND jsonb_typeof(p_profile_spec->'profile_code')='string'
    AND nullif(btrim(p_profile_spec->>'profile_code'),'') IS NOT NULL
    AND jsonb_typeof(p_profile_spec->'capabilities')='array'
    AND (NOT (p_profile_spec ? 'execution_id') OR
      (jsonb_typeof(p_profile_spec->'execution_id')='string' AND nullif(btrim(p_profile_spec->>'execution_id'),'') IS NOT NULL))) IS TRUE AS valid
 ), requested AS (
 SELECT e.ordinal,e.item,e.item#>>'{}' AS ref,
  CASE WHEN jsonb_typeof(e.item)='string' AND e.item#>>'{}' ~ '^[A-Z][A-Z0-9_]*@(0|[1-9][0-9]*)$'
   THEN split_part(e.item#>>'{}','@',1) END AS code,
  CASE WHEN jsonb_typeof(e.item)='string' AND e.item#>>'{}' ~ '^[A-Z][A-Z0-9_]*@(0|[1-9][0-9]*)$'
   THEN split_part(e.item#>>'{}','@',2) END AS major
 FROM spec s CROSS JOIN LATERAL jsonb_array_elements(
  CASE WHEN jsonb_typeof(s.refs)='array' THEN s.refs ELSE '[]'::jsonb END
 ) WITH ORDINALITY e(item,ordinal)
 ), context AS (
 SELECT s.*,s.execution_id IS NULL OR EXISTS(SELECT 1 FROM public.lf_operation_execution e
 WHERE e.execution_id=s.execution_id AND e.target_type='PERFIL' AND e.target_code=s.profile_code) AS bound_context
 FROM spec s
 ), sources AS (
 SELECT DISTINCT r.code,v.version,v.version_major,v.version_minor,v.version_patch,v.release_state,
  v.supersedes_version,v.manifest_sha256
 FROM requested r JOIN public.lf_capability_current c ON c.capability_code=r.code
 JOIN public.lf_capability_version_registry v ON v.capability_code=c.capability_code
 AND v.version=c.version AND v.manifest_sha256=c.manifest_sha256
 CROSS JOIN context x WHERE x.execution_id IS NULL
 AND v.release_state='RELEASED'
 ), lineage(code,version,version_major,version_minor,version_patch,release_state,supersedes_version,manifest_sha256) AS (
 SELECT * FROM sources
 UNION
 SELECT l.code,v.version,v.version_major,v.version_minor,v.version_patch,v.release_state,
 v.supersedes_version,v.manifest_sha256
 FROM lineage l JOIN public.lf_capability_version_registry v ON v.capability_code=l.code AND v.version=l.supersedes_version
 WHERE (v.version_major,v.version_minor,v.version_patch)<(l.version_major,l.version_minor,l.version_patch)
 ), resolved AS (
 SELECT r.*,c.status AS capability_status,
  EXISTS(SELECT 1 FROM public.lf_capability_version_registry v WHERE v.capability_code=r.code AND v.version_major::text=r.major) major_exists,
  x.execution_id,x.bound_context,
  b.bound_version,b.bound_manifest_sha256,b.binding_state,
  v.version AS selected_version,v.manifest_sha256 AS selected_hash,v.release_state AS selected_state,
  v.version_major AS selected_major,
  CASE WHEN x.execution_id IS NOT NULL THEN 'PINNED_BINDING' ELSE 'PROMOTED_VERSION_LINEAGE' END resolution
 FROM requested r CROSS JOIN context x
 LEFT JOIN public.lf_capability_registry c ON c.capability_code=r.code
 LEFT JOIN public.lf_capability_binding b ON b.execution_id=x.execution_id AND b.capability_code=r.code
 LEFT JOIN LATERAL (
   SELECT a.version,a.manifest_sha256,a.release_state,a.version_major,a.version_minor,a.version_patch
   FROM lineage a WHERE x.execution_id IS NULL AND a.code=r.code AND a.version_major::text=r.major
   AND a.release_state='RELEASED'
   UNION ALL
   SELECT z.version,z.manifest_sha256,z.release_state,z.version_major,z.version_minor,z.version_patch
   FROM public.lf_capability_version_registry z WHERE x.execution_id IS NOT NULL AND x.bound_context
    AND z.capability_code=r.code AND z.version=b.bound_version AND z.manifest_sha256=b.bound_manifest_sha256
    AND z.version_major::text=r.major AND b.binding_state IN ('BOUND','PINNED')
    AND z.release_state='RELEASED'
   ORDER BY version_major DESC,version_minor DESC,version_patch DESC LIMIT 1
 ) v ON true
 ), failures AS (
 SELECT 'spec'::text domain,'LF_CAPABILITY_SPEC_INVALID'::text code,'Declare profile_code and a capabilities array of code@major references'::text action,'{}'::jsonb detail FROM spec WHERE NOT valid
 UNION ALL SELECT 'context','LF_CAPABILITY_BINDING_CONTEXT_INVALID','Recover the exact execution for this profile',jsonb_build_object('execution_id',execution_id) FROM context WHERE NOT bound_context
 UNION ALL SELECT 'reference','LF_CAPABILITY_REFERENCE_INVALID','Use a canonical capability_code@major reference',jsonb_build_object('ordinal',ordinal,'reference',item) FROM resolved WHERE code IS NULL
 UNION ALL SELECT 'reference','LF_CAPABILITY_REFERENCE_DUPLICATE','Declare each capability major only once',jsonb_build_object('reference',ref,'count',count(*)) FROM resolved WHERE code IS NOT NULL GROUP BY ref HAVING count(*)>1
 UNION ALL SELECT 'binding','LF_CAPABILITY_BINDING_MAJOR_AMBIGUOUS','An execution binding supports one major per capability; reconcile the profile subscription before execution',jsonb_build_object('capability_code',code) FROM resolved WHERE code IS NOT NULL AND execution_id IS NOT NULL GROUP BY code HAVING count(DISTINCT major)>1
 UNION ALL SELECT 'catalog','LF_CAPABILITY_CODE_NOT_FOUND','Resolve the capability in the existing registry',jsonb_build_object('reference',ref) FROM resolved WHERE code IS NOT NULL AND capability_status IS NULL
 UNION ALL SELECT 'catalog','LF_CAPABILITY_INACTIVE','Use an active capability or recover its governed lifecycle',jsonb_build_object('reference',ref) FROM resolved WHERE capability_status IS NOT NULL AND capability_status<>'ACTIVE'
 UNION ALL SELECT 'major','LF_CAPABILITY_MAJOR_NOT_FOUND','Subscribe to an existing major or qualify a new major',jsonb_build_object('reference',ref) FROM resolved WHERE capability_status IS NOT NULL AND NOT major_exists
 UNION ALL SELECT 'version','LF_CAPABILITY_RELEASE_NOT_RESOLVED','Recover a released version on the promoted lineage for the subscribed major; do not select an unpromoted version',jsonb_build_object('reference',ref)
 FROM resolved WHERE capability_status IS NOT NULL AND major_exists AND execution_id IS NULL AND selected_version IS NULL
 UNION ALL SELECT 'binding','LF_CAPABILITY_PIN_NOT_RESOLVED','Recover the exact bound version, hash and subscribed major through the existing binding authority',jsonb_build_object('reference',ref,'bound_version',bound_version,'binding_state',binding_state)
 FROM resolved WHERE capability_status IS NOT NULL AND major_exists AND execution_id IS NOT NULL AND selected_version IS NULL
 ), domains(domain) AS (VALUES('spec'),('context'),('reference'),('catalog'),('major'),('version'),('binding'))
 SELECT jsonb_build_object('schema_version','LF_CAPABILITY_PROFILE_RESOLUTION_V1',
  'profile_code',(SELECT profile_code FROM spec),'effect_authority',false,
  'l09_capability_type_registered',EXISTS(SELECT 1 FROM private.lf_component_types_v1 WHERE component_type='CAPABILITY' AND execution_supported),
  'capabilities',CASE WHEN EXISTS(SELECT 1 FROM failures) THEN '[]'::jsonb ELSE coalesce(
   (SELECT jsonb_agg(jsonb_build_object('reference',ref,'capability_code',code,'major',selected_major,
    'version',selected_version,'manifest_sha256',selected_hash,'resolution',resolution) ORDER BY ordinal) FROM resolved),'[]'::jsonb) END,
  'validation_report',jsonb_build_object('verdict',CASE WHEN EXISTS(SELECT 1 FROM failures) THEN 'FAIL' ELSE 'PASS' END,
   'domains',(SELECT jsonb_object_agg(d.domain,CASE WHEN EXISTS(SELECT 1 FROM failures f WHERE f.domain=d.domain) THEN 'FAIL' ELSE 'PASS' END) FROM domains d),
   'failures',coalesce((SELECT jsonb_agg(to_jsonb(f) ORDER BY domain,code,detail) FROM failures f),'[]'::jsonb),
   'failure_count',(SELECT count(*) FROM failures),'domains_not_run','[]'::jsonb))
$fn$;

-- Template only. The authorized Creator closure may materialize the returned
-- node through the existing Núcleo writer. Existing hierarchy and HEREDA
-- semantics are reused; rules are never copied to the profile.
CREATE FUNCTION private.lf_creator_profile_node_template_v1(p_profile_code text,p_scope_node text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,plataforma AS $fn$
 WITH target AS (
 SELECT 'PERFIL.'||p_profile_code AS code,p_scope_node AS parent,
   CASE n.nivel WHEN 'GLOBAL' THEN 'AMBITO' WHEN 'AMBITO' THEN 'MODULO' WHEN 'MODULO' THEN 'COMPONENTE' END AS level,
   n.codigo AS found_parent
 FROM (SELECT 1) x LEFT JOIN plataforma.nucleo_nodos n ON n.codigo=p_scope_node
 ), failures AS (
 SELECT 'identity'::text domain,'LF_PROFILE_NODE_IDENTITY_INVALID'::text code,'Provide the canonical profile code'::text action
 WHERE (p_profile_code ~ '^[A-Za-z0-9][A-Za-z0-9_-]*$') IS NOT TRUE
 UNION ALL SELECT 'scope','LF_PROFILE_NODE_SCOPE_INVALID','Resolve an existing GLOBAL, AMBITO or MODULO parent from Núcleo' FROM target WHERE found_parent IS NULL OR level IS NULL
 UNION ALL SELECT 'existing_node','LF_PROFILE_NODE_PARENT_CONFLICT','Reconcile the existing node through governed succession; do not reparent silently'
 FROM target t JOIN plataforma.nucleo_nodos n ON n.codigo=t.code
 WHERE n.padre IS DISTINCT FROM t.parent OR n.nivel IS DISTINCT FROM t.level
 ), domains(domain) AS (VALUES('identity'),('scope'),('existing_node'))
 SELECT jsonb_build_object('schema_version','LF_PROFILE_NODE_TEMPLATE_V1','effect_authority',false,
  'node',CASE WHEN NOT EXISTS(SELECT 1 FROM failures) THEN jsonb_build_object('codigo',code,'padre',parent,'nivel',level,
   'pantalla_id',NULL,'nota','Profile scope inheritance; no copied rules') END,
  'inheritance','HEREDA','validation_report',jsonb_build_object(
   'verdict',CASE WHEN EXISTS(SELECT 1 FROM failures) THEN 'FAIL' ELSE 'PASS' END,
   'domains',(SELECT jsonb_object_agg(d.domain,CASE WHEN EXISTS(SELECT 1 FROM failures f WHERE f.domain=d.domain) THEN 'FAIL' ELSE 'PASS' END) FROM domains d),
   'failures',coalesce((SELECT jsonb_agg(to_jsonb(f) ORDER BY domain,code) FROM failures f),'[]'::jsonb),
   'failure_count',(SELECT count(*) FROM failures),'domains_not_run','[]'::jsonb))
 FROM target
$fn$;
REVOKE ALL ON FUNCTION private.capability_resolve_v1(jsonb),private.lf_creator_profile_node_template_v1(text,text)
 FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
