-- SALY campaign colors, moments and commission v1 (one migration: the train takes one per PR).
-- Part 1: approval of the campaign colors coral and lima with the owner's usage rules.
-- Part 2: campaign moments, commission tiers including IGV and commercial rules.
--
-- Part 1 notes:
-- Owner approval of the two SALY campaign colors chosen on 2026-12-20 21:32 America/Lima ("Ponle")
-- and confirmed on 2026-12-21 14:22 America/Lima: coral #F26B52 and lima #B8F227.
-- Usage rules approved with them (owner chose the lighter version on 2026-12-21 17:18 Lima):
-- the brand fixes role, contrast (as text only on navy #081631: coral 5.99:1, lima 13.48:1),
-- caps (10% each, 15% together) and blocked uses; the creative decides whether, where and how much.
-- Same pattern as 20261124173258: the original candidate version is preserved and a new
-- APPROVED version is added; nothing else in the identity changes.
-- Part 2 notes:
-- SALY campaign moments, commission tiers and commercial rules v1.
-- Owner decisions of 2026-12-21 (voice), kept in tables so they can be worked on later and
-- never fixed in code:
--  * campaign moments in two levels (market; inside each client company), with what is still
--    to be defined per moment (formats, CTA types, tone, main message) marked PENDIENTE;
--  * the commission schedule including IGV, column "Naranja", shown "desde S/ 3.60";
--  * commercial rules: the owner-declared claim "Somos la comisión más baja", when the
--    commission with IGV is shown (pricing pieces and the lowest-price concept), and the
--    WhatsApp number for the CTA of printed pieces.
-- Scope: three new private tables and their rows. No change to existing objects.
-- App roles (anon, authenticated) get no access; pg_read_all_data reads them as any table.
-- Route only: ACT-0001 -> ACTUALIZACION_DB_LF -> LF Migration Merge Train exact-head.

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


DO $preflight$
BEGIN
 IF (SELECT count(*) FROM saly.proyecto WHERE codigo='SALY-001' AND estado='ACTIVO')<>1
 THEN RAISE EXCEPTION 'SALY_CAMPAIGN_MOMENTS_BASELINE_DRIFT'; END IF;
 IF to_regclass('saly.campaign_moments') IS NOT NULL
 OR to_regclass('saly.commission_tiers') IS NOT NULL
 OR to_regclass('saly.commercial_rules') IS NOT NULL
 THEN RAISE EXCEPTION 'SALY_CAMPAIGN_MOMENTS_ALREADY_PRESENT'; END IF;
END $preflight$;

-- What each moment still needs is a column that stays NULL until the owner defines it;
-- definition_status says whether the moment is complete.
CREATE TABLE saly.campaign_moments (
 id bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
 project_id bigint NOT NULL REFERENCES saly.proyecto(id) ON DELETE RESTRICT,
 moment_code text NOT NULL CHECK (moment_code ~ '^[A-Z]+(_[A-Z0-9]+)*$' AND length(moment_code)<=40),
 level text NOT NULL CHECK (level IN ('MERCADO','EMPRESA_CLIENTE')),
 ordinal smallint NOT NULL CHECK (ordinal BETWEEN 1 AND 20),
 name text NOT NULL CHECK (length(btrim(name)) BETWEEN 1 AND 80),
 purpose text NOT NULL CHECK (length(btrim(purpose)) BETWEEN 1 AND 300),
 formats text[] CHECK (formats IS NULL OR cardinality(formats) BETWEEN 1 AND 12),
 cta_types text[] CHECK (cta_types IS NULL OR cardinality(cta_types) BETWEEN 1 AND 8),
 tone text CHECK (tone IS NULL OR length(btrim(tone)) BETWEEN 1 AND 300),
 main_message text CHECK (main_message IS NULL OR length(btrim(main_message)) BETWEEN 1 AND 300),
 definition_status text NOT NULL DEFAULT 'PENDIENTE' CHECK (definition_status IN ('PENDIENTE','DEFINIDO')),
 source text NOT NULL CHECK (length(btrim(source)) BETWEEN 1 AND 200),
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(project_id, moment_code),
 UNIQUE(project_id, level, ordinal),
 CONSTRAINT campaign_moment_defined_chk CHECK (definition_status='PENDIENTE'
   OR (formats IS NOT NULL AND cta_types IS NOT NULL AND tone IS NOT NULL AND main_message IS NOT NULL))
);

-- Commission in soles including IGV, by advance amount range, as the owner gave it.
CREATE TABLE saly.commission_tiers (
 id bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
 project_id bigint NOT NULL REFERENCES saly.proyecto(id) ON DELETE RESTRICT,
 schedule_label text NOT NULL CHECK (schedule_label ~ '^[A-Z]+$'),
 amount_from numeric(10,2) NOT NULL CHECK (amount_from >= 0),
 amount_to numeric(10,2) NOT NULL,
 commission_pen numeric(10,2) NOT NULL CHECK (commission_pen > 0),
 includes_igv boolean NOT NULL CHECK (includes_igv),
 source text NOT NULL CHECK (length(btrim(source)) BETWEEN 1 AND 200),
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(project_id, schedule_label, amount_from),
 CONSTRAINT commission_tier_range_chk CHECK (amount_to > amount_from)
);

-- Rules the creative chain reads: a claim the owner declared, when a figure is shown, a
-- contact channel. applies_when names the pieces or concepts where the rule holds.
CREATE TABLE saly.commercial_rules (
 id bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
 project_id bigint NOT NULL REFERENCES saly.proyecto(id) ON DELETE RESTRICT,
 rule_code text NOT NULL CHECK (rule_code ~ '^[A-Z]+(_[A-Z0-9]+)*$' AND length(rule_code)<=60),
 kind text NOT NULL CHECK (kind IN ('CLAIM','DISPLAY_RULE','CONTACT_CHANNEL')),
 statement text NOT NULL CHECK (length(btrim(statement)) BETWEEN 1 AND 300 AND statement !~ '[[:cntrl:]<>]'),
 applies_when text[] NOT NULL CHECK (cardinality(applies_when) BETWEEN 1 AND 8),
 status text NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE','RETIRED')),
 source_kind text NOT NULL CHECK (source_kind IN ('OWNER_DECISION','STUDY','TABLE')),
 source text NOT NULL CHECK (length(btrim(source)) BETWEEN 1 AND 200),
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(project_id, rule_code)
);

ALTER TABLE saly.campaign_moments ENABLE ROW LEVEL SECURITY;
ALTER TABLE saly.campaign_moments FORCE ROW LEVEL SECURITY;
ALTER TABLE saly.commission_tiers ENABLE ROW LEVEL SECURITY;
ALTER TABLE saly.commission_tiers FORCE ROW LEVEL SECURITY;
ALTER TABLE saly.commercial_rules ENABLE ROW LEVEL SECURITY;
ALTER TABLE saly.commercial_rules FORCE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE saly.campaign_moments, saly.commission_tiers, saly.commercial_rules FROM PUBLIC;
DO $revoke$
DECLARE r text;
BEGIN
 FOREACH r IN ARRAY ARRAY['anon','authenticated'] LOOP
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname=r) THEN
   EXECUTE format('REVOKE ALL ON TABLE saly.campaign_moments, saly.commission_tiers, saly.commercial_rules FROM %I', r);
  END IF;
 END LOOP;
