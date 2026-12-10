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
        'code',CASE WHEN EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=$1 AND manifest->>'router_fixture'='valid') THEN 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' ELSE 'ISOLATED_ROUTER_FIXTURE_ONLY' END) $router$;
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


  // Only a read-only interface composition check, not qualification, carrier
  // authority, or a repeat of the 39+21 motor/environment cases.
  await db.exec('CREATE ROLE supabase_read_only_user; COMMIT');
  const migrationCode='20261210171000_lf_sandbox_construction_install_safe_v2';
  const installation=source(migrationCode+'.sql');
  const manifest=JSON.parse(git('sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/sandbox_construction_v2_installable.json'));
  const exact='c6c4a478991e064830dc0a80166b42b53c59cbb7dce92115a50808c45749d426';
  assert.equal(sha(installation),manifest.installation.source_sha256);
  assert.equal(await digest(manifest),exact);
  // Technical DDL install fixture only, no carrier decision receipt or effects.
  await db.query(`INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
    VALUES('EXEC-DB-TRAIN-PR5680-20261210171000-R1','ACTUALIZACION_DB_LF','MIGRATION',$1,'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||$1||'.sql','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":"5680","train_run_id":"1","router_fixture":"valid"}')`,[migrationCode]);
  await db.exec(installation);
  // Reuse the canonical projection fixture for unrelated catalog dependencies;
  // retain real registry, dispatch ledger, binding and descriptor functions.
  const projectionFixture=git('supabase/tests/fixtures/lf_component_readback_transport_fixture_v1.sql');
  const projectionSchema=projectionFixture.slice(0,projectionFixture.indexOf('INSERT INTO public.lf_operation_registry'))
    .replace(/CREATE TABLE public\.lf_capability_(?:registry|current|version_registry|binding)\s*\([\s\S]*?\);/g,'')
    .replace(/CREATE TABLE public\.lf_operation_effect_guard\s*\([\s\S]*?\);/g,'');
  await db.exec(projectionSchema);
  await db.exec(`CREATE FUNCTION public.lf_creator_pinned_revision_read_v1(text) RETURNS text LANGUAGE sql STABLE AS $$
    SELECT public.lf_creator_pinned_context_v1($1)->>'revision_sha256' $$`);
  const projection=source('20261209180757_lf_component_capability_projection_v1.sql');
  for(const name of ['private.lf_component_manifest_dependency_refs_v1','private.lf_component_readback_projection_v1'])
    await db.exec(ddl(projection,name));
  await db.exec(source('20261210040801_lf_capability_interface_discovery_v1.sql'));
  const orch='EXEC-ISOLATED-DESCRIPTOR-ORCH',consumer='EXEC-ISOLATED-DESCRIPTOR-CREATOR',cap=manifest.capability_code;
  const offer=manifest.compatibility.provided_interfaces[0];
  assert.equal(offer.interface_code,'SANDBOX_OPERATION_DESCRIPTOR_V1');
  assert.equal(offer.contract_sha256,await digest(manifest.contract.operation_descriptor));
  await db.exec('BEGIN');
  await db.query(`INSERT INTO public.lf_capability_registry(capability_code,capability_name,owner_scope,description,created_by_execution_id)
    VALUES($1,$1,'ISOLATED_CI','Descriptor offer only',$2)`,[cap,orch]);
  const revision=await scalar(`INSERT INTO public.lf_capability_version_registry
    (capability_code,version,version_major,version_minor,version_patch,release_state,manifest,source_ref,docs_ref,validator_ref,created_by_execution_id)
    VALUES($1,'2.0.0',2,0,0,'RELEASED',$2,'fixture:source','fixture:docs','fixture:validator',$3)
    RETURNING manifest_sha256 AS value`,[cap,manifest,orch]);
  assert.equal(revision,exact);
  await db.exec(`INSERT INTO public.lf_operation_registry(operation_code,version,operation_family,lifecycle_state_code)
    VALUES('ORQUESTACION_PIPELINE_LF','1','ORCHESTRATION','OP_OPERATIONAL'),('CREACION_PERFIL_LF','1','CONSTRUCTION','OP_OPERATIONAL'),('OTHER_FIXTURE','1','ANALYSIS','OP_OPERATIONAL')`);
  const pin={manifest_sha256:revision,scope:'SANDBOX_ONLY',interface_code:offer.interface_code,contract_sha256:offer.contract_sha256};
  const scope={sandbox_construction:pin};
  const plan=await digest({execution:consumer,scope});
  await db.query("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,manifest) VALUES($1,'ORQUESTACION_PIPELINE_LF','IN_PROGRESS','{}'),($2,'OTHER_FIXTURE','IN_PROGRESS','{}')",[orch,'EXEC-OTHER-SCOPE']);
  await db.query("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,manifest) VALUES($1,'CREACION_PERFIL_LF','IN_PROGRESS',$2)",[consumer,{orchestrator_execution_id:orch,capability_code:cap,plan_digest:plan,sandbox_construction:pin}]);
  const discover=(over={})=>scalar('SELECT private.lf_capability_interface_discovery_v1($1) AS value',[{schema_version:'LF_CAPABILITY_INTERFACE_QUERY_V1',mode:'CURRENT',execution_id:consumer,interface_code:offer.interface_code,contract_sha256:offer.contract_sha256,...over}]);
  assert.equal((await discover()).code,'INTERFACE_EVIDENCE_MISSING');
  // The CURRENT pointer exists only in the disposable database; this is not
  // a qualification receipt or an instruction to promote in production.
  assert.equal((await scalar("SELECT public.fn_lf_capability_promote_v1($1,'2.0.0',NULL,$2,'ISOLATED_DESCRIPTOR_ONLY') AS value",[cap,orch])).manifest_sha256,revision);
  const current=await discover();
  assert.equal(current.state,'PRESENT',JSON.stringify(current));
  assert.equal(current.context.consumer_scope,'OPERATION/CREACION_PERFIL_LF');
  assert.equal(current.records.length,1);
  assert.equal(current.records[0].manifest_sha256,revision);
  assert.equal(current.records[0].readback.activation.source,'lf_capability_current');
  const issued=await scalar('SELECT public.fn_lf_orchestrator_dispatch_receipt_v1($1,$2,$3,$4,$5,$1) AS value',[orch,consumer,cap,plan,scope]);
  assert.equal(issued.decision,'DISPATCH_RECEIPT_ISSUED');
  const bind=(hash)=>scalar('SELECT public.fn_lf_capability_bind_from_orchestrator_v1($1,$2,$3,$4,$5,$6) AS value',[consumer,cap,hash,plan,issued.receipt_id,orch]);
  const cross=await bind('5381e856889ff3893bad038e2bd7a46c5e8c6299555a000df4874c84868ad2ae');
  assert.equal(cross.ready,false);assert.equal(cross.binding.decision,'BLOCK_CURRENTNESS_MISMATCH');
  const bound=await bind(revision);
  assert.equal(bound.ready,true);assert.equal(bound.entry_guard.decision,'ORCHESTRATOR_ENTRY_ACCEPTED');
  assert.equal(bound.binding.manifest_sha256,revision);
  const pinned=await discover({mode:'PINNED'});
  assert.equal(pinned.state,'PRESENT');assert.equal(pinned.records[0].manifest_sha256,revision);
  assert.equal(pinned.records[0].readback.activation.source,'lf_capability_binding');
  const describe=(execution,receipt,level,code=null)=>scalar('SELECT private.lf_sandbox_operation_descriptor_read_v2($1,$2,$3,$4) AS value',[execution,receipt,level,code]);
  const l0=await describe(consumer,issued.receipt_id,'L0');
  const l1=await describe(consumer,issued.receipt_id,'L1');
  const l2=await describe(consumer,issued.receipt_id,'L2','EXECUTE');
  assert.equal(l0.state,'DECLARED');assert.equal(l0.manifest_sha256,revision);assert.equal(l0.effect_authority,false);
  assert.equal(l1.state,'DECLARED');assert.equal(l1.descriptor.length,13);
  assert.equal(l2.state,'DECLARED');assert.equal(l2.descriptor.availability,'UNAVAILABLE_PENDING_AUTHENTICATED_EFFECT_AUTHORITY');
  assert.equal(l2.effect_authority,false);
  cases.push({test_code:'exact-descriptor-interface',status:'PASS',observed:{discovery:current.state,scope:current.context.consumer_scope,issuer:issued.decision,entry_guard:bound.entry_guard.decision,pinned:pinned.state,descriptor:l0.state,declared_operations:l1.descriptor.length,execute_availability:l2.descriptor.availability,effect_authority:l2.effect_authority}});
  const other=await discover({execution_id:'EXEC-OTHER-SCOPE'});
  const wrong=await discover({contract_sha256:'0'.repeat(64)});
  const deferred=manifest.compatibility.deferred_interfaces[0];
  const noEffect=await discover({interface_code:deferred.interface_code,contract_sha256:deferred.contract_sha256});
  const crossedContext=await describe('EXEC-OTHER-SCOPE',issued.receipt_id,'L0');
  assert.equal(other.code,'INTERFACE_EVIDENCE_MISSING');assert.equal(wrong.code,'INTERFACE_EVIDENCE_MISSING');
  assert.equal(noEffect.code,'INTERFACE_EVIDENCE_MISSING');assert.equal(crossedContext.state,'UNDETERMINED');
  assert.equal(await scalar('SELECT count(*)::int AS value FROM public.lf_sandbox_runs'),0);
  assert.equal(await scalar('SELECT count(*)::int AS value FROM public.lf_operation_effect_guard'),0);
  cases.push({test_code:'crossed-descriptor-interface',status:'PASS',observed:{crossed_manifest:cross.binding.decision,other_scope:other.code,wrong_contract:wrong.code,deferred_interface:noEffect.code,crossed_context:crossedContext.state,reservations:0,writes:0}});
  // Qualification delta: real admission function and exact exported dependency
  // manifests in disposable PG17. Currentness and receiver are fixture inputs,
  // not live authenticated receipts; no effects or operational qualification.
  if (process.argv.includes('--admission-delta')) {
    const dependencies=JSON.parse(git('sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/descriptor_admission_dependencies_v2.json'));
    assert.equal(dependencies.scope,'DISPOSABLE_PG17_EXACT_DEPENDENCY_MANIFESTS');
    await db.exec(ddl(source('20261004150650_t_cons_adm_consumer_admission_v1.sql'),'public.lf_consumer_admission_evaluate_v1'));
    for(const dep of dependencies.records){
      assert.equal(await digest(dep.manifest),dep.manifest_sha256);
      await db.query("INSERT INTO public.lf_capability_registry(capability_code,capability_name,owner_scope,description,created_by_execution_id) VALUES($1,$1,'ISOLATED_CI','Exact dependency fixture',$2)",[dep.capability_code,orch]);
      const stored=await scalar("INSERT INTO public.lf_capability_version_registry(capability_code,version,version_major,version_minor,version_patch,release_state,manifest,source_ref,docs_ref,validator_ref,created_by_execution_id) VALUES($1,$2,1,0,0,'RELEASED',$3,'fixture:source','fixture:docs','fixture:validator',$4) RETURNING manifest_sha256 AS value",[dep.capability_code,dep.version,dep.manifest,orch]);
      assert.equal(stored,dep.manifest_sha256);
      const promoted=await scalar("SELECT public.fn_lf_capability_promote_v1($1,$2,NULL,$3,'ISOLATED_ADMISSION_DEPENDENCY') AS value",[dep.capability_code,dep.version,orch]);
      assert.equal(promoted.manifest_sha256,dep.manifest_sha256);
    }
    const request={consumer_ref:'OPERATION/CREACION_PERFIL_LF',applicability:'APPLICABLE',requiredness:'REQUIRED',capability:{code:cap,version:'2.0.0',manifest_sha256:revision},
      currentness:{schema_version:'LF_CURRENTNESS_AUTHORITY_RECEIPT_V1',authority_layer:'CURRENTNESS_AUTHORITY',decision:'CURRENT',ready:true},
      receiver_status:{state:'PASS',receipt_ref:'fixture:isolated-descriptor-readback:'+await digest(l0)}};
    const admit=req=>scalar('SELECT public.lf_consumer_admission_evaluate_v1($1) AS value',[req]);
    const accepted=await admit(request);
    assert.equal(accepted.code,'CONSUMER_ADMITTED');assert.equal(accepted.capability_manifest_sha256,revision);
    const stale=await admit({...request,capability:{...request.capability,manifest_sha256:'5381e856889ff3893bad038e2bd7a46c5e8c6299555a000df4874c84868ad2ae'}});
    assert.equal(stale.code,'CAPABILITY_VERSION_STALE_OR_INCOMPATIBLE');assert.equal(stale.state,'BLOCK');
    const missing=await admit({...request,receiver_status:{state:'PASS'}});
    assert.equal(missing.code,'RECEIVER_PASS_RECEIPT_REQUIRED');assert.notEqual(missing.state,'PASS');
    const staleCurrentness=await admit({...request,currentness:{...request.currentness,ready:false,decision:'STALE'}});
    assert.equal(staleCurrentness.code,'CURRENTNESS_NOT_CURRENT');assert.equal(staleCurrentness.state,'BLOCK');
    cases.push({test_code:'descriptor-consumer-admitted',status:'PASS',observed:{admission:accepted.code,scope:'OPERATION/CREACION_PERFIL_LF',descriptor:l0.state,receiver_and_currentness:'ISOLATED_FIXTURES',effect_authority:false}});
    cases.push({test_code:'descriptor-admission-rejected',status:'PASS',observed:{crossed_revision:stale.code,missing_receiver:missing.code,stale_currentness:staleCurrentness.code,reservations:await scalar('SELECT count(*)::int AS value FROM public.lf_operation_effect_guard'),writes:await scalar('SELECT count(*)::int AS value FROM public.lf_sandbox_runs')}});
    assert.equal(cases.at(-1).observed.reservations,0);assert.equal(cases.at(-1).observed.writes,0);
  }
  await db.exec('ROLLBACK');
  console.log(JSON.stringify({scope:process.argv.includes('--admission-delta')?'PG17_ISOLATED_DESCRIPTOR_ADMISSION_ONLY':'PG17_ISOLATED_DESCRIPTOR_COMPOSITION_ONLY',source_sha:execFileSync('git',['rev-parse','HEAD'],{cwd:root,encoding:'utf8'}).trim(),subject_code:cap,revision_sha256:revision,contract_sha256:await digest(manifest.contract),server_version:engine,cases,qualification:false,carrier_authorized:false,live_writes:0}));
}finally{await db.close()}
