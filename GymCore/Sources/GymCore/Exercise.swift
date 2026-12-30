import Foundation
import Synchronization

public enum MuscleGroup: String, Codable, CaseIterable, Sendable, Identifiable {
    case chest, back, shoulders, arms, quads, hamstrings, glutes, calves, core
    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .quads: "Quads"
        default: rawValue.capitalized
        }
    }
}

/// What a person has access to. An exercise is available when everything it needs is owned.
public enum Equipment: String, Codable, CaseIterable, Sendable, Identifiable {
    case barbell, dumbbells, machines, cables, bench, pullUpBar
    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .barbell: "Barbell and rack"
        case .dumbbells: "Dumbbells"
        case .machines: "Machines"
        case .cables: "Cables"
        case .bench: "Bench"
        case .pullUpBar: "Pull-up bar"
        }
    }
    public var symbol: String {
        switch self {
        case .barbell: "figure.strengthtraining.traditional"
        case .dumbbells: "dumbbell.fill"
        case .machines: "gearshape.2.fill"
        case .cables: "cable.connector"
        case .bench: "bed.double.fill"
        case .pullUpBar: "figure.climbing"
        }
    }
}

/// How a set of this exercise is measured.
public enum Measure: String, Codable, Sendable {
    /// External load and repetitions.
    case weightReps
    /// Repetitions only.
    case reps
    /// Seconds held.
    case time
}

/// The movement a slot in a plan calls for; the builder fills slots with available exercises.
public enum MovementPattern: String, Codable, CaseIterable, Sendable {
    case squat, hinge, lunge, horizontalPush, verticalPush, horizontalPull, verticalPull
    case chestIsolation, lateralRaise, rearDelt, biceps, triceps, legExtension, legCurl, calves, core
}

public struct Exercise: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let primary: MuscleGroup
    public let secondary: [MuscleGroup]
    public let pattern: MovementPattern
    public let needs: [Equipment]
    public let measure: Measure
    /// 1 suits anyone; 3 needs practice.
    public let difficulty: Int
    /// Smallest sensible jump in load, in kilograms.
    public let increment: Double
    /// Rough starting load in kilograms for a beginner; nil when no load is used.
    public let startWeight: Double?
    /// True for one-side-at-a-time movements; reps are counted per side.
    public let perSide: Bool
    public let cues: [String]

    /// An exercise the person added. No starting weight is guessed, because nothing is known about it.
    public init(customID: String = "custom-" + UUID().uuidString, name: String, muscle: MuscleGroup, measure: Measure, perSide: Bool, tip: String) {
        let tip = tip.trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(id: customID, name: name.trimmingCharacters(in: .whitespacesAndNewlines), primary: muscle, secondary: [],
                  pattern: muscle.usualPattern, needs: [], measure: measure, difficulty: 1,
                  increment: measure == .weightReps ? 2.5 : 0, startWeight: nil, perSide: perSide, cues: tip.isEmpty ? [] : [tip])
    }

    init(id: String, name: String, primary: MuscleGroup, secondary: [MuscleGroup], pattern: MovementPattern, needs: [Equipment],
         measure: Measure, difficulty: Int, increment: Double, startWeight: Double?, perSide: Bool, cues: [String]) {
        self.id = id; self.name = name; self.primary = primary; self.secondary = secondary; self.pattern = pattern; self.needs = needs
        self.measure = measure; self.difficulty = difficulty; self.increment = increment; self.startWeight = startWeight
        self.perSide = perSide; self.cues = cues
    }

    public var isCustom: Bool { id.hasPrefix("custom-") }

    public var isCompound: Bool {
        switch pattern {
        case .squat, .hinge, .lunge, .horizontalPush, .verticalPush, .horizontalPull, .verticalPull: true
        default: false
        }
    }

    public func isAvailable(with equipment: Set<Equipment>) -> Bool {
        needs.allSatisfy(equipment.contains)
    }
}

