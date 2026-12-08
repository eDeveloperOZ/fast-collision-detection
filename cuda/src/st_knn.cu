#include "fcd_internal.cuh"

namespace fcd {

__device__ __forceinline__ uint32_t hashCell3(int32_t cx, int32_t cy, int32_t cz, uint32_t mask) {
    const uint32_t h = (static_cast<uint32_t>(cx) * 73856093u)
                     + (static_cast<uint32_t>(cy) * 19349663u)
                     + (static_cast<uint32_t>(cz) * 83492791u);
    return h & mask;
}

__device__ __forceinline__ float triangleDistSq(float3 a, float3 b, float3 c, float3 p) {
    float collapsedD2;
    if (collapsedTriDistSq(a, b, c, p, collapsedD2)) return collapsedD2;

    const float3 ab = f3_sub(b, a);
    const float3 ac = f3_sub(c, a);
    const float3 ap = f3_sub(p, a);
    const float d1 = f3_dot(ab, ap), d2 = f3_dot(ac, ap);
    if (d1 <= 0.0f && d2 <= 0.0f) return f3_dot(ap, ap);

    const float3 bp = f3_sub(p, b);
    const float d3 = f3_dot(ab, bp), d4 = f3_dot(ac, bp);
    if (d3 >= 0.0f && d4 <= d3) return f3_dot(bp, bp);

    const float vc = d1 * d4 - d3 * d2;
    if (vc <= 0.0f && d1 >= 0.0f && d3 <= 0.0f) {
        const float3 diff = f3_fma(ab, -(d1 / (d1 - d3)), ap);
        return f3_dot(diff, diff);
    }

    const float3 cp = f3_sub(p, c);
    const float d5 = f3_dot(ab, cp), d6 = f3_dot(ac, cp);
    if (d6 >= 0.0f && d5 <= d6) return f3_dot(cp, cp);

    const float vb = d5 * d2 - d1 * d6;
    if (vb <= 0.0f && d2 >= 0.0f && d6 <= 0.0f) {
        const float3 diff = f3_fma(ac, -(d2 / (d2 - d6)), ap);
        return f3_dot(diff, diff);
    }

    const float va = d3 * d6 - d5 * d4;
    if (va <= 0.0f && (d4 - d3) >= 0.0f && (d5 - d6) >= 0.0f) {
        const float w = (d4 - d3) / ((d4 - d3) + (d5 - d6));
        const float3 diff = f3_fma(f3_sub(c, b), -w, bp);
        return f3_dot(diff, diff);
    }

    const float denom = 1.0f / (va + vb + vc);
    const float v = vb * denom;
    const float w = vc * denom;
    const float3 diff = f3_fma(ac, -w, f3_fma(ab, -v, ap));
    return f3_dot(diff, diff);
}

__device__ __forceinline__ float closestEdgeEdgeDistSqFast(
    float3 p1, float3 d1, float a, float invA,
    float3 p2, float3 d2, float e, float invE
) {
    const float3 r = f3_sub(p1, p2);
    const float f = f3_dot(d2, r);
    const float c = f3_dot(d1, r);
    const float b = f3_dot(d1, d2);
    const float3 n = f3_cross(d1, d2);
    const float denom = f3_dot(n, n);
    float s = (denom > 1.0e-12f * a * e)
            ? clamp01(f3_dot(f3_cross(d2, r), n) / denom)
            : 0.0f;
    float t = fmaf(b, s, f) * invE;
    if (t <= 0.0f) {
        t = 0.0f;
        s = clamp01(-c * invA);
    } else if (t >= 1.0f) {
        t = 1.0f;
        s = clamp01((b - c) * invA);
    }
    const float3 diff = f3_sub(f3_fma(d1, s, p1), f3_fma(d2, t, p2));
    return f3_dot(diff, diff);
}

__device__ __forceinline__ uint32_t mix32(uint32_t x) {
    x ^= x >> 16u;
    x *= 0x85ebca6bu;
    x ^= x >> 13u;
    x *= 0xc2b2ae35u;
    x ^= x >> 16u;
    return x;
}

// ---------- Kernel 1: Clear pair counters, per-step faceWitnessOut, and hash counts ----------
__global__ void st_clear_hash_kernel(
    StCudaParams u,
    uint32_t* __restrict__ faceHashCount,
    uint32_t* __restrict__ pairCounts,
    uint32_t* __restrict__ faceWitnessOut
) {
    const uint32_t gid = blockIdx.x * blockDim.x + threadIdx.x;
    if (gid == 0u) {
        pairCounts[0] = 0u;
        pairCounts[1] = 0u;
    }
    const uint32_t idx = gid * 4u;
    if (idx + 3u < u.faceCount) {
        reinterpret_cast<uint4*>(faceWitnessOut)[gid] = make_uint4(INVALID_ID, INVALID_ID, INVALID_ID, INVALID_ID);
    } else {
        for (uint32_t k = 0u; k < 4u; ++k) {
            if (idx + k < u.faceCount) {
                faceWitnessOut[idx + k] = INVALID_ID;
            }
        }
    }
    if (u.doHash == 0u) return;
    if (idx + 3u < u.hashBuckets) {
        reinterpret_cast<uint4*>(faceHashCount)[gid] = make_uint4(0u, 0u, 0u, 0u);
    } else {
        for (uint32_t k = 0u; k < 4u; ++k) {
            if (idx + k < u.hashBuckets) {
                faceHashCount[idx + k] = 0u;
            }
        }
    }
}

// ---------- Kernel 2: Orientation-Stratified 2x4 Split-Slot Face Sampler ----------
__global__ void st_insert_hash_kernel(
    StCudaParams u,
    const float* __restrict__ pos,
    const uint32_t* __restrict__ faces,
    uint32_t* __restrict__ faceHashCount,
    uint32_t* __restrict__ faceHashSlots,
    const uint32_t* __restrict__ vertAux4
) {
    const uint32_t gid = blockIdx.x * blockDim.x + threadIdx.x;
    if (gid >= u.faceCount) return;

    const uint32_t fo = gid * 3u;
    const uint32_t la = __ldg(faces + fo);
    const float3 a = readV3(pos, la);
    const float3 b = readV3(pos, __ldg(faces + fo + 1u));
    const float3 c = readV3(pos, __ldg(faces + fo + 2u));
    const float inv3 = 1.0f / 3.0f;
    const float cx = (a.x + b.x + c.x) * inv3;
    const float cy = (a.y + b.y + c.y) * inv3;
    const float cz = (a.z + b.z + c.z) * inv3;
    const int32_t ix = static_cast<int32_t>(floorf(cx * u.invHashCell));
    const int32_t iy = static_cast<int32_t>(floorf(cy * u.invHashCell));
    const int32_t iz = static_cast<int32_t>(floorf(cz * u.invHashCell));
    const uint32_t h = hashCell3(ix, iy, iz, u.hashMask);

    // Split each 8-slot bucket into two 4-slot orientation/component strata so opposing
    // folded or stacked sheets cannot drown one another in dense cells.
    const float3 n = f3_cross(f3_sub(b, a), f3_sub(c, a));
    const uint32_t hemi = (n.x + 1.37f * n.y + 1.73f * n.z >= 0.0f) ? 1u : 0u;
    const uint32_t side = (__ldg(vertAux4 + la * 4u + 3u) & 1u) ^ hemi;
    const uint32_t sh = side * 16u;
    const uint32_t cur = (*reinterpret_cast<const volatile uint32_t*>(faceHashCount + h) >> sh) & 0xFFFFu;
    if (cur < 4u) {
        const uint32_t old = atomicAdd(faceHashCount + h, 1u << sh);
        const uint32_t sl = (old >> sh) & 0xFFFFu;
        if (sl < 4u) {
            atomicExch(faceHashSlots + h * 8u + side * 4u + sl, gid);
        }
    } else {
        const uint32_t pr = mix32(gid ^ (u.detectCount * 2654435761u));
        if ((pr & 7u) == 0u) {
            atomicExch(faceHashSlots + h * 8u + side * 4u + ((pr >> 3u) & 3u), gid);
        }
    }
}

// ---------- Top-4 Register Cache Helpers ----------
__device__ __forceinline__ void tryInsertTopK(
    uint32_t candId, float d2, bool isLocal,
    uint32_t* bestId, float* bestD2, uint32_t& bestLocMask,
    uint32_t& worstIdx, float& worstD2
) {
    if (d2 >= worstD2) return;
    bestId[worstIdx] = candId;
    bestD2[worstIdx] = d2;
    bestLocMask = isLocal ? (bestLocMask | (1u << worstIdx)) : (bestLocMask & ~(1u << worstIdx));
    uint32_t wIdx = 0u;
    float wVal = bestD2[0];
    #pragma unroll
    for (uint32_t k = 1u; k < CAND_K; ++k) {
        if (bestD2[k] > wVal) {
            wVal = bestD2[k];
            wIdx = k;
        }
    }
    worstIdx = wIdx;
    worstD2 = wVal;
}

__device__ __forceinline__ void swapCandSlots(
    uint32_t i, uint32_t j,
    uint32_t* bestId, float* bestD2, uint32_t& bestLocMask
) {
    const uint32_t tid = bestId[i];
    const float td = bestD2[i];
    bestId[i] = bestId[j];
    bestD2[i] = bestD2[j];
    bestId[j] = tid;
    bestD2[j] = td;
    const uint32_t bi = (bestLocMask >> i) & 1u;
    const uint32_t bj = (bestLocMask >> j) & 1u;
    if (bi != bj) {
        bestLocMask ^= ((1u << i) | (1u << j));
    }
}

__device__ __forceinline__ bool alreadyInTopK(uint32_t candId, const uint32_t* bestId) {
    return (bestId[0] == candId) || (bestId[1] == candId)
        || (bestId[2] == candId) || (bestId[3] == candId);
}

__device__ __forceinline__ bool inUint4(uint32_t x, uint4 v) {
    return (x == v.x) || (x == v.y) || (x == v.z) || (x == v.w);
}

__device__ __forceinline__ bool isInRing6(uint32_t x, const uint32_t* ring6) {
    return (x == ring6[0]) || (x == ring6[1]) || (x == ring6[2])
        || (x == ring6[3]) || (x == ring6[4]) || (x == ring6[5]);
}

__device__ __forceinline__ void evalFaceCand(
    uint32_t v, float3 p, const uint32_t* ring6, uint32_t f,
    const float* __restrict__ pos, const uint32_t* __restrict__ faces,
    uint32_t* bestId, float* bestD2, uint32_t& bestLocMask,
    uint32_t& worstIdx, float& worstD2
) {
    if (f == INVALID_ID || alreadyInTopK(f, bestId)) return;
    const uint32_t fo = f * 3u;
    const uint32_t la = __ldg(faces + fo);
    const uint32_t lb = __ldg(faces + fo + 1u);
    const uint32_t lc = __ldg(faces + fo + 2u);
    if (v == la || v == lb || v == lc) return;
    const float3 a = readV3(pos, la);
    const float3 b = readV3(pos, lb);
    const float3 c = readV3(pos, lc);
    const float3 triLo = f3_min(a, f3_min(b, c));
    const float3 triHi = f3_max(a, f3_max(b, c));
    const float3 zero = make_float3(0.0f, 0.0f, 0.0f);
    const float3 gap = f3_max(f3_max(f3_sub(p, triHi), f3_sub(triLo, p)), zero);
    const float gap2 = f3_dot(gap, gap);
    if (gap2 >= worstD2) return;
    const float d2 = triangleDistSq(a, b, c, p);
    if (d2 < worstD2) {
        // Only a candidate entering Top-4 can be rejected by the crease guard.
        const bool isLocal = isInRing6(la, ring6) || isInRing6(lb, ring6) || isInRing6(lc, ring6);
        if (isLocal && (gap2 > LOCAL_CREASE_R2 || d2 > LOCAL_CREASE_R2)) return;
        tryInsertTopK(f, d2, isLocal, bestId, bestD2, bestLocMask, worstIdx, worstD2);
    }
}

// ---------- Kernel 3: Dual-Frontier Spatio-Temporal Graph-JFA + Stratified Sampler VT Propagation ----------
__global__ void st_prop_vt_kernel(
    StCudaParams u,
    const float* __restrict__ pos,
    const uint32_t* __restrict__ faces,
    const uint32_t* __restrict__ vertGraph8,
    const uint32_t* __restrict__ faceAdj4,
    const uint32_t* __restrict__ faceHashCount,
    const uint32_t* __restrict__ faceHashSlots,
    const uint32_t* __restrict__ vtCandIn,
    uint32_t* __restrict__ vtCandOut,
    uint32_t* __restrict__ pairCounts,
    uint32_t* __restrict__ vtPairV,
    uint32_t* __restrict__ vtPairF,
    const uint32_t* __restrict__ vertAux4,
    const uint32_t* __restrict__ faceWitnessIn,
    uint32_t* __restrict__ faceWitnessOut
) {
    const uint32_t v = blockIdx.x * blockDim.x + threadIdx.x;
    uint32_t emitF[CAND_K];
    uint32_t emitCnt = 0u;

    if (v < u.vertexCount) {
        const uint4 own = reinterpret_cast<const uint4*>(vtCandIn)[v];
        const uint4 aux = __ldg(reinterpret_cast<const uint4*>(vertAux4) + v);
        const uint4* vg4 = reinterpret_cast<const uint4*>(vertGraph8);
        const uint4 g0 = __ldg(vg4 + v * 2u);
        const uint4 g1 = __ldg(vg4 + v * 2u + 1u);
        const uint32_t ring6[6] = { g0.x, g0.y, g0.z, g0.w, g1.x, g1.y };
        uint32_t nbr0[6];
        bool hasSeed = (own.x != INVALID_ID);
        #pragma unroll
        for (uint32_t k = 0u; k < 6u; ++k) {
            const uint32_t nv = ring6[k];
            const uint32_t c0 = (nv != INVALID_ID) ? __ldg(vtCandIn + nv * CAND_STRIDE) : INVALID_ID;
            nbr0[k] = c0;
            if (c0 != INVALID_ID) hasSeed = true;
        }
        const uint32_t revF = (aux.x != INVALID_ID) ? __ldg(faceWitnessIn + aux.x) : INVALID_ID;
        if (revF != INVALID_ID) hasSeed = true;

        if (u.doHash == 0u && !hasSeed) {
            reinterpret_cast<uint4*>(vtCandOut)[v] = make_uint4(INVALID_ID, INVALID_ID, INVALID_ID, INVALID_ID);
        } else {
            const float3 p = readV3(pos, v);
            const float trackR2 = u.queryRadius * u.queryRadius;

            uint32_t bestId[CAND_K];
            float bestD2[CAND_K];
            #pragma unroll
            for (uint32_t k = 0u; k < CAND_K; ++k) {
                bestId[k] = INVALID_ID;
                bestD2[k] = trackR2;
            }
            uint32_t bestLocMask = 0u;
            uint32_t worstIdx = 0u;
            float worstD2 = trackR2;

            // 1) Own temporal candidates
            evalFaceCand(v, p, ring6, own.x, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
            evalFaceCand(v, p, ring6, own.y, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
            evalFaceCand(v, p, ring6, own.z, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
            evalFaceCand(v, p, ring6, own.w, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);

            // 2) Graph-JFA: pull top-2 temporal candidates from 1-ring vertex neighbors
            #pragma unroll
            for (uint32_t k = 0u; k < 6u; ++k) {
                if (nbr0[k] != INVALID_ID) {
                    evalFaceCand(v, p, ring6, nbr0[k], pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    evalFaceCand(v, p, ring6, __ldg(vtCandIn + ring6[k] * CAND_STRIDE + 1u), pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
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

                const int32_t c0x = static_cast<int32_t>(floorf(p.x * u.invHashCell - 0.5f));
                const int32_t c0y = static_cast<int32_t>(floorf(p.y * u.invHashCell - 0.5f));
                const int32_t c0z = static_cast<int32_t>(floorf(p.z * u.invHashCell - 0.5f));
                #pragma unroll
                for (int32_t dz = 0; dz <= 1; ++dz) {
                    #pragma unroll
                    for (int32_t dy = 0; dy <= 1; ++dy) {
                        #pragma unroll
                        for (int32_t dx = 0; dx <= 1; ++dx) {
                            const uint32_t h = hashCell3(c0x + dx, c0y + dy, c0z + dz, u.hashMask);
                            const uint32_t raw = __ldg(faceHashCount + h);
                            if (raw == 0u) continue;
                            const uint32_t r0 = raw & 0xFFFFu;
                            const uint32_t r1 = raw >> 16u;
                            const uint32_t cnt0 = r0 < 4u ? r0 : 4u;
                            const uint32_t cnt1 = r1 < 4u ? r1 : 4u;
                            const uint32_t hBase = h * 8u;
                            for (uint32_t s = 0u; s < cnt0; ++s) {
                                evalFaceCand(v, p, ring6, __ldg(faceHashSlots + hBase + s), pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                            }
                            for (uint32_t s = 0u; s < cnt1; ++s) {
                                evalFaceCand(v, p, ring6, __ldg(faceHashSlots + hBase + 4u + s), pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                            }
                        }
                    }
                }
            }

            // 4) Dual-frontier post-JFA 1-ring face expansion: expand around closest face AND
            //    around the closest non-local (or non-adjacent critical) secondary frontier so
            //    same-sheet local creases cannot starve cross-layer face refinement.
            uint32_t min0 = 0u;
            #pragma unroll
            for (uint32_t k = 1u; k < CAND_K; ++k) {
                if (bestD2[k] < bestD2[min0]) min0 = k;
            }
            const uint32_t bestF0 = bestId[min0];
            if (bestF0 != INVALID_ID) {
                const uint4 adj0 = __ldg(reinterpret_cast<const uint4*>(faceAdj4) + bestF0);
                const bool loc0 = (bestLocMask & (1u << min0)) != 0u;
                const float critR2 = 0.25f * trackR2;
                uint32_t secF = INVALID_ID;
                float secD2 = trackR2;
                #pragma unroll
                for (uint32_t k = 0u; k < CAND_K; ++k) {
                    const uint32_t fk = bestId[k];
                    if (fk == INVALID_ID || fk == bestF0) continue;
                    const bool locK = (bestLocMask & (1u << k)) != 0u;
                    const bool distinct = loc0 ? (!locK) : (bestD2[k] < critR2 && !inUint4(fk, adj0));
                    if (distinct && bestD2[k] < secD2) {
                        secD2 = bestD2[k];
                        secF = fk;
                    }
                }
                evalFaceCand(v, p, ring6, adj0.x, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                evalFaceCand(v, p, ring6, adj0.y, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                evalFaceCand(v, p, ring6, adj0.z, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                if (secF != INVALID_ID) {
                    const uint4 adjS = __ldg(reinterpret_cast<const uint4*>(faceAdj4) + secF);
                    evalFaceCand(v, p, ring6, adjS.x, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    evalFaceCand(v, p, ring6, adjS.y, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    evalFaceCand(v, p, ring6, adjS.z, pos, faces, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                }
                #pragma unroll
                for (uint32_t k = 0u; k < CAND_K; ++k) {
                    if (bestD2[k] < bestD2[min0]) min0 = k;
                }
            }
            if (min0 != 0u) {
                swapCandSlots(0u, min0, bestId, bestD2, bestLocMask);
            }
            // Dual-frontier slot-1 promotion: when slot 0 is a local crease, keep the closest
            // non-local contact in slot 1 so 1-ring Graph-JFA (step 2) propagates both sheets.
            uint32_t min1 = 1u;
            if (bestId[0] != INVALID_ID && (bestLocMask & 1u) != 0u) {
                uint32_t bestDistIdx = 1u;
                uint32_t bestNonLocIdx = INVALID_ID;
                float bestNonLocD2 = trackR2;
                #pragma unroll
                for (uint32_t k = 1u; k < CAND_K; ++k) {
                    if (bestD2[k] < bestD2[bestDistIdx]) bestDistIdx = k;
                    if (bestId[k] != INVALID_ID && (bestLocMask & (1u << k)) == 0u && bestD2[k] < bestNonLocD2) {
                        bestNonLocD2 = bestD2[k];
                        bestNonLocIdx = k;
                    }
                }
                min1 = (bestNonLocIdx != INVALID_ID) ? bestNonLocIdx : bestDistIdx;
            } else {
                #pragma unroll
                for (uint32_t k = 2u; k < CAND_K; ++k) {
                    if (bestD2[k] < bestD2[min1]) min1 = k;
                }
            }
            if (min1 != 1u) {
                swapCandSlots(1u, min1, bestId, bestD2, bestLocMask);
            }

            reinterpret_cast<uint4*>(vtCandOut)[v] = make_uint4(bestId[0], bestId[1], bestId[2], bestId[3]);

            // Scatter non-local reverse witnesses for next-step VT and same-step EE discovery.
            if (aux.x != INVALID_ID && bestId[0] != INVALID_ID) {
                if ((bestLocMask & 1u) == 0u) {
                    if (*reinterpret_cast<const volatile uint32_t*>(faceWitnessOut + bestId[0]) != aux.x) {
                        atomicExch(faceWitnessOut + bestId[0], aux.x);
                    }
                }
                if (bestId[1] != INVALID_ID && (bestLocMask & 2u) == 0u) {
                    if (*reinterpret_cast<const volatile uint32_t*>(faceWitnessOut + bestId[1]) != aux.x) {
                        atomicExch(faceWitnessOut + bestId[1], aux.x);
                    }
                }
            }

            #pragma unroll
            for (uint32_t k = 0u; k < CAND_K; ++k) {
                const uint32_t fid = bestId[k];
                if (fid != INVALID_ID) {
                    emitF[emitCnt++] = fid;
                }
            }
        }
    }

    uint32_t dst = 0u;
    warpReserveSlots(emitCnt, pairCounts + 0, dst);
    const uint32_t maxW = (dst < u.maxVtPairs) ? min(emitCnt, u.maxVtPairs - dst) : 0u;
    for (uint32_t k = 0u; k < maxW; ++k) {
        vtPairV[dst + k] = v;
        vtPairF[dst + k] = emitF[k];
    }
}

__device__ __forceinline__ void evalEdgeCand(
    uint32_t e, uint32_t u0, uint32_t u1,
    float3 p0, float3 d1, float aLenSq, float invA, float3 loP, float3 hiP,
    const uint32_t* adjU0, const uint32_t* adjU1, uint32_t oe,
    const float* __restrict__ pos, const uint32_t* __restrict__ edges,
    uint32_t* bestId, float* bestD2, uint32_t& bestLocMask,
    uint32_t& worstIdx, float& worstD2
) {
    if (oe == INVALID_ID || oe <= e || alreadyInTopK(oe, bestId)) return;
    const uint32_t eo = oe * 2u;
    const uint32_t v0 = __ldg(edges + eo);
    const uint32_t v1 = __ldg(edges + eo + 1u);
    if (u0 == v0 || u0 == v1 || u1 == v0 || u1 == v1) return;
    const float3 q0 = readV3(pos, v0);
    const float3 q1 = readV3(pos, v1);
    const float3 d2 = f3_sub(q1, q0);
    const float3 loQ = f3_min(q0, q1);
    const float3 hiQ = f3_max(q0, q1);
    const float3 zero = make_float3(0.0f, 0.0f, 0.0f);
    const float3 gap = f3_max(f3_max(f3_sub(loP, hiQ), f3_sub(loQ, hiP)), zero);
    const float gap2 = f3_dot(gap, gap);
    if (gap2 >= worstD2) return;
    const float eLenSq = f3_dot(d2, d2);
    const float invE = (eLenSq > 1.0e-12f) ? (1.0f / eLenSq) : 0.0f;
    const float dist2 = closestEdgeEdgeDistSqFast(p0, d1, aLenSq, invA, q0, d2, eLenSq, invE);
    if (dist2 < worstD2) {
        // Only a candidate entering Top-4 can be rejected by the crease guard.
        const bool isLocal = isInRing6(v0, adjU0) || isInRing6(v1, adjU0)
                          || isInRing6(v0, adjU1) || isInRing6(v1, adjU1);
        if (isLocal && (gap2 > LOCAL_CREASE_R2 || dist2 > LOCAL_CREASE_R2)) return;
        tryInsertTopK(oe, dist2, isLocal, bestId, bestD2, bestLocMask, worstIdx, worstD2);
    }
}

__device__ __forceinline__ void evalEdgeRing4(
    uint32_t e, uint32_t u0, uint32_t u1,
    float3 p0, float3 d1, float aLenSq, float invA, float3 loP, float3 hiP,
    const uint32_t* adjU0, const uint32_t* adjU1, uint32_t oe,
    uint32_t& r0, uint32_t& r1, uint32_t& r2, uint32_t& r3,
    const float* __restrict__ pos, const uint32_t* __restrict__ edges,
    uint32_t* bestId, float* bestD2, uint32_t& bestLocMask,
    uint32_t& worstIdx, float& worstD2
) {
    if (oe == INVALID_ID || oe <= e || oe == r0 || oe == r1 || oe == r2 || oe == r3) return;
    r3 = r2;
    r2 = r1;
    r1 = r0;
    r0 = oe;
    evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, oe, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
}

// ---------- Kernel 4: VT-Face-Derived + Reverse-Witness + Graph-JFA EE Propagation (Zero Edge Hash!) ----------
__global__ void st_prop_ee_kernel(
    StCudaParams u,
    const float* __restrict__ pos,
    const uint32_t* __restrict__ edges,
    const uint32_t* __restrict__ edgeAdj8,
    const uint32_t* __restrict__ vtCandOut,
    const uint32_t* __restrict__ faceEdges,
    const uint32_t* __restrict__ eeCandIn,
    uint32_t* __restrict__ eeCandOut,
    uint32_t* __restrict__ pairCounts,
    uint32_t* __restrict__ eePair0,
    uint32_t* __restrict__ eePair1,
    const uint32_t* __restrict__ vertGraph8,
    const uint32_t* __restrict__ faceHashCount,
    const uint32_t* __restrict__ faceHashSlots,
    const uint32_t* __restrict__ edgeFaces2,
    const uint32_t* __restrict__ faceWitnessOut
) {
    const uint32_t e = blockIdx.x * blockDim.x + threadIdx.x;
    uint32_t emitE[CAND_K];
    uint32_t emitCnt = 0u;

    if (e < u.edgeCount) {
        const uint32_t eo = e * 2u;
        const uint32_t u0 = __ldg(edges + eo);
        const uint32_t u1 = __ldg(edges + eo + 1u);
        const uint4 vt0 = reinterpret_cast<const uint4*>(vtCandOut)[u0];
        const uint4 vt1 = reinterpret_cast<const uint4*>(vtCandOut)[u1];
        const uint4 own = reinterpret_cast<const uint4*>(eeCandIn)[e];
        const uint32_t gBase = e * 8u;
        uint32_t nbrE[6] = { INVALID_ID, INVALID_ID, INVALID_ID, INVALID_ID, INVALID_ID, INVALID_ID };
        uint32_t nbrC[6] = { INVALID_ID, INVALID_ID, INVALID_ID, INVALID_ID, INVALID_ID, INVALID_ID };
        bool hasSeed = (own.x != INVALID_ID) || (vt0.x != INVALID_ID) || (vt1.x != INVALID_ID);
        #pragma unroll
        for (uint32_t k = 0u; k < 6u; ++k) {
            const uint32_t ne = __ldg(edgeAdj8 + gBase + k);
            if (ne == INVALID_ID) break;
            nbrE[k] = ne;
            const uint32_t c0 = __ldg(eeCandIn + ne * CAND_STRIDE);
            nbrC[k] = c0;
            if (c0 != INVALID_ID) hasSeed = true;
        }
        const uint2 ef = __ldg(reinterpret_cast<const uint2*>(edgeFaces2) + e);
        const uint32_t wf0 = (ef.x != INVALID_ID) ? __ldg(faceWitnessOut + ef.x) : INVALID_ID;
        const uint32_t wf1 = (ef.y != INVALID_ID) ? __ldg(faceWitnessOut + ef.y) : INVALID_ID;
        if (wf0 != INVALID_ID || wf1 != INVALID_ID) hasSeed = true;

        // On hash steps an edge with no seeds only needs step 3b when it is longer than queryRadius;
        // for shorter edges, any face within 0.5*queryRadius of the midpoint is within queryRadius
        // of at least one endpoint and is already seeded by VT.
        if (!hasSeed && u.doHash == 0u) {
            reinterpret_cast<uint4*>(eeCandOut)[e] = make_uint4(INVALID_ID, INVALID_ID, INVALID_ID, INVALID_ID);
        } else {
            const float3 p0 = readV3(pos, u0);
            const float3 p1 = readV3(pos, u1);
            const float3 d1 = f3_sub(p1, p0);
            const float aLenSq = f3_dot(d1, d1);
            const float trackR2 = u.queryRadius * u.queryRadius;

            if (!hasSeed && aLenSq <= trackR2) {
                reinterpret_cast<uint4*>(eeCandOut)[e] = make_uint4(INVALID_ID, INVALID_ID, INVALID_ID, INVALID_ID);
            } else {
                const float invA = (aLenSq > 1.0e-12f) ? (1.0f / aLenSq) : 0.0f;
                const float3 loP = f3_min(p0, p1);
                const float3 hiP = f3_max(p0, p1);

                const uint4* vg4 = reinterpret_cast<const uint4*>(vertGraph8);
                const uint4 a0 = __ldg(vg4 + u0 * 2u), a1 = __ldg(vg4 + u0 * 2u + 1u);
                const uint4 b0 = __ldg(vg4 + u1 * 2u), b1 = __ldg(vg4 + u1 * 2u + 1u);
                const uint32_t adjU0[6] = { a0.x, a0.y, a0.z, a0.w, a1.x, a1.y };
                const uint32_t adjU1[6] = { b0.x, b0.y, b0.z, b0.w, b1.x, b1.y };

                uint32_t bestId[CAND_K];
                float bestD2[CAND_K];
                #pragma unroll
                for (uint32_t k = 0u; k < CAND_K; ++k) {
                    bestId[k] = INVALID_ID;
                    bestD2[k] = trackR2;
                }
                uint32_t bestLocMask = 0u;
                uint32_t worstIdx = 0u;
                float worstD2 = trackR2;

                // 1) Own temporal candidates
                evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, own.x, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, own.y, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, own.z, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, own.w, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);

                // 2) Graph-JFA: pull top-2 temporal candidates from 6 adjacent edges
                #pragma unroll
                for (uint32_t k = 0u; k < 6u; ++k) {
                    if (nbrC[k] != INVALID_ID) {
                        evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, nbrC[k], pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                        evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, __ldg(eeCandIn + nbrE[k] * CAND_STRIDE + 1u), pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    }
                }

                // 3) VT-Face-Derived + Same-Step Reverse-Witness EE with 4-register edge dedup
                uint32_t r0 = INVALID_ID, r1 = INVALID_ID, r2 = INVALID_ID, r3 = INVALID_ID;
                const uint32_t candFaces[8] = { vt0.x, vt0.y, vt0.z, vt0.w, vt1.x, vt1.y, vt1.z, vt1.w };
                #pragma unroll
                for (uint32_t i = 0u; i < 8u; ++i) {
                    const uint32_t f = candFaces[i];
                    if (f == INVALID_ID) continue;
                    bool dup = false;
                    #pragma unroll
                    for (uint32_t j = 0u; j < i; ++j) {
                        if (candFaces[j] == f) { dup = true; break; }
                    }
                    if (dup) continue;
                    const uint32_t feBase = f * 3u;
                    evalEdgeRing4(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, __ldg(faceEdges + feBase + 0u), r0, r1, r2, r3, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    evalEdgeRing4(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, __ldg(faceEdges + feBase + 1u), r0, r1, r2, r3, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    evalEdgeRing4(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, __ldg(faceEdges + feBase + 2u), r0, r1, r2, r3, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                }
                if (wf0 != INVALID_ID && !inUint4(wf0, vt0) && !inUint4(wf0, vt1)) {
                    const uint32_t feBase = wf0 * 3u;
                    evalEdgeRing4(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, __ldg(faceEdges + feBase + 0u), r0, r1, r2, r3, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    evalEdgeRing4(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, __ldg(faceEdges + feBase + 1u), r0, r1, r2, r3, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    evalEdgeRing4(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, __ldg(faceEdges + feBase + 2u), r0, r1, r2, r3, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                }
                if (wf1 != INVALID_ID && wf1 != wf0 && !inUint4(wf1, vt0) && !inUint4(wf1, vt1)) {
                    const uint32_t feBase = wf1 * 3u;
                    evalEdgeRing4(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, __ldg(faceEdges + feBase + 0u), r0, r1, r2, r3, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    evalEdgeRing4(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, __ldg(faceEdges + feBase + 1u), r0, r1, r2, r3, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    evalEdgeRing4(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, __ldg(faceEdges + feBase + 2u), r0, r1, r2, r3, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                }

                // 3b) The endpoints' VT lists can miss faces near the middle of a long edge. While the face
                //     hash is fresh and the list still has an open slot, try the edges of the faces in the
                //     midpoint's stratified bucket.
                if (u.doHash != 0u && worstD2 == trackR2 && aLenSq > trackR2) {
                    const float halfInvC = 0.5f * u.invHashCell;
                    const int32_t mx = static_cast<int32_t>(floorf((p0.x + p1.x) * halfInvC));
                    const int32_t my = static_cast<int32_t>(floorf((p0.y + p1.y) * halfInvC));
                    const int32_t mz = static_cast<int32_t>(floorf((p0.z + p1.z) * halfInvC));
                    const uint32_t h = hashCell3(mx, my, mz, u.hashMask);
                    const uint32_t raw = __ldg(faceHashCount + h);
                    if (raw != 0u) {
                        const uint32_t raw0 = raw & 0xFFFFu;
                        const uint32_t raw1 = raw >> 16u;
                        const uint32_t cnt0 = raw0 < 4u ? raw0 : 4u;
                        const uint32_t cnt1 = raw1 < 4u ? raw1 : 4u;
                        const uint32_t hBase = h * 8u;
                        for (uint32_t s = 0u; s < cnt0; ++s) {
                            const uint32_t feBase = __ldg(faceHashSlots + hBase + s) * 3u;
                            evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, __ldg(faceEdges + feBase + 0u), pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                            evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, __ldg(faceEdges + feBase + 1u), pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                            evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, __ldg(faceEdges + feBase + 2u), pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                        }
                        for (uint32_t s = 0u; s < cnt1; ++s) {
                            const uint32_t feBase = __ldg(faceHashSlots + hBase + 4u + s) * 3u;
                            evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, __ldg(faceEdges + feBase + 0u), pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                            evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, __ldg(faceEdges + feBase + 1u), pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                            evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, __ldg(faceEdges + feBase + 2u), pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                        }
                    }
                }

                // 4) Post-JFA 1-ring edge expansion around closest edge
                uint32_t min0 = 0u;
                #pragma unroll
                for (uint32_t k = 1u; k < CAND_K; ++k) {
                    if (bestD2[k] < bestD2[min0]) min0 = k;
                }
                const uint32_t bestE0 = bestId[min0];
                if (bestE0 != INVALID_ID) {
                    const uint32_t sBase = bestE0 * 8u;
                    #pragma unroll
                    for (uint32_t k = 0u; k < 4u; ++k) {
                        const uint32_t ne = __ldg(edgeAdj8 + sBase + k);
                        if (ne == INVALID_ID) break;
                        evalEdgeCand(e, u0, u1, p0, d1, aLenSq, invA, loP, hiP, adjU0, adjU1, ne, pos, edges, bestId, bestD2, bestLocMask, worstIdx, worstD2);
                    }
                    #pragma unroll
                    for (uint32_t k = 0u; k < CAND_K; ++k) {
                        if (bestD2[k] < bestD2[min0]) min0 = k;
                    }
                }
                if (min0 != 0u) {
                    swapCandSlots(0u, min0, bestId, bestD2, bestLocMask);
                }
                uint32_t min1 = 1u;
                if (bestId[0] != INVALID_ID && (bestLocMask & 1u) != 0u) {
                    uint32_t bestDistIdx = 1u;
                    uint32_t bestNonLocIdx = INVALID_ID;
                    float bestNonLocD2 = trackR2;
                    #pragma unroll
                    for (uint32_t k = 1u; k < CAND_K; ++k) {
                        if (bestD2[k] < bestD2[bestDistIdx]) bestDistIdx = k;
                        if (bestId[k] != INVALID_ID && (bestLocMask & (1u << k)) == 0u && bestD2[k] < bestNonLocD2) {
                            bestNonLocD2 = bestD2[k];
                            bestNonLocIdx = k;
                        }
                    }
                    min1 = (bestNonLocIdx != INVALID_ID) ? bestNonLocIdx : bestDistIdx;
                } else {
                    #pragma unroll
                    for (uint32_t k = 2u; k < CAND_K; ++k) {
                        if (bestD2[k] < bestD2[min1]) min1 = k;
                    }
                }
                if (min1 != 1u) {
                    swapCandSlots(1u, min1, bestId, bestD2, bestLocMask);
                }

                reinterpret_cast<uint4*>(eeCandOut)[e] = make_uint4(bestId[0], bestId[1], bestId[2], bestId[3]);
                #pragma unroll
                for (uint32_t k = 0u; k < CAND_K; ++k) {
                    const uint32_t oid = bestId[k];
                    if (oid != INVALID_ID && oid > e) {
                        emitE[emitCnt++] = oid;
                    }
                }
            }
        }
    }

    uint32_t dst = 0u;
    warpReserveSlots(emitCnt, pairCounts + 1, dst);
    const uint32_t maxW = (dst < u.maxEePairs) ? min(emitCnt, u.maxEePairs - dst) : 0u;
    for (uint32_t k = 0u; k < maxW; ++k) {
        eePair0[dst + k] = e;
        eePair1[dst + k] = emitE[k];
    }
}

cudaError_t launchStKnn(
    const StCudaParams& params,
    const float* d_pos,
    const uint32_t* d_faces,
    const uint32_t* d_edges,
    const uint32_t* d_vertGraph8,
    const uint32_t* d_faceAdj4,
    const uint32_t* d_faceEdges,
    const uint32_t* d_edgeAdj8,
    const uint32_t* d_vertAux4,
    const uint32_t* d_edgeFaces2,
    uint32_t* d_faceHashCount,
    uint32_t* d_faceHashSlots,
    const uint32_t* d_vtCandIn,
    uint32_t* d_vtCandOut,
    const uint32_t* d_eeCandIn,
    uint32_t* d_eeCandOut,
    const uint32_t* d_faceWitnessIn,
    uint32_t* d_faceWitnessOut,
    uint32_t* d_pairCounts,
    uint32_t* d_vtPairV,
    uint32_t* d_vtPairF,
    uint32_t* d_eePair0,
    uint32_t* d_eePair1,
    cudaStream_t stream
) {
    const uint32_t clearCount = (params.doHash != 0u)
        ? ((params.hashBuckets > params.faceCount) ? params.hashBuckets : params.faceCount)
        : params.faceCount;
    const uint32_t clearThreads = (clearCount > 0u) ? ((clearCount + 3u) / 4u) : 1u;
    const uint32_t clearBlocks = (clearThreads + 255u) / 256u;
    st_clear_hash_kernel<<<clearBlocks, 256, 0, stream>>>(params, d_faceHashCount, d_pairCounts, d_faceWitnessOut);

    if (params.doHash != 0u && params.faceCount > 0u) {
        const uint32_t insertBlocks = (params.faceCount + 255u) / 256u;
        st_insert_hash_kernel<<<insertBlocks, 256, 0, stream>>>(
            params, d_pos, d_faces, d_faceHashCount, d_faceHashSlots, d_vertAux4
        );
    }

    const uint32_t vtBlocks = (params.vertexCount + 127u) / 128u;
    if (vtBlocks > 0u) {
        st_prop_vt_kernel<<<vtBlocks, 128, 0, stream>>>(
            params, d_pos, d_faces, d_vertGraph8, d_faceAdj4,
            d_faceHashCount, d_faceHashSlots,
            d_vtCandIn, d_vtCandOut,
            d_pairCounts, d_vtPairV, d_vtPairF,
            d_vertAux4, d_faceWitnessIn, d_faceWitnessOut
        );
    }

    const uint32_t eeBlocks = (params.edgeCount + 127u) / 128u;
    if (eeBlocks > 0u) {
        st_prop_ee_kernel<<<eeBlocks, 128, 0, stream>>>(
            params, d_pos, d_edges, d_edgeAdj8,
            d_vtCandOut, d_faceEdges,
            d_eeCandIn, d_eeCandOut,
            d_pairCounts, d_eePair0, d_eePair1,
            d_vertGraph8, d_faceHashCount, d_faceHashSlots,
            d_edgeFaces2, d_faceWitnessOut
        );
    }
    return cudaGetLastError();
}

} // namespace fcd
