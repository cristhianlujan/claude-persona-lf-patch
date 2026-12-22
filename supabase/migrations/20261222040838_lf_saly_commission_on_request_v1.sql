-- SALY: the commission amount is shown only when the request asks for the amount.
-- Why: owner decision of 2026-12-22 (Lima 2026-12-21 22:44). Until now a piece about being the
-- cheapest (CONCEPTO_MAS_BARATOS) also showed it. That piece keeps the approved claim, without the amount.
-- Scope: applies_when and source of one row in saly.commercial_rules, and profile v4 (copy of v3
-- with row 7 of AFIRMACIONES_PROHIBIDAS reworded). No change to objects, grants, tiers, v1, v2 or v3.
-- Route only: ACT-0001 -> ACTUALIZACION_DB_LF -> LF Migration Merge Train exact-head.
BEGIN;

DO $preflight$
DECLARE v_v3 bigint;
BEGIN
 SELECT cp.id INTO v_v3 FROM saly.company_profiles cp JOIN saly.proyecto p ON p.id=cp.project_id
  WHERE p.codigo='SALY-001' AND cp.version_label='v3' AND cp.state='SEALED';
 IF v_v3 IS NULL OR (SELECT count(*) FROM saly.company_profile_fields WHERE profile_id=v_v3)<>48
 OR NOT EXISTS (SELECT 1 FROM saly.company_profile_fields WHERE profile_id=v_v3
      AND field='AFIRMACIONES_PROHIBIDAS' AND ordinal=7
      AND statement LIKE 'No mostrar montos de comisión fuera de las piezas de precio o del concepto de los más baratos. En ellas, %')
 OR NOT EXISTS (SELECT 1 FROM saly.commercial_rules r JOIN saly.proyecto p ON p.id=r.project_id
      WHERE p.codigo='SALY-001' AND r.rule_code='MOSTRAR_COMISION_CON_IGV' AND r.status='ACTIVE'
      AND r.applies_when=ARRAY['PIEZA_DE_PRECIO','CONCEPTO_MAS_BARATOS'])
 THEN RAISE EXCEPTION 'SALY_COMMISSION_ON_REQUEST_BASELINE_DRIFT'; END IF;
 IF EXISTS (SELECT 1 FROM saly.company_profiles cp JOIN saly.proyecto p ON p.id=cp.project_id
            WHERE p.codigo='SALY-001' AND cp.version_label NOT IN ('v1','v2','v3'))
 THEN RAISE EXCEPTION 'SALY_COMPANY_PROFILE_V4_ALREADY_PRESENT'; END IF;
END $preflight$;

UPDATE saly.commercial_rules r
   SET applies_when=ARRAY['PIEZA_DE_PRECIO'],
       source='OWNER_DECISION:2026-12-21T22:44-05:00:SALY_COMMISSION_ONLY_ON_REQUEST'
  FROM saly.proyecto p
 WHERE p.id=r.project_id AND p.codigo='SALY-001' AND r.rule_code='MOSTRAR_COMISION_CON_IGV';

DO $seed$
DECLARE v_v3 bigint; v_v4 bigint;
BEGIN
 SELECT cp.id INTO STRICT v_v3 FROM saly.company_profiles cp JOIN saly.proyecto p ON p.id=cp.project_id
  WHERE p.codigo='SALY-001' AND cp.version_label='v3';
 INSERT INTO saly.company_profiles(project_id,version_label,provenance)
 SELECT id,'v4','Versión v4: copia de v3; el monto de la comisión se muestra solo si el pedido lo pide. La tabla llega hasta S/ 700 y es un punto de partida, no la tabla completa.'
 FROM saly.proyecto WHERE codigo='SALY-001' RETURNING id INTO v_v4;
 INSERT INTO saly.company_profile_fields(profile_id,field,ordinal,status,statement,source,pending_question)
 SELECT v_v4,field,ordinal,status,
        CASE WHEN field='AFIRMACIONES_PROHIBIDAS' AND ordinal=7
             THEN replace(statement,'No mostrar montos de comisión fuera de las piezas de precio o del concepto de los más baratos. En ellas, ',
                                    'No mostrar montos de comisión, salvo que el pedido pida el monto. En ese caso, ')
             ELSE statement END,
        CASE WHEN field='AFIRMACIONES_PROHIBIDAS' AND ordinal=7
             THEN 'Decisión del propietario, 21/12/2026: monto solo a pedido; tabla parcial' ELSE source END,
        pending_question
 FROM saly.company_profile_fields WHERE profile_id=v_v3;
 UPDATE saly.company_profiles SET state='SEALED' WHERE id=v_v4;
END $seed$;

DO $postflight$
DECLARE v jsonb; v3 jsonb; r text;
BEGIN
 v:=saly.company_profile_v1('SALY-001'); v3:=saly.company_profile_v1('SALY-001','v3');
 r:=v#>>'{fields,AFIRMACIONES_PROHIBIDAS,6,statement}';
 IF v->>'version_label'<>'v4' OR v3->>'version_label'<>'v3'
 OR r NOT LIKE '%salvo que el pedido pida el monto. En ese caso, solo el mínimo vigente%' OR r LIKE '%«%'
 OR v->'pending' IS DISTINCT FROM v3->'pending'
 -- Everything except that row is identical to v3.
 OR (v->'fields') - 'AFIRMACIONES_PROHIBIDAS' IS DISTINCT FROM (v3->'fields') - 'AFIRMACIONES_PROHIBIDAS'
 OR (v#>'{fields,AFIRMACIONES_PROHIBIDAS}') - 6 IS DISTINCT FROM (v3#>'{fields,AFIRMACIONES_PROHIBIDAS}') - 6
 THEN RAISE EXCEPTION 'SALY_COMPANY_PROFILE_V4_DRIFT'; END IF;
 IF (SELECT array_agg(applies_when::text ORDER BY rule_code) FROM saly.commercial_rules WHERE status='ACTIVE')
    IS DISTINCT FROM ARRAY['{PIEZA_DE_PRECIO,CONCEPTO_MAS_BARATOS}','{PIEZA_DE_PRECIO}','{CTA_IMPRESO}']
 THEN RAISE EXCEPTION 'SALY_COMMERCIAL_RULES_DRIFT'; END IF;
END $postflight$;

COMMIT;
