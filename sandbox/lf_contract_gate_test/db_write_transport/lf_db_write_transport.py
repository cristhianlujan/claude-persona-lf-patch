#!/usr/bin/env python3
"""Deterministic selector for LF database-write transport (v2).

Two entry points with different callers:

* ``select_route`` is the AGENT-facing selector (CLI default). Every agent DB
  write must start at the Router (ACT-0001) and hold an ``ACTUALIZACION_DB_LF``
  execution. Without it the answer is ``REDIRECT_TO_ROUTER``. With it, every
  target type is delivered as a migration through the LF Migration Merge Train
  (PR + ``ready-to-merge``). Agents never get a direct DB executor.
* ``select_transport`` is TRAIN-INTERNAL. Only the Merge Train
  (``lf_migration_exact_apply.py``) uses it to pick its own executor for an
  already-admitted migration. It is not a route for agents.

This module grants no authority and never writes to the database by itself.
"""
from __future__ import annotations

import argparse
import json
import re
import hashlib
from pathlib import Path
from dataclasses import asdict, dataclass

CAPABILITY_CODE = "DB_WRITE_TRANSPORT"
CAPABILITY_VERSION = "2.1.0"
MIGRATION_MODE = "EXACT_VERSION_SOURCE_FIRST"
# Train-internal executors (used only inside the LF Migration Merge Train).
MIGRATION_PRIMARY = "SUPABASE_CLI_DB_PUSH_LINKED"
MIGRATION_FALLBACK = "SOURCE_FIRST_EXACT_VERSION_MANUAL_LEDGER_DML"
FILENAME_RE = re.compile(r"^(?P<version>\d{14})_(?P<name>[a-zA-Z0-9][a-zA-Z0-9_]*)\.sql$")

# Agent-facing route.
ROUTER_AUTHORITY = "ACT-0001"
ROUTER_OPERATION = "ACTUALIZACION_DB_LF"
AGENT_ROUTE_REDIRECT = "REDIRECT_TO_ROUTER"
AGENT_ROUTE_TRAIN = "MIGRATION_VIA_MERGE_TRAIN"
AGENT_EXECUTOR = "LF_MIGRATION_MERGE_TRAIN"
AGENT_TARGET_TYPES = {"MIGRATION", "DB", "FUNCTION", "TRIGGER", "CAPABILITY"}
EXECUTION_ID_RE = re.compile(r"^EXEC-[A-Z0-9][A-Z0-9_-]*$")
AGENT_FORBIDDEN = (
    "SUPABASE_MCP_APPLY_MIGRATION",
    "SUPABASE_MCP_EXECUTE_SQL_DDL_OR_MIGRATION_DML",
    "SUPABASE_CLI_DB_PUSH_BY_AGENT",
    "SUPABASE_SQL_EDITOR_SCHEMA_CHANGE",
    "PSQL_DIRECT_SCHEMA_CHANGE",
    "MANUAL_SCHEMA_MIGRATIONS_LEDGER_DML",
    "DB_WRITE_WITHOUT_ROUTER_EXECUTION",
    "UNCLASSIFIED_MIGRATION_NAME",
)
TRAIN_STEPS = (
    "WRITE_CHANGE_AS_ONE_MIGRATION_FILE_IN_SUPABASE_MIGRATIONS",
    "ONE_MIGRATION_PER_PR",
    "NAME_PER_POL_LF_MIGRATION_NAMING",
    "VERSION_IS_ASSIGNED_OR_REASSIGNED_BY_TRAIN",
    "OPEN_PR_NOT_DRAFT",
    "REQUIRED_CHECKS_GREEN_ON_EXACT_HEAD",
    "ONE_TRAIN_AT_A_TIME_NO_OTHER_READY_TO_MERGE_IN_FLIGHT",
    "LABEL_READY_TO_MERGE",
    "MERGE_TRAIN_APPLIES_AND_MERGES",
    "LEDGER_AND_MAIN_READBACK",
)
ON_DENIED = "READ_ONLY_OR_PERMISSION_DENIAL_IS_INTENTIONAL_DO_NOT_SEEK_ANOTHER_ROUTE_USE_MERGE_TRAIN"
EXECUTION_REQUEST = (
    "IF_NO_ACTUALIZACION_DB_LF_EXECUTION_STATE_EXACT_TARGET_IN_PR_AND_REQUEST_IT_FROM_OWNER"
    ";TRAIN_MANAGED_EXECUTION_WHEN_ENABLED"
)
PREVENTION_RULES = (
    "PRV-CI-009",
    "PRV-DB-GIT-FIRST-PERSISTENT-OBJECT-001",
    "PRV-SQL-001",
    "PRV-SQL-007",
    "PRV-SQL-012",
    "PRV-RTE-006",
)


