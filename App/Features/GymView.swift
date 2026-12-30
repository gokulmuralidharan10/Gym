import CoreImage
import PhotosUI
import SwiftUI
import Vision
import GymCore

/// The person's gym: what it has, how it is laid out and the code that opens the door.
struct GymView: View {
    @Environment(AppModel.self) private var model
    @State private var photo: PhotosPickerItem?
    @State private var problem = false
    @State private var showsPass = false

    private var gym: Binding<Gym> { Binding(get: { model.data.gym ?? Gym() }, set: { model.data.gym = $0 }) }

    var body: some View {
        Form {
            Group {
                Section { TextField("Name or address", text: gym.name) } header: { header("My gym") }
                Section {
                    if gym.wrappedValue.pass != nil {
                        Button("Show Gym Pass", systemImage: "qrcode") { showsPass = true }.foregroundStyle(Palette.accent)
                    }
                    PhotosPicker(selection: $photo, matching: .images) {
                        Label(gym.wrappedValue.pass == nil ? "Add From a Screenshot" : "Replace From a Screenshot", systemImage: "photo")
                    }
                    .foregroundStyle(Palette.accent)
                    if gym.wrappedValue.pass != nil {
                        Button("Remove Gym Pass", systemImage: "trash", role: .destructive) { gym.wrappedValue.pass = nil }
                    }
                } header: { header("Gym pass") } footer: {
                    Text("Open your pass in Wallet or your gym's app, take a screenshot, then add it here. This works when your code stays the same. If it changes each visit, keep using Wallet. The code stays on this iPhone.")
                        .foregroundStyle(Palette.secondary)
                }
                Section {
                    NavigationLink("Equipment") {
                        ScrollView { EquipmentPicker(selection: Bindable(model).data.profile.equipment).padding(20).readableWidth() }.page().navigationTitle("Equipment")
                    }
                    NavigationLink("Machines and Stations") { StationsView() }
                    NavigationLink("Layout") { LayoutView(route: gym.route) }
                } header: { header("What it has") } footer: {
                    Text("Plans and tips only use what your gym has, and tips cut down on walking.").foregroundStyle(Palette.secondary)
                }
            }
            .listRowBackground(Palette.surface)
        }
        .page()
        .navigationTitle("My Gym")
        .fullScreenCover(isPresented: $showsPass) { GymPassView() }
        .alert("No code found", isPresented: $problem) { Button("OK", role: .cancel) {} } message: {
            Text("Make sure the whole QR code or barcode is in the picture, then try again.")
        }
        .onChange(of: photo) {
            guard let photo else { return }
            self.photo = nil
            Task {
                if let data = try? await photo.loadTransferable(type: Data.self), let pass = await PassReader.read(data) {
                    gym.wrappedValue.pass = pass
                    showsPass = true
                } else {
                    problem = true
                }
            }
        }
    }

    private func header(_ text: String) -> some View { Text(text).foregroundStyle(Palette.secondary) }
}

private struct StationsView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Form {
            ForEach([GymArea.machines, .cables, .racks]) { area in
                let items = ExerciseLibrary.available(with: model.data.profile.equipment).filter { $0.area == area }
                if !items.isEmpty {
                    Section {
                        ForEach(items) { exercise in
                            Toggle(exercise.name, isOn: Binding(
                                get: { model.data.profile.unavailable?.contains(exercise.id) != true },
                                set: { has in
                                    var missing = model.data.profile.unavailable ?? []
                                    if has { missing.remove(exercise.id) } else { missing.insert(exercise.id) }
                                    model.data.profile.unavailable = missing.isEmpty ? nil : missing
                                }))
                        }
                    } header: { Text(area.name).foregroundStyle(Palette.secondary) }
                    .listRowBackground(Palette.surface)
                }
            }
        }
        .page()
        .navigationTitle("Machines and Stations").navigationBarTitleDisplayMode(.inline)
    }
}

private struct LayoutView: View {
    @Binding var route: [GymArea]
    var body: some View {
        List {
            Section {
                ForEach(route) { Text($0.name) }.onMove { route.move(fromOffsets: $0, toOffset: $1) }
            } footer: {
                Text("Drag the areas into the order you walk past them, starting at the door.").foregroundStyle(Palette.secondary)
            }
            .listRowBackground(Palette.surface)
        }
        .environment(\.editMode, .constant(.active))
        .page()
        .navigationTitle("Layout").navigationBarTitleDisplayMode(.inline)
    }
}

/// The code on a plain white screen at full brightness, so a scanner can read it.
struct GymPassView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var brightness: CGFloat?

    private var screen: UIScreen? { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.screen }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                if let pass = model.data.gym?.pass, let image = PassImage.make(pass) {
                    Image(decorative: image, scale: 1).interpolation(.none).resizable().scaledToFit()
                        .frame(maxWidth: 320, maxHeight: 320)
                        .accessibilityElement()
                        .accessibilityLabel("Gym entry code")
                        .accessibilityAddTraits(.isImage)
                } else {
                    Text("This code cannot be shown. Add it again in My Gym.").foregroundStyle(.black)
                }
                if let name = model.data.gym?.name, !name.isEmpty { Text(name).font(.display(.title2)).foregroundStyle(.black).multilineTextAlignment(.center) }
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.white)
            .navigationTitle("Gym Pass").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        // Scanners need dark on white, whatever the app's appearance is.
        .environment(\.colorScheme, .light)
        .onAppear {
            brightness = screen?.brightness
            screen?.brightness = 1
        }
        .onDisappear { if let brightness { screen?.brightness = brightness } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in if let brightness { screen?.brightness = brightness } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in screen?.brightness = 1 }
    }
}

nonisolated enum PassReader {
    /// Finds a code in a picture. Runs on the phone.
    @concurrent static func read(_ data: Data) async -> GymPass? {
        let request = VNDetectBarcodesRequest()
        try? VNImageRequestHandler(data: data).perform([request])
        return (request.results ?? []).lazy.compactMap { found -> GymPass? in
            guard let contents = found.payloadStringValue, !contents.isEmpty else { return nil }
            let format: GymPass.Format? = switch found.symbology {
            case .qr: .qr
            case .aztec: .aztec
            case .pdf417: .pdf417
            case .code128: .code128
            default: nil
            }
            return format.map { GymPass(contents: contents, format: $0) }
        }.first
    }
}

enum PassImage {
    static func make(_ pass: GymPass) -> CGImage? {
        let name = switch pass.format {
        case .qr: "CIQRCodeGenerator"
        case .aztec: "CIAztecCodeGenerator"
        case .pdf417: "CIPDF417BarcodeGenerator"
        case .code128: "CICode128BarcodeGenerator"
        }
        let filter = CIFilter(name: name)
        filter?.setValue(Data(pass.contents.utf8), forKey: "inputMessage")
        guard let output = filter?.outputImage else { return nil }
        return CIContext().createCGImage(output, from: output.extent)
    }
}
