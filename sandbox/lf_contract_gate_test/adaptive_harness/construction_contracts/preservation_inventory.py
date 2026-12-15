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

DISPOSITIONS = {"PRESERVED", "PRESERVED_EXACT_ARTIFACT", "OPEN", "HISTORICAL_ONLY", "SUPERSEDED"}
JUDGMENT_KEYS = {"verdict", "pass", "status_pass", "judgment", "approved", "score"}
SHA40 = re.compile(r"^[0-9a-f]{40}$")


def inventory_sha256(elements: list[dict]) -> str:
    raw = json.dumps(elements, sort_keys=True, ensure_ascii=False, separators=(",", ":"))
    return hashlib.sha256(raw.encode()).hexdigest()


def validate(inventory: dict, object_id: Callable[[str, str], str | None], destinations: set[str],
             head_object_id: Callable[[str], str | None]) -> list[str]:
    """object_id(commit, path) -> git object id at that commit; head_object_id(path) -> id at HEAD."""
    errors: list[str] = []
    elements = inventory.get("elements") or []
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
        if disp in ("PRESERVED", "PRESERVED_EXACT_ARTIFACT"):
            dest = e.get("destination") or {}
            if not dest.get("steps") or not set(dest["steps"]) <= destinations:
                errors.append(f"DESTINATION_NOT_IN_CANDIDATE:{eid}")
        if disp == "PRESERVED_EXACT_ARTIFACT":
            path = (e.get("destination") or {}).get("path")
            if not path or head_object_id(path) != src.get("object_id"):
                errors.append(f"ARTIFACT_NOT_PRESERVED_EXACTLY:{eid}")
        if disp == "HISTORICAL_ONLY" and e.get("category") not in ("HISTORICAL_RECEIPT", "SUPERSEDED_TRANSPORT"):
            errors.append(f"HISTORICAL_ONLY_HIDES_KNOWLEDGE:{eid}")
        if disp == "OPEN" and not e.get("next_stage"):
            errors.append(f"OPEN_WITHOUT_OWNER_STAGE:{eid}")
    return errors
