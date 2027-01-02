"""IG dispatch and held offer. No publication, external platform or qualification claim."""
import json
import sys

DATABASE = "lf_ig_object_binding"
HERE = "sandbox/lf_contract_gate_test/nucleo_ci"


def _fixture(root, migration):
    def read(suffix):
        path, = migration.parent.glob("*_" + suffix + ".sql")
        return path.read_text(encoding="utf-8")

    def section(source, first, stop):
        start = source.index(first)
        return source[start:source.index(stop, start)]

    # Only published definitions. Keep receipt generation, dispatch guard, bind,
    # version hash trigger, discovery, qualification check and object RPC intact.
    prelude = (root / HERE / "profile_typed_context_pg17.sql").read_text(encoding="utf-8")
    port = (root / "supabase/tests/lf_component_revision_requirements_pg17.mjs").read_text(encoding="utf-8")
    setup, tests = (root / HERE / "ig_object_binding_pg17.sql").read_text(encoding="utf-8").split("-- CASES\n")
    guard = read("lf_orchestrator_entry_guard_v1")
    requirement = read("lf_component_revision_requirements_v1")
    discovery = read("lf_capability_discovery_context_v1").split("$ddl$")
    if len(discovery) != 3:
        raise ValueError("Reconcile the canonical IG discovery predecessor.")
    return "\n".join((
        setup,
        section(prelude, "DO $roles$", "ALTER TABLE public.lf_capability_registry ADD COLUMN"),
        read("lf_capability_registry_destination_resolution_v1").split("create or replace function public.fn_lf_capability_promote_v1(")[0],
        section(guard, "alter table public.lf_capability_registry", "create or replace function private.fn_lf_capability_bind_core_v1"),
        section(read("lf_profile_typed_context_v1"), "CREATE FUNCTION private.fn_lf_capability_bind_core_v1", "CREATE FUNCTION private.lf_profile_context_material_bind_v1"),
        section(guard, "create or replace function public.fn_lf_capability_bind_current_v1", "create or replace view public.v_lf_capability_entry_guard_v1"),
        # Existing isolated projection and lifecycle fixtures. No mocked qualification result.
        section(prelude, "CREATE FUNCTION private.lf_component_readback_projection_v1", "DO $roles$"),
        section(port, "CREATE TABLE public.lf_test_requirement_bindings", "CREATE TABLE public.lf_strategy_snapshots"),
        section(port, "CREATE FUNCTION public.lf_lifecycle_action_target_state_v1", "CREATE FUNCTION public.lf_lifecycle_resolve_transition_v1"),
        section(read("s30_table_driven_lifecycle_qualification_schema_v1"), "CREATE OR REPLACE FUNCTION public.lf_test_requirement_applies_v1", "CREATE OR REPLACE FUNCTION public.lf_required_test_suite_fingerprint_v1"),
        section(requirement, "CREATE FUNCTION public.lf_test_requirement_applies_v1", "-- The same fingerprint"),
        section(read("lf_component_normalized_currentness_v1"), "CREATE OR REPLACE FUNCTION public.lf_qualification_current_v1", "END $function$;") + "END $function$;",
        section(prelude, "CREATE FUNCTION private.lf_component_digest_v1", "CREATE FUNCTION public.lf_qualification_current_v1"),
        section(read("lf_capability_interface_need_v1"), "CREATE FUNCTION private.lf_capability_interface_need_valid_v1", "REVOKE ALL ON FUNCTION private.lf_capability_interface_need_valid_v1"),
        discovery[1],
        section(read("lf_input_governance_runtime_bindings_v1"), "create or replace function public.fn_input_governance_execute(", "do $selftest$"),
        read("lf_input_governance_execute_postgrest_timeout_v1"),
        """CREATE TEMP TABLE screen_prior AS SELECT oid, pg_get_functiondef(oid) ddl,proacl
           FROM pg_proc WHERE oid='public.fn_input_governance_execute(integer,text)'::regprocedure;""",
        migration.read_text(encoding="utf-8"),
        tests,
    ))


def qualify(root, query, migration):
    sys.path.insert(0, str(root / HERE / "../transversal_assets/validation_report"))
    from validation_report import ValidationReport

    result = json.loads(query(_fixture(root, migration)))
    report = ValidationReport(name="IG_object_dispatch_fixture")
    for scope in ("MODULE", "PROCESS", "FLOW", "API"):
        for probe in ("direct_denied", "empty_offer", "wrong_revision", "wrong_plan", "bound", "replay", "matched", "unqualified", "expired"):
            report.check(scope + "." + probe, result.get(scope, {}).get(probe) is True,
                         "IG_OBJECT_DISPATCH", "Reconcile " + probe + " against the bound execution.")
    for key in ("screen_retained", "no_receipts", "binding_count"):
        report.check(key, result.get(key) is True, "IG_OBJECT_EFFECT", "Inspect " + key)
    print("IG_OBJECT_DISPATCH_REPORT " + json.dumps(report.result(), sort_keys=True), flush=True)
    report.raise_if_failed()
    print("IG_OBJECT_BINDING_PG17_PASS scope=FIXTURE_ONLY qualification=HELD", flush=True)
