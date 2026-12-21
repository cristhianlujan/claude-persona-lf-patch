BEGIN;
CREATE SCHEMA IF NOT EXISTS private;
CREATE TABLE public.lf_operation_execution(execution_id text PRIMARY KEY,operation_code text,
 updated_at timestamptz,started_at timestamptz,status text,completed_at timestamptz,lease_owner text,lease_expires_at timestamptz);
CREATE TABLE public.lf_operation_execution_steps(execution_id text,observed_at timestamptz);
CREATE TABLE private.lf_execution_pins_v1(execution_id text,pin_kind text,pin_sha256 text);
CREATE TABLE private.lf_harness_dispatch_v1(execution_id text,status text);
-- LEGACY_TABLE
-- OPEN_VIEW
CREATE TEMP TABLE sample AS SELECT * FROM (VALUES
-- EXACT_ROWS
) t(id,op,stamp,steps,pins,revision,disposition);
INSERT INTO public.lf_operation_execution
 SELECT id,op,stamp,stamp,'IN_PROGRESS',NULL,NULL,NULL FROM sample;
INSERT INTO public.lf_operation_execution_steps SELECT id,stamp FROM sample,generate_series(1,steps);
INSERT INTO private.lf_execution_pins_v1
 SELECT id,CASE WHEN i=1 THEN 'OPERATION_REVISION' ELSE 'OTHER' END,revision FROM sample,generate_series(1,pins) i;
INSERT INTO public.lf_operation_execution VALUES ('outside','OTHER',now(),now(),'IN_PROGRESS',NULL,NULL,NULL);
INSERT INTO private.lf_execution_pins_v1 VALUES ('outside','OWNER_LANE','owner');
DO $test$
BEGIN
 INSERT INTO private.lf_execution_pins_v1 SELECT min(id),'OWNER_LANE','owner' FROM sample;
 UPDATE public.lf_operation_execution SET lease_owner='live',lease_expires_at=now()+interval '1 hour'
 WHERE execution_id=(SELECT max(id) FROM sample);
 UPDATE private.lf_execution_pins_v1 SET pin_sha256='drift' WHERE execution_id LIKE '%5704F098%' AND pin_kind='OPERATION_REVISION';
 INSERT INTO private.lf_harness_dispatch_v1 SELECT id,'QUEUED' FROM sample WHERE id LIKE '%6267DF78%';
 BEGIN
   -- APPLY
   RAISE EXCEPTION 'unexpected success';
 EXCEPTION WHEN raise_exception THEN
   IF SQLERRM NOT LIKE 'LEGACY_DEPRECATION_ABORT:%' OR
      (SELECT count(*) FROM regexp_matches(SQLERRM,'SNAPSHOT_DRIFT','g'))<>4 THEN RAISE; END IF;
 END;
 IF EXISTS (SELECT FROM private.lf_harness_execution_deprecation_v1) THEN RAISE EXCEPTION 'partial batch'; END IF;
END $test$;
DELETE FROM private.lf_execution_pins_v1 WHERE pin_kind='OWNER_LANE' AND execution_id<>'outside';
UPDATE public.lf_operation_execution SET lease_owner=NULL,lease_expires_at=NULL;
UPDATE private.lf_execution_pins_v1 p SET pin_sha256=s.revision FROM sample s WHERE p.execution_id=s.id AND p.pin_sha256='drift';
DELETE FROM private.lf_harness_dispatch_v1;
-- APPLY
DO $verify$
BEGIN
 IF (SELECT count(*) FROM private.lf_operation_execution_open_v1)<>1
 OR NOT EXISTS (SELECT FROM private.lf_operation_execution_open_v1 WHERE execution_id='outside')
 OR (SELECT count(*) FROM public.lf_operation_execution WHERE status='IN_PROGRESS')<>11
 OR (SELECT count(*) FROM private.lf_execution_pins_v1)<>33
 OR (SELECT count(*) FROM public.lf_operation_execution_steps)<>64 THEN
   RAISE EXCEPTION 'history or scope drift';
 END IF;
END $verify$;
ROLLBACK;
