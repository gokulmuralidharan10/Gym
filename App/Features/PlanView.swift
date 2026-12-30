import SwiftUI
import GymCore

struct PlanView: View {
    @Environment(AppModel.self) private var model
    @State private var candidate: Plan?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let plan = model.data.plan { current(plan) }
                    SectionTitle(model.data.plan == nil ? "Choose a plan" : "Change plan").padding(.top, 16)
                    choice("Adaptive plan", "Built for your goal, days and equipment. Adjusts as you log.", "wand.and.stars") {
                        candidate = PlanBuilder.build(for: model.data.profile)
                    }
                    NavigationLink { ProgramsView() } label: { ChoiceLabel(title: "Programs", detail: "Proven routines to follow as written.", symbol: "books.vertical.fill") }
                        .buttonStyle(.plain)
                    NavigationLink { CoachView() } label: { ChoiceLabel(title: "Coach", detail: "Describe what you want and get a plan. Runs privately on your iPhone.", symbol: "bubble.left.and.text.bubble.right.fill") }
                        .buttonStyle(.plain)
                }
                .padding(.horizontal, 20).padding(.bottom, 32)
                .readableWidth()
            }
            .page()
            .navigationTitle("Plan")
            .sheet(item: $candidate) { PlanPreview(plan: $0) }
        }
    }

    @ViewBuilder private func current(_ plan: Plan) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(plan.name).font(.display(.title, .black)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            Text(plan.detail).foregroundStyle(Palette.secondary)
            ProgressView(value: plan.progress).tint(Palette.accent).accessibilityHidden(true)
            Text(plan.isFinished ? "Complete" : "Week \(plan.currentWeek) of \(plan.weeks), \(plan.completed) of \(plan.totalWorkouts) workouts done")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.secondary)
            if plan.isRecoveryWeek {
                Label("Recovery week. Weights are lighter on purpose.", systemImage: "leaf.fill").font(.subheadline).foregroundStyle(Palette.ink)
            }
        }
        .card()
        ForEach(plan.days) { day in
            NavigationLink { DayView(dayID: day.id) } label: {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(day.name).font(.headline).foregroundStyle(Palette.ink)
                        Text("\(day.exercises.count) exercises, about \(day.estimatedMinutes) min").font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if day.id == plan.nextDay?.id && !plan.isFinished {
                        Text("Next").font(.subheadline.bold()).foregroundStyle(Palette.onLime)
                            .padding(.horizontal, 12).padding(.vertical, 6).background(Palette.lime, in: .capsule)
                    }
                    Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Palette.secondary).accessibilityHidden(true)
                }
                .card(padding: 18)
            }
            .buttonStyle(.plain)
        }
    }

    private func choice(_ title: String, _ detail: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { ChoiceLabel(title: title, detail: detail, symbol: symbol) }.buttonStyle(.plain)
    }
}

struct ChoiceLabel: View {
    let title: String
    let detail: String
    let symbol: String
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: symbol).font(.title2).foregroundStyle(Palette.accent).frame(minWidth: 36).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline).foregroundStyle(Palette.ink)
                Text(detail).font(.subheadline).foregroundStyle(Palette.secondary)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Palette.secondary).accessibilityHidden(true)
        }
        .card(padding: 18)
    }
}

/// One day of the current plan. Exercises can be changed, reordered or swapped.
struct DayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let dayID: UUID
    @State private var editing: PlannedExercise?
    @State private var showsPicker = false

    private var index: Int? { model.data.plan?.days.firstIndex { $0.id == dayID } }

    var body: some View {
        if let plan = model.data.plan, let index {
            let day = plan.days[index]
            List {
                Section {
                    ForEach(day.exercises) { item in
                        Button { editing = item } label: { PlannedRow(item: item) }
                            .accessibilityHint("Double tap to change")
                    }
                    .onMove { model.data.plan?.days[index].exercises.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { model.data.plan?.days[index].exercises.remove(atOffsets: $0) }
                    Button("Add Exercise", systemImage: "plus") { showsPicker = true }.font(.body.weight(.semibold)).foregroundStyle(Palette.accent)
                } footer: {
                    Text("About \(day.estimatedMinutes) min. Tap an exercise to change it.").foregroundStyle(Palette.secondary)
                }
                .listRowBackground(Palette.surface)
            }
            .page()
            .navigationTitle(day.name)
            .toolbar { EditButton() }
            .safeAreaBar(edge: .bottom) {
                Button(model.data.active == nil ? "Start \(day.name)" : "Resume Workout", systemImage: "play.fill") { model.start(model.preview(day, of: plan)) }
                    .buttonStyle(.primary).disabled(day.exercises.isEmpty && model.data.active == nil)
                    .padding(.horizontal, 20).padding(.bottom, 8).readableWidth()
            }
            .sheet(item: $editing) { item in
                PlannedEditor(item: item) { changed in
                    if let row = model.data.plan?.days[index].exercises.firstIndex(where: { $0.id == item.id }) {
                        model.data.plan?.days[index].exercises[row] = changed
                    }
                }
            }
            .sheet(isPresented: $showsPicker) {
                ExercisePicker { model.data.plan?.days[index].exercises.append(PlanBuilder.target(for: $0, profile: model.data.profile)) }
            }
            .onDisappear { model.syncWatch() }
        }
    }
}

