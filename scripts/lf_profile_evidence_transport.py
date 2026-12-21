"""Lossless, invocation-local transport for already admitted evidence.

No cross-request cache, authorization, inference or writes to source records.
Run as a script with a private native plan and a NEW private destination.
"""
import hashlib
import json
from pathlib import Path

TAG = "LF_PROFILE_EVIDENCE_D_V1"


def wire(value):
    return json.dumps(value, sort_keys=True, ensure_ascii=False,
                      allow_nan=False, separators=(",", ":")).encode()


def digest(value):
    return hashlib.sha256(wire(value)).hexdigest()


def expand(packet):
    """Reject damaged D before any consumer. Never synthesize a missing output."""
    if not isinstance(packet, dict) or packet.get("transport") != TAG:
        return packet
    try:
        body = packet["body"]
        key = packet["collection"]
        pool = packet["pool"]
        refs = packet["refs"]
        rows = body[key]
        if (key not in ("receipts", "operational_runs")
                or not isinstance(rows, list) or not isinstance(refs, list)
                or not isinstance(pool, dict) or len(rows) != len(refs)
                or set(pool) != set(refs)
                or any(digest(value) != ref for ref, value in pool.items())
                or any(not isinstance(row, dict) or "output" in row for row in rows)):
            raise ValueError
        # Separate mutable values even when two receipts reference identical bytes.
        result = {**body, key: [{**row, "output": json.loads(wire(pool[ref]))}
                               for row, ref in zip(rows, refs)]}
        if digest(result) != packet["original_sha256"]:
            raise ValueError
        return result
    except (KeyError, TypeError, ValueError) as exc:
        raise ValueError("Invalid D evidence. Regenerate from authorized originals.") from exc


def pack(source, key, measure=len):
    """Use a caller's token counter or byte cost for native file transport."""
    if key not in ("operational_runs", "receipts") or "transport" in source:
        return source
    rows = source.get(key)
    if not isinstance(rows, list) or len(rows) < 2:
        return source
    pool, refs, metadata = {}, [], []
    for row in rows:
        if not isinstance(row, dict) or not isinstance(row.get("output"), dict):
            return source
        ref = digest(row["output"])
        refs.append(ref)
        pool[ref] = row["output"]
        metadata.append({k: v for k, v in row.items() if k != "output"})
    if len(pool) == len(rows):
        return source
    candidate = {"transport": TAG, "body": {**source, key: metadata},
                 "collection": key, "refs": refs, "pool": pool,
                 "original_sha256": digest(source)}
    if measure(wire(candidate)) >= measure(wire(source)):
        return source
    return candidate if wire(expand(candidate)) == wire(source) else source


def native_context(admitted, descriptors, lesson, token_count):
    """Render the current authorized receipt set only, never load other runs."""
    if not descriptors or not lesson or not callable(token_count):
        return admitted
    source = {**admitted, "descriptors": descriptors, "ekb": lesson}
    candidate = pack(source, "receipts", token_count)
    if candidate is source or token_count(wire(candidate)) >= token_count(wire(admitted)):
        return admitted
    return candidate


if __name__ == "__main__":
    import argparse
    import os
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    original = json.loads(args.source.read_bytes())
    payload = wire(pack(original, "operational_runs"))
    with os.fdopen(os.open(args.destination, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb") as out:
        out.write(payload)
