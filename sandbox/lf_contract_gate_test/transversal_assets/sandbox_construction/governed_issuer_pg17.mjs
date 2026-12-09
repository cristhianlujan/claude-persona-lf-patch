import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { readFile, writeFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { constructSandboxEvidence } from './sandbox_construction_candidate.mjs';

const [distribution, report] = process.argv.slice(2);
const root = new URL('../../../../', import.meta.url);
const { PGlite } = await import(pathToFileURL(resolve(distribution,'index.js')));
const { pgcrypto } = await import(pathToFileURL(join(distribution,'contrib','pgcrypto.js')));
const git = (path) => execFileSync('git',['show',`HEAD:${path}`],{cwd:root});
const source = (path) => git(`supabase/migrations/${path}`).toString('utf8');
const sha = (data) => createHash('sha256').update(data).digest('hex');
const db = new PGlite({extensions:{pgcrypto}});
const scalar = async (sql,args=[]) => (await db.query(sql,args)).rows[0].value;

async function verifyQualification(revision, fixture) {
  // Load the existing receipt/lifecycle fixture and the actual predecessor
  // functions. Only Router downstream validation needs the fixture marker.
  await db.exec(fixture.lifecycle);
  await db.exec(`
    ALTER TABLE public.lf_test_requirement_bindings ADD COLUMN rollback_required boolean DEFAULT false,
      ADD CONSTRAINT lf_test_requirement_bindings_subject_type_check CHECK (subject_type IN ('OPERATION','STRATEGY','PERFIL'));
    ALTER TABLE public.lf_test_suite_runs ALTER COLUMN suite_run_id TYPE uuid USING suite_run_id::uuid,
      ADD COLUMN tests_total integer, ADD COLUMN tests_passed integer, ADD COLUMN tests_failed integer,
      ADD COLUMN tests_blocked integer, ADD COLUMN tests_review_required integer, ADD COLUMN manifest jsonb,
      ADD COLUMN executor_type text, ADD COLUMN commit_sha text;
    ALTER TABLE public.lf_test_suite_cases ADD COLUMN status text, ADD COLUMN metadata jsonb;
    CREATE TABLE public.lf_test_runs (suite_run_id uuid, suite_code text, test_code text, status text,
      commit_sha text, actual_output jsonb, evidence_payload jsonb);
    CREATE TABLE public.lf_test_artifacts (suite_run_id uuid,artifact_type text,sha256 text,storage_ref text);
    CREATE TABLE public.lf_operation_effect_guard (execution_id text,effect_scope text,effect_request_sha256 text,state text);
    CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(text) RETURNS jsonb LANGUAGE sql STABLE AS $router$
      SELECT CASE WHEN EXISTS (SELECT 1 FROM public.lf_operation_execution WHERE execution_id=$1
             AND manifest->>'router_receipt_fixture'='valid')
        THEN '{"valid":true,"code":"ROUTER_DOWNSTREAM_AUTHORITY_VALID"}'::jsonb
        ELSE '{"valid":false,"code":"ROUTER_AUTHORITY_RECEIPT_MISSING"}'::jsonb END $router$;
  `);
  const predecessor = source('20261208211000_lf_evaluator_independent_revision_v1.sql');
  await db.exec(predecessor.slice(predecessor.indexOf('ALTER TABLE public.lf_qualification_receipts'),
    predecessor.indexOf('-- A qualification can exist before activation.')));
  for (const name of ['lf_component_proof_v1','lf_component_train_authorized_v1','lf_component_subject_type_v1',
    'lf_component_qualify_v1','lf_component_qualification_guard_v1']) {
    const ddl = predecessor.match(new RegExp(`CREATE FUNCTION private\\.${name}\\b[\\s\\S]*?\\$fn\\$;`));
    assert.ok(ddl, name);
    await db.exec(ddl[0]);
  }
  await db.exec(`CREATE TRIGGER lf_component_qualification_guard_v1 BEFORE INSERT OR UPDATE OR DELETE
    ON public.lf_qualification_receipts FOR EACH ROW EXECUTE FUNCTION private.lf_component_qualification_guard_v1()`);
  const filenames = execFileSync('git',['ls-tree','--name-only','HEAD:supabase/migrations'],{cwd:root,encoding:'utf8'});
  const candidates = filenames.split(/\r?\n/).filter((name) => /^\d{14}_lf_component_capability_qualification_v1\.sql$/.test(name));
  assert.equal(candidates.length,1);
  await db.exec(source(candidates[0]));
  await db.exec('COMMIT');

  const code = 'SANDBOX_CONSTRUCTION';
  const suite = 'fixture-sandbox-carrier-exact';
  const head = execFileSync('git',['rev-parse','HEAD'],{cwd:root,encoding:'utf8'}).trim();
  const contract = await scalar(`SELECT private.lf_component_digest_v1(manifest->'contract') AS value
    FROM public.lf_capability_version_registry WHERE capability_code=$1 AND manifest_sha256=$2`,[code,revision]);
  const active = await scalar('SELECT count(*)::int AS value FROM public.lf_capability_current WHERE capability_code=$1',[code]);
  assert.equal(active,0);
  await db.query('INSERT INTO public.lf_test_suites VALUES ($1)',[suite]);
  await db.query(`INSERT INTO public.lf_test_requirement_bindings (binding_code,suite_code,status,required,effective_from,
    subject_type,subject_code,activation_condition,currentness_mode,min_pass_rate,false_pass_tolerance,independent_review_required)
    VALUES ($1,$1,'ACTIVE',true,clock_timestamp(),'CAPABILITY',$2,'{"type":"ALWAYS"}','EXACT_REVISION',1,0,false)`,[suite,code]);
  await db.query(`INSERT INTO public.lf_test_suite_cases VALUES
    ($1,'exact-carrier',1,'CANDIDATO','{"qualification_role":"POSITIVE"}'),
    ($1,'crossed-manifest',2,'CANDIDATO','{"qualification_role":"NEGATIVE"}')`,[suite]);
  const proofHash = sha(JSON.stringify({head,revision,contract}));
  const proofRef = 'fixture://normalized-ci-suite';
  const runId = await scalar(`INSERT INTO public.lf_test_suite_runs(suite_run_id,suite_code,status,metadata,manifest,
    executor_type,commit_sha,tests_total,tests_passed,tests_failed,tests_blocked,tests_review_required)
    VALUES (gen_random_uuid(),$1,'PASSED','{"recorder":"lf_record_external_ci_suite_evidence_v1"}',
      jsonb_build_object('exact_case_set',true,'source_ref',$2::text,'external_ci_evidence_sha256',$3::text),
      'GITHUB_ACTIONS_NORMALIZED_CI',$4,2,2,0,0,0) RETURNING suite_run_id AS value`,[suite,proofRef,proofHash,head]);
  await db.query("INSERT INTO lf_test_artifacts VALUES ($1,'CI_RUN',$2,$3)",[runId,proofHash,proofRef]);
  await db.query(`INSERT INTO lf_test_runs SELECT $1::uuid,suite_code,test_code,'PASS',$2,
    jsonb_build_object('subject_code',$3::text,'revision_sha256',$4::text,'contract_sha256',$5::text,
      'suite_revision_sha256',lf_test_suite_revision_sha256_v1(suite_code)),
    jsonb_build_object('external_ci_evidence_sha256',$6::text)
    FROM lf_test_suite_cases WHERE suite_code=$7`,[runId,head,code,revision,contract,proofHash,suite]);
  const repository = 'cristhianlujan/claude-persona-lf-patch';
  const version = '20261209009901';
  const train = 'EXEC-DB-TRAIN-PR7999-20261209009901-R9999';
  const target = `${version}_lf_component_qualify_capability_${revision}`;
  const path = `supabase/migrations/${target}.sql`;
  await db.exec(`INSERT INTO lf_operation_registry(operation_code,version,operation_family,lifecycle_state_code)
    VALUES ('ACTUALIZACION_DB_LF','1','GOVERNANCE','OP_OPERATIONAL');
    INSERT INTO lf_operation_step_judge_bindings(operation_code,step_order,step_id,status,clean_result_value)
    VALUES ('ACTUALIZACION_DB_LF',5,'preflight','ACTIVE_ENFORCEMENT','STEP_CLEAN_PASS')`);
  await db.query(`INSERT INTO lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
    VALUES ($1,'ACTUALIZACION_DB_LF','MIGRATION',$2,$3,$4,'IN_PROGRESS',$5)`,[train,target,repository,path,
    {producer:'lf-migration-merge-train',pr:'7999',train_run_id:'9999',head_sha:head,router_receipt_fixture:'valid'}]);
  await db.query(`INSERT INTO lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload)
    VALUES ($1,5,'preflight','STEP_CLEAN_PASS',$2)`,[train,{exact_target:{target_path:path,repository,head_sha:head,source_sha256:proofHash}}]);
  await db.query("INSERT INTO lf_operation_effect_guard VALUES ($1,$2,$3,'RESERVED')",[train,`MIGRATION:${version}`,proofHash]);
  const qualify = (candidate,proof,authority) => scalar(
    "SELECT private.lf_component_qualify_v1('CAPABILITY',$1,$2,$3,$4) AS value",[code,candidate,proof,authority]);
  await assert.rejects(qualify(revision,[runId],'non-train'),/LF_COMPONENT_QUALIFICATION_AUTHORITY_REQUIRED/);
  await assert.rejects(qualify('0'.repeat(64),[runId],train),/LF_COMPONENT_QUALIFICATION_AUTHORITY_REQUIRED/);
  await assert.rejects(qualify(revision,[],train),/LF_COMPONENT_QUALIFICATION_PROOF_INVALID/);
  await assert.rejects(db.query(`INSERT INTO lf_qualification_receipts(subject_type,subject_code,revision_sha256)
    VALUES ('CAPABILITY',$1,$2)`,[code,'0'.repeat(64)]),/LF_COMPONENT_QUALIFICATION_SUBJECT_UNKNOWN/);
  const id = await qualify(revision,[runId],train);
  const receipt = await scalar(`SELECT to_jsonb(q) AS value FROM lf_qualification_receipts q WHERE qualification_id=$1`,[id]);
  assert.equal(receipt.lifecycle_state_code,'QUAL_QUALIFIED');
  assert.equal(receipt.revision_sha256,revision);
  assert.equal(receipt.classification_fingerprint,contract);
  assert.equal(receipt.qualification_authority,'LF_COMPONENT_QUALIFICATION_V1');
  assert.equal(await scalar('SELECT count(*)::int AS value FROM lf_capability_current WHERE capability_code=$1',[code]),0);
  return {scope:'ISOLATED_FIXTURE',receipt_id:id,revision_sha256:revision,contract_sha256:contract,
    lifecycle_state:receipt.lifecycle_state_code,production_authority:false};
}

try {
  const engine = await scalar("SELECT current_setting('server_version') AS value");
  assert.match(engine,/^17\./);
  const qualificationFixture = JSON.parse(git('supabase/tests/fixtures/lf_evaluator_creator_fixture_v1.json'));
  await db.exec(qualificationFixture.setup);
  await db.exec('CREATE SCHEMA private;');
  const registry = source('20260913231613_lf_capability_registry_destination_resolution_v1.sql');
  const split = registry.split(/create or replace function public\.fn_lf_resolve_artifact_destination_v2\b/i);
  assert.equal(split.length,2);
  await db.exec(split[0]);
  await db.exec(source('20260930082944_lf_orchestrator_entry_guard_v1.sql'));
  const admissionSql = source('20261004150650_t_cons_adm_consumer_admission_v1.sql');
  const evaluate = admissionSql.match(/create or replace function public\.lf_consumer_admission_evaluate_v1\b[\s\S]*?\bas\s+(\$\w*\$)[\s\S]*?\1;/i);
  assert.ok(evaluate);
  await db.exec(evaluate[0]);
  await db.exec('COMMIT');

  const orch = 'EXEC-ACTIONS-ISOLATED-ORCHESTRATOR';
  const reviewer = 'PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF';
  const consumer = 'EXEC-ACTIONS-ISOLATED-REVIEWER';
  const candidate = JSON.parse(await readFile(new URL('./sandbox_construction_candidate.json',import.meta.url),'utf8'));
  const cap = candidate.capability_code;
  const repoHead = execFileSync('git',['rev-parse','HEAD'],{cwd:root,encoding:'utf8'}).trim();

  const carrier = candidate.delivery.carrier;
  assert.equal(carrier.provider,'GITHUB_ACTIONS');
  assert.equal(carrier.scope,'PG17_ISOLATED');
  const workflowSha = sha(git(carrier.workflow));
  const implementationSha = sha(git(candidate.delivery.implementation_ref));
  assert.equal(implementationSha,candidate.delivery.implementation_sha256);
  const hosted = process.env.GITHUB_ACTIONS === 'true';
  let jobSource = {kind:'LOCAL_FIXTURE'};
  if (hosted) {
    const event = JSON.parse(await readFile(process.env.GITHUB_EVENT_PATH,'utf8'));
    assert.equal(process.env.GITHUB_REPOSITORY,carrier.repository);
    assert.equal(process.env.GITHUB_JOB,carrier.job);
    assert.equal(process.env.RUNNER_ENVIRONMENT,'github-hosted');
    assert.equal(process.env.GITHUB_EVENT_NAME,'pull_request');
    assert.equal(event.pull_request.head.repo.full_name,carrier.repository);
    assert.equal(event.pull_request.head.sha,repoHead);
    assert.equal(process.env.GITHUB_WORKFLOW_REF.split('@')[0],`${carrier.repository}/${carrier.workflow}`);
    assert.match(process.env.GITHUB_WORKFLOW_SHA,/^[a-f0-9]{40}$/);
    jobSource = {kind:'GITHUB_ACTIONS',run_id:process.env.GITHUB_RUN_ID,attempt:process.env.GITHUB_RUN_ATTEMPT,
      workflow_commit_sha:process.env.GITHUB_WORKFLOW_SHA};
  }

  async function stageVersion(manifest, promote = true) {
    const code = manifest.capability_code;
    await db.query(`INSERT INTO public.lf_capability_registry
      (capability_code,capability_name,owner_scope,description,created_by_execution_id)
      VALUES ($1,$1,'ISOLATED_CI','Exact invocation proof',$2)`,[code,orch]);
    const manifestSha = await scalar(`INSERT INTO public.lf_capability_version_registry
      (capability_code,version,version_major,version_minor,version_patch,release_state,manifest,source_ref,docs_ref,validator_ref,created_by_execution_id)
      VALUES ($1,'1.0.0',1,0,0,'RELEASED',$2,'fixture:source','fixture:docs','fixture:validator',$3)
      RETURNING manifest_sha256 AS value`,[code,manifest,orch]);
    if (promote) await promoteFixture(code,manifestSha);
    return {version:'1.0.0',manifest_sha256:manifestSha};
  }

  async function promoteFixture(code, manifestSha) {
    const promotion = await scalar('SELECT fn_lf_capability_promote_v1($1,$2,NULL,$3,$4) AS value',
      [code,'1.0.0',orch,'ISOLATED_CI']);
    assert.equal(promotion.manifest_sha256,manifestSha);
  }

  const fixture = (code,dependencies={}) => ({
    schema_version:'LF_CAPABILITY_MANIFEST_V1',capability_code:code,version:'1.0.0',contract:{},
    delivery:{},installation:{},dependencies,compatibility:{},migration:{},rollback:{},usage:{},currentness:{},
  });
  const admissionDependencies = {};
  for (const code of ['CURRENTNESS_AUTHORITY','CAPABILITY_VERSION_COMPATIBILITY','ASSET_RETIREMENT_GOVERNANCE']) {
    admissionDependencies[code] = await stageVersion(fixture(code));
  }
  await stageVersion(fixture('CONSUMER_ADMISSION',admissionDependencies));
  const deployed = await stageVersion(candidate,false);
  const storedManifest = await scalar(`SELECT manifest AS value FROM public.lf_capability_version_registry
    WHERE capability_code=$1 AND version=$2 AND manifest_sha256=$3`,[cap,deployed.version,deployed.manifest_sha256]);
  assert.deepEqual(storedManifest,candidate);
  const carrierBinding = {...carrier,manifest_sha256:deployed.manifest_sha256,head_sha:repoHead,
    workflow_sha256_at_head:workflowSha,implementation_sha256:implementationSha,...jobSource};
  const scope = {effect:'SANDBOX_ONLY',consumer:reviewer,carrier:carrierBinding};
  const plan = sha(JSON.stringify({reviewer,cap,consumer,scope}));
  const qualification = await verifyQualification(deployed.manifest_sha256,qualificationFixture);
  await promoteFixture(cap,deployed.manifest_sha256);
  await db.exec(`INSERT INTO public.lf_operation_registry(operation_code,version,operation_family,lifecycle_state_code)
    VALUES ('ORQUESTACION_PIPELINE_LF','1','ORCHESTRATION','OP_OPERATIONAL')`);
  await db.query(`INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,manifest)
    VALUES ($1,'ORQUESTACION_PIPELINE_LF','IN_PROGRESS','{}')`,[orch]);
  await db.query(`INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest)
    VALUES ($1,'EJECUCION_PERFIL_LF','PERFIL',$2,'IN_PROGRESS',$3)`,
  [consumer,reviewer,{orchestrator_execution_id:orch,plan_digest:plan,capability_code:cap}]);
  const issue = (actor) => scalar('SELECT fn_lf_orchestrator_dispatch_receipt_v1($1,$2,$3,$4,$5,$6) AS value',
    [orch,consumer,cap,plan,scope,actor]);
  assert.equal((await issue(consumer)).decision,'BLOCK_ACTOR_NOT_ORCHESTRATOR');
  const admission = await scalar('SELECT lf_consumer_admission_evaluate_v1($1) AS value',[{
    consumer_ref:'PROFILE/'+reviewer,applicability:'APPLICABLE',requiredness:'REQUIRED',
    capability:{code:cap,...deployed},
    currentness:{schema_version:'LF_CURRENTNESS_AUTHORITY_RECEIPT_V1',authority_layer:'CURRENTNESS_AUTHORITY',decision:'CURRENT',ready:true},
    receiver_status:{state:'PASS',receipt_ref:'fixture:reviewer-read-only-receiver'},
  }]);
  assert.equal(admission.code,'CONSUMER_ADMITTED');
  const issued = await issue(orch);
  assert.equal(issued.decision,'DISPATCH_RECEIPT_ISSUED');
  const storedScope = await scalar(`SELECT dispatch_scope AS value FROM private.lf_orchestrator_dispatch_receipts_v1
    WHERE receipt_id=$1`,[issued.receipt_id]);
  assert.deepEqual(storedScope,scope);
  const crossed = await scalar('SELECT fn_lf_capability_bind_from_orchestrator_v1($1,$2,$3,$4,$5,$6) AS value',
    [consumer,cap,'0'.repeat(64),plan,issued.receipt_id,orch]);
  assert.equal(crossed.ready,false);
  assert.equal(crossed.binding.decision,'BLOCK_CURRENTNESS_MISMATCH');
  const replay = await issue(orch);
  assert.equal(replay.decision,'DISPATCH_RECEIPT_REPLAY');
  assert.equal(replay.receipt_sha256,issued.receipt_sha256);
  const bound = await scalar('SELECT fn_lf_capability_bind_from_orchestrator_v1($1,$2,$3,$4,$5,$6) AS value',
    [consumer,cap,deployed.manifest_sha256,plan,issued.receipt_id,orch]);
  assert.equal(bound.entry_guard.decision,'ORCHESTRATOR_ENTRY_ACCEPTED');
  assert.equal(bound.binding.manifest_sha256,deployed.manifest_sha256);
  const profilePath = 'profiles/evidence_lineage_reviewer_lf/SKILL.md';
  const profile = git(profilePath);
  const profileDigest = sha(profile);
  const output = constructSandboxEvidence({scope:'SANDBOX_ONLY',operation:'EVIDENCE_READBACK',expected_source_sha256:profileDigest},{
    runId:consumer,source:{ref:`github://cristhianlujan/claude-persona-lf-patch@${repoHead}/${profilePath}`,bytes:profile,sha256:profileDigest},
    implementation:{ref:candidate.delivery.implementation_ref,sha256:candidate.delivery.implementation_sha256},
    contract:{ref:'fixture:'+cap,sha256:qualification.contract_sha256},
  });
  assert.equal(output.outcome,'SANDBOX_CANDIDATE_READY');
  const qualificationCases = {
    schema_version:'LF_COMPONENT_QUALIFICATION_CASES_V1',subject_code:cap,
    revision_sha256:deployed.manifest_sha256,contract_sha256:qualification.contract_sha256,server_version:engine,
    cases:[
      {test_code:'exact-carrier',status:'PASS',observed:{
        decision:output.outcome,issuer:issued.decision,admission:admission.code,
        entry_guard:bound.entry_guard.decision,carrier_scope:carrier.scope}},
      {test_code:'crossed-manifest',status:'PASS',observed:{
        decision:crossed.binding.decision,ready:crossed.ready}},
    ],
  };
  const evidence = {scope:'PG17_ISOLATED',engine,source_sha:repoHead,profile:reviewer,
    runner:jobSource.kind,carrier:carrierBinding,carrier_receipt_id:issued.receipt_id,qualification,qualification_cases:qualificationCases,
    cost_policy:'ZERO_COST_ONLY',
    candidate_manifest_sha256:deployed.manifest_sha256,issuer:issued.decision,replay:replay.decision,
    receipt_sha256:issued.receipt_sha256,admission:admission.code,entry_guard:bound.entry_guard.decision,
    artifact_sha256:output.artifact.sha256,quality:output.quality_state,production_authority:false,
    currentness_and_receiver:'ISOLATED_FIXTURES',additional_model_calls:0};
  if(report) await writeFile(report,JSON.stringify(evidence,null,2)+'\n');
  console.log(JSON.stringify(evidence));
} finally {
  await db.close();
}
