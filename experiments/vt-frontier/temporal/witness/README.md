# Exact first-contact pairs on Shear frame 19

Three fresh replays of the same 32K Two-Layer Shear trajectory per arm yielded **1,889** exact VT pairs emitted every time by offhash-two and missed every time by baseline. **One** pair went the other way. All 1,889 candidate-only pairs crossed below the geometric critical threshold of 3.75 mm for the first time at frame 19. They span 1,888 vertices and 1,889 faces. The comparison uses the pinned Suite v3 baseline and stride 2. [Counts and counterexample](summary.md) · [All eligible pairs](pairs.csv.gz)

For each zero-based vertex/face key, the official exact CPU oracle was evaluated on frames 0–19. The cohort includes singleton critical Top-4 entries at frame 19 and excludes any key eligible for critical tie credit on an earlier frame. It contains 21,686 of the 22,072 new oracle keys. Every pair's minimum prior distance uses the same point-to-triangle formula evaluated at all nineteen earlier poses.

| Vertex | Face | Frame 19 distance (mm) | Minimum frames 0–18 (mm) | Baseline hits | Candidate hits |
|---:|---:|---:|---:|---:|---:|
| 1 | 35317 | 1.395056 | 4.217154 | 0/3 | 3/3 |
| 5059 | 45355 | 2.040344 | 4.529520 | 0/3 | 3/3 |
| 9682 | 54529 | 2.829251 | 4.880446 | 0/3 | 3/3 |
| 29011 | 21493 | 3.633034 | 5.912041 | 0/3 | 3/3 |
| 12516 | 60406 | 3.466353 | 5.818797 | 3/3 | 0/3 |

The four positive examples span the sorted IDs of candidate-only first crossings. The final row is the stable baseline-only counterexample. This study observes geometric distances and detector output. The specific proposal that brought an individual face into the cache was not traced.

To reproduce from this directory on a Metal-capable Mac, point `FCD_REPO` at the local repository and use a fresh results directory. The compressed CSV stores the exact computed distances in metres. The two three-character hit fields list literal detection in replay order. For example, `001` means the pair was emitted only in replay three.

```sh
python3 -B run.py --repo "$FCD_REPO" --output results
python3 -B pack_pairs.py results reproduced.csv.gz
```
