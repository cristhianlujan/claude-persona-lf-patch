-- Revisión vinculada de SALY_CREATIVE_FACTORY: SKILL.md v1.5 (recetas del flujo, PR #4900).
BEGIN;

UPDATE public.lf_skill_selection_registry_v1
SET source_revision='gitblob:ad3f7f9c5c53f638a5cf9776bd717d62d2ab0abf'
WHERE skill_code='SALY_CREATIVE_FACTORY'
  AND source_revision='gitblob:197ad6fa81072ae4a8e105b92c150790c47c47ca';

DO $readback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND source_revision='gitblob:ad3f7f9c5c53f638a5cf9776bd717d62d2ab0abf')
  THEN RAISE EXCEPTION 'SALY_SKILL_REVISION_V15_DRIFT'; END IF;
  RAISE NOTICE 'SALY_SKILL_REVISION_V15|PASS';
END
$readback$;

COMMIT;