@dataclass(frozen=True)
class Decision:
    capability_code: str
    target_type: str
    mode: str
    executor: str
    fallback_executor: str | None
    migration_version: str | None
    migration_name: str | None
    fail_closed: bool
    forbidden: tuple[str, ...]
    required_preconditions: tuple[str, ...]
    required_postconditions: tuple[str, ...]


@dataclass(frozen=True)
class AgentRoute:
    capability_code: str
    capability_version: str
    target_type: str
    route: str
    executor: str | None
    router_authority: str
    router_operation: str
    router_execution_id: str | None
    migration_version: str | None
    migration_name: str | None
    fail_closed: bool
    steps: tuple[str, ...]
    forbidden: tuple[str, ...]
    policies: tuple[str, ...]
    on_denied: str
    execution_request: str | None
    prevention_rules: tuple[str, ...]


def select_route(
    target_type: str,
    migration_path: str | None = None,
    router_execution_id: str | None = None,
    router_operation: str | None = None,
) -> AgentRoute:
    """Agent-facing route. Always Router first, then Merge Train.

    Router passage is shown either by an ``ACTUALIZACION_DB_LF`` execution id or
    by the operation code returned by ``lf_router_resolve_v1`` (read-only).
    """
    target = (target_type or "").strip().upper()
    if target not in AGENT_TARGET_TYPES:
        raise ValueError(f"UNSUPPORTED_TARGET_TYPE:{target or 'EMPTY'}")
    execution = (router_execution_id or "").strip()
    has_execution = EXECUTION_ID_RE.fullmatch(execution) is not None
    resolved = (router_operation or "").strip().upper() == ROUTER_OPERATION
    if not has_execution and not resolved:
        return AgentRoute(
            capability_code=CAPABILITY_CODE,
            capability_version=CAPABILITY_VERSION,
            target_type=target,
            route=AGENT_ROUTE_REDIRECT,
            executor=None,
            router_authority=ROUTER_AUTHORITY,
            router_operation=ROUTER_OPERATION,
            router_execution_id=None,
            migration_version=None,
            migration_name=None,
            fail_closed=True,
            steps=(
                "RESOLVE_ROUTE_VIA_ACT_0001_LF_ROUTER_RESOLVE_V1",
                "READ_POLICY_SNAPSHOT_V_LF_OPERATION_POLICY_SNAPSHOT",
                "RETRY_SELECT_ROUTE_WITH_ROUTER_OPERATION_OR_EXECUTION_ID",
            ),
            forbidden=AGENT_FORBIDDEN,
            policies=(),
            on_denied=ON_DENIED,
            execution_request=None,
            prevention_rules=PREVENTION_RULES,
        )
    version = name = None
    if target == "MIGRATION":
        if not migration_path:
            raise ValueError("MIGRATION_PATH_REQUIRED")
        filename = migration_path.replace("\\", "/").rsplit("/", 1)[-1]
        match = FILENAME_RE.fullmatch(filename)
        if not match:
            raise ValueError("MIGRATION_FILENAME_MUST_BE_TIMESTAMPED_SQL")
        version, name = match.group("version"), match.group("name")
    return AgentRoute(
        capability_code=CAPABILITY_CODE,
        capability_version=CAPABILITY_VERSION,
        target_type=target,
        route=AGENT_ROUTE_TRAIN,
        executor=AGENT_EXECUTOR,
        router_authority=ROUTER_AUTHORITY,
        router_operation=ROUTER_OPERATION,
        router_execution_id=execution if has_execution else None,
        migration_version=version,
        migration_name=name,
        fail_closed=True,
        steps=TRAIN_STEPS,
        forbidden=AGENT_FORBIDDEN,
        policies=("POL-LF-MIGRATION-NAMING",),
        on_denied=ON_DENIED,
        execution_request=None if has_execution else EXECUTION_REQUEST,
        prevention_rules=PREVENTION_RULES,
    )


