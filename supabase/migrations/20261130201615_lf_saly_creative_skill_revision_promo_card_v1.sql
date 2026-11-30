-- Revisión vinculada de SALY_CREATIVE_FACTORY: SKILL.md con el componente promo_card (#4922).
BEGIN;

UPDATE public.lf_skill_selection_registry_v1
SET source_revision='gitblob:9f0190e2a23192d9beb850aa4d486b9df0708780'
WHERE skill_code='SALY_CREATIVE_FACTORY'
  AND source_revision IS DISTINCT FROM 'gitblob:9f0190e2a23192d9beb850aa4d486b9df0708780';

DO $readback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND source_revision='gitblob:9f0190e2a23192d9beb850aa4d486b9df0708780')
  THEN RAISE EXCEPTION 'SALY_SKILL_REVISION_PROMO_CARD_DRIFT'; END IF;
  RAISE NOTICE 'SALY_SKILL_REVISION_PROMO_CARD|PASS';
END
$readback$;

COMMIT;
