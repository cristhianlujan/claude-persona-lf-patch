-- Audit-reviewed visual coverage, subset expansion, not EKB promotion.
-- Preserve the original V1 contract; V2 separates applicable-rule evaluation from advisory pruning.
BEGIN;
WITH reviewed(code,dimension,scope,phase,reason) AS (VALUES
 ('EKB-P0-007','HIERARCHY','TRANSVERSAL','QA','Condicional: validar arbol visual o reconstruccion jerarquica; no imponer topologia de reader a un PNG.'),
 ('EKB-P0-012','REFERENCE_FIDELITY','TRANSVERSAL','QA','Condicional: cuando se usa crop o region como evidencia, reconciliar contenido, region y fuente.'),
 ('EKB-P0-014','LEGIBILITY','TRANSVERSAL','QA','Condicional: al reconstruir agrupaciones textuales desde OCR, conservar atomic refs y corroborar discrepancias.'),
 ('EKB-P0-015','REFERENCE_FIDELITY','TRANSVERSAL','QA','Condicional: al declarar fidelidad de una propiedad visual fina, exigir estado de observabilidad y perfil aplicable.'),
 ('EKB-P0-016','DIAGNOSIS','TRANSVERSAL','QA','Condicional: clasificacion de discrepancias; ninguna discrepancia residual debe desaparecer.'),
 ('EKB-P0-017','DIAGNOSIS','TRANSVERSAL','QA','Condicional: al afirmar independencia de OCR, declarar familia real; no exigir motor nuevo si no se declara independencia.'),
 ('EKB-P0-020','QUALITY','TRANSVERSAL','QA','Condicional: ruido o fragmento ambiguo OCR altera materialidad; corroborar sin eliminar etiquetas reales.'),
 ('EKB-P0-021','LEGIBILITY','TRANSVERSAL','QA','Condicional: matching de observacion textual con fuente; no confundir palabra aislada con frase completa.'),
 ('EKB-P0-022','PROPORTIONALITY','TRANSVERSAL','QA','Condicional: matching de objetos por regiones; preservar equivalencia de escala.'),
 ('EKB-P0-024','OPTIMIZATION','TRANSVERSAL','QA','Condicional: remediacion que repite mismo finding; exigir transicion falsable o abstencion terminal.'),
 ('VIS-005','REFERENCE_FIDELITY','TRANSVERSAL','RENDER','Condicional: correccion raster sobre source aprobado; preservar region y delta.'),
 ('VIS-008','QUALITY','LF','DESIGN','Prevencion literal de lf_ops.pantalla_artefactos, aplica solo a registro LF; no forzar su contrato en SALY.'),
 ('SALY-CREATIVE-MODE-ENGINE-EVIDENCE-20261202','DIAGNOSIS','TRANSVERSAL','QA','Verificar motor real y version, no confiar en modo declarado.')
)
INSERT INTO transversal.knowledge_topic_binding_v1(error_id,domain,dimension,scope,phase,classification_state,source_sha256,classification_reason)
SELECT e.id,'VISUAL_DESIGN',r.dimension,r.scope,r.phase,'ACTIVE',
 transversal.knowledge_topic_source_sha_v1(jsonb_build_array(e.categoria,e.titulo,e.descripcion,e.causa_raiz,e.patron,e.prevencion,e.validacion)),r.reason
FROM reviewed r JOIN transversal.error_knowledge e ON e.codigo=r.code
WHERE upper(e.estado) IN ('ACTIVO','ACTIVE','VIGENTE','VERIFICADO','VALIDADO','VALIDATED_TESTED');
CREATE FUNCTION transversal.visual_knowledge_lookup_v2(p_business text,p_phase text,p_dimensions text[] DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog,transversal
AS $fn$
DECLARE base jsonb; rules jsonb;
BEGIN
 base:=transversal.visual_knowledge_lookup_v1(p_business,p_phase,p_dimensions);
 -- Candidate mandatory prevention pool: do not discard by the thematic phase or dimension.
 -- Actual rule conditions and roles must still be resolved by the governed consumer.
 -- In particular, specialized reader/overlay/matching controls are conditional.
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.priority DESC NULLS LAST,x.code,x.rule_id),'[]'::jsonb) INTO rules
 FROM (
 SELECT p.id AS rule_id,p.regla_codigo AS code,p.error_codigo AS error_code,p.regla AS rule,p.prioridad AS priority,
 p.lifecycle_phase AS canonical_phase,p.consumer_role AS canonical_roles,
 array_agg(DISTINCT t.phase ORDER BY t.phase) AS indexed_phases,
 array_agg(DISTINCT t.dimension ORDER BY t.dimension) AS dimensions,
 array_agg(DISTINCT t.scope ORDER BY t.scope) AS scopes,
 array_agg(DISTINCT t.classification_reason ORDER BY t.classification_reason) AS applicability_notes,
 'DETERMINISTIC_APPLICABILITY_REQUIRED'::text AS disposition
 FROM transversal.knowledge_topic_binding_v1 t
 JOIN transversal.error_knowledge e ON e.id=t.error_id
 JOIN transversal.prevention_rules p ON p.error_codigo=e.codigo AND p.activa
 WHERE t.domain='VISUAL_DESIGN' AND t.classification_state='ACTIVE' AND t.scope IN ('TRANSVERSAL',p_business)
 GROUP BY p.id,p.regla_codigo,p.error_codigo,p.regla,p.prioridad,p.lifecycle_phase,p.consumer_role
 ) x;
 RETURN base||jsonb_build_object('schema','VISUAL_KNOWLEDGE_LOOKUP_V2','prevention_candidates',rules,
 'prevention_candidate_count',jsonb_array_length(rules),
 'coverage','REVIEWED_SUBSET_NOT_EXHAUSTIVE',
 'policy','No classified in-scope active prevention is pruned by advisory phase/dimension; evaluate original applicability, never auto-apply conditional rules. Existing nonvisual and unclassified rule resolution remains authoritative.');
