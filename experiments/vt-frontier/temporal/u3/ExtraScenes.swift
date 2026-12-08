// Additional stress/unseen scenarios matching scratch/unseen_motions.hpp 1:1
// Drop alongside Scenes.swift (extracted from Sources/fcd-bench/main.swift at eb2c132)
// and fcd_ab_strat_main.swift inside Sources/fcd-bench/.
import Foundation

private func makeNLayersCloth(gridN: Int, layers: Int, size: Float, gap: Float) -> ([Float], [UInt32]) {
    var pos = [Float]()
    var faces = [UInt32]()
    let vpl = gridN * gridN
    pos.reserveCapacity(vpl * layers * 3)
    faces.reserveCapacity((gridN - 1) * (gridN - 1) * 2 * layers * 3)
    for l in 0..<layers {
        let yB = Float(l) * gap
        for j in 0..<gridN {
            for i in 0..<gridN {
                let x = (Float(i) / Float(gridN - 1) - 0.5) * size
                let z = (Float(j) / Float(gridN - 1) - 0.5) * size
                pos.append(x)
                pos.append(yB)
                pos.append(z)
            }
        }
        let vo = UInt32(l * vpl)
        for j in 0..<(gridN - 1) {
            for i in 0..<(gridN - 1) {
                let a = vo + UInt32(j * gridN + i)
                let b = a + 1
                let c = a + UInt32(gridN)
                let d = c + 1
                faces.append(contentsOf: [a, c, b, b, c, d])
            }
        }
    }
    return (pos, faces)
}

func makeExtraScenarios() -> [Scenario] {
    let dt: Float = 1.0 / 300.0

    // U3: 32K 4-layer stacked accordion pleats under oblique 35-deg shear
    let (rU3, fU3) = makeNLayersCloth(gridN: 180, layers: 1, size: 0.6, gap: 0.0)
    let u3 = Scenario(
        name: "U3_32K_4Layer_Pleats",
        restPos: rU3, faces: fU3, queryRadius: 0.0075, steps: 25, evalSteps: [15, 20, 24]
    ) { step in
        var p = rU3
        let t = Float(step) * dt
        let vCnt = 180 * 180
        for v in 0..<vCnt {
            let x = rU3[v * 3]
            let z = rU3[v * 3 + 2]
            let u = (x + 0.3) / 0.15
            let pl = min(3, max(0, Int(floor(u))))
            let fr = u - Float(pl)
            let lx: Float = (((pl & 1) == 0) ? (fr - 0.5) : (0.5 - fr)) * 0.145
            let shear: Float = (((pl & 1) == 0) ? 1.0 : -1.0) * 0.045 * sin(12.0 * t)
            let ly: Float = (Float(pl) - 1.5) * 0.0036 + 0.0011 * sin(18.0 * lx + 16.0 * t) * cos(14.0 * z)
            p[v * 3 + 0] = lx + shear * 0.82
            p[v * 3 + 1] = ly
            p[v * 3 + 2] = z + shear * 0.57
        }
        return p
    }

    // U4: 3 disconnected parallel sheets ALL with +Y normal (adversarial for 1-bit compId parity)
    let (rU4, fU4) = makeNLayersCloth(gridN: 56, layers: 3, size: 0.55, gap: 0.0035)
    let u4 = Scenario(
        name: "U4_3Sheet_SameNormal",
        restPos: rU4, faces: fU4, queryRadius: 0.0075, steps: 25, evalSteps: [15, 20, 24]
    ) { step in
        var p = rU4
        let t = Float(step) * dt
        let n = 56 * 56
        for l in 0..<3 {
            let sx: Float = (l == 0) ? 0.18 : ((l == 1) ? -0.18 : 0.10)
            let sz: Float = (l == 2) ? 0.22 : -0.06
            for i in 0..<n {
                let v = l * n + i
                let x = rU4[v * 3]
                let z = rU4[v * 3 + 2]
                p[v * 3 + 0] = x + sx * t
                p[v * 3 + 1] = rU4[v * 3 + 1] + 0.0020 * sin(14.0 * x + 20.0 * t * Float(l + 1)) * cos(12.0 * z)
                p[v * 3 + 2] = z + sz * t
            }
        }
        return p
    }

    // U5: 32K single-layer fold rotated onto oblique (1,1,1)-like plane
    let (rU5Raw, fU5) = makeNLayersCloth(gridN: 180, layers: 1, size: 0.6, gap: 0.0)
    func rotOblique(_ x: Float, _ y: Float, _ z: Float) -> (Float, Float, Float) {
        let c1: Float = 0.81649658, s1: Float = 0.57735027
        let c2: Float = 0.70710678, s2: Float = 0.70710678
        let x1 = c1 * x - s1 * y
        let y1 = s1 * x + c1 * y
        return (x1, c2 * y1 - s2 * z, s2 * y1 + c2 * z)
    }
    var rU5 = rU5Raw
    for v in 0..<(rU5Raw.count / 3) {
        let (ox, oy, oz) = rotOblique(rU5Raw[v * 3], rU5Raw[v * 3 + 1], rU5Raw[v * 3 + 2])
        rU5[v * 3 + 0] = ox
        rU5[v * 3 + 1] = oy
        rU5[v * 3 + 2] = oz
    }
    let u5 = Scenario(
        name: "U5_32K_ObliqueFold",
        restPos: rU5, faces: fU5, queryRadius: 0.0075, steps: 25, evalSteps: [15, 20, 24]
    ) { step in
        var p = [Float](repeating: 0, count: rU5Raw.count)
        let t = Float(step) * dt
        let bR: Float = 0.0022
        let sl: Float = 0.06 * sin(10.0 * t)
        let vCnt = 180 * 180
        for v in 0..<vCnt {
            let x = rU5Raw[v * 3]
            let z = rU5Raw[v * 3 + 2]
            let lx: Float
            let ly: Float
            if x < -bR {
                lx = -x - bR
                ly = 0.0
            } else if x <= bR {
                let a = ((x + bR) / (2.0 * bR)) * Float.pi
                lx = -sin(a) * bR
                ly = (1.0 - cos(a)) * bR
            } else {
                lx = (x - bR) + sl
                ly = 2.0 * bR + 0.0018 * sin(14.0 * x + 16.0 * t) * cos(10.0 * z)
            }
            let (ox, oy, oz) = rotOblique(lx, ly, z)
            p[v * 3 + 0] = ox
            p[v * 3 + 1] = oy
            p[v * 3 + 2] = oz
        }
        return p
    }

    return [u3, u4, u5]
}