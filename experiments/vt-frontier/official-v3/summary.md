# Official twelve-scene comparison

Device: Apple M1. Baseline: `831696c6dd47`. Candidate: same Suite v3 base with the two ST-kNN kernels from `32291fb7d93a`.
Four separate invocations of the unchanged Suite v3 score.sh in order A B B A. Each invocation includes the benchmark's built-in median-of-three timing. Each number below is the median of two full invocations (midpoint) unless marked maximum. Raw Markdown, JSON and environment are in the same directory.

| Backend | Version | Sum GPU ms [min–max] | VT crit % | EE crit % | VT Top-4 % | EE Top-4 % | Avg bloat | Status across runs |
|---|---|---:|---:|---:|---:|---:|---:|---|
| bvh8 (exact, s=1) | baseline | 30.259 [30.227–30.292] | 100.000 | 99.982 | 100.000 | 99.988 | 0.308 | PASS |
| bvh8 (exact, s=1) | candidate | 29.811 [29.624–29.998] | 100.000 | 99.982 | 100.000 | 99.988 | 0.308 | PASS |
| bvh8 (amort, s=2) | baseline | 20.294 [20.255–20.332] | 99.963 | 98.165 | 98.813 | 97.685 | 0.523 | PASS |
| bvh8 (amort, s=2) | candidate | 20.038 [19.994–20.081] | 99.963 | 98.165 | 98.813 | 97.685 | 0.523 | PASS |
| st-knn (hash s=2) | baseline | 15.527 [15.484–15.569] | 99.726 | 98.581 | 98.510 | 96.073 | 0.309 | PASS |
| st-knn (hash s=2) | candidate | 15.247 [14.911–15.583] | 99.012 | 98.594 | 97.050 | 96.081 | 0.308 | PASS |
| st-knn (hash s=1) | baseline | 17.828 [17.694–17.963] | 99.851 | 98.562 | 98.723 | 96.251 | 0.309 | PASS |
| st-knn (hash s=1) | candidate | 17.080 [16.923–17.238] | 99.517 | 98.589 | 98.070 | 96.281 | 0.309 | PASS |
| grid-hash (exact) | baseline | 90.757 [89.557–91.958] | 99.729 | 99.180 | 99.763 | 99.316 | 0.308 | PASS |
| grid-hash (exact) | candidate | 90.036 [88.721–91.351] | 99.729 | 99.177 | 99.763 | 99.315 | 0.308 | PASS |

## Per-scene measurements

Maximum bloat and maximum invalid count are taken over both runs for that configuration.

