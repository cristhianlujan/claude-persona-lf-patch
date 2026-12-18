BEGIN;

-- Materialize only immutable, exploratory successors. No activation or production order changes.
DO $saly$
DECLARE
  project_id_value bigint;
  predecessor record;
  parent_ctx record;
  prior_history jsonb;
  after_history jsonb;
  ui_manifest jsonb;
  art_manifest jsonb;
  ui_id bigint;
  art_id bigint;
  ui_ctx bigint;
  art_ctx bigint;
  ui_sha text;
  art_sha text;
BEGIN
  SELECT id INTO STRICT project_id_value FROM saly.proyecto WHERE codigo='SALY-001';
  SELECT v.* INTO STRICT predecessor
  FROM visual.standard_versions v JOIN visual.standards s ON s.id=v.standard_id
  WHERE s.brand_code='SALY' AND s.standard_code='SALY_P4_MASTER_V046'
    AND v.version='0.4.7' AND v.state='CANDIDATE' AND v.kind='BRAND';
  IF predecessor.manifest_sha256 <> 'c29fdf65252b7ea8827e169aa01a3e786e825b6a2e3e999e49e4b8daf997c56e'
     OR predecessor.manifest_sha256 IS DISTINCT FROM encode(extensions.digest(predecessor.manifest_json::text,'sha256'),'hex') THEN
    RAISE EXCEPTION 'SALY_ADVERTISING_PREDECESSOR_DRIFT';
  END IF;
  SELECT c.* INTO STRICT parent_ctx FROM saly.creative_context_sets c
  WHERE c.project_id=project_id_value AND c.code='SALY_P4_CANDIDATE_CTX'
    AND c.version_label='0.4.7' AND c.mode='EXPLORE' AND c.state='DRAFT'
    AND c.provenance::jsonb->>'standard_version_id'=predecessor.id::text
    AND c.provenance::jsonb->>'manifest_sha256'=predecessor.manifest_sha256;
  IF (SELECT count(*) FROM saly.creative_context_tokens WHERE context_set_id=parent_ctx.id)<>2 THEN
    RAISE EXCEPTION 'SALY_ADVERTISING_ANCHOR_COUNT';
  END IF;
  IF (SELECT count(*) FROM saly.creative_context_tokens t
      JOIN saly.identity_versions v ON v.id=t.identity_version_id
      JOIN saly.identity_elements e ON e.id=v.element_id
      WHERE t.context_set_id=parent_ctx.id AND t.role='OFFICIAL'
        AND v.approval_status='APPROVED' AND e.project_id=project_id_value
        AND t.value_sha256=encode(extensions.digest(v.value_json::text,'sha256'),'hex')
        AND ((e.code='color.brand.primary' AND v.value_json->>'value'='#00C853')
          OR (e.code='color.action.primary.bg' AND v.value_json->>'value'='#008200')))<>2 THEN
    RAISE EXCEPTION 'SALY_ADVERTISING_ANCHOR_AUTHORITY';
  END IF;
  SELECT jsonb_build_object(
    'versions',(SELECT jsonb_agg(to_jsonb(v) ORDER BY id) FROM visual.standard_versions v),
    'contexts',(SELECT jsonb_agg(to_jsonb(c) ORDER BY id) FROM saly.creative_context_sets c),
    'links',(SELECT jsonb_agg(to_jsonb(t) ORDER BY context_set_id,identity_version_id) FROM saly.creative_context_tokens t),
    'orders',(SELECT jsonb_agg(to_jsonb(o) ORDER BY id) FROM saly.creative_orders o),
    'activations',(SELECT jsonb_agg(to_jsonb(a) ORDER BY id) FROM visual.standard_activations a))
  INTO prior_history;
  ui_manifest:=jsonb_set(predecessor.manifest_json,ARRAY['$extensions','saly.operational_ui'],
    '{"schema":"saly.operational_ui.v1","version":"0.4.8","parent":"0.4.7","scope":"CANDIDATE_NON_EFFECT","effect_authority":false,"responsive_channels":["MOBILE","WEB_B2B"],"fixed_artboards":["SLIDE","SOCIAL"],"min_width_css_px":320,"font_weight_max":700,"card_radius_px":14,"focus_ring_px":3,"min_target_px":44,"navigation":"LOCAL_DEMO_ONLY"}'::jsonb,true);
  art_manifest:=jsonb_set(jsonb_set(ui_manifest,ARRAY['$description'],
      to_jsonb('SALY v0.4.9 — candidate successor for advertising art direction'::text),false),ARRAY['$extensions','saly.advertising'],
    '{"schema":"saly.advertising_direction.v1","version":"0.4.9","parent":"0.4.8","scope":"CANDIDATE_NON_EFFECT","effect_authority":false,"channel":"SOCIAL","direction":{"code":"SALY_PUBLICIDAD_CURVAS_ORGANICAS_01","version":1,"state":"CANDIDATE","composition":"Formas orgánicas amplias en blanco y verde SALY, inspiradas en las curvas de la marca. Variar encuadre, posición, escala, silueta y composición según el mensaje.","photography":"Fotografía humana y natural; adaptar iluminación y temperatura al objetivo, conservar tonos naturales de piel.","color":"Verde SALY y blanco protagonistas; navy como contraste; lima eléctrico como acento preferente y secundarios según servicio.","cta":"Cuando sea pertinente, CTA lima eléctrico con texto navy; mantener verde acción y texto blanco como alternativa.","freedom":"Resolver cada pieza creativamente, sin copiar una plantilla. Mantener la dirección durante su vigencia y conservar versiones históricas."},"palette_roles":{"white":"core.canvas","tech":"core.surface","line":"core.border","ink":"core.ink","secondary":"core.secondary","brand":"core.anchor","cta":"core.cta","on_cta":"core.on_cta","lime":"campaign.lima_electrico","rewards_bg":"ecosystem.saly_rewards.surface","rewards_fg":"ecosystem.saly_rewards.icon","rewards_border":"ecosystem.saly_rewards.border","benefits_bg":"ecosystem.beneficios.surface","benefits_fg":"ecosystem.beneficios.icon","plus_bg":"ecosystem.saly_plus.surface","plus_fg":"ecosystem.saly_plus.icon","info_bg":"ecosystem.info.surface","info_fg":"ecosystem.info.icon"},"backdrop_roles":["white","tech","brand","plus_bg"],"cta_accent_roles":["lime","ink"]}'::jsonb,true);
  INSERT INTO visual.standard_versions(standard_id,brand_code,kind,version,parent_version_id,manifest_json,state)
  VALUES(predecessor.standard_id,'SALY','BRAND','0.4.8',predecessor.id,ui_manifest,'CANDIDATE')
  RETURNING id,manifest_sha256 INTO ui_id,ui_sha;
  INSERT INTO visual.standard_versions(standard_id,brand_code,kind,version,parent_version_id,manifest_json,state)
  VALUES(predecessor.standard_id,'SALY','BRAND','0.4.9',ui_id,art_manifest,'CANDIDATE')
  RETURNING id,manifest_sha256 INTO art_id,art_sha;
  IF ui_sha IS DISTINCT FROM encode(extensions.digest(ui_manifest::text,'sha256'),'hex')
     OR art_sha IS DISTINCT FROM encode(extensions.digest(art_manifest::text,'sha256'),'hex')
     OR ui_sha=predecessor.manifest_sha256 OR art_sha=ui_sha THEN
    RAISE EXCEPTION 'SALY_ADVERTISING_SUCCESSOR_HASH';
  END IF;
  INSERT INTO saly.creative_context_sets(project_id,code,version_label,mode,state,provenance)
  VALUES(project_id_value,'SALY_P4_CANDIDATE_CTX','0.4.8','EXPLORE','DRAFT',
    jsonb_build_object('standard_version_id',ui_id,'manifest_sha256',ui_sha,'scope','PUBLIC_SOURCE_SANDBOX_NON_EFFECT')::text)
  RETURNING id INTO ui_ctx;
  INSERT INTO saly.creative_context_sets(project_id,code,version_label,mode,state,provenance)
  VALUES(project_id_value,'SALY_P4_CANDIDATE_CTX','0.4.9','EXPLORE','DRAFT',
    jsonb_build_object('standard_version_id',art_id,'manifest_sha256',art_sha,'scope','PUBLIC_SOURCE_SANDBOX_NON_EFFECT')::text)
  RETURNING id INTO art_ctx;
  INSERT INTO saly.creative_context_tokens(context_set_id,identity_version_id,role,value_sha256)
  SELECT c.id,t.identity_version_id,t.role,t.value_sha256
  FROM (VALUES (ui_ctx),(art_ctx)) c(id) CROSS JOIN saly.creative_context_tokens t
  WHERE t.context_set_id=parent_ctx.id AND t.role='OFFICIAL';
  IF (SELECT count(*) FROM saly.creative_context_tokens WHERE context_set_id=ui_ctx)<>2
    OR (SELECT count(*) FROM saly.creative_context_tokens WHERE context_set_id=art_ctx)<>2 THEN
    RAISE EXCEPTION 'SALY_ADVERTISING_SUCCESSOR_ANCHOR_COUNT';
  END IF;
  SELECT jsonb_build_object(
    'versions',(SELECT jsonb_agg(to_jsonb(v) ORDER BY id) FROM visual.standard_versions v WHERE id NOT IN (ui_id,art_id)),
    'contexts',(SELECT jsonb_agg(to_jsonb(c) ORDER BY id) FROM saly.creative_context_sets c WHERE id NOT IN (ui_ctx,art_ctx)),
    'links',(SELECT jsonb_agg(to_jsonb(t) ORDER BY context_set_id,identity_version_id) FROM saly.creative_context_tokens t WHERE context_set_id NOT IN (ui_ctx,art_ctx)),
    'orders',(SELECT jsonb_agg(to_jsonb(o) ORDER BY id) FROM saly.creative_orders o),
    'activations',(SELECT jsonb_agg(to_jsonb(a) ORDER BY id) FROM visual.standard_activations a))
  INTO after_history;
  IF prior_history IS DISTINCT FROM after_history THEN
    RAISE EXCEPTION 'SALY_ADVERTISING_HISTORY_DRIFT';
  END IF;
END $saly$;

COMMIT;
