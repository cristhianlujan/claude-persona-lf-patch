-- Actualiza la revisión vinculada de la skill SALY_CREATIVE_FACTORY a SKILL.md v1.3
-- (biblioteca de patrones, variantes y selección dinámica; PR #4896).
BEGIN;

UPDATE public.lf_skill_selection_registry_v1
SET source_revision='gitblob:cdb225f69a75a42aa812f13d2bf0fb2aed721790'
WHERE skill_code='SALY_CREATIVE_FACTORY'
  AND source_revision='gitblob:15778b3ad5a8df7506a80eb090a8c8992311dee6';

DO $readback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY'
        AND source_revision='gitblob:cdb225f69a75a42aa812f13d2bf0fb2aed721790')
  THEN RAISE EXCEPTION 'SALY_SKILL_REVISION_V13_DRIFT'; END IF;
  RAISE NOTICE 'SALY_SKILL_REVISION_V13|PASS';
END
$readback$;

COMMIT;
