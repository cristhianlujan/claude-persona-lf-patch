-- SALY company profile v3: copy of v2 with one statement reworded; v1 and v2 stay readable.
-- Why: in AFIRMACIONES_PROHIBIDAS a phrase between angle quotes is a phrase the pieces may not
-- say (saly_language_review_v1 reads it that way). Row 7 of v2 quoted the word "desde" to say it
-- is REQUIRED next to the commission, so the reviewer would refuse every text that says "desde".
-- v3 says the same without the quotes. Nothing else changes.
-- Scope: one new profile version and its rows. No change to objects, grants, v1 or v2.
-- Route only: ACT-0001 -> ACTUALIZACION_DB_LF -> LF Migration Merge Train exact-head.
BEGIN;

DO $preflight$
DECLARE v_v2 bigint;
BEGIN
 SELECT cp.id INTO v_v2 FROM saly.company_profiles cp JOIN saly.proyecto p ON p.id=cp.project_id
  WHERE p.codigo='SALY-001' AND cp.version_label='v2' AND cp.state='SEALED';
 IF v_v2 IS NULL OR (SELECT count(*) FROM saly.company_profile_fields WHERE profile_id=v_v2)<>48
 OR NOT EXISTS (SELECT 1 FROM saly.company_profile_fields WHERE profile_id=v_v2
      AND field='AFIRMACIONES_PROHIBIDAS' AND ordinal=7 AND statement LIKE '%con «desde» e incluido IGV.%')
 THEN RAISE EXCEPTION 'SALY_COMPANY_PROFILE_V3_BASELINE_DRIFT'; END IF;
 IF EXISTS (SELECT 1 FROM saly.company_profiles cp JOIN saly.proyecto p ON p.id=cp.project_id
            WHERE p.codigo='SALY-001' AND cp.version_label NOT IN ('v1','v2'))
 THEN RAISE EXCEPTION 'SALY_COMPANY_PROFILE_V3_ALREADY_PRESENT'; END IF;
END $preflight$;

DO $seed$
DECLARE v_v2 bigint; v_v3 bigint;
BEGIN
 SELECT cp.id INTO STRICT v_v2 FROM saly.company_profiles cp JOIN saly.proyecto p ON p.id=cp.project_id
  WHERE p.codigo='SALY-001' AND cp.version_label='v2';
 INSERT INTO saly.company_profiles(project_id,version_label,provenance)
 SELECT id,'v3','Versión v3: copia de v2 con la regla de mostrar la comisión sin comillas, porque las comillas marcan frases prohibidas. La tabla llega hasta S/ 700 y es un punto de partida, no la tabla completa.'
 FROM saly.proyecto WHERE codigo='SALY-001' RETURNING id INTO v_v3;
 INSERT INTO saly.company_profile_fields(profile_id,field,ordinal,status,statement,source,pending_question)
 SELECT v_v3,field,ordinal,status,
        CASE WHEN field='AFIRMACIONES_PROHIBIDAS' AND ordinal=7
             THEN replace(statement,'con «desde» e incluido IGV.','con la palabra desde e incluido IGV.')
             ELSE statement END,
        source,pending_question
 FROM saly.company_profile_fields WHERE profile_id=v_v2;
 UPDATE saly.company_profiles SET state='SEALED' WHERE id=v_v3;
END $seed$;

DO $postflight$
DECLARE v jsonb; v2 jsonb; r text;
BEGIN
 v:=saly.company_profile_v1('SALY-001'); v2:=saly.company_profile_v1('SALY-001','v2');
 r:=v#>>'{fields,AFIRMACIONES_PROHIBIDAS,6,statement}';
 IF v->>'version_label'<>'v3' OR v2->>'version_label'<>'v2'
 OR r NOT LIKE '%con la palabra desde e incluido IGV.%' OR r LIKE '%«%'
 OR v->'pending' IS DISTINCT FROM v2->'pending'
 -- Everything except that row is identical to v2.
 OR (v->'fields') - 'AFIRMACIONES_PROHIBIDAS' IS DISTINCT FROM (v2->'fields') - 'AFIRMACIONES_PROHIBIDAS'
 OR (v#>'{fields,AFIRMACIONES_PROHIBIDAS}') - 6 IS DISTINCT FROM (v2#>'{fields,AFIRMACIONES_PROHIBIDAS}') - 6
 THEN RAISE EXCEPTION 'SALY_COMPANY_PROFILE_V3_DRIFT'; END IF;
END $postflight$;

COMMIT;
