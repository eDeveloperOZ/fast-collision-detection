"""Screen temporal ST-kNN controls against Suite v3 on Apple Silicon. Requires Python 3.9+."""

import argparse
import hashlib
import json
import platform
import shutil
import subprocess
import time
from pathlib import Path
from statistics import median


BASE = "831696c6dd470eb69295e724fd0ea81779831c4a"
ARMS = ("baseline", "reuse-duplicate", "offhash-two", "offhash-two-neighbors")
ORDERS = ("ABDC", "CDBA")
SCENES = ("32K Single-Layer Fold", "32K Two-Layer Shear", "10K Unstructured Fold", "Coarse-on-Fine Contact")
SHADER = Path("Sources/FastCollision/Resources/StKnn.metal")


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def output(*args, cwd=None):
    return subprocess.check_output(args, cwd=cwd, text=True).strip()


def write_json(path, data):
    path.write_text(json.dumps(data, indent=2) + "\n")


def build(arm, source, args):
    source.mkdir()
    archive = subprocess.check_output(["git", "-C", args.repo, "archive", BASE])
    subprocess.run(["tar", "-xf", "-", "-C", source], input=archive, check=True)
    identity = {}
    if arm != "baseline":
        patch = args.output / (arm + ".patch")
        shutil.copyfile(args.controls / patch.name, patch)
        with patch.open("rb") as handle:
            subprocess.run(["patch", "-p1", "-F", "0"], stdin=handle, cwd=source, check=True)
        identity["patch_sha256"] = sha(patch)

    # Reuse the benchmark target in each throwaway build with the same external driver.
    target = source / "Sources/fcd-bench"
    official = (target / "main.swift").read_text()
    marker = "struct AlgoScore"
    if official.count("\n" + marker) != 1:
        raise RuntimeError("Could not locate the end of the pinned scene definitions")
    (target / "Scenes.swift").write_text(official.split("\n" + marker)[0] + "\n")
    shutil.copyfile(args.output / "fcd_ab_main.swift", target / "main.swift")
    with (args.output / ("build-" + arm + ".log")).open("w") as log:
        subprocess.run(["swift", "build", "-c", "release", "--product", "fcd-bench"],
                       cwd=source, stdout=log, stderr=subprocess.STDOUT, check=True)
    release = source / ".build/release"
    bundled = list(release.glob("*.bundle/**/StKnn.metal"))
    if len(bundled) != 1 or sha(bundled[0]) != sha(source / SHADER):
        raise RuntimeError("Bundled shader does not match the " + arm + " source")
    identity.update({
        "shader_sha256": sha(bundled[0]), "binary_sha256": sha(release / "fcd-bench"),
        "oracle_sha256": sha(target / "Oracle.swift"), "scenes_sha256": sha(target / "Scenes.swift"),
        "harness_sha256": sha(target / "main.swift"),
    })
    print("Built", arm, flush=True)
    return identity


def run_one(arm, tag, source, dest):
    raw = dest / (tag + "-" + arm + ".json")
    with raw.with_suffix(".log").open("w") as log:
        subprocess.run([source / ".build/release/fcd-bench", "--json", raw, "--scenes",
                        ",".join(SCENES), "--hash-stride", "2", "--timing-passes", "3"],
                       cwd=source, stdout=log, stderr=subprocess.STDOUT, check=True)
    result = json.loads(raw.read_text())
    if {r["scene"] for r in result["results"]} != set(SCENES):
        raise RuntimeError("Unexpected scenes in " + raw.name)
    for row in result["results"]:
        if row["hash_stride"] != 2 or row["first_contact_n"] <= 0 or row["gpu_ms_median"] <= 0:
            raise RuntimeError("Invalid benchmark result in " + raw.name)
    print("Completed", tag, arm, flush=True)


