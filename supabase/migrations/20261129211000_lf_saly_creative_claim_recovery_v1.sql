-- SALY creative queue: recover PRODUCIENDO items fenced by an expired lease.
-- Preserves old claim history, never revives live leases, active/successful RUNs, review-only orders or blocked sequence successors.
BEGIN;

CREATE OR REPLACE FUNCTION saly.creative_queue_claim_by_id_v1(
  p_order_id bigint,
  p_worker_ref text,
  p_lease_seconds integer DEFAULT NULL::integer
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'saly', 'pg_temp'
AS $function$
DECLARE
  v_item record;
  v_active record;
  v_claim record;
  v_now timestamptz;
  v_policy jsonb;
  v_lease_seconds integer;
  v_recovery_item_id bigint;
  v_expired_claim_id bigint;
BEGIN
  IF p_order_id IS NULL OR p_order_id<1 OR length(btrim(coalesce(p_worker_ref,''))) NOT BETWEEN 1 AND 128
  THEN RAISE EXCEPTION 'CREATIVE_QUEUE_BAD_INPUT'; END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended('saly:creative:serial:v1',0));
  v_now := clock_timestamp();

  v_policy:=saly.creative_execution_policy_v1(v_now);
  v_lease_seconds:=(v_policy->>'LEASE_SECONDS')::integer;
  v_lease_seconds:=coalesce(
    (saly.creative_execution_policy_for_item_v1(v_now,p_order_id,0,1)->>'EXECUTION_WINDOW_SECONDS')::integer,
    v_lease_seconds
  );
  IF p_lease_seconds IS NOT NULL AND p_lease_seconds IS DISTINCT FROM v_lease_seconds
  THEN RAISE EXCEPTION 'CREATIVE_QUEUE_LEASE_POLICY_MISMATCH'; END IF;

  SELECT id,lease_until,item_id INTO v_active
  FROM saly.creative_queue_claims_v1
  WHERE order_id=p_order_id AND state='ACTIVE'
  FOR UPDATE;

  IF FOUND THEN
    IF v_active.lease_until > v_now THEN
      RETURN jsonb_build_object('status','BUSY','claim_id',v_active.id);
    END IF;

    v_recovery_item_id:=v_active.item_id;
    v_expired_claim_id:=v_active.id;

    UPDATE saly.creative_queue_claims_v1
    SET state='EXPIRED',finished_at=v_now,note='LEASE_EXPIRED'
    WHERE id=v_active.id AND order_id=p_order_id AND state='ACTIVE';
  ELSE
    -- Repair a row already stranded by the previous implementation:
    -- only the latest claim for the same item may be reused as recovery evidence.
    SELECT c.id,c.item_id
      INTO v_expired_claim_id,v_recovery_item_id
    FROM saly.creative_queue_claims_v1 c
    JOIN saly.creative_order_items i
      ON i.id=c.item_id AND i.order_id=c.order_id
    WHERE c.order_id=p_order_id
      AND c.state='EXPIRED'
      AND c.note='LEASE_EXPIRED'
      AND i.status='PRODUCIENDO'
      AND NOT EXISTS (
        SELECT 1
        FROM saly.creative_queue_claims_v1 newer
        WHERE newer.item_id=c.item_id AND newer.id>c.id
      )
    ORDER BY c.id DESC
    LIMIT 1
    FOR UPDATE OF c;
  END IF;

  IF EXISTS (
    SELECT 1 FROM saly.creative_runs r
    WHERE r.order_id=p_order_id AND r.state IN ('EN_COLA','EJECUTANDO')
  ) THEN
    RETURN jsonb_build_object('status','RUN_ACTIVE','claim_id',NULL);
  END IF;

  SELECT i.id AS item_id,o.id AS order_id,i.code AS item_code,o.code AS order_code
  INTO v_item
  FROM saly.creative_orders o
  JOIN saly.creative_order_items i ON i.order_id=o.id
  WHERE o.id=p_order_id
    AND o.status IN ('PLANIFICADO','EN_PROCESO')
    AND (
      i.status='LISTO'
      OR (
        i.status='PENDIENTE'
        AND (
          o.project_id=2
          OR EXISTS (
            SELECT 1 FROM saly.proyecto lfp
            WHERE lfp.id=o.project_id AND lfp.codigo='LF'
          )
        )
        AND o.request_kind='APP_SCREEN_SINGLE'
        AND o.scope_json->>'queue_mode'='SERIAL_V1'
      )
      OR (
        i.status='PRODUCIENDO'
        AND v_recovery_item_id IS NOT NULL
        AND i.id=v_recovery_item_id
      )
    )
    AND o.scope_json->>'queue_mode'='SERIAL_V1'
    AND (
      o.request_kind <> 'APP_SCREEN_SINGLE'
      OR saly.creative_order_sequence_dependency_met_v1(o.id)
    )
    AND o.scope_json->>'rendering_authority'='true'
    AND coalesce(o.scope_json->>'review_only','false')='false'
    AND coalesce(o.scope_json->>'render_authorized','true')='true'
    AND NOT EXISTS (
      SELECT 1
      FROM saly.creative_item_dependencies d
      JOIN saly.creative_order_items prereq ON prereq.id=d.depends_on_item_id
      WHERE d.item_id=i.id AND d.order_id=o.id AND prereq.status<>'APROBADO'
    )
    AND NOT EXISTS (
      SELECT 1 FROM saly.creative_runs r
      WHERE r.item_id=i.id AND r.state='EXITOSO'
    )
  ORDER BY o.id,i.ordinal,i.id
  LIMIT 1
  FOR UPDATE OF i SKIP LOCKED;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('status','EMPTY');
  END IF;

  UPDATE saly.creative_orders
  SET status='EN_PROCESO'
  WHERE id=v_item.order_id AND status='PLANIFICADO';

  UPDATE saly.creative_order_items
  SET status='PRODUCIENDO'
  WHERE id=v_item.item_id AND status='PENDIENTE';

  INSERT INTO saly.creative_queue_claims_v1
    (order_id,item_id,worker_ref,state,claimed_at,lease_until)
  VALUES
    (v_item.order_id,v_item.item_id,p_worker_ref,'ACTIVE',v_now,
     v_now+make_interval(secs=>v_lease_seconds))
  RETURNING * INTO v_claim;

  RETURN jsonb_build_object(
    'status','CLAIMED',
    'claim_id',v_claim.id,
    'claim_token',v_claim.claim_token,
    'order_id',v_claim.order_id,
    'item_id',v_claim.item_id,
    'order_code',v_item.order_code,
    'item_code',v_item.item_code,
    'lease_until',v_claim.lease_until,
    'recovered_from_claim_id',v_expired_claim_id
  );
