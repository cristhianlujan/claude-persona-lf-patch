BEGIN;
-- Candidate PEP and typed sandbox consumer. No rule judgment or contract
-- activation is synthesized. Until competent EFFECT authority exists, the
-- existing refusal remains operative.
DO $authority$
DECLARE tr public.lf_operation_execution%ROWTYPE;
BEGIN
 SELECT e.* INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_code ~ '^[0-9]{14}_lf_harness_d04_sandbox_effect_authority_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 FOR SHARE;
 IF public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'NORMATIVE_DECLARATION_TRAIN_AUTHORITY_REQUIRED'; END IF;
END $authority$;

-- Add an optional operation discriminator to the existing shared action
-- selector. Historical selectors have exactly their former semantics.
-- A nonmatching operation is not a positive NOT_DUE declaration.
DO $d04_scope_preimage$
DECLARE f0 pg_proc%ROWTYPE;
BEGIN
 SELECT * INTO STRICT f0 FROM pg_proc WHERE oid='plataforma.nucleo_momento_coincide_v1(jsonb,jsonb)'::regprocedure;
 IF f0.prosrc IS DISTINCT FROM $prior_body0$
DECLARE required0 text[]:=ARRAY['lifecycle_stage','event_contract_ref','event_contract_sha256','domain','effect_scope'];
BEGIN
 IF jsonb_typeof(p_selector) IS DISTINCT FROM 'object' OR jsonb_typeof(p_contexto) IS DISTINCT FROM 'object' THEN RETURN false;END IF;
 IF NOT p_selector ? 'selector_kind' THEN RETURN p_selector=p_contexto;END IF;
 IF p_selector->>'selector_kind'='SHARED_EVENT_ACTION_CONTRACT' THEN
  required0:=required0||ARRAY['harness_action','occurrence_schema_version'];
  IF p_selector->>'occurrence_schema_version' IS DISTINCT FROM 'LF_HARNESS_OCCURRENCE_BINDING_V1'
   OR coalesce(p_selector->>'harness_action','') !~ '^[A-Z][A-Z_]*$' THEN RETURN false;END IF;
 ELSIF p_selector->>'selector_kind' IS DISTINCT FROM 'SHARED_EVENT_CONTRACT' THEN RETURN false;END IF;
 IF NOT p_selector ?& required0 OR (SELECT count(*) FROM jsonb_object_keys(p_selector))<>cardinality(required0)+1
 OR EXISTS(SELECT 1 FROM unnest(required0) k WHERE jsonb_typeof(p_selector->k) IS DISTINCT FROM 'string' OR nullif(btrim(p_selector->>k),'') IS NULL)
 OR coalesce(p_selector->>'event_contract_sha256','') !~ '^[0-9a-f]{64}$'
 OR coalesce(p_contexto->>'operation_revision_sha256','') !~ '^[0-9a-f]{64}$'
 OR nullif(btrim(p_contexto->>'operation_code'),'') IS NULL THEN RETURN false;END IF;
 RETURN NOT EXISTS(SELECT 1 FROM unnest(required0) k WHERE p_selector->k IS DISTINCT FROM p_contexto->k);
END $prior_body0$
  OR f0.provolatile IS DISTINCT FROM 'i'::"char"
  OR f0.prosecdef IS DISTINCT FROM false
  OR f0.prorettype IS DISTINCT FROM 'boolean'::regtype
  OR f0.prolang IS DISTINCT FROM (SELECT oid FROM pg_language WHERE lanname='plpgsql')
  OR f0.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL='Static selector preimage unresolved'; END IF;
 SELECT * INTO STRICT f0 FROM pg_proc WHERE oid='plataforma.nucleo_aplicabilidad_metadata_problema_v1(jsonb,jsonb)'::regprocedure;
 IF f0.prosrc IS DISTINCT FROM $prior_body1$
DECLARE g jsonb;moment0 jsonb;ctx jsonb;r jsonb;matching int;paths jsonb;sub0 jsonb;actual jsonb;req jsonb;
BEGIN
 IF jsonb_typeof(m) IS DISTINCT FROM 'object' OR m->>'schema_version' IS DISTINCT FROM 'NUCLEO_APPLICABILITY_V1'
 OR jsonb_typeof(m->'groups') IS DISTINCT FROM 'array' OR jsonb_array_length(m->'groups')=0
 THEN RETURN 'INVALID_APPLICABILITY_METADATA';END IF;
 -- The same versioned ficha may carry a complete internal definition
 -- before the external contracts and producer bindings are agreed.
 IF m->>'binding_state'='UNBOUND' THEN
  IF NOT m ?& ARRAY['schema_version','binding_state','scope_semantic','groups'] OR
     (SELECT count(*) FROM jsonb_object_keys(m))<>4
     OR jsonb_typeof(m->'scope_semantic') IS DISTINCT FROM 'string' OR nullif(btrim(m->>'scope_semantic'),'') IS NULL
  THEN RETURN 'UNBOUND_SCOPE_INVALID';END IF;
  SELECT jsonb_agg(value->'condition_path') INTO paths FROM jsonb_array_elements(m->'groups');
  IF plataforma.nucleo_particion_condicion_valida_v1(c,paths) IS NOT TRUE THEN RETURN 'INVALID_PARTITION';END IF;
  FOR g IN SELECT value FROM jsonb_array_elements(m->'groups') LOOP
   IF jsonb_typeof(g) IS DISTINCT FROM 'object' OR NOT g ?& ARRAY['condition_path','required_facts','requirements']
    OR (SELECT count(*) FROM jsonb_object_keys(g))<>3 OR jsonb_typeof(g->'required_facts') IS DISTINCT FROM 'array'
    OR jsonb_typeof(g->'requirements') IS DISTINCT FROM 'array' THEN RETURN 'UNBOUND_GROUP_INVALID';END IF;
   sub0:=c#>ARRAY(SELECT jsonb_array_elements_text(g->'condition_path'));
   SELECT coalesce(jsonb_agg(k ORDER BY k COLLATE "C"),'[]'::jsonb) INTO actual
    FROM (SELECT DISTINCT x.value#>>'{}' AS k FROM jsonb_path_query(sub0,'$.**.hecho') AS x(value)) a;
   IF actual IS DISTINCT FROM g->'required_facts'
    OR jsonb_array_length(g->'requirements')<>jsonb_array_length(actual)
    OR (SELECT count(DISTINCT x->>'fact_code') FROM jsonb_array_elements(g->'requirements') x)<>jsonb_array_length(actual)
   THEN RETURN 'UNBOUND_FACT_COVERAGE_INVALID';END IF;
   FOR req IN SELECT value FROM jsonb_array_elements(g->'requirements') LOOP
    IF jsonb_typeof(req) IS DISTINCT FROM 'object' OR NOT req ?& ARRAY['fact_code','value_type','when_due_semantic']
     OR (SELECT count(*) FROM jsonb_object_keys(req))<>3
     OR NOT actual ? (req->>'fact_code') OR jsonb_typeof(req->'when_due_semantic') IS DISTINCT FROM 'string'
     OR nullif(btrim(req->>'when_due_semantic'),'') IS NULL
     OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=req->>'fact_code' AND h.tipo_dato=req->>'value_type')
    THEN RETURN 'UNBOUND_FACT_REQUIREMENT_INVALID';END IF;
   END LOOP;
  END LOOP;
  RETURN NULL;
 END IF;
 IF m ? 'binding_state' AND m->>'binding_state' IS DISTINCT FROM 'BOUND' THEN RETURN 'BINDING_STATE_INVALID';END IF;
 FOR g IN SELECT value FROM jsonb_array_elements(m->'groups') LOOP
  IF jsonb_typeof(g->'moments') IS DISTINCT FROM 'array' OR jsonb_array_length(g->'moments')=0
  THEN RETURN 'MOMENTS_MISSING';END IF;
  FOR moment0 IN SELECT value FROM jsonb_array_elements(g->'moments') LOOP
   ctx:=moment0->'context';
   IF jsonb_typeof(ctx) IS DISTINCT FROM 'object' THEN RETURN 'INVALID_MOMENT_CONTEXT';END IF;
   IF ctx ? 'selector_kind' THEN
    ctx:=(ctx-'selector_kind')||jsonb_build_object('operation_code','SHAPE_ONLY','operation_revision_sha256',repeat('0',64));
   END IF;
   r:=plataforma.nucleo_aplicabilidad_grupos_v1(c,m,ctx);
   IF r ? 'reason' THEN RETURN r->>'reason';END IF;
   SELECT count(*) INTO matching FROM jsonb_array_elements(r->'groups') x
   WHERE x->'condition_path'=g->'condition_path' AND x->>'disposition'=moment0->>'disposition';
   IF matching<>1 THEN RETURN 'AMBIGUOUS_OR_UNMATCHED_MOMENT';END IF;
  END LOOP;
 END LOOP;
 RETURN NULL;
EXCEPTION WHEN invalid_parameter_value OR invalid_text_representation THEN
 RETURN 'INVALID_APPLICABILITY_METADATA';
END $prior_body1$
  OR f0.provolatile IS DISTINCT FROM 's'::"char"
  OR f0.prosecdef IS DISTINCT FROM false
  OR f0.prorettype IS DISTINCT FROM 'text'::regtype
  OR f0.prolang IS DISTINCT FROM (SELECT oid FROM pg_language WHERE lanname='plpgsql')
  OR f0.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog, plataforma']
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL='Static selector preimage unresolved'; END IF;
END $d04_scope_preimage$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_momento_coincide_v1(p_selector jsonb, p_contexto jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE required0 text[]:=ARRAY['lifecycle_stage','event_contract_ref','event_contract_sha256','domain','effect_scope'];
BEGIN
 IF jsonb_typeof(p_selector) IS DISTINCT FROM 'object' OR jsonb_typeof(p_contexto) IS DISTINCT FROM 'object' THEN RETURN false;END IF;
 IF NOT p_selector ? 'selector_kind' THEN RETURN p_selector=p_contexto;END IF;
 IF p_selector->>'selector_kind'='SHARED_EVENT_ACTION_CONTRACT' THEN
  required0:=required0||ARRAY['harness_action','occurrence_schema_version'];
  IF p_selector ? 'operation_code' THEN
   IF p_selector->>'effect_scope' IS DISTINCT FROM 'EFFECT'
    OR jsonb_typeof(p_contexto->'operation_code') IS DISTINCT FROM 'string'
   THEN RETURN false;END IF;
   required0:=required0||ARRAY['operation_code'];
  END IF;
  IF p_selector->>'occurrence_schema_version' IS DISTINCT FROM 'LF_HARNESS_OCCURRENCE_BINDING_V1'
   OR coalesce(p_selector->>'harness_action','') !~ '^[A-Z][A-Z_]*$' THEN RETURN false;END IF;
 ELSIF p_selector->>'selector_kind' IS DISTINCT FROM 'SHARED_EVENT_CONTRACT' THEN RETURN false;END IF;
 IF NOT p_selector ?& required0 OR (SELECT count(*) FROM jsonb_object_keys(p_selector))<>cardinality(required0)+1
 OR EXISTS(SELECT 1 FROM unnest(required0) k WHERE jsonb_typeof(p_selector->k) IS DISTINCT FROM 'string' OR nullif(btrim(p_selector->>k),'') IS NULL)
 OR coalesce(p_selector->>'event_contract_sha256','') !~ '^[0-9a-f]{64}$'
 OR coalesce(p_contexto->>'operation_revision_sha256','') !~ '^[0-9a-f]{64}$'
 OR nullif(btrim(p_contexto->>'operation_code'),'') IS NULL THEN RETURN false;END IF;
 RETURN NOT EXISTS(SELECT 1 FROM unnest(required0) k WHERE p_selector->k IS DISTINCT FROM p_contexto->k);
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_aplicabilidad_metadata_problema_v1(c jsonb, m jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
DECLARE g jsonb;moment0 jsonb;ctx jsonb;r jsonb;matching int;paths jsonb;sub0 jsonb;actual jsonb;req jsonb;
BEGIN
 IF jsonb_typeof(m) IS DISTINCT FROM 'object' OR m->>'schema_version' IS DISTINCT FROM 'NUCLEO_APPLICABILITY_V1'
 OR jsonb_typeof(m->'groups') IS DISTINCT FROM 'array' OR jsonb_array_length(m->'groups')=0
 THEN RETURN 'INVALID_APPLICABILITY_METADATA';END IF;
 -- The same versioned ficha may carry a complete internal definition
 -- before the external contracts and producer bindings are agreed.
 IF m->>'binding_state'='UNBOUND' THEN
  IF NOT m ?& ARRAY['schema_version','binding_state','scope_semantic','groups'] OR
     (SELECT count(*) FROM jsonb_object_keys(m))<>4
     OR jsonb_typeof(m->'scope_semantic') IS DISTINCT FROM 'string' OR nullif(btrim(m->>'scope_semantic'),'') IS NULL
  THEN RETURN 'UNBOUND_SCOPE_INVALID';END IF;
  SELECT jsonb_agg(value->'condition_path') INTO paths FROM jsonb_array_elements(m->'groups');
  IF plataforma.nucleo_particion_condicion_valida_v1(c,paths) IS NOT TRUE THEN RETURN 'INVALID_PARTITION';END IF;
  FOR g IN SELECT value FROM jsonb_array_elements(m->'groups') LOOP
   IF jsonb_typeof(g) IS DISTINCT FROM 'object' OR NOT g ?& ARRAY['condition_path','required_facts','requirements']
    OR (SELECT count(*) FROM jsonb_object_keys(g))<>3 OR jsonb_typeof(g->'required_facts') IS DISTINCT FROM 'array'
    OR jsonb_typeof(g->'requirements') IS DISTINCT FROM 'array' THEN RETURN 'UNBOUND_GROUP_INVALID';END IF;
   sub0:=c#>ARRAY(SELECT jsonb_array_elements_text(g->'condition_path'));
   SELECT coalesce(jsonb_agg(k ORDER BY k COLLATE "C"),'[]'::jsonb) INTO actual
    FROM (SELECT DISTINCT x.value#>>'{}' AS k FROM jsonb_path_query(sub0,'$.**.hecho') AS x(value)) a;
   IF actual IS DISTINCT FROM g->'required_facts'
    OR jsonb_array_length(g->'requirements')<>jsonb_array_length(actual)
    OR (SELECT count(DISTINCT x->>'fact_code') FROM jsonb_array_elements(g->'requirements') x)<>jsonb_array_length(actual)
   THEN RETURN 'UNBOUND_FACT_COVERAGE_INVALID';END IF;
   FOR req IN SELECT value FROM jsonb_array_elements(g->'requirements') LOOP
    IF jsonb_typeof(req) IS DISTINCT FROM 'object' OR NOT req ?& ARRAY['fact_code','value_type','when_due_semantic']
     OR (SELECT count(*) FROM jsonb_object_keys(req))<>3
     OR NOT actual ? (req->>'fact_code') OR jsonb_typeof(req->'when_due_semantic') IS DISTINCT FROM 'string'
     OR nullif(btrim(req->>'when_due_semantic'),'') IS NULL
     OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=req->>'fact_code' AND h.tipo_dato=req->>'value_type')
    THEN RETURN 'UNBOUND_FACT_REQUIREMENT_INVALID';END IF;
   END LOOP;
  END LOOP;
  RETURN NULL;
 END IF;
 IF m ? 'binding_state' AND m->>'binding_state' IS DISTINCT FROM 'BOUND' THEN RETURN 'BINDING_STATE_INVALID';END IF;
 FOR g IN SELECT value FROM jsonb_array_elements(m->'groups') LOOP
  IF jsonb_typeof(g->'moments') IS DISTINCT FROM 'array' OR jsonb_array_length(g->'moments')=0
  THEN RETURN 'MOMENTS_MISSING';END IF;
  FOR moment0 IN SELECT value FROM jsonb_array_elements(g->'moments') LOOP
   ctx:=moment0->'context';
   IF jsonb_typeof(ctx) IS DISTINCT FROM 'object' THEN RETURN 'INVALID_MOMENT_CONTEXT';END IF;
   IF ctx ? 'selector_kind' THEN
    ctx:=(ctx-'selector_kind')||jsonb_build_object('operation_code',coalesce(ctx->>'operation_code','SHAPE_ONLY'),'operation_revision_sha256',repeat('0',64));
   END IF;
   IF g->'fact_resolver_refs'='{}'::jsonb AND jsonb_typeof(g->'required_facts')='array'
      AND jsonb_array_length(g->'required_facts')>0 THEN
    IF (SELECT count(*) FROM public.lf_operation_contracts oc
     CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(oc.allowed#>'{lifecycle,events}')='array'
      THEN oc.allowed#>'{lifecycle,events}' ELSE '[]'::jsonb END) q(ev)
     JOIN public.lf_operation_step_contracts sc ON sc.operation_code=oc.operation_code
      AND sc.step_id=ev->>'step_id' AND sc.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
     JOIN private.lf_lifecycle_stages_v1 st ON st.stage=private.lf_step_stage_v1(oc.operation_code,sc.step_id)
     JOIN private.lf_harness_event_map_v1 em ON em.harness_event=ev->>'harness_action' AND em.event_code=ev->>'event_code'
     JOIN public.v_lf_event_contract_provenance_effective_v4 ec ON ec.event_type=em.event_code
      AND ec.provenance_valid AND ec.contract_sha256=ev->>'event_contract_sha256'
     JOIN pg_proc f ON f.oid=to_regprocedure(ev->>'producer_ref') AND f.prokind='f'
     WHERE oc.operation_code=ctx->>'operation_code'
      AND oc.contract_code=moment0#>>'{exclusion_source,contract_code}'
      AND oc.contract_sha=moment0#>>'{exclusion_source,contract_sha256}'
      AND oc.contract_sha=private.lf_sha256_jsonb_v1(jsonb_build_object(
       'operation_code',oc.operation_code,'contract_code',oc.contract_code,'contract_path',oc.contract_path,
       'allowed',oc.allowed,'blocked',oc.blocked,'required_before_write',oc.required_before_write,'required_after_write',oc.required_after_write))
      AND oc.allowed->>'effect_class'='SANDBOX_SCOPED_WRITE' AND oc.allowed->'sandbox_only'='true'::jsonb
      AND oc.allowed->'production_allowed'='false'::jsonb
      AND ((oc.status='CANDIDATO_READ_ONLY' AND oc.allowed->>'authority_ceiling'='CONTEXT_DECLARATION_ONLY'
       AND oc.allowed->'runtime_effect_enabled'='false'::jsonb) OR
       (oc.status='ACTIVE_ENFORCEMENT' AND oc.allowed->'runtime_effect_enabled'='true'::jsonb))
      AND oc.allowed#>>'{lifecycle,domain}'=ctx->>'domain'
      AND st.effect_stage AND st.normative_basis='CURRENT' AND st.stage=ctx->>'lifecycle_stage'
      AND em.harness_event=ctx->>'harness_action' AND ec.contract_sha256=ctx->>'event_contract_sha256'
      AND 'supabase://private/lf_event_type_contracts_v2/'||ec.event_type=ctx->>'event_contract_ref'
      AND ev->>'step_contract_sha256'=private.lf_step_contract_set_v1(oc.operation_code)->>sc.step_id
      AND ev->>'producer_definition_sha256'=encode(sha256(convert_to(pg_get_functiondef(f.oid),'UTF8')),'hex')
      AND jsonb_typeof(g->'required_facts')='array'
      AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(g->'required_facts') k(fact)
       WHERE NOT EXISTS(
        SELECT 1 FROM plataforma.nucleo_regla_versiones prior
        CROSS JOIN LATERAL jsonb_array_elements(prior.ficha#>'{aplicabilidad,groups}') pg
        WHERE prior.regla=ev#>>ARRAY['normative_applicability',k.fact,'exclusion_basis','rule']
         AND prior.version::text=ev#>>ARRAY['normative_applicability',k.fact,'exclusion_basis','version']
         AND prior.estado='PUBLICADA' AND prior.condicion=c
         AND plataforma.nucleo_hash_paquete_v1(prior.regla,prior.version)=
          ev#>>ARRAY['normative_applicability',k.fact,'exclusion_basis','package_digest']
         AND pg->'condition_path'=g->'condition_path' AND pg->'required_facts'=g->'required_facts'
         AND pg->'requirements'=g->'requirements'
         AND ev#>ARRAY['normative_applicability',k.fact,'exclusion_basis','condition_path']=g->'condition_path'
         AND ev#>>ARRAY['normative_applicability',k.fact,'exclusion_basis','policy_sha256']=
          private.lf_component_digest_v1(oc.allowed->'sandbox_construction')
         AND ev#>>ARRAY['normative_applicability',k.fact,'disposition']='NOT_DUE'
         AND jsonb_typeof(ev#>ARRAY['normative_applicability',k.fact,'reason'])='string'
         AND nullif(btrim(ev#>>ARRAY['normative_applicability',k.fact,'reason']),'') IS NOT NULL)
       OR EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(ev->'normative_outputs')='array'
          THEN ev->'normative_outputs' ELSE '[]'::jsonb END) d
         WHERE d->'fact_resolver_refs' ? k.fact)))<>1
    THEN RETURN 'FACT_RESOLVER_EXCLUSION_SOURCE_UNVERIFIED';END IF;
   END IF;
   r:=plataforma.nucleo_aplicabilidad_grupos_v1(c,m,ctx);
   IF r ? 'reason' THEN RETURN r->>'reason';END IF;
   SELECT count(*) INTO matching FROM jsonb_array_elements(r->'groups') x
   WHERE x->'condition_path'=g->'condition_path' AND x->>'disposition'=moment0->>'disposition';
   IF matching<>1 THEN RETURN 'AMBIGUOUS_OR_UNMATCHED_MOMENT';END IF;
  END LOOP;
 END LOOP;
 RETURN NULL;
EXCEPTION WHEN invalid_parameter_value OR invalid_text_representation THEN
 RETURN 'INVALID_APPLICABILITY_METADATA';
END $function$;

-- Context-specific resolver mapping is additive; v2/v3 metadata and the
-- NO_EFFECT resolver remain unchanged. A complete binding is not authority.
CREATE OR REPLACE FUNCTION plataforma.nucleo_aplicabilidad_grupos_v1(p_condicion jsonb, p_metadata jsonb, p_contexto jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
DECLARE g jsonb;m jsonb;paths jsonb;sub jsonb;hechos jsonb;bindings jsonb;
        ctx jsonb;matches int;disposition text;selected_bindings jsonb;moment_bindings jsonb;outcome jsonb:='[]'::jsonb;
        excluded_only boolean;
        required_keys text[]:=ARRAY['operation_code','operation_revision_sha256','lifecycle_stage','event_contract_ref','effect_scope'];
BEGIN
 IF jsonb_typeof(p_metadata) IS DISTINCT FROM 'object'
 OR jsonb_typeof(p_metadata->'groups') IS DISTINCT FROM 'array'
 OR jsonb_typeof(p_contexto) IS DISTINCT FROM 'object'
 OR p_metadata->>'schema_version' IS DISTINCT FROM 'NUCLEO_APPLICABILITY_V1'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','INVALID_CONTRACT_OR_CONTEXT');END IF;
 -- Internal normative definition may be complete before the integration binding.
 -- Unbound never selects an event, asserts NOT_DUE or grants effect authority.
 IF p_metadata->>'binding_state'='UNBOUND' THEN
  RETURN jsonb_build_object('status','UNDETERMINED','reason','INTEGRATION_BINDING_PENDING','effect_authority',false);
 END IF;
 IF NOT p_contexto ?& required_keys OR EXISTS(SELECT 1 FROM unnest(required_keys) k
 WHERE jsonb_typeof(p_contexto->k) IS DISTINCT FROM 'string' OR btrim(p_contexto->>k)='')
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','INCOMPLETE_CONTEXT');END IF;
 IF (p_contexto->>'operation_revision_sha256') !~ '^[0-9a-f]{64}$' THEN
 RETURN jsonb_build_object('status','UNDETERMINED','reason','INVALID_REVISION');END IF;
 SELECT jsonb_agg(value->'condition_path') INTO paths FROM jsonb_array_elements(p_metadata->'groups');
 -- Use the same structural partition helper tested in MN2-B.
 IF NOT plataforma.nucleo_particion_condicion_valida_v1(p_condicion,paths) THEN
 RETURN jsonb_build_object('status','UNDETERMINED','reason','INVALID_PARTITION');END IF;
 FOR g IN SELECT value FROM jsonb_array_elements(p_metadata->'groups') LOOP
  sub:=p_condicion#>ARRAY(SELECT jsonb_array_elements_text(g->'condition_path'));
  SELECT coalesce(jsonb_agg(DISTINCT value),'[]'::jsonb) INTO hechos
  FROM jsonb_path_query(sub,'$.**.hecho') x(value);
  bindings:=g->'fact_resolver_refs';
  IF jsonb_typeof(g->'moments') IS DISTINCT FROM 'array' OR jsonb_array_length(g->'moments')=0 THEN
  RETURN jsonb_build_object('status','UNDETERMINED','reason','MOMENTS_MISSING');END IF;
  -- A complete, exact D04 exclusion pair needs no fictitious resolver.
  -- Publication verifies the declaration; selector shape is not authority.
  excluded_only:=coalesce(p_metadata->>'binding_state'='BOUND' AND bindings='{}'::jsonb
   AND jsonb_typeof(g->'required_facts')='array'
   AND jsonb_array_length(g->'required_facts')=jsonb_array_length(hechos)
   AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(hechos) h WHERE NOT g->'required_facts' ? h)
   AND jsonb_array_length(g->'moments')=2
   AND (SELECT count(DISTINCT x#>>'{context,harness_action}') FROM jsonb_array_elements(g->'moments') x)=2
   AND (SELECT count(DISTINCT x->'exclusion_source') FROM jsonb_array_elements(g->'moments') x)=1
   AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(g->'moments') x
    WHERE x->>'disposition' IS DISTINCT FROM 'NOT_DUE' OR x ? 'fact_resolver_refs'
     OR x#>>'{context,selector_kind}' IS DISTINCT FROM 'SHARED_EVENT_ACTION_CONTRACT'
     OR x#>>'{context,operation_code}' IS DISTINCT FROM 'HARNESS_SANDBOX_AUDIT_LF'
     OR x#>>'{context,effect_scope}' IS DISTINCT FROM 'EFFECT'
     OR x#>>'{context,lifecycle_stage}' IS DISTINCT FROM 'E9'
     OR coalesce(x#>>'{context,harness_action}','') NOT IN ('ENTER','COMPLETE')
     OR jsonb_typeof(x->'exclusion_source') IS DISTINCT FROM 'object'
     OR nullif(btrim(x#>>'{exclusion_source,contract_code}'),'') IS NULL
     OR coalesce(x#>>'{exclusion_source,contract_sha256}','') !~ '^[0-9a-f]{64}$'),false);
  IF jsonb_typeof(bindings) IS DISTINCT FROM 'object' OR
    (NOT excluded_only AND EXISTS(SELECT 1 FROM jsonb_array_elements_text(hechos) h WHERE NOT bindings ? h)) OR
    EXISTS(SELECT 1 FROM jsonb_each(bindings) x WHERE NOT hechos ? x.key
       OR jsonb_typeof(x.value) IS DISTINCT FROM 'string' OR btrim(x.value#>>'{}')='')
  THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','FACT_RESOLVER_BINDING_INVALID');END IF;
  matches:=0;disposition:='UNDETERMINED';selected_bindings:=bindings;
  FOR m IN SELECT value FROM jsonb_array_elements(g->'moments') LOOP
   ctx:=m->'context';
   IF jsonb_typeof(ctx) IS DISTINCT FROM 'object' OR coalesce(m->>'disposition','') NOT IN ('APPLICABLE_DUE','NOT_DUE')
   THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','MOMENT_INVALID');END IF;
   IF ctx ? 'selector_kind' THEN
    -- Validate declared selector shape without relying on the current caller.
    IF NOT plataforma.nucleo_momento_coincide_v1(ctx,ctx||jsonb_build_object('operation_code',coalesce(ctx->>'operation_code','SHAPE_ONLY'),'operation_revision_sha256',repeat('0',64)))
    THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','MOMENT_INVALID');END IF;
   ELSIF NOT ctx ?& required_keys OR EXISTS(SELECT 1 FROM unnest(required_keys) k WHERE jsonb_typeof(ctx->k) IS DISTINCT FROM 'string' OR btrim(ctx->>k)='')
     OR (ctx->>'operation_revision_sha256') !~ '^[0-9a-f]{64}$'
   THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','MOMENT_INVALID');END IF;
   -- A successor may bind an exact moment to a different competent
   -- resolver. Historical metadata without this optional key retains its
   -- original group mapping. No implicit fallback from an invalid override.
   moment_bindings:=bindings;
   IF m ? 'fact_resolver_refs' THEN
    moment_bindings:=m->'fact_resolver_refs';
    IF m->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE'
     OR jsonb_typeof(moment_bindings) IS DISTINCT FROM 'object'
     OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(hechos) h WHERE NOT moment_bindings ? h)
     OR EXISTS(SELECT 1 FROM jsonb_each(moment_bindings) x WHERE NOT hechos ? x.key
       OR jsonb_typeof(x.value) IS DISTINCT FROM 'string' OR btrim(x.value#>>'{}')='')
    THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','FACT_RESOLVER_BINDING_INVALID');END IF;
   END IF;
   IF plataforma.nucleo_momento_coincide_v1(ctx,p_contexto) THEN
    matches:=matches+1;disposition:=m->>'disposition';selected_bindings:=moment_bindings;
   END IF;
  END LOOP;
  IF matches<>1 THEN disposition:='UNDETERMINED';END IF;
  outcome:=outcome||jsonb_build_array(jsonb_build_object('condition_path',g->'condition_path',
    'disposition',disposition,'required_facts',CASE WHEN disposition='APPLICABLE_DUE' THEN hechos ELSE '[]'::jsonb END,
    'fact_resolver_refs',CASE WHEN disposition='APPLICABLE_DUE' THEN selected_bindings ELSE '{}'::jsonb END));
 END LOOP;
 RETURN jsonb_build_object('status',CASE WHEN EXISTS(SELECT 1 FROM jsonb_array_elements(outcome) x
 WHERE x->>'disposition'='UNDETERMINED') THEN 'UNDETERMINED' ELSE 'SELECTED' END,
 'groups',outcome,'effect_authority',false);
END $function$;

CREATE OR REPLACE FUNCTION public.lf_execution_transition_decide_v1(p_execution_id text, p_step_id text, p_event text, p_occurrence jsonb DEFAULT '{}'::jsonb, p_facts jsonb DEFAULT '{}'::jsonb, p_evidence_refs jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; st private.lf_lifecycle_stages_v1%ROWTYPE;
 src private.lf_execution_transition_receipts_v1%ROWTYPE; structural jsonb; ctx jsonb; ctx_sha text;
 occ jsonb; transport jsonb; phase text:='REJECTED'; reason0 text; event0 text; scope0 text;
 ref0 jsonb; ref_text text; parts text[]; ids jsonb:='[]'::jsonb; consumer jsonb; material jsonb;
 nstatus text:='NOT_EVALUATED'; nreason text; codes jsonb; decision text; core jsonb; rsha text;
 producer_proof jsonb; producer_receipts jsonb:='[]'::jsonb;
 caller0 jsonb; caller_bound boolean:=false;
 effect_req jsonb; effect_identity jsonb; rule0 record; rule_digest text; groups0 jsonb;
 lock_row0 public.lf_operation_execution%ROWTYPE; lock_clock0 timestamptz; identity_oid0 regprocedure;
 effect_authority0 boolean:=false;
 completion_verified0 boolean:=false; completion_proof0 jsonb; completion_material0 jsonb;
 completion_rederived0 jsonb; completion_ref0 text[]; completion_count0 int:=0;
 shared_material0 jsonb; shared_rederived0 jsonb;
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
 codes:=coalesce(structural->'codes','[]'::jsonb);
 scope0:=CASE WHEN st.effect_stage THEN 'EFFECT' ELSE 'NO_EFFECT' END;
 transport:=jsonb_build_object('authority_receipt_ref',p_occurrence->>'authority_receipt_ref',
  'request_sha256',p_occurrence->>'request_sha256');
 -- Transport metadata is derived by the existing authenticated Edge. Match
 -- the admitted execution; never promote the metadata itself to authority.
 IF st.effect_stage THEN
  caller0:=p_occurrence->'authenticated_caller';
  caller_bound:=coalesce(jsonb_typeof(caller0)='object'
   AND caller0->>'method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
   AND e.status='IN_PROGRESS'
   AND nullif(e.manifest->>'governed_caller_method','') IS NOT NULL
   AND caller0->>'repository'=e.manifest->>'caller_repository'
   AND caller0->>'workflow_ref'=e.manifest->>'caller_workflow_ref'
   AND caller0->>'workflow_sha'=e.manifest->>'caller_workflow_sha'
   AND caller0->>'workflow_sha' ~ '^[0-9a-f]{40}$'
   AND caller0->>'run_id' ~ '^[0-9]{1,30}$'
   AND transport->>'authority_receipt_ref'=
       'github-oidc://'||(caller0->>'repository')||'/actions/runs/'||(caller0->>'run_id'),false);
  transport:=transport||jsonb_build_object('execution_context_bound',caller_bound);
  IF caller_bound THEN
   transport:=transport||jsonb_build_object('authenticated_caller',jsonb_build_object(
    'method',caller0->>'method','repository',caller0->>'repository',
    'workflow_ref',caller0->>'workflow_ref','workflow_sha',caller0->>'workflow_sha',
    'run_id',caller0->>'run_id'));
  END IF;
 END IF;
 -- Recompute the typed request identity from the database, never from a
 -- caller-supplied assertion of authority. Prepare and reuse must match.
 effect_req:=p_occurrence->'sandbox_effect_request';
 IF st.effect_stage AND p_event='ENTER' AND caller_bound
 AND jsonb_typeof(effect_req)='object'
 AND effect_req ?& ARRAY['dispatch_receipt_id','request','payload','lease_owner','lease_fence','actor_execution_id']
 AND (effect_req-ARRAY['dispatch_receipt_id','request','payload','lease_owner','lease_fence','actor_execution_id'])='{}'::jsonb
 AND coalesce(effect_req->>'dispatch_receipt_id','') ~ '^[0-9a-fA-F-]{36}$'
 AND coalesce(effect_req->>'lease_fence','') ~ '^[0-9]+$'
 AND jsonb_typeof(effect_req->'request')='object' AND jsonb_typeof(effect_req->'payload')='object' THEN
  BEGIN
   effect_identity:=private.lf_sandbox_effect_identity_v2(p_execution_id,
    (effect_req->>'dispatch_receipt_id')::uuid,effect_req->'request',effect_req->'payload',
    effect_req->>'lease_owner',(effect_req->>'lease_fence')::bigint,effect_req->>'actor_execution_id');
  EXCEPTION WHEN data_exception OR raise_exception OR no_data_found OR too_many_rows THEN
   effect_identity:=NULL;
  END;
  IF effect_identity->>'schema_version'='LF_SANDBOX_PRE_EFFECT_IDENTITY_V1'
   AND effect_identity->>'execution_id'=p_execution_id AND effect_identity->>'operation_code'=e.operation_code
   AND effect_identity#>>'{plan,scope}'='SANDBOX_ONLY'
   AND effect_identity#>>'{plan,target_schema}'='public'
   AND effect_identity#>>'{plan,target_relation}'='lf_sandbox_runs'
   AND effect_identity#>'{plan,limit}'='1'::jsonb
   AND effect_identity->'effect_authority'='false'::jsonb THEN
   -- The typed identity has already acquired the execution lock. Re-read that
   -- same row under lock and seal the actual fence and real-time observation.
   SELECT * INTO lock_row0 FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
   lock_clock0:=clock_timestamp();
   identity_oid0:=to_regprocedure('private.lf_sandbox_effect_identity_v2(text,uuid,jsonb,jsonb,text,bigint,text)');
   IF lock_row0.status IS DISTINCT FROM 'IN_PROGRESS'
    OR lock_row0.lease_owner IS DISTINCT FROM effect_req->>'lease_owner'
    OR lock_row0.lease_fence IS DISTINCT FROM (effect_req->>'lease_fence')::bigint
    OR lock_row0.lease_expires_at IS NULL OR lock_row0.lease_expires_at<=lock_clock0
    OR identity_oid0 IS NULL THEN effect_identity:=NULL;
   ELSE
    transport:=transport||jsonb_build_object('sandbox_effect_identity_sha256',private.lf_sha256_jsonb_v1(effect_identity),
     'sandbox_lock_readback',jsonb_build_object('execution_id',lock_row0.execution_id,'lease_owner',lock_row0.lease_owner,
      'lease_fence',lock_row0.lease_fence,'lease_expires_at',lock_row0.lease_expires_at,'checked_at',lock_clock0,
      'producer_definition_sha256',encode(sha256(convert_to(pg_get_functiondef(identity_oid0),'UTF8')),'hex')));
   END IF;
  ELSE effect_identity:=NULL; END IF;
 END IF;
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
   IF st.effect_stage THEN
    -- Compare the admitted workflow and the sealed prepared transport. A
    -- different run is recorded independently and is not a grant.
    caller_bound:=caller_bound
     AND src.decision_material#>'{transport,execution_context_bound}'='true'::jsonb
     AND coalesce((src.decision_material#>'{transport,authenticated_caller}')-'run_id'
                  = (transport->'authenticated_caller')-'run_id',false);
    caller_bound:=coalesce(caller_bound,false);
    IF effect_identity IS NOT NULL AND
     src.decision_material#>>'{transport,sandbox_effect_identity_sha256}' IS DISTINCT FROM
      transport->>'sandbox_effect_identity_sha256' THEN effect_identity:=NULL; END IF;
    transport:=transport||jsonb_build_object('execution_context_bound',caller_bound);
   END IF;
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
      SELECT l.receipt_payload->'normative_fact_material' INTO shared_material0
       FROM private.lf_evidence_ledger_v1 l WHERE l.receipt_id=parts[1]::uuid AND l.receipt_sha256=parts[2];
      IF (shared_material0->'facts') ?| ARRAY['ekb_preflight_relevant_valid','native_execution_bound'] THEN
       shared_rederived0:=private.lf_harness_prepare_fact_material_candidate_v1(
        p_execution_id,p_step_id,p_event,src.receipt_sha256,shared_material0->>'output_code');
       IF shared_rederived0->>'state' IS DISTINCT FROM 'MATERIAL_PREPARED'
        OR shared_rederived0->'material' IS DISTINCT FROM shared_material0
        OR shared_rederived0->>'subject_sha256' IS DISTINCT FROM producer_proof->>'subject_sha256'
       THEN reason0:='FACT_PRODUCER_MATERIAL_READBACK_MISMATCH';EXIT;END IF;
      END IF;
     END IF;
     ids:=ids||jsonb_build_array(parts[1]);
    END IF;
   END LOOP;
   IF reason0 IS NOT NULL THEN phase:='REJECTED';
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
  IF NOT caller_bound THEN
   codes:=codes||'"LIFECYCLE_EFFECT_OCCURRENCE_CONTEXT_UNBOUND"';
  END IF;
  IF caller_bound AND effect_identity IS NOT NULL AND phase='REUSED' AND p_event='ENTER'
   AND structural->>'decision'='ALLOW' AND jsonb_array_length(codes)=0 AND nstatus='CALCULATED_COMPLIANT'
   AND jsonb_array_length(producer_receipts)>0
   AND consumer#>>'{observation_readback,status}'='OBSERVATIONS_READBACK'
   AND effect_identity->>'contract_sha256'=ctx#>>'{harness,producer_binding,operation_contract_sha256}'
   AND EXISTS(SELECT 1 FROM public.lf_operation_contracts c
    WHERE c.operation_code=e.operation_code AND c.contract_code=ctx#>>'{harness,lifecycle_contract_code}'
     AND c.contract_sha=effect_identity->>'contract_sha256' AND c.status='ACTIVE_ENFORCEMENT'
     AND c.allowed->>'effect_class'='SANDBOX_SCOPED_WRITE' AND c.allowed->'sandbox_only'='true'::jsonb
     AND c.allowed->'production_allowed'='false'::jsonb AND c.allowed->'runtime_effect_enabled'='true'::jsonb) THEN
   SELECT v.version,v.ficha INTO rule0 FROM plataforma.nucleo_regla_versiones v
    WHERE v.regla='VERSIONED_CONTRACT_BOUNDARY' AND v.version=4 AND v.estado='PUBLICADA'
     AND v.vigente_hasta IS NULL AND v.ficha#>>'{aplicabilidad,binding_state}'='BOUND';
   IF FOUND AND jsonb_typeof(rule0.ficha#>'{aplicabilidad,groups}')='array'
    AND jsonb_array_length(rule0.ficha#>'{aplicabilidad,groups}')=7 THEN
    rule_digest:=plataforma.nucleo_hash_paquete_v1('VERSIONED_CONTRACT_BOUNDARY',rule0.version);
    groups0:=plataforma.nucleo_aplicabilidad_grupos_v1(rule0.ficha->'condicion',rule0.ficha->'aplicabilidad',
     jsonb_build_object('operation_code',e.operation_code,'operation_revision_sha256',occ->>'operation_revision_sha256',
      'lifecycle_stage',st.stage,'event_contract_ref',occ->>'event_contract_ref',
      'event_contract_sha256',occ->>'event_contract_sha256','effect_scope',scope0,'domain',occ->>'domain',
      'harness_action',p_event,'occurrence_schema_version',occ->>'schema_version'));
    effect_authority0:=coalesce(groups0->>'status'='SELECTED'
     AND EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(consumer#>'{calculation,manifest,rules}','[]'::jsonb)) r
      WHERE r->>'rule_code'='VERSIONED_CONTRACT_BOUNDARY' AND r->>'revision'=rule0.version::text
       AND r->>'digest'=rule_digest AND r->>'applicability'='SELECTED')
     AND EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(consumer#>'{observation_readback,observations}','[]'::jsonb)) o
      WHERE o->>'rule_code'='VERSIONED_CONTRACT_BOUNDARY' AND o->>'revision'=rule0.version::text
       AND o->>'digest'=rule_digest AND o->'occurrence'=occ
       AND o#>'{facts,operation_effect_mode_contract_valid}'='true'::jsonb),false);
   END IF;
  END IF;
  -- COMPLETE confirms the earlier authorized ENTER, never grants a second write.
  IF caller_bound AND phase='REUSED' AND p_event='COMPLETE'
   AND structural->>'decision'='ALLOW' AND jsonb_array_length(codes)=0
   AND nstatus='CALCULATED_COMPLIANT'
   AND consumer#>>'{observation_readback,status}'='OBSERVATIONS_READBACK' THEN
   SELECT v.version,v.ficha INTO rule0 FROM plataforma.nucleo_regla_versiones v
    WHERE v.regla='VERSIONED_CONTRACT_BOUNDARY' AND v.version=4 AND v.estado='PUBLICADA'
     AND v.vigente_hasta IS NULL AND v.ficha#>>'{aplicabilidad,binding_state}'='BOUND';
   IF FOUND THEN
    rule_digest:=plataforma.nucleo_hash_paquete_v1('VERSIONED_CONTRACT_BOUNDARY',rule0.version);
    groups0:=plataforma.nucleo_aplicabilidad_grupos_v1(rule0.ficha->'condicion',rule0.ficha->'aplicabilidad',
     jsonb_build_object('operation_code',e.operation_code,'operation_revision_sha256',occ->>'operation_revision_sha256',
      'lifecycle_stage',st.stage,'event_contract_ref',occ->>'event_contract_ref',
      'event_contract_sha256',occ->>'event_contract_sha256','effect_scope',scope0,'domain',occ->>'domain',
      'harness_action',p_event,'occurrence_schema_version',occ->>'schema_version'));
    IF groups0->>'status'='SELECTED'
     AND EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(consumer#>'{calculation,manifest,rules}','[]'::jsonb)) r
      WHERE r->>'rule_code'='VERSIONED_CONTRACT_BOUNDARY' AND r->>'revision'=rule0.version::text
       AND r->>'digest'=rule_digest AND r->>'applicability'='SELECTED')
     AND EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(consumer#>'{observation_readback,observations}','[]'::jsonb)) o
      WHERE o->>'rule_code'='VERSIONED_CONTRACT_BOUNDARY' AND o->>'revision'=rule0.version::text
       AND o->>'digest'=rule_digest AND o->'occurrence'=occ
       AND o#>'{facts,operation_effect_mode_contract_valid}'='true'::jsonb) THEN
     FOR completion_proof0 IN SELECT value FROM jsonb_array_elements(producer_receipts) LOOP
      completion_ref0:=regexp_match(completion_proof0->>'ledger_ref',
       '^supabase://private/lf_evidence_ledger_v1/([0-9a-f-]{36})#([0-9a-f]{64})$');
      CONTINUE WHEN completion_ref0 IS NULL OR completion_proof0->>'state' IS DISTINCT FROM 'PRODUCER_MATERIAL_BOUND';
      SELECT l.receipt_payload->'normative_fact_material' INTO completion_material0
       FROM private.lf_evidence_ledger_v1 l
       WHERE l.receipt_id=completion_ref0[1]::uuid AND l.receipt_sha256=completion_ref0[2]
        AND l.execution_id=p_execution_id AND l.subject_sha256=completion_proof0->>'subject_sha256';
      CONTINUE WHEN NOT FOUND OR completion_material0#>'{facts,operation_effect_mode_contract_valid,value}' IS DISTINCT FROM 'true'::jsonb;
      completion_rederived0:=private.lf_harness_prepare_fact_material_candidate_v1(
       p_execution_id,p_step_id,p_event,src.receipt_sha256,completion_material0->>'output_code');
      IF completion_rederived0->>'state'='MATERIAL_PREPARED'
       AND completion_rederived0->'effect_authority'='false'::jsonb
       AND completion_rederived0->'material'=completion_material0
       AND completion_rederived0->>'subject_sha256'=completion_proof0->>'subject_sha256'
       AND completion_material0#>>'{source_receipts,operation_effect_mode_contract_valid,authorization_receipt_sha256}' ~ '^[0-9a-f]{64}$'
       AND completion_material0#>>'{source_receipts,operation_effect_mode_contract_valid,terminal_receipt_sha256}' ~ '^[0-9a-f]{64}$'
       AND jsonb_typeof(completion_material0#>'{source_receipts,operation_effect_mode_contract_valid,terminal_ledger}')='object'
      THEN completion_count0:=completion_count0+1; END IF;
     END LOOP;
     completion_verified0:=completion_count0=1;
    END IF;
   END IF;
  END IF;
  IF NOT effect_authority0 AND NOT completion_verified0 THEN
   codes:=codes||'"LIFECYCLE_EFFECT_AUTHORITY_UNATTESTED"';
  END IF;
 END IF;
 decision:=CASE WHEN jsonb_array_length(codes)>0 OR structural->>'decision'='BLOCK' THEN 'BLOCK'
  ELSE coalesce(structural->>'decision','BLOCK') END;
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
  'normative_evidence_material',material,'effect_authority',effect_authority0,
  'sandbox_completion_readback_verified',completion_verified0,
  'sandbox_effect_candidate_identity',CASE WHEN phase='PREPARED' AND st.effect_stage AND p_event='ENTER'
    AND caller_bound AND effect_identity->'effect_authority'='false'::jsonb
    AND transport->>'sandbox_effect_identity_sha256'=private.lf_sha256_jsonb_v1(effect_identity) THEN effect_identity END,
  'sandbox_effect_identity',CASE WHEN effect_authority0 THEN effect_identity END,
  'sandbox_effect_rule_digest',CASE WHEN effect_authority0 THEN rule_digest END);
 rsha:=private.lf_sha256_jsonb_v1(core);
 INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,stage,event,decision,codes,stage_context_state,
  stage_context_sha256,structural_receipt_sha256,normative_status,normative_reason,normative_calculation_digest,
  occurrence,receipt_sha256,decision_material)
 VALUES(p_execution_id,p_step_id,st.stage,coalesce(p_event,''),decision,codes,ctx->>'state',ctx_sha,
  structural->>'receipt_sha256',nstatus,nreason,consumer#>>'{calculation,calculation_digest}',occ,rsha,core);
 RETURN core||jsonb_build_object('receipt_sha256',rsha);
END $function$;

-- Bind the existing D03 material producer to the separately sealed sandbox
-- contract identity. Preserve its original NO_EFFECT branch and ACL.
CREATE OR REPLACE FUNCTION private.lf_harness_prepare_fact_material_candidate_v1(
 p_execution_id text,p_step_id text,p_event text,p_prepared_sha text,p_output_code text
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $prep$
DECLARE ctx jsonb; b jsonb; pr private.lf_execution_transition_receipts_v1%ROWTYPE;
 o jsonb; d jsonb; rb jsonb; m jsonb; vals jsonb:='{}'::jsonb; kv record; n int;
 reason0 text; p_oid regprocedure; required0 jsonb; shape0 boolean; shape_oid regprocedure; contract0 jsonb; mode0 boolean; mode_oid regprocedure; stage_effect0 boolean;
 source0 private.lf_execution_transition_receipts_v1%ROWTYPE; source_count0 int; source_action0 text;source_sha0 text;
 boundary0 jsonb; proof0 jsonb; ledger_parts0 text[]; ledger0 jsonb; out_decl0 jsonb;
 resolver_oid0 regprocedure; value0 boolean; source_refs0 jsonb:='{}'::jsonb;
 prior_contract0 jsonb;continuity0 jsonb;
 effect_identity0 jsonb; sandbox_binding0 jsonb; dispatch_pin0 jsonb;
 effect_auth0 private.lf_execution_transition_receipts_v1%ROWTYPE;
 terminal0 jsonb; terminal_ledger0 jsonb; row0 jsonb; rule_digest0 text;
 lock_proof0 jsonb; effect_plan0 jsonb; identity_oid0 regprocedure; writer_oid0 regprocedure; relation_oid0 oid;
 current_lock0 public.lf_operation_execution%ROWTYPE;
 reserve_oid0 regprocedure; apply_oid0 regprocedure; dispatch_row0 private.lf_orchestrator_dispatch_receipts_v1%ROWTYPE; dispatch_guard0 jsonb; lock_def0 text; apply_def0 text;
 package_pin0 private.lf_execution_pins_v1; package_now0 jsonb; package_at0 jsonb;
 effect_pin0 private.lf_execution_pins_v1; scope_exec0 public.lf_operation_execution%ROWTYPE;
 coverage_rule0 record; coverage_group0 jsonb; coverage_selected0 jsonb; coverage_context0 jsonb;
 coverage_refs0 jsonb; coverage_ok0 boolean; coverage_exclusions_ok0 boolean; coverage_count0 int; coverage_node0 text;
 acl_ok0 boolean; transition_oid0 regprocedure; scope_contract0 public.lf_operation_contracts%ROWTYPE;
 owner_pin0 private.lf_execution_pins_v1; continuation_readback0 jsonb; continuity_proof0 jsonb; admission_caller0 jsonb;
 source_policy0 jsonb; source_policy_sha0 text; source_policy_version0 text; source_registry0 jsonb; source_revision0 private.lf_execution_pins_v1; source_material0 jsonb; source_ref0 jsonb; source_route0 jsonb; caller_transport0 jsonb;
 native_decl_execution0 public.lf_operation_execution%ROWTYPE; native_decl_pin0 private.lf_execution_pins_v1;
 ekb_scope0 jsonb; ekb_policy0 jsonb; ekb_context0 record; ekb_source0 record;
 ekb_packet0 jsonb; ekb_codes0 text[]; ekb_check0 jsonb; ekb_rule0 jsonb;
 ekb_checks0 jsonb:='[]'::jsonb; ekb_row0 record; ekb_ref0 text[];
 ekb_evidence0 jsonb; ekb_step0 text; ekb_attempt0 int; ekb_sha0 text;
 native_attestation0 jsonb; native_source0 jsonb; native_issuer0 text; native_source_resolver0 text;
 native_issuer_contract0 text; native_source_receipt0 record; native_source_count0 int;
BEGIN
 -- Provider input contract: SQL text arguments identify a sealed PREPARED
 -- receipt and declared output, not caller-supplied fact values. The three
 -- logical step inputs are recovered below from the receipt and admission pins.
 IF EXISTS (SELECT 1 FROM unnest(ARRAY[p_execution_id,p_step_id,p_event,p_output_code]) x(v)
             WHERE nullif(btrim(x.v),'') IS NULL)
 OR coalesce(p_prepared_sha,'') !~ '^[0-9a-f]{64}$'
 THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','FACT_MATERIAL_INPUT_SHAPE_INVALID',
   'material',NULL,'persisted',false,'provider_readback_verified',false,
   'fact_authority_verified',false,'effect_authority',false); END IF;
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 b:=ctx#>'{harness,producer_binding}';
 p_oid:=to_regprocedure('public.lf_execution_facts_v1(text,text)');
 IF b->>'state' IS DISTINCT FROM 'DECLARATION_VERIFIED'
  OR p_oid IS NULL
  OR to_regprocedure(CASE WHEN b->>'producer_ref' IN ('lf_execution_facts_v1(text,text)','public.lf_execution_facts_v1(text,text)')
         THEN 'public.lf_execution_facts_v1(text,text)' END) IS DISTINCT FROM p_oid
  OR b->>'producer_definition_sha256' IS DISTINCT FROM encode(sha256(convert_to(pg_get_functiondef(p_oid),'UTF8')),'hex')
 THEN reason0:='FACT_MATERIAL_PRODUCER_NOT_BOUND';
 ELSE
  SELECT count(*) INTO n FROM private.lf_execution_transition_receipts_v1 x
   WHERE x.execution_id=p_execution_id AND x.step_id=p_step_id AND x.event=p_event
    AND x.receipt_sha256=p_prepared_sha AND x.decision_material#>>'{occurrence_binding,phase}'='PREPARED';
  IF n<>1 THEN reason0:='FACT_MATERIAL_OCCURRENCE_UNRESOLVED';
  ELSE
   SELECT * INTO STRICT pr FROM private.lf_execution_transition_receipts_v1 x
    WHERE x.execution_id=p_execution_id AND x.step_id=p_step_id AND x.event=p_event
     AND x.receipt_sha256=p_prepared_sha AND x.decision_material#>>'{occurrence_binding,phase}'='PREPARED';
   o:=pr.occurrence;
   -- The producer of LF_HARNESS_OCCURRENCE_BINDING_V1 is the existing
   -- transition decision function. Preserve its native JSON types; ->>
   -- alone would silently coerce number/boolean/object into text.
   IF jsonb_typeof(o) IS DISTINCT FROM 'object'
    OR o->>'schema_version' IS DISTINCT FROM 'LF_HARNESS_OCCURRENCE_BINDING_V1'
    OR EXISTS(SELECT 1 FROM unnest(ARRAY['schema_version','execution_id','event_id',
       'authority_receipt_ref','request_sha256','effect_scope','operation_revision_sha256',
       'event_contract_ref','event_contract_sha256','step_id','step_contract_sha256',
       'harness_action','domain']) x(k)
      WHERE jsonb_typeof(o->x.k) IS DISTINCT FROM 'string' OR nullif(btrim(o->>x.k),'') IS NULL)
    OR jsonb_typeof(o->'event_contract_version') IS DISTINCT FROM 'number'
    OR coalesce(o->>'event_contract_version','') !~ '^[1-9][0-9]*$'
    OR coalesce(o->>'request_sha256','') !~ '^[0-9a-f]{64}$'
    OR coalesce(o->>'authority_receipt_ref','') !~ '^github-oidc://[^/]+/[^/]+/actions/runs/[0-9]+$'
    OR EXISTS(SELECT 1 FROM unnest(ARRAY['operation_revision_sha256','step_contract_sha256','event_contract_sha256']) x(k)
       WHERE coalesce(o->>x.k,'') !~ '^[0-9a-f]{64}$')
   THEN reason0:='FACT_MATERIAL_OCCURRENCE_SHAPE_INVALID';
   ELSIF pr.receipt_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(pr.decision_material)
    OR pr.decision_material->'occurrence' IS DISTINCT FROM o
    OR pr.stage_context_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(ctx)
    OR o->>'operation_revision_sha256' IS DISTINCT FROM b->>'operation_revision_sha256'
    OR o->>'step_contract_sha256' IS DISTINCT FROM b->>'step_contract_sha256'
    OR o->>'event_contract_sha256' IS DISTINCT FROM b->>'event_contract_sha256'
    OR o->>'execution_id' IS DISTINCT FROM p_execution_id
    OR o->>'step_id' IS DISTINCT FROM p_step_id OR o->>'harness_action' IS DISTINCT FROM p_event
   THEN reason0:='FACT_MATERIAL_OCCURRENCE_DRIFT';
   ELSIF jsonb_typeof(b->'normative_outputs') IS DISTINCT FROM 'array' THEN reason0:='FACT_MATERIAL_OUTPUT_UNDECLARED';
   ELSE
    SELECT count(*),jsonb_agg(x.value)->0 INTO n,d FROM jsonb_array_elements(b->'normative_outputs') x
     WHERE x.value->>'output_code'=p_output_code;
    IF n<>1 THEN reason0:='FACT_MATERIAL_OUTPUT_NOT_UNIQUE';
    ELSIF jsonb_typeof(d->'fact_resolver_refs') IS DISTINCT FROM 'object' THEN reason0:='FACT_MATERIAL_MAPPING_INVALID';
    ELSIF (SELECT count(*) FROM jsonb_object_keys(d->'fact_resolver_refs')) NOT BETWEEN 1 AND 64 THEN reason0:='FACT_MATERIAL_MAPPING_INVALID';
    ELSIF (SELECT count(*) FROM private.lf_evidence_resolver_registry_v1 x WHERE x.active
       AND x.trust_level='TRUSTED_PROVIDER_BOUND' AND x.provider='SUPABASE'
       AND x.verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST')<>1
     OR NOT EXISTS(SELECT 1 FROM private.lf_evidence_resolver_registry_v1 x WHERE x.active
       AND x.resolver_id=d->>'resolver_id' AND x.trust_level='TRUSTED_PROVIDER_BOUND'
       AND x.provider='SUPABASE' AND x.verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST')
    THEN reason0:='FACT_MATERIAL_RESOLVER_UNAVAILABLE';
    ELSE
     -- The input is the sealed occurrence; resolve values only via the
     -- installed PIP. Null remains unknown, not false or positive.
     rb:=public.lf_execution_facts_v1(p_execution_id,ctx#>>'{stage,lifecycle_stage}');
     IF rb->>'schema_version' IS DISTINCT FROM 'LF_EXECUTION_FACTS_V1'
      OR rb->>'outcome' IS DISTINCT FROM 'RESOLVED'
      OR rb->>'execution_id' IS DISTINCT FROM p_execution_id
      OR rb->>'stage' IS DISTINCT FROM ctx#>>'{stage,lifecycle_stage}'
      OR jsonb_typeof(rb->'resolved') IS DISTINCT FROM 'object'
     THEN reason0:='FACT_MATERIAL_READBACK_UNAVAILABLE';
     ELSE
      -- Evaluate the existing effect-mode proof first, then reuse its exact
      -- terminal receipt, row and ledger for declared post-writer facts.
      FOR kv IN SELECT key,value FROM jsonb_each(d->'fact_resolver_refs')
       ORDER BY CASE WHEN key='operation_effect_mode_contract_valid' THEN 0
       WHEN key='authorized_executor_and_resume_bound' THEN 1
       WHEN key='native_execution_bound' THEN 2 WHEN key='native_executor_provider' THEN 3 ELSE 4 END,key LOOP
       IF jsonb_typeof(kv.value) IS DISTINCT FROM 'string' OR nullif(btrim(kv.value#>>'{}'),'') IS NULL THEN
        reason0:='FACT_MATERIAL_MAPPING_INVALID';EXIT;
       ELSIF kv.key='native_execution_bound' THEN
        -- Existing admitted technical carrier, exact occurrence/request and
        -- dispatch. This is not a vendor or current conversation attestation.
        resolver_oid0:=to_regprocedure('private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)');
        IF kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_prepare_fact_material_candidate_v1#resolved/'||kv.key
         OR d#>>ARRAY['fact_resolver_definition_sha256',kv.key] IS DISTINCT FROM
          encode(sha256(convert_to(pg_get_functiondef(resolver_oid0),'UTF8')),'hex')
         OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
         OR vals#>'{authorized_executor_and_resume_bound,value}' IS DISTINCT FROM 'true'::jsonb
         OR continuity_proof0->'technical_executor_only' IS DISTINCT FROM 'true'::jsonb
         OR continuity_proof0->'native_provenance_attested' IS DISTINCT FROM 'false'::jsonb
         OR coalesce(continuity_proof0->>'dispatch_receipt_sha256','') !~ '^[0-9a-f]{64}$'
         OR o->>'request_sha256' IS DISTINCT FROM pr.decision_material#>>'{transport,request_sha256}'
         OR pr.decision_material#>'{transport,execution_context_bound}' IS DISTINCT FROM 'true'::jsonb
         OR pr.execution_id IS DISTINCT FROM p_execution_id OR pr.step_id IS DISTINCT FROM p_step_id
         OR pr.event IS DISTINCT FROM p_event
        THEN reason0:='FACT_MATERIAL_NATIVE_EXECUTION_BINDING_UNRESOLVED';EXIT;END IF;
        vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',true));
        source_refs0:=source_refs0||jsonb_build_object(kv.key,jsonb_build_object(
         'execution_id',p_execution_id,'operation_code',ctx->>'operation_code','event_id',o->>'event_id',
         'request_sha256',o->>'request_sha256','step_id',p_step_id,
         'operation_revision_sha256',o->>'operation_revision_sha256','prepared_receipt_sha256',p_prepared_sha,
         'authenticated_continuation_readback',continuity_proof0,
         'assurance_level','OPERATIONAL_EXECUTION_BOUND',
         'native_runtime_attested',false,'effect_authority',false));
       ELSIF kv.key IN ('native_provenance_valid','native_session_current','native_remote_fallback_used') THEN
        -- Existing owner, admission, OIDC, dispatch and documentary readback
        -- are reused; they are not native provider/session attestation.
        -- The following issuer interface is a candidate, not a registered
        -- authority or a new requirement for every operation. Only an actual
        -- authorized issuer contract and exact occurrence receipt can bind it.
        -- Discover the issuer by capability contract and registry. Never
        -- create or activate a trusted issuer from this consuming migration.
        resolver_oid0:=to_regprocedure('private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)');
        IF kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_prepare_fact_material_candidate_v1#resolved/'||kv.key
         OR resolver_oid0 IS NULL
         OR d#>>ARRAY['fact_resolver_definition_sha256',kv.key] IS DISTINCT FROM
          encode(sha256(convert_to(pg_get_functiondef(resolver_oid0),'UTF8')),'hex')
         OR vals#>'{native_execution_bound,value}' IS DISTINCT FROM 'true'::jsonb
         OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
        THEN reason0:='FACT_MATERIAL_NATIVE_ATTESTATION_BINDING_UNRESOLVED';EXIT;END IF;
        SELECT count(*),min(er.resolver_id),min(c.operation_code),min(c.contract_sha)
        INTO native_source_count0,native_source_resolver0,native_issuer0,native_issuer_contract0
        FROM private.lf_evidence_resolver_registry_v1 er
        JOIN public.lf_operation_contracts c ON c.allowed#>>'{native_provider_attestation,resolver_id}'=er.resolver_id
        WHERE er.active AND er.provider='GOVERNED_EXTERNAL'
         AND er.trust_level='TRUSTED_PROVIDER_BOUND'
         AND er.verification_method='NATIVE_PROVIDER_SESSION_ATTESTATION_V1'
         AND c.status='ACTIVE_ENFORCEMENT'
         AND c.allowed#>>'{native_provider_attestation,consumer_operation_scope}'='*'
         AND c.allowed#>'{native_provider_attestation,independent_provider_readback_required}'='true'::jsonb
         AND c.allowed#>'{native_provider_attestation,authenticated_issuer_required}'='true'::jsonb
         AND c.allowed#>'{native_provider_attestation,signature_only_sufficient}'='false'::jsonb
         AND c.contract_sha=private.lf_sha256_jsonb_v1(jsonb_build_object(
          'operation_code',c.operation_code,'contract_code',c.contract_code,'contract_path',c.contract_path,
          'allowed',c.allowed,'blocked',c.blocked,'required_before_write',c.required_before_write,
          'required_after_write',c.required_after_write));
        IF native_source_count0<>1
        THEN reason0:='FACT_MATERIAL_NATIVE_COMPETENT_ISSUER_UNRESOLVED';EXIT;END IF;
        -- Bind the independently admitted issuer execution, not a receipt
        -- claiming that the current technical caller is the native vendor.
        SELECT count(*) INTO native_source_count0
        FROM private.lf_evidence_ledger_v1 l
        JOIN public.lf_operation_execution issuer ON issuer.execution_id=l.execution_id
        JOIN public.lf_operation_execution consumer ON consumer.execution_id=p_execution_id
        JOIN private.lf_orchestrator_dispatch_receipts_v1 ds ON ds.consumer_execution_id=issuer.execution_id
          AND ds.orchestrator_execution_id=consumer.manifest->>'orchestrator_execution_id'
          AND ds.plan_digest=consumer.manifest->>'plan_digest'
          AND ds.capability_code=issuer.manifest->>'capability_code'
        JOIN private.lf_evidence_resolver_registry_v1 er ON er.resolver_id=l.resolver_id AND er.active
        WHERE l.resolver_id=native_source_resolver0 AND l.provider=er.provider
         AND l.verification_method=er.verification_method
         AND l.verification_state='VERIFIED'
         AND l.receipt_kind='LF_NATIVE_PROVIDER_ATTESTATION_V1'
         AND l.subject_type='NATIVE_PROVIDER_SESSION'
         AND issuer.operation_code=native_issuer0 AND issuer.status='COMPLETED'
         AND issuer.execution_id<>p_execution_id AND l.created_by_execution_id NOT IN (issuer.execution_id,p_execution_id)
         AND issuer.manifest->>'orchestrator_execution_id'=consumer.manifest->>'orchestrator_execution_id'
         AND issuer.manifest->>'plan_digest'=consumer.manifest->>'plan_digest'
         AND ds.issued_by_execution_id=ds.orchestrator_execution_id
         AND ds.dispatch_scope#>>'{native_provider_attestation,issuer_contract_sha256}'=native_issuer_contract0
         AND ds.dispatch_scope#>'{native_provider_attestation,occurrence}'=o
         AND l.authority_ref=o->>'authority_receipt_ref'
         AND l.source_head_sha=pr.decision_material#>>'{transport,authenticated_caller,workflow_sha}'
         AND l.receipt_payload#>'{native_provider_attestation,occurrence}'=o;
        IF native_source_count0<>1
        THEN reason0:='FACT_MATERIAL_NATIVE_ISSUER_RECEIPT_UNRESOLVED';EXIT;END IF;
        SELECT l.receipt_id,l.receipt_sha256,l.subject_sha256,l.subject_ref,l.provider_ref,
         l.verification_payload,l.receipt_payload,l.verified_at,l.created_by_execution_id,issuer.execution_id AS issuer_execution_id,
         ds.receipt_sha256 AS issuer_dispatch_sha256
        INTO STRICT native_source_receipt0
        FROM private.lf_evidence_ledger_v1 l
        JOIN public.lf_operation_execution issuer ON issuer.execution_id=l.execution_id
        JOIN public.lf_operation_execution consumer ON consumer.execution_id=p_execution_id
        JOIN private.lf_orchestrator_dispatch_receipts_v1 ds ON ds.consumer_execution_id=issuer.execution_id
          AND ds.orchestrator_execution_id=consumer.manifest->>'orchestrator_execution_id'
          AND ds.plan_digest=consumer.manifest->>'plan_digest'
          AND ds.capability_code=issuer.manifest->>'capability_code'
        JOIN private.lf_evidence_resolver_registry_v1 er ON er.resolver_id=l.resolver_id AND er.active
        WHERE l.resolver_id=native_source_resolver0 AND l.provider=er.provider
         AND l.verification_method=er.verification_method AND l.verification_state='VERIFIED'
         AND l.receipt_kind='LF_NATIVE_PROVIDER_ATTESTATION_V1' AND l.subject_type='NATIVE_PROVIDER_SESSION'
         AND issuer.operation_code=native_issuer0 AND issuer.status='COMPLETED'
         AND issuer.execution_id<>p_execution_id AND l.created_by_execution_id NOT IN (issuer.execution_id,p_execution_id)
         AND issuer.manifest->>'orchestrator_execution_id'=consumer.manifest->>'orchestrator_execution_id'
         AND issuer.manifest->>'plan_digest'=consumer.manifest->>'plan_digest'
         AND ds.issued_by_execution_id=ds.orchestrator_execution_id
         AND ds.dispatch_scope#>>'{native_provider_attestation,issuer_contract_sha256}'=native_issuer_contract0
         AND ds.dispatch_scope#>'{native_provider_attestation,occurrence}'=o
         AND l.authority_ref=o->>'authority_receipt_ref'
         AND l.source_head_sha=pr.decision_material#>>'{transport,authenticated_caller,workflow_sha}'
         AND l.receipt_payload#>'{native_provider_attestation,occurrence}'=o;
        native_attestation0:=native_source_receipt0.receipt_payload->'native_provider_attestation';
        SELECT * INTO STRICT native_decl_execution0 FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
        IF jsonb_typeof(native_attestation0) IS DISTINCT FROM 'object'
         OR native_source_receipt0.subject_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(native_attestation0)
         OR native_source_receipt0.verification_payload->'provider_readback_verified' IS DISTINCT FROM 'true'::jsonb
         OR native_source_receipt0.verification_payload->'digest_recomputed' IS DISTINCT FROM 'true'::jsonb
         OR native_source_receipt0.verification_payload->'vendor_model_provenance_verified' IS DISTINCT FROM 'true'::jsonb
         OR native_source_receipt0.verification_payload->'writer_identity_verified' IS DISTINCT FROM 'true'::jsonb
         OR native_attestation0->>'schema_version' IS DISTINCT FROM 'LF_NATIVE_PROVIDER_ATTESTATION_V1'
         OR native_attestation0->>'issuer_contract_sha256' IS DISTINCT FROM native_issuer_contract0
         OR native_attestation0->>'issuer_execution_id' IS DISTINCT FROM native_source_receipt0.issuer_execution_id
         OR native_attestation0->>'consumer_execution_id' IS DISTINCT FROM p_execution_id
         OR native_attestation0->>'prepared_receipt_sha256' IS DISTINCT FROM p_prepared_sha
         OR native_attestation0->>'dispatch_receipt_sha256' IS DISTINCT FROM continuity_proof0->>'dispatch_receipt_sha256'
         OR native_attestation0->>'phase' IS DISTINCT FROM p_event
         OR native_attestation0->'executor_mode' IS DISTINCT FROM native_decl_execution0.manifest->'executor_mode'
         OR native_attestation0->'executor_provider' IS DISTINCT FROM native_decl_execution0.manifest->'executor_provider'
         OR nullif(btrim(native_attestation0->>'provider_response_id'),'') IS NULL
         OR nullif(btrim(native_attestation0->>'model'),'') IS NULL
         OR nullif(btrim(native_attestation0->>'adapter'),'') IS NULL
         OR coalesce(native_attestation0->>'session_sha256','') !~ '^[0-9a-f]{64}$'
         OR native_attestation0->>'owner_lane_sha256' IS DISTINCT FROM continuity_proof0->>'owner_pin_sha256'
         OR native_attestation0->'lease_fence' IS DISTINCT FROM continuity_proof0->'lease_fence'
         OR jsonb_typeof(native_attestation0->'native_session_current') IS DISTINCT FROM 'boolean'
         OR jsonb_typeof(native_attestation0->'native_remote_fallback_used') IS DISTINCT FROM 'boolean'
         OR native_source_receipt0.verified_at IS NULL OR native_source_receipt0.verified_at<pr.recorded_at
         OR native_source_receipt0.verified_at>=native_decl_execution0.lease_expires_at
        THEN reason0:='FACT_MATERIAL_NATIVE_ISSUER_EVIDENCE_UNVERIFIED';EXIT;END IF;
        -- The issuer is a mandatory independent source. Observed negative
        -- values are passed to the original blocking rule without coercion.
        native_source0:=jsonb_build_object('resolver_id',native_source_resolver0,
         'issuer_contract_sha256',native_issuer_contract0,'issuer_execution_id',native_source_receipt0.issuer_execution_id,
         'issuer_dispatch_sha256',native_source_receipt0.issuer_dispatch_sha256,
         'receipt_id',native_source_receipt0.receipt_id,'receipt_sha256',native_source_receipt0.receipt_sha256,
         'subject_sha256',native_source_receipt0.subject_sha256,'prepared_receipt_sha256',p_prepared_sha,
         'assurance_level','NATIVE_PROVIDER_SESSION_ATTESTED',
         'native_runtime_attested',true,'effect_authority',false);
        vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',
         CASE WHEN kv.key='native_provenance_valid' THEN 'true'::jsonb ELSE native_attestation0->kv.key END));
        source_refs0:=source_refs0||jsonb_build_object(kv.key,native_source0);
       ELSIF kv.key='native_executor_provider' THEN
        -- Consumer-neutral readback of the DECLARED mode/provider pair only.
        -- The separate native provenance/session/fallback/execution obligations
        -- are not inferred from the manifest, an OIDC claim or this result.
        resolver_oid0:=to_regprocedure('private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)');
        IF kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_prepare_fact_material_candidate_v1#resolved/native_executor_provider'
         OR resolver_oid0 IS NULL
         OR d#>>'{fact_resolver_definition_sha256,native_executor_provider}' IS DISTINCT FROM
            encode(sha256(convert_to(pg_get_functiondef(resolver_oid0),'UTF8')),'hex')
         OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='text')
        THEN reason0:='FACT_MATERIAL_NATIVE_DECLARATION_RESOLVER_UNVERIFIED';EXIT;END IF;
        SELECT * INTO native_decl_execution0 FROM public.lf_operation_execution
         WHERE execution_id=p_execution_id;
        native_decl_pin0:=private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION');
        IF native_decl_execution0.execution_id IS DISTINCT FROM p_execution_id
         OR native_decl_execution0.operation_code IS DISTINCT FROM ctx->>'operation_code'
         OR native_decl_execution0.status IS DISTINCT FROM 'IN_PROGRESS'
         OR native_decl_pin0.seq IS NULL
         OR native_decl_pin0.pin_sha256 IS DISTINCT FROM o->>'operation_revision_sha256'
         OR native_decl_pin0.pin_sha256 IS DISTINCT FROM b->>'operation_revision_sha256'
         OR native_decl_pin0.pin_sha256 IS DISTINCT FROM public.lf_operation_revision_sha256_v1(native_decl_execution0.operation_code)
         OR jsonb_typeof(native_decl_execution0.manifest->'executor_mode') IS DISTINCT FROM 'string'
         OR jsonb_typeof(native_decl_execution0.manifest->'executor_provider') IS DISTINCT FROM 'string'
         OR nullif(btrim(native_decl_execution0.manifest->>'executor_provider'),'') IS NULL
         OR rb#>'{resolved,native_executor_mode}' IS DISTINCT FROM native_decl_execution0.manifest->'executor_mode'
        THEN reason0:='FACT_MATERIAL_NATIVE_DECLARATION_UNRESOLVED';EXIT;END IF;
        -- Report the observed pair even when inconsistent; the existing rule,
        -- not the producer, judges whether the declared pairing is permitted.
        vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,
         'value',native_decl_execution0.manifest->'executor_provider'));
        source_refs0:=source_refs0||jsonb_build_object(kv.key,jsonb_build_object(
         'execution_id',p_execution_id,'operation_code',native_decl_execution0.operation_code,
         'operation_revision_sha256',native_decl_pin0.pin_sha256,
         'prepared_receipt_sha256',p_prepared_sha,
         'declared_mode',native_decl_execution0.manifest->'executor_mode',
         'declared_provider',native_decl_execution0.manifest->'executor_provider',
         'manifest_sha256',private.lf_sha256_jsonb_v1(native_decl_execution0.manifest),
         'native_runtime_attested',false,'effect_authority',false));
       ELSIF kv.key='ekb_preflight_relevant_valid' THEN
        -- Shared source readback, not a synthetic preflight. The context
        -- artifact supplies applicability; the exact gate executions and
        -- independently anchored control evidence supply execution proof.
        resolver_oid0:=to_regprocedure('private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)');
        IF p_event<>'ENTER'
         OR kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_prepare_fact_material_candidate_v1#resolved/'||kv.key
         OR d#>>ARRAY['fact_resolver_definition_sha256',kv.key] IS DISTINCT FROM
          encode(sha256(convert_to(pg_get_functiondef(resolver_oid0),'UTF8')),'hex')
         OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
        THEN reason0:='FACT_MATERIAL_EKB_RESOLVER_UNVERIFIED';EXIT;END IF;
        ekb_scope0:=jsonb_build_object('execution_id',p_execution_id,'operation_code',ctx->>'operation_code',
         'step_id',p_step_id,'event_id',o->>'event_id','operation_revision_sha256',o->>'operation_revision_sha256',
         'request_sha256',o->>'request_sha256');
        SELECT count(*),jsonb_agg(to_jsonb(c))->0 INTO n,ekb_policy0
         FROM public.lf_operation_contracts c WHERE c.operation_code=ctx->>'operation_code'
         AND c.status='ACTIVE_ENFORCEMENT' AND jsonb_typeof(c.required_before_write)='object'
         AND c.required_before_write->'pre_ekb_gate_required'='true'::jsonb
         AND c.required_before_write->'must_read_before_any_mutation'='true'::jsonb
         AND c.contract_path='supabase://public.lf_operation_step_contracts/PRE_EKB_GATE';
        IF n<>1 OR jsonb_typeof(ekb_policy0#>'{required_before_write,minimum_error_codes}') IS DISTINCT FROM 'array'
         OR jsonb_array_length(ekb_policy0#>'{required_before_write,minimum_error_codes}')=0
        THEN reason0:='FACT_MATERIAL_EKB_ACTIVE_POLICY_UNRESOLVED';EXIT;END IF;
        ekb_sha0:=private.lf_sha256_jsonb_v1(ekb_policy0->'required_before_write');
        SELECT count(*),min(sc.step_id) INTO n,ekb_step0 FROM public.lf_operation_step_contracts sc
         WHERE sc.operation_code=ctx->>'operation_code' AND sc.contract_code=ekb_policy0->>'contract_code'
         AND sc.step_id='PRE_EKB_GATE' AND sc.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO');
        IF n<>1 THEN reason0:='FACT_MATERIAL_EKB_GATE_UNRESOLVED';EXIT;END IF;
        SELECT * INTO ekb_context0 FROM private.lf_harness_context_target_v1(p_execution_id,p_step_id);
        IF ekb_context0.ok IS DISTINCT FROM true THEN reason0:='FACT_MATERIAL_EKB_CONTEXT_UNRESOLVED';EXIT;END IF;
        SELECT * INTO ekb_source0 FROM private.lf_harness_context_sources_v1(
         p_execution_id,ekb_context0.for_order,ekb_context0.normalization_version) x WHERE x.step_id=ekb_step0;
        IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM private.lf_harness_context_reads_v1 x
         WHERE x.execution_id=p_execution_id AND x.for_step_id=p_step_id AND x.source_step_id=ekb_step0
          AND x.artifact_sha256=ekb_source0.artifact_sha256 AND (x.keys IS NULL OR 'ekb_preflight'=ANY(x.keys)))
        THEN reason0:='FACT_MATERIAL_EKB_CONTEXT_READ_REQUIRED';EXIT;END IF;
        ekb_packet0:=ekb_source0.content->'ekb_preflight';
        IF jsonb_typeof(ekb_packet0) IS DISTINCT FROM 'object'
         OR ekb_packet0->>'source' IS DISTINCT FROM 'public.lf_error_knowledge'
         OR ekb_packet0->>'policy_sha256' IS DISTINCT FROM ekb_sha0
         OR (ekb_packet0->'scope' IS DISTINCT FROM ekb_scope0 AND
          ekb_packet0->'scope' IS DISTINCT FROM (ekb_scope0-'event_id'))
         OR jsonb_typeof(ekb_packet0->'matched_error_codes') IS DISTINCT FROM 'array'
         OR jsonb_typeof(ekb_packet0->'matched_prevention_rules') IS DISTINCT FROM 'array'
        THEN reason0:='FACT_MATERIAL_EKB_PACKET_UNRESOLVED';EXIT;END IF;
        SELECT array_agg(code ORDER BY code) INTO ekb_codes0
         FROM jsonb_array_elements_text(ekb_packet0->'matched_error_codes') x(code);
        IF cardinality(ekb_codes0) IS NULL OR cardinality(ekb_codes0)=0
         OR cardinality(ekb_codes0)<>(SELECT count(DISTINCT x) FROM unnest(ekb_codes0) x)
         OR NOT ekb_packet0->'matched_error_codes' @> ekb_policy0#>'{required_before_write,minimum_error_codes}'
         OR jsonb_array_length(ekb_packet0->'matched_prevention_rules')<>cardinality(ekb_codes0)
        THEN reason0:='FACT_MATERIAL_EKB_COVERAGE_UNRESOLVED';EXIT;END IF;
        IF to_regclass('public.lf_operation_gate_check_results') IS NULL OR to_regclass('public.lf_error_knowledge') IS NULL
        THEN reason0:='FACT_MATERIAL_EKB_SOURCE_SCHEMA_UNRESOLVED';EXIT;END IF;
        SELECT max(g.attempt_no) INTO ekb_attempt0 FROM public.lf_operation_gate_check_results g
         WHERE g.execution_id=p_execution_id AND g.operation_code=ctx->>'operation_code'
          AND g.step_id=p_step_id AND g.gate_id='PRE_EKB_GATE';
        IF ekb_attempt0 IS NULL OR
         (SELECT count(*) FROM public.lf_operation_gate_check_results g
           WHERE g.execution_id=p_execution_id AND g.step_id=p_step_id AND g.gate_id='PRE_EKB_GATE'
            AND g.attempt_no=ekb_attempt0)<>cardinality(ekb_codes0)
        THEN reason0:='FACT_MATERIAL_EKB_CHECK_READBACK_MISSING';EXIT;END IF;
        ekb_checks0:='[]'::jsonb;
        FOR ekb_row0 IN SELECT g.* FROM public.lf_operation_gate_check_results g
         WHERE g.execution_id=p_execution_id AND g.step_id=p_step_id AND g.gate_id='PRE_EKB_GATE'
          AND g.attempt_no=ekb_attempt0 ORDER BY g.check_id LOOP
         ekb_check0:=ekb_row0.actual->'prevention_check';
         SELECT count(*),jsonb_agg(x.value)->0 INTO n,ekb_rule0
          FROM jsonb_array_elements(ekb_packet0->'matched_prevention_rules') x
          WHERE x.value->>'code'=ekb_row0.check_id;
         IF n<>1 OR NOT (ekb_row0.check_id=ANY(ekb_codes0))
          OR ekb_row0.operation_code IS DISTINCT FROM ctx->>'operation_code'
          OR ekb_row0.actual->'scope' IS DISTINCT FROM ekb_scope0
          OR ekb_row0.check_status IS DISTINCT FROM 'PASS' OR ekb_row0.rc IS DISTINCT FROM 0
          OR ekb_row0.source_commit IS DISTINCT FROM pr.decision_material#>>'{transport,authenticated_caller,workflow_sha}'
          OR ekb_row0.run_id IS DISTINCT FROM pr.decision_material#>>'{transport,authenticated_caller,run_id}'
          OR ekb_row0.observed_at<pr.recorded_at
          OR NOT EXISTS(SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=ekb_row0.check_id
           AND lower(k.estado)='activo' AND nullif(btrim(k.prevencion),'') IS NOT NULL
           AND ekb_rule0->>'rule'=k.prevencion
           AND ekb_rule0->>'source_ref'='supabase://public/lf_error_knowledge/'||k.codigo)
         THEN reason0:='FACT_MATERIAL_EKB_CONTROL_READBACK_MISMATCH';EXIT;END IF;
         ekb_ref0:=regexp_match(ekb_row0.evidence_ref,
          '^supabase://private/lf_evidence_ledger_v1/([0-9a-f-]{36})#([0-9a-f]{64})$');
         IF ekb_ref0 IS NULL OR ekb_check0->>'code' IS DISTINCT FROM ekb_row0.check_id
          OR ekb_check0->>'status' IS DISTINCT FROM 'PASS'
          OR ekb_check0->'executed' IS DISTINCT FROM 'true'::jsonb
          OR ekb_check0->'exit_code' IS DISTINCT FROM '0'::jsonb
          OR coalesce(ekb_check0->>'result','') NOT IN ('PASS','SUCCESS')
          OR nullif(btrim(ekb_check0->>'test_id'),'') IS NULL
          OR ekb_check0->>'source_ref' IS DISTINCT FROM ekb_row0.evidence_ref
          OR coalesce(ekb_check0->>'evidence_sha256','') !~ '^[0-9a-f]{64}$'
         THEN reason0:='FACT_MATERIAL_EKB_EXECUTION_EVIDENCE_MISSING';EXIT;END IF;
         SELECT count(*),jsonb_agg(jsonb_build_object('receipt_id',l.receipt_id,'receipt_sha256',l.receipt_sha256,
           'subject_sha256',l.subject_sha256))->0 INTO n,ekb_evidence0
          FROM private.lf_evidence_ledger_v1 l JOIN private.lf_evidence_resolver_registry_v1 er
           ON er.resolver_id=l.resolver_id AND er.active AND er.trust_level='TRUSTED_PROVIDER_BOUND'
            AND er.provider=l.provider AND er.verification_method=l.verification_method
          WHERE l.receipt_id::text=ekb_ref0[1] AND l.receipt_sha256=ekb_ref0[2]
           AND l.execution_id=p_execution_id AND l.verification_state='VERIFIED'
           AND l.gate_code='PRE_EKB_GATE' AND l.subject_type='PREVENTION_CHECK_EVIDENCE'
           AND l.source_head_sha=ekb_row0.source_commit AND l.authority_ref=o->>'authority_receipt_ref'
           AND l.created_by_execution_id<>ekb_row0.created_by_execution_id
           AND l.verification_payload->'provider_readback_verified'='true'::jsonb
           AND l.verification_payload->'digest_recomputed'='true'::jsonb
           AND l.subject_sha256=ekb_check0->>'evidence_sha256'
           AND l.subject_sha256=private.lf_sha256_jsonb_v1(l.receipt_payload->'prevention_check_evidence')
           AND l.receipt_payload#>'{prevention_check_evidence,scope}'=ekb_scope0
           AND l.receipt_payload#>>'{prevention_check_evidence,code}'=ekb_row0.check_id
           AND l.receipt_payload#>>'{prevention_check_evidence,test_id}'=ekb_check0->>'test_id'
           AND l.receipt_payload#>'{prevention_check_evidence,executed}'='true'::jsonb
           AND l.receipt_payload#>'{prevention_check_evidence,exit_code}'='0'::jsonb
           AND l.receipt_payload#>>'{prevention_check_evidence,result}'=ekb_check0->>'result';
         IF n<>1 THEN reason0:='FACT_MATERIAL_EKB_CONTROL_LEDGER_UNVERIFIED';EXIT;END IF;
         ekb_checks0:=ekb_checks0||jsonb_build_array(ekb_evidence0||
          jsonb_build_object('code',ekb_row0.check_id,'gate_check_result_id',ekb_row0.id,
           'batch_sha256',ekb_row0.batch_sha256));
        END LOOP;
        IF reason0 IS NOT NULL THEN EXIT;END IF;
        IF jsonb_array_length(ekb_checks0)<>cardinality(ekb_codes0)
        THEN reason0:='FACT_MATERIAL_EKB_COVERAGE_UNRESOLVED';EXIT;END IF;
        vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',true));
        source_refs0:=source_refs0||jsonb_build_object(kv.key,jsonb_build_object(
         'scope',ekb_scope0,'prepared_receipt_sha256',p_prepared_sha,'policy_sha256',ekb_sha0,
         'source_step_id',ekb_step0,'context_artifact_sha256',ekb_source0.artifact_sha256,
         'packet_sha256',private.lf_sha256_jsonb_v1(ekb_packet0),'control_receipts',ekb_checks0,
         'effect_authority',false));
       ELSIF kv.key='contract_input_shape_valid' THEN
        -- Only the provider's three logical inputs are supported here.
        -- The live step declaration must match; no inference from field names.
        shape_oid:=to_regprocedure('private.lf_harness_contract_input_shape_v1(jsonb,jsonb,jsonb)');
        IF kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_contract_input_shape_v1#resolved/contract_input_shape_valid'
        OR shape_oid IS NULL
        OR d#>>'{fact_resolver_definition_sha256,contract_input_shape_valid}' IS DISTINCT FROM
           encode(sha256(convert_to(pg_get_functiondef(shape_oid),'UTF8')),'hex')
        THEN reason0:='FACT_MATERIAL_INPUT_RESOLVER_UNVERIFIED';EXIT; END IF;
        SELECT count(*),(jsonb_agg(to_jsonb(s)->'input_required')->0) INTO n,required0
         FROM public.lf_operation_step_contracts s WHERE s.operation_code=ctx->>'operation_code'
          AND s.step_id=p_step_id AND s.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO');
        IF n<>1 THEN reason0:='FACT_MATERIAL_INPUT_CONTRACT_UNRESOLVED';EXIT; END IF;
        shape0:=private.lf_harness_contract_input_shape_v1(required0,
         '{"sealed_occurrence":"object","operation_revision_pin":"sha256","step_contract_pin":"sha256"}'::jsonb,
         jsonb_build_object('sealed_occurrence',o,'operation_revision_pin',b->'operation_revision_sha256',
                            'step_contract_pin',b->'step_contract_sha256'));
        IF shape0 IS NULL THEN reason0:='FACT_MATERIAL_INPUT_CONTRACT_UNSUPPORTED';EXIT; END IF;
        IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
        THEN reason0:='FACT_MATERIAL_TYPE_UNSUPPORTED';EXIT; END IF;
        vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',shape0));
       ELSIF kv.key='operation_effect_mode_contract_valid' THEN
        IF o->>'effect_scope'='EFFECT' THEN
         -- ENTER uses its sealed candidate identity; COMPLETE uses an earlier
         -- authorized ENTER and its independently persisted terminal readback.
         -- Neither result grants the caller a new effect authorization.
         mode_oid:=to_regprocedure('private.lf_harness_sandbox_contract_binding_v1(text,text,text,text,text,text)');
         IF kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_sandbox_contract_binding_v1#resolved/operation_effect_mode_contract_valid'
          OR mode_oid IS NULL OR d#>>'{fact_resolver_definition_sha256,operation_effect_mode_contract_valid}' IS DISTINCT FROM
            encode(sha256(convert_to(pg_get_functiondef(mode_oid),'UTF8')),'hex')
         THEN reason0:='FACT_MATERIAL_EFFECT_RESOLVER_UNVERIFIED';EXIT;END IF;
         IF p_event='ENTER' THEN
          effect_auth0:=pr;
          effect_identity0:=pr.decision_material->'sandbox_effect_candidate_identity';
         ELSIF p_event='COMPLETE' THEN
          SELECT plataforma.nucleo_hash_paquete_v1(v.regla,v.version) INTO rule_digest0
           FROM plataforma.nucleo_regla_versiones v
           WHERE v.regla='VERSIONED_CONTRACT_BOUNDARY' AND v.version=4 AND v.estado='PUBLICADA'
            AND v.vigente_hasta IS NULL AND v.ficha#>>'{aplicabilidad,binding_state}'='BOUND';
          IF rule_digest0 IS NULL THEN reason0:='FACT_MATERIAL_EFFECT_IDENTITY_UNVERIFIED';EXIT;END IF;
          BEGIN
           SELECT x.* INTO STRICT effect_auth0 FROM private.lf_execution_transition_receipts_v1 x
            WHERE x.execution_id=p_execution_id AND x.step_id=p_step_id AND x.event='ENTER'
             AND x.seq<pr.seq AND x.decision='ALLOW' AND x.normative_status='CALCULATED_COMPLIANT'
             AND x.receipt_sha256=private.lf_sha256_jsonb_v1(x.decision_material)
             AND x.decision_material->'occurrence'=x.occurrence
             AND x.decision_material->'effect_authority'='true'::jsonb
             AND x.decision_material#>'{transport,execution_context_bound}'='true'::jsonb
             AND x.decision_material#>>'{occurrence_binding,phase}'='REUSED'
             AND x.decision_material->>'sandbox_effect_rule_digest'=rule_digest0
             AND x.occurrence->>'operation_revision_sha256'=o->>'operation_revision_sha256'
             AND x.occurrence->>'step_contract_sha256'=o->>'step_contract_sha256'
             AND x.occurrence->>'effect_scope'='EFFECT'
             AND (x.decision_material#>'{transport,authenticated_caller}')-'run_id'
              = (pr.decision_material#>'{transport,authenticated_caller}')-'run_id';
          EXCEPTION WHEN no_data_found OR too_many_rows THEN
           reason0:='FACT_MATERIAL_EFFECT_IDENTITY_UNVERIFIED';EXIT;
          END;
          effect_identity0:=effect_auth0.decision_material->'sandbox_effect_identity';
         ELSE reason0:='FACT_MATERIAL_EFFECT_IDENTITY_UNVERIFIED';EXIT;
         END IF;
         IF pr.decision_material#>'{transport,execution_context_bound}' IS DISTINCT FROM 'true'::jsonb
          OR pr.decision_material->'effect_authority' IS DISTINCT FROM 'false'::jsonb
          OR jsonb_typeof(effect_identity0) IS DISTINCT FROM 'object'
          OR effect_identity0->>'schema_version' IS DISTINCT FROM 'LF_SANDBOX_PRE_EFFECT_IDENTITY_V1'
          OR effect_identity0->'effect_authority' IS DISTINCT FROM 'false'::jsonb
          OR effect_identity0->>'execution_id' IS DISTINCT FROM p_execution_id
          OR effect_identity0->>'operation_code' IS DISTINCT FROM ctx->>'operation_code'
          OR effect_identity0->>'contract_sha256' IS DISTINCT FROM b->>'operation_contract_sha256'
          OR effect_identity0#>>'{plan,scope}' IS DISTINCT FROM 'SANDBOX_ONLY'
          OR effect_identity0#>>'{plan,cost_policy}' IS DISTINCT FROM 'ZERO_COST_ONLY'
          OR effect_identity0#>>'{plan,effect}' IS DISTINCT FROM 'MUTATION'
          OR effect_identity0#>>'{plan,target_schema}' IS DISTINCT FROM 'public'
          OR effect_identity0#>>'{plan,target_relation}' IS DISTINCT FROM 'lf_sandbox_runs'
          OR effect_identity0#>'{plan,limit}' IS DISTINCT FROM '1'::jsonb
          OR effect_auth0.decision_material#>>'{transport,sandbox_effect_identity_sha256}' IS DISTINCT FROM
             private.lf_sha256_jsonb_v1(effect_identity0)
         THEN reason0:='FACT_MATERIAL_EFFECT_IDENTITY_UNVERIFIED';EXIT;END IF;
         SELECT count(*),jsonb_agg(x.dispatch_scope->'sandbox_construction')->0 INTO n,dispatch_pin0
          FROM private.lf_orchestrator_dispatch_receipts_v1 x
          WHERE x.consumer_execution_id=p_execution_id AND x.receipt_id::text=effect_identity0->>'dispatch_receipt_id'
           AND x.capability_code='SANDBOX_CONSTRUCTION' AND x.guard_code='ORCHESTRATOR_EXECUTION_GUARD_V1';
         IF n<>1 OR jsonb_typeof(dispatch_pin0) IS DISTINCT FROM 'object'
          OR dispatch_pin0->>'scope' IS DISTINCT FROM 'SANDBOX_ONLY'
          OR dispatch_pin0->>'cost_policy' IS DISTINCT FROM 'ZERO_COST_ONLY'
          OR dispatch_pin0->>'contract_code' IS DISTINCT FROM ctx#>>'{harness,lifecycle_contract_code}'
          OR dispatch_pin0->>'contract_sha256' IS DISTINCT FROM effect_identity0->>'contract_sha256'
          OR dispatch_pin0->>'policy_sha256' IS DISTINCT FROM effect_identity0->>'policy_sha256'
          OR dispatch_pin0->>'manifest_sha256' IS DISTINCT FROM effect_identity0->>'manifest_sha256'
          OR dispatch_pin0->>'actor_execution_id' IS DISTINCT FROM effect_identity0->>'actor_execution_id'
          OR dispatch_pin0->>'target_code' IS DISTINCT FROM effect_identity0#>>'{plan,target_code}'
          OR dispatch_pin0->>'action' IS DISTINCT FROM effect_identity0#>>'{plan,action}'
         THEN reason0:='FACT_MATERIAL_EFFECT_DISPATCH_UNVERIFIED';EXIT;END IF;
         SELECT count(*),bool_or(st.effect_stage) INTO n,stage_effect0 FROM private.lf_lifecycle_stages_v1 st
          WHERE st.stage=ctx#>>'{stage,lifecycle_stage}';
         IF n<>1 OR stage_effect0 IS DISTINCT FROM true
         THEN reason0:='FACT_MATERIAL_EFFECT_STAGE_UNRESOLVED';EXIT;END IF;
         sandbox_binding0:=private.lf_harness_sandbox_contract_binding_v1(p_execution_id,
          dispatch_pin0->>'contract_code',dispatch_pin0->>'contract_sha256',dispatch_pin0->>'policy_sha256',
          dispatch_pin0->>'target_code',dispatch_pin0->>'action');
         IF sandbox_binding0->>'state' IS DISTINCT FROM 'CONTRACT_BOUND'
          OR sandbox_binding0->'effect_authority' IS DISTINCT FROM 'false'::jsonb
          OR sandbox_binding0->>'effect_class' IS DISTINCT FROM 'SANDBOX_SCOPED_WRITE'
          OR sandbox_binding0->>'execution_id' IS DISTINCT FROM p_execution_id
          OR sandbox_binding0->>'operation_code' IS DISTINCT FROM ctx->>'operation_code'
          OR sandbox_binding0->>'contract_sha256' IS DISTINCT FROM dispatch_pin0->>'contract_sha256'
          OR sandbox_binding0->>'policy_sha256' IS DISTINCT FROM dispatch_pin0->>'policy_sha256'
         THEN reason0:='FACT_MATERIAL_EFFECT_CONTRACT_UNRESOLVED';EXIT;END IF;
         IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
         THEN reason0:='FACT_MATERIAL_TYPE_UNSUPPORTED';EXIT;END IF;
         IF p_event='COMPLETE' THEN
          SELECT count(*),jsonb_agg(g.receipt)->0 INTO n,terminal0
           FROM public.lf_operation_effect_guard g WHERE g.execution_id=p_execution_id
            AND g.effect_scope=effect_identity0->>'effect_scope'
            AND g.effect_request_sha256=effect_identity0->>'request_sha256'
            AND g.dispatch_key=effect_identity0->>'dispatch_key' AND g.state='SUCCEEDED';
          IF n<>1 OR jsonb_typeof(terminal0) IS DISTINCT FROM 'object'
           OR terminal0->>'schema_version' IS DISTINCT FROM 'LF_SANDBOX_EFFECT_RECEIPT_V2'
           OR terminal0->>'execution_id' IS DISTINCT FROM p_execution_id
           OR terminal0->>'dispatch_receipt_id' IS DISTINCT FROM effect_identity0->>'dispatch_receipt_id'
           OR terminal0->>'operation_code' IS DISTINCT FROM effect_identity0->>'operation_code'
           OR terminal0->>'domain_code' IS DISTINCT FROM effect_identity0->>'domain_code'
           OR terminal0->>'scope' IS DISTINCT FROM 'SANDBOX_ONLY'
           OR terminal0->>'effect_scope' IS DISTINCT FROM effect_identity0->>'effect_scope'
           OR terminal0->>'request_sha256' IS DISTINCT FROM effect_identity0->>'request_sha256'
           OR terminal0->>'manifest_sha256' IS DISTINCT FROM effect_identity0->>'manifest_sha256'
           OR terminal0->>'contract_sha256' IS DISTINCT FROM effect_identity0->>'contract_sha256'
           OR terminal0->>'policy_sha256' IS DISTINCT FROM effect_identity0->>'policy_sha256'
           OR terminal0->>'writer_sha256' IS DISTINCT FROM effect_identity0->>'writer_sha256'
           OR terminal0->>'target_schema' IS DISTINCT FROM 'public'
           OR terminal0->>'target_relation' IS DISTINCT FROM 'lf_sandbox_runs'
           OR terminal0->'row_equals' IS DISTINCT FROM effect_identity0#>'{plan,row_equals}'
           OR terminal0->'affected_rows' IS DISTINCT FROM '1'::jsonb
           OR terminal0->'production_effect_authorized' IS DISTINCT FROM 'false'::jsonb
          THEN reason0:='FACT_MATERIAL_EFFECT_IDENTITY_UNVERIFIED';EXIT;END IF;
          SELECT count(*),jsonb_agg(to_jsonb(t))->0 INTO n,row0 FROM public.lf_sandbox_runs t
           WHERE t.run_id::text=effect_identity0->>'row_key' AND to_jsonb(t) @> (terminal0->'row_equals');
          IF n<>1 OR private.lf_component_digest_v1(row0) IS DISTINCT FROM terminal0->>'row_sha256'
          THEN reason0:='FACT_MATERIAL_EFFECT_IDENTITY_UNVERIFIED';EXIT;END IF;
          SELECT count(*),jsonb_agg(jsonb_build_object('receipt_id',l.receipt_id,'receipt_sha256',l.receipt_sha256))->0
           INTO n,terminal_ledger0 FROM private.lf_evidence_ledger_v1 l
           JOIN private.lf_evidence_resolver_registry_v1 er ON er.resolver_id=l.resolver_id
           WHERE l.execution_id=p_execution_id AND l.capability_code='SANDBOX_CONSTRUCTION'
            AND l.gate_code='SANDBOX_SCOPED_WRITE' AND l.receipt_kind='LF_SANDBOX_EFFECT_RECEIPT_V2'
            AND l.subject_type='EFFECT_RECEIPT'
            AND l.subject_ref='supabase://public/lf_operation_effect_guard/'||p_execution_id||'/'||(terminal0->>'effect_scope')
            AND l.subject_sha256=private.lf_sha256_jsonb_v1(terminal0)
            AND l.source_head_sha=effect_auth0.decision_material#>>'{transport,authenticated_caller,workflow_sha}'
            AND l.authority_ref=effect_auth0.decision_material#>>'{transport,authority_receipt_ref}'
            AND l.verification_state='VERIFIED' AND l.provider='SUPABASE'
            AND l.verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST'
            AND er.active AND er.provider=l.provider AND er.verification_method=l.verification_method
            AND er.trust_level='TRUSTED_PROVIDER_BOUND'
            AND l.verification_payload->'provider_readback_verified'='true'::jsonb
            AND l.verification_payload->'digest_recomputed'='true'::jsonb
            AND l.verification_payload->>'sandbox_row_sha256'=terminal0->>'row_sha256'
            AND l.verification_payload->>'terminal_receipt_sha256'=l.subject_sha256
            AND l.receipt_payload->'terminal_receipt'=terminal0
            AND l.receipt_payload->>'authorization_receipt_sha256'=effect_auth0.receipt_sha256
            AND l.receipt_payload->'production_effect_authorized'='false'::jsonb;
          IF n<>1 THEN reason0:='FACT_MATERIAL_EFFECT_IDENTITY_UNVERIFIED';EXIT;END IF;
         END IF;
         -- A verified contract classification is a fact, never effect
         -- authorization. The original PEP and reservation gates still decide.
         vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',true));
         source_refs0:=source_refs0||jsonb_build_object(kv.key,jsonb_build_object(
          'prepared_receipt_sha256',p_prepared_sha,'identity_sha256',private.lf_sha256_jsonb_v1(effect_identity0),
          'binding_sha256',private.lf_sha256_jsonb_v1(sandbox_binding0))
          ||CASE WHEN p_event='COMPLETE' THEN jsonb_build_object(
             'authorization_receipt_sha256',effect_auth0.receipt_sha256,
             'terminal_receipt_sha256',private.lf_sha256_jsonb_v1(terminal0),
             'terminal_ledger',terminal_ledger0) ELSE '{}'::jsonb END);
        ELSE
         mode_oid:=to_regprocedure('private.lf_harness_no_effect_mode_contract_v1(jsonb,jsonb,boolean,text)');
         IF kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_no_effect_mode_contract_v1#resolved/operation_effect_mode_contract_valid'
         OR mode_oid IS NULL
         OR d#>>'{fact_resolver_definition_sha256,operation_effect_mode_contract_valid}' IS DISTINCT FROM
            encode(sha256(convert_to(pg_get_functiondef(mode_oid),'UTF8')),'hex')
         THEN reason0:='FACT_MATERIAL_EFFECT_RESOLVER_UNVERIFIED';EXIT; END IF;
         SELECT count(*),(jsonb_agg(to_jsonb(c))->0) INTO n,contract0
          FROM public.lf_operation_contracts c
          WHERE c.operation_code=ctx->>'operation_code'
            AND c.contract_code=ctx#>>'{harness,lifecycle_contract_code}'
            AND c.contract_sha=b->>'operation_contract_sha256'
            AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO');
         IF n<>1 THEN reason0:='FACT_MATERIAL_EFFECT_CONTRACT_UNRESOLVED';EXIT; END IF;
         SELECT count(*),bool_or(s.effect_stage) INTO n,stage_effect0
          FROM private.lf_lifecycle_stages_v1 s WHERE s.stage=ctx#>>'{stage,lifecycle_stage}';
         IF n<>1 THEN reason0:='FACT_MATERIAL_EFFECT_STAGE_UNRESOLVED';EXIT; END IF;
         mode0:=private.lf_harness_no_effect_mode_contract_v1(
          contract0->'allowed',contract0->'blocked',stage_effect0,o->>'effect_scope');
         IF mode0 IS NULL THEN reason0:='FACT_MATERIAL_EFFECT_CONTRACT_UNSUPPORTED';EXIT; END IF;
         IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
         THEN reason0:='FACT_MATERIAL_TYPE_UNSUPPORTED';EXIT; END IF;
         vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',mode0));
        END IF;
       ELSIF kv.key IN ('shared_write_version_or_lock_valid','real_deadline_under_lock_verified','capability_target_and_action_resolved','capability_preflight_observed','canonical_write_route_valid','canonical_write_effect_scope_attested','schema_inspection_current','generic_contract_authority_valid','environment_destinations_canonical','thresholds_from_canonical_config','evidence_canonical_digest_verified','evidence_identity_and_status_coherent','duplicate_identity_semantic_conflict_resolved','durable_readback_verified','lock_order_and_backoff_valid','recovery_single_writer_idempotent','operation_timeout_configured','sql_effect_invocation_isolated','parent_child_binding_valid','async_dispatch_ack_correlated','step_value_isolation_valid','transport_no_loss_verified','database_immutable_ledger_protected','causal_lineage_and_execution_layers_proven','restriction_scope_and_existing_controls_valid','database_effective_grants_minimal','operation_clock_consistent','coverage_universe_canonical_frozen','coverage_mapping_and_residual_valid','coverage_exclusions_authorized','applicability_exclusion_positive_authority','durable_artifact_and_state_bound','evidence_material_transport_verified','reuse_compatibility_valid','reused_approval_currentness_valid','execution_effect_authority_scoped','query_result_not_hidden','source_authority_supabase','sql_same_row_mutation_statement_valid','stage_evidence_applicable','async_upstream_output_materialized','execution_environment_minimal_isolated','material_acceptance_gate_preserved','human_decision_authority_receipt_valid','secret_and_safety_boundary_preserved','source_canonical_resolution_valid','source_family_classified','source_fallback_controlled','source_repository_binding_valid','source_visual_support_valid','source_existing_artifact_valid','authorized_executor_and_resume_bound') THEN
        -- Reuse the earlier authenticated effect proof; each new fact retains
        -- its own observable predicate. No runtime permission is granted here.
        resolver_oid0:=to_regprocedure('private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)');
        IF o->>'effect_scope' IS DISTINCT FROM 'EFFECT'
         OR vals#>'{operation_effect_mode_contract_valid,value}' IS DISTINCT FROM 'true'::jsonb
         OR jsonb_typeof(effect_identity0) IS DISTINCT FROM 'object'
         OR kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_prepare_fact_material_candidate_v1#resolved/'||kv.key
         OR resolver_oid0 IS NULL OR d#>>ARRAY['fact_resolver_definition_sha256',kv.key] IS DISTINCT FROM
          encode(sha256(convert_to(pg_get_functiondef(resolver_oid0),'UTF8')),'hex')
         OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
        THEN reason0:='FACT_MATERIAL_EFFECT_RESOLVER_UNVERIFIED';EXIT;END IF;
        effect_plan0:=effect_identity0->'plan';
        lock_proof0:=effect_auth0.decision_material#>'{transport,sandbox_lock_readback}';
        identity_oid0:=to_regprocedure('private.lf_sandbox_effect_identity_v2(text,uuid,jsonb,jsonb,text,bigint,text)');
        writer_oid0:=to_regprocedure(effect_plan0->>'invoker_ref');
        relation_oid0:=to_regclass(format('%I.%I',effect_plan0->>'target_schema',effect_plan0->>'target_relation'));
        value0:=NULL;
        CASE kv.key
         WHEN 'shared_write_version_or_lock_valid' THEN
          SELECT * INTO current_lock0 FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
          value0:=p_event='ENTER' AND jsonb_typeof(lock_proof0)='object'
           AND lock_proof0->>'execution_id'=p_execution_id AND current_lock0.status='IN_PROGRESS'
           AND lock_proof0->>'lease_owner'=current_lock0.lease_owner
           AND lock_proof0->'lease_fence'=to_jsonb(current_lock0.lease_fence)
           AND (lock_proof0->>'lease_expires_at')::timestamptz=current_lock0.lease_expires_at
           AND (lock_proof0->>'checked_at')::timestamptz<current_lock0.lease_expires_at
           AND current_lock0.lease_expires_at>clock_timestamp()
           AND identity_oid0 IS NOT NULL AND lock_proof0->>'producer_definition_sha256'=
             encode(sha256(convert_to(pg_get_functiondef(identity_oid0),'UTF8')),'hex');
         WHEN 'real_deadline_under_lock_verified' THEN
          SELECT * INTO current_lock0 FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
          value0:=p_event='ENTER' AND lock_proof0->>'execution_id'=p_execution_id
           AND current_lock0.status='IN_PROGRESS' AND lock_proof0->>'lease_owner'=current_lock0.lease_owner
           AND lock_proof0->'lease_fence'=to_jsonb(current_lock0.lease_fence)
           AND (lock_proof0->>'lease_expires_at')::timestamptz=current_lock0.lease_expires_at
           AND (lock_proof0->>'checked_at')::timestamptz<current_lock0.lease_expires_at
           AND current_lock0.lease_expires_at>clock_timestamp()
           AND identity_oid0 IS NOT NULL AND lock_proof0->>'producer_definition_sha256'=
             encode(sha256(convert_to(pg_get_functiondef(identity_oid0),'UTF8')),'hex');
         WHEN 'capability_target_and_action_resolved' THEN
          value0:=p_event='ENTER' AND effect_plan0->>'state'='READY_FOR_NATIVE_INVOKER'
           AND effect_plan0->>'target_code'=dispatch_pin0->>'target_code'
           AND effect_plan0->>'action'=dispatch_pin0->>'action' AND relation_oid0 IS NOT NULL
           AND writer_oid0 IS NOT NULL;
         WHEN 'capability_preflight_observed' THEN
          value0:=p_event='ENTER' AND effect_plan0->>'state'='READY_FOR_NATIVE_INVOKER'
           AND relation_oid0 IS NOT NULL AND EXISTS(SELECT 1 FROM pg_class c WHERE c.oid=relation_oid0 AND c.relrowsecurity)
           AND writer_oid0 IS NOT NULL AND effect_identity0->>'writer_sha256'=
             encode(sha256(convert_to(pg_get_functiondef(writer_oid0),'UTF8')),'hex');
         WHEN 'canonical_write_route_valid' THEN
          value0:=p_event='ENTER' AND writer_oid0=to_regprocedure('private.lf_sandbox_run_record_v2(text,jsonb,jsonb)')
           AND effect_plan0->>'invoker_ref'=dispatch_pin0->>'invoker_ref'
           AND effect_identity0->>'writer_sha256'=dispatch_pin0->>'invoker_definition_sha256'
           AND effect_identity0->>'writer_sha256'=encode(sha256(convert_to(pg_get_functiondef(writer_oid0),'UTF8')),'hex');
         WHEN 'canonical_write_effect_scope_attested' THEN
          value0:=p_event='ENTER' AND pr.decision_material#>'{transport,execution_context_bound}'='true'::jsonb
           AND effect_plan0->>'scope'='SANDBOX_ONLY' AND effect_plan0->>'effect'='MUTATION'
           AND effect_plan0#>'{row_equals,production_blocked}'='true'::jsonb
           AND effect_plan0#>>'{row_equals,operation_code}'=ctx->>'operation_code'
           AND sandbox_binding0->>'state'='CONTRACT_BOUND' AND sandbox_binding0->>'effect_class'='SANDBOX_SCOPED_WRITE';
         WHEN 'schema_inspection_current' THEN
          value0:=p_event='ENTER' AND relation_oid0 IS NOT NULL
           AND EXISTS(SELECT 1 FROM pg_class c WHERE c.oid=relation_oid0 AND c.relkind IN ('r','p') AND c.relrowsecurity)
           AND jsonb_typeof(effect_plan0->'columns')='array' AND jsonb_array_length(effect_plan0->'columns')>0
           AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(effect_plan0->'columns') col
            WHERE NOT EXISTS(SELECT 1 FROM pg_attribute a WHERE a.attrelid=relation_oid0
             AND a.attname=col AND a.attnum>0 AND NOT a.attisdropped));
         WHEN 'generic_contract_authority_valid' THEN
          value0:=p_event='ENTER' AND effect_plan0->>'state'='READY_FOR_NATIVE_INVOKER'
           AND sandbox_binding0->>'state'='CONTRACT_BOUND'
           AND sandbox_binding0->>'effect_class'='SANDBOX_SCOPED_WRITE'
           AND sandbox_binding0->>'contract_sha256'=dispatch_pin0->>'contract_sha256'
           AND effect_plan0->>'invoker_ref'=dispatch_pin0->>'invoker_ref'
           AND effect_plan0->>'action'=dispatch_pin0->>'action'
           AND effect_plan0->>'target_code'=dispatch_pin0->>'target_code'
           AND effect_plan0->'limit'='1'::jsonb AND effect_plan0->>'scope'='SANDBOX_ONLY';
         WHEN 'environment_destinations_canonical' THEN
          value0:=relation_oid0 IS NOT NULL AND effect_plan0->>'target_schema'='public'
           AND effect_plan0->>'target_relation'='lf_sandbox_runs'
           AND effect_plan0->>'scope'='SANDBOX_ONLY'
           AND effect_plan0->>'target_code'=dispatch_pin0->>'target_code'
           AND sandbox_binding0->>'contract_sha256'=effect_plan0->>'contract_sha256';
         WHEN 'thresholds_from_canonical_config' THEN
          value0:=EXISTS(SELECT 1 FROM public.lf_operation_contracts c
           CROSS JOIN LATERAL jsonb_array_elements(c.allowed#>'{sandbox_construction,targets}') t
           WHERE c.operation_code=ctx->>'operation_code' AND c.contract_sha=effect_identity0->>'contract_sha256'
            AND c.status='ACTIVE_ENFORCEMENT' AND t->>'code'=effect_plan0->>'target_code'
            AND t#>ARRAY['actions',effect_plan0->>'action','max_rows']=effect_plan0->'limit'
            AND private.lf_component_digest_v1(c.allowed->'sandbox_construction')=effect_identity0->>'policy_sha256');
         WHEN 'evidence_canonical_digest_verified' THEN
          value0:=pr.receipt_sha256=private.lf_sha256_jsonb_v1(pr.decision_material)
           AND effect_auth0.receipt_sha256=private.lf_sha256_jsonb_v1(effect_auth0.decision_material)
           AND effect_auth0.decision_material#>>'{transport,sandbox_effect_identity_sha256}'=private.lf_sha256_jsonb_v1(effect_identity0)
           AND (p_event='ENTER' OR (p_event='COMPLETE' AND jsonb_typeof(terminal_ledger0)='object'
            AND terminal0->>'row_sha256'=private.lf_component_digest_v1(row0)));
         WHEN 'evidence_identity_and_status_coherent' THEN
          value0:=pr.execution_id=p_execution_id AND pr.step_id=p_step_id AND pr.event=p_event
           AND pr.decision_material#>>'{occurrence_binding,phase}'='PREPARED'
           AND effect_auth0.execution_id=p_execution_id AND effect_auth0.step_id=p_step_id
           AND (p_event='ENTER' OR (p_event='COMPLETE' AND effect_auth0.decision='ALLOW'
            AND effect_auth0.normative_status='CALCULATED_COMPLIANT' AND jsonb_typeof(terminal_ledger0)='object'));
         WHEN 'duplicate_identity_semantic_conflict_resolved' THEN
          value0:=NOT EXISTS(SELECT 1 FROM public.lf_operation_effect_guard g
           WHERE g.execution_id=p_execution_id AND g.effect_scope=effect_identity0->>'effect_scope'
            AND (g.effect_request_sha256 IS DISTINCT FROM effect_identity0->>'request_sha256'
             OR g.dispatch_key IS DISTINCT FROM effect_identity0->>'dispatch_key'));
         WHEN 'durable_readback_verified' THEN
          value0:=p_event='COMPLETE' AND jsonb_typeof(terminal_ledger0)='object'
           AND jsonb_typeof(row0)='object' AND terminal0->>'row_sha256'=private.lf_component_digest_v1(row0);
         WHEN 'lock_order_and_backoff_valid' THEN
          lock_def0:=upper(pg_get_functiondef(identity_oid0));
          value0:=p_event='ENTER' AND jsonb_typeof(lock_proof0)='object'
           AND lock_proof0->>'execution_id'=p_execution_id
           AND lock_proof0->>'producer_definition_sha256'=encode(sha256(convert_to(pg_get_functiondef(identity_oid0),'UTF8')),'hex')
           AND position('FOR UPDATE' in lock_def0)>0 AND position('FOR SHARE' in lock_def0)>position('FOR UPDATE' in lock_def0)
           AND lock_def0 !~ '\m(LOOP|WHILE)\M';
         WHEN 'recovery_single_writer_idempotent' THEN
          reserve_oid0:=to_regprocedure('public.fn_lf_operation_reserve_effect_v1(text,text,bigint,text,text,text,text)');
          SELECT * INTO current_lock0 FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
          value0:=p_event='ENTER' AND reserve_oid0 IS NOT NULL
           AND current_lock0.lease_owner=lock_proof0->>'lease_owner' AND to_jsonb(current_lock0.lease_fence)=lock_proof0->'lease_fence'
           AND current_lock0.lease_expires_at>clock_timestamp()
           AND EXISTS(SELECT 1 FROM pg_constraint c WHERE c.conrelid='public.lf_operation_effect_guard'::regclass AND c.contype='p' AND pg_get_constraintdef(c.oid)='PRIMARY KEY (execution_id, effect_scope)')
           AND EXISTS(SELECT 1 FROM pg_constraint c WHERE c.conrelid='public.lf_operation_effect_guard'::regclass AND c.contype='u' AND pg_get_constraintdef(c.oid)='UNIQUE (dispatch_key)')
           AND position('ON CONFLICT (EXECUTION_ID,EFFECT_SCOPE) DO NOTHING' in upper(pg_get_functiondef(reserve_oid0)))>0
           AND NOT EXISTS(SELECT 1 FROM public.lf_operation_effect_guard g WHERE g.execution_id=p_execution_id AND g.effect_scope=effect_identity0->>'effect_scope'
            AND (g.effect_request_sha256 IS DISTINCT FROM effect_identity0->>'request_sha256' OR g.dispatch_key IS DISTINCT FROM effect_identity0->>'dispatch_key'));
         WHEN 'authorized_executor_and_resume_bound' THEN
          -- This is technical continuation of the admitted executor, not
          -- vendor/model/session attestation. Native provenance stays due
          -- under its independent mandatory rule. A CLAIM owner label,
          -- lease or OIDC workflow name alone never proves this fact.
          SELECT * INTO STRICT current_lock0 FROM public.lf_operation_execution
           WHERE execution_id=p_execution_id AND status='IN_PROGRESS';
          SELECT * INTO STRICT dispatch_row0 FROM private.lf_orchestrator_dispatch_receipts_v1 x
           WHERE x.receipt_id::text=effect_identity0->>'dispatch_receipt_id'
            AND x.consumer_execution_id=p_execution_id AND x.capability_code='SANDBOX_CONSTRUCTION';
          dispatch_guard0:=public.fn_lf_capability_orchestrator_entry_guard_v1(p_execution_id,
           dispatch_row0.capability_code,dispatch_row0.plan_digest,dispatch_row0.receipt_id);
          caller_transport0:=pr.decision_material#>'{transport,authenticated_caller}';
          admission_caller0:=jsonb_build_object(
           'method',current_lock0.manifest->>'governed_caller_method',
           'repository',current_lock0.manifest->>'caller_repository',
           'workflow_ref',current_lock0.manifest->>'caller_workflow_ref',
           'workflow_sha',current_lock0.manifest->>'caller_workflow_sha',
           'run_id',current_lock0.manifest->>'caller_run_id');
          owner_pin0:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
          continuity0:=public.lf_execution_continuation_decide_v1(p_execution_id);
          continuation_readback0:=rb->'continuity_readback';
          reserve_oid0:=to_regprocedure('public.fn_lf_operation_reserve_effect_v1(text,text,bigint,text,text,text,text)');
          value0:=jsonb_typeof(caller_transport0)='object'
           AND caller_transport0=admission_caller0
           AND caller_transport0->>'method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
           AND caller_transport0->>'run_id' ~ '^[0-9]{1,30}$'
           AND caller_transport0->>'workflow_sha' ~ '^[0-9a-f]{40}$'
           AND pr.decision_material#>'{transport,execution_context_bound}'='true'::jsonb
           AND pr.decision_material#>>'{transport,authority_receipt_ref}'=
              'github-oidc://'||(caller_transport0->>'repository')||'/actions/runs/'||(caller_transport0->>'run_id')
           AND effect_auth0.decision_material#>'{transport,authenticated_caller}'=admission_caller0
           AND effect_auth0.decision_material#>'{transport,execution_context_bound}'='true'::jsonb
           AND dispatch_guard0->'ready'='true'::jsonb AND dispatch_guard0->>'decision'='ORCHESTRATOR_ENTRY_ACCEPTED'
           AND dispatch_guard0->>'receipt_id'=dispatch_row0.receipt_id::text
           AND dispatch_row0.issued_by_execution_id=dispatch_row0.orchestrator_execution_id
           AND dispatch_row0.issued_at<=effect_auth0.recorded_at
           AND dispatch_row0.dispatch_scope->'sandbox_construction'=dispatch_pin0
           AND dispatch_pin0->>'actor_execution_id'=effect_identity0->>'actor_execution_id'
           AND continuity0->>'decision'='SAME_EXECUTION'
           AND continuity0->>'execution_id'=p_execution_id
           AND jsonb_typeof(continuation_readback0)='object'
           AND rb->>'continuity_readback_sha256'=private.lf_sha256_jsonb_v1(continuation_readback0)
           AND continuation_readback0->>'execution_id'=p_execution_id
           AND continuation_readback0->>'operation_code'=current_lock0.operation_code
           AND continuation_readback0->>'operation_revision_pin_sha256'=o->>'operation_revision_sha256'
           AND continuation_readback0->>'pinned_step_contract_sha256'=o->>'step_contract_sha256'
           AND continuation_readback0->>'step_contract_sha256'=o->>'step_contract_sha256'
           AND continuation_readback0->>'cursor'=p_step_id
           AND rb#>'{resolved,next_eligible_step_dispatched}'='true'::jsonb
           AND continuation_readback0#>'{dispatch,claim_exact}'='true'::jsonb
           AND continuation_readback0#>>'{dispatch,status}'='CLAIMED'
           AND continuation_readback0#>>'{dispatch,cursor_step}'=p_step_id
           AND continuation_readback0#>>'{dispatch,claimed_by}'=current_lock0.lease_owner
           AND (continuation_readback0#>>'{dispatch,claimed_at}')::timestamptz<=effect_auth0.recorded_at
           AND continuation_readback0#>'{owner,lease_bound}'='true'::jsonb
           AND continuation_readback0#>>'{owner,lease_owner}'=current_lock0.lease_owner
           AND continuation_readback0#>'{owner,lease_fence}'=to_jsonb(current_lock0.lease_fence)
           AND owner_pin0.seq IS NOT NULL
           AND owner_pin0.pin_key=continuation_readback0#>>'{owner,declared_lane}'
           AND owner_pin0.pin_key=continuation_readback0#>>'{dispatch,lane}'
           AND owner_pin0.pin_payload->>'owner'=current_lock0.lease_owner
           AND owner_pin0.pin_sha256=private.lf_sha256_jsonb_v1(jsonb_build_object(
               'lane',owner_pin0.pin_key,'owner',owner_pin0.pin_payload->>'owner'))
           AND owner_pin0.pin_sha256=continuation_readback0#>>'{owner,owner_pin_sha256}'
           AND owner_pin0.pinned_at<=effect_auth0.recorded_at
           AND jsonb_typeof(lock_proof0)='object'
           AND lock_proof0->>'execution_id'=p_execution_id
           AND lock_proof0->>'lease_owner'=current_lock0.lease_owner
           AND lock_proof0->'lease_fence'=to_jsonb(current_lock0.lease_fence)
           AND current_lock0.lease_fence>0
           AND current_lock0.lease_expires_at>clock_timestamp()
           AND (lock_proof0->>'checked_at')::timestamptz<(lock_proof0->>'lease_expires_at')::timestamptz
           AND (lock_proof0->>'lease_expires_at')::timestamptz=current_lock0.lease_expires_at
           AND identity_oid0 IS NOT NULL AND lock_proof0->>'producer_definition_sha256'=
               encode(sha256(convert_to(pg_get_functiondef(identity_oid0),'UTF8')),'hex')
           AND reserve_oid0 IS NOT NULL
           AND EXISTS(SELECT 1 FROM pg_constraint c WHERE c.conrelid='public.lf_operation_effect_guard'::regclass
               AND c.contype='p' AND pg_get_constraintdef(c.oid)='PRIMARY KEY (execution_id, effect_scope)')
           AND EXISTS(SELECT 1 FROM pg_constraint c WHERE c.conrelid='public.lf_operation_effect_guard'::regclass
               AND c.contype='u' AND pg_get_constraintdef(c.oid)='UNIQUE (dispatch_key)')
           AND NOT EXISTS(SELECT 1 FROM public.lf_operation_effect_guard g WHERE
                ((g.execution_id=p_execution_id AND g.effect_scope=effect_identity0->>'effect_scope')
                 OR g.dispatch_key=effect_identity0->>'dispatch_key')
               AND (g.execution_id IS DISTINCT FROM p_execution_id
                 OR g.effect_scope IS DISTINCT FROM effect_identity0->>'effect_scope'
                 OR g.effect_request_sha256 IS DISTINCT FROM effect_identity0->>'request_sha256'
                 OR g.dispatch_key IS DISTINCT FROM effect_identity0->>'dispatch_key'
                 OR g.created_by_execution_id IS DISTINCT FROM effect_identity0->>'actor_execution_id'
                 OR g.state IS DISTINCT FROM 'SUCCEEDED'))
           AND (p_event='ENTER' OR (p_event='COMPLETE'
                AND jsonb_typeof(terminal_ledger0)='object'
                AND EXISTS(SELECT 1 FROM public.lf_operation_effect_guard g
                  WHERE g.execution_id=p_execution_id AND g.effect_scope=effect_identity0->>'effect_scope'
                    AND g.effect_request_sha256=effect_identity0->>'request_sha256'
                    AND g.dispatch_key=effect_identity0->>'dispatch_key'
                    AND g.created_by_execution_id=effect_identity0->>'actor_execution_id'
                    AND g.state='SUCCEEDED' AND g.receipt=terminal0)));
          -- The original admitted run must remain the current receiver.
          -- A changed run/session requires its own governed rebind, not a
          -- positive from a surviving lease. Do not certify native provenance.
          IF value0 IS DISTINCT FROM true THEN
           reason0:='FACT_MATERIAL_AUTHENTICATED_CONTINUATION_UNVERIFIED';EXIT;
          END IF;
          continuity_proof0:=jsonb_build_object('provider','SUPABASE','technical_executor_only',true,
           'native_provenance_attested',false,'dispatch_receipt_sha256',dispatch_row0.receipt_sha256,
           'continuity_readback_sha256',rb->>'continuity_readback_sha256','owner_pin_sha256',owner_pin0.pin_sha256,
           'lease_fence',current_lock0.lease_fence,'admitted_caller_sha256',private.lf_sha256_jsonb_v1(admission_caller0),
           'reserve_definition_sha256',encode(sha256(convert_to(pg_get_functiondef(reserve_oid0),'UTF8')),'hex'),
           'effect_authority',false);
         WHEN 'operation_timeout_configured' THEN
          value0:=p_event='ENTER' AND jsonb_typeof(lock_proof0)='object' AND lock_proof0->>'execution_id'=p_execution_id
           AND (lock_proof0->>'lease_expires_at')::timestamptz>(lock_proof0->>'checked_at')::timestamptz
           AND (lock_proof0->>'lease_expires_at')::timestamptz>clock_timestamp();
         WHEN 'sql_effect_invocation_isolated' THEN
          apply_oid0:=to_regprocedure('private.lf_sandbox_construction_apply_v2(text,uuid,jsonb,jsonb,text,bigint,text)');
          apply_def0:=lower(pg_get_functiondef(apply_oid0));
          value0:=p_event='ENTER' AND apply_oid0 IS NOT NULL
           AND position('result:=private.lf_sandbox_run_record_v2(p_execution_id,plan,p_payload);' in apply_def0)>0
           AND (length(apply_def0)-length(replace(apply_def0,'private.lf_sandbox_run_record_v2(p_execution_id,plan,p_payload)','')))=length('private.lf_sandbox_run_record_v2(p_execution_id,plan,p_payload)');
         WHEN 'parent_child_binding_valid','async_dispatch_ack_correlated' THEN
          SELECT * INTO dispatch_row0 FROM private.lf_orchestrator_dispatch_receipts_v1 x WHERE x.receipt_id::text=effect_identity0->>'dispatch_receipt_id' AND x.consumer_execution_id=p_execution_id;
          dispatch_guard0:=public.fn_lf_capability_orchestrator_entry_guard_v1(p_execution_id,'SANDBOX_CONSTRUCTION',dispatch_row0.plan_digest,dispatch_row0.receipt_id);
          value0:=dispatch_guard0->'ready'='true'::jsonb AND dispatch_guard0->>'decision'='ORCHESTRATOR_ENTRY_ACCEPTED'
           AND dispatch_guard0->>'receipt_id'=effect_identity0->>'dispatch_receipt_id'
           AND dispatch_guard0->>'orchestrator_execution_id'=dispatch_row0.orchestrator_execution_id
           AND dispatch_row0.dispatch_scope->'sandbox_construction'=dispatch_pin0;
         WHEN 'step_value_isolation_valid' THEN
          value0:=pg_typeof(pr.occurrence)='jsonb'::regtype AND pr.decision_material->'occurrence'=pr.occurrence
           AND pr.receipt_sha256=private.lf_sha256_jsonb_v1(pr.decision_material);
         WHEN 'transport_no_loss_verified' THEN
          value0:=pr.decision_material->'occurrence'=pr.occurrence AND pr.receipt_sha256=private.lf_sha256_jsonb_v1(pr.decision_material)
           AND effect_auth0.decision_material#>>'{transport,sandbox_effect_identity_sha256}'=private.lf_sha256_jsonb_v1(effect_identity0)
           AND (p_event='ENTER' OR (p_event='COMPLETE' AND terminal0->>'row_sha256'=private.lf_component_digest_v1(row0) AND jsonb_typeof(terminal_ledger0)='object'));
         WHEN 'database_immutable_ledger_protected' THEN
          value0:=EXISTS(SELECT 1 FROM pg_trigger t WHERE t.tgrelid='private.lf_evidence_ledger_v1'::regclass AND NOT t.tgisinternal AND t.tgenabled IN ('O','A')
           AND (t.tgtype&24)=24 AND t.tgfoid=to_regprocedure('private.fn_lf_evidence_ledger_guard_v1()')
           AND position('BLOCK_LF_EVIDENCE_LEDGER_APPEND_ONLY' in pg_get_functiondef(t.tgfoid))>0)
           AND (SELECT count(*) FROM pg_roles r WHERE r.rolname IN ('anon','authenticated','service_role'))=3
           AND NOT EXISTS(SELECT 1 FROM pg_roles r WHERE r.rolname IN ('anon','authenticated','service_role') AND (has_table_privilege(r.oid,'private.lf_evidence_ledger_v1','UPDATE') OR has_table_privilege(r.oid,'private.lf_evidence_ledger_v1','DELETE') OR has_table_privilege(r.oid,'private.lf_evidence_ledger_v1','TRUNCATE')));
         WHEN 'causal_lineage_and_execution_layers_proven' THEN
          value0:=p_event='COMPLETE' AND effect_auth0.decision='ALLOW' AND effect_auth0.decision_material#>'{transport,execution_context_bound}'='true'::jsonb
           AND terminal0->>'dispatch_receipt_id'=effect_identity0->>'dispatch_receipt_id' AND terminal0->>'request_sha256'=effect_identity0->>'request_sha256'
           AND terminal0->>'row_sha256'=private.lf_component_digest_v1(row0) AND jsonb_typeof(terminal_ledger0)='object';
         WHEN 'restriction_scope_and_existing_controls_valid','database_effective_grants_minimal','execution_effect_authority_scoped' THEN
          -- Verify the application boundary and the guarded SQL invocation.
          -- Provider administration is outside the end-user grant check.
          SELECT * INTO STRICT scope_exec0 FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
          SELECT * INTO STRICT scope_contract0 FROM public.lf_operation_contracts c WHERE c.operation_code=scope_exec0.operation_code
           AND c.contract_sha=effect_identity0->>'contract_sha256' AND c.status='ACTIVE_ENFORCEMENT';
          SELECT * INTO STRICT dispatch_row0 FROM private.lf_orchestrator_dispatch_receipts_v1 x
           WHERE x.receipt_id::text=effect_identity0->>'dispatch_receipt_id' AND x.consumer_execution_id=p_execution_id;
          dispatch_guard0:=public.fn_lf_capability_orchestrator_entry_guard_v1(p_execution_id,'SANDBOX_CONSTRUCTION',
           dispatch_row0.plan_digest,dispatch_row0.receipt_id);
          effect_pin0:=private.lf_execution_pin_current_v1(p_execution_id,'EFFECT_SCOPE');
          transition_oid0:=to_regprocedure('public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)');
          apply_oid0:=to_regprocedure('private.lf_sandbox_construction_apply_v2(text,uuid,jsonb,jsonb,text,bigint,text)');
          acl_ok0:=transition_oid0 IS NOT NULL AND apply_oid0 IS NOT NULL AND writer_oid0 IS NOT NULL AND relation_oid0 IS NOT NULL
           AND (SELECT count(*) FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role'))=3
           AND has_function_privilege('service_role',transition_oid0,'EXECUTE')
           AND NOT EXISTS(SELECT 1 FROM pg_roles r WHERE r.rolname IN ('anon','authenticated')
            AND has_function_privilege(r.oid,transition_oid0,'EXECUTE'))
           AND EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=apply_oid0 AND p.prosecdef
            AND p.proconfig @> ARRAY['search_path=pg_catalog, pg_temp'])
           AND EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=writer_oid0 AND NOT p.prosecdef)
           AND NOT EXISTS(SELECT 1 FROM pg_roles r WHERE r.rolname IN ('anon','authenticated')
            AND (has_function_privilege(r.oid,apply_oid0,'EXECUTE') OR has_function_privilege(r.oid,writer_oid0,'EXECUTE')
             OR has_any_column_privilege(r.oid,relation_oid0,'INSERT') OR has_any_column_privilege(r.oid,relation_oid0,'UPDATE')
             OR has_table_privilege(r.oid,relation_oid0,'DELETE') OR has_table_privilege(r.oid,relation_oid0,'TRUNCATE')))
           AND NOT EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL
            aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) a
            WHERE c.oid=relation_oid0 AND a.grantee=0 AND a.privilege_type IN ('INSERT','UPDATE','DELETE','TRUNCATE'))
           AND NOT EXISTS(SELECT 1 FROM pg_attribute c CROSS JOIN LATERAL aclexplode(c.attacl) a
            WHERE c.attrelid=relation_oid0 AND c.attnum>0 AND NOT c.attisdropped AND a.grantee=0
             AND a.privilege_type IN ('INSERT','UPDATE'))
           AND NOT EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL
            aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
            WHERE p.oid IN (apply_oid0,writer_oid0,transition_oid0) AND a.grantee=0 AND a.privilege_type='EXECUTE')
           AND position('reservation:=public.fn_lf_operation_reserve_effect_v1(' in lower(pg_get_functiondef(apply_oid0)))>0
           AND position('result:=private.lf_sandbox_run_record_v2(' in lower(pg_get_functiondef(apply_oid0)))>
               position('raise exception ''sandbox_effect_not_reserved''' in lower(pg_get_functiondef(apply_oid0)));
          IF kv.key='database_effective_grants_minimal' THEN
           value0:=acl_ok0;
          ELSE
           value0:=p_event='ENTER' AND pr.decision_material#>'{transport,execution_context_bound}'='true'::jsonb
            AND pr.decision_material#>>'{transport,authenticated_caller,repository}'=scope_exec0.manifest->>'caller_repository'
            AND pr.decision_material#>>'{transport,authenticated_caller,workflow_ref}'=scope_exec0.manifest->>'caller_workflow_ref'
            AND pr.decision_material#>>'{transport,authenticated_caller,workflow_sha}'=scope_exec0.manifest->>'caller_workflow_sha'
            AND dispatch_guard0->'ready'='true'::jsonb AND dispatch_guard0->>'decision'='ORCHESTRATOR_ENTRY_ACCEPTED'
            AND dispatch_guard0->>'receipt_id'=effect_identity0->>'dispatch_receipt_id'
            AND dispatch_row0.dispatch_scope->'sandbox_construction'=dispatch_pin0
            AND effect_pin0.seq IS NOT NULL AND effect_pin0.pin_sha256=private.lf_sha256_jsonb_v1(private.lf_effect_scope_v1(scope_exec0))
            AND scope_contract0.allowed->'sandbox_only'='true'::jsonb
            AND scope_contract0.allowed->'production_allowed'='false'::jsonb
            AND scope_contract0.allowed->'runtime_effect_enabled'='true'::jsonb
            AND scope_contract0.allowed->>'effect_class'='SANDBOX_SCOPED_WRITE'
            AND scope_contract0.blocked @> '["BUSINESS_TABLE_EFFECT","CROSS_DOMAIN","UNREGISTERED_WRITER"]'::jsonb
            AND scope_contract0.required_before_write @> '["AUTHENTICATED_NATIVE_TRANSPORT","CANONICAL_DISPATCH_RECEIPT_AND_BINDING","APPLICABLE_NUCLEUS_EFFECT_DECISION","LIVE_LEASE_AND_FENCE"]'::jsonb
            AND effect_plan0->>'scope'='SANDBOX_ONLY' AND effect_plan0->>'cost_policy'='ZERO_COST_ONLY'
            AND effect_plan0#>'{row_equals,production_blocked}'='true'::jsonb AND effect_plan0->'limit'='1'::jsonb
            AND acl_ok0;
          END IF;
         WHEN 'async_upstream_output_materialized' THEN
          -- The consumed upstream output is the exact orchestrator dispatch.
          SELECT * INTO STRICT dispatch_row0 FROM private.lf_orchestrator_dispatch_receipts_v1 x
           WHERE x.receipt_id::text=effect_identity0->>'dispatch_receipt_id'
            AND x.consumer_execution_id=p_execution_id AND x.capability_code='SANDBOX_CONSTRUCTION';
          dispatch_guard0:=public.fn_lf_capability_orchestrator_entry_guard_v1(p_execution_id,'SANDBOX_CONSTRUCTION',
           dispatch_row0.plan_digest,dispatch_row0.receipt_id);
          SELECT * INTO STRICT scope_exec0 FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
          value0:=dispatch_guard0->'ready'='true'::jsonb AND dispatch_guard0->>'decision'='ORCHESTRATOR_ENTRY_ACCEPTED'
           AND dispatch_guard0->>'receipt_id'=dispatch_row0.receipt_id::text
           AND dispatch_row0.issued_at<=pr.recorded_at
           AND scope_exec0.manifest->'sandbox_construction'=dispatch_row0.dispatch_scope->'sandbox_construction'
           AND dispatch_row0.dispatch_scope->'sandbox_construction'=dispatch_pin0
           AND dispatch_pin0->>'contract_sha256'=effect_identity0->>'contract_sha256'
           AND dispatch_pin0->>'policy_sha256'=effect_identity0->>'policy_sha256'
           AND (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256=b->>'operation_revision_sha256'
           AND (private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET')).pin_payload->'steps'->>p_step_id=b->>'step_contract_sha256';
         WHEN 'execution_environment_minimal_isolated' THEN
          -- Exact SQL execution environment, not model/provider provenance.
          apply_oid0:=to_regprocedure('private.lf_sandbox_construction_apply_v2(text,uuid,jsonb,jsonb,text,bigint,text)');
          value0:=p_event='ENTER' AND effect_plan0->>'scope'='SANDBOX_ONLY'
           AND effect_plan0->>'cost_policy'='ZERO_COST_ONLY'
           AND effect_plan0->>'target_schema'='public' AND effect_plan0->>'target_relation'='lf_sandbox_runs'
           AND effect_plan0->'limit'='1'::jsonb AND effect_plan0#>'{row_equals,production_blocked}'='true'::jsonb
           AND writer_oid0=to_regprocedure('private.lf_sandbox_run_record_v2(text,jsonb,jsonb)')
           AND EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=apply_oid0 AND p.prosecdef
             AND p.proconfig @> ARRAY['search_path=pg_catalog, pg_temp'])
           AND EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=writer_oid0 AND NOT p.prosecdef)
           AND NOT EXISTS(SELECT 1 FROM pg_roles r WHERE r.rolname IN ('anon','authenticated')
            AND (has_function_privilege(r.oid,writer_oid0,'EXECUTE') OR has_function_privilege(r.oid,apply_oid0,'EXECUTE')));
         WHEN 'material_acceptance_gate_preserved' THEN
          -- Preserve the actual normative acceptance gate and observe the
          -- previous ALLOW plus verified terminal receipt at COMPLETE.
          SELECT * INTO STRICT scope_contract0 FROM public.lf_operation_contracts c
           WHERE c.operation_code=ctx->>'operation_code' AND c.contract_sha=effect_identity0->>'contract_sha256'
            AND c.status='ACTIVE_ENFORCEMENT';
          value0:=scope_contract0.required_before_write @> '["APPLICABLE_NUCLEUS_EFFECT_DECISION"]'::jsonb
           AND scope_contract0.required_after_write @> '["EXACT_ONE_ROW_READBACK","CANONICAL_EFFECT_RECEIPT","NO_BUSINESS_EFFECT"]'::jsonb
           AND EXISTS(SELECT 1 FROM plataforma.nucleo_regla_versiones v WHERE v.regla='VERSIONED_CONTRACT_BOUNDARY'
            AND v.version=4 AND v.estado='PUBLICADA' AND v.vigente_hasta IS NULL AND v.ficha#>>'{aplicabilidad,binding_state}'='BOUND')
           AND (p_event='ENTER' OR (p_event='COMPLETE' AND effect_auth0.decision='ALLOW'
            AND effect_auth0.normative_status='CALCULATED_COMPLIANT' AND effect_auth0.decision_material->'effect_authority'='true'::jsonb
            AND jsonb_typeof(terminal_ledger0)='object' AND terminal0->>'row_sha256'=private.lf_component_digest_v1(row0)));
         WHEN 'human_decision_authority_receipt_valid' THEN
          -- The human-decision obligation remains due. Its positive
          -- conditional outcome is sourced from the governed, exact
          -- technical contract, not from an OIDC role or a missing receipt.
          SELECT * INTO STRICT scope_contract0 FROM public.lf_operation_contracts c
           WHERE c.operation_code=ctx->>'operation_code' AND c.contract_sha=effect_identity0->>'contract_sha256'
            AND c.status='ACTIVE_ENFORCEMENT';
          SELECT * INTO STRICT dispatch_row0 FROM private.lf_orchestrator_dispatch_receipts_v1 x
           WHERE x.receipt_id::text=effect_identity0->>'dispatch_receipt_id'
            AND x.consumer_execution_id=p_execution_id AND x.capability_code='SANDBOX_CONSTRUCTION';
          dispatch_guard0:=public.fn_lf_capability_orchestrator_entry_guard_v1(p_execution_id,'SANDBOX_CONSTRUCTION',
            dispatch_row0.plan_digest,dispatch_row0.receipt_id);
          value0:=scope_contract0.allowed->'technical_decision_boundary'=
            jsonb_build_object('mode','TECHNICAL_CONTRACT_ONLY','human_decision_required',false,
             'scope','SANDBOX_ONLY','target_code','REGISTER_RUN_LF','action','REGISTER_RUN',
             'mutation_kind','INSERT_NEW','max_rows',1,'production_allowed',false,
             'normative_approval_substitution_allowed',false,'policy_sha256',effect_identity0->>'policy_sha256')
           AND scope_contract0.contract_sha=private.lf_sha256_jsonb_v1(jsonb_build_object(
            'operation_code',scope_contract0.operation_code,'contract_code',scope_contract0.contract_code,
            'contract_path',scope_contract0.contract_path,'allowed',scope_contract0.allowed,'blocked',scope_contract0.blocked,
            'required_before_write',scope_contract0.required_before_write,'required_after_write',scope_contract0.required_after_write))
           AND private.lf_component_digest_v1(scope_contract0.allowed->'sandbox_construction')=effect_identity0->>'policy_sha256'
           AND scope_contract0.allowed->'sandbox_only'='true'::jsonb AND scope_contract0.allowed->'production_allowed'='false'::jsonb
           AND scope_contract0.required_before_write @> '["AUTHENTICATED_NATIVE_TRANSPORT","CANONICAL_DISPATCH_RECEIPT_AND_BINDING","APPLICABLE_NUCLEUS_EFFECT_DECISION"]'::jsonb
           AND scope_contract0.blocked @> '["BUSINESS_TABLE_EFFECT","CROSS_DOMAIN","UNAUTHORIZED_PUBLICATION"]'::jsonb
           AND dispatch_guard0->'ready'='true'::jsonb AND dispatch_guard0->>'decision'='ORCHESTRATOR_ENTRY_ACCEPTED'
           AND dispatch_row0.dispatch_scope->'sandbox_construction'=dispatch_pin0
           AND effect_plan0->>'scope'='SANDBOX_ONLY' AND effect_plan0->>'cost_policy'='ZERO_COST_ONLY'
           AND effect_plan0->>'target_code'='REGISTER_RUN_LF' AND effect_plan0->>'action'='REGISTER_RUN'
           AND effect_plan0->'limit'='1'::jsonb AND effect_plan0#>'{row_equals,production_blocked}'='true'::jsonb
           AND NOT EXISTS(SELECT 1 FROM private.lf_human_decision_classification_rules_v1 r
            WHERE r.status='ACTIVE' AND r.producer_code IN (ctx->>'operation_code','SANDBOX_CONSTRUCTION'))
           AND pr.decision_material#>'{transport,execution_context_bound}'='true'::jsonb
           AND (p_event='ENTER' OR (p_event='COMPLETE' AND effect_auth0.decision_material->'effect_authority'='true'::jsonb
            AND jsonb_typeof(terminal_ledger0)='object'));
         WHEN 'operation_clock_consistent','coverage_universe_canonical_frozen' THEN
          package_pin0:=private.lf_execution_pin_current_v1(p_execution_id,'RULE_PACKAGE','GLOBAL');
          package_now0:=private.lf_rule_package_v1(transaction_timestamp());
          IF package_pin0.seq IS NOT NULL AND package_pin0.pin_payload->>'at' IS NOT NULL THEN
           package_at0:=private.lf_rule_package_v1((package_pin0.pin_payload->>'at')::timestamptz);
           value0:=package_pin0.pin_sha256=package_at0->>'hash'
            AND package_pin0.pin_sha256=package_now0->>'hash'
            AND package_at0->'rules'=package_now0->'rules'
            AND (package_pin0.pin_payload->>'rule_count')::int=(SELECT count(*) FROM jsonb_object_keys(package_now0->'rules'));
           IF kv.key='coverage_universe_canonical_frozen' THEN value0:=value0 AND p_event='ENTER';END IF;
          END IF;
         WHEN 'coverage_mapping_and_residual_valid','coverage_exclusions_authorized','applicability_exclusion_positive_authority','stage_evidence_applicable' THEN
          -- Compute the actual effective blocking package and the exact due
          -- resolver set. No value is inferred from the existence of a name.
          -- The existing metadata validator checks the cited exclusion source.
          SELECT st.nucleo_nodo INTO STRICT coverage_node0 FROM private.lf_lifecycle_stages_v1 st
           WHERE st.stage=ctx#>>'{stage,lifecycle_stage}' AND st.effect_stage AND st.normative_basis='CURRENT';
          coverage_context0:=o||jsonb_build_object('operation_code',ctx->>'operation_code','lifecycle_stage',ctx#>>'{stage,lifecycle_stage}');
          coverage_refs0:='{}'::jsonb;coverage_ok0:=true;coverage_exclusions_ok0:=true;coverage_count0:=0;
          FOR coverage_rule0 IN SELECT DISTINCT r.regla,r.version,v.condicion,v.ficha
           FROM plataforma.nucleo_reglas_efectivas_v1(coverage_node0,transaction_timestamp()) r
           JOIN plataforma.nucleo_regla_versiones v ON v.regla=r.regla AND v.version=r.version
           WHERE v.efecto='BLOQUEAR' LOOP
           coverage_count0:=coverage_count0+1;
           IF coverage_rule0.ficha#>>'{aplicabilidad,binding_state}' IS DISTINCT FROM 'BOUND' OR plataforma.nucleo_aplicabilidad_metadata_problema_v1(coverage_rule0.condicion,coverage_rule0.ficha->'aplicabilidad') IS NOT NULL THEN coverage_ok0:=false;coverage_exclusions_ok0:=false;EXIT;END IF;
           coverage_selected0:=plataforma.nucleo_aplicabilidad_grupos_v1(coverage_rule0.condicion,coverage_rule0.ficha->'aplicabilidad',coverage_context0);
           IF coverage_selected0->>'status' IS DISTINCT FROM 'SELECTED'
            OR jsonb_typeof(coverage_selected0->'groups') IS DISTINCT FROM 'array' THEN
            coverage_ok0:=false;coverage_exclusions_ok0:=false;EXIT;
           END IF;
           FOR coverage_group0 IN SELECT value FROM jsonb_array_elements(coverage_selected0->'groups') LOOP
            IF coverage_group0->>'disposition'='APPLICABLE_DUE' THEN
             IF EXISTS(SELECT 1 FROM jsonb_each(coverage_group0->'fact_resolver_refs') x
              WHERE (coverage_refs0 ? x.key AND coverage_refs0->x.key IS DISTINCT FROM x.value)
               OR d#>ARRAY['fact_resolver_refs',x.key] IS DISTINCT FROM x.value) THEN coverage_ok0:=false;EXIT;END IF;
             coverage_refs0:=coverage_refs0||(coverage_group0->'fact_resolver_refs');
            ELSIF coverage_group0->>'disposition' IS DISTINCT FROM 'NOT_DUE' THEN
             coverage_ok0:=false;coverage_exclusions_ok0:=false;EXIT;
            END IF;
           END LOOP;
           EXIT WHEN NOT coverage_ok0;
          END LOOP;
          value0:=coverage_count0>0 AND coverage_ok0 AND coverage_exclusions_ok0 AND coverage_refs0=d->'fact_resolver_refs';
         WHEN 'durable_artifact_and_state_bound' THEN
          value0:=p_event='COMPLETE' AND jsonb_typeof(terminal_ledger0)='object'
           AND EXISTS(SELECT 1 FROM public.lf_operation_effect_guard g
            WHERE g.execution_id=p_execution_id AND g.effect_scope=effect_identity0->>'effect_scope'
             AND g.state='SUCCEEDED' AND g.receipt=terminal0)
           AND terminal0->>'row_sha256'=private.lf_component_digest_v1(row0)
           AND terminal0->>'request_sha256'=effect_identity0->>'request_sha256';
         WHEN 'evidence_material_transport_verified','query_result_not_hidden' THEN
          value0:=pr.decision_material->'occurrence'=pr.occurrence
           AND pr.receipt_sha256=private.lf_sha256_jsonb_v1(pr.decision_material)
           AND effect_auth0.decision_material#>>'{transport,sandbox_effect_identity_sha256}'=private.lf_sha256_jsonb_v1(effect_identity0)
           AND effect_plan0->>'state'='READY_FOR_NATIVE_INVOKER'
           AND (p_event='ENTER' OR (p_event='COMPLETE' AND jsonb_typeof(terminal_ledger0)='object'
            AND terminal0->>'row_sha256'=private.lf_component_digest_v1(row0)));
         WHEN 'reuse_compatibility_valid' THEN
          continuity0:=public.lf_execution_continuation_decide_v1(p_execution_id);
          value0:=continuity0->>'execution_id'=p_execution_id AND continuity0->>'decision'='SAME_EXECUTION'
           AND b->>'operation_revision_sha256'=o->>'operation_revision_sha256'
           AND b->>'step_contract_sha256'=o->>'step_contract_sha256'
           AND writer_oid0 IS NOT NULL AND effect_identity0->>'writer_sha256'=encode(sha256(convert_to(pg_get_functiondef(writer_oid0),'UTF8')),'hex');
         WHEN 'reused_approval_currentness_valid' THEN
          value0:=p_event='COMPLETE' AND effect_auth0.decision='ALLOW'
           AND effect_auth0.normative_status='CALCULATED_COMPLIANT'
           AND effect_auth0.decision_material->>'sandbox_effect_rule_digest'=rule_digest0
           AND effect_auth0.receipt_sha256=private.lf_sha256_jsonb_v1(effect_auth0.decision_material)
           AND effect_auth0.occurrence->>'operation_revision_sha256'=o->>'operation_revision_sha256'
           AND effect_auth0.occurrence->>'step_contract_sha256'=o->>'step_contract_sha256'
           AND jsonb_typeof(terminal_ledger0)='object';
         WHEN 'secret_and_safety_boundary_preserved' THEN
          -- Validate the actual sealed transport and typed writer boundary.
          -- No native model, human identity or upstream secret-handling claim
          -- is inferred from the OIDC token or workflow identifier.
          caller_transport0:=pr.decision_material#>'{transport,authenticated_caller}';
          SELECT * INTO STRICT scope_exec0 FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
          SELECT * INTO STRICT scope_contract0 FROM public.lf_operation_contracts c
           WHERE c.operation_code=scope_exec0.operation_code AND c.contract_sha=effect_identity0->>'contract_sha256'
            AND c.status='ACTIVE_ENFORCEMENT';
          apply_oid0:=to_regprocedure('private.lf_sandbox_construction_apply_v2(text,uuid,jsonb,jsonb,text,bigint,text)');
          transition_oid0:=to_regprocedure('public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)');
          apply_def0:=lower(pg_get_functiondef(apply_oid0));
          value0:=jsonb_typeof(caller_transport0)='object'
           AND caller_transport0 ?& ARRAY['method','repository','workflow_ref','workflow_sha','run_id']
           AND (caller_transport0-ARRAY['method','repository','workflow_ref','workflow_sha','run_id'])='{}'::jsonb
           AND caller_transport0->>'method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
           AND caller_transport0->>'repository'=scope_exec0.manifest->>'caller_repository'
           AND caller_transport0->>'workflow_ref'=scope_exec0.manifest->>'caller_workflow_ref'
           AND caller_transport0->>'workflow_sha'=scope_exec0.manifest->>'caller_workflow_sha'
           AND caller_transport0->>'workflow_sha' ~ '^[0-9a-f]{40}$'
           AND caller_transport0->>'run_id' ~ '^[0-9]{1,30}$'
           AND o->>'authority_receipt_ref'='github-oidc://'||(caller_transport0->>'repository')||'/actions/runs/'||(caller_transport0->>'run_id')
           AND pr.decision_material#>'{transport,execution_context_bound}'='true'::jsonb
           AND effect_plan0->>'scope'='SANDBOX_ONLY' AND effect_plan0->>'cost_policy'='ZERO_COST_ONLY'
           AND effect_plan0->>'target_relation'='lf_sandbox_runs' AND effect_plan0->'limit'='1'::jsonb
           AND scope_contract0.allowed->'production_allowed'='false'::jsonb
           AND scope_contract0.blocked @> '["BUSINESS_TABLE_EFFECT","CROSS_DOMAIN","UNREGISTERED_WRITER","UNAUTHORIZED_PUBLICATION"]'::jsonb
           AND EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=apply_oid0 AND p.prosecdef
            AND p.proconfig @> ARRAY['search_path=pg_catalog, pg_temp'])
           AND EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=writer_oid0 AND NOT p.prosecdef)
           AND NOT EXISTS(SELECT 1 FROM pg_roles r WHERE r.rolname IN ('anon','authenticated')
            AND (has_function_privilege(r.oid,apply_oid0,'EXECUTE') OR has_function_privilege(r.oid,writer_oid0,'EXECUTE')
             OR has_function_privilege(r.oid,transition_oid0,'EXECUTE')
             OR has_any_column_privilege(r.oid,relation_oid0,'INSERT') OR has_any_column_privilege(r.oid,relation_oid0,'UPDATE')
             OR has_table_privilege(r.oid,relation_oid0,'DELETE') OR has_table_privilege(r.oid,relation_oid0,'TRUNCATE')))
           AND NOT EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL
             aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
             WHERE p.oid IN (apply_oid0,writer_oid0,transition_oid0) AND a.grantee=0 AND a.privilege_type='EXECUTE')
           AND NOT EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL
             aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) a
             WHERE c.oid=relation_oid0 AND a.grantee=0 AND a.privilege_type IN ('INSERT','UPDATE','DELETE','TRUNCATE'))
           AND NOT EXISTS(SELECT 1 FROM pg_attribute c CROSS JOIN LATERAL aclexplode(c.attacl) a
             WHERE c.attrelid=relation_oid0 AND c.attnum>0 AND NOT c.attisdropped AND a.grantee=0
              AND a.privilege_type IN ('INSERT','UPDATE'))
           AND position('reservation:=public.fn_lf_operation_reserve_effect_v1(' in apply_def0)>0
           AND position('g.state=''reserved''' in apply_def0)>position('reservation:=public.fn_lf_operation_reserve_effect_v1(' in apply_def0)
           AND position('result:=private.lf_sandbox_run_record_v2(' in apply_def0)>position('g.state=''reserved''' in apply_def0)
           AND (p_event='ENTER' OR (p_event='COMPLETE' AND jsonb_typeof(terminal_ledger0)='object'
            AND terminal0->'production_effect_authorized'='false'::jsonb
            AND terminal0->>'row_sha256'=private.lf_component_digest_v1(row0)));
         WHEN 'source_authority_supabase','source_canonical_resolution_valid','source_family_classified',
              'source_fallback_controlled','source_repository_binding_valid','source_visual_support_valid','source_existing_artifact_valid' THEN
          -- Resolve the exact E9 source route in the canonical catalog.
          -- The SQL reader does not hydrate GitHub, Drive or an artifact
          -- from a caller. It resolves the official policy and canonical
          -- operation family BEFORE reading the exact pinned material.
          -- No assertion about earlier native-chat source use is made.
          SELECT count(*) INTO n FROM public.v_lf_fuente_operativa a
           WHERE a.codigo_activo='ACT-0001' AND a.estado_operativo='ACTIVO';
          IF n<>1 THEN reason0:='FACT_MATERIAL_CANONICAL_SOURCE_UNRESOLVED';EXIT;END IF;
          SELECT p.policy_payload,p.policy_sha,p.policy_version INTO STRICT source_policy0,source_policy_sha0,source_policy_version0
           FROM public.lf_policy_versions p JOIN public.v_lf_fuente_operativa a
             ON a.codigo_activo=p.policy_code AND a.version_normalizada=p.policy_version AND a.estado_operativo='ACTIVO'
           WHERE p.policy_code='POL-LF-SOURCE-RESOLUTION' AND p.status='ACTIVE' AND p.superseded_at IS NULL
             AND p.effective_at<=pr.recorded_at;
          IF source_policy_sha0 IS DISTINCT FROM private.lf_sha256_jsonb_v1(source_policy0)
           OR source_policy0->>'authority' IS DISTINCT FROM 'SUPABASE'
           OR source_policy0->>'scope' IS DISTINCT FROM 'TRANSVERSAL_LF_GOVERNANCE'
           OR source_policy0->'resolution_order' IS DISTINCT FROM '["ACT-0001","public.v_lf_fuente_operativa","CANONICAL_ID","REGISTERED_ALIAS","CANONICAL_BINDING","SOURCE_ARTIFACT","CONTROLLED_FALLBACK"]'::jsonb
           OR source_policy0#>>'{operational_authority_contract,operational_source}' IS DISTINCT FROM 'public.v_lf_fuente_operativa'
           OR source_policy0#>'{operational_authority_contract,github,authority}' IS DISTINCT FROM 'false'::jsonb
           OR source_policy0#>'{operational_authority_contract,github,requires_supabase_binding}' IS DISTINCT FROM 'true'::jsonb
           OR source_policy0#>'{operational_authority_contract,google_drive,hydrate_for_operational_decision}' IS DISTINCT FROM 'false'::jsonb
           OR source_policy0#>'{operational_authority_contract,google_docs_sheets,hydrate_for_operational_decision}' IS DISTINCT FROM 'false'::jsonb
          THEN reason0:='FACT_MATERIAL_SOURCE_POLICY_DRIFT';EXIT;END IF;
          SELECT to_jsonb(r)-ARRAY['status','lifecycle_state_code','version','notes','created_at','updated_at','created_by_execution_id','updated_by_execution_id']
           INTO STRICT source_registry0 FROM public.lf_operation_registry r WHERE r.operation_code=ctx->>'operation_code';
          IF source_registry0->>'source_model' IS DISTINCT FROM 'SUPABASE_STRUCTURED_OPERATION'
           OR source_registry0->>'operation_family' IS DISTINCT FROM 'HARNESS'
           OR source_registry0->>'operation_domain' IS DISTINCT FROM 'SANDBOX'
           OR source_registry0->>'operation_type' IS DISTINCT FROM 'AUDIT'
           OR source_registry0->>'applies_to_asset_type' IS DISTINCT FROM 'CAPABILITY'
          THEN reason0:='FACT_MATERIAL_SOURCE_FAMILY_UNRESOLVED';EXIT;END IF;
          source_revision0:=private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION');
          source_ref0:=private.lf_operation_revision_material_ref_v1(ctx->>'operation_code',source_revision0.pin_sha256,
            'PINNED',source_revision0.pin_payload->>'source');
          IF source_ref0->>'state' IS DISTINCT FROM 'PRESENT'
           OR source_revision0.pin_sha256 IS DISTINCT FROM o->>'operation_revision_sha256'
           OR source_revision0.pin_sha256 IS DISTINCT FROM b->>'operation_revision_sha256'
           OR source_revision0.pin_sha256 IS DISTINCT FROM public.lf_operation_revision_sha256_v1(ctx->>'operation_code')
          THEN reason0:='FACT_MATERIAL_PINNED_SOURCE_UNRESOLVED';EXIT;END IF;
          IF source_ref0->>'source_kind'='ARCHIVED_EXACT' THEN
           SELECT r.contract INTO STRICT source_material0 FROM private.lf_component_revisions_v1 r
            WHERE r.component_type='OPERATION' AND r.component_code=ctx->>'operation_code'
             AND r.contract_sha256=source_revision0.pin_sha256
             AND r.implementation='{"schema_version":"LF_OPERATION_REVISION_MATERIAL_V1"}'::jsonb
             AND r.revision_sha256=private.lf_component_revision_digest_v1(r.component_type,r.component_code,r.contract,r.implementation);
          ELSIF source_ref0->>'source_kind'='LIVE_EXACT' THEN
           source_material0:=private.lf_operation_revision_material_v1(ctx->>'operation_code');
          ELSE reason0:='FACT_MATERIAL_PINNED_SOURCE_UNRESOLVED';EXIT;END IF;
          IF private.lf_sha256_jsonb_v1(source_material0) IS DISTINCT FROM source_revision0.pin_sha256
           OR source_material0->'registry' IS DISTINCT FROM source_registry0
           OR jsonb_typeof(source_material0->'contracts') IS DISTINCT FROM 'array'
           OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(source_material0->'contracts') c
             WHERE c->>'contract_sha'=effect_identity0->>'contract_sha256'
              AND c->>'status'='ACTIVE_ENFORCEMENT'
              AND private.lf_component_digest_v1(c#>'{allowed,sandbox_construction}')=effect_identity0->>'policy_sha256')
          THEN reason0:='FACT_MATERIAL_PINNED_SOURCE_DRIFT';EXIT;END IF;
          SELECT * INTO STRICT scope_contract0 FROM public.lf_operation_contracts c
           WHERE c.operation_code=ctx->>'operation_code' AND c.contract_sha=effect_identity0->>'contract_sha256'
            AND c.status='ACTIVE_ENFORCEMENT';
          SELECT * INTO STRICT scope_exec0 FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
          -- The source used here is the pinned Supabase registry/contract,
          -- not a GitHub read or an existing visual asset. A different
          -- target family, operation mode, or action cannot use this path.
          source_route0:=jsonb_build_object('policy_version',source_policy_version0,'policy_sha256',source_policy_sha0,
           'source_family',source_registry0->>'source_model','source_ref',source_ref0->>'material_ref',
           'operation_revision_sha256',source_revision0.pin_sha256,'contract_sha256',scope_contract0.contract_sha,
           'resolution_mode','EXACT_PINNED_SUPABASE_READBACK','fallback_used',false,
           'external_hydration_used',false,'visual_support_used',false,'existing_artifact_mode',false);
          value0:=scope_contract0.contract_sha=private.lf_sha256_jsonb_v1(jsonb_build_object('operation_code',scope_contract0.operation_code,
            'contract_code',scope_contract0.contract_code,'contract_path',scope_contract0.contract_path,'allowed',scope_contract0.allowed,
            'blocked',scope_contract0.blocked,'required_before_write',scope_contract0.required_before_write,'required_after_write',scope_contract0.required_after_write))
           AND private.lf_component_digest_v1(scope_contract0.allowed->'sandbox_construction')=effect_identity0->>'policy_sha256'
           AND scope_contract0.allowed->'sandbox_only'='true'::jsonb AND scope_contract0.allowed->'production_allowed'='false'::jsonb
           AND scope_contract0.blocked @> '["BUSINESS_TABLE_EFFECT","CROSS_DOMAIN","REUSE_EXISTING_ROW","DDL"]'::jsonb
           AND effect_plan0->>'target_code'='REGISTER_RUN_LF' AND effect_plan0->>'action'='REGISTER_RUN'
           AND effect_plan0->>'target_relation'='lf_sandbox_runs' AND effect_plan0->'limit'='1'::jsonb
           AND scope_contract0.allowed#>>'{sandbox_construction,targets,0,actions,REGISTER_RUN,mutation_kind}'='INSERT_NEW'
           AND effect_plan0->>'scope'='SANDBOX_ONLY' AND effect_plan0->>'cost_policy'='ZERO_COST_ONLY'
           AND EXISTS(SELECT 1 FROM private.lf_evidence_resolver_registry_v1 er WHERE er.active
             AND er.resolver_id=d->>'resolver_id' AND er.provider='SUPABASE'
             AND er.verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST' AND er.trust_level='TRUSTED_PROVIDER_BOUND');
          IF kv.key='source_repository_binding_valid' THEN
           -- The repository identifies technical implementation only. No
           -- external contents are consumed by this SQL source resolution.
           value0:=value0 AND source_registry0->>'source_repo'=scope_exec0.manifest->>'caller_repository'
            AND source_registry0->>'source_repo'=pr.decision_material#>>'{transport,authenticated_caller,repository}'
            AND jsonb_typeof(source_registry0->'source_paths')='array'
            AND jsonb_array_length(source_registry0->'source_paths')>0;
          END IF;
         WHEN 'sql_same_row_mutation_statement_valid' THEN
          apply_oid0:=to_regprocedure('private.lf_sandbox_construction_apply_v2(text,uuid,jsonb,jsonb,text,bigint,text)');
          apply_def0:=lower(pg_get_functiondef(apply_oid0));
          value0:=p_event='COMPLETE' AND apply_oid0 IS NOT NULL
           AND position('reservation:=public.fn_lf_operation_reserve_effect_v1(' in apply_def0)>0
           AND position('result:=private.lf_sandbox_run_record_v2(' in apply_def0)>position('reservation:=public.fn_lf_operation_reserve_effect_v1(' in apply_def0)
           AND position('completion:=public.fn_lf_operation_mark_effect_succeeded_v1(' in apply_def0)>position('result:=private.lf_sandbox_run_record_v2(' in apply_def0)
           AND EXISTS(SELECT 1 FROM public.lf_operation_effect_guard g WHERE g.execution_id=p_execution_id
            AND g.effect_scope=effect_identity0->>'effect_scope' AND g.state='SUCCEEDED' AND g.receipt=terminal0)
           AND terminal0->'affected_rows'='1'::jsonb AND terminal0->>'row_sha256'=private.lf_component_digest_v1(row0);
        END CASE;
        IF value0 IS DISTINCT FROM true THEN reason0:='FACT_MATERIAL_EFFECT_IDENTITY_UNVERIFIED';EXIT;END IF;
        vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',value0));
        source_refs0:=source_refs0||jsonb_build_object(kv.key,source_refs0->'operation_effect_mode_contract_valid'
         ||CASE WHEN kv.key IN ('shared_write_version_or_lock_valid','real_deadline_under_lock_verified')
          THEN jsonb_build_object('lock_readback_sha256',private.lf_sha256_jsonb_v1(lock_proof0))
          WHEN kv.key IN ('source_authority_supabase','source_canonical_resolution_valid','source_family_classified','source_fallback_controlled','source_repository_binding_valid','source_visual_support_valid','source_existing_artifact_valid')
          THEN jsonb_build_object('source_resolution_readback',source_route0)
          WHEN kv.key='authorized_executor_and_resume_bound'
          THEN jsonb_build_object('authenticated_continuity_readback',continuity_proof0) ELSE '{}'::jsonb END);
       ELSIF kv.key IN ('sql_effect_cardinality_verified','row_effect_readback_valid') THEN
        -- These facts are due only after the writer. The effect-mode branch
        -- has already authenticated ENTER and re-read the SUCCEEDED guard,
        -- exact sandbox row and VERIFIED Ledger; reuse those local values.
        resolver_oid0:=to_regprocedure('private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)');
        IF p_event<>'COMPLETE' OR o->>'effect_scope'<>'EFFECT'
         OR vals#>'{operation_effect_mode_contract_valid,value}' IS DISTINCT FROM 'true'::jsonb
         OR jsonb_typeof(terminal0) IS DISTINCT FROM 'object'
         OR jsonb_typeof(row0) IS DISTINCT FROM 'object'
         OR jsonb_typeof(terminal_ledger0) IS DISTINCT FROM 'object'
         OR jsonb_typeof(source_refs0#>'{operation_effect_mode_contract_valid,terminal_ledger}') IS DISTINCT FROM 'object'
         OR kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_prepare_fact_material_candidate_v1#resolved/'||kv.key
         OR resolver_oid0 IS NULL OR d#>>ARRAY['fact_resolver_definition_sha256',kv.key] IS DISTINCT FROM
          encode(sha256(convert_to(pg_get_functiondef(resolver_oid0),'UTF8')),'hex')
        THEN reason0:='FACT_MATERIAL_EFFECT_IDENTITY_UNVERIFIED';EXIT;END IF;
        IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
        THEN reason0:='FACT_MATERIAL_TYPE_UNSUPPORTED';EXIT;END IF;
        value0:=CASE kv.key
         WHEN 'sql_effect_cardinality_verified' THEN terminal0->'affected_rows'=effect_identity0#>'{plan,limit}'
           AND terminal0->'affected_rows'='1'::jsonb
         WHEN 'row_effect_readback_valid' THEN (row0 @> (terminal0->'row_equals'))
           AND private.lf_component_digest_v1(row0)=terminal0->>'row_sha256' END;
        IF value0 IS DISTINCT FROM true THEN reason0:='FACT_MATERIAL_EFFECT_IDENTITY_UNVERIFIED';EXIT;END IF;
        vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',value0));
        source_refs0:=source_refs0||jsonb_build_object(kv.key,source_refs0->'operation_effect_mode_contract_valid');
       ELSIF kv.key='contract_version_compatibility_valid' THEN
        resolver_oid0:=to_regprocedure('private.lf_harness_contract_version_transition_v1(jsonb,jsonb,jsonb)');
        IF kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_contract_version_transition_v1#resolved/'||kv.key
         OR resolver_oid0 IS NULL OR d#>>ARRAY['fact_resolver_definition_sha256',kv.key] IS DISTINCT FROM
           encode(sha256(convert_to(pg_get_functiondef(resolver_oid0),'UTF8')),'hex')
        THEN reason0:='FACT_MATERIAL_VERSION_RESOLVER_UNVERIFIED';EXIT;END IF;
        SELECT count(*),jsonb_agg(to_jsonb(x))->0 INTO n,contract0 FROM public.lf_operation_contracts x
         WHERE x.operation_code=ctx->>'operation_code' AND x.contract_code=ctx#>>'{harness,lifecycle_contract_code}'
          AND x.contract_sha=b->>'operation_contract_sha256' AND x.status='ACTIVE';
        IF n<>1 THEN reason0:='FACT_MATERIAL_VERSION_CURRENT_UNRESOLVED';EXIT;END IF;
        SELECT count(*),jsonb_agg(to_jsonb(x))->0 INTO n,prior_contract0 FROM public.lf_operation_contracts x
         WHERE x.operation_code=ctx->>'operation_code' AND x.contract_code=contract0#>>'{allowed,lifecycle,predecessor,contract_code}'
          AND x.status='SUPERSEDED';
        IF n<>1 THEN reason0:='FACT_MATERIAL_VERSION_PREDECESSOR_UNRESOLVED';EXIT;END IF;
        continuity0:=public.lf_execution_continuation_decide_v1(p_execution_id);
        IF continuity0->>'execution_id' IS DISTINCT FROM p_execution_id THEN reason0:='FACT_MATERIAL_VERSION_CONTINUATION_UNVERIFIED';EXIT;END IF;
        value0:=private.lf_harness_contract_version_transition_v1(prior_contract0,contract0,continuity0);
        IF value0 IS NULL THEN reason0:='FACT_MATERIAL_VERSION_VALUE_UNDETERMINED';EXIT;END IF;
        IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
        THEN reason0:='FACT_MATERIAL_TYPE_UNSUPPORTED';EXIT;END IF;
        vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',value0));
        source_refs0:=source_refs0||jsonb_build_object(kv.key,jsonb_build_object(
          'predecessor_contract_sha256',prior_contract0->>'contract_sha','current_contract_sha256',contract0->>'contract_sha',
          'continuation_sha256',private.lf_sha256_jsonb_v1(continuity0)));
       ELSIF kv.key IN ('contract_required_output_valid','contract_canonical_vocabulary_and_binding_valid',
                            'contract_structured_output_quality_separated') THEN
        -- Resolve post-production facts from a distinct, earlier calculation.
        -- The declaration names the predecessor action, never an occurrence ID.
        source_action0:=d->>'source_action';
        IF source_action0 IS NULL OR source_action0=p_event OR NOT EXISTS(
          SELECT 1 FROM private.lf_harness_event_map_v1 x WHERE x.harness_event=source_action0)
        THEN reason0:='FACT_MATERIAL_PREDECESSOR_ACTION_UNDECLARED';EXIT;END IF;
        SELECT count(*),min(x.receipt_sha256) INTO source_count0,source_sha0
         FROM private.lf_execution_transition_receipts_v1 x
         WHERE x.execution_id=p_execution_id AND x.step_id=p_step_id AND x.event=source_action0
          AND x.seq<pr.seq AND x.decision_material#>>'{occurrence_binding,phase}'='REUSED'
          AND x.normative_status IN ('CALCULATED_COMPLIANT','VIOLATION')
          AND x.occurrence->>'operation_revision_sha256'=b->>'operation_revision_sha256'
          AND x.occurrence->>'step_contract_sha256'=b->>'step_contract_sha256';
        IF source_count0<>1 THEN reason0:='FACT_MATERIAL_PREDECESSOR_UNRESOLVED';EXIT;END IF;
        SELECT x.* INTO STRICT source0 FROM private.lf_execution_transition_receipts_v1 x
         WHERE x.execution_id=p_execution_id AND x.step_id=p_step_id AND x.event=source_action0 AND x.receipt_sha256=source_sha0;
        boundary0:=private.lf_harness_contract_boundary_readback_v1(p_execution_id,p_step_id,source_action0,source_sha0);
        IF boundary0 IS NULL THEN reason0:='FACT_MATERIAL_PREDECESSOR_READBACK_UNVERIFIED';EXIT;END IF;
        proof0:=source0.decision_material#>'{normative_direct,producer_binding_receipts,0}';
        IF kv.key='contract_required_output_valid' THEN
         resolver_oid0:=to_regprocedure('private.lf_harness_required_output_v1(jsonb,jsonb)');
         IF kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_required_output_v1#resolved/'||kv.key
           OR resolver_oid0 IS NULL OR d#>>ARRAY['fact_resolver_definition_sha256',kv.key] IS DISTINCT FROM
             encode(sha256(convert_to(pg_get_functiondef(resolver_oid0),'UTF8')),'hex')
         THEN reason0:='FACT_MATERIAL_POST_OUTPUT_RESOLVER_UNVERIFIED';EXIT;END IF;
         ledger_parts0:=regexp_match(proof0->>'ledger_ref','^supabase://private/lf_evidence_ledger_v1/([0-9a-f-]{36})#([0-9a-f]{64})$');
         IF ledger_parts0 IS NULL THEN reason0:='FACT_MATERIAL_PREDECESSOR_LEDGER_UNRESOLVED';EXIT;END IF;
         SELECT x.receipt_payload->'normative_fact_material' INTO ledger0 FROM private.lf_evidence_ledger_v1 x
          WHERE x.receipt_id=ledger_parts0[1]::uuid AND x.receipt_sha256=ledger_parts0[2]
           AND x.execution_id=p_execution_id AND x.subject_sha256=proof0->>'subject_sha256';
         IF NOT FOUND THEN reason0:='FACT_MATERIAL_PREDECESSOR_LEDGER_UNRESOLVED';EXIT;END IF;
         SELECT count(*),jsonb_agg(sc.output_payload)->0 INTO n,out_decl0 FROM public.lf_operation_step_contracts sc
          WHERE sc.operation_code=ctx->>'operation_code' AND sc.step_id=p_step_id
           AND sc.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO');
         IF n<>1 THEN reason0:='FACT_MATERIAL_POST_OUTPUT_CONTRACT_UNRESOLVED';EXIT;END IF;
         value0:=private.lf_harness_required_output_v1(out_decl0,
          jsonb_build_object('normative_fact_material',ledger0,'effect_authority',source0.decision_material->'effect_authority'));
        ELSE
         resolver_oid0:=to_regprocedure('private.lf_harness_contract_boundary_readback_v1(text,text,text,text)');
         IF kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_contract_boundary_readback_v1#resolved/'||kv.key
           OR resolver_oid0 IS NULL OR d#>>ARRAY['fact_resolver_definition_sha256',kv.key] IS DISTINCT FROM
             encode(sha256(convert_to(pg_get_functiondef(resolver_oid0),'UTF8')),'hex')
         THEN reason0:='FACT_MATERIAL_POST_BOUNDARY_RESOLVER_UNVERIFIED';EXIT;END IF;
         value0:=CASE kv.key WHEN 'contract_canonical_vocabulary_and_binding_valid'
           THEN (boundary0->>'event_and_consumer_bound')::boolean
           ELSE (boundary0->>'separate_calculation_observed')::boolean END;
        END IF;
        IF value0 IS NULL THEN reason0:='FACT_MATERIAL_POST_VALUE_UNDETERMINED';EXIT;END IF;
        IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
        THEN reason0:='FACT_MATERIAL_TYPE_UNSUPPORTED';EXIT;END IF;
        vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',value0));
        source_refs0:=source_refs0||jsonb_build_object(kv.key,jsonb_build_object(
           'transition_receipt_sha256',source_sha0,'ledger_ref',proof0->>'ledger_ref','source_action',source_action0));
       ELSIF rb->'resolved'->kv.key IS NULL OR rb->'resolved'->kv.key='null'::jsonb THEN
        reason0:='FACT_MATERIAL_VALUE_UNDETERMINED';EXIT;
       ELSIF kv.value#>>'{}' IS DISTINCT FROM 'supabase://public/lf_execution_facts_v1#resolved/'||kv.key
        OR (d#>ARRAY['fact_resolver_definition_sha256',kv.key] IS NOT NULL
         AND d#>>ARRAY['fact_resolver_definition_sha256',kv.key] IS DISTINCT FROM b->>'producer_definition_sha256')
       THEN reason0:='FACT_MATERIAL_MAPPING_INVALID';EXIT;
       ELSIF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key
        AND ((h.tipo_dato='boolean' AND jsonb_typeof(rb->'resolved'->kv.key)='boolean')
          OR (h.tipo_dato='text' AND jsonb_typeof(rb->'resolved'->kv.key)='string'
           AND nullif(btrim(rb->'resolved'->>kv.key),'') IS NOT NULL))) THEN
        -- Native catalog types only. No coercion or manufactured provider.
        reason0:='FACT_MATERIAL_TYPE_UNSUPPORTED';EXIT;
       ELSE vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',rb->'resolved'->kv.key));
       END IF;
      END LOOP;
     END IF;
    END IF;
   END IF;
  END IF;
 END IF;
 IF reason0 IS NOT NULL THEN
  RETURN jsonb_build_object('state','UNDETERMINED','reason',reason0,'material',NULL,
   'persisted',false,'provider_readback_verified',false,'fact_authority_verified',false,'effect_authority',false);
 END IF;
 m:=jsonb_build_object('occurrence',o,'resolver_id',d->>'resolver_id','output_code',p_output_code,
   'producer_revision',b->>'operation_revision_sha256','producer_digest',b->>'producer_definition_sha256','facts',vals);
 IF source_refs0<>'{}'::jsonb THEN m:=m||jsonb_build_object('source_receipts',source_refs0);END IF;
 RETURN jsonb_build_object('state','MATERIAL_PREPARED','material',m,'subject_sha256',private.lf_sha256_jsonb_v1(m),
   'producer_readback_sha256',private.lf_sha256_jsonb_v1(rb),'prepared_receipt_sha256',p_prepared_sha,
   'persisted',false,'provider_readback_verified',false,'fact_authority_verified',false,'effect_authority',false);
END $prep$;

CREATE OR REPLACE FUNCTION private.lf_sandbox_construction_apply_v2(
  p_execution_id text,p_dispatch_receipt_id uuid,p_request jsonb,p_payload jsonb,
  p_lease_owner text,p_lease_fence bigint,p_actor_execution_id text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $apply$
DECLARE
  identity jsonb; plan jsonb; writer_hash text;
  effect_scope text; request_hash text; dispatch_key text; reservation jsonb;
  rows_read jsonb; observed jsonb; result jsonb; receipt jsonb; completion jsonb;
  row_key uuid;
  auth0 private.lf_execution_transition_receipts_v1%ROWTYPE;
  dispatch0 private.lf_orchestrator_dispatch_receipts_v1%ROWTYPE;
  ledger_dispatch0 private.lf_orchestrator_dispatch_receipts_v1%ROWTYPE;
  ledger_guard0 jsonb; ledger0 jsonb; resolver0 text; subject0 text; subject_sha0 text;
  current_rule_digest0 text;
BEGIN
  identity:=private.lf_sandbox_effect_identity_v2(p_execution_id,p_dispatch_receipt_id,p_request,p_payload,p_lease_owner,p_lease_fence,p_actor_execution_id);
  plan:=identity->'plan';
  writer_hash:=identity->>'writer_sha256';
  effect_scope:=identity->>'effect_scope';
  request_hash:=identity->>'request_sha256';
  dispatch_key:=identity->>'dispatch_key';
  row_key:=(identity->>'row_key')::uuid;
  -- Installation-only hold. The agreed typed effect identity is produced above.
  -- A later governed revision must connect the real carrier/ledger authority
  -- here, in this transaction. Neither an OIDC envelope digest nor a computed
  -- normative status is authority. Do not remove this hold before that link.
  SELECT plataforma.nucleo_hash_paquete_v1(v.regla,v.version) INTO current_rule_digest0
   FROM plataforma.nucleo_regla_versiones v WHERE v.regla='VERSIONED_CONTRACT_BOUNDARY'
    AND v.version=4 AND v.estado='PUBLICADA' AND v.vigente_hasta IS NULL
    AND v.ficha#>>'{aplicabilidad,binding_state}'='BOUND';
  BEGIN
   SELECT r.* INTO STRICT auth0 FROM private.lf_execution_transition_receipts_v1 r
   WHERE r.execution_id=p_execution_id AND r.event='ENTER' AND r.decision='ALLOW'
    AND r.normative_status='CALCULATED_COMPLIANT'
    AND r.receipt_sha256=private.lf_sha256_jsonb_v1(r.decision_material)
    AND r.decision_material->'occurrence'=r.occurrence
    AND r.decision_material->'effect_authority'='true'::jsonb
    AND r.decision_material#>'{transport,execution_context_bound}'='true'::jsonb
    AND r.decision_material#>>'{occurrence_binding,phase}'='REUSED'
    AND r.decision_material->'sandbox_effect_identity'=identity
    AND r.decision_material->>'sandbox_effect_rule_digest'=current_rule_digest0
    AND r.decision_material#>>'{transport,sandbox_effect_identity_sha256}'=private.lf_sha256_jsonb_v1(identity);
  EXCEPTION WHEN no_data_found OR too_many_rows THEN
   RAISE EXCEPTION 'SANDBOX_PRE_RESERVATION_AUTHORITY_NOT_CONNECTED';
  END;
  IF NOT EXISTS(SELECT 1 FROM public.lf_operation_contracts c
    WHERE c.operation_code=identity->>'operation_code' AND c.contract_sha=identity->>'contract_sha256'
     AND c.status='ACTIVE_ENFORCEMENT' AND c.allowed->>'effect_class'='SANDBOX_SCOPED_WRITE'
     AND c.allowed->'sandbox_only'='true'::jsonb AND c.allowed->'production_allowed'='false'::jsonb
     AND c.allowed->'runtime_effect_enabled'='true'::jsonb)
    OR coalesce(auth0.decision_material#>>'{transport,authenticated_caller,workflow_sha}','') !~ '^[0-9a-f]{40}$'
    THEN RAISE EXCEPTION 'SANDBOX_PRE_RESERVATION_AUTHORITY_NOT_CONNECTED'; END IF;
  -- The Ledger actor must be separately admitted in the same orchestration.
  SELECT * INTO STRICT dispatch0 FROM private.lf_orchestrator_dispatch_receipts_v1
   WHERE receipt_id=p_dispatch_receipt_id AND consumer_execution_id=p_execution_id;
  SELECT * INTO STRICT ledger_dispatch0 FROM private.lf_orchestrator_dispatch_receipts_v1
   WHERE orchestrator_execution_id=dispatch0.orchestrator_execution_id AND plan_digest=dispatch0.plan_digest
    AND capability_code='EVIDENCE_LEDGER';
  ledger_guard0:=public.fn_lf_capability_orchestrator_entry_guard_v1(
   ledger_dispatch0.consumer_execution_id,'EVIDENCE_LEDGER',ledger_dispatch0.plan_digest,ledger_dispatch0.receipt_id);
  IF ledger_guard0->'ready' IS DISTINCT FROM 'true'::jsonb
   OR ledger_guard0->>'decision' IS DISTINCT FROM 'ORCHESTRATOR_ENTRY_ACCEPTED'
   THEN RAISE EXCEPTION 'SANDBOX_PRE_RESERVATION_AUTHORITY_NOT_CONNECTED'; END IF;
  SELECT resolver_id INTO STRICT resolver0 FROM private.lf_evidence_resolver_registry_v1
   WHERE active AND provider='SUPABASE' AND trust_level='TRUSTED_PROVIDER_BOUND'
    AND verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST';
  reservation:=public.fn_lf_operation_reserve_effect_v1(p_execution_id,p_lease_owner,p_lease_fence,effect_scope,request_hash,dispatch_key,p_actor_execution_id);
  SELECT coalesce(jsonb_agg(to_jsonb(t)),'[]'::jsonb) INTO rows_read
    FROM public.lf_sandbox_runs t WHERE t.run_id=row_key AND to_jsonb(t) @> (plan->'row_equals');
  IF reservation->>'result'='REPLAY_SUCCEEDED_EFFECT' THEN
    receipt:=reservation->'receipt';
    IF jsonb_array_length(rows_read)<>1 OR private.lf_component_digest_v1(rows_read->0) IS DISTINCT FROM receipt->>'row_sha256' THEN
      RAISE EXCEPTION 'SANDBOX_REPLAY_READBACK_DRIFT';
    END IF;
    observed:=rows_read->0;
  ELSE
  IF reservation->'dispatch_permitted' IS DISTINCT FROM 'true'::jsonb
    OR reservation->>'result' IS DISTINCT FROM 'EFFECT_RESERVED_NEW'
    OR reservation->>'execution_id' IS DISTINCT FROM p_execution_id
    OR reservation->>'effect_scope' IS DISTINCT FROM identity->>'effect_scope'
    OR reservation->>'dispatch_key' IS DISTINCT FROM identity->>'dispatch_key'
    OR reservation->>'effect_request_sha256' IS DISTINCT FROM identity->>'request_sha256'
    OR NOT EXISTS(SELECT 1 FROM public.lf_operation_effect_guard g
      WHERE g.execution_id=p_execution_id AND g.effect_scope=identity->>'effect_scope'
       AND g.effect_request_sha256=identity->>'request_sha256' AND g.dispatch_key=identity->>'dispatch_key'
       AND g.state='RESERVED' AND g.created_by_execution_id=p_actor_execution_id AND g.receipt IS NULL)
    THEN RAISE EXCEPTION 'SANDBOX_EFFECT_NOT_RESERVED'; END IF;
  IF jsonb_array_length(rows_read)<>0 THEN RAISE EXCEPTION 'SANDBOX_INSERT_TARGET_ALREADY_EXISTS'; END IF;
  result:=private.lf_sandbox_run_record_v2(p_execution_id,plan,p_payload);
  SELECT coalesce(jsonb_agg(to_jsonb(t)),'[]'::jsonb) INTO rows_read
    FROM public.lf_sandbox_runs t WHERE t.run_id=row_key AND to_jsonb(t) @> (plan->'row_equals');
  observed:=rows_read->0;
  IF jsonb_array_length(rows_read)<>1 OR (observed @> p_payload) IS NOT TRUE
     OR result->'affected_rows' IS DISTINCT FROM '1'::jsonb
     OR result->>'row_sha256' IS DISTINCT FROM private.lf_component_digest_v1(observed) THEN
    RAISE EXCEPTION 'SANDBOX_EFFECT_READBACK_MISMATCH';
  END IF;
  receipt:=jsonb_build_object('schema_version','LF_SANDBOX_EFFECT_RECEIPT_V2','execution_id',p_execution_id,
    'dispatch_receipt_id',p_dispatch_receipt_id,'operation_code',identity->>'operation_code','domain_code',plan->>'domain_code',
    'scope','SANDBOX_ONLY','effect_scope',effect_scope,'request_sha256',request_hash,'manifest_sha256',plan->>'manifest_sha256',
    'contract_sha256',plan->>'contract_sha256','policy_sha256',plan->>'policy_sha256','writer_sha256',writer_hash,
    'target_schema',plan->>'target_schema','target_relation',plan->>'target_relation','row_equals',plan->'row_equals',
    'row_sha256',private.lf_component_digest_v1(observed),'affected_rows',1,'production_effect_authorized',false);
  completion:=public.fn_lf_operation_mark_effect_succeeded_v1(p_execution_id,p_lease_owner,p_lease_fence,effect_scope,receipt,p_actor_execution_id);
  IF completion->>'result' IS DISTINCT FROM 'EFFECT_SUCCESS_PERSISTED' THEN RAISE EXCEPTION 'SANDBOX_EFFECT_CONFIRMATION_FAILED'; END IF;
  END IF;
  IF NOT EXISTS(SELECT 1 FROM public.lf_operation_effect_guard g WHERE g.execution_id=p_execution_id
   AND g.effect_scope=identity->>'effect_scope' AND g.effect_request_sha256=request_hash
   AND g.dispatch_key=identity->>'dispatch_key' AND g.state='SUCCEEDED' AND g.receipt=receipt)
   OR private.lf_component_digest_v1(observed) IS DISTINCT FROM receipt->>'row_sha256'
   THEN RAISE EXCEPTION 'SANDBOX_EFFECT_READBACK_MISMATCH'; END IF;
  subject0:='supabase://public/lf_operation_effect_guard/'||p_execution_id||'/'||effect_scope;
  subject_sha0:=private.lf_sha256_jsonb_v1(receipt);
  ledger0:=public.fn_lf_evidence_ledger_anchor_v1(p_execution_id,'SANDBOX_CONSTRUCTION',
   'SANDBOX_SCOPED_WRITE','LF_SANDBOX_EFFECT_RECEIPT_V2','EFFECT_RECEIPT',subject0,subject_sha0,
   auth0.decision_material#>>'{transport,authenticated_caller,workflow_sha}',
   auth0.decision_material#>>'{transport,authority_receipt_ref}',resolver0,'SUPABASE',subject0,
   'SUPABASE_SQL_READBACK_PLUS_DB_DIGEST','VERIFIED',
   jsonb_build_object('provider_readback_verified',true,'digest_recomputed',true,
    'sandbox_row_sha256',receipt->>'row_sha256','terminal_receipt_sha256',subject_sha0),
   jsonb_build_object('terminal_receipt',receipt,'authorization_receipt_sha256',auth0.receipt_sha256,
    'production_effect_authorized',false),ledger_dispatch0.consumer_execution_id);
  IF ledger0->>'verification_state' IS DISTINCT FROM 'VERIFIED'
   OR NOT EXISTS(SELECT 1 FROM private.lf_evidence_ledger_v1 l
    WHERE l.receipt_id::text=ledger0->>'receipt_id' AND l.receipt_sha256=ledger0->>'receipt_sha256'
     AND l.execution_id=p_execution_id AND l.subject_sha256=subject_sha0
     AND l.verification_state='VERIFIED' AND l.receipt_payload->'terminal_receipt'=receipt)
   THEN RAISE EXCEPTION 'SANDBOX_EFFECT_CONFIRMATION_FAILED'; END IF;
  RETURN jsonb_build_object('state',CASE WHEN reservation->>'result'='REPLAY_SUCCEEDED_EFFECT'
    THEN 'REPLAY_SUCCEEDED_EFFECT' ELSE 'EFFECT_SUCCEEDED' END,'receipt',receipt,'ledger',ledger0);
END $apply$;

-- Provider administration is distinct from application principals.
-- Retain service_role's existing privileges and require the governed path.
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON public.lf_sandbox_runs FROM anon, authenticated, PUBLIC;
REVOKE ALL ON FUNCTION private.lf_sandbox_construction_apply_v2(text,uuid,jsonb,jsonb,text,bigint,text) FROM anon, authenticated, PUBLIC;
REVOKE ALL ON FUNCTION private.lf_sandbox_run_record_v2(text,jsonb,jsonb) FROM anon, authenticated, PUBLIC;


-- D04 declarative successor. Build from the exact current package and its
-- declared semantic timing. This does not certify a producer or a writer.
-- BEGIN SHARED CONTEXT GENERALIZATION
-- Same-execution context only: operation identity comes from the persisted
-- execution, not a caller-supplied operation, and the registered scope must
-- be enabled. No reuse grant, provider attestation or effect authority.
DO $shared_context_preimage$
BEGIN
 IF to_regprocedure('private.lf_harness_context_target_v1(text,text)') IS NULL
 OR to_regprocedure('private.lf_harness_context_sources_v1(text,integer,integer)') IS NULL
 OR to_regprocedure('public.lf_harness_context_index_v1(text,text)') IS NULL
 OR to_regprocedure('public.lf_harness_context_read_v1(text,text,text[],text[])') IS NULL
 THEN RAISE EXCEPTION 'HARNESS_CONTEXT_PREFLIGHT_DEPENDENCY_MISSING';END IF;
END $shared_context_preimage$;
CREATE OR REPLACE FUNCTION private.lf_harness_context_target_v1(p_execution_id text, p_for_step_id text)
RETURNS TABLE (ok boolean, code text, normalization_version integer, dependency_version integer, for_order integer)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE v_exec public.lf_operation_execution%ROWTYPE; v_scope private.lf_harness_shadow_scope_v1%ROWTYPE; v_order integer; v_clean text;
BEGIN
 SELECT * INTO v_exec FROM public.lf_operation_execution WHERE execution_id = p_execution_id;
 IF NOT FOUND THEN RETURN QUERY SELECT false, 'EXECUTION_NOT_FOUND', NULL::integer, NULL::integer, NULL::integer; RETURN; END IF;
 IF v_exec.status <> 'IN_PROGRESS' THEN RETURN QUERY SELECT false, 'EXECUTION_NOT_IN_PROGRESS', NULL::integer, NULL::integer, NULL::integer; RETURN; END IF;
 SELECT * INTO v_scope FROM private.lf_harness_shadow_scope_v1 WHERE operation_code = v_exec.operation_code;
 IF NOT FOUND THEN RETURN QUERY SELECT false, 'HARNESS_SCOPE_MISSING', NULL::integer, NULL::integer, NULL::integer; RETURN; END IF;
 IF v_scope.enabled IS DISTINCT FROM true THEN
  RETURN QUERY SELECT false, 'HARNESS_SCOPE_DISABLED', NULL::integer, NULL::integer, NULL::integer; RETURN;
 END IF;
 IF v_scope.normalization_version IS NULL OR v_scope.normalization_version<=0
  OR v_scope.dependency_version IS NULL OR v_scope.dependency_version<=0
  OR NOT EXISTS (SELECT 1 FROM private.lf_harness_normalization_keys_v1 k WHERE k.normalization_version=v_scope.normalization_version)
 THEN RETURN QUERY SELECT false, 'HARNESS_SCOPE_CONFIG_INVALID', NULL::integer, NULL::integer, NULL::integer; RETURN; END IF;
 SELECT CASE WHEN count(*)=1 THEN min(s.execution_order) END INTO v_order FROM public.lf_operation_steps s
  WHERE s.operation_code = v_exec.operation_code AND s.step_id = p_for_step_id AND s.active IS TRUE AND s.execution_order IS NOT NULL
   AND (SELECT count(*) FROM public.lf_operation_step_contracts c
    WHERE c.operation_code=s.operation_code AND c.step_id=s.step_id
     AND c.step_order=s.step_order AND c.execution_order=s.execution_order
     AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO'))=1;
 IF v_order IS NULL THEN RETURN QUERY SELECT false, 'STEP_NOT_ACTIVE', NULL::integer, NULL::integer, NULL::integer; RETURN; END IF;
 IF (SELECT count(*) FROM public.lf_operation_step_judge_bindings b
   WHERE b.operation_code=v_exec.operation_code AND b.step_id=p_for_step_id AND b.status='ACTIVE_ENFORCEMENT')>1
 THEN RETURN QUERY SELECT false, 'HARNESS_STEP_JUDGE_AMBIGUOUS', NULL::integer, NULL::integer, NULL::integer; RETURN; END IF;
 SELECT b.clean_result_value INTO v_clean FROM public.lf_operation_step_judge_bindings b
  WHERE b.operation_code = v_exec.operation_code AND b.step_id = p_for_step_id AND b.status = 'ACTIVE_ENFORCEMENT';
 IF EXISTS (SELECT 1 FROM public.lf_operation_execution_steps r WHERE r.execution_id = p_execution_id AND r.step_id = p_for_step_id AND r.status = v_clean) THEN
  RETURN QUERY SELECT false, 'STEP_ALREADY_CLEAN', NULL::integer, NULL::integer, NULL::integer; RETURN; END IF;
 RETURN QUERY SELECT true, 'OK', v_scope.normalization_version, v_scope.dependency_version, v_order;
END $fn$;

-- Earlier clean steps of the same execution and current step contract; preserve evidence normalization.
CREATE OR REPLACE FUNCTION private.lf_harness_context_sources_v1(p_execution_id text, p_for_order integer, p_norm integer)
RETURNS TABLE (step_id text, execution_order integer, content jsonb, artifact_sha256 text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
 SELECT st.step_id, st.execution_order,
  r.evidence_payload - coalesce((SELECT array_agg(k.key_name) FROM private.lf_harness_normalization_keys_v1 k
    WHERE k.normalization_version = p_norm AND k.reason IN ('JUDGE_ENVELOPE','RECORDER_ENVELOPE')), ARRAY[]::text[]),
  private.lf_canonical_sha256_v1(private.lf_harness_artifact_v1(r.evidence_payload, p_execution_id, p_norm))
 FROM public.lf_operation_steps st
 JOIN public.lf_operation_execution e ON e.execution_id = p_execution_id AND e.operation_code = st.operation_code
 JOIN public.lf_operation_step_judge_bindings b ON b.operation_code = st.operation_code AND b.step_id = st.step_id AND b.status = 'ACTIVE_ENFORCEMENT'
 JOIN LATERAL (SELECT x.* FROM public.lf_operation_execution_steps x WHERE x.execution_id = p_execution_id AND x.step_id = st.step_id
   AND x.step_order=st.step_order ORDER BY x.observed_at DESC NULLS LAST LIMIT 1) r ON r.status = b.clean_result_value
 WHERE st.active IS TRUE AND st.execution_order IS NOT NULL AND st.execution_order < p_for_order
  AND b.step_order=st.step_order AND jsonb_typeof(r.evidence_payload)='object'
  AND (SELECT count(*) FROM public.lf_operation_step_contracts c WHERE c.operation_code=st.operation_code
   AND c.step_id=st.step_id AND c.step_order=st.step_order AND c.execution_order=st.execution_order
   AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO'))=1
  AND (SELECT count(*) FROM public.lf_operation_step_judge_bindings j WHERE j.operation_code=st.operation_code
   AND j.step_id=st.step_id AND j.status='ACTIVE_ENFORCEMENT')=1
$fn$;

-- 2. Index first.
CREATE OR REPLACE FUNCTION public.lf_harness_context_index_v1(p_execution_id text, p_for_step_id text) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE t record;
BEGIN
 SELECT * INTO t FROM private.lf_harness_context_target_v1(p_execution_id, p_for_step_id);
 IF NOT t.ok THEN RETURN jsonb_build_object('schema_version','LF_HARNESS_CONTEXT_INDEX_V1','status','BLOCKED','code',t.code); END IF;
 RETURN jsonb_build_object('schema_version','LF_HARNESS_CONTEXT_INDEX_V1','status','OK','execution_id',p_execution_id,'for_step_id',p_for_step_id,
  'entries',coalesce((SELECT jsonb_agg(jsonb_build_object('step_id',s.step_id,'execution_order',s.execution_order,
     'artifact_sha256',s.artifact_sha256,'bytes',octet_length(s.content::text),
     'keys',(SELECT coalesce(jsonb_agg(jsonb_build_object('key',k.key,'type',jsonb_typeof(k.value),'bytes',octet_length(k.value::text)) ORDER BY k.key),'[]'::jsonb)
             FROM jsonb_each(s.content) k)) ORDER BY s.execution_order)
    FROM private.lf_harness_context_sources_v1(p_execution_id, t.for_order, t.normalization_version) s),'[]'::jsonb),
  -- Declared inputs of this step (dependency table): a starting point, never a limit on what may be read.
  'suggested_reads',coalesce((SELECT jsonb_agg(DISTINCT e.depends_on_step_id) FROM private.lf_harness_step_edges_v1 e
    WHERE e.operation_code = (SELECT x.operation_code FROM public.lf_operation_execution x WHERE x.execution_id=p_execution_id) AND e.dependency_version = t.dependency_version AND e.step_id = p_for_step_id
      AND e.input_kind = 'STEP'),'[]'::jsonb),
  'all_prior_declared',EXISTS (SELECT 1 FROM private.lf_harness_step_edges_v1 e WHERE e.operation_code = (SELECT x.operation_code FROM public.lf_operation_execution x WHERE x.execution_id=p_execution_id)
      AND e.dependency_version = t.dependency_version AND e.step_id = p_for_step_id AND e.input_kind = 'ALL_PRIOR'),
  'reads_logged',(SELECT coalesce(jsonb_agg(DISTINCT r.source_step_id),'[]'::jsonb) FROM private.lf_harness_context_reads_v1 r
    WHERE r.execution_id = p_execution_id AND r.for_step_id = p_for_step_id));
END $fn$;

-- 3. On-demand read, logged in the same call.
CREATE OR REPLACE FUNCTION public.lf_harness_context_read_v1(p_execution_id text, p_for_step_id text, p_source_step_ids text[], p_keys text[] DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE t record; v_out jsonb := '[]'::jsonb; s record; v_content jsonb; v_missing text[];
BEGIN
 SELECT * INTO t FROM private.lf_harness_context_target_v1(p_execution_id, p_for_step_id);
 IF NOT t.ok THEN RETURN jsonb_build_object('schema_version','LF_HARNESS_CONTEXT_READ_V1','status','BLOCKED','code',t.code); END IF;
 IF p_source_step_ids IS NULL OR cardinality(p_source_step_ids) = 0 OR array_position(p_source_step_ids,NULL::text) IS NOT NULL THEN
  RETURN jsonb_build_object('schema_version','LF_HARNESS_CONTEXT_READ_V1','status','BLOCKED','code','SOURCE_STEPS_REQUIRED'); END IF;
 SELECT array_agg(x) INTO v_missing FROM unnest(p_source_step_ids) x
  WHERE NOT EXISTS (SELECT 1 FROM private.lf_harness_context_sources_v1(p_execution_id, t.for_order, t.normalization_version) src WHERE src.step_id = x);
 IF v_missing IS NOT NULL THEN
  -- Only earlier clean builds of this same execution can be read.
  RETURN jsonb_build_object('schema_version','LF_HARNESS_CONTEXT_READ_V1','status','BLOCKED','code','SOURCE_NOT_READABLE','steps',to_jsonb(v_missing)); END IF;
 FOR s IN SELECT * FROM private.lf_harness_context_sources_v1(p_execution_id, t.for_order, t.normalization_version) x
   WHERE x.step_id = ANY (p_source_step_ids) ORDER BY x.execution_order LOOP
  v_content := CASE WHEN p_keys IS NULL THEN s.content
   ELSE (SELECT coalesce(jsonb_object_agg(k.key, k.value), '{}'::jsonb) FROM jsonb_each(s.content) k WHERE k.key = ANY (p_keys)) END;
  INSERT INTO private.lf_harness_context_reads_v1(execution_id, for_step_id, source_step_id, keys, artifact_sha256, bytes)
  VALUES (p_execution_id, p_for_step_id, s.step_id, p_keys, s.artifact_sha256, octet_length(v_content::text));
  v_out := v_out || jsonb_build_object('step_id', s.step_id, 'artifact_sha256', s.artifact_sha256, 'content', v_content);
 END LOOP;
 RETURN jsonb_build_object('schema_version','LF_HARNESS_CONTEXT_READ_V1','status','OK','execution_id',p_execution_id,
  'for_step_id',p_for_step_id,'reads',v_out);
END $fn$;


-- Preserve the existing append-only log and service-role-only public RPC ACL.
DO $shared_context_acl$
BEGIN
 IF has_function_privilege('anon','public.lf_harness_context_read_v1(text,text,text[],text[])','EXECUTE')
 OR has_function_privilege('authenticated','public.lf_harness_context_index_v1(text,text)','EXECUTE')
 OR NOT has_function_privilege('service_role','public.lf_harness_context_read_v1(text,text,text[],text[])','EXECUTE')
 OR NOT has_function_privilege('service_role','public.lf_harness_context_index_v1(text,text)','EXECUTE')
 OR has_table_privilege('service_role','private.lf_harness_context_reads_v1','INSERT')
 OR has_table_privilege('service_role','private.lf_harness_context_reads_v1','UPDATE')
 OR has_table_privilege('service_role','private.lf_harness_context_reads_v1','DELETE')
 OR has_table_privilege('service_role','private.lf_harness_context_reads_v1','TRUNCATE')
 THEN RAISE EXCEPTION 'HARNESS_CONTEXT_POSTFLIGHT_FAILED'; END IF;
END $shared_context_acl$;
-- END SHARED CONTEXT GENERALIZATION

-- Preventive qualification: publication requires a competent, current,
-- independently read-back producer for each positively due fact/occurrence.
-- This consumes existing contract/registry/Ledger authorities; it does not
-- register an issuer, create a receipt, infer native provenance or grant effects.
DO $producer_accreditation$
DECLARE definition0 text; anchor0 text; replacement0 text;
BEGIN
 definition0:=pg_get_functiondef(to_regprocedure('plataforma.nucleo_regla_evaluar_v1(text,boolean)'));
 anchor0:='  v_hash := nucleo_hash_paquete_v1(p_regla, v_ver);';
 IF definition0 IS NULL THEN RAISE EXCEPTION 'PRODUCER_ACCREDITATION_EVALUATOR_MISSING';END IF;
 IF position('PRODUCER_ACCREDITATION_BEFORE_OFFICIALIZATION' IN definition0)=0 THEN
  IF length(definition0)-length(replace(definition0,anchor0,''))<>length(anchor0)
  THEN RAISE EXCEPTION 'PRODUCER_ACCREDITATION_EVALUATOR_DRIFT';END IF;
  replacement0:=anchor0||$guard_body$

  DECLARE
   meta0 jsonb; condition0 jsonb; group0 jsonb; moment0 jsonb;
   fact0 text; ref0 text; parts0 text[]; digest0 text; proof0 jsonb;
   source_count0 int; declared0 int; scoped0 int; qualified0 int; evidence0 int;
   due0 int:=0; gaps0 jsonb:='[]'::jsonb; reason0 text;
  BEGIN
   SELECT ficha->'aplicabilidad',condicion INTO STRICT meta0,condition0
    FROM plataforma.nucleo_regla_versiones WHERE regla=p_regla AND version=v_ver;
   IF meta0->>'binding_state' IS DISTINCT FROM 'BOUND'
    OR plataforma.nucleo_aplicabilidad_metadata_problema_v1(condition0,meta0) IS NOT NULL
   THEN gaps0:=jsonb_build_array(jsonb_build_object('reason','PRODUCER_BINDING_UNVERIFIED'));
   ELSE
    FOR group0 IN SELECT value FROM jsonb_array_elements(meta0->'groups') LOOP
     FOR moment0 IN SELECT value FROM jsonb_array_elements(group0->'moments') LOOP
      IF moment0->>'disposition'='NOT_DUE' THEN CONTINUE;END IF;
      FOR fact0 IN SELECT value FROM jsonb_array_elements_text(group0->'required_facts') LOOP
       due0:=due0+1; reason0:=NULL;digest0:=NULL;
       ref0:=coalesce(moment0->'fact_resolver_refs',group0->'fact_resolver_refs')->>fact0;
       parts0:=regexp_match(coalesce(ref0,''),'^supabase://([a-z_][a-z0-9_]*)/([a-z_][a-z0-9_]*)#resolved/([a-zA-Z0-9_]+)
DO $d04_proposal$
DECLARE
 prior plataforma.nucleo_regla_versiones%ROWTYPE;
 g jsonb; historical jsonb; m jsonb; context0 jsonb; new_moments jsonb;
 groups0 jsonb:='[]'::jsonb; fact0 text; refs0 jsonb; ref0 text;
 resolver0 text; provider0 regprocedure; event0 record; stage0 record;
 tests0 jsonb; proposal0 jsonb; result0 jsonb; candidate_version int; digest0 text;
 issue0 text; old_moment_count int; selected0 jsonb; action0 text;
BEGIN
 SELECT * INTO STRICT prior FROM plataforma.nucleo_regla_versiones
 WHERE regla='VERSIONED_CONTRACT_BOUNDARY' AND estado='PUBLICADA' AND vigente_hasta IS NULL FOR SHARE;
 IF prior.version=4 THEN
  IF prior.ficha#>>'{aplicabilidad,binding_state}' IS DISTINCT FROM 'BOUND'
   OR (SELECT count(*) FROM jsonb_array_elements(prior.ficha#>'{aplicabilidad,groups}') z
    WHERE EXISTS(SELECT 1 FROM jsonb_array_elements(z->'moments') y WHERE y#>>'{context,effect_scope}'='EFFECT'))<>7
  THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'; END IF;
  RETURN;
 END IF;
 IF prior.version<>3 OR prior.ficha#>>'{aplicabilidad,binding_state}' IS DISTINCT FROM 'BOUND'
  OR jsonb_typeof(prior.ficha#>'{aplicabilidad,groups}') IS DISTINCT FROM 'array'
  OR jsonb_array_length(prior.ficha#>'{aplicabilidad,groups}')<>7
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL='Exact published predecessor v3 BOUND is required'; END IF;
 SELECT resolver_id INTO STRICT resolver0 FROM private.lf_evidence_resolver_registry_v1
 WHERE active AND provider='SUPABASE' AND trust_level='TRUSTED_PROVIDER_BOUND'
 AND verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST';
 SELECT s.stage,s.nucleo_nodo INTO STRICT stage0 FROM private.lf_lifecycle_stages_v1 s
 WHERE s.code='FORMALIZATION' AND s.effect_stage AND s.normative_basis='CURRENT';
 -- Resolve the catalog identity for each existing Harness action. No event
 -- digest or instance identity is copied into this migration.
 FOR g IN SELECT value FROM jsonb_array_elements(prior.ficha#>'{aplicabilidad,groups}') LOOP
  IF jsonb_typeof(g->'moments') IS DISTINCT FROM 'array'
   OR jsonb_array_length(g->'required_facts')<>1
   OR jsonb_typeof(g->'fact_resolver_refs') IS DISTINCT FROM 'object'
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE'; END IF;
  fact0:=g#>>'{required_facts,0}';
  historical:=g->'moments'; old_moment_count:=jsonb_array_length(historical);
  new_moments:=historical;
  FOR action0 IN SELECT unnest(ARRAY['ENTER','COMPLETE']) LOOP
   SELECT v.event_type,v.contract_sha256 INTO STRICT event0
   FROM private.lf_harness_event_map_v1 em
   JOIN public.v_lf_event_contract_provenance_effective_v4 v
    ON v.event_type=em.event_code AND v.provenance_valid
   JOIN private.lf_event_type_contracts_v2 ec ON ec.event_type=v.event_type
    AND ec.contract_version=v.contract_version AND ec.contract_sha256=v.contract_sha256 AND ec.active
   WHERE em.harness_event=action0;
   IF coalesce(event0.contract_sha256,'') !~ '^[0-9a-f]{64}$'
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE'; END IF;
   -- The old PRODUCE timing represents the pre-operation input boundary.
   -- ENTER is its effect-stage counterpart; COMPLETE retains output timing.
   -- This is reviewable candidate applicability, not an observed fact.
   SELECT h.value INTO STRICT m FROM jsonb_array_elements(historical) h(value)
   WHERE h.value#>>'{context,effect_scope}'='NO_EFFECT'
    AND h.value#>>'{context,selector_kind}'='SHARED_EVENT_ACTION_CONTRACT'
    AND h.value#>>'{context,harness_action}'=CASE WHEN action0='ENTER' THEN 'PRODUCE' ELSE 'COMPLETE' END;
   context0:=jsonb_build_object('selector_kind','SHARED_EVENT_ACTION_CONTRACT','domain','plataforma',
    'harness_action',action0,'lifecycle_stage',stage0.stage,'occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
    'event_contract_ref','supabase://private/lf_event_type_contracts_v2/'||event0.event_type,
    'event_contract_sha256',event0.contract_sha256,'effect_scope','EFFECT',
    'operation_code','HARNESS_SANDBOX_AUDIT_LF');
   refs0:=g->'fact_resolver_refs';
   IF fact0='operation_effect_mode_contract_valid' THEN
    provider0:=to_regprocedure('private.lf_harness_sandbox_contract_binding_v1(text,text,text,text,text,text)');
    IF provider0 IS NULL THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Sandbox binding resolver absent'; END IF;
    refs0:=jsonb_build_object(fact0,'supabase://private/lf_harness_sandbox_contract_binding_v1#resolved/'||fact0);
   END IF;
   ref0:=refs0->>fact0;
   IF nullif(btrim(ref0),'') IS NULL OR m->>'disposition' NOT IN ('APPLICABLE_DUE','NOT_DUE')
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE'; END IF;
   new_moments:=new_moments||jsonb_build_array(jsonb_build_object('context',context0,'disposition',m->>'disposition')
    ||CASE WHEN m->>'disposition'='APPLICABLE_DUE' AND refs0 IS DISTINCT FROM g->'fact_resolver_refs'
       THEN jsonb_build_object('fact_resolver_refs',refs0) ELSE '{}'::jsonb END);
  END LOOP;
  IF jsonb_array_length(new_moments)<>old_moment_count+2
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE'; END IF;
  groups0:=groups0||jsonb_build_array(g||jsonb_build_object('moments',new_moments));
 END LOOP;
 SELECT jsonb_agg(jsonb_build_object('casuistica',t.casuistica,'entrada',t.entrada,'esperado',t.esperado) ORDER BY t.n)
 INTO tests0 FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=prior.regla AND t.version=prior.version;
 IF jsonb_typeof(tests0) IS DISTINCT FROM 'array' OR jsonb_array_length(tests0)=0
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'; END IF;
 proposal0:=prior.ficha||jsonb_build_object('origen',jsonb_build_object('tipo','MIGRACION',
  'ref','lf_harness_d04_sandbox_effect_authority_v1','solicitante',prior.ficha->>'dueno'),
  'tipo','CAMBIO','aplicabilidad',(prior.ficha->'aplicabilidad')||jsonb_build_object('binding_state','BOUND','groups',groups0),
  'pruebas',tests0);
 issue0:=plataforma.nucleo_aplicabilidad_metadata_problema_v1(proposal0->'condicion',proposal0->'aplicabilidad');
 IF issue0 IS NOT NULL OR jsonb_array_length(groups0)<>7
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=coalesce(issue0,'Required groups missing'); END IF;
 SELECT v.version INTO candidate_version FROM plataforma.nucleo_regla_versiones v
 WHERE v.regla=prior.regla AND v.estado='CANDIDATA' AND v.ficha=proposal0-'pruebas';
 IF candidate_version IS NULL THEN
  result0:=plataforma.nucleo_regla_proponer_v1(proposal0,true);
  IF result0->>'resultado' IS DISTINCT FROM 'CANDIDATA'
  THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL=result0::text; END IF;
  candidate_version:=(result0->>'version')::integer;
 END IF;
 IF candidate_version<>4 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'; END IF;
 digest0:=plataforma.nucleo_hash_paquete_v1(prior.regla,candidate_version);
 IF coalesce(digest0,'') !~ '^[0-9a-f]{64}$'
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'; END IF;
 RAISE NOTICE 'D04_DECLARATIVE_PROPOSAL groups=% effect_moments=% candidate_version=% package=% effect_authority=false',
  jsonb_array_length(groups0),14,candidate_version,digest0;
END $d04_proposal$;
-- END D04 DECLARATIVE PROPOSAL

-- Materialize the E9 declaration frontier, not an effect admission. This
-- transaction remains subject to the complete package/judgment release gate.
DO $d04_e9_declaration$
DECLARE
 base0 public.lf_operation_contracts%ROWTYPE; prior0 public.lf_operation_contracts%ROWTYPE;
 step0 public.lf_operation_step_contracts%ROWTYPE; tr public.lf_operation_execution%ROWTYPE;
 v0 plataforma.nucleo_regla_versiones%ROWTYPE; st0 record; em0 record;
 op0 text:='HARNESS_SANDBOX_AUDIT_LF'; step_id0 text:='sandbox_register_run';
 code0 text; step_sha0 text; producer_sha0 text; actor0 text; stage0 text;
 decl0 jsonb; events0 jsonb; action0 text; moment0 jsonb; group0 jsonb;
 fact0 text; refs0 jsonb; resolved0 jsonb; outputs0 jsonb; applicability0 jsonb;
 digest0 text; parts0 text[]; n int; ordinal0 int; candidate0 jsonb;
 predecessor_event0 jsonb; predecessor_ref0 text; predecessor_digest0 text;
 predecessor_parts0 text[]; predecessor_count0 int; resolver_id0 text;
 terminal_fact0 record; terminal_producer0 regprocedure; terminal_digest0 text; terminal_count0 int;
 exclusion_rule0 plataforma.nucleo_regla_versiones%ROWTYPE; exclusion_group0 jsonb; exclusion_fact0 text;
 policy0 jsonb; target0 jsonb; action_policy0 jsonb; policy_digest0 text; exclusion_count0 int;
 exclusion_spec0 record; expected_timing0 jsonb; observed_timing0 jsonb; exclusion_total0 int;
 review0 jsonb; review_fact0 jsonb; review_disposition0 text;
 review_count0 int;review_due0 int;review_out0 int;review_gap0 int;review_bound0 int;
 native_issuer_count0 int; native_issuer_resolver0 text;
 ekb_policy0 jsonb; ekb_sources0 jsonb; ekb_variants0 int; ekb_policy_count0 int;
BEGIN
 SELECT e.* INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_code ~ '^[0-9]{14}_lf_harness_d04_sandbox_effect_authority_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 actor0:=tr.execution_id;
 SELECT * INTO STRICT base0 FROM public.lf_operation_contracts WHERE operation_code=op0
  AND status='CANDIDATO_READ_ONLY' AND allowed ? 'sandbox_construction' AND NOT allowed ? 'lifecycle';
 SELECT * INTO STRICT prior0 FROM public.lf_operation_contracts WHERE operation_code=op0
  AND status='ACTIVE' AND allowed ? 'lifecycle';
 IF base0.contract_sha IS DISTINCT FROM private.lf_sha256_jsonb_v1(jsonb_build_object(
  'operation_code',base0.operation_code,'contract_code',base0.contract_code,'contract_path',base0.contract_path,
  'allowed',base0.allowed,'blocked',base0.blocked,'required_before_write',base0.required_before_write,'required_after_write',base0.required_after_write))
 OR base0.allowed->'sandbox_only' IS DISTINCT FROM 'true'::jsonb
 OR base0.allowed->'production_allowed' IS DISTINCT FROM 'false'::jsonb
 OR base0.allowed->'runtime_effect_enabled' IS DISTINCT FROM 'false'::jsonb
 OR prior0.allowed->'runtime_effect_enabled' IS DISTINCT FROM 'false'::jsonb
 OR EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.operation_code=op0 AND e.status='IN_PROGRESS')
 OR EXISTS(SELECT 1 FROM public.lf_operation_contracts c WHERE c.operation_code=op0 AND c.status='ACTIVE_ENFORCEMENT'
  AND c.allowed ? 'sandbox_construction')
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Inactive predecessor or sandbox declaration preimage unresolved';END IF;
 -- Inherit the shared preventive policy, not a receipt from another operation.
 -- The live catalog still has legacy contract_sha placeholders: pin the
 -- exact policy readback as source material, never as an attested contract.
 SELECT count(*),count(DISTINCT c.required_before_write),
  jsonb_agg(DISTINCT c.required_before_write)->0,
  jsonb_agg(jsonb_build_object('operation_code',c.operation_code,'contract_code',c.contract_code,
   'contract_path',c.contract_path,'contract_sha',c.contract_sha,'status',c.status,
   'required_before_write',c.required_before_write) ORDER BY c.operation_code)
 INTO ekb_policy_count0,ekb_variants0,ekb_policy0,ekb_sources0
 FROM public.lf_operation_contracts c
 WHERE c.contract_code='CONTRACT-PRE-EKB-GATE-LF-v0.1' AND c.status='ACTIVE_ENFORCEMENT';
 IF ekb_policy_count0=0 OR ekb_variants0<>1
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(ekb_sources0) s
   WHERE s->>'contract_path' IS DISTINCT FROM 'supabase://public.lf_operation_step_contracts/PRE_EKB_GATE')
  OR jsonb_typeof(ekb_policy0) IS DISTINCT FROM 'object'
  OR ekb_policy0->'pre_ekb_gate_required' IS DISTINCT FROM 'true'::jsonb
  OR ekb_policy0->'must_read_before_any_mutation' IS DISTINCT FROM 'true'::jsonb
  OR jsonb_typeof(ekb_policy0->'minimum_error_codes') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Shared preventive EKB policy source unresolved';END IF;
 IF jsonb_array_length(ekb_policy0->'minimum_error_codes')=0
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(ekb_policy0->'minimum_error_codes') c
   WHERE jsonb_typeof(c) IS DISTINCT FROM 'string' OR nullif(btrim(c#>>'{}'),'') IS NULL)
  OR (SELECT count(DISTINCT c) FROM jsonb_array_elements_text(ekb_policy0->'minimum_error_codes') c)
       <>jsonb_array_length(ekb_policy0->'minimum_error_codes')
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Shared preventive EKB minimum controls invalid';END IF;
 RAISE NOTICE 'D04_EKB_SHARED_POLICY_READBACK sources=% minimum_controls=% occurrence_receipt=false effect_authority=false',
  ekb_policy_count0,jsonb_array_length(ekb_policy0->'minimum_error_codes');
 SELECT * INTO STRICT v0 FROM plataforma.nucleo_regla_versiones WHERE regla='VERSIONED_CONTRACT_BOUNDARY' AND version=4
  AND ficha#>>'{aplicabilidad,binding_state}'='BOUND';
 SELECT stage INTO STRICT stage0 FROM private.lf_lifecycle_stages_v1
 WHERE code='FORMALIZATION' AND effect_stage AND normative_basis='CURRENT';
 SELECT * INTO STRICT step0 FROM public.lf_operation_step_contracts WHERE operation_code=op0
  AND step_id='normative_readback' AND status='ACTIVE';
 SELECT coalesce(max(step_order),0)+1 INTO ordinal0 FROM public.lf_operation_step_contracts WHERE operation_code=op0 AND step_id<>step_id0;
 -- Context-only step declaration; no active step judge, operation admission,
 -- effect reservation, writer invocation or production row.
 INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,
  contract_code,purpose,input_required,resolver_ref,output_payload,blocking_code,mini_judge_code,
  required_evidence_keys,status,notes,created_by_execution_id)
 VALUES(op0,step_id0,ordinal0,ordinal0,base0.contract_code||'-E9',
  'Evaluate the pinned sandbox effect boundary and terminal evidence',step0.input_required,
  step0.resolver_ref,step0.output_payload,'NORMATIVE_FACT_BINDING_INCOMPLETE',step0.mini_judge_code,
  step0.required_evidence_keys,'ACTIVE','Context declaration only; no runtime or effect authority',actor0)
 ON CONFLICT(operation_code,step_id) DO NOTHING;
 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_step_contracts s WHERE s.operation_code=op0 AND s.step_id=step_id0
  AND s.contract_code=base0.contract_code||'-E9' AND s.step_order=ordinal0 AND s.execution_order=ordinal0
  AND s.status='ACTIVE' AND s.input_required=step0.input_required AND s.output_payload=step0.output_payload
  AND s.resolver_ref=step0.resolver_ref AND s.created_by_execution_id=actor0)
 OR EXISTS(SELECT 1 FROM public.lf_operation_step_judge_bindings j WHERE j.operation_code=op0 AND j.step_id=step_id0
  AND j.status='ACTIVE_ENFORCEMENT')
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='E9 step declaration drift';END IF;
 INSERT INTO private.lf_operation_step_stages_v1(operation_code,step_id,stage)
 VALUES(op0,step_id0,stage0) ON CONFLICT(operation_code,step_id) DO NOTHING;
 IF private.lf_step_stage_v1(op0,step_id0) IS DISTINCT FROM stage0
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='E9 stage declaration drift';END IF;
 step_sha0:=private.lf_step_contract_set_v1(op0)->>step_id0;
 producer_sha0:=encode(sha256(convert_to(pg_get_functiondef(to_regprocedure(step0.resolver_ref)),'UTF8')),'hex');
 IF coalesce(step_sha0,'') !~ '^[0-9a-f]{64}$' OR coalesce(producer_sha0,'') !~ '^[0-9a-f]{64}$'
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='E9 declaration producer identity unresolved';END IF;
 events0:=prior0.allowed#>'{lifecycle,events}';
 FOR action0 IN SELECT unnest(ARRAY['ENTER','COMPLETE']) LOOP
  SELECT v.event_type,v.contract_sha256 INTO STRICT em0 FROM private.lf_harness_event_map_v1 em
   JOIN public.v_lf_event_contract_provenance_effective_v4 v ON v.event_type=em.event_code AND v.provenance_valid
   WHERE em.harness_event=action0;
  -- D03 Auto-Bind starts at a qualified declaration, not a proposed rule.
  -- Resolve the actual predecessor event and its producer from the catalog.
  SELECT resolver_id INTO STRICT resolver_id0 FROM private.lf_evidence_resolver_registry_v1
   WHERE active AND provider='SUPABASE' AND trust_level='TRUSTED_PROVIDER_BOUND'
   AND verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST';
  SELECT e INTO STRICT predecessor_event0
  FROM jsonb_array_elements(prior0.allowed#>'{lifecycle,events}') e
  JOIN private.lf_harness_event_map_v1 pe ON pe.harness_event=e->>'harness_action' AND pe.event_code=e->>'event_code'
  JOIN public.v_lf_event_contract_provenance_effective_v4 pv ON pv.event_type=pe.event_code
   AND pv.provenance_valid AND pv.contract_sha256=e->>'event_contract_sha256'
  WHERE e->>'harness_action'=CASE WHEN action0='ENTER' THEN 'PRODUCE' ELSE 'COMPLETE' END
   AND e->>'step_id'=step0.step_id
   AND e->>'step_contract_sha256'=private.lf_step_contract_set_v1(op0)->>step0.step_id
   AND e->>'producer_ref'=step0.resolver_ref
   AND e->>'producer_definition_sha256'=producer_sha0
   AND jsonb_typeof(e->'normative_outputs')='array';
  outputs0:='[]'::jsonb;applicability0:='{}'::jsonb;refs0:='{}'::jsonb;resolved0:='{}'::jsonb;
  FOR group0 IN SELECT value FROM jsonb_array_elements(v0.ficha#>'{aplicabilidad,groups}') LOOP
   fact0:=group0#>>'{required_facts,0}';
   SELECT m INTO STRICT moment0 FROM jsonb_array_elements(group0->'moments') m
    WHERE m#>>'{context,effect_scope}'='EFFECT' AND m#>>'{context,harness_action}'=action0
     AND m#>>'{context,lifecycle_stage}'=stage0 AND m#>>'{context,event_contract_sha256}'=em0.contract_sha256
     AND m#>>'{context,operation_code}'=op0;
   SELECT count(*),min(d->'fact_resolver_refs'->>fact0),min(d->'fact_resolver_definition_sha256'->>fact0)
    INTO predecessor_count0,predecessor_ref0,predecessor_digest0
   FROM jsonb_array_elements(predecessor_event0->'normative_outputs') d
   WHERE d->>'resolver_id'=resolver_id0 AND jsonb_typeof(d->'fact_resolver_refs'->fact0)='string';
   candidate0:=predecessor_event0->'normative_applicability'->fact0;
   IF moment0->>'disposition'='NOT_DUE' THEN
    -- Preserve the actual published event's positive exclusion, not an
    -- exclusion synthesized from the successor or from missing data.
    IF predecessor_count0<>0 OR candidate0->>'disposition' IS DISTINCT FROM 'NOT_DUE'
     OR jsonb_typeof(candidate0->'reason') IS DISTINCT FROM 'string'
     OR nullif(btrim(candidate0->>'reason'),'') IS NULL
    THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=fact0;END IF;
    applicability0:=applicability0||jsonb_build_object(fact0,candidate0);CONTINUE;
   END IF;
   IF moment0->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE'
    OR predecessor_count0<>1
    OR (candidate0 IS NOT NULL AND candidate0->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE')
    OR group0->'fact_resolver_refs'->>fact0 IS DISTINCT FROM predecessor_ref0
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=fact0;END IF;
   predecessor_parts0:=regexp_match(coalesce(predecessor_ref0,''),'^supabase://([a-z_][a-z0-9_]*)/([a-z_][a-z0-9_]*)#resolved/([a-zA-Z0-9_]+)$');
   IF predecessor_parts0 IS NULL OR predecessor_parts0[3] IS DISTINCT FROM fact0
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=fact0;END IF;
   SELECT count(*) INTO n FROM pg_proc p JOIN pg_namespace ns ON ns.oid=p.pronamespace
    WHERE p.prokind='f' AND ns.nspname=predecessor_parts0[1] AND p.proname=predecessor_parts0[2]
    AND encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex')=
     coalesce(predecessor_digest0,CASE WHEN p.oid=to_regprocedure(predecessor_event0->>'producer_ref')
                                      THEN predecessor_event0->>'producer_definition_sha256' END);
   IF n<>1 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=fact0;END IF;
   decl0:=coalesce(moment0->'fact_resolver_refs',group0->'fact_resolver_refs');
   parts0:=regexp_match(coalesce(decl0->>fact0,''),'^supabase://([a-z_][a-z0-9_]*)/([a-z_][a-z0-9_]*)#resolved/([a-zA-Z0-9_]+)$');
   IF parts0 IS NULL OR parts0[3] IS DISTINCT FROM fact0
    OR (decl0->>fact0 IS DISTINCT FROM predecessor_ref0 AND
      (fact0<>'operation_effect_mode_contract_valid'
       OR to_regprocedure('private.lf_harness_sandbox_contract_binding_v1(text,text,text,text,text,text)') IS NULL
       OR parts0[1]<>'private' OR parts0[2]<>'lf_harness_sandbox_contract_binding_v1'))
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=fact0;END IF;
   SELECT count(*),min(encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex')) INTO n,digest0
    FROM pg_proc p JOIN pg_namespace ns ON ns.oid=p.pronamespace WHERE p.prokind='f' AND ns.nspname=parts0[1] AND p.proname=parts0[2];
   IF n<>1 OR digest0 IS NULL THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=fact0;END IF;
   refs0:=refs0||decl0;resolved0:=resolved0||jsonb_build_object(fact0,digest0);
  END LOOP;
  IF (SELECT count(*) FROM jsonb_object_keys(refs0))+(SELECT count(*) FROM jsonb_object_keys(applicability0))<>7
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='E9 declaration coverage incomplete';END IF;
  -- Add only terminal obligations for which the existing material producer
  -- has an exact readback predicate. The authoritative timing is from the
  -- current rule's own singleton group, not inferred from absence.
  terminal_producer0:=to_regprocedure('private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)');
  IF terminal_producer0 IS NULL THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE';END IF;
  terminal_digest0:=encode(sha256(convert_to(pg_get_functiondef(terminal_producer0),'UTF8')),'hex');
  SELECT count(*),min(er.resolver_id) INTO native_issuer_count0,native_issuer_resolver0
  FROM private.lf_evidence_resolver_registry_v1 er
  JOIN public.lf_operation_contracts c ON c.allowed#>>'{native_provider_attestation,resolver_id}'=er.resolver_id
  WHERE er.active AND er.provider='GOVERNED_EXTERNAL' AND er.trust_level='TRUSTED_PROVIDER_BOUND'
   AND er.verification_method='NATIVE_PROVIDER_SESSION_ATTESTATION_V1'
   AND c.status='ACTIVE_ENFORCEMENT'
   AND c.allowed#>>'{native_provider_attestation,consumer_operation_scope}'='*'
   AND c.allowed#>'{native_provider_attestation,independent_provider_readback_required}'='true'::jsonb
   AND c.allowed#>'{native_provider_attestation,authenticated_issuer_required}'='true'::jsonb
   AND c.allowed#>'{native_provider_attestation,signature_only_sufficient}'='false'::jsonb
   AND c.contract_sha=private.lf_sha256_jsonb_v1(jsonb_build_object(
    'operation_code',c.operation_code,'contract_code',c.contract_code,'contract_path',c.contract_path,
    'allowed',c.allowed,'blocked',c.blocked,'required_before_write',c.required_before_write,
    'required_after_write',c.required_after_write));
  RAISE NOTICE 'HARNESS_NATIVE_ISSUER_DISCOVERY operation_scope=* qualified_issuers=% effect_authority=false',native_issuer_count0;
  terminal_count0:=0;
  FOR terminal_fact0 IN
   SELECT DISTINCT q.fact,q.timing
   FROM (VALUES ('sql_effect_cardinality_verified','después de invocar efecto'),
                ('row_effect_readback_valid','después del último writer')) q(fact,timing)
   JOIN plataforma.nucleo_hechos h ON h.codigo=q.fact AND h.tipo_dato='boolean'
   JOIN plataforma.nucleo_regla_versiones v ON v.estado='PUBLICADA' AND v.vigente_hasta IS NULL
      AND v.efecto='BLOQUEAR' AND v.ficha#>>'{aplicabilidad,binding_state}'='UNBOUND'
   CROSS JOIN LATERAL jsonb_array_elements(v.ficha#>'{aplicabilidad,groups}') g
   WHERE g->'required_facts'=jsonb_build_array(q.fact)
    AND EXISTS(SELECT 1 FROM jsonb_array_elements(g->'requirements') rr
      WHERE rr->>'fact_code'=q.fact AND rr->>'value_type'='boolean' AND rr->>'when_due_semantic'=q.timing)
   ORDER BY q.fact
  LOOP
   IF refs0 ? terminal_fact0.fact OR applicability0 ? terminal_fact0.fact
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=terminal_fact0.fact;END IF;
   IF action0='COMPLETE' THEN
    refs0:=refs0||jsonb_build_object(terminal_fact0.fact,
     'supabase://private/lf_harness_prepare_fact_material_candidate_v1#resolved/'||terminal_fact0.fact);
    resolved0:=resolved0||jsonb_build_object(terminal_fact0.fact,terminal_digest0);
   ELSE
    applicability0:=applicability0||jsonb_build_object(terminal_fact0.fact,jsonb_build_object(
     'disposition','NOT_DUE','reason','Published timing: '||terminal_fact0.timing||'; ENTER precedes sandbox writer'));
   END IF;
   terminal_count0:=terminal_count0+1;
  END LOOP;
  IF terminal_count0<>2 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Terminal rule timing drift';END IF;
  RAISE NOTICE 'D04_EFFECT_TERMINAL_DECLARATION action=% facts=% effect_authority=false',action0,terminal_count0;
  -- Positive exclusion: only this audit-row INSERT, not the separate
  -- governed migration/Train or an arbitrary code-writing operation.
  policy0:=base0.allowed->'sandbox_construction';
  IF jsonb_typeof(policy0->'targets') IS DISTINCT FROM 'array'
   OR jsonb_array_length(policy0->'targets')<>1
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Artifact-change exclusion target unresolved';END IF;
  target0:=policy0#>'{targets,0}';action_policy0:=target0#>'{actions,REGISTER_RUN}';
  IF target0->>'schema' IS DISTINCT FROM 'public'
   OR target0->>'relation' IS DISTINCT FROM 'lf_sandbox_runs'
   OR target0->>'code' IS DISTINCT FROM 'REGISTER_RUN_LF'
   OR jsonb_typeof(target0->'actions') IS DISTINCT FROM 'object'
   OR (SELECT count(*) FROM jsonb_object_keys(target0->'actions'))<>1
   OR action_policy0->>'effect' IS DISTINCT FROM 'MUTATION'
   OR action_policy0->>'mutation_kind' IS DISTINCT FROM 'INSERT_NEW'
   OR action_policy0->'max_rows' IS DISTINCT FROM '1'::jsonb
   OR action_policy0#>'{row_constraint,fixed_equals,production_blocked}' IS DISTINCT FROM 'true'::jsonb
   OR action_policy0#>>'{row_constraint,fixed_equals,operation_code}' IS DISTINCT FROM op0
   OR NOT base0.blocked @> '["BUSINESS_TABLE_EFFECT","DDL","UNREGISTERED_WRITER","UNAUTHORIZED_PUBLICATION"]'::jsonb
   OR NOT EXISTS(SELECT 1 FROM pg_proc f WHERE f.oid=to_regprocedure(target0->>'invoker_ref')
     AND encode(sha256(convert_to(pg_get_functiondef(f.oid),'UTF8')),'hex')=action_policy0->>'invoker_definition_sha256')
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Artifact-change exclusion scope not verified';END IF;
  policy_digest0:=private.lf_component_digest_v1(policy0);
  -- The conditional tenant boundary is scoped to the exact fixed audit
  -- marker, not inferred from RLS alone or from absence of tenant receipts.
  IF action_policy0#>>'{row_constraint,key}' IS DISTINCT FROM 'run_id'
   OR action_policy0#>'{row_constraint,fixed_equals}' IS DISTINCT FROM jsonb_build_object(
    'run_notes','SANDBOX_DOMAIN:'||(policy0->>'domain_code'),'execution_mode','DRY_RUN',
    'operation_code',op0,'production_blocked',true)
   OR (SELECT array_agg(x ORDER BY x) FROM jsonb_array_elements_text(action_policy0->'columns') x)
      IS DISTINCT FROM ARRAY['created_by','execution_mode','operation_code','production_blocked','run_id','run_notes','run_status','updated_by_execution_id']::text[]
   OR NOT base0.blocked @> '["BUSINESS_TABLE_EFFECT","CROSS_DOMAIN","UPDATE","DELETE"]'::jsonb
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Fixed non-tenant audit-marker scope not verified';END IF;
  -- An explicit local technical authorization declaration cannot stand
  -- in for a human approval or authorize a rule promotion.
  IF EXISTS(SELECT 1 FROM private.lf_human_decision_classification_rules_v1 r
    WHERE r.status='ACTIVE' AND r.producer_code IN (op0,'SANDBOX_CONSTRUCTION'))
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Technical boundary conflicts with active human-decision route';END IF;
  -- Read the original requirement set from the canonical rule. The
  -- reviewed scope and timing are semantic bounds, not invented facts.
  IF NOT base0.required_before_write @> '["AUTHENTICATED_NATIVE_TRANSPORT","CANONICAL_DISPATCH_RECEIPT_AND_BINDING","LIVE_LEASE_AND_FENCE","EXACT_OPERATION_REVISION"]'::jsonb
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Scoped event prerequisite declaration missing';END IF;
  exclusion_total0:=0;
  FOR exclusion_spec0 IN SELECT * FROM (VALUES
   ('ATOMIC_CHANGE_MANIFEST_EQUIVALENCE','Cambio de artefacto gobernado; antes de admitir cambio y al acreditar prueba exacta.','REGISTER_RUN inserts a single sandbox audit row; the separate migration/Train retains the governed artifact-change obligation.','{"change_manifest_pins_aligned":"al preparar cambio gobernado","caller_equivalence_or_delta_verified":"cambio de función con llamadores, antes de admitir el cambio","change_checks_exact_head":"al acreditar checks del cambio","ci_executed_revision_and_channel_exact":"al acreditar CI exacta","structured_edit_boundaries_and_parse_valid":"al modificar código estructurado","protected_self_change_trusted_base_valid":"cambio que gobierna su propio gate de autorización"}'::jsonb,6),
   ('ATOMIC_QUEUE_ADMISSION_FAIRNESS','Diseño, admisión, claim o recuperación de cola durable.','E9 uses an existing authenticated dispatch and live lease/fence; the scoped writer reserves only its effect and does not admit, claim, reprioritize or recover a queue item. Queue obligations remain due in the queue operation.','{"queue_claim_atomic_valid":"al tomar un ítem","queue_capacity_backpressure_valid":"antes de insertar en cola acotada","queue_aging_calibrated":"al diseñar o revisar prioridad de cola","queue_expired_claim_and_exception_valid":"al recuperar claim vencido o aplicar excepción de intentos"}'::jsonb,4),
   ('MIGRATION_REPLAY_SOURCE_PARITY','Preparación, aplicación, recuperación o cierre de migración.','REGISTER_RUN is the admitted sandbox audit row INSERT, not preparation, replay, recovery or close of a migration. The separate migration/Train retains replay and source-ledger obligations.','{"migration_isolated_replay_valid":"antes de admitir migración","migration_rollback_readback_valid":"al afirmar rollback o recuperación","migration_source_ledger_parity_valid":"al acreditar fuente, ledger y estado"}'::jsonb,3),
   ('NO_ZIP_MIGRATIONS','Resolución de fuente de familia MIGRATION, incluida tarea programada. Una obligación compuesta conserva la alternativa ruta directa / excepción de archivo. Si no se usa archivo, sus controles de excepción no aplican; ello no exime de probar prioridad Supabase y rutas directas, ni permite fabricar hechos.','REGISTER_RUN has the exact registered SQL invoker and fixed sandbox target, not migration-source selection. Migration archive and direct-source obligations remain due in the separate migration operation.','{"migration_archive_exception_complete":"Si se usa archivo comprimido, acreditar la excepción documentada; si no se usa, conservar la rama directa del AST sin inventar evidencia de excepción.","migration_archive_last_resort":"Si se usa archivo comprimido, acreditar agotamiento de rutas directas pertinentes; no exigir esa excepción a la rama directa.","migration_archive_repeat_justified":"Si se usa archivo comprimido, acreditar que no hay repetición injustificada: primera descarga o repetición respaldada por evidencia nueva.","migration_archive_used":"al elegir ruta de fuente","migration_direct_route_priority":"al resolver fuente de migración","migration_supabase_first":"al iniciar resolución de migración"}'::jsonb,1)
  ) AS q(rule,scope,reason,timing,group_count) ORDER BY rule LOOP
   SELECT * INTO STRICT exclusion_rule0 FROM plataforma.nucleo_regla_versiones
    WHERE regla=exclusion_spec0.rule AND estado='PUBLICADA' AND vigente_hasta IS NULL
     AND efecto='BLOQUEAR' AND ficha#>>'{aplicabilidad,binding_state}'='UNBOUND'
     AND ficha#>>'{aplicabilidad,scope_semantic}'=exclusion_spec0.scope;
   expected_timing0:=exclusion_spec0.timing;
   SELECT jsonb_object_agg(req->>'fact_code',req->>'when_due_semantic') INTO observed_timing0
    FROM jsonb_array_elements(exclusion_rule0.ficha#>'{aplicabilidad,groups}') g
    CROSS JOIN LATERAL jsonb_array_elements(g->'requirements') req;
   IF observed_timing0 IS DISTINCT FROM expected_timing0
    OR jsonb_array_length(exclusion_rule0.ficha#>'{aplicabilidad,groups}')<>exclusion_spec0.group_count
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_spec0.rule||': exclusion timing drift';END IF;
   exclusion_count0:=0;
   FOR exclusion_group0 IN SELECT value FROM jsonb_array_elements(exclusion_rule0.ficha#>'{aplicabilidad,groups}') LOOP
    IF jsonb_array_length(exclusion_group0->'required_facts')<>jsonb_array_length(exclusion_group0->'requirements')
     OR jsonb_array_length(exclusion_group0->'required_facts')=0
    THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_spec0.rule||': incomplete group';END IF;
    FOR exclusion_fact0 IN SELECT value FROM jsonb_array_elements_text(exclusion_group0->'required_facts') LOOP
     IF NOT expected_timing0 ? exclusion_fact0 OR refs0 ? exclusion_fact0 OR applicability0 ? exclusion_fact0
     OR (SELECT count(*) FROM jsonb_array_elements(exclusion_group0->'requirements') req
      WHERE req->>'fact_code'=exclusion_fact0 AND req->>'when_due_semantic'=expected_timing0->>exclusion_fact0
       AND req->>'value_type'='boolean')<>1
     THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_spec0.rule||':'||exclusion_fact0;END IF;
     applicability0:=applicability0||jsonb_build_object(exclusion_fact0,jsonb_build_object(
      'disposition','NOT_DUE','reason',exclusion_spec0.reason,
      'exclusion_basis',jsonb_build_object('rule',exclusion_rule0.regla,'version',exclusion_rule0.version,
       'package_digest',plataforma.nucleo_hash_paquete_v1(exclusion_rule0.regla,exclusion_rule0.version),
       'condition_path',exclusion_group0->'condition_path','policy_sha256',policy_digest0)));
     exclusion_count0:=exclusion_count0+1;
    END LOOP;
   END LOOP;
   IF exclusion_count0<>(SELECT count(*) FROM jsonb_object_keys(expected_timing0))
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_spec0.rule||': exclusion coverage drift';END IF;
   exclusion_total0:=exclusion_total0+exclusion_count0;
   RAISE NOTICE 'D04_POSITIVE_SCOPED_EXCLUSION rule=% action=% groups=% facts=% effect_authority=false',
    exclusion_spec0.rule,action0,exclusion_spec0.group_count,exclusion_count0;
  END LOOP;
  IF exclusion_total0<>19 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Scoped exclusion coverage drift';END IF;

  -- Catalog-wide reviewed batch. Pin the exact normative timing and scope
  -- before declaring exclusions. Unresolved due facts never gain authority.
  review_count0:=0;review_due0:=0;review_out0:=0;review_gap0:=0;review_bound0:=0;
  FOR review0 IN SELECT value FROM jsonb_array_elements('[
 {
  "rule": "ATOMIC_VERSION_LOCK_ORDER",
  "scope": "Escritura compartida, contador, límite o lock concurrente.",
  "groups": 3,
  "facts": {
   "shared_write_version_or_lock_valid": {
    "timing": "antes de escritura compartida",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "shared_limit_transaction_atomic": {
    "timing": "al modificar contador o límite compartido",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The writer inserts one new audit row; max_rows is a fixed contract limit, not a mutable shared counter. Effect guard and fence obligations remain due.",
    "producer": null
   },
   "lock_order_and_backoff_valid": {
    "timing": "al adquirir múltiples locks o reintentar conflicto",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "AUTHORIZED_RESTRICTION_PROVENANCE",
  "scope": "Incorporación, interpretación, exclusión y cambio de restricciones, incluida autoridad de operación técnica originada en chat.",
  "groups": 5,
  "facts": {
   "restriction_approval_and_origin_valid": {
    "timing": "Al incorporar restricción, acreditar fuente y aprobación sin convertir etiqueta o rol en autoridad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 consumes the admitted restriction set, not incorporation of a restriction.",
    "producer": null
   },
   "restriction_scope_and_existing_controls_valid": {
    "timing": "Al resolver alcance técnico, administrativo o delegado: transporte autenticado, rol efectivo, operación, capacidad, dominio, entorno, efecto, recibo y mínimo privilegio antes de aplicar; no exigir login individual si el contrato no exige identidad humana ni inferir credenciales de LF_GOVERNANCE o SUPER_ADMIN_GOVERNANCE.",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "applicability_exclusion_positive_authority": {
    "timing": "Al excluir control o decisión humana, acreditar no aplicación positiva por contrato, nunca por ausencia de datos.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "restriction_decision_semantic_parity": {
    "timing": "Al homologar o sustituir obligación, preservar autoridad fuente y distinguir origen conversacional, procedencia nativa y ejecutor técnico.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 does not homologate or replace restrictions; separate declaration/promotion retains this obligation.",
    "producer": null
   },
   "human_decision_authority_receipt_valid": {
    "timing": "Cuando contrato exige decisión humana, verificar recibo auténtico vinculado a sujeto, alcance y efecto, sin inferirlo de propietario, chat o rol; si no exige, acreditar no aplicación por contrato.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Positive contract-level technical-decision boundary for one sandbox audit INSERT_NEW; verify the exact governed scope and authenticated dispatch, not an inferred human approval.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "BOUNDED_TIMEOUT_GUARANTEED_EXIT",
  "scope": "Operación o espera sujeta a plazo, error o recuperación.",
  "groups": 4,
  "facts": {
   "operation_timeout_configured": {
    "timing": "antes de espera u operación",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "timeout_change_causally_supported": {
    "timing": "al alterar timeout",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The fixed audit-row action does not alter timeout configuration.",
    "producer": null
   },
   "guaranteed_exit_and_abandonment_valid": {
    "timing": "al diseñar salida o resolver estado abandonado",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Recovery/design boundary: E9 synchronous INSERT_NEW does not design a timeout exit or resolve abandoned execution. Failure is refused and recovery retains the obligation.",
    "producer": null
   },
   "retryability_and_literal_failure_valid": {
    "timing": "al clasificar fallo o reintentar",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Recovery boundary: successful E9 ENTER/COMPLETE do not classify failure or authorize retries. Failed effects remain subject to recovery and literal error handling.",
    "producer": null
   }
  }
 },
 {
  "rule": "CANONICAL_OPERATION_CLOCK",
  "scope": "Operación con vigencia, vencimiento o umbral temporal.",
  "groups": 4,
  "facts": {
   "operation_clock_consistent": {
    "timing": "al resolver vigencia de la operación",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "same_transaction_visibility_valid": {
    "timing": "al publicar y resolver vigencia en transacción",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 does not publish normative versions; the migration retains publication visibility checks.",
    "producer": null
   },
   "temporal_threshold_boundary_tested": {
    "timing": "al probar umbral de tiempo",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Temporal boundary testing belongs to separate validation, not this writer.",
    "producer": null
   },
   "real_deadline_under_lock_verified": {
    "timing": "al autorizar efecto con deadline bajo lock",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "CAPABILITY_PREFLIGHT_OBSERVED",
  "scope": "Trabajo dependiente de herramienta, recurso o canal.",
  "groups": 3,
  "facts": {
   "capability_target_and_action_resolved": {
    "timing": "al descubrir acción y recurso",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "capability_preflight_observed": {
    "timing": "antes de trabajo dependiente",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "capability_failure_causality_scoped": {
    "timing": "ante fallo de capacidad",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Failure boundary: successful E9 ENTER/COMPLETE are not capability-failure classification. Failure refuses the typed writer and requires recovery.",
    "producer": null
   }
  }
 },
 {
  "rule": "CAUSAL_EXPERIMENT_BEFORE_REPAIR",
  "scope": "Reparación cuando causa o solución requiere acreditación.",
  "groups": 3,
  "facts": {
   "repair_hypothesis_and_first_cause_evidenced": {
    "timing": "antes de reparar causa no demostrada",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN records one audit run; it does not diagnose, propose or apply a repair. Governed repair remains a separate operation.",
    "producer": null
   },
   "repair_proposed_change_causally_supported": {
    "timing": "antes de modificar",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN records one audit run; it does not diagnose, propose or apply a repair. Governed repair remains a separate operation.",
    "producer": null
   },
   "repair_causal_regression_readback": {
    "timing": "después de corrección",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN records one audit run; it does not diagnose, propose or apply a repair. Governed repair remains a separate operation.",
    "producer": null
   }
  }
 },
 {
  "rule": "CONTENT_FINDING_NONBLOCKING_FLOW",
  "scope": "Diagnóstico con defectos, bloqueos o trabajo independiente.",
  "groups": 4,
  "facts": {
   "flow_error_vs_content_distinguished": {
    "timing": "al clasificar hallazgo",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The fixed typed write does not classify findings in evaluated content; repair and evaluation retain that obligation.",
    "producer": null
   },
   "eligible_independent_steps_continue": {
    "timing": "cuando quedan unidades independientes elegibles",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The exact contract contains one REGISTER_RUN action, not a dispatcher selecting independent work units; continuation remains governed by the parent operation.",
    "producer": null
   },
   "material_acceptance_gate_preserved": {
    "timing": "al decidir promoción, efecto o aceptación",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact admitted dispatch, typed SQL boundary or current normative acceptance gate; not native model or human identity.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "local_blocker_effective_scope_valid": {
    "timing": "al declarar o reconciliar bloqueo",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The typed writer does not declare, reconcile or remove a blocker; D07 and the owning operation retain that authority.",
    "producer": null
   }
  }
 },
 {
  "rule": "CONTEXT_BUDGET_JIT",
  "scope": "Resolución, distribución y reanudación de contexto de operación.",
  "groups": 3,
  "facts": {
   "context_policy_pin_valid": {
    "timing": "al resolver y fijar políticas",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The single typed REGISTER_RUN mutation consumes the sealed occurrence and fixed row descriptor; it does not compile, distribute, resume or hydrate a model context capsule. The governed context compiler retains its own budget and policy obligations.",
    "producer": null
   },
   "context_budget_compliant": {
    "timing": "antes de distribuir o reanudar contexto",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The single typed REGISTER_RUN mutation consumes the sealed occurrence and fixed row descriptor; it does not compile, distribute, resume or hydrate a model context capsule. The governed context compiler retains its own budget and policy obligations.",
    "producer": null
   },
   "context_minimum_jit_valid": {
    "timing": "al seleccionar material o resolver detalle",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The single typed REGISTER_RUN mutation consumes the sealed occurrence and fixed row descriptor; it does not compile, distribute, resume or hydrate a model context capsule. The governed context compiler retains its own budget and policy obligations.",
    "producer": null
   }
  }
 },
 {
  "rule": "CONTINUOUS_EXECUTION_ENFORCEMENT",
  "scope": "Ejecución autorizada y su continuidad, incluyendo retorno y tarea programada.",
  "groups": 3,
  "facts": {
   "next_eligible_step_dispatched": {
    "timing": "cuando existe siguiente paso elegible",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_execution_facts_v1"
   },
   "authorized_executor_and_resume_bound": {
    "timing": "al resolver ejecutor, espera externa o reanudación",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Technical continuation requires exact authenticated admitted caller, canonical dispatch, owner pin, claim readback, live lease and fence, same execution and exact effect guard. Native provider/session provenance remains independently mandatory.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "terminal_or_blocker_claim_valid": {
    "timing": "al afirmar cierre o bloqueo terminal",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Parent closure boundary: E9 COMPLETE records a step effect, not parent terminal return or blocker claim. Closure retains the obligation.",
    "producer": null
   }
  }
 },
 {
  "rule": "DATABASE_ACCESS_ISOLATION",
  "scope": "Diseño, cambio o verificación de acceso a BD.",
  "groups": 3,
  "facts": {
   "database_effective_grants_minimal": {
    "timing": "al definir o usar permisos efectivos",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "database_tenant_boundary_verified": {
    "timing": "si existe frontera multi-tenant",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Single-domain, fixed audit-marker INSERT_NEW only: the target policy has no tenant-data action, tenant-specific selector or business-data effect. The governed declaration explicitly excludes cross-domain and business effects; multi-tenant access controls remain due on tenant-data operations.",
    "producer": null
   },
   "database_immutable_ledger_protected": {
    "timing": "si el objeto es ledger declarado inmutable",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "DERIVED_RELATION_SINGLE_SOURCE",
  "scope": "Diseño de relación, persistencia derivable o identidad repetida.",
  "groups": 3,
  "facts": {
   "relation_canonical_source_unique": {
    "timing": "al elegir fuente",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The writer uses the fixed registered audit relation, not a source-selection or relation-design operation.",
    "producer": null
   },
   "relation_derived_not_duplicated": {
    "timing": "al diseñar relación o persistencia auxiliar",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The fixed existing audit relation is not designed or supplemented by a new derived relation.",
    "producer": null
   },
   "duplicate_identity_semantic_conflict_resolved": {
    "timing": "ante identidad estable repetida",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "DURABLE_GIT_SUPABASE_PERSISTENCE",
  "scope": "Persistencia o traspaso de artefacto y estado operativo.",
  "groups": 3,
  "facts": {
   "durable_artifact_and_state_bound": {
    "timing": "al persistir artefacto y estado",
    "type": "boolean",
    "phase": "POST",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "durable_readback_verified": {
    "timing": "al afirmar cierre durable",
    "type": "boolean",
    "phase": "POST",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "durable_handoff_independent_local_storage": {
    "timing": "al traspasar o recuperar",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 persists its exact receipt; this one writer does not transfer or recover an artifact handoff.",
    "producer": null
   }
  }
 },
 {
  "rule": "DURABLE_RECOVERY_SINGLE_WRITER",
  "scope": "Tarea con efecto, claim, recuperación o cierre por fallo.",
  "groups": 3,
  "facts": {
   "recovery_single_writer_idempotent": {
    "timing": "antes de ejecutar efecto o reclamar",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "recovery_cursor_and_revision_valid": {
    "timing": "al recuperar o elegir sucesora",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_execution_facts_v1"
   },
   "recovery_timeout_terminal_valid": {
    "timing": "ante timeout o abandono y al declarar salida",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Recovery boundary: successful E9 write/replay does not resolve timeout or abandon execution; fence rejects expired claims.",
    "producer": null
   }
  }
 },
 {
  "rule": "EFFECTIVE_VERDICT_TRANSITIVE_INVALIDATION",
  "scope": "Lectura de veredicto efectivo, cambio material o invalidación.",
  "groups": 3,
  "facts": {
   "effective_verdict_current_evidence": {
    "timing": "al usar veredicto",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_execution_facts_v1"
   },
   "invalidation_material_graph_propagated": {
    "timing": "ante cambio material de dependencia",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The audit-row action does not change the dependency graph of verdicts.",
    "producer": null
   },
   "invalidated_history_preserved": {
    "timing": "al invalidar o revalidar",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The audit-row action does not invalidate or rewrite verdict history.",
    "producer": null
   }
  }
 },
 {
  "rule": "EKB_PREVENTION_CLOSURE",
  "scope": "Inicio de ejecución y cierre de bloque con errores.",
  "groups": 2,
  "facts": {
   "ekb_preflight_relevant_valid": {
    "timing": "antes de ejecutar",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Resolve the occurrence-bound preventive controls from the existing context read log, active PRE_EKB_GATE policy, actual gate executions and independently verified control receipts.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "ekb_error_learning_receipt_valid": {
    "timing": "al cerrar bloque con error nuevo o recurrente",
    "type": "boolean",
    "phase": "OUT",
    "reason": "EKB failure closure boundary: successful E9 ENTER/COMPLETE do not close a block with new or recurrent error. The owner retains learning obligation on failures.",
    "producer": null
   }
  }
 },
 {
  "rule": "EVIDENCE_ENVELOPE_INTEGRITY",
  "scope": "Acreditación, transporte o uso de evidencia.",
  "groups": 5,
  "facts": {
   "evidence_canonical_digest_verified": {
    "timing": "al verificar envelope",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "evidence_identity_and_status_coherent": {
    "timing": "al usar evidencia para decisión",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "evidence_material_transport_verified": {
    "timing": "al transferir o recibir artefacto",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "test_receipt_mode_and_failure_preserved": {
    "timing": "al interpretar recibo de prueba",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The effect receipt is not a test receipt; test-receipt controls remain due in validation.",
    "producer": null
   },
   "causal_lineage_and_execution_layers_proven": {
    "timing": "al acreditar procedencia y ejecución",
    "type": "boolean",
    "phase": "POST",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "FROZEN_OBLIGATION_COVERAGE",
  "scope": "Definición y evaluación del universo de controles.",
  "groups": 3,
  "facts": {
   "coverage_universe_canonical_frozen": {
    "timing": "antes de evaluar",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "coverage_mapping_and_residual_valid": {
    "timing": "al reconciliar cobertura",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "coverage_exclusions_authorized": {
    "timing": "al excluir requisito",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "GOVERNED_ACTIVATION_CUTOVER",
  "scope": "Activación, binding o retiro de control reemplazado.",
  "groups": 4,
  "facts": {
   "activation_scope_and_authority_valid": {
    "timing": "antes de habilitar efecto",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN consumes an admitted contract; it does not activate, replace or retire a capability. The separate governed activation retains those prerequisites.",
    "producer": null
   },
   "activation_live_consumer_evidence_valid": {
    "timing": "antes de activar consumidor",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN consumes an admitted contract; it does not activate, replace or retire a capability. The separate governed activation retains those prerequisites.",
    "producer": null
   },
   "cutover_predecessor_retirement_safe": {
    "timing": "al retirar predecesor",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN consumes an admitted contract; it does not activate, replace or retire a capability. The separate governed activation retains those prerequisites.",
    "producer": null
   },
   "replacement_capability_preservation_real_e2e": {
    "timing": "al acreditar reemplazo efectivo",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN consumes an admitted contract; it does not activate, replace or retire a capability. The separate governed activation retains those prerequisites.",
    "producer": null
   }
  }
 },
 {
  "rule": "GOVERNED_SINGLE_WRITE_ROUTE",
  "scope": "Escritura gobernada, tarea/PR o migración y merge.",
  "groups": 8,
  "facts": {
   "canonical_write_route_valid": {
    "timing": "al resolver writer",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "migration_train_exclusive_valid": {
    "timing": "antes de encolar Train",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The writer neither enqueues nor invokes Merge Train.",
    "producer": null
   },
   "merge_tracking_exact_identity": {
    "timing": "al seguir merge",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The writer has no merge-tracking action.",
    "producer": null
   },
   "canonical_task_identity_owner_unique": {
    "timing": "antes de crear tarea, issue o PR",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The action records a sandbox run; it does not create a task, issue or PR.",
    "producer": null
   },
   "canonical_write_effect_scope_attested": {
    "timing": "antes de efecto de escritura",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "migration_naming_and_applied_recovery_valid": {
    "timing": "al nombrar migración o recuperar aplicada",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The sandbox audit writer does not name or recover a migration.",
    "producer": null
   },
   "mutation_target_explicit_and_read_only_preserved": {
    "timing": "antes de mutar superficie",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_execution_facts_v1"
   },
   "admitted_train_head_immutable": {
    "timing": "desde admisión hasta merge",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The sandbox audit writer does not admit or merge a GitHub Train head.",
    "producer": null
   }
  }
 },
 {
  "rule": "GROUNDED_JUDGMENT_EVIDENCE",
  "scope": "Juicio o afirmación de comportamiento de prueba.",
  "groups": 3,
  "facts": {
   "judgment_exact_subject_and_evidence_valid": {
    "timing": "antes de emitir juicio",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The E9 writer calculates a runtime decision and persists an effect receipt; it does not issue a normative judge verdict or a claim about test behavior. Normative judgments and PG17 claims remain separate.",
    "producer": null
   },
   "judgment_provenance_quality_separate": {
    "timing": "al interpretar procedencia y calidad",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The E9 writer calculates a runtime decision and persists an effect receipt; it does not issue a normative judge verdict or a claim about test behavior. Normative judgments and PG17 claims remain separate.",
    "producer": null
   },
   "test_claim_control_specific_valid": {
    "timing": "al afirmar resultado de prueba",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The E9 writer calculates a runtime decision and persists an effect receipt; it does not issue a normative judge verdict or a claim about test behavior. Normative judgments and PG17 claims remain separate.",
    "producer": null
   }
  }
 },
 {
  "rule": "INCREMENTAL_REUSE_FOCUSED_REPAIR",
  "scope": "Reutilización, cambio incremental o reparación.",
  "groups": 3,
  "facts": {
   "reuse_compatibility_valid": {
    "timing": "al seleccionar material existente",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "repair_scope_impact_valid": {
    "timing": "antes de reparar y reevaluar delta",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The action does not repair an artifact or modify approval scope.",
    "producer": null
   },
   "reused_approval_currentness_valid": {
    "timing": "al reutilizar aprobación",
    "type": "boolean",
    "phase": "POST",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "INSTANCE_CONFIG_NO_HARDCODE",
  "scope": "Diseño de componente común, parámetro o destino ambiental.",
  "groups": 5,
  "facts": {
   "thresholds_from_canonical_config": {
    "timing": "al resolver umbral o valor de instancia",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "engine_instance_neutral": {
    "timing": "al construir motor compartido",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The action does not build a shared engine.",
    "producer": null
   },
   "instance_parity_test_valid": {
    "timing": "al modificar motor compartido",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The action does not modify or test a shared engine.",
    "producer": null
   },
   "environment_destinations_canonical": {
    "timing": "al resolver destino",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "shared_component_ownership_scope_valid": {
    "timing": "al definir o cambiar componente común",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The action consumes the registered writer and does not define or change a shared component.",
    "producer": null
   }
  }
 },
 {
  "rule": "ISOLATED_THREAD_TRANSPORT",
  "scope": "Transporte entre hilos o pasos con riesgo de referencia mutable.",
  "groups": 3,
  "facts": {
   "thread_queue_and_stop_valid": {
    "timing": "al coordinar hilos o cerrar cola",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN is a synchronous typed SQL call, not a thread-queue coordinator or closer.",
    "producer": null
   },
   "step_value_isolation_valid": {
    "timing": "al transferir dato entre pasos",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "transport_no_loss_verified": {
    "timing": "al acreditar conservación y aislamiento",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "LEAST_PRIVILEGE_EXECUTION_BOUNDARY",
  "scope": "Selección de herramienta, comando o efecto autorizado.",
  "groups": 3,
  "facts": {
   "execution_effect_authority_scoped": {
    "timing": "antes de producir efecto",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "execution_environment_minimal_isolated": {
    "timing": "antes de ejecutar comando o código",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Exact admitted dispatch, typed SQL boundary or current normative acceptance gate; not native model or human identity.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "secret_and_safety_boundary_preserved": {
    "timing": "al usar o transportar credenciales y resultados",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Verify the sealed credential-free transport envelope and application role boundary, fixed SQL invoker and persisted reservation; do not infer native provenance.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "LIVE_RULE_REFERENCE_REPLACEMENT",
  "scope": "Promoción, modificación, reemplazo o retiro de regla.",
  "groups": 3,
  "facts": {
   "live_rule_dependencies_valid": {
    "timing": "antes de promover o cambiar referencias",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered single-row writer neither promotes nor replaces nor retires rules; those controls remain in the separate normative migration.",
    "producer": null
   },
   "replacement_coverage_and_trace_valid": {
    "timing": "al sustituir identidad",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered single-row writer neither promotes nor replaces nor retires rules; those controls remain in the separate normative migration.",
    "producer": null
   },
   "retirement_consumer_verified": {
    "timing": "antes de retirar regla o control anterior",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered single-row writer neither promotes nor replaces nor retires rules; those controls remain in the separate normative migration.",
    "producer": null
   }
  }
 },
 {
  "rule": "LOTIZATION_DURABLE_HANDOFF",
  "scope": "Trabajo extenso, cierre de lote o recuperación de checkpoint.",
  "groups": 3,
  "facts": {
   "lot_scope_and_evidence_valid": {
    "timing": "al definir lote y comprobar evidencia",
    "type": "boolean",
    "phase": "OUT",
    "reason": "One fixed audit-row mutation is not a lot definition, lot handoff or checkpoint-recovery operation; execution and effect receipts remain required.",
    "producer": null
   },
   "lot_durable_cursor_current": {
    "timing": "al guardar o recuperar checkpoint",
    "type": "boolean",
    "phase": "OUT",
    "reason": "One fixed audit-row mutation is not a lot definition, lot handoff or checkpoint-recovery operation; execution and effect receipts remain required.",
    "producer": null
   },
   "lot_dependency_and_rediscovery_valid": {
    "timing": "antes de continuar lote dependiente o redescubrir",
    "type": "boolean",
    "phase": "OUT",
    "reason": "One fixed audit-row mutation is not a lot definition, lot handoff or checkpoint-recovery operation; execution and effect receipts remain required.",
    "producer": null
   }
  }
 },
 {
  "rule": "NATIVE_EXECUTOR_PROVENANCE",
  "scope": "Ejecución seleccionada como nativa; antes de ejecutar y al registrar recibo.",
  "groups": 5,
  "facts": {
   "native_executor_mode": {
    "timing": "al comprobar par nativo modo/proveedor",
    "type": "text",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_execution_facts_v1"
   },
   "native_executor_provider": {
    "timing": "al comprobar par nativo modo/proveedor",
    "type": "text",
    "phase": "BOTH",
    "reason": "Read the declared provider from the exact current execution and its operation revision; native authenticity remains a separate mandatory obligation.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "native_session_current": {
    "timing": "al ejecutar o reanudar conversación propietaria",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1",
    "requires_qualified_native_issuer": true,
    "residual_evidence_required": "Native conversation owner and current session require exact independent evidence. Require the independently authorized issuer and exact occurrence-bound Ledger receipt."
   },
   "native_provenance_valid": {
    "timing": "al acreditar procedencia real",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1",
    "requires_qualified_native_issuer": true,
    "residual_evidence_required": "OIDC authenticates transport, not model/provider provenance. Require the independently authorized issuer and exact occurrence-bound Ledger receipt."
   },
   "native_remote_fallback_used": {
    "timing": "al seleccionar o sustituir ejecutor nativo",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1",
    "requires_qualified_native_issuer": true,
    "residual_evidence_required": "Declared mode cannot prove absence of remote fallback. Require the independently authorized issuer and exact occurrence-bound Ledger receipt."
   },
   "native_execution_bound": {
    "timing": "al vincular ejecución y recibo a request/etapa",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "OPERATION_TERMINAL_READBACK",
  "scope": "Transición de estado, promoción o afirmación de cierre.",
  "groups": 3,
  "facts": {
   "operation_lifecycle_layers_valid": {
    "timing": "al interpretar transición y estados",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_execution_facts_v1"
   },
   "operation_terminal_readback_valid": {
    "timing": "al declarar cierre",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 step completion is not operation closure; canonical terminal operation readback remains due at the closing stage.",
    "producer": null
   },
   "operation_applicable_promotion_valid": {
    "timing": "al promover cuando corresponda",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 runtime is not normative promotion; the migration retains promotion gates.",
    "producer": null
   }
  }
 },
 {
  "rule": "OPTIMIZATION_GATES_PARITY",
  "scope": "Cambio de runtime o activación de fast/batch/cache.",
  "groups": 3,
  "facts": {
   "optimized_route_gate_parity": {
    "timing": "antes de activar ruta optimizada",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered writer has one canonical route. Idempotent effect replay is not activation of a fast, batch or cache optimization; optimization controls remain due when runtime changes.",
    "producer": null
   },
   "optimization_measurement_real_comparable": {
    "timing": "al afirmar mejora real",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered writer has one canonical route. Idempotent effect replay is not activation of a fast, batch or cache optimization; optimization controls remain due when runtime changes.",
    "producer": null
   },
   "optimization_reuse_currentness_valid": {
    "timing": "al reutilizar cache o resultado",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered writer has one canonical route. Idempotent effect replay is not activation of a fast, batch or cache optimization; optimization controls remain due when runtime changes.",
    "producer": null
   }
  }
 },
 {
  "rule": "ORDERED_IDEMPOTENT_CALLBACK",
  "scope": "Callback, dispatch asíncrono o evento secuenciado.",
  "groups": 5,
  "facts": {
   "callback_identity_and_timeout_valid": {
    "timing": "al registrar callback o espera",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The fixed synchronous SQL writer does not register or await a callback.",
    "producer": null
   },
   "event_sequence_enforced": {
    "timing": "al recibir evento secuenciado",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The fixed INSERT_NEW is not a sequenced callback event stream; reservation and occurrence checks remain required.",
    "producer": null
   },
   "pending_events_drain_valid": {
    "timing": "al completar precedente con eventos pendientes",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The exact E9 action does not drain a sequenced event queue.",
    "producer": null
   },
   "async_dispatch_ack_correlated": {
    "timing": "al acreditar dispatch",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "async_upstream_output_materialized": {
    "timing": "antes de consumir salida upstream",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact admitted dispatch, typed SQL boundary or current normative acceptance gate; not native model or human identity.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "PARENT_CHILD_RETURN_JOIN",
  "scope": "Invocación hija, retorno de control o cierre coordinado.",
  "groups": 3,
  "facts": {
   "parent_child_binding_valid": {
    "timing": "al invocar hijo y vincular contexto",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "child_return_and_receipt_valid": {
    "timing": "al retornar hijo completado",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 completes the effect step, not the child operation or return to parent.",
    "producer": null
   },
   "parent_join_closure_valid": {
    "timing": "cuando se pretende cerrar padre con join",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 does not evaluate or close a parent join.",
    "producer": null
   }
  }
 },
 {
  "rule": "SCHEDULED_AUTOMATION_LIVENESS",
  "scope": "Inicio, ejecución, suspensión o cierre de automatización autorizada.",
  "groups": 5,
  "facts": {
   "schedule_preservation_authorized": {
    "timing": "al mantener o suspender programación",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN is a single sandbox audit row mutation, not a scheduler task start, scheduled checkpoint, productivity report, backlog exhaustion decision or scheduler state change; the scheduler contract keeps these obligations.",
    "producer": null
   },
   "safe_work_exhaustion_evidenced": {
    "timing": "al pretender cierre o suspensión por agotamiento",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN is a single sandbox audit row mutation, not a scheduler task start, scheduled checkpoint, productivity report, backlog exhaustion decision or scheduler state change; the scheduler contract keeps these obligations.",
    "producer": null
   },
   "run_material_work_attribution_valid": {
    "timing": "al reportar trabajo de corrida",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN is a single sandbox audit row mutation, not a scheduler task start, scheduled checkpoint, productivity report, backlog exhaustion decision or scheduler state change; the scheduler contract keeps these obligations.",
    "producer": null
   },
   "scheduled_start_checkpoint_bound": {
    "timing": "antes de cambio material si contrato exige inicio durable",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN is a single sandbox audit row mutation, not a scheduler task start, scheduled checkpoint, productivity report, backlog exhaustion decision or scheduler state change; the scheduler contract keeps these obligations.",
    "producer": null
   },
   "scheduler_mutation_scope_authorized": {
    "timing": "antes de cambiar scheduler",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN is a single sandbox audit row mutation, not a scheduler task start, scheduled checkpoint, productivity report, backlog exhaustion decision or scheduler state change; the scheduler contract keeps these obligations.",
    "producer": null
   }
  }
 },
 {
  "rule": "SCHEMA_FIRST_DURABLE_READBACK",
  "scope": "Inspección de objeto y verificación de efecto de BD.",
  "groups": 3,
  "facts": {
   "schema_inspection_current": {
    "timing": "antes de consultar objeto no revisado",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "query_result_not_hidden": {
    "timing": "al interpretar consulta o error",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "row_effect_readback_valid": {
    "timing": "después del último writer",
    "type": "boolean",
    "phase": "POST",
    "reason": "Published terminal/readback timing; ENTER precedes the effect.",
    "producer": null
   }
  }
 },
 {
  "rule": "SOURCE_AUTHORITY_RESOLUTION",
  "scope": "Resolución y uso de fuente operativa, soporte visual o artefacto existente. Los controles condicionales también requieren acreditar positivamente su no aplicación según la regla fuente; ausencia o falla de evidencia no equivale a exclusión.",
  "groups": 7,
  "facts": {
   "source_authority_supabase": {
    "timing": "antes de usar fuente como autoridad",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "source_canonical_resolution_valid": {
    "timing": "al resolver fuente canónica",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Resolve the actual E9 source through active canonical policy, classified operation registry and exact admitted PINNED revision; no external hydration or fallback in the typed SQL path. Keep conditional source controls due.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "source_family_classified": {
    "timing": "antes de hidratar fuente",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Resolve the actual E9 source through active canonical policy, classified operation registry and exact admitted PINNED revision; no external hydration or fallback in the typed SQL path. Keep conditional source controls due.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "source_fallback_controlled": {
    "timing": "si se necesita fallback; si no corresponde, acreditar positivamente la no aplicación dentro del mismo control según el contrato de fuente, no omitirlo por ausencia de dato.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Resolve the actual E9 source through active canonical policy, classified operation registry and exact admitted PINNED revision; no external hydration or fallback in the typed SQL path. Keep conditional source controls due.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "source_repository_binding_valid": {
    "timing": "si se usa GitHub como implementación; si no corresponde, acreditar positivamente la no aplicación dentro del mismo control según el contrato de fuente, no omitirlo por ausencia de dato.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Resolve the actual E9 source through active canonical policy, classified operation registry and exact admitted PINNED revision; no external hydration or fallback in the typed SQL path. Keep conditional source controls due.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "source_visual_support_valid": {
    "timing": "si se usa soporte visual; si no corresponde, acreditar positivamente la no aplicación dentro del mismo control según el contrato de fuente, no omitirlo por ausencia de dato.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Resolve the actual E9 source through active canonical policy, classified operation registry and exact admitted PINNED revision; no external hydration or fallback in the typed SQL path. Keep conditional source controls due.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "source_existing_artifact_valid": {
    "timing": "en EVALUATE_EXISTING o REMEDIATE_EXISTING; si no corresponde, acreditar positivamente la no aplicación dentro del mismo control según el contrato de fuente, no omitirlo por ausencia de dato.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Resolve the actual E9 source through active canonical policy, classified operation registry and exact admitted PINNED revision; no external hydration or fallback in the typed SQL path. Keep conditional source controls due.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "SQL_EFFECT_SINGLE_INVOCATION",
  "scope": "Invocación de función SQL con efecto o mutación secuencial.",
  "groups": 3,
  "facts": {
   "sql_effect_invocation_isolated": {
    "timing": "antes de invocar función con efecto",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "sql_effect_cardinality_verified": {
    "timing": "después de invocar efecto",
    "type": "boolean",
    "phase": "POST",
    "reason": "Published terminal/readback timing; ENTER precedes the effect.",
    "producer": null
   },
   "sql_same_row_mutation_statement_valid": {
    "timing": "al modificar misma fila secuencialmente",
    "type": "boolean",
    "phase": "POST",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "STAGE_APPROPRIATE_GENERIC_CONTRACT",
  "scope": "Construcción y consumo de contratos compartidos, admisión, prueba y efecto según etapa, clase, dominio y entorno.",
  "groups": 3,
  "facts": {
   "generic_contract_authority_valid": {
    "timing": "Al resolver operación, destino, invocador, acciones, límites y autoridad vigente antes del efecto; no inferir permiso por estado, RLS o lectura histórica; separar solo lectura de escritura.",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "stage_evidence_applicable": {
    "timing": "Al exigir evidencia de etapa y clase; admitir sandbox expresamente autorizado sin exigir producción ni candidato futuro; bloquear únicamente el efecto dependiente.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "cross_class_control_valid": {
    "timing": "Al probar clases y dominios aplicables: admisión positiva por etapa y dominio, rechazo de ausencia o cruce de autoridad, frontera de producción preservada y reutilización de infraestructura, configuración y escritores existentes.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Cross-class and domain testing belongs to separate validation; E9 must still pass scope and authority gates.",
    "producer": null
   }
  }
 },
 {
  "rule": "UNBIASED_E2E_MUTATION_ORACLE",
  "scope": "Diseño y ejecución de pruebas E2E, negativos o mutaciones exigibles.",
  "groups": 6,
  "facts": {
   "e2e_input_unbiased_valid": {
    "timing": "al preparar E2E",
    "type": "boolean",
    "phase": "OUT",
    "reason": "This event is the sandbox audit-row effect, not preparation or execution of a test oracle; PG17 and separate validation retain all test obligations.",
    "producer": null
   },
   "negative_asserts_exact_control": {
    "timing": "al ejecutar negativo",
    "type": "boolean",
    "phase": "OUT",
    "reason": "This event is the sandbox audit-row effect, not preparation or execution of a test oracle; PG17 and separate validation retain all test obligations.",
    "producer": null
   },
   "mutation_oracle_valid": {
    "timing": "al afirmar resistencia al contraejemplo por mutación",
    "type": "boolean",
    "phase": "OUT",
    "reason": "This event is the sandbox audit-row effect, not preparation or execution of a test oracle; PG17 and separate validation retain all test obligations.",
    "producer": null
   },
   "negative_fixture_baseline_precondition_valid": {
    "timing": "antes de negativo",
    "type": "boolean",
    "phase": "OUT",
    "reason": "This event is the sandbox audit-row effect, not preparation or execution of a test oracle; PG17 and separate validation retain all test obligations.",
    "producer": null
   },
   "oracle_independence_and_protection_as_required": {
    "timing": "cuando contrato exige oráculo independiente u oculto",
    "type": "boolean",
    "phase": "OUT",
    "reason": "This event is the sandbox audit-row effect, not preparation or execution of a test oracle; PG17 and separate validation retain all test obligations.",
    "producer": null
   },
   "test_assertions_null_and_cardinality_fail_closed": {
    "timing": "al definir y ejecutar aserción",
    "type": "boolean",
    "phase": "OUT",
    "reason": "This event is the sandbox audit-row effect, not preparation or execution of a test oracle; PG17 and separate validation retain all test obligations.",
    "producer": null
   }
  }
 },
 {
  "rule": "ZERO_COST_ONLY",
  "scope": "Antes de cada invocación de runtime operativo de perfiles: los seis hechos se evalúan en una sola obligación indivisible. No se admite invocación por cumplimiento parcial, evidencia ausente ni fallback pagado.",
  "groups": 1,
  "facts": {
   "atestacion_requerida_disponible": {
    "timing": "Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered SQL-only audit-row writer has an exact fixed target and no profile runtime invocation. The six indivisible facts remain due before any profile runtime invocation; ZERO_COST_ONLY remains required for the sandbox plan.",
    "producer": null
   },
   "bypass_generador": {
    "timing": "Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered SQL-only audit-row writer has an exact fixed target and no profile runtime invocation. The six indivisible facts remain due before any profile runtime invocation; ZERO_COST_ONLY remains required for the sandbox plan.",
    "producer": null
   },
   "costo_cero_acreditado": {
    "timing": "Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered SQL-only audit-row writer has an exact fixed target and no profile runtime invocation. The six indivisible facts remain due before any profile runtime invocation; ZERO_COST_ONLY remains required for the sandbox plan.",
    "producer": null
   },
   "evidencia_sustituta": {
    "timing": "Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered SQL-only audit-row writer has an exact fixed target and no profile runtime invocation. The six indivisible facts remain due before any profile runtime invocation; ZERO_COST_ONLY remains required for the sandbox plan.",
    "producer": null
   },
   "openai_api_live": {
    "timing": "Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered SQL-only audit-row writer has an exact fixed target and no profile runtime invocation. The six indivisible facts remain due before any profile runtime invocation; ZERO_COST_ONLY remains required for the sandbox plan.",
    "producer": null
   },
   "runtime_real_autorizado": {
    "timing": "Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered SQL-only audit-row writer has an exact fixed target and no profile runtime invocation. The six indivisible facts remain due before any profile runtime invocation; ZERO_COST_ONLY remains required for the sandbox plan.",
    "producer": null
   }
  }
 }
]'::jsonb) LOOP
   SELECT * INTO STRICT exclusion_rule0 FROM plataforma.nucleo_regla_versiones
    WHERE regla=review0->>'rule' AND estado='PUBLICADA' AND vigente_hasta IS NULL
     AND efecto='BLOQUEAR' AND ficha#>>'{aplicabilidad,binding_state}'='UNBOUND'
     AND ficha#>>'{aplicabilidad,scope_semantic}'=review0->>'scope';
   SELECT jsonb_object_agg(req->>'fact_code',jsonb_build_object('timing',req->>'when_due_semantic','type',req->>'value_type'))
   INTO observed_timing0 FROM jsonb_array_elements(exclusion_rule0.ficha#>'{aplicabilidad,groups}') g
   CROSS JOIN LATERAL jsonb_array_elements(g->'requirements') req;
   SELECT jsonb_object_agg(key,jsonb_build_object('timing',value->>'timing','type',value->>'type'))
   INTO expected_timing0 FROM jsonb_each(review0->'facts');
   IF observed_timing0 IS DISTINCT FROM expected_timing0 OR
      jsonb_array_length(exclusion_rule0.ficha#>'{aplicabilidad,groups}')<>(review0->>'groups')::int
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_rule0.regla||': E9 reviewed catalog drift';END IF;
   review_count0:=review_count0+1;
   FOR exclusion_group0 IN SELECT value FROM jsonb_array_elements(exclusion_rule0.ficha#>'{aplicabilidad,groups}') LOOP
    IF jsonb_array_length(exclusion_group0->'required_facts')<>jsonb_array_length(exclusion_group0->'requirements')
      OR jsonb_array_length(exclusion_group0->'required_facts')=0
    THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_rule0.regla||': incomplete reviewed group';END IF;
    FOR exclusion_fact0 IN SELECT value FROM jsonb_array_elements_text(exclusion_group0->'required_facts') LOOP
     review_fact0:=review0#>ARRAY['facts',exclusion_fact0];
     IF review_fact0 IS NULL OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h
       WHERE h.codigo=exclusion_fact0 AND h.tipo_dato=review_fact0->>'type')
     THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_fact0||': reviewed fact type drift';END IF;
     review_disposition0:=CASE WHEN review_fact0->>'phase'='OUT'
       OR (review_fact0->>'phase'='PRE' AND action0='COMPLETE')
       OR (review_fact0->>'phase'='POST' AND action0='ENTER') THEN 'NOT_DUE' ELSE 'APPLICABLE_DUE' END;
     IF review_disposition0='NOT_DUE' THEN
      IF refs0 ? exclusion_fact0 OR (applicability0 ? exclusion_fact0 AND
          applicability0#>>ARRAY[exclusion_fact0,'disposition'] IS DISTINCT FROM 'NOT_DUE')
      THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_fact0||': conflicting reviewed exclusion';END IF;
      applicability0:=applicability0||jsonb_build_object(exclusion_fact0,jsonb_build_object(
       'disposition','NOT_DUE','reason',review_fact0->>'reason',
       'exclusion_basis',jsonb_build_object('rule',exclusion_rule0.regla,'version',exclusion_rule0.version,
        'package_digest',plataforma.nucleo_hash_paquete_v1(exclusion_rule0.regla,exclusion_rule0.version),
        'condition_path',exclusion_group0->'condition_path','policy_sha256',policy_digest0)));
      review_out0:=review_out0+1;
     ELSE
      IF applicability0 ? exclusion_fact0 AND
        applicability0#>>ARRAY[exclusion_fact0,'disposition'] IS DISTINCT FROM 'APPLICABLE_DUE'
      THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_fact0||': conflicting reviewed obligation';END IF;
      applicability0:=applicability0||jsonb_build_object(exclusion_fact0,jsonb_build_object(
       'disposition','APPLICABLE_DUE','reason',review_fact0->>'reason')
       ||CASE WHEN review_fact0 ? 'residual_evidence_required' THEN jsonb_build_object(
        'residual_evidence_required',review_fact0->'residual_evidence_required') ELSE '{}'::jsonb END);
      review_due0:=review_due0+1;
      IF review_fact0->>'producer'='lf_execution_facts_v1' AND NOT refs0 ? exclusion_fact0 THEN
       IF to_regprocedure(step0.resolver_ref) IS DISTINCT FROM to_regprocedure('public.lf_execution_facts_v1(text,text)')
        OR position(quote_literal(exclusion_fact0) in pg_get_functiondef(to_regprocedure(step0.resolver_ref)))=0
       THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_fact0||': existing producer declaration drift';END IF;
       refs0:=refs0||jsonb_build_object(exclusion_fact0,'supabase://public/lf_execution_facts_v1#resolved/'||exclusion_fact0);
       resolved0:=resolved0||jsonb_build_object(exclusion_fact0,producer_sha0);
      END IF;
      IF review_fact0->>'producer'='lf_harness_prepare_fact_material_candidate_v1' AND NOT refs0 ? exclusion_fact0
        AND (review_fact0->'requires_qualified_native_issuer' IS DISTINCT FROM 'true'::jsonb OR native_issuer_count0=1) THEN
       IF position(quote_literal(exclusion_fact0) in pg_get_functiondef(terminal_producer0))=0
       THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_fact0||': material producer declaration drift';END IF;
       refs0:=refs0||jsonb_build_object(exclusion_fact0,'supabase://private/lf_harness_prepare_fact_material_candidate_v1#resolved/'||exclusion_fact0);
       resolved0:=resolved0||jsonb_build_object(exclusion_fact0,terminal_digest0);
      END IF;
      IF refs0 ? exclusion_fact0 THEN review_bound0:=review_bound0+1;
      ELSE review_gap0:=review_gap0+1;END IF;
     END IF;
    END LOOP;
   END LOOP;
  END LOOP;
  IF review_count0<>38 OR review_due0<>review_bound0+review_gap0
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Reviewed E9 catalog coverage drift';END IF;
  RAISE NOTICE 'D04_E9_CATALOG_REVIEW action=% rules=% due=% excluded=% declared_provider=% unresolved_provider=% effect_authority=false',
    action0,review_count0,review_due0,review_out0,review_bound0,review_gap0;



  SELECT resolver_id INTO STRICT digest0 FROM private.lf_evidence_resolver_registry_v1
   WHERE active AND provider='SUPABASE' AND trust_level='TRUSTED_PROVIDER_BOUND'
   AND verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST';
  outputs0:=jsonb_build_array(jsonb_build_object('output_code','SANDBOX_'||action0||'_READBACK',
   'resolver_id',digest0,'fact_resolver_refs',refs0,'fact_resolver_definition_sha256',resolved0)
   ||CASE WHEN action0='COMPLETE' THEN jsonb_build_object('source_action','ENTER') ELSE '{}'::jsonb END);
  events0:=events0||jsonb_build_array(jsonb_build_object('step_id',step_id0,'harness_action',action0,
   'event_code',em0.event_type,'event_contract_sha256',em0.contract_sha256,'step_contract_sha256',step_sha0,
   'producer_ref',step0.resolver_ref,'producer_definition_sha256',producer_sha0,
   'normative_outputs',outputs0,'normative_applicability',applicability0));
 END LOOP;
 code0:=base0.contract_code||'-D04-E9';
 decl0:=jsonb_build_object('operation_code',op0,'contract_code',code0,'contract_path',tr.target_path,
  'allowed',base0.allowed||jsonb_build_object('effect_class','SANDBOX_SCOPED_WRITE','authority_ceiling','CONTEXT_DECLARATION_ONLY',
   'prevention_preflight',jsonb_build_object('required_before_write',ekb_policy0,
    'policy_source_readback_sha256',private.lf_sha256_jsonb_v1(ekb_sources0),
    'policy_sha256',private.lf_sha256_jsonb_v1(ekb_policy0),
    'source_contract_attested',false,'occurrence_receipt_required',true,
    'effect_authority',false),
   'shared_evidence_sources',jsonb_build_object('operation_code','*',
    'EKB_PREVENTION_CLOSURE',jsonb_build_object('source_step_contract','PRE_EKB_GATE',
     'context_reader','public.lf_harness_context_read_v1(text,text,text[],text[])',
     'anchor','public.fn_lf_evidence_ledger_anchor_v1','material_resolver_definition_sha256',terminal_digest0,
     'requires_executed_control_evidence',true,'source_authority_granted',false),
    'NATIVE_EXECUTOR_PROVENANCE',jsonb_build_object('technical_execution_binding',true,
     'material_resolver_definition_sha256',terminal_digest0,'requires_independent_native_attestation',true,
     'native_runtime_attested',false,'source_authority_granted',false,
     'assurance_boundary',jsonb_build_object(
      'scope','ANY_AUTHORIZED_OPERATION',
      'operational_execution',jsonb_build_object('assurance_level','OPERATIONAL_EXECUTION_BOUND',
       'sources',jsonb_build_array('public.lf_execution_owner_declare_v1','public.lf_execution_facts_v1',
        'private.lf_execution_pins_v1','private.lf_orchestrator_dispatch_receipts_v1'),
       'facts',jsonb_build_array('native_execution_bound'),'provider_identity_proven',false),
      'documentary_readback',jsonb_build_object('assurance_level','DOCUMENTARY_READBACK_CONSISTENT',
       'validator','check_native_provenance_readback','provider_identity_proven',false),
      'native_provider_session',jsonb_build_object('assurance_level','NATIVE_PROVIDER_SESSION_ATTESTED',
       'facts',jsonb_build_array('native_provenance_valid','native_session_current','native_remote_fallback_used'),
       'requires_exact_occurrence',true,'requires_authorized_issuer',true,
       'judge_independence_is_separate',true,'effect_authority_granted',false)),
     'issuer_discovery',jsonb_build_object('interface_status','CANDIDATE_NOT_HOMOLOGATED','provider','GOVERNED_EXTERNAL','verification_method','NATIVE_PROVIDER_SESSION_ATTESTATION_V1',
      'qualified_issuer_count',native_issuer_count0,'resolver_id',CASE WHEN native_issuer_count0=1 THEN native_issuer_resolver0 END,
      'issuer_registration_performed',false,'independent_provider_readback_required',true,'signature_only_sufficient',false))),
   'technical_decision_boundary',jsonb_build_object('mode','TECHNICAL_CONTRACT_ONLY','human_decision_required',false,
   'scope','SANDBOX_ONLY','target_code','REGISTER_RUN_LF','action','REGISTER_RUN',
   'mutation_kind','INSERT_NEW','max_rows',1,'production_allowed',false,
   'normative_approval_substitution_allowed',false,'policy_sha256',policy_digest0),
   'tenant_boundary_model',jsonb_build_object('mode','SINGLE_DOMAIN_AUDIT_MARKER','domain_code',policy0->>'domain_code',
    'target_code','REGISTER_RUN_LF','action','REGISTER_RUN','tenant_data_allowed',false,'policy_sha256',policy_digest0),
   'lifecycle',jsonb_build_object('domain',prior0.allowed#>>'{lifecycle,domain}','version',(prior0.allowed#>>'{lifecycle,version}')::int+1,
    'predecessor',jsonb_build_object('contract_code',prior0.contract_code,'contract_sha256',prior0.contract_sha,'version',prior0.allowed#>'{lifecycle,version}'),'events',events0)),
  'blocked',base0.blocked,'required_before_write',base0.required_before_write,'required_after_write',base0.required_after_write);
 digest0:=private.lf_sha256_jsonb_v1(decl0);
 INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,contract_sha,allowed,blocked,
  required_before_write,required_after_write,status,created_by_execution_id)
 VALUES(op0,code0,tr.target_path,digest0,decl0->'allowed',decl0->'blocked',decl0->'required_before_write',
  decl0->'required_after_write','CANDIDATO_READ_ONLY',actor0) ON CONFLICT(operation_code,contract_code) DO NOTHING;
 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_contracts c WHERE c.operation_code=op0 AND c.contract_code=code0
  AND c.contract_sha=digest0 AND c.allowed=decl0->'allowed' AND c.status='CANDIDATO_READ_ONLY'
  AND c.allowed->'runtime_effect_enabled'='false'::jsonb AND c.allowed->'production_allowed'='false'::jsonb)
 OR EXISTS(SELECT 1 FROM public.lf_operation_effect_guard WHERE execution_id=actor0)
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='E9 candidate readback drift';END IF;
 RAISE NOTICE 'D04_E9_DECLARATION_READBACK actions=2 groups=7 contract=% step=% effect_authority=false runtime_activation=false',digest0,step_sha0;
END $d04_e9_declaration$;

-- Reuse the D03 declaration-to-successor algorithm for the entire effective
-- package, scoped to the same governed sandbox operation. An absent declaration
-- cannot become NOT_DUE. No judgment is synthesized and no historical row edited.
DO $d04_package$
DECLARE
 prior plataforma.nucleo_regla_versiones%ROWTYPE; stage0 record;
 moments0 jsonb; moment0 jsonb; group0 jsonb; fact0 text;
 refs0 jsonb; local_refs0 jsonb; groups0 jsonb; group_moments0 jsonb;
 gaps0 jsonb; all_gaps0 jsonb:='[]'::jsonb;
 ref0 text; digest0 text; parts0 text[]; resolver0 text; explicit0 jsonb;
 n int; verified0 int; due0 int; not_due0 int; group_bad0 boolean;
 disposition0 text; metadata0 jsonb; tests0 jsonb; proposal0 jsonb; issue0 text;
 result0 jsonb; candidate0 int; package0 text; proposed0 int:=0; promoted0 int:=0;
 inspected0 int:=0; pending_judgment0 jsonb:='[]'::jsonb;
BEGIN
 SELECT s.stage,s.nucleo_nodo INTO STRICT stage0 FROM private.lf_lifecycle_stages_v1 s
 WHERE s.code='FORMALIZATION' AND s.effect_stage AND s.normative_basis='CURRENT';
 SELECT resolver_id INTO STRICT resolver0 FROM private.lf_evidence_resolver_registry_v1
 WHERE active AND provider='SUPABASE' AND trust_level='TRUSTED_PROVIDER_BOUND'
 AND verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST';
 SELECT coalesce(jsonb_agg(DISTINCT jsonb_build_object(
   'context',jsonb_build_object('selector_kind','SHARED_EVENT_ACTION_CONTRACT',
    'domain',c.allowed#>>'{lifecycle,domain}','harness_action',em.harness_event,
    'lifecycle_stage',st.stage,'occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
    'event_contract_ref','supabase://private/lf_event_type_contracts_v2/'||v.event_type,
    'event_contract_sha256',v.contract_sha256,'effect_scope','EFFECT','operation_code',c.operation_code),
   'outputs',ev->'normative_outputs','applicability',ev->'normative_applicability',
   'producer_ref',ev->>'producer_ref','producer_digest',ev->>'producer_definition_sha256',
   'exclusion_source',jsonb_build_object('contract_code',c.contract_code,'contract_sha256',c.contract_sha))),'[]'::jsonb)
 INTO moments0
 FROM public.lf_operation_contracts c
 CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(c.allowed#>'{lifecycle,events}')='array'
  THEN c.allowed#>'{lifecycle,events}' ELSE '[]'::jsonb END) q(ev)
 JOIN public.lf_operation_step_contracts sc ON sc.operation_code=c.operation_code
  AND sc.step_id=ev->>'step_id' AND sc.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
 JOIN private.lf_lifecycle_stages_v1 st ON st.stage=private.lf_step_stage_v1(c.operation_code,sc.step_id)
 JOIN private.lf_harness_event_map_v1 em ON em.event_code=ev->>'event_code' AND em.harness_event=ev->>'harness_action'
 JOIN public.v_lf_event_contract_provenance_effective_v4 v ON v.event_type=em.event_code
  AND v.contract_sha256=ev->>'event_contract_sha256' AND v.provenance_valid
 JOIN pg_proc p ON p.oid=to_regprocedure(ev->>'producer_ref') AND p.prokind='f'
 WHERE c.operation_code='HARNESS_SANDBOX_AUDIT_LF'
 AND c.allowed#>>'{lifecycle,domain}'='plataforma'
 AND c.allowed->'sandbox_only'='true'::jsonb AND c.allowed->'production_allowed'='false'::jsonb
 AND st.effect_stage AND st.stage=stage0.stage AND st.normative_basis='CURRENT'
 AND ev->>'step_contract_sha256'=private.lf_step_contract_set_v1(c.operation_code)->>sc.step_id
 AND ev->>'producer_definition_sha256'=encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex')
 AND jsonb_typeof(ev->'normative_outputs')='array'
 AND em.harness_event IN ('ENTER','COMPLETE') AND c.allowed->>'effect_class'='SANDBOX_SCOPED_WRITE'
 AND ((c.status='ACTIVE_ENFORCEMENT' AND c.allowed->'runtime_effect_enabled'='true'::jsonb)
  OR (c.status='CANDIDATO_READ_ONLY' AND c.allowed->'runtime_effect_enabled'='false'::jsonb
   AND c.allowed->>'authority_ceiling'='CONTEXT_DECLARATION_ONLY' AND c.contract_code LIKE '%-D04-E9'));
 IF jsonb_array_length(moments0)<>2 OR (SELECT count(DISTINCT m#>>'{context,harness_action}')
   FROM jsonb_array_elements(moments0) m)<>2
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(moments0) m
   WHERE m#>>'{context,effect_scope}' IS DISTINCT FROM 'EFFECT'
    OR m#>>'{context,lifecycle_stage}' IS DISTINCT FROM stage0.stage
    OR m#>>'{context,operation_code}' IS DISTINCT FROM 'HARNESS_SANDBOX_AUDIT_LF')
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='D04 exact EFFECT declaration set unresolved';END IF;
 -- The existing historical v3 package remains intact. This discovery set
 -- must not require D03 to materialize obligations for D04 or infer an
 -- exclusion from missing declarations. Release still checks every effective
 -- blocking rule and requires a competent judgment for each successor.
 RAISE NOTICE 'D04_EFFECT_PACKAGE_SCOPE actions=2 effect_scope=EFFECT historical_rebind=false effect_authority=false';
 FOR prior IN SELECT p.* FROM plataforma.nucleo_regla_versiones p
 WHERE p.estado='PUBLICADA' AND p.vigente_hasta IS NULL AND p.efecto='BLOQUEAR'
 AND p.regla<>'VERSIONED_CONTRACT_BOUNDARY' AND p.ficha#>>'{aplicabilidad,binding_state}'='UNBOUND'
 AND EXISTS(SELECT 1 FROM plataforma.nucleo_reglas_efectivas_v1(stage0.nucleo_nodo,transaction_timestamp()) e
  WHERE e.regla=p.regla AND e.version=p.version) ORDER BY p.regla
 LOOP
  inspected0:=inspected0+1;groups0:='[]'::jsonb;gaps0:='[]'::jsonb;
  IF (SELECT count(DISTINCT x#>>'{context,harness_action}') FROM jsonb_array_elements(moments0) x
    WHERE x#>>'{context,effect_scope}'='EFFECT')<>2 THEN
   gaps0:=gaps0||jsonb_build_array(jsonb_build_object('reason','EFFECT_EVENT_DECLARATIONS_MISSING'));
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(moments0) x GROUP BY x->'context' HAVING count(*)<>1) THEN
   gaps0:=gaps0||jsonb_build_array(jsonb_build_object('reason','AMBIGUOUS_EVENT_DECLARATION'));
  END IF;
  FOR group0 IN SELECT value FROM jsonb_array_elements(prior.ficha#>'{aplicabilidad,groups}') LOOP
   refs0:='{}'::jsonb;group_moments0:='[]'::jsonb;group_bad0:=false;
   FOR moment0 IN SELECT value FROM jsonb_array_elements(moments0) ORDER BY value->'context' LOOP
    due0:=0;not_due0:=0;local_refs0:='{}'::jsonb;
    FOR fact0 IN SELECT value FROM jsonb_array_elements_text(group0->'required_facts') LOOP
     SELECT count(*),min(d->'fact_resolver_refs'->>fact0),min(d->'fact_resolver_definition_sha256'->>fact0)
      INTO n,ref0,digest0 FROM jsonb_array_elements(moment0->'outputs') d
      WHERE d->>'resolver_id'=resolver0 AND jsonb_typeof(d->'fact_resolver_refs'->fact0)='string';
     explicit0:=moment0->'applicability'->fact0;
     IF n=0 AND explicit0->>'disposition'='NOT_DUE'
       AND jsonb_typeof(explicit0->'reason')='string' AND nullif(btrim(explicit0->>'reason'),'') IS NOT NULL THEN
      not_due0:=not_due0+1;CONTINUE;
     END IF;
     parts0:=regexp_match(coalesce(ref0,''),'^supabase://([a-z_][a-z0-9_]*)/([a-z_][a-z0-9_]*)#resolved/([a-zA-Z0-9_]+)$');
     verified0:=0;
     IF n=1 AND parts0 IS NOT NULL AND parts0[3]=fact0 THEN
      SELECT count(*) INTO verified0 FROM pg_proc f JOIN pg_namespace ns ON ns.oid=f.pronamespace
       WHERE f.prokind='f' AND ns.nspname=parts0[1] AND f.proname=parts0[2]
        AND encode(sha256(convert_to(pg_get_functiondef(f.oid),'UTF8')),'hex')=
         coalesce(digest0,CASE WHEN f.oid=to_regprocedure(moment0->>'producer_ref') THEN moment0->>'producer_digest' END);
     END IF;
     IF n<>1 OR verified0<>1 OR (explicit0 IS NOT NULL AND explicit0->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE') THEN
      group_bad0:=true;
      gaps0:=gaps0||jsonb_build_array(jsonb_build_object('condition_path',group0->'condition_path',
       'fact',fact0,'context',moment0->'context','declared_candidates',n,'verified_resolvers',verified0,
       'reason',CASE WHEN n=0 THEN 'DECLARATION_OR_APPLICABILITY_MISSING' WHEN n<>1 THEN 'DECLARATION_AMBIGUOUS'
        WHEN verified0<>1 THEN 'RESOLVER_DEFINITION_UNVERIFIED' ELSE 'CONFLICTING_APPLICABILITY_DECLARATION' END));
     ELSE
      local_refs0:=local_refs0||jsonb_build_object(fact0,ref0);
      IF NOT refs0 ? fact0 THEN refs0:=refs0||jsonb_build_object(fact0,ref0); END IF;
      due0:=due0+1;
     END IF;
    END LOOP;
    disposition0:=CASE WHEN due0=jsonb_array_length(group0->'required_facts') THEN 'APPLICABLE_DUE'
     WHEN not_due0=jsonb_array_length(group0->'required_facts') THEN 'NOT_DUE' END;
    IF disposition0 IS NULL THEN group_bad0:=true;
    ELSE
     group_moments0:=group_moments0||jsonb_build_array(jsonb_build_object('context',moment0->'context','disposition',disposition0)
      ||CASE WHEN disposition0='APPLICABLE_DUE' THEN jsonb_build_object('fact_resolver_refs',local_refs0)
        ELSE jsonb_build_object('exclusion_source',moment0->'exclusion_source') END);
    END IF;
   END LOOP;
   IF NOT group_bad0 AND jsonb_array_length(group_moments0)=jsonb_array_length(moments0)
    AND ((SELECT count(*) FROM jsonb_object_keys(refs0))=jsonb_array_length(group0->'required_facts')
     OR (refs0='{}'::jsonb AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(group_moments0) x
       WHERE x->>'disposition' IS DISTINCT FROM 'NOT_DUE'))) THEN
    groups0:=groups0||jsonb_build_array(group0||jsonb_build_object('moments',group_moments0,'fact_resolver_refs',refs0));
   ELSE gaps0:=gaps0||jsonb_build_array(jsonb_build_object('condition_path',group0->'condition_path',
    'reason','GROUP_POSITIVE_BINDING_INCOMPLETE','required_facts',group0->'required_facts'));END IF;
  END LOOP;
  IF jsonb_array_length(gaps0)>0 OR jsonb_array_length(groups0)<>jsonb_array_length(prior.ficha#>'{aplicabilidad,groups}') THEN
   all_gaps0:=all_gaps0||jsonb_build_array(jsonb_build_object('rule',prior.regla,'version',prior.version,'gaps',gaps0));CONTINUE;
  END IF;
  metadata0:=(prior.ficha->'aplicabilidad')||jsonb_build_object('binding_state','BOUND','groups',groups0);
  issue0:=plataforma.nucleo_aplicabilidad_metadata_problema_v1(prior.condicion,metadata0);
  IF issue0 IS NOT NULL THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=prior.regla||':'||issue0; END IF;
  SELECT jsonb_agg(jsonb_build_object('casuistica',t.casuistica,'entrada',t.entrada,'esperado',t.esperado) ORDER BY t.n)
   INTO tests0 FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=prior.regla AND t.version=prior.version;
  IF jsonb_typeof(tests0) IS DISTINCT FROM 'array' OR jsonb_array_length(tests0)=0 THEN
   RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL=prior.regla;END IF;
  proposal0:=prior.ficha||jsonb_build_object('tipo','CAMBIO','origen',jsonb_build_object('tipo','MIGRACION',
   'ref','lf_harness_d04_sandbox_effect_authority_v1','solicitante',prior.ficha->>'dueno'),'aplicabilidad',metadata0,'pruebas',tests0);
  candidate0:=NULL;
  SELECT version INTO candidate0 FROM plataforma.nucleo_regla_versiones
   WHERE regla=prior.regla AND estado='CANDIDATA' AND ficha=proposal0-'pruebas';
  IF candidate0 IS NULL THEN
   result0:=plataforma.nucleo_regla_proponer_v1(proposal0,true);
   IF result0->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN
    RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL=result0::text;END IF;
   candidate0:=(result0->>'version')::int;
  END IF;
  proposed0:=proposed0+1;
  package0:=plataforma.nucleo_hash_paquete_v1(prior.regla,candidate0);
  IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_juicios j WHERE j.regla=prior.regla AND j.version=candidate0
   AND j.hash_evaluado=package0 AND j.veredicto='PASS') THEN
   pending_judgment0:=pending_judgment0||jsonb_build_array(jsonb_build_object('rule',prior.regla,'version',candidate0,'package',package0));
   CONTINUE;
  END IF;
  result0:=plataforma.nucleo_regla_promover_v1(prior.regla,NULL);
  IF result0->>'resultado' IS DISTINCT FROM 'PROMOVIDA_AUTO' THEN
   RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL=result0::text;END IF;
  promoted0:=promoted0+1;
 END LOOP;
 RAISE NOTICE 'D04_EFFECTIVE_PACKAGE_BINDING %',jsonb_build_object('inspected',inspected0,
  'qualified_moments',jsonb_array_length(moments0),'proposed',proposed0,'promoted',promoted0,
  'pending_judgments',pending_judgment0,'unresolved_rules',jsonb_array_length(all_gaps0),'effect_authority',false);
 -- Report the first exact missing producer obligation without logging a huge
 -- repeated cross product. The release gate reports every remaining rule.
 IF jsonb_array_length(all_gaps0)>0 THEN
  RAISE NOTICE 'D04_EFFECTIVE_PACKAGE_FIRST_GAP %',jsonb_build_object('rule',all_gaps0#>'{0,rule}',
   'version',all_gaps0#>'{0,version}','gap',all_gaps0#>'{0,gaps,0}');
  -- Preserve the complete unresolved fact/action set for the next admitted
  -- repair, without leaking execution data or substituting a first-gap loop.
  RAISE NOTICE 'D04_EFFECTIVE_PACKAGE_RESIDUAL %',(SELECT jsonb_agg(jsonb_build_object(
   'rule',rr->>'rule','gaps',(SELECT jsonb_agg(DISTINCT jsonb_build_object(
    'fact',gg->>'fact','action',gg#>>'{context,harness_action}','reason',gg->>'reason'))
    FROM jsonb_array_elements(rr->'gaps') gg WHERE gg ? 'fact')))
   FROM jsonb_array_elements(all_gaps0) rr);
 END IF;
END $d04_package$;

-- A proposal cannot authorize itself. This publication gate is intentionally
-- fail-closed until the exact producer declarations and a competent judgment
-- exist. Never turn the current UNBOUND obligations into NOT_DUE to pass.
DO $d04_release$
DECLARE v plataforma.nucleo_regla_versiones%ROWTYPE; c public.lf_operation_contracts%ROWTYPE;
 current0 record; stage0 record; group0 jsonb; context0 jsonb; selected0 jsonb;
 proof0 jsonb; digest0 text; result0 jsonb; unresolved0 jsonb:='[]'::jsonb;
 contract_count0 int; expected_rules0 int:=0; judged_rules0 int:=0;
 release_actor0 text; release_allowed0 jsonb; release_code0 text; release_decl0 jsonb; release_sha0 text;
BEGIN
 SELECT * INTO STRICT v FROM plataforma.nucleo_regla_versiones
 WHERE regla='VERSIONED_CONTRACT_BOUNDARY' AND version=4;
 IF v.ficha#>>'{aplicabilidad,binding_state}' IS DISTINCT FROM 'BOUND'
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'; END IF;
 SELECT s.stage,s.nucleo_nodo INTO STRICT stage0 FROM private.lf_lifecycle_stages_v1 s
 WHERE s.code='FORMALIZATION' AND s.effect_stage AND s.normative_basis='CURRENT';
 SELECT count(*) INTO contract_count0 FROM public.lf_operation_contracts
 WHERE operation_code='HARNESS_SANDBOX_AUDIT_LF' AND status='ACTIVE_ENFORCEMENT'
  AND allowed->>'effect_class'='SANDBOX_SCOPED_WRITE'
  AND allowed->'sandbox_only'='true'::jsonb AND allowed->'production_allowed'='false'::jsonb
  AND allowed->'runtime_effect_enabled'='true'::jsonb;
 -- Resolve the immutable declaration first. Its SHA is referenced by
 -- positive exclusions in the normative packages and must never change.
 SELECT * INTO STRICT c FROM public.lf_operation_contracts WHERE operation_code='HARNESS_SANDBOX_AUDIT_LF'
  AND contract_code LIKE '%-D04-E9' AND status='CANDIDATO_READ_ONLY'
  AND allowed->>'effect_class'='SANDBOX_SCOPED_WRITE'
  AND allowed->'sandbox_only'='true'::jsonb AND allowed->'production_allowed'='false'::jsonb
  AND allowed->'runtime_effect_enabled'='false'::jsonb;
 IF c.contract_sha IS DISTINCT FROM private.lf_sha256_jsonb_v1(jsonb_build_object(
  'operation_code',c.operation_code,'contract_code',c.contract_code,'contract_path',c.contract_path,
  'allowed',c.allowed,'blocked',c.blocked,'required_before_write',c.required_before_write,'required_after_write',c.required_after_write))
 OR c.allowed#>'{prevention_preflight,occurrence_receipt_required}' IS DISTINCT FROM 'true'::jsonb
 OR c.allowed#>'{prevention_preflight,policy_sha256}' IS DISTINCT FROM
    to_jsonb(private.lf_sha256_jsonb_v1(c.allowed#>'{prevention_preflight,required_before_write}'))
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='D04 declaration or preventive policy integrity unresolved';END IF;
 -- Check the complete applicable package, not only this one rule. Report all
 -- unresolved entries so a subsequent governed repair can use exact evidence.
 FOR current0 IN SELECT DISTINCT r.regla,r.version,p.ficha,p.condicion
   FROM plataforma.nucleo_reglas_efectivas_v1(stage0.nucleo_nodo,transaction_timestamp()) r
   JOIN plataforma.nucleo_regla_versiones p ON p.regla=r.regla AND p.version=r.version
   WHERE p.efecto='BLOQUEAR' AND p.regla<>v.regla LOOP
  expected_rules0:=expected_rules0+1;
  IF current0.ficha#>>'{aplicabilidad,binding_state}' IS DISTINCT FROM 'BOUND'
  THEN
   -- Carry the precise outstanding obligation into the admitted D07 incident.
   -- A registry row or group name is not a competent fact producer.
   SELECT coalesce(jsonb_agg(jsonb_build_object(
    'condition_path',g->'condition_path','required_facts',g->'required_facts',
    'requirements',g->'requirements') ORDER BY g->'condition_path'),'[]'::jsonb)
   INTO group0
   FROM jsonb_array_elements(CASE WHEN jsonb_typeof(current0.ficha#>'{aplicabilidad,groups}')='array'
    THEN current0.ficha#>'{aplicabilidad,groups}' ELSE '[]'::jsonb END) g;
   unresolved0:=unresolved0||jsonb_build_array(jsonb_build_object(
    'rule',current0.regla,'version',current0.version,
    'binding',current0.ficha#>>'{aplicabilidad,binding_state}','groups',group0));
  ELSE
   IF EXISTS(SELECT 1 FROM plataforma.nucleo_juicios j WHERE j.regla=current0.regla
     AND j.version=current0.version AND j.hash_evaluado=plataforma.nucleo_hash_paquete_v1(current0.regla,current0.version)
     AND j.veredicto='PASS') THEN judged_rules0:=judged_rules0+1;
   ELSE unresolved0:=unresolved0||jsonb_build_array(jsonb_build_object('rule',current0.regla,
    'version',current0.version,'reason','Exact competent judgment missing'));END IF;
   FOR context0 IN SELECT DISTINCT m->'context'
     FROM jsonb_array_elements(v.ficha#>'{aplicabilidad,groups}') g
     CROSS JOIN LATERAL jsonb_array_elements(g->'moments') m
     WHERE m#>>'{context,effect_scope}'='EFFECT' LOOP
    selected0:=plataforma.nucleo_aplicabilidad_grupos_v1(current0.condicion,current0.ficha->'aplicabilidad',
     (context0-'selector_kind')||jsonb_build_object('operation_code','HARNESS_SANDBOX_AUDIT_LF',
      'operation_revision_sha256',public.lf_operation_revision_sha256_v1('HARNESS_SANDBOX_AUDIT_LF')));
    IF selected0->>'status' IS DISTINCT FROM 'SELECTED' THEN
     unresolved0:=unresolved0||jsonb_build_array(jsonb_build_object('rule',current0.regla,'version',current0.version,'context',context0,'status',selected0->>'status','reason',selected0->>'reason'));
    END IF;
   END LOOP;
  END IF;
 END LOOP;
 IF jsonb_array_length(unresolved0)>0 OR expected_rules0<>42 OR judged_rules0<>expected_rules0
   OR contract_count0>1 THEN
  RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=jsonb_build_object(
   'candidate_version',v.version,'unresolved_rules',unresolved0,'expected_other_rules',expected_rules0,
   'exact_other_judgments',judged_rules0,'active_sandbox_contracts',contract_count0,
   'effect_authority',false)::text;
 END IF;
 -- Reuse an actual competent judgment on exactly this candidate. No generic
 -- PASS, copied score, or fabricated ledger claim can substitute.
 digest0:=plataforma.nucleo_hash_paquete_v1(v.regla,v.version);
 IF v.estado='CANDIDATA' THEN
  IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_juicios j WHERE j.regla=v.regla AND j.version=v.version
   AND j.hash_evaluado=digest0 AND j.veredicto='PASS')
  THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL='Exact competent candidate judgment required'; END IF;
  result0:=plataforma.nucleo_regla_promover_v1(v.regla,NULL);
  IF result0->>'resultado' IS DISTINCT FROM 'PROMOVIDA_AUTO'
  THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL=result0::text; END IF;
 ELSIF v.estado IS DISTINCT FROM 'PUBLICADA' OR v.vigente_hasta IS NOT NULL
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_regla_versiones n WHERE n.regla=v.regla AND n.version=v.version
    AND n.estado='PUBLICADA' AND n.vigente_hasta IS NULL AND n.ficha#>>'{aplicabilidad,binding_state}'='BOUND'
    AND plataforma.nucleo_hash_paquete_v1(n.regla,n.version)=digest0)
 OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_juicios j WHERE j.regla=v.regla AND j.version=v.version
    AND j.hash_evaluado=digest0 AND j.veredicto='PASS')
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED';END IF;
 -- Never replace the source declaration: exclusions bind its exact digest.
 -- Publish a separate operational successor only after all competent
 -- judgments, and retain the actual per-occurrence PEP/ledger checks.
 IF EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.operation_code=c.operation_code AND e.status='IN_PROGRESS')
 OR jsonb_array_length(c.allowed#>'{sandbox_construction,targets}') IS DISTINCT FROM 1
 OR c.allowed#>>'{sandbox_construction,targets,0,schema}' IS DISTINCT FROM 'public'
 OR c.allowed#>>'{sandbox_construction,targets,0,relation}' IS DISTINCT FROM 'lf_sandbox_runs'
 OR c.allowed#>>'{sandbox_construction,targets,0,invoker_ref}' IS DISTINCT FROM 'private.lf_sandbox_run_record_v2(text,jsonb,jsonb)'
 OR (SELECT count(*) FROM jsonb_object_keys(c.allowed#>'{sandbox_construction,targets,0,actions}'))<>1
 OR c.allowed#>>'{sandbox_construction,targets,0,actions,REGISTER_RUN,mutation_kind}' IS DISTINCT FROM 'INSERT_NEW'
 OR c.allowed#>'{sandbox_construction,targets,0,actions,REGISTER_RUN,max_rows}' IS DISTINCT FROM '1'::jsonb
 OR c.allowed#>'{sandbox_construction,targets,0,actions,REGISTER_RUN,row_constraint,fixed_equals,production_blocked}' IS DISTINCT FROM 'true'::jsonb
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL='D04 operational successor scope unresolved';END IF;
 -- Actual release authority remains the admitted migration execution.
 SELECT e.execution_id INTO STRICT release_actor0 FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_code ~ '^[0-9]{14}_lf_harness_d04_sandbox_effect_authority_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(release_actor0)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'NORMATIVE_DECLARATION_TRAIN_AUTHORITY_REQUIRED';END IF;
 release_code0:=c.contract_code||'-ACTIVE';
 release_allowed0:=(c.allowed-'authority_ceiling')||jsonb_build_object('runtime_effect_enabled',true);
 release_decl0:=jsonb_build_object('operation_code',c.operation_code,'contract_code',release_code0,
  'contract_path',c.contract_path,'allowed',release_allowed0,'blocked',c.blocked,
  'required_before_write',c.required_before_write,'required_after_write',c.required_after_write);
 release_sha0:=private.lf_sha256_jsonb_v1(release_decl0);
 INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,contract_sha,allowed,blocked,
  required_before_write,required_after_write,status,created_by_execution_id)
 VALUES(c.operation_code,release_code0,c.contract_path,release_sha0,release_allowed0,c.blocked,
  c.required_before_write,c.required_after_write,'ACTIVE_ENFORCEMENT',release_actor0)
 ON CONFLICT(operation_code,contract_code) DO NOTHING;
 IF (SELECT count(*) FROM public.lf_operation_contracts x WHERE x.operation_code=c.operation_code
   AND x.status='ACTIVE_ENFORCEMENT' AND x.allowed->>'effect_class'='SANDBOX_SCOPED_WRITE')<>1
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_contracts x WHERE x.operation_code=c.operation_code
  AND x.contract_code=release_code0 AND x.contract_sha=release_sha0 AND x.allowed=release_allowed0
  AND x.status='ACTIVE_ENFORCEMENT' AND x.allowed->'production_allowed'='false'::jsonb)
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_contracts x WHERE x.operation_code=c.operation_code
  AND x.contract_code=c.contract_code AND x.contract_sha=c.contract_sha AND x.status='CANDIDATO_READ_ONLY')
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL='D04 operational successor readback drift';END IF;
 RAISE NOTICE 'D04_RELEASE_CONTRACT_READY exact_judgments=% active_contracts=1 occurrence_effect_authority=false',judged_rules0+1;
END $d04_release$;

COMMIT;
);
       IF parts0 IS NULL OR parts0[3] IS DISTINCT FROM fact0 THEN
        reason0:='PRODUCER_REFERENCE_UNVERIFIED';
       ELSE
        SELECT count(*),min(encode(sha256(convert_to(pg_get_functiondef(f.oid),'UTF8')),'hex'))
        INTO source_count0,digest0 FROM pg_proc f JOIN pg_namespace ns ON ns.oid=f.pronamespace
        WHERE f.prokind='f' AND ns.nspname=parts0[1] AND f.proname=parts0[2];
        IF source_count0<>1 OR digest0 IS NULL THEN reason0:='PRODUCER_DEFINITION_UNVERIFIED';
        ELSE
         -- Discover producers, not consumers. Wildcard here denotes a reusable
         -- verifier; the independently accredited occurrence still has exact
         -- authorized context. A declaration alone is never a runtime proof.
         SELECT count(*),
          count(*) FILTER(WHERE c.allowed#>>'{producer_accreditation,consumer_operation_scope}'='*'
           AND c.allowed#>'{producer_accreditation,requires_authorized_consumer_scope}'='true'::jsonb)
         INTO declared0,scoped0 FROM public.lf_operation_contracts c
         WHERE c.status='ACTIVE_ENFORCEMENT'
          AND (c.allowed#>'{producer_accreditation,fact_resolver_definitions}') ? ref0;
         IF declared0=0 THEN reason0:='PRODUCER_ACCREDITATION_MISSING';
         ELSIF scoped0=0 THEN reason0:='PRODUCER_ACCREDITATION_SCOPE_UNVERIFIED';
         ELSE
          SELECT count(*) INTO qualified0
          FROM public.lf_operation_contracts c
          JOIN private.lf_evidence_resolver_registry_v1 er
           ON er.resolver_id=c.allowed#>>'{producer_accreditation,resolver_id}'
          WHERE c.status='ACTIVE_ENFORCEMENT' AND er.active
           AND er.trust_level='TRUSTED_PROVIDER_BOUND'
           AND c.allowed#>>'{producer_accreditation,consumer_operation_scope}'='*'
           AND c.allowed#>'{producer_accreditation,requires_authorized_consumer_scope}'='true'::jsonb
           AND c.allowed#>>ARRAY['producer_accreditation','fact_resolver_definitions',ref0]=digest0
           AND c.contract_sha=private.lf_sha256_jsonb_v1(jsonb_build_object(
            'operation_code',c.operation_code,'contract_code',c.contract_code,'contract_path',c.contract_path,
            'allowed',c.allowed,'blocked',c.blocked,'required_before_write',c.required_before_write,
            'required_after_write',c.required_after_write));
          IF qualified0<>1 THEN reason0:='PRODUCER_ACCREDITATION_CONTRACT_UNVERIFIED';
          ELSE
           -- Reuse the existing append-only verified RESOLVER_RECEIPT path.
           -- The accreditation subject is the exact rule package, fact,
           -- moment, source definition and producer contract, not a score.
           SELECT count(*) INTO evidence0
           FROM public.lf_operation_contracts c
           JOIN private.lf_evidence_resolver_registry_v1 er
            ON er.resolver_id=c.allowed#>>'{producer_accreditation,resolver_id}'
           JOIN private.lf_evidence_ledger_v1 l ON l.resolver_id=er.resolver_id
           JOIN public.lf_operation_execution producer ON producer.execution_id=l.execution_id
           WHERE c.status='ACTIVE_ENFORCEMENT' AND er.active AND er.trust_level='TRUSTED_PROVIDER_BOUND'
            AND c.allowed#>>'{producer_accreditation,consumer_operation_scope}'='*'
            AND c.allowed#>'{producer_accreditation,requires_authorized_consumer_scope}'='true'::jsonb
            AND c.allowed#>>ARRAY['producer_accreditation','fact_resolver_definitions',ref0]=digest0
            AND c.contract_sha=private.lf_sha256_jsonb_v1(jsonb_build_object(
             'operation_code',c.operation_code,'contract_code',c.contract_code,'contract_path',c.contract_path,
             'allowed',c.allowed,'blocked',c.blocked,'required_before_write',c.required_before_write,
             'required_after_write',c.required_after_write))
            AND producer.operation_code=c.operation_code AND producer.status='COMPLETED'
            AND l.created_by_execution_id<>l.execution_id
            AND l.provider=er.provider AND l.verification_method=er.verification_method
            AND l.gate_code='PRODUCER_ACCREDITATION_BEFORE_OFFICIALIZATION'
            AND l.receipt_kind='RESOLVER_RECEIPT' AND l.subject_type='EVIDENCE_RESOLVER'
            AND l.subject_ref=ref0 AND l.verification_state='VERIFIED' AND l.verified_at IS NOT NULL
            AND l.verification_payload @> '{"provider_readback_verified":true,"digest_recomputed":true,"real_execution_verified":true,"mock_free_verified":true,"authorized_consumer_scope_verified":true,"positive_and_negative_cases_verified":true}'::jsonb
            AND jsonb_typeof(l.receipt_payload->'producer_accreditation')='object'
            AND l.subject_sha256=private.lf_sha256_jsonb_v1(l.receipt_payload->'producer_accreditation')
            AND l.receipt_payload#>'{producer_accreditation,rule_version}'=to_jsonb(v_ver)
            AND l.receipt_payload#>>'{producer_accreditation,rule_code}'=p_regla
            AND l.receipt_payload#>>'{producer_accreditation,package_sha256}'=v_hash
            AND l.receipt_payload#>>'{producer_accreditation,fact_code}'=fact0
            AND l.receipt_payload#>>'{producer_accreditation,fact_resolver_ref}'=ref0
            AND l.receipt_payload#>'{producer_accreditation,context}'=moment0->'context'
            AND l.receipt_payload#>>'{producer_accreditation,definition_sha256}'=digest0
            AND l.receipt_payload#>>'{producer_accreditation,producer_contract_sha256}'=c.contract_sha
            AND l.receipt_payload#>>'{producer_accreditation,producer_execution_id}'=l.execution_id
            AND l.receipt_payload#>>'{producer_accreditation,source_head_sha}'=l.source_head_sha
            AND l.receipt_payload#>>'{producer_accreditation,provider_ref}'=l.provider_ref
            AND coalesce(l.receipt_payload#>>'{producer_accreditation,output_sha256}','') ~ '^[0-9a-f]{64}
DO $d04_proposal$
DECLARE
 prior plataforma.nucleo_regla_versiones%ROWTYPE;
 g jsonb; historical jsonb; m jsonb; context0 jsonb; new_moments jsonb;
 groups0 jsonb:='[]'::jsonb; fact0 text; refs0 jsonb; ref0 text;
 resolver0 text; provider0 regprocedure; event0 record; stage0 record;
 tests0 jsonb; proposal0 jsonb; result0 jsonb; candidate_version int; digest0 text;
 issue0 text; old_moment_count int; selected0 jsonb; action0 text;
BEGIN
 SELECT * INTO STRICT prior FROM plataforma.nucleo_regla_versiones
 WHERE regla='VERSIONED_CONTRACT_BOUNDARY' AND estado='PUBLICADA' AND vigente_hasta IS NULL FOR SHARE;
 IF prior.version=4 THEN
  IF prior.ficha#>>'{aplicabilidad,binding_state}' IS DISTINCT FROM 'BOUND'
   OR (SELECT count(*) FROM jsonb_array_elements(prior.ficha#>'{aplicabilidad,groups}') z
    WHERE EXISTS(SELECT 1 FROM jsonb_array_elements(z->'moments') y WHERE y#>>'{context,effect_scope}'='EFFECT'))<>7
  THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'; END IF;
  RETURN;
 END IF;
 IF prior.version<>3 OR prior.ficha#>>'{aplicabilidad,binding_state}' IS DISTINCT FROM 'BOUND'
  OR jsonb_typeof(prior.ficha#>'{aplicabilidad,groups}') IS DISTINCT FROM 'array'
  OR jsonb_array_length(prior.ficha#>'{aplicabilidad,groups}')<>7
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL='Exact published predecessor v3 BOUND is required'; END IF;
 SELECT resolver_id INTO STRICT resolver0 FROM private.lf_evidence_resolver_registry_v1
 WHERE active AND provider='SUPABASE' AND trust_level='TRUSTED_PROVIDER_BOUND'
 AND verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST';
 SELECT s.stage,s.nucleo_nodo INTO STRICT stage0 FROM private.lf_lifecycle_stages_v1 s
 WHERE s.code='FORMALIZATION' AND s.effect_stage AND s.normative_basis='CURRENT';
 -- Resolve the catalog identity for each existing Harness action. No event
 -- digest or instance identity is copied into this migration.
 FOR g IN SELECT value FROM jsonb_array_elements(prior.ficha#>'{aplicabilidad,groups}') LOOP
  IF jsonb_typeof(g->'moments') IS DISTINCT FROM 'array'
   OR jsonb_array_length(g->'required_facts')<>1
   OR jsonb_typeof(g->'fact_resolver_refs') IS DISTINCT FROM 'object'
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE'; END IF;
  fact0:=g#>>'{required_facts,0}';
  historical:=g->'moments'; old_moment_count:=jsonb_array_length(historical);
  new_moments:=historical;
  FOR action0 IN SELECT unnest(ARRAY['ENTER','COMPLETE']) LOOP
   SELECT v.event_type,v.contract_sha256 INTO STRICT event0
   FROM private.lf_harness_event_map_v1 em
   JOIN public.v_lf_event_contract_provenance_effective_v4 v
    ON v.event_type=em.event_code AND v.provenance_valid
   JOIN private.lf_event_type_contracts_v2 ec ON ec.event_type=v.event_type
    AND ec.contract_version=v.contract_version AND ec.contract_sha256=v.contract_sha256 AND ec.active
   WHERE em.harness_event=action0;
   IF coalesce(event0.contract_sha256,'') !~ '^[0-9a-f]{64}$'
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE'; END IF;
   -- The old PRODUCE timing represents the pre-operation input boundary.
   -- ENTER is its effect-stage counterpart; COMPLETE retains output timing.
   -- This is reviewable candidate applicability, not an observed fact.
   SELECT h.value INTO STRICT m FROM jsonb_array_elements(historical) h(value)
   WHERE h.value#>>'{context,effect_scope}'='NO_EFFECT'
    AND h.value#>>'{context,selector_kind}'='SHARED_EVENT_ACTION_CONTRACT'
    AND h.value#>>'{context,harness_action}'=CASE WHEN action0='ENTER' THEN 'PRODUCE' ELSE 'COMPLETE' END;
   context0:=jsonb_build_object('selector_kind','SHARED_EVENT_ACTION_CONTRACT','domain','plataforma',
    'harness_action',action0,'lifecycle_stage',stage0.stage,'occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
    'event_contract_ref','supabase://private/lf_event_type_contracts_v2/'||event0.event_type,
    'event_contract_sha256',event0.contract_sha256,'effect_scope','EFFECT',
    'operation_code','HARNESS_SANDBOX_AUDIT_LF');
   refs0:=g->'fact_resolver_refs';
   IF fact0='operation_effect_mode_contract_valid' THEN
    provider0:=to_regprocedure('private.lf_harness_sandbox_contract_binding_v1(text,text,text,text,text,text)');
    IF provider0 IS NULL THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Sandbox binding resolver absent'; END IF;
    refs0:=jsonb_build_object(fact0,'supabase://private/lf_harness_sandbox_contract_binding_v1#resolved/'||fact0);
   END IF;
   ref0:=refs0->>fact0;
   IF nullif(btrim(ref0),'') IS NULL OR m->>'disposition' NOT IN ('APPLICABLE_DUE','NOT_DUE')
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE'; END IF;
   new_moments:=new_moments||jsonb_build_array(jsonb_build_object('context',context0,'disposition',m->>'disposition')
    ||CASE WHEN m->>'disposition'='APPLICABLE_DUE' AND refs0 IS DISTINCT FROM g->'fact_resolver_refs'
       THEN jsonb_build_object('fact_resolver_refs',refs0) ELSE '{}'::jsonb END);
  END LOOP;
  IF jsonb_array_length(new_moments)<>old_moment_count+2
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE'; END IF;
  groups0:=groups0||jsonb_build_array(g||jsonb_build_object('moments',new_moments));
 END LOOP;
 SELECT jsonb_agg(jsonb_build_object('casuistica',t.casuistica,'entrada',t.entrada,'esperado',t.esperado) ORDER BY t.n)
 INTO tests0 FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=prior.regla AND t.version=prior.version;
 IF jsonb_typeof(tests0) IS DISTINCT FROM 'array' OR jsonb_array_length(tests0)=0
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'; END IF;
 proposal0:=prior.ficha||jsonb_build_object('origen',jsonb_build_object('tipo','MIGRACION',
  'ref','lf_harness_d04_sandbox_effect_authority_v1','solicitante',prior.ficha->>'dueno'),
  'tipo','CAMBIO','aplicabilidad',(prior.ficha->'aplicabilidad')||jsonb_build_object('binding_state','BOUND','groups',groups0),
  'pruebas',tests0);
 issue0:=plataforma.nucleo_aplicabilidad_metadata_problema_v1(proposal0->'condicion',proposal0->'aplicabilidad');
 IF issue0 IS NOT NULL OR jsonb_array_length(groups0)<>7
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=coalesce(issue0,'Required groups missing'); END IF;
 SELECT v.version INTO candidate_version FROM plataforma.nucleo_regla_versiones v
 WHERE v.regla=prior.regla AND v.estado='CANDIDATA' AND v.ficha=proposal0-'pruebas';
 IF candidate_version IS NULL THEN
  result0:=plataforma.nucleo_regla_proponer_v1(proposal0,true);
  IF result0->>'resultado' IS DISTINCT FROM 'CANDIDATA'
  THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL=result0::text; END IF;
  candidate_version:=(result0->>'version')::integer;
 END IF;
 IF candidate_version<>4 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'; END IF;
 digest0:=plataforma.nucleo_hash_paquete_v1(prior.regla,candidate_version);
 IF coalesce(digest0,'') !~ '^[0-9a-f]{64}$'
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'; END IF;
 RAISE NOTICE 'D04_DECLARATIVE_PROPOSAL groups=% effect_moments=% candidate_version=% package=% effect_authority=false',
  jsonb_array_length(groups0),14,candidate_version,digest0;
END $d04_proposal$;
-- END D04 DECLARATIVE PROPOSAL

-- Materialize the E9 declaration frontier, not an effect admission. This
-- transaction remains subject to the complete package/judgment release gate.
DO $d04_e9_declaration$
DECLARE
 base0 public.lf_operation_contracts%ROWTYPE; prior0 public.lf_operation_contracts%ROWTYPE;
 step0 public.lf_operation_step_contracts%ROWTYPE; tr public.lf_operation_execution%ROWTYPE;
 v0 plataforma.nucleo_regla_versiones%ROWTYPE; st0 record; em0 record;
 op0 text:='HARNESS_SANDBOX_AUDIT_LF'; step_id0 text:='sandbox_register_run';
 code0 text; step_sha0 text; producer_sha0 text; actor0 text; stage0 text;
 decl0 jsonb; events0 jsonb; action0 text; moment0 jsonb; group0 jsonb;
 fact0 text; refs0 jsonb; resolved0 jsonb; outputs0 jsonb; applicability0 jsonb;
 digest0 text; parts0 text[]; n int; ordinal0 int; candidate0 jsonb;
 predecessor_event0 jsonb; predecessor_ref0 text; predecessor_digest0 text;
 predecessor_parts0 text[]; predecessor_count0 int; resolver_id0 text;
 terminal_fact0 record; terminal_producer0 regprocedure; terminal_digest0 text; terminal_count0 int;
 exclusion_rule0 plataforma.nucleo_regla_versiones%ROWTYPE; exclusion_group0 jsonb; exclusion_fact0 text;
 policy0 jsonb; target0 jsonb; action_policy0 jsonb; policy_digest0 text; exclusion_count0 int;
 exclusion_spec0 record; expected_timing0 jsonb; observed_timing0 jsonb; exclusion_total0 int;
 review0 jsonb; review_fact0 jsonb; review_disposition0 text;
 review_count0 int;review_due0 int;review_out0 int;review_gap0 int;review_bound0 int;
 native_issuer_count0 int; native_issuer_resolver0 text;
 ekb_policy0 jsonb; ekb_sources0 jsonb; ekb_variants0 int; ekb_policy_count0 int;
BEGIN
 SELECT e.* INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_code ~ '^[0-9]{14}_lf_harness_d04_sandbox_effect_authority_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 actor0:=tr.execution_id;
 SELECT * INTO STRICT base0 FROM public.lf_operation_contracts WHERE operation_code=op0
  AND status='CANDIDATO_READ_ONLY' AND allowed ? 'sandbox_construction' AND NOT allowed ? 'lifecycle';
 SELECT * INTO STRICT prior0 FROM public.lf_operation_contracts WHERE operation_code=op0
  AND status='ACTIVE' AND allowed ? 'lifecycle';
 IF base0.contract_sha IS DISTINCT FROM private.lf_sha256_jsonb_v1(jsonb_build_object(
  'operation_code',base0.operation_code,'contract_code',base0.contract_code,'contract_path',base0.contract_path,
  'allowed',base0.allowed,'blocked',base0.blocked,'required_before_write',base0.required_before_write,'required_after_write',base0.required_after_write))
 OR base0.allowed->'sandbox_only' IS DISTINCT FROM 'true'::jsonb
 OR base0.allowed->'production_allowed' IS DISTINCT FROM 'false'::jsonb
 OR base0.allowed->'runtime_effect_enabled' IS DISTINCT FROM 'false'::jsonb
 OR prior0.allowed->'runtime_effect_enabled' IS DISTINCT FROM 'false'::jsonb
 OR EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.operation_code=op0 AND e.status='IN_PROGRESS')
 OR EXISTS(SELECT 1 FROM public.lf_operation_contracts c WHERE c.operation_code=op0 AND c.status='ACTIVE_ENFORCEMENT'
  AND c.allowed ? 'sandbox_construction')
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Inactive predecessor or sandbox declaration preimage unresolved';END IF;
 -- Inherit the shared preventive policy, not a receipt from another operation.
 -- The live catalog still has legacy contract_sha placeholders: pin the
 -- exact policy readback as source material, never as an attested contract.
 SELECT count(*),count(DISTINCT c.required_before_write),
  jsonb_agg(DISTINCT c.required_before_write)->0,
  jsonb_agg(jsonb_build_object('operation_code',c.operation_code,'contract_code',c.contract_code,
   'contract_path',c.contract_path,'contract_sha',c.contract_sha,'status',c.status,
   'required_before_write',c.required_before_write) ORDER BY c.operation_code)
 INTO ekb_policy_count0,ekb_variants0,ekb_policy0,ekb_sources0
 FROM public.lf_operation_contracts c
 WHERE c.contract_code='CONTRACT-PRE-EKB-GATE-LF-v0.1' AND c.status='ACTIVE_ENFORCEMENT';
 IF ekb_policy_count0=0 OR ekb_variants0<>1
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(ekb_sources0) s
   WHERE s->>'contract_path' IS DISTINCT FROM 'supabase://public.lf_operation_step_contracts/PRE_EKB_GATE')
  OR jsonb_typeof(ekb_policy0) IS DISTINCT FROM 'object'
  OR ekb_policy0->'pre_ekb_gate_required' IS DISTINCT FROM 'true'::jsonb
  OR ekb_policy0->'must_read_before_any_mutation' IS DISTINCT FROM 'true'::jsonb
  OR jsonb_typeof(ekb_policy0->'minimum_error_codes') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Shared preventive EKB policy source unresolved';END IF;
 IF jsonb_array_length(ekb_policy0->'minimum_error_codes')=0
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(ekb_policy0->'minimum_error_codes') c
   WHERE jsonb_typeof(c) IS DISTINCT FROM 'string' OR nullif(btrim(c#>>'{}'),'') IS NULL)
  OR (SELECT count(DISTINCT c) FROM jsonb_array_elements_text(ekb_policy0->'minimum_error_codes') c)
       <>jsonb_array_length(ekb_policy0->'minimum_error_codes')
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Shared preventive EKB minimum controls invalid';END IF;
 RAISE NOTICE 'D04_EKB_SHARED_POLICY_READBACK sources=% minimum_controls=% occurrence_receipt=false effect_authority=false',
  ekb_policy_count0,jsonb_array_length(ekb_policy0->'minimum_error_codes');
 SELECT * INTO STRICT v0 FROM plataforma.nucleo_regla_versiones WHERE regla='VERSIONED_CONTRACT_BOUNDARY' AND version=4
  AND ficha#>>'{aplicabilidad,binding_state}'='BOUND';
 SELECT stage INTO STRICT stage0 FROM private.lf_lifecycle_stages_v1
 WHERE code='FORMALIZATION' AND effect_stage AND normative_basis='CURRENT';
 SELECT * INTO STRICT step0 FROM public.lf_operation_step_contracts WHERE operation_code=op0
  AND step_id='normative_readback' AND status='ACTIVE';
 SELECT coalesce(max(step_order),0)+1 INTO ordinal0 FROM public.lf_operation_step_contracts WHERE operation_code=op0 AND step_id<>step_id0;
 -- Context-only step declaration; no active step judge, operation admission,
 -- effect reservation, writer invocation or production row.
 INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,
  contract_code,purpose,input_required,resolver_ref,output_payload,blocking_code,mini_judge_code,
  required_evidence_keys,status,notes,created_by_execution_id)
 VALUES(op0,step_id0,ordinal0,ordinal0,base0.contract_code||'-E9',
  'Evaluate the pinned sandbox effect boundary and terminal evidence',step0.input_required,
  step0.resolver_ref,step0.output_payload,'NORMATIVE_FACT_BINDING_INCOMPLETE',step0.mini_judge_code,
  step0.required_evidence_keys,'ACTIVE','Context declaration only; no runtime or effect authority',actor0)
 ON CONFLICT(operation_code,step_id) DO NOTHING;
 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_step_contracts s WHERE s.operation_code=op0 AND s.step_id=step_id0
  AND s.contract_code=base0.contract_code||'-E9' AND s.step_order=ordinal0 AND s.execution_order=ordinal0
  AND s.status='ACTIVE' AND s.input_required=step0.input_required AND s.output_payload=step0.output_payload
  AND s.resolver_ref=step0.resolver_ref AND s.created_by_execution_id=actor0)
 OR EXISTS(SELECT 1 FROM public.lf_operation_step_judge_bindings j WHERE j.operation_code=op0 AND j.step_id=step_id0
  AND j.status='ACTIVE_ENFORCEMENT')
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='E9 step declaration drift';END IF;
 INSERT INTO private.lf_operation_step_stages_v1(operation_code,step_id,stage)
 VALUES(op0,step_id0,stage0) ON CONFLICT(operation_code,step_id) DO NOTHING;
 IF private.lf_step_stage_v1(op0,step_id0) IS DISTINCT FROM stage0
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='E9 stage declaration drift';END IF;
 step_sha0:=private.lf_step_contract_set_v1(op0)->>step_id0;
 producer_sha0:=encode(sha256(convert_to(pg_get_functiondef(to_regprocedure(step0.resolver_ref)),'UTF8')),'hex');
 IF coalesce(step_sha0,'') !~ '^[0-9a-f]{64}$' OR coalesce(producer_sha0,'') !~ '^[0-9a-f]{64}$'
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='E9 declaration producer identity unresolved';END IF;
 events0:=prior0.allowed#>'{lifecycle,events}';
 FOR action0 IN SELECT unnest(ARRAY['ENTER','COMPLETE']) LOOP
  SELECT v.event_type,v.contract_sha256 INTO STRICT em0 FROM private.lf_harness_event_map_v1 em
   JOIN public.v_lf_event_contract_provenance_effective_v4 v ON v.event_type=em.event_code AND v.provenance_valid
   WHERE em.harness_event=action0;
  -- D03 Auto-Bind starts at a qualified declaration, not a proposed rule.
  -- Resolve the actual predecessor event and its producer from the catalog.
  SELECT resolver_id INTO STRICT resolver_id0 FROM private.lf_evidence_resolver_registry_v1
   WHERE active AND provider='SUPABASE' AND trust_level='TRUSTED_PROVIDER_BOUND'
   AND verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST';
  SELECT e INTO STRICT predecessor_event0
  FROM jsonb_array_elements(prior0.allowed#>'{lifecycle,events}') e
  JOIN private.lf_harness_event_map_v1 pe ON pe.harness_event=e->>'harness_action' AND pe.event_code=e->>'event_code'
  JOIN public.v_lf_event_contract_provenance_effective_v4 pv ON pv.event_type=pe.event_code
   AND pv.provenance_valid AND pv.contract_sha256=e->>'event_contract_sha256'
  WHERE e->>'harness_action'=CASE WHEN action0='ENTER' THEN 'PRODUCE' ELSE 'COMPLETE' END
   AND e->>'step_id'=step0.step_id
   AND e->>'step_contract_sha256'=private.lf_step_contract_set_v1(op0)->>step0.step_id
   AND e->>'producer_ref'=step0.resolver_ref
   AND e->>'producer_definition_sha256'=producer_sha0
   AND jsonb_typeof(e->'normative_outputs')='array';
  outputs0:='[]'::jsonb;applicability0:='{}'::jsonb;refs0:='{}'::jsonb;resolved0:='{}'::jsonb;
  FOR group0 IN SELECT value FROM jsonb_array_elements(v0.ficha#>'{aplicabilidad,groups}') LOOP
   fact0:=group0#>>'{required_facts,0}';
   SELECT m INTO STRICT moment0 FROM jsonb_array_elements(group0->'moments') m
    WHERE m#>>'{context,effect_scope}'='EFFECT' AND m#>>'{context,harness_action}'=action0
     AND m#>>'{context,lifecycle_stage}'=stage0 AND m#>>'{context,event_contract_sha256}'=em0.contract_sha256
     AND m#>>'{context,operation_code}'=op0;
   SELECT count(*),min(d->'fact_resolver_refs'->>fact0),min(d->'fact_resolver_definition_sha256'->>fact0)
    INTO predecessor_count0,predecessor_ref0,predecessor_digest0
   FROM jsonb_array_elements(predecessor_event0->'normative_outputs') d
   WHERE d->>'resolver_id'=resolver_id0 AND jsonb_typeof(d->'fact_resolver_refs'->fact0)='string';
   candidate0:=predecessor_event0->'normative_applicability'->fact0;
   IF moment0->>'disposition'='NOT_DUE' THEN
    -- Preserve the actual published event's positive exclusion, not an
    -- exclusion synthesized from the successor or from missing data.
    IF predecessor_count0<>0 OR candidate0->>'disposition' IS DISTINCT FROM 'NOT_DUE'
     OR jsonb_typeof(candidate0->'reason') IS DISTINCT FROM 'string'
     OR nullif(btrim(candidate0->>'reason'),'') IS NULL
    THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=fact0;END IF;
    applicability0:=applicability0||jsonb_build_object(fact0,candidate0);CONTINUE;
   END IF;
   IF moment0->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE'
    OR predecessor_count0<>1
    OR (candidate0 IS NOT NULL AND candidate0->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE')
    OR group0->'fact_resolver_refs'->>fact0 IS DISTINCT FROM predecessor_ref0
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=fact0;END IF;
   predecessor_parts0:=regexp_match(coalesce(predecessor_ref0,''),'^supabase://([a-z_][a-z0-9_]*)/([a-z_][a-z0-9_]*)#resolved/([a-zA-Z0-9_]+)$');
   IF predecessor_parts0 IS NULL OR predecessor_parts0[3] IS DISTINCT FROM fact0
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=fact0;END IF;
   SELECT count(*) INTO n FROM pg_proc p JOIN pg_namespace ns ON ns.oid=p.pronamespace
    WHERE p.prokind='f' AND ns.nspname=predecessor_parts0[1] AND p.proname=predecessor_parts0[2]
    AND encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex')=
     coalesce(predecessor_digest0,CASE WHEN p.oid=to_regprocedure(predecessor_event0->>'producer_ref')
                                      THEN predecessor_event0->>'producer_definition_sha256' END);
   IF n<>1 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=fact0;END IF;
   decl0:=coalesce(moment0->'fact_resolver_refs',group0->'fact_resolver_refs');
   parts0:=regexp_match(coalesce(decl0->>fact0,''),'^supabase://([a-z_][a-z0-9_]*)/([a-z_][a-z0-9_]*)#resolved/([a-zA-Z0-9_]+)$');
   IF parts0 IS NULL OR parts0[3] IS DISTINCT FROM fact0
    OR (decl0->>fact0 IS DISTINCT FROM predecessor_ref0 AND
      (fact0<>'operation_effect_mode_contract_valid'
       OR to_regprocedure('private.lf_harness_sandbox_contract_binding_v1(text,text,text,text,text,text)') IS NULL
       OR parts0[1]<>'private' OR parts0[2]<>'lf_harness_sandbox_contract_binding_v1'))
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=fact0;END IF;
   SELECT count(*),min(encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex')) INTO n,digest0
    FROM pg_proc p JOIN pg_namespace ns ON ns.oid=p.pronamespace WHERE p.prokind='f' AND ns.nspname=parts0[1] AND p.proname=parts0[2];
   IF n<>1 OR digest0 IS NULL THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=fact0;END IF;
   refs0:=refs0||decl0;resolved0:=resolved0||jsonb_build_object(fact0,digest0);
  END LOOP;
  IF (SELECT count(*) FROM jsonb_object_keys(refs0))+(SELECT count(*) FROM jsonb_object_keys(applicability0))<>7
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='E9 declaration coverage incomplete';END IF;
  -- Add only terminal obligations for which the existing material producer
  -- has an exact readback predicate. The authoritative timing is from the
  -- current rule's own singleton group, not inferred from absence.
  terminal_producer0:=to_regprocedure('private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)');
  IF terminal_producer0 IS NULL THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE';END IF;
  terminal_digest0:=encode(sha256(convert_to(pg_get_functiondef(terminal_producer0),'UTF8')),'hex');
  SELECT count(*),min(er.resolver_id) INTO native_issuer_count0,native_issuer_resolver0
  FROM private.lf_evidence_resolver_registry_v1 er
  JOIN public.lf_operation_contracts c ON c.allowed#>>'{native_provider_attestation,resolver_id}'=er.resolver_id
  WHERE er.active AND er.provider='GOVERNED_EXTERNAL' AND er.trust_level='TRUSTED_PROVIDER_BOUND'
   AND er.verification_method='NATIVE_PROVIDER_SESSION_ATTESTATION_V1'
   AND c.status='ACTIVE_ENFORCEMENT'
   AND c.allowed#>>'{native_provider_attestation,consumer_operation_scope}'='*'
   AND c.allowed#>'{native_provider_attestation,independent_provider_readback_required}'='true'::jsonb
   AND c.allowed#>'{native_provider_attestation,authenticated_issuer_required}'='true'::jsonb
   AND c.allowed#>'{native_provider_attestation,signature_only_sufficient}'='false'::jsonb
   AND c.contract_sha=private.lf_sha256_jsonb_v1(jsonb_build_object(
    'operation_code',c.operation_code,'contract_code',c.contract_code,'contract_path',c.contract_path,
    'allowed',c.allowed,'blocked',c.blocked,'required_before_write',c.required_before_write,
    'required_after_write',c.required_after_write));
  RAISE NOTICE 'HARNESS_NATIVE_ISSUER_DISCOVERY operation_scope=* qualified_issuers=% effect_authority=false',native_issuer_count0;
  terminal_count0:=0;
  FOR terminal_fact0 IN
   SELECT DISTINCT q.fact,q.timing
   FROM (VALUES ('sql_effect_cardinality_verified','después de invocar efecto'),
                ('row_effect_readback_valid','después del último writer')) q(fact,timing)
   JOIN plataforma.nucleo_hechos h ON h.codigo=q.fact AND h.tipo_dato='boolean'
   JOIN plataforma.nucleo_regla_versiones v ON v.estado='PUBLICADA' AND v.vigente_hasta IS NULL
      AND v.efecto='BLOQUEAR' AND v.ficha#>>'{aplicabilidad,binding_state}'='UNBOUND'
   CROSS JOIN LATERAL jsonb_array_elements(v.ficha#>'{aplicabilidad,groups}') g
   WHERE g->'required_facts'=jsonb_build_array(q.fact)
    AND EXISTS(SELECT 1 FROM jsonb_array_elements(g->'requirements') rr
      WHERE rr->>'fact_code'=q.fact AND rr->>'value_type'='boolean' AND rr->>'when_due_semantic'=q.timing)
   ORDER BY q.fact
  LOOP
   IF refs0 ? terminal_fact0.fact OR applicability0 ? terminal_fact0.fact
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=terminal_fact0.fact;END IF;
   IF action0='COMPLETE' THEN
    refs0:=refs0||jsonb_build_object(terminal_fact0.fact,
     'supabase://private/lf_harness_prepare_fact_material_candidate_v1#resolved/'||terminal_fact0.fact);
    resolved0:=resolved0||jsonb_build_object(terminal_fact0.fact,terminal_digest0);
   ELSE
    applicability0:=applicability0||jsonb_build_object(terminal_fact0.fact,jsonb_build_object(
     'disposition','NOT_DUE','reason','Published timing: '||terminal_fact0.timing||'; ENTER precedes sandbox writer'));
   END IF;
   terminal_count0:=terminal_count0+1;
  END LOOP;
  IF terminal_count0<>2 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Terminal rule timing drift';END IF;
  RAISE NOTICE 'D04_EFFECT_TERMINAL_DECLARATION action=% facts=% effect_authority=false',action0,terminal_count0;
  -- Positive exclusion: only this audit-row INSERT, not the separate
  -- governed migration/Train or an arbitrary code-writing operation.
  policy0:=base0.allowed->'sandbox_construction';
  IF jsonb_typeof(policy0->'targets') IS DISTINCT FROM 'array'
   OR jsonb_array_length(policy0->'targets')<>1
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Artifact-change exclusion target unresolved';END IF;
  target0:=policy0#>'{targets,0}';action_policy0:=target0#>'{actions,REGISTER_RUN}';
  IF target0->>'schema' IS DISTINCT FROM 'public'
   OR target0->>'relation' IS DISTINCT FROM 'lf_sandbox_runs'
   OR target0->>'code' IS DISTINCT FROM 'REGISTER_RUN_LF'
   OR jsonb_typeof(target0->'actions') IS DISTINCT FROM 'object'
   OR (SELECT count(*) FROM jsonb_object_keys(target0->'actions'))<>1
   OR action_policy0->>'effect' IS DISTINCT FROM 'MUTATION'
   OR action_policy0->>'mutation_kind' IS DISTINCT FROM 'INSERT_NEW'
   OR action_policy0->'max_rows' IS DISTINCT FROM '1'::jsonb
   OR action_policy0#>'{row_constraint,fixed_equals,production_blocked}' IS DISTINCT FROM 'true'::jsonb
   OR action_policy0#>>'{row_constraint,fixed_equals,operation_code}' IS DISTINCT FROM op0
   OR NOT base0.blocked @> '["BUSINESS_TABLE_EFFECT","DDL","UNREGISTERED_WRITER","UNAUTHORIZED_PUBLICATION"]'::jsonb
   OR NOT EXISTS(SELECT 1 FROM pg_proc f WHERE f.oid=to_regprocedure(target0->>'invoker_ref')
     AND encode(sha256(convert_to(pg_get_functiondef(f.oid),'UTF8')),'hex')=action_policy0->>'invoker_definition_sha256')
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Artifact-change exclusion scope not verified';END IF;
  policy_digest0:=private.lf_component_digest_v1(policy0);
  -- The conditional tenant boundary is scoped to the exact fixed audit
  -- marker, not inferred from RLS alone or from absence of tenant receipts.
  IF action_policy0#>>'{row_constraint,key}' IS DISTINCT FROM 'run_id'
   OR action_policy0#>'{row_constraint,fixed_equals}' IS DISTINCT FROM jsonb_build_object(
    'run_notes','SANDBOX_DOMAIN:'||(policy0->>'domain_code'),'execution_mode','DRY_RUN',
    'operation_code',op0,'production_blocked',true)
   OR (SELECT array_agg(x ORDER BY x) FROM jsonb_array_elements_text(action_policy0->'columns') x)
      IS DISTINCT FROM ARRAY['created_by','execution_mode','operation_code','production_blocked','run_id','run_notes','run_status','updated_by_execution_id']::text[]
   OR NOT base0.blocked @> '["BUSINESS_TABLE_EFFECT","CROSS_DOMAIN","UPDATE","DELETE"]'::jsonb
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Fixed non-tenant audit-marker scope not verified';END IF;
  -- An explicit local technical authorization declaration cannot stand
  -- in for a human approval or authorize a rule promotion.
  IF EXISTS(SELECT 1 FROM private.lf_human_decision_classification_rules_v1 r
    WHERE r.status='ACTIVE' AND r.producer_code IN (op0,'SANDBOX_CONSTRUCTION'))
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Technical boundary conflicts with active human-decision route';END IF;
  -- Read the original requirement set from the canonical rule. The
  -- reviewed scope and timing are semantic bounds, not invented facts.
  IF NOT base0.required_before_write @> '["AUTHENTICATED_NATIVE_TRANSPORT","CANONICAL_DISPATCH_RECEIPT_AND_BINDING","LIVE_LEASE_AND_FENCE","EXACT_OPERATION_REVISION"]'::jsonb
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Scoped event prerequisite declaration missing';END IF;
  exclusion_total0:=0;
  FOR exclusion_spec0 IN SELECT * FROM (VALUES
   ('ATOMIC_CHANGE_MANIFEST_EQUIVALENCE','Cambio de artefacto gobernado; antes de admitir cambio y al acreditar prueba exacta.','REGISTER_RUN inserts a single sandbox audit row; the separate migration/Train retains the governed artifact-change obligation.','{"change_manifest_pins_aligned":"al preparar cambio gobernado","caller_equivalence_or_delta_verified":"cambio de función con llamadores, antes de admitir el cambio","change_checks_exact_head":"al acreditar checks del cambio","ci_executed_revision_and_channel_exact":"al acreditar CI exacta","structured_edit_boundaries_and_parse_valid":"al modificar código estructurado","protected_self_change_trusted_base_valid":"cambio que gobierna su propio gate de autorización"}'::jsonb,6),
   ('ATOMIC_QUEUE_ADMISSION_FAIRNESS','Diseño, admisión, claim o recuperación de cola durable.','E9 uses an existing authenticated dispatch and live lease/fence; the scoped writer reserves only its effect and does not admit, claim, reprioritize or recover a queue item. Queue obligations remain due in the queue operation.','{"queue_claim_atomic_valid":"al tomar un ítem","queue_capacity_backpressure_valid":"antes de insertar en cola acotada","queue_aging_calibrated":"al diseñar o revisar prioridad de cola","queue_expired_claim_and_exception_valid":"al recuperar claim vencido o aplicar excepción de intentos"}'::jsonb,4),
   ('MIGRATION_REPLAY_SOURCE_PARITY','Preparación, aplicación, recuperación o cierre de migración.','REGISTER_RUN is the admitted sandbox audit row INSERT, not preparation, replay, recovery or close of a migration. The separate migration/Train retains replay and source-ledger obligations.','{"migration_isolated_replay_valid":"antes de admitir migración","migration_rollback_readback_valid":"al afirmar rollback o recuperación","migration_source_ledger_parity_valid":"al acreditar fuente, ledger y estado"}'::jsonb,3),
   ('NO_ZIP_MIGRATIONS','Resolución de fuente de familia MIGRATION, incluida tarea programada. Una obligación compuesta conserva la alternativa ruta directa / excepción de archivo. Si no se usa archivo, sus controles de excepción no aplican; ello no exime de probar prioridad Supabase y rutas directas, ni permite fabricar hechos.','REGISTER_RUN has the exact registered SQL invoker and fixed sandbox target, not migration-source selection. Migration archive and direct-source obligations remain due in the separate migration operation.','{"migration_archive_exception_complete":"Si se usa archivo comprimido, acreditar la excepción documentada; si no se usa, conservar la rama directa del AST sin inventar evidencia de excepción.","migration_archive_last_resort":"Si se usa archivo comprimido, acreditar agotamiento de rutas directas pertinentes; no exigir esa excepción a la rama directa.","migration_archive_repeat_justified":"Si se usa archivo comprimido, acreditar que no hay repetición injustificada: primera descarga o repetición respaldada por evidencia nueva.","migration_archive_used":"al elegir ruta de fuente","migration_direct_route_priority":"al resolver fuente de migración","migration_supabase_first":"al iniciar resolución de migración"}'::jsonb,1)
  ) AS q(rule,scope,reason,timing,group_count) ORDER BY rule LOOP
   SELECT * INTO STRICT exclusion_rule0 FROM plataforma.nucleo_regla_versiones
    WHERE regla=exclusion_spec0.rule AND estado='PUBLICADA' AND vigente_hasta IS NULL
     AND efecto='BLOQUEAR' AND ficha#>>'{aplicabilidad,binding_state}'='UNBOUND'
     AND ficha#>>'{aplicabilidad,scope_semantic}'=exclusion_spec0.scope;
   expected_timing0:=exclusion_spec0.timing;
   SELECT jsonb_object_agg(req->>'fact_code',req->>'when_due_semantic') INTO observed_timing0
    FROM jsonb_array_elements(exclusion_rule0.ficha#>'{aplicabilidad,groups}') g
    CROSS JOIN LATERAL jsonb_array_elements(g->'requirements') req;
   IF observed_timing0 IS DISTINCT FROM expected_timing0
    OR jsonb_array_length(exclusion_rule0.ficha#>'{aplicabilidad,groups}')<>exclusion_spec0.group_count
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_spec0.rule||': exclusion timing drift';END IF;
   exclusion_count0:=0;
   FOR exclusion_group0 IN SELECT value FROM jsonb_array_elements(exclusion_rule0.ficha#>'{aplicabilidad,groups}') LOOP
    IF jsonb_array_length(exclusion_group0->'required_facts')<>jsonb_array_length(exclusion_group0->'requirements')
     OR jsonb_array_length(exclusion_group0->'required_facts')=0
    THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_spec0.rule||': incomplete group';END IF;
    FOR exclusion_fact0 IN SELECT value FROM jsonb_array_elements_text(exclusion_group0->'required_facts') LOOP
     IF NOT expected_timing0 ? exclusion_fact0 OR refs0 ? exclusion_fact0 OR applicability0 ? exclusion_fact0
     OR (SELECT count(*) FROM jsonb_array_elements(exclusion_group0->'requirements') req
      WHERE req->>'fact_code'=exclusion_fact0 AND req->>'when_due_semantic'=expected_timing0->>exclusion_fact0
       AND req->>'value_type'='boolean')<>1
     THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_spec0.rule||':'||exclusion_fact0;END IF;
     applicability0:=applicability0||jsonb_build_object(exclusion_fact0,jsonb_build_object(
      'disposition','NOT_DUE','reason',exclusion_spec0.reason,
      'exclusion_basis',jsonb_build_object('rule',exclusion_rule0.regla,'version',exclusion_rule0.version,
       'package_digest',plataforma.nucleo_hash_paquete_v1(exclusion_rule0.regla,exclusion_rule0.version),
       'condition_path',exclusion_group0->'condition_path','policy_sha256',policy_digest0)));
     exclusion_count0:=exclusion_count0+1;
    END LOOP;
   END LOOP;
   IF exclusion_count0<>(SELECT count(*) FROM jsonb_object_keys(expected_timing0))
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_spec0.rule||': exclusion coverage drift';END IF;
   exclusion_total0:=exclusion_total0+exclusion_count0;
   RAISE NOTICE 'D04_POSITIVE_SCOPED_EXCLUSION rule=% action=% groups=% facts=% effect_authority=false',
    exclusion_spec0.rule,action0,exclusion_spec0.group_count,exclusion_count0;
  END LOOP;
  IF exclusion_total0<>19 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Scoped exclusion coverage drift';END IF;

  -- Catalog-wide reviewed batch. Pin the exact normative timing and scope
  -- before declaring exclusions. Unresolved due facts never gain authority.
  review_count0:=0;review_due0:=0;review_out0:=0;review_gap0:=0;review_bound0:=0;
  FOR review0 IN SELECT value FROM jsonb_array_elements('[
 {
  "rule": "ATOMIC_VERSION_LOCK_ORDER",
  "scope": "Escritura compartida, contador, límite o lock concurrente.",
  "groups": 3,
  "facts": {
   "shared_write_version_or_lock_valid": {
    "timing": "antes de escritura compartida",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "shared_limit_transaction_atomic": {
    "timing": "al modificar contador o límite compartido",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The writer inserts one new audit row; max_rows is a fixed contract limit, not a mutable shared counter. Effect guard and fence obligations remain due.",
    "producer": null
   },
   "lock_order_and_backoff_valid": {
    "timing": "al adquirir múltiples locks o reintentar conflicto",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "AUTHORIZED_RESTRICTION_PROVENANCE",
  "scope": "Incorporación, interpretación, exclusión y cambio de restricciones, incluida autoridad de operación técnica originada en chat.",
  "groups": 5,
  "facts": {
   "restriction_approval_and_origin_valid": {
    "timing": "Al incorporar restricción, acreditar fuente y aprobación sin convertir etiqueta o rol en autoridad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 consumes the admitted restriction set, not incorporation of a restriction.",
    "producer": null
   },
   "restriction_scope_and_existing_controls_valid": {
    "timing": "Al resolver alcance técnico, administrativo o delegado: transporte autenticado, rol efectivo, operación, capacidad, dominio, entorno, efecto, recibo y mínimo privilegio antes de aplicar; no exigir login individual si el contrato no exige identidad humana ni inferir credenciales de LF_GOVERNANCE o SUPER_ADMIN_GOVERNANCE.",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "applicability_exclusion_positive_authority": {
    "timing": "Al excluir control o decisión humana, acreditar no aplicación positiva por contrato, nunca por ausencia de datos.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "restriction_decision_semantic_parity": {
    "timing": "Al homologar o sustituir obligación, preservar autoridad fuente y distinguir origen conversacional, procedencia nativa y ejecutor técnico.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 does not homologate or replace restrictions; separate declaration/promotion retains this obligation.",
    "producer": null
   },
   "human_decision_authority_receipt_valid": {
    "timing": "Cuando contrato exige decisión humana, verificar recibo auténtico vinculado a sujeto, alcance y efecto, sin inferirlo de propietario, chat o rol; si no exige, acreditar no aplicación por contrato.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Positive contract-level technical-decision boundary for one sandbox audit INSERT_NEW; verify the exact governed scope and authenticated dispatch, not an inferred human approval.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "BOUNDED_TIMEOUT_GUARANTEED_EXIT",
  "scope": "Operación o espera sujeta a plazo, error o recuperación.",
  "groups": 4,
  "facts": {
   "operation_timeout_configured": {
    "timing": "antes de espera u operación",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "timeout_change_causally_supported": {
    "timing": "al alterar timeout",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The fixed audit-row action does not alter timeout configuration.",
    "producer": null
   },
   "guaranteed_exit_and_abandonment_valid": {
    "timing": "al diseñar salida o resolver estado abandonado",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Recovery/design boundary: E9 synchronous INSERT_NEW does not design a timeout exit or resolve abandoned execution. Failure is refused and recovery retains the obligation.",
    "producer": null
   },
   "retryability_and_literal_failure_valid": {
    "timing": "al clasificar fallo o reintentar",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Recovery boundary: successful E9 ENTER/COMPLETE do not classify failure or authorize retries. Failed effects remain subject to recovery and literal error handling.",
    "producer": null
   }
  }
 },
 {
  "rule": "CANONICAL_OPERATION_CLOCK",
  "scope": "Operación con vigencia, vencimiento o umbral temporal.",
  "groups": 4,
  "facts": {
   "operation_clock_consistent": {
    "timing": "al resolver vigencia de la operación",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "same_transaction_visibility_valid": {
    "timing": "al publicar y resolver vigencia en transacción",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 does not publish normative versions; the migration retains publication visibility checks.",
    "producer": null
   },
   "temporal_threshold_boundary_tested": {
    "timing": "al probar umbral de tiempo",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Temporal boundary testing belongs to separate validation, not this writer.",
    "producer": null
   },
   "real_deadline_under_lock_verified": {
    "timing": "al autorizar efecto con deadline bajo lock",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "CAPABILITY_PREFLIGHT_OBSERVED",
  "scope": "Trabajo dependiente de herramienta, recurso o canal.",
  "groups": 3,
  "facts": {
   "capability_target_and_action_resolved": {
    "timing": "al descubrir acción y recurso",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "capability_preflight_observed": {
    "timing": "antes de trabajo dependiente",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "capability_failure_causality_scoped": {
    "timing": "ante fallo de capacidad",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Failure boundary: successful E9 ENTER/COMPLETE are not capability-failure classification. Failure refuses the typed writer and requires recovery.",
    "producer": null
   }
  }
 },
 {
  "rule": "CAUSAL_EXPERIMENT_BEFORE_REPAIR",
  "scope": "Reparación cuando causa o solución requiere acreditación.",
  "groups": 3,
  "facts": {
   "repair_hypothesis_and_first_cause_evidenced": {
    "timing": "antes de reparar causa no demostrada",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN records one audit run; it does not diagnose, propose or apply a repair. Governed repair remains a separate operation.",
    "producer": null
   },
   "repair_proposed_change_causally_supported": {
    "timing": "antes de modificar",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN records one audit run; it does not diagnose, propose or apply a repair. Governed repair remains a separate operation.",
    "producer": null
   },
   "repair_causal_regression_readback": {
    "timing": "después de corrección",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN records one audit run; it does not diagnose, propose or apply a repair. Governed repair remains a separate operation.",
    "producer": null
   }
  }
 },
 {
  "rule": "CONTENT_FINDING_NONBLOCKING_FLOW",
  "scope": "Diagnóstico con defectos, bloqueos o trabajo independiente.",
  "groups": 4,
  "facts": {
   "flow_error_vs_content_distinguished": {
    "timing": "al clasificar hallazgo",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The fixed typed write does not classify findings in evaluated content; repair and evaluation retain that obligation.",
    "producer": null
   },
   "eligible_independent_steps_continue": {
    "timing": "cuando quedan unidades independientes elegibles",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The exact contract contains one REGISTER_RUN action, not a dispatcher selecting independent work units; continuation remains governed by the parent operation.",
    "producer": null
   },
   "material_acceptance_gate_preserved": {
    "timing": "al decidir promoción, efecto o aceptación",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact admitted dispatch, typed SQL boundary or current normative acceptance gate; not native model or human identity.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "local_blocker_effective_scope_valid": {
    "timing": "al declarar o reconciliar bloqueo",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The typed writer does not declare, reconcile or remove a blocker; D07 and the owning operation retain that authority.",
    "producer": null
   }
  }
 },
 {
  "rule": "CONTEXT_BUDGET_JIT",
  "scope": "Resolución, distribución y reanudación de contexto de operación.",
  "groups": 3,
  "facts": {
   "context_policy_pin_valid": {
    "timing": "al resolver y fijar políticas",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The single typed REGISTER_RUN mutation consumes the sealed occurrence and fixed row descriptor; it does not compile, distribute, resume or hydrate a model context capsule. The governed context compiler retains its own budget and policy obligations.",
    "producer": null
   },
   "context_budget_compliant": {
    "timing": "antes de distribuir o reanudar contexto",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The single typed REGISTER_RUN mutation consumes the sealed occurrence and fixed row descriptor; it does not compile, distribute, resume or hydrate a model context capsule. The governed context compiler retains its own budget and policy obligations.",
    "producer": null
   },
   "context_minimum_jit_valid": {
    "timing": "al seleccionar material o resolver detalle",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The single typed REGISTER_RUN mutation consumes the sealed occurrence and fixed row descriptor; it does not compile, distribute, resume or hydrate a model context capsule. The governed context compiler retains its own budget and policy obligations.",
    "producer": null
   }
  }
 },
 {
  "rule": "CONTINUOUS_EXECUTION_ENFORCEMENT",
  "scope": "Ejecución autorizada y su continuidad, incluyendo retorno y tarea programada.",
  "groups": 3,
  "facts": {
   "next_eligible_step_dispatched": {
    "timing": "cuando existe siguiente paso elegible",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_execution_facts_v1"
   },
   "authorized_executor_and_resume_bound": {
    "timing": "al resolver ejecutor, espera externa o reanudación",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Technical continuation requires exact authenticated admitted caller, canonical dispatch, owner pin, claim readback, live lease and fence, same execution and exact effect guard. Native provider/session provenance remains independently mandatory.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "terminal_or_blocker_claim_valid": {
    "timing": "al afirmar cierre o bloqueo terminal",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Parent closure boundary: E9 COMPLETE records a step effect, not parent terminal return or blocker claim. Closure retains the obligation.",
    "producer": null
   }
  }
 },
 {
  "rule": "DATABASE_ACCESS_ISOLATION",
  "scope": "Diseño, cambio o verificación de acceso a BD.",
  "groups": 3,
  "facts": {
   "database_effective_grants_minimal": {
    "timing": "al definir o usar permisos efectivos",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "database_tenant_boundary_verified": {
    "timing": "si existe frontera multi-tenant",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Single-domain, fixed audit-marker INSERT_NEW only: the target policy has no tenant-data action, tenant-specific selector or business-data effect. The governed declaration explicitly excludes cross-domain and business effects; multi-tenant access controls remain due on tenant-data operations.",
    "producer": null
   },
   "database_immutable_ledger_protected": {
    "timing": "si el objeto es ledger declarado inmutable",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "DERIVED_RELATION_SINGLE_SOURCE",
  "scope": "Diseño de relación, persistencia derivable o identidad repetida.",
  "groups": 3,
  "facts": {
   "relation_canonical_source_unique": {
    "timing": "al elegir fuente",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The writer uses the fixed registered audit relation, not a source-selection or relation-design operation.",
    "producer": null
   },
   "relation_derived_not_duplicated": {
    "timing": "al diseñar relación o persistencia auxiliar",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The fixed existing audit relation is not designed or supplemented by a new derived relation.",
    "producer": null
   },
   "duplicate_identity_semantic_conflict_resolved": {
    "timing": "ante identidad estable repetida",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "DURABLE_GIT_SUPABASE_PERSISTENCE",
  "scope": "Persistencia o traspaso de artefacto y estado operativo.",
  "groups": 3,
  "facts": {
   "durable_artifact_and_state_bound": {
    "timing": "al persistir artefacto y estado",
    "type": "boolean",
    "phase": "POST",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "durable_readback_verified": {
    "timing": "al afirmar cierre durable",
    "type": "boolean",
    "phase": "POST",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "durable_handoff_independent_local_storage": {
    "timing": "al traspasar o recuperar",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 persists its exact receipt; this one writer does not transfer or recover an artifact handoff.",
    "producer": null
   }
  }
 },
 {
  "rule": "DURABLE_RECOVERY_SINGLE_WRITER",
  "scope": "Tarea con efecto, claim, recuperación o cierre por fallo.",
  "groups": 3,
  "facts": {
   "recovery_single_writer_idempotent": {
    "timing": "antes de ejecutar efecto o reclamar",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "recovery_cursor_and_revision_valid": {
    "timing": "al recuperar o elegir sucesora",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_execution_facts_v1"
   },
   "recovery_timeout_terminal_valid": {
    "timing": "ante timeout o abandono y al declarar salida",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Recovery boundary: successful E9 write/replay does not resolve timeout or abandon execution; fence rejects expired claims.",
    "producer": null
   }
  }
 },
 {
  "rule": "EFFECTIVE_VERDICT_TRANSITIVE_INVALIDATION",
  "scope": "Lectura de veredicto efectivo, cambio material o invalidación.",
  "groups": 3,
  "facts": {
   "effective_verdict_current_evidence": {
    "timing": "al usar veredicto",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_execution_facts_v1"
   },
   "invalidation_material_graph_propagated": {
    "timing": "ante cambio material de dependencia",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The audit-row action does not change the dependency graph of verdicts.",
    "producer": null
   },
   "invalidated_history_preserved": {
    "timing": "al invalidar o revalidar",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The audit-row action does not invalidate or rewrite verdict history.",
    "producer": null
   }
  }
 },
 {
  "rule": "EKB_PREVENTION_CLOSURE",
  "scope": "Inicio de ejecución y cierre de bloque con errores.",
  "groups": 2,
  "facts": {
   "ekb_preflight_relevant_valid": {
    "timing": "antes de ejecutar",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Resolve the occurrence-bound preventive controls from the existing context read log, active PRE_EKB_GATE policy, actual gate executions and independently verified control receipts.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "ekb_error_learning_receipt_valid": {
    "timing": "al cerrar bloque con error nuevo o recurrente",
    "type": "boolean",
    "phase": "OUT",
    "reason": "EKB failure closure boundary: successful E9 ENTER/COMPLETE do not close a block with new or recurrent error. The owner retains learning obligation on failures.",
    "producer": null
   }
  }
 },
 {
  "rule": "EVIDENCE_ENVELOPE_INTEGRITY",
  "scope": "Acreditación, transporte o uso de evidencia.",
  "groups": 5,
  "facts": {
   "evidence_canonical_digest_verified": {
    "timing": "al verificar envelope",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "evidence_identity_and_status_coherent": {
    "timing": "al usar evidencia para decisión",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "evidence_material_transport_verified": {
    "timing": "al transferir o recibir artefacto",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "test_receipt_mode_and_failure_preserved": {
    "timing": "al interpretar recibo de prueba",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The effect receipt is not a test receipt; test-receipt controls remain due in validation.",
    "producer": null
   },
   "causal_lineage_and_execution_layers_proven": {
    "timing": "al acreditar procedencia y ejecución",
    "type": "boolean",
    "phase": "POST",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "FROZEN_OBLIGATION_COVERAGE",
  "scope": "Definición y evaluación del universo de controles.",
  "groups": 3,
  "facts": {
   "coverage_universe_canonical_frozen": {
    "timing": "antes de evaluar",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "coverage_mapping_and_residual_valid": {
    "timing": "al reconciliar cobertura",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "coverage_exclusions_authorized": {
    "timing": "al excluir requisito",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "GOVERNED_ACTIVATION_CUTOVER",
  "scope": "Activación, binding o retiro de control reemplazado.",
  "groups": 4,
  "facts": {
   "activation_scope_and_authority_valid": {
    "timing": "antes de habilitar efecto",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN consumes an admitted contract; it does not activate, replace or retire a capability. The separate governed activation retains those prerequisites.",
    "producer": null
   },
   "activation_live_consumer_evidence_valid": {
    "timing": "antes de activar consumidor",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN consumes an admitted contract; it does not activate, replace or retire a capability. The separate governed activation retains those prerequisites.",
    "producer": null
   },
   "cutover_predecessor_retirement_safe": {
    "timing": "al retirar predecesor",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN consumes an admitted contract; it does not activate, replace or retire a capability. The separate governed activation retains those prerequisites.",
    "producer": null
   },
   "replacement_capability_preservation_real_e2e": {
    "timing": "al acreditar reemplazo efectivo",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN consumes an admitted contract; it does not activate, replace or retire a capability. The separate governed activation retains those prerequisites.",
    "producer": null
   }
  }
 },
 {
  "rule": "GOVERNED_SINGLE_WRITE_ROUTE",
  "scope": "Escritura gobernada, tarea/PR o migración y merge.",
  "groups": 8,
  "facts": {
   "canonical_write_route_valid": {
    "timing": "al resolver writer",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "migration_train_exclusive_valid": {
    "timing": "antes de encolar Train",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The writer neither enqueues nor invokes Merge Train.",
    "producer": null
   },
   "merge_tracking_exact_identity": {
    "timing": "al seguir merge",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The writer has no merge-tracking action.",
    "producer": null
   },
   "canonical_task_identity_owner_unique": {
    "timing": "antes de crear tarea, issue o PR",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The action records a sandbox run; it does not create a task, issue or PR.",
    "producer": null
   },
   "canonical_write_effect_scope_attested": {
    "timing": "antes de efecto de escritura",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "migration_naming_and_applied_recovery_valid": {
    "timing": "al nombrar migración o recuperar aplicada",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The sandbox audit writer does not name or recover a migration.",
    "producer": null
   },
   "mutation_target_explicit_and_read_only_preserved": {
    "timing": "antes de mutar superficie",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_execution_facts_v1"
   },
   "admitted_train_head_immutable": {
    "timing": "desde admisión hasta merge",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The sandbox audit writer does not admit or merge a GitHub Train head.",
    "producer": null
   }
  }
 },
 {
  "rule": "GROUNDED_JUDGMENT_EVIDENCE",
  "scope": "Juicio o afirmación de comportamiento de prueba.",
  "groups": 3,
  "facts": {
   "judgment_exact_subject_and_evidence_valid": {
    "timing": "antes de emitir juicio",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The E9 writer calculates a runtime decision and persists an effect receipt; it does not issue a normative judge verdict or a claim about test behavior. Normative judgments and PG17 claims remain separate.",
    "producer": null
   },
   "judgment_provenance_quality_separate": {
    "timing": "al interpretar procedencia y calidad",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The E9 writer calculates a runtime decision and persists an effect receipt; it does not issue a normative judge verdict or a claim about test behavior. Normative judgments and PG17 claims remain separate.",
    "producer": null
   },
   "test_claim_control_specific_valid": {
    "timing": "al afirmar resultado de prueba",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The E9 writer calculates a runtime decision and persists an effect receipt; it does not issue a normative judge verdict or a claim about test behavior. Normative judgments and PG17 claims remain separate.",
    "producer": null
   }
  }
 },
 {
  "rule": "INCREMENTAL_REUSE_FOCUSED_REPAIR",
  "scope": "Reutilización, cambio incremental o reparación.",
  "groups": 3,
  "facts": {
   "reuse_compatibility_valid": {
    "timing": "al seleccionar material existente",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "repair_scope_impact_valid": {
    "timing": "antes de reparar y reevaluar delta",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The action does not repair an artifact or modify approval scope.",
    "producer": null
   },
   "reused_approval_currentness_valid": {
    "timing": "al reutilizar aprobación",
    "type": "boolean",
    "phase": "POST",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "INSTANCE_CONFIG_NO_HARDCODE",
  "scope": "Diseño de componente común, parámetro o destino ambiental.",
  "groups": 5,
  "facts": {
   "thresholds_from_canonical_config": {
    "timing": "al resolver umbral o valor de instancia",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "engine_instance_neutral": {
    "timing": "al construir motor compartido",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The action does not build a shared engine.",
    "producer": null
   },
   "instance_parity_test_valid": {
    "timing": "al modificar motor compartido",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The action does not modify or test a shared engine.",
    "producer": null
   },
   "environment_destinations_canonical": {
    "timing": "al resolver destino",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "shared_component_ownership_scope_valid": {
    "timing": "al definir o cambiar componente común",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The action consumes the registered writer and does not define or change a shared component.",
    "producer": null
   }
  }
 },
 {
  "rule": "ISOLATED_THREAD_TRANSPORT",
  "scope": "Transporte entre hilos o pasos con riesgo de referencia mutable.",
  "groups": 3,
  "facts": {
   "thread_queue_and_stop_valid": {
    "timing": "al coordinar hilos o cerrar cola",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN is a synchronous typed SQL call, not a thread-queue coordinator or closer.",
    "producer": null
   },
   "step_value_isolation_valid": {
    "timing": "al transferir dato entre pasos",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "transport_no_loss_verified": {
    "timing": "al acreditar conservación y aislamiento",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "LEAST_PRIVILEGE_EXECUTION_BOUNDARY",
  "scope": "Selección de herramienta, comando o efecto autorizado.",
  "groups": 3,
  "facts": {
   "execution_effect_authority_scoped": {
    "timing": "antes de producir efecto",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "execution_environment_minimal_isolated": {
    "timing": "antes de ejecutar comando o código",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Exact admitted dispatch, typed SQL boundary or current normative acceptance gate; not native model or human identity.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "secret_and_safety_boundary_preserved": {
    "timing": "al usar o transportar credenciales y resultados",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Verify the sealed credential-free transport envelope and application role boundary, fixed SQL invoker and persisted reservation; do not infer native provenance.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "LIVE_RULE_REFERENCE_REPLACEMENT",
  "scope": "Promoción, modificación, reemplazo o retiro de regla.",
  "groups": 3,
  "facts": {
   "live_rule_dependencies_valid": {
    "timing": "antes de promover o cambiar referencias",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered single-row writer neither promotes nor replaces nor retires rules; those controls remain in the separate normative migration.",
    "producer": null
   },
   "replacement_coverage_and_trace_valid": {
    "timing": "al sustituir identidad",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered single-row writer neither promotes nor replaces nor retires rules; those controls remain in the separate normative migration.",
    "producer": null
   },
   "retirement_consumer_verified": {
    "timing": "antes de retirar regla o control anterior",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered single-row writer neither promotes nor replaces nor retires rules; those controls remain in the separate normative migration.",
    "producer": null
   }
  }
 },
 {
  "rule": "LOTIZATION_DURABLE_HANDOFF",
  "scope": "Trabajo extenso, cierre de lote o recuperación de checkpoint.",
  "groups": 3,
  "facts": {
   "lot_scope_and_evidence_valid": {
    "timing": "al definir lote y comprobar evidencia",
    "type": "boolean",
    "phase": "OUT",
    "reason": "One fixed audit-row mutation is not a lot definition, lot handoff or checkpoint-recovery operation; execution and effect receipts remain required.",
    "producer": null
   },
   "lot_durable_cursor_current": {
    "timing": "al guardar o recuperar checkpoint",
    "type": "boolean",
    "phase": "OUT",
    "reason": "One fixed audit-row mutation is not a lot definition, lot handoff or checkpoint-recovery operation; execution and effect receipts remain required.",
    "producer": null
   },
   "lot_dependency_and_rediscovery_valid": {
    "timing": "antes de continuar lote dependiente o redescubrir",
    "type": "boolean",
    "phase": "OUT",
    "reason": "One fixed audit-row mutation is not a lot definition, lot handoff or checkpoint-recovery operation; execution and effect receipts remain required.",
    "producer": null
   }
  }
 },
 {
  "rule": "NATIVE_EXECUTOR_PROVENANCE",
  "scope": "Ejecución seleccionada como nativa; antes de ejecutar y al registrar recibo.",
  "groups": 5,
  "facts": {
   "native_executor_mode": {
    "timing": "al comprobar par nativo modo/proveedor",
    "type": "text",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_execution_facts_v1"
   },
   "native_executor_provider": {
    "timing": "al comprobar par nativo modo/proveedor",
    "type": "text",
    "phase": "BOTH",
    "reason": "Read the declared provider from the exact current execution and its operation revision; native authenticity remains a separate mandatory obligation.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "native_session_current": {
    "timing": "al ejecutar o reanudar conversación propietaria",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1",
    "requires_qualified_native_issuer": true,
    "residual_evidence_required": "Native conversation owner and current session require exact independent evidence. Require the independently authorized issuer and exact occurrence-bound Ledger receipt."
   },
   "native_provenance_valid": {
    "timing": "al acreditar procedencia real",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1",
    "requires_qualified_native_issuer": true,
    "residual_evidence_required": "OIDC authenticates transport, not model/provider provenance. Require the independently authorized issuer and exact occurrence-bound Ledger receipt."
   },
   "native_remote_fallback_used": {
    "timing": "al seleccionar o sustituir ejecutor nativo",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1",
    "requires_qualified_native_issuer": true,
    "residual_evidence_required": "Declared mode cannot prove absence of remote fallback. Require the independently authorized issuer and exact occurrence-bound Ledger receipt."
   },
   "native_execution_bound": {
    "timing": "al vincular ejecución y recibo a request/etapa",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "OPERATION_TERMINAL_READBACK",
  "scope": "Transición de estado, promoción o afirmación de cierre.",
  "groups": 3,
  "facts": {
   "operation_lifecycle_layers_valid": {
    "timing": "al interpretar transición y estados",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_execution_facts_v1"
   },
   "operation_terminal_readback_valid": {
    "timing": "al declarar cierre",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 step completion is not operation closure; canonical terminal operation readback remains due at the closing stage.",
    "producer": null
   },
   "operation_applicable_promotion_valid": {
    "timing": "al promover cuando corresponda",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 runtime is not normative promotion; the migration retains promotion gates.",
    "producer": null
   }
  }
 },
 {
  "rule": "OPTIMIZATION_GATES_PARITY",
  "scope": "Cambio de runtime o activación de fast/batch/cache.",
  "groups": 3,
  "facts": {
   "optimized_route_gate_parity": {
    "timing": "antes de activar ruta optimizada",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered writer has one canonical route. Idempotent effect replay is not activation of a fast, batch or cache optimization; optimization controls remain due when runtime changes.",
    "producer": null
   },
   "optimization_measurement_real_comparable": {
    "timing": "al afirmar mejora real",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered writer has one canonical route. Idempotent effect replay is not activation of a fast, batch or cache optimization; optimization controls remain due when runtime changes.",
    "producer": null
   },
   "optimization_reuse_currentness_valid": {
    "timing": "al reutilizar cache o resultado",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered writer has one canonical route. Idempotent effect replay is not activation of a fast, batch or cache optimization; optimization controls remain due when runtime changes.",
    "producer": null
   }
  }
 },
 {
  "rule": "ORDERED_IDEMPOTENT_CALLBACK",
  "scope": "Callback, dispatch asíncrono o evento secuenciado.",
  "groups": 5,
  "facts": {
   "callback_identity_and_timeout_valid": {
    "timing": "al registrar callback o espera",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The fixed synchronous SQL writer does not register or await a callback.",
    "producer": null
   },
   "event_sequence_enforced": {
    "timing": "al recibir evento secuenciado",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The fixed INSERT_NEW is not a sequenced callback event stream; reservation and occurrence checks remain required.",
    "producer": null
   },
   "pending_events_drain_valid": {
    "timing": "al completar precedente con eventos pendientes",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The exact E9 action does not drain a sequenced event queue.",
    "producer": null
   },
   "async_dispatch_ack_correlated": {
    "timing": "al acreditar dispatch",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "async_upstream_output_materialized": {
    "timing": "antes de consumir salida upstream",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact admitted dispatch, typed SQL boundary or current normative acceptance gate; not native model or human identity.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "PARENT_CHILD_RETURN_JOIN",
  "scope": "Invocación hija, retorno de control o cierre coordinado.",
  "groups": 3,
  "facts": {
   "parent_child_binding_valid": {
    "timing": "al invocar hijo y vincular contexto",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "child_return_and_receipt_valid": {
    "timing": "al retornar hijo completado",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 completes the effect step, not the child operation or return to parent.",
    "producer": null
   },
   "parent_join_closure_valid": {
    "timing": "cuando se pretende cerrar padre con join",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 does not evaluate or close a parent join.",
    "producer": null
   }
  }
 },
 {
  "rule": "SCHEDULED_AUTOMATION_LIVENESS",
  "scope": "Inicio, ejecución, suspensión o cierre de automatización autorizada.",
  "groups": 5,
  "facts": {
   "schedule_preservation_authorized": {
    "timing": "al mantener o suspender programación",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN is a single sandbox audit row mutation, not a scheduler task start, scheduled checkpoint, productivity report, backlog exhaustion decision or scheduler state change; the scheduler contract keeps these obligations.",
    "producer": null
   },
   "safe_work_exhaustion_evidenced": {
    "timing": "al pretender cierre o suspensión por agotamiento",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN is a single sandbox audit row mutation, not a scheduler task start, scheduled checkpoint, productivity report, backlog exhaustion decision or scheduler state change; the scheduler contract keeps these obligations.",
    "producer": null
   },
   "run_material_work_attribution_valid": {
    "timing": "al reportar trabajo de corrida",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN is a single sandbox audit row mutation, not a scheduler task start, scheduled checkpoint, productivity report, backlog exhaustion decision or scheduler state change; the scheduler contract keeps these obligations.",
    "producer": null
   },
   "scheduled_start_checkpoint_bound": {
    "timing": "antes de cambio material si contrato exige inicio durable",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN is a single sandbox audit row mutation, not a scheduler task start, scheduled checkpoint, productivity report, backlog exhaustion decision or scheduler state change; the scheduler contract keeps these obligations.",
    "producer": null
   },
   "scheduler_mutation_scope_authorized": {
    "timing": "antes de cambiar scheduler",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN is a single sandbox audit row mutation, not a scheduler task start, scheduled checkpoint, productivity report, backlog exhaustion decision or scheduler state change; the scheduler contract keeps these obligations.",
    "producer": null
   }
  }
 },
 {
  "rule": "SCHEMA_FIRST_DURABLE_READBACK",
  "scope": "Inspección de objeto y verificación de efecto de BD.",
  "groups": 3,
  "facts": {
   "schema_inspection_current": {
    "timing": "antes de consultar objeto no revisado",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "query_result_not_hidden": {
    "timing": "al interpretar consulta o error",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "row_effect_readback_valid": {
    "timing": "después del último writer",
    "type": "boolean",
    "phase": "POST",
    "reason": "Published terminal/readback timing; ENTER precedes the effect.",
    "producer": null
   }
  }
 },
 {
  "rule": "SOURCE_AUTHORITY_RESOLUTION",
  "scope": "Resolución y uso de fuente operativa, soporte visual o artefacto existente. Los controles condicionales también requieren acreditar positivamente su no aplicación según la regla fuente; ausencia o falla de evidencia no equivale a exclusión.",
  "groups": 7,
  "facts": {
   "source_authority_supabase": {
    "timing": "antes de usar fuente como autoridad",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "source_canonical_resolution_valid": {
    "timing": "al resolver fuente canónica",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Resolve the actual E9 source through active canonical policy, classified operation registry and exact admitted PINNED revision; no external hydration or fallback in the typed SQL path. Keep conditional source controls due.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "source_family_classified": {
    "timing": "antes de hidratar fuente",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Resolve the actual E9 source through active canonical policy, classified operation registry and exact admitted PINNED revision; no external hydration or fallback in the typed SQL path. Keep conditional source controls due.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "source_fallback_controlled": {
    "timing": "si se necesita fallback; si no corresponde, acreditar positivamente la no aplicación dentro del mismo control según el contrato de fuente, no omitirlo por ausencia de dato.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Resolve the actual E9 source through active canonical policy, classified operation registry and exact admitted PINNED revision; no external hydration or fallback in the typed SQL path. Keep conditional source controls due.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "source_repository_binding_valid": {
    "timing": "si se usa GitHub como implementación; si no corresponde, acreditar positivamente la no aplicación dentro del mismo control según el contrato de fuente, no omitirlo por ausencia de dato.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Resolve the actual E9 source through active canonical policy, classified operation registry and exact admitted PINNED revision; no external hydration or fallback in the typed SQL path. Keep conditional source controls due.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "source_visual_support_valid": {
    "timing": "si se usa soporte visual; si no corresponde, acreditar positivamente la no aplicación dentro del mismo control según el contrato de fuente, no omitirlo por ausencia de dato.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Resolve the actual E9 source through active canonical policy, classified operation registry and exact admitted PINNED revision; no external hydration or fallback in the typed SQL path. Keep conditional source controls due.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "source_existing_artifact_valid": {
    "timing": "en EVALUATE_EXISTING o REMEDIATE_EXISTING; si no corresponde, acreditar positivamente la no aplicación dentro del mismo control según el contrato de fuente, no omitirlo por ausencia de dato.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Resolve the actual E9 source through active canonical policy, classified operation registry and exact admitted PINNED revision; no external hydration or fallback in the typed SQL path. Keep conditional source controls due.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "SQL_EFFECT_SINGLE_INVOCATION",
  "scope": "Invocación de función SQL con efecto o mutación secuencial.",
  "groups": 3,
  "facts": {
   "sql_effect_invocation_isolated": {
    "timing": "antes de invocar función con efecto",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "sql_effect_cardinality_verified": {
    "timing": "después de invocar efecto",
    "type": "boolean",
    "phase": "POST",
    "reason": "Published terminal/readback timing; ENTER precedes the effect.",
    "producer": null
   },
   "sql_same_row_mutation_statement_valid": {
    "timing": "al modificar misma fila secuencialmente",
    "type": "boolean",
    "phase": "POST",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "STAGE_APPROPRIATE_GENERIC_CONTRACT",
  "scope": "Construcción y consumo de contratos compartidos, admisión, prueba y efecto según etapa, clase, dominio y entorno.",
  "groups": 3,
  "facts": {
   "generic_contract_authority_valid": {
    "timing": "Al resolver operación, destino, invocador, acciones, límites y autoridad vigente antes del efecto; no inferir permiso por estado, RLS o lectura histórica; separar solo lectura de escritura.",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "stage_evidence_applicable": {
    "timing": "Al exigir evidencia de etapa y clase; admitir sandbox expresamente autorizado sin exigir producción ni candidato futuro; bloquear únicamente el efecto dependiente.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "cross_class_control_valid": {
    "timing": "Al probar clases y dominios aplicables: admisión positiva por etapa y dominio, rechazo de ausencia o cruce de autoridad, frontera de producción preservada y reutilización de infraestructura, configuración y escritores existentes.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Cross-class and domain testing belongs to separate validation; E9 must still pass scope and authority gates.",
    "producer": null
   }
  }
 },
 {
  "rule": "UNBIASED_E2E_MUTATION_ORACLE",
  "scope": "Diseño y ejecución de pruebas E2E, negativos o mutaciones exigibles.",
  "groups": 6,
  "facts": {
   "e2e_input_unbiased_valid": {
    "timing": "al preparar E2E",
    "type": "boolean",
    "phase": "OUT",
    "reason": "This event is the sandbox audit-row effect, not preparation or execution of a test oracle; PG17 and separate validation retain all test obligations.",
    "producer": null
   },
   "negative_asserts_exact_control": {
    "timing": "al ejecutar negativo",
    "type": "boolean",
    "phase": "OUT",
    "reason": "This event is the sandbox audit-row effect, not preparation or execution of a test oracle; PG17 and separate validation retain all test obligations.",
    "producer": null
   },
   "mutation_oracle_valid": {
    "timing": "al afirmar resistencia al contraejemplo por mutación",
    "type": "boolean",
    "phase": "OUT",
    "reason": "This event is the sandbox audit-row effect, not preparation or execution of a test oracle; PG17 and separate validation retain all test obligations.",
    "producer": null
   },
   "negative_fixture_baseline_precondition_valid": {
    "timing": "antes de negativo",
    "type": "boolean",
    "phase": "OUT",
    "reason": "This event is the sandbox audit-row effect, not preparation or execution of a test oracle; PG17 and separate validation retain all test obligations.",
    "producer": null
   },
   "oracle_independence_and_protection_as_required": {
    "timing": "cuando contrato exige oráculo independiente u oculto",
    "type": "boolean",
    "phase": "OUT",
    "reason": "This event is the sandbox audit-row effect, not preparation or execution of a test oracle; PG17 and separate validation retain all test obligations.",
    "producer": null
   },
   "test_assertions_null_and_cardinality_fail_closed": {
    "timing": "al definir y ejecutar aserción",
    "type": "boolean",
    "phase": "OUT",
    "reason": "This event is the sandbox audit-row effect, not preparation or execution of a test oracle; PG17 and separate validation retain all test obligations.",
    "producer": null
   }
  }
 },
 {
  "rule": "ZERO_COST_ONLY",
  "scope": "Antes de cada invocación de runtime operativo de perfiles: los seis hechos se evalúan en una sola obligación indivisible. No se admite invocación por cumplimiento parcial, evidencia ausente ni fallback pagado.",
  "groups": 1,
  "facts": {
   "atestacion_requerida_disponible": {
    "timing": "Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered SQL-only audit-row writer has an exact fixed target and no profile runtime invocation. The six indivisible facts remain due before any profile runtime invocation; ZERO_COST_ONLY remains required for the sandbox plan.",
    "producer": null
   },
   "bypass_generador": {
    "timing": "Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered SQL-only audit-row writer has an exact fixed target and no profile runtime invocation. The six indivisible facts remain due before any profile runtime invocation; ZERO_COST_ONLY remains required for the sandbox plan.",
    "producer": null
   },
   "costo_cero_acreditado": {
    "timing": "Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered SQL-only audit-row writer has an exact fixed target and no profile runtime invocation. The six indivisible facts remain due before any profile runtime invocation; ZERO_COST_ONLY remains required for the sandbox plan.",
    "producer": null
   },
   "evidencia_sustituta": {
    "timing": "Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered SQL-only audit-row writer has an exact fixed target and no profile runtime invocation. The six indivisible facts remain due before any profile runtime invocation; ZERO_COST_ONLY remains required for the sandbox plan.",
    "producer": null
   },
   "openai_api_live": {
    "timing": "Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered SQL-only audit-row writer has an exact fixed target and no profile runtime invocation. The six indivisible facts remain due before any profile runtime invocation; ZERO_COST_ONLY remains required for the sandbox plan.",
    "producer": null
   },
   "runtime_real_autorizado": {
    "timing": "Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered SQL-only audit-row writer has an exact fixed target and no profile runtime invocation. The six indivisible facts remain due before any profile runtime invocation; ZERO_COST_ONLY remains required for the sandbox plan.",
    "producer": null
   }
  }
 }
]'::jsonb) LOOP
   SELECT * INTO STRICT exclusion_rule0 FROM plataforma.nucleo_regla_versiones
    WHERE regla=review0->>'rule' AND estado='PUBLICADA' AND vigente_hasta IS NULL
     AND efecto='BLOQUEAR' AND ficha#>>'{aplicabilidad,binding_state}'='UNBOUND'
     AND ficha#>>'{aplicabilidad,scope_semantic}'=review0->>'scope';
   SELECT jsonb_object_agg(req->>'fact_code',jsonb_build_object('timing',req->>'when_due_semantic','type',req->>'value_type'))
   INTO observed_timing0 FROM jsonb_array_elements(exclusion_rule0.ficha#>'{aplicabilidad,groups}') g
   CROSS JOIN LATERAL jsonb_array_elements(g->'requirements') req;
   SELECT jsonb_object_agg(key,jsonb_build_object('timing',value->>'timing','type',value->>'type'))
   INTO expected_timing0 FROM jsonb_each(review0->'facts');
   IF observed_timing0 IS DISTINCT FROM expected_timing0 OR
      jsonb_array_length(exclusion_rule0.ficha#>'{aplicabilidad,groups}')<>(review0->>'groups')::int
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_rule0.regla||': E9 reviewed catalog drift';END IF;
   review_count0:=review_count0+1;
   FOR exclusion_group0 IN SELECT value FROM jsonb_array_elements(exclusion_rule0.ficha#>'{aplicabilidad,groups}') LOOP
    IF jsonb_array_length(exclusion_group0->'required_facts')<>jsonb_array_length(exclusion_group0->'requirements')
      OR jsonb_array_length(exclusion_group0->'required_facts')=0
    THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_rule0.regla||': incomplete reviewed group';END IF;
    FOR exclusion_fact0 IN SELECT value FROM jsonb_array_elements_text(exclusion_group0->'required_facts') LOOP
     review_fact0:=review0#>ARRAY['facts',exclusion_fact0];
     IF review_fact0 IS NULL OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h
       WHERE h.codigo=exclusion_fact0 AND h.tipo_dato=review_fact0->>'type')
     THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_fact0||': reviewed fact type drift';END IF;
     review_disposition0:=CASE WHEN review_fact0->>'phase'='OUT'
       OR (review_fact0->>'phase'='PRE' AND action0='COMPLETE')
       OR (review_fact0->>'phase'='POST' AND action0='ENTER') THEN 'NOT_DUE' ELSE 'APPLICABLE_DUE' END;
     IF review_disposition0='NOT_DUE' THEN
      IF refs0 ? exclusion_fact0 OR (applicability0 ? exclusion_fact0 AND
          applicability0#>>ARRAY[exclusion_fact0,'disposition'] IS DISTINCT FROM 'NOT_DUE')
      THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_fact0||': conflicting reviewed exclusion';END IF;
      applicability0:=applicability0||jsonb_build_object(exclusion_fact0,jsonb_build_object(
       'disposition','NOT_DUE','reason',review_fact0->>'reason',
       'exclusion_basis',jsonb_build_object('rule',exclusion_rule0.regla,'version',exclusion_rule0.version,
        'package_digest',plataforma.nucleo_hash_paquete_v1(exclusion_rule0.regla,exclusion_rule0.version),
        'condition_path',exclusion_group0->'condition_path','policy_sha256',policy_digest0)));
      review_out0:=review_out0+1;
     ELSE
      IF applicability0 ? exclusion_fact0 AND
        applicability0#>>ARRAY[exclusion_fact0,'disposition'] IS DISTINCT FROM 'APPLICABLE_DUE'
      THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_fact0||': conflicting reviewed obligation';END IF;
      applicability0:=applicability0||jsonb_build_object(exclusion_fact0,jsonb_build_object(
       'disposition','APPLICABLE_DUE','reason',review_fact0->>'reason')
       ||CASE WHEN review_fact0 ? 'residual_evidence_required' THEN jsonb_build_object(
        'residual_evidence_required',review_fact0->'residual_evidence_required') ELSE '{}'::jsonb END);
      review_due0:=review_due0+1;
      IF review_fact0->>'producer'='lf_execution_facts_v1' AND NOT refs0 ? exclusion_fact0 THEN
       IF to_regprocedure(step0.resolver_ref) IS DISTINCT FROM to_regprocedure('public.lf_execution_facts_v1(text,text)')
        OR position(quote_literal(exclusion_fact0) in pg_get_functiondef(to_regprocedure(step0.resolver_ref)))=0
       THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_fact0||': existing producer declaration drift';END IF;
       refs0:=refs0||jsonb_build_object(exclusion_fact0,'supabase://public/lf_execution_facts_v1#resolved/'||exclusion_fact0);
       resolved0:=resolved0||jsonb_build_object(exclusion_fact0,producer_sha0);
      END IF;
      IF review_fact0->>'producer'='lf_harness_prepare_fact_material_candidate_v1' AND NOT refs0 ? exclusion_fact0
        AND (review_fact0->'requires_qualified_native_issuer' IS DISTINCT FROM 'true'::jsonb OR native_issuer_count0=1) THEN
       IF position(quote_literal(exclusion_fact0) in pg_get_functiondef(terminal_producer0))=0
       THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_fact0||': material producer declaration drift';END IF;
       refs0:=refs0||jsonb_build_object(exclusion_fact0,'supabase://private/lf_harness_prepare_fact_material_candidate_v1#resolved/'||exclusion_fact0);
       resolved0:=resolved0||jsonb_build_object(exclusion_fact0,terminal_digest0);
      END IF;
      IF refs0 ? exclusion_fact0 THEN review_bound0:=review_bound0+1;
      ELSE review_gap0:=review_gap0+1;END IF;
     END IF;
    END LOOP;
   END LOOP;
  END LOOP;
  IF review_count0<>38 OR review_due0<>review_bound0+review_gap0
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Reviewed E9 catalog coverage drift';END IF;
  RAISE NOTICE 'D04_E9_CATALOG_REVIEW action=% rules=% due=% excluded=% declared_provider=% unresolved_provider=% effect_authority=false',
    action0,review_count0,review_due0,review_out0,review_bound0,review_gap0;



  SELECT resolver_id INTO STRICT digest0 FROM private.lf_evidence_resolver_registry_v1
   WHERE active AND provider='SUPABASE' AND trust_level='TRUSTED_PROVIDER_BOUND'
   AND verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST';
  outputs0:=jsonb_build_array(jsonb_build_object('output_code','SANDBOX_'||action0||'_READBACK',
   'resolver_id',digest0,'fact_resolver_refs',refs0,'fact_resolver_definition_sha256',resolved0)
   ||CASE WHEN action0='COMPLETE' THEN jsonb_build_object('source_action','ENTER') ELSE '{}'::jsonb END);
  events0:=events0||jsonb_build_array(jsonb_build_object('step_id',step_id0,'harness_action',action0,
   'event_code',em0.event_type,'event_contract_sha256',em0.contract_sha256,'step_contract_sha256',step_sha0,
   'producer_ref',step0.resolver_ref,'producer_definition_sha256',producer_sha0,
   'normative_outputs',outputs0,'normative_applicability',applicability0));
 END LOOP;
 code0:=base0.contract_code||'-D04-E9';
 decl0:=jsonb_build_object('operation_code',op0,'contract_code',code0,'contract_path',tr.target_path,
  'allowed',base0.allowed||jsonb_build_object('effect_class','SANDBOX_SCOPED_WRITE','authority_ceiling','CONTEXT_DECLARATION_ONLY',
   'prevention_preflight',jsonb_build_object('required_before_write',ekb_policy0,
    'policy_source_readback_sha256',private.lf_sha256_jsonb_v1(ekb_sources0),
    'policy_sha256',private.lf_sha256_jsonb_v1(ekb_policy0),
    'source_contract_attested',false,'occurrence_receipt_required',true,
    'effect_authority',false),
   'shared_evidence_sources',jsonb_build_object('operation_code','*',
    'EKB_PREVENTION_CLOSURE',jsonb_build_object('source_step_contract','PRE_EKB_GATE',
     'context_reader','public.lf_harness_context_read_v1(text,text,text[],text[])',
     'anchor','public.fn_lf_evidence_ledger_anchor_v1','material_resolver_definition_sha256',terminal_digest0,
     'requires_executed_control_evidence',true,'source_authority_granted',false),
    'NATIVE_EXECUTOR_PROVENANCE',jsonb_build_object('technical_execution_binding',true,
     'material_resolver_definition_sha256',terminal_digest0,'requires_independent_native_attestation',true,
     'native_runtime_attested',false,'source_authority_granted',false,
     'assurance_boundary',jsonb_build_object(
      'scope','ANY_AUTHORIZED_OPERATION',
      'operational_execution',jsonb_build_object('assurance_level','OPERATIONAL_EXECUTION_BOUND',
       'sources',jsonb_build_array('public.lf_execution_owner_declare_v1','public.lf_execution_facts_v1',
        'private.lf_execution_pins_v1','private.lf_orchestrator_dispatch_receipts_v1'),
       'facts',jsonb_build_array('native_execution_bound'),'provider_identity_proven',false),
      'documentary_readback',jsonb_build_object('assurance_level','DOCUMENTARY_READBACK_CONSISTENT',
       'validator','check_native_provenance_readback','provider_identity_proven',false),
      'native_provider_session',jsonb_build_object('assurance_level','NATIVE_PROVIDER_SESSION_ATTESTED',
       'facts',jsonb_build_array('native_provenance_valid','native_session_current','native_remote_fallback_used'),
       'requires_exact_occurrence',true,'requires_authorized_issuer',true,
       'judge_independence_is_separate',true,'effect_authority_granted',false)),
     'issuer_discovery',jsonb_build_object('interface_status','CANDIDATE_NOT_HOMOLOGATED','provider','GOVERNED_EXTERNAL','verification_method','NATIVE_PROVIDER_SESSION_ATTESTATION_V1',
      'qualified_issuer_count',native_issuer_count0,'resolver_id',CASE WHEN native_issuer_count0=1 THEN native_issuer_resolver0 END,
      'issuer_registration_performed',false,'independent_provider_readback_required',true,'signature_only_sufficient',false))),
   'technical_decision_boundary',jsonb_build_object('mode','TECHNICAL_CONTRACT_ONLY','human_decision_required',false,
   'scope','SANDBOX_ONLY','target_code','REGISTER_RUN_LF','action','REGISTER_RUN',
   'mutation_kind','INSERT_NEW','max_rows',1,'production_allowed',false,
   'normative_approval_substitution_allowed',false,'policy_sha256',policy_digest0),
   'tenant_boundary_model',jsonb_build_object('mode','SINGLE_DOMAIN_AUDIT_MARKER','domain_code',policy0->>'domain_code',
    'target_code','REGISTER_RUN_LF','action','REGISTER_RUN','tenant_data_allowed',false,'policy_sha256',policy_digest0),
   'lifecycle',jsonb_build_object('domain',prior0.allowed#>>'{lifecycle,domain}','version',(prior0.allowed#>>'{lifecycle,version}')::int+1,
    'predecessor',jsonb_build_object('contract_code',prior0.contract_code,'contract_sha256',prior0.contract_sha,'version',prior0.allowed#>'{lifecycle,version}'),'events',events0)),
  'blocked',base0.blocked,'required_before_write',base0.required_before_write,'required_after_write',base0.required_after_write);
 digest0:=private.lf_sha256_jsonb_v1(decl0);
 INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,contract_sha,allowed,blocked,
  required_before_write,required_after_write,status,created_by_execution_id)
 VALUES(op0,code0,tr.target_path,digest0,decl0->'allowed',decl0->'blocked',decl0->'required_before_write',
  decl0->'required_after_write','CANDIDATO_READ_ONLY',actor0) ON CONFLICT(operation_code,contract_code) DO NOTHING;
 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_contracts c WHERE c.operation_code=op0 AND c.contract_code=code0
  AND c.contract_sha=digest0 AND c.allowed=decl0->'allowed' AND c.status='CANDIDATO_READ_ONLY'
  AND c.allowed->'runtime_effect_enabled'='false'::jsonb AND c.allowed->'production_allowed'='false'::jsonb)
 OR EXISTS(SELECT 1 FROM public.lf_operation_effect_guard WHERE execution_id=actor0)
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='E9 candidate readback drift';END IF;
 RAISE NOTICE 'D04_E9_DECLARATION_READBACK actions=2 groups=7 contract=% step=% effect_authority=false runtime_activation=false',digest0,step_sha0;
END $d04_e9_declaration$;

-- Reuse the D03 declaration-to-successor algorithm for the entire effective
-- package, scoped to the same governed sandbox operation. An absent declaration
-- cannot become NOT_DUE. No judgment is synthesized and no historical row edited.
DO $d04_package$
DECLARE
 prior plataforma.nucleo_regla_versiones%ROWTYPE; stage0 record;
 moments0 jsonb; moment0 jsonb; group0 jsonb; fact0 text;
 refs0 jsonb; local_refs0 jsonb; groups0 jsonb; group_moments0 jsonb;
 gaps0 jsonb; all_gaps0 jsonb:='[]'::jsonb;
 ref0 text; digest0 text; parts0 text[]; resolver0 text; explicit0 jsonb;
 n int; verified0 int; due0 int; not_due0 int; group_bad0 boolean;
 disposition0 text; metadata0 jsonb; tests0 jsonb; proposal0 jsonb; issue0 text;
 result0 jsonb; candidate0 int; package0 text; proposed0 int:=0; promoted0 int:=0;
 inspected0 int:=0; pending_judgment0 jsonb:='[]'::jsonb;
BEGIN
 SELECT s.stage,s.nucleo_nodo INTO STRICT stage0 FROM private.lf_lifecycle_stages_v1 s
 WHERE s.code='FORMALIZATION' AND s.effect_stage AND s.normative_basis='CURRENT';
 SELECT resolver_id INTO STRICT resolver0 FROM private.lf_evidence_resolver_registry_v1
 WHERE active AND provider='SUPABASE' AND trust_level='TRUSTED_PROVIDER_BOUND'
 AND verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST';
 SELECT coalesce(jsonb_agg(DISTINCT jsonb_build_object(
   'context',jsonb_build_object('selector_kind','SHARED_EVENT_ACTION_CONTRACT',
    'domain',c.allowed#>>'{lifecycle,domain}','harness_action',em.harness_event,
    'lifecycle_stage',st.stage,'occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
    'event_contract_ref','supabase://private/lf_event_type_contracts_v2/'||v.event_type,
    'event_contract_sha256',v.contract_sha256,'effect_scope','EFFECT','operation_code',c.operation_code),
   'outputs',ev->'normative_outputs','applicability',ev->'normative_applicability',
   'producer_ref',ev->>'producer_ref','producer_digest',ev->>'producer_definition_sha256',
   'exclusion_source',jsonb_build_object('contract_code',c.contract_code,'contract_sha256',c.contract_sha))),'[]'::jsonb)
 INTO moments0
 FROM public.lf_operation_contracts c
 CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(c.allowed#>'{lifecycle,events}')='array'
  THEN c.allowed#>'{lifecycle,events}' ELSE '[]'::jsonb END) q(ev)
 JOIN public.lf_operation_step_contracts sc ON sc.operation_code=c.operation_code
  AND sc.step_id=ev->>'step_id' AND sc.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
 JOIN private.lf_lifecycle_stages_v1 st ON st.stage=private.lf_step_stage_v1(c.operation_code,sc.step_id)
 JOIN private.lf_harness_event_map_v1 em ON em.event_code=ev->>'event_code' AND em.harness_event=ev->>'harness_action'
 JOIN public.v_lf_event_contract_provenance_effective_v4 v ON v.event_type=em.event_code
  AND v.contract_sha256=ev->>'event_contract_sha256' AND v.provenance_valid
 JOIN pg_proc p ON p.oid=to_regprocedure(ev->>'producer_ref') AND p.prokind='f'
 WHERE c.operation_code='HARNESS_SANDBOX_AUDIT_LF'
 AND c.allowed#>>'{lifecycle,domain}'='plataforma'
 AND c.allowed->'sandbox_only'='true'::jsonb AND c.allowed->'production_allowed'='false'::jsonb
 AND st.effect_stage AND st.stage=stage0.stage AND st.normative_basis='CURRENT'
 AND ev->>'step_contract_sha256'=private.lf_step_contract_set_v1(c.operation_code)->>sc.step_id
 AND ev->>'producer_definition_sha256'=encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex')
 AND jsonb_typeof(ev->'normative_outputs')='array'
 AND em.harness_event IN ('ENTER','COMPLETE') AND c.allowed->>'effect_class'='SANDBOX_SCOPED_WRITE'
 AND ((c.status='ACTIVE_ENFORCEMENT' AND c.allowed->'runtime_effect_enabled'='true'::jsonb)
  OR (c.status='CANDIDATO_READ_ONLY' AND c.allowed->'runtime_effect_enabled'='false'::jsonb
   AND c.allowed->>'authority_ceiling'='CONTEXT_DECLARATION_ONLY' AND c.contract_code LIKE '%-D04-E9'));
 IF jsonb_array_length(moments0)<>2 OR (SELECT count(DISTINCT m#>>'{context,harness_action}')
   FROM jsonb_array_elements(moments0) m)<>2
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(moments0) m
   WHERE m#>>'{context,effect_scope}' IS DISTINCT FROM 'EFFECT'
    OR m#>>'{context,lifecycle_stage}' IS DISTINCT FROM stage0.stage
    OR m#>>'{context,operation_code}' IS DISTINCT FROM 'HARNESS_SANDBOX_AUDIT_LF')
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='D04 exact EFFECT declaration set unresolved';END IF;
 -- The existing historical v3 package remains intact. This discovery set
 -- must not require D03 to materialize obligations for D04 or infer an
 -- exclusion from missing declarations. Release still checks every effective
 -- blocking rule and requires a competent judgment for each successor.
 RAISE NOTICE 'D04_EFFECT_PACKAGE_SCOPE actions=2 effect_scope=EFFECT historical_rebind=false effect_authority=false';
 FOR prior IN SELECT p.* FROM plataforma.nucleo_regla_versiones p
 WHERE p.estado='PUBLICADA' AND p.vigente_hasta IS NULL AND p.efecto='BLOQUEAR'
 AND p.regla<>'VERSIONED_CONTRACT_BOUNDARY' AND p.ficha#>>'{aplicabilidad,binding_state}'='UNBOUND'
 AND EXISTS(SELECT 1 FROM plataforma.nucleo_reglas_efectivas_v1(stage0.nucleo_nodo,transaction_timestamp()) e
  WHERE e.regla=p.regla AND e.version=p.version) ORDER BY p.regla
 LOOP
  inspected0:=inspected0+1;groups0:='[]'::jsonb;gaps0:='[]'::jsonb;
  IF (SELECT count(DISTINCT x#>>'{context,harness_action}') FROM jsonb_array_elements(moments0) x
    WHERE x#>>'{context,effect_scope}'='EFFECT')<>2 THEN
   gaps0:=gaps0||jsonb_build_array(jsonb_build_object('reason','EFFECT_EVENT_DECLARATIONS_MISSING'));
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(moments0) x GROUP BY x->'context' HAVING count(*)<>1) THEN
   gaps0:=gaps0||jsonb_build_array(jsonb_build_object('reason','AMBIGUOUS_EVENT_DECLARATION'));
  END IF;
  FOR group0 IN SELECT value FROM jsonb_array_elements(prior.ficha#>'{aplicabilidad,groups}') LOOP
   refs0:='{}'::jsonb;group_moments0:='[]'::jsonb;group_bad0:=false;
   FOR moment0 IN SELECT value FROM jsonb_array_elements(moments0) ORDER BY value->'context' LOOP
    due0:=0;not_due0:=0;local_refs0:='{}'::jsonb;
    FOR fact0 IN SELECT value FROM jsonb_array_elements_text(group0->'required_facts') LOOP
     SELECT count(*),min(d->'fact_resolver_refs'->>fact0),min(d->'fact_resolver_definition_sha256'->>fact0)
      INTO n,ref0,digest0 FROM jsonb_array_elements(moment0->'outputs') d
      WHERE d->>'resolver_id'=resolver0 AND jsonb_typeof(d->'fact_resolver_refs'->fact0)='string';
     explicit0:=moment0->'applicability'->fact0;
     IF n=0 AND explicit0->>'disposition'='NOT_DUE'
       AND jsonb_typeof(explicit0->'reason')='string' AND nullif(btrim(explicit0->>'reason'),'') IS NOT NULL THEN
      not_due0:=not_due0+1;CONTINUE;
     END IF;
     parts0:=regexp_match(coalesce(ref0,''),'^supabase://([a-z_][a-z0-9_]*)/([a-z_][a-z0-9_]*)#resolved/([a-zA-Z0-9_]+)$');
     verified0:=0;
     IF n=1 AND parts0 IS NOT NULL AND parts0[3]=fact0 THEN
      SELECT count(*) INTO verified0 FROM pg_proc f JOIN pg_namespace ns ON ns.oid=f.pronamespace
       WHERE f.prokind='f' AND ns.nspname=parts0[1] AND f.proname=parts0[2]
        AND encode(sha256(convert_to(pg_get_functiondef(f.oid),'UTF8')),'hex')=
         coalesce(digest0,CASE WHEN f.oid=to_regprocedure(moment0->>'producer_ref') THEN moment0->>'producer_digest' END);
     END IF;
     IF n<>1 OR verified0<>1 OR (explicit0 IS NOT NULL AND explicit0->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE') THEN
      group_bad0:=true;
      gaps0:=gaps0||jsonb_build_array(jsonb_build_object('condition_path',group0->'condition_path',
       'fact',fact0,'context',moment0->'context','declared_candidates',n,'verified_resolvers',verified0,
       'reason',CASE WHEN n=0 THEN 'DECLARATION_OR_APPLICABILITY_MISSING' WHEN n<>1 THEN 'DECLARATION_AMBIGUOUS'
        WHEN verified0<>1 THEN 'RESOLVER_DEFINITION_UNVERIFIED' ELSE 'CONFLICTING_APPLICABILITY_DECLARATION' END));
     ELSE
      local_refs0:=local_refs0||jsonb_build_object(fact0,ref0);
      IF NOT refs0 ? fact0 THEN refs0:=refs0||jsonb_build_object(fact0,ref0); END IF;
      due0:=due0+1;
     END IF;
    END LOOP;
    disposition0:=CASE WHEN due0=jsonb_array_length(group0->'required_facts') THEN 'APPLICABLE_DUE'
     WHEN not_due0=jsonb_array_length(group0->'required_facts') THEN 'NOT_DUE' END;
    IF disposition0 IS NULL THEN group_bad0:=true;
    ELSE
     group_moments0:=group_moments0||jsonb_build_array(jsonb_build_object('context',moment0->'context','disposition',disposition0)
      ||CASE WHEN disposition0='APPLICABLE_DUE' THEN jsonb_build_object('fact_resolver_refs',local_refs0)
        ELSE jsonb_build_object('exclusion_source',moment0->'exclusion_source') END);
    END IF;
   END LOOP;
   IF NOT group_bad0 AND jsonb_array_length(group_moments0)=jsonb_array_length(moments0)
    AND ((SELECT count(*) FROM jsonb_object_keys(refs0))=jsonb_array_length(group0->'required_facts')
     OR (refs0='{}'::jsonb AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(group_moments0) x
       WHERE x->>'disposition' IS DISTINCT FROM 'NOT_DUE'))) THEN
    groups0:=groups0||jsonb_build_array(group0||jsonb_build_object('moments',group_moments0,'fact_resolver_refs',refs0));
   ELSE gaps0:=gaps0||jsonb_build_array(jsonb_build_object('condition_path',group0->'condition_path',
    'reason','GROUP_POSITIVE_BINDING_INCOMPLETE','required_facts',group0->'required_facts'));END IF;
  END LOOP;
  IF jsonb_array_length(gaps0)>0 OR jsonb_array_length(groups0)<>jsonb_array_length(prior.ficha#>'{aplicabilidad,groups}') THEN
   all_gaps0:=all_gaps0||jsonb_build_array(jsonb_build_object('rule',prior.regla,'version',prior.version,'gaps',gaps0));CONTINUE;
  END IF;
  metadata0:=(prior.ficha->'aplicabilidad')||jsonb_build_object('binding_state','BOUND','groups',groups0);
  issue0:=plataforma.nucleo_aplicabilidad_metadata_problema_v1(prior.condicion,metadata0);
  IF issue0 IS NOT NULL THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=prior.regla||':'||issue0; END IF;
  SELECT jsonb_agg(jsonb_build_object('casuistica',t.casuistica,'entrada',t.entrada,'esperado',t.esperado) ORDER BY t.n)
   INTO tests0 FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=prior.regla AND t.version=prior.version;
  IF jsonb_typeof(tests0) IS DISTINCT FROM 'array' OR jsonb_array_length(tests0)=0 THEN
   RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL=prior.regla;END IF;
  proposal0:=prior.ficha||jsonb_build_object('tipo','CAMBIO','origen',jsonb_build_object('tipo','MIGRACION',
   'ref','lf_harness_d04_sandbox_effect_authority_v1','solicitante',prior.ficha->>'dueno'),'aplicabilidad',metadata0,'pruebas',tests0);
  candidate0:=NULL;
  SELECT version INTO candidate0 FROM plataforma.nucleo_regla_versiones
   WHERE regla=prior.regla AND estado='CANDIDATA' AND ficha=proposal0-'pruebas';
  IF candidate0 IS NULL THEN
   result0:=plataforma.nucleo_regla_proponer_v1(proposal0,true);
   IF result0->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN
    RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL=result0::text;END IF;
   candidate0:=(result0->>'version')::int;
  END IF;
  proposed0:=proposed0+1;
  package0:=plataforma.nucleo_hash_paquete_v1(prior.regla,candidate0);
  IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_juicios j WHERE j.regla=prior.regla AND j.version=candidate0
   AND j.hash_evaluado=package0 AND j.veredicto='PASS') THEN
   pending_judgment0:=pending_judgment0||jsonb_build_array(jsonb_build_object('rule',prior.regla,'version',candidate0,'package',package0));
   CONTINUE;
  END IF;
  result0:=plataforma.nucleo_regla_promover_v1(prior.regla,NULL);
  IF result0->>'resultado' IS DISTINCT FROM 'PROMOVIDA_AUTO' THEN
   RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL=result0::text;END IF;
  promoted0:=promoted0+1;
 END LOOP;
 RAISE NOTICE 'D04_EFFECTIVE_PACKAGE_BINDING %',jsonb_build_object('inspected',inspected0,
  'qualified_moments',jsonb_array_length(moments0),'proposed',proposed0,'promoted',promoted0,
  'pending_judgments',pending_judgment0,'unresolved_rules',jsonb_array_length(all_gaps0),'effect_authority',false);
 -- Report the first exact missing producer obligation without logging a huge
 -- repeated cross product. The release gate reports every remaining rule.
 IF jsonb_array_length(all_gaps0)>0 THEN
  RAISE NOTICE 'D04_EFFECTIVE_PACKAGE_FIRST_GAP %',jsonb_build_object('rule',all_gaps0#>'{0,rule}',
   'version',all_gaps0#>'{0,version}','gap',all_gaps0#>'{0,gaps,0}');
  -- Preserve the complete unresolved fact/action set for the next admitted
  -- repair, without leaking execution data or substituting a first-gap loop.
  RAISE NOTICE 'D04_EFFECTIVE_PACKAGE_RESIDUAL %',(SELECT jsonb_agg(jsonb_build_object(
   'rule',rr->>'rule','gaps',(SELECT jsonb_agg(DISTINCT jsonb_build_object(
    'fact',gg->>'fact','action',gg#>>'{context,harness_action}','reason',gg->>'reason'))
    FROM jsonb_array_elements(rr->'gaps') gg WHERE gg ? 'fact')))
   FROM jsonb_array_elements(all_gaps0) rr);
 END IF;
END $d04_package$;

-- A proposal cannot authorize itself. This publication gate is intentionally
-- fail-closed until the exact producer declarations and a competent judgment
-- exist. Never turn the current UNBOUND obligations into NOT_DUE to pass.
DO $d04_release$
DECLARE v plataforma.nucleo_regla_versiones%ROWTYPE; c public.lf_operation_contracts%ROWTYPE;
 current0 record; stage0 record; group0 jsonb; context0 jsonb; selected0 jsonb;
 proof0 jsonb; digest0 text; result0 jsonb; unresolved0 jsonb:='[]'::jsonb;
 contract_count0 int; expected_rules0 int:=0; judged_rules0 int:=0;
 release_actor0 text; release_allowed0 jsonb; release_code0 text; release_decl0 jsonb; release_sha0 text;
BEGIN
 SELECT * INTO STRICT v FROM plataforma.nucleo_regla_versiones
 WHERE regla='VERSIONED_CONTRACT_BOUNDARY' AND version=4;
 IF v.ficha#>>'{aplicabilidad,binding_state}' IS DISTINCT FROM 'BOUND'
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'; END IF;
 SELECT s.stage,s.nucleo_nodo INTO STRICT stage0 FROM private.lf_lifecycle_stages_v1 s
 WHERE s.code='FORMALIZATION' AND s.effect_stage AND s.normative_basis='CURRENT';
 SELECT count(*) INTO contract_count0 FROM public.lf_operation_contracts
 WHERE operation_code='HARNESS_SANDBOX_AUDIT_LF' AND status='ACTIVE_ENFORCEMENT'
  AND allowed->>'effect_class'='SANDBOX_SCOPED_WRITE'
  AND allowed->'sandbox_only'='true'::jsonb AND allowed->'production_allowed'='false'::jsonb
  AND allowed->'runtime_effect_enabled'='true'::jsonb;
 -- Resolve the immutable declaration first. Its SHA is referenced by
 -- positive exclusions in the normative packages and must never change.
 SELECT * INTO STRICT c FROM public.lf_operation_contracts WHERE operation_code='HARNESS_SANDBOX_AUDIT_LF'
  AND contract_code LIKE '%-D04-E9' AND status='CANDIDATO_READ_ONLY'
  AND allowed->>'effect_class'='SANDBOX_SCOPED_WRITE'
  AND allowed->'sandbox_only'='true'::jsonb AND allowed->'production_allowed'='false'::jsonb
  AND allowed->'runtime_effect_enabled'='false'::jsonb;
 IF c.contract_sha IS DISTINCT FROM private.lf_sha256_jsonb_v1(jsonb_build_object(
  'operation_code',c.operation_code,'contract_code',c.contract_code,'contract_path',c.contract_path,
  'allowed',c.allowed,'blocked',c.blocked,'required_before_write',c.required_before_write,'required_after_write',c.required_after_write))
 OR c.allowed#>'{prevention_preflight,occurrence_receipt_required}' IS DISTINCT FROM 'true'::jsonb
 OR c.allowed#>'{prevention_preflight,policy_sha256}' IS DISTINCT FROM
    to_jsonb(private.lf_sha256_jsonb_v1(c.allowed#>'{prevention_preflight,required_before_write}'))
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='D04 declaration or preventive policy integrity unresolved';END IF;
 -- Check the complete applicable package, not only this one rule. Report all
 -- unresolved entries so a subsequent governed repair can use exact evidence.
 FOR current0 IN SELECT DISTINCT r.regla,r.version,p.ficha,p.condicion
   FROM plataforma.nucleo_reglas_efectivas_v1(stage0.nucleo_nodo,transaction_timestamp()) r
   JOIN plataforma.nucleo_regla_versiones p ON p.regla=r.regla AND p.version=r.version
   WHERE p.efecto='BLOQUEAR' AND p.regla<>v.regla LOOP
  expected_rules0:=expected_rules0+1;
  IF current0.ficha#>>'{aplicabilidad,binding_state}' IS DISTINCT FROM 'BOUND'
  THEN
   -- Carry the precise outstanding obligation into the admitted D07 incident.
   -- A registry row or group name is not a competent fact producer.
   SELECT coalesce(jsonb_agg(jsonb_build_object(
    'condition_path',g->'condition_path','required_facts',g->'required_facts',
    'requirements',g->'requirements') ORDER BY g->'condition_path'),'[]'::jsonb)
   INTO group0
   FROM jsonb_array_elements(CASE WHEN jsonb_typeof(current0.ficha#>'{aplicabilidad,groups}')='array'
    THEN current0.ficha#>'{aplicabilidad,groups}' ELSE '[]'::jsonb END) g;
   unresolved0:=unresolved0||jsonb_build_array(jsonb_build_object(
    'rule',current0.regla,'version',current0.version,
    'binding',current0.ficha#>>'{aplicabilidad,binding_state}','groups',group0));
  ELSE
   IF EXISTS(SELECT 1 FROM plataforma.nucleo_juicios j WHERE j.regla=current0.regla
     AND j.version=current0.version AND j.hash_evaluado=plataforma.nucleo_hash_paquete_v1(current0.regla,current0.version)
     AND j.veredicto='PASS') THEN judged_rules0:=judged_rules0+1;
   ELSE unresolved0:=unresolved0||jsonb_build_array(jsonb_build_object('rule',current0.regla,
    'version',current0.version,'reason','Exact competent judgment missing'));END IF;
   FOR context0 IN SELECT DISTINCT m->'context'
     FROM jsonb_array_elements(v.ficha#>'{aplicabilidad,groups}') g
     CROSS JOIN LATERAL jsonb_array_elements(g->'moments') m
     WHERE m#>>'{context,effect_scope}'='EFFECT' LOOP
    selected0:=plataforma.nucleo_aplicabilidad_grupos_v1(current0.condicion,current0.ficha->'aplicabilidad',
     (context0-'selector_kind')||jsonb_build_object('operation_code','HARNESS_SANDBOX_AUDIT_LF',
      'operation_revision_sha256',public.lf_operation_revision_sha256_v1('HARNESS_SANDBOX_AUDIT_LF')));
    IF selected0->>'status' IS DISTINCT FROM 'SELECTED' THEN
     unresolved0:=unresolved0||jsonb_build_array(jsonb_build_object('rule',current0.regla,'version',current0.version,'context',context0,'status',selected0->>'status','reason',selected0->>'reason'));
    END IF;
   END LOOP;
  END IF;
 END LOOP;
 IF jsonb_array_length(unresolved0)>0 OR expected_rules0<>42 OR judged_rules0<>expected_rules0
   OR contract_count0>1 THEN
  RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=jsonb_build_object(
   'candidate_version',v.version,'unresolved_rules',unresolved0,'expected_other_rules',expected_rules0,
   'exact_other_judgments',judged_rules0,'active_sandbox_contracts',contract_count0,
   'effect_authority',false)::text;
 END IF;
 -- Reuse an actual competent judgment on exactly this candidate. No generic
 -- PASS, copied score, or fabricated ledger claim can substitute.
 digest0:=plataforma.nucleo_hash_paquete_v1(v.regla,v.version);
 IF v.estado='CANDIDATA' THEN
  IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_juicios j WHERE j.regla=v.regla AND j.version=v.version
   AND j.hash_evaluado=digest0 AND j.veredicto='PASS')
  THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL='Exact competent candidate judgment required'; END IF;
  result0:=plataforma.nucleo_regla_promover_v1(v.regla,NULL);
  IF result0->>'resultado' IS DISTINCT FROM 'PROMOVIDA_AUTO'
  THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL=result0::text; END IF;
 ELSIF v.estado IS DISTINCT FROM 'PUBLICADA' OR v.vigente_hasta IS NOT NULL
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_regla_versiones n WHERE n.regla=v.regla AND n.version=v.version
    AND n.estado='PUBLICADA' AND n.vigente_hasta IS NULL AND n.ficha#>>'{aplicabilidad,binding_state}'='BOUND'
    AND plataforma.nucleo_hash_paquete_v1(n.regla,n.version)=digest0)
 OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_juicios j WHERE j.regla=v.regla AND j.version=v.version
    AND j.hash_evaluado=digest0 AND j.veredicto='PASS')
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED';END IF;
 -- Never replace the source declaration: exclusions bind its exact digest.
 -- Publish a separate operational successor only after all competent
 -- judgments, and retain the actual per-occurrence PEP/ledger checks.
 IF EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.operation_code=c.operation_code AND e.status='IN_PROGRESS')
 OR jsonb_array_length(c.allowed#>'{sandbox_construction,targets}') IS DISTINCT FROM 1
 OR c.allowed#>>'{sandbox_construction,targets,0,schema}' IS DISTINCT FROM 'public'
 OR c.allowed#>>'{sandbox_construction,targets,0,relation}' IS DISTINCT FROM 'lf_sandbox_runs'
 OR c.allowed#>>'{sandbox_construction,targets,0,invoker_ref}' IS DISTINCT FROM 'private.lf_sandbox_run_record_v2(text,jsonb,jsonb)'
 OR (SELECT count(*) FROM jsonb_object_keys(c.allowed#>'{sandbox_construction,targets,0,actions}'))<>1
 OR c.allowed#>>'{sandbox_construction,targets,0,actions,REGISTER_RUN,mutation_kind}' IS DISTINCT FROM 'INSERT_NEW'
 OR c.allowed#>'{sandbox_construction,targets,0,actions,REGISTER_RUN,max_rows}' IS DISTINCT FROM '1'::jsonb
 OR c.allowed#>'{sandbox_construction,targets,0,actions,REGISTER_RUN,row_constraint,fixed_equals,production_blocked}' IS DISTINCT FROM 'true'::jsonb
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL='D04 operational successor scope unresolved';END IF;
 -- Actual release authority remains the admitted migration execution.
 SELECT e.execution_id INTO STRICT release_actor0 FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_code ~ '^[0-9]{14}_lf_harness_d04_sandbox_effect_authority_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(release_actor0)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'NORMATIVE_DECLARATION_TRAIN_AUTHORITY_REQUIRED';END IF;
 release_code0:=c.contract_code||'-ACTIVE';
 release_allowed0:=(c.allowed-'authority_ceiling')||jsonb_build_object('runtime_effect_enabled',true);
 release_decl0:=jsonb_build_object('operation_code',c.operation_code,'contract_code',release_code0,
  'contract_path',c.contract_path,'allowed',release_allowed0,'blocked',c.blocked,
  'required_before_write',c.required_before_write,'required_after_write',c.required_after_write);
 release_sha0:=private.lf_sha256_jsonb_v1(release_decl0);
 INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,contract_sha,allowed,blocked,
  required_before_write,required_after_write,status,created_by_execution_id)
 VALUES(c.operation_code,release_code0,c.contract_path,release_sha0,release_allowed0,c.blocked,
  c.required_before_write,c.required_after_write,'ACTIVE_ENFORCEMENT',release_actor0)
 ON CONFLICT(operation_code,contract_code) DO NOTHING;
 IF (SELECT count(*) FROM public.lf_operation_contracts x WHERE x.operation_code=c.operation_code
   AND x.status='ACTIVE_ENFORCEMENT' AND x.allowed->>'effect_class'='SANDBOX_SCOPED_WRITE')<>1
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_contracts x WHERE x.operation_code=c.operation_code
  AND x.contract_code=release_code0 AND x.contract_sha=release_sha0 AND x.allowed=release_allowed0
  AND x.status='ACTIVE_ENFORCEMENT' AND x.allowed->'production_allowed'='false'::jsonb)
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_contracts x WHERE x.operation_code=c.operation_code
  AND x.contract_code=c.contract_code AND x.contract_sha=c.contract_sha AND x.status='CANDIDATO_READ_ONLY')
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL='D04 operational successor readback drift';END IF;
 RAISE NOTICE 'D04_RELEASE_CONTRACT_READY exact_judgments=% active_contracts=1 occurrence_effect_authority=false',judged_rules0+1;
END $d04_release$;

COMMIT;
;
           IF evidence0<>1 THEN reason0:='PRODUCER_ACCREDITATION_RUNTIME_EVIDENCE_UNVERIFIED';END IF;
          END IF;
         END IF;
        END IF;
       END IF;
       IF reason0 IS NOT NULL THEN
        gaps0:=gaps0||jsonb_build_array(jsonb_build_object('reason',reason0,'fact',fact0,
         'resolver_ref',ref0,'context',moment0->'context'));
       END IF;
      END LOOP;
     END LOOP;
    END LOOP;
    IF due0=0 THEN gaps0:=gaps0||jsonb_build_array(jsonb_build_object('reason','PRODUCER_ACCREDITATION_NO_DUE_PRODUCER'));END IF;
   END IF;
   IF jsonb_array_length(gaps0)>0 THEN
    v_bloqueos:=v_bloqueos||jsonb_build_object('dimension','PRODUCER_ACCREDITATION_BEFORE_OFFICIALIZATION',
      'detalle','Acreditacion operativa vigente requerida antes de publicar','gaps',gaps0);
   END IF;
  END;
$guard_body$;
  EXECUTE replace(definition0,anchor0,replacement0);
 END IF;
 -- AUTO and MANUAL both call this existing evaluator via promover. Also
 -- protect direct publication against a historical favorable evaluation.
 definition0:=pg_get_functiondef(to_regprocedure('plataforma.nucleo_version_publicar_v1(text,integer)'));
 anchor0:='  v_hash := nucleo_hash_paquete_v1(p_regla, p_version);';
 IF definition0 IS NULL THEN RAISE EXCEPTION 'PRODUCER_ACCREDITATION_PUBLISHER_MISSING';END IF;
 IF position('PRODUCER_ACCREDITATION_BEFORE_OFFICIALIZATION' IN definition0)=0 THEN
  IF length(definition0)-length(replace(definition0,anchor0,''))<>length(anchor0)
  THEN RAISE EXCEPTION 'PRODUCER_ACCREDITATION_PUBLISHER_DRIFT';END IF;
  replacement0:=anchor0||$publisher_body$

  IF EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(nucleo_regla_evaluar_v1(p_regla,false)->'motivos','[]'::jsonb)) x
    WHERE x->>'dimension'='PRODUCER_ACCREDITATION_BEFORE_OFFICIALIZATION')
  THEN RAISE EXCEPTION 'PRODUCER_ACCREDITATION_BEFORE_OFFICIALIZATION';END IF;
$publisher_body$;
  EXECUTE replace(definition0,anchor0,replacement0);
 END IF;
 IF position('PRODUCER_ACCREDITATION_BEFORE_OFFICIALIZATION' IN pg_get_functiondef(to_regprocedure('plataforma.nucleo_regla_evaluar_v1(text,boolean)')))=0
 OR position('PRODUCER_ACCREDITATION_BEFORE_OFFICIALIZATION' IN pg_get_functiondef(to_regprocedure('plataforma.nucleo_version_publicar_v1(text,integer)')))=0
 OR position('nucleo_regla_evaluar_v1' IN pg_get_functiondef(to_regprocedure('plataforma.nucleo_regla_promover_v1(text,jsonb)')))=0
 THEN RAISE EXCEPTION 'PRODUCER_ACCREDITATION_GUARD_READBACK_FAILED';END IF;
END $producer_accreditation$;

-- The catalog record documents the generic prevention. It does not constitute
-- producer accreditation and is governed by the same migration transaction.
DO $producer_accreditation_ekb$
DECLARE code0 text:='PRODUCER_ACCREDITATION_BEFORE_OFFICIALIZATION';
 rule0 text:='No oficializar una regla sin productor operativo acreditado para todos sus hechos y momentos exigibles; verificar contrato, resolver registrado, fuente vigente y evidencia real sin simulacion y con alcance autorizado reutilizable.';
BEGIN
 INSERT INTO transversal.error_knowledge(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,estado,root_cause_family,detectability,source_context,source_ref)
 VALUES(code0,'GOVERNANCE','Oficializacion sin productor operativo acreditado',
  'Una obligacion publicada puede quedar sin productor capaz de resolver sus hechos exigibles.',
  'Se separo la publicacion normativa de la acreditacion de productores sin exigir una compuerta previa.',
  'NORMATIVE_PUBLICATION_WITHOUT_OPERATIONAL_PRODUCER',rule0,
  'Evaluador y publicador comprueban contrato y Ledger exactos; negativos aislados de ausencia y alcance fijo.',
  'HIGH','ACTIVO','R5_EROSION_PROCESO','LOUD_LATE','NORMATIVE_GOVERNANCE','plataforma.nucleo_regla_promover_v1')
 ON CONFLICT(codigo) DO NOTHING;
 INSERT INTO transversal.prevention_rules(regla_codigo,error_codigo,regla,justificacion,prioridad,activa,categoria,lifecycle_phase,consumer_role)
 VALUES(code0,code0,rule0,'Publicacion y acreditacion operativa son condiciones distintas.',1,true,'GOVERNANCE','construction',ARRAY['Architect'])
 ON CONFLICT(regla_codigo) DO NOTHING;
 IF (SELECT count(*) FROM transversal.error_knowledge WHERE codigo=code0 AND prevencion=rule0 AND lower(estado)='activo')<>1
 OR (SELECT count(*) FROM transversal.prevention_rules WHERE regla_codigo=code0 AND error_codigo=code0 AND regla=rule0 AND activa IS TRUE)<>1
 THEN RAISE EXCEPTION 'PRODUCER_ACCREDITATION_EKB_READBACK_FAILED';END IF;
END $producer_accreditation_ekb$;

-- BEGIN D04 DECLARATIVE PROPOSAL
DO $d04_proposal$
DECLARE
 prior plataforma.nucleo_regla_versiones%ROWTYPE;
 g jsonb; historical jsonb; m jsonb; context0 jsonb; new_moments jsonb;
 groups0 jsonb:='[]'::jsonb; fact0 text; refs0 jsonb; ref0 text;
 resolver0 text; provider0 regprocedure; event0 record; stage0 record;
 tests0 jsonb; proposal0 jsonb; result0 jsonb; candidate_version int; digest0 text;
 issue0 text; old_moment_count int; selected0 jsonb; action0 text;
BEGIN
 SELECT * INTO STRICT prior FROM plataforma.nucleo_regla_versiones
 WHERE regla='VERSIONED_CONTRACT_BOUNDARY' AND estado='PUBLICADA' AND vigente_hasta IS NULL FOR SHARE;
 IF prior.version=4 THEN
  IF prior.ficha#>>'{aplicabilidad,binding_state}' IS DISTINCT FROM 'BOUND'
   OR (SELECT count(*) FROM jsonb_array_elements(prior.ficha#>'{aplicabilidad,groups}') z
    WHERE EXISTS(SELECT 1 FROM jsonb_array_elements(z->'moments') y WHERE y#>>'{context,effect_scope}'='EFFECT'))<>7
  THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'; END IF;
  RETURN;
 END IF;
 IF prior.version<>3 OR prior.ficha#>>'{aplicabilidad,binding_state}' IS DISTINCT FROM 'BOUND'
  OR jsonb_typeof(prior.ficha#>'{aplicabilidad,groups}') IS DISTINCT FROM 'array'
  OR jsonb_array_length(prior.ficha#>'{aplicabilidad,groups}')<>7
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL='Exact published predecessor v3 BOUND is required'; END IF;
 SELECT resolver_id INTO STRICT resolver0 FROM private.lf_evidence_resolver_registry_v1
 WHERE active AND provider='SUPABASE' AND trust_level='TRUSTED_PROVIDER_BOUND'
 AND verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST';
 SELECT s.stage,s.nucleo_nodo INTO STRICT stage0 FROM private.lf_lifecycle_stages_v1 s
 WHERE s.code='FORMALIZATION' AND s.effect_stage AND s.normative_basis='CURRENT';
 -- Resolve the catalog identity for each existing Harness action. No event
 -- digest or instance identity is copied into this migration.
 FOR g IN SELECT value FROM jsonb_array_elements(prior.ficha#>'{aplicabilidad,groups}') LOOP
  IF jsonb_typeof(g->'moments') IS DISTINCT FROM 'array'
   OR jsonb_array_length(g->'required_facts')<>1
   OR jsonb_typeof(g->'fact_resolver_refs') IS DISTINCT FROM 'object'
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE'; END IF;
  fact0:=g#>>'{required_facts,0}';
  historical:=g->'moments'; old_moment_count:=jsonb_array_length(historical);
  new_moments:=historical;
  FOR action0 IN SELECT unnest(ARRAY['ENTER','COMPLETE']) LOOP
   SELECT v.event_type,v.contract_sha256 INTO STRICT event0
   FROM private.lf_harness_event_map_v1 em
   JOIN public.v_lf_event_contract_provenance_effective_v4 v
    ON v.event_type=em.event_code AND v.provenance_valid
   JOIN private.lf_event_type_contracts_v2 ec ON ec.event_type=v.event_type
    AND ec.contract_version=v.contract_version AND ec.contract_sha256=v.contract_sha256 AND ec.active
   WHERE em.harness_event=action0;
   IF coalesce(event0.contract_sha256,'') !~ '^[0-9a-f]{64}$'
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE'; END IF;
   -- The old PRODUCE timing represents the pre-operation input boundary.
   -- ENTER is its effect-stage counterpart; COMPLETE retains output timing.
   -- This is reviewable candidate applicability, not an observed fact.
   SELECT h.value INTO STRICT m FROM jsonb_array_elements(historical) h(value)
   WHERE h.value#>>'{context,effect_scope}'='NO_EFFECT'
    AND h.value#>>'{context,selector_kind}'='SHARED_EVENT_ACTION_CONTRACT'
    AND h.value#>>'{context,harness_action}'=CASE WHEN action0='ENTER' THEN 'PRODUCE' ELSE 'COMPLETE' END;
   context0:=jsonb_build_object('selector_kind','SHARED_EVENT_ACTION_CONTRACT','domain','plataforma',
    'harness_action',action0,'lifecycle_stage',stage0.stage,'occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
    'event_contract_ref','supabase://private/lf_event_type_contracts_v2/'||event0.event_type,
    'event_contract_sha256',event0.contract_sha256,'effect_scope','EFFECT',
    'operation_code','HARNESS_SANDBOX_AUDIT_LF');
   refs0:=g->'fact_resolver_refs';
   IF fact0='operation_effect_mode_contract_valid' THEN
    provider0:=to_regprocedure('private.lf_harness_sandbox_contract_binding_v1(text,text,text,text,text,text)');
    IF provider0 IS NULL THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Sandbox binding resolver absent'; END IF;
    refs0:=jsonb_build_object(fact0,'supabase://private/lf_harness_sandbox_contract_binding_v1#resolved/'||fact0);
   END IF;
   ref0:=refs0->>fact0;
   IF nullif(btrim(ref0),'') IS NULL OR m->>'disposition' NOT IN ('APPLICABLE_DUE','NOT_DUE')
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE'; END IF;
   new_moments:=new_moments||jsonb_build_array(jsonb_build_object('context',context0,'disposition',m->>'disposition')
    ||CASE WHEN m->>'disposition'='APPLICABLE_DUE' AND refs0 IS DISTINCT FROM g->'fact_resolver_refs'
       THEN jsonb_build_object('fact_resolver_refs',refs0) ELSE '{}'::jsonb END);
  END LOOP;
  IF jsonb_array_length(new_moments)<>old_moment_count+2
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE'; END IF;
  groups0:=groups0||jsonb_build_array(g||jsonb_build_object('moments',new_moments));
 END LOOP;
 SELECT jsonb_agg(jsonb_build_object('casuistica',t.casuistica,'entrada',t.entrada,'esperado',t.esperado) ORDER BY t.n)
 INTO tests0 FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=prior.regla AND t.version=prior.version;
 IF jsonb_typeof(tests0) IS DISTINCT FROM 'array' OR jsonb_array_length(tests0)=0
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'; END IF;
 proposal0:=prior.ficha||jsonb_build_object('origen',jsonb_build_object('tipo','MIGRACION',
  'ref','lf_harness_d04_sandbox_effect_authority_v1','solicitante',prior.ficha->>'dueno'),
  'tipo','CAMBIO','aplicabilidad',(prior.ficha->'aplicabilidad')||jsonb_build_object('binding_state','BOUND','groups',groups0),
  'pruebas',tests0);
 issue0:=plataforma.nucleo_aplicabilidad_metadata_problema_v1(proposal0->'condicion',proposal0->'aplicabilidad');
 IF issue0 IS NOT NULL OR jsonb_array_length(groups0)<>7
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=coalesce(issue0,'Required groups missing'); END IF;
 SELECT v.version INTO candidate_version FROM plataforma.nucleo_regla_versiones v
 WHERE v.regla=prior.regla AND v.estado='CANDIDATA' AND v.ficha=proposal0-'pruebas';
 IF candidate_version IS NULL THEN
  result0:=plataforma.nucleo_regla_proponer_v1(proposal0,true);
  IF result0->>'resultado' IS DISTINCT FROM 'CANDIDATA'
  THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL=result0::text; END IF;
  candidate_version:=(result0->>'version')::integer;
 END IF;
 IF candidate_version<>4 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'; END IF;
 digest0:=plataforma.nucleo_hash_paquete_v1(prior.regla,candidate_version);
 IF coalesce(digest0,'') !~ '^[0-9a-f]{64}$'
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'; END IF;
 RAISE NOTICE 'D04_DECLARATIVE_PROPOSAL groups=% effect_moments=% candidate_version=% package=% effect_authority=false',
  jsonb_array_length(groups0),14,candidate_version,digest0;
END $d04_proposal$;
-- END D04 DECLARATIVE PROPOSAL

-- Materialize the E9 declaration frontier, not an effect admission. This
-- transaction remains subject to the complete package/judgment release gate.
DO $d04_e9_declaration$
DECLARE
 base0 public.lf_operation_contracts%ROWTYPE; prior0 public.lf_operation_contracts%ROWTYPE;
 step0 public.lf_operation_step_contracts%ROWTYPE; tr public.lf_operation_execution%ROWTYPE;
 v0 plataforma.nucleo_regla_versiones%ROWTYPE; st0 record; em0 record;
 op0 text:='HARNESS_SANDBOX_AUDIT_LF'; step_id0 text:='sandbox_register_run';
 code0 text; step_sha0 text; producer_sha0 text; actor0 text; stage0 text;
 decl0 jsonb; events0 jsonb; action0 text; moment0 jsonb; group0 jsonb;
 fact0 text; refs0 jsonb; resolved0 jsonb; outputs0 jsonb; applicability0 jsonb;
 digest0 text; parts0 text[]; n int; ordinal0 int; candidate0 jsonb;
 predecessor_event0 jsonb; predecessor_ref0 text; predecessor_digest0 text;
 predecessor_parts0 text[]; predecessor_count0 int; resolver_id0 text;
 terminal_fact0 record; terminal_producer0 regprocedure; terminal_digest0 text; terminal_count0 int;
 exclusion_rule0 plataforma.nucleo_regla_versiones%ROWTYPE; exclusion_group0 jsonb; exclusion_fact0 text;
 policy0 jsonb; target0 jsonb; action_policy0 jsonb; policy_digest0 text; exclusion_count0 int;
 exclusion_spec0 record; expected_timing0 jsonb; observed_timing0 jsonb; exclusion_total0 int;
 review0 jsonb; review_fact0 jsonb; review_disposition0 text;
 review_count0 int;review_due0 int;review_out0 int;review_gap0 int;review_bound0 int;
 native_issuer_count0 int; native_issuer_resolver0 text;
 ekb_policy0 jsonb; ekb_sources0 jsonb; ekb_variants0 int; ekb_policy_count0 int;
BEGIN
 SELECT e.* INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_code ~ '^[0-9]{14}_lf_harness_d04_sandbox_effect_authority_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 actor0:=tr.execution_id;
 SELECT * INTO STRICT base0 FROM public.lf_operation_contracts WHERE operation_code=op0
  AND status='CANDIDATO_READ_ONLY' AND allowed ? 'sandbox_construction' AND NOT allowed ? 'lifecycle';
 SELECT * INTO STRICT prior0 FROM public.lf_operation_contracts WHERE operation_code=op0
  AND status='ACTIVE' AND allowed ? 'lifecycle';
 IF base0.contract_sha IS DISTINCT FROM private.lf_sha256_jsonb_v1(jsonb_build_object(
  'operation_code',base0.operation_code,'contract_code',base0.contract_code,'contract_path',base0.contract_path,
  'allowed',base0.allowed,'blocked',base0.blocked,'required_before_write',base0.required_before_write,'required_after_write',base0.required_after_write))
 OR base0.allowed->'sandbox_only' IS DISTINCT FROM 'true'::jsonb
 OR base0.allowed->'production_allowed' IS DISTINCT FROM 'false'::jsonb
 OR base0.allowed->'runtime_effect_enabled' IS DISTINCT FROM 'false'::jsonb
 OR prior0.allowed->'runtime_effect_enabled' IS DISTINCT FROM 'false'::jsonb
 OR EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.operation_code=op0 AND e.status='IN_PROGRESS')
 OR EXISTS(SELECT 1 FROM public.lf_operation_contracts c WHERE c.operation_code=op0 AND c.status='ACTIVE_ENFORCEMENT'
  AND c.allowed ? 'sandbox_construction')
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Inactive predecessor or sandbox declaration preimage unresolved';END IF;
 -- Inherit the shared preventive policy, not a receipt from another operation.
 -- The live catalog still has legacy contract_sha placeholders: pin the
 -- exact policy readback as source material, never as an attested contract.
 SELECT count(*),count(DISTINCT c.required_before_write),
  jsonb_agg(DISTINCT c.required_before_write)->0,
  jsonb_agg(jsonb_build_object('operation_code',c.operation_code,'contract_code',c.contract_code,
   'contract_path',c.contract_path,'contract_sha',c.contract_sha,'status',c.status,
   'required_before_write',c.required_before_write) ORDER BY c.operation_code)
 INTO ekb_policy_count0,ekb_variants0,ekb_policy0,ekb_sources0
 FROM public.lf_operation_contracts c
 WHERE c.contract_code='CONTRACT-PRE-EKB-GATE-LF-v0.1' AND c.status='ACTIVE_ENFORCEMENT';
 IF ekb_policy_count0=0 OR ekb_variants0<>1
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(ekb_sources0) s
   WHERE s->>'contract_path' IS DISTINCT FROM 'supabase://public.lf_operation_step_contracts/PRE_EKB_GATE')
  OR jsonb_typeof(ekb_policy0) IS DISTINCT FROM 'object'
  OR ekb_policy0->'pre_ekb_gate_required' IS DISTINCT FROM 'true'::jsonb
  OR ekb_policy0->'must_read_before_any_mutation' IS DISTINCT FROM 'true'::jsonb
  OR jsonb_typeof(ekb_policy0->'minimum_error_codes') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Shared preventive EKB policy source unresolved';END IF;
 IF jsonb_array_length(ekb_policy0->'minimum_error_codes')=0
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(ekb_policy0->'minimum_error_codes') c
   WHERE jsonb_typeof(c) IS DISTINCT FROM 'string' OR nullif(btrim(c#>>'{}'),'') IS NULL)
  OR (SELECT count(DISTINCT c) FROM jsonb_array_elements_text(ekb_policy0->'minimum_error_codes') c)
       <>jsonb_array_length(ekb_policy0->'minimum_error_codes')
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Shared preventive EKB minimum controls invalid';END IF;
 RAISE NOTICE 'D04_EKB_SHARED_POLICY_READBACK sources=% minimum_controls=% occurrence_receipt=false effect_authority=false',
  ekb_policy_count0,jsonb_array_length(ekb_policy0->'minimum_error_codes');
 SELECT * INTO STRICT v0 FROM plataforma.nucleo_regla_versiones WHERE regla='VERSIONED_CONTRACT_BOUNDARY' AND version=4
  AND ficha#>>'{aplicabilidad,binding_state}'='BOUND';
 SELECT stage INTO STRICT stage0 FROM private.lf_lifecycle_stages_v1
 WHERE code='FORMALIZATION' AND effect_stage AND normative_basis='CURRENT';
 SELECT * INTO STRICT step0 FROM public.lf_operation_step_contracts WHERE operation_code=op0
  AND step_id='normative_readback' AND status='ACTIVE';
 SELECT coalesce(max(step_order),0)+1 INTO ordinal0 FROM public.lf_operation_step_contracts WHERE operation_code=op0 AND step_id<>step_id0;
 -- Context-only step declaration; no active step judge, operation admission,
 -- effect reservation, writer invocation or production row.
 INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,
  contract_code,purpose,input_required,resolver_ref,output_payload,blocking_code,mini_judge_code,
  required_evidence_keys,status,notes,created_by_execution_id)
 VALUES(op0,step_id0,ordinal0,ordinal0,base0.contract_code||'-E9',
  'Evaluate the pinned sandbox effect boundary and terminal evidence',step0.input_required,
  step0.resolver_ref,step0.output_payload,'NORMATIVE_FACT_BINDING_INCOMPLETE',step0.mini_judge_code,
  step0.required_evidence_keys,'ACTIVE','Context declaration only; no runtime or effect authority',actor0)
 ON CONFLICT(operation_code,step_id) DO NOTHING;
 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_step_contracts s WHERE s.operation_code=op0 AND s.step_id=step_id0
  AND s.contract_code=base0.contract_code||'-E9' AND s.step_order=ordinal0 AND s.execution_order=ordinal0
  AND s.status='ACTIVE' AND s.input_required=step0.input_required AND s.output_payload=step0.output_payload
  AND s.resolver_ref=step0.resolver_ref AND s.created_by_execution_id=actor0)
 OR EXISTS(SELECT 1 FROM public.lf_operation_step_judge_bindings j WHERE j.operation_code=op0 AND j.step_id=step_id0
  AND j.status='ACTIVE_ENFORCEMENT')
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='E9 step declaration drift';END IF;
 INSERT INTO private.lf_operation_step_stages_v1(operation_code,step_id,stage)
 VALUES(op0,step_id0,stage0) ON CONFLICT(operation_code,step_id) DO NOTHING;
 IF private.lf_step_stage_v1(op0,step_id0) IS DISTINCT FROM stage0
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='E9 stage declaration drift';END IF;
 step_sha0:=private.lf_step_contract_set_v1(op0)->>step_id0;
 producer_sha0:=encode(sha256(convert_to(pg_get_functiondef(to_regprocedure(step0.resolver_ref)),'UTF8')),'hex');
 IF coalesce(step_sha0,'') !~ '^[0-9a-f]{64}$' OR coalesce(producer_sha0,'') !~ '^[0-9a-f]{64}$'
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='E9 declaration producer identity unresolved';END IF;
 events0:=prior0.allowed#>'{lifecycle,events}';
 FOR action0 IN SELECT unnest(ARRAY['ENTER','COMPLETE']) LOOP
  SELECT v.event_type,v.contract_sha256 INTO STRICT em0 FROM private.lf_harness_event_map_v1 em
   JOIN public.v_lf_event_contract_provenance_effective_v4 v ON v.event_type=em.event_code AND v.provenance_valid
   WHERE em.harness_event=action0;
  -- D03 Auto-Bind starts at a qualified declaration, not a proposed rule.
  -- Resolve the actual predecessor event and its producer from the catalog.
  SELECT resolver_id INTO STRICT resolver_id0 FROM private.lf_evidence_resolver_registry_v1
   WHERE active AND provider='SUPABASE' AND trust_level='TRUSTED_PROVIDER_BOUND'
   AND verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST';
  SELECT e INTO STRICT predecessor_event0
  FROM jsonb_array_elements(prior0.allowed#>'{lifecycle,events}') e
  JOIN private.lf_harness_event_map_v1 pe ON pe.harness_event=e->>'harness_action' AND pe.event_code=e->>'event_code'
  JOIN public.v_lf_event_contract_provenance_effective_v4 pv ON pv.event_type=pe.event_code
   AND pv.provenance_valid AND pv.contract_sha256=e->>'event_contract_sha256'
  WHERE e->>'harness_action'=CASE WHEN action0='ENTER' THEN 'PRODUCE' ELSE 'COMPLETE' END
   AND e->>'step_id'=step0.step_id
   AND e->>'step_contract_sha256'=private.lf_step_contract_set_v1(op0)->>step0.step_id
   AND e->>'producer_ref'=step0.resolver_ref
   AND e->>'producer_definition_sha256'=producer_sha0
   AND jsonb_typeof(e->'normative_outputs')='array';
  outputs0:='[]'::jsonb;applicability0:='{}'::jsonb;refs0:='{}'::jsonb;resolved0:='{}'::jsonb;
  FOR group0 IN SELECT value FROM jsonb_array_elements(v0.ficha#>'{aplicabilidad,groups}') LOOP
   fact0:=group0#>>'{required_facts,0}';
   SELECT m INTO STRICT moment0 FROM jsonb_array_elements(group0->'moments') m
    WHERE m#>>'{context,effect_scope}'='EFFECT' AND m#>>'{context,harness_action}'=action0
     AND m#>>'{context,lifecycle_stage}'=stage0 AND m#>>'{context,event_contract_sha256}'=em0.contract_sha256
     AND m#>>'{context,operation_code}'=op0;
   SELECT count(*),min(d->'fact_resolver_refs'->>fact0),min(d->'fact_resolver_definition_sha256'->>fact0)
    INTO predecessor_count0,predecessor_ref0,predecessor_digest0
   FROM jsonb_array_elements(predecessor_event0->'normative_outputs') d
   WHERE d->>'resolver_id'=resolver_id0 AND jsonb_typeof(d->'fact_resolver_refs'->fact0)='string';
   candidate0:=predecessor_event0->'normative_applicability'->fact0;
   IF moment0->>'disposition'='NOT_DUE' THEN
    -- Preserve the actual published event's positive exclusion, not an
    -- exclusion synthesized from the successor or from missing data.
    IF predecessor_count0<>0 OR candidate0->>'disposition' IS DISTINCT FROM 'NOT_DUE'
     OR jsonb_typeof(candidate0->'reason') IS DISTINCT FROM 'string'
     OR nullif(btrim(candidate0->>'reason'),'') IS NULL
    THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=fact0;END IF;
    applicability0:=applicability0||jsonb_build_object(fact0,candidate0);CONTINUE;
   END IF;
   IF moment0->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE'
    OR predecessor_count0<>1
    OR (candidate0 IS NOT NULL AND candidate0->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE')
    OR group0->'fact_resolver_refs'->>fact0 IS DISTINCT FROM predecessor_ref0
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=fact0;END IF;
   predecessor_parts0:=regexp_match(coalesce(predecessor_ref0,''),'^supabase://([a-z_][a-z0-9_]*)/([a-z_][a-z0-9_]*)#resolved/([a-zA-Z0-9_]+)$');
   IF predecessor_parts0 IS NULL OR predecessor_parts0[3] IS DISTINCT FROM fact0
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=fact0;END IF;
   SELECT count(*) INTO n FROM pg_proc p JOIN pg_namespace ns ON ns.oid=p.pronamespace
    WHERE p.prokind='f' AND ns.nspname=predecessor_parts0[1] AND p.proname=predecessor_parts0[2]
    AND encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex')=
     coalesce(predecessor_digest0,CASE WHEN p.oid=to_regprocedure(predecessor_event0->>'producer_ref')
                                      THEN predecessor_event0->>'producer_definition_sha256' END);
   IF n<>1 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=fact0;END IF;
   decl0:=coalesce(moment0->'fact_resolver_refs',group0->'fact_resolver_refs');
   parts0:=regexp_match(coalesce(decl0->>fact0,''),'^supabase://([a-z_][a-z0-9_]*)/([a-z_][a-z0-9_]*)#resolved/([a-zA-Z0-9_]+)$');
   IF parts0 IS NULL OR parts0[3] IS DISTINCT FROM fact0
    OR (decl0->>fact0 IS DISTINCT FROM predecessor_ref0 AND
      (fact0<>'operation_effect_mode_contract_valid'
       OR to_regprocedure('private.lf_harness_sandbox_contract_binding_v1(text,text,text,text,text,text)') IS NULL
       OR parts0[1]<>'private' OR parts0[2]<>'lf_harness_sandbox_contract_binding_v1'))
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=fact0;END IF;
   SELECT count(*),min(encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex')) INTO n,digest0
    FROM pg_proc p JOIN pg_namespace ns ON ns.oid=p.pronamespace WHERE p.prokind='f' AND ns.nspname=parts0[1] AND p.proname=parts0[2];
   IF n<>1 OR digest0 IS NULL THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=fact0;END IF;
   refs0:=refs0||decl0;resolved0:=resolved0||jsonb_build_object(fact0,digest0);
  END LOOP;
  IF (SELECT count(*) FROM jsonb_object_keys(refs0))+(SELECT count(*) FROM jsonb_object_keys(applicability0))<>7
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='E9 declaration coverage incomplete';END IF;
  -- Add only terminal obligations for which the existing material producer
  -- has an exact readback predicate. The authoritative timing is from the
  -- current rule's own singleton group, not inferred from absence.
  terminal_producer0:=to_regprocedure('private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)');
  IF terminal_producer0 IS NULL THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE';END IF;
  terminal_digest0:=encode(sha256(convert_to(pg_get_functiondef(terminal_producer0),'UTF8')),'hex');
  SELECT count(*),min(er.resolver_id) INTO native_issuer_count0,native_issuer_resolver0
  FROM private.lf_evidence_resolver_registry_v1 er
  JOIN public.lf_operation_contracts c ON c.allowed#>>'{native_provider_attestation,resolver_id}'=er.resolver_id
  WHERE er.active AND er.provider='GOVERNED_EXTERNAL' AND er.trust_level='TRUSTED_PROVIDER_BOUND'
   AND er.verification_method='NATIVE_PROVIDER_SESSION_ATTESTATION_V1'
   AND c.status='ACTIVE_ENFORCEMENT'
   AND c.allowed#>>'{native_provider_attestation,consumer_operation_scope}'='*'
   AND c.allowed#>'{native_provider_attestation,independent_provider_readback_required}'='true'::jsonb
   AND c.allowed#>'{native_provider_attestation,authenticated_issuer_required}'='true'::jsonb
   AND c.allowed#>'{native_provider_attestation,signature_only_sufficient}'='false'::jsonb
   AND c.contract_sha=private.lf_sha256_jsonb_v1(jsonb_build_object(
    'operation_code',c.operation_code,'contract_code',c.contract_code,'contract_path',c.contract_path,
    'allowed',c.allowed,'blocked',c.blocked,'required_before_write',c.required_before_write,
    'required_after_write',c.required_after_write));
  RAISE NOTICE 'HARNESS_NATIVE_ISSUER_DISCOVERY operation_scope=* qualified_issuers=% effect_authority=false',native_issuer_count0;
  terminal_count0:=0;
  FOR terminal_fact0 IN
   SELECT DISTINCT q.fact,q.timing
   FROM (VALUES ('sql_effect_cardinality_verified','después de invocar efecto'),
                ('row_effect_readback_valid','después del último writer')) q(fact,timing)
   JOIN plataforma.nucleo_hechos h ON h.codigo=q.fact AND h.tipo_dato='boolean'
   JOIN plataforma.nucleo_regla_versiones v ON v.estado='PUBLICADA' AND v.vigente_hasta IS NULL
      AND v.efecto='BLOQUEAR' AND v.ficha#>>'{aplicabilidad,binding_state}'='UNBOUND'
   CROSS JOIN LATERAL jsonb_array_elements(v.ficha#>'{aplicabilidad,groups}') g
   WHERE g->'required_facts'=jsonb_build_array(q.fact)
    AND EXISTS(SELECT 1 FROM jsonb_array_elements(g->'requirements') rr
      WHERE rr->>'fact_code'=q.fact AND rr->>'value_type'='boolean' AND rr->>'when_due_semantic'=q.timing)
   ORDER BY q.fact
  LOOP
   IF refs0 ? terminal_fact0.fact OR applicability0 ? terminal_fact0.fact
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=terminal_fact0.fact;END IF;
   IF action0='COMPLETE' THEN
    refs0:=refs0||jsonb_build_object(terminal_fact0.fact,
     'supabase://private/lf_harness_prepare_fact_material_candidate_v1#resolved/'||terminal_fact0.fact);
    resolved0:=resolved0||jsonb_build_object(terminal_fact0.fact,terminal_digest0);
   ELSE
    applicability0:=applicability0||jsonb_build_object(terminal_fact0.fact,jsonb_build_object(
     'disposition','NOT_DUE','reason','Published timing: '||terminal_fact0.timing||'; ENTER precedes sandbox writer'));
   END IF;
   terminal_count0:=terminal_count0+1;
  END LOOP;
  IF terminal_count0<>2 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Terminal rule timing drift';END IF;
  RAISE NOTICE 'D04_EFFECT_TERMINAL_DECLARATION action=% facts=% effect_authority=false',action0,terminal_count0;
  -- Positive exclusion: only this audit-row INSERT, not the separate
  -- governed migration/Train or an arbitrary code-writing operation.
  policy0:=base0.allowed->'sandbox_construction';
  IF jsonb_typeof(policy0->'targets') IS DISTINCT FROM 'array'
   OR jsonb_array_length(policy0->'targets')<>1
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Artifact-change exclusion target unresolved';END IF;
  target0:=policy0#>'{targets,0}';action_policy0:=target0#>'{actions,REGISTER_RUN}';
  IF target0->>'schema' IS DISTINCT FROM 'public'
   OR target0->>'relation' IS DISTINCT FROM 'lf_sandbox_runs'
   OR target0->>'code' IS DISTINCT FROM 'REGISTER_RUN_LF'
   OR jsonb_typeof(target0->'actions') IS DISTINCT FROM 'object'
   OR (SELECT count(*) FROM jsonb_object_keys(target0->'actions'))<>1
   OR action_policy0->>'effect' IS DISTINCT FROM 'MUTATION'
   OR action_policy0->>'mutation_kind' IS DISTINCT FROM 'INSERT_NEW'
   OR action_policy0->'max_rows' IS DISTINCT FROM '1'::jsonb
   OR action_policy0#>'{row_constraint,fixed_equals,production_blocked}' IS DISTINCT FROM 'true'::jsonb
   OR action_policy0#>>'{row_constraint,fixed_equals,operation_code}' IS DISTINCT FROM op0
   OR NOT base0.blocked @> '["BUSINESS_TABLE_EFFECT","DDL","UNREGISTERED_WRITER","UNAUTHORIZED_PUBLICATION"]'::jsonb
   OR NOT EXISTS(SELECT 1 FROM pg_proc f WHERE f.oid=to_regprocedure(target0->>'invoker_ref')
     AND encode(sha256(convert_to(pg_get_functiondef(f.oid),'UTF8')),'hex')=action_policy0->>'invoker_definition_sha256')
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Artifact-change exclusion scope not verified';END IF;
  policy_digest0:=private.lf_component_digest_v1(policy0);
  -- The conditional tenant boundary is scoped to the exact fixed audit
  -- marker, not inferred from RLS alone or from absence of tenant receipts.
  IF action_policy0#>>'{row_constraint,key}' IS DISTINCT FROM 'run_id'
   OR action_policy0#>'{row_constraint,fixed_equals}' IS DISTINCT FROM jsonb_build_object(
    'run_notes','SANDBOX_DOMAIN:'||(policy0->>'domain_code'),'execution_mode','DRY_RUN',
    'operation_code',op0,'production_blocked',true)
   OR (SELECT array_agg(x ORDER BY x) FROM jsonb_array_elements_text(action_policy0->'columns') x)
      IS DISTINCT FROM ARRAY['created_by','execution_mode','operation_code','production_blocked','run_id','run_notes','run_status','updated_by_execution_id']::text[]
   OR NOT base0.blocked @> '["BUSINESS_TABLE_EFFECT","CROSS_DOMAIN","UPDATE","DELETE"]'::jsonb
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Fixed non-tenant audit-marker scope not verified';END IF;
  -- An explicit local technical authorization declaration cannot stand
  -- in for a human approval or authorize a rule promotion.
  IF EXISTS(SELECT 1 FROM private.lf_human_decision_classification_rules_v1 r
    WHERE r.status='ACTIVE' AND r.producer_code IN (op0,'SANDBOX_CONSTRUCTION'))
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Technical boundary conflicts with active human-decision route';END IF;
  -- Read the original requirement set from the canonical rule. The
  -- reviewed scope and timing are semantic bounds, not invented facts.
  IF NOT base0.required_before_write @> '["AUTHENTICATED_NATIVE_TRANSPORT","CANONICAL_DISPATCH_RECEIPT_AND_BINDING","LIVE_LEASE_AND_FENCE","EXACT_OPERATION_REVISION"]'::jsonb
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Scoped event prerequisite declaration missing';END IF;
  exclusion_total0:=0;
  FOR exclusion_spec0 IN SELECT * FROM (VALUES
   ('ATOMIC_CHANGE_MANIFEST_EQUIVALENCE','Cambio de artefacto gobernado; antes de admitir cambio y al acreditar prueba exacta.','REGISTER_RUN inserts a single sandbox audit row; the separate migration/Train retains the governed artifact-change obligation.','{"change_manifest_pins_aligned":"al preparar cambio gobernado","caller_equivalence_or_delta_verified":"cambio de función con llamadores, antes de admitir el cambio","change_checks_exact_head":"al acreditar checks del cambio","ci_executed_revision_and_channel_exact":"al acreditar CI exacta","structured_edit_boundaries_and_parse_valid":"al modificar código estructurado","protected_self_change_trusted_base_valid":"cambio que gobierna su propio gate de autorización"}'::jsonb,6),
   ('ATOMIC_QUEUE_ADMISSION_FAIRNESS','Diseño, admisión, claim o recuperación de cola durable.','E9 uses an existing authenticated dispatch and live lease/fence; the scoped writer reserves only its effect and does not admit, claim, reprioritize or recover a queue item. Queue obligations remain due in the queue operation.','{"queue_claim_atomic_valid":"al tomar un ítem","queue_capacity_backpressure_valid":"antes de insertar en cola acotada","queue_aging_calibrated":"al diseñar o revisar prioridad de cola","queue_expired_claim_and_exception_valid":"al recuperar claim vencido o aplicar excepción de intentos"}'::jsonb,4),
   ('MIGRATION_REPLAY_SOURCE_PARITY','Preparación, aplicación, recuperación o cierre de migración.','REGISTER_RUN is the admitted sandbox audit row INSERT, not preparation, replay, recovery or close of a migration. The separate migration/Train retains replay and source-ledger obligations.','{"migration_isolated_replay_valid":"antes de admitir migración","migration_rollback_readback_valid":"al afirmar rollback o recuperación","migration_source_ledger_parity_valid":"al acreditar fuente, ledger y estado"}'::jsonb,3),
   ('NO_ZIP_MIGRATIONS','Resolución de fuente de familia MIGRATION, incluida tarea programada. Una obligación compuesta conserva la alternativa ruta directa / excepción de archivo. Si no se usa archivo, sus controles de excepción no aplican; ello no exime de probar prioridad Supabase y rutas directas, ni permite fabricar hechos.','REGISTER_RUN has the exact registered SQL invoker and fixed sandbox target, not migration-source selection. Migration archive and direct-source obligations remain due in the separate migration operation.','{"migration_archive_exception_complete":"Si se usa archivo comprimido, acreditar la excepción documentada; si no se usa, conservar la rama directa del AST sin inventar evidencia de excepción.","migration_archive_last_resort":"Si se usa archivo comprimido, acreditar agotamiento de rutas directas pertinentes; no exigir esa excepción a la rama directa.","migration_archive_repeat_justified":"Si se usa archivo comprimido, acreditar que no hay repetición injustificada: primera descarga o repetición respaldada por evidencia nueva.","migration_archive_used":"al elegir ruta de fuente","migration_direct_route_priority":"al resolver fuente de migración","migration_supabase_first":"al iniciar resolución de migración"}'::jsonb,1)
  ) AS q(rule,scope,reason,timing,group_count) ORDER BY rule LOOP
   SELECT * INTO STRICT exclusion_rule0 FROM plataforma.nucleo_regla_versiones
    WHERE regla=exclusion_spec0.rule AND estado='PUBLICADA' AND vigente_hasta IS NULL
     AND efecto='BLOQUEAR' AND ficha#>>'{aplicabilidad,binding_state}'='UNBOUND'
     AND ficha#>>'{aplicabilidad,scope_semantic}'=exclusion_spec0.scope;
   expected_timing0:=exclusion_spec0.timing;
   SELECT jsonb_object_agg(req->>'fact_code',req->>'when_due_semantic') INTO observed_timing0
    FROM jsonb_array_elements(exclusion_rule0.ficha#>'{aplicabilidad,groups}') g
    CROSS JOIN LATERAL jsonb_array_elements(g->'requirements') req;
   IF observed_timing0 IS DISTINCT FROM expected_timing0
    OR jsonb_array_length(exclusion_rule0.ficha#>'{aplicabilidad,groups}')<>exclusion_spec0.group_count
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_spec0.rule||': exclusion timing drift';END IF;
   exclusion_count0:=0;
   FOR exclusion_group0 IN SELECT value FROM jsonb_array_elements(exclusion_rule0.ficha#>'{aplicabilidad,groups}') LOOP
    IF jsonb_array_length(exclusion_group0->'required_facts')<>jsonb_array_length(exclusion_group0->'requirements')
     OR jsonb_array_length(exclusion_group0->'required_facts')=0
    THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_spec0.rule||': incomplete group';END IF;
    FOR exclusion_fact0 IN SELECT value FROM jsonb_array_elements_text(exclusion_group0->'required_facts') LOOP
     IF NOT expected_timing0 ? exclusion_fact0 OR refs0 ? exclusion_fact0 OR applicability0 ? exclusion_fact0
     OR (SELECT count(*) FROM jsonb_array_elements(exclusion_group0->'requirements') req
      WHERE req->>'fact_code'=exclusion_fact0 AND req->>'when_due_semantic'=expected_timing0->>exclusion_fact0
       AND req->>'value_type'='boolean')<>1
     THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_spec0.rule||':'||exclusion_fact0;END IF;
     applicability0:=applicability0||jsonb_build_object(exclusion_fact0,jsonb_build_object(
      'disposition','NOT_DUE','reason',exclusion_spec0.reason,
      'exclusion_basis',jsonb_build_object('rule',exclusion_rule0.regla,'version',exclusion_rule0.version,
       'package_digest',plataforma.nucleo_hash_paquete_v1(exclusion_rule0.regla,exclusion_rule0.version),
       'condition_path',exclusion_group0->'condition_path','policy_sha256',policy_digest0)));
     exclusion_count0:=exclusion_count0+1;
    END LOOP;
   END LOOP;
   IF exclusion_count0<>(SELECT count(*) FROM jsonb_object_keys(expected_timing0))
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_spec0.rule||': exclusion coverage drift';END IF;
   exclusion_total0:=exclusion_total0+exclusion_count0;
   RAISE NOTICE 'D04_POSITIVE_SCOPED_EXCLUSION rule=% action=% groups=% facts=% effect_authority=false',
    exclusion_spec0.rule,action0,exclusion_spec0.group_count,exclusion_count0;
  END LOOP;
  IF exclusion_total0<>19 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Scoped exclusion coverage drift';END IF;

  -- Catalog-wide reviewed batch. Pin the exact normative timing and scope
  -- before declaring exclusions. Unresolved due facts never gain authority.
  review_count0:=0;review_due0:=0;review_out0:=0;review_gap0:=0;review_bound0:=0;
  FOR review0 IN SELECT value FROM jsonb_array_elements('[
 {
  "rule": "ATOMIC_VERSION_LOCK_ORDER",
  "scope": "Escritura compartida, contador, límite o lock concurrente.",
  "groups": 3,
  "facts": {
   "shared_write_version_or_lock_valid": {
    "timing": "antes de escritura compartida",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "shared_limit_transaction_atomic": {
    "timing": "al modificar contador o límite compartido",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The writer inserts one new audit row; max_rows is a fixed contract limit, not a mutable shared counter. Effect guard and fence obligations remain due.",
    "producer": null
   },
   "lock_order_and_backoff_valid": {
    "timing": "al adquirir múltiples locks o reintentar conflicto",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "AUTHORIZED_RESTRICTION_PROVENANCE",
  "scope": "Incorporación, interpretación, exclusión y cambio de restricciones, incluida autoridad de operación técnica originada en chat.",
  "groups": 5,
  "facts": {
   "restriction_approval_and_origin_valid": {
    "timing": "Al incorporar restricción, acreditar fuente y aprobación sin convertir etiqueta o rol en autoridad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 consumes the admitted restriction set, not incorporation of a restriction.",
    "producer": null
   },
   "restriction_scope_and_existing_controls_valid": {
    "timing": "Al resolver alcance técnico, administrativo o delegado: transporte autenticado, rol efectivo, operación, capacidad, dominio, entorno, efecto, recibo y mínimo privilegio antes de aplicar; no exigir login individual si el contrato no exige identidad humana ni inferir credenciales de LF_GOVERNANCE o SUPER_ADMIN_GOVERNANCE.",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "applicability_exclusion_positive_authority": {
    "timing": "Al excluir control o decisión humana, acreditar no aplicación positiva por contrato, nunca por ausencia de datos.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "restriction_decision_semantic_parity": {
    "timing": "Al homologar o sustituir obligación, preservar autoridad fuente y distinguir origen conversacional, procedencia nativa y ejecutor técnico.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 does not homologate or replace restrictions; separate declaration/promotion retains this obligation.",
    "producer": null
   },
   "human_decision_authority_receipt_valid": {
    "timing": "Cuando contrato exige decisión humana, verificar recibo auténtico vinculado a sujeto, alcance y efecto, sin inferirlo de propietario, chat o rol; si no exige, acreditar no aplicación por contrato.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Positive contract-level technical-decision boundary for one sandbox audit INSERT_NEW; verify the exact governed scope and authenticated dispatch, not an inferred human approval.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "BOUNDED_TIMEOUT_GUARANTEED_EXIT",
  "scope": "Operación o espera sujeta a plazo, error o recuperación.",
  "groups": 4,
  "facts": {
   "operation_timeout_configured": {
    "timing": "antes de espera u operación",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "timeout_change_causally_supported": {
    "timing": "al alterar timeout",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The fixed audit-row action does not alter timeout configuration.",
    "producer": null
   },
   "guaranteed_exit_and_abandonment_valid": {
    "timing": "al diseñar salida o resolver estado abandonado",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Recovery/design boundary: E9 synchronous INSERT_NEW does not design a timeout exit or resolve abandoned execution. Failure is refused and recovery retains the obligation.",
    "producer": null
   },
   "retryability_and_literal_failure_valid": {
    "timing": "al clasificar fallo o reintentar",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Recovery boundary: successful E9 ENTER/COMPLETE do not classify failure or authorize retries. Failed effects remain subject to recovery and literal error handling.",
    "producer": null
   }
  }
 },
 {
  "rule": "CANONICAL_OPERATION_CLOCK",
  "scope": "Operación con vigencia, vencimiento o umbral temporal.",
  "groups": 4,
  "facts": {
   "operation_clock_consistent": {
    "timing": "al resolver vigencia de la operación",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "same_transaction_visibility_valid": {
    "timing": "al publicar y resolver vigencia en transacción",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 does not publish normative versions; the migration retains publication visibility checks.",
    "producer": null
   },
   "temporal_threshold_boundary_tested": {
    "timing": "al probar umbral de tiempo",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Temporal boundary testing belongs to separate validation, not this writer.",
    "producer": null
   },
   "real_deadline_under_lock_verified": {
    "timing": "al autorizar efecto con deadline bajo lock",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "CAPABILITY_PREFLIGHT_OBSERVED",
  "scope": "Trabajo dependiente de herramienta, recurso o canal.",
  "groups": 3,
  "facts": {
   "capability_target_and_action_resolved": {
    "timing": "al descubrir acción y recurso",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "capability_preflight_observed": {
    "timing": "antes de trabajo dependiente",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "capability_failure_causality_scoped": {
    "timing": "ante fallo de capacidad",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Failure boundary: successful E9 ENTER/COMPLETE are not capability-failure classification. Failure refuses the typed writer and requires recovery.",
    "producer": null
   }
  }
 },
 {
  "rule": "CAUSAL_EXPERIMENT_BEFORE_REPAIR",
  "scope": "Reparación cuando causa o solución requiere acreditación.",
  "groups": 3,
  "facts": {
   "repair_hypothesis_and_first_cause_evidenced": {
    "timing": "antes de reparar causa no demostrada",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN records one audit run; it does not diagnose, propose or apply a repair. Governed repair remains a separate operation.",
    "producer": null
   },
   "repair_proposed_change_causally_supported": {
    "timing": "antes de modificar",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN records one audit run; it does not diagnose, propose or apply a repair. Governed repair remains a separate operation.",
    "producer": null
   },
   "repair_causal_regression_readback": {
    "timing": "después de corrección",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN records one audit run; it does not diagnose, propose or apply a repair. Governed repair remains a separate operation.",
    "producer": null
   }
  }
 },
 {
  "rule": "CONTENT_FINDING_NONBLOCKING_FLOW",
  "scope": "Diagnóstico con defectos, bloqueos o trabajo independiente.",
  "groups": 4,
  "facts": {
   "flow_error_vs_content_distinguished": {
    "timing": "al clasificar hallazgo",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The fixed typed write does not classify findings in evaluated content; repair and evaluation retain that obligation.",
    "producer": null
   },
   "eligible_independent_steps_continue": {
    "timing": "cuando quedan unidades independientes elegibles",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The exact contract contains one REGISTER_RUN action, not a dispatcher selecting independent work units; continuation remains governed by the parent operation.",
    "producer": null
   },
   "material_acceptance_gate_preserved": {
    "timing": "al decidir promoción, efecto o aceptación",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact admitted dispatch, typed SQL boundary or current normative acceptance gate; not native model or human identity.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "local_blocker_effective_scope_valid": {
    "timing": "al declarar o reconciliar bloqueo",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The typed writer does not declare, reconcile or remove a blocker; D07 and the owning operation retain that authority.",
    "producer": null
   }
  }
 },
 {
  "rule": "CONTEXT_BUDGET_JIT",
  "scope": "Resolución, distribución y reanudación de contexto de operación.",
  "groups": 3,
  "facts": {
   "context_policy_pin_valid": {
    "timing": "al resolver y fijar políticas",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The single typed REGISTER_RUN mutation consumes the sealed occurrence and fixed row descriptor; it does not compile, distribute, resume or hydrate a model context capsule. The governed context compiler retains its own budget and policy obligations.",
    "producer": null
   },
   "context_budget_compliant": {
    "timing": "antes de distribuir o reanudar contexto",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The single typed REGISTER_RUN mutation consumes the sealed occurrence and fixed row descriptor; it does not compile, distribute, resume or hydrate a model context capsule. The governed context compiler retains its own budget and policy obligations.",
    "producer": null
   },
   "context_minimum_jit_valid": {
    "timing": "al seleccionar material o resolver detalle",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The single typed REGISTER_RUN mutation consumes the sealed occurrence and fixed row descriptor; it does not compile, distribute, resume or hydrate a model context capsule. The governed context compiler retains its own budget and policy obligations.",
    "producer": null
   }
  }
 },
 {
  "rule": "CONTINUOUS_EXECUTION_ENFORCEMENT",
  "scope": "Ejecución autorizada y su continuidad, incluyendo retorno y tarea programada.",
  "groups": 3,
  "facts": {
   "next_eligible_step_dispatched": {
    "timing": "cuando existe siguiente paso elegible",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_execution_facts_v1"
   },
   "authorized_executor_and_resume_bound": {
    "timing": "al resolver ejecutor, espera externa o reanudación",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Technical continuation requires exact authenticated admitted caller, canonical dispatch, owner pin, claim readback, live lease and fence, same execution and exact effect guard. Native provider/session provenance remains independently mandatory.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "terminal_or_blocker_claim_valid": {
    "timing": "al afirmar cierre o bloqueo terminal",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Parent closure boundary: E9 COMPLETE records a step effect, not parent terminal return or blocker claim. Closure retains the obligation.",
    "producer": null
   }
  }
 },
 {
  "rule": "DATABASE_ACCESS_ISOLATION",
  "scope": "Diseño, cambio o verificación de acceso a BD.",
  "groups": 3,
  "facts": {
   "database_effective_grants_minimal": {
    "timing": "al definir o usar permisos efectivos",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "database_tenant_boundary_verified": {
    "timing": "si existe frontera multi-tenant",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Single-domain, fixed audit-marker INSERT_NEW only: the target policy has no tenant-data action, tenant-specific selector or business-data effect. The governed declaration explicitly excludes cross-domain and business effects; multi-tenant access controls remain due on tenant-data operations.",
    "producer": null
   },
   "database_immutable_ledger_protected": {
    "timing": "si el objeto es ledger declarado inmutable",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "DERIVED_RELATION_SINGLE_SOURCE",
  "scope": "Diseño de relación, persistencia derivable o identidad repetida.",
  "groups": 3,
  "facts": {
   "relation_canonical_source_unique": {
    "timing": "al elegir fuente",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The writer uses the fixed registered audit relation, not a source-selection or relation-design operation.",
    "producer": null
   },
   "relation_derived_not_duplicated": {
    "timing": "al diseñar relación o persistencia auxiliar",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The fixed existing audit relation is not designed or supplemented by a new derived relation.",
    "producer": null
   },
   "duplicate_identity_semantic_conflict_resolved": {
    "timing": "ante identidad estable repetida",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "DURABLE_GIT_SUPABASE_PERSISTENCE",
  "scope": "Persistencia o traspaso de artefacto y estado operativo.",
  "groups": 3,
  "facts": {
   "durable_artifact_and_state_bound": {
    "timing": "al persistir artefacto y estado",
    "type": "boolean",
    "phase": "POST",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "durable_readback_verified": {
    "timing": "al afirmar cierre durable",
    "type": "boolean",
    "phase": "POST",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "durable_handoff_independent_local_storage": {
    "timing": "al traspasar o recuperar",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 persists its exact receipt; this one writer does not transfer or recover an artifact handoff.",
    "producer": null
   }
  }
 },
 {
  "rule": "DURABLE_RECOVERY_SINGLE_WRITER",
  "scope": "Tarea con efecto, claim, recuperación o cierre por fallo.",
  "groups": 3,
  "facts": {
   "recovery_single_writer_idempotent": {
    "timing": "antes de ejecutar efecto o reclamar",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "recovery_cursor_and_revision_valid": {
    "timing": "al recuperar o elegir sucesora",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_execution_facts_v1"
   },
   "recovery_timeout_terminal_valid": {
    "timing": "ante timeout o abandono y al declarar salida",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Recovery boundary: successful E9 write/replay does not resolve timeout or abandon execution; fence rejects expired claims.",
    "producer": null
   }
  }
 },
 {
  "rule": "EFFECTIVE_VERDICT_TRANSITIVE_INVALIDATION",
  "scope": "Lectura de veredicto efectivo, cambio material o invalidación.",
  "groups": 3,
  "facts": {
   "effective_verdict_current_evidence": {
    "timing": "al usar veredicto",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_execution_facts_v1"
   },
   "invalidation_material_graph_propagated": {
    "timing": "ante cambio material de dependencia",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The audit-row action does not change the dependency graph of verdicts.",
    "producer": null
   },
   "invalidated_history_preserved": {
    "timing": "al invalidar o revalidar",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The audit-row action does not invalidate or rewrite verdict history.",
    "producer": null
   }
  }
 },
 {
  "rule": "EKB_PREVENTION_CLOSURE",
  "scope": "Inicio de ejecución y cierre de bloque con errores.",
  "groups": 2,
  "facts": {
   "ekb_preflight_relevant_valid": {
    "timing": "antes de ejecutar",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Resolve the occurrence-bound preventive controls from the existing context read log, active PRE_EKB_GATE policy, actual gate executions and independently verified control receipts.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "ekb_error_learning_receipt_valid": {
    "timing": "al cerrar bloque con error nuevo o recurrente",
    "type": "boolean",
    "phase": "OUT",
    "reason": "EKB failure closure boundary: successful E9 ENTER/COMPLETE do not close a block with new or recurrent error. The owner retains learning obligation on failures.",
    "producer": null
   }
  }
 },
 {
  "rule": "EVIDENCE_ENVELOPE_INTEGRITY",
  "scope": "Acreditación, transporte o uso de evidencia.",
  "groups": 5,
  "facts": {
   "evidence_canonical_digest_verified": {
    "timing": "al verificar envelope",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "evidence_identity_and_status_coherent": {
    "timing": "al usar evidencia para decisión",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "evidence_material_transport_verified": {
    "timing": "al transferir o recibir artefacto",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "test_receipt_mode_and_failure_preserved": {
    "timing": "al interpretar recibo de prueba",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The effect receipt is not a test receipt; test-receipt controls remain due in validation.",
    "producer": null
   },
   "causal_lineage_and_execution_layers_proven": {
    "timing": "al acreditar procedencia y ejecución",
    "type": "boolean",
    "phase": "POST",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "FROZEN_OBLIGATION_COVERAGE",
  "scope": "Definición y evaluación del universo de controles.",
  "groups": 3,
  "facts": {
   "coverage_universe_canonical_frozen": {
    "timing": "antes de evaluar",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "coverage_mapping_and_residual_valid": {
    "timing": "al reconciliar cobertura",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "coverage_exclusions_authorized": {
    "timing": "al excluir requisito",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "GOVERNED_ACTIVATION_CUTOVER",
  "scope": "Activación, binding o retiro de control reemplazado.",
  "groups": 4,
  "facts": {
   "activation_scope_and_authority_valid": {
    "timing": "antes de habilitar efecto",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN consumes an admitted contract; it does not activate, replace or retire a capability. The separate governed activation retains those prerequisites.",
    "producer": null
   },
   "activation_live_consumer_evidence_valid": {
    "timing": "antes de activar consumidor",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN consumes an admitted contract; it does not activate, replace or retire a capability. The separate governed activation retains those prerequisites.",
    "producer": null
   },
   "cutover_predecessor_retirement_safe": {
    "timing": "al retirar predecesor",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN consumes an admitted contract; it does not activate, replace or retire a capability. The separate governed activation retains those prerequisites.",
    "producer": null
   },
   "replacement_capability_preservation_real_e2e": {
    "timing": "al acreditar reemplazo efectivo",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN consumes an admitted contract; it does not activate, replace or retire a capability. The separate governed activation retains those prerequisites.",
    "producer": null
   }
  }
 },
 {
  "rule": "GOVERNED_SINGLE_WRITE_ROUTE",
  "scope": "Escritura gobernada, tarea/PR o migración y merge.",
  "groups": 8,
  "facts": {
   "canonical_write_route_valid": {
    "timing": "al resolver writer",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "migration_train_exclusive_valid": {
    "timing": "antes de encolar Train",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The writer neither enqueues nor invokes Merge Train.",
    "producer": null
   },
   "merge_tracking_exact_identity": {
    "timing": "al seguir merge",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The writer has no merge-tracking action.",
    "producer": null
   },
   "canonical_task_identity_owner_unique": {
    "timing": "antes de crear tarea, issue o PR",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The action records a sandbox run; it does not create a task, issue or PR.",
    "producer": null
   },
   "canonical_write_effect_scope_attested": {
    "timing": "antes de efecto de escritura",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "migration_naming_and_applied_recovery_valid": {
    "timing": "al nombrar migración o recuperar aplicada",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The sandbox audit writer does not name or recover a migration.",
    "producer": null
   },
   "mutation_target_explicit_and_read_only_preserved": {
    "timing": "antes de mutar superficie",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_execution_facts_v1"
   },
   "admitted_train_head_immutable": {
    "timing": "desde admisión hasta merge",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The sandbox audit writer does not admit or merge a GitHub Train head.",
    "producer": null
   }
  }
 },
 {
  "rule": "GROUNDED_JUDGMENT_EVIDENCE",
  "scope": "Juicio o afirmación de comportamiento de prueba.",
  "groups": 3,
  "facts": {
   "judgment_exact_subject_and_evidence_valid": {
    "timing": "antes de emitir juicio",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The E9 writer calculates a runtime decision and persists an effect receipt; it does not issue a normative judge verdict or a claim about test behavior. Normative judgments and PG17 claims remain separate.",
    "producer": null
   },
   "judgment_provenance_quality_separate": {
    "timing": "al interpretar procedencia y calidad",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The E9 writer calculates a runtime decision and persists an effect receipt; it does not issue a normative judge verdict or a claim about test behavior. Normative judgments and PG17 claims remain separate.",
    "producer": null
   },
   "test_claim_control_specific_valid": {
    "timing": "al afirmar resultado de prueba",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The E9 writer calculates a runtime decision and persists an effect receipt; it does not issue a normative judge verdict or a claim about test behavior. Normative judgments and PG17 claims remain separate.",
    "producer": null
   }
  }
 },
 {
  "rule": "INCREMENTAL_REUSE_FOCUSED_REPAIR",
  "scope": "Reutilización, cambio incremental o reparación.",
  "groups": 3,
  "facts": {
   "reuse_compatibility_valid": {
    "timing": "al seleccionar material existente",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "repair_scope_impact_valid": {
    "timing": "antes de reparar y reevaluar delta",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The action does not repair an artifact or modify approval scope.",
    "producer": null
   },
   "reused_approval_currentness_valid": {
    "timing": "al reutilizar aprobación",
    "type": "boolean",
    "phase": "POST",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "INSTANCE_CONFIG_NO_HARDCODE",
  "scope": "Diseño de componente común, parámetro o destino ambiental.",
  "groups": 5,
  "facts": {
   "thresholds_from_canonical_config": {
    "timing": "al resolver umbral o valor de instancia",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "engine_instance_neutral": {
    "timing": "al construir motor compartido",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The action does not build a shared engine.",
    "producer": null
   },
   "instance_parity_test_valid": {
    "timing": "al modificar motor compartido",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The action does not modify or test a shared engine.",
    "producer": null
   },
   "environment_destinations_canonical": {
    "timing": "al resolver destino",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "shared_component_ownership_scope_valid": {
    "timing": "al definir o cambiar componente común",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The action consumes the registered writer and does not define or change a shared component.",
    "producer": null
   }
  }
 },
 {
  "rule": "ISOLATED_THREAD_TRANSPORT",
  "scope": "Transporte entre hilos o pasos con riesgo de referencia mutable.",
  "groups": 3,
  "facts": {
   "thread_queue_and_stop_valid": {
    "timing": "al coordinar hilos o cerrar cola",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN is a synchronous typed SQL call, not a thread-queue coordinator or closer.",
    "producer": null
   },
   "step_value_isolation_valid": {
    "timing": "al transferir dato entre pasos",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "transport_no_loss_verified": {
    "timing": "al acreditar conservación y aislamiento",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "LEAST_PRIVILEGE_EXECUTION_BOUNDARY",
  "scope": "Selección de herramienta, comando o efecto autorizado.",
  "groups": 3,
  "facts": {
   "execution_effect_authority_scoped": {
    "timing": "antes de producir efecto",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "execution_environment_minimal_isolated": {
    "timing": "antes de ejecutar comando o código",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Exact admitted dispatch, typed SQL boundary or current normative acceptance gate; not native model or human identity.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "secret_and_safety_boundary_preserved": {
    "timing": "al usar o transportar credenciales y resultados",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Verify the sealed credential-free transport envelope and application role boundary, fixed SQL invoker and persisted reservation; do not infer native provenance.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "LIVE_RULE_REFERENCE_REPLACEMENT",
  "scope": "Promoción, modificación, reemplazo o retiro de regla.",
  "groups": 3,
  "facts": {
   "live_rule_dependencies_valid": {
    "timing": "antes de promover o cambiar referencias",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered single-row writer neither promotes nor replaces nor retires rules; those controls remain in the separate normative migration.",
    "producer": null
   },
   "replacement_coverage_and_trace_valid": {
    "timing": "al sustituir identidad",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered single-row writer neither promotes nor replaces nor retires rules; those controls remain in the separate normative migration.",
    "producer": null
   },
   "retirement_consumer_verified": {
    "timing": "antes de retirar regla o control anterior",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered single-row writer neither promotes nor replaces nor retires rules; those controls remain in the separate normative migration.",
    "producer": null
   }
  }
 },
 {
  "rule": "LOTIZATION_DURABLE_HANDOFF",
  "scope": "Trabajo extenso, cierre de lote o recuperación de checkpoint.",
  "groups": 3,
  "facts": {
   "lot_scope_and_evidence_valid": {
    "timing": "al definir lote y comprobar evidencia",
    "type": "boolean",
    "phase": "OUT",
    "reason": "One fixed audit-row mutation is not a lot definition, lot handoff or checkpoint-recovery operation; execution and effect receipts remain required.",
    "producer": null
   },
   "lot_durable_cursor_current": {
    "timing": "al guardar o recuperar checkpoint",
    "type": "boolean",
    "phase": "OUT",
    "reason": "One fixed audit-row mutation is not a lot definition, lot handoff or checkpoint-recovery operation; execution and effect receipts remain required.",
    "producer": null
   },
   "lot_dependency_and_rediscovery_valid": {
    "timing": "antes de continuar lote dependiente o redescubrir",
    "type": "boolean",
    "phase": "OUT",
    "reason": "One fixed audit-row mutation is not a lot definition, lot handoff or checkpoint-recovery operation; execution and effect receipts remain required.",
    "producer": null
   }
  }
 },
 {
  "rule": "NATIVE_EXECUTOR_PROVENANCE",
  "scope": "Ejecución seleccionada como nativa; antes de ejecutar y al registrar recibo.",
  "groups": 5,
  "facts": {
   "native_executor_mode": {
    "timing": "al comprobar par nativo modo/proveedor",
    "type": "text",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_execution_facts_v1"
   },
   "native_executor_provider": {
    "timing": "al comprobar par nativo modo/proveedor",
    "type": "text",
    "phase": "BOTH",
    "reason": "Read the declared provider from the exact current execution and its operation revision; native authenticity remains a separate mandatory obligation.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "native_session_current": {
    "timing": "al ejecutar o reanudar conversación propietaria",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1",
    "requires_qualified_native_issuer": true,
    "residual_evidence_required": "Native conversation owner and current session require exact independent evidence. Require the independently authorized issuer and exact occurrence-bound Ledger receipt."
   },
   "native_provenance_valid": {
    "timing": "al acreditar procedencia real",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1",
    "requires_qualified_native_issuer": true,
    "residual_evidence_required": "OIDC authenticates transport, not model/provider provenance. Require the independently authorized issuer and exact occurrence-bound Ledger receipt."
   },
   "native_remote_fallback_used": {
    "timing": "al seleccionar o sustituir ejecutor nativo",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1",
    "requires_qualified_native_issuer": true,
    "residual_evidence_required": "Declared mode cannot prove absence of remote fallback. Require the independently authorized issuer and exact occurrence-bound Ledger receipt."
   },
   "native_execution_bound": {
    "timing": "al vincular ejecución y recibo a request/etapa",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "OPERATION_TERMINAL_READBACK",
  "scope": "Transición de estado, promoción o afirmación de cierre.",
  "groups": 3,
  "facts": {
   "operation_lifecycle_layers_valid": {
    "timing": "al interpretar transición y estados",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Retain the obligation at E9 where the published scope can apply; no exclusion inferred from missing evidence.",
    "producer": "lf_execution_facts_v1"
   },
   "operation_terminal_readback_valid": {
    "timing": "al declarar cierre",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 step completion is not operation closure; canonical terminal operation readback remains due at the closing stage.",
    "producer": null
   },
   "operation_applicable_promotion_valid": {
    "timing": "al promover cuando corresponda",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 runtime is not normative promotion; the migration retains promotion gates.",
    "producer": null
   }
  }
 },
 {
  "rule": "OPTIMIZATION_GATES_PARITY",
  "scope": "Cambio de runtime o activación de fast/batch/cache.",
  "groups": 3,
  "facts": {
   "optimized_route_gate_parity": {
    "timing": "antes de activar ruta optimizada",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered writer has one canonical route. Idempotent effect replay is not activation of a fast, batch or cache optimization; optimization controls remain due when runtime changes.",
    "producer": null
   },
   "optimization_measurement_real_comparable": {
    "timing": "al afirmar mejora real",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered writer has one canonical route. Idempotent effect replay is not activation of a fast, batch or cache optimization; optimization controls remain due when runtime changes.",
    "producer": null
   },
   "optimization_reuse_currentness_valid": {
    "timing": "al reutilizar cache o resultado",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered writer has one canonical route. Idempotent effect replay is not activation of a fast, batch or cache optimization; optimization controls remain due when runtime changes.",
    "producer": null
   }
  }
 },
 {
  "rule": "ORDERED_IDEMPOTENT_CALLBACK",
  "scope": "Callback, dispatch asíncrono o evento secuenciado.",
  "groups": 5,
  "facts": {
   "callback_identity_and_timeout_valid": {
    "timing": "al registrar callback o espera",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The fixed synchronous SQL writer does not register or await a callback.",
    "producer": null
   },
   "event_sequence_enforced": {
    "timing": "al recibir evento secuenciado",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The fixed INSERT_NEW is not a sequenced callback event stream; reservation and occurrence checks remain required.",
    "producer": null
   },
   "pending_events_drain_valid": {
    "timing": "al completar precedente con eventos pendientes",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The exact E9 action does not drain a sequenced event queue.",
    "producer": null
   },
   "async_dispatch_ack_correlated": {
    "timing": "al acreditar dispatch",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "async_upstream_output_materialized": {
    "timing": "antes de consumir salida upstream",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact admitted dispatch, typed SQL boundary or current normative acceptance gate; not native model or human identity.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "PARENT_CHILD_RETURN_JOIN",
  "scope": "Invocación hija, retorno de control o cierre coordinado.",
  "groups": 3,
  "facts": {
   "parent_child_binding_valid": {
    "timing": "al invocar hijo y vincular contexto",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "child_return_and_receipt_valid": {
    "timing": "al retornar hijo completado",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 completes the effect step, not the child operation or return to parent.",
    "producer": null
   },
   "parent_join_closure_valid": {
    "timing": "cuando se pretende cerrar padre con join",
    "type": "boolean",
    "phase": "OUT",
    "reason": "E9 does not evaluate or close a parent join.",
    "producer": null
   }
  }
 },
 {
  "rule": "SCHEDULED_AUTOMATION_LIVENESS",
  "scope": "Inicio, ejecución, suspensión o cierre de automatización autorizada.",
  "groups": 5,
  "facts": {
   "schedule_preservation_authorized": {
    "timing": "al mantener o suspender programación",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN is a single sandbox audit row mutation, not a scheduler task start, scheduled checkpoint, productivity report, backlog exhaustion decision or scheduler state change; the scheduler contract keeps these obligations.",
    "producer": null
   },
   "safe_work_exhaustion_evidenced": {
    "timing": "al pretender cierre o suspensión por agotamiento",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN is a single sandbox audit row mutation, not a scheduler task start, scheduled checkpoint, productivity report, backlog exhaustion decision or scheduler state change; the scheduler contract keeps these obligations.",
    "producer": null
   },
   "run_material_work_attribution_valid": {
    "timing": "al reportar trabajo de corrida",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN is a single sandbox audit row mutation, not a scheduler task start, scheduled checkpoint, productivity report, backlog exhaustion decision or scheduler state change; the scheduler contract keeps these obligations.",
    "producer": null
   },
   "scheduled_start_checkpoint_bound": {
    "timing": "antes de cambio material si contrato exige inicio durable",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN is a single sandbox audit row mutation, not a scheduler task start, scheduled checkpoint, productivity report, backlog exhaustion decision or scheduler state change; the scheduler contract keeps these obligations.",
    "producer": null
   },
   "scheduler_mutation_scope_authorized": {
    "timing": "antes de cambiar scheduler",
    "type": "boolean",
    "phase": "OUT",
    "reason": "REGISTER_RUN is a single sandbox audit row mutation, not a scheduler task start, scheduled checkpoint, productivity report, backlog exhaustion decision or scheduler state change; the scheduler contract keeps these obligations.",
    "producer": null
   }
  }
 },
 {
  "rule": "SCHEMA_FIRST_DURABLE_READBACK",
  "scope": "Inspección de objeto y verificación de efecto de BD.",
  "groups": 3,
  "facts": {
   "schema_inspection_current": {
    "timing": "antes de consultar objeto no revisado",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "query_result_not_hidden": {
    "timing": "al interpretar consulta o error",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "row_effect_readback_valid": {
    "timing": "después del último writer",
    "type": "boolean",
    "phase": "POST",
    "reason": "Published terminal/readback timing; ENTER precedes the effect.",
    "producer": null
   }
  }
 },
 {
  "rule": "SOURCE_AUTHORITY_RESOLUTION",
  "scope": "Resolución y uso de fuente operativa, soporte visual o artefacto existente. Los controles condicionales también requieren acreditar positivamente su no aplicación según la regla fuente; ausencia o falla de evidencia no equivale a exclusión.",
  "groups": 7,
  "facts": {
   "source_authority_supabase": {
    "timing": "antes de usar fuente como autoridad",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "source_canonical_resolution_valid": {
    "timing": "al resolver fuente canónica",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Resolve the actual E9 source through active canonical policy, classified operation registry and exact admitted PINNED revision; no external hydration or fallback in the typed SQL path. Keep conditional source controls due.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "source_family_classified": {
    "timing": "antes de hidratar fuente",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Resolve the actual E9 source through active canonical policy, classified operation registry and exact admitted PINNED revision; no external hydration or fallback in the typed SQL path. Keep conditional source controls due.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "source_fallback_controlled": {
    "timing": "si se necesita fallback; si no corresponde, acreditar positivamente la no aplicación dentro del mismo control según el contrato de fuente, no omitirlo por ausencia de dato.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Resolve the actual E9 source through active canonical policy, classified operation registry and exact admitted PINNED revision; no external hydration or fallback in the typed SQL path. Keep conditional source controls due.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "source_repository_binding_valid": {
    "timing": "si se usa GitHub como implementación; si no corresponde, acreditar positivamente la no aplicación dentro del mismo control según el contrato de fuente, no omitirlo por ausencia de dato.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Resolve the actual E9 source through active canonical policy, classified operation registry and exact admitted PINNED revision; no external hydration or fallback in the typed SQL path. Keep conditional source controls due.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "source_visual_support_valid": {
    "timing": "si se usa soporte visual; si no corresponde, acreditar positivamente la no aplicación dentro del mismo control según el contrato de fuente, no omitirlo por ausencia de dato.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Resolve the actual E9 source through active canonical policy, classified operation registry and exact admitted PINNED revision; no external hydration or fallback in the typed SQL path. Keep conditional source controls due.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "source_existing_artifact_valid": {
    "timing": "en EVALUATE_EXISTING o REMEDIATE_EXISTING; si no corresponde, acreditar positivamente la no aplicación dentro del mismo control según el contrato de fuente, no omitirlo por ausencia de dato.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Resolve the actual E9 source through active canonical policy, classified operation registry and exact admitted PINNED revision; no external hydration or fallback in the typed SQL path. Keep conditional source controls due.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "SQL_EFFECT_SINGLE_INVOCATION",
  "scope": "Invocación de función SQL con efecto o mutación secuencial.",
  "groups": 3,
  "facts": {
   "sql_effect_invocation_isolated": {
    "timing": "antes de invocar función con efecto",
    "type": "boolean",
    "phase": "PRE",
    "reason": "Exact E9 material proof from the fenced execution, installed typed writer, canonical dispatch or independently verified terminal ledger; no effect authority granted.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "sql_effect_cardinality_verified": {
    "timing": "después de invocar efecto",
    "type": "boolean",
    "phase": "POST",
    "reason": "Published terminal/readback timing; ENTER precedes the effect.",
    "producer": null
   },
   "sql_same_row_mutation_statement_valid": {
    "timing": "al modificar misma fila secuencialmente",
    "type": "boolean",
    "phase": "POST",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   }
  }
 },
 {
  "rule": "STAGE_APPROPRIATE_GENERIC_CONTRACT",
  "scope": "Construcción y consumo de contratos compartidos, admisión, prueba y efecto según etapa, clase, dominio y entorno.",
  "groups": 3,
  "facts": {
   "generic_contract_authority_valid": {
    "timing": "Al resolver operación, destino, invocador, acciones, límites y autoridad vigente antes del efecto; no inferir permiso por estado, RLS o lectura histórica; separar solo lectura de escritura.",
    "type": "boolean",
    "phase": "PRE",
    "reason": "E9 material readback from the sealed effect identity, exact dispatch and contract, or independently verified terminal receipt; no caller fact and no authority grant.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "stage_evidence_applicable": {
    "timing": "Al exigir evidencia de etapa y clase; admitir sandbox expresamente autorizado sin exigir producción ni candidato futuro; bloquear únicamente el efecto dependiente.",
    "type": "boolean",
    "phase": "BOTH",
    "reason": "Evaluate the exact canonical E9 readback; missing, contradictory or unverified evidence remains a refusal and cannot authorize an effect.",
    "producer": "lf_harness_prepare_fact_material_candidate_v1"
   },
   "cross_class_control_valid": {
    "timing": "Al probar clases y dominios aplicables: admisión positiva por etapa y dominio, rechazo de ausencia o cruce de autoridad, frontera de producción preservada y reutilización de infraestructura, configuración y escritores existentes.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "Cross-class and domain testing belongs to separate validation; E9 must still pass scope and authority gates.",
    "producer": null
   }
  }
 },
 {
  "rule": "UNBIASED_E2E_MUTATION_ORACLE",
  "scope": "Diseño y ejecución de pruebas E2E, negativos o mutaciones exigibles.",
  "groups": 6,
  "facts": {
   "e2e_input_unbiased_valid": {
    "timing": "al preparar E2E",
    "type": "boolean",
    "phase": "OUT",
    "reason": "This event is the sandbox audit-row effect, not preparation or execution of a test oracle; PG17 and separate validation retain all test obligations.",
    "producer": null
   },
   "negative_asserts_exact_control": {
    "timing": "al ejecutar negativo",
    "type": "boolean",
    "phase": "OUT",
    "reason": "This event is the sandbox audit-row effect, not preparation or execution of a test oracle; PG17 and separate validation retain all test obligations.",
    "producer": null
   },
   "mutation_oracle_valid": {
    "timing": "al afirmar resistencia al contraejemplo por mutación",
    "type": "boolean",
    "phase": "OUT",
    "reason": "This event is the sandbox audit-row effect, not preparation or execution of a test oracle; PG17 and separate validation retain all test obligations.",
    "producer": null
   },
   "negative_fixture_baseline_precondition_valid": {
    "timing": "antes de negativo",
    "type": "boolean",
    "phase": "OUT",
    "reason": "This event is the sandbox audit-row effect, not preparation or execution of a test oracle; PG17 and separate validation retain all test obligations.",
    "producer": null
   },
   "oracle_independence_and_protection_as_required": {
    "timing": "cuando contrato exige oráculo independiente u oculto",
    "type": "boolean",
    "phase": "OUT",
    "reason": "This event is the sandbox audit-row effect, not preparation or execution of a test oracle; PG17 and separate validation retain all test obligations.",
    "producer": null
   },
   "test_assertions_null_and_cardinality_fail_closed": {
    "timing": "al definir y ejecutar aserción",
    "type": "boolean",
    "phase": "OUT",
    "reason": "This event is the sandbox audit-row effect, not preparation or execution of a test oracle; PG17 and separate validation retain all test obligations.",
    "producer": null
   }
  }
 },
 {
  "rule": "ZERO_COST_ONLY",
  "scope": "Antes de cada invocación de runtime operativo de perfiles: los seis hechos se evalúan en una sola obligación indivisible. No se admite invocación por cumplimiento parcial, evidencia ausente ni fallback pagado.",
  "groups": 1,
  "facts": {
   "atestacion_requerida_disponible": {
    "timing": "Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered SQL-only audit-row writer has an exact fixed target and no profile runtime invocation. The six indivisible facts remain due before any profile runtime invocation; ZERO_COST_ONLY remains required for the sandbox plan.",
    "producer": null
   },
   "bypass_generador": {
    "timing": "Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered SQL-only audit-row writer has an exact fixed target and no profile runtime invocation. The six indivisible facts remain due before any profile runtime invocation; ZERO_COST_ONLY remains required for the sandbox plan.",
    "producer": null
   },
   "costo_cero_acreditado": {
    "timing": "Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered SQL-only audit-row writer has an exact fixed target and no profile runtime invocation. The six indivisible facts remain due before any profile runtime invocation; ZERO_COST_ONLY remains required for the sandbox plan.",
    "producer": null
   },
   "evidencia_sustituta": {
    "timing": "Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered SQL-only audit-row writer has an exact fixed target and no profile runtime invocation. The six indivisible facts remain due before any profile runtime invocation; ZERO_COST_ONLY remains required for the sandbox plan.",
    "producer": null
   },
   "openai_api_live": {
    "timing": "Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered SQL-only audit-row writer has an exact fixed target and no profile runtime invocation. The six indivisible facts remain due before any profile runtime invocation; ZERO_COST_ONLY remains required for the sandbox plan.",
    "producer": null
   },
   "runtime_real_autorizado": {
    "timing": "Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad.",
    "type": "boolean",
    "phase": "OUT",
    "reason": "The registered SQL-only audit-row writer has an exact fixed target and no profile runtime invocation. The six indivisible facts remain due before any profile runtime invocation; ZERO_COST_ONLY remains required for the sandbox plan.",
    "producer": null
   }
  }
 }
]'::jsonb) LOOP
   SELECT * INTO STRICT exclusion_rule0 FROM plataforma.nucleo_regla_versiones
    WHERE regla=review0->>'rule' AND estado='PUBLICADA' AND vigente_hasta IS NULL
     AND efecto='BLOQUEAR' AND ficha#>>'{aplicabilidad,binding_state}'='UNBOUND'
     AND ficha#>>'{aplicabilidad,scope_semantic}'=review0->>'scope';
   SELECT jsonb_object_agg(req->>'fact_code',jsonb_build_object('timing',req->>'when_due_semantic','type',req->>'value_type'))
   INTO observed_timing0 FROM jsonb_array_elements(exclusion_rule0.ficha#>'{aplicabilidad,groups}') g
   CROSS JOIN LATERAL jsonb_array_elements(g->'requirements') req;
   SELECT jsonb_object_agg(key,jsonb_build_object('timing',value->>'timing','type',value->>'type'))
   INTO expected_timing0 FROM jsonb_each(review0->'facts');
   IF observed_timing0 IS DISTINCT FROM expected_timing0 OR
      jsonb_array_length(exclusion_rule0.ficha#>'{aplicabilidad,groups}')<>(review0->>'groups')::int
   THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_rule0.regla||': E9 reviewed catalog drift';END IF;
   review_count0:=review_count0+1;
   FOR exclusion_group0 IN SELECT value FROM jsonb_array_elements(exclusion_rule0.ficha#>'{aplicabilidad,groups}') LOOP
    IF jsonb_array_length(exclusion_group0->'required_facts')<>jsonb_array_length(exclusion_group0->'requirements')
      OR jsonb_array_length(exclusion_group0->'required_facts')=0
    THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_rule0.regla||': incomplete reviewed group';END IF;
    FOR exclusion_fact0 IN SELECT value FROM jsonb_array_elements_text(exclusion_group0->'required_facts') LOOP
     review_fact0:=review0#>ARRAY['facts',exclusion_fact0];
     IF review_fact0 IS NULL OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h
       WHERE h.codigo=exclusion_fact0 AND h.tipo_dato=review_fact0->>'type')
     THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_fact0||': reviewed fact type drift';END IF;
     review_disposition0:=CASE WHEN review_fact0->>'phase'='OUT'
       OR (review_fact0->>'phase'='PRE' AND action0='COMPLETE')
       OR (review_fact0->>'phase'='POST' AND action0='ENTER') THEN 'NOT_DUE' ELSE 'APPLICABLE_DUE' END;
     IF review_disposition0='NOT_DUE' THEN
      IF refs0 ? exclusion_fact0 OR (applicability0 ? exclusion_fact0 AND
          applicability0#>>ARRAY[exclusion_fact0,'disposition'] IS DISTINCT FROM 'NOT_DUE')
      THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_fact0||': conflicting reviewed exclusion';END IF;
      applicability0:=applicability0||jsonb_build_object(exclusion_fact0,jsonb_build_object(
       'disposition','NOT_DUE','reason',review_fact0->>'reason',
       'exclusion_basis',jsonb_build_object('rule',exclusion_rule0.regla,'version',exclusion_rule0.version,
        'package_digest',plataforma.nucleo_hash_paquete_v1(exclusion_rule0.regla,exclusion_rule0.version),
        'condition_path',exclusion_group0->'condition_path','policy_sha256',policy_digest0)));
      review_out0:=review_out0+1;
     ELSE
      IF applicability0 ? exclusion_fact0 AND
        applicability0#>>ARRAY[exclusion_fact0,'disposition'] IS DISTINCT FROM 'APPLICABLE_DUE'
      THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_fact0||': conflicting reviewed obligation';END IF;
      applicability0:=applicability0||jsonb_build_object(exclusion_fact0,jsonb_build_object(
       'disposition','APPLICABLE_DUE','reason',review_fact0->>'reason')
       ||CASE WHEN review_fact0 ? 'residual_evidence_required' THEN jsonb_build_object(
        'residual_evidence_required',review_fact0->'residual_evidence_required') ELSE '{}'::jsonb END);
      review_due0:=review_due0+1;
      IF review_fact0->>'producer'='lf_execution_facts_v1' AND NOT refs0 ? exclusion_fact0 THEN
       IF to_regprocedure(step0.resolver_ref) IS DISTINCT FROM to_regprocedure('public.lf_execution_facts_v1(text,text)')
        OR position(quote_literal(exclusion_fact0) in pg_get_functiondef(to_regprocedure(step0.resolver_ref)))=0
       THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_fact0||': existing producer declaration drift';END IF;
       refs0:=refs0||jsonb_build_object(exclusion_fact0,'supabase://public/lf_execution_facts_v1#resolved/'||exclusion_fact0);
       resolved0:=resolved0||jsonb_build_object(exclusion_fact0,producer_sha0);
      END IF;
      IF review_fact0->>'producer'='lf_harness_prepare_fact_material_candidate_v1' AND NOT refs0 ? exclusion_fact0
        AND (review_fact0->'requires_qualified_native_issuer' IS DISTINCT FROM 'true'::jsonb OR native_issuer_count0=1) THEN
       IF position(quote_literal(exclusion_fact0) in pg_get_functiondef(terminal_producer0))=0
       THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=exclusion_fact0||': material producer declaration drift';END IF;
       refs0:=refs0||jsonb_build_object(exclusion_fact0,'supabase://private/lf_harness_prepare_fact_material_candidate_v1#resolved/'||exclusion_fact0);
       resolved0:=resolved0||jsonb_build_object(exclusion_fact0,terminal_digest0);
      END IF;
      IF refs0 ? exclusion_fact0 THEN review_bound0:=review_bound0+1;
      ELSE review_gap0:=review_gap0+1;END IF;
     END IF;
    END LOOP;
   END LOOP;
  END LOOP;
  IF review_count0<>38 OR review_due0<>review_bound0+review_gap0
  THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='Reviewed E9 catalog coverage drift';END IF;
  RAISE NOTICE 'D04_E9_CATALOG_REVIEW action=% rules=% due=% excluded=% declared_provider=% unresolved_provider=% effect_authority=false',
    action0,review_count0,review_due0,review_out0,review_bound0,review_gap0;



  SELECT resolver_id INTO STRICT digest0 FROM private.lf_evidence_resolver_registry_v1
   WHERE active AND provider='SUPABASE' AND trust_level='TRUSTED_PROVIDER_BOUND'
   AND verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST';
  outputs0:=jsonb_build_array(jsonb_build_object('output_code','SANDBOX_'||action0||'_READBACK',
   'resolver_id',digest0,'fact_resolver_refs',refs0,'fact_resolver_definition_sha256',resolved0)
   ||CASE WHEN action0='COMPLETE' THEN jsonb_build_object('source_action','ENTER') ELSE '{}'::jsonb END);
  events0:=events0||jsonb_build_array(jsonb_build_object('step_id',step_id0,'harness_action',action0,
   'event_code',em0.event_type,'event_contract_sha256',em0.contract_sha256,'step_contract_sha256',step_sha0,
   'producer_ref',step0.resolver_ref,'producer_definition_sha256',producer_sha0,
   'normative_outputs',outputs0,'normative_applicability',applicability0));
 END LOOP;
 code0:=base0.contract_code||'-D04-E9';
 decl0:=jsonb_build_object('operation_code',op0,'contract_code',code0,'contract_path',tr.target_path,
  'allowed',base0.allowed||jsonb_build_object('effect_class','SANDBOX_SCOPED_WRITE','authority_ceiling','CONTEXT_DECLARATION_ONLY',
   'prevention_preflight',jsonb_build_object('required_before_write',ekb_policy0,
    'policy_source_readback_sha256',private.lf_sha256_jsonb_v1(ekb_sources0),
    'policy_sha256',private.lf_sha256_jsonb_v1(ekb_policy0),
    'source_contract_attested',false,'occurrence_receipt_required',true,
    'effect_authority',false),
   'shared_evidence_sources',jsonb_build_object('operation_code','*',
    'EKB_PREVENTION_CLOSURE',jsonb_build_object('source_step_contract','PRE_EKB_GATE',
     'context_reader','public.lf_harness_context_read_v1(text,text,text[],text[])',
     'anchor','public.fn_lf_evidence_ledger_anchor_v1','material_resolver_definition_sha256',terminal_digest0,
     'requires_executed_control_evidence',true,'source_authority_granted',false),
    'NATIVE_EXECUTOR_PROVENANCE',jsonb_build_object('technical_execution_binding',true,
     'material_resolver_definition_sha256',terminal_digest0,'requires_independent_native_attestation',true,
     'native_runtime_attested',false,'source_authority_granted',false,
     'assurance_boundary',jsonb_build_object(
      'scope','ANY_AUTHORIZED_OPERATION',
      'operational_execution',jsonb_build_object('assurance_level','OPERATIONAL_EXECUTION_BOUND',
       'sources',jsonb_build_array('public.lf_execution_owner_declare_v1','public.lf_execution_facts_v1',
        'private.lf_execution_pins_v1','private.lf_orchestrator_dispatch_receipts_v1'),
       'facts',jsonb_build_array('native_execution_bound'),'provider_identity_proven',false),
      'documentary_readback',jsonb_build_object('assurance_level','DOCUMENTARY_READBACK_CONSISTENT',
       'validator','check_native_provenance_readback','provider_identity_proven',false),
      'native_provider_session',jsonb_build_object('assurance_level','NATIVE_PROVIDER_SESSION_ATTESTED',
       'facts',jsonb_build_array('native_provenance_valid','native_session_current','native_remote_fallback_used'),
       'requires_exact_occurrence',true,'requires_authorized_issuer',true,
       'judge_independence_is_separate',true,'effect_authority_granted',false)),
     'issuer_discovery',jsonb_build_object('interface_status','CANDIDATE_NOT_HOMOLOGATED','provider','GOVERNED_EXTERNAL','verification_method','NATIVE_PROVIDER_SESSION_ATTESTATION_V1',
      'qualified_issuer_count',native_issuer_count0,'resolver_id',CASE WHEN native_issuer_count0=1 THEN native_issuer_resolver0 END,
      'issuer_registration_performed',false,'independent_provider_readback_required',true,'signature_only_sufficient',false))),
   'technical_decision_boundary',jsonb_build_object('mode','TECHNICAL_CONTRACT_ONLY','human_decision_required',false,
   'scope','SANDBOX_ONLY','target_code','REGISTER_RUN_LF','action','REGISTER_RUN',
   'mutation_kind','INSERT_NEW','max_rows',1,'production_allowed',false,
   'normative_approval_substitution_allowed',false,'policy_sha256',policy_digest0),
   'tenant_boundary_model',jsonb_build_object('mode','SINGLE_DOMAIN_AUDIT_MARKER','domain_code',policy0->>'domain_code',
    'target_code','REGISTER_RUN_LF','action','REGISTER_RUN','tenant_data_allowed',false,'policy_sha256',policy_digest0),
   'lifecycle',jsonb_build_object('domain',prior0.allowed#>>'{lifecycle,domain}','version',(prior0.allowed#>>'{lifecycle,version}')::int+1,
    'predecessor',jsonb_build_object('contract_code',prior0.contract_code,'contract_sha256',prior0.contract_sha,'version',prior0.allowed#>'{lifecycle,version}'),'events',events0)),
  'blocked',base0.blocked,'required_before_write',base0.required_before_write,'required_after_write',base0.required_after_write);
 digest0:=private.lf_sha256_jsonb_v1(decl0);
 INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,contract_sha,allowed,blocked,
  required_before_write,required_after_write,status,created_by_execution_id)
 VALUES(op0,code0,tr.target_path,digest0,decl0->'allowed',decl0->'blocked',decl0->'required_before_write',
  decl0->'required_after_write','CANDIDATO_READ_ONLY',actor0) ON CONFLICT(operation_code,contract_code) DO NOTHING;
 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_contracts c WHERE c.operation_code=op0 AND c.contract_code=code0
  AND c.contract_sha=digest0 AND c.allowed=decl0->'allowed' AND c.status='CANDIDATO_READ_ONLY'
  AND c.allowed->'runtime_effect_enabled'='false'::jsonb AND c.allowed->'production_allowed'='false'::jsonb)
 OR EXISTS(SELECT 1 FROM public.lf_operation_effect_guard WHERE execution_id=actor0)
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='E9 candidate readback drift';END IF;
 RAISE NOTICE 'D04_E9_DECLARATION_READBACK actions=2 groups=7 contract=% step=% effect_authority=false runtime_activation=false',digest0,step_sha0;
END $d04_e9_declaration$;

-- Reuse the D03 declaration-to-successor algorithm for the entire effective
-- package, scoped to the same governed sandbox operation. An absent declaration
-- cannot become NOT_DUE. No judgment is synthesized and no historical row edited.
DO $d04_package$
DECLARE
 prior plataforma.nucleo_regla_versiones%ROWTYPE; stage0 record;
 moments0 jsonb; moment0 jsonb; group0 jsonb; fact0 text;
 refs0 jsonb; local_refs0 jsonb; groups0 jsonb; group_moments0 jsonb;
 gaps0 jsonb; all_gaps0 jsonb:='[]'::jsonb;
 ref0 text; digest0 text; parts0 text[]; resolver0 text; explicit0 jsonb;
 n int; verified0 int; due0 int; not_due0 int; group_bad0 boolean;
 disposition0 text; metadata0 jsonb; tests0 jsonb; proposal0 jsonb; issue0 text;
 result0 jsonb; candidate0 int; package0 text; proposed0 int:=0; promoted0 int:=0;
 inspected0 int:=0; pending_judgment0 jsonb:='[]'::jsonb;
BEGIN
 SELECT s.stage,s.nucleo_nodo INTO STRICT stage0 FROM private.lf_lifecycle_stages_v1 s
 WHERE s.code='FORMALIZATION' AND s.effect_stage AND s.normative_basis='CURRENT';
 SELECT resolver_id INTO STRICT resolver0 FROM private.lf_evidence_resolver_registry_v1
 WHERE active AND provider='SUPABASE' AND trust_level='TRUSTED_PROVIDER_BOUND'
 AND verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST';
 SELECT coalesce(jsonb_agg(DISTINCT jsonb_build_object(
   'context',jsonb_build_object('selector_kind','SHARED_EVENT_ACTION_CONTRACT',
    'domain',c.allowed#>>'{lifecycle,domain}','harness_action',em.harness_event,
    'lifecycle_stage',st.stage,'occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
    'event_contract_ref','supabase://private/lf_event_type_contracts_v2/'||v.event_type,
    'event_contract_sha256',v.contract_sha256,'effect_scope','EFFECT','operation_code',c.operation_code),
   'outputs',ev->'normative_outputs','applicability',ev->'normative_applicability',
   'producer_ref',ev->>'producer_ref','producer_digest',ev->>'producer_definition_sha256',
   'exclusion_source',jsonb_build_object('contract_code',c.contract_code,'contract_sha256',c.contract_sha))),'[]'::jsonb)
 INTO moments0
 FROM public.lf_operation_contracts c
 CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(c.allowed#>'{lifecycle,events}')='array'
  THEN c.allowed#>'{lifecycle,events}' ELSE '[]'::jsonb END) q(ev)
 JOIN public.lf_operation_step_contracts sc ON sc.operation_code=c.operation_code
  AND sc.step_id=ev->>'step_id' AND sc.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
 JOIN private.lf_lifecycle_stages_v1 st ON st.stage=private.lf_step_stage_v1(c.operation_code,sc.step_id)
 JOIN private.lf_harness_event_map_v1 em ON em.event_code=ev->>'event_code' AND em.harness_event=ev->>'harness_action'
 JOIN public.v_lf_event_contract_provenance_effective_v4 v ON v.event_type=em.event_code
  AND v.contract_sha256=ev->>'event_contract_sha256' AND v.provenance_valid
 JOIN pg_proc p ON p.oid=to_regprocedure(ev->>'producer_ref') AND p.prokind='f'
 WHERE c.operation_code='HARNESS_SANDBOX_AUDIT_LF'
 AND c.allowed#>>'{lifecycle,domain}'='plataforma'
 AND c.allowed->'sandbox_only'='true'::jsonb AND c.allowed->'production_allowed'='false'::jsonb
 AND st.effect_stage AND st.stage=stage0.stage AND st.normative_basis='CURRENT'
 AND ev->>'step_contract_sha256'=private.lf_step_contract_set_v1(c.operation_code)->>sc.step_id
 AND ev->>'producer_definition_sha256'=encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex')
 AND jsonb_typeof(ev->'normative_outputs')='array'
 AND em.harness_event IN ('ENTER','COMPLETE') AND c.allowed->>'effect_class'='SANDBOX_SCOPED_WRITE'
 AND ((c.status='ACTIVE_ENFORCEMENT' AND c.allowed->'runtime_effect_enabled'='true'::jsonb)
  OR (c.status='CANDIDATO_READ_ONLY' AND c.allowed->'runtime_effect_enabled'='false'::jsonb
   AND c.allowed->>'authority_ceiling'='CONTEXT_DECLARATION_ONLY' AND c.contract_code LIKE '%-D04-E9'));
 IF jsonb_array_length(moments0)<>2 OR (SELECT count(DISTINCT m#>>'{context,harness_action}')
   FROM jsonb_array_elements(moments0) m)<>2
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(moments0) m
   WHERE m#>>'{context,effect_scope}' IS DISTINCT FROM 'EFFECT'
    OR m#>>'{context,lifecycle_stage}' IS DISTINCT FROM stage0.stage
    OR m#>>'{context,operation_code}' IS DISTINCT FROM 'HARNESS_SANDBOX_AUDIT_LF')
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='D04 exact EFFECT declaration set unresolved';END IF;
 -- The existing historical v3 package remains intact. This discovery set
 -- must not require D03 to materialize obligations for D04 or infer an
 -- exclusion from missing declarations. Release still checks every effective
 -- blocking rule and requires a competent judgment for each successor.
 RAISE NOTICE 'D04_EFFECT_PACKAGE_SCOPE actions=2 effect_scope=EFFECT historical_rebind=false effect_authority=false';
 FOR prior IN SELECT p.* FROM plataforma.nucleo_regla_versiones p
 WHERE p.estado='PUBLICADA' AND p.vigente_hasta IS NULL AND p.efecto='BLOQUEAR'
 AND p.regla<>'VERSIONED_CONTRACT_BOUNDARY' AND p.ficha#>>'{aplicabilidad,binding_state}'='UNBOUND'
 AND EXISTS(SELECT 1 FROM plataforma.nucleo_reglas_efectivas_v1(stage0.nucleo_nodo,transaction_timestamp()) e
  WHERE e.regla=p.regla AND e.version=p.version) ORDER BY p.regla
 LOOP
  inspected0:=inspected0+1;groups0:='[]'::jsonb;gaps0:='[]'::jsonb;
  IF (SELECT count(DISTINCT x#>>'{context,harness_action}') FROM jsonb_array_elements(moments0) x
    WHERE x#>>'{context,effect_scope}'='EFFECT')<>2 THEN
   gaps0:=gaps0||jsonb_build_array(jsonb_build_object('reason','EFFECT_EVENT_DECLARATIONS_MISSING'));
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(moments0) x GROUP BY x->'context' HAVING count(*)<>1) THEN
   gaps0:=gaps0||jsonb_build_array(jsonb_build_object('reason','AMBIGUOUS_EVENT_DECLARATION'));
  END IF;
  FOR group0 IN SELECT value FROM jsonb_array_elements(prior.ficha#>'{aplicabilidad,groups}') LOOP
   refs0:='{}'::jsonb;group_moments0:='[]'::jsonb;group_bad0:=false;
   FOR moment0 IN SELECT value FROM jsonb_array_elements(moments0) ORDER BY value->'context' LOOP
    due0:=0;not_due0:=0;local_refs0:='{}'::jsonb;
    FOR fact0 IN SELECT value FROM jsonb_array_elements_text(group0->'required_facts') LOOP
     SELECT count(*),min(d->'fact_resolver_refs'->>fact0),min(d->'fact_resolver_definition_sha256'->>fact0)
      INTO n,ref0,digest0 FROM jsonb_array_elements(moment0->'outputs') d
      WHERE d->>'resolver_id'=resolver0 AND jsonb_typeof(d->'fact_resolver_refs'->fact0)='string';
     explicit0:=moment0->'applicability'->fact0;
     IF n=0 AND explicit0->>'disposition'='NOT_DUE'
       AND jsonb_typeof(explicit0->'reason')='string' AND nullif(btrim(explicit0->>'reason'),'') IS NOT NULL THEN
      not_due0:=not_due0+1;CONTINUE;
     END IF;
     parts0:=regexp_match(coalesce(ref0,''),'^supabase://([a-z_][a-z0-9_]*)/([a-z_][a-z0-9_]*)#resolved/([a-zA-Z0-9_]+)$');
     verified0:=0;
     IF n=1 AND parts0 IS NOT NULL AND parts0[3]=fact0 THEN
      SELECT count(*) INTO verified0 FROM pg_proc f JOIN pg_namespace ns ON ns.oid=f.pronamespace
       WHERE f.prokind='f' AND ns.nspname=parts0[1] AND f.proname=parts0[2]
        AND encode(sha256(convert_to(pg_get_functiondef(f.oid),'UTF8')),'hex')=
         coalesce(digest0,CASE WHEN f.oid=to_regprocedure(moment0->>'producer_ref') THEN moment0->>'producer_digest' END);
     END IF;
     IF n<>1 OR verified0<>1 OR (explicit0 IS NOT NULL AND explicit0->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE') THEN
      group_bad0:=true;
      gaps0:=gaps0||jsonb_build_array(jsonb_build_object('condition_path',group0->'condition_path',
       'fact',fact0,'context',moment0->'context','declared_candidates',n,'verified_resolvers',verified0,
       'reason',CASE WHEN n=0 THEN 'DECLARATION_OR_APPLICABILITY_MISSING' WHEN n<>1 THEN 'DECLARATION_AMBIGUOUS'
        WHEN verified0<>1 THEN 'RESOLVER_DEFINITION_UNVERIFIED' ELSE 'CONFLICTING_APPLICABILITY_DECLARATION' END));
     ELSE
      local_refs0:=local_refs0||jsonb_build_object(fact0,ref0);
      IF NOT refs0 ? fact0 THEN refs0:=refs0||jsonb_build_object(fact0,ref0); END IF;
      due0:=due0+1;
     END IF;
    END LOOP;
    disposition0:=CASE WHEN due0=jsonb_array_length(group0->'required_facts') THEN 'APPLICABLE_DUE'
     WHEN not_due0=jsonb_array_length(group0->'required_facts') THEN 'NOT_DUE' END;
    IF disposition0 IS NULL THEN group_bad0:=true;
    ELSE
     group_moments0:=group_moments0||jsonb_build_array(jsonb_build_object('context',moment0->'context','disposition',disposition0)
      ||CASE WHEN disposition0='APPLICABLE_DUE' THEN jsonb_build_object('fact_resolver_refs',local_refs0)
        ELSE jsonb_build_object('exclusion_source',moment0->'exclusion_source') END);
    END IF;
   END LOOP;
   IF NOT group_bad0 AND jsonb_array_length(group_moments0)=jsonb_array_length(moments0)
    AND ((SELECT count(*) FROM jsonb_object_keys(refs0))=jsonb_array_length(group0->'required_facts')
     OR (refs0='{}'::jsonb AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(group_moments0) x
       WHERE x->>'disposition' IS DISTINCT FROM 'NOT_DUE'))) THEN
    groups0:=groups0||jsonb_build_array(group0||jsonb_build_object('moments',group_moments0,'fact_resolver_refs',refs0));
   ELSE gaps0:=gaps0||jsonb_build_array(jsonb_build_object('condition_path',group0->'condition_path',
    'reason','GROUP_POSITIVE_BINDING_INCOMPLETE','required_facts',group0->'required_facts'));END IF;
  END LOOP;
  IF jsonb_array_length(gaps0)>0 OR jsonb_array_length(groups0)<>jsonb_array_length(prior.ficha#>'{aplicabilidad,groups}') THEN
   all_gaps0:=all_gaps0||jsonb_build_array(jsonb_build_object('rule',prior.regla,'version',prior.version,'gaps',gaps0));CONTINUE;
  END IF;
  metadata0:=(prior.ficha->'aplicabilidad')||jsonb_build_object('binding_state','BOUND','groups',groups0);
  issue0:=plataforma.nucleo_aplicabilidad_metadata_problema_v1(prior.condicion,metadata0);
  IF issue0 IS NOT NULL THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=prior.regla||':'||issue0; END IF;
  SELECT jsonb_agg(jsonb_build_object('casuistica',t.casuistica,'entrada',t.entrada,'esperado',t.esperado) ORDER BY t.n)
   INTO tests0 FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=prior.regla AND t.version=prior.version;
  IF jsonb_typeof(tests0) IS DISTINCT FROM 'array' OR jsonb_array_length(tests0)=0 THEN
   RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL=prior.regla;END IF;
  proposal0:=prior.ficha||jsonb_build_object('tipo','CAMBIO','origen',jsonb_build_object('tipo','MIGRACION',
   'ref','lf_harness_d04_sandbox_effect_authority_v1','solicitante',prior.ficha->>'dueno'),'aplicabilidad',metadata0,'pruebas',tests0);
  candidate0:=NULL;
  SELECT version INTO candidate0 FROM plataforma.nucleo_regla_versiones
   WHERE regla=prior.regla AND estado='CANDIDATA' AND ficha=proposal0-'pruebas';
  IF candidate0 IS NULL THEN
   result0:=plataforma.nucleo_regla_proponer_v1(proposal0,true);
   IF result0->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN
    RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL=result0::text;END IF;
   candidate0:=(result0->>'version')::int;
  END IF;
  proposed0:=proposed0+1;
  package0:=plataforma.nucleo_hash_paquete_v1(prior.regla,candidate0);
  IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_juicios j WHERE j.regla=prior.regla AND j.version=candidate0
   AND j.hash_evaluado=package0 AND j.veredicto='PASS') THEN
   pending_judgment0:=pending_judgment0||jsonb_build_array(jsonb_build_object('rule',prior.regla,'version',candidate0,'package',package0));
   CONTINUE;
  END IF;
  result0:=plataforma.nucleo_regla_promover_v1(prior.regla,NULL);
  IF result0->>'resultado' IS DISTINCT FROM 'PROMOVIDA_AUTO' THEN
   RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL=result0::text;END IF;
  promoted0:=promoted0+1;
 END LOOP;
 RAISE NOTICE 'D04_EFFECTIVE_PACKAGE_BINDING %',jsonb_build_object('inspected',inspected0,
  'qualified_moments',jsonb_array_length(moments0),'proposed',proposed0,'promoted',promoted0,
  'pending_judgments',pending_judgment0,'unresolved_rules',jsonb_array_length(all_gaps0),'effect_authority',false);
 -- Report the first exact missing producer obligation without logging a huge
 -- repeated cross product. The release gate reports every remaining rule.
 IF jsonb_array_length(all_gaps0)>0 THEN
  RAISE NOTICE 'D04_EFFECTIVE_PACKAGE_FIRST_GAP %',jsonb_build_object('rule',all_gaps0#>'{0,rule}',
   'version',all_gaps0#>'{0,version}','gap',all_gaps0#>'{0,gaps,0}');
  -- Preserve the complete unresolved fact/action set for the next admitted
  -- repair, without leaking execution data or substituting a first-gap loop.
  RAISE NOTICE 'D04_EFFECTIVE_PACKAGE_RESIDUAL %',(SELECT jsonb_agg(jsonb_build_object(
   'rule',rr->>'rule','gaps',(SELECT jsonb_agg(DISTINCT jsonb_build_object(
    'fact',gg->>'fact','action',gg#>>'{context,harness_action}','reason',gg->>'reason'))
    FROM jsonb_array_elements(rr->'gaps') gg WHERE gg ? 'fact')))
   FROM jsonb_array_elements(all_gaps0) rr);
 END IF;
END $d04_package$;

-- A proposal cannot authorize itself. This publication gate is intentionally
-- fail-closed until the exact producer declarations and a competent judgment
-- exist. Never turn the current UNBOUND obligations into NOT_DUE to pass.
DO $d04_release$
DECLARE v plataforma.nucleo_regla_versiones%ROWTYPE; c public.lf_operation_contracts%ROWTYPE;
 current0 record; stage0 record; group0 jsonb; context0 jsonb; selected0 jsonb;
 proof0 jsonb; digest0 text; result0 jsonb; unresolved0 jsonb:='[]'::jsonb;
 contract_count0 int; expected_rules0 int:=0; judged_rules0 int:=0;
 release_actor0 text; release_allowed0 jsonb; release_code0 text; release_decl0 jsonb; release_sha0 text;
BEGIN
 SELECT * INTO STRICT v FROM plataforma.nucleo_regla_versiones
 WHERE regla='VERSIONED_CONTRACT_BOUNDARY' AND version=4;
 IF v.ficha#>>'{aplicabilidad,binding_state}' IS DISTINCT FROM 'BOUND'
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'; END IF;
 SELECT s.stage,s.nucleo_nodo INTO STRICT stage0 FROM private.lf_lifecycle_stages_v1 s
 WHERE s.code='FORMALIZATION' AND s.effect_stage AND s.normative_basis='CURRENT';
 SELECT count(*) INTO contract_count0 FROM public.lf_operation_contracts
 WHERE operation_code='HARNESS_SANDBOX_AUDIT_LF' AND status='ACTIVE_ENFORCEMENT'
  AND allowed->>'effect_class'='SANDBOX_SCOPED_WRITE'
  AND allowed->'sandbox_only'='true'::jsonb AND allowed->'production_allowed'='false'::jsonb
  AND allowed->'runtime_effect_enabled'='true'::jsonb;
 -- Resolve the immutable declaration first. Its SHA is referenced by
 -- positive exclusions in the normative packages and must never change.
 SELECT * INTO STRICT c FROM public.lf_operation_contracts WHERE operation_code='HARNESS_SANDBOX_AUDIT_LF'
  AND contract_code LIKE '%-D04-E9' AND status='CANDIDATO_READ_ONLY'
  AND allowed->>'effect_class'='SANDBOX_SCOPED_WRITE'
  AND allowed->'sandbox_only'='true'::jsonb AND allowed->'production_allowed'='false'::jsonb
  AND allowed->'runtime_effect_enabled'='false'::jsonb;
 IF c.contract_sha IS DISTINCT FROM private.lf_sha256_jsonb_v1(jsonb_build_object(
  'operation_code',c.operation_code,'contract_code',c.contract_code,'contract_path',c.contract_path,
  'allowed',c.allowed,'blocked',c.blocked,'required_before_write',c.required_before_write,'required_after_write',c.required_after_write))
 OR c.allowed#>'{prevention_preflight,occurrence_receipt_required}' IS DISTINCT FROM 'true'::jsonb
 OR c.allowed#>'{prevention_preflight,policy_sha256}' IS DISTINCT FROM
    to_jsonb(private.lf_sha256_jsonb_v1(c.allowed#>'{prevention_preflight,required_before_write}'))
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='D04 declaration or preventive policy integrity unresolved';END IF;
 -- Check the complete applicable package, not only this one rule. Report all
 -- unresolved entries so a subsequent governed repair can use exact evidence.
 FOR current0 IN SELECT DISTINCT r.regla,r.version,p.ficha,p.condicion
   FROM plataforma.nucleo_reglas_efectivas_v1(stage0.nucleo_nodo,transaction_timestamp()) r
   JOIN plataforma.nucleo_regla_versiones p ON p.regla=r.regla AND p.version=r.version
   WHERE p.efecto='BLOQUEAR' AND p.regla<>v.regla LOOP
  expected_rules0:=expected_rules0+1;
  IF current0.ficha#>>'{aplicabilidad,binding_state}' IS DISTINCT FROM 'BOUND'
  THEN
   -- Carry the precise outstanding obligation into the admitted D07 incident.
   -- A registry row or group name is not a competent fact producer.
   SELECT coalesce(jsonb_agg(jsonb_build_object(
    'condition_path',g->'condition_path','required_facts',g->'required_facts',
    'requirements',g->'requirements') ORDER BY g->'condition_path'),'[]'::jsonb)
   INTO group0
   FROM jsonb_array_elements(CASE WHEN jsonb_typeof(current0.ficha#>'{aplicabilidad,groups}')='array'
    THEN current0.ficha#>'{aplicabilidad,groups}' ELSE '[]'::jsonb END) g;
   unresolved0:=unresolved0||jsonb_build_array(jsonb_build_object(
    'rule',current0.regla,'version',current0.version,
    'binding',current0.ficha#>>'{aplicabilidad,binding_state}','groups',group0));
  ELSE
   IF EXISTS(SELECT 1 FROM plataforma.nucleo_juicios j WHERE j.regla=current0.regla
     AND j.version=current0.version AND j.hash_evaluado=plataforma.nucleo_hash_paquete_v1(current0.regla,current0.version)
     AND j.veredicto='PASS') THEN judged_rules0:=judged_rules0+1;
   ELSE unresolved0:=unresolved0||jsonb_build_array(jsonb_build_object('rule',current0.regla,
    'version',current0.version,'reason','Exact competent judgment missing'));END IF;
   FOR context0 IN SELECT DISTINCT m->'context'
     FROM jsonb_array_elements(v.ficha#>'{aplicabilidad,groups}') g
     CROSS JOIN LATERAL jsonb_array_elements(g->'moments') m
     WHERE m#>>'{context,effect_scope}'='EFFECT' LOOP
    selected0:=plataforma.nucleo_aplicabilidad_grupos_v1(current0.condicion,current0.ficha->'aplicabilidad',
     (context0-'selector_kind')||jsonb_build_object('operation_code','HARNESS_SANDBOX_AUDIT_LF',
      'operation_revision_sha256',public.lf_operation_revision_sha256_v1('HARNESS_SANDBOX_AUDIT_LF')));
    IF selected0->>'status' IS DISTINCT FROM 'SELECTED' THEN
     unresolved0:=unresolved0||jsonb_build_array(jsonb_build_object('rule',current0.regla,'version',current0.version,'context',context0,'status',selected0->>'status','reason',selected0->>'reason'));
    END IF;
   END LOOP;
  END IF;
 END LOOP;
 IF jsonb_array_length(unresolved0)>0 OR expected_rules0<>42 OR judged_rules0<>expected_rules0
   OR contract_count0>1 THEN
  RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=jsonb_build_object(
   'candidate_version',v.version,'unresolved_rules',unresolved0,'expected_other_rules',expected_rules0,
   'exact_other_judgments',judged_rules0,'active_sandbox_contracts',contract_count0,
   'effect_authority',false)::text;
 END IF;
 -- Reuse an actual competent judgment on exactly this candidate. No generic
 -- PASS, copied score, or fabricated ledger claim can substitute.
 digest0:=plataforma.nucleo_hash_paquete_v1(v.regla,v.version);
 IF v.estado='CANDIDATA' THEN
  IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_juicios j WHERE j.regla=v.regla AND j.version=v.version
   AND j.hash_evaluado=digest0 AND j.veredicto='PASS')
  THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL='Exact competent candidate judgment required'; END IF;
  result0:=plataforma.nucleo_regla_promover_v1(v.regla,NULL);
  IF result0->>'resultado' IS DISTINCT FROM 'PROMOVIDA_AUTO'
  THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL=result0::text; END IF;
 ELSIF v.estado IS DISTINCT FROM 'PUBLICADA' OR v.vigente_hasta IS NOT NULL
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_regla_versiones n WHERE n.regla=v.regla AND n.version=v.version
    AND n.estado='PUBLICADA' AND n.vigente_hasta IS NULL AND n.ficha#>>'{aplicabilidad,binding_state}'='BOUND'
    AND plataforma.nucleo_hash_paquete_v1(n.regla,n.version)=digest0)
 OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_juicios j WHERE j.regla=v.regla AND j.version=v.version
    AND j.hash_evaluado=digest0 AND j.veredicto='PASS')
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED';END IF;
 -- Never replace the source declaration: exclusions bind its exact digest.
 -- Publish a separate operational successor only after all competent
 -- judgments, and retain the actual per-occurrence PEP/ledger checks.
 IF EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.operation_code=c.operation_code AND e.status='IN_PROGRESS')
 OR jsonb_array_length(c.allowed#>'{sandbox_construction,targets}') IS DISTINCT FROM 1
 OR c.allowed#>>'{sandbox_construction,targets,0,schema}' IS DISTINCT FROM 'public'
 OR c.allowed#>>'{sandbox_construction,targets,0,relation}' IS DISTINCT FROM 'lf_sandbox_runs'
 OR c.allowed#>>'{sandbox_construction,targets,0,invoker_ref}' IS DISTINCT FROM 'private.lf_sandbox_run_record_v2(text,jsonb,jsonb)'
 OR (SELECT count(*) FROM jsonb_object_keys(c.allowed#>'{sandbox_construction,targets,0,actions}'))<>1
 OR c.allowed#>>'{sandbox_construction,targets,0,actions,REGISTER_RUN,mutation_kind}' IS DISTINCT FROM 'INSERT_NEW'
 OR c.allowed#>'{sandbox_construction,targets,0,actions,REGISTER_RUN,max_rows}' IS DISTINCT FROM '1'::jsonb
 OR c.allowed#>'{sandbox_construction,targets,0,actions,REGISTER_RUN,row_constraint,fixed_equals,production_blocked}' IS DISTINCT FROM 'true'::jsonb
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL='D04 operational successor scope unresolved';END IF;
 -- Actual release authority remains the admitted migration execution.
 SELECT e.execution_id INTO STRICT release_actor0 FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_code ~ '^[0-9]{14}_lf_harness_d04_sandbox_effect_authority_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(release_actor0)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'NORMATIVE_DECLARATION_TRAIN_AUTHORITY_REQUIRED';END IF;
 release_code0:=c.contract_code||'-ACTIVE';
 release_allowed0:=(c.allowed-'authority_ceiling')||jsonb_build_object('runtime_effect_enabled',true);
 release_decl0:=jsonb_build_object('operation_code',c.operation_code,'contract_code',release_code0,
  'contract_path',c.contract_path,'allowed',release_allowed0,'blocked',c.blocked,
  'required_before_write',c.required_before_write,'required_after_write',c.required_after_write);
 release_sha0:=private.lf_sha256_jsonb_v1(release_decl0);
 INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,contract_sha,allowed,blocked,
  required_before_write,required_after_write,status,created_by_execution_id)
 VALUES(c.operation_code,release_code0,c.contract_path,release_sha0,release_allowed0,c.blocked,
  c.required_before_write,c.required_after_write,'ACTIVE_ENFORCEMENT',release_actor0)
 ON CONFLICT(operation_code,contract_code) DO NOTHING;
 IF (SELECT count(*) FROM public.lf_operation_contracts x WHERE x.operation_code=c.operation_code
   AND x.status='ACTIVE_ENFORCEMENT' AND x.allowed->>'effect_class'='SANDBOX_SCOPED_WRITE')<>1
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_contracts x WHERE x.operation_code=c.operation_code
  AND x.contract_code=release_code0 AND x.contract_sha=release_sha0 AND x.allowed=release_allowed0
  AND x.status='ACTIVE_ENFORCEMENT' AND x.allowed->'production_allowed'='false'::jsonb)
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_contracts x WHERE x.operation_code=c.operation_code
  AND x.contract_code=c.contract_code AND x.contract_sha=c.contract_sha AND x.status='CANDIDATO_READ_ONLY')
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL='D04 operational successor readback drift';END IF;
 RAISE NOTICE 'D04_RELEASE_CONTRACT_READY exact_judgments=% active_contracts=1 occurrence_effect_authority=false',judged_rules0+1;
END $d04_release$;

COMMIT;
