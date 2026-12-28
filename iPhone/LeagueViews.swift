import SwiftUI

struct LeagueAccount: View {
    @EnvironmentObject var store: ProfileStore
    @State private var new = true
    @State private var address = ""
    @State private var password = ""
    @State private var handle = ""
    @State private var city = ""
    @State private var area = ""
    @State private var gender = "Private"
    @State private var busy = false
    @State private var note = ""
    @State private var remove = false
    var body: some View {
        Page {
            if let login = store.login {
                Text("@" + login.account.handle).font(.largeTitle.bold())
                Text(login.account.area + ", " + login.account.city).foregroundStyle(Color.mist)
                Text(login.address).font(.footnote.monospaced())
                Text(
                    "Your profile, journal and recordings are stored on this device. The server keeps membership, analysis summaries and approved points. Signing out keeps your private journal for the next login on this phone."
                ).card()
                Button("Sign out") { signOut(false) }.buttonStyle(ActionStyle(dark: true))
                Button("Delete league account and local journal", role: .destructive) { remove = true }
            } else {
                Text("Join your league").font(.title.bold())
                Picker("Account", selection: $new) {
                    Text("Create account").tag(true)
                    Text("Sign in").tag(false)
                }.pickerStyle(.segmented)
                Text(
                    "Use only a trusted operator’s HTTPS address. A league account opens a separate journal on this phone."
                ).font(.footnote).foregroundStyle(Color.mist)
                VStack(spacing: 12) {
                    TextField("https://your-league.example", text: $address).field()
                    TextField("Handle", text: $handle).field()
                    SecureField("Password · 10+ characters", text: $password).field()
                    if new {
                        TextField("City", text: $city).field()
                        TextField("Area or district", text: $area).field()
                        Picker("Gender group", selection: $gender) {
                            ForEach(["Private", "Female", "Male", "Nonbinary"], id: \.self) { Text($0) }
                        }.pickerStyle(.menu)
                    }
                }.autocorrectionDisabled()
                    #if os(iOS)
                        .textInputAutocapitalization(.never)
                    #endif
                if new {
                    Text(
                        "If you earn ranked points, other members can see your handle, city, area, chosen gender group and score. Private keeps your gender out of group filters. Your Health data stays on your phone."
                    ).font(.footnote).foregroundStyle(Color.mist)
                }
                Button(new ? "Create account" : "Sign in") {
                    busy = true
                    note = ""
                    Task {
                        defer { busy = false }
                        do {
                            try await store.signIn(
                                address: address,
                                credentials: [
                                    "handle": handle, "password": password, "city": city, "area": area,
                                    "gender": gender,
                                ], new: new)
                            password = ""
                        } catch { note = error.localizedDescription }
                    }
                }.buttonStyle(ActionStyle()).disabled(busy)
            }
            if busy { ProgressView() }
            if !note.isEmpty { Text(note).foregroundStyle(.orange) }
        }.pageTitle("League account")
            .confirmationDialog(
                "Permanently delete this account, points, private journal and recordings on this phone?",
                isPresented: $remove, titleVisibility: .visible
            ) {
                Button("Delete permanently", role: .destructive) { signOut(true) }
            }
    }
    func signOut(_ delete: Bool) {
        busy = true
        Task {
            defer { busy = false }
            do { try await store.signOut(delete: delete) } catch { note = error.localizedDescription }
        }
    }
}
struct Rankings: View {
    @EnvironmentObject var store: ProfileStore
    @State private var scope = "City"
    @State private var gender = "All"
    @State private var period = "week"
    @State private var rows = [Row]()
    @State private var error = ""
    @State private var loading = false
    var body: some View {
        Page {
            Text("Leaderboard").font(.largeTitle.bold())
            if let login = store.login {
                SectionLabel(login.account.city, login.account.area)
                Picker("Region", selection: $scope) {
                    ForEach(["Area", "City", "Global"], id: \.self) { Text($0) }
                }.pickerStyle(.segmented)
                HStack {
                    Picker("Group", selection: $gender) {
                        ForEach(["All", "Female", "Male", "Nonbinary"], id: \.self) { Text($0) }
                    }.labelsHidden().pickerStyle(.menu)
                    Spacer()
                    Picker("Time", selection: $period) {
                        Text("Today").tag("day")
                        Text("This week").tag("week")
                        Text("All time").tag("all")
                    }.labelsHidden().pickerStyle(.menu)
                }
                if loading { ProgressView() }
                if !error.isEmpty {
                    Text(error).foregroundStyle(.orange)
                } else if rows.isEmpty && !loading {
                    Text("No approved sessions for these filters.").foregroundStyle(Color.mist).card()
                }
                ForEach(rows) { row in
                    HStack {
                        let rank = 1 + (rows.firstIndex { $0.points == row.points } ?? 0)
                        Text("#\(rank)").bold().foregroundStyle(rank <= 3 ? Color.yellow : Color.mist).frame(
                            width: 42)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(row.handle + (row.mine ? " · You" : "")).font(.headline)
                            Text(row.area + " · " + row.city).font(.caption).foregroundStyle(Color.mist)
                        }
                        Spacer()
                        VStack(alignment: .trailing) {
                            Text("\(row.points) pts").bold().foregroundStyle(Color.pulse)
                            Text("\(row.seconds/60) min").font(.caption).foregroundStyle(Color.mist)
                        }
                    }.card(14)
                }
            } else {
                Image(systemName: "trophy.fill").font(.system(size: 52)).foregroundStyle(.yellow).frame(
                    maxWidth: .infinity
                ).padding()
                Text("Join a shared server to compare approved workouts by city, area or gender group.").font(
                    .headline)
            }
            NavigationLink {
                LeagueAccount()
            } label: {
                Label(
                    store.login == nil ? "Connect to league" : "Account settings",
                    systemImage: "person.crop.circle")
            }.buttonStyle(ActionStyle(dark: store.login != nil))
            VStack(alignment: .leading, spacing: 12) {
                Label("How ranking works", systemImage: "checkmark.shield.fill").font(.headline)
                    .foregroundStyle(Color.pulse)
                Text(
                    "Start a recorded session with form review enabled. Show the code to a league referee in the first minute. They check your membership and witness the session. Finish without pauses and ask them to approve within three minutes."
                )
                Text(
                    "Each session earns 5 points per five complete minutes of eligible movement, up to 60 per day. The leaderboard also shows approved minutes. Unclear footage, meals, steps and personal XP never earn ranked points."
                )
            }.font(.subheadline).card()
        }.task(id: scope + gender + period + (store.login?.account.id ?? "")) { await reload() }.refreshable {
            await reload()
        }
    }
    func reload() async {
        guard let api = store.api, let user = store.login?.account else { return }
        loading = true
        error = ""
        rows = []
        let params = [
            "city": scope == "Global" ? "" : user.city, "area": scope == "Area" ? user.area : "",
            "gender": gender == "All" ? "" : gender, "period": period,
        ]
        do {
            let result = try await api.call("board", params, as: Board.self)
            if !Task.isCancelled { rows = result.rows }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        if !Task.isCancelled { loading = false }
    }
}
