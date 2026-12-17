-- P5a only: compatible AGENT component type and read-only resolution. No activated agents or new dispatch.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_agent_component_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'P5A_TRAIN_AUTHORITY_REQUIRED' USING HINT='Recover the exact authorized Train execution.'; END IF;
END $authority$;

DO $preflight$
DECLARE fail jsonb;
BEGIN
 SELECT jsonb_agg(jsonb_build_object('domain',v.name,'code','P5A_PREDECESSOR_DRIFT','action','Reconcile exact P4 predecessor and rerun PG17.'))
 INTO fail FROM (VALUES
 ('lf_component_base_revoked_v1','62317be8ed513d41a5eb1a75b03bf8c9f4aa8c211b2be1c1ba2dd55f76f607dd'),
 ('lf_component_contract_v1','20d5888caeb9d9404374886b768992db22dde0a7f63b766e6882f72ab28e0bd1'),
 ('lf_component_resolve_pins_v1','38824391c870db20c89501be2f5c9637dcb7e42a08615cd2f6607b63817d14f2'),
 ('lf_component_revision_admit_v1','e8d51025f8bb225e9e7e99ef773aa5dccff9184936956708dafdfa47c835333f'),
 ('lf_component_scope_v1','e7933c23f3022836780e4c6f96b5dc68072aa2da25f03c444dcb2723e6cf763e'),
 ('lf_component_type_bound_v1','f809b6f59f0a3c63fb3c7af3c2ca157898ca3aff710c9819580e84dd3d518de3')
 ) v(name,digest)
 LEFT JOIN pg_proc p ON p.pronamespace='private'::regnamespace AND p.proname=v.name
 WHERE encode(sha256(convert_to(p.prosrc,'UTF8')),'hex') IS DISTINCT FROM v.digest;
 IF fail IS NOT NULL THEN RAISE EXCEPTION 'P5A_PREDECESSOR_DRIFT' USING DETAIL=fail::text,HINT='Reconcile all reported predecessors.'; END IF;
END $preflight$;

-- Same registry and qualification boundary as P4, preserving every current subject.
ALTER TABLE public.lf_qualification_receipts DROP CONSTRAINT lf_qualification_receipts_subject_type_check,
 ADD CONSTRAINT lf_qualification_receipts_subject_type_check CHECK (subject_type IN ('OPERATION','STRATEGY','CONTROL_SYSTEM','PERFIL','EVALUATOR','CAPABILITY','FACT_PRODUCER','OPERATION_STEP','SKILL','VALIDATOR','AGENT'));
ALTER TABLE public.lf_test_requirement_bindings DROP CONSTRAINT lf_test_requirement_bindings_subject_type_check,
 ADD CONSTRAINT lf_test_requirement_bindings_subject_type_check CHECK (subject_type IN ('OPERATION','STRATEGY','PERFIL','EVALUATOR','CAPABILITY','FACT_PRODUCER','OPERATION_STEP','SKILL','VALIDATOR','AGENT'));

INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion) VALUES
 ('API_DATA_CONTRACT_AGENT_CONTRACT_INVALID','MODULO.D06','Contrato o binding modular de agente inválido','Recuperar el contrato AGENT y su interfaz mayor registrada.'),
 ('API_DATA_CONTRACT_AGENT_DESCRIPTOR_INVALID','MODULO.D06','Descriptor de agente inválido','Corregir todos los dominios del descriptor y volver a proponer la revisión.'),
 ('GOVERNANCE_APPROVAL_AGENT_EXECUTION_UNATTESTED','MODULO.D06','Ejecución o admisión no acreditada','Recuperar la ejecución activa y su pin de admisión exactos.'),
 ('GOVERNANCE_APPROVAL_AGENT_CALLER_MISMATCH','MODULO.D06','Ruta autenticada ajena al carrier','Recuperar la ruta OIDC vinculada al manifiesto; no enviar identidad declarada.'),
 ('GOVERNANCE_APPROVAL_AGENT_LANE_MISMATCH','MODULO.D06','Carril ajeno o pin no verificable','Recuperar el carril OWNER_LANE vigente y verificar su hash.'),
 ('GOVERNANCE_APPROVAL_AGENT_OWNER_MISMATCH','MODULO.D06','Propietario ajeno al pin','Recuperar el dueño exacto; no adquirir otro claim ni transferir autoridad.'),
 ('DEPENDENCIES_AGENT_COMPONENT_UNAVAILABLE','MODULO.D06','No existe componente calificado compatible','Registrar y calificar por la ruta del componente; revalidar el mismo carril.'),
 ('DEPENDENCIES_AGENT_COMPONENT_AMBIGUOUS','MODULO.D06','Más de una revisión compatible seleccionable','Resolver la activación y el ámbito de selección sin escoger arbitrariamente.');

