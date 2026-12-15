-- L08.2 step 1: register the base producer without changing its installed code.
-- Qualification and activation are distinct existing Train actions; no synthetic receipts.
BEGIN;
ALTER TABLE public.lf_qualification_receipts DROP CONSTRAINT lf_qualification_receipts_subject_type_check,
 ADD CONSTRAINT lf_qualification_receipts_subject_type_check CHECK (subject_type IN ('OPERATION','STRATEGY','CONTROL_SYSTEM','PERFIL','EVALUATOR','CAPABILITY','FACT_PRODUCER'));
ALTER TABLE public.lf_test_requirement_bindings DROP CONSTRAINT lf_test_requirement_bindings_subject_type_check,
 ADD CONSTRAINT lf_test_requirement_bindings_subject_type_check CHECK (subject_type IN ('OPERATION','STRATEGY','PERFIL','EVALUATOR','CAPABILITY','FACT_PRODUCER'));

CREATE FUNCTION private.lf_fact_producer_contract_v1(p_code text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT CASE WHEN p_code='public.lf_execution_facts_v1(text,text)'
 AND to_regprocedure(p_code) IS NOT NULL THEN
 jsonb_build_object('schema','LF_FACT_PRODUCER_CONTRACT_V1','interface_major',1,
 'input',jsonb_build_object('execution_id','text','stage','nullable text'),
 'output',jsonb_build_object('schema_version','LF_EXECUTION_FACTS_V1','resolved','object','unknown','null','additive_fields',true),
 'authority','READ_ONLY_NO_EFFECT','consumers',jsonb_build_array(jsonb_build_object('consumer_ref','D03_FACT_MATERIALIZER')))
 END
$fn$;

CREATE FUNCTION private.lf_fact_producer_scope_v1(p_code text) RETURNS text
LANGUAGE sql STABLE SET search_path=pg_catalog,private AS $fn$
 SELECT CASE WHEN private.lf_fact_producer_contract_v1(p_code) IS NOT NULL THEN 'HARNESS_FACT_PRODUCTION' END
$fn$;

CREATE FUNCTION private.lf_fact_producer_implementation_valid_v1(p_implementation jsonb) RETURNS boolean
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT coalesce(jsonb_typeof(p_implementation)='object'
 AND p_implementation-ARRAY['entrypoint','definition_sha256']='{}'::jsonb
 AND p_implementation->>'entrypoint'='public.lf_execution_facts_v1(text,text)'
 AND p_implementation->>'definition_sha256'=encode(sha256(convert_to(pg_get_functiondef(to_regprocedure('public.lf_execution_facts_v1(text,text)')),'UTF8')),'hex'),false)
$fn$;

CREATE FUNCTION private.lf_fact_producer_apply_v1(p_payload jsonb,p_code text,p_implementation jsonb) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path=pg_catalog,private AS $fn$
BEGIN
 IF private.lf_fact_producer_contract_v1(p_code) IS NULL
 OR private.lf_fact_producer_implementation_valid_v1(p_implementation) IS NOT TRUE
 OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
 OR p_payload-ARRAY['execution_id','stage']<>'{}'::jsonb
 OR jsonb_typeof(p_payload->'execution_id') IS DISTINCT FROM 'string'
 OR nullif(btrim(p_payload->>'execution_id'),'') IS NULL
 OR (p_payload ? 'stage' AND jsonb_typeof(p_payload->'stage') NOT IN ('string','null'))
 THEN RETURN NULL; END IF;
 RETURN public.lf_execution_facts_v1(p_payload->>'execution_id',p_payload->>'stage');
END $fn$;

-- Extend existing static dispatch; fail on missing/ambiguous preimages.
-- Keep all other code, owner, ACL and existing OPERATION handling unchanged.
DO $dispatch$
DECLARE r record; def0 text; changed0 text;
BEGIN
 FOR r IN SELECT * FROM (VALUES
 ('private.lf_component_type_bound_v1(text)', $old$  RAISE EXCEPTION 'LF_COMPONENT_DISPATCH_UNBOUND:%', p_type;$old$,
 $new$  IF p_type='FACT_PRODUCER'
 AND t.contract_resolver='private.lf_fact_producer_contract_v1(text)'::regprocedure
 AND t.implementation_validator='private.lf_fact_producer_implementation_valid_v1(jsonb)'::regprocedure
 AND t.consumer_scope_resolver='private.lf_fact_producer_scope_v1(text)'::regprocedure
 AND t.pin_adapter='private.lf_fact_producer_apply_v1(jsonb,text,jsonb)'::regprocedure THEN RETURN true; END IF;
  RAISE EXCEPTION 'LF_COMPONENT_DISPATCH_UNBOUND:%', p_type;$new$),
 ('private.lf_component_contract_v1(text,text)', $old$WHEN 'EVALUATOR' THEN RETURN private.lf_evaluator_contract_v1(p_code);$old$,
 $new$WHEN 'EVALUATOR' THEN RETURN private.lf_evaluator_contract_v1(p_code);
    WHEN 'FACT_PRODUCER' THEN RETURN private.lf_fact_producer_contract_v1(p_code);$new$),
 ('private.lf_component_scope_v1(text,text)', $old$WHEN 'EVALUATOR' THEN RETURN private.lf_evaluator_scope_v1(p_code);$old$,
 $new$WHEN 'EVALUATOR' THEN RETURN private.lf_evaluator_scope_v1(p_code);
    WHEN 'FACT_PRODUCER' THEN RETURN private.lf_fact_producer_scope_v1(p_code);$new$),
 ('private.lf_component_revision_admit_v1()', $old$WHEN 'EVALUATOR' THEN ok := private.lf_evaluator_implementation_valid_v1(NEW.implementation);$old$,
 $new$WHEN 'EVALUATOR' THEN ok := private.lf_evaluator_implementation_valid_v1(NEW.implementation);
    WHEN 'FACT_PRODUCER' THEN ok := private.lf_fact_producer_implementation_valid_v1(NEW.implementation);$new$),
 ('private.lf_component_resolve_pins_v1(text,jsonb,jsonb)', $old$WHEN 'EVALUATOR' THEN p_payload:=private.lf_evaluator_apply_v1(p_payload,pinned.component_code,implementation);$old$,
 $new$WHEN 'EVALUATOR' THEN p_payload:=private.lf_evaluator_apply_v1(p_payload,pinned.component_code,implementation);
 WHEN 'FACT_PRODUCER' THEN p_payload:=private.lf_fact_producer_apply_v1(p_payload,pinned.component_code,implementation);$new$)
 ) AS x(signature,old_text,new_text)
 LOOP
  def0:=pg_get_functiondef(to_regprocedure(r.signature));
  IF def0 IS NULL OR (length(def0)-length(replace(def0,r.old_text,'')))/length(r.old_text)<>1
  THEN RAISE EXCEPTION 'FACT_PRODUCER_DISPATCH_PREIMAGE_MISMATCH:%',r.signature; END IF;
  changed0:=replace(def0,r.old_text,r.new_text);
  EXECUTE changed0;
 END LOOP;
END $dispatch$;

INSERT INTO private.lf_component_types_v1
 (component_type,qualification_subject_type,contract_resolver,implementation_validator,consumer_scope_resolver,pin_adapter,execution_supported)
 VALUES ('FACT_PRODUCER','FACT_PRODUCER','private.lf_fact_producer_contract_v1(text)'::regprocedure,
 'private.lf_fact_producer_implementation_valid_v1(jsonb)'::regprocedure,'private.lf_fact_producer_scope_v1(text)'::regprocedure,
 'private.lf_fact_producer_apply_v1(jsonb,text,jsonb)'::regprocedure,true);

INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
 SELECT 'FACT_PRODUCER',p.code,private.lf_fact_producer_contract_v1(p.code),
 jsonb_build_object('entrypoint',p.code,'definition_sha256',encode(sha256(convert_to(pg_get_functiondef(to_regprocedure(p.code)),'UTF8')),'hex'))
 FROM (VALUES ('public.lf_execution_facts_v1(text,text)')) p(code);

-- Existing activation entrypoint, with no authority bypass. The caller must
-- supply the exact revision's accredited receipt and ACTIVATE Train execution.
CREATE FUNCTION private.lf_fact_producer_activate_v1(p_code text,p_revision text,p_qualification uuid,p_train text) RETURNS bigint
LANGUAGE sql SET search_path=pg_catalog,private AS $fn$
 SELECT private.lf_component_activate_v1('FACT_PRODUCER',p_code,p_revision,p_qualification,p_train)
$fn$;

REVOKE ALL ON FUNCTION private.lf_fact_producer_contract_v1(text),
 private.lf_fact_producer_scope_v1(text),private.lf_fact_producer_implementation_valid_v1(jsonb),
 private.lf_fact_producer_apply_v1(jsonb,text,jsonb),private.lf_fact_producer_activate_v1(text,text,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- L08.2 step 2: additive coverage, distinct executable identity.
-- The original public producer and its historical fingerprint remain intact.
CREATE FUNCTION private.lf_execution_facts_minor_v1(p_execution_id text,p_stage text) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path=pg_catalog,private AS $minor$
DECLARE f jsonb;
BEGIN
 f:=public.lf_execution_facts_v1(p_execution_id,p_stage);
 IF f->>'outcome' IS DISTINCT FROM 'RESOLVED' THEN RETURN f; END IF;
 f:=jsonb_set(f,'{resolved,canonical_terminal_readback_present}',
   coalesce(f#>'{continuity_readback,terminal,canonical_terminal_readback}','null'::jsonb),true);
 RETURN jsonb_set(f,'{resolved_count}',to_jsonb((SELECT count(*) FROM jsonb_each(f->'resolved') x WHERE x.value<>'null'::jsonb)));
END $minor$;

CREATE OR REPLACE FUNCTION private.lf_fact_producer_implementation_valid_v1(p_implementation jsonb) RETURNS boolean
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT coalesce(jsonb_typeof(p_implementation)='object'
 AND p_implementation-ARRAY['entrypoint','definition_sha256']='{}'::jsonb
 AND p_implementation->>'entrypoint' IN ('public.lf_execution_facts_v1(text,text)','private.lf_execution_facts_minor_v1(text,text)')
 AND p_implementation->>'definition_sha256'=encode(sha256(convert_to(pg_get_functiondef(to_regprocedure(p_implementation->>'entrypoint')),'UTF8')),'hex'),false)
$fn$;

CREATE OR REPLACE FUNCTION private.lf_fact_producer_apply_v1(p_payload jsonb,p_code text,p_implementation jsonb) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path=pg_catalog,private AS $fn$
BEGIN
 IF private.lf_fact_producer_contract_v1(p_code) IS NULL
 OR private.lf_fact_producer_implementation_valid_v1(p_implementation) IS NOT TRUE
 OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
 OR p_payload-ARRAY['execution_id','stage']<>'{}'::jsonb
 OR jsonb_typeof(p_payload->'execution_id') IS DISTINCT FROM 'string'
 OR nullif(btrim(p_payload->>'execution_id'),'') IS NULL
 OR (p_payload ? 'stage' AND jsonb_typeof(p_payload->'stage') NOT IN ('string','null'))
 THEN RETURN NULL; END IF;
 CASE p_implementation->>'entrypoint'
 WHEN 'public.lf_execution_facts_v1(text,text)' THEN
  RETURN public.lf_execution_facts_v1(p_payload->>'execution_id',p_payload->>'stage');
 WHEN 'private.lf_execution_facts_minor_v1(text,text)' THEN
  RETURN private.lf_execution_facts_minor_v1(p_payload->>'execution_id',p_payload->>'stage');
 ELSE RETURN NULL;
 END CASE;
END $fn$;

INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
 SELECT 'FACT_PRODUCER',p.code,private.lf_fact_producer_contract_v1(p.code),
 jsonb_build_object('entrypoint',p.entrypoint,'definition_sha256',encode(sha256(convert_to(pg_get_functiondef(to_regprocedure(p.entrypoint)),'UTF8')),'hex'))
 FROM (VALUES ('public.lf_execution_facts_v1(text,text)','private.lf_execution_facts_minor_v1(text,text)')) p(code,entrypoint);

-- Publish the compatible edge atomically with the existing governed activation.
-- L09's trigger requires pair-specific positive/negative qualification evidence.
CREATE FUNCTION private.lf_fact_producer_activate_successor_v1(p_code text,p_revision text,p_qualification uuid,p_train text,p_predecessor bigint) RETURNS bigint
LANGUAGE plpgsql SET search_path=pg_catalog,private AS $fn$
DECLARE a bigint;
BEGIN
 a:=private.lf_fact_producer_activate_v1(p_code,p_revision,p_qualification,p_train);
 INSERT INTO private.lf_component_succession_v1(predecessor_activation_id,successor_activation_id,disposition)
 VALUES(p_predecessor,a,'COMPATIBLE');
 RETURN a;
END $fn$;
REVOKE ALL ON FUNCTION private.lf_execution_facts_minor_v1(text,text),
 private.lf_fact_producer_activate_successor_v1(text,text,uuid,text,bigint)
 FROM PUBLIC,anon,authenticated,service_role;


-- L08.2 step 3: anchor D03 to the producer digest already bound to the
-- admitted operation/step/event contract. Never capture the latest activation.
CREATE FUNCTION private.lf_fact_producer_resolve_declared_v1(p_binding jsonb,p_payload jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path=pg_catalog,private AS $resolve$
DECLARE code0 text; anchor0 bigint; count0 bigint;
BEGIN
 IF p_binding->>'state' IS DISTINCT FROM 'DECLARATION_VERIFIED'
 OR coalesce(p_binding->>'producer_definition_sha256','') !~ '^[0-9a-f]{64}$'
 THEN RETURN NULL; END IF;
 code0:=CASE p_binding->>'producer_ref'
 WHEN 'lf_execution_facts_v1(text,text)' THEN 'public.lf_execution_facts_v1(text,text)'
 ELSE p_binding->>'producer_ref' END;
 SELECT count(*),min(a.activation_id) INTO count0,anchor0
 FROM private.lf_component_activations_v1 a
 JOIN private.lf_component_revisions_v1 r USING(component_type,component_code,revision_sha256)
 WHERE a.component_type='FACT_PRODUCER' AND a.component_code=code0
 AND a.consumer_scope='HARNESS_FACT_PRODUCTION'
 AND r.implementation->>'entrypoint'=code0
 AND r.implementation->>'definition_sha256'=p_binding->>'producer_definition_sha256'
 AND NOT EXISTS(SELECT 1 FROM private.lf_component_succession_v1 s
   WHERE s.successor_activation_id=a.activation_id AND s.disposition='COMPATIBLE');
 IF count0<>1 OR private.lf_component_pin_valid_v1(anchor0) IS NOT TRUE THEN RETURN NULL; END IF;
 RETURN private.lf_component_resolve_pins_v1('FACT_PRODUCER',p_payload,jsonb_build_object(code0,anchor0));
END $resolve$;
REVOKE ALL ON FUNCTION private.lf_fact_producer_resolve_declared_v1(jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- Forward-only replacement of the deployed 20261215163000 materializer.
-- Preserve the sealed context, receipt digest, owner, ACL and all generic paths.
DO $d03$
DECLARE oid0 regprocedure; before0 text; after0 text;
 old0 text:=$old$rb:=public.lf_execution_facts_v1(p_execution_id,ctx#>>'{stage,lifecycle_stage}');$old$;
 new0 text:=$new$rb:=private.lf_fact_producer_resolve_declared_v1(b,jsonb_build_object('execution_id',p_execution_id,'stage',ctx#>>'{stage,lifecycle_stage}'));$new$;
BEGIN
 oid0:=to_regprocedure('private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)');
 before0:=pg_get_functiondef(oid0);
 IF before0 IS NULL OR position('FACT_MATERIAL_SOURCE_RECEIPT_NOT_UNIQUE' in before0)=0
 OR (length(before0)-length(replace(before0,old0,'')))/length(old0)<>1
 THEN RAISE EXCEPTION 'FACT_PRODUCER_D03_PREIMAGE_MISMATCH'; END IF;
 after0:=replace(before0,old0,new0);
 EXECUTE after0;
END $d03$;

COMMIT;
