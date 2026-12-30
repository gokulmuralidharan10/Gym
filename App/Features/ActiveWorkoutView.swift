import SwiftUI
import GymCore

/// One exercise at a time: big numbers, one big button, everything else out of the way.
struct ActiveWorkoutView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var currentID: UUID?
    @State private var showsList = false
    @State private var showsPicker = false
    @State private var confirmsFinish = false
    @State private var confirmsDiscard = false

    var body: some View {
        NavigationStack {
            Group {
                if let active = model.data.active {
                    if let entry = active.exercises.first(where: { $0.id == currentID }) ?? active.exercises.first {
                        ExercisePage(entry: entry, position: position(of: entry, in: active), count: active.exercises.count) { offset in
                            move(offset, from: entry, in: active)
                        } show: { id in
                            if id != entry.id { withAnimation(reduceMotion ? nil : .snappy) { currentID = id } }
                        }
                        .id(entry.id)
                        .transition(.opacity)
                    } else {
                        ContentUnavailableView {
                            Label("Add your first exercise", systemImage: "dumbbell")
                        } description: {
                            Text("Your last weights and reps fill in on their own.")
                        } actions: {
                            Button("Add Exercise") { showsPicker = true }.buttonStyle(.primary)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .page()
            .navigationTitle(model.data.active?.title ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .sheet(isPresented: $showsList) { WorkoutOutline(currentID: $currentID) }
            .sheet(isPresented: $showsPicker) {
                ExercisePicker { exercise in
                    model.add(exercise)
                    currentID = model.data.active?.exercises.last?.id
                }
            }
        }
        .onAppear {
            if currentID == nil { currentID = (model.data.active?.exercises.first { !$0.isComplete } ?? model.data.active?.exercises.first)?.id }
            UIApplication.shared.isIdleTimerDisabled = model.data.settings.keepAwake
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Hide Workout", systemImage: "chevron.down") { model.showsWorkout = false }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu("Workout Options", systemImage: "ellipsis") {
                Button("All Exercises", systemImage: "list.bullet") { showsList = true }
                Button("Add Exercise", systemImage: "plus") { showsPicker = true }
                Divider()
                Button("Discard Workout", systemImage: "trash", role: .destructive) { confirmsDiscard = true }
            }
            .confirmationDialog("Discard this workout?", isPresented: $confirmsDiscard, titleVisibility: .visible) {
                Button("Discard Workout", role: .destructive) { model.discardWorkout() }
            } message: { Text("The sets you logged will be lost.") }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button("Finish") {
                if model.data.active?.doneSets == model.data.active?.totalSets { model.finishWorkout() } else { confirmsFinish = true }
            }
            .fontWeight(.bold)
            .disabled((model.data.active?.doneSets ?? 0) == 0)
            .confirmationDialog("Finish now?", isPresented: $confirmsFinish, titleVisibility: .visible) {
                Button("Finish Workout") { model.finishWorkout() }
            } message: { Text("Only the sets you logged are saved.") }
        }
    }

    private func position(of entry: LoggedExercise, in active: Workout) -> Int {
        (active.exercises.firstIndex { $0.id == entry.id } ?? 0) + 1
    }

    private func move(_ offset: Int, from entry: LoggedExercise, in active: Workout) {
        let index = position(of: entry, in: active) - 1 + offset
        guard active.exercises.indices.contains(index) else { return }
        withAnimation(reduceMotion ? nil : .snappy) { currentID = active.exercises[index].id }
    }
}

private struct ExercisePage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let entry: LoggedExercise
    let position: Int
    let count: Int
    let move: (Int) -> Void
    let show: (UUID) -> Void

    @State private var selectedID: UUID?
    @State private var showsDetail = false
    @State private var showsSwap = false

    private var current: LoggedSet? {
        entry.sets.first { $0.id == selectedID } ?? entry.nextSetIndex.map { entry.sets[$0] } ?? entry.sets.last
    }

    var body: some View {
        if let exercise = entry.exercise {
            ScrollView {
                VStack(spacing: 20) {
                    header(exercise)
                    turns
                    if let set = current { SetEditor(entry: entry, exercise: exercise, set: set) }
                    if let suggestion = model.suggestion(for: entry) { SuggestionNote(suggestion: suggestion) }
                    lastTime(exercise)
                    sets(exercise)
                    TextField("Note", text: Binding(get: { entry.note }, set: { text in model.editEntry(entry.id) { $0.note = text } }), axis: .vertical)
                        .card(padding: 16)
                }
                .padding(.horizontal, 20).padding(.bottom, 24)
                .readableWidth()
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaBar(edge: .bottom) { bottomBar(exercise) }
            .sheet(isPresented: $showsDetail) { ExerciseDetail(exercise: exercise) }
            .sheet(isPresented: $showsSwap) {
                ExercisePicker(replacing: exercise) { new in
                    let fresh = model.entry(for: new)
                    model.editEntry(entry.id) { $0.exerciseID = new.id; $0.sets = fresh.sets
                        // A swap keeps its place in a superset.
                        let superset = $0.target?.superset
                        $0.target = fresh.target
                        $0.target?.superset = superset
                    }
                }
            }
        }
    }

    private func header(_ exercise: Exercise) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button("Previous Exercise", systemImage: "chevron.left") { move(-1) }.disabled(position == 1)
                Spacer()
                VStack(spacing: 2) {
                    Text("Exercise \(position) of \(count)").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.secondary)
                    if let start = model.data.active?.start {
                        Text(start, style: .timer).font(.subheadline.monospacedDigit()).foregroundStyle(Palette.secondary)
                            .multilineTextAlignment(.center)
                            .accessibilityLabel("Workout time").accessibilityValue(Text(start, style: .timer))
                    }
                }
                Spacer()
                Button("Next Exercise", systemImage: "chevron.right") { move(1) }.disabled(position == count)
            }
            .font(.body.bold())
            .buttonStyle(CircleButtonStyle())
            AdaptiveStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(exercise.name).font(.system(.largeTitle, design: .rounded, weight: .black)).foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if let target = entry.target {
                        Text(target.summary + (exercise.perSide ? " per side" : "")).font(.headline).foregroundStyle(Palette.secondary)
                            .accessibilityLabel("Goal: \(target.spoken)")
                    }
                    if let partners { Label("Superset with \(partners)", systemImage: "link").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.accent) }
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                let controls = typeSize.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 10))
                controls {
                    if let drawing = exercise.drawing {
                        Button { showsDetail = true } label: {
                            ExerciseStill(drawing: drawing, moment: drawing.poster).padding(6)
                                .frame(width: 64, height: 64)
                                .background(Palette.raised, in: .rect(cornerRadius: 18, style: .continuous))
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("How to do \(exercise.name)")
                    }
                    Menu {
                        Button("How to Do It", systemImage: "info.circle") { showsDetail = true }
                        Button("Swap Exercise", systemImage: "arrow.triangle.2.circlepath") { showsSwap = true }
                        Button("Remove Exercise", systemImage: "trash", role: .destructive) {
                            model.data.active?.exercises.removeAll { $0.id == entry.id }
                        }
                    } label: {
                        Label("Exercise Options", systemImage: "ellipsis").labelStyle(.iconOnly).font(.body.bold())
                    }
                    .buttonStyle(CircleButtonStyle())
                }
            }
        }
        .padding(.top, 4)
    }

    /// Names of the exercises done back to back with this one.
    private var partners: String? {
        guard let active = model.data.active, let index = active.exercises.firstIndex(where: { $0.id == entry.id }) else { return nil }
        let names = active.superset(at: index).filter { $0 != index }.compactMap { active.exercises[$0].exercise?.name }
        return names.isEmpty ? nil : names.formatted()
    }

    /// Exercises that take turns here. Only offered before the first set, so logged sets never change exercise.
    @ViewBuilder private var turns: some View {
        if let options = entry.target?.options, options.count > 1, entry.doneSets == 0 {
            Menu {
                ForEach(options.dropFirst().compactMap { ExerciseLibrary[$0] }) { option in
                    Button(option.name) { model.choose(option.id, for: entry) }
                }
            } label: {
                Label("Do Another One Today", systemImage: "arrow.triangle.2.circlepath")
            }
            .buttonStyle(.soft)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private func lastTime(_ exercise: Exercise) -> some View {
        let sets = model.lastTime(exercise)
        if !sets.isEmpty {
            let unit = model.data.profile.unit
            Text("Last time: \(sets.map { $0.text(measure: exercise.measure, unit: unit) }.joined(separator: ", "))")
                .font(.subheadline.monospacedDigit()).foregroundStyle(Palette.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6)
                .accessibilityLabel("Last time: \(sets.map { $0.spoken(measure: exercise.measure, unit: unit) }.joined(separator: "; "))")
        }
    }

    private func sets(_ exercise: Exercise) -> some View {
        VStack(spacing: 4) {
            ForEach(Array(entry.sets.enumerated()), id: \.element.id) { index, set in
                SetRow(index: index, set: set, exercise: exercise, unit: model.data.profile.unit, isCurrent: set.id == current?.id) {
                    selectedID = set.id
                }
                .contextMenu { options(set) }
                .accessibilityActions { options(set) }
            }
            Button("Add Set", systemImage: "plus") {
                model.editEntry(entry.id) { entry in
                    let last = entry.sets.last
                    entry.sets.append(LoggedSet(weight: last?.weight ?? 0, reps: last?.reps ?? 0, seconds: last?.seconds ?? 0))
                }
                selectedID = nil
            }
            .font(.body.weight(.semibold)).foregroundStyle(Palette.accent)
            .frame(maxWidth: .infinity, minHeight: 48)
        }
        .card(padding: 10)
    }

    @ViewBuilder private func options(_ set: LoggedSet) -> some View {
        if set.isDone { Button("Mark as Not Done", systemImage: "arrow.uturn.backward") { model.updateSet(set.id, in: entry.id) { $0.isDone = false } } }
        Button(set.isWarmup ? "Count as Working Set" : "Mark as Warm-Up", systemImage: "flame") { model.updateSet(set.id, in: entry.id) { $0.isWarmup.toggle() } }
        if entry.sets.count > 1 {
            Button("Delete Set", systemImage: "trash", role: .destructive) { model.editEntry(entry.id) { $0.sets.removeAll { $0.id == set.id } } }
        }
    }

    private func bottomBar(_ exercise: Exercise) -> some View {
        VStack(spacing: 12) {
            if let rest = model.rest { RestBar(rest: rest) }
            if let set = current {
                if entry.isComplete && (selectedID == nil) {
                    Button(position == count ? "Exercise Done" : "Next Exercise") { move(1) }.buttonStyle(.primary).disabled(position == count)
                } else {
                    Button(set.isDone ? "Save Changes" : "Log Set \((entry.sets.firstIndex { $0.id == set.id } ?? 0) + 1)") {
                        if !set.isDone, let next = model.complete(set.id, in: entry) { show(next) }
                        selectedID = nil
                    }
                    .buttonStyle(.primary)
                }
            }
        }
        .padding(.horizontal, 20).padding(.bottom, 8)
        .readableWidth()
    }
}

private struct SetRow: View {
    let index: Int
    let set: LoggedSet
    let exercise: Exercise
    let unit: WeightUnit
    let isCurrent: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            HStack(spacing: 14) {
                Image(systemName: set.isDone ? "checkmark.circle.fill" : isCurrent ? "circle.inset.filled" : "circle")
                    .font(.title3).foregroundStyle(set.isDone || isCurrent ? Palette.accent : Palette.secondary)
                Text(set.isWarmup ? "Warm-up" : "Set \(index + 1)").foregroundStyle(Palette.secondary)
                Spacer()
                Text(set.text(measure: exercise.measure, unit: unit)).fontWeight(.bold).monospacedDigit().foregroundStyle(Palette.ink)
            }
            .padding(.horizontal, 12).frame(minHeight: 50)
            .background(isCurrent ? Palette.raised : .clear, in: .rect(cornerRadius: 16, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(set.isWarmup ? "Warm-up set \(index + 1)" : "Set \(index + 1)")
        .accessibilityValue(set.spoken(measure: exercise.measure, unit: unit) + (set.isDone ? ", done" : ", not done"))
        .accessibilityHint("Double tap to edit")
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
    }
}

/// The two numbers that matter, large enough to read from the floor.
private struct SetEditor: View {
    @Environment(AppModel.self) private var model
    let entry: LoggedExercise
    let exercise: Exercise
    let set: LoggedSet

    var body: some View {
        let unit = model.data.profile.unit
        VStack(spacing: 14) {
            switch exercise.measure {
            case .weightReps:
                let step = unit.step(for: exercise)
                NumberStepper(name: "Weight", unit: unit.symbol, spokenUnit: unit.spoken, step: step, value: Binding(
                    get: { Double(unit.format(kilograms: set.weight).replacingOccurrences(of: ",", with: ".")) ?? unit.fromKilograms(set.weight) },
                    set: { model.setWeight(unit.toKilograms($0), for: set.id, in: entry.id) }))
                Rectangle().fill(Palette.line).frame(height: 1)
                reps
            case .reps:
                reps
            case .time:
                NumberStepper(name: "Hold", unit: "sec", spokenUnit: "seconds", step: 5, value: Binding(
                    get: { Double(set.seconds) }, set: { value in model.updateSet(set.id, in: entry.id) { $0.seconds = Int(value) } }))
                HoldStopwatch { seconds in model.updateSet(set.id, in: entry.id) { $0.seconds = seconds } }
            }
        }
        .card(padding: 16)
    }

    private var reps: some View {
        NumberStepper(name: "Reps", unit: exercise.perSide ? "per side" : "reps", spokenUnit: exercise.perSide ? "reps per side" : "reps", step: 1, value: Binding(
            get: { Double(set.reps) }, set: { value in model.updateSet(set.id, in: entry.id) { $0.reps = Int(value) } }))
    }
}

struct NumberStepper: View {
    let name: String
    let unit: String
    let spokenUnit: String
    let step: Double
    @Binding var value: Double
    @FocusState private var isTyping: Bool

    var body: some View {
        HStack(spacing: 8) {
            button("Decrease \(name)", "minus", -step).disabled(value <= 0)
            VStack(spacing: 0) {
                TextField(name, value: Binding(get: { value }, set: { value = $0.clamped(to: 0...9_999) }), format: .number.grouping(.never).precision(.fractionLength(0...2)))
                    .bigNumber(68, limit: 96)
                    .multilineTextAlignment(.center)
                    .keyboardType(.decimalPad)
                    .focused($isTyping)
                    .foregroundStyle(Palette.ink)
                    .accessibilityLabel("\(name), \(spokenUnit)")
                Text(unit).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.secondary).accessibilityHidden(true)
            }
            button("Increase \(name)", "plus", step)
        }
        .toolbar {
            if isTyping {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { isTyping = false }.fontWeight(.bold)
                }
            }
        }
    }

    private func button(_ label: String, _ symbol: String, _ by: Double) -> some View {
        Button(label, systemImage: symbol) {
            isTyping = false
            value = max(0, value + by)
            if UIAccessibility.isVoiceOverRunning {
                AccessibilityNotification.Announcement("\(value.formatted(.number.precision(.fractionLength(0...2)))) \(spokenUnit)").post()
            }
        }
        .font(.title.bold())
        .buttonStyle(CircleButtonStyle(size: 68))
        .buttonRepeatBehavior(.enabled)
        .sensoryFeedback(.selection, trigger: value) { _, _ in AppModel.shared.data.settings.haptics }
    }
}

