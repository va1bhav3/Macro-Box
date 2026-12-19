import Foundation

/// User-facing settings for one VM, stored as `config.json` inside the bundle.
public struct VMConfig: Codable, Equatable, Sendable {
    public var name: String
    public var cpuCount: Int
    public var memoryMB: UInt64
    public var diskGB: UInt64
    public var display: Display
    public var shareFolder: Bool
    public var audioOutput: Bool
    /// Free-form note about where the VM came from (e.g. "imported from UTM").
    public var origin: String?
    /// Fixed network MAC address, so the VM keeps the same IP across restarts.
    /// Generated on first start if missing.
    public var macAddress: String?

    public struct Display: Codable, Equatable, Sendable {
        public var width: Int
        public var height: Int
        /// ~80 ppi makes macOS treat the screen as non-Retina. Many macro tools
        /// (Revolution Macro included) refuse to run on a Retina/HiDPI display.
        public var pixelsPerInch: Int

        public init(width: Int = 1920, height: Int = 1080, pixelsPerInch: Int = 80) {
            self.width = width
            self.height = height
            self.pixelsPerInch = pixelsPerInch
        }
    }

    public init(
        name: String,
        cpuCount: Int = VMConfig.defaultCPUCount,
        memoryMB: UInt64 = VMConfig.defaultMemoryMB,
        diskGB: UInt64 = 64,
        display: Display = Display(),
        shareFolder: Bool = true,
        audioOutput: Bool = true,
        origin: String? = nil,
        macAddress: String? = nil
    ) {
        self.name = name
        self.cpuCount = cpuCount
        self.memoryMB = memoryMB
        self.diskGB = diskGB
        self.display = display
        self.shareFolder = shareFolder
        self.audioOutput = audioOutput
        self.origin = origin
        self.macAddress = macAddress
    }

    /// min(4, host cores - 2), but at least 2.
    public static var defaultCPUCount: Int {
        max(2, min(4, ProcessInfo.processInfo.processorCount - 2))
    }

    /// 6 GB, but never more than 40% of host RAM (and at least 4 GB).
    public static var defaultMemoryMB: UInt64 {
        let hostMB = ProcessInfo.processInfo.physicalMemory / (1024 * 1024)
        let cap = hostMB * 40 / 100
        return max(4096, min(6144, cap))
    }

    /// Checks the values against what this Mac can actually provide.
    public func validate() throws {
        let hostCPUs = ProcessInfo.processInfo.processorCount
        guard cpuCount >= 1, cpuCount <= hostCPUs else {
            throw MacroBoxError.invalidConfig("cpus must be between 1 and \(hostCPUs) on this Mac")
        }
        let hostMB = ProcessInfo.processInfo.physicalMemory / (1024 * 1024)
        guard memoryMB >= 2048, memoryMB <= hostMB * 75 / 100 else {
            throw MacroBoxError.invalidConfig("memory must be between 2048 MB and \(hostMB * 75 / 100) MB on this Mac")
        }
        guard diskGB >= 32 else {
            throw MacroBoxError.invalidConfig("disk must be at least 32 GB (macOS itself needs ~20 GB)")
        }
        guard display.width >= 800, display.height >= 600, display.pixelsPerInch > 0 else {
            throw MacroBoxError.invalidConfig("display must be at least 800x600")
        }
    }
}

public enum MacroBoxError: LocalizedError {
    case invalidConfig(String)
    case bundleExists(URL)
    case bundleMissing(URL)
    case unsupportedHost(String)
    case guestTooNew(guest: String, host: String)
    case notMacOSRestoreImage
    case importFailed(String)
    case vmFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidConfig(let m): return "Invalid settings: \(m)"
        case .bundleExists(let u): return "A VM already exists at \(u.path)"
        case .bundleMissing(let u): return "No VM found at \(u.path). Create one first with `macrobox create`."
        case .unsupportedHost(let m): return m
        case .guestTooNew(let guest, let host):
            return "This restore image is macOS \(guest), but this Mac runs macOS \(host). MacroBox installs macOS \(host) or older. Use an older image, then update the VM with Software Update inside it, which can take it past this Mac's version."
        case .notMacOSRestoreImage: return "That file is not a usable macOS restore image (.ipsw) for this Mac."
        case .importFailed(let m): return "Import failed: \(m)"
        case .vmFailed(let m): return m
        }
    }
}
