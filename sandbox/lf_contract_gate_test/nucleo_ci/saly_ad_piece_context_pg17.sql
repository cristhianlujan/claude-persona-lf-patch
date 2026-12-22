-- Minimal SALY sources. saly.company_profile_v1 is the live definition; the dispatcher preimage comes from
-- saly_module_context_pg17.sql plus the real module migration, so the candidate guard is exercised too.
CREATE TABLE saly.proyecto(id bigint PRIMARY KEY,codigo text,nombre text);
CREATE TABLE saly.company_profiles(id bigint,project_id bigint,version_label text,state text,provenance text);
CREATE TABLE saly.company_profile_fields(profile_id bigint,field text,ordinal int,status text,statement text,source text,pending_question text);
CREATE TABLE saly.brand_assets(id bigint,project_id bigint,code text,version_number int,sha256 text,approval_status text,valid_from timestamptz,valid_to timestamptz);
CREATE TABLE saly.v_identity_current(project_code text,element_code text,channel_code text,audience_code text,version_number int,value_json jsonb);
CREATE TABLE saly.campaign_moments(id bigint,project_id bigint,moment_code text,level text,ordinal int,name text,purpose text,formats text[],definition_status text,created_at timestamptz DEFAULT now(),updated_at timestamptz DEFAULT now());
CREATE TABLE saly.commercial_rules(id bigint,project_id bigint,rule_code text,statement text,status text,created_at timestamptz DEFAULT now());
CREATE TABLE saly.commission_tiers(id bigint,project_id bigint,schedule_label text,amount_from numeric,amount_to numeric,commission_pen numeric,created_at timestamptz DEFAULT now());
CREATE FUNCTION saly.company_profile_v1(p_project_code text,p_version_label text DEFAULT NULL::text) RETURNS jsonb
 LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog','saly' AS $function$
DECLARE v record; v_fields jsonb; v_pending jsonb;
BEGIN
 SELECT cp.id,cp.version_label,cp.provenance,p.codigo,p.nombre INTO v
 FROM saly.company_profiles cp JOIN saly.proyecto p ON p.id=cp.project_id
 WHERE p.codigo=p_project_code AND cp.state='SEALED'
   AND (p_version_label IS NULL OR cp.version_label=p_version_label)
 ORDER BY string_to_array(substr(cp.version_label,2),'.')::int[] DESC
 LIMIT 1;
 IF NOT FOUND THEN RAISE EXCEPTION 'COMPANY_PROFILE_NOT_FOUND'; END IF;
 SELECT coalesce(jsonb_object_agg(field,items),'{}'::jsonb) INTO v_fields FROM (
  SELECT field,jsonb_agg(jsonb_build_object('statement',statement,'status',status,'source',source)
                         ORDER BY ordinal) items
  FROM saly.company_profile_fields WHERE profile_id=v.id AND status<>'PENDING' GROUP BY field) s;
 SELECT coalesce(jsonb_agg(jsonb_build_object('field',field,'question',pending_question)
                           ORDER BY field,ordinal),'[]'::jsonb) INTO v_pending
 FROM saly.company_profile_fields WHERE profile_id=v.id AND status='PENDING';
 RETURN jsonb_build_object('schema','SALY_COMPANY_PROFILE_V1','project_code',v.codigo,
   'company_name',v.nombre,'version_label',v.version_label,'provenance',v.provenance,
   'fields',v_fields,'pending',v_pending,'effect_authority',false);
END $function$;
DO $roles$ BEGIN
 IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
 IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
END $roles$;
-- CANDIDATE
DO $test$
DECLARE
 sha text:=repeat('a',64);
 h0 jsonb:='{"channel":"PRODUCTO","business":"SALY","scope":{"target_type":"PIEZA_PUBLICITARIA"},"effect_authority":false,"semantic_request":{"router_action_binding":{"channel_effect_authority":false}}}';
 h jsonb; hm jsonb; out0 jsonb; pc jsonb; first jsonb; errors text[]:='{}'; bad text; r text; n0 int;
