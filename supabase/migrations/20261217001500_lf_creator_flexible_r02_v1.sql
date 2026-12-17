-- R02 / T04 / L07. Register types only; no revision seed, qualification or activation.
-- Read-only material resolution, not execution authority. Existing L09 remains authoritative.
BEGIN;
ALTER TABLE public.lf_qualification_receipts DROP CONSTRAINT lf_qualification_receipts_subject_type_check,
 ADD CONSTRAINT lf_qualification_receipts_subject_type_check CHECK (subject_type IN ('OPERATION','STRATEGY','CONTROL_SYSTEM','PERFIL','EVALUATOR','CAPABILITY','FACT_PRODUCER','OPERATION_STEP','SKILL'));
ALTER TABLE public.lf_test_requirement_bindings DROP CONSTRAINT lf_test_requirement_bindings_subject_type_check,
 ADD CONSTRAINT lf_test_requirement_bindings_subject_type_check CHECK (subject_type IN ('OPERATION','STRATEGY','PERFIL','EVALUATOR','CAPABILITY','FACT_PRODUCER','OPERATION_STEP','SKILL'));

-- Stable identity is operation_code/step_order, never execution_order.
-- No source catalogue row, ordering, judge or authority is changed here.
CREATE FUNCTION private.lf_operation_step_material_v1(p_code text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,public AS $fn$
 SELECT CASE WHEN count(*)=1 THEN jsonb_agg(jsonb_build_object(
 'contract',jsonb_build_object('schema','LF_OPERATION_STEP_CONTRACT_V1','interface_major',1,
 'component_code',p_code,'operation_code',s.operation_code,'step_order',s.step_order,
 'step_id',s.step_id,'contract_code',s.contract_code,'purpose',s.purpose,
 'input_required',s.input_required,'output_payload',s.output_payload,'pass_condition',s.pass_condition,
 'fail_condition',s.fail_condition,'block_condition',s.block_condition,'blocking_code',s.blocking_code,
 'mini_judge_code',s.mini_judge_code,'required_evidence_keys',s.required_evidence_keys,
 'next_if_pass',s.next_if_pass,'next_if_blocked',s.next_if_blocked,
 'consumers',jsonb_build_array(jsonb_build_object('consumer_ref',s.operation_code))),
 'implementation',jsonb_build_object('component_code',p_code,'resolver_ref',s.resolver_ref,
 'execution_sql',s.execution_sql)))->0 END
 FROM public.lf_operation_step_contracts s
 WHERE s.operation_code||'/'||s.step_order::text=p_code
$fn$;

-- Preserve the existing skill catalogue and descriptor authority. A missing
-- descriptor is not a qualified selection; R06 owns subscription/selection.
CREATE FUNCTION private.lf_skill_component_material_v1(p_code text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,public AS $fn$
 SELECT CASE WHEN count(*)=1 THEN jsonb_agg(jsonb_build_object(
 'contract',jsonb_build_object('schema','LF_SKILL_COMPONENT_CONTRACT_V1','interface_major',1,
 'component_code',p_code,'required_operation',c.required_operation,'effect',c.effect,
 'input_required',to_jsonb(c.input_required),'child_caller',c.child_caller,
 'descriptor',r.descriptor,'source_kind',r.source_kind,
 'consumers',jsonb_build_array(jsonb_build_object('consumer_ref',c.required_operation))),
 'implementation',jsonb_build_object('component_code',p_code,'handler_fn',c.handler_fn,
 'opener_fn',c.opener_fn,'runtime_slug',c.runtime_slug,'source_ref',r.source_ref,
 'source_revision',r.source_revision)))->0 END
 FROM public.lf_skill_catalog_v1 c JOIN public.lf_skill_selection_registry_v1 r USING(skill_code)
 WHERE c.skill_code=p_code AND r.descriptor_status='CURRENT'
$fn$;

CREATE FUNCTION private.lf_creator_component_source_v1(p_type text,p_code text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,private AS $fn$
 SELECT CASE p_type WHEN 'OPERATION_STEP' THEN private.lf_operation_step_material_v1(p_code)
 WHEN 'SKILL' THEN private.lf_skill_component_material_v1(p_code) END
$fn$;

-- All four registered resolver bindings are checked, including orphaned
-- regprocedure OIDs. No dynamic runtime dispatch.
CREATE FUNCTION private.lf_creator_component_binding_report_v1(p_type text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,private AS $fn$
 WITH expected AS (
 SELECT * FROM (VALUES
 ('OPERATION_STEP','private.lf_operation_step_contract_v1(text)','private.lf_operation_step_implementation_valid_v1(jsonb)','private.lf_operation_step_scope_v1(text)','private.lf_operation_step_apply_v1(jsonb,text,jsonb)'),
 ('SKILL','private.lf_skill_component_contract_v1(text)','private.lf_skill_component_implementation_valid_v1(jsonb)','private.lf_skill_component_scope_v1(text)','private.lf_skill_component_apply_v1(jsonb,text,jsonb)')
 ) x(kind,contract_fn,validator_fn,scope_fn,adapter_fn) WHERE kind=p_type
 ), checks AS (
 SELECT v.domain,v.ok,v.code,v.action FROM expected e
 LEFT JOIN private.lf_component_types_v1 t ON t.component_type=e.kind
 CROSS JOIN LATERAL (VALUES
 ('type',t.execution_supported AND t.qualification_subject_type=e.kind,'LF_COMPONENT_TYPE_UNKNOWN','Register the type through its governed migration'),
 ('contract_resolver',to_regprocedure(e.contract_fn) IS NOT NULL AND t.contract_resolver=to_regprocedure(e.contract_fn),'LF_COMPONENT_CONTRACT_RESOLVER_UNBOUND','Restore the exact static contract resolver'),
 ('implementation_validator',to_regprocedure(e.validator_fn) IS NOT NULL AND t.implementation_validator=to_regprocedure(e.validator_fn),'LF_COMPONENT_IMPLEMENTATION_VALIDATOR_UNBOUND','Restore the exact static implementation validator'),
 ('scope_resolver',to_regprocedure(e.scope_fn) IS NOT NULL AND t.consumer_scope_resolver=to_regprocedure(e.scope_fn),'LF_COMPONENT_SCOPE_RESOLVER_UNBOUND','Restore the exact static scope resolver'),
 ('pin_adapter',to_regprocedure(e.adapter_fn) IS NOT NULL AND t.pin_adapter=to_regprocedure(e.adapter_fn),'LF_COMPONENT_PIN_ADAPTER_UNBOUND','Restore the exact static pin adapter')
 ) v(domain,ok,code,action)
 UNION ALL SELECT 'type',false,'LF_COMPONENT_TYPE_UNKNOWN','Select a registered component type' WHERE NOT EXISTS(SELECT 1 FROM expected)
 )
 SELECT jsonb_build_object('verdict',CASE WHEN bool_and(ok IS TRUE) THEN 'PASS' ELSE 'FAIL' END,
 'domains',jsonb_object_agg(domain,CASE WHEN ok IS TRUE THEN 'PASS' ELSE 'FAIL' END),
 'failures',coalesce(jsonb_agg(jsonb_build_object('domain',domain,'code',code,'action',action) ORDER BY domain) FILTER(WHERE ok IS NOT TRUE),'[]'::jsonb),
 'failure_count',count(*) FILTER(WHERE ok IS NOT TRUE),'domains_not_run','[]'::jsonb) FROM checks
$fn$;

CREATE FUNCTION private.lf_creator_component_validation_report_v1(p_type text,p_code text,p_contract jsonb,p_implementation jsonb) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,private AS $fn$
 WITH binding AS (SELECT private.lf_creator_component_binding_report_v1(p_type) AS report),
 source AS (SELECT private.lf_creator_component_source_v1(p_type,p_code) AS material),
 checks AS (
 SELECT v.domain,v.ok,v.code,v.action FROM source
 CROSS JOIN LATERAL (VALUES
 ('identity',nullif(btrim(p_code),'') IS NOT NULL,'LF_COMPONENT_IDENTITY_INVALID','Provide the exact stable component identity'),
 ('source',material IS NOT NULL,'LF_COMPONENT_SOURCE_NOT_FOUND','Resolve one exact row from the existing authoritative catalogue'),
 ('contract_shape',jsonb_typeof(p_contract)='object','LF_COMPONENT_CONTRACT_SHAPE_INVALID','Use the resolved contract object'),
 ('contract_binding',material IS NOT NULL AND p_contract IS NOT DISTINCT FROM material->'contract','LF_COMPONENT_CONTRACT_NOT_LIVE','Recover the authoritative contract before proposing'),
 ('implementation_shape',jsonb_typeof(p_implementation)='object','LF_COMPONENT_IMPLEMENTATION_SHAPE_INVALID','Use the resolved implementation object'),
 ('implementation_binding',material IS NOT NULL AND p_implementation IS NOT DISTINCT FROM material->'implementation','LF_COMPONENT_IMPLEMENTATION_INVALID','Recover exact source-bound implementation material')
 ) v(domain,ok,code,action)
 ), result AS (
 SELECT jsonb_object_agg(domain,CASE WHEN ok IS TRUE THEN 'PASS' ELSE 'FAIL' END) AS domains,
 coalesce(jsonb_agg(jsonb_build_object('domain',domain,'code',code,'action',action) ORDER BY domain) FILTER(WHERE ok IS NOT TRUE),'[]'::jsonb) AS failures
 FROM checks
 )
 SELECT jsonb_build_object('verdict',CASE WHEN jsonb_array_length((binding.report->'failures')||result.failures)=0 THEN 'PASS' ELSE 'FAIL' END,
 'domains',(binding.report->'domains')||result.domains,'failures',(binding.report->'failures')||result.failures,
 'failure_count',jsonb_array_length((binding.report->'failures')||result.failures),'domains_not_run','[]'::jsonb)
 FROM binding CROSS JOIN result
$fn$;

-- Pinned material has already passed the immutable registry, qualification
-- and L09 chain. Do not consult current source or invoke handler/step code.
CREATE FUNCTION private.lf_creator_component_apply_v1(p_type text,p_payload jsonb,p_code text,p_implementation jsonb) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT CASE WHEN jsonb_typeof(p_payload)='object'
 AND jsonb_typeof(p_implementation)='object' AND p_implementation->>'component_code'=p_code
 AND (NOT (p_payload ? 'component_material') OR jsonb_typeof(p_payload->'component_material')='object')
 AND (p_payload#>ARRAY['component_material',p_type] IS NULL OR jsonb_typeof(p_payload#>ARRAY['component_material',p_type])='object')
 AND p_payload#>ARRAY['component_material',p_type,p_code] IS NULL
 THEN p_payload||jsonb_build_object('component_material',coalesce(p_payload->'component_material','{}'::jsonb)
 ||jsonb_build_object(p_type,coalesce(p_payload#>ARRAY['component_material',p_type],'{}'::jsonb)||jsonb_build_object(p_code,p_implementation)))
 END
$fn$;

CREATE FUNCTION private.lf_operation_step_contract_v1(p_code text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,private AS $fn$
 SELECT private.lf_operation_step_material_v1(p_code)->'contract'
$fn$;
CREATE FUNCTION private.lf_operation_step_scope_v1(p_code text) RETURNS text
LANGUAGE sql STABLE SET search_path=pg_catalog,private AS $fn$
 SELECT private.lf_operation_step_contract_v1(p_code)->>'operation_code'
$fn$;
CREATE FUNCTION private.lf_operation_step_implementation_valid_v1(p_implementation jsonb) RETURNS boolean
LANGUAGE sql STABLE SET search_path=pg_catalog,private AS $fn$
 SELECT coalesce(private.lf_operation_step_material_v1(p_implementation->>'component_code')->'implementation'=p_implementation,false)
$fn$;
CREATE FUNCTION private.lf_operation_step_apply_v1(p_payload jsonb,p_code text,p_implementation jsonb) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,private AS $fn$
 SELECT private.lf_creator_component_apply_v1('OPERATION_STEP',p_payload,p_code,p_implementation)
$fn$;

CREATE FUNCTION private.lf_skill_component_contract_v1(p_code text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,private AS $fn$
 SELECT private.lf_skill_component_material_v1(p_code)->'contract'
$fn$;
CREATE FUNCTION private.lf_skill_component_scope_v1(p_code text) RETURNS text
LANGUAGE sql STABLE SET search_path=pg_catalog,private AS $fn$
 SELECT private.lf_skill_component_contract_v1(p_code)->>'required_operation'
$fn$;
CREATE FUNCTION private.lf_skill_component_implementation_valid_v1(p_implementation jsonb) RETURNS boolean
LANGUAGE sql STABLE SET search_path=pg_catalog,private AS $fn$
 SELECT coalesce(private.lf_skill_component_material_v1(p_implementation->>'component_code')->'implementation'=p_implementation,false)
$fn$;
CREATE FUNCTION private.lf_skill_component_apply_v1(p_payload jsonb,p_code text,p_implementation jsonb) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,private AS $fn$
 SELECT private.lf_creator_component_apply_v1('SKILL',p_payload,p_code,p_implementation)
$fn$;

CREATE OR REPLACE FUNCTION private.lf_component_type_bound_v1(p_type text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE t private.lf_component_types_v1;
BEGIN
  SELECT * INTO t FROM private.lf_component_types_v1 WHERE component_type = p_type;
  IF NOT FOUND OR NOT t.execution_supported THEN RETURN NULL; END IF;
  IF p_type = 'EVALUATOR'
     AND t.contract_resolver = 'private.lf_evaluator_contract_v1(text)'::regprocedure
     AND t.implementation_validator = 'private.lf_evaluator_implementation_valid_v1(jsonb)'::regprocedure
     AND t.consumer_scope_resolver = 'private.lf_evaluator_scope_v1(text)'::regprocedure
     AND t.pin_adapter = 'private.lf_evaluator_apply_v1(jsonb,text,jsonb)'::regprocedure THEN
    RETURN true;
  END IF;
  IF p_type='FACT_PRODUCER'
 AND t.contract_resolver='private.lf_fact_producer_contract_v1(text)'::regprocedure
 AND t.implementation_validator='private.lf_fact_producer_implementation_valid_v1(jsonb)'::regprocedure
 AND t.consumer_scope_resolver='private.lf_fact_producer_scope_v1(text)'::regprocedure
 AND t.pin_adapter='private.lf_fact_producer_apply_v1(jsonb,text,jsonb)'::regprocedure THEN RETURN true; END IF;
  IF p_type IN ('OPERATION_STEP','SKILL') THEN
    IF private.lf_creator_component_binding_report_v1(p_type)->>'verdict'='PASS' THEN RETURN true; END IF;
    RAISE EXCEPTION 'LF_CREATOR_COMPONENT_BINDING_INVALID:%',p_type
      USING DETAIL=private.lf_creator_component_binding_report_v1(p_type)::text,
      HINT='Restore all exact registered resolver bindings';
  END IF;
  RAISE EXCEPTION 'LF_COMPONENT_DISPATCH_UNBOUND:%', p_type;
END $function$;

CREATE OR REPLACE FUNCTION private.lf_component_contract_v1(p_type text, p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
BEGIN
  IF private.lf_component_type_bound_v1(p_type) IS NULL THEN RETURN NULL; END IF;
  CASE p_type
    WHEN 'EVALUATOR' THEN RETURN private.lf_evaluator_contract_v1(p_code);
    WHEN 'FACT_PRODUCER' THEN RETURN private.lf_fact_producer_contract_v1(p_code);
    WHEN 'OPERATION_STEP' THEN RETURN private.lf_operation_step_contract_v1(p_code);
    WHEN 'SKILL' THEN RETURN private.lf_skill_component_contract_v1(p_code);
  END CASE;
END $function$;

CREATE OR REPLACE FUNCTION private.lf_component_scope_v1(p_type text, p_code text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
BEGIN
  IF private.lf_component_type_bound_v1(p_type) IS NULL THEN RETURN NULL; END IF;
  CASE p_type
    WHEN 'EVALUATOR' THEN RETURN private.lf_evaluator_scope_v1(p_code);
    WHEN 'FACT_PRODUCER' THEN RETURN private.lf_fact_producer_scope_v1(p_code);
    WHEN 'OPERATION_STEP' THEN RETURN private.lf_operation_step_scope_v1(p_code);
    WHEN 'SKILL' THEN RETURN private.lf_skill_component_scope_v1(p_code);
  END CASE;
END $function$;

CREATE OR REPLACE FUNCTION private.lf_component_revision_admit_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE ok boolean; report jsonb;
BEGIN
  IF NEW.component_type IN ('OPERATION_STEP','SKILL') THEN
    report:=private.lf_creator_component_validation_report_v1(NEW.component_type,NEW.component_code,NEW.contract,NEW.implementation);
    IF report->>'verdict' IS DISTINCT FROM 'PASS' THEN
      RAISE EXCEPTION 'LF_CREATOR_COMPONENT_ADMISSION_INVALID:%',NEW.component_code
       USING DETAIL=report::text,HINT='Correct all reported domains and propose again';
    END IF;
    RETURN NEW;
  END IF;
  IF NEW.component_type='OPERATION'
     AND EXISTS (SELECT FROM private.lf_component_types_v1 WHERE component_type='OPERATION' AND NOT execution_supported)
  THEN
    IF NEW.implementation->>'schema_version'='LF_OPERATION_CANDIDATE_REVISION_MATERIAL_V1' THEN
      IF NEW.implementation-ARRAY['schema_version','base_revision','prior_contract','candidate_contract','candidate_sha']<>'{}'::jsonb
         OR NEW.contract IS DISTINCT FROM private.lf_operation_candidate_revision_material_v1(
           NEW.component_code,NEW.implementation->>'base_revision',NEW.implementation->>'prior_contract',
           NEW.implementation->>'candidate_contract',NEW.implementation->>'candidate_sha')
      THEN RAISE EXCEPTION 'OPERATION_CANDIDATE_MATERIAL_MISMATCH:%',NEW.component_code; END IF;
      RETURN NEW;
    END IF;
    IF NEW.implementation IS DISTINCT FROM '{"schema_version":"LF_OPERATION_REVISION_MATERIAL_V1"}'::jsonb
       OR NEW.contract IS DISTINCT FROM private.lf_operation_revision_material_v1(NEW.component_code)
    THEN RAISE EXCEPTION 'OPERATION_REVISION_ARCHIVE_PREIMAGE_MISMATCH:%',NEW.component_code; END IF;
    RETURN NEW;
  END IF;
  IF private.lf_component_type_bound_v1(NEW.component_type) IS NULL THEN
    RAISE EXCEPTION 'LF_COMPONENT_TYPE_UNKNOWN:%', NEW.component_type;
  END IF;
  CASE NEW.component_type
    WHEN 'EVALUATOR' THEN ok := private.lf_evaluator_implementation_valid_v1(NEW.implementation);
    WHEN 'FACT_PRODUCER' THEN ok := private.lf_fact_producer_implementation_valid_v1(NEW.implementation);
  END CASE;
  IF ok IS NOT TRUE THEN RAISE EXCEPTION 'LF_COMPONENT_IMPLEMENTATION_INVALID:%', NEW.component_code; END IF;
  IF private.lf_component_contract_v1(NEW.component_type, NEW.component_code) IS DISTINCT FROM NEW.contract THEN
    RAISE EXCEPTION 'LF_COMPONENT_CONTRACT_NOT_LIVE:%', NEW.component_code;
  END IF;
  RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION private.lf_component_resolve_pins_v1(p_type text, p_payload jsonb, p_pins jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE pinned record; implementation jsonb; resolved_activation bigint;
BEGIN
 IF private.lf_component_type_bound_v1(p_type) IS NULL THEN RETURN NULL; END IF;
 FOR pinned IN SELECT key AS component_code,value::bigint AS activation_id FROM jsonb_each_text(p_pins)
 LOOP
  IF NOT EXISTS(SELECT 1 FROM private.lf_component_activations_v1 a
    WHERE a.activation_id=pinned.activation_id AND a.component_type=p_type AND a.component_code=pinned.component_code)
  THEN RETURN NULL; END IF;
  resolved_activation:=private.lf_component_successor_activation_v1(pinned.activation_id);
  SELECT r.implementation INTO implementation
    FROM private.lf_component_activations_v1 a JOIN private.lf_component_revisions_v1 r
     USING(component_type,component_code,revision_sha256)
    WHERE a.activation_id=resolved_activation AND a.component_type=p_type AND a.component_code=pinned.component_code;
  IF NOT FOUND THEN RETURN NULL; END IF;
  CASE p_type WHEN 'EVALUATOR' THEN p_payload:=private.lf_evaluator_apply_v1(p_payload,pinned.component_code,implementation);
 WHEN 'FACT_PRODUCER' THEN p_payload:=private.lf_fact_producer_apply_v1(p_payload,pinned.component_code,implementation);
 WHEN 'OPERATION_STEP' THEN p_payload:=private.lf_operation_step_apply_v1(p_payload,pinned.component_code,implementation);
 WHEN 'SKILL' THEN p_payload:=private.lf_skill_component_apply_v1(p_payload,pinned.component_code,implementation); END CASE;
  IF p_payload IS NULL THEN RETURN NULL; END IF;
 END LOOP;
 RETURN p_payload;
END $function$;

INSERT INTO private.lf_component_types_v1
(component_type,qualification_subject_type,contract_resolver,implementation_validator,consumer_scope_resolver,pin_adapter,execution_supported)
VALUES
('OPERATION_STEP','OPERATION_STEP','private.lf_operation_step_contract_v1(text)'::regprocedure,'private.lf_operation_step_implementation_valid_v1(jsonb)'::regprocedure,'private.lf_operation_step_scope_v1(text)'::regprocedure,'private.lf_operation_step_apply_v1(jsonb,text,jsonb)'::regprocedure,true),
('SKILL','SKILL','private.lf_skill_component_contract_v1(text)'::regprocedure,'private.lf_skill_component_implementation_valid_v1(jsonb)'::regprocedure,'private.lf_skill_component_scope_v1(text)'::regprocedure,'private.lf_skill_component_apply_v1(jsonb,text,jsonb)'::regprocedure,true);

REVOKE ALL ON FUNCTION private.lf_operation_step_material_v1(text),private.lf_skill_component_material_v1(text),
 private.lf_creator_component_source_v1(text,text),private.lf_creator_component_binding_report_v1(text),
 private.lf_creator_component_validation_report_v1(text,text,jsonb,jsonb),private.lf_creator_component_apply_v1(text,jsonb,text,jsonb),
 private.lf_operation_step_contract_v1(text),private.lf_operation_step_scope_v1(text),private.lf_operation_step_implementation_valid_v1(jsonb),
 private.lf_operation_step_apply_v1(jsonb,text,jsonb),private.lf_skill_component_contract_v1(text),
 private.lf_skill_component_scope_v1(text),private.lf_skill_component_implementation_valid_v1(jsonb),
 private.lf_skill_component_apply_v1(jsonb,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
