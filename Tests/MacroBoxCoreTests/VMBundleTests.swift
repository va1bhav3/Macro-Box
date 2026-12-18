import Foundation
import Testing
@testable import MacroBoxCore

@Suite("VM bundles on disk")
struct VMBundleTests {
    @Test("All folders move under the override")
    func pathsFollowOverride() throws {
        try withTempHome { home in
            #expect(Paths.appSupport.path == home.path)
            #expect(Paths.vmsDirectory.path.hasPrefix(home.path))
            #expect(Paths.sharedFolder.path.hasPrefix(home.path))
            #expect(Paths.ipswCache.path.hasPrefix(home.path))
        }
    }

    @Test("Saved settings load back unchanged")
    func saveThenLoad() throws {
        try withTempHome { _ in
            try Paths.ensureDirectories()
            let bundle = VMBundle(name: "Farm")
            #expect(!bundle.exists)

            var config = VMConfig(name: "Farm")
            config.origin = "unit test"
            try bundle.save(config)

            #expect(bundle.exists)
            #expect(!bundle.isInstalled)
            #expect(try bundle.loadConfig() == config)
        }
    }

    @Test("Loading a missing VM fails clearly")
    func missingVM() throws {
        try withTempHome { _ in
            #expect(macroBoxError { _ = try VMBundle(name: "Missing").loadConfig() }?.isBundleMissing == true)
        }
    }

    @Test("Lists only real VMs, sorted by name")
    func listsRealVMs() throws {
        try withTempHome { _ in
            try Paths.ensureDirectories()
            try VMBundle(name: "Zeta").save(VMConfig(name: "Zeta"))
            try VMBundle(name: "Alpha").save(VMConfig(name: "Alpha"))
            // A folder without config.json is not a VM.
            try FileManager.default.createDirectory(
                at: Paths.vmsDirectory.appendingPathComponent("Junk.vm"), withIntermediateDirectories: true)

            #expect(VMBundle.all().map(\.url.lastPathComponent) == ["Alpha.vm", "Zeta.vm"])
        }
    }

    @Test("A new disk image is sparse")
    func sparseDisk() throws {
        try withTempHome { _ in
            let bundle = VMBundle(name: "Sparse")
            try bundle.save(VMConfig(name: "Sparse"))
            try bundle.createSparseDisk(sizeGB: 4)

            let attributes = try FileManager.default.attributesOfItem(atPath: bundle.diskURL.path)
            let size = try #require(attributes[.size] as? UInt64)
            #expect(size == 4 * 1024 * 1024 * 1024)
            #expect(bundle.allocatedSize() < 16 * 1024 * 1024, "disk image should take almost no space")
        }
    }

    @Test("Installed marker is recorded")
    func installedMarker() throws {
        try withTempHome { _ in
            let bundle = VMBundle(name: "Marked")
            try bundle.save(VMConfig(name: "Marked"))
            try bundle.markInstalled()
            #expect(bundle.isInstalled)
        }
    }
}
