// Reuse #8635 in the same PG17 session as the selector, invocation and 50/70.
// Exercise registration, exact contract, PINNED resolver and the published runner.
// The plan, historical rule lookup and pin fixtures are synthetic. They neither
// produce CI evidence nor assert a live qualification, activation or promotion.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {pathToFileURL} from 'node:url';
import {resolve} from 'node:path';

const read = name => readFileSync('supabase/migrations/'+name+'.sql','utf8');
const base = read('20261223143727_lf_d06_required_skill_v1');
const p5 = read('20261226054500_lf_harness_p5_creator_read_evidence_v1');
const registry = read('20261217213147_lf_d06_live_validation_v1');
const dispatch = read('20261217224241_lf_harness_agent_component_v1');
const component = read('20261208211000_lf_evaluator_independent_revision_v1');
const lifecycle = read('20261210030000_lf_harness_lifecycle_generic_v1');
const core = read('20261209213832_lf_nucleo_instancia_plataforma_v1');
const historical = read('20261210121000_lf_nucleo_plataforma_aplicabilidad_autonoma_v1');
const candidate = readFileSync(new URL('./lf_d06_required_skill_candidate_v2.sql', import.meta.url),'utf8');
const fact = 'required_skills_completed';
const previous = '6e6899be125dd2812ac1af51e2bb71fc327e4e1d4ceeab8a4062769e25f9e8bc';
export const candidateRevision = '344781b8b10274140be11c3d25f3af70fcb7182b9c4b61fcbf7466206e383f26';
const contract = '489da66952454ddf3778e05f18d9cfbf6e3a171dcb83b7cb7ce179e03936ecc8';
const rule = '55fdee82947da3fb840f9269cb315f2fd18cf4269e2fecf5bfef2f81bd86ee58';

function cut(source, from, to) {
  const start = source.indexOf(from), end = source.indexOf(to,start+from.length);
  assert.ok(start>=0 && end>start, from);
  return source.slice(start,end);
}
function fn(source,name,delimiter='$$',replace=false) {
  const start = 'CREATE '+(replace?'OR REPLACE ':'')+'FUNCTION '+name+'(';
  return cut(source,start,delimiter+';')+delimiter+';';
}

