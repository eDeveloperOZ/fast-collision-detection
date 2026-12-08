"""Compare the isolated PR 32 change with upstream on a native Apple GPU."""
import argparse
import hashlib
import json
import platform
import shutil
import subprocess
import tempfile
from pathlib import Path


BASE = "cd62d736f5518a1cd57d53a6ecc8ad3694ea9a1f"
PR_HEAD = "96e6981c6ac87d4a863e79bb042d3997185d2e73"
ORDER = ["AB", "BA", "BA", "AB", "AB", "BA"]
SCENE = "U3_32K_4Layer_Pleats"
SOURCE = Path(__file__).resolve().parent
SHADER = Path("Sources/FastCollision/Resources/StKnn.metal")


def output(*cmd):
    return subprocess.check_output(cmd, text=True).strip()


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def build(repo, arm, root, dest):
    source = root / arm
    source.mkdir()
    archive = subprocess.check_output(["git", "-C", repo, "archive", BASE])
    subprocess.run(["tar", "-xf", "-", "-C", source], input=archive, check=True)
    if arm == "pr32":
        subprocess.run(["git", "apply", str(SOURCE / "pr32-on-main.patch")],
                       cwd=source, check=True)
    target = source / "Sources/fcd-bench"
    official = (target / "main.swift").read_text()
    marker = "\nstruct AlgoScore"
    if official.count(marker) != 1:
        raise ValueError("Cannot locate benchmark scoring section")
    (target / "Scenes.swift").write_text(official.split(marker)[0] + "\n")
    for filename in ["main.swift", "ExtraScenes.swift"]:
        shutil.copyfile(SOURCE / filename, target / filename)
    with (dest / f"build-{arm}.log").open("w") as log:
        subprocess.run(["swift", "build", "-c", "release", "--product", "fcd-bench"],
                       cwd=source, check=True, stdout=log, stderr=subprocess.STDOUT)
    release = source / ".build/release"
    bundled, = release.glob("*.bundle/**/StKnn.metal")
    if digest(bundled) != digest(source / SHADER):
        raise ValueError("Unmatched bundled Metal source")
    print("Built", arm, flush=True)
    return {"shader_sha256": digest(bundled), "binary_sha256": digest(release / "fcd-bench"),
            "oracle_sha256": digest(target / "Oracle.swift"),
            "stock_scenes_sha256": digest(target / "Scenes.swift")}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    repo, dest = args.repo.resolve(), args.out.resolve()
    dest.mkdir(parents=True, exist_ok=True)
    if any(dest.glob("round-*")) or (dest / "manifest.json").exists():
        raise SystemExit("Choose a new output directory to preserve the previous measurements")
    manifest = {"base": BASE, "pr_head": PR_HEAD,
                "merge_base": output("git", "-C", repo, "merge-base", BASE, PR_HEAD),
                "machine": output("sysctl", "-n", "machdep.cpu.brand_string"),
                "macOS": platform.mac_ver()[0], "swift": output("swift", "--version"),
                "order": ORDER, "arms": {}, "scene": SCENE, "hash_stride": 2, "timing_passes": 3,
                "files": {f: digest(SOURCE / f) for f in ("ExtraScenes.swift", "main.swift",
                           "fcd_ab_strat_main.swift", "pr32-on-main.patch", "run_u3.py")}}
    with tempfile.TemporaryDirectory(prefix="fcd-pr32-u3-") as temp:
        root = Path(temp)
        for arm in ("main", "pr32"):
            manifest["arms"][arm] = build(repo, arm, root, dest)
        a, b = manifest["arms"].values()
        if a["shader_sha256"] == b["shader_sha256"] or any(
                a[k] != b[k] for k in ("oracle_sha256", "stock_scenes_sha256")):
            raise ValueError("Unexpected source identity in release builds")
        (dest / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
        for i, order in enumerate(["AB"] + ORDER):
            for label in order:
                arm = {"A": "main", "B": "pr32"}[label]
                stem = f"round-{i}-{arm}" if i else f"warm-{arm}"
                print("Running", stem, flush=True)
                with (dest / (stem + ".log")).open("w") as log:
                    subprocess.run([root / arm / ".build/release/fcd-bench", "--json",
                                    dest / (stem + ".json"), "--scenes", SCENE, "--hash-stride", "2",
                                    "--timing-passes", "3"], cwd=root / arm, stdout=log,
                                   stderr=subprocess.STDOUT, check=True)
                print((dest / (stem + ".log")).read_text().strip(), flush=True)


if __name__ == "__main__":
    main()
