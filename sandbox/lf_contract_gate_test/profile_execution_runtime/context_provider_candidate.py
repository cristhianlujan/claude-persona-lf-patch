"""Isolated consumer candidate for channel-context discovery.

Reuse LF_CAPABILITY_INTERFACE_SOURCE_V1 + existing CAPABILITY_SELECTOR.
The route binding MUST be supplied by the competent operation/step authority,
not a request, LLM, or inferred business/profile. No new catalog/writer.
This candidate performs discovery only; it is not installed in the DB
context-admission path and cannot authorize provider invocation or effects.
"""
from pathlib import Path
import sys

_ASSETS = Path(__file__).resolve().parents[1] / "transversal_assets" / "capability_selector"
if str(_ASSETS) not in sys.path:
    sys.path.insert(0, str(_ASSETS))
from interface_catalog_v1 import discover_from_readback


def resolve_channel_context_provider(execution_id, handoff, binding, source):
    """Consume exact route/step binding and canonical discovery; fail closed.

    binding is a projection of the authoritative pinned step policy. This
    pure consumer checks consistency; it does not authenticate that policy.
    No implicit fallback, wildcard business, or cross-execution readback.
    """
    def blocked(code):
        return {"status": "BLOCKED", "code": code,
                "provider": None, "effect_authority": False,
                "context_admitted": False}

    if not isinstance(execution_id, str) or not execution_id.strip():
        return blocked("CONTEXT_EXECUTION_ID_INVALID")
    if not isinstance(handoff, dict) or not isinstance(binding, dict):
        return blocked("CONTEXT_ROUTE_BINDING_REQUIRED")
    scope = handoff.get("scope")
    if not isinstance(scope, dict):
        return blocked("CONTEXT_ROUTE_SCOPE_REQUIRED")
    route = {
        "business": handoff.get("business"), "channel": handoff.get("channel"),
        "operation_code": handoff.get("operation_code"),
        "target_type": scope.get("target_type"),
    }
    if not all(isinstance(x, str) and x and x == x.strip() and "*" not in x
               for x in route.values()):
        return blocked("CONTEXT_ROUTE_INVALID")
    if handoff.get("effect_authority") is not False:
        return blocked("CONTEXT_EFFECT_OUTSIDE_SCOPE")
    if (binding.get("execution_id") != execution_id
            or binding.get("route") != route):
        return blocked("CONTEXT_ROUTE_BINDING_MISMATCH")
    requirement = binding.get("requirement")
    mode = binding.get("mode")
    if not isinstance(requirement, dict) or mode not in ("CURRENT", "PINNED"):
        return blocked("CONTEXT_INTERFACE_BINDING_REQUIRED")
    if not isinstance(source, dict) or not isinstance(source.get("context"), dict):
        return blocked("CONTEXT_PROVIDER_READBACK_REQUIRED")
    if source["context"].get("consumer_scope") != "OPERATION/" + route["operation_code"]:
        return blocked("CONTEXT_PROVIDER_SCOPE_MISMATCH")
    discovery = discover_from_readback(requirement, source, mode, execution_id)
    offers = discovery.get("candidates", [])
    if discovery.get("state") != "CLEAR" or discovery.get("unresolved") or len(offers) != 1:
        return blocked("CONTEXT_PROVIDER_NOT_UNIQUE_OR_UNATTESTED")
    # This allowlist is derived by the existing competent authority from
    # exact route and manifest pins; never populate it from the model.
    eligible = binding.get("eligible_provider_refs")
    offer = offers[0]
    exact = {k: offer.get(k) for k in ("capability_code", "version", "manifest_sha256")}
    if not isinstance(eligible, list) or eligible.count(exact) != 1:
        return blocked("CONTEXT_PROVIDER_ROUTE_AUTHORITY_REQUIRED")
    return {"status": "PROVIDER_DISCOVERED", "code": None, "provider": offer,
            "route": route, "effect_authority": False, "context_admitted": False}
