import SwiftUI
import GymCore

@main
struct GymApp: App {
    @State private var model = AppModel.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(Palette.accent)
                .preferredColorScheme(model.data.settings.appearance.scheme)
                .onChange(of: model.data.settings.appearance) { _, new in
                    // After SwiftUI's own update, so this has the last word.
                    Task { new.applyToOpenScreens() }
                }
                .task { model.launch() }
        }
        .onChange(of: phase) { _, phase in
            if phase != .active { model.save() }
        }
    }
}

extension Appearance {
    var scheme: ColorScheme? {
        switch self { case .system: nil; case .light: .light; case .dark: .dark }
    }

    /// `preferredColorScheme` leaves a sheet that is already open as it was, so change the window and everything open on it too.
    @MainActor func applyToOpenScreens() {
        let style: UIUserInterfaceStyle = switch self { case .system: .unspecified; case .light: .light; case .dark: .dark }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                window.overrideUserInterfaceStyle = style
                var open = window.rootViewController?.presentedViewController
                while let screen = open {
                    screen.overrideUserInterfaceStyle = style
                    open = screen.presentedViewController
                }
            }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Group {
            if model.data.onboarded { MainTabs() } else { OnboardingView() }
        }
        .fullScreenCover(isPresented: $model.showsWorkout) { ActiveWorkoutView() }
        .fullScreenCover(item: Binding(get: { model.core }, set: { _ in })) { CoreTimerView(session: $0) }
        .sheet(item: $model.summary) { SummaryView(summary: $0) }
        .alert("Your changes could not be saved", isPresented: $model.saveFailed) {
            Button("Try Again") { model.save() }
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your iPhone may be out of storage. Free up some space, then try again.")
        }
    }
}

struct MainTabs: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.tab) {
            Tab("Today", systemImage: "figure.strengthtraining.traditional", value: AppTab.today) { TodayView() }
            Tab("Plan", systemImage: "calendar", value: AppTab.plan) { PlanView() }
            Tab("Core", systemImage: "timer", value: AppTab.core) { CoreView() }
            Tab("Progress", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.progress) { ProgressTab() }
        }
        .tabViewBottomAccessory(isEnabled: model.data.active != nil) { ActiveWorkoutBar() }
    }
}

/// A tucked-away workout, always one tap from any tab.
struct ActiveWorkoutBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let active = model.data.active {
            Button { model.showsWorkout = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "figure.strengthtraining.traditional").foregroundStyle(Palette.accent).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(active.title).font(.subheadline.bold()).lineLimit(1)
                        Text("\(active.doneSets) of \(active.totalSets) sets").font(.caption).foregroundStyle(Palette.secondary)
                    }
                    Spacer()
                    if let rest = model.rest {
                        Text(timerInterval: rest.start...rest.end, countsDown: true)
                            .font(.headline.monospacedDigit()).foregroundStyle(Palette.rest)
                            .multilineTextAlignment(.trailing).frame(maxWidth: 70)
                    } else {
                        Text("Resume").font(.subheadline.bold()).foregroundStyle(Palette.accent)
                    }
                }
                .padding(.horizontal, 18)
                .foregroundStyle(Palette.ink)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Returns to your workout")
        }
    }
}