private extension MuscleGroup {
    var usualPattern: MovementPattern {
        switch self {
        case .chest: .chestIsolation
        case .back: .horizontalPull
        case .shoulders: .lateralRaise
        case .arms: .biceps
        case .quads: .legExtension
        case .hamstrings: .legCurl
        case .glutes: .hinge
        case .calves: .calves
        case .core: .core
        }
    }
}

public enum ExerciseLibrary {
    /// The person's own exercises, so a saved identifier can be looked up from anywhere.
    private static let custom = Mutex<[String: Exercise]>([:])

    public static func setCustom(_ exercises: [Exercise]) {
        let table = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        custom.withLock { $0 = table }
    }

    public static let all: [Exercise] = [
        // MARK: Squat
        ex("back-squat", "Back Squat", .quads, [.glutes, .core], .squat, [.barbell], 2, 2.5, 30,
           "Brace before you descend.", "Knees track over your toes.", "Drive up through your whole foot."),
        ex("front-squat", "Front Squat", .quads, [.core, .glutes], .squat, [.barbell], 3, 2.5, 25,
           "Keep your elbows high.", "Stay tall through your torso.", "Sit straight down between your hips."),
        ex("goblet-squat", "Goblet Squat", .quads, [.glutes, .core], .squat, [.dumbbells], 1, 2, 10,
           "Hold the dumbbell close to your chest.", "Sit between your hips.", "Keep your heels down."),
        ex("leg-press", "Leg Press", .quads, [.glutes], .squat, [.machines], 1, 5, 50,
           "Keep your lower back on the pad.", "Lower until your knees reach about 90 degrees.", "Do not lock your knees hard."),
        ex("bodyweight-squat", "Bodyweight Squat", .quads, [.glutes], .squat, [], 1, reps: true,
           "Feet about shoulder width.", "Reach your hips back and down.", "Stand tall at the top."),
        // MARK: Hinge
        ex("deadlift", "Deadlift", .hamstrings, [.glutes, .back], .hinge, [.barbell], 3, 5, 40,
           "Bar over mid-foot.", "Take the slack out before you pull.", "Push the floor away."),
        ex("romanian-deadlift", "Romanian Deadlift", .hamstrings, [.glutes, .back], .hinge, [.barbell], 2, 2.5, 30,
           "Soft knees, hips travel back.", "Keep the bar close to your legs.", "Stop when your hamstrings are tight."),
        ex("dumbbell-rdl", "Dumbbell Romanian Deadlift", .hamstrings, [.glutes], .hinge, [.dumbbells], 1, 2, 12,
           "Slide the dumbbells down your thighs.", "Keep your back flat.", "Squeeze your glutes to stand."),
        ex("hip-thrust", "Barbell Hip Thrust", .glutes, [.hamstrings], .hinge, [.barbell, .bench], 2, 5, 40,
           "Shoulder blades on the bench.", "Chin tucked.", "Finish with your shins vertical."),
        ex("glute-bridge", "Glute Bridge", .glutes, [.hamstrings], .hinge, [], 1, reps: true,
           "Heels close to your hips.", "Lift until your body is a straight line.", "Pause at the top."),
        ex("cable-pull-through", "Cable Pull-Through", .glutes, [.hamstrings], .hinge, [.cables], 1, 2.5, 15,
           "Face away from the cable.", "Reach your hips back.", "Let your hips do the work, not your arms."),
        // MARK: Lunge
        ex("bulgarian-split-squat", "Bulgarian Split Squat", .quads, [.glutes], .lunge, [.dumbbells, .bench], 2, 2, 8, side: true,
           "Back foot on the bench.", "Drop straight down.", "Push through your front heel."),
        ex("walking-lunge", "Dumbbell Walking Lunge", .quads, [.glutes, .hamstrings], .lunge, [.dumbbells], 1, 2, 8, side: true,
           "Take a long, steady step.", "Lower your back knee gently.", "Keep your torso upright."),
        ex("reverse-lunge", "Reverse Lunge", .quads, [.glutes], .lunge, [], 1, reps: true, side: true,
           "Step straight back.", "Keep your weight on the front foot.", "Return under control."),
        // MARK: Push
        ex("bench-press", "Barbell Bench Press", .chest, [.shoulders, .arms], .horizontalPush, [.barbell, .bench], 2, 2.5, 30,
           "Squeeze your shoulder blades together.", "Touch the bar to your lower chest.", "Keep your feet planted."),
        ex("incline-bench", "Incline Bench Press", .chest, [.shoulders, .arms], .horizontalPush, [.barbell, .bench], 2, 2.5, 25,
           "Set the bench to about 30 degrees.", "Lower to your upper chest.", "Keep your wrists stacked."),
        ex("dumbbell-bench", "Dumbbell Bench Press", .chest, [.shoulders, .arms], .horizontalPush, [.dumbbells, .bench], 1, 2, 12,
           "Lower until you feel a stretch.", "Elbows about 45 degrees from your body.", "Press up and slightly in."),
        ex("incline-dumbbell-bench", "Incline Dumbbell Press", .chest, [.shoulders, .arms], .horizontalPush, [.dumbbells, .bench], 1, 2, 10,
           "Set the bench to about 30 degrees.", "Lower until you feel a stretch in your upper chest.", "Press up and slightly in."),
        ex("machine-chest-press", "Machine Chest Press", .chest, [.shoulders, .arms], .horizontalPush, [.machines], 1, 5, 25,
           "Handles level with mid-chest.", "Keep your back on the pad.", "Return slowly."),
        ex("dumbbell-floor-press", "Dumbbell Floor Press", .chest, [.arms], .horizontalPush, [.dumbbells], 1, 2, 12,
           "Lie with your knees bent.", "Pause when your arms touch the floor.", "Press straight up."),
        ex("push-up", "Push-Up", .chest, [.shoulders, .arms, .core], .horizontalPush, [], 1, reps: true,
           "Body in one straight line.", "Hands just outside your shoulders.", "Raise your hands on a surface to make it easier."),
        ex("overhead-press", "Overhead Press", .shoulders, [.arms, .core], .verticalPush, [.barbell], 2, 2.5, 20,
           "Squeeze your glutes.", "Move your head back, then through.", "Finish with the bar over mid-foot."),
        ex("dumbbell-shoulder-press", "Dumbbell Shoulder Press", .shoulders, [.arms], .verticalPush, [.dumbbells], 1, 2, 8,
           "Start at ear height.", "Keep your ribs down.", "Press without arching your back."),
        ex("machine-shoulder-press", "Machine Shoulder Press", .shoulders, [.arms], .verticalPush, [.machines], 1, 5, 15,
           "Set the handles at shoulder height.", "Back flat on the pad.", "Lower with control."),
        ex("pike-push-up", "Pike Push-Up", .shoulders, [.arms], .verticalPush, [], 2, reps: true,
           "Hips high, like an upside-down V.", "Lower the top of your head toward the floor.", "Push back to where you started."),
        // MARK: Pull
        ex("barbell-row", "Barbell Row", .back, [.arms], .horizontalPull, [.barbell], 2, 2.5, 30,
           "Hinge and hold a flat back.", "Pull to your belly button.", "Lower without jerking."),
        ex("dumbbell-row", "One-Arm Dumbbell Row", .back, [.arms], .horizontalPull, [.dumbbells], 1, 2, 12, side: true,
           "Support yourself with your free hand.", "Pull your elbow toward your hip.", "Avoid twisting."),
        ex("cable-row", "Seated Cable Row", .back, [.arms], .horizontalPull, [.cables], 1, 2.5, 25,
           "Sit tall.", "Lead with your elbows.", "Let your shoulders reach forward on the way back."),
        ex("machine-row", "Machine Row", .back, [.arms], .horizontalPull, [.machines], 1, 5, 25,
           "Chest on the pad.", "Squeeze your shoulder blades.", "Return slowly."),
        ex("superman-pull", "Prone Lat Pull", .back, [.shoulders, .glutes], .horizontalPull, [], 1, reps: true,
           "Lie face down, chest slightly lifted.", "Reach forward, then pull your elbows to your ribs.", "Keep your neck long."),
        ex("pull-up", "Pull-Up", .back, [.arms, .core], .verticalPull, [.pullUpBar], 3, reps: true,
           "Start from a full hang.", "Pull your elbows to your ribs.", "Lower all the way."),
        ex("chin-up", "Chin-Up", .back, [.arms], .verticalPull, [.pullUpBar], 2, reps: true,
           "Palms facing you.", "Keep your chest tall.", "Lower for a slow count of two."),
        ex("lat-pulldown", "Lat Pulldown", .back, [.arms], .verticalPull, [.cables], 1, 2.5, 30,
           "Lean back slightly.", "Pull to your upper chest.", "Control the way up."),
        ex("dumbbell-pullover", "Dumbbell Pullover", .back, [.chest], .verticalPull, [.dumbbells], 1, 2, 10,
           "Keep a slight bend in your elbows.", "Reach back until you feel a stretch.", "Keep your ribs down."),
        // MARK: Isolation
        ex("cable-fly", "Cable Fly", .chest, [], .chestIsolation, [.cables], 1, 2.5, 7.5,
           "Slight bend in your elbows.", "Bring your hands together in an arc.", "Open slowly."),
        ex("dumbbell-fly", "Dumbbell Fly", .chest, [], .chestIsolation, [.dumbbells, .bench], 1, 1, 6,
           "Move only at the shoulder.", "Stop when you feel a stretch.", "Imagine hugging a barrel."),
        ex("machine-fly", "Chest Fly Machine", .chest, [], .chestIsolation, [.machines], 1, 5, 20,
           "Set the handles level with your chest.", "Keep a slight bend in your elbows.", "Open slowly until you feel a stretch."),
        ex("lateral-raise", "Dumbbell Lateral Raise", .shoulders, [], .lateralRaise, [.dumbbells], 1, 1, 5,
           "Lead with your elbows.", "Stop at shoulder height.", "Lower slower than you lift."),
        ex("cable-lateral-raise", "Cable Lateral Raise", .shoulders, [], .lateralRaise, [.cables], 1, 1.25, 2.5, side: true,
           "Cable passes behind or in front of you.", "Keep your shoulder down.", "Pause at the top."),
        ex("leaning-cable-raise", "Leaning Cable Lateral Raise", .shoulders, [], .lateralRaise, [.cables], 2, 1.25, 2.5, side: true,
           "Hold the frame and lean away from the cable.", "Lead with your elbow.", "Stop at shoulder height, then lower slowly."),
        ex("face-pull", "Face Pull", .shoulders, [.back], .rearDelt, [.cables], 1, 2.5, 10,
           "Pull toward your forehead.", "Finish with your knuckles pointing back.", "Keep your ribs down."),
        ex("rear-delt-fly", "Rear Delt Fly", .shoulders, [.back], .rearDelt, [.dumbbells], 1, 1, 4,
           "Hinge forward with a flat back.", "Open your arms wide.", "Avoid swinging."),
        ex("machine-rear-delt", "Rear Delt Fly Machine", .shoulders, [.back], .rearDelt, [.machines], 1, 5, 15,
           "Chest against the pad.", "Open your arms wide without shrugging.", "Return slowly."),
        ex("barbell-curl", "Barbell Curl", .arms, [], .biceps, [.barbell], 1, 2.5, 15,
           "Elbows by your sides.", "Lift without leaning back.", "Lower all the way."),
        ex("dumbbell-curl", "Dumbbell Curl", .arms, [], .biceps, [.dumbbells], 1, 1, 7,
           "Turn your palms up as you lift.", "Keep your elbows still.", "Lower with control."),
        ex("cable-curl", "Cable Curl", .arms, [], .biceps, [.cables], 1, 2.5, 12.5,
           "Stand tall, elbows still.", "Squeeze at the top.", "Resist on the way down."),
        ex("rope-hammer-curl", "Rope Hammer Curl", .arms, [], .biceps, [.cables], 1, 2.5, 12.5,
           "Set the cable low and hold the rope with palms facing in.", "Keep your elbows by your sides.", "Lower all the way."),
        ex("reverse-cable-curl", "Reverse Cable Curl", .arms, [], .biceps, [.cables], 1, 2.5, 10,
           "Set the cable low and hold the bar with palms facing down.", "Keep your wrists straight.", "Lower slowly to work your forearms."),
        ex("preacher-machine", "Preacher Curl Machine", .arms, [], .biceps, [.machines], 1, 5, 15,
           "Upper arms flat on the pad.", "Curl without lifting your elbows.", "Stop just short of locking out."),
        ex("triceps-pushdown", "Triceps Pushdown", .arms, [], .triceps, [.cables], 1, 2.5, 12.5,
           "Pin your elbows to your sides.", "Straighten fully.", "Stop when your forearms are level."),
        ex("overhead-triceps", "Overhead Triceps Extension", .arms, [], .triceps, [.dumbbells], 1, 2, 10,
           "Elbows point forward.", "Lower behind your head.", "Keep your ribs down."),
        ex("rope-overhead-triceps", "Overhead Rope Triceps Extension", .arms, [], .triceps, [.cables], 1, 2.5, 10,
           "Face away from the cable, rope behind your head.", "Keep your elbows pointing forward.", "Straighten fully and spread the rope."),
        ex("cross-body-triceps", "Cross-Body Cable Triceps Extension", .arms, [], .triceps, [.cables], 1, 1.25, 5, side: true,
           "Reach across your body for the cable.", "Keep your upper arm still.", "Straighten down and out to your side."),
        ex("close-grip-push-up", "Close-Grip Push-Up", .arms, [.chest], .triceps, [], 2, reps: true,
           "Hands under your chest.", "Elbows brush your sides.", "Drop to your knees to make it easier."),
        ex("leg-extension", "Leg Extension", .quads, [], .legExtension, [.machines], 1, 5, 20,
           "Line your knee up with the pivot.", "Pause at the top.", "Lower slowly."),
        ex("leg-curl", "Leg Curl", .hamstrings, [], .legCurl, [.machines], 1, 5, 20,
           "Keep your hips down.", "Curl as far as you can.", "Lower for a count of three."),
        ex("machine-calf-raise", "Machine Calf Raise", .calves, [], .calves, [.machines], 1, 5, 30,
           "Get a full stretch at the bottom.", "Rise onto your big toes.", "Pause at the top."),
        ex("dumbbell-calf-raise", "Dumbbell Calf Raise", .calves, [], .calves, [.dumbbells], 1, 2, 12,
           "Stand on a step if you can.", "Rise tall.", "Lower slowly."),
        ex("calf-raise", "Bodyweight Calf Raise", .calves, [], .calves, [], 1, reps: true,
           "Hold a wall for balance.", "Rise as high as you can.", "Lower slowly."),
        // MARK: Core
        ex("plank", "Plank", .core, [.shoulders], .core, [], 1, time: true,
           "Elbows under your shoulders.", "Squeeze your glutes.", "Keep breathing."),
        ex("side-plank", "Side Plank", .core, [], .core, [], 2, time: true, side: true,
           "Stack your shoulders and hips.", "Lift your hips high.", "Rest your lower knee down to make it easier."),
        ex("hollow-hold", "Hollow Hold", .core, [], .core, [], 2, time: true,
           "Press your lower back into the floor.", "Lift shoulders and legs.", "Bend your knees to make it easier."),
        ex("dead-bug", "Dead Bug", .core, [], .core, [], 1, reps: true, side: true,
           "Keep your lower back down.", "Reach opposite arm and leg.", "Move slowly."),
        ex("bird-dog", "Bird Dog", .core, [.back, .glutes], .core, [], 1, reps: true, side: true,
           "Keep your hips level.", "Reach long, not high.", "Pause when extended."),
        ex("bicycle-crunch", "Bicycle Crunch", .core, [], .core, [], 1, reps: true,
           "Turn from your ribs.", "Reach your elbow toward the opposite knee.", "Go slowly."),
        ex("crunch", "Crunch", .core, [], .core, [], 1, reps: true,
           "Lift your shoulder blades.", "Look at the ceiling.", "Lower with control."),
        ex("reverse-crunch", "Reverse Crunch", .core, [], .core, [], 1, reps: true,
           "Curl your hips off the floor.", "Avoid swinging.", "Lower slowly."),
        ex("leg-raise", "Lying Leg Raise", .core, [], .core, [], 2, reps: true,
           "Hands by your hips.", "Keep your lower back down.", "Stop before your back arches."),
        ex("hanging-knee-raise", "Hanging Knee Raise", .core, [], .core, [.pullUpBar], 2, reps: true,
           "Start still.", "Curl your knees toward your chest.", "Lower without swinging."),
        ex("russian-twist", "Russian Twist", .core, [], .core, [], 1, reps: true,
           "Lean back with a long spine.", "Turn your chest, not only your arms.", "Heels down to make it easier."),
        ex("flutter-kicks", "Flutter Kicks", .core, [], .core, [], 1, time: true,
           "Lower back down.", "Small, quick kicks.", "Raise your legs to make it easier."),
        ex("mountain-climbers", "Mountain Climbers", .core, [.shoulders], .core, [], 1, time: true,
           "Hands under your shoulders.", "Keep your hips low.", "Drive your knees forward."),
        ex("toe-touches", "Toe Touches", .core, [], .core, [], 1, reps: true,
           "Legs straight up.", "Reach for your toes.", "Lift from your upper back."),
        ex("cable-crunch", "Cable Crunch", .core, [], .core, [.cables], 1, 2.5, 20,
           "Kneel facing the cable.", "Round down from your ribs.", "Keep your hips still."),
    ]

