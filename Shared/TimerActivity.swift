import ActivityKit
import AppIntents
import Foundation

/// The Lock Screen and Dynamic Island timer, for both rest and core sessions.
nonisolated struct TimerActivity: ActivityAttributes {
    nonisolated enum Phase: String, Codable, Hashable, Sendable {
        case ready, work, rest

        var title: String {
            switch self {
            case .ready: "Get ready"
            case .work: "Work"
            case .rest: "Rest"
            }
        }
        var symbol: String {
            switch self {
            case .ready: "figure.stand"
            case .work: "flame.fill"
            case .rest: "pause.circle.fill"
            }
        }
    }

    nonisolated struct ContentState: Codable, Hashable, Sendable {
        var phase: Phase
        /// The exercise under way, or the one coming next during a rest.
        var exercise: String
        var start: Date
        var end: Date
        /// Set while paused, so the clock shows a fixed number.
        var pausedSeconds: Int?
        /// True for core sessions, which can be paused; rests between sets can be skipped or extended.
        var isCore: Bool
    }

    var title: String
}

nonisolated enum TimerAction: String, Sendable { case extendRest, skipRest, togglePause }

/// Lets Lock Screen buttons reach the running app. The app installs the handler at launch.
@MainActor enum TimerActions {
    static var handler: ((TimerAction) -> Void)?
}

nonisolated struct ExtendRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Add 15 Seconds of Rest"
    static let isDiscoverable = false
    init() {}
    func perform() async throws -> some IntentResult {
        await MainActor.run { TimerActions.handler?(.extendRest) }
        return .result()
    }
}

nonisolated struct SkipRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip Rest"
    static let isDiscoverable = false
    init() {}
    func perform() async throws -> some IntentResult {
        await MainActor.run { TimerActions.handler?(.skipRest) }
        return .result()
    }
}

nonisolated struct TogglePauseIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Pause or Resume Timer"
    static let isDiscoverable = false
    init() {}
    func perform() async throws -> some IntentResult {
        await MainActor.run { TimerActions.handler?(.togglePause) }
        return .result()
    }
}
