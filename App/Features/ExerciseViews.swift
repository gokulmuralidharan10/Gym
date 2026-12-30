import SwiftUI
import GymCore

struct ExercisePicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var replacing: Exercise?
    var coreOnly = false
    let choose: (Exercise) -> Void

    @State private var search = ""
    @State private var muscle: MuscleGroup?
    @State private var onlyMine = true

    init(replacing: Exercise? = nil, coreOnly: Bool = false, choose: @escaping (Exercise) -> Void) {
        self.replacing = replacing; self.coreOnly = coreOnly; self.choose = choose
    }

    var body: some View {
        NavigationStack {
            List {
                if let replacing, search.isEmpty, muscle == nil {
                    let similar = ExerciseLibrary.alternatives(to: replacing, equipment: model.data.profile.equipment)
                    if !similar.isEmpty {
                        Section("Similar to \(replacing.name)") { ForEach(similar) { row($0) } }.listRowBackground(Palette.surface)
                    }
                }
                ForEach(MuscleGroup.allCases.filter { (muscle == nil || $0 == muscle) && (!coreOnly || $0 == .core) }) { group in
                    let items = results.filter { $0.primary == group }
                    if !items.isEmpty {
                        Section(group.name) { ForEach(items) { row($0) } }.listRowBackground(Palette.surface)
                    }
                }
            }
            .page()
            .overlay { if results.isEmpty { ContentUnavailableView.search(text: search) } }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search exercises")
            .navigationTitle(replacing == nil ? "Add Exercise" : "Swap Exercise").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Filter", systemImage: "line.3.horizontal.decrease") {
                        Toggle("Only What I Have", isOn: $onlyMine)
                        if !coreOnly {
                            Picker("Muscle", selection: $muscle) {
                                Text("All Muscles").tag(MuscleGroup?.none)
                                ForEach(MuscleGroup.allCases) { Text($0.name).tag(Optional($0)) }
                            }
                        }
                    }
                }
            }
        }
    }

    private var results: [Exercise] {
        let pool = onlyMine ? ExerciseLibrary.available(with: model.data.profile.equipment) : ExerciseLibrary.all
        return pool.filter { search.isEmpty || $0.name.localizedStandardContains(search) || $0.primary.name.localizedStandardContains(search) }
    }

    private func row(_ exercise: Exercise) -> some View {
        Button {
            choose(exercise)
            dismiss()
        } label: {
            HStack(spacing: 14) {
                ExerciseBadge(exercise: exercise)
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name).font(.headline).foregroundStyle(Palette.ink)
                    Text(exercise.needs.isEmpty ? "No equipment" : exercise.needs.map(\.name).formatted()).font(.subheadline).foregroundStyle(Palette.secondary)
                }
            }
        }
    }
}

struct ExerciseDetail: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let exercise: Exercise

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label("Mainly \(exercise.primary.name.lowercased())" + (exercise.secondary.isEmpty ? "" : ", also \(exercise.secondary.map { $0.name.lowercased() }.formatted())"),
                          systemImage: exercise.primary.symbol)
                        .foregroundStyle(Palette.secondary)
                    ForEach(Array(exercise.cues.enumerated()), id: \.offset) { index, cue in
                        HStack(alignment: .firstTextBaseline, spacing: 16) {
                            Text("\(index + 1)").font(.display(.title2, .black)).foregroundStyle(Palette.accent)
                            Text(cue).font(.title3).foregroundStyle(Palette.ink)
                        }
                        .card()
                        .accessibilityElement(children: .combine)
                    }
                    if let best = Stats.records(in: model.data.workouts).first(where: { $0.exercise.id == exercise.id }) {
                        SectionTitle("Your best").padding(.top, 8)
                        RecordRow(record: best, unit: model.data.profile.unit)
                    }
                }
                .padding(20)
                .readableWidth()
            }
            .page()
            .navigationTitle(exercise.name)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
