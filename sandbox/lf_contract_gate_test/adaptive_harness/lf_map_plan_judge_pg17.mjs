// PG17 isolated replay. Install the published resolver and selector on synthetic
// catalog rows, qualify the candidate inside a savepoint and restore the original.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';

const {PGlite} = await import(pathToFileURL(resolve(process.argv[2], 'index.js')));
const db = new PGlite();
const read = name => readFileSync('supabase/migrations/'+name+'.sql','utf8');
const r06 = read('20261217013000_lf_creator_flexible_r06_v1');
const r09 = read('20261227150000_lf_r09_reference_consumption_v1');
const resolver = r06.slice(r06.indexOf('CREATE FUNCTION private.lf_skill_subscription_valid_v1('),
  r06.indexOf('CREATE FUNCTION private.skill_resolve_v1(p_profile_code text,p_channel text)'));
const selector = r09.match(/CREATE OR REPLACE FUNCTION public\.lf_profile_skill_selection_prepare_context_v1[\s\S]*?\$function\$;/)[0];
const profile = 'PERFIL-PROCESS-ARCHITECT-LF';
const skill = 'LF_PROCESS_FLOW_MAP';
const map = {module_code:'B2B_CARGAS',entity_type:'UPLOAD_BATCH'};
const selection = {selected_skill_codes:[skill],descriptor_revisions:{[skill]:'r1'},
  review_mode:'CURRENT_CONTEXT_REVIEW',reason:'Mapa AS-IS para el módulo solicitado',evidence_refs:['fixture://scope']};
const query = async (sql,params=[]) => (await db.query(sql,params)).rows[0].value;
const pin = signature => query("select encode(sha256(convert_to(prosrc,'UTF8')),'hex') value from pg_proc where oid=to_regprocedure($1)",[signature]);
const selectorName = 'public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)';
const files = ["20261114195500_lf_skill_optional_context_sticky_stage1_bounded_v1","20261116070000_lf_pigp_profile_ig_profile_repairs_v1","20261120171842_lf_native_skill_selection_pre40_v1","20261224052634_lf_creator_flexible_r09_v1","20261222001327_lf_profile_required_collections_v1","20261222035650_lf_f10_reference_business_scope_v1","20261223180000_lf_profile_deliverable_not_due_v1","20261224200000_lf_profile_dimensions_v1","20261228165000_lf_profile_dimensions_step50_gate_v1"];
const source = files.map(read);
const pinNames = {
  plan:'public.lf_profile_execution_plan_for_run_v1(text,jsonb)',
  invoke:'public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)',
  trust:'public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'
};
const plan = async decision => query("select public.lf_profile_execution_plan_for_run_v1('fixture',$1::jsonb) value",[decision]);
const invoke = async decision => query("select public.lf_profile_skill_invoke_selected_v1('fixture','OPERACIONES',$1,'{}'::jsonb,$2::jsonb) value",[skill,decision]);
const setScope = scope => db.query("update lf_operation_execution_steps set evidence_payload=jsonb_set(evidence_payload,'{resolved_scope}',$1::jsonb) where step_id='input_validate'",[scope]);
const judge = async data => query("select public.lf_profile_execution_trust_validation_v2('fixture','semantic_judge',$1::jsonb) value",[data]);
const matched = {target_type:'MODULE',resolution_status:'RESOLVED',...map};
const cases = ['RULE','PROCESS'].map(target_type=>({target_type,resolution_status:'UNRESOLVED'}));
const resultHash='a'.repeat(64), scopeHash='b'.repeat(64);
const receiptUri='supabase://public.lf_skill_invocation_v1/RUN-FIXTURE';
const checks=['context_resolution_valid','evidence_supported','decision_resolves_objective','authority_resolution_valid',
  'constraints_preserved','claims_authorized','materiality_handled_correctly','tradeoff_defensible',
  'acceptance_detects_wrong_implementation','handoff_implementation_ready','counterfactual_trajectory'];
