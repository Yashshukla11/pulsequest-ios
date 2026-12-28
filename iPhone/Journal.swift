import AVKit
import SwiftUI

struct HistoryView: View {
    @EnvironmentObject var store: ProfileStore
    @State private var meal = false
    var body: some View {
        Page {
            HStack {
                Text("Journal").font(.largeTitle.bold())
                Spacer()
                Button {
                    meal = true
                } label: {
                    Label("Meal", systemImage: "plus")
                }
            }
            NavigationLink {
                HealthView()
            } label: {
                Label("Apple Health workouts", systemImage: "applewatch")
            }.buttonStyle(ActionStyle(dark: true))
            SectionLabel("Guided sessions", "\(store.player.log.count) saved")
            if store.player.log.isEmpty {
                Text("Your first saved session will appear here.").foregroundStyle(Color.mist).card()
            }
            ForEach(store.player.log) { item in
                NavigationLink {
                    WorkoutReview(item: item)
                } label: {
                    VStack(alignment: .leading, spacing: 9) {
                        HStack {
                            Text(item.title).font(.headline)
                            Spacer()
                            Text(formatClock(item.active)).monospacedDigit().foregroundStyle(Color.pulse)
                        }
                        Text(item.when.formatted(date: .abbreviated, time: .shortened)).font(.subheadline)
                            .foregroundStyle(Color.mist)
                        HStack {
                            if item.movie != nil { Image(systemName: "video.fill") }
                            Text(item.completed ? "Complete" : "Partial")
                            if item.report != nil { Text("· \(item.cueCount) matched") }
                            Spacer()
                            Image(systemName: "chevron.right")
                        }.font(.caption.bold()).foregroundStyle(Color.lilac)
                    }.card()
                }.buttonStyle(.plain)
            }
            SectionLabel("Meals")
            if store.player.meals.isEmpty { Text("No meals logged yet.").foregroundStyle(Color.mist) }
            ForEach(store.player.meals) { entry in
                HStack {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(entry.name).font(.headline)
                        Text(entry.kind + " · " + entry.when.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption).foregroundStyle(Color.mist)
                    }
                    Spacer()
                    if let cal = entry.kcal { Text("\(cal) kcal").font(.caption) }
                    Button {
                        store.player.meals.removeAll { $0.id == entry.id }
                        store.save()
                    } label: {
                        Image(systemName: "trash").foregroundStyle(Color.mist)
                    }.accessibilityLabel("Remove meal")
                }.card()
            }
        }.sheet(isPresented: $meal) { NavigationStack { MealEditor() } }
    }
}
struct WorkoutReview: View {
    let item: Training
    @EnvironmentObject var store: ProfileStore
    @State private var deleting = false
    @State private var player: AVPlayer?
    @State private var demo: Move?
    @State private var verification: Verification?
    @State private var statusMessage = ""
    @State private var checking = false
    func checkStatus() async {
        guard let report = item.report, let server = store.api, !checking else { return }
        checking = true
        defer { checking = false }
        do {
            verification = try await server.call("status", ["code": report.code], as: Verification.self)
            statusMessage = ""
        } catch { statusMessage = error.localizedDescription }
    }
    var saved: Training { store.player.log.first(where: { $0.id == item.id }) ?? item }
    var body: some View {
        Page {
            Text(item.completed ? "Session complete" : "Session saved").font(.largeTitle.bold())
            HStack {
                metric("Active time", formatClock(item.active))
                Spacer()
                metric("Moves", "\(item.moves.count)")
                if item.report != nil {
                    Spacer()
                    metric("Matched", "\(item.cueCount)/\(item.moves.count)")
                }
            }.card()
            if !item.message.isEmpty { Text(item.message).font(.subheadline).foregroundStyle(.orange) }
            if saved.movie != nil {
                SectionLabel("Recording", "On this iPhone")
                VideoPlayer(player: player).frame(height: 320).clipShape(RoundedRectangle(cornerRadius: 18))
                Button("Delete video", role: .destructive) { deleting = true }
            }
            if let report = item.report {
                if store.api != nil {
                    VStack(alignment: .leading, spacing: 9) {
                        SectionLabel("League", report.code)
                        if let result = verification {
                            Text(result.state).font(.headline).foregroundStyle(Color.pulse)
                            if result.points > 0 {
                                Text("\(result.points) pts · \(formatClock(result.seconds)) eligible time")
                            }
                        }
                        if !statusMessage.isEmpty {
                            Text(statusMessage).font(.footnote).foregroundStyle(.orange)
                        }
                        Button("Check approval") { Task { await checkStatus() } }.disabled(checking)
                    }.card().task { await checkStatus() }
                }
                SectionLabel("Movement review")
                Text(
                    "Frame comparisons are estimates from a front-facing camera. A match means the sampled positions resembled the demo. It cannot confirm safe technique or identity."
                ).font(.footnote).foregroundStyle(Color.mist)
                ForEach(report.items.prefix(item.moves.count).indices, id: \.self) { idx in
                    let r = report.items[idx]
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(r.name).bold()
                            Spacer()
                            Text(r.status).font(.caption.bold()).foregroundStyle(
                                r.status == "Matched" ? Color.pulse : Color.orange)
                        }
                        Text(
                            "\(r.coverage)% of samples visible"
                                + (r.reps > 0 ? " · \(r.reps) detected reps" : "")
                        ).font(.caption).foregroundStyle(Color.mist)
                        Text(r.cue).font(.subheadline)
                        if idx < item.moves.count, let m = Move.byID[item.moves[idx]] {
                            Button("Replay guide") { demo = m }
                        }
                    }.card()
                }
            } else {
                Text("No server assessment saved. You can still replay the exercises below.").foregroundStyle(
                    Color.mist)
                ForEach(item.moves.indices, id: \.self) { i in
                    if let m = Move.byID[item.moves[i]] {
                        Button {
                            demo = m
                        } label: {
                            Label(m.name, systemImage: "play.circle")
                        }.card()
                    }
                }
            }
        }.pageTitle(item.title).onAppear {
            if let path = saved.movie { player = AVPlayer(url: store.directory.appendingPathComponent(path)) }
        }
        .onDisappear { player?.pause() }.sheet(item: $demo) { MovePreview(move: $0) }
        .confirmationDialog("Delete the local video?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete video", role: .destructive) {
                player?.pause()
                player = nil
                store.deleteMovie(item)
            }
        }
    }
    func metric(_ key: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(key).font(.caption).foregroundStyle(Color.mist)
            Text(value).font(.title2.bold().monospacedDigit())
        }
    }
}

