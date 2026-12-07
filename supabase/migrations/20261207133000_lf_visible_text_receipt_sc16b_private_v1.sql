-- SC16B LF: prepare only. No asset upload, no production data mutation in migration.
-- Existing owner OIDC gateway is the only transport. The source is the exact approved
-- decision 114, screen 57, screenshot 52, A_NORMAL. No general storage proxy.
BEGIN;
CREATE FUNCTION public.lf_ui_visible_text_lf_context_v1(p_artifact_id bigint)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'pg_catalog','public','lf_ops','storage','extensions'
AS $lfcontext$
DECLARE a lf_ops.pantalla_artefactos%ROWTYPE; p lf_ops.pantallas%ROWTYPE;
 d public.lf_decisiones_gov%ROWTYPE; v_path text; v_spec jsonb; v_items jsonb;
 v_width integer; v_height integer;
BEGIN
 IF p_artifact_id IS DISTINCT FROM 52 THEN RAISE EXCEPTION 'SC16B_LF_SCOPE_INVALID'; END IF;
 SELECT * INTO a FROM lf_ops.pantalla_artefactos WHERE id=52 AND pantalla_id=57 AND is_current
 AND status='VIGENTE' AND artifact_type='SCREENSHOT' AND access_level='PRIVATE';
 IF NOT FOUND OR a.storage_metadata->>'state_variant' IS DISTINCT FROM 'A_NORMAL'
 OR a.storage_metadata->'owner_approved' IS DISTINCT FROM 'true'::jsonb
 OR coalesce(a.checksum_sha256,'') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'SC16B_LF_SOURCE_INVALID'; END IF;
 SELECT * INTO p FROM lf_ops.pantallas WHERE id=57 AND codigo='ONB_004' AND version='v0.4' AND activa AND source_decision_number=114;
 IF NOT FOUND THEN RAISE EXCEPTION 'SC16B_LF_SCREEN_REVISION_INVALID'; END IF;
 SELECT * INTO d FROM public.lf_decisiones_gov WHERE decision_number=114 AND estado_normalizado='VIGENTE'
 AND raw_payload->>'screen'='ONB_004' AND raw_payload->>'version'='v0.4' AND raw_payload->'owner_approved'='true'::jsonb;
 IF NOT FOUND OR NOT coalesce(d.raw_payload->'artifacts' @> jsonb_build_array(a.storage_metadata->>'drive_file_id'),false)
 THEN RAISE EXCEPTION 'SC16B_LF_DECISION_INVALID'; END IF;
 IF a.storage_metadata->>'raster_width_px' IS DISTINCT FROM '1586' OR a.storage_metadata->>'raster_height_px' IS DISTINCT FROM '992'
 THEN RAISE EXCEPTION 'SC16B_LF_GEOMETRY_INVALID'; END IF;
 v_width:=1586; v_height:=992;
 IF a.storage_provider='SUPABASE_STORAGE' AND a.storage_bucket='lf-operational-assets' THEN
  v_path:=a.storage_object_path;
 ELSIF a.storage_provider='GOOGLE_DRIVE' THEN
  v_path:='screens/client/onboarding/ONB_004/DESKTOP/'||a.checksum_sha256||'.png';
 ELSE RAISE EXCEPTION 'SC16B_LF_STORAGE_SOURCE_INVALID'; END IF;
 IF v_path IS NULL OR v_path !~ '^screens/client/onboarding/ONB_004/DESKTOP/[A-Za-z0-9._-]+\.png$'
 OR NOT EXISTS(SELECT 1 FROM storage.buckets WHERE id='lf-operational-assets' AND NOT public)
 OR NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='lf-operational-assets' AND name=v_path)
 THEN RAISE EXCEPTION 'SC16B_LF_PRIVATE_STORAGE_OBJECT_REQUIRED'; END IF;
 -- Expected values derive independently from authoritative UI records, never from OCR.
 -- Candidate links are optional visual copy (not legal/runtime approval). Empty-field
 -- placeholders are optional; the approved normal state requires no validation messages.
 WITH element_map(id,region,prefix,required) AS (VALUES
 (78,'help','label:',false),(81,'heading','copy:',true),(82,'subtitle','copy:',true),
 (92,'cta','label:',true),(94,'privacy','label:',false),(95,'footer_terms','label:',false),
 (96,'copyright','copy:',true)),
 elements AS (
 SELECT m.region,substring(r.value from length(m.prefix)+1) txt,m.required,
  'supabase://lf_ops/pantalla_elementos/'||e.element_id source_ref
 FROM element_map m JOIN lf_ops.pantalla_elementos e ON e.element_id=m.id AND e.pantalla_id=57
 CROSS JOIN LATERAL jsonb_array_elements_text(e.source_refs) r(value)
 WHERE (e.status='VIGENTE' OR (NOT m.required AND e.status='CANDIDATO')) AND left(r.value,length(m.prefix))=m.prefix
 ), fields AS (
 SELECT x.region,x.txt,x.required,'supabase://lf_ops/campos_pantallas/'||f.id source_ref
 FROM lf_ops.campos_pantallas f CROSS JOIN LATERAL (VALUES
 (CASE f.id WHEN 266 THEN 'name_label' WHEN 267 THEN 'email_label' WHEN 268 THEN 'terms' WHEN 269 THEN 'marketing' END,f.label_visible,true),
 (CASE f.id WHEN 266 THEN 'name_placeholder' WHEN 267 THEN 'email_placeholder' END,f.placeholder,false)
 ) x(region,txt,required)
 WHERE f.pantalla_id=57 AND f.id IN (266,267,268,269) AND f.visibility_mode='VISIBLE' AND x.region IS NOT NULL
 ), all_items AS (
 SELECT * FROM elements UNION ALL SELECT * FROM fields
 UNION ALL SELECT 'step',substring(r.descripcion from 'etiqueta ([^,]+) y cuatro segmentos'),true,'supabase://lf_ops/reglas/579'
 FROM lf_ops.v_reglas_compat_v1 r WHERE r.id=579 AND r.codigo='REG_ONB004_STEPPER_4_001' AND r.estado='VIGENTE'
 UNION ALL SELECT 'brand',regexp_replace(txt,'^©[[:space:]]+[0-9]{4}[[:space:]]+',''),true,source_ref FROM elements WHERE region='copyright'
 )
 SELECT jsonb_agg(jsonb_build_object('id',region,'region',region,'text',txt,'required',required,'source_ref',source_ref) ORDER BY region)
 INTO v_items FROM all_items WHERE nullif(btrim(txt),'') IS NOT NULL;
 IF jsonb_array_length(coalesce(v_items,'[]'))<>15
 OR (SELECT count(DISTINCT x->>'region') FROM jsonb_array_elements(v_items) x)<>15
 THEN RAISE EXCEPTION 'SC16B_LF_EXPECTED_SOURCE_INCOMPLETE'; END IF;
 v_spec:=jsonb_build_object('business','LF','screen','ONB_004','screen_version','v0.4','state','A_NORMAL','current',true,
 'ref','supabase://public/lf_decisiones_gov/114#ONB_004:v0.4:A_NORMAL','normalization','EXACT','items',v_items);
 v_spec:=v_spec||jsonb_build_object('revision',encode(extensions.digest(convert_to(v_spec::text,'UTF8'),'sha256'),'hex'));
 RETURN jsonb_build_object('artifact_id',52,'bucket','lf-operational-assets','path',v_path,'spec',v_spec,
 'image',jsonb_build_object('business','LF','screen','ONB_004','state','A_NORMAL','ref','supabase://lf_ops/pantalla_artefactos/52',
 'sha256',a.checksum_sha256,'width',v_width,'height',v_height));
