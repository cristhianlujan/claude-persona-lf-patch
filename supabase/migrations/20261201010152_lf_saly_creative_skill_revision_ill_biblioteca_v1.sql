-- Revisión vinculada de SALY_CREATIVE_FACTORY: SKILL.md con la biblioteca de ilustraciones GPT (#4933).
BEGIN;

UPDATE public.lf_skill_selection_registry_v1
SET source_revision='gitblob:5a2eb111360c05a4bb4d99d1c3c4e88faa1ba77d'
WHERE skill_code='SALY_CREATIVE_FACTORY'
  AND source_revision IS DISTINCT FROM 'gitblob:5a2eb111360c05a4bb4d99d1c3c4e88faa1ba77d';

DO $readback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND source_revision='gitblob:5a2eb111360c05a4bb4d99d1c3c4e88faa1ba77d')
  THEN RAISE EXCEPTION 'SALY_SKILL_REVISION_ILL_BIBLIOTECA_DRIFT'; END IF;
  RAISE NOTICE 'SALY_SKILL_REVISION_ILL_BIBLIOTECA|PASS';
END
$readback$;

COMMIT;
