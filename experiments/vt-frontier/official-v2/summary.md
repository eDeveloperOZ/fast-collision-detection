# Official nine-scene comparison

Device: Apple M1. Baseline: `f734bcd3d6a0`. Candidate: `32291fb7d93a`.
Six separate invocations of the unchanged score.sh in order A B B A A B. Each invocation includes the benchmark's built-in median-of-three timing. Each number below is the median of three full invocations unless marked maximum. Raw Markdown, JSON and environment are in the same directory.

| Backend | Version | Sum GPU ms [min–max] | VT crit % | EE crit % | VT Top-4 % | EE Top-4 % | Avg bloat | Status across runs |
|---|---|---:|---:|---:|---:|---:|---:|---|
| bvh8 (exact, s=1) | baseline | 23.412 [23.117–23.620] | 100.000 | 99.976 | 100.000 | 99.984 | 0.308 | PASS |
| bvh8 (exact, s=1) | candidate | 23.614 [23.237–24.585] | 100.000 | 99.976 | 100.000 | 99.984 | 0.308 | PASS |
| bvh8 (amort, s=2) | baseline | 15.266 [15.123–15.652] | 100.000 | 97.823 | 98.791 | 97.547 | 0.535 | PASS |
| bvh8 (amort, s=2) | candidate | 15.462 [15.401–15.721] | 100.000 | 97.823 | 98.791 | 97.547 | 0.535 | PASS |
| st-knn (hash s=2) | baseline | 11.000 [10.734–11.084] | 99.953 | 99.560 | 99.812 | 98.256 | 0.306 | PASS |
| st-knn (hash s=2) | candidate | 10.846 [10.693–11.281] | 99.441 | 99.600 | 98.888 | 98.340 | 0.306 | PASS |
| st-knn (hash s=1) | baseline | 13.469 [12.651–13.630] | 99.971 | 99.559 | 99.860 | 98.398 | 0.306 | PASS |
| st-knn (hash s=1) | candidate | 12.585 [12.529–12.613] | 99.696 | 99.598 | 99.555 | 98.475 | 0.306 | PASS |
| grid-hash (exact) | baseline | 58.448 [57.424–58.677] | 99.849 | 99.092 | 99.882 | 99.230 | 0.307 | PASS |
| grid-hash (exact) | candidate | 58.174 [57.638–58.185] | 99.849 | 99.081 | 99.882 | 99.221 | 0.307 | PASS |

## Per-scene measurements

Maximum bloat and maximum invalid count are taken over all three runs for that configuration.

