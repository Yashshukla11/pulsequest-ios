import Foundation

enum Goal: String, Codable, CaseIterable, Identifiable {
    case balanced = "Full body"
    case conditioning = "Weight management"
    case cardio = "Endurance"
    case strength = "Strength"
    case mobility = "Mobility"
    case yoga = "Yoga"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .balanced: return "figure.mixed.cardio"
        case .conditioning: return "figure.walk.motion"
        case .cardio: return "heart.fill"
        case .strength: return "dumbbell.fill"
        case .mobility: return "figure.flexibility"
        case .yoga: return "figure.yoga"
        }
    }
}
enum Experience: String, Codable, CaseIterable, Identifiable {
    case easy = "Starting out"
    case regular = "Regular"
    case advanced = "Advanced"
    var id: String { rawValue }
    var level: Int { Self.allCases.firstIndex(of: self)! + 1 }
}

struct Preferences: Equatable, Codable {
    var goal = Goal.balanced
    var level = Experience.easy
    var minutes = 10
    var lowImpact = true
    var avoidDeepBends = false
    var avoidOverhead = false
    var seed: UInt64 = 23
}

struct Move: Identifiable, Hashable {
    let id: String
    let name: String
    let goal: Goal
    let level: Int
    let hint: String
    let flags: String
    init(_ id: String, _ name: String, _ goal: Goal, _ level: Int, _ hint: String, _ flags: String = "") {
        self.id = id
        self.name = name
        self.goal = goal
        self.level = level
        self.hint = hint
        self.flags = flags
    }
    var hold: Bool { flags.contains("h") }
    var alternating: Bool { flags.contains("a") }
    var tempo: Double { hold ? 5 : (goal == .cardio ? 2.4 : goal == .mobility ? 4 : 3.6) }
    var label: String { hold ? "Hold" : alternating ? "Alternate sides" : "Repeat" }

    // w: warm-up, c: cool-down, h: static hold, a: alternate, j: impact, b: deep bend, o: overhead
    static let all: [Move] = [
        .init("march", "Easy march", .cardio, 1, "Lift one knee at a time and swing the opposite arm.", "wa"),
        .init(
            "open", "Chest opener", .mobility, 1, "Bring both forearms together, then open to a wide W.", "wc"),
        .init("tap", "Side taps", .cardio, 1, "Tap one foot out to the side and return to center.", "wa"),
        .init(
            "curl", "Standing curls", .strength, 1,
            "Keep elbows near your waist and lift both hands toward your shoulders.", "w"),
        .init(
            "sway", "Side reaches", .mobility, 1,
            "Slide one hand down the outside of your leg, then change sides.", "wca"),
        .init(
            "dig", "Heel digs", .cardio, 1, "Place one heel diagonally out with the toes lifted. Switch sides.",
            "wa"),
        .init(
            "row", "Standing rows", .strength, 1,
            "Draw both elbows back toward your ribs, then extend your arms.", "w"),
        .init(
            "knee", "Knee drives", .cardio, 2,
            "Raise each knee toward your waist. Bring your elbows down to meet it.", "a"),
        .init(
            "jack", "Jumping jacks", .cardio, 2, "Open your feet as both arms rise, then land softly together.",
            "jo"),
        .init(
            "stepJack", "Step jacks", .cardio, 1,
            "Step one foot wide while reaching both arms up, then switch.", "ao"),
        .init(
            "kick", "Side kicks", .cardio, 2, "Extend one leg to the side at a comfortable height and return.",
            "a"),
        .init(
            "skater", "Skater steps", .cardio, 2,
            "Shift sideways and tap the trailing foot diagonally behind you.", "a"),
        .init(
            "cross", "Cross crunch", .cardio, 2,
            "Bring your opposite elbow and raised knee toward one another.", "a"),
        .init(
            "box", "Side punches", .cardio, 1,
            "Start with hands at chest height. Extend one fist sideways and return.", "a"),
        .init(
            "skip", "Power skips", .cardio, 3, "Lift one knee and reach the opposite hand up with a light hop.",
            "jao"),
        .init("heel", "Heel curls", .cardio, 1, "Bend one knee and lift that heel back. Alternate sides.", "a"),
        .init(
            "star", "Star jumps", .cardio, 3,
            "Start compact, jump into a wide star and return with soft knees.", "jb"),
        .init(
            "squat", "Bodyweight squat", .strength, 2,
            "Bend both knees and lower your hips, then return to standing.", "b"),
        .init(
            "sumo", "Wide squat", .strength, 2,
            "Keep a wide stance and lower with your knees tracking toward your feet.", "b"),
        .init(
            "lunge", "Lateral lunges", .strength, 2,
            "Bend one knee and move your hips toward it. Return to center.", "ab"),
        .init(
            "press", "Overhead press", .strength, 1,
            "From bent elbows, reach both hands above your head and return.", "o"),
        .init(
            "raise", "Lateral raises", .strength, 1,
            "Raise both arms out to shoulder height, then lower with control."),
        .init(
            "abduct", "Side leg lifts", .strength, 1,
            "Keep your trunk upright while lifting one straight leg to the side.", "a"),
        .init(
            "pulse", "Squat and reach", .strength, 3, "Lower into a squat, then rise and reach overhead.", "bo"),
        .init(
            "goalpost", "Goalpost pulls", .strength, 1,
            "Start in a T. Bend elbows upright as if framing a goal, then extend."),
        .init(
            "fly", "Butterfly press", .strength, 1,
            "Keep elbows lifted and move the forearms together and apart."),
        .init(
            "balance", "Knee balance", .strength, 2,
            "Raise a knee, open both arms for balance, then repeat on the other side.", "a"),
        .init(
            "sweep", "Arm sweeps", .mobility, 1, "Sweep both arms outward to a high V, then return slowly.",
            "co"),
        .init(
            "circle", "Arm circles", .mobility, 1,
            "Trace small circles with both hands, with your arms spread wide.", "w"),
        .init(
            "hug", "Shoulder hugs", .mobility, 1,
            "Open your arms, then bring each hand toward the opposite shoulder.", "wc"),
        .init(
            "gate", "Hip openers", .mobility, 2, "Lift a bent knee, open it outward, then switch sides.", "a"),
        .init(
            "wind", "Windmill reaches", .mobility, 2,
            "Turn and reach toward the opposite shin, then stand tall.", "ab"),
        .init(
            "elbow", "Elbow arcs", .mobility, 1,
            "With hands near the shoulders, raise the elbows out and lower again.", "wc"),
        .init(
            "bow", "Standing side arc", .mobility, 1,
            "Reach one arm over your head and lean gently away. Alternate.", "aco"),
        .init(
            "tree", "Tree balance", .yoga, 2,
            "Rest one foot against the standing calf, away from the knee. Bring palms together.", "a"),
        .init(
            "mountain", "Mountain pose", .yoga, 1,
            "Stand tall with your feet near each other and hands beside your thighs.", "hc"),
        .init(
            "warrior", "Warrior II", .yoga, 2,
            "Open to a wide stance, bend one knee and reach your arms apart. Switch.", "ab"),
        .init(
            "goddess", "Goddess hold", .yoga, 3,
            "Hold a wide bent-knee position with your elbows in a goalpost.", "hb"),
        .init(
            "palm", "Upward salute", .yoga, 1,
            "Reach both hands high, with relaxed shoulders and feet together.", "hco"),
        .init(
            "triangle", "Triangle reach", .yoga, 2,
            "Tilt your torso sideways with one hand on your shin and one above. Switch.", "ao"),
        .init(
            "eagle", "Eagle arms", .yoga, 1,
            "Cross your forearms at the chest with elbows lifted. Release and repeat.", "c"),
        .init(
            "starhold", "Five-point star", .yoga, 1,
            "Hold a wide stance with arms extended at shoulder height.", "hc"),
    ]
    static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
}

