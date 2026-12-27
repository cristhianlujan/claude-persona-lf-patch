// Candidate-only extension of R09 fixture. No deployed schema or effect authority.
import assert from 'node:assert/strict';
import {testDesignIdentity} from './lf_saly_identity_candidate.mjs';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {spawn,spawnSync} from 'node:child_process';
import {createInterface} from 'node:readline';
import {fileURLToPath} from 'node:url';
const worker=fileURLToPath(new URL('./c06_provider_consumer.py',import.meta.url));
const js=JSON.stringify, hash=x=>createHash('sha256').update(x).digest('hex');
const code='C06_CONTRAST', profile='PERFIL-UI-ARCHITECT', profileOp='EJECUCION_PERFIL_LF', op='EJECUCION_P5_SALY', channel='PRODUCTO';
export async function testC06(db,q,v,snap) {
 await q('SAVEPOINT c06_transversal');
 try {
  const manifest={code,version:'0.1.0',effect:'READ_ONLY',provider:'scripts/saly_p5_chat_delivery_v1.py#contraste_rgb',provider_blob:'ab8ec9d6fcc99d84cb822cbde27edf696705e856',input:['foreground','background'],output:'ratio',consumer_operations:[op,profileOp]};
  const pin=hash(js(manifest)), rev='sha256:'+pin;
  const desc={schema_version:'LF_SKILL_SELECTION_DESCRIPTOR_V1',domain:'CAPABILITY',tags:['UNIVERSAL'],description:'Measure RGB contrast without setting a threshold',selection_evidence:[{kind:'PURPOSE',value:'Calculate unrounded RGB contrast',source_section:'contract'}],capability_reference:code+'@0',capability_manifest_sha256:pin,native_spec_preparation:{next_action:'PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT',request_schema:'LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1',required_input:['execution_id','request'],preparation_owner:'SELECTED_NATIVE_PROFILE',generic_auto_invoke:false}};
  await q('INSERT INTO public.lf_capability_current VALUES($1,$2,$3)',[code,'0.1.0',pin]);
  await q('INSERT INTO public.lf_capability_version_registry VALUES($1,$2,$3,$4::jsonb)',[code,'0.1.0',pin,js(manifest)]);
  await q('INSERT INTO public.lf_skill_catalog_v1(skill_code,description,required_operation,handler_fn,effect,input_required,status) VALUES($1,$2,$3,$4,$5,$6,$7)',[code,desc.description,profileOp,'lf_skill_h_c06_candidate','READ_ONLY',['execution_id','request'],'READY']);
  await q('INSERT INTO public.lf_skill_selection_registry_v1 VALUES($1,$2::jsonb,$3,$4,$5,$6,NULL)',[code,js(desc),'CAPABILITY_REFERENCE','github://public-source/'+manifest.provider,rev,'CURRENT']);
  // Project the existing operation policy snapshot interface in the disposable fixture.
  // The fixture owns these rows; a caller cannot submit or alter them. Not a deployment proposal.
  await db.exec(`
CREATE TEMP TABLE c06_operation_policy_snapshot(operation_code text,policy_sha text,policy_payload jsonb);
CREATE TEMP TABLE c06_native_result(parent_id text,request jsonb,pin text,ratio numeric,primary key(parent_id,request,pin));
CREATE FUNCTION private.lf_r06_operation_scope_candidate(p_id text,p_skill text,p_input jsonb) RETURNS jsonb
LANGUAGE sql STABLE SET search_path TO pg_catalog,public,private,pg_temp AS $f$
 SELECT jsonb_build_object('selection_mode','SEMANTIC_OPTIONAL','selection_evidence',d.descriptor->'selection_evidence','required_operation',e.operation_code)
 FROM public.lf_operation_execution e
 JOIN pg_temp.c06_operation_policy_snapshot p USING(operation_code)
 JOIN public.lf_skill_catalog_v1 c ON c.skill_code=p_skill
 JOIN public.lf_skill_selection_registry_v1 d USING(skill_code)
 JOIN public.lf_capability_current cur ON cur.capability_code=p_skill
 JOIN public.lf_capability_version_registry r USING(capability_code,version,manifest_sha256)
 WHERE e.execution_id=p_id AND e.status='IN_PROGRESS' AND e.target_type<>'PERFIL'
 AND p_input->>'execution_id'=p_id AND jsonb_typeof(p_input->'request')='object' AND (p_input - 'execution_id' - 'request')='{}'::jsonb
 AND e.manifest#>>'{operation_policy_snapshots,capability_policy_sha}'=p.policy_sha
 AND p.policy_payload->>'effect'='READ_ONLY' AND p.policy_payload->>'business'=e.manifest->>'business'
 AND p.policy_payload->'skills' ? p_skill
 AND e.manifest#>'{skill_selection_decision,selected_skill_codes}' ? p_skill
 AND e.manifest#>>'{skill_selection_decision,review_mode}'='CURRENT_CONTEXT_REVIEW'
 AND e.manifest#>>ARRAY['skill_selection_decision','descriptor_revisions',p_skill]=d.source_revision
 AND d.descriptor_status='CURRENT' AND d.descriptor->>'domain'='CAPABILITY'
 AND d.descriptor->>'capability_manifest_sha256'=cur.manifest_sha256
 AND r.manifest->'consumer_operations' ? e.operation_code
 AND c.status='READY' AND c.effect='READ_ONLY' AND c.opener_fn IS NULL AND c.child_caller IS NULL AND c.runtime_slug IS NULL
$f$;
CREATE FUNCTION public.lf_skill_h_c06_candidate(p_input jsonb) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path TO pg_catalog,public,private,pg_temp AS $f$
DECLARE p text; x jsonb; a jsonb; val numeric;
BEGIN
 SELECT cur.manifest_sha256 INTO p FROM public.lf_capability_current cur JOIN public.lf_skill_selection_registry_v1 d ON d.skill_code=cur.capability_code
 JOIN public.lf_capability_version_registry r USING(capability_code,version,manifest_sha256)
 WHERE cur.capability_code='C06_CONTRAST' AND d.descriptor_status='CURRENT' AND d.descriptor->>'capability_manifest_sha256'=cur.manifest_sha256;
 x:=p_input->'request';
 IF p IS NULL OR jsonb_typeof(x) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(x))<>2 THEN
 RETURN jsonb_build_object('status','BLOCKED','blocking_code','C06_PIN_OR_INPUT_INVALID'); END IF;
 FOR a IN SELECT u FROM (VALUES(x->'foreground'),(x->'background')) t(u) LOOP
 IF jsonb_typeof(a) IS DISTINCT FROM 'array' THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','C06_RGB_INVALID'); END IF;
 IF jsonb_array_length(a)<>3 OR EXISTS(SELECT 1 FROM jsonb_array_elements(a) n WHERE jsonb_typeof(n)<>'number' OR n::text !~ '^(0|[1-9][0-9]{0,2})$' OR CASE WHEN jsonb_typeof(n)='number' THEN (n::text)::numeric>255 ELSE true END) THEN
 RETURN jsonb_build_object('status','BLOCKED','blocking_code','C06_RGB_INVALID'); END IF;
 END LOOP;
 SELECT ratio INTO val FROM pg_temp.c06_native_result WHERE parent_id=p_input->>'execution_id' AND request=x AND pin=p;
 IF val IS NULL THEN RETURN jsonb_build_object('status','RUNTIME_REQUIRED','runtime_request',jsonb_build_object('request',x,'pin',p)); END IF;
 RETURN jsonb_build_object('status','COMPLETED','ratio',val,'manifest_sha256',p,'effect_authority',false,'server_recomputed',false,'fixture_native_result',true);
END $f$;
REVOKE ALL ON FUNCTION private.lf_r06_operation_scope_candidate(text,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.lf_skill_h_c06_candidate(jsonb) FROM PUBLIC,anon,authenticated,service_role;
`);
  // Evolve the existing invoker only; profile policy remains identical.
  const fn=async name=>v("SELECT pg_get_functiondef(p.oid) value FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname=$1",[name]);
  const patch=(s,a,b)=>{assert.equal(s.split(a).length,2,a);return s.replace(a,b)};
  let lower=await fn('lf_skill_invoke_v1');
  lower=patch(lower,"e.operation_code='EJECUCION_PERFIL_LF' and e.status='IN_PROGRESS'","e.status='IN_PROGRESS' and (e.operation_code='EJECUCION_PERFIL_LF' OR private.lf_r06_operation_scope_candidate(p_execution_id,p_skill,p_input) IS NOT NULL)");
  lower=patch(lower,"or private.lf_r06_bound_subscription_candidate(p_execution_id,p_skill,p_input) IS NOT NULL","or private.lf_r06_bound_subscription_candidate(p_execution_id,p_skill,p_input) IS NOT NULL\n      or private.lf_r06_operation_scope_candidate(p_execution_id,p_skill,p_input) IS NOT NULL");
  // Exact registry pin must be checked before replay, not only in the provider handler.
  lower=patch(lower,"    elsif c.status<>'READY' then v_code:='SKILL_NOT_READY';",`    elsif c.status<>'READY' then v_code:='SKILL_NOT_READY';
    elsif exists(select 1 from public.lf_skill_selection_registry_v1 d
      where d.skill_code=p_skill and d.source_kind='CAPABILITY_REFERENCE'
      and not exists(select 1 from public.lf_capability_current cur
        join public.lf_capability_version_registry r using(capability_code,version,manifest_sha256)
        where cur.capability_code=split_part(d.descriptor->>'capability_reference','@',1)
        and split_part(cur.version,'.',1)=split_part(d.descriptor->>'capability_reference','@',2)
        and cur.manifest_sha256=d.descriptor->>'capability_manifest_sha256'
        and d.descriptor_status='CURRENT')) then
      return jsonb_build_object('status','BLOCKED','blocking_code','CAPABILITY_REFERENCE_PIN_MISMATCH','replay',false);`);
  lower=patch(lower,"          if v_prior.profile_code is distinct from v_prof then",`          if v_prior.status='COMPLETED' and exists(select 1 from public.lf_skill_selection_registry_v1 d
            where d.skill_code=p_skill and d.source_kind='CAPABILITY_REFERENCE'
              and v_prior.output->>'manifest_sha256' is distinct from d.descriptor->>'capability_manifest_sha256') then
            return jsonb_build_object('status','BLOCKED','blocking_code','CAPABILITY_REPLAY_PIN_MISMATCH','replay',false);
          end if;
          if v_prior.profile_code is distinct from v_prof then`);
  await db.exec(lower);
  let upper=await fn('lf_profile_skill_invoke_selected_v1');
  upper=patch(upper,"OR e.operation_code<>'EJECUCION_PERFIL_LF' THEN","OR (e.operation_code<>'EJECUCION_PERFIL_LF' AND private.lf_r06_operation_scope_candidate(p_execution_id,p_skill_code,p_input) IS NULL) THEN");
  upper=patch(upper,"IF e.manifest#>>'{router_profile_handoff,channel}' IS DISTINCT FROM p_channel THEN","IF (CASE WHEN e.operation_code='EJECUCION_PERFIL_LF' THEN e.manifest#>>'{router_profile_handoff,channel}' ELSE e.manifest->>'channel' END) IS DISTINCT FROM p_channel THEN");
  upper=patch(upper,"v_plan:=public.lf_profile_execution_plan_for_run_v1(p_execution_id,p_semantic_decision);","IF e.operation_code='EJECUCION_PERFIL_LF' THEN v_plan:=public.lf_profile_execution_plan_for_run_v1(p_execution_id,p_semantic_decision); ELSE v_plan:=jsonb_build_object('status','READY','skills',jsonb_build_array(private.lf_r06_operation_scope_candidate(p_execution_id,p_skill_code,p_input)||jsonb_build_object('skill_code',p_skill_code))); END IF;");
  upper=patch(upper,"v_app_contract:=private.lf_r06_bound_subscription_candidate(p_execution_id,p_skill_code,p_input);","v_app_contract:=coalesce(private.lf_r06_bound_subscription_candidate(p_execution_id,p_skill_code,p_input),private.lf_r06_operation_scope_candidate(p_execution_id,p_skill_code,p_input));");
  await db.exec(upper);
  // Home is a fixture of the real profile type; no P5 profile row is invented.
  await q('INSERT INTO public.lf_profile_selector_policy_v1 VALUES($1,ARRAY[$2])',[profile,channel]);
  await q("INSERT INTO public.lf_profile_selection_registry_v1 VALUES($1,'CURRENT')",[profile]);
  await q("INSERT INTO public.lf_skill_selector_policy_v1 SELECT $1,skill_code,channels,required_operation,allowed_effects,selection_mode,enabled,applicability_contract,policy_evidence_ref,owner_decision_required FROM public.lf_skill_selector_policy_v1 WHERE profile_code=$2 AND skill_code='*'",[profile,snap.profiles[0].profile_code]);
  const decision={selected_skill_codes:[code],reason:'Synthetic contrast measurement needed',evidence_refs:['fixture://contrast/need'],review_mode:'CURRENT_CONTEXT_REVIEW',descriptor_revisions:{[code]:rev}};
  const p5='C06-FIXTURE-P5',home='C06-FIXTURE-HOME',policy={effect:'READ_ONLY',business:'SALY',skills:[code]},policyPin=hash(js(policy));
  await q('INSERT INTO c06_operation_policy_snapshot VALUES($1,$2,$3::jsonb)',[op,policyPin,js(policy)]);
  await q("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,manifest) VALUES($1,$2,'IN_PROGRESS','SALY_P5','CREATIVE_PIECE',$3::jsonb)",[p5,op,js({business:'SALY',channel,operation_policy_snapshots:{capability_policy_sha:policyPin},skill_selection_decision:decision})]);
  await q("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,manifest) VALUES($1,$2,'IN_PROGRESS',$3,'PERFIL',$4::jsonb)",[home,profileOp,profile,js({router_profile_handoff:{literal_request:'Synthetic contrast Home B2B',business:'SALY',channel}})]);
  const plan=await v('SELECT public.lf_profile_execution_plan_for_run_v1($1,$2::jsonb) value',[home,js(decision)]);
  assert.equal(plan.status,'READY',js(plan));
  assert.ok(plan.selection_receipt.subscription_observations.some(x=>x.skill_code===code));
  assert.equal((await v('SELECT public.lf_profile_skill_selection_run_bind_v1($1,$2::jsonb,$1) value',[home,js(decision)])).status,'BOUND');
  const invoke=(id,request)=>v('SELECT public.lf_profile_skill_invoke_selected_v1($1,$2,$3,$4::jsonb,NULL) value',[id,channel,code,js({execution_id:id,request})]);
  const good={foreground:[0,0,0],background:[255,255,255]};
  assert.ok(await v('SELECT private.lf_r06_operation_scope_candidate($1,$2,$3::jsonb) value',[p5,code,js({execution_id:p5,request:good})]));
  assert.equal(await v('SELECT private.lf_r06_operation_scope_candidate($1,$2,$3::jsonb) value',[p5,code,js({execution_id:home,request:good})]),null);
  await q("UPDATE public.lf_operation_execution SET manifest=manifest #- '{skill_selection_decision}' WHERE execution_id=$1",[p5]);
  assert.equal((await invoke(p5,good)).status,'BLOCKED');
  await q("UPDATE public.lf_operation_execution SET manifest=manifest||jsonb_build_object('skill_selection_decision',$2::jsonb) WHERE execution_id=$1",[p5,js(decision)]);
  assert.equal((await invoke(p5,{foreground:[true,0,0],background:[0,0,0]})).status,'BLOCKED');
  // Two native processes consume exact callsites; one DB transaction serializes SQL access.
  let tail=Promise.resolve();
  const dispatch=(id,request)=>{
    const task=tail.then(async()=>{
      const first=await invoke(id,request);assert.equal(first.status,'RUNTIME_REQUIRED',js(first));assert.equal(first.runtime_request.pin,pin);
      const result=spawnSync('python3',[worker,'provider'],{input:js(first.runtime_request.request),encoding:'utf8'});
      assert.equal(result.status,0,result.stderr);const out=JSON.parse(result.stdout);assert.ok(out.ratio>=1&&out.ratio<=21);
      await q('INSERT INTO c06_native_result VALUES($1,$2::jsonb,$3,$4)',[id,js(request),pin,out.ratio]);
      const done=await invoke(id,request);assert.equal(done.status,'COMPLETED',js(done));assert.equal(done.output.ratio,out.ratio);
      const replay=await invoke(id,request);assert.equal(replay.skill_run_id,done.skill_run_id);assert.equal(replay.replay,true);
      return done;
    });tail=task.catch(()=>{});return task;
  };
  async function consume(id,name) {
    const child=spawn('python3',[worker,name],{stdio:['pipe','pipe','pipe']});let err='';child.stderr.on('data',b=>err+=b);
    const exit=new Promise(resolve=>child.on('close',resolve));const calls=[];let output;
    try {
      for await(const line of createInterface({input:child.stdout})) {
        const msg=JSON.parse(line);
        if(msg.request){const done=await dispatch(id,msg.request);calls.push(done.skill_run_id);child.stdin.write(js(done)+'\n');}
        else {output=msg;child.stdin.end();}
      }
      assert.equal(await exit,0,err);assert.equal(calls.length,2);assert.ok(output?.done);
      return {id,calls,output};
    } finally {child.kill();}
  }
  const results=await Promise.all([consume(p5,'P5'),consume(home,'Home')]);
  assert.equal(new Set(results.flatMap(x=>x.calls)).size,4);
  assert.equal(await v("SELECT count(*)::int value FROM public.lf_skill_invocation_v1 WHERE skill_code=$1 AND status='COMPLETED'",[code]),4);
  assert.equal(await v("SELECT count(*)::int value FROM public.lf_profile_skill_selection_receipt_v1 WHERE skill_code=$1",[code]),4);
  // Adversarial version change: descriptor is still CURRENT but its manifest pin is stale.
  // Keep the old immutable receipt rows; neither stale input may replay.
  const freshManifest={...manifest,version:'0.2.0',contract_revision:'changed'},freshPin=hash(js(freshManifest));
  await q('INSERT INTO public.lf_capability_version_registry VALUES($1,$2,$3,$4::jsonb)',[code,'0.2.0',freshPin,js(freshManifest)]);
  const oldReceipts=await q("SELECT skill_run_id,input_sha256,output FROM public.lf_skill_invocation_v1 WHERE skill_code=$1 ORDER BY skill_run_id",[code]);
  await q("UPDATE public.lf_capability_current SET version='0.2.0',manifest_sha256=$2 WHERE capability_code=$1",[code,freshPin]);
  for(const id of [p5,home]) {
    const stalePin=await invoke(id,id===p5?good:{foreground:[255,255,255],background:[0,0,0]});
    assert.equal(stalePin.status,'BLOCKED',js(stalePin));
    assert.notEqual(stalePin.replay,true);
  }
  assert.deepEqual(await q("SELECT skill_run_id,input_sha256,output FROM public.lf_skill_invocation_v1 WHERE skill_code=$1 ORDER BY skill_run_id",[code]),oldReceipts);
  await q("UPDATE public.lf_capability_current SET version='0.1.0',manifest_sha256=$2 WHERE capability_code=$1",[code,pin]);
  // Original pin can still replay with the original identity, never a fabricated receipt.
  assert.equal((await invoke(p5,good)).skill_run_id,results[0].calls[0]);
  const homeGood={foreground:[255,255,255],background:[0,0,0]};
  assert.equal((await invoke(home,homeGood)).skill_run_id,results[1].calls[0]);
  console.log('C06_CHANGED_PIN_REPLAY_DENIAL_PASS '+js({bothConsumers:true,historyUnchanged:true,originalPinRestored:true,fixtureOnly:true}));
  await q("UPDATE public.lf_skill_selection_registry_v1 SET descriptor_status='STALE' WHERE skill_code=$1",[code]);
  assert.equal((await invoke(p5,good)).status,'BLOCKED');
  assert.equal((await invoke(home,good)).status,'BLOCKED');
  // Family labels are not executable skill codes. This is a fail-closed admission
  // matrix, not 21 fake providers or a claim of end-to-end consumption.
  const familyManifest=JSON.parse(readFileSync(new URL('./fixtures/saly_design_family_admission_preflight_v1.json',import.meta.url),'utf8'));
  const families=familyManifest.families;
  assert.equal(families.length,21);
  assert.equal(new Set(families.map(x=>x.id)).size,21);
  assert.deepEqual(Object.fromEntries(['R','E','S_P5','S_HOME'].map(k=>[k,families.filter(x=>x.classification===k).length])),{R:3,E:10,S_P5:4,S_HOME:4});
  let sourcePins=0; const laneChecks=[];
  const readSource=(path,blob)=>{const bytes=readFileSync(new URL('../../'+path,import.meta.url));assert.equal(createHash('sha1').update(Buffer.from('blob '+bytes.length+'\0')).update(bytes).digest('hex'),blob,path);sourcePins++;return bytes;};
  const beforeFamilies=await v("SELECT count(*)::int value FROM public.lf_skill_invocation_v1 WHERE status='COMPLETED'");
  for(const f of families){
    assert.equal(f.registry_code,null);
    assert.equal(f.effect,'READ_ONLY');
    assert.equal(f.qualification,false);
    if(f.p5_ref){const [path,symbols]=f.p5_ref.split('#');const source=readSource(path,f.p5_blob).toString('utf8');
      for(const name of symbols.split(','))assert.ok(source.includes('def '+name+'('),f.id+':'+name);}
    if(f.home_ref){const bytes=readSource(f.home_path,f.home_blob);
      if(f.home_ref==='runtime_validate')assert.ok(bytes.toString('utf8').includes('def validate('));
      else assert.ok(Object.hasOwn(JSON.parse(bytes).output.deliverable_created,f.home_ref),f.id);}
    assert.equal(await v("SELECT count(*)::int value FROM public.lf_skill_catalog_v1 WHERE skill_code=$1",[f.id]),0);
    for(const [id,lane,disposition] of [[p5,'P5',f.p5_admission],[home,'HOME',f.home_admission]]){
      assert.equal(disposition,((lane==='HOME'&&f.classification==='S_P5')||(lane==='P5'&&f.classification==='S_HOME'))?'OUT_OF_SCOPE':'PENDING_BOUND_CONTRACT');
      // Exercise the same bound invoker with an unadmitted family label, not a fabricated provider.
      const rejected=await v('SELECT public.lf_profile_skill_invoke_selected_v1($1,$2,$3,$4::jsonb,NULL) value',[id,channel,f.id,js({execution_id:id,request:{}})]);
      assert.equal(rejected.status,'BLOCKED',f.id+':'+lane+':'+js(rejected));
      laneChecks.push({family:f.id,lane,disposition,guard:rejected.status,blocking_code:rejected.blocking_code||null});
    }
  }
  assert.equal(laneChecks.length,42);
  assert.equal(sourcePins,32);
  assert.equal(await v("SELECT count(*)::int value FROM public.lf_skill_invocation_v1 WHERE status='COMPLETED'"),beforeFamilies);
  console.log('SALY_DESIGN_21_FAMILY_PREFLIGHT_PASS '+js({families:21,sourcePins,laneChecks,provider_consumption:0,qualification_receipts:0,fixture_only:true,production_write:false,effect_authority:false}));
  console.log('C06_TRANSVERSAL_CANDIDATE_PASS '+js({results,fixture_only:true,production_write:false,effect_authority:false,official_profile_recorder:false,provider_blob:manifest.provider_blob,pin}));
  await testDesignIdentity(db,q,v);
 } finally {await q('ROLLBACK TO SAVEPOINT c06_transversal');}
}
