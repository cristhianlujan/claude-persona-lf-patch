-- R04: versioned Merkle projection, no canonical hash cutover.
-- V1 remains the authority for existing admissions, receipts and history.
-- The V2 step pins are derived from the exact immutable V1 preimage.
-- No new persistence, no retroactive pin, no effect authority.
BEGIN;
CREATE FUNCTION private.lf_operation_step_material_from_row_v1(p_code text,s public.lf_operation_step_contracts)
RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT jsonb_build_object(
 'contract',jsonb_build_object('schema','LF_OPERATION_STEP_CONTRACT_V1','interface_major',1,
 'component_code',p_code,'operation_code',s.operation_code,'step_order',s.step_order,
 'step_id',s.step_id,'contract_code',s.contract_code,'purpose',s.purpose,
 'input_required',s.input_required,'output_payload',s.output_payload,'pass_condition',s.pass_condition,
 'fail_condition',s.fail_condition,'block_condition',s.block_condition,'blocking_code',s.blocking_code,
 'mini_judge_code',s.mini_judge_code,'required_evidence_keys',s.required_evidence_keys,
 'next_if_pass',s.next_if_pass,'next_if_blocked',s.next_if_blocked,
 'consumers',jsonb_build_array(jsonb_build_object('consumer_ref',s.operation_code))),
 'implementation',jsonb_build_object('component_code',p_code,'resolver_ref',s.resolver_ref,
 'execution_sql',s.execution_sql))
$fn$;

