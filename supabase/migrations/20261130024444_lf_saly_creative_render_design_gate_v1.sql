-- Paso 5 del plan de calidad de la skill: el control de diseño design_qa_v1 es
-- obligatorio también en el registro. Un render sin design_qa o con puntaje < 5
-- no se registra, aunque alguien salte el renderer. Además actualiza la revisión
-- de la skill (v1.2, criterios de diseño) en el registro del Router.
BEGIN;

CREATE OR REPLACE FUNCTION saly.creative_render_design_gate_v1()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'pg_catalog', 'saly', 'pg_temp'
AS $function$
DECLARE q jsonb;
BEGIN
  q := NEW.render_receipt->'design_qa';
  IF jsonb_typeof(q) IS DISTINCT FROM 'object'
     OR q->>'schema_version' IS DISTINCT FROM 'DESIGN_QA_V1_MEASURED'
     OR coalesce(q->>'score','') !~ '^[0-6]$'
     OR (q->>'score')::int < 5
     OR jsonb_typeof(q->'keys') IS DISTINCT FROM 'object'
     OR (SELECT count(*) FROM jsonb_object_keys(q->'keys') k
         WHERE k IN ('visual_anchor','single_hero','semantic_active_colors_min_2',
                     'balanced_space','cta_anchored_or_not_applicable','max_3_accents')) <> 6
     OR (SELECT count(*) FROM jsonb_each(q->'keys') e
         WHERE e.value->>'score'='1' AND nullif(btrim(e.value->>'evidence'),'') IS NOT NULL)
        <> (q->>'score')::int
  THEN RAISE EXCEPTION 'SALY_RENDER_DESIGN_QA_REQUIRED'; END IF;
  RETURN NEW;
END
$function$;
REVOKE ALL ON FUNCTION saly.creative_render_design_gate_v1() FROM PUBLIC;

CREATE TRIGGER trg_creative_renders_design_gate_v1
BEFORE INSERT ON saly.creative_renders_v1
FOR EACH ROW EXECUTE FUNCTION saly.creative_render_design_gate_v1();

UPDATE public.lf_skill_selection_registry_v1
SET source_revision='gitblob:15778b3ad5a8df7506a80eb090a8c8992311dee6'
WHERE skill_code='SALY_CREATIVE_FACTORY'
  AND source_revision='gitblob:031c8a6ee1686b4612cc233a5fd92a5cebfe6bb3';

DO $readback$
BEGIN
  IF NOT FOUND AND NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY'
        AND source_revision='gitblob:15778b3ad5a8df7506a80eb090a8c8992311dee6')
  THEN RAISE EXCEPTION 'SALY_DESIGN_GATE_SKILL_REVISION_DRIFT'; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_creative_renders_design_gate_v1')
  THEN RAISE EXCEPTION 'SALY_DESIGN_GATE_TRIGGER_MISSING'; END IF;
  RAISE NOTICE 'SALY_DESIGN_GATE|PASS';
END
$readback$;

COMMIT;
