import Foundation

/// Use only with a disposable loopback server. No Health, Keychain, video or device access.
@main struct ClientTests {
    static func main() async throws {
        let url = "http://127.0.0.1:4297"
        let first = try League(address: url, account: nil)
        let name = "trial_" + UUID().uuidString.prefix(8)
        let credential = [
            "handle": String(name), "password": UUID().uuidString, "city": "Test", "area": "Zone",
            "gender": "Private",
        ]
        let owner = try await first.call("signup", credential, as: Account.self)
        let client = try League(address: url, account: owner)
        let ticket = try await client.call(
            "begin", ["moves": Circuit.make(Preferences()).moves.map(\.id)], as: SessionTicket.self)
        let session = ["code": ticket.code]
        let report = try await client.call("finish", session, as: Report.self)
        precondition(
            report.items.count == 15
                && report.items.allSatisfy { $0.status == "Insufficient view" && $0.seconds == 0 })
        let check = try await client.call("status", session, as: Verification.self)
        precondition(check.points == 0)
        let result = try await client.call("board", ["city": "Test", "period": "week"], as: Board.self)
        precondition(!result.rows.contains { $0.mine })
        _ = try await client.call("logout", as: Empty.self)
        let again = try await first.call("login", credential, as: Account.self)
        precondition(owner.id == again.id && owner.token != again.token)
        let next = try League(address: url, account: again)
        _ = try await next.call("delete", as: Empty.self)
        do {
            _ = try await next.call("board", as: Board.self)
            preconditionFailure("Deleted account should have no access")
        } catch is ServiceError {}
        print("PASS Swift API integration and deletion")
    }
}
