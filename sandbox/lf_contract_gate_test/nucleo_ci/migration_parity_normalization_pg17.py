"""Isolated PG17 equivalence and timing fixture for the existing parity snapshot.

Only synthetic data. Replay the original published function and grants, then
the real candidate. Compare all five JSON members and complete pg_proc
metadata (except the changed implementation body). No new parity comparator.
"""
DATABASE = "pg05_parity_normalization"

SETUP = r"""
BEGIN;
DO $roles$
DECLARE r text;
BEGIN
  FOREACH r IN ARRAY ARRAY['lf_ci_readonly','lf_reconcile_readonly','service_role','anon','authenticated']
  LOOP
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname=r) THEN
      EXECUTE format('CREATE ROLE %I',r);
    END IF;
  END LOOP;
END
$roles$;
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE SCHEMA supabase_migrations;
CREATE TABLE supabase_migrations.schema_migrations(version text PRIMARY KEY,name text,statements text[]);
CREATE TABLE public.lf_operation_execution(execution_id text PRIMARY KEY,status text,operation_code text);
CREATE TABLE public.lf_operation_effect_guard(execution_id text,effect_scope text,state text,receipt jsonb,resolved_at timestamptz);
INSERT INTO supabase_migrations.schema_migrations VALUES
 ('20000101000001','legacy_a',ARRAY['select 1;',NULL,'-- legacy']),
 ('20000101000002','legacy_b',ARRAY['select 2;']),
 ('20000102000001','grand_a',ARRAY[E'-- old\nselect 1;', 'select 2;']),
 ('20000102000002','grand_b',ARRAY['-- old']),
 ('20000102000003',NULL,NULL),
 ('20990301000001','mutation',ARRAY[E'-- first\nselect 1;\n']),
 ('20990301000002','null_array',NULL),
 ('20990301000003','empty_array',ARRAY[]::text[]),
 ('20990301000004','null_statement',ARRAY[NULL]::text[]),
 ('20990301000005','multistatement',ARRAY[E'-- x\r', E'\t-- y\nselect 1;',NULL,'select 2;']);
WITH parts(t) AS (VALUES (''::text),(' '),(E'\t'),(E'\v'),(E'\f'),(E'\n'),
 ('--'),('--x'),('  -- x '),('a--x'),('α'),(E'\r'),(E'\r\n'),(E'\u00A0'),(E'\u2003')),
 combos AS (SELECT a.t||b.t||c.t t,row_number() OVER () n FROM parts a CROSS JOIN parts b CROSS JOIN parts c)
INSERT INTO supabase_migrations.schema_migrations
 SELECT '20990101'||lpad(n::text,6,'0'),'case_'||n,ARRAY[t] FROM combos;
INSERT INTO supabase_migrations.schema_migrations
 SELECT '20990201'||lpad(n::text,6,'0'),'load_'||n,
        ARRAY[repeat(E'  -- comment\nSELECT 1; -- inline\n\n\t-- another\r\nSELECT 2;\n',100)]
 FROM generate_series(1,150) n;
INSERT INTO public.lf_operation_execution VALUES ('SYNTHETIC-OWNER','COMPLETED','TEST_ONLY');
INSERT INTO public.lf_operation_effect_guard VALUES
 ('SYNTHETIC-OWNER','MIGRATION_OWNER_CURRENTNESS:synthetic','SUCCEEDED',
  '{"schema_version":"lf-migration-owner-currentness/v1","migration_version":"20990101000001","migration_name":"case_1","pr_number":"1","repository":"example/test","source_blob":"fake","write_readback":"PASS","currentness_result":"OWNER_PR_EXACT_OPEN","ddl_replayed":"false"}',
  '2000-01-01 00:00:00+00');
CREATE TEMP TABLE pg05_inputs(id text PRIMARY KEY,context_versions text[],managed_versions text[]);
INSERT INTO pg05_inputs
 SELECT 'case_'||((row_number-1)/150)::text,array_agg(version ORDER BY version),array_agg(version ORDER BY version)
 FROM (SELECT version,row_number() OVER (ORDER BY version) row_number
       FROM supabase_migrations.schema_migrations WHERE version LIKE '20990101%') v
 GROUP BY ((row_number-1)/150);
INSERT INTO pg05_inputs
 SELECT 'load',array_agg(version ORDER BY version),array_agg(version ORDER BY version)
 FROM supabase_migrations.schema_migrations WHERE version LIKE '20990201%';
INSERT INTO pg05_inputs VALUES
 ('special',ARRAY['20990301000001','20990301000002','20990301000003','20990301000004','20990301000005','20990301999999'],
            ARRAY['20990301000001','20990301000002']),
 ('empty',ARRAY[]::text[],ARRAY[]::text[]);
CREATE FUNCTION pg_temp.pg05_snapshot(c text[],m text[]) RETURNS jsonb LANGUAGE sql AS $call$
 SELECT public.lf_ci_migration_parity_snapshot_v1(c,m,'20000102000000','20000103000000','20000101000000','20000101000099')
$call$;
CREATE FUNCTION pg_temp.pg05_errors() RETURNS text[] LANGUAGE plpgsql AS $errors$
DECLARE a text[]:=ARRAY[]::text[];
BEGIN
 BEGIN PERFORM pg_temp.pg05_snapshot(NULL,ARRAY[]::text[]);
 EXCEPTION WHEN OTHERS THEN a:=array_append(a,SQLERRM); END;
 BEGIN PERFORM pg_temp.pg05_snapshot(array_fill('20990101000001'::text,ARRAY[201]),ARRAY[]::text[]);
 EXCEPTION WHEN OTHERS THEN a:=array_append(a,SQLERRM); END;
 BEGIN PERFORM pg_temp.pg05_snapshot(ARRAY['bad'],ARRAY[]::text[]);
 EXCEPTION WHEN OTHERS THEN a:=array_append(a,SQLERRM); END;
 BEGIN PERFORM pg_temp.pg05_snapshot(ARRAY[]::text[],ARRAY[NULL]::text[]);
 EXCEPTION WHEN OTHERS THEN a:=array_append(a,SQLERRM); END;
 BEGIN PERFORM public.lf_ci_migration_parity_snapshot_v1(ARRAY[]::text[],ARRAY[]::text[],'bad','20000103000000','20000101000000','20000101000099');
 EXCEPTION WHEN OTHERS THEN a:=array_append(a,SQLERRM); END;
 RETURN a;
END
$errors$;
CREATE FUNCTION pg_temp.pg05_sample() RETURNS jsonb LANGUAGE plpgsql AS $timing$
DECLARE v text[]; t timestamptz; ms numeric; samples jsonb:='[]'::jsonb; i integer;
BEGIN
 SELECT context_versions INTO v FROM pg05_inputs WHERE id='load';
 PERFORM pg_temp.pg05_snapshot(v,v); -- warm-up
 FOR i IN 1..5 LOOP
   t:=clock_timestamp();
   PERFORM pg_temp.pg05_snapshot(v,v);
   ms:=round((extract(epoch FROM clock_timestamp()-t)*1000)::numeric,3);
   samples:=samples||to_jsonb(ms);
 END LOOP;
 RETURN samples;
END
$timing$;
"""

