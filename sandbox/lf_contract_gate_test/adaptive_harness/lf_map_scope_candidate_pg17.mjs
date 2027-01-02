// PG17 sandbox regression using the five pinned bodies from #8632. The six
// cases model observed scope shapes. No historical receipt is replayed as new.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {installProfile,review,selection,skill,map,matched,receiptUri} from './lf_profile_chain_fixture_pg17.mjs';

const {PGlite}=await import(pathToFileURL(resolve(process.argv[2], 'index.js')));
const db=new PGlite();
const sql=readFileSync(new URL('./lf_map_scope_candidate_v1.sql',import.meta.url),'utf8');
const request='Mapa AS-IS de LF B2B_CARGAS / UPLOAD_BATCH';
const moduleScope={target_type:'MODULE',resolution_status:'UNRESOLVED',target_hint:'B2B_CARGAS / UPLOAD_BATCH'};
const screenScope={
  target_type:'PANTALLA',resolution_status:'RESOLVED',resolved_screen_code:'B2B-CARGA-002',
  screen_selection_request:{literal_request:request,candidate_screens:[{screen_code:'B2B-CARGA-002',module_code:map.module_code}]},
  screen_selection_result:{decision:'SELECTED',selected_screen_code:'B2B-CARGA-002'}
};
const byPurpose={...selection,evidence_refs:[{kind:'PURPOSE',skill_code:skill,source_revision:'r1',source_section:'description'}]};
const [purpose]=byPurpose.evidence_refs;
const [descriptor]=selection.evidence_refs;
const mixedRefs=[
  {source_revision:'stale'},{descriptor_revision:'stale'},{source_revision:null},
  {source_section:'invented'},{source_section:null},{kind:'invented'},
  {source_ref:'fixture://other'},{skill_code:'OTHER',source_ref:descriptor}
].flatMap(change=>[[descriptor,{...purpose,...change}],[{...purpose,...change},purpose]]);
const empty={selected_skill_codes:[],reason:'La solicitud no necesita el mapa'};
const wrong=[
  {target_type:'PROCESS',resolution_status:'UNRESOLVED',target_hint:'skill PROGRAMMING_ANALYSIS_LF'},
  {target_type:'RULE',resolution_status:'UNRESOLVED',target_hint:'ENF_PROFILE_CHILD_CLOSED'}
];
const legit=[
  [moduleScope,request,selection,'PROGRAMACION'],
  [moduleScope,request,selection,'OPERACIONES'],
  [screenScope,request,byPurpose,'OPERACIONES'],
  [{...moduleScope,target_hint:'LF B2B_CARGAS UPLOAD_BATCH'},'Revisar el caso UPLOAD_BATCH',selection,'OPERACIONES']
];
const invalid=[
  [{...matched,module_code:'OTHER'},request], [{...matched,entity_type:'OTHER'},request],
  [{...moduleScope,module_code:'OTHER'},request],[{...moduleScope,entity_type:'OTHER'},request],
  [{...moduleScope,target_hint:'OTHER / UPLOAD_BATCH'},request],
  [moduleScope,'Revisar UPLOAD_BATCH_EXTRA'],[moduleScope,'Otra solicitud'],
  [moduleScope,'Revisar OTRO_MODULO / UPLOAD_BATCH, sin cargar datos.'],
  [moduleScope,'Revisar otro_modulo/upload_batch'],
  [moduleScope,request+' y B2B_CARGAS / OTHER_ENTITY'],
  [moduleScope,request+' y LF / OTRO_MODULO / UPLOAD_BATCH'],
  [matched,'Revisar OTRO_MODULO / UPLOAD_BATCH'],
  [{...screenScope,resolved_screen_code:'OTHER'},request],[screenScope,'Revisar UPLOAD_BATCH'],
  [{...screenScope,screen_selection_request:{literal_request:request,candidate_screens:{}}},request],
  [matched,request,{...selection,review_mode:undefined}],
  [matched,request,{...selection,evidence_refs:null}],
  [matched,request,{...selection,evidence_refs:{}}],
  [matched,request,{...selection,reason:true}],
  [matched,request,{...selection,evidence_refs:[{...byPurpose.evidence_refs[0],source_section:'invented'}]}],
  [matched,request,{...selection,evidence_refs:[{...byPurpose.evidence_refs[0],kind:'invented'}]}],
  [matched,request,{...selection,evidence_refs:['fixture://other']}],
  [matched,request,{...selection,evidence_refs:[{...byPurpose.evidence_refs[0],source_revision:'stale'}]}],
  [matched,request,{...selection,descriptor_revisions:{[skill]:'old'}}]
];
// The full module/entity pair cannot override a conflicting screen binding.
// Additional screens in the catalog are fine, duplicate identities are not.
const screenLiteral='Revisar el flujo de esta pantalla.';
const [chosen]=screenScope.screen_selection_request.candidate_screens;
const foreign={...chosen,module_code:'OTRO_MODULO'};
const resolvedScreen={...screenScope,...map,screen_selection_request:{
  literal_request:screenLiteral,candidate_screens:[chosen,{...foreign,screen_code:'OTRA-001'}]}};
