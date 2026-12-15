-- Real selector under disposable PG17. No active rule, policy, receipt or
-- runtime authorization is manufactured. This tests the new declaration shape.
BEGIN;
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
 RAISE NOTICE 'D04_NATIVE_DECLARED_PROVIDER_SOURCE_BOUND fixture_only=true native_runtime_attested=false effect_authority=false';
 RAISE NOTICE 'D04_EFFECT_PRODUCER_NEGATIVE_PASS no_effect_preserved=true effect_authority=false actions=ENTER,COMPLETE';
END $effect_producer$;
ROLLBACK;
