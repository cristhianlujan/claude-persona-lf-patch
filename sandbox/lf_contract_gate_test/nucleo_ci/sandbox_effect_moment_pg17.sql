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
END $moment$;
ROLLBACK;
