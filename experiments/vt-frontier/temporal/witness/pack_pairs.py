"""Export exact singleton-key distances and per-replay hit bits from a completed witness."""

import argparse
import csv
import gzip
import io
import json
from pathlib import Path


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("raw", type=Path)
    p.add_argument("output", type=Path)
    args = p.parse_args()
    def read(name):
        return json.loads((args.raw / name).read_text())
    oracle = read("oracle.json")
    records = oracle["pairs"]
    keys = {r["key"] for r in records}
    if len(keys) != len(records) or len(keys) != oracle["singletons_with_no_prior_tie_membership"]:
        raise ValueError("Invalid singleton denominator")
    arms = ("baseline", "offhash-two")
    runs = {arm: [set(read(f"{arm}-{i}.json")["hits"]) for i in (1, 2, 3)] for arm in arms}
    if any(not run.issubset(keys) for samples in runs.values() for run in samples):
        raise ValueError("Detections outside the reference cohort")
    with args.output.open("xb") as file:
        with gzip.GzipFile(filename="", mode="wb", fileobj=file, mtime=0) as compressed:
            with io.TextIOWrapper(compressed, encoding="utf-8", newline="") as text:
                w = csv.writer(text, lineterminator="\n")
                w.writerow(["vertex", "face", "distance_m", "min_prior_distance_m", "baseline_hits", "candidate_hits"])
                for r in records:
                    bits = ["".join("1" if r["key"] in s else "0" for s in runs[arm]) for arm in arms]
                    w.writerow([r["vertex"], r["face"], r["distance_m"], r["min_prior_distance_m"], *bits])


if __name__ == "__main__":
    main()
