#!/usr/bin/env python3
"""PR-time notice: will the Merge Train change this migration's version?

Advisory only. It always exits 0, writes nothing to the repository, needs no
credential and does not read the database. The Train keeps assigning and
checking the version with main and the live ledger; this only lets the author
pick a valid version before the last push, so CI is not repeated for a rename.
"""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import pathlib
import re
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "db_write_transport"))
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE))
from lf_migration_assign_version import FILENAME_RE, choose_version  # noqa: E402
from lf_migration_source_parity_ci_context import reconciliation_source_metadata  # noqa: E402

MIGRATION_RE = re.compile(r"supabase/migrations/(\d{14})_[^/]+\.sql")
GUIDE = "docs/harness/consumo/cambiar_la_base.md"


def suggest(path: str, *, main_max: str, now: str) -> str | None:
    """Return the path the Train would assign, or None if it would keep this one.

    The ledger is unknown here, so main is the only floor.
    """
    pure = pathlib.PurePosixPath(path)
    match = FILENAME_RE.fullmatch(pure.name)
    if match is None:
        return None  # The filename check owns this failure.
    version = choose_version(
        current_version=match["version"], main_max_version=main_max,
        ledger_max_version=main_max, utc_now_version=now,
    )
    return None if version == match["version"] else str(pure.with_name(f"{version}_{match['name']}.sql"))


def git(root: pathlib.Path, *args: str) -> str:
    return subprocess.run(
        ["git", *args], cwd=root, check=True, text=True, capture_output=True
    ).stdout


def notices(root: pathlib.Path, base: str, now: str) -> list[str]:
    # --no-renames: a renamed migration is a new file, as the Train sees it.
    added = git(root, "diff", "--name-only", "--no-renames", "--diff-filter=A",
                f"{base}...HEAD", "--", "supabase/migrations/").splitlines()
    added = [path for path in added if MIGRATION_RE.fullmatch(path)]
    if not added:
        return []
    listed = git(root, "ls-tree", "-r", "--name-only", base, "supabase/migrations/")
    main_max = max(m[1] for m in map(MIGRATION_RE.fullmatch, listed.splitlines()) if m)
    out = []
    for path in added:
        match = FILENAME_RE.fullmatch(pathlib.PurePosixPath(path).name)
        sql = git(root, "show", f"HEAD:{path}")
        # Reconciliation sources must keep the version already in the ledger.
        if match and reconciliation_source_metadata(sql, version=match["version"], name=match["name"]):
            continue
        target = suggest(path, main_max=main_max, now=now)
        if target:
            out.append(
                f"::warning file={path},title=El Train cambiará la versión de esta migración::"
                f"Si ya vas a subir otro commit, renómbrala a {target} y actualiza donde la cites. "
                "No subas un commit solo por esto ni la renombres si ya se aplicó. "
                f"No bloquea. Guía: {GUIDE}"
            )
    return out


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", default="origin/main")
    parser.add_argument("--repo-root", default=".")
    parser.add_argument("--utc-now")
    args = parser.parse_args()
    now = args.utc_now or datetime.now(timezone.utc).strftime("%Y%m%d%H%M%S")
    try:
        found = notices(pathlib.Path(args.repo_root), args.base, now)
    except Exception as exc:  # Advisory: never turn a PR red.
        print(f"NOTICE_MIGRATION_VERSION_UNAVAILABLE {type(exc).__name__}")
        return 0
    print("\n".join(found) if found else "NOTICE_MIGRATION_VERSION_NONE")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
