"""Validate and package one completed temporal experiment for sharing. Uses only saved data."""

import argparse
import hashlib
import json
import re
import shutil
import tempfile
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

import score_temporal
import screen_temporal as screen

HERE = Path(__file__).resolve().parent
PRIVATE_PATH = re.compile(rb"/(?:Users|home|private/var|var/folders)/")


def digest(data):
    return hashlib.sha256(data).hexdigest()


def checked(data):
    if PRIVATE_PATH.search(data):
        raise ValueError("A file selected for publication contains a local path")
    return data


def strip_paths(value):
    if isinstance(value, dict):
        return {k: strip_paths(v) for k, v in value.items() if k not in ("scratch", "tree", "queued_after")}
    return value


def package(mode, source, dest):
    manifest = json.loads((source / "manifest.json").read_text())
    if manifest["base"] != screen.BASE:
        raise ValueError("Unexpected suite revision")
    files = []
    arms = tuple(manifest["arms"])
    for arm in arms:
        if arm != "baseline":
            expected = manifest["patch_sha256"] if mode == "official" else manifest["arms"][arm]["patch_sha256"]
            if digest((HERE / (arm + ".patch")).read_bytes()) != expected:
                raise ValueError("Patch identity mismatch for " + arm)
    if mode == "official":
        baseline, candidate = ("baseline", next(arm for arm in arms if arm != "baseline"))
        order = (baseline, candidate, candidate, baseline)
        if list(order) != manifest["order"] or len(arms) != 2:
            raise ValueError("Expected official ABBA order")
        if manifest["arms"][baseline]["bench_sources"] != manifest["arms"][candidate]["bench_sources"]:
            raise ValueError("Official benchmark sources differ")
        scores = {baseline: [], candidate: []}
        for number, arm in enumerate(order, 1):
            stem = f"{number}-{arm}"
            raw = json.loads((source / (stem + ".json")).read_text())
            if stem not in manifest["runs"] or len(raw["summary"]) != 5 or len({s["name"] for s in raw["scenes"]}) != 12:
                raise ValueError("Incomplete official scoreboard " + stem)
            scores[arm].append(raw)
            files.extend([stem + ".json", stem + ".md"])
        score_temporal.summarize(scores, (baseline, candidate), dest)
        driver = "score_temporal.py"
    else:
        rounds = 2 if mode == "screen" else 4
        order = list(screen.ORDERS) if mode == "screen" else ["AB", "BA", "BA", "AB"]
        arms = tuple(manifest["arm_labels"][label] for label in sorted(manifest["arm_labels"]))
        if (manifest["round_order"] != order or manifest["scenes"] != list(screen.SCENES)
                or manifest["hash_stride"] != 2 or manifest["timing_passes"] != 3
                or (mode == "screen" and arms != screen.ARMS) or (mode == "confirmation" and len(arms) != 2)):
            raise ValueError("Unexpected arm order, rounds, scenes or sampling settings")
        for field in ("oracle_sha256", "scenes_sha256", "harness_sha256"):
            if len({manifest["arms"][arm][field] for arm in arms}) != 1:
                raise ValueError("Measurement input mismatch: " + field)
        if manifest["arms"][arms[0]]["harness_sha256"] != digest((HERE.parent / "fcd_ab_main.swift").read_bytes()):
            raise ValueError("Unexpected Swift harness hash")
        for tag in ["warm", *(f"round-{i}" for i in range(1, rounds + 1))]:
            for arm in arms:
                name = f"{tag}-{arm}.json"
                payload = json.loads((source / name).read_text())
                if payload["device"] != manifest["machine"] or sorted(row["scene"] for row in payload["results"]) != sorted(screen.SCENES):
                    raise ValueError("Mismatched scene or device in " + name)
                files.append(name)
        with tempfile.TemporaryDirectory() as work:
            scratch = Path(work)
            for name in files:
                (scratch / name).write_bytes((source / name).read_bytes())
            screen.summarize(scratch, arms, rounds)
            shutil.copyfile(scratch / "summary.md", dest / "summary.md")
        driver = "screen_temporal.py" if mode == "screen" else "confirm_temporal.py"
    if (dest / "summary.md").read_bytes() != (source / "summary.md").read_bytes():
        raise ValueError("Regenerated summary differs from source")
    public = strip_paths(manifest)
    public["measured_driver_sha256"] = digest((source / driver).read_bytes())
    public["published_driver_sha256"] = digest((HERE / driver).read_bytes())
    public["record_sha256"] = {name: digest((source / name).read_bytes()) for name in files}
    (dest / "manifest.json").write_text(json.dumps(public, indent=2) + "\n")
    with ZipFile(dest / "raw.zip", "w") as archive:
        for name in sorted(files):
            info = ZipInfo(name)
            info.compress_type = ZIP_DEFLATED
            archive.writestr(info, checked((source / name).read_bytes()))
    hashes = []
    for name in ("manifest.json", "raw.zip", "summary.md"):
        data = (dest / name).read_bytes()
        if name != "raw.zip":
            checked(data)
        hashes.append(f"{digest(data)}  {name}")
    (dest / "SHA256SUMS").write_text("\n".join(hashes) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("screen", "confirmation", "official"))
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path, help="New directory for the summary, raw data, manifest and checksums")
    args = parser.parse_args()
    if args.output.exists():
        parser.error("output directory must be new")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=args.output.parent) as tmp:
        stage = Path(tmp) / "package"
        stage.mkdir()
        package(args.mode, args.source, stage)
        stage.rename(args.output)


if __name__ == "__main__":
    main()
