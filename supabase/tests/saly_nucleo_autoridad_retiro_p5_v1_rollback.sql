-- Rollback test for 20261222235800_lf_saly_nucleo_autoridad_retiro_p5_v1.
-- Runs after the migration, inside a transaction that is rolled back.
BEGIN;
DO $t$
BEGIN
 -- T1: the owner's retirement authority exists and is in force.
 IF NOT EXISTS (SELECT 1 FROM saly.nucleo_autoridades
   WHERE codigo='P5-RETIRO-SIN-PERFILES-20261222' AND tipo='DECISION_DUENO' AND estado='VIGENTE') THEN
  RAISE EXCEPTION 'T1_AUTHORITY_MISSING';
 END IF;
 -- T2: the migration touches no rule: nothing in it deprecates or changes a version.
 IF EXISTS (SELECT 1 FROM saly.nucleo_deprecaciones WHERE autoridad='P5-RETIRO-SIN-PERFILES-20261222') THEN
  RAISE EXCEPTION 'T2_RULE_TOUCHED';
 END IF;
END $t$;
ROLLBACK;
