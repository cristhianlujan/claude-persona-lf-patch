import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { readFile, readdir } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [repoPath, distribution] = process.argv.slice(2);
const repo = resolve(repoPath);
const { PGlite } = await import(pathToFileURL(join(distribution, 'index.js')));
const git = (path) => execFileSync('git', ['-C', repo, 'show', 'HEAD:' + path]);
const previous = git('supabase/migrations/20261210174000_lf_sandbox_construction_register_safe_v2.sql').toString();
const base = JSON.parse(previous.match(/\$manifest\$([\s\S]*?)\$manifest\$/)[1]);
const sourcePath = 'sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json';
const source = git(sourcePath);
const sourceBytes = createHash('sha256').update(source).digest('hex');
const sourceBlob = createHash('sha1').update('blob ' + source.length + '\0').update(source).digest('hex');
const bySource = JSON.parse(source).procedure.quality_standard.criterion_specs;
const dir = join(repo, 'supabase/migrations');
const [migration] = (await readdir(dir)).filter((n) => /^\d{14}_lf_evaluation_material_readback_v1\.sql$/.test(n));
assert.ok(migration);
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
      WHERE (q->>'mode'='CURRENT' AND EXISTS (SELECT FROM public.lf_capability_current c
        WHERE c.capability_code=v.capability_code AND c.manifest_sha256=v.manifest_sha256))
      OR (q->>'mode'='PINNED' AND EXISTS (SELECT FROM public.lf_capability_binding b
        WHERE b.execution_id=q->>'execution_id' AND b.capability_code=v.capability_code AND b.bound_manifest_sha256=v.manifest_sha256))
    $$;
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
  const migrationText = await readFile(join(dir,migration),'utf8');
  await assert.rejects(db.exec(migrationText), /EVALUATION_MATERIAL_TRAIN_AUTHORITY_REQUIRED/);
  await db.exec('ROLLBACK');
  const migrationCode = migration.replace(/\.sql$/,'');
  await db.query(`INSERT INTO public.lf_operation_execution VALUES
    ('EXEC-DB-TRAIN-PR1-'||left($1,14)||'-R1','ACTUALIZACION_DB_LF','MIGRATION','IN_PROGRESS',
      'cristhianlujan/claude-persona-lf-patch',$1,'supabase/migrations/'||$1||'.sql',
      '{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1"}')`,[migrationCode]);
  await db.exec(migrationText);

  const query = {schema_version:'LF_CAPABILITY_INTERFACE_QUERY_V1',mode:'CURRENT',
    execution_id:'FIXTURE-CREATOR',interface_code:'EVALUATION_CRITERIA_MATERIAL_V1',contract_sha256:interfaceHash};
  const discover = (payload) => scalar('SELECT private.lf_capability_interface_discovery_v1($1::jsonb) AS value',[payload]);
  const old = await discover({...query,...base.compatibility.provided_interfaces[0]});
  assert.equal(old.state,'PRESENT');
  assert.equal('evaluation_material' in old.records[0],false);
  assert.equal((await discover(query)).code,'INTERFACE_EVIDENCE_MISSING');
  await db.query("UPDATE public.lf_capability_current SET version='2.1.0',manifest_sha256=$1",[revision]);
  assert.equal((await discover(query)).state,'UNDETERMINED');
  await db.query('INSERT INTO public.fixture_qualification VALUES ($1)',[revision]);
  const current = await discover(query);
  assert.equal(current.state,'PRESENT');
  const { evaluation_material: material } = current.records[0];
  assert.equal(material.source.git_blob_sha,sourceBlob);
  assert.equal(material.source.source_sha256,sourceBytes);
  assert.equal(material.criteria.length,bySource.length);
  assert.deepEqual(material.criteria.map((c) => c.criterion_ref),bySource.map((c) => c.id));
  const contract = JSON.parse(await readFile(join(repo,'sandbox/lf_contract_gate_test/transversal_assets/capability_selector/lf_evaluation_criteria_material_v1.schema.json'),'utf8'));
  assert.equal(await scalar('SELECT private.lf_component_digest_v1($1::jsonb) AS value',[contract]),interfaceHash);
  const canonical = (v) => Array.isArray(v) ? '['+v.map(canonical).join(',')+']' : v && typeof v==='object'
    ? '{'+Object.keys(v).sort().map((k) => JSON.stringify(k)+':'+canonical(v[k])).join(',')+'}' : JSON.stringify(v);
  assert.equal(createHash('sha256').update(canonical(material.criteria)).digest('hex'),material.material_sha256);
  assert.equal((await discover({...query,execution_id:'FIXTURE-OTHER'})).state,'UNDETERMINED');
  assert.equal((await discover({...query,contract_sha256:'a'.repeat(64)})).state,'UNDETERMINED');
  await db.query("INSERT INTO public.lf_capability_binding VALUES ('FIXTURE-CREATOR','SANDBOX_CONSTRUCTION','2.1.0',$1,'PINNED')",[revision]);
  await db.query("UPDATE public.lf_capability_current SET version='2.0.0',manifest_sha256=$1",[prior]);
  const pinned = await discover({...query,mode:'PINNED'});
  assert.deepEqual(pinned.records[0].evaluation_material,material);
  await db.exec("UPDATE public.lf_capability_version_registry SET manifest=jsonb_set(manifest,'{contract,evaluation_material,criteria,0,criterion_ref}','\"ALTERED\"') WHERE version='2.1.0'");
  assert.equal((await discover({...query,mode:'PINNED'})).state,'UNDETERMINED');
  assert.equal(await scalar("SELECT has_function_privilege('service_role','private.lf_capability_interface_discovery_v1(jsonb)','EXECUTE') AS value"),false);
  console.log(JSON.stringify({scope:'PG17_ISOLATED_EVALUATION_MATERIAL_ONLY',source_sha:execFileSync('git',['-C',repo,'rev-parse','HEAD'],{encoding:'utf8'}).trim(),
    subject_code:'SANDBOX_CONSTRUCTION',revision_sha256:revision,contract_sha256:contractHash,server_version:server,
    cases:[{test_code:'exact-criteria-material',status:'PASS',observed:{current:'PRESENT',pinned:'PRESENT',criteria:material.criteria.length,source_sha256:sourceBytes}},
      {test_code:'crossed-criteria-material',status:'PASS',observed:{crossed_scope:'UNDETERMINED',tampered_material:'UNDETERMINED',private_acl:true}}],
    effect_authority:false,live_writes:0}));
} catch (error) {
  console.error(error.message,error.detail ?? '');
  process.exitCode = 1;
} finally {
  await db.close();
}
