import Foundation

public enum Goal: String, Codable, CaseIterable, Sendable, Identifiable {
    case strength, muscle, fitness
    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .strength: "Get stronger"
        case .muscle: "Build muscle"
        case .fitness: "Stay fit"
        }
    }
    public var detail: String {
        switch self {
        case .strength: "Heavier sets, fewer reps, longer rests"
        case .muscle: "Moderate weights and more total sets"
        case .fitness: "Shorter sessions, higher reps, short rests"
        }
    }
    public var symbol: String {
        switch self {
        case .strength: "bolt.fill"
        case .muscle: "figure.strengthtraining.traditional"
        case .fitness: "heart.fill"
        }
    }
}

public enum Experience: String, Codable, CaseIterable, Sendable, Identifiable {
    case beginner, intermediate, advanced
    public var id: String { rawValue }
    public var name: String { rawValue.capitalized }
    public var detail: String {
        switch self {
        case .beginner: "New to lifting, or back after a long break"
        case .intermediate: "Lifting regularly for six months or more"
        case .advanced: "Several years of steady training"
        }
    }
    var maxDifficulty: Int { self == .beginner ? 2 : 3 }
}

public enum WeightUnit: String, Codable, CaseIterable, Sendable, Identifiable {
    case kg, lb
    public var id: String { rawValue }
    public var symbol: String { rawValue }
    public var spoken: String { self == .kg ? "kilograms" : "pounds" }
    static let poundsPerKilogram = 2.2046226218
    public func fromKilograms(_ kg: Double) -> Double { self == .kg ? kg : kg * Self.poundsPerKilogram }
    public func toKilograms(_ value: Double) -> Double { self == .kg ? value : value / Self.poundsPerKilogram }

    /// The step used by plus and minus buttons, in this unit.
    public func step(for exercise: Exercise) -> Double {
        guard self == .lb else { return max(exercise.increment, 0.5) }
        return exercise.increment >= 2 ? 5 : 2.5
    }

    /// "82.5" or "80"; never more than one decimal, except quarter plates.
    public func format(kilograms: Double) -> String {
        let hundredths = (fromKilograms(kilograms) * 100).rounded() / 100
        // Conversions leave noise such as 134.99; snap to the nearest quarter when very close.
        let quarter = (hundredths * 4).rounded() / 4
        let value = abs(quarter - hundredths) < 0.03 ? quarter : (hundredths * 10).rounded() / 10
        return value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }
}

public struct Profile: Codable, Hashable, Sendable {
    public var goal: Goal
    public var experience: Experience
    public var daysPerWeek: Int
    public var equipment: Set<Equipment>
    public var unit: WeightUnit
    /// Exercises the person's gym cannot do, even though it has that kind of equipment.
    public var unavailable: Set<String>?

    public init(goal: Goal = .muscle, experience: Experience = .beginner, daysPerWeek: Int = 3,
                equipment: Set<Equipment> = Set(Equipment.allCases), unit: WeightUnit = .kg) {
        self.goal = goal; self.experience = experience; self.daysPerWeek = daysPerWeek
        self.equipment = equipment; self.unit = unit
    }
}

// MARK: - Logging

public struct LoggedSet: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var weight: Double   // kilograms, 0 when unloaded
    public var reps: Int
    public var seconds: Int
    public var isDone: Bool
    public var isWarmup: Bool

    public init(id: UUID = UUID(), weight: Double = 0, reps: Int = 0, seconds: Int = 0, isDone: Bool = false, isWarmup: Bool = false) {
        self.id = id; self.weight = weight; self.reps = reps; self.seconds = seconds
        self.isDone = isDone; self.isWarmup = isWarmup
    }

    /// A completed set that counts toward records and volume.
    public var counts: Bool { isDone && !isWarmup }
}

