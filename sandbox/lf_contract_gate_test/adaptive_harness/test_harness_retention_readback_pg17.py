"""Read-only PostgreSQL regression of the exact candidate inventory; synthetic rows only."""
import json
import os
from pathlib import Path
import subprocess

assert os.environ.get("SUPABASE_ENV") == "sandbox"
assert os.environ.get("LF_COST_MODE") == "ZERO_COST_ONLY"
assert os.environ.get("PGHOST") == "127.0.0.1"
assert os.environ.get("PGDATABASE", "").endswith("_sandbox")
source = Path(__file__).with_name("harness_retention_readback_candidate.sql").read_text(encoding="utf-8")
anchor = "WITH classified AS ("
assert source.count(anchor) == 1
fixture = """WITH fx_dispatch_base(dispatch_id,execution_id,operation_code,status,closed_at) AS (
 VALUES (1,'completed','operation_a','DONE',now()),
 (2,'active','operation_a','SUPERSEDED',now()),
 (3,'deprecated','operation_a','SUPERSEDED',now()),
 (4,'unknown','operation_a','SUPERSEDED',now()),
 (5,'lease','operation_a','DONE',now()),
 (6,'unclassified','operation_b','DONE',now()),
 (7,'open','operation_a','CLAIMED',NULL::timestamptz),
 (8,'sibling','operation_a','DONE',now()),
 (9,'sibling','operation_a','QUEUED',NULL::timestamptz),
 (10,'no_closure','operation_a','DONE',now()),
 (11,'blocked','operation_a','DONE',now()),
 (12,'invalid_transit','operation_a','DONE',NULL::timestamptz),
 (13,'lease_without_owner','operation_a','DONE',now()),
 (14,'lease_without_expiry','operation_a','DONE',now()),
 (15,'foreign_operation','operation_b','DONE',now()),
 (16,'future_closure','operation_a','DONE',now()),
 (17,'null_status','operation_a',NULL::text,now()),
 (18,'completed_other','operation_b','DONE',now()),
 (19,'completed','operation_a','DONE',now()+interval '1 hour'),
 (20,'completed','operation_a','DONE',now()-interval '2 hours'),
 (21,'completed','operation_a','DONE',now())
), fx_dispatch AS (
 SELECT b.*,CASE WHEN dispatch_id=21 THEN NULL::timestamptz
                 ELSE now()-interval '1 hour' END AS created_at
 FROM fx_dispatch_base b
), fx_execution(execution_id,operation_code,status,completed_at,lease_owner,lease_expires_at) AS (
 VALUES ('completed','operation_a','COMPLETE',now(),NULL::text,NULL::timestamptz),
 ('active','operation_a','OPEN',NULL,NULL,NULL),
 ('deprecated','operation_a','OPEN',NULL,NULL,NULL),
 ('lease','operation_a','COMPLETE',now(),'worker',now()+interval '1 hour'),
 ('unclassified','operation_b','UNMAPPED',now(),NULL,NULL),
 ('open','operation_a','OPEN',NULL,NULL,NULL),
 ('sibling','operation_a','COMPLETE',now(),NULL,NULL),
 ('no_closure','operation_a','COMPLETE',NULL,NULL,NULL),
 ('blocked','operation_a','BLOCK',now(),NULL,NULL),
 ('invalid_transit','operation_a','COMPLETE',now(),NULL,NULL),
 ('lease_without_owner','operation_a','COMPLETE',now(),NULL,now()+interval '1 hour'),
 ('lease_without_expiry','operation_a','COMPLETE',now(),'worker',NULL),
 ('foreign_operation','operation_a','COMPLETE',now(),NULL,NULL),
 ('future_closure','operation_a','COMPLETE',now()+interval '1 hour',NULL,NULL),
 ('null_status','operation_a','COMPLETE',now(),NULL,NULL),
 ('completed_other','operation_b','FINISHED',now(),NULL,NULL)
), fx_status(operation_code,status,closed_state) AS (
 VALUES ('operation_a','COMPLETE','COMPLETED'),('operation_a','OPEN','ACTIVE'),
 ('operation_a','BLOCK','BLOCKED'),('operation_b','FINISHED','COMPLETED')
), fx_deprecated(execution_id) AS (VALUES ('deprecated')),
"""
query = fixture + source[source.index(anchor) + len("WITH "):]
for relation, projection in {"private.lf_harness_dispatch_v1":"fx_dispatch","public.lf_operation_execution":"fx_execution","private.lf_harness_execution_status_map_v1":"fx_status","private.lf_harness_execution_deprecation_v1":"fx_deprecated"}.items():
    assert relation in query
    query = query.replace(relation, projection)
