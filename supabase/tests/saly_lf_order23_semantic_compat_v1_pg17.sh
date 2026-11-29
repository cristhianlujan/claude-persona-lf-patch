#!/usr/bin/env bash
set -Eeuo pipefail
[[ "${PGHOST:-}" == "127.0.0.1" && "${PGUSER:-}" == "postgres" ]] || { echo 'LF23_SEM_COMPAT|FAIL unsafe target'; exit 2; }

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MIG="$ROOT/migrations/20261129212000_lf_saly_creative_order23_native_admit_v1.sql"
db="saly_lf23_sem_compat_ci"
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
SQL

python3 - "$MIG" >/tmp/lf23_assert_fn.sql <<'PY'
from pathlib import Path
import sys
s=Path(sys.argv[1]).read_text()
a=s.index("CREATE OR REPLACE FUNCTION saly.creative_lf_assert_semantic_qa_v1")
b=s.index("DO $compat_acl$",a)
# retain function + grants, omit production SELECT/EKB and compat DO.
chunk=s[a:b]
chunk=chunk[:chunk.index("-- Readback the real historical contract")]
print(chunk)
PY
psql -X -v ON_ERROR_STOP=1 -f /tmp/lf23_assert_fn.sql >/dev/null

psql -X -v ON_ERROR_STOP=1 <<'SQL'
DO $$
DECLARE
  scope1 jsonb;
  msgs jsonb;
  checks jsonb;
  canonical jsonb;
  legacy jsonb;
  bad jsonb;
  h text;
BEGIN
  scope1:=jsonb_build_object(
    'original_literal_request','OWNER ONE',
    'owner_amendment',jsonb_build_object('text','OWNER TWO'));
  msgs:=jsonb_build_array(
    jsonb_build_object('text','OWNER ONE','speaker','USER'),
    jsonb_build_object('text','OWNER TWO','speaker','USER'));
  h:=encode(extensions.digest(convert_to(msgs::text,'UTF8'),'sha256'),'hex');
  checks:=jsonb_build_array(
    jsonb_build_object('code','LF_SEM_A','expected','a','severity','BLOCK'),
    jsonb_build_object('code','LF_SEM_B','expected','b','severity','BLOCK'),
    jsonb_build_object('code','LF_SEM_C','expected','c','severity','BLOCK'),
    jsonb_build_object('code','LF_SEM_D','expected','d','severity','BLOCK'),
    jsonb_build_object('code','LF_SEM_E','expected','e','severity','BLOCK'));

  canonical:=jsonb_build_object(
    'qa_required',true,
    'semantic_qa',jsonb_build_object(
      'schema_version','SALY_SEMANTIC_QA_L3C_V1',
      'scope','CI','source_type','USER_LITERAL',
      'require_artifact_evidence',true,
      'require_independent_interpretation',true,
      'original_messages',msgs,
      'original_request_sha256',h,
      'checks',checks,
      'interpretation',jsonb_build_object(
        'change',jsonb_build_array('c'),
        'creative_freedom','LIMITED',
        'evaluation_basis','OWNER_LITERAL',
        'excluded',jsonb_build_array('x'),
        'interpretation_origin','ASSISTANT_INTERPRETATION_SEPARATE_FROM_USER_LITERAL',
        'objective','o',
        'preserve',jsonb_build_array('p'),
        'screens',jsonb_build_array('s'))));

  legacy:=jsonb_build_object(
    'qa_required',true,
    'semantic_qa',jsonb_build_object(
      'schema_version','LF_SEMANTIC_QA_L3C_V1',
      'scope','CI','source_type','OWNER_LITERAL_AND_OWNER_AMENDMENT',
      'require_artifact_evidence',true,
      'require_independent_interpretation',true,
      'original_messages',msgs,
      'original_request_sha256',h,
      'checks',checks,
      'interpretation',jsonb_build_object(
        'creative_freedom','LIMITED_TO_AUTHORIZED_SCOPE',
        'excluded',jsonb_build_array('x'),
        'interpretation_origin','ASSISTANT_INTERPRETATION_SEPARATE_FROM_OWNER_LITERAL',
        'objective','o',
        'preserve',jsonb_build_array('p'))));

  PERFORM saly.creative_lf_assert_semantic_qa_v1(canonical,scope1);
  PERFORM saly.creative_lf_assert_semantic_qa_v1(legacy,scope1);

  bad:=jsonb_set(legacy,'{semantic_qa,schema_version}','"UNSUPPORTED"'::jsonb);
  BEGIN
    PERFORM saly.creative_lf_assert_semantic_qa_v1(bad,scope1);
    RAISE EXCEPTION 'LF23_BAD_SCHEMA_UNEXPECTED_PASS';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM='LF23_BAD_SCHEMA_UNEXPECTED_PASS' THEN RAISE; END IF;
    IF position('LF_SEMANTIC_QA_SCHEMA_VERSION' in SQLERRM)=0 THEN RAISE; END IF;
  END;

  IF has_function_privilege('anon','saly.creative_lf_assert_semantic_qa_v1(jsonb,jsonb)','EXECUTE')
    OR has_function_privilege('authenticated','saly.creative_lf_assert_semantic_qa_v1(jsonb,jsonb)','EXECUTE')
    OR has_function_privilege('service_role','saly.creative_lf_assert_semantic_qa_v1(jsonb,jsonb)','EXECUTE')
  THEN RAISE EXCEPTION 'LF23_ASSERT_ACL_REGRESSION'; END IF;
END $$;
SQL

md5="$(psql -XAt -c "select md5(pg_get_functiondef('saly.creative_lf_assert_semantic_qa_v1(jsonb,jsonb)'::regprocedure))")"
echo "LF23_SEM_COMPAT|PASS|canonical=PASS|legacy=PASS|negative=PASS|md5=$md5"
