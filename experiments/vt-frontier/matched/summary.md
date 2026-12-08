# Closest-remaining vs. selective secondary VT refinement

Metal device: Apple M1. Four order-balanced rounds, hash stride 2, three timing passes per invocation.
A is the closest-remaining control. B is PR #32. Both apply the same existence gate to their own pre-refinement Top-4.
The gate and three edge-neighbor visits per selected seed agree for identical states. Different chosen seeds can change later states and gate activations.
GPU time includes the whole ST-kNN command buffer; actual expansion counts were not instrumented.
Cells give medians [minimum, maximum]. Differences are B minus A and recall differences are percentage points.

## 32K Single-Layer Fold

First-contact denominator 197,518. Frame checksum 525086.9585777236.

| Metric | A: nearest gated | B: selective | Median B − median A | Paired B − A in round order |
|---|---:|---:|---:|---:|
| first_contact_vt_same_frame | 86.48 [86.42, 86.54] | 99.33 [99.31, 99.35] | +12.85 | +12.90, +12.83, +12.90, +12.77 |
| first_contact_vt_within_1 | 93.20 [93.15, 93.27] | 99.54 [99.52, 99.54] | +6.34 | +6.38, +6.30, +6.39, +6.25 |
| vt_crit | 95.76 [95.71, 95.82] | 99.79 [99.77, 99.81] | +4.02 | +4.04, +4.09, +4.00, +3.96 |
| ee_crit | 97.37 [97.36, 97.39] | 98.83 [98.83, 98.84] | +1.46 | +1.44, +1.47, +1.45, +1.47 |
| vt_top4 | 93.06 [93.05, 93.07] | 99.34 [99.33, 99.35] | +6.28 | +6.29, +6.30, +6.28, +6.26 |
| ee_top4 | 94.02 [93.96, 94.04] | 95.79 [95.77, 95.81] | +1.77 | +1.74, +1.79, +1.74, +1.84 |
| gpu_ms_median | 2.961 [2.835, 2.999] | 2.949 [2.737, 2.970] | -0.012 | +0.006, -0.011, -0.099, -0.047 |
| gpu_ms_min | 2.131 [2.129, 2.160] | 2.201 [2.165, 2.222] | +0.070 | +0.033, +0.092, +0.034, +0.080 |
| avg_vt_pairs | 129599.55 [129599.00, 129600.00] | 129598.85 [129598.70, 129600.00] | -0.70 | +1.00, -0.30, -1.10, -1.30 |
| avg_ee_pairs | 384899.80 [384876.95, 384913.55] | 385309.30 [385289.05, 385327.80] | +409.50 | +403.60, +414.25, +412.10, +415.40 |
| invalid | 0 [0, 0] | 0 [0, 0] | +0 | +0, +0, +0, +0 |

## 32K Two-Layer Shear

First-contact denominator 479,067. Frame checksum 7358.15802434696.

| Metric | A: nearest gated | B: selective | Median B − median A | Paired B − A in round order |
|---|---:|---:|---:|---:|
| first_contact_vt_same_frame | 97.32 [97.31, 97.33] | 96.75 [96.72, 96.76] | -0.58 | -0.56, -0.62, -0.57, -0.57 |
| first_contact_vt_within_1 | 99.38 [99.37, 99.39] | 99.53 [99.53, 99.54] | +0.15 | +0.16, +0.15, +0.17, +0.14 |
| vt_crit | 97.51 [97.47, 97.54] | 98.12 [98.11, 98.14] | +0.61 | +0.63, +0.59, +0.68, +0.57 |
| ee_crit | 99.99 [99.99, 99.99] | 99.99 [99.98, 99.99] | -0.00 | -0.00, +0.00, -0.00, +0.00 |
| vt_top4 | 97.57 [97.55, 97.59] | 97.77 [97.75, 97.79] | +0.20 | +0.19, +0.19, +0.23, +0.18 |
| ee_top4 | 95.93 [95.90, 95.94] | 95.92 [95.91, 95.93] | -0.00 | -0.03, -0.01, +0.04, -0.00 |
| gpu_ms_median | 2.601 [2.449, 2.738] | 2.703 [2.478, 2.745] | +0.102 | -0.041, +0.271, -0.260, +0.270 |
| gpu_ms_min | 1.519 [1.510, 1.551] | 1.528 [1.502, 1.564] | +0.009 | -0.008, +0.045, +0.026, -0.040 |
| avg_vt_pairs | 129823.10 [129821.65, 129825.00] | 129823.35 [129822.60, 129824.80] | +0.25 | +1.25, +1.30, +1.10, -2.40 |
| avg_ee_pairs | 361518.00 [361336.50, 361600.35] | 361395.97 [361386.20, 361441.40] | -122.03 | -142.65, -59.15, +49.70, -201.20 |
| invalid | 0 [0, 0] | 0 [0, 0] | +0 | +0, +0, +0, +0 |

