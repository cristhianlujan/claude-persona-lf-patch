"""E: offline, binary independent forecasts. No production execution."""
from fractions import Fraction
from functools import lru_cache
from itertools import product
from pathlib import Path
import json
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from experiment import BANK, COST, REG, ValidationReport, cost, coverage, eligible, ordered, plan


def recovery(case, pool, history, observe):
    """History contains (successes, attempts) for this context only."""
    probabilities = {}
    for k in pool:
        hits, trials = history.get(k, (0, 0))
        if type(hits) is not int or type(trials) is not int or not 0 <= hits <= trials:
            raise ValueError("Restore valid successes and attempts for " + k)
        probabilities[k] = Fraction(hits + 1, trials + 2)
    critical = set(case["critical"])
    needs = set(case["needs"])

    @lru_cache(None)
    def solve(remaining, facts, successful, budget):
        value = (int(critical <= facts), int(needs <= facts),
                 len(critical & facts), len(needs & facts), 0)
        winner = None
        if needs <= facts:
            return value, winner
        for k in ordered(remaining):
            if COST[k] > budget:
                continue
            after = remaining - {k}
            funds = budget - COST[k]
            positive = successful | {k}
            extra = set(case["forecast"].get(k, ""))
            for pair, effects in case.get("pair", {}).items():
                if set(pair) <= positive:
                    extra.update(effects)
            yes = solve(after, facts | extra, positive, funds)[0]
            no = solve(after, facts, successful, funds)[0]
            p = probabilities[k]
            score = tuple(p * a + (1 - p) * b for a, b in zip(yes, no))
            score = score[:-1] + (score[-1] - COST[k],)
            if score > value:
                value, winner = score, k
        return value, winner

    remaining, facts, successful = frozenset(pool), frozenset(), frozenset()
    funds = case["budget"]
    trace = []
    while True:
        _, k = solve(remaining, facts, successful, funds)
        if k is None:
            return trace
        result = observe(k)
        trace.append(k)
        remaining = remaining - {k}
        funds -= COST[k]
        facts = facts | set(result)
        if result or not case["forecast"].get(k):
            successful = successful | {k}
        for pair, effects in case.get("pair", {}).items():
            if set(pair) <= successful:
                facts = facts | set(effects)


def scenarios():
    for keys, budgets in [("PD", (3, 4, 7)), ("SV", (2, 3, 5)), ("CHD", (4, 5, 7, 9))]:
        targets = "xy" if keys == "CHD" else "x"
        forecast = dict(zip(keys, ("x", "y", "xy") if keys == "CHD" else ("x", "x")))
        for limit, first in product(budgets, (7, 17)):
            counts = dict(zip(keys, (first, 24 - first, 12)))
            yield dict(id=f"{keys}-{limit}-{first}", signals=keys, budget=limit,
                       needs=targets, critical=targets, forecast=forecast), counts


def stress(report, case, counts, regime):
    methods = REG["methods"]
    pool = eligible(case, methods, None)
    keys = case["signals"]
    report.check("coverage", pool == set(keys), "RESTORE_SIGNAL_MAPPING", case["id"])
    history = {} if regime == "unknown" else {k: (n, 18) for k, n in counts.items()}
    actual = counts.copy()
    if regime == "drift":
        a, b = keys[:2]
        actual[a], actual[b] = counts[b], counts[a]
    totals = {v: [0, 0, 0, 0] for v in "ABCDE"}
    mass = 0
    for flags in product((False, True), repeat=len(keys)):
        weight = Fraction(1)
        output = {}
        for k, ok in zip(keys, flags):
            chance = Fraction(actual[k] + 1, 20)
            weight *= chance if ok else 1 - chance
            output[k] = case["forecast"][k] if ok else ""
        mass += weight
        for v in totals:
            if v == "A":
                path = ordered(eligible(case, methods, case["budget"]))
            elif v == "E":
                path = recovery(case, pool, history, output.__getitem__)
                reverse = eligible(case, methods[::-1], None)
                report.check("order", path == recovery(case, reverse, history, output.__getitem__),
                             "REMOVE_ORDER_BIAS", case["id"])
            else:
                group, trace = plan(case, pool, v, output.__getitem__)
                path = [t["action"] for t in trace] if v == "D" else ordered(group)
            report.check("eligibility", set(path) <= pool and len(set(path)) == len(path),
                         "RESTORE_ELIGIBILITY", [case["id"], v])
            report.check("cost", cost(path) <= case["budget"], "PRESERVE_BUDGET", [case["id"], v])
            solved = set(case["needs"]) <= coverage(case, set(path), output)
            retry = v in ("D", "E") and len(path) > 1 and not output[path[0]]
            for i, val in enumerate((solved, cost(path), retry, retry and solved)):
                totals[v][i] += weight * val
    report.check("coverage", mass == 1, "RESTORE_PROBABILITY_MASS", case["id"])
    return {v: [float(n) for n in values] for v, values in totals.items()}


def run():
    report = ValidationReport(["coverage", "eligibility", "order", "cost"], name="recovery_lab")
    known = {}
    for fixture in BANK["cases"]:
        case = dict(fixture)
        result = case.pop("observed")
        pool = eligible(case, REG["methods"], None)
        actions = recovery(case, pool, {}, lambda k: result.get(k, case["forecast"].get(k, "")))
        facts = coverage(case, set(actions), result)
        known[case["id"]] = dict(actions=actions, solved=set(case["needs"]) <= facts,
                                 missing=sorted(set(case["critical"]) - facts), points=cost(actions))
    grid = {regime: {case["id"]: stress(report, case, counts, regime)
                     for case, counts in scenarios()} for regime in ("stable", "unknown", "drift")}
    report.raise_if_failed()
    return dict(known=known, grid=grid)


if __name__ == "__main__":
    print(json.dumps(run(), sort_keys=True, indent=2))
