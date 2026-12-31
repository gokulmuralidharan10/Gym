import SwiftUI
import GymCore

@main
struct GymApp: App {
    @State private var model = AppModel.shared
    @State private var system = SystemLook()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(Palette.accent)
#if VARIANT_B
                .onChange(of: model.data.settings.appearance, initial: true) { _, new in SystemLook.force(new, root: false) }
#elseif VARIANT_C
                .preferredColorScheme(model.data.settings.appearance.plain)
                .onChange(of: model.data.settings.appearance) { _, new in
                    Task { SystemLook.force(new, root: true); try? await Task.sleep(for: .milliseconds(300)); SystemLook.force(new, root: true) }
                }
#else
                .preferredColorScheme(scheme)
                .onChange(of: scheme) { _, new in
                    // After SwiftUI's own update, so this has the last word.
                    if let new { Task { SystemLook.applyToOpenScreens(new) } }
                }
#endif
                .task {
                    system.follow(); model.launch()
#if VARIANT_B
                    SystemLook.force(model.data.settings.appearance, root: false)
#endif
                }
        }
        .onChange(of: phase) { _, phase in
            if phase == .active { system.follow() } else { model.save() }
        }
    }

    /// Always a definite light or dark once the app is up. Going back to nil leaves the last choice in place.
    private var scheme: ColorScheme? {
        switch model.data.settings.appearance { case .system: system.scheme; case .light: .light; case .dark: .dark }
    }
}

/// Whether iPhone itself is in light or dark mode, whatever the app is set to.
@Observable final class SystemLook {
    private(set) var scheme: ColorScheme?
    @ObservationIgnored private weak var scene: UIWindowScene?

    func follow() {
        guard let current = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        if current !== scene {
            scene = current
            current.registerForTraitChanges([UITraitUserInterfaceStyle.self]) { [weak self] (scene: UIWindowScene, _: UITraitCollection) in self?.read(scene) }
        }
        read(current)
    }

    private func read(_ scene: UIWindowScene) {
        let now: ColorScheme = UIScreen.main.traitCollection.userInterfaceStyle == .dark ? .dark : .light
        if now != scheme { scheme = now }
    }

    static func force(_ appearance: Appearance, root: Bool) {
        let style: UIUserInterfaceStyle = switch appearance { case .system: .unspecified; case .light: .light; case .dark: .dark }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                window.overrideUserInterfaceStyle = style
                guard root else { continue }
                var open = window.rootViewController
                while let screen = open { screen.overrideUserInterfaceStyle = style; open = screen.presentedViewController }
            }
        }
    }

    /// `preferredColorScheme` leaves a sheet that is already open as it was, so change the window and everything open on it too.
    static func applyToOpenScreens(_ scheme: ColorScheme) {
        let style: UIUserInterfaceStyle = scheme == .dark ? .dark : .light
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

extension Appearance {
    var plain: ColorScheme? { switch self { case .system: nil; case .light: .light; case .dark: .dark } }
}
