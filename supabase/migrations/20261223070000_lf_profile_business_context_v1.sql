-- Every sealed read-only profile receives the business knowledge that already exists, and an
-- unregistered subject becomes a subject to define instead of a block.
-- Corrects the root cause of EXEC-PROFILE-GATE2-4A89E9F97FDB5506D726A40B at context_admission.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';

DO $preflight$
BEGIN
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
      WHERE oid='private.lf_profile_stage_channel_context_v1(text,jsonb,jsonb,text)'::regprocedure)
     IS DISTINCT FROM 'edfa945f4477d9ab7a6de7d858bd2071efbae840ecad6fc46cabeca24859eb37'
  THEN RAISE EXCEPTION 'PROFILE_BUSINESS_CONTEXT_PRESTATE_DRIFT'
    USING HINT='Rebuild this migration on the published stage context function.'; END IF;
END $preflight$;

-- One row per business source. Adding a business or a source is one more branch here;
-- no consumer, profile or channel changes. Only counts and names are read, never contents.
CREATE VIEW private.lf_business_nodes_v1 AS
  SELECT 'SALY'::text AS business,'saly.nucleo_nodos'::text AS source,codigo AS code,padre AS parent,nivel AS level,nota AS name
    FROM saly.nucleo_nodos
  UNION ALL
  SELECT 'LF','lf_ops.nucleo_nodos',codigo,padre,nivel,nota FROM lf_ops.nucleo_nodos;
CREATE VIEW private.lf_business_inventory_v1 AS
  SELECT 'SALY'::text AS business,'saly.nucleo_reglas'::text AS source,estado::text AS state FROM saly.nucleo_reglas
  UNION ALL SELECT 'SALY','saly.reglas',estado::text FROM saly.reglas WHERE vigente
  UNION ALL SELECT 'SALY','saly.decisiones',estado::text FROM saly.decisiones WHERE vigente
  UNION ALL SELECT 'SALY','saly.documentos',tipo::text FROM saly.documentos
  UNION ALL SELECT 'SALY','saly.evidencias',estado::text FROM saly.evidencias
  UNION ALL SELECT 'LF','lf_ops.nucleo_reglas',estado::text FROM lf_ops.nucleo_reglas
  UNION ALL SELECT 'LF','lf_ops.pantallas',estado::text FROM lf_ops.pantallas WHERE activa;
REVOKE ALL ON private.lf_business_nodes_v1,private.lf_business_inventory_v1 FROM PUBLIC;