const rejectedScreens=['PANTALLA','SCREEN'].flatMap(target_type=>{
  const bound={...resolvedScreen,target_type};
  return [
    {...matched,target_type},
    {...bound,resolved_screen_code:'OTRA-001'},
    {...bound,screen_selection_result:{...bound.screen_selection_result,decision:'AMBIGUOUS'}},
    {...bound,screen_selection_request:{...bound.screen_selection_request,literal_request:'Otro pedido'}},
    ...[[foreign],[chosen,foreign],[chosen,chosen],[],{}].map(candidate_screens=>
      ({...bound,screen_selection_request:{literal_request:screenLiteral,candidate_screens}}))
  ];
}).concat([
  {...matched,resolved_screen_code:'AJENA-001'},
  {...resolvedScreen,target_type:'MODULE',resolved_screen_code:'AJENA-001'},
  {...resolvedScreen,target_type:'MODULE',screen_selection_request:{literal_request:screenLiteral,candidate_screens:[foreign]}}
]);
const setRequest=literal=>db.query("update lf_operation_execution set manifest=jsonb_set(manifest,'{router_profile_handoff,literal_request}',to_jsonb($1::text)) where execution_id='fixture'",[literal]);
const scenario=async action=>{
  await db.exec('SAVEPOINT scenario');
  try { await action(); } finally { await db.exec('ROLLBACK TO scenario; RELEASE scenario'); }
};

// Independent projection of the 14 policies / 24 declared channel pairs.
// Domain, tag, mode and effect are shared. Disabled exact scopes must still
// exclude the business-bound reference from every wildcard.
const subscriptions=[
  ["ACT-0051",["PRODUCTO","PROGRAMACION"],"STALE_SOURCE_CHANGED"],
  ["PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING",["PRODUCTO"],"CURRENT"],
  ["PERFIL-CX-TRUST-EXPERIENCE-ARCHITECT-LF-20260531",["PRODUCTO"],"CURRENT"],
  ["PERFIL-DATA-ARCHITECT-LF",["OPERACIONES","PRODUCTO","PROGRAMACION"],"CURRENT"],
  ["PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF",["OPERACIONES"],"CURRENT"],
  ["PERFIL-GAMIFICATION-SYSTEM-ARCHITECT",["PRODUCTO"],"STALE_SOURCE_CHANGED"],
  ["PERFIL-PROCESS-ARCHITECT-LF",["OPERACIONES"],"CURRENT"],
  ["PERFIL-PRODUCT-DIRECTOR-LF",["PRODUCTO"],"CURRENT"],
  ["PERFIL-PROGRAMMING-ANALYSIS-LF",["PROGRAMACION"],"CURRENT"],
  ["PERFIL-QUALITY-PACK",["PRODUCTO","PROGRAMACION","OPERACIONES"],"CURRENT"],
  ["PERFIL-SECURITY-ARCHITECT-LF",["OPERACIONES","PRODUCTO","PROGRAMACION"],"CURRENT"],
  ["PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF",["PRODUCTO","PROGRAMACION","OPERACIONES"],"CURRENT"],
  ["PERFIL-UI-ARCHITECT",["PRODUCTO","PROGRAMACION"],"CURRENT"],
  ["PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531",["PRODUCTO"],"CURRENT"]
];
// Keep the original 24 pairs for comparison. The additional subscription
// grants a read-only capability candidate, never an automatic map invocation.
const currentSubscriptions=subscriptions.map(([code,channels,status])=>
  [code,code==='PERFIL-PROCESS-ARCHITECT-LF'?[...channels,'PROGRAMACION']:channels,status]);
