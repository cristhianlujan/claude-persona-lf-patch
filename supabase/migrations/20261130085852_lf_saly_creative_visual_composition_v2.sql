-- Creative Factory shared composition contract, PR #4907.
-- Structural extension only: no order, copy, claim, run, authorization or delivery DML.
-- Previous CHECK preserved for all existing fields; new JSON objects are opt-in.
BEGIN;
LOCK TABLE saly.creative_render_copy_v1 IN ACCESS EXCLUSIVE MODE;
DO $guard$
DECLARE current_def text;
BEGIN
 SELECT pg_get_constraintdef(oid) INTO STRICT current_def
 FROM pg_constraint
 WHERE conrelid='saly.creative_render_copy_v1'::regclass
   AND conname='creative_render_copy_visual_shape_v1' AND convalidated;
 IF current_def IS DISTINCT FROM $v1$CHECK (((jsonb_typeof(visual) = 'object'::text) AND ((visual - ARRAY['icon'::text, 'steps'::text, 'otp_error'::text, 'field_error'::text, 'sheet'::text]) = '{}'::jsonb)))$v1$
 THEN RAISE EXCEPTION 'CREATIVE_VISUAL_SHAPE_PRESTATE_DRIFT:%',current_def; END IF;
END $guard$;
ALTER TABLE saly.creative_render_copy_v1
  DROP CONSTRAINT creative_render_copy_visual_shape_v1;
ALTER TABLE saly.creative_render_copy_v1
  ADD CONSTRAINT creative_render_copy_visual_shape_v1 CHECK (
    jsonb_typeof(visual) = 'object'
    AND (visual - ARRAY['icon','steps','otp_error','field_error','sheet',
                       'components','composition','theme_roles','theme_shape']) = '{}'::jsonb
    AND (NOT visual ? 'components' OR jsonb_typeof(visual->'components') = 'object')
    AND (NOT visual ? 'composition' OR jsonb_typeof(visual->'composition') = 'object')
    AND (NOT visual ? 'theme_roles' OR jsonb_typeof(visual->'theme_roles') = 'object')
    AND (NOT visual ? 'theme_shape' OR jsonb_typeof(visual->'theme_shape') = 'object')
    AND NOT (visual ? 'components' AND visual ? 'composition')
  );

-- Persist construction learnings in the governed EKB, not in order records.
INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,detectability,pr,source_context,source_ref,evidencia)
VALUES
('SALY-CREATIVE-VISUAL-ENVELOPE-SCHEMA-DRIFT-20261130-001','SALY_CREATIVE',
 'El renderer genérico admitía campos que el CHECK vigente rechazaba',
 'visual.components, visual.composition, visual.theme_roles y visual.theme_shape eran aceptados por Python pero no por creative_render_copy_visual_shape_v1.',
 'El contrato de persistencia no se verificó junto al contrato de render.',
 'Extensión compatible localmente con divergencia entre capas.',
 'Leer pg_constraint y el productor de spec antes de extender un envelope; probar el DDL exacto en PG17 aislado con positivos, negativos y ROLLBACK de filas históricas.',
 'CI PG17 run 46384354854 job 141730856479: CREATIVE_VISUAL_PG17_DDL|PASS|cases=11|rollback=PASS|legacy_rows_unchanged=2.',
 'LOUD_EARLY','4907','creative-patterns-generic-sets-v1','https://github.com/cristhianlujan/claude-persona-lf-patch/pull/4907',
 'Readback de CHECK v1 y prueba aislada real. No se ejecutó DDL en producción durante la construcción.'),
