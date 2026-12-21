-- Owner approval of the two SALY campaign colors chosen on 2026-12-20 21:32 America/Lima ("Ponle")
-- and confirmed on 2026-12-21 14:22 America/Lima: coral #F26B52 and lima #B8F227.
-- Usage rules approved with them (owner chose the lighter version on 2026-12-21 17:18 Lima):
-- the brand fixes role, contrast (as text only on navy #081631: coral 5.99:1, lima 13.48:1),
-- caps (10% each, 15% together) and blocked uses; the creative decides whether, where and how much.
-- Same pattern as 20261124173258: the original candidate version is preserved and a new
-- APPROVED version is added; nothing else in the identity changes.
BEGIN;
DO $approve$
DECLARE n integer;
BEGIN
 PERFORM e.id FROM saly.identity_elements e JOIN saly.proyecto p ON p.id=e.project_id
  WHERE p.codigo='SALY-001' AND e.code IN ('candidate.saly_p4_v046.color.campaign.coral_humano',
                                            'candidate.saly_p4_v046.color.campaign.lima_electrico')
  ORDER BY e.id FOR UPDATE OF e;
 -- Preflight: exactly the two DRAFT elements with one CANDIDATE version each and the exact values.
 IF (SELECT count(*) FROM saly.identity_elements e JOIN saly.proyecto p ON p.id=e.project_id
      JOIN saly.identity_versions v ON v.element_id=e.id
      WHERE p.codigo='SALY-001' AND e.status='DRAFT' AND e.family='COLOR'
      AND v.version_number=1 AND v.approval_status='CANDIDATE' AND v.valid_from IS NULL AND v.valid_to IS NULL
      AND v.channel_code='GLOBAL' AND v.audience_code='ALL'
      AND (e.code, v.value_json->'value'->>'hex') IN
       (('candidate.saly_p4_v046.color.campaign.coral_humano','#F26B52'),
        ('candidate.saly_p4_v046.color.campaign.lima_electrico','#B8F227')))<>2
  OR (SELECT count(*) FROM saly.identity_versions v JOIN saly.identity_elements e ON e.id=v.element_id
      JOIN saly.proyecto p ON p.id=e.project_id WHERE p.codigo='SALY-001'
      AND e.code IN ('candidate.saly_p4_v046.color.campaign.coral_humano',
                     'candidate.saly_p4_v046.color.campaign.lima_electrico'))<>2
 THEN RAISE EXCEPTION 'SALY_CAMPAIGN_COLORS_BASELINE_DRIFT'; END IF;
 -- The navy the rule names must be the approved one.
 IF (SELECT count(*) FROM saly.v_identity_current WHERE project_code='SALY-001'
      AND element_code='candidate.saly_ds_v1.color.ink.navy.900' AND value_json->>'value'='#081631')<>1
 THEN RAISE EXCEPTION 'SALY_CAMPAIGN_COLORS_NAVY_NOT_APPROVED'; END IF;

 INSERT INTO saly.identity_versions(element_id,version_number,channel_code,audience_code,value_json,
   approval_status,valid_from,valid_to,approval_reference,change_reason,metadata)
 SELECT v.element_id,2,v.channel_code,v.audience_code,v.value_json,'APPROVED',transaction_timestamp(),NULL,
   'OWNER_CHAT_APPROVAL:2026-12-20T21:32-05:00:SALY_CAMPAIGN_CORAL_LIMA;CONFIRMED:2026-12-21T14:22-05:00;RULES:2026-12-21T17:18-05:00',
   'Owner approved the exact existing campaign color with its text-on-navy rule; original candidate version preserved.',
   v.metadata || jsonb_build_object(
     'approval_authority','OWNER_EXPLICIT_CHAT_CONFIRMATION',
     'approval_date_local','2026-12-20',
     'confirmation_date_local','2026-12-21',
     'derived_from_version_id',v.id,
     'valid_from_meaning','REGISTRY_ACTIVATION_NOT_RETROACTIVE_DESIGN_APPROVAL',
     'token_role','ACENTO_CAMPANA',
     'usage_rule',CASE e.code WHEN 'candidate.saly_p4_v046.color.campaign.coral_humano'
       THEN $rule${"scope": "PUBLICIDAD_CAMPANA", "semantic_role": "Acento cálido de campaña: la persona y su momento cotidiano.", "allowed_usage": ["Palabra o frase corta resaltada sobre navy", "Subrayado, trazo o sello junto al titular", "Ícono o forma con significado sobre blanco", "Detalle decorativo sobre fondos claros"], "blocked_usage": ["Texto sobre blanco o fondos claros", "Texto blanco sobre coral", "CTA o botón de acción", "Montos, alertas, errores o deudas", "Pegado al verde de marca, al verde CTA o al lima", "Fondo de la pieza o bloque dominante"], "text_on": ["candidate.saly_ds_v1.color.ink.navy.900"], "text_over_it": ["candidate.saly_ds_v1.color.ink.navy.900"], "meaningful_graphic_on": ["candidate.saly_ds_v1.color.ink.navy.900", "candidate.saly_ds_v1.color.surface.white"], "max_area_pct": 10, "combined_max_area_pct": 15, "creative_freedom": ["Si usa este acento o no", "Dónde va y cuántas veces, dentro del tope", "Con qué otros colores aprobados lo combina", "El tono de la pieza"], "when_to_use": "Para resaltar lo clave de la pieza (la palabra, el momento o el gesto). El creativo lo justifica en el plano; si el color puede cambiarse sin cambiar lo que comunica, es decoración y no debe dominar.", "rule_text": "Coral: acento cálido de la persona y su momento. Como texto solo sobre navy, y lo que va encima del coral en navy. Hasta 10% de la pieza (15% junto con el lima). Nunca en el CTA, en montos, alertas o deudas, ni pegado al verde o al lima. El creativo decide si lo usa, dónde y cuánto, y lo justifica."}$rule$::jsonb
       ELSE $rule${"scope": "PUBLICIDAD_CAMPANA", "semantic_role": "Acento de energía de campaña, siempre acompañado del navy.", "allowed_usage": ["Palabra o frase corta resaltada sobre navy", "Banda, sticker o etiqueta con texto navy encima", "Subrayado o trazo sobre navy", "Detalle decorativo pequeño sobre fondos claros"], "blocked_usage": ["Texto sobre blanco o fondos claros", "Ícono o forma con significado sobre fondos claros", "Texto blanco sobre lima", "CTA o botón de acción", "Pegado al verde de marca o al coral", "Fondo de la pieza o bloque dominante"], "text_on": ["candidate.saly_ds_v1.color.ink.navy.900"], "text_over_it": ["candidate.saly_ds_v1.color.ink.navy.900"], "meaningful_graphic_on": ["candidate.saly_ds_v1.color.ink.navy.900"], "max_area_pct": 10, "combined_max_area_pct": 15, "creative_freedom": ["Si usa este acento o no", "Dónde va y cuántas veces, dentro del tope", "Con qué otros colores aprobados lo combina", "El tono de la pieza"], "when_to_use": "Para resaltar lo clave de la pieza (la palabra, el momento o el gesto). El creativo lo justifica en el plano; si el color puede cambiarse sin cambiar lo que comunica, es decoración y no debe dominar.", "rule_text": "Lima: acento de energía, siempre con navy. Como texto solo sobre navy, y lo que va encima del lima en navy. Hasta 10% de la pieza (15% junto con el coral); nunca fondo dominante. Nunca en el CTA ni pegado al verde o al coral. El creativo decide si lo usa, dónde y cuánto, y lo justifica."}$rule$::jsonb END)
 FROM saly.identity_versions v JOIN saly.identity_elements e ON e.id=v.element_id
 JOIN saly.proyecto p ON p.id=e.project_id
 WHERE p.codigo='SALY-001' AND v.version_number=1
   AND e.code IN ('candidate.saly_p4_v046.color.campaign.coral_humano',
                  'candidate.saly_p4_v046.color.campaign.lima_electrico');
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>2 THEN RAISE EXCEPTION 'SALY_CAMPAIGN_COLORS_VERSION_COUNT_MISMATCH'; END IF;

 UPDATE saly.identity_elements e SET status='ACTIVE',updated_at=transaction_timestamp()
 FROM saly.proyecto p WHERE p.id=e.project_id AND p.codigo='SALY-001' AND e.status='DRAFT'
   AND e.code IN ('candidate.saly_p4_v046.color.campaign.coral_humano',
                  'candidate.saly_p4_v046.color.campaign.lima_electrico');
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>2 THEN RAISE EXCEPTION 'SALY_CAMPAIGN_COLORS_ELEMENT_COUNT_MISMATCH'; END IF;

 -- Postflight: both are current, with the exact value and the rule.
 IF (SELECT count(*) FROM saly.v_identity_current c JOIN saly.identity_versions v ON v.id=c.version_id
      WHERE c.project_code='SALY-001' AND c.version_number=2
      AND v.metadata->'usage_rule'->'text_on'='["candidate.saly_ds_v1.color.ink.navy.900"]'::jsonb
      AND (c.element_code, c.value_json->'value'->>'hex') IN
       (('candidate.saly_p4_v046.color.campaign.coral_humano','#F26B52'),
        ('candidate.saly_p4_v046.color.campaign.lima_electrico','#B8F227')))<>2
 THEN RAISE EXCEPTION 'SALY_CAMPAIGN_COLORS_CURRENT_VIEW_MISMATCH'; END IF;
END
$approve$;
COMMIT;
