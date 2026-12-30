import Foundation

/// One way a plan could be better, with the change ready to apply when there is one.
public struct PlanTip: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    /// What the button says, and the plan after pressing it. Nil when it is only worth knowing.
    public let action: String?
    public let improved: Plan?
}

/// Checks a plan against common training guidance and what the person has logged.
public enum PlanReview {
    public static func tips(for plan: Plan, history: [Workout], profile: Profile, gym: Gym? = nil) -> [PlanTip] {
        var tips = missingEquipment(plan, profile) + stalled(plan, history, profile)
        // Written programs and adaptive plans were balanced when they were made.
        guard plan.source == .custom || plan.source == .coach, plan.days.contains(where: { !$0.exercises.isEmpty }) else { return tips }
        tips += dayOrder(plan)
        for day in plan.days { tips += exerciseOrder(day, plan, gym) }
        tips += balance(plan, profile)
        tips += plan.days.filter { $0.estimatedMinutes > 90 }.map {
            PlanTip(id: "long-\($0.id)", title: "\($0.name) is long", detail: "It takes about \($0.estimatedMinutes) minutes. Linking exercises as supersets saves time.", action: nil, improved: nil)
        }
        return tips
    }

    // MARK: What the gym has, and what has stopped working

    private static func swap(_ slot: PlannedExercise, in day: PlanDay, of plan: Plan, _ profile: Profile) -> (Exercise, Plan)? {
        guard let exercise = slot.exercise else { return nil }
        let used = Set(day.exercises.flatMap(\.options))
        guard let new = ExerciseLibrary.alternatives(to: exercise, profile: profile).first(where: {
            !used.contains($0.id) && $0.measure == exercise.measure && $0.difficulty <= profile.experience.maxDifficulty
        }) else { return nil }
        return (new, edit(plan, day.id) { day in
            guard let index = day.exercises.firstIndex(where: { $0.id == slot.id }) else { return }
            day.exercises[index].exerciseID = new.id
        })
    }

    private static func missingEquipment(_ plan: Plan, _ profile: Profile) -> [PlanTip] {
        plan.days.flatMap { day in
            day.exercises.compactMap { slot -> PlanTip? in
                guard let exercise = slot.exercise, !profile.canDo(exercise) else { return nil }
                let change = swap(slot, in: day, of: plan, profile)
                return PlanTip(id: "missing-\(slot.id)", title: "\(exercise.name) may not be possible",
                               detail: "In \(day.name), it needs something you said your gym does not have." + (change.map { " \($0.0.name) trains the same muscles." } ?? ""),
                               action: change.map { "Use \($0.0.name)" }, improved: change?.1)
            }
        }
    }

    private static func stalled(_ plan: Plan, _ history: [Workout], _ profile: Profile) -> [PlanTip] {
        var seen: Set<String> = []
        return plan.days.flatMap { day in
            day.exercises.compactMap { slot -> PlanTip? in
                guard let exercise = slot.exercise, exercise.measure == .weightReps, seen.insert(exercise.id).inserted else { return nil }
                let trend = Stats.trend(for: exercise, in: history).map(\.value)
                guard trend.count >= 5, let recent = trend.suffix(4).max(), let before = trend.dropLast(4).max(), recent <= before + 0.001,
                      let change = swap(slot, in: day, of: plan, profile) else { return nil }
                return PlanTip(id: "stalled-\(exercise.id)-\(trend.count / 4)", title: "\(exercise.name) has stopped moving",
                               detail: "Your last 4 sessions did not beat your earlier best. A few weeks of \(change.0.name) in \(day.name) can help.",
                               action: "Use \(change.0.name)", improved: change.1)
            }
        }
    }

    // MARK: Order

    /// Muscles trained hard on a day, which want a day off afterwards.
    private static func heavy(_ day: PlanDay) -> Set<MuscleGroup> {
        Set(day.exercises.compactMap(\.exercise).filter(\.isCompound).map(\.primary))
    }

    private static func dayOrder(_ plan: Plan) -> [PlanTip] {
        guard (3...6).contains(plan.days.count) else { return [] }
        let muscles = plan.days.map(heavy)
        func clashes(_ order: [Int]) -> Int {
            order.indices.reduce(0) { $0 + muscles[order[$1]].intersection(muscles[order[($1 + 1) % order.count]]).count }
        }
        let current = Array(plan.days.indices)
        var best = current
        func search(_ order: [Int], _ left: [Int]) {
            if left.isEmpty { if clashes(order) < clashes(best) { best = order } }
            for (position, day) in left.enumerated() {
                var rest = left
                rest.remove(at: position)
                search(order + [day], rest)
            }
        }
        search([0], Array(current.dropFirst()))
        guard best != current else { return [] }
        let repeated = current.compactMap { i -> String? in
            let next = plan.days[(i + 1) % plan.days.count], shared = muscles[i].intersection(muscles[(i + 1) % plan.days.count])
            return shared.isEmpty ? nil : "\(plan.days[i].name) then \(next.name) both train \(shared.map { $0.name.lowercased() }.sorted().joined(separator: " and "))"
        }
        var improved = plan
        improved.setDays(best.map { plan.days[$0] })
        return [PlanTip(id: "days-" + plan.days.map(\.id.uuidString).joined(), title: "Reorder your days for more recovery",
                        detail: repeated.joined(separator: ". ") + ". Try " + improved.days.map(\.name).joined(separator: ", ") + ".",
                        action: "Reorder Days", improved: improved)]
    }