struct PlannedRow: View {
    let item: PlannedExercise
    var body: some View {
        if let exercise = item.exercise {
            HStack(spacing: 14) {
                ExerciseBadge(exercise: exercise)
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name).font(.headline).foregroundStyle(Palette.ink)
                    Text(item.summary).font(.subheadline.monospacedDigit()).foregroundStyle(Palette.secondary).accessibilityLabel(item.spoken)
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
        }
    }
}

private struct PlannedEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var item: PlannedExercise
    let save: (PlannedExercise) -> Void
    @State private var showsSwap = false
    @Environment(AppModel.self) private var model

    var body: some View {
        let timed = item.exercise?.measure == .time
        NavigationStack {
            Form {
                Section {
                    Stepper("Sets: \(item.sets)", value: $item.sets, in: 1...10)
                    Stepper(timed ? "From: \(item.low) seconds" : "From: \(item.low) reps", value: $item.low, in: 1...item.high, step: 1)
                    Stepper(timed ? "To: \(item.high) seconds" : "To: \(item.high) reps", value: $item.high, in: item.low...300, step: 1)
                    Stepper("Rest: \(item.rest) seconds", value: $item.rest, in: 0...600, step: 15)
                }
                Section { Button("Swap Exercise", systemImage: "arrow.triangle.2.circlepath") { showsSwap = true } }
            }
            .page()
            .navigationTitle(item.exercise?.name ?? "").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save(item); dismiss() } }
            }
            .sheet(isPresented: $showsSwap) {
                ExercisePicker(replacing: item.exercise) { new in
                    let target = PlanBuilder.target(for: new, profile: model.data.profile)
                    item.exerciseID = new.id; item.sets = target.sets; item.low = target.low; item.high = target.high; item.rest = target.rest
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Shows a plan in full before anything changes.
struct PlanPreview: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let plan: Plan
    var note: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(plan.detail).font(.title3).foregroundStyle(Palette.secondary)
                    Label("\(plan.weeks) weeks, \(plan.days.count) \(plan.days.count == 1 ? "workout" : "workouts") a week", systemImage: "calendar").font(.headline).foregroundStyle(Palette.ink)
                    if let note { Label(note, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Palette.ready) }
                    ForEach(plan.days) { day in
                        VStack(alignment: .leading, spacing: 12) {
                            Text(day.name).font(.display(.title3, .bold)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                            ForEach(day.exercises) { PlannedRow(item: $0) }
                        }
                        .card()
                    }
                }
                .padding(20)
                .readableWidth()
            }
            .page()
            .navigationTitle(plan.name)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } } }
            .safeAreaBar(edge: .bottom) {
                VStack(spacing: 8) {
                    if let old = model.data.plan, old.completed > 0, !old.isFinished {
                        Text("This replaces \(old.name). Your workout history stays.").font(.footnote).foregroundStyle(Palette.secondary)
                    }
                    Button("Follow This Plan") {
                        model.follow(plan)
                        dismiss()
                    }
                    .buttonStyle(.primary)
                }
                .padding(.horizontal, 20).padding(.bottom, 8).readableWidth()
            }
        }
    }
}

struct ProgramsView: View {
    @Environment(AppModel.self) private var model
    @State private var selected: Program?

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                ForEach(ProgramLibrary.all) { program in
                    Button { selected = program } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(program.name).font(.display(.title2)).foregroundStyle(Palette.ink)
                            Text(program.detail).foregroundStyle(Palette.secondary)
                            Text("\(program.level.name), \(program.days.count) days a week, \(program.weeks) weeks").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.accent)
                            if let missing = missing(program) {
                                Label(missing, systemImage: "exclamationmark.triangle.fill").font(.subheadline).foregroundStyle(Palette.ready)
                            }
                        }
                        .multilineTextAlignment(.leading)
                        .card()
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 32)
            .readableWidth()
        }
        .page()
        .navigationTitle("Programs")
        .sheet(item: $selected) { PlanPreview(plan: $0.plan(), note: missing($0)) }
    }

    private func missing(_ program: Program) -> String? {
        let missing = program.needs.subtracting(model.data.profile.equipment)
        return missing.isEmpty ? nil : "Also needs: \(missing.map { $0.name.lowercased() }.sorted().formatted())"
    }
}
