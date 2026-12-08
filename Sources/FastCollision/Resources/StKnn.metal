#include <metal_stdlib>
using namespace metal;

constant uint INVALID_ID = 0xffffffffu;
constant uint CAND_STRIDE = 4u;
constant uint CAND_K = 4u;
constant uint HASH_SLOTS_VT = 8u;
constant float LOCAL_CREASE_R2 = 0.0024f * 0.0024f;

struct StMetalParams {
    uint vertexCount;
    uint faceCount;
    uint edgeCount;
    uint maxVtPairs;
    uint maxEePairs;
    uint hashBuckets;
    uint hashMask;
    uint detectCount;
    float queryRadius;
    float localRestRadius;
    float invCellSize;
    float edgeParallelEps;
    uint facePatchCount;
    uint enablePatchCull;
    float invCellSizeE;
    uint doHash;            // 1 = rebuild lossy direct-slot hash + sample, 0 = 100% hash-free ST-Prop
};

struct PatchWorldData {
    float4 loMinCos;
    float4 hiUnused;
    float4 nBar;
};

inline float3 readV3(device const float* arr, uint idx) {
    uint o = idx * 3u;
    return float3(arr[o], arr[o + 1u], arr[o + 2u]);
}

inline uint hashCell3(int3 c, uint mask) {
    uint h = (uint(c.x) * 73856093u) + (uint(c.y) * 19349663u) + (uint(c.z) * 83492791u);
    return h & mask;
}

// Coincident corners reduce a face to one segment (or a point).
inline bool collapsedTriDistSq(float3 a, float3 b, float3 c, float3 p, thread float& distSq) {
    bool abCollapsed = all(a == b);
    if (!abCollapsed && !all(a == c) && !all(b == c)) return false;

    float3 edge = abCollapsed ? c - a : b - a;
    float3 ap = p - a;
    float lenSq = dot(edge, edge);
    float t = lenSq > 0.0f ? saturate(dot(ap, edge) / lenSq) : 0.0f;
    float3 diff = ap - t * edge;
    distSq = dot(diff, diff);
    return true;
}

inline float triangleDistSq(float3 a, float3 b, float3 c, float3 p) {
    float collapsedD2;
    if (collapsedTriDistSq(a, b, c, p, collapsedD2)) return collapsedD2;

    float3 ab = b - a;
    float3 ac = c - a;
    float3 ap = p - a;
    float d1 = dot(ab, ap), d2 = dot(ac, ap);
    if (d1 <= 0.0f && d2 <= 0.0f) return dot(ap, ap);

    float3 bp = p - b;
    float d3 = dot(ab, bp), d4 = dot(ac, bp);
    if (d3 >= 0.0f && d4 <= d3) return dot(bp, bp);

    float vc = d1 * d4 - d3 * d2;
    if (vc <= 0.0f && d1 >= 0.0f && d3 <= 0.0f) {
        float3 diff = ap - (d1 / (d1 - d3)) * ab;
        return dot(diff, diff);
    }

    float3 cp = p - c;
    float d5 = dot(ab, cp), d6 = dot(ac, cp);
    if (d6 >= 0.0f && d5 <= d6) return dot(cp, cp);

    float vb = d5 * d2 - d1 * d6;
    if (vb <= 0.0f && d2 >= 0.0f && d6 <= 0.0f) {
        float3 diff = ap - (d2 / (d2 - d6)) * ac;
        return dot(diff, diff);
    }

    float va = d3 * d6 - d5 * d4;
    if (va <= 0.0f && (d4 - d3) >= 0.0f && (d5 - d6) >= 0.0f) {
        float w = (d4 - d3) / ((d4 - d3) + (d5 - d6));
        float3 diff = bp - w * (c - b);
        return dot(diff, diff);
    }

    float denom = 1.0f / (va + vb + vc);
    float v = vb * denom;
    float w = vc * denom;
    float3 diff = ap - ab * v - ac * w;
    return dot(diff, diff);
}

inline float closestEdgeEdgeDistSqFast(float3 p1, float3 d1, float a, float invA,
                                       float3 p2, float3 d2, float e, float invE) {
    float3 r = p1 - p2;
    float f = dot(d2, r);
    float c = dot(d1, r);
    float b = dot(d1, d2);
    // |d1 x d2|^2 equals a*e - b*b, but the subtraction cancels for nearly parallel edges, and the
    // old absolute 1e-12 cutoff treated every pair within ~0.6 deg (1 cm edges) to ~2 deg (5 mm
    // edges) as parallel, overestimating their distance. Use the cross products, with a cutoff
    // relative to the edge lengths. (d2 x r).(d1 x d2) equals b*f - c*e.
    float3 n = cross(d1, d2);
    float denom = dot(n, n);
    float s = (denom > 1.0e-12f * a * e) ? saturate(dot(cross(d2, r), n) / denom) : 0.0f;
    float t = (b * s + f) * invE;
    if (t <= 0.0f) {
        t = 0.0f;
        s = saturate(-c * invA);
    } else if (t >= 1.0f) {
        t = 1.0f;
        s = saturate((b - c) * invA);
    }
    float3 diff = (p1 + d1 * s) - (p2 + d2 * t);
    return dot(diff, diff);
}

