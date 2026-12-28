import AVFoundation
import AVKit
import SwiftUI

#if os(iOS)
    import UIKit

    final class ClipLayer: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        let queue = AVQueuePlayer()
        var loop: AVPlayerLooper?
        var file: String?
        func play(_ id: String, _ paused: Bool) {
            guard let url = Bundle.main.url(forResource: id, withExtension: "mp4") else { return }
            if file != id {
                loop?.disableLooping()
                queue.removeAllItems()
                loop = AVPlayerLooper(player: queue, templateItem: AVPlayerItem(url: url))
                let display = layer as! AVPlayerLayer
                display.player = queue
                display.videoGravity = .resizeAspectFill
                file = id
            }
            if paused { queue.pause() } else if queue.rate == 0 { queue.play() }
        }
    }
    struct MovieClip: UIViewRepresentable {
        let id: String
        var paused: Bool
        func makeUIView(context: Context) -> ClipLayer { ClipLayer() }
        func updateUIView(_ view: ClipLayer, context: Context) { view.play(id, paused) }
        static func dismantleUIView(_ view: ClipLayer, coordinator: ()) {
            view.queue.pause()
            view.loop?.disableLooping()
            view.queue.removeAllItems()
        }
    }
    final class FeedView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    }
    struct LivePreview: UIViewRepresentable {
        let session: AVCaptureSession
        func makeUIView(context: Context) -> FeedView {
            let v = FeedView()
            let layer = v.layer as! AVCaptureVideoPreviewLayer
            layer.session = session
            layer.videoGravity = .resizeAspect
            return v
        }
        func updateUIView(_ v: FeedView, context: Context) {}
    }
#endif

