-- Disposable PG17 only: synthetic data with the exact reviewed source identifiers.
-- Source content and applicability were separately checked against the live read-only catalog.
\set ON_ERROR_STOP on
DO $guard$ BEGIN
 IF current_database()<>'visual_knowledge_ci' OR current_setting('server_version_num')::int/10000<>17 THEN
  RAISE EXCEPTION 'VISUAL_KNOWLEDGE_DISPOSABLE_PG17_REQUIRED';
 END IF;
END $guard$;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN BYPASSRLS;
CREATE SCHEMA transversal;
CREATE TABLE transversal.error_knowledge (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), codigo text NOT NULL UNIQUE, categoria text, titulo text,
 descripcion text, causa_raiz text, patron text, prevencion text, validacion text, estado text
);
CREATE TABLE transversal.best_practices (
 id uuid PRIMARY KEY, categoria text, titulo text, practica text, evidencia text
);
CREATE TABLE transversal.prevention_rules (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), regla_codigo text, error_codigo text,
 regla text, prioridad integer, activa boolean, lifecycle_phase text, consumer_role text[]
);
INSERT INTO transversal.error_knowledge(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,estado)
SELECT code,'TEST',code,'synthetic fixture','cause','pattern','advice','validation','ACTIVO'
FROM unnest(ARRAY['VIS-003','VIS-009','VIS-010','VIS-001','VIS-002','VIS-004','VIS-006','VIS-007','LF-B2B-TOKEN-NAME-DRIFT-001','SALY-CREATIVE-GROUPED-COMPONENT-SPACE-QA-20261130-001','SALY-CREATIVE-EXACT-VISUAL-QA-DETERMINISTIC-COMPOSITE-20261130-001','SALY-CREATIVE-REFERENCE-CATALOG-PROVENANCE-20261130-001']) code;
INSERT INTO transversal.best_practices(id,categoria,titulo,practica,evidencia)
SELECT id,'TEST',id::text,'practice','synthetic evidence' FROM unnest(ARRAY['a9d401f6-bb52-4b8f-9a35-05ee32ab4368'::uuid,'19d728f6-97cf-4919-8ceb-09e66ff4f1d7'::uuid,'fc2fff8c-dfae-4462-af19-a960cf1052a7'::uuid,'87b72b42-39c7-42c6-a60e-5c51aeb90132'::uuid]) id;
INSERT INTO transversal.prevention_rules(regla_codigo,error_codigo,regla,prioridad,activa,lifecycle_phase,consumer_role)
VALUES ('TEST-ACTIVE','VIS-003','preserve approved rule',2,true,'DESIGN',ARRAY['DESIGNER']),
 ('TEST-INACTIVE','VIS-003','do not include',1,false,'DESIGN',ARRAY['DESIGNER']);
GRANT USAGE ON SCHEMA transversal TO service_role;
GRANT SELECT ON ALL TABLES IN SCHEMA transversal TO service_role;
\i :migration_path
SET ROLE service_role;
DO $test$
DECLARE r jsonb; item jsonb;
BEGIN
 r:=transversal.visual_knowledge_lookup_v1('SALY','DESIGN',ARRAY['IDENTITY']);
 SELECT i INTO STRICT item FROM jsonb_array_elements(r->'items') i WHERE i->>'codigo'='VIS-003';
 IF NOT (item->>'advisory_eligible')::bool OR item->>'guidance'<>'advice'
 OR jsonb_array_length(item->'active_linked_preventions')<>1
 OR item->'active_linked_preventions'->0->>'code'<>'TEST-ACTIVE'
 THEN RAISE EXCEPTION 'VISUAL_KNOWLEDGE_RULE_OR_GUIDANCE_LOST'; END IF;
 IF has_table_privilege('service_role','transversal.knowledge_topic_binding_v1','INSERT')
 OR has_table_privilege('service_role','transversal.knowledge_topic_binding_v1','UPDATE')
 OR has_function_privilege('anon','transversal.visual_knowledge_lookup_v1(text,text,text[])','EXECUTE')
 OR has_function_privilege('authenticated','transversal.visual_knowledge_lookup_v1(text,text,text[])','EXECUTE')
 THEN RAISE EXCEPTION 'VISUAL_KNOWLEDGE_PRIVILEGE_EXPANSION'; END IF;
