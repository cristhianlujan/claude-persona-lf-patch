"""Focused candidate tests using synthetic authoritative adapter records.
They do not certify OIDC, live readback, registry promotion, or effects.
"""
import copy
import unittest

from interface_catalog_v1 import discover_interface

DIGEST = "a" * 64
CONTRACT = "b" * 64
NEED = {"interface_code": "DOCUMENT_BUILD", "contract_sha256": CONTRACT}
CTX = {"mode": "CURRENT", "execution_id": "E1", "consumer_scope": "OPERATION/LF_DOCUMENT_BUILD"}


def provider(code, scope="OPERATION/LF_DOCUMENT_BUILD", version="1.0.0", mode="CURRENT"):
    return {
        "capability_code": code, "version": version, "manifest_sha256": DIGEST,
        "release_state": "RELEASED", "mode": mode, "execution_id": "E1",
        "manifest": {"capability_code": code, "version": version, "compatibility": {
            "provided_interfaces": [{"interface_code": NEED["interface_code"],
                "contract_sha256": CONTRACT, "consumer_scopes": [scope]}]}},
        "readback": {
            "key": {"type": "CAPABILITY", "code": code},
            "identity": {"state": "PRESENT"},
            "revision": {"state": "KNOWN", "kind": "CAPABILITY_VERSION",
                "version": version, "manifest_sha256": DIGEST},
            "activation": {"state": "ACTIVE" if mode == "CURRENT" else "PINNED",
                "source": "lf_capability_current" if mode == "CURRENT" else "lf_capability_binding"},
        },
    }


class Discovery(unittest.TestCase):
    def resolve(self, records, ctx=CTX):
        out = discover_interface(NEED, ctx, records)
        self.assertIs(out["effect_authority"], False)
        return out

    def test_new_provider_no_consumer_change(self):
        old = provider("PROVIDER_A")
        self.assertEqual(self.resolve([old])["state"], "CLEAR")
        out = self.resolve([old, provider("PROVIDER_B")])
        self.assertEqual(out["state"], "MULTI")
        self.assertEqual([x["capability_code"] for x in out["candidates"]],
                         ["PROVIDER_A", "PROVIDER_B"])

    def test_cross_scope(self):
        self.assertEqual(self.resolve([provider("OTHER", "OPERATION/SALY_DOCUMENT_BUILD")])["candidates"], [])
        self.assertEqual(self.resolve([provider("OTHER", "OPERATION/SALY_DOCUMENT_BUILD")],
            {**CTX, "consumer_scope": "OPERATION/SALY_DOCUMENT_BUILD"})["state"], "CLEAR")

    def test_release_is_not_activation(self):
        row = provider("C")
        row["readback"]["activation"] = {"state": "UNDETERMINED"}
        self.assertEqual(self.resolve([row])["state"], "UNDETERMINED")

    def test_hash_mismatch(self):
        row = provider("C")
        row["readback"]["revision"]["manifest_sha256"] = "c" * 64
        self.assertEqual(self.resolve([row])["candidates"], [])

    def test_contract_mismatch(self):
        row = provider("C")
        row["manifest"]["compatibility"]["provided_interfaces"][0]["contract_sha256"] = "c" * 64
        self.assertEqual(self.resolve([row])["state"], "NO_SIGNAL")

    def test_missing_metadata_not_a_match(self):
        row = provider("C")
        del row["manifest"]["compatibility"]
        self.assertEqual(self.resolve([row])["state"], "UNDETERMINED")

    def test_pinned_historical(self):
        row = provider("C", version="0.9.0", mode="PINNED")
        ctx = {**CTX, "mode": "PINNED"}
        self.assertEqual(self.resolve([row], ctx)["candidates"][0]["version"], "0.9.0")
        self.assertEqual(self.resolve([row])["candidates"], [])
        row["execution_id"] = "OTHER"
        self.assertEqual(self.resolve([row], ctx)["candidates"], [])

    def test_retired_pin_historical_only(self):
        row = provider("C", version="0.9.0", mode="PINNED")
        row["release_state"] = "RETIRED"
        out = self.resolve([row], {**CTX, "mode": "PINNED"})
        self.assertEqual(out["state"], "HISTORICAL_ONLY")
        self.assertEqual(out["candidates"], [])
        self.assertIs(out["historical_refs"][0]["historical_only"], True)
        self.assertEqual(self.resolve([row])["historical_refs"], [])

    def test_unscoped_operation_rejected(self):
        self.assertEqual(self.resolve([provider("C")], {**CTX, "consumer_scope": "LF"})["state"], "UNDETERMINED")

    def test_duplicate_identity_refused(self):
        row = provider("C")
        self.assertEqual(self.resolve([row, copy.deepcopy(row)])["state"], "UNDETERMINED")

    def test_candidate_not_discovered(self):
        row = provider("C")
        row["release_state"] = "CANDIDATE"
        self.assertEqual(self.resolve([row])["candidates"], [])

    def test_wildcard_scope_not_authority(self):
        self.assertEqual(self.resolve([provider("C", "*")])["candidates"], [])


