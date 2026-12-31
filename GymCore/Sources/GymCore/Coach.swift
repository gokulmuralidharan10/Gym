import Foundation

/// A plan as proposed by the language model. Nothing here is trusted until `plan(for:)` checks it.
public struct CoachDraft: Sendable {
    public struct Item: Sendable {
        public var exerciseID: String
        public var sets: Int
        public var low: Int
        public var high: Int
        public var rest: Int
        public init(exerciseID: String, sets: Int, low: Int, high: Int, rest: Int) {
            self.exerciseID = exerciseID; self.sets = sets; self.low = low; self.high = high; self.rest = rest
        }
    }
    public struct Day: Sendable {
        public var name: String
        public var items: [Item]
        public init(name: String, items: [Item]) { self.name = name; self.items = items }
    }
    public var name: String
    public var summary: String
    public var weeks: Int
    public var days: [Day]
    public init(name: String, summary: String, weeks: Int, days: [Day]) {
        self.name = name; self.summary = summary; self.weeks = weeks; self.days = days
    }

    /// Drops unknown or unavailable exercises, removes repeats and keeps every number in a safe range.
    /// Returns nil when too little is left to be a real plan.
    public func plan(for profile: Profile) -> Plan? {
        let cleaned: [PlanDay] = days.prefix(6).compactMap { day in
            var seen: Set<String> = []
            let exercises = day.items.prefix(8).compactMap { item -> PlannedExercise? in
                guard let exercise = ExerciseLibrary[item.exerciseID], profile.canDo(exercise),
                      seen.insert(exercise.id).inserted else { return nil }
                let range = exercise.measure == .time ? 10...120 : 1...30
                return PlannedExercise(exerciseID: exercise.id, sets: item.sets.clamped(to: 1...6),
                                       low: item.low.clamped(to: range), high: item.high.clamped(to: range),
                                       rest: item.rest.clamped(to: 30...300))
            }
            guard exercises.count >= 2 else { return nil }
            let name = day.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return PlanDay(name: name.isEmpty ? "Workout" : String(name.prefix(30)), exercises: exercises)
        }
        guard !cleaned.isEmpty else { return nil }
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return Plan(name: title.isEmpty ? "Coach Plan" : String(title.prefix(40)), detail: summary, source: .coach,
                    weeks: weeks.clamped(to: 2...12), days: cleaned, adapts: true)
    }
}

public enum CoachPrompt {
    /// Compact on purpose: the on-device model has a small context window.
    public static func instructions(data: AppData, now: Date) -> String {
        let profile = data.profile
        let catalog = ExerciseLibrary.available(for: profile)
            .filter { $0.difficulty <= profile.experience.maxDifficulty }
        let grouped = MuscleGroup.allCases.compactMap { muscle -> String? in
            let ids = catalog.filter { $0.primary == muscle }.map(\.id)
            return ids.isEmpty ? nil : "\(muscle.rawValue): \(ids.joined(separator: ", "))"
        }
        return """
        You are a friendly strength coach inside a gym app. Answer in plain, short sentences.
        Do not diagnose injuries or give medical advice. If someone mentions pain or a health condition, suggest they check with a doctor or physiotherapist first.
        The person: goal is \(profile.goal.rawValue), experience is \(profile.experience.rawValue), trains \(profile.daysPerWeek) days a week.
        Current plan: \(data.plan.map { "\($0.name), \($0.weekText.lowercased()).\n" + outline($0) } ?? "none.")
        \(recent(data, now: now))
        When you write a plan, only use these exercise ids:
        \(grouped.joined(separator: "\n"))
        """
    }

    /// The days in short form, so the coach can comment on them.
    static func outline(_ plan: Plan) -> String {
        plan.days.map { "\($0.name): \($0.exercises.prefix(8).compactMap { $0.exercise?.name }.joined(separator: ", "))" }.joined(separator: "\n")
    }

    static func recent(_ data: AppData, now: Date) -> String {
        let since = now.addingTimeInterval(-14 * 86_400)
        let recent = data.workouts.filter { $0.start >= since }.prefix(4)
        guard !recent.isEmpty else { return "No workouts logged in the last two weeks." }
        let unit = data.profile.unit
        let lines = recent.map { workout in
            let lifts = workout.exercises.prefix(4).compactMap { entry -> String? in
                guard let exercise = entry.exercise, let top = entry.sets.filter(\.counts).max(by: { ($0.weight, $0.reps) < ($1.weight, $1.reps) }) else { return nil }
                return "\(exercise.name) \(top.text(measure: exercise.measure, unit: unit))"
            }
            return "\(workout.title): \(lifts.joined(separator: "; "))"
        }
        return "Recent workouts, best sets:\n" + lines.joined(separator: "\n")
    }
}

extension LoggedSet {
    /// "80 kg × 8", "12 reps" or "45 s"
    /// The ab timer logs seconds for every move, including ones normally counted in reps.
    private func shown(_ measure: Measure) -> Measure { reps == 0 && seconds > 0 ? .time : measure }

    public func text(measure: Measure, unit: WeightUnit) -> String {
        switch shown(measure) {
        case .weightReps: "\(unit.format(kilograms: weight)) \(unit.symbol) × \(reps)"
        case .reps: "\(reps) \(reps == 1 ? "rep" : "reps")"
        case .time: "\(seconds) s"
        }
    }

    public func spoken(measure: Measure, unit: WeightUnit) -> String {
        switch shown(measure) {
        case .weightReps: "\(unit.format(kilograms: weight)) \(unit.spoken), \(reps) \(reps == 1 ? "rep" : "reps")"
        case .reps: "\(reps) \(reps == 1 ? "rep" : "reps")"
        case .time: "\(seconds) seconds"
        }
    }
}

extension Comparable {
    public func clamped(to range: ClosedRange<Self>) -> Self { min(max(self, range.lowerBound), range.upperBound) }
}
