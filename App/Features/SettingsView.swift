import SwiftUI
import GymCore

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var healthDenied = false
    @State private var offersRebuild = false
    @State private var original: Profile?

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Group {
                    Section {
                        Picker("Goal", selection: $model.data.profile.goal) { ForEach(Goal.allCases) { Text($0.name).tag($0) } }.pickerStyle(.navigationLink)
                        Picker("Experience", selection: $model.data.profile.experience) { ForEach(Experience.allCases) { Text($0.name).tag($0) } }.pickerStyle(.navigationLink)
                        Stepper("Days a week: \(model.data.profile.daysPerWeek)", value: $model.data.profile.daysPerWeek, in: 1...6)
                        NavigationLink("Equipment") {
                            ScrollView { EquipmentPicker(selection: $model.data.profile.equipment).padding(20).readableWidth() }.page().navigationTitle("Equipment")
                        }
                        Picker("Units", selection: $model.data.profile.unit) {
                            Text("Kilograms").tag(WeightUnit.kg)
                            Text("Pounds").tag(WeightUnit.lb)
                        }
                    } header: { header("Training") }
                    Section {
                        Toggle("Spoken cues", isOn: $model.data.settings.voice)
                        Toggle("Sounds", isOn: $model.data.settings.sounds)
                        Toggle("Haptics", isOn: $model.data.settings.haptics)
                        Toggle("Start rest timer after each set", isOn: $model.data.settings.autoRest)
                        Toggle("Keep screen on during workouts", isOn: $model.data.settings.keepAwake)
                    } header: { header("Timers and cues") } footer: {
                        Text("Cues play over your music. With VoiceOver on, it reads them instead.").foregroundStyle(Palette.secondary)
                    }
                    Section {
                        Picker("Appearance", selection: $model.data.settings.appearance) { ForEach(Appearance.allCases) { Text($0.name).tag($0) } }
                        Button("Text Size, Contrast and Motion") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                    } header: { header("Display") } footer: {
                        Text("Gym follows your iPhone settings for Larger Text, Bold Text, Increase Contrast, Reduce Motion and Reduce Transparency. You can set them for this app only in Settings, Accessibility, Per-App Settings.")
                            .foregroundStyle(Palette.secondary)
                    }
                    if Health.isAvailable {
                        Section {
                            Toggle("Save workouts to Apple Health", isOn: Binding(get: { model.data.settings.healthSync }, set: setHealth))
                        } footer: {
                            Text("Saves the type and length of each workout.").foregroundStyle(Palette.secondary)
                        }
                    }
                    Section {
                        ShareLink("Export My Data", item: Export(data: model.data), preview: SharePreview("Gym data"))
                    } footer: {
                        Text("Your workouts stay on your iPhone and Apple Watch. There is no account and no tracking.").foregroundStyle(Palette.secondary)
                    }
                }
                .listRowBackground(Palette.surface)
            }
            .page()
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", action: close) } }
            .alert("Health access is off", isPresented: $healthDenied) { Button("OK", role: .cancel) {} } message: {
                Text("To turn it on, open the Health app, tap your picture, then Apps, then Gym.")
            }
            .confirmationDialog("Rebuild your plan?", isPresented: $offersRebuild, titleVisibility: .visible) {
                Button("Rebuild Plan") { model.follow(PlanBuilder.build(for: model.data.profile)); dismiss() }
                Button("Keep Current Plan", role: .cancel) { dismiss() }
            } message: { Text("Your training details changed. A new adaptive plan starts at week 1. Your history stays.") }
        }
        .interactiveDismissDisabled(needsRebuild)
        .onAppear { if original == nil { original = model.data.profile } }
        .onDisappear { model.syncWatch() }
    }

    private func header(_ text: String) -> some View { Text(text).foregroundStyle(Palette.secondary) }

    private var needsRebuild: Bool {
        guard let original, model.data.plan?.source == .adaptive else { return false }
        var now = model.data.profile
        now.unit = original.unit
        return now != original
    }

    private func close() {
        if needsRebuild { offersRebuild = true } else { dismiss() }
    }

    private func setHealth(_ on: Bool) {
        guard on else { model.data.settings.healthSync = false; return }
        Task {
            let allowed = await Health.requestPermission()
            model.data.settings.healthSync = allowed
            healthDenied = !allowed
        }
    }
}

nonisolated struct Export: Transferable {
    let data: AppData
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { try DataStore.encoder.encode($0.data) }
            .suggestedFileName("gym-data.json")
    }
}
