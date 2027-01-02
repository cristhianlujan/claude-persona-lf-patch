// Same PG17 session and native validators. The catalog data and proposed
// reviews are fixtures. Exercise the existing receipt writer, late delivery,
// D06, V2 and 70 readback. Leave historical receipts untouched.
import {execFileSync} from 'node:child_process';
import {readFileSync,writeFileSync,mkdtempSync,unlinkSync,rmdirSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import assert from 'node:assert/strict';
import {review,recordInput,checkReport,installUIProvider,installPublishedInvoker} from './lf_profile_chain_fixture_pg17.mjs';

const ui = 'PERFIL-UI-ARCHITECT';
const inventory = 'SALY_VISUAL_CONTEXT_INVENTORY';
const factory = 'SALY_CREATIVE_FACTORY';
const dataSkill = 'DATA_IMPACT_REVIEW';
const programSkill = 'PROGRAMMING_ANALYSIS_LF';
const foreign='SKILLRUN:RUN-OTHER:'+'e'.repeat(64);
const pass = 'STEP_PASS_WITH_EVIDENCE';

const runReview=input=>JSON.parse(execFileSync('python3',
  ['-B',fileURLToPath(new URL('./lf_profile_chain_native_reviews.py',import.meta.url))],
  {input:JSON.stringify(input),encoding:'utf8',timeout:15000}));

const renderRef=id=>'supabase://saly.creative_renders_v1/'+id;

function validateUI(candidate) {
  const binding=JSON.parse(readFileSync('profiles/ui_architect/contracts/runtime_binding.json','utf8'));
  assert.equal(binding.canonical_validator.path,'validators/runtime_validate.py');
  assert.equal(binding.semantic_utility.path,'validators/runtime_semantic_utility.py');
  const dir=mkdtempSync(join(tmpdir(),'lf-ui-'));
  const path=join(dir,'candidate.json');
  writeFileSync(path,JSON.stringify(candidate));
  try {
    const check=JSON.parse(execFileSync('python3',['-B','profiles/ui_architect/validators/validate_pack.py',path],
      {encoding:'utf8',timeout:15000}));
    assert.equal(check.canonical.status,'PASS');
    assert.equal(check.semantic.status,'PASS');
    return check.status;
  } finally {
    unlinkSync(path);
    rmdirSync(dir);
  }
}

const examples = [
  {profile:ui, skill:inventory,
    candidate:{self_verdict:'NEEDS_INPUT', blocked:true,safe_assumptions_available:false, pipeline_action:'RETURN_TO_ORCHESTRATOR',
      missing_inputs:['Falta el estándar activo. El inventario devuelve SOURCE_INVENTORY_ONLY.'],
      candidate_review:{source_refs:[], source_inventory_status:'SOURCE_INVENTORY_ONLY', write_performed:false}},
    reject:[p=>{p.candidate_review.source_refs=[];},p=>{p.blocked=false;},
      p=>{p.safe_assumptions_available=true;},p=>{p.missing_inputs=['Falta otra fuente'];},p=>{p.candidate_review.write_performed=true;},
      p=>{p.candidate_review.source_refs.push(foreign);}]},
  {profile:ui, skill:factory,
    candidate:{decision_subject:'Marco de revisión del formulario',selected_visual_type:'Pantalla de verificación',
      base_color_or_surface:'#FFFFFF',density_limits:'Un formulario',depth_style:'Sin sombra',
      visual_weight:'El formulario ocupa el ancho disponible',relationship_to_main_element:'El botón queda al pie del formulario',
      hard_exclusions:['No generar una imagen nueva'],status:'CANDIDATE_READ_ONLY',
      deliverable_created:{component_tree:[{component_id:'otp',role:'form'}],states:[{component_id:'otp',state:'ready'}]},
      dimension_answers:[{dimension:'VISUAL',answer:'DEFINIDA',detail:'Se conserva el tamaño del PNG de referencia.',
        source_refs:[],defined_by:['UI_ARCHITECTURE'],blocks:[]}]},
    reject:[p=>{p.dimension_answers[0].source_refs=[p.dimension_answers[0].source_refs[0],renderRef(33)];},
      p=>{p.dimension_answers[0].source_refs=[renderRef(7)];},p=>{p.dimension_answers[0].source_refs.push(renderRef(33));},
      p=>{p.size_or_coverage='414 × 896 px';},p=>{p.implementation_format='OTRA_RECETA';},
      p=>{p.dimension_answers.push({...p.dimension_answers[0],source_refs:[p.dimension_answers[0].source_refs[0],renderRef(33)]});}]},
  {profile:'PERFIL-DATA-ARCHITECT-LF',skill:dataSkill,
    reject:[p=>{p.findings[1].skill_finding_refs=['DIR-01'];},
      p=>{p.evidence_map.find(e=>e.state==='RECIBO').supports=['F1'];},
      p=>{p.skill_runs[0].receipt_ref=foreign;},
      p=>{p.findings[1].statement='Se ha cambiado la contraseña del operador.';},
      p=>{p.evidence_map.find(e=>e.state==='RECIBO').quote='Otra observación';},
      p=>{p.evidence_map.find(e=>e.state==='RECIBO').revision='0'.repeat(40);},
      p=>{p.findings[1].skill_finding_refs.push('DIR-01');}]},
  {profile:'PERFIL-PROGRAMMING-ANALYSIS-LF',skill:programSkill,
    reject:[p=>{p.evidence_map[0].quote='Otra ficha '+('e'.repeat(64));},
      p=>{p.evidence_map[0].quote+='f';},
      p=>{p.findings[0].who_notices='Contabilidad';},p=>{p.findings[0].source_refs=[];},
      p=>{p.delivery.find(x=>x.requirement_refs.includes('R3')).readiness='READY';},
      p=>{p.requirements.find(x=>x.id==='R3').finding_refs=[];},
      p=>{p.findings[0].statement='Otra conclusión sin pendiente.';},
      p=>{p.delivery.find(x=>x.requirement_refs.includes('R3')).waiting_for='Otra ficha';}]}
];

// Policy projection verified against the read-only catalog.
const channels=['OPERACIONES','PRODUCTO','PROGRAMACION'];
const policy={
  [inventory]:['PRODUCTO','lf_skill_h_saly_visual_context_inventory_v1'],
  [factory]:['PRODUCTO','lf_skill_h_saly_creative_factory_v1'],
  [dataSkill]:['OPERACIONES','lf_skill_h_data_impact_review_v1','skills/data_impact_review/runtime/review.py',['execution_id','request','result','runtime']],
  [programSkill]:['PROGRAMACION','lf_skill_h_programming_analysis_v1','skills/programming_analysis/runtime/entregar.py',['execution_id','entrega','runtime']]
};

// Native skill admission over fixture metadata. DDL lives in one savepoint
// and reproduces only the required read-only functions from the migrations.
async function installDeferredProvider(db,query,skill,parent) {
  const read=name=>readFileSync('supabase/migrations/'+name+'.sql','utf8');
  const core=read('20261222204928_lf_skill_enable_seguridad_datos_v1');
  const reader=read('20261229051236_lf_common_reader_digest_currentness_v1');
  const data=skill===dataSkill;
  const {input,source_revision}=runReview({prepare:skill});
  input.execution_id=parent;
  await installPublishedInvoker(db);
  await db.exec(`CREATE SCHEMA lf_ops; CREATE SCHEMA saly;
    ALTER TABLE lf_skill_catalog_v1 ADD description text;
    ALTER TABLE lf_skill_selection_registry_v1 ADD source_kind text;
    DELETE FROM lf_skill_catalog_v1;
    DELETE FROM lf_skill_selection_registry_v1;
    ${reader.match(/CREATE OR REPLACE FUNCTION private\.lf_rule_source_read_v1[\s\S]*?\$function\$;/)[0]}
    ${core.match(/CREATE FUNCTION private\.lf_skill_object_facts_v1[\s\S]*?\$facts\$;/)[0]}
    ${core.match(/CREATE FUNCTION private\.lf_skill_native_review_accept_v1[\s\S]*?\$accept\$;/)[0]}`);
  if (data) {
    const start=core.indexOf("INSERT INTO public.lf_skill_catalog_v1",core.indexOf("CREATE FUNCTION public.lf_skill_h_data_impact_review_v1"));
    await db.exec(`${core.match(/CREATE FUNCTION public\.lf_skill_h_data_impact_review_v1[\s\S]*?\$h\$;/)[0]}
      ${core.slice(start,core.indexOf('INSERT INTO public.lf_skill_selector_policy_v1',start))}
      ${read('20261222211432_lf_skill_seguridad_datos_selection_boundary_v1').match(/UPDATE public\.lf_skill_catalog_v1 c SET input_required=[\s\S]*?;/)[0]}
      CREATE TABLE lf_ops.empresas(company_id bigint primary key,company_code text unique not null,
        timezone text,duracion_equipo_dias int);
      CREATE TABLE lf_ops.cargas_ejemplo(load_id bigint primary key,company_id bigint not null,
        load_code text unique not null,total_records int not null,created_at timestamptz not null,
        idempotency_key text unique not null);
      CREATE TABLE lf_ops.errores_ejemplo(occurrence_id bigint primary key,trace_code text unique not null,
        load_id bigint,error_id bigint not null,occurred_at timestamptz not null);
      CREATE VIEW lf_ops.v_ejemplo_error_carga AS SELECT e.* FROM lf_ops.errores_ejemplo e
        JOIN lf_ops.cargas_ejemplo c USING(load_id);
      CREATE VIEW lf_ops.v_ejemplo_relaciones AS SELECT * FROM lf_ops.v_ejemplo_error_carga;`);
  } else {
    const handler=read('20261224164124_lf_skill_programming_analysis_handler_v1');
    const catalog=read('20261224165244_lf_skill_programming_analysis_connect_v1');
    await db.exec(`${handler.match(/CREATE FUNCTION public\.lf_skill_h_programming_analysis_v1[\s\S]*?\$h\$;/)[0]}
      ${catalog.slice(catalog.indexOf('INSERT INTO public.lf_skill_catalog_v1'),catalog.indexOf('DO $post$'))}
      CREATE TABLE saly.nucleo_nodos(codigo text);
      CREATE TABLE lf_ops.nucleo_nodos(codigo text);
      CREATE TABLE lf_ops.nucleo_regla_versiones(regla text,version int,hash text,module_code text);
      CREATE FUNCTION lf_ops.nucleo_reglas_efectivas_v1(text,timestamptz)
        RETURNS TABLE(regla text,version int) LANGUAGE sql AS $$
          SELECT regla,version FROM lf_ops.nucleo_regla_versiones WHERE module_code=$1$$;`);
    for (const migration of ['20261224190000_lf_programming_analysis_candidate_v07_v1',
        '20261230010831_lf_programming_analysis_runtime_pin_v1','20261230074836_lf_programming_analysis_incremental_pin_v1']) {
      await db.exec(read(migration).match(/DO \$fn\$[\s\S]*?END \$fn\$;/)[0]);
    }
    const moduleCode='PRESTAMOS_EJEMPLO';
    await db.query('INSERT INTO lf_ops.nucleo_nodos VALUES ($1)',[moduleCode]);
    await db.query("INSERT INTO lf_ops.nucleo_regla_versiones VALUES ('EJ-R1',1,$1,$2)",
      ['7a27f9417215fdd4f76bdb70703ca5998216f53fce3448deafe965836d3a4549',moduleCode]);
    assert.equal(source_revision,'gitblob:0b0e6eac8fa05342e6ec2c761051c65bf51f5827');
    await db.query('UPDATE lf_skill_selection_registry_v1 SET source_revision=$1 WHERE skill_code=$2',[source_revision,skill]);
  }
  const pin=signature=>query("SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') value FROM pg_proc WHERE oid=$1::regprocedure",[signature]);
  assert.equal(await pin('private.lf_rule_source_read_v1(text,text)'),'55ca5f21f9d60b253e6b56a50099eed9d043e521c24b2e93dc7262a4143a57a3');
  assert.equal(await pin('private.lf_skill_object_facts_v1(regclass)'),'76255579072ae32443a2404b367fcee558813c5cf40de47be8b5ff31140cb290');
  assert.equal(await pin('private.lf_skill_native_review_accept_v1(text,text,jsonb)'),'9ceac9c3d201270aed7011d3119c61ed6fd0e2d0184fc643da329c302157dfb8');
  const handler_sha256=await pin('public.'+policy[skill][1]+'(jsonb)');
  assert.equal(handler_sha256,data?'f1ba0a790b455fe8d6d2657af7a00e5479db1c971cdf6e52ce741a76d1c0bb28':
    '73afc1cfd2bb938cc89b65474a5a32e2d0f992a1b8df7e9d51dad671c743b197');
  const descriptor_sha256=await query(`SELECT encode(sha256(convert_to(descriptor::text,'UTF8')),'hex') value
      FROM lf_skill_selection_registry_v1 WHERE skill_code=$1 AND descriptor_status='CURRENT' AND source_revision=$2`,
    [skill,source_revision]);
  assert.equal(descriptor_sha256,data?'c4f7252c92756c955964711f09c2807962ee0081f9a0f7e47dafa3c59f922158':
    '74845cff252cdbf3922d1db3229a0c4ebdaa2cb9a78da00f439804cd5c2fee89');
  return {input,revision:source_revision,handler_sha256,descriptor_sha256};
}

export async function qualifyConsumption(db,{query,judge},parent,target) {
  const selected={ui,programacion:'PERFIL-PROGRAMMING-ANALYSIS-LF',datos:'PERFIL-DATA-ARCHITECT-LF'}[target];
  const scenarios=examples.filter(e=>e.profile===selected);
  assert.equal(scenarios.length,target==='ui'?2:1);
  const results=[];
  const digest=object=>query("select encode(sha256(convert_to($1::jsonb::text,'UTF8')),'hex') value",[object]);
  for (const {profile,skill,candidate:template,reject} of scenarios) {
    let candidate=structuredClone(template);
    await db.exec('SAVEPOINT attribution');
    await db.query("DELETE FROM lf_operation_execution_steps WHERE execution_id=$1 AND step_id='input_validate'",[parent]);
    const [channel,handler,runtime,required_input]=policy[skill];
    const deferred=Boolean(runtime);
    const business=deferred?'LF':'SALY';
    const handoff={business,channel,effect_authority:false,profile_code:profile,operation_code:'EJECUCION_PERFIL_LF',
      literal_request:({
        [factory]:'Revisar pedido gráfico 12',
        [inventory]:'Revisar el inventario visual de SALY sin generar imágenes.',
        [programSkill]:'Comprobar los pendientes de PRESTAMOS_EJEMPLO antes de programar.',
        [dataSkill]:'Revisar el riesgo de duplicar registros en el reporte de cargas por empresa y día.'
      })[skill]};
    const rule={evaluation:'PARENT_RUN_BUSINESS_EXACT',scope_evidence:'RUN_MANIFEST_ROUTER_PROFILE_HANDOFF',
      effect_authority:false,only_if_applicable:false,...(deferred?{
        selection_businesses:['LF','SALY'],native_spec_preparation:{runtime,required_input,
          ...(skill===programSkill?{guide:'docs/harness/consumo/analista_ficha.md'}:{}),
          preparation_owner:'SELECTED_NATIVE_PROFILE',request_schema:'LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1',
          next_action:'PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT',generic_auto_invoke:false}
      }:{selection_business:business})};
    await db.query("insert into lf_router_business_catalog_v1 values ('SALY','ENABLED')");
    await db.query('update lf_operation_execution set target_code=$1,manifest=$2::jsonb where execution_id=$3',
      [profile,{router_profile_handoff:handoff},parent]);
    await db.query('update lf_profile_selector_policy_v1 set profile_code=$1,channels=$2::text[]',
      [profile,profile===ui?['PRODUCTO','PROGRAMACION']:skill===dataSkill?channels:[channel]]);
    await db.query('update lf_profile_selection_registry_v1 set profile_code=$1',[profile]);
    await db.query("update lf_skill_selector_policy_v1 set profile_code=$1,skill_code=$2,applicability_contract=$3::jsonb,channels=$4::text[]",
      [profile,skill,rule,skill===dataSkill?channels:[channel]]);
    await db.query('update lf_skill_catalog_v1 set skill_code=$1,handler_fn=$2',[skill,handler]);
    await db.query('update lf_skill_selection_registry_v1 set skill_code=$1',[skill]);
    const provider=deferred?await installDeferredProvider(db,query,skill,parent):
      await installUIProvider(db,{profile,skill,parent});
    const enter=()=>query("select private.lf_d06_validation_run_v1($1,'execute_profile','ENTER','{}','{}') value",[parent]);
    const reconcile=()=>query("select public.lf_profile_skill_reconcile_late_v1($1) value",[parent]);
    let scopeDigest;
    const set40=async receipt=>{
      scopeDigest=await recordInput(db,parent,receipt);
    };
    const r09=readFileSync('supabase/migrations/20261227150000_lf_r09_reference_consumption_v1.sql','utf8');
    await db.exec(r09.match(/CREATE OR REPLACE FUNCTION public\.lf_profile_native_spec_contract_v1[\s\S]*?\$function\$;/)[0]);
    assert.equal(await query("select encode(sha256(convert_to(prosrc,'UTF8')),'hex') value from pg_proc where oid='public.lf_profile_native_spec_contract_v1(text,text,text)'::regprocedure"),
      'e656dadb4fc3ebae096d1e3f02c6f17123e82831f218fa76f4f72f8493983a5a');
    const spec=await query("select public.lf_profile_native_spec_contract_v1($1,$2,$3) value",[profile,skill,channel]);
    if (deferred) assert.deepEqual(spec.required_input,required_input);
    else assert.equal(spec,null);
    if (deferred) {
      await set40({skill_code:skill,status:'DEFERRED_NATIVE_SPEC_REQUIRED',effect_authorized:false});
      assert.equal((await enter()).decision,'CORREGIR');
    }
    const invoke=(input=provider.input)=>query("select public.lf_profile_skill_invoke_selected_v1($1,$3,$2,$5::jsonb,$4::jsonb) value",
      [parent,skill,channel,provider.decision??null,input]);
    if (deferred) {
      const rejected=[];
      for (const [expected,change] of [
        ['RUNTIME_NOT_CURRENT',x=>{x.runtime.blob_sha='a'.repeat(40);}],
        ...(skill===dataSkill?[
          ['FINDING_SOURCE_NOT_IN_REQUEST',x=>{x.result.findings[0].source_refs=['pg_catalog/lf_ops.other'];}],
          ['BUSINESS_MISMATCH',x=>{x.result.business='SALY';}]
        ]:[
          ['RULE_VERSION_DIFFERS',x=>{x.entrega.reglas[0].version++;}],
          ['FICHA_WITHOUT_REVIEW',x=>{x.entrega.juez.completo=false;}]
        ])
      ]) {
        await db.exec('SAVEPOINT rejected_delivery');
        const mutated=structuredClone(provider.input);
        change(mutated);
        const bad=await invoke(mutated);
        assert.equal(bad.status,'BLOCKED',JSON.stringify(bad));
        assert.ok(bad.output.faults.some(f=>f.code===expected),JSON.stringify(bad));
        assert.equal(await query('SELECT count(*)::int value FROM lf_profile_skill_selection_receipt_v1'),0);
        rejected.push(expected);
        await db.exec('ROLLBACK TO rejected_delivery; RELEASE rejected_delivery');
      }
      provider.rejected=rejected;
    }
    const result=await invoke();
    assert.equal(result.status,'COMPLETED',skill+JSON.stringify(result));
    const linked=proposed=>query("select private.lf_profile_skill_consumption_v1($1,$2,$3::jsonb) value",
      [parent,result.skill_run_id,proposed]);
    const output=result.output;
    if (!deferred) {
      assert.equal(result.selection_receipt.selection_evidence.descriptor_revision,provider.revision);
      assert.equal(result.next_action,'CONTINUE_PROFILE');
      const uri='supabase://public.lf_skill_invocation_v1/'+result.skill_run_id;
      if (skill===factory) {
        assert.equal(output.execution_id,parent);
        assert.equal(output.status,'READY');
        assert.equal(output.effect,'READ_ONLY');
        assert.equal(output.order_id,12);
        assert.equal(output.item_id,16);
        assert.equal(output.layout,'FLOW_VERIFY_OTP_V1');
        assert.equal(output.last_render.render_id,7);
        assert.equal(output.last_render.png_sha256,'d'.repeat(64));
        candidate.dimension_answers[0].source_refs.push(uri);
      } else {
        assert.equal(output.project_code,'SALY-001');
        assert.equal(output.transport_receipt.execution_id,parent);
        assert.deepEqual(output.transport_receipt.selected_skill_codes,[skill]);
        assert.deepEqual(output.effective_tokens.map(t=>t.element_code),['SURFACE']);
        assert.deepEqual(output.approved_assets.map(a=>a.code),['LOGO']);
        assert.equal(output.write_performed,false);
        assert.equal(output.image_generation_allowed,false);
        assert.equal(output.effect_authority,false);
        assert.ok(output.blocking_codes.includes('ACTIVE_STANDARD_NOT_RESOLVED'));
        candidate.candidate_review.source_refs.push(uri);
      }
    }
    assert.equal(result.evidence_ref,'SKILLRUN:'+result.skill_run_id+':'+await digest(output));
    assert.equal(result.selection_receipt.channel,channel);
    assert.equal(result.selection_mode,deferred?'DETERMINISTIC_INPUT_UNIQUE':'SEMANTIC_DESCRIPTOR');
    if (deferred) {
      const delivered=await reconcile();
      assert.deepEqual(delivered.receipts,[{skill_code:skill,skill_run_id:result.skill_run_id,
        status:'COMPLETED', receipt_ref:result.evidence_ref, result:output,effect_authorized:false}]);
      assert.deepEqual(await reconcile(),delivered);
      const output_text=await query('SELECT output::text value FROM lf_skill_invocation_v1 WHERE skill_run_id=$1',[result.skill_run_id]);
      const consumed=runReview({receipt:delivered.receipts[0],selection_receipt:result.selection_receipt,output_text});
      assert.equal(consumed.native.valid,true);
      assert.equal(consumed.candidate.business,business);
      candidate=consumed.candidate;
    } else {
      await set40({skill_code:skill,result});
      if (skill===factory) {
        const snapshot=result.output.last_render;
        candidate.implementation_format=result.output.layout;
        candidate.size_or_coverage=snapshot.width+' × '+snapshot.height+' px';
        candidate.dimension_answers[0].source_refs.push(renderRef(snapshot.render_id));
        await db.exec(`insert into saly.creative_renders_v1 values (33,12,16,'FLOW_VERIFY_OTP_V1',clock_timestamp(),
          390,844,repeat('e',64),'EDGE_COMPUTED_FROM_BYTES',jsonb_build_object('sha256',repeat('e',64),'width',390,'height',844))`);
      } else {
        candidate.candidate_review.source_inventory_status=result.output.status;
      }
      assert.equal(validateUI(candidate),'PASS');
    }
    const replay=await invoke();
    assert.equal(replay.replay,true);
    assert.equal(replay.skill_run_id,result.skill_run_id);
    assert.deepEqual(replay.output,result.output);
    assert.equal(await query('SELECT count(*)::int value FROM lf_skill_invocation_v1'),1);
    assert.equal(await query('SELECT count(*)::int value FROM lf_profile_skill_selection_receipt_v1'),1);
    const confirmed=await enter();
    assert.equal(confirmed.decision,'PRESERVE',JSON.stringify(confirmed));
    assert.equal(confirmed.effect_authority,false);
    const record=async (order,id,payload)=>db.query(
      'insert into lf_operation_execution_steps(execution_id,step_id,status,evidence_payload,step_order) values ($1,$2,$3,$4::jsonb,$5)',
      [parent,id,pass,payload,order]);
    const guard50=async profile_output=>{
      const hash=await digest(profile_output);
      return query("select public.lf_profile_execution_trust_validation_v2($1,'execute_profile',$2::jsonb) value",
        [parent,{profile_output,raw_output_sha256:hash,candidate_digest:'sha256:'+hash}]);
    };
    const submit=async profile_output=>{
      const hash=await digest(profile_output);
      await record(50,'execute_profile',{profile_output,raw_output_sha256:hash,candidate_digest:'sha256:'+hash});
      return review(skill===factory?[result.evidence_ref,renderRef(result.output.last_render.render_id)]:[result.evidence_ref],hash,scopeDigest);
    };
    const initial=await guard50(candidate);
    assert.equal(initial.valid,true,skill+JSON.stringify(initial));
    for (const change of reject) {
      await db.exec('SAVEPOINT counter');
      const other=structuredClone(candidate);
      change(other);
      const denied=await guard50(other);
      assert.equal(denied.valid,false,skill+' '+String(change));
      assert.ok(denied.details.hard_fails.includes('SKILL_OUTPUT_USE_50_NOT_BOUND'));
      // Exercise 70 separately by persisting the refused candidate only in
      // this counterexample savepoint.
      const proposed=await submit(other);
      const checked=await linked(proposed);
      assert.ok(checked.findings.includes('OUTPUT_USE_50_NOT_BOUND'),JSON.stringify(checked));
      if (skill===factory) assert.ok(checked.findings.includes('RENDER_USE_NOT_ATTESTED'));
      assert.equal((await judge(proposed)).valid,false);
      await db.exec('ROLLBACK TO counter; RELEASE counter');
    }
    for (const mode of ['duplicate','omitted']) {
      await db.exec('SAVEPOINT missing_input');
      await db.query(`UPDATE lf_operation_execution_steps
        SET evidence_payload=jsonb_set(evidence_payload,'{skill_execution_receipts}',CASE
          WHEN $1='duplicate' THEN (evidence_payload->'skill_execution_receipts')||
            (evidence_payload->'skill_execution_receipts') ELSE '[]'::jsonb END)
        WHERE step_id='input_validate'`,[mode]);
      if (mode==='omitted') await db.exec('DELETE FROM lf_profile_skill_selection_receipt_v1');
      assert.equal((await guard50(candidate)).valid,false,mode);
      assert.equal((await judge(await submit(candidate))).valid,false,mode);
      await db.exec('ROLLBACK TO missing_input; RELEASE missing_input');
    }
    const proposed=await submit(candidate);
    if (deferred) {
      const after=await reconcile();
      assert.deepEqual(after.receipts,[]);
      assert.equal(after.findings[0].finding_code,'SKILL_SELECTION_LATE_AFTER_STEP50');
    }
    if (skill===factory) {
      await db.exec("savepoint media_fixture; update saly.creative_renders_v1 set png_sha256=repeat('f',64) where id=7");
      assert.ok((await linked(proposed)).findings.includes('RENDER_USE_NOT_ATTESTED'));
      assert.equal((await judge(proposed)).valid,false);
      await db.exec('rollback to media_fixture; release media_fixture');
    }
    if (deferred) {
      // A timestamp adjustment alone must not retroactively admit a late
      // receipt. Only the same-run D06 retry with a blocked attempt qualifies.
      await db.exec(`savepoint retry_fixture;
        update lf_operation_execution_steps s set observed_at=i.created_at-interval '2 minutes',
         updated_at=clock_timestamp() from lf_skill_invocation_v1 i
         where s.execution_id=i.parent_execution_id and s.step_order=50`);
      assert.ok((await linked(proposed)).findings.includes('INVOCATION_TIME_NOT_BOUND'));
      assert.equal((await judge(proposed)).valid,false);
      await db.exec(`update lf_operation_execution_steps set evidence_payload=evidence_payload||
        jsonb_build_object('attempt_history',jsonb_build_array(jsonb_build_object(
          'outcome','BLOCKED','code','TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING',
          'at',observed_at+interval '1 minute','details',jsonb_build_object('d06_decision','REPAIR',
          'd06_receipt',repeat('a',64))))) where step_order=50`);
      assert.equal((await linked(proposed)).status,'PRECHECK_LINKED');
      assert.equal((await judge(proposed)).valid,true);
      await db.exec('rollback to retry_fixture; release retry_fixture');
    }
    const check=await linked(proposed);
    assert.equal(check.status,'PRECHECK_LINKED',JSON.stringify(check));
    const accepted=await judge(proposed);
    assert.equal(accepted.valid,true,JSON.stringify(accepted));
    assert.equal((await linked(null)).status,'BLOCKED');
    // Same output and digest, wrong invocation. Replace only one list
    // at a time so a correct citation elsewhere cannot mask the defect.
    const other=result.evidence_ref.replace(':'+result.skill_run_id+':',':RUN-OTHER:');
    assert.notEqual(other,result.evidence_ref);
    const wrong=skill===factory?[other,renderRef(result.output.last_render.render_id)]:[other];
    const mismatches=[
      e=>{e.source_refs=wrong;},
      e=>{e.resolved_context_refs=wrong;},
      e=>{e.decision_checks.context_resolution_valid.source_refs=wrong;},
      e=>{e.decision_checks.evidence_supported.source_refs=wrong;},
      e=>{e.decision_checks.evidence_supported.result='true';}
    ];
    if (skill===factory) mismatches.push(e=>{
      e.decision_checks.evidence_supported.source_refs=[result.evidence_ref,renderRef(33)];
    });
    mismatches.push(e=>{e.source_refs.push(foreign);},
      e=>{e.resolved_context_refs.push('supabase://public.lf_skill_invocation_v1/RUN-OTHER');},
      e=>{e.decision_checks.evidence_supported.source_refs.push('SKILLRUN:'+result.skill_run_id+':'+'0'.repeat(64));});
    if (skill===factory) mismatches.push(e=>{e.decision_checks.context_resolution_valid.source_refs.push(renderRef(33));});
    for (const mutate of mismatches) {
      const mixed=structuredClone(proposed);
      mutate(mixed.semantic_judge_result.judge_v3_evidence);
      assert.ok((await linked(mixed)).findings.includes('RECEIPT_70_NOT_BOUND'));
      assert.equal((await judge(mixed)).valid,false);
      await db.exec('SAVEPOINT inconsistent_review');
      await record(70,'semantic_judge',mixed);
      assert.ok((await linked(null)).findings.includes('RECEIPT_70_NOT_BOUND'));
      await db.exec('ROLLBACK TO inconsistent_review; RELEASE inconsistent_review');
    }
    await record(70,'semantic_judge',proposed);
    const readback=await linked(null);
    assert.equal(readback.status,'LINKED');
    assert.equal(readback.effect_authority,false);
    assert.equal(readback.output_sha256,await digest(output));
    assert.equal(readback.candidate_sha256,await digest(candidate));
    // An old 70 can never stand in for the proposed 70.
    const stale=structuredClone(proposed);
    stale.semantic_judge_result.judge_v3_evidence.decision_checks.context_resolution_valid.source_refs=[foreign];
    assert.equal((await judge(stale)).valid,false);
    const report=await checkReport(db,parent,profile,readback.candidate_sha256,scopeDigest);
    await db.query("UPDATE lf_operation_execution SET status='COMPLETED' WHERE execution_id=$1",[parent]);
    assert.deepEqual(await linked(null),readback);
    const rows=Object.values(await query("SELECT private.lf_profile_reviewed_execution_evidence_v1('reviewer',$1::jsonb) value",[{resolved_scope:parent}]));
    assert.deepEqual(rows.map(r=>r.step_order).sort(),[50,70]);
    assert.ok(rows.every(r=>r.candidate_sha256===readback.candidate_sha256));
    results.push({profile,skill,channel,business,deferred,linked:true,report,replay:true,handler_sha256:provider.handler_sha256,
      receipt_ref:result.evidence_ref,field_rejections:reject.length,receipt_rejections:2,review_rejections:mismatches.length,
      revision:provider.revision,descriptor_sha256:provider.descriptor_sha256,admission_rejections:provider.rejected,
      refused:reject.length+2+mismatches.length+1+Number(skill===factory || deferred),
      ...Object.fromEntries(['supported_path','output_sha256','candidate_sha256','selection_sha256']
        .map(key=>[key,readback[key]]))});
    await db.exec('ROLLBACK TO attribution; RELEASE attribution');
  }
  return results;
}
