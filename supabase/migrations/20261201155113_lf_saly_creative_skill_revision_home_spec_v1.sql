-- Revisión vinculada de SALY_CREATIVE_FACTORY: SKILL.md con especificación visual del Home (#5030).
BEGIN;

UPDATE public.lf_skill_selection_registry_v1
SET source_revision='gitblob:e3dc84c45b23cdc383cf2eeba2ffe64e4e4a6846'
WHERE skill_code='SALY_CREATIVE_FACTORY'
  AND source_revision IS DISTINCT FROM 'gitblob:e3dc84c45b23cdc383cf2eeba2ffe64e4e4a6846';

DO $readback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND source_revision='gitblob:e3dc84c45b23cdc383cf2eeba2ffe64e4e4a6846')
  THEN RAISE EXCEPTION 'SALY_SKILL_REVISION_HOME_SPEC_DRIFT'; END IF;
  RAISE NOTICE 'SALY_SKILL_REVISION_HOME_SPEC|PASS';
END
$readback$;

COMMIT;
