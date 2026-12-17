-- Fresh native J18 candidates and canonical profile output reconciliation.
-- Repair only the handoff and closure interface; no J18 mutation, permission change or automatic promotion.
BEGIN;
CREATE FUNCTION public.lf_j18_native_candidate_sha256_v1(p_parent text,p_input jsonb) RETURNS text
 LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog','public','extensions'
 AS $hash$
DECLARE e public.lf_operation_execution%ROWTYPE; h jsonb; v_scope jsonb; body jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_parent
 AND operation_code='EJECUCION_PERFIL_LF' AND target_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND status='IN_PROGRESS';
 IF NOT FOUND OR p_input->>'execution_id' IS DISTINCT FROM p_parent
 OR jsonb_typeof(p_input->'diagnostic') IS DISTINCT FROM 'object'
 OR jsonb_typeof(p_input->'native_output') IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 h:=e.manifest->'router_profile_handoff';
 IF NOT public.lf_j18_scope_requested_v1(h) THEN RETURN NULL; END IF;
 IF h#>>'{scope,target_type}'='JUDGE' THEN
  v_scope:=public.lf_j18_scope_resolution_v1(p_parent);
  IF v_scope IS NULL OR p_input->'specialized_scope' IS DISTINCT FROM v_scope THEN RETURN NULL; END IF;
 ELSE v_scope:=h->'scope'; END IF;
 body:=jsonb_build_object('parent_execution_id',p_parent,'request_sha256',e.request_sha256,'scope',v_scope,
 'skill_source_blob',p_input->>'skill_source_blob','operation_revision',p_input->>'operation_revision',
 'diagnostic_without_candidate_sha256',(p_input->'diagnostic')-'candidate_sha256',
 'native_output_without_revision_sha256',(p_input->'native_output')-'revision_sha256');
 RETURN encode(extensions.digest(convert_to(body::text,'UTF8'),'sha256'),'hex');
END $hash$;

CREATE FUNCTION public.lf_j18_effect_refs_from_profile_output_v1(p_parent text,p_output jsonb) RETURNS jsonb
 LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog','public','extensions'
 AS $refs$
DECLARE row_data jsonb; n int; tid text; sid text; r text; observed jsonb;
BEGIN
 IF jsonb_typeof(p_output->'execution_effect_reconciliation') IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM jsonb_array_elements(p_output->'execution_effect_reconciliation') x WHERE x->>'effect'='J18_GOVERNED_DB_EFFECT';
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT x INTO row_data FROM jsonb_array_elements(p_output->'execution_effect_reconciliation') x WHERE x->>'effect'='J18_GOVERNED_DB_EFFECT';
 r:=row_data->>'observed_ref'; observed:=row_data->'observed_producer_refs';
 IF r IS NULL OR r !~ '^supabase://public/lf_operation_execution/EXEC-DB-TRAIN-PR[1-9][0-9]*-[0-9]{14}-R[1-9][0-9]*$'
 OR row_data->>'declared_producer' IS DISTINCT FROM 'lf-migration-merge-train'
 OR row_data->>'declared_producer_ref' IS DISTINCT FROM r
 OR row_data->>'reconciliation_status' IS DISTINCT FROM 'MATCH'
 OR row_data->'blocking' IS DISTINCT FROM 'false'::jsonb
 OR row_data->>'impact' IS DISTINCT FROM 'NONE'
 OR row_data->'containment_ref' IS DISTINCT FROM 'null'::jsonb
 OR jsonb_typeof(observed) IS DISTINCT FROM 'array' OR NOT coalesce(observed ? r,false) THEN RETURN NULL; END IF;
 tid:=split_part(r,'/',5);
 SELECT count(*),min(i.skill_run_id) INTO n,sid FROM public.lf_skill_invocation_v1 i
 WHERE i.parent_execution_id=p_parent AND i.skill_code='LF_JUDGE_UPDATER' AND i.status='COMPLETED'
 AND i.child_execution_id IS NULL AND observed ? i.evidence_ref
 AND i.evidence_ref='SKILLRUN:'||i.skill_run_id||':'||encode(extensions.digest(convert_to(i.output::text,'UTF8'),'sha256'),'hex');
 IF n<>1 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution t WHERE t.execution_id=tid AND t.operation_code='ACTUALIZACION_DB_LF' AND t.manifest->>'producer'='lf-migration-merge-train') THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('skill_run_id',sid,'train_execution_id',tid);
END $refs$;
REVOKE ALL ON FUNCTION public.lf_j18_native_candidate_sha256_v1(text,jsonb),public.lf_j18_effect_refs_from_profile_output_v1(text,jsonb) FROM PUBLIC,anon,authenticated,service_role;