END $test$;
RESET ROLE;
BEGIN;
UPDATE transversal.error_knowledge SET prevencion='changed source content' WHERE codigo='VIS-003';
DO $test$
DECLARE r jsonb; item jsonb;
BEGIN
 r:=transversal.visual_knowledge_lookup_v1('SALY','DESIGN',ARRAY['IDENTITY']);
 SELECT i INTO STRICT item FROM jsonb_array_elements(r->'items') i WHERE i->>'codigo'='VIS-003';
 IF NOT (item->>'stale')::bool OR (item->>'advisory_eligible')::bool OR item->>'guidance' IS NOT NULL
 OR (r->>'review_required_count')::int<>1 OR jsonb_array_length(item->'active_linked_preventions')<>1
 THEN RAISE EXCEPTION 'VISUAL_KNOWLEDGE_STALE_GUIDANCE_NOT_BLOCKED'; END IF;
END $test$;
ROLLBACK;
BEGIN;
UPDATE transversal.error_knowledge SET estado='SUPERSEDED' WHERE codigo='VIS-003';
DO $test$
DECLARE item jsonb;
BEGIN
 SELECT i INTO STRICT item FROM jsonb_array_elements(transversal.visual_knowledge_lookup_v1('SALY','DESIGN',NULL)->'items') i WHERE i->>'codigo'='VIS-003';
 IF (item->>'stale')::bool OR (item->>'advisory_eligible')::bool OR item->>'guidance' IS NOT NULL
 OR jsonb_array_length(item->'active_linked_preventions')<>1
 THEN RAISE EXCEPTION 'VISUAL_KNOWLEDGE_INACTIVE_SOURCE_NOT_BLOCKED'; END IF;
END $test$;
ROLLBACK;
BEGIN;
UPDATE transversal.knowledge_topic_binding_v1 SET classification_state='CANDIDATE'
 WHERE error_id=(SELECT id FROM transversal.error_knowledge WHERE codigo='VIS-003');
DO $test$ BEGIN
 IF EXISTS (SELECT 1 FROM jsonb_array_elements(transversal.visual_knowledge_lookup_v1('SALY','DESIGN',NULL)->'items') i WHERE i->>'codigo'='VIS-003')
 THEN RAISE EXCEPTION 'VISUAL_KNOWLEDGE_CANDIDATE_VISIBLE'; END IF;
END $test$;
ROLLBACK;
DO $test$ BEGIN
 BEGIN
  INSERT INTO transversal.knowledge_topic_binding_v1(error_id,best_practice_id,domain,dimension,scope,phase,classification_state,source_sha256,classification_reason)
  SELECT error_id,best_practice_id,domain,dimension,scope,phase,classification_state,source_sha256,classification_reason
  FROM transversal.knowledge_topic_binding_v1 LIMIT 1;
  RAISE EXCEPTION 'VISUAL_KNOWLEDGE_DUPLICATE_ACCEPTED';
 EXCEPTION WHEN unique_violation THEN NULL; END;
 IF (SELECT count(*) FROM transversal.knowledge_topic_binding_v1)<>17
 OR NOT EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='transversal' AND indexname='knowledge_topic_binding_lookup_v1')
 OR EXISTS (SELECT 1 FROM transversal.knowledge_topic_binding_v1 WHERE classification_state<>'ACTIVE')
 THEN RAISE EXCEPTION 'VISUAL_KNOWLEDGE_FINAL_READBACK_FAILED'; END IF;
END $test$;
SELECT 'VISUAL_KNOWLEDGE_PG17_EXACT_MIGRATION_AND_NEGATIVES_PASS' AS result;

-- V2 coverage regression uses the exact original migration plus the new reviewed bindings.
INSERT INTO transversal.error_knowledge(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,estado)
SELECT code,'TEST',code,'synthetic fixture','cause','pattern','advice','validation','ACTIVO'
FROM unnest(ARRAY['EKB-P0-007','EKB-P0-012','EKB-P0-014','EKB-P0-015','EKB-P0-016','EKB-P0-017','EKB-P0-020','EKB-P0-021','EKB-P0-022','EKB-P0-024','VIS-005','VIS-008','SALY-CREATIVE-MODE-ENGINE-EVIDENCE-20261202']) code;
INSERT INTO transversal.prevention_rules(regla_codigo,error_codigo,regla,prioridad,activa,lifecycle_phase,consumer_role)
SELECT 'TEST-'||code,code,'Conditional prevention fixture',5,true,'testing',ARRAY['Judge']
FROM unnest(ARRAY['EKB-P0-007','EKB-P0-012','EKB-P0-014','EKB-P0-015','EKB-P0-016','EKB-P0-017','EKB-P0-020','EKB-P0-021','EKB-P0-022','EKB-P0-024','VIS-005','VIS-008']) code;
INSERT INTO transversal.prevention_rules(regla_codigo,error_codigo,regla,prioridad,activa)
VALUES('TEST-P0-INACTIVE','EKB-P0-012','Inactive fixture',5,false);
-- Minimal authorized-spec fixture; not an attestation of live order authorization.
CREATE SCHEMA saly;
CREATE FUNCTION public.lf_saly_creative_dispatch_spec_v4(p_order_id bigint) RETURNS jsonb
LANGUAGE plpgsql STABLE AS $fixture$
BEGIN
 IF p_order_id=999 THEN RAISE EXCEPTION 'SALY_RENDER_ORDER_NOT_AUTHORIZED'; END IF;
 RETURN jsonb_build_object('order_id',CASE WHEN p_order_id=3 THEN 1 ELSE p_order_id END,
  'item_id',101,'spec_sha256',repeat('a',64),'business',CASE WHEN p_order_id=2 THEN 'LF-001' ELSE 'SALY-001' END,
  'dispatch_version',4);
