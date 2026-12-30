// Execute only in isolated PG17 containing the candidate migration + existing SALY/LF fixture.
// No operational invocation. Print SQL for PostgreSQL single-user mode, or pipe to psql -X -v ON_ERROR_STOP=1.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const pack=JSON.parse(readFileSync(new URL('../manifest.json',import.meta.url),'utf8'));
const expected=JSON.parse(readFileSync(new URL('../evals/eval_matrix.json',import.meta.url),'utf8'));
assert.equal(pack.registration.selector_enabled,false);
assert.deepEqual(pack.source_contracts,pack.capability_manifest.source_contracts);
assert.deepEqual(pack.source_contracts.LF.source_policy,pack.source_contracts.SALY.source_policy);
assert.equal(expected.cases.length,7);
const literal=x=>"'"+JSON.stringify(x).replaceAll("'","''")+"'::jsonb";
const source=pack.source_contracts;
export const testSql=`BEGIN;
DO $cases$
DECLARE
 pin text; result jsonb; req jsonb; sid text; contract jsonb; ids jsonb; bad jsonb; b text; proj text; ch text; aud text; med text; op text; tar text; item bigint; lane text; wanted bigint[]:=ARRAY[7,8,67,68,71,74,75,76,77,78,86]; actual bigint[];
BEGIN
 SELECT c.manifest_sha256 INTO STRICT pin FROM public.lf_capability_current c JOIN public.lf_capability_version_registry r USING(capability_code,version,manifest_sha256) WHERE c.capability_code='SOURCE_RESOLUTION_REF' AND r.manifest=${literal(pack.capability_manifest)} AND c.manifest_sha256=encode(sha256(convert_to(r.manifest::text,'UTF8')),'hex');
 IF NOT EXISTS(SELECT 1 FROM public.lf_skill_selection_registry_v1 d JOIN public.lf_skill_catalog_v1 c USING(skill_code) WHERE d.skill_code='SOURCE_RESOLUTION_REF' AND c.handler_fn='lf_skill_h_source_resolution_ref_v1' AND c.effect='READ_ONLY' AND c.status='READY' AND d.source_revision='sha256:'||pin AND d.descriptor->>'capability_manifest_sha256'=pin AND d.descriptor_status='CURRENT') OR NOT EXISTS(SELECT 1 FROM public.lf_activos WHERE codigo_activo='SOURCE_RESOLUTION_REF' AND metadata->>'manifest_sha256'=pin AND metadata->>'production_authorized'='false') OR (SELECT count(*) FROM public.lf_skill_selector_policy_v1 WHERE skill_code='SOURCE_RESOLUTION_REF')<>1 OR NOT EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 WHERE skill_code='SOURCE_RESOLUTION_REF' AND profile_code='PERFIL-UI-ARCHITECT' AND enabled=false AND owner_decision_required) OR EXISTS(SELECT 1 FROM unnest(ARRAY['anon','authenticated','service_role']) r WHERE has_function_privilege(r,'public.lf_skill_h_source_resolution_ref_v1(jsonb)','EXECUTE')) THEN RAISE EXCEPTION 'REGISTRATION_DISABLED_FAIL'; END IF;
 RAISE NOTICE 'REGISTRATION_DISABLED PASS';
 FOR lane,b,proj,ch,aud,med,op,tar,item IN VALUES ('P5','SALY','SALY-001','SOCIAL','B2C','REDES_SOCIALES','EJECUCION_P5_SALY','SALY_P5',51),('HOME','SALY','SALY-001','WEB','B2B','WEB','EJECUCION_PERFIL_LF','PERFIL-UI-ARCHITECT',52),('LF','LF','LF','GLOBAL','ALL','WEB','EJECUCION_PERFIL_LF','PERFIL-UI-ARCHITECT',54) LOOP
 sid:='SRR-REGISTRATION-FIXTURE-'||lane; contract:=${literal(source)}->b;
 req:=jsonb_build_object('business',b,'project',proj,'channel',ch,'audience',aud,'as_of','2026-12-27T12:00:00Z','medium',med,'purpose','IDENTITY_READ_ONLY','target',tar,'operation_code',op,'source_ref','supabase://saly.resolve_identity');
 SELECT jsonb_agg(r.version_id ORDER BY r.element_code) INTO ids FROM saly.resolve_identity(proj,ch,aud,'2026-12-27T12:00:00Z') r;
 IF b='SALY' THEN
 INSERT INTO saly.creative_orders(id,scope_json,context_set_id) VALUES(item,jsonb_build_object('output_medium',med),item);
 INSERT INTO saly.creative_order_items(id,order_id,context_json) VALUES(item,item,jsonb_build_object('output_medium',med));
 INSERT INTO saly.creative_context_tokens(context_set_id,identity_version_id,role) SELECT item,r.version_id,coalesce(v.metadata->>'token_role',r.family) FROM saly.resolve_identity(proj,ch,aud,'2026-12-27T12:00:00Z') r JOIN saly.identity_versions v ON v.id=r.version_id;
 END IF;
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,manifest) VALUES(sid,op,'IN_PROGRESS',tar,CASE WHEN lane='P5' THEN 'CREATIVE_PIECE' ELSE 'PERFIL' END,jsonb_build_object('business',b,'router_profile_handoff',jsonb_build_object('business',b),'source_resolution_context',jsonb_build_object('request',req,'source_contract',contract,'version_ids',ids,'item_id',item)));
 result:=public.lf_skill_h_source_resolution_ref_v1(jsonb_build_object('execution_id',sid,'request',req));
 IF result->>'status' IS DISTINCT FROM 'COMPLETED' OR result->'source_contract' IS DISTINCT FROM contract OR result->>'manifest_sha256' IS DISTINCT FROM pin OR result->'effect_authority' IS DISTINCT FROM 'false'::jsonb OR result->'generation_authorized' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'READ_CONTRACT_FAIL % %',lane,result; END IF;
 IF lane='P5' THEN
 SELECT array_agg((j->>'version_id')::bigint ORDER BY (j->>'version_id')::bigint) INTO actual FROM jsonb_array_elements(result#>'{medium_selection,selected}') j;
 IF actual IS DISTINCT FROM wanted OR result#>>'{medium_selection,selected_count}' IS DISTINCT FROM '11' OR result#>>'{medium_selection,omitted_count}' IS DISTINCT FROM '46' OR jsonb_array_length(result->'resolved')<>57 THEN RAISE EXCEPTION 'P5_SOCIAL_11_FAIL'; END IF;
 RAISE NOTICE 'P5_SOCIAL_11 PASS';
 ELSIF lane='HOME' THEN IF result->>'medium_error' IS DISTINCT FROM 'SALY_MEDIUM_UNKNOWN' OR result->'medium_selection' IS DISTINCT FROM 'null'::jsonb THEN RAISE EXCEPTION 'HOME_WEB_UNKNOWN_FAIL'; END IF; RAISE NOTICE 'HOME_WEB_UNKNOWN PASS';
 ELSE IF jsonb_array_length(result->'resolved')<>109 OR result#>>'{medium_selection,selected_count}' IS DISTINCT FROM '0' OR result#>>'{medium_selection,omitted_count}' IS DISTINCT FROM '109' OR EXISTS(SELECT 1 FROM jsonb_array_elements(result#>'{medium_selection,omitted}') j WHERE j->>'reason' IS DISTINCT FROM 'SIN_CLASIFICAR') THEN RAISE EXCEPTION 'LF_UNCLASSIFIED_109_FAIL'; END IF; RAISE NOTICE 'LF_UNCLASSIFIED_109 PASS'; END IF;
 FOR bad IN SELECT req||jsonb_build_object('business',CASE WHEN b='LF' THEN 'SALY' ELSE 'LF' END) UNION ALL SELECT req||jsonb_build_object('project',CASE WHEN b='LF' THEN 'SALY-001' ELSE 'LF' END) UNION ALL SELECT req||jsonb_build_object('source_ref','fixture://foreign') UNION ALL SELECT req||jsonb_build_object('purpose','OTHER') LOOP
 IF public.lf_skill_h_source_resolution_ref_v1(jsonb_build_object('execution_id',sid,'request',bad))->>'blocking_code' IS DISTINCT FROM 'IDENTITY_CONTEXT_OR_PIN_MISMATCH' THEN RAISE EXCEPTION 'FOREIGN_CONTEXT_FAIL %',lane; END IF;
 END LOOP;
 UPDATE public.lf_operation_execution SET manifest=jsonb_set(manifest,'{source_resolution_context,source_contract}',${literal(source)}->CASE WHEN b='LF' THEN 'SALY' ELSE 'LF' END) WHERE execution_id=sid;
 IF public.lf_skill_h_source_resolution_ref_v1(jsonb_build_object('execution_id',sid,'request',req))->>'blocking_code' IS DISTINCT FROM 'IDENTITY_CONTEXT_OR_PIN_MISMATCH' THEN RAISE EXCEPTION 'FOREIGN_CONTRACT_FAIL %',lane; END IF;
 UPDATE public.lf_operation_execution SET manifest=jsonb_set(jsonb_set(manifest,'{source_resolution_context,source_contract}',contract),'{source_resolution_context,version_ids}','[]'::jsonb) WHERE execution_id=sid;
 IF public.lf_skill_h_source_resolution_ref_v1(jsonb_build_object('execution_id',sid,'request',req))->>'blocking_code' IS DISTINCT FROM 'IDENTITY_VERSION_SET_DRIFT' THEN RAISE EXCEPTION 'DRIFT_FAIL %',lane; END IF;
 UPDATE public.lf_operation_execution SET manifest=jsonb_set(manifest,'{source_resolution_context,version_ids}',ids) WHERE execution_id=sid;
 UPDATE public.lf_operation_execution SET manifest=manifest-'source_resolution_context' WHERE execution_id=sid;
 IF public.lf_skill_h_source_resolution_ref_v1(jsonb_build_object('execution_id',sid,'request',req))->>'blocking_code' IS DISTINCT FROM 'IDENTITY_CONTEXT_OR_PIN_MISMATCH' THEN RAISE EXCEPTION 'MISSING_BINDING_FAIL %',lane; END IF;
 UPDATE public.lf_operation_execution SET manifest=jsonb_set(manifest,'{source_resolution_context}',jsonb_build_object('request',req,'source_contract',contract,'version_ids',ids,'item_id',item)) WHERE execution_id=sid;
 UPDATE public.lf_capability_current SET manifest_sha256=repeat('0',64) WHERE capability_code='SOURCE_RESOLUTION_POLICY';
 IF public.lf_skill_h_source_resolution_ref_v1(jsonb_build_object('execution_id',sid,'request',req))->>'blocking_code' IS DISTINCT FROM 'IDENTITY_CONTEXT_OR_PIN_MISMATCH' THEN RAISE EXCEPTION 'POLICY_DRIFT_FAIL %',lane; END IF;
 UPDATE public.lf_capability_current SET manifest_sha256=contract#>>'{source_policy,manifest_sha256}' WHERE capability_code='SOURCE_RESOLUTION_POLICY';
 END LOOP;
 RAISE NOTICE 'FOREIGN_BINDING_18 PASS'; RAISE NOTICE 'VERSION_DRIFT_3 PASS'; RAISE NOTICE 'POLICY_DRIFT_3 PASS';
END $cases$;
ROLLBACK;
`;
if(process.argv[2]==='--emit-sql') process.stdout.write(testSql);
else if(process.argv[2]) throw Error('Use --emit-sql only on isolated fixture PG17');
else console.log('Manifest and matrix static assertions PASS. Use --emit-sql for PG17 fixture tests.');
