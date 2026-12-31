import Foundation
import Testing
@testable import GymCore

private let now = Date(timeIntervalSince1970: 1_790_000_000)
private func days(_ n: Double) -> Date { now.addingTimeInterval(n * 86_400) }

private func done(_ id: String, _ weight: Double, _ reps: [Int], on date: Date) -> Workout {
    Workout(title: "W", start: date, end: date.addingTimeInterval(1800),
            exercises: [LoggedExercise(exerciseID: id, sets: reps.map { LoggedSet(weight: weight, reps: $0, isDone: true) })])
}

/// Four days with a superset, exercises that take turns, and an order that can be improved.
private func samplePlan() -> Plan {
    func p(_ id: String, _ alternates: [String]? = nil) -> PlannedExercise { PlannedExercise(exerciseID: id, sets: 3, low: 8, high: 12, rest: 90, alternates: alternates) }
    func triceps() -> PlannedExercise { p("cross-body-triceps", ["rope-overhead-triceps", "triceps-pushdown"]) }
    var pull = PlanDay(name: "Pull", exercises: [p("lat-pulldown"), p("machine-row"), p("rope-hammer-curl"), p("cable-curl"), p("machine-rear-delt"), p("preacher-machine")])
    pull.setLinkedToNext(2, true)
    return Plan(name: "Sample Split", detail: "", source: .custom, weeks: 0, days: [
        PlanDay(name: "Push", exercises: [p("bench-press"), p("overhead-press"), p("dumbbell-bench"), triceps(), triceps()]),
        pull,
        PlanDay(name: "Chest and Back", exercises: [p("bench-press"), p("machine-row")]),
        PlanDay(name: "Shoulders and Arms", exercises: [p("overhead-press"), triceps(), triceps()]),
    ], adapts: true)
}

@Suite struct LibraryTests {
    @Test func everyExerciseIsUsable() {
        #expect(Set(ExerciseLibrary.all.map(\.id)).count == ExerciseLibrary.all.count)
        for exercise in ExerciseLibrary.all {
            #expect(exercise.cues.count == 3)
            #expect((exercise.measure == .weightReps) == (exercise.startWeight != nil))
        }
    }

