# ST-kNN frontier experiments on Apple M1

These experiments measure whether changing how ST-kNN refines vertex–triangle (VT) candidates affects the frame in which a new critical contact is first detected. Each experiment uses the official **32K Single-Layer Fold** and **32K Two-Layer Shear** trajectories, an exact CPU reference, and the native Metal backend at hash stride 2.

[Full four-arm medians and ranges](post31-summary.md) · [All 64 measured scene records](post31.csv.gz) · [Source and build digests](post31-manifest.json)

## Temporal revision of PR 32

The revised kernels preserve full spatial refinement and add a second temporal VT pull only when the spatial hash is skipped. [Temporal screen, independent confirmation, stock Suite v3 and reproduction](temporal/README.md). The spatial experiments below correspond to commit `32291fb`.

## Reproduce the four-arm comparison

Use a Metal-capable Mac, macOS 14 or later, Swift 5.10 or later, Git, and Python 3.9 or later. Run these commands from the directory containing this README. Set `FCD_REPO` to a local FastCollision checkout containing the pinned commits. Each run requires a new output directory.

```sh
FCD_REPO=../..
python3 run_native.py --repo "$FCD_REPO" --output results/post31
python3 package_results.py controls results/post31 results/post31.csv.gz
python3 package_results.py summary results/post31.csv.gz
```

All four builds start from `f734bcd3d6a02b37133a4a647afb6b5d2f485245`, after the merge of PR #31. The baseline expands four stored neighbors of each surviving VT seed. Three are edge-adjacent faces and one is a two-hop face. The letters below decode the measured run order.

| Arm | Change to the baseline |
|---|---|
| A · baseline | Use the pinned engine as written. |
| B · primary-only | Expand the three edge-adjacent faces of the closest seed. |
| C · dual-spatial | Also expand the three edge-adjacent faces of a distinct secondary seed when one qualifies. A local primary seeks the closest non-local seed. A non-local primary seeks the closest seed inside half the query radius and outside its stored neighborhood. |
| D · temporal-two | Pull the second temporal seed from each eligible one-ring neighbor in addition to its first seed. Keep baseline spatial refinement. |

The runner applies the three included patches to isolated source archives. It checks the packaged shader against the source shader and records SHA-256 digests for the patches, shaders, executable, oracle, scene definitions and harness. The four builds share byte-identical oracle, scene and harness sources. One discarded run per arm precedes eight measured rounds. Orders are `ABDC`, `BCAD`, `CDBA`, `DACB`, repeated twice. Each arm occupies every position twice. The output includes the manifest, patches, logs, raw JSON and a median-and-range summary for all measured metrics.

## Choosing the secondary seed

[Matched two-seed experiment](matched/README.md). Both arms use the same eligibility rule and visit up to six edge-adjacent faces. With the same maximum budget, the geometric choice raises same-frame Fold recall from 86.48% to 99.33%. In Shear it lowers that metric from 97.32% to 96.75%.

## Historical comparisons

Two earlier experiments motivated this ablation. The original Dual-Frontier branch combined spatial refinement, temporal pulls, stratified sampling and reverse witnesses. On Fold, same-frame VT rose from 63.11% to 98.38% against its own baseline. Its Shear EE Top-4 regression prompted the controls above.

An independent experiment characterized upstream reverse feedback against that change's parent. Each historical comparison has its own pinned engine and control. The compressed archive preserves both experiments for inspection. The four-arm experiment above measures the incremental effect of the spatial rule.

| Experiment | Baseline commit | Candidate commit |
|---|---|---|
| `original` | `f116673327e8afec509e4ed294eda9ba365c8405` | `5e5dd83d83ab08fd2d39ffe9181815db8419b825` |
| `pr31` | `001cf6be3864d2fb2f88cb1a362ecf082c5d21a4` | `68e1c9dd7abe18fc5b0202207d9e80514d20749b` |

Both historical series ran on an Apple M1 with macOS 27.2.1 and Apple Swift 6.4.2. Each used its baseline's scene definitions and oracle for both builds. After one discarded run for each build, the baseline ran first in odd rounds and the candidate first in even rounds. Each run evaluated 197,518 first-contact VT keys in Fold and 479,067 in Shear. The maximum invalid-pair count across both comparisons was zero.

`historical.csv.gz` contains all 64 measured scene results. Each row identifies the revision tested, baseline, execution position, round, scene and device. All numerical fields from the original JSON are present. The three array columns use JSON lists for each frame's GPU time and each step's first-contact counts. Read the archive directly with Python, or rerun the pinned comparisons and package new results.

```sh
python3 package_results.py summary historical.csv.gz
python3 run_historical.py original --repo "$FCD_REPO" --output results/original
python3 run_historical.py pr31 --repo "$FCD_REPO" --output results/pr31
python3 package_results.py historical results/original results/pr31 results/historical.csv.gz
```

## Metric definitions

- **First-contact VT** counts each oracle critical VT pair on its first appearance after frame zero. Pairs already critical on frame zero are excluded. A key receives same-frame credit if the engine emits any member of its current distance-tie group. One emitted member can therefore credit multiple newly appearing keys in the same tie group. The next-frame variant accepts that same group in either the appearance frame or the immediately following frame.
- **Critical and Top-4 recall** use the official evaluation frames. A tie group contributes up to its required number of slots, with matches drawn from the evaluation frame and its two preceding frames. The harness averages the evaluation-frame recalls for each scene.
- **GPU time** is the duration reported for the ST-kNN GPU command buffer. Within each invocation the harness warms up once, then runs three timing passes with engine resets. Each pass drops steps 0 through 4. A separate reset and trajectory pass collect the quality metrics. Each round reports its median and minimum frame time. Cross-round comparisons use medians of those round-level values.
- **Invalid pairs** counts out-of-range indices, triangles incident to their query vertex, and identical edges or edges sharing an endpoint. Average emitted pairs per frame counts distinct VT and unordered EE pairs after step 4.

The CSV exporter checks the expected round files, scenes, hash stride, reference-population counts and frame checksums across arms. It also recomputes same-frame recall from step counts and per-run median and minimum timing from frame samples. The published four-arm patch identities can be matched against the run manifest. The official nine-scene scoreboard uses a separate evaluation.

## Official scoreboards for the spatial change

[Suite v2: nine scenes](official-v2/summary.md) · [Suite v3: twelve scenes](official-v3/summary.md). The directories contain the unedited Markdown and JSON from each invocation, plus source hashes. The v2 experiment used three baseline/candidate runs each (ABBAAB) at `f734bcd` and `32291fb`. The v3 experiment used two runs each (ABBA) on `831696c`, overlaying only the two kernel sources from `32291fb` in the candidate. Both used `bash scripts/score.sh --json <new-file>`. The official GPU metric sums per-scene means for each measured trajectory after warm-up, taking the benchmark's internal median of three runs per scene.
