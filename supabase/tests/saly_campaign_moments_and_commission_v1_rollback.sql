-- Rollback test for 20261221220000_lf_saly_campaign_colors_moments_commission_v1 (part 2).
-- Runs after the migration, inside a transaction that is rolled back.
BEGIN;
DO $t$
DECLARE n int;
BEGIN
 -- T1: seven moments in two levels, all pending definition.
 SELECT count(*) INTO n FROM saly.campaign_moments m JOIN saly.proyecto p ON p.id=m.project_id
  WHERE p.codigo='SALY-001' AND m.definition_status='PENDIENTE' AND m.formats IS NULL AND m.tone IS NULL;
 IF n<>7 THEN RAISE EXCEPTION 'T1_MOMENTS %', n; END IF;
 -- T2: a moment cannot be marked DEFINIDO while something is still missing.
 BEGIN
  UPDATE saly.campaign_moments SET definition_status='DEFINIDO', formats=ARRAY['AFICHE'] WHERE moment_code='USO';
  RAISE EXCEPTION 'T2_DEFINED_WITH_GAPS_ACCEPTED';
 EXCEPTION WHEN check_violation THEN NULL;
 END;
 -- T3: the Naranja schedule, including IGV, starts at S/ 3.60 and ends at 41.77 for 600-700.
 IF (SELECT min(commission_pen) FROM saly.commission_tiers WHERE schedule_label='NARANJA')<>3.60
 OR (SELECT commission_pen FROM saly.commission_tiers WHERE schedule_label='NARANJA' AND amount_from=600)<>41.77
 OR EXISTS (SELECT 1 FROM saly.commission_tiers WHERE NOT includes_igv)
 THEN RAISE EXCEPTION 'T3_TIERS'; END IF;
 -- T4: a commission without IGV is refused.
 BEGIN
  INSERT INTO saly.commission_tiers(project_id, schedule_label, amount_from, amount_to, commission_pen, includes_igv, source)
  SELECT id,'NARANJA',700,800,50,false,'TEST' FROM saly.proyecto WHERE codigo='SALY-001';
  RAISE EXCEPTION 'T4_NO_IGV_ACCEPTED';
 EXCEPTION WHEN check_violation THEN NULL;
 END;
 -- T5: the claim and the display rule apply to pricing pieces; the WhatsApp channel to print.
 IF NOT EXISTS (SELECT 1 FROM saly.commercial_rules WHERE rule_code='COMISION_MAS_BAJA' AND kind='CLAIM'
                AND 'CONCEPTO_MAS_BARATOS'=ANY(applies_when) AND source_kind='OWNER_DECISION')
 OR NOT EXISTS (SELECT 1 FROM saly.commercial_rules WHERE rule_code='MOSTRAR_COMISION_CON_IGV'
                AND 'PIEZA_DE_PRECIO'=ANY(applies_when))
 OR NOT EXISTS (SELECT 1 FROM saly.commercial_rules WHERE rule_code='WHATSAPP_CTA_IMPRESO'
                AND statement='965 647 454' AND applies_when=ARRAY['CTA_IMPRESO'])
 THEN RAISE EXCEPTION 'T5_RULES'; END IF;
 RAISE NOTICE 'SALY_CAMPAIGN_MOMENTS_COMMISSION_V1_ROLLBACK_OK 5/5';
END $t$;
ROLLBACK;
