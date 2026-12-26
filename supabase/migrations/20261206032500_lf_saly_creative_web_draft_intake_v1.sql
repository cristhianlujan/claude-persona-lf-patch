-- Draft-only intake. No render authority, no context seal, no mutation of historical orders.
CREATE FUNCTION public.lf_saly_creative_web_draft_create_v1(p_manifest jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO pg_catalog, saly, pg_temp
SET lock_timeout TO '5s'
SET statement_timeout TO '12s'
AS $fn$
DECLARE e jsonb; k text; ord bigint; itm bigint; old_o saly.creative_orders%ROWTYPE;
 old_i saly.creative_order_items%ROWTYPE; sc jsonb; ac jsonb; cx jsonb; out_rows jsonb:='[]'::jsonb;
 manifest_sha text; source_text text; actual_keys text[]; expected_keys text[];
BEGIN
 IF jsonb_typeof(p_manifest) IS DISTINCT FROM 'object'
 OR NOT (p_manifest ?& ARRAY['schema','project_id','batch_key','source_sha256','source_text','common','orders'])
 OR (p_manifest - ARRAY['schema','project_id','batch_key','source_sha256','source_text','common','orders']) <> '{}'::jsonb
 THEN RAISE EXCEPTION 'WEB_DRAFT_MANIFEST_SHAPE'; END IF;
 IF p_manifest->>'schema' IS DISTINCT FROM 'SALY_WEB_DRAFT_MANIFEST_V1'
 OR p_manifest->'project_id' IS DISTINCT FROM '2'::jsonb
 OR p_manifest->>'batch_key' IS DISTINCT FROM 'SALY_WEB_20261205'
 OR p_manifest->>'source_sha256' IS DISTINCT FROM '218b65935a0394a1ba2fcfda05fdad0f85712fce650a2f644959120086ac1a17'
 OR jsonb_typeof(p_manifest->'source_text') IS DISTINCT FROM 'string'
 OR jsonb_typeof(p_manifest->'common') IS DISTINCT FROM 'string'
 OR jsonb_typeof(p_manifest->'orders') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'WEB_DRAFT_BATCH_NOT_AUTHORIZED'; END IF;
 source_text:=p_manifest->>'source_text';
 IF encode(sha256(convert_to(source_text,'UTF8')),'hex') IS DISTINCT FROM p_manifest->>'source_sha256'
 OR nullif(btrim(p_manifest->>'common'),'') IS NULL
 OR strpos(source_text,p_manifest->>'common')=0
 THEN RAISE EXCEPTION 'WEB_DRAFT_SOURCE_HASH_OR_COMMON'; END IF;
 IF jsonb_array_length(p_manifest->'orders')<>13 THEN RAISE EXCEPTION 'WEB_DRAFT_COUNT'; END IF;
 SELECT array_agg(x->>'code' ORDER BY x->>'code') INTO actual_keys FROM jsonb_array_elements(p_manifest->'orders') x;
 SELECT array_agg(x ORDER BY x) INTO expected_keys FROM unnest(ARRAY['SALY_WEB_B2B_HOME_A','SALY_WEB_B2B_HOME_B','SALY_WEB_B2B_HOME_C','SALY_WEB_B2B_LOGIN','SALY_WEB_B2B_CARGAS_HISTORIAL','SALY_WEB_B2B_CARGAS_NUEVA','SALY_WEB_B2B_CARGAS_VALIDACION','SALY_WEB_B2B_CARGAS_AUTORIZACION','SALY_WEB_B2B_CARGAS_RESULTADO','SALY_WEB_B2C_HOME_A','SALY_WEB_B2C_HOME_B','SALY_WEB_B2C_HOME_C','SALY_WEB_B2C_LOGIN']) x;
 IF actual_keys IS DISTINCT FROM expected_keys THEN RAISE EXCEPTION 'WEB_DRAFT_KEYS'; END IF;
 -- Validate all shapes before effects. The owner-approved original brief is retained verbatim.
 FOR e IN SELECT value FROM jsonb_array_elements(p_manifest->'orders') LOOP
  IF jsonb_typeof(e) IS DISTINCT FROM 'object'
   OR NOT(e ?& ARRAY['code','title','lot','variant','brief'])
   OR (e-ARRAY['code','title','lot','variant','brief']) <> '{}'::jsonb
   OR jsonb_typeof(e->'title') IS DISTINCT FROM 'string' OR nullif(btrim(e->>'title'),'') IS NULL
   OR jsonb_typeof(e->'brief') IS DISTINCT FROM 'string' OR nullif(btrim(e->>'brief'),'') IS NULL
   OR jsonb_typeof(e->'lot') IS DISTINCT FROM 'number'
   OR jsonb_typeof(e->'variant') NOT IN ('string','null')
  THEN RAISE EXCEPTION 'WEB_DRAFT_ORDER_SHAPE'; END IF;
  k:=e->>'code';
  IF strpos(source_text,e->>'brief')=0 OR strpos(split_part(e->>'brief',E'\n',1),k)=0
  OR (e->'lot') IS DISTINCT FROM to_jsonb(CASE WHEN k LIKE 'SALY_WEB_B2B_HOME_%' THEN 1 WHEN k LIKE 'SALY_WEB_B2B_%' THEN 2 WHEN k LIKE 'SALY_WEB_B2C_HOME_%' THEN 3 ELSE 4 END)
  OR (e->'variant') IS DISTINCT FROM COALESCE(to_jsonb(CASE WHEN k ~ '_HOME_[ABC]$' THEN right(k,1) ELSE NULL END),'null'::jsonb)
  THEN RAISE EXCEPTION 'WEB_DRAFT_BRIEF_BINDING'; END IF;
 END LOOP;
 manifest_sha:=encode(sha256(convert_to(p_manifest::text,'UTF8')),'hex');
 PERFORM pg_advisory_xact_lock(hashtextextended('SALY_WEB_DRAFT_INTAKE_V1',0));
 -- Fixed order prevents deadlocks and allows exact idempotent readback.
 FOR e IN SELECT value FROM jsonb_array_elements(p_manifest->'orders') ORDER BY value->>'code' LOOP
  k:=e->>'code';
  sc:=jsonb_build_object('output_medium','WEB_DESKTOP','web_contract','SALY_WEB_DRAFT_V1',
    'viewport',jsonb_build_object('width',1440,'height',900),'batch_key',p_manifest->>'batch_key',
    'source_sha256',p_manifest->>'source_sha256','manifest_sha256',manifest_sha,
    'literal_request',e->>'brief','common_brief',p_manifest->>'common','lot',e->'lot','variant',e->'variant',
    'copy_state','CANDIDATE_NOT_SEALED','render_authorized',false,'review_only',true,
    'source_verification_status','OWNER_APPROVED_PACKAGE_DRAFT');
  ac:=jsonb_build_object('brief',e->>'brief','common',p_manifest->>'common','render_authorized',false);
  cx:=jsonb_build_object('output_medium','WEB_DESKTOP','web_contract','SALY_WEB_DRAFT_V1','source_sha256',p_manifest->>'source_sha256');
  SELECT * INTO old_o FROM saly.creative_orders WHERE project_id=2 AND (code=k OR request_key=k) FOR UPDATE;
  IF FOUND THEN
   IF old_o.code IS DISTINCT FROM k OR old_o.request_key IS DISTINCT FROM k
      OR old_o.status IS DISTINCT FROM 'BORRADOR' OR old_o.design_mode IS DISTINCT FROM 'EXPLORE'
      OR old_o.request_kind IS DISTINCT FROM 'APP_SCREEN_SINGLE' OR old_o.title IS DISTINCT FROM e->>'title'
      OR old_o.scope_json IS DISTINCT FROM sc OR old_o.context_set_id IS NOT NULL
   THEN RAISE EXCEPTION 'WEB_DRAFT_CONFLICT:%',k; END IF;
   ord:=old_o.id;
   SELECT * INTO STRICT old_i FROM saly.creative_order_items WHERE order_id=ord;
   IF old_i.code IS DISTINCT FROM k||'_SCREEN' OR old_i.status IS DISTINCT FROM 'PENDIENTE'
      OR old_i.title IS DISTINCT FROM e->>'title' OR old_i.acceptance_json IS DISTINCT FROM ac
      OR old_i.context_json IS DISTINCT FROM cx
   THEN RAISE EXCEPTION 'WEB_DRAFT_ITEM_CONFLICT:%',k; END IF;
   itm:=old_i.id;
  ELSE
   INSERT INTO saly.creative_orders(project_id,code,request_key,title,request_kind,design_mode,requested_by,scope_json,identity_snapshot,status)
   VALUES(2,k,k,e->>'title','APP_SCREEN_SINGLE','EXPLORE','CHAT_USER',sc,'{}','BORRADOR') RETURNING id INTO ord;
   INSERT INTO saly.creative_order_items(order_id,code,ordinal,kind,title,acceptance_json,context_json,status)
   VALUES(ord,k||'_SCREEN',1,'SCREEN',e->>'title',ac,cx,'PENDIENTE') RETURNING id INTO itm;
  END IF;
  IF EXISTS(SELECT 1 FROM saly.creative_render_authorizations_v1 WHERE order_id=ord)
  THEN RAISE EXCEPTION 'WEB_DRAFT_UNEXPECTED_RENDER_AUTH:%',k; END IF;
  out_rows:=out_rows||jsonb_build_array(jsonb_build_object('code',k,'order_id',ord,'item_id',itm,'status','BORRADOR','render_authorized',false));
 END LOOP;
 RETURN jsonb_build_object('schema','SALY_WEB_DRAFT_RECEIPT_V1','batch_key',p_manifest->>'batch_key','manifest_sha256',manifest_sha,
   'source_sha256',p_manifest->>'source_sha256','orders',out_rows,'count',jsonb_array_length(out_rows),'render_authorized',false);
END
$fn$;
REVOKE ALL ON FUNCTION public.lf_saly_creative_web_draft_create_v1(jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_saly_creative_web_draft_create_v1(jsonb) TO service_role;