| Scene | Backend | Version | GPU ms | VT crit % | EE crit % | VT Top-4 % | EE Top-4 % | Max bloat | Max invalid |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|
| 8K Two-Layer Shear | bvh8 (exact, s=1) | baseline | 1.064 | 100.000 | 99.992 | 100.000 | 99.996 | 0.339 | 0 |
| 8K Two-Layer Shear | bvh8 (exact, s=1) | candidate | 1.220 | 100.000 | 99.992 | 100.000 | 99.996 | 0.339 | 0 |
| 8K Two-Layer Shear | bvh8 (amort, s=2) | baseline | 0.682 | 100.000 | 98.769 | 98.555 | 97.141 | 0.635 | 0 |
| 8K Two-Layer Shear | bvh8 (amort, s=2) | candidate | 0.811 | 100.000 | 98.769 | 98.555 | 97.141 | 0.635 | 0 |
| 8K Two-Layer Shear | st-knn (hash s=2) | baseline | 0.751 | 100.000 | 99.984 | 99.897 | 99.918 | 0.339 | 0 |
| 8K Two-Layer Shear | st-knn (hash s=2) | candidate | 0.732 | 98.468 | 99.984 | 96.142 | 99.910 | 0.339 | 0 |
| 8K Two-Layer Shear | st-knn (hash s=1) | baseline | 0.961 | 100.000 | 99.984 | 99.973 | 99.960 | 0.339 | 0 |
| 8K Two-Layer Shear | st-knn (hash s=1) | candidate | 0.918 | 99.962 | 99.984 | 99.860 | 99.962 | 0.339 | 0 |
| 8K Two-Layer Shear | grid-hash (exact) | baseline | 2.409 | 100.000 | 99.441 | 100.000 | 99.423 | 0.339 | 0 |
| 8K Two-Layer Shear | grid-hash (exact) | candidate | 2.383 | 100.000 | 99.426 | 100.000 | 99.406 | 0.339 | 0 |
| 8K Folding Impact | bvh8 (exact, s=1) | baseline | 1.208 | 100.000 | 99.982 | 100.000 | 99.972 | 0.425 | 0 |
| 8K Folding Impact | bvh8 (exact, s=1) | candidate | 1.175 | 100.000 | 99.982 | 100.000 | 99.972 | 0.425 | 0 |
| 8K Folding Impact | bvh8 (amort, s=2) | baseline | 0.684 | 100.000 | 99.930 | 99.998 | 99.949 | 0.774 | 0 |
| 8K Folding Impact | bvh8 (amort, s=2) | candidate | 0.684 | 100.000 | 99.930 | 99.998 | 99.949 | 0.774 | 0 |
| 8K Folding Impact | st-knn (hash s=2) | baseline | 0.682 | 100.000 | 99.926 | 100.000 | 99.887 | 0.425 | 0 |
| 8K Folding Impact | st-knn (hash s=2) | candidate | 0.626 | 100.000 | 99.924 | 99.999 | 99.887 | 0.425 | 0 |
| 8K Folding Impact | st-knn (hash s=1) | baseline | 0.807 | 100.000 | 99.942 | 100.000 | 99.894 | 0.425 | 0 |
| 8K Folding Impact | st-knn (hash s=1) | candidate | 0.782 | 100.000 | 99.942 | 100.000 | 99.894 | 0.425 | 0 |
| 8K Folding Impact | grid-hash (exact) | baseline | 2.250 | 100.000 | 99.080 | 100.000 | 99.124 | 0.425 | 0 |
| 8K Folding Impact | grid-hash (exact) | candidate | 2.215 | 100.000 | 99.036 | 100.000 | 99.088 | 0.425 | 0 |
| 8K Single-Layer Fold | bvh8 (exact, s=1) | baseline | 1.655 | 100.000 | 99.997 | 100.000 | 99.981 | 0.416 | 0 |
| 8K Single-Layer Fold | bvh8 (exact, s=1) | candidate | 1.606 | 100.000 | 99.997 | 100.000 | 99.981 | 0.416 | 0 |
| 8K Single-Layer Fold | bvh8 (amort, s=2) | baseline | 1.212 | 100.000 | 99.790 | 99.983 | 98.695 | 0.703 | 0 |
| 8K Single-Layer Fold | bvh8 (amort, s=2) | candidate | 1.237 | 100.000 | 99.790 | 99.983 | 98.695 | 0.703 | 0 |
| 8K Single-Layer Fold | st-knn (hash s=2) | baseline | 1.143 | 100.000 | 99.997 | 100.000 | 96.737 | 0.410 | 0 |
| 8K Single-Layer Fold | st-knn (hash s=2) | candidate | 1.133 | 99.393 | 99.994 | 99.009 | 96.802 | 0.410 | 0 |
| 8K Single-Layer Fold | st-knn (hash s=1) | baseline | 1.234 | 100.000 | 99.980 | 100.000 | 96.799 | 0.410 | 0 |
| 8K Single-Layer Fold | st-knn (hash s=1) | candidate | 1.321 | 99.877 | 99.980 | 99.702 | 96.834 | 0.410 | 0 |
| 8K Single-Layer Fold | grid-hash (exact) | baseline | 1.997 | 98.810 | 99.452 | 99.393 | 98.977 | 0.416 | 0 |
| 8K Single-Layer Fold | grid-hash (exact) | candidate | 2.011 | 98.810 | 99.454 | 99.393 | 98.971 | 0.416 | 0 |
| 8K Rotated Crossing | bvh8 (exact, s=1) | baseline | 1.290 | 99.997 | 99.834 | 99.999 | 99.923 | 0.372 | 0 |
| 8K Rotated Crossing | bvh8 (exact, s=1) | candidate | 1.384 | 99.997 | 99.834 | 99.999 | 99.923 | 0.372 | 0 |
| 8K Rotated Crossing | bvh8 (amort, s=2) | baseline | 0.879 | 100.000 | 96.647 | 98.268 | 95.584 | 0.682 | 0 |
| 8K Rotated Crossing | bvh8 (amort, s=2) | candidate | 0.926 | 100.000 | 96.647 | 98.268 | 95.584 | 0.682 | 0 |
| 8K Rotated Crossing | st-knn (hash s=2) | baseline | 0.846 | 99.997 | 99.906 | 99.975 | 99.924 | 0.372 | 0 |
| 8K Rotated Crossing | st-knn (hash s=2) | candidate | 0.820 | 99.951 | 99.901 | 99.631 | 99.919 | 0.372 | 0 |
| 8K Rotated Crossing | st-knn (hash s=1) | baseline | 1.097 | 99.997 | 99.905 | 99.999 | 99.938 | 0.372 | 0 |
| 8K Rotated Crossing | st-knn (hash s=1) | candidate | 1.078 | 99.992 | 99.905 | 99.920 | 99.938 | 0.372 | 0 |
| 8K Rotated Crossing | grid-hash (exact) | baseline | 2.930 | 99.997 | 99.163 | 99.999 | 98.854 | 0.372 | 0 |
| 8K Rotated Crossing | grid-hash (exact) | candidate | 2.920 | 99.997 | 99.147 | 99.999 | 98.829 | 0.372 | 0 |
| 32K Two-Layer Shear | bvh8 (exact, s=1) | baseline | 6.423 | 100.000 | 99.997 | 100.000 | 99.997 | 0.212 | 0 |
| 32K Two-Layer Shear | bvh8 (exact, s=1) | candidate | 6.650 | 100.000 | 99.997 | 100.000 | 99.997 | 0.212 | 0 |
| 32K Two-Layer Shear | bvh8 (amort, s=2) | baseline | 3.907 | 100.000 | 92.975 | 99.481 | 97.350 | 0.342 | 0 |
| 32K Two-Layer Shear | bvh8 (amort, s=2) | candidate | 3.839 | 100.000 | 92.975 | 99.481 | 97.350 | 0.342 | 0 |
| 32K Two-Layer Shear | st-knn (hash s=2) | baseline | 2.917 | 99.757 | 99.992 | 99.205 | 95.874 | 0.206 | 0 |
| 32K Two-Layer Shear | st-knn (hash s=2) | candidate | 2.707 | 98.207 | 99.986 | 97.825 | 95.921 | 0.206 | 0 |
| 32K Two-Layer Shear | st-knn (hash s=1) | baseline | 3.314 | 99.779 | 99.992 | 99.370 | 97.140 | 0.208 | 0 |
| 32K Two-Layer Shear | st-knn (hash s=1) | candidate | 3.238 | 98.075 | 99.987 | 98.017 | 97.197 | 0.208 | 0 |
| 32K Two-Layer Shear | grid-hash (exact) | baseline | 17.477 | 100.000 | 96.019 | 100.000 | 98.559 | 0.212 | 0 |
| 32K Two-Layer Shear | grid-hash (exact) | candidate | 17.113 | 100.000 | 95.991 | 100.000 | 98.540 | 0.212 | 0 |
| 32K Single-Layer Fold | bvh8 (exact, s=1) | baseline | 8.178 | 100.000 | 100.000 | 100.000 | 99.996 | 0.070 | 0 |
| 32K Single-Layer Fold | bvh8 (exact, s=1) | candidate | 8.129 | 100.000 | 100.000 | 100.000 | 99.996 | 0.070 | 0 |
| 32K Single-Layer Fold | bvh8 (amort, s=2) | baseline | 5.651 | 100.000 | 99.829 | 99.923 | 99.312 | 0.141 | 0 |
| 32K Single-Layer Fold | bvh8 (amort, s=2) | candidate | 5.577 | 100.000 | 99.829 | 99.923 | 99.312 | 0.141 | 0 |
| 32K Single-Layer Fold | st-knn (hash s=2) | baseline | 2.817 | 99.853 | 98.839 | 99.485 | 95.503 | 0.070 | 0 |
| 32K Single-Layer Fold | st-knn (hash s=2) | candidate | 2.884 | 99.794 | 98.834 | 99.353 | 95.803 | 0.070 | 0 |
| 32K Single-Layer Fold | st-knn (hash s=1) | baseline | 3.571 | 99.992 | 98.846 | 99.635 | 95.370 | 0.070 | 0 |
| 32K Single-Layer Fold | st-knn (hash s=1) | candidate | 3.128 | 99.965 | 98.842 | 99.571 | 95.625 | 0.070 | 0 |
| 32K Single-Layer Fold | grid-hash (exact) | baseline | 20.075 | 99.835 | 99.306 | 99.549 | 99.059 | 0.070 | 0 |
| 32K Single-Layer Fold | grid-hash (exact) | candidate | 20.187 | 99.835 | 99.295 | 99.549 | 99.042 | 0.070 | 0 |
| 8K Tight Twist | bvh8 (exact, s=1) | baseline | 2.285 | 100.000 | 100.000 | 100.000 | 100.000 | 0.161 | 0 |
| 8K Tight Twist | bvh8 (exact, s=1) | candidate | 2.287 | 100.000 | 100.000 | 100.000 | 100.000 | 0.161 | 0 |
| 8K Tight Twist | bvh8 (amort, s=2) | baseline | 1.551 | 100.000 | 99.999 | 99.998 | 99.998 | 0.314 | 0 |
| 8K Tight Twist | bvh8 (amort, s=2) | candidate | 1.660 | 100.000 | 99.999 | 99.998 | 99.998 | 0.314 | 0 |
| 8K Tight Twist | st-knn (hash s=2) | baseline | 1.149 | 99.967 | 97.442 | 99.956 | 96.542 | 0.160 | 0 |
| 8K Tight Twist | st-knn (hash s=2) | candidate | 1.087 | 99.969 | 97.817 | 99.952 | 96.882 | 0.160 | 0 |
| 8K Tight Twist | st-knn (hash s=1) | baseline | 1.341 | 99.984 | 97.449 | 99.968 | 96.595 | 0.160 | 0 |
| 8K Tight Twist | st-knn (hash s=1) | candidate | 1.340 | 99.984 | 97.804 | 99.967 | 96.921 | 0.160 | 0 |
| 8K Tight Twist | grid-hash (exact) | baseline | 8.812 | 100.000 | 99.565 | 100.000 | 99.266 | 0.161 | 0 |
| 8K Tight Twist | grid-hash (exact) | candidate | 8.834 | 100.000 | 99.571 | 100.000 | 99.266 | 0.161 | 0 |
| 8K Fast Flick | bvh8 (exact, s=1) | baseline | 0.806 | 100.000 | 99.995 | 100.000 | 99.998 | 0.088 | 0 |
| 8K Fast Flick | bvh8 (exact, s=1) | candidate | 0.830 | 100.000 | 99.995 | 100.000 | 99.998 | 0.088 | 0 |
| 8K Fast Flick | bvh8 (amort, s=2) | baseline | 0.681 | 100.000 | 92.470 | 93.879 | 90.117 | 0.270 | 0 |
| 8K Fast Flick | bvh8 (amort, s=2) | candidate | 0.730 | 100.000 | 92.470 | 93.879 | 90.117 | 0.270 | 0 |
| 8K Fast Flick | st-knn (hash s=2) | baseline | 0.562 | 100.000 | 100.000 | 99.794 | 99.976 | 0.087 | 0 |
| 8K Fast Flick | st-knn (hash s=2) | candidate | 0.541 | 99.521 | 100.000 | 99.205 | 99.976 | 0.087 | 0 |
| 8K Fast Flick | st-knn (hash s=1) | baseline | 0.538 | 100.000 | 100.000 | 99.794 | 99.976 | 0.087 | 0 |
| 8K Fast Flick | st-knn (hash s=1) | candidate | 0.544 | 99.542 | 100.000 | 99.213 | 99.976 | 0.087 | 0 |
| 8K Fast Flick | grid-hash (exact) | baseline | 1.334 | 100.000 | 99.828 | 100.000 | 99.870 | 0.088 | 0 |
| 8K Fast Flick | grid-hash (exact) | candidate | 1.530 | 100.000 | 99.822 | 100.000 | 99.870 | 0.088 | 0 |
| Coarse X-Crossing | bvh8 (exact, s=1) | baseline | 0.321 | 100.000 | 99.990 | 100.000 | 99.995 | 0.684 | 0 |
| Coarse X-Crossing | bvh8 (exact, s=1) | candidate | 0.348 | 100.000 | 99.990 | 100.000 | 99.995 | 0.684 | 0 |
| Coarse X-Crossing | bvh8 (amort, s=2) | baseline | 0.173 | 100.000 | 100.000 | 99.036 | 99.775 | 0.951 | 0 |
| Coarse X-Crossing | bvh8 (amort, s=2) | candidate | 0.173 | 100.000 | 100.000 | 99.036 | 99.775 | 0.951 | 0 |
| Coarse X-Crossing | st-knn (hash s=2) | baseline | 0.260 | 100.000 | 99.960 | 100.000 | 99.938 | 0.684 | 0 |
| Coarse X-Crossing | st-knn (hash s=2) | candidate | 0.216 | 99.633 | 99.961 | 98.934 | 99.938 | 0.684 | 0 |
| Coarse X-Crossing | st-knn (hash s=1) | baseline | 0.285 | 100.000 | 99.939 | 100.000 | 99.904 | 0.684 | 0 |
| Coarse X-Crossing | st-knn (hash s=1) | candidate | 0.261 | 99.867 | 99.939 | 99.764 | 99.909 | 0.684 | 0 |
| Coarse X-Crossing | grid-hash (exact) | baseline | 0.588 | 100.000 | 99.982 | 100.000 | 99.971 | 0.684 | 0 |
| Coarse X-Crossing | grid-hash (exact) | candidate | 0.586 | 100.000 | 99.982 | 100.000 | 99.966 | 0.684 | 0 |
