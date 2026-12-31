import SwiftUI
import GymCore

extension Font {
    /// Rounded, heavy headings that still follow the person's text size.
    static func display(_ style: Font.TextStyle, _ weight: Font.Weight = .heavy) -> Font {
        .system(style, design: .rounded, weight: weight)
    }
}

/// A large number that scales with text size but stops before it leaves the screen.
struct BigNumber: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let limit: CGFloat
    init(size: CGFloat, limit: CGFloat) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: .largeTitle)
        self.limit = limit
    }
    func body(content: Content) -> some View {
        content
            .font(.system(size: min(size, limit), weight: .black, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.4)
    }
}

extension View {
    func bigNumber(_ size: CGFloat, limit: CGFloat = 140) -> some View { modifier(BigNumber(size: size, limit: limit)) }

    func card(padding: CGFloat = 20, fill: Color = Palette.surface) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: .rect(cornerRadius: 26, style: .continuous))
            .modifier(ContrastBorder(radius: 26))
    }

    /// The page background, behind every scroll view and form.
    func page() -> some View {
        scrollContentBackground(.hidden).background(Palette.background.ignoresSafeArea())
    }

    /// Keeps lines readable on iPad and in landscape.
    func readableWidth() -> some View { frame(maxWidth: 640).frame(maxWidth: .infinity) }
}

/// Cards rely on a soft fill difference, so they gain an outline when more contrast is asked for.
private struct ContrastBorder: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast
    let radius: CGFloat
    func body(content: Content) -> some View {
        content.overlay {
            if contrast == .increased {
                RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Palette.line, lineWidth: 1.5)
            }
        }
    }
}

/// Side by side normally, stacked at accessibility text sizes.
struct AdaptiveStack<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var size
    var alignment: VerticalAlignment = .center
    var spacing: CGFloat = 12
    @ViewBuilder var content: Content
    var body: some View {
        let layout = size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        layout { content }
    }
}

/// Round icon buttons. The size lives inside the style so the whole circle can be tapped.
struct CircleButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var size: CGFloat = 48
    var fill: Color = Palette.raised
    var label: Color = Palette.ink
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            // Icons stop growing before they outgrow the circle; a long press shows them large instead.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .foregroundStyle(isEnabled ? label : Palette.secondary.opacity(0.5))
            .frame(width: size, height: size)
            .background(isEnabled ? fill : .clear, in: .circle)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(.circle)
            .accessibilityShowsLargeContentViewer()
    }
}

/// Drops the icon at accessibility sizes, so words get the full width.
struct RoomyLabelStyle: LabelStyle {
    @Environment(\.dynamicTypeSize) private var size
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 10) {
            if !size.isAccessibilitySize { configuration.icon }
            configuration.title
        }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var fill: Color = Palette.action
    var label: Color = Palette.onAction
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(RoomyLabelStyle())
            .font(.display(.title3, .bold))
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.7)
            .foregroundStyle(isEnabled ? label : Palette.secondary)
            .padding(.vertical, 16).padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(isEnabled ? fill : Palette.raised, in: .rect(cornerRadius: 29, style: .continuous))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .contentShape(.capsule)
    }
}

struct SoftButtonStyle: ButtonStyle {
    var fill: Color = Palette.raised
    var label: Color = Palette.ink
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(label)
            .padding(.vertical, 12).padding(.horizontal, 18)
            .frame(minHeight: 48)
            .background(fill, in: .rect(cornerRadius: 24, style: .continuous))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(.capsule)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle { static var primary: PrimaryButtonStyle { .init() } }
extension ButtonStyle where Self == SoftButtonStyle { static var soft: SoftButtonStyle { .init() } }

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.display(.title2)).foregroundStyle(Palette.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

extension MuscleGroup {
    var symbol: String {
        switch self {
        case .chest: "figure.strengthtraining.traditional"
        case .back: "figure.rower"
        case .shoulders: "figure.arms.open"
        case .arms: "dumbbell.fill"
        case .quads: "figure.strengthtraining.functional"
        case .hamstrings: "figure.flexibility"
        case .glutes: "figure.step.training"
        case .calves: "figure.stairs"
        case .core: "figure.core.training"
        }
    }
}

struct ExerciseBadge: View {
    let exercise: Exercise
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 54
    var body: some View {
        Group {
            if let drawing = exercise.drawing {
                ExerciseStill(drawing: drawing, moment: drawing.poster).padding(5)
            } else {
                Image(systemName: exercise.primary.symbol).font(.system(size: min(size, 72) * 0.44, weight: .semibold)).foregroundStyle(Palette.accent)
            }
        }
            .frame(width: min(size, 72), height: min(size, 72))
            .background(Palette.raised, in: .rect(cornerRadius: 14, style: .continuous))
            .accessibilityHidden(true)
    }
}

enum Clock {
    /// "1:05"
    static func text(_ seconds: Int) -> String {
        let seconds = max(0, seconds)
        return "\(seconds / 60):" + String(format: "%02d", seconds % 60)
    }
    /// "1 minute, 5 seconds"
    static func spoken(_ seconds: Int) -> String {
        Duration.seconds(max(0, seconds)).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
    }
    static func minutes(_ interval: TimeInterval) -> String {
        "\(max(1, Int((interval / 60).rounded()))) min"
    }
}
