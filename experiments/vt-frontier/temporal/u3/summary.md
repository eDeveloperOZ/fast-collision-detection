# U3 four-layer pleats on Apple M1

The comparison uses main `cd62d736f5518a1cd57d53a6ecc8ad3694ea9a1f` and the change from PR #32 at `96e6981c6ac87d4a863e79bb042d3997185d2e73` (merge base `831696c6dd470eb69295e724fd0ea81779831c4a`). Both engines received the same folded 32,400-vertex sheet over 25 frames at hash stride 2.

The exact CPU oracle identified 897,935 newly critical vertex–triangle keys after frame zero in every run. Input checksum: `-1597.6824962325627`. All twelve runs emitted zero invalid pairs.
The ordered oracle-key sequence has SHA-256 `c8cc8bd63738bed24413da99caac852248c264aa3b8d1b7f113115cb726edee4` in every run.

## Results

Cells give the median across six runs and the observed [minimum, maximum]. The delta is the PR median minus the main median. Recall deltas are percentage points.

| Metric | Main | PR #32 | Delta |
|---|---:|---:|---:|
| Same-frame VT misses | 89,368.5 [88,630.0, 90,072.0] | 88,153.5 [86,862.0, 88,415.0] | -1,215.0 |
| Same-frame VT recall (%) | 90.047 [89.969, 90.130] | 90.183 [90.154, 90.326] | +0.135 |
| VT misses by the following frame | 51,862.5 [51,558.0, 52,276.0] | 51,238.5 [50,379.0, 51,355.0] | -624.0 |
| VT recall by the following frame (%) | 94.224 [94.178, 94.258] | 94.294 [94.281, 94.389] | +0.069 |
| GPU ms/frame | 3.874 [3.697, 4.181] | 4.057 [3.726, 4.125] | +0.183 |
| VT critical recall (%) | 99.274 [99.248, 99.288] | 99.270 [99.257, 99.279] | -0.003 |
| EE critical recall (%) | 99.434 [99.426, 99.448] | 99.446 [99.423, 99.464] | +0.012 |
| VT Top-4 recall (%) | 99.038 [99.025, 99.066] | 99.128 [99.094, 99.146] | +0.090 |
| EE Top-4 recall (%) | 89.571 [89.517, 89.669] | 89.562 [89.486, 89.631] | -0.009 |

## Paired runs

A is main and B is the PR candidate. GPU time in each arm is the median of 60 timed frames (frames 5–24 of each of three passes after warm-up).

| Round | Order | Main misses | PR misses | Main GPU ms | PR GPU ms | GPU change | PR-only hits | Main-only hits | Net fewer misses |
|---:|:---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | AB | 88,630 | 88,205 | 4.028 | 4.086 | +1.44% | 32,408 | 31,983 | +425 |
| 2 | BA | 89,730 | 86,862 | 3.697 | 4.088 | +10.56% | 33,703 | 30,835 | +2,868 |
| 3 | BA | 88,926 | 88,102 | 4.145 | 4.028 | -2.81% | 32,577 | 31,753 | +824 |
| 4 | AB | 89,349 | 87,837 | 4.181 | 4.125 | -1.34% | 33,198 | 31,686 | +1,512 |
| 5 | AB | 89,388 | 88,415 | 3.721 | 3.726 | +0.13% | 32,781 | 31,808 | +973 |
| 6 | BA | 90,072 | 88,257 | 3.697 | 3.735 | +1.04% | 33,387 | 31,572 | +1,815 |

The paired net reduction in same-frame misses was 1,242.5 [425.0, 2,868.0] keys, or 1.39 [0.48, 3.20]% of each paired baseline's misses. The paired change in GPU time was 0.022 [-0.116, 0.391] ms (0.58 [-2.81, 10.56]%).

Across all six pairs, 13 oracle keys were matched on the first critical frame in every PR run and in zero main runs. 12 keys met the reverse condition.

## Interpretation

First contact is the first frame after frame zero when a key enters the oracle's critical VT Top-4. A hit can come from any member of that key's distance-tie group. The paired columns compare these same oracle keys at the same frames. They do not identify the first physical distance-threshold crossing of every individual pair. The following-frame metric has no look-ahead for the final frame.

Critical and Top-4 recall use the three-frame windows ending at steps 15, 20 and 24. The GPU timing covers the detection command buffer. CPU scoring and end-to-end application time are outside the timing window. The six paired comparisons repeat one stress scene on one M1; their ranges describe run-to-run variability.