CREATE OR REPLACE FUNCTION private.lf_operation_step_material_v1(p_code text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,public,private AS $fn$
 SELECT CASE WHEN count(*)=1 THEN jsonb_agg(private.lf_operation_step_material_from_row_v1(p_code,s))->0 END
 FROM public.lf_operation_step_contracts s WHERE s.operation_code||'/'||s.step_order::text=p_code
$fn$;

CREATE FUNCTION private.lf_creator_step_graph_material_v1(p_operation_code text,p_steps jsonb,p_bindings jsonb) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,public,private AS $fn$
 WITH RECURSIVE
 all_steps AS MATERIALIZED (
   SELECT s.*,s.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO') AS is_active
   FROM jsonb_populate_recordset(NULL::public.lf_operation_step_contracts,p_steps) s WHERE s.operation_code=p_operation_code
 ),
 steps AS MATERIALIZED (
   SELECT s.*,(private.lf_operation_step_material_from_row_v1(s.operation_code||'/'||s.step_order::text,jsonb_populate_record(NULL::public.lf_operation_step_contracts,to_jsonb(s)))->'contract')->'interface_major' AS interface_major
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
       FROM jsonb_populate_recordset(NULL::public.lf_operation_step_judge_bindings,p_bindings) b WHERE b.operation_code=s.operation_code AND b.step_id=s.step_id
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

CREATE OR REPLACE FUNCTION private.lf_creator_step_graph_v1(p_operation_code text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,public,private AS $fn$
 SELECT private.lf_creator_step_graph_material_v1(p_operation_code,
  coalesce((SELECT jsonb_agg(to_jsonb(s)) FROM public.lf_operation_step_contracts s WHERE s.operation_code=p_operation_code),'[]'::jsonb),
  coalesce((SELECT jsonb_agg(to_jsonb(b)) FROM public.lf_operation_step_judge_bindings b WHERE b.operation_code=p_operation_code),'[]'::jsonb))
$fn$;

-- Canonical, domain-separated JSONB preimages, no string concatenation ambiguity.
-- R02 component content revision is a candidate fingerprint, not an L09 activation.
CREATE FUNCTION private.lf_operation_merkle_material_v2(p_operation_code text,p_material jsonb,p_graph jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path=pg_catalog,public,private AS $fn$
DECLARE s jsonb; row0 public.lf_operation_step_contracts; material0 jsonb; component0 text;
 deps jsonb; parents jsonb; pins jsonb:='{}'; ordered jsonb:='[]'; rev text;
 failures jsonb:='[]'; graph_report jsonb; domains jsonb;
BEGIN
 graph_report:=p_graph->'validation_report';
 IF jsonb_typeof(graph_report->'failures')='array' THEN failures:=graph_report->'failures'; END IF;
 IF (jsonb_typeof(p_material)='object' AND p_material#>>'{registry,operation_code}'=p_operation_code
     AND jsonb_typeof(p_material->'steps')='array'
     AND jsonb_typeof(p_material->'contracts')='array' AND jsonb_typeof(p_material->'judges')='array'
     AND jsonb_typeof(p_material->'router')='array') IS NOT TRUE THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('domain','material','code','LF_MERKLE_MATERIAL_INVALID','action','Recover the exact canonical V1 operation material'));
 END IF;
 IF (p_graph->>'operation_code'=p_operation_code AND graph_report->>'verdict'='PASS'
     AND jsonb_typeof(p_graph->'steps')='array' AND jsonb_typeof(p_graph->'edges')='array') IS NOT TRUE THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('domain','graph','code','LF_MERKLE_GRAPH_UNRESOLVED','action','Resolve and validate the complete R03 graph'));
 END IF;
 IF jsonb_typeof(p_material->'steps')='array' AND jsonb_typeof(p_graph->'steps')='array'
 AND jsonb_array_length(p_material->'steps')<>jsonb_array_length(p_graph->'steps') THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('domain','material','code','LF_MERKLE_STEP_SET_MISMATCH','action','Reconcile the canonical active step set and graph'));
 END IF;
 IF jsonb_array_length(failures)=0 THEN
  FOR s IN SELECT value FROM jsonb_array_elements(p_graph->'steps')
   ORDER BY (value->>'execution_order')::int,(value->>'step_order')::int LOOP
   SELECT x.* INTO row0 FROM jsonb_populate_recordset(NULL::public.lf_operation_step_contracts,p_material->'steps') x
    WHERE x.operation_code=p_operation_code AND x.step_order::text=s->>'step_order'
    AND x.step_id=s->>'step_id' AND x.execution_order::text=s->>'execution_order';
   IF NOT FOUND THEN
    failures:=failures||jsonb_build_array(jsonb_build_object('domain','material','code','LF_MERKLE_STEP_SOURCE_MISSING',
      'action','Recover the exact source row for this step','detail',jsonb_build_object('step_order',s->'step_order')));
    CONTINUE;
   END IF;
   material0:=private.lf_operation_step_material_from_row_v1(p_operation_code||'/'||row0.step_order::text,row0);
   component0:=private.lf_component_revision_digest_v1('OPERATION_STEP',p_operation_code||'/'||row0.step_order::text,material0->'contract',material0->'implementation');
   SELECT coalesce(jsonb_agg(to_jsonb(p.producer) ORDER BY p.producer),'[]'::jsonb),
    coalesce(jsonb_agg(jsonb_build_array(p.producer,pins#>>ARRAY[p.producer::text,'revision_sha256']) ORDER BY p.producer),'[]'::jsonb)
   INTO deps,parents FROM (
    SELECT DISTINCT (e->>'producer')::int AS producer FROM jsonb_array_elements(p_graph->'edges') e
    WHERE e->>'consumer'=s->>'step_order') p;
   IF component0 IS NULL OR EXISTS(SELECT 1 FROM jsonb_array_elements(parents) a WHERE a->1='null'::jsonb) THEN
    failures:=failures||jsonb_build_array(jsonb_build_object('domain','dependency','code','LF_MERKLE_PARENT_UNRESOLVED',
      'action','Recover the exact preceding producer revisions','detail',jsonb_build_object('step_order',s->'step_order')));
    CONTINUE;
   END IF;
   rev:=private.lf_component_digest_v1(jsonb_build_array('LF_STEP_MERKLE_V1',component0,parents));
   pins:=pins||jsonb_build_object(row0.step_order::text,jsonb_build_object(
     'step_order',row0.step_order,'step_id',row0.step_id,'execution_order',row0.execution_order,
     'component_revision_sha256',component0,'revision_sha256',rev,'producer_steps',deps));
   ordered:=ordered||jsonb_build_array(rev);
  END LOOP;
 END IF;
 domains:=coalesce(graph_report->'domains','{}'::jsonb)||jsonb_build_object(
  'material',CASE WHEN EXISTS(SELECT 1 FROM jsonb_array_elements(failures) f WHERE f->>'domain'='material') THEN 'FAIL' ELSE 'PASS' END,
  'graph',CASE WHEN EXISTS(SELECT 1 FROM jsonb_array_elements(failures) f WHERE f->>'domain'='graph') THEN 'FAIL' ELSE 'PASS' END,
  'dependency',CASE WHEN EXISTS(SELECT 1 FROM jsonb_array_elements(failures) f WHERE f->>'domain'='dependency') THEN 'FAIL'
   WHEN jsonb_array_length(failures)>0 THEN 'NOT_RUN' ELSE 'PASS' END);
 RETURN jsonb_build_object('schema_version','LF_OPERATION_MERKLE_V2','operation_code',p_operation_code,'effect_authority',false,
  'revision_sha256_v1',CASE WHEN jsonb_typeof(p_material)='object' THEN private.lf_component_digest_v1(p_material) END,
  'revision_sha256_v2',CASE WHEN jsonb_array_length(failures)=0 THEN private.lf_component_digest_v1(ordered) END,
  'non_step_sha256',CASE WHEN jsonb_typeof(p_material)='object' THEN private.lf_component_digest_v1(p_material-'steps') END,
  'step_pins',CASE WHEN jsonb_array_length(failures)=0 THEN pins ELSE '{}'::jsonb END,
  'validation_report',jsonb_build_object('verdict',CASE WHEN jsonb_array_length(failures)=0 THEN 'PASS' ELSE 'FAIL' END,
   'domains',domains,'failures',failures,'failure_count',jsonb_array_length(failures),
   'domains_not_run',CASE WHEN domains->>'dependency'='NOT_RUN' THEN '["dependency"]'::jsonb ELSE '[]'::jsonb END));
END $fn$;

CREATE FUNCTION private.lf_operation_revision_projection_v2(p_operation_code text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,public,private AS $fn$
 SELECT private.lf_operation_merkle_material_v2(p_operation_code,
  CASE WHEN EXISTS(SELECT 1 FROM public.lf_operation_registry r WHERE r.operation_code=p_operation_code)
  THEN private.lf_operation_revision_material_v1(p_operation_code) END,
  private.lf_creator_step_graph_v1(p_operation_code))
$fn$;

-- Opt-in V2 only. No switch is installed in V1; its consumers and old receipts
-- retain their exact preimage. Non-step material remains guarded by V1.
CREATE FUNCTION public.lf_operation_revision_sha256_v2(p_operation_code text) RETURNS text
LANGUAGE sql STABLE SET search_path=pg_catalog,private AS $fn$
 SELECT private.lf_operation_revision_projection_v2(p_operation_code)->>'revision_sha256_v2'
$fn$;

-- Derive pins from authenticated Creator history, or from the existing generic
-- admission pin plus exact operation archive/live preimage. Never backfill.
CREATE FUNCTION private.lf_creator_step_pins_v1(p_execution_id text) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path=pg_catalog,public,private AS $fn$
DECLARE e public.lf_operation_execution; k public.lf_creator_execution_revision_pin_v1;
 p private.lf_execution_pins_v1; payload jsonb; revision text; src text; failure text;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN failure:='LF_MERKLE_EXECUTION_NOT_FOUND';
 ELSE
  SELECT * INTO k FROM public.lf_creator_execution_revision_pin_v1 WHERE execution_id=p_execution_id;
  IF FOUND THEN
   revision:=k.revision_sha256;
   IF k.identity_sha256 IS DISTINCT FROM public.lf_creator_execution_identity_v1(e)
    OR (e.manifest ? 'creator_continuity_binding' AND e.manifest#>>'{creator_continuity_binding,operation_revision_sha256}' IS DISTINCT FROM revision)
   THEN failure:='LF_MERKLE_CREATOR_PIN_IDENTITY_INVALID';
   ELSE
    SELECT h.revision_payload INTO payload FROM public.lf_creator_revision_history_v1 h WHERE h.revision_sha256=revision;
    src:='CREATOR_HISTORY_EXACT';
   END IF;
  ELSE
   SELECT * INTO p FROM private.lf_execution_pins_v1 x WHERE x.execution_id=p_execution_id
    AND x.pin_kind='OPERATION_REVISION' AND x.pin_key=e.operation_code ORDER BY x.seq LIMIT 1;
   IF NOT FOUND OR p.pin_payload->>'source' IS DISTINCT FROM 'OPERATION_REVISION_AT_ADMISSION'
     OR (SELECT count(*) FROM private.lf_execution_pins_v1 x WHERE x.execution_id=p_execution_id AND x.pin_kind='OPERATION_REVISION')<>1
   THEN failure:='LF_MERKLE_ADMISSION_PIN_UNATTESTED';
   ELSE
    revision:=p.pin_sha256;
    SELECT r.contract INTO payload FROM private.lf_component_revisions_v1 r
     WHERE r.component_type='OPERATION' AND r.component_code=e.operation_code
     AND r.contract_sha256=revision AND r.implementation='{"schema_version":"LF_OPERATION_REVISION_MATERIAL_V1"}'::jsonb;
    IF FOUND THEN src:='ARCHIVED_EXACT';
    ELSIF EXISTS(SELECT 1 FROM public.lf_operation_registry r WHERE r.operation_code=e.operation_code)
      AND public.lf_operation_revision_sha256_v1(e.operation_code)=revision THEN
     payload:=private.lf_operation_revision_material_v1(e.operation_code);src:='LIVE_EXACT';
    END IF;
   END IF;
  END IF;
 END IF;
 IF failure IS NULL AND (revision ~ '^[a-f0-9]{64}$' AND payload#>>'{registry,operation_code}'=e.operation_code
   AND jsonb_typeof(payload->'steps')='array' AND private.lf_component_digest_v1(payload)=revision) IS NOT TRUE
 THEN failure:='LF_MERKLE_HISTORY_UNATTESTED'; END IF;
 IF failure IS NOT NULL THEN
  RETURN jsonb_build_object('execution_id',p_execution_id,'operation_code',e.operation_code,'effect_authority',false,'step_pins','{}'::jsonb,
   'validation_report',jsonb_build_object('verdict','FAIL','domains',jsonb_build_object('history','FAIL'),
   'failures',jsonb_build_array(jsonb_build_object('domain','history','code',failure,'action','Recover the existing authenticated admission pin and exact immutable revision material; do not fabricate a pin')),
   'failure_count',1,'domains_not_run',jsonb_build_array('graph','dependency')));
 END IF;
 -- Binding/judge lists are not fabricated from historical material. R03 edges
 -- depend on the exact step contracts; non-step and binding authority is V1.
 RETURN private.lf_operation_merkle_material_v2(e.operation_code,payload,
   private.lf_creator_step_graph_material_v1(e.operation_code,payload->'steps','[]'::jsonb))
   ||jsonb_build_object('execution_id',p_execution_id,'source_kind',src);
END $fn$;

CREATE FUNCTION private.creator_step_invalidated_v1(p_execution_id text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,private AS $fn$
 WITH pinned AS MATERIALIZED (SELECT private.lf_creator_step_pins_v1(p_execution_id) p),
 live AS MATERIALIZED (SELECT p,private.lf_operation_revision_projection_v2(p->>'operation_code') c FROM pinned),
 old_steps AS (SELECT x.key,x.value FROM live CROSS JOIN LATERAL jsonb_each(p->'step_pins') x),
 new_steps AS (SELECT x.key,x.value FROM live CROSS JOIN LATERAL jsonb_each(c->'step_pins') x),
 diffs AS (
  SELECT coalesce(a.key,b.key) AS key,a.value AS old0,b.value AS new0
  FROM old_steps a FULL JOIN new_steps b ON a.key=b.key
 ), failures AS (
  SELECT coalesce(p#>'{validation_report,failures}','[]'::jsonb)||coalesce(c#>'{validation_report,failures}','[]'::jsonb) f FROM live
 )
 SELECT jsonb_build_object('execution_id',p_execution_id,'operation_code',p->>'operation_code','effect_authority',false,
  'pinned_revision_sha256_v2',p->>'revision_sha256_v2','current_revision_sha256_v2',c->>'revision_sha256_v2',
  'non_step_changed',p->>'non_step_sha256' IS DISTINCT FROM c->>'non_step_sha256',
  'invalidated_steps',CASE WHEN jsonb_array_length(f)=0 THEN coalesce((
   SELECT jsonb_agg(jsonb_build_object('step_order',key::int,'step_id',coalesce(new0->>'step_id',old0->>'step_id'),
    'reason',CASE WHEN old0 IS NULL THEN 'ADDED' WHEN new0 IS NULL THEN 'REMOVED'
     WHEN (old0->>'component_revision_sha256') IS DISTINCT FROM (new0->>'component_revision_sha256')
       OR (old0->'producer_steps') IS DISTINCT FROM (new0->'producer_steps') THEN 'DIRECT' ELSE 'DEPENDENCY' END)
    ORDER BY coalesce((new0->>'execution_order')::int,(old0->>'execution_order')::int),key::int)
   FROM diffs WHERE (old0->>'revision_sha256') IS DISTINCT FROM (new0->>'revision_sha256')),'[]'::jsonb)
   ELSE '[]'::jsonb END,
  'validation_report',jsonb_build_object('verdict',CASE WHEN jsonb_array_length(f)=0 THEN 'PASS' ELSE 'FAIL' END,
   'domains',jsonb_build_object('pinned',p#>>'{validation_report,verdict}','current',c#>>'{validation_report,verdict}'),
   'failures',f,'failure_count',jsonb_array_length(f),'domains_not_run','[]'::jsonb))
 FROM live CROSS JOIN failures
$fn$;

-- Separate opt-in context, no relaxation of the old fixed structure guard.
-- Existing consumers continue reading V1 unchanged. V2 is diagnostic until
-- governed selective-consumer qualification and cutover are authorized.
CREATE FUNCTION public.lf_creator_pinned_context_v2(p_execution_id text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,public,private AS $fn$
 WITH old0 AS MATERIALIZED (SELECT public.lf_creator_pinned_context_v1(p_execution_id) AS ctx),
 pins AS MATERIALIZED (SELECT private.lf_creator_step_pins_v1(p_execution_id) AS p)
 SELECT jsonb_build_object('schema_version','LF_CREATOR_PINNED_CONTEXT_V2','legacy_context',ctx,
  'legacy_context_accepted',ctx IS NOT NULL,'step_pins',p->'step_pins',
  'pinned_revision_sha256_v2',p->>'revision_sha256_v2',
  'invalidation',private.creator_step_invalidated_v1(p_execution_id),
  'validation_report',p->'validation_report','effect_authority',false)
 FROM old0 CROSS JOIN pins
$fn$;

REVOKE ALL ON FUNCTION private.lf_operation_step_material_from_row_v1(text,public.lf_operation_step_contracts),
 private.lf_creator_step_graph_material_v1(text,jsonb,jsonb),
 private.lf_operation_merkle_material_v2(text,jsonb,jsonb),private.lf_operation_revision_projection_v2(text),
 public.lf_operation_revision_sha256_v2(text),private.lf_creator_step_pins_v1(text),
 private.creator_step_invalidated_v1(text),public.lf_creator_pinned_context_v2(text)
 FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
