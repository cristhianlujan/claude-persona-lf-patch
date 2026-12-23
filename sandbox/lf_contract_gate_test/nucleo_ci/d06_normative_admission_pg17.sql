-- Isolated admission test. Catalog, dispatch, binding and snapshot providers are test doubles.
CREATE SCHEMA private;
CREATE TABLE public.lf_operation_execution(execution_id text primary key,operation_code text,status text,manifest jsonb);
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_id text);
CREATE TABLE public.lf_operation_contracts(operation_code text,status text,contract_sha text,allowed jsonb);
CREATE TABLE private.lf_execution_pins_v1(seq bigserial,execution_id text,pin_kind text,pin_key text,pin_sha256 text,pin_payload jsonb,stage text);
CREATE TABLE private.lf_evidence_resolver_registry_v1(active boolean,trust_level text,resolver_id text);
CREATE TABLE private.lf_orchestrator_dispatch_receipts_v1(receipt_id uuid default gen_random_uuid(),orchestrator_execution_id text,consumer_execution_id text,plan_digest text,capability_code text,dispatch_scope jsonb);
CREATE TABLE public.lf_capability_current(capability_code text,version int,manifest_sha256 text);
CREATE TABLE public.lf_capability_binding(execution_id text,capability_code text,bound_version int,bound_manifest_sha256 text,binding_state text);
CREATE FUNCTION public.lf_execution_transition_check_v1(text,text,text,jsonb) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"decision":"ALLOW"}'::jsonb $$;
CREATE FUNCTION private.lf_execution_pin_current_v1(text,text) RETURNS private.lf_execution_pins_v1 LANGUAGE sql AS $$ SELECT * FROM private.lf_execution_pins_v1 WHERE execution_id=$1 AND pin_kind=$2 LIMIT 1 $$;
CREATE FUNCTION public.lf_operation_revision_sha256_v1(text) RETURNS text LANGUAGE sql AS $$ SELECT repeat('a',64) $$;
CREATE FUNCTION private.lf_step_contract_set_v1(text) RETURNS jsonb LANGUAGE sql AS $$ SELECT jsonb_build_object('s',repeat('b',64)) $$;
CREATE FUNCTION private.lf_effect_scope_v1(public.lf_operation_execution) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{}'::jsonb $$;
CREATE FUNCTION private.lf_rule_package_v1(timestamptz) RETURNS jsonb LANGUAGE sql AS $$ SELECT jsonb_build_object('at',$1,'rules','{}'::jsonb,'hash',repeat('c',64)) $$;
CREATE FUNCTION private.lf_harness_normative_reference_snapshot_v1(text,text,jsonb) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"state":"CAPTURED_REFERENCES","scopes":{"E4":{}}}'::jsonb $$;
CREATE FUNCTION private.lf_sha256_jsonb_v1(jsonb) RETURNS text LANGUAGE sql AS $$ SELECT encode(sha256(convert_to($1::text,'UTF8')),'hex') $$;
CREATE FUNCTION private.lf_step_stage_v1(text,text) RETURNS text LANGUAGE sql AS $$ SELECT 'E4'::text $$;
CREATE FUNCTION public.fn_lf_capability_bind_from_orchestrator_v1(text,text,text,text,uuid,text) RETURNS jsonb LANGUAGE plpgsql AS $$
BEGIN
 IF $1='fail-ledger' THEN RETURN '{"ready":false}'; END IF;
 INSERT INTO public.lf_capability_binding VALUES($1,$2,1,$3,'BOUND');
 RETURN '{"ready":true}';
END $$;
CREATE FUNCTION public.lf_execution_admit_v1(p_execution_id text,p_facts jsonb DEFAULT '{}') RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $old$
DECLARE e public.lf_operation_execution%ROWTYPE; chk jsonb; rev text; src text := 'OPERATION_REVISION_AT_ADMISSION';
 cs jsonb; es jsonb; pkg jsonb; adopted boolean; normative_snapshot jsonb;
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
 cs := private.lf_step_contract_set_v1(e.operation_code);
 es := private.lf_effect_scope_v1(e);
 pkg := private.lf_rule_package_v1(clock_timestamp());
 normative_snapshot:=private.lf_harness_normative_reference_snapshot_v1(e.operation_code,rev,pkg);
 IF normative_snapshot IS NOT NULL AND normative_snapshot->>'state' IS DISTINCT FROM 'CAPTURED_REFERENCES' THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','NORMATIVE_PIN_REFERENCE_SNAPSHOT_UNRESOLVED','snapshot',normative_snapshot,'check',chk);
 END IF;
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage) VALUES
  (p_execution_id,'OPERATION_REVISION',e.operation_code,rev,jsonb_build_object('source',src,'adopted',adopted),'E1'),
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
END $old$;
INSERT INTO public.lf_operation_execution SELECT id,'P','IN_PROGRESS',jsonb_build_object('orchestrator_execution_id','orch','plan_digest',repeat('d',64),'capability_code','FACT') FROM unnest(ARRAY['old','new','cross','fail','legacy']) id;
INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_sha256) VALUES('old','OPERATION_REVISION','immutable');
INSERT INTO public.lf_capability_current VALUES('FACT',1,repeat('1',64)),('EVIDENCE_LEDGER',1,repeat('2',64));
INSERT INTO private.lf_evidence_resolver_registry_v1 VALUES(true,'TRUSTED_PROVIDER_BOUND','readback');
INSERT INTO private.lf_orchestrator_dispatch_receipts_v1(orchestrator_execution_id,consumer_execution_id,plan_digest,capability_code,dispatch_scope)
 SELECT 'orch',CASE WHEN cap='FACT' THEN id ELSE id||'-ledger' END,
 CASE WHEN id='cross' AND cap='EVIDENCE_LEDGER' THEN repeat('f',64) ELSE repeat('d',64) END,cap,
 jsonb_build_object('producer_execution_id',id,'producer_capability_code','FACT')
 FROM unnest(ARRAY['new','cross','fail']) id CROSS JOIN unnest(ARRAY['FACT','EVIDENCE_LEDGER']) cap;
