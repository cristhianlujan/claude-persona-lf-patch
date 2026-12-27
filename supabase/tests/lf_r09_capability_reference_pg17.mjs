// R09 candidate only: exact source replay in the existing disposable PG17 fixture.
// No migration, grants, provider execution, or production receipt.
import assert from 'node:assert/strict';
import {testC06} from './lf_c06_transversal_candidate.mjs';
import {readFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';
const snap=JSON.parse(await readFile(new URL('./fixtures/lf_r09_capability_reference_v1.json',import.meta.url),'utf8'));
const skill='TARGETED_EVIDENCE_ACQUISITION', op='EJECUCION_PERFIL_LF', channel='PRODUCTO';
const one=(name,args)=>{const arr=snap.defs.filter(x=>x.proname===name&&(!args||x.args===args));assert.equal(arr.length,1,name);return arr[0].def;};
const patch=(s,from,to)=>{assert.equal(s.split(from).length,2,'exact candidate source boundary');return s.replace(from,to);};
const sqljson=x=>JSON.stringify(x);
export async function testCapabilityReference(db,q,v) {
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
    const descriptor={schema_version:'LF_SKILL_SELECTION_DESCRIPTOR_V1',domain:'CAPABILITY',tags:['UNIVERSAL'],description:'Choose only material evidence which can change the pending decision; stop when exhausted.',selection_evidence:[{kind:'PURPOSE',value:'Domain-agnostic deterministic read-only planner',source_section:'contract'},{kind:'BOUNDARY',value:'Requires unresolved reasons and available candidates; does not fetch, approve, or execute effects',source_section:'contract'}],capability_reference:skill+'@1',capability_manifest_sha256:cap.manifest_sha256};
    // A sandbox registration links to the existing provider, not another planner.
    await q('INSERT INTO public.lf_skill_catalog_v1(skill_code,description,required_operation,handler_fn,effect,input_required,status) VALUES($1,$2,$3,$4,$5,$6,$7)',[skill,descriptor.description,op,'lf_skill_h_targeted_evidence_reference_candidate','READ_ONLY',['execution_id'],'READY']);
    await q('INSERT INTO public.lf_skill_selection_registry_v1 VALUES($1,$2::jsonb,$3,$4,$5,$6,NULL)',[skill,sqljson(descriptor),'CAPABILITY_REFERENCE','supabase://public.lf_targeted_evidence_acquisition_plan_v1',revision,'CURRENT']);
    // Adapter only normalizes transport and checks the exact pinned current capability;
    // domain decisions and minimum-cost selection remain in the existing function.
    await db.exec(`
CREATE FUNCTION public.lf_skill_h_targeted_evidence_reference_candidate(p_input jsonb) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path TO pg_catalog,public,private AS $f$
DECLARE result jsonb; ref text; expected text; actual text; consumer text;
BEGIN
 SELECT d.descriptor->>'capability_manifest_sha256',d.descriptor->>'capability_reference'
 INTO expected,ref FROM public.lf_skill_selection_registry_v1 d WHERE d.skill_code='TARGETED_EVIDENCE_ACQUISITION' AND d.descriptor_status='CURRENT';
 SELECT c.manifest_sha256 INTO actual FROM public.lf_capability_current c JOIN public.lf_capability_version_registry r USING(capability_code,version,manifest_sha256)
 WHERE c.capability_code='TARGETED_EVIDENCE_ACQUISITION' AND split_part(c.version,'.',1)='1';
 IF ref IS DISTINCT FROM 'TARGETED_EVIDENCE_ACQUISITION@1' OR expected IS NULL OR actual IS DISTINCT FROM expected THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','CAPABILITY_REFERENCE_PIN_MISMATCH'); END IF;
 IF jsonb_typeof(p_input->'request') IS DISTINCT FROM 'object' THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','CAPABILITY_REQUEST_REQUIRED'); END IF;
 SELECT e.target_code INTO consumer FROM public.lf_operation_execution e WHERE e.execution_id=p_input->>'execution_id' AND e.status='IN_PROGRESS' AND e.operation_code='EJECUCION_PERFIL_LF';
 IF consumer IS NULL OR (p_input#>>'{request,consumer_ref}' IS NOT NULL AND p_input#>>'{request,consumer_ref}' IS DISTINCT FROM consumer) THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','CAPABILITY_CONSUMER_MISMATCH'); END IF;
 result:=public.lf_targeted_evidence_acquisition_plan_v1((p_input->'request')||jsonb_build_object('consumer_ref',consumer));
 IF result->'effects_executed' IS DISTINCT FROM 'false'::jsonb OR
    ((result->>'state'='CONTINUE' AND result->>'code'='NEXT_MINIMAL_EVIDENCE_SELECTED') OR
     (result->>'state'='STOP' AND result->>'code' IN ('STOP_DECISION_RESOLVED','STOP_NO_DECISION_CHANGING_EVIDENCE'))) IS NOT TRUE THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code',coalesce(result->>'code','CAPABILITY_INVALID_RESULT'),'planner_result',result); END IF;
 RETURN jsonb_build_object('status','COMPLETED','planner_result',result,'capability_reference',ref,'manifest_sha256',actual,'effect_authority',false);
END $f$;
REVOKE ALL ON FUNCTION public.lf_skill_h_targeted_evidence_reference_candidate(jsonb) FROM PUBLIC,anon,authenticated,service_role;
`);
    const invoke=(id,input)=>v('SELECT public.lf_profile_skill_invoke_selected_v1($1,$2,$3,$4::jsonb,NULL) value',[id,channel,skill,sqljson(input)]);
    const bind=(id,decision)=>v('SELECT public.lf_profile_skill_selection_run_bind_v1($1,$2::jsonb,$1) value',[id,sqljson(decision)]);
    const metrics=(p)=>v("SELECT private.lf_skill_subscription_metrics_v1($1,$2,'{}'::jsonb) value",[p,channel]);
    const candidates=[{candidate_ref:'expensive',source_ref:'fixture://source/full-audit',covers_reasons:['missing-proof','scope'],available:true,material:true,acquisition_cost_rank:3},{candidate_ref:'minimum',source_ref:'fixture://source/exact-receipt',covers_reasons:['missing-proof'],available:true,material:true,acquisition_cost_rank:1},{candidate_ref:'irrelevant',source_ref:'fixture://source/other',covers_reasons:['unrelated'],available:true,material:true,acquisition_cost_rank:0}];
    const ids=[];
    await q('SAVEPOINT reference_baseline');
    // Explicit selection is mandatory for a newly subscribed capability here. No auto dispatch.
    for(const [i,p] of snap.profiles.entries()){
      const id='R09-ISOLATED-'+i, request='Sandbox qualification: '+p.profile_code+' evidence gap';
      ids.push(id);
      await q("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,manifest) VALUES($1,$2,'IN_PROGRESS',$3,'PERFIL',$4::jsonb)",[id,op,p.profile_code,sqljson({router_profile_handoff:{literal_request:request,channel,business:'LF'}})]);
      const d={selected_skill_codes:[skill],reason:'Need to select next material evidence, not assume the missing proof.',evidence_refs:['fixture://'+id+'/gap'],review_mode:'CURRENT_CONTEXT_REVIEW',descriptor_revisions:{[skill]:revision}};
      const plan=await v('SELECT public.lf_profile_execution_plan_for_run_v1($1,$2::jsonb) value',[id,sqljson(d)]);
      assert.equal(plan.status,'READY',JSON.stringify(plan));
      assert.ok(plan.selection_receipt.subscription_observations.some(x=>x.skill_code===skill&&x.reason==='SUBSCRIPTION'));
      assert.equal((await bind(id,d)).status,'BOUND');
      assert.ok((await metrics(p.profile_code)).skills.some(x=>x.skill_code===skill&&x.first_seen_at));
      // Reproduce actual production incompatibility before candidate delta.
      const input={execution_id:id,request:{consumer_ref:p.profile_code,unresolved_reasons:['missing-proof','scope'],candidates}};
      const blocked=await invoke(id,input);
      assert.equal(blocked.blocking_code,'SKILL_APPLICABILITY_POLICY_NOT_FOUND',JSON.stringify(blocked));
    }
    console.log('R09_REFERENCE_BASELINE_BLOCK PASS two profiles, exact policy gate');
    await q('ROLLBACK TO SAVEPOINT reference_baseline');
    ids.length=0;
    // Describe the actual producer input before testing discovery; no dummy request.
    const nativeSpec={next_action:'PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT',request_schema:'LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1',required_input:['execution_id','request'],preparation_owner:'SELECTED_NATIVE_PROFILE',generic_auto_invoke:false};
    await q("UPDATE public.lf_skill_catalog_v1 SET input_required=ARRAY['execution_id','request'] WHERE skill_code=$1",[skill]);
    await q("UPDATE public.lf_skill_selection_registry_v1 SET descriptor=descriptor||jsonb_build_object('native_spec_preparation',$2::jsonb) WHERE skill_code=$1",[skill,sqljson(nativeSpec)]);
    // The old selector cannot select the real input contract from initial context.
    const entryDecision=p=>({selected_skill_codes:[skill],reason:'Resolve material evidence gap.',evidence_refs:['fixture://'+p+'/gap'],review_mode:'CURRENT_CONTEXT_REVIEW',descriptor_revisions:{[skill]:revision}});
    for(const p of snap.profiles){
      const id='R09-ENTRY-'+p.profile_code;
      ids.push(id);
      await q("INSERT INTO public.lf_activos VALUES($1,'PERFIL',NULL,$2::jsonb)",[p.profile_code,sqljson({profile_slug:p.profile_code.toLowerCase()})]);
      await q("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,target_repo,target_path,manifest) VALUES($1,$2,'IN_PROGRESS',$3,'PERFIL','fixture/repo','profiles/fixture/SKILL.md',$4::jsonb)",[id,op,p.profile_code,sqljson({executor_mode:'GPT_NATIVE',executor_provider:'OPENAI_CHATGPT_NATIVE',router_profile_handoff:{literal_request:'Evidence gap '+p.profile_code,channel,business:'LF'}})]);
      for(const step of ['profile_resolve','profile_source_read']) await q("INSERT INTO public.lf_operation_execution_steps VALUES($1,$2,'STEP_PASS_WITH_EVIDENCE','{}','fixture://step')",[id,step]);
      const old=await v('SELECT public.lf_profile_execution_plan_for_run_v1($1,$2::jsonb) value',[id,sqljson(entryDecision(id))]);
      assert.equal(old.blocking_code,'SKILL_SELECTION_NOT_IN_ELIGIBLE_INPUT_CANDIDATES',JSON.stringify(old));
      assert.equal(await v('SELECT public.lf_profile_native_spec_contract_v1($1,$2,$3) value',[p.profile_code,skill,channel]),null);
    }
    console.log('R09_ENTRY_BASELINE_BLOCK PASS real required request unavailable at discovery, native spec exact-only');
    // Candidate compatibility: reuse canonical R06 resolution and require the same
    // explicit, bound, descriptor-pinned decision. An exact policy continues to win.
    await db.exec(`
CREATE FUNCTION private.lf_r06_bound_subscription_candidate(p_id text,p_skill text,p_input jsonb) RETURNS jsonb
LANGUAGE sql STABLE SET search_path TO pg_catalog,public,private AS $f$
 SELECT s->'applicability_contract'
 FROM public.lf_operation_execution e
 CROSS JOIN LATERAL jsonb_array_elements(private.skill_resolve_v1(e.target_code,e.manifest#>>'{router_profile_handoff,channel}',jsonb_build_object('input',jsonb_build_object('execution_id',e.execution_id),'request_text',e.manifest#>>'{router_profile_handoff,literal_request}'))->'skills') s
 JOIN public.lf_skill_catalog_v1 c ON c.skill_code=s->>'skill_code'
 WHERE e.execution_id=p_id AND e.status='IN_PROGRESS' AND e.operation_code='EJECUCION_PERFIL_LF'
 AND e.target_type='PERFIL' AND p_input->>'execution_id'=p_id AND s->>'skill_code'=p_skill
 AND s->>'reason'='SUBSCRIPTION' AND s->>'effect'='READ_ONLY' AND s->>'required_operation'=e.operation_code
 AND c.opener_fn IS NULL AND c.child_caller IS NULL AND c.runtime_slug IS NULL
 AND s->'owner_decision_required'='false'::jsonb
 AND (e.manifest#>'{skill_selection_decision,selected_skill_codes}') ? p_skill
 AND e.manifest#>>'{skill_selection_decision,review_mode}'='CURRENT_CONTEXT_REVIEW'
 AND e.manifest#>>ARRAY['skill_selection_decision','descriptor_revisions',p_skill]=s->>'source_revision'
 AND NOT EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 p WHERE p.profile_code=e.target_code AND p.skill_code=p_skill)
$f$;
REVOKE ALL ON FUNCTION private.lf_r06_bound_subscription_candidate(text,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
`);
    const selected=patch(one('lf_profile_skill_invoke_selected_v1')," IF v_app_contract IS NULL THEN\n   RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_APPLICABILITY_POLICY_NOT_FOUND');"," IF v_app_contract IS NULL THEN\n   v_app_contract:=private.lf_r06_bound_subscription_candidate(p_execution_id,p_skill_code,p_input);\n END IF;\n IF v_app_contract IS NULL THEN\n   RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_APPLICABILITY_POLICY_NOT_FOUND');");
    const lower=patch(one('lf_skill_invoke_v1'),"    ) then v_code:='SKILL_BUSINESS_POLICY_NOT_AUTHORIZED';","      or private.lf_r06_bound_subscription_candidate(p_execution_id,p_skill,p_input) IS NOT NULL\n    ) then v_code:='SKILL_BUSINESS_POLICY_NOT_AUTHORIZED';");
    await db.exec(selected);await db.exec(lower);

    // Exact native-spec route is preserved. The fallback is metadata from the
    // same resolved R06 subscription, never a new per-profile policy or grant.
    const specOriginal=one('lf_profile_native_spec_contract_v1');
    const specBody=specOriginal.slice(specOriginal.indexOf(' SELECT p.applicability_contract'),specOriginal.lastIndexOf('$function$')).trim();
    const spec=patch(specOriginal,specBody,`SELECT coalesce((${specBody}),(
      SELECT s#>'{descriptor,native_spec_preparation}'||jsonb_build_object('descriptor_revision',s->>'source_revision','source_ref',s->>'source_ref')
      FROM jsonb_array_elements(private.skill_resolve_v1(p_profile,p_channel,'{}'::jsonb)->'skills') s
      JOIN public.lf_skill_catalog_v1 c ON c.skill_code=s->>'skill_code'
      WHERE s->>'skill_code'=p_skill AND s->>'reason'='SUBSCRIPTION'
      AND s->>'selection_mode'='SEMANTIC_OPTIONAL' AND s->>'effect'='READ_ONLY'
      AND s->>'required_operation'='EJECUCION_PERFIL_LF'
      AND s->'owner_decision_required'='false'::jsonb
      AND c.opener_fn IS NULL AND c.child_caller IS NULL AND c.runtime_slug IS NULL
      AND jsonb_typeof(s#>'{descriptor,native_spec_preparation}')='object'
      AND s#>'{descriptor,native_spec_preparation,generic_auto_invoke}'='false'::jsonb
      AND s#>>'{descriptor,native_spec_preparation,preparation_owner}'='SELECTED_NATIVE_PROFILE'
      AND s#>>'{descriptor,native_spec_preparation,request_schema}'='LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1'
      AND s#>>'{descriptor,native_spec_preparation,next_action}'='PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT'
      AND s#>'{descriptor,native_spec_preparation,required_input}'=to_jsonb(c.input_required)
      AND 'execution_id'=ANY(c.input_required)
      AND NOT EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 p WHERE p.profile_code=p_profile AND p.skill_code=p_skill)
    ))`);
    await db.exec(spec);
    let prepare=patch(one('lf_profile_skill_selection_prepare_context_v1'),"IF jsonb_array_length(v_candidates)=1 AND v_candidates->0->>'effect'='READ_ONLY' THEN", "IF jsonb_array_length(v_candidates)=1 AND v_candidates->0->>'effect'='READ_ONLY' AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_resolution->'skills') s WHERE s->>'reason'='SUBSCRIPTION' AND s->>'skill_code'=v_candidates->0->>'skill_code') THEN");
    prepare=patch(prepare,"OR (jsonb_typeof(v_input->f)='string' AND btrim(v_input->>f)=''))\n   THEN v_unavailable",`OR (jsonb_typeof(v_input->f)='string' AND btrim(v_input->>f)=''))
   AND NOT (nullif(v_input->>'execution_id','') IS NOT NULL
      AND EXISTS(SELECT 1 FROM jsonb_array_elements(v_resolution->'skills') s
        WHERE s->>'skill_code'=r.skill_code AND s->>'reason'='SUBSCRIPTION')
      AND public.lf_profile_native_spec_contract_v1(p_profile_code,r.skill_code,p_channel) IS NOT NULL)
   THEN v_unavailable`);
    prepare=patch(prepare,"CASE WHEN jsonb_array_length(v_candidates)>1 AND p_decision IS NULL",`CASE WHEN p_decision IS NULL AND (jsonb_array_length(v_candidates)>1 OR
       EXISTS(SELECT 1 FROM jsonb_array_elements(v_candidates) c JOIN jsonb_array_elements(v_resolution->'skills') s
         ON s->>'skill_code'=c->>'skill_code' WHERE s->>'reason'='SUBSCRIPTION'))`);
    await db.exec(prepare);
    // Capture the real bridge's input_validate payload without claiming the
    // production recorder ran. Earlier handoff/source steps are fixture-only.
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

    // Three ordered isolated runs: discover/repair, reuse, reject drift.
    // D07's existing receipt projection and EKB lookup are exact live SQL.
    // The surrounding owner order, EKB candidate data and component registry are
    // fixture material; no production admission, qualification or EKB writer.
    await q('SAVEPOINT incremental_pilot');
    try {
      await db.exec(`
CREATE TABLE private.lf_execution_transition_receipts_v1(execution_id text,step_id text,stage text,event text,decision text,codes jsonb,stage_context_state text,stage_context_sha256 text,structural_receipt_sha256 text,normative_status text,normative_reason text,normative_calculation_digest text,occurrence jsonb,receipt_sha256 text,decision_material jsonb);
CREATE TABLE public.lf_error_knowledge(codigo text,patron text,estado text,source_ref text,root_cause_family text,causa_raiz text,prevencion text,validacion text);
CREATE TABLE private.lf_component_revisions_v1(component_type text,component_code text,contract jsonb,implementation jsonb,contract_sha256 text,revision_sha256 text,primary key(component_type,component_code,revision_sha256));
-- Fixture-only dispatch port; the SKILL contract resolver and compatibility SQL below are exact.
CREATE FUNCTION private.lf_component_contract_v1(text,text) RETURNS jsonb LANGUAGE plpgsql STABLE AS $f$
BEGIN IF $1='SKILL' THEN RETURN private.lf_skill_component_contract_v1($2); END IF; RETURN NULL; END $f$;
`);
      for(const x of snap.incremental_defs){
        assert.equal(createHash('sha256').update(x.def).digest('hex'),x.sha256,x.proname);
        await db.exec(x.def);
      }
      const sha=x=>v('SELECT private.lf_sha256_jsonb_v1($1::jsonb) value',[sqljson(x)]);
      const contractOf=code=>v("SELECT private.lf_skill_component_material_v1($1) value",[code]);
      const archive=async code=>{
        const material=await contractOf(code), digest=await sha(material);
        await q("INSERT INTO private.lf_component_revisions_v1 VALUES('SKILL',$1,$2::jsonb,$3::jsonb,$4,$5)",
          [code,sqljson(material.contract),sqljson(material.implementation),await sha(material.contract),digest]);
        return {code,digest,material};
      };
      const compatible=pin=>v("SELECT private.lf_component_compatibility_v1('SKILL',$1,$2) value",[pin.code,pin.digest]);
      const recipe=(code,from)=>v("SELECT private.lf_d07_ekb_recipe_v1(jsonb_build_array($1::text),NULL,$2) value",[code,from]);
      const prepareParent=async(id,p)=>{
        await q("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,target_repo,target_path,manifest) VALUES($1,$2,'IN_PROGRESS',$3,'PERFIL','fixture/repo','profiles/fixture/SKILL.md',$4::jsonb)",[id,op,p.profile_code,sqljson({executor_mode:'GPT_NATIVE',executor_provider:'OPENAI_CHATGPT_NATIVE',router_profile_handoff:{literal_request:'Incremental homologation evidence gap',channel,business:'LF'}})]);
        for(const step of ['profile_resolve','profile_source_read']) await q("INSERT INTO public.lf_operation_execution_steps VALUES($1,$2,'STEP_PASS_WITH_EVIDENCE','{}','fixture://step')",[id,step]);
      };
      const selectParent=async id=>{
        const discovered=await entry(id);
        assert.equal(discovered.status,'SKILL_SELECTION_REQUIRED');
        assert.ok(discovered.operation_plan.skill_candidates.some(x=>x.skill_code===skill));
        assert.equal((await bind(id,entryDecision(id))).status,'BOUND');
        const deferred=await entry(id);
        assert.equal(deferred.captured_step,'input_validate');
        assert.ok(deferred.captured_payload.skill_execution_receipts.some(x=>x.skill_code===skill&&x.status==='DEFERRED_NATIVE_SPEC_REQUIRED'));
        await q("INSERT INTO public.lf_operation_execution_steps VALUES($1,'input_validate','STEP_PASS_WITH_EVIDENCE',$2::jsonb,'fixture://captured-step40')",[id,sqljson(deferred.captured_payload)]);
      };
      const projection=(id,decision,material,order)=>v("SELECT private.lf_d07_recorded_step_append_v1(jsonb_populate_record(NULL::private.lf_execution_transition_receipts_v1,$1::jsonb),$2::jsonb) value",
        [sqljson({execution_id:id,step_id:'execute_profile',decision,decision_material:material}),sqljson(order)]);
      const p=snap.profiles[0], a='R09-INCREMENTAL-A', b='R09-INCREMENTAL-B', c='R09-INCREMENTAL-C';
      const req={consumer_ref:p.profile_code,unresolved_reasons:['missing-proof','scope'],candidates};
      const error='SKILL_INPUT_INVALID', startA=performance.now();
      await prepareParent(a,p);await selectParent(a);
      const failed=await invoke(a,{execution_id:a});
      assert.equal(failed.blocking_code,error);
      const failedHash=await sha(failed);
      assert.equal((await recipe(error,failedHash)).status,'NO_MATCH');
      // The learning candidate is derived from the observed failure and real native spec.
      // The EKB writer needs independent effect authority, so only its existing table
      // shape is seeded in the rollback-only database; never call a privileged writer.
      const specA=await v('SELECT public.lf_profile_native_spec_contract_v1($1,$2,$3) value',[p.profile_code,skill,channel]);
      assert.deepEqual(specA.required_input,['execution_id','request']);
      await q("INSERT INTO public.lf_error_knowledge VALUES($1,$2,'ACTIVO',$3,'R5_EROSION_PROCESO',$4,$5,$6)",
        ['R09-INCREMENTAL-INPUT-CANDIDATE',error,'fixture://'+a+'/'+failedHash,
         'Selected capability requires input produced after discovery; request omitted at invocation.',
         'Prepare declared request at the pending native step; invoke only with same parent and current descriptor.',
         'Check catalog/spec required input, same-parent completed skill receipt and late reconciliation.']);
      await q("INSERT INTO public.lf_operation_execution_steps VALUES($1,'execute_profile','FIXTURE_BLOCK',$2::jsonb,'fixture://observed-invoker-failure')",[a,sqljson(failed)]);
      const order=await projection(a,'BLOCK',{observed:failed}, {state:'OFFERED',recorded_error:error,action:'Prepare declared input',effect_authority:false});
      assert.equal(order.order.ekb.repair.code,'R09-INCREMENTAL-INPUT-CANDIDATE');
      assert.equal(order.order.ekb.repair.from_sha,failedHash);
      const good=await invoke(a,{execution_id:a,request:req});
      assert.equal(good.status,'COMPLETED');
      assert.equal(good.output.effect_authority,false);
      assert.ok((await reconcile(a)).receipts.some(x=>x.skill_run_id===good.skill_run_id));
      const goodHash=await sha(good);
      await q("UPDATE public.lf_operation_execution_steps SET status='FIXTURE_REVALIDATED',evidence_payload=$2::jsonb WHERE execution_id=$1 AND step_id='execute_profile'",[a,sqljson(good)]);
      const recovered=await projection(a,'ALLOW',{observed:good}, {...order.order,state:'STEP_REVALIDATED',revalidated_evidence_sha256:goodHash});
      assert.equal(recovered.order.ekb_used.observed_delta_ref,failedHash+'...'+goodHash);
      assert.equal(await v("SELECT count(*)::int value FROM private.lf_execution_transition_receipts_v1 WHERE execution_id=$1 AND receipt_sha256=private.lf_sha256_jsonb_v1(decision_material)",[a]),2);
      const aMs=performance.now()-startA;
      const pin=await archive(skill), unrelated=await archive('EXPLICIT_A');
      assert.equal((await compatible(pin)).compatible,true);
      // A's proof is a candidate for qualification, not qualification authority.
      // The B preflight uses the exact archived contract plus current spec, scope,
      // profile and fresh input. EKB is guidance; current identity still governs.
      const startB=performance.now();
      await prepareParent(b,p);
      assert.equal((await compatible(pin)).compatible,true);
      assert.equal(await sha(await contractOf(skill)),pin.digest);
      assert.deepEqual(await v('SELECT public.lf_profile_native_spec_contract_v1($1,$2,$3) value',[p.profile_code,skill,channel]),specA);
      const guidance=await recipe(error,failedHash);
      assert.equal(guidance.repair.code,order.order.ekb.repair.code);
      assert.equal(guidance.results[0].applicability,'REQUIRES_CURRENT_JUDGMENT');
      assert.equal(guidance.effect_authority,false);
      await selectParent(b);
      const reused=await invoke(b,{execution_id:b,request:req});
      assert.equal(reused.status,'COMPLETED');
      assert.notEqual(reused.skill_run_id,good.skill_run_id);
      assert.deepEqual(reused.output,good.output);
      assert.ok((await reconcile(b)).receipts.some(x=>x.skill_run_id===reused.skill_run_id));
      assert.equal(await v("SELECT count(*)::int value FROM private.lf_execution_transition_receipts_v1 WHERE execution_id=$1",[b]),0);
      const bMs=performance.now()-startB;
      console.log('R09_INCREMENTAL_A_B_PASS '+JSON.stringify({A:{id:a,failed:failed.blocking_code,attempts:2,repair_projection_receipts:2,order:order.receipt_sha256,revalidated:recovered.receipt_sha256,skill_run_id:good.skill_run_id,ms:Math.round(aMs)},B:{id:b,attempts:1,repair_projection_receipts:0,skill_run_id:reused.skill_run_id,ms:Math.round(bMs)},equal_output:true,contract_pin:pin.digest,ekb_candidate:guidance.repair.code,fixture_only:true,production_receipts:0,actual_profile_admission:false,actual_d07_dispatch:false,actual_ekb_writer:false,qualification_receipt:false}));
      // C: make only the provider input contract incompatible. No previous pin
      // or evidence is updated; the independent component remains compatible.
      const oldReceipts=await q("SELECT receipt_sha256,decision_material FROM private.lf_execution_transition_receipts_v1 ORDER BY receipt_sha256");
      await q("UPDATE public.lf_skill_catalog_v1 SET input_required=ARRAY['execution_id','request','source_proof'] WHERE skill_code=$1",[skill]);
      const drift=await compatible(pin);
      assert.equal(drift.compatible,false);
      assert.ok(drift.affected_consumers.includes(op));
      assert.notEqual(await sha(await contractOf(skill)),pin.digest);
      assert.equal((await compatible(unrelated)).compatible,true);
      assert.equal(await v('SELECT public.lf_profile_native_spec_contract_v1($1,$2,$3) value',[p.profile_code,skill,channel]),null);
      await prepareParent(c,p);
      const rejected=await v('SELECT public.lf_profile_execution_plan_for_run_v1($1,$2::jsonb) value',[c,sqljson(entryDecision(c))]);
      assert.equal(rejected.blocking_code,'SKILL_SELECTION_NOT_IN_ELIGIBLE_INPUT_CANDIDATES');
      assert.equal(await v('SELECT count(*)::int value FROM public.lf_skill_invocation_v1 WHERE parent_execution_id=$1',[c]),0);
      assert.deepEqual(await q("SELECT receipt_sha256,decision_material FROM private.lf_execution_transition_receipts_v1 ORDER BY receipt_sha256"),oldReceipts);
      await q("UPDATE public.lf_skill_catalog_v1 SET input_required=ARRAY['execution_id','request'] WHERE skill_code=$1",[skill]);
      assert.equal((await compatible(pin)).compatible,true);
      assert.equal(await sha(await contractOf(skill)),pin.digest);
      console.log('R09_INCREMENTAL_C_PASS '+JSON.stringify({id:c,blocked:rejected.blocking_code,affected:drift.affected_consumers,unaffected:unrelated.code,invocations:0,history_unchanged:true,rollback_exact:true,fixture_only:true}));

      // Persistence extension: exact writer, operative envelope and immutable pins.
      // Authority is a disposable test contract, NOT a Train qualification.
      await db.exec(`
CREATE SCHEMA IF NOT EXISTS transversal;
DROP TABLE public.lf_error_knowledge;
CREATE TABLE transversal.error_knowledge(id uuid DEFAULT gen_random_uuid() NOT NULL,codigo text,categoria text NOT NULL,titulo text NOT NULL,descripcion text,causa_raiz text,patron text,prevencion text,validacion text,severidad text,frecuencia integer DEFAULT 1 NOT NULL,primera_vez timestamp with time zone DEFAULT now() NOT NULL,ultima_vez timestamp with time zone DEFAULT now() NOT NULL,lote_origen text,pr text,estado text DEFAULT 'activo'::text NOT NULL,evidencia text,created_at timestamp with time zone DEFAULT now() NOT NULL,updated_at timestamp with time zone DEFAULT now() NOT NULL,lifecycle_phase text DEFAULT 'construction'::text NOT NULL,consumer_role text[] DEFAULT ARRAY['Architect'::text] NOT NULL,root_cause_family text,detectability text,source_context text,source_ref text);
CREATE VIEW public.lf_error_knowledge AS  SELECT id,
    codigo,
    categoria,
    titulo,
    descripcion,
    causa_raiz,
    patron,
    prevencion,
    validacion,
    severidad,
    frecuencia,
    primera_vez,
    ultima_vez,
    lote_origen,
    pr,
    estado,
    evidencia,
    created_at,
    updated_at,
    lifecycle_phase,
    consumer_role,
    root_cause_family,
    detectability,
    source_context,
    source_ref
   FROM transversal.error_knowledge;
CREATE TABLE public.lf_eventos(id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,evento_tipo text NOT NULL,entidad_tipo text NOT NULL,entidad_codigo text,descripcion text NOT NULL,severidad text DEFAULT 'INFO'::text NOT NULL,payload jsonb DEFAULT '{}'::jsonb NOT NULL,origen text DEFAULT 'DERIVE_FROM_EXECUTION_ID'::text NOT NULL,migration_batch_id uuid,created_at timestamp with time zone DEFAULT now() NOT NULL,created_by_execution_id text DEFAULT 'UNKNOWN'::text NOT NULL,updated_by_execution_id text,updated_at timestamp with time zone);
CREATE TABLE private.lf_event_type_contracts_v2(event_type text NOT NULL,contract_mode text NOT NULL,allowed_evidence_schemas text[] DEFAULT '{}'::text[] NOT NULL,rationale text NOT NULL,active boolean DEFAULT true NOT NULL,created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,updated_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,contract_version integer DEFAULT 1 NOT NULL,governance_state text DEFAULT 'LEGACY_IMPORTED'::text NOT NULL,contract_sha256 text,last_change_request_id bigint,last_change_event_id bigint,last_changed_by_execution_id text);
ALTER TABLE public.lf_operation_contracts ADD COLUMN contract_code text,ADD COLUMN required_before_write jsonb;
`);
      const pc=snap.persistence_contracts;
      await q("INSERT INTO public.lf_operation_contracts(operation_code,status,contract_code,required_before_write) VALUES($1,$2,$3,$4::jsonb)",[pc.operation.operation_code,pc.operation.status,pc.operation.contract_code,sqljson(pc.operation.required_before_write)]);
      await q("INSERT INTO private.lf_event_type_contracts_v2(event_type,active,contract_mode,allowed_evidence_schemas,rationale) VALUES($1,$2,$3,$4,'Sandbox incoming contract snapshot')",[pc.event.event_type,pc.event.active,pc.event.contract_mode,pc.event.allowed_evidence_schemas]);
      for(const x of snap.persistence_defs){
        assert.equal(createHash('sha256').update(x.def).digest('hex'),x.sha256,x.proname);
        await db.exec(x.def);
      }
      await db.exec(`
CREATE TRIGGER fixture_origin BEFORE INSERT ON public.lf_eventos FOR EACH ROW EXECUTE FUNCTION private.fn_lf_event_origin_provenance_v1();
CREATE TRIGGER fixture_contract BEFORE INSERT ON public.lf_eventos FOR EACH ROW EXECUTE FUNCTION private.fn_enforce_lf_event_type_contract_v2();
CREATE TRIGGER fixture_event_immutable BEFORE UPDATE OR DELETE ON public.lf_eventos FOR EACH ROW EXECUTE FUNCTION private.fn_block_lf_eventos_mutation();
CREATE TRIGGER fixture_component_immutable BEFORE UPDATE OR DELETE ON private.lf_component_revisions_v1 FOR EACH ROW EXECUTE FUNCTION private.lf_component_immutable_v1();
`);
      const lesson={codigo:guidance.repair.code,patron:error,categoria:'CONTRACT',titulo:'Late native request must be prepared',descripcion:'Observed missing selected capability request',causa_raiz:'Late request absent at first invocation',prevencion:guidance.repair.prevention,validacion:guidance.repair.validation,severidad:'Medium',lifecycle_phase:'VALIDATION',consumer_role:['GPT_NATIVE'],root_cause_family:'R5_EROSION_PROCESO',detectability:'LOUD_EARLY',source_context:'R09 isolated verified correction',source_ref:'fixture://'+a+'/'+recovered.receipt_sha256,evidencia:failedHash+'...'+goodHash};
      const write=(operation)=>v("SELECT public.lf_write_pipeline_ekb_v1($1,$2::jsonb,$3) value",[operation,sqljson(lesson),a]);
      await q('SAVEPOINT denied_ekb');
      await assert.rejects(()=>write(op),e=>e.code==='42501');
      await q('ROLLBACK TO SAVEPOINT denied_ekb');
      assert.equal(await v("SELECT count(*)::int value FROM public.lf_error_knowledge"),0);
      const stored=await write(pc.operation.operation_code);
      assert.equal(stored.classification,'NEW_ERROR');
      assert.equal(stored.frequency_after,1);
      const event=await v("SELECT payload value FROM public.lf_eventos WHERE id=$1",[stored.event_id]);
      assert.equal(event.source_ref,lesson.source_ref);
      assert.equal(event.producer,'LF_PIPELINE_EKB_WRITER_V1');
      assert.equal(event.acceptance_declared,false);
      assert.equal(event.ekb_id,stored.ekb_id);
      const durable=await recipe(error,failedHash);
      assert.equal(durable.repair.code,lesson.codigo);
      assert.equal(durable.results[0].source_ref,lesson.source_ref);
      assert.equal(durable.results[0].applicability,'REQUIRES_CURRENT_JUDGMENT');
      assert.equal(durable.effect_authority,false);
      // Same-source replay follows the existing caller lock/readback pattern,
      // not a claim that the writer itself deduplicates or B is a recurrence.
      const already=await v("SELECT count(*)::int value FROM public.lf_eventos WHERE entidad_tipo='LF_PIPELINE_EKB' AND entidad_codigo=$1 AND payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1' AND payload->>'source_ref'=$2",[lesson.codigo,lesson.source_ref]);
      assert.equal(already,1);
      if(!already) await write(pc.operation.operation_code);
      assert.equal(await v("SELECT frecuencia value FROM public.lf_error_knowledge WHERE codigo=$1",[lesson.codigo]),1);
      assert.equal(await v("SELECT count(*)::int value FROM public.lf_eventos"),1);
      await q('SAVEPOINT immutable_event');
      await assert.rejects(()=>q("UPDATE public.lf_eventos SET descripcion='rewrite'"),e=>e.code==='55000');
      await q('ROLLBACK TO SAVEPOINT immutable_event');
      const canonical=await v("SELECT private.lf_component_revision_digest_v1('SKILL',$1,$2::jsonb,$3::jsonb) value",[skill,sqljson(pin.material.contract),sqljson(pin.material.implementation)]);
      const contractDigest=await v("SELECT private.lf_component_digest_v1($1::jsonb) value",[sqljson(pin.material.contract)]);
      await q("INSERT INTO private.lf_component_revisions_v1 VALUES('SKILL',$1,$2::jsonb,$3::jsonb,$4,$5)",[skill,sqljson(pin.material.contract),sqljson(pin.material.implementation),contractDigest,canonical]);
      assert.equal((await compatible({code:skill,digest:canonical})).compatible,true);
      await q('SAVEPOINT immutable_component');
      await assert.rejects(()=>q("UPDATE private.lf_component_revisions_v1 SET contract='{}' WHERE revision_sha256=$1",[canonical]),e=>/LF_COMPONENT_HISTORY_IMMUTABLE/.test(e.message));
      await q('ROLLBACK TO SAVEPOINT immutable_component');
      assert.deepEqual(await q("SELECT receipt_sha256,decision_material FROM private.lf_execution_transition_receipts_v1 ORDER BY receipt_sha256"),oldReceipts);
      console.log('R09_PERSISTENCE_WRITER_PASS '+JSON.stringify({writer:stored.writer,writer_event_id:stored.event_id,frequency:stored.frequency_after,source_ref:lesson.source_ref,recipe_hash:durable.repair.knowledge_sha256,canonical_revision:canonical,duplicate_source_seen:true,history_unchanged:true,fixture_authority:true,production_write:false,qualification_receipt:false}));
    } finally {
      await q('ROLLBACK TO SAVEPOINT incremental_pilot');
    }

    assert.equal(await v("SELECT to_regclass('transversal.error_knowledge')::text value"),null);
    await testC06(db,q,v,snap);
    // Remove the wildcard eligibility in the local transaction and ensure no further call.
    await q("UPDATE public.lf_skill_selection_registry_v1 SET descriptor_status='STALE' WHERE skill_code=$1",[skill]);
    const stale=await invoke(ids[0],{execution_id:ids[0],request:{unresolved_reasons:[],candidates:[]}});
    assert.equal(stale.status,'BLOCKED');
    assert.equal(await v("SELECT count(*)::int value FROM public.lf_skill_invocation_v1 WHERE status='COMPLETED'"),2);
    console.log('R09_REFERENCE_CANDIDATE_PASS '+JSON.stringify({results,fixture_only:true,production_receipts:0,actual_profile_execution:false,native_bridge_entry_and_late_reconciliation:true,step40_recorder_fixture_only:true}));
  } finally {await q('ROLLBACK');}
  assert.equal(await v("SELECT count(*)::int value FROM public.lf_skill_catalog_v1 WHERE skill_code=$1",[skill]),0);
  console.log('R09_REFERENCE_ROLLBACK_PASS');
}
