import AppKit
import Foundation

enum ScanMode: String, CaseIterable, Identifiable {
    case color = "Color"
    case gray = "Gray"

    var id: String { rawValue }
}

struct ScannerDevice: Identifiable, Equatable {
    let id: String
    let name: String
}

struct ScanSettings {
    var mode: ScanMode = .color
    var resolution: Int = 1800
    var preview: Bool = false
    var invertNegative: Bool = false
}

enum ScannerError: LocalizedError {
    case saneMissing
    case noScanner
    case scanFailed(String)
    case unreadableImage

    var errorDescription: String? {
        switch self {
        case .saneMissing:
            return "The Apple Silicon scanner driver is not installed. Run: brew install sane-backends"
        case .noScanner:
            return "No OpticFilm 7300 was found. Connect the scanner, power it on, and try again."
        case .scanFailed(let message):
            return message
        case .unreadableImage:
            return "The scan finished, but the image could not be opened."
        }
    }
}

final class ScannerService {
    static let supportedResolutions = [900, 1800, 3600, 7200]

    private let scanimagePath: String
    private let environment: [String: String]
    private let lock = NSLock()

    init() throws {
        let candidates = [
            "/opt/homebrew/bin/scanimage",
            "/usr/local/bin/scanimage"
        ]
        guard let path = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw ScannerError.saneMissing
        }
        scanimagePath = path

        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (env["PATH"] ?? "")
        if let configDir = Self.genesysConfigDirectory() {
            env["SANE_CONFIG_DIR"] = configDir
        } else if FileManager.default.fileExists(atPath: "/opt/homebrew/etc/sane.d") {
            env["SANE_CONFIG_DIR"] = "/opt/homebrew/etc/sane.d"
        }
        environment = env
    }

    func listDevices() throws -> [ScannerDevice] {
        var lastFailure: Error?
        for attempt in 0..<6 {
            do {
                let devices = try probeDevices()
                if !devices.isEmpty {
                    return devices
                }
            } catch {
                lastFailure = error
            }
            if attempt < 5 {
                Thread.sleep(forTimeInterval: 0.5)
            }
        }
        if let lastFailure {
            throw lastFailure
        }
        throw ScannerError.noScanner
    }

    private func probeDevices() throws -> [ScannerDevice] {
        let result = try run(arguments: ["-f", "%d|%v %m%n"])
        guard result.status == 0 else {
            throw ScannerError.scanFailed(clean(result.stderr.isEmpty ? result.stdout : result.stderr))
        }

        return result.stdout
            .split(whereSeparator: \.isNewline)
            .compactMap { line -> ScannerDevice? in
                let parts = line.split(separator: "|", maxSplits: 1).map(String.init)
                guard parts.count == 2 else { return nil }
                let id = parts[0].trimmingCharacters(in: .whitespaces)
                let name = parts[1].trimmingCharacters(in: .whitespaces)
                guard !id.isEmpty else { return nil }
                return ScannerDevice(id: id, name: name.isEmpty ? id : name)
            }
    }

    func currentDevice(preferredID: String?) throws -> ScannerDevice {
        let devices = try listDevices()
        if let preferredID, let match = devices.first(where: { $0.id == preferredID }) {
            return match
        }
        if let filmScanner = devices.first(where: { $0.name.localizedCaseInsensitiveContains("OpticFilm 7300") }) {
            return filmScanner
        }
        return devices[0]
    }

    func scan(
        device: ScannerDevice,
        settings: ScanSettings,
        outputURL: URL,
        progress: @escaping (String) -> Void
    ) throws {
        let firstTarget = scanTarget(for: device)
        do {
            try performScan(deviceID: firstTarget, settings: settings, outputURL: outputURL, progress: progress)
        } catch ScannerError.scanFailed(let message) where isStaleDeviceError(message) {
            let refreshed = try currentDevice(preferredID: nil)
            try performScan(
                deviceID: scanTarget(for: refreshed),
                settings: settings,
                outputURL: outputURL,
                progress: progress
            )
        }
    }

    private func scanTarget(for device: ScannerDevice) -> String {
        // genesys re-enumerates this USB device on every open, so the
        // bus:address in genesys:libusb:001:001 flips after each scan.
        // A single connected scanner can be opened by backend name.
        if device.id.hasPrefix("genesys:") {
            return "genesys"
        }
        return device.id
    }

    private func performScan(
        deviceID: String,
        settings: ScanSettings,
        outputURL: URL,
        progress: @escaping (String) -> Void
    ) throws {
        var arguments = [
            "-d", deviceID,
            "--mode", settings.mode.rawValue,
            "--resolution", "\(settings.resolution)",
            "--format", "tiff",
            "--output-file", outputURL.path,
            "-p"
        ]
        if settings.preview {
            arguments.append("--preview=yes")
        }

        let result = try run(arguments: arguments, progress: progress)
        guard result.status == 0 else {
            throw ScannerError.scanFailed(clean(result.stderr.isEmpty ? result.stdout : result.stderr))
        }
        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            throw ScannerError.unreadableImage
        }
    }

    private func isStaleDeviceError(_ message: String) -> Bool {
        message.lowercased().contains("open of device")
    }

    private static func genesysConfigDirectory() -> String? {
        let source = "/opt/homebrew/etc/sane.d/genesys.conf"
        guard FileManager.default.fileExists(atPath: source) else { return nil }

        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("OpticFilm Scan/sane.d", isDirectory: true)
        let dll = directory.appendingPathComponent("dll.conf")
        let genesys = directory.appendingPathComponent("genesys.conf")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try "genesys\n".write(to: dll, atomically: true, encoding: .utf8)
            try? FileManager.default.removeItem(at: genesys)
            let resolved = URL(fileURLWithPath: source).resolvingSymlinksInPath()
            try FileManager.default.copyItem(at: resolved, to: genesys)
            return directory.path
        } catch {
            return nil
        }
    }

    private struct CommandResult {
        let status: Int32
        let stdout: String
        let stderr: String
    }

    private func run(
        arguments: [String],
        progress: ((String) -> Void)? = nil
    ) throws -> CommandResult {
        lock.lock()
        defer { lock.unlock() }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: scanimagePath)
        process.arguments = arguments
        process.environment = environment

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        let group = DispatchGroup()
        var stdoutData = Data()
        var stderrData = Data()

        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            stdoutData = stdout.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }

        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            let handle = stderr.fileHandleForReading
            while true {
                let chunk = handle.availableData
                if chunk.isEmpty { break }
                stderrData.append(chunk)
                guard let progress, let text = String(data: chunk, encoding: .utf8) else { continue }
                let lines = text.split(whereSeparator: { $0 == "\n" || $0 == "\r" })
                if let last = lines.last(where: { !$0.isEmpty }) {
                    progress(String(last))
                }
            }
            group.leave()
        }

        do {
            try process.run()
        } catch {
            stdout.fileHandleForWriting.closeFile()
            stderr.fileHandleForWriting.closeFile()
            group.wait()
            throw error
        }

        process.waitUntilExit()
        group.wait()

        let stdoutText = String(data: stdoutData, encoding: .utf8) ?? ""
        let stderrText = String(data: stderrData, encoding: .utf8) ?? ""
        return CommandResult(status: process.terminationStatus, stdout: stdoutText, stderr: stderrText)
    }

    private func clean(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "The scanner driver returned an error." : trimmed
    }
}

