"""Probe the exact SQL resolver with the existing project, then validate its selector feed."""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from capability_selector_v1 import select_capabilities


def probe_sql() -> str:
    migrations = Path(__file__).resolve().parents[4] / "supabase" / "migrations"
    migration, = migrations.glob("*_lf_capability_interface_discovery_v1.sql")
    body = migration.read_text(encoding="utf-8").split("AS $discovery$\n", 1)[1].split("\n$discovery$;", 1)[0]
    body = body.strip().removesuffix(";").replace("p_query", "p.payload")
    sql = f"""WITH existing_current AS (
  SELECT v.manifest#>>'{{contract,schema_version}}' AS interface_id,
    private.lf_component_digest_v1(v.manifest->'contract') AS contract_sha256,
    v.capability_code, v.manifest_sha256
  FROM public.lf_capability_current c
  JOIN public.lf_capability_registry r ON r.capability_code=c.capability_code AND r.status='ACTIVE'
  JOIN public.lf_capability_version_registry v ON v.capability_code=c.capability_code
    AND v.version=c.version AND v.manifest_sha256=c.manifest_sha256
  WHERE v.release_state='RELEASED' AND v.manifest#>>'{{contract,schema_version}}' IS NOT NULL
  ORDER BY v.capability_code LIMIT 2
), historic AS (
  SELECT b.execution_id,v.manifest#>>'{{contract,schema_version}}' AS interface_id,
    private.lf_component_digest_v1(v.manifest->'contract') AS contract_sha256,
    v.capability_code,v.manifest_sha256
  FROM public.lf_capability_binding b
  JOIN public.lf_operation_execution e USING (execution_id)
  JOIN public.lf_capability_version_registry v ON v.capability_code=b.capability_code
    AND v.version=b.bound_version AND v.manifest_sha256=b.bound_manifest_sha256
  WHERE b.binding_state IN ('BOUND','PINNED') AND e.status='COMPLETED'
    AND v.manifest#>>'{{contract,schema_version}}' IS NOT NULL
  ORDER BY b.bound_at DESC,b.execution_id LIMIT 1
), base AS (
  SELECT *,jsonb_build_object('schema_version','LF_CAPABILITY_INTERFACE_QUERY_V1','mode','CURRENT',
    'interface_id',interface_id,'contract_sha256',contract_sha256) AS payload FROM existing_current
), probes AS (
  SELECT 'CURRENT_'||interface_id AS scenario,capability_code,manifest_sha256,'PRESENT' AS expected,payload FROM base
  UNION ALL
  SELECT 'INCOMPATIBLE',NULL,NULL,'ABSENT',payload||jsonb_build_object('contract_sha256',repeat('0',64))
    FROM (SELECT payload FROM base LIMIT 1) x
  UNION ALL
  SELECT 'PINNED_COMPLETED',capability_code,manifest_sha256,'PRESENT',
    jsonb_build_object('schema_version','LF_CAPABILITY_INTERFACE_QUERY_V1','mode','PINNED',
       'execution_id',execution_id,'interface_id',interface_id,'contract_sha256',contract_sha256)
    FROM historic
  UNION ALL
  SELECT 'MISSING_PIN',NULL,NULL,'UNDETERMINED',
    payload||'{{"mode":"PINNED","execution_id":"LF-CONTRACT-TEST-NONEXISTENT"}}'::jsonb
    FROM (SELECT payload FROM base LIMIT 1) x
  UNION ALL
  SELECT 'INVALID_PIN',NULL,NULL,'BLOCKED',payload||'{{"mode":"PINNED"}}'::jsonb
    FROM (SELECT payload FROM base LIMIT 1) x
)
SELECT p.scenario,p.capability_code,p.manifest_sha256,p.expected,detail.discovery
FROM probes p CROSS JOIN LATERAL ({body}) AS detail(discovery)
ORDER BY p.scenario;"""
    # The read-only probe role cannot execute the private digest. Inline the
    # expression verified in the installed lf_component_digest_v1 definition.
    return sql.replace(
        "private.lf_component_digest_v1(v.manifest->'contract')",
        "encode(extensions.digest(convert_to((v.manifest->'contract')::text,'UTF8'),'sha256'),'hex')",
    )


def verify(rows: list[dict]) -> None:
    assert len(rows) == 6, "two real current interfaces and four authority cases"
    declared = {row["scenario"]: row for row in rows}
    current_rows = [row for row in rows if row["scenario"].startswith("CURRENT_")]
    assert len(current_rows) == 2
    assert len({row["capability_code"] for row in current_rows}) == 2
    for row in rows:
        discovery = row["discovery"]
        assert discovery["state"] == row["expected"], row
        if row["scenario"].startswith("CURRENT_"):
            assert row["capability_code"] in select_capabilities(**discovery["selector_input"])["selected_capabilities"]
            assert any(
                rev["capability_code"] == row["capability_code"]
                and rev["manifest_sha256"] == row["manifest_sha256"]
                for rev in discovery["candidates"]
            )
        else:
            assert discovery["selector_input"] is None
    pinned = declared["PINNED_COMPLETED"]
    assert pinned["discovery"]["candidates"][0]["manifest_sha256"] == pinned["manifest_sha256"]
    assert declared["INCOMPATIBLE"]["discovery"]["code"] == "INTERFACE_CONTRACT_INCOMPATIBLE"
    assert declared["MISSING_PIN"]["discovery"]["candidates"] == []
    print("PASS capability interface discovery 6/6, including the existing selector")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--query", action="store_true")
    mode.add_argument("--verify", type=Path)
    args = parser.parse_args()
    if args.query:
        print(probe_sql())
    else:
        verify(json.loads(args.verify.read_text(encoding="utf-8-sig")))
