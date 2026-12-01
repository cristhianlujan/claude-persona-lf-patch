-- Revisión vinculada de SALY_CREATIVE_FACTORY: SKILL.md con tarjetas de estado y alertas (#4991).
BEGIN;

UPDATE public.lf_skill_selection_registry_v1
SET source_revision='gitblob:eaec723332e70a5e2b40afea9cae2cc8174684ad'
WHERE skill_code='SALY_CREATIVE_FACTORY'
  AND source_revision IS DISTINCT FROM 'gitblob:eaec723332e70a5e2b40afea9cae2cc8174684ad';

DO $readback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND source_revision='gitblob:eaec723332e70a5e2b40afea9cae2cc8174684ad')
  THEN RAISE EXCEPTION 'SALY_SKILL_REVISION_STATUS_CARD_DRIFT'; END IF;
  RAISE NOTICE 'SALY_SKILL_REVISION_STATUS_CARD|PASS';
END
$readback$;

COMMIT;
