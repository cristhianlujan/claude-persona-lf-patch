// PG17 setup derived from #8632 (341c3e99) and #8625 (699d8847).
// Only test catalog, upstream admission, base plan, provider and V1 are doubles.
// Exercise the published plan, invoker, receipt writer, V2 and evidence reader.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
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
  review_mode:'CURRENT_CONTEXT_REVIEW',reason:'Mapa AS-IS para el módulo solicitado',evidence_refs:['fixture://descriptor']};
const matched = {target_type:'MODULE',resolution_status:'RESOLVED',...map};
const resultHash='a'.repeat(64), scopeHash='b'.repeat(64);
const receiptUri='supabase://public.lf_skill_invocation_v1/RUN-FIXTURE';
const checks=['context_resolution_valid','evidence_supported','decision_resolves_objective','authority_resolution_valid',
  'constraints_preserved','claims_authorized','materiality_handled_correctly','tradeoff_defensible',
  'acceptance_detects_wrong_implementation','handoff_implementation_ready','counterfactual_trajectory'];
function review(refs,hash=resultHash) {
  const result={verdict:'PASS_REVIEWED_CURRENT_CONTEXT',candidate_sha256:hash,scope_packet_sha256:scopeHash,
    blocking_codes:[],unsupported_claims:[]};
  const common={...result,review_mode:'CURRENT_CONTEXT_REVIEW',model_call_count:0,reviewer_is_producer:true,producer_independence_proven:false};
  const decision_checks=Object.fromEntries(checks.map(key=>[key,{result:true,source_refs:refs}]));
  decision_checks.router_direct_consistency={result:'not_applicable',applicability:'ROUTER_ONLY'};
  return {unsupported_claims:[],semantic_judge_result:{...common,status:'PASS',validator_status:'PASS',result,
    judge_v3_evidence:{...common,router_direct_consistency:'NOT_TESTED',counterfactual_result:'PASS',
      source_refs:refs,resolved_context_refs:refs,decision_checks}}};
}
const files = ["20261114195500_lf_skill_optional_context_sticky_stage1_bounded_v1","20261116070000_lf_pigp_profile_ig_profile_repairs_v1","20261120171842_lf_native_skill_selection_pre40_v1","20261224052634_lf_creator_flexible_r09_v1","20261222001327_lf_profile_required_collections_v1","20261222035650_lf_f10_reference_business_scope_v1","20261223180000_lf_profile_deliverable_not_due_v1","20261224200000_lf_profile_dimensions_v1","20261228165000_lf_profile_dimensions_step50_gate_v1"];
const source = files.map(read);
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

export {profile,skill,map,matched,selection,receiptUri,scopeHash,review};