enum ImageProcessor {
    static func loadImage(from url: URL) throws -> NSImage {
        guard let image = NSImage(contentsOf: url) else {
            throw ScannerError.unreadableImage
        }
        return image
    }

    static func processed(_ image: NSImage, invertNegative: Bool, rotationDegrees: Int) -> NSImage {
        let inverted = invertNegative ? ((try? invert(image)) ?? image) : image
        return rotated(inverted, degrees: rotationDegrees)
    }

    static func rotated(_ image: NSImage, degrees: Int) -> NSImage {
        let normalized = ((degrees % 360) + 360) % 360
        guard normalized != 0,
              let tiff = image.tiffRepresentation,
              let source = NSBitmapImageRep(data: tiff),
              let cgImage = source.cgImage else {
            return image
        }

        let srcWidth = cgImage.width
        let srcHeight = cgImage.height
        let swap = normalized == 90 || normalized == 270
        let dstWidth = swap ? srcHeight : srcWidth
        let dstHeight = swap ? srcWidth : srcHeight
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: dstWidth,
            height: dstHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return image
        }

        context.translateBy(x: CGFloat(dstWidth) / 2, y: CGFloat(dstHeight) / 2)
        context.rotate(by: CGFloat(normalized) * .pi / 180)
        context.draw(
            cgImage,
            in: CGRect(
                x: -CGFloat(srcWidth) / 2,
                y: -CGFloat(srcHeight) / 2,
                width: CGFloat(srcWidth),
                height: CGFloat(srcHeight)
            )
        )

        guard let rotated = context.makeImage() else { return image }
        return NSImage(cgImage: rotated, size: NSSize(width: dstWidth, height: dstHeight))
    }

    static func write(_ image: NSImage, to url: URL) throws {
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff) else {
            throw ScannerError.unreadableImage
        }

        let ext = url.pathExtension.lowercased()
        let data: Data?
        switch ext {
        case "jpg", "jpeg":
            data = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.92])
        case "png":
            data = bitmap.representation(using: .png, properties: [:])
        default:
            data = bitmap.representation(using: .tiff, properties: [:])
        }

        guard let data else {
            throw ScannerError.unreadableImage
        }
        try data.write(to: url)
    }

    private static func invert(_ image: NSImage) throws -> NSImage {
        guard let tiff = image.tiffRepresentation,
              let source = NSBitmapImageRep(data: tiff),
              let cgImage = source.cgImage else {
            throw ScannerError.unreadableImage
        }

        let width = cgImage.width
        let height = cgImage.height
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw ScannerError.unreadableImage
        }

        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let data = context.data else {
            throw ScannerError.unreadableImage
        }

        let bytes = data.bindMemory(to: UInt8.self, capacity: context.bytesPerRow * height)
        for y in 0..<height {
            let row = y * context.bytesPerRow
            for x in 0..<width {
                let i = row + x * 4
                bytes[i] = 255 - bytes[i]
                bytes[i + 1] = 255 - bytes[i + 1]
                bytes[i + 2] = 255 - bytes[i + 2]
            }
        }

        guard let inverted = context.makeImage() else {
            throw ScannerError.unreadableImage
        }
        let output = NSImage(cgImage: inverted, size: NSSize(width: width, height: height))
        return output
    }
}
