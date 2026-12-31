import SwiftUI
import UIKit
import GymCore

enum AppTab: String, Hashable { case today, plan, core, progress }

struct RestTimer: Equatable {
    var start: Date
    var end: Date
    var next: String
}

struct WorkoutSummary: Identifiable {
    let workout: Workout
    let records: [Stats.Record]
    var id: UUID { workout.id }
}

/// All app state. Views read it and call its methods; it saves after every change.
@Observable
final class AppModel {
    static let shared = AppModel()

    var data: AppData {
        didSet {
            guard data != oldValue else { return }
            if data.customExercises != oldValue.customExercises { ExerciseLibrary.setCustom(data.customExercises) }
            scheduleSave()
        }
    }
    var tab: AppTab = .today
    var showsWorkout = false
    var summary: WorkoutSummary?
    private(set) var rest: RestTimer?
    private(set) var core: CoreSession?
    var saveFailed = false

    @ObservationIgnored private let store: DataStore
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var restTask: Task<Void, Never>?

    init() {
        var url = URL.applicationSupportDirectory.appending(path: "gym.json")
        #if DEBUG
        let isDemo = ProcessInfo.processInfo.arguments.contains("-demo")
        let isFresh = ProcessInfo.processInfo.arguments.contains("-fresh")
        if isDemo || isFresh { url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString)/gym.json") }
        #endif
        store = DataStore(url: url)
        data = store.load()
        ExerciseLibrary.setCustom(data.customExercises)
        #if DEBUG
        if isDemo { data = .demo }
        if ProcessInfo.processInfo.arguments.contains("-pass") { data.gym = Gym(name: "Sample Gym", pass: GymPass(contents: "SAMPLE-12345", format: .qr)) }
        if ProcessInfo.processInfo.arguments.contains("-light") { data.settings.appearance = .light }
        #endif
        TimerActions.handler = { [weak self] action in self?.handle(action) }
    }

    /// Work that needs the finished shared instance.
    func launch() {
        PhoneLink.shared.start { [weak self] workout in self?.receive(workout) }
        syncWatch()
        LiveTimer.endAll()
    }