public struct LoggedExercise: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var exerciseID: String
    public var sets: [LoggedSet]
    /// The plan's target when this was performed; nil for exercises added by hand.
    public var target: PlannedExercise?
    public var note: String

    public init(id: UUID = UUID(), exerciseID: String, sets: [LoggedSet], target: PlannedExercise? = nil, note: String = "") {
        self.id = id; self.exerciseID = exerciseID; self.sets = sets; self.target = target; self.note = note
    }

    public var exercise: Exercise? { ExerciseLibrary[exerciseID] }
    public var isComplete: Bool { !sets.isEmpty && sets.allSatisfy(\.isDone) }
    public var nextSetIndex: Int? { sets.firstIndex { !$0.isDone } }
}

public struct Workout: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case strength, core }

    public var id: UUID
    public var title: String
    public var kind: Kind
    public var start: Date
    public var end: Date?
    public var exercises: [LoggedExercise]
    /// Set when this workout came from a plan, so the plan can advance.
    public var planID: UUID?
    public var dayID: UUID?
    /// True once a matching workout exists in Apple Health.
    public var inHealth: Bool

    public init(id: UUID = UUID(), title: String, kind: Kind = .strength, start: Date, end: Date? = nil,
                exercises: [LoggedExercise] = [], planID: UUID? = nil, dayID: UUID? = nil, inHealth: Bool = false) {
        self.id = id; self.title = title; self.kind = kind; self.start = start; self.end = end
        self.exercises = exercises; self.planID = planID; self.dayID = dayID; self.inHealth = inHealth
    }

    public var duration: TimeInterval { max(0, (end ?? start).timeIntervalSince(start)) }
    public var doneSets: Int { exercises.reduce(0) { $0 + $1.sets.count(where: \.isDone) } }
    public var totalSets: Int { exercises.reduce(0) { $0 + $1.sets.count } }
    /// Load times reps, in kilograms.
    public var volume: Double {
        exercises.flatMap(\.sets).filter(\.counts).reduce(0) { $0 + $1.weight * Double($1.reps) }
    }

    /// What gets saved: completed sets only, empty exercises dropped.
    public func finished(at date: Date) -> Workout {
        var copy = self
        copy.end = max(date, start)
        copy.exercises = exercises.compactMap { entry in
            var entry = entry
            entry.sets.removeAll { !$0.isDone }
            return entry.sets.isEmpty ? nil : entry
        }
        return copy
    }
}

// MARK: - Plans

public struct PlannedExercise: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var exerciseID: String
    public var sets: Int
    /// Rep range, or seconds range for timed exercises.
    public var low: Int
    public var high: Int
    public var rest: Int
    /// Neighbours in a day that share this value are done back to back, resting only after the last one.
    public var superset: UUID?
    /// Exercises that take turns with this one, so each workout uses whichever was done longest ago.
    public var alternates: [String]?

    public init(id: UUID = UUID(), exerciseID: String, sets: Int, low: Int, high: Int, rest: Int, superset: UUID? = nil, alternates: [String]? = nil) {
        self.superset = superset; self.alternates = alternates
        self.id = id; self.exerciseID = exerciseID; self.sets = sets
        self.low = min(low, high); self.high = max(low, high); self.rest = rest
    }

    public var exercise: Exercise? { ExerciseLibrary[exerciseID] }

    /// Every exercise this slot can use, this one first.
    public var options: [String] { [exerciseID] + (alternates ?? []).filter { $0 != exerciseID } }

    /// The same slot with another of its options chosen.
    public func choosing(_ id: String) -> PlannedExercise {
        var copy = self
        copy.exerciseID = id
        copy.alternates = alternates == nil ? nil : options.filter { $0 != id }
        return copy
    }

    /// "3 × 8–12" or "3 × 30–45 s"
    public var summary: String {
        let range = low == high ? "\(low)" : "\(low)–\(high)"
        return "\(sets) × \(range)" + (exercise?.measure == .time ? " s" : "")
    }

    /// The same information phrased for VoiceOver.
    public var spoken: String {
        let range = low == high ? "\(low)" : "\(low) to \(high)"
        let unit = exercise?.measure == .time ? "seconds" : "reps"
        return "\(sets) \(sets == 1 ? "set" : "sets") of \(range) \(unit)" + (exercise?.perSide == true ? " per side" : "")
    }
}

