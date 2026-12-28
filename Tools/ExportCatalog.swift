import Foundation

/// Regenerate the Python service's reference data whenever movement keys change.
@main struct ExportCatalog {
    struct Record: Encodable {
        let name: String
        let hint: String
        let hold: Bool
        let alternating: Bool
        let home: [[Double]]
        let target: [[Double]]
    }

    static func main() throws {
        let catalogue = Dictionary(uniqueKeysWithValues: Move.all.map { move in
            let (start, end) = move.keys()
            return (move.id, Record(
                name: move.name, hint: move.hint, hold: move.hold, alternating: move.alternating,
                home: start.j.map { [$0.x, $0.y] }, target: end.j.map { [$0.x, $0.y] }
            ))
        })
        precondition(catalogue.count == 42)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        // Keep one exercise per line so changes are easy to review.
        let records = try catalogue.keys.sorted().map { id in
            let data = try encoder.encode(catalogue[id]!)
            return "  \"\(id)\": " + String(decoding: data, as: UTF8.self)
        }
        print("{\n" + records.joined(separator: ",\n") + "\n}")
    }
}
