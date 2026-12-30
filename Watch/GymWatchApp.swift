import SwiftUI
import GymCore

@main
struct GymWatchApp: App {
    @State private var model = WatchModel()
    var body: some Scene {
        WindowGroup {
            HomeView().environment(model).tint(.lime).task { model.launch() }
        }
    }
}

extension Color {
    static let lime = Color(red: 0.776, green: 1, blue: 0.239)
    static let onLime = Color(red: 0.07, green: 0.08, blue: 0.06)
    static let restBlue = Color(red: 0.424, green: 0.796, blue: 1)
    static let readyAmber = Color(red: 1, green: 0.706, blue: 0.329)
}

struct HomeView: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            List {
                if let active = model.active {
                    Button { model.showsWorkout = true } label: { StartLabel(title: active.title, detail: "\(active.doneSets) of \(active.totalSets) sets", symbol: "play.fill") }
                        .listItemTint(.lime)
                } else if let next = model.context.next {
                    Button { model.start(next) } label: { StartLabel(title: next.title, detail: "\(next.exercises.count) exercises", symbol: "play.fill") }
                        .listItemTint(.lime)
                } else {
                    Text("Open GymAI on your iPhone to choose a plan.").font(.footnote).foregroundStyle(.secondary)
                }
                Section("Core") {
                    ForEach(model.context.routines) { routine in
                        Button { model.startCore(routine) } label: {
                            VStack(alignment: .leading) {
                                Text(routine.name).font(.headline)
                                Text("\(max(1, Int((Double(routine.totalSeconds) / 60).rounded()))) min").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .disabled(model.active != nil)
                    }
                }
            }
            .navigationTitle("GymAI")
        }
        .fullScreenCover(isPresented: $model.showsWorkout) { WatchWorkoutView() }
        .fullScreenCover(isPresented: Binding(get: { model.timer != nil }, set: { if !$0 { model.endCore(save: false) } })) { WatchCoreView() }
    }
}

private struct StartLabel: View {
    let title: String
    let detail: String
    let symbol: String
    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(title).font(.system(.title3, design: .rounded, weight: .heavy))
                Text(detail).font(.footnote)
            }
            Spacer()
            Image(systemName: symbol).accessibilityHidden(true)
        }
        .foregroundStyle(Color.onLime)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

struct WatchWorkoutView: View {
    @Environment(WatchModel.self) private var model
    @State private var confirmsEnd = false

    var body: some View {
        if let active = model.active {
            NavigationStack {
                Group {
                    if let rest = model.rest { RestView(rest: rest) }
                    else if let place = model.current { SetView(entry: active.exercises[place.entry], set: active.exercises[place.entry].sets[place.set], number: place.set + 1) }
                    else { done }
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("End", systemImage: "xmark") { confirmsEnd = true } }
                    ToolbarItem(placement: .topBarTrailing) {
                        if let rate = model.heartRate {
                            Label("\(rate)", systemImage: "heart.fill").font(.caption.bold()).foregroundStyle(.red).labelStyle(.titleAndIcon)
                                .accessibilityLabel("Heart rate \(rate)")
                        }
                    }
                }
                .confirmationDialog("End workout?", isPresented: $confirmsEnd) {
                    if active.doneSets > 0 { Button("Save and End") { model.finish() } }
                    Button("Discard", role: .destructive) { model.discard() }
                    Button("Do It Later") { model.showsWorkout = false }
                }
            }
        }
    }

    private var done: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.seal.fill").font(.largeTitle).foregroundStyle(Color.lime).accessibilityHidden(true)
            Text("All sets done").font(.headline)
            Button("Finish") { model.finish() }.buttonStyle(.borderedProminent).foregroundStyle(Color.onLime)
        }
    }
}

/// One set. Tap a number to choose it, then turn the crown.
private struct SetView: View {
    @Environment(WatchModel.self) private var model
    enum Field { case weight, amount }
    let entry: LoggedExercise
    let set: LoggedSet
    let number: Int
    @FocusState private var field: Field?

