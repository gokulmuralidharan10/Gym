import Foundation

/// Builds a weekly plan from a profile: picks a split for the number of days, then fills each
/// movement slot with an exercise the person can do with the equipment they have.
public enum PlanBuilder {
    public static func build(for profile: Profile) -> Plan {
        let split = split(days: profile.daysPerWeek)
        var used: [String: Int] = [:]
        let days = split.map { name, patterns in
            PlanDay(name: name, exercises: fill(patterns, profile: profile, used: &used))
        }
        let detail = "\(profile.goal.name) with \(days.count) \(days.count == 1 ? "workout" : "workouts") a week. Weights and reps adjust to what you log."
        return Plan(name: "Your Adaptive Plan", detail: detail, source: .adaptive, weeks: 8, days: days, adapts: true)
    }

    static func legDay(for profile: Profile) -> PlanDay {
        var used: [String: Int] = [:]
        return PlanDay(name: "Legs", exercises: fill([.squat, .hinge, .legExtension, .legCurl, .calves], profile: profile, used: &used))
    }

    static func split(days: Int) -> [(String, [MovementPattern])] {
        let push: [MovementPattern] = [.horizontalPush, .verticalPush, .chestIsolation, .lateralRaise, .triceps]
        let pull: [MovementPattern] = [.verticalPull, .horizontalPull, .rearDelt, .biceps, .core]
        let legs: [MovementPattern] = [.squat, .hinge, .legExtension, .legCurl, .calves]
        let upper: [MovementPattern] = [.horizontalPush, .horizontalPull, .verticalPush, .verticalPull, .biceps, .triceps]
        let lower: [MovementPattern] = [.squat, .hinge, .lunge, .calves, .core]
        let fullA: [MovementPattern] = [.squat, .horizontalPush, .horizontalPull, .lateralRaise, .core]
        let fullB: [MovementPattern] = [.hinge, .verticalPush, .verticalPull, .biceps, .core]
        let fullC: [MovementPattern] = [.lunge, .horizontalPush, .horizontalPull, .triceps, .core]
        switch days {
        case ...1: return [("Full Body", [.squat, .horizontalPush, .horizontalPull, .hinge, .core])]
        case 2: return [("Full Body A", fullA), ("Full Body B", fullB)]
        case 3: return [("Full Body A", fullA), ("Full Body B", fullB), ("Full Body C", fullC)]
        case 4: return [("Upper A", upper), ("Lower A", lower), ("Upper B", upper), ("Lower B", lower)]
        case 5: return [("Push", push), ("Pull", pull), ("Legs", legs), ("Upper", upper), ("Lower", lower)]
        default: return [("Push A", push), ("Pull A", pull), ("Legs A", legs), ("Push B", push), ("Pull B", pull), ("Legs B", legs)]
        }
    }

    private static func fill(_ patterns: [MovementPattern], profile: Profile, used: inout [String: Int]) -> [PlannedExercise] {
        var chosen: [Exercise] = []
        for pattern in patterns {
            if let pick = pick(pattern, profile: profile, used: used, excluding: chosen) {
                chosen.append(pick)
                used[pick.id, default: 0] += 1
            }
        }
        // With little equipment some slots have no match, so top up with bodyweight work.
        let topUps: [MovementPattern] = [.squat, .horizontalPush, .horizontalPull, .lunge, .hinge, .core, .core]
        for pattern in topUps where chosen.count < 5 {
            if let pick = pick(pattern, profile: profile, used: used, excluding: chosen) {
                chosen.append(pick)
                used[pick.id, default: 0] += 1
            }
        }
        // Core work goes last so a tired trunk never limits a heavy lift.
        let ordered = chosen.filter { $0.pattern != .core } + chosen.filter { $0.pattern == .core }
        return ordered.map { target(for: $0, profile: profile) }
    }