export async function installD06(db) {
  const query = async (sql,args=[]) => (await db.query(sql,args)).rows[0].value;
  assert.match(await query("select current_setting('server_version') value"),/^17\./);
  await db.exec(`
    CREATE TABLE plataforma.nucleo_errores(codigo text,accion text);
    INSERT INTO plataforma.nucleo_errores VALUES
      ('TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING','Reintentar'),
      ('TESTING_OBLIGATIONS_LIVE_UNAVAILABLE','Recuperar evidencia'),
      ('TESTING_OBLIGATIONS_LIVE_ERROR','Revisar error'),('TESTING_OBLIGATIONS_LIVE_PLAN','Revisar plan');
    CREATE TABLE plataforma.nucleo_hechos(codigo text,tipo_dato text);
    INSERT INTO plataforma.nucleo_hechos VALUES ('${fact}','boolean');
    CREATE FUNCTION public.lf_execution_stage_context_v1(text,text,text) RETURNS jsonb
      LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
    -- Only the V1 fixture carries the original rule digest. Bind the synthetic
    -- successor to its own condition and fact reference, never to a V1 receipt.
    CREATE TEMP TABLE d06_fixture_rules AS
      SELECT version, material, CASE version WHEN 1 THEN '${rule}'
        ELSE encode(sha256(convert_to(material::text,'UTF8')),'hex') END AS digest
      FROM (SELECT version, jsonb_build_object('condition',
        '{"op":"=","izq":{"hecho":"required_skills_completed"},"der":{"lit":false}}'::jsonb,
        'fact_resolver_refs',jsonb_build_object('${fact}','VALIDATOR/${fact}/'||revision)) material
        FROM (VALUES (1,'${previous}'),(2,'${candidateRevision}')) AS v(version,revision)) x;
    CREATE FUNCTION plataforma.nucleo_detalle_historico_v1(text,integer,text) RETURNS jsonb LANGUAGE sql AS
      $$SELECT material FROM pg_temp.d06_fixture_rules
        WHERE $1='ENF_PROFILE_REQUIRED_SKILL' AND $2=version AND $3=digest$$;
    -- Only the PINNED route is simulated. There is no current qualification or Train.
    CREATE TABLE public.lf_qualification_receipts(qualification_id uuid PRIMARY KEY, subject_type text,
      subject_code text,qualification_authority text,revision_sha256 text,classification_fingerprint text,
      lifecycle_state_code text,invalidated_at timestamptz,qualified_at timestamptz);
    CREATE FUNCTION public.lf_lifecycle_action_target_state_v1(text,text) RETURNS text
      LANGUAGE sql AS $$SELECT 'FIXTURE_ONLY'::text$$;
    CREATE FUNCTION private.lf_component_activation_current_v1(bigint) RETURNS boolean
      LANGUAGE sql AS $$SELECT false$$;
    CREATE UNIQUE INDEX fixture_execution_id ON public.lf_operation_execution(execution_id);
    ${fn(lifecycle,'private.lf_sha256_jsonb_v1','$fn$')}
    ${fn(core,'plataforma.nucleo_eval_v1','$function$',true)}
    ${fn(historical,'plataforma.nucleo_condicion_parametros_fijados_v1','$fn$')}
    ${fn(historical,'plataforma.nucleo_evaluacion_historica_v1','$fn$')}
    ${fn(base,'private.lf_profile_required_skills_completed_v1')}
    ${cut(component,'CREATE FUNCTION private.lf_component_digest_v1(','ALTER TABLE private.lf_component_types_v1 ENABLE')}
    ALTER TABLE private.lf_component_types_v1 ADD COLUMN execution_supported boolean;
    ${cut(component,'CREATE FUNCTION private.lf_component_immutable_v1(','-- Dispatch to the functions')}
    ${cut(registry,'CREATE FUNCTION private.lf_validator_contract_v1(','REVOKE ALL ON FUNCTION private.lf_validator_contract_v1(')}
    ${fn(p5,'private.lf_validator_descriptor_v1','$function$',true)}
    ${cut(dispatch,'CREATE FUNCTION private.lf_agent_report_add_v1(','REVOKE ALL ON FUNCTION private.lf_agent_report_add_v1(')}
    ${cut(dispatch,'CREATE OR REPLACE FUNCTION private.lf_component_type_bound_v1(','CREATE OR REPLACE FUNCTION private.lf_component_resolve_pins_v1(')}
    ${cut(component,'CREATE TRIGGER lf_component_revision_admit_v1','-- V1 requires exact compatibility.')}
    ${fn(component,'private.lf_component_compatibility_v1','$fn$')}
    ${fn(component,'private.lf_component_pin_valid_v1','$fn$')}
    ${cut(registry,'INSERT INTO private.lf_component_types_v1','INSERT INTO private.lf_component_revisions_v1(')}
    ${cut(base,'INSERT INTO private.lf_component_revisions_v1(','CREATE OR REPLACE FUNCTION private.lf_d06_validation_run_v1(')}
    ${fn(registry,'private.lf_d06_validator_resolve_v1')}
    ${fn(p5,'private.lf_d06_validation_run_v1','$function$',true)}
  `);
  // Aggregate body digest from the active RO definitions, before V2 registration.
  const expectedSources = [
    'lf_component_compatibility_v1','lf_component_contract_v1',
    'lf_component_digest_v1','lf_component_pin_valid_v1',
    'lf_component_revision_admit_v1','lf_component_revision_digest_v1',
    'lf_component_scope_v1','lf_component_type_bound_v1',
    'lf_d06_validation_run_v1','lf_d06_validator_resolve_v1',
    'lf_profile_required_skills_completed_v1','lf_validator_apply_v1',
    'lf_validator_contract_v1','lf_validator_descriptor_v1',
    'lf_validator_implementation_valid_v1','lf_validator_scope_v1',
    'nucleo_eval_v1','nucleo_evaluacion_historica_v1',
    'lf_sha256_jsonb_v1','nucleo_condicion_parametros_fijados_v1',
  ];
  assert.equal(await query(`SELECT encode(sha256(convert_to(string_agg(
      proname||':'||encode(sha256(convert_to(prosrc,'UTF8')),'hex'),',' ORDER BY proname::text COLLATE "C"),'UTF8')),'hex') value
    FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname IN ('private','plataforma') AND proname=ANY($1::text[])`,[expectedSources]),
    'b11f923379d8de392c91ae3fa6ab37f651ed012c321565abe4990d184b0f5779','deployed D06 source drift');
  const rows = async () => (await db.query(`SELECT revision_sha256,contract_sha256,
      private.lf_component_compatibility_v1(component_type,component_code,revision_sha256) AS compatibility,
      private.lf_validator_implementation_valid_v1(implementation) AS valid
    FROM private.lf_component_revisions_v1 WHERE component_code='${fact}' ORDER BY revision_sha256`)).rows;
  const before = await rows();
  assert.deepEqual(before.map(r=>r.revision_sha256),[previous]);
  await db.exec(candidate);
  const after = await rows();
  assert.deepEqual(after.find(r=>r.revision_sha256===previous),before[0]);
  assert.deepEqual(after.map(r=>r.revision_sha256),[previous,candidateRevision].sort());
  for (const row of after) {
    assert.equal(row.contract_sha256,contract);
    assert.equal(row.compatibility.compatible,true);
    assert.deepEqual(row.compatibility.affected_consumers,[]);
    assert.equal(row.valid,true);
  }
  const resolvePin = (rev,basis='PINNED') => query(`select private.lf_d06_validator_resolve_v1(
    '${fact}','VALIDATOR/${fact}/'||$1,$2) value`,[rev,basis]);
  assert.equal(await resolvePin(candidateRevision),null,'registration is not activation');
  // Simulate two independent pins using only fixture identities and a fixture
  // lifecycle marker. Do not copy a historical qualification to the successor.
  await db.exec(`
    INSERT INTO public.lf_operation_execution(execution_id) VALUES ('fixture-v1'),('fixture-v2');
    INSERT INTO public.lf_qualification_receipts
      SELECT gen_random_uuid(),component_type,component_code,'LF_COMPONENT_QUALIFICATION_V1',
        revision_sha256,contract_sha256,'FIXTURE_ONLY',null,now() FROM private.lf_component_revisions_v1;
    INSERT INTO private.lf_component_activations_v1(component_type,component_code,consumer_scope,
        revision_sha256,qualification_id,promotion_execution_id)
      SELECT subject_type,subject_code,'MODULO.D06',revision_sha256,qualification_id,
        CASE revision_sha256 WHEN '${previous}' THEN 'fixture-v1' ELSE 'fixture-v2' END
      FROM public.lf_qualification_receipts ORDER BY 6;
    CREATE TEMP TABLE d06_fixture_revision(revision text);
    INSERT INTO d06_fixture_revision VALUES ('${candidateRevision}');
    CREATE FUNCTION private.lf_d06_validation_plan_v1(text,text,text) RETURNS jsonb LANGUAGE sql AS
      $$SELECT value||jsonb_build_object('digest',private.lf_sha256_jsonb_v1(value)) FROM
       (SELECT jsonb_build_object('state','PLANNED','context_sha256',private.lf_sha256_jsonb_v1('{}'),
        'DUE',jsonb_build_array(jsonb_build_object('domain','ENF_PROFILE_REQUIRED_SKILL/[]','disposition','APPLICABLE_DUE',
        'validators',jsonb_build_array(jsonb_build_object('fact','${fact}','component',
          private.lf_d06_validator_resolve_v1('${fact}',material#>>'{fact_resolver_refs,${fact}}','PINNED'))),
        'code','TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING','effect','CORREGIR','path','[]'::jsonb,
        'rule',jsonb_build_object('rule_code','ENF_PROFILE_REQUIRED_SKILL','revision',version,'digest',digest,'parameter_refs','{}'::jsonb))),
        'SHADOW','[]'::jsonb) value FROM pg_temp.d06_fixture_revision JOIN pg_temp.d06_fixture_rules
          ON material#>>'{fact_resolver_refs,${fact}}'='VALIDATOR/${fact}/'||revision) t$$;
  `);
  for (const revision of [previous,candidateRevision]) {
    assert.equal((await resolvePin(revision)).revision_sha256,revision);
    assert.equal(await resolvePin(revision,'CURRENT'),null);
  }
  assert.equal(await resolvePin('0'.repeat(64)),null);
  return {resolvePin,query};
}