    private static let index: [String: Exercise] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    public static subscript(id: String) -> Exercise? { index[id] ?? custom.withLock { $0[id] } }

    public static func available(with equipment: Set<Equipment>) -> [Exercise] {
        all.filter { $0.isAvailable(with: equipment) }
    }

    public static func available(for profile: Profile) -> [Exercise] { all.filter(profile.canDo) }

    /// Other exercises that train the same pattern, most similar difficulty first.
    public static func alternatives(to exercise: Exercise, profile: Profile) -> [Exercise] {
        available(for: profile)
            .filter { $0.id != exercise.id && ($0.pattern == exercise.pattern) }
            .sorted { abs($0.difficulty - exercise.difficulty) < abs($1.difficulty - exercise.difficulty) }
    }

    /// Loaded exercise.
    private static func ex(
        _ id: String, _ name: String, _ primary: MuscleGroup, _ secondary: [MuscleGroup], _ pattern: MovementPattern,
        _ needs: [Equipment], _ difficulty: Int, _ increment: Double, _ start: Double, side: Bool = false, _ cues: String...
    ) -> Exercise {
        Exercise(id: id, name: name, primary: primary, secondary: secondary, pattern: pattern, needs: needs,
                 measure: .weightReps, difficulty: difficulty, increment: increment, startWeight: start, perSide: side, cues: cues)
    }

    /// Bodyweight or timed exercise.
    private static func ex(
        _ id: String, _ name: String, _ primary: MuscleGroup, _ secondary: [MuscleGroup], _ pattern: MovementPattern,
        _ needs: [Equipment], _ difficulty: Int, reps: Bool = false, time: Bool = false, side: Bool = false, _ cues: String...
    ) -> Exercise {
        Exercise(id: id, name: name, primary: primary, secondary: secondary, pattern: pattern, needs: needs,
                 measure: time ? .time : .reps, difficulty: difficulty, increment: 0, startWeight: nil, perSide: side, cues: cues)
    }
}