END $lfcontext$;

CREATE FUNCTION public.lf_ui_visible_text_lf_record_v1(p_artifact_id bigint,p_packet jsonb,p_computed_sha256 text,p_workflow_run_id text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'pg_catalog','public','lf_ops','extensions'
AS $lfrecord$
DECLARE ctx jsonb; a lf_ops.pantalla_artefactos%ROWTYPE; o jsonb; ob jsonb; bb jsonb; h text; w integer; ht integer; v_ref text;
BEGIN
 IF p_artifact_id IS DISTINCT FROM 52 OR coalesce(p_workflow_run_id,'') !~ '^[1-9][0-9]{0,19}$' THEN RAISE EXCEPTION 'SC16B_LF_SCOPE_INVALID'; END IF;
 SELECT * INTO a FROM lf_ops.pantalla_artefactos WHERE id=52 FOR UPDATE;
 ctx:=public.lf_ui_visible_text_lf_context_v1(p_artifact_id); h:=ctx#>>'{image,sha256}'; w:=(ctx#>>'{image,width}')::integer; ht:=(ctx#>>'{image,height}')::integer;
 IF p_computed_sha256 IS DISTINCT FROM h OR p_packet->'image' IS DISTINCT FROM ctx->'image'
 OR p_packet->'spec' IS DISTINCT FROM ctx->'spec' OR jsonb_typeof(p_packet) IS DISTINCT FROM 'object'
 OR (SELECT count(*) FROM jsonb_object_keys(p_packet))<>3 THEN RAISE EXCEPTION 'SC16B_LF_SOURCE_BINDING_INVALID'; END IF;
 o:=p_packet->'ocr'; v_ref:='ocr://lf/tesseract/'||h;
 IF jsonb_typeof(o) IS DISTINCT FROM 'object' OR o->>'business' IS DISTINCT FROM 'LF'
 OR o->>'image_sha256' IS DISTINCT FROM h OR o->>'coverage' IS DISTINCT FROM 'FULL'
 OR o->>'method' IS DISTINCT FROM 'TESSERACT_FULL_RASTER_PSM11_AND_PSM3_V1'
 OR o->'scanned_bounds' IS DISTINCT FROM jsonb_build_array(0,0,w,ht)
 OR coalesce(o->>'raw_tsv_sha256','') !~ '^[0-9a-f]{64}$' OR coalesce(o->>'secondary_tsv_sha256','') !~ '^[0-9a-f]{64}$'
 OR o->>'ref' IS DISTINCT FROM v_ref||'/'||(o->>'raw_tsv_sha256')
 OR o->>'coverage_ref' IS DISTINCT FROM 'ocr://lf/full-raster/'||h||'/'||(o->>'raw_tsv_sha256')||'/'||(o->>'secondary_tsv_sha256')
 OR jsonb_typeof(o->'items') IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'SC16B_LF_OCR_EVIDENCE_INVALID'; END IF;
 FOR ob IN SELECT value FROM jsonb_array_elements(o->'items') LOOP
  bb:=ob->'bbox';
  IF jsonb_typeof(ob) IS DISTINCT FROM 'object' OR nullif(btrim(ob->>'id'),'') IS NULL
  OR nullif(btrim(ob->>'region'),'') IS NULL OR nullif(btrim(ob->>'raw'),'') IS NULL
  OR ob->>'ref' IS DISTINCT FROM v_ref||'/'||(ob->>'id') OR coalesce(ob->>'certainty','') NOT IN ('CONFIRMED','UNCERTAIN')
  OR jsonb_typeof(bb) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'SC16B_LF_OCR_ITEM_INVALID'; END IF;
  IF jsonb_array_length(bb)<>4 OR EXISTS(SELECT 1 FROM jsonb_array_elements(bb) z WHERE jsonb_typeof(z)<>'number' OR z::text !~ '^(0|[1-9][0-9]{0,8})$')
  THEN RAISE EXCEPTION 'SC16B_LF_OCR_BBOX_INVALID'; END IF;
  IF (bb->>2)::numeric<=0 OR (bb->>3)::numeric<=0 OR (bb->>0)::numeric+(bb->>2)::numeric>w OR (bb->>1)::numeric+(bb->>3)::numeric>ht
  THEN RAISE EXCEPTION 'SC16B_LF_OCR_BBOX_INVALID'; END IF;
 END LOOP;
 IF (SELECT count(DISTINCT x->>'id') FROM jsonb_array_elements(o->'items') x)<>jsonb_array_length(o->'items')
 OR (SELECT count(DISTINCT x->>'ref') FROM jsonb_array_elements(o->'items') x)<>jsonb_array_length(o->'items')
 THEN RAISE EXCEPTION 'SC16B_LF_OCR_DUPLICATE_IDENTITY'; END IF;
 IF a.storage_metadata ? 'visible_text_check' AND a.storage_metadata->'visible_text_check' IS DISTINCT FROM p_packet
 THEN RAISE EXCEPTION 'SC16B_LF_RECEIPT_ALREADY_EXISTS'; END IF;
 IF NOT a.storage_metadata ? 'visible_text_check' THEN
 UPDATE lf_ops.pantalla_artefactos SET storage_metadata=storage_metadata||jsonb_build_object('visible_text_check',p_packet,
 'visible_text_check_provenance',jsonb_build_object('workflow_run_id',p_workflow_run_id,'storage_bucket',ctx->>'bucket','storage_path',ctx->>'path','decision_number',114))
 WHERE id=52;
 END IF;
 RETURN jsonb_build_object('artifact_id',52,'status','RECORDED','coverage','FULL','sha256',h,'item_count',jsonb_array_length(o->'items'),
 'spec_revision',ctx#>>'{spec,revision}');
END $lfrecord$;
REVOKE ALL ON FUNCTION public.lf_ui_visible_text_lf_context_v1(bigint),public.lf_ui_visible_text_lf_record_v1(bigint,jsonb,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_ui_visible_text_lf_context_v1(bigint),public.lf_ui_visible_text_lf_record_v1(bigint,jsonb,text,text) TO service_role;
COMMIT;
