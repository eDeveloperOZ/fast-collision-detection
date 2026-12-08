// fcd-ab-strat: native Metal A/B harness extending fcd_ab_main.swift (ab98642)
// with ExtraScenes.swift (U3/U4/U5), exact missed-contact counts, and step-20 (v=13690, f=27522) probe.
//   fcd-bench --json out.json [--scenes "A,B,..."] [--hash-stride 2] [--timing-passes 3]
import Foundation
import CryptoKit
import Metal
import FastCollision

let args = CommandLine.arguments
func arg(_ name: String) -> String? {
    if let i = args.firstIndex(of: name), i + 1 < args.count { return args[i + 1] }
    return nil
}
let outPath = arg("--json") ?? "fcd_ab_strat.json"
let defaultScenes = [
    "32K Single-Layer Fold",
    "U3_32K_4Layer_Pleats",
    "U5_32K_ObliqueFold",
    "U4_3Sheet_SameNormal",
    "10K Unstructured Fold",
    "12K Irregular Sleeve",
    "Coarse-on-Fine Contact",
    "32K Two-Layer Shear",
].joined(separator: ",")
let wanted = (arg("--scenes") ?? defaultScenes).split(separator: ",").map { String($0) }
let hashStride = Int(arg("--hash-stride") ?? "2") ?? 2
let timingPasses = Int(arg("--timing-passes") ?? "3") ?? 3

guard let device = MTLCreateSystemDefaultDevice() else {
    fputs("ERROR: No Metal device available.\n", stderr)
    exit(2)
}

func tieRecall(_ groups: [TieGroup], _ window: [Set<UInt64>]) -> Double {
    var slots = 0, hit = 0
    for g in groups {
        slots += g.slots
        var found = 0
        for key in g.members where found < g.slots {
            if window.contains(where: { $0.contains(key) }) { found += 1 }
        }
        hit += found
    }
    return slots == 0 ? 1.0 : Double(hit) / Double(slots)
}

func median(_ xs: [Double]) -> Double {
    if xs.isEmpty { return 0 }
    let s = xs.sorted()
    return s.count % 2 == 1 ? s[s.count / 2] : 0.5 * (s[s.count / 2 - 1] + s[s.count / 2])
}

let allScenes = makeScenarios() + makeExtraScenarios()
var scenes = [Scenario]()
for name in wanted {
    guard let found = allScenes.first(where: { $0.name == name }) else {
        fputs("ERROR: scene '\(name)' not found; available: \(allScenes.map { $0.name })\n", stderr)
        exit(3)
    }
    scenes.append(found)
}

var results = [[String: Any]]()

