import SwiftUI
import GymCore

struct TodayView: View {
    @Environment(AppModel.self) private var model
    @State private var showsSettings = false
    @State private var showsPass = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    hero
                    WeekStrip(workouts: model.data.workouts, goal: model.data.profile.daysPerWeek)
                    SectionTitle("Quick start").padding(.top, 8)
                    AdaptiveStack {
                        QuickCard(title: "Core session", detail: quickCore.name, symbol: "timer") { model.startCore(quickCore) }
                        QuickCard(title: "Empty workout", detail: "Add as you go", symbol: "plus") { model.startEmpty() }
                    }
                    if !model.data.workouts.isEmpty {
                        HStack {
                            SectionTitle("Recent")
                            NavigationLink("See All") { HistoryView() }.font(.body.weight(.semibold))
                                .accessibilityLabel("See all workouts")
                        }
                        .padding(.top, 8)
                        ForEach(model.data.workouts.prefix(3)) { WorkoutLink(workout: $0) }
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 32)
                .readableWidth()
            }
            .page()
            .navigationTitle("Today")
            .toolbar {
                if model.data.gym?.pass != nil {
                    ToolbarItem(placement: .topBarTrailing) { Button("Gym Pass", systemImage: "qrcode") { showsPass = true } }
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Settings", systemImage: "gearshape") { showsSettings = true } }
            }
            .navigationDestination(for: Workout.self) { WorkoutDetailView(workout: $0) }
            .sheet(isPresented: $showsSettings) { SettingsView() }
            .fullScreenCover(isPresented: $showsPass) { GymPassView() }
        }
    }

    private var quickCore: CoreRoutine { model.data.routines.first ?? CoreRoutine.builtIn[0] }

    @ViewBuilder private var hero: some View {
        if let active = model.data.active {
            HeroCard(eyebrow: "In progress", title: active.title, detail: "\(active.doneSets) of \(active.totalSets) sets done",
                     muscles: [], button: "Resume Workout") { model.showsWorkout = true }
        } else if let plan = model.data.plan, let day = plan.nextDay, !plan.isFinished {
            HeroCard(eyebrow: plan.isRecoveryWeek ? "Week \(plan.currentWeek), recovery" : plan.weekText, title: day.name,
                     detail: day.summary,
                     muscles: day.muscles, button: "Start Workout") { model.start(model.preview(day, of: plan)) }
        } else {
            HeroCard(eyebrow: model.data.plan == nil ? "No plan yet" : "Plan complete",
                     title: model.data.plan == nil ? "Pick your plan" : "You finished it",
                     detail: "Choose what to follow next.", muscles: [], button: "Choose a Plan") { model.tab = .plan }
        }
    }
}

struct HeroCard: View {
    let eyebrow: String
    let title: String
    let detail: String
    let muscles: [MuscleGroup]
    let button: String
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text(eyebrow).font(.subheadline.weight(.bold)).foregroundStyle(Palette.onLimeSecondary)
                Text(title).font(.system(.largeTitle, design: .rounded, weight: .black)).foregroundStyle(Palette.onLime)
                    .minimumScaleFactor(0.7)
                Text(detail).font(.body.weight(.medium)).foregroundStyle(Palette.onLimeSecondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            if !muscles.isEmpty {
                Text(muscles.map(\.name).formatted(.list(type: .and, width: .narrow)))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.onLime)
                    .accessibilityLabel("Trains \(muscles.map(\.name).formatted())")
            }
            Button(button, systemImage: "play.fill", action: action)
                .buttonStyle(PrimaryButtonStyle(fill: Palette.onLime, label: Palette.lime))
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topTrailing) {
            Image(systemName: "figure.strengthtraining.traditional")
                .font(.system(size: 170, weight: .black)).foregroundStyle(Palette.onLime.opacity(0.07))
                .offset(x: 34, y: 8).accessibilityHidden(true)
        }
        .background(Palette.lime)
        .clipShape(.rect(cornerRadius: 32, style: .continuous))
    }
}

/// Seven days with a mark for each one trained.
struct WeekStrip: View {
    @Environment(\.dynamicTypeSize) private var size
    let workouts: [Workout]
    let goal: Int

    var body: some View {
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
        let trained = days.map { day in workouts.contains { calendar.isDate($0.start, inSameDayAs: day) } }
        let count = workouts.count { $0.start >= start }
        let streak = Stats.weekStreak(in: workouts, now: .now, calendar: calendar)

        VStack(alignment: .leading, spacing: 16) {
            AdaptiveStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(count) of \(goal) this week").font(.display(.title3, .bold)).foregroundStyle(Palette.ink)
                if !size.isAccessibilitySize { Spacer() }
                if streak > 1 {
                    Label("\(streak) week streak", systemImage: "flame.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.accent)
                }
            }
            if !size.isAccessibilitySize {
                HStack(spacing: 6) {
                    ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                        VStack(spacing: 8) {
                            Text(day, format: .dateTime.weekday(.narrow)).font(.caption.weight(.bold))
                                .foregroundStyle(calendar.isDateInToday(day) ? Palette.ink : Palette.secondary)
                            ZStack {
                                Circle().fill(trained[index] ? Palette.lime : Palette.raised)
                                if trained[index] {
                                    Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(Palette.onLime)
                                }
                                if calendar.isDateInToday(day) { Circle().strokeBorder(Palette.accent, lineWidth: 2) }
                            }
                            .frame(width: 34, height: 34)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week")
        .accessibilityValue(value(count: count, days: zip(days, trained).filter(\.1).map(\.0), streak: streak))
    }

    private func value(count: Int, days: [Date], streak: Int) -> String {
        var text = "\(count) of \(goal) workouts done"
        if !days.isEmpty { text += ", on " + days.map { $0.formatted(.dateTime.weekday(.wide)) }.formatted() }
        if streak > 1 { text += ". \(streak) week streak" }
        return text
    }
}

private struct QuickCard: View {
    let title: String
    let detail: String
    let symbol: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 14) {
                Image(systemName: symbol).font(.title2.bold()).foregroundStyle(Palette.accent).frame(minHeight: 30).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).foregroundStyle(Palette.ink)
                    Text(detail).font(.subheadline).foregroundStyle(Palette.secondary)
                }
                .multilineTextAlignment(.leading)
            }
            .card(padding: 18)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Starts right away")
    }
}
