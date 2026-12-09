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

try {
  const engine = await scalar("SELECT current_setting('server_version') AS value");
  assert.match(engine,/^17\./);
  await db.exec(JSON.parse(git('supabase/tests/fixtures/lf_evaluator_creator_fixture_v1.json')).setup);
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
  const plan = sha(JSON.stringify({reviewer,cap,consumer,scope:'SANDBOX_ONLY'}));
  const scope = {effect:'SANDBOX_ONLY',consumer:reviewer};
  const repoHead = execFileSync('git',['rev-parse','HEAD'],{cwd:root,encoding:'utf8'}).trim();

  async function stageVersion(manifest) {
    const code = manifest.capability_code;
    await db.query(`INSERT INTO public.lf_capability_registry
      (capability_code,capability_name,owner_scope,description,created_by_execution_id)
      VALUES ($1,$1,'ISOLATED_CI','Exact invocation proof',$2)`,[code,orch]);
    const manifestSha = await scalar(`INSERT INTO public.lf_capability_version_registry
      (capability_code,version,version_major,version_minor,version_patch,release_state,manifest,source_ref,docs_ref,validator_ref,created_by_execution_id)
      VALUES ($1,'1.0.0',1,0,0,'RELEASED',$2,'fixture:source','fixture:docs','fixture:validator',$3)
      RETURNING manifest_sha256 AS value`,[code,manifest,orch]);
    const promotion = await scalar('SELECT fn_lf_capability_promote_v1($1,$2,NULL,$3,$4) AS value',
      [code,'1.0.0',orch,'ISOLATED_CI']);
    assert.equal(promotion.manifest_sha256,manifestSha);
    return {version:'1.0.0',manifest_sha256:manifestSha};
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
  const deployed = await stageVersion(candidate);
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
    contract:{ref:'fixture:'+cap,sha256:sha(JSON.stringify(candidate.contract))},
  });
  assert.equal(output.outcome,'SANDBOX_CANDIDATE_READY');
  const evidence = {scope:'PG17_ISOLATED',engine,source_sha:repoHead,profile:reviewer,
    runner:process.env.GITHUB_ACTIONS==='true'?'GITHUB_ACTIONS':'LOCAL',
    candidate_manifest_sha256:deployed.manifest_sha256,issuer:issued.decision,replay:replay.decision,
    receipt_sha256:issued.receipt_sha256,admission:admission.code,entry_guard:bound.entry_guard.decision,
    artifact_sha256:output.artifact.sha256,quality:output.quality_state,production_authority:false,
    currentness_and_receiver:'ISOLATED_FIXTURES',additional_model_calls:0};
  if(report) await writeFile(report,JSON.stringify(evidence,null,2)+'\n');
  console.log(JSON.stringify(evidence));
} finally {
  await db.close();
}