    @Test func programsAndRoutinesReferToRealExercises() {
        for program in ProgramLibrary.all {
            for item in program.days.flatMap(\.exercises) { #expect(item.exercise != nil, "\(program.id): \(item.exerciseID)") }
        }
        for step in CoreRoutine.builtIn.flatMap(\.steps) { #expect(step.exercise?.primary == .core) }
        #expect(Set(CoreRoutine.builtIn.map(\.id)).count == CoreRoutine.builtIn.count)
    }
}

@Suite struct PlanBuilderTests {
    @Test func everyProfileGetsACompletePlan() {
        let kits: [Set<Equipment>] = [[], [.dumbbells], [.pullUpBar], [.barbell], [.machines, .cables], Set(Equipment.allCases)]
        for goal in Goal.allCases { for level in Experience.allCases { for count in 1...6 { for kit in kits {
            let profile = Profile(goal: goal, experience: level, daysPerWeek: count, equipment: kit)
            let plan = PlanBuilder.build(for: profile)
            #expect(plan.days.count == count)
            for day in plan.days {
                #expect(day.exercises.count >= 4, "\(profile) \(day.name)")
                #expect(Set(day.exercises.map(\.exerciseID)).count == day.exercises.count)
                for item in day.exercises {
                    #expect(item.exercise!.isAvailable(with: kit))
                    #expect(item.exercise!.difficulty <= level.maxDifficulty)
                }
            }
        }}}}
    }

    @Test func repeatedDaysVaryTheirExercises() {
        let plan = PlanBuilder.build(for: Profile(goal: .muscle, experience: .intermediate, daysPerWeek: 4))
        #expect(plan.days[0].exercises.map(\.exerciseID) != plan.days[2].exercises.map(\.exerciseID))
    }

    @Test func planAdvancesAndFinishes() {
        var plan = PlanBuilder.build(for: Profile(daysPerWeek: 3))
        #expect(plan.nextDay?.id == plan.days[0].id)
        plan.completed = 4
        #expect(plan.nextDay?.id == plan.days[1].id)
        #expect(plan.currentWeek == 2)
        plan.completed = 9
        #expect(plan.isRecoveryWeek)
        plan.completed = 24
        #expect(plan.isFinished && plan.currentWeek == 8 && !plan.isRecoveryWeek)
    }
}

@Suite struct ProgressionTests {
    let target = PlannedExercise(exerciseID: "bench-press", sets: 3, low: 8, high: 12, rest: 90)

    func suggest(_ history: [Workout], unit: WeightUnit = .kg, adapts: Bool = true, recovery: Bool = false) -> Suggestion {
        Progression.suggest(target, history: history, profile: Profile(unit: unit), adapts: adapts, recoveryWeek: recovery, now: now)!
    }

    @Test func firstTimeUsesStartingWeight() {
        #expect(suggest([]).change == .first)
        #expect(suggest([]).weight == 30)
        #expect(WeightUnit.lb.format(kilograms: suggest([], unit: .lb).weight) == "65")
    }
    @Test func addsWeightAtTopOfRange() {
        let s = suggest([done("bench-press", 60, [12, 12, 12], on: days(-3))])
        #expect(s.weight == 62.5 && s.reps == 8 && s.change == .up)
        let lb = suggest([done("bench-press", WeightUnit.lb.toKilograms(135), [12, 12, 12], on: days(-3))], unit: .lb)
        #expect(WeightUnit.lb.format(kilograms: lb.weight) == "140")
    }
    @Test func addsRepsBeforeWeight() {
        let s = suggest([done("bench-press", 60, [10, 9, 9], on: days(-3))])
        #expect(s.weight == 60 && s.reps == 10 && s.change == .hold)
    }
    @Test func skippedSetsDoNotEarnWeight() {
        #expect(suggest([done("bench-press", 60, [12], on: days(-3))]).weight == 60)
    }
    @Test func dropsAfterTwoMisses() {
        let one = [done("bench-press", 60, [8, 7, 6], on: days(-3))]
        #expect(suggest(one).weight == 60)
        #expect(suggest(one + [done("bench-press", 60, [7, 7, 6], on: days(-6))]).weight == 55)
    }
    @Test func easesBackAfterALayoff() {
        #expect(suggest([done("bench-press", 60, [12, 12, 12], on: days(-40))]).change == .down)
    }
    @Test func recoveryWeekIsLighter() {
        let s = suggest([done("bench-press", 60, [10, 10, 10], on: days(-3))], recovery: true)
        #expect(s.sets == 2 && s.weight < 60)
    }
    @Test func fixedProgramsKeepWeight() {
        #expect(suggest([done("bench-press", 60, [12, 12, 12], on: days(-3))], adapts: false).weight == 60)
    }
    @Test func workoutIsPrefilled() {
        let plan = PlanBuilder.build(for: Profile())
        let workout = Workout.from(plan.nextDay!, plan: plan, history: [], profile: Profile(), now: now)
        #expect(workout.exercises.count == plan.nextDay!.exercises.count)
        #expect(workout.totalSets > 0 && workout.doneSets == 0)
    }
}

@Suite struct TimerTests {
    let routine = CoreRoutine(name: "T", steps: [CoreStep(exerciseID: "plank", work: 30, rest: 10), CoreStep(exerciseID: "crunch", work: 20, rest: 10)], rounds: 2, roundRest: 15)

    @Test func segmentsAreInOrder() {
        let timer = IntervalTimer(routine: routine, prepare: 5)
        #expect(timer.segments.map(\.seconds) == [5, 30, 10, 20, 15, 30, 10, 20])
        #expect(timer.segments[2].exerciseID == "crunch")
        #expect(timer.segments[4].round == 2 && timer.segments[4].exerciseID == "plank")
        #expect(routine.totalSeconds == 135)
    }
    @Test func positionFollowsTheClock() {
        var timer = IntervalTimer(routine: routine, prepare: 5)
        timer.resume(at: now)
        #expect(timer.position(at: now)?.display == 5)
        #expect(timer.position(at: now + 5)?.index == 1)
        #expect(timer.position(at: now + 34.5)?.display == 1)
        #expect(timer.position(at: now + 139.9)?.index == 7)
        #expect(timer.position(at: now + 140) == nil && timer.isFinished(at: now + 500))
    }
    @Test func pausingStopsTheClock() {
        var timer = IntervalTimer(routine: routine, prepare: 5)
        timer.resume(at: now)
        timer.pause(at: now + 10)
        #expect(timer.position(at: now + 100)?.display == 25)
        timer.resume(at: now + 100)
        #expect(timer.position(at: now + 101)?.display == 24)
    }
    @Test func skipping() {
        var timer = IntervalTimer(routine: routine, prepare: 5)
        timer.resume(at: now)
        timer.skipForward(at: now + 1)
        #expect(timer.position(at: now + 1)?.index == 1)
        timer.skipBack(at: now + 11)
        #expect(timer.position(at: now + 11)?.index == 1 && timer.position(at: now + 11)?.display == 30)
        timer.skipBack(at: now + 12)
        #expect(timer.position(at: now + 12)?.index == 0)
        for _ in 0..<20 { timer.skipForward(at: now + 12) }
        #expect(timer.isFinished(at: now + 12))
    }
    @Test func onlyFinishedWorkIsLogged() {
        var timer = IntervalTimer(routine: routine, prepare: 5)
        timer.resume(at: now)
        #expect(timer.workout(startedAt: now, now: now + 20) == nil)
        #expect(timer.workout(startedAt: now, now: now + 40)?.doneSets == 1)
        #expect(timer.workout(startedAt: now, now: now + 200)?.doneSets == 4)
    }
    /// The timer logs seconds, even for moves that are normally counted.
    @Test func timedMovesShowSecondsAndLeaveTargetsAlone() throws {
        var timer = IntervalTimer(routine: routine, prepare: 5)
        timer.resume(at: now)
        let core = try #require(timer.workout(startedAt: now, now: now + 200))
        let set = try #require(core.exercises.first { $0.exerciseID == "crunch" }?.sets.first)
        #expect(set.text(measure: .reps, unit: .kg) == "20 s" && set.spoken(measure: .reps, unit: .kg) == "20 seconds")
        #expect(LoggedSet().text(measure: .reps, unit: .kg) == "0 reps")
        let target = PlannedExercise(exerciseID: "crunch", sets: 3, low: 10, high: 20, rest: 60)
        let next = Progression.suggest(target, history: [done("crunch", 0, [15, 15, 15], on: days(-2)), core], profile: Profile(), adapts: true, recoveryWeek: false, now: now + 300)
        #expect(next?.reps == 16)
    }
    @Test func emptyRoutineIsHarmless() {
        let timer = IntervalTimer(routine: CoreRoutine(name: "", steps: [], rounds: 0, roundRest: 0))
        #expect(timer.position(at: now) == nil && timer.isFinished(at: now))
    }
}

@Suite struct StatsTests {
    var calendar: Calendar { var c = Calendar(identifier: .iso8601); c.timeZone = .gmt; return c }

    @Test func recordsIgnoreFirstAttempts() {
        let first = done("bench-press", 60, [8], on: days(-7)), second = done("bench-press", 65, [8], on: days(-2))
        #expect(Stats.newRecords(in: first, history: [first]).isEmpty)
        #expect(Stats.newRecords(in: second, history: [first, second]).count == 1)
        #expect(Stats.records(in: [second, first]).first?.set.weight == 65)
    }
    @Test func warmupsDoNotCount() {
        var workout = done("bench-press", 100, [5], on: now)
        workout.exercises[0].sets[0].isWarmup = true
        #expect(workout.volume == 0 && Stats.records(in: [workout]).isEmpty)
    }
    @Test func streakSurvivesAnEmptyCurrentWeek() {
        let history = [done("plank", 0, [1], on: days(-7)), done("plank", 0, [1], on: days(-14)), done("plank", 0, [1], on: days(-28))]
        #expect(Stats.weekStreak(in: history, now: now, calendar: calendar) == 2)
        #expect(Stats.weekStreak(in: [], now: now, calendar: calendar) == 0)
    }
    @Test func weeksIncludeEmptyOnes() {
        let weeks = Stats.weeks(4, in: [done("bench-press", 50, [10], on: now)], now: now, calendar: calendar)
        #expect(weeks.map(\.workouts) == [0, 0, 0, 1] && weeks.last?.volume == 500)
    }
}

@Suite struct StorageTests {
    func store() -> DataStore { DataStore(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("gym.json")) }

    @Test func roundTripsAndRecovers() throws {
        let store = store()
        var data = AppData()
        data.plan = PlanBuilder.build(for: data.profile)
        data.record(done("bench-press", 60, [8], on: now))
        try store.save(data)
        #expect(store.load() == data)
        try store.save(data)
        try Data("broken".utf8).write(to: store.url)
        #expect(store.load() == data)
        let files = try FileManager.default.contentsOfDirectory(atPath: store.url.deletingLastPathComponent().path)
        #expect(files.contains { $0.hasPrefix("unreadable-") })
    }
    @Test func oldFilesWithMissingFieldsStillLoad() throws {
        let data = try DataStore.decoder.decode(AppData.self, from: Data(#"{"onboarded":true,"settings":{"voice":false}}"#.utf8))
        #expect(data.onboarded && !data.settings.voice && data.settings.sounds)
    }
    @Test func recordingTwiceAdvancesOnce() {
        var data = AppData()
        data.plan = PlanBuilder.build(for: data.profile)
        var workout = done("bench-press", 60, [8], on: now)
        workout.planID = data.plan?.id
        data.record(workout); data.record(workout)
        #expect(data.workouts.count == 1 && data.plan?.completed == 1)
    }
    @Test func finishingDropsUndoneSets() {
        var workout = done("bench-press", 60, [8, 8], on: now)
        workout.exercises[0].sets[1].isDone = false
        workout.exercises.append(LoggedExercise(exerciseID: "plank", sets: [LoggedSet(seconds: 30)]))
        let finished = workout.finished(at: now + 60)
        #expect(finished.exercises.count == 1 && finished.doneSets == 1 && finished.duration == 60)
    }
}

@Suite struct CoachTests {
    @Test func draftsAreChecked() {
        func item(_ id: String, _ sets: Int = 3) -> CoachDraft.Item { .init(exerciseID: id, sets: sets, low: 12, high: 8, rest: 5) }
        let draft = CoachDraft(name: " ", summary: "", weeks: 90, days: [
            .init(name: "A", items: [item("push-up", 99), item("push-up"), item("bench-press"), item("made-up"), item("plank")]),
            .init(name: "B", items: [item("made-up")]),
        ])
        let plan = draft.plan(for: Profile(equipment: []))
        #expect(plan?.days.count == 1 && plan?.name == "Coach Plan" && plan?.weeks == 12)
        #expect(plan?.days[0].exercises.map(\.exerciseID) == ["push-up", "plank"])
        #expect(plan?.days[0].exercises[0].sets == 6)
        #expect(plan?.days[0].exercises[0].low == 8 && plan?.days[0].exercises[0].rest == 30)
        #expect(CoachDraft(name: "", summary: "", weeks: 1, days: []).plan(for: Profile()) == nil)
    }
    @Test func promptStaysSmall() {
        var data = AppData()
        data.plan = samplePlan()
        for i in 0..<10 { data.record(done("bench-press", 60, [8], on: days(-Double(i)))) }
        let prompt = CoachPrompt.instructions(data: data, now: now)
        #expect(prompt.count < 5500, "\(prompt.count)")
        #expect(prompt.contains("Preacher Curl Machine"))
    }
}

@Suite struct OwnPlanTests {
    let triceps: Set = ["cross-body-triceps", "rope-overhead-triceps", "triceps-pushdown"]

    func finish(_ workout: Workout, on date: Date) -> Workout {
        var workout = workout
        workout.start = date
        for e in workout.exercises.indices { for s in workout.exercises[e].sets.indices { workout.exercises[e].sets[s].isDone = true } }
        return workout.finished(at: date + 3600)
    }

    @Test func tricepsTakeTurnsEvenly() {
        let plan = samplePlan()
        var history: [Workout] = [], used: [[String]] = []
        for round in 0..<6 {
            let day = plan.days[round % 2 == 0 ? 0 : 3]
            let workout = Workout.from(day, plan: plan, history: history, profile: Profile(), now: days(Double(round)))
            #expect(workout.exercises.count == day.exercises.count)
            used.append(workout.exercises.map(\.exerciseID).filter(triceps.contains))
            history.insert(finish(workout, on: days(Double(round))), at: 0)
        }
        #expect(used.allSatisfy { Set($0).count == 2 })
        #expect(Dictionary(grouping: used.flatMap { $0 }, by: { $0 }).values.allSatisfy { $0.count == 4 })
        #expect(zip(used, used.dropFirst()).allSatisfy { $0 != $1 })
    }

    @Test func choosingAnotherOptionTradesPlaces() {
        let plan = samplePlan()
        var workout = Workout.from(plan.days[0], plan: plan, history: [], profile: Profile(), now: now)
        let slots = workout.exercises.indices.filter { triceps.contains(workout.exercises[$0].exerciseID) }
        let first = workout.exercises[slots[0]], second = workout.exercises[slots[1]]
        workout.choose(second.exerciseID, for: first.id, history: [], profile: Profile(), adapts: true, recoveryWeek: false, now: now)
        #expect(workout.exercises[slots[0]].exerciseID == second.exerciseID && workout.exercises[slots[0]].id == first.id)
        #expect(workout.exercises[slots[1]].exerciseID == first.exerciseID)
        #expect(Set(workout.exercises[slots[0]].target!.options) == triceps)
        workout.exercises[slots[0]].sets[0].isDone = true
        let before = workout
        workout.choose("triceps-pushdown", for: first.id, history: [], profile: Profile(), adapts: true, recoveryWeek: false, now: now)
        #expect(workout == before)
    }

    @Test func supersetsRestAfterThePair() {
        let plan = samplePlan()
        var workout = Workout.from(plan.days[1], plan: plan, history: [], profile: Profile(), now: now)
        let a = workout.exercises[2].id, b = workout.exercises[3].id
        func log(_ index: Int) -> (id: UUID, rests: Bool)? {
            let set = workout.exercises[index].nextSetIndex!
            workout.exercises[index].sets[set].isDone = true
            return workout.next(after: workout.exercises[index].id)
        }
        for _ in 0..<2 {
            #expect(log(2)! == (b, false))
            #expect(log(3)! == (a, true))
        }
        #expect(log(2)! == (b, false))
        #expect(log(3)! == (workout.exercises[4].id, true))
        #expect(log(0)! == (workout.exercises[0].id, true))
        for e in workout.exercises.indices { for s in workout.exercises[e].sets.indices { workout.exercises[e].sets[s].isDone = true } }
        #expect(workout.next(after: a) == nil)
    }

    @Test func linkingAndUnlinking() {
        var day = PlanDay(name: "D", exercises: ["push-up", "plank", "crunch", "dead-bug"].map { PlannedExercise(exerciseID: $0, sets: 3, low: 8, high: 12, rest: 60) })
        let apart = day.estimatedMinutes
        day.setLinkedToNext(0, true); day.setLinkedToNext(1, true)
        #expect(day.isLinkedToNext(0) && day.isLinkedToNext(1) && !day.isLinkedToNext(2) && day.isInSuperset(2) && !day.isInSuperset(3))
        #expect(day.estimatedMinutes < apart)
        day.setLinkedToNext(0, false)
        #expect(!day.isInSuperset(0) && day.isLinkedToNext(1))
        day.setLinkedToNext(2, true); day.setLinkedToNext(0, true)
        #expect((0..<3).allSatisfy(day.isLinkedToNext))
        day.setLinkedToNext(3, true)
        #expect(!day.isLinkedToNext(3))
        // Moving one away ends its superset without touching the others.
        day.exercises.append(PlannedExercise(exerciseID: "crunch", sets: 1, low: 1, high: 1, rest: 0))
        day.exercises.append(day.exercises.remove(at: 1))
        #expect(!day.isInSuperset(5) && day.isLinkedToNext(0))
    }

    @Test func ongoingPlansNeverEnd() {
        var plan = samplePlan()
        plan.completed = 401
        #expect(plan.source == .custom && !plan.isFinished && !plan.isRecoveryWeek && plan.weekText == "Week 101" && plan.nextDay?.name == "Pull")
        #expect(plan.progress == 0)
    }

    @Test func changingDaysKeepsTheNextOne() {
        var plan = samplePlan()
        plan.completed = 6
        let next = plan.nextDay!.id
        plan.setDays(Array(plan.days.dropFirst()))
        #expect(plan.nextDay?.id == next && plan.currentWeek == 2)
        plan.setDays(plan.days.filter { $0.id != next })
        #expect(plan.nextDay != nil)
        plan.setDays([])
        #expect(plan.nextDay == nil && plan.completed == 0)
    }

    @Test func ownPlansSurviveSwitching() {
        var data = AppData()
        data.follow(PlanBuilder.build(for: Profile()))
        let mine = samplePlan()
        data.follow(mine)
        #expect(data.savedPlans.isEmpty)
        data.follow(PlanBuilder.build(for: Profile()))
        #expect(data.savedPlans == [mine])
        data.follow(mine)
        #expect(data.savedPlans.isEmpty && data.plan == mine)
    }

    @Test func startedProgramsKeepTheirPlace() throws {
        var data = AppData()
        var program = try #require(ProgramLibrary.all.first).plan()
        data.follow(program)
        data.follow(samplePlan())
        #expect(data.savedPlans.isEmpty, "A program that was never started can be picked again")
        data.follow(program)
        program.completed = 5
        data.plan = program
        let adaptive = PlanBuilder.build(for: Profile())
        data.follow(adaptive)
        #expect(data.savedPlans.contains(program))
        // A workout finished after switching still counts for the plan it came from.
        var workout = Workout(title: "Late", start: .now)
        workout.planID = program.id
        workout.exercises = [LoggedExercise(exerciseID: "push-up", sets: [LoggedSet(reps: 5, isDone: true)])]
        data.record(workout)
        #expect(data.savedPlans.first { $0.id == program.id }?.completed == 6 && data.plan?.completed == 0)
        let saved = try #require(data.savedPlans.first { $0.id == program.id })
        data.follow(saved)
        #expect(data.plan?.completed == 6 && !data.savedPlans.contains { $0.id == program.id })
        // A finished program is not kept.
        data.plan?.completed = program.totalWorkouts
        data.follow(adaptive)
        #expect(!data.savedPlans.contains { $0.id == program.id })
    }

    @Test func customExercisesWorkEverywhere() throws {
        var data = AppData()
        let mine = Exercise(name: " Landmine Press ", muscle: .chest, measure: .weightReps, perSide: true, tip: "")
        data.save(mine)
        ExerciseLibrary.setCustom(data.customExercises)
        #expect(mine.isCustom && ExerciseLibrary[mine.id]?.name == "Landmine Press" && mine.cues.isEmpty)
        let target = PlanBuilder.target(for: mine, profile: data.profile)
        let first = Progression.suggest(target, history: [], profile: data.profile, adapts: true, recoveryWeek: false, now: now)
        #expect(first?.weight == 0 && first?.change == .first)
        data.record(done(mine.id, 22.5, [15, 15, 15], on: days(-2)))
        #expect(Progression.suggest(target, history: data.workouts, profile: data.profile, adapts: true, recoveryWeek: false, now: now)?.weight == 25)
        #expect(Stats.trend(for: mine, in: [done(mine.id, 20, [10], on: now)]).count == 1)
        data.save(Exercise(customID: mine.id, name: "Renamed", muscle: .chest, measure: .weightReps, perSide: true, tip: "Slow"))
        #expect(data.customExercises.count == 1 && data.myExercises.first?.name == "Renamed")
        data.hiddenExercises.insert(mine.id)
        #expect(data.myExercises.isEmpty && ExerciseLibrary[mine.id] != nil)
        #expect(try DataStore.decoder.decode(AppData.self, from: DataStore.encoder.encode(data)) == data)
    }

    @Test func plansSavedBeforeThisStillLoad() throws {
        let old = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","exerciseID":"plank","sets":3,"low":20,"high":40,"rest":45}"#
        let item = try DataStore.decoder.decode(PlannedExercise.self, from: Data(old.utf8))
        #expect(item.superset == nil && item.options == ["plank"])
    }
}

@Suite struct PlanReviewTests {
    let plan = samplePlan()
    func tips(_ plan: Plan, history: [Workout] = [], profile: Profile = Profile(), gym: Gym? = nil) -> [PlanTip] {
        PlanReview.tips(for: plan, history: history, profile: profile, gym: gym)
    }

    @Test func findsBetterOrders() throws {
        let days = try #require(tips(plan).first { $0.id.hasPrefix("days-") }?.improved)
        #expect(days.days.map(\.name) == ["Push", "Pull", "Shoulders and Arms", "Chest and Back"])
        let walk = try #require(tips(plan).first { $0.title == "Less walking in Pull" }?.improved)
        #expect(walk.days[1].exercises.map(\.exerciseID) == ["lat-pulldown", "machine-row", "machine-rear-delt", "preacher-machine", "rope-hammer-curl", "cable-curl"])
        #expect(walk.days[1].isLinkedToNext(4))
        #expect(!tips(plan).contains { $0.id.hasPrefix("heavy") })
    }

    @Test func applyingEveryTipSettles() {
        var plan = plan, rounds = 0
        while let next = tips(plan).first(where: { $0.improved != nil })?.improved, rounds < 20 {
            #expect(next != plan)
            plan = next; rounds += 1
        }
        #expect(rounds < 20 && plan.days.contains { $0.name == "Legs" })
    }

    @Test func bigLiftsComeFirst() throws {
        var plan = plan
        plan.days[0].exercises.move(from: 3)
        let improved = try #require(tips(plan).first { $0.id.hasPrefix("heavy") }?.improved)
        #expect(improved.days[0].exercises.prefix(3).allSatisfy { $0.exercise!.isCompound })
        #expect(improved.days[0].exercises.count == 5)
    }

    @Test func missingMachinesAreSwapped() throws {
        var profile = Profile()
        profile.unavailable = ["machine-row"]
        let found = tips(plan, profile: profile).filter { $0.id.hasPrefix("missing") }
        #expect(found.count == 2)
        let improved = try #require(found.first?.improved)
        #expect(!improved.days[1].exercises.contains { $0.exerciseID == "machine-row" })
        for count in 1...6 {
            profile.daysPerWeek = count
            #expect(!PlanBuilder.build(for: profile).days.flatMap(\.exercises).contains { $0.exerciseID == "machine-row" })
        }
    }

    @Test func noticesStalls() {
        func history(_ weights: [Double]) -> [Workout] { weights.enumerated().map { done("machine-row", $1, [10], on: days(Double($0) * 4 - 40)) } }
        #expect(tips(plan, history: history([50, 50, 50, 50, 50])).contains { $0.id.hasPrefix("stalled") })
        #expect(!tips(plan, history: history([50, 50, 50, 50, 55])).contains { $0.id.hasPrefix("stalled") })
        #expect(!tips(plan, history: history([50, 50, 50, 50])).contains { $0.id.hasPrefix("stalled") })
    }

    @Test func builtPlansAreLeftAlone() {
        #expect(tips(PlanBuilder.build(for: Profile())).isEmpty)
        for program in ProgramLibrary.all { #expect(tips(program.plan()).isEmpty) }
        #expect(tips(Plan(name: "", detail: "", source: .custom, weeks: 0, days: [PlanDay(name: "A", exercises: [])], adapts: true)).isEmpty)
    }

    @Test func gymCodeIsNotExported() throws {
        var data = AppData()
        data.gym = Gym(name: "G", pass: GymPass(contents: "SECRET", format: .qr))
        #expect(!String(decoding: try DataStore.encoder.encode(data.forExport), as: UTF8.self).contains("SECRET"))
        #expect(data.gym?.pass != nil)
    }
}

private extension [PlannedExercise] {
    /// Moves one exercise to the front.
    mutating func move(from index: Int) { insert(remove(at: index), at: 0) }
}

@Suite struct PlanCodeTests {
    /// Everything except identifiers, which are new on every read.
    func shape(_ plan: Plan) -> [String] {
        plan.days.flatMap { day in [day.name] + day.exercises.enumerated().map { "\($1.options) \($1.summary) \($1.rest) \(day.isLinkedToNext($0))" } }
    }

    @Test func roundTrips() throws {
        let plan = samplePlan(), code = PlanCode.make(plan)
        let read = try PlanCode.read("Here you go:\n  " + code.prefix(100) + "\n" + code.dropFirst(100) + "\n")
        #expect(shape(read.plan) == shape(plan) && read.plan.name == plan.name && read.plan.id != plan.id && read.plan.isOngoing)
        #expect(Set(read.plan.days.flatMap(\.exercises).map(\.id)).count == plan.days.flatMap(\.exercises).count)
        for program in ProgramLibrary.all { #expect(try shape(PlanCode.read(PlanCode.make(program.plan())).plan) == shape(program.plan())) }
    }

    @Test func badCodesAreRefused() {
        let code = PlanCode.make(samplePlan())
        for bad in ["", "hello", "GYMAI1-", "GYMAI1-abc", String(code.dropLast(40)), String(repeating: "x", count: 70_000)] {
            #expect(throws: PlanCode.Problem.self) { try PlanCode.read(bad) }
        }
    }

    @Test func hostileValuesAreLimited() throws {
        let json = #"{"n":"","s":["plank/999/-5/99999/-1/0/plank+nope","nope/1/1/1/1/0/","x"],"d":[{"n":"","x":[0,1,2,99,-1]}],"c":[{"i":"bench-press","n":"Fake","m":"core","w":"time","p":false,"t":""}]}"#
        let read = try PlanCode.read(PlanCode.prefix + Data(json.utf8).base64EncodedString().replacingOccurrences(of: "=", with: "").replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_"))
        let item = try #require(read.plan.days.first?.exercises.first)
        #expect(read.plan.days[0].exercises.count == 1 && read.exercises.isEmpty && read.plan.name == "My Plan" && read.plan.days[0].name == "Day 1")
        #expect(item.sets == 10 && item.low == 1 && item.high == 300 && item.rest == 0 && item.alternates == nil)
    }
}