END
$function$;

REVOKE ALL ON FUNCTION saly.creative_queue_claim_by_id_v1(bigint,text,integer) FROM PUBLIC;
REVOKE ALL ON FUNCTION saly.creative_queue_claim_by_id_v1(bigint,text,integer) FROM anon;
REVOKE ALL ON FUNCTION saly.creative_queue_claim_by_id_v1(bigint,text,integer) FROM authenticated;
REVOKE ALL ON FUNCTION saly.creative_queue_claim_by_id_v1(bigint,text,integer) FROM service_role;
GRANT EXECUTE ON FUNCTION saly.creative_queue_claim_by_id_v1(bigint,text,integer) TO postgres;

INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
SELECT
  'SALY-CREATIVE-CLAIM-EXPIRED-PRODUCING-STRAND-20261129-001',
  'QUEUE_RECOVERY',
  'Claim vencido dejaba item PRODUCIENDO no reclamable',
  'creative_queue_claim_by_id_v1 expiraba el claim ACTIVE vencido y luego seleccionaba solo LISTO o PENDIENTE; el item ya PRODUCIENDO quedaba EMPTY sin RUN.',
  'La transición PENDIENTE->PRODUCIENDO ocurría al reclamar, pero la ruta de recuperación no incluía PRODUCIENDO ligado al fencing token vencido.',
  'EXPIRED_LEASE_PRODUCING_ITEM_NOT_RECLAIMABLE',
  'Recuperar PRODUCIENDO únicamente cuando esté ligado al claim vencido o al último EXPIRED/LEASE_EXPIRED sin claim posterior; preservar historial; bloquear lease vigente, RUN EN_COLA/EJECUTANDO, RUN EXITOSO, review_only y dependencias no cumplidas.',
  'PG17 aislado: positivos equivalentes a pedidos 23 y 11; negativos RUN EXITOSO como item 26, lease vigente, sucesor 12 no reclamable, review_only y RUN activo; ACL anon/authenticated/service_role sin EXECUTE.',
  'HIGH',1,'SALY_CREATIVE_RECOVERY_20261129','ACTIVO',
  'Defecto confirmado por readback de función desplegada md5=51b5cc020b4ea514442718ccad58c65d; claims 7/1 ACTIVE vencidos y items 27/15 PRODUCIENDO sin RUN al preflight.',
  'IMPLEMENTATION',
  ARRAY['GPT_NATIVE','CLAUDE_NATIVE','PROGRAMADOR'],
  'RUNTIME_STATE_MACHINE',
  'PROCESS_DEPENDENT',
  'Saly Fabrica Digital creative queue',
  'TRASPASO_7_20261129'
WHERE NOT EXISTS (
  SELECT 1 FROM transversal.error_knowledge
  WHERE codigo='SALY-CREATIVE-CLAIM-EXPIRED-PRODUCING-STRAND-20261129-001'
);

DO $$
BEGIN
  IF has_function_privilege('anon','saly.creative_queue_claim_by_id_v1(bigint,text,integer)','EXECUTE')
     OR has_function_privilege('authenticated','saly.creative_queue_claim_by_id_v1(bigint,text,integer)','EXECUTE')
     OR has_function_privilege('service_role','saly.creative_queue_claim_by_id_v1(bigint,text,integer)','EXECUTE')
  THEN
    RAISE EXCEPTION 'CREATIVE_QUEUE_RECOVERY_ACL_REGRESSION';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM transversal.error_knowledge
    WHERE codigo='SALY-CREATIVE-CLAIM-EXPIRED-PRODUCING-STRAND-20261129-001'
  ) THEN
    RAISE EXCEPTION 'CREATIVE_QUEUE_RECOVERY_EKB_MISSING';
  END IF;
END
$$;

COMMIT;
