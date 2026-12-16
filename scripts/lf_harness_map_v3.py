#!/usr/bin/env python3
"""Read-only classification of open Harness PRs. Never changes GitHub state."""
import argparse
import json
import os
import re
import sys
from urllib.request import Request, urlopen

START = "<!-- harness-map:start -->"
END = "<!-- harness-map:end -->"
FIELDS = {"schema_version", "primary_block", "blocks", "tramo", "decision",
          "modules", "absorbed_by", "depends_on", "blocked_by"}
BLOCKS = set("ABCDEFGHIJKLMNO")
TRAMOS = {f"T{i:02}" for i in range(1, 7)}
DECISIONS = {"integra", "absorbe", "espera"}
MERGE_LABELS = {"ready-to-merge"}
PR_REF = re.compile(r"PR#([1-9][0-9]*)\Z")
MODULE = re.compile(r"D[0-9]{2}\Z")
LINE = re.compile(r"linea:L[0-9]{2}\Z")
IMPROVEMENT = re.compile(r"mejora:[1-9][0-9]*\Z")

def no_duplicate_keys(pairs):
    result = {}
    for k, v in pairs:
        if k in result:
            raise ValueError("duplicate JSON key: " + k)
        result[k] = v
    return result

def string_list(value):
    return (isinstance(value, list) and all(isinstance(v, str) and v for v in value)
            and len(value) == len(set(value)))

def parse(body):
    body = body or ""
    if START not in body and END not in body:
        return None
    if body.count(START) != 1 or body.count(END) != 1:
        raise ValueError("expected one map block")
    _, tail = body.split(START, 1)
    if END not in tail:
        raise ValueError("reversed map markers")
    raw, trailing = tail.split(END, 1)
    if trailing.strip():
        raise ValueError("map must be final block")
    data = json.loads(raw, object_pairs_hook=no_duplicate_keys)
    if not isinstance(data, dict) or set(data) != FIELDS or type(data["schema_version"]) is not int or data["schema_version"] != 3:
        raise ValueError("invalid schema V3")
    blocks = data["blocks"]
    if not string_list(blocks) or not blocks or not set(blocks) <= BLOCKS or data["primary_block"] != blocks[0]:
        raise ValueError("invalid block ordering")
    if data["tramo"] not in TRAMOS or data["decision"] not in DECISIONS:
        raise ValueError("invalid tramo or decision")
    for name in ("modules", "depends_on", "blocked_by"):
        if not string_list(data[name]):
            raise ValueError("invalid " + name)
    if any(not MODULE.fullmatch(x) for x in data["modules"]):
        raise ValueError("invalid module")
    if any(not (PR_REF.fullmatch(x) or MODULE.fullmatch(x) or IMPROVEMENT.fullmatch(x) or LINE.fullmatch(x)) for x in data["depends_on"]):
        raise ValueError("invalid dependency")
    target = data["absorbed_by"]
    if data["decision"] == "absorbe":
        if not isinstance(target, str) or not (PR_REF.fullmatch(target) or LINE.fullmatch(target)):
            raise ValueError("invalid absorption target")
    elif target is not None:
        raise ValueError("absorption target on non-absorbed PR")
    return data

def expected_labels(data):
    return {"blk:" + x for x in data["blocks"]} | {"t:" + data["tramo"], "dec:" + data["decision"]}

def cycles(graph):
    visiting, done, found = [], set(), set()
    def visit(node):
        if node in visiting:
            cycle = visiting[visiting.index(node):]
            found.add(tuple(sorted(cycle)))
            return
        if node in done:
            return
        visiting.append(node)
        for child in sorted(graph.get(node, ())):
            if child in graph:
                visit(child)
        visiting.pop()
        done.add(node)
    for node in sorted(graph):
        visit(node)
    return [list(x) for x in sorted(found)]