    private static func pick(_ pattern: MovementPattern, profile: Profile, used: [String: Int], excluding: [Exercise]) -> Exercise? {
        ExerciseLibrary.available(for: profile)
            .filter { candidate in
                candidate.pattern == pattern
                    && candidate.difficulty <= profile.experience.maxDifficulty
                    && !excluding.contains { $0.id == candidate.id }
            }
            .enumerated()
            .max { a, b in
                let left = score(a.element, profile: profile, used: used), right = score(b.element, profile: profile, used: used)
                return left == right ? a.offset > b.offset : left < right
            }?.element
    }

    private static func score(_ exercise: Exercise, profile: Profile, used: [String: Int]) -> Int {
        var score = -4 * (used[exercise.id] ?? 0)
        if exercise.measure == .weightReps && exercise.pattern != .core { score += 3 }
        if profile.goal == .strength && exercise.needs.contains(.barbell) { score += 3 }
        if profile.experience == .beginner && exercise.difficulty == 1 { score += 2 }
        if profile.experience != .beginner && exercise.difficulty >= 2 { score += 1 }
        return score
    }

    /// Sets, reps and rest for an exercise, given a goal.
    public static func target(for exercise: Exercise, profile: Profile) -> PlannedExercise {
        let extra = profile.experience == .advanced ? 1 : 0
        func make(_ sets: Int, _ low: Int, _ high: Int, _ rest: Int) -> PlannedExercise {
            PlannedExercise(exerciseID: exercise.id, sets: sets, low: low, high: high, rest: rest)
        }
        switch exercise.measure {
        case .time:
            return profile.experience == .beginner ? make(3, 20, 40, 45) : make(3, 40, 60, 45)
        case .reps:
            if exercise.difficulty == 3 { return make(3, 4, 8, 120) }
            return profile.goal == .fitness ? make(3, 12, 20, 45) : make(3 + extra, 8, 15, 60)
        case .weightReps where exercise.isCompound:
            switch profile.goal {
            case .strength: return profile.experience == .beginner ? make(3, 5, 8, 150) : make(4 + extra, 4, 6, 180)
            case .muscle: return make(3 + extra, 8, 12, 90)
            case .fitness: return make(3, 10, 15, 60)
            }
        case .weightReps:
            switch profile.goal {
            case .strength: return make(3, 8, 12, 75)
            case .muscle: return make(3, 10, 15, 60)
            case .fitness: return make(2, 12, 15, 45)
            }
        }
    }
}

// MARK: - Fixed programs

public struct Program: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let detail: String
    public let level: Experience
    public let weeks: Int
    public let days: [PlanDay]

    public var needs: Set<Equipment> { Set(days.flatMap(\.exercises).compactMap(\.exercise).flatMap(\.needs)) }

    /// A fresh copy to follow, with its own identifiers.
    public func plan() -> Plan {
        let days = days.map { day in
            PlanDay(name: day.name, exercises: day.exercises.map {
                PlannedExercise(exerciseID: $0.exerciseID, sets: $0.sets, low: $0.low, high: $0.high, rest: $0.rest,
                                superset: $0.superset, alternates: $0.alternates)
            })
        }
        // Programs with no end belong to the person from the start, and move with what they log.
        if weeks == 0 { return Plan(name: name, detail: detail, source: .custom, weeks: 0, days: days, adapts: true) }
        return Plan(name: name, detail: detail, source: .program, weeks: weeks, days: days, adapts: false)
    }
}

