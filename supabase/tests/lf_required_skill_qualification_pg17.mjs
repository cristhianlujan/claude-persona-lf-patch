// Isolated PG17 component carrier: replay the exact QUALIFY and ACTIVATE migrations of each
// server-computed VALIDATOR fact. Train rows and the Router marker are fixtures, never a live receipt.
import assert from 'node:assert/strict';
import {readFile,readdir} from 'node:fs/promises';

// One entry per fact, in publication order: a new fact adds data here, not a new carrier.
const FACTS=[
  {subject:'live_evidence_valid',base:'_lf_harness_p5_creator_read_evidence_v1.sql',code:'P5C_EVIDENCE',cases:7,
    install:[['CREATE FUNCTION private.lf_g05_evidence_valid_v4(','CREATE OR REPLACE FUNCTION private.lf_d06_validation_run_v1('],
      ['INSERT INTO private.lf_component_revisions_v1(','-- The declaration refines']]},
  {subject:'required_skills_completed',base:'_lf_d06_required_skill_v1.sql',code:'REQUIRED_SKILL',cases:9,
    install:[['CREATE FUNCTION private.lf_profile_required_skills_completed_v1(','CREATE OR REPLACE FUNCTION private.lf_d06_validation_run_v1(']]},
  {subject:'child_operations_closed',base:'_lf_d06_child_operations_closed_v1.sql',code:'CHILD_OPERATION',cases:16,
    install:[['CREATE FUNCTION private.lf_profile_open_child_operations_v1(','DO $patch$'],
      ['INSERT INTO private.lf_component_revisions_v1(','-- Las 3 hijas']],
    descriptor:/\[\$o\$('private\.lf_profile_required_skills_completed_v1\(text\)','boolean'::regtype\)\n)\$o\$,\s*\$n\$([\s\S]*?)\$n\$\]/},
];

