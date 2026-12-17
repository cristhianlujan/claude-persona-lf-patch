#!/usr/bin/env python3
"""Read-only classification of open Harness PRs. Never changes GitHub state."""
import argparse
import json
import os
import re
from urllib.request import Request, urlopen

START = "<!-- harness-map:start -->"
END = "<!-- harness-map:end -->"
FIELDS = {"schema_version", "primary_block", "blocks", "tramo", "decision",
          "modules", "absorbed_by", "depends_on", "blocked_by"}
# Optional fields. A missing optional field keeps the V3 map valid.
# receipt_schema: schemas a PR declares for new receipts (checked against G05 later).
OPTIONAL_FIELDS = {"receipt_schema"}
# A PR outside the map carries this label and one body line "fuera-de-mapa: <motivo>".
OUT_OF_MAP_LABEL = "fuera-de-mapa"
OUT_OF_MAP_LINE = re.compile(r"(?m)^[ \t]*fuera-de-mapa:[ \t]*(\S[^\r\n]*?)[ \t]*$")
BLOCKS = set("ABCDEFGHIJKLMNO")
TRAMOS = {f"T{i:02}" for i in range(1, 7)}
DECISIONS = {"integra", "absorbe", "espera"}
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
    if (not isinstance(data, dict) or not FIELDS <= set(data) <= FIELDS | OPTIONAL_FIELDS
            or type(data["schema_version"]) is not int or data["schema_version"] != 3):
        raise ValueError("invalid schema V3")
    if "receipt_schema" in data and (not string_list(data["receipt_schema"]) or not data["receipt_schema"]):
        raise ValueError("invalid receipt_schema")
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

def out_of_map(pr):
    """Return {"reason": str|None} when the PR carries the out-of-map label, else None."""
    names = {x["name"] for x in pr.get("labels", [])}
    if OUT_OF_MAP_LABEL not in names:
        return None
    reasons = OUT_OF_MAP_LINE.findall(pr.get("body") or "")
    return {"reason": reasons[0] if len(reasons) == 1 else None}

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
    maps, issues, unclassified, outside = {}, [], [], []
    graph = {}
    for pr in sorted(pulls, key=lambda p: p["number"]):
        n = pr["number"]
        marked = out_of_map(pr)
        if marked is not None:
            # Informational only: never an issue, never blocking.
            outside.append({"pr": n, "reason": marked["reason"]})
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
            "unclassified": unclassified, "issues": issues, "out_of_map": outside,
            "map": {str(n): data for n, data in sorted(maps.items())}}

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
    args = ap.parse_args()
    if args.fixture:
        with open(args.fixture, encoding="utf-8") as f:
            pulls = json.load(f)
    else:
        token = os.environ.get("GH_TOKEN")
        if not args.repo or not token:
            ap.error("repository and read-only GH_TOKEN required")
        pulls = fetch_open(args.repo, token)
    print(json.dumps(classify(pulls), ensure_ascii=False, indent=2, sort_keys=True))
    # Findings are informational; transport or parser infrastructure errors fail.

if __name__ == "__main__":
    main()
