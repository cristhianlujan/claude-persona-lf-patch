-- Sandbox candidate based on the exact existing admission body; no new pin table, no activation.
-- D03 isolated candidate: preserve references in the existing admission pin.
-- Empty context captures references only, not applicability or a verdict.
CREATE FUNCTION private.lf_harness_normative_reference_snapshot_v1(p_operation_code text,p_revision text,p_pkg jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $snapshot$
DECLARE st record; scopes jsonb:='{}'; p jsonb; m jsonb; r jsonb; rr jsonb;
BEGIN
 IF jsonb_typeof(p_pkg->'rules') IS DISTINCT FROM 'object'
 OR p_pkg->>'hash' IS DISTINCT FROM private.lf_sha256_jsonb_v1(p_pkg->'rules')
 OR p_pkg->>'at' IS NULL OR coalesce(p_revision,'') !~ '^[0-9a-f]{64}$'
 THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','RULE_PACKAGE_INPUT_INVALID','effect_authority',false); END IF;
 FOR st IN SELECT DISTINCT s.stage,s.nucleo_nodo
  FROM public.lf_operation_contracts c
  CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(c.allowed#>'{lifecycle,events}')='array'
    THEN c.allowed#>'{lifecycle,events}' ELSE '[]'::jsonb END) AS ev(value)
  JOIN private.lf_lifecycle_stages_v1 s ON s.stage=private.lf_step_stage_v1(c.operation_code,ev.value->>'step_id')
  WHERE c.operation_code=p_operation_code AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
    AND c.allowed#>>'{lifecycle,domain}'='plataforma' AND NOT s.effect_stage AND s.normative_basis='PINNED'
    AND EXISTS(SELECT 1 FROM public.lf_operation_step_contracts sc WHERE sc.operation_code=c.operation_code
         AND sc.step_id=ev.value->>'step_id' AND sc.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO'))
  ORDER BY s.stage,s.nucleo_nodo
 LOOP
  p:=plataforma.nucleo_consumo_paquete_v1(st.nucleo_nodo,(p_pkg->>'at')::timestamptz,'{}'::jsonb);
  m:=p->'manifest';
  IF p->>'status' IS DISTINCT FROM 'COMPOSED' OR jsonb_typeof(m->'rules') IS DISTINCT FROM 'array'
   OR m->>'node_ref' IS DISTINCT FROM st.nucleo_nodo OR m->'context' IS DISTINCT FROM '{}'::jsonb
   OR p->>'digest' IS DISTINCT FROM private.lf_sha256_jsonb_v1(m)
  THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','NORMATIVE_REFERENCE_MANIFEST_UNAVAILABLE','stage',st.stage,'effect_authority',false); END IF;
  rr:=plataforma.nucleo_consumo_paquete_releer_v1(m,p->>'digest');
  IF rr->>'status' IS DISTINCT FROM 'REPLAYABLE_REFERENCES' THEN
   RETURN jsonb_build_object('state','UNDETERMINED','reason','NORMATIVE_REFERENCE_MANIFEST_UNREPLAYABLE','stage',st.stage,'effect_authority',false); END IF;
  FOR r IN SELECT value FROM jsonb_array_elements(m->'rules') LOOP
   IF (p_pkg#>ARRAY['rules',r->>'rule_code','version']) IS DISTINCT FROM r->'revision'
    OR (p_pkg#>>ARRAY['rules',r->>'rule_code','hash']) IS DISTINCT FROM r->>'digest'
   THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','NORMATIVE_REFERENCE_PACKAGE_MISMATCH','stage',st.stage,'rule_code',r->>'rule_code','effect_authority',false); END IF;
  END LOOP;
  scopes:=scopes||jsonb_build_object(st.stage,jsonb_build_object('manifest',m,'digest',p->>'digest'));
 END LOOP;
 IF scopes='{}'::jsonb THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('state','CAPTURED_REFERENCES','operation_code',p_operation_code,
  'operation_revision_sha256',p_revision,'at',p_pkg->'at','package_hash',p_pkg->>'hash',
  'rules',p_pkg->'rules','scopes',scopes,'effect_authority',false);
END $snapshot$;
REVOKE ALL ON FUNCTION private.lf_harness_normative_reference_snapshot_v1(text,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.lf_harness_normative_reference_readback_v1(p_execution_id text,p_stage text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $readback$
DECLARE pkg private.lf_execution_pins_v1; op private.lf_execution_pins_v1; s jsonb; scope0 jsonb; rr jsonb; r jsonb; st record;
BEGIN
 pkg:=private.lf_execution_pin_current_v1(p_execution_id,'RULE_PACKAGE','GLOBAL');
 op:=private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION');
 s:=pkg.pin_payload->'normative_reference_snapshot';
 IF jsonb_typeof(s) IS DISTINCT FROM 'object' THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','PINNED_NORMATIVE_REFERENCE_SNAPSHOT_MISSING','effect_authority',false); END IF;
 SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=p_stage;
 IF pkg.pin_payload->>'normative_reference_snapshot_sha256' IS DISTINCT FROM private.lf_sha256_jsonb_v1(s)
 OR s->>'state' IS DISTINCT FROM 'CAPTURED_REFERENCES'
 OR s->>'package_hash' IS DISTINCT FROM pkg.pin_sha256
 OR s->>'package_hash' IS DISTINCT FROM private.lf_sha256_jsonb_v1(s->'rules')
 OR s->'at' IS DISTINCT FROM pkg.pin_payload->'at'
 OR s->>'operation_revision_sha256' IS DISTINCT FROM op.pin_sha256
 OR s->>'operation_code' IS DISTINCT FROM op.pin_key
 OR st.effect_stage IS DISTINCT FROM false OR st.normative_basis IS DISTINCT FROM 'PINNED'
 THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','PINNED_NORMATIVE_REFERENCE_IDENTITY_MISMATCH','effect_authority',false); END IF;
 scope0:=s->'scopes'->p_stage;
 IF jsonb_typeof(scope0->'manifest') IS DISTINCT FROM 'object'
 OR scope0#>>'{manifest,node_ref}' IS DISTINCT FROM st.nucleo_nodo
 OR scope0#>'{manifest,context}' IS DISTINCT FROM '{}'::jsonb
 OR scope0->>'digest' IS DISTINCT FROM private.lf_sha256_jsonb_v1(scope0->'manifest')
 THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','PINNED_NORMATIVE_REFERENCE_SCOPE_MISSING','effect_authority',false); END IF;
 rr:=plataforma.nucleo_consumo_paquete_releer_v1(scope0->'manifest',scope0->>'digest');
 IF rr->>'status' IS DISTINCT FROM 'REPLAYABLE_REFERENCES' THEN
  RETURN jsonb_build_object('state','UNDETERMINED','reason','PINNED_NORMATIVE_REFERENCE_UNREPLAYABLE','effect_authority',false); END IF;
 FOR r IN SELECT value FROM jsonb_array_elements(scope0#>'{manifest,rules}') LOOP
  IF (s#>ARRAY['rules',r->>'rule_code','version']) IS DISTINCT FROM r->'revision'
   OR (s#>>ARRAY['rules',r->>'rule_code','hash']) IS DISTINCT FROM r->>'digest'
  THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','PINNED_NORMATIVE_REFERENCE_RULE_MISMATCH','effect_authority',false); END IF;
 END LOOP;
 RETURN jsonb_build_object('state','PINNED_REFERENCES_RESOLVED','stage',p_stage,
  'snapshot_sha256',pkg.pin_payload->>'normative_reference_snapshot_sha256',
  'manifest',scope0->'manifest','digest',scope0->>'digest','historical_readback',rr,
  'effect_authority',false,'normative_calculated',false);
END $readback$;
REVOKE ALL ON FUNCTION private.lf_harness_normative_reference_readback_v1(text,text) FROM PUBLIC,anon,authenticated,service_role;

-- D03: evaluate only the reference set captured at admission, using the
-- published Núcleo calculator. The candidate is read-only, not a PEP or
-- authoritative observation provider. A changed catalog cannot substitute
-- another rule or parameter for a pin, even at the same historical date.
CREATE FUNCTION private.lf_harness_normative_calculate_pinned_v1(
 p_execution_id text,p_stage text,p_context jsonb,p_occurrence jsonb,p_receipt_ids jsonb
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $pinned_calc$
DECLARE ref0 jsonb; m jsonb; pkg jsonb; calc jsonb; rr jsonb; expected jsonb; observed jsonb; evidence jsonb; material0 jsonb;
 op private.lf_execution_pins_v1; steps private.lf_execution_pins_v1;
 e public.lf_operation_execution%ROWTYPE; event0 record; n int;
BEGIN
 ref0:=private.lf_harness_normative_reference_readback_v1(p_execution_id,p_stage);
 IF ref0->>'state' IS DISTINCT FROM 'PINNED_REFERENCES_RESOLVED' THEN
  RETURN jsonb_build_object('status','UNDETERMINED','reason',ref0->>'reason','basis','PINNED','effect_authority',false);
 END IF;
 m:=ref0->'manifest';
 op:=private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION');
 steps:=private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET');
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.operation_code IS DISTINCT FROM op.pin_key
 OR jsonb_typeof(p_context) IS DISTINCT FROM 'object'
 OR jsonb_typeof(p_occurrence) IS DISTINCT FROM 'object'
 OR jsonb_typeof(p_receipt_ids) IS DISTINCT FROM 'array'
 OR p_context->>'operation_code' IS DISTINCT FROM op.pin_key
 OR p_context->>'operation_revision_sha256' IS DISTINCT FROM op.pin_sha256
 OR p_context->>'lifecycle_stage' IS DISTINCT FROM p_stage
 OR p_context->>'effect_scope' IS DISTINCT FROM 'NO_EFFECT'
 OR p_context->>'domain' IS DISTINCT FROM m->>'domain'
 OR p_occurrence->>'execution_id' IS DISTINCT FROM p_execution_id
 OR p_occurrence->>'schema_version' IS DISTINCT FROM 'LF_HARNESS_OCCURRENCE_BINDING_V1'
 OR p_occurrence->>'operation_revision_sha256' IS DISTINCT FROM op.pin_sha256
 OR p_occurrence->>'effect_scope' IS DISTINCT FROM 'NO_EFFECT'
 OR p_occurrence->>'domain' IS DISTINCT FROM p_context->>'domain'
 OR p_occurrence->>'event_contract_ref' IS DISTINCT FROM p_context->>'event_contract_ref'
 OR p_occurrence->>'event_contract_sha256' IS DISTINCT FROM p_context->>'event_contract_sha256'
 OR p_occurrence->'event_contract_version' IS DISTINCT FROM p_context->'event_contract_version'
 OR p_occurrence->>'harness_action' IS DISTINCT FROM p_context->>'harness_action'
 OR p_context->>'occurrence_schema_version' IS DISTINCT FROM p_occurrence->>'schema_version'
 OR coalesce(p_occurrence->>'step_contract_sha256','') !~ '^[0-9a-f]{64}$'
 OR steps.pin_payload#>>ARRAY['steps',p_occurrence->>'step_id'] IS DISTINCT FROM p_occurrence->>'step_contract_sha256'
 OR private.lf_step_stage_v1(e.operation_code,p_occurrence->>'step_id') IS DISTINCT FROM p_stage
 OR public.lf_operation_revision_sha256_v1(e.operation_code) IS DISTINCT FROM op.pin_sha256
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_CONTEXT_MISMATCH',
   'basis','PINNED','effect_authority',false); END IF;
 -- Current source is used only to verify the exact operation revision, never
 -- as a normative substitute. Archive-only context remains explicitly unknown.
 SELECT count(*),min(ev.value->>'event_code') AS event_code INTO event0
 FROM public.lf_operation_contracts c
 CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(c.allowed#>'{lifecycle,events}')='array'
   THEN c.allowed#>'{lifecycle,events}' ELSE '[]'::jsonb END) ev(value)
 WHERE c.operation_code=e.operation_code AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
 AND c.allowed#>>'{lifecycle,domain}'=p_context->>'domain'
 AND ev.value->>'step_id'=p_occurrence->>'step_id'
 AND ev.value->>'harness_action'=p_occurrence->>'harness_action'
 AND ev.value->>'step_contract_sha256'=p_occurrence->>'step_contract_sha256'
 AND ev.value->>'event_contract_sha256'=p_occurrence->>'event_contract_sha256'
 AND ('supabase://private/lf_event_type_contracts_v2/'||(ev.value->>'event_code'))=p_occurrence->>'event_contract_ref';
 IF event0.count<>1 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_EVENT_UNATTESTED',
  'basis','PINNED','effect_authority',false); END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('rule_code',r->'rule_code','revision',r->'revision','digest',r->'digest',
  'parameter_refs',r->'parameter_refs') ORDER BY r->>'rule_code'),'[]'::jsonb)
 INTO expected FROM jsonb_array_elements(m->'rules') r;
 pkg:=plataforma.nucleo_consumo_paquete_v1(m->>'node_ref',(m->>'at_utc')::timestamptz,p_context);
 IF pkg->>'status' IS DISTINCT FROM 'COMPOSED'
 OR pkg#>>'{manifest,node_ref}' IS DISTINCT FROM m->>'node_ref'
 OR pkg#>>'{manifest,at_utc}' IS DISTINCT FROM m->>'at_utc'
 OR pkg#>'{manifest,context}' IS DISTINCT FROM p_context
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_PACKAGE_UNAVAILABLE',
  'basis','PINNED','effect_authority',false); END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('rule_code',r->'rule_code','revision',r->'revision','digest',r->'digest',
  'parameter_refs',r->'parameter_refs') ORDER BY r->>'rule_code'),'[]'::jsonb)
 INTO observed FROM jsonb_array_elements(pkg#>'{manifest,rules}') r;
 IF expected IS DISTINCT FROM observed THEN RETURN jsonb_build_object('status','UNDETERMINED',
  'reason','PINNED_NORMATIVE_REFERENCE_DRIFT','basis','PINNED','effect_authority',false); END IF;
 -- Never accept caller facts on the pinned path. Use the same trusted
 -- observation reader as CURRENT, against the historically resolved manifest.
 IF p_receipt_ids='[]'::jsonb THEN
  evidence:=jsonb_build_object('status','UNDETERMINED','observations','[]'::jsonb,'effect_authority',false);
 ELSIF to_regprocedure('private.lf_normative_observations_readback_v1(jsonb,jsonb,jsonb)') IS NULL THEN
  RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_OBSERVATION_READER_UNAVAILABLE','basis','PINNED','effect_authority',false);
 ELSE
  evidence:=private.lf_normative_observations_readback_v1(pkg->'manifest',p_occurrence,p_receipt_ids);
  IF evidence->>'status' IS DISTINCT FROM 'OBSERVATIONS_READBACK'
    OR jsonb_typeof(evidence->'observations') IS DISTINCT FROM 'array' OR evidence->'observations'='[]'::jsonb
  THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_EVIDENCE_UNRESOLVED','basis','PINNED','effect_authority',false); END IF;
 END IF;
 calc:=plataforma.nucleo_consumo_decision_calcular_v1(m->>'node_ref',(m->>'at_utc')::timestamptz,p_context,p_occurrence,evidence->'observations');
 IF calc->>'package_digest' IS DISTINCT FROM pkg->>'digest'
 OR calc->'manifest' IS DISTINCT FROM pkg->'manifest'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_CALCULATION_DRIFT',
  'basis','PINNED','effect_authority',false); END IF;
 rr:=plataforma.nucleo_consumo_paquete_releer_v1(calc->'manifest',calc->>'package_digest');
 IF rr->>'status' IS DISTINCT FROM 'REPLAYABLE_REFERENCES'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_PACKAGE_UNREPLAYABLE',
  'basis','PINNED','effect_authority',false); END IF;
 IF calc->>'status'='CALCULATED_COMPLIANT' AND evidence->>'status' IS DISTINCT FROM 'OBSERVATIONS_READBACK'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_EVIDENCE_UNRESOLVED','basis','PINNED','effect_authority',false); END IF;
 material0:=jsonb_build_object('occurrence',p_occurrence,'stage_context',p_context,'calculation',calc,
  'historical_readback',rr,'observation_readback',evidence,'status',calc->>'status','effect_authority',false);
 RETURN jsonb_build_object('observation_readback',evidence,'evidence_registered',false,
  'evidence_material',material0,'evidence_material_sha256',private.lf_sha256_jsonb_v1(material0),
  'status',calc->>'status','basis','PINNED','reference_snapshot_sha256',ref0->>'snapshot_sha256',
  'calculation',calc,'historical_readback',rr,'occurrence_authority_verified',false,'fact_authority_verified',false,'effect_authority',false);
END $pinned_calc$;
REVOKE ALL ON FUNCTION private.lf_harness_normative_calculate_pinned_v1(text,text,jsonb,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.lf_execution_admit_v1(p_execution_id text, p_facts jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; chk jsonb; rev text; src text := 'OPERATION_REVISION_AT_ADMISSION';
 cs jsonb; es jsonb; pkg jsonb; adopted boolean; durable_cfg jsonb; modular_cfg jsonb; normative_snapshot jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_FOUND'); END IF;
 chk := public.lf_execution_transition_check_v1(p_execution_id,'E1','ADMIT',p_facts);
 IF chk->>'decision'='BLOCK' THEN RETURN jsonb_build_object('outcome','BLOCKED','code','LIFECYCLE_ADMISSION_BLOCKED','check',chk); END IF;
 IF (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NOT NULL THEN
  RETURN jsonb_build_object('outcome','ADMITTED','idempotent',true,'execution_id',p_execution_id,'check',chk,
   'pins',(SELECT jsonb_agg(jsonb_build_object('kind',pin_kind,'key',pin_key,'sha256',pin_sha256) ORDER BY seq) FROM private.lf_execution_pins_v1 WHERE execution_id=p_execution_id));
 END IF;
 adopted := EXISTS (SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id AND step_id<>'init_execution');
 -- An operation-specific revision pin taken at insert (if any) is the earlier authority and is adopted, not replaced.
 IF to_regprocedure('public.lf_creator_pinned_revision_read_v1(text)') IS NOT NULL THEN
  BEGIN rev := public.lf_creator_pinned_revision_read_v1(p_execution_id);
  EXCEPTION WHEN OTHERS THEN rev := NULL; END;
  IF rev ~ '^[0-9a-f]{64}$' THEN src := 'EXISTING_EXECUTION_REVISION_PIN'; ELSE rev := NULL; END IF;
 END IF;

 -- A reservation with no work beyond initialization can be admitted now.
 -- A progressed execution without its earlier revision cannot be called an adoption.
 IF adopted AND rev IS NULL THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','HISTORICAL_ADMISSION_EVIDENCE_REQUIRED',
    'execution_id',p_execution_id,'check',chk);
 END IF;
 IF rev IS NULL THEN
  BEGIN
   rev := public.lf_operation_revision_sha256_v1(e.operation_code);
  EXCEPTION WHEN raise_exception THEN
   IF SQLERRM LIKE 'LF_OPERATION_REVISION_TARGET_MISSING:%' THEN
    RETURN jsonb_build_object('outcome','BLOCKED','code','OPERATION_REVISION_UNRESOLVED','check',chk);
   END IF;
   RAISE;
  END;
 END IF;
 IF rev IS NULL OR rev !~ '^[0-9a-f]{64}$' THEN RETURN jsonb_build_object('outcome','BLOCKED','code','OPERATION_REVISION_UNRESOLVED','check',chk); END IF;
 durable_cfg:=private.lf_harness_durable_recorder_config_v1(e.operation_code);
 IF durable_cfg->>'ok' IS DISTINCT FROM 'true' AND durable_cfg->>'code' IS DISTINCT FROM 'HARNESS_DURABLE_BINDING_MISSING' THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code',durable_cfg->>'code','check',chk); END IF;
 IF durable_cfg->>'ok'='true' AND (adopted OR rev IS DISTINCT FROM public.lf_operation_revision_sha256_v1(e.operation_code)) THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','HARNESS_DURABLE_FRESH_ADMISSION_REQUIRED','check',chk); END IF;
 IF e.manifest->>'native_sandbox'='true' THEN
  modular_cfg:=(SELECT c.allowed->'harness_modular_configuration'
    FROM public.lf_operation_contracts c
    WHERE c.operation_code=e.operation_code AND c.status='ACTIVE_ENFORCEMENT'
      AND c.allowed ? 'harness_modular_configuration');
 END IF;
 IF modular_cfg IS NOT NULL AND (
    modular_cfg->>'policy_sha' IS DISTINCT FROM private.lf_sha256_jsonb_v1(modular_cfg->'policy_payload')
    OR modular_cfg#>>'{policy_payload,scope}' IS DISTINCT FROM 'PUBLIC_SOURCE_SANDBOX_NON_EFFECT'
 ) THEN
  RAISE EXCEPTION 'NATIVE_MODULAR_POLICY_ADMISSION_INVALID';
 END IF;
 cs := private.lf_step_contract_set_v1(e.operation_code);
 es := private.lf_effect_scope_v1(e);
 pkg := private.lf_rule_package_v1(clock_timestamp());
 normative_snapshot:=private.lf_harness_normative_reference_snapshot_v1(e.operation_code,rev,pkg);
 IF normative_snapshot IS NOT NULL AND normative_snapshot->>'state' IS DISTINCT FROM 'CAPTURED_REFERENCES' THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','NORMATIVE_PIN_REFERENCE_SNAPSHOT_UNRESOLVED','snapshot',normative_snapshot,'check',chk);
 END IF;
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage) VALUES
  (p_execution_id,'OPERATION_REVISION',e.operation_code,rev,jsonb_build_object('source',src,'adopted',adopted)||
   CASE WHEN durable_cfg->>'ok'='true' THEN jsonb_build_object('harness_durable_recorder',durable_cfg->'binding') ELSE '{}'::jsonb END ||
   CASE WHEN modular_cfg IS NOT NULL THEN jsonb_build_object('harness_modular_configuration',modular_cfg) ELSE '{}'::jsonb END,'E1'),
  (p_execution_id,'STEP_CONTRACT_SET',e.operation_code,private.lf_sha256_jsonb_v1(cs),jsonb_build_object('steps',cs,'adopted',adopted),'E1'),
  (p_execution_id,'EFFECT_SCOPE','',private.lf_sha256_jsonb_v1(es),es,'E1'),
  (p_execution_id,'RULE_PACKAGE','GLOBAL',pkg->>'hash',jsonb_build_object('at',pkg->>'at','rule_count',(SELECT count(*) FROM jsonb_object_keys(pkg->'rules')))||
   CASE WHEN normative_snapshot IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('normative_reference_snapshot',normative_snapshot,
    'normative_reference_snapshot_sha256',private.lf_sha256_jsonb_v1(normative_snapshot)) END,'E1');
 RETURN jsonb_build_object('outcome','ADMITTED','idempotent',false,'adopted',adopted,'execution_id',p_execution_id,'check',chk,
  'pins',jsonb_build_array(jsonb_build_object('kind','OPERATION_REVISION','sha256',rev,'source',src),
   jsonb_build_object('kind','STEP_CONTRACT_SET','sha256',private.lf_sha256_jsonb_v1(cs)),
   jsonb_build_object('kind','EFFECT_SCOPE','sha256',private.lf_sha256_jsonb_v1(es)),
   jsonb_build_object('kind','RULE_PACKAGE','key','GLOBAL','sha256',pkg->>'hash')));
END $function$;
