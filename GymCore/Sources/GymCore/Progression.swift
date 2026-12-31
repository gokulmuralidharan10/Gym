import Foundation

/// What to aim for next, and why.
public struct Suggestion: Hashable, Sendable {
    public enum Change: Sendable { case first, up, hold, down }
    public var sets: Int
    public var weight: Double   // kilograms
    public var reps: Int
    public var seconds: Int
    public var change: Change
    public var reason: String
}

public enum Progression {
    /// After a break this long, start a little lighter.
    static let layoff: TimeInterval = 21 * 86_400

    /// - Parameter history: finished workouts, in any order.
    public static func suggest(_ target: PlannedExercise, history: [Workout], profile: Profile,
                               adapts: Bool, recoveryWeek: Bool, now: Date) -> Suggestion? {
        guard let exercise = target.exercise else { return nil }
        let past = performances(of: exercise.id, in: history)
        var result = base(target, exercise: exercise, past: past, profile: profile, adapts: adapts, now: now)
        if recoveryWeek && result.change != .first {
            result.sets = max(1, target.sets - 1)
            result.weight = round(result.weight * 0.9, exercise, profile.unit)
            result.reps = exercise.measure == .time ? 0 : target.low
            result.seconds = exercise.measure == .time ? target.low : 0
            result.change = .down
            result.reason = "Recovery week: lighter and shorter on purpose."
        }
        return result
    }

    struct Performance { let date: Date; let sets: [LoggedSet] }

    /// Newest first, working sets only. The ab timer sets its own length, so its sessions say nothing about the next target.
    static func performances(of id: String, in history: [Workout]) -> [Performance] {
        history.filter { $0.kind == .strength }.sorted { $0.start > $1.start }.compactMap { workout in
            let sets = workout.exercises.filter { $0.exerciseID == id }.flatMap(\.sets).filter(\.counts)
            return sets.isEmpty ? nil : Performance(date: workout.start, sets: sets)
        }
    }

    private static func base(_ target: PlannedExercise, exercise: Exercise, past: [Performance],
                             profile: Profile, adapts: Bool, now: Date) -> Suggestion {
        func make(_ weight: Double, _ amount: Int, _ change: Suggestion.Change, _ reason: String) -> Suggestion {
            let timed = exercise.measure == .time
            return Suggestion(sets: target.sets, weight: weight, reps: timed ? 0 : amount, seconds: timed ? amount : 0, change: change, reason: reason)
        }

        guard let last = past.first else {
            guard let start = exercise.startWeight else {
                return make(0, target.low, .first, "First time: " + (exercise.measure == .weightReps ? "enter the weight you use, and it will be filled in next time." : "stop while you still have a little left."))
            }
            let scale = switch profile.experience { case .beginner: 1.0; case .intermediate: 1.5; case .advanced: 2.0 }
            return make(round(start * scale, exercise, profile.unit), target.low, .first,
                        "First time: this is only a guess, so adjust it until it feels right.")
        }

        let top = last.sets.map(\.weight).max() ?? 0

        guard adapts else {
            return make(top, target.low, .hold, "Same weight as last time. Add more when every set feels solid.")
        }

        switch exercise.measure {
        case .time:
            let shortest = last.sets.map(\.seconds).min() ?? target.low
            if last.sets.count >= target.sets && shortest >= target.low {
                return make(0, shortest + 5, .up, "You held every set, so add 5 seconds.")
            }
            return make(0, target.low, .hold, "Build up to \(target.low) seconds on every set.")

        case .reps:
            let fewest = last.sets.map(\.reps).min() ?? target.low
            if last.sets.count >= target.sets && fewest >= target.low {
                return make(0, fewest + 1, .up, "You finished every set, so try one more rep.")
            }
            return make(0, target.low, .hold, "Build up to \(target.low) reps on every set.")

        case .weightReps:
            if now.timeIntervalSince(last.date) > layoff {
                return make(round(top * 0.9, exercise, profile.unit), target.low, .down, "It has been a few weeks, so ease back in.")
            }
            let topSets = last.sets.filter { $0.weight >= top - 0.01 }
            let fewest = topSets.map(\.reps).min() ?? 0
            if topSets.count >= target.sets && fewest >= target.high {
                let step = profile.unit.step(for: exercise)
                let next = profile.unit.toKilograms(profile.unit.fromKilograms(top) + step)
                return make(next, target.low, .up, "You hit \(target.high) reps on every set, so add \(step.formatted()) \(profile.unit.symbol).")
            }
            if missed(last, target), let before = past.dropFirst().first, missed(before, target),
               abs((before.sets.map(\.weight).max() ?? 0) - top) < 0.01 {
                return make(round(top * 0.9, exercise, profile.unit), target.low, .down, "This weight has been a grind twice in a row. Drop 10% and build back up.")
            }
            let aim = min(target.high, max(target.low, fewest + 1))
            return make(top, aim, .hold, "Keep the weight and aim for \(aim) reps on every set.")
        }
    }

    private static func missed(_ performance: Performance, _ target: PlannedExercise) -> Bool {
        let top = performance.sets.map(\.weight).max() ?? 0
        return performance.sets.contains { $0.weight >= top - 0.01 && $0.reps < target.low }
    }

