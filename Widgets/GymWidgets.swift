import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct GymWidgets: WidgetBundle {
    var body: some Widget { TimerActivityWidget() }
}

struct TimerActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerActivity.self) { context in
            LockScreenTimer(context: context)
                .activityBackgroundTint(Palette.background)
                .activitySystemActionForegroundColor(Palette.ink)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(state.title(isStale: context.isStale), systemImage: state.phase.symbol)
                        .font(.headline).foregroundStyle(state.color).lineLimit(1).padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    CountdownText(state: state, isStale: context.isStale).font(.system(.title, design: .rounded, weight: .black)).frame(maxWidth: 90)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(state.detail).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                        TimerButtons(state: state, isStale: context.isStale)
                    }
                    .padding(.horizontal, 6)
                }
            } compactLeading: {
                Image(systemName: state.phase.symbol).foregroundStyle(state.color).accessibilityLabel(state.phase.title)
            } compactTrailing: {
                CountdownText(state: state, isStale: context.isStale).font(.body.bold()).foregroundStyle(state.color).frame(maxWidth: 46)
            } minimal: {
                Image(systemName: state.phase.symbol).foregroundStyle(state.color).accessibilityLabel(state.phase.title)
            }
            .keylineTint(state.color)
        }
    }
}

extension TimerActivity.ContentState {
    var color: Color { switch phase { case .ready: Palette.ready; case .work: Palette.accent; case .rest: Palette.rest } }
    var detail: String { phase == .work ? exercise : "Next: \(exercise)" }
    func title(isStale: Bool) -> String { pausedSeconds != nil ? "Paused" : isStale && !isCore ? "Rest over" : phase.title }
}

private struct LockScreenTimer: View {
    @Environment(\.dynamicTypeSize) private var size
    let context: ActivityViewContext<TimerActivity>
    var body: some View {
        let state = context.state
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Label(state.title(isStale: context.isStale), systemImage: state.phase.symbol).font(.headline).foregroundStyle(state.color)
                    Text(state.detail).font(.subheadline.weight(.medium)).foregroundStyle(Palette.ink).lineLimit(2)
                }
                Spacer()
                CountdownText(state: state, isStale: context.isStale)
                    .font(.system(size: 42, weight: .black, design: .rounded)).foregroundStyle(Palette.ink).minimumScaleFactor(0.6).frame(maxWidth: 130)
            }
            HStack {
                if state.pausedSeconds == nil && !context.isStale {
                    ProgressView(timerInterval: state.start...state.end, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                        .tint(state.color).accessibilityHidden(true)
                } else { Spacer() }
                TimerButtons(state: state, isStale: context.isStale)
            }
        }
        .padding(16)
    }
}

private struct CountdownText: View {
    let state: TimerActivity.ContentState
    let isStale: Bool
    var body: some View {
        Group {
            if let paused = state.pausedSeconds {
                Text(Duration.seconds(paused), format: .time(pattern: .minuteSecond))
            } else if isStale {
                Text("0:00")
            } else {
                Text(timerInterval: state.start...state.end, countsDown: true)
            }
        }
        .monospacedDigit().multilineTextAlignment(.trailing).lineLimit(1)
    }
}

private struct TimerButtons: View {
    let state: TimerActivity.ContentState
    let isStale: Bool
    var body: some View {
        HStack {
            if state.isCore {
                Button(intent: TogglePauseIntent()) {
                    Image(systemName: state.pausedSeconds == nil ? "pause.fill" : "play.fill").accessibilityLabel(state.pausedSeconds == nil ? "Pause" : "Resume")
                }
            } else if !isStale {
                Button("+15 s", intent: ExtendRestIntent()).accessibilityLabel("Add 15 seconds")
                Button("Skip", intent: SkipRestIntent()).accessibilityLabel("Skip rest")
            }
        }
        .font(.subheadline.bold()).buttonStyle(.bordered).tint(state.color)
    }
}
