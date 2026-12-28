import Combine
import Foundation
import Security

struct Account: Codable {
    var id: String, handle: String, city: String, area: String, gender: String, token: String
}
struct Row: Codable, Identifiable {
    var handle: String, city: String, area: String, gender: String
    var points: Int, seconds: Int
    var mine: Bool
    var id: String { handle }
}
struct Verification: Codable {
    var state: String
    var points: Int
    var seconds: Int
}
struct Board: Codable { var rows: [Row] }
struct SessionTicket: Codable { var code: String }
struct MovementResult: Codable {
    var name: String, status: String, cue: String
    var reps: Int, coverage: Int, seconds: Int
}
struct Report: Codable {
    var items: [MovementResult]
    var code: String
}
struct Feedback: Codable {
    var cue: String, state: String
    var reps: Int
    var pose: Rig?
}
struct Empty: Codable {}
enum ServiceError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}
// A league is an explicit trust choice. Avoid forwarding images or tokens to a redirect.
private final class DirectConnection: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
struct League {
    private static let connection: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        return URLSession(configuration: configuration, delegate: DirectConnection(), delegateQueue: nil)
    }()
    let url: URL
    let account: Account?
    init(address: String, account: Account?) throws {
        guard let url = URL(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
            let host = url.host, url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
            url.scheme == "https" || (url.scheme == "http" && ["localhost", "127.0.0.1"].contains(host))
        else {
            throw ServiceError.message("Enter the league HTTPS address. Only the simulator can use localhost.")
        }
        self.url = url
        self.account = account
    }
    func call<T: Decodable>(_ endpoint: String, _ values: [String: Any] = [:], as: T.Type) async throws -> T {
        var req = URLRequest(url: url.appendingPathComponent(endpoint))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = account?.token { req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        req.httpBody = try JSONSerialization.data(withJSONObject: values)
        req.timeoutInterval = endpoint == "frame" ? 6 : 15
        let (data, response) = try await Self.connection.data(for: req)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            let reply = try? JSONDecoder().decode([String: String].self, from: data)
            throw ServiceError.message(reply?["error"] ?? "The league server could not complete the request.")
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
}
struct Login: Codable {
    var address: String
    var account: Account
}
enum SecureStore {
    static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "PulseQuest.League",
        kSecAttrAccount as String: "active",
    ]
    static func load() -> Login? {
        var q = query
        q[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let data = result as? Data
        else { return nil }
        return try? JSONDecoder().decode(Login.self, from: data)
    }
    static func store(_ login: Login?) throws {
        SecItemDelete(query as CFDictionary)
        if let login {
            var q = query
            q[kSecValueData as String] = try JSONEncoder().encode(login)
            q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            guard SecItemAdd(q as CFDictionary, nil) == errSecSuccess else {
                throw ServiceError.message("Unable to save sign-in securely.")
            }
        }
    }
}
struct Training: Codable, Identifiable {
    var id: UUID
    var when: Date
    var title: String
    var active: Int
    var completed: Bool
    var moves: [String]
    var movie: String?
    var report: Report?
    var message: String
    var cueCount: Int { report?.items.filter { $0.status == "Matched" }.count ?? 0 }
}
struct Meal: Codable, Identifiable {
    var id = UUID()
    var when = Date()
    var kind: String
    var name: String
    var kcal: Int?
}
struct Player: Codable {
    var name = "Player"
    var prefs = Preferences()
    var look = Look()
    var log = [Training]()
    var meals = [Meal]()
    var stepGoal = 8000
    var xp: Int {
        let grouped = Dictionary(grouping: log, by: { Calendar.current.startOfDay(for: $0.when) })
        let daily = grouped.values.reduce(0) { sum, items in
            sum + min(30, items.reduce(0) { $0 + $1.active } / 60)
        }
        let food = Dictionary(grouping: meals, by: { Calendar.current.startOfDay(for: $0.when) })
        return daily + food.values.reduce(0) { $0 + min(3, Set($1.map(\.kind)).count) * 2 }
    }
    var streak: Int {
        let days = Set(log.compactMap { $0.active >= 60 ? Calendar.current.startOfDay(for: $0.when) : nil })
        var d = Calendar.current.startOfDay(for: Date())
        var n = 0
        if !days.contains(d) { d = Calendar.current.date(byAdding: .day, value: -1, to: d)! }
        while days.contains(d) {
            n += 1
            d = Calendar.current.date(byAdding: .day, value: -1, to: d)!
        }
        return n
    }
}
@MainActor final class ProfileStore: ObservableObject {
    @Published private(set) var login: Login?
    @Published var player = Player()
    @Published var note = ""
    var api: League? {
        guard let login else { return nil }
        return try? League(address: login.address, account: login.account)
    }
    var directory: URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return root.appendingPathComponent("PulseQuest", isDirectory: true).appendingPathComponent(
            login?.account.id ?? "local", isDirectory: true)
    }
    var file: URL { directory.appendingPathComponent("journal.json") }
    init() {
        login = SecureStore.load()
        load()
    }
    func load() {
        do {
            var dir = directory
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            var resource = URLResourceValues()
            resource.isExcludedFromBackup = true
            try dir.setResourceValues(resource)
            player =
                FileManager.default.fileExists(atPath: file.path)
                ? try JSONDecoder().decode(Player.self, from: Data(contentsOf: file)) : Player()
            if let account = login?.account {
                player.name = account.handle
                if !FileManager.default.fileExists(atPath: file.path), let uuid = UUID(uuidString: account.id) {
                    let seed = uuid.uuid
                    player.look.hair = Int(seed.0) % 3
                    player.look.outfit = Int(seed.1) % Look.kits.count
                    save()
                }
            }
        } catch {
            player = Player()
            note = "Unable to open the local journal. " + error.localizedDescription
        }
    }
    func save() {
        do {
            #if os(iOS)
                try JSONEncoder().encode(player).write(to: file, options: [.atomic, .completeFileProtection])
            #else
                try JSONEncoder().encode(player).write(to: file, options: .atomic)
            #endif
        } catch { note = "Could not save records. " + error.localizedDescription }
    }
    func signIn(address: String, credentials: [String: String], new: Bool) async throws {
        let client = try League(address: address, account: nil)
        let user = try await client.call(new ? "signup" : "login", credentials, as: Account.self)
        guard UUID(uuidString: user.id) != nil else {
            throw ServiceError.message("Invalid player ID from server.")
        }
        let item = Login(address: client.url.absoluteString, account: user)
        try SecureStore.store(item)
        login = item
        load()
    }
    func signOut(delete: Bool) async throws {
        if let api {
            if delete {
                _ = try await api.call("delete", as: Empty.self)
                try FileManager.default.removeItem(at: directory)
            } else {
                _ = try? await api.call("logout", as: Empty.self)
            }
        }
        try SecureStore.store(nil)
        login = nil
        load()
    }
    func deleteMovie(_ item: Training) {
        guard let movie = item.movie, let i = player.log.firstIndex(where: { $0.id == item.id }) else { return }
        do {
            try FileManager.default.removeItem(at: directory.appendingPathComponent(movie))
            player.log[i].movie = nil
            save()
        } catch { note = error.localizedDescription }
    }
}
