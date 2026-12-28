import Combine
import Foundation
import HealthKit

#if os(iOS)
    import CoreMotion
    import WatchConnectivity
#endif

struct HealthWorkout: Identifiable {
    var id: UUID
    var title: String
    var date: Date
    var minutes: Int
    var source: String
}

@MainActor final class ActivityStore: ObservableObject {
    private let store = HKHealthStore()
    private let types: [HKQuantityTypeIdentifier] = [
        .stepCount, .distanceWalkingRunning, .activeEnergyBurned, .appleExerciseTime, .heartRate,
        .distanceCycling, .flightsClimbed,
    ]
    @Published var steps: Int?
    @Published var energy: Int?
    @Published var minutes: Int?
    @Published var bpm: Int?
    @Published var flights: Int?
    @Published var km: Double?
    @Published var bike: Double?
    @Published var workouts = [HealthWorkout]()
    @Published var status = "Connect Apple Health to see measured activity."
    @Published var source = "Apple Health"
    @Published var lastUpdate: Date?
    @Published var enabled = UserDefaults.standard.bool(forKey: "healthEnabled")
    #if os(iOS)
        private let pedometer = CMPedometer()
        private var preferPhone = UserDefaults.standard.bool(forKey: "phoneStepsOnly")
    #endif
    private var observers = [HKObserverQuery]()
    func connect() async {
        guard HKHealthStore.isHealthDataAvailable() else {
            status = "Health data unavailable on this device."
            return
        }
        do {
            var read = Set<HKObjectType>(types.compactMap { HKQuantityType.quantityType(forIdentifier: $0) })
            read.insert(HKObjectType.workoutType())
            try await store.requestAuthorization(toShare: [], read: read)
            #if os(iOS)
                preferPhone = false
                UserDefaults.standard.set(false, forKey: "phoneStepsOnly")
            #endif
            enabled = true
            UserDefaults.standard.set(true, forKey: "healthEnabled")
            await refresh()
        } catch { status = error.localizedDescription }
    }
    func observe() {
        guard enabled, observers.isEmpty, HKHealthStore.isHealthDataAvailable() else { return }
        for type in types.compactMap({ HKQuantityType.quantityType(forIdentifier: $0) as HKSampleType? }) + [
            HKObjectType.workoutType()
        ] {
            let query = HKObserverQuery(sampleType: type, predicate: nil) { [weak self] _, done, error in
                Task { @MainActor in
                    if error == nil { await self?.refresh() }
                    done()
                }
            }
            observers.append(query)
            store.execute(query)
        }
    }
    private func sum(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, from start: Date, now: Date) async
        -> Double?
    {
        guard let type = HKQuantityType.quantityType(forIdentifier: id) else { return nil }
        let pred = HKQuery.predicateForSamples(withStart: start, end: now, options: .strictStartDate)
        return await withCheckedContinuation { done in
            let query = HKStatisticsQuery(
                quantityType: type, quantitySamplePredicate: pred, options: .cumulativeSum
            ) { _, stats, _ in
                done.resume(returning: stats?.sumQuantity()?.doubleValue(for: unit))
            }
            store.execute(query)
        }
    }
    private func recent(_ type: HKSampleType, since: Date, limit: Int) async -> [HKSample] {
        await withCheckedContinuation { done in
            let predicate = HKQuery.predicateForSamples(
                withStart: since, end: Date(), options: .strictStartDate)
            let q = HKSampleQuery(
                sampleType: type, predicate: predicate, limit: limit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)]
            ) { _, samples, _ in done.resume(returning: samples ?? []) }
            store.execute(q)
        }
    }
    private var loading = false
    func refresh() async {
        guard !loading else { return }
        #if os(iOS)
            if !enabled && preferPhone {
                await phoneSteps(select: false)
                return
            }
        #endif
        guard enabled, HKHealthStore.isHealthDataAvailable() else { return }
        loading = true
        defer { loading = false }
        observe()
        let now = Date()
        let start = Calendar.current.startOfDay(for: now)
        let measured = await sum(.stepCount, .count(), from: start, now: now)
        steps = measured.map { Int($0) }
        source = "Apple Health"
        #if os(iOS)
            if preferPhone
                || (steps == nil && CMPedometer.isStepCountingAvailable()
                    && CMPedometer.authorizationStatus() == .authorized)
            {
                await phoneSteps(select: false)
            }
        #endif
        energy = await sum(.activeEnergyBurned, .kilocalorie(), from: start, now: now).map { Int($0.rounded()) }
        minutes = await sum(.appleExerciseTime, .minute(), from: start, now: now).map { Int($0) }
        km = await sum(.distanceWalkingRunning, .meterUnit(with: .kilo), from: start, now: now)
        bike = await sum(.distanceCycling, .meterUnit(with: .kilo), from: start, now: now)
        flights = await sum(.flightsClimbed, .count(), from: start, now: now).map { Int($0) }
        if let hr = HKQuantityType.quantityType(forIdentifier: .heartRate) {
            let sample = await recent(hr, since: start, limit: 1).first as? HKQuantitySample
            bpm = sample.map {
                Int($0.quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute())).rounded())
            }
        }
        let samples = await recent(
            HKObjectType.workoutType(), since: now.addingTimeInterval(-30 * 86400), limit: 100)
        workouts = samples.compactMap { sample in
            guard let w = sample as? HKWorkout else { return nil }
            let title: String
            switch w.workoutActivityType {
            case .yoga: title = "Yoga"
            case .running: title = "Run"
            case .walking: title = "Walk"
            case .cycling: title = "Cycling"
            case .traditionalStrengthTraining, .functionalStrengthTraining: title = "Strength"
            case .mindAndBody: title = "Mindfulness"
            case .mixedCardio: title = "Mixed cardio"
            default: title = "Workout"
            }
            return HealthWorkout(
                id: w.uuid, title: title, date: w.startDate, minutes: Int(w.duration / 60),
                source: w.sourceRevision.source.name)
        }
        lastUpdate = Date()
        #if os(iOS)
            if preferPhone { return }
        #endif
        status =
            (steps == nil && energy == nil && workouts.isEmpty)
            ? "No samples available. Check Health permissions or sync your Watch."
            : "Updated from available samples."
    }
    func phoneSteps(select: Bool = true) async {
        #if os(iOS)
            guard CMPedometer.isStepCountingAvailable() else {
                status = "Step counting is unavailable."
                return
            }
            let count: Int? = await withCheckedContinuation { done in
                pedometer.queryPedometerData(from: Calendar.current.startOfDay(for: Date()), to: Date()) {
                    data, _ in done.resume(returning: data?.numberOfSteps.intValue)
                }
            }
            guard let count else {
                if preferPhone {
                    steps = nil
                    source = "iPhone motion"
                }
                status = "Allow Motion & Fitness to read iPhone steps."
                return
            }
            if select {
                preferPhone = true
                UserDefaults.standard.set(true, forKey: "phoneStepsOnly")
            }
            steps = count
            source = "iPhone motion"
            lastUpdate = Date()
            status =
                preferPhone
                ? "Using iPhone steps only. Connect Apple Health to restore combined totals."
                : "No Health step samples. Showing iPhone steps only."
        #endif
    }
    func launchWatch(_ goal: Goal) async throws {
        #if os(iOS)
            let config = HKWorkoutConfiguration()
            config.activityType =
                goal == .yoga ? .yoga : goal == .strength ? .functionalStrengthTraining : .mixedCardio
            config.locationType = .indoor
            try await store.startWatchApp(toHandle: config)
        #endif
    }
}