// ---------- Kept for compatibility ----------
kernel void st_patch_bounds(
    constant StMetalParams& u [[buffer(0)]],
    device const float* pos [[buffer(1)]],
    device const uint* faces [[buffer(2)]],
    device PatchWorldData* patchWorld [[buffer(3)]],
    device atomic_uint* activePatchCount [[buffer(4)]],
    uint fp [[threadgroup_position_in_grid]],
    uint lid [[thread_index_in_threadgroup]]
) {
    if (fp == 0u && lid == 0u) atomic_store_explicit(&activePatchCount[0], 0u, memory_order_relaxed);
    if (fp >= u.facePatchCount) return;
    if (lid == 0u) {
        patchWorld[fp].loMinCos = float4(0.0f);
        patchWorld[fp].hiUnused = float4(0.0f);
        patchWorld[fp].nBar = float4(0.0f, 1.0f, 0.0f, 0.0f);
    }
}

kernel void st_patch_cull(
    constant StMetalParams& u [[buffer(0)]],
    device const PatchWorldData* patchWorld [[buffer(1)]],
    device const float4* patchRestBounds [[buffer(2)]],
    device uint* patchActive [[buffer(3)]],
    device atomic_uint* activePatchCount [[buffer(4)]],
    uint fp [[thread_position_in_grid]]
) {
    if (fp >= u.facePatchCount) return;
    patchActive[fp] = 1u;
    atomic_fetch_add_explicit(&activePatchCount[0], 1u, memory_order_relaxed);
}

inline uint mix32(uint x) {
    x ^= x >> 16u;
    x *= 0x85ebca6bu;
    x ^= x >> 13u;
    x *= 0xc2b2ae35u;
    x ^= x >> 16u;
    return x;
}

// ---------- Kernel 1: Clear pair counters, per-step faceWitnessOut, and hash counts (when doHash != 0) ----------
kernel void st_clear_hash(
    constant StMetalParams& u [[buffer(0)]],
    device uint* faceHashCount [[buffer(1)]],
    device atomic_uint* pairCounts [[buffer(2)]],
    device uint* faceWitnessOut [[buffer(3)]],
    uint gid [[thread_position_in_grid]]
) {
    if (gid == 0u) {
        atomic_store_explicit(&pairCounts[0], 0u, memory_order_relaxed);
        atomic_store_explicit(&pairCounts[1], 0u, memory_order_relaxed);
    }
    uint idx = gid * 4u;
    if (idx + 3u < u.faceCount) {
        *(device uint4*)(faceWitnessOut + idx) = uint4(INVALID_ID);
    } else {
        for (uint k = 0u; k < 4u; k++) {
            if (idx + k < u.faceCount) {
                faceWitnessOut[idx + k] = INVALID_ID;
            }
        }
    }
    if (u.doHash == 0u) return;
    if (idx + 3u < u.hashBuckets) {
        *(device uint4*)(faceHashCount + idx) = uint4(0u);
    } else {
        for (uint k = 0u; k < 4u; k++) {
            if (idx + k < u.hashBuckets) {
                faceHashCount[idx + k] = 0u;
            }
        }
    }
}

// ---------- Kernel 2: Orientation-Stratified 2x4 Split-Slot Face Sampler ----------
kernel void st_insert_hash(
    constant StMetalParams& u [[buffer(0)]],
    device const float* pos [[buffer(1)]],
    device const uint* faces [[buffer(2)]],
    device atomic_uint* faceHashCount [[buffer(3)]],
    device atomic_uint* faceHashSlots [[buffer(4)]],
    device const uint* vertAux4 [[buffer(5)]],
    uint gid [[thread_position_in_grid]]
) {
    if (gid < u.faceCount) {
        uint fo = gid * 3u;
        uint la = faces[fo];
        float3 a = readV3(pos, la);
        float3 b = readV3(pos, faces[fo + 1u]);
        float3 c = readV3(pos, faces[fo + 2u]);
        float3 cent = (a + b + c) * (1.0f / 3.0f);
        int3 cell = int3(floor(cent * u.invCellSize));
        uint h = hashCell3(cell, u.hashMask);

        // Split each 8-slot bucket into two 4-slot orientation/component strata so opposing
        // folded or stacked sheets cannot drown one another in dense cells.
        float3 n = cross(b - a, c - a);
        uint hemi = (n.x + 1.37f * n.y + 1.73f * n.z >= 0.0f) ? 1u : 0u;
        uint side = (vertAux4[la * 4u + 3u] & 1u) ^ hemi;
        uint sh = side * 16u;
        uint cur = (atomic_load_explicit(&faceHashCount[h], memory_order_relaxed) >> sh) & 0xFFFFu;
        if (cur < 4u) {
            uint old = atomic_fetch_add_explicit(&faceHashCount[h], 1u << sh, memory_order_relaxed);
            uint sl = (old >> sh) & 0xFFFFu;
            if (sl < 4u) {
                atomic_store_explicit(&faceHashSlots[h * 8u + side * 4u + sl], gid, memory_order_relaxed);
            }
        } else {
            uint pr = mix32(gid ^ (u.detectCount * 2654435761u));
            if ((pr & 7u) == 0u) {
                atomic_store_explicit(&faceHashSlots[h * 8u + side * 4u + ((pr >> 3u) & 3u)], gid, memory_order_relaxed);
            }
        }
    }
}

