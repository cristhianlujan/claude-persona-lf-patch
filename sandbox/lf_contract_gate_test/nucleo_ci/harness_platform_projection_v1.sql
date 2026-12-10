-- SANDBOX ONLY. Load in a disposable PostgreSQL session, never in production.
-- References only: the authoritative conditions and evaluation remain in plataforma.
CREATE OR REPLACE FUNCTION pg_temp.lf_harness_platform_projection_v1()
RETURNS jsonb LANGUAGE plpgsql STABLE
SET search_path TO pg_catalog
SET timezone TO 'UTC'
AS $projection$
DECLARE
  n record; r record; k text; a timestamptz := transaction_timestamp();
  rules jsonb := '{}'::jsonb; nodes jsonb := '{}'::jsonb;
  selected jsonb; capsule jsonb; parameters jsonb; facts jsonb; deps jsonb;
  p record; f record; cfg record; actual text; package_sha text;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM plataforma.nucleo_nodos WHERE codigo = 'GLOBAL') THEN
    RAISE EXCEPTION 'PLATFORM_ROOT_MISSING';
  END IF;
  FOR n IN SELECT codigo FROM plataforma.nucleo_nodos ORDER BY codigo LOOP
    selected := '[]'::jsonb;
    FOR r IN
      SELECT e.regla, e.version, e.nodo_origen, e.modo, e.conflicto,
             rr.estado AS rule_state, v.estado AS version_state, v.hash,
             v.publicada_desde, v.exigible_desde, v.vigente_hasta,
             v.autoridad, v.efecto, v.condicion
      FROM plataforma.nucleo_reglas_efectivas_v1(n.codigo,a) e
      JOIN plataforma.nucleo_reglas rr ON rr.codigo=e.regla
      LEFT JOIN plataforma.nucleo_regla_versiones v ON v.regla=e.regla AND v.version=e.version
      ORDER BY e.regla,e.version
    LOOP
      IF r.conflicto IS NOT NULL AND r.conflicto <> 'FIJA_IGNORA_ESPECIALIZACION' THEN
        RAISE EXCEPTION 'PLATFORM_SCOPE_CONFLICT node=% rule=%',n.codigo,r.regla;
      END IF;
      IF r.rule_state IS DISTINCT FROM 'VIGENTE' OR r.version_state IS DISTINCT FROM 'PUBLICADA'
         OR r.publicada_desde IS NULL OR r.publicada_desde>a
         OR (r.vigente_hasta IS NOT NULL AND r.vigente_hasta<=a)
         OR r.exigible_desde IS NULL OR r.hash IS NULL OR r.hash !~ '^[0-9a-f]{64}$' THEN
        RAISE EXCEPTION 'PLATFORM_SOURCE_NOT_PUBLISHED node=% rule=%',n.codigo,r.regla;
      END IF;
      k := r.regla || ':' || r.version::text;
      IF EXISTS (SELECT 1 FROM jsonb_array_elements(selected) s WHERE s->>'rule_ref'=k) THEN
        RAISE EXCEPTION 'PLATFORM_SCOPE_DUPLICATE node=% rule=%',n.codigo,r.regla;
      END IF;
      selected := selected || jsonb_build_array(jsonb_build_object(
        'rule_ref',k,'node_origin',r.nodo_origen,'mode',r.modo,'resolution_note',r.conflicto));
      IF rules ? k THEN CONTINUE; END IF;
      package_sha := plataforma.nucleo_hash_paquete_v1(r.regla,r.version);
      IF package_sha IS NULL OR package_sha !~ '^[0-9a-f]{64}$' THEN
        RAISE EXCEPTION 'PLATFORM_PACKAGE_HASH_MISSING rule=%',r.regla;
      END IF;
      parameters := '[]'::jsonb;
      FOR p IN SELECT DISTINCT x.ref #>> '{}' AS ref
        FROM jsonb_path_query(r.condicion,'$.**.param') x(ref) ORDER BY 1
      LOOP
        actual := plataforma.nucleo_param_valor_v1(p.ref);
        SELECT g.config_value,g.value_type,g.value_status,g.valid_from
          INTO cfg
          FROM plataforma.config_global g
          JOIN plataforma.nucleo_parametros b ON b.scope=g.scope AND b.config_key=g.config_key
          WHERE g.scope=split_part(p.ref,'.',1)
            AND g.config_key=substr(p.ref,length(split_part(p.ref,'.',1))+2)
            AND g.valid_from<=a
          ORDER BY g.valid_from DESC LIMIT 1;
        IF NOT FOUND OR actual IS NULL OR cfg.config_value IS DISTINCT FROM actual
          OR cfg.value_status IS DISTINCT FROM 'REAL' THEN
          RAISE EXCEPTION 'PLATFORM_PARAMETER_UNRESOLVED rule=% param=%',r.regla,p.ref;
        END IF;
        parameters := parameters || jsonb_build_array(jsonb_build_object(
          'ref',p.ref,'value',actual,'type',cfg.value_type,'valid_from',cfg.valid_from));
      END LOOP;
      facts := '[]'::jsonb;
      FOR f IN SELECT DISTINCT x.ref #>> '{}' AS ref,h.tipo_dato,h.tabla_ref,h.columna_ref
        FROM jsonb_path_query(r.condicion,'$.**.hecho') x(ref)
        LEFT JOIN plataforma.nucleo_hechos h ON h.codigo=x.ref #>> '{}' ORDER BY 1
      LOOP
        IF f.tipo_dato IS NULL THEN
          RAISE EXCEPTION 'PLATFORM_FACT_UNDECLARED rule=% fact=%',r.regla,f.ref;
        END IF;
        facts := facts || jsonb_build_array(jsonb_build_object('ref',f.ref,'type',f.tipo_dato,
          'table_ref',f.tabla_ref,'column_ref',f.columna_ref));
      END LOOP;
      SELECT coalesce(jsonb_agg(jsonb_build_object('target',x.destino,'type',x.tipo)
        ORDER BY x.destino,x.tipo),'[]'::jsonb) INTO deps
        FROM plataforma.nucleo_relaciones x WHERE x.origen=r.regla;
      capsule := jsonb_build_object('rule_code',r.regla,'rule_version',r.version,
        'version_sha',r.hash,'package_sha',package_sha,'authority',r.autoridad,
        'effect',r.efecto,'published_at',r.publicada_desde,
        'enforceable_at',r.exigible_desde,'valid_until',r.vigente_hasta,
        'source_ref','supabase://plataforma/nucleo_regla_versiones/'||r.regla||'/'||r.version,
        'parameters',parameters,'fact_refs',facts,'dependencies',deps);
      rules := rules || jsonb_build_object(k,capsule);
    END LOOP;
    nodes := nodes || jsonb_build_object(n.codigo,selected);
  END LOOP;
  -- Dependencies are preserved as references, not fabricated pass results.
  -- Event applicability and dependency enforcement belong to the next integration lot.
  RETURN jsonb_build_object('schema_version','LF_PLATFORM_NUCLEO_PROJECTION_V1',
    'source_instance','plataforma','nodes',nodes,'rules',rules);