def prepare_source_candidate(packet: dict, source: bytes) -> dict:
    """Bind a *proposal* to the observed ACT-0001 refusal, not effect authority.

    Recover the already authorized PUBLIC_SOURCE_SANDBOX_NON_EFFECT work after
    an intent/scope refusal. The separate Train admission remains the only
    persistent-effect route; no label, execution, receipt, catalog match or
    semantic attestation is manufactured here.

    The exact candidate and owner scope are data for PR audit. This function
    cannot attest the caller's authorization or source ancestry. Consumers must
    read back the source, obtain the real audit/Train authority and revalidate.
    """
    errors = []
    if not isinstance(packet, dict):
        raise ValueError("SOURCE_CANDIDATE_PACKET_INVALID")
    literal = packet.get("literal_request")
    router = packet.get("router_result")
    scope = packet.get("scope")
    target = packet.get("target")
    registry = packet.get("action_registry_readback")
    router = router if isinstance(router, dict) else {}
    scope = scope if isinstance(scope, dict) else {}
    target = target if isinstance(target, dict) else {}
    registry = registry if isinstance(registry, dict) else {}
    literal_sha = hashlib.sha256(literal.encode("utf-8")).hexdigest() if isinstance(literal, str) and literal.strip() else None
    if not literal_sha or router.get("request_sha256") != literal_sha:
        errors.append("SOURCE_CANDIDATE_LITERAL_UNBOUND")
    if (router.get("router") != ROUTER_AUTHORITY or router.get("status") != "BLOCKED"
        or router.get("blocking_code") not in {
            "BLOCK_SCOPE_SEMANTICS_UNATTESTED",
            "BLOCK_EXPLICIT_TARGET_INTENT_ATTESTATION_REQUIRED",
        } or router.get("operation_ready") is not False
        or router.get("downstream_execution_allowed") is not False
        or router.get("operation_code") is not None):
        errors.append("SOURCE_CANDIDATE_REFUSAL_NOT_APPLICABLE")
    allowed = scope.get("allowed")
    forbidden = scope.get("forbidden")
    def valid_refs(v):
        return isinstance(v, list) and bool(v) and all(isinstance(x, str) and x.strip() for x in v)
    if (not isinstance(scope.get("business"), str) or not scope["business"].strip()
        or not isinstance(scope.get("authorization_ref"), str) or not scope["authorization_ref"].strip()
        or not valid_refs(allowed) or not valid_refs(forbidden)):
        errors.append("SOURCE_CANDIDATE_SCOPE_INCOMPLETE")
    elif set(allowed) & set(forbidden):
        errors.append("SOURCE_CANDIDATE_SCOPE_INCOMPLETE")
    reported_business = router.get("negocio_codigo")
    if reported_business and reported_business != scope.get("business"):
        errors.append("SOURCE_CANDIDATE_BUSINESS_MISMATCH")
    path = target.get("path")
    match = re.fullmatch(r"supabase/migrations/(\d{14}_[a-zA-Z0-9][a-zA-Z0-9_]*\.sql)", path) if isinstance(path, str) else None
    if (not match or target.get("type") != "MIGRATION"
        or not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", str(target.get("repository", "")))
        or not re.fullmatch(r"[0-9a-f]{40}", str(target.get("base_head", "")))
        or not isinstance(source, bytes) or not source
        or target.get("source_sha256") != (hashlib.sha256(source).hexdigest() if isinstance(source, bytes) else None)):
        errors.append("SOURCE_CANDIDATE_SOURCE_UNBOUND")
    # Catalog eligibility is observed data, never semantic or effect permission.
    if (registry.get("asset_type") != "MIGRATION" or registry.get("action_code") != "UPDATE"
        or registry.get("operation_code") != ROUTER_OPERATION or registry.get("status") != "ACTIVE"
        or registry.get("write_allowed") is not True
        or registry.get("requires_existing_target") is not False
        or registry.get("requires_missing_target") is not False):
        errors.append("SOURCE_CANDIDATE_CATALOG_INAPPLICABLE")
    if match and valid_refs(allowed) and path not in allowed:
        errors.append("SOURCE_CANDIDATE_TARGET_OUTSIDE_SCOPE")
    if match and valid_refs(forbidden) and any(path == x or (x.endswith("/") and path.startswith(x)) for x in forbidden):
        errors.append("SOURCE_CANDIDATE_FORBIDDEN_TARGET")
    result = {
        "status": "SOURCE_CANDIDATE_BLOCKED" if errors else "SOURCE_CANDIDATE_PREPARED_NON_EFFECT",
        "carrier": "PUBLIC_SOURCE_SANDBOX_NON_EFFECT",
        "router_route": AGENT_ROUTE_REDIRECT,
        "router_operation": None,
        "scope_attested": False,
        "route_authority": False,
        "effect_authority": False,
        "downstream_execution_allowed": False,
        "merge_allowed": False,
        "request_sha256": literal_sha,
        "scope": scope,
        "target": target,
        "blocking_codes": errors,
        "next_action": "CORRECT_CANDIDATE_EVIDENCE" if errors else "DRAFT_PR_EXACT_SCOPE_FOR_EXISTING_TRAIN_AUTHORITY",
        "required_before_effect": TRAIN_STEPS,
    }
    return result


