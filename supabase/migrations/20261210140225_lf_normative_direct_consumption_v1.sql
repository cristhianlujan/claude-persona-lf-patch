-- Direct normative consumption through the existing stage reader. Calculation only.
-- The authenticated effect/transition owner must bind occurrence, fact evidence and
-- authority, retain its own gates, and record the result in its existing receipt.
-- No projection, no new registry, no grants, no permission to perform effects.
BEGIN;
CREATE FUNCTION private.lf_normative_consume_current_v1(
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
REVOKE ALL ON FUNCTION private.lf_normative_consume_current_v1(jsonb,jsonb,jsonb)
 FROM PUBLIC, anon, authenticated, service_role, supabase_read_only_user;
-- Readback bridge for producer evidence already anchored by EVIDENCE_LEDGER.
-- Candidate payload: receipt_payload.normative_fact_material is the exact subject
-- hashed by the producer/resolver. This helper accepts no caller-supplied values.
-- Each producer may anchor multiple facts in one receipt. Binding of a producer's
-- output contract to a resolver_ref is owned by the Núcleo; matching a receipt
-- here does not certify the producer's semantic authority or grant an effect.
CREATE FUNCTION private.lf_normative_observations_readback_v1(
 p_manifest jsonb,p_occurrence jsonb,p_receipt_ids jsonb
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER
SET search_path TO pg_catalog AS $obs$
DECLARE item0 jsonb; grp jsonb; fact0 text; resolver_ref text; rr record;
 material jsonb; entry0 jsonb; val0 jsonb; fact_values jsonb; evidence_refs jsonb;
 matched int; obs jsonb:='[]'; missing jsonb:='[]'; count0 int;
BEGIN
 IF jsonb_typeof(p_manifest) IS DISTINCT FROM 'object'
 OR p_manifest->>'schema_version' IS DISTINCT FROM 'NUCLEO_PACKAGE_MANIFEST_V1'
 OR p_manifest->>'domain' IS DISTINCT FROM 'plataforma'
 OR jsonb_typeof(p_manifest->'rules') IS DISTINCT FROM 'array'
 OR jsonb_typeof(p_occurrence) IS DISTINCT FROM 'object'
 OR nullif(btrim(p_occurrence->>'execution_id'),'') IS NULL
 OR jsonb_typeof(p_receipt_ids) IS DISTINCT FROM 'array'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','NORMATIVE_EVIDENCE_INPUT_INVALID','observations','[]'::jsonb,'effect_authority',false); END IF;
 IF jsonb_array_length(p_receipt_ids)>256 OR EXISTS(
  SELECT 1 FROM jsonb_array_elements(p_receipt_ids) x
  WHERE jsonb_typeof(x.value) IS DISTINCT FROM 'string'
    OR x.value#>>'{}' !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
 OR (SELECT count(DISTINCT value) FROM jsonb_array_elements(p_receipt_ids))<>jsonb_array_length(p_receipt_ids)
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','NORMATIVE_EVIDENCE_REFS_INVALID','observations','[]'::jsonb,'effect_authority',false);END IF;
 FOR item0 IN SELECT value FROM jsonb_array_elements(p_manifest->'rules') LOOP
  IF item0->>'applicability' IS DISTINCT FROM 'SELECTED' THEN CONTINUE;END IF;
  FOR grp IN SELECT value FROM jsonb_array_elements(coalesce(item0#>'{disposition,groups}','[]'::jsonb)) LOOP
   IF grp->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE' THEN CONTINUE;END IF;
   fact_values:='{}';evidence_refs:='{}';count0:=0;
   FOR fact0 IN SELECT jsonb_array_elements_text(grp->'required_facts') LOOP
    resolver_ref:=grp->'fact_resolver_refs'->>fact0;matched:=0;
    IF nullif(btrim(resolver_ref),'') IS NOT NULL THEN
     FOR rr IN SELECT l.receipt_id,l.subject_sha256,l.receipt_payload,l.resolver_id,l.receipt_sha256
      FROM private.lf_evidence_ledger_v1 l
      JOIN private.lf_evidence_resolver_registry_v1 a ON a.resolver_id=l.resolver_id
        AND a.active AND a.trust_level='TRUSTED_PROVIDER_BOUND'
        AND a.provider=l.provider AND a.verification_method=l.verification_method
      WHERE l.receipt_id::text IN (SELECT jsonb_array_elements_text(p_receipt_ids))
        AND l.execution_id=p_occurrence->>'execution_id' AND l.verification_state='VERIFIED'
        AND l.verification_payload->'provider_readback_verified'='true'::jsonb
        AND l.verification_payload->'digest_recomputed'='true'::jsonb
        AND l.receipt_payload->>'resolver_id'=l.resolver_id
        AND l.receipt_sha256 ~ '^[0-9a-f]{64}$'
     LOOP
      material:=rr.receipt_payload->'normative_fact_material';
      IF jsonb_typeof(material) IS DISTINCT FROM 'object'
       OR material->'occurrence' IS DISTINCT FROM p_occurrence
       OR material->>'resolver_id' IS DISTINCT FROM rr.resolver_id
       OR nullif(btrim(material->>'output_code'),'') IS NULL
       OR nullif(btrim(material->>'producer_revision'),'') IS NULL
       OR coalesce(material->>'producer_digest','') !~ '^[0-9a-f]{64}$'
       OR rr.subject_sha256 IS DISTINCT FROM encode(sha256(convert_to(material::text,'UTF8')),'hex')
      THEN CONTINUE;END IF;
      entry0:=material->'facts'->fact0;
      IF jsonb_typeof(entry0) IS DISTINCT FROM 'object'
       OR entry0->>'resolver_ref' IS DISTINCT FROM resolver_ref
       OR entry0->'value' IS NULL OR entry0->'value'='null'::jsonb
       OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=fact0
         AND jsonb_typeof(entry0->'value')=CASE h.tipo_dato WHEN 'text' THEN 'string' ELSE h.tipo_dato END)
      THEN CONTINUE;END IF;
      matched:=matched+1;val0:=entry0->'value';
      evidence_refs:=evidence_refs||jsonb_build_object(fact0,'supabase://private/lf_evidence_ledger_v1/'||rr.receipt_id::text||'#'||rr.receipt_sha256);
     END LOOP;
    END IF;
    IF matched=1 THEN fact_values:=fact_values||jsonb_build_object(fact0,val0);count0:=count0+1;
    ELSE missing:=missing||jsonb_build_array(jsonb_build_object('rule_code',item0->>'rule_code',
      'condition_path',grp->'condition_path','fact_code',fact0,'reason',CASE WHEN matched>1 THEN 'AMBIGUOUS_RECEIPT' ELSE 'EVIDENCE_UNRESOLVED' END));END IF;
   END LOOP;
   IF count0=jsonb_array_length(grp->'required_facts') AND count0>0 THEN
    obs:=obs||jsonb_build_array(jsonb_build_object('rule_code',item0->>'rule_code','revision',item0->'revision',
      'digest',item0->>'digest','condition_path',grp->'condition_path','occurrence',p_occurrence,
      'facts',fact_values,'evidence_refs',evidence_refs));
   END IF;
  END LOOP;
 END LOOP;
 RETURN jsonb_build_object('status',CASE WHEN jsonb_array_length(missing)>0 OR jsonb_array_length(obs)=0 THEN 'UNDETERMINED' ELSE 'OBSERVATIONS_READBACK' END,
  'observations',obs,'unresolved',missing,'fact_authority_verified',false,'effect_authority',false);
END $obs$;
REVOKE ALL ON FUNCTION private.lf_normative_observations_readback_v1(jsonb,jsonb,jsonb)
 FROM PUBLIC, anon, authenticated, service_role, supabase_read_only_user;
-- End-to-end CURRENT calculation from ledger references. The PEP owns the
-- authenticated occurrence and the semantic authority of each producer output.
-- The initial calculation supplies the canonical package, not a caller manifest.
-- Both calls share transaction_timestamp(); a drift can never be accepted.
CREATE FUNCTION private.lf_normative_consume_receipts_current_v1(
 p_stage_query jsonb,p_occurrence jsonb,p_receipt_ids jsonb
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER
SET search_path TO pg_catalog AS $flow$
DECLARE first0 jsonb; facts0 jsonb; final0 jsonb; material0 jsonb;
BEGIN
 first0:=private.lf_normative_consume_current_v1(p_stage_query,p_occurrence,'[]'::jsonb);
 IF jsonb_typeof(first0#>'{calculation,manifest}') IS DISTINCT FROM 'object'
 OR first0#>>'{historical_readback,status}' IS DISTINCT FROM 'REPLAYABLE_REFERENCES'
 THEN RETURN first0;END IF;
 facts0:=private.lf_normative_observations_readback_v1(first0#>'{calculation,manifest}',p_occurrence,p_receipt_ids);
 IF jsonb_array_length(coalesce(facts0->'observations','[]'::jsonb))>0 THEN
  final0:=private.lf_normative_consume_current_v1(p_stage_query,p_occurrence,facts0->'observations');
 ELSE final0:=first0;END IF;
 IF final0#>>'{calculation,package_digest}' IS DISTINCT FROM first0#>>'{calculation,package_digest}'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','NORMATIVE_PACKAGE_DRIFT','effect_authority',false);END IF;
 -- Invalid/ambiguous evidence can never become a successful compliance claim.
 IF facts0->>'status' IS DISTINCT FROM 'OBSERVATIONS_READBACK'
 AND final0->>'status'='CALCULATED_COMPLIANT'
 THEN final0:=final0||jsonb_build_object('status','UNDETERMINED','reason','NORMATIVE_EVIDENCE_UNRESOLVED');END IF;
 material0:=jsonb_build_object('occurrence',p_occurrence,'stage_context',final0->'stage_context',
 'calculation',final0->'calculation','historical_readback',final0->'historical_readback',
 'observation_readback',facts0,'status',final0->>'status','effect_authority',false);
 -- Evidence material for the existing authorized EVIDENCE_LEDGER actor, or
 -- the authenticated PEP's existing receipt. This is NOT an anchored receipt.
 RETURN final0||jsonb_build_object('observation_readback',facts0,
 'evidence_material',material0,'evidence_material_sha256',encode(sha256(convert_to(material0::text,'UTF8')),'hex'),
 'evidence_registered',false,'occurrence_authority_verified',false,'fact_authority_verified',false,'effect_authority',false);
END $flow$;
REVOKE ALL ON FUNCTION private.lf_normative_consume_receipts_current_v1(jsonb,jsonb,jsonb)
 FROM PUBLIC, anon, authenticated, service_role, supabase_read_only_user;
COMMIT;