BASELINE = r"""
CREATE TEMP TABLE pg05_before AS SELECT id,pg_temp.pg05_snapshot(context_versions,managed_versions) output FROM pg05_inputs;
CREATE TEMP TABLE pg05_metadata AS SELECT to_jsonb(p)-'prosrc' metadata FROM pg_proc p
 WHERE p.oid='public.lf_ci_migration_parity_snapshot_v1(text[],text[],text,text,text,text)'::regprocedure;
CREATE TEMP TABLE pg05_baseline_errors AS SELECT pg_temp.pg05_errors() errors;
CREATE TEMP TABLE pg05_times AS SELECT pg_temp.pg05_sample() before_ms;
DO $checks$
BEGIN
 IF (SELECT errors FROM pg05_baseline_errors) IS DISTINCT FROM ARRAY[
   'LF_PARITY_SNAPSHOT_VERSIONS_INVALID','LF_PARITY_SNAPSHOT_VERSIONS_INVALID',
   'LF_PARITY_SNAPSHOT_VERSION_LITERAL','LF_PARITY_SNAPSHOT_VERSION_LITERAL','LF_PARITY_SNAPSHOT_RANGE_LITERAL'
 ]::text[] THEN RAISE EXCEPTION 'PG05_BASELINE_NEGATIVES_NOT_REPRODUCED'; END IF;
 IF (SELECT count(*) FROM pg05_before)<>26
    OR NOT EXISTS(SELECT FROM pg05_before WHERE jsonb_array_length(output->'owners')=1) THEN
   RAISE EXCEPTION 'PG05_BASELINE_COVERAGE';
 END IF;
END
$checks$;
"""

