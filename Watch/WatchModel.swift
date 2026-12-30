import HealthKit
import SwiftUI
import WatchConnectivity
import WatchKit
import GymCore

@Observable
final class WatchModel: NSObject {
    struct Rest: Equatable { var start: Date; var end: Date; var next: String }

    private(set) var context = WatchContext()
    private(set) var active: Workout? { didSet { store(active, "active") } }
    private(set) var rest: Rest?
    private(set) var timer: IntervalTimer?
    private(set) var heartRate: Int?
    var showsWorkout = false

    @ObservationIgnored private var restTask: Task<Void, Never>?
    @ObservationIgnored private var coreTask: Task<Void, Never>?
    @ObservationIgnored private var coreStart = Date.now
    @ObservationIgnored private let health = HKHealthStore()
    @ObservationIgnored private var session: HKWorkoutSession?
    @ObservationIgnored private var builder: HKLiveWorkoutBuilder?

    override init() {
        super.init()
        if let saved: WatchContext = load(WatchContext.key) { context = saved }
        active = load("active")
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demo") {
            let profile = Profile(experience: .intermediate, daysPerWeek: 4)
            let plan = PlanBuilder.build(for: profile)
            context.next = Workout.from(plan.days[0], plan: plan, history: [], profile: profile, now: .now)
            active = ProcessInfo.processInfo.arguments.contains("-workout") ? context.next : nil
        }
        #endif
    }

    func launch() {
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
        if active != nil { showsWorkout = true }
    }

    // MARK: Strength

    /// The first set that is not done yet.
    var current: (entry: Int, set: Int)? {
        guard let active else { return nil }
        for (index, entry) in active.exercises.enumerated() { if let set = entry.nextSetIndex { return (index, set) } }
        return nil
    }

    func start(_ workout: Workout) {
        var workout = workout
        // A new identifier each time, so starting the same day twice makes two workouts.
        workout.id = UUID()
        workout.start = .now
        active = workout
        showsWorkout = true
        startHealth(.traditionalStrengthTraining)
    }

    func change(_ edit: (inout LoggedSet) -> Void) {
        guard let place = current, var workout = active else { return }
        edit(&workout.exercises[place.entry].sets[place.set])
        active = workout
    }

    func logSet() {
        guard let place = current, var workout = active else { return }
        let logged = workout.exercises[place.entry].sets[place.set]
        workout.exercises[place.entry].sets[place.set].isDone = true
        for index in workout.exercises[place.entry].sets.indices where !workout.exercises[place.entry].sets[index].isDone {
            workout.exercises[place.entry].sets[index].weight = logged.weight
        }
        active = workout
        buzz(.success)
        guard let next = current, let name = workout.exercises[next.entry].exercise?.name else { return }
        let seconds = workout.exercises[place.entry].target?.rest ?? 90
        run(Rest(start: .now, end: .now.addingTimeInterval(Double(seconds)), next: name))
    }

    func extendRest() {
        guard var rest else { return }
        rest.end.addTimeInterval(15)
        run(rest)
    }

    func endRest() {
        restTask?.cancel()
        rest = nil
    }

    private func run(_ new: Rest) {
        rest = new
        restTask?.cancel()
        restTask = Task {
            try? await Task.sleep(for: .seconds(max(0, new.end.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            buzz(.notification)
            rest = nil
        }
    }

    func finish() {
        guard let finished = active?.finished(at: .now) else { return }
        endRest()
        active = nil
        showsWorkout = false
        // The plan's next day comes back from iPhone once it has this workout.
        if finished.planID != nil { context.next = nil; store(context, WatchContext.key) }
        complete(finished)
    }

    func discard() {
        endRest()
        active = nil
        showsWorkout = false
        endHealth(save: false) { _ in }
    }

    private func complete(_ workout: Workout) {
        endHealth(save: true) { saved in
            var workout = workout
            workout.inHealth = saved
            guard !workout.exercises.isEmpty, let data = try? DataStore.encoder.encode(workout) else { return }
            // Queued by the system and delivered later when iPhone is out of reach.
            WCSession.default.transferUserInfo([WatchContext.workoutKey: data])
        }
    }

    // MARK: Core

    func startCore(_ routine: CoreRoutine) {
        coreStart = .now
        var new = IntervalTimer(routine: routine, prepare: 5)
        new.resume(at: .now)
        timer = new
        startHealth(.coreTraining)
        watchCore()
    }

    private func watchCore() {
        coreTask?.cancel()
        coreTask = Task {
            var last = timer?.position(at: .now)?.index
            var second = -1
            while !Task.isCancelled, let timer, timer.isRunning {
                let position = timer.position(at: .now)
                if position?.index != last {
                    last = position?.index
                    buzz(position == nil ? .success : position?.segment.kind == .work ? .start : .stop)
                } else if let position, position.display <= 3, position.display != second {
                    buzz(.click)
                }
                second = position?.display ?? -1
                if position == nil { return }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    func toggleCore() {
        guard var timer else { return }
        timer.isRunning ? timer.pause(at: .now) : timer.resume(at: .now)
        self.timer = timer
        watchCore()
    }

    func skipCore() {
        guard var timer else { return }
        timer.skipForward(at: .now)
        self.timer = timer
        watchCore()
    }

    func endCore(save: Bool) {
        coreTask?.cancel()
        let workout = timer?.workout(startedAt: coreStart, now: .now)
        guard timer != nil else { return }
        timer = nil
        if save, let workout { complete(workout) } else { endHealth(save: false) { _ in } }
    }

    // MARK: Health

    /// A live session keeps the app running with the wrist down and measures heart rate.
    private func startHealth(_ type: HKWorkoutActivityType) {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demo") { return }
        #endif
        guard HKHealthStore.isHealthDataAvailable() else { return }
        Task {
            try? await health.requestAuthorization(toShare: [.workoutType()], read: [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned)])
            // The workout may have ended while the permission sheet was open.
            guard active != nil || timer != nil, session == nil else { return }
            let configuration = HKWorkoutConfiguration()
            configuration.activityType = type
            configuration.locationType = .indoor
            guard let session = try? HKWorkoutSession(healthStore: health, configuration: configuration) else { return }
            let builder = session.associatedWorkoutBuilder()
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: health, workoutConfiguration: configuration)
            builder.delegate = self
            self.session = session
            self.builder = builder
            session.startActivity(with: .now)
            try? await builder.beginCollection(at: .now)
        }
    }

    private func endHealth(save: Bool, then: @escaping (Bool) -> Void) {
        guard let session, let builder else { then(false); return }
        self.session = nil
        self.builder = nil
        heartRate = nil
        session.end()
        Task {
            guard save else { builder.discardWorkout(); then(false); return }
            do {
                try await builder.endCollection(at: .now)
                then(try await builder.finishWorkout() != nil)
            } catch { then(false) }
        }
    }

    // MARK: Small helpers

    private func buzz(_ type: WKHapticType) {
        if context.haptics { WKInterfaceDevice.current().play(type) }
    }

    private func store<T: Encodable>(_ value: T?, _ key: String) {
        UserDefaults.standard.set(value.flatMap { try? DataStore.encoder.encode($0) }, forKey: key)
    }

    private func load<T: Decodable>(_ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? DataStore.decoder.decode(T.self, from: $0) }
    }

    fileprivate func receive(_ data: Data) {
        guard let new = try? DataStore.decoder.decode(WatchContext.self, from: data) else { return }
        context = new
        store(new, WatchContext.key)
    }
}

extension WatchModel: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: (any Error)?) {
        guard let data = session.receivedApplicationContext[WatchContext.key] as? Data else { return }
        // An old message must not bring back a day that was finished on the watch and is still on its way to iPhone.
        guard session.outstandingUserInfoTransfers.isEmpty else { return }
        Task { @MainActor in self.receive(data) }
    }
    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let data = applicationContext[WatchContext.key] as? Data else { return }
        Task { @MainActor in self.receive(data) }
    }
}

extension WatchModel: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        guard collectedTypes.contains(HKQuantityType(.heartRate)),
              let rate = workoutBuilder.statistics(for: HKQuantityType(.heartRate))?.mostRecentQuantity()?
                .doubleValue(for: .count().unitDivided(by: .minute())) else { return }
        Task { @MainActor in self.heartRate = Int(rate.rounded()) }
    }
    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
}