class OidcInterfaceReceiptTest(unittest.TestCase):
    def test_evaluation_material_projection(self):
        from interface_catalog_v1 import discover_from_readback

        need = {**NEED, "interface_code": "EVALUATION_CRITERIA_MATERIAL_V1"}
        row = provider("CAP_READ")
        row["manifest"]["compatibility"]["provided_interfaces"][0].update(need)
        envelope = {"schema_version": "LF_CAPABILITY_INTERFACE_SOURCE_V1", "state": "PRESENT",
                    "context": CTX, "records": [row], "historical_references": []}

        def consume():
            return discover_from_readback(need, envelope, "CURRENT", CTX["execution_id"])

        self.assertEqual(consume()["state"], "UNDETERMINED")
        row["evaluation_material"] = {**need, "schema_version": "LF_EVALUATION_CRITERIA_MATERIAL_V1",
            "criteria": [{"criterion_ref": "C1"}], "material_sha256": DIGEST}
        result = consume()
        self.assertEqual(result["material"][0]["offer"], result["candidates"][0])
        self.assertEqual(result["material"][0]["criteria"], [{"criterion_ref": "C1"}])
        self.assertIs(result["effect_authority"], False)
        row["evaluation_material"]["contract_sha256"] = "f" * 64
        self.assertEqual(consume()["unresolved"], [{"reason": "EVALUATION_MATERIAL_UNATTESTED"}])

    def test_authenticated_source_envelope(self):
        import os
        import runpy
        from pathlib import Path
        from unittest.mock import patch

        repo = Path(__file__).resolve().parents[4]
        with patch.dict(os.environ, {"LF_PROFILE_EDGE_URL": "https://fixture.invalid"}):
            consume = runpy.run_path(str(repo / "scripts" / "lf_profile_native_resume.py"))["resolve_readback_interface"]

        row = provider("CAP_READ")
        readback = {"authority_execution_id": CTX["execution_id"], "query": {"mode": "CURRENT"},
                    "modular_context": {"interface": NEED}}
        envelope = {"schema_version": "LF_CAPABILITY_INTERFACE_SOURCE_V1", "state": "PRESENT",
                    "context": CTX, "records": [row], "historical_references": []}

        def resolve(source):
            return consume(readback, {"modular_context": {"discovery": source}})

        current = resolve(envelope)
        self.assertEqual(current["state"], "CLEAR")
        self.assertEqual(current["candidates"][0]["capability_code"], "CAP_READ")
        self.assertEqual(current["candidates"][0]["execution_id"], CTX["execution_id"])
        self.assertIs(current["effect_authority"], False)

        missing = resolve({**envelope, "state": "UNDETERMINED", "records": [],
                           "code": "INTERFACE_EVIDENCE_MISSING"})
        self.assertEqual(missing["state"], "UNDETERMINED")
        self.assertEqual(missing["unresolved"], [{"reason": "INTERFACE_EVIDENCE_MISSING"}])
        self.assertEqual(resolve({**envelope, "context": {**CTX, "execution_id": "OTHER"}})["candidates"], [])

        readback["query"]["mode"] = "PINNED"
        historic = resolve({**envelope, "state": "HISTORICAL_ONLY", "records": [],
                            "context": {**CTX, "mode": "PINNED"},
                            "historical_references": [{"capability_code": "CAP_READ", "version": row["version"],
                                                       "manifest_sha256": row["manifest_sha256"], "release_state": "RETIRED"}]})
        self.assertEqual(historic["state"], "HISTORICAL_ONLY")
        self.assertEqual(historic["candidates"], [])
        self.assertIs(historic["historical_refs"][0]["historical_only"], True)
        self.assertIs(historic["effect_authority"], False)



    def test_reference_without_offer(self):
        from interface_catalog_v1 import discover_from_readback
        ref = dict(capability_code="TEST", version="1", owner_scope="OWNER",
                   manifest_sha256="a"*64, consumer_scope=CTX["consumer_scope"], effect_authority=False)
        source = dict(schema_version="LF_CAPABILITY_INTERFACE_SOURCE_V1", context=CTX,
                      state="UNDETERMINED", code="INTERFACE_EVIDENCE_MISSING",
                      records=[], historical_references=[])

        def consume(refs, request=NEED):
            info = dict(request=request, references=refs, effect_authority=False)
            out = discover_from_readback(NEED, dict(source, discovery_context=info),
                                         "CURRENT", CTX["execution_id"])
            self.assertEqual(out["candidates"], [])
            self.assertEqual(out["state"], "UNDETERMINED")
            self.assertIs(out["effect_authority"], False)
            return out.get("discovery_guidance")

        valid = consume([dict(ref, private_data="never export")])
        self.assertNotIn("private_data", valid["references"][0])
        self.assertEqual(valid["next_action"], "VERIFY_DECLARED_INTERFACE_AND_SCOPE")
        self.assertEqual(consume([])["next_action"], "VERIFY_OPERATION_SOURCE")
        self.assertIsNone(consume([ref], dict(NEED, contract_sha256="c"*64)))
        for bad in ([dict(ref, consumer_scope="OPERATION/OTHER")], [dict(ref, effect_authority=True)],
                    [dict(ref, manifest_sha256="invalid")], [ref, ref], [ref]*21, None):
            with self.subTest(bad=bad):
                self.assertIsNone(consume(bad))


if __name__ == "__main__":
    unittest.main()
