import Foundation

struct Assessment: Codable {
    var state: String
    var cue: String
    var pose: Rig?
    static func unknown(_ reason: String) -> Self { Assessment(state: "unknown", cue: reason, pose: nil) }
}

enum Coach {
    static func inspect(_ raw: Rig, for move: Move) -> Assessment {
        guard raw.j.count == 12 else {
            return .unknown("Include shoulders, hands, hips and feet in the frame.")
        }
        let size = (raw.shoulders - raw.hips).length
        guard size > 0.065, size.isFinite else { return .unknown("Move closer and face the camera.") }
        let body = Rig(j: raw.j.map { ($0 - raw.hips) * (1 / size) })
        guard body.j.allSatisfy({ $0.length < 3 }) else {
            return .unknown("Move back so all four limbs are visible.")
        }
        let (home, target) = move.keys()
        // Compare the mirrored observation to the same reference, including the correct joint weights.
        let reflected = body.flipped
        let rightLoss = (0..<12).reduce(0.0) { $0 + (reflected.j[$1] - target.j[$1]).length }
        let leftLoss = (0..<12).reduce(0.0) { $0 + (body.j[$1] - target.j[$1]).length }
        if move.alternating && rightLoss < leftLoss {
            let mirrored = MoveComparison.compare(reflected, home, target, move)
            return Assessment(state: mirrored.0, cue: mirrored.1, pose: body)
        }
        let result = MoveComparison.compare(body, home, target, move)
        return Assessment(state: result.0, cue: result.1, pose: body)
    }
}
private enum MoveComparison {
    static func compare(_ body: Rig, _ home: Rig, _ target: Rig, _ move: Move) -> (String, String) {
        let deltas = (0..<12).map { (target.j[$0] - home.j[$0]).length }
        let weights = deltas.map { move.hold || $0 > 0.24 ? 1.0 : 0.48 }
        func errors(_ model: Rig) -> [Double] {
            (0..<12).map { (body.j[$0] - model.j[$0]).length * weights[$0] }
        }
        func rms(_ e: [Double]) -> Double { sqrt(e.reduce(0) { $0 + $1 * $1 } / 12) }
        let diff = errors(target)
        let rest = errors(home)
        let biggest = diff.indices.max { diff[$0] < diff[$1] } ?? 0
        let moved = (0..<12).filter { deltas[$0] > 0.25 }
        let dot = moved.reduce(0.0) { v, i in
            let a = target.j[i] - home.j[i]
            let b = body.j[i] - home.j[i]
            return v + a.x * b.x + a.y * b.y
        }
        let progress = dot / max(0.01, moved.reduce(0) { $0 + deltas[$1] * deltas[$1] })
        if rms(diff) < 0.29 && diff[biggest] < 0.60 && (move.hold || progress > 0.62) {
            return (
                "target", move.hold ? "Position matches the guide." : "Target reached. Return with control."
            )
        }
        if !move.hold && rms(rest) < 0.26 && progress < 0.35 { return ("ready", move.hint) }
        let region = [
            "shoulder", "elbow", "hand", "shoulder", "elbow", "hand", "hip", "knee", "foot", "hip", "knee",
            "foot",
        ][biggest]
        let point = body.j[biggest]
        let goal = target.j[biggest]
        let gap = goal - point
        let direction =
            abs(gap.y) > abs(gap.x)
            ? (gap.y > 0 ? "higher" : "lower")
            : (abs(goal.x) > abs(point.x) ? "farther out" : "closer to center")
        if diff[biggest] < 0.28 { return ("transition", move.hint) }
        return (
            "transition",
            "The guide shows the \(region) \(direction). Compare the two positions and stay within a comfortable range."
        )
    }
}
