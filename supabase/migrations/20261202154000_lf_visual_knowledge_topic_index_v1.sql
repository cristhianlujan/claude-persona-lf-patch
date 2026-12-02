-- V4.4 / lote A: metadata tematica, sin copiar ni promover contenido EKB.
-- Clasificacion semantica revisada de un subconjunto inicial, no cobertura historica.
BEGIN;
CREATE TABLE transversal.knowledge_topic_binding_v1 (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 error_id uuid REFERENCES transversal.error_knowledge(id),
 best_practice_id uuid REFERENCES transversal.best_practices(id),
 domain text NOT NULL CHECK (domain ~ '^[A-Z][A-Z0-9_]*$'),
 dimension text NOT NULL CHECK (dimension IN (
  'PROPORTIONALITY','HIERARCHY','COMPOSITION','HARMONY','QUALITY','LEGIBILITY',
  'IDENTITY','USABILITY','REFERENCE_FIDELITY','SELF_CRITIQUE','DIAGNOSIS','OPTIMIZATION')),
 scope text NOT NULL CHECK (scope IN ('TRANSVERSAL','SALY','LF')),
 phase text NOT NULL CHECK (phase IN ('DESIGN','RENDER','QA')),
 classification_state text NOT NULL CHECK (classification_state IN ('CANDIDATE','ACTIVE','RETIRED')),
 source_sha256 text NOT NULL CHECK (source_sha256 ~ '^[0-9a-f]{64}$'),
 classification_reason text NOT NULL CHECK (btrim(classification_reason) <> ''),
 classified_at timestamptz NOT NULL DEFAULT now(),
 CHECK (num_nonnulls(error_id,best_practice_id)=1),
 UNIQUE NULLS NOT DISTINCT (error_id,best_practice_id,domain,dimension,scope,phase)
);
CREATE INDEX knowledge_topic_binding_lookup_v1
 ON transversal.knowledge_topic_binding_v1 (domain,classification_state,scope,phase,dimension);