export async function installProfile(db, parent='fixture') {
  const query = async (sql,params=[]) => (await db.query(sql,params)).rows[0].value;
  const pin = signature => query("select encode(sha256(convert_to(prosrc,'UTF8')),'hex') value from pg_proc where oid=to_regprocedure($1)",[signature]);
  const selectorName = 'public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)';
  const pinNames = {
    plan:'public.lf_profile_execution_plan_for_run_v1(text,jsonb)',
    invoke:'public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)',
    trust:'public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'
  };
  const plan = async decision => query("select public.lf_profile_execution_plan_for_run_v1($2,$1::jsonb) value",[decision,parent]);
  const invoke = async decision => query("select public.lf_profile_skill_invoke_selected_v1($3,'OPERACIONES',$1,'{}'::jsonb,$2::jsonb) value",[skill,decision,parent]);
  const setScope = scope => db.query("update lf_operation_execution_steps set evidence_payload=jsonb_set(evidence_payload,'{resolved_scope}',$1::jsonb) where step_id='input_validate'",[scope]);
  const judge = async data => query("select public.lf_profile_execution_trust_validation_v2($2,'semantic_judge',$1::jsonb) value",[data,parent]);
  assert.match(await query("select current_setting('server_version') value"),/^17\./);
  await db.exec(`CREATE SCHEMA private;
    CREATE TABLE lf_profile_selector_policy_v1(profile_code text,channels text[]);
    CREATE TABLE lf_profile_selection_registry_v1(profile_code text,descriptor_status text);
    CREATE TABLE lf_skill_selector_policy_v1(profile_code text,skill_code text,channels text[],selection_mode text,required_operation text,allowed_effects text[],owner_decision_required boolean,applicability_contract jsonb,enabled boolean);
    CREATE TABLE lf_skill_catalog_v1(skill_code text,status text,effect text,required_operation text,handler_fn text,input_required text[],opener_fn text,child_caller text,runtime_slug text);
    CREATE TABLE lf_skill_selection_registry_v1(skill_code text,descriptor_status text,descriptor jsonb,source_revision text,source_ref text);
    CREATE TABLE lf_router_business_catalog_v1(business_code text,status text);
    CREATE TABLE lf_operation_execution(execution_id text,operation_code text,status text,target_code text,manifest jsonb,target_type text default 'PERFIL');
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
    CREATE TABLE lf_operation_execution_steps(execution_id text,step_id text,status text,evidence_payload jsonb,
      step_order int,observed_at timestamptz default clock_timestamp(),updated_at timestamptz,primary key(execution_id,step_id));
    CREATE TABLE lf_skill_invocation_v1(skill_run_id text primary key,parent_execution_id text,skill_code text,
      status text,profile_code text,output jsonb,evidence_ref text,created_at timestamptz default clock_timestamp(),blocking_code text);
    CREATE TABLE lf_operation_step_judge_bindings(operation_code text,step_id text,status text,clean_result_value text);
    CREATE TABLE plataforma.config_global(scope text,config_key text,value_type text,value_status text,valid_from timestamptz,config_value jsonb);
    CREATE TABLE lf_profile_skill_selection_receipt_v1(skill_run_id text primary key,parent_execution_id text,skill_code text,profile_code text,channel text,selection_mode text,selection_evidence jsonb,selection_sha256 text);
    CREATE FUNCTION public.lf_profile_execution_plan_v1(text,text,jsonb) RETURNS jsonb LANGUAGE sql AS
      $$SELECT jsonb_build_object('operation_code','EJECUCION_PERFIL_LF','steps',to_jsonb(array_fill(1,ARRAY[11])))$$;
    CREATE FUNCTION public.lf_profile_execution_trust_validation_v1(text,text,jsonb) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"valid":true}'::jsonb$$;
    CREATE FUNCTION public.lf_ig_step70_functional_train_auto_v1(text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"status":"BLOCKED"}'::jsonb$$;
    CREATE FUNCTION public.lf_j18_scope_requested_v1(jsonb) RETURNS boolean LANGUAGE sql AS $$SELECT false$$;
    CREATE FUNCTION private.lf_profile_dimensions_unanswered_v1(text,jsonb) RETURNS jsonb LANGUAGE sql AS $$SELECT '[]'::jsonb$$;
    CREATE TABLE fixture_provider(output jsonb NOT NULL);
    CREATE FUNCTION public.lf_skill_invoke_v1(text,text,jsonb) RETURNS jsonb LANGUAGE sql AS $$
      INSERT INTO lf_skill_invocation_v1(skill_run_id,parent_execution_id,skill_code,status,profile_code,output,evidence_ref)
      SELECT 'RUN-FIXTURE',$2,$1,'COMPLETED',target_code,
        coalesce((SELECT output FROM fixture_provider),jsonb_build_object('as_is','La carga registrada pasa a validación antes de su aplicación.',
          'source_refs',jsonb_build_array(
            jsonb_build_object('ref','supabase://lf_ops.pantallas?module_code=B2B_CARGAS'),
            jsonb_build_object('ref','supabase://lf_ops.estados_transiciones?entity_type=UPLOAD_BATCH')))),
        coalesce((SELECT 'SKILLRUN:RUN-FIXTURE:'||encode(sha256(convert_to(output::text,'UTF8')),'hex')
                    FROM fixture_provider),'${receiptUri}')
        FROM lf_operation_execution WHERE execution_id=$2
      ON CONFLICT (skill_run_id) DO UPDATE SET skill_run_id=excluded.skill_run_id
      RETURNING jsonb_build_object('status',status,'skill_run_id',skill_run_id,'evidence_ref',evidence_ref,
        'output',output,'effect_authorized',false)
    $$;
    INSERT INTO lf_operation_step_judge_bindings VALUES
      ('EJECUCION_PERFIL_LF','execute_profile','ACTIVE_ENFORCEMENT','STEP_PASS_WITH_EVIDENCE'),
      ('EJECUCION_PERFIL_LF','input_validate','ACTIVE_ENFORCEMENT','STEP_PASS_WITH_EVIDENCE');
    INSERT INTO lf_operation_execution_steps VALUES
      ('fixture','input_validate','STEP_PASS_WITH_EVIDENCE','{"scope_authority_packet_sha256":"sha256:${scopeHash}"}',40);`);
  for (const table of ['lf_operation_execution','lf_operation_execution_steps']) {
    await db.query(`UPDATE ${table} SET execution_id=$1 WHERE execution_id='fixture'`,[parent]);
  }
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
  // #8625: reconstruct the current receipt consumer; keep the actual plan.
  await db.exec(`CREATE TABLE lf_profile_skill_late_receipt_v1(parent_execution_id text,skill_code text,receipt_kind text);
    CREATE FUNCTION public.lf_profile_native_spec_contract_v1(text,text,text) RETURNS jsonb LANGUAGE sql AS
      $$SELECT '{"descriptor_revision":"r1"}'::jsonb$$;`);
  const scopeSource = read('20261222003254_lf_profile_skill_scope_v1');
  const patch = read('20261222212827_lf_profile_skill_auto_selected_receipt_v1');
  const original = scopeSource.match(/CREATE OR REPLACE FUNCTION public\.lf_profile_skill_reconcile_late_v1[\s\S]*?\$function\$\s*;/)[0];
  const repair = read("20261223152000_lf_profile_step50_repair_same_run_v1");
  const edits = [...(patch + repair.slice(repair.indexOf("  -- 4."))).matchAll(/\[\$o\$([\s\S]*?)\$o\$,\s*\$n\$([\s\S]*?)\$n\$\]/g)];
  assert.equal(edits.length, 4);
  let current = original;
  for (const [, oldText, newText] of edits) {
    assert.equal(current.split(oldText).length, 2);
    current = current.replace(oldText, newText);
  }
  await db.exec(current);
  assert.equal(await pin('public.lf_profile_skill_reconcile_late_v1(text)'), '432234d3e089035ccec0adfae81fe1ab1f199a877cd8df17340f2f49eb00ef4a');
  const reader = read('20261229051236_lf_common_reader_digest_currentness_v1');
  await db.exec(`CREATE TABLE lf_eventos(id int,created_by_execution_id text,payload jsonb);
    CREATE TABLE lf_policy_versions(policy_code text,policy_version text,policy_sha text,policy_payload jsonb);
    CREATE TABLE private.lf_evidence_resolver_registry_v1(resolver_id text,provider text,trust_level text,active boolean);
    CREATE TABLE lf_error_knowledge(codigo text,estado text,titulo text,prevencion text,validacion text);`);
  await db.exec(reader.match(/CREATE OR REPLACE FUNCTION private\.lf_profile_reviewed_execution_evidence_v1[\s\S]*?\$fn\$;/)[0]);
  await db.exec(`INSERT INTO lf_operation_execution VALUES
    ('reviewer','EJECUCION_PERFIL_LF','IN_PROGRESS','REVIEWER','{}')`);
  assert.equal(await pin('private.lf_profile_reviewed_execution_evidence_v1(text,jsonb)'),
    'a876df868ee3a6f371944875e10805d3d28231db822271a891f4ab21ad75da29');
  return {plan,invoke,judge,setScope,pin,query,initial,trustPin,selectorName,pinNames};
}
