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

    /// Newest first, working sets only.
    static func performances(of id: String, in history: [Workout]) -> [Performance] {
        history.sorted { $0.start > $1.start }.compactMap { workout in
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
                return make(0, target.low, .first, "First time: stop while you still have a little left.")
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
        let entries = day.exercises.compactMap { target -> LoggedExercise? in
            guard let next = Progression.suggest(target, history: history, profile: profile, adapts: plan.adapts,
                                                 recoveryWeek: plan.isRecoveryWeek, now: now) else { return nil }
            let sets = (0..<next.sets).map { _ in LoggedSet(weight: next.weight, reps: next.reps, seconds: next.seconds) }
            return LoggedExercise(exerciseID: target.exerciseID, sets: sets, target: target)
        }
        return Workout(title: day.name, start: now, exercises: entries, planID: plan.id, dayID: day.id)
    }
}
