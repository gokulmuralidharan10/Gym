import Foundation

public enum Appearance: String, Codable, CaseIterable, Sendable, Identifiable {
    case system, light, dark
    public var id: String { rawValue }
    public var name: String { self == .system ? "Match iPhone" : rawValue.capitalized }
}

public struct AppSettings: Codable, Hashable, Sendable {
    /// Dark by default: easier on the eyes in a gym, and the look the app is designed around.
    public var appearance: Appearance = .dark
    public var sounds = true
    public var voice = true
    public var haptics = true
    public var autoRest = true
    public var keepAwake = true
    public var healthSync = false

    public init() {}

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let base = AppSettings()
        appearance = try c.decodeIfPresent(Appearance.self, forKey: .appearance) ?? base.appearance
        sounds = try c.decodeIfPresent(Bool.self, forKey: .sounds) ?? base.sounds
        voice = try c.decodeIfPresent(Bool.self, forKey: .voice) ?? base.voice
        haptics = try c.decodeIfPresent(Bool.self, forKey: .haptics) ?? base.haptics
        autoRest = try c.decodeIfPresent(Bool.self, forKey: .autoRest) ?? base.autoRest
        keepAwake = try c.decodeIfPresent(Bool.self, forKey: .keepAwake) ?? base.keepAwake
        healthSync = try c.decodeIfPresent(Bool.self, forKey: .healthSync) ?? base.healthSync
    }
}

/// Everything the app remembers.
public struct AppData: Codable, Hashable, Sendable {
    public var onboarded = false
    public var profile = Profile()
    public var settings = AppSettings()
    public var plan: Plan?
    /// Finished workouts, newest first.
    public var workouts: [Workout] = []
    /// The workout in progress, kept so a crash or restart loses nothing.
    public var active: Workout?
    public var routines: [CoreRoutine] = []
    /// Exercises the person added.
    public var customExercises: [Exercise] = []
    /// Added exercises that were deleted. They leave the lists but keep their name in past workouts.
    public var hiddenExercises: Set<String> = []
    /// Plans to come back to: the person's own, and any other plan they started.
    public var savedPlans: [Plan] = []
    public var gym: Gym?
    /// Plan tips the person does not want to see again.
    public var hiddenTips: Set<String> = []

    public init() {}

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        onboarded = try c.decodeIfPresent(Bool.self, forKey: .onboarded) ?? false
        profile = try c.decodeIfPresent(Profile.self, forKey: .profile) ?? Profile()
        settings = try c.decodeIfPresent(AppSettings.self, forKey: .settings) ?? AppSettings()
        plan = try c.decodeIfPresent(Plan.self, forKey: .plan)
        workouts = try c.decodeIfPresent([Workout].self, forKey: .workouts) ?? []
        active = try c.decodeIfPresent(Workout.self, forKey: .active)
        routines = try c.decodeIfPresent([CoreRoutine].self, forKey: .routines) ?? []
        customExercises = try c.decodeIfPresent([Exercise].self, forKey: .customExercises) ?? []
        hiddenExercises = try c.decodeIfPresent(Set<String>.self, forKey: .hiddenExercises) ?? []
        savedPlans = try c.decodeIfPresent([Plan].self, forKey: .savedPlans) ?? []
        gym = try c.decodeIfPresent(Gym.self, forKey: .gym)
        hiddenTips = try c.decodeIfPresent(Set<String>.self, forKey: .hiddenTips) ?? []
    }

    /// The person's own exercises that can still be picked, by name.
    public var myExercises: [Exercise] {
        customExercises.filter { !hiddenExercises.contains($0.id) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Adds an exercise, or updates it when it was added before.
    public mutating func save(_ exercise: Exercise) {
        if let index = customExercises.firstIndex(where: { $0.id == exercise.id }) { customExercises[index] = exercise } else { customExercises.append(exercise) }
    }

    public var planTips: [PlanTip] {
        guard let plan else { return [] }
        return PlanReview.tips(for: plan, history: workouts, profile: profile, gym: gym).filter { !hiddenTips.contains($0.id) }
    }

    /// A copy that is safe to share: the gym entry code stays on the phone.
    public var forExport: AppData {
        var copy = self
        copy.gym?.pass = nil
        return copy
    }

    /// Whether switching away from a plan keeps it. A ready-made plan is worth keeping once it has been started,
    /// while one the person made, or got from the coach, cannot be picked from a list again.
    public static func keeps(_ plan: Plan) -> Bool {
        plan.source == .custom || (!plan.isFinished && (plan.source == .coach || plan.completed > 0))
    }

    /// Switches plan. The old one keeps its place, so the person can carry on from the same week.
    public mutating func follow(_ new: Plan) {
        if let old = plan, old.id != new.id, Self.keeps(old) {
            savedPlans.removeAll { $0.id == old.id }
            savedPlans.insert(old, at: 0)
        }
        savedPlans.removeAll { $0.id == new.id }
        plan = new
    }

    public var allRoutines: [CoreRoutine] { routines + CoreRoutine.builtIn }

    /// Saves a finished workout once, and moves the plan on when it was the plan's next day.
    /// Safe to call twice with the same workout, which happens when Apple Watch resends.
    public mutating func record(_ workout: Workout) {
        guard !workout.exercises.isEmpty, !workouts.contains(where: { $0.id == workout.id }) else { return }
        workouts.append(workout)
        workouts.sort { $0.start > $1.start }
        guard let planID = workout.planID else { return }
        if plan?.id == planID {
            if plan?.isFinished == false { plan?.completed += 1 }
        } else if let index = savedPlans.firstIndex(where: { $0.id == planID }), !savedPlans[index].isFinished {
            // The person switched plan during the workout.
            savedPlans[index].completed += 1
        }
    }
}

/// Saves app data as one JSON file, with the previous version kept as a backup.
public struct DataStore: Sendable {
    public let url: URL
    var backup: URL { url.appendingPathExtension("backup") }

    public init(url: URL) { self.url = url }

    public func load() -> AppData {
        for candidate in [url, backup] {
            guard let data = try? Data(contentsOf: candidate) else { continue }
            if let decoded = try? Self.decoder.decode(AppData.self, from: data) { return decoded }
            // Keep a file that cannot be read, so nothing is ever overwritten for good.
            let aside = url.deletingLastPathComponent().appendingPathComponent("unreadable-\(UUID().uuidString).json")
            try? FileManager.default.moveItem(at: candidate, to: aside)
        }
        return AppData()
    }

    public func save(_ data: AppData) throws {
        let encoded = try Self.encoder.encode(data)
        let files = FileManager.default
        try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let previous = try? Data(contentsOf: url) { try? previous.write(to: backup, options: .atomic) }
        try encoded.write(to: url, options: .atomic)
    }

    public static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
    public static var decoder: JSONDecoder { JSONDecoder() }
}

/// What iPhone sends to Apple Watch.
public struct WatchContext: Codable, Hashable, Sendable {
    public static let key = "context"
    public static let workoutKey = "workout"
    public var unit: WeightUnit
    public var next: Workout?
    public var routines: [CoreRoutine]
    public var haptics: Bool

    public init(unit: WeightUnit = .kg, next: Workout? = nil, routines: [CoreRoutine] = CoreRoutine.builtIn, haptics: Bool = true) {
        self.unit = unit; self.next = next; self.routines = routines; self.haptics = haptics
    }
}
