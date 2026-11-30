-- Revisión vinculada de SALY_CREATIVE_FACTORY: SKILL.md con los componentes guide_card e info_split (#4914)
-- y los cambios de catálogo mergeados desde la v1.5 (el registro seguía en gitblob:ad3f7f9c…).
BEGIN;

UPDATE public.lf_skill_selection_registry_v1
SET source_revision='gitblob:dfb710361e5257944107138b4a005fe78152a694'
WHERE skill_code='SALY_CREATIVE_FACTORY'
  AND source_revision IS DISTINCT FROM 'gitblob:dfb710361e5257944107138b4a005fe78152a694';

DO $readback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND source_revision='gitblob:dfb710361e5257944107138b4a005fe78152a694')
  THEN RAISE EXCEPTION 'SALY_SKILL_REVISION_COMPONENTS_DRIFT'; END IF;
  RAISE NOTICE 'SALY_SKILL_REVISION_COMPONENTS|PASS';
END
$readback$;

COMMIT;