END
$projection$;

-- Verify pin identity using the registry's exact SHA formula.
CREATE OR REPLACE FUNCTION pg_temp.lf_harness_platform_projection_sha_v1(p_payload jsonb)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path TO pg_catalog
AS $$ SELECT encode(sha256(convert_to(p_payload::text,'UTF8')),'hex') $$;

-- Candidate registry adapter; no execution, grants, or asset registration here.
-- Only use in a disposable database with an existing, governed technical descriptor.
CREATE OR REPLACE FUNCTION pg_temp.lf_harness_platform_project_registry_v1(
  p_policy_code text,p_execution_id text)
RETURNS jsonb LANGUAGE plpgsql
SET search_path TO pg_catalog
SET timezone TO 'UTC'
AS $registry$
DECLARE
  projection jsonb; payload jsonb; previous public.lf_policy_versions%rowtype;
  new_sha text; new_version text; t timestamptz:=transaction_timestamp();
BEGIN
  IF nullif(p_execution_id,'') IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.lf_activos a WHERE a.codigo_activo=p_policy_code AND a.archived_at IS NULL
      AND a.metadata->>'source_kind'='PLATFORM_NUCLEO_DERIVED_PROJECTION'
      AND a.metadata->>'projection_schema'='LF_PLATFORM_NUCLEO_PROJECTION_V1') THEN
    RAISE EXCEPTION 'PLATFORM_PROJECTION_BINDING_MISSING';
  END IF;
  -- Serialize publication of this technical projection, not the normative source.
  PERFORM pg_advisory_xact_lock(hashtextextended(p_policy_code,0));
  projection := pg_temp.lf_harness_platform_projection_v1();
  SELECT * INTO previous FROM public.lf_policy_versions
    WHERE policy_code=p_policy_code AND status='ACTIVE' FOR UPDATE;
  IF FOUND THEN
    IF previous.policy_sha IS DISTINCT FROM pg_temp.lf_harness_platform_projection_sha_v1(previous.policy_payload)
       OR previous.policy_payload->>'schema_version' IS DISTINCT FROM 'LF_PLATFORM_NUCLEO_POLICY_REF_V1'
       OR previous.source_ref IS DISTINCT FROM 'supabase://plataforma/nucleo_regla_versiones' THEN
      RAISE EXCEPTION 'PLATFORM_PROJECTION_PREVIOUS_INVALID';
    END IF;
    IF previous.policy_payload->'projection'=projection THEN
      RETURN jsonb_build_object('status','UNCHANGED','policy_code',p_policy_code,
        'policy_version',previous.policy_version,'policy_sha',previous.policy_sha);
    END IF;
    IF previous.effective_at>t THEN RAISE EXCEPTION 'PLATFORM_PROJECTION_TIME_INVALID'; END IF;
  ELSIF EXISTS (SELECT 1 FROM public.lf_policy_versions WHERE policy_code=p_policy_code) THEN
    RAISE EXCEPTION 'PLATFORM_PROJECTION_NO_ACTIVE_PREDECESSOR';
  END IF;
  payload := jsonb_build_object('schema_version','LF_PLATFORM_NUCLEO_POLICY_REF_V1',
    'projection',projection,'previous_policy_version',previous.policy_version);
  new_sha := pg_temp.lf_harness_platform_projection_sha_v1(payload);
  new_version := 'projection-'||new_sha;
  UPDATE public.lf_policy_versions SET status='SUPERSEDED',superseded_at=t,
    updated_by_execution_id=p_execution_id,updated_at=t
    WHERE policy_code=p_policy_code AND status='ACTIVE';
  INSERT INTO public.lf_policy_versions(policy_code,policy_version,policy_payload,policy_sha,status,
    effective_at,source_ref,created_by_execution_id,updated_by_execution_id)
    VALUES(p_policy_code,new_version,payload,new_sha,'ACTIVE',t,
    'supabase://plataforma/nucleo_regla_versiones',p_execution_id,p_execution_id);
  RETURN jsonb_build_object('status','PROJECTED','policy_code',p_policy_code,
    'policy_version',new_version,'policy_sha',new_sha);