END $fixture$;
\set coverage_path `find supabase/migrations -maxdepth 1 -name '*_lf_visual_knowledge_coverage_v2.sql' -print`
\i :coverage_path
SET ROLE service_role;
DO $test$
DECLARE r jsonb; q jsonb;
BEGIN
 r:=transversal.visual_knowledge_lookup_v2('SALY','DESIGN',ARRAY['HARMONY']);
 q:=transversal.visual_knowledge_lookup_v2('SALY','QA',ARRAY['LEGIBILITY']);
 IF r->'prevention_candidates' IS DISTINCT FROM q->'prevention_candidates'
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(r->'prevention_candidates') p WHERE p->>'code'='TEST-P0-INACTIVE')
 OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r->'prevention_candidates') p WHERE p->>'code'='TEST-EKB-P0-012' AND p->>'disposition'='DETERMINISTIC_APPLICABILITY_REQUIRED')
 OR has_function_privilege('anon','transversal.visual_knowledge_lookup_v2(text,text,text[])','EXECUTE')
 THEN RAISE EXCEPTION 'VISUAL_COVERAGE_POOL_NEGATIVE'; END IF;
END $test$;
RESET ROLE;
SELECT 'VISUAL_KNOWLEDGE_V2_SCOPE_PHASE_AND_CONDITIONAL_PREVENTION_POOL_PASS';

SET ROLE service_role;
DO $test$
DECLARE r jsonb; blocked boolean;
BEGIN
 r:=public.lf_saly_visual_knowledge_context_v2(1,'DESIGN',ARRAY['HARMONY']);
 IF r->>'order_id' IS DISTINCT FROM '1'
 OR r->>'item_id' IS DISTINCT FROM '101'
 OR r->>'spec_sha256' IS DISTINCT FROM repeat('a',64)
 OR r->'knowledge'->'prevention_candidates' IS DISTINCT FROM transversal.visual_knowledge_lookup_v2('SALY','DESIGN',ARRAY['HARMONY'])->'prevention_candidates'
 THEN RAISE EXCEPTION 'VISUAL_CONTEXT_V2_BINDING'; END IF;
 blocked:=false;
 BEGIN PERFORM public.lf_saly_visual_knowledge_context_v2(999,'DESIGN',NULL);
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM='SALY_RENDER_ORDER_NOT_AUTHORIZED' THEN blocked:=true; ELSE RAISE; END IF;
 END;
 IF NOT blocked THEN RAISE EXCEPTION 'VISUAL_CONTEXT_UNAUTHORIZED_ACCEPTED'; END IF;
 blocked:=false;
  BEGIN PERFORM public.lf_saly_visual_knowledge_context_v2(2,'DESIGN',NULL);
  EXCEPTION WHEN raise_exception THEN
   IF SQLERRM='VISUAL_V44_SPEC_REQUIRED' THEN blocked:=true; ELSE RAISE; END IF;
  END;
  IF NOT blocked THEN RAISE EXCEPTION 'VISUAL_CONTEXT_FOREIGN_BUSINESS_ACCEPTED'; END IF;
 blocked:=false;
 BEGIN PERFORM public.lf_saly_visual_knowledge_context_v2(3,'DESIGN',NULL);
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM='VISUAL_V44_SPEC_REQUIRED' THEN blocked:=true; ELSE RAISE; END IF;
 END;
 IF NOT blocked THEN RAISE EXCEPTION 'VISUAL_CONTEXT_WRONG_ORDER_ACCEPTED'; END IF;
 IF has_function_privilege('anon','public.lf_saly_visual_knowledge_context_v2(bigint,text,text[])','EXECUTE')
 OR has_function_privilege('authenticated','public.lf_saly_visual_knowledge_context_v2(bigint,text,text[])','EXECUTE')
 THEN RAISE EXCEPTION 'VISUAL_CONTEXT_PUBLIC_PRIVILEGE'; END IF;
END $test$;
RESET ROLE;
SELECT 'VISUAL_KNOWLEDGE_V2_AUTHORIZED_CONTEXT_BINDING_AND_NEGATIVES_PASS';
