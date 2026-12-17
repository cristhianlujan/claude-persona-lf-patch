-- R03 / T04 / L07. Declarative graph only; no data conversion or execution cutover.
-- Explicit input: {key: string, from_step: stable integer step_order, major: positive integer}.
-- Legacy string, array of strings or object-map: conservative all-earlier dependencies.
-- The first step's legacy inputs are external; no invented producer or major.
-- Existing active-contract vocabulary follows lf_creator_current_revision_material_v1.
BEGIN;
CREATE FUNCTION private.lf_creator_step_graph_v1(p_operation_code text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,public,private AS $fn$
 WITH RECURSIVE
 all_steps AS MATERIALIZED (
   SELECT s.*,s.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO') AS is_active
   FROM public.lf_operation_step_contracts s WHERE s.operation_code=p_operation_code
 ),
 steps AS MATERIALIZED (
   SELECT s.*,private.lf_operation_step_contract_v1(s.operation_code||'/'||s.step_order::text)->'interface_major' AS interface_major
   FROM all_steps s WHERE is_active
 ),
 -- Normalize legacy shapes without rewriting the source or interpreting arbitrary values as edges.
 entries AS (
   SELECT s.step_order AS consumer,s.execution_order AS consumer_order,e.item,e.ordinal
   FROM steps s CROSS JOIN LATERAL jsonb_array_elements(
     CASE jsonb_typeof(s.input_required)
       WHEN 'array' THEN s.input_required
       WHEN 'string' THEN jsonb_build_array(s.input_required)
       WHEN 'object' THEN CASE WHEN s.input_required ?| ARRAY['key','from_step','major']
         THEN jsonb_build_array(s.input_required)
         ELSE coalesce((SELECT jsonb_agg(to_jsonb(k) ORDER BY k) FROM jsonb_object_keys(s.input_required) k),'[]'::jsonb) END
       ELSE jsonb_build_array(s.input_required)
     END
   ) WITH ORDINALITY e(item,ordinal)
 ),
 classified AS (
   SELECT e.*,
     CASE WHEN jsonb_typeof(item)='string' AND nullif(btrim(item#>>'{}'),'') IS NOT NULL THEN 'LEGACY'
       WHEN jsonb_typeof(item)='object'
         AND item-ARRAY['key','from_step','major']='{}'::jsonb
         AND item ?& ARRAY['key','from_step','major']
         AND jsonb_typeof(item->'key')='string' AND nullif(btrim(item->>'key'),'') IS NOT NULL
         AND jsonb_typeof(item->'from_step')='number' AND item->>'from_step' ~ '^-?[0-9]+$'
         AND jsonb_typeof(item->'major')='number' AND item->>'major' ~ '^[1-9][0-9]*$'
       THEN 'EXPLICIT' ELSE 'INVALID' END AS mode
   FROM entries e
 ),
 explicit_inputs AS (
   SELECT e.consumer,e.consumer_order,e.ordinal,e.item->>'key' AS key,
     e.item->'from_step' AS requested_producer,e.item->'major' AS requested_major,
     p.step_order AS producer,p.execution_order AS producer_order,p.is_active,
     a.interface_major AS producer_major
   FROM classified e
   LEFT JOIN all_steps p ON to_jsonb(p.step_order)=e.item->'from_step'
   LEFT JOIN steps a ON a.step_order=p.step_order AND a.step_id=p.step_id
   WHERE e.mode='EXPLICIT'
 ),
 legacy_inputs AS (
   SELECT e.consumer,e.consumer_order,e.ordinal,e.item#>>'{}' AS key,
     p.step_order AS producer,p.execution_order AS producer_order,p.interface_major AS producer_major
   FROM classified e LEFT JOIN steps p ON p.execution_order<e.consumer_order
   WHERE e.mode='LEGACY'
 ),
 edges AS (
   SELECT consumer,producer,key,requested_major AS major,'EXPLICIT'::text AS mode
   FROM explicit_inputs WHERE producer IS NOT NULL AND is_active
   UNION
   SELECT consumer,producer,key,producer_major,'LEGACY_ALL_PREVIOUS'
   FROM legacy_inputs WHERE producer IS NOT NULL
 ),
 -- Reachability over distinct vertex pairs bounds recursion even for cycles.
 reach(src,dst) AS (
   SELECT producer,consumer FROM edges
   UNION
   SELECT r.src,e.consumer FROM reach r JOIN edges e ON e.producer=r.dst
 ),
 domains(domain) AS (VALUES ('operation'),('step_identity'),('execution_order'),('input_shape'),
   ('producer'),('producer_order'),('major'),('cycle')),
 failures AS (
   SELECT 'operation'::text domain,'LF_CREATOR_OPERATION_NO_ACTIVE_STEPS'::text code,
     'Resolve an operation with active step contracts'::text action,jsonb_build_object('operation_code',p_operation_code) detail
   WHERE NOT EXISTS(SELECT 1 FROM steps)
   UNION ALL SELECT 'step_identity','LF_CREATOR_STEP_IDENTITY_INVALID','Resolve one stable step_order per operation',
     jsonb_build_object('step_order',step_order,'count',count(*)) FROM all_steps
     GROUP BY step_order HAVING step_order IS NULL OR count(*)<>1
   UNION ALL SELECT 'execution_order','LF_CREATOR_EXECUTION_ORDER_INVALID','Declare one unambiguous execution_order per active step',
     jsonb_build_object('execution_order',execution_order,'count',count(*)) FROM steps
     GROUP BY execution_order HAVING execution_order IS NULL OR count(*)<>1
   UNION ALL SELECT 'input_shape','LF_CREATOR_INPUT_SHAPE_INVALID','Use {key,from_step,major} or the existing legacy input shape',
     jsonb_build_object('consumer',consumer,'ordinal',ordinal,'input',item) FROM classified WHERE mode='INVALID'
   UNION ALL SELECT 'producer','LF_CREATOR_PRODUCER_NOT_FOUND','Reference an existing stable step_order in the same operation',
     jsonb_build_object('consumer',consumer,'key',key,'from_step',requested_producer) FROM explicit_inputs WHERE producer IS NULL
   UNION ALL SELECT 'producer','LF_CREATOR_PRODUCER_INACTIVE','Use an active producer or qualify its governed activation',
     jsonb_build_object('consumer',consumer,'key',key,'from_step',requested_producer) FROM explicit_inputs
     WHERE producer IS NOT NULL AND is_active IS NOT TRUE
   UNION ALL SELECT 'producer_order','LF_CREATOR_PRODUCER_ORDER_INVALID','Place the producer before its consumer by execution_order',
     jsonb_build_object('consumer',consumer,'from_step',producer,'producer_order',producer_order,'consumer_order',consumer_order)
     FROM explicit_inputs WHERE producer IS NOT NULL AND (producer_order<consumer_order) IS NOT TRUE
   UNION ALL SELECT 'major','LF_CREATOR_PRODUCER_MAJOR_INCOMPATIBLE','Resolve the producer interface major and revise the dependency or qualify a compatible producer',
     jsonb_build_object('consumer',consumer,'key',key,'from_step',producer,'required_major',requested_major,'producer_major',producer_major)
     FROM explicit_inputs WHERE producer IS NOT NULL AND is_active AND requested_major IS DISTINCT FROM producer_major
   UNION ALL SELECT 'cycle','LF_CREATOR_GRAPH_CYCLE','Remove or redirect the cyclic dependency; revalidate the complete graph',
     jsonb_build_object('step_order',src) FROM reach WHERE src=dst
 ),
 summary AS (
   SELECT jsonb_build_object('verdict',CASE WHEN EXISTS(SELECT 1 FROM failures) THEN 'FAIL' ELSE 'PASS' END,
     'domains',(SELECT jsonb_object_agg(d.domain,CASE WHEN EXISTS(SELECT 1 FROM failures f WHERE f.domain=d.domain)
       THEN 'FAIL' ELSE 'PASS' END) FROM domains d),
     'failures',coalesce((SELECT jsonb_agg(to_jsonb(f) ORDER BY domain,code,detail) FROM failures f),'[]'::jsonb),
     'failure_count',(SELECT count(*) FROM failures),'domains_not_run','[]'::jsonb) AS report
 )
 SELECT jsonb_build_object('operation_code',p_operation_code,
   'steps',coalesce((SELECT jsonb_agg(jsonb_build_object('step_order',s.step_order,'step_id',s.step_id,
     'execution_order',s.execution_order,'interface_major',s.interface_major,'mini_judge_code',s.mini_judge_code,
     'judges',coalesce((SELECT jsonb_agg(b.judge_code ORDER BY b.judge_code)
       FROM public.lf_operation_step_judge_bindings b WHERE b.operation_code=s.operation_code AND b.step_id=s.step_id
         AND b.status='ACTIVE_ENFORCEMENT'),'[]'::jsonb),
     'input_required',s.input_required,
     'inputs',coalesce((SELECT jsonb_agg(x.material ORDER BY x.ordinal,x.material) FROM (
       SELECT e.ordinal,jsonb_build_object('key',e.key,'from_step',e.requested_producer,'major',e.requested_major) AS material
       FROM explicit_inputs e WHERE e.consumer=s.step_order
       UNION ALL SELECT e.ordinal,jsonb_build_object('key',e.key,'from_step',e.producer,'major',e.producer_major)
       FROM legacy_inputs e WHERE e.consumer=s.step_order
     ) x),'[]'::jsonb)) ORDER BY s.execution_order,s.step_order,s.step_id) FROM steps s),'[]'::jsonb),
   'edges',coalesce((SELECT jsonb_agg(to_jsonb(e) ORDER BY producer,consumer,key,major,mode) FROM edges e),'[]'::jsonb),
   'validation_report',summary.report)
 FROM summary
$fn$;

-- Candidate plan for the later Creator interface. FAIL is explicit and
-- cannot become a runnable plan. No effect, grant, pin or judge change.
CREATE FUNCTION private.creator_plan_v1(p_operation_code text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,private AS $fn$
 SELECT g||jsonb_build_object('schema_version','LF_CREATOR_PLAN_V1',
   'ready',g#>>'{validation_report,verdict}'='PASS','effect_authority',false)
 FROM (SELECT private.lf_creator_step_graph_v1(p_operation_code) AS g) x
$fn$;

REVOKE ALL ON FUNCTION private.lf_creator_step_graph_v1(text),private.creator_plan_v1(text)
 FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
