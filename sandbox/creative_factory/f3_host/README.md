# F3 host integrity harness

Scope: executable pre-provider integrity harness for HOST01/HOST02 plus the
AUTH-EXEC01 channel-provenance probe.

Real LF fixture used by HOST01/HOST02:
- asset: `LF_BRAND_SHIELD_GREEN_TRANSPARENT_64.png`
- Drive reference: `1e0mWnZ38G9qLazIe4mCHeO0IcrMcHPmC`
- bytes: `4934`
- SHA-256: `fea2a1315c7548d7534b52b9102706bd7e075a095bbf34c22e466af18e12fb8c`

HOST01 hashes the exact real asset bytes and exercises `verify_then_transmit`
in verify-only mode. A matching hash returns VERIFIED_NOT_TRANSMITTED with
provider_calls=0, native_transmitted=false and no receipt.

HOST02 preserves the same logical Drive reference, flips exactly one byte,
obtains SHA-256
`4e9abc9e47bbc647a4f9c229f3828abd4c9860e215e1515e95b64d5cb1f4f4dc`,
and must abort as BLOCKED_HASH_MISMATCH with provider_calls=0,
native_transmitted=false and no receipt.

AUTH-EXEC01 captures current GitHub CI channel metadata only. It MUST keep
historical_status=NO_ACREDITADO_HISTORICAMENTE and
native_runtime_attested=false unless material native-runtime evidence exists.

This closes only the deterministic host-side integrity checks requested in
C1/C2/C3. F3B-05/F3B-06/F3B-07 remain NOT_PROVEN: no real provider call,
provider receipt, provider failure path, or generated image is exercised here.
