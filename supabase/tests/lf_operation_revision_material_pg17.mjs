import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [repoPath, distribution] = process.argv.slice(2);
const repo = resolve(repoPath);
const { PGlite } = await import(pathToFileURL(join(distribution, 'index.js')));
const git = (args) => execFileSync('git', ['-C', repo, ...args], { encoding: 'utf8' });
const files = git(['ls-tree','--name-only','HEAD:supabase/migrations']).split(/\r?\n/);
function migration(suffix) {
  const matches = files.filter(name => name.endsWith('_'+suffix+'.sql'));
  assert.equal(matches.length,1,suffix);
  return {name:matches[0].replace(/\.sql$/,''),sql:git(['show','HEAD:supabase/migrations/'+matches[0]])};
}
function definition(sql, name) {
  const start = sql.search(new RegExp('CREATE (?:OR REPLACE )?FUNCTION '+name.replaceAll('.','\\.')+'\\s*\\(','i'));
  assert.notEqual(start,-1,name);
  const tail = sql.slice(start);
  const tag = tail.match(/\bAS\s+(\$[a-zA-Z_]*\$)/i);
  assert.ok(tag,name);
  const end = tail.indexOf(tag[1],tag.index+tag[0].length);
  assert.notEqual(end,-1,name);
  return tail.slice(0,end+tag[1].length)+';';
}
const db = new PGlite();
const scalar = async (sql, params = []) => (await db.query(sql, params)).rows[0].result;
const evaluator = migration('lf_evaluator_independent_revision_v1').sql;
const operation = migration('s30_table_driven_lifecycle_qualification_schema_v1').sql;
const stage = migration('lf_operation_stage_contract_readback_v1').sql;
const need = migration('lf_capability_interface_need_v1').sql;
const candidate = migration('lf_operation_revision_material_v1');
const code = 'CREACION_PERFIL_LF';
const caller = {repository:'example/repo',run_id:'100000',workflow_sha:'a'.repeat(40),
  workflow_ref:'refs/heads/main',method:'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'};