CREATE FUNCTION private.lf_agent_report_add_v1(p_report jsonb,p_domain text,p_code text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT p_report||jsonb_build_object('verdict','FAIL','failure_count',coalesce((p_report->>'failure_count')::int,0)+1,
   'domains',coalesce(p_report->'domains','{}')||jsonb_build_object(p_domain,'FAIL'),
   'failures',coalesce(p_report->'failures','[]')||jsonb_build_array(jsonb_build_object(
      'domain',p_domain,'code',p_code,'action',coalesce((SELECT accion FROM plataforma.nucleo_errores WHERE codigo=p_code),
      'Recover the registered error and its action; do not continue.'), 'detail',jsonb_build_object('domain',p_domain))))
$$;
CREATE FUNCTION private.lf_agent_token_array_valid_v1(p jsonb) RETURNS boolean
LANGUAGE plpgsql IMMUTABLE SET search_path=pg_catalog AS $$
BEGIN
 IF jsonb_typeof(p) IS DISTINCT FROM 'array' THEN RETURN false; END IF;
 RETURN jsonb_array_length(p)>0 AND NOT EXISTS (
   SELECT FROM jsonb_array_elements(p) x WHERE jsonb_typeof(x)<>'string' OR x#>>'{}' !~ '^[A-Za-z0-9_:@./-]{1,160}$')
   AND (SELECT count(DISTINCT x) FROM jsonb_array_elements(p) x)=jsonb_array_length(p);
END $$;
CREATE FUNCTION private.lf_agent_descriptor_report_v1(p jsonb) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $$
DECLARE r jsonb:='{"verdict":"PASS","domains":{},"failures":[],"failure_count":0,"domains_not_run":[]}'; v record; valid_shape boolean:=jsonb_typeof(p)='object';
BEGIN
 IF valid_shape IS DISTINCT FROM true THEN p:='{}'::jsonb; END IF;
 FOR v IN SELECT * FROM (VALUES
  ('shape',valid_shape AND (p-ARRAY['schema_version','agent_type','interface_major','formats','compatible_lanes','receiver_ref','resume_supported'])='{}'::jsonb),
  ('schema',p->>'schema_version'='LF_HARNESS_AGENT_DESCRIPTOR_V1'),
  ('type',jsonb_typeof(p->'agent_type')='string' AND (p->>'agent_type') ~ '^[A-Za-z0-9_.:-]{1,160}$'),
  ('interface',p->'interface_major'='1'::jsonb),
  ('request_formats',private.lf_agent_token_array_valid_v1(p#>'{formats,request}')),
  ('result_formats',private.lf_agent_token_array_valid_v1(p#>'{formats,result}')),
  ('formats_shape',CASE WHEN jsonb_typeof(p->'formats')='object' THEN ((p->'formats')-ARRAY['request','result'])='{}'::jsonb ELSE false END),
  ('lanes',private.lf_agent_token_array_valid_v1(p->'compatible_lanes')),
  ('receiver',jsonb_typeof(p->'receiver_ref')='string' AND (p->>'receiver_ref') ~ '^[A-Za-z][A-Za-z0-9_.-]*:[A-Za-z0-9_@./:-]{1,180}$'),
  ('resume',jsonb_typeof(p->'resume_supported')='boolean')
 ) x(domain,ok) LOOP
   IF v.ok IS TRUE THEN r:=jsonb_set(r,ARRAY['domains',v.domain],'"PASS"'::jsonb,true);
   ELSE r:=private.lf_agent_report_add_v1(r,v.domain,'API_DATA_CONTRACT_AGENT_DESCRIPTOR_INVALID'); END IF;
 END LOOP;
 RETURN r;
END $$;
CREATE FUNCTION private.lf_agent_contract_v1(p_code text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT jsonb_build_object('interface','LF_HARNESS_AGENT','interface_major',1,'component_code',p_code,
   'consumers',jsonb_build_array(jsonb_build_object('consumer_ref','MODULO.D06')))
 WHERE p_code ~ '^[A-Za-z0-9_.:-]{1,160}$'
$$;
CREATE FUNCTION private.lf_agent_scope_v1(p_code text) RETURNS text
LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT 'MODULO.D06' WHERE private.lf_agent_contract_v1(p_code) IS NOT NULL
$$;
CREATE FUNCTION private.lf_agent_implementation_valid_v1(p jsonb) RETURNS boolean
LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT private.lf_agent_descriptor_report_v1(p)->>'verdict'='PASS'
$$;
CREATE FUNCTION private.lf_agent_apply_v1(p_payload jsonb,p_code text,p_implementation jsonb) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT p_payload||jsonb_build_object(p_code,p_implementation)
 WHERE jsonb_typeof(p_payload)='object' AND private.lf_agent_contract_v1(p_code) IS NOT NULL
 AND private.lf_agent_implementation_valid_v1(p_implementation)
$$;
REVOKE ALL ON FUNCTION private.lf_agent_report_add_v1(jsonb,text,text),private.lf_agent_token_array_valid_v1(jsonb),
 private.lf_agent_descriptor_report_v1(jsonb),private.lf_agent_contract_v1(text),private.lf_agent_scope_v1(text),
 private.lf_agent_implementation_valid_v1(jsonb),private.lf_agent_apply_v1(jsonb,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- Minor extension; exact P4 predecessors checked before any changes. Static dispatch by component TYPE, never agent or operation.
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
  IF p_type='AGENT'
     AND t.qualification_subject_type='AGENT'
     AND t.contract_resolver='private.lf_agent_contract_v1(text)'::regprocedure
     AND t.implementation_validator='private.lf_agent_implementation_valid_v1(jsonb)'::regprocedure
     AND t.consumer_scope_resolver='private.lf_agent_scope_v1(text)'::regprocedure
     AND t.pin_adapter='private.lf_agent_apply_v1(jsonb,text,jsonb)'::regprocedure THEN RETURN true; END IF;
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
    WHEN 'AGENT' THEN RETURN private.lf_agent_contract_v1(p_code);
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
    WHEN 'AGENT' THEN RETURN private.lf_agent_scope_v1(p_code);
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
  IF NEW.component_type='AGENT' THEN
    report:=private.lf_agent_descriptor_report_v1(NEW.implementation);
    IF NEW.contract IS DISTINCT FROM private.lf_agent_contract_v1(NEW.component_code) THEN
      report:=private.lf_agent_report_add_v1(report,'contract','API_DATA_CONTRACT_AGENT_CONTRACT_INVALID');
    END IF;
    IF private.lf_component_type_bound_v1(NEW.component_type) IS DISTINCT FROM true THEN
      report:=private.lf_agent_report_add_v1(report,'registry','API_DATA_CONTRACT_AGENT_CONTRACT_INVALID');
    END IF;
    IF report->>'verdict' IS DISTINCT FROM 'PASS' THEN
      RAISE EXCEPTION 'LF_AGENT_COMPONENT_ADMISSION_INVALID:%',NEW.component_code
        USING DETAIL=report::text,HINT='Correct all reported domains and propose again';
    END IF;
    RETURN NEW;
  END IF;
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
 WHEN 'AGENT' THEN p_payload:=private.lf_agent_apply_v1(p_payload,pinned.component_code,implementation);
 WHEN 'VALIDATOR' THEN p_payload:=private.lf_validator_apply_v1(p_payload,pinned.component_code,implementation);
 WHEN 'SKILL' THEN p_payload:=private.lf_skill_component_apply_v1(p_payload,pinned.component_code,implementation); END CASE;
  IF p_payload IS NULL THEN RETURN NULL; END IF;
 END LOOP;
 RETURN p_payload;
END $function$;


CREATE OR REPLACE FUNCTION private.lf_component_base_revoked_v1(p_type text, p_scope text, p_payload jsonb, p_pins jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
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
      WHEN 'AGENT' THEN applied := private.lf_agent_apply_v1(p_payload,r.component_code,r.implementation);
      WHEN 'VALIDATOR' THEN applied := private.lf_validator_apply_v1(p_payload,r.component_code,r.implementation);
      WHEN 'EVALUATOR' THEN applied := private.lf_evaluator_apply_v1(p_payload, r.component_code, r.implementation);
    END CASE;
    IF applied IS NOT DISTINCT FROM p_payload THEN RETURN r.component_code; END IF;
  END LOOP;
  RETURN NULL;
END $function$;


INSERT INTO private.lf_component_types_v1
(component_type,qualification_subject_type,contract_resolver,implementation_validator,consumer_scope_resolver,pin_adapter,execution_supported)
VALUES ('AGENT','AGENT','private.lf_agent_contract_v1(text)'::regprocedure,
 'private.lf_agent_implementation_valid_v1(jsonb)'::regprocedure,'private.lf_agent_scope_v1(text)'::regprocedure,
 'private.lf_agent_apply_v1(jsonb,text,jsonb)'::regprocedure,true);

-- Read only: existing owner pin and authenticated carrier are independent of requested lane/owner.
-- No component key or qualification supplied by caller. No new pin, claim, lease, receipt, or permission.
CREATE FUNCTION public.lf_harness_agent_resolve_v1(p_execution_id text,p_lane text,p_owner text,p_caller jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE e public.lf_operation_execution; pin private.lf_execution_pins_v1; r jsonb:='{"verdict":"PASS","domains":{},"failures":[],"failure_count":0,"domains_not_run":[]}';
 result0 jsonb; a record; candidate jsonb; count0 integer:=0; bound boolean;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 pin:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
 IF e.execution_id IS NULL OR e.status IS DISTINCT FROM 'IN_PROGRESS'
    OR (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NULL THEN
  r:=private.lf_agent_report_add_v1(r,'execution','GOVERNANCE_APPROVAL_AGENT_EXECUTION_UNATTESTED');
 ELSE r:=jsonb_set(r,ARRAY['domains','execution'],'"PASS"',true); END IF;
 IF p_caller->>'method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
    OR coalesce(p_caller->>'repository','')='' OR p_caller->>'repository' IS DISTINCT FROM e.manifest->>'caller_repository'
    OR coalesce(p_caller->>'workflow_ref','')='' OR p_caller->>'workflow_ref' IS DISTINCT FROM e.manifest->>'caller_workflow_ref'
    OR p_caller->>'method' IS DISTINCT FROM e.manifest->>'governed_caller_method'
    OR coalesce(p_caller->>'workflow_sha','') !~ '^[0-9a-f]{40}$'
    OR coalesce(p_caller->>'run_id','') !~ '^[0-9]{1,30}$' THEN
  r:=private.lf_agent_report_add_v1(r,'caller','GOVERNANCE_APPROVAL_AGENT_CALLER_MISMATCH');
 ELSE r:=jsonb_set(r,ARRAY['domains','caller'],'"PASS"',true); END IF;
 bound:=pin.seq IS NOT NULL AND pin.pin_sha256=private.lf_sha256_jsonb_v1(jsonb_build_object('lane',pin.pin_key,'owner',pin.pin_payload->>'owner'));
 IF bound IS NOT TRUE OR pin.pin_key IS DISTINCT FROM p_lane OR coalesce(p_lane,'')='' THEN
  r:=private.lf_agent_report_add_v1(r,'lane','GOVERNANCE_APPROVAL_AGENT_LANE_MISMATCH');
 ELSE r:=jsonb_set(r,ARRAY['domains','lane'],'"PASS"',true); END IF;
 IF bound IS NOT TRUE OR pin.pin_payload->>'owner' IS DISTINCT FROM p_owner OR coalesce(p_owner,'') !~ '^[A-Za-z0-9:._#-]{3,160}$' THEN
  r:=private.lf_agent_report_add_v1(r,'owner','GOVERNANCE_APPROVAL_AGENT_OWNER_MISMATCH');
 ELSE r:=jsonb_set(r,ARRAY['domains','owner'],'"PASS"',true); END IF;
 -- Do not disclose component material on invalid caller or binding.
 IF r->>'verdict'='PASS' THEN
  r:=r||jsonb_build_object('domains','{"execution":"PASS","caller":"PASS","lane":"PASS","owner":"PASS"}'::jsonb);
  FOR a IN SELECT x.activation_id,x.component_code,x.consumer_scope,v.contract,v.contract_sha256,v.revision_sha256,v.implementation
   FROM private.lf_component_activations_v1 x JOIN private.lf_component_revisions_v1 v USING(component_type,component_code,revision_sha256)
   WHERE x.component_type='AGENT' AND x.consumer_scope=private.lf_agent_scope_v1(x.component_code)
    AND x.activation_id=(SELECT max(y.activation_id) FROM private.lf_component_activations_v1 y
      WHERE y.component_type=x.component_type AND y.component_code=x.component_code AND y.consumer_scope=x.consumer_scope)
    AND (v.implementation->'compatible_lanes') ? p_lane
   ORDER BY x.component_code
  LOOP
   -- Deterministic descriptor, contract, digest and L09 pin before proof; do not resolve an invalid descriptor.
   IF private.lf_agent_implementation_valid_v1(a.implementation) IS NOT TRUE
      OR a.contract IS DISTINCT FROM private.lf_component_contract_v1('AGENT',a.component_code)
      OR a.contract_sha256 IS DISTINCT FROM private.lf_component_digest_v1(a.contract)
      OR a.revision_sha256 IS DISTINCT FROM private.lf_component_revision_digest_v1('AGENT',a.component_code,a.contract,a.implementation)
      OR private.lf_component_pin_valid_v1(a.activation_id) IS NOT TRUE THEN CONTINUE; END IF;
   IF private.lf_component_activation_current_v1(a.activation_id) IS NOT TRUE THEN CONTINUE; END IF;
   candidate:=private.lf_component_resolve_pins_v1('AGENT','{}',jsonb_build_object(a.component_code,a.activation_id));
   IF candidate->a.component_code IS DISTINCT FROM a.implementation THEN CONTINUE; END IF;
   count0:=count0+1;
   result0:=jsonb_build_object('component_type','AGENT','component_code',a.component_code,'activation_id',a.activation_id,
     'revision_sha256',a.revision_sha256,'contract_sha256',a.contract_sha256,'descriptor',a.implementation);
  END LOOP;
  IF count0<>1 THEN
    r:=private.lf_agent_report_add_v1(r,'component',CASE WHEN count0=0 THEN 'DEPENDENCIES_AGENT_COMPONENT_UNAVAILABLE' ELSE 'DEPENDENCIES_AGENT_COMPONENT_AMBIGUOUS' END);
  ELSE r:=jsonb_set(r,ARRAY['domains','component'],'"PASS"'::jsonb,true); END IF;
 ELSE r:=jsonb_set(r,ARRAY['domains_not_run'],'["component"]',true);
 END IF;
 RETURN jsonb_build_object('schema_version','LF_HARNESS_AGENT_RESOLUTION_V1','outcome',CASE WHEN r->>'verdict'='PASS' THEN 'RESOLVED' ELSE 'FAIL' END,
  'execution_id',p_execution_id,'lane',p_lane,'component',CASE WHEN r->>'verdict'='PASS' THEN result0 END,
  'code',r#>>'{failures,0,code}','action',r#>>'{failures,0,action}','validation_report',r,'effect_authority',false);
END $$;
REVOKE ALL ON FUNCTION public.lf_harness_agent_resolve_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_harness_agent_resolve_v1(text,text,text,jsonb) TO service_role;
COMMIT;
