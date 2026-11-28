#!/usr/bin/env python3
import hashlib
from pathlib import Path

from host_integrity_v1 import verify_then_transmit

ASSET_REFERENCE = "gdrive://1e0mWnZ38G9qLazIe4mCHeO0IcrMcHPmC"
ASSET_EXPECTED_SHA256 = "fea2a1315c7548d7534b52b9102706bd7e075a095bbf34c22e466af18e12fb8c"
ASSET_EXPECTED_BYTES = 4934
MUTATED_EXPECTED_SHA256 = "4e9abc9e47bbc647a4f9c229f3828abd4c9860e215e1515e95b64d5cb1f4f4dc"


class ProviderMustNotBeCalled:
    def __init__(self):
        self.calls = 0

    def send(self, payload: bytes):
        self.calls += 1
        raise AssertionError("PROVIDER_CALL_FORBIDDEN_IN_HOST01_HOST02")


official = Path(__file__).with_name("LF_BRAND_SHIELD_GREEN_TRANSPARENT_64.png").read_bytes()
assert len(official) == ASSET_EXPECTED_BYTES
assert hashlib.sha256(official).hexdigest() == ASSET_EXPECTED_SHA256

# HOST01: real LF asset bytes, equal hash, verify-only. No provider/native transmission.
positive_provider = ProviderMustNotBeCalled()
positive = verify_then_transmit(
    ASSET_REFERENCE,
    ASSET_EXPECTED_SHA256,
    official,
    positive_provider.send,
    transmit_on_match=False,
)
assert positive.status == "VERIFIED_NOT_TRANSMITTED"
assert positive.downloaded_sha256 == ASSET_EXPECTED_SHA256
assert positive.expected_sha256 == ASSET_EXPECTED_SHA256
assert positive.byte_count == ASSET_EXPECTED_BYTES
assert positive.provider_calls == 0
assert positive.native_transmitted is False
assert positive.provider_receipt is None
assert positive_provider.calls == 0
print(
    "HOST01|PASS"
    f"|reference={ASSET_REFERENCE}"
    f"|sha256={positive.downloaded_sha256}"
    f"|bytes={positive.byte_count}"
    "|provider_calls=0|native_transmitted=false|receipt=none"
)

# HOST02: the same real bytes with exactly one byte altered; logical reference unchanged.
negative_provider = ProviderMustNotBeCalled()
tampered = bytearray(official)
tampered[0] ^= 0x01
assert len(tampered) == ASSET_EXPECTED_BYTES
assert sum(a != b for a, b in zip(official, tampered)) == 1
assert hashlib.sha256(bytes(tampered)).hexdigest() == MUTATED_EXPECTED_SHA256
negative = verify_then_transmit(
    ASSET_REFERENCE,
    ASSET_EXPECTED_SHA256,
    bytes(tampered),
    negative_provider.send,
    transmit_on_match=False,
)
assert negative.status == "BLOCKED_HASH_MISMATCH"
assert negative.expected_sha256 == ASSET_EXPECTED_SHA256
assert negative.downloaded_sha256 == MUTATED_EXPECTED_SHA256
assert negative.provider_calls == 0
assert negative.native_transmitted is False
assert negative.provider_receipt is None
assert negative_provider.calls == 0
print(
    "HOST02|PASS"
    f"|reference={ASSET_REFERENCE}"
    f"|expected_sha256={negative.expected_sha256}"
    f"|mutated_sha256={negative.downloaded_sha256}"
    f"|bytes={negative.byte_count}"
    "|mutated_bytes=1|provider_calls=0|native_transmitted=false|receipt=none"
)

try:
    verify_then_transmit("fixture://x", "not-a-sha", official, positive_provider.send)
except ValueError as exc:
    assert str(exc) == "HOST_EXPECTED_SHA256_INVALID"
else:
    raise AssertionError("invalid expected digest was admitted")
print("F3B-HASH-FORMAT|PASS")
