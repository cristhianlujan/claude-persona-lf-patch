// PG17, synthetic admissions and rule snapshot. The active fact, D06, the
// Núcleo evaluator and the implementation digest gates use published bodies.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const { PGlite } = await import(pathToFileURL(resolve(process.argv[2], 'index.js')));
const db = new PGlite();
const sources = ["20261223143727_lf_d06_required_skill_v1","20261226054500_lf_harness_p5_creator_read_evidence_v1","20261209213832_lf_nucleo_instancia_plataforma_v1","20261210121000_lf_nucleo_plataforma_aplicabilidad_autonoma_v1","20261217213147_lf_d06_live_validation_v1","20261208211000_lf_evaluator_independent_revision_v1","20261210030000_lf_harness_lifecycle_generic_v1"].map(name=>readFileSync('supabase/migrations/'+name+'.sql','utf8'));
const [factSource,runnerSource,nucleoSource,historicalSource,registrySource,digests,lifeSource] = sources;
const extract = (source,signature,delimiter) => {
  const start=source.indexOf(signature);
  const end=source.indexOf(delimiter+';',start+signature.length);
  assert.ok(start>=0 && end>start,signature);
  return source.slice(start,end+delimiter.length+1);
};
const original=extract(factSource,'CREATE FUNCTION private.lf_profile_required_skills_completed_v1(','$$');
const runner=extract(runnerSource,'CREATE OR REPLACE FUNCTION private.lf_d06_validation_run_v1(','$function$');
const name='private.lf_profile_required_skills_completed_v1';
const query=async (sql,args=[]) => (await db.query(sql,args)).rows[0].value;
const digest=async signature=>query("select encode(sha256(convert_to(prosrc,'UTF8')),'hex') value from pg_proc where oid=to_regprocedure($1)",[signature]);
const read=async ()=>query("select "+name+"('parent') value");
const run=async ()=>query("select private.lf_d06_validation_run_v1('parent','execute_profile','ENTER','{}','{}') value");
const fact='required_skills_completed';
const revision='6e6899be125dd2812ac1af51e2bb71fc327e4e1d4ceeab8a4062769e25f9e8bc';
const definition='800b2235add749437d5d111dd22d936f93f14876c065ea240ca30973bf171b01';
const ruleHash='55fdee82947da3fb840f9269cb315f2fd18cf4269e2fecf5bfef2f81bd86ee58';
const contract={fact,type:'boolean',consumers:[{consumer_ref:'MODULO.D06'}],interface:'LF_DETERMINISTIC_VALIDATOR_V1'};
const impl={fact,interface:contract.interface,signature:name+'(text)',definition_sha256:definition};
const setInput=async items=>db.query("update lf_operation_execution_steps set evidence_payload=$1::jsonb",[JSON.stringify({skill_execution_receipts:items})]);
const deferred={skill_code:'A',status:'DEFERRED_NATIVE_SPEC_REQUIRED',effect_authorized:false}
const inline=status=>({skill_code:'B',result:{status}})
const tests=[
 ['empty',[],true],['inline', [inline('COMPLETED'),inline('SKIPPED'),inline('SKILL_FAILED_AS_FINDING')],true],
 ['later',[{skill_code:'C',status:'DEFERRED_NOT_STEP40',effect_authorized:false}],true],
 ['completed',[deferred],true],['mixed',[deferred,inline('COMPLETED')],true],
 ['pending',[{...deferred,skill_code:'D'}],false],['partial',[deferred,{...deferred,skill_code:'D'}],false],
 ['absent',undefined,null],['object',{},null],['null',[null],null],['scalar',[12],null],['emptyEntry',[{}],null],
 ['missingStatus',[{skill_code:'A'}],null],['missingCode',[{status:deferred.status}],null],
 ['invalidStatus',[{...deferred,status:null}],null],['ambiguous',[{...deferred,result:{status:'COMPLETED'}}],null],
 ['malformedInline',[{skill_code:'A',result:{}}],null],['mixedInvalid',[deferred,null],null]]

