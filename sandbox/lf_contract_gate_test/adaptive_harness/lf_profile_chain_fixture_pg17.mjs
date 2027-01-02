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
function review(refs,hash=resultHash,authority=scopeHash) {
  const result={verdict:'PASS_REVIEWED_CURRENT_CONTEXT',candidate_sha256:hash,scope_packet_sha256:authority,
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

// The upstream scope is a fixture. The packet, its PostgreSQL digest and
// the proposed 40/80 evidence go through the published V2 branches.
export async function recordInput(db,parent,receipt,scope) {
  const query=async (sql,params)=>(await db.query(sql,params)).rows[0].value;
  const request=await query("SELECT manifest#>>'{router_profile_handoff,literal_request}' value FROM lf_operation_execution WHERE execution_id=$1",[parent]);
  const packet={packet_version:'LF_SCOPE_AUTHORITY_PACKET_V1',execution_id:parent,
    subject_ref:'supabase://public.lf_operation_execution/'+parent+'#manifest',
    canonicalization_rule:'POSTGRES_JSONB_TEXT_UTF8_SHA256_V1',
    authorized_requirements:[{request}],constraints:['READ_ONLY'],forbidden_changes:['PRODUCTION_WRITE']};
  const hash=await query("SELECT encode(sha256(convert_to($1::jsonb::text,'UTF8')),'hex') value",[packet]);
  packet.sha256='sha256:'+hash;
  const payload={scope_authority_packet:packet,scope_authority_packet_sha256:packet.sha256,
    skill_execution_receipts:[receipt],resolved_scope:scope};
  const validate=data=>query("SELECT public.lf_profile_execution_trust_validation_v2($1,'input_validate',$2::jsonb) value",[parent,data]);
  const mismatch={...packet,authorized_requirements:[{request:'OTRO'}]};
  assert.equal((await validate({...payload,scope_authority_packet:mismatch})).valid,false);
  const approved=await validate(payload);
  assert.equal(approved.valid,true,JSON.stringify(approved));
  await db.query(`INSERT INTO lf_operation_execution_steps(execution_id,step_id,status,evidence_payload,step_order)
    VALUES ($1,'input_validate','STEP_PASS_WITH_EVIDENCE',$2::jsonb,40)`,[parent,payload]);
  return hash;
}

export async function checkReport(db,parent,profileCode,hash,scopeDigest) {
  const report={execution_id:parent,profile_code:profileCode,result:'PASS_REVIEWED_CURRENT_CONTEXT',
    no_write_performed:true,candidate_sha256:hash,scope_packet_sha256:scopeDigest};
  const verify=async data=>(await db.query(
    "SELECT public.lf_profile_execution_trust_validation_v2($1,'report_output',$2::jsonb) value",
    [parent,data])).rows[0].value;
  for (const change of [{profile_code:'OTHER'},{execution_id:'OTHER'},{no_write_performed:false},
      {candidate_sha256:'0'.repeat(64)},{scope_packet_sha256:'0'.repeat(64)},{result:'BLOCKED'}]) {
    assert.equal((await verify({...report,...change})).valid,false,JSON.stringify(change));
  }
  // The step-80 report still has the original identifiers and digests.
  // Mutate only a predecessor inside a rolled-back counterexample.
  for (const change of [
    "UPDATE lf_operation_execution_steps SET evidence_payload=jsonb_set(evidence_payload,'{scope_authority_packet,authorized_requirements}','[]') WHERE step_order=40",
    "UPDATE lf_operation_execution_steps SET evidence_payload=evidence_payload-'profile_output' WHERE step_order=50",
    "UPDATE lf_operation_execution_steps SET evidence_payload=jsonb_set(evidence_payload,'{semantic_judge_result,judge_v3_evidence,source_refs}','[]') WHERE step_order=70",
    "UPDATE lf_skill_invocation_v1 SET output='{}' WHERE status='COMPLETED'"
  ]) {
    await db.exec('SAVEPOINT prior_change');
    await db.exec(change);
    const failed=await verify(report);
    assert.equal(failed.valid,false,change);
    assert.ok(failed.details.hard_fails.includes('SKILL_OUTPUT_READBACK_80_NOT_BOUND'));
    await db.exec('ROLLBACK TO prior_change; RELEASE prior_change');
  }
  const approved=await verify(report);
  assert.equal(approved.valid,true,JSON.stringify(approved));
  await db.query(`INSERT INTO lf_operation_execution_steps(execution_id,step_id,status,evidence_payload,step_order)
    VALUES ($1,'report_output','STEP_PASS_WITH_EVIDENCE',$2::jsonb,80)`,[parent,report]);
  const saved=await db.query(`SELECT step_order,evidence_payload FROM lf_operation_execution_steps
    WHERE execution_id=$1 AND status='STEP_PASS_WITH_EVIDENCE' AND step_order IN (40,50,70,80)
    ORDER BY step_order`,[parent]);
  assert.deepEqual(saved.rows.map(r=>r.step_order),[40,50,70,80]);
  const [input,output,decision,recorded]=saved.rows.map(r=>r.evidence_payload);
  assert.deepEqual(recorded,report);
  assert.equal(input.scope_authority_packet_sha256,'sha256:'+recorded.scope_packet_sha256);
  assert.equal(output.candidate_digest,'sha256:'+recorded.candidate_sha256);
  assert.equal(decision.semantic_judge_result.candidate_sha256,recorded.candidate_sha256);
  return {steps:[40,50,70,80],scope_sha256:scopeDigest,report_rejections:6,predecessor_rejections:4,no_write:true};
}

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
      ('EJECUCION_PERFIL_LF','semantic_judge','ACTIVE_ENFORCEMENT','STEP_PASS_WITH_EVIDENCE'),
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

export function publishedInvoker() {
  // Three unique deltas from the PG17 baseline to the current prosrc.
  let invoker=readFileSync(new URL('../nucleo_ci/skill_invoke_live_pg17.sql',import.meta.url),'utf8');
  const [,oldPolicy,newPolicy]=r09.match(/old text:=\$old\$([\s\S]*?)\$old\$;\s*revised text:=\$new\$([\s\S]*?)\$new\$;/);
  for (const [anchor,replacement] of [
    [oldPolicy,newPolicy],
    ["            'child_execution_id',v_prior.child_execution_id,",
     "            'child_execution_id',v_prior.child_execution_id,\n            'retired_on_open',private.lf_operation_retired_on_open_v1(v_prior.child_execution_id),"],
    ["      'output',v_out,'evidence_ref',v_ev,'child_execution_id',v_child,",
     "      'output',v_out,'evidence_ref',v_ev,'child_execution_id',v_child,\n      'retired_on_open',private.lf_operation_retired_on_open_v1(v_child),"]
  ]) {
    assert.equal(invoker.split(anchor).length,2,anchor);
    invoker=invoker.replace(anchor,replacement);
  }
  return invoker;
}

// Savepoint-local dependencies of the published invoker. Write branches
// and unrelated child checks stay inert across all read-only providers.
export async function installPublishedInvoker(db) {
  await db.exec(`
    ALTER TABLE lf_operation_execution ADD request_sha256 text, ADD created_by_execution_id text;
    ALTER TABLE lf_skill_invocation_v1 ADD input_sha256 text, ADD child_execution_id text;
    CREATE TABLE lf_profile_write_authority_v1(profile_code text,operation_code text,status text);
    CREATE FUNCTION private.lf_component_handoff_requested_v1(jsonb) RETURNS boolean LANGUAGE sql AS $$SELECT false$$;
    CREATE FUNCTION private.lf_operation_retired_on_open_v1(text) RETURNS boolean LANGUAGE sql AS $$SELECT false$$;
    ${r09.match(/CREATE FUNCTION private\.lf_r06_bound_subscription_v1[\s\S]*?\$f\$;/)[0]}
    ${publishedInvoker()}
  `);
  const pin=async signature=>(await db.query("SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') value FROM pg_proc WHERE oid=$1::regprocedure",[signature])).rows[0].value;
  assert.equal(await pin('public.lf_skill_invoke_v1(text,text,jsonb)'),
    '929ce17bf76edfe8901b24e6436e8601baee378b6614356c3b3603674d23db7c');
}

// Installed only inside the caller's map savepoint. Restore the published
// invoker and read-only producer over synthetic metadata, with no Router call.
export async function installMapProvider(db,parent) {
  const request='Revisar el mapa AS-IS de LF B2B_CARGAS / UPLOAD_BATCH';
  const query=async (sql,args=[]) => (await db.query(sql,args)).rows[0].value;
  const pin=signature=>query("SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') value FROM pg_proc WHERE oid=$1::regprocedure",[signature]);
  const admission=read('20261219043500_lf_process_flow_map_readonly_admission_v1');
  const handler=admission.match(/CREATE FUNCTION public\.lf_skill_h_lf_process_flow_map_v1[\s\S]*?END \$handler\$;/)[0];
  const catalog=admission.slice(admission.indexOf('INSERT INTO public.lf_skill_catalog_v1('),
    admission.indexOf('INSERT INTO public.lf_skill_selector_policy_v1('));
  const contract=JSON.parse(admission.match(/'({[^'\n]*"map_scope"[^'\n]*})'::jsonb/)[1]);
  assert.deepEqual(contract.map_scope,{...map,maximum_rows_per_source:1000});
  await installPublishedInvoker(db);
  await db.exec(`
    ALTER TABLE lf_skill_catalog_v1 ADD description text;
    ALTER TABLE lf_skill_selection_registry_v1 ADD source_kind text;
    DELETE FROM lf_skill_catalog_v1 WHERE skill_code='${skill}';
    DELETE FROM lf_skill_selection_registry_v1 WHERE skill_code='${skill}';
    ${catalog}
    -- Doubles for upstream admission and unrelated child/write branches.
    CREATE FUNCTION public.lf_router_profile_execution_handoff_validate_v1(jsonb,text,text) RETURNS jsonb
      LANGUAGE sql AS $$SELECT jsonb_build_object('valid',(
        $3='${profile}' AND $1->>'channel'='OPERACIONES' AND $2='${request}'
        AND $1->>'request_sha256'=encode(sha256(convert_to($2,'UTF8')),'hex')) IS TRUE)$$;
    CREATE SCHEMA lf_ops;
    CREATE TABLE lf_ops.pantallas(module_code text,codigo text,nombre text,descripcion text,estado text,allowed_profiles jsonb);
    INSERT INTO lf_ops.pantallas VALUES
      ('B2B_CARGAS','B2B-CARGA-002','Revisión','La mesa de operaciones revisa cada carga antes de su aceptación.','VIGENTE','["REVISOR"]'),
      ('B2B_CARGAS','B2B-CARGA-001','Envío','El operador registra el lote y lo envía a revisión.','VIGENTE','["OPERADOR"]');
    CREATE TABLE lf_ops.estados_transiciones(entity_type text,transition_code text,from_state_code text,
      to_state_code text,action_code text,required_permission_code text,requires_comment boolean,
      requires_idempotency_key boolean,audit_required boolean,status text);
    INSERT INTO lf_ops.estados_transiciones VALUES
      ('UPLOAD_BATCH','B2B-REVISION','EN_REVISION','ACEPTADO','ACEPTAR','REVISAR_CARGA',true,true,true,'VIGENTE'),
      ('UPLOAD_BATCH','B2B-ENVIO','REGISTRADO','EN_REVISION','ENVIAR','ENVIAR_CARGA',false,true,true,'VIGENTE');
    ${handler}
  `);
  assert.equal(await pin('public.lf_skill_h_lf_process_flow_map_v1(jsonb)'),
    '0a8d420d629c90b360dd68dded0ad9ef4bacaf8d7de02a87eeb37a5bb6be1334');
  // Admission binds a different profile. Keep the fixture association for
  // Process Architect and use only the published applicability contract.
  await db.query('UPDATE lf_skill_selector_policy_v1 SET applicability_contract=$1::jsonb WHERE profile_code=$2 AND skill_code=$3',
    [contract,profile,skill]);
  await db.query(`WITH req AS (SELECT encode(sha256(convert_to($2,'UTF8')),'hex') AS digest)
    UPDATE lf_operation_execution SET request_sha256=req.digest,
      manifest=jsonb_build_object('router_profile_handoff',jsonb_build_object(
        'business','LF','channel','OPERACIONES','literal_request',$2::text,'request_sha256',req.digest,
        'effect_authority',false),'read_only',true,'no_write',true,'promotion_allowed',false)
    FROM req WHERE execution_id=$1 AND target_code=$3`,[parent,request,profile]);
  const {source_ref,source_revision}=(await db.query(`SELECT source_ref,source_revision
    FROM lf_skill_selection_registry_v1 WHERE skill_code=$1 AND descriptor_status='CURRENT'`,[skill])).rows[0];
  assert.equal(source_revision,'gitblob:5a7dd4d2bd7b3f52c5a36eb82e530d825e9cd740');
  const decision={...selection,descriptor_revisions:{[skill]:source_revision},evidence_refs:[source_ref]};
  // Exercise the published pre-40 branch. Only the upstream scope resolution
  // is synthetic. No step 40 or selection receipt exists while planning.
  const spec=r09.match(/CREATE OR REPLACE FUNCTION public\.lf_profile_native_spec_contract_v1[\s\S]*?\$function\$;/)[0];
  const bridge=source[3].match(/      v_skill_input:=jsonb_build_object\(\s*'execution_id',p_execution_id,[\s\S]*?v_skill_result:=public\.lf_profile_skill_invoke_selected_v1\([\s\S]*?\);/)[0];
  await db.exec(`
    DROP FUNCTION public.lf_profile_native_spec_contract_v1(text,text,text);
    ${spec}
    ALTER TABLE lf_operation_execution_steps ADD evidence_ref text;
    CREATE TEMP TABLE map_input AS SELECT execution_id,evidence_payload AS data
      FROM lf_operation_execution_steps WHERE step_id='input_validate';
    DELETE FROM lf_operation_execution_steps WHERE step_id='input_validate';
    INSERT INTO lf_operation_execution_steps(execution_id,step_id,status,step_order,evidence_ref)
      SELECT execution_id,'profile_source_read','STEP_PASS_WITH_EVIDENCE',30,'fixture://profile-source'
      FROM map_input;
    CREATE FUNCTION public.lf_profile_execution_input_validate_v1(text,text,text,jsonb)
    RETURNS jsonb LANGUAGE sql STABLE AS $input$
      SELECT data||'{"status":"READY"}'::jsonb FROM pg_temp.map_input
      WHERE execution_id=$1 AND $2=$4->>'literal_request' AND $3='fixture://profile-source'
    $input$;
    CREATE FUNCTION pg_temp.invoke_map(p_execution_id text,v_skill_code text,override_input jsonb)
    RETURNS jsonb LANGUAGE plpgsql AS $invoke$
    DECLARE e lf_operation_execution%ROWTYPE; v_handoff jsonb; v_input jsonb;
            v_skill_input jsonb; v_skill_result jsonb;
    BEGIN
      SELECT * INTO STRICT e FROM lf_operation_execution WHERE execution_id=p_execution_id;
      v_handoff:=e.manifest->'router_profile_handoff';
      SELECT public.lf_profile_execution_input_validate_v1(p_execution_id,v_handoff->>'literal_request',
        evidence_ref,v_handoff) INTO STRICT v_input FROM lf_operation_execution_steps
        WHERE execution_id=p_execution_id AND step_id='profile_source_read';
      ${bridge.replace('v_skill_result:=','v_skill_input:=v_skill_input||override_input; v_skill_result:=')}
      RETURN v_skill_result;
    END $invoke$;
  `);
  assert.equal(await query("SELECT public.lf_profile_native_spec_contract_v1($1,$2,'OPERACIONES') value",
    [profile,skill]),null);
  const prepareMap=async (scope,choice)=>{
    assert.equal(await query("SELECT count(*)::int value FROM lf_operation_execution_steps WHERE step_order=40"),0);
    await db.query("UPDATE map_input SET data=jsonb_set(data,'{resolved_scope}',$1::jsonb)",[scope]);
    await db.query(`UPDATE lf_operation_execution SET manifest=manifest||
      jsonb_build_object('executor_mode','GPT_NATIVE')||
      CASE WHEN $2::jsonb IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('skill_selection_decision',$2::jsonb) END
      WHERE execution_id=$1`,[parent,choice]);
  };
  const invokeMap=(override={})=>query('SELECT pg_temp.invoke_map($1,$2,$3::jsonb) value',[parent,skill,override]);
  const recordMap=async result=>recordInput(db,parent,{skill_code:skill,result},
    await query("SELECT data->'resolved_scope' value FROM map_input WHERE execution_id=$1",[parent]));
  return {prepareMap,invokeMap,recordMap,decision,request};
}

// Caller owns an isolated savepoint and a synthetic, unbound UI handoff.
// Only the source rows are invented. Never dispatch the returned next_action.
export async function installUIProvider(db,{profile,skill,parent}) {
  assert.equal(profile,'PERFIL-UI-ARCHITECT');
  const factory=skill==='SALY_CREATIVE_FACTORY';
  assert.ok(factory || skill==='SALY_VISUAL_CONTEXT_INVENTORY');
  const query=async (sql,args=[]) => (await db.query(sql,args)).rows[0].value;
  const pin=signature=>query("SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') value FROM pg_proc WHERE oid=$1::regprocedure",[signature]);
  const seed=read(factory?'20261130013116_lf_saly_creative_factory_router_skill_v1':
    '20261120030000_lf_saly_visual_context_inventory_skill_v1');
  const migration=factory?read('20261201013005_lf_saly_creative_factory_order_from_request_v1'):seed;
  const handler=migration.match(/CREATE (?:OR REPLACE )?FUNCTION public\.lf_skill_h_saly_\w+_v1[\s\S]*?\$handler\$;/)[0];
  const catalog=seed.slice(seed.indexOf('INSERT INTO public.lf_skill_catalog_v1'),
    seed.indexOf('INSERT INTO public.lf_skill_selector_policy_v1'));
  const binder=source[3].match(/CREATE OR REPLACE FUNCTION public\.lf_profile_skill_selection_run_bind_v1[\s\S]*?\$function\$;/)[0];
  await installPublishedInvoker(db);
  await db.exec(`
    CREATE SCHEMA saly;
    ALTER TABLE lf_operation_execution ADD updated_at timestamptz, ADD updated_by_execution_id text;
    ALTER TABLE lf_skill_catalog_v1 ADD description text;
    ALTER TABLE lf_skill_selection_registry_v1 ADD source_kind text;
    ${binder}
  `);
  // Supplied by the fixture inside this savepoint, before invocation.
  await db.query('DELETE FROM lf_skill_catalog_v1 WHERE skill_code=$1',[skill]);
  await db.query('DELETE FROM lf_skill_selection_registry_v1 WHERE skill_code=$1',[skill]);
  await db.exec(catalog);
  if (factory) {
    await db.exec(migration.match(/UPDATE public\.lf_skill_catalog_v1 SET input_required=[\s\S]*?;/)[0]);
    // Reflect the current registry row (pinned below), not its seed or a
    // newer Git revision. This does not qualify an unregistered descriptor.
    await db.query("UPDATE lf_skill_selection_registry_v1 SET source_revision=$2,descriptor=jsonb_set(descriptor,'{description}',to_jsonb($3::text)) WHERE skill_code=$1",
      [skill,'gitblob:e5fecbc3df0ad27d7afc20787f1f0a9cddbd06a8',
        'Genera la imagen (PNG) de un pedido gráfico SALY o LF autorizado, por el canal directo de render, en menos de 2 minutos y sin PR; cada negocio con su propia identidad.']);
    await db.exec(`
      CREATE TABLE saly.creative_render_authorizations_v1(order_id bigint primary key,item_id bigint,layout text);
      INSERT INTO saly.creative_render_authorizations_v1 VALUES (12,16,'FLOW_VERIFY_OTP_V1');
      CREATE TABLE saly.creative_renders_v1(id bigint primary key,order_id bigint,item_id bigint,layout text,
        created_at timestamptz,width int,height int,png_sha256 text,evidence_source text,render_receipt jsonb);
      INSERT INTO saly.creative_renders_v1 VALUES (7,12,16,'FLOW_VERIFY_OTP_V1','2026-01-01T00:00:00Z',
        390,844,repeat('d',64),'EDGE_COMPUTED_FROM_BYTES',jsonb_build_object('sha256',repeat('d',64),'width',390,'height',844));`);
  } else {
    await db.exec(`
      CREATE TABLE saly.proyecto(id bigint primary key,codigo text);
      INSERT INTO saly.proyecto VALUES (1,'SALY-001'),(2,'OTHER');
      CREATE TABLE saly.v_identity_current(project_code text,element_code text,version_id bigint,version_number int,
        channel_code text,audience_code text,value_json jsonb,valid_from timestamptz,valid_to timestamptz);
      INSERT INTO saly.v_identity_current VALUES
        ('SALY-001','SURFACE',11,1,'APP','USER','{"hex":"#FFFFFF"}','2025-01-01T00:00:00Z',NULL),
        ('OTHER','FOREIGN',12,1,'APP','USER','{}','2025-01-01T00:00:00Z',NULL);
      CREATE TABLE saly.brand_assets(project_id bigint,id bigint,code text,version_number int,file_provider text,
        external_file_id text,sha256 text,approval_status text,approval_reference text,metadata jsonb,
        valid_from timestamptz,valid_to timestamptz);
      INSERT INTO saly.brand_assets
      SELECT project,id,code,1,'fixture','asset-'||id,repeat('a',64),state,'fixture://asset/'||id,'{}',
        '2025-01-01T00:00:00Z'::timestamptz,expiry
      FROM (VALUES (1,21,'LOGO','APPROVED',NULL::timestamptz),(2,22,'FOREIGN','APPROVED',NULL),
        (1,23,'PENDING','DRAFT',NULL),(1,24,'EXPIRED','APPROVED','2025-01-02T00:00:00Z')) a(project,id,code,state,expiry);`);
  }
  await db.exec(handler);
  const {handler_fn,source_ref,revision,descriptor_sha256}=(await db.query(`
    SELECT handler_fn,source_ref,source_revision AS revision,
      encode(sha256(convert_to(descriptor::text,'UTF8')),'hex') AS descriptor_sha256
      FROM lf_skill_catalog_v1 JOIN lf_skill_selection_registry_v1 USING(skill_code)
      WHERE skill_code=$1 AND descriptor_status='CURRENT' AND status='READY'
      AND input_required=ARRAY['execution_id'] AND effect='READ_ONLY'`,[skill])).rows[0];
  const handler_sha256=await pin('public.'+handler_fn+'(jsonb)');
  assert.equal(handler_sha256,factory?'a1a5abe0a26050fce39df4c320f3cf6d26e5195cc21154b9148acfe38a59e987':
    '40d0efc852fbd435eb780cce8182ff556f6de13cc5573f1098d469c82e7b5d99');
  assert.equal(await pin('public.lf_profile_skill_selection_run_bind_v1(text,jsonb,text)'),
    '6e3da3e6c436d5e47713fe588573bb9d4d4534c189c1d0851e2c2bd475e86344');
  assert.equal(descriptor_sha256,factory?'af44fb1cb7a4016c717cb94e07da7cee536ade9d27bb2ca1f8e43c1c2b440c2c':
    '293898781854b221369686f3adc123408a6fc79134a4e4e75fe1e40e61195b24');
  if (!factory) assert.equal(revision,'gitblob:3aa981f4b05c40abafb78917937429c6e5202a53');
  const request=await query(`UPDATE lf_operation_execution SET
    request_sha256=encode(sha256(convert_to(manifest#>>'{router_profile_handoff,literal_request}','UTF8')),'hex')
    WHERE execution_id=$1 AND target_code=$2 AND NOT manifest ? 'skill_selection_decision'
      AND manifest#>'{router_profile_handoff,effect_authority}'='false'::jsonb
    RETURNING manifest#>>'{router_profile_handoff,literal_request}' value`,[parent,profile]);
  const decision={selected_skill_codes:[skill],descriptor_revisions:{[skill]:revision},
    review_mode:'CURRENT_CONTEXT_REVIEW',reason:request,evidence_refs:[source_ref]};
  const bind=d=>query("SELECT public.lf_profile_skill_selection_run_bind_v1($1,$2::jsonb,$1) value",[parent,d]);
  // Git and the current registry differ for Factory. A Git blob alone cannot
  // stand in for a registered revision or confer approval on another version.
  const mismatch=factory?'gitblob:4d3b837cfd99e70ad969eadebe8cb661907829c6':'gitblob:'+'0'.repeat(40);
  const refused=await bind({...decision,descriptor_revisions:{[skill]:mismatch}});
  assert.equal(refused.blocking_code,'SKILL_SELECTION_SOURCE_STALE',JSON.stringify(refused));
  const bound=await bind(decision);
  assert.equal(bound.status,'BOUND',JSON.stringify(bound));
  assert.deepEqual(bound.selected_skill_codes,[skill]);
  const input={execution_id:parent};
  const reject=factory?[
    [{order_id:13},'SALY_CREATIVE_ORDER_ID_MISMATCH_REQUEST'],
    [{png_sha256:'d'.repeat(64)},'SALY_CREATIVE_CALLER_AUTHORITY_FORBIDDEN']
  ]:[
    [{output_type:'OTHER'},'SALY_INVENTORY_OUTPUT_TYPE_INVALID'],
    [{source_override:'OTHER'},'SALY_INVENTORY_CALLER_AUTHORITY_FORBIDDEN']
  ];
  for (const [override,code] of reject) {
    await db.exec('SAVEPOINT invalid_ui');
    const blocked=await query("SELECT public.lf_profile_skill_invoke_selected_v1($1,'PRODUCTO',$2,$3::jsonb,$4::jsonb) value",
      [parent,skill,{...input,...override},decision]);
    assert.equal(blocked.status,'BLOCKED',JSON.stringify(blocked));
    assert.equal(blocked.blocking_code,code,JSON.stringify(blocked));
    assert.equal(await query("SELECT count(*)::int value FROM lf_profile_skill_selection_receipt_v1 WHERE parent_execution_id=$1",[parent]),0);
    await db.exec('ROLLBACK TO invalid_ui; RELEASE invalid_ui');
  }
  return {decision,input,revision,handler_sha256,descriptor_sha256,
    rejected:[refused.blocking_code,...reject.map(([,code])=>code)]};
}
