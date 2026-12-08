"""Compare the closest raw secondary against PR #32 at a shared per-state expansion gate."""

import argparse
import hashlib
import json
import platform
import shutil
import statistics
import subprocess
import tempfile
import time
from pathlib import Path


BASE = "f734bcd3d6a02b37133a4a647afb6b5d2f485245"
PR32 = "32291fb7d93a3096bec90d8f5dec0fce6cf3bbf4"
SCENES = ["32K Single-Layer Fold", "32K Two-Layer Shear"]
ARMS = ["nearest-gated", "selective"]
ORDERS = [ARMS, ARMS[::-1], ARMS, ARMS[::-1]]
METAL = "Sources/FastCollision/Resources/StKnn.metal"
CUDA = "cuda/src/st_knn.cu"
HERE = Path(__file__).resolve().parent


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def build(arm, tree, out, repo, harness):
    ref = BASE if arm == "nearest-gated" else PR32
    archive = subprocess.check_output(["git", "archive", ref], cwd=repo)
    tree.mkdir()
    subprocess.run(["tar", "-xf", "-"], cwd=tree, input=archive, check=True)
    if arm == "nearest-gated":
        subprocess.run(["git", "apply", "--whitespace=error", out / "nearest-gated.patch"], cwd=tree, check=True)
    target = tree / "Sources/fcd-bench"
    for name, data in harness.items():
        (target / name).write_bytes(data)
    with (out / f"build-{arm}.log").open("w") as log:
        subprocess.run(["swift", "build", "-c", "release", "--product", "fcd-bench"], cwd=tree,
                       stdout=log, stderr=subprocess.STDOUT, check=True)
    release = tree / ".build/release"
    (shader,) = list(release.glob("*.bundle/**/StKnn.metal"))
    if digest(shader) != digest(tree / METAL):
        raise ValueError(f"{arm}: bundled Metal shader differs from source")
    return {"source_commit": ref, "metal_sha256": digest(shader), "cuda_sha256": digest(tree / CUDA),
            "executable_sha256": digest(release / "fcd-bench"),
            "oracle_sha256": digest(target / "Oracle.swift"), "scenes_sha256": digest(target / "Scenes.swift"),
            "harness_sha256": digest(target / "main.swift")}


def run(arm, tag, tree, out):
    with (out / f"{tag}-{arm}.log").open("w") as log:
        subprocess.run([tree / ".build/release/fcd-bench", "--json", out / f"{tag}-{arm}.json",
                        "--scenes", ",".join(SCENES), "--hash-stride", "2", "--timing-passes", "3"],
                       cwd=tree, stdout=log, stderr=subprocess.STDOUT, check=True)
    print("Completed", tag, arm, flush=True)


