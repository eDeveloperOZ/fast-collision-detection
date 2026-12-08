"""Reproduce exact-pair observations on Suite v3 Shear frame 19. No performance timing."""

import argparse
import hashlib
import json
import shutil
import subprocess
import tempfile
import time
from pathlib import Path

BASE = "831696c6dd470eb69295e724fd0ea81779831c4a"
ARMS = ("baseline", "offhash-two")
HERE = Path(__file__).resolve().parent


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read(path):
    return json.loads(path.read_text())


def report(out):
    truth = read(out / "oracle.json")
    cohort = {r["key"]: r for r in truth["pairs"]}
    hits = {arm: [set(read(out / f"{arm}-{i}.json")["hits"]) for i in (1, 2, 3)] for arm in ARMS}
    if any(not run.issubset(cohort) for runs in hits.values() for run in runs):
        raise ValueError("Detected key outside reference cohort")
    profile = {}
    for key in cohort:
        counts = tuple(sum(key in run for run in hits[arm]) for arm in ARMS)
        profile.setdefault(counts, []).append(key)
    lines = ["# Exact VT pairs at frame 19", "",
             f"32K Two-Layer Shear, stride 2, three independent trajectories per arm, frames 0–19. "
             f"Critical distance threshold {1000 * truth['critical_threshold_m']:.4g} mm.",
             "", f"The official Top-4 has {truth['new_official_keys']:,} newly critical keys at frame 19. "
             f"Of these, {truth['new_official_singletons']:,} are singleton distance ties at frame 19. "
             f"Excluding earlier possible tie membership leaves {len(cohort):,} eligible keys.",
             "", "| Outcome on those keys | Count |", "|---|---:|"]
    for counts, label in (((0, 3), "Only candidate, all three repeats"), ((3, 0), "Only baseline, all three repeats"),
                          ((3, 3), "Both, all three repeats"), ((0, 0), "Neither in any repeat")):
        lines.append(f"| {label} | {len(profile.get(counts, [])):,} |")
    varying = sum(len(keys) for counts, keys in profile.items() if any(n in (1, 2) for n in counts))
    lines.extend([f"| Variable across repeats in at least one arm | {varying:,} |", "",
                  f"Actual singleton hits by replicate: baseline {[len(x) for x in hits[ARMS[0]]]}, "
                  f"candidate {[len(x) for x in hits[ARMS[1]]]}.", "",
                  "## Examples", "",
                  "Up to four per stable direction, preferring pairs that first crossed the geometric threshold at frame 19, "
                  "then ascending vertex and face ID. Distances use the official point-to-triangle formula on the stored geometry.", "",
                  "| Seen only by | Vertex | Face | Frame 19 distance (mm) | Minimum frames 0–18 (mm) |",
                  "|---|---:|---:|---:|---:|"])
    for counts, arm in (((0, 3), "candidate"), ((3, 0), "baseline")):
        keys = sorted(profile.get(counts, []), key=lambda k: (not cohort[k]["first_below_threshold"], k))
        for key in keys[:4]:
            row = cohort[key]
            lines.append(f"| {arm} | {row['vertex']} | {row['face']} | {1000*row['distance_m']:.6f} | "
                         f"{1000*row['min_prior_distance_m']:.6f} |")
    lines.extend(["", "IDs are zero-based. Each arm starts with a fresh engine. This records emitted pairs. "
                  "The path by which a particular face reached the Top-4 is unobserved."])
    (out / "summary.md").write_text("\n".join(lines) + "\n")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--repo", required=True, type=Path)
    p.add_argument("--output", required=True, type=Path)
    p.add_argument("--after", type=Path, help="Wait for an earlier benchmark's summary")
    args = p.parse_args()
    repo, out = args.repo.resolve(), args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    for source in (HERE / "main.swift", HERE / "run.py", HERE.parent / "offhash-two.patch"):
        shutil.copyfile(source, out / source.name)
    if args.after:
        print("Waiting for the stock scoreboard", flush=True)
        while not args.after.is_file() or not args.after.stat().st_size:
            time.sleep(5)
    with tempfile.TemporaryDirectory(prefix="fcd-pairs-") as tmp:
        root = Path(tmp)
        manifest = {"base": BASE, "patch_sha256": digest(out / "offhash-two.patch"), "frame": 19, "replicates": 3,
                    "scene": "32K Two-Layer Shear", "hash_stride": 2, "arms": {}}
        for arm in ARMS:
            tree = root / arm
            tree.mkdir()
            arc = subprocess.check_output(["git", "archive", BASE], cwd=repo)
            subprocess.run(["tar", "-xf", "-"], cwd=tree, input=arc, check=True)
            if arm != "baseline":
                subprocess.run(["git", "apply", "--whitespace=error", out / "offhash-two.patch"], cwd=tree, check=True)
            target = tree / "Sources/fcd-bench"
            source, marker, _ = (target / "main.swift").read_bytes().partition(b"\nstruct AlgoScore {")
            if not marker:
                raise ValueError("Could not find scene definition boundary")
            (target / "Scenes.swift").write_bytes(source + b"\n")
            shutil.copyfile(out / "main.swift", target / "main.swift")
            with (out / f"build-{arm}.log").open("w") as log:
                subprocess.run(["swift", "build", "-c", "release", "--product", "fcd-bench"], cwd=tree,
                               stdout=log, stderr=subprocess.STDOUT, check=True)
            release = tree / ".build/release"
            (bundled,) = release.glob("*.bundle/**/StKnn.metal")
            if digest(bundled) != digest(tree / "Sources/FastCollision/Resources/StKnn.metal"):
                raise ValueError("Shader source and bundle differ")
            manifest["arms"][arm] = {"shader_sha256": digest(bundled), "driver_sha256": digest(target / "main.swift"),
                                     "oracle_sha256": digest(target / "Oracle.swift"), "scenes_sha256": digest(target / "Scenes.swift")}
            print("Built", arm, flush=True)
        for field in ("driver_sha256", "oracle_sha256", "scenes_sha256"):
            if manifest["arms"][ARMS[0]][field] != manifest["arms"][ARMS[1]][field]:
                raise ValueError("Mismatched " + field)
        (out / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
        def binary(arm):
            return root / arm / ".build/release/fcd-bench"
        subprocess.run([binary("baseline"), "oracle", out / "oracle.json"], check=True)
        for i in (1, 2, 3):
            for arm in (ARMS if i % 2 else ARMS[::-1]):
                subprocess.run([binary(arm), "detect", out / f"{arm}-{i}.json", out / "oracle.json"], check=True)
                print("Recorded", arm, i, flush=True)
    report(out)


if __name__ == "__main__":
    main()