function review(refs) {
  const result={verdict:'PASS_REVIEWED_CURRENT_CONTEXT',candidate_sha256:resultHash,scope_packet_sha256:scopeHash,
    blocking_codes:[],unsupported_claims:[]};
  const common={...result,review_mode:'CURRENT_CONTEXT_REVIEW',model_call_count:0,reviewer_is_producer:true,producer_independence_proven:false};
  const decision_checks=Object.fromEntries(checks.map(key=>[key,{result:true,source_refs:refs}]));
  decision_checks.router_direct_consistency={result:'not_applicable',applicability:'ROUTER_ONLY'};
  return {unsupported_claims:[],semantic_judge_result:{...common,status:'PASS',validator_status:'PASS',result,
    judge_v3_evidence:{...common,router_direct_consistency:'NOT_TESTED',counterfactual_result:'PASS',
      source_refs:refs,resolved_context_refs:refs,decision_checks}}};
}
function publishedBodies() {
  let planBody=source[0].match(/CREATE OR REPLACE FUNCTION public\.lf_profile_execution_plan_for_run_v1[\s\S]*?\$plan\$;/)[0];
  for (const pair of source[1].split('-- LF-PIGP-02')[0].matchAll(/d:=replace\(d,\s*(?:'([^']+)'|\$old\$([\s\S]*?)\$old\$),\s*(?:'([^']+)'|\$new\$([\s\S]*?)\$new\$)\);/g))
    planBody=planBody.replace(pair[1]??pair[2],pair[3]??pair[4]);
  const [,oldText,newText]=source[2].match(/d:=replace\(d,\$old\$([\s\S]*?)\$old\$,\$new\$([\s\S]*?)\$new\$/);
  planBody=planBody.replace(oldText,newText);
  const invokeBody=r09.match(/CREATE OR REPLACE FUNCTION public\.lf_profile_skill_invoke_selected_v1[\s\S]*?\$function\$;/)[0];
  let trust=source[4].match(/CREATE OR REPLACE FUNCTION public\.lf_profile_execution_trust_validation_v2[\s\S]*?\$function\$;/)[0];
  trust=trust.replace('    for required_path in',source[5].split('$hook$')[1]+'    for required_path in');
  for (const edit of [source[6],source[7]]) {
    for (const [,before,after] of edit.split("('public.lf_profile_execution_trust_validation_v2")[1].matchAll(/\[\$o\$([\s\S]*?)\$o\$,\s*\$n\$([\s\S]*?)\$n\$/g))
      if (trust.includes(before)) trust=trust.replace(before,after);
  }
  trust=trust.replace(source[8].split('$old$')[1],source[8].split('$new$')[1]);
  return {planBody,invokeBody,trust};
}
const {planBody,invokeBody,trust}=publishedBodies();
try {
  assert.match(await query("select current_setting('server_version') value"),/^17\./);
  await db.exec(`CREATE SCHEMA private;
    CREATE TABLE lf_profile_selector_policy_v1(profile_code text,channels text[]);
    CREATE TABLE lf_profile_selection_registry_v1(profile_code text,descriptor_status text);
    CREATE TABLE lf_skill_selector_policy_v1(profile_code text,skill_code text,channels text[],selection_mode text,required_operation text,allowed_effects text[],owner_decision_required boolean,applicability_contract jsonb,enabled boolean);
    CREATE TABLE lf_skill_catalog_v1(skill_code text,status text,effect text,required_operation text,handler_fn text,input_required text[],opener_fn text,child_caller text,runtime_slug text);
    CREATE TABLE lf_skill_selection_registry_v1(skill_code text,descriptor_status text,descriptor jsonb,source_revision text,source_ref text);
    CREATE TABLE lf_router_business_catalog_v1(business_code text,status text);
    CREATE TABLE lf_operation_execution(execution_id text,operation_code text,status text,target_code text,manifest jsonb);
    INSERT INTO lf_profile_selector_policy_v1 VALUES ('${profile}',array['OPERACIONES']);
    INSERT INTO lf_profile_selection_registry_v1 VALUES ('${profile}','CURRENT');
    INSERT INTO lf_router_business_catalog_v1 VALUES ('LF','ENABLED');
    INSERT INTO lf_operation_execution VALUES ('fixture','EJECUCION_PERFIL_LF','IN_PROGRESS','${profile}',
      '{"router_profile_handoff":{"business":"LF","channel":"OPERACIONES","literal_request":"fixture"}}');
    INSERT INTO lf_skill_catalog_v1 VALUES ('${skill}','READY','READ_ONLY','EJECUCION_PERFIL_LF',
      'lf_skill_h_lf_process_flow_map_v1',array['execution_id'],null,null,null);
    INSERT INTO lf_skill_selection_registry_v1 VALUES ('${skill}','CURRENT',
      '{"schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1"}','r1','fixture://descriptor');
    INSERT INTO lf_skill_selector_policy_v1 VALUES ('${profile}','${skill}',array['OPERACIONES'],
      'SEMANTIC_OPTIONAL','EJECUCION_PERFIL_LF',array['READ_ONLY'],false,
      '{"selection_business":"LF","map_scope":${JSON.stringify(map)}}',true);`);
  await db.exec(resolver);
  await db.exec(selector);
  const initial = await pin(selectorName);
  assert.equal(initial,'9229c71523f8ef48d0a12eb1bcc99e3841124fc11f7d16336837051d9872a30d');
  assert.equal(await pin('private.skill_resolve_v1(text,text,jsonb)'),'48c0a68518605403ad3b04b8e6e6cf3ab4e83474c095428fa689a72663375e3a');
  // Synthetic upstream admission and downstream invocation boundaries. The
  // plan, optional selection, invoker, receipt writer and V2 trust are real.
  await db.exec(`CREATE SCHEMA extensions; CREATE SCHEMA plataforma;
    CREATE FUNCTION extensions.digest(bytea,text) RETURNS bytea LANGUAGE sql IMMUTABLE STRICT AS $$SELECT sha256($1)$$;
    CREATE TABLE lf_operation_execution_steps(execution_id text,step_id text,status text,evidence_payload jsonb);
    CREATE TABLE lf_operation_step_judge_bindings(operation_code text,step_id text,status text,clean_result_value text);
    CREATE TABLE plataforma.config_global(scope text,config_key text,value_type text,value_status text,valid_from timestamptz,config_value jsonb);
    CREATE TABLE lf_profile_skill_selection_receipt_v1(skill_run_id text primary key,parent_execution_id text,skill_code text,profile_code text,channel text,selection_mode text,selection_evidence jsonb,selection_sha256 text);
    CREATE FUNCTION public.lf_profile_execution_plan_v1(text,text,jsonb) RETURNS jsonb LANGUAGE sql AS
      $$SELECT jsonb_build_object('operation_code','EJECUCION_PERFIL_LF','steps',to_jsonb(array_fill(1,ARRAY[11])))$$;
    CREATE FUNCTION public.lf_profile_execution_trust_validation_v1(text,text,jsonb) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"valid":true}'::jsonb$$;
    CREATE FUNCTION public.lf_ig_step70_functional_train_auto_v1(text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"status":"BLOCKED"}'::jsonb$$;
    CREATE FUNCTION public.lf_j18_scope_requested_v1(jsonb) RETURNS boolean LANGUAGE sql AS $$SELECT false$$;
    CREATE FUNCTION private.lf_profile_dimensions_unanswered_v1(text,jsonb) RETURNS jsonb LANGUAGE sql AS $$SELECT '[]'::jsonb$$;
    CREATE FUNCTION public.lf_skill_invoke_v1(text,text,jsonb) RETURNS jsonb LANGUAGE sql AS
      $$SELECT jsonb_build_object('status','COMPLETED','skill_run_id','RUN-FIXTURE','evidence_ref','${receiptUri}',
        'output',jsonb_build_object('source_refs',jsonb_build_array(
          jsonb_build_object('ref','supabase://lf_ops.pantallas?module_code=B2B_CARGAS'),
          jsonb_build_object('ref','supabase://lf_ops.estados_transiciones?entity_type=UPLOAD_BATCH'))))$$;
    INSERT INTO lf_operation_step_judge_bindings VALUES
      ('EJECUCION_PERFIL_LF','execute_profile','ACTIVE_ENFORCEMENT','STEP_PASS_WITH_EVIDENCE'),
      ('EJECUCION_PERFIL_LF','input_validate','ACTIVE_ENFORCEMENT','STEP_PASS_WITH_EVIDENCE');
    INSERT INTO lf_operation_execution_steps VALUES
      ('fixture','input_validate','STEP_PASS_WITH_EVIDENCE','{"scope_authority_packet_sha256":"sha256:${scopeHash}"}'),
      ('fixture','execute_profile','STEP_PASS_WITH_EVIDENCE','{"candidate_digest":"sha256:${resultHash}","profile_output":{}}');`);
  await db.exec(planBody);
  await db.exec(invokeBody);
  await db.exec(trust);
  assert.equal(await pin(pinNames.plan),'286ed467f62e47e18414795d40179387773749d19205e032223e4e311d2caa79');
  assert.equal(await pin(pinNames.invoke),'2b42adbcfe9368384198b80f462a7b7be3b974c8fc346af6a75c89ae27fb130b');
  const trustPin=await pin(pinNames.trust);
  assert.equal(trustPin,'07e08dbd4546e8cb769299b12c0966dc968d385133b623c605b4c8ae2848b5b3');
  const bridge=source[3].slice(source[3].indexOf('    v_skill_plan:=public.lf_profile_execution_plan_for_run_v1'),
    source[3].indexOf('    -- Content findings from the selector'));
  assert.ok(bridge.includes("v_skill_plan->>'skill_selection_status'='SKILL_SELECTION_PENDING_FINDING'"));
  assert.ok(bridge.includes("'status','SKILL_SELECTION_REQUIRED'"));
  const bareReview=review(['fixture://scope']);
  const citedReview=review(['fixture://scope',receiptUri]);
  await db.exec('BEGIN; SAVEPOINT original');
  for (const scope of cases) {
    await setScope(scope);
    assert.equal((await plan(null)).skills[0].selection_mode,'DETERMINISTIC_INPUT_UNIQUE');
    const result=await invoke(null);
    assert.equal(result.status,'COMPLETED');
    await db.query("update lf_operation_execution_steps set evidence_payload=jsonb_set(evidence_payload,'{skill_execution_receipts}',$1::jsonb) where step_id='input_validate'",[[{skill_code:skill,result}]]);
    assert.equal((await judge(bareReview)).valid,true);
  }
  await db.exec('ROLLBACK TO original');
  const condition = "s->>'reason'='SUBSCRIPTION' AND s->>'skill_code'=v_candidates->0->>'skill_code'";
  const guard = `s->>'skill_code'=v_candidates->0->>'skill_code'
     AND (s->>'reason'='SUBSCRIPTION' OR
       (s->'applicability_contract' ? 'map_scope' AND (
         v_input#>>'{scope,resolution_status}'='RESOLVED'
         AND nullif(btrim(s#>>'{applicability_contract,map_scope,module_code}'),'') IS NOT NULL
         AND nullif(btrim(s#>>'{applicability_contract,map_scope,entity_type}'),'') IS NOT NULL
         AND v_input#>>'{scope,module_code}'=s#>>'{applicability_contract,map_scope,module_code}'
         AND v_input#>>'{scope,entity_type}'=s#>>'{applicability_contract,map_scope,entity_type}'
       ) IS NOT TRUE))`;
  const pending = "jsonb_array_length(v_candidates)>1 OR";
  assert.equal(selector.split(condition).length,2);
  assert.equal(selector.split(pending).length,2);
  const variant = selector.replace(condition,guard).replace(pending,
    "jsonb_array_length(v_candidates)>0 AND jsonb_array_length(v_selected)=0 OR");
  await db.exec(variant);
  for (const scope of cases) {
    await setScope(scope);
    const pendingPlan=await plan(null);
    assert.equal(pendingPlan.skill_selection_status,'SKILL_SELECTION_PENDING_FINDING');
    assert.deepEqual(pendingPlan.skills,[]);
    assert.equal((await invoke(null)).blocking_code,'SKILL_NOT_SELECTED_BY_DB_POLICY');
    assert.equal(await query('select count(*)::int value from lf_profile_skill_selection_receipt_v1'),0);
  }
  // An explicit decision still reaches the existing invoker. Check the same
  // scope at the consumer, using the admitted input and selection receipt.
  const explicit=await invoke(selection);
  assert.equal(explicit.status,'COMPLETED');
  await db.query("update lf_operation_execution_steps set evidence_payload=jsonb_set(evidence_payload,'{skill_execution_receipts}',$1::jsonb) where step_id='input_validate'",[[{skill_code:skill,result:explicit}]]);
  assert.equal((await judge(bareReview)).valid,true);
  const anchor="    semantic_result:=p_evidence_payload->'semantic_judge_result';";
  const scopedReview=`
    if exists (
      select 1 from jsonb_array_elements(
        case when jsonb_typeof(input_step.evidence_payload->'skill_execution_receipts')='array'
        then input_step.evidence_payload->'skill_execution_receipts' else '[]'::jsonb end
      ) r join public.lf_skill_selector_policy_v1 p on p.profile_code=e.target_code
        and p.skill_code=r->>'skill_code' and p.enabled
        and e.manifest#>>'{router_profile_handoff,channel}'=any(p.channels)
      where p.applicability_contract ? 'map_scope' and r#>>'{result,status}'='COMPLETED'
        and (input_step.evidence_payload#>>'{resolved_scope,resolution_status}'='RESOLVED'
          and input_step.evidence_payload#>>'{resolved_scope,module_code}'=p.applicability_contract#>>'{map_scope,module_code}'
          and input_step.evidence_payload#>>'{resolved_scope,entity_type}'=p.applicability_contract#>>'{map_scope,entity_type}'
          and exists (select 1 from public.lf_profile_skill_selection_receipt_v1 c
            where c.parent_execution_id=p_execution_id and c.profile_code=e.target_code
              and c.skill_run_id=r#>>'{result,skill_run_id}' and c.skill_code=p.skill_code
              and c.selection_evidence=r#>'{result,selection_receipt}'
              and c.selection_sha256=encode(sha256(convert_to(c.selection_evidence::text,'UTF8')),'hex'))
          and nullif(r#>>'{result,evidence_ref}','') is not null
          and semantic_result#>'{judge_v3_evidence,decision_checks,context_resolution_valid,source_refs}'
            ? (r#>>'{result,evidence_ref}')) is not true
    ) then
      hard:=hard||jsonb_build_array('semantic_judge_v2_not_pass');
    end if;`;
  assert.equal(trust.split(anchor).length,2);
  await db.exec(trust.replace(anchor,anchor+scopedReview));
  assert.equal((await judge(citedReview)).valid,false);
  await setScope(matched);
  assert.equal((await judge(bareReview)).valid,false);
  assert.equal((await judge(citedReview)).valid,true);
  assert.equal((await judge(review(['fixture://other']))).valid,false);
  await db.exec("update lf_profile_skill_selection_receipt_v1 set selection_sha256='invalid'");
  assert.equal((await judge(citedReview)).valid,false);
  await db.exec('ROLLBACK TO original');
  assert.equal(await pin(selectorName),initial);
  assert.equal(await pin(pinNames.trust),trustPin);
  assert.equal(await query('select count(*)::int value from lf_profile_skill_selection_receipt_v1'),0);
  await db.exec('ROLLBACK');
  console.log('LF_MAP_PLAN_JUDGE_PG17_PASS auto=2 explicit=1 review_negative=4 positive=1 rollback=true');
} catch (error) {
  console.error(error.message, error.where);
  process.exitCode=1;
} finally {
  await db.close();
}
