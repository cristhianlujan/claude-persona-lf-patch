-- P4. Candidate only. No promotion, new authority or effect.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_d06_live_validation_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'D06_P4_TRAIN_AUTHORITY_REQUIRED' USING HINT='Recover the exact authorized Train execution.'; END IF;
END $authority$;
DO $preflight$
BEGIN
 IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
     WHERE oid=to_regprocedure('public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)'))
    IS DISTINCT FROM '337ea2b8c8cf1773d461bef5bd10694b45c0a58ad10dea1dd77671d3c0073bda'
 THEN RAISE EXCEPTION 'D06_P4_PREDECESSOR_DRIFT' USING HINT='Reconcile the current transition body and rerun the full regression.'; END IF;
END $preflight$;

-- Extend both qualification boundaries without dropping any R02 subjects.
ALTER TABLE public.lf_qualification_receipts DROP CONSTRAINT lf_qualification_receipts_subject_type_check,
 ADD CONSTRAINT lf_qualification_receipts_subject_type_check CHECK (subject_type IN ('OPERATION','STRATEGY','CONTROL_SYSTEM','PERFIL','EVALUATOR','CAPABILITY','FACT_PRODUCER','OPERATION_STEP','SKILL','VALIDATOR'));
ALTER TABLE public.lf_test_requirement_bindings DROP CONSTRAINT lf_test_requirement_bindings_subject_type_check,
 ADD CONSTRAINT lf_test_requirement_bindings_subject_type_check CHECK (subject_type IN ('OPERATION','STRATEGY','PERFIL','EVALUATOR','CAPABILITY','FACT_PRODUCER','OPERATION_STEP','SKILL','VALIDATOR'));

-- The fact code is the component key. A published rule pins the exact revision
-- in fact_resolver_refs. No activation or publication is implied by registration.
INSERT INTO plataforma.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES
 ('live_evidence_valid','boolean','ninguna','Forma G05 del payload para el esquema del paso registrado.'),
 ('live_transition_valid','boolean','ninguna','Guarda estructural existente para esta transición.'),
 ('live_step_pin_valid','boolean','ninguna','Coincidencia del contrato del paso con el pin de admisión.');
INSERT INTO plataforma.nucleo_familia_vocabulario(familia,hecho,origen)
 SELECT 'TESTING_OBLIGATIONS',codigo,'CURADO' FROM plataforma.nucleo_hechos
 WHERE codigo IN ('live_evidence_valid','live_transition_valid','live_step_pin_valid');
INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion) VALUES
 ('TESTING_OBLIGATIONS_LIVE_SHAPE','MODULO.D06','Evidencia de paso inválida','Corregir el payload según el esquema G05 del paso y revalidar.'),
 ('TESTING_OBLIGATIONS_LIVE_TRANSITION','MODULO.D06','Guarda de transición fallida','Resolver los códigos de la guarda estructural y revalidar el mismo paso.'),
 ('TESTING_OBLIGATIONS_LIVE_PIN','MODULO.D06','Pin de paso no acreditado','Reconciliar el contrato con el pin de admisión.'),
 ('TESTING_OBLIGATIONS_LIVE_UNAVAILABLE','MODULO.D06','Validador no disponible','Recuperar el hecho, esquema, interfaz y revisión activa fijada y revalidar.'),
 ('TESTING_OBLIGATIONS_LIVE_PLAN','MODULO.D06','Plan no verificable','Releer el contexto y el paquete exacto del nodo sin sustituir el pin.'),
 ('TESTING_OBLIGATIONS_LIVE_ERROR','MODULO.D06','Excepción de validación','Reparar el dominio indicado y repetir la validación del mismo paso.');

