# Exact VT pairs at frame 19

32K Two-Layer Shear, stride 2, three independent trajectories per arm, frames 0–19. Critical distance threshold 3.75 mm.

The official Top-4 has 22,072 newly critical keys at frame 19. Of these, 21,686 are singleton distance ties at frame 19. Excluding earlier possible tie membership leaves 21,686 eligible keys.

| Outcome on those keys | Count |
|---|---:|
| Only candidate, all three repeats | 1,889 |
| Only baseline, all three repeats | 1 |
| Both, all three repeats | 18,043 |
| Neither in any repeat | 102 |
| Variable across repeats in at least one arm | 1,651 |

Actual singleton hits by replicate: baseline [18909, 18948, 18893], candidate [21560, 21560, 21561].

## Examples

Up to four per stable direction, preferring pairs that first crossed the geometric threshold at frame 19, then ascending vertex and face ID. Distances use the official point-to-triangle formula on the stored geometry.

| Seen only by | Vertex | Face | Frame 19 distance (mm) | Minimum frames 0–18 (mm) |
|---|---:|---:|---:|---:|
| candidate | 1 | 35317 | 1.395056 | 4.217154 |
| candidate | 2 | 35319 | 1.391400 | 4.212282 |
| candidate | 3 | 35321 | 1.392884 | 4.209631 |
| candidate | 4 | 35323 | 1.397065 | 4.208423 |
| baseline | 12516 | 60406 | 3.466353 | 5.818797 |

IDs are zero-based. Each arm starts with a fresh engine. This records emitted pairs. The path by which a particular face reached the Top-4 is unobserved.
