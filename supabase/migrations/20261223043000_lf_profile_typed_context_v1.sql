-- LF_PROFILE_CONTEXT_SOURCE_V1 schema (UTF-8 compact JSON, SHA256 f47adb96ac46202894c6d522eb4ad9927d4150ad18f9cbf33396bc7c69181940):
-- {"type":"object","required":["schema_version","entries"],"properties":{"schema_version":{"const":"LF_PROFILE_CONTEXT_SOURCE_V1"},"entries":{"type":"array","minItems":1,"maxItems":64,"items":{"type":"object","required":["business","target_type","target_hint","subject_ref","scope_mode","context"],"properties":{"business":{"type":"string","minLength":1},"target_type":{"type":"string","minLength":1},"target_hint":{"type":"string","minLength":1},"subject_ref":{"type":"string","minLength":1},"scope_mode":{"enum":["OBJECT","COLLECTION","DISCOVERY"]},"context":{"type":"object"}}}}}}
-- #6967 · typed Product context dispatch and canonical module lookup. Candidate only.
BEGIN;
SET LOCAL lock_timeout='3s';
DO $guard$
BEGIN
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
      WHERE oid='public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb)'::regprocedure)
      IS DISTINCT FROM 'b4f189ab90725f62e35fd54bdfc0f4adf3ada15d358f0db640264cd8f105d59d'
  THEN RAISE EXCEPTION 'PROFILE_CONTEXT_SOURCE_DRIFT' USING HINT='Recover exact current source and requalify candidate.'; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION public.lf_profile_execution_channel_context_v1(p_execution_id text, p_base_context jsonb, p_handoff jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'extensions', 'saly'
AS $function$
DECLARE
  v_valid jsonb;
  v_discovery jsonb;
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
BEGIN
  IF p_handoff->>'channel' IS DISTINCT FROM 'PRODUCTO'
     OR (p_handoff->>'business'='LF' AND v_kind='PANTALLA') THEN
    RETURN public.lf_profile_execution_channel_context_lf_v1(p_execution_id,p_base_context,p_handoff);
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

  -- Resolve qualified, execution-bound material through the EXISTING interface selector.
  -- The returned material is the authoritative published snapshot, not a claim of live external readback.
  -- Never execute provider-supplied SQL or accept identifiers from caller-provided evidence.
  IF v_sealed IS TRUE THEN
    v_discovery:=private.lf_capability_interface_discovery_v1(jsonb_build_object(
      'schema_version','LF_CAPABILITY_INTERFACE_QUERY_V1','mode','PINNED',
      'execution_id',p_execution_id,'need',jsonb_build_object(
        'purpose_code','HYDRATE_PROFILE_CONTEXT','material_type','CONTEXT_SOURCE',
        'compatibility',jsonb_build_object('schema_code','LF_PROFILE_CONTEXT_SOURCE_V1',
          'schema_sha256','f47adb96ac46202894c6d522eb4ad9927d4150ad18f9cbf33396bc7c69181940','payload_member','payload'))));
    IF v_discovery->>'state'='PRESENT' THEN
      IF v_discovery#>>'{context,execution_id}' IS DISTINCT FROM p_execution_id
         OR v_discovery#>>'{context,mode}' IS DISTINCT FROM 'PINNED'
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
      END IF;
    ELSIF v_discovery->>'code' IS DISTINCT FROM 'INTERFACE_EVIDENCE_MISSING' THEN
      RETURN jsonb_build_object('status','BLOCKED','server_validated',false,
        'blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED',
        'discovery_code',v_discovery->>'code',
        'action','Recover qualified exact pinned source readback before retrying.');
    END IF;
  END IF;
  IF v_pc IS NULL THEN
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
      IF v_match_count IS DISTINCT FROM 1 THEN
        RETURN jsonb_build_object('status','BLOCKED','server_validated',false,
          'blocking_code',CASE WHEN p_handoff->>'business'='SALY' THEN 'BLOCK_SALY_MODULE_SCOPE'
                              ELSE 'BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED' END,
          'business',p_handoff->>'business','target_type','MODULE','exact_matches',v_match_count,
          'action','Recover an exact canonical module or governed subject binding; never choose a screen or change the sealed request.');
      END IF;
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
  v_capsule:=coalesce(p_base_context->'context_capsule','{}'::jsonb)
    ||jsonb_build_object('channel_context',jsonb_build_object(
      'channel','PRODUCTO','screen_selection_receipt_sha256',null,
      'source',v_pc->>'source','product_context',v_pc));

  v_bytes:=octet_length(v_capsule::text);
  v_tokens:=ceil(v_bytes/4.0)::bigint;
  v_soft:=coalesce((p_base_context->>'soft_limit_tokens')::bigint,1500);
  v_hard:=coalesce((p_base_context->>'hard_limit_tokens')::bigint,3000);
  v_status:=case when v_tokens>v_hard then 'RED' when v_tokens>v_soft then 'YELLOW' else 'GREEN' end;
  IF v_status='RED' THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_BUDGET_RED',
      'context_projection_schema',v_pc->>'schema_version','estimated_tokens',v_tokens,
      'hard_limit_tokens',v_hard,'server_validated',false);
  END IF;
  v_capsule:=jsonb_set(v_capsule,'{context_budget}',jsonb_build_object('estimated_tokens',v_tokens,
    'soft_limit_tokens',v_soft,'hard_limit_tokens',v_hard,'status',v_status),true);

  INSERT INTO public.lf_eventos(evento_tipo,entidad_tipo,entidad_codigo,descripcion,severidad,payload,origen,
    created_by_execution_id)
  VALUES ('SESION_INICIO','ACTIVO','ACT-0001',
    'Channel-specific context hydration for governed profile execution.','INFO',
    jsonb_build_object('evidence_schema_version','operational-event/v2',
      'producer','lf_profile_execution_channel_context_v1',
      'purpose','Hydrate bounded channel-specific Product context for governed profile execution.',
      'occurred_at',clock_timestamp(),'execution_id',p_execution_id,'acceptance_declared',false,
      'channel','PRODUCTO','base_context_receipt_ref',p_base_context->>'context_receipt_ref',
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
    'status','READY','blocking_code',null,'server_validated',true,'channel','PRODUCTO',
    'channel_context_mode','HYDRATED_BY_EXECUTION','context_event_id',v_event_id,
    'context_budget_event_id',v_budget_event_id,
    'context_receipt_ref','supabase://public.lf_eventos/'||v_event_id::text||'#context_receipt',
    'context_receipt_digest',v_digest,'context_budget_status',v_status,
    'context_capsule_estimated_tokens',v_tokens,'context_capsule_bytes',v_bytes,
    'context_capsule',v_capsule);
END
$function$;
DO $readback$
BEGIN
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
      WHERE oid='public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb)'::regprocedure)
      IS DISTINCT FROM '09ea63f441e4f8b3f508a8c0e6ce9617b9ef7a429af80f24ad98fa2865849583'
  THEN RAISE EXCEPTION 'PROFILE_CONTEXT_SOURCE_READBACK_MISMATCH' USING HINT='Rollback and inspect deployed candidate bytes.'; END IF;
END $readback$;
COMMIT;