END $revoke$;

INSERT INTO saly.campaign_moments(project_id, moment_code, level, ordinal, name, purpose, source)
SELECT p.id, m.code, m.level, m.ord, m.name, m.purpose,
       'OWNER_VOICE_DECISION:2026-12-21T17:38-05:00:SALY_CAMPAIGN_MOMENTS'
FROM saly.proyecto p
CROSS JOIN (VALUES
 ('POSICIONAMIENTO','MERCADO',1,'Posicionamiento de SALY','Que la marca se conozca y se asocie a la billetera de emergencia.'),
 ('ADQUISICION_B2B','MERCADO',2,'Adquisición B2B','Conseguir empresas cliente que firmen convenio.'),
 ('INTRIGA_INTERNA','EMPRESA_CLIENTE',1,'Intriga interna','Generar expectativa antes del lanzamiento en la empresa.'),
 ('LANZAMIENTO','EMPRESA_CLIENTE',2,'Lanzamiento / activación','Que los trabajadores se enteren y se registren.'),
 ('USO','EMPRESA_CLIENTE',3,'Uso','Que los trabajadores que ya lo tienen lo usen ante un imprevisto.'),
 ('APRENDIZAJE','EMPRESA_CLIENTE',4,'Aprendizaje','Enseñar cómo usar SALY.'),
 ('FIDELIZACION','EMPRESA_CLIENTE',5,'Fidelización','Que sigan usándolo y lo recomienden.')
) m(code, level, ord, name, purpose)
WHERE p.codigo='SALY-001';

