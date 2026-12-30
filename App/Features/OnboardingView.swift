import SwiftUI
import GymCore

struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = 0
    @State private var profile = Profile(unit: Locale.current.measurementSystem == .metric ? .kg : .lb)
    @AccessibilityFocusState private var titleFocused: Bool

    private let titles = ["Train with a plan that keeps up with you", "What are you training for?", "How much lifting have you done?",
                          "How many days a week?", "What can you use?"]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if step > 0 {
                    Button("Back", systemImage: "chevron.left") { move(-1) }
                        .labelStyle(.iconOnly).font(.title3.bold()).frame(width: 48, height: 48)
                        .foregroundStyle(Palette.ink)
                }
                ProgressView(value: Double(step), total: Double(titles.count - 1))
                    .tint(Palette.accent)
                    .accessibilityLabel("Setup progress")
                    .accessibilityValue("Step \(step + 1) of \(titles.count)")
            }
            .frame(minHeight: 48)
            .padding(.horizontal, 24)

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if step == 0 { hero }
                    Text(titles[step])
                        .font(.display(.largeTitle, .black)).foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($titleFocused)
                    content
                }
                .padding(24)
                .readableWidth()
            }
            .id(step)
            .transition(reduceMotion ? .opacity : .push(from: .trailing))

            Button(step == titles.count - 1 ? "Build My Plan" : step == 0 ? "Get Started" : "Continue") {
                if step < titles.count - 1 { move(1) } else { finish() }
            }
            .buttonStyle(.primary)
            .padding(.horizontal, 24).padding(.vertical, 12)
            .readableWidth()
        }
        .background(Palette.background.ignoresSafeArea())
    }

    private var hero: some View {
        Image(systemName: "figure.strengthtraining.traditional")
            .font(.system(size: 120, weight: .bold))
            .foregroundStyle(Palette.onLime)
            .frame(maxWidth: .infinity, minHeight: 240)
            .background(Palette.lime, in: .rect(cornerRadius: 36, style: .continuous))
            .accessibilityHidden(true)
    }

    @ViewBuilder private var content: some View {
        switch step {
        case 0:
            Text("Log every set, run timed core sessions and follow a plan that adjusts to your results. Four quick questions to set it up.")
                .font(.title3).foregroundStyle(Palette.secondary)
        case 1:
            ForEach(Goal.allCases) { goal in
                ChoiceRow(title: goal.name, detail: goal.detail, symbol: goal.symbol, isSelected: profile.goal == goal) { profile.goal = goal }
            }
        case 2:
            ForEach(Experience.allCases) { level in
                ChoiceRow(title: level.name, detail: level.detail, symbol: nil, isSelected: profile.experience == level) { profile.experience = level }
            }
        case 3:
            DaysPicker(days: $profile.daysPerWeek)
            Picker("Weight unit", selection: $profile.unit) {
                Text("Kilograms").tag(WeightUnit.kg)
                Text("Pounds").tag(WeightUnit.lb)
            }
            .pickerStyle(.segmented)
        default:
            Text("Choose everything you have. Pick nothing for a bodyweight plan.").foregroundStyle(Palette.secondary)
            EquipmentPicker(selection: $profile.equipment)
        }
    }

    private func move(_ by: Int) {
        withAnimation(reduceMotion ? nil : .snappy) { step += by }
        titleFocused = true
    }

    private func finish() {
        model.data.profile = profile
        model.follow(PlanBuilder.build(for: profile))
        withAnimation(reduceMotion ? nil : .smooth) { model.data.onboarded = true }
    }
}

struct ChoiceRow: View {
    let title: String
    var detail: String?
    var symbol: String?
    let isSelected: Bool
    var isMultiple = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                if let symbol {
                    Image(systemName: symbol).font(.title2).foregroundStyle(Palette.accent).frame(minWidth: 36).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline).foregroundStyle(Palette.ink)
                    if let detail { Text(detail).font(.subheadline).foregroundStyle(Palette.secondary) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2).foregroundStyle(isSelected ? Palette.accent : Palette.secondary)
                    .accessibilityHidden(true)
            }
            .card(padding: 18)
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(isSelected ? Palette.accent : .clear, lineWidth: 2.5)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityRemoveTraits(isSelected ? [] : .isSelected)
        .accessibilityHint(isMultiple && isSelected ? "Double tap to remove" : "")
    }
}

struct DaysPicker: View {
    @Binding var days: Int
    var body: some View {
        VStack(spacing: 20) {
            Text(days, format: .number).bigNumber(120).foregroundStyle(Palette.ink).contentTransition(.numericText())
                .accessibilityHidden(true)
            HStack(spacing: 16) {
                step("Fewer days", "minus", -1).disabled(days <= 1)
                Text(days == 1 ? "day a week" : "days a week").font(.headline).foregroundStyle(Palette.secondary).frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                step("More days", "plus", 1).disabled(days >= 6)
            }
        }
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Days a week")
        .accessibilityValue("\(days)")
        .accessibilityAdjustableAction { direction in
            days = (days + (direction == .increment ? 1 : -1)).clamped(to: 1...6)
        }
    }
    private func step(_ label: String, _ symbol: String, _ by: Int) -> some View {
        Button(label, systemImage: symbol) { withAnimation(.snappy) { days += by } }
            .labelStyle(.iconOnly).font(.title2.bold()).buttonStyle(.soft)
    }
}

struct EquipmentPicker: View {
    @Binding var selection: Set<Equipment>
    var body: some View {
        VStack(spacing: 12) {
            ForEach(Equipment.allCases) { item in
                ChoiceRow(title: item.name, symbol: item.symbol, isSelected: selection.contains(item), isMultiple: true) {
                    if selection.remove(item) == nil { selection.insert(item) }
                }
            }
        }
    }
}
