# Native Metal comparison on the U3 four-layer fold

The baseline is upstream `cd62d73`. The candidate applies the temporal neighbor change from PR #32 (`96e6981`) to that same baseline. The patch reads the second face from the same propagation neighbor that supplied the first face and uses current main's direct-neighbor filter for both proposals. Both builds use the project’s exact CPU oracle and the supplied 25-frame U3 scene.

[Results and per-round measurements](summary.md) · [Build and input identities](manifest.json) · [Candidate patch](pr32-on-main.patch)

## Reproduce

Use an Apple Silicon Mac with Metal, Swift and Python 3.9 or newer. The local repository must contain both commits. Run the following from this evidence directory, using a fresh output directory.

```bash
python3 run_u3.py --repo /path/to/fast-collision-detection --out /tmp/fcd-u3-new-run
python3 summarize.py /tmp/fcd-u3-new-run
```

`ExtraScenes.swift` defines the stress scene. The supplied driver is preserved in `fcd_ab_strat_main.swift`. The measured driver in `main.swift` additionally records a same-frame hit bit for each newly critical oracle key, after timing has finished. Within each frame, it orders new keys by unsigned packed vertex and face ID. It stores the bits least-significant first, with padding only at the end. Each JSON file includes the digest of the ordered keys, the counts per frame, and all 60 GPU timing samples.

Each build receives a discarded warm-up invocation. Each measured invocation also runs one untimed trajectory before three timed passes. Six pairs run sequentially in AB, BA, BA, AB, AB, BA order. First-contact scoring uses a separate pass and accepts equivalent faces in a distance tie. The case is a single 32,400-vertex sheet folded into four pleats and sheared obliquely.

To rescore the published measurements, extract `raw.zip` into a new directory alongside a copy of `manifest.json`, then pass that directory to `summarize.py`.
