import FastCollision
import Foundation
import Metal

let scene = makeScenarios().first { $0.name == "32K Two-Layer Shear" }!
let step = 19
let frames = (0...step).map { scene.makeFrame($0) }
let mesh = CollisionMesh(restPositions: scene.restPos, faces: scene.faces)
let args = CommandLine.arguments
let output = URL(fileURLWithPath: args[2])

func write(_ object: [String: Any]) throws {
    try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]).write(to: output)
}

if args[1] == "oracle" {
    var priorKeys = Set<UInt64>(), priorTieMembers = Set<UInt64>()
    for frame in frames.dropLast() {
        let truth = ExactCpuOracle.evaluate(mesh: mesh, pos: frame, queryRadius: scene.queryRadius)
        priorKeys.formUnion(truth.vtCrit)
        for group in truth.vtCritGroups { priorTieMembers.formUnion(group.members) }
    }
    let truth = ExactCpuOracle.evaluate(mesh: mesh, pos: frames[step], queryRadius: scene.queryRadius)
    let newKeys = truth.vtCrit.subtracting(priorKeys)
    let newSingletons = truth.vtCritGroups.filter {
        $0.slots == 1 && $0.members.count == 1 && newKeys.contains($0.members[0])
    }.map { $0.members[0] }
    // Exclude keys that could have received tied credit at any earlier frame.
    let keys = newSingletons.filter { !priorTieMembers.contains($0) }.sorted()
    var rows = [[String: Any]]()
    for key in keys {
        let vertex = Int(key >> 32), face = Int(UInt32(truncatingIfNeeded: key))
        let fv = (0..<3).map { Int(mesh.faces[3 * face + $0]) }
        func distance(_ frame: [Float]) -> Float {
            let p = ExactCpuOracle.readV3(frame, vertex)
            return sqrt(ExactCpuOracle.triDistSq(ExactCpuOracle.readV3(frame, fv[0]),
                                                ExactCpuOracle.readV3(frame, fv[1]),
                                                ExactCpuOracle.readV3(frame, fv[2]), p))
        }
        let priorMin = frames.dropLast().map(distance).min()!
        rows.append(["key": key, "vertex": vertex, "face": face, "distance_m": distance(frames[step]),
                     "min_prior_distance_m": priorMin, "first_below_threshold": priorMin >= 0.5 * scene.queryRadius])
    }
    try write(["scene": scene.name, "frame": step, "dimension": "m", "critical_threshold_m": scene.queryRadius * 0.5,
               "new_official_keys": newKeys.count, "new_official_singletons": newSingletons.count,
               "singletons_with_no_prior_tie_membership": keys.count, "pairs": rows])
} else {
    guard let device = MTLCreateSystemDefaultDevice() else { fatalError("Metal device unavailable") }
    let configuration = CollisionConfig(backend: .stKnn, queryRadius: scene.queryRadius, hashStride: 2)
    let engine = try FastCollisionEngine(device: device, mesh: mesh, config: configuration)
    let data = try Data(contentsOf: URL(fileURLWithPath: args[3]))
    let truth = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    let cohort = Set((truth["pairs"] as! [[String: Any]]).map { ($0["key"] as! NSNumber).uint64Value })
    engine.reset()
    for frame in frames.dropLast() { _ = engine.detect(positions: frame, queryRadius: scene.queryRadius) }
    let result = engine.detect(positions: frames[step], queryRadius: scene.queryRadius)
    let emitted = Set(zip(result.vtV, result.vtF).map { ExactCpuOracle.packKey($0.0, $0.1) })
    try write(["device": device.name, "hits": emitted.intersection(cohort).sorted(), "emitted_vt_count": emitted.count])
}
