"""Optional planning lab. Never grants authority to call a method."""
import json
import math
import platform
import random
import statistics
import sys
import time
from collections import deque
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from recovery import recovery, scenarios
from experiment import REG, COST, ValidationReport, cost, eligible, plan

ARMS = ("D", "E", "E+")
REGIMES = ("stable", "unknown", "hidden", "revision", "return")


class Confidence:
    def __init__(self, identity, history):
        self.identity = identity
        self.history = dict(history)
        self.ratios = deque(maxlen=12)

    def route(self, identity, pool):
        if identity != self.identity:
            self.identity = identity
            self.history.clear()
            self.ratios.clear()
        if not pool or not pool <= self.history.keys():
            return "D"
        return "D" if math.prod(self.ratios) < 0.25 else "E"

    def record(self, key, success):
        if key in self.history:
            hits, trials = self.history[key]
            probability = (hits + 1) / (trials + 2)
            self.ratios.append(2 * (probability if success else 1 - probability))


def request(arm, case, pool, identity, state, observe):
    route = state.route(identity, pool) if arm == "E+" else arm
    log = {}

    def read(key):
        if key not in pool or key in log:
            raise ValueError("Restore eligible unique actions")
        log[key] = observe(key)
        return log[key]

    if route == "D":
        plan(case, pool, "D", read)
    else:
        recovery(case, pool, state.history, read)
    if arm == "E+":
        for key, outcome in log.items():
            state.record(key, bool(outcome))
    return route, log


def outcomes(case, counts, regime, step, draws):
    a, b = case["signals"][:2]
    live = counts.copy()
    if (regime in ("hidden", "revision") and step >= 20) or (regime == "return" and 20 <= step < 40):
        live[a], live[b] = counts[b], counts[a]
    return {k: case["forecast"][k] if draws[k] < (n + 1) / 20 else "" for k, n in live.items()}


def run():
    results = {}
    validation = ValidationReport(["eligibility", "budget", "paired"], name="adaptive")
    for regime in REGIMES:
        rows = {}
        for case, counts in scenarios():
            pool = eligible(case, REG["methods"], None)
            validation.check("eligibility", pool == set(counts), "RESTORE_REGISTRY", case["id"])
            history = {} if regime == "unknown" else {k: (v, 18) for k, v in counts.items()}
            totals = {arm: [[0, 0, 0] for _ in range(3)] for arm in ARMS}
            for seed in range(100, 112):
                rng = random.Random(f"{case['id']}/{seed}")
                states = {arm: Confidence(case["id"], history) for arm in ARMS}
                for step in range(60):
                    identity = case["id"] + ("-new" if regime == "revision" and step >= 20 else "")
                    draws = {k: rng.random() for k in case["signals"]}
                    actual = outcomes(case, counts, regime, step, draws)
                    for arm in ARMS:
                        route, log = request(arm, case, pool, identity, states[arm], actual.__getitem__)
                        points = cost(log)
                        validation.check("budget", points <= case["budget"], "RESTORE_BUDGET", case["id"])
                        solved = set(case["needs"]) <= set("".join(log.values()))
                        row = totals[arm][step // 20]
                        row[0] += int(solved)
                        row[1] += points
                        row[2] += int(route == "D")
            validation.check("paired", totals["D"][0][2] == 240, "REPAIR_PAIR_COUNT", case["id"])
            rows[case["id"]] = totals
        results[regime] = rows
    validation.raise_if_failed()
    return results


def summary(results):
    output = {}
    for regime, rows in results.items():
        out = {}
        for arm in ARMS:
            periods = []
            for windows in ((0,), (1,), (2,), (1, 2)):
                n = len(rows) * len(windows) * 240
                counts = [sum(row[arm][w][i] for row in rows.values() for w in windows)
                          for i in range(3)]
                periods.append(dict(n=n, solved=counts[0], points=counts[1], via_D=counts[2]))
            out[arm] = periods
        for base in ("D", "E"):
            out["losses_vs_" + base] = [name for name, row in rows.items() if
                sum(w[0] for w in row["E+"][1:]) < sum(w[0] for w in row[base][1:])]
        output[regime] = out
    return output


def measure(inputs, repeats):
    samples = {arm: [] for arm in ARMS}
    for i in range(repeats + 1):
        for j, (case, pool, history, outputs) in enumerate(inputs):
            offset = (i + j) % 3
            for arm in ARMS[offset:] + ARMS[:offset]:
                state = Confidence(case["id"], history)
                cpu = time.process_time_ns()
                start = time.perf_counter_ns()
                request(arm, case, pool, case["id"], state, outputs.__getitem__)
                elapsed = time.perf_counter_ns() - start
                used = time.process_time_ns() - cpu
                if i:
                    samples[arm].append((elapsed / 1000, used / 1000))
    result = {}
    for arm, pairs in samples.items():
        times, cpu = zip(*pairs)
        result[arm] = dict(n=len(times), median_us=statistics.median(times),
                           p95_us=sorted(times)[math.ceil(.95 * len(times)) - 1],
                           cpu_mean_us=statistics.mean(cpu))
    return result


def benchmark():
    inputs = []
    for case, counts in scenarios():
        pool = eligible(case, REG["methods"], None)
        for flag in (True, False):
            inputs.append((case, pool, {k: (v, 18) for k, v in counts.items()},
                           {k: case["forecast"][k] if flag else "" for k in pool}))
    result = dict(python=platform.python_version(), primary=measure(inputs, 25))
    for size in (2, 4, 6, 8):
        keys = "CHDSOVPT"[:size]
        case = dict(id="scale", needs=keys, critical=keys, budget=cost(keys),
                    forecast={k: k for k in keys})
        result[str(size)] = measure([(case, set(keys), {k: (12, 18) for k in keys},
                                      case["forecast"])], 5)
    return result


if __name__ == "__main__":
    if "--time" in sys.argv:
        print(json.dumps(benchmark(), indent=2))
    else:
        data = run()
        print(json.dumps(dict(summary=summary(data), rows=data), separators=(",", ":")))
