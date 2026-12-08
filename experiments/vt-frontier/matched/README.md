# Which secondary VT seed contributes to early contact detection?

This comparison changes which face serves as the second seed for vertex–triangle (VT) refinement. On the 32K Single-Layer Fold, the selective rule raised same-frame first-contact recall from **86.48% to 99.33%** over the closest-remaining control. The paired gains were 12.77–12.90 percentage points across four rounds. On 32K Two-Layer Shear, same-frame recall fell from 97.32% to 96.75%. Shear recall by the following frame rose from 99.38% to 99.53%. The full table includes per-round differences, GPU timing and edge–edge results. [Measured results](summary.md)

## Comparison

Both arms choose the same primary from the pre-refinement Top-4. If the primary is local, expansion of a second seed requires a non-local candidate within the tracking radius. If the primary is non-local, a second expansion requires a candidate closer than half the query radius and outside the primary's stored four-face neighborhood.

| Arm | Choice when the gate opens | Source |
|---|---|---|
| A · closest remaining | Choose the closest valid face other than the primary, allowing either locality and any adjacency. | Base `f734bcd3d6a02b37133a4a647afb6b5d2f485245` plus [control patch](nearest-gated.patch) |
| B · selective | Choose the closest face that satisfies the criterion that opened the gate. | PR #32 at `32291fb7d93a3096bec90d8f5dec0fce6cf3bbf4` |

Both arms freeze the chosen seeds before expanding them. Each selected seed contributes three edge-adjacent faces. For identical candidate states, both arms activate the second expansion on the same condition. Their choices can change subsequent states, so actual numbers of secondary expansions may differ. The timing runs recorded whole ST-kNN command-buffer times. Their counters cover emitted pairs and validation failures.

Each arm had one discarded warm-up, then four measured invocations in paired orders **AB, BA, AB, BA** on an Apple M1. Both used stride 2 and the same two scene trajectories. Frame checksums, new first-contact populations at each step, and oracle, scene and harness source digests matched. See the [shared metric definitions](../README.md#metric-definitions) for timing, oracle ties and the first-contact denominator. The [manifest](manifest.json) records the engine, kernel, harness and toolchain identities.

## Reproduce

From this directory, set `FCD_REPO` to a local FastCollision checkout with both pinned commits. The runner compiles fresh release builds, checks the packaged Metal shaders, runs on the local GPU and writes logs, JSON and the summary to a new results directory.

```sh
FCD_REPO=../../fast-collision-detection
python3 run_matched.py --repo "$FCD_REPO" --output results/matched
```

The [raw archive](raw-rounds.zip) contains the eight measured JSON files, the two warm-up JSON files, and the original runner used for the measurements. Each JSON contains both scenes and the per-frame timing samples. The runner beside this README defaults to the identical Swift harness one directory above. To regenerate the table from the archived observations on any machine with Python 3.9 or later, run these commands in this directory:

```sh
python3 -m zipfile -e raw-rounds.zip results/archived
python3 -B -c 'from pathlib import Path; from run_matched import summarize; summarize(Path("results/archived"))'
diff -u summary.md results/archived/summary.md
```
