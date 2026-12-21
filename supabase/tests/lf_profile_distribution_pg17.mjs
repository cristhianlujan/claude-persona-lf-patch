import assert from 'node:assert/strict';
import {readFile,readdir} from 'node:fs/promises';
import {pathToFileURL} from 'node:url';
import {resolve} from 'node:path';
const {PGlite}=await import(pathToFileURL(resolve(process.argv[2],'index.js')));
const fixture=JSON.parse(await readFile(new URL('./fixtures/lf_creator_flexible_r08_v1.json',import.meta.url),'utf8'));
const db=new PGlite();
const q=async(s,p=[]) => (await db.query(s,p)).rows;
const v=async(s,p=[]) => (await q(s,p))[0]?.value;
try {
 assert.match(await v("select current_setting('server_version') value"),/^17\./);
 await db.exec(`
 CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
 CREATE SCHEMA private; CREATE SCHEMA plataforma;
 CREATE TABLE private.lf_component_types_v1(component_type text primary key,execution_supported boolean);
 CREATE TABLE public.lf_operation_execution(execution_id text primary key,target_type text,target_code text);
 CREATE TABLE public.lf_capability_registry(capability_code text primary key,status text);
 CREATE TABLE public.lf_capability_version_registry(capability_code text references public.lf_capability_registry,version text,version_major int,version_minor int,version_patch int,release_state text,supersedes_version text,manifest_sha256 text,primary key(capability_code,version),foreign key(capability_code,supersedes_version) references public.lf_capability_version_registry(capability_code,version));
 CREATE TABLE public.lf_capability_current(capability_code text primary key,version text,manifest_sha256 text,foreign key(capability_code,version) references public.lf_capability_version_registry(capability_code,version));
 CREATE TABLE public.lf_capability_binding(execution_id text references public.lf_operation_execution,capability_code text,bound_version text,bound_manifest_sha256 text,binding_state text,primary key(execution_id,capability_code),foreign key(capability_code,bound_version) references public.lf_capability_version_registry(capability_code,version));
 CREATE TABLE plataforma.nucleo_nodos(codigo text primary key,padre text references plataforma.nucleo_nodos,nivel text check(nivel IN ('GLOBAL','AMBITO','MODULO','PANTALLA','COMPONENTE')),pantalla_id integer,nota text,check((nivel='GLOBAL')=(padre IS NULL)),check((nivel='PANTALLA')=(pantalla_id IS NOT NULL)));
 CREATE TABLE plataforma.nucleo_reglas(codigo text primary key,clave text,estado text);
 CREATE TABLE plataforma.nucleo_regla_versiones(regla text references plataforma.nucleo_reglas,version int,publicada_desde timestamptz,vigente_hasta timestamptz,primary key(regla,version));
 CREATE TABLE plataforma.nucleo_aplicaciones(regla text references plataforma.nucleo_reglas,nodo text references plataforma.nucleo_nodos,modo text);
 INSERT INTO private.lf_component_types_v1 VALUES('EVALUATOR',true),('FACT_PRODUCER',true),('OPERATION_STEP',true),('SKILL',true);
 INSERT INTO public.lf_capability_registry VALUES('R08_CAP','ACTIVE'),('R08_OFF','INACTIVE');
 INSERT INTO plataforma.nucleo_nodos VALUES('GLOBAL',NULL,'GLOBAL',NULL,NULL),('ETAPA.R08','GLOBAL','AMBITO',NULL,NULL);
 `);
 await db.exec(fixture.node_guard+';\n'+fixture.effective+';\nCREATE TRIGGER node_level BEFORE INSERT OR UPDATE ON plataforma.nucleo_nodos FOR EACH ROW EXECUTE FUNCTION plataforma.fn_nucleo_nodos_nivel_v1();');
 const dir=new URL('../migrations/',import.meta.url),files=(await readdir(dir)).filter(x=>/^\d{14}_lf_creator_flexible_r08_v1\.sql$/.test(x));
 assert.equal(files.length,1);
 const snapshot=()=>v("SELECT jsonb_build_object('nodes',(SELECT jsonb_agg(to_jsonb(n) ORDER BY codigo) FROM plataforma.nucleo_nodos n),'capabilities',(SELECT jsonb_agg(to_jsonb(c) ORDER BY capability_code) FROM public.lf_capability_registry c),'types',(SELECT jsonb_agg(to_jsonb(t) ORDER BY component_type) FROM private.lf_component_types_v1 t)) value");
 const before=await snapshot();
 await db.exec(await readFile(new URL(files[0],dir),'utf8'));

 await db.exec(`
 ALTER TABLE public.lf_capability_version_registry ADD COLUMN manifest jsonb DEFAULT '{"contract":{"qualified_method_portfolio":[]}}';
 CREATE TABLE public.lf_profile_selection_registry_v1(profile_code text primary key,descriptor_status text);
 CREATE TABLE public.lf_profile_selector_policy_v1(profile_code text primary key,channels text[]);
 CREATE TABLE private.lf_profile_capability_registry_v1(profile_code text,capability_code text,status text);
 CREATE TABLE public.lf_skill_selector_policy_v1(profile_code text,skill_code text,channels text[],required_operation text,allowed_effects text[],selection_mode text,enabled boolean,applicability_contract jsonb,policy_evidence_ref text,owner_decision_required boolean,primary key(profile_code,skill_code,required_operation));
 CREATE TABLE public.lf_operation_execution_steps(execution_id text,status text,evidence_payload jsonb,observed_at timestamptz);
 `);
 const profiles=[{"profile_code":"ACT-0051","channels":["PRODUCTO","PROGRAMACION"],"competencies":["FRONTEND_IMPLEMENTATION","DESIGN_TOKENS"]},{"profile_code":"PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING","channels":["PRODUCTO"],"competencies":[]},{"profile_code":"PERFIL-CX-TRUST-EXPERIENCE-ARCHITECT-LF-20260531","channels":["PRODUCTO"],"competencies":[]},{"profile_code":"PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF","channels":["OPERACIONES"],"competencies":[]},{"profile_code":"PERFIL-GAMIFICATION-SYSTEM-ARCHITECT","channels":["PRODUCTO"],"competencies":[]},{"profile_code":"PERFIL-PROCESS-ARCHITECT-LF","channels":["OPERACIONES"],"competencies":[]},{"profile_code":"PERFIL-PRODUCT-DIRECTOR-LF","channels":["PRODUCTO"],"competencies":["PRODUCT_DEFINITION","UI_BEHAVIOR","DESIGN_TOKENS"]},{"profile_code":"PERFIL-QUALITY-PACK","channels":["PRODUCTO","PROGRAMACION","OPERACIONES"],"competencies":[]},{"profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","channels":["PRODUCTO","PROGRAMACION","OPERACIONES"],"competencies":[]},{"profile_code":"PERFIL-UI-ARCHITECT","channels":["PRODUCTO","PROGRAMACION"],"competencies":["DESIGN_TOKENS","VISUAL_DEFINITION","COMPONENT_DESIGN"]},{"profile_code":"PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531","channels":["PRODUCTO"],"competencies":[]}];
 const versions=[{"capability_code":"DB_WRITE_TRANSPORT","version":"2.1.0","version_major":2,"version_minor":1,"version_patch":0,"manifest_sha256":"1412b45ed853df577aae3fd80552f6ef0fbfebc0e068f37acec19f35c52008c2"},{"capability_code":"VISUAL_EVIDENCE_GATE","version":"1.0.0","version_major":1,"version_minor":0,"version_patch":0,"manifest_sha256":"7b0ddb708c6cca3c413dd87bfcdcee85136e241e7f7a97c279c91d3f936e2307"},{"capability_code":"METHOD_PACK_REGISTRY","version":"1.0.0","version_major":1,"version_minor":0,"version_patch":0,"manifest_sha256":"76a2afad5c4add3bf7dda6c07f12fdd704cd25454b2719749645066645200a47"},{"capability_code":"EVIDENCE_LEDGER","version":"1.1.0","version_major":1,"version_minor":1,"version_patch":0,"manifest_sha256":"b9c21eaa0cb4eceec3e6a0ae78272ed2da84e408e804c127ed6e43d1360f0982"},{"capability_code":"TARGETED_EVIDENCE_ACQUISITION","version":"1.0.0","version_major":1,"version_minor":0,"version_patch":0,"manifest_sha256":"8e5167977369010e3baa2a7694c9544c2b9dddffd4ed4e88a43b677e1abb525d"},{"capability_code":"CAUSAL_EFFECT_LINEAGE","version":"1.0.1","version_major":1,"version_minor":0,"version_patch":1,"manifest_sha256":"2df615a8af7b4864b72f1c2ea6f309c9dbc58eb1501bcb0cc8d173939be1438f"}];
 for(const p of profiles){
  await q("insert into lf_profile_selection_registry_v1 values($1,'CURRENT')",[p.profile_code]);
  await q("insert into lf_profile_selector_policy_v1 values($1,$2)",[p.profile_code,p.channels]);
  for(const k of p.competencies) await q("insert into private.lf_profile_capability_registry_v1 values($1,$2,'CURRENT')",[p.profile_code,k]);
 }
 for(const c of versions){
  await q("insert into lf_capability_registry values($1,'ACTIVE')",[c.capability_code]);
  await q("insert into lf_capability_version_registry(capability_code,version,version_major,version_minor,version_patch,release_state,manifest_sha256) values($1,$2,$3,$4,$5,'RELEASED',$6)",[c.capability_code,c.version,c.version_major,c.version_minor,c.version_patch,c.manifest_sha256]);
  await q("insert into lf_capability_current values($1,$2,$3)",[c.capability_code,c.version,c.manifest_sha256]);
 }
 const sql=await readFile(new URL('20261221155530_lf_profile_distribution_v1.sql',dir),'utf8');
 const cut=sql.indexOf('-- P2/P3');
 await db.exec(sql.slice(0,cut));
 const ready=()=>v("select count(*)::int value from (select profile_code from private.lf_profile_coverage_v1() group by 1 having count(*) filter(where level_code='UNIVERSAL')=4 and bool_and(coverage='RESUELTA') filter(where level_code is not null)) x");
 assert.equal(await ready(),0);
 await db.exec(sql.slice(cut));
 assert.equal(await ready(),11);
 assert.equal(await v("select count(*)::int value from private.lf_profile_coverage_v1() where level_code='PROFESIONAL' and coverage='RESUELTA'"),2);
 assert.equal(await v("select count(method_id)::int value from private.lf_profile_coverage_v1()"),0);
 await db.exec("update lf_capability_version_registry set manifest=jsonb_build_object('contract',jsonb_build_object('qualified_method_portfolio','[{\"method_id\":\"FIXTURE\",\"family\":\"TEST\",\"compatible_capabilities\":[\"VISUAL_EVIDENCE_GATE\"]}]'::jsonb)) where capability_code='METHOD_PACK_REGISTRY'");
 assert.equal(await v("select count(*)::int value from private.lf_profile_coverage_v1() where family='TEST' and coverage='RESUELTA'"),2);
 const migration=await readFile(new URL('20261221160842_lf_transport_d_v1.sql',dir),'utf8');
 const method=JSON.parse(migration.split("method constant jsonb := '")[1].split("'::jsonb")[0]);
 assert.equal(method.qualification_state,'QUALIFIED');
 assert.equal(method.lifecycle_state,'ACTIVE');
 await db.exec('begin');
 await q("insert into lf_capability_version_registry(capability_code,version,version_major,version_minor,version_patch,release_state,supersedes_version,manifest_sha256,manifest) values('METHOD_PACK_REGISTRY','1.1.0',1,1,0,'RELEASED','1.0.0',repeat('a',64),$1)",[JSON.stringify({contract:{qualified_method_portfolio:[method]}})]);
 await db.exec("update lf_capability_current set version='1.1.0',manifest_sha256=repeat('a',64) where capability_code='METHOD_PACK_REGISTRY'");
 const consumers=async()=>q("select profile_code from private.lf_profile_coverage_v1() where method_id='EVIDENCE_TRANSPORT_D' and family='EVIDENCE_TRANSPORT' and coverage='RESUELTA' and capability_code='EVIDENCE_LEDGER'");
 const resolved=await consumers();
 assert.equal(new Set(resolved.map(x=>x.profile_code)).size,11);
 assert.ok(resolved.some(x=>x.profile_code==='PERFIL-PROCESS-ARCHITECT-LF'));
 await db.exec('rollback');
 assert.equal((await consumers()).length,0);
 console.log('TRANSPORT_D_PG17_PASS 11/11 rollback=0');
 await db.exec("delete from lf_capability_current where capability_code='VISUAL_EVIDENCE_GATE'");
 assert.equal(await ready(),9);
 console.log('DISTRIBUTION_PG17_PASS 0/11 -> 11/11 professional=2 missing=9/11');
} finally {await db.close();}
