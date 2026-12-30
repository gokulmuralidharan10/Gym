import ActivityKit
import HealthKit
import UserNotifications
import WatchConnectivity
import GymCore

// MARK: - Lock Screen and Dynamic Island

enum LiveTimer {
    private static var current: Activity<TimerActivity>?
    /// Changes are sent one at a time, so a late update can never replace a newer one.
    private static var queue: Task<Void, Never>?

    static func show(title: String, _ state: TimerActivity.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let content = ActivityContent(state: state, staleDate: state.pausedSeconds == nil ? state.end : nil)
        if let current, current.attributes.title == title, current.activityState == .active || current.activityState == .stale {
            enqueue { await current.update(content) }
        } else {
            endAll()
            current = try? Activity.request(attributes: TimerActivity(title: title), content: content)
        }
    }

    static func endAll() {
        current = nil
        let running = Activity<TimerActivity>.activities
        guard !running.isEmpty else { return }
        enqueue { for activity in running { await activity.end(nil, dismissalPolicy: .immediate) } }
    }

    private static func enqueue(_ work: @escaping () async -> Void) {
        let previous = queue
        queue = Task { await previous?.value; await work() }
    }
}

// MARK: - Notifications

enum Reminders {
    private static let restID = "rest-over"

    static func requestPermission() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demo") { return }
        #endif
        Task { try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
    }

    static func scheduleRestEnd(at date: Date, next: String) {
        cancelRestEnd()
        let seconds = date.timeIntervalSinceNow
        guard seconds > 1 else { return }
        let content = UNMutableNotificationContent()
        content.title = "Rest over"
        content.body = "Next: \(next)"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: restID, content: content, trigger: trigger))
    }

    static func cancelRestEnd() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [restID])
        center.removeDeliveredNotifications(withIdentifiers: [restID])
    }
}

// MARK: - Apple Health

enum Health {
    private static let store = HKHealthStore()

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    /// True when workouts may be saved.
    static func requestPermission() async -> Bool {
        guard isAvailable else { return false }
        try? await store.requestAuthorization(toShare: [.workoutType()], read: [])
        return store.authorizationStatus(for: .workoutType()) == .sharingAuthorized
    }

    /// Saves type and time only. Calories are left out, since the phone has no way to measure them.
    static func save(_ workout: Workout) async -> Bool {
        guard isAvailable, let end = workout.end, end > workout.start else { return false }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = workout.kind == .core ? .coreTraining : .traditionalStrengthTraining
        configuration.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        do {
            try await builder.beginCollection(at: workout.start)
            try await builder.addMetadata([HKMetadataKeyWorkoutBrandName: workout.title, HKMetadataKeyExternalUUID: workout.id.uuidString])
            try await builder.endCollection(at: end)
            return try await builder.finishWorkout() != nil
        } catch {
            return false
        }
    }
}

// MARK: - Apple Watch

/// Sends the next workout to the watch and receives finished ones.
final class PhoneLink: NSObject, WCSessionDelegate {
    static let shared = PhoneLink()
    private var onWorkout: ((Workout) -> Void)?
    private var latest: WatchContext?

    func start(onWorkout: @escaping (Workout) -> Void) {
        guard WCSession.isSupported() else { return }
        self.onWorkout = onWorkout
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ context: WatchContext) {
        latest = context
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, WCSession.default.isWatchAppInstalled,
              let data = try? DataStore.encoder.encode(context) else { return }
        try? WCSession.default.updateApplicationContext([WatchContext.key: data])
    }

    private func resend() { if let latest { send(latest) } }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: (any Error)?) {
        Task { @MainActor in self.resend() }
    }
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.resend() }
    }
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let data = userInfo[WatchContext.workoutKey] as? Data,
              let workout = try? DataStore.decoder.decode(Workout.self, from: data) else { return }
        Task { @MainActor in self.onWorkout?(workout) }
    }
}
