-- Revisión vinculada de SALY_CREATIVE_FACTORY: SKILL.md con inicio SALY v2 vivo (#5009).
BEGIN;

UPDATE public.lf_skill_selection_registry_v1
SET source_revision='gitblob:aa6100ce8d2b2cdcf453327ba0c76043ec3854dd'
WHERE skill_code='SALY_CREATIVE_FACTORY'
  AND source_revision IS DISTINCT FROM 'gitblob:aa6100ce8d2b2cdcf453327ba0c76043ec3854dd';

DO $readback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND source_revision='gitblob:aa6100ce8d2b2cdcf453327ba0c76043ec3854dd')
  THEN RAISE EXCEPTION 'SALY_SKILL_REVISION_HOME_V2_VIVID_DRIFT'; END IF;
  RAISE NOTICE 'SALY_SKILL_REVISION_HOME_V2_VIVID|PASS';
END
$readback$;

COMMIT;
