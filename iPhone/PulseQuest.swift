import AVKit
import SwiftUI

@main struct PulseQuest: App {
    @StateObject var profile = ProfileStore()
    @StateObject var health = ActivityStore()
    @StateObject var watch = WatchLink()
    @Environment(\.scenePhase) var phase
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .tint(.pulse)
                .environmentObject(profile).environmentObject(health).environmentObject(watch)
                .task { await health.refresh() }
                .onChange(of: phase) { _, state in
                    if state == .active { Task { await health.refresh() } }
                    if state == .background { profile.save() }
                }
        }
    }
}
extension Color {
    static let pulse = Color(red: 0.29, green: 0.95, blue: 0.74)
    static let night = Color(red: 0.044, green: 0.05, blue: 0.091)
    static let panel = Color(red: 0.091, green: 0.106, blue: 0.17)
    static let lilac = Color(red: 0.73, green: 0.63, blue: 1)
    static let mist = Color(red: 0.68, green: 0.71, blue: 0.81)
}
extension View {
    func card(_ padding: CGFloat = 17) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.panel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(.white.opacity(0.07)))
    }
    func pageTitle(_ title: String) -> some View {
        self.navigationTitle(title)
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
    }
    func field() -> some View {
        self.textFieldStyle(.plain).padding(14).background(Color.night, in: RoundedRectangle(cornerRadius: 12))
    }
}
struct ActionStyle: ButtonStyle {
    var dark = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 51)
            .background(dark ? Color.white.opacity(0.12) : .pulse, in: RoundedRectangle(cornerRadius: 15))
            .foregroundStyle(dark ? Color.white : Color.night).scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}
