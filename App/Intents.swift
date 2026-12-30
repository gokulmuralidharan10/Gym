import AppIntents
import GymCore

/// "Start my workout in GymAI" from Siri, Spotlight, Shortcuts or the Action button.
struct StartWorkoutIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Workout"
    static let description = IntentDescription("Opens the next workout in your plan, or the one in progress.")
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        let model = AppModel.shared
        if model.data.active != nil { model.showsWorkout = true }
        else if let next = model.nextWorkout { model.start(next) }
        else { model.tab = .plan }
        return .result()
    }
}

struct StartCoreIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Core Session"
    static let description = IntentDescription("Starts your first core routine.")
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        let model = AppModel.shared
        guard model.data.onboarded, !model.showsWorkout else { return .result() }
        model.startCore(model.data.allRoutines[0])
        return .result()
    }
}

struct GymShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartWorkoutIntent(), phrases: ["Start my workout in \(.applicationName)", "Start \(.applicationName) workout"],
                    shortTitle: "Start Workout", systemImageName: "figure.strengthtraining.traditional")
        AppShortcut(intent: StartCoreIntent(), phrases: ["Start core in \(.applicationName)", "Start abs in \(.applicationName)"],
                    shortTitle: "Start Core", systemImageName: "timer")
    }
}
