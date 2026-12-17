import assert from 'node:assert/strict';
import {readFile,readdir} from 'node:fs/promises';
import {pathToFileURL} from 'node:url';
import {resolve} from 'node:path';
const {PGlite}=await import(pathToFileURL(resolve(process.argv[2],'index.js')));
const f=JSON.parse(await readFile(new URL('./fixtures/lf_creator_flexible_r06_v1.json',import.meta.url),'utf8'));
const db=new PGlite();
const q=async(s,p=[]) => (await db.query(s,p)).rows;
const v=async(s,p=[]) => (await q(s,p))[0]?.value;
try {
 assert.match(await v("select current_setting('server_version') value"),/^17\./);
 await db.exec(`
 CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role; CREATE SCHEMA private;
 CREATE TABLE public.lf_router_business_catalog_v1(business_code text primary key,status text);
 CREATE TABLE public.lf_profile_selector_policy_v1(profile_code text primary key,channels text[]);
 CREATE TABLE public.lf_profile_selection_registry_v1(profile_code text primary key,descriptor_status text);
 CREATE TABLE public.lf_skill_catalog_v1(skill_code text primary key,description text,required_operation text,handler_fn text,effect text,input_required text[],status text,opener_fn text,child_caller jsonb,runtime_slug text);
 CREATE TABLE public.lf_skill_selection_registry_v1(skill_code text primary key references public.lf_skill_catalog_v1,descriptor jsonb,source_kind text,source_ref text,source_revision text,descriptor_status text,stale_reason text);
 CREATE TABLE public.lf_skill_selector_policy_v1(profile_code text,skill_code text references public.lf_skill_catalog_v1,channels text[],required_operation text,allowed_effects text[],selection_mode text,enabled boolean,applicability_contract jsonb,policy_evidence_ref text,owner_decision_required boolean,primary key(profile_code,skill_code,required_operation));
 CREATE TABLE public.lf_operation_execution(execution_id text primary key,operation_code text,status text,target_code text,manifest jsonb);
 `);
 for(const [table,items] of [['lf_router_business_catalog_v1',f.businesses],['lf_profile_selector_policy_v1',f.profiles],['lf_profile_selection_registry_v1',f.profiles],['lf_skill_catalog_v1',f.catalog],['lf_skill_selection_registry_v1',f.descriptors],['lf_skill_selector_policy_v1',f.policies]])
   await q('INSERT INTO public.'+table+' SELECT * FROM jsonb_populate_recordset(NULL::public.'+table+',$1::jsonb)',[JSON.stringify(items)]);
 await db.exec(f.original_prepare);
 const inputs=Object.fromEntries([...new Set(f.catalog.flatMap(c=>c.input_required))].map(k=>[k,'fixture']));
 const cases=[];
 for(const p of f.profiles)for(const channel of p.channels)for(const business of [null,...f.businesses.filter(b=>b.status==='ENABLED').map(b=>b.business_code)]){
   const id='R06_'+cases.length, ctx={profile_code:p.profile_code,channel,step:'40',request_text:'R06 fixture',input:{...inputs,execution_id:id}};
   if(business)await q("INSERT INTO public.lf_operation_execution VALUES($1,'EJECUCION_PERFIL_LF','IN_PROGRESS',$2,$3)",[id,p.profile_code,JSON.stringify({router_profile_handoff:{business,channel,literal_request:ctx.request_text}})]);
   cases.push({p:p.profile_code,channel,business,ctx});
 }
 const read=(c)=>v("SELECT public.lf_profile_skill_selection_prepare_context_v1($1,$2,NULL,$3::jsonb) value",[c.p,c.channel,JSON.stringify(c.ctx)]);
 const sets=x=>[...new Set(['skills','skill_candidates','required_skills','unavailable_skills'].flatMap(k=>(x[k]||[]).map(s=>s.skill_code)))].sort();
 const before=[];for(const c of cases)before.push(await read(c));
 const dir=new URL('../migrations/',import.meta.url);
 const files=(await readdir(dir)).filter(x=>/^\d{14}_lf_creator_flexible_r06_v1\.sql$/.test(x));
 assert.equal(files.length,1);
 await db.exec(await readFile(new URL(files[0],dir),'utf8'));
 const changes=[];for(let i=0;i<cases.length;i++){
   const after=await read(cases[i]),old=before[i];
   for(const s of sets(old))if(!sets(after).includes(s))changes.push({profile:cases[i].p,channel:cases[i].channel,business:cases[i].business,skill:s,change:'REMOVED'});
   for(const s of sets(after))if(!sets(old).includes(s))changes.push({profile:cases[i].p,channel:cases[i].channel,business:cases[i].business,skill:s,change:'ADDED'});
   if(old.status!==after.status)changes.push({profile:cases[i].p,channel:cases[i].channel,business:cases[i].business,old:old.status,new:after.status});
 }
 assert.equal(f.profiles.length,10);
 assert.deepEqual(changes,[],'R06 equivalence: exact profile/channel/business/skill differences');
 console.log('R06_PG17_PASS equivalence_10_profiles contexts='+cases.length);
 console.log('R06_EQUIVALENCE_PASS 10/10 contexts='+cases.length);
 const profile=f.profiles[0].profile_code,channel=f.profiles[0].channels[0],op='EJECUCION_PERFIL_LF';
 const criterion={subscription:{channels:[channel],allowed_effects:['READ_ONLY'],domains:['R06'],tags:['approved']}};
 const policy=async(code,enabled,contract=criterion,owner=false)=>q("INSERT INTO public.lf_skill_selector_policy_v1 VALUES($1,$2,ARRAY[$3],$4,ARRAY['READ_ONLY'],'SEMANTIC_OPTIONAL',$5,$6::jsonb,'fixture',$7)",[profile,code,channel,op,enabled,JSON.stringify(contract),owner]);
 const add=async(code,domain='R06',tags=['approved'],status='READY')=>{
   await q("INSERT INTO public.lf_skill_catalog_v1(skill_code,description,required_operation,handler_fn,effect,input_required,status) VALUES($1,'fixture',$2,'lf_skill_h_fixture','READ_ONLY','{}',$3)",[code,op,status]);
   await q("INSERT INTO public.lf_skill_selection_registry_v1(skill_code,descriptor,source_kind,source_ref,source_revision,descriptor_status) VALUES($1,$2::jsonb,'fixture','fixture','rev1','CURRENT')",[code,JSON.stringify({schema_version:'LF_SKILL_SELECTION_DESCRIPTOR_V1',domain,tags,selection_evidence:[{kind:'fixture'}]})]);
 };
 const resolveNow=()=>v('SELECT private.skill_resolve_v1($1,$2) value',[profile,channel]);
 const visible=async()=> (await resolveNow()).skills;
 await policy('*',true);
 const originalPolicies=await v("SELECT jsonb_agg(to_jsonb(p) ORDER BY skill_code) value FROM public.lf_skill_selector_policy_v1 p WHERE profile_code=$1",[profile]);
 await add('R06_MATCH');await add('R06_OTHER','OTHER');await add('R06_TAG','R06',['wrong']);await add('R06_DRAFT','R06',['approved'],'DRAFT');
 assert.equal((await visible()).find(s=>s.skill_code==='R06_MATCH')?.reason,'SUBSCRIPTION');
 for(const code of ['R06_OTHER','R06_TAG','R06_DRAFT'])assert.ok(!(await visible()).some(s=>s.skill_code===code));
 assert.deepEqual(await v("SELECT jsonb_agg(to_jsonb(p) ORDER BY skill_code) value FROM public.lf_skill_selector_policy_v1 p WHERE profile_code=$1",[profile]),originalPolicies);
 const prepared=await read(cases.find(c=>c.p===profile&&c.channel===channel&&!c.business));
 assert.ok(sets(prepared).includes('R06_MATCH'));
 console.log('R06_PG17_PASS late_binding');
 console.log('R06_LATE_BINDING_PASS');
 await policy('R06_MATCH',false,{});
 assert.ok(!(await visible()).some(s=>s.skill_code==='R06_MATCH'));
 await q("UPDATE public.lf_skill_selector_policy_v1 SET enabled=true WHERE skill_code='R06_MATCH'");
 assert.equal((await visible()).find(s=>s.skill_code==='R06_MATCH')?.reason,'EXPLICIT');
 await policy('R06_*',false);await add('R06_PREFIX');
 assert.ok(!(await visible()).some(s=>s.skill_code==='R06_PREFIX'));
 await q("UPDATE public.lf_skill_selector_policy_v1 SET enabled=true WHERE skill_code='R06_*'");
 assert.equal((await visible()).find(s=>s.skill_code==='R06_PREFIX')?.policy_skill_code,'R06_*');
 console.log('R06_PG17_PASS precedence_and_exclusion');
 await assert.rejects(policy('R06_MISSING',true,{}),/LF_SKILL_POLICY_EXACT_REFERENCE_MISSING/);
 await q("DELETE FROM public.lf_skill_selection_registry_v1 WHERE skill_code='R06_MATCH'");
 await assert.rejects(q("DELETE FROM public.lf_skill_catalog_v1 WHERE skill_code='R06_MATCH'"),/LF_SKILL_CATALOG_REFERENCE_RESTRICTED/);
 await policy('R06_BAD*',true,{subscription:{channels:[]}},true);
 const bad=await resolveNow(),codes=bad.validation_report.failures.map(x=>x.code);
 assert.equal(bad.validation_report.verdict,'FAIL');assert.deepEqual(bad.skills,[]);
 assert.ok(codes.includes('SKILL_SUBSCRIPTION_CRITERION_INVALID')&&codes.includes('SKILL_POLICY_CATALOG_SOURCE_INVALID'));
 assert.ok(bad.validation_report.failures.every(x=>x.action));
 console.log('R06_PG17_PASS fail_closed_and_reference_integrity');
 assert.equal(await v("SELECT has_function_privilege('anon','private.skill_resolve_v1(text,text)','EXECUTE') value"),false);
 assert.equal(await v("SELECT has_function_privilege('service_role','private.skill_resolve_v1(text,text)','EXECUTE') value"),true);
 console.log('R06_PG17_PASS read_only_acl');
} finally {await db.close();}
