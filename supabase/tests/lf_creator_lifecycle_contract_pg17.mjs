import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFile, readdir } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [repoDirectory, pgliteDirectory] = process.argv.slice(2);
const repo = resolve(repoDirectory);
const { PGlite } = await import(pathToFileURL(join(pgliteDirectory, 'index.js')));
const { pgcrypto } = await import(pathToFileURL(join(pgliteDirectory, 'contrib', 'pgcrypto.js')));
const source = (file) => execFileSync('git', ['-C', repo, 'show', 'HEAD:supabase/migrations/' + file], { encoding: 'utf8' });
const definitions = source('20261208175200_lf_profile_creator_execution_revision_pin_v1.sql');
const actual = (name) => {
  const start = definitions.indexOf('CREATE FUNCTION public.' + name + '(');
  const end = definitions.indexOf('\nREVOKE ALL ON FUNCTION', start);
  assert.ok(start >= 0 && end > start, name);
  return definitions.slice(start, end);
};
const migrations = join(repo, 'supabase/migrations');
const names = (await readdir(migrations)).filter((name) => /^\d{14}_lf_creator_lifecycle_contract_v1\.sql$/.test(name));
assert.equal(names.length, 1);
const [file] = names;
const migration = await readFile(join(migrations, file), 'utf8');
const operation = 'CREACION_PERFIL_LF';
const execution = 'EXEC-FIXTURE-CREATOR-E1';
const legacyContractCode = 'CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.1';
const oldContractSha = 'supabase-contract-readback-20260601-profile-general-depth-v01';
const eventSha = '9b7d7e8799a0975ee90a04ccf0de27da92a12c18de551c71992cd519cdbcb0c9';
const stepSha = '35e9be0940a422dfad9a44913e6c5ecdcea551142eb128531f67ca13fffd5187';
const sandboxSha = 'debba5974dc88097ea31a73c6dbbb6873c358e8337ae76aadf482177dc22f355';
const stepEventSha = '8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde';
const contractFields = ['contract_sha','created_at','updated_at','created_by_execution_id','updated_by_execution_id'];

