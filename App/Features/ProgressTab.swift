import SwiftUI
import Charts
import GymCore

struct ProgressTab: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let workouts = model.data.workouts
        NavigationStack {
            ScrollView {
                if workouts.isEmpty {
                    ContentUnavailableView("Nothing to chart yet", systemImage: "chart.line.uptrend.xyaxis",
                                           description: Text("Finish a workout and your progress starts here.")).padding(.top, 80)
                } else {
                    VStack(spacing: 16) {
                        totals(workouts)
                        TrendCard(workouts: workouts, unit: model.data.profile.unit)
                        WeeksCard(workouts: workouts, unit: model.data.profile.unit)
                        MusclesCard(workouts: workouts)
                        records(workouts)
                        NavigationLink { HistoryView() } label: { ChoiceLabel(title: "Workout history", detail: "\(workouts.count) saved", symbol: "clock.arrow.circlepath") }
                            .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 20).padding(.bottom, 32)
                    .readableWidth()
                }
            }
            .page()
            .navigationTitle("Progress")
            .navigationDestination(for: Workout.self) { WorkoutDetailView(workout: $0) }
        }
    }

    private func totals(_ workouts: [Workout]) -> some View {
        let month = workouts.filter { $0.start > .now.addingTimeInterval(-30 * 86_400) }
        let streak = Stats.weekStreak(in: workouts, now: .now, calendar: .current)
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Last 30 days")
            AdaptiveStack {
                Figure(label: "Workouts", value: "\(month.count)")
                Figure(label: "Hours", value: (month.reduce(0) { $0 + $1.duration } / 3600).formatted(.number.precision(.fractionLength(0...1))))
                Figure(label: "Streak", value: "\(streak) wk").accessibilityElement(children: .ignore)
                    .accessibilityLabel("Streak").accessibilityValue("\(streak) weeks")
            }
        }
    }

    @ViewBuilder private func records(_ workouts: [Workout]) -> some View {
        let records = Stats.records(in: workouts)
        if !records.isEmpty {
            SectionTitle("Personal records").padding(.top, 8)
            ForEach(records.prefix(5)) { RecordRow(record: $0, unit: model.data.profile.unit) }
            if records.count > 5 {
                NavigationLink("See All \(records.count)") {
                    ScrollView {
                        LazyVStack { ForEach(records) { RecordRow(record: $0, unit: model.data.profile.unit) } }.padding(20).readableWidth()
                    }
                    .page().navigationTitle("Personal Records")
                }
                .font(.body.weight(.semibold)).frame(minHeight: 44)
            }
        }
    }
}

/// A chart card with a switch between the chart and the same numbers as a list.
private struct ChartCard<Header: View, Plot: View>: View {
    let title: String
    let subtitle: String
    let rows: [(label: String, value: String)]
    @ViewBuilder var header: Header
    @ViewBuilder var plot: Plot
    @State private var showsTable = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.display(.title3, .bold)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                    Text(subtitle).font(.subheadline).foregroundStyle(Palette.secondary)
                }
                Spacer(minLength: 8)
                Button(showsTable ? "Show Chart" : "Show as List", systemImage: showsTable ? "chart.bar.fill" : "list.bullet") { showsTable.toggle() }
                    .buttonStyle(CircleButtonStyle())
                    .accessibilityLabel(showsTable ? "Show \(title) as chart" : "Show \(title) as list")
            }
            header
            if showsTable {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack {
                        Text(row.label).foregroundStyle(Palette.secondary)
                        Spacer()
                        Text(row.value).fontWeight(.semibold).monospacedDigit().foregroundStyle(Palette.ink)
                    }
                    .accessibilityElement(children: .combine)
                }
            } else {
                plot
            }
        }
        .card()
    }
}

private struct TrendCard: View {
    let workouts: [Workout]
    let unit: WeightUnit
    @State private var exerciseID: String?
    @State private var selected: Date?

    /// Exercises with enough history to draw, most trained first.
    private var options: [Exercise] {
        let strength = workouts.filter { $0.kind == .strength }
        let counts = Dictionary(strength.flatMap { Set($0.exercises.map(\.exerciseID)) }.map { ($0, 1) }, uniquingKeysWith: +)
        return ExerciseLibrary.all.filter { counts[$0.id] != nil }
            .sorted { (counts[$0.id]!, $0.isCompound ? 1 : 0, $1.name) > (counts[$1.id]!, $1.isCompound ? 1 : 0, $0.name) }
    }