public struct PlanDay: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var exercises: [PlannedExercise]
    public init(id: UUID = UUID(), name: String, exercises: [PlannedExercise]) {
        self.id = id; self.name = name; self.exercises = exercises
    }

    public var muscles: [MuscleGroup] {
        var seen: [MuscleGroup] = []
        for muscle in exercises.compactMap({ $0.exercise?.primary }) where !seen.contains(muscle) { seen.append(muscle) }
        return seen
    }

    /// Working time plus rest, rounded to five minutes.
    public var estimatedMinutes: Int {
        let seconds = exercises.indices.reduce(0) { total, index in
            let item = exercises[index]
            return total + item.sets * ((isLinkedToNext(index) ? 0 : item.rest) + 40) + 60
        }
        return max(5, Int((Double(seconds) / 300).rounded()) * 5)
    }

    /// Whether the exercise at this position is a superset with the one after it.
    public func isLinkedToNext(_ index: Int) -> Bool {
        guard exercises.indices.contains(index + 1), let group = exercises[index].superset else { return false }
        return exercises[index + 1].superset == group
    }

    public func isInSuperset(_ index: Int) -> Bool { isLinkedToNext(index) || (index > 0 && isLinkedToNext(index - 1)) }

    public mutating func setLinkedToNext(_ index: Int, _ linked: Bool) {
        guard exercises.indices.contains(index + 1), linked != isLinkedToNext(index) else { return }
        // The run of exercises from the next one on moves to this group, or to one of its own.
        var end = index + 1
        while isLinkedToNext(end) { end += 1 }
        let start = isInSuperset(index) ? exercises[index].superset : nil
        let group = linked ? start ?? UUID() : UUID()
        if linked { exercises[index].superset = group }
        for position in (index + 1)...end { exercises[position].superset = group }
    }
}

public struct Plan: Codable, Hashable, Identifiable, Sendable {
    public enum Source: String, Codable, Sendable { case adaptive, program, coach, custom }

    public var id: UUID
    public var name: String
    public var detail: String
    public var source: Source
    /// 0 means the plan repeats until the person changes it.
    public var weeks: Int
    public var days: [PlanDay]
    /// Whether targets move with logged results. Fixed programs keep their written sets and reps.
    public var adapts: Bool
    /// Number of plan workouts finished; drives which day is next.
    public var completed: Int

    public init(id: UUID = UUID(), name: String, detail: String, source: Source, weeks: Int, days: [PlanDay], adapts: Bool, completed: Int = 0) {
        self.id = id; self.name = name; self.detail = detail; self.source = source
        self.weeks = weeks; self.days = days; self.adapts = adapts; self.completed = completed
    }

    public var isOngoing: Bool { weeks == 0 }
    public var totalWorkouts: Int { weeks * days.count }
    public var isFinished: Bool { totalWorkouts > 0 && completed >= totalWorkouts }
    /// 1-based, capped at the last week.
    public var currentWeek: Int { days.isEmpty ? 1 : min(isOngoing ? .max : weeks, completed / days.count + 1) }
    public var weekText: String { isOngoing ? "Week \(currentWeek)" : "Week \(currentWeek) of \(weeks)" }
    public var nextDay: PlanDay? { days.isEmpty ? nil : days[completed % days.count] }
    public var progress: Double { totalWorkouts == 0 ? 0 : min(1, Double(completed) / Double(totalWorkouts)) }
    /// Every fourth week is lighter so the body can recover.
    public var isRecoveryWeek: Bool { adapts && !isOngoing && !isFinished && currentWeek.isMultiple(of: 4) }

    /// Changes the days while keeping the same workout up next, when it is still there.
    public mutating func setDays(_ new: [PlanDay]) {
        let next = nextDay?.id, round = days.isEmpty ? 0 : completed / days.count, position = days.isEmpty ? 0 : completed % days.count
        days = new
        completed = new.isEmpty ? 0 : round * new.count + (new.firstIndex { $0.id == next } ?? min(position, new.count - 1))
    }
}