// ---------- Top-4 Register Cache Helpers ----------
inline void tryInsertTopK(
    uint candId, float d2, bool isLocal,
    thread uint* bestId, thread float* bestD2, thread uint& bestLocMask,
    thread uint& worstIdx, thread float& worstD2
) {
    if (d2 >= worstD2) return;
    bestId[worstIdx] = candId;
    bestD2[worstIdx] = d2;
    bestLocMask = isLocal ? (bestLocMask | (1u << worstIdx)) : (bestLocMask & ~(1u << worstIdx));
    uint wIdx = 0u;
    float wVal = bestD2[0];
    for (uint k = 1u; k < CAND_K; k++) {
        if (bestD2[k] > wVal) {
            wVal = bestD2[k];
            wIdx = k;
        }
    }
    worstIdx = wIdx;
    worstD2 = wVal;
}

inline void swapCandSlots(
    uint i, uint j,
    thread uint* bestId, thread float* bestD2, thread uint& bestLocMask
) {
    uint tid = bestId[i];
    float td = bestD2[i];
    bestId[i] = bestId[j];
    bestD2[i] = bestD2[j];
    bestId[j] = tid;
    bestD2[j] = td;
    uint bi = (bestLocMask >> i) & 1u;
    uint bj = (bestLocMask >> j) & 1u;
    if (bi != bj) {
        bestLocMask ^= ((1u << i) | (1u << j));
    }
}

inline bool alreadyInTopK(uint candId, thread const uint* bestId) {
    return (bestId[0] == candId) || (bestId[1] == candId) || (bestId[2] == candId) || (bestId[3] == candId);
}

inline bool inUint4(uint x, uint4 v) {
    return (x == v.x) || (x == v.y) || (x == v.z) || (x == v.w);
}

inline bool isInRing6(uint x, thread const uint* ring6) {
    return (x == ring6[0]) || (x == ring6[1]) || (x == ring6[2]) || (x == ring6[3]) || (x == ring6[4]) || (x == ring6[5]);
}

inline void evalFaceCand(
    uint v, float3 p, thread const uint* ring6, uint f,
    device const float* pos, device const uint* faces,
    thread uint* bestId, thread float* bestD2, thread uint& bestLocMask,
    thread uint& worstIdx, thread float& worstD2
) {
    if (f == INVALID_ID || alreadyInTopK(f, bestId)) return;
    uint fo = f * 3u;
    uint la = faces[fo], lb = faces[fo + 1u], lc = faces[fo + 2u];
    if (v == la || v == lb || v == lc) return;
    float3 a = readV3(pos, la);
    float3 b = readV3(pos, lb);
    float3 c = readV3(pos, lc);
    float3 triLo = min(a, min(b, c));
    float3 triHi = max(a, max(b, c));
    float3 gap = max(max(p - triHi, triLo - p), float3(0.0f));
    float gap2 = dot(gap, gap);
    if (gap2 >= worstD2) return;
    float d2 = triangleDistSq(a, b, c, p);
    if (d2 < worstD2) {
        // Only a candidate entering Top-4 can be rejected by the crease guard.
        bool isLocal = isInRing6(la, ring6) || isInRing6(lb, ring6) || isInRing6(lc, ring6);
        if (isLocal && (gap2 > LOCAL_CREASE_R2 || d2 > LOCAL_CREASE_R2)) return;
        tryInsertTopK(f, d2, isLocal, bestId, bestD2, bestLocMask, worstIdx, worstD2);
    }
}

