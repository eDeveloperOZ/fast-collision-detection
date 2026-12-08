# Official Suite v3 scoreboard

Two independent invocations per arm in ABBA order. The table reports their median. Each JSON and Markdown scoreboard includes all twelve scenes.

| Backend | Arm | Sum GPU ms | VT crit % | EE crit % | VT Top-4 % | EE Top-4 % | Mean bloat | Max invalid |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| bvh8 (exact, s=1) | baseline | 30.791 | 100.000 | 99.982 | 100.000 | 99.988 | 0.308 | 0 |
| bvh8 (exact, s=1) | offhash-two | 30.172 | 100.000 | 99.982 | 100.000 | 99.988 | 0.308 | 0 |
| bvh8 (amort, s=2) | baseline | 20.344 | 99.963 | 98.165 | 98.813 | 97.685 | 0.523 | 0 |
| bvh8 (amort, s=2) | offhash-two | 19.974 | 99.963 | 98.165 | 98.813 | 97.685 | 0.523 | 0 |
| st-knn (hash s=2) | baseline | 15.403 | 99.726 | 98.582 | 98.512 | 96.076 | 0.309 | 0 |
| st-knn (hash s=2) | offhash-two | 15.605 | 99.741 | 98.581 | 98.552 | 96.059 | 0.309 | 0 |
| st-knn (hash s=1) | baseline | 17.623 | 99.852 | 98.561 | 98.722 | 96.252 | 0.309 | 0 |
| st-knn (hash s=1) | offhash-two | 17.479 | 99.852 | 98.563 | 98.722 | 96.252 | 0.309 | 0 |
| grid-hash (exact) | baseline | 90.915 | 99.729 | 99.179 | 99.763 | 99.316 | 0.308 | 0 |
| grid-hash (exact) | offhash-two | 90.224 | 99.729 | 99.184 | 99.763 | 99.316 | 0.308 | 0 |

## Per-scene ST-kNN results

Official three-substep recall, using the median of the two stock invocations. Bloat and invalid columns report the larger observed value. The screen used four scenes. Of the three new Suite v3 scenes, only 12K Irregular Sleeve was held out from screening.

