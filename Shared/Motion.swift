import Foundation

struct V: Codable, Equatable {
    var x: Double, y: Double
    init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }
    static func + (l: V, r: V) -> V { V(l.x + r.x, l.y + r.y) }
    static func - (l: V, r: V) -> V { V(l.x - r.x, l.y - r.y) }
    static func * (l: V, r: Double) -> V { V(l.x * r, l.y * r) }
    var length: Double { hypot(x, y) }
    var reflected: V { V(-x, y) }
    func towards(_ p: V, _ f: Double) -> V { self + (p - self) * f }
    func turn(_ p: V, _ f: Double) -> V {
        let a = atan2(y, x)
        let d = atan2(p.y, p.x) - a
        let theta = a + atan2(sin(d), cos(d)) * f
        return V(cos(theta), sin(theta)) * (length + (p.length - length) * f)
    }
}
// Coordinates in torso lengths, y upward. Left/right refer to the viewer's screen.
struct Rig: Codable, Equatable {
    var j = [
        V(-0.37, 1), V(-0.45, 0.46), V(-0.46, -0.06), V(0.37, 1), V(0.45, 0.46), V(0.46, -0.06),
        V(-0.21, 0), V(-0.24, -0.81), V(-0.25, -1.65), V(0.21, 0), V(0.24, -0.81), V(0.25, -1.65),
    ]
    var shoulders: V { (j[0] + j[3]) * 0.5 }
    var hips: V { (j[6] + j[9]) * 0.5 }
    var flipped: Rig { Rig(j: [3, 4, 5, 0, 1, 2, 9, 10, 11, 6, 7, 8].map { j[$0].reflected }) }
    func blend(_ end: Rig, _ f: Double) -> Rig {
        var pose = self
        for root in [0, 3, 6, 9] {
            pose.j[root] = j[root].towards(end.j[root], f)
            for i in root + 1...root + 2 {
                let bone = (j[i] - j[i - 1]).turn(end.j[i] - end.j[i - 1], f)
                pose.j[i] = pose.j[i - 1] + bone
            }
        }
        return pose
    }
    mutating func arms(_ e: V, _ h: V) {
        j[1] = e
        j[2] = h
        j[4] = e.reflected
        j[5] = h.reflected
    }
    mutating func legs(_ k: V, _ a: V) {
        j[7] = k
        j[8] = a
        j[10] = k.reflected
        j[11] = a.reflected
    }
    mutating func wide() { arms(V(-0.93, 1), V(-1.48, 1)) }
    mutating func up() { arms(V(-0.49, 1.53), V(-0.43, 2.09)) }
    mutating func goal() { arms(V(-0.9, 0.97), V(-0.9, 1.52)) }
    mutating func stance() { legs(V(-0.55, -0.74), V(-0.89, -1.49)) }
    mutating func bend(_ x: Double) {
        let t = V(x, sqrt(max(0, 1 - x * x)))
        let normal = V(t.y, -t.x)
        for i in 0..<6 { j[i] = t * j[i].y + normal * j[i].x }
    }
}
extension Move {
    func keys() -> (Rig, Rig) {
        var r = Rig()
        var p = Rig()
        switch id {
        case "march":
            p.j[7] = V(-0.34, -0.41)
            p.j[8] = V(-0.32, -1.20)
            p.j[4] = V(0.47, 0.57)
            p.j[5] = V(0.29, 0.94)
        case "open":
            r.arms(V(-0.16, 0.68), V(-0.13, 1.15))
            p.goal()
        case "tap":
            p.j[7] = V(-0.6, -0.73)
            p.j[8] = V(-1, -1.46)
            p.j[10].y = -0.72
            p.j[11].y = -1.46
            p.j[1] = V(-0.85, 0.78)
            p.j[2] = V(-1.36, 0.58)
        case "curl":
            p.arms(V(-0.54, 0.47), V(-0.4, 0.99))
        case "sway":
            p.bend(-0.36)
            p.j[1] = V(-0.65, 0.3)
            p.j[2] = V(-0.57, -0.24)
        case "dig":
            p.j[7] = V(-0.51, -0.71)
            p.j[8] = V(-0.81, -1.49)
            p.j[11].y = -1.49
            p.arms(V(-0.64, 0.54), V(-0.28, 0.28))
        case "row":
            r.arms(V(-0.56, 0.64), V(-0.67, 0.32))
            p.arms(V(-0.8, 0.67), V(-0.35, 0.49))
        case "knee":
            r.arms(V(-0.75, 1.27), V(-0.57, 1.75))
            p.j[7] = V(-0.31, 0.06)
            p.j[8] = V(-0.3, -0.76)
            p.arms(V(-0.46, 0.49), V(-0.2, 0.14))
        case "jack", "stepJack":
            p.up()
            if id == "jack" {
                p.stance()
            } else {
                p.j[7] = V(-0.62, -0.72)
                p.j[8] = V(-1.03, -1.47)
                p.j[11].y = -1.47
            }
        case "kick", "abduct":
            r.wide()
            p.wide()
            p.j[7] = V(-0.94, id == "kick" ? -0.22 : -0.46)
            p.j[8] = V(-1.65, id == "kick" ? -0.45 : -0.91)
            if id == "kick" {
                r.arms(V(-0.59, 0.52), V(-0.35, 1.01))
                p.arms(V(-0.59, 0.52), V(-0.35, 1.01))
            }
        case "skater":
            p.bend(-0.32)
            p.j[10] = V(0.04, -0.6)
            p.j[11] = V(-0.69, -1.35)
            p.j[7] = V(-0.35, -0.55)
            p.j[8] = V(-0.49, -1.36)
            p.j[1] = V(-1.05, 0.61)
            p.j[2] = V(-1.52, 0.45)
            p.j[5] = V(-0.32, 0.25)
        case "cross":
            r.goal()
            p.bend(-0.27)
            p.j[7] = V(-0.17, 0.13)
            p.j[8] = V(-0.31, -0.66)
            p.j[4] = V(-0.06, 0.55)
            p.j[5] = V(-0.43, 0.93)
            p.j[1] = V(-1.02, 0.68)
            p.j[2] = V(-0.71, 1.13)
        case "box":
            r.arms(V(-0.49, 0.56), V(-0.21, 0.99))
            p = r
            p.j[1] = V(-0.9, 1.04)
            p.j[2] = V(-1.44, 1.09)
        case "skip":
            p.j[7] = V(-0.46, 0.1)
            p.j[8] = V(-0.58, -0.71)
            p.j[4] = V(0.43, 1.56)
            p.j[5] = V(0.47, 2.1)
        case "heel":
            p.j[7] = V(-0.38, -0.78)
            p.j[8] = V(-0.72, -0.4)
            p.arms(V(-0.76, 0.62), V(-0.43, 0.97))
        case "star":
            r.legs(V(-0.49, -0.48), V(-0.43, -1.25))
            p.arms(V(-0.85, 1.3), V(-1.33, 1.58))
            p.legs(V(-0.74, -0.62), V(-1.25, -1.27))
        case "squat", "sumo", "pulse":
            let wide = id == "sumo"
            if wide { r.stance() } else { r.legs(V(-0.37, -0.76), V(-0.53, -1.58)) }
            if id == "pulse" { r.up() }
            p.legs(V(wide ? -0.94 : -0.56, -0.34), V(wide ? -0.89 : -0.53, -1.12))
            p.arms(V(-0.54, 0.5), V(-0.09, 0.8))
        case "lunge", "warrior":
            r.stance()
            p.stance()
            p.j[7] = V(-0.91, -0.35)
            p.j[8] = V(-0.91, -1.18)
            p.j[10] = V(0.77, -0.57)
            p.j[11] = V(1.36, -1.18)
            if id == "warrior" {
                p.wide()
                r.wide()
            } else {
                p.arms(V(-0.51, 0.48), V(-0.06, 0.78))
                p.bend(-0.21)
            }
        case "press":
            r.goal()
            p.up()
        case "raise": p.wide()
        case "goalpost":
            r.wide()
            p.goal()
        case "fly":
            r.goal()
            p.arms(V(-0.14, 0.96), V(-0.12, 1.49))
        case "balance":
            p.wide()
            p.j[7] = V(-0.38, 0.02)
            p.j[8] = V(-0.39, -0.82)
        case "sweep": p.arms(V(-0.71, 1.41), V(-1.06, 1.84))
        case "circle":
            r.arms(V(-0.92, 0.88), V(-1.4, 0.67))
            p.arms(V(-0.91, 1.14), V(-1.42, 1.36))
        case "hug":
            r.wide()
            p.arms(V(-0.15, 0.62), V(0.31, 0.95))
        case "gate":
            p.j[7] = V(-0.98, -0.17)
            p.j[8] = V(-0.94, -0.98)
            p.arms(V(-0.75, 0.59), V(-0.34, 0.22))
        case "wind":
            r.wide()
            r.stance()
            p.stance()
            p.bend(-0.66)
            p.j[4] = V(-0.45, 0.48)
            p.j[5] = V(-0.69, -0.02)
            p.j[1] = V(-1.41, 0.81)
            p.j[2] = V(-1.91, 1.00)
        case "elbow":
            r.arms(V(-0.49, 0.46), V(-0.43, 0.97))
            p.arms(V(-0.9, 1.02), V(-0.43, 1.19))
        case "bow":
            p.j[4] = V(0.48, 1.53)
            p.j[5] = V(0.31, 2.05)
            p.bend(-0.46)
            p.j[1] = V(-0.72, 0.24)
            p.j[2] = V(-0.55, -0.28)
        case "tree":
            p.arms(V(-0.46, 0.5), V(-0.04, 0.82))
            p.j[7] = V(-0.74, -0.46)
            p.j[8] = V(0.04, -0.91)
        case "mountain":
            p.legs(V(-0.15, -0.82), V(-0.1, -1.64))
            p.arms(V(-0.5, 0.45), V(-0.54, -0.1))
        case "goddess":
            p.goal()
            p.legs(V(-0.89, -0.42), V(-0.85, -1.23))
        case "palm":
            p.up()
            p.j[2].x = -0.04
            p.j[5].x = 0.04
        case "triangle":
            r.wide()
            r.stance()
            p.wide()
            p.stance()
            p.bend(-0.85)
        case "eagle":
            r.arms(V(-0.8, 0.76), V(-0.63, 1.23))
            p.arms(V(0.05, 0.67), V(-0.14, 1.15))
        case "starhold":
            p.wide()
            p.stance()
        default: break
        }
        return (r, p)
    }
    func rig(at seconds: Double) -> Rig {
        let (a, b) = keys()
        if hold { return b }
        let cycle = seconds / tempo
        let t = cycle - floor(cycle)
        let side = alternating && Int(cycle) % 2 != 0
        let amount = 0.5 - 0.5 * cos(t * 2 * Double.pi)
        var body = a.blend(b, amount)
        if id == "circle" {
            for i in [2, 5] { body.j[i].x += sin(t * 2 * Double.pi) * 0.13 }
        }
        return side ? body.flipped : body
    }
}
