-- Revisión vinculada de SALY_CREATIVE_FACTORY: SKILL.md con lenguaje del Home en todas las pantallas (#5033).
BEGIN;

UPDATE public.lf_skill_selection_registry_v1
SET source_revision='gitblob:ec6a97a55b20a5ea3292b81ef6bb374d2a4a9380'
WHERE skill_code='SALY_CREATIVE_FACTORY'
  AND source_revision IS DISTINCT FROM 'gitblob:ec6a97a55b20a5ea3292b81ef6bb374d2a4a9380';

DO $readback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND source_revision='gitblob:ec6a97a55b20a5ea3292b81ef6bb374d2a4a9380')
  THEN RAISE EXCEPTION 'SALY_SKILL_REVISION_SPEC_ALL_DRIFT'; END IF;
  RAISE NOTICE 'SALY_SKILL_REVISION_SPEC_ALL|PASS';
END
$readback$;

COMMIT;