final class WatchLink: NSObject, ObservableObject {
    @Published var label = "Watch not connected"
    @Published var ready = false
    @Published var pulse: Int?
    @Published var calories: Int?
    @Published var measuring = false
    @Published var lastSample: Date?
    #if os(iOS)
        override init() {
            super.init()
            if WCSession.isSupported() {
                let s = WCSession.default
                s.delegate = self
                s.activate()
            }
        }
        private func update(_ s: WCSession) {
            DispatchQueue.main.async {
                self.ready = s.activationState == .activated && s.isPaired && s.isWatchAppInstalled
                self.label =
                    !s.isPaired
                    ? "No paired Watch"
                    : !s.isWatchAppInstalled
                        ? "Install the Watch companion" : s.isReachable ? "Watch reachable" : "Watch paired"
            }
        }
    #endif
    func send(_ command: String, name: String = "", remaining: Int = 0, id: String = "") {
        #if os(iOS)
            let s = WCSession.default
            guard s.activationState == .activated && s.isPaired else { return }
            let message: [String: Any] = [
                "command": command, "name": name, "remaining": remaining, "id": id,
                "sent": Date().timeIntervalSince1970,
            ]
            if s.isReachable { s.sendMessage(message, replyHandler: nil, errorHandler: nil) }
            if command != "display" { try? s.updateApplicationContext(message) }
        #endif
    }
}
#if os(iOS)
    extension WatchLink: WCSessionDelegate {
        func session(
            _ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
            error: Error?
        ) { update(session) }
        func sessionDidBecomeInactive(_ session: WCSession) {}
        func sessionDidDeactivate(_ session: WCSession) { session.activate() }
        func sessionWatchStateDidChange(_ session: WCSession) { update(session) }
        func sessionReachabilityDidChange(_ session: WCSession) { update(session) }
        func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
            DispatchQueue.main.async {
                self.pulse = message["pulse"] as? Int
                self.calories = message["calories"] as? Int
                self.measuring = message["running"] as? Bool ?? false
                self.lastSample = Date()
                if let error = message["error"] as? String { self.label = error }
            }
        }
    }
#endif