async function checkSubscriptions(query,policies,expected) {
  await db.exec(`
    DELETE FROM lf_skill_selector_policy_v1;
    DELETE FROM lf_profile_selector_policy_v1;
    DELETE FROM lf_profile_selection_registry_v1;
    INSERT INTO lf_skill_catalog_v1 SELECT code,'READY','READ_ONLY','EJECUCION_PERFIL_LF','fixture',
      ARRAY['execution_id','request'],NULL,NULL,NULL
      FROM unnest(ARRAY['TARGETED_EVIDENCE_ACQUISITION','SOURCE_RESOLUTION_REF']) code;
    INSERT INTO lf_skill_selection_registry_v1
      SELECT skill_code,'CURRENT','{"schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","tags":["UNIVERSAL"],"domain":"CAPABILITY",
        "native_spec_preparation":{"next_action":"PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT",
        "request_schema":"LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1","required_input":["execution_id","request"],
        "preparation_owner":"SELECTED_NATIVE_PROFILE","generic_auto_invoke":false}}','r2','fixture://subscription'
      FROM lf_skill_catalog_v1 WHERE handler_fn='fixture';
    INSERT INTO lf_skill_selector_policy_v1 VALUES ('PERFIL-UI-ARCHITECT','SOURCE_RESOLUTION_REF',
      ARRAY['PRODUCTO'],'SEMANTIC_OPTIONAL','EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],false,
      '{"selection_businesses":["LF","SALY"]}',false)`);
  for (const [code,channels,status] of policies) {
    await db.query('insert into lf_profile_selector_policy_v1 values ($1,$2)',[code,channels]);
    await db.query('insert into lf_profile_selection_registry_v1 values ($1,$2)',[code,status]);
    await db.query(`insert into lf_skill_selector_policy_v1 values ($1,'*',$2,'SEMANTIC_OPTIONAL',
      'EJECUCION_PERFIL_LF',array['READ_ONLY'],false,$3,true)`,
      [code,channels,{subscription:{channels,allowed_effects:['READ_ONLY'],domains:['CAPABILITY'],tags:['UNIVERSAL']}}]);
  }
  let stale=0,pending=0;
  for (const [code,channels,status] of policies) for (const channel of channels) {
    const context={profile_code:code,channel,step:'40',input:{execution_id:'fixture'}};
    const selected=await query('select public.lf_profile_skill_selection_prepare_context_v1($1,$2,null,$3) value',[code,channel,context]);
    if (status==='CURRENT') {
      assert.equal(selected.selection_status,'SKILL_SELECTION_PENDING_FINDING',code);
      assert.deepEqual(selected.skills,[]);
      assert.deepEqual(selected.skill_candidates.map(x=>x.skill_code),['TARGETED_EVIDENCE_ACQUISITION']);
      pending++;
    } else {
      assert.equal(selected.blocking_code,'SKILL_PROFILE_AUTHORITY_INVALID',code);
      stale++;
    }
  }
  assert.deepEqual([policies.length,pending,stale],[14,expected,3]);
  return {channels:pending+stale,pending,stale};
}

