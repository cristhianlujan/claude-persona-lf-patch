"""Synthetic source-bound regression: discovery only, never live admission."""
import copy
import unittest

from context_provider_candidate import resolve_channel_context_provider
from test_interface_catalog_v1 import provider, NEED, CTX


class ContextProviderTests(unittest.TestCase):
    def fixture(self, business="BUSINESS_A", target="BRAND"):
        handoff = {"business": business, "channel": "PRODUCTO",
                   "operation_code": "LF_DOCUMENT_BUILD", "scope": {"target_type": target},
                   "effect_authority": False}
        row = provider("PROVIDER_A")
        binding = {"execution_id": CTX["execution_id"],
                   "route": {"business": business, "channel": "PRODUCTO",
                             "operation_code": handoff["operation_code"], "target_type": target},
                   "requirement": copy.deepcopy(NEED), "mode": "CURRENT",
                   "eligible_provider_refs": [{k: row[k] for k in
                       ("capability_code", "version", "manifest_sha256")}]}
        source = {"schema_version": "LF_CAPABILITY_INTERFACE_SOURCE_V1",
                  "state": "PRESENT", "context": copy.deepcopy(CTX),
                  "records": [row], "historical_references": []}
        return handoff, binding, source

    def resolve(self, handoff, binding, source, execution_id=CTX["execution_id"]):
        result = resolve_channel_context_provider(execution_id, handoff, binding, source)
        self.assertIs(result["effect_authority"], False)
        self.assertIs(result["context_admitted"], False)
        return result

    def test_new_business_and_scope_use_same_consumer(self):
        for business, target in (("LF", "SCREEN"), ("SALY", "PEDIDO_GRAFICO"),
                                 ("SALY", "BRAND"), ("FUTURE_BUSINESS", "OTHER_SCOPE")):
            self.assertEqual(self.resolve(*self.fixture(business, target))["status"],
                             "PROVIDER_DISCOVERED")

    def test_no_cross_business_fallback(self):
        h, b, s = self.fixture()
        h["business"] = "BUSINESS_B"
        self.assertEqual(self.resolve(h, b, s)["code"], "CONTEXT_ROUTE_BINDING_MISMATCH")

    def test_no_scope_or_channel_fallback(self):
        h, b, s = self.fixture()
        h["scope"]["target_type"] = "OTHER"
        self.assertEqual(self.resolve(h, b, s)["code"], "CONTEXT_ROUTE_BINDING_MISMATCH")
        h, b, s = self.fixture()
        h["channel"] = "OTHER"
        self.assertEqual(self.resolve(h, b, s)["code"], "CONTEXT_ROUTE_BINDING_MISMATCH")

    def test_missing_binding(self):
        h, b, s = self.fixture()
        self.assertEqual(self.resolve(h, None, s)["code"], "CONTEXT_ROUTE_BINDING_REQUIRED")

    def test_foreign_execution(self):
        h, b, s = self.fixture()
        self.assertEqual(self.resolve(h, b, s, "OTHER")["code"], "CONTEXT_ROUTE_BINDING_MISMATCH")
        s["context"]["execution_id"] = "OTHER"
        self.assertEqual(self.resolve(h, b, s)["status"], "BLOCKED")

    def test_wrong_operation_scope(self):
        h, b, s = self.fixture()
        s["context"]["consumer_scope"] = "OPERATION/OTHER"
        self.assertEqual(self.resolve(h, b, s)["code"], "CONTEXT_PROVIDER_SCOPE_MISMATCH")

    def test_ambiguous_providers(self):
        h, b, s = self.fixture()
        s["records"].append(provider("PROVIDER_B"))
        self.assertEqual(self.resolve(h, b, s)["code"], "CONTEXT_PROVIDER_NOT_UNIQUE_OR_UNATTESTED")

    def test_stale_readback(self):
        h, b, s = self.fixture()
        s["records"][0]["readback"]["revision"]["manifest_sha256"] = "c" * 64
        self.assertEqual(self.resolve(h, b, s)["status"], "BLOCKED")

    def test_discovery_does_not_grant_route_authority(self):
        h, b, s = self.fixture()
        b["eligible_provider_refs"] = []
        self.assertEqual(self.resolve(h, b, s)["code"], "CONTEXT_PROVIDER_ROUTE_AUTHORITY_REQUIRED")

    def test_effect_not_allowed(self):
        h, b, s = self.fixture()
        h["effect_authority"] = True
        self.assertEqual(self.resolve(h, b, s)["code"], "CONTEXT_EFFECT_OUTSIDE_SCOPE")


if __name__ == "__main__":
    unittest.main()
