-- Revisión vinculada de SALY_CREATIVE_FACTORY: SKILL.md con la piel aprobada SALY (#4926).
BEGIN;

UPDATE public.lf_skill_selection_registry_v1
SET source_revision='gitblob:2d96d9e05ebcc257025269540c1db7a6314ebc5a'
WHERE skill_code='SALY_CREATIVE_FACTORY'
  AND source_revision IS DISTINCT FROM 'gitblob:2d96d9e05ebcc257025269540c1db7a6314ebc5a';

DO $readback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND source_revision='gitblob:2d96d9e05ebcc257025269540c1db7a6314ebc5a')
  THEN RAISE EXCEPTION 'SALY_SKILL_REVISION_SKIN_APROBADA_DRIFT'; END IF;
  RAISE NOTICE 'SALY_SKILL_REVISION_SKIN_APROBADA|PASS';
END
$readback$;

COMMIT;