    /// Rounds to a load that can actually be set up in the person's unit.
    static func round(_ kilograms: Double, _ exercise: Exercise, _ unit: WeightUnit) -> Double {
        let step = unit.step(for: exercise)
        let value = (unit.fromKilograms(kilograms) / step).rounded() * step
        let bar: Double = exercise.needs.contains(.barbell) ? (unit == .kg ? 20 : 45) : step
        return unit.toKilograms(max(value, bar))
    }
}

extension Workout {
    /// Turns a plan day into a workout with every set pre-filled from the last results.
    public static func from(_ day: PlanDay, plan: Plan, history: [Workout], profile: Profile, now: Date) -> Workout {
        let entries = Rotation.resolve(day.exercises, history: history).compactMap {
            LoggedExercise.from($0, history: history, profile: profile, adapts: plan.adapts, recoveryWeek: plan.isRecoveryWeek, now: now)
        }
        return Workout(title: day.name, start: now, exercises: entries, planID: plan.id, dayID: day.id)
    }

    /// Positions done back to back with this one, itself included.
    public func superset(at index: Int) -> ClosedRange<Int> {
        guard let group = exercises[index].target?.superset else { return index...index }
        var low = index, high = index
        while low > 0, exercises[low - 1].target?.superset == group { low -= 1 }
        while high + 1 < exercises.count, exercises[high + 1].target?.superset == group { high += 1 }
        return low...high
    }

    /// Where to go after logging a set of this exercise, and whether to rest first. Nil when everything is done.
    public func next(after id: UUID) -> (id: UUID, rests: Bool)? {
        guard let index = exercises.firstIndex(where: { $0.id == id }) else { return nil }
        func done(_ i: Int) -> Int { exercises[i].sets.count(where: \.isDone) }
        let group = superset(at: index)
        // The partner that is a set behind comes straight away.
        if let partner = group.first(where: { $0 > index && !exercises[$0].isComplete && done($0) < done(index) }) {
            return (exercises[partner].id, false)
        }
        if let behind = group.filter({ !exercises[$0].isComplete }).min(by: { (done($0), $0) < (done($1), $1) }) {
            return (exercises[behind].id, true)
        }
        let order = Array(exercises[(group.upperBound + 1)...]) + Array(exercises[..<group.lowerBound])
        return order.first { !$0.isComplete }.map { ($0.id, true) }
    }

    /// Uses another option for a slot that has several. When a later slot already had it, the two trade places.
    public mutating func choose(_ option: String, for id: UUID, history: [Workout], profile: Profile, adapts: Bool, recoveryWeek: Bool, now: Date) {
        guard let index = exercises.firstIndex(where: { $0.id == id }), exercises[index].doneSets == 0,
              let target = exercises[index].target, target.options.contains(option), option != target.exerciseID else { return }
        func fill(_ position: Int, _ target: PlannedExercise) {
            guard var fresh = LoggedExercise.from(target, history: history, profile: profile, adapts: adapts, recoveryWeek: recoveryWeek, now: now) else { return }
            fresh.id = exercises[position].id
            fresh.note = exercises[position].note
            exercises[position] = fresh
        }
        let old = target.exerciseID
        if let other = exercises.firstIndex(where: { $0.exerciseID == option && $0.doneSets == 0 && $0.target?.options.contains(old) == true }),
           let traded = exercises[other].target?.choosing(old) { fill(other, traded) }
        fill(index, target.choosing(option))
    }
}

extension LoggedExercise {
    public var doneSets: Int { sets.count(where: \.isDone) }

    /// Every set pre-filled from the last results.
    static func from(_ target: PlannedExercise, history: [Workout], profile: Profile, adapts: Bool, recoveryWeek: Bool, now: Date) -> LoggedExercise? {
        guard let next = Progression.suggest(target, history: history, profile: profile, adapts: adapts, recoveryWeek: recoveryWeek, now: now) else { return nil }
        let sets = (0..<next.sets).map { _ in LoggedSet(weight: next.weight, reps: next.reps, seconds: next.seconds) }
        return LoggedExercise(exerciseID: target.exerciseID, sets: sets, target: target)
    }
}

/// Picks which exercise to use in slots where several take turns.
enum Rotation {
    static func resolve(_ slots: [PlannedExercise], history: [Workout]) -> [PlannedExercise] {
        // Later in a workout counts as more recent, so two slots sharing options stay evenly spread.
        var last: [String: (Date, Int)] = [:]
        for workout in history {
            for (position, entry) in workout.exercises.enumerated() where (last[entry.exerciseID] ?? (.distantPast, 0)) < (workout.start, position) {
                last[entry.exerciseID] = (workout.start, position)
            }
        }
        var taken = Set(slots.filter { $0.options.count == 1 }.map(\.exerciseID))
        return slots.map { slot in
            guard slot.options.count > 1 else { return slot }
            let known = slot.options.filter { ExerciseLibrary[$0] != nil }
            let free = known.filter { !taken.contains($0) }
            let pick = (free.isEmpty ? known : free).enumerated().min {
                let a = last[$0.element] ?? (.distantPast, 0), b = last[$1.element] ?? (.distantPast, 0)
                return a == b ? $0.offset < $1.offset : a < b
            }?.element ?? slot.exerciseID
            taken.insert(pick)
            return slot.choosing(pick)
        }
    }
}
