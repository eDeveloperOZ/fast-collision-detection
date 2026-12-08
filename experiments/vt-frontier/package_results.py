"""Export measured rounds to a compressed CSV or regenerate medians from that CSV."""

import argparse
import csv
import gzip
import hashlib
import io
import json
import math
import statistics
from itertools import groupby
from pathlib import Path

from run_native import ARMS, BASE, ORDERS, SCENES


HISTORY = {
    "original": ("f116673327e8afec509e4ed294eda9ba365c8405", "5e5dd83d83ab08fd2d39ffe9181815db8419b825"),
    "pr31": ("001cf6be3864d2fb2f88cb1a362ecf082c5d21a4", "68e1c9dd7abe18fc5b0202207d9e80514d20749b"),
}
IDENTITY = ("experiment", "base_commit", "engine_commit", "patch_sha256", "arm", "round", "position", "device")
MEASURES = ("scene", "hash_stride", "input_checksum", "first_contact_n", "first_contact_vt_same_frame",
            "first_contact_vt_within_1", "vt_crit", "ee_crit", "vt_top4", "ee_top4", "gpu_ms_median",
            "gpu_ms_min", "avg_vt_pairs", "avg_ee_pairs", "invalid", "first_contact_new_by_step",
            "first_contact_hit_by_step", "gpu_ms_frames")


def runs(directory, experiment):
    if experiment in HISTORY:
        base, head = HISTORY[experiment]
        metadata = dict(line.split(":", 1) for line in (directory / "env.txt").read_text().splitlines() if ":" in line)
        if (metadata["baseline"].strip(), metadata["candidate"].strip()) != (base, head):
            raise ValueError(f"{experiment}: recorded revisions differ from the pinned pair")
        for number in range(1, 9):
            order = ("base", "cand") if number % 2 else ("cand", "base")
            for position, side in enumerate(order, 1):
                name, sha = ("baseline", base) if side == "base" else ("candidate", head)
                yield (experiment, base, sha, "", name, number, position), directory / f"{side}_{number}.json"
    else:
        manifest = json.loads((directory / "manifest.json").read_text())
        expected = dict(zip("ABCD", ARMS))
        if (manifest["base"] != BASE or manifest["arm_labels"] != expected
                or tuple(manifest["round_order"]) != ORDERS or tuple(manifest["scenes"]) != SCENES
                or manifest["timing_passes"] != 3 or manifest["hash_stride"] != 2):
            raise ValueError("Four-arm manifest differs from the pinned experiment")
        for number, order in enumerate(ORDERS, 1):
            for position, label in enumerate(order, 1):
                arm = expected[label]
                patch = manifest["arms"][arm].get("patch_sha256", "")
                if arm != "baseline":
                    measured = hashlib.sha256((directory / f"{arm}.patch").read_bytes()).hexdigest()
                    bundled = hashlib.sha256(Path(__file__).with_name(f"{arm}.patch").read_bytes()).hexdigest()
                    if measured != patch or bundled != patch:
                        raise ValueError(f"{arm}: patch digest differs from the manifest")
                yield (experiment, BASE, BASE, patch, arm, number, position), directory / f"round-{number}-{arm}.json"


def rows_for(directory, experiment):
    inputs = {}
    devices = set()
    for identity, path in runs(directory, experiment):
        payload = json.loads(path.read_text())
        devices.add(payload["device"])
        rows = payload["results"]
        if len(devices) != 1 or sorted(r["scene"] for r in rows) != sorted(SCENES):
            raise ValueError(f"{path.name}: unexpected scenes or device")
        for row in rows:
            if set(row) != set(MEASURES):
                raise ValueError(f"{path.name}: unexpected metric schema")
            new = row["first_contact_new_by_step"]
            hit = row["first_contact_hit_by_step"]
            ms = row["gpu_ms_frames"]
            n = row["first_contact_n"]
            if (n <= 0 or sum(new) != n or len(new) != len(hit)
                    or any(h < 0 or h > m for h, m in zip(hit, new))
                    or not math.isclose(100 * sum(hit) / n, row["first_contact_vt_same_frame"])
                    or row["hash_stride"] != 2 or not ms or min(ms) <= 0
                    or not math.isclose(statistics.median(ms), row["gpu_ms_median"])
                    or not math.isclose(min(ms), row["gpu_ms_min"])):
                raise ValueError(f"{path.name}: inconsistent counts, timing or stride")
            sizes = (row["input_checksum"], n, new)
            if inputs.setdefault(row["scene"], sizes) != sizes:
                raise ValueError(f"{path.name}: input checksum or oracle population differs")
            fields = {k: json.dumps(v, separators=(",", ":")) if isinstance(v, list) else v for k, v in row.items()}
            yield {**dict(zip(IDENTITY, (*identity, payload["device"]))), **fields}


def export(path, rows):
    # Validate the entire data set before creating the archive.
    rows = list(rows)
    with path.open("xb") as file:
        with gzip.GzipFile(filename="", mode="wb", fileobj=file, mtime=0) as compressed:
            with io.TextIOWrapper(compressed, encoding="utf-8", newline="") as stream:
                writer = csv.DictWriter(stream, fieldnames=IDENTITY + MEASURES, lineterminator="\n")
                writer.writeheader()
                writer.writerows(rows)
    print(f"Wrote {len(rows)} rows to {path.name}")


def summarize(path):
    with gzip.open(path, "rt", encoding="utf-8", newline="") as stream:
        rows = list(csv.DictReader(stream))
    def key(row):
        return row["experiment"], row["scene"], row["arm"]
    print("| Experiment | Scene | Arm | Same-frame VT (%) | Critical VT (%) | EE Top-4 (%) | GPU ms/frame | Max invalid |")
    print("|---|---|---|---:|---:|---:|---:|---:|")
    for tags, records in groupby(sorted(rows, key=key), key=key):
        group = list(records)
        if sorted(int(r["round"]) for r in group) != list(range(1, 9)):
            raise ValueError(f"{tags}: expected one observation in each of eight rounds")
        metrics = ["first_contact_vt_same_frame", "vt_crit", "ee_top4", "gpu_ms_median"]
        cells = [f"{statistics.median(float(r[k]) for r in group):.{digits}f}"
                 for k, digits in zip(metrics, (2, 2, 2, 3))]
        print("| " + " | ".join((*tags, *cells, str(max(int(r["invalid"]) for r in group)))) + " |")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    history = commands.add_parser("historical", help="pack the two historical comparisons")
    history.add_argument("original", type=Path)
    history.add_argument("pr31", type=Path)
    history.add_argument("output", type=Path)
    controls = commands.add_parser("controls", help="pack the complete four-arm experiment")
    controls.add_argument("directory", type=Path)
    controls.add_argument("output", type=Path)
    summary = commands.add_parser("summary", help="display medians from a packed CSV")
    summary.add_argument("archive", type=Path)
    args = parser.parse_args()
    if args.command == "historical":
        export(args.output, [*rows_for(args.original, "original"), *rows_for(args.pr31, "pr31")])
    elif args.command == "controls":
        export(args.output, rows_for(args.directory, "post31"))
    else:
        summarize(args.archive)


if __name__ == "__main__":
    main()
