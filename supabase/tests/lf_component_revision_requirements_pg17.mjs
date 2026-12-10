import assert from 'node:assert/strict';
import {readFile,readdir} from 'node:fs/promises';
import {resolve,join} from 'node:path';
import {pathToFileURL} from 'node:url';
const {PGlite}=await import(pathToFileURL(resolve(process.argv[2],'index.js')));
const {pgcrypto}=await import(pathToFileURL(join(process.argv[2],'contrib','pgcrypto.js')));
const db=new PGlite({extensions:{pgcrypto}});
const fixture=JSON.parse(await readFile(new URL('./fixtures/lf_component_revision_requirements_fixture_v1.json',import.meta.url),'utf8'));
const migrations=new URL('../migrations/',import.meta.url);
const names=(await readdir(migrations)).filter(x=>x.endsWith('_'+fixture.migration_name+'.sql'));
assert.equal(names.length,1);
const migration=await readFile(new URL(names[0],migrations),'utf8');
const val=async(sql,args=[]) => (await db.query(sql,args)).rows[0].value;
const cases=[];
const check=(name,ok)=>{assert.equal(ok,true,name);cases.push({case:name,status:'PASS'});};
const cap='TEST_COMPONENT', r1='a'.repeat(64), r2='b'.repeat(64), r3='c'.repeat(64);
const run1='11111111-1111-4111-8111-111111111111',run2='22222222-2222-4222-8222-222222222222';
const c1='1'.repeat(64),c2='2'.repeat(64);
try{
 await db.exec(`
 CREATE SCHEMA private; CREATE SCHEMA extensions; CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
 CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
 CREATE TABLE public.lf_operation_execution(execution_id text,operation_code text,target_type text,status text,target_repo text,target_code text,target_path text,manifest jsonb);
 CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(text) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT jsonb_build_object('code',CASE WHEN $1 LIKE 'EXEC-DB-TRAIN-PR1-%' THEN 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' ELSE 'FIXTURE_DENIED' END)$$;
 CREATE TABLE public.lf_capability_version_registry(capability_code text,manifest_sha256 text,release_state text,manifest jsonb);
 CREATE TABLE public.lf_capability_registry(capability_code text,status text);
 CREATE TABLE private.lf_component_types_v1(component_type text,qualification_subject_type text);
 CREATE TABLE private.lf_component_revisions_v1(component_type text,component_code text,revision_sha256 text,contract_sha256 text);
 CREATE TABLE public.lf_test_requirement_bindings(binding_code text primary key, subject_type text,subject_code text,characteristic_code text,suite_code text,required boolean,min_pass_rate numeric,false_pass_tolerance integer,independent_review_required boolean,rollback_required boolean,currentness_mode text,activation_condition jsonb,effective_from timestamptz,status text,
  CONSTRAINT lf_capability_requirement_exact_v1 CHECK (subject_type<>'CAPABILITY' OR (subject_code ~ '^[A-Z][A-Z0-9_]*$' AND characteristic_code IS NULL AND currentness_mode='EXACT_REVISION' AND min_pass_rate=1 AND false_pass_tolerance=0 AND activation_condition='{"type":"ALWAYS"}'::jsonb) IS TRUE));
 CREATE TABLE public.lf_test_suite_runs(suite_run_id uuid primary key,suite_code text,status text,tests_total int,tests_passed int,tests_failed int,tests_blocked int,tests_review_required int,executor_type text,commit_sha text,manifest jsonb,metadata jsonb);
 CREATE TABLE public.lf_test_suite_cases(suite_code text,test_code text,status text,metadata jsonb);
 CREATE TABLE public.lf_test_runs(suite_run_id uuid,suite_code text,test_code text,status text,commit_sha text,actual_output jsonb,evidence_payload jsonb);
 CREATE TABLE public.lf_test_artifacts(suite_run_id uuid,artifact_type text,sha256 text,storage_ref text);
 CREATE TABLE public.lf_qualification_receipts(qualification_id uuid default gen_random_uuid(),subject_type text,subject_code text,subject_ref text,revision_sha256 text,lifecycle_state_code text default 'QUAL_DRAFT',invalidated_at timestamptz,qualified_at timestamptz,created_at timestamptz default now(),suite_set_fingerprint text,classification_fingerprint text,suite_run_ids uuid[],source_execution_id text,qualification_authority text,created_by_execution_id text,qualification_input jsonb,updated_at timestamptz,updated_by_execution_id text);
 CREATE TABLE public.lf_strategy_snapshots(id bigint,snapshot_code text);
 CREATE TABLE public.lf_strategy_test_characteristics(snapshot_id bigint,characteristic_code text,enabled boolean);
 CREATE FUNCTION public.lf_test_suite_revision_sha256_v1(text) RETURNS text LANGUAGE sql STABLE AS $$SELECT encode(extensions.digest(convert_to($1,'UTF8'),'sha256'),'hex')$$;
 CREATE FUNCTION public.lf_lifecycle_action_target_state_v1(text,text) RETURNS text LANGUAGE sql STABLE AS $$SELECT CASE $2 WHEN 'PASS_QUALIFICATION' THEN 'QUAL_QUALIFIED' WHEN 'INVALIDATE_QUALIFICATION' THEN 'QUAL_INVALIDATED' ELSE 'QUAL_IN_PROGRESS' END$$;
 CREATE FUNCTION public.lf_lifecycle_resolve_transition_v1(text,text,text) RETURNS text LANGUAGE sql STABLE AS $$SELECT public.lf_lifecycle_action_target_state_v1($1,$3)$$;
 CREATE FUNCTION private.lf_component_train_authorized_v1(text,text,text,text) RETURNS boolean LANGUAGE sql STABLE AS $$SELECT $1='FIXTURE-QUALIFY-V2' AND $2='QUALIFY' AND $3='CAPABILITY'$$;
 CREATE FUNCTION private.lf_component_compatibility_v1(text,text,text) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT '{"compatible":false}'::jsonb$$;
 `);
 // Exact deployed definitions; only suite digest, Router/Train and lifecycle
 // dependencies are fixtures. No real authorization or live qualification.
 const map=Object.fromEntries(fixture.functions.map(f=>[f.name,f]));
 for(const n of ['lf_test_requirement_applies_v1','lf_required_test_suite_fingerprint_v1','lf_component_digest_v1','lf_component_subject_type_v1','lf_component_proof_v1','lf_component_qualify_v1','lf_component_qualification_guard_v1','lf_qualification_current_v1'])
   await db.exec(map[n].definition.trim()+';');
 await db.exec("CREATE TRIGGER component_guard BEFORE INSERT OR UPDATE OR DELETE ON public.lf_qualification_receipts FOR EACH ROW EXECUTE FUNCTION private.lf_component_qualification_guard_v1()");
 const binding=async(code,suite,condition,subject=cap,type='CAPABILITY')=>db.query(`INSERT INTO public.lf_test_requirement_bindings VALUES($1,$2,$3,NULL,$4,true,1,0,false,false,'EXACT_REVISION',$5,now()-interval '1 minute','ACTIVE')`,[code,type,subject,suite,condition]);
 const addRun=async(id,suite,rev,contract)=>{const hash=await val('SELECT public.lf_test_suite_revision_sha256_v1($1) value',[suite]);const evidence='e'.repeat(64),commit='f'.repeat(40);
 await db.query(`INSERT INTO public.lf_test_suite_runs VALUES($1,$2,'PASSED',2,2,0,0,0,'GITHUB_ACTIONS_NORMALIZED_CI',$3,$4,$5)`,[id,suite,commit,{exact_case_set:true,external_ci_evidence_sha256:evidence,source_ref:'fixture://'+suite},{recorder:'lf_record_external_ci_suite_evidence_v1',subject_type:'CAPABILITY',subject_code:cap,revision_sha256:rev,suite_revision_sha256:hash}]);
 await db.query("INSERT INTO public.lf_test_artifacts VALUES($1,'CI_RUN',$2,$3)",[id,evidence,'fixture://'+suite]);
 for(const [code,role] of [['positive','POSITIVE'],['negative','NEGATIVE']]){
 await db.query("INSERT INTO public.lf_test_suite_cases VALUES($1,$2,'ACTIVE',$3)",[suite,code,{qualification_role:role}]);
 await db.query("INSERT INTO public.lf_test_runs VALUES($1,$2,$3,'PASS',$4,$5,$6)",[id,suite,code,commit,{subject_code:cap,revision_sha256:rev,contract_sha256:contract,suite_revision_sha256:hash},{external_ci_evidence_sha256:evidence}]);
 }};
 const old={type:'ALWAYS'},exact=revision_sha256=>({type:'COMPONENT_REVISION_EXACT',revision_sha256});
 const proof=(rev,contract,runs)=>val("SELECT private.lf_component_proof_v1('CAPABILITY',$1,$2,$3,$4::uuid[]) value",[cap,rev,contract,runs]);
 const curr=rev=>val("SELECT public.lf_qualification_current_v1('CAPABILITY',$1,$2) value",[cap,rev]);
 const fp=rev=>val("SELECT public.lf_required_test_suite_fingerprint_v1('CAPABILITY',$1,$2) value",[cap,rev]);
 await db.query("INSERT INTO public.lf_capability_registry VALUES($1,'ACTIVE')",[cap]);
 for(const rev of [r1,r2,r3])await db.query("INSERT INTO public.lf_capability_version_registry VALUES($1,$2,'RELEASED',$3)",[cap,rev,{contract:{revision:rev}}]);
 const d1=await val("SELECT private.lf_component_digest_v1(jsonb_build_object('revision',$1::text)) value",[r1]);
 const d2=await val("SELECT private.lf_component_digest_v1(jsonb_build_object('revision',$1::text)) value",[r2]);
 await binding('legacy-v1','suite-v1',old);await addRun(run1,'suite-v1',r1,d1);await binding('legacy-operation','suite-operation',old,'TEST_OPERATION','OPERATION');
 const historical=await val("SELECT public.lf_required_test_suite_fingerprint_v1('CAPABILITY',$1) value",[cap]);
 const operationFp=await val("SELECT public.lf_required_test_suite_fingerprint_v1('OPERATION','TEST_OPERATION') value");
 // Historical receipt fixture is inserted before installing the existing guard;
 // only the new V2 issuance below exercises the actual writer and guard.
 await db.exec('ALTER TABLE public.lf_qualification_receipts DISABLE TRIGGER component_guard');
 await db.query("INSERT INTO public.lf_qualification_receipts(subject_type,subject_code,revision_sha256,lifecycle_state_code,qualified_at,suite_set_fingerprint,classification_fingerprint,suite_run_ids) VALUES('CAPABILITY',$1,$2,'QUAL_QUALIFIED',now(),$3,$4,$5::uuid[])",[cap,r1,historical,d1,[run1]]);
 await db.exec('ALTER TABLE public.lf_qualification_receipts ENABLE TRIGGER component_guard');
 check('legacy positive before change',await proof(r1,d1,[run1])&&await curr(r1));
 const code=names[0].slice(0,-4),train='EXEC-DB-TRAIN-PR1-'+code.slice(0,14)+'-R1';
 await db.query("INSERT INTO public.lf_operation_execution VALUES($1,'ACTUALIZACION_DB_LF','MIGRATION','IN_PROGRESS','cristhianlujan/claude-persona-lf-patch',$2,$3,$4)",[train,code,'supabase/migrations/'+code+'.sql',{producer:'lf-migration-merge-train',pr:'1',train_run_id:'1'}]);
 await db.exec(migration);
 check('old always fingerprint and current unchanged',(await fp(r1))===historical&&await curr(r1)&&await proof(r1,d1,[run1]));
 check('non capability legacy unchanged',operationFp===await val("SELECT public.lf_required_test_suite_fingerprint_v1('OPERATION','TEST_OPERATION',$1) value",[r2]));
 // A later governed binding migration would do this exact scope transition.
 // These are disposable fixture rows, not live policy mutations.
 await db.query("UPDATE public.lf_test_requirement_bindings SET activation_condition=$1 WHERE binding_code='legacy-v1'",[exact(r1)]);
 await binding('exact-v2','suite-v2',exact(r2));await addRun(run2,'suite-v2',r2,d2);
 check('historical revision remains qualified',(await fp(r1))===historical&&await curr(r1)&&await proof(r1,d1,[run1]));
 check('revision-specific proof accepts exact V2',await proof(r2,d2,[run2]));
 check('crossed evidence or contract rejected',!await proof(r2,d2,[run1])&&!await proof(r2,d1,[run2])&&!await proof(r1,d1,[run2]));
 check('uncovered registered revision blocked',!await proof(r3,d2,[run2])&&!await curr(r3));
 check('unknown revision blocked',!await proof('d'.repeat(64),d2,[run2]));
 let ambiguous=false;try{await val("SELECT public.lf_required_test_suite_fingerprint_v1('CAPABILITY',$1) value",[cap]);}catch(e){ambiguous=String(e.message).includes('LF_COMPONENT_REVISION_REQUIRED');}check('legacy ambiguous lookup fails closed',ambiguous);
 check('not qualified solely by proof',!await curr(r2));
 const qual=await val("SELECT private.lf_component_qualify_v1('CAPABILITY',$1,$2,$3::uuid[],'FIXTURE-QUALIFY-V2') value",[cap,r2,[run2]]);
 check('actual writer and guard record revision-specific fingerprint',Boolean(qual)&&await curr(r2)&&(await fp(r2))===await val('SELECT suite_set_fingerprint value FROM public.lf_qualification_receipts WHERE qualification_id=$1',[qual]));

 // Real normalized recorder metadata has no subject/revision at suite level.
 // Only case outputs have exact identity. Reproduce the live false negative.
 const historicalAuthority='LF_COMPONENT_QUALIFICATION_V1';
 await db.exec('ALTER TABLE public.lf_qualification_receipts DISABLE TRIGGER component_guard');
 await db.query("UPDATE public.lf_qualification_receipts SET qualification_authority=$1 WHERE revision_sha256=$2",[historicalAuthority,r1]);
 await db.exec('ALTER TABLE public.lf_qualification_receipts ENABLE TRIGGER component_guard');
 await db.exec("UPDATE public.lf_test_suite_runs SET metadata=metadata-ARRAY['subject_type','subject_code','revision_sha256','suite_revision_sha256']");
 check('normalized metadata reproduces legacy readback failure',!await curr(r1)&&!await curr(r2)&&await proof(r1,d1,[run1])&&await proof(r2,d2,[run2]));
 // Exact live proof ACL and invoker-role prerequisite fixture.
 await db.exec("CREATE ROLE supabase_read_only_user; REVOKE ALL ON FUNCTION private.lf_component_proof_v1(text,text,text,text,uuid[]) FROM PUBLIC; GRANT USAGE ON SCHEMA private,extensions TO service_role,supabase_read_only_user; GRANT SELECT ON ALL TABLES IN SCHEMA public TO service_role,supabase_read_only_user");
 const next=(await readdir(migrations)).filter(x=>x.endsWith('_lf_component_normalized_currentness_v1.sql'));
 assert.equal(next.length,1);
 const nextCode=next[0].slice(0,-4),nextTrain='EXEC-DB-TRAIN-PR1-'+nextCode.slice(0,14)+'-R2';
 await db.query("UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE execution_id=$1",[train]);
 await db.query("INSERT INTO public.lf_operation_execution VALUES($1,'ACTUALIZACION_DB_LF','MIGRATION','IN_PROGRESS','cristhianlujan/claude-persona-lf-patch',$2,$3,$4)",[nextTrain,nextCode,'supabase/migrations/'+nextCode+'.sql',{producer:'lf-migration-merge-train',pr:'1',train_run_id:'2'}]);
 await db.exec(await readFile(new URL(next[0],migrations),'utf8'));
 check('normalized historical and exact successor readback use proof',await curr(r1)&&await curr(r2));
 check('normalized evidence is not rewritten',(await val("SELECT count(*)::int value FROM public.lf_test_suite_runs WHERE metadata ? 'subject_code'"))===0);
 for(const role of ['service_role','supabase_read_only_user']){
   await db.exec('SET ROLE '+role);
   try{check('invoker readback '+role,await curr(r1)&&await curr(r2));}finally{await db.exec('RESET ROLE');}
 }
 check('no proof grant to public roles',!await val("SELECT has_function_privilege('anon','private.lf_component_proof_v1(text,text,text,text,uuid[])','EXECUTE') value")&&!await val("SELECT has_function_privilege('authenticated','private.lf_component_proof_v1(text,text,text,text,uuid[])','EXECUTE') value"));
 await db.query("UPDATE public.lf_test_runs SET actual_output=jsonb_set(actual_output,'{revision_sha256}',to_jsonb($1::text)) WHERE suite_run_id=$2 AND test_code='positive'",[r1,run2]);
 check('crossed normalized evidence invalidates only successor',await curr(r1)&&!await curr(r2));
 await db.query("UPDATE public.lf_test_runs SET actual_output=jsonb_set(actual_output,'{revision_sha256}',to_jsonb($1::text)) WHERE suite_run_id=$2 AND test_code='positive'",[r2,run2]);
 await binding('universal','universal-suite',old);
 check('universal obligation is not bypassed',!await proof(r1,d1,[run1])&&!await proof(r2,d2,[run2])&&!await curr(r1)&&!await curr(r2));
 console.log(JSON.stringify({scope:'DISPOSABLE_PG17_COMPONENT_REQUIREMENT_SELECTION_ONLY',server_version:await val("SELECT current_setting('server_version') value"),cases,live_writes:0,real_train_authority:false}));
}finally{await db.close();}