def classify(pulls):
    all_ids = {p["number"] for p in pulls}
    maps, issues, unclassified = {}, [], []
    graph = {}
    for pr in sorted(pulls, key=lambda p: p["number"]):
        n = pr["number"]
        try:
            data = parse(pr.get("body"))
        except (ValueError, TypeError, KeyError) as exc:
            issues.append({"pr": n, "code": "INVALID_MAP", "detail": str(exc)})
            continue
        if data is None:
            unclassified.append(n)
            continue
        maps[n] = data
        current = {x["name"] for x in pr.get("labels", []) if x["name"].startswith(("blk:", "t:", "dec:"))}
        expected = expected_labels(data)
        if current != expected:
            issues.append({"pr": n, "code": "LABEL_MISMATCH",
                           "missing": sorted(expected-current), "extra": sorted(current-expected)})
        merge_labels = {x["name"] for x in pr.get("labels", [])} & MERGE_LABELS
        if data["decision"] == "espera" and merge_labels:
            issues.append({"pr": n, "code": "ESPERA_HEADED_TO_MERGE", "labels": sorted(merge_labels)})
        refs = [data["absorbed_by"]] + data["depends_on"]
        graph[n] = set()
        for ref in refs:
            match = PR_REF.fullmatch(ref or "")
            if match:
                target = int(match.group(1))
                graph[n].add(target)
                if target not in all_ids:
                    issues.append({"pr": n, "code": "TARGET_NOT_OPEN", "target": target})
    for n, targets in graph.items():
        for target in sorted(targets & all_ids):
            if target not in maps:
                issues.append({"pr": n, "code": "TARGET_NOT_CLASSIFIED", "target": target})
    for cycle in cycles(graph):
        issues.append({"code": "RELATION_CYCLE", "prs": cycle})
    return {"schema_version": 3, "open_prs": len(pulls), "classified": len(maps),
            "unclassified": unclassified, "issues": issues,
            "map": {str(n): data for n, data in sorted(maps.items())}}

def annotations(result):
    """One informational warning per finding; never changes the exit status."""
    lines = []
    for issue in result["issues"]:
        where = "PR #%s " % issue["pr"] if "pr" in issue else ""
        detail = json.dumps({k: v for k, v in issue.items() if k not in ("pr", "code")},
                            ensure_ascii=False, sort_keys=True)
        text = (where + issue["code"] + " " + detail).replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")
        lines.append("::warning title=Harness map V3::" + text)
    return lines

def fetch_open(repo, token, opener=urlopen):
    if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repo):
        raise ValueError("invalid repository")
    pulls, seen, page = [], set(), 1
    while True:
        url = f"https://api.github.com/repos/{repo}/pulls?state=open&per_page=100&page={page}"
        req = Request(url, headers={"Accept": "application/vnd.github+json",
                                    "Authorization": "Bearer " + token,
                                    "X-GitHub-Api-Version": "2022-11-28",
                                    "User-Agent": "lf-harness-map-v3"}, method="GET")
        with opener(req, timeout=30) as response:
            batch = json.load(response)
        if not isinstance(batch, list):
            raise ValueError("invalid GitHub response")
        for pr in batch:
            if pr["number"] in seen or pr.get("state") != "open":
                raise ValueError("inconsistent pagination")
            seen.add(pr["number"])
            pulls.append(pr)
        if len(batch) < 100:
            return pulls
        page += 1

def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--repo", default=os.environ.get("GITHUB_REPOSITORY"))
    ap.add_argument("--fixture")
    ap.add_argument("--annotate", action="store_true",
                    help="also emit one informational ::warning:: line per finding on stderr")
    args = ap.parse_args()
    if args.fixture:
        with open(args.fixture, encoding="utf-8") as f:
            pulls = json.load(f)
    else:
        token = os.environ.get("GH_TOKEN")
        if not args.repo or not token:
            ap.error("repository and read-only GH_TOKEN required")
        pulls = fetch_open(args.repo, token)
    result = classify(pulls)
    print(json.dumps(result, ensure_ascii=False, indent=2, sort_keys=True))
    if args.annotate:
        for line in annotations(result):
            print(line, file=sys.stderr)
    # Findings are informational; transport or parser infrastructure errors fail.

if __name__ == "__main__":
    main()