END
$registry$;

-- Sandbox readback of the existing execution policy snapshot format.
-- No execution state mutation, no policy selection authority, no enforcement.
-- The operation binding and scope must be admitted by the production caller.
CREATE OR REPLACE FUNCTION pg_temp.lf_harness_platform_pin_read_v1(p_execution_id text,p_node text)
RETURNS jsonb LANGUAGE plpgsql STABLE
SET search_path TO pg_catalog
SET timezone TO 'UTC'
AS $pin$
DECLARE ex record; pin jsonb; v public.lf_policy_versions%rowtype;
  projection jsonb; current_projection jsonb; active_sha text; scope_refs jsonb;
BEGIN
  SELECT e.started_at,e.manifest INTO ex FROM public.lf_operation_execution e
   WHERE e.execution_id=p_execution_id;
  IF NOT FOUND THEN RETURN jsonb_build_object('status','BLOCKED','code','EXECUTION_NOT_FOUND'); END IF;
  pin:=ex.manifest#>'{operation_policy_snapshots,PLATFORM_NUCLEO}';
  IF jsonb_typeof(pin) IS DISTINCT FROM 'object'
     OR nullif(pin->>'policy_code','') IS NULL OR nullif(pin->>'policy_version','') IS NULL
     OR coalesce(pin->>'policy_sha','') !~ '^[0-9a-f]{64}$'
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PLATFORM_POLICY_PIN_MISSING'); END IF;
  SELECT * INTO v FROM public.lf_policy_versions x
   WHERE x.policy_code=pin->>'policy_code' AND x.policy_version=pin->>'policy_version'
     AND x.policy_sha=pin->>'policy_sha';
  IF NOT FOUND OR v.status NOT IN ('ACTIVE','SUPERSEDED','RETIRED')
     OR v.effective_at>ex.started_at OR (v.superseded_at IS NOT NULL AND v.superseded_at<=ex.started_at)
     OR v.policy_sha IS DISTINCT FROM pg_temp.lf_harness_platform_projection_sha_v1(v.policy_payload)
     OR v.policy_payload->>'schema_version' IS DISTINCT FROM 'LF_PLATFORM_NUCLEO_POLICY_REF_V1'
     OR v.source_ref IS DISTINCT FROM 'supabase://plataforma/nucleo_regla_versiones'
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PLATFORM_POLICY_PIN_INVALID'); END IF;
  projection:=v.policy_payload->'projection';
  IF projection->>'source_instance' IS DISTINCT FROM 'plataforma'
     OR jsonb_typeof(projection->'rules') IS DISTINCT FROM 'object'
     OR jsonb_typeof(projection->'nodes') IS DISTINCT FROM 'object'
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PLATFORM_PROJECTION_SHAPE_INVALID'); END IF;
  scope_refs:=projection->'nodes'->p_node;
  IF jsonb_typeof(scope_refs) IS DISTINCT FROM 'array' THEN
    RETURN jsonb_build_object('status','BLOCKED','code','PLATFORM_SCOPE_NOT_PINNED'); END IF;
  IF EXISTS (SELECT 1 FROM jsonb_array_elements(scope_refs) a
     WHERE nullif(a->>'rule_ref','') IS NULL OR NOT (projection->'rules' ? (a->>'rule_ref'))) THEN
    RETURN jsonb_build_object('status','BLOCKED','code','PLATFORM_SCOPE_REF_INVALID'); END IF;
  SELECT x.policy_sha INTO active_sha FROM public.lf_policy_versions x
    WHERE x.policy_code=v.policy_code AND x.status='ACTIVE';
  current_projection:=pg_temp.lf_harness_platform_projection_v1();
  RETURN jsonb_build_object(
    'status',CASE WHEN active_sha=v.policy_sha AND projection=current_projection
      THEN 'PIN_VALID_CURRENT' ELSE 'PIN_VALID_HISTORICAL_REVALIDATE' END,
    'execution_id',p_execution_id,'policy_code',v.policy_code,'policy_version',v.policy_version,
    'policy_sha',v.policy_sha,'source_instance','plataforma','node',p_node,
    'rule_refs',scope_refs,'effect_authority',false);
