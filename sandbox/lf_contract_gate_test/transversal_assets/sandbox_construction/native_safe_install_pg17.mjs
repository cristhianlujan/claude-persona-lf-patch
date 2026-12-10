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

  // Technical installation fixture, never a carrier/effect authority.
  await db.exec('CREATE ROLE supabase_read_only_user; COMMIT');
  const migrationCode='20261210171000_lf_sandbox_construction_install_safe_v2';
  const installation=await readFile(new URL('../../../../supabase/migrations/'+migrationCode+'.sql',import.meta.url),'utf8');
  const manifest=JSON.parse(await readFile(new URL('./sandbox_construction_v2_installable.json',import.meta.url),'utf8'));
  assert.equal(sha(installation),manifest.installation.source_sha256);
  await assert.rejects(db.exec(installation),/SANDBOX_INSTALL_TRAIN_AUTHORITY_REQUIRED/);
  await db.exec('ROLLBACK');
  cases.push({case:'INSTALL_WITHOUT_TRAIN_DENIED',status:'PASS'});
  await db.query(`INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
    VALUES('EXEC-DB-TRAIN-PR5680-20261210171000-R1','ACTUALIZACION_DB_LF','MIGRATION',$1,'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||$1||'.sql','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":"5680","train_run_id":"1","router_fixture":"valid"}')`,[migrationCode]);
  await db.exec(installation);
  cases.push({case:'EXACT_PRIVATE_INSTALL',status:'PASS'});
  for(const signature of ["private.lf_sandbox_construction_plan_v2(text,uuid,jsonb)","private.lf_sandbox_effect_identity_v2(text,uuid,jsonb,jsonb,text,bigint,text)","private.lf_sandbox_run_record_v2(text,jsonb,jsonb)","private.lf_sandbox_construction_apply_v2(text,uuid,jsonb,jsonb,text,bigint,text)","private.lf_sandbox_bound_material_v2(text,uuid)","private.lf_sandbox_operation_describe_v2(text,uuid,text)","private.lf_sandbox_run_inspect_v2(text,uuid)","private.lf_sandbox_prepare_bundle_v2(text,uuid,jsonb)","private.lf_capability_operation_descriptor_project_v1(jsonb,text,text)","private.lf_sandbox_operation_descriptor_read_v2(text,uuid,text,text)","private.lf_sandbox_prepare_successor_v2(text,uuid,jsonb,text,jsonb)","private.lf_sandbox_prepare_restore_v2(text,uuid,jsonb,text,jsonb,text)","private.lf_sandbox_close_material_v2(text,uuid,jsonb,text)"])
    for(const role of ['anon','authenticated','service_role','supabase_read_only_user'])
      assert.equal(await scalar("SELECT has_function_privilege($1,$2,'EXECUTE') AS value",[role,signature]),false);
  cases.push({case:'NO_BROAD_EXECUTE_GRANTS',status:'PASS'});
  const applyDef=await scalar("SELECT pg_get_functiondef('private.lf_sandbox_construction_apply_v2(text,uuid,jsonb,jsonb,text,bigint,text)'::regprocedure) AS value");
  assert.ok(applyDef.indexOf('identity:=private.lf_sandbox_effect_identity_v2')<applyDef.indexOf("RAISE EXCEPTION 'SANDBOX_PRE_RESERVATION_AUTHORITY_NOT_CONNECTED'"));
  assert.ok(applyDef.indexOf("RAISE EXCEPTION 'SANDBOX_PRE_RESERVATION_AUTHORITY_NOT_CONNECTED'")<applyDef.indexOf('reservation:=public.fn_lf_operation_reserve_effect_v1'));
  assert.equal(manifest.compatibility.provided_interfaces.length,1);
  assert.equal(manifest.compatibility.provided_interfaces[0].interface_code,'SANDBOX_OPERATION_DESCRIPTOR_V1');
  assert.equal(manifest.compatibility.provided_interfaces[0].contract_sha256,await digest(manifest.contract.operation_descriptor));
  cases.push({case:'SAFE_DESCRIPTOR_OFFER_ONLY',status:'PASS'});
  const cap='SANDBOX_CONSTRUCTION', orch='EXEC-ISOLATED-SANDBOX-ORCHESTRATOR';
  // A valid isolated dispatch is used ONLY to prove a negative: even with
  // the entire previous mechanical identity valid, no effect is reserved.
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

  const lf=await setup('LF','ANALISIS_RIESGO_CONTENIDO_LF');
  const id=await scalar("SELECT private.lf_sandbox_effect_identity_v2($1,$2,$3,$4,$5,$6,$7) AS value",[lf.execution,lf.receipt,lf.request,lf.payload,lf.execution,lf.fence,lf.execution]);
  assert.match(id.effect_scope,/^SANDBOX:[a-f0-9]{64}$/);
  assert.match(id.request_sha256,/^[a-f0-9]{64}$/);assert.equal(id.effect_authority,false);
  cases.push({case:'TYPED_IDENTITY_NOT_AUTHORITY',status:'PASS'});
  await db.exec('BEGIN');
  await negative('VALID_IDENTITY_WITHOUT_CARRIER_BLOCKS_BEFORE_RESERVE',()=>scalar("SELECT private.lf_sandbox_construction_apply_v2($1,$2,$3,$4,$5,$6,$7) AS value",[lf.execution,lf.receipt,lf.request,lf.payload,lf.execution,lf.fence,lf.execution]),/SANDBOX_PRE_RESERVATION_AUTHORITY_NOT_CONNECTED/);
  assert.equal(await scalar('SELECT count(*)::int AS value FROM public.lf_sandbox_runs'),0);
  assert.equal(await scalar('SELECT count(*)::int AS value FROM public.lf_operation_effect_guard'),0);
  cases.push({case:'ZERO_RESERVATIONS_AND_WRITES',status:'PASS'});
  await db.exec('ROLLBACK');
  const result={scope:'PG17_TECHNICAL_INSTALL_ONLY',source_sha:execFileSync('git',['rev-parse','HEAD'],{cwd:root,encoding:'utf8'}).trim(),manifest_sha256:await digest(manifest),contract_sha256:await digest(manifest.contract),cases,live_writes:0,carrier_authorized:false};
  console.log(JSON.stringify(result));await writeFile(report,JSON.stringify(result,null,2));
}finally{await db.close()}
