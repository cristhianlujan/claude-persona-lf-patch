#!/usr/bin/env bash
set -Eeuo pipefail
[[ "${PGHOST:-}" == "127.0.0.1" && "${PGUSER:-}" == "postgres" ]] || { echo 'LF23_SEAL_COMPAT|FAIL unsafe target'; exit 2; }

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MIG="$ROOT/migrations/20261129212000_lf_saly_creative_order23_native_admit_v1.sql"
db="saly_lf23_seal_compat_ci"
cleanup(){ PGDATABASE=postgres dropdb --if-exists "$db" >/dev/null 2>&1 || true; }
trap cleanup EXIT
PGDATABASE=postgres dropdb --if-exists "$db" >/dev/null 2>&1 || true
PGDATABASE=postgres createdb "$db"
export PGDATABASE="$db"

psql -X -v ON_ERROR_STOP=1 <<'SQL'
CREATE SCHEMA saly;
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN;

CREATE TABLE saly.proyecto(id bigint PRIMARY KEY,codigo text NOT NULL);
CREATE TABLE saly.creative_orders(id bigint PRIMARY KEY,project_id bigint NOT NULL,scope_json jsonb NOT NULL);
CREATE TABLE saly.creative_order_items(id bigint PRIMARY KEY,order_id bigint NOT NULL,status text NOT NULL,acceptance_json jsonb NOT NULL);
CREATE TABLE saly.creative_runs(item_id bigint,state text);
CREATE TABLE saly.config_global(scope text,config_key text,value_type text,value_status text,valid_from timestamptz,config_value text);
CREATE TABLE saly.creative_lf_prompt_seal_v1(
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 order_id bigint NOT NULL,item_id bigint NOT NULL,prompt_utf8 text NOT NULL,prompt_sha256 text NOT NULL,
 literal_sha256 text NOT NULL,context_sha256 text NOT NULL,author_ref text NOT NULL,reviewer_ref text NOT NULL,review_json jsonb NOT NULL
);

CREATE OR REPLACE FUNCTION saly.creative_lf_assert_semantic_qa_v1(jsonb,jsonb)
RETURNS void LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
  IF $1#>>'{semantic_qa,schema_version}'='LF_SEMANTIC_QA_L3C_V1' THEN
    RAISE EXCEPTION 'CANONICAL_ASSERT_MUST_NOT_HANDLE_LEGACY_IN_THIS_FIXTURE';
  END IF;
END $$;

CREATE OR REPLACE FUNCTION saly.creative_lf_item_context_v1(bigint)
RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$ SELECT '{"fixture":"ctx"}'::jsonb $$;

CREATE OR REPLACE FUNCTION saly.creative_lf_prompt_compile_v1(p_item_id bigint)
RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT jsonb_build_object(
  'schema_version','LF_PROMPT_COMPILE_F3A_V1',
  'qa_score','10/10',
  'ready_for_independent_review',true,
  'prompt_text','PROMPT_LEGACY',
  'prompt_sha256',encode(extensions.digest(convert_to('PROMPT_LEGACY','UTF8'),'sha256'),'hex'))
$$;

INSERT INTO saly.proyecto VALUES(3,'LF');
INSERT INTO saly.creative_orders VALUES
 (23,3,'{}'),(24,3,'{}');
INSERT INTO saly.creative_order_items VALUES
 (27,23,'PRODUCIENDO','{"semantic_qa":{"schema_version":"LF_SEMANTIC_QA_L3C_V1","original_request_sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}'),
 (28,24,'PRODUCIENDO','{"semantic_qa":{"schema_version":"SALY_SEMANTIC_QA_L3C_V1","original_request_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}}');
INSERT INTO saly.config_global VALUES
 ('CREATIVE_FACTORY_LF','PROMPT_SEAL_AGENT_REFS','JSON','REAL',clock_timestamp()-interval '1 day','["GPT_NATIVE","CLAUDE_NATIVE"]');
SQL

python3 - "$MIG" >/tmp/lf23_guard.sql <<'PY'
from pathlib import Path
import sys
s=Path(sys.argv[1]).read_text()
a=s.index("CREATE OR REPLACE FUNCTION saly.creative_lf_prompt_seal_guard_v1")
b=s.index("INSERT INTO transversal.error_knowledge",a)
print(s[a:b])
PY
psql -X -v ON_ERROR_STOP=1 -f /tmp/lf23_guard.sql >/dev/null

