// Same PG17 session and native validators. The providers, data and proposed
// reviews are fixtures. Exercise the existing receipt writer, late delivery,
// D06, V2 and 70 readback. Leave historical receipts untouched.
import {execFileSync} from 'node:child_process';
import {readFileSync,writeFileSync,mkdtempSync,unlinkSync,rmdirSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import assert from 'node:assert/strict';
import {review, receiptUri} from './lf_profile_chain_fixture_pg17.mjs';

const ui = 'PERFIL-UI-ARCHITECT';
const inventory = 'SALY_VISUAL_CONTEXT_INVENTORY';
const factory = 'SALY_CREATIVE_FACTORY';
const dataSkill = 'DATA_IMPACT_REVIEW';
const programSkill = 'PROGRAMMING_ANALYSIS_LF';
const ficha = 'c'.repeat(64);
const ref = receiptUri;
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
    output:{schema_version:'SALY_VISUAL_CONTEXT_INVENTORY_V0_1',
      business_code:'SALY',status:'SOURCE_INVENTORY_ONLY', image_generation_allowed:false,
      blocking_codes:['ACTIVE_STANDARD_NOT_RESOLVED']},
    candidate:{self_verdict:'NEEDS_INPUT', blocked:true,safe_assumptions_available:false, pipeline_action:'RETURN_TO_ORCHESTRATOR',
      missing_inputs:['Falta el estándar activo. El inventario devuelve SOURCE_INVENTORY_ONLY.'],
      candidate_review:{source_refs:[ref], source_inventory_status:'SOURCE_INVENTORY_ONLY', write_performed:false}},
    reject:[p=>{p.candidate_review.source_refs=[];},p=>{p.blocked=false;},
      p=>{p.safe_assumptions_available=true;},p=>{p.missing_inputs=['Falta otra fuente'];},p=>{p.candidate_review.write_performed=true;}]},
  {profile:ui, skill:factory,
    output:{schema_version:'SALY_CREATIVE_FACTORY_SKILL_RESULT_V1', status:'READY',effect:'READ_ONLY',
      order_id:12,item_id:16,layout:'FLOW_VERIFY_OTP_V1',evidence_rule:'EDGE_COMPUTED_FROM_BYTES',
      last_render:{render_id:7,png_sha256:'d'.repeat(64),width:390,height:844}},
    candidate:{decision_subject:'Marco de revisión del formulario',selected_visual_type:'Pantalla de verificación',
      base_color_or_surface:'#FFFFFF',density_limits:'Un formulario',depth_style:'Sin sombra',
      visual_weight:'El formulario ocupa el ancho disponible',relationship_to_main_element:'El botón queda al pie del formulario',
      hard_exclusions:['No generar una imagen nueva'],status:'CANDIDATE_READ_ONLY',
      deliverable_created:{component_tree:[{component_id:'otp',role:'form'}],states:[{component_id:'otp',state:'ready'}]},
      dimension_answers:[{dimension:'VISUAL',answer:'DEFINIDA',detail:'Se conserva el tamaño del PNG de referencia.',
        source_refs:[ref],defined_by:['UI_ARCHITECTURE'],blocks:[]}]},
    reject:[p=>{p.dimension_answers[0].source_refs=[ref,renderRef(33)];},
      p=>{p.dimension_answers[0].source_refs=[renderRef(7)];},p=>{p.dimension_answers[0].source_refs.push(renderRef(33));},
      p=>{p.size_or_coverage='414 × 896 px';},p=>{p.implementation_format='OTRA_RECETA';}]},
  {profile:'PERFIL-DATA-ARCHITECT-LF',skill:dataSkill,
    reject:[p=>{p.findings[1].skill_finding_refs=['DIR-01'];},
      p=>{p.evidence_map.find(e=>e.state==='RECIBO').supports=['F1'];},
      p=>{p.skill_runs[0].receipt_ref=ref+'-other';}]},
  {profile:'PERFIL-PROGRAMMING-ANALYSIS-LF',skill:programSkill,
    reject:[p=>{p.evidence_map[0].quote='Otra ficha '+('e'.repeat(64));},
      p=>{p.evidence_map[0].quote='Falsa huella '+ficha+'f';},
      p=>{p.findings[0].who_notices='Contabilidad';},p=>{p.findings[0].source_refs=[];}]}
];