const train = 'EXEC-DB-TRAIN-PR1-'+candidate.name.slice(0,14)+'-R123';
try {
  assert.match(await scalar("SELECT current_setting('server_version') AS result"),/^17\./);
  await db.exec(`
    CREATE SCHEMA private; CREATE SCHEMA extensions;
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role; CREATE ROLE supabase_read_only_user;
    CREATE FUNCTION extensions.digest(data bytea, text) RETURNS bytea LANGUAGE sql IMMUTABLE STRICT AS $$SELECT sha256(data)$$;
    CREATE TABLE public.lf_operation_registry(operation_code text PRIMARY KEY, version text, status text, notes text, purpose text);
    CREATE TABLE public.lf_operation_contracts(operation_code text, contract_code text, contract_sha text, status text, allowed jsonb);
    CREATE TABLE public.lf_operation_step_contracts(operation_code text, step_id text, step_order int, execution_order int,
      contract_code text, status text);
    CREATE TABLE public.lf_operation_judges(operation_code text, judge_code text, status text, pass_if jsonb);
    CREATE TABLE public.lf_router_action_registry(operation_code text, asset_type text, action_code text, status text);
    CREATE TABLE public.lf_operation_execution(execution_id text PRIMARY KEY,operation_code text,
      target_type text,status text,target_repo text,target_code text,target_path text,manifest jsonb);
    CREATE TABLE private.lf_event_type_contracts_v2(event_type text, contract_version text, contract_sha256 text, active boolean);
    CREATE TYPE private.fixture_pin AS (pin_sha256 text, pin_payload jsonb);
    CREATE TABLE private.fixture_pins(execution_id text, pin_kind text, pin_sha256 text, pin_payload jsonb);
    CREATE FUNCTION private.lf_execution_pin_current_v1(text,text) RETURNS private.fixture_pin LANGUAGE sql STABLE
      AS $$ SELECT ROW(pin_sha256,pin_payload)::private.fixture_pin FROM private.fixture_pins WHERE execution_id=$1 AND pin_kind=$2 $$;
    CREATE FUNCTION private.lf_step_contract_set_v1(text) RETURNS jsonb LANGUAGE sql AS $$SELECT jsonb_build_object('init_execution',repeat('b',64))$$;
    CREATE FUNCTION private.lf_step_stage_v1(text,text) RETURNS text LANGUAGE sql AS $$SELECT 'ETAPA.ADMISION'$$;
    CREATE FUNCTION private.lf_capability_interface_discovery_v1(jsonb) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
    CREATE FUNCTION private.lf_capability_interface_need_valid_v1(jsonb) RETURNS boolean LANGUAGE sql AS $$SELECT false$$;
    CREATE FUNCTION private.lf_component_readback_projection_v1(jsonb) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
    CREATE FUNCTION private.lf_lifecycle_creator_generic_qualified_v1(text,text,jsonb) RETURNS boolean LANGUAGE sql AS $$SELECT true$$;
    CREATE FUNCTION public.lf_profile_continuity_qualification_read_v1(text,text) RETURNS boolean LANGUAGE sql AS $$SELECT true$$;
    CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(text) RETURNS jsonb LANGUAGE sql AS
      $$SELECT '{"code":"ROUTER_DOWNSTREAM_AUTHORITY_VALID"}'::jsonb$$;
    CREATE FUNCTION private.lf_evaluator_contract_v1(text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"scope":"fixture"}'::jsonb$$;
    CREATE FUNCTION private.lf_evaluator_implementation_valid_v1(jsonb) RETURNS boolean LANGUAGE sql AS $$SELECT $1 ? 'name'$$;
    CREATE FUNCTION private.lf_evaluator_scope_v1(text) RETURNS text LANGUAGE sql AS $$SELECT 'fixture'$$;
    CREATE FUNCTION private.lf_evaluator_apply_v1(jsonb,text,jsonb) RETURNS jsonb LANGUAGE sql AS $$SELECT $1$$;
    INSERT INTO public.lf_operation_registry VALUES('${code}','1.0','ACTIVE','metadata','original'),
      ('OTHER_OPERATION','1.0','ACTIVE','','other');
    INSERT INTO public.lf_operation_contracts VALUES('${code}','contract',repeat('c',64),'ACTIVE_ENFORCEMENT','{}');
    INSERT INTO public.lf_operation_step_contracts VALUES('${code}','init_execution',0,0,'step-contract','ACTIVE_ENFORCEMENT');
    INSERT INTO public.lf_operation_judges VALUES('${code}','judge','ACTIVE_ENFORCEMENT','["verified"]');
    INSERT INTO public.lf_router_action_registry VALUES('${code}','PERFIL','CREATE','ACTIVE');
    INSERT INTO public.lf_operation_execution VALUES('EXEC-ORIGINAL','${code}','PERFIL','IN_PROGRESS','example/repo',NULL,NULL,
      '{"governed_caller_method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1","caller_workflow_ref":"refs/heads/main"}');
  `);
  for (const name of ['lf_component_digest_v1','lf_component_revision_digest_v1']) {
    await db.exec(definition(evaluator,'private.'+name));
  }
  const start = evaluator.indexOf('CREATE TABLE private.lf_component_types_v1');
  const end = evaluator.indexOf('-- A qualification can exist',start);
  assert.ok(start>=0 && end>start);
  await db.exec(evaluator.slice(start,end));
  const immutable = evaluator.indexOf('CREATE TRIGGER lf_component_revision_immutable_v1');
  await db.exec(definition(evaluator,'private.lf_component_immutable_v1')+
    evaluator.slice(immutable,evaluator.indexOf(';',immutable)+1));
  for (const name of ['lf_component_type_bound_v1','lf_component_contract_v1','lf_component_revision_admit_v1']) {
    await db.exec(definition(evaluator,'private.'+name));
  }
  await db.exec(`
    CREATE TRIGGER lf_component_revision_admit_v1 BEFORE INSERT ON private.lf_component_revisions_v1
      FOR EACH ROW EXECUTE FUNCTION private.lf_component_revision_admit_v1();
    INSERT INTO private.lf_component_types_v1 VALUES('EVALUATOR','EVALUATOR','private.lf_evaluator_contract_v1(text)',
      'private.lf_evaluator_implementation_valid_v1(jsonb)','private.lf_evaluator_scope_v1(text)',
      'private.lf_evaluator_apply_v1(jsonb,text,jsonb)');
    INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
      VALUES('EVALUATOR','FIXTURE-EVALUATOR','{"scope":"fixture"}','{"name":"prior"}');
  `);
  await db.exec(definition(operation,'public.lf_operation_revision_sha256_v1'));
  await db.exec(definition(stage,'private.lf_operation_stage_contract_readback_v1'));
  await db.exec(definition(need,'public.lf_component_readback_v1'));
  await db.exec(`
    GRANT USAGE ON SCHEMA private,extensions TO service_role,supabase_read_only_user;
    GRANT SELECT ON public.lf_operation_registry,public.lf_operation_contracts,public.lf_operation_step_contracts,
      public.lf_operation_judges,public.lf_router_action_registry TO service_role,supabase_read_only_user;
  `);
  const unprivilegedDigests = async () => {
    const results = [];
    for (const role of ['service_role','supabase_read_only_user']) {
      await db.exec('SET ROLE '+role);
      try {
        results.push(await scalar('SELECT public.lf_operation_revision_sha256_v1($1) AS result',[code]));
      } finally {
        await db.exec('RESET ROLE');
      }
    }
    return results;
  };
  const earlierByRole = await unprivilegedDigests();
  const digest = () => scalar('SELECT public.lf_operation_revision_sha256_v1($1) AS result',[code]);
  const earlier = await digest();
  const previousEvaluator = await scalar("SELECT revision_sha256 AS result FROM private.lf_component_revisions_v1 WHERE component_type='EVALUATOR'");
  await db.query("INSERT INTO private.fixture_pins VALUES('EXEC-ORIGINAL','OPERATION_REVISION',$1,'{\"source\":\"OPERATION_REVISION_AT_ADMISSION\"}'),('EXEC-ORIGINAL','STEP_CONTRACT_SET',repeat('c',64),jsonb_build_object('steps',private.lf_step_contract_set_v1($2)))",[earlier,code]);
  await assert.rejects(db.exec(candidate.sql),/OPERATION_REVISION_MATERIAL_TRAIN_REQUIRED/);
  await db.exec('ROLLBACK');
  await db.query(`INSERT INTO public.lf_operation_execution VALUES($1,'ACTUALIZACION_DB_LF','MIGRATION','IN_PROGRESS',
    'cristhianlujan/claude-persona-lf-patch',$2,'supabase/migrations/'||$2||'.sql',
    '{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"123"}')`,[train,candidate.name]);
  await db.exec(candidate.sql);
  assert.equal(await digest(),earlier);
  assert.deepEqual(await unprivilegedDigests(),earlierByRole);
  const rpc = async (mode, enrichment) => scalar('SELECT public.lf_component_readback_v1($1,$2::jsonb,$3::jsonb) AS result',[
    'EXEC-ORIGINAL',caller,{mode,execution_id:'EXEC-ORIGINAL',keys:[],checks:[],comparisons:[],include:[],
      page:{size:20,after:[]},modular_context:{stage:{step_id:'init_execution',...enrichment}}}
  ]);
  const receipt = async (mode, enrichment={include_revision_material:true}) => (await rpc(mode,enrichment)).modular_context.stage;
  assert.equal((await receipt('PINNED',{})).operation_revision_material,undefined);
  assert.equal((await receipt('PINNED')).operation_revision_material.source_kind,'LIVE_EXACT');
  assert.equal((await rpc('PINNED',{include_revision_material:'yes'})).code,'READBACK_QUERY_INVALID');
  const archive = (expected, actor=train) => scalar('SELECT private.lf_operation_revision_archive_v1($1,$2,$3) AS result',[code,expected,actor]);
  await assert.rejects(archive(earlier,'MISSING'),/OPERATION_REVISION_ARCHIVE_TRAIN_REQUIRED/);
  await assert.rejects(archive('0'.repeat(64)),/OPERATION_REVISION_ARCHIVE_EXPECTED_DIGEST_MISMATCH/);
  assert.equal(await archive(earlier),earlier);
  assert.equal(await archive(earlier),earlier);
  assert.equal(await scalar("SELECT count(*)::int AS result FROM private.lf_component_revisions_v1 WHERE component_type='OPERATION'"),1);
  assert.equal(await scalar("SELECT private.lf_component_type_bound_v1('OPERATION') AS result"),null);
  assert.equal(await scalar("SELECT private.lf_component_type_bound_v1('EVALUATOR') AS result"),true);
  assert.equal(await scalar("SELECT revision_sha256 AS result FROM private.lf_component_revisions_v1 WHERE component_type='EVALUATOR'"),previousEvaluator);
  await assert.rejects(db.exec("UPDATE private.lf_component_revisions_v1 SET implementation='{}' WHERE component_type='OPERATION'"),/LF_COMPONENT_HISTORY_IMMUTABLE/);
  await db.exec(`UPDATE public.lf_operation_registry SET purpose='revised' WHERE operation_code='${code}'`);
  const current = await digest();
  assert.notEqual(current,earlier);
  await assert.rejects(archive(earlier),/OPERATION_REVISION_ARCHIVE_EXPECTED_DIGEST_MISMATCH/);
  const pinned = await receipt('PINNED');
  const live = await receipt('CURRENT');
  assert.equal(pinned.operation_revision_sha256,earlier);
  assert.equal(pinned.operation_revision_material.source_kind,'ARCHIVED_EXACT');
  assert.equal(live.operation_revision_sha256,current);
  assert.equal(live.operation_revision_material.source_kind,'LIVE_EXACT');
  assert.equal((await scalar("SELECT private.lf_operation_revision_material_ref_v1($1,$2,'PINNED','EXISTING_EXECUTION_REVISION_PIN') AS result",[code,earlier])).code,
    'OPERATION_REVISION_MATERIAL_SOURCE_UNATTESTED');
  assert.equal((await scalar("SELECT private.lf_operation_revision_material_ref_v1('OTHER_OPERATION',$1,'PINNED','OPERATION_REVISION_AT_ADMISSION') AS result",[earlier])).state,'UNDETERMINED');
  assert.equal((await scalar("SELECT private.lf_operation_revision_material_ref_v1($1,$2,'PINNED','OPERATION_REVISION_AT_ADMISSION') AS result",[code,'f'.repeat(64)])).state,'UNDETERMINED');
  assert.equal(await scalar("SELECT has_function_privilege('service_role','private.lf_operation_revision_archive_v1(text,text,text)','EXECUTE') AS result"),false);
  assert.equal(await scalar("SELECT has_function_privilege('anon','private.lf_operation_revision_material_v1(text)','EXECUTE') AS result"),false);
  if (files.some(name=>name.endsWith('_lf_operation_candidate_revision_material_v1.sql'))) {
  const next=migration('lf_operation_candidate_revision_material_v1');
  await db.exec(definition(next.sql,'private.lf_operation_candidate_revision_material_v1'));
  await db.exec(definition(next.sql,'private.lf_component_revision_admit_v1'));
  await db.exec("REVOKE ALL ON FUNCTION private.lf_operation_candidate_revision_material_v1(text,text,text,text,text) FROM PUBLIC,anon,authenticated,service_role,supabase_read_only_user");
  await db.exec("ALTER TABLE public.lf_operation_contracts ADD COLUMN created_by_execution_id text");
  assert.equal(await digest(),current);
  assert.equal(await archive(current),current);
  await db.exec("UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE execution_id='"+train+"'");
  const candidateRow={operation_code:code,contract_code:'candidate-contract',status:'CANDIDATO_READ_ONLY',allowed:{new_obligation:'fixture'}};
  const candidateSha=await scalar("SELECT private.lf_component_digest_v1($1::jsonb) AS result",[JSON.stringify(candidateRow)]);
  await db.query("INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_sha,status,allowed,created_by_execution_id) VALUES($1,'candidate-contract',$2,'CANDIDATO_READ_ONLY',$3::jsonb,$4)",[code,candidateSha,JSON.stringify(candidateRow.allowed),train]);
  const project=(op=code,base=current,sha=candidateSha)=>scalar('SELECT private.lf_operation_candidate_revision_material_v1($1,$2,$3,$4,$5) AS result',[op,base,'contract','candidate-contract',sha]);
  const material=await project();
  const projectedSha=await scalar("SELECT private.lf_component_digest_v1($1::jsonb) AS result",[JSON.stringify(material)]);
  assert.notEqual(projectedSha,current);
  const descriptor={schema_version:'LF_OPERATION_CANDIDATE_REVISION_MATERIAL_V1',base_revision:current,prior_contract:'contract',candidate_contract:'candidate-contract',candidate_sha:candidateSha};
  const insert=(m,d)=>db.query("INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation) VALUES('OPERATION',$1,$2::jsonb,$3::jsonb) ON CONFLICT DO NOTHING",[code,JSON.stringify(m),JSON.stringify(d)]);
  await assert.rejects(project(code,earlier),/OPERATION_CANDIDATE_BASE_DRIFT/);
  await assert.rejects(project('OTHER_OPERATION'),/query returned no rows/);
  await assert.rejects(project(code,current,'0'.repeat(64)),/query returned no rows/);
  await assert.rejects(insert({...material,steps:[]},descriptor),/OPERATION_CANDIDATE_MATERIAL_MISMATCH/);
  await db.exec("UPDATE public.lf_operation_execution SET status='IN_PROGRESS' WHERE execution_id='"+train+"'");
  await assert.rejects(project(),/OPERATION_CANDIDATE_SOURCE_UNATTESTED/);
  await db.exec("UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE execution_id='"+train+"'");
  await insert(material,descriptor);await insert(material,descriptor);
  assert.equal(await scalar("SELECT count(*)::int AS result FROM private.lf_component_revisions_v1 WHERE component_type='OPERATION' AND contract_sha256=$1 AND implementation->>'schema_version'='LF_OPERATION_CANDIDATE_REVISION_MATERIAL_V1'",[projectedSha]),1);
  assert.equal(await digest(),current);
  assert.equal((await receipt('PINNED')).operation_revision_sha256,earlier);
  assert.equal(await scalar("SELECT private.lf_component_type_bound_v1('OPERATION') AS result"),null);
  assert.equal(await scalar("SELECT has_function_privilege('service_role','private.lf_operation_candidate_revision_material_v1(text,text,text,text,text)','EXECUTE') AS result"),false);
  await db.exec('BEGIN');
  await db.query("UPDATE public.lf_operation_contracts SET status='CANDIDATO_READ_ONLY' WHERE operation_code=$1 AND contract_code='contract'",[code]);
  await db.query("UPDATE public.lf_operation_contracts SET status='ACTIVE_ENFORCEMENT',contract_sha=$2 WHERE operation_code=$1 AND contract_code='candidate-contract'",[code,material.contracts[0].contract_sha]);
  assert.equal(await digest(),projectedSha);
  await db.exec('ROLLBACK');
  assert.equal(await digest(),current);
  if (files.some(name=>name.endsWith('_lf_operation_candidate_readback_v1.sql'))) {
    const delta=migration('lf_operation_candidate_readback_v1').sql;
    await db.exec(definition(delta,'private.lf_operation_revision_material_ref_v1'));
    await db.exec(definition(delta,'public.lf_component_readback_v1'));
    const read=await rpc('CURRENT',{include_revision_material:true,candidate_revision_sha256:projectedSha});
    assert.equal(read.outcome,'COMPONENT_READBACK_READY');
    assert.equal(read.modular_context.stage.operation_revision_sha256,current);
    const candidateRef=read.modular_context.stage.candidate_revision_material;
    assert.equal(candidateRef.source_kind,'CANDIDATE_EXACT');
    assert.equal(candidateRef.revision_sha256,projectedSha);
    assert.equal(candidateRef.candidate_descriptor.base_revision,current);
    assert.equal(candidateRef.execution_authority,false);
    assert.equal(candidateRef.qualification_authority,false);
    assert.equal(candidateRef.effect_authority,false);
    assert.equal((await rpc('PINNED',{candidate_revision_sha256:projectedSha})).code,'READBACK_QUERY_INVALID');
    assert.equal((await rpc('CURRENT',{candidate_revision_sha256:'invalid'})).code,'READBACK_QUERY_INVALID');
    assert.equal((await rpc('CURRENT',{candidate_revision_sha256:'0'.repeat(64)})).modular_context.stage.candidate_revision_material.state,'UNDETERMINED');
    const ref=(op,rev,mode,source=null)=>scalar('SELECT private.lf_operation_revision_material_ref_v1($1,$2,$3,$4) AS result',[op,rev,mode,source]);
    assert.equal((await ref(code,projectedSha,'CURRENT')).state,'UNDETERMINED');
    assert.equal((await ref(code,projectedSha,'PINNED','OPERATION_REVISION_AT_ADMISSION')).state,'UNDETERMINED');
    assert.equal((await ref('OTHER_OPERATION',projectedSha,'CANDIDATE')).state,'UNDETERMINED');
    assert.equal((await ref(code,earlier,'CANDIDATE')).state,'UNDETERMINED');
    assert.equal((await ref(code,projectedSha,'CANDIDATE','OPERATION_REVISION_AT_ADMISSION')).state,'UNDETERMINED');
    assert.equal((await receipt('PINNED')).operation_revision_material.source_kind,'ARCHIVED_EXACT');
    assert.equal(await digest(),current);
    console.log(JSON.stringify({test:'OPERATION_CANDIDATE_READBACK_PG17',candidate:projectedSha,current_preserved:true,historical_preserved:true,effect_authority:false}));
  }
  console.log(JSON.stringify({test:'OPERATION_CANDIDATE_REVISION_MATERIAL_PG17',candidate:projectedSha,current_unchanged:true,history_unchanged:true,execution_authority:false,qualification_authority:false}));
  }
  console.log(JSON.stringify({test:'OPERATION_REVISION_MATERIAL_PG17',before:earlier,after:current,
    current:live.operation_revision_material.source_kind,pinned:pinned.operation_revision_material.source_kind,
    candidate_write:'ISOLATED_ONLY',pins_written_by_migration:0,evaluator_revision_preserved:true}));
} catch (error) {
  console.error(error.message,error.detail??'');
  process.exitCode=1;
} finally {
  await db.close();
}
