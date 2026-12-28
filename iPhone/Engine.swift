import AVFoundation
import Combine
import Foundation

#if os(iOS)
    import UIKit
#endif

@MainActor final class WorkoutEngine: ObservableObject {
    enum Stage { case prepare, active, paused, finishing, ended, failed }
    @Published var stage = Stage.prepare
    @Published var seconds = 0
    @Published var error = ""
    @Published var captureError = ""
    @Published var watchMessage = ""
    @Published var feedback: Feedback?
    @Published var captured: Training?
    @Published var code = ""
    let id = UUID()
    let circuit: Circuit
    let goal: Goal
    let recording: Bool
    let review: Bool
    let sync: Bool
    let camera = Capture()
    let profile: ProfileStore
    let health: ActivityStore
    let watch: WatchLink
    private var clock: Task<Void, Never>?
    private var processing: Task<Void, Never>?
    private var began = 0.0
    private var accrued = 0.0
    private var watchStarted = false
    private var date = Date()
    private var announced = -1
    private var savedIdle = false
    private var server: League?
    private let speaker = AVSpeechSynthesizer()
    var voice: Bool
    var elapsed: Double { accrued + (stage == .active ? ProcessInfo.processInfo.systemUptime - began : 0) }
    var slot: Circuit.Slot { circuit.slot(at: Double(min(seconds, circuit.seconds - 1)))! }
    var move: Move { circuit.moves[slot.index] }
    init(
        plan: Circuit, goal: Goal, recording: Bool, review: Bool, sync: Bool, voice: Bool,
        profile: ProfileStore, health: ActivityStore, watch: WatchLink
    ) {
        self.circuit = plan
        self.goal = goal
        self.recording = recording
        self.review = review
        self.sync = sync
        self.voice = voice
        self.profile = profile
        self.health = health
        self.watch = watch
        self.server = profile.api
    }
    func prepare() async {
        do {
            if recording {
                camera.problem = { [weak self] message in Task { @MainActor in self?.captureError = message } }
                try await camera.open(file: profile.directory.appendingPathComponent(id.uuidString + ".mp4")) {
                    [weak self] data in
                    Task { @MainActor in self?.send(data) }
                }
            }
            if sync {
                do {
                    try await health.launchWatch(goal)
                    watchStarted = true
                } catch { watchMessage = "Watch unavailable. The phone timer will continue." }
            }
            if review {
                guard let server else { throw ServiceError.message("Connect a league account first.") }
                code = try await server.call(
                    "begin", ["moves": circuit.moves.map(\.id)], as: SessionTicket.self
                ).code
            }
            date = Date()
            #if os(iOS)
                savedIdle = UIApplication.shared.isIdleTimerDisabled
                UIApplication.shared.isIdleTimerDisabled = true
            #endif
            resume()
        } catch {
            if recording { _ = await camera.close() }
            if watchStarted { watch.send("end", id: id.uuidString) }
            self.error = error.localizedDescription
            stage = .failed
        }
    }
    func pause() {
        guard stage == .active else { return }
        accrued = elapsed
        stage = .paused
        clock?.cancel()
        camera.setRunning(false, elapsed: accrued)
        speaker.stopSpeaking(at: .immediate)
        if watchStarted { watch.send("pause", id: id.uuidString) }
    }
    func resume() {
        guard stage == .paused || stage == .prepare else { return }
        let continuing = stage == .paused
        began = ProcessInfo.processInfo.systemUptime
        stage = .active
        if recording { camera.setRunning(true, elapsed: accrued) }
        if continuing && watchStarted { watch.send("resume", id: id.uuidString) }
        clock = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.stage == .active else { return }
                let t = Int(self.elapsed)
                if t >= self.circuit.seconds {
                    await self.stop(completed: true)
                    return
                }
                if self.announced != t {
                    self.seconds = t
                    self.announced = t
                    self.tick()
                }
                try? await Task.sleep(nanoseconds: 80_000_000)
            }
        }
    }
    private func tick() {
        let s = slot
        if s.left == 10 && s.preview || s.left == 30 && !s.preview {
            feedback = nil
            #if os(iOS)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            #endif
            if voice {
                speaker.stopSpeaking(at: .immediate)
                let line = AVSpeechUtterance(string: s.preview ? "Get ready. " + move.name : "Begin")
                line.voice = AVSpeechSynthesisVoice(language: "en-US")
                speaker.speak(line)
            }
        }
        if voice && s.preview && s.left <= 3 {
            let call = AVSpeechUtterance(string: String(s.left))
            call.voice = AVSpeechSynthesisVoice(language: "en-US")
            speaker.speak(call)
        }
        if watchStarted {
            watch.send(
                "display", name: (s.preview ? "Next · " : "") + move.name, remaining: s.left, id: id.uuidString)
        }
    }
    private func send(_ jpeg: Data) {
        guard review, stage == .active, !slot.preview, processing == nil, let server, !code.isEmpty else {
            return
        }
        let index = slot.index
        let stamp = elapsed
        guard circuit.slot(at: stamp)?.index == index else { return }
        processing = Task {
            defer { processing = nil }
            do {
                let answer = try await server.call(
                    "frame", ["code": code, "at": stamp, "jpeg": jpeg.base64EncodedString()], as: Feedback.self)
                if stage == .active && slot.index == index {
                    feedback = answer
                    error = ""
                }
            } catch {
                self.error = "Analysis interrupted. " + error.localizedDescription
                feedback = nil
            }
        }
    }
    func stop(completed: Bool) async {
        guard stage == .active || stage == .paused else { return }
        let t = completed ? circuit.seconds : min(circuit.seconds, Int(elapsed))
        stage = .finishing
        if !completed { clock?.cancel() }
        speaker.stopSpeaking(at: .immediate)
        #if os(iOS)
            UIApplication.shared.isIdleTimerDisabled = savedIdle
        #endif
        if watchStarted { watch.send("end", id: id.uuidString) }
        let movie = recording ? await camera.close() : nil
        await processing?.value
        var result: Report?
        var message = recording && movie == nil ? "Video could not be saved. " : ""
        if !captureError.isEmpty { message += captureError + " " }
        if review, let server {
            do { result = try await server.call("finish", ["code": code], as: Report.self) } catch {
                message += "Review unavailable. " + error.localizedDescription
            }
        }
        if watchStarted && watch.measuring { message += " Check that recording has stopped on your Watch." }
        let item = Training(
            id: id, when: date, title: goal.rawValue, active: circuit.activeSeconds(at: t),
            completed: completed, moves: Array(circuit.moves.prefix((t + 39) / 40)).map(\.id), movie: movie,
            report: result, message: message)
        profile.player.log.insert(item, at: 0)
        profile.save()
        captured = item
        stage = .ended
        Task { await health.refresh() }
    }
}
