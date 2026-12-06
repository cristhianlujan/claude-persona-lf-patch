#!/usr/bin/env bash
set -euo pipefail
test "$PGHOST" = '127.0.0.1'
test "$PGDATABASE" = 'saly_creative_order_ci'
test "$(psql -XAt -c 'SHOW server_version_num' | cut -c1-2)" = 17
shopt -s nullglob
files=(supabase/migrations/*_lf_saly_creative_web_draft_intake_v1.sql)
if ((${#files[@]} == 0)); then echo WEB_DRAFT_MIGRATION_NOT_PRESENT; exit 0; fi
test "${#files[@]}" -eq 1
sha256sum "${files[0]}" services/saly_creative_web/approved_batch_20261205.json
# Existing isolated job has orders/items and real intake/context/single-item guards.
# Add only the minimal authorization relation absent from its historical substrate.
psql -X -v ON_ERROR_STOP=1 <<'SQL'
CREATE TABLE IF NOT EXISTS saly.creative_render_authorizations_v1(order_id bigint PRIMARY KEY REFERENCES saly.creative_orders(id), item_id bigint NOT NULL REFERENCES saly.creative_order_items(id));
SQL
psql -X -v ON_ERROR_STOP=1 -f "${files[0]}"
python3 - <<'PY' > /tmp/saly-web-tests.sql
import json,hashlib
from pathlib import Path
m=json.loads(Path("services/saly_creative_web/approved_batch_20261205.json").read_text())
assert hashlib.sha256(m["source_text"].encode()).hexdigest()==m["source_sha256"]
assert len(m["orders"])==len({x["code"] for x in m["orders"]})==13
raw=json.dumps(m,ensure_ascii=False,separators=(",",":"))
assert "$manifest$" not in raw
print("BEGIN; INSERT INTO saly.proyecto(id) VALUES(2) ON CONFLICT DO NOTHING;")
print("CREATE TEMP TABLE web_input AS SELECT $manifest$"+raw+"$manifest$::jsonb AS m;")
print("""DO $t$
DECLARE m jsonb; a jsonb; b jsonb; before_count int; 
BEGIN
 SELECT x.m INTO m FROM web_input x;
 IF has_function_privilege('anon','public.lf_saly_creative_web_draft_create_v1(jsonb)','EXECUTE')
 OR has_function_privilege('authenticated','public.lf_saly_creative_web_draft_create_v1(jsonb)','EXECUTE')
 OR NOT has_function_privilege('service_role','public.lf_saly_creative_web_draft_create_v1(jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'TEST_ACL'; END IF;
 SELECT count(*) INTO before_count FROM saly.creative_orders;
 BEGIN
  PERFORM public.lf_saly_creative_web_draft_create_v1(m - 'source_sha256');
  RAISE EXCEPTION 'TEST_MISSING_SHAPE_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'WEB_DRAFT_MANIFEST_SHAPE' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.lf_saly_creative_web_draft_create_v1(jsonb_set(m,'{source_text}',to_jsonb('changed'::text)));
  RAISE EXCEPTION 'TEST_CHANGED_SOURCE_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'WEB_DRAFT_SOURCE_HASH_OR_COMMON' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.lf_saly_creative_web_draft_create_v1(jsonb_set(m,'{orders,0,code}',to_jsonb('SALY_WEB_B2B_HOME_B'::text)));
  RAISE EXCEPTION 'TEST_DUPLICATE_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'WEB_DRAFT_KEYS' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.lf_saly_creative_web_draft_create_v1(jsonb_set(m,'{orders,0,brief}',to_jsonb('inventado'::text)));
  RAISE EXCEPTION 'TEST_UNBOUND_BRIEF_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'WEB_DRAFT_BRIEF_BINDING' THEN RAISE; END IF; END;
 IF (SELECT count(*) FROM saly.creative_orders)<>before_count THEN RAISE EXCEPTION 'TEST_NEGATIVE_EFFECT'; END IF;
 a:=public.lf_saly_creative_web_draft_create_v1(m);
 b:=public.lf_saly_creative_web_draft_create_v1(m);
 IF a IS DISTINCT FROM b OR a->>'count'<>'13' THEN RAISE EXCEPTION 'TEST_IDEMPOTENCY'; END IF;
 IF (SELECT count(*) FROM saly.creative_orders WHERE project_id=2 AND code LIKE 'SALY_WEB_%' AND status='BORRADOR' AND context_set_id IS NULL AND scope_json->>'render_authorized'='false')<>13 THEN RAISE EXCEPTION 'TEST_DRAFT_READBACK'; END IF;
 IF (SELECT count(*) FROM saly.creative_order_items i JOIN saly.creative_orders o ON o.id=i.order_id WHERE o.code LIKE 'SALY_WEB_%' AND i.status='PENDIENTE')<>13 THEN RAISE EXCEPTION 'TEST_ITEM_READBACK'; END IF;
 IF EXISTS(SELECT 1 FROM saly.creative_render_authorizations_v1 a JOIN saly.creative_orders o ON o.id=a.order_id WHERE o.code LIKE 'SALY_WEB_%') THEN RAISE EXCEPTION 'TEST_RENDER_AUTH'; END IF;
 BEGIN
  PERFORM public.lf_saly_creative_web_draft_create_v1(jsonb_set(m,'{orders,0,title}',to_jsonb('changed title'::text)));
  RAISE EXCEPTION 'TEST_CONFLICT_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM NOT LIKE 'WEB_DRAFT_CONFLICT:%' THEN RAISE; END IF; END;
 RAISE NOTICE 'WEB_DRAFT_READBACK_13_AND_NEGATIVES_PASS';
END $t$;
ROLLBACK;""")
PY
psql -X -v ON_ERROR_STOP=1 -f /tmp/saly-web-tests.sql
test "$(psql -XAt -c "SELECT count(*) FROM saly.creative_orders WHERE code LIKE 'SALY_WEB_%'")" = 0
echo WEB_DRAFT_ROLLBACK_PASS