    // MARK: Saving

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            save()
        }
    }

    func save() {
        saveTask?.cancel()
        do { try store.save(data) } catch { saveFailed = true }
    }

    // MARK: Plans

    var nextWorkout: Workout? {
        guard let plan = data.plan, !plan.isFinished, let day = plan.nextDay else { return nil }
        return preview(day, of: plan)
    }

    func preview(_ day: PlanDay, of plan: Plan) -> Workout {
        Workout.from(day, plan: plan, history: data.workouts, profile: data.profile, now: .now)
    }

    func suggestion(for entry: LoggedExercise) -> Suggestion? {
        guard let target = entry.target else { return nil }
        let active = data.active
        let plan = active?.planID == data.plan?.id ? data.plan : nil
        return Progression.suggest(target, history: data.workouts, profile: data.profile, adapts: plan?.adapts ?? true,
                                   recoveryWeek: plan?.isRecoveryWeek ?? false, now: .now)
    }

    func follow(_ plan: Plan) {
        data.follow(plan)
        syncWatch()
    }

    // MARK: Workout

    func start(_ workout: Workout) {
        guard data.active == nil else { showsWorkout = true; return }
        var workout = workout
        workout.start = .now
        data.active = workout
        showsWorkout = true
        Reminders.requestPermission()
    }

    func startEmpty() { start(Workout(title: "Workout", start: .now)) }

    func updateSet(_ setID: UUID, in entryID: UUID, _ change: (inout LoggedSet) -> Void) {
        guard let e = data.active?.exercises.firstIndex(where: { $0.id == entryID }),
              let s = data.active?.exercises[e].sets.firstIndex(where: { $0.id == setID }) else { return }
        change(&data.active!.exercises[e].sets[s])
    }

    /// Changes this set and carries the same load to the sets still to come.
    func setWeight(_ kilograms: Double, for setID: UUID, in entryID: UUID) {
        guard let e = data.active?.exercises.firstIndex(where: { $0.id == entryID }),
              let s = data.active?.exercises[e].sets.firstIndex(where: { $0.id == setID }) else { return }
        for index in s..<data.active!.exercises[e].sets.count where index == s || !data.active!.exercises[e].sets[index].isDone {
            data.active!.exercises[e].sets[index].weight = max(0, kilograms)
        }
    }

    /// Logs a set, starts the rest when one is due, and returns the exercise to show next.
    func complete(_ setID: UUID, in entry: LoggedExercise) -> UUID? {
        updateSet(setID, in: entry.id) { $0.isDone = true }
        Cues.shared.haptic(.success)
        guard let active = data.active, let next = active.next(after: entry.id) else { endRest(); return nil }
        let name = active.exercises.first { $0.id == next.id }?.exercise?.name ?? ""
        if !next.rests {
            endRest()
            if UIAccessibility.isVoiceOverRunning { AccessibilityNotification.Announcement("Next, \(name), no rest").post() }
        } else if data.settings.autoRest { startRest(entry.target?.rest ?? 90, next: name) }
        return next.id
    }

    /// Uses another of the exercises that take turns in this slot.
    func choose(_ option: String, for entry: LoggedExercise) {
        let plan = data.active?.planID == data.plan?.id ? data.plan : nil
        data.active?.choose(option, for: entry.id, history: data.workouts, profile: data.profile, adapts: plan?.adapts ?? true,
                            recoveryWeek: plan?.isRecoveryWeek ?? false, now: .now)
    }

    /// "35 kg × 10, 35 kg × 9": the sets from the last time this was done.
    func lastTime(_ exercise: Exercise) -> [LoggedSet] {
        data.workouts.lazy.filter { $0.kind == .strength }.map { $0.exercises.filter { $0.exerciseID == exercise.id }.flatMap(\.sets).filter(\.counts) }.first { !$0.isEmpty } ?? []
    }

    func editEntry(_ id: UUID, _ change: (inout LoggedExercise) -> Void) {
        guard let index = data.active?.exercises.firstIndex(where: { $0.id == id }) else { return }
        change(&data.active!.exercises[index])
    }

    /// A fresh entry, using the last results when there are any.
    func entry(for exercise: Exercise) -> LoggedExercise {
        let target = PlanBuilder.target(for: exercise, profile: data.profile)
        let next = Progression.suggest(target, history: data.workouts, profile: data.profile, adapts: true, recoveryWeek: false, now: .now)
        let set = LoggedSet(weight: next?.weight ?? 0, reps: next?.reps ?? 0, seconds: next?.seconds ?? 0)
        return LoggedExercise(exerciseID: exercise.id, sets: (0..<target.sets).map { _ in
            LoggedSet(weight: set.weight, reps: set.reps, seconds: set.seconds)
        }, target: target)
    }

    func add(_ exercise: Exercise) {
        data.active?.exercises.append(entry(for: exercise))
    }

    func finishWorkout() {
        guard let active = data.active else { return }
        endRest()
        let finished = active.finished(at: .now)
        data.active = nil
        showsWorkout = false
        guard !finished.exercises.isEmpty else { return }
        finishUp(finished)
    }

    func discardWorkout() {
        endRest()
        data.active = nil
        showsWorkout = false
    }

    private func finishUp(_ workout: Workout) {
        data.record(workout)
        save()
        syncWatch()
        saveToHealth(workout)
        summary = WorkoutSummary(workout: workout, records: Stats.newRecords(in: workout, history: data.workouts))
    }

    func delete(_ workout: Workout) {
        data.workouts.removeAll { $0.id == workout.id }
        syncWatch()
    }

    // MARK: Rest

    func startRest(_ seconds: Int, next: String) {
        let now = Date.now
        run(RestTimer(start: now, end: now.addingTimeInterval(Double(seconds)), next: next))
        if UIAccessibility.isVoiceOverRunning {
            AccessibilityNotification.Announcement("Rest for \(Clock.spoken(seconds))").post()
        }
    }

    func extendRest(by seconds: Int) {
        guard var rest else { return }
        rest.end = max(.now, rest.end.addingTimeInterval(Double(seconds)))
        run(rest)
    }

    private func run(_ timer: RestTimer) {
        rest = timer
        Reminders.scheduleRestEnd(at: timer.end, next: timer.next)
        LiveTimer.show(title: data.active?.title ?? "Rest", .init(phase: .rest, exercise: timer.next, start: timer.start, end: timer.end, isCore: false))
        restTask?.cancel()
        restTask = Task {
            try? await Task.sleep(for: .seconds(max(0, timer.end.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            // Late means the app was suspended, and the notification has already told them.
            if Date.now.timeIntervalSince(timer.end) < 2 {
                Cues.shared.restOver(next: timer.next)
            }
            endRest()
        }
    }

    func endRest() {
        guard rest != nil else { return }
        restTask?.cancel()
        rest = nil
        Reminders.cancelRestEnd()
        LiveTimer.endAll()
    }

    // MARK: Core sessions

    func startCore(_ routine: CoreRoutine) {
        guard core == nil else { return }
        endRest()
        core = CoreSession(routine: routine, settings: data.settings)
        core?.begin()
    }

    /// Ends the session, keeping whatever was finished.
    func finishCore() {
        guard let session = core else { return }
        let workout = session.end()
        core = nil
        if let workout { finishUp(workout) }
    }

    func discardCore() {
        _ = core?.end()
        core = nil
    }

    private func handle(_ action: TimerAction) {
        switch action {
        case .extendRest: extendRest(by: 15)
        case .skipRest: endRest()
        case .togglePause: core?.togglePause()
        }
    }

    // MARK: Other devices and services

    func syncWatch() {
        PhoneLink.shared.send(WatchContext(unit: data.profile.unit, next: nextWorkout, routines: data.allRoutines, haptics: data.settings.haptics))
    }

    private func receive(_ workout: Workout) {
        let isNew = !data.workouts.contains { $0.id == workout.id }
        data.record(workout)
        save()
        syncWatch()
        if isNew { saveToHealth(workout) }
    }

    private func saveToHealth(_ workout: Workout) {
        guard data.settings.healthSync, !workout.inHealth else { return }
        Task {
            guard await Health.save(workout) else { return }
            if let index = data.workouts.firstIndex(where: { $0.id == workout.id }) { data.workouts[index].inHealth = true }
        }
    }
}
