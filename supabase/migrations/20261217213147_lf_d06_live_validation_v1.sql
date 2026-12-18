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
 op0 text; step0 jsonb; step_count bigint; rules0 jsonb; verified boolean; no_rules boolean:=true;
BEGIN
 -- Discovery cannot require the very contract that a selected rule may need.
 SELECT operation_code INTO op0 FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=private.lf_step_stage_v1(op0,p_step_id);
 node0:=st.nucleo_nodo;
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 moment:=jsonb_build_object('operation_code',op0,'operation_revision_sha256',ctx->'operation_revision_sha256',
   'lifecycle_stage',st.stage,'event_contract_ref',ctx#>'{event,contract_ref}',
   'event_contract_sha256',ctx#>'{event,contract_sha256}','event_contract_version',ctx#>'{event,contract_version}',
   'effect_scope',CASE WHEN st.effect_stage THEN 'EFFECT' ELSE 'NO_EFFECT' END,'domain',ctx->'domain',
   'harness_action',p_event,'occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1');
 -- An optional module only narrows CURRENT. An absent step leaves inherited
 -- rules visible. No mapped stage means no node from which to select a rule.
 SELECT c.output_payload,count(*) OVER () INTO step0,step_count FROM public.lf_operation_step_contracts c
 WHERE c.operation_code=op0 AND c.step_id=p_step_id AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT')
 AND c.contract_code=ctx#>>'{stage,contract_code}';
 IF st.normative_basis='PINNED' THEN
   pin0:=private.lf_harness_normative_reference_readback_v1(p_execution_id,st.stage);
   IF pin0->>'state'='PINNED_REFERENCES_RESOLVED' THEN
     at0:=(pin0#>>'{manifest,at_utc}')::timestamptz;
   ELSE
     -- Inspect only the admitted references for membership. An unverifiable
     -- snapshot cannot authorize evaluation or a switch to CURRENT.
     rules0:=(private.lf_execution_pin_current_v1(p_execution_id,'RULE_PACKAGE','GLOBAL')).pin_payload
       #>ARRAY['normative_reference_snapshot','scopes',st.stage,'manifest','rules'];
     at0:=NULL;
   END IF;
 ELSIF st.normative_basis='CURRENT' THEN
   IF step_count=1 THEN module0:=step0->>'nucleo_nodo'; END IF;
   IF EXISTS(SELECT FROM plataforma.nucleo_nodos WHERE codigo=module0 AND padre=node0 AND codigo LIKE 'MODULO.%')
   THEN node0:=module0; END IF;
 END IF;
 IF at0 IS NOT NULL AND EXISTS(SELECT FROM plataforma.nucleo_nodos WHERE codigo=node0) THEN
   pkg:=plataforma.nucleo_consumo_paquete_v1(node0,at0,moment);
   rules0:=pkg#>'{manifest,rules}';
   IF pkg->>'status' IS DISTINCT FROM 'COMPOSED' THEN
     -- The same selector used by the composer can still identify obligations
     -- when a parameter or historical reference prevents materialization.
     SELECT jsonb_agg(jsonb_build_object('rule_code',a.regla,'revision',a.version,'disposition',a.detalle))
       INTO rules0 FROM plataforma.nucleo_aplicabilidad_current_v1(node0,at0,moment) a;
   END IF;
   IF pin0 IS NOT NULL THEN
     -- Membership is fixed at admission, even when recomposition lost a rule.
     -- Only the matching revision can supply the current moment's disposition.
     SELECT jsonb_agg(coalesce(cur.ref,admitted.ref)) INTO rules0
     FROM jsonb_array_elements(pin0#>'{manifest,rules}') admitted(ref)
     LEFT JOIN jsonb_array_elements(rules0) cur(ref)
       ON cur.ref->>'rule_code'=admitted.ref->>'rule_code' AND cur.ref->'revision'=admitted.ref->'revision';
   END IF;
 END IF;
 -- Match the condition's actual facts, never a caller or resolver prefix.
 FOR v IN
   SELECT DISTINCT r.ref,x.condicion,x.ficha,x.efecto FROM jsonb_array_elements(rules0) r(ref)
   JOIN plataforma.nucleo_regla_versiones x ON x.regla=r.ref->>'rule_code'
     AND x.version::text=r.ref->>'revision' AND x.estado='PUBLICADA'
   WHERE EXISTS(SELECT FROM jsonb_path_query(x.condicion,'$.**.hecho') f(fact)
     JOIN plataforma.nucleo_hechos h ON h.codigo=f.fact#>>'{}'
     JOIN private.lf_component_revisions_v1 c ON c.component_code=h.codigo AND c.component_type='VALIDATOR')
   ORDER BY r.ref
 LOOP
   no_rules:=false;
   item:=v.ref;
   groups0:=item->'disposition';
   IF item#>>'{disposition,reason}'='BEFORE_ENFORCEABLE_AT' THEN
     groups0:=plataforma.nucleo_aplicabilidad_grupos_v1(v.condicion,v.ficha->'aplicabilidad',moment);
   END IF;
   FOR g IN SELECT value FROM jsonb_array_elements(CASE
     WHEN jsonb_typeof(v.ficha#>'{aplicabilidad,groups}')='array' AND v.ficha#>'{aplicabilidad,groups}'<>'[]'::jsonb
     THEN v.ficha#>'{aplicabilidad,groups}' ELSE '[{"condition_path":[]}]'::jsonb END) LOOP
     IF NOT EXISTS(SELECT FROM jsonb_path_query(v.condicion#>ARRAY(SELECT jsonb_array_elements_text(g->'condition_path')),
         '$.**.hecho') f(fact) JOIN private.lf_component_revisions_v1 c
         ON c.component_type='VALIDATOR' AND c.component_code=f.fact#>>'{}')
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
 -- Contract, schema and replay checks are requirements of executable groups
 -- only. Missing evidence in a shadow must never become a required failure.
 IF sets->'DUE'<>'[]'::jsonb OR sets->'SHADOW'<>'[]'::jsonb THEN
   SELECT CASE WHEN step0 ? 'evidence_schema_version' THEN
     CASE WHEN (step0->>'evidence_schema_version')=ANY(e.allowed_evidence_schemas)
       THEN step0->>'evidence_schema_version' END
     WHEN cardinality(e.allowed_evidence_schemas)=1 THEN e.allowed_evidence_schemas[1] END
   INTO schema0 FROM private.lf_event_type_contracts_v2 e
   WHERE e.event_type=ctx#>>'{event,event_code}' AND e.active AND e.contract_sha256=ctx#>>'{event,contract_sha256}'
     AND e.contract_version::text=ctx#>>'{event,contract_version}';
   verified:=step_count=1 AND (module0 IS NULL OR module0=node0)
     AND ctx->>'state'='PRESENT' AND ctx->>'execution_id'=p_execution_id AND ctx->>'operation_code'=op0
     AND ctx#>>'{stage,lifecycle_stage}'=st.stage AND ctx#>>'{stage,step_id}'=p_step_id
     AND ctx#>>'{event,state}'='PRESENT' AND ctx#>>'{harness,lifecycle_contract_state}'='DECLARED'
     AND ctx#>>'{harness,step_contract_pin_match}' IS DISTINCT FROM 'false'
     AND pkg->>'status'='COMPOSED' AND pkg#>>'{manifest,node_ref}'=node0
     AND pkg->>'digest'=private.lf_sha256_jsonb_v1(pkg->'manifest')
     AND plataforma.nucleo_consumo_paquete_releer_v1(pkg->'manifest',pkg->>'digest')->>'status'='REPLAYABLE_REFERENCES';
   IF pin0 IS NOT NULL THEN
     verified:=verified AND pin0->>'state'='PINNED_REFERENCES_RESOLVED'
       AND ctx#>>'{harness,step_contract_pin_match}'='true'
       AND (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256=ctx->>'operation_revision_sha256'
       AND (SELECT jsonb_agg(r-ARRAY['applicability','disposition'] ORDER BY r->>'rule_code')
         FROM jsonb_array_elements(pin0#>'{manifest,rules}') r) IS NOT DISTINCT FROM
        (SELECT jsonb_agg(r-ARRAY['applicability','disposition'] ORDER BY r->>'rule_code')
         FROM jsonb_array_elements(pkg#>'{manifest,rules}') r);
   END IF;
   IF sets->'DUE'<>'[]'::jsonb AND (verified IS NOT TRUE OR
      EXISTS(SELECT FROM jsonb_array_elements(sets->'DUE') d WHERE d->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE') OR
      (schema0 IS NULL AND jsonb_path_exists(sets,'$.DUE[*].validators[*] ? (@.fact == "live_evidence_valid")')))
   THEN RAISE EXCEPTION 'DUE_PLAN_UNVERIFIED'; END IF;
 END IF;
 plan0:=sets||jsonb_build_object('state','PLANNED','basis',st.normative_basis,'node',node0,
   'execution_id',p_execution_id,'step_id',p_step_id,'event',p_event,'context_sha256',private.lf_sha256_jsonb_v1(ctx),
   'package_digest',pkg->>'digest','at_utc',pkg#>>'{manifest,at_utc}','pin_digest',pin0->>'digest',
   'schema',schema0,'registry_sha256',(SELECT registry_sha256 FROM private.lf_typed_evidence_schema_registry_v3
     WHERE schema_version=schema0 AND active),'effect_authority',false);
 IF no_rules THEN plan0:=plan0||'{"reason":"NO_VALIDATOR_RULES"}'::jsonb;
 ELSIF verified IS NOT TRUE AND sets->'SHADOW'<>'[]'::jsonb THEN
   plan0:=plan0||'{"reason":"SHADOW_PLAN_UNVERIFIED"}'::jsonb;
 END IF;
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
 IF plan0->>'state' IS DISTINCT FROM 'PLANNED'
 OR plan0->>'digest' IS DISTINCT FROM private.lf_sha256_jsonb_v1(plan0-'digest') THEN
   plan0:=plan0||'{"DUE":[{"domain":"plan"}],"SHADOW":[]}'::jsonb;
 ELSIF plan0->'DUE'='[]'::jsonb AND plan0->'SHADOW'='[]'::jsonb THEN
   RETURN jsonb_build_object('state','SKIPPED','reason',coalesce(plan0->>'reason','NOT_APPLICABLE'),
     'plan',plan0,'decision','PRESERVE','validation_report',NULL,'effect_authority',false);
 END IF;
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 FOREACH mode0 IN ARRAY ARRAY['DUE','SHADOW'] LOOP
   domains0:='{}'; failures0:='[]'; missing0:='[]';
   FOR entry IN SELECT value FROM jsonb_array_elements(plan0->mode0) LOOP
     domain0:=entry->>'domain'; code0:=NULL; facts0:='{}'; rule0:=entry->'rule';
     BEGIN
       IF plan0->>'reason'='SHADOW_PLAN_UNVERIFIED' OR entry->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE'
       OR coalesce(jsonb_array_length(entry->'validators'),0)=0
       OR plan0->>'context_sha256' IS DISTINCT FROM private.lf_sha256_jsonb_v1(ctx) THEN code0:=invalid; END IF;
       FOR validator IN SELECT value FROM jsonb_array_elements(entry->'validators') WHERE code0 IS NULL LOOP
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

CREATE OR REPLACE FUNCTION public.lf_execution_transition_decide_v1(p_execution_id text, p_step_id text, p_event text, p_occurrence jsonb DEFAULT '{}'::jsonb, p_facts jsonb DEFAULT '{}'::jsonb, p_evidence_refs jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE live0 jsonb; e public.lf_operation_execution%ROWTYPE; st private.lf_lifecycle_stages_v1%ROWTYPE;
 src private.lf_execution_transition_receipts_v1%ROWTYPE; structural jsonb; ctx jsonb; ctx_sha text;
 occ jsonb; transport jsonb; phase text:='REJECTED'; reason0 text; event0 text; scope0 text;
 ref0 jsonb; ref_text text; parts text[]; ids jsonb:='[]'::jsonb; consumer jsonb; material jsonb;
 nstatus text:='NOT_EVALUATED'; nreason text; codes jsonb; decision text; core jsonb; rsha text;
 producer_proof jsonb; producer_receipts jsonb:='[]'::jsonb;
 ci0 jsonb; ci_context jsonb; ci_at timestamptz; ci_until timestamptz; ci_source jsonb; d07 jsonb; f07 jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1',
  'decision','BLOCK','codes',jsonb_build_array('EXECUTION_NOT_FOUND'),'effect_authority',false); END IF;
 IF jsonb_typeof(coalesce(p_occurrence,'{}'::jsonb))<>'object'
 OR jsonb_typeof(coalesce(p_facts,'{}'::jsonb))<>'object'
 OR jsonb_typeof(coalesce(p_evidence_refs,'{}'::jsonb))<>'object'
 OR octet_length(coalesce(p_occurrence,'{}'::jsonb)::text)>4096
 OR octet_length(coalesce(p_facts,'{}'::jsonb)::text)>16000
 OR octet_length(coalesce(p_evidence_refs,'{}'::jsonb)::text)>16000 THEN
  RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1',
   'decision','BLOCK','codes',jsonb_build_array('LIFECYCLE_DECISION_INPUT_INVALID'),'effect_authority',false); END IF;

 -- The legacy structural gate retains its own database facts. A caller fact, even if
 -- accompanied by a URI, is not admitted to the normative path.
 structural:=public.lf_execution_step_transition_check_v1(p_execution_id,p_step_id,p_event,'{}'::jsonb);
 SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=private.lf_step_stage_v1(e.operation_code,p_step_id);
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 ctx_sha:=private.lf_sha256_jsonb_v1(ctx);
 -- P4. Only shape is taken from the incoming payload. No caller-supplied
 -- selector, result or assertion is accepted as a normative fact.
 live0:=private.lf_d06_validation_run_v1(p_execution_id,p_step_id,p_event,p_facts->'evidence_payload',structural);
 codes:=coalesce(structural->'codes','[]'::jsonb);
 scope0:=CASE WHEN st.effect_stage THEN 'EFFECT' ELSE 'NO_EFFECT' END;
 transport:=jsonb_build_object('authority_receipt_ref',p_occurrence->>'authority_receipt_ref',
  'request_sha256',p_occurrence->>'request_sha256');
 event0:=nullif(btrim(p_occurrence->>'event_id'),'');
 IF coalesce(transport->>'authority_receipt_ref','') !~ '^github-oidc://[^/]+/[^/]+/actions/runs/[0-9]+$'
 OR coalesce(transport->>'request_sha256','') !~ '^[0-9a-f]{64}$' THEN
  reason0:='NORMATIVE_OCCURRENCE_AUTHORITY_MISSING';
 ELSIF st.stage IS NULL OR ctx->>'state' IS DISTINCT FROM 'PRESENT'
 OR nullif(btrim(ctx->>'domain'),'') IS NULL
 OR ctx#>>'{event,state}' IS DISTINCT FROM 'PRESENT'
 OR ctx#>>'{harness,step_contract_pin_match}'='false'
 OR ctx#>>'{harness,lifecycle_contract_state}' IS DISTINCT FROM 'DECLARED'
 OR coalesce(ctx#>>'{stage,contract_sha256}','') !~ '^[0-9a-f]{64}$'
 OR coalesce(ctx#>>'{event,contract_sha256}','') !~ '^[0-9a-f]{64}$' THEN
  phase:='UNRESOLVED';
  reason0:=coalesce(ctx->'harness'->'codes'->>0,'STAGE_CONTEXT_UNATTESTED');
 ELSIF event0 IS NULL THEN
  IF coalesce(p_evidence_refs,'{}'::jsonb)<>'{}'::jsonb THEN
   reason0:='NORMATIVE_OCCURRENCE_PREPARE_REQUIRED';
  ELSE
   occ:=jsonb_build_object('schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1','execution_id',p_execution_id,
    'event_id','lf-harness://transition/'||gen_random_uuid()::text,
    'authority_receipt_ref',transport->>'authority_receipt_ref','request_sha256',transport->>'request_sha256',
    'effect_scope',scope0,'operation_revision_sha256',ctx->>'operation_revision_sha256',
    'event_contract_ref',ctx#>>'{event,contract_ref}','event_contract_sha256',ctx#>>'{event,contract_sha256}',
    'event_contract_version',ctx#>'{event,contract_version}','step_id',p_step_id,
    'step_contract_sha256',ctx#>>'{stage,contract_sha256}','harness_action',p_event,'domain',ctx->>'domain');
   phase:='PREPARED'; reason0:='NORMATIVE_EVIDENCE_AWAITED';
  END IF;
 ELSE
  -- Never use a caller-supplied URI as the occurrence authority. Recover only a
  -- proposal sealed by this same append-only decision path, not historical v1 rows.
  SELECT * INTO src FROM private.lf_execution_transition_receipts_v1
   WHERE execution_id=p_execution_id AND step_id=p_step_id AND event=p_event
    AND occurrence->>'event_id'=event0 AND decision_material#>>'{occurrence_binding,phase}'='PREPARED'
   ORDER BY seq LIMIT 1;
  IF NOT FOUND THEN reason0:='NORMATIVE_OCCURRENCE_NOT_PREPARED';
  ELSIF src.receipt_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(src.decision_material)
   OR src.decision_material->'occurrence' IS DISTINCT FROM src.occurrence
   OR src.stage_context_sha256 IS DISTINCT FROM ctx_sha
   OR src.stage IS DISTINCT FROM st.stage
   OR src.occurrence->>'effect_scope' IS DISTINCT FROM scope0
   OR src.occurrence->>'operation_revision_sha256' IS DISTINCT FROM ctx->>'operation_revision_sha256'
   OR src.occurrence->>'event_contract_ref' IS DISTINCT FROM ctx#>>'{event,contract_ref}'
   OR src.occurrence->>'harness_action' IS DISTINCT FROM p_event
   THEN reason0:='NORMATIVE_OCCURRENCE_CONTEXT_CHANGED';
  ELSE
   occ:=src.occurrence; phase:='REUSED';
   -- Effect paths may not silently fall back to unbound caller ledger material.
   -- A declaration with no normative outputs may still be evaluated by the
   -- existing calculator with no evidence; it does not gain effect authority.
   IF st.effect_stage AND ctx#>>'{harness,producer_binding,state}' IS DISTINCT FROM 'DECLARATION_VERIFIED' THEN
    reason0:='FACT_PRODUCER_UNDECLARED';
   ELSIF st.effect_stage AND coalesce(p_evidence_refs,'{}'::jsonb)<>'{}'::jsonb
     AND jsonb_typeof(ctx#>'{harness,producer_binding,normative_outputs}') IS DISTINCT FROM 'array' THEN
    reason0:='FACT_OUTPUT_UNDECLARED';
   ELSIF (CASE WHEN jsonb_typeof(ctx#>'{harness,producer_binding,normative_outputs}')='array'
        THEN jsonb_array_length(ctx#>'{harness,producer_binding,normative_outputs}')>0 ELSE false END)
     AND coalesce(p_evidence_refs,'{}'::jsonb)='{}'::jsonb THEN
    reason0:='FACT_OUTPUT_EVIDENCE_MISSING';
   END IF;
   FOR ref0 IN SELECT value FROM jsonb_each(coalesce(p_evidence_refs,'{}'::jsonb)) LOOP
    EXIT WHEN reason0 IS NOT NULL;
    IF jsonb_typeof(ref0) IS DISTINCT FROM 'string' THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    ref_text:=ref0#>>'{}';
    parts:=regexp_match(ref_text,'^supabase://private/lf_evidence_ledger_v1/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})#([0-9a-f]{64})$');
    IF parts IS NULL THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    IF NOT EXISTS(SELECT 1 FROM private.lf_evidence_ledger_v1 l WHERE l.receipt_id=parts[1]::uuid
     AND l.execution_id=p_execution_id AND l.receipt_sha256=parts[2]) THEN
     reason0:='NORMATIVE_LEDGER_REF_UNRESOLVED'; EXIT; END IF;
    IF NOT ids ? parts[1] THEN
     -- New declared producer outputs require exact material readback, before
     -- their ledger subjects can participate in the existing normative calculator.
     -- No declaration/receipt can remove the effect hold below.
     IF ctx#>'{harness,producer_binding,normative_outputs}' IS NOT NULL
       AND ctx#>'{harness,producer_binding,normative_outputs}' IS DISTINCT FROM 'null'::jsonb THEN
      producer_proof:=private.lf_harness_fact_receipt_binding_v1(
        p_execution_id,p_step_id,p_event,src.receipt_sha256,ref_text);
      producer_receipts:=producer_receipts||jsonb_build_array(producer_proof);
      IF producer_proof->>'state' IS DISTINCT FROM 'PRODUCER_MATERIAL_BOUND' THEN
       reason0:=coalesce(producer_proof->>'reason','FACT_PRODUCER_MATERIAL_UNVERIFIED');EXIT;
      END IF;
     END IF;
     ids:=ids||jsonb_build_array(parts[1]);
    END IF;
   END LOOP;
   IF reason0 IS NOT NULL THEN phase:='REJECTED';
   ELSIF live0#>>'{validation_report,verdict}'='FAIL' THEN
    reason0:='DETERMINISTIC_LAYER_FAILED';
   ELSIF st.normative_basis IS DISTINCT FROM 'CURRENT' AND
    (st.normative_basis IS DISTINCT FROM 'PINNED' OR st.effect_stage IS DISTINCT FROM false
     OR occ->>'effect_scope' IS DISTINCT FROM 'NO_EFFECT'
     OR to_regprocedure('private.lf_harness_normative_calculate_pinned_v1(text,text,jsonb,jsonb,jsonb)') IS NULL)
   THEN reason0:='NORMATIVE_PINNED_CONSUMER_UNAVAILABLE';
   ELSE
    IF st.normative_basis='PINNED' THEN
     consumer:=private.lf_harness_normative_calculate_pinned_v1(p_execution_id,st.stage,
      jsonb_build_object('operation_code',e.operation_code,'operation_revision_sha256',occ->'operation_revision_sha256',
       'lifecycle_stage',st.stage,'event_contract_ref',occ->'event_contract_ref',
       'event_contract_sha256',occ->'event_contract_sha256','event_contract_version',occ->'event_contract_version',
       'effect_scope',occ->'effect_scope','domain',occ->'domain','harness_action',p_event,
       'occurrence_schema_version',occ->'schema_version'),occ,ids);
    ELSE
    consumer:=private.lf_normative_consume_receipts_current_v1(
      jsonb_strip_nulls(jsonb_build_object('schema_version','LF_OPERATION_STAGE_QUERY_V1','mode','CURRENT',
       'operation_code',e.operation_code,'execution_id',p_execution_id,'step_id',p_step_id,
       'operation_contract_code',ctx#>>'{harness,lifecycle_contract_code}','event_code',ctx#>>'{harness,event_code}')),occ,ids);
    END IF;
    nstatus:=coalesce(consumer->>'status','UNDETERMINED'); reason0:=consumer->>'reason';
    IF consumer ? 'evidence_material' THEN
     IF consumer->>'evidence_material_sha256' IS DISTINCT FROM private.lf_sha256_jsonb_v1(consumer->'evidence_material') THEN
      nstatus:='UNDETERMINED'; reason0:='NORMATIVE_EVIDENCE_MATERIAL_DIGEST_MISMATCH';
     ELSE material:=consumer->'evidence_material'; END IF;
    END IF;
   END IF;
  END IF;
 END IF;
 nreason:=reason0;
 IF phase='REJECTED' THEN codes:=codes||to_jsonb(coalesce(reason0,'NORMATIVE_OCCURRENCE_REJECTED')); END IF;
 IF nstatus='VIOLATION' THEN codes:=codes||'"LIFECYCLE_NORMATIVE_VIOLATION_DIRECT"'; END IF;
 IF st.effect_stage THEN
  IF nstatus IS DISTINCT FROM 'CALCULATED_COMPLIANT' THEN
   codes:=codes||to_jsonb('LIFECYCLE_NORMATIVE_NOT_COMPLIANT_AT_EFFECT:'||coalesce(nreason,nstatus)); END IF;
  -- A sealed proposal and a calculation are not the event/producer/PEP authority.
  -- Do not enable the effect before the existing authorized producer and writer are linked.
  codes:=codes||'"LIFECYCLE_EFFECT_AUTHORITY_UNATTESTED"';
 END IF;
 decision:=CASE WHEN jsonb_array_length(codes)>0 OR structural->>'decision'='BLOCK' THEN 'BLOCK'
  ELSE coalesce(structural->>'decision','BLOCK') END;
 -- P3b: the existing server re-reads the same run at each dispatch tick.
 -- A previous receipt pins the run and budget; omission is not a bypass.
 IF occ IS NOT NULL AND phase IN ('PREPARED','REUSED') THEN
   ci_source:=private.lf_d06_ci_observation_readback_v1(p_execution_id,p_step_id,p_facts->'d06_ci_server');
   IF ci_source->>'state'<>'NOT_APPLICABLE' THEN
    ci_at:=clock_timestamp();ci_until:=coalesce((ci_source->>'deadline')::timestamptz,ci_at);
    ci_context:=jsonb_build_object('operation_code',e.operation_code,'operation_revision_sha256',occ->'operation_revision_sha256',
      'lifecycle_stage',st.stage,'event_contract_ref',occ->'event_contract_ref',
      'event_contract_sha256',occ->'event_contract_sha256','event_contract_version',occ->'event_contract_version',
      'effect_scope',occ->'effect_scope','domain',occ->'domain','harness_action',p_event,
      'occurrence_schema_version',occ->'schema_version');
    ci0:=private.lf_d06_transition_ci_v1(ci_context,ci_source,ci_at,ci_until,decision);
    IF ci_source ? 'successor' THEN
      ci0:=(ci0-'receipt_sha256')||jsonb_build_object('successor',ci_source->'successor');
      ci0:=ci0||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(ci0));
    END IF;
    decision:=ci0->>'transition_decision';
    -- The existing recorder owns the owner-order and terminal disposition.
    -- No caller fact can choose a lane, allocate an attempt or attest a BLOCK.
    IF decision<>'BLOCK' AND occ->>'effect_scope'='NO_EFFECT' THEN
      d07:=private.lf_d07_ci_owner_order_v1(p_execution_id,p_step_id,occ,ci0,ci_at);
      IF d07->>'state'='BLOCKED' THEN
        f07:=coalesce(ci0#>'{validation_report,failures}','[]'::jsonb)||
          jsonb_build_array(jsonb_build_object('domain','d07_recovery','code',d07->>'code','action',d07->>'action'));
        ci0:=(ci0-'receipt_sha256')||jsonb_build_object('decision','BLOQUEAR','transition_decision','BLOCK',
          'wait',NULL,'repair',NULL,'validation_report',jsonb_build_object('verdict','FAIL','failures',f07,'failure_count',jsonb_array_length(f07)));
        ci0:=ci0||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(ci0));
        decision:='BLOCK'; codes:=codes||to_jsonb(d07->>'code');
      END IF;
    END IF;
   END IF;
 END IF;
 -- Preserve D07's canonical terminal BLOCK and all CI material. P4
 -- never creates a CI repair order or a second wait/retry schedule.
 IF live0#>>'{validation_report,verdict}'='FAIL' THEN
   codes:=codes||(SELECT jsonb_agg(f->'code' ORDER BY n)
     FROM jsonb_array_elements(live0#>'{validation_report,failures}') WITH ORDINALITY x(f,n));
   decision:=CASE WHEN decision='BLOCK' OR live0->>'decision'='BLOQUEAR' THEN 'BLOCK' ELSE 'REPAIR' END;
 END IF;
 core:=jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1','execution_id',p_execution_id,
  'operation_code',e.operation_code,'step_id',p_step_id,'stage',st.stage,'event',p_event,'decision',decision,'codes',codes,
  'structural',jsonb_build_object('decision',structural->>'decision','receipt_sha256',structural->>'receipt_sha256'),
  'authorization_guidance',structural->'authorization_guidance',
  'stage_context',jsonb_build_object('state',ctx->>'state','code',ctx->>'code','domain',ctx->>'domain',
    'operation_revision_sha256',ctx->>'operation_revision_sha256','event',ctx->'event','harness',ctx->'harness','sha256',ctx_sha),
  'occurrence',occ,'transport',transport,
  'occurrence_binding',jsonb_build_object('schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
    'phase',phase,'source_receipt_sha256',CASE WHEN phase='REUSED' THEN src.receipt_sha256 END,
    'occurrence_authority_verified',false,'fact_authority_verified',false),
  'normative_direct',jsonb_build_object('status',nstatus,'reason',nreason,
    'producer_binding_receipts',producer_receipts,
    'observations',jsonb_array_length(coalesce(consumer#>'{observation_readback,observations}','[]'::jsonb)),
    'calculation_digest',consumer#>>'{calculation,calculation_digest}','package_digest',consumer#>>'{calculation,package_digest}',
    'receipt_ids',ids,'evidence_material_sha256',CASE WHEN material IS NOT NULL THEN consumer->>'evidence_material_sha256' END,
    'evidence_registered',false,'caller_facts_used',false),
  'normative_evidence_material',material,'effect_authority',false);
 IF live0 IS NOT NULL AND live0->>'state' IS DISTINCT FROM 'SKIPPED' THEN core:=core||jsonb_build_object('live_validation',live0); END IF;
 IF ci0 IS NOT NULL THEN core:=core||jsonb_build_object('d06_ci',ci0); END IF;
 IF d07 IS NOT NULL THEN core:=core||jsonb_build_object('d07_recovery',d07); END IF;
 rsha:=private.lf_sha256_jsonb_v1(core);
 INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,stage,event,decision,codes,stage_context_state,
  stage_context_sha256,structural_receipt_sha256,normative_status,normative_reason,normative_calculation_digest,
  occurrence,receipt_sha256,decision_material)
 VALUES(p_execution_id,p_step_id,st.stage,coalesce(p_event,''),decision,codes,ctx->>'state',ctx_sha,
  structural->>'receipt_sha256',nstatus,nreason,consumer#>>'{calculation,calculation_digest}',occ,rsha,core);
 RETURN core||jsonb_build_object('receipt_sha256',rsha);
END $function$;

COMMIT;
