"""Compare a temporal candidate with the unchanged Suite v3 release scoreboard."""

import argparse
from datetime import datetime, timezone
from io import BytesIO
import json
from pathlib import Path
import platform
import shutil
from statistics import median
import subprocess
import tarfile
import time

import sys
sys.dont_write_bytecode = True
from screen_temporal import BASE, ARMS, SHADER, SCENES, output, sha, write_json


V3_ADDITIONS = ("10K Unstructured Fold", "12K Irregular Sleeve", "Coarse-on-Fine Contact")
CUDA_KERNEL = Path("cuda/src/st_knn.cu")


def changed_sources(archive, tree):
    """Check the archived input files, excluding any SwiftPM build products."""
    with tarfile.open(fileobj=BytesIO(archive)) as contents:
        return {Path(entry.name) for entry in contents if entry.isfile()
                and (tree / entry.name).read_bytes() != contents.extractfile(entry).read()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--controls", type=Path, default=Path(__file__).resolve().parent)
    parser.add_argument("--candidate", choices=ARMS[1:], required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--after", type=Path)
    parser.add_argument("--baseline-tree", type=Path, help="Reuse a previously built stock Suite v3 archive")
    parser.add_argument("--prepare-only", action="store_true", help="Validate sources without building or scoring")
    args = parser.parse_args()
    dest = args.output.resolve()
    dest.mkdir(parents=True, exist_ok=False)
    scratch = dest / "builds"
    scratch.mkdir()
    arms = ("baseline", args.candidate)
    order = (arms[0], arms[1], arms[1], arms[0])
    archive = subprocess.check_output(["git", "-C", args.repo, "archive", BASE])
    filenames = tuple(map(Path, ("scripts/score.sh", "Sources/fcd-bench/main.swift",
                                 "Sources/fcd-bench/Oracle.swift", "cuda/bench/main.cpp", "cuda/bench/oracle.hpp")))
    patch_name = args.candidate + ".patch"
    shutil.copyfile(args.controls / patch_name, dest / patch_name)
    shutil.copyfile(__file__, dest / "score_temporal.py")
    shutil.copyfile(Path(__file__).with_name("screen_temporal.py"), dest / "screen_temporal.py")
    manifest = {"base": BASE, "scratch": "builds",
                "screened_scenes": list(SCENES), "suite_v3_additions": V3_ADDITIONS,
                "machine": platform.machine() if args.prepare_only else output("sysctl", "-n", "machdep.cpu.brand_string"),
                "macOS": platform.mac_ver()[0], "swift": output("swift", "--version"), "order": order,
                "patch_sha256": sha(dest / patch_name), "arms": {}}
    trees = {arm: scratch / arm for arm in arms}
    if args.baseline_tree:
        trees["baseline"] = args.baseline_tree.resolve()
    if args.after and not args.prepare_only:
        while not args.after.is_file():
            time.sleep(5)
    for arm, tree in trees.items():
        if arm != "baseline" or args.baseline_tree is None:
            tree.mkdir()
            subprocess.run(["tar", "-xf", "-", "-C", tree], input=archive, check=True)
        if arm == args.candidate:
            subprocess.run(["git", "apply", "--whitespace=error", dest / patch_name], cwd=tree, check=True)
        expected = {SHADER, CUDA_KERNEL} if arm == args.candidate else set()
        if changed_sources(archive, tree) != expected:
            raise ValueError(f"Unexpected changed archive sources for {arm}")
        manifest["arms"][arm] = {"bench_sources": {str(path): sha(tree / path) for path in filenames},
                                 "shader": sha(tree / SHADER), "cuda": sha(tree / CUDA_KERNEL)}
        if args.prepare_only:
            continue
        if arm != "baseline" or args.baseline_tree is None:
            with (dest / ("build-" + arm + ".log")).open("w") as log:
                subprocess.run(["swift", "build", "-c", "release", "--jobs", "2", "--product", "fcd-bench"],
                               cwd=tree, stdout=log, stderr=subprocess.STDOUT, check=True)
        release = tree / ".build/release"
        bundled, = release.glob("*.bundle/**/StKnn.metal")
        if sha(bundled) != sha(tree / SHADER):
            raise ValueError("Built shader differs from source")
        manifest["arms"][arm]["executable"] = sha(release / "fcd-bench")
    if manifest["arms"][arms[0]]["bench_sources"] != manifest["arms"][arms[1]]["bench_sources"]:
        raise ValueError("Benchmark files differ between builds")
    write_json(dest / "manifest.json", manifest)
    if args.prepare_only:
        print("Validated pinned archive and candidate kernels; no build or measurement.")
        return
    runs = {arm: [] for arm in arms}
    for i, arm in enumerate(order, 1):
        tag = f"{i}-{arm}"
        raw = dest / (tag + ".json")
        started = datetime.now(timezone.utc).isoformat()
        with (dest / (tag + ".md")).open("w") as md, (dest / (tag + ".stderr")).open("w") as errors:
            res = subprocess.run(["bash", "scripts/score.sh", "--json", raw], cwd=trees[arm],
                                 stdout=md, stderr=errors)
        payload = json.loads(raw.read_text())
        if (res.returncode != int(any(r["status"] == "FAIL" for r in payload["summary"]))
                or len(payload["scenes"]) != 12 or len({s["name"] for s in payload["scenes"]}) != 12
                or len(payload["summary"]) != 5 or any(len(s["results"]) != 5 for s in payload["scenes"])):
            raise ValueError("Incomplete scoreboard for " + tag)
        manifest.setdefault("runs", {})[tag] = {"device": payload["device"], "started_utc": started,
                                                "completed_utc": datetime.now(timezone.utc).isoformat(), "exit_code": res.returncode}
        write_json(dest / "manifest.json", manifest)
        runs[arm].append(payload)
        print("Completed official suite", tag, flush=True)
    summarize(runs, arms, dest)


def summarize(runs, arms, dest):
    lines = ["# Official Suite v3 scoreboard", "", "Two independent invocations per arm in ABBA order. "
             "The table reports their median. Each JSON and Markdown scoreboard includes all twelve scenes.", "",
             "| Backend | Arm | Sum GPU ms | VT crit % | EE crit % | VT Top-4 % | EE Top-4 % | Mean bloat | Max invalid |",
             "|---|---|---:|---:|---:|---:|---:|---:|---:|"]
    for backend in [row["backend"] for row in runs[arms[0]][0]["summary"]]:
        for arm in arms:
            rows = [next(row for row in run["summary"] if row["backend"] == backend) for run in runs[arm]]
            metrics = ("sum_gpu_ms", "avg_vt_crit", "avg_ee_crit", "avg_vt_top4", "avg_ee_top4", "avg_bloat")
            cells = [f"{median(row[key] for row in rows):.3f}" for key in metrics]
            lines.append(f"| {backend} | {arm} | " + " | ".join(cells) + f" | {max(row['invalid'] for row in rows)} |")
    lines.extend(["", "## Per-scene ST-kNN results", "",
                  "Official three-substep recall, using the median of the two stock invocations. "
                  "Bloat and invalid columns report the larger observed value. The screen used four scenes. "
                  "Of the three new Suite v3 scenes, only 12K Irregular Sleeve was held out from screening.", "",
                  "| Scene | Screen use | Backend | Arm | GPU ms | VT crit % | EE crit % | VT Top-4 % | EE Top-4 % | Max bloat | Max invalid |",
                  "|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|"])
    for scene in runs[arms[0]][0]["scenes"]:
        name = scene["name"]
        for backend in ("st-knn (hash s=2)", "st-knn (hash s=1)"):
            for arm in arms:
                rows = [next(r for s in run["scenes"] if s["name"] == name
                             for r in s["results"] if r["backend"] == backend) for run in runs[arm]]
                cells = [f"{median(r[k] for r in rows):.3f}" for k in ("gpu_ms", "vt_crit", "ee_crit", "vt_top4", "ee_top4")]
                screen_use = "screened" if name in SCENES else "held out"
                lines.append(f"| {name} | {screen_use} | {backend} | {arm} | " + " | ".join(cells) +
                             f" | {max(r['bloat'] for r in rows):.3f} | {max(r['invalid'] for r in rows)} |")
    (dest / "summary.md").write_text("\n".join(lines) + "\n")


if __name__ == "__main__":
    main()
