// R09 candidate only: exact source replay in the existing disposable PG17 fixture.
// No migration, grants, provider execution, or production receipt.
import assert from 'node:assert/strict';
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
