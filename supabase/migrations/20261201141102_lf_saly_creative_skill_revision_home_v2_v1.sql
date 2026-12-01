-- Revisión vinculada de SALY_CREATIVE_FACTORY: SKILL.md con inicio SALY v2 según referencia del dueño (#5001).
BEGIN;

UPDATE public.lf_skill_selection_registry_v1
SET source_revision='gitblob:26cbc0b2cdcfd59e7b01116cae3a7efacc216c63'
WHERE skill_code='SALY_CREATIVE_FACTORY'
  AND source_revision IS DISTINCT FROM 'gitblob:26cbc0b2cdcfd59e7b01116cae3a7efacc216c63';

DO $readback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND source_revision='gitblob:26cbc0b2cdcfd59e7b01116cae3a7efacc216c63')
  THEN RAISE EXCEPTION 'SALY_SKILL_REVISION_HOME_V2_DRIFT'; END IF;
  RAISE NOTICE 'SALY_SKILL_REVISION_HOME_V2|PASS';
END
$readback$;

COMMIT;