psql -X -v ON_ERROR_STOP=1 <<'SQL'
CREATE TRIGGER trg_test_lf23_seal
BEFORE INSERT OR UPDATE OR DELETE ON saly.creative_lf_prompt_seal_v1
FOR EACH ROW EXECUTE FUNCTION saly.creative_lf_prompt_seal_guard_v1();

DO $$
DECLARE
  ctxsha text:=encode(extensions.digest(convert_to('{"fixture": "ctx"}'::jsonb::text,'UTF8'),'sha256'),'hex');
  psha text:=encode(extensions.digest(convert_to('PROMPT_LEGACY','UTF8'),'sha256'),'hex');
  csha text:=encode(extensions.digest(convert_to('PROMPT_CANONICAL','UTF8'),'sha256'),'hex');
  review_legacy jsonb;
  review_canonical jsonb;
BEGIN
  review_legacy:=jsonb_build_object(
    'prompt_sha256',psha,'verdict','PASS','checks',jsonb_build_array(
      jsonb_build_object('code','PROMPT_LITERAL_MATCH','verdict','PASS','evidence','x'),
      jsonb_build_object('code','PROMPT_IDENTITY_MATCH','verdict','PASS','evidence','x'),
      jsonb_build_object('code','PROMPT_CONTEXT_MATCH','verdict','PASS','evidence','x'),
      jsonb_build_object('code','PROMPT_HASH_MATCH','verdict','PASS','evidence','x')));
  review_canonical:=jsonb_set(review_legacy,'{prompt_sha256}',to_jsonb(csha));

  INSERT INTO saly.creative_lf_prompt_seal_v1
   (order_id,item_id,prompt_utf8,prompt_sha256,literal_sha256,context_sha256,author_ref,reviewer_ref,review_json)
  VALUES
   (23,27,'PROMPT_LEGACY',psha,repeat('a',64),ctxsha,'GPT_NATIVE','CLAUDE_NATIVE',review_legacy);

  INSERT INTO saly.creative_lf_prompt_seal_v1
   (order_id,item_id,prompt_utf8,prompt_sha256,literal_sha256,context_sha256,author_ref,reviewer_ref,review_json)
  VALUES
   (24,28,'PROMPT_CANONICAL',csha,repeat('b',64),ctxsha,'GPT_NATIVE','CLAUDE_NATIVE',review_canonical);

  BEGIN
    INSERT INTO saly.creative_lf_prompt_seal_v1
     (order_id,item_id,prompt_utf8,prompt_sha256,literal_sha256,context_sha256,author_ref,reviewer_ref,review_json)
    VALUES
     (23,27,'PROMPT_DRIFT',
      encode(extensions.digest(convert_to('PROMPT_DRIFT','UTF8'),'sha256'),'hex'),
      repeat('a',64),ctxsha,'GPT_NATIVE','CLAUDE_NATIVE',
      jsonb_set(review_legacy,'{prompt_sha256}',to_jsonb(encode(extensions.digest(convert_to('PROMPT_DRIFT','UTF8'),'sha256'),'hex'))));
    RAISE EXCEPTION 'LF23_DRIFT_UNEXPECTED_PASS';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM='LF23_DRIFT_UNEXPECTED_PASS' THEN RAISE; END IF;
    IF position('CREATIVE_LF_PROMPT_SEAL_LEGACY_COMPILE_DRIFT' in SQLERRM)=0 THEN RAISE; END IF;
  END;

  IF (SELECT count(*) FROM saly.creative_lf_prompt_seal_v1)<>2
  THEN RAISE EXCEPTION 'LF23_SEAL_COUNT_DRIFT'; END IF;

  IF has_function_privilege('anon','saly.creative_lf_prompt_seal_guard_v1()','EXECUTE')
    OR has_function_privilege('authenticated','saly.creative_lf_prompt_seal_guard_v1()','EXECUTE')
    OR has_function_privilege('service_role','saly.creative_lf_prompt_seal_guard_v1()','EXECUTE')
  THEN RAISE EXCEPTION 'LF23_GUARD_ACL_REGRESSION'; END IF;
END $$;
SQL

md5="$(psql -XAt -c "select md5(pg_get_functiondef('saly.creative_lf_prompt_seal_guard_v1()'::regprocedure))")"
echo "LF23_SEAL_COMPAT|PASS|canonical=PASS|legacy=PASS|negative=PASS|md5=$md5"
