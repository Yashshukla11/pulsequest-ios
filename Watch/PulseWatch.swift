import HealthKit
import SwiftUI
import WatchConnectivity
import WatchKit

@main struct PulseWatch: App {
    @WKApplicationDelegateAdaptor(TrainingDelegate.self) var delegate
    var body: some Scene { WindowGroup { WatchFace(model: delegate) } }
}

final class TrainingDelegate: NSObject, WKApplicationDelegate, ObservableObject {
    private let health = HKHealthStore()
    private var workout: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var linked = false
    private var linkID = ""
    private var began = Date.distantPast
    private var lastMessage = 0.0
    private var requesting = false
    @Published var title = "PulseQuest"
    @Published var phase = "Ready"
    @Published var seconds = 0
    @Published var pulse: Int?
    @Published var energy: Int?
    @Published var active = false
    @Published var paused = false
    @Published var guided = false
    func applicationDidFinishLaunching() {
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        DispatchQueue.main.async { self.start(workoutConfiguration, paired: true) }
    }
    func start(_ config: HKWorkoutConfiguration, paired: Bool) {
        guard !requesting && workout == nil else { return }
        requesting = true
        began = Date()
        linked = paired
        guided = paired
        linkID = ""
        lastMessage = 0
        pulse = nil
        energy = nil
        seconds = 0
        phase = "Authorizing…"
        title = "PulseQuest"
        let metrics: [HKQuantityTypeIdentifier] = [
            .heartRate, .activeEnergyBurned, .distanceWalkingRunning, .stepCount,
        ]
        var read = Set<HKObjectType>(metrics.compactMap { HKQuantityType.quantityType(forIdentifier: $0) })
        read.insert(HKObjectType.workoutType())
        health.requestAuthorization(toShare: [HKObjectType.workoutType()], read: read) { success, error in
            DispatchQueue.main.async {
                guard self.requesting else { return }
                self.requesting = false
                guard success,
                    self.health.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized
                else {
                    self.failed(error?.localizedDescription ?? "Allow Workout access in Health.")
                    return
                }
                do {
                    let session = try HKWorkoutSession(healthStore: self.health, configuration: config)
                    let collect = session.associatedWorkoutBuilder()
                    self.workout = session
                    self.builder = collect
                    collect.dataSource = HKLiveWorkoutDataSource(
                        healthStore: self.health, workoutConfiguration: config)
                    session.delegate = self
                    collect.delegate = self
                    self.phase = "Recording"
                    self.active = true
                    self.paused = false
                    let start = Date()
                    session.startActivity(with: start)
                    collect.beginCollection(withStart: start) { ok, err in
                        DispatchQueue.main.async {
                            if !ok {
                                self.failed(err?.localizedDescription ?? "Could not collect data.")
                            } else {
                                self.publish()
                            }
                        }
                    }
                } catch { self.failed(error.localizedDescription) }
            }
        }
    }
    func failed(_ message: String) {
        workout?.end()
        phase = message
        active = false
        requesting = false
        publish(error: message)
    }
    func publish(error: String? = nil) {
        let s = WCSession.default
        guard s.activationState == .activated, s.isReachable else { return }
        var p: [String: Any] = ["running": active]
        if let pulse { p["pulse"] = pulse }
        if let energy { p["calories"] = energy }
        if let error { p["error"] = error }
        s.sendMessage(p, replyHandler: nil, errorHandler: nil)
    }
    func control(_ command: String) {
        switch command {
        case "end":
            if requesting {
                requesting = false
                phase = "Canceled"
            }
            workout?.end()
        case "pause": if !paused { workout?.pause() }
        case "resume": if paused { workout?.resume() }
        default: break
        }
    }
    func accept(_ packet: [String: Any]) {
        DispatchQueue.main.async {
            guard self.linked, let cmd = packet["command"] as? String, let date = packet["sent"] as? Double,
                let id = packet["id"] as? String, date > self.lastMessage,
                date >= self.began.timeIntervalSince1970 - 4, self.linkID.isEmpty || self.linkID == id
            else { return }
            self.linkID = id
            self.lastMessage = date
            if cmd == "display" {
                self.title = packet["name"] as? String ?? "PulseQuest"
                self.seconds = packet["remaining"] as? Int ?? 0
            } else {
                self.control(cmd)
            }
        }
    }
}
extension TrainingDelegate: HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    func workoutSession(
        _ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState, date: Date
    ) {
        DispatchQueue.main.async {
            guard self.workout === workoutSession else { return }
            self.paused = toState == .paused
            if toState == .running { self.phase = "Recording" }
            if toState == .paused { self.phase = "Paused" }
            guard toState == .ended, let b = self.builder else { return }
            self.active = false
            self.linked = false
            self.guided = false
            self.seconds = 0
            self.title = "PulseQuest"
            self.phase = "Saving…"
            self.publish()
            b.endCollection(withEnd: date) { _, _ in
                b.finishWorkout { result, error in
                    DispatchQueue.main.async {
                        self.phase =
                            result == nil
                            ? (error?.localizedDescription ?? "Workout not saved") : "Saved in Health"
                        self.workout = nil
                        self.builder = nil
                    }
                }
            }
        }
    }
    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        DispatchQueue.main.async {
            self.failed(error.localizedDescription)
            self.workout = nil
            self.builder = nil
        }
    }
    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf types: Set<HKSampleType>) {
        DispatchQueue.main.async {
            for case let type as HKQuantityType in types {
                guard let values = workoutBuilder.statistics(for: type) else { continue }
                if type == HKQuantityType.quantityType(forIdentifier: .heartRate),
                    let hr = values.mostRecentQuantity()
                {
                    self.pulse = Int(hr.doubleValue(for: HKUnit.count().unitDivided(by: .minute())).rounded())
                }
                if type == HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned),
                    let cal = values.sumQuantity()
                {
                    self.energy = Int(cal.doubleValue(for: .kilocalorie()).rounded())
                }
            }
            self.publish()
        }
    }
}
extension TrainingDelegate: WCSessionDelegate {
    func session(
        _ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?
    ) { if activationState == .activated { accept(session.receivedApplicationContext) } }
    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) { accept(message) }
    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        accept(applicationContext)
    }
}
struct WatchFace: View {
    @ObservedObject var model: TrainingDelegate
    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                Label("PulseQuest", systemImage: "bolt.fill").foregroundStyle(.mint).font(.caption.bold())
                Text(model.phase).foregroundStyle(.secondary).font(.caption2)
                if model.active {
                    if model.seconds > 0 {
                        Text(model.title).font(.headline)
                        Text("\(model.seconds)s").font(.title.bold().monospacedDigit())
                    }
                    HStack {
                        Text(model.pulse.map { "♥ \($0)" } ?? "♥ —").foregroundStyle(.pink)
                        Text(model.energy.map { "\($0) kcal" } ?? "— kcal").foregroundStyle(.orange)
                    }.font(.headline.monospacedDigit())
                    if !model.guided {
                        Button(model.paused ? "Resume" : "Pause") {
                            model.control(model.paused ? "resume" : "pause")
                        }
                    }
                    Button("End on Watch", role: .destructive) { model.control("end") }
                } else {
                    ForEach(["Run", "Walk", "Yoga", "Gym", "Mindfulness", "Cycling"], id: \.self) { title in
                        Button(title) {
                            let config = HKWorkoutConfiguration()
                            config.activityType =
                                [
                                    "Run": HKWorkoutActivityType.running, "Walk": .walking, "Yoga": .yoga,
                                    "Gym": .traditionalStrengthTraining, "Mindfulness": .mindAndBody,
                                    "Cycling": .cycling,
                                ][title] ?? .other
                            config.locationType =
                                ["Walk", "Run", "Cycling"].contains(title) ? .outdoor : .indoor
                            model.start(config, paired: false)
                        }
                    }
                }
            }
        }
    }
}
