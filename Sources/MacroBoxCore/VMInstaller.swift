import Foundation
import Virtualization

/// Creates a new VM bundle and installs macOS into it from a restore image (.ipsw).
@MainActor
public final class VMInstaller {
    public enum Phase: Sendable, Equatable {
        case downloading(fraction: Double)
        case preparing
        case installing(fraction: Double)
        case done
    }

    private var installer: VZMacOSInstaller?
    private var observation: NSKeyValueObservation?

    public init() {}

    /// Version of the host, e.g. "15.8".
    public nonisolated static var hostVersion: OperatingSystemVersion {
        ProcessInfo.processInfo.operatingSystemVersion
    }

    /// Loads an image and checks it can run on this host. Returns the image and the configuration requirements.
    public static func inspect(ipsw: URL) async throws -> (VZMacOSRestoreImage, VZMacOSConfigurationRequirements) {
        let image = try await VZMacOSRestoreImage.image(from: ipsw)
        try ensureNotNewerThanHost(image.operatingSystemVersion)
        guard let req = image.mostFeaturefulSupportedConfiguration, req.hardwareModel.isSupported else {
            throw MacroBoxError.notMacOSRestoreImage
        }
        return (image, req)
    }

    /// Throws `guestTooNew` if `guest` is a newer macOS than this Mac runs.
    /// Virtualization.framework can't install a newer macOS than the host.
    public nonisolated static func ensureNotNewerThanHost(_ guest: OperatingSystemVersion) throws {
        let host = hostVersion
        if (guest.majorVersion, guest.minorVersion) > (host.majorVersion, host.minorVersion) {
            throw MacroBoxError.guestTooNew(guest: guest.short, host: host.short)
        }
    }

    /// Asks Apple for its newest restore image and downloads it to the cache.
    /// Apple may offer a newer macOS than this Mac runs, so the version is checked
    /// before the multi-gigabyte download starts, not after.
    public static func downloadLatestSupported(progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let image = try await VZMacOSRestoreImage.latestSupported
        try ensureNotNewerThanHost(image.operatingSystemVersion)
        let dest = Paths.ipswCache.appendingPathComponent(image.url.lastPathComponent)
        if FileManager.default.fileExists(atPath: dest.path) { return dest }
        try Paths.ensureDirectories()
        try await Downloader.download(image.url, to: dest, progress: progress)
        return dest
    }

    /// Creates the bundle and runs the macOS installer. Must be called on the main actor.
    public func install(config: VMConfig, ipsw: URL, onPhase: @escaping (Phase) -> Void) async throws -> VMBundle {
        try config.validate()
        try Paths.ensureDirectories()
        let bundle = VMBundle(name: config.name)
        if bundle.exists { throw MacroBoxError.bundleExists(bundle.url) }

        onPhase(.preparing)
        let (_, req) = try await Self.inspect(ipsw: ipsw)
        if config.cpuCount < req.minimumSupportedCPUCount {
            throw MacroBoxError.invalidConfig("this macOS version needs at least \(req.minimumSupportedCPUCount) CPUs")
        }
        if config.memoryMB * 1024 * 1024 < req.minimumSupportedMemorySize {
            throw MacroBoxError.invalidConfig("this macOS version needs at least \(req.minimumSupportedMemorySize / 1024 / 1024) MB of memory")
        }

        // Write the platform identity. These files define "this" virtual Mac forever.
        try bundle.save(config)
        do {
            try req.hardwareModel.dataRepresentation.write(to: bundle.hardwareModelURL)
            try VZMacMachineIdentifier().dataRepresentation.write(to: bundle.machineIdentifierURL)
            _ = try VZMacAuxiliaryStorage(creatingStorageAt: bundle.auxiliaryStorageURL,
                                          hardwareModel: req.hardwareModel,
                                          options: [])
            try bundle.createSparseDisk(sizeGB: config.diskGB)

            let vmConfig = try VMFactory.makeConfiguration(for: bundle, config: config)
            let vm = VZVirtualMachine(configuration: vmConfig)
            let installer = VZMacOSInstaller(virtualMachine: vm, restoringFromImageAt: ipsw)
            self.installer = installer
            observation = installer.progress.observe(\.fractionCompleted, options: [.new]) { p, _ in
                let f = p.fractionCompleted
                Task { @MainActor in onPhase(.installing(fraction: f)) }
            }
            onPhase(.installing(fraction: 0))
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                installer.install { result in c.resume(with: result) }
            }
            observation = nil
            self.installer = nil
            try bundle.markInstalled()
            onPhase(.done)
            return bundle
        } catch {
            // Don't leave a half-made VM behind.
            observation = nil
            self.installer = nil
            try? FileManager.default.removeItem(at: bundle.url)
            throw error
        }
    }
}

extension OperatingSystemVersion {
    public var short: String { "\(majorVersion).\(minorVersion)" + (patchVersion > 0 ? ".\(patchVersion)" : "") }
}

extension VZMacOSRestoreImage {
    static func image(from url: URL) async throws -> VZMacOSRestoreImage {
        try await withCheckedThrowingContinuation { c in
            VZMacOSRestoreImage.load(from: url) { c.resume(with: $0) }
        }
    }

    static var latestSupported: VZMacOSRestoreImage {
        get async throws {
            try await withCheckedThrowingContinuation { c in
                VZMacOSRestoreImage.fetchLatestSupported { c.resume(with: $0) }
            }
        }
    }
}

/// Minimal resumable-ish downloader with progress (no third-party deps).
final class Downloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let dest: URL
    private let progress: @Sendable (Double) -> Void
    private var continuation: CheckedContinuation<Void, Error>?

    private init(dest: URL, progress: @escaping @Sendable (Double) -> Void) {
        self.dest = dest
        self.progress = progress
    }

    static func download(_ url: URL, to dest: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        let d = Downloader(dest: dest, progress: progress)
        let session = URLSession(configuration: .default, delegate: d, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            d.continuation = c
            session.downloadTask(with: url).resume()
        }
    }

    func urlSession(_ s: URLSession, downloadTask: URLSessionDownloadTask, didWriteData _: Int64,
                    totalBytesWritten w: Int64, totalBytesExpectedToWrite t: Int64) {
        if t > 0 { progress(Double(w) / Double(t)) }
    }

    func urlSession(_ s: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo loc: URL) {
        do {
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.moveItem(at: loc, to: dest)
            continuation?.resume(); continuation = nil
        } catch {
            continuation?.resume(throwing: error); continuation = nil
        }
    }

    func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error { continuation?.resume(throwing: error); continuation = nil }
    }
}