struct Circuit {
    var moves: [Move]
    var seconds: Int { moves.count * 40 }
    struct Slot: Equatable {
        var index: Int
        var preview: Bool
        var left: Int
        var phase: Double
    }
    func slot(at time: Double) -> Slot? {
        guard time >= 0, time < Double(seconds) else { return nil }
        let t = Int(time)
        let i = t / 40
        let r = t % 40
        return Slot(
            index: i, preview: r < 10, left: (r < 10 ? 10 : 40) - r,
            phase: time - Double(i * 40 + (r < 10 ? 0 : 10)))
    }
    func activeSeconds(at time: Int) -> Int {
        let t = min(max(time, 0), seconds)
        return t / 40 * 30 + max(0, t % 40 - 10)
    }
    static func make(_ p: Preferences) -> Circuit {
        let available = Move.all.filter {
            $0.level <= p.level.level && !(p.lowImpact && $0.flags.contains("j"))
                && !(p.avoidDeepBends && $0.flags.contains("b")) && !(p.avoidOverhead && $0.flags.contains("o"))
        }
        var rng = p.seed
        func jitter() -> Int {
            rng = rng &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int(rng >> 57)
        }
        var picked = [Move]()
        var counts = [String: Int]()
        let total = 15 * min(3, max(1, p.minutes / 10))
        for slot in 0..<total {
            let recent = Set(picked.suffix(min(14, available.count - 1)).map(\.id))
            let pool = available.filter { !recent.contains($0.id) }
            let ranked = pool.map { move -> (Move, Int) in
                var points = jitter() - 100 * (counts[move.id] ?? 0)
                if slot < 2 {
                    if move.flags.contains("w") { points += 2000 }
                } else if slot >= total - 2 {
                    if move.flags.contains("c") { points += 2000 }
                } else {
                    if move.goal == p.goal { points += 310 }
                    if p.goal == .conditioning {
                        points += move.goal == .cardio ? 275 : (move.goal == .strength ? 160 : 0)
                    }
                    if move.level == p.level.level { points += 55 }
                    if picked.last?.goal == move.goal { points -= p.goal == .balanced ? 210 : 80 }
                    if move.hold && picked.last?.hold == true { points -= 300 }
                }
                // Keep warm-up and cooldown options for the ends of each circuit.
                if !move.flags.contains("c") && slot >= total - 14 && slot < total - 2 { points += 45 }
                return (move, points)
            }
            guard let best = ranked.max(by: { $0.1 < $1.1 })?.0 else { break }
            picked.append(best)
            counts[best.id, default: 0] += 1
        }
        return Circuit(moves: picked)
    }
}
