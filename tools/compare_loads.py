#!/usr/bin/env python3
"""Compare two RD_PROFILE=1 load_report logs, failing on incomplete or changed worlds."""
from collections import defaultdict
from math import ceil
from pathlib import Path
from statistics import median
import sys


def read_log(path):
    timings = defaultdict(list)
    signatures = []
    for line in Path(path).read_text().splitlines():
        if "SCRIPT ERROR" in line or "Parse Error" in line:
            raise ValueError(f"{path}: {line}")
        if line.startswith("PROF "):
            name, ms, unit = line[5:].rsplit(maxsplit=2)
            if unit != "ms":
                raise ValueError(line)
            timings[f"pass {name.strip()}"].append(float(ms))
        elif line.startswith("LOAD "):
            _, stage, seed, kind, gen, build, elapsed, frames, steps, leaks, digest = line.split()
            signatures.append((stage, seed, kind, steps, leaks, digest))
            for metric, value in (("generation", gen), ("construction", build), ("playable", elapsed)):
                timings[f"{stage} {metric}"].append(int(value) / 1000)
            timings[f"{stage} process frames"].append(int(frames))
    for stage in ("mine", "deep", "mission"):
        if len(timings[f"{stage} playable"]) != 12:
            raise ValueError(f"{path}: incomplete {stage} sample")
    return signatures, timings


def stats(series):
    values = sorted(series)
    return " / ".join(f"{v:.1f}" for v in (median(values), values[ceil(0.95 * len(values)) - 1], values[-1]))


def main(before, after):
    old, baseline = read_log(before)
    new, candidate = read_log(after)
    for a, b in zip(old, new):
        if a != b:
            raise ValueError(f"Load mismatch: {a} vs {b}")
    print(f"{len(new)} matching fingerprints, settle steps and leak counts")
    print("Median / nearest-rank p95 / worst in ms, except frame counts")
    for key in sorted(baseline):
        if len(candidate[key]) != len(baseline[key]):
            raise ValueError(f"Different sample counts for {key}")
        print(f"{key:32s} {stats(baseline[key]):>27s} -> {stats(candidate[key])}")


if __name__ == "__main__":
    main(*sys.argv[1:])
