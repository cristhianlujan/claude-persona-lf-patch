-- Revisión vinculada de SALY_CREATIVE_FACTORY: SKILL.md con pulido del inicio SALY v2 (#5023).
BEGIN;

UPDATE public.lf_skill_selection_registry_v1
SET source_revision='gitblob:471d5113eb2c7d4a74c99d55db754548dd01bfae'
WHERE skill_code='SALY_CREATIVE_FACTORY'
  AND source_revision IS DISTINCT FROM 'gitblob:471d5113eb2c7d4a74c99d55db754548dd01bfae';

DO $readback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND source_revision='gitblob:471d5113eb2c7d4a74c99d55db754548dd01bfae')
  THEN RAISE EXCEPTION 'SALY_SKILL_REVISION_HOME_V2_POLISH_DRIFT'; END IF;
  RAISE NOTICE 'SALY_SKILL_REVISION_HOME_V2_POLISH|PASS';
END
$readback$;

COMMIT;
