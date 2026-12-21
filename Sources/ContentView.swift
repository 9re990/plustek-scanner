import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class ScanViewModel: ObservableObject {
    @Published var devices: [ScannerDevice] = []
    @Published var selectedDeviceID: String = ""
    @Published var mode: ScanMode = .color
    @Published var resolution: Int = 1800
    @Published var invertNegative = false
    @Published var rotationDegrees = 0
    @Published var status = "Looking for the OpticFilm 7300…"
    @Published var isBusy = false
    @Published var previewImage: NSImage?
    @Published var lastScanURL: URL?

    var displayedImage: NSImage? {
        guard let previewImage else { return nil }
        return ImageProcessor.processed(
            previewImage,
            invertNegative: invertNegative,
            rotationDegrees: rotationDegrees
        )
    }

    private var service: ScannerService?

    var selectedDevice: ScannerDevice? {
        devices.first(where: { $0.id == selectedDeviceID })
    }

    func refresh() {
        guard !isBusy else { return }
        isBusy = true
        status = "Looking for the OpticFilm 7300…"
        Task.detached(priority: .userInitiated) {
            do {
                let service = try ScannerService()
                let devices = try service.listDevices()
                await MainActor.run {
                    self.service = service
                    self.devices = devices
                    if self.selectedDeviceID.isEmpty || !devices.contains(where: { $0.id == self.selectedDeviceID }) {
                        self.selectedDeviceID = devices[0].id
                    }
                    self.status = "Ready: \(devices[0].name)"
                    self.isBusy = false
                }
            } catch {
                await MainActor.run {
                    self.devices = []
                    self.selectedDeviceID = ""
                    self.status = error.localizedDescription
                    self.isBusy = false
                }
            }
        }
    }

    func scan(preview: Bool) {
        guard !isBusy else { return }
        guard let service else {
            status = ScannerError.noScanner.localizedDescription
            return
        }

        isBusy = true
        status = preview ? "Scanning preview…" : "Scanning…"

        let preferredID = selectedDeviceID
        let settings = ScanSettings(
            mode: mode,
            resolution: preview ? 900 : resolution,
            preview: preview,
            invertNegative: false
        )
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("opticfilm-\(UUID().uuidString).tiff")

        Task.detached(priority: .userInitiated) {
            do {
                let device = try service.currentDevice(preferredID: preferredID)
                try service.scan(device: device, settings: settings, outputURL: outputURL) { message in
                    Task { @MainActor in
                        self.status = message
                    }
                }
                let image = try ImageProcessor.loadImage(from: outputURL)
                let refreshed = try? service.listDevices()
                await MainActor.run {
                    if let refreshed, !refreshed.isEmpty {
                        self.devices = refreshed
                        self.selectedDeviceID = refreshed[0].id
                    }
                    self.previewImage = image
                    self.lastScanURL = outputURL
                    self.rotationDegrees = 0
                    self.status = preview ? "Preview complete." : "Scan complete."
                    self.isBusy = false
                }
            } catch {
                await MainActor.run {
                    self.status = error.localizedDescription
                    self.isBusy = false
                }
            }
        }
    }

    func rotateClockwise() {
        rotationDegrees = (rotationDegrees + 90) % 360
    }

    func save() {
        guard let image = displayedImage else { return }
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.tiff, .png, .jpeg]
        panel.nameFieldStringValue = invertNegative ? "scan-positive.tiff" : "scan.tiff"
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            try ImageProcessor.write(image, to: url)
            status = "Saved \(url.lastPathComponent)"
        } catch {
            status = error.localizedDescription
        }
    }
}

struct ContentView: View {
    @StateObject private var model = ScanViewModel()

    var body: some View {
        HSplitView {
            controls
                .frame(minWidth: 280, idealWidth: 300, maxWidth: 340)
            preview
                .frame(minWidth: 480)
        }
        .frame(minWidth: 860, minHeight: 560)
        .onAppear { model.refresh() }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("OpticFilm 7300")
                .font(.title2.weight(.semibold))
            Text("Apple Silicon scanning")
                .foregroundStyle(.secondary)

            Picker("Scanner", selection: $model.selectedDeviceID) {
                if model.devices.isEmpty {
                    Text("No scanner found").tag("")
                }
                ForEach(model.devices) { device in
                    Text(device.name).tag(device.id)
                }
            }

            Picker("Mode", selection: $model.mode) {
                ForEach(ScanMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            Picker("Resolution", selection: $model.resolution) {
                ForEach(ScannerService.supportedResolutions, id: \.self) { dpi in
                    Text("\(dpi) dpi").tag(dpi)
                }
            }

            Toggle("Invert negative", isOn: $model.invertNegative)
                .disabled(model.isBusy)

            Button("Rotate 90°") { model.rotateClockwise() }
                .disabled(model.previewImage == nil || model.isBusy)

            Text("Load a 35 mm strip or slide, then preview or scan. 7200 dpi scans are large and slow.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()

            VStack(spacing: 8) {
                Button("Refresh") { model.refresh() }
                    .disabled(model.isBusy)
                Button("Preview") { model.scan(preview: true) }
                    .disabled(model.isBusy || model.selectedDevice == nil)
                Button("Scan") { model.scan(preview: false) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.isBusy || model.selectedDevice == nil)
                Button("Save…") { model.save() }
                    .disabled(model.previewImage == nil || model.isBusy)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Text(model.status)
                .font(.callout)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(20)
    }

    private var preview: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            if let image = model.displayedImage {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(16)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "film")
                        .font(.system(size: 42))
                        .foregroundStyle(.secondary)
                    Text(model.isBusy ? "Scanning…" : "No scan yet")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
