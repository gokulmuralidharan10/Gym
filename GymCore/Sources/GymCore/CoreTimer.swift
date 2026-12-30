import Foundation

public struct CoreStep: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var exerciseID: String
    public var work: Int
    public var rest: Int
    public init(id: UUID = UUID(), exerciseID: String, work: Int, rest: Int) {
        self.id = id; self.exerciseID = exerciseID; self.work = work; self.rest = rest
    }
    public var exercise: Exercise? { ExerciseLibrary[exerciseID] }
}

public struct CoreRoutine: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var detail: String
    public var steps: [CoreStep]
    public var rounds: Int
    /// Seconds between rounds, replacing the last step's rest.
    public var roundRest: Int
    public var isCustom: Bool

    public init(id: UUID = UUID(), name: String, detail: String = "", steps: [CoreStep], rounds: Int, roundRest: Int, isCustom: Bool = true) {
        self.id = id; self.name = name; self.detail = detail; self.steps = steps
        self.rounds = rounds; self.roundRest = roundRest; self.isCustom = isCustom
    }

    /// Total running time without the get-ready countdown.
    public var totalSeconds: Int {
        IntervalTimer.segments(for: self, prepare: 0).reduce(0) { $0 + $1.seconds }
    }

    public static let builtIn: [CoreRoutine] = [
        make(1, "Quick Core", "Four moves when time is short.", ["plank", "crunch", "dead-bug", "mountain-climbers"], 30, 10, 2, 20),
        make(2, "Ab Burner", "Steady work through every part of your core.",
             ["bicycle-crunch", "leg-raise", "russian-twist", "plank", "flutter-kicks"], 40, 15, 3, 45),
        make(3, "Deep Core", "Slow and controlled. Kind to your back.", ["dead-bug", "bird-dog", "side-plank", "plank"], 40, 20, 3, 30),
        make(4, "Tabata Abs", "Twenty seconds hard, ten seconds easy.",
             ["mountain-climbers", "bicycle-crunch", "flutter-kicks", "toe-touches"], 20, 10, 2, 10),
        make(5, "Plank Ladder", "Holds that build lasting strength.", ["plank", "side-plank", "hollow-hold"], 45, 15, 3, 45),
    ]

    private static func make(_ number: Int, _ name: String, _ detail: String, _ ids: [String],
                             _ work: Int, _ rest: Int, _ rounds: Int, _ roundRest: Int) -> CoreRoutine {
        // Fixed identifiers keep built-in routines the same across launches and devices.
        CoreRoutine(id: UUID(uuidString: "C04E0000-0000-4000-8000-00000000000\(number)")!, name: name, detail: detail,
                    steps: ids.map { CoreStep(exerciseID: $0, work: work, rest: rest) },
                    rounds: rounds, roundRest: roundRest, isCustom: false)
    }
}

/// An interval timer worked out from dates rather than ticks, so it stays right after the app
/// has been suspended, and can be tested without waiting.
public struct IntervalTimer: Codable, Hashable, Sendable {
    public struct Segment: Codable, Hashable, Sendable {
        public enum Kind: String, Codable, Sendable { case ready, work, rest }
        public let kind: Kind
        public let exerciseID: String
        public let seconds: Int
        public let round: Int
        public var exercise: Exercise? { ExerciseLibrary[exerciseID] }
    }

    public struct Position: Hashable, Sendable {
        public let index: Int
        public let segment: Segment
        public let elapsed: Double
        public var remaining: Double { max(0, Double(segment.seconds) - elapsed) }
        public var fraction: Double { segment.seconds == 0 ? 1 : min(1, max(0, elapsed / Double(segment.seconds))) }
        /// Whole seconds to show; reaches zero only at the end.
        public var display: Int { Int(remaining.rounded(.up)) }
    }

    public let routine: CoreRoutine
    public let segments: [Segment]
    /// Running time banked before the current run.
    private var banked: Double = 0
    private var resumedAt: Date?

    public init(routine: CoreRoutine, prepare: Int = 10) {
        self.routine = routine
        segments = Self.segments(for: routine, prepare: prepare)
    }

    public static func segments(for routine: CoreRoutine, prepare: Int) -> [Segment] {
        guard let first = routine.steps.first, routine.rounds > 0 else { return [] }
        var result: [Segment] = []
        if prepare > 0 { result.append(Segment(kind: .ready, exerciseID: first.exerciseID, seconds: prepare, round: 1)) }
        for round in 1...routine.rounds {
            for (index, step) in routine.steps.enumerated() {
                result.append(Segment(kind: .work, exerciseID: step.exerciseID, seconds: step.work, round: round))
                let endsRound = index == routine.steps.count - 1
                if endsRound && round == routine.rounds { break }
                // A rest shows what is coming, so it carries the next exercise.
                let next = endsRound ? first : routine.steps[index + 1]
                let rest = endsRound ? routine.roundRest : step.rest
                if rest > 0 {
                    result.append(Segment(kind: .rest, exerciseID: next.exerciseID, seconds: rest, round: endsRound ? round + 1 : round))
                }
            }
        }
        return result.filter { $0.seconds > 0 }
    }

    public var total: Double { segments.reduce(0) { $0 + Double($1.seconds) } }
    public var isRunning: Bool { resumedAt != nil }

    public func elapsed(at now: Date) -> Double {
        min(total, banked + (resumedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0))
    }

    public func isFinished(at now: Date) -> Bool { elapsed(at: now) >= total }

    /// Nil once the routine is finished.
    public func position(at now: Date) -> Position? {
        let elapsed = elapsed(at: now)
        var start = 0.0
        for (index, segment) in segments.enumerated() {
            let end = start + Double(segment.seconds)
            if elapsed < end { return Position(index: index, segment: segment, elapsed: elapsed - start) }
            start = end
        }
        return nil
    }

    public mutating func resume(at now: Date) {
        if resumedAt == nil { resumedAt = now }
    }

    public mutating func pause(at now: Date) {
        banked = elapsed(at: now)
        resumedAt = nil
    }

    public mutating func skipForward(at now: Date) {
        guard let position = position(at: now) else { return }
        jump(to: position.index + 1, at: now)
    }

    /// Restarts the current part, or goes to the previous one when it has only just begun.
    public mutating func skipBack(at now: Date) {
        let index = position(at: now).map { $0.elapsed > 3 ? $0.index : $0.index - 1 } ?? segments.count - 1
        jump(to: max(0, index), at: now)
    }

    private mutating func jump(to index: Int, at now: Date) {
        banked = segments.prefix(index).reduce(0) { $0 + Double($1.seconds) }
        if resumedAt != nil { resumedAt = now }
    }

    /// A log entry for the work segments that were completed. Nil if none were.
    public func workout(startedAt start: Date, now: Date) -> Workout? {
        let reached = position(at: now)?.index ?? segments.count
        var entries: [LoggedExercise] = []
        for segment in segments.prefix(reached) where segment.kind == .work {
            let set = LoggedSet(seconds: segment.seconds, isDone: true)
            if let index = entries.firstIndex(where: { $0.exerciseID == segment.exerciseID }) {
                entries[index].sets.append(set)
            } else {
                entries.append(LoggedExercise(exerciseID: segment.exerciseID, sets: [set]))
            }
        }
        guard !entries.isEmpty else { return nil }
        return Workout(title: routine.name, kind: .core, start: start, end: max(now, start), exercises: entries)
    }
}
