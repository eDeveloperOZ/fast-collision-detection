"""Rerun either historical two-arm comparison using its own baseline scenes and oracle."""

import argparse
import itertools
import platform
import shutil
import subprocess
import tempfile
from pathlib import Path

from package_results import HISTORY, export, rows_for
from run_native import SCENES, output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("experiment", choices=HISTORY)
    parser.add_argument("--repo", type=Path, default=Path.cwd())
    parser.add_argument("--output", type=Path, required=True, help="New output directory")
    args = parser.parse_args()
    repo = args.repo.resolve()
    dest = args.output.resolve()
    base, head = HISTORY[args.experiment]
    official = subprocess.check_output(["git", "show", f"{base}:Sources/fcd-bench/main.swift"], cwd=repo)
    scenes, marker, _ = official.partition(b"\nstruct AlgoScore {")
    if not marker:
        raise ValueError("Cannot locate the end of the official scene definitions")
    oracle = subprocess.check_output(["git", "show", f"{base}:Sources/fcd-bench/Oracle.swift"], cwd=repo)
    dest.mkdir(parents=True, exist_ok=False)
    device = output("sysctl", "-n", "machdep.cpu.brand_string")
    swift = output("swift", "--version").splitlines()[0]
    (dest / "env.txt").write_text(f"baseline: {base}\ncandidate: {head}\n"
                                  f"machine: {device} | macOS {platform.mac_ver()[0]} | {swift}\n"
                                  f"scenes: {','.join(SCENES)} | hashStride: 2 | rounds: 8\n")
    with tempfile.TemporaryDirectory(prefix="fcd-historical-") as scratch:
        for side, ref in (("base", base), ("cand", head)):
            tree = Path(scratch) / side
            tree.mkdir()
            archive = subprocess.check_output(["git", "archive", ref], cwd=repo)
            subprocess.run(["tar", "-xf", "-"], cwd=tree, input=archive, check=True)
            target = tree / "Sources/fcd-bench"
            (target / "Oracle.swift").write_bytes(oracle)
            (target / "Scenes.swift").write_bytes(scenes + b"\n")
            shutil.copyfile(Path(__file__).with_name("fcd_ab_main.swift"), target / "main.swift")
            with (dest / f"build_{side}.log").open("w") as log:
                subprocess.run(["swift", "build", "-c", "release", "--product", "fcd-bench"],
                               cwd=tree, stdout=log, stderr=subprocess.STDOUT, check=True)
        warmups = [("base", "warm_base"), ("cand", "warm_cand")]
        rounds = ((side, f"{side}_{r}") for r in range(1, 9)
                  for side in (("base", "cand") if r % 2 else ("cand", "base")))
        for side, tag in itertools.chain(warmups, rounds):
            tree = Path(scratch) / side
            with (dest / f"{tag}.log").open("w") as log:
                subprocess.run([tree / ".build/release/fcd-bench", "--json", dest / f"{tag}.json",
                                "--scenes", ",".join(SCENES), "--hash-stride", "2", "--timing-passes", "3"],
                               cwd=tree, stdout=log, stderr=subprocess.STDOUT, check=True)
            print("Completed", tag, flush=True)
    export(dest / "rounds.csv.gz", rows_for(dest, args.experiment))


if __name__ == "__main__":
    main()