struct Demo: View {
    let move: Move
    var paused = false
    var body: some View {
        Group {
            #if os(iOS)
                if Bundle.main.url(forResource: move.id, withExtension: "mp4") != nil {
                    MovieClip(id: move.id, paused: paused)
                } else {
                    Athlete(move: move, look: Look(), studio: true, paused: paused)
                }
            #else
                Athlete(move: move, look: Look(), studio: true, paused: paused)
            #endif
        }.aspectRatio(1, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 22))
    }
}
struct PlanView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var watch: WatchLink
    @EnvironmentObject var health: ActivityStore
    @State private var record = false
    @State private var analyze = false
    @State private var sync = false
    @State private var speech = true
    @State private var show = false
    @State private var selected: Move?
    var plan: Circuit { Circuit.make(store.player.prefs) }
    var body: some View {
        Page {
            Text("Build your session").font(.largeTitle.bold().width(.condensed))
            Text(
                "Choose your pace and the movements that suit you. Each exercise starts with a 10-second demo, followed by 30 seconds of work."
            ).font(.subheadline).foregroundStyle(Color.mist)
            options
            tracking
            let routine = plan
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionLabel("Your circuit", "\(routine.moves.count) moves")
                    Button {
                        store.player.prefs.seed = UInt64.random(in: 1...999999)
                    } label: {
                        Image(systemName: "shuffle").padding(6)
                    }.accessibilityLabel("New sequence")
                }
                Button {
                    store.save()
                    show = true
                } label: {
                    Label("Start \(store.player.prefs.minutes) min session", systemImage: "play.fill")
                }.buttonStyle(ActionStyle())
                ForEach(routine.moves.indices, id: \.self) { i in
                    let movement = routine.moves[i]
                    Button {
                        selected = movement
                    } label: {
                        HStack(spacing: 13) {
                            Text(String(format: "%02d", i + 1)).font(.subheadline.monospaced().bold())
                                .foregroundStyle(Color.mist)
                            Athlete(move: movement, look: Look(), studio: true, paused: true).frame(
                                width: 54, height: 54
                            ).clipShape(RoundedRectangle(cornerRadius: 11))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(movement.name).font(.headline)
                                Text(movement.label + " · 30 sec").font(.caption).foregroundStyle(Color.mist)
                            }
                            Spacer()
                            Image(systemName: "play.circle").font(.title3).foregroundStyle(Color.pulse)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if i != routine.moves.count - 1 { Divider() }
                }
            }.card()
            NavigationLink {
                LibraryView()
            } label: {
                Label("Explore all 42 exercises", systemImage: "square.grid.2x2.fill")
            }.buttonStyle(ActionStyle(dark: true))
        }.sheet(item: $selected) { movement in MovePreview(move: movement) }
            #if os(iOS)
                .fullScreenCover(isPresented: $show, onDismiss: clearConsent) { workout }
            #else
                .sheet(isPresented: $show, onDismiss: clearConsent) { workout }
            #endif
            .onDisappear { store.save() }
    }
    func clearConsent() {
        record = false
        analyze = false
    }
    var workout: some View {
        WorkoutView(
            engine: WorkoutEngine(
                plan: plan, goal: store.player.prefs.goal, recording: record,
                review: record && analyze && store.login != nil, sync: sync && watch.ready, voice: speech,
                profile: store, health: health, watch: watch))
    }
    var options: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Time available").font(.headline)
            Picker("Minutes", selection: $store.player.prefs.minutes) {
                ForEach([10, 20, 30], id: \.self) { Text("\($0) min").tag($0) }
            }.pickerStyle(.segmented)
            HStack {
                Text("Focus")
                Spacer()
                Picker("Focus", selection: $store.player.prefs.goal) {
                    ForEach(Goal.allCases) { goal in Label(goal.rawValue, systemImage: goal.symbol).tag(goal) }
                }.labelsHidden().pickerStyle(.menu)
            }
            HStack {
                Text("Experience")
                Spacer()
                Picker("Experience", selection: $store.player.prefs.level) {
                    ForEach(Experience.allCases) { e in Text(e.rawValue).tag(e) }
                }.labelsHidden().pickerStyle(.menu)
            }
            Divider()
            Toggle("Low impact only", isOn: $store.player.prefs.lowImpact)
            Toggle("Avoid deep knee bends", isOn: $store.player.prefs.avoidDeepBends)
            Toggle("Avoid overhead reaches", isOn: $store.player.prefs.avoidOverhead)
        }.font(.subheadline).card()
    }
    var tracking: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Session options").font(.headline)
            Toggle("Spoken exercise cues", isOn: $speech)
            Toggle("Track on Apple Watch", isOn: $sync).disabled(!watch.ready)
            Text(watch.label).font(.caption).foregroundStyle(Color.mist)
            Toggle("Record on this iPhone", isOn: $record)
            if record {
                Text(
                    "Saves silent front-camera video in your journal. Allow room for your whole body. Place the phone upright, facing you."
                ).font(.caption).foregroundStyle(Color.mist)
                Toggle("Send frames for form review", isOn: $analyze).disabled(store.login == nil)
                if let login = store.login {
                    Text(
                        "During work intervals, up to 2–3 images per second, including your face and surroundings, go to \(login.address). The included server processes them in memory and keeps interval summaries. Only enable this with a trusted operator."
                    ).font(.caption).foregroundStyle(Color.mist)
                } else {
                    NavigationLink("Connect a league for reviews", destination: LeagueAccount())
                }
            }
        }.font(.subheadline).card()
    }
}
struct LibraryView: View {
    @State private var term = ""
    var body: some View {
        List(Move.all.filter { term.isEmpty || $0.name.localizedCaseInsensitiveContains(term) }) { move in
            NavigationLink {
                MovePreview(move: move)
            } label: {
                Label(move.name, systemImage: move.goal.symbol)
            }
        }.searchable(text: $term).pageTitle("Exercise library")
    }
}
struct MovePreview: View {
    var move: Move
    @Environment(\.dismiss) var dismiss
    var body: some View {
        Page {
            SectionLabel(move.name, move.goal.rawValue)
            Demo(move: move)
            Text(move.label).font(.headline).foregroundStyle(Color.pulse)
            Text(move.hint).font(.title3)
            Button("Done") { dismiss() }.buttonStyle(ActionStyle())
        }.presentationDetents([.medium, .large])
    }
}
struct WorkoutView: View {
    @StateObject var engine: WorkoutEngine
    @EnvironmentObject var watch: WatchLink
    @Environment(\.dismiss) var dismiss
    @Environment(\.scenePhase) var phase
    @State private var endConfirm = false
    @State private var mirror = false
    var body: some View {
        ZStack {
            Color.night.ignoresSafeArea()
            switch engine.stage {
            case .prepare: ProgressView("Getting ready…")
            case .finishing: ProgressView("Saving your session…")
            case .failed:
                VStack(spacing: 22) {
                    Text(engine.error)
                    Button("Back to plan") { dismiss() }.buttonStyle(ActionStyle())
                }.padding()
            case .ended:
                if let item = engine.captured {
                    NavigationStack { WorkoutReview(item: item).toolbar { Button("Done") { dismiss() } } }
                }
            case .active, .paused: live
            }
        }
        .interactiveDismissDisabled()
        .task { if engine.stage == .prepare { await engine.prepare() } }
        .onChange(of: phase) { _, next in if next != .active { engine.pause() } }
        .confirmationDialog("Save this partial session?", isPresented: $endConfirm, titleVisibility: .visible) {
            Button("End & save", role: .destructive) { Task { await engine.stop(completed: false) } }
            Button("Keep training", role: .cancel) {}
        }
    }
    var live: some View {
        let slot = engine.slot
        let paused = engine.stage == .paused
        let movement = engine.move
        return VStack(spacing: 11) {
            HStack {
                Text("MOVE \(slot.index+1) / \(engine.circuit.moves.count)").font(.caption.bold().monospaced())
                Spacer()
                Text(formatClock(engine.circuit.seconds - engine.seconds) + " left").monospacedDigit().font(
                    .subheadline)
            }.foregroundStyle(Color.mist)
            ProgressView(value: Double(engine.seconds), total: Double(engine.circuit.seconds)).tint(.pulse)
            ScrollView {
                VStack(spacing: 12) {
                    ZStack(alignment: .bottomTrailing) {
                        if mirror && !slot.preview {
                            if let pose = engine.feedback?.pose, pose.j.count == 12,
                                pose.j.allSatisfy({ $0.length < 3 })
                            {
                                Athlete(
                                    move: movement, look: engine.profile.player.look, studio: true,
                                    paused: paused, pose: pose
                                ).aspectRatio(1, contentMode: .fit).clipShape(
                                    RoundedRectangle(cornerRadius: 22))
                            } else {
                                RoundedRectangle(cornerRadius: 22).fill(Color.panel).aspectRatio(
                                    1, contentMode: .fit
                                )
                                .overlay {
                                    Label("Waiting for a clear pose", systemImage: "figure.stand").font(
                                        .headline
                                    ).foregroundStyle(Color.mist)
                                }
                            }
                        } else {
                            Demo(move: movement, paused: paused)
                        }
                        #if os(iOS)
                            if engine.recording {
                                LivePreview(session: engine.camera.session).frame(width: 79, height: 110)
                                    .background(.black).clipShape(RoundedRectangle(cornerRadius: 13)).padding(
                                        10)
                            }
                        #endif
                    }.frame(maxWidth: 380)
                    if engine.recording {
                        HStack {
                            Label(
                                !engine.captureError.isEmpty
                                    ? "Camera stopped" : paused ? "Video paused" : "Recording",
                                systemImage: "record.circle.fill"
                            )
                            .foregroundStyle(.pink)
                            Spacer()
                            if engine.review {
                                Text(engine.code).monospaced()
                                Button(mirror ? "Guide" : "My avatar") { mirror.toggle() }.disabled(
                                    slot.preview)
                            }
                        }.font(.caption.bold())
                    }
                    HStack {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(paused ? "PAUSED" : slot.preview ? "GET READY" : "GO").font(
                                .caption.bold().monospaced()
                            ).foregroundStyle(slot.preview ? Color.lilac : Color.pulse)
                            Text(movement.name).font(.title2.bold()).lineLimit(2)
                        }
                        Spacer()
                        ZStack {
                            Circle().stroke(Color.panel, lineWidth: 6)
                            Circle().trim(from: 0, to: Double(slot.left) / (slot.preview ? 10 : 30)).stroke(
                                slot.preview ? Color.lilac : Color.pulse,
                                style: StrokeStyle(lineWidth: 6, lineCap: .round)
                            ).rotationEffect(.degrees(-90))
                            Text("\(slot.left)").font(.title.bold().monospacedDigit())
                        }.frame(width: 74, height: 74)
                    }
                    Text(movement.hint).foregroundStyle(Color.mist).frame(
                        maxWidth: .infinity, alignment: .leading)
                    if !slot.preview, let response = engine.feedback {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(
                                response.state == "unknown"
                                    ? "Adjust camera"
                                    : movement.hold ? "Position check" : "\(response.reps) detected reps"
                            ).foregroundStyle(Color.pulse).bold()
                            Text(response.cue)
                        }.font(.subheadline).card(13)
                    }
                    if watch.measuring, let sample = watch.lastSample, sample.timeIntervalSinceNow > -12 {
                        Text(
                            "\(watch.pulse.map(String.init) ?? "—") bpm · \(watch.calories.map(String.init) ?? "—") kcal"
                        ).font(.headline).foregroundStyle(.pink)
                    }
                    if !engine.captureError.isEmpty {
                        Text(engine.captureError).foregroundStyle(.orange).font(.caption)
                    }
                    if !engine.error.isEmpty { Text(engine.error).foregroundStyle(.orange).font(.caption) }
                    if !engine.watchMessage.isEmpty { Text(engine.watchMessage).font(.caption) }
                    if slot.index + 1 < engine.circuit.moves.count {
                        Text("Up next · " + engine.circuit.moves[slot.index + 1].name).foregroundStyle(
                            Color.mist
                        ).font(.footnote)
                    }
                }
            }
            HStack {
                Button {
                    if paused { engine.resume() } else { engine.pause() }
                } label: {
                    Label(paused ? "Resume" : "Pause", systemImage: paused ? "play.fill" : "pause.fill")
                }.buttonStyle(ActionStyle())
                Button("End") {
                    engine.pause()
                    endConfirm = true
                }.buttonStyle(ActionStyle(dark: true))
            }
        }.padding(.horizontal, 18).padding(.vertical, 12)
    }
}
func formatClock(_ time: Int) -> String { String(format: "%02d:%02d", time / 60, time % 60) }