CREATE FUNCTION private.lf_business_discovery_context_v1(p_execution_id text,p_handoff jsonb)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog','public','private'
AS $knowledge$
DECLARE
  v_business text:=p_handoff->>'business';
  v_kind text:=upper(coalesce(p_handoff#>>'{scope,target_type}',''));
  v_words text[];
  v_modules jsonb;
  v_inventory jsonb;
  v_related jsonb;
  v_deliverables jsonb;
  v_deliverables_total bigint;
  v_sources jsonb;
  v_objective text;
BEGIN
  IF NOT EXISTS(SELECT FROM public.lf_router_business_catalog_v1 WHERE business_code=v_business AND status='ENABLED')
     OR NOT EXISTS(SELECT FROM private.lf_business_nodes_v1 WHERE business=v_business)
  THEN RETURN jsonb_build_object('status','NOT_AVAILABLE','business',v_business,
    'action','Register the business and its knowledge sources before asking for a subject to define.'); END IF;

  SELECT p.objetivo INTO v_objective FROM saly.proyecto p
    WHERE split_part(p.codigo,'-',1)=v_business AND p.estado='ACTIVO' ORDER BY p.codigo LIMIT 1;
  SELECT jsonb_object_agg(parent,codes) INTO v_modules FROM (
    SELECT parent,jsonb_agg(code ORDER BY code) AS codes FROM private.lf_business_nodes_v1
    WHERE business=v_business AND level='MODULO' GROUP BY parent) m;
  SELECT jsonb_object_agg(source,states) INTO v_inventory FROM (
    SELECT source,jsonb_object_agg(state,n) AS states FROM (
      SELECT source,coalesce(state,'SIN_ESTADO') AS state,count(*) AS n FROM private.lf_business_inventory_v1
      WHERE business=v_business GROUP BY 1,2) c GROUP BY source) i;

  -- Whole-word coincidences are leads for the profile. They never identify the subject.
  v_words:=regexp_split_to_array(upper(translate(
    coalesce(p_handoff#>>'{scope,target_hint}','')||' '||coalesce(p_handoff->>'literal_request',''),
    'áéíóúÁÉÍÓÚ','aeiouAEIOU')),'[^A-Z0-9]+');
  SELECT jsonb_agg(code ORDER BY hits DESC,code) INTO v_related FROM (
    SELECT n.code,count(*) AS hits FROM private.lf_business_nodes_v1 n
    CROSS JOIN LATERAL regexp_split_to_table(n.code,'[^A-Z0-9]+') w(word)
    WHERE n.business=v_business AND length(w.word)>=5 AND w.word=ANY(v_words)
    GROUP BY n.code ORDER BY count(*) DESC,n.code LIMIT 8) r;

  -- Latest reviewed deliverable of each profile about each subject of the business. Those of the
  -- same kind and closest to the request go first, so that joining several subjects finds the
  -- work already done on each one, with identity and version instead of a retold summary.
  SELECT jsonb_agg(jsonb_build_object('profile',profile,'execution_id',execution_id,
      'kind',kind,'about',left(hint,100),'output_sha256',output_sha)
      ORDER BY same_kind DESC,hits DESC,closed_at DESC,execution_id),max(total)
    INTO v_deliverables,v_deliverables_total
  FROM (SELECT latest.*,count(*) OVER () AS total,coalesce(kind=v_kind,false) AS same_kind,
      (SELECT count(DISTINCT w.word) FROM regexp_split_to_table(
         upper(translate(hint,'áéíóúÁÉÍÓÚ','aeiouAEIOU')),'[^A-Z0-9]+') w(word)
       WHERE length(w.word)>=5 AND w.word=ANY(v_words)) AS hits
    FROM (
    SELECT DISTINCT ON (e.target_code,e.manifest#>>'{router_profile_handoff,scope,target_hint}')
      e.target_code AS profile,e.execution_id,
      upper(e.manifest#>>'{router_profile_handoff,scope,target_type}') AS kind,
      e.manifest#>>'{router_profile_handoff,scope,target_hint}' AS hint,
      o.evidence_payload->>'raw_output_sha256' AS output_sha,e.updated_at AS closed_at
    FROM public.lf_operation_execution e
    JOIN public.lf_operation_execution_steps o ON o.execution_id=e.execution_id AND o.step_id='execute_profile'
    JOIN public.lf_operation_execution_steps j ON j.execution_id=e.execution_id AND j.step_id='semantic_judge'
    WHERE e.operation_code='EJECUCION_PERFIL_LF' AND e.status='COMPLETED' AND e.execution_id<>p_execution_id
      AND e.manifest#>>'{router_profile_handoff,business}'=v_business
      AND private.lf_step_is_clean_v1(e.operation_code,j.step_id,j.status)
      AND o.evidence_payload->>'raw_output_sha256' IS NOT NULL
    ORDER BY e.target_code,e.manifest#>>'{router_profile_handoff,scope,target_hint}',e.updated_at DESC) latest
    ORDER BY same_kind DESC,hits DESC,closed_at DESC,execution_id LIMIT 8) d;

  SELECT jsonb_agg(ref ORDER BY ref) INTO v_sources FROM (
    SELECT DISTINCT x.entry->>'subject_ref' AS ref
    FROM public.lf_capability_current c
    JOIN public.lf_capability_version_registry v ON v.capability_code=c.capability_code AND v.version=c.version
      AND v.manifest_sha256=c.manifest_sha256
    CROSS JOIN LATERAL jsonb_array_elements(CASE
      WHEN jsonb_typeof(v.manifest#>'{contract,context_material,payload,entries}')='array'
      THEN v.manifest#>'{contract,context_material,payload,entries}' ELSE '[]'::jsonb END) x(entry)
    WHERE x.entry->>'business'=v_business ORDER BY 1 LIMIT 5) s;

  RETURN jsonb_strip_nulls(jsonb_build_object(
    'schema_version','LF_BUSINESS_DISCOVERY_CONTEXT_V1','status','READY','business',v_business,
    'objective',v_objective,'modules',v_modules,'inventory',v_inventory,'related',v_related,
    'deliverables',v_deliverables,'deliverables_total',v_deliverables_total,'qualified_sources',v_sources,
    'refs',jsonb_build_object('inventory','supabase://{source}/{codigo}',
      'deliverable','supabase://public.lf_operation_execution_steps/{execution_id}/execute_profile',
      'more_deliverables','supabase://public.lf_operation_execution?operation_code=EJECUCION_PERFIL_LF&status=COMPLETED'),
    'contract',jsonb_build_object(
      'CONSTRUIR','El objeto puede no existir: proponerlo con el propósito y el conocimiento del negocio.',
      'REVISAR_MODIFICAR_VALIDAR','Exige el objeto o entregable vigente. Si falta, pedirlo; no reconstruirlo de memoria.',
      'INTEGRAR','Exige identidad y versión de cada parte. Conservar las diferencias entre inventarios.',
      'CLASIFICAR',jsonb_build_array('HECHO','PROPUESTA','HIPOTESIS','DECISION_PENDIENTE'),
      'DETENER','Solo si falta un dato que cambia el significado del negocio, el dinero, la elegibilidad o los permisos.'),
    'canonical_read_only',true,'effect_authority',false));
END
$knowledge$;
REVOKE ALL ON FUNCTION private.lf_business_discovery_context_v1(text,jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION private.lf_profile_stage_channel_context_v1(p_execution_id text, p_base_context jsonb, p_handoff jsonb, p_step_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'extensions', 'saly'
AS $function$
DECLARE
  v_valid jsonb;
  v_discovery jsonb;
  v_query jsonb;
  v_mode text;
  v_late boolean:=false;
  v_bind jsonb;
  v_match jsonb;
  v_invalid bigint;
  v_kind text:=upper(coalesce(p_handoff#>>'{scope,target_type}',''));
  v_match_count bigint;
  v_node jsonb;
  v_count bigint;
  v_rules_digest text;
  v_module boolean:=upper(p_handoff#>>'{scope,target_type}')='MODULE';
  v_piece boolean:=upper(p_handoff#>>'{scope,target_type}')='PIEZA_PUBLICITARIA';
  v_sealed boolean;
  v_parts text[];
  v_missing text[];
  v_sources jsonb;
  v_order text;
  a record;
  v_pc jsonb;
  v_capsule jsonb;
  v_bytes bigint;
  v_tokens bigint;
  v_soft bigint;
  v_hard bigint;
  v_status text;
  v_event_id bigint;
  v_budget_event_id bigint;
  v_digest text;
  v_stage_receipt jsonb;
  v_stage_capsule jsonb;
  v_passthrough jsonb;
  v_knowledge jsonb;
  v_general boolean:=false;
  v_new_subject boolean:=false;
BEGIN
  IF p_step_id IS DISTINCT FROM 'context_admission' THEN
    -- Later trusted stage consumers must use the current cursor, not a guessed step.
    -- The initial clean receipt is the authority for the cumulative context budget.
    PERFORM 1 FROM public.lf_operation_execution e
      WHERE e.execution_id=p_execution_id AND e.status='IN_PROGRESS'
        AND e.operation_code='EJECUCION_PERFIL_LF'
        AND e.manifest->'router_profile_handoff'=p_handoff
        AND e.manifest @> '{"no_write":true,"read_only":true,"governed_repair_write":false}'::jsonb
        AND (e.lease_owner IS NULL OR e.lease_expires_at<=now()) FOR NO KEY UPDATE;
    IF NOT FOUND OR p_step_id IS NULL
       OR private.lf_execution_cursor_v1(p_execution_id)->>'next_step' IS DISTINCT FROM p_step_id
       OR NOT EXISTS (SELECT FROM public.lf_operation_execution_steps st
          WHERE st.execution_id=p_execution_id AND st.step_id='input_validate'
            AND private.lf_step_is_clean_v1('EJECUCION_PERFIL_LF',st.step_id,st.status))
    THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_ACTIVE_STAGE_OR_SCOPE','server_validated',false,
      'action','Recover the current required stage, clean scope and execution fence.'); END IF;
    SELECT st.evidence_payload,ev.payload->'context_receipt'
      INTO v_stage_receipt,v_stage_capsule
      FROM public.lf_operation_execution_steps st JOIN public.lf_eventos ev
        ON ev.id::text=st.evidence_payload->>'context_event_id'
       AND ev.created_by_execution_id=st.execution_id
       AND ev.payload->>'execution_id'=st.execution_id
      WHERE st.execution_id=p_execution_id AND st.step_id='context_admission'
        AND private.lf_step_is_clean_v1('EJECUCION_PERFIL_LF',st.step_id,st.status)
        AND st.evidence_payload->>'context_receipt_ref'='supabase://public.lf_eventos/'||ev.id::text||'#context_receipt'
        AND st.evidence_payload->>'context_receipt_digest'='sha256:'||encode(extensions.digest(convert_to((ev.payload->'context_receipt')::text,'UTF8'),'sha256'),'hex');
    IF NOT FOUND OR jsonb_typeof(v_stage_capsule) IS DISTINCT FROM 'object'
       OR v_stage_receipt->>'soft_limit_tokens' !~ '^[0-9]+$'
       OR v_stage_receipt->>'hard_limit_tokens' !~ '^[0-9]+$'
       OR v_stage_receipt->>'soft_limit_tokens' IS NULL OR v_stage_receipt->>'hard_limit_tokens' IS NULL
       OR (v_stage_receipt->>'soft_limit_tokens')::bigint>(v_stage_receipt->>'hard_limit_tokens')::bigint
    THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_STAGE_CONTEXT_RECEIPT_INVALID','server_validated',false,
      'action','Recover the same execution canonical context receipt and budget.'); END IF;
    -- Use the stored capsule, never caller-provided material or a larger budget.
    p_base_context:=v_stage_receipt||jsonb_build_object('context_capsule',v_stage_capsule);
  END IF;
  IF p_step_id='context_admission' AND (p_handoff->>'channel' IS DISTINCT FROM 'PRODUCTO'
     OR (p_handoff->>'business'='LF' AND v_kind='PANTALLA')) THEN
    v_passthrough:=public.lf_profile_execution_channel_context_lf_v1(p_execution_id,p_base_context,p_handoff);
    IF p_handoff->>'channel' IS DISTINCT FROM 'PRODUCTO' THEN
      -- These channels were admitted without any business knowledge. Never block them here:
      -- whatever cannot be added below returns this same admission unchanged.
      IF v_passthrough->>'status' IS DISTINCT FROM 'READY' THEN RETURN v_passthrough; END IF;
    ELSIF v_passthrough->>'status'='READY' OR NOT EXISTS (
      -- Step 40 already decides that a screen is not registered yet (NO_MATCH) and lets the
      -- analysis continue. Only that recorded decision opens the path for a new screen.
      SELECT FROM public.lf_operation_execution_steps st
      WHERE st.execution_id=p_execution_id AND st.step_id='input_validate'
        AND private.lf_step_is_clean_v1('EJECUCION_PERFIL_LF',st.step_id,st.status)
        AND st.evidence_payload#>>'{resolved_scope,resolution_status}'='NO_MATCH')
    THEN RETURN v_passthrough;
    ELSE v_new_subject:=true;
    END IF;
    v_general:=true;
  END IF;

  v_valid:=public.lf_router_profile_execution_handoff_validate_v1(
    p_handoff,p_handoff->>'literal_request',p_handoff->>'profile_code');
  IF (coalesce((v_valid->>'valid')::boolean,false) IS NOT TRUE
      AND NOT private.lf_existing_profile_read_v1(p_execution_id,p_handoff,v_valid)) THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_CHANNEL_CONTEXT_HANDOFF_INVALID',
      'handoff_validation',v_valid,'server_validated',false);
  END IF;

  -- Shared by the sealed read-only scopes: no effect authority and the exact active execution.
  v_sealed:=p_handoff->'effect_authority' IS NOT DISTINCT FROM 'false'::jsonb
    AND p_handoff#>'{semantic_request,router_action_binding,channel_effect_authority}' IS NOT DISTINCT FROM 'false'::jsonb
    AND EXISTS(SELECT FROM public.lf_operation_execution e
      WHERE e.execution_id=p_execution_id AND e.operation_code='EJECUCION_PERFIL_LF'
       AND e.status='IN_PROGRESS' AND e.manifest->'router_profile_handoff'=p_handoff
       AND e.manifest @> '{"no_write":true,"read_only":true,"governed_repair_write":false}'::jsonb);

  -- Business knowledge travels with the first admission of every sealed read-only profile,
  -- whatever its channel. Later stages reuse the stored capsule instead of reading again.
  IF v_sealed IS TRUE AND p_step_id='context_admission' THEN
    v_knowledge:=private.lf_business_discovery_context_v1(p_execution_id,p_handoff);
    IF v_knowledge->>'status' IS DISTINCT FROM 'READY' THEN v_knowledge:=NULL; END IF;
  END IF;
  IF v_general AND v_knowledge IS NULL THEN RETURN v_passthrough; END IF;

  -- Resolve PINNED first; otherwise discover a qualified CURRENT material for first use.
  -- The returned material is the authoritative published snapshot, not a claim of live external readback.
  -- Never execute provider-supplied SQL or accept identifiers from caller-provided evidence.
  IF v_sealed IS TRUE AND NOT v_general THEN
    v_query:=jsonb_build_object(
      'schema_version','LF_CAPABILITY_INTERFACE_QUERY_V1','mode','PINNED',
      'execution_id',p_execution_id,'need',jsonb_build_object(
        'purpose_code','HYDRATE_PROFILE_CONTEXT','material_type','CONTEXT_SOURCE',
        'compatibility',jsonb_build_object('schema_code','LF_PROFILE_CONTEXT_SOURCE_V1',
          'schema_sha256','f47adb96ac46202894c6d522eb4ad9927d4150ad18f9cbf33396bc7c69181940','payload_member','payload')));
    -- Serialize a first-use admission on the execution row, also used by the runtime fence.
    PERFORM 1 FROM public.lf_operation_execution e WHERE e.execution_id=p_execution_id AND e.status='IN_PROGRESS' FOR NO KEY UPDATE;
    IF NOT FOUND THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED','action','Recover active execution.','server_validated',false); END IF;
    FOR v_mode IN SELECT unnest(ARRAY['PINNED','CURRENT']) LOOP
    v_query:=jsonb_set(v_query,'{mode}',to_jsonb(v_mode));
    v_discovery:=private.lf_capability_interface_discovery_v1(v_query);
    IF v_discovery->>'state'='PRESENT' THEN
      IF v_discovery#>>'{context,execution_id}' IS DISTINCT FROM p_execution_id
         OR v_discovery#>>'{context,mode}' IS DISTINCT FROM v_mode
         OR v_discovery#>>'{context,consumer_scope}' IS DISTINCT FROM 'OPERATION/EJECUCION_PERFIL_LF' THEN
        RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED',
          'action','Recover exact capability binding and discovery readback.','server_validated',false);
      END IF;
      -- Match only an explicit, qualified catalog entry. Validate entire offered payload before use.
      WITH offered AS (
        SELECT r.value AS rec,r.value#>'{material_projection,payload}' AS material
        FROM jsonb_array_elements(v_discovery->'records') r(value)
      ), checked AS (
        SELECT o.*, CASE WHEN jsonb_typeof(o.material)='object'
            AND o.material->>'schema_version'='LF_PROFILE_CONTEXT_SOURCE_V1'
            AND jsonb_typeof(o.material->'entries')='array'
          THEN jsonb_array_length(o.material->'entries') BETWEEN 1 AND 64
            AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(o.material->'entries') j(value)
              WHERE (jsonb_typeof(j.value)='object'
                AND jsonb_typeof(j.value->'business')='string' AND nullif(j.value->>'business','') IS NOT NULL
                AND jsonb_typeof(j.value->'target_type')='string' AND nullif(j.value->>'target_type','') IS NOT NULL
                AND jsonb_typeof(j.value->'target_hint')='string' AND nullif(j.value->>'target_hint','') IS NOT NULL
                AND jsonb_typeof(j.value->'subject_ref')='string' AND nullif(j.value->>'subject_ref','') IS NOT NULL
                AND j.value->>'scope_mode' IN ('OBJECT','COLLECTION','DISCOVERY')
                AND jsonb_typeof(j.value->'context')='object') IS NOT TRUE)
          ELSE false END AS valid
        FROM offered o
      ), matches AS (
        SELECT o.rec,j.value AS entry FROM checked o
        CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN o.valid THEN o.material->'entries' ELSE '[]'::jsonb END) j(value)
        WHERE j.value->>'business'=p_handoff->>'business'
          AND j.value->>'target_type'=v_kind
          AND j.value->>'target_hint'=p_handoff#>>'{scope,target_hint}'
      )
      SELECT (SELECT count(*) FROM checked WHERE valid IS NOT TRUE),count(*),
        min(jsonb_build_object('record',rec,'entry',entry)::text)::jsonb
        INTO v_invalid,v_match_count,v_match FROM matches;
      IF v_invalid<>0 OR v_match_count>1 THEN
        RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED',
          'server_validated',false,'invalid_sources',v_invalid,'exact_matches',v_match_count,
          'action','Reconcile malformed or ambiguous qualified context material; never choose a provider by approximation.');
      END IF;
      IF v_match_count=1 THEN
        v_late:=v_mode='CURRENT';
        v_pc:=jsonb_build_object('schema_version','LF_PROFILE_CONTEXT_SOURCE_V1','status','RESOLVED',
          'business',p_handoff->>'business','target_type',v_kind,'subject_ref',v_match#>>'{entry,subject_ref}',
          'scope_mode',v_match#>>'{entry,scope_mode}','source',v_match#>>'{record,material_projection,source,ref}',
          'resolution_method','PINNED_QUALIFIED_CONTEXT_MATERIAL',
          'capability_code',v_match#>>'{record,capability_code}','version',v_match#>>'{record,version}',
          'manifest_sha256',v_match#>>'{record,manifest_sha256}',
          'material_sha256',v_match#>>'{record,material_projection,material_jsonb_sha256}',
          'source_provenance',v_match#>'{record,material_projection,source}',
          'context',v_match#>'{entry,context}','canonical_read_only',true,
          'effect_authority',false,'downstream_execution_allowed',false);
        EXIT;
      END IF;
    ELSIF v_discovery->>'code' IS DISTINCT FROM 'INTERFACE_EVIDENCE_MISSING' THEN
      RETURN jsonb_build_object('status','BLOCKED','server_validated',false,
        'blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED',
        'discovery_code',v_discovery->>'code',
        'action','Recover qualified exact pinned source readback before retrying.');
    END IF;
    END LOOP;
  END IF;
  IF v_pc IS NULL AND p_step_id IS DISTINCT FROM 'context_admission' THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_STAGE_CONTEXT_SOURCE_NOT_RESOLVED',
      'server_validated',false,'action','Recover an exact qualified context source for the current stage; do not replay an earlier stage.');
  END IF;
  -- An unregistered subject is not missing information. It is admitted as a subject to define,
  -- unless the request points to one specific instance or source, whose absence does block.
  IF v_pc IS NULL AND NOT v_general AND v_knowledge IS NOT NULL
     AND nullif(btrim(p_handoff#>>'{scope,target_hint}'),'') IS NOT NULL
     AND v_kind NOT IN ('','MODULE','DOCUMENT','DOC','FUENTE','EXECUTION','PEDIDO_GRAFICO','PIEZA_PUBLICITARIA') THEN
    v_new_subject:=true;
  END IF;
  IF v_pc IS NULL AND NOT v_general AND NOT v_new_subject THEN
  -- Never treat an unsupported subject or another business as an LF screen.
  IF (p_handoff->>'business' IN ('LF','SALY') AND v_module) IS NOT TRUE
     AND (p_handoff->>'business'='SALY' AND v_kind IN ('PEDIDO_GRAFICO','PIEZA_PUBLICITARIA')) IS NOT TRUE THEN
    RETURN jsonb_build_object('status','BLOCKED','server_validated',false,
      'blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED',
      'product_context_summary',jsonb_build_object(
        'status','TYPED_SOURCE_BINDING_REQUIRED','business',p_handoff->>'business',
        'target_type_hint',v_kind,'downstream_execution_allowed',false),
      'action','Resolve the exact source under the sealed business and source authority; do not substitute a screen or change the handoff.');
  END IF;

  IF v_piece THEN
    IF NOT v_sealed THEN
      RETURN jsonb_build_object('status','BLOCKED','server_validated',false,
        'blocking_code','BLOCK_SALY_AD_PIECE_SCOPE','action','Recover the sealed read-only advertising piece scope.');
    END IF;
    v_pc:=private.lf_saly_ad_piece_context_v1(p_handoff#>>'{scope,target_hint}');
    IF v_pc->>'status' IS DISTINCT FROM 'RESOLVED' THEN RETURN v_pc; END IF;
  ELSIF v_module THEN
    -- Read the sealed source set, never infer an LF screen from a SALY module.
    v_parts:=regexp_match(p_handoff#>>'{scope,target_hint}',
      '^([^,]+),[[:space:]]*fuentes[[:space:]]+([A-Z0-9_]+(/[A-Z0-9_]+)*)$');
    IF NOT v_sealed THEN
      RETURN jsonb_build_object('status','BLOCKED','server_validated',false,
        'blocking_code','BLOCK_SALY_MODULE_SCOPE','action','Recover the exact sealed read-only module scope.');
    END IF;
    IF p_handoff->>'business'='SALY' AND v_parts IS NOT NULL
       AND nullif(btrim(v_parts[1]),'') IS NOT NULL THEN
    WITH requested AS (
      SELECT unnest(string_to_array(v_parts[2],'/')) AS family
    ), inventory AS (
      SELECT f.family,r.codigo,r.estado,v.version,v.hash
      FROM requested f
      LEFT JOIN saly.nucleo_reglas r ON split_part(r.codigo,'-',1)='SALY'
        AND split_part(r.codigo,'-',2)=f.family AND r.estado='CANDIDATA'
      LEFT JOIN saly.nucleo_regla_versiones v ON v.regla=r.codigo AND v.estado=r.estado
        AND v.vigente_hasta IS NULL
    ), grouped AS (
      SELECT family,count(*) n,
        count(*)=count(DISTINCT codigo) AND count(*)=count(version)
          AND count(*)=count(hash) AND bool_and(hash ~ '^[a-f0-9]{64}$') complete,
        encode(sha256(convert_to(jsonb_agg(jsonb_build_array(codigo,estado,version,hash)
          ORDER BY codigo)::text,'UTF8')),'hex') fingerprint
      FROM inventory GROUP BY family
    )
    SELECT jsonb_agg(jsonb_build_object('family',family,'count',n,'snapshot_sha256',fingerprint)
      ORDER BY family),array_agg(family ORDER BY family) FILTER (WHERE complete IS NOT TRUE)
    INTO v_sources,v_missing FROM grouped;
    IF v_sources IS NULL OR v_missing IS NOT NULL THEN
      RETURN jsonb_build_object('status','BLOCKED','server_validated',false,
        'blocking_code','BLOCK_SALY_MODULE_SOURCE_SET','families',v_missing,
        'action','Reconcile missing or duplicate candidate versions and hashes before retrying the same step.');
    END IF;
    v_pc:=jsonb_build_object('schema_version','SALY_MODULE_SOURCE_CONTEXT_V1',
      'status','RESOLVED','business','SALY','subject_ref',v_parts[1],
      'source','saly.nucleo_reglas + saly.nucleo_regla_versiones',
      'resolution_method','SEALED_MODULE_SOURCE_FAMILIES','source_sets',v_sources,
      'source_status','CANDIDATA','canonical_read_only',true,'effect_authority',false);
    ELSE
      -- Reuse the canonical Nucleo module/parent catalogue and effective-rule resolver.
      -- A unique full code or name is required. Do not use fuzzy substring matches.
      WITH module_catalog AS (
        SELECT 'SALY' AS business,'saly' AS ns,n.codigo,n.padre,n.nota,parent_node.nota AS parent_note
        FROM saly.nucleo_nodos n JOIN saly.nucleo_nodos parent_node ON parent_node.codigo=n.padre
        WHERE n.nivel='MODULO' AND p_handoff->>'business'='SALY'
        UNION ALL
        SELECT 'LF','lf_ops',n.codigo,n.padre,n.nota,parent_node.nota
        FROM lf_ops.nucleo_nodos n JOIN lf_ops.nucleo_nodos parent_node ON parent_node.codigo=n.padre
        WHERE n.nivel='MODULO' AND p_handoff->>'business'='LF'
      ), matches AS (
        SELECT * FROM module_catalog m
        WHERE upper(btrim(p_handoff#>>'{scope,target_hint}')) IN
          (upper(m.codigo),upper(replace(m.codigo,'_',' ')),
           upper(replace(m.codigo,'_',' ')||' '||m.business),upper(btrim(m.nota)),
           upper(m.padre||'/'||m.codigo))
      )
      SELECT count(*),min(to_jsonb(matches)::text)::jsonb INTO v_match_count,v_node FROM matches;
      IF v_match_count=0 AND v_parts IS NULL AND v_knowledge IS NOT NULL
         AND nullif(btrim(p_handoff#>>'{scope,target_hint}'),'') IS NOT NULL THEN
        v_new_subject:=true;
      ELSIF v_match_count IS DISTINCT FROM 1 THEN
        RETURN jsonb_build_object('status','BLOCKED','server_validated',false,
          'blocking_code',CASE WHEN p_handoff->>'business'='SALY' THEN 'BLOCK_SALY_MODULE_SCOPE'
                              ELSE 'BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED' END,
          'business',p_handoff->>'business','target_type','MODULE','exact_matches',v_match_count,
          'action','Recover an exact canonical module or governed subject binding; never choose a screen or change the sealed request.');
      END IF;
      IF NOT v_new_subject THEN
      IF v_node->>'ns'='saly' THEN
        SELECT count(*),encode(sha256(convert_to(coalesce(jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)::text),'[]'::jsonb)::text,'UTF8')),'hex')
          INTO v_count,v_rules_digest
        FROM saly.nucleo_reglas_efectivas_v1(v_node->>'codigo') r;
      ELSE
        SELECT count(*),encode(sha256(convert_to(coalesce(jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)::text),'[]'::jsonb)::text,'UTF8')),'hex')
          INTO v_count,v_rules_digest
        FROM lf_ops.nucleo_reglas_efectivas_v1(v_node->>'codigo') r;
      END IF;
      v_pc:=jsonb_build_object('schema_version','LF_PRODUCT_MODULE_CONTEXT_V1',
        'status','RESOLVED','business',v_node->>'business','subject_ref',v_node->>'codigo',
        'parent',v_node->>'padre','source',v_node->>'ns'||'.nucleo_nodos',
        'source_refs',jsonb_build_array('supabase://'||(v_node->>'ns')||'.nucleo_nodos/'||(v_node->>'codigo'),
          'supabase://'||(v_node->>'ns')||'.nucleo_nodos/'||(v_node->>'padre'),
          'supabase://'||(v_node->>'ns')||'.nucleo_reglas_efectivas_v1/'||(v_node->>'codigo')),
        'module_snapshot_sha256',encode(sha256(convert_to(v_node::text,'UTF8')),'hex'),
        'effective_rules_count',v_count,'effective_rules_snapshot_sha256',v_rules_digest,
        'resolution_method','EXACT_CANONICAL_MODULE','canonical_read_only',true,
        'effect_authority',false,'downstream_execution_allowed',false);
      END IF;
    END IF;
  ELSE
  v_order:=(regexp_match(p_handoff->>'literal_request',
     'pedido(?:\s+gr[aá]fico)?\s+(?:n[°ºo.]*\s*)?([0-9]{1,9})','i'))[1];
  SELECT x.order_id,x.item_id,x.layout INTO a
  FROM saly.creative_render_authorizations_v1 x
  WHERE v_order IS NOT NULL AND x.order_id=v_order::bigint;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_SALY_ORDER_CONTEXT_NOT_RESOLVED',
      'order_ref',v_order,'server_validated',false);
  END IF;

  v_pc:=jsonb_build_object(
    'schema_version','SALY_CREATIVE_ORDER_CONTEXT_V1','status','RESOLVED','business','SALY',
    'subject_ref','SALY-PEDIDO-'||a.order_id,'order_id',a.order_id,'item_id',a.item_id,
    'layout',a.layout,'source','saly.creative_render_authorizations_v1',
    'resolution_method','ORDER_NUMBER_IN_LITERAL_REQUEST','canonical_read_only',true);
  END IF;
  END IF; -- Preserve canonical legacy readers when no qualified material matches.
  IF v_new_subject THEN
    v_pc:=jsonb_build_object('schema_version','LF_PROFILE_SUBJECT_STATE_V1','status','NO_EXACT_MATCH',
      'business',p_handoff->>'business','target_type',v_kind,
      'target_hint',p_handoff#>>'{scope,target_hint}','source','business_context',
      'canonical_read_only',true,'effect_authority',false,'downstream_execution_allowed',false);
  END IF;
  v_capsule:=coalesce(p_base_context->'context_capsule','{}'::jsonb)
    ||CASE WHEN v_pc IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('channel_context',jsonb_build_object(
      'channel','PRODUCTO','screen_selection_receipt_sha256',null,
      'source',v_pc->>'source','product_context',v_pc)) END;

  IF p_step_id IS DISTINCT FROM 'context_admission' THEN
    v_capsule:=v_stage_capsule||jsonb_build_object('stage_context',jsonb_build_object(
      'step_id',p_step_id,'channel_context',jsonb_build_object('channel',p_handoff->>'channel','source',v_pc->>'source','source_context',v_pc)));
  END IF;
  v_soft:=coalesce((p_base_context->>'soft_limit_tokens')::bigint,1500);
  v_hard:=coalesce((p_base_context->>'hard_limit_tokens')::bigint,3000);
  IF v_knowledge IS NOT NULL THEN
    -- The budget is never widened: full knowledge, then references only, then none.
    IF ceil(octet_length((v_capsule||jsonb_build_object('business_context',v_knowledge))::text)/4.0)>v_hard THEN
      v_knowledge:=(v_knowledge-ARRAY['modules','related','deliverables','qualified_sources'])
        ||jsonb_build_object('projection','REFERENCES_ONLY_BY_BUDGET');
    END IF;
    IF ceil(octet_length((v_capsule||jsonb_build_object('business_context',v_knowledge))::text)/4.0)<=v_hard THEN
      v_capsule:=v_capsule||jsonb_build_object('business_context',v_knowledge);
    ELSIF v_general AND NOT v_new_subject THEN RETURN v_passthrough;
    ELSIF v_new_subject THEN
      RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_BUDGET_RED',
        'context_projection_schema',v_knowledge->>'schema_version','hard_limit_tokens',v_hard,'server_validated',false,
        'action','Reduce the base context. A subject to define cannot be admitted without its business knowledge.');
    END IF;
  END IF;
  v_bytes:=octet_length(v_capsule::text);
  v_tokens:=ceil(v_bytes/4.0)::bigint;
  v_status:=case when v_tokens>v_hard then 'RED' when v_tokens>v_soft then 'YELLOW' else 'GREEN' end;
  IF v_status='RED' THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_BUDGET_RED',
      'context_projection_schema',v_pc->>'schema_version','estimated_tokens',v_tokens,
      'hard_limit_tokens',v_hard,'server_validated',false);
  END IF;
  v_capsule:=jsonb_set(v_capsule,'{context_budget}',jsonb_build_object('estimated_tokens',v_tokens,
    'soft_limit_tokens',v_soft,'hard_limit_tokens',v_hard,'status',v_status),true);

  -- The candidate is not a binding until the same source has passed scope and budget.
  IF v_late THEN
    v_bind:=private.lf_profile_context_material_bind_v1(p_execution_id,p_step_id,p_handoff,
      v_query,v_match->'record');
    IF v_bind->>'ready' IS DISTINCT FROM 'true' THEN
      RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED',
        'binding',v_bind,'action','Recover current qualified source and active pending stage; do not change prior pins.','server_validated',false);
    END IF;
  END IF;

  INSERT INTO public.lf_eventos(evento_tipo,entidad_tipo,entidad_codigo,descripcion,severidad,payload,origen,
    created_by_execution_id)
  VALUES ('SESION_INICIO','ACTIVO','ACT-0001',
    'Channel-specific context hydration for governed profile execution.','INFO',
    jsonb_build_object('evidence_schema_version','operational-event/v2',
      'producer','lf_profile_execution_channel_context_v1',
      'purpose','Hydrate bounded channel-specific Product context for governed profile execution.',
      'occurred_at',clock_timestamp(),'execution_id',p_execution_id,'acceptance_declared',false,
      'channel',p_handoff->>'channel','context_stage_id',p_step_id,'base_context_receipt_ref',p_base_context->>'context_receipt_ref',
      'context_receipt',v_capsule),
    'DB_FUNCTION',p_execution_id)
  RETURNING id INTO v_event_id;

  INSERT INTO private.lf_context_budget_events_v2(execution_id,estimated_tokens,context_status,source,
    recommendation,evidence_event_id)
  VALUES (p_execution_id,v_tokens,v_status,'lf_profile_execution_channel_context_v1',
    case when v_status='YELLOW' then 'Prefer lazy reads for any additional Product detail.' else null end,
    v_event_id)
  RETURNING id INTO v_budget_event_id;

  v_digest:='sha256:'||encode(extensions.digest(convert_to(v_capsule::text,'UTF8'),'sha256'),'hex');
  RETURN p_base_context||jsonb_build_object(
    'status','READY','blocking_code',null,'server_validated',true,'channel',p_handoff->>'channel',
    'channel_context_mode','HYDRATED_BY_EXECUTION','context_event_id',v_event_id,
    'context_budget_event_id',v_budget_event_id,
    'context_receipt_ref','supabase://public.lf_eventos/'||v_event_id::text||'#context_receipt',
    'context_receipt_digest',v_digest,'context_budget_status',v_status,
    'context_capsule_estimated_tokens',v_tokens,'context_capsule_bytes',v_bytes,
    'context_capsule',v_capsule)||CASE WHEN p_step_id IS DISTINCT FROM 'context_admission' THEN jsonb_build_object('context_stage_id',p_step_id) ELSE '{}'::jsonb END;
END
$function$;

DO $readback$
BEGIN
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
      WHERE oid='private.lf_profile_stage_channel_context_v1(text,jsonb,jsonb,text)'::regprocedure)
     IS DISTINCT FROM '38eb7237127d730d4a9f8e792c9e338b427c6f63613a47e3de9c5ebc104039ba'
     OR (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
      WHERE oid='private.lf_business_discovery_context_v1(text,jsonb)'::regprocedure)
     IS DISTINCT FROM '893225cf010039d15cd6ced4f12746d71c70b92a9991ef7a7668b5f374e7f6e4'
  THEN RAISE EXCEPTION 'PROFILE_BUSINESS_CONTEXT_READBACK_MISMATCH'; END IF;
END $readback$;
COMMIT;
