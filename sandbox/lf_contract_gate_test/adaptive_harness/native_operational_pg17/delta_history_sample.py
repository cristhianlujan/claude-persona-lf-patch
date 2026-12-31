"""Read-only full-history comparison of the two constructors for #8600."""
import hashlib
import json
import runpy
import subprocess
import tempfile
import time
from pathlib import Path

BASE = "dc7009adabc36a10531006b9805bc3cb0ea99b46"
CANDIDATE = "7d4520d4f9fd3c4f4dc9c79cbe341e7911802831"
BUILDER = "sandbox/lf_contract_gate_test/transversal_assets/global_technical_inventory/build_external_baseline_delta_v1.py"
EXPECTED = {
    BASE: "a451d73bf0957c28d06847ede8cf246494b9f520c1521de79bdaaaa42c5408a4",
    CANDIDATE: "7d5dc73754a71eb6054de6b003717a1cf13fb7dd000e7115371c045caeba9642",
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
    if git(root, "rev-parse", "--is-shallow-repository").strip() != b"false":
        raise RuntimeError("DELTA_PROBE_SHALLOW")
    if any(x.startswith(b"?") for x in git(root, "rev-list", "--objects", "--missing=print", BASE).splitlines()):
        raise RuntimeError("DELTA_PROBE_OBJECT_MISSING")
    commits = int(git(root, "rev-list", "--count", BASE))
    paths = sample(root)
    counts = dict(NEW=len(paths), STALE=0, MISSING=0, UNKNOWN=0, CURRENT=0)
    report = {"observed_main_sha": BASE, "pass_unknown_currentness": True,
              "repository": {"observed_main_sha": BASE, "tree_truncated": False,
                             "records": paths, "counts": counts},
              "edge": {"records": [], "counts": dict(counts, NEW=0)}}
    raw = json.dumps(report, ensure_ascii=False, sort_keys=True).encode()
    if commits != 19791 or hashlib.sha256(raw).hexdigest() != "5afaa556e8e22039688e1a0539fb6e114b580f3aecd71113934e7ebab9fc6702":
        raise RuntimeError("DELTA_PROBE_SAMPLE_MISMATCH")
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        checkout = work / "checkout"
        checkout.mkdir()
        git(checkout, "init", "-q")
        objects = Path(git(root, "rev-parse", "--absolute-git-dir").decode().strip()) / "objects"
        (checkout / ".git/objects/info/alternates").write_bytes((objects.as_posix()+"\n").encode())
        git(checkout, "update-ref", "HEAD", BASE)
        git(checkout, "-c", "core.autocrlf=false", "checkout", "-q", "HEAD", "--",
            *[p["path"] for p in paths])
        source = work / "report.json"
        source.write_bytes(raw)
        times = {}
        outputs = []
        fallback = []
        for revision, name in ((BASE, "original"), (CANDIDATE, "candidate")):
            code = git(root, "show", revision+":"+BUILDER)
            if hashlib.sha256(code).hexdigest() != EXPECTED[revision]:
                raise RuntimeError("DELTA_PROBE_SOURCE_MISMATCH")
            script = work / (name + ".py")
            script.write_bytes(code)
            module = runpy.run_path(str(script))
            phase = {}
            def clocked(fn, key):
                def timed(*args, **kwargs):
                    start = time.perf_counter()
                    value = fn(*args, **kwargs)
                    phase[key] = phase.get(key, 0) + time.perf_counter()-start
                    return value
                return timed
            build = module["build_delta"]
            namespace = build.__globals__
            for key in ("_last_commits_one_pass", "_exact_checkout_bytes", "_git_blob_sha1", "_sha256_bytes"):
                namespace[key] = clocked(namespace[key], key)
            if name == "candidate":
                original_pass = namespace["_history_pass"]
                def observed_pass(*args, **kwargs):
                    fallback.append({"paths":len(args[1]),"first_parent":kwargs.get("first_parent",False)})
                    return original_pass(*args, **kwargs)
                namespace["_history_pass"] = observed_pass
            start = time.perf_counter()
            result = build(source, checkout, BASE)
            phase["build"] = time.perf_counter()-start
            start = time.perf_counter()
            payload = (json.dumps(result, sort_keys=True, ensure_ascii=False, indent=2)+"\n").encode()
            phase["serialize"] = time.perf_counter()-start
            outputs.append(payload)
            times[name] = {key: round(value*1000, 3) for key, value in phase.items()}
            print("LF_DELTA_SAMPLE_PHASES="+json.dumps({name:times[name]},sort_keys=True), flush=True)
        if outputs[0] != outputs[1]:
            raise RuntimeError("DELTA_PROBE_OUTPUT_MISMATCH")
        return {"base":BASE,"candidate":CANDIDATE,"commits":commits,"shallow":False,
                "workload":"450 tracked regular files by SHA-256 path order",
                "paths":len(paths),"report_sha256":hashlib.sha256(raw).hexdigest(),
                "bytes":len(outputs[0]),"delta_sha256":hashlib.sha256(outputs[0]).hexdigest(),
                "fallback":fallback,"phase_ms":times,"effect_authority":False}
