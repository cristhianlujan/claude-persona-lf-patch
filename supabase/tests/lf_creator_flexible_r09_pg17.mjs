import {testReferenceMaterialization} from './lf_r09_reference_materialization_pg17.mjs';
import assert from 'node:assert/strict';
import {readFile,readdir} from 'node:fs/promises';
import {pathToFileURL} from 'node:url';
import {resolve} from 'node:path';
const {PGlite}=await import(pathToFileURL(resolve(process.argv[2],'index.js')));
const f=JSON.parse(await readFile(new URL('./fixtures/lf_creator_flexible_r09_v1.json',import.meta.url),'utf8'));
const db=new PGlite();
const q=async(s,p=[]) => (await db.query(s,p)).rows;
const v=async(s,p=[]) => (await q(s,p))[0]?.value;
const dir=new URL('../migrations/',import.meta.url);
const load=async(suffix)=>{const files=(await readdir(dir)).filter(x=>x.endsWith(suffix));assert.equal(files.length,1);await db.exec(await readFile(new URL(files[0],dir),'utf8'));};
try {
 assert.match(await v("select current_setting('server_version') value"),/^17\./);
 await db.exec(`
 CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role; CREATE SCHEMA private;
 CREATE TABLE public.lf_router_business_catalog_v1(business_code text primary key,status text);
 CREATE TABLE public.lf_profile_selector_policy_v1(profile_code text primary key,channels text[]);
 CREATE TABLE public.lf_profile_selection_registry_v1(profile_code text primary key,descriptor_status text);
 CREATE TABLE public.lf_skill_catalog_v1(skill_code text primary key,description text,required_operation text,handler_fn text,effect text,input_required text[],status text,opener_fn text,child_caller jsonb,runtime_slug text);
 CREATE TABLE public.lf_skill_selection_registry_v1(skill_code text primary key references public.lf_skill_catalog_v1,descriptor jsonb,source_kind text,source_ref text,source_revision text,descriptor_status text,stale_reason text);
 CREATE TABLE public.lf_skill_selector_policy_v1(profile_code text,skill_code text references public.lf_skill_catalog_v1,channels text[],required_operation text,allowed_effects text[],selection_mode text,enabled boolean,applicability_contract jsonb,policy_evidence_ref text,owner_decision_required boolean,primary key(profile_code,skill_code,required_operation));
 CREATE TABLE public.lf_operation_execution(execution_id text primary key,operation_code text,status text,target_code text,target_type text,target_repo text,target_path text,manifest jsonb,updated_at timestamptz,updated_by_execution_id text);
 -- No stale handoff or loader error is exercised in the valid shortlist case.
 ALTER TABLE public.lf_operation_execution ADD COLUMN created_at timestamptz DEFAULT now();
 CREATE TABLE public.lf_operation_contracts(operation_code text, status text, allowed jsonb);
 CREATE FUNCTION private.lf_existing_profile_read_v1(text,jsonb,jsonb) RETURNS boolean
 LANGUAGE sql STABLE AS $f$ SELECT false $f$;
 CREATE TABLE public.lf_activos(codigo_activo text,tipo_activo text,archived_at timestamptz,metadata jsonb);
 -- Isolated prerequisites only: the bridge, plan and selector are the exact
 -- original/candidate implementations, not mocked. Preexisting clean steps
 -- avoid invoking an unrelated step recorder.
 CREATE FUNCTION public.lf_router_profile_execution_handoff_validate_v1(jsonb,text,text) RETURNS jsonb
 LANGUAGE sql STABLE AS $f$ SELECT '{"valid":true}'::jsonb $f$;
 CREATE FUNCTION public.lf_profile_execution_input_validate_v1(text,text,text,jsonb) RETURNS jsonb
 LANGUAGE sql STABLE AS $f$ SELECT '{"status":"READY","resolved_scope":{"target_type":"FIXTURE"}}'::jsonb $f$;
 CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_id text,status text,evidence_payload jsonb,evidence_ref text);
 CREATE TABLE public.lf_profile_skill_late_receipt_v1(
  parent_execution_id text NOT NULL REFERENCES public.lf_operation_execution(execution_id),
  skill_code text NOT NULL, receipt_kind text NOT NULL CHECK (receipt_kind IN ('DISPATCH','TERMINAL')),
  finding_code text NOT NULL DEFAULT 'SKILL_SELECTION_LATE' CHECK (finding_code='SKILL_SELECTION_LATE'),
  cause text NOT NULL,selection_sha256 text NOT NULL CHECK (selection_sha256 ~ '^[0-9a-f]{64}$'),
  selection_receipt jsonb NOT NULL,invocation_status text NOT NULL,invocation_result jsonb NOT NULL,
  recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),PRIMARY KEY(parent_execution_id,skill_code,receipt_kind));
 ALTER TABLE public.lf_profile_skill_late_receipt_v1 ENABLE ROW LEVEL SECURITY;
 GRANT SELECT ON public.lf_profile_skill_late_receipt_v1 TO service_role;
 CREATE FUNCTION public.lf_profile_execution_plan_v1(text,text,jsonb) RETURNS jsonb LANGUAGE sql STABLE AS $f$
 SELECT jsonb_build_object('operation_code','EJECUCION_PERFIL_LF','steps',(SELECT jsonb_agg(i) FROM generate_series(1,11) i))
 $f$;
 `);
 await db.exec(f.bind+';\n'+f.bridge+';\n'+f.plan+';');
 await load('_lf_creator_flexible_r06_v1.sql');
 await q("INSERT INTO public.lf_profile_selector_policy_v1 VALUES('P_TEST',ARRAY['TEST'])");
 await q("INSERT INTO public.lf_profile_selection_registry_v1 VALUES('P_TEST','CURRENT')");
 const op='EJECUCION_PERFIL_LF', profile='P_TEST', channel='TEST';
 const add=async(code,domain)=>{await q("INSERT INTO public.lf_skill_catalog_v1(skill_code,required_operation,handler_fn,effect,input_required,status) VALUES($1,$2,'fixture','READ_ONLY','{}','READY')",[code,op]);await q("INSERT INTO public.lf_skill_selection_registry_v1(skill_code,descriptor,source_ref,source_revision,descriptor_status) VALUES($1,$2::jsonb,'fixture://descriptor','rev1','CURRENT')",[code,JSON.stringify({schema_version:'LF_SKILL_SELECTION_DESCRIPTOR_V1',domain,tags:['approved']})]);};
 await add('EXPLICIT_A','OTHER');await add('MATCH_A','R09');
 const policy=async(code,contract)=>q("INSERT INTO public.lf_skill_selector_policy_v1 VALUES($1,$2,ARRAY[$3],$4,ARRAY['READ_ONLY'],'SEMANTIC_OPTIONAL',true,$5::jsonb,'fixture',false)",[profile,code,channel,op,JSON.stringify(contract)]);
 await policy('EXPLICIT_A',{selection_scope:'GLOBAL'});
 // Actual bridge regression: two explicit candidates, no subscription policies,
 // a valid native parent and clean pre-40 evidence. Reach the affected selector
 // call and its semantic shortlist return, never an early rejection.
 const bridgeProfile='P_BRIDGE_REGRESSION', bridgeId='run_bridge_regression';
 await q("INSERT INTO public.lf_profile_selector_policy_v1 VALUES($1,ARRAY[$2])",[bridgeProfile,channel]);
 await q("INSERT INTO public.lf_profile_selection_registry_v1 VALUES($1,'CURRENT')",[bridgeProfile]);
 for(const code of ['EXPLICIT_A','MATCH_A']) await q("INSERT INTO public.lf_skill_selector_policy_v1 VALUES($1,$2,ARRAY[$3],$4,ARRAY['READ_ONLY'],'SEMANTIC_OPTIONAL',true,'{\"selection_scope\":\"GLOBAL\"}','fixture',false)",[bridgeProfile,code,channel,op]);
 await q("INSERT INTO public.lf_activos VALUES($1,'PERFIL',NULL,$2::jsonb)",[bridgeProfile,JSON.stringify({profile_slug:'fixture-bridge'})]);
 await q("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,target_repo,target_path,manifest) VALUES($1,$2,'IN_PROGRESS',$3,'PERFIL','fixture/repo','profiles/fixture/SKILL.md',$4::jsonb)",[bridgeId,op,bridgeProfile,JSON.stringify({executor_mode:'GPT_NATIVE',executor_provider:'OPENAI_CHATGPT_NATIVE',router_profile_handoff:{channel,literal_request:'R09 bridge regression'}})]);
 for(const step of ['profile_resolve','profile_source_read']) await q("INSERT INTO public.lf_operation_execution_steps VALUES($1,$2,'STEP_PASS_WITH_EVIDENCE','{}','fixture://step')",[bridgeId,step]);
 const bridge=()=>v("SELECT public.lf_profile_native_bridge_prepare_v1($1,$2,$3,$1) value",[bridgeId,'a'.repeat(40),'sha256:'+'b'.repeat(64)]);
 const beforeBridge=await bridge();
 assert.equal(beforeBridge.status,'SKILL_SELECTION_REQUIRED','must reach the affected native bridge selection path');
 assert.equal(beforeBridge.operation_plan.skill_candidates.length,2);
 assert.equal(await v("SELECT count(*)::int value FROM public.lf_skill_selector_policy_v1 WHERE profile_code=$1 AND right(skill_code,1)='*'",[bridgeProfile]),0);
 assert.equal(beforeBridge.operation_plan.selection_receipt.subscription_observations,undefined);
 await policy('MATCH_*',{subscription:{channels:[channel],allowed_effects:['READ_ONLY'],domains:['R09'],tags:['approved']}});
 const run=async(id)=>q("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,manifest) VALUES($1,$2,'IN_PROGRESS',$3,'PERFIL',$4::jsonb)",[id,op,profile,JSON.stringify({router_profile_handoff:{channel,literal_request:'R09 fixture'}})]);
 await run('run1');
 await q("INSERT INTO public.lf_profile_skill_late_receipt_v1(parent_execution_id,skill_code,receipt_kind,cause,selection_sha256,selection_receipt,invocation_status,invocation_result) VALUES('run1','EXPLICIT_A','TERMINAL','history',repeat('a',64),'{}','COMPLETED','{}')");
 const historical=await q("SELECT * FROM public.lf_profile_skill_late_receipt_v1");
 await load('_lf_creator_flexible_r09_v1.sql');
 const afterBridge=await bridge();
 assert.deepEqual(afterBridge,beforeBridge,'entire bridge output without subscriptions must be identical');
 assert.equal(afterBridge.operation_plan.selection_receipt.subscription_observations,undefined);
 assert.equal(await v("SELECT count(*)::int value FROM public.lf_profile_skill_late_receipt_v1 WHERE parent_execution_id=$1",[bridgeId]),0);
 console.log('R09_BRIDGE_REGRESSION_PASS');
 console.log('R09_PG17_PASS bridge_regression');
 const metric=()=>v("SELECT private.lf_skill_subscription_metrics_v1($1,$2) value",[profile,channel]);
 // Compare timestamps through the same PostgreSQL JSON serialization as the metric, preserving exact precision.
 const rows=async()=> (await q("SELECT to_jsonb(l) AS material FROM public.lf_profile_skill_late_receipt_v1 l WHERE receipt_kind='SUBSCRIPTION_OBSERVED' ORDER BY parent_execution_id")).map(x=>x.material);
 // Effective wildcard through the native bridge. Keep the original no-match regression.
 await q("BEGIN");
 await add('UNIVERSAL_A','CAPABILITY');
 await q("UPDATE public.lf_skill_selection_registry_v1 SET descriptor=jsonb_set(descriptor,'{tags}','[\"UNIVERSAL\"]') WHERE skill_code='UNIVERSAL_A'");
 await q("INSERT INTO public.lf_skill_selector_policy_v1 VALUES($1,'*',ARRAY[$2],$3,ARRAY['READ_ONLY'],'SEMANTIC_OPTIONAL',true,$4::jsonb,'fixture',false)",
   [bridgeProfile,channel,op,JSON.stringify({subscription:{channels:[channel],allowed_effects:['READ_ONLY'],domains:['CAPABILITY'],tags:['UNIVERSAL']}})]);
 const liveMetrics=()=>v("SELECT private.lf_skill_subscription_metrics_v1($1,$2) value",[bridgeProfile,channel]);
 const resolved=await v("SELECT private.skill_resolve_v1($1,$2,'{}'::jsonb) value",[bridgeProfile,channel]);
 assert.equal(resolved.validation_report.verdict,'PASS');
 assert.deepEqual(resolved.skills.filter(x=>x.reason==='SUBSCRIPTION').map(x=>x.skill_code),['UNIVERSAL_A']);
 assert.deepEqual((await liveMetrics()).historical_subscriptions,[]);
 const effective=await bridge();
 assert.equal(effective.status,'SKILL_SELECTION_REQUIRED');
 const obs={profile_code:bridgeProfile,channel,skill_code:'UNIVERSAL_A',reason:'SUBSCRIPTION',policy_skill_code:'*',
   descriptor_version:'LF_SKILL_SELECTION_DESCRIPTOR_V1',descriptor_revision:'rev1',source_ref:'fixture://descriptor'};
 assert.deepEqual(effective.operation_plan.selection_receipt.subscription_observations,[obs]);
 const saved=await rows();
 assert.equal(saved.length,1);
 assert.equal(saved[0].parent_execution_id,bridgeId);
 assert.deepEqual(saved[0].selection_receipt,obs);
 assert.equal(saved[0].invocation_status,'NOT_INVOKED');
 assert.ok(saved[0].recorded_at);
 const readback=await liveMetrics();
 assert.equal(readback.status,'READY');
 assert.equal(readback.effect_authority,false);
 assert.equal(readback.subscription_count,1);
 assert.equal(readback.skills.find(x=>x.skill_code===obs.skill_code).first_seen_at,saved[0].recorded_at);
 assert.deepEqual(readback.historical_subscriptions,[{skill_code:obs.skill_code,first_seen_at:saved[0].recorded_at,
   descriptor_revision:obs.descriptor_revision,descriptor_version:obs.descriptor_version,currently_subscribed:true}]);
 assert.equal((await bridge()).status,'SKILL_SELECTION_REQUIRED');
 assert.deepEqual(await rows(),saved);
 await q("ROLLBACK");
 assert.deepEqual(await rows(),[]);
 assert.equal((await liveMetrics()).subscription_count,0);
 console.log('R09_UNIVERSAL_PASS CAPABILITY UNIVERSAL observed=1 subscribed=1 retry_rows=1 invoked=0 rollback=0');
 const plan=()=>v("SELECT public.lf_profile_execution_plan_for_run_v1('run1',NULL) value");
 const decision={selected_skill_codes:[],reason:'fixture explicit none'};
 const bind=(id)=>v("SELECT public.lf_profile_skill_selection_run_bind_v1($1,$2::jsonb,$1) value",[id,JSON.stringify(decision)]);
 assert.equal((await metric()).visible_count,2);
 assert.equal((await metric()).skills.find(x=>x.skill_code==='MATCH_A').first_seen_at,null);
 const preview=await plan();assert.equal(preview.selection_receipt.subscription_observations.length,1);assert.deepEqual(await rows(),[]);
 assert.equal((await bind('run1')).status,'BOUND');
 const first=(await rows())[0];assert.equal(first.skill_code,'MATCH_A');assert.equal(first.invocation_status,'NOT_INVOKED');
 assert.equal(first.selection_receipt.profile_code,profile);assert.equal(first.selection_receipt.reason,'SUBSCRIPTION');assert.equal(first.selection_receipt.descriptor_revision,'rev1');
 assert.equal(first.selection_receipt.descriptor_version,'LF_SKILL_SELECTION_DESCRIPTOR_V1');assert.ok(first.recorded_at);
 assert.deepEqual(await q("SELECT * FROM public.lf_profile_skill_late_receipt_v1 WHERE receipt_kind='TERMINAL'"),historical);
 console.log('R09_PG17_PASS first_observation');
 assert.equal((await bind('run1')).status,'ALREADY_BOUND');
 assert.equal((await v("SELECT private.lf_skill_subscription_record_v1('run1',$1::jsonb) value",[JSON.stringify(preview.selection_receipt.subscription_observations)])).verdict,'PASS');
 assert.deepEqual(await rows(),[first]);
 await run('run2');assert.equal((await bind('run2')).status,'BOUND');assert.equal((await rows()).length,2);
 assert.equal((await metric()).skills.find(x=>x.skill_code==='MATCH_A').first_seen_at,first.recorded_at);
 console.log('R09_PG17_PASS reselection_idempotent');
 const m=await metric();assert.equal(m.subscription_count,1);assert.equal(m.visible_count,2);assert.equal(m.historical_subscriptions.length,1);
 assert.equal(m.historical_subscriptions[0].currently_subscribed,true);assert.equal(m.effect_authority,false);
 assert.equal(await v("SELECT provolatile='s' value FROM pg_proc WHERE oid='private.lf_skill_subscription_metrics_v1(text,text,jsonb)'::regprocedure"),true);
 assert.equal(await v("SELECT has_function_privilege('anon','private.lf_skill_subscription_metrics_v1(text,text,jsonb)','EXECUTE') value"),false);
 assert.equal(await v("SELECT has_function_privilege('service_role','private.lf_skill_subscription_record_v1(text,jsonb)','EXECUTE') value"),false);
 assert.equal(await v("SELECT strpos(pg_get_functiondef('public.lf_profile_native_bridge_prepare_v1(text,text,text,text)'::regprocedure),'private.lf_skill_subscription_record_v1')>0 value"),true);
 const bad=await v("SELECT private.lf_skill_subscription_record_v1('run1',$1::jsonb) value",[JSON.stringify([{skill_code:'BAD'},{skill_code:'BAD'}])]);
 assert.equal(bad.verdict,'FAIL');assert.ok(bad.failure_count>=5);assert.ok(bad.failures.every(x=>x.action));assert.equal((await rows()).length,2);
 console.log('R09_PG17_PASS metrics_and_all_failures');
 await q("UPDATE public.lf_skill_catalog_v1 SET status='DISABLED' WHERE skill_code='MATCH_A'");
 const retired=await metric();assert.equal(retired.visible_count,1);assert.equal(retired.subscription_count,0);assert.equal(retired.historical_subscriptions[0].currently_subscribed,false);assert.equal(retired.historical_subscriptions[0].first_seen_at,first.recorded_at);
 assert.equal((await rows()).length,2);console.log('R09_PG17_PASS retired_history');
 await testReferenceMaterialization(db,q,v);
} finally {await db.close();}
