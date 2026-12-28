import CoreGraphics
import Foundation

struct Look: Codable, Equatable {
    var skin = 1
    var hair = 0
    var outfit = 0
    static let shades = [0xffd7bc, 0xe99c6b, 0xb96948, 0x7c4232, 0x522c27]
    static let kits = [0x49f2bd, 0xff9366, 0xb89aff, 0x60c7ff, 0xff6ca9]
}
enum Art {
    static func color(_ hex: Int, _ alpha: Double = 1) -> CGColor {
        CGColor(
            red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255,
            blue: Double(hex & 255) / 255, alpha: alpha)
    }
    static func studio(_ c: CGContext, _ size: CGSize) {
        let w = size.width
        let h = size.height
        let colors = [color(0x242046), color(0x171b34), color(0x0e1226)] as CFArray
        let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil)!
        c.drawLinearGradient(
            gradient, start: .zero, end: CGPoint(x: w * 0.7, y: h), options: [.drawsAfterEndLocation])
        c.setStrokeColor(color(0x868aff, 0.12))
        c.setLineWidth(w * 0.003)
        for factor in [0.65, 0.83, 1.01] {
            let d = w * factor
            c.strokeEllipse(in: CGRect(x: (w - d) / 2, y: h * 0.45 - d / 2, width: d, height: d))
        }
        for i in -6...6 {
            c.move(to: CGPoint(x: w / 2 + w * Double(i) * 0.10, y: h * 0.79))
            c.addLine(to: CGPoint(x: w / 2 + w * Double(i) * 0.19, y: h))
            c.strokePath()
        }
        for y in [0.79, 0.824, 0.88, 0.96] {
            c.move(to: CGPoint(x: 0, y: h * y))
            c.addLine(to: CGPoint(x: w, y: h * y))
            c.strokePath()
        }
        c.setStrokeColor(color(0x4debc0, 0.42))
        c.setLineWidth(w * 0.004)
        c.strokeEllipse(in: CGRect(x: w * 0.15, y: h * 0.812, width: w * 0.7, height: h * 0.15))
    }
    static func athlete(
        _ c: CGContext, _ size: CGSize, _ pose: Rig, _ style: Look = Look(), jump: Double = 0,
        ghost: Bool = false
    ) {
        let scale = min(size.width / 4.5, size.height / 4.48)
        let floor = min(pose.j[8].y, pose.j[11].y)
        c.saveGState()
        defer { c.restoreGState() }
        c.translateBy(x: size.width / 2, y: size.height * 0.885)
        c.scaleBy(x: scale, y: -scale)
        let ink = 0x0b0d21
        let kit = Look.kits[style.outfit % Look.kits.count]
        let skin = Look.shades[style.skin % Look.shades.count]
        func ellipse(_ center: V, _ rx: Double, _ ry: Double, _ fill: Int, _ alpha: Double = 1) {
            c.setFillColor(color(fill, alpha))
            c.fillEllipse(in: CGRect(x: center.x - rx, y: center.y - ry, width: rx * 2, height: ry * 2))
        }
        func path(_ points: [V], _ fill: Int, _ edge: Bool = false) {
            c.beginPath()
            c.move(to: CGPoint(x: points[0].x, y: points[0].y))
            for p in points.dropFirst() { c.addLine(to: CGPoint(x: p.x, y: p.y)) }
            c.closePath()
            c.setLineWidth(0.028)
            c.setFillColor(color(fill))
            c.setStrokeColor(color(ink))
            c.drawPath(using: edge ? .fillStroke : .fill)
        }
        func line(_ a: V, _ b: V, _ width: Double, _ fill: Int, _ outline: Bool = false) {
            if outline { line(a, b, width + 0.047, ink) }
            c.setStrokeColor(color(fill))
            c.setLineWidth(width)
            c.move(to: CGPoint(x: a.x, y: a.y))
            c.addLine(to: CGPoint(x: b.x, y: b.y))
            c.strokePath()
        }
        c.setLineCap(.round)
        c.setLineJoin(.round)
        ellipse(V(0, -0.1), 1.04 - jump, 0.083, 0x090b20, 0.5)
        c.translateBy(x: 0, y: -floor + jump)
        let j = pose.j
        if ghost {
            for a in [0, 3, 6, 9] {
                line(j[a], j[a + 1], 0.065, kit)
                line(j[a + 1], j[a + 2], 0.06, kit)
            }
            line(j[0], j[3], 0.07, kit)
            line(pose.hips, pose.shoulders, 0.08, kit)
            line(j[6], j[9], 0.07, kit)
            for p in j { ellipse(p, 0.065, 0.065, 0xffffff) }
            return
        }
        for i in [6, 9] {
            let hip = j[i]
            let k = j[i + 1]
            let f = j[i + 2]
            let s = i == 6 ? -1.0 : 1.0
            line(k, f, 0.191, 0x373863, true)
            line(k.towards(f, 0.28), k.towards(f, 0.8), 0.12, 0x242340)
            line(hip, k, 0.245, 0x2d3052, true)
            line(hip, hip.towards(k, 0.49), 0.3, 0x191b35, true)
            line(hip + V(s * 0.104, 0), hip.towards(k, 0.4) + V(s * 0.104, 0), 0.037, kit)
            line(k.towards(f, 0.79), f, 0.194, 0xe3e9fa)
            line(f, f + V(s * 0.19, -0.045), 0.195, ink, true)
            line(f + V(0, 0.025), f + V(s * 0.17, -0.025), 0.145, kit)
            line(f + V(-s * 0.06, -0.109), f + V(s * 0.26, -0.109), 0.056, 0xf9fbff)
        }
        let v = pose.shoulders - pose.hips
        let right = V(v.y, -v.x)
        func local(_ x: Double, _ y: Double) -> V { pose.hips + v * y + right * x }
        line(j[6], j[9], 0.25, 0x171731)
        line(local(0, 1), local(0, 1.22), 0.21, skin, true)
        path(
            [
                j[0], local(-0.12, 1.08), local(0, 0.96), local(0.12, 1.08), j[3], local(0.28, 0.51),
                j[9] + V(0.11, 0.03), j[6] + V(-0.11, 0.03), local(-0.28, 0.51),
            ], kit, true)
        path(
            [
                local(-0.34, 0.95), local(-0.09, 0.46), local(0.29, 0.14), local(0.32, 0.05),
                local(-0.32, 0.05), local(-0.27, 0.61),
            ], 0x1a2543)
        path(
            [
                local(-0.02, 0.81), local(0.15, 0.81), local(0.02, 0.63), local(0.12, 0.63), local(-0.09, 0.38),
                local(-0.03, 0.56), local(-0.14, 0.56),
            ], ink)
        let head = local(0, 1.385)
        c.saveGState()
        c.translateBy(x: head.x, y: head.y)
        c.rotate(by: atan2(v.y, v.x) - Double.pi / 2)
        let hair = style.hair == 2 ? 0x7a342a : 0x181931
        if style.hair == 1 {
            ellipse(V(-0.18, 0.34), 0.18, 0.18, ink)
            ellipse(V(-0.18, 0.36), 0.144, 0.14, hair)
        }
        ellipse(V(0, 0.055), 0.309, 0.333, ink)
        ellipse(V(0, 0.042), 0.281, 0.3, hair)
        for x in [-0.258, 0.258] {
            ellipse(V(x, -0.034), 0.066, 0.084, ink)
            ellipse(V(x, -0.034), 0.048, 0.066, skin)
        }
        ellipse(V(0, -0.04), 0.266, 0.278, ink)
        ellipse(V(0, -0.04), 0.243, 0.253, skin)
        path(
            [
                V(-0.26, 0.04), V(-0.32, 0.31), V(-0.2, 0.29), V(-0.25, 0.41), V(-0.02, 0.32), V(0.13, 0.44),
                V(0.18, 0.31), V(0.28, 0.31), V(0.25, 0.06), V(0.15, 0.15), V(0.04, 0.055), V(-0.04, 0.14),
                V(-0.14, 0.07), V(-0.17, 0.16),
            ], hair)
        path(
            [V(-0.26, 0.2), V(-0.16, 0.29), V(0.05, 0.31), V(-0.05, 0.26), V(0.19, 0.24), V(-0.11, 0.23)],
            0x4c436c)
        line(V(-0.25, 0.119), V(0.25, 0.119), 0.068, kit, true)
        for x in [-0.107, 0.107] {
            ellipse(V(x, -0.046), 0.033, 0.061, ink)
            ellipse(V(x - 0.007, -0.021), 0.0095, 0.017, 0xffffff)
            line(V(x - 0.04, 0.043), V(x + 0.04, 0.043), 0.021, hair)
        }
        line(V(-0.042, -0.166), V(0, -0.184), 0.02, ink)
        line(V(0, -0.184), V(0.052, -0.149), 0.02, ink)
        c.restoreGState()
        for i in [0, 3] {
            let shoulder = j[i]
            let e = j[i + 1]
            let h = j[i + 2]
            line(shoulder, e, 0.153, skin, true)
            line(shoulder, shoulder.towards(e, 0.45), 0.214, kit, true)
            line(e, h, 0.142, skin, true)
            line(e.towards(h, 0.63), e.towards(h, 0.82), 0.17, ink)
            line(e.towards(h, 0.68), e.towards(h, 0.76), 0.171, kit)
            ellipse(h, 0.114, 0.124, ink)
            ellipse(h, 0.091, 0.103, skin)
        }
    }
}