def summarize(dest, arms=ARMS, rounds=len(ORDERS)):
    rows = {arm: {} for arm in arms}
    for arm in arms:
        for i in range(rounds):
            result = json.loads((dest / f"round-{i+1}-{arm}.json").read_text())
            for row in result["results"]:
                rows[arm].setdefault(row["scene"], []).append(row)
    lines = ["# Suite v3 temporal-pull comparison", "",
             f"Median across {rounds} rounds per arm. Ranges are the observed minimum and maximum.",
             "Timing measures the GPU command buffer. Input checksums and oracle first-contact denominators match across all runs.", ""]
    metrics = ("first_contact_vt_same_frame", "first_contact_vt_within_1", "vt_crit", "ee_crit",
               "vt_top4", "ee_top4", "gpu_ms_median", "gpu_ms_min", "avg_vt_pairs", "avg_ee_pairs", "invalid")
    for scene in SCENES:
        scene_rows = [r for arm in arms for r in rows[arm][scene]]
        for field in ("input_checksum", "first_contact_n", "first_contact_new_by_step"):
            if len({json.dumps(r[field]) for r in scene_rows}) != 1:
                raise RuntimeError("Inconsistent " + field + " for " + scene)
        lines.extend(["## " + scene, "", f"Oracle first contacts per run: {scene_rows[0]['first_contact_n']:,}.",
                      "", "| Metric | " + " | ".join(arms) + " |", "|---|" + "---:|" * len(arms)])
        for metric in metrics:
            cells = []
            for arm in arms:
                values = [r[metric] for r in rows[arm][scene]]
                digits = 3 if metric.startswith("gpu") else (0 if metric == "invalid" else 2)
                cells.append(f"{median(values):.{digits}f} [{min(values):.{digits}f}, {max(values):.{digits}f}]")
            lines.append("| " + metric + " | " + " | ".join(cells) + " |")
        lines.append("")
    (dest / "summary.md").write_text("\n".join(lines) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", required=True, type=Path)
    parser.add_argument("--harness", type=Path, default=Path(__file__).resolve().parent.parent / "fcd_ab_main.swift")
    parser.add_argument("--output", required=True, type=Path, help="New result directory")
    parser.add_argument("--controls", type=Path, default=Path(__file__).resolve().parent)
    parser.add_argument("--after", type=Path, help="Wait for this benchmark completion file before using the GPU")
    args = parser.parse_args()
    args.output = args.output.resolve()
    args.output.mkdir(parents=True, exist_ok=False)
    dirs = args.output / "builds"
    dirs.mkdir()
    shutil.copyfile(args.harness, args.output / "fcd_ab_main.swift")
    shutil.copyfile(__file__, args.output / "screen_temporal.py")
    manifest = {"base": output("git", "-C", args.repo, "rev-parse", BASE + "^{commit}"),
                "machine": output("sysctl", "-n", "machdep.cpu.brand_string"),
                "macOS": platform.mac_ver()[0], "swift": output("swift", "--version"),
                "hash_stride": 2, "timing_passes": 3, "scenes": SCENES, "scratch": "builds",
                "queued_after": args.after.name if args.after else None,
                "arm_labels": dict(zip("ABCD", ARMS)), "round_order": ORDERS, "arms": {}}
    write_json(args.output / "manifest.json", manifest)
    for arm in ARMS:
        manifest["arms"][arm] = build(arm, dirs / arm, args)
        write_json(args.output / "manifest.json", manifest)
    for key in ("harness_sha256", "oracle_sha256", "scenes_sha256"):
        if len({x[key] for x in manifest["arms"].values()}) != 1:
            raise RuntimeError("Mismatch for " + key)
    if len({x["shader_sha256"] for x in manifest["arms"].values()}) != len(ARMS):
        raise RuntimeError("Shader identities are not unique")
    if args.after:
        print("Waiting for previous benchmark", args.after, flush=True)
        while not args.after.is_file():
            time.sleep(5)
    for arm in ARMS:
        run_one(arm, "warm", dirs / arm, args.output)
    for index, order in enumerate(ORDERS, 1):
        for label in order:
            arm = manifest["arm_labels"][label]
            run_one(arm, f"round-{index}", dirs / arm, args.output)
    summarize(args.output)
    print("Finished", args.output, flush=True)


if __name__ == "__main__":
    main()
