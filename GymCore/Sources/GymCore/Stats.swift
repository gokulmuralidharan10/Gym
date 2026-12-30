import Foundation

public enum Stats {
    /// Estimated one-rep max (Epley). Only trusted for 12 reps or fewer.
    public static func oneRepMax(weight: Double, reps: Int) -> Double? {
        guard weight > 0, (1...12).contains(reps) else { return nil }
        return reps == 1 ? weight : weight * (1 + Double(reps) / 30)
    }

    /// The headline number for one exercise in one workout, in the exercise's own measure.
    public static func score(_ sets: [LoggedSet], measure: Measure) -> Double? {
        let sets = sets.filter(\.counts)
        switch measure {
        case .weightReps: return sets.compactMap { oneRepMax(weight: $0.weight, reps: $0.reps) }.max()
        case .reps: return sets.map { Double($0.reps) }.filter { $0 > 0 }.max()
        case .time: return sets.map { Double($0.seconds) }.filter { $0 > 0 }.max()
        }
    }

    public struct Point: Identifiable, Hashable, Sendable {
        public let id: UUID
        public let date: Date
        public let value: Double
    }

    /// One point per workout, oldest first.
    public static func trend(for exercise: Exercise, in history: [Workout]) -> [Point] {
        history.compactMap { workout in
            let sets = workout.exercises.filter { $0.exerciseID == exercise.id }.flatMap(\.sets)
            return score(sets, measure: exercise.measure).map { Point(id: workout.id, date: workout.start, value: $0) }
        }.sorted { $0.date < $1.date }
    }

    public struct Record: Identifiable, Hashable, Sendable {
        public let exercise: Exercise
        public let set: LoggedSet
        public let date: Date
        public let value: Double
        public var id: String { exercise.id }
    }

    /// Best performance per exercise, most recent first. Timed core sessions set their own length, so they are left out.
    public static func records(in history: [Workout]) -> [Record] {
        var best: [String: Record] = [:]
        for workout in history.sorted(by: { $0.start < $1.start }) where workout.kind == .strength {
            for entry in workout.exercises {
                guard let exercise = entry.exercise else { continue }
                for set in entry.sets {
                    guard let value = score([set], measure: exercise.measure) else { continue }
                    if value > (best[exercise.id]?.value ?? 0) + 0.001 {
                        best[exercise.id] = Record(exercise: exercise, set: set, date: workout.start, value: value)
                    }
                }
            }
        }
        return best.values.sorted { ($0.date, $1.exercise.name) > ($1.date, $0.exercise.name) }
    }

    /// Records that `workout` broke. A first attempt is a baseline, not a record.
    public static func newRecords(in workout: Workout, history: [Workout]) -> [Record] {
        let before = Dictionary(uniqueKeysWithValues: records(in: history.filter { $0.id != workout.id && $0.start < workout.start }).map { ($0.id, $0.value) })
        return records(in: [workout]).filter { record in
            before[record.id].map { record.value > $0 + 0.001 } ?? false
        }
    }

    public struct Week: Identifiable, Hashable, Sendable {
        public let start: Date
        public let volume: Double
        public let workouts: Int
        public let minutes: Int
        public var id: Date { start }
    }

    /// The last `count` calendar weeks, oldest first, including empty ones.
    public static func weeks(_ count: Int, in history: [Workout], now: Date, calendar: Calendar) -> [Week] {
        guard let current = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return [] }
        return (0..<count).reversed().compactMap { offset in
            guard let start = calendar.date(byAdding: .weekOfYear, value: -offset, to: current),
                  let end = calendar.date(byAdding: .weekOfYear, value: 1, to: start) else { return nil }
            let inWeek = history.filter { $0.start >= start && $0.start < end }
            return Week(start: start, volume: inWeek.reduce(0) { $0 + $1.volume }, workouts: inWeek.count,
                        minutes: Int(inWeek.reduce(0) { $0 + $1.duration } / 60))
        }
    }

    /// Weeks in a row with at least one workout. An empty current week does not break the streak yet.
    public static func weekStreak(in history: [Workout], now: Date, calendar: Calendar) -> Int {
        let active = Set(history.compactMap { calendar.dateInterval(of: .weekOfYear, for: $0.start)?.start })
        guard var week = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return 0 }
        func previous(_ date: Date) -> Date? { calendar.date(byAdding: .weekOfYear, value: -1, to: date) }
        if !active.contains(week) {
            guard let last = previous(week) else { return 0 }
            week = last
        }
        var streak = 0
        while active.contains(week) {
            streak += 1
            guard let last = previous(week) else { break }
            week = last
        }
        return streak
    }

    /// Completed sets per muscle since a date, largest first. Only the main muscle is counted.
    public static func setsPerMuscle(in history: [Workout], since: Date) -> [(muscle: MuscleGroup, sets: Int)] {
        var counts: [MuscleGroup: Int] = [:]
        for entry in history.filter({ $0.start >= since }).flatMap(\.exercises) {
            guard let muscle = entry.exercise?.primary else { continue }
            counts[muscle, default: 0] += entry.sets.count(where: \.counts)
        }
        return MuscleGroup.allCases.compactMap { muscle in
            counts[muscle].flatMap { $0 > 0 ? (muscle, $0) : nil }
        }.sorted { $0.1 > $1.1 }
    }
}