-- CANDIDATE
DO $cases$
DECLARE out0 jsonb; before0 jsonb; faults text[]:='{}'; id text;
BEGIN
 PERFORM public.lf_execution_admit_v1('legacy');
 IF EXISTS(SELECT 1 FROM public.lf_capability_binding) THEN faults:=array_append(faults,'legacy'); END IF;
 INSERT INTO public.lf_operation_contracts VALUES('P','ACTIVE',repeat('e',64),
 jsonb_build_object('lifecycle',jsonb_build_object('domain','plataforma','normative_binding',jsonb_build_object('producer_capability','FACT'),
 'events',jsonb_build_array(jsonb_build_object('step_id','s','harness_action','PRODUCE','step_contract_sha256',repeat('b',64),'producer_definition_sha256',repeat('a',64),'event_contract_sha256',repeat('c',64),
 'normative_outputs','[{"output_code":"out","fact_resolver_refs":{"fact":"ref"},"resolver_id":"readback"}]'::jsonb)))));
 out0:=public.lf_execution_admit_v1('old');
 IF out0->>'idempotent' IS DISTINCT FROM 'true' OR (SELECT count(*) FROM private.lf_execution_pins_v1 WHERE execution_id='old')<>1 OR NOT EXISTS(SELECT 1 FROM private.lf_execution_pins_v1 WHERE execution_id='old' AND pin_sha256='immutable') THEN faults:=array_append(faults,'old'); END IF;
 FOREACH id IN ARRAY ARRAY['cross','fail'] LOOP
  BEGIN
   PERFORM public.lf_execution_admit_v1(id);
   faults:=array_append(faults,id);
  EXCEPTION WHEN raise_exception THEN
   IF SQLERRM IS DISTINCT FROM (CASE WHEN id='cross' THEN 'D06_LEDGER_ACTOR_UNRESOLVED' ELSE 'D06_BINDING_UNVERIFIED:EVIDENCE_LEDGER' END) THEN RAISE; END IF;
  END;
 END LOOP;
 IF EXISTS(SELECT 1 FROM public.lf_capability_binding) OR EXISTS(SELECT 1 FROM private.lf_execution_pins_v1 WHERE execution_id IN ('cross','fail')) THEN faults:=array_append(faults,'rollback'); END IF;
 out0:=public.lf_execution_admit_v1('new');
 SELECT jsonb_agg(to_jsonb(p) ORDER BY seq) INTO before0 FROM private.lf_execution_pins_v1 p WHERE execution_id='new';
 IF out0->>'outcome' IS DISTINCT FROM 'ADMITTED' OR jsonb_array_length(before0)<>4 OR NOT EXISTS(
  SELECT 1 FROM private.lf_execution_pins_v1 WHERE execution_id='new' AND pin_kind='RULE_PACKAGE'
    AND pin_payload#>>'{normative_reference_snapshot,normative_binding,bindings,EVIDENCE_LEDGER,execution_id}'='new-ledger'
    AND pin_payload->>'normative_reference_snapshot_sha256'=private.lf_sha256_jsonb_v1(pin_payload->'normative_reference_snapshot'))
 THEN faults:=array_append(faults,'readback'); END IF;
 PERFORM public.lf_execution_admit_v1('new');
 IF (SELECT count(*) FROM public.lf_capability_binding)<>2 OR before0 IS DISTINCT FROM (SELECT jsonb_agg(to_jsonb(p) ORDER BY seq) FROM private.lf_execution_pins_v1 p WHERE execution_id='new') THEN faults:=array_append(faults,'reentry'); END IF;
 IF cardinality(faults)>0 THEN RAISE EXCEPTION 'D06_ADMISSION_FAILED %',faults; END IF;
END $cases$;