def summarize(out):
    rows = {scene: {arm: [] for arm in ARMS} for scene in SCENES}
    devices = set()
    for number, order in enumerate(ORDERS, 1):
        for arm in order:
            payload = json.loads((out / f"round-{number}-{arm}.json").read_text())
            devices.add(payload["device"])
            if sorted(row["scene"] for row in payload["results"]) != sorted(SCENES):
                raise ValueError(f"{arm}, round {number}: unexpected scene list")
            for row in payload["results"]:
                if (row["hash_stride"] != 2 or row["gpu_ms_median"] <= 0 or row["first_contact_n"] <= 0
                        or sum(row["first_contact_new_by_step"]) != row["first_contact_n"]):
                    raise ValueError(f"{arm}, round {number}: invalid stride, timing or denominator")
                rows[row["scene"]][arm].append(row)
    if len(devices) != 1:
        raise ValueError("Metal device changed between runs")
    report = ["# Closest-remaining vs. selective secondary VT refinement", "",
              f"Metal device: {devices.pop()}. Four order-balanced rounds, hash stride 2, three timing passes per invocation.",
              "A is the closest-remaining control. B is PR #32. Both apply the same existence gate to their own pre-refinement Top-4.",
              "The gate and three edge-neighbor visits per selected seed agree for identical states. Different chosen seeds can change later states and gate activations.",
              "GPU time includes the whole ST-kNN command buffer; actual expansion counts were not instrumented.",
              "Cells give medians [minimum, maximum]. Differences are B minus A and recall differences are percentage points.", ""]
    metrics = ("first_contact_vt_same_frame", "first_contact_vt_within_1", "vt_crit", "ee_crit", "vt_top4",
               "ee_top4", "gpu_ms_median", "gpu_ms_min", "avg_vt_pairs", "avg_ee_pairs", "invalid")
    for scene, arms in rows.items():
        all_rows = arms[ARMS[0]] + arms[ARMS[1]]
        for field in ("input_checksum", "first_contact_n", "first_contact_new_by_step"):
            if len({json.dumps(r[field]) for r in all_rows}) != 1:
                raise ValueError(f"{scene}: inconsistent {field}")
        first = all_rows[0]
        report.extend([f"## {scene}", "", f"First-contact denominator {first['first_contact_n']:,}. Frame checksum {first['input_checksum']!r}.",
                       "", "| Metric | A: nearest gated | B: selective | Median B − median A | Paired B − A in round order |",
                       "|---|---:|---:|---:|---:|"])
        for key in metrics:
            a, b = [[r[key] for r in arms[arm]] for arm in ARMS]
            digits = 3 if key.startswith("gpu") else (0 if key == "invalid" else 2)
            def format_arm(values):
                return f"{statistics.median(values):.{digits}f} [{min(values):.{digits}f}, {max(values):.{digits}f}]"
            paired = ", ".join(f"{y-x:+.{digits}f}" for x, y in zip(a, b))
            difference = statistics.median(b) - statistics.median(a)
            report.append(f"| {key} | {format_arm(a)} | {format_arm(b)} | {difference:+.{digits}f} | {paired} |")
        report.append("")
    (out / "summary.md").write_text("\n".join(report) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--harness", type=Path, default=HERE.parent / "fcd_ab_main.swift")
    parser.add_argument("--after", type=Path, help="Wait for this preceding job's summary before building or measuring")
    args = parser.parse_args()
    repo, out = args.repo.resolve(), args.output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(p.name != "cuda-host-check.log" for p in out.iterdir()):
        raise ValueError("Use a fresh output directory")
    changed = subprocess.check_output(["git", "diff", "--name-only", BASE, PR32], cwd=repo, text=True).splitlines()
    if sorted(changed) != sorted((METAL, CUDA)):
        raise ValueError("Unexpected additional files in selective engine revision")
    def official(name):
        return subprocess.check_output(["git", "show", f"{BASE}:Sources/fcd-bench/{name}"], cwd=repo)
    scenes, marker, _ = official("main.swift").partition(b"\nstruct AlgoScore {")
    if not marker:
        raise ValueError("Cannot extract baseline scenes")
    shutil.copyfile(args.harness, out / "fcd_ab_main.swift")
    for name in ("nearest-gated.patch", "run_matched.py"):
        shutil.copyfile(HERE / name, out / name)
    harness = {"Oracle.swift": official("Oracle.swift"), "Scenes.swift": scenes + b"\n",
               "main.swift": (out / "fcd_ab_main.swift").read_bytes()}
    manifest = {"base": BASE, "selective": PR32, "control_patch_sha256": digest(out / "nearest-gated.patch"),
                "scenes": SCENES, "round_order": ORDERS, "discarded_warmup": ARMS, "hash_stride": 2,
                "timing_passes": 3, "macOS": platform.mac_ver()[0],
                "swift": subprocess.check_output(["swift", "--version"], text=True).strip(),
                "after": args.after.name if args.after else None, "arms": {}}
    def save():
        (out / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    save()
    if args.after:
        print(f"Waiting for {args.after}", flush=True)
        while not args.after.is_file() or not args.after.stat().st_size:
            time.sleep(10)
    with tempfile.TemporaryDirectory(prefix="fcd-matched-frontier-") as tmp:
        root = Path(tmp)
        for arm in ARMS:
            manifest["arms"][arm] = build(arm, root / arm, out, repo, harness)
            save()
            print("Built", arm, flush=True)
        for field in ("oracle_sha256", "scenes_sha256", "harness_sha256"):
            if manifest["arms"][ARMS[0]][field] != manifest["arms"][ARMS[1]][field]:
                raise ValueError("Mismatched " + field)
        if manifest["arms"][ARMS[0]]["metal_sha256"] == manifest["arms"][ARMS[1]]["metal_sha256"]:
            raise ValueError("Identical Metal shaders in both arms")
        for arm in ARMS:
            run(arm, "warm", root / arm, out)
        for number, order in enumerate(ORDERS, 1):
            for arm in order:
                run(arm, f"round-{number}", root / arm, out)
    summarize(out)
    print("Finished", out, flush=True)


if __name__ == "__main__":
    main()