END $fn$;
REVOKE ALL ON FUNCTION transversal.visual_knowledge_lookup_v2(text,text,text[]) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION transversal.visual_knowledge_lookup_v2(text,text,text[]) TO service_role;
DO $assert$
DECLARE r jsonb; lf jsonb;
BEGIN
 IF (SELECT count(DISTINCT e.codigo) FROM transversal.knowledge_topic_binding_v1 t JOIN transversal.error_knowledge e ON e.id=t.error_id
 WHERE t.domain='VISUAL_DESIGN' AND t.classification_state='ACTIVE' AND e.codigo IN ('EKB-P0-007','EKB-P0-012','EKB-P0-014','EKB-P0-015','EKB-P0-016','EKB-P0-017','EKB-P0-020','EKB-P0-021','EKB-P0-022','EKB-P0-024','VIS-005','VIS-008','SALY-CREATIVE-MODE-ENGINE-EVIDENCE-20261202'))<>13 THEN
 RAISE EXCEPTION 'VISUAL_COVERAGE_REVIEWED_SOURCE_MISSING'; END IF;
 r:=transversal.visual_knowledge_lookup_v2('SALY','DESIGN',ARRAY['HARMONY']);
 lf:=transversal.visual_knowledge_lookup_v2('LF','DESIGN',ARRAY['HARMONY']);
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r->'prevention_candidates') p WHERE p->>'error_code'='EKB-P0-012')
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(r->'prevention_candidates') p WHERE p->>'error_code'='VIS-008')
 OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(lf->'prevention_candidates') p WHERE p->>'error_code'='VIS-008')
 OR r->'items' IS DISTINCT FROM transversal.visual_knowledge_lookup_v1('SALY','DESIGN',ARRAY['HARMONY'])->'items'
 THEN RAISE EXCEPTION 'VISUAL_COVERAGE_SCOPE_OR_PHASE_PRUNING'; END IF;
END $assert$;

-- Authorized order-bound access for the candidate consumer. V1 remains intact.
CREATE FUNCTION public.lf_saly_visual_knowledge_context_v2(p_order_id bigint,p_phase text,p_dimensions text[] DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,saly,transversal,pg_temp
AS $fn$
DECLARE s jsonb;
BEGIN
 IF p_order_id IS NULL OR p_order_id<=0 THEN RAISE EXCEPTION 'VISUAL_ORDER_REQUIRED'; END IF;
 s:=public.lf_saly_creative_dispatch_spec_v4(p_order_id);
 IF s->>'dispatch_version' IS DISTINCT FROM '4'
 OR s->>'business' IS DISTINCT FROM 'SALY-001'
 OR s->>'order_id' IS DISTINCT FROM p_order_id::text
 OR COALESCE(s->>'item_id','') !~ '^[1-9][0-9]*$'
 OR COALESCE(s->>'spec_sha256','') !~ '^[0-9a-f]{64}$'
 THEN RAISE EXCEPTION 'VISUAL_V44_SPEC_REQUIRED'; END IF;
 RETURN jsonb_build_object('order_id',p_order_id,'item_id',s->'item_id','spec_sha256',s->'spec_sha256',
  'knowledge',transversal.visual_knowledge_lookup_v2('SALY',p_phase,p_dimensions));
END $fn$;
REVOKE ALL ON FUNCTION public.lf_saly_visual_knowledge_context_v2(bigint,text,text[]) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.lf_saly_visual_knowledge_context_v2(bigint,text,text[]) TO service_role;

COMMIT;
