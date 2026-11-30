-- Revisión vinculada de SALY_CREATIVE_FACTORY: SKILL.md con el marco de iPhone SALY (#4928).
BEGIN;

UPDATE public.lf_skill_selection_registry_v1
SET source_revision='gitblob:6df6204ea883cc7aaa29200c39cb3461e19cea19'
WHERE skill_code='SALY_CREATIVE_FACTORY'
  AND source_revision IS DISTINCT FROM 'gitblob:6df6204ea883cc7aaa29200c39cb3461e19cea19';

DO $readback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND source_revision='gitblob:6df6204ea883cc7aaa29200c39cb3461e19cea19')
  THEN RAISE EXCEPTION 'SALY_SKILL_REVISION_FRAME_IPHONE_DRIFT'; END IF;
  RAISE NOTICE 'SALY_SKILL_REVISION_FRAME_IPHONE|PASS';
END
$readback$;

COMMIT;
