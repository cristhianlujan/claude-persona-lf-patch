// PG17 only. Exercise the published reconciliation and reviewed-evidence functions
// with a fixed native plan and synthetic rows. No operational admission or effects.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const { PGlite } = await import(pathToFileURL(resolve(process.argv[2], 'index.js')));
const db = new PGlite();
const migration = name => readFileSync('supabase/migrations/' + name + '.sql', 'utf8');
const query = async (sql, params = []) => (await db.query(sql, params)).rows[0].value;
const parent = 'EXEC-PROFILE-GATE2-' + 'A'.repeat(24);
const reconcile = () => query('select public.lf_profile_skill_reconcile_late_v1($1) value', [parent]);
const pin = () => query("select encode(sha256(convert_to(prosrc,'UTF8')),'hex') value from pg_proc where oid='public.lf_profile_skill_reconcile_late_v1(text)'::regprocedure");
const receipt = {skill_code:'S', status:'COMPLETED', skill_run_id:'run', receipt_ref:'receipt',
  effect_authorized:false, result:{finding:'observed'}};
const digest = "encode(sha256(convert_to(selection_evidence::text,'UTF8')),'hex')";
const automatic = {selection_mode:'DETERMINISTIC_INPUT_UNIQUE',selection_evidence:{source_revision:'r1'}};
const reviewed = {selection_mode:'CURRENT_CONTEXT_REVIEW',selection_evidence:{descriptor_revision:'r1'}};
const setSelection = async selection => {
  await db.query("update lf_profile_skill_selection_receipt_v1 set selection_evidence=$1::jsonb",[selection]);
  await db.exec("update lf_profile_skill_selection_receipt_v1 set selection_sha256="+digest);
};

