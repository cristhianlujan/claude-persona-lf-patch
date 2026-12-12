import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {resolve,join} from 'node:path';
import {pathToFileURL} from 'node:url';
const [repoPath,distribution]=process.argv.slice(2);
const repo=resolve(repoPath);
const {PGlite}=await import(pathToFileURL(join(distribution,'index.js')));
const git=(args)=>execFileSync('git',['-C',repo,...args],{encoding:'utf8'});
const read=(p)=>git(['show','HEAD:'+p]);
function def(path,name){
 const source=read(path);
 const start=source.search(new RegExp('CREATE (?:OR REPLACE )?FUNCTION '+name.replaceAll('.','\\.')+'\\s*\\(','i'));
 assert.notEqual(start,-1,name);
 const tail=source.slice(start),tag=tail.match(/\bAS\s+(\$[a-zA-Z_]*\$)/i);
 assert.ok(tag,name);
 const end=tail.indexOf(tag[1],tag.index+tag[0].length);
 assert.notEqual(end,-1,name);
 return tail.slice(0,end+tag[1].length)+';';
}
const db=new PGlite();
const get=async(sql,args=[]) => (await db.query(sql,args)).rows[0].result;
let passed=0;
const check=async(label,id,output,code,want,extra={})=>{
 const v=await get('select private.lf_resolve_artifact_destination_v3($1,$2,$3) result',[id,output,code]);
 assert.equal(v.decision,want,label);
 assert.equal(v.effect_authority,false,label);
 assert.equal(v.ready,want==='READY_TO_RESOLVE',label);
 for(const [k,value] of Object.entries(extra)) assert.deepEqual(v[k],value,label);
 passed++; console.log('PASS '+label);
 return v;
};
try {
 assert.match(await get("select current_setting('server_version') result"),/^17\./);
 await db.exec(`
 CREATE SCHEMA private; CREATE SCHEMA extensions;
 CREATE FUNCTION extensions.digest(data bytea,text) RETURNS bytea LANGUAGE sql IMMUTABLE STRICT AS $$SELECT sha256(data)$$;
 CREATE TABLE public.lf_operation_execution(execution_id text PRIMARY KEY,operation_code text,target_type text,status text,target_repo text,target_path text);
 CREATE TABLE public.lf_operation_registry(operation_code text PRIMARY KEY,applies_to_asset_type text);
 CREATE TABLE public.lf_operation_contracts(operation_code text,contract_code text,status text,allowed jsonb);
 CREATE TABLE public.lf_operation_step_contracts(operation_code text,step_id text,step_order integer,execution_order integer,status text);
 CREATE TABLE public.lf_operation_judges(operation_code text,judge_code text,status text);
 CREATE TABLE public.lf_router_action_registry(operation_code text,asset_type text,action_code text,status text);
 CREATE TABLE private.lf_execution_pins_v1(execution_id text,pin_kind text,pin_key text,seq bigint,pin_sha256 text,pin_payload jsonb);
 CREATE TABLE private.lf_component_revisions_v1(component_type text,component_code text,contract jsonb,implementation jsonb,contract_sha256 text,revision_sha256 text);
 CREATE TABLE public.lf_artifact_destination_registry(destination_code text PRIMARY KEY,operation_code text,artifact_type text,repo text,branch text,base_folder text,status text,package_mode text);
 `);
 const revision='supabase/migrations/20261211062500_lf_operation_revision_material_v1.sql';
 await db.exec(def('supabase/migrations/20261208211000_lf_evaluator_independent_revision_v1.sql','private.lf_component_digest_v1'));
 await db.exec(def('supabase/migrations/20261210030000_lf_harness_lifecycle_generic_v1.sql','private.lf_execution_pin_current_v1'));
 await db.exec(def(revision,'private.lf_operation_revision_material_v1'));
 await db.exec(def(revision,'public.lf_operation_revision_sha256_v1'));
 await db.exec(def('supabase/migrations/20261211100142_lf_operation_candidate_readback_v1.sql','private.lf_operation_revision_material_ref_v1'));
 await db.exec(read('sandbox/lf_contract_gate_test/destination_resolution_v3/resolver_candidate.sql'));
 await db.exec(`
 INSERT INTO public.lf_operation_registry VALUES ('CREATOR_FIXTURE','PROFILE'),('NEW_OPERATION_FIXTURE','UNSEEN_ENTITY'),('LEGACY_FIXTURE','PERFIL');
 INSERT INTO public.lf_operation_contracts VALUES
 ('CREATOR_FIXTURE','C1','ACTIVE','{"destination_selection":{"schema_version":"LF_OPERATION_DESTINATION_SELECTION_V1","entity_type":"PROFILE","allowed_output_types":["PROFILE_PACK"],"default_output_type":"PROFILE_PACK"}}'),
 ('NEW_OPERATION_FIXTURE','N1','ACTIVE','{"destination_selection":{"schema_version":"LF_OPERATION_DESTINATION_SELECTION_V1","entity_type":"UNSEEN_ENTITY","allowed_output_types":["UNSEEN_FILE","UNSEEN_BUNDLE"],"default_output_type":"UNSEEN_BUNDLE"}}'),
 ('LEGACY_FIXTURE','L1','ACTIVE','{}');
 INSERT INTO public.lf_artifact_destination_registry VALUES
 ('pack','CREATOR_FIXTURE','PROFILE_PACK','example/repo','main','profiles','ACTIVE','MULTI_FILE_PACK'),
 ('file','CREATOR_FIXTURE','PROFILE_FILE','example/repo','main','profiles','ACTIVE','SINGLE_FILE'),
 ('bound','CREATOR_FIXTURE','PROFILE_PACK','example/repo','candidate','profiles','BINDING_ONLY','MULTI_FILE_PACK'),
 ('unseen_file','NEW_OPERATION_FIXTURE','UNSEEN_FILE','example/repo','main','outputs','ACTIVE','SINGLE_FILE'),
 ('unseen_bundle','NEW_OPERATION_FIXTURE','UNSEEN_BUNDLE','example/repo','main','outputs','ACTIVE','MULTI_FILE_PACK');
 INSERT INTO public.lf_operation_execution VALUES
 ('fresh','CREATOR_FIXTURE','PROFILE','IN_PROGRESS','example/repo','profiles/new'),
 ('legacy','LEGACY_FIXTURE','PERFIL','IN_PROGRESS','example/repo','profiles/old'),
 ('wrong_identity','CREATOR_FIXTURE','PERFIL','IN_PROGRESS','example/repo','profiles/new'),
 ('unknown_identity','CREATOR_FIXTURE','UNKNOWN','IN_PROGRESS','example/repo','profiles/new'),
 ('unseen','NEW_OPERATION_FIXTURE','UNSEEN_ENTITY','IN_PROGRESS','example/repo','outputs/new'),
 ('bad_repo','CREATOR_FIXTURE','PROFILE','IN_PROGRESS','wrong/repo','profiles/new'),
 ('bad_path','CREATOR_FIXTURE','PROFILE','IN_PROGRESS','example/repo','profiles/../escape'),
 ('no_pin','CREATOR_FIXTURE','PROFILE','IN_PROGRESS','example/repo','profiles/new'),
 ('bad_source','CREATOR_FIXTURE','PROFILE','IN_PROGRESS','example/repo','profiles/new'),
 ('stale','CREATOR_FIXTURE','PROFILE','IN_PROGRESS','example/repo','profiles/new'),
 ('closed','CREATOR_FIXTURE','PROFILE','CLOSED','example/repo','profiles/new');
 INSERT INTO private.lf_execution_pins_v1
 SELECT execution_id,'OPERATION_REVISION',operation_code,1,
   CASE WHEN execution_id='stale' THEN repeat('a',64) ELSE public.lf_operation_revision_sha256_v1(operation_code) END,
   jsonb_build_object('source',CASE WHEN execution_id='bad_source' THEN 'EXISTING_EXECUTION_REVISION_PIN' ELSE 'OPERATION_REVISION_AT_ADMISSION' END)
 FROM public.lf_operation_execution WHERE execution_id<>'no_pin';
 `);
 const fresh=await check('fresh canonical entity -> pack','fresh',null,null,'READY_TO_RESOLVE',{artifact_type:'PROFILE_PACK',entity_type:'PROFILE'});
 await check('explicit allowed pack','fresh','PROFILE_PACK',null,'READY_TO_RESOLVE');
 await check('file disallowed for full creator','fresh','PROFILE_FILE',null,'BLOCK_OUTPUT_NOT_ALLOWED');
 await check('wrong explicit destination','fresh','PROFILE_PACK','file','BLOCK_EXPLICIT_DESTINATION_INVALID');
 await check('binding-only explicit','fresh','PROFILE_PACK','bound','READY_TO_RESOLVE');
 await check('legacy policy absent','legacy',null,null,'BLOCK_DESTINATION_POLICY_UNATTESTED');
 await check('wrong identity','wrong_identity',null,null,'BLOCK_ENTITY_MISMATCH');
 await check('unknown identity','unknown_identity',null,null,'BLOCK_ENTITY_MISMATCH');
 await check('unseen operation default','unseen',null,null,'READY_TO_RESOLVE',{artifact_type:'UNSEEN_BUNDLE'});
 await check('unseen operation explicit file','unseen','UNSEEN_FILE',null,'READY_TO_RESOLVE',{artifact_type:'UNSEEN_FILE'});
 await check('unknown output','unseen','UNKNOWN',null,'BLOCK_OUTPUT_NOT_ALLOWED');
 await check('repo mismatch','bad_repo',null,null,'BLOCK_TARGET_REPO_MISMATCH');
 await check('path traversal','bad_path',null,null,'BLOCK_TARGET_PATH_OUTSIDE_DESTINATION');
 await check('missing pin','no_pin',null,null,'BLOCK_OPERATION_REVISION_UNATTESTED');
 await check('untrusted pin source','bad_source',null,null,'BLOCK_OPERATION_REVISION_UNATTESTED');
 await check('stale unarchived pin','stale',null,null,'BLOCK_OPERATION_REVISION_UNATTESTED');
 await check('closed execution','closed',null,null,'BLOCK_EXECUTION_NOT_ACTIVE');
 await check('unknown execution','missing',null,null,'BLOCK_UNKNOWN_EXECUTION');
 await db.exec("INSERT INTO public.lf_artifact_destination_registry SELECT 'duplicate',operation_code,artifact_type,repo,branch,base_folder,status,package_mode FROM public.lf_artifact_destination_registry WHERE destination_code='pack'");
 await check('ambiguous default','fresh',null,null,'BLOCK_AMBIGUOUS_DESTINATION');
 await db.exec("DELETE FROM public.lf_artifact_destination_registry WHERE destination_code='duplicate'");
 await db.exec(`
 INSERT INTO private.lf_component_revisions_v1
 SELECT 'OPERATION','CREATOR_FIXTURE',private.lf_operation_revision_material_v1('CREATOR_FIXTURE'),
 '{"schema_version":"LF_OPERATION_REVISION_MATERIAL_V1"}',public.lf_operation_revision_sha256_v1('CREATOR_FIXTURE'),
 public.lf_operation_revision_sha256_v1('CREATOR_FIXTURE');
 UPDATE public.lf_operation_contracts SET allowed='{}' WHERE operation_code='CREATOR_FIXTURE';
 `);
 const old=await check('archived pin preserves policy after live change','fresh',null,null,'READY_TO_RESOLVE');
 assert.equal(old.operation_revision_sha256,fresh.operation_revision_sha256);
 assert.match(old.operation_material_ref,/private\/lf_component_revisions_v1/);
 await db.exec("UPDATE private.lf_component_revisions_v1 SET contract='{}' WHERE component_code='CREATOR_FIXTURE'");
 await check('tampered archive cannot authorize selection','fresh',null,null,'BLOCK_OPERATION_MATERIAL_MISMATCH');
 console.log(JSON.stringify({suite:'LF_DESTINATION_OUTPUT_HOMOLOGATION_CANDIDATE_PG17',passed,effect_authority:false,fixture_only:true}));
} finally {await db.close();}
