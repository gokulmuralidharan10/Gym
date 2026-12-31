import SwiftUI
import GymCore

/// Builds a plan from nothing, or changes the days of the current one.
struct PlanEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    private let original: Plan
    private let isNew: Bool
    @State private var draft: Plan
    @State private var confirmsCancel = false

    /// Pass nil to start a new plan.
    init(plan: Plan?) {
        let start = plan ?? Plan(name: "My Plan", detail: "Your own plan. Weights and reps adjust to what you log.", source: .custom, weeks: 0,
                                 days: [PlanDay(name: "Day 1", exercises: [])], adapts: true)
        original = start
        isNew = plan == nil
        _draft = State(initialValue: start)
    }

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section { TextField("Plan name", text: $draft.name) } header: { Text("Name").foregroundStyle(Palette.secondary) }
                    Section {
                        ForEach($draft.days) { $day in
                            NavigationLink { DayEditor(day: $day).navigationTitle(day.name).toolbar { EditButton() } } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(day.name).font(.headline).foregroundStyle(Palette.ink)
                                    Text(day.summary).font(.subheadline).foregroundStyle(Palette.secondary)
                                }
                            }
                        }
                        .onMove { draft.days.move(fromOffsets: $0, toOffset: $1) }
                        .onDelete { draft.days.remove(atOffsets: $0) }
                        Button("Add Day", systemImage: "plus") { draft.days.append(PlanDay(name: "Day \(draft.days.count + 1)", exercises: [])) }
                            .font(.body.weight(.semibold)).foregroundStyle(Palette.accent)
                    } header: { Text("Days, in the order you do them").foregroundStyle(Palette.secondary) } footer: {
                        Text("Tap a day to name it and choose its exercises.").foregroundStyle(Palette.secondary)
                    }
                }
                .listRowBackground(Palette.surface)
            }
            .page()
            .navigationTitle(isNew ? "New Plan" : "Edit Plan").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { if draft == original { dismiss() } else { confirmsCancel = true } }
                        .confirmationDialog("Discard your changes?", isPresented: $confirmsCancel, titleVisibility: .visible) {
                            Button("Discard Changes", role: .destructive) { dismiss() }
                        }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(!canSave) }
            }
        }
        .interactiveDismissDisabled(draft != original)
    }

    private var canSave: Bool {
        !draft.name.trimmingCharacters(in: .whitespaces).isEmpty && !draft.days.isEmpty && draft.days.contains { !$0.exercises.isEmpty }
    }

    private func save() {
        if isNew {
            model.follow(draft)
        } else if var plan = model.data.plan, plan.id == draft.id {
            plan.name = draft.name
            plan.setDays(draft.days)
            model.follow(plan)
        }
        dismiss()
    }
}

extension PlanDay {
    var summary: String {
        exercises.isEmpty ? "No exercises yet" : "\(exercises.count) \(exercises.count == 1 ? "exercise" : "exercises"), about \(estimatedMinutes) min"
    }
}

/// The exercises of one day: add, change, reorder, link or swap.
struct DayEditor: View {
    @Environment(AppModel.self) private var model
    @Binding var day: PlanDay
    @State private var editing: PlannedExercise?
    @State private var showsPicker = false

    var body: some View {
        List {
            Group {
                Section { TextField("Day name", text: $day.name) } header: { Text("Name").foregroundStyle(Palette.secondary) }
                Section {
                    ForEach(Array(day.exercises.enumerated()), id: \.element.id) { index, item in
                        Button { editing = item } label: { PlannedRow(item: item, inSuperset: day.isInSuperset(index)) }
                            .accessibilityHint("Double tap to change")
                    }
                    .onMove { day.exercises.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { day.exercises.remove(atOffsets: $0) }
                    Button("Add Exercise", systemImage: "plus") { showsPicker = true }.font(.body.weight(.semibold)).foregroundStyle(Palette.accent)
                } header: { Text("Exercises").foregroundStyle(Palette.secondary) } footer: {
                    if !day.exercises.isEmpty {
                        Text("About \(day.estimatedMinutes) min. Tap an exercise to change sets, link a superset or let exercises take turns.").foregroundStyle(Palette.secondary)
                    }
                }
            }
            .listRowBackground(Palette.surface)
        }
        .page()
        .sheet(item: $editing) { item in
            let index = day.exercises.firstIndex { $0.id == item.id } ?? 0
            PlannedEditor(item: item, isLinked: day.isLinkedToNext(index),
                          nextName: day.exercises.indices.contains(index + 1) ? day.exercises[index + 1].exercise?.name : nil) { changed, linked in
                guard let row = day.exercises.firstIndex(where: { $0.id == item.id }) else { return }
                day.exercises[row] = changed
                day.setLinkedToNext(row, linked)
            }
        }
        .sheet(isPresented: $showsPicker) {
            ExercisePicker { day.exercises.append(PlanBuilder.target(for: $0, profile: model.data.profile)) }
        }
    }
}

struct PlannedRow: View {
    @Environment(AppModel.self) private var model
    let item: PlannedExercise
    var inSuperset = false