struct Page<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) { content() }.padding(.horizontal, 18).padding(
                .vertical, 16
            ).frame(maxWidth: 640)
        }.frame(maxWidth: .infinity).background(Color.night.ignoresSafeArea())
    }
}
struct SectionLabel: View {
    var name: String
    var detail: String = ""
    init(_ name: String, _ detail: String = "") {
        self.name = name
        self.detail = detail
    }
    var body: some View {
        HStack {
            Text(name).font(.title3.bold())
            Spacer()
            Text(detail).font(.caption.weight(.semibold)).foregroundStyle(Color.mist)
        }
    }
}
struct Athlete: View {
    var move: Move
    var look: Look
    var studio = false
    var paused = false
    var pose: Rig? = nil
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: paused)) {
            time in
            let phase = paused ? move.tempo / 2 : time.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                ctx.withCGContext { cg in
                    if studio { Art.studio(cg, size) }
                    let leap =
                        pose == nil && move.flags.contains("j")
                        ? max(0, -0.29 * cos(phase * 2 * Double.pi / move.tempo)) : 0
                    Art.athlete(cg, size, pose ?? move.rig(at: phase), look, jump: leap)
                }
            }
        }.accessibilityLabel(move.name)
    }
}
struct RootView: View {
    @EnvironmentObject var store: ProfileStore
    @State var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { HomeView(tab: $tab) }.tabItem { Label("Today", systemImage: "house.fill") }.tag(0)
            NavigationStack { PlanView() }.tabItem { Label("Train", systemImage: "figure.run") }.tag(1)
            NavigationStack { HistoryView() }.tabItem { Label("Journal", systemImage: "book.fill") }.tag(2)
            NavigationStack { Rankings() }.tabItem { Label("League", systemImage: "trophy.fill") }.tag(3)
        }.id(store.login?.account.id ?? "guest").alert(
            "PulseQuest",
            isPresented: Binding(get: { !store.note.isEmpty }, set: { if !$0 { store.note = "" } })
        ) {
            Button("OK") { store.note = "" }
        } message: {
            Text(store.note)
        }
    }
}
struct HomeView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var health: ActivityStore
    @EnvironmentObject var watch: WatchLink
    @Binding var tab: Int
    @State private var meal = false
    @State private var settings = false
    var player: Player { store.player }
    var body: some View {
        Page {
            HStack(spacing: 4) {
                Image(systemName: "bolt.fill").foregroundStyle(Color.pulse).font(.title2)
                (Text("Pulse").foregroundColor(.white) + Text("Quest").foregroundColor(.pulse)).font(
                    .system(size: 25, weight: .heavy, design: .rounded))
                Spacer()
                NavigationLink {
                    HealthView()
                } label: {
                    Image(systemName: "applewatch").font(.title2).frame(width: 38, height: 42)
                }
                Button {
                    settings = true
                } label: {
                    Image(systemName: "person.crop.circle").font(.title).foregroundStyle(.white)
                }.accessibilityLabel("Profile")
            }
            hero
            Button {
                tab = 1
            } label: {
                Label("Build a workout", systemImage: "play.fill")
            }.buttonStyle(ActionStyle())
            HStack {
                SectionLabel("Today’s activity")
                NavigationLink {
                    HealthView()
                } label: {
                    Image(systemName: "chevron.right")
                }
            }
            HStack(spacing: 16) {
                ZStack {
                    Circle().stroke(Color.pulse.opacity(0.13), lineWidth: 9)
                    Circle().trim(from: 0, to: min(1, Double(health.steps ?? 0) / Double(player.stepGoal)))
                        .stroke(Color.pulse, style: StrokeStyle(lineWidth: 9, lineCap: .round)).rotationEffect(
                            .degrees(-90))
                    VStack(spacing: 1) {
                        Image(systemName: "shoeprints.fill").foregroundStyle(Color.pulse)
                        Text(health.steps?.formatted() ?? "—").font(.title3.bold().monospacedDigit())
                            .minimumScaleFactor(0.6)
                        Text("steps").font(.caption).foregroundStyle(Color.mist)
                    }
                }.frame(width: 111, height: 111)
                VStack(spacing: 13) {
                    unit("flame.fill", .orange, health.energy, "kcal")
                    unit("timer", .lilac, health.minutes, "active min")
                    unit("heart.fill", .pink, health.bpm, "bpm latest")
                }.frame(maxWidth: .infinity)
            }.card()
            if !health.enabled {
                Button {
                    Task { await health.connect() }
                } label: {
                    Label("Connect Apple Health", systemImage: "heart.text.square.fill")
                }.buttonStyle(ActionStyle(dark: true))
            } else {
                Text(health.status).font(.caption).foregroundStyle(Color.mist)
            }
            SectionLabel("Daily quests", "Personal progress")
            VStack(spacing: 14) {
                quest(
                    "Walk \(player.stepGoal.formatted()) steps", "shoeprints.fill", .pulse,
                    (health.steps ?? 0) >= player.stepGoal)
                Divider()
                quest(
                    "Finish a guided session", "figure.yoga", .lilac,
                    player.log.contains { Calendar.current.isDateInToday($0.when) && $0.completed })
                Divider()
                Button {
                    meal = true
                } label: {
                    quest(
                        "Log a meal", "fork.knife", .orange,
                        player.meals.contains { Calendar.current.isDateInToday($0.when) })
                }.buttonStyle(.plain)
            }.card()
            Button {
                meal = true
            } label: {
                Label("Log meal", systemImage: "plus")
            }.buttonStyle(ActionStyle(dark: true))
        }.refreshable { await health.refresh() }.sheet(isPresented: $settings) {
            NavigationStack { SettingsView() }
        }.sheet(isPresented: $meal) { NavigationStack { MealEditor() } }
    }
    var hero: some View {
        ZStack(alignment: .leading) {
            GeometryReader { proxy in
                Image("Skyline").resizable().scaledToFill().frame(
                    width: proxy.size.width, height: proxy.size.height, alignment: .center
                ).clipped()
                LinearGradient(
                    colors: [.black.opacity(0.9), .black.opacity(0.38), .clear], startPoint: .leading,
                    endPoint: .trailing)
                Athlete(move: Move.byID["march"]!, look: player.look).frame(
                    width: proxy.size.width * 0.57, height: proxy.size.height * 0.89
                ).position(x: proxy.size.width * 0.76, y: proxy.size.height * 0.495)
            }
            VStack(alignment: .leading, spacing: 10) {
                Label("LEVEL \(player.xp/100+1)", systemImage: "star.fill").font(.caption.bold().monospaced())
                    .foregroundStyle(.yellow)
                Text(player.name).font(.system(size: 30, weight: .heavy, design: .rounded)).lineLimit(2)
                    .minimumScaleFactor(0.6)
                Text("\(player.xp%100) / 100 XP").font(.caption.bold())
                ProgressView(value: Double(player.xp % 100) / 100).tint(.pulse)
                Label("\(player.streak) day streak", systemImage: "flame.fill").font(.caption.bold())
                    .foregroundStyle(.orange)
            }.frame(maxWidth: 155, alignment: .leading).padding(.leading, 18)
        }.frame(height: 211).clipShape(RoundedRectangle(cornerRadius: 24))
    }
    func quest(_ label: String, _ icon: String, _ color: Color, _ done: Bool) -> some View {
        HStack {
            Image(systemName: icon).foregroundStyle(color).frame(width: 28)
            Text(label).font(.subheadline.weight(.medium))
            Spacer()
            Image(systemName: done ? "checkmark.circle.fill" : "circle").foregroundStyle(
                done ? Color.pulse : Color.mist)
        }
    }
    func unit(_ icon: String, _ color: Color, _ value: Int?, _ unit: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(color).frame(width: 21)
            Text(value?.formatted() ?? "—").font(.headline.monospacedDigit())
            Text(unit).font(.caption).foregroundStyle(Color.mist).lineLimit(1)
            Spacer()
        }.minimumScaleFactor(0.72)
    }
}
struct HealthView: View {
    @EnvironmentObject var health: ActivityStore
    @EnvironmentObject var watch: WatchLink
    var body: some View {
        Page {
            Label(watch.label, systemImage: "applewatch").font(.title2.bold())
            Text(
                "Wear your paired Apple Watch and open PulseQuest on it. Standalone workouts save to Health. Enable Watch tracking when you start a guided session."
            ).foregroundStyle(Color.mist)
            if watch.measuring, let latest = watch.lastSample, latest.timeIntervalSinceNow > -15 {
                Text(
                    "Live · \(watch.pulse.map(String.init) ?? "—") bpm · \(watch.calories.map(String.init) ?? "—") kcal"
                ).foregroundStyle(Color.pulse)
            }
            Button {
                Task { await health.connect() }
            } label: {
                Label("Connect Apple Health", systemImage: "heart.fill")
            }.buttonStyle(ActionStyle())
            Button {
                Task { await health.phoneSteps() }
            } label: {
                Label("Use iPhone steps only", systemImage: "iphone")
            }.buttonStyle(ActionStyle(dark: true))
            Text(health.status).font(.footnote).foregroundStyle(Color.mist)
            VStack(spacing: 15) {
                LabeledContent("Steps · " + health.source, value: health.steps?.formatted() ?? "—")
                LabeledContent("Walk + run", value: health.km.map { String(format: "%.2f km", $0) } ?? "—")
                LabeledContent("Cycling", value: health.bike.map { String(format: "%.2f km", $0) } ?? "—")
                LabeledContent("Flights climbed", value: health.flights?.formatted() ?? "—")
                LabeledContent("Active energy", value: health.energy.map { "\($0) kcal" } ?? "—")
                LabeledContent("Exercise", value: health.minutes.map { "\($0) min" } ?? "—")
                LabeledContent("Latest heart rate today", value: health.bpm.map { "\($0) bpm" } ?? "—")
            }.card()
            Text(
                "A dash means no readable sample. Health totals are for this device’s owner and never determine league points."
            ).font(.caption).foregroundStyle(Color.mist)
            SectionLabel("Health workouts", "Last 30 days")
            if health.workouts.isEmpty { Text("No workouts available yet.").foregroundStyle(Color.mist) }
            ForEach(health.workouts) { w in
                VStack(alignment: .leading, spacing: 6) {
                    LabeledContent(w.title, value: "\(w.minutes) min").font(.headline)
                    Text(w.source + " · " + w.date.formatted(date: .abbreviated, time: .shortened)).font(
                        .caption
                    ).foregroundStyle(Color.mist)
                }.card()
            }
        }.pageTitle("Activity & devices").task { await health.refresh() }.refreshable { await health.refresh() }
    }
}
