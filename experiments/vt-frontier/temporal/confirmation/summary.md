# Suite v3 temporal-pull comparison

Median across 4 rounds per arm. Ranges are the observed minimum and maximum.
Timing measures the GPU command buffer. Input checksums and oracle first-contact denominators match across all runs.

## 32K Single-Layer Fold

Oracle first contacts per run: 197,518.

| Metric | baseline | offhash-two |
|---|---:|---:|
| first_contact_vt_same_frame | 99.83 [99.82, 99.83] | 99.84 [99.83, 99.84] |
| first_contact_vt_within_1 | 99.92 [99.92, 99.92] | 99.93 [99.92, 99.94] |
| vt_crit | 99.84 [99.82, 99.84] | 99.85 [99.84, 99.86] |
| ee_crit | 98.83 [98.83, 98.84] | 98.83 [98.83, 98.84] |
| vt_top4 | 99.47 [99.47, 99.49] | 99.50 [99.49, 99.51] |
| ee_top4 | 95.50 [95.47, 95.52] | 95.34 [95.32, 95.37] |
| gpu_ms_median | 2.952 [2.892, 3.009] | 2.990 [2.950, 3.014] |
| gpu_ms_min | 2.177 [2.170, 2.208] | 2.239 [2.230, 2.309] |
| avg_vt_pairs | 129600.00 [129600.00, 129600.00] | 129600.00 [129600.00, 129600.00] |
| avg_ee_pairs | 385285.15 [385274.30, 385297.15] | 385267.57 [385259.50, 385274.25] |
| invalid | 0 [0, 0] | 0 [0, 0] |

## 32K Two-Layer Shear

Oracle first contacts per run: 479,067.

| Metric | baseline | offhash-two |
|---|---:|---:|
| first_contact_vt_same_frame | 99.31 [99.30, 99.32] | 99.87 [99.87, 99.88] |
| first_contact_vt_within_1 | 99.94 [99.94, 99.94] | 99.94 [99.94, 99.94] |
| vt_crit | 99.76 [99.75, 99.77] | 99.76 [99.75, 99.77] |
| ee_crit | 99.99 [99.99, 99.99] | 99.99 [99.99, 99.99] |
| vt_top4 | 99.20 [99.20, 99.21] | 99.23 [99.23, 99.24] |
| ee_top4 | 95.90 [95.87, 95.91] | 95.87 [95.86, 95.90] |
| gpu_ms_median | 3.171 [3.022, 4.285] | 2.945 [2.536, 4.302] |
| gpu_ms_min | 1.565 [1.555, 1.592] | 1.618 [1.591, 1.735] |
| avg_vt_pairs | 129882.00 [129881.15, 129882.60] | 129893.70 [129892.60, 129894.75] |
| avg_ee_pairs | 361518.80 [361496.55, 361543.70] | 361491.08 [361266.65, 361634.35] |
| invalid | 0 [0, 0] | 0 [0, 0] |

## 10K Unstructured Fold

Oracle first contacts per run: 78,570.

| Metric | baseline | offhash-two |
|---|---:|---:|
| first_contact_vt_same_frame | 99.36 [99.35, 99.37] | 99.63 [99.62, 99.64] |
| first_contact_vt_within_1 | 99.90 [99.89, 99.91] | 99.94 [99.93, 99.94] |
| vt_crit | 99.74 [99.74, 99.75] | 99.84 [99.83, 99.84] |
| ee_crit | 97.33 [97.33, 97.52] | 97.29 [97.25, 97.30] |
| vt_top4 | 96.29 [96.28, 96.31] | 96.50 [96.49, 96.52] |
| ee_top4 | 91.59 [91.57, 91.67] | 91.60 [91.58, 91.60] |
| gpu_ms_median | 1.468 [1.277, 4.383] | 1.514 [0.980, 1.707] |
| gpu_ms_min | 0.803 [0.762, 0.860] | 0.874 [0.811, 1.055] |
| avg_vt_pairs | 37332.30 [37330.16, 37336.12] | 37342.10 [37341.08, 37344.32] |
| avg_ee_pairs | 95326.46 [95311.12, 95345.52] | 95330.76 [95330.00, 95340.88] |
| invalid | 0 [0, 0] | 0 [0, 0] |

## Coarse-on-Fine Contact

Oracle first contacts per run: 66,642.

| Metric | baseline | offhash-two |
|---|---:|---:|
| first_contact_vt_same_frame | 97.71 [97.70, 97.73] | 97.76 [97.75, 97.77] |
| first_contact_vt_within_1 | 99.64 [99.63, 99.64] | 99.64 [99.63, 99.64] |
| vt_crit | 99.19 [99.17, 99.20] | 99.20 [99.20, 99.21] |
| ee_crit | 94.99 [94.95, 95.04] | 94.97 [94.96, 94.99] |
| vt_top4 | 95.74 [95.73, 95.75] | 95.87 [95.85, 95.87] |
| ee_top4 | 92.15 [92.13, 92.18] | 92.17 [92.16, 92.18] |
| gpu_ms_median | 1.036 [0.909, 1.191] | 0.974 [0.927, 1.035] |
| gpu_ms_min | 0.678 [0.623, 0.723] | 0.687 [0.648, 0.724] |
| avg_vt_pairs | 27558.48 [27558.20, 27559.24] | 27578.48 [27578.36, 27579.00] |
| avg_ee_pairs | 58527.40 [58526.08, 58543.20] | 58536.52 [58532.72, 58541.52] |
| invalid | 0 [0, 0] | 0 [0, 0] |

