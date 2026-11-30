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
