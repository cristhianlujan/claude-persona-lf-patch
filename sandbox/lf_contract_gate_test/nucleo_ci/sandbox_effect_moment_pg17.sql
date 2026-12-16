-- Real selector under disposable PG17. No active rule, policy, receipt or
-- runtime authorization is manufactured. This tests the new declaration shape.
BEGIN;
-- Deterministic disposable PG17 trial, using the exact candidate functions.
-- No fixture scope, evidence, ledger or authority survives this savepoint.
SAVEPOINT generic_context_trial;
DO $test$
DECLARE op_a text:='CTX_TRIAL_A_'||gen_random_uuid()::text;
 op_b text:='CTX_TRIAL_B_'||gen_random_uuid()::text;
 op_c text:='CTX_TRIAL_C_'||gen_random_uuid()::text;
 exec_a text:=gen_random_uuid()::text;exec_b text:=gen_random_uuid()::text;
 exec_c text:=gen_random_uuid()::text;op0 text;exec0 text;step0 text;ord0 integer;
 answer0 jsonb;before0 bigint;after0 bigint;denied0 boolean;
BEGIN
 SELECT count(*) INTO before0 FROM private.lf_harness_context_reads_v1;
 INSERT INTO private.lf_harness_normalization_keys_v1(normalization_version,key_name,reason)
 VALUES(1,'judge_envelope','JUDGE_ENVELOPE') ON CONFLICT DO NOTHING;
 INSERT INTO private.lf_harness_shadow_scope_v1(operation_code,enabled,classification_version,dependency_version,normalization_version)
 VALUES(op_a,true,1,1,1),(op_b,true,1,2,1);
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status)
 VALUES(exec_a,op_a,'SANDBOX','context_trial','IN_PROGRESS'),
       (exec_b,op_b,'SANDBOX','context_trial','IN_PROGRESS'),
       (exec_c,op_c,'SANDBOX','context_trial','IN_PROGRESS');
 FOREACH op0 IN ARRAY ARRAY[op_a,op_b,op_c] LOOP
  exec0:=CASE op0 WHEN op_a THEN exec_a WHEN op_b THEN exec_b ELSE exec_c END;
  FOREACH step0 IN ARRAY ARRAY['produce','consume',CASE WHEN op0=op_b THEN 'foreign_only' ELSE 'local_only' END] LOOP
   ord0:=CASE step0 WHEN 'produce' THEN 1 WHEN 'consume' THEN 3 ELSE 2 END;
   INSERT INTO public.lf_operation_steps(operation_code,step_id,step_order,execution_order,evidence_required,source_path,active)
   VALUES(op0,step0,ord0,ord0,'context trial','fixture-only',true);
   INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,contract_code,purpose,blocking_code,mini_judge_code,status,created_by_execution_id)
   VALUES(op0,step0,ord0,ord0,'CTX_TRIAL_'||step0,'context trial','CTX_TRIAL_BLOCK','CTX_TRIAL_JUDGE','ACTIVE',exec0);
   INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,judge_code,clean_result_value,blocked_result_value,return_result_value,status)
   VALUES(op0,ord0,step0,'CTX_TRIAL_JUDGE','STEP_CLEAN_PASS','BLOCKED','RETURN','ACTIVE_ENFORCEMENT');
   IF step0<>'consume' THEN
    INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload)
    VALUES(exec0,ord0,step0,'STEP_CLEAN_PASS',jsonb_build_object('owner',op0,'judge_envelope','omit'));
   END IF;
  END LOOP;
 END LOOP;
 INSERT INTO private.lf_harness_step_edges_v1(operation_code,dependency_version,step_id,input_kind,depends_on_step_id,derivation)
 VALUES(op_a,1,'consume','STEP','produce','OBSERVED_CONSUMPTION'),
       (op_b,2,'consume','STEP','foreign_only','OBSERVED_CONSUMPTION'),
       (op_b,2,'consume','ALL_PRIOR',NULL,'OBSERVED_CONSUMPTION');
 answer0:=public.lf_harness_context_index_v1(exec_a,'consume');
 IF answer0->>'status' IS DISTINCT FROM 'OK' OR answer0->'suggested_reads' IS DISTINCT FROM '["produce"]'::jsonb
  OR answer0->'all_prior_declared' IS DISTINCT FROM 'false'::jsonb
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(answer0->'entries') x WHERE x->>'step_id'='foreign_only')
 THEN RAISE EXCEPTION 'GENERIC_CONTEXT_A_INDEX'; END IF;
 answer0:=public.lf_harness_context_index_v1(exec_b,'consume');
 IF answer0->>'status' IS DISTINCT FROM 'OK' OR answer0->'suggested_reads' IS DISTINCT FROM '["foreign_only"]'::jsonb
  OR answer0->'all_prior_declared' IS DISTINCT FROM 'true'::jsonb
 THEN RAISE EXCEPTION 'GENERIC_CONTEXT_B_INDEX';END IF;
 FOREACH exec0 IN ARRAY ARRAY[exec_a,exec_b] LOOP
  op0:=CASE exec0 WHEN exec_a THEN op_a ELSE op_b END;
  answer0:=public.lf_harness_context_read_v1(exec0,'consume',ARRAY['produce'],ARRAY['owner','judge_envelope']);
  IF answer0->>'status' IS DISTINCT FROM 'OK' OR answer0#>>'{reads,0,content,owner}' IS DISTINCT FROM op0
   OR answer0#>'{reads,0,content}' ? 'judge_envelope'
   OR coalesce(answer0#>>'{reads,0,artifact_sha256}','') !~ '^[0-9a-f]{64}$'
  THEN RAISE EXCEPTION 'GENERIC_CONTEXT_READ_ISOLATION'; END IF;
 END LOOP;
 IF public.lf_harness_context_read_v1(exec_a,'consume',ARRAY['foreign_only'])->>'code' IS DISTINCT FROM 'SOURCE_NOT_READABLE'
 OR public.lf_harness_context_index_v1(exec_c,'consume')->>'code' IS DISTINCT FROM 'HARNESS_SCOPE_MISSING'
 OR public.lf_harness_context_read_v1(exec_a,'consume',ARRAY[NULL::text])->>'code' IS DISTINCT FROM 'SOURCE_STEPS_REQUIRED'
 OR public.lf_harness_context_read_v1(exec_a,'consume',ARRAY['consume'])->>'code' IS DISTINCT FROM 'SOURCE_NOT_READABLE'
 THEN RAISE EXCEPTION 'GENERIC_CONTEXT_NEGATIVE';END IF;
 UPDATE private.lf_harness_shadow_scope_v1 SET enabled=false WHERE operation_code=op_b;
 IF public.lf_harness_context_read_v1(exec_b,'consume',ARRAY['produce'])->>'code' IS DISTINCT FROM 'HARNESS_SCOPE_DISABLED'
 THEN RAISE EXCEPTION 'GENERIC_CONTEXT_DISABLED';END IF;
 UPDATE public.lf_operation_step_contracts SET status='SUPERSEDED' WHERE operation_code=op_a AND step_id='produce';
 IF public.lf_harness_context_read_v1(exec_a,'consume',ARRAY['produce'])->>'code' IS DISTINCT FROM 'SOURCE_NOT_READABLE'
 THEN RAISE EXCEPTION 'GENERIC_CONTEXT_SOURCE_CONTRACT';END IF;
 UPDATE public.lf_operation_step_contracts SET status='SUPERSEDED' WHERE operation_code=op_a AND step_id='consume';
 IF public.lf_harness_context_index_v1(exec_a,'consume')->>'code' IS DISTINCT FROM 'STEP_NOT_ACTIVE'
 THEN RAISE EXCEPTION 'GENERIC_CONTEXT_TARGET_CONTRACT';END IF;
 SELECT count(*) INTO after0 FROM private.lf_harness_context_reads_v1;
 IF after0-before0<>2 THEN RAISE EXCEPTION 'GENERIC_CONTEXT_READ_LOG_COUNT';END IF;
 denied0:=false;
 BEGIN UPDATE private.lf_harness_context_reads_v1 SET bytes=0 WHERE execution_id=exec_a;
 EXCEPTION WHEN OTHERS THEN denied0:=SQLERRM LIKE 'LF_HARNESS_CONTEXT_READS_APPEND_ONLY%';END;
 IF NOT denied0 THEN RAISE EXCEPTION 'GENERIC_CONTEXT_APPEND_ONLY';END IF;
 RAISE NOTICE 'HARNESS_GENERIC_CONTEXT_PASS consumers=2 negative_cases=7 append_only=true fixture_only=true effect_authority=false';
END $test$;
ROLLBACK TO SAVEPOINT generic_context_trial;
RELEASE SAVEPOINT generic_context_trial;

DO $moment$
DECLARE
 ast jsonb:=jsonb_build_object('op','!=','izq',jsonb_build_object('hecho','operation_effect_mode_contract_valid'),'der',jsonb_build_object('lit',true));
 event0 jsonb; no0 jsonb; eff0 jsonb; grp jsonb; meta jsonb; legacy0 jsonb; result0 jsonb; bad0 jsonb;
 fact0 text:='operation_effect_mode_contract_valid'; old_ref text;
 new_ref text; digest0 text; old_map jsonb; new_map jsonb;
BEGIN
 digest0:=encode(sha256(convert_to(gen_random_uuid()::text,'UTF8')),'hex');
 old_ref:='supabase://private/lf_harness_no_effect_mode_contract_v1#resolved/'||fact0;
 new_ref:='supabase://private/lf_harness_sandbox_contract_binding_v1#resolved/'||fact0;
 old_map:=jsonb_build_object(fact0,old_ref);new_map:=jsonb_build_object(fact0,new_ref);
 event0:=jsonb_build_object('selector_kind','SHARED_EVENT_ACTION_CONTRACT','domain','plataforma',
 'harness_action','ENTER','lifecycle_stage','E9','occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
 'event_contract_ref','supabase://private/lf_event_type_contracts_v2/STEP_EVIDENCE','event_contract_sha256',digest0);
 no0:=event0||jsonb_build_object('effect_scope','NO_EFFECT','lifecycle_stage','E4');
 eff0:=event0||jsonb_build_object('effect_scope','EFFECT');
 grp:=jsonb_build_object('condition_path','[]'::jsonb,'required_facts',jsonb_build_array(fact0),'fact_resolver_refs',old_map,
 'moments',jsonb_build_array(jsonb_build_object('context',no0,'disposition','APPLICABLE_DUE')));
 meta:=jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','binding_state','BOUND','groups',jsonb_build_array(grp));
 no0:=(no0-'selector_kind')||jsonb_build_object('operation_code','ISOLATED_MOMENT_TEST','operation_revision_sha256',digest0);
 eff0:=(eff0-'selector_kind')||jsonb_build_object('operation_code','ISOLATED_MOMENT_TEST','operation_revision_sha256',digest0);
 legacy0:=plataforma.nucleo_aplicabilidad_grupos_v1(ast,meta,no0);
 IF legacy0->>'status' IS DISTINCT FROM 'SELECTED' OR legacy0#>'{groups,0,fact_resolver_refs}' IS DISTINCT FROM old_map
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE: legacy mapping %',legacy0;END IF;
 grp:=jsonb_set(grp,'{moments}',(grp->'moments')||jsonb_build_array(
   jsonb_build_object('context',event0||jsonb_build_object('effect_scope','EFFECT'),'disposition','APPLICABLE_DUE','fact_resolver_refs',new_map)));
 meta:=jsonb_set(meta,'{groups,0}',grp);
 result0:=plataforma.nucleo_aplicabilidad_grupos_v1(ast,meta,eff0);
 IF result0->>'status' IS DISTINCT FROM 'SELECTED'
 OR result0#>'{groups,0,fact_resolver_refs}' IS DISTINCT FROM new_map OR result0->'effect_authority' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE: effect mapping %',result0;END IF;
 IF plataforma.nucleo_aplicabilidad_grupos_v1(ast,meta,no0) IS DISTINCT FROM legacy0
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE: historical mapping drift';END IF;
 bad0:=jsonb_set(meta,'{groups,0,moments,1,fact_resolver_refs}','{}'::jsonb);
 IF plataforma.nucleo_aplicabilidad_grupos_v1(ast,bad0,eff0)->>'reason' IS DISTINCT FROM 'FACT_RESOLVER_BINDING_INVALID'
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE: empty override accepted';END IF;
 bad0:=jsonb_set(meta,'{groups,0,moments,1,disposition}','"NOT_DUE"'::jsonb);
 IF plataforma.nucleo_aplicabilidad_grupos_v1(ast,bad0,eff0)->>'reason' IS DISTINCT FROM 'FACT_RESOLVER_BINDING_INVALID'
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE: NOT_DUE override accepted';END IF;
 bad0:=jsonb_set(meta,'{groups,0,moments}',(grp->'moments')||jsonb_build_array(grp#>'{moments,1}'));
 IF plataforma.nucleo_aplicabilidad_grupos_v1(ast,bad0,eff0)->>'status' IS DISTINCT FROM 'UNDETERMINED'
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE: duplicate selector accepted';END IF;
 RAISE NOTICE 'D04_MOMENT_RESOLVER_PARITY cases=6 fixture_only=true effect_authority=false';
 -- Bind the new EFFECT mapping to the actual operation discriminator.
 -- Historical shared selectors remain byte-for-byte equivalent in behavior.
 meta:=jsonb_set(meta,'{groups,0,moments,1,context,operation_code}',to_jsonb(eff0->>'operation_code'),true);
 IF plataforma.nucleo_aplicabilidad_grupos_v1(ast,meta,eff0) IS DISTINCT FROM result0
 OR plataforma.nucleo_aplicabilidad_grupos_v1(ast,meta,no0) IS DISTINCT FROM legacy0
 OR plataforma.nucleo_aplicabilidad_metadata_problema_v1(ast,meta) IS NOT NULL
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE: scoped selector parity';END IF;
 bad0:=eff0||jsonb_build_object('operation_code','FOREIGN_ISOLATED_MOMENT_TEST');
 result0:=plataforma.nucleo_aplicabilidad_grupos_v1(ast,meta,bad0);
 IF result0->>'status' IS DISTINCT FROM 'UNDETERMINED'
 OR result0#>>'{groups,0,disposition}' IS DISTINCT FROM 'UNDETERMINED'
 OR result0->'effect_authority' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE: foreign operation selected or silently excluded';END IF;
 -- Explicit exclusions are still possible for a positively declared event;
 -- the excluded moment has no resolver override and no effect authority.
 grp:=meta#>'{groups,0}';
 grp:=jsonb_set(grp,'{moments}',(grp->'moments')||jsonb_build_array(jsonb_build_object(
   'context',(grp#>'{moments,1,context}')||jsonb_build_object('harness_action','COMPLETE'),
   'disposition','NOT_DUE')));
 meta:=jsonb_set(meta,'{groups,0}',grp);
 result0:=plataforma.nucleo_aplicabilidad_grupos_v1(ast,meta,eff0||jsonb_build_object('harness_action','COMPLETE'));
 IF result0->>'status' IS DISTINCT FROM 'SELECTED'
 OR result0#>>'{groups,0,disposition}' IS DISTINCT FROM 'NOT_DUE'
 OR result0#>'{groups,0,required_facts}' IS DISTINCT FROM '[]'::jsonb
 OR result0->'effect_authority' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE: explicit scoped exclusion invalid';END IF;
 RAISE NOTICE 'D04_OPERATION_SCOPED_MOMENT_PARITY effect_scope=EXACT_OPERATION foreign=UNDETERMINED explicit_exclusion=NOT_DUE historical=PRESERVED effect_authority=false';
 -- The nonexistent source is deliberately a shape-only fixture. It must
 -- never satisfy the publication validator or grant effect authority.
 grp:=jsonb_build_object('condition_path','[]'::jsonb,'required_facts',jsonb_build_array(fact0),
  'fact_resolver_refs','{}'::jsonb,'moments',jsonb_build_array(
   jsonb_build_object('context',event0||jsonb_build_object('effect_scope','EFFECT','operation_code','HARNESS_SANDBOX_AUDIT_LF'),
    'disposition','NOT_DUE','exclusion_source',jsonb_build_object('contract_code','ISOLATED_NONEXISTENT_CONTRACT','contract_sha256',digest0)),
   jsonb_build_object('context',event0||jsonb_build_object('effect_scope','EFFECT','operation_code','HARNESS_SANDBOX_AUDIT_LF','harness_action','COMPLETE'),
    'disposition','NOT_DUE','exclusion_source',jsonb_build_object('contract_code','ISOLATED_NONEXISTENT_CONTRACT','contract_sha256',digest0))));
 meta:=jsonb_set(meta,'{groups,0}',grp);
 eff0:=eff0||jsonb_build_object('operation_code','HARNESS_SANDBOX_AUDIT_LF');
 result0:=plataforma.nucleo_aplicabilidad_grupos_v1(ast,meta,eff0);
 IF result0->>'status' IS DISTINCT FROM 'SELECTED' OR result0#>>'{groups,0,disposition}' IS DISTINCT FROM 'NOT_DUE'
 OR result0#>'{groups,0,fact_resolver_refs}' IS DISTINCT FROM '{}'::jsonb
 OR result0->'effect_authority' IS DISTINCT FROM 'false'::jsonb
 OR plataforma.nucleo_aplicabilidad_grupos_v1(ast,meta,eff0||jsonb_build_object('harness_action','COMPLETE')) IS DISTINCT FROM result0
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE: exclusion-only selector shape';END IF;
 IF plataforma.nucleo_aplicabilidad_metadata_problema_v1(ast,meta) IS DISTINCT FROM 'FACT_RESOLVER_EXCLUSION_SOURCE_UNVERIFIED'
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE: unverified exclusion accepted for publication';END IF;
 IF plataforma.nucleo_aplicabilidad_grupos_v1(ast,meta,eff0||jsonb_build_object('operation_code','FOREIGN_ISOLATED_MOMENT_TEST'))->>'status'
   IS DISTINCT FROM 'UNDETERMINED'
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE: exclusion leaked to foreign operation';END IF;
 bad0:=jsonb_set(meta,'{groups,0,moments,1,disposition}','"APPLICABLE_DUE"'::jsonb);
 IF plataforma.nucleo_aplicabilidad_grupos_v1(ast,bad0,eff0)->>'reason' IS DISTINCT FROM 'FACT_RESOLVER_BINDING_INVALID'
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE: due moment missing resolver';END IF;
 bad0:=meta#-'{groups,0,moments,1,exclusion_source}';
 IF plataforma.nucleo_aplicabilidad_grupos_v1(ast,bad0,eff0)->>'reason' IS DISTINCT FROM 'FACT_RESOLVER_BINDING_INVALID'
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE: missing exclusion source accepted';END IF;
 RAISE NOTICE 'D04_ALL_EXCLUDED_SELECTOR_PARITY empty_resolver=NOT_DUE source_unverified=REJECTED foreign=UNDETERMINED due_missing=REJECTED effect_authority=false';
END $moment$;
-- No runtime claims or fake effect receipts are inserted. The real producer
-- must refuse malformed or missing prepared material and retain its ACL.
DO $effect_producer$
DECLARE r jsonb; fn regprocedure; definition0 text; nonce text;
BEGIN
 fn:=to_regprocedure('private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)');
 IF fn IS NULL THEN RAISE EXCEPTION 'D04_EFFECT_PRODUCER_NOT_INSTALLED';END IF;
 definition0:=pg_get_functiondef(fn);
 IF position('FACT_MATERIAL_EFFECT_IDENTITY_UNVERIFIED' in definition0)=0
  OR position('lf_harness_sandbox_contract_binding_v1' in definition0)=0
  OR position('lf_harness_no_effect_mode_contract_v1' in definition0)=0
  OR has_function_privilege('service_role',fn,'EXECUTE')
 THEN RAISE EXCEPTION 'D04_EFFECT_PRODUCER_BOUNDARY_INVALID';END IF;
 r:=private.lf_harness_prepare_fact_material_candidate_v1(NULL,'missing','ENTER','invalid','EFFECT_MODE');
 IF r->>'state' IS DISTINCT FROM 'UNDETERMINED' OR r->>'reason' IS DISTINCT FROM 'FACT_MATERIAL_INPUT_SHAPE_INVALID'
  OR r->'effect_authority' IS DISTINCT FROM 'false'::jsonb OR r->'material' IS DISTINCT FROM 'null'::jsonb
 THEN RAISE EXCEPTION 'D04_EFFECT_PRODUCER_UNPREPARED_ACCEPTED';END IF;
 -- COMPLETE may not obtain a fact from malformed or absent prepared input.
 -- This is a negative against the actual producer, not a seeded effect receipt.
 r:=private.lf_harness_prepare_fact_material_candidate_v1(NULL,'missing','COMPLETE','invalid','EFFECT_MODE');
 IF r->>'state' IS DISTINCT FROM 'UNDETERMINED' OR r->>'reason' IS DISTINCT FROM 'FACT_MATERIAL_INPUT_SHAPE_INVALID'
  OR r->'effect_authority' IS DISTINCT FROM 'false'::jsonb OR r->'material' IS DISTINCT FROM 'null'::jsonb
 THEN RAISE EXCEPTION 'D04_EFFECT_PRODUCER_UNPREPARED_ACCEPTED';END IF;
 r:=public.lf_execution_transition_decide_v1('missing-d04-sandbox-execution','missing','COMPLETE');
 IF r->>'decision' IS DISTINCT FROM 'BLOCK'
  OR r->'effect_authority' IS DISTINCT FROM 'false'::jsonb
  OR r->'sandbox_completion_readback_verified' IS NOT DISTINCT FROM 'true'::jsonb
 THEN RAISE EXCEPTION 'D04_COMPLETE_UNAUTHORIZED_ACCEPTED';END IF;
 -- An absent occurrence is not proof of a declared native provider.
 -- Source-only inspection must retain separate native authenticity obligations.
 IF position('FACT_MATERIAL_NATIVE_DECLARATION_UNRESOLVED' in definition0)=0
  OR position('FACT_MATERIAL_NATIVE_DECLARATION_RESOLVER_UNVERIFIED' in definition0)=0
  OR position('native_decl_pin0.pin_sha256 IS DISTINCT FROM o->>''operation_revision_sha256''' in definition0)=0
  OR position('native_runtime_attested'',false' in definition0)=0
 THEN RAISE EXCEPTION 'D04_NATIVE_DECLARED_PROVIDER_SOURCE_DRIFT';END IF;
 -- Negative source contract: native provenance must not be inferred from
 -- OIDC, technical continuity, source digest or an unsigned declaration.
 IF position('FACT_MATERIAL_NATIVE_COMPETENT_ISSUER_UNRESOLVED' in definition0)=0
 OR position('FACT_MATERIAL_NATIVE_ISSUER_RECEIPT_UNRESOLVED' in definition0)=0
 OR position('FACT_MATERIAL_NATIVE_ISSUER_EVIDENCE_UNVERIFIED' in definition0)=0
 OR position('GOVERNED_EXTERNAL' in definition0)=0
 OR position('vendor_model_provenance_verified' in definition0)=0
 OR position('writer_identity_verified' in definition0)=0
 OR position('signature_only_sufficient' in definition0)=0
 THEN RAISE EXCEPTION 'D04_NATIVE_COMPETENT_ISSUER_SOURCE_DRIFT';END IF;
 RAISE NOTICE 'D04_NATIVE_COMPETENT_ISSUER_SOURCE_BOUND fixture_only=true issuer_receipt_seeded=false effect_authority=false';
 RAISE NOTICE 'D04_NATIVE_DECLARED_PROVIDER_SOURCE_BOUND fixture_only=true native_runtime_attested=false effect_authority=false';
 RAISE NOTICE 'D04_EFFECT_PRODUCER_NEGATIVE_PASS no_effect_preserved=true effect_authority=false actions=ENTER,COMPLETE';
END $effect_producer$;
ROLLBACK;
