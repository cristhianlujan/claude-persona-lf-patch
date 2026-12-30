// Existing isolated registry carrier: replay the exact P2c qualification migration.
// Train rows and the Router marker are disposable fixtures, never a live receipt.
import assert from 'node:assert/strict';
import {readFile,readdir} from 'node:fs/promises';

export async function runWaitAgeQualification({db,query,value,train,migrationsDir}) {
  const entries=await readdir(migrationsDir);
  const suffix='_lf_component_qualify_fact_producer_f695016693ff9806baeb8f7b50f0573591da6407a351e6e5776c2d47e9237c7d.sql';
  const found=entries.filter(n=>n.endsWith(suffix));
  if (!found.length) return;
  assert.equal(found.length,1);
  const source=async suffix=>{
    const files=entries.filter(n=>n.endsWith(suffix));
    assert.equal(files.length,1,suffix);
    return readFile(new URL(files[0],migrationsDir),'utf8');
  };
  const sql=await source(suffix);
  const producer=await source('_lf_d06_ci_wait_age_producer_v1.sql');
  // The registry fixture already replays the actual FACT_PRODUCER base.
  // Install the exact published producer, type bindings and resolver, not a substitute.
  const start=producer.indexOf('CREATE FUNCTION private.lf_ci_wait_age_seconds_v1(');
  const end=producer.indexOf('CREATE OR REPLACE FUNCTION private.lf_d06_ci_observation_readback_v1(');
  assert.ok(start>=0 && end>start);
  await db.exec(producer.slice(start,end));
  const subject='ci_wait_age_seconds';
  const revision='f695016693ff9806baeb8f7b50f0573591da6407a351e6e5776c2d47e9237c7d';
  const contract='e8ea450779d6cd35e1ebd49887ced81780cb99f995c5ff4f52d1b30c764065cd';
  const definition='3bba24fdb54d1006cf71ed18dfd29868e9b82a1fee8382f1a76df43c7d0c3fc0';
  const reg=await value("SELECT to_jsonb(r) value FROM private.lf_component_revisions_v1 r WHERE component_type='FACT_PRODUCER' AND component_code=$1",[subject]);
  assert.equal(reg.revision_sha256,revision);
  assert.equal(reg.contract_sha256,contract);
  assert.equal(reg.implementation.definition_sha256,definition);
  // Extend only the disposable test catalogue columns used by the actual
  // normalized recorder. Existing legacy test rows remain unchanged.
  await db.exec(`
ALTER TABLE public.lf_test_artifacts
  ADD COLUMN IF NOT EXISTS test_run_id uuid,
  ADD COLUMN IF NOT EXISTS name text,
  ADD COLUMN IF NOT EXISTS storage_provider text,
  ADD COLUMN IF NOT EXISTS mime_type text,
  ADD COLUMN IF NOT EXISTS metadata jsonb DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS created_by_execution_id text DEFAULT 'UNKNOWN'::text;
ALTER TABLE public.lf_test_requirement_bindings
  ADD COLUMN IF NOT EXISTS created_by_execution_id text DEFAULT 'UNKNOWN'::text;
ALTER TABLE public.lf_test_runs
  ADD COLUMN IF NOT EXISTS test_run_id uuid DEFAULT gen_random_uuid(),
  ADD COLUMN IF NOT EXISTS execution_id text,
  ADD COLUMN IF NOT EXISTS operation_code text,
  ADD COLUMN IF NOT EXISTS rule_codes text[] DEFAULT '{}'::text[],
  ADD COLUMN IF NOT EXISTS story_code text,
  ADD COLUMN IF NOT EXISTS contract_codes text[] DEFAULT '{}'::text[],
  ADD COLUMN IF NOT EXISTS environment text,
  ADD COLUMN IF NOT EXISTS executor_type text,
  ADD COLUMN IF NOT EXISTS executor_name text,
  ADD COLUMN IF NOT EXISTS attempt_no integer DEFAULT 1,
  ADD COLUMN IF NOT EXISTS input_payload jsonb DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS expected_output jsonb DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS error_code text,
  ADD COLUMN IF NOT EXISTS error_detail text,
  ADD COLUMN IF NOT EXISTS severity text DEFAULT 'MEDIUM'::text,
  ADD COLUMN IF NOT EXISTS started_at timestamptz,
  ADD COLUMN IF NOT EXISTS completed_at timestamptz,
  ADD COLUMN IF NOT EXISTS duration_ms bigint,
  ADD COLUMN IF NOT EXISTS metadata jsonb DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS created_by_execution_id text DEFAULT 'UNKNOWN'::text;
ALTER TABLE public.lf_test_suite_cases
  ADD COLUMN IF NOT EXISTS story_code text,
  ADD COLUMN IF NOT EXISTS rule_codes text[] DEFAULT '{}'::text[],
  ADD COLUMN IF NOT EXISTS title text,
  ADD COLUMN IF NOT EXISTS test_type text,
  ADD COLUMN IF NOT EXISTS execution_mode text DEFAULT 'AUTOMATED'::text,
  ADD COLUMN IF NOT EXISTS severity text DEFAULT 'MEDIUM'::text,
  ADD COLUMN IF NOT EXISTS input_payload jsonb DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS expected_output jsonb DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS status text DEFAULT 'CANDIDATO'::text,
  ADD COLUMN IF NOT EXISTS metadata jsonb DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS created_by_execution_id text DEFAULT 'UNKNOWN'::text;
ALTER TABLE public.lf_test_suite_runs
  ADD COLUMN IF NOT EXISTS execution_id text,
  ADD COLUMN IF NOT EXISTS environment text,
  ADD COLUMN IF NOT EXISTS commit_sha text,
  ADD COLUMN IF NOT EXISTS executor_type text,
  ADD COLUMN IF NOT EXISTS executor_name text,
  ADD COLUMN IF NOT EXISTS started_at timestamptz,
  ADD COLUMN IF NOT EXISTS completed_at timestamptz,
  ADD COLUMN IF NOT EXISTS duration_ms bigint,
  ADD COLUMN IF NOT EXISTS tests_total integer DEFAULT 0,
  ADD COLUMN IF NOT EXISTS tests_passed integer DEFAULT 0,
  ADD COLUMN IF NOT EXISTS tests_failed integer DEFAULT 0,
  ADD COLUMN IF NOT EXISTS tests_blocked integer DEFAULT 0,
  ADD COLUMN IF NOT EXISTS tests_review_required integer DEFAULT 0,
  ADD COLUMN IF NOT EXISTS rules_covered text[] DEFAULT '{}'::text[],
  ADD COLUMN IF NOT EXISTS stories_covered text[] DEFAULT '{}'::text[],
  ADD COLUMN IF NOT EXISTS contracts_covered text[] DEFAULT '{}'::text[],
  ADD COLUMN IF NOT EXISTS manifest jsonb DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS metadata jsonb DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS created_by_execution_id text DEFAULT 'UNKNOWN'::text;
ALTER TABLE public.lf_test_suites
  ADD COLUMN IF NOT EXISTS module_code text,
  ADD COLUMN IF NOT EXISTS name text,
  ADD COLUMN IF NOT EXISTS version text,
  ADD COLUMN IF NOT EXISTS status text DEFAULT 'CANDIDATO'::text,
  ADD COLUMN IF NOT EXISTS execution_policy jsonb DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS metadata jsonb DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS created_by_execution_id text DEFAULT 'UNKNOWN'::text;
ALTER TABLE public.lf_test_suite_runs ALTER COLUMN suite_run_id SET DEFAULT gen_random_uuid();
`);
  await db.exec(await source('_s36_wp06_external_ci_evidence_recorder_v1.sql'));
  const activations=()=>value("SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]') value FROM private.lf_component_activations_v1 a");
  const before=await activations();
  const hasQualification=()=>value("SELECT count(*)::int value FROM public.lf_qualification_receipts WHERE subject_type='FACT_PRODUCER' AND subject_code=$1",[subject]);
  const denied=async (candidate,pattern)=>{
    let rejected=false;
    try { await db.exec(candidate); }
    catch(err) { rejected=pattern.test(String(err.message)); if(!rejected) throw err; }
    finally { await db.exec('ROLLBACK'); }
    return rejected;
  };
  const checks=[];
  const check=(name,ok)=>checks.push({name,ok:ok===true,action:'Correct exact qualification evidence or authority and rerun.'});
  check('no_train_denied',await denied(sql,/P2C_QUALIFICATION_AUTHORITY_REQUIRED/));
  check('no_residue_after_denial',await hasQualification()===0);
  const authority=await train('QUALIFY',revision,{type:'fact_producer',targetVersion:found[0].slice(0,14)});
  const wrong=sql.replace("contract_digest constant text := '"+contract+"'","contract_digest constant text := '"+'0'.repeat(64)+"'");
  check('wrong_contract_denied',await denied(wrong,/P2C_QUALIFICATION_SOURCE_DRIFT/));
  check('no_residue_after_drift',await hasQualification()===0);
  await db.exec(sql);
  const recorded=await value("SELECT to_jsonb(q) value FROM public.lf_qualification_receipts q WHERE subject_type='FACT_PRODUCER' AND subject_code=$1",[subject]);
  check('exact_receipt',recorded?.lifecycle_state_code==='QUAL_QUALIFIED'&&recorded.revision_sha256===revision&&recorded.classification_fingerprint===contract&&recorded.source_execution_id===authority&&recorded.qualification_authority==='LF_COMPONENT_QUALIFICATION_V1');
  check('exact_normalized_proof',await value("SELECT private.lf_component_proof_v1('FACT_PRODUCER',$1,$2,$3,$4::uuid[]) value",[subject,revision,contract,recorded.suite_run_ids])===true);
  check('normalized_cases',await value("SELECT count(*)::int value FROM public.lf_test_runs WHERE suite_run_id=$1 AND status='PASS' AND actual_output->>'subject_code'=$2 AND actual_output->>'revision_sha256'=$3",[recorded.suite_run_ids[0],subject,revision])===18);
  check('wrong_proof_denied',await value("SELECT private.lf_component_proof_v1('FACT_PRODUCER',$1,$2,$3,$4::uuid[]) value",[subject,revision,'0'.repeat(64),recorded.suite_run_ids])===false);
  check('no_activation',JSON.stringify(await activations())===JSON.stringify(before)&&await value("SELECT private.lf_d06_ci_wait_fact_v1('P2C-QUALIFY-ABSENT','no-step','1') value")===null);
  check('duplicate_denied',await denied(sql,/P2C_QUALIFICATION_PREEXISTING_STATE/));
  check('exactly_one_receipt',await hasQualification()===1);
  console.log('P2C_WAIT_AGE_QUALIFY_FIXTURE_CASES='+JSON.stringify(checks));
  assert.deepEqual(checks.filter(c=>!c.ok),[]);
  console.log('P2C_WAIT_AGE_QUALIFY_PG17_PASS '+checks.length+'/'+checks.length+' fixture_only=true');

  // Match the published D06 receipt row type in this disposable legacy registry.
  await db.exec('ALTER TABLE private.lf_execution_transition_receipts_v1 ADD COLUMN IF NOT EXISTS recorded_at timestamptz, ADD COLUMN IF NOT EXISTS decision_material jsonb');
  // Bind only the four production receipt identifiers to the isolated QUALIFY above.
  const activationSuffix='_lf_component_activate_fact_producer_'+revision+'.sql';
  const activationFile=entries.find(n=>n.endsWith(activationSuffix));
  const activation=await source(activationSuffix);
  const pr=authority.split('-PR')[1].split('-')[0];
  const activate=activation.replace('b26bf9fc-eff1-43ee-929d-7a7bc7a43038',recorded.qualification_id)
    .replace('EXEC-DB-TRAIN-PR6084-20261218021300-R50210486861',authority)
    .replace('296e1bf0-a85a-49df-a707-f622ac9896b5',recorded.suite_run_ids[0])
    .replace("'6084'","'"+pr+"'");
  checks.length=0;
  check('missing_activate_train',await denied(activate,/P2C_ACTIVATION_AUTHORITY_REQUIRED/));
  const promotion=await train('ACTIVATE',revision,{type:'fact_producer',targetVersion:activationFile.slice(0,14)});
  check('unfinished_qualification',await denied(activate,/P2C_ACTIVATION_PROOF_MISMATCH/));
  await query("UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE execution_id=$1",[authority]);
  check('foreign_receipt',await denied(activation,/P2C_ACTIVATION_PROOF_MISMATCH/));
  check('wrong_definition',await denied(activate.replace(definition,'0'.repeat(64)),/P2C_ACTIVATION_SOURCE_DRIFT/));
  await db.exec(activate.replace(/COMMIT;\s*$/,'ROLLBACK;'));
  const readback=()=>value("SELECT manifest->'lf_component_activation_readback_v1' value FROM public.lf_operation_execution WHERE execution_id=$1",[promotion]);
  check('rollback',JSON.stringify(await activations())===JSON.stringify(before)&&await readback()===null);
  await db.exec(activate);
  const receipt=await readback();
  check('exact_pin',receipt?.qualification_id===recorded.qualification_id&&receipt?.suite_run_id===recorded.suite_run_ids[0]&&
    receipt?.revision_sha256===revision&&receipt?.consumer_scope==='MODULO.D06'&&receipt?.probe?.activation_id===receipt?.activation_id);
  check('absent_anchor',receipt?.probe?.resolved?.ci_wait_age_seconds===null&&receipt?.probe?.effect_authority===false);
  check('duplicate',await denied(activate,/P2C_ACTIVATION_ALREADY_PRESENT/));
  check('only_one',await hasQualification()===1&&(await activations()).length===before.length+1);
  console.log('P2C_WAIT_AGE_ACTIVATE_FIXTURE_CASES='+JSON.stringify(checks));
  assert.deepEqual(checks.filter(c=>!c.ok),[]);
  console.log('P2C_WAIT_AGE_ACTIVATE_PG17_PASS '+checks.length+'/'+checks.length+' fixture_only=true');
  // Candidate runs only inside this disposable transaction. The real QUALIFY
  // and ACTIVATE fixtures above are the sole sources, not manufactured proof.
  const fn='private.lf_d06_ci_wait_fact_v1(text,text,text)';
  const creator='public.lf_component_readback_v1(text,jsonb,jsonb)';
  const definitionBefore=await value("SELECT pg_get_functiondef(to_regprocedure($1)) value",[fn]);
  const creatorBefore=await value("SELECT pg_get_functiondef(to_regprocedure($1)) value",[creator]);
  checks.length=0;
  await db.exec('BEGIN');
  try {
    await db.exec(await readFile(new URL('./fixtures/lf_fact_producer_wait_age_reference_pg17.sql',import.meta.url),'utf8'));
    const exec='fact-fixture-unknown',step='d06-ref-pg17',run='9001';
    const read=(e=exec,s=step,r=run)=>value("SELECT private.lf_d06_ci_wait_fact_v1($1,$2,$3) value",[e,s,r]);
    const anchor=await value(`WITH o AS (
       SELECT jsonb_build_object('execution_id',$1::text,'step_id',$2::text) occurrence,
              jsonb_build_object('schema_version','LF_D06_TRANSITION_CI_V1','requested_run_id',$3::text) ci
     ), m AS (SELECT occurrence,jsonb_build_object('occurrence',occurrence,'d06_ci',
        ci||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(ci))) material FROM o),
     i AS (INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,event,receipt_sha256,
          decision_material,occurrence,stage_context_sha256,seq,normative_status,recorded_at)
       SELECT $1,$2,'OBSERVE',private.lf_sha256_jsonb_v1(material),material,occurrence,repeat('a',64),999,'ALLOW',
          statement_timestamp()-interval '10 seconds' FROM m RETURNING receipt_sha256)
     SELECT receipt_sha256 value FROM i`,[exec,step,run]);
    const incomplete=await read();
    check('unfinished_train_no_refs',incomplete!==null&&!incomplete.source_refs);
    await query("UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE execution_id=$1",[promotion]);
    const good=await read(), refs=good?.source_refs;
    const sha=async obj=>value("SELECT private.lf_sha256_jsonb_v1($1::jsonb) value",[JSON.stringify(obj)]);
    check('source_bound_to_exact_run',refs?.execution_id===exec&&refs?.step_id===step&&refs?.run_id===run&&
      refs?.anchor_receipt_sha256===anchor&&good?.resolved?.ci_wait_age_seconds>=10&&good?.effect_authority===false);
    check('qualification_ref_exact',refs?.qualification_id===recorded.qualification_id&&
      refs?.qualification_train===authority&&refs?.qualification_suite===recorded.suite_run_ids[0]&&
      refs?.qualification_source_sha256===await sha(recorded));
    check('activation_ref_exact',refs?.activation_id===receipt.activation_id&&refs?.activation_train===promotion&&
      refs?.activation_source_sha256===await sha(receipt));
    check('reference_digest_exact',refs!=null&&good?.source_refs_sha256===await sha(refs));
    check('foreign_execution_no_refs',!(await read('fact-fixture-known'))?.source_refs);
    check('foreign_step_no_refs',!(await read(exec,'other-step'))?.source_refs);
    check('foreign_run_no_refs',!(await read(exec,step,'9002'))?.source_refs);
    check('invalid_ref_digest',refs!=null&&good?.source_refs_sha256!==await sha({...refs,run_id:'9002'}));
    check('stale_activation_ref_digest',refs!=null&&good?.source_refs_sha256!==await sha({...refs,activation_id:-1}));
    await db.exec('SAVEPOINT missing_readback');
    await query("UPDATE public.lf_operation_execution SET manifest=manifest-'lf_component_activation_readback_v1' WHERE execution_id=$1",[promotion]);
    check('missing_activation_proof_no_refs',!(await read())?.source_refs);
    await db.exec('ROLLBACK TO SAVEPOINT missing_readback');
    await db.exec('SAVEPOINT stale_manifest');
    await query("UPDATE public.lf_operation_execution SET manifest=jsonb_set(manifest,'{lf_component_activation_readback_v1,activation_id}','-1'::jsonb) WHERE execution_id=$1",[promotion]);
    check('stale_activation_manifest_no_refs',!(await read())?.source_refs);
    await db.exec('ROLLBACK TO SAVEPOINT stale_manifest');
    await db.exec('SAVEPOINT wrong_anchor');
    await query("UPDATE private.lf_execution_transition_receipts_v1 SET receipt_sha256=repeat('0',64) WHERE receipt_sha256=$1",[anchor]);
    check('invalid_anchor_no_refs',!(await read())?.source_refs);
    await db.exec('ROLLBACK TO SAVEPOINT wrong_anchor');
    check('creator_projection_unchanged',await value("SELECT pg_get_functiondef(to_regprocedure($1)) value",[creator])===creatorBefore);
  } finally {
    await db.exec('ROLLBACK');
  }
  check('resolver_restored',await value("SELECT pg_get_functiondef(to_regprocedure($1)) value",[fn])===definitionBefore);
  console.log('D06_RUN_REFERENCE_PG17_CASES='+JSON.stringify(checks));
  assert.deepEqual(checks.filter(c=>!c.ok),[]);
  console.log('D06_RUN_REFERENCE_PG17_PASS '+checks.length+'/'+checks.length+' fixture_only=true effect_authority=false');

}
