"""Read-only full-history comparison of the two constructors for #8600."""
import hashlib
import json
import runpy
import subprocess
import tempfile
import time
from pathlib import Path

BASE = "dc7009adabc36a10531006b9805bc3cb0ea99b46"
CANDIDATE = "67bcf06f1e7030aee7d478a981aef632e30c73a6"
BUILDER = "sandbox/lf_contract_gate_test/transversal_assets/global_technical_inventory/build_external_baseline_delta_v1.py"
EXPECTED = {
    BASE: "a451d73bf0957c28d06847ede8cf246494b9f520c1521de79bdaaaa42c5408a4",
    CANDIDATE: "1999a1962814a214b92952c3b22472de3c6891e597e31e00f01ef50afa0c12fb",
}


def git(root, *args):
    return subprocess.check_output(["git", "--no-lazy-fetch", "-C", str(root), *args])


def sample(root):
    records = []
    for line in git(root, "ls-tree", "-r", "-z", BASE).split(b"\0"):
        if not line:
            continue
        header, name = line.split(b"\t", 1)
        mode, kind, blob = header.split()
        if kind != b"blob" or mode not in (b"100644", b"100755") or not name.isascii():
            continue
        path = name.decode()
        if any(t in path for t in ("*", "?", "[", "\n", "\r")):
            continue
        records.append({"state": "NEW", "path": path, "observed_git_blob": blob.decode()})
    records.sort(key=lambda row: hashlib.sha256(row["path"].encode()).digest())
    if len(records) < 450:
        raise RuntimeError("DELTA_PROBE_SCOPE_INCOMPLETE")
    return records[:450]


def measure(root):
    if git(root, "rev-parse", "--is-shallow-repository").strip()!=b"false":
        raise RuntimeError("DELTA_PROBE_SHALLOW")
    if any(x.startswith(b"?") for x in git(root,"rev-list","--objects","--missing=print",BASE).splitlines()):
        raise RuntimeError("DELTA_PROBE_OBJECT_MISSING")
    if int(git(root,"rev-list","--count",BASE))!=19791:
        raise RuntimeError("DELTA_PROBE_HISTORY_MISMATCH")
    paths=sample(root)
    counts=dict(NEW=len(paths),STALE=0,MISSING=0,UNKNOWN=0,CURRENT=0)
    report={"observed_main_sha":BASE,"pass_unknown_currentness":True,
            "repository":{"observed_main_sha":BASE,"tree_truncated":False,"records":paths,"counts":counts},
            "edge":{"records":[],"counts":dict(counts,NEW=0)}}
    report_digest=hashlib.sha256(json.dumps(report,ensure_ascii=False,sort_keys=True).encode()).hexdigest()
    if report_digest!="5afaa556e8e22039688e1a0539fb6e114b580f3aecd71113934e7ebab9fc6702":
        raise RuntimeError("DELTA_PROBE_REPORT_MISMATCH")
    for rev in EXPECTED:
        if hashlib.sha256(git(root,"show",rev+":"+BUILDER)).hexdigest()!=EXPECTED[rev]:
            raise RuntimeError("DELTA_PROBE_SOURCE_MISMATCH")

    wanted=[row["path"] for row in paths]
    variants=(("path_names",["--name-only"],wanted),
              ("path_commits",["--no-patch"],wanted),
              ("all_names",["--name-only"],[]),
              ("all_commits",["--no-patch"],[]))
    profiles={}
    orders={}
    for label,flags,selection in variants:
        start=time.perf_counter()
        raw=git(root,"log","--format=@@%H",*flags,"--no-renames",BASE,"--",*selection)
        elapsed=(time.perf_counter()-start)*1000
        commits=[x[2:] for x in raw.splitlines() if x.startswith(b"@@")]
        profiles[label]={"ms":round(elapsed,3),"commits":len(commits),"bytes":len(raw),
                         "commit_order_sha256":hashlib.sha256(b"\n".join(commits)).hexdigest()}
        orders[label]=commits
    if orders["path_names"]!=orders["path_commits"] or orders["all_names"]!=orders["all_commits"]:
        raise RuntimeError("DELTA_PROBE_DIFFERENT_HISTORY")
    return {"base":BASE,"candidate":CANDIDATE,"paths":len(paths),"report_sha256":report_digest,
            "profiles":profiles,"effect_authority":False}