ALTER TABLE transversal.knowledge_topic_binding_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON transversal.knowledge_topic_binding_v1 FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON transversal.knowledge_topic_binding_v1 TO service_role;
-- Fingerprint only the semantic source content, not recurrence/time counters.
CREATE FUNCTION transversal.knowledge_topic_source_sha_v1(p_content jsonb)
RETURNS text LANGUAGE sql IMMUTABLE STRICT SECURITY INVOKER SET search_path=pg_catalog
AS $$ SELECT encode(sha256(convert_to(p_content::text,'UTF8')),'hex') $$;
REVOKE ALL ON FUNCTION transversal.knowledge_topic_source_sha_v1(jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION transversal.knowledge_topic_source_sha_v1(jsonb) TO service_role;
WITH reviewed(code,bp,dimension,scope,phase,reason) AS (
 VALUES
 ('VIS-003',NULL,'COMPOSITION','TRANSVERSAL','DESIGN','Preserva distribucion vertical entre estados; aplicable a cualquier formulario.'),
 ('VIS-009',NULL,'IDENTITY','TRANSVERSAL','RENDER','Evita redibujar activos oficiales; condicionada al contrato de marca.'),
 ('VIS-010',NULL,'QUALITY','TRANSVERSAL','QA','Separa artefacto visible de metadatos de revision.'),
 ('VIS-001',NULL,'REFERENCE_FIDELITY','TRANSVERSAL','DESIGN','Limita cambios de un artefacto aprobado al delta autorizado.'),
 ('VIS-002',NULL,'QUALITY','TRANSVERSAL','QA','Distingue color aparente de composicion alpha verificable.'),
 ('VIS-004',NULL,'PROPORTIONALITY','TRANSVERSAL','RENDER','Distingue dimensiones de referencia y canvas contractual.'),
 ('VIS-006',NULL,'HARMONY','LF','DESIGN','Prevencion especifica del sistema de tokens LF para errores.'),
 ('VIS-007',NULL,'IDENTITY','LF','DESIGN','Reutiliza glyph canonico del catalogo LF.'),
 ('LF-B2B-TOKEN-NAME-DRIFT-001',NULL,'IDENTITY','LF','DESIGN','Nomenclatura y reutilizacion de tokens LF B2B.'),
 ('SALY-CREATIVE-GROUPED-COMPONENT-SPACE-QA-20261130-001',NULL,'COMPOSITION','TRANSVERSAL','DESIGN','Agrupacion cambia absorcion de espacio; probado con varias identidades.'),
 ('SALY-CREATIVE-EXACT-VISUAL-QA-DETERMINISTIC-COMPOSITE-20261130-001',NULL,'IDENTITY','TRANSVERSAL','RENDER','Activos y tokens exactos requieren composicion reproducible.'),
 ('SALY-CREATIVE-EXACT-VISUAL-QA-DETERMINISTIC-COMPOSITE-20261130-001',NULL,'PROPORTIONALITY','TRANSVERSAL','QA','Verifica conversion pt a px y escala real.'),
 ('SALY-CREATIVE-REFERENCE-CATALOG-PROVENANCE-20261130-001',NULL,'REFERENCE_FIDELITY','TRANSVERSAL','QA','No certificar fidelidad sin referencia recuperable.'),
 (NULL,'a9d401f6-bb52-4b8f-9a35-05ee32ab4368','QUALITY','TRANSVERSAL','QA','Medicion determinista de marca, token y escala cuando son bloqueantes.'),
 (NULL,'19d728f6-97cf-4919-8ceb-09e66ff4f1d7','REFERENCE_FIDELITY','TRANSVERSAL','QA','Separa paridad, QA y evidencia de referencia.'),
 (NULL,'fc2fff8c-dfae-4462-af19-a960cf1052a7','COMPOSITION','TRANSVERSAL','DESIGN','Reserva espacio de errores antes de fijar posicion CTA.'),
 (NULL,'87b72b42-39c7-42c6-a60e-5c51aeb90132','USABILITY','LF','DESIGN','Prototipo navegable y tokenizado para pantallas LF.')
), matched AS (
 SELECT e.id error_id,b.id best_practice_id,r.dimension,r.scope,r.phase,r.reason,
  transversal.knowledge_topic_source_sha_v1(
   CASE WHEN e.id IS NOT NULL THEN jsonb_build_array(e.categoria,e.titulo,e.descripcion,e.causa_raiz,e.patron,e.prevencion,e.validacion)
   ELSE jsonb_build_array(b.categoria,b.titulo,b.practica,b.evidencia) END) AS fp
 FROM reviewed r
 LEFT JOIN transversal.error_knowledge e ON e.codigo=r.code AND upper(e.estado) IN ('ACTIVO','ACTIVE','VIGENTE','VERIFICADO','VALIDADO','VALIDATED_TESTED')
 LEFT JOIN transversal.best_practices b ON b.id=r.bp::uuid
 WHERE num_nonnulls(e.id,b.id)=1
)
INSERT INTO transversal.knowledge_topic_binding_v1
(error_id,best_practice_id,domain,dimension,scope,phase,classification_state,source_sha256,classification_reason)
SELECT error_id,best_practice_id,'VISUAL_DESIGN',dimension,scope,phase,'ACTIVE',fp,reason FROM matched;
-- Retrieval is exact and deterministic. No LLM, broad text scan, or implicit promotion.
-- An active prevention linked to a matched source bypasses dimension pruning.
-- Source edits invalidate the semantic classification; the caller must review stale bindings.
CREATE FUNCTION transversal.visual_knowledge_lookup_v1(p_business text,p_phase text,p_dimensions text[] DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER
SET search_path=pg_catalog,transversal AS $fn$
DECLARE result jsonb;
BEGIN
 IF p_business IS NULL OR p_business NOT IN ('SALY','LF') THEN RAISE EXCEPTION 'VISUAL_KNOWLEDGE_BUSINESS_INVALID'; END IF;
 IF p_phase IS NULL OR p_phase NOT IN ('DESIGN','RENDER','QA') THEN RAISE EXCEPTION 'VISUAL_KNOWLEDGE_PHASE_INVALID'; END IF;
 IF p_dimensions IS NOT NULL AND (cardinality(p_dimensions)=0 OR EXISTS (
 SELECT 1 FROM unnest(p_dimensions) d WHERE d IS NULL OR d NOT IN (
 'PROPORTIONALITY','HIERARCHY','COMPOSITION','HARMONY','QUALITY','LEGIBILITY','IDENTITY',
 'USABILITY','REFERENCE_FIDELITY','SELF_CRITIQUE','DIAGNOSIS','OPTIMIZATION')))
 THEN RAISE EXCEPTION 'VISUAL_KNOWLEDGE_DIMENSION_INVALID'; END IF;
 WITH classified AS (
 SELECT t.id,t.dimension,t.scope,t.classification_reason,t.source_sha256,
  e.id error_id,b.id best_practice_id,e.codigo,e.estado,
  CASE WHEN e.id IS NOT NULL THEN e.titulo ELSE b.titulo END AS title,
  CASE WHEN e.id IS NOT NULL THEN e.prevencion ELSE b.practica END AS guidance,
  CASE WHEN e.id IS NOT NULL THEN e.validacion ELSE b.evidencia END AS validation,
  transversal.knowledge_topic_source_sha_v1(
   CASE WHEN e.id IS NOT NULL THEN jsonb_build_array(e.categoria,e.titulo,e.descripcion,e.causa_raiz,e.patron,e.prevencion,e.validacion)
   ELSE jsonb_build_array(b.categoria,b.titulo,b.practica,b.evidencia) END) AS current_sha256,
  COALESCE((SELECT jsonb_agg(jsonb_build_object('code',p.regla_codigo,'rule',p.regla,'priority',p.prioridad,'phase',p.lifecycle_phase,'roles',p.consumer_role)
               ORDER BY p.prioridad DESC NULLS LAST,p.regla_codigo,p.id)
            FROM transversal.prevention_rules p WHERE p.error_codigo=e.codigo AND p.activa),'[]'::jsonb) AS active_linked_preventions
 FROM transversal.knowledge_topic_binding_v1 t
 LEFT JOIN transversal.error_knowledge e ON e.id=t.error_id
 LEFT JOIN transversal.best_practices b ON b.id=t.best_practice_id
 WHERE t.domain='VISUAL_DESIGN' AND t.classification_state='ACTIVE'
 AND t.scope IN ('TRANSVERSAL',p_business) AND t.phase=p_phase
 ), filtered AS (
 SELECT * FROM classified WHERE p_dimensions IS NULL OR dimension=ANY(p_dimensions)
 OR jsonb_array_length(active_linked_preventions)>0 OR source_sha256<>current_sha256
 ), sources AS (
 SELECT error_id,best_practice_id,codigo,estado,title,
  CASE WHEN NOT bool_or(source_sha256<>current_sha256) AND
   (best_practice_id IS NOT NULL OR COALESCE(upper(estado) IN ('ACTIVO','ACTIVE','VIGENTE','VERIFICADO','VALIDADO','VALIDATED_TESTED'),false)) THEN guidance END AS guidance,
  CASE WHEN NOT bool_or(source_sha256<>current_sha256) AND
   (best_practice_id IS NOT NULL OR COALESCE(upper(estado) IN ('ACTIVO','ACTIVE','VIGENTE','VERIFICADO','VALIDADO','VALIDATED_TESTED'),false)) THEN validation END AS validation,
  active_linked_preventions,
  NOT bool_or(source_sha256<>current_sha256) AND
   (best_practice_id IS NOT NULL OR COALESCE(upper(estado) IN ('ACTIVO','ACTIVE','VIGENTE','VERIFICADO','VALIDADO','VALIDATED_TESTED'),false)) AS advisory_eligible,
  bool_or(source_sha256<>current_sha256) AS stale,
  array_agg(DISTINCT dimension ORDER BY dimension) AS dimensions,
  array_agg(DISTINCT scope ORDER BY scope) AS scopes,
  jsonb_agg(jsonb_build_object('binding_id',id,'dimension',dimension,'scope',scope,'source_sha256',source_sha256,'reason',classification_reason) ORDER BY id) AS bindings
 FROM filtered
 GROUP BY error_id,best_practice_id,codigo,estado,title,guidance,validation,active_linked_preventions
 ), packed AS (
 SELECT COALESCE(jsonb_agg(to_jsonb(s) ORDER BY (jsonb_array_length(active_linked_preventions)>0) DESC,codigo NULLS LAST,error_id,best_practice_id),'[]'::jsonb) AS items,
 count(*) FILTER (WHERE stale) AS stale_count, count(*) FILTER (WHERE NOT advisory_eligible) AS review_required_count
 FROM sources s
 )
 SELECT jsonb_build_object('schema','VISUAL_KNOWLEDGE_LOOKUP_V1','domain','VISUAL_DESIGN','business',p_business,'phase',p_phase,
 'dimensions',to_jsonb(p_dimensions),'count',jsonb_array_length(items),'stale_count',stale_count,'review_required_count',review_required_count,'items',items,
 'coverage','INITIAL_REVIEWED_SUBSET','policy','Active linked prevention rules are not semantically pruned; existing applicability and source lifecycle remain authoritative.') INTO result FROM packed;
 RETURN result;
END $fn$;
REVOKE ALL ON FUNCTION transversal.visual_knowledge_lookup_v1(text,text,text[]) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION transversal.visual_knowledge_lookup_v1(text,text,text[]) TO service_role;
-- Transactional assertions: exact readback, business isolation, dimension bypass, invalid inputs.
DO $test$
DECLARE x jsonb; y jsonb;
BEGIN
 IF (SELECT count(*) FROM transversal.knowledge_topic_binding_v1 WHERE domain='VISUAL_DESIGN')<>17 THEN
  RAISE EXCEPTION 'VISUAL_KNOWLEDGE_SEED_READBACK';
 END IF;
 x:=transversal.visual_knowledge_lookup_v1('SALY','DESIGN',NULL);
 y:=transversal.visual_knowledge_lookup_v1('LF','DESIGN',NULL);
 IF x->>'coverage'<>'INITIAL_REVIEWED_SUBSET' OR (x->>'stale_count')::int<>0
 OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(x->'items') i WHERE i->>'codigo'='VIS-003')
 OR EXISTS (SELECT 1 FROM jsonb_array_elements(x->'items') i WHERE i->>'codigo'='LF-B2B-TOKEN-NAME-DRIFT-001')
 OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(y->'items') i WHERE i->>'codigo'='LF-B2B-TOKEN-NAME-DRIFT-001')
 THEN RAISE EXCEPTION 'VISUAL_KNOWLEDGE_SCOPE_READBACK'; END IF;
 x:=transversal.visual_knowledge_lookup_v1('SALY','DESIGN',ARRAY['IDENTITY']);
 IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(x->'items') i WHERE i->>'codigo'='VIS-003' AND jsonb_array_length(i->'active_linked_preventions')>0)
 THEN RAISE EXCEPTION 'VISUAL_KNOWLEDGE_PREVENTION_PRUNED'; END IF;
 IF x IS DISTINCT FROM transversal.visual_knowledge_lookup_v1('SALY','DESIGN',ARRAY['IDENTITY'])
 THEN RAISE EXCEPTION 'VISUAL_KNOWLEDGE_NONDETERMINISTIC'; END IF;
 BEGIN
  PERFORM transversal.visual_knowledge_lookup_v1('SALY','DESIGN',ARRAY['INVALID']);
  RAISE EXCEPTION 'VISUAL_KNOWLEDGE_NEGATIVE_NOT_REJECTED';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'VISUAL_KNOWLEDGE_DIMENSION_INVALID' THEN RAISE; END IF;
 END;
END $test$;
COMMIT;
