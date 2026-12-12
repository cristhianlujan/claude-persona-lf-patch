import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [repoPath, distribution, python = 'python3'] = process.argv.slice(2);
const repo = resolve(repoPath);
const { PGlite } = await import(pathToFileURL(join(distribution, 'index.js')));
const git = (path) => execFileSync('git', ['-C', repo, 'show', 'HEAD:' + path]);
const previous = git('supabase/migrations/20261210174000_lf_sandbox_construction_register_safe_v2.sql').toString();
const base = JSON.parse(previous.match(/\$manifest\$([\s\S]*?)\$manifest\$/)[1]);
const migration = (suffix) => {
  const names = execFileSync('git',['-C',repo,'ls-tree','--name-only','HEAD:supabase/migrations'],{encoding:'utf8'});
  const [file] = names.split(/\r?\n/).filter(n => n.endsWith('_'+suffix+'.sql'));
  assert.ok(file, suffix);
  return [file,git('supabase/migrations/'+file).toString()];
};
const db = new PGlite();
const scalar = async (sql, args = []) => (await db.query(sql, args)).rows[0].value;
const prior = 'c6c4a478991e064830dc0a80166b42b53c59cbb7dce92115a50808c45749d426';
const revision = 'fda62accf79c1a507fd8d8034b1523cb09a453ca38048a7ac6e184f6d5c81c4d';
const interfaceHash = '2bc60418f84c93e151cefd510d237abf361f6583a93ab6a1199fdac85ca5e6cb';
const contractHash = 'd1c185d4db2a2bbf639819337b0e9850f688eb5a04de168e48cb725757f3050c';
try {
  const server = await scalar("SELECT current_setting('server_version') AS value");
  assert.match(server, /^17\./);
  await db.exec(`
    CREATE SCHEMA private;
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role; CREATE ROLE supabase_read_only_user;
    CREATE TABLE public.lf_operation_execution(execution_id text,operation_code text,target_type text,
      status text,target_repo text,target_code text,target_path text,manifest jsonb);
    CREATE TABLE public.lf_capability_registry(capability_code text,status text);
    CREATE TABLE public.lf_capability_version_registry(capability_code text,version text,version_major int,version_minor int,
      version_patch int,release_state text,supersedes_version text,manifest jsonb,manifest_sha256 text,source_ref text,
      docs_ref text,validator_ref text,created_by_execution_id text);
    CREATE TABLE public.lf_capability_current(capability_code text,version text,manifest_sha256 text);
    CREATE TABLE public.lf_capability_binding(execution_id text,capability_code text,bound_version text,
      bound_manifest_sha256 text,binding_state text);
    CREATE TABLE public.fixture_qualification(revision text PRIMARY KEY);
    CREATE FUNCTION private.lf_component_digest_v1(jsonb) RETURNS text LANGUAGE sql IMMUTABLE AS
      $$ SELECT encode(sha256(convert_to($1::text,'UTF8')),'hex') $$;
    CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(text) RETURNS jsonb LANGUAGE sql STABLE AS
      $$ SELECT '{"code":"ROUTER_DOWNSTREAM_AUTHORITY_VALID"}'::jsonb $$;
    CREATE FUNCTION public.lf_qualification_current_v1(text,text,text) RETURNS boolean LANGUAGE sql STABLE AS
      $$ SELECT EXISTS(SELECT FROM public.fixture_qualification WHERE revision=$3) $$;
    CREATE FUNCTION private.lf_component_readback_projection_v1(q jsonb) RETURNS jsonb LANGUAGE sql STABLE AS $$
      SELECT jsonb_build_object('components',coalesce(jsonb_agg(jsonb_build_object(
        'key',jsonb_build_object('type','CAPABILITY','code',v.capability_code),'identity',jsonb_build_object('state','PRESENT'),
        'revision',jsonb_build_object('state','KNOWN','kind','CAPABILITY_VERSION','version',v.version,'manifest_sha256',v.manifest_sha256),
        'activation',jsonb_build_object('source',CASE WHEN q->>'mode'='CURRENT' THEN 'lf_capability_current' ELSE 'lf_capability_binding' END,
          'state',CASE WHEN q->>'mode'='CURRENT' THEN 'ACTIVE' ELSE 'PINNED' END))), '[]'::jsonb))
      FROM public.lf_capability_version_registry v
      WHERE EXISTS (SELECT FROM jsonb_array_elements(q->'keys') k WHERE k->>'code'=v.capability_code)
      AND ((q->>'mode'='CURRENT' AND EXISTS (SELECT FROM public.lf_capability_current c
        WHERE c.capability_code=v.capability_code AND c.manifest_sha256=v.manifest_sha256))
      OR (q->>'mode'='PINNED' AND EXISTS (SELECT FROM public.lf_capability_binding b
        WHERE b.execution_id=q->>'execution_id' AND b.capability_code=v.capability_code AND b.bound_manifest_sha256=v.manifest_sha256)))
    $$;
    CREATE TYPE private.fixture_pin AS (pin_sha256 text);
    CREATE FUNCTION private.lf_execution_pin_current_v1(text,text) RETURNS private.fixture_pin LANGUAGE sql AS $$SELECT ROW(repeat('a',64))::private.fixture_pin$$;
    CREATE FUNCTION private.lf_lifecycle_creator_generic_qualified_v1(text,text,jsonb) RETURNS boolean LANGUAGE sql AS $$SELECT true$$;
    CREATE FUNCTION public.lf_profile_continuity_qualification_read_v1(text,text) RETURNS boolean LANGUAGE sql AS $$SELECT true$$;
    CREATE FUNCTION private.lf_operation_stage_contract_readback_v1(jsonb) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
    INSERT INTO public.lf_capability_registry VALUES('SANDBOX_CONSTRUCTION','ACTIVE');
    INSERT INTO public.lf_operation_execution VALUES
      ('FIXTURE-CREATOR','CREACION_PERFIL_LF','PERFIL','IN_PROGRESS',NULL,NULL,NULL,'{}'),
      ('FIXTURE-OTHER','INGESTA_EMPRESARIAL_SALY','PERFIL','IN_PROGRESS',NULL,NULL,NULL,'{}');
  `);
  await db.exec(git('supabase/migrations/20261210040801_lf_capability_interface_discovery_v1.sql').toString());
  await db.query(`INSERT INTO public.lf_capability_version_registry VALUES
    ('SANDBOX_CONSTRUCTION','2.0.0',2,0,0,'RELEASED','1.0.0',$1::jsonb,$2,'src','docs','test','fixture')`,[base,prior]);
  await db.query("INSERT INTO public.lf_capability_current VALUES ('SANDBOX_CONSTRUCTION','2.0.0',$1)",[prior]);
  await db.query('INSERT INTO public.fixture_qualification VALUES ($1)',[prior]);
  const [legacyName, legacySql] = migration('lf_evaluation_material_readback_v1');
  const [needName, needSql] = migration('lf_capability_interface_need_v1');
  const legacyRpc = migration('lf_component_modular_context_readback_v1')[1]
    .match(/CREATE OR REPLACE FUNCTION public\.lf_component_readback_v1[\s\S]*?\$function\$;/)[0];
  await db.exec(legacyRpc);
  await db.exec('REVOKE ALL ON FUNCTION public.lf_component_readback_v1(text,jsonb,jsonb) FROM PUBLIC; ' +
    'GRANT EXECUTE ON FUNCTION public.lf_component_readback_v1(text,jsonb,jsonb) TO service_role');
  const authorizeTrain = async (name) => db.query(`INSERT INTO public.lf_operation_execution VALUES
    ('EXEC-DB-TRAIN-PR1-'||left($1,14)||'-R1','ACTUALIZACION_DB_LF','MIGRATION','IN_PROGRESS',
      'cristhianlujan/claude-persona-lf-patch',$1,'supabase/migrations/'||$1||'.sql',
      '{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1"}')`,[name.replace(/\.sql$/,'')]);
  await authorizeTrain(legacyName);
  await db.exec(legacySql);
  await db.query("UPDATE public.lf_capability_current SET version='2.1.0',manifest_sha256=$1",[revision]);
  await db.query('INSERT INTO public.fixture_qualification VALUES ($1)',[revision]);
  await db.query("INSERT INTO public.lf_capability_binding VALUES ('FIXTURE-CREATOR','SANDBOX_CONSTRUCTION','2.1.0',$1,'PINNED')",[revision]);
  await db.exec(`UPDATE public.lf_operation_execution SET target_repo='fixture/repo',
    manifest='{"governed_caller_method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1","caller_workflow_ref":"fixture/workflow"}'
    WHERE execution_id IN ('FIXTURE-CREATOR','FIXTURE-OTHER')`);
  const caller = {repository:'fixture/repo',run_id:'123456',workflow_sha:'a'.repeat(40),workflow_ref:'fixture/workflow',
    method:'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'};
  const request = (requirement, mode = 'CURRENT', execution = 'FIXTURE-CREATOR') => ({
    mode,execution_id:execution,keys:[],checks:[],comparisons:[],include:[],page:{size:20,after:[]},
    modular_context:{interface:requirement}
  });
  const read = (requirement, mode, execution = 'FIXTURE-CREATOR', identity = caller) =>
    scalar('SELECT public.lf_component_readback_v1($1,$2::jsonb,$3::jsonb) AS value',
      [execution,identity,request(requirement,mode,execution)]);
  const exact = {interface_code:'EVALUATION_CRITERIA_MATERIAL_V1',contract_sha256:interfaceHash};
  const original = await read(exact,'PINNED');
  assert.equal(original.outcome,'COMPONENT_READBACK_READY');
  assert.equal(original.modular_context.discovery.state,'PRESENT');
  await assert.rejects(db.exec(needSql), /INTERFACE_NEED_TRAIN_AUTHORITY_REQUIRED/);
  await db.exec('ROLLBACK');
  await authorizeTrain(needName);
  await db.exec(needSql);


  const seed = await scalar("SELECT manifest AS value FROM public.lf_capability_version_registry WHERE capability_code='SANDBOX_CONSTRUCTION' AND version='2.2.0'");
  const seedRevision = await scalar("SELECT manifest_sha256 AS value FROM public.lf_capability_version_registry WHERE capability_code='SANDBOX_CONSTRUCTION' AND version='2.2.0'");
  const metadata = seed.compatibility.interface_discovery[0];
  const need = {need:{purpose_code:metadata.purpose_codes[0],material_type:metadata.material_type,compatibility:metadata.compatibility}};
  const before = await read(need);
  assert.equal(before.modular_context.discovery.state,'UNDETERMINED');
  const historical = await read(exact,'PINNED');
  assert.deepEqual(historical,original);
  assert.equal((await read({...exact,...need})).code,'READBACK_QUERY_INVALID');
  assert.equal((await read(need,'CURRENT','FIXTURE-CREATOR',{...caller, workflow_ref:'wrong'})).code,'READBACK_SCOPE_REQUIRED');

  await db.query("UPDATE public.lf_capability_current SET version='2.2.0',manifest_sha256=$1",[seedRevision]);
  assert.equal((await read(need)).modular_context.discovery.code,'DISCOVERY_READBACK_UNATTESTED');
  await db.query('INSERT INTO public.fixture_qualification VALUES ($1)',[seedRevision]);
  const canonical = (value) => Array.isArray(value) ? '['+value.map(canonical).join(',')+']'
    : value && typeof value==='object' ? '{'+Object.keys(value).sort().map(k => JSON.stringify(k)+':'+canonical(value[k])).join(',')+'}'
    : JSON.stringify(value);
  const digest = value => createHash('sha256').update(canonical(value)).digest('hex');
  const sqlDigest = value => scalar('SELECT private.lf_component_digest_v1($1::jsonb) AS value',[JSON.stringify(value)]);
  const seedMaterial = seed.contract.evaluation_material;
  async function register(metadata, code, payload) {
    const signature = {interface_code:metadata.interface_code,contract_sha256:metadata.contract_sha256};
    const manifest = {capability_code:code,version:'1.0.0',
      compatibility:{provided_interfaces:[{...signature,consumer_scopes:['OPERATION/CREACION_PERFIL_LF']}],interface_discovery:[metadata]},
      contract:{[metadata.material_key]:{...signature,schema_version:'LF_CAPABILITY_INTERFACE_MATERIAL_V1',
        payload,payload_member:metadata.compatibility.payload_member,material_sha256:digest(payload),
        material_jsonb_sha256:await sqlDigest(payload),material_digest_basis:'SORTED_COMPACT_UTF8_JSON_V1',source:seedMaterial.source}}};
    const hash = await sqlDigest(manifest);
    await db.query("INSERT INTO public.lf_capability_registry VALUES ($1,'ACTIVE')",[code]);
    await db.query(`INSERT INTO public.lf_capability_version_registry VALUES
      ($1,'1.0.0',1,0,0,'RELEASED',NULL,$2::jsonb,$3,'src','docs','test','fixture')`,[code,manifest,hash]);
    await db.query("INSERT INTO public.lf_capability_current VALUES ($1,'1.0.0',$2)",[code,hash]);
    await db.query('INSERT INTO public.fixture_qualification VALUES ($1)',[hash]);
    return hash;
  }
  const selectorClient = (requirement, receipt, mode='CURRENT') => JSON.parse(execFileSync(python, ['-B','-c',`
import json, os, runpy, sys
os.environ["LF_PROFILE_EDGE_URL"] = "https://fixture.invalid"
use = runpy.run_path("scripts/lf_profile_native_resume.py")["resolve_readback_interface"]
request, response = json.load(sys.stdin)
print(json.dumps(use(request, response)))
`],{cwd:repo,input:JSON.stringify([{authority_execution_id:'FIXTURE-CREATOR',query:{mode},
    modular_context:{interface:requirement}},receipt]),encoding:'utf8'}));
  const first = selectorClient(need,await read(need));
  assert.equal(first.state,'CLEAR');
  assert.deepEqual(first.material[0].criteria,seedMaterial.criteria);
  const secondMetadata = {...metadata,interface_code:'REQUIREMENTS_EVIDENCE_GUIDE_V1',contract_sha256:'6'.repeat(64),material_key:'guide'};
  await register(secondMetadata,'FIXTURE_REQUIREMENTS_GUIDE',seedMaterial.criteria);
  const both = selectorClient(need,await read(need));
  assert.equal(both.state,'CLEAR');
  assert.equal(both.requirements.length,2);
  assert.equal(both.candidates.length,2);
  assert.deepEqual(both.material.map(row=>row.criteria),[seedMaterial.criteria,seedMaterial.criteria]);
  assert.equal(both.effect_authority,false);

  const exportMetadata = {interface_code:'EXPORT_DOCUMENT_MAP_V1',contract_sha256:'7'.repeat(64),
    purpose_codes:['MAP_DOCUMENT_FIELDS'],material_type:'FIELD_MAP',
    compatibility:{schema_code:'LF_DOCUMENT_FIELD_MAP_V1',schema_sha256:'8'.repeat(64),payload_member:'payload'},material_key:'field_map'};
  const fieldMap = {required_fields:['document_id','summary']};
  const exportHash = await register(exportMetadata,'FIXTURE_DOCUMENT_MAP',fieldMap);
  const mapNeed = {need:{purpose_code:'MAP_DOCUMENT_FIELDS',material_type:'FIELD_MAP',compatibility:exportMetadata.compatibility}};
  const exported = selectorClient(mapNeed,await read(mapNeed));
  assert.equal(exported.state,'CLEAR');
  assert.deepEqual(exported.material[0].payload,fieldMap);
  assert.equal(exported.material[0].offer.capability_code,'FIXTURE_DOCUMENT_MAP');
  assert.equal((await read(mapNeed,'CURRENT','FIXTURE-OTHER')).modular_context.discovery.state,'UNDETERMINED');
  assert.equal((await read({need:{...mapNeed.need,compatibility:{...mapNeed.need.compatibility,schema_sha256:'9'.repeat(64)}}})).modular_context.discovery.state,'UNDETERMINED');
  assert.equal((await read(need,'PINNED')).modular_context.discovery.state,'UNDETERMINED');
  await db.query("INSERT INTO public.lf_capability_binding VALUES ('FIXTURE-CREATOR','FIXTURE_DOCUMENT_MAP','1.0.0',$1,'PINNED')",[exportHash]);
  assert.deepEqual(selectorClient(mapNeed,await read(mapNeed,'PINNED'),'PINNED').material[0].payload,fieldMap);

  // D04: exact deployed readback + canonical cursor, same registered
  // discovery and selector. Local authority/qualification fixtures remain
  // unchanged; this is a stage-scoping test, not a real authorization.
  if (process.env.LF_HARNESS_STAGE_NEED_PROOF === '1') {
    await db.exec("CREATE TABLE public.lf_operation_steps(operation_code text,step_id text,step_order int,execution_order int,active boolean,required boolean);\nCREATE TABLE public.lf_operation_execution_steps(execution_id text,step_id text,status text);\nCREATE TABLE public.lf_operation_step_judge_bindings(operation_code text,step_id text,clean_result_value text,status text);\nINSERT INTO public.lf_operation_steps VALUES ('CREACION_PERFIL_LF','design',1,1,true,true),('CREACION_PERFIL_LF','build',2,2,true,true);\nCREATE OR REPLACE FUNCTION private.lf_step_is_clean_v1(p_operation_code text, p_step_id text, p_status text)\n RETURNS boolean\n LANGUAGE sql\n STABLE\n SET search_path TO 'pg_catalog'\nAS $function$\n SELECT coalesce((SELECT bool_or(b.clean_result_value=p_status) FROM public.lf_operation_step_judge_bindings b\n  WHERE b.operation_code=p_operation_code AND b.step_id=p_step_id AND b.status='ACTIVE_ENFORCEMENT'),\n  p_status IN ('STEP_CLEAN_PASS','STEP_PASS_WITH_EVIDENCE')) $function$;\nCREATE OR REPLACE FUNCTION private.lf_execution_cursor_v1(p_execution_id text)\n RETURNS jsonb\n LANGUAGE sql\n STABLE\n SET search_path TO 'pg_catalog'\nAS $function$\n WITH e AS (SELECT * FROM public.lf_operation_execution WHERE execution_id=p_execution_id),\n req AS (SELECT s.step_id,s.step_order,s.execution_order FROM public.lf_operation_steps s,e\n   WHERE s.operation_code=e.operation_code AND s.active AND s.required),\n pend AS (SELECT r.* FROM req r,e WHERE NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps x\n   WHERE x.execution_id=e.execution_id AND x.step_id=r.step_id AND private.lf_step_is_clean_v1(e.operation_code,x.step_id,x.status)))\n SELECT jsonb_build_object('required',(SELECT count(*) FROM req),'pending',(SELECT count(*) FROM pend),\n  'next_step',(SELECT p.step_id FROM pend p ORDER BY p.execution_order,p.step_order LIMIT 1),\n  'pending_steps',(SELECT coalesce(jsonb_agg(p.step_id ORDER BY p.execution_order,p.step_order),'[]'::jsonb) FROM pend p)) $function$;\n-- This optional revision reader is not invoked by the test. Its signature is\n-- required to compile the exact deployed readback function.\nCREATE FUNCTION private.lf_operation_revision_material_ref_v1(text,text,text,text) RETURNS jsonb LANGUAGE sql AS $$ SELECT NULL::jsonb $$;\n");
    await db.exec("CREATE OR REPLACE FUNCTION public.lf_component_readback_v1(p_authority_execution_id text, p_caller jsonb, p_query jsonb)\n RETURNS jsonb\n LANGUAGE sql\n STABLE SECURITY DEFINER\n SET search_path TO 'pg_catalog', 'public', 'private'\nAS $function$\n  WITH valid_input AS MATERIALIZED (\n    SELECT CASE WHEN jsonb_typeof(p_query)='object' AND jsonb_typeof(p_caller)='object'\n      AND p_query->>'mode' IN ('CURRENT','PINNED')\n      AND jsonb_typeof(p_query->'keys')='array'\n      AND jsonb_typeof(p_query->'checks')='array'\n      AND jsonb_typeof(p_query->'comparisons')='array'\n      AND jsonb_typeof(p_query->'include')='array'\n      AND jsonb_typeof(p_query#>'{page,after}')='array'\n      AND p_query#>>'{page,size}' ~ '^([1-9]|1[0-9]|20)$'\n      THEN jsonb_array_length(p_query->'keys')<=48\n        AND jsonb_array_length(p_query->'checks')<=32\n        AND jsonb_array_length(p_query->'comparisons')<=8\n        AND jsonb_array_length(p_query->'include')<=5\n        AND jsonb_array_length(p_query#>'{page,after}')<=41\n        AND octet_length(p_query::text)<=131072\n        AND CASE\n          WHEN NOT (p_query ? 'modular_context') THEN true\n          WHEN jsonb_typeof(p_query->'modular_context')='object' THEN\n            ((p_query->'modular_context') - ARRAY['stage','interface'])='{}'::jsonb\n            AND ((p_query->'modular_context') ?| ARRAY['stage','interface'])\n            AND CASE\n              WHEN NOT (p_query->'modular_context' ? 'stage') THEN true\n              WHEN jsonb_typeof(p_query#>'{modular_context,stage}')='object' THEN\n                ((p_query#>'{modular_context,stage}') - ARRAY['step_id','operation_contract_code','event_code','include_revision_material','candidate_revision_sha256'])='{}'::jsonb\n                AND (NOT ((p_query#>'{modular_context,stage}') ? 'include_revision_material')\n                  OR jsonb_typeof(p_query#>'{modular_context,stage,include_revision_material}')='boolean')\n                AND (NOT ((p_query#>'{modular_context,stage}') ? 'candidate_revision_sha256')\n                  OR (p_query->>'mode'='CURRENT'\n                    AND jsonb_typeof(p_query#>'{modular_context,stage,candidate_revision_sha256}')='string'\n                    AND p_query#>>'{modular_context,stage,candidate_revision_sha256}' ~ '^[0-9a-f]{64}$') IS TRUE)\n                AND jsonb_typeof(p_query#>'{modular_context,stage,step_id}')='string'\n                AND p_query#>>'{modular_context,stage,step_id}' ~ '^[a-z][a-z0-9_]{0,95}$'\n                AND (\n                  NOT ((p_query#>'{modular_context,stage}') ?| ARRAY['operation_contract_code','event_code'])\n                  OR (\n                    jsonb_typeof(p_query#>'{modular_context,stage,operation_contract_code}')='string'\n                    AND length(btrim(p_query#>>'{modular_context,stage,operation_contract_code}')) BETWEEN 1 AND 256\n                    AND jsonb_typeof(p_query#>'{modular_context,stage,event_code}')='string'\n                    AND length(btrim(p_query#>>'{modular_context,stage,event_code}')) BETWEEN 1 AND 256\n                  ) IS TRUE\n                )\n              ELSE false END\n            AND CASE\n              WHEN NOT (p_query->'modular_context' ? 'interface') THEN true\n              WHEN jsonb_typeof(p_query#>'{modular_context,interface}')='object'\n                AND (p_query#>'{modular_context,interface}') ? 'need' THEN\n                ((p_query#>'{modular_context,interface}') - 'need')='{}'::jsonb\n                AND private.lf_capability_interface_need_valid_v1(p_query#>'{modular_context,interface,need}')\n              WHEN jsonb_typeof(p_query#>'{modular_context,interface}')='object' THEN\n                ((p_query#>'{modular_context,interface}') - ARRAY['interface_code','contract_sha256'])='{}'::jsonb\n                AND jsonb_typeof(p_query#>'{modular_context,interface,interface_code}')='string'\n                AND length(p_query#>>'{modular_context,interface,interface_code}') BETWEEN 1 AND 256\n                AND p_query#>>'{modular_context,interface,interface_code}'=btrim(p_query#>>'{modular_context,interface,interface_code}')\n                AND jsonb_typeof(p_query#>'{modular_context,interface,contract_sha256}')='string'\n                AND p_query#>>'{modular_context,interface,contract_sha256}' ~ '^[0-9a-f]{64}$'\n              ELSE false END\n          ELSE false END\n        AND (p_query->>'execution_id' IS NULL OR p_query->>'execution_id'=p_authority_execution_id)\n        AND (p_query->>'mode'<>'PINNED' AND NOT (p_query->'include' ? 'CHECKPOINT')\n          OR p_query->>'execution_id'=p_authority_execution_id)\n      ELSE false END IS TRUE AS valid\n  ), creator_keys AS MATERIALIZED (\n    SELECT key\n    FROM valid_input v\n    CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN v.valid THEN p_query->'keys' END) AS k(key)\n    UNION ALL\n    SELECT comparison->'component'\n    FROM valid_input v\n    CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN v.valid THEN p_query->'comparisons' END) AS c(comparison)\n  ), scoped AS MATERIALIZED (\n    SELECT e.execution_id, e.operation_code, e.target_repo, e.manifest->'creator_continuity_binding' AS binding, e.manifest\n    FROM valid_input v\n    JOIN public.lf_operation_execution e ON e.execution_id=p_authority_execution_id\n    WHERE v.valid\n      AND e.target_repo=p_caller->>'repository'\n      AND p_caller->>'run_id' ~ '^[1-9][0-9]{4,19}$'\n      AND p_caller->>'workflow_sha' ~ '^[0-9a-f]{40}$'\n      AND NOT EXISTS (\n        SELECT FROM creator_keys k WHERE (\n          (k.key->>'type'='OPERATION' AND k.key->>'code'='CREACION_PERFIL_LF')\n          OR (k.key->>'type'='EVALUATOR' AND k.key->>'code' ~ '^CREACION_PERFIL_LF/[^/]+$')\n        ) IS NOT TRUE\n      )\n      AND NOT EXISTS (\n        SELECT FROM jsonb_array_elements(CASE WHEN v.valid THEN p_query->'checks' END) c WHERE (\n          c#>>'{to,type}'='OPERATION_STEP' AND c#>>'{to,code}' ~ '^CREACION_PERFIL_LF/[^/]+$'\n        ) IS NOT TRUE\n      )\n  ), bound AS MATERIALIZED (\n    SELECT s.binding->>'operation_revision_sha256' AS revision, false AS generic, s.operation_code\n    FROM scoped s\n    WHERE s.binding->>'caller_method'=p_caller->>'method'\n      AND s.binding->>'workflow_ref'=p_caller->>'workflow_ref'\n      AND s.binding->>'scope'='PREWRITE_EVIDENCE_ONLY'\n      AND NOT (p_query ? 'modular_context')\n    UNION ALL\n    SELECT (private.lf_execution_pin_current_v1(s.execution_id,'OPERATION_REVISION')).pin_sha256, true, s.operation_code\n    FROM scoped s\n    WHERE s.binding IS NULL\n      AND s.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1'\n      AND s.manifest->>'caller_workflow_ref'=p_caller->>'workflow_ref'\n      AND p_caller->>'method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'\n  ), verified AS MATERIALIZED (\n    SELECT revision, operation_code, CASE WHEN generic\n      THEN private.lf_lifecycle_creator_generic_qualified_v1(p_authority_execution_id,revision,p_caller)\n      ELSE public.lf_profile_continuity_qualification_read_v1(p_authority_execution_id,revision) END IS TRUE AS qualified\n    FROM bound WHERE revision IS NOT NULL\n  )\n  SELECT CASE\n    WHEN NOT v.valid THEN jsonb_build_object('outcome','BLOCKED','code','READBACK_QUERY_INVALID')\n    WHEN q.revision IS NULL THEN jsonb_build_object('outcome','BLOCKED','code','READBACK_SCOPE_REQUIRED')\n    WHEN NOT q.qualified THEN jsonb_build_object('outcome','COMPONENT_READBACK_PROOF',\n      'revision_sha256',q.revision,'qualification_valid',false)\n    ELSE jsonb_build_object('outcome','COMPONENT_READBACK_READY',\n      'revision_sha256',q.revision,'qualification_valid',true,\n      'projection',private.lf_component_readback_projection_v1(p_query))\n      || CASE WHEN p_query ? 'modular_context' THEN jsonb_build_object(\n        'modular_context',jsonb_build_object(\n          'stage',CASE WHEN p_query->'modular_context' ? 'stage' THEN\n            private.lf_operation_stage_contract_readback_v1(\n              (p_query#>'{modular_context,stage}') || jsonb_build_object(\n                'schema_version','LF_OPERATION_STAGE_QUERY_V1','mode',p_query->>'mode',\n                'execution_id',p_authority_execution_id,'operation_code',q.operation_code))\n            || CASE WHEN (p_query#>'{modular_context,stage}') ? 'candidate_revision_sha256' THEN jsonb_build_object(\n              'candidate_revision_material',private.lf_operation_revision_material_ref_v1(q.operation_code,\n                 p_query#>>'{modular_context,stage,candidate_revision_sha256}','CANDIDATE',NULL)) ELSE '{}'::jsonb END\n          END,\n          'discovery',CASE WHEN p_query->'modular_context' ? 'interface' THEN\n            private.lf_capability_interface_discovery_v1(\n              (p_query#>'{modular_context,interface}') || jsonb_build_object(\n                'schema_version','LF_CAPABILITY_INTERFACE_QUERY_V1','mode',p_query->>'mode',\n                'execution_id',p_authority_execution_id))\n          END\n        )) ELSE '{}'::jsonb END\n  END\n  FROM valid_input v LEFT JOIN verified q ON true;\n$function$;\n");
    assert.equal(await scalar("SELECT md5(prosrc) AS value FROM pg_proc WHERE oid='public.lf_component_readback_v1(text,jsonb,jsonb)'::regprocedure"),'b163ee1c22456393ed3143552574aa52');
    assert.equal(await scalar("SELECT md5(prosrc) AS value FROM pg_proc WHERE oid='private.lf_execution_cursor_v1(text)'::regprocedure"),'345f56bbc4f766756975e93bea00925d');
    // Load exact live selector revision, not an older migration snapshot.
    await db.exec("CREATE OR REPLACE FUNCTION private.lf_capability_interface_discovery_v1(p_query jsonb)\n RETURNS jsonb\n LANGUAGE sql\n STABLE\n SET search_path TO 'pg_catalog', 'public', 'private'\nAS $function$\nWITH input AS MATERIALIZED (\n  SELECT p_query->>'mode' AS mode,p_query->>'execution_id' AS execution_id,\n    p_query->>'interface_code' AS interface_code,p_query->>'contract_sha256' AS contract_sha256,p_query->'need' AS need,\n    (jsonb_typeof(p_query)='object'\n      AND p_query->>'schema_version'='LF_CAPABILITY_INTERFACE_QUERY_V1'\n      AND p_query->>'mode' IN ('CURRENT','PINNED')\n      AND jsonb_typeof(p_query->'execution_id')='string'\n      AND nullif(btrim(p_query->>'execution_id'),'') IS NOT NULL\n      AND CASE WHEN p_query ? 'need' THEN NOT (p_query ?| ARRAY['interface_code','contract_sha256'])\n        AND private.lf_capability_interface_need_valid_v1(p_query->'need')\n        ELSE jsonb_typeof(p_query->'interface_code')='string'\n          AND length(p_query->>'interface_code') BETWEEN 1 AND 256\n          AND btrim(p_query->>'interface_code')=p_query->>'interface_code'\n          AND jsonb_typeof(p_query->'contract_sha256')='string'\n          AND p_query->>'contract_sha256' ~ '^[0-9a-f]{64}$'\n        END\n      AND octet_length(p_query::text)<=4096) IS TRUE AS valid\n), context AS MATERIALIZED (\n  SELECT i.mode,i.execution_id,i.interface_code,i.contract_sha256,i.need,'OPERATION/'||e.operation_code AS consumer_scope\n  FROM input i JOIN public.lf_operation_execution e USING (execution_id)\n  WHERE i.valid AND (i.mode='PINNED' OR e.status='IN_PROGRESS')\n), source_revisions AS (\n  SELECT c.capability_code,c.version,c.manifest_sha256\n  FROM context q JOIN public.lf_capability_current c ON q.mode='CURRENT'\n  JOIN public.lf_capability_registry r ON r.capability_code=c.capability_code AND r.status='ACTIVE'\n  UNION ALL\n  SELECT b.capability_code,b.bound_version,b.bound_manifest_sha256\n  FROM context q JOIN public.lf_capability_binding b ON q.mode='PINNED'\n    AND b.execution_id=q.execution_id AND b.binding_state IN ('BOUND','PINNED')\n), offers AS MATERIALIZED (\n  SELECT DISTINCT v.capability_code,v.version,v.manifest_sha256,v.release_state,\n    v.manifest#>'{compatibility,provided_interfaces}' AS interfaces,\n    jsonb_build_object('interface_code',offer.value->>'interface_code',\n      'contract_sha256',offer.value->>'contract_sha256') AS requirement,\n    d.metadata, d.metadata_count,v.manifest,\n    CASE WHEN d.metadata_count>0 THEN v.manifest->'contract'->(d.metadata->>'material_key')\n      WHEN offer.value->>'interface_code'='EVALUATION_CRITERIA_MATERIAL_V1'\n        THEN v.manifest#>'{contract,evaluation_material}' END AS raw_material,\n    (d.metadata_count>0 OR offer.value->>'interface_code'='EVALUATION_CRITERIA_MATERIAL_V1') AS requires_material\n  FROM source_revisions s JOIN public.lf_capability_version_registry v USING (capability_code,version,manifest_sha256)\n  CROSS JOIN context q\n  CROSS JOIN LATERAL jsonb_array_elements(\n    CASE WHEN jsonb_typeof(v.manifest#>'{compatibility,provided_interfaces}')='array'\n      THEN v.manifest#>'{compatibility,provided_interfaces}' ELSE '[]'::jsonb END\n  ) offer(value)\n  CROSS JOIN LATERAL (\n    SELECT count(*) AS metadata_count,(jsonb_agg(m.value)->0) AS metadata,\n      bool_or(m.value->'compatibility'=q.need->'compatibility' AND m.value->>'material_type'=q.need->>'material_type'\n        AND m.value->'purpose_codes' @> jsonb_build_array(q.need->>'purpose_code')) AS matches_need\n    FROM jsonb_array_elements(CASE WHEN jsonb_typeof(v.manifest#>'{compatibility,interface_discovery}')='array'\n      THEN v.manifest#>'{compatibility,interface_discovery}' ELSE '[]'::jsonb END) m(value)\n    WHERE m.value->>'interface_code'=offer.value->>'interface_code'\n      AND m.value->>'contract_sha256'=offer.value->>'contract_sha256'\n  ) d\n  WHERE (q.mode='PINNED' OR v.release_state='RELEASED')\n    AND offer.value->>'contract_sha256' ~ '^[a-f0-9]{64}$'\n    AND length(offer.value->>'interface_code') BETWEEN 1 AND 256\n    AND btrim(offer.value->>'interface_code')=offer.value->>'interface_code'\n    AND jsonb_typeof(offer.value->'consumer_scopes')='array'\n    AND offer.value->'consumer_scopes' @> jsonb_build_array(q.consumer_scope)\n    AND CASE WHEN q.need IS NULL THEN offer.value->>'interface_code'=q.interface_code\n      AND offer.value->>'contract_sha256'=q.contract_sha256 ELSE d.matches_need END\n  ORDER BY v.capability_code,requirement LIMIT 21\n), selectable AS MATERIALIZED (\n  SELECT o.*, CASE o.raw_material->>'schema_version'\n    WHEN 'LF_EVALUATION_CRITERIA_MATERIAL_V1' THEN o.raw_material->'criteria'\n    WHEN 'LF_CAPABILITY_INTERFACE_MATERIAL_V1' THEN o.raw_material->'payload'\n    END AS payload\n  FROM offers o WHERE o.release_state='RELEASED'\n), readback AS MATERIALIZED (\n  SELECT private.lf_component_readback_projection_v1(jsonb_build_object(\n    'mode',q.mode,'execution_id',q.execution_id,\n    'keys',(SELECT jsonb_agg(jsonb_build_object('type','CAPABILITY','code',o.capability_code,'detail',true))\n      FROM (SELECT DISTINCT capability_code FROM selectable) o),\n    'checks','[]'::jsonb,'comparisons','[]'::jsonb,'include','[]'::jsonb,\n    'page','{\"size\":20,\"after\":[]}'::jsonb\n  ))->'components' AS components\n  FROM context q WHERE (SELECT count(*) FROM offers) BETWEEN 1 AND 20\n    AND EXISTS (SELECT 1 FROM selectable)\n), records AS MATERIALIZED (\n  SELECT o.capability_code,o.requirement,jsonb_build_object(\n    'capability_code',o.capability_code,'version',o.version,'manifest_sha256',o.manifest_sha256,\n    'release_state',o.release_state,'mode',q.mode,'execution_id',q.execution_id,\n    'manifest',jsonb_build_object('capability_code',o.capability_code,'version',o.version,\n       'compatibility',jsonb_build_object('provided_interfaces',o.interfaces)),\n    'readback',c.value\n  ) || CASE WHEN q.need IS NOT NULL THEN jsonb_build_object('matched_requirement',o.requirement)\n      ELSE '{}'::jsonb END\n    || CASE WHEN o.metadata_count=1 THEN jsonb_build_object('material_projection',jsonb_build_object(\n      'payload',o.payload,'material_type',o.metadata->>'material_type','compatibility',o.metadata->'compatibility',\n      'payload_member',CASE o.raw_material->>'schema_version'\n        WHEN 'LF_EVALUATION_CRITERIA_MATERIAL_V1' THEN 'criteria'\n        ELSE coalesce(o.raw_material->>'payload_member','payload') END,\n      'material_sha256',o.raw_material->>'material_sha256',\n      'material_jsonb_sha256',o.raw_material->>'material_jsonb_sha256',\n      'material_digest_basis',o.raw_material->>'material_digest_basis','source',o.raw_material->'source'))\n      ELSE '{}'::jsonb END\n    || CASE WHEN q.need IS NULL AND o.raw_material->>'schema_version'='LF_EVALUATION_CRITERIA_MATERIAL_V1'\n      THEN jsonb_build_object('evaluation_material',o.raw_material) ELSE '{}'::jsonb END AS item\n  FROM selectable o CROSS JOIN context q CROSS JOIN readback r\n  JOIN LATERAL jsonb_array_elements(r.components) c(value)\n    ON c.value#>>'{key,type}'='CAPABILITY'\n    AND c.value#>>'{key,code}'=o.capability_code\n    AND c.value#>>'{revision,version}'=o.version\n    AND c.value#>>'{revision,manifest_sha256}'=o.manifest_sha256\n  WHERE NOT o.requires_material OR (\n    o.metadata_count<=1\n    AND (o.metadata_count=0 OR (\n      o.metadata->>'material_key' ~ '^[a-z][a-z0-9_]{0,63}$'\n      AND private.lf_component_digest_v1(o.manifest)=o.manifest_sha256\n      AND o.metadata#>>'{compatibility,payload_member}'=CASE o.raw_material->>'schema_version'\n        WHEN 'LF_EVALUATION_CRITERIA_MATERIAL_V1' THEN 'criteria'\n        ELSE coalesce(o.raw_material->>'payload_member','payload') END\n      AND private.lf_capability_interface_need_valid_v1(jsonb_build_object(\n        'purpose_code',o.metadata#>>'{purpose_codes,0}','material_type',o.metadata->'material_type',\n        'compatibility',o.metadata->'compatibility'))\n      AND CASE WHEN jsonb_typeof(o.metadata->'purpose_codes')='array'\n        THEN jsonb_array_length(o.metadata->'purpose_codes') BETWEEN 1 AND 16\n        ELSE false END\n    ))\n    AND CASE o.raw_material->>'schema_version'\n      WHEN 'LF_EVALUATION_CRITERIA_MATERIAL_V1' THEN CASE WHEN jsonb_typeof(o.payload)='array'\n        THEN jsonb_array_length(o.payload) BETWEEN 1 AND 64 ELSE false END\n      WHEN 'LF_CAPABILITY_INTERFACE_MATERIAL_V1' THEN CASE\n        WHEN o.raw_material->>'payload_member'='criteria' THEN CASE WHEN jsonb_typeof(o.payload)='array'\n          THEN jsonb_array_length(o.payload) BETWEEN 1 AND 64 ELSE false END\n        ELSE coalesce(o.raw_material->>'payload_member','payload')='payload'\n          AND jsonb_typeof(o.payload) IN ('array','object') END\n      ELSE false END\n    AND o.raw_material->>'interface_code'=o.requirement->>'interface_code'\n    AND o.raw_material->>'contract_sha256'=o.requirement->>'contract_sha256'\n    AND o.raw_material->>'material_digest_basis'='SORTED_COMPACT_UTF8_JSON_V1'\n    AND o.raw_material->>'material_sha256' ~ '^[0-9a-f]{64}$'\n    AND o.raw_material#>>'{source,git_blob_sha}' ~ '^[0-9a-f]{40}$'\n    AND o.raw_material#>>'{source,source_sha256}' ~ '^[0-9a-f]{64}$'\n    AND nullif(btrim(o.raw_material#>>'{source,ref}'),'') IS NOT NULL\n    AND o.raw_material->>'material_jsonb_sha256'=private.lf_component_digest_v1(o.payload)\n    AND octet_length(o.raw_material::text)<=49152\n    AND public.lf_qualification_current_v1('CAPABILITY',o.capability_code,o.manifest_sha256)\n  ) IS TRUE\n)\nSELECT jsonb_build_object(\n  'schema_version','LF_CAPABILITY_INTERFACE_SOURCE_V1',\n  'state',CASE WHEN NOT i.valid THEN 'BLOCKED'\n               WHEN (SELECT count(*) FROM offers) BETWEEN 1 AND 20\n                 AND (SELECT count(*) FROM records)=(SELECT count(*) FROM selectable)\n               THEN CASE WHEN EXISTS (SELECT 1 FROM records) THEN 'PRESENT' ELSE 'HISTORICAL_ONLY' END\n               ELSE 'UNDETERMINED' END,\n  'code',CASE WHEN NOT i.valid THEN 'DISCOVERY_QUERY_INVALID'\n              WHEN q.execution_id IS NULL THEN 'DISCOVERY_CONTEXT_UNATTESTED'\n              WHEN (SELECT count(*) FROM offers)>20 THEN 'DISCOVERY_CANDIDATE_LIMIT'\n              WHEN NOT EXISTS (SELECT 1 FROM offers) THEN 'INTERFACE_EVIDENCE_MISSING'\n              WHEN (SELECT count(*) FROM records)<>(SELECT count(*) FROM selectable) THEN 'DISCOVERY_READBACK_UNATTESTED'\n              WHEN NOT EXISTS (SELECT 1 FROM records) THEN 'DISCOVERY_HISTORY_ONLY'\n              ELSE 'DISCOVERY_READBACK_READY' END,\n  'context',CASE WHEN q.execution_id IS NOT NULL THEN jsonb_build_object(\n    'mode',q.mode,'execution_id',q.execution_id,'consumer_scope',q.consumer_scope)\n    || CASE WHEN q.need IS NOT NULL THEN jsonb_build_object('need',q.need) ELSE '{}'::jsonb END END,\n  'records',COALESCE((SELECT jsonb_agg(item ORDER BY capability_code,requirement) FROM records),'[]'::jsonb),\n  'historical_references',COALESCE((\n    SELECT jsonb_agg(jsonb_build_object('capability_code',o.capability_code,'version',o.version,\n      'manifest_sha256',o.manifest_sha256,'release_state',o.release_state)\n      || CASE WHEN q.need IS NOT NULL THEN jsonb_build_object('matched_requirement',o.requirement) ELSE '{}'::jsonb END\n      ORDER BY o.capability_code,o.requirement)\n    FROM offers o WHERE o.release_state<>'RELEASED' AND (SELECT count(*) FROM offers)<=20\n  ),'[]'::jsonb)\n) || CASE WHEN q.need IS NOT NULL THEN jsonb_build_object('requirements',COALESCE((\n  SELECT jsonb_agg(o.requirement ORDER BY o.requirement) FROM (SELECT DISTINCT requirement FROM offers) o\n  WHERE (SELECT count(*) FROM offers)<=20\n),'[]'::jsonb)) ELSE '{}'::jsonb END\nFROM input i LEFT JOIN context q ON true;\n$function$;\n");
    assert.equal(await scalar("SELECT md5(prosrc) AS value FROM pg_proc WHERE oid='private.lf_capability_interface_discovery_v1(jsonb)'::regprocedure"),'ff79c67d1c992d8ac4cd3eb66c2693a9');
    const scoped = (step, requirement) => {
      const q=request(requirement,'CURRENT');
      q.modular_context.stage={step_id:step};
      return scalar('SELECT public.lf_component_readback_v1($1,$2::jsonb,$3::jsonb) AS value',['FIXTURE-CREATOR',caller,q]);
    };
    const futureBefore=await scoped('build',mapNeed);
    assert.equal(futureBefore.modular_context.discovery.state,'PRESENT');
    assert.equal(futureBefore.modular_context.stage_need_guidance,undefined);
    // Exercise the exact release body in this isolated material fixture.
    // The complete Train-guarded migration is applied in the PG17 transition fixture.
    const [,releaseSql]=migration('lf_harness_progressive_guidance_v1');
    const exactReadback=releaseSql.match(/CREATE OR REPLACE FUNCTION public\.lf_component_readback_v1[\s\S]*?\$function\$;/)?.[0];
    assert.ok(exactReadback);
    assert.equal(exactReadback,git('sandbox/lf_contract_gate_test/adaptive_harness/stage_need_readback_candidate.sql').toString().match(/CREATE OR REPLACE FUNCTION public\.lf_component_readback_v1[\s\S]*?\$function\$;/)[0]);
    await db.exec(exactReadback);
    const selectAt=(step, requirement, receipt)=>JSON.parse(execFileSync(python,['-B','-c',`
import json, os, runpy, sys
os.environ["LF_PROFILE_EDGE_URL"]="https://fixture.invalid"
use=runpy.run_path("scripts/lf_profile_native_resume.py")["resolve_readback_interface"]
request,response=json.load(sys.stdin)
print(json.dumps(use(request,response)))
`],{cwd:repo,input:JSON.stringify([{authority_execution_id:'FIXTURE-CREATOR',query:{mode:'CURRENT'},modular_context:{stage:{step_id:step},interface:requirement}},receipt]),encoding:'utf8'}));
    let passed=0;
    const due=await scoped('design',mapNeed);
    assert.equal(due.modular_context.discovery.state,'PRESENT');
    assert.equal(selectAt('design',mapNeed,due).stage_guidance.next_action,'CONSUME_COMPATIBLE_MATERIAL');passed++;
    const future=await scoped('build',mapNeed);
    assert.deepEqual(future.modular_context.discovery,futureBefore.modular_context.discovery);
    const futureGuide=selectAt('build',mapNeed,future).stage_guidance;
    assert.equal(futureGuide.next_action,'CONTINUE_REQUIRED_STEP_DEFER_DEPENDENCY_ACTION');
    assert.equal(futureGuide.required_next_step,'design');assert.equal(futureGuide.mandatory_block,false);passed++;
    const unknown=await scoped('unknown_step',mapNeed);
    assert.equal(selectAt('unknown_step',mapNeed,unknown).stage_guidance.next_action,'CORRECT_STEP_REFERENCE');passed++;
    const missing={need:{...mapNeed.need,compatibility:{...mapNeed.need.compatibility,schema_sha256:'9'.repeat(64)}}};
    assert.equal(selectAt('build',missing,await scoped('build',missing)).stage_guidance.next_action,'CONTINUE_REQUIRED_STEP_DEFER_DEPENDENCY_ACTION');
    assert.equal(selectAt('design',mapNeed,due).stage_guidance.next_action,'CONSUME_COMPATIBLE_MATERIAL');passed++;
    assert.deepEqual((await read(mapNeed)).modular_context.discovery,due.modular_context.discovery);
    assert.equal((await read(mapNeed)).modular_context.stage_need_guidance,undefined);passed++;
    assert.equal((await read(mapNeed,'PINNED')).modular_context.discovery.state,'PRESENT');passed++;
    await db.exec("INSERT INTO public.lf_operation_execution_steps VALUES('FIXTURE-CREATOR','design','STEP_CLEAN_PASS')");
    assert.equal(selectAt('build',missing,await scoped('build',missing)).stage_guidance.next_action,'ANALYZE_MISSING_OR_UNRESOLVED_NEED');
    assert.equal(selectAt('build',mapNeed,await scoped('build',mapNeed)).stage_guidance.next_action,'CONSUME_COMPATIBLE_MATERIAL');passed++;
    assert.equal(selectAt('design',mapNeed,await scoped('design',mapNeed)).stage_guidance.required_next_step,'build');passed++;
    assert.equal(await scalar("SELECT count(*)::int AS value FROM public.lf_operation_execution_steps"),1);
    assert.equal(await scalar("SELECT NOT has_function_privilege('anon','public.lf_component_readback_v1(text,jsonb,jsonb)','EXECUTE') AS value"),true);passed++;
    console.log(JSON.stringify({suite:'LF_HARNESS_D04_STAGE_NEED_PG17',passed,fixture_only:true,effect_authority:false,live_writes:0}));
  }

  const corruptEnvelope = await read(mapNeed);
  corruptEnvelope.modular_context.discovery.records[0].material_projection.material_sha256='f'.repeat(64);
  assert.equal(selectorClient(mapNeed,corruptEnvelope).state,'UNDETERMINED');
  await db.exec("UPDATE public.lf_capability_version_registry SET manifest=jsonb_set(manifest,'{contract,field_map,payload}','{\"changed\":true}') WHERE capability_code='FIXTURE_DOCUMENT_MAP'");
  assert.equal((await read(mapNeed)).modular_context.discovery.code,'DISCOVERY_READBACK_UNATTESTED');
  assert.deepEqual(await read(exact,'PINNED'),original);
  const acl = await scalar("SELECT has_function_privilege('service_role','public.lf_component_readback_v1(text,jsonb,jsonb)','EXECUTE') AND NOT has_function_privilege('anon','public.lf_component_readback_v1(text,jsonb,jsonb)','EXECUTE') AND NOT has_function_privilege('service_role','private.lf_capability_interface_discovery_v1(jsonb)','EXECUTE') AS value");
  assert.equal(acl,true);
  console.log(JSON.stringify({scope:'PG17_ISOLATED_INTERFACE_NEED_ONLY',
    source_sha:execFileSync('git',['-C',repo,'rev-parse','HEAD'],{encoding:'utf8'}).trim(),
    subject_code:'SANDBOX_CONSTRUCTION',revision_sha256:seedRevision,contract_sha256:contractHash,server_version:server,
    cases:[{test_code:'qualified-need-material',status:'PASS',observed:{criteria:seedMaterial.criteria.length,current:'CLEAR',historical_pin:'UNCHANGED'}},
      {test_code:'data-only-provider-and-isolation',status:'PASS',observed:{compatible_signatures:2,non_evaluation:'CLEAR',cross_scope:'UNDETERMINED',tampering:'UNDETERMINED',private_acl:acl}}],
    effect_authority:false,live_writes:0}));
} catch (error) {
  console.error(error.message, error.detail ?? '');
  process.exitCode = 1;
} finally {
  await db.close();
}