// ---------- Kernel 3: Dual-Frontier Spatio-Temporal Graph-JFA + Stratified Sampler VT Propagation ----------
kernel void st_prop_vt(
    constant StMetalParams& u [[buffer(0)]],
    device const float* pos [[buffer(1)]],
    device const uint* faces [[buffer(2)]],
    device const uint* vertGraph8 [[buffer(3)]],
    device const uint* faceAdj4 [[buffer(4)]],
    device const uint* faceHashCount [[buffer(5)]],
    device const uint* faceHashSlots [[buffer(6)]],
    device const uint* vtCandIn [[buffer(7)]],
    device uint* vtCandOut [[buffer(8)]],
    device atomic_uint* pairCounts [[buffer(9)]],
    device uint* vtPairV [[buffer(10)]],
    device uint* vtPairF [[buffer(11)]],
    device const uint* vertAux4 [[buffer(12)]],
    device const uint* faceWitnessIn [[buffer(13)]],
    device atomic_uint* faceWitnessOut [[buffer(14)]],
    uint v [[thread_position_in_grid]],
    uint lane [[thread_index_in_simdgroup]]
) {
    uint emitF[CAND_K];
    uint emitCnt = 0u;

    if (v < u.vertexCount) {
        uint4 own = ((device const uint4*)vtCandIn)[v];
        uint4 aux = ((device const uint4*)vertAux4)[v];
        uint gBase = v * 8u;
        uint ring6[6];
        uint nbr0[6];
        bool hasSeed = (own.x != INVALID_ID);
        for (uint k = 0u; k < 6u; k++) {
            uint nv = vertGraph8[gBase + k];
            ring6[k] = nv;
            uint c0 = (nv != INVALID_ID) ? vtCandIn[nv * CAND_STRIDE] : INVALID_ID;
            nbr0[k] = c0;
            if (c0 != INVALID_ID) hasSeed = true;
        }
        uint revF = (aux.x != INVALID_ID) ? faceWitnessIn[aux.x] : INVALID_ID;
        if (revF != INVALID_ID) hasSeed = true;

        if (u.doHash == 0u && !hasSeed) {
            ((device uint4*)vtCandOut)[v] = uint4(INVALID_ID);
        } else {
            float3 p = readV3(pos, v);
            float trackR2 = u.queryRadius * u.queryRadius;

            uint bestId[CAND_K];
            float bestD2[CAND_K];
            for (uint k = 0u; k < CAND_K; k++) {
                bestId[k] = INVALID_ID;
                bestD2[k] = trackR2;
            }
            uint bestLocMask = 0u;
            uint worstIdx = 0u;
            float worstD2 = trackR2;

            // 1) Own temporal candidates
            evalFaceCand(v, p, ring6, own.x, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
            evalFaceCand(v, p, ring6, own.y, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
            evalFaceCand(v, p, ring6, own.z, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
            evalFaceCand(v, p, ring6, own.w, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);

            // 2) Graph-JFA: pull top-2 temporal candidates from 1-ring vertex neighbors
            for (uint k = 0u; k < 6u; k++) {
                if (nbr0[k] != INVALID_ID) {
                    evalFaceCand(v, p, ring6, nbr0[k], pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    evalFaceCand(v, p, ring6, vtCandIn[ring6[k] * CAND_STRIDE + 1u], pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                }
            }

            // 2b) Bidirectional reverse-witness from previous step's opposing VT contact
            if (revF != INVALID_ID) {
                evalFaceCand(v, p, ring6, revF, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
            }

            // 3) Rest-nearest 1-ring crease seeds + 2x4 orientation-stratified 2x2x2 spatial sampler
            if (u.doHash != 0u) {
                evalFaceCand(v, p, ring6, aux.y, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                evalFaceCand(v, p, ring6, aux.z, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);

                float invC = u.invCellSize;
                int3 c0 = int3(floor(p * invC - 0.5f));
                for (int dz = 0; dz <= 1; dz++) {
                    for (int dy = 0; dy <= 1; dy++) {
                        for (int dx = 0; dx <= 1; dx++) {
                            uint h = hashCell3(c0 + int3(dx, dy, dz), u.hashMask);
                            uint raw = faceHashCount[h];
                            if (raw == 0u) continue;
                            uint cnt0 = min(raw & 0xFFFFu, 4u);
                            uint cnt1 = min(raw >> 16u, 4u);
                            uint hBase = h * 8u;
                            for (uint s = 0u; s < cnt0; s++) {
                                evalFaceCand(v, p, ring6, faceHashSlots[hBase + s], pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                            }
                            for (uint s = 0u; s < cnt1; s++) {
                                evalFaceCand(v, p, ring6, faceHashSlots[hBase + 4u + s], pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                            }
                        }
                    }
                }
            }

            // 4) Dual-frontier post-JFA 1-ring face expansion: expand around closest face AND
            //    around the closest non-local (or non-adjacent critical) secondary frontier so
            //    same-sheet local creases cannot starve cross-layer face refinement.
            uint min0 = 0u;
            for (uint k = 1u; k < CAND_K; k++) {
                if (bestD2[k] < bestD2[min0]) min0 = k;
            }
            uint bestF0 = bestId[min0];
            if (bestF0 != INVALID_ID) {
                uint4 adj0 = ((device const uint4*)faceAdj4)[bestF0];
                bool loc0 = (bestLocMask & (1u << min0)) != 0u;
                float critR2 = 0.25f * trackR2;
                uint secF = INVALID_ID;
                float secD2 = trackR2;
                for (uint k = 0u; k < CAND_K; k++) {
                    uint fk = bestId[k];
                    if (fk == INVALID_ID || fk == bestF0) continue;
                    bool locK = (bestLocMask & (1u << k)) != 0u;
                    bool distinct = loc0 ? (!locK) : (bestD2[k] < critR2 && !inUint4(fk, adj0));
                    if (distinct && bestD2[k] < secD2) {
                        secD2 = bestD2[k];
                        secF = fk;
                    }
                }
                evalFaceCand(v, p, ring6, adj0.x, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                evalFaceCand(v, p, ring6, adj0.y, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                evalFaceCand(v, p, ring6, adj0.z, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                if (secF != INVALID_ID) {
                    uint4 adjS = ((device const uint4*)faceAdj4)[secF];
                    evalFaceCand(v, p, ring6, adjS.x, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    evalFaceCand(v, p, ring6, adjS.y, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    evalFaceCand(v, p, ring6, adjS.z, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                }
                for (uint k = 0u; k < CAND_K; k++) {
                    if (bestD2[k] < bestD2[min0]) min0 = k;
                }
            }
            if (min0 != 0u) {
                swapCandSlots(0u, min0, bestId, bestD2, bestLocMask);
            }
            // Dual-frontier slot-1 promotion: when slot 0 is a local crease, keep the closest
            // non-local contact in slot 1 so 1-ring Graph-JFA (step 2) propagates both sheets.
            uint min1 = 1u;
            if (bestId[0] != INVALID_ID && (bestLocMask & 1u) != 0u) {
                uint bestDistIdx = 1u;
                uint bestNonLocIdx = INVALID_ID;
                float bestNonLocD2 = trackR2;
                for (uint k = 1u; k < CAND_K; k++) {
                    if (bestD2[k] < bestD2[bestDistIdx]) bestDistIdx = k;
                    if (bestId[k] != INVALID_ID && (bestLocMask & (1u << k)) == 0u && bestD2[k] < bestNonLocD2) {
                        bestNonLocD2 = bestD2[k];
                        bestNonLocIdx = k;
                    }
                }
                min1 = (bestNonLocIdx != INVALID_ID) ? bestNonLocIdx : bestDistIdx;
            } else {
                for (uint k = 2u; k < CAND_K; k++) {
                    if (bestD2[k] < bestD2[min1]) min1 = k;
                }
            }
            if (min1 != 1u) {
                swapCandSlots(1u, min1, bestId, bestD2, bestLocMask);
            }

            ((device uint4*)vtCandOut)[v] = uint4(bestId[0], bestId[1], bestId[2], bestId[3]);

            // Scatter non-local reverse witnesses for next-step VT and same-step EE discovery.
            if (aux.x != INVALID_ID && bestId[0] != INVALID_ID) {
                if ((bestLocMask & 1u) == 0u) {
                    if (atomic_load_explicit(&faceWitnessOut[bestId[0]], memory_order_relaxed) != aux.x) {
                        atomic_store_explicit(&faceWitnessOut[bestId[0]], aux.x, memory_order_relaxed);
                    }
                }
                if (bestId[1] != INVALID_ID && (bestLocMask & 2u) == 0u) {
                    if (atomic_load_explicit(&faceWitnessOut[bestId[1]], memory_order_relaxed) != aux.x) {
                        atomic_store_explicit(&faceWitnessOut[bestId[1]], aux.x, memory_order_relaxed);
                    }
                }
            }

            for (uint k = 0u; k < CAND_K; k++) {
                uint fid = bestId[k];
                if (fid != INVALID_ID) {
                    emitF[emitCnt++] = fid;
                }
            }
        }
    }

    uint sgTotal = simd_sum(emitCnt);
    if (sgTotal > 0u) {
        uint sgBase = 0u;
        if (lane == 0u) {
            sgBase = atomic_fetch_add_explicit(&pairCounts[0], sgTotal, memory_order_relaxed);
        }
        sgBase = simd_broadcast_first(sgBase);
        uint dst = sgBase + simd_prefix_exclusive_sum(emitCnt);
        uint maxW = (dst < u.maxVtPairs) ? min(emitCnt, u.maxVtPairs - dst) : 0u;
        for (uint k = 0u; k < maxW; k++) {
            vtPairV[dst + k] = v;
            vtPairF[dst + k] = emitF[k];
        }
    }
}

inline void evalEdgeCand(
    uint e, uint u0, uint u1, float3 p0, float3 d1, float aLenSq, float invA, float3 loP, float3 hiP,
    thread const uint* adjU0, thread const uint* adjU1, uint oe,
    device const float* pos, device const uint* edges,
    thread uint* bestId, thread float* bestD2, thread uint& bestLocMask,
    thread uint& worstIdx, thread float& worstD2
) {
    if (oe == INVALID_ID || oe <= e || alreadyInTopK(oe, bestId)) return;
    uint eo = oe * 2u;
    uint v0 = edges[eo], v1 = edges[eo + 1u];
    if (u0 == v0 || u0 == v1 || u1 == v0 || u1 == v1) return;
    float3 q0 = readV3(pos, v0);
    float3 d2 = readV3(pos, v1) - q0;
    float3 q1 = q0 + d2;
    float3 loQ = min(q0, q1);
    float3 hiQ = max(q0, q1);
    float3 gap = max(max(loP - hiQ, loQ - hiP), float3(0.0f));
    float gap2 = dot(gap, gap);
    if (gap2 >= worstD2) return;
    float eLenSq = dot(d2, d2);
    float invE = (eLenSq > 1.0e-12f) ? (1.0f / eLenSq) : 0.0f;
    float dist2 = closestEdgeEdgeDistSqFast(p0, d1, aLenSq, invA, q0, d2, eLenSq, invE);
    if (dist2 < worstD2) {
        // Only a candidate entering Top-4 can be rejected by the crease guard.
        bool isLocal = isInRing6(v0, adjU0) || isInRing6(v1, adjU0) || isInRing6(v0, adjU1) || isInRing6(v1, adjU1);
        if (isLocal && (gap2 > LOCAL_CREASE_R2 || dist2 > LOCAL_CREASE_R2)) return;
        tryInsertTopK(oe, dist2, isLocal, bestId, bestD2, bestLocMask, worstIdx, worstD2);
    }
}

inline void evalEdgeRing4(
    uint e, uint u0, uint u1, float3 p0, float3 d1, float aLenSq, float invA, float3 loP, float3 hiP,
    thread const uint* adjU0, thread const uint* adjU1, uint oe,
    thread uint& r0, thread uint& r1, thread uint& r2, thread uint& r3,
    device const float* pos, device const uint* edges,
    thread uint* bestId, thread float* bestD2, thread uint& bestLocMask,
    thread uint& worstIdx, thread float& worstD2
) {
    if (oe == INVALID_ID || oe <= e || oe == r0 || oe == r1 || oe == r2 || oe == r3) return;
    r3 = r2;
    r2 = r1;
    r1 = r0;
    r0 = oe;
    evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, oe, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
}

// ---------- Kernel 4: VT-Face-Derived + Reverse-Witness + Graph-JFA EE Propagation (Zero Edge Hash!) ----------
kernel void st_prop_ee(
    constant StMetalParams& u [[buffer(0)]],
    device const float* pos [[buffer(1)]],
    device const uint* edges [[buffer(2)]],
    device const uint* edgeAdj8 [[buffer(3)]],
    device const uint* vtCandOut [[buffer(4)]],
    device const uint* faceEdges [[buffer(5)]],
    device const uint* eeCandIn [[buffer(6)]],
    device uint* eeCandOut [[buffer(7)]],
    device atomic_uint* pairCounts [[buffer(8)]],
    device uint* eePair0 [[buffer(9)]],
    device uint* eePair1 [[buffer(10)]],
    device const uint* vertGraph8 [[buffer(11)]],
    device const uint* faceHashCount [[buffer(12)]],
    device const uint* faceHashSlots [[buffer(13)]],
    device const uint* edgeFaces2 [[buffer(14)]],
    device const uint* faceWitnessOut [[buffer(15)]],
    uint e [[thread_position_in_grid]],
    uint lane [[thread_index_in_simdgroup]]
) {
    uint emitE[CAND_K];
    uint emitCnt = 0u;

    if (e < u.edgeCount) {
        uint eo = e * 2u;
        uint u0 = edges[eo];
        uint u1 = edges[eo + 1u];
        uint4 vt0 = ((device const uint4*)vtCandOut)[u0];
        uint4 vt1 = ((device const uint4*)vtCandOut)[u1];
        uint4 own = ((device const uint4*)eeCandIn)[e];
        uint gBase = e * 8u;
        uint nbrE[6] = { INVALID_ID, INVALID_ID, INVALID_ID, INVALID_ID, INVALID_ID, INVALID_ID };
        uint nbrC[6] = { INVALID_ID, INVALID_ID, INVALID_ID, INVALID_ID, INVALID_ID, INVALID_ID };
        bool hasSeed = (own.x != INVALID_ID) || (vt0.x != INVALID_ID) || (vt1.x != INVALID_ID);
        for (uint k = 0u; k < 6u; k++) {
            uint ne = edgeAdj8[gBase + k];
            if (ne == INVALID_ID) break;
            nbrE[k] = ne;
            uint c0 = eeCandIn[ne * CAND_STRIDE];
            nbrC[k] = c0;
            if (c0 != INVALID_ID) hasSeed = true;
        }
        uint2 ef = ((device const uint2*)edgeFaces2)[e];
        uint wf0 = (ef.x != INVALID_ID) ? faceWitnessOut[ef.x] : INVALID_ID;
        uint wf1 = (ef.y != INVALID_ID) ? faceWitnessOut[ef.y] : INVALID_ID;
        if (wf0 != INVALID_ID || wf1 != INVALID_ID) hasSeed = true;

        // On hash steps an edge with no seeds only needs step 3b when it is longer than queryRadius;
        // for shorter edges, any face within 0.5*queryRadius of the midpoint is within queryRadius
        // of at least one endpoint and is already seeded by VT.
        if (!hasSeed && u.doHash == 0u) {
            ((device uint4*)eeCandOut)[e] = uint4(INVALID_ID);
        } else {
            float3 p0 = readV3(pos, u0);
            float3 d1 = readV3(pos, u1) - p0;
            float aLenSq = dot(d1, d1);
            float trackR2 = u.queryRadius * u.queryRadius;

            if (!hasSeed && aLenSq <= trackR2) {
                ((device uint4*)eeCandOut)[e] = uint4(INVALID_ID);
            } else {
                float3 p1 = p0 + d1;
                float invA = (aLenSq > 1.0e-12f) ? (1.0f / aLenSq) : 0.0f;
                float3 loP = min(p0, p1);
                float3 hiP = max(p0, p1);

                uint adjU0[6], adjU1[6];
                uint b0 = u0 * 8u, b1 = u1 * 8u;
                for (uint k = 0u; k < 6u; k++) {
                    adjU0[k] = vertGraph8[b0 + k];
                    adjU1[k] = vertGraph8[b1 + k];
                }

                uint bestId[CAND_K];
                float bestD2[CAND_K];
                for (uint k = 0u; k < CAND_K; k++) {
                    bestId[k] = INVALID_ID;
                    bestD2[k] = trackR2;
                }
                uint bestLocMask = 0u;
                uint worstIdx = 0u;
                float worstD2 = trackR2;

                // 1) Own temporal candidates
                evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, own.x, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, own.y, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, own.z, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, own.w, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);

                // 2) Graph-JFA: pull top-2 temporal candidates from 6 adjacent edges
                for (uint k = 0u; k < 6u; k++) {
                    if (nbrC[k] != INVALID_ID) {
                        evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, nbrC[k], pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                        evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, eeCandIn[nbrE[k] * CAND_STRIDE + 1u], pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    }
                }

                // 3) VT-Face-Derived + Same-Step Reverse-Witness EE with 4-register edge dedup
                uint r0 = INVALID_ID, r1 = INVALID_ID, r2 = INVALID_ID, r3 = INVALID_ID;
                uint candFaces[8] = { vt0.x, vt0.y, vt0.z, vt0.w, vt1.x, vt1.y, vt1.z, vt1.w };
                for (uint i = 0u; i < 8u; i++) {
                    uint f = candFaces[i];
                    if (f == INVALID_ID) continue;
                    bool dup = false;
                    for (uint j = 0u; j < i; j++) {
                        if (candFaces[j] == f) { dup = true; break; }
                    }
                    if (dup) continue;
                    uint feBase = f * 3u;
                    evalEdgeRing4(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, faceEdges[feBase + 0u], r0, r1, r2, r3, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    evalEdgeRing4(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, faceEdges[feBase + 1u], r0, r1, r2, r3, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    evalEdgeRing4(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, faceEdges[feBase + 2u], r0, r1, r2, r3, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                }
                if (wf0 != INVALID_ID && !inUint4(wf0, vt0) && !inUint4(wf0, vt1)) {
                    uint feBase = wf0 * 3u;
                    evalEdgeRing4(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, faceEdges[feBase + 0u], r0, r1, r2, r3, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    evalEdgeRing4(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, faceEdges[feBase + 1u], r0, r1, r2, r3, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    evalEdgeRing4(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, faceEdges[feBase + 2u], r0, r1, r2, r3, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                }
                if (wf1 != INVALID_ID && wf1 != wf0 && !inUint4(wf1, vt0) && !inUint4(wf1, vt1)) {
                    uint feBase = wf1 * 3u;
                    evalEdgeRing4(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, faceEdges[feBase + 0u], r0, r1, r2, r3, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    evalEdgeRing4(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, faceEdges[feBase + 1u], r0, r1, r2, r3, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    evalEdgeRing4(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, faceEdges[feBase + 2u], r0, r1, r2, r3, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                }

                // 3b) The endpoints' VT lists can miss faces near the middle of a long edge. While the face
                //     hash is fresh and the list still has an open slot, try the edges of the faces in the
                //     midpoint's stratified bucket.
                if (u.doHash != 0u && worstD2 == trackR2 && aLenSq > trackR2) {
                    float invC = u.invCellSize;
                    uint h = hashCell3(int3(floor((p0 + p1) * (0.5f * invC))), u.hashMask);
                    uint raw = faceHashCount[h];
                    if (raw != 0u) {
                        uint cnt0 = min(raw & 0xFFFFu, 4u);
                        uint cnt1 = min(raw >> 16u, 4u);
                        uint hBase = h * 8u;
                        for (uint s = 0u; s < cnt0; s++) {
                            uint feBase = faceHashSlots[hBase + s] * 3u;
                            evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, faceEdges[feBase + 0u], pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                            evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, faceEdges[feBase + 1u], pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                            evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, faceEdges[feBase + 2u], pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                        }
                        for (uint s = 0u; s < cnt1; s++) {
                            uint feBase = faceHashSlots[hBase + 4u + s] * 3u;
                            evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, faceEdges[feBase + 0u], pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                            evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, faceEdges[feBase + 1u], pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                            evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, faceEdges[feBase + 2u], pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                        }
                    }
                }

                // 4) Post-JFA 1-ring edge expansion around closest edge
                uint min0 = 0u;
                for (uint k = 1u; k < CAND_K; k++) {
                    if (bestD2[k] < bestD2[min0]) min0 = k;
                }
                uint bestE0 = bestId[min0];
                if (bestE0 != INVALID_ID) {
                    uint sBase = bestE0 * 8u;
                    for (uint k = 0u; k < 4u; k++) {
                        uint ne = edgeAdj8[sBase + k];
                        if (ne == INVALID_ID) break;
                        evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, ne, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    }
                    for (uint k = 0u; k < CAND_K; k++) {
                        if (bestD2[k] < bestD2[min0]) min0 = k;
                    }
                }
                if (min0 != 0u) {
                    swapCandSlots(0u, min0, bestId, bestD2, bestLocMask);
                }
                uint min1 = 1u;
                if (bestId[0] != INVALID_ID && (bestLocMask & 1u) != 0u) {
                    uint bestDistIdx = 1u;
                    uint bestNonLocIdx = INVALID_ID;
                    float bestNonLocD2 = trackR2;
                    for (uint k = 1u; k < CAND_K; k++) {
                        if (bestD2[k] < bestD2[bestDistIdx]) bestDistIdx = k;
                        if (bestId[k] != INVALID_ID && (bestLocMask & (1u << k)) == 0u && bestD2[k] < bestNonLocD2) {
                            bestNonLocD2 = bestD2[k];
                            bestNonLocIdx = k;
                        }
                    }
                    min1 = (bestNonLocIdx != INVALID_ID) ? bestNonLocIdx : bestDistIdx;
                } else {
                    for (uint k = 2u; k < CAND_K; k++) {
                        if (bestD2[k] < bestD2[min1]) min1 = k;
                    }
                }
                if (min1 != 1u) {
                    swapCandSlots(1u, min1, bestId, bestD2, bestLocMask);
                }

                ((device uint4*)eeCandOut)[e] = uint4(bestId[0], bestId[1], bestId[2], bestId[3]);
                for (uint k = 0u; k < CAND_K; k++) {
                    uint oid = bestId[k];
                    if (oid != INVALID_ID && oid > e) {
                        emitE[emitCnt++] = oid;
                    }
                }
            }
        }
    }

    uint sgTotal = simd_sum(emitCnt);
    if (sgTotal > 0u) {
        uint sgBase = 0u;
        if (lane == 0u) {
            sgBase = atomic_fetch_add_explicit(&pairCounts[1], sgTotal, memory_order_relaxed);
        }
        sgBase = simd_broadcast_first(sgBase);
        uint dst = sgBase + simd_prefix_exclusive_sum(emitCnt);
        uint maxW = (dst < u.maxEePairs) ? min(emitCnt, u.maxEePairs - dst) : 0u;
        for (uint k = 0u; k < maxW; k++) {
            eePair0[dst + k] = e;
            eePair1[dst + k] = emitE[k];
        }
    }
}
