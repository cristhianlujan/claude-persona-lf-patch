// Isolated PG17 fixture for exact candidate migration; NOT a native continuity or qualification receipt.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
const [repoPath, distribution] = process.argv.slice(2);
const repo=resolve(repoPath);
const {PGlite}=await import(pathToFileURL(join(distribution,'index.js')));
const git=(args)=>execFileSync('git',['-C',repo,...args],{encoding:'utf8'});
const raw=git(['show','HEAD:supabase/migrations/20261211185000_lf_skill_update_lifecycle_candidate_v1.sql']);
const db=new PGlite();
const scalar=async(q,p=[]) => (await db.query(q,p)).rows[0].result;
const op='ACTUALIZACION_SKILL_LF',prior='CONTRACT-ACTUALIZACION-SKILL-LF-v0.1',candidate='CONTRACT-ACTUALIZACION-SKILL-LF-v0.2', baseline='6ae9455021c8d35351788e0077de5265e9ed343950af14ef3e16a4f6f9676476';
const train='EXEC-DB-TRAIN-PR1-20261211185000-R42';
const fixtureEvents=[{"step_id":"init_execution","step_contract_sha256":"449befe682533f42ec846148558cf8a010f795c74f2cbc1ce5af4a913924854c","event_code":"EXECUTION_REGISTERED","event_contract_sha256":"9b7d7e8799a0975ee90a04ccf0de27da92a12c18de551c71992cd519cdbcb0c9","harness_action":"ADMIT","producer_ref":"lf_skill_o_skill_update_v1(text,jsonb,text,text,text)","producer_definition_sha256":"84911253a1cc44f68b738658e63603455c45cbbd7b132be52675faff935efa6e"},{"step_id":"router","step_contract_sha256":"ea40844d7e8cff83accd5d710c86e5e0934b64c35e5667d7a32a6571d8f7cd79","event_code":"STEP_EVIDENCE","event_contract_sha256":"8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde","harness_action":"PRODUCE","producer_ref":"lf_skill_update_child_step_v1(text,text,text,text,jsonb,jsonb)","producer_definition_sha256":"d5fe5049bb0fb1b93297bffdcf8c9b6bb5256be855d02de7094f3fb6e8082500"},{"step_id":"skill_resolve","step_contract_sha256":"ebe153159891a6831ecc6c310d1a473cd4f0856610442ec50aa28e53c0cc8ea9","event_code":"STEP_EVIDENCE","event_contract_sha256":"8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde","harness_action":"PRODUCE","producer_ref":"lf_skill_update_child_step_v1(text,text,text,text,jsonb,jsonb)","producer_definition_sha256":"d5fe5049bb0fb1b93297bffdcf8c9b6bb5256be855d02de7094f3fb6e8082500"},{"step_id":"baseline_read","step_contract_sha256":"4afbb42f28bc2e34da04c6cfebe3747691e7ad4d6ee25a50b77ac1d1bcd87228","event_code":"STEP_EVIDENCE","event_contract_sha256":"8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde","harness_action":"PRODUCE","producer_ref":"lf_skill_update_child_step_v1(text,text,text,text,jsonb,jsonb)","producer_definition_sha256":"d5fe5049bb0fb1b93297bffdcf8c9b6bb5256be855d02de7094f3fb6e8082500"},{"step_id":"change_scope","step_contract_sha256":"28f5c60f6d071c65fb3561d8f2a68e585e066b9ed9b34c0cb8ae0f3f11cc84fc","event_code":"STEP_EVIDENCE","event_contract_sha256":"8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde","harness_action":"PRODUCE","producer_ref":"lf_skill_update_child_step_v1(text,text,text,text,jsonb,jsonb)","producer_definition_sha256":"d5fe5049bb0fb1b93297bffdcf8c9b6bb5256be855d02de7094f3fb6e8082500"}];
const fixturePolicies=[{"code":"POL-LF-OPERATION-LIFECYCLE","sha256":"2adb62f8b47a599fd6a6ce2ed1f7b545678b15b0283a07dccdc235bea37e3c00"},{"code":"POL-LF-POLICY-CONSUMPTION","sha256":"a6bd42d3f6d94c4ae9c16bf1792d26fe85300d038382906f81cca079e77aa22f"}];
try {
  assert.match(await scalar("SELECT current_setting('server_version') AS result"),/^17\./);
  await db.exec(`
    CREATE SCHEMA private; CREATE SCHEMA extensions;
    CREATE FUNCTION extensions.digest(data bytea,text) RETURNS bytea LANGUAGE sql IMMUTABLE STRICT AS $$SELECT sha256(data)$$;
    CREATE FUNCTION private.lf_component_digest_v1(jsonb) RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT encode(sha256(convert_to($1::text,'UTF8')),'hex')$$;
    CREATE TABLE public.lf_operation_contracts(operation_code text,contract_code text,contract_path text,contract_sha text,
      required_before_write jsonb,allowed jsonb,blocked jsonb,required_after_write jsonb,status text,
      created_at timestamptz,updated_at timestamptz,created_by_execution_id text,updated_by_execution_id text,PRIMARY KEY(operation_code,contract_code));
    CREATE TABLE public.lf_operation_execution(execution_id text PRIMARY KEY,operation_code text,target_type text,status text,target_repo text,target_code text,target_path text,manifest jsonb);
    CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_id text,status text,evidence_payload jsonb);
    CREATE TABLE public.v_lf_operation_policy_snapshot(operation_code text,policy_code text,policy_sha text,required boolean);
    CREATE TABLE private.lf_event_type_contracts_v2(event_type text,contract_version int,contract_sha256 text,active boolean);
    CREATE TABLE private.lf_harness_event_map_v1(harness_event text,event_code text);
    CREATE TABLE private.fixture_steps(step_id text,sha text);
    CREATE TABLE private.fixture_archive(revision text PRIMARY KEY,operation_code text);
    CREATE FUNCTION private.lf_step_contract_set_v1(text) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT jsonb_object_agg(step_id,sha) FROM private.fixture_steps$$;
    CREATE FUNCTION public.lf_operation_revision_sha256_v1(text) RETURNS text LANGUAGE sql STABLE AS $$SELECT CASE WHEN EXISTS(SELECT FROM public.lf_operation_contracts WHERE operation_code=$1 AND status='ACTIVE_ENFORCEMENT' AND allowed ? 'lifecycle') THEN repeat('f',64) ELSE '6ae9455021c8d35351788e0077de5265e9ed343950af14ef3e16a4f6f9676476' END$$;
    CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(text) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT '{"code":"ROUTER_DOWNSTREAM_AUTHORITY_VALID"}'::jsonb$$;
    CREATE FUNCTION private.lf_operation_revision_archive_v1(text,text,text) RETURNS text LANGUAGE plpgsql AS $$BEGIN INSERT INTO private.fixture_archive VALUES($2,$1) ON CONFLICT DO NOTHING; RETURN $2; END$$;
    CREATE FUNCTION public.lf_skill_o_skill_update_v1(text,jsonb,text,text,text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
    CREATE FUNCTION public.lf_skill_update_child_step_v1(text,text,text,text,jsonb,jsonb) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
    INSERT INTO public.lf_operation_contracts VALUES ('ACTUALIZACION_SKILL_LF','CONTRACT-ACTUALIZACION-SKILL-LF-v0.1','fixture',NULL,'["before"]',
      '{"merge_requires_explicit_user_approval":true,"automatic_promotion":false,"runtime_enable":false}', '["blocked"]','["after"]','ACTIVE_ENFORCEMENT',now(),now(),'old','old');
    INSERT INTO public.lf_operation_execution VALUES('EXEC-OBSERVED','ACTUALIZACION_SKILL_LF','SKILL','COMPLETED','fixture','fixture','fixture','{}');
  `);
  // Exact SQL body; fixture-only producer fingerprints are derived from the fixture functions.
  // Production migration retains the separately observed real-definition fingerprints.
  let sql=raw;
  for(const ev of fixtureEvents){
    const producer=ev.producer_ref.split('(')[0];
    const fixtureSha=await scalar("SELECT encode(sha256(convert_to(pg_get_functiondef(to_regprocedure($1)),'UTF8')),'hex') AS result",['public.'+ev.producer_ref]);
    sql=sql.replaceAll(ev.producer_definition_sha256,fixtureSha);
    await db.query("INSERT INTO private.fixture_steps VALUES($1,$2)",[ev.step_id,ev.step_contract_sha256]);
    await db.query("INSERT INTO public.lf_operation_execution_steps VALUES('EXEC-OBSERVED',$1,'STEP_PASS_WITH_EVIDENCE',jsonb_build_object('recorded_by_rpc',$2::text))",[ev.step_id,producer]);
  }
  for(const p of fixturePolicies)await db.query("INSERT INTO public.v_lf_operation_policy_snapshot VALUES($1,$2,$3,true)",[op,p.code,p.sha256]);
  for(const ev of fixtureEvents.filter((e,i)=>i<2)){
    await db.query("INSERT INTO private.lf_event_type_contracts_v2 VALUES($1,1,$2,true)",[ev.event_code,ev.event_contract_sha256]);
    await db.query("INSERT INTO private.lf_harness_event_map_v1 VALUES($1,$2)",[ev.harness_action,ev.event_code]);
  }
  const reject=async(q,re)=>{await assert.rejects(db.exec(q),re);await db.exec('ROLLBACK');};
  await reject(sql,/query returned no rows/);
  await db.query("INSERT INTO public.lf_operation_execution VALUES($1,'ACTUALIZACION_DB_LF','MIGRATION','IN_PROGRESS','cristhianlujan/claude-persona-lf-patch',$2,'supabase/migrations/'||$2||'.sql','{\"producer\":\"lf-migration-merge-train\",\"pr\":\"1\",\"train_run_id\":\"42\"}')",[train,'20261211185000_lf_skill_update_lifecycle_candidate_v1']);
  const before=await scalar("SELECT to_jsonb(c) AS result FROM public.lf_operation_contracts c WHERE contract_code=$1",[prior]);
  await reject(raw,/SKILL_LIFECYCLE_EVENT_EVIDENCE_DRIFT/);
  await db.exec("DELETE FROM public.lf_operation_execution_steps WHERE step_id='change_scope'");
  await reject(sql,/SKILL_LIFECYCLE_EVENT_EVIDENCE_DRIFT:change_scope/);
  await db.exec("INSERT INTO public.lf_operation_execution_steps VALUES('EXEC-OBSERVED','change_scope','STEP_PASS_WITH_EVIDENCE','{\"recorded_by_rpc\":\"lf_skill_update_child_step_v1\"}')");
  await db.exec(sql);
  assert.deepEqual(await scalar("SELECT to_jsonb(c) AS result FROM public.lf_operation_contracts c WHERE contract_code=$1",[prior]),before);
  const after=await scalar("SELECT to_jsonb(c) AS result FROM public.lf_operation_contracts c WHERE contract_code=$1",[candidate]);
  assert.equal(after.status,'CANDIDATO_READ_ONLY');
  assert.deepEqual(after.required_before_write,before.required_before_write);
  assert.deepEqual(after.required_after_write,before.required_after_write);
  assert.deepEqual(after.blocked,before.blocked);
  const {lifecycle,...constraints}=after.allowed;
  assert.deepEqual(constraints,before.allowed);
  assert.equal(lifecycle.events.length,5);
  assert.equal(await scalar("SELECT public.lf_operation_revision_sha256_v1($1) AS result",[op]),baseline);
  assert.equal(await scalar("SELECT count(*)::int AS result FROM private.fixture_archive"),1);
  console.log(JSON.stringify({test:'LF_SKILL_UPDATE_LIFECYCLE_CANDIDATE_PG17_PASS',events:5,negative_cases:3,current_preserved:true,effect_authority:false,fixture:true}));

  // Creator-only direct E1: exact prospective producer declaration + reader.
  // Fixture authority substitutions do not certify live admission.
  const nextRaw=git(['show','HEAD:supabase/migrations/20261211195300_lf_creator_direct_e1_contract_v1.sql']);
  const oldReaderMigration=git(['show','HEAD:supabase/migrations/20261211062500_lf_operation_revision_material_v1.sql']);
  const fnStart=oldReaderMigration.indexOf('CREATE OR REPLACE FUNCTION private.lf_operation_stage_contract_readback_v1');
  const fnEnd=oldReaderMigration.indexOf('$function$',oldReaderMigration.indexOf('$function$',fnStart)+10)+10;
  await db.exec(`CREATE ROLE anon; CREATE ROLE service_role;
    CREATE TABLE public.lf_operation_registry(operation_code text PRIMARY KEY,version text);
    CREATE TABLE public.lf_operation_step_contracts(operation_code text,step_id text,step_order int,execution_order int,contract_code text,status text);
    CREATE TABLE public.lf_eventos(id bigint,entidad_codigo text,evento_tipo text,payload jsonb,created_by_execution_id text);
    CREATE TYPE private.fixture_pin AS (pin_sha256 text,pin_payload jsonb);
    CREATE FUNCTION private.lf_execution_pin_current_v1(text,text) RETURNS private.fixture_pin LANGUAGE sql STABLE AS $$SELECT NULL::private.fixture_pin$$;
    CREATE FUNCTION private.lf_step_stage_v1(text,text) RETURNS text LANGUAGE sql STABLE AS $$SELECT 'E1'$$;
    CREATE FUNCTION private.lf_operation_revision_material_ref_v1(text,text,text,text) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT '{}'::jsonb$$;
    CREATE FUNCTION private.lf_operation_direct_root_admit_v1(bigint,jsonb,jsonb) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
    REVOKE ALL ON FUNCTION private.lf_operation_direct_root_admit_v1(bigint,jsonb,jsonb) FROM PUBLIC,anon,service_role;
    INSERT INTO public.lf_operation_registry VALUES('ACTUALIZACION_SKILL_LF','1');
    INSERT INTO public.lf_operation_step_contracts VALUES('ACTUALIZACION_SKILL_LF','init_execution',0,0,'fixture-init','ACTIVE');
    UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE execution_id='${train}';
    INSERT INTO public.lf_eventos VALUES(22981,'ACT-0045','PLAN_SNAPSHOT_DETALLADO',
      '{"decision_record_key":"LF-5687-H01-CREATOR-ADMISSION-20261211","scope":{"operation_code":"ACTUALIZACION_SKILL_LF","target_path":"skills/profile_creator/SKILL.md","execution_ceiling":"ADMISSION_AND_READ_ONLY_PREWRITE","source":{"kind":"EXACT_GIT_EXISTING_SKILL_OWNER"}},"effect_authority":false}','${train}');
  `);
  await db.exec(oldReaderMigration.slice(fnStart,fnEnd)+';');
  const directRef='private.lf_operation_direct_root_admit_v1(bigint,jsonb,jsonb)';
  const directSha=await scalar("SELECT encode(sha256(convert_to(pg_get_functiondef(to_regprocedure($1)),'UTF8')),'hex') AS result",[directRef]);
  const readerMD5=await scalar("SELECT md5(prosrc) AS result FROM pg_proc WHERE oid='private.lf_operation_stage_contract_readback_v1(jsonb)'::regprocedure");
  const nextSql=nextRaw.replaceAll('91e4bbf4fddeb5efe9d1040568f256bcc122d227eb1e74fba633b563d5913bd7',after.contract_sha)
    .replaceAll('8c8cdadb006002008aa299132e5a825b7860a0b2cac380381c6d55556efbe7cf',directSha)
    .replaceAll('2efe75455c1fa4ce23b63a6383af0a2b',readerMD5);
  const nextTrain='EXEC-DB-TRAIN-PR2-20261211195300-R43',nextCode='CONTRACT-ACTUALIZACION-SKILL-LF-v0.3';
  await reject(nextSql,/CREATOR_DIRECT_E1_TRAIN_REQUIRED/);
  await db.query("INSERT INTO public.lf_operation_execution VALUES($1,'ACTUALIZACION_DB_LF','MIGRATION','IN_PROGRESS','cristhianlujan/claude-persona-lf-patch',$2,'supabase/migrations/'||$2||'.sql','{\"producer\":\"lf-migration-merge-train\",\"pr\":\"2\",\"train_run_id\":\"43\"}')",[nextTrain,'20261211195300_lf_creator_direct_e1_contract_v1']);
  await reject(nextRaw.replaceAll('91e4bbf4fddeb5efe9d1040568f256bcc122d227eb1e74fba633b563d5913bd7',after.contract_sha).replaceAll('2efe75455c1fa4ce23b63a6383af0a2b',readerMD5),/CREATOR_DIRECT_E1_PRODUCER_DRIFT/);
  await db.exec("UPDATE public.lf_eventos SET payload=jsonb_set(payload,'{effect_authority}','true')");
  await reject(nextSql,/CREATOR_DIRECT_E1_SCOPE_UNATTESTED/);
  await db.exec("UPDATE public.lf_eventos SET payload=jsonb_set(payload,'{effect_authority}','false')");
  // Simulate prospective v0.3 under the old reader in a disposable transaction:
  // the same event is unresolved solely because it has two distinct producers.
  const declaration=lifecycle.events[0];
  const both=[...lifecycle.events,{...declaration,producer_ref:directRef,producer_definition_sha256:directSha}];
  const query={schema_version:'LF_OPERATION_STAGE_QUERY_V1',mode:'CURRENT',request_ref:'creator-direct-e1-fixture',operation_code:op,step_id:'init_execution',operation_contract_code:candidate,event_code:'EXECUTION_REGISTERED'};
  const readStage=q=>scalar('SELECT private.lf_operation_stage_contract_readback_v1($1::jsonb) AS result',[JSON.stringify(q)]);
  await db.exec('BEGIN');
  await db.query("UPDATE public.lf_operation_contracts SET status='ACTIVE_ENFORCEMENT',allowed=jsonb_set(allowed,'{lifecycle,events}',$2::jsonb) WHERE contract_code=$1",[candidate,JSON.stringify(both)]);
  assert.equal((await readStage(query)).event.state,'UNDETERMINED');
  await db.exec('ROLLBACK');
  await db.exec(nextSql);
  const next=await scalar("SELECT to_jsonb(c) AS result FROM public.lf_operation_contracts c WHERE contract_code=$1",[nextCode]);
  assert.equal(next.status,'CANDIDATO_READ_ONLY');
  assert.deepEqual(next.allowed.lifecycle.events,both);
  assert.deepEqual(next.allowed.direct_admission,{scope_kind:'TRAIN_APPROVED_OPERATION_ADMISSION',source_kind:'EXACT_GIT_EXISTING_SKILL_OWNER',execution_ceiling:'ADMISSION_AND_READ_ONLY_PREWRITE',effect_authority:false});
  assert.deepEqual(await scalar("SELECT to_jsonb(c) AS result FROM public.lf_operation_contracts c WHERE contract_code=$1",[prior]),before);
  assert.deepEqual(await scalar("SELECT to_jsonb(c) AS result FROM public.lf_operation_contracts c WHERE contract_code=$1",[candidate]),after);
  assert.equal(await scalar("SELECT public.lf_operation_revision_sha256_v1($1) AS result",[op]),baseline);
  const directQuery={...query,operation_contract_code:nextCode};
  assert.equal((await readStage(directQuery)).event.state,'UNDETERMINED'); // inactive remains inactive
  await db.exec('BEGIN');
  await db.query("UPDATE public.lf_operation_contracts SET status='ACTIVE_ENFORCEMENT' WHERE contract_code=$1",[nextCode]);
  assert.equal((await readStage(directQuery)).event.state,'PRESENT');
  const mutateEvents=events=>db.query("UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',$2::jsonb) WHERE contract_code=$1",[nextCode,JSON.stringify(events)]);
  await mutateEvents([...both,both[both.length-1]]);
  assert.equal((await readStage(directQuery)).event.state,'UNDETERMINED');
  await mutateEvents([...both.slice(0,-1),{...both[both.length-1],event_contract_sha256:'0'.repeat(64)}]);
  assert.equal((await readStage(directQuery)).event.state,'UNDETERMINED');
  await mutateEvents([...both.slice(0,-1),{...both[both.length-1],producer_ref:''}]);
  assert.equal((await readStage(directQuery)).event.state,'UNDETERMINED');
  await mutateEvents(lifecycle.events);
  assert.equal((await readStage(directQuery)).event.state,'PRESENT');
  await db.exec('ROLLBACK');
  assert.equal(await scalar("SELECT public.lf_operation_revision_sha256_v1($1) AS result",[op]),baseline);
  assert.equal(await scalar("SELECT has_function_privilege('service_role',$1,'EXECUTE') AS result",[directRef]),false);
  console.log(JSON.stringify({test:'LF_CREATOR_DIRECT_E1_CONTRACT_PG17_PASS',producer_declarations:2,event_identity:1,negative_controls:6,current_preserved:true,old_candidate_preserved:true,effect_authority:false,fixture:true}));
}finally{await db.close()}
