"""Validate and summarize the six paired U3 Metal runs. Uses only the standard library."""

import argparse
import json
import math
import re
from pathlib import Path
from statistics import median


ROUNDS = 6
SCENE = "U3_32K_4Layer_Pleats"
ARMS = ("main", "pr32")
QUALITY = (
    "first_contact_vt_same_frame", "first_contact_vt_within_1",
    "vt_crit", "ee_crit", "vt_top4", "ee_top4",
)


def check(ok, message):
    if not ok:
        raise ValueError(message)


def popcount(mask):
    # Also supports the Python 3.9 shipped with Apple's command line tools.
    return bin(mask).count("1")


def validate_run(directory, tag):
    obj = json.loads((directory / (tag + ".json")).read_text())
    check(len(obj["results"]) == 1, tag + " must contain exactly one scene")
    row = obj["results"][0]
    check(row["scene"] == SCENE and row["hash_stride"] == 2, tag + " unexpected scene or stride")
    check(row["invalid"] == 0, tag + " emitted invalid pairs")
    check(re.fullmatch(r"[a-f0-9]{64}", row["key_order_sha256"]) is not None,
          tag + " invalid digest for the ordered oracle keys")
    check(math.isfinite(row["input_checksum"]), tag + " invalid input checksum")
    check(all(math.isfinite(row[f]) and 0 <= row[f] <= 100 for f in QUALITY),
          tag + " invalid quality metric")
    times = row["gpu_ms_frames"]
    check(len(times) == 60 and all(math.isfinite(t) and t > 0 for t in times),
          tag + " expected 60 positive GPU frame times")
    check(math.isclose(median(times), row["gpu_ms_median"], rel_tol=1e-9),
          tag + " GPU median does not match frame samples")
    total = row["first_contact_n"]
    new = row["first_contact_new_by_step"]
    hits = row["first_contact_hit_by_step"]
    check(total > 0 and len(new) == len(hits) == 24 and sum(new) == total,
          tag + " invalid first-contact denominators")
    check(all(0 <= h <= n for h, n in zip(hits, new)), tag + " invalid per-step hits")
    hit0, hit1 = row["first_contact_hit0"], row["first_contact_hit1"]
    check(sum(hits) == hit0 and 0 <= hit0 <= hit1 <= total, tag + " invalid hit counts")
    for i, (hit, field) in enumerate(zip((hit0, hit1), QUALITY[:2])):
        check(total - hit == row["first_contact_miss" + str(i)], tag + " invalid miss counts")
        check(math.isclose(100 * hit / total, row[field], rel_tol=1e-9, abs_tol=1e-9),
              tag + " recall does not match hit counts")
    packed = (directory / (tag + ".bits")).read_bytes()
    check(len(packed) == (total + 7) // 8, tag + " wrong packed bit length")
    mask = int.from_bytes(packed, byteorder="little")
    check(mask.bit_length() <= total and popcount(mask) == hit0, tag + " bad padding or bit count")
    pos = 0
    for n, h in zip(new, hits):
        step = (mask >> pos) & ((1 << n) - 1)
        check(popcount(step) == h, tag + " packed hits disagree with per-step counts")
        pos += n
    return row, mask, obj["device"]


def med_range(values, digits):
    return (f"{median(values):,.{digits}f} "
            f"[{min(values):,.{digits}f}, {max(values):,.{digits}f}]")


def summarize(directory):
    manifest = json.loads((directory / "manifest.json").read_text())
    orders = manifest["order"]
    check(len(orders) == ROUNDS and orders.count("AB") == orders.count("BA") == 3,
          "Expected six paired rounds with three of each order")
    paired = []
    identity = None
    for number in range(1, ROUNDS + 1):
        pair = []
        for arm in ARMS:
            row, mask, device = validate_run(directory, f"round-{number}-{arm}")
            current = (row["input_checksum"], row["first_contact_n"], row["first_contact_new_by_step"],
                       row["key_order_sha256"], device)
            if identity is None:
                identity = current
            check(current == identity, f"Inputs, oracle denominators, or device differed in round {number}")
            pair.append((row, mask))
        paired.append(pair)

    checksum, total, _, key_digest, device = identity
    lines = [
        "# U3 four-layer pleats on " + device, "",
        f"The comparison uses main `{manifest['base']}` and the change from PR #32 "
        f"at `{manifest['pr_head']}` (merge base `{manifest['merge_base']}`). "
        "Both engines received the same folded 32,400-vertex sheet over 25 frames at hash stride 2.",
        "",
        f"The exact CPU oracle identified {total:,} newly critical vertex–triangle keys after frame zero "
        f"in every run. Input checksum: `{checksum!r}`. All twelve runs emitted zero invalid pairs.",
        f"The ordered oracle-key sequence has SHA-256 `{key_digest}` in every run.",
        "",
        "## Results", "",
        "Cells give the median across six runs and the observed [minimum, maximum]. "
        "The delta is the PR median minus the main median. Recall deltas are percentage points.",
        "",
        "| Metric | Main | PR #32 | Delta |", "|---|---:|---:|---:|",
    ]
    metrics = [
        ("first_contact_miss0", "Same-frame VT misses", 1),
        ("first_contact_vt_same_frame", "Same-frame VT recall (%)", 3),
        ("first_contact_miss1", "VT misses by the following frame", 1),
        ("first_contact_vt_within_1", "VT recall by the following frame (%)", 3),
        ("gpu_ms_median", "GPU ms/frame", 3),
        ("vt_crit", "VT critical recall (%)", 3),
        ("ee_crit", "EE critical recall (%)", 3),
        ("vt_top4", "VT Top-4 recall (%)", 3),
        ("ee_top4", "EE Top-4 recall (%)", 3),
    ]
    for key, label, digits in metrics:
        a, b = ([pair[i][0][key] for pair in paired] for i in (0, 1))
        lines.append(f"| {label} | {med_range(a, digits)} | {med_range(b, digits)} "
                     f"| {median(b) - median(a):+,.{digits}f} |")

    lines.extend(["", "## Paired runs", "",
                  "A is main and B is the PR candidate. GPU time in each arm is the median "
                  "of 60 timed frames (frames 5–24 of each of three passes after warm-up).",
                  "", "| Round | Order | Main misses | PR misses | Main GPU ms | PR GPU ms "
                  "| GPU change | PR-only hits | Main-only hits | Net fewer misses |",
                  "|---:|:---:|---:|---:|---:|---:|---:|---:|---:|---:|"])
    gains, reductions, gpu_pcts, gpu_deltas = [], [], [], []
    all_main, all_pr = (1 << total) - 1, (1 << total) - 1
    any_main, any_pr = 0, 0
    for number, ((a, am), (b, bm)) in enumerate(paired, 1):
        pr_only, main_only = popcount(bm & ~am), popcount(am & ~bm)
        gain = a["first_contact_miss0"] - b["first_contact_miss0"]
        check(gain == pr_only - main_only, "Pair identities disagree with net difference")
        check(a["first_contact_miss0"] > 0, "Baseline miss denominator is zero")
        t_a, t_b = a["gpu_ms_median"], b["gpu_ms_median"]
        dt = t_b - t_a
        pct = 100 * dt / t_a
        lines.append(f"| {number} | {orders[number - 1]} | {a['first_contact_miss0']:,} "
                     f"| {b['first_contact_miss0']:,} | {t_a:.3f} | {t_b:.3f} "
                     f"| {pct:+.2f}% | {pr_only:,} | {main_only:,} | {gain:+,} |")
        gains.append(gain)
        reductions.append(100 * gain / a["first_contact_miss0"])
        gpu_deltas.append(dt)
        gpu_pcts.append(pct)
        all_main &= am
        any_main |= am
        all_pr &= bm
        any_pr |= bm

    lines.extend(["", f"The paired net reduction in same-frame misses was {med_range(gains, 1)} "
                  f"keys, or {med_range(reductions, 2)}% of each paired baseline's misses. "
                  f"The paired change in GPU time was {med_range(gpu_deltas, 3)} ms "
                  f"({med_range(gpu_pcts, 2)}%).", "",
                  f"Across all six pairs, {popcount(all_pr & ~any_main):,} oracle keys were matched "
                  f"on the first critical frame in every PR run and in zero main runs. "
                  f"{popcount(all_main & ~any_pr):,} keys met the reverse condition.", "",
                  "## Interpretation", "",
                  "First contact is the first frame after frame zero when a key enters the oracle's "
                  "critical VT Top-4. A hit can come from any member of that key's distance-tie group. "
                  "The paired columns compare these same oracle keys at the same frames. They do not "
                  "identify the first physical distance-threshold crossing of every individual pair. "
                  "The following-frame metric has no look-ahead for the final frame.",
                  "",
                  "Critical and Top-4 recall use the three-frame windows ending at steps 15, 20 and 24. "
                  "The GPU timing covers the detection command buffer. CPU scoring and end-to-end "
                  "application time are outside the timing window. The six paired comparisons repeat "
                  "one stress scene on one M1; their ranges describe run-to-run variability.", ""])
    return "\n".join(lines)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, nargs="?", default=Path(__file__).resolve().parent)
    directory = parser.parse_args().directory
    (directory / "summary.md").write_text(summarize(directory))