BEGIN
 h:=jsonb_set(h0,'{scope,target_hint}',to_jsonb('pieza_01.png, sha256 '||sha));
 hm:=jsonb_set(h0,'{scope,target_hint}',to_jsonb('pieza_01.png, sha256 '||sha||', momento USO'));
 INSERT INTO public.lf_operation_execution
 SELECT id,'EJECUCION_PERFIL_LF',st,jsonb_build_object('router_profile_handoff',x,'no_write',nw,'read_only',nw,'governed_repair_write',NOT nw)
 FROM (VALUES('p1',h,'IN_PROGRESS',true),('p2',hm,'IN_PROGRESS',true),('done',h,'COMPLETED',true),('write',h,'IN_PROGRESS',false)) t(id,x,st,nw);

 -- No source loaded: every missing source is named, nothing is recorded.
 out0:=public.lf_profile_execution_channel_context_v1('p1','{}',h);
 IF out0->>'blocking_code' IS DISTINCT FROM 'BLOCK_SALY_AD_PIECE_SOURCE_SET'
  OR jsonb_array_length(out0->'missing_sources') IS DISTINCT FROM 6 THEN errors:=array_append(errors,'all sources missing'); END IF;

 INSERT INTO saly.proyecto VALUES(2,'SALY-001','Saly');
 INSERT INTO saly.company_profiles VALUES(1,2,'v9','SEALED','x'),(2,2,'v10','SEALED','x'),(3,2,'v11','DRAFT','x');
 INSERT INTO saly.company_profile_fields VALUES(1,'QUE_ES',1,'CONFIRMED','viejo','s',null),(2,'QUE_ES',1,'CONFIRMED','actual','s',null),(3,'QUE_ES',1,'CONFIRMED','borrador','s',null);
 INSERT INTO saly.brand_assets VALUES(9,2,'logo.primary.transparent',1,repeat('b',64),'APPROVED',now(),null);
 INSERT INTO saly.v_identity_current VALUES('SALY-001','color.action.primary.bg','GLOBAL','ALL',1,'{"value":"#008200"}'),('LF-001','otro','GLOBAL','ALL',1,'{}');
 INSERT INTO saly.campaign_moments VALUES(5,2,'USO','EMPRESA_CLIENTE',3,'Uso','Que lo usen.',null,'PENDIENTE');
 INSERT INTO saly.commercial_rules VALUES(1,2,'REGLA','x','RETIRED');
 INSERT INTO saly.commission_tiers VALUES(1,2,'NARANJA',1,100,3.60);

 -- One source without a current row still blocks, by its name only.
 out0:=public.lf_profile_execution_channel_context_v1('p1','{}',h);
 IF out0->'missing_sources' IS DISTINCT FROM '["saly.commercial_rules"]'::jsonb THEN errors:=array_append(errors,'retired rule counted'); END IF;
 IF EXISTS(SELECT FROM public.lf_eventos) THEN errors:=array_append(errors,'blocked run recorded'); END IF;
 UPDATE saly.commercial_rules SET status='ACTIVE';

 first:=public.lf_profile_execution_channel_context_v1('p1','{}',h);
 pc:=first#>'{context_capsule,channel_context,product_context}';
 IF first->>'status' IS DISTINCT FROM 'READY' OR first->'server_validated' IS DISTINCT FROM 'true'::jsonb
  OR pc->>'schema_version' IS DISTINCT FROM 'SALY_AD_PIECE_CONTEXT_V1' OR pc->>'subject_ref' IS DISTINCT FROM 'pieza_01.png'
  OR pc->>'artifact_sha256' IS DISTINCT FROM sha OR jsonb_array_length(pc->'source_sets') IS DISTINCT FROM 5
  OR pc#>>'{source_sets,0,version}' IS DISTINCT FROM 'v10' OR pc#>>'{source_sets,1,count}' IS DISTINCT FROM '1'
  OR pc->>'moment_state' IS DISTINCT FROM 'NOT_DECLARED' OR pc->'effect_authority' IS DISTINCT FROM 'false'::jsonb
  OR pc->>'artifact_identity' IS DISTINCT FROM 'DECLARED_IN_SEALED_REQUEST_NOT_SERVER_VERIFIED'
 THEN errors:=array_append(errors,'resolved piece'); END IF;
 pc:=public.lf_profile_execution_channel_context_v1('p2','{}',hm)#>'{context_capsule,channel_context,product_context}';
 IF pc#>>'{campaign_moment,code}' IS DISTINCT FROM 'USO' OR pc->>'moment_state' IS DISTINCT FROM 'PENDIENTE' THEN errors:=array_append(errors,'moment'); END IF;
 IF pc->'source_sets' IS DISTINCT FROM first#>'{context_capsule,channel_context,product_context,source_sets}' THEN errors:=array_append(errors,'fingerprint not stable'); END IF;
 UPDATE saly.v_identity_current SET value_json='{"value":"#008201"}' WHERE project_code='SALY-001';
 pc:=public.lf_profile_execution_channel_context_v1('p1','{}',h)#>'{context_capsule,channel_context,product_context}';
 IF pc#>'{source_sets,1,snapshot_sha256}' IS NOT DISTINCT FROM first#>'{context_capsule,channel_context,product_context,source_sets,1,snapshot_sha256}'
  OR pc#>'{source_sets,0}' IS DISTINCT FROM first#>'{context_capsule,channel_context,product_context,source_sets,0}' THEN errors:=array_append(errors,'source drift not visible'); END IF;
 SELECT count(*) INTO n0 FROM public.lf_eventos;
 IF n0<>3 THEN errors:=array_append(errors,'event count'); END IF;

 IF private.lf_saly_ad_piece_context_v1('pieza_01.png, sha256 '||sha||', momento NAVIDAD')->>'blocking_code' IS DISTINCT FROM 'BLOCK_SALY_AD_PIECE_MOMENT' THEN errors:=array_append(errors,'unknown moment'); END IF;
 FOREACH bad IN ARRAY ARRAY['pieza_01.png','pieza_01.png, sha256 abc','pieza_01.png, sha256 '||upper(sha),'pieza_01.pdf, sha256 '||sha,
   '../pieza_01.png, sha256 '||sha,'pieza_01.png, sha256 '||sha||', momento uso','pieza_01.png, sha256 '||sha||' y otra'] LOOP
  IF private.lf_saly_ad_piece_context_v1(bad)->>'blocking_code' IS DISTINCT FROM 'BLOCK_SALY_AD_PIECE_SCOPE' THEN errors:=array_append(errors,'hint '||bad); END IF;
 END LOOP;
 IF private.lf_saly_ad_piece_context_v1(NULL)->>'status' IS DISTINCT FROM 'BLOCKED' THEN errors:=array_append(errors,'null hint'); END IF;

 -- Sealed read-only scope: other execution, closed, writable or with effect authority.
 FOREACH r IN ARRAY ARRAY['none','done','write','p2'] LOOP
  IF public.lf_profile_execution_channel_context_v1(r,'{}',h)->>'blocking_code' IS DISTINCT FROM 'BLOCK_SALY_AD_PIECE_SCOPE' THEN errors:=array_append(errors,'scope '||r); END IF;
 END LOOP;
 IF public.lf_profile_execution_channel_context_v1('p1','{}',h||'{"effect_authority":true}')->>'blocking_code' IS DISTINCT FROM 'BLOCK_SALY_AD_PIECE_SCOPE' THEN errors:=array_append(errors,'effect'); END IF;
 IF public.lf_profile_execution_channel_context_v1('p1','{"hard_limit_tokens":1}',h)->>'blocking_code' IS DISTINCT FROM 'BLOCK_PRODUCT_CHANNEL_CONTEXT_BUDGET_RED' THEN errors:=array_append(errors,'budget'); END IF;
 IF (SELECT count(*) FROM public.lf_eventos)<>n0 THEN errors:=array_append(errors,'blocked call recorded'); END IF;

 -- Existing contracts.
 IF public.lf_profile_execution_channel_context_v1('p1','{}',h||'{"business":"LF"}')->>'status' IS DISTINCT FROM 'LF' THEN errors:=array_append(errors,'LF'); END IF;
 IF public.lf_profile_execution_channel_context_v1('p1','{}',h||'{"scope":{"target_type":"PANTALLA"}}')->>'status' IS DISTINCT FROM 'LF' THEN errors:=array_append(errors,'other type'); END IF;
 FOREACH r IN ARRAY ARRAY['anon','authenticated'] LOOP
  IF has_function_privilege(r,'private.lf_saly_ad_piece_context_v1(text)','EXECUTE') THEN errors:=array_append(errors,'acl '||r); END IF;
 END LOOP;
 IF cardinality(errors)>0 THEN RAISE EXCEPTION 'Review SALY advertising piece context %',errors; END IF;
END $test$;
