import Foundation
import Virtualization

/// A VM on disk: `~/Library/Application Support/MacroBox/VMs/<name>.vm/`
///
///     config.json        user settings (VMConfig)
///     Disk.img           sparse raw disk image
///     AuxiliaryStorage   NVRAM-like storage created at install time
///     HardwareModel      VZMacHardwareModel.dataRepresentation
///     MachineIdentifier  VZMacMachineIdentifier.dataRepresentation
///
/// The hardware model and machine identifier must stay the same for the life
/// of the VM, or macOS inside it will no longer boot.
public struct VMBundle: Sendable {
    public let url: URL

    public init(url: URL) { self.url = url }
    public init(name: String) { self.url = Paths.bundleURL(named: name) }

    public var configURL: URL { url.appendingPathComponent("config.json") }
    public var diskURL: URL { url.appendingPathComponent("Disk.img") }
    public var auxiliaryStorageURL: URL { url.appendingPathComponent("AuxiliaryStorage") }
    public var hardwareModelURL: URL { url.appendingPathComponent("HardwareModel") }
    public var machineIdentifierURL: URL { url.appendingPathComponent("MachineIdentifier") }
    /// Present only after a successful install.
    public var installedMarkerURL: URL { url.appendingPathComponent(".installed") }

    public var exists: Bool { FileManager.default.fileExists(atPath: configURL.path) }
    public var isInstalled: Bool { FileManager.default.fileExists(atPath: installedMarkerURL.path) }

    public static func all() -> [VMBundle] {
        let items = (try? FileManager.default.contentsOfDirectory(
            at: Paths.vmsDirectory, includingPropertiesForKeys: nil)) ?? []
        return items.filter { $0.pathExtension == "vm" }
            .map(VMBundle.init(url:))
            .filter(\.exists)
            .sorted { $0.url.lastPathComponent < $1.url.lastPathComponent }
    }

    // MARK: config

    public func loadConfig() throws -> VMConfig {
        guard exists else { throw MacroBoxError.bundleMissing(url) }
        return try JSONDecoder().decode(VMConfig.self, from: Data(contentsOf: configURL))
    }

    public func save(_ config: VMConfig) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(config).write(to: configURL, options: .atomic)
    }

    // MARK: platform identity

    public func loadHardwareModel() throws -> VZMacHardwareModel {
        let data = try Data(contentsOf: hardwareModelURL)
        guard let model = VZMacHardwareModel(dataRepresentation: data) else {
            throw MacroBoxError.vmFailed("HardwareModel file is corrupt")
        }
        guard model.isSupported else {
            throw MacroBoxError.unsupportedHost("This VM's hardware model is not supported on this Mac.")
        }
        return model
    }

    public func loadMachineIdentifier() throws -> VZMacMachineIdentifier {
        let data = try Data(contentsOf: machineIdentifierURL)
        guard let id = VZMacMachineIdentifier(dataRepresentation: data) else {
            throw MacroBoxError.vmFailed("MachineIdentifier file is corrupt")
        }
        return id
    }

    /// Creates an empty sparse disk of `sizeGB`. Only the blocks the guest writes use real space.
    public func createSparseDisk(sizeGB: UInt64) throws {
        let path = diskURL.path
        guard FileManager.default.createFile(atPath: path, contents: nil) else {
            throw MacroBoxError.vmFailed("Could not create \(path)")
        }
        let handle = try FileHandle(forWritingTo: diskURL)
        defer { try? handle.close() }
        try handle.truncate(atOffset: sizeGB * 1024 * 1024 * 1024)
    }

    public func markInstalled() throws {
        try Data().write(to: installedMarkerURL)
    }

    /// Bytes actually used on disk by the bundle (sparse-aware).
    public func allocatedSize() -> UInt64 {
        guard let e = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey]) else { return 0 }
        var total: UInt64 = 0
        for case let f as URL in e {
            let v = try? f.resourceValues(forKeys: [.totalFileAllocatedSizeKey])
            total += UInt64(v?.totalFileAllocatedSize ?? 0)
        }
        return total
    }
}