    var body: some View {
        // Read here so renaming an added exercise refreshes the row.
        let _ = model.data.customExercises
        if let exercise = item.exercise {
            HStack(spacing: 14) {
                ExerciseBadge(exercise: exercise)
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name).font(.headline).foregroundStyle(Palette.ink)
                    Text(item.summary).font(.subheadline.monospacedDigit()).foregroundStyle(Palette.secondary).accessibilityLabel(item.spoken)
                    if inSuperset { HStack(spacing: 5) {
                            Image(systemName: "link").accessibilityHidden(true)
                            Text("Superset")
                        }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.accent) }
                    if item.options.count > 1 {
                        Text("Takes turns with \(item.options.dropFirst().compactMap { ExerciseLibrary[$0]?.name }.formatted())").font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
        }
    }
}

private struct PlannedEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model
    @State var item: PlannedExercise
    @State var isLinked: Bool
    let nextName: String?
    let save: (PlannedExercise, Bool) -> Void
    @State private var showsSwap = false
    @State private var showsAlternate = false
    @State private var showsGuide = false

    var body: some View {
        let timed = item.exercise?.measure == .time
        NavigationStack {
            Form {
                Group {
                    Section {
                        Stepper("Sets: \(item.sets)", value: $item.sets, in: 1...10)
                        Stepper(timed ? "From: \(item.low) seconds" : "From: \(item.low) reps", value: $item.low, in: 1...item.high, step: 1)
                        Stepper(timed ? "To: \(item.high) seconds" : "To: \(item.high) reps", value: $item.high, in: item.low...300, step: 1)
                        Stepper("Rest: \(item.rest) seconds", value: $item.rest, in: 0...600, step: 15)
                    }
                    if let nextName {
                        Section { Toggle("Superset with \(nextName)", isOn: $isLinked) } footer: {
                            Text("Do one set of each back to back, then rest.").foregroundStyle(Palette.secondary)
                        }
                    }
                    Section {
                        ForEach(item.options.dropFirst().filter { ExerciseLibrary[$0] != nil }, id: \.self) { Text(ExerciseLibrary[$0]?.name ?? "") }
                            .onDelete { offsets in
                                var left = Array(item.options.dropFirst().filter { ExerciseLibrary[$0] != nil })
                                left.remove(atOffsets: offsets)
                                item.alternates = left.isEmpty ? nil : left
                            }
                        Button("Add an Exercise to Take Turns", systemImage: "plus") { showsAlternate = true }.foregroundStyle(Palette.accent)
                    } header: { Text("Take turns").foregroundStyle(Palette.secondary) } footer: {
                        Text("Each workout uses the one you did longest ago. You can still pick another before your first set.").foregroundStyle(Palette.secondary)
                    }
                    Section {
                        if item.exercise?.hasGuide == true { Button("How to Do It", systemImage: "info.circle") { showsGuide = true }.foregroundStyle(Palette.accent) }
                        Button("Swap Exercise", systemImage: "arrow.triangle.2.circlepath") { showsSwap = true }.foregroundStyle(Palette.accent)
                    }
                }
                .listRowBackground(Palette.surface)
            }
            .page()
            .navigationTitle(item.exercise?.name ?? "").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save(item, isLinked); dismiss() } }
            }
            .sheet(isPresented: $showsSwap) {
                ExercisePicker(replacing: item.exercise) { new in
                    let target = PlanBuilder.target(for: new, profile: model.data.profile)
                    item.exerciseID = new.id; item.sets = target.sets; item.low = target.low; item.high = target.high; item.rest = target.rest
                    item.alternates = item.alternates?.filter { $0 != new.id }
                }
            }
            .sheet(isPresented: $showsGuide) { if let exercise = item.exercise { ExerciseDetail(exercise: exercise) } }
            .sheet(isPresented: $showsAlternate) {
                ExercisePicker(similarTo: item.exercise) { new in
                    if !item.options.contains(new.id) { item.alternates = Array(item.options.dropFirst()) + [new.id] }
                }
            }
        }
    }
}

/// Ways to improve the current plan, each with a button that makes the change.
struct PlanTipsView: View {
    @Environment(AppModel.self) private var model
    @State private var before: Plan?

    var body: some View {
        let tips = model.data.planTips
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let before {
                    Button("Undo Last Change", systemImage: "arrow.uturn.backward") {
                        model.follow(before)
                        self.before = nil
                    }
                    .buttonStyle(.soft)
                }
                if tips.isEmpty {
                    Label("Nothing to improve right now. New tips appear as you log workouts.", systemImage: "checkmark.circle.fill")
                        .font(.headline).foregroundStyle(Palette.ink).card()
                }
                ForEach(tips) { tip in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(tip.title).font(.display(.title3, .bold)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                        Text(tip.detail).foregroundStyle(Palette.secondary)
                        AdaptiveStack {
                            if let action = tip.action, let improved = tip.improved {
                                Button(action) {
                                    before = model.data.plan
                                    model.follow(improved)
                                    AccessibilityNotification.Announcement("Plan updated").post()
                                }
                                .buttonStyle(SoftButtonStyle(fill: Palette.action, label: Palette.onAction))
                            }
                            Button("Hide") { model.data.hiddenTips.insert(tip.id) }.buttonStyle(.soft).accessibilityLabel("Hide tip: \(tip.title)")
                        }
                    }
                    .card()
                }
                Text("General guidance, not medical advice. Keep anything that already works for you.").font(.footnote).foregroundStyle(Palette.secondary)
            }
            .padding(.horizontal, 20).padding(.bottom, 32)
            .readableWidth()
        }
        .page()
        .navigationTitle("Improve Your Plan").navigationBarTitleDisplayMode(.inline)
    }
}
