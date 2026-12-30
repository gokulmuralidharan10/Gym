#if DEBUG
import Foundation
import GymCore

extension AppData {
    /// Sample data for screenshots and UI tests. Only used with the -demo launch argument.
    static var demo: AppData {
        var data = AppData()
        data.onboarded = true
        data.profile = Profile(goal: .muscle, experience: .intermediate, daysPerWeek: 4)
        var plan = PlanBuilder.build(for: data.profile)
        plan.completed = 0
        data.plan = plan
        let day = 86_400.0
        for session in 0..<22 {
            let start = Date.now.addingTimeInterval(-Double(21 - session) * 1.9 * day - 1.1 * day)
            guard let plan = data.plan, let next = plan.nextDay else { break }
            var workout = Workout.from(next, plan: plan, history: data.workouts, profile: data.profile, now: start)
            for e in workout.exercises.indices {
                for s in workout.exercises[e].sets.indices {
                    workout.exercises[e].sets[s].isDone = true
                    // Slightly uneven results, so charts look like real training.
                    if (session + e + s) % 3 != 0 { workout.exercises[e].sets[s].reps += workout.exercises[e].sets[s].reps > 0 ? 2 : 0 }
                }
            }
            data.record(workout.finished(at: start.addingTimeInterval(Double(48 + session % 5 * 4) * 60)))
        }
        var core = IntervalTimer(routine: CoreRoutine.builtIn[1])
        core.resume(at: .now.addingTimeInterval(-2 * day))
        if let workout = core.workout(startedAt: .now.addingTimeInterval(-2 * day), now: .now.addingTimeInterval(-2 * day + 900)) { data.record(workout) }
        return data
    }
}
#endif
