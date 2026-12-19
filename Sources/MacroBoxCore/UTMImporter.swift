import Foundation

/// Imports an existing UTM virtual machine that uses the Apple (Virtualization.framework) backend.
///
/// UTM stores the same pieces MacroBox needs: a raw disk image, the auxiliary storage,
/// and the hardware model + machine identifier (inside config.plist). We copy them into
/// a new MacroBox bundle. The original .utm is never modified.
public enum UTMImporter {
    public struct Summary: Sendable {
        public let bundle: VMBundle
        public let config: VMConfig
        public let diskSource: URL
    }

    public static func importVM(at utmURL: URL, as name: String? = nil) throws -> Summary {
        let fm = FileManager.default
        let plistURL = utmURL.appendingPathComponent("config.plist")
        guard let plist = NSDictionary(contentsOf: plistURL) as? [String: Any] else {
            throw MacroBoxError.importFailed("no readable config.plist in \(utmURL.path)")
        }
        guard (plist["Backend"] as? String) == "Apple" else {
            throw MacroBoxError.importFailed("only UTM VMs that use Apple Virtualization (\"Virtualize\" > macOS) can be imported")
        }
        guard let system = plist["System"] as? [String: Any],
              let mac = system["MacPlatform"] as? [String: Any],
              let hw = mac["HardwareModel"] as? Data,
              let mid = mac["MachineIdentifier"] as? Data else {
            throw MacroBoxError.importFailed("this UTM VM has no macOS platform data (is it a Linux VM?)")
        }
        let auxName = (mac["AuxiliaryStoragePath"] as? String) ?? "AuxiliaryStorage"
        let dataDir = utmURL.appendingPathComponent("Data")
        let auxURL = dataDir.appendingPathComponent(auxName)
        guard let drives = plist["Drive"] as? [[String: Any]],
              let imageName = drives.first?["ImageName"] as? String else {
            throw MacroBoxError.importFailed("no disk image listed in config.plist")
        }
        let diskURL = dataDir.appendingPathComponent(imageName)
        guard fm.fileExists(atPath: diskURL.path), fm.fileExists(atPath: auxURL.path) else {
            throw MacroBoxError.importFailed("disk or auxiliary storage missing inside \(dataDir.path)")
        }

        let info = plist["Information"] as? [String: Any]
        let vmName = sanitize(name ?? (info?["Name"] as? String) ?? utmURL.deletingPathExtension().lastPathComponent)
        let displays = plist["Display"] as? [[String: Any]]
        let d = displays?.first
        let diskBytes = (try? fm.attributesOfItem(atPath: diskURL.path)[.size] as? UInt64) ?? 0

        let config = VMConfig(
            name: vmName,
            cpuCount: (system["CPUCount"] as? Int).flatMap { $0 > 0 ? $0 : nil } ?? VMConfig.defaultCPUCount,
            memoryMB: (system["MemorySize"] as? UInt64) ?? VMConfig.defaultMemoryMB,
            diskGB: max(32, diskBytes / (1024 * 1024 * 1024)),
            display: .init(width: (d?["WidthPixels"] as? Int) ?? 1920,
                           height: (d?["HeightPixels"] as? Int) ?? 1080,
                           pixelsPerInch: (d?["PixelsPerInch"] as? Int) ?? 80),
            origin: "imported from UTM: \(utmURL.lastPathComponent)",
            macAddress: (plist["Network"] as? [[String: Any]])?.first?["MacAddress"] as? String)

        try Paths.ensureDirectories()
        let bundle = VMBundle(name: vmName)
        if bundle.exists { throw MacroBoxError.bundleExists(bundle.url) }
        try fm.createDirectory(at: bundle.url, withIntermediateDirectories: true)
        do {
            try hw.write(to: bundle.hardwareModelURL)
            try mid.write(to: bundle.machineIdentifierURL)
            try clone(auxURL, to: bundle.auxiliaryStorageURL)
            try clone(diskURL, to: bundle.diskURL)
            try bundle.save(config)
            try bundle.markInstalled()
        } catch {
            try? fm.removeItem(at: bundle.url)
            throw error
        }
        return Summary(bundle: bundle, config: config, diskSource: diskURL)
    }

    /// APFS clone (instant, no extra space until either copy changes), falling back to a normal copy.
    static func clone(_ src: URL, to dst: URL) throws {
        if Darwin.clonefile(src.path, dst.path, 0) == 0 { return }
        try FileManager.default.copyItem(at: src, to: dst)
    }

    static func sanitize(_ s: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_ "))
        let cleaned = String(s.unicodeScalars.filter { allowed.contains($0) })
        return cleaned.isEmpty ? "MacroVM" : cleaned
    }
}