    var body: some View {
        if let exercise = entry.exercise {
            let unit = model.context.unit
            ScrollView {
                VStack(spacing: 8) {
                    Text(exercise.name).font(.headline).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                    Text("Set \(number) of \(entry.sets.count)").font(.footnote).foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        if exercise.measure == .weightReps {
                            CrownNumber(name: "Weight", unit: unit.symbol, spokenUnit: unit.spoken, step: unit.step(for: exercise), limit: 1_000,
                                        value: Binding(get: { unit.fromKilograms(set.weight) }, set: { value in model.change { $0.weight = unit.toKilograms(value) } }),
                                        text: unit.format(kilograms: set.weight), isFocused: field == .weight)
                                .focused($field, equals: .weight)
                        }
                        CrownNumber(name: exercise.measure == .time ? "Hold" : "Reps", unit: exercise.measure == .time ? "sec" : "reps",
                                    spokenUnit: exercise.measure == .time ? "seconds" : "reps", step: exercise.measure == .time ? 5 : 1, limit: 600,
                                    value: Binding(get: { Double(exercise.measure == .time ? set.seconds : set.reps) }, set: { value in
                                        model.change { if exercise.measure == .time { $0.seconds = Int(value) } else { $0.reps = Int(value) } }
                                    }),
                                    text: "\(exercise.measure == .time ? set.seconds : set.reps)", isFocused: field == .amount)
                            .focused($field, equals: .amount)
                    }
                    Button("Log Set") { model.logSet() }
                        .buttonStyle(.borderedProminent).foregroundStyle(Color.onLime).fontWeight(.bold)
                        .handGestureShortcut(.primaryAction)
                }
            }
            .onAppear { field = .amount }
        }
    }
}

private struct CrownNumber: View {
    let name: String
    let unit: String
    let spokenUnit: String
    let step: Double
    let limit: Double
    @Binding var value: Double
    let text: String
    let isFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            Text(text).font(.system(.title, design: .rounded, weight: .black)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
            Text(unit).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 6)
        .background(.white.opacity(0.12), in: .rect(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(isFocused ? Color.lime : .clear, lineWidth: 2) }
        .focusable()
        .digitalCrownRotation($value, from: 0, through: limit, by: step, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue("\(text) \(spokenUnit)")
        .accessibilityAdjustableAction { value = min(limit, max(0, value + ($0 == .increment ? step : -step))) }
    }
}

private struct RestView: View {
    @Environment(WatchModel.self) private var model
    let rest: WatchModel.Rest
    var body: some View {
        VStack(spacing: 6) {
            Text("Rest").font(.headline).foregroundStyle(Color.restBlue)
            Text(timerInterval: rest.start...rest.end, countsDown: true)
                .font(.system(size: 52, weight: .black, design: .rounded)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
            Text("Next: \(rest.next)").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            HStack {
                Button("+15 s") { model.extendRest() }.accessibilityLabel("Add 15 seconds")
                Button("Skip") { model.endRest() }.accessibilityLabel("Skip rest").handGestureShortcut(.primaryAction)
            }
        }
    }
}

struct WatchCoreView: View {
    @Environment(WatchModel.self) private var model
    @State private var confirmsEnd = false

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                let now = max(context.date, .now)
                if let timer = model.timer {
                    if let position = timer.position(at: now) { running(timer, position) }
                    else {
                        VStack(spacing: 12) {
                            Image(systemName: "checkmark.seal.fill").font(.largeTitle).foregroundStyle(Color.lime).accessibilityHidden(true)
                            Text("Core done").font(.headline)
                            Button("Save") { model.endCore(save: true) }.buttonStyle(.borderedProminent).foregroundStyle(Color.onLime)
                        }
                    }
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("End", systemImage: "xmark") { confirmsEnd = true } } }
            .confirmationDialog("End session?", isPresented: $confirmsEnd) {
                Button("Save and End") { model.endCore(save: true) }
                Button("Discard", role: .destructive) { model.endCore(save: false) }
            }
        }
    }

    private func running(_ timer: IntervalTimer, _ position: IntervalTimer.Position) -> some View {
        let kind = position.segment.kind
        let color: Color = switch kind { case .ready: .readyAmber; case .work: .lime; case .rest: .restBlue }
        let title = switch kind { case .ready: "Get ready"; case .work: "Work"; case .rest: "Rest" }
        return VStack(spacing: 4) {
            ZStack {
                Circle().stroke(.white.opacity(0.15), lineWidth: 8)
                Circle().trim(from: 0, to: 1 - position.fraction).stroke(color, style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text(title).font(.caption.bold()).foregroundStyle(color)
                    Text("\(position.display)").font(.system(size: 40, weight: .black, design: .rounded)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
                }
                .padding(12)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(title), \(position.display) seconds left")
            .accessibilityAddTraits(.updatesFrequently)
            Text((kind == .work ? "" : "Next: ") + (position.segment.exercise?.name ?? "")).font(.footnote.bold()).lineLimit(2).multilineTextAlignment(.center)
            HStack {
                Button(timer.isRunning ? "Pause" : "Resume", systemImage: timer.isRunning ? "pause.fill" : "play.fill") { model.toggleCore() }
                    .handGestureShortcut(.primaryAction)
                Button("Skip this part", systemImage: "forward.end.fill") { model.skipCore() }
            }
            .labelStyle(.iconOnly).controlSize(.small)
        }
    }
}