END
$pin$;

-- SANDBOX predicate bridge only. It does not decide applicability, trust facts,
-- issue admission, grant effects or claim a runtime consumption receipt.
-- A production caller must use an admitted event contract and source-bound facts.
CREATE OR REPLACE FUNCTION pg_temp.lf_harness_platform_predicate_v1(
  p_execution_id text,p_node text,p_rule_ref text,p_facts jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE
SET search_path TO pg_catalog
SET timezone TO 'UTC'
AS $predicate$
DECLARE pin jsonb; cap jsonb; rule_row record; f jsonb; fact_type text; val jsonb;
  decision jsonb; evidence jsonb;
BEGIN
  pin:=pg_temp.lf_harness_platform_pin_read_v1(p_execution_id,p_node);
  IF pin->>'status' IS DISTINCT FROM 'PIN_VALID_CURRENT' THEN
    RETURN jsonb_build_object('status','REFUSED','code',coalesce(pin->>'code','PLATFORM_PIN_REVALIDATION_REQUIRED'),
      'pin_status',pin->>'status','effect_authority',false);
  END IF;
  IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(pin->'rule_refs') x WHERE x->>'rule_ref'=p_rule_ref) THEN
    RETURN jsonb_build_object('status','REFUSED','code','PLATFORM_RULE_OUTSIDE_PINNED_SCOPE','effect_authority',false);
  END IF;
  SELECT policy_payload#>ARRAY['projection','rules',p_rule_ref] INTO cap
    FROM public.lf_policy_versions WHERE policy_code=pin->>'policy_code'
      AND policy_version=pin->>'policy_version' AND policy_sha=pin->>'policy_sha';
  IF jsonb_typeof(cap) IS DISTINCT FROM 'object' THEN
    RETURN jsonb_build_object('status','REFUSED','code','PLATFORM_RULE_REF_INVALID','effect_authority',false);
  END IF;
  SELECT v.condicion,v.efecto,v.hash,v.exigible_desde INTO rule_row
    FROM plataforma.nucleo_regla_versiones v
    JOIN plataforma.nucleo_reglas r ON r.codigo=v.regla
    WHERE v.regla=cap->>'rule_code' AND v.version=(cap->>'rule_version')::integer
      AND r.estado='VIGENTE' AND v.estado='PUBLICADA' AND v.publicada_desde<=transaction_timestamp()
      AND (v.vigente_hasta IS NULL OR v.vigente_hasta>transaction_timestamp());
  IF NOT FOUND OR rule_row.hash IS DISTINCT FROM cap->>'version_sha'
     OR rule_row.exigible_desde IS DISTINCT FROM (cap->>'enforceable_at')::timestamptz
     OR plataforma.nucleo_hash_paquete_v1(cap->>'rule_code',(cap->>'rule_version')::integer)
          IS DISTINCT FROM cap->>'package_sha'
  THEN RETURN jsonb_build_object('status','REFUSED','code','PLATFORM_RULE_SOURCE_DRIFT','effect_authority',false); END IF;
  evidence:=jsonb_build_object('execution_id',p_execution_id,'node',p_node,
    'policy_sha',pin->>'policy_sha','rule_ref',p_rule_ref,'version_sha',cap->>'version_sha',
    'package_sha',cap->>'package_sha','dependencies',cap->'dependencies','effect_authority',false);
  IF rule_row.exigible_desde>transaction_timestamp() THEN
    RETURN evidence||jsonb_build_object('status','PUBLISHED_NOT_DUE','predicate',null);
  END IF;
  IF jsonb_typeof(p_facts) IS DISTINCT FROM 'object' THEN
    RETURN evidence||jsonb_build_object('status','REFUSED','code','PLATFORM_FACTS_INVALID');
  END IF;
  FOR f IN SELECT value FROM jsonb_array_elements(cap->'fact_refs') LOOP
    IF NOT (p_facts ? (f->>'ref')) OR p_facts->(f->>'ref')='null'::jsonb THEN
      RETURN evidence||jsonb_build_object('status','REFUSED','code','PLATFORM_FACT_MISSING','fact_ref',f->>'ref');
    END IF;
    fact_type:=CASE f->>'type' WHEN 'text' THEN 'string' WHEN 'boolean' THEN 'boolean'
        WHEN 'numeric' THEN 'number' WHEN 'integer' THEN 'number' ELSE NULL END;
    val:=p_facts->(f->>'ref');
    IF fact_type IS NULL OR jsonb_typeof(val) IS DISTINCT FROM fact_type THEN
      RETURN evidence||jsonb_build_object('status','REFUSED','code','PLATFORM_FACT_TYPE_INVALID','fact_ref',f->>'ref');
    END IF;
  END LOOP;
  IF EXISTS (SELECT 1 FROM jsonb_object_keys(p_facts) k
      WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(cap->'fact_refs') x WHERE x->>'ref'=k)) THEN
    RETURN evidence||jsonb_build_object('status','REFUSED','code','PLATFORM_UNDECLARED_FACT');
  END IF;
  -- Pin validation re-resolves the live source and its parameter snapshot in the
  -- same transaction. The evaluator is the existing Núcleo, never duplicated.
  decision:=plataforma.nucleo_eval_v1(rule_row.condicion,p_facts);
  IF jsonb_typeof(decision) IS DISTINCT FROM 'boolean' THEN
    RETURN evidence||jsonb_build_object('status','REFUSED','code','PLATFORM_PREDICATE_NOT_BOOLEAN');
  END IF;
  RETURN evidence||jsonb_build_object('status','PREDICATE_OBSERVED','predicate',decision,
    'normative_effect',rule_row.efecto,'facts_sha',encode(sha256(convert_to(p_facts::text,'UTF8')),'hex'),
    'applicability_certified',false,'dependencies_certified',false,'fact_provenance_certified',false);
END
$predicate$;