| Scene | Screen use | Backend | Arm | GPU ms | VT crit % | EE crit % | VT Top-4 % | EE Top-4 % | Max bloat | Max invalid |
|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|
| 8K Two-Layer Shear | held out | st-knn (hash s=2) | baseline | 0.782 | 100.000 | 99.984 | 99.896 | 99.913 | 0.339 | 0 |
| 8K Two-Layer Shear | held out | st-knn (hash s=2) | offhash-two | 0.825 | 100.000 | 99.984 | 99.926 | 99.921 | 0.339 | 0 |
| 8K Two-Layer Shear | held out | st-knn (hash s=1) | baseline | 0.983 | 100.000 | 99.984 | 99.972 | 99.961 | 0.339 | 0 |
| 8K Two-Layer Shear | held out | st-knn (hash s=1) | offhash-two | 0.969 | 100.000 | 99.984 | 99.973 | 99.961 | 0.339 | 0 |
| 8K Folding Impact | held out | st-knn (hash s=2) | baseline | 0.732 | 100.000 | 99.925 | 100.000 | 99.889 | 0.425 | 0 |
| 8K Folding Impact | held out | st-knn (hash s=2) | offhash-two | 0.674 | 100.000 | 99.931 | 100.000 | 99.890 | 0.425 | 0 |
| 8K Folding Impact | held out | st-knn (hash s=1) | baseline | 0.860 | 100.000 | 99.942 | 100.000 | 99.895 | 0.425 | 0 |
| 8K Folding Impact | held out | st-knn (hash s=1) | offhash-two | 0.795 | 100.000 | 99.942 | 100.000 | 99.895 | 0.425 | 0 |
| 8K Single-Layer Fold | held out | st-knn (hash s=2) | baseline | 1.136 | 100.000 | 99.997 | 100.000 | 96.756 | 0.410 | 0 |
| 8K Single-Layer Fold | held out | st-knn (hash s=2) | offhash-two | 1.134 | 100.000 | 99.997 | 100.000 | 96.656 | 0.410 | 0 |
| 8K Single-Layer Fold | held out | st-knn (hash s=1) | baseline | 1.335 | 100.000 | 99.983 | 100.000 | 96.800 | 0.410 | 0 |
| 8K Single-Layer Fold | held out | st-knn (hash s=1) | offhash-two | 1.276 | 100.000 | 99.982 | 100.000 | 96.798 | 0.410 | 0 |
| 8K Rotated Crossing | held out | st-knn (hash s=2) | baseline | 0.873 | 99.997 | 99.905 | 99.975 | 99.921 | 0.372 | 0 |
| 8K Rotated Crossing | held out | st-knn (hash s=2) | offhash-two | 0.900 | 99.997 | 99.904 | 99.980 | 99.924 | 0.372 | 0 |
| 8K Rotated Crossing | held out | st-knn (hash s=1) | baseline | 1.080 | 99.997 | 99.906 | 99.998 | 99.936 | 0.372 | 0 |
| 8K Rotated Crossing | held out | st-knn (hash s=1) | offhash-two | 1.086 | 99.997 | 99.905 | 99.999 | 99.937 | 0.372 | 0 |
| 32K Two-Layer Shear | screened | st-knn (hash s=2) | baseline | 3.054 | 99.752 | 99.992 | 99.212 | 95.886 | 0.206 | 0 |
| 32K Two-Layer Shear | screened | st-knn (hash s=2) | offhash-two | 2.937 | 99.766 | 99.992 | 99.233 | 95.876 | 0.206 | 0 |
| 32K Two-Layer Shear | screened | st-knn (hash s=1) | baseline | 3.319 | 99.775 | 99.992 | 99.372 | 97.145 | 0.208 | 0 |
| 32K Two-Layer Shear | screened | st-knn (hash s=1) | offhash-two | 3.359 | 99.759 | 99.992 | 99.370 | 97.139 | 0.208 | 0 |
| 32K Single-Layer Fold | screened | st-knn (hash s=2) | baseline | 2.852 | 99.857 | 98.838 | 99.490 | 95.513 | 0.070 | 0 |
| 32K Single-Layer Fold | screened | st-knn (hash s=2) | offhash-two | 2.797 | 99.836 | 98.840 | 99.491 | 95.337 | 0.070 | 0 |
| 32K Single-Layer Fold | screened | st-knn (hash s=1) | baseline | 3.227 | 99.990 | 98.846 | 99.650 | 95.365 | 0.070 | 0 |
| 32K Single-Layer Fold | screened | st-knn (hash s=1) | offhash-two | 3.152 | 99.990 | 98.846 | 99.638 | 95.414 | 0.070 | 0 |
| 8K Tight Twist | held out | st-knn (hash s=2) | baseline | 0.957 | 99.975 | 97.448 | 99.962 | 96.548 | 0.160 | 0 |
| 8K Tight Twist | held out | st-knn (hash s=2) | offhash-two | 1.159 | 99.973 | 97.436 | 99.960 | 96.544 | 0.160 | 0 |
| 8K Tight Twist | held out | st-knn (hash s=1) | baseline | 1.264 | 99.982 | 97.447 | 99.966 | 96.593 | 0.160 | 0 |
| 8K Tight Twist | held out | st-knn (hash s=1) | offhash-two | 1.337 | 99.983 | 97.441 | 99.967 | 96.589 | 0.160 | 0 |
| 8K Fast Flick | held out | st-knn (hash s=2) | baseline | 0.498 | 100.000 | 100.000 | 99.794 | 99.976 | 0.087 | 0 |
| 8K Fast Flick | held out | st-knn (hash s=2) | offhash-two | 0.516 | 100.000 | 100.000 | 99.794 | 99.976 | 0.087 | 0 |
| 8K Fast Flick | held out | st-knn (hash s=1) | baseline | 0.589 | 100.000 | 100.000 | 99.794 | 99.976 | 0.087 | 0 |
| 8K Fast Flick | held out | st-knn (hash s=1) | offhash-two | 0.577 | 100.000 | 100.000 | 99.794 | 99.976 | 0.087 | 0 |
| Coarse X-Crossing | held out | st-knn (hash s=2) | baseline | 0.217 | 100.000 | 99.951 | 100.000 | 99.931 | 0.684 | 0 |
| Coarse X-Crossing | held out | st-knn (hash s=2) | offhash-two | 0.228 | 100.000 | 99.946 | 100.000 | 99.928 | 0.684 | 0 |
| Coarse X-Crossing | held out | st-knn (hash s=1) | baseline | 0.313 | 100.000 | 99.936 | 100.000 | 99.904 | 0.684 | 0 |
| Coarse X-Crossing | held out | st-knn (hash s=1) | offhash-two | 0.297 | 100.000 | 99.940 | 100.000 | 99.911 | 0.684 | 0 |
| 10K Unstructured Fold | screened | st-knn (hash s=2) | baseline | 1.463 | 99.734 | 97.348 | 96.288 | 91.584 | 0.284 | 0 |
| 10K Unstructured Fold | screened | st-knn (hash s=2) | offhash-two | 1.422 | 99.838 | 97.310 | 96.501 | 91.604 | 0.284 | 0 |
| 10K Unstructured Fold | screened | st-knn (hash s=1) | baseline | 1.507 | 99.940 | 97.084 | 96.721 | 91.595 | 0.284 | 0 |
| 10K Unstructured Fold | screened | st-knn (hash s=1) | offhash-two | 1.516 | 99.937 | 97.088 | 96.720 | 91.600 | 0.284 | 0 |
| 12K Irregular Sleeve | held out | st-knn (hash s=2) | baseline | 1.582 | 98.218 | 94.624 | 91.786 | 84.841 | 0.094 | 0 |
| 12K Irregular Sleeve | held out | st-knn (hash s=2) | offhash-two | 1.608 | 98.298 | 94.662 | 91.884 | 84.872 | 0.094 | 0 |
| 12K Irregular Sleeve | held out | st-knn (hash s=1) | baseline | 1.751 | 98.565 | 94.680 | 92.117 | 85.384 | 0.094 | 0 |
| 12K Irregular Sleeve | held out | st-knn (hash s=1) | offhash-two | 1.764 | 98.574 | 94.664 | 92.123 | 85.325 | 0.094 | 0 |
| Coarse-on-Fine Contact | screened | st-knn (hash s=2) | baseline | 1.258 | 99.184 | 94.968 | 95.740 | 92.157 | 0.572 | 0 |
| Coarse-on-Fine Contact | screened | st-knn (hash s=2) | offhash-two | 1.406 | 99.186 | 94.975 | 95.856 | 92.179 | 0.572 | 0 |
| Coarse-on-Fine Contact | screened | st-knn (hash s=1) | baseline | 1.396 | 99.979 | 94.928 | 97.075 | 92.466 | 0.574 | 0 |
| Coarse-on-Fine Contact | screened | st-knn (hash s=1) | offhash-two | 1.350 | 99.981 | 94.975 | 97.076 | 92.483 | 0.574 | 0 |
