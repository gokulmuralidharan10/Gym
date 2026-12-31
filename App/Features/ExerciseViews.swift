import SwiftUI
import GymCore

struct ExercisePicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var replacing: Exercise?
    var similarTo: Exercise?
    var coreOnly = false
    let choose: (Exercise) -> Void

    @State private var search = ""
    @State private var muscle: MuscleGroup?
    @State private var onlyMine = true
    @State private var creates = false
    @State private var editing: Exercise?
    @State private var shown: Exercise?

    init(replacing: Exercise? = nil, similarTo: Exercise? = nil, coreOnly: Bool = false, choose: @escaping (Exercise) -> Void) {
        self.replacing = replacing; self.similarTo = similarTo ?? replacing; self.coreOnly = coreOnly; self.choose = choose
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if results.isEmpty && mine.isEmpty { Text("Nothing matches. You can add it yourself.").foregroundStyle(Palette.secondary) }
#if VARIANT_A
                    Button { creates = true } label: {
                        Label { Text(typed.isEmpty ? "Create Your Own" : "Create \u{201C}\(typed)\u{201D}").fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "plus") }
                    }
                    .font(.body.weight(.semibold)).foregroundStyle(Palette.accent)
#elseif VARIANT_B
                    Button { creates = true } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "plus").accessibilityHidden(true)
                            Text(typed.isEmpty ? "Create Your Own" : "Create \u{201C}\(typed)\u{201D}")
                                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 4)
                    }
                    .font(.body.weight(.semibold)).foregroundStyle(Palette.accent)
#else
                    Button(typed.isEmpty ? "Create Your Own" : "Create \u{201C}\(typed)\u{201D}", systemImage: "plus") { creates = true }
                        .font(.body.weight(.semibold)).foregroundStyle(Palette.accent)
#endif
                }
                .listRowBackground(Palette.surface)
                if !mine.isEmpty {
                    Section("My exercises") {
                        ForEach(mine) { exercise in
                            row(exercise).swipeActions {
                                Button("Delete", systemImage: "trash", role: .destructive) { model.data.hiddenExercises.insert(exercise.id) }
                                Button("Edit", systemImage: "pencil") { editing = exercise }
                            }
                            .contextMenu {
                                Button("Edit", systemImage: "pencil") { editing = exercise }
                                Button("Delete", systemImage: "trash", role: .destructive) { model.data.hiddenExercises.insert(exercise.id) }
                            }
                        }
                    }
                    .listRowBackground(Palette.surface)
                }
                if let similarTo, search.isEmpty, muscle == nil {
                    let similar = ExerciseLibrary.alternatives(to: similarTo, profile: model.data.profile)
                    if !similar.isEmpty {
                        Section("Similar to \(similarTo.name)") { ForEach(similar) { row($0) } }.listRowBackground(Palette.surface)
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
            .sheet(isPresented: $creates) {
                ExerciseEditor(name: typed, muscle: muscle ?? similarTo?.primary, coreOnly: coreOnly) { new in
                    choose(new)
                    dismiss()
                }
            }
            .sheet(item: $editing) { ExerciseEditor(existing: $0) { _ in } }
            .sheet(item: $shown) { ExerciseDetail(exercise: $0) }
        }
    }

    private var typed: String { search.trimmingCharacters(in: .whitespaces) }

    private var mine: [Exercise] { matching(model.data.myExercises) }
    private var results: [Exercise] { matching(onlyMine ? ExerciseLibrary.available(for: model.data.profile) : ExerciseLibrary.all) }

    private func matching(_ pool: [Exercise]) -> [Exercise] {
        pool.filter { (!coreOnly || $0.primary == .core) && (muscle == nil || $0.primary == muscle) }.filter { search.isEmpty || $0.name.localizedStandardContains(search) || $0.primary.name.localizedStandardContains(search) }
    }

    private func row(_ exercise: Exercise) -> some View {
        HStack(spacing: 8) {
            Button {
                choose(exercise)
                dismiss()
            } label: { label(exercise) }
                .buttonStyle(.plain)
            if exercise.hasGuide {
                Button("How to do \(exercise.name)", systemImage: "info.circle") { shown = exercise }
                    .labelStyle(.iconOnly).font(.title3).foregroundStyle(Palette.accent)
                    .frame(minWidth: 44, minHeight: 44).contentShape(.rect)
                    .buttonStyle(.plain)
            }
        }
    }

    private func label(_ exercise: Exercise) -> some View {
            HStack(spacing: 14) {
                ExerciseBadge(exercise: exercise)
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name).font(.headline).foregroundStyle(Palette.ink)
                    Text(exercise.isCustom ? "\(exercise.primary.name), added by you" : exercise.needs.isEmpty ? "No equipment" : exercise.needs.map(\.name).formatted()).font(.subheadline).foregroundStyle(Palette.secondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
    }
}

extension Exercise {
    /// Whether How to Do It has anything to show. An exercise the person added may have neither a drawing nor a tip.
    var hasGuide: Bool { drawing != nil || !cues.isEmpty }
}

struct ExerciseDetail: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let exercise: Exercise

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(exercise.name).font(.display(.title)).foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    if let drawing = exercise.drawing { ExerciseDemo(exercise: exercise, drawing: drawing) }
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
            .navigationTitle("How to Do It").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
