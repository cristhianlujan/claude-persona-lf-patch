-- Revisión vinculada de SALY_CREATIVE_FACTORY: SKILL.md con informativas B2 y B3 (#4918).
BEGIN;

UPDATE public.lf_skill_selection_registry_v1
SET source_revision='gitblob:cd002d154bb5b51e1c1656dd68fd7e244a4da907'
WHERE skill_code='SALY_CREATIVE_FACTORY'
  AND source_revision IS DISTINCT FROM 'gitblob:cd002d154bb5b51e1c1656dd68fd7e244a4da907';

DO $readback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND source_revision='gitblob:cd002d154bb5b51e1c1656dd68fd7e244a4da907')
  THEN RAISE EXCEPTION 'SALY_SKILL_REVISION_INFO_B2B3_DRIFT'; END IF;
  RAISE NOTICE 'SALY_SKILL_REVISION_INFO_B2B3|PASS';
END
$readback$;

COMMIT;
