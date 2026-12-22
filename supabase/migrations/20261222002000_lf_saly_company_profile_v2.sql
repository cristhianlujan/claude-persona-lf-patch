-- SALY company profile v2: the sealed v1 stays readable; v2 copies it and changes three rows.
-- Why: v1 (17/12/2026) forbids any commission amount while the schedule is pending and quotes
-- S/ 3,90 and S/ 6,90. On 21/12/2026 the owner set the NARANJA schedule including IGV
-- (saly.commission_tiers) and when it is shown (saly.commercial_rules), and then confirmed that
-- the schedule up to S/ 700 is not complete but is a good starting point.
-- Commission amounts stay in saly.commission_tiers only; the profile points to that table.
-- Scope: one new profile version and its rows. No change to objects, grants or v1.
-- Route only: ACT-0001 -> ACTUALIZACION_DB_LF -> LF Migration Merge Train exact-head.
BEGIN;

DO $preflight$
DECLARE v_v1 bigint;
BEGIN
 SELECT cp.id INTO v_v1 FROM saly.company_profiles cp JOIN saly.proyecto p ON p.id=cp.project_id
  WHERE p.codigo='SALY-001' AND cp.version_label='v1' AND cp.state='SEALED';
 IF v_v1 IS NULL OR (SELECT count(*) FROM saly.company_profile_fields WHERE profile_id=v_v1)<>48
 -- The three rows v2 replaces are the ones it expects.
 OR (SELECT count(*) FROM saly.company_profile_fields WHERE profile_id=v_v1 AND (
      (field='PRODUCTO' AND ordinal=14 AND statement LIKE 'Las comisiones tienen todo un rango de tramos%')
      OR (field='PRODUCTO' AND ordinal=15 AND status='PENDING')
      OR (field='AFIRMACIONES_PROHIBIDAS' AND ordinal=7 AND statement LIKE 'No mostrar montos de comisión%')))<>3
 THEN RAISE EXCEPTION 'SALY_COMPANY_PROFILE_V2_BASELINE_DRIFT'; END IF;
 IF EXISTS (SELECT 1 FROM saly.company_profiles cp JOIN saly.proyecto p ON p.id=cp.project_id
            WHERE p.codigo='SALY-001' AND cp.version_label<>'v1')
 THEN RAISE EXCEPTION 'SALY_COMPANY_PROFILE_V2_ALREADY_PRESENT'; END IF;
 -- The statements below describe this schedule; if it changed, they must be written again.
 IF (SELECT max(t.amount_to) FROM saly.commission_tiers t JOIN saly.proyecto p ON p.id=t.project_id
     WHERE p.codigo='SALY-001' AND t.schedule_label='NARANJA' AND t.includes_igv) IS DISTINCT FROM 700
 OR NOT EXISTS (SELECT 1 FROM saly.commercial_rules r JOIN saly.proyecto p ON p.id=r.project_id
     WHERE p.codigo='SALY-001' AND r.rule_code='MOSTRAR_COMISION_CON_IGV' AND r.status='ACTIVE')
 THEN RAISE EXCEPTION 'SALY_COMPANY_PROFILE_V2_COMMISSION_DRIFT'; END IF;
END $preflight$;

DO $seed$
DECLARE v_v1 bigint; v_v2 bigint;
BEGIN
 SELECT cp.id INTO STRICT v_v1 FROM saly.company_profiles cp JOIN saly.proyecto p ON p.id=cp.project_id
  WHERE p.codigo='SALY-001' AND cp.version_label='v1';
 INSERT INTO saly.company_profiles(project_id,version_label,provenance)
 SELECT id,'v2','Versión v2: copia de v1 con la comisión según las decisiones del propietario del 21/12/2026; la tabla llega hasta S/ 700 y es un punto de partida, no la tabla completa.'
 FROM saly.proyecto WHERE codigo='SALY-001' RETURNING id INTO v_v2;

 INSERT INTO saly.company_profile_fields(profile_id,field,ordinal,status,statement,source,pending_question)
 SELECT v_v2,field,ordinal,status,statement,source,pending_question
 FROM saly.company_profile_fields
 WHERE profile_id=v_v1 AND (field,ordinal) NOT IN
   (('PRODUCTO',14),('PRODUCTO',15),('AFIRMACIONES_PROHIBIDAS',7));

 INSERT INTO saly.company_profile_fields(profile_id,field,ordinal,status,statement,source,pending_question) VALUES
  (v_v2,'PRODUCTO',14,'CONFIRMED','La comisión va por tramos según el monto e incluye IGV. Los montos vigentes están solo en la tabla de comisiones (columna Naranja), que por ahora es parcial: faltan los tramos superiores.','Decisión del propietario, 21/12/2026: saly.commission_tiers, tabla parcial',NULL),
  (v_v2,'PRODUCTO',15,'PENDING',NULL,NULL,'¿Cuáles son los tramos de comisión desde S/ 700 y cuál es el tope: S/ 1.500 o S/ 2.000?'),
  (v_v2,'AFIRMACIONES_PROHIBIDAS',7,'CONFIRMED','No mostrar montos de comisión fuera de las piezas de precio o del concepto de los más baratos. En ellas, solo el mínimo vigente, con «desde» e incluido IGV. No presentar la tabla actual como completa ni su último tramo como tope.','Decisión del propietario, 21/12/2026: saly.commercial_rules, tabla parcial',NULL);

 UPDATE saly.company_profiles SET state='SEALED' WHERE id=v_v2;
END $seed$;

DO $postflight$
DECLARE v jsonb; v1 jsonb;
BEGIN
 v:=saly.company_profile_v1('SALY-001'); v1:=saly.company_profile_v1('SALY-001','v1');
 IF v->>'version_label'<>'v2' OR v1->>'version_label'<>'v1'
 OR jsonb_array_length(v->'pending')<>1
 OR (SELECT count(*) FROM jsonb_object_keys(v->'fields'))<>8
 OR (SELECT count(*) FROM saly.company_profile_fields f JOIN saly.company_profiles cp ON cp.id=f.profile_id
     JOIN saly.proyecto p ON p.id=cp.project_id WHERE p.codigo='SALY-001' AND cp.version_label='v2')<>48
 OR v::text LIKE '%3,90%' OR v::text LIKE '%6,90%'
 -- Everything except those three rows is identical to v1.
 OR (v->'fields') - 'PRODUCTO' - 'AFIRMACIONES_PROHIBIDAS' IS DISTINCT FROM (v1->'fields') - 'PRODUCTO' - 'AFIRMACIONES_PROHIBIDAS'
 OR (v#>'{fields,PRODUCTO}') - 13 IS DISTINCT FROM (v1#>'{fields,PRODUCTO}') - 13
 OR (v#>'{fields,AFIRMACIONES_PROHIBIDAS}') - 6 IS DISTINCT FROM (v1#>'{fields,AFIRMACIONES_PROHIBIDAS}') - 6
 THEN RAISE EXCEPTION 'SALY_COMPANY_PROFILE_V2_DRIFT'; END IF;
END $postflight$;

COMMIT;