CREATE FUNCTION private.lf_validator_contract_v1(p_code text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT jsonb_build_object('interface','LF_DETERMINISTIC_VALIDATOR_V1','fact',h.codigo,
   'type',h.tipo_dato,'consumers',jsonb_build_array(jsonb_build_object('consumer_ref','MODULO.D06')))
 FROM plataforma.nucleo_hechos h WHERE h.codigo=p_code AND tipo_dato='boolean'
$$;
CREATE FUNCTION private.lf_validator_scope_v1(p_code text) RETURNS text
LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT 'MODULO.D06' WHERE private.lf_validator_contract_v1(p_code) IS NOT NULL
$$;
-- Static signature and definition. Even a changed body under the same OID
-- requires an explicit new revision before use.
CREATE FUNCTION private.lf_validator_descriptor_v1(p_code text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT jsonb_build_object('interface','LF_DETERMINISTIC_VALIDATOR_V1','fact',p_code,
   'signature',v.signature,'definition_sha256',encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex'))
 FROM (VALUES
   ('live_evidence_valid','private.fn_lf_typed_evidence_payload_valid_v3(text,jsonb)','boolean'::regtype),
   ('live_transition_valid','public.lf_execution_step_transition_check_v1(text,text,text,jsonb)','jsonb'::regtype),
   ('live_step_pin_valid','public.lf_execution_stage_context_v1(text,text,text)','jsonb'::regtype)
 ) v(fact,signature,return_type)
 JOIN pg_proc p ON p.oid=to_regprocedure(v.signature) AND p.prokind='f' AND p.prorettype=v.return_type
 WHERE v.fact=p_code
$$;
CREATE FUNCTION private.lf_validator_implementation_valid_v1(p_implementation jsonb) RETURNS boolean
LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT coalesce(p_implementation=private.lf_validator_descriptor_v1(p_implementation->>'fact'),false)
$$;
CREATE FUNCTION private.lf_validator_apply_v1(p_payload jsonb,p_code text,p_implementation jsonb) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT p_payload||jsonb_build_object(p_code,p_implementation)
 WHERE p_code=p_implementation->>'fact' AND private.lf_validator_implementation_valid_v1(p_implementation)
$$;
REVOKE ALL ON FUNCTION private.lf_validator_contract_v1(text),private.lf_validator_scope_v1(text),
 private.lf_validator_descriptor_v1(text),private.lf_validator_implementation_valid_v1(jsonb),
 private.lf_validator_apply_v1(jsonb,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- Minor extension of the current static dispatchers (including Creator R02).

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
  IF p_type='VALIDATOR'
     AND t.qualification_subject_type='VALIDATOR'
     AND t.contract_resolver='private.lf_validator_contract_v1(text)'::regprocedure
     AND t.implementation_validator='private.lf_validator_implementation_valid_v1(jsonb)'::regprocedure
     AND t.consumer_scope_resolver='private.lf_validator_scope_v1(text)'::regprocedure
     AND t.pin_adapter='private.lf_validator_apply_v1(jsonb,text,jsonb)'::regprocedure THEN RETURN true; END IF;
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
    WHEN 'VALIDATOR' THEN RETURN private.lf_validator_contract_v1(p_code);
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
    WHEN 'VALIDATOR' THEN RETURN private.lf_validator_scope_v1(p_code);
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
    WHEN 'VALIDATOR' THEN ok := private.lf_validator_implementation_valid_v1(NEW.implementation)
      AND NEW.implementation->>'fact'=NEW.component_code AND NEW.contract->>'fact'=NEW.component_code;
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
 WHEN 'VALIDATOR' THEN p_payload:=private.lf_validator_apply_v1(p_payload,pinned.component_code,implementation);
 WHEN 'SKILL' THEN p_payload:=private.lf_skill_component_apply_v1(p_payload,pinned.component_code,implementation); END CASE;
  IF p_payload IS NULL THEN RETURN NULL; END IF;
 END LOOP;
 RETURN p_payload;
END $function$;

CREATE OR REPLACE FUNCTION private.lf_component_base_revoked_v1(p_type text, p_scope text, p_payload jsonb, p_pins jsonb) RETURNS text
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, private AS $fn$
DECLARE
  r record;
  applied jsonb;
BEGIN
  IF private.lf_component_type_bound_v1(p_type) IS NULL OR p_payload IS NULL THEN RETURN NULL; END IF;
  FOR r IN SELECT v.component_code, v.revision_sha256, v.implementation FROM private.lf_component_revisions_v1 v
            WHERE v.component_type = p_type AND private.lf_component_scope_v1(p_type, v.component_code) = p_scope
              AND NOT (coalesce(p_pins, '{}'::jsonb) ? v.component_code)
              AND private.lf_component_revision_revoked_v1(p_type, v.component_code, v.revision_sha256)
            ORDER BY v.component_code, v.revision_sha256
  LOOP
    CASE p_type
      WHEN 'VALIDATOR' THEN applied := private.lf_validator_apply_v1(p_payload,r.component_code,r.implementation);
      WHEN 'EVALUATOR' THEN applied := private.lf_evaluator_apply_v1(p_payload, r.component_code, r.implementation);
    END CASE;
    IF applied IS NOT DISTINCT FROM p_payload THEN RETURN r.component_code; END IF;
  END LOOP;
  RETURN NULL;
END $fn$;

INSERT INTO private.lf_component_types_v1
(component_type,qualification_subject_type,contract_resolver,implementation_validator,consumer_scope_resolver,pin_adapter,execution_supported)
VALUES ('VALIDATOR','VALIDATOR','private.lf_validator_contract_v1(text)'::regprocedure,
 'private.lf_validator_implementation_valid_v1(jsonb)'::regprocedure,'private.lf_validator_scope_v1(text)'::regprocedure,
 'private.lf_validator_apply_v1(jsonb,text,jsonb)'::regprocedure,true);
INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
 SELECT 'VALIDATOR',fact,private.lf_validator_contract_v1(fact),private.lf_validator_descriptor_v1(fact)
 FROM unnest(ARRAY['live_evidence_valid','live_transition_valid','live_step_pin_valid']) fact;

CREATE FUNCTION private.lf_d06_validator_resolve_v1(fact text,ref text,basis text) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $$
DECLARE a record; impl jsonb;
BEGIN
 SELECT x.activation_id,r.contract_sha256,r.revision_sha256,r.implementation INTO a
 FROM private.lf_component_activations_v1 x JOIN private.lf_component_revisions_v1 r
 USING(component_type,component_code,revision_sha256)
 WHERE x.component_type='VALIDATOR' AND x.component_code=fact
 AND x.consumer_scope=private.lf_component_scope_v1('VALIDATOR',fact)
 AND (basis='CURRENT' OR ref='VALIDATOR/'||fact||'/'||r.revision_sha256)
 AND r.contract=private.lf_component_contract_v1('VALIDATOR',fact)
 AND (basis='PINNED' OR x.activation_id=(SELECT max(y.activation_id) FROM private.lf_component_activations_v1 y
      WHERE y.component_type=x.component_type AND y.component_code=x.component_code AND y.consumer_scope=x.consumer_scope))
 AND r.contract_sha256=private.lf_component_digest_v1(r.contract)
 AND r.revision_sha256=private.lf_component_revision_digest_v1('VALIDATOR',fact,r.contract,r.implementation)
 ORDER BY x.activation_id DESC LIMIT 1;
 IF NOT FOUND OR ref IS DISTINCT FROM 'VALIDATOR/'||fact||'/'||a.revision_sha256
 OR private.lf_component_pin_valid_v1(a.activation_id) IS NOT TRUE
 OR (basis='CURRENT' AND private.lf_component_activation_current_v1(a.activation_id) IS NOT TRUE)
 THEN RETURN NULL; END IF;
 -- Historical rules cannot silently switch even to a compatible replacement.
 IF basis='PINNED' THEN
   impl:=private.lf_validator_apply_v1('{}',fact,a.implementation);
 ELSE
   impl:=private.lf_component_resolve_pins_v1('VALIDATOR','{}',jsonb_build_object(fact,a.activation_id));
 END IF;
 IF (impl->fact) IS DISTINCT FROM a.implementation THEN RETURN NULL; END IF;
 RETURN to_jsonb(a);
END $$;

CREATE FUNCTION private.lf_d06_validation_plan_v1(p_execution_id text,p_step_id text,p_event text)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $$
DECLARE ctx jsonb; st private.lf_lifecycle_stages_v1; node0 text; module0 text; schema0 text;
 at0 timestamptz:=statement_timestamp(); pin0 jsonb; pkg jsonb; moment jsonb; item jsonb;
 v record; g jsonb; groups0 jsonb; pair record; resolved jsonb; refs jsonb; disposition0 text;
 mode0 text; entry jsonb; plan0 jsonb; sets jsonb:='{"DUE":[],"SHADOW":[],"NOT_APPLICABLE":[]}';
BEGIN
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 SELECT * INTO STRICT st FROM private.lf_lifecycle_stages_v1
 WHERE stage=private.lf_step_stage_v1(ctx->>'operation_code',p_step_id);
 node0:=st.nucleo_nodo;
 IF ctx#>>'{harness,step_contract_pin_match}'='false' THEN RAISE EXCEPTION 'STEP_PIN_DRIFT'; END IF;
 IF ctx->>'state' IS DISTINCT FROM 'PRESENT' OR ctx#>>'{stage,lifecycle_stage}' IS DISTINCT FROM st.stage
 OR ctx#>>'{stage,step_id}' IS DISTINCT FROM p_step_id OR ctx->>'execution_id' IS DISTINCT FROM p_execution_id
 OR ctx#>>'{event,state}' IS DISTINCT FROM 'PRESENT' OR ctx#>>'{harness,lifecycle_contract_state}' IS DISTINCT FROM 'DECLARED' THEN
   RETURN jsonb_build_object('state','UNRESOLVED','effect_authority',false);
 END IF;
 moment:=jsonb_build_object('operation_code',ctx->>'operation_code','operation_revision_sha256',ctx->'operation_revision_sha256',
   'lifecycle_stage',st.stage,'event_contract_ref',ctx#>'{event,contract_ref}',
   'event_contract_sha256',ctx#>'{event,contract_sha256}','event_contract_version',ctx#>'{event,contract_version}',
   'effect_scope',CASE WHEN st.effect_stage THEN 'EFFECT' ELSE 'NO_EFFECT' END,'domain',ctx->'domain',
   'harness_action',p_event,'occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1');
 -- Only the registered step/event can narrow a stage or choose among its schemas.
 SELECT c.output_payload->>'nucleo_nodo',CASE WHEN (c.output_payload ? 'evidence_schema_version') THEN
   CASE WHEN (c.output_payload->>'evidence_schema_version')=ANY(e.allowed_evidence_schemas)
     THEN c.output_payload->>'evidence_schema_version' END ELSE
   CASE WHEN cardinality(e.allowed_evidence_schemas)=1 THEN e.allowed_evidence_schemas[1] END END
 INTO STRICT module0,schema0 FROM public.lf_operation_step_contracts c
 LEFT JOIN private.lf_event_type_contracts_v2 e ON e.event_type=ctx#>>'{event,event_code}' AND e.active
   AND e.contract_sha256=ctx#>>'{event,contract_sha256}' AND e.contract_version::text=ctx#>>'{event,contract_version}'
 WHERE c.operation_code=ctx->>'operation_code' AND c.step_id=p_step_id
 AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT') AND c.contract_code=ctx#>>'{stage,contract_code}';
 IF st.normative_basis='PINNED' THEN
   pin0:=private.lf_harness_normative_reference_readback_v1(p_execution_id,st.stage);
   IF pin0->>'state' IS DISTINCT FROM 'PINNED_REFERENCES_RESOLVED' THEN
     RETURN jsonb_build_object('state','PIN_UNRESOLVED','reason',pin0->>'reason','effect_authority',false);
   END IF;
   IF ctx#>>'{harness,step_contract_pin_match}' IS DISTINCT FROM 'true'
   OR (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256
      IS DISTINCT FROM ctx->>'operation_revision_sha256' THEN RAISE EXCEPTION 'OPERATION_PIN_DRIFT'; END IF;
   at0:=(pin0#>>'{manifest,at_utc}')::timestamptz;
 ELSIF st.normative_basis='CURRENT' AND module0 IS NOT NULL THEN
   SELECT codigo INTO STRICT node0 FROM plataforma.nucleo_nodos
    WHERE codigo=module0 AND padre=st.nucleo_nodo AND codigo LIKE 'MODULO.%';
 END IF;
 IF NOT EXISTS(SELECT FROM plataforma.nucleo_nodos WHERE codigo=node0) THEN RAISE EXCEPTION 'NODE_UNKNOWN'; END IF;
 pkg:=plataforma.nucleo_consumo_paquete_v1(node0,at0,moment);
 IF pkg->>'status' IS DISTINCT FROM 'COMPOSED' OR pkg#>>'{manifest,node_ref}' IS DISTINCT FROM node0
 OR pkg->>'digest' IS DISTINCT FROM private.lf_sha256_jsonb_v1(pkg->'manifest')
 OR plataforma.nucleo_consumo_paquete_releer_v1(pkg->'manifest',pkg->>'digest')->>'status' IS DISTINCT FROM 'REPLAYABLE_REFERENCES'
 THEN RAISE EXCEPTION 'PACKAGE_UNVERIFIED'; END IF;
 IF pin0 IS NOT NULL AND (SELECT jsonb_agg(r-ARRAY['applicability','disposition'] ORDER BY r->>'rule_code')
    FROM jsonb_array_elements(pin0#>'{manifest,rules}') r) IS DISTINCT FROM
   (SELECT jsonb_agg(r-ARRAY['applicability','disposition'] ORDER BY r->>'rule_code')
    FROM jsonb_array_elements(pkg#>'{manifest,rules}') r) THEN RAISE EXCEPTION 'PIN_DRIFT'; END IF;
 FOR item IN SELECT DISTINCT value FROM jsonb_array_elements(pkg#>'{manifest,rules}') ORDER BY value LOOP
   SELECT condicion,ficha,efecto INTO STRICT v FROM plataforma.nucleo_regla_versiones
    WHERE regla=item->>'rule_code' AND version=(item->>'revision')::int AND estado='PUBLICADA';
   groups0:=item->'disposition';
   IF item#>>'{disposition,reason}'='BEFORE_ENFORCEABLE_AT' THEN
     groups0:=plataforma.nucleo_aplicabilidad_grupos_v1(v.condicion,v.ficha->'aplicabilidad',moment);
   END IF;
   FOR g IN SELECT value FROM jsonb_array_elements(v.ficha#>'{aplicabilidad,groups}') LOOP
     IF NOT EXISTS(SELECT FROM jsonb_each_text(g->'fact_resolver_refs') b
       WHERE b.value LIKE 'VALIDATOR/%' OR EXISTS(SELECT FROM private.lf_component_revisions_v1 c
         WHERE c.component_type='VALIDATOR' AND c.component_code=b.key))
     THEN CONTINUE; END IF;
     SELECT x->>'disposition' INTO disposition0 FROM jsonb_array_elements(groups0->'groups') x
      WHERE x->'condition_path'=g->'condition_path';
     mode0:=CASE WHEN disposition0='NOT_DUE' THEN 'NOT_APPLICABLE'
       WHEN item#>>'{disposition,reason}'='BEFORE_ENFORCEABLE_AT' THEN 'SHADOW' ELSE 'DUE' END;
     refs:='[]';
     FOR pair IN SELECT * FROM jsonb_each_text(g->'fact_resolver_refs') ORDER BY key LOOP
       BEGIN
         resolved:=private.lf_d06_validator_resolve_v1(pair.key,pair.value,st.normative_basis);
       EXCEPTION WHEN OTHERS THEN resolved:=NULL; END;
       refs:=refs||jsonb_build_array(jsonb_build_object('fact',pair.key,'ref',pair.value,'component',resolved));
     END LOOP;
     entry:=jsonb_build_object('domain',(item->>'rule_code')||'/'||(g->'condition_path')::text,
       'rule',item-'disposition','path',g->'condition_path','node',v.ficha->>'alcance',
       'disposition',disposition0,'validators',refs,'code',v.ficha->>'codigo_resultado','effect',v.efecto);
     sets:=jsonb_set(sets,ARRAY[mode0],(sets->mode0)||jsonb_build_array(entry));
   END LOOP;
 END LOOP;
 plan0:=sets||jsonb_build_object('state','PLANNED','basis',st.normative_basis,'node',node0,
   'execution_id',p_execution_id,'step_id',p_step_id,'event',p_event,'context_sha256',private.lf_sha256_jsonb_v1(ctx),
   'package_digest',pkg->>'digest','at_utc',pkg#>>'{manifest,at_utc}','pin_digest',pin0->>'digest',
   'schema',schema0,'registry_sha256',(SELECT registry_sha256 FROM private.lf_typed_evidence_schema_registry_v3
     WHERE schema_version=schema0 AND active),'effect_authority',false);
 RETURN plan0||jsonb_build_object('digest',private.lf_sha256_jsonb_v1(plan0));
EXCEPTION WHEN OTHERS THEN
 RETURN jsonb_build_object('state','INVALID','code','TESTING_OBLIGATIONS_LIVE_PLAN','effect_authority',false);
END $$;
REVOKE ALL ON FUNCTION private.lf_d06_validation_plan_v1(text,text,text),
 private.lf_d06_validator_resolve_v1(text,text,text) FROM PUBLIC,anon,authenticated,service_role;

-- #6011 result() shape. Keep observations in a separate report so a shadow
-- failure is visible without changing the verdict of a required domain.
CREATE FUNCTION private.lf_d06_validation_run_v1(p_execution_id text,p_step_id text,p_event text,
 p_payload jsonb,p_structural jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $$
DECLARE plan0 jsonb; ctx jsonb; mode0 text; entry jsonb; validator jsonb; fact text; ok boolean;
 facts0 jsonb; rule0 jsonb; result0 jsonb; condition0 jsonb; domain0 text; code0 text;
 action0 text; decision0 text; domains0 jsonb; failures0 jsonb; missing0 jsonb; reports jsonb:='{}';
 unavailable constant text:='TESTING_OBLIGATIONS_LIVE_UNAVAILABLE';
 invalid constant text:='TESTING_OBLIGATIONS_LIVE_PLAN';
BEGIN
 plan0:=private.lf_d06_validation_plan_v1(p_execution_id,p_step_id,p_event);
 -- Historical admissions without a snapshot have only the original consumer.
 -- Never fall forward to CURRENT and never issue a validation PASS for them.
 IF plan0->>'state'='UNRESOLVED' OR (plan0->>'state'='PIN_UNRESOLVED' AND
     plan0->>'reason'='PINNED_NORMATIVE_REFERENCE_SNAPSHOT_MISSING') THEN RETURN NULL; END IF;
 IF plan0->>'state' IS DISTINCT FROM 'PLANNED'
 OR plan0->>'digest' IS DISTINCT FROM private.lf_sha256_jsonb_v1(plan0-'digest') THEN
   plan0:=plan0||'{"DUE":[{"domain":"plan"}],"SHADOW":[]}'::jsonb;
 ELSIF plan0->'DUE'='[]'::jsonb AND plan0->'SHADOW'='[]'::jsonb THEN
   RETURN NULL;
 END IF;
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 FOREACH mode0 IN ARRAY ARRAY['DUE','SHADOW'] LOOP
   domains0:='{}'; failures0:='[]'; missing0:='[]';
   FOR entry IN SELECT value FROM jsonb_array_elements(plan0->mode0) LOOP
     domain0:=entry->>'domain'; code0:=NULL; facts0:='{}'; rule0:=entry->'rule';
     BEGIN
       IF entry->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE'
       OR coalesce(jsonb_array_length(entry->'validators'),0)=0
       OR plan0->>'context_sha256' IS DISTINCT FROM private.lf_sha256_jsonb_v1(ctx) THEN code0:=invalid; END IF;
       FOR validator IN SELECT value FROM jsonb_array_elements(entry->'validators') LOOP
         fact:=validator->>'fact'; ok:=NULL;
         BEGIN
           IF validator#>>'{component,implementation,interface}'='LF_DETERMINISTIC_VALIDATOR_V1'
           AND validator#>>'{component,implementation,fact}'=fact THEN
             CASE fact
             WHEN 'live_evidence_valid' THEN
               IF plan0->>'registry_sha256' ~ '^[0-9a-f]{64}$' THEN
                 ok:=coalesce(private.fn_lf_typed_evidence_payload_valid_v3(plan0->>'schema',p_payload),false);
               END IF;
             WHEN 'live_transition_valid' THEN
               -- Reuse the exact result already obtained by the official gate.
               ok:=(p_structural->>'decision' IN ('ALLOW','ALLOW_WITH_UNDETERMINED','ALLOW_NORMATIVE_NODE_UNDECLARED')
                   AND p_structural->'codes'='[]'::jsonb);
             WHEN 'live_step_pin_valid' THEN
               ok:=ctx#>'{harness,step_contract_pin_match}'='true'::jsonb;
             ELSE ok:=NULL;
             END CASE;
           END IF;
           IF ok IS NULL THEN code0:=unavailable;
           ELSE facts0:=facts0||jsonb_build_object(fact,ok); END IF;
         EXCEPTION WHEN OTHERS THEN code0:='TESTING_OBLIGATIONS_LIVE_ERROR'; END;
       END LOOP;
       IF code0 IS NULL THEN
         IF entry->'path'='[]'::jsonb THEN
           result0:=plataforma.nucleo_evaluacion_historica_v1(rule0->>'rule_code',(rule0->>'revision')::int,
             rule0->>'digest',rule0->'parameter_refs',facts0);
           ok:=CASE WHEN result0->>'status'='HISTORICAL_EVALUATED' THEN (result0->>'result')::boolean END;
         ELSE
           -- Use the official parameter substitution on each disjoint OR group.
           condition0:=(plataforma.nucleo_detalle_historico_v1(rule0->>'rule_code',
             (rule0->>'revision')::int,rule0->>'digest')->'condition')#>ARRAY(SELECT jsonb_array_elements_text(entry->'path'));
           condition0:=plataforma.nucleo_condicion_parametros_fijados_v1(condition0,rule0->'parameter_refs');
           ok:=plataforma.nucleo_eval_v1(condition0,facts0)::boolean;
         END IF;
         IF ok IS NULL THEN code0:=invalid;
         ELSIF ok THEN code0:=coalesce(entry->>'code',invalid); END IF;
       END IF;
     EXCEPTION WHEN OTHERS THEN code0:='TESTING_OBLIGATIONS_LIVE_ERROR'; END;
     IF code0 IS NOT NULL THEN
       SELECT accion INTO action0 FROM plataforma.nucleo_errores WHERE codigo=code0;
       IF nullif(btrim(action0),'') IS NULL THEN
         code0:=unavailable;
         SELECT accion INTO STRICT action0 FROM plataforma.nucleo_errores WHERE codigo=code0;
       END IF;
       IF code0 IN (unavailable,invalid,'TESTING_OBLIGATIONS_LIVE_ERROR') THEN
         missing0:=missing0||to_jsonb(domain0);
       END IF;
       failures0:=failures0||jsonb_build_array(jsonb_build_object('domain',domain0,'code',code0,
         'action',action0,'detail',jsonb_build_object('action',action0)));
       IF mode0='DUE' THEN
         -- No passive wait: only P3b owns the bounded reconsultation port.
         decision0:=CASE WHEN decision0='BLOQUEAR' OR entry->>'effect'='BLOQUEAR'
           OR code0 IN (invalid,unavailable,'TESTING_OBLIGATIONS_LIVE_ERROR') THEN 'BLOQUEAR' ELSE 'CORREGIR' END;
       END IF;
     END IF;
     domains0:=domains0||jsonb_build_object(domain0,CASE WHEN code0 IS NULL THEN 'PASS' ELSE 'FAIL' END);
   END LOOP;
   reports:=reports||jsonb_build_object(mode0,jsonb_build_object('schema_version','lf-validation-report/v1',
     'name','d06-live-'||lower(mode0),'domains',domains0,'failures',failures0,
     'failure_count',jsonb_array_length(failures0),'domains_not_run',missing0,
     'verdict',CASE WHEN failures0='[]'::jsonb THEN 'PASS' ELSE 'FAIL' END));
 END LOOP;
 RETURN jsonb_build_object('plan',plan0,'input_sha256',private.lf_sha256_jsonb_v1(coalesce(p_payload,'null')),
   'structural_sha256',private.lf_sha256_jsonb_v1(p_structural),'validation_report',reports->'DUE',
   'shadow_report',reports->'SHADOW','decision',coalesce(decision0,'PRESERVE'),'effect_authority',false);
END $$;
REVOKE ALL ON FUNCTION private.lf_d06_validation_run_v1(text,text,text,jsonb,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

COMMIT;