('SALY-CREATIVE-SYNTHETIC-TOKEN-ALIAS-DRIFT-20261130-001','SALY_CREATIVE',
 'Fixtures sintéticos sobrescribían alias compartidos de identidad',
 'Roles distintos pueden resolver al mismo token activo; el generador de fixtures asignaba valores distintos y el último ganaba.',
 'Construcción del fixture por rol sin respetar la identidad del token.',
 'Prueba de tema produce un estado que no corresponde al mapa compartido.',
 'Construir el fixture por código de token, conservar el primer valor y comprobar alias compartidos; separar resultados de pruebas sintéticas de identidad vigente.',
 'PR #4907, commit ed48d93d3de0790c6867a064fe063274746ab4fe; fixture corregido con setdefault y regresión Chromium.',
 'PROCESS_DEPENDENT','4907','creative-patterns-generic-sets-v1','https://github.com/cristhianlujan/claude-persona-lf-patch/pull/4907',
 'Pruebas sintéticas de LF, SALY-001 y CUSTOM; no equivalen a identidad productiva de un negocio nuevo.'),
('SALY-CREATIVE-REFERENCE-CATALOG-PROVENANCE-20261130-001','SALY_CREATIVE',
 'Catálogo conceptual aprobado sin fuente individual recuperable',
 'Seis referencias iniciales de accesos (A-F) no tienen descripción individual recuperada; el número de referencias no prueba correspondencia visual.',
 'La aprobación de inspiración no quedó enlazada a una fuente durable por referencia.',
 'Cobertura declarada sin identificación material de cada modelo.',
 'Persistir código de referencia, descripción aprobada, procedencia y hash cuando corresponda antes de traducirla a código. Mantener los faltantes explícitos; no sustituir ni dar por certificada la fidelidad.',
 'PR #4907 distingue 25/31 direcciones conceptuales codificadas, 6 sin fuente individual y pruebas de regresión separadas.',
 'PROCESS_DEPENDENT','4907','creative-patterns-generic-sets-v1','https://github.com/cristhianlujan/claude-persona-lf-patch/pull/4907',
 'Búsqueda en historial, repositorio y archivos sin recuperar A-F. No se atribuye equivalencia a imágenes no disponibles.')
ON CONFLICT (codigo) DO NOTHING;

INSERT INTO transversal.best_practices(categoria,titulo,practica,evidencia)
SELECT 'SALY_CREATIVE',
 '[CREATIVE-PATTERNS-PR4907] Separar paridad histórica, QA y evidencia de referencia',
 'Conservar un solo renderer y comparar recetas antiguas mediante paridad exacta de HTML y literales. Validar componentes en tres identidades sintéticas, con negativos de copy, identidad y selección. Medir DOM, QA visual, PNG/recibo/hash y fidelidad a la referencia como universos separados. No contabilizar referencias no recuperadas ni dar por desplegada una prueba aislada.',
 'PR #4907: baseline 60/60, pruebas unitarias 25/25; PG17 aislado run 46384354854 job 141730856479 PASS 11/11 con ROLLBACK. Cobertura conceptual 25/31; A-F sin fuente individual.'
WHERE NOT EXISTS (SELECT 1 FROM transversal.best_practices WHERE titulo='[CREATIVE-PATTERNS-PR4907] Separar paridad histórica, QA y evidencia de referencia');

DO $readback$
BEGIN
 IF (SELECT count(*) FROM transversal.error_knowledge
     WHERE codigo IN ('SALY-CREATIVE-VISUAL-ENVELOPE-SCHEMA-DRIFT-20261130-001',
                      'SALY-CREATIVE-SYNTHETIC-TOKEN-ALIAS-DRIFT-20261130-001',
                      'SALY-CREATIVE-REFERENCE-CATALOG-PROVENANCE-20261130-001')
       AND pr='4907' AND source_context='creative-patterns-generic-sets-v1') <> 3
 THEN RAISE EXCEPTION 'CREATIVE_PATTERNS_EKB_READBACK_MISSING'; END IF;
 IF (SELECT count(*) FROM transversal.best_practices
     WHERE titulo='[CREATIVE-PATTERNS-PR4907] Separar paridad histórica, QA y evidencia de referencia') <> 1
 THEN RAISE EXCEPTION 'CREATIVE_PATTERNS_BP_READBACK_MISSING'; END IF;
 RAISE NOTICE 'CREATIVE_PATTERNS_LEARNING_READBACK|PASS|EKB=3|BP=1';
END $readback$;
COMMIT;