| Scene | Backend | Version | GPU ms | VT crit % | EE crit % | VT Top-4 % | EE Top-4 % | Max bloat | Max invalid |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|
| 8K Two-Layer Shear | bvh8 (exact, s=1) | baseline | 1.300 | 100.000 | 99.992 | 100.000 | 99.996 | 0.339 | 0 |
| 8K Two-Layer Shear | bvh8 (exact, s=1) | candidate | 1.280 | 100.000 | 99.992 | 100.000 | 99.996 | 0.339 | 0 |
| 8K Two-Layer Shear | bvh8 (amort, s=2) | baseline | 0.808 | 100.000 | 98.769 | 98.555 | 97.141 | 0.635 | 0 |
| 8K Two-Layer Shear | bvh8 (amort, s=2) | candidate | 0.813 | 100.000 | 98.769 | 98.555 | 97.141 | 0.635 | 0 |
| 8K Two-Layer Shear | st-knn (hash s=2) | baseline | 0.782 | 100.000 | 99.984 | 99.895 | 99.913 | 0.339 | 0 |
| 8K Two-Layer Shear | st-knn (hash s=2) | candidate | 0.723 | 98.515 | 99.984 | 96.154 | 99.913 | 0.339 | 0 |
| 8K Two-Layer Shear | st-knn (hash s=1) | baseline | 0.930 | 100.000 | 99.984 | 99.972 | 99.962 | 0.339 | 0 |
| 8K Two-Layer Shear | st-knn (hash s=1) | candidate | 0.914 | 99.956 | 99.984 | 99.858 | 99.963 | 0.339 | 0 |
| 8K Two-Layer Shear | grid-hash (exact) | baseline | 2.452 | 100.000 | 99.443 | 100.000 | 99.410 | 0.339 | 0 |
| 8K Two-Layer Shear | grid-hash (exact) | candidate | 2.421 | 100.000 | 99.439 | 100.000 | 99.427 | 0.339 | 0 |
| 8K Folding Impact | bvh8 (exact, s=1) | baseline | 1.211 | 100.000 | 99.982 | 100.000 | 99.972 | 0.425 | 0 |
| 8K Folding Impact | bvh8 (exact, s=1) | candidate | 1.251 | 100.000 | 99.982 | 100.000 | 99.972 | 0.425 | 0 |
| 8K Folding Impact | bvh8 (amort, s=2) | baseline | 0.714 | 100.000 | 99.930 | 99.998 | 99.949 | 0.774 | 0 |
| 8K Folding Impact | bvh8 (amort, s=2) | candidate | 0.679 | 100.000 | 99.930 | 99.998 | 99.949 | 0.774 | 0 |
| 8K Folding Impact | st-knn (hash s=2) | baseline | 0.649 | 100.000 | 99.922 | 100.000 | 99.887 | 0.425 | 0 |
| 8K Folding Impact | st-knn (hash s=2) | candidate | 0.651 | 100.000 | 99.924 | 99.999 | 99.886 | 0.425 | 0 |
| 8K Folding Impact | st-knn (hash s=1) | baseline | 0.796 | 100.000 | 99.942 | 100.000 | 99.894 | 0.425 | 0 |
| 8K Folding Impact | st-knn (hash s=1) | candidate | 0.793 | 100.000 | 99.942 | 99.999 | 99.895 | 0.425 | 0 |
| 8K Folding Impact | grid-hash (exact) | baseline | 2.364 | 100.000 | 99.099 | 100.000 | 99.139 | 0.425 | 0 |
| 8K Folding Impact | grid-hash (exact) | candidate | 2.241 | 100.000 | 99.064 | 100.000 | 99.126 | 0.425 | 0 |
| 8K Single-Layer Fold | bvh8 (exact, s=1) | baseline | 1.654 | 100.000 | 99.997 | 100.000 | 99.981 | 0.416 | 0 |
| 8K Single-Layer Fold | bvh8 (exact, s=1) | candidate | 1.598 | 100.000 | 99.997 | 100.000 | 99.981 | 0.416 | 0 |
| 8K Single-Layer Fold | bvh8 (amort, s=2) | baseline | 1.161 | 100.000 | 99.790 | 99.983 | 98.695 | 0.703 | 0 |
| 8K Single-Layer Fold | bvh8 (amort, s=2) | candidate | 1.216 | 100.000 | 99.790 | 99.983 | 98.695 | 0.703 | 0 |
| 8K Single-Layer Fold | st-knn (hash s=2) | baseline | 1.157 | 100.000 | 99.996 | 100.000 | 96.762 | 0.410 | 0 |
| 8K Single-Layer Fold | st-knn (hash s=2) | candidate | 1.141 | 99.367 | 99.994 | 99.007 | 96.794 | 0.410 | 0 |
| 8K Single-Layer Fold | st-knn (hash s=1) | baseline | 1.376 | 100.000 | 99.977 | 100.000 | 96.810 | 0.410 | 0 |
| 8K Single-Layer Fold | st-knn (hash s=1) | candidate | 1.284 | 99.873 | 99.980 | 99.709 | 96.811 | 0.410 | 0 |
| 8K Single-Layer Fold | grid-hash (exact) | baseline | 2.075 | 98.810 | 99.432 | 99.393 | 98.962 | 0.416 | 0 |
| 8K Single-Layer Fold | grid-hash (exact) | candidate | 1.993 | 98.810 | 99.431 | 99.393 | 98.947 | 0.416 | 0 |
| 8K Rotated Crossing | bvh8 (exact, s=1) | baseline | 1.312 | 99.997 | 99.834 | 99.999 | 99.923 | 0.372 | 0 |
| 8K Rotated Crossing | bvh8 (exact, s=1) | candidate | 1.396 | 99.997 | 99.834 | 99.999 | 99.923 | 0.372 | 0 |
| 8K Rotated Crossing | bvh8 (amort, s=2) | baseline | 0.965 | 100.000 | 96.647 | 98.268 | 95.584 | 0.682 | 0 |
| 8K Rotated Crossing | bvh8 (amort, s=2) | candidate | 0.921 | 100.000 | 96.647 | 98.268 | 95.584 | 0.682 | 0 |
| 8K Rotated Crossing | st-knn (hash s=2) | baseline | 0.906 | 99.997 | 99.904 | 99.975 | 99.923 | 0.372 | 0 |
| 8K Rotated Crossing | st-knn (hash s=2) | candidate | 0.820 | 99.949 | 99.901 | 99.632 | 99.921 | 0.372 | 0 |
| 8K Rotated Crossing | st-knn (hash s=1) | baseline | 1.099 | 99.997 | 99.905 | 99.999 | 99.937 | 0.372 | 0 |
| 8K Rotated Crossing | st-knn (hash s=1) | candidate | 1.090 | 99.994 | 99.904 | 99.921 | 99.936 | 0.372 | 0 |
| 8K Rotated Crossing | grid-hash (exact) | baseline | 2.984 | 99.997 | 99.148 | 99.999 | 98.834 | 0.372 | 0 |
| 8K Rotated Crossing | grid-hash (exact) | candidate | 2.925 | 99.997 | 99.147 | 99.999 | 98.835 | 0.372 | 0 |
| 32K Two-Layer Shear | bvh8 (exact, s=1) | baseline | 6.553 | 100.000 | 99.997 | 100.000 | 99.997 | 0.212 | 0 |
| 32K Two-Layer Shear | bvh8 (exact, s=1) | candidate | 6.394 | 100.000 | 99.997 | 100.000 | 99.997 | 0.212 | 0 |
| 32K Two-Layer Shear | bvh8 (amort, s=2) | baseline | 3.868 | 100.000 | 92.975 | 99.481 | 97.350 | 0.342 | 0 |
| 32K Two-Layer Shear | bvh8 (amort, s=2) | candidate | 3.850 | 100.000 | 92.975 | 99.481 | 97.350 | 0.342 | 0 |
| 32K Two-Layer Shear | st-knn (hash s=2) | baseline | 2.864 | 99.767 | 99.992 | 99.216 | 95.875 | 0.206 | 0 |
| 32K Two-Layer Shear | st-knn (hash s=2) | candidate | 2.792 | 98.167 | 99.987 | 97.807 | 95.926 | 0.206 | 0 |
| 32K Two-Layer Shear | st-knn (hash s=1) | baseline | 3.345 | 99.750 | 99.992 | 99.370 | 97.132 | 0.208 | 0 |
| 32K Two-Layer Shear | st-knn (hash s=1) | candidate | 3.150 | 98.061 | 99.986 | 98.014 | 97.184 | 0.208 | 0 |
| 32K Two-Layer Shear | grid-hash (exact) | baseline | 17.246 | 100.000 | 96.018 | 100.000 | 98.561 | 0.212 | 0 |
| 32K Two-Layer Shear | grid-hash (exact) | candidate | 17.018 | 100.000 | 96.032 | 100.000 | 98.559 | 0.212 | 0 |
| 32K Single-Layer Fold | bvh8 (exact, s=1) | baseline | 8.256 | 100.000 | 100.000 | 100.000 | 99.996 | 0.070 | 0 |
| 32K Single-Layer Fold | bvh8 (exact, s=1) | candidate | 8.059 | 100.000 | 100.000 | 100.000 | 99.996 | 0.070 | 0 |
| 32K Single-Layer Fold | bvh8 (amort, s=2) | baseline | 5.628 | 100.000 | 99.829 | 99.923 | 99.312 | 0.141 | 0 |
| 32K Single-Layer Fold | bvh8 (amort, s=2) | candidate | 5.555 | 100.000 | 99.829 | 99.923 | 99.312 | 0.141 | 0 |
| 32K Single-Layer Fold | st-knn (hash s=2) | baseline | 2.774 | 99.828 | 98.837 | 99.468 | 95.480 | 0.070 | 0 |
| 32K Single-Layer Fold | st-knn (hash s=2) | candidate | 2.946 | 99.806 | 98.836 | 99.358 | 95.814 | 0.070 | 0 |
| 32K Single-Layer Fold | st-knn (hash s=1) | baseline | 3.171 | 99.986 | 98.847 | 99.640 | 95.384 | 0.070 | 0 |
| 32K Single-Layer Fold | st-knn (hash s=1) | candidate | 3.121 | 99.962 | 98.841 | 99.572 | 95.653 | 0.070 | 0 |
| 32K Single-Layer Fold | grid-hash (exact) | baseline | 20.440 | 99.835 | 99.303 | 99.549 | 99.049 | 0.070 | 0 |
| 32K Single-Layer Fold | grid-hash (exact) | candidate | 20.299 | 99.835 | 99.292 | 99.549 | 99.044 | 0.070 | 0 |
| 8K Tight Twist | bvh8 (exact, s=1) | baseline | 2.297 | 100.000 | 100.000 | 100.000 | 100.000 | 0.161 | 0 |
| 8K Tight Twist | bvh8 (exact, s=1) | candidate | 2.293 | 100.000 | 100.000 | 100.000 | 100.000 | 0.161 | 0 |
| 8K Tight Twist | bvh8 (amort, s=2) | baseline | 1.627 | 100.000 | 99.999 | 99.998 | 99.998 | 0.314 | 0 |
| 8K Tight Twist | bvh8 (amort, s=2) | candidate | 1.631 | 100.000 | 99.999 | 99.998 | 99.998 | 0.314 | 0 |
| 8K Tight Twist | st-knn (hash s=2) | baseline | 1.091 | 99.978 | 97.433 | 99.963 | 96.542 | 0.160 | 0 |
| 8K Tight Twist | st-knn (hash s=2) | candidate | 1.135 | 99.967 | 97.849 | 99.951 | 96.890 | 0.160 | 0 |
| 8K Tight Twist | st-knn (hash s=1) | baseline | 1.366 | 99.990 | 97.455 | 99.972 | 96.601 | 0.160 | 0 |
| 8K Tight Twist | st-knn (hash s=1) | candidate | 1.283 | 99.985 | 97.800 | 99.968 | 96.928 | 0.160 | 0 |
| 8K Tight Twist | grid-hash (exact) | baseline | 8.785 | 100.000 | 99.562 | 100.000 | 99.270 | 0.161 | 0 |
| 8K Tight Twist | grid-hash (exact) | candidate | 8.788 | 100.000 | 99.572 | 100.000 | 99.272 | 0.161 | 0 |
| 8K Fast Flick | bvh8 (exact, s=1) | baseline | 0.816 | 100.000 | 99.995 | 100.000 | 99.998 | 0.088 | 0 |
| 8K Fast Flick | bvh8 (exact, s=1) | candidate | 0.759 | 100.000 | 99.995 | 100.000 | 99.998 | 0.088 | 0 |
| 8K Fast Flick | bvh8 (amort, s=2) | baseline | 0.731 | 100.000 | 92.470 | 93.879 | 90.117 | 0.270 | 0 |
| 8K Fast Flick | bvh8 (amort, s=2) | candidate | 0.714 | 100.000 | 92.470 | 93.879 | 90.117 | 0.270 | 0 |
| 8K Fast Flick | st-knn (hash s=2) | baseline | 0.561 | 100.000 | 100.000 | 99.794 | 99.976 | 0.087 | 0 |
| 8K Fast Flick | st-knn (hash s=2) | candidate | 0.572 | 99.511 | 100.000 | 99.207 | 99.976 | 0.087 | 0 |
| 8K Fast Flick | st-knn (hash s=1) | baseline | 0.575 | 100.000 | 100.000 | 99.794 | 99.976 | 0.087 | 0 |
| 8K Fast Flick | st-knn (hash s=1) | candidate | 0.536 | 99.526 | 100.000 | 99.216 | 99.976 | 0.087 | 0 |
| 8K Fast Flick | grid-hash (exact) | baseline | 1.454 | 100.000 | 99.828 | 100.000 | 99.868 | 0.088 | 0 |
| 8K Fast Flick | grid-hash (exact) | candidate | 1.399 | 100.000 | 99.825 | 100.000 | 99.877 | 0.088 | 0 |
| Coarse X-Crossing | bvh8 (exact, s=1) | baseline | 0.320 | 100.000 | 99.990 | 100.000 | 99.995 | 0.684 | 0 |
| Coarse X-Crossing | bvh8 (exact, s=1) | candidate | 0.292 | 100.000 | 99.990 | 100.000 | 99.995 | 0.684 | 0 |
| Coarse X-Crossing | bvh8 (amort, s=2) | baseline | 0.168 | 100.000 | 100.000 | 99.036 | 99.775 | 0.951 | 0 |
| Coarse X-Crossing | bvh8 (amort, s=2) | candidate | 0.164 | 100.000 | 100.000 | 99.036 | 99.775 | 0.951 | 0 |
| Coarse X-Crossing | st-knn (hash s=2) | baseline | 0.238 | 100.000 | 99.960 | 100.000 | 99.938 | 0.684 | 0 |
| Coarse X-Crossing | st-knn (hash s=2) | candidate | 0.220 | 99.632 | 99.955 | 98.924 | 99.935 | 0.684 | 0 |
| Coarse X-Crossing | st-knn (hash s=1) | baseline | 0.291 | 100.000 | 99.931 | 100.000 | 99.904 | 0.684 | 0 |
| Coarse X-Crossing | st-knn (hash s=1) | candidate | 0.263 | 99.867 | 99.931 | 99.764 | 99.902 | 0.684 | 0 |
| Coarse X-Crossing | grid-hash (exact) | baseline | 0.600 | 100.000 | 99.982 | 100.000 | 99.974 | 0.684 | 0 |
| Coarse X-Crossing | grid-hash (exact) | candidate | 0.584 | 100.000 | 99.976 | 100.000 | 99.966 | 0.684 | 0 |
| 10K Unstructured Fold | bvh8 (exact, s=1) | baseline | 2.169 | 100.000 | 99.999 | 100.000 | 100.000 | 0.286 | 0 |
| 10K Unstructured Fold | bvh8 (exact, s=1) | candidate | 2.190 | 100.000 | 99.999 | 100.000 | 100.000 | 0.286 | 0 |
| 10K Unstructured Fold | bvh8 (amort, s=2) | baseline | 1.475 | 99.986 | 99.283 | 99.756 | 98.588 | 0.514 | 0 |
| 10K Unstructured Fold | bvh8 (amort, s=2) | candidate | 1.481 | 99.986 | 99.283 | 99.756 | 98.588 | 0.514 | 0 |
| 10K Unstructured Fold | st-knn (hash s=2) | baseline | 1.428 | 99.747 | 97.341 | 96.294 | 91.568 | 0.284 | 0 |
| 10K Unstructured Fold | st-knn (hash s=2) | candidate | 1.365 | 97.902 | 97.328 | 91.401 | 91.144 | 0.283 | 0 |
| 10K Unstructured Fold | st-knn (hash s=1) | baseline | 1.678 | 99.938 | 97.069 | 96.725 | 91.593 | 0.284 | 0 |
| 10K Unstructured Fold | st-knn (hash s=1) | candidate | 1.559 | 99.215 | 97.083 | 94.145 | 91.339 | 0.284 | 0 |
| 10K Unstructured Fold | grid-hash (exact) | baseline | 6.022 | 98.241 | 98.770 | 98.589 | 99.198 | 0.285 | 0 |
| 10K Unstructured Fold | grid-hash (exact) | candidate | 6.167 | 98.241 | 98.769 | 98.589 | 99.198 | 0.285 | 0 |
| 12K Irregular Sleeve | bvh8 (exact, s=1) | baseline | 2.671 | 100.000 | 100.000 | 100.000 | 100.000 | 0.096 | 0 |
| 12K Irregular Sleeve | bvh8 (exact, s=1) | candidate | 2.636 | 100.000 | 100.000 | 100.000 | 100.000 | 0.096 | 0 |
| 12K Irregular Sleeve | bvh8 (amort, s=2) | baseline | 1.974 | 99.846 | 99.843 | 99.885 | 99.844 | 0.186 | 0 |
| 12K Irregular Sleeve | bvh8 (amort, s=2) | candidate | 1.935 | 99.846 | 99.843 | 99.885 | 99.844 | 0.186 | 0 |
| 12K Irregular Sleeve | st-knn (hash s=2) | baseline | 1.777 | 98.200 | 94.647 | 91.771 | 84.879 | 0.094 | 0 |
| 12K Irregular Sleeve | st-knn (hash s=2) | candidate | 1.611 | 97.229 | 94.645 | 90.855 | 85.036 | 0.094 | 0 |
| 12K Irregular Sleeve | st-knn (hash s=1) | baseline | 1.796 | 98.572 | 94.652 | 92.126 | 85.326 | 0.094 | 0 |
| 12K Irregular Sleeve | st-knn (hash s=1) | candidate | 1.790 | 98.127 | 94.673 | 91.654 | 85.475 | 0.094 | 0 |
| 12K Irregular Sleeve | grid-hash (exact) | baseline | 22.014 | 100.000 | 99.627 | 100.000 | 99.721 | 0.096 | 0 |
| 12K Irregular Sleeve | grid-hash (exact) | candidate | 21.838 | 100.000 | 99.626 | 100.000 | 99.719 | 0.096 | 0 |
| Coarse-on-Fine Contact | bvh8 (exact, s=1) | baseline | 1.701 | 100.000 | 100.000 | 100.000 | 100.000 | 0.549 | 0 |
| Coarse-on-Fine Contact | bvh8 (exact, s=1) | candidate | 1.663 | 100.000 | 100.000 | 100.000 | 100.000 | 0.549 | 0 |
| Coarse-on-Fine Contact | bvh8 (amort, s=2) | baseline | 1.173 | 99.723 | 98.439 | 96.989 | 95.866 | 0.762 | 0 |
| Coarse-on-Fine Contact | bvh8 (amort, s=2) | candidate | 1.077 | 99.723 | 98.439 | 96.989 | 95.866 | 0.762 | 0 |
| Coarse-on-Fine Contact | st-knn (hash s=2) | baseline | 1.299 | 99.195 | 94.959 | 95.743 | 92.137 | 0.572 | 0 |
| Coarse-on-Fine Contact | st-knn (hash s=2) | candidate | 1.270 | 98.099 | 94.730 | 92.310 | 91.736 | 0.568 | 0 |
| Coarse-on-Fine Contact | st-knn (hash s=1) | baseline | 1.404 | 99.979 | 94.992 | 97.075 | 92.488 | 0.574 | 0 |
| Coarse-on-Fine Contact | st-knn (hash s=1) | candidate | 1.298 | 99.643 | 94.942 | 95.014 | 92.309 | 0.572 | 0 |
| Coarse-on-Fine Contact | grid-hash (exact) | baseline | 4.323 | 99.864 | 99.950 | 99.625 | 99.812 | 0.548 | 0 |
| Coarse-on-Fine Contact | grid-hash (exact) | candidate | 4.362 | 99.864 | 99.950 | 99.626 | 99.812 | 0.548 | 0 |
