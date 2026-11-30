-- Revisión vinculada de SALY_CREATIVE_FACTORY: SKILL.md con el componente action_card (#4920).
BEGIN;

UPDATE public.lf_skill_selection_registry_v1
SET source_revision='gitblob:922983bec765858ce22417bbba31f1ae72f13f48'
WHERE skill_code='SALY_CREATIVE_FACTORY'
  AND source_revision IS DISTINCT FROM 'gitblob:922983bec765858ce22417bbba31f1ae72f13f48';

DO $readback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND source_revision='gitblob:922983bec765858ce22417bbba31f1ae72f13f48')
  THEN RAISE EXCEPTION 'SALY_SKILL_REVISION_ACTION_CARD_DRIFT'; END IF;
  RAISE NOTICE 'SALY_SKILL_REVISION_ACTION_CARD|PASS';
END
$readback$;

COMMIT;
