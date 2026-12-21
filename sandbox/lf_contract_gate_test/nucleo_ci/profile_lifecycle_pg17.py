"""Emit SQL for a disposable, empty PG17 database. No Train or qualification simulation."""
from pathlib import Path

root = Path(__file__).resolve().parents[3]
path, = (root / 'supabase/migrations').glob('*_lf_profile_execution_lifecycle_v1.sql')
sql = path.read_text()
declarations = sql.split('DO $profile$')[1].split('\nBEGIN\n')[0]
change = sql[sql.index(' -- One registration'):sql.index(' FOR item IN')]
print(r"""
BEGIN;
CREATE SCHEMA private;
CREATE FUNCTION private.lf_sha256_jsonb_v1(jsonb) RETURNS text LANGUAGE sql
 AS $$ SELECT encode(sha256(convert_to($1::text,'UTF8')),'hex') $$;
CREATE TABLE private.lf_harness_event_map_v1(harness_event text,event_code text);
INSERT INTO private.lf_harness_event_map_v1 VALUES ('ADMIT','EXECUTION_REGISTERED'),
 ('ENTER','STEP_EVIDENCE'),('PRODUCE','STEP_EVIDENCE'),('COMPLETE','STEP_EVIDENCE'),
 ('RETRY','STEP_EVIDENCE'),('RESUME','STEP_EVIDENCE');
CREATE TABLE public.lf_operation_execution(execution_id text);
CREATE TABLE public.lf_operation_contracts(operation_code text,contract_code text,
 contract_sha text,allowed jsonb,updated_by_execution_id text);
INSERT INTO public.lf_operation_contracts VALUES
 ('EJECUCION_PERFIL_LF','CONTRACT-EJECUCION-PERFIL-LF-v0.1',NULL,'{"read_only":true}',NULL),
 ('OTHER','OTHER',NULL,'{}',NULL);
CREATE FUNCTION pg_temp.apply_slice() RETURNS void LANGUAGE plpgsql AS $test$
""" + declarations + """
BEGIN
 SELECT * INTO STRICT c FROM public.lf_operation_contracts WHERE operation_code=op;
 train.execution_id:='fixture';
 material:=to_jsonb(c)-ARRAY['contract_sha','updated_by_execution_id'];
 SELECT jsonb_object_agg(k,repeat('a',64)) INTO steps FROM unnest(ARRAY['router','report_output','init_execution','input_validate','semantic_judge','execute_profile','output_validate','profile_resolve','context_admission','profile_source_read','research_baseline_freeze']) t(k);
""" + change + """
END $test$;
DO $checks$
DECLARE errs text[]:='{}'; row0 record; action0 text;
BEGIN
 FOREACH action0 IN ARRAY ARRAY['ENTER','RETRY','COMPLETE','PRODUCE','ADMIT'] LOOP
   BEGIN
     DELETE FROM private.lf_harness_event_map_v1 WHERE harness_event=action0;
     PERFORM pg_temp.apply_slice();
     RAISE EXCEPTION 'unexpected acceptance';
   EXCEPTION WHEN raise_exception THEN
     IF SQLERRM NOT LIKE 'PROFILE_LIFECYCLE_PREFLIGHT:%' THEN errs:=array_append(errs,action0); END IF;
   END;
 END LOOP;
 BEGIN
   INSERT INTO private.lf_harness_event_map_v1 VALUES ('ENTER','STEP_EVIDENCE');
   PERFORM pg_temp.apply_slice();
   RAISE EXCEPTION 'unexpected duplicate';
 EXCEPTION WHEN raise_exception THEN
   IF SQLERRM NOT LIKE 'PROFILE_LIFECYCLE_PREFLIGHT:%' THEN errs:=array_append(errs,'duplicate'); END IF;
 END;
 PERFORM pg_temp.apply_slice();
 SELECT * INTO STRICT row0 FROM public.lf_operation_contracts WHERE operation_code='EJECUCION_PERFIL_LF';
 IF row0.contract_sha IS DISTINCT FROM private.lf_sha256_jsonb_v1(to_jsonb(row0)-ARRAY['contract_sha','updated_by_execution_id'])
 THEN errs:=array_append(errs,'digest'); END IF;
 IF row0.allowed-'lifecycle' IS DISTINCT FROM '{"read_only":true}'::jsonb OR
   EXISTS(SELECT FROM public.lf_operation_contracts WHERE operation_code='OTHER' AND allowed<>'{}')
 THEN errs:=array_append(errs,'isolation'); END IF;
 IF (SELECT count(*) FROM jsonb_array_elements(row0.allowed#>'{lifecycle,events}') t(e)
     WHERE e->>'event_code'='STEP_EVIDENCE' AND e->>'harness_action'='ENTER'
       AND e->>'step_id'<>'init_execution' AND e?'recorder_core_ref')<>10
 THEN errs:=array_append(errs,'ENTER coverage'); END IF;
 IF cardinality(errs)>0 THEN RAISE EXCEPTION 'Repair lifecycle projection: %',errs; END IF;
END $checks$;
ROLLBACK;
""")