// Re-run the #8635 cases through a real selection receipt written by the shared
// profile fixture. No evidence from the earlier PR is used as a new verdict.
export async function checkD06(db, profile, parent='fixture') {
  const {query, invoke} = profile;
  const {skill,selection,matched} = await import('./lf_profile_chain_fixture_pg17.mjs');
  const deferred = {skill_code:skill,status:'DEFERRED_NATIVE_SPEC_REQUIRED',effect_authorized:false};
  const inline = status => ({skill_code:'B',result:{status}});
  const pending = {...deferred,skill_code:'missing'};
  const cases = [
    ['empty',[],true],['inline',[inline('COMPLETED'),inline('SKIPPED'),inline('SKILL_FAILED_AS_FINDING')],true],
    ['later',[{...deferred,status:'DEFERRED_NOT_STEP40'}],true],
    ['completed',[deferred],true],['mixed',[deferred,inline('COMPLETED')],true],
    ['pending',[pending],false],['partial',[deferred,pending],false],
    ['absent',undefined,null],['object',{},null],['null',[null],null],['scalar',[12],null],['emptyEntry',[{}],null],
    ['missingStatus',[{skill_code:skill}],null],['missingCode',[{status:deferred.status}],null],
    ['invalidStatus',[{...deferred,status:null}],null],['ambiguous',[{...deferred,result:{status:'COMPLETED'}}],null],
    ['malformedInline',[{skill_code:skill,result:{}}],null],['mixedInvalid',[deferred,null],null]
  ];
  const extra = [
    ['ready',[inline('READY')],true],['pass',[inline('PASS')],true],
    ['unknownInline',[inline('UNRECOGNIZED')],null],['blank',[{...deferred,skill_code:'\t'}],null],
    ['effect',[{...deferred,effect_authorized:true}],null],['missingEffect',[{skill_code:skill,status:deferred.status}],null],
    ['nestedEffect',[{skill_code:'B',result:{status:'COMPLETED',effect_authorized:true}}],null],
    ['wrongCode',[{skill_code:'B',result:{skill_code:'C',status:'PASS'}}],null],
    ['malformedBeforePending',[null,pending],null],['pendingBeforeMalformed',[pending,null],null]
  ];
  const setItems = items => db.query(`update lf_operation_execution_steps set evidence_payload=$1::jsonb
    where execution_id=$2 and step_id='input_validate'`,[JSON.stringify({skill_execution_receipts:items,resolved_scope:matched}),parent]);
  const run = (event='ENTER') => query(`select private.lf_d06_validation_run_v1($1,'execute_profile',$2,
    '{"required_skills_completed":true}','{}') value`,[parent,event]);
  const pin = rev => db.query("update d06_fixture_revision set revision=$1",[rev]);
  const failures = [];
  async function expectDecision(id,expected) {
    const result = await run();
    const decision = expected===true?'PRESERVE':expected===false?'CORREGIR':'BLOQUEAR';
    const code = expected===true?undefined:expected===false?'TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING':'TESTING_OBLIGATIONS_LIVE_UNAVAILABLE';
    if (decision!==result.decision || code!==result.validation_report.failures[0]?.code ||
      result.effect_authority!==false) failures.push({id,expected,actual:result.decision,details:result.validation_report});
  }
  await db.exec('SAVEPOINT d06_regression');
  await db.query('INSERT INTO fixture_provider VALUES ($1::jsonb)',[{finding:'synthetic observation'}]);
  await setItems([deferred]);
  await expectDecision('before invocation',false);
  const output = await invoke(selection);
  assert.equal(output.status,'COMPLETED');
  assert.equal((await run('RETRY')).decision,'PRESERVE');
  for (const [id,items,expected] of [...cases,...extra]) {
    await setItems(items);
    await expectDecision(id,expected);
  }
  // The pre-existing pin never changes its meaning or silently adopts V2.
  await setItems([null]);
  await pin(previous);
  await expectDecision('historical pin',true);
  await pin(candidateRevision);
  await expectDecision('new pin',null);
  await setItems([deferred]);
  const alterReceipt = 'UPDATE lf_profile_skill_selection_receipt_v1 SET ';
  const alterInvocation = 'UPDATE lf_skill_invocation_v1 SET ';
  const corrupt = (path,value) => alterReceipt+`selection_evidence=jsonb_set(selection_evidence,'{${path}}','${JSON.stringify(value)}');
    ${alterReceipt}selection_sha256=encode(sha256(convert_to(selection_evidence::text,'UTF8')),'hex')`;
  const links = [
    ['digest',alterReceipt+"selection_sha256='bad'",false],
    ['parent',alterReceipt+"parent_execution_id='other'",false],
    ['restored','SELECT 1',true],
    ['invocation',alterInvocation+"status='BLOCKED'",false],
    ['skill',alterInvocation+"skill_code='wrong'",false],
    ['foreign profile',alterInvocation+"profile_code='other'",false],
    ['missing output',alterInvocation+"output=null",false],
    ['empty output',alterInvocation+"output='{}'",false],
    ['missing reference',alterInvocation+"evidence_ref=null",false],
    ['foreign receipt',alterInvocation+"evidence_ref='SKILLRUN:other:'||repeat('a',64)",false],
    ['changed output',alterInvocation+`output='{"finding":"different observation"}'`,false],
    ['foreign channel',alterReceipt+"channel='other'",false],
    ['rehashed parent',corrupt('execution_id','other'),false],
    ['rehashed skill',corrupt('skill_code','other'),false],
    ['rehashed mode',corrupt('selection_mode','other'),false],
    ['rehashed revision',corrupt('selection_evidence,descriptor_revision',null),false],
    ['stale revision',`update lf_operation_execution set manifest=manifest||'{"skill_selection_decision":{"descriptor_revisions":{"${skill}":"r0"}}}'::jsonb
        where operation_code='EJECUCION_PERFIL_LF'`,false],
    ['mismatched qualification',`update lf_qualification_receipts set revision_sha256='${previous}' where revision_sha256='${candidateRevision}'`,null],
    ['revoked qualification',`update lf_qualification_receipts set invalidated_at=now() where revision_sha256='${candidateRevision}'`,null],
    ['changed definition',`CREATE OR REPLACE FUNCTION private.lf_profile_required_skills_completed_v2(p_execution_id text)
      RETURNS boolean LANGUAGE sql STABLE SET search_path=pg_catalog AS $$SELECT true$$`,null]
  ];
  for (const [id,sql,expected] of links) {
    await db.exec('SAVEPOINT change');
    await db.exec(sql);
    await expectDecision(id,expected);
    await db.exec('ROLLBACK TO change; RELEASE change');
  }
  await expectDecision('repaired',true);
  await db.exec('ROLLBACK TO d06_regression; RELEASE d06_regression');
  assert.deepEqual(failures,[]);
  return {shapes:cases.length,extra:extra.length,links:links.length,revision:candidateRevision};
}

if (process.argv[1] && import.meta.url===pathToFileURL(resolve(process.argv[1])).href) {
  const {PGlite} = await import(pathToFileURL(resolve(process.argv[2],'index.js')));
  const {installProfile} = await import('./lf_profile_chain_fixture_pg17.mjs');
  const db = new PGlite();
  try {
    const profile = await installProfile(db);
    await db.exec('BEGIN');
    await installD06(db);
    const results = await checkD06(db,profile);
    await db.exec('ROLLBACK');
    assert.equal(await profile.query("select to_regprocedure('private.lf_profile_required_skills_completed_v2(text)') value"),null);
    console.log('D06_REVISION_PG17_PASS fixture_only=true rollback=true',JSON.stringify(results));
  } catch (err) {
    console.error(err.message,err.where||'');
    process.exitCode=1;
  } finally {
    await db.close();
  }
}
