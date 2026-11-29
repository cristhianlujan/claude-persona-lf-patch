-- SALY order 22/item 26: owner-authorized QA retry after RUN 12 visual QA FAIL.
-- Preserve RUN 12 + QA history, correct execution policy for one attempt 5,
-- bind exact official logo/token/scale correction, create governed claim/RUN/wire/reservation.
BEGIN;

CREATE OR REPLACE FUNCTION saly.creative_execution_policy_for_item_v1(
  p_asof timestamptz,
  p_order_id bigint,
  p_item_id bigint,
  p_attempt integer
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SET search_path TO 'pg_catalog', 'saly', 'pg_temp'
AS $function$
DECLARE v_base jsonb; v_win text;
BEGIN
 v_base:=saly.creative_execution_policy_v1(p_asof);

 -- Existing bounded exceptions retained.
 IF (p_order_id=22 AND p_item_id=26 AND p_attempt IN (3,4))
    OR (p_order_id=11 AND p_item_id=15 AND p_attempt=3)
 THEN RETURN v_base||jsonb_build_object('MAX_ATTEMPTS',p_attempt); END IF;

 -- Owner-authorized retry after exact visual QA FAIL. Keep the exception
 -- limited to order 22 / item 26 / attempt 5 and give the render+QA lane 24h,
 -- matching the prior governed order-22 retry window.
 IF p_order_id=22 AND p_item_id=26 AND p_attempt=5 THEN
   RETURN v_base||jsonb_build_object(
     'MAX_ATTEMPTS',5,
     'QUEUE_TIMEOUT_SECONDS',86400,
     'LEASE_SECONDS',86400
   );
 END IF;

 IF EXISTS (
   SELECT 1
   FROM saly.creative_orders o
   JOIN saly.proyecto p ON p.id=o.project_id
   WHERE o.id=p_order_id AND p.codigo='LF'
 ) THEN
   SELECT config_value INTO v_win
   FROM saly.config_global
   WHERE scope='CREATIVE_FACTORY_LF'
     AND config_key='EXECUTION_WINDOW_SECONDS'
     AND value_type='INTEGER'
     AND value_status='REAL'
     AND valid_from<=p_asof
   ORDER BY valid_from DESC LIMIT 1;

   IF v_win IS NULL OR v_win !~ '^[1-9][0-9]{0,8}$'
   THEN RAISE EXCEPTION 'CREATIVE_LF_WINDOW_CONFIG_MISSING'; END IF;

   RETURN v_base||jsonb_build_object('EXECUTION_WINDOW_SECONDS',v_win::integer);
 END IF;

 RETURN v_base;
END
$function$;

DO $retry22$
DECLARE
  o saly.creative_orders%ROWTYPE;
  i saly.creative_order_items%ROWTYPE;
  prior_run saly.creative_runs%ROWTYPE;
  prior_claim saly.creative_queue_claims_v1%ROWTYPE;
  new_claim saly.creative_queue_claims_v1%ROWTYPE;
  snap jsonb;
  prep jsonb;
  rr jsonb;
  wire jsonb;
  res jsonb;
  new_run bigint;
  v_now timestamptz;
  v_frozen_before text;
  v_frozen_after text;
  v_order11_before text;
  v_order11_after text;
  v_order23_before text;
  v_order23_after text;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('saly:creative:serial:v1',0));
  v_now:=clock_timestamp();

  SELECT md5(coalesce(jsonb_agg(
    jsonb_build_object('order',to_jsonb(fo),'item',to_jsonb(fi)) ORDER BY fo.id
  )::text,'null'))
  INTO v_frozen_before
  FROM saly.creative_orders fo
  JOIN saly.creative_order_items fi ON fi.order_id=fo.id
  WHERE fo.id BETWEEN 12 AND 21;

  SELECT md5(jsonb_build_object(
    'order',(SELECT to_jsonb(x) FROM saly.creative_orders x WHERE x.id=11),
    'item',(SELECT to_jsonb(x) FROM saly.creative_order_items x WHERE x.id=15),
    'claims',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_claims_v1 x WHERE x.order_id=11),'[]'::jsonb),
    'runs',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_runs x WHERE x.order_id=11),'[]'::jsonb)
  )::text) INTO v_order11_before;

  SELECT md5(jsonb_build_object(
    'order',(SELECT to_jsonb(x) FROM saly.creative_orders x WHERE x.id=23),
    'item',(SELECT to_jsonb(x) FROM saly.creative_order_items x WHERE x.id=27),
    'claims',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_claims_v1 x WHERE x.order_id=23),'[]'::jsonb),
    'runs',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_runs x WHERE x.order_id=23),'[]'::jsonb)
  )::text) INTO v_order23_before;

  SELECT * INTO STRICT o
  FROM saly.creative_orders
  WHERE id=22 AND project_id=2 AND code='SALY_HOME_COMPACTO_20261125'
    AND status='EN_PROCESO'
    AND request_kind='APP_SCREEN_SINGLE'
    AND scope_json->>'queue_mode'='SERIAL_V1'
    AND scope_json->'review_only' IS NOT DISTINCT FROM 'false'::jsonb
    AND scope_json->>'rendering_authority'='true'
    AND scope_json->>'render_authorized'='true'
  FOR UPDATE;

  SELECT * INTO STRICT i
  FROM saly.creative_order_items
  WHERE id=26 AND order_id=22
    AND code='SALY_HOME_COMPACTO_SCREEN_01'
    AND status='BLOQUEADO'
    AND context_json#>>'{screen_spec,visual_blueprint,design_lock_sha256}'=
      'f0fdbf55ad3d2ff8d6e1c9a511b088aff72061ee6203f78010a126db9920b5dd'
    AND qa_receipt->>'verdict'='FAIL'
    AND qa_receipt->>'run_id'='12'
    AND qa_receipt#>>'{checklist_results,logo_oficial_asset_id,verdict}'='FAIL'
    AND qa_receipt#>>'{checklist_results,tokens_active,verdict}'='FAIL'
    AND qa_receipt#>>'{checklist_results,escala_real,verdict}'='FAIL'
  FOR UPDATE;

  SELECT * INTO STRICT prior_run
  FROM saly.creative_runs
  WHERE id=12 AND order_id=22 AND item_id=26
    AND attempt_number=4 AND state='EXITOSO'
    AND output_evidence->>'sha256'='3eb3807ad2133df988e94c74f834b393ade4fbda2b8468d4f7c3cdc187266450'
    AND input_snapshot#>>'{visual_contract,production_manifest,prompt_sha256}'=
      '30ca33e69940a6b629377b21a40cdcf4b90952001e23d41030b89a10174092d5'
  FOR UPDATE;

  SELECT * INTO STRICT prior_claim
  FROM saly.creative_queue_claims_v1
  WHERE id=6 AND order_id=22 AND item_id=26
    AND state='BLOCKED'
    AND note='QA_FAIL: logo, exact token, scale; no further attempt authorized'
  FOR UPDATE;

  -- Current instruction explicitly supersedes the old "no further attempt" note,
  -- but history is preserved unchanged.
  IF NOT EXISTS (
    SELECT 1 FROM saly.brand_assets
    WHERE id=9 AND project_id=2 AND code='logo.primary.transparent'
      AND version_number=1 AND approval_status='APPROVED' AND valid_to IS NULL
      AND sha256='5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995'
  ) THEN RAISE EXCEPTION 'SALY22_RETRY5_OFFICIAL_LOGO_DRIFT'; END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM saly.identity_elements e
    JOIN saly.identity_versions v ON v.element_id=e.id
    WHERE e.project_id=2 AND e.code='color.action.primary.bg'
      AND e.status='ACTIVE'
      AND v.id=7 AND v.approval_status='APPROVED' AND v.valid_to IS NULL
      AND v.value_json->>'value'='#008200'
  ) THEN RAISE EXCEPTION 'SALY22_RETRY5_CTA_TOKEN_DRIFT'; END IF;

  IF prior_run.input_snapshot#>>'{visual_contract,screen_spec,visual_blueprint,layout_lock}'
       NOT LIKE '%monto máximo 34 pt%'
     OR prior_run.input_snapshot#>>'{visual_contract,screen_spec,visual_blueprint,visual_lock}'
       NOT LIKE '%Componer exactamente el PNG original, sin redibujarlo%'
     OR prior_run.input_snapshot#>>'{visual_contract,screen_spec,visual_blueprint,restrictions}'
       NOT LIKE '%Solo verde #008200, navy y blanco%'
  THEN RAISE EXCEPTION 'SALY22_RETRY5_CORRECTION_SOURCE_NOT_LOCKED'; END IF;

  -- Preserve failed QA before reopening. Do not alter the terminal RUN 12.
  UPDATE saly.creative_order_items
  SET context_json=
      jsonb_set(
        context_json,
        '{qa_retry_history}',
        coalesce(context_json->'qa_retry_history','[]'::jsonb)
          ||jsonb_build_array(qa_receipt),
        true
      )
      ||jsonb_build_object(
        'qa_retry_authorization',jsonb_build_object(
          'authorized',true,
          'authority','OWNER_TRASPASO_9_2026_11_29',
          'prior_run_id',12,
          'prior_artifact_sha256','3eb3807ad2133df988e94c74f834b393ade4fbda2b8468d4f7c3cdc187266450',
          'prior_qa_verdict','FAIL',
          'failure_codes',jsonb_build_array('logo_oficial_asset_id','tokens_active','escala_real'),
          'retry_attempt',5,
          'one_new_image_only',true
        ),
        'render_correction',jsonb_build_object(
          'logo','COMPOSE_ASSET_9_EXACT_BYTES_NO_REDRAW',
          'cta','EXACT_RGB_0_130_0_HEX_008200_WHITE_TEXT',
          'scale','393PT_REFERENCE_AMOUNT_MAX_34PT_CTA_50PT_LABELS_12_13PT',
          'method','IMAGE_GEN_GUIDANCE_PLUS_DETERMINISTIC_FINAL_COMPOSITION'
        )
      ),
      status='PENDIENTE'
  WHERE id=26 AND order_id=22 AND status='BLOQUEADO';
  IF NOT FOUND THEN RAISE EXCEPTION 'SALY22_RETRY5_REOPEN_FAILED'; END IF;

  -- A QA-failed successful RUN is intentionally immutable. A fresh fencing claim
  -- is created here under the governed migration and serial queue lock.
  INSERT INTO saly.creative_queue_claims_v1
    (order_id,item_id,worker_ref,state,claimed_at,lease_until,note)
  VALUES
    (22,26,'GPT_NATIVE_ORDER22_RETRY5_20261129','ACTIVE',v_now,v_now+interval '24 hours',
     'OWNER_AUTHORIZED_QA_RETRY5_AFTER_RUN12_FAIL')
  RETURNING * INTO new_claim;

  UPDATE saly.creative_order_items
  SET status='PRODUCIENDO'
  WHERE id=26 AND order_id=22 AND status='PENDIENTE';
  IF NOT FOUND THEN RAISE EXCEPTION 'SALY22_RETRY5_PRODUCING_TRANSITION_FAILED'; END IF;

  snap:=prior_run.input_snapshot||jsonb_build_object(
    'owner_retry_authorization','TRASPASO_9_2026_11_29',
    'prior_run_id',12,
    'prior_qa_verdict','FAIL',
    'retry_attempt',5,
    'render_correction',jsonb_build_object(
      'official_logo_asset_id',9,
      'official_logo_sha256','5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995',
      'cta_hex','#008200',
      'cta_text_hex','#FFFFFF',
      'amount_max_pt',34,
      'cta_height_pt',50,
      'labels_pt','12-13',
      'final_dimensions',jsonb_build_array(1086,1448),
      'one_image',true
    )
  );

  prep:=saly.creative_skill_prepare_v1(jsonb_build_object(
    'schema_version','CREATIVE_SKILL_PREPARE_REQUEST_V1',
    'mode','AUTONOMOUS',
    'business_code','SALY',
    'project_code','SALY-001',
    'order_code',o.code,
    'item_code',i.code,
    'literal_request',o.scope_json->>'literal_request'
  ));
  IF prep->>'status' IS DISTINCT FROM 'AUTONOMOUS_PREPARED'
  THEN RAISE EXCEPTION 'SALY22_RETRY5_SKILL_PREPARE_FAILED:%',prep; END IF;

  rr:=saly.creative_queue_admit_run_v1(
    new_claim.claim_token,5,'SALY-22-26-5-QA-FIX-20261129',snap
  );
  new_run:=(rr->>'run_id')::bigint;
  IF new_run IS NULL OR rr->>'state' IS DISTINCT FROM 'EN_COLA'
  THEN RAISE EXCEPTION 'SALY22_RETRY5_RUN_ADMISSION_FAILED:%',rr; END IF;

  PERFORM saly.creative_queue_advance_run_v1(
    new_claim.claim_token,new_run,'EJECUTANDO'
  );

  wire:=saly.creative_native_render_wire_v1(
    new_claim.claim_token,new_run,'GPT_NATIVE'
  );
  IF wire->>'status' IS DISTINCT FROM 'RENDER_WIRE_FROZEN_AUTHORIZED'
     OR wire->>'prompt_sha256' IS DISTINCT FROM
        '30ca33e69940a6b629377b21a40cdcf4b90952001e23d41030b89a10174092d5'
     OR wire->'render_authorized' IS DISTINCT FROM 'true'::jsonb
     OR wire->'native_transmitted' IS DISTINCT FROM 'false'::jsonb
  THEN RAISE EXCEPTION 'SALY22_RETRY5_WIRE_FAILED:%',wire; END IF;

  res:=saly.creative_queue_native_reserve_dispatch_v1(
    new_claim.claim_token,
    new_run,
    'GPT_NATIVE',
    wire->>'wire_sha256',
    '3d80592dc94938ea6e4d34727a99a0aec242b43838e2815820b72e87d649d33e',
    'SALY-22-RUN5-QA-FIX-20261129'
  );
  IF res->>'status' IS DISTINCT FROM 'RESERVED_NOT_DISPATCHED'
     OR res->>'run_id' IS DISTINCT FROM new_run::text
     OR res->>'claim_id' IS DISTINCT FROM new_claim.id::text
  THEN RAISE EXCEPTION 'SALY22_RETRY5_RESERVATION_FAILED:%',res; END IF;

  SELECT md5(coalesce(jsonb_agg(
    jsonb_build_object('order',to_jsonb(fo),'item',to_jsonb(fi)) ORDER BY fo.id
  )::text,'null'))
  INTO v_frozen_after
  FROM saly.creative_orders fo
  JOIN saly.creative_order_items fi ON fi.order_id=fo.id
  WHERE fo.id BETWEEN 12 AND 21;

  SELECT md5(jsonb_build_object(
    'order',(SELECT to_jsonb(x) FROM saly.creative_orders x WHERE x.id=11),
    'item',(SELECT to_jsonb(x) FROM saly.creative_order_items x WHERE x.id=15),
    'claims',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_claims_v1 x WHERE x.order_id=11),'[]'::jsonb),
    'runs',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_runs x WHERE x.order_id=11),'[]'::jsonb)
  )::text) INTO v_order11_after;

  SELECT md5(jsonb_build_object(
    'order',(SELECT to_jsonb(x) FROM saly.creative_orders x WHERE x.id=23),
    'item',(SELECT to_jsonb(x) FROM saly.creative_order_items x WHERE x.id=27),
    'claims',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_queue_claims_v1 x WHERE x.order_id=23),'[]'::jsonb),
    'runs',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM saly.creative_runs x WHERE x.order_id=23),'[]'::jsonb)
  )::text) INTO v_order23_after;

  IF v_frozen_after IS DISTINCT FROM v_frozen_before
     OR v_order11_after IS DISTINCT FROM v_order11_before
     OR v_order23_after IS DISTINCT FROM v_order23_before
  THEN RAISE EXCEPTION 'SALY22_RETRY5_SCOPE_GUARD_FAILED'; END IF;

  IF EXISTS (SELECT 1 FROM saly.creative_queue_claims_v1 WHERE order_id BETWEEN 12 AND 21)
     OR EXISTS (SELECT 1 FROM saly.creative_runs WHERE order_id BETWEEN 12 AND 21)
  THEN RAISE EXCEPTION 'SALY22_RETRY5_FROZEN_ACTIVITY_CREATED'; END IF;

  RAISE NOTICE 'SALY22_RETRY5|PASS|claim=%|run=%|reservation=%|prompt_sha=%|wire_sha=%',
    new_claim.id,new_run,res->>'reservation_id',wire->>'prompt_sha256',wire->>'wire_sha256';
END
$retry22$;

COMMIT;