    var body: some View {
        let options = options
        if let exercise = options.first(where: { $0.id == exerciseID }) ?? options.first {
            let points = Stats.trend(for: exercise, in: workouts.filter { $0.kind == .strength })
                .map { (date: $0.date, value: exercise.measure == .weightReps ? unit.fromKilograms($0.value) : $0.value) }
            let shown = points.min { a, b in
                guard let selected else { return a.date > b.date }
                return abs(a.date.timeIntervalSince(selected)) < abs(b.date.timeIntervalSince(selected))
            }
            ChartCard(title: "Strength", subtitle: caption(exercise),
                      rows: points.reversed().map { ($0.date.formatted(.dateTime.day().month(.abbreviated)), text($0.value, exercise)) }) {
                Picker("Exercise", selection: Binding(get: { exercise.id }, set: { exerciseID = $0; selected = nil })) {
                    ForEach(options) { Text($0.name).tag($0.id) }
                }
                .pickerStyle(.menu).labelsHidden().padding(.leading, -12).fixedSize(horizontal: false, vertical: true)
                if let shown {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(text(shown.value, exercise)).bigNumber(40, limit: 64).foregroundStyle(Palette.ink)
                        Text(shown.date.formatted(date: .abbreviated, time: .omitted)).font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            } plot: {
                Chart {
                    ForEach(points, id: \.date) { point in
                        LineMark(x: .value("Date", point.date), y: .value(caption(exercise), point.value))
                            .foregroundStyle(Palette.accent).lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    }
                    if let shown {
                        if selected != nil { RuleMark(x: .value("Date", shown.date)).foregroundStyle(Palette.line).lineStyle(StrokeStyle(lineWidth: 1)) }
                        PointMark(x: .value("Date", shown.date), y: .value(caption(exercise), shown.value))
                            .symbolSize(90).foregroundStyle(Palette.accent)
                    }
                }
                .chartXSelection(value: $selected)
                .chartYScale(domain: .automatic(includesZero: false))
                .chartXScale(range: .plotDimension(padding: 26))
                .quietAxes()
                .frame(height: 180)
                if points.count < 2 { Text("Log this exercise again to see a trend.").font(.subheadline).foregroundStyle(Palette.secondary) }
            }
        }
    }

    private func caption(_ exercise: Exercise) -> String {
        switch exercise.measure {
        case .weightReps: "Estimated one-rep max"
        case .reps: "Most reps in a set"
        case .time: "Longest hold"
        }
    }
    private func text(_ value: Double, _ exercise: Exercise) -> String {
        switch exercise.measure {
        case .weightReps: "\(value.formatted(.number.precision(.fractionLength(0...1)))) \(unit.symbol)"
        case .reps: "\(Int(value)) reps"
        case .time: "\(Int(value)) s"
        }
    }
}

private struct WeeksCard: View {
    let workouts: [Workout]
    let unit: WeightUnit
    @State private var selected: Date?

    var body: some View {
        let weeks = Stats.weeks(8, in: workouts, now: .now, calendar: .current)
        let picked = selected.flatMap { date in weeks.last { $0.start <= date } }
        ChartCard(title: "Weight lifted", subtitle: "Weight times reps, each week",
                  rows: weeks.reversed().map { ("Week of \($0.start.formatted(.dateTime.day().month(.abbreviated)))", amount($0.volume)) }) {
            if let picked {
                Text("Week of \(picked.start.formatted(.dateTime.day().month(.abbreviated))): \(amount(picked.volume))").font(.headline).foregroundStyle(Palette.ink)
            }
        } plot: {
            Chart(weeks) { week in
                BarMark(x: .value("Week", week.start, unit: .weekOfYear), y: .value("Weight lifted", unit.fromKilograms(week.volume)), width: .fixed(20))
                    .foregroundStyle(Palette.accent.opacity(picked == nil || picked == week ? 1 : 0.4))
                    .clipShape(.rect(topLeadingRadius: 4, topTrailingRadius: 4))
            }
            .chartXSelection(value: $selected)
            .quietAxes()
            .frame(height: 170)
        }
    }
    private func amount(_ kilograms: Double) -> String { "\(Int(unit.fromKilograms(kilograms).rounded()).formatted()) \(unit.symbol)" }
}

private struct MusclesCard: View {
    let workouts: [Workout]
    var body: some View {
        let muscles = Stats.setsPerMuscle(in: workouts, since: .now.addingTimeInterval(-7 * 86_400))
        if !muscles.isEmpty {
            ChartCard(title: "Muscles trained", subtitle: "Sets in the last 7 days", rows: muscles.map { ($0.muscle.name, "\($0.sets)") }) {
                EmptyView()
            } plot: {
                Chart(muscles, id: \.muscle) { item in
                    BarMark(x: .value("Sets", item.sets), y: .value("Muscle", item.muscle.name), height: .fixed(16))
                        .foregroundStyle(Palette.accent)
                        .clipShape(.rect(bottomTrailingRadius: 4, topTrailingRadius: 4))
                        .annotation(position: .trailing) { Text("\(item.sets)").font(.subheadline.bold()).foregroundStyle(Palette.ink) }
                }
                .chartXAxis(.hidden)
                .chartYAxis { AxisMarks(preset: .extended, position: .leading) { AxisValueLabel().font(.subheadline).foregroundStyle(Palette.secondary) } }
                .frame(height: CGFloat(muscles.count) * 36)
            }
        }
    }
}

private extension View {
    func quietAxes() -> some View {
        chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { value in
            AxisValueLabel {
                // Fixed size, so the last date is never cut short at the edge.
                if let date = value.as(Date.self) { Text(date, format: .dateTime.day().month(.abbreviated)).foregroundStyle(Palette.secondary).fixedSize() }
            }
        } }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) {
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(Palette.line)
                    AxisValueLabel().foregroundStyle(Palette.secondary)
                }
            }
    }
}