/// Counts up during a hold, then fills in the seconds.
private struct HoldStopwatch: View {
    let done: (Int) -> Void
    @State private var start: Date?
    var body: some View {
        if let start {
            Button {
                done(max(1, Int(Date.now.timeIntervalSince(start).rounded())))
                self.start = nil
            } label: {
                HStack {
                    Image(systemName: "stop.fill")
                    Text("Stop")
                    Text(start, style: .timer).monospacedDigit()
                }
            }
            .buttonStyle(.soft)
        } else {
            Button("Time My Hold", systemImage: "stopwatch") { start = .now }.buttonStyle(.soft)
        }
    }
}

struct SuggestionNote: View {
    let suggestion: Suggestion
    var body: some View {
        Label {
            Text(suggestion.reason).font(.subheadline).foregroundStyle(Palette.ink)
        } icon: {
            Image(systemName: symbol).foregroundStyle(Palette.accent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
        .accessibilityElement(children: .combine)
    }
    private var symbol: String {
        switch suggestion.change {
        case .first: "sparkles"
        case .up: "arrow.up.circle.fill"
        case .hold: "equal.circle.fill"
        case .down: "arrow.down.circle.fill"
        }
    }
}

private struct RestBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var size
    let rest: RestTimer

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Rest").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.secondary)
                    Text(timerInterval: rest.start...rest.end, countsDown: true)
                        .bigNumber(34, limit: 60).foregroundStyle(Palette.rest)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.updatesFrequently)
                Spacer(minLength: 0)
                if !size.isAccessibilitySize { buttons }
            }
            if size.isAccessibilitySize { HStack { buttons; Spacer() } }
            ProgressView(timerInterval: rest.start...rest.end, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                .tint(Palette.rest).accessibilityHidden(true)
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
        .glassEffect(.regular, in: .rect(cornerRadius: 28, style: .continuous))
    }

    @ViewBuilder private var buttons: some View {
        Button("+15 s") { model.extendRest(by: 15) }.accessibilityLabel("Add 15 seconds")
            .buttonStyle(.soft)
        Button("Skip") { model.endRest() }.accessibilityLabel("Skip rest")
            .buttonStyle(.soft)
    }
}

private struct WorkoutOutline: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Binding var currentID: UUID?

    var body: some View {
        NavigationStack {
            List {
                ForEach(model.data.active?.exercises ?? []) { entry in
                    Button {
                        currentID = entry.id
                        dismiss()
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(entry.exercise?.name ?? "").font(.headline).foregroundStyle(Palette.ink)
                                Text("\(entry.sets.count(where: \.isDone)) of \(entry.sets.count) sets").font(.subheadline).foregroundStyle(Palette.secondary)
                            }
                            Spacer()
                            if entry.isComplete { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.accent).accessibilityLabel("Done") }
                        }
                    }
                }
                .onMove { model.data.active?.exercises.move(fromOffsets: $0, toOffset: $1) }
                .onDelete { model.data.active?.exercises.remove(atOffsets: $0) }
                .listRowBackground(Palette.surface)
            }
            .page()
            .navigationTitle("Exercises").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
