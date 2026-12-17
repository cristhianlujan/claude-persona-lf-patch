"""RFC 8785 (JCS) canonical JSON, twin of private.lf_canonical_json_jcs_v1.

Both implementations run the shared vectors in lf_jcs_vectors_v1.json.
Numbers are IEEE-754 doubles serialized as ECMAScript Number.prototype.toString;
object keys are ordered by UTF-16 code units; strings use the minimal JSON escape.
Existing LF hash functions (v7, v09, hashutil.py) are not changed by this module.
"""
from __future__ import annotations

import hashlib
import json
import math
from typing import Any


class JcsError(ValueError):
    """Input cannot be represented in RFC 8785."""


def _shortest_digits(x: float) -> tuple[str, int]:
    """Return (digits, n) with x == 0.digits * 10**n, digits without leading/trailing zeros."""
    r = repr(x)  # shortest round-trip representation (Python >= 3.1)
    mant, _, exp = r.partition("e")
    exp_i = int(exp) if exp else 0
    ip, _, fp = mant.partition(".")
    digits = ip + fp
    point = len(ip) + exp_i
    stripped = digits.lstrip("0")
    point -= len(digits) - len(stripped)
    stripped = stripped.rstrip("0")
    return stripped, point


def format_number(x: float) -> str:
    if isinstance(x, bool):
        raise JcsError("boolean is not a number")
    try:
        x = float(x)
    except OverflowError as exc:  # int beyond double range
        raise JcsError("number out of double range") from exc
    if math.isnan(x) or math.isinf(x):
        raise JcsError("non-finite number")
    if x == 0:
        return "0"
    if x < 0:
        return "-" + format_number(-x)
    s, n = _shortest_digits(x)
    k = len(s)
    if k <= n <= 21:
        return s + "0" * (n - k)
    if 0 < n <= 21:
        return s[:n] + "." + s[n:]
    if -6 < n <= 0:
        return "0." + "0" * (-n) + s
    e = n - 1
    sign = "+" if e >= 0 else "-"
    mant = s[0] + ("." + s[1:] if k > 1 else "")
    return f"{mant}e{sign}{abs(e)}"


def _string(s: str) -> str:
    out = ['"']
    for ch in s:
        o = ord(ch)
        if ch == '"':
            out.append('\\"')
        elif ch == "\\":
            out.append("\\\\")
        elif ch == "\b":
            out.append("\\b")
        elif ch == "\f":
            out.append("\\f")
        elif ch == "\n":
            out.append("\\n")
        elif ch == "\r":
            out.append("\\r")
        elif ch == "\t":
            out.append("\\t")
        elif o < 0x20:
            out.append(f"\\u{o:04x}")
        elif 0xD800 <= o <= 0xDFFF:
            raise JcsError("lone surrogate")
        else:
            out.append(ch)
    out.append('"')
    return "".join(out)


def canonicalize(v: Any) -> str:
    if v is None:
        return "null"
    if v is True:
        return "true"
    if v is False:
        return "false"
    if isinstance(v, (int, float)):
        return format_number(v)
    if isinstance(v, str):
        return _string(v)
    if isinstance(v, list):
        return "[" + ",".join(canonicalize(x) for x in v) + "]"
    if isinstance(v, dict):
        if any(not isinstance(k, str) for k in v):
            raise JcsError("object key is not a string")
        if any(any(0xD800 <= ord(ch) <= 0xDFFF for ch in k) for k in v):
            raise JcsError("lone surrogate in object key")
        keys = sorted(v.keys(), key=lambda k: k.encode("utf-16-be"))
        return "{" + ",".join(_string(k) + ":" + canonicalize(v[k]) for k in keys) + "}"
    raise JcsError(f"unsupported type {type(v).__name__}")


def _reject_constant(name: str) -> Any:
    raise JcsError(f"non-finite literal {name}")


def loads(text: str) -> Any:
    """Parse JSON text keeping numbers as doubles (JCS data model); duplicate keys are rejected."""

    def _pairs(pairs: list[tuple[str, Any]]) -> dict:
        seen: dict = {}
        for k, val in pairs:
            if k in seen:
                raise JcsError(f"duplicate key {k!r}")
            seen[k] = val
        return seen

    return json.loads(text, object_pairs_hook=_pairs, parse_constant=_reject_constant)


def sha256_hex(v: Any) -> str:
    return hashlib.sha256(canonicalize(v).encode("utf-8")).hexdigest()
