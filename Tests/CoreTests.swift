import Foundation

@main struct CoreTests {
    static func main() {
        precondition(Move.all.count == 42 && Move.byID.count == 42)
        for m in Move.all {
            let (a, b) = m.keys()
            precondition(Coach.inspect(b, for: m).state == "target", "Target " + m.id)
            if !m.hold {
                precondition(Coach.inspect(a, for: m).state == "ready", "Home " + m.id)
                precondition(a != b)
            }
            if m.alternating {
                precondition(Coach.inspect(b.flipped, for: m).state == "target", "Mirror " + m.id)
            }
            for sample in 0...60 { precondition(m.rig(at: Double(sample) / 10).j.allSatisfy { $0.length < 3 }) }
        }
        var trials = 0
        for goal in Goal.allCases {
            for level in Experience.allCases {
                for length in [10, 20, 30] {
                    for mask in 0...7 {
                        let p = Preferences(
                            goal: goal, level: level, minutes: length, lowImpact: mask & 1 > 0,
                            avoidDeepBends: mask & 2 > 0, avoidOverhead: mask & 4 > 0)
                        let c = Circuit.make(p)
                        precondition(c.seconds == length * 60 && c.moves.count == 15 * length / 10)
                        precondition(c.moves == Circuit.make(p).moves && Set(c.moves.prefix(15)).count == 15)
                        precondition(
                            c.moves.allSatisfy { m in
                                m.level <= level.level && !(p.lowImpact && m.flags.contains("j"))
                                    && !(p.avoidDeepBends && m.flags.contains("b"))
                                    && !(p.avoidOverhead && m.flags.contains("o"))
                            })
                        for i in c.moves.indices {
                            let t = Double(i * 40)
                            precondition(c.slot(at: t)?.preview == true && c.slot(at: t)?.left == 10)
                            precondition(c.slot(at: t + 9.99)?.left == 1)
                            precondition(c.slot(at: t + 10)?.left == 30 && c.slot(at: t + 10)?.preview == false)
                            precondition(c.slot(at: t + 39.99)?.left == 1)
                        }
                        precondition(
                            c.slot(at: Double(c.seconds)) == nil
                                && c.activeSeconds(at: c.seconds) == length * 45)
                        trials += 1
                    }
                }
            }
        }
        print("PASS", Move.all.count, "motion references and", trials, "session profiles")
        print("Default plan", Circuit.make(Preferences()).moves.map(\.name))
    }
}