try {
  assert.match(await query("select current_setting('server_version') value"),/^17\./);
  await db.exec('CREATE SCHEMA private; CREATE SCHEMA plataforma; CREATE SCHEMA extensions;');
  await db.exec(extract(lifeSource,'CREATE FUNCTION private.lf_sha256_jsonb_v1(','$fn$'));
  await db.exec(`
    CREATE FUNCTION extensions.digest(bytea,text) RETURNS bytea LANGUAGE sql IMMUTABLE STRICT AS $$SELECT sha256($1)$$;
    CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_id text,status text,evidence_payload jsonb);
    CREATE TABLE public.lf_skill_invocation_v1(skill_run_id text,parent_execution_id text,skill_code text,status text,profile_code text);
    CREATE TABLE public.lf_profile_skill_selection_receipt_v1(skill_run_id text,parent_execution_id text,skill_code text,selection_evidence jsonb,selection_sha256 text,profile_code text);
    CREATE TABLE plataforma.nucleo_errores(codigo text,accion text);
    INSERT INTO plataforma.nucleo_errores VALUES ('TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING','Reintentar'),
      ('TESTING_OBLIGATIONS_LIVE_UNAVAILABLE','Recuperar evidencia'),('TESTING_OBLIGATIONS_LIVE_ERROR','Revisar error'),
      ('TESTING_OBLIGATIONS_LIVE_PLAN','Revisar plan');
    INSERT INTO lf_operation_execution_steps VALUES ('parent','input_validate','STEP_PASS_WITH_EVIDENCE','{}');
    INSERT INTO lf_skill_invocation_v1 VALUES ('run','parent','A','COMPLETED','P');
    INSERT INTO lf_profile_skill_selection_receipt_v1 VALUES ('run','parent','A','{"skill_code":"A"}',
      encode(sha256(convert_to('{"skill_code": "A"}','UTF8')),'hex'),'P');
    CREATE FUNCTION public.lf_execution_stage_context_v1(text,text,text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
    CREATE FUNCTION plataforma.nucleo_detalle_historico_v1(text,integer,text) RETURNS jsonb LANGUAGE sql AS
      $$SELECT '{"condition":{"op":"=","izq":{"hecho":"required_skills_completed"},"der":{"lit":false}}}'::jsonb
      WHERE $1='ENF_PROFILE_REQUIRED_SKILL' AND $2=1 AND $3='${ruleHash}'$$;
    CREATE FUNCTION private.lf_d06_validation_plan_v1(text,text,text) RETURNS jsonb LANGUAGE sql AS
      $$SELECT value||jsonb_build_object('digest',private.lf_sha256_jsonb_v1(value)) FROM
       (SELECT jsonb_build_object('state','PLANNED','context_sha256',private.lf_sha256_jsonb_v1('{}'),
        'DUE',jsonb_build_array(jsonb_build_object('domain','ENF_PROFILE_REQUIRED_SKILL/[]','disposition','APPLICABLE_DUE',
        'validators',jsonb_build_array(jsonb_build_object('fact','${fact}','component',jsonb_build_object('implementation','${JSON.stringify(impl)}'::jsonb))),
        'code','TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING','effect','CORREGIR','path','[]'::jsonb,
        'rule',jsonb_build_object('rule_code','ENF_PROFILE_REQUIRED_SKILL','revision',1,'digest','${ruleHash}','parameter_refs','{}'::jsonb))),
        'SHADOW','[]'::jsonb) value) t$$;`);
  await db.exec(original);
  await db.exec(runner);
  for (const [source,fn,delimiter] of [
    [nucleoSource,'CREATE OR REPLACE FUNCTION plataforma.nucleo_eval_v1(','$function$'],
    [historicalSource,'CREATE FUNCTION plataforma.nucleo_condicion_parametros_fijados_v1(','$fn$'],
    [historicalSource,'CREATE FUNCTION plataforma.nucleo_evaluacion_historica_v1(','$fn$'],
    [digests,'CREATE FUNCTION private.lf_component_digest_v1(','$fn$'],
    [digests,'CREATE FUNCTION private.lf_component_revision_digest_v1(','$fn$'],
    [runnerSource,'CREATE OR REPLACE FUNCTION private.lf_validator_descriptor_v1(','$function$'],
    [registrySource,'CREATE FUNCTION private.lf_validator_implementation_valid_v1(','$$'],
    [registrySource,'CREATE FUNCTION private.lf_validator_apply_v1(','$$']
  ]) await db.exec(extract(source,fn,delimiter));
  const initial=await digest(name+'(text)');
  assert.equal(initial,'6e731032622a2a4a832d55ed56f1285d319d81711596c1f2ae02dff7bb8fd2c4');
  assert.equal(await digest('private.lf_d06_validation_run_v1(text,text,text,jsonb,jsonb)'),'67081e4e305028d4e0c50df8c5a3fd40f3e5d94aaecb3b9a432a02f2af6d6099');
  assert.equal(await digest('plataforma.nucleo_eval_v1(jsonb,jsonb)'),'8b6da1c0d3de2c08871bbcd25e2fb6c7e0ab68de7cc43f226098414afaebd0f7');
  const describe=()=>query("select private.lf_validator_descriptor_v1($1) value",[fact]);
  const valid=()=>query("select private.lf_validator_implementation_valid_v1($1::jsonb) value",[impl]);
  const hash=descriptor=>query("select private.lf_component_revision_digest_v1('VALIDATOR',$1,$2::jsonb,$3::jsonb) value",[fact,contract,descriptor]);
  assert.deepEqual(await describe(),impl);
  assert.equal(await hash(impl),revision);
  assert.equal(await valid(),true);
  await db.exec('BEGIN; SAVEPOINT test');
  const check=async ()=>{
    const failures=[];
    for (const [id,items,expected] of tests) {
      await setInput(items);
      const actual=await read();
      const observed=await run();
      const decision=actual===true?'PRESERVE':actual===false?'CORREGIR':'BLOQUEAR';
      assert.equal(observed.decision,decision,id);
      assert.equal(observed.effect_authority,false);
      assert.equal(observed.validation_report.failures[0]?.code,actual===true?undefined:
        actual===false?'TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING':'TESTING_OBLIGATIONS_LIVE_UNAVAILABLE',id);
      if (actual!==expected) failures.push(id);
    }
    return failures;
  };
  const failures=await check();
  assert.equal(failures.length,9);
  console.log('baseline',failures.join(','));
 const candidate=original.replace('CREATE FUNCTION','CREATE OR REPLACE FUNCTION').replace(' SELECT NOT EXISTS(',` SELECT CASE WHEN EXISTS (
   SELECT 1 FROM jsonb_array_elements(s.evidence_payload->'skill_execution_receipts') r
   WHERE (jsonb_typeof(r)='object' AND jsonb_typeof(r->'skill_code')='string'
     AND btrim(r->>'skill_code')<>''
     AND CASE WHEN r ? 'status' THEN
       NOT (r ? 'result') AND r->>'status' IN ('DEFERRED_NATIVE_SPEC_REQUIRED','DEFERRED_NOT_STEP40')
     ELSE jsonb_typeof(r->'result')='object' AND jsonb_typeof(r#>'{result,status}')='string'
       AND btrim(r#>>'{result,status}')<>''
     END) IS NOT TRUE
 ) THEN NULL ELSE NOT EXISTS(`).replace(' FROM public.lf_operation_execution_steps s',' END FROM public.lf_operation_execution_steps s')

  await db.exec(candidate);
  assert.equal(await valid(),false);
  assert.equal(await query("select private.lf_validator_apply_v1('{}',$1,$2::jsonb) value",[fact,impl]),null);
  const variant=await describe();
  const candidateRevision=await hash(variant);
  assert.notEqual(candidateRevision,revision);
  assert.deepEqual(await check(),[]);
  await setInput([deferred]);
  for (const [sql,decision] of [
    ["update lf_profile_skill_selection_receipt_v1 set selection_sha256='invalid'",'CORREGIR'],
    ["update lf_profile_skill_selection_receipt_v1 set selection_sha256=encode(sha256(convert_to(selection_evidence::text,'UTF8')),'hex'),parent_execution_id='other'",'CORREGIR'],
    ["update lf_profile_skill_selection_receipt_v1 set parent_execution_id='parent'",'PRESERVE'],
    ["update lf_skill_invocation_v1 set status='BLOCKED'",'CORREGIR'],
    ["update lf_skill_invocation_v1 set status='COMPLETED',skill_code='other'",'CORREGIR']
  ]) {
    await db.exec(sql);
    assert.equal((await run()).decision,decision);
  }
  await db.exec('ROLLBACK TO test');
  assert.equal(await digest(name+'(text)'),initial);
  assert.equal(await valid(),true);
  assert.equal(await hash(await describe()),revision);
  assert.equal(await read(),null);
  await db.exec('ROLLBACK');
  console.log('LF_D06_RECEIPT_PG17_PASS shape=18 binding=5 old_pin_rejected=true rollback=true candidate='+candidateRevision);
} catch (error) {
  console.error(error.message,error.where);
  process.exitCode=1;
} finally {
  await db.close();
}
