-- Revisión vinculada de SALY_CREATIVE_FACTORY: SKILL.md con el componente tx_summary (#4924).
BEGIN;

UPDATE public.lf_skill_selection_registry_v1
SET source_revision='gitblob:6a71ef37505d6eae9deb9b7351cb3bd411b7ffc5'
WHERE skill_code='SALY_CREATIVE_FACTORY'
  AND source_revision IS DISTINCT FROM 'gitblob:6a71ef37505d6eae9deb9b7351cb3bd411b7ffc5';

DO $readback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND source_revision='gitblob:6a71ef37505d6eae9deb9b7351cb3bd411b7ffc5')
  THEN RAISE EXCEPTION 'SALY_SKILL_REVISION_TX_SUMMARY_DRIFT'; END IF;
  RAISE NOTICE 'SALY_SKILL_REVISION_TX_SUMMARY|PASS';
END
$readback$;

COMMIT;