try {
  const {plan,invoke,judge,setScope,pin,query,initial,trustPin,selectorName,pinNames}=await installProfile(db);
  await db.exec('BEGIN; SAVEPOINT published');
  // An unrecognized predecessor cannot be repaired by matching edit anchors.
  await db.exec(`DO $test$ BEGIN EXECUTE replace(pg_get_functiondef(
      'public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)'::regprocedure),
      'DECLARE v_required','DECLARE  v_required'); END $test$`);
  await assert.rejects(db.exec(sql),/Map prerequisite drift/);
  await db.exec('ROLLBACK TO published');
  await db.exec(sql);
  const nextSelector=await pin(selectorName),nextTrust=await pin(pinNames.trust);
  const scopePin=await pin('private.lf_map_scope_match_v1(jsonb,jsonb,text,boolean)');
  await db.exec(`update lf_skill_selection_registry_v1 set descriptor=descriptor||
    '{"description":"Mapa de procesos","selection_evidence":[{"kind":"PURPOSE","source_section":"Purpose","value":"Mapa AS-IS"}]}'::jsonb`);
  assert.equal((await plan({...selection,selected_skill_codes:undefined})).blocking_code,'SKILL_SELECTION_LIST_SCHEMA_INVALID');
  assert.equal((await plan({...selection,selected_skill_codes:null})).blocking_code,'SKILL_SELECTION_LIST_SCHEMA_INVALID');
  for (const scope of wrong) await scenario(async()=>{
    await setScope(scope);
    // Even mentioning the identifiers in unrelated text cannot opt in.
    await setRequest(request);
    assert.equal((await plan(null)).skill_selection_status,'SKILL_SELECTION_PENDING_FINDING');
    assert.deepEqual((await plan(null)).skills,[]);
    assert.equal((await invoke(null)).blocking_code,'SKILL_NOT_SELECTED_BY_DB_POLICY');
    assert.equal((await invoke(selection)).blocking_code,'SKILL_APPLICABILITY_NOT_ATTESTED');
    assert.equal((await plan(empty)).status,'READY');
    assert.deepEqual((await plan(empty)).skills,[]);
    assert.equal(await query('select count(*)::int value from lf_skill_invocation_v1'),0);
    assert.equal(await query('select count(*)::int value from lf_profile_skill_selection_receipt_v1'),0);
  });
  for (const [scope,literal,decision=selection] of invalid) await scenario(async()=>{
    await setRequest(literal);
    await setScope(scope);
    if (decision===selection) {
      assert.equal((await plan(null)).skill_selection_status,'SKILL_SELECTION_PENDING_FINDING');
      assert.equal((await invoke(null)).status,'BLOCKED');
    }
    assert.equal((await invoke(decision)).status,'BLOCKED',JSON.stringify(scope));
    assert.equal(await query('select count(*)::int value from lf_skill_invocation_v1'),0);
    assert.equal(await query('select count(*)::int value from lf_profile_skill_selection_receipt_v1'),0);
  });
  for (const evidence_refs of mixedRefs) await scenario(async()=>{
    await setScope(matched);
    const decision={...selection,evidence_refs};
    assert.equal((await plan(decision)).blocking_code,'SKILL_APPLICABILITY_NOT_ATTESTED');
    assert.equal((await invoke(decision)).blocking_code,'SKILL_APPLICABILITY_NOT_ATTESTED');
    assert.equal(await query('select count(*)::int value from lf_skill_invocation_v1'),0);
    assert.equal(await query('select count(*)::int value from lf_profile_skill_selection_receipt_v1'),0);
  });
  await scenario(async()=>{
    await setScope(matched);
    const evidence_refs=[descriptor,{...purpose,source_ref:descriptor},
      {...purpose,skill_code:'OTHER',source_revision:'r2',source_ref:'fixture://other'}];
    const result=await invoke({...selection,evidence_refs});
    assert.equal(result.status,'COMPLETED');
    assert.deepEqual(result.selection_receipt.selection_evidence.evidence_refs,evidence_refs);
  });
  for (const scope of rejectedScreens) await scenario(async()=>{
    await setRequest(screenLiteral);
    await setScope(scope);
    assert.equal((await plan(null)).skill_selection_status,'SKILL_SELECTION_PENDING_FINDING',JSON.stringify(scope));
    assert.equal((await invoke(null)).blocking_code,'SKILL_NOT_SELECTED_BY_DB_POLICY');
    assert.equal((await invoke(selection)).blocking_code,'SKILL_APPLICABILITY_NOT_ATTESTED');
    assert.equal(await query('select count(*)::int value from lf_skill_invocation_v1'),0);
    assert.equal(await query('select count(*)::int value from lf_profile_skill_selection_receipt_v1'),0);
  });
  for (const target_type of ['PANTALLA','SCREEN']) {
    for (const decision of [null,selection]) await scenario(async()=>{
      await setRequest(screenLiteral);
      await setScope({...resolvedScreen,target_type});
      const result=await invoke(decision);
      assert.equal(result.status,'COMPLETED');
      assert.equal(result.selection_mode,decision?'SEMANTIC_DESCRIPTOR':'DETERMINISTIC_INPUT_UNIQUE');
    });
    await scenario(async()=>{
      await setRequest(request);
      await setScope({...screenScope,target_type,screen_selection_request:{
        literal_request:request,candidate_screens:[chosen,foreign]}});
      assert.equal((await invoke(selection)).blocking_code,'SKILL_APPLICABILITY_NOT_ATTESTED');
      await setScope({...screenScope,target_type});
      assert.equal((await invoke(selection)).status,'COMPLETED');
    });
  }
  for (const [scope,literal,decision,channel] of legit) await scenario(async()=>{
    await setRequest(literal);
    await setScope(scope);
    if (channel==='PROGRAMACION') {
      await db.exec(`
        UPDATE lf_operation_execution SET target_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF',
          manifest=jsonb_set(manifest,'{router_profile_handoff,channel}','"PROGRAMACION"') WHERE execution_id='fixture';
        UPDATE lf_skill_selector_policy_v1 SET profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF',channels=ARRAY['PROGRAMACION'];
        UPDATE lf_profile_selector_policy_v1 SET profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF',channels=ARRAY['PROGRAMACION'];
        UPDATE lf_profile_selection_registry_v1 SET profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF'`);
    }
    assert.equal((await plan(null)).skill_selection_status,'SKILL_SELECTION_PENDING_FINDING');
    const result=await query("select public.lf_profile_skill_invoke_selected_v1('fixture',$1,$2,'{}',$3::jsonb) value",[channel,skill,decision]);
    assert.equal(result.status,'COMPLETED',JSON.stringify(result));
    assert.equal(result.selection_mode,'SEMANTIC_DESCRIPTOR');
    assert.deepEqual(result.selection_receipt.selection_evidence.map_scope,map);
    await db.query("update lf_operation_execution_steps set evidence_payload=jsonb_set(evidence_payload,'{skill_execution_receipts}',$1::jsonb) where step_id='input_validate'",[[{skill_code:skill,result}]]);
    const output={process:{as_is:result.output.as_is},evidence_map:[{source_ref:result.evidence_ref,supports:['process.as_is'],quote:result.output.as_is}]};
    const hash=await query("select encode(sha256(convert_to($1::jsonb::text,'UTF8')),'hex') value",[output]);
    await db.query(`insert into lf_operation_execution_steps(execution_id,step_id,status,evidence_payload,step_order)
      values ('fixture','execute_profile','STEP_PASS_WITH_EVIDENCE',$1,50)`,[{candidate_digest:'sha256:'+hash,profile_output:output}]);
    assert.equal((await judge(review([receiptUri],hash))).valid,true);
    assert.equal((await judge(review(['fixture://scope'],hash))).valid,false);
    await setScope(wrong[0]);
    assert.equal((await judge(review([receiptUri],hash))).valid,false);
  });
  await scenario(async()=>{
    await setScope(matched);
    await setRequest(request+' con referencia al informe del 21/12/2026');
    const evidence_refs=[{...byPurpose.evidence_refs[0],source_section:'Purpose'}];
    assert.equal((await invoke({...selection,evidence_refs})).selection_mode,'SEMANTIC_DESCRIPTOR');
  });
  await scenario(async()=>{
    await setScope(matched);
    assert.equal((await invoke(null)).selection_mode,'DETERMINISTIC_INPUT_UNIQUE');
  });
  await scenario(async()=>{
    await db.exec("update lf_skill_selector_policy_v1 set applicability_contract=applicability_contract-'map_scope'");
    assert.equal((await invoke(null)).selection_mode,'DETERMINISTIC_INPUT_UNIQUE');
  });
  await scenario(async()=>{
    await db.exec("update lf_skill_selector_policy_v1 set selection_mode='DETERMINISTIC_REQUIRED'");
    await setScope(wrong[0]);
    assert.equal((await invoke(null)).status,'BLOCKED');
    await setScope(matched);
    assert.deepEqual((await invoke(null)).selection_receipt.selection_evidence.map_scope,map);
  });
  let current;
  await scenario(()=>checkSubscriptions(query,subscriptions,21));
  await scenario(async()=>{current=await checkSubscriptions(query,currentSubscriptions,22)});
  await db.exec('ROLLBACK TO published');
  assert.equal(await pin(selectorName),initial);
  assert.equal(await pin(pinNames.trust),trustPin);
  assert.equal(await query('select count(*)::int value from lf_skill_invocation_v1'),0);
  await db.exec('ROLLBACK');
  console.log('LF_MAP_SCOPE_CANDIDATE_PG17_PASS',JSON.stringify({wrong:wrong.length,explicit:legit.length,
    invalid:invalid.length,mixedRefs:mixedRefs.length,rejectedScreens:rejectedScreens.length,
    subscriptions:subscriptions.length,channels:24,current,scopePin,selector:nextSelector,trust:nextTrust,rollback:true}));
} catch(error) {
  console.error(error.stack,error.where,error.detail);
  process.exitCode=1;
} finally {
  await db.close();
}