env = dict(os.environ, PGOPTIONS="-c default_transaction_read_only=on")
result = subprocess.run(["psql", "-X", "-At", "-v", "ON_ERROR_STOP=1", "-c", query],
                        env=env, check=True, capture_output=True, text=True)
inventory = json.loads(result.stdout)
expected = {
    "PRESERVE_DEPRECATED_UNTIL_ARCHIVE_READBACK": 1,
    "PRESERVE_IDENTITY_MISMATCH": 1,
    "PRESERVE_INCONSISTENT_TRANSIT_TIMELINE": 3,
    "PRESERVE_LEASE": 3,
    "PRESERVE_NONTERMINAL_RUN": 4,
    "PRESERVE_TRANSIT_OPEN": 5,
    "PRESERVE_UNCLASSIFIED_RUN": 1,
    "PRESERVE_UNKNOWN_PARENT": 1,
    "REVIEW_CLOSED_TRANSIT": 2,
}
observed = {row["disposition"]: row["rows"] for row in inventory["groups"]}
assert observed == expected, inventory
assert inventory["dispatch_rows"] == sum(expected.values())
assert inventory["reviewable_rows"] == expected["REVIEW_CLOSED_TRANSIT"]
assert inventory["authorized_delete_rows"] == 0
assert inventory["deletion_authority"] is False
assert inventory["mode"] == "DRY_RUN_ONLY"
assert inventory["reviewable_dispatch_ids"] == [1,18]
assert len(inventory["review_batch_sha256"]) == 64 and len(inventory["inventory_sha256"]) == 64
assert inventory["next_contract"]["effect_authority"] is False
assert inventory["next_contract"]["action"] == "RESOLVE_EXISTING_RETENTION_POLICY_AND_DEPENDENCIES"
# Exact observations are deterministic under the same transaction timestamp.
# A changed reviewable identity changes its batch digest; a changed protected
# row changes the inventory fingerprint but not the review batch.
fixed = query.replace("now()", "timestamptz '2020-01-02T00:00:00Z'").replace(
    "statement_timestamp()", "timestamptz '2020-01-02T00:00:00Z'")
def read(q):
    return json.loads(subprocess.run(["psql","-X","-At","-v","ON_ERROR_STOP=1","-c",q],
                        env=env,check=True,capture_output=True,text=True).stdout)
baseline=read(fixed)
assert read(fixed)==baseline
changed=read(fixed.replace("(18,'completed_other'", "(28,'completed_other'"))
assert changed["reviewable_dispatch_ids"]==[1,28]
assert changed["review_batch_sha256"]!=baseline["review_batch_sha256"]
protected=read(fixed.replace("(17,'null_status'", "(27,'null_status'"))
assert protected["inventory_sha256"]!=baseline["inventory_sha256"]
assert protected["review_batch_sha256"]==baseline["review_batch_sha256"]
# No reviewable rows: preserve them and explicitly continue other work.
none=read(fixed.replace("(1,'completed','operation_a','DONE'", "(1,'completed','operation_a','CLAIMED'").replace(
    "(18,'completed_other','operation_b','DONE'","(18,'completed_other','operation_b','CLAIMED'"))
assert none["reviewable_rows"]==0 and none["reviewable_dispatch_ids"]==[]
assert none["next_contract"]["action"]=="PRESERVE_TRANSIT_AND_CONTINUE_ELIGIBLE_WORK"
assert not none["next_contract"]["terminal_response_allowed"]
print("HARNESS_RETENTION_READBACK_PG17_PASS", json.dumps({
    "cases": sum(expected.values()), "groups": observed, "authorized_delete_rows": 0,
    "fixture_only": True, "production_write": False,
}, sort_keys=True))
