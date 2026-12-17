-- SC-16: explicit owner authorization 2026-12-07. READ_ONLY; no child execution change.
-- Source packets are persisted by the existing producer, never accepted from caller JSON.
-- LF: current screenshot metadata; SALY: exact render receipt and sealed order copy.
-- A source packet is not yet present in production; absence fails closed, not a fake PASS.
BEGIN;
DO $guard$
BEGIN
 IF to_regprocedure('public.lf_skill_h_ui_visible_text_check_v1(jsonb)') IS NOT NULL
 OR EXISTS(SELECT 1 FROM public.lf_skill_catalog_v1 WHERE skill_code='UI_VISIBLE_TEXT_CHECK')
 OR EXISTS(SELECT 1 FROM public.lf_skill_selection_registry_v1 WHERE skill_code='UI_VISIBLE_TEXT_CHECK')
 OR EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 WHERE skill_code='UI_VISIBLE_TEXT_CHECK')
 THEN RAISE EXCEPTION 'SC16_REGISTRATION_ALREADY_EXISTS'; END IF;
END $guard$;

CREATE FUNCTION public.lf_skill_h_ui_visible_text_check_v1(p_input jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'pg_catalog','public','extensions'
AS $handler$
DECLARE
 e public.lf_operation_execution%ROWTYPE;
 h jsonb; b text; loc text[]; source_id bigint; screen text; state_code text;
 packet jsonb; s jsonb; i jsonb; o jsonb; copy_source jsonb;
 src_hash text; src_revision text; src_ref text; screen_version text;
 w numeric; ht numeric; a jsonb; ob jsonb; matches jsonb; box jsonb;
 findings jsonb:='[]'; refs jsonb; why text; verdict text; v_norm text;
 expected_items jsonb; stored_receipt jsonb; order_key bigint;
BEGIN
 -- R01/R07: real parent and exact selection, not caller-declared scope.
 IF jsonb_typeof(p_input) IS DISTINCT FROM 'object'
 OR nullif(btrim(p_input->>'execution_id'),'') IS NULL THEN
  RETURN jsonb_build_object('status','BLOCKED','verdict','BLOCKED','blocking_code','BLOCKED_SCOPE_OR_AUTHORITY');
 END IF;
 SELECT * INTO e FROM public.lf_operation_execution
 WHERE execution_id=p_input->>'execution_id' AND operation_code='EJECUCION_PERFIL_LF'
 AND target_code='PERFIL-UI-ARCHITECT' AND status='IN_PROGRESS';
 IF NOT FOUND THEN RETURN jsonb_build_object('status','BLOCKED','verdict','BLOCKED','blocking_code','BLOCKED_SCOPE_OR_AUTHORITY'); END IF;
 h:=e.manifest->'router_profile_handoff'; b:=h->>'business';
 IF jsonb_typeof(h) IS DISTINCT FROM 'object' OR coalesce(b,'') NOT IN ('LF','SALY')
 OR coalesce(h->>'channel','') NOT IN ('PRODUCTO','PROGRAMACION')
 OR h->>'profile_code' IS DISTINCT FROM 'PERFIL-UI-ARCHITECT'
 OR h->>'operation_code' IS DISTINCT FROM 'EJECUCION_PERFIL_LF'
 OR h->'effect_authority' IS DISTINCT FROM 'false'::jsonb
 OR nullif(h->>'literal_request','') IS NULL
 OR e.request_sha256 IS DISTINCT FROM encode(extensions.digest(convert_to(h->>'literal_request','UTF8'),'sha256'),'hex')
 OR NOT coalesce(e.manifest#>'{skill_selection_readback,selected_skill_codes}' @> '["UI_VISIBLE_TEXT_CHECK"]'::jsonb,false)
 OR e.manifest#>>'{skill_selection_readback,source}' IS DISTINCT FROM 'OFFICIAL_SKILL_POLICY_CURRENT_RUN'
 THEN RETURN jsonb_build_object('status','BLOCKED','verdict','BLOCKED','blocking_code','BLOCKED_SCOPE_OR_AUTHORITY'); END IF;
 -- Source locator is bound to the literal request. No arbitrary data or business switch.
 IF (SELECT count(*) FROM regexp_matches(h->>'literal_request','UI_TEXT_SOURCE=(LF|SALY):([1-9][0-9]{0,17}):([A-Za-z0-9_-]+):([A-Za-z0-9_-]+)','g'))<>1 THEN
  RETURN jsonb_build_object('status','BLOCKED','verdict','BLOCKED','blocking_code','BLOCKED_EXPECTED_SOURCE');
 END IF;
 loc:=regexp_match(h->>'literal_request','UI_TEXT_SOURCE=(LF|SALY):([1-9][0-9]{0,17}):([A-Za-z0-9_-]+):([A-Za-z0-9_-]+)');
 IF loc[1] IS DISTINCT FROM b THEN RETURN jsonb_build_object('status','BLOCKED','verdict','BLOCKED','blocking_code','BLOCKED_SCOPE_OR_AUTHORITY'); END IF;
 source_id:=loc[2]::bigint; screen:=loc[3]; state_code:=loc[4];
 -- R02/R03: independent authoritative expected source and exact stored image.
 IF b='LF' THEN
  SELECT a.storage_metadata->'visible_text_check',a.checksum_sha256,p.version,
         'supabase://lf_ops/pantalla_artefactos/'||a.id
    INTO packet,src_hash,screen_version,src_ref
  FROM lf_ops.pantalla_artefactos a JOIN lf_ops.pantallas p ON p.id=a.pantalla_id
  WHERE a.id=source_id AND p.codigo=screen AND p.activa AND a.is_current
    AND a.status='VIGENTE' AND a.artifact_type='SCREENSHOT';
  IF NOT FOUND OR packet#>>'{spec,screen_version}' IS DISTINCT FROM screen_version
    OR packet#>>'{spec,ref}' IS NULL THEN
   RETURN jsonb_build_object('status','BLOCKED','verdict','BLOCKED','blocking_code','BLOCKED_EXPECTED_SOURCE');
  END IF;
  s:=packet->'spec';
  src_revision:=encode(extensions.digest(convert_to((s-'revision')::text,'UTF8'),'sha256'),'hex');
 ELSE
  SELECT r.render_receipt,r.png_sha256,r.spec_sha256,c.copy,r.order_id,r.width,r.height,
         'supabase://saly/creative_renders_v1/'||r.id
    INTO stored_receipt,src_hash,src_revision,copy_source,order_key,w,ht,src_ref
  FROM saly.creative_renders_v1 r
  JOIN saly.creative_orders ord ON ord.id=r.order_id
  JOIN saly.proyecto p ON p.id=ord.project_id
  JOIN saly.creative_render_copy_v1 c ON c.order_id=r.order_id
  WHERE r.id=source_id AND r.layout=screen AND p.codigo='SALY-001';
  IF NOT FOUND OR jsonb_typeof(copy_source) IS DISTINCT FROM 'object' OR copy_source='{}'::jsonb
    OR EXISTS(SELECT 1 FROM jsonb_each(copy_source) x WHERE jsonb_typeof(x.value)<>'string')
  THEN RETURN jsonb_build_object('status','BLOCKED','verdict','BLOCKED','blocking_code','BLOCKED_EXPECTED_SOURCE'); END IF;
  packet:=stored_receipt->'visible_text_check';
  IF packet->>'copy_sha256' IS DISTINCT FROM encode(extensions.digest(convert_to(copy_source::text,'UTF8'),'sha256'),'hex')
   OR packet#>>'{spec,revision}' IS DISTINCT FROM src_revision
   OR packet#>>'{spec,state}' IS DISTINCT FROM state_code
  THEN RETURN jsonb_build_object('status','BLOCKED','verdict','BLOCKED','blocking_code','BLOCKED_EXPECTED_SOURCE'); END IF;
  SELECT jsonb_agg(jsonb_build_object('id',key,'region',key,'text',value,'required',true) ORDER BY key)
    INTO expected_items FROM jsonb_each_text(copy_source);
  s:=jsonb_build_object('business',b,'screen',screen,'state',state_code,'current',true,
    'ref','supabase://saly/creative_render_copy_v1/'||order_key,'revision',src_revision,'normalization','EXACT','items',expected_items);
 END IF;
 i:=packet->'image'; o:=packet->'ocr';
 refs:=jsonb_build_object('parent',e.execution_id,'spec',s->>'ref','image',src_ref,'ocr',o->>'ref');
 v_norm:=s->>'normalization';
 IF jsonb_typeof(s) IS DISTINCT FROM 'object' OR s->>'business' IS DISTINCT FROM b
 OR s->>'screen' IS DISTINCT FROM screen OR s->>'state' IS DISTINCT FROM state_code
 OR s->'current' IS DISTINCT FROM 'true'::jsonb OR nullif(btrim(s->>'ref'),'') IS NULL
 OR coalesce(s->>'revision','') !~ '^[a-f0-9]{64}$' OR s->>'revision' IS DISTINCT FROM src_revision
 OR coalesce(v_norm,'') NOT IN ('EXACT','NFC') OR jsonb_typeof(s->'items') IS DISTINCT FROM 'array'
 THEN RETURN jsonb_build_object('status','BLOCKED','verdict','BLOCKED','blocking_code','BLOCKED_EXPECTED_SOURCE','source_refs',refs); END IF;
 IF jsonb_array_length(s->'items')=0 OR EXISTS(
  SELECT 1 FROM jsonb_array_elements(s->'items') x WHERE jsonb_typeof(x) IS DISTINCT FROM 'object'
  OR jsonb_typeof(x->'id') IS DISTINCT FROM 'string' OR nullif(btrim(x->>'id'),'') IS NULL
  OR jsonb_typeof(x->'region') IS DISTINCT FROM 'string' OR nullif(btrim(x->>'region'),'') IS NULL
  OR jsonb_typeof(x->'text') IS DISTINCT FROM 'string' OR nullif(btrim(x->>'text'),'') IS NULL
  OR jsonb_typeof(x->'required') IS DISTINCT FROM 'boolean')
 OR (SELECT count(DISTINCT x->>'id') FROM jsonb_array_elements(s->'items') x)<>jsonb_array_length(s->'items')
 OR (SELECT count(DISTINCT x->>'region') FROM jsonb_array_elements(s->'items') x)<>jsonb_array_length(s->'items')
 THEN RETURN jsonb_build_object('status','BLOCKED','verdict','BLOCKED','blocking_code','BLOCKED_EXPECTED_SOURCE','source_refs',refs); END IF;
 -- R03/R05: full independent observation, not expected-driven crops; no OCR engine here.
 IF jsonb_typeof(i) IS DISTINCT FROM 'object' OR jsonb_typeof(o) IS DISTINCT FROM 'object'
 OR i->>'business' IS DISTINCT FROM b OR o->>'business' IS DISTINCT FROM b
 OR i->>'screen' IS DISTINCT FROM screen OR i->>'state' IS DISTINCT FROM state_code
 OR i->>'ref' IS DISTINCT FROM src_ref OR coalesce(src_hash,'') !~ '^[a-f0-9]{64}$'
 OR i->>'sha256' IS DISTINCT FROM src_hash OR o->>'image_sha256' IS DISTINCT FROM src_hash
 OR jsonb_typeof(i->'width') IS DISTINCT FROM 'number' OR jsonb_typeof(i->'height') IS DISTINCT FROM 'number'
 OR coalesce(i->>'width','') !~ '^[1-9][0-9]{0,8}$' OR coalesce(i->>'height','') !~ '^[1-9][0-9]{0,8}$'
 OR o->>'coverage' IS DISTINCT FROM 'FULL' OR nullif(btrim(o->>'coverage_ref'),'') IS NULL
 OR nullif(btrim(o->>'ref'),'') IS NULL OR nullif(btrim(o->>'method'),'') IS NULL
 OR jsonb_typeof(o->'items') IS DISTINCT FROM 'array'
 THEN RETURN jsonb_build_object('status','BLOCKED','verdict','BLOCKED','blocking_code','BLOCKED_OCR_EVIDENCE','source_refs',refs); END IF;
 IF b='SALY' AND ((i->>'width')::numeric IS DISTINCT FROM w OR (i->>'height')::numeric IS DISTINCT FROM ht) THEN
  RETURN jsonb_build_object('status','BLOCKED','verdict','BLOCKED','blocking_code','BLOCKED_OCR_EVIDENCE','source_refs',refs);
 END IF;
 w:=(i->>'width')::numeric; ht:=(i->>'height')::numeric;
 FOR ob IN SELECT value FROM jsonb_array_elements(o->'items') LOOP
  IF jsonb_typeof(ob) IS DISTINCT FROM 'object'
  OR jsonb_typeof(ob->'id') IS DISTINCT FROM 'string' OR nullif(btrim(ob->>'id'),'') IS NULL
  OR jsonb_typeof(ob->'region') IS DISTINCT FROM 'string' OR nullif(btrim(ob->>'region'),'') IS NULL
  OR jsonb_typeof(ob->'raw') IS DISTINCT FROM 'string' OR nullif(btrim(ob->>'raw'),'') IS NULL
  OR jsonb_typeof(ob->'ref') IS DISTINCT FROM 'string' OR nullif(btrim(ob->>'ref'),'') IS NULL
  OR coalesce(ob->>'certainty','') NOT IN ('CONFIRMED','UNCERTAIN')
  OR jsonb_typeof(ob->'bbox') IS DISTINCT FROM 'array'
  THEN RETURN jsonb_build_object('status','BLOCKED','verdict','BLOCKED','blocking_code','BLOCKED_OCR_EVIDENCE','source_refs',refs); END IF;
  box:=ob->'bbox';
  IF jsonb_array_length(box)<>4 OR EXISTS(SELECT 1 FROM jsonb_array_elements(box) z WHERE jsonb_typeof(z)<>'number' OR z::text !~ '^(0|[1-9][0-9]{0,8})$')
  THEN RETURN jsonb_build_object('status','BLOCKED','verdict','BLOCKED','blocking_code','BLOCKED_OCR_EVIDENCE','source_refs',refs); END IF;
  IF (box->>2)::numeric<=0 OR (box->>3)::numeric<=0
   OR (box->>0)::numeric+(box->>2)::numeric>w OR (box->>1)::numeric+(box->>3)::numeric>ht
  THEN RETURN jsonb_build_object('status','BLOCKED','verdict','BLOCKED','blocking_code','BLOCKED_OCR_EVIDENCE','source_refs',refs); END IF;
 END LOOP;
 IF (SELECT count(DISTINCT x->>'id') FROM jsonb_array_elements(o->'items') x)<>jsonb_array_length(o->'items')
 OR (SELECT count(DISTINCT x->>'ref') FROM jsonb_array_elements(o->'items') x)<>jsonb_array_length(o->'items')
 THEN RETURN jsonb_build_object('status','BLOCKED','verdict','BLOCKED','blocking_code','BLOCKED_OCR_EVIDENCE','source_refs',refs); END IF;
 -- R04/R06: precedence identical to published comparator.
 SELECT coalesce(jsonb_agg(jsonb_build_object('kind','UNCERTAIN','observed_id',x->>'id','observed_ref',x->>'ref','observed',x->>'raw')),'[]'::jsonb)
 INTO findings FROM jsonb_array_elements(o->'items') x WHERE x->>'certainty'='UNCERTAIN';
 IF jsonb_array_length(findings)>0 THEN verdict:='REVIEW'; why:='AMBIGUOUS_OCR';
 ELSE
  FOR a IN SELECT value FROM jsonb_array_elements(s->'items') LOOP
   SELECT coalesce(jsonb_agg(x),'[]'::jsonb) INTO matches FROM jsonb_array_elements(o->'items') x
    WHERE (x->>'region') COLLATE "C"=(a->>'region') COLLATE "C";
   IF jsonb_array_length(matches)=0 THEN
    IF a->'required'='true'::jsonb THEN findings:=findings||jsonb_build_array(jsonb_build_object('kind','MISSING','expected_id',a->>'id','expected',a->>'text','expected_ref',s->>'ref','region',a->>'region','coverage_ref',o->>'coverage_ref')); END IF;
   ELSIF jsonb_array_length(matches)>1 THEN
    findings:=findings||jsonb_build_array(jsonb_build_object('kind','DUPLICATE','expected_id',a->>'id','expected_ref',s->>'ref','region',a->>'region','observed_refs',(SELECT jsonb_agg(x->>'ref') FROM jsonb_array_elements(matches) x)));
   ELSE
    ob:=matches->0;
    IF (CASE WHEN v_norm='NFC' THEN normalize(a->>'text',NFC) ELSE a->>'text' END) COLLATE "C"
       IS DISTINCT FROM (CASE WHEN v_norm='NFC' THEN normalize(ob->>'raw',NFC) ELSE ob->>'raw' END) COLLATE "C"
    THEN findings:=findings||jsonb_build_array(jsonb_build_object('kind','MISMATCH','expected_id',a->>'id','expected',a->>'text','expected_ref',s->>'ref','observed_id',ob->>'id','observed',ob->>'raw','observed_ref',ob->>'ref','region',a->>'region','bbox',ob->'bbox')); END IF;
   END IF;
  END LOOP;
  FOR ob IN SELECT value FROM jsonb_array_elements(o->'items') LOOP
   IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(s->'items') x WHERE (x->>'region') COLLATE "C"=(ob->>'region') COLLATE "C") THEN
    findings:=findings||jsonb_build_array(jsonb_build_object('kind','EXTRA','observed_id',ob->>'id','observed',ob->>'raw','observed_ref',ob->>'ref','region',ob->>'region','bbox',ob->'bbox'));
   END IF;
  END LOOP;
  IF jsonb_array_length(findings)>0 THEN verdict:='FAIL'; why:='VISIBLE_TEXT_DIFFERENCES';
  ELSE verdict:='PASS'; why:='VISIBLE_TEXT_CONFORMANT'; END IF;
 END IF;
 -- R07/R08: diagnostic only. Official invoker writes receipt; native profile judges
 -- the frozen diagnostic separately, no claim of a second judge execution here.
 RETURN jsonb_build_object('status','COMPLETED','schema_version','UI_VISIBLE_TEXT_CHECK_OUTPUT_V1',
  'skill_code','UI_VISIBLE_TEXT_CHECK','verdict',verdict,'code',why,'findings',findings,
  'source_refs',refs,'image_sha256',src_hash,'spec_revision',src_revision,
  'coverage_ref',o->>'coverage_ref','effect_authority',false,'write_performed',false,
  'native_judge_required',true,'runtime_invoked',true,'simulated',false);
END $handler$;
REVOKE ALL ON FUNCTION public.lf_skill_h_ui_visible_text_check_v1(jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_skill_h_ui_visible_text_check_v1(jsonb) TO service_role;

INSERT INTO public.lf_skill_catalog_v1(skill_code,description,required_operation,handler_fn,effect,input_required,status)
VALUES('UI_VISIBLE_TEXT_CHECK','Comparación literal de especificación vigente y OCR integral persistido, diagnóstico LF/SALY','EJECUCION_PERFIL_LF','lf_skill_h_ui_visible_text_check_v1','READ_ONLY',ARRAY['execution_id'],'READY');
INSERT INTO public.lf_skill_selection_registry_v1(skill_code,descriptor,source_kind,source_ref,source_revision,descriptor_status)
VALUES('UI_VISIBLE_TEXT_CHECK',jsonb_build_object('schema_version','LF_SKILL_SELECTION_DESCRIPTOR_V1',
 'description','Verificar texto visible real contra especificación vigente para pantalla y estado exactos; diferencias localizadas.',
 'selection_evidence',jsonb_build_array(
 jsonb_build_object('kind','PURPOSE','value','Comparar textos esperados y OCR existente; identificar ausencias, extras, duplicados y diferencias literales.','source_section','Purpose'),
 jsonb_build_object('kind','ACTIVATION','value','RUN UI Architect activo y selección oficial, especificación y OCR de cobertura integral ligados a la imagen. Localizador literal UI_TEXT_SOURCE=LF|SALY:id:screen:state.','source_section','Activation'),
 jsonb_build_object('kind','BOUNDARY','value','Solo lectura, sin render, modificación, aprobación, promoción ni fuentes cruzadas.','source_section','Boundary'))),
 'GITHUB_SKILL','github://cristhianlujan/claude-persona-lf-patch/skills/ui_visible_text_check/SKILL.md','gitblob:b562db9dc27a4a710474b963b848ddac06d33c8d','CURRENT');
INSERT INTO public.lf_skill_selector_policy_v1(profile_code,skill_code,channels,required_operation,allowed_effects,selection_mode,enabled,applicability_contract,policy_evidence_ref,owner_decision_required)
VALUES('PERFIL-UI-ARCHITECT','UI_VISIBLE_TEXT_CHECK',ARRAY['PRODUCTO','PROGRAMACION'],'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'SEMANTIC_OPTIONAL',true,
 '{"evaluation":"PARENT_RUN_BUSINESS_EXACT","selection_businesses":["LF","SALY"],"only_if_applicable":false,"scope_evidence":"RUN_MANIFEST_ROUTER_PROFILE_HANDOFF","effect_authority":false}',
 'owner://lf/2026-12-07/sc16-ui-visible-text-check-authorized',false);
DO $postflight$
BEGIN
 IF (SELECT count(*) FROM public.lf_skill_catalog_v1 WHERE skill_code='UI_VISIBLE_TEXT_CHECK' AND status='READY' AND effect='READ_ONLY' AND handler_fn='lf_skill_h_ui_visible_text_check_v1')<>1
 OR (SELECT count(*) FROM public.lf_skill_selection_registry_v1 WHERE skill_code='UI_VISIBLE_TEXT_CHECK' AND descriptor_status='CURRENT' AND source_revision='gitblob:b562db9dc27a4a710474b963b848ddac06d33c8d')<>1
 OR (SELECT count(*) FROM public.lf_skill_selector_policy_v1 WHERE skill_code='UI_VISIBLE_TEXT_CHECK' AND profile_code='PERFIL-UI-ARCHITECT' AND enabled AND NOT owner_decision_required AND channels=ARRAY['PRODUCTO','PROGRAMACION'] AND applicability_contract->'selection_businesses'='["LF","SALY"]'::jsonb)<>1
 OR public.lf_skill_h_ui_visible_text_check_v1('{}'::jsonb)->>'blocking_code' IS DISTINCT FROM 'BLOCKED_SCOPE_OR_AUTHORITY'
 THEN RAISE EXCEPTION 'SC16_REGISTRY_POSTFLIGHT_FAILED'; END IF;
END $postflight$;
COMMIT;