    private static func exerciseOrder(_ day: PlanDay, _ plan: Plan, _ gym: Gym?) -> [PlanTip] {
        // Supersets move as one block.
        var blocks: [[PlannedExercise]] = []
        for (index, item) in day.exercises.enumerated() {
            if index > 0, day.isLinkedToNext(index - 1) { blocks[blocks.count - 1].append(item) } else { blocks.append([item]) }
        }
        func isCompound(_ block: [PlannedExercise]) -> Bool { block.contains { $0.exercise?.isCompound == true } }
        let signature = day.exercises.map(\.exerciseID).joined()

        var tired: [Exercise] = []
        for exercise in day.exercises.compactMap(\.exercise) {
            if exercise.isCompound, let early = tired.first(where: { $0.primary == exercise.primary || exercise.secondary.contains($0.primary) }) {
                let improved = edit(plan, day.id) { $0.exercises = (blocks.filter(isCompound) + blocks.filter { !isCompound($0) }).flatMap { $0 } }
                return [PlanTip(id: "heavy-\(day.id)-\(signature)", title: "Do the big lifts first in \(day.name)",
                                detail: "\(early.name) tires muscles you need for \(exercise.name).", action: "Reorder \(day.name)", improved: improved)]
            }
            if !exercise.isCompound { tired.append(exercise) }
        }

        // Only smaller exercises move, so the big lifts keep their place.
        let head = blocks.lastIndex(where: isCompound).map { $0 + 1 } ?? 0
        var place: GymArea?
        let areas = blocks.map { block -> GymArea? in place = block.lazy.compactMap { $0.exercise?.area }.first ?? place; return place }
        func walks(_ order: [Int]) -> Int { zip(order, order.dropFirst()).count { areas[$0] != areas[$1] } }
        let tail = Array(blocks.indices.dropFirst(head))
        var route: [GymArea?] = head > 0 ? [areas[head - 1]] : []
        route += (gym?.route ?? []).map { $0 } + tail.map { areas[$0] }
        let sorted = tail.sorted { a, b in
            let left = route.firstIndex(of: areas[a]) ?? 0, right = route.firstIndex(of: areas[b]) ?? 0
            return (left, a) < (right, b)
        }
        let order = Array(blocks.indices.prefix(head)) + sorted
        let saved = walks(Array(blocks.indices)) - walks(order)
        guard saved > 0 else { return [] }
        let improved = edit(plan, day.id) { $0.exercises = order.flatMap { blocks[$0] } }
        return [PlanTip(id: "walk-\(day.id)-\(signature)", title: "Less walking in \(day.name)",
                        detail: "Finish everything in one area before you move on. The big lifts stay first.", action: "Reorder \(day.name)", improved: improved)]
    }

    // MARK: Balance

    private static func balance(_ plan: Plan, _ profile: Profile) -> [PlanTip] {
        var direct: [String: Int] = [:], total: [MuscleGroup: Double] = [:]
        for item in plan.days.flatMap(\.exercises) {
            guard let exercise = item.exercise else { continue }
            let name = switch exercise.pattern {
            case .biceps where !exercise.isCustom: "biceps and forearms"
            case .triceps: "triceps"
            default: exercise.primary.name.lowercased()
            }
            direct[name, default: 0] += item.sets
            total[exercise.primary, default: 0] += Double(item.sets)
            for muscle in exercise.secondary { total[muscle, default: 0] += Double(item.sets) / 2 }
        }
        var tips: [PlanTip] = []
        let legs: [MuscleGroup] = [.quads, .hamstrings, .glutes, .calves]
        if legs.allSatisfy({ total[$0] == nil }) {
            var improved = plan
            improved.setDays(plan.days + [PlanBuilder.legDay(for: profile)])
            tips.append(PlanTip(id: "legs", title: "There is no leg training", detail: "Your legs and glutes are some of your largest muscles. One leg day a week keeps things balanced.",
                                action: "Add a Leg Day", improved: improved))
        }
        if direct["core"] == nil {
            tips.append(PlanTip(id: "core", title: "There is no core work", detail: "Try a short session from the Core tab after one or two workouts.", action: nil, improved: nil))
        }
        for muscle in [MuscleGroup.chest, .back, .shoulders, .quads, .hamstrings] {
            guard let sets = total[muscle], sets < 8, plan.days.contains(where: { $0.exercises.contains { $0.exercise?.primary == muscle } }) else { continue }
            var improved = plan
            for d in improved.days.indices {
                for e in improved.days[d].exercises.indices where improved.days[d].exercises[e].exercise?.primary == muscle { improved.days[d].exercises[e].sets += 1 }
            }
            tips.append(PlanTip(id: "low-\(muscle.rawValue)-\(sets)", title: "Not much \(muscle.name.lowercased()) work",
                                detail: "About \(Int(sets)) sets each time through your plan. A common target is 10 to 20 a week.", action: "Add a Set to Each", improved: improved))
        }
        for (name, sets) in direct.sorted(by: { $0.key < $1.key }) where sets > 20 && name != "core" {
            tips.append(PlanTip(id: "high-\(name)-\(sets)", title: "A lot of \(name) work",
                                detail: "\(sets) sets each time through your plan. If you feel run down or stop improving, drop a set or two.", action: nil, improved: nil))
        }
        return tips
    }

    private static func edit(_ plan: Plan, _ day: UUID, _ change: (inout PlanDay) -> Void) -> Plan {
        var copy = plan
        if let index = copy.days.firstIndex(where: { $0.id == day }) { change(&copy.days[index]) }
        return copy
    }
}
