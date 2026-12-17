import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash, randomUUID } from 'node:crypto';
import { readFile, readdir, writeFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [distribution, report] = process.argv.slice(2);
const root = new URL('../../../../', import.meta.url);
const {PGlite} = await import(pathToFileURL(resolve(distribution,'index.js')));
const {pgcrypto} = await import(pathToFileURL(join(distribution,'contrib','pgcrypto.js')));
const db = new PGlite({extensions:{pgcrypto}});
const git = path => execFileSync('git',['show',`HEAD:${path}`],{cwd:root,encoding:'utf8'});
const source = path => git('supabase/migrations/'+path);
const sha = value => createHash('sha256').update(value).digest('hex');
const scalar = async (sql,args=[]) => (await db.query(sql,args)).rows[0].value;
const digest = value => scalar('SELECT private.lf_component_digest_v1($1::jsonb) AS value',[value]);
const cases = [];
function ddl(s,name) {
  const m=s.match(new RegExp('create (?:or replace )?function '+name.replaceAll('.','\\.')+'\\b[\\s\\S]*?\\bas\\s+(\\$\\w*\\$)[\\s\\S]*?\\1;','i'));
  assert.ok(m,name);return m[0];
}
async function negative(name,fn,expected){
  await db.exec('SAVEPOINT negative_case');
  let caught;
  try{await fn();}catch(e){caught=e;}
  await db.exec('ROLLBACK TO SAVEPOINT negative_case; RELEASE SAVEPOINT negative_case');
  assert.ok(caught,name+' unexpectedly permitted');assert.match(String(caught.message),expected);
  cases.push({case:name,status:'PASS',observed:String(caught.message)});
}
try {
  const engine=await scalar("SELECT current_setting('server_version') AS value");assert.match(engine,/^17\./);
  const fixture=JSON.parse(git('supabase/tests/fixtures/lf_evaluator_creator_fixture_v1.json'));
  await db.exec(fixture.setup);
  await db.exec(`CREATE SCHEMA private; CREATE SCHEMA saly;
    CREATE TABLE public.lf_sandbox_runs (
      run_id uuid PRIMARY KEY DEFAULT gen_random_uuid(), operation_code text NOT NULL,
      execution_mode text NOT NULL DEFAULT 'DRY_RUN',production_blocked boolean NOT NULL DEFAULT true,
      total_records_in integer DEFAULT 0,records_approved integer DEFAULT 0,records_rejected integer DEFAULT 0,
      records_needs_review integer DEFAULT 0,records_duplicate integer DEFAULT 0,
      run_status text NOT NULL DEFAULT 'OPEN',run_notes text,error_detail text,actor_id text,actor_role text,
      evidence_event_id bigint,created_by text NOT NULL,started_at timestamptz NOT NULL DEFAULT now(),
      completed_at timestamptz,created_at timestamptz NOT NULL DEFAULT now(),updated_at timestamptz NOT NULL DEFAULT now(),
      updated_by_execution_id text);
    ALTER TABLE public.lf_sandbox_runs ENABLE ROW LEVEL SECURITY;
    CREATE TABLE saly.ventas_discovery_runs (run_ref text PRIMARY KEY,estado text);
    INSERT INTO saly.ventas_discovery_runs VALUES ('fixture-existing-sales','CERRADO');
    ALTER TABLE saly.ventas_discovery_runs ENABLE ROW LEVEL SECURITY;
    CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(text) RETURNS jsonb LANGUAGE sql STABLE AS $router$
      SELECT jsonb_build_object('applicable',true,'valid',EXISTS(
        SELECT 1 FROM public.lf_operation_execution WHERE execution_id=$1 AND manifest->>'router_fixture'='valid'),
        'code','ISOLATED_ROUTER_FIXTURE_ONLY') $router$;
  `);
  const registry=source('20260913231613_lf_capability_registry_destination_resolution_v1.sql');
  await db.exec(registry.split(/create or replace function public\.fn_lf_resolve_artifact_destination_v2\b/i)[0]);
  await db.exec(source('20260930082944_lf_orchestrator_entry_guard_v1.sql'));
  await db.exec(ddl(source('20261208211000_lf_evaluator_independent_revision_v1.sql'),'private.lf_component_digest_v1'));
  const reliability=source('20260911025454_s30_c05_generic_execution_reliability_v1.sql');
  const effectTable=reliability.match(/create table if not exists public\.lf_operation_effect_guard\s*\([\s\S]*?\n\);/i);
  assert.ok(effectTable);await db.exec(effectTable[0]);
  await db.exec(ddl(reliability,'public.fn_lf_operation_acquire_lease_v1'));
  await db.exec(ddl(reliability,'public.fn_lf_operation_mark_effect_succeeded_v1'));
  await db.exec(ddl(source('20260917224500_s30_router_downstream_authority_enforcement_v1.sql'),'public.fn_lf_operation_reserve_effect_v1'));
  const migrations=new URL('../../../../supabase/migrations/',import.meta.url);
  const files=(await readdir(migrations)).filter(n=>/^\d{14}_lf_sandbox_construction_plan_v2\.sql$/.test(n));
  assert.equal(files.length,1);
  const installation=await readFile(new URL(files[0],migrations),'utf8');
  const adapter=await readFile(new URL('./native_effect_executor_v2.sql',import.meta.url),'utf8');
  assert.ok(installation.endsWith(adapter),'exact integrated adapter');
  await db.exec(installation);
  await db.exec('COMMIT');
  // Everything below is a real isolated DB transaction. The explicit Router
  // fixture and contract policies are not live authorization or qualification.
  await db.exec('BEGIN');
  const cap='SANDBOX_CONSTRUCTION', orch='EXEC-ISOLATED-SANDBOX-ORCHESTRATOR';
  const candidate=JSON.parse(await readFile(new URL('./sandbox_construction_v2_candidate.json',import.meta.url),'utf8'));
  const manifest=candidate;
  assert.equal(manifest.installation.source_sha256,sha(installation));
  assert.equal(manifest.delivery.implementation_sha256,sha(adapter));
  assert.equal(manifest.delivery.mode,'SUPABASE_NATIVE_TRANSVERSAL_CAPABILITY');
  assert.equal(manifest.usage.implementation,'private.lf_sandbox_construction_apply_v2');
  const offer=manifest.compatibility.provided_interfaces[0];
  assert.equal(offer.contract_sha256,await digest(manifest.contract.effect_invocation));
  assert.equal(offer.interface_code,'SANDBOX_ISOLATED_INSERT_V1');
  assert.deepEqual(offer.consumer_scopes,['OPERATION/ANALISIS_RIESGO_CONTENIDO_LF','OPERATION/INGESTA_EMPRESARIAL_SALY']);
  for(const role of ['anon','authenticated','service_role']){
    assert.equal(await scalar("SELECT has_function_privilege($1,'private.lf_sandbox_construction_apply_v2(text,uuid,jsonb,jsonb,text,bigint,text)','EXECUTE') AS value",[role]),false);
    assert.equal(await scalar("SELECT has_function_privilege($1,'private.lf_sandbox_effect_identity_v2(text,uuid,jsonb,jsonb,text,bigint,text)','EXECUTE') AS value",[role]),false);
  }
  await db.query(`INSERT INTO public.lf_capability_registry(capability_code,capability_name,owner_scope,description,created_by_execution_id)
      VALUES ($1,$1,'ISOLATED_CI','Fixture effect contract',$2)`,[cap,orch]);
  const revision=await scalar(`INSERT INTO public.lf_capability_version_registry
    (capability_code,version,version_major,version_minor,version_patch,release_state,manifest,source_ref,docs_ref,validator_ref,created_by_execution_id)
    VALUES($1,'2.0.0',2,0,0,'RELEASED',$2,'fixture:source','fixture:docs','fixture:validator',$3)
    RETURNING manifest_sha256 AS value`,[cap,manifest,orch]);
  assert.equal(await scalar('SELECT count(*)::int AS value FROM public.lf_capability_current WHERE capability_code=$1',[cap]),0);
  const promoted=await scalar("SELECT public.fn_lf_capability_promote_v1($1,'2.0.0',NULL,$2,'ISOLATED_FIXTURE_ONLY') AS value",[cap,orch]);
  assert.equal(promoted.manifest_sha256,revision);
  await db.exec(`INSERT INTO public.lf_operation_registry(operation_code,version,status,operation_family,lifecycle_state_code)
     VALUES ('ORQUESTACION_PIPELINE_LF','1','APROBADO_PRODUCCION_CONTROLADA','ORCHESTRATION','OP_OPERATIONAL'),
            ('ANALISIS_RIESGO_CONTENIDO_LF','1','APROBADO_PRODUCCION_CONTROLADA','ANALYSIS','OP_OPERATIONAL'),
            ('INGESTA_EMPRESARIAL_SALY','1','SANDBOX_ACTIVE','PERSISTENCE','OP_CANDIDATE');`);
  await db.query("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,manifest,lease_fence) VALUES($1,'ORQUESTACION_PIPELINE_LF','IN_PROGRESS','{}',0)",[orch]);
  const invoker='private.lf_sandbox_run_record_v2(text,jsonb,jsonb)';
  const writerHash=await scalar("SELECT encode(sha256(convert_to(pg_get_functiondef($1::regprocedure),'UTF8')),'hex') AS value",[invoker]);
  const effectContracts=JSON.parse(await readFile(new URL('./sandbox_run_effect_contracts_candidate.json',import.meta.url),'utf8'));
  assert.equal(effectContracts.status,'CANDIDATE_ONLY_NOT_AUTHORITY');
  assert.equal(effectContracts.entries.length,2);
  async function setup(domain,operation){
    const execution='EXEC-ISOLATED-'+domain, rowId=randomUUID(), code='REGISTER_RUN_'+domain;
    const payload={run_id:rowId,operation_code:operation,execution_mode:'DRY_RUN',production_blocked:true,run_status:'OPEN',
      created_by:execution,updated_by_execution_id:execution,run_notes:'SANDBOX_DOMAIN:'+domain};
    const columns=Object.keys(payload).sort(), request={target_code:code,action:'REGISTER_RUN',columns,limit:1};
    const proposal=effectContracts.entries.find(e=>e.domain===domain);
    assert.ok(proposal);
    const contract=proposal.proposed_contract;
    assert.equal(contract.operation_code,operation);
    const {allowed,contract_code:contractCode}=contract,policy=allowed.sandbox_construction;
    const contractHash=await digest(contract);
    assert.equal(contractHash,proposal.contract_sha256);
    assert.equal(await digest(policy),proposal.policy_sha256);
    assert.equal(policy.targets[0].invoker_ref,invoker);
    assert.equal(policy.targets[0].actions.REGISTER_RUN.invoker_definition_sha256,writerHash);
    assert.equal(allowed.production_allowed,false);
    assert.equal(allowed.sandbox_only,true);
    // ACTIVE_ENFORCEMENT below exists only inside the disposable transaction.
    // It exercises the exact proposed contract material, not live approval.
    await db.query(`INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,contract_sha,status,allowed,required_before_write,blocked,required_after_write)
      VALUES($1,$2,$3,$4,'ACTIVE_ENFORCEMENT',$5,$6,$7,$8)`,[operation,contractCode,contract.contract_path,contractHash,allowed,contract.required_before_write,contract.blocked,contract.required_after_write]);
    const pin={scope:'SANDBOX_ONLY',cost_policy:'ZERO_COST_ONLY',executor_mode:'GPT_NATIVE',domain_code:domain,
      target_code:code,action:'REGISTER_RUN',invoker_ref:invoker,row_ref:rowId,
      manifest_sha256:revision,contract_code:contractCode,contract_sha256:contractHash,policy_sha256:await digest(policy),
      payload_sha256:await digest(payload),actor_execution_id:execution,invoker_definition_sha256:writerHash};
    const scope={sandbox_construction:pin}, plan=await digest({execution,scope});
    await db.query(`INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,manifest,lease_fence)
      VALUES($1,$2,'IN_PROGRESS',$3,0)`,[execution,operation,{orchestrator_execution_id:orch,capability_code:cap,plan_digest:plan,
      sandbox_construction:pin,router_fixture:'valid'}]);
    const issued=await scalar("SELECT public.fn_lf_orchestrator_dispatch_receipt_v1($1,$2,$3,$4,$5,$1) AS value",[orch,execution,cap,plan,scope]);
    assert.equal(issued.decision,'DISPATCH_RECEIPT_ISSUED');
    const binding=await scalar("SELECT public.fn_lf_capability_bind_from_orchestrator_v1($1,$2,$3,$4,$5,$6) AS value",
      [execution,cap,revision,plan,issued.receipt_id,orch]);assert.equal(binding.ready,true);
    const lease=await scalar("SELECT public.fn_lf_operation_acquire_lease_v1($1,$1,300,$1) AS value",[execution]);
    assert.equal(lease.result,'LEASE_ACQUIRED');
    return {domain,execution,request,payload,receipt:issued.receipt_id,fence:lease.lease_fence};
  }
  const lf=await setup('LF','ANALISIS_RIESGO_CONTENIDO_LF'), saly=await setup('SALY','INGESTA_EMPRESARIAL_SALY');
  const describe=(x,code,receipt=x.receipt)=>scalar("SELECT private.lf_sandbox_operation_describe_v2($1,$2,$3) AS value",[x.execution,receipt,code]);
  const inspect=(x,receipt=x.receipt)=>scalar("SELECT private.lf_sandbox_run_inspect_v2($1,$2) AS value",[x.execution,receipt]);
  const progressive=(x,level,code=null,receipt=x.receipt)=>scalar("SELECT private.lf_sandbox_operation_descriptor_read_v2($1,$2,$3,$4) AS value",[x.execution,receipt,level,code]);
  const summary=await progressive(lf,'L0'),list=await progressive(lf,'L1'),detail=await progressive(lf,'L2','ADMIT');
  assert.equal(summary.state,'DECLARED');assert.equal(summary.effect_authority,false);
  assert.ok(!Object.hasOwn(summary.descriptor,'operations'));
  assert.equal(summary.descriptor.purpose,manifest.contract.operation_catalog.purpose);
  assert.ok(summary.descriptor.purpose.includes('entorno aislado') && summary.descriptor.purpose.includes('no para consultas generales'));
  assert.ok(summary.descriptor.semantic_signals.includes(manifest.contract.operation_catalog.operations.BUILD.semantic_signals[0]));
  assert.equal(list.descriptor.length,13);
  assert.ok(list.descriptor.every(x=>!Object.hasOwn(x,'deterministic')));
  assert.equal(list.descriptor.find(x=>x.operation_code==='UPDATE').availability,'EXPERIMENTAL_CANDIDATE_ONLY');
  assert.equal(detail.descriptor.stage,'ADMISSION');assert.equal(detail.effect_authority,false);
  assert.equal(detail.manifest_sha256,revision);
  assert.equal((await progressive(lf,'L2','MISSING')).state,'BLOCK');
  assert.equal((await progressive(lf,'L3')).state,'BLOCK');
  assert.equal((await progressive(lf,'L1',null,saly.receipt)).state,'UNDETERMINED');
  const other={...manifest,capability_code:'OTHER_CONTRACT_FIXTURE'};
  const generic=await scalar("SELECT private.lf_capability_operation_descriptor_project_v1($1::jsonb,'L1',NULL) AS value",[other]);
  assert.equal(generic.capability_code,'OTHER_CONTRACT_FIXTURE');assert.equal(generic.effect_authority,false);
  const descriptorOffer=manifest.compatibility.provided_interfaces.find(x=>x.interface_code==='SANDBOX_OPERATION_DESCRIPTOR_V1');
  assert.equal(descriptorOffer.contract_sha256,await digest(manifest.contract.operation_descriptor));
  cases.push({case:'PROGRESSIVE_DESCRIPTOR_L0_L1_L2_AND_GENERIC_REUSE',status:'PASS'},{case:'PROGRESSIVE_DESCRIPTOR_CROSS_CONTEXT_AND_EXECUTION_DENIED',status:'PASS'});
  const admission=await describe(lf,'ADMIT');
  assert.equal(admission.state,'DECLARED');
  assert.equal(admission.effect_authority,false);
  assert.ok(!admission.operation_descriptor.deterministic.required_current_inputs.some(k=>/candidate|artifact/i.test(k)));
  assert.equal((await describe(lf,'UPDATE')).handler_state,'IMPLEMENTED_CANDIDATE');
  assert.equal((await describe(lf,'UNDECLARED')).state,'BLOCK');
  assert.equal((await describe(lf,'CONSULT',saly.receipt)).state,'UNDETERMINED');
  assert.equal((await inspect(lf)).state,'NOT_STARTED');
  assert.equal((await inspect(lf,saly.receipt)).state,'BLOCK');
  cases.push({case:'DESCRIPTOR_EXACT_STAGE_AND_UNSUPPORTED',status:'PASS'},{case:'INSPECTION_BEFORE_EFFECT_AND_CROSS_DOMAIN',status:'PASS'});

  const run=(x,over={})=>scalar("SELECT private.lf_sandbox_construction_apply_v2($1,$2,$3,$4,$5,$6,$7) AS value",
    [x.execution,over.receipt??x.receipt,over.request??x.request,over.payload??x.payload,x.execution,over.fence??x.fence,x.execution]);
  await negative('LF_TO_SALY_RECEIPT',()=>run(lf,{receipt:saly.receipt}),/SANDBOX_DISPATCH_DENIED/);
  await negative('SALY_TO_LF_RECEIPT',()=>run(saly,{receipt:lf.receipt}),/SANDBOX_DISPATCH_DENIED/);
  await negative('CROSS_TARGET',()=>run(lf,{request:saly.request}),/SANDBOX_PLAN_OR_PAYLOAD_DENIED/);
  await negative('PAYLOAD_DRIFT',()=>run(lf,{payload:{...lf.payload,production_blocked:false}}),/SANDBOX_ACTOR_OR_PAYLOAD_MISMATCH/);
  await negative('STALE_LEASE',()=>run(lf,{fence:-1}),/SANDBOX_STALE_LEASE/);
  assert.equal(await scalar('SELECT count(*)::int AS value FROM public.lf_sandbox_runs'),0);
  const identityFor=(x,receipt=x.receipt)=>scalar("SELECT private.lf_sandbox_effect_identity_v2($1,$2,$3,$4,$5,$6,$7) AS value",[x.execution,receipt,x.request,x.payload,x.execution,x.fence,x.execution]);
  await negative('PRE_EFFECT_IDENTITY_CROSS_DOMAIN_DENIED',()=>identityFor(lf,saly.receipt),/SANDBOX_DISPATCH_DENIED/);
  for(const x of [lf,saly]){
    const identity=await identityFor(x);
    assert.equal(identity.effect_authority,false);
    assert.equal(identity.execution_id,x.execution);
    assert.equal(identity.dispatch_receipt_id,x.receipt);
    assert.equal(identity.domain_code,x.domain);
    assert.equal(identity.effect_scope,'SANDBOX:'+await digest([x.receipt,identity.plan.target_code,identity.plan.action,identity.plan.row_equals]));
    assert.equal(identity.request_sha256,await digest({plan:identity.plan,payload:x.payload,actor:x.execution,writer_sha256:identity.writer_sha256}));
    assert.equal(identity.dispatch_key,'SANDBOX:'+await digest([x.execution,x.receipt,identity.effect_scope]));
    assert.equal(await scalar("SELECT count(*)::int AS value FROM public.lf_operation_effect_guard WHERE execution_id=$1",[x.execution]),0);
    assert.equal(await scalar("SELECT count(*)::int AS value FROM public.lf_sandbox_runs WHERE run_id=$1",[x.payload.run_id]),0);
    const out=await run(x);
    assert.equal(out.receipt.effect_scope,identity.effect_scope);
    assert.equal(out.receipt.request_sha256,identity.request_sha256);
    assert.equal(out.receipt.writer_sha256,identity.writer_sha256);
    cases.push({case:x.domain+'_PRE_EFFECT_IDENTITY_MATCHES_RECEIPT',status:'PASS'});assert.equal(out.state,'EFFECT_SUCCEEDED');assert.equal(out.receipt.domain_code,x.domain);
    assert.equal(out.receipt.affected_rows,1);assert.equal(out.receipt.production_effect_authorized,false);
    const read=await scalar("SELECT to_jsonb(r) AS value FROM public.lf_sandbox_runs r WHERE run_id=$1",[x.payload.run_id]);
    for(const [k,v] of Object.entries(x.payload))assert.deepEqual(read[k],v);
    assert.equal(out.receipt.row_sha256,await digest(read));
    cases.push({case:x.domain+'_WRITE',status:'PASS',observed:out.receipt});
    const replay=await run(x);assert.equal(replay.state,'REPLAY_SUCCEEDED_EFFECT');assert.deepEqual(replay.receipt,out.receipt);
    cases.push({case:x.domain+'_REPLAY',status:'PASS'});
    const inspected=await inspect(x);assert.equal(inspected.state,'VERIFIED_RUN_RECORD');
    assert.deepEqual(inspected.receipt,out.receipt);assert.equal(inspected.construction_verified,false);
    cases.push({case:x.domain+'_INSPECTION',status:'PASS'});

  }
  assert.equal(await scalar('SELECT count(*)::int AS value FROM public.lf_sandbox_runs'),2);
  assert.equal(await scalar("SELECT count(*)::int AS value FROM public.lf_operation_effect_guard WHERE state='SUCCEEDED'"),2);
  assert.equal(await scalar("SELECT count(*)::int AS value FROM saly.ventas_discovery_runs WHERE run_ref='fixture-existing-sales' AND estado='CERRADO'"),1);
  assert.equal(await scalar('SELECT count(*)::int AS value FROM saly.ventas_discovery_runs'),1);

  // A new artifact kind is a contract value, not a branch in motor code.
  // Creation operations are synthetic authority fixtures; bundle assembly is real.
  await db.exec(`INSERT INTO public.lf_operation_registry(operation_code,version,status,operation_family,lifecycle_state_code)
    VALUES ('CREACION_SKILL_LF','1','PRODUCCION_CONTROLADA_READ_ONLY','GOVERNANCE','OP_OPERATIONAL');`);
  const buildOffer=manifest.compatibility.provided_interfaces.find(x=>x.interface_code==='SANDBOX_ARTIFACT_BUILD_V1');
  assert.equal(buildOffer.contract_sha256,await digest(manifest.contract.artifact_build));
  async function buildSetup(suffix,kind,artifacts,options={}){
    const e='EXEC-ISOLATED-BUILD-'+suffix, operation='CREACION_SKILL_LF', target=options.target??'NEW-'+suffix;
    // Successor derives its full BUILD request in database path order.
    // Pin that exact order, not the original caller's arbitrary array order.
    const ordered=options.pins ? await scalar("SELECT coalesce(jsonb_agg(value ORDER BY value->>'path'),'[]'::jsonb) AS value FROM jsonb_array_elements($1::jsonb)",[JSON.stringify(artifacts)]) : artifacts;
    const req={target_kind:kind,target_code:target,artifacts:ordered};
    const policy={domain_code:'LF',candidate_build_enabled:true,target_kinds:[kind],target_code:target,
      path_prefix:options.prefix??'candidate/'+suffix+'/',max_files:3,max_bytes:10000};
    const contractCode='FIXTURE_BUILD_'+suffix,allowed={artifact_construction:policy,production_allowed:false};
    const contractHash=await digest({operation_code:operation,contract_code:contractCode,allowed});
    await db.query(`INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_sha,status,allowed)
      VALUES($1,$2,$3,'ACTIVE_ENFORCEMENT',$4)`,[operation,contractCode,contractHash,allowed]);
    const pin={scope:'SANDBOX_ONLY',cost_policy:'ZERO_COST_ONLY',executor_mode:'GPT_NATIVE',domain_code:'LF',
      action:'BUILD_CANDIDATE',target_kind:kind,target_code:target,manifest_sha256:revision,
      contract_code:contractCode,contract_sha256:contractHash,policy_sha256:await digest(policy),payload_sha256:await digest(req),...(options.pins??{})};
    const scope={sandbox_construction:pin},plan=await digest({e,scope});
    await db.query(`INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,manifest,lease_fence)
      VALUES($1,$2,'IN_PROGRESS',$3,0)`,[e,operation,{orchestrator_execution_id:orch,capability_code:cap,plan_digest:plan,sandbox_construction:pin,router_fixture:'valid'}]);
    const issued=await scalar("SELECT public.fn_lf_orchestrator_dispatch_receipt_v1($1,$2,$3,$4,$5,$1) AS value",[orch,e,cap,plan,scope]);
    assert.equal(issued.decision,'DISPATCH_RECEIPT_ISSUED');
    const binding=await scalar("SELECT public.fn_lf_capability_bind_from_orchestrator_v1($1,$2,$3,$4,$5,$6) AS value",[e,cap,revision,plan,issued.receipt_id,orch]);
    assert.equal(binding.ready,true);
    return {e,receipt:issued.receipt_id,req};
  }
  const artifact=(path,content)=>({path,content,sha256:sha(content)});
  const build=(x,req=x.req)=>scalar("SELECT private.lf_sandbox_prepare_bundle_v2($1,$2,$3) AS value",[x.e,x.receipt,req]);
  const newCode='NEW_TEST_CAPABILITY';
  const newInterface={interface_code:'LF_TEST_BOOLEAN_VERIFY_V1',contract_sha256:await digest({input:'BOOLEAN',output:'BOOLEAN'})};
  const newSource='export const verify = x => x === true;';
  const newManifest={
    schema_version:'LF_CAPABILITY_MANIFEST_V1',capability_code:newCode,version:'0.1.0',
    contract:{input:'BOOLEAN',output:'BOOLEAN'},delivery:{mode:'ISOLATED_FIXTURE',source_sha256:sha(newSource)},
    installation:{required:false},dependencies:{packages:[]},
    compatibility:{provided_interfaces:[{...newInterface,consumer_scopes:['OPERATION/CREACION_PERFIL_LF']}]},
    migration:{mode:'CANDIDATE_ONLY'},rollback:{mode:'DISCARD_FIXTURE'},usage:{effect:'READ_ONLY'},currentness:{basis:'EXACT_MANIFEST'}
  };
  const capBuild=await buildSetup('capability','CAPABILITY',[artifact('candidate/capability/manifest.json',JSON.stringify(newManifest)),artifact('candidate/capability/implementation.mjs',newSource)]);
  const solutionBuild=await buildSetup('solution','NEW_SOLUTION_KIND',[artifact('candidate/solution/solution.json','{"kind":"document_pipeline","steps":["read","validate","evidence"]}')]);
  for(const x of [capBuild,solutionBuild]){
    const out=await build(x);assert.equal(out.state,'CANDIDATE_PREPARED');
    assert.equal(out.bundle_sha256,await digest(out.bundle));
    assert.equal(out.registered,false);assert.equal(out.publication_authorized,false);
    assert.equal((await build(x,{...x.req,target_code:'UNAUTHORIZED'})).state,'BLOCK');
    cases.push({case:'BUILD_'+x.req.target_kind,status:'PASS',bundle_sha256:out.bundle_sha256});
  }
  const unsafe=await buildSetup('unsafe','CAPABILITY',[artifact('candidate/unsafe/../escape.sql','SELECT 1')]);
  assert.equal((await build(unsafe)).code,'SANDBOX_BUILD_ARTIFACT_DENIED');
  cases.push({case:'BUILD_PATH_ESCAPE_DENIED',status:'PASS'});
  assert.equal(await scalar("SELECT count(*)::int AS value FROM public.lf_capability_registry"),1);


  // Candidate-only successor consumes exact BUILD output and pins the delta.
  const baseOut=await build(capBuild), base=baseOut.bundle, baseHash=baseOut.bundle_sha256;
  const changedArtifact=artifact('candidate/capability/implementation.mjs','export const verify = x => x === true; // revised');
  const changedManifest=artifact('candidate/capability/manifest.json',JSON.stringify({...newManifest,delivery:{...newManifest.delivery,source_sha256:changedArtifact.sha256}}));
  const delta={upserts:[changedArtifact,changedManifest],remove_paths:[]};
  const options={target:base.target_code,prefix:'candidate/capability/',pins:{base_bundle_sha256:baseHash,delta_sha256:await digest(delta)}};
  const next=await buildSetup('successor','CAPABILITY',[changedManifest,changedArtifact],options);
  const successor=(x,prior=base,hash=baseHash,change=delta)=>scalar("SELECT private.lf_sandbox_prepare_successor_v2($1,$2,$3,$4,$5) AS value",[x.e,x.receipt,prior,hash,change]);
  const out=await successor(next);
  assert.equal(out.state,'SUCCESSOR_CANDIDATE_PREPARED',JSON.stringify(out));
  assert.equal(out.successor.bundle_sha256,await digest(out.successor.bundle));
  assert.equal(out.base_bundle_sha256,baseHash);
  assert.equal(out.impact.changed.length,2);assert.equal(out.impact.added.length,0);
  assert.equal(out.lineage_authority_verified,false);assert.equal(out.publication_authorized,false);assert.equal(out.effect_authority,false);
  assert.equal(await digest(base),baseHash);assert.deepEqual(await build(capBuild),baseOut);
  cases.push({case:'UPDATE_EXACT_SUCCESSOR_PRESERVES_BASE',status:'PASS'});
  assert.equal((await successor(next,{...base,domain_code:'SALY'})).code,'SANDBOX_SUCCESSOR_SCOPE_OR_PIN_DENIED');
  assert.equal((await successor(next,base,'0'.repeat(64))).code,'SANDBOX_SUCCESSOR_SCOPE_OR_PIN_DENIED');
  assert.equal((await successor(next,base,baseHash,{upserts:[],remove_paths:[]})).code,'SANDBOX_SUCCESSOR_SCOPE_OR_PIN_DENIED');
  cases.push({case:'UPDATE_TAMPER_AND_UNPINNED_DELTA_DENIED',status:'PASS'});
  async function updateFixture(suffix,change,artifacts,prior=base){
    const hash=await digest(prior);
    return buildSetup(suffix,'CAPABILITY',artifacts,{target:base.target_code,prefix:'candidate/capability/',pins:{base_bundle_sha256:hash,delta_sha256:await digest(change)}});
  }
  const cross={...base,domain_code:'SALY'};
  const crossFixture=await updateFixture('successor-cross',delta,[changedManifest,changedArtifact],cross);
  assert.equal((await successor(crossFixture,cross,await digest(cross),delta)).code,'SANDBOX_SUCCESSOR_SCOPE_OR_PIN_DENIED');
  cases.push({case:'UPDATE_CROSS_DOMAIN_EVEN_PINNED_DENIED',status:'PASS'});
  const conflict={upserts:[changedArtifact],remove_paths:[changedArtifact.path]};
  const conflictFixture=await updateFixture('successor-conflict',conflict,[changedManifest,changedArtifact]);
  assert.equal((await successor(conflictFixture,base,baseHash,conflict)).code,'SANDBOX_SUCCESSOR_DELTA_INVALID');
  const noop={upserts:[],remove_paths:[]},noopFixture=await updateFixture('successor-noop',noop,base.artifacts);
  assert.equal((await successor(noopFixture,base,baseHash,noop)).code,'SANDBOX_SUCCESSOR_NO_CHANGE');
  cases.push({case:'UPDATE_CONFLICT_AND_NOOP_DENIED',status:'PASS'});
  const remove={upserts:[],remove_paths:[base.artifacts[0].path]},remaining=base.artifacts.slice(1);
  const removeFixture=await updateFixture('successor-remove',remove,remaining);
  const reduced=await successor(removeFixture,base,baseHash,remove);
  assert.equal(reduced.state,'SUCCESSOR_CANDIDATE_PREPARED');assert.equal(reduced.impact.removed.length,1);assert.equal(reduced.impact.unchanged.length,1);
  cases.push({case:'UPDATE_REMOVE_AND_UNCHANGED_IMPACT',status:'PASS'});
  const unsafeDelta={upserts:[artifact('candidate/capability/../escape.sql','SELECT 1')],remove_paths:[]};
  const unsafeUpdate=await updateFixture('successor-unsafe',unsafeDelta,[...base.artifacts,...unsafeDelta.upserts]);
  assert.equal((await successor(unsafeUpdate,base,baseHash,unsafeDelta)).code,'SANDBOX_BUILD_ARTIFACT_DENIED');
  cases.push({case:'UPDATE_REUSES_BUILD_PATH_GUARD',status:'PASS'});
  const mismatched=await updateFixture('successor-mismatch',delta,base.artifacts);
  assert.equal((await successor(mismatched)).code,'SANDBOX_BUILD_REQUEST_DENIED');
  cases.push({case:'UPDATE_DERIVED_REQUEST_MUST_MATCH_DISPATCH',status:'PASS'});
  assert.equal(await scalar("SELECT count(*)::int AS value FROM public.lf_capability_registry"),1);
  for(const role of ['anon','authenticated','service_role'])
    assert.equal(await scalar("SELECT has_function_privilege($1,'private.lf_sandbox_prepare_successor_v2(text,uuid,jsonb,text,jsonb)','EXECUTE') AS value",[role]),false);
  cases.push({case:'UPDATE_NO_REGISTRATION_OR_PUBLIC_GRANT',status:'PASS'});


  const restoreBase=out.successor.bundle, restoreBaseHash=out.successor.bundle_sha256;
  const restoreDelta={upserts:base.artifacts,remove_paths:[]};
  const restorePins={base_bundle_sha256:restoreBaseHash,delta_sha256:await digest(restoreDelta),restore_bundle_sha256:baseHash};
  const restoreFixture=await buildSetup('restore','CAPABILITY',base.artifacts,{target:base.target_code,prefix:'candidate/capability/',pins:restorePins});
  const restore=(x,old=base,hash=baseHash)=>scalar("SELECT private.lf_sandbox_prepare_restore_v2($1,$2,$3,$4,$5,$6) AS value",[x.e,x.receipt,restoreBase,restoreBaseHash,old,hash]);
  const restored=await restore(restoreFixture);
  assert.equal(restored.state,'RESTORE_CANDIDATE_PREPARED',JSON.stringify(restored));
  assert.deepEqual(restored.successor.bundle.artifacts,base.artifacts);
  assert.notEqual(restored.successor.bundle_sha256,baseHash);
  assert.equal(restored.persistent_compensation_performed,false);
  assert.equal(restored.lineage_authority_verified,false);
  assert.equal(await digest(restoreBase),restoreBaseHash);assert.equal(await digest(base),baseHash);
  cases.push({case:'REVERT_EXACT_MATERIAL_NEW_CANDIDATE',status:'PASS'});
  assert.equal((await restore(restoreFixture,base,'0'.repeat(64))).code,'SANDBOX_RESTORE_SCOPE_OR_PIN_DENIED');
  assert.equal((await restore(restoreFixture,{...base,domain_code:'SALY'},baseHash)).code,'SANDBOX_RESTORE_SCOPE_OR_PIN_DENIED');
  const wrongDomain={...base,domain_code:'SALY'},wrongDomainHash=await digest(wrongDomain);
  const wrongRestore=await buildSetup('restore-cross','CAPABILITY',base.artifacts,{target:base.target_code,prefix:'candidate/capability/',pins:{...restorePins,restore_bundle_sha256:wrongDomainHash}});
  assert.equal((await restore(wrongRestore,wrongDomain,wrongDomainHash)).code,'SANDBOX_RESTORE_SCOPE_OR_PIN_DENIED');
  cases.push({case:'REVERT_HASH_AND_CROSS_DOMAIN_DENIED',status:'PASS'});
  const badMaterial={...base,byte_count:0},badHash=await digest(badMaterial);
  const badRestore=await buildSetup('restore-bad','CAPABILITY',base.artifacts,{target:base.target_code,prefix:'candidate/capability/',pins:{...restorePins,restore_bundle_sha256:badHash}});
  assert.equal((await restore(badRestore,badMaterial,badHash)).code,'SANDBOX_RESTORE_MATERIAL_INVALID');
  cases.push({case:'REVERT_BAD_MATERIAL_EVEN_PINNED_DENIED',status:'PASS'});
  const close=(x,hash,req=x.req)=>scalar("SELECT private.lf_sandbox_close_material_v2($1,$2,$3,$4) AS value",[x.e,x.receipt,req,hash]);
  for(const [x,hash] of [[capBuild,baseHash],[next,out.successor.bundle_sha256],[restoreFixture,restored.successor.bundle_sha256]]){
    const closed=await close(x,hash);assert.equal(closed.state,'MATERIAL_CLOSED_QUALITY_PENDING',JSON.stringify(closed));
    assert.equal(closed.material_readback.bundle_sha256,hash);
    assert.equal(closed.material_readback_sha256,await digest(closed.material_readback));
    assert.equal(await digest(closed.bundle),hash);
    assert.equal(closed.material_readback.quality_state,'QUALITY_PENDING');
    assert.equal(closed.overall_closed,false);assert.equal(closed.publication_authorized,false);
  }
  cases.push({case:'CLOSE_EXACT_BUILD_UPDATE_REVERT_MATERIAL',status:'PASS'});
  assert.equal((await close(capBuild,'0'.repeat(64))).code,'SANDBOX_CLOSE_MATERIAL_DRIFT');
  assert.equal((await close(capBuild,baseHash,{...capBuild.req,target_code:'UNAUTHORIZED'})).code,'SANDBOX_BUILD_REQUEST_DENIED');
  cases.push({case:'CLOSE_DRIFT_AND_UNAUTHORIZED_REQUEST_DENIED',status:'PASS'});
  for(const role of ['anon','authenticated','service_role'])
    for(const signature of ['private.lf_sandbox_prepare_restore_v2(text,uuid,jsonb,text,jsonb,text)','private.lf_sandbox_close_material_v2(text,uuid,jsonb,text)'])
      assert.equal(await scalar("SELECT has_function_privilege($1,$2,'EXECUTE') AS value",[role,signature]),false);
  assert.equal(await scalar("SELECT count(*)::int AS value FROM public.lf_capability_registry"),1);
  cases.push({case:'REVERT_CLOSE_NO_REGISTRATION_OR_PUBLIC_GRANTS',status:'PASS'});

  // One end-to-end isolated registration proof: consume exact BUILD output,
  // not a second manifest authored at registration. No production authority.
  const bundle=(await build(capBuild)).bundle;
  const producedManifest=JSON.parse(bundle.artifacts.find(a=>a.path.endsWith('/manifest.json')).content);
  const producedSource=bundle.artifacts.find(a=>a.path.endsWith('/implementation.mjs'));
  assert.equal(producedManifest.delivery.source_sha256,sha(producedSource.content));
  assert.equal(producedSource.content,newSource); // fixed, known test code; never arbitrary user source
  await db.query(`INSERT INTO public.lf_capability_registry(capability_code,capability_name,owner_scope,description,created_by_execution_id)
    VALUES($1,$1,'ISOLATED_CI','New capability from exact sandbox bundle',$2)`,[newCode,orch]);
  const newRevision=await scalar(`INSERT INTO public.lf_capability_version_registry
    (capability_code,version,version_major,version_minor,version_patch,release_state,manifest,source_ref,docs_ref,validator_ref,created_by_execution_id)
    VALUES($1,'0.1.0',0,1,0,'RELEASED',$2,$3,$4,'fixture:fixed-boolean-verifier',$5)
    RETURNING manifest_sha256 AS value`,[newCode,producedManifest,'fixture:sha256:'+producedSource.sha256,'fixture:bundle:'+await digest(bundle),orch]);
  assert.equal(newRevision,await digest(producedManifest));
  assert.equal(await scalar("SELECT count(*)::int AS value FROM public.lf_capability_current WHERE capability_code=$1",[newCode]),0);
  cases.push({case:'NEW_CAPABILITY_REGISTERED_FROM_EXACT_BUNDLE_WITHOUT_CURRENT',status:'PASS',revision:newRevision});
  const newCurrent=await scalar("SELECT public.fn_lf_capability_promote_v1($1,'0.1.0',NULL,$2,'ISOLATED_FIXTURE_ONLY') AS value",[newCode,orch]);
  assert.equal(newCurrent.manifest_sha256,newRevision);

  // Reuse the exact official #5691 readback/discovery source and its established
  // fixture. Transfer only observed registry records from the first database.
  // This is a cross-fixture integration, not live catalog registration.
  const observed=(await db.query(`SELECT v.capability_code,v.version,v.manifest_sha256,v.release_state,v.source_ref,v.docs_ref,v.validator_ref,v.manifest
    FROM public.lf_capability_version_registry v JOIN public.lf_capability_current c USING(capability_code,version,manifest_sha256)
    WHERE v.capability_code=$1`,[newCode])).rows[0];
  assert.equal(observed.manifest_sha256,newRevision);
  const readDb=new PGlite({extensions:{pgcrypto}});
  try {
    await readDb.exec(fixture.setup);
    await readDb.exec('CREATE SCHEMA private; CREATE ROLE supabase_read_only_user;');
    await readDb.exec(git('supabase/tests/fixtures/lf_component_readback_transport_fixture_v1.sql'));
    await readDb.exec(`CREATE FUNCTION public.lf_creator_pinned_revision_read_v1(text) RETURNS text LANGUAGE sql STABLE AS $$
      SELECT public.lf_creator_pinned_context_v1($1)->>'revision_sha256' $$`);
    const projectionFiles=await readdir(migrations);
    const projectionFile=projectionFiles.filter(n=>n.endsWith('_lf_component_capability_projection_v1.sql'));
    assert.equal(projectionFile.length,1);
    const projection=source(projectionFile[0]);
    for(const fn of ['private.lf_component_manifest_dependency_refs_v1','private.lf_component_readback_projection_v1'])
      await readDb.exec(ddl(projection,fn));
    await readDb.exec(source('20261210040801_lf_capability_interface_discovery_v1.sql'));
    await readDb.query("INSERT INTO public.lf_capability_registry VALUES($1,'ACTIVE')",[observed.capability_code]);
    await readDb.query("INSERT INTO public.lf_capability_version_registry VALUES($1,$2,$3,$4,$5,$6,$7,$8)",[observed.capability_code,observed.version,observed.manifest_sha256,observed.release_state,observed.source_ref,observed.docs_ref,observed.validator_ref,observed.manifest]);
    const query={schema_version:'LF_CAPABILITY_INTERFACE_QUERY_V1',mode:'CURRENT',execution_id:'FIXTURE-OLD',...newInterface};
    const discover=async q=>(await readDb.query('SELECT private.lf_capability_interface_discovery_v1($1) AS value',[q])).rows[0].value;
    assert.equal((await discover(query)).state,'UNDETERMINED');
    await readDb.query('INSERT INTO public.lf_capability_current VALUES($1,$2,$3)',[observed.capability_code,observed.version,observed.manifest_sha256]);
    const found=await discover(query);
    assert.equal(found.state,'PRESENT',JSON.stringify(found));
    assert.equal(found.records.length,1);
    assert.equal(found.records[0].capability_code,newCode);
    assert.equal(found.records[0].manifest_sha256,newRevision);
    assert.equal((await discover({...query,contract_sha256:'0'.repeat(64)})).state,'UNDETERMINED');
    assert.equal((await discover({...query,execution_id:'MISSING-EXECUTION'})).state,'UNDETERMINED');
    cases.push({case:'NEW_CAPABILITY_DISCOVERED_BY_EXISTING_INTERFACE_SOURCE',status:'PASS',revision:newRevision,interface:newInterface.interface_code});
  } finally { await readDb.close(); }
  // Only the fixed authored verifier is run, with no general code-execution
  // surface. Demonstrate its positive/negative result after registry readback.
  const verifier=await import('data:text/javascript;base64,'+Buffer.from(newSource).toString('base64'));
  assert.equal(verifier.verify(true),true);assert.equal(verifier.verify(false),false);
  cases.push({case:'NEW_FIXED_VERIFIER_EXECUTED_FROM_VERIFIED_SOURCE_FIXTURE',status:'PASS'});
  await db.exec('ROLLBACK');
  assert.equal(await scalar('SELECT count(*)::int AS value FROM public.lf_sandbox_runs'),0);
  assert.equal(await scalar('SELECT count(*)::int AS value FROM public.lf_operation_effect_guard'),0);
  assert.equal(await scalar('SELECT count(*)::int AS value FROM public.lf_capability_current'),0);
  cases.push({case:'ROLLBACK_AND_NO_BUSINESS_EFFECTS',status:'PASS'});
  const evidence={scope:'PG17_ISOLATED',engine,source_sha:execFileSync('git',['rev-parse','HEAD'],{cwd:root,encoding:'utf8'}).trim(),
    adapter_sha256:sha(adapter),candidate_manifest_sha256:revision,installation_sha256:sha(installation),exact_candidate_manifest:true,cases,router_authority:'EXPLICIT_FIXTURE_ONLY',
    lifecycle_descriptor_verified:true,source_only_candidate_build_verified:true,registry_discovery_fixture_verified:true,exact_proposed_contracts:true,contract_authority:'ISOLATED_FIXTURE_ONLY',native_carrier_authorized:false,live_writes:0,production_authority:false,additional_model_calls:0};
  if(report)await writeFile(report,JSON.stringify(evidence,null,2)+'\n');
  console.log(JSON.stringify(evidence));
}finally{await db.close();}
