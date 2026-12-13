-- Sandbox candidate based on the exact existing admission body; no new pin table, no activation.
CREATE OR REPLACE FUNCTION public.lf_execution_admit_v1(p_execution_id text, p_facts jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; chk jsonb; rev text; src text := 'OPERATION_REVISION_AT_ADMISSION';
 cs jsonb; es jsonb; pkg jsonb; adopted boolean; durable_cfg jsonb; modular_cfg jsonb;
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
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage) VALUES
  (p_execution_id,'OPERATION_REVISION',e.operation_code,rev,jsonb_build_object('source',src,'adopted',adopted)||
   CASE WHEN durable_cfg->>'ok'='true' THEN jsonb_build_object('harness_durable_recorder',durable_cfg->'binding') ELSE '{}'::jsonb END ||
   CASE WHEN modular_cfg IS NOT NULL THEN jsonb_build_object('harness_modular_configuration',modular_cfg) ELSE '{}'::jsonb END,'E1'),
  (p_execution_id,'STEP_CONTRACT_SET',e.operation_code,private.lf_sha256_jsonb_v1(cs),jsonb_build_object('steps',cs,'adopted',adopted),'E1'),
  (p_execution_id,'EFFECT_SCOPE','',private.lf_sha256_jsonb_v1(es),es,'E1'),
  (p_execution_id,'RULE_PACKAGE','GLOBAL',pkg->>'hash',jsonb_build_object('at',pkg->>'at','rule_count',(SELECT count(*) FROM jsonb_object_keys(pkg->'rules'))),'E1');
 RETURN jsonb_build_object('outcome','ADMITTED','idempotent',false,'adopted',adopted,'execution_id',p_execution_id,'check',chk,
  'pins',jsonb_build_array(jsonb_build_object('kind','OPERATION_REVISION','sha256',rev,'source',src),
   jsonb_build_object('kind','STEP_CONTRACT_SET','sha256',private.lf_sha256_jsonb_v1(cs)),
   jsonb_build_object('kind','EFFECT_SCOPE','sha256',private.lf_sha256_jsonb_v1(es)),
   jsonb_build_object('kind','RULE_PACKAGE','key','GLOBAL','sha256',pkg->>'hash')));
END $function$;