AFTER = r"""
CREATE TEMP TABLE pg05_after AS SELECT id,pg_temp.pg05_snapshot(context_versions,managed_versions) output FROM pg05_inputs;
DO $checks$
DECLARE initial jsonb; comment_only jsonb; modified jsonb;
BEGIN
 IF EXISTS (SELECT FROM pg05_before b FULL JOIN pg05_after a USING(id) WHERE b.output IS DISTINCT FROM a.output)
 THEN RAISE EXCEPTION 'PG05_SNAPSHOT_NOT_EQUIVALENT'; END IF;
 IF (SELECT metadata FROM pg05_metadata) IS DISTINCT FROM (
    SELECT to_jsonb(p)-'prosrc' FROM pg_proc p
    WHERE p.oid='public.lf_ci_migration_parity_snapshot_v1(text[],text[],text,text,text,text)'::regprocedure)
 THEN RAISE EXCEPTION 'PG05_FUNCTION_METADATA_CHANGED'; END IF;
 IF (SELECT errors FROM pg05_baseline_errors) IS DISTINCT FROM pg_temp.pg05_errors()
 THEN RAISE EXCEPTION 'PG05_NEGATIVE_BEHAVIOR_CHANGED'; END IF;
 initial:=pg_temp.pg05_snapshot(ARRAY['20990301000001'],ARRAY['20990301000001']);
 UPDATE supabase_migrations.schema_migrations SET statements=ARRAY[E'-- other comment\nselect 1;\n']
 WHERE version='20990301000001';
 comment_only:=pg_temp.pg05_snapshot(ARRAY['20990301000001'],ARRAY['20990301000001']);
 IF initial IS DISTINCT FROM comment_only THEN RAISE EXCEPTION 'PG05_COMMENT_ONLY_CHANGED_HASH'; END IF;
 UPDATE supabase_migrations.schema_migrations SET statements=ARRAY[E'-- other comment\nselect 2;\n']
 WHERE version='20990301000001';
 modified:=pg_temp.pg05_snapshot(ARRAY['20990301000001'],ARRAY['20990301000001']);
 IF initial->'post_cutover' IS NOT DISTINCT FROM modified->'post_cutover'
 THEN RAISE EXCEPTION 'PG05_CONTENT_MUTATION_UNDETECTED'; END IF;
END
$checks$;
SELECT 'PG05_PARITY_PG17_PASS '||jsonb_build_object(
 'synthetic_combinations',3375,'snapshot_comparisons',(SELECT count(*) FROM pg05_after),
 'load_rows',150,'negative_inputs',5,'all_output_fields_equivalent',true,
 'all_function_metadata_except_body_equal',true,'content_mutation_detected',true,
 'comment_only_preserved',true,'before_ms',(SELECT before_ms FROM pg05_times),'after_ms',pg_temp.pg05_sample())::text;
ROLLBACK;
"""


def qualify(root, query, candidate):
    migrations = root / "supabase/migrations"
    predecessor = migrations / "20261020181452_lf_ci_migration_parity_snapshot_v1.sql"
    grants = migrations / "20261020202234_lf_ci_migration_parity_snapshot_reconcile_grant_v1.sql"
    # Setup creates the stored function wrappers; PL/pgSQL and SQL bodies must
    # be created only after the exact original function exists.
    setup, wrappers = SETUP.split("CREATE FUNCTION pg_temp.pg05_snapshot", 1)
    sql = "\n".join([setup, predecessor.read_text(encoding="utf-8"),
                     grants.read_text(encoding="utf-8"),
                     "CREATE FUNCTION pg_temp.pg05_snapshot" + wrappers,
                     BASELINE, candidate.read_text(encoding="utf-8"), AFTER])
    output = query(sql)
    receipts = [line for line in output.splitlines() if line.startswith("PG05_PARITY_PG17_PASS ")]
    if len(receipts) != 1:
        raise RuntimeError("PG05_PARITY_PG17_RECEIPT_MISSING")
    print(receipts[0], "rollback=true", flush=True)
