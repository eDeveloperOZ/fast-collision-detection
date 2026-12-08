"""Confirm one screened arm against its baseline using their recorded release binaries."""

import argparse
import json
import shutil
from pathlib import Path
import sys

sys.dont_write_bytecode = True
from screen_temporal import ARMS, BASE, SCENES, sha, run_one, summarize, write_json


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--screen", type=Path, required=True)
    parser.add_argument("--candidate", choices=ARMS[1:], required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    manifest = json.loads((args.screen / "manifest.json").read_text())
    if manifest["base"] != BASE or manifest["scenes"] != list(SCENES):
        raise ValueError("The supplied screen uses a different revision or scenes")
    arms = ("baseline", args.candidate)
    sources = args.screen.resolve() / manifest["scratch"]
    for arm in arms:
        release = sources / arm / ".build/release"
        expected = manifest["arms"][arm]
        bundled, = release.glob("*.bundle/**/StKnn.metal")
        if expected["binary_sha256"] != sha(release / "fcd-bench") or expected["shader_sha256"] != sha(bundled):
            raise ValueError("Binary or Metal shader changed since screening in " + arm)
    dest = args.output.resolve()
    dest.mkdir(parents=True, exist_ok=False)
    order = [arms, arms[::-1], arms[::-1], arms]
    record = {**manifest, "arms": {arm: manifest["arms"][arm] for arm in arms},
              "arm_labels": dict(zip("AB", arms)), "round_order": ["AB", "BA", "BA", "AB"],
              "screen_manifest_sha256": sha(args.screen / "manifest.json")}
    write_json(dest / "manifest.json", record)
    shutil.copyfile(__file__, dest / "confirm_temporal.py")
    shutil.copyfile(Path(__file__).with_name("screen_temporal.py"), dest / "screen_temporal.py")
    for arm in arms:
        run_one(arm, "warm", sources / arm, dest)
    for i, pair in enumerate(order, 1):
        for arm in pair:
            run_one(arm, f"round-{i}", sources / arm, dest)
    summarize(dest, arms, len(order))
    print("Finished", dest, flush=True)


if __name__ == "__main__":
    main()