DO $policy$
DECLARE n int;
BEGIN
 UPDATE public.lf_skill_selector_policy_v1 SET applicability_contract=applicability_contract||jsonb_build_object(
 'fresh_candidate_binding',$binding${"rule":"POSTGRES_JSONB_TEXT_UTF8_SHA256_V1","function":"public.lf_j18_native_candidate_sha256_v1(text,jsonb)","fields":["parent_execution_id","request_sha256","scope","skill_source_blob","operation_revision","diagnostic_without_candidate_sha256","native_output_without_revision_sha256"],"note":"For a fresh J18 request, compute SHA256 over exactly the function-defined canonical JSONB. Use that value in both diagnostic.candidate_sha256 and native_output.revision_sha256. Current operation revision, exact recorder preimage and source descriptor are independently validated. Historical creation-of-skill receipt remains frozen. No semantic certification."}$binding$::jsonb,
 'terminal_effect_output',$close${"field":"execution_effect_reconciliation","effect":"J18_GOVERNED_DB_EFFECT","declared_producer":"lf-migration-merge-train","observed_ref":"supabase://public/lf_operation_execution/<train_execution_id>","declared_producer_ref":"same as observed_ref","observed_producer_refs":["exact SKILLRUN evidence_ref","same Train execution ref"],"reconciliation_status":"MATCH","blocking":false,"impact":"NONE","containment_ref":null,"note":"Use existing profile output schema. Server resolves skill receipt and actual Train readback; no new top-level output key."}$close$::jsonb)
 WHERE profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND skill_code='LF_JUDGE_UPDATER'
 AND enabled AND allowed_effects=ARRAY['READ_ONLY']::text[] AND owner_decision_required=false
 AND applicability_contract#>>'{specialized_target_resolution,judge}'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1'
 AND NOT applicability_contract ? 'fresh_candidate_binding' AND NOT applicability_contract ? 'terminal_effect_output';
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'J18_FRESH_BINDING_POLICY_DRIFT'; END IF;
END $policy$;
DO $patch$
DECLARE def text; patched text; acl aclitem[];
BEGIN
 SELECT pg_get_functiondef(oid),proacl INTO STRICT def,acl FROM pg_proc WHERE oid='public.lf_skill_h_lf_judge_updater_v1(jsonb)'::regprocedure;
 IF md5(def) IS DISTINCT FROM 'dc4ff764d0c0a46cc162a7ce2ebb5309' THEN RAISE EXCEPTION 'J18_FRESH_LF_SKILL_H_LF_JUDGE_UPDATER_V1_PREIMAGE_DRIFT'; END IF;
 patched:=def;
 IF (length(patched)-length(replace(patched,$old0$d->>'candidate_sha256'='9737dd0483296d79bb0711f74a992781b6e24a71e0709ce7ce7b2bb6600df2a9'$old0$,'')))/length($old0$d->>'candidate_sha256'='9737dd0483296d79bb0711f74a992781b6e24a71e0709ce7ce7b2bb6600df2a9'$old0$)<>1 THEN RAISE EXCEPTION 'J18_FRESH_PATCH_ANCHOR_DRIFT'; END IF;
 patched:=replace(patched,$old0$d->>'candidate_sha256'='9737dd0483296d79bb0711f74a992781b6e24a71e0709ce7ce7b2bb6600df2a9'$old0$,$new0$d->>'candidate_sha256'=CASE WHEN h#>>'{scope,target_type}'='SKILL' THEN '9737dd0483296d79bb0711f74a992781b6e24a71e0709ce7ce7b2bb6600df2a9' ELSE public.lf_j18_native_candidate_sha256_v1(e.execution_id,p_input) END$new0$);
 IF (length(patched)-length(replace(patched,$old1$p_input->>'operation_revision'='a7d0c2060933df7e5f13467ae846923e04d87842ce2f85a2a55620a06f6e0300'$old1$,'')))/length($old1$p_input->>'operation_revision'='a7d0c2060933df7e5f13467ae846923e04d87842ce2f85a2a55620a06f6e0300'$old1$)<>1 THEN RAISE EXCEPTION 'J18_FRESH_PATCH_ANCHOR_DRIFT'; END IF;
 patched:=replace(patched,$old1$p_input->>'operation_revision'='a7d0c2060933df7e5f13467ae846923e04d87842ce2f85a2a55620a06f6e0300'$old1$,$new1$(h#>>'{scope,target_type}'<>'SKILL' OR p_input->>'operation_revision'='a7d0c2060933df7e5f13467ae846923e04d87842ce2f85a2a55620a06f6e0300')$new1$);
 IF (length(patched)-length(replace(patched,$old2$o#>>'{repair,preimage_sha256}'='abc7c19a11e51cb50afefae3f57dd18dfa33bce8a262a69884e470984b9228be'$old2$,'')))/length($old2$o#>>'{repair,preimage_sha256}'='abc7c19a11e51cb50afefae3f57dd18dfa33bce8a262a69884e470984b9228be'$old2$)<>1 THEN RAISE EXCEPTION 'J18_FRESH_PATCH_ANCHOR_DRIFT'; END IF;
 patched:=replace(patched,$old2$o#>>'{repair,preimage_sha256}'='abc7c19a11e51cb50afefae3f57dd18dfa33bce8a262a69884e470984b9228be'$old2$,$new2$(h#>>'{scope,target_type}'<>'SKILL' OR o#>>'{repair,preimage_sha256}'='abc7c19a11e51cb50afefae3f57dd18dfa33bce8a262a69884e470984b9228be')$new2$);
 EXECUTE patched;
 IF (SELECT proacl FROM pg_proc WHERE oid='public.lf_skill_h_lf_judge_updater_v1(jsonb)'::regprocedure) IS DISTINCT FROM acl THEN RAISE EXCEPTION 'J18_FRESH_ACL_DRIFT'; END IF;
 SELECT pg_get_functiondef(oid),proacl INTO STRICT def,acl FROM pg_proc WHERE oid='public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'::regprocedure;
 IF md5(def) IS DISTINCT FROM '8c12c2c3ff281f055922d173f03ba5a4' THEN RAISE EXCEPTION 'J18_FRESH_LF_PROFILE_EXECUTION_TRUST_VALIDATION_V2_PREIMAGE_DRIFT'; END IF;
 patched:=def;
 IF (length(patched)-length(replace(patched,$old0$v_j18_refs:=p_evidence_payload#>'{profile_output,j18_governed_effect}';$old0$,'')))/length($old0$v_j18_refs:=p_evidence_payload#>'{profile_output,j18_governed_effect}';$old0$)<>1 THEN RAISE EXCEPTION 'J18_FRESH_PATCH_ANCHOR_DRIFT'; END IF;
 patched:=replace(patched,$old0$v_j18_refs:=p_evidence_payload#>'{profile_output,j18_governed_effect}';$old0$,$new0$v_j18_refs:=public.lf_j18_effect_refs_from_profile_output_v1(p_execution_id,p_evidence_payload->'profile_output');$new0$);
 IF (length(patched)-length(replace(patched,$old1$SELECT s.evidence_payload#>'{profile_output,j18_governed_effect}' INTO v_j18_refs$old1$,'')))/length($old1$SELECT s.evidence_payload#>'{profile_output,j18_governed_effect}' INTO v_j18_refs$old1$)<>1 THEN RAISE EXCEPTION 'J18_FRESH_PATCH_ANCHOR_DRIFT'; END IF;
 patched:=replace(patched,$old1$SELECT s.evidence_payload#>'{profile_output,j18_governed_effect}' INTO v_j18_refs$old1$,$new1$SELECT public.lf_j18_effect_refs_from_profile_output_v1(p_execution_id,s.evidence_payload->'profile_output') INTO v_j18_refs$new1$);
 EXECUTE patched;
 IF (SELECT proacl FROM pg_proc WHERE oid='public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'::regprocedure) IS DISTINCT FROM acl THEN RAISE EXCEPTION 'J18_FRESH_ACL_DRIFT'; END IF;
END $patch$;

-- Transport regression using the old observed candidate as frozen test data (NOT new native generation).
-- New actual parent from #5322 supplies the signed request and durable scope packet. No invocation is recorded.
DO $test$
DECLARE id text:='EXEC-PROFILE-GATE2-6AE144FE87258DD89950F6C3'; h text; i jsonb; d jsonb; o jsonb; v jsonb; out jsonb; bad jsonb;
 old_inv public.lf_skill_invocation_v1%ROWTYPE; tid text:='EXEC-DB-TRAIN-PR5321-20261207131000-R47850793438'; tr text; row_data jsonb; refs jsonb;
BEGIN
 SELECT * INTO STRICT old_inv FROM public.lf_skill_invocation_v1 WHERE skill_run_id='RUN-00CE5EDF1CA19A9A77C5' AND status='COMPLETED';
 v:=public.lf_j18_scope_resolution_v1(id); IF v IS NULL THEN RAISE EXCEPTION 'J18_NEW_PARENT_SCOPE_PACKET_REQUIRED'; END IF;
 o:=old_inv.output-'binding_receipt';
 d:=jsonb_build_object('schema_version','LF_JUDGE_UPDATER_DIAGNOSTIC_V1','business','LF','target',o->'target','effect_authority',false,'native_mode','GPT_NATIVE','source_refs',o->'source_refs','candidate_sha256',repeat('0',64),'obligations',o->'obligations','cases',o->'cases','findings','[]'::jsonb);
 i:=jsonb_build_object('execution_id',id,'specialized_scope',v,'skill_source_blob','1f9a581de361afb2d4dfdfe3fd47548090e1c673','operation_revision',public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF'),'diagnostic',d,'native_output',o);
 h:=public.lf_j18_native_candidate_sha256_v1(id,i);
 IF h IS NULL OR h='9737dd0483296d79bb0711f74a992781b6e24a71e0709ce7ce7b2bb6600df2a9' THEN RAISE EXCEPTION 'J18_FRESH_HASH_NOT_DERIVED'; END IF;
 i:=jsonb_set(jsonb_set(i,'{diagnostic,candidate_sha256}',to_jsonb(h)),'{native_output,revision_sha256}',to_jsonb(h));
 out:=public.lf_skill_h_lf_judge_updater_v1(i);
 IF out->>'status' IS DISTINCT FROM 'CANDIDATE_READY_FOR_VERIFICATION' OR out->>'revision_sha256' IS DISTINCT FROM h OR out#>'{binding_receipt,specialized_scope}' IS DISTINCT FROM v OR out#>'{binding_receipt,write_performed}' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'J18_FRESH_BOUND_HANDLER_REJECTED:%',out->>'blocking_code'; END IF;
 FOR bad IN SELECT x FROM jsonb_array_elements(jsonb_build_array(
  jsonb_set(i,'{native_output,reason}','"Changed after sealing"'),
  jsonb_set(i,'{native_output,repair,diff}','"Changed after sealing"'),
  jsonb_set(i,'{diagnostic,findings}',jsonb_build_array(jsonb_build_object('critical',false,'resolved',true,'diagnosis','New after sealing','correction','new correction'))),
  jsonb_set(jsonb_set(i,'{diagnostic,candidate_sha256}','"9737dd0483296d79bb0711f74a992781b6e24a71e0709ce7ce7b2bb6600df2a9"'),'{native_output,revision_sha256}','"9737dd0483296d79bb0711f74a992781b6e24a71e0709ce7ce7b2bb6600df2a9"')
 )) x LOOP
  out:=public.lf_skill_h_lf_judge_updater_v1(bad);
  IF out->>'blocking_code' IS DISTINCT FROM 'J18_NATIVE_CANDIDATE_CONTRACT_INVALID' THEN RAISE EXCEPTION 'J18_FRESH_HASH_MUTATION_ESCAPED'; END IF;
 END LOOP;
 tr:='supabase://public/lf_operation_execution/'||tid;
 row_data:=jsonb_build_object('effect','J18_GOVERNED_DB_EFFECT','observed_ref',tr,'declared_producer','lf-migration-merge-train','declared_producer_ref',tr,'observed_producer_refs',jsonb_build_array(tr,old_inv.evidence_ref),'reconciliation_status','MATCH','blocking',false,'impact','NONE','containment_ref',null);
 refs:=public.lf_j18_effect_refs_from_profile_output_v1(old_inv.parent_execution_id,jsonb_build_object('execution_effect_reconciliation',jsonb_build_array(row_data)));
 IF refs IS DISTINCT FROM jsonb_build_object('skill_run_id',old_inv.skill_run_id,'train_execution_id',tid) THEN RAISE EXCEPTION 'J18_CANONICAL_OUTPUT_REF_EXTRACTION_FAILED'; END IF;
 IF public.lf_j18_effect_refs_from_profile_output_v1(id,jsonb_build_object('execution_effect_reconciliation',jsonb_build_array(row_data))) IS NOT NULL
 OR public.lf_j18_effect_refs_from_profile_output_v1(old_inv.parent_execution_id,jsonb_build_object('execution_effect_reconciliation',jsonb_build_array(row_data,row_data))) IS NOT NULL
 OR public.lf_j18_effect_refs_from_profile_output_v1(old_inv.parent_execution_id,jsonb_build_object('j18_governed_effect',refs)) IS NOT NULL
 OR public.lf_j18_train_effect_readback_v1(old_inv.parent_execution_id,old_inv.skill_run_id,tid)->'effect_verified'='true'::jsonb THEN RAISE EXCEPTION 'J18_CANONICAL_OUTPUT_NEGATIVE_ESCAPED'; END IF;
 RAISE NOTICE 'J18_FRESH_HASH_HANDLER_TRANSPORT_PASS; CANONICAL_OUTPUT_REF_EXTRACTION_PASS; ACTUAL_UNRELATED_TRAIN_REJECTED';
END $test$;
COMMIT;