def select_transport(target_type: str, migration_path: str | None = None) -> Decision:
    """TRAIN-INTERNAL executor selection. Agents must use ``select_route``."""
    target = (target_type or "").strip().upper()
    if target == "MIGRATION":
        if not migration_path:
            raise ValueError("MIGRATION_PATH_REQUIRED")
        filename = migration_path.replace("\\", "/").rsplit("/", 1)[-1]
        match = FILENAME_RE.fullmatch(filename)
        if not match:
            raise ValueError("MIGRATION_FILENAME_MUST_BE_TIMESTAMPED_SQL")
        return Decision(
            capability_code=CAPABILITY_CODE,
            target_type=target,
            mode=MIGRATION_MODE,
            executor=MIGRATION_PRIMARY,
            fallback_executor=MIGRATION_FALLBACK,
            migration_version=match.group("version"),
            migration_name=match.group("name"),
            fail_closed=True,
            forbidden=(
                "SUPABASE_MCP_APPLY_MIGRATION_WHEN_EXACT_VERSION_REQUIRED",
                "SERVER_SIDE_TIMESTAMP_REMINT",
                "POST_APPLY_RENAME_AS_NORMAL_FLOW",
                "MIGRATION_PARITY_BYPASS",
                "DB_APPLY_BEFORE_GIT_SOURCE_READBACK",
                "PASS_WITHOUT_MIGRATION_SAGA_CONSISTENT",
            ),
            required_preconditions=(
                "ROUTER_BINDING_ACTUALIZACION_DB_LF",
                "EKB_READBACK",
                "EXACT_SOURCE_PATH_BOUND",
                "GIT_SOURCE_PERSISTED_EXACT_HEAD",
                "GIT_SOURCE_READBACK",
                "MIGRATION_ORCHESTRATED_SAGA_READY_TO_APPLY",
                "MIGRATION_SOURCE_PARITY_PRECHECK",
                "ROLLBACK_OR_FAIL_FORWARD_PLAN",
            ),
            required_postconditions=(
                "EXACT_LEDGER_VERSION_NAME_READBACK",
                "MIGRATION_SOURCE_PARITY_RETEST",
                "MIGRATION_ORCHESTRATED_SAGA_CONSISTENT",
                "EXACT_HEAD_CI_PASS",
                "EKB_CLOSEOUT",
            ),
        )
    if target in {"DB", "FUNCTION", "TRIGGER", "CAPABILITY"}:
        raise ValueError(f"DIRECT_DB_WRITE_RETIRED_USE_ROUTER_AND_MERGE_TRAIN:{target}")
    raise ValueError(f"UNSUPPORTED_TARGET_TYPE:{target or 'EMPTY'}")


