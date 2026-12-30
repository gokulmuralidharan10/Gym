import Foundation
import Testing
@testable import GymCore

private let now = Date(timeIntervalSince1970: 1_790_000_000)
private func days(_ n: Double) -> Date { now.addingTimeInterval(n * 86_400) }

private func done(_ id: String, _ weight: Double, _ reps: [Int], on date: Date) -> Workout {
    Workout(title: "W", start: date, end: date.addingTimeInterval(1800),
            exercises: [LoggedExercise(exerciseID: id, sets: reps.map { LoggedSet(weight: weight, reps: $0, isDone: true) })])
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
        for i in 0..<10 { data.record(done("bench-press", 60, [8], on: days(-Double(i)))) }
        #expect(CoachPrompt.instructions(data: data, now: now).count < 4500)
    }
}
