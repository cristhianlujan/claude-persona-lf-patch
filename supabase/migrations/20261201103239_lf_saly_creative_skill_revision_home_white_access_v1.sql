-- Revisión vinculada de SALY_CREATIVE_FACTORY: SKILL.md con tarjeta del monto blanca y accesos con nombre (#4996).
BEGIN;

UPDATE public.lf_skill_selection_registry_v1
SET source_revision='gitblob:272988561c0dbdae60f5061efb1b5055b7868944'
WHERE skill_code='SALY_CREATIVE_FACTORY'
  AND source_revision IS DISTINCT FROM 'gitblob:272988561c0dbdae60f5061efb1b5055b7868944';

DO $readback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND source_revision='gitblob:272988561c0dbdae60f5061efb1b5055b7868944')
  THEN RAISE EXCEPTION 'SALY_SKILL_REVISION_HOME_WHITE_ACCESS_DRIFT'; END IF;
  RAISE NOTICE 'SALY_SKILL_REVISION_HOME_WHITE_ACCESS|PASS';
END
$readback$;

COMMIT;