const db = new PGlite({ extensions: { pgcrypto } });
const rows = (sql, args = []) => db.query(sql, args).then((data) => data.rows);
const scalar = async (sql, args) => (await rows(sql, args))[0].value;
try {
  assert.match(await scalar("SELECT current_setting('server_version') AS value"), /^17\./);
  // Install the real pin reader, revision material and stage projection. The
  // authority and qualification writer use isolated fixture receipts.
  await db.exec(`
    CREATE SCHEMA private; CREATE SCHEMA extensions;
    CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role; CREATE ROLE supabase_read_only_user;
    CREATE TABLE public.lf_operation_registry(operation_code text,version text,status text);
    CREATE TABLE public.lf_operation_contracts (operation_code text,contract_code text,contract_sha text,
      allowed jsonb,blocked jsonb,status text,updated_by_execution_id text,updated_at timestamptz);
    CREATE TABLE public.lf_operation_steps (operation_code text,step_id text,step_order int,active boolean);
    CREATE TABLE public.lf_operation_step_contracts (operation_code text,step_id text,step_order int,
      execution_order int,status text,contract_code text);
    CREATE TABLE public.lf_operation_judges(operation_code text,judge_code text,status text);
    CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text,step_order int,step_id text,judge_code text,status text);
    CREATE TABLE public.lf_router_action_registry(operation_code text,asset_type text,action_code text,status text);
    CREATE TABLE public.lf_operation_execution(execution_id text,operation_code text,target_type text,target_code text,
      target_repo text,target_path text,status text,manifest jsonb,request_sha256 text,created_by_execution_id text);
    CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_id text,status text,evidence_payload jsonb,evidence_ref text);
    CREATE TABLE public.lf_creator_execution_revision_pin_v1(execution_id text,revision_sha256 text,identity_sha256 text);
    CREATE TABLE public.lf_creator_revision_history_v1(revision_sha256 text,revision_payload jsonb,structure_sha256 text);
    CREATE TABLE public.v_lf_operation_policy_snapshot(operation_code text,required boolean,policy_payload jsonb,policy_code text,policy_sha text);
    CREATE TABLE private.lf_event_type_contracts_v2(event_type text,active boolean,contract_version int,contract_sha256 text);
    CREATE TABLE private.lf_harness_event_map_v1(harness_event text,event_code text);
    CREATE TABLE private.lf_lifecycle_stages_v1(stage text,effect_stage boolean);
    CREATE TABLE public.lf_qualification_receipts(qualification_id uuid,suite_run_ids uuid[],subject_type text,
      subject_code text,revision_sha256 text,suite_set_fingerprint text,lifecycle_state_code text,created_by_execution_id text,invalidated_at timestamptz);
    CREATE TABLE public.lf_test_suite_runs(suite_run_id uuid,execution_id text,suite_code text,status text,tests_total int,
      tests_passed int,tests_failed int,tests_blocked int,tests_review_required int,metadata jsonb);
    CREATE TABLE public.lf_test_runs(suite_run_id uuid,status text);
    CREATE TYPE private.fixture_pin AS (pin_sha256 text,pin_payload jsonb);
    CREATE FUNCTION private.lf_step_contract_set_v1(text) RETURNS jsonb LANGUAGE sql STABLE AS
      $$ SELECT jsonb_build_object('init_execution','${stepSha}','sandbox','${sandboxSha}') $$;
    CREATE FUNCTION private.lf_step_stage_v1(text,text) RETURNS text LANGUAGE sql IMMUTABLE AS
      $$ SELECT CASE $2 WHEN 'init_execution' THEN 'E1' WHEN 'sandbox' THEN 'E4' END $$;
    CREATE FUNCTION private.lf_execution_pin_current_v1(text,text) RETURNS private.fixture_pin LANGUAGE sql STABLE AS
      $$ SELECT CASE WHEN $2='STEP_CONTRACT_SET' THEN ROW(NULL::text,jsonb_build_object('steps',private.lf_step_contract_set_v1('${operation}')))::private.fixture_pin
        ELSE ROW(p.revision_sha256,NULL::jsonb)::private.fixture_pin END FROM public.lf_creator_execution_revision_pin_v1 p WHERE p.execution_id=$1 $$;
    CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(text) RETURNS jsonb LANGUAGE sql STABLE AS
      $$ SELECT '{"code":"ROUTER_DOWNSTREAM_AUTHORITY_VALID"}'::jsonb $$;
    CREATE FUNCTION public.lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb) RETURNS jsonb
      LANGUAGE sql AS $$ SELECT NULL::jsonb $$;
    CREATE FUNCTION public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text) RETURNS jsonb
      LANGUAGE sql AS $$ SELECT NULL::jsonb $$;
    CREATE FUNCTION public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text) RETURNS jsonb
      LANGUAGE sql AS $$ SELECT NULL::jsonb $$;
    CREATE FUNCTION public.lf_qualification_current_v1(text,text,text) RETURNS boolean LANGUAGE sql STABLE AS
      $$ SELECT EXISTS(SELECT FROM public.lf_qualification_receipts q WHERE q.subject_type=$1 AND q.subject_code=$2
          AND q.revision_sha256=$3 AND q.invalidated_at IS NULL) $$;
    CREATE FUNCTION public.lf_required_test_suite_fingerprint_v1(text,text) RETURNS text LANGUAGE sql STABLE AS
      $$ SELECT 'ea6de23129000bcb2df9172dffb6cac51f1c6fd2c7d06326edabf0392a3008e9' $$;
    CREATE FUNCTION public.lf_test_suite_revision_sha256_v1(text) RETURNS text LANGUAGE sql STABLE AS
      $$ SELECT '6afe78d11d4467917f463076620adf96ebefbb7e9d42ba8953de4203d82881cc' $$;
  `);
  for (const name of ['lf_creator_current_revision_material_v1','lf_creator_execution_identity_v1','lf_creator_pinned_context_v1']) {
    await db.exec(actual(name));
  }
  await db.exec(`
    CREATE FUNCTION public.lf_operation_revision_sha256_v1(text) RETURNS text LANGUAGE sql STABLE AS
      $$ SELECT lf_creator_current_revision_material_v1()->>'revision_sha256' $$;
    CREATE FUNCTION public.lf_operation_requalification_bootstrap_v1(text,text,text,text,text,text,text)
    RETURNS jsonb LANGUAGE plpgsql AS $fixture$
    DECLARE revision text := public.lf_operation_revision_sha256_v1($2);
      fp text := public.lf_required_test_suite_fingerprint_v1('OPERATION',$2);
      sid uuid := gen_random_uuid(); qid uuid := gen_random_uuid();
    BEGIN
      IF $2<>'${operation}' OR $3<>'PROFILE_CREATE' OR $4 !~ '^[a-f0-9]{64}$' OR $1<>$5 OR $1<>$6 OR $7 !~ '^[a-f0-9]{40}$'
         OR public.lf_qualification_current_v1('OPERATION',$2,revision)
         OR current_setting('lf_test.fail_qualification',true)='yes' THEN
        RAISE EXCEPTION 'FIXTURE_BOOTSTRAP_REJECTED';
      END IF;
      INSERT INTO public.lf_qualification_receipts VALUES(qid,ARRAY[sid],'OPERATION',$2,revision,fp,'QUAL_QUALIFIED',$1,NULL);
      INSERT INTO public.lf_test_suite_runs VALUES(sid,$1,'TS-PROFILE-OP-CREATE-V1','PASSED',13,13,0,0,0,
        jsonb_build_object('suite_revision_sha256',public.lf_test_suite_revision_sha256_v1('TS-PROFILE-OP-CREATE-V1')));
      INSERT INTO public.lf_test_runs SELECT sid,'PASS' FROM generate_series(1,13);
      RETURN jsonb_build_object('execution_id',$1,'revision_sha256',revision,'suite_set_fingerprint',fp,
        'bootstrap_execution_status','COMPLETED','qualification_current',true,'qualification',jsonb_build_object('qualification_id',qid),
        'runtime_activation',false,'production_activation',false,'promotion_authorized',false,'router_activation_authorized',false);
    END $fixture$;
    INSERT INTO public.lf_operation_registry VALUES ('${operation}','v0.2','ACTIVE');
    INSERT INTO public.lf_operation_contracts VALUES('${operation}','${legacyContractCode}','${oldContractSha}',
      '{"keep_allowed":true}','{"keep_blocked":true}','ACTIVE_ENFORCEMENT',NULL,NULL);
    INSERT INTO public.lf_operation_step_contracts VALUES
      ('${operation}','init_execution',0,0,'ACTIVE','CONTRACT_CREACION_PERFIL_S0A_INIT_EXECUTION_V1'),
      ('${operation}','sandbox',10,280,'ACTIVE','CONTRACT_CREACION_PERFIL_LF_SANDBOX_V1');
    INSERT INTO public.lf_operation_steps VALUES ('${operation}','init_execution',0,true),('${operation}','sandbox',10,true);
    INSERT INTO private.lf_event_type_contracts_v2 VALUES('EXECUTION_REGISTERED',true,1,'${eventSha}'),
      ('STEP_EVIDENCE',true,1,'${stepEventSha}');
    INSERT INTO private.lf_harness_event_map_v1 VALUES('ADMIT','EXECUTION_REGISTERED'),('PRODUCE','STEP_EVIDENCE');
    INSERT INTO private.lf_lifecycle_stages_v1 VALUES ('E4',false);
    INSERT INTO public.v_lf_operation_policy_snapshot VALUES
      ('${operation}',true,'{"scope":"TRANSVERSAL_LF_GOVERNANCE"}','POL-LF-OPERATION-LIFECYCLE','2adb62f8b47a599fd6a6ce2ed1f7b545678b15b0283a07dccdc235bea37e3c00'),
      ('${operation}',true,'{"scope":"TRANSVERSAL_LF_GOVERNANCE"}','POL-LF-POLICY-CONSUMPTION','a6bd42d3f6d94c4ae9c16bf1792d26fe85300d038382906f81cca079e77aa22f');
    INSERT INTO public.lf_operation_execution VALUES ('${execution}','${operation}','PERFIL','PERFIL-FIXTURE-LF',
      'cristhianlujan/claude-persona-lf-patch','profiles/fixture_lf','IN_PROGRESS','{}',NULL,NULL);
    INSERT INTO public.lf_operation_execution_steps VALUES ('${execution}','init_execution','STEP_CLEAN_PASS',
      '{"recorded_by_rpc":"lf_profile_creation_begin_v1","execution_row_created":true}',
      'supabase://public/lf_operation_execution/${execution}');
    INSERT INTO public.lf_operation_execution_steps
      SELECT '${execution}','evals_depth_validation','STEP_CLEAN_PASS',jsonb_build_object(
        'recorded_by_rpc','lf_record_creacion_perfil_step_v1',
        'snapshot_source',jsonb_build_object('schema_version','LF_CREATOR_STEP_SOURCE_V1','execution_id','${execution}',
          'candidate_tree',repeat('b',40)),
        'evals_are_executable_with_expected_result',jsonb_build_object('candidate_revision',repeat('b',40),
          'case_results',jsonb_build_array(jsonb_build_object('id','CASE-001','run_ref','fixture://case/1','expected_status','PASS',
            'observed_status','PASS','raw_output',raw,'raw_sha256',encode(extensions.digest(convert_to(raw::text,'UTF8'),'sha256'),'hex'))))),
        'fixture://step200'
      FROM (VALUES ('{"observed":true}'::jsonb)) output(raw);
    INSERT INTO public.lf_creator_revision_history_v1
      SELECT m->>'revision_sha256',m->'revision_payload',m->>'structure_sha256' FROM public.lf_creator_current_revision_material_v1() m;
    INSERT INTO public.lf_creator_execution_revision_pin_v1 SELECT e.execution_id,h.revision_sha256,
      public.lf_creator_execution_identity_v1(e) FROM public.lf_operation_execution e CROSS JOIN public.lf_creator_revision_history_v1 h;
    INSERT INTO public.lf_qualification_receipts SELECT gen_random_uuid(),ARRAY[gen_random_uuid()],'OPERATION','${operation}',revision_sha256,
      public.lf_required_test_suite_fingerprint_v1('OPERATION','${operation}'),'QUAL_QUALIFIED','FIXTURE-OLD',NULL
      FROM public.lf_creator_revision_history_v1;
  `);
  await db.exec(source('20261210041348_lf_operation_stage_contract_readback_v1.sql'));
  const before = await scalar('SELECT public.lf_creator_pinned_context_v1($1) AS value',[execution]);
  assert.ok(before?.revision_sha256);
  const producerSha = await scalar(`SELECT encode(extensions.digest(convert_to(pg_get_functiondef(
    'public.lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)'::regprocedure),'UTF8'),'sha256'),'hex') AS value`);
  const fixtureDigest = (signature) => scalar(`SELECT encode(extensions.digest(convert_to(pg_get_functiondef(
    to_regprocedure($1)),'UTF8'),'sha256'),'hex') AS value`, [signature]);
  const pinBodyDigest = await scalar("SELECT md5(prosrc) AS value FROM pg_proc WHERE oid='public.lf_creator_pinned_context_v1(text)'::regprocedure");
  const isolatedMigration = migration.replace('b94a8999ae1dd14bfc5016eadd60eccb6987ca6003c0569510d47466a278e3db',before.revision_sha256)
    .replace('ea7d4b4d43759519b9f18b8a9c0904ad158983b2d6e960f918d7c70f8490eb98',producerSha)
    .replace('8ebc78da7ab17860333df56ac1754d9e89ef1defb6d95aac68fbb33e8e3719df',
      await fixtureDigest('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'))
    .replace('bf3b991dcf0eede3a38d9edf2d0a9820bb51c33cd727bd28ce5f81e93fd10d6a',
      await fixtureDigest('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'))
    .replace('e4dc63daee60399a7b1f23aec7b14b6c',pinBodyDigest);

  await assert.rejects(db.exec(isolatedMigration), /query returned no rows/);
  await db.exec('ROLLBACK');
  const mig = file.replace(/\.sql$/,'');
  await rows(`INSERT INTO public.lf_operation_execution VALUES (
    'EXEC-DB-TRAIN-PR1-'||left($1,14)||'-R9','ACTUALIZACION_DB_LF','MIGRATION',$1,'cristhianlujan/claude-persona-lf-patch',
    'supabase/migrations/'||$1||'.sql','IN_PROGRESS',jsonb_build_object('producer','lf-migration-merge-train',
      'pr','1','train_run_id','9','head_sha',repeat('a',40)),NULL,NULL)`,[mig]);

  const observed = await scalar("SELECT evidence_payload AS value FROM public.lf_operation_execution_steps WHERE step_id='evals_depth_validation'");
  await db.exec(`UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_set(evidence_payload,
    '{evals_are_executable_with_expected_result,case_results,0,raw_output}','{"observed":false}'::jsonb)
    WHERE step_id='evals_depth_validation'`);
  await assert.rejects(db.exec(isolatedMigration), /CREATOR_E4_OBSERVED_CASE_EVIDENCE_REQUIRED/);
  await db.exec('ROLLBACK');
  await rows("UPDATE public.lf_operation_execution_steps SET evidence_payload=$1::jsonb WHERE step_id='evals_depth_validation'",[observed]);

  await db.exec("SET lf_test.fail_qualification='yes'");
  await assert.rejects(db.exec(isolatedMigration), /FIXTURE_BOOTSTRAP_REJECTED/);
  await db.exec('ROLLBACK');
  assert.equal(await scalar('SELECT contract_sha AS value FROM public.lf_operation_contracts'),oldContractSha);
  assert.deepEqual(await scalar('SELECT public.lf_creator_pinned_context_v1($1) AS value',[execution]),before);
  await db.exec("SET lf_test.fail_qualification='no'");
  await db.exec(isolatedMigration);
  assert.deepEqual(await scalar('SELECT public.lf_creator_pinned_context_v1($1) AS value',[execution]),before);
  const next = await scalar("SELECT public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') AS value");
  assert.notEqual(next,before.revision_sha256);
  const declared = await scalar('SELECT to_jsonb(c) AS value FROM public.lf_operation_contracts c');
  const rehashed = await scalar("SELECT encode(extensions.digest(convert_to((to_jsonb(c)-$1::text[])::text,'UTF8'),'sha256'),'hex') AS value FROM public.lf_operation_contracts c",[contractFields]);
  assert.equal(declared.contract_sha,rehashed);
  assert.equal(declared.allowed.keep_allowed,true);
  assert.deepEqual(declared.blocked,{keep_blocked:true});

  const request = {schema_version:'LF_OPERATION_STAGE_QUERY_V1',mode:'CURRENT',operation_code:operation,
    execution_id:execution,step_id:'init_execution',operation_contract_code:legacyContractCode,event_code:'EXECUTION_REGISTERED'};
  const read = (query) => scalar('SELECT private.lf_operation_stage_contract_readback_v1($1::jsonb) AS value',[query]);
  const current = await read(request);
  assert.equal(current.domain,'plataforma');
  assert.equal(current.event.contract_sha256,eventSha);
  assert.equal(current.operation_revision_sha256,next);
  const pinned = await read({...request,mode:'PINNED'});
  assert.equal(pinned.operation_revision_sha256,before.revision_sha256);
  assert.equal(pinned.event.state,'UNDETERMINED');
  assert.equal((await read({...request,step_id:'sandbox'})).event.state,'UNDETERMINED');
  const sandbox = await read({...request,step_id:'sandbox',event_code:'STEP_EVIDENCE'});
  assert.equal(sandbox.stage.lifecycle_stage,'E4');
  assert.equal(sandbox.event.contract_sha256,stepEventSha);
  assert.deepEqual(declared.allowed.lifecycle.events.map((item) => item.harness_action),['ADMIT','PRODUCE']);
  assert.equal(await scalar("SELECT count(*)::int AS value FROM public.lf_test_runs WHERE status='PASS'"),13);
  await db.exec("UPDATE public.lf_operation_contracts SET blocked='{\"policy_drift\":true}'");
  assert.equal(await scalar('SELECT public.lf_creator_pinned_context_v1($1) AS value',[execution]),null);
  console.log('LF_CREATOR_LIFECYCLE_PG17_PASS');
} catch (error) {
  console.error(error.message,error.detail ?? '',error.position ?? '');
  process.exitCode=1;
} finally {
  await db.close();
}
