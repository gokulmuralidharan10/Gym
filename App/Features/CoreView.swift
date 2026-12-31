import SwiftUI
import GymCore

struct CoreView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: CoreRoutine?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if !model.data.routines.isEmpty {
                        SectionTitle("Yours")
                        ForEach(model.data.routines) { RoutineCard(routine: $0) }
                        SectionTitle("Ready made").padding(.top, 12)
                    }
                    ForEach(CoreRoutine.builtIn) { RoutineCard(routine: $0) }
                }
                .padding(.horizontal, 20).padding(.bottom, 32)
                .readableWidth()
            }
            .page()
            .navigationTitle("Core")
            .toolbar {
                Button("New Routine", systemImage: "plus") {
                    editing = CoreRoutine(name: "", steps: [CoreStep(exerciseID: "plank", work: 40, rest: 15)], rounds: 3, roundRest: 45)
                }
            }
            .navigationDestination(for: CoreRoutine.self) { RoutineDetail(routineID: $0.id) }
            .sheet(item: $editing) { RoutineEditor(routine: $0) }
        }
    }
}

private struct RoutineCard: View {
    let routine: CoreRoutine
    var body: some View {
        NavigationLink(value: routine) {
            AdaptiveStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(routine.name).font(.display(.title3, .bold)).foregroundStyle(Palette.ink)
                    Text(routine.detail.isEmpty ? "\(routine.steps.count) moves, \(routine.rounds) rounds" : routine.detail).font(.subheadline).foregroundStyle(Palette.secondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(max(1, Int((Double(routine.totalSeconds) / 60).rounded())))").font(.display(.largeTitle, .black)).foregroundStyle(Palette.accent)
                    Text("min").font(.subheadline.bold()).foregroundStyle(Palette.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            .card()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

private struct RoutineDetail: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let routineID: UUID
    @State private var editing: CoreRoutine?
    @State private var confirmsDelete = false
    @State private var shown: Exercise?

    var body: some View {
        if let routine = model.data.allRoutines.first(where: { $0.id == routineID }) {
            ScrollView {
                VStack(spacing: 12) {
                    AdaptiveStack {
                        Figure(label: "Time", value: Clock.text(routine.totalSeconds)).accessibilityElement(children: .ignore)
                            .accessibilityLabel("Time").accessibilityValue(Clock.spoken(routine.totalSeconds))
                        Figure(label: "Rounds", value: "\(routine.rounds)")
                        Figure(label: "Moves", value: "\(routine.steps.count)")
                    }
                    .padding(.bottom, 8)
                    ForEach(routine.steps) { step in
                        if let exercise = step.exercise {
                            Button { shown = exercise } label: {
                              HStack(spacing: 14) {
                                ExerciseBadge(exercise: exercise)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(exercise.name).font(.headline).foregroundStyle(Palette.ink)
                                    Text("\(step.work) s work, \(step.rest) s rest").font(.subheadline).foregroundStyle(Palette.secondary)
                                        .accessibilityLabel("\(step.work) seconds work, \(step.rest) seconds rest")
                                }
                                Spacer(minLength: 0)
                                if exercise.hasGuide { Image(systemName: "info.circle").foregroundStyle(Palette.accent).accessibilityHidden(true) }
                              }
                              .multilineTextAlignment(.leading)
                              .card(padding: 14)
                            }
                            .buttonStyle(.plain)
                            .disabled(!exercise.hasGuide)
                            .accessibilityElement(children: .combine)
                            .accessibilityHint(exercise.hasGuide ? "Shows how to do it" : "")
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 24)
                .readableWidth()
            }
            .page()
            .navigationTitle(routine.name)
            .toolbar {
                if routine.isCustom {
                    Menu("Routine Options", systemImage: "ellipsis") {
                        Button("Edit", systemImage: "pencil") { editing = routine }
                        Button("Delete", systemImage: "trash", role: .destructive) { confirmsDelete = true }
                    }
                    .confirmationDialog("Delete \(routine.name)?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                        Button("Delete Routine", role: .destructive) {
                            dismiss()
                            model.data.routines.removeAll { $0.id == routine.id }
                            model.syncWatch()
                        }
                    }
                } else {
                    Button("Copy and Edit", systemImage: "square.on.square") {
                        editing = CoreRoutine(name: "My \(routine.name)", steps: routine.steps.map { CoreStep(exerciseID: $0.exerciseID, work: $0.work, rest: $0.rest) },
                                              rounds: routine.rounds, roundRest: routine.roundRest)
                    }
                }
            }
            .safeAreaBar(edge: .bottom) {
                Button("Start", systemImage: "play.fill") { model.startCore(routine) }.buttonStyle(.primary)
                    .accessibilityLabel("Start \(routine.name)")
                    .padding(.horizontal, 20).padding(.bottom, 8).readableWidth()
            }
            .sheet(item: $editing) { RoutineEditor(routine: $0) }
            .sheet(item: $shown) { ExerciseDetail(exercise: $0) }
        }
    }
}

struct RoutineEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var routine: CoreRoutine
    @State private var showsPicker = false

    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("Name", text: $routine.name) }.listRowBackground(Palette.surface)
                Section("Moves") {
                    ForEach($routine.steps) { $step in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(step.exercise?.name ?? "").font(.headline)
                            Stepper("Work: \(step.work) s", value: $step.work, in: 5...300, step: 5)
                            Stepper("Rest: \(step.rest) s", value: $step.rest, in: 0...120, step: 5)
                        }
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel(step.exercise?.name ?? "")
                    }
                    .onMove { routine.steps.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { routine.steps.remove(atOffsets: $0) }
                    Button("Add Move", systemImage: "plus") { showsPicker = true }
                }
                .listRowBackground(Palette.surface)
                Section {
                    Stepper("Rounds: \(routine.rounds)", value: $routine.rounds, in: 1...20)
                    Stepper("Rest between rounds: \(routine.roundRest) s", value: $routine.roundRest, in: 0...300, step: 5)
                } footer: {
                    Text("Total \(Clock.text(routine.totalSeconds))").foregroundStyle(Palette.secondary)
                        .accessibilityLabel("Total \(Clock.spoken(routine.totalSeconds))")
                }
                .listRowBackground(Palette.surface)
            }
            .page()
            .navigationTitle("Core Routine").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(routine.steps.isEmpty) }
            }
            .sheet(isPresented: $showsPicker) {
                ExercisePicker(coreOnly: true) { routine.steps.append(CoreStep(exerciseID: $0.id, work: 40, rest: 15)) }
            }
        }
    }

    private func save() {
        routine.name = routine.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if routine.name.isEmpty { routine.name = "My Core Routine" }
        if let index = model.data.routines.firstIndex(where: { $0.id == routine.id }) {
            model.data.routines[index] = routine
        } else {
            model.data.routines.insert(routine, at: 0)
        }
        model.syncWatch()
        dismiss()
    }
}