INSERT INTO saly.commission_tiers(project_id, schedule_label, amount_from, amount_to, commission_pen, includes_igv, source)
SELECT p.id, 'NARANJA', t.f, t.t, t.c, true, 'OWNER_VOICE_DECISION:2026-12-21:SALY_COMMISSION_NARANJA_IGV'
FROM saly.proyecto p
CROSS JOIN (VALUES (20,50,3.60),(50,100,6.90),(100,200,10.60),(200,300,13.90),
                   (300,400,17.60),(400,500,20.90),(500,600,33.42),(600,700,41.77)) t(f, t, c)
WHERE p.codigo='SALY-001';

INSERT INTO saly.commercial_rules(project_id, rule_code, kind, statement, applies_when, source_kind, source)
SELECT p.id, r.code, r.kind, r.statement, r.applies, 'OWNER_DECISION', r.source
FROM saly.proyecto p
CROSS JOIN (VALUES
 ('COMISION_MAS_BAJA','CLAIM','Somos la comisión más baja.',
  ARRAY['PIEZA_DE_PRECIO','CONCEPTO_MAS_BARATOS'],
  'OWNER_VOICE_DECISION:2026-12-21T17:34-05:00:SALY_LOWEST_COMMISSION_CLAIM'),
 ('MOSTRAR_COMISION_CON_IGV','DISPLAY_RULE',
  'Mostrar la comisión incluido IGV desde la tabla NARANJA, con el mínimo como «desde S/ 3.60».',
  ARRAY['PIEZA_DE_PRECIO','CONCEPTO_MAS_BARATOS'],
  'OWNER_VOICE_DECISION:2026-12-21T17:34-05:00:SALY_COMMISSION_DISPLAY'),
 ('WHATSAPP_CTA_IMPRESO','CONTACT_CHANNEL','965 647 454',
  ARRAY['CTA_IMPRESO'],
  'OWNER_VOICE_DECISION:2026-12-21:SALY_PRINT_CTA_WHATSAPP')
) r(code, kind, statement, applies, source)
WHERE p.codigo='SALY-001';

DO $postflight$
DECLARE r text;
BEGIN
 IF (SELECT count(*) FROM saly.campaign_moments WHERE definition_status='PENDIENTE')<>7
 OR (SELECT count(*) FROM saly.campaign_moments WHERE level='MERCADO')<>2
 THEN RAISE EXCEPTION 'SALY_CAMPAIGN_MOMENTS_ROWS'; END IF;
 IF (SELECT count(*) FROM saly.commission_tiers WHERE schedule_label='NARANJA' AND includes_igv)<>8
 OR (SELECT min(commission_pen) FROM saly.commission_tiers WHERE schedule_label='NARANJA')<>3.60
 THEN RAISE EXCEPTION 'SALY_COMMISSION_TIERS_ROWS'; END IF;
 IF (SELECT count(*) FROM saly.commercial_rules WHERE status='ACTIVE')<>3
 THEN RAISE EXCEPTION 'SALY_COMMERCIAL_RULES_ROWS'; END IF;
 FOREACH r IN ARRAY ARRAY['anon','authenticated'] LOOP
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname=r) AND (
     has_table_privilege(r,'saly.campaign_moments','SELECT')
     OR has_table_privilege(r,'saly.commission_tiers','SELECT')
     OR has_table_privilege(r,'saly.commercial_rules','SELECT'))
  THEN RAISE EXCEPTION 'SALY_CAMPAIGN_MOMENTS_APP_ROLE_ACCESS'; END IF;
 END LOOP;
END $postflight$;

COMMIT;