public enum ProgramLibrary {
    public static let all: [Program] = [
        Program(id: "foundations", name: "Barbell Foundations", detail: "Learn the main lifts with five steady sets of five.",
                level: .beginner, weeks: 8, days: [
            day("Workout A", p("back-squat", 5, 5, 5, 180), p("bench-press", 5, 5, 5, 180), p("barbell-row", 5, 5, 5, 150), p("plank", 3, 30, 45, 60)),
            day("Workout B", p("back-squat", 5, 5, 5, 180), p("overhead-press", 5, 5, 5, 180), p("romanian-deadlift", 3, 8, 8, 150), p("dead-bug", 3, 8, 10, 60)),
            day("Workout C", p("back-squat", 5, 5, 5, 180), p("bench-press", 5, 5, 5, 180), p("barbell-row", 5, 5, 5, 150), p("reverse-crunch", 3, 10, 15, 60)),
        ]),
        Program(id: "ppl", name: "Push Pull Legs", detail: "Six focused days that train every muscle twice a week.",
                level: .intermediate, weeks: 8, days: [
            day("Push A", p("bench-press", 4, 5, 8, 150), p("dumbbell-shoulder-press", 3, 8, 12, 90), p("cable-fly", 3, 12, 15, 60), p("lateral-raise", 3, 12, 20, 45), p("triceps-pushdown", 3, 10, 15, 60)),
            day("Pull A", p("barbell-row", 4, 6, 8, 120), p("lat-pulldown", 3, 8, 12, 90), p("face-pull", 3, 12, 20, 60), p("dumbbell-curl", 3, 10, 15, 60)),
            day("Legs A", p("back-squat", 4, 5, 8, 180), p("dumbbell-rdl", 3, 8, 12, 90), p("leg-extension", 3, 12, 15, 60), p("leg-curl", 3, 10, 15, 60), p("machine-calf-raise", 4, 10, 15, 45)),
            day("Push B", p("overhead-press", 4, 5, 8, 150), p("dumbbell-bench", 3, 8, 12, 90), p("cable-lateral-raise", 3, 12, 15, 45), p("overhead-triceps", 3, 10, 15, 60)),
            day("Pull B", p("lat-pulldown", 4, 6, 10, 120), p("cable-row", 3, 8, 12, 90), p("rear-delt-fly", 3, 12, 20, 45), p("barbell-curl", 3, 8, 12, 60)),
            day("Legs B", p("romanian-deadlift", 4, 6, 8, 150), p("leg-press", 3, 10, 15, 120), p("bulgarian-split-squat", 3, 8, 12, 90), p("machine-calf-raise", 4, 12, 20, 45), p("cable-crunch", 3, 12, 15, 60)),
        ]),
        Program(id: "upper-split", name: "Upper Body Split", detail: "Push, pull, chest and back, then shoulders and arms. Triceps exercises take turns.",
                level: .intermediate, weeks: 0, days: [
            day("Push", p("incline-dumbbell-bench", 3, 8, 12, 90), p("dumbbell-shoulder-press", 3, 8, 12, 90), p("dumbbell-bench", 3, 8, 12, 90),
                triceps, p("leaning-cable-raise", 3, 10, 15, 60), triceps, p("machine-fly", 3, 10, 15, 60)),
            day("Pull", p("lat-pulldown", 3, 8, 12, 90), p("machine-row", 3, 8, 12, 90), curls[0], curls[1],
                p("machine-rear-delt", 3, 10, 15, 60), p("preacher-machine", 3, 10, 15, 60)),
            day("Chest and Back", p("incline-dumbbell-bench", 3, 8, 12, 90), p("dumbbell-bench", 3, 8, 12, 90), p("lat-pulldown", 3, 8, 12, 90),
                p("machine-row", 3, 8, 12, 90), p("machine-fly", 3, 10, 15, 60), p("machine-rear-delt", 3, 10, 15, 60)),
            day("Shoulders and Arms", p("dumbbell-shoulder-press", 3, 8, 12, 90), curls[0], curls[1], triceps,
                p("leaning-cable-raise", 3, 10, 15, 60), triceps, p("preacher-machine", 3, 10, 15, 60)),
        ]),
        Program(id: "upper-lower", name: "Upper Lower", detail: "Four days that balance strength and size.",
                level: .intermediate, weeks: 8, days: [
            day("Upper Strength", p("bench-press", 4, 4, 6, 180), p("barbell-row", 4, 4, 6, 150), p("overhead-press", 3, 6, 8, 120), p("lat-pulldown", 3, 8, 10, 90)),
            day("Lower Strength", p("back-squat", 4, 4, 6, 180), p("romanian-deadlift", 3, 6, 8, 150), p("leg-curl", 3, 10, 12, 60), p("plank", 3, 40, 60, 60)),
            day("Upper Volume", p("dumbbell-bench", 3, 10, 12, 90), p("cable-row", 3, 10, 12, 90), p("lateral-raise", 3, 12, 15, 45), p("dumbbell-curl", 3, 10, 15, 60), p("triceps-pushdown", 3, 10, 15, 60)),
            day("Lower Volume", p("leg-press", 4, 10, 15, 120), p("walking-lunge", 3, 10, 12, 90), p("leg-extension", 3, 12, 15, 60), p("machine-calf-raise", 4, 12, 15, 45), p("bicycle-crunch", 3, 15, 25, 45)),
        ]),
        Program(id: "dumbbell", name: "Dumbbells Only", detail: "Three full-body days with a pair of dumbbells and a bench.",
                level: .beginner, weeks: 6, days: [
            day("Day 1", p("goblet-squat", 3, 10, 12, 90), p("dumbbell-bench", 3, 8, 12, 90), p("dumbbell-row", 3, 10, 12, 60), p("lateral-raise", 2, 12, 15, 45), p("plank", 3, 20, 40, 45)),
            day("Day 2", p("dumbbell-rdl", 3, 10, 12, 90), p("dumbbell-shoulder-press", 3, 8, 12, 90), p("dumbbell-pullover", 3, 10, 12, 60), p("dumbbell-curl", 2, 12, 15, 45), p("dead-bug", 3, 8, 12, 45)),
            day("Day 3", p("walking-lunge", 3, 10, 12, 90), p("dumbbell-bench", 3, 8, 12, 90), p("dumbbell-row", 3, 10, 12, 60), p("overhead-triceps", 2, 12, 15, 45), p("bicycle-crunch", 3, 15, 20, 45)),
        ]),
        Program(id: "bodyweight", name: "No Equipment", detail: "Train anywhere with nothing but floor space.",
                level: .beginner, weeks: 6, days: [
            day("Day 1", p("bodyweight-squat", 3, 12, 20, 60), p("push-up", 3, 6, 15, 60), p("superman-pull", 3, 10, 15, 45), p("plank", 3, 20, 40, 45)),
            day("Day 2", p("reverse-lunge", 3, 8, 12, 60), p("glute-bridge", 3, 12, 20, 45), p("bird-dog", 3, 8, 12, 45), p("mountain-climbers", 3, 20, 40, 45)),
            day("Day 3", p("bodyweight-squat", 4, 15, 20, 60), p("push-up", 4, 6, 15, 60), p("calf-raise", 3, 15, 25, 45), p("dead-bug", 3, 8, 12, 45)),
        ]),
    ]

    private static let triceps = PlannedExercise(exerciseID: "cross-body-triceps", sets: 3, low: 10, high: 15, rest: 60,
                                                 alternates: ["rope-overhead-triceps", "triceps-pushdown"])
    private static let curls: [PlannedExercise] = {
        let group = UUID()
        return ["rope-hammer-curl", "reverse-cable-curl"].map { PlannedExercise(exerciseID: $0, sets: 3, low: 10, high: 15, rest: 60, superset: group) }
    }()

    private static func day(_ name: String, _ exercises: PlannedExercise...) -> PlanDay { PlanDay(name: name, exercises: exercises) }
    private static func p(_ id: String, _ sets: Int, _ low: Int, _ high: Int, _ rest: Int) -> PlannedExercise {
        PlannedExercise(exerciseID: id, sets: sets, low: low, high: high, rest: rest)
    }
}