try {
  assert.match(await query("select current_setting('server_version') value"), /^17\./);
  await db.exec(`CREATE SCHEMA private; CREATE SCHEMA extensions;
    CREATE FUNCTION extensions.digest(bytea,text) RETURNS bytea LANGUAGE sql IMMUTABLE STRICT AS $$SELECT sha256($1)$$;
    CREATE TABLE lf_operation_execution(execution_id text,operation_code text,target_type text,target_code text,status text,manifest jsonb);
    CREATE TABLE lf_operation_execution_steps(execution_id text,step_order int,step_id text,status text,evidence_payload jsonb);
    CREATE TABLE lf_profile_skill_late_receipt_v1(parent_execution_id text,skill_code text,receipt_kind text);
    CREATE TABLE lf_skill_invocation_v1(skill_run_id text,parent_execution_id text,skill_code text,status text,output jsonb,evidence_ref text,created_at timestamptz,blocking_code text);
    CREATE TABLE lf_profile_skill_selection_receipt_v1(skill_run_id text,parent_execution_id text,skill_code text,selection_evidence jsonb,selection_sha256 text);
    CREATE FUNCTION public.lf_profile_execution_plan_for_run_v1(text,jsonb) RETURNS jsonb LANGUAGE sql AS
      $$SELECT '{"status":"READY","skills":[{"skill_code":"S","effect":"READ_ONLY"}]}'::jsonb$$;
    CREATE FUNCTION public.lf_profile_native_spec_contract_v1(text,text,text) RETURNS jsonb LANGUAGE sql AS
      $$SELECT '{"descriptor_revision":"r1"}'::jsonb$$;
    INSERT INTO lf_operation_execution VALUES ('${parent}','EJECUCION_PERFIL_LF','PERFIL','P','IN_PROGRESS','{}'),
      ('reviewer','EJECUCION_PERFIL_LF','PERFIL','R','IN_PROGRESS','{}');
    INSERT INTO lf_operation_execution_steps VALUES ('${parent}',40,'input_validate','STEP_PASS_WITH_EVIDENCE',
      '{"skill_execution_receipts":[{"skill_code":"S","status":"DEFERRED_NATIVE_SPEC_REQUIRED","effect_authorized":false}]}');
    INSERT INTO lf_skill_invocation_v1 VALUES ('run','${parent}','S','COMPLETED','{"finding":"observed"}','receipt',now(),null);
    INSERT INTO lf_profile_skill_selection_receipt_v1 VALUES ('run','${parent}','S','{}',null);`);
  const source = migration('20261222003254_lf_profile_skill_scope_v1');
  const patch = migration('20261222212827_lf_profile_skill_auto_selected_receipt_v1');
  const original = source.match(/CREATE OR REPLACE FUNCTION public\.lf_profile_skill_reconcile_late_v1[\s\S]*?\$function\$\s*;/)[0];
  const review = migration('20261229051236_lf_common_reader_digest_currentness_v1');
  await db.exec(`CREATE TABLE lf_eventos(id int,created_by_execution_id text,payload jsonb);
    CREATE TABLE lf_policy_versions(policy_code text,policy_version text,policy_sha text,policy_payload jsonb);
    CREATE TABLE private.lf_evidence_resolver_registry_v1(resolver_id text,provider text,trust_level text,active boolean);
    CREATE TABLE lf_error_knowledge(codigo text,estado text,titulo text,prevencion text,validacion text);`);
  await db.exec(review.match(/CREATE OR REPLACE FUNCTION private\.lf_profile_reviewed_execution_evidence_v1[\s\S]*?\$fn\$;/)[0]);
  await db.exec(original);
  await setSelection(automatic);
  const before = await pin();
  assert.deepEqual((await reconcile()).receipts, []);
  await db.exec('BEGIN; SAVEPOINT replay');
  const repair = migration("20261223152000_lf_profile_step50_repair_same_run_v1");
  const edits = [...(patch + repair.slice(repair.indexOf("  -- 4."))).matchAll(/\[\$o\$([\s\S]*?)\$o\$,\s*\$n\$([\s\S]*?)\$n\$\]/g)];
  assert.equal(edits.length, 4);
  let current = original;
  for (const [, oldText, newText] of edits) {
    assert.equal(current.split(oldText).length, 2);
    current = current.replace(oldText, newText);
  }
  await db.exec(current);
  assert.equal(await pin(), '432234d3e089035ccec0adfae81fe1ab1f199a877cd8df17340f2f49eb00ef4a');
  const automaticResult = await reconcile();
  assert.deepEqual(automaticResult.receipts, [receipt]);
  assert.deepEqual(await reconcile(), automaticResult);
  await db.exec("update lf_operation_execution set manifest= '{\"skill_selection_decision\":{}}' where execution_id<>'reviewer'");
  await setSelection(reviewed);
  assert.deepEqual((await reconcile()).receipts, [receipt]);
  for (const change of [
    "update lf_profile_skill_selection_receipt_v1 set selection_sha256='invalid'",
    "update lf_profile_skill_selection_receipt_v1 set parent_execution_id='foreign'",
    "update lf_skill_invocation_v1 set status='BLOCKED'",
    "update lf_skill_invocation_v1 set skill_code='OTHER'"
  ]) {
    await db.exec('SAVEPOINT negative');
    await db.exec(change);
    const result = await reconcile();
    assert.deepEqual(result.receipts, []);
    assert.equal(result.findings[0].finding_code, 'SKILL_NATIVE_SPEC_REQUIRED');
    await db.exec('ROLLBACK TO negative');
  }
  await setSelection({selection_mode:'CURRENT_CONTEXT_REVIEW',selection_evidence:{descriptor_revision:'r2'}});
  assert.deepEqual((await reconcile()).receipts, []);
  await setSelection(reviewed);
  await db.query("insert into lf_operation_execution_steps values ($1,50,'execute_profile','BLOCKED_STEP_NOT_CLEAN','{}')",[parent]);
  assert.deepEqual((await reconcile()).receipts, [receipt]);
  await db.exec("delete from lf_operation_execution_steps where step_order=50");
  const candidate = await query("select encode(sha256(convert_to($1::jsonb::text,'UTF8')),'hex') value",[receipt.result]);
  await db.query("insert into lf_operation_execution_steps values ($1,50,'execute_profile','STEP_PASS_WITH_EVIDENCE',$2::jsonb),($1,70,'semantic_judge','STEP_PASS_WITH_EVIDENCE',$3::jsonb)",[parent,
    {raw_output_sha256:candidate,profile_output:receipt.result}, {semantic_judge_result:{candidate_sha256:candidate}}]);
  const late = await reconcile();
  assert.equal(late.findings[0].finding_code,'SKILL_SELECTION_LATE_AFTER_STEP50');
  assert.deepEqual(late.receipts, []);
  await db.exec("update lf_operation_execution set status='COMPLETED' where execution_id<>'reviewer'");
  assert.equal(await query("select encode(sha256(convert_to(prosrc,'UTF8')),'hex') value from pg_proc where oid='private.lf_profile_reviewed_execution_evidence_v1(text,jsonb)'::regprocedure"),
    "a876df868ee3a6f371944875e10805d3d28231db822271a891f4ab21ad75da29");
  const evidence = await query("select private.lf_profile_reviewed_execution_evidence_v1('reviewer',$1::jsonb) value",[{resolved_scope:parent}]);
  assert.equal(Object.keys(evidence).length, 2);
  for (const row of Object.values(evidence)) assert.equal(row.candidate_sha256, candidate);
  await db.exec('ROLLBACK TO replay');
  assert.equal(await pin(),before);
  assert.deepEqual((await reconcile()).receipts, []);
  await db.exec('ROLLBACK');
  console.log('LF_PROFILE_SKILL_CONSUMPTION_PG17_PASS automatic manual replay 5_negative retry_50 late_guard review_50_70 rollback');
} finally {
  await db.close();
}
