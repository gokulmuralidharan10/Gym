import SwiftUI
import GymCore

struct WorkoutLink: View {
    @Environment(AppModel.self) private var model
    let workout: Workout

    var body: some View {
        NavigationLink(value: workout) {
            HStack(spacing: 14) {
                Image(systemName: workout.kind == .core ? "timer" : "dumbbell.fill")
                    .font(.body.bold()).foregroundStyle(Palette.accent)
                    .frame(width: 44, height: 44).background(Palette.raised, in: .circle).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(workout.title).font(.headline).foregroundStyle(Palette.ink)
                    Text("\(workout.start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))), \(Clock.minutes(workout.duration)), \(workout.doneSets) sets")
                        .font(.subheadline).foregroundStyle(Palette.secondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Palette.secondary).accessibilityHidden(true)
            }
            .card(padding: 16)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

struct HistoryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(months, id: \.0) { month, workouts in
                    SectionTitle(month.formatted(.dateTime.month(.wide).year())).padding(.top, 12)
                    ForEach(workouts) { WorkoutLink(workout: $0) }
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 32)
            .readableWidth()
        }
        .page()
        .navigationTitle("History")
        .overlay {
            if model.data.workouts.isEmpty {
                ContentUnavailableView("No workouts yet", systemImage: "dumbbell", description: Text("Finished workouts show up here."))
            }
        }
    }

    private var months: [(Date, [Workout])] {
        let calendar = Calendar.current
        return Dictionary(grouping: model.data.workouts) { calendar.dateInterval(of: .month, for: $0.start)?.start ?? $0.start }
            .sorted { $0.key > $1.key }.map { ($0.key, $0.value) }
    }
}

struct WorkoutDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let workout: Workout
    @State private var confirmsDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(workout.start.formatted(date: .complete, time: .shortened)).foregroundStyle(Palette.secondary)
                WorkoutFigures(workout: workout)
                LoggedExerciseList(workout: workout)
            }
            .padding(.horizontal, 20).padding(.bottom, 32)
            .readableWidth()
        }
        .page()
        .navigationTitle(workout.title)
        .toolbar {
            Button("Delete Workout", systemImage: "trash", role: .destructive) { confirmsDelete = true }
                .confirmationDialog("Delete this workout?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                    Button("Delete Workout", role: .destructive) { model.delete(workout); dismiss() }
                } message: {
                    Text("Your records and charts will update. A copy in Apple Health stays there.")
                }
        }
    }
}

struct WorkoutFigures: View {
    @Environment(AppModel.self) private var model
    let workout: Workout
    var body: some View {
        let unit = model.data.profile.unit
        AdaptiveStack {
            Figure(label: "Time", value: Clock.minutes(workout.duration))
            Figure(label: "Sets", value: "\(workout.doneSets)")
            if workout.volume > 0 {
                Figure(label: "Lifted", value: "\(Int(unit.fromKilograms(workout.volume).rounded()).formatted()) \(unit.symbol)")
            }
        }
    }
}

struct Figure: View {
    let label: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.subheadline).foregroundStyle(Palette.secondary)
            Text(value).font(.display(.title2)).foregroundStyle(Palette.ink).lineLimit(1).minimumScaleFactor(0.6)
        }
        .card(padding: 16)
        .accessibilityElement(children: .combine)
    }
}

struct LoggedExerciseList: View {
    @Environment(AppModel.self) private var model
    let workout: Workout
    var body: some View {
        ForEach(workout.exercises) { entry in
            if let exercise = entry.exercise {
                VStack(alignment: .leading, spacing: 10) {
                    Text(exercise.name).font(.headline).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                    ForEach(Array(entry.sets.enumerated()), id: \.element.id) { index, set in
                        HStack {
                            Text(set.isWarmup ? "Warm-up" : "Set \(index + 1)").foregroundStyle(Palette.secondary)
                            Spacer()
                            Text(set.text(measure: exercise.measure, unit: model.data.profile.unit)).fontWeight(.semibold).monospacedDigit().foregroundStyle(Palette.ink)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(set.isWarmup ? "Warm-up" : "Set \(index + 1)")
                        .accessibilityValue(set.spoken(measure: exercise.measure, unit: model.data.profile.unit))
                    }
                    if !entry.note.isEmpty { Text(entry.note).font(.subheadline).foregroundStyle(Palette.secondary) }
                }
                .card(padding: 18)
            }
        }
    }
}

struct SummaryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let summary: WorkoutSummary

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 52)).accessibilityHidden(true)
                    Text("Workout done").font(.system(.largeTitle, design: .rounded, weight: .black)).accessibilityAddTraits(.isHeader)
                    Text(summary.workout.title).font(.title3.weight(.semibold))
                }
                .foregroundStyle(Palette.onLime)
                .card(padding: 24, fill: Palette.lime)
                WorkoutFigures(workout: summary.workout)
                if !summary.records.isEmpty {
                    SectionTitle(summary.records.count == 1 ? "New record" : "New records")
                    ForEach(summary.records) { RecordRow(record: $0, unit: model.data.profile.unit) }
                }
                SectionTitle("What you did")
                LoggedExerciseList(workout: summary.workout)
            }
            .padding(20)
            .readableWidth()
        }
        .page()
        .safeAreaBar(edge: .bottom) {
            Button("Done") { dismiss() }.buttonStyle(.primary).padding(.horizontal, 20).padding(.bottom, 8).readableWidth()
        }
    }
}

struct RecordRow: View {
    let record: Stats.Record
    let unit: WeightUnit
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "trophy.fill").foregroundStyle(Palette.accent).font(.title3).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(record.exercise.name).font(.headline).foregroundStyle(Palette.ink)
                Text(record.date.formatted(date: .abbreviated, time: .omitted)).font(.subheadline).foregroundStyle(Palette.secondary)
            }
            Spacer(minLength: 8)
            Text(record.set.text(measure: record.exercise.measure, unit: unit)).font(.display(.headline, .bold)).monospacedDigit().foregroundStyle(Palette.ink)
                .accessibilityLabel(record.set.spoken(measure: record.exercise.measure, unit: unit))
        }
        .card(padding: 16)
        .accessibilityElement(children: .combine)
    }
}
