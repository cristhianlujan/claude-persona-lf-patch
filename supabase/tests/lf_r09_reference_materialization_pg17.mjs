// R09 production-candidate migration replay in the existing disposable PG17 fixture.
// Actual source and provider; synthetic parents and recorder only, never a production receipt.
import assert from 'node:assert/strict';
import {readFile,readdir} from 'node:fs/promises';
import {createHash} from 'node:crypto';
const snap=JSON.parse(await readFile(new URL('./fixtures/lf_r09_reference_materialization_v1.json',import.meta.url),'utf8'));
const skill='TARGETED_EVIDENCE_ACQUISITION', op='EJECUCION_PERFIL_LF', channel='PRODUCTO';
const one=(name,args)=>{const arr=snap.defs.filter(x=>x.proname===name&&(!args||x.args===args));assert.equal(arr.length,1,name);return arr[0].def;};
const patch=(s,from,to)=>{assert.equal(s.split(from).length,2,'exact candidate source boundary');return s.replace(from,to);};
const sqljson=x=>JSON.stringify(x);
export async function testReferenceMaterialization(db,q,v) {
  // Snapshot source integrity, not a claim of production execution.
  for(const x of snap.defs) assert.equal(createHash('sha256').update(x.def).digest('hex'),x.sha256,x.proname);
  await q('BEGIN');
  try {
    await db.exec(`
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE FUNCTION extensions.digest(bytea,text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$SELECT sha256($1)$$;
CREATE TABLE public.lf_capability_current(capability_code text primary key,version text,manifest_sha256 text);
CREATE TABLE public.lf_capability_version_registry(capability_code text,version text,manifest_sha256 text,manifest jsonb,primary key(capability_code,version));
CREATE TABLE public.lf_skill_invocation_v1(created_at timestamptz DEFAULT clock_timestamp(),skill_run_id text primary key,skill_code text,parent_execution_id text,profile_code text,status text,blocking_code text,input_sha256 text,output jsonb,evidence_ref text,child_execution_id text);
CREATE TABLE public.lf_profile_skill_selection_receipt_v1(skill_run_id text primary key,parent_execution_id text,skill_code text,profile_code text,channel text,selection_mode text,selection_evidence jsonb,selection_sha256 text);
CREATE TABLE public.lf_profile_write_authority_v1(profile_code text,operation_code text,status text);
CREATE TABLE public.lf_operation_steps(operation_code text,step_id text,execution_order int,step_order int,required bool,active bool);
CREATE TABLE private.lf_component_aliases_v1(component_type text,component_code text,business text,channel text,handoff_target_type text,alias text);
ALTER TABLE public.lf_operation_execution ADD COLUMN request_sha256 text,ADD COLUMN idempotency_key text,ADD COLUMN created_by_execution_id text;
INSERT INTO public.lf_router_business_catalog_v1 VALUES('LF','ENABLED'),('SALY','ENABLED') ON CONFLICT DO NOTHING;
`);
    // The provider's input accepts optional typed evidence. No typed claim is fabricated;
    // these cases use no current_evidence. The real registry pin is still checked.
    for(const x of snap.cap) {
      await q('INSERT INTO public.lf_capability_current VALUES($1,$2,$3)',[x.capability_code,x.version,x.manifest_sha256]);
      await q('INSERT INTO public.lf_capability_version_registry VALUES($1,$2,$3,$4::jsonb)',[x.capability_code,x.version,x.manifest_sha256,sqljson(x.manifest)]);
    }
    // Replay live implementations, not test doubles for resolver, binder, invoker or planner.
    for(const x of snap.defs) await db.exec(x.def);
    for(const p of snap.profiles) {
      await q('INSERT INTO public.lf_profile_selector_policy_v1 VALUES($1,$2)',[p.profile_code,p.channels]);
      await q('INSERT INTO public.lf_profile_selection_registry_v1 VALUES($1,$2)',[p.profile_code,p.descriptor_status]);
    }
    for(const x of snap.skills) {
      await q('INSERT INTO public.lf_skill_catalog_v1(skill_code,description,required_operation,handler_fn,effect,input_required,status,opener_fn,child_caller,runtime_slug) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9::jsonb,$10)',[x.skill_code,x.description,x.required_operation,x.handler_fn,x.effect,x.input_required,x.status,x.opener_fn,sqljson(x.child_caller),x.runtime_slug]);
      await q('INSERT INTO public.lf_skill_selection_registry_v1 VALUES($1,$2::jsonb,$3,$4,$5,$6,$7)',[x.skill_code,sqljson(x.descriptor),x.source_kind,x.source_ref,x.source_revision,x.descriptor_status,x.stale_reason]);
    }
    for(const p of snap.policies)
      await q('INSERT INTO public.lf_skill_selector_policy_v1 VALUES($1,$2,$3,$4,$5,$6,$7,$8::jsonb,$9,$10)',[p.profile_code,p.skill_code,p.channels,p.required_operation,p.allowed_effects,p.selection_mode,p.enabled,sqljson(p.applicability_contract),p.policy_evidence_ref,p.owner_decision_required]);
    const cap=snap.cap.find(x=>x.capability_code===skill), revision='sha256:'+cap.manifest_sha256;
    const dir=new URL('../migrations/',import.meta.url);
    const files=(await readdir(dir)).filter(x=>x.endsWith('_lf_r09_reference_consumption_v1.sql'));
    assert.equal(files.length,1);
    const source=await readFile(new URL(files[0],dir),'utf8');
    // Keep only the outer transaction wrapper in the test harness for total rollback.
    assert.equal((source.match(/^BEGIN;$/gm)||[]).length,1);
    assert.equal((source.match(/^COMMIT;$/gm)||[]).length,1);
    await db.exec(source.replace(/^BEGIN;$/m,'').replace(/^COMMIT;$/m,''));
    assert.equal(await v("SELECT count(*)::int value FROM public.lf_skill_catalog_v1 WHERE skill_code=$1 AND status='READY' AND effect='READ_ONLY'",[skill]),1);
    assert.equal(await v("SELECT has_function_privilege('service_role','private.lf_r06_bound_subscription_v1(text,text,jsonb)','EXECUTE') value"),false);
    const invoke=(id,input)=>v('SELECT public.lf_profile_skill_invoke_selected_v1($1,$2,$3,$4::jsonb,NULL) value',[id,channel,skill,sqljson(input)]);
    const bind=(id,decision)=>v('SELECT public.lf_profile_skill_selection_run_bind_v1($1,$2::jsonb,$1) value',[id,sqljson(decision)]);
    const metrics=(p)=>v("SELECT private.lf_skill_subscription_metrics_v1($1,$2,'{}'::jsonb) value",[p,channel]);
    const candidates=[{candidate_ref:'expensive',source_ref:'fixture://source/full-audit',covers_reasons:['missing-proof','scope'],available:true,material:true,acquisition_cost_rank:3},{candidate_ref:'minimum',source_ref:'fixture://source/exact-receipt',covers_reasons:['missing-proof'],available:true,material:true,acquisition_cost_rank:1},{candidate_ref:'irrelevant',source_ref:'fixture://source/other',covers_reasons:['unrelated'],available:true,material:true,acquisition_cost_rank:0}];
    const ids=[];
    const entryDecision=p=>({selected_skill_codes:[skill],reason:'Resolve material evidence gap.',evidence_refs:['fixture://'+p+'/gap'],review_mode:'CURRENT_CONTEXT_REVIEW',descriptor_revisions:{[skill]:revision}});
    for(const p of snap.profiles){
      const id='R09-ENTRY-'+p.profile_code;
      ids.push(id);
      await q("INSERT INTO public.lf_activos VALUES($1,'PERFIL',NULL,$2::jsonb)",[p.profile_code,sqljson({profile_slug:p.profile_code.toLowerCase()})]);
      await q("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,target_repo,target_path,manifest) VALUES($1,$2,'IN_PROGRESS',$3,'PERFIL','fixture/repo','profiles/fixture/SKILL.md',$4::jsonb)",[id,op,p.profile_code,sqljson({executor_mode:'GPT_NATIVE',executor_provider:'OPENAI_CHATGPT_NATIVE',router_profile_handoff:{literal_request:'Evidence gap '+p.profile_code,channel,business:'LF'}})]);
      for(const step of ['profile_resolve','profile_source_read']) await q("INSERT INTO public.lf_operation_execution_steps VALUES($1,$2,'STEP_PASS_WITH_EVIDENCE','{}','fixture://step')",[id,step]);
    }
    await db.exec(`
CREATE FUNCTION public.lf_record_profile_execution_step_v1(text,text,text,jsonb,text) RETURNS jsonb
LANGUAGE sql AS $f$ SELECT jsonb_build_object('outcome','FIXTURE_CAPTURE_ONLY','captured_step',$2,'captured_payload',$4) $f$;
`);
    const entry= id=>v("SELECT public.lf_profile_native_bridge_prepare_v1($1,$2,$3,$1) value",[id,'a'.repeat(40),'sha256:'+'b'.repeat(64)]);
    const reconcile=id=>v("SELECT public.lf_profile_skill_reconcile_late_v1($1) value",[id]);
    // A one-candidate subscriber must still request a semantic decision.
    const single='R09-ENTRY-SINGLE', singleProfile='P_R09_ENTRY_SINGLE';
    await q("INSERT INTO public.lf_profile_selector_policy_v1 VALUES($1,ARRAY[$2])",[singleProfile,channel]);
    await q("INSERT INTO public.lf_profile_selection_registry_v1 VALUES($1,'CURRENT')",[singleProfile]);
    await q("INSERT INTO public.lf_skill_selector_policy_v1 SELECT $1,skill_code,channels,required_operation,allowed_effects,selection_mode,enabled,applicability_contract,policy_evidence_ref,owner_decision_required FROM public.lf_skill_selector_policy_v1 WHERE profile_code=$2 AND skill_code='*'",[singleProfile,snap.profiles[0].profile_code]);
    await q("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,manifest) VALUES($1,$2,'IN_PROGRESS',$3,'PERFIL',$4::jsonb)",[single,op,singleProfile,sqljson({router_profile_handoff:{literal_request:'One candidate',channel,business:'LF'}})]);
    const singlePlan=await v("SELECT public.lf_profile_execution_plan_for_run_v1($1,NULL) value",[single]);
    assert.equal(singlePlan.skill_selection_status,'SKILL_SELECTION_PENDING_FINDING');
    assert.equal(singlePlan.skills.length,0);
    assert.equal(singlePlan.skill_candidates.length,1);
    // Exercise the selector and the real plan and bind paths inside an isolated savepoint.
    await q('SAVEPOINT selection_guard');
    const selector = 'public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)';
    const definition = await v('SELECT pg_get_functiondef($1::regprocedure) value',[selector]);
    const originalHash = await v('SELECT md5(prosrc) value FROM pg_proc WHERE oid=$1::regprocedure',[selector]);
    assert.equal(originalHash,'a7f134eb457bef5d526708bcea4b8493');
    const choice = entryDecision(single);
    const {evidence_refs,review_mode,...bare} = choice;
    const invalid = [
      bare, {...bare,evidence_refs}, {...bare,review_mode}, {...choice,review_mode:null},
      {...choice,evidence_refs:null}, {...choice,evidence_refs:{}}, {...choice,evidence_refs:[]}
    ];
    const plan = decision => v('SELECT public.lf_profile_execution_plan_for_run_v1($1,$2::jsonb) value',[single,sqljson(decision)]);
    const snapshot = () => v(`SELECT jsonb_build_object(
      'manifest',manifest,
      'late',(SELECT count(*) FROM public.lf_profile_skill_late_receipt_v1 WHERE parent_execution_id=$1),
      'receipts',(SELECT count(*) FROM public.lf_profile_skill_selection_receipt_v1 WHERE parent_execution_id=$1)
    ) value FROM public.lf_operation_execution WHERE execution_id=$1`,[single]);
    const initial = await snapshot();
    for(const decision of invalid.slice(0,4)) assert.equal((await plan(decision)).status,'READY');
    const oldGuard = "jsonb_typeof(v_refs)<>'array' OR jsonb_array_length(v_refs)=0\n       OR p_decision->>'review_mode'<>'CURRENT_CONTEXT_REVIEW'";
    const newGuard = "CASE WHEN jsonb_typeof(v_refs)='array' THEN jsonb_array_length(v_refs)=0 ELSE true END\n       OR p_decision->>'review_mode' IS DISTINCT FROM 'CURRENT_CONTEXT_REVIEW'";
    const binder = 'public.lf_profile_skill_selection_run_bind_v1(text,jsonb,text)';
    const bindDefinition = await v('SELECT pg_get_functiondef($1::regprocedure) value',[binder]);
    const binderHash = await v('SELECT md5(prosrc) value FROM pg_proc WHERE oid=$1::regprocedure',[binder]);
    assert.equal(binderHash,'5513cbf6d60ea8fe7e4b15b31047eaed');
    const oldReplay = "   IF v_existing=v_decision THEN RETURN jsonb_build_object('status','ALREADY_BOUND',\n     'execution_id',p_execution_id); END IF;\n";
    const newReplay = "   IF v_existing=v_decision AND jsonb_typeof(v_decision->'selected_skill_codes')='array' THEN\n     IF jsonb_array_length(v_decision->'selected_skill_codes')>0 AND\n        (CASE WHEN jsonb_typeof(v_decision->'evidence_refs')='array'\n              THEN jsonb_array_length(v_decision->'evidence_refs')=0 ELSE true END\n          OR v_decision->>'review_mode' IS DISTINCT FROM 'CURRENT_CONTEXT_REVIEW') THEN\n       RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_EVIDENCE_INVALID');\n     END IF;\n   END IF;\n   IF v_existing=v_decision THEN RETURN jsonb_build_object('status','ALREADY_BOUND',\n     'execution_id',p_execution_id); END IF;\n";
    for (const decision of invalid.slice(0,4)) {
      await q('SAVEPOINT prior_decision');
      assert.equal((await bind(single,decision)).status,'BOUND');
      const before = await snapshot();
      assert.deepEqual(before.manifest.skill_selection_decision,decision);
      await db.exec(patch(definition,oldGuard,newGuard));
      assert.equal((await plan(decision)).blocking_code,'SKILL_SELECTION_EVIDENCE_INVALID');
      assert.equal((await bind(single,decision)).status,'ALREADY_BOUND');
      await db.exec(patch(bindDefinition,oldReplay,newReplay));
      const replay = await bind(single,decision);
      assert.equal(replay.status,'BLOCKED');
      assert.equal(replay.blocking_code,'SKILL_SELECTION_EVIDENCE_INVALID');
      assert.deepEqual(await snapshot(),before);
      // A valid replacement cannot silently overwrite a different stored decision.
      assert.equal((await bind(single,choice)).blocking_code,'SKILL_BIND_REPLAY_DIFFERENT_DECISION');
      assert.deepEqual(await snapshot(),before);
      await q('ROLLBACK TO SAVEPOINT prior_decision');
      await q('RELEASE SAVEPOINT prior_decision');
      assert.deepEqual(await snapshot(),initial);
    }
    await db.exec(patch(bindDefinition,oldReplay,newReplay));
    await db.exec(patch(definition,oldGuard,newGuard));
    for(const decision of invalid){
      for(const result of [await plan(decision),await bind(single,decision)]){
        assert.equal(result.status,'BLOCKED');
        assert.equal(result.blocking_code,'SKILL_SELECTION_EVIDENCE_INVALID');
      }
      assert.deepEqual(await snapshot(),initial);
    }
    assert.equal((await plan({selected_skill_codes:[],reason:'No eligible work'})).status,'READY');
    assert.equal((await plan({...choice,descriptor_revisions:{[skill]:'stale'}})).blocking_code,'SKILL_SELECTION_SOURCE_STALE');
    await q('SAVEPOINT explicit_none');
    const none={selected_skill_codes:[],reason:'No eligible work'};
    assert.equal((await bind(single,none)).status,'BOUND');
    assert.equal((await bind(single,none)).status,'ALREADY_BOUND');
    await q('ROLLBACK TO SAVEPOINT explicit_none');
    await q('RELEASE SAVEPOINT explicit_none');
    assert.deepEqual(await snapshot(),initial);
    assert.equal((await bind(single,choice)).status,'BOUND');
    assert.equal((await bind(single,choice)).status,'ALREADY_BOUND');
    assert.equal((await bind(single,bare)).blocking_code,'SKILL_BIND_REPLAY_DIFFERENT_DECISION');
    await q('ROLLBACK TO SAVEPOINT selection_guard');
    await q('RELEASE SAVEPOINT selection_guard');
    assert.equal(await v('SELECT md5(prosrc) value FROM pg_proc WHERE oid=$1::regprocedure',[selector]),originalHash);
    assert.deepEqual(await snapshot(),initial);
    assert.equal(await v('SELECT md5(prosrc) value FROM pg_proc WHERE oid=$1::regprocedure',[binder]),binderHash);
    console.log('R09_REPLACEMENT_GUARD_PG17_PASS blocked=4 unchanged=4');
    console.log('R09_BOUND_REPLAY_PG17_PASS existing=4 blocked=4 unchanged=4 valid=true explicit_none=true rollback=true');
    console.log('R09_SELECTION_GUARD_PG17_PASS baseline=4 rejected=7 plan_bind=true replay=true rollback=true');
    for(const [i,p] of snap.profiles.entries()){
      const id=ids[i];
      const discovered=await entry(id);
      assert.equal(discovered.status,'SKILL_SELECTION_REQUIRED',JSON.stringify(discovered));
      assert.ok(discovered.operation_plan.skill_candidates.some(x=>x.skill_code===skill));
      assert.ok(discovered.operation_plan.selection_receipt.subscription_observations.some(x=>x.skill_code===skill));
      assert.equal(await v("SELECT count(*)::int value FROM public.lf_profile_skill_late_receipt_v1 WHERE parent_execution_id=$1 AND skill_code=$2 AND receipt_kind='SUBSCRIPTION_OBSERVED' AND invocation_status='NOT_INVOKED'",[id,skill]),1);
      assert.equal((await bind(id,entryDecision(id))).status,'BOUND');
      const contract=await v('SELECT public.lf_profile_native_spec_contract_v1($1,$2,$3) value',[p.profile_code,skill,channel]);
      assert.deepEqual(contract.required_input,['execution_id','request']);
      assert.equal(contract.descriptor_revision,revision);
      assert.equal(contract.generic_auto_invoke,false);
      assert.equal(await v('SELECT public.lf_profile_native_spec_contract_v1($1,$2,$3) value',[p.profile_code,skill,'UNAUTHORIZED']),null);
      const deferred=await entry(id);
      assert.equal(deferred.captured_step,'input_validate',JSON.stringify(deferred));
      assert.ok(deferred.captured_payload.skill_execution_receipts.some(x=>x.skill_code===skill&&x.status==='DEFERRED_NATIVE_SPEC_REQUIRED'));
      assert.equal(await v('SELECT count(*)::int value FROM public.lf_skill_invocation_v1 WHERE parent_execution_id=$1',[id]),0);
      // Emulate only the pre-existing recorder boundary in disposable fixture.
      // No claim of production step evidence or real EJECUCION_PERFIL_LF admission.
      await q("INSERT INTO public.lf_operation_execution_steps VALUES($1,'input_validate','STEP_PASS_WITH_EVIDENCE',$2::jsonb,'fixture://captured-step40')",[id,sqljson(deferred.captured_payload)]);
      const waiting=await reconcile(id);
      assert.equal(waiting.status,'READY',JSON.stringify(waiting));
      assert.ok(waiting.findings.some(x=>x.skill_code===skill&&x.finding_code==='SKILL_NATIVE_SPEC_REQUIRED'));
      assert.equal(waiting.receipts.length,0);
      assert.equal(await v('SELECT count(*)::int value FROM public.lf_skill_invocation_v1 WHERE parent_execution_id=$1',[id]),0);
    }
    console.log('R09_ENTRY_DEFERRED_PASS real bridge and late reconciliation; two subscription observations; no pre-input invocation; single candidate requires decision');
    const results=[];
    for(const [i,p] of snap.profiles.entries()){
      const id=ids[i];
      // Different professional decisions: Quality chooses minimal proof; Repair stops
      // when none of the alternatives can affect the unresolved cause.
      const req={consumer_ref:p.profile_code,unresolved_reasons:i===0?['missing-proof','scope']:['causal-gap'],candidates};
      const input={execution_id:id,request:req};
      const got=await invoke(id,input);
      assert.equal(got.status,'COMPLETED',JSON.stringify(got));
      assert.equal(got.output.effect_authority,false);
      assert.equal(got.output.planner_result.effects_executed,false);
      assert.equal(got.output.planner_result.code,i===0?'NEXT_MINIMAL_EVIDENCE_SELECTED':'STOP_NO_DECISION_CHANGING_EVIDENCE');
      if(i===0)assert.equal(got.output.planner_result.next_evidence.candidate_ref,'minimum');
      else assert.equal(got.output.planner_result.automation_options_exhausted,true);
      const receipt=await v('SELECT count(*)::int value FROM public.lf_profile_skill_selection_receipt_v1 WHERE skill_run_id=$1 AND parent_execution_id=$2 AND profile_code=$3',[got.skill_run_id,id,p.profile_code]);
      assert.equal(receipt,1);
      // Negative probes: foreign parent, missing required planner request, invalid input.
      const foreign=await invoke(id,{execution_id:'foreign',request:req});
      assert.equal(foreign.status,'BLOCKED');
      const missing=await invoke(id,{execution_id:id});
      assert.equal(missing.blocking_code,'SKILL_INPUT_INVALID');
      const wrongConsumer=await invoke(id,{execution_id:id,request:{...req,consumer_ref:'foreign'}});
      assert.equal(wrongConsumer.blocking_code,'CAPABILITY_CONSUMER_MISMATCH');
      const repeated=await invoke(id,input);
      assert.equal(repeated.skill_run_id,got.skill_run_id);
      assert.equal(repeated.replay,true);
      const invalid=await invoke(id,{execution_id:id,request:{unresolved_reasons:['missing-proof'],candidates:null}});
      assert.equal(invalid.blocking_code,'CANDIDATES_INVALID_SHAPE');
      const reconciled=await reconcile(id);
      assert.equal(reconciled.status,'READY',JSON.stringify(reconciled));
      assert.ok(reconciled.receipts.some(x=>x.skill_code===skill&&x.skill_run_id===got.skill_run_id));
      assert.ok(!reconciled.findings.some(x=>x.skill_code===skill));
      assert.equal(await v("SELECT count(*)::int value FROM public.lf_operation_execution_steps WHERE execution_id=$1 AND step_id='input_validate'",[id]),1);
      results.push({profile:p.profile_code,profile_source_revision:p.source_revision,fixture_execution:id,skill_run_id:got.skill_run_id,receipt_ref:got.evidence_ref,planner_code:got.output.planner_result.code,selected:got.output.planner_result.next_evidence?.candidate_ref??null,effect_authority:false});
    }

    // Exact migrated reference cannot be invoked once its descriptor is no longer current.
    await q("UPDATE public.lf_skill_selection_registry_v1 SET descriptor_status='STALE_SOURCE_CHANGED' WHERE skill_code=$1",[skill]);
    assert.equal((await invoke(ids[0],{execution_id:ids[0],request:{unresolved_reasons:[],candidates:[]}})).status,'BLOCKED');
    assert.equal(await v("SELECT count(*)::int value FROM public.lf_skill_invocation_v1 WHERE status='COMPLETED'"),2);
    console.log('R09_MATERIALIZATION_REPLAY_PASS '+JSON.stringify({results,fixture_only:true,production_receipts:0}));
  } finally {await q('ROLLBACK');}
  assert.equal(await v("SELECT count(*)::int value FROM public.lf_skill_catalog_v1 WHERE skill_code=$1",[skill]),0);
  console.log('R09_MATERIALIZATION_ROLLBACK_PASS');
}
