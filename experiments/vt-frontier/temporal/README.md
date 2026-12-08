# Temporal VT proposals on hash-free steps

This experiment keeps all four spatial refinement seeds on Suite v3 at `831696c6dd470eb69295e724fd0ea81779831c4a` and changes which cached faces a vertex receives from its one-ring neighbors. With hash stride 2, a step that skips the spatial hash can use an extra temporal candidate from the preceding state.

## Four-arm screen on Apple M1

| Arm | Temporal proposal rule |
|---|---|
| A · baseline | Pull each valid neighbor's first cached face. |
| B · reuse-duplicate | When a neighbor's first face is already in the current Top-4, spend its proposal on its second face. |
| C · offhash-two | On steps that skip the spatial hash, also pull each eligible neighbor's second face. |
| D · offhash-two-neighbors | On those steps, offer a second pull from two of the six neighbor slots. Rotate the slot pair with vertex ID and step. |

Eight measured invocations ran in two four-arm rounds, **ABDC** and **CDBA**, following one discarded warm-up per arm. Each invocation used all four screening scenes. Timing, tie handling and first-contact scoring follow the [shared definitions](../README.md#metric-definitions). The small number of rounds makes this a candidate screen.

| Scene | A first-contact VT | B | C | D |
|---|---:|---:|---:|---:|
| 32K Single-Layer Fold | 99.84% | 99.84% | 99.83% | 99.83% |
| 32K Two-Layer Shear | 99.32% | 99.36% | 99.87% | 99.38% |
| 10K Unstructured Fold | 99.36% | 99.44% | 99.64% | 99.47% |
| Coarse-on-Fine Contact | 97.74% | 97.78% | 97.76% | 97.74% |

Arm C advanced to confirmation on the same four trajectories. On 32K Fold its EE Top-4 also dropped from 95.51% to 95.35%. The screen recorded zero invalid pairs for all arms. All measurements here use Metal. A separate host-side C++ compilation check covered the CUDA kernel bodies. The archive retains per-frame GPU samples, per-step contact counts and all run-level metrics for every candidate. [Detailed screen results](screen/summary.md) · [Measured observations](screen/raw.zip) · [Source and binary identities](screen/manifest.json)

## Confirmation of offhash-two

The four-round comparison with the same release binaries reproduced higher same-frame first-contact VT on 32K Shear (99.31% to 99.87%) and the 10K Unstructured Fold (99.36% to 99.63%). On 32K Fold, first-contact VT was 99.83% versus 99.84%, while EE Top-4 fell from 95.50% to 95.34%. GPU timing varied substantially across runs on some scenes. The full table includes timing ranges and the other recall measures. [Confirmation results](confirmation/summary.md) · [Raw observations](confirmation/raw.zip)

The stock twelve-scene scoreboard measured 15.403 ms for the baseline and 15.605 ms for offhash-two at stride 2. Average VT Top-4 recall moved from 98.512% to 98.552%, and EE Top-4 from 96.076% to 96.059%. All four scoreboards reported zero invalid pairs. [Official results by scene and backend](official/summary.md) · [All four stock scoreboards](official/raw.zip)

On Shear frame 19, 1,889 newly critical singleton vertex–triangle pairs were found by offhash-two in three out of three replays and missed by baseline in all three. One pair was found only by baseline in all three. [Pair IDs, distances and counterexample](witness/README.md)

## Reproduce

Run these commands from this appendix on a Metal-capable Mac with macOS 14 or later, Swift 5.10 or later, Git and Python 3.9 or later. Set `FCD_REPO` to the FastCollision checkout containing the pinned revision. Output directories must be new. The screen keeps its isolated builds under its result directory so the confirmation can verify and reuse the exact binaries.

```sh
FCD_REPO=../../fast-collision-detection
python3 -B screen_temporal.py --repo "$FCD_REPO" --output results/screen
python3 -B confirm_temporal.py --screen results/screen --candidate offhash-two --output results/confirmation
python3 -B score_temporal.py --repo "$FCD_REPO" --candidate offhash-two --output results/official
```

Confirmation discards one warm-up per arm and measures the two binaries in paired orders **AB, BA, BA, AB**. The stock scoreboard runs the unmodified twelve-scene suite in **ABBA** order, with two complete invocations per arm. Eight official scenes fell outside the four-scene screen. Of the three newly introduced Suite v3 scenes, only 12K Irregular Sleeve fell outside the screen. The four-scene first-contact metric and stock twelve-scene recall answer different questions.

Package completed runs for inspection with any Python 3.9+ installation. Each command validates the expected data, regenerates the summary, checks it against the measured one and writes a shareable archive, manifest and SHA-256 checksums. Screen and confirmation archives include all measured and warm-up JSON files. The stock archive contains all four JSON and Markdown scoreboards, including recorded failures.

```sh
python3 -B package.py screen results/screen published/screen
python3 -B package.py confirmation results/confirmation published/confirmation
python3 -B package.py official results/official published/official
```
