"""Candidate direct-file resolver for the existing evidence plane.

Only an admitted trusted runtime may bind the metadata/media readers and
supply the expected pin from authoritative material. This pure verifier does
not authenticate a caller, register trust, write Ledger rows or certify facts.
No archives, URLs supplied by callers, tokens, or file contents in its output.
"""
import hashlib
import re

PROVIDER = "GOVERNED_EXTERNAL"
METHOD = "GOOGLE_DRIVE_API_READBACK_PLUS_OFFLINE_HASH"
RESOLVER = "LF_GOVERNED_EXTERNAL_DRIVE_READBACK_CANDIDATE_V1"
MAX_BYTES = 32 * 1024 * 1024
FIELDS = ("id", "version", "headRevisionId", "mimeType", "size",
          "sha256Checksum", "trashed")
ID = re.compile(r"[A-Za-z0-9_-]{1,200}")
SHA = re.compile(r"[a-f0-9]{64}")
VERSION = re.compile(r"[1-9][0-9]{0,30}")
MIME = re.compile(r"[a-zA-Z0-9][a-zA-Z0-9.+-]*/[a-zA-Z0-9][a-zA-Z0-9.+-]*")


def verify_direct_file(pin, *, read_metadata, read_media):
    """Read metadata -> bounded raw bytes -> metadata, for one exact file pin.

    Trusted callbacks must use an authenticated Drive API, not request JSON.
    read_media(file_id, max_bytes) must enforce its bound while reading.
    A missing provider checksum or revision is unresolved, never downgraded.
    """
    if (not isinstance(pin, dict) or set(pin) != set(FIELDS)
            or not callable(read_metadata) or not callable(read_media)
            or any(not isinstance(pin.get(k), str) for k in FIELDS if k != "trashed")
            or not ID.fullmatch(pin["id"]) or not ID.fullmatch(pin["headRevisionId"])
            or not VERSION.fullmatch(pin["version"])
            or not SHA.fullmatch(pin["sha256Checksum"])
            or not MIME.fullmatch(pin["mimeType"])
            or pin["mimeType"].startswith("application/vnd.google-apps.")
            or pin["mimeType"] in ("application/zip", "application/x-zip-compressed")
            or not VERSION.fullmatch(pin["size"])
            or not 0 < int(pin["size"]) <= MAX_BYTES
            or pin["trashed"] is not False):
        raise ValueError("DIRECT_FILE_PIN_INVALID")

    # Freeze the expected pin and provider metadata before any subsequent read.
    expected = {k: pin[k] for k in FIELDS}
    def project(value):
        if not isinstance(value, dict) or any(k not in value for k in FIELDS):
            raise ValueError("DIRECT_FILE_METADATA_INCOMPLETE")
        return {k: value[k] for k in FIELDS}

    first = project(read_metadata(expected["id"]))
    if first != expected or first["trashed"] is not False:
        raise ValueError("DIRECT_FILE_METADATA_PIN_MISMATCH")
    raw = read_media(expected["id"], int(expected["size"]))
    if type(raw) is not bytes or len(raw) != int(expected["size"]):
        raise ValueError("DIRECT_FILE_SIZE_MISMATCH")
    digest = hashlib.sha256(raw).hexdigest()
    if digest != expected["sha256Checksum"]:
        raise ValueError("DIRECT_FILE_DIGEST_MISMATCH")
    second = project(read_metadata(expected["id"]))
    if second != first or second["trashed"] is not False:
        raise ValueError("DIRECT_FILE_REVISION_CHANGED")
    return {
        "schema": "LF_GOVERNED_EXTERNAL_DIRECT_FILE_READBACK_CANDIDATE_V1",
        "status": "DIRECT_BYTES_MATCH_CANDIDATE_ONLY",
        "provider": PROVIDER, "verification_method": METHOD, "resolver_id": RESOLVER,
        "provider_ref": "drive://files/" + expected["id"] + "/revisions/" + expected["headRevisionId"],
        "metadata_pin": expected, "subject_sha256": digest,
        "provider_readback_verified": False, "digest_recomputed": True,
        "ledger_anchor": False, "resolver_accredited": False,
        "effect_authority": False,
    }