def self_test() -> None:
    m = select_transport("MIGRATION", "supabase/migrations/20260917191749_lf_example_v1.sql")
    assert m.mode == MIGRATION_MODE
    assert m.executor == MIGRATION_PRIMARY
    assert m.migration_version == "20260917191749"
    assert m.migration_name == "lf_example_v1"
    assert "GIT_SOURCE_PERSISTED_EXACT_HEAD" in m.required_preconditions
    assert "MIGRATION_ORCHESTRATED_SAGA_READY_TO_APPLY" in m.required_preconditions
    assert "MIGRATION_ORCHESTRATED_SAGA_CONSISTENT" in m.required_postconditions
    assert "PASS_WITHOUT_MIGRATION_SAGA_CONSISTENT" in m.forbidden
    for target in ("DB", "FUNCTION", "TRIGGER", "CAPABILITY"):
        try:
            select_transport(target)
        except ValueError as exc:
            assert str(exc).startswith("DIRECT_DB_WRITE_RETIRED_USE_ROUTER_AND_MERGE_TRAIN")
        else:
            raise AssertionError(f"direct transport still available: {target}")
    # Agent route: no Router execution -> redirect to Router.
    for target in sorted(AGENT_TARGET_TYPES):
        path = "supabase/migrations/20260917191749_lf_example_v1.sql" if target == "MIGRATION" else None
        for missing in (None, "", "UNKNOWN", "exec-lowercase", "N13-PAULO178-CLOSE"):
            r = select_route(target, path, missing)
            assert r.route == AGENT_ROUTE_REDIRECT, (target, missing)
            assert r.executor is None
            assert r.router_operation == ROUTER_OPERATION
        # Agent route with Router execution -> Merge Train only.
        r = select_route(target, path, "EXEC-DB-EXAMPLE-20261012-001")
        assert r.route == AGENT_ROUTE_TRAIN
        assert r.executor == AGENT_EXECUTOR
        assert "LABEL_READY_TO_MERGE" in r.steps
        assert "SUPABASE_MCP_APPLY_MIGRATION" in r.forbidden
        assert "SUPABASE_CLI_DB_PUSH_BY_AGENT" in r.forbidden
        assert r.executor not in (MIGRATION_PRIMARY, MIGRATION_FALLBACK, "SUPABASE_MCP")
    # Router resolution without execution -> Train route plus execution request.
    r = select_route("FUNCTION", None, None, "ACTUALIZACION_DB_LF")
    assert r.route == AGENT_ROUTE_TRAIN and r.router_execution_id is None
    assert r.execution_request == EXECUTION_REQUEST
    assert "OPEN_PR_NOT_DRAFT" in r.steps and "ONE_TRAIN_AT_A_TIME_NO_OTHER_READY_TO_MERGE_IN_FLIGHT" in r.steps
    assert r.on_denied == ON_DENIED and "PRV-CI-009" in r.prevention_rules
    for wrong in ("ACTUALIZACION_PERFIL_LF", "", None):
        assert select_route("FUNCTION", None, None, wrong).route == AGENT_ROUTE_REDIRECT
    r = select_route("FUNCTION", None, "EXEC-X-1", None)
    assert r.execution_request is None
    r = select_route("MIGRATION", "supabase/migrations/20260917191749_lf_example_v1.sql", "EXEC-X-1")
    assert (r.migration_version, r.migration_name) == ("20260917191749", "lf_example_v1")
    try:
        select_route("MIGRATION", None, "EXEC-X-1")
    except ValueError as exc:
        assert str(exc) == "MIGRATION_PATH_REQUIRED"
    else:
        raise AssertionError("agent migration route without path accepted")
    for bad in ("lf_missing_timestamp.sql", "20260917_short.sql", "20260917191749_bad-name.sql"):
        try:
            select_transport("MIGRATION", bad)
        except ValueError:
            pass
        else:
            raise AssertionError(f"bad migration filename accepted: {bad}")
    try:
        select_transport("MIGRATION")
    except ValueError as exc:
        assert str(exc) == "MIGRATION_PATH_REQUIRED"
    else:
        raise AssertionError("missing migration path accepted")
    for fn in (select_transport, select_route):
        try:
            fn("TABLE")
        except ValueError as exc:
            assert str(exc).startswith("UNSUPPORTED_TARGET_TYPE")
        else:
            raise AssertionError("unsupported target accepted")
    # A refusal cannot be transformed into an approved Router operation. The
    # candidate can be built for audit with zero effect through the existing lane.
    import copy
    literal = "Owner authorizes repair candidate, excludes web"
    artifact = b"-- example proposal, no execution"
    sha = hashlib.sha256(literal.encode()).hexdigest()
    packet = {
        "literal_request": literal,
        "router_result": {"router": "ACT-0001", "status": "BLOCKED",
            "blocking_code": "BLOCK_EXPLICIT_TARGET_INTENT_ATTESTATION_REQUIRED",
            "request_sha256": sha, "operation_ready": False,
            "downstream_execution_allowed": False, "operation_code": None},
        "scope": {"business": "SALY", "authorization_ref": "owner-request:test",
            "allowed": ["supabase/migrations/20261222120000_lf_test.sql"],
            "forbidden": ["web/", "production"]},
        "target": {"type": "MIGRATION", "repository": "owner/repo",
            "path": "supabase/migrations/20261222120000_lf_test.sql",
            "base_head": "a"*40, "source_sha256": hashlib.sha256(artifact).hexdigest()},
        "action_registry_readback": {"asset_type": "MIGRATION", "action_code": "UPDATE",
            "operation_code": "ACTUALIZACION_DB_LF", "status": "ACTIVE", "write_allowed": True,
            "requires_existing_target": False, "requires_missing_target": False},
    }
    result = prepare_source_candidate(packet, artifact)
    assert result["status"] == "SOURCE_CANDIDATE_PREPARED_NON_EFFECT"
    assert not result["scope_attested"] and not result["route_authority"] and not result["effect_authority"]
    assert not result["merge_allowed"] and not result["downstream_execution_allowed"]
    assert result["router_operation"] is None
    assert select_route("MIGRATION", packet["target"]["path"]).route == AGENT_ROUTE_REDIRECT
    for field, value in (
        ("request_sha256", "0"*64), ("operation_ready", True),
        ("blocking_code", "BLOCK_ASSET_NOT_FOUND"), ("downstream_execution_allowed", True),
        ("negocio_codigo", "LF"),
    ):
        bad = copy.deepcopy(packet)
        bad["router_result"][field] = value
        assert prepare_source_candidate(bad, artifact)["status"] == "SOURCE_CANDIDATE_BLOCKED", field
    bad = copy.deepcopy(packet)
    bad["scope"]["forbidden"].append(packet["target"]["path"])
    assert prepare_source_candidate(bad, artifact)["blocking_codes"]
    bad = copy.deepcopy(packet)
    bad["scope"]["allowed"] = ["supabase/migrations/other.sql"]
    assert prepare_source_candidate(bad, artifact)["blocking_codes"]
    bad = copy.deepcopy(packet)
    bad["action_registry_readback"]["requires_existing_target"] = True
    assert prepare_source_candidate(bad, artifact)["blocking_codes"]
    assert prepare_source_candidate(packet, b"changed")["blocking_codes"]
    assert prepare_source_candidate(packet, artifact)["target"] == packet["target"]
    print("PASS_DB_WRITE_TRANSPORT_SELFTEST")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--target-type")
    parser.add_argument("--migration-path")
    parser.add_argument("--router-execution-id")
    parser.add_argument("--router-operation", help="operation_code returned by lf_router_resolve_v1")
    parser.add_argument(
        "--train-internal",
        action="store_true",
        help="Merge Train only: print the internal executor decision for an admitted migration.",
    )
    parser.add_argument("--source-candidate-packet", help="Non-effect proposal JSON; not Router authority")
    parser.add_argument("--source-candidate-file", help="Local exact candidate bytes")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
        return 0
    if args.source_candidate_packet or args.source_candidate_file:
        if (not args.source_candidate_packet or not args.source_candidate_file
            or args.train_internal or args.router_execution_id or args.router_operation
            or args.target_type or args.migration_path):
            parser.error("source candidate mode cannot request routing or execution authority")
        packet = json.loads(Path(args.source_candidate_packet).read_text(encoding="utf-8"))
        result = prepare_source_candidate(packet, Path(args.source_candidate_file).read_bytes())
        print(json.dumps(result, sort_keys=True, separators=(",", ":")))
        return 0 if not result["blocking_codes"] else 2
    if not args.target_type:
        parser.error("--target-type is required unless --self-test is used")
    if args.train_internal:
        decision = select_transport(args.target_type, args.migration_path)
        print(json.dumps(asdict(decision), sort_keys=True, separators=(",", ":")))
        return 0
    route = select_route(args.target_type, args.migration_path, args.router_execution_id, args.router_operation)
    print(json.dumps(asdict(route), sort_keys=True, separators=(",", ":")))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

