"""Offline comparison of advisory method sets. Never authorizes execution."""
from itertools import combinations
from pathlib import Path
import json
import random
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(ROOT / "capability_selector"))
sys.path.insert(0, str(ROOT / "validation_report"))
from capability_selector_v2 import compose_capabilities
from validation_report import ValidationReport

BANK = json.loads((HERE / "bank.json").read_text())
REG = json.loads((ROOT / "method_pack_registry/method_pack_registry_v1.json").read_text())
IDS = BANK["ids"]
METHODS = {m["method_id"]: m for m in REG["methods"]}
COST = {k: METHODS[v]["cost_points"] for k, v in IDS.items()}


def ordered(keys):
    return sorted(keys, key=IDS.get)


def cost(keys):
    return sum(COST[k] for k in keys)


def eligible(case, order, budget):
    context = {"budget": {"max_method_cost_points": budget}}
    catalog = []
    for k in case["signals"]:
        method = METHODS[IDS[k]]
        signal = method["signals"][0]
        context[signal["type"]] = signal["accepted_values"][0]
        catalog.append(dict(capability_code=method["compatible_capabilities"][0],
                            signal_type=signal["type"], accepted_values=signal["accepted_values"]))
    for attr, field in [("preconditions", "precondition_evidence"), ("evidence_required", "method_evidence")]:
        context[field] = {key: "fixture/" + key for m in REG["methods"]
                          for key in m[attr] if key != case.get("missing")}
    result = compose_capabilities(context, catalog, {"fallback_capabilities": []},
                                  dict(REG, methods=order))
    if result["fallback_state"] in ("CONTRADICTORY", "CAPABILITY_FAILURE"):
        raise ValueError("Restore signal and registry contract: " + str(result["reason"]))
    selected = {m["method_id"] for m in result["method_requirements"] if m["eligible_for_composition"]}
    return {k for k, code in IDS.items() if code in selected}


def options(pool, budget):
    for size in range(len(pool) + 1):
        for group in combinations(ordered(pool), size):
            if cost(group) <= budget:
                yield set(group)


def coverage(case, keys, observed):
    facts = set()
    for k in keys:
        facts.update(observed.get(k, case["forecast"].get(k, "")))
    for pair, extra in case.get("pair", {}).items():
        if set(pair) <= keys:
            facts.update(extra)
    return facts & set(case["needs"])


def score(case, facts):
    return len(facts & set(case["critical"])), len(facts)


def best(case, pool, chosen, known, economical=True):
    def rank(group):
        critical, total = score(case, coverage(case, chosen | group, known))
        return -critical, -total, cost(group) if economical else 0, sorted(IDS[k] for k in group)
    return min(options(pool - chosen, case["budget"] - cost(chosen)), key=rank)


def plan(case, pool, variant, observe):
    chosen, known, trace = set(), {}, []
    while True:
        group = best(case, pool, chosen, known, variant != "B")
        if variant != "D" or not group:
            return chosen | group, trace

        def priority(k):
            critical, total = score(case, coverage(case, chosen | {k}, known))
            return -critical, -total, COST[k], IDS[k]

        action = min(group, key=priority)
        chosen.add(action)
        known[action] = observe(action)
        trace.append(dict(plan=ordered(group), action=action, actual=known[action],
                          remaining=case["budget"] - cost(chosen)))


def evaluate(case, pool, keys):
    def value(group):
        return score(case, coverage(case, group, case["observed"]))
    level = value(keys)
    def better(group):
        return cost(group) <= case["budget"] and (value(group) > level or
                (value(group) == level and cost(group) < cost(keys)))
    return dict(methods=ordered(keys), points=cost(keys),
                solved=level[1] == len(set(case["needs"])),
                critical_missing=sorted(set(case["critical"]) - coverage(case, keys, case["observed"])),
                add=ordered(k for k in pool - keys if better(keys | {k})),
                remove=ordered(k for k in keys if better(keys - {k})),
                swap=sorted([a, b] for a in keys for b in pool - keys if better((keys - {a}) | {b})))


def experiment():
    report = ValidationReport(["eligibility", "cost", "stability", "oracle"], name="selector_lab")
    methods = REG["methods"]
    orders = [methods, methods[::-1]]
    for seed in range(20):
        order = methods.copy()
        random.Random(seed).shuffle(order)
        orders.append(order)
    results = []
    for fixture in BANK["cases"]:
        case = dict(fixture)
        outcomes = case.pop("observed")
        def observe(k):
            return outcomes.get(k, case["forecast"].get(k, ""))
        pool = eligible(case, methods, None)
        oracle = best(case, pool, set(), outcomes)
        record = dict(id=case["id"], oracle=evaluate(fixture, pool, oracle))
        for variant in "ABCD":
            choices = []
            for index, order in enumerate(orders):
                current = eligible(case, order, None)
                if variant == "A":
                    group, trace = eligible(case, order, case["budget"]), []
                else:
                    group, trace = plan(case, current, variant, observe)
                detail = [case["id"], variant, index]
                report.check("eligibility", group <= current == pool, "RECHECK_ELIGIBILITY", detail)
                report.check("cost", cost(group) <= case["budget"], "RESTORE_BUDGET", detail)
                choices.append("".join(ordered(group)))
                if not index:
                    record[variant] = dict(evaluate(fixture, pool, group), trace=trace)
            item = record[variant]
            item["distinct_sets"] = sorted(set(choices))
            item["order_sensitive"] = len(item["distinct_sets"]) > 1
            report.check("stability", variant == "A" or not item["order_sensitive"],
                         "REMOVE_ORDER_BIAS", [case["id"], variant])
            report.check("oracle", not item["solved"] or record["oracle"]["solved"],
                         "REVIEW_REFERENCE", [case["id"], variant])
        results.append(record)
    report.raise_if_failed()
    return results


if __name__ == "__main__":
    print(json.dumps(experiment(), indent=2, sort_keys=True))
