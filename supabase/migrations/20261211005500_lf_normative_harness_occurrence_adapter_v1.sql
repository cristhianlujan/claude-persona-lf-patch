-- Bind typed Harness occurrence to the existing action-aware Núcleo mapper.
-- Both passes of the existing receipts consumer use this unchanged function signature.
-- No new grants, historical substitution, evidence anchoring, or effect authority.
BEGIN;
CREATE OR REPLACE FUNCTION private.lf_normative_consume_current_v1(
  p_stage_query jsonb, p_occurrence jsonb, p_observations jsonb
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER
SET search_path TO pg_catalog AS $fn$
DECLARE stage0 jsonb; mapped jsonb; ctx jsonb; node0 text; decision0 jsonb; replay0 jsonb;
BEGIN
  IF jsonb_typeof(p_stage_query) IS DISTINCT FROM 'object'
     OR p_stage_query->>'schema_version' IS DISTINCT FROM 'LF_OPERATION_STAGE_QUERY_V1'
     OR p_stage_query->>'mode' IS DISTINCT FROM 'CURRENT'
     OR jsonb_typeof(p_occurrence) IS DISTINCT FROM 'object'
     OR jsonb_typeof(p_observations) IS DISTINCT FROM 'array'
     OR octet_length(p_observations::text)>262144
     OR nullif(btrim(p_occurrence->>'execution_id'),'') IS NULL
     OR nullif(btrim(p_occurrence->>'event_id'),'') IS NULL
     OR nullif(btrim(p_occurrence->>'authority_receipt_ref'),'') IS NULL
     OR coalesce(p_occurrence->>'request_sha256','') !~ '^[0-9a-f]{64}$'
     OR nullif(btrim(p_occurrence->>'effect_scope'),'') IS NULL
     OR p_stage_query->>'execution_id' IS DISTINCT FROM p_occurrence->>'execution_id'
  THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','NORMATIVE_OCCURRENCE_INPUT_INVALID','effect_authority',false); END IF;

  stage0:=private.lf_operation_stage_contract_readback_v1(p_stage_query);
  -- Preserve the recovered occurrence in the stage envelope for the existing
  -- action-aware mapper. Legacy callers without the typed binding remain readable.
  -- This is identity consistency, not occurrence or effect authority.
  IF p_occurrence ? 'schema_version' OR p_occurrence ? 'harness_action' THEN
    stage0:=stage0||jsonb_build_object('occurrence',p_occurrence);
  END IF;
  mapped:=plataforma.nucleo_contexto_consumo_v1(stage0,p_occurrence->>'effect_scope');
  IF mapped->>'status' IS DISTINCT FROM 'CONTEXT_MAPPED'
  THEN RETURN jsonb_build_object('status','UNDETERMINED','reason',coalesce(mapped->>'reason','STAGE_CONTEXT_UNATTESTED'),
    'stage_context',stage0,'effect_authority',false); END IF;
  ctx:=mapped->'context';
  IF stage0->>'execution_id' IS DISTINCT FROM p_occurrence->>'execution_id'
     OR ctx->>'operation_revision_sha256' IS DISTINCT FROM p_occurrence->>'operation_revision_sha256'
     OR ctx->>'event_contract_ref' IS DISTINCT FROM p_occurrence->>'event_contract_ref'
  THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','NORMATIVE_OCCURRENCE_CONTEXT_MISMATCH','effect_authority',false); END IF;

  SELECT s.nucleo_nodo INTO node0 FROM private.lf_lifecycle_stages_v1 s
  WHERE s.stage=ctx->>'lifecycle_stage';
  IF node0 IS NULL OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_nodos n WHERE n.codigo=node0)
  THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','NORMATIVE_STAGE_NODE_UNDECLARED',
    'stage_context',stage0,'node_ref',node0,'effect_authority',false); END IF;

  -- The published Núcleo is the only decision calculator; the adapter never
  -- interprets rule ASTs or supplies missing observations.
  decision0:=plataforma.nucleo_consumo_decision_calcular_v1(node0,transaction_timestamp(),ctx,p_occurrence,p_observations);
  IF decision0->'manifest' IS NOT NULL AND decision0->>'package_digest' IS NOT NULL THEN
    replay0:=plataforma.nucleo_consumo_paquete_releer_v1(decision0->'manifest',decision0->>'package_digest');
    IF replay0->>'status' IS DISTINCT FROM 'REPLAYABLE_REFERENCES' THEN
      RETURN jsonb_build_object('status','UNDETERMINED','reason','NORMATIVE_PACKAGE_NOT_REPLAYABLE',
        'calculation',decision0,'historical_readback',replay0,'effect_authority',false);
    END IF;
  END IF;
  RETURN jsonb_build_object('schema_version','LF_NORMATIVE_DIRECT_CONSUMPTION_V1',
    'status',coalesce(decision0->>'status','UNDETERMINED'),'basis','CURRENT','stage_context',stage0,
    'calculation',decision0,'historical_readback',replay0,
    'occurrence_authority_verified',false,'fact_authority_verified',false,'effect_authority',false);
END $fn$;
COMMIT;
