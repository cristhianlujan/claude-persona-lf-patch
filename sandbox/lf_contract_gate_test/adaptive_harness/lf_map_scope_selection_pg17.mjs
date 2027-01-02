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
const choose = async (scope,decision=null) => query(
  "select public.lf_profile_skill_selection_prepare_context_v1($1,'OPERACIONES',$2::jsonb,$3::jsonb) value",
  [profile,decision,{profile_code:profile,channel:'OPERACIONES',step:'40',request_text:'fixture',
    input:{execution_id:'fixture',scope}}]);
const cases = [
  {target_type:'PROCESS',resolution_status:'UNRESOLVED'},
  {target_type:'RULE',resolution_status:'UNRESOLVED'},
  {target_type:'MODULE',resolution_status:'UNRESOLVED'},
  {target_type:'MODULE',resolution_status:'RESOLVED',module_code:map.module_code},
  {target_type:'MODULE',resolution_status:'RESOLVED',...map,entity_type:'OTHER'},
  {target_type:'MODULE',resolution_status:'RESOLVED',...map,module_code:'OTHER'},
  {target_type:'MODULE',resolution_status:'UNRESOLVED',...map},
  null
];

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
  for (const scope of cases.slice(0,2)) {
    assert.equal((await choose(scope)).skills[0].selection_mode,'DETERMINISTIC_INPUT_UNIQUE');
  }
  const matched = {target_type:'MODULE',resolution_status:'RESOLVED',...map};
  const direct = await choose(matched);
  const explicit = await choose({target_type:'PANTALLA',resolved_screen_code:'B2B-CARGA-002'},selection);
  assert.equal(explicit.skills[0].selection_mode,'SEMANTIC_DESCRIPTOR');
  const none = {selected_skill_codes:[],reason:'Sin mapa para este pedido'};
  const empty = await choose(cases[0],none);
  await db.exec('BEGIN; SAVEPOINT candidate');
  // The existing resolver already carries the policy. A unique input proves
  // technical eligibility only. Require a resolved pair for automatic use.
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
    const result = await choose(scope);
    assert.equal(result.selection_status,'SKILL_SELECTION_PENDING_FINDING');
    assert.deepEqual(result.skills,[]);
    assert.equal(result.skill_candidates[0].skill_code,skill);
    assert.equal(result.content_findings[0].remediation_action,'SUBMIT_SKILL_SELECTION');
  }
  assert.deepEqual(await choose(matched),direct);
  assert.deepEqual(await choose({target_type:'PANTALLA',resolved_screen_code:'B2B-CARGA-002'},selection),explicit);
  assert.deepEqual(await choose(cases[0],none),empty);
  assert.equal((await choose(matched,{...selection,descriptor_revisions:{[skill]:'old'}})).blocking_code,'SKILL_SELECTION_SOURCE_STALE');
  await db.exec("update lf_skill_selector_policy_v1 set applicability_contract=applicability_contract-'map_scope'");
  assert.deepEqual(await choose(cases[0]),direct);
  await db.exec('ROLLBACK TO candidate');
  assert.equal(await pin(selectorName),initial);
  assert.equal((await choose(cases[0])).skills[0].selection_mode,'DETERMINISTIC_INPUT_UNIQUE');
  await db.exec('ROLLBACK');
  console.log('LF_MAP_SCOPE_SELECTION_PG17_PASS original=2 pending=8 compatible=5 rollback=true');
} finally {
  await db.close();
}