export async function runRequiredSkillQualification({db,query,value,train,migrationsDir}) {
  const entries=await readdir(migrationsDir);
  const found=entries.filter(n=>/^\d{14}_lf_component_qualify_(validator|agent)_[0-9a-f]{64}\.sql$/.test(n));
  if (!found.length) return;
  const read=n=>readFile(new URL(n,migrationsDir),'utf8');
  const live=await read(entries.find(n=>n.endsWith('_lf_d06_live_validation_v1.sql')));
  const cut=(text,from,to)=>{
    const a=text.indexOf(from),b=text.indexOf(to,a+from.length);
    assert.ok(a>=0&&b>a,from);
    return text.slice(a,b);
  };
  // The carrier has no Núcleo catalogue: only the fact row the contract reads.
  await db.exec(`CREATE SCHEMA IF NOT EXISTS plataforma;
CREATE TABLE IF NOT EXISTS plataforma.nucleo_hechos(codigo text PRIMARY KEY,tipo_dato text,unidad text,descripcion text);
CREATE TABLE IF NOT EXISTS public.lf_skill_invocation_v1(skill_run_id text PRIMARY KEY,parent_execution_id text,child_execution_id text,skill_code text,status text);
CREATE TABLE IF NOT EXISTS public.lf_profile_skill_selection_receipt_v1(skill_run_id text,parent_execution_id text,skill_code text,selection_evidence jsonb,selection_sha256 text);
`);
  // Exact published type binding, resolver and registration; only the three older facts are left out.
  await db.exec(cut(live,'ALTER TABLE public.lf_qualification_receipts DROP CONSTRAINT','-- The fact code is the component key.'));
  await db.exec(cut(live,'CREATE FUNCTION private.lf_validator_contract_v1(','INSERT INTO private.lf_component_revisions_v1('));
  await db.exec(cut(live,'CREATE FUNCTION private.lf_d06_validator_resolve_v1(','CREATE FUNCTION private.lf_d06_validation_plan_v1('));
  const agent=found.some(n=>n.includes('_qualify_agent_'));
  if (agent) {
    const p5=await read(entries.find(n=>n.endsWith('_lf_harness_agent_component_v1.sql')));
    await db.exec(cut(p5,'ALTER TABLE public.lf_qualification_receipts DROP CONSTRAINT','INSERT INTO plataforma.nucleo_errores('));
    await db.exec("CREATE TABLE IF NOT EXISTS plataforma.nucleo_errores(codigo text PRIMARY KEY,puerta text,significado text,accion text)");
    await db.exec(cut(p5,'INSERT INTO plataforma.nucleo_errores(','-- Read only: existing owner pin'));
  }
  let qualified=0;
  const facts=[...FACTS];
  if (agent) facts.push({subject:'LF-P5C-CODEX-CREATOR-READ-V1',base:'_lf_harness_p5_creator_agent_v1.sql',code:'P5C_AGENT',cases:4,install:[]});
  for (const {subject,base,code,cases,install,descriptor} of facts) {
    const type=code==='P5C_AGENT'?'AGENT':'VALIDATOR';
    const source=entries.filter(n=>n.endsWith(base));
    assert.equal(source.length,1,base);
    const published=await read(source[0]);
    if (type==='VALIDATOR') await query("INSERT INTO plataforma.nucleo_hechos(codigo,tipo_dato) VALUES($1,'boolean')",[subject]);
    if (descriptor) {
      // The migration edits the published descriptor in place: apply that same edit here.
      const edit=published.match(descriptor);
      assert.ok(edit,'descriptor edit');
      const body=await value("SELECT pg_get_functiondef('private.lf_validator_descriptor_v1(text)'::regprocedure) value");
      assert.equal(body.split(edit[1]).length,2);
      await db.exec(body.replace(edit[1],()=>edit[2]));
    }
    if (subject==='live_evidence_valid') {
      // Only the component carrier needs this disposable registry shape for the function signature.
      await db.exec("CREATE TABLE IF NOT EXISTS private.lf_typed_evidence_schema_registry_v3(schema_version text,active boolean,validator_version text,required_keys text[],registry_sha256 text,description text)");
    }
    for (const [from,to] of install) await db.exec(cut(published,from,to));
    if (type==='AGENT') {
      // The independent receiver already tests the complete Train migration. Use that descriptor here.
      const descriptor=published.match(/descriptor constant jsonb:='([^']+)'/);
      assert.ok(descriptor);
      await query("INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation) VALUES('AGENT',$1,private.lf_agent_contract_v1($1),$2::jsonb)",[subject,descriptor[1]]);
    }
    const reg=await value("SELECT to_jsonb(r) value FROM private.lf_component_revisions_v1 r WHERE component_type=$2 AND component_code=$1",[subject,type]);
    const revision=reg.revision_sha256;
  const files=found.filter(n=>n.endsWith(revision+'.sql'));
    if (!files.length) continue;
    assert.equal(files.length,1);
    qualified+=1;
    const file=files[0],sql=await read(file);
    const denies=suffix=>new RegExp(code+'_'+suffix);
    const activations=()=>value("SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]') value FROM private.lf_component_activations_v1 a");
    const receipts=()=>value("SELECT count(*)::int value FROM public.lf_qualification_receipts WHERE subject_type=$2 AND subject_code=$1",[subject,type]);
    const denied=async(candidate,pattern)=>{
      try { await db.exec(candidate); return false; }
      catch(err) { if(!pattern.test(String(err.message))) throw err; return true; }
      finally { await db.exec('ROLLBACK'); }
    };
    const checks=[];
    const check=(name,ok)=>checks.push({name,ok:ok===true,action:'Correct the exact evidence or authority and rerun.'});
    const before=await activations();
    check('qualify_without_train',await denied(sql,denies('QUALIFICATION_AUTHORITY_REQUIRED')));
    const authority=await train('QUALIFY',revision,{type:type.toLowerCase(),targetVersion:file.slice(0,14)});
    check('qualify_wrong_contract',await denied(sql.replace(reg.contract_sha256,'0'.repeat(64)),denies('QUALIFICATION_SOURCE_DRIFT')));
    check('no_residue',await receipts()===0);
    await db.exec(sql);
    const q=await value("SELECT to_jsonb(q) value FROM public.lf_qualification_receipts q WHERE subject_type=$2 AND subject_code=$1",[subject,type]);
    check('receipt',q?.lifecycle_state_code==='QUAL_QUALIFIED'&&q.revision_sha256===revision&&q.source_execution_id===authority);
    check('all_cases',await value("SELECT count(*)::int value FROM public.lf_test_runs WHERE suite_run_id=$1 AND status='PASS'",[q.suite_run_ids[0]])===cases);
    check('not_activated',JSON.stringify(await activations())===JSON.stringify(before));
    check('qualify_duplicate',await denied(sql,denies('QUALIFICATION_PREEXISTING_STATE')));

    const activation=entries.filter(n=>n.endsWith('_lf_component_activate_'+type.toLowerCase()+'_'+revision+'.sql'));
    if (activation.length) {
      assert.equal(activation.length,1);
      const activationSql=await read(activation[0]);
      // Bind only the two production receipt identifiers to the isolated QUALIFY above.
      const activate=activationSql.replace(/(qualification constant uuid := ')[^']+/,'$1'+q.qualification_id)
        .replace(/(qualification_train constant text := ')[^']+/,'$1'+authority);
      check('activate_without_train',await denied(activate,denies('ACTIVATION_AUTHORITY_REQUIRED')));
      await train('ACTIVATE',revision,{type:type.toLowerCase(),targetVersion:activation[0].slice(0,14)});
      check('unfinished_qualify',await denied(activate,denies('ACTIVATION_PROOF_MISMATCH')));
      await query("UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE execution_id=$1",[authority]);
      check('foreign_receipt',await denied(activationSql,denies('ACTIVATION_PROOF_MISMATCH')));
      await db.exec(activate);
      check('activated',(await activations()).length===before.length+1);
      check('activate_duplicate',await denied(activate,denies('ACTIVATION_ALREADY_PRESENT')));
    }
    console.log(code+'_COMPONENT_CASES='+JSON.stringify(checks));
    assert.deepEqual(checks.filter(c=>!c.ok),[]);
    console.log(`${code}_COMPONENT_PG17_PASS ${checks.length}/${checks.length} fixture_only=true`);
  }
  assert.equal(qualified,found.length,'every published QUALIFY must match a fact in FACTS');
}
