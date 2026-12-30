import SwiftUI
import GymCore

/// Adds an exercise that is not in the library, or changes one added before.
struct ExerciseEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    private let existing: Exercise?
    private let coreOnly: Bool
    private let saved: (Exercise) -> Void
    @State private var name: String
    @State private var muscle: MuscleGroup
    @State private var measure: Measure
    @State private var perSide: Bool
    @State private var tip: String

    init(existing: Exercise? = nil, name: String = "", muscle: MuscleGroup? = nil, coreOnly: Bool = false, saved: @escaping (Exercise) -> Void) {
        self.existing = existing; self.coreOnly = coreOnly; self.saved = saved
        _name = State(initialValue: existing?.name ?? name)
        _muscle = State(initialValue: existing?.primary ?? (coreOnly ? .core : muscle ?? .chest))
        _measure = State(initialValue: existing?.measure ?? (coreOnly ? .reps : .weightReps))
        _perSide = State(initialValue: existing?.perSide ?? false)
        _tip = State(initialValue: existing?.cues.first ?? "")
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isTaken: Bool {
        (ExerciseLibrary.all + model.data.myExercises).contains { $0.id != existing?.id && $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame }
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        TextField("Exercise name", text: $name).textInputAutocapitalization(.words)
                    } footer: {
                        if isTaken { Text("You already have an exercise with this name.").foregroundStyle(Palette.ready) }
                    }
                    Section {
                        if !coreOnly {
                            Picker("Main muscle", selection: $muscle) { ForEach(MuscleGroup.allCases) { Text($0.name).tag($0) } }
                        }
                        Picker("What to log", selection: $measure) {
                            Text("Weight and reps").tag(Measure.weightReps)
                            Text("Reps only").tag(Measure.reps)
                            Text("Time").tag(Measure.time)
                        }
                        Toggle("One side at a time", isOn: $perSide)
                    }
                    Section { TextField("Tip or machine settings (optional)", text: $tip, axis: .vertical) }
                }
                .listRowBackground(Palette.surface)
            }
            .page()
            .navigationTitle(existing == nil ? "New Exercise" : "Edit Exercise").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(trimmed.isEmpty || isTaken) }
            }
        }
    }

    private func save() {
        let exercise = if let existing {
            Exercise(customID: existing.id, name: trimmed, muscle: muscle, measure: measure, perSide: perSide, tip: tip)
        } else {
            Exercise(name: trimmed, muscle: muscle, measure: measure, perSide: perSide, tip: tip)
        }
        model.data.save(exercise)
        dismiss()
        saved(exercise)
    }
}