for sc in scenes {
    let mesh = CollisionMesh(restPositions: sc.restPos, faces: sc.faces)
    let frames = (0..<sc.steps).map { sc.makeFrame($0) }
    var checksum = 0.0
    for f in frames { for (i, x) in f.enumerated() { checksum += Double(x) * Double(i % 7 + 1) } }

    let cfg = CollisionConfig(backend: .stKnn, queryRadius: sc.queryRadius, hashStride: hashStride)
    let eng = try! FastCollisionEngine(device: device, mesh: mesh, config: cfg)

    // Warm-up trajectory (discarded), then timing passes: GPU ms of every frame from step 5 on.
    eng.reset()
    for s in 0..<sc.steps { _ = eng.detect(positions: frames[s], queryRadius: sc.queryRadius) }
    var ms = [Double]()
    for _ in 0..<timingPasses {
        eng.reset()
        for s in 0..<sc.steps {
            let r = eng.detect(positions: frames[s], queryRadius: sc.queryRadius)
            if s >= 5 { ms.append(r.gpuMs) }
        }
    }

    // Quality pass: emitted pairs of every frame (same validity checks as fcd-bench / fcd_ab_main.swift).
    eng.reset()
    var vtSets = [Set<UInt64>](), eeSets = [Set<UInt64>]()
    var invalid = 0
    var pairsVt = 0, pairsEe = 0
    for s in 0..<sc.steps {
        let r = eng.detect(positions: frames[s], queryRadius: sc.queryRadius)
        var vtSet = Set<UInt64>()
        vtSet.reserveCapacity(r.vtV.count)
        for k in 0..<r.vtV.count {
            let v = r.vtV[k], f = r.vtF[k]
            if Int(v) >= mesh.vertexCount || Int(f) >= mesh.faceCount { invalid += 1; continue }
            let f0 = mesh.faces[Int(f) * 3], f1 = mesh.faces[Int(f) * 3 + 1], f2 = mesh.faces[Int(f) * 3 + 2]
            if v == f0 || v == f1 || v == f2 { invalid += 1; continue }
            vtSet.insert(ExactCpuOracle.packKey(v, f))
        }
        var eeSet = Set<UInt64>()
        eeSet.reserveCapacity(r.ee0.count)
        for k in 0..<r.ee0.count {
            let a = r.ee0[k], b = r.ee1[k]
            if Int(a) >= mesh.edgeCount || Int(b) >= mesh.edgeCount || a == b { invalid += 1; continue }
            let lo = min(a, b), hi = max(a, b)
            let u0 = mesh.edges[Int(lo) * 2], u1 = mesh.edges[Int(lo) * 2 + 1]
            let v0 = mesh.edges[Int(hi) * 2], v1 = mesh.edges[Int(hi) * 2 + 1]
            if u0 == v0 || u0 == v1 || u1 == v0 || u1 == v1 { invalid += 1; continue }
            eeSet.insert(ExactCpuOracle.packKey(lo, hi))
        }
        vtSets.append(vtSet); eeSets.append(eeSet)
        if s >= 5 { pairsVt += vtSet.count; pairsEe += eeSet.count }
    }

    // Tie-aware oracle on every frame (exact fcd_ab_main.swift).
    let orcs = frames.map { ExactCpuOracle.evaluate(mesh: mesh, pos: $0, queryRadius: sc.queryRadius, topK: 4) }

    // Official metrics: eval steps, 3-frame window, tie-aware.
    var vtCrit = 0.0, eeCrit = 0.0, vtTop = 0.0, eeTop = 0.0
    for es in sc.evalSteps {
        let lo = max(0, es - 2)
        let wv = Array(vtSets[lo...es]), we = Array(eeSets[lo...es])
        vtCrit += tieRecall(orcs[es].vtCritGroups, wv)
        eeCrit += tieRecall(orcs[es].eeCritGroups, we)
        vtTop += tieRecall(orcs[es].vtTopKGroups, wv)
        eeTop += tieRecall(orcs[es].eeTopKGroups, we)
    }
    let n = Double(sc.evalSteps.count)

    // First-contact VT recall: exact definition from ab98642:experiments/vt-frontier/fcd_ab_main.swift.
    var seen = Set<UInt64>(orcs[0].vtCrit)
    var newN = 0, hit0 = 0, hit1 = 0
    var newByStep = [Int](), hit0ByStep = [Int]()
    var firstFrameBits = [UInt8]()
    var keyOrder = SHA256()
    for s in 1..<sc.steps {
        var groupOf = [UInt64: Int]()
        for (gi, g) in orcs[s].vtCritGroups.enumerated() { for m in g.members { groupOf[m] = gi } }
        var nS = 0, hS = 0
        let orderedKeys = orcs[s].vtCrit.subtracting(seen).sorted()
        orderedKeys.withUnsafeBytes { keyOrder.update(bufferPointer: $0) }
        for key in orderedKeys {
            nS += 1
            let members = groupOf[key].map { orcs[s].vtCritGroups[$0].members } ?? [key]
            let now = members.contains { vtSets[s].contains($0) }
            let next = now || (s + 1 < sc.steps && members.contains { vtSets[s + 1].contains($0) })
            let bitIndex = newN + nS - 1
            if bitIndex % 8 == 0 { firstFrameBits.append(0) }
            if now {
                hS += 1
                firstFrameBits[bitIndex / 8] |= UInt8(1 << (bitIndex % 8))
            }
            if next { hit1 += 1 }
        }
        newN += nS; hit0 += hS
        newByStep.append(nS); hit0ByStep.append(hS)
        seen.formUnion(orcs[s].vtCrit)
    }

    let bitsURL = URL(fileURLWithPath: outPath).deletingPathExtension().appendingPathExtension("bits")
    try Data(firstFrameBits).write(to: bitsURL)
    var row: [String: Any] = [
        "key_order_sha256": keyOrder.finalize().map { String(format: "%02x", $0) }.joined(),
        "scene": sc.name, "input_checksum": checksum, "hash_stride": hashStride,
        "gpu_ms_median": median(ms), "gpu_ms_min": ms.min() ?? 0, "gpu_ms_frames": ms,
        "vt_crit": 100 * vtCrit / n, "ee_crit": 100 * eeCrit / n,
        "vt_top4": 100 * vtTop / n, "ee_top4": 100 * eeTop / n,
        "first_contact_n": newN,
        "first_contact_hit0": hit0, "first_contact_miss0": newN - hit0,
        "first_contact_hit1": hit1, "first_contact_miss1": newN - hit1,
        "first_contact_vt_same_frame": newN == 0 ? 100.0 : 100.0 * Double(hit0) / Double(newN),
        "first_contact_vt_within_1": newN == 0 ? 100.0 : 100.0 * Double(hit1) / Double(newN),
        "first_contact_new_by_step": newByStep, "first_contact_hit_by_step": hit0ByStep,
        "invalid": invalid,
        "avg_vt_pairs": Double(pairsVt) / Double(sc.steps - 5),
        "avg_ee_pairs": Double(pairsEe) / Double(sc.steps - 5),
    ]

    if sc.name == "32K Single-Layer Fold", sc.steps > 20 {
        let targetKey = ExactCpuOracle.packKey(13690, 27522)
        let exact20 = vtSets[20].contains(targetKey)
        let grp = orcs[20].vtCritGroups.first(where: { $0.members.contains(targetKey) })?.members ?? [targetKey]
        let group20 = grp.contains { vtSets[20].contains($0) }
        let group21 = (sc.steps > 21) && grp.contains { vtSets[21].contains($0) }
        let v13690Emitted = vtSets[20].filter { UInt32($0 >> 32) == 13690 }.map { Int($0 & 0xffffffff) }.sorted()
        row["probe_v13690_f27522_step20"] = [
            "exact_found": exact20,
            "tie_group_found_step20": group20,
            "tie_group_found_step21": group21,
            "emitted_faces_v13690_step20": v13690Emitted,
        ]
        print("  [probe] 32K Single-Layer Fold step 20 (v=13690, f=27522): exact=\(exact20) group20=\(group20) group21=\(group21) emittedFaces=\(v13690Emitted)")
    }

    results.append(row)
    let fc0 = newN == 0 ? 100.0 : 100.0 * Double(hit0) / Double(newN)
    let fc1 = newN == 0 ? 100.0 : 100.0 * Double(hit1) / Double(newN)
    print("\(sc.name): " + String(format: "%.3f ms/frame | VT crit %.2f VT top4 %.2f EE crit %.2f EE top4 %.2f | FC0 %d/%d (miss %d, %.2f%%) FC1 %d/%d (miss %d, %.2f%%) | invalid %d",
                                    median(ms), 100 * vtCrit / n, 100 * vtTop / n, 100 * eeCrit / n, 100 * eeTop / n,
                                    hit0, newN, newN - hit0, fc0, hit1, newN, newN - hit1, fc1, invalid))
}

let payload: [String: Any] = ["device": device.name, "results": results]
let data = try! JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted])
try! data.write(to: URL(fileURLWithPath: outPath))