struct MealEditor: View {
    @EnvironmentObject var store: ProfileStore
    @Environment(\.dismiss) var dismiss
    @State private var kind = "Breakfast"
    @State private var name = ""
    @State private var calories = ""
    var body: some View {
        Page {
            Picker("Meal", selection: $kind) {
                ForEach(["Breakfast", "Lunch", "Dinner", "Snack"], id: \.self) { Text($0) }
            }.pickerStyle(.segmented)
            TextField("What did you eat?", text: $name).field()
            TextField("Calories, optional", text: $calories).field()
            Text(
                "Each distinct meal type earns 2 personal XP, up to 6 per day. Calories and meals never affect league points."
            ).foregroundStyle(Color.mist).font(.footnote)
            Button("Save meal") {
                store.player.meals.insert(Meal(kind: kind, name: name, kcal: Int(calories)), at: 0)
                store.save()
                dismiss()
            }.buttonStyle(ActionStyle()).disabled(
                name.trimmingCharacters(in: .whitespaces).isEmpty
                    || (!calories.isEmpty && !(0...20000).contains(Int(calories) ?? -1)))
        }.pageTitle("Log meal").toolbar { Button("Cancel") { dismiss() } }
    }
}
struct SettingsView: View {
    @EnvironmentObject var store: ProfileStore
    @Environment(\.dismiss) var dismiss
    var body: some View {
        Page {
            Athlete(move: Move.byID["march"]!, look: store.player.look, studio: true).frame(height: 206)
                .clipShape(RoundedRectangle(cornerRadius: 20))
            if store.login == nil { TextField("Player name", text: $store.player.name).field() }
            SectionLabel("Your avatar", "\(store.player.xp) XP")
            choices("Outfit", Look.kits, $store.player.look.outfit)
            choices("Skin", Look.shades, $store.player.look.skin)
            Picker("Hair", selection: $store.player.look.hair) {
                Text("Crop").tag(0)
                Text("Bun").tag(1)
                Text("Auburn").tag(2)
            }.pickerStyle(.segmented)
            Stepper(
                "Step goal · \(store.player.stepGoal)", value: $store.player.stepGoal, in: 1000...40000,
                step: 500
            ).card()
            Text(
                "Each active minute in a guided workout earns 1 XP, up to 30 per day. Every 100 XP adds a level. Streaks count days with at least one active minute in a session."
            ).foregroundStyle(Color.mist).font(.footnote)
            NavigationLink {
                LeagueAccount()
            } label: {
                Label("League account", systemImage: "person.badge.shield.checkmark.fill")
            }.buttonStyle(ActionStyle(dark: true))
            NavigationLink {
                HealthView()
            } label: {
                Label("Health & Apple Watch", systemImage: "applewatch")
            }.buttonStyle(ActionStyle(dark: true))
        }.pageTitle("Profile").toolbar { Button("Done") { dismiss() } }.onDisappear {
            if store.player.name.trimmingCharacters(in: .whitespaces).isEmpty { store.player.name = "Player" }
            store.save()
        }
    }
    func choices(_ label: String, _ values: [Int], _ choice: Binding<Int>) -> some View {
        HStack {
            Text(label)
            Spacer()
            ForEach(values.indices, id: \.self) { i in
                Button {
                    choice.wrappedValue = i
                } label: {
                    Circle().fill(Color(cgColor: Art.color(values[i]))).frame(width: 31, height: 31).overlay {
                        if i == choice.wrappedValue {
                            Image(systemName: "checkmark").foregroundStyle(.white).shadow(radius: 2)
                        }
                    }
                }.accessibilityLabel("\(label) \(i+1)")
            }
        }
    }
}
