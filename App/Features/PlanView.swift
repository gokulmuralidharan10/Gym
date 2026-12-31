import SwiftUI
import GymCore

struct PlanView: View {
    @Environment(AppModel.self) private var model
    @State private var candidate: Plan?
    @State private var editor: Editor?

    private enum Editor: Identifiable {
        case new, code, current(Plan)
        var id: String {
            switch self {
            case .new: "new"
            case .code: "code"
            case .current: "current"
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let plan = model.data.plan { current(plan) }
                    SectionTitle(model.data.plan == nil ? "Choose a plan" : "Change plan").padding(.top, 16)
                    choice("Create your own", "Name your days and add any exercise, including your own.", "square.and.pencil") { editor = .new }
                    choice("Enter a plan code", "Paste a code to load a plan someone shared, or one of yours.", "ticket.fill") { editor = .code }
                    ForEach(model.data.savedPlans) { plan in
                        let remove = Button("Delete Plan", systemImage: "trash", role: .destructive) { model.data.savedPlans.removeAll { $0.id == plan.id } }
                        choice(plan.name, plan.completed > 0 && !plan.isFinished ? "Saved at \(plan.weekText.lowercased()). Pick up where you left off." : "Saved plan, \(plan.days.count) \(plan.days.count == 1 ? "day" : "days").", "bookmark.fill") { candidate = plan }
                            .contextMenu { remove }.accessibilityActions { remove }
                    }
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
            .sheet(item: $editor) { editor in
                switch editor {
                case .new: PlanEditor(plan: nil)
                case .code: PlanCodeView()
                case .current(let plan): PlanEditor(plan: plan)
                }
            }
        }
    }

    @ViewBuilder private func current(_ plan: Plan) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(plan.name).font(.display(.title, .black)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            Text(plan.detail).foregroundStyle(Palette.secondary)
            if !plan.isOngoing { ProgressView(value: plan.progress).tint(Palette.accent).accessibilityHidden(true) }
            Text(plan.isFinished ? "Complete" : plan.isOngoing ? "\(plan.weekText), \(plan.completed) \(plan.completed == 1 ? "workout" : "workouts") done" : "\(plan.weekText), \(plan.completed) of \(plan.totalWorkouts) workouts done")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.secondary)
            if plan.isRecoveryWeek {
                Label("Recovery week. Weights are lighter on purpose.", systemImage: "leaf.fill").font(.subheadline).foregroundStyle(Palette.ink)
            }
            AdaptiveStack {
                Button("Edit Plan", systemImage: "pencil") { editor = .current(plan) }.buttonStyle(.soft)
                ShareLink(item: PlanCode.make(plan)) { Label("Share Code", systemImage: "square.and.arrow.up") }.buttonStyle(.soft)
            }
        }
        .card()
        let tips = model.data.planTips.count
        if tips > 0 {
            NavigationLink { PlanTipsView() } label: {
                ChoiceLabel(title: "Improve your plan", detail: tips == 1 ? "1 suggestion" : "\(tips) suggestions", symbol: "lightbulb.fill")
            }
            .buttonStyle(.plain)
        }
        ForEach(plan.days) { day in
            NavigationLink { DayView(dayID: day.id) } label: {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(day.name).font(.headline).foregroundStyle(Palette.ink)
                        Text(day.summary).font(.subheadline).foregroundStyle(Palette.secondary)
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

/// One day of the current plan, ready to start or change.
struct DayView: View {
    @Environment(AppModel.self) private var model
    let dayID: UUID

    var body: some View {
        if let plan = model.data.plan, let day = plan.days.first(where: { $0.id == dayID }) {
            DayEditor(day: Binding(get: { model.data.plan?.days.first { $0.id == dayID } ?? day }, set: { new in
                if let index = model.data.plan?.days.firstIndex(where: { $0.id == dayID }) { model.data.plan?.days[index] = new }
            }))
            .navigationTitle(day.name)
            .toolbar { EditButton() }
            .safeAreaBar(edge: .bottom) {
                Button(model.data.active == nil ? "Start \(day.name)" : "Resume Workout", systemImage: "play.fill") { model.start(model.preview(day, of: plan)) }
                    .buttonStyle(.primary).disabled(day.exercises.isEmpty && model.data.active == nil)
                    .padding(.horizontal, 20).padding(.bottom, 8).readableWidth()
            }
            .onDisappear { model.syncWatch() }
        }
    }
}

/// Shows a plan in full before anything changes.
struct PlanPreview: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let plan: Plan
    var note: String?
    var followed: () -> Void = {}

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(plan.detail).font(.title3).foregroundStyle(Palette.secondary)
                    Label(plan.isOngoing ? "\(plan.days.count) \(plan.days.count == 1 ? "day" : "days"), repeating" : "\(plan.weeks) weeks, \(plan.days.count) \(plan.days.count == 1 ? "workout" : "workouts") a week", systemImage: "calendar").font(.headline).foregroundStyle(Palette.ink)
                    if let old = model.data.plan, old.id != plan.id, old.completed > 0, !old.isFinished {
                        Label(AppData.keeps(old) ? "\(old.name) is saved so you can come back to it." : "Replaces \(old.name). Your workout history stays.", systemImage: "arrow.triangle.2.circlepath").foregroundStyle(Palette.secondary)
                    }
                    if let note { Label(note, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Palette.ready) }
                    ForEach(plan.days) { day in
                        VStack(alignment: .leading, spacing: 12) {
                            Text(day.name).font(.display(.title3, .bold)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                            ForEach(Array(day.exercises.enumerated()), id: \.element.id) { index, item in PlannedRow(item: item, inSuperset: day.isInSuperset(index)) }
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
                Button("Follow This Plan") {
                    model.follow(plan)
                    dismiss()
                    followed()
                }
                .buttonStyle(.primary)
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

/// Loads a plan from a code. The plan is shown in full before anything changes.
struct PlanCodeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var problem: String?
    @State private var plan: Plan?
    @State private var added: [Exercise] = []

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        TextField("Plan code", text: $code, axis: .vertical).lineLimit(3...6)
                            .accessibilityIdentifier("plan-code")
                            .font(.body.monospaced()).autocorrectionDisabled().textInputAutocapitalization(.never)
                        PasteButton(payloadType: String.self) { items in
                            let text = items.first ?? ""
                            Task { @MainActor in code = text; open() }
                        }
                    } footer: {
                        if let problem { Text(problem).foregroundStyle(Palette.ready) } else {
                            Text("Codes start with GYMAI1. You can check the plan before you follow it.").foregroundStyle(Palette.secondary)
                        }
                    }
                }
                .listRowBackground(Palette.surface)
            }
            .page()
            .navigationTitle("Plan Code").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Open", action: open).disabled(code.isEmpty) }
            }
            .sheet(item: $plan) { plan in
                PlanPreview(plan: plan) {
                    for exercise in added { model.data.hiddenExercises.remove(exercise.id) }
                    dismiss()
                }
            }
        }
    }

    private func open() {
        do {
            let result = try PlanCode.read(code)
            // Never replaces an exercise already on this phone. New ones stay out of the lists until the plan is followed.
            added = result.exercises.filter { new in !model.data.customExercises.contains { $0.id == new.id } }
            for exercise in added {
                model.data.hiddenExercises.insert(exercise.id)
                model.data.save(exercise)
            }
            problem = nil
            plan = result.plan
        } catch .empty {
            problem = "That code has no exercises this version of the app knows."
        } catch {
            problem = "That is not a complete plan code. Copy all of it and try again."
        }
    }
}
