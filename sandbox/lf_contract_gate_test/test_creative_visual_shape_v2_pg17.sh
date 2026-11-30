#!/usr/bin/env bash
set -euo pipefail
# Never connect this test to production. Dedicated service fixture only.
test "${PGHOST:-}" = "127.0.0.1"
test "${PGDATABASE:-}" = "creative_visual_isolated"
test "${PGUSER:-}" = "postgres"
test "$(psql -XAt -c 'SHOW server_version_num' | cut -c1-2)" = "17"
psql -X -v ON_ERROR_STOP=1 <<'SQL'
CREATE SCHEMA saly;
CREATE TABLE saly.creative_render_copy_v1 (
 order_id bigint PRIMARY KEY,
 visual jsonb NOT NULL DEFAULT '{}'::jsonb,
 CONSTRAINT creative_render_copy_visual_shape_v1 CHECK (
   jsonb_typeof(visual) = 'object'
   AND (visual - ARRAY['icon','steps','otp_error','field_error','sheet']) = '{}'::jsonb
 )
);
INSERT INTO saly.creative_render_copy_v1(order_id,visual) VALUES
(1,'{}'),(2,'{"icon":"ok","steps":[],"otp_error":false,"field_error":false,"sheet":true}');
SQL
snapshot() {
  psql -XAt -v ON_ERROR_STOP=1 -c "select jsonb_build_object('definition',(select pg_get_constraintdef(oid) from pg_constraint where conrelid='saly.creative_render_copy_v1'::regclass and conname='creative_render_copy_visual_shape_v1'),'rows',(select jsonb_agg(to_jsonb(c) order by order_id) from saly.creative_render_copy_v1 c));"
}
before="$(snapshot)"
psql -X -v ON_ERROR_STOP=1 -f sandbox/lf_contract_gate_test/creative_visual_shape_v2_candidate.sql
after="$(snapshot)"
test "$before" = "$after"
psql -X -v ON_ERROR_STOP=1 <<'SQL'
DO $$
BEGIN
  BEGIN
    INSERT INTO saly.creative_render_copy_v1(order_id,visual) VALUES(3,'{"components":{}}');
    RAISE EXCEPTION 'ROLLBACK_DID_NOT_RESTORE_V1';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;
  IF (SELECT count(*) FROM saly.creative_render_copy_v1) <> 2
  THEN RAISE EXCEPTION 'LEGACY_ROWS_CHANGED'; END IF;
END $$;
SQL
echo 'CREATIVE_VISUAL_PG17_DDL|PASS|cases=11|rollback=PASS|legacy_rows_unchanged=2'

# Prove the actual production-bound migration (isolated service only).
# EKB fixture contains the consumed column contract and production unique/domain constraints.
psql -X -v ON_ERROR_STOP=1 <<'SQL'
CREATE SCHEMA transversal;
CREATE TABLE transversal.error_knowledge (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 codigo text UNIQUE,
 categoria text NOT NULL,
 titulo text NOT NULL,
 descripcion text,
 causa_raiz text,
 patron text,
 prevencion text,
 validacion text,
 detectability text CHECK (detectability IS NULL OR detectability IN ('LOUD_EARLY','LOUD_LATE','SILENT','PROCESS_DEPENDENT')),
 pr text,
 source_context text,
 source_ref text,
 evidencia text
);
CREATE TABLE transversal.best_practices (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 categoria text,
 titulo text,
 practica text,
 evidencia text
);
SQL
shopt -s nullglob
migrations=(supabase/migrations/*_lf_saly_creative_visual_composition_v2.sql)
test "${#migrations[@]}" -eq 1
candidate="${migrations[0]}"
echo "CREATIVE_VISUAL_MIGRATION_SOURCE_SHA256 $(sha256sum "$candidate")"
# Exact candidate file, without rewriting its transaction or its SQL bytes.
psql -X -v ON_ERROR_STOP=1 -f "$candidate"
psql -X -v ON_ERROR_STOP=1 <<'SQL'
DO $verify$
DECLARE
 row_case record;
 actual boolean;
 actual_constraint text;
BEGIN
 IF (SELECT jsonb_agg(to_jsonb(c) ORDER BY order_id) FROM saly.creative_render_copy_v1 c) IS DISTINCT FROM
    '[{"order_id":1,"visual":{}},{"order_id":2,"visual":{"icon":"ok","steps":[],"otp_error":false,"field_error":false,"sheet":true}}]'::jsonb
 THEN RAISE EXCEPTION 'CREATIVE_MIGRATION_CHANGED_LEGACY_ROWS'; END IF;
 IF (SELECT count(*) FROM transversal.error_knowledge WHERE pr='4907')<>3
    OR (SELECT count(*) FROM transversal.best_practices WHERE titulo LIKE '[CREATIVE-PATTERNS-PR4907]%')<>1
 THEN RAISE EXCEPTION 'CREATIVE_MIGRATION_LEARNING_MISSING'; END IF;
 SELECT pg_get_constraintdef(oid) INTO STRICT actual_constraint FROM pg_constraint
  WHERE conrelid='saly.creative_render_copy_v1'::regclass AND conname='creative_render_copy_visual_shape_v1' AND convalidated;
 CREATE TEMP TABLE creative_committed_probe (visual jsonb NOT NULL);
 EXECUTE 'ALTER TABLE creative_committed_probe ADD CONSTRAINT visual_probe ' || actual_constraint;
 FOR row_case IN SELECT * FROM (VALUES
    ('legacy','{"icon":"ok","steps":[],"otp_error":false,"field_error":false,"sheet":true}'::jsonb,true),
    ('empty','{}'::jsonb,true),
    ('home','{"components":{"hero":{}}}'::jsonb,true),
    ('compose','{"composition":{"blocks":[]},"theme_roles":{},"theme_shape":{}}'::jsonb,true),
    ('unknown_key','{"arbitrary_html":"x"}'::jsonb,false),
    ('components_array','{"components":[]}'::jsonb,false),
    ('composition_null','{"composition":null}'::jsonb,false),
    ('roles_string','{"theme_roles":"x"}'::jsonb,false),
    ('shape_number','{"theme_shape":1}'::jsonb,false),
    ('non_object','[]'::jsonb,false),
    ('both_layouts','{"components":{},"composition":{}}'::jsonb,false)
 ) AS c(name,visual,expected) LOOP
    actual := true;
    BEGIN
      INSERT INTO creative_committed_probe VALUES (row_case.visual);
    EXCEPTION WHEN check_violation THEN actual := false;
    END;
    IF actual IS DISTINCT FROM row_case.expected
    THEN RAISE EXCEPTION 'CREATIVE_MIGRATION_CHECK_FAILED:%',row_case.name; END IF;
 END LOOP;
END $verify$;
SQL
# An already changed baseline must fail on the prestate guard, not silently mutate.
if psql -X -v ON_ERROR_STOP=1 -f "$candidate" > /tmp/creative_replay_negative.log 2>&1; then
  echo 'CREATIVE_MIGRATION_DRIFT_NEGATIVE_FAILED'; exit 1
fi
grep -F 'CREATIVE_VISUAL_SHAPE_PRESTATE_DRIFT' /tmp/creative_replay_negative.log
echo 'CREATIVE_VISUAL_EXACT_MIGRATION|PASS|cases=11|legacy_rows=2|EKB=3|BP=1|drift_negative=PASS'
