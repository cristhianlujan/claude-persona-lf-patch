"""Supplementary timing on interleaved, persistent-state trajectories."""
import json
import math
from pathlib import Path
import random
import statistics
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parent))
from adaptive import ARMS, REGIMES, REG, Confidence, eligible, outcomes, request, scenarios


def benchmark(reference):
    measurements = {}
    for regime in REGIMES:
        samples = {arm: [] for arm in ARMS}
        for case, counts in scenarios():
            pool = eligible(case, REG["methods"], None)
            history = {} if regime == "unknown" else {k: (v, 18) for k, v in counts.items()}
            for seed in range(100, 112):
                rng = random.Random(f"{case['id']}/{seed}")
                states = {arm: Confidence(case["id"], history) for arm in ARMS}
                for step in range(60):
                    identity = case["id"] + ("-new" if regime == "revision" and step >= 20 else "")
                    actual = outcomes(case, counts, regime, step, {k: rng.random() for k in case["signals"]})
                    rotation = (seed + step) % len(ARMS)
                    for arm in ARMS[rotation:] + ARMS[:rotation]:
                        cpu = time.process_time_ns()
                        start = time.perf_counter_ns()
                        route, log = request(arm, case, pool, identity, states[arm], actual.__getitem__)
                        elapsed = time.perf_counter_ns() - start
                        used = time.process_time_ns() - cpu
                        if step >= 20:
                            ok = set(case["needs"]) <= set("".join(log.values()))
                            samples[arm].append((elapsed / 1000, used / 1000, ok, route == "D"))
        measurements[regime] = {}
        for arm, rows in samples.items():
            wall, cpu, solved, via_d = zip(*rows)
            expected = reference[regime][arm][3]
            if (len(rows), sum(solved), sum(via_d)) != (expected["n"], expected["solved"], expected["via_D"]):
                raise ValueError("Restore paired reference inputs before reporting timing")
            measurements[regime][arm] = dict(n=len(rows), median_us=statistics.median(wall),
                mean_us=statistics.mean(wall), p95_us=sorted(wall)[math.ceil(.95 * len(rows)) - 1],
                cpu_mean_us=statistics.mean(cpu))
    return measurements


if __name__ == "__main__":
    baseline = json.loads(Path(__file__).with_name("adaptive_results.json").read_text())
    print(json.dumps(benchmark(baseline["summary"]), indent=2))