// Policy projection verified by read-only catalog. The handler is a test
// double; the selector, native specification resolver and invoker are not.
const channels=['OPERACIONES','PRODUCTO','PROGRAMACION'];
const policy={
  [inventory]:['PRODUCTO','lf_skill_h_saly_visual_context_inventory_v1'],
  [factory]:['PRODUCTO','lf_skill_h_saly_creative_factory_v1'],
  [dataSkill]:['OPERACIONES','lf_skill_h_data_impact_review_v1','skills/data_impact_review/runtime/review.py',['execution_id','request','result','runtime']],
  [programSkill]:['PROGRAMACION','lf_skill_h_programming_analysis_v1','skills/programming_analysis/runtime/entregar.py',['execution_id','entrega','runtime']]
};

export async function qualifyConsumption(db,{query,judge},parent) {
  const results=[];
  const linked=proposed=>query("select private.lf_profile_skill_consumption_v1($1,'RUN-FIXTURE',$2::jsonb) value",
    [parent,proposed]);
  const digest=object=>query("select encode(sha256(convert_to($1::jsonb::text,'UTF8')),'hex') value",[object]);
  for (const {profile,skill,output:sample,candidate:template,reject} of examples) {
    let candidate=structuredClone(template);
    await db.exec('SAVEPOINT attribution');
    const [channel,handler,runtime,required_input]=policy[skill];
    const deferred=Boolean(runtime);
    const business=deferred?'LF':'SALY';
    const output=deferred?{skill_code:skill,business,schema_version:'LF_SKILL_NATIVE_REVIEW_OUTPUT_V1',
      result:skill===dataSkill?runReview({prepare:skill}):{skill_code:skill,business,
        status:'REVIEW_READY_WITH_FINDINGS',ficha_sha256:ficha,
        findings:[{kind:'PENDIENTE',owner:'Programador',count:1}]}}:structuredClone(sample);
    const handoff={business,channel,profile_code:profile,operation_code:'EJECUCION_PERFIL_LF',
      literal_request:skill===factory?'Revisar pedido gráfico 12':'Revisar '+skill};
    const decision=deferred?null:{selected_skill_codes:[skill],descriptor_revisions:{[skill]:'r1'},
      review_mode:'CURRENT_CONTEXT_REVIEW',reason:handoff.literal_request,evidence_refs:['fixture://descriptor']};
    const rule={evaluation:'PARENT_RUN_BUSINESS_EXACT',scope_evidence:'RUN_MANIFEST_ROUTER_PROFILE_HANDOFF',
      effect_authority:false,only_if_applicable:false,...(deferred?{
        selection_businesses:['LF','SALY'],native_spec_preparation:{runtime,required_input,
          preparation_owner:'SELECTED_NATIVE_PROFILE',request_schema:'LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1',
          next_action:'PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT',generic_auto_invoke:false}
      }:{selection_business:business})};
    await db.query("insert into lf_router_business_catalog_v1 values ('SALY','ENABLED')");
    await db.query('update lf_operation_execution set target_code=$1,manifest=$2::jsonb where execution_id=$3',
      [profile,{router_profile_handoff:handoff,...(decision?{skill_selection_decision:decision}:{})},parent]);
    await db.query('update lf_profile_selector_policy_v1 set profile_code=$1,channels=$2::text[]',
      [profile,profile===ui?['PRODUCTO','PROGRAMACION']:skill===dataSkill?channels:[channel]]);
    await db.query('update lf_profile_selection_registry_v1 set profile_code=$1',[profile]);
    await db.query("update lf_skill_selector_policy_v1 set profile_code=$1,skill_code=$2,applicability_contract=$3::jsonb,channels=$4::text[]",
      [profile,skill,rule,skill===dataSkill?channels:[channel]]);
    await db.query('update lf_skill_catalog_v1 set skill_code=$1,handler_fn=$2',[skill,handler]);
    if (skill===factory) {
      output.execution_id=parent;
      output.last_render.created_at='2026-01-01T00:00:00Z';
      await db.exec(`CREATE SCHEMA saly;
        CREATE TABLE saly.creative_renders_v1(id bigint primary key,order_id bigint,item_id bigint,layout text,
          created_at timestamptz,width int,height int,png_sha256 text,evidence_source text,render_receipt jsonb);
        INSERT INTO saly.creative_renders_v1 VALUES (7,12,16,'FLOW_VERIFY_OTP_V1','2026-01-01T00:00:00Z',
          390,844,repeat('d',64),'EDGE_COMPUTED_FROM_BYTES',jsonb_build_object('sha256',repeat('d',64),'width',390,'height',844));`);
    }
    await db.query('update lf_skill_selection_registry_v1 set skill_code=$1',[skill]);
    await db.query('insert into fixture_provider values ($1::jsonb)',[output]);
    const enter=()=>query("select private.lf_d06_validation_run_v1($1,'execute_profile','ENTER','{}','{}') value",[parent]);
    const reconcile=()=>query("select public.lf_profile_skill_reconcile_late_v1($1) value",[parent]);
    const set40=receipt=>db.query("update lf_operation_execution_steps set evidence_payload=jsonb_set(evidence_payload,'{skill_execution_receipts}',$1::jsonb) where execution_id=$2 and step_order=40",
      [JSON.stringify([receipt]),parent]);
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
    const result=await query("select public.lf_profile_skill_invoke_selected_v1($1,$3,$2,'{}',$4::jsonb) value",[parent,skill,channel,decision]);
    assert.equal(result.status,'COMPLETED',JSON.stringify(result));
    assert.equal(result.evidence_ref,'SKILLRUN:'+result.skill_run_id+':'+await digest(output));
    assert.equal(result.selection_receipt.channel,channel);
    assert.equal(result.selection_mode,deferred?'DETERMINISTIC_INPUT_UNIQUE':'SEMANTIC_DESCRIPTOR');
    if (deferred) {
      const delivered=await reconcile();
      assert.deepEqual(delivered.receipts,[{skill_code:skill,skill_run_id:result.skill_run_id,
        status:'COMPLETED', receipt_ref:result.evidence_ref, result:output,effect_authorized:false}]);
      assert.deepEqual(await reconcile(),delivered);
      const consumed=runReview({receipt:delivered.receipts[0]});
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
    const confirmed=await enter();
    assert.equal(confirmed.decision,'PRESERVE',JSON.stringify(confirmed));
    assert.equal(confirmed.effect_authority,false);
    const record=async (order,id,payload)=>db.query(
      'insert into lf_operation_execution_steps(execution_id,step_id,status,evidence_payload,step_order) values ($1,$2,$3,$4::jsonb,$5)',
      [parent,id,pass,payload,order]);
    const submit=async profile_output=>{
      const hash=await digest(profile_output);
      await record(50,'execute_profile',{profile_output,raw_output_sha256:hash,candidate_digest:'sha256:'+hash});
      return review(skill===factory?[result.evidence_ref,renderRef(result.output.last_render.render_id)]:[result.evidence_ref],hash);
    };
    for (const change of reject) {
      await db.exec('SAVEPOINT counter');
      const other=structuredClone(candidate);
      change(other);
      const proposed=await submit(other);
      const checked=await linked(proposed);
      assert.ok(checked.findings.includes('OUTPUT_USE_50_NOT_BOUND'),JSON.stringify(checked));
      if (skill===factory) assert.ok(checked.findings.includes('RENDER_USE_NOT_ATTESTED'));
      assert.equal((await judge(proposed)).valid,false);
      await db.exec('ROLLBACK TO counter; RELEASE counter');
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
    stale.semantic_judge_result.judge_v3_evidence.decision_checks.context_resolution_valid.source_refs=[ref+'-other'];
    assert.equal((await judge(stale)).valid,false);
    results.push({skill,channel,business,deferred,linked:true,
      refused:reject.length+mismatches.length+1+Number(skill===factory || deferred),
      ...Object.fromEntries(['supported_path','output_sha256','candidate_sha256','selection_sha256']
        .map(key=>[key,readback[key]]))});
    await db.exec('ROLLBACK TO attribution; RELEASE attribution');
  }
  return results;
}
