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
