-- Rollback test for 20261221220000_lf_saly_campaign_colors_moments_commission_v1.sql (part 1) (run after it).
-- Checks the approved state and the text-on-navy rule; nothing persists.
\set ON_ERROR_STOP on
BEGIN;
DO $t$
DECLARE n integer;
BEGIN
 -- T1: both colors are current for SALY-001 with their exact value.
 SELECT count(*) INTO n FROM saly.v_identity_current WHERE project_code='SALY-001' AND version_number=2
  AND (element_code, value_json->'value'->>'hex') IN
   (('candidate.saly_p4_v046.color.campaign.coral_humano','#F26B52'),
    ('candidate.saly_p4_v046.color.campaign.lima_electrico','#B8F227'));
 IF n<>2 THEN RAISE EXCEPTION 'T1_CURRENT %', n; END IF;
 -- T2: the original candidate versions are preserved unchanged.
 SELECT count(*) INTO n FROM saly.identity_versions v JOIN saly.identity_elements e ON e.id=v.element_id
  JOIN saly.proyecto p ON p.id=e.project_id WHERE p.codigo='SALY-001' AND v.version_number=1
  AND v.approval_status='CANDIDATE' AND v.valid_from IS NULL
  AND e.code IN ('candidate.saly_p4_v046.color.campaign.coral_humano','candidate.saly_p4_v046.color.campaign.lima_electrico');
 IF n<>2 THEN RAISE EXCEPTION 'T2_ORIGINAL_PRESERVED %', n; END IF;
 -- T3: the rule says text only on the approved navy, never on light backgrounds.
 SELECT count(*) INTO n FROM saly.v_identity_current c JOIN saly.identity_versions v ON v.id=c.version_id
  WHERE c.project_code='SALY-001' AND c.element_code LIKE 'candidate.saly_p4_v046.color.campaign.%'
  AND v.metadata->'usage_rule'->'text_on'='["candidate.saly_ds_v1.color.ink.navy.900"]'::jsonb
  AND (v.metadata->'usage_rule'->>'max_area_pct')::int=10 AND (v.metadata->'usage_rule'->>'combined_max_area_pct')::int=15
  AND jsonb_array_length(v.metadata->'usage_rule'->'creative_freedom')>0
  AND v.metadata->'usage_rule'->'blocked_usage' ? 'CTA o botón de acción'
  AND v.approval_reference LIKE 'OWNER_CHAT_APPROVAL:2026-12-20T21:32-05:00:%';
 IF n<>2 THEN RAISE EXCEPTION 'T3_USAGE_RULE %', n; END IF;
 -- T4: the navy the rule names is approved and current.
 IF NOT EXISTS (SELECT 1 FROM saly.v_identity_current WHERE project_code='SALY-001'
   AND element_code='candidate.saly_ds_v1.color.ink.navy.900' AND value_json->>'value'='#081631')
 THEN RAISE EXCEPTION 'T4_NAVY'; END IF;
 -- T5: a second open approved version of the same color is refused by the registry.
 BEGIN
  INSERT INTO saly.identity_versions(element_id,version_number,channel_code,audience_code,value_json,approval_status,valid_from,approval_reference)
  SELECT e.id,3,'GLOBAL','ALL','{"value":{"hex":"#000000"}}','APPROVED',now(),'T5' FROM saly.identity_elements e
   JOIN saly.proyecto p ON p.id=e.project_id WHERE p.codigo='SALY-001' AND e.code='candidate.saly_p4_v046.color.campaign.coral_humano';
  RAISE EXCEPTION 'T5_SECOND_APPROVED_ACCEPTED';
 EXCEPTION WHEN unique_violation OR exclusion_violation THEN NULL;
 END;
 RAISE NOTICE 'SALY_CAMPAIGN_CORAL_LIMA_V1_ROLLBACK_OK 5/5';
END $t$;
ROLLBACK;
