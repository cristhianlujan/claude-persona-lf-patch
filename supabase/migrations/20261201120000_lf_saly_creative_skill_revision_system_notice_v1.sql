-- Revisión vinculada de SALY_CREATIVE_FACTORY: SKILL.md con aviso del sistema system_notice (#4998).
BEGIN;

UPDATE public.lf_skill_selection_registry_v1
SET source_revision='gitblob:00e38d9365734629c9f0e9569c3de19830be9513'
WHERE skill_code='SALY_CREATIVE_FACTORY'
  AND source_revision IS DISTINCT FROM 'gitblob:00e38d9365734629c9f0e9569c3de19830be9513';

DO $readback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND source_revision='gitblob:00e38d9365734629c9f0e9569c3de19830be9513')
  THEN RAISE EXCEPTION 'SALY_SKILL_REVISION_SYSTEM_NOTICE_DRIFT'; END IF;
  RAISE NOTICE 'SALY_SKILL_REVISION_SYSTEM_NOTICE|PASS';
END
$readback$;

COMMIT;
