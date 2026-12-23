// Isolated PG17 component carrier: replay the exact QUALIFY and ACTIVATE migrations of the
// required-skill VALIDATOR. Train rows and the Router marker are fixtures, never a live receipt.
import assert from 'node:assert/strict';
import {readFile,readdir} from 'node:fs/promises';

export async function runRequiredSkillQualification({db,query,value,train,migrationsDir}) {
  const entries=await readdir(migrationsDir);
  const base=entries.filter(n=>n.endsWith('_lf_d06_required_skill_v1.sql'));
  const found=entries.filter(n=>/^\d{14}_lf_component_qualify_validator_[0-9a-f]{64}\.sql$/.test(n));
  if (!found.length) return;
  assert.equal(base.length,1);
  assert.equal(found.length,1);
  const read=n=>readFile(new URL(n,migrationsDir),'utf8');
  const live=await read(entries.find(n=>n.endsWith('_lf_d06_live_validation_v1.sql')));
  const required=await read(base[0]);
  const cut=(text,from,to)=>{
    const a=text.indexOf(from),b=text.indexOf(to,a+from.length);
    assert.ok(a>=0&&b>a,from);
    return text.slice(a,b);
  };
  // The carrier has no Núcleo catalogue: only the fact row the contract reads.
  await db.exec(`CREATE SCHEMA IF NOT EXISTS plataforma;
CREATE TABLE IF NOT EXISTS plataforma.nucleo_hechos(codigo text PRIMARY KEY,tipo_dato text,unidad text,descripcion text);
CREATE TABLE IF NOT EXISTS public.lf_skill_invocation_v1(skill_run_id text PRIMARY KEY,parent_execution_id text,skill_code text,status text);
CREATE TABLE IF NOT EXISTS public.lf_profile_skill_selection_receipt_v1(skill_run_id text,parent_execution_id text,skill_code text,selection_evidence jsonb,selection_sha256 text);
INSERT INTO plataforma.nucleo_hechos(codigo,tipo_dato) VALUES('required_skills_completed','boolean');`);
  // Exact published type binding, resolver and registration; only the three older facts are left out.
  await db.exec(cut(live,'ALTER TABLE public.lf_qualification_receipts DROP CONSTRAINT','-- The fact code is the component key.'));
  await db.exec(cut(live,'CREATE FUNCTION private.lf_validator_contract_v1(','INSERT INTO private.lf_component_revisions_v1('));
  await db.exec(cut(live,'CREATE FUNCTION private.lf_d06_validator_resolve_v1(','CREATE FUNCTION private.lf_d06_validation_plan_v1('));
  await db.exec(cut(required,'CREATE FUNCTION private.lf_profile_required_skills_completed_v1(','CREATE OR REPLACE FUNCTION private.lf_d06_validation_run_v1('));

  const subject='required_skills_completed';
  const file=found[0],revision=file.slice(-68,-4),sql=await read(file);
  const reg=await value("SELECT to_jsonb(r) value FROM private.lf_component_revisions_v1 r WHERE component_type='VALIDATOR' AND component_code=$1",[subject]);
  assert.equal(reg.revision_sha256,revision);
  const activations=()=>value("SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]') value FROM private.lf_component_activations_v1 a");
  const receipts=()=>value("SELECT count(*)::int value FROM public.lf_qualification_receipts WHERE subject_type='VALIDATOR' AND subject_code=$1",[subject]);
  const denied=async(candidate,pattern)=>{
    try { await db.exec(candidate); return false; }
    catch(err) { if(!pattern.test(String(err.message))) throw err; return true; }
    finally { await db.exec('ROLLBACK'); }
  };
  const checks=[];
  const check=(name,ok)=>checks.push({name,ok:ok===true,action:'Correct the exact evidence or authority and rerun.'});
  const before=await activations();
  check('qualify_without_train',await denied(sql,/REQUIRED_SKILL_QUALIFICATION_AUTHORITY_REQUIRED/));
  const authority=await train('QUALIFY',revision,{type:'validator',targetVersion:file.slice(0,14)});
  check('qualify_wrong_contract',await denied(sql.replace(reg.contract_sha256,'0'.repeat(64)),/REQUIRED_SKILL_QUALIFICATION_SOURCE_DRIFT/));
  check('no_residue',await receipts()===0);
  await db.exec(sql);
  const q=await value("SELECT to_jsonb(q) value FROM public.lf_qualification_receipts q WHERE subject_type='VALIDATOR' AND subject_code=$1",[subject]);
  check('receipt',q?.lifecycle_state_code==='QUAL_QUALIFIED'&&q.revision_sha256===revision&&q.source_execution_id===authority);
  check('nine_cases',await value("SELECT count(*)::int value FROM public.lf_test_runs WHERE suite_run_id=$1 AND status='PASS'",[q.suite_run_ids[0]])===9);
  check('not_activated',JSON.stringify(await activations())===JSON.stringify(before));
  check('qualify_duplicate',await denied(sql,/REQUIRED_SKILL_QUALIFICATION_PREEXISTING_STATE/));

  const activation=entries.filter(n=>n.endsWith('_lf_component_activate_validator_'+revision+'.sql'));
  if (activation.length) {
    assert.equal(activation.length,1);
    const published=await read(activation[0]);
    // Bind only the two production receipt identifiers to the isolated QUALIFY above.
    const activate=published.replace(/(qualification constant uuid := ')[^']+/,'$1'+q.qualification_id)
      .replace(/(qualification_train constant text := ')[^']+/,'$1'+authority);
    check('activate_without_train',await denied(activate,/REQUIRED_SKILL_ACTIVATION_AUTHORITY_REQUIRED/));
    await train('ACTIVATE',revision,{type:'validator',targetVersion:activation[0].slice(0,14)});
    check('unfinished_qualify',await denied(activate,/REQUIRED_SKILL_ACTIVATION_PROOF_MISMATCH/));
    await query("UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE execution_id=$1",[authority]);
    check('foreign_receipt',await denied(published,/REQUIRED_SKILL_ACTIVATION_PROOF_MISMATCH/));
    await db.exec(activate);
    check('activated',(await activations()).length===before.length+1);
    check('activate_duplicate',await denied(activate,/REQUIRED_SKILL_ACTIVATION_ALREADY_PRESENT/));
  }
  console.log('REQUIRED_SKILL_COMPONENT_CASES='+JSON.stringify(checks));
  assert.deepEqual(checks.filter(c=>!c.ok),[]);
  console.log(`REQUIRED_SKILL_COMPONENT_PG17_PASS ${checks.length}/${checks.length} fixture_only=true`);
}
