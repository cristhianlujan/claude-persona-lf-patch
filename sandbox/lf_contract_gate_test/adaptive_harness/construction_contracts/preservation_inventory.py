"""Operation-neutral preservation inventory checks (no Creator-specific data).

Every donor element carries a source anchor (repository object at an exact commit),
one evidenced disposition, a destination bound to the reconstructed candidate and
an explicit statement that no historical judgment is transferred.
"""
from __future__ import annotations

import hashlib
import json
import re
from typing import Callable

DISPOSITIONS = {"PRESERVED", "PRESERVED_EXACT_ARTIFACT", "PRESERVED_REPAIRED", "OPEN", "HISTORICAL_ONLY",
                "SUPERSEDED"}
JUDGMENT_KEYS = {"verdict", "pass", "status_pass", "judgment", "approved", "score"}
SHA40 = re.compile(r"^[0-9a-f]{40}$")
BLOB_LINK = re.compile(r"https://github\.com/[^/\s]+/[^/\s]+/(?:blob|tree)/([0-9a-f]{40})/([^)\s#?]+)")


def universe_from_links(text: str) -> set[tuple[str, str]]:
    """Donor universe derived from the donor's own document, independently of the inventory."""
    return {(c, p.rstrip("/")) for c, p in BLOB_LINK.findall(text)}


def _covers(source: dict, commit: str, path: str) -> bool:
    # An element covers a required source when it anchors that exact object or the
    # directory that directly contains it; a broad ancestor (e.g. a whole root) does not.
    if source.get("commit") != commit:
        return False
    anchor = str(source.get("path", "")).rstrip("/")
    return anchor == path or anchor == path.rsplit("/", 1)[0]


def inventory_sha256(elements: list[dict]) -> str:
    raw = json.dumps(elements, sort_keys=True, ensure_ascii=False, separators=(",", ":"))
    return hashlib.sha256(raw.encode()).hexdigest()


def validate(inventory: dict, object_id: Callable[[str, str], str | None], destinations: set[str],
             head_object_id: Callable[[str], str | None],
             required_sources: set[tuple[str, str]]) -> list[str]:
    """object_id(commit, path) -> git object id at that commit; head_object_id(path) -> id at HEAD.

    required_sources is the donor universe derived independently of the inventory (donor
    document links, donor change set); a recomputed digest cannot hide a removed element.
    """
    errors: list[str] = []
    elements = inventory.get("elements") or []
    if not required_sources:
        errors.append("UNIVERSE_EMPTY")
    for commit, path in sorted(required_sources):
        if not any(_covers(e.get("source") or {}, commit, path) for e in elements):
            errors.append(f"UNIVERSE_SOURCE_UNCOVERED:{commit[:12]}:{path}")
    if inventory.get("inventory_sha256") != inventory_sha256(elements):
        errors.append("INVENTORY_DIGEST_MISMATCH")
    seen = set()
    for e in elements:
        eid = e.get("id")
        if not eid or eid in seen:
            errors.append(f"ELEMENT_ID_INVALID:{eid}")
            continue
        seen.add(eid)
        if JUDGMENT_KEYS & set(e) or e.get("judgment_transferred") is not False:
            errors.append(f"JUDGMENT_TRANSFERRED:{eid}")
        src = e.get("source") or {}
        if not SHA40.match(str(src.get("commit", ""))) or not SHA40.match(str(src.get("object_id", ""))):
            errors.append(f"SOURCE_UNBOUND:{eid}")
        elif object_id(src["commit"], src.get("path", "")) != src["object_id"]:
            errors.append(f"SOURCE_ANCHOR_MISMATCH:{eid}")
        disp = e.get("disposition")
        if disp not in DISPOSITIONS:
            errors.append(f"DISPOSITION_INVALID:{eid}")
            continue
        if not e.get("evidence") or not e.get("reason"):
            errors.append(f"DISPOSITION_UNEVIDENCED:{eid}")
        if disp in ("PRESERVED", "PRESERVED_EXACT_ARTIFACT", "PRESERVED_REPAIRED"):
            dest = e.get("destination") or {}
            if not dest.get("steps") or not set(dest["steps"]) <= destinations:
                errors.append(f"DESTINATION_NOT_IN_CANDIDATE:{eid}")
        if disp == "PRESERVED_EXACT_ARTIFACT":
            path = (e.get("destination") or {}).get("path")
            if not path or head_object_id(path) != src.get("object_id"):
                errors.append(f"ARTIFACT_NOT_PRESERVED_EXACTLY:{eid}")
        if disp == "PRESERVED_REPAIRED":
            path = (e.get("destination") or {}).get("path")
            repair = e.get("repair") or {}
            current = head_object_id(path) if path else None
            if not current or current == src.get("object_id"):
                errors.append(f"REPAIR_NOT_MATERIALIZED:{eid}")
            if not repair.get("defect") or not repair.get("review_ref") or not repair.get("tests"):
                errors.append(f"REPAIR_UNEVIDENCED:{eid}")
        if disp == "HISTORICAL_ONLY" and e.get("category") not in ("HISTORICAL_RECEIPT", "SUPERSEDED_TRANSPORT"):
            errors.append(f"HISTORICAL_ONLY_HIDES_KNOWLEDGE:{eid}")
        if disp == "OPEN" and not e.get("next_stage"):
            errors.append(f"OPEN_WITHOUT_OWNER_STAGE:{eid}")
    return errors