/// Full-screen interval timer. Colour, words, shape, sound and touch all say the same thing.
struct CoreTimerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let session: CoreSession
    @State private var confirmsEnd = false

    var body: some View {
        Group {
            if session.isFinished { finished } else { running }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.background.ignoresSafeArea())
    }

    private func color(_ kind: IntervalTimer.Segment.Kind) -> Color {
        switch kind { case .ready: Palette.ready; case .work: Palette.accent; case .rest: Palette.rest }
    }

    /// Only the clock redraws as time passes. The buttons stay outside it, so a redraw can never interrupt a tap.
    private var running: some View {
        VStack(spacing: 16) {
            HStack {
                Text(session.routine.name).font(.headline).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("End", role: .destructive) { session.pause(); confirmsEnd = true }
                    .buttonStyle(SoftButtonStyle(label: Palette.danger))
                    .confirmationDialog("End this session?", isPresented: $confirmsEnd, titleVisibility: .visible) {
                        Button("Save and End") { model.finishCore() }
                        Button("Discard", role: .destructive) { model.discardCore() }
                        Button("Keep Going", role: .cancel) { session.resume() }
                    } message: { Text("Moves you finished can be saved to your history.") }
            }
            clock
            controls
        }
        .padding(20)
        .readableWidth()
    }

    private var clock: some View {
        TimelineView(.periodic(from: .now, by: reduceMotion ? 0.25 : 0.1)) { context in
            VStack(spacing: 16) {
                // Read the clock directly, so a pause or skip shows at once.
                if let position = session.timer.position(at: max(context.date, .now)) {
                    let kind = position.segment.kind
                    let title = switch kind { case .ready: "Get ready"; case .work: "Work"; case .rest: "Rest" }
                    let symbol = switch kind { case .ready: "figure.stand"; case .work: "flame.fill"; case .rest: "pause.circle.fill" }
                    ViewThatFits(in: .vertical) {
                        face(position, title, symbol)
                        ScrollView { face(position, title, symbol, compact: true) }
                    }
                    .frame(maxHeight: .infinity)
                    SegmentBar(session: session, position: position, color: color)
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func face(_ position: IntervalTimer.Position, _ title: String, _ symbol: String, compact: Bool = false) -> some View {
        let segment = position.segment
        return VStack(spacing: 24) {
            Label(title, systemImage: symbol).font(.display(.title, .black)).foregroundStyle(color(segment.kind))
            if compact {
                Text(Clock.text(position.display)).bigNumber(96, limit: 130).foregroundStyle(Palette.ink)
                    .accessibilityLabel(Clock.spoken(position.display) + " left")
            } else {
                ZStack {
                    Circle().stroke(Palette.raised, lineWidth: 18)
                    Circle().trim(from: 0, to: 1 - position.fraction)
                        .stroke(color(segment.kind), style: StrokeStyle(lineWidth: 18, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    GeometryReader { ring in
                        let side = min(ring.size.width, ring.size.height)
                        VStack(spacing: side * 0.02) {
                            if let drawing = segment.exercise?.drawing {
                                // Shows the move during work, and the one coming up during rest.
                                Group {
                                    if reduceMotion { ExerciseStill(drawing: drawing, moment: drawing.poster) } else { ExerciseLoop(drawing: drawing, isPaused: !session.isRunning) }
                                }
                                .frame(width: side * 0.56, height: side * 0.3)
                            }
                            Text(position.segment.seconds >= 60 ? Clock.text(position.display) : "\(position.display)")
                                .bigNumber(110, limit: 130).foregroundStyle(Palette.ink)
                                .frame(width: side * 0.66, height: side * (segment.exercise?.drawing == nil ? 0.6 : 0.36))
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(minWidth: 220, maxWidth: 320, minHeight: 220, maxHeight: 320)
                .aspectRatio(1, contentMode: .fit)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(Clock.spoken(position.display)) left")
                .accessibilityAddTraits(.updatesFrequently)
            }
            VStack(spacing: 6) {
                Text(segment.kind == .work ? (segment.exercise?.name ?? "") : "Next: \(segment.exercise?.name ?? "")")
                    .font(.system(.largeTitle, design: .rounded, weight: .black)).foregroundStyle(Palette.ink)
                Text(segment.exercise?.cues.first ?? "").font(.title3).foregroundStyle(Palette.secondary)
                Text("Round \(segment.round) of \(session.routine.rounds)").font(.headline).foregroundStyle(Palette.secondary).padding(.top, 4)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    private var controls: some View {
        HStack(spacing: 24) {
            Button("Back", systemImage: "backward.end.fill") { session.skipBack() }
                .accessibilityLabel("Previous part").buttonStyle(CircleButtonStyle(size: 64))
            Button(session.isRunning ? "Pause" : "Resume", systemImage: session.isRunning ? "pause.fill" : "play.fill") { session.togglePause() }
                .font(.largeTitle).buttonStyle(CircleButtonStyle(size: 92, fill: Palette.action, label: Palette.onAction))
            Button("Skip", systemImage: "forward.end.fill") { session.skipForward() }
                .accessibilityLabel("Skip this part").buttonStyle(CircleButtonStyle(size: 64))
        }
        .font(.title2)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.magicTap) { session.togglePause() }
    }

    private var finished: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "checkmark.seal.fill").font(.system(size: 96)).foregroundStyle(Palette.accent).accessibilityHidden(true)
            Text("Core done").font(.system(.largeTitle, design: .rounded, weight: .black)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            Spacer()
            Button("Save Session") { model.finishCore() }.buttonStyle(.primary)
        }
        .padding(20)
        .readableWidth()
    }
}

/// Every part of the routine at a glance. Work parts are taller, so colour is not the only clue.
private struct SegmentBar: View {
    let session: CoreSession
    let position: IntervalTimer.Position
    let color: (IntervalTimer.Segment.Kind) -> Color

    var body: some View {
        GeometryReader { proxy in
            let segments = session.timer.segments
            let gap: CGFloat = 2
            let unit = max(0, proxy.size.width - gap * CGFloat(segments.count - 1)) / max(1, session.timer.total)
            HStack(spacing: gap) {
                ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                    let filled = index < position.index ? 1 : index == position.index ? position.fraction : 0
                    let width = unit * Double(segment.seconds)
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Palette.raised)
                        Rectangle().fill(color(segment.kind)).frame(width: width * filled)
                    }
                    .frame(width: width, height: segment.kind == .work ? 16 : 6)
                    .clipShape(.rect(cornerRadius: 3))
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 16)
        .accessibilityHidden(true)
    }
}
