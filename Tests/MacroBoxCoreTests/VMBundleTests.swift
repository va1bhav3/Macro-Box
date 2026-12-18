import XCTest
@testable import MacroBoxCore

final class VMBundleTests: TempHomeTestCase {
    func testPathsFollowMacroBoxHome() {
        XCTAssertEqual(Paths.appSupport.path, home.path)
        XCTAssertTrue(Paths.vmsDirectory.path.hasPrefix(home.path))
        XCTAssertTrue(Paths.sharedFolder.path.hasPrefix(home.path))
        XCTAssertTrue(Paths.ipswCache.path.hasPrefix(home.path))
    }

    func testSaveThenLoadConfig() throws {
        try Paths.ensureDirectories()
        let bundle = VMBundle(name: "Farm")
        XCTAssertFalse(bundle.exists)

        var config = VMConfig(name: "Farm")
        config.origin = "unit test"
        try bundle.save(config)

        XCTAssertTrue(bundle.exists)
        XCTAssertFalse(bundle.isInstalled)
        XCTAssertEqual(try bundle.loadConfig(), config)
    }

    func testLoadingAMissingVMThrows() {
        XCTAssertThrowsError(try VMBundle(name: "Missing").loadConfig()) { error in
            guard let error = error as? MacroBoxError, case .bundleMissing = error else {
                return XCTFail("expected bundleMissing, got \(error)")
            }
        }
    }

    func testListsOnlyRealVMsSortedByName() throws {
        try Paths.ensureDirectories()
        try VMBundle(name: "Zeta").save(VMConfig(name: "Zeta"))
        try VMBundle(name: "Alpha").save(VMConfig(name: "Alpha"))
        // A folder without config.json is not a VM.
        try FileManager.default.createDirectory(
            at: Paths.vmsDirectory.appendingPathComponent("Junk.vm"), withIntermediateDirectories: true)

        XCTAssertEqual(VMBundle.all().map(\.url.lastPathComponent), ["Alpha.vm", "Zeta.vm"])
    }

    func testSparseDiskTakesAlmostNoSpace() throws {
        let bundle = VMBundle(name: "Sparse")
        try bundle.save(VMConfig(name: "Sparse"))
        try bundle.createSparseDisk(sizeGB: 4)

        let attributes = try FileManager.default.attributesOfItem(atPath: bundle.diskURL.path)
        XCTAssertEqual(attributes[.size] as? UInt64, 4 * 1024 * 1024 * 1024)
        XCTAssertLessThan(bundle.allocatedSize(), 16 * 1024 * 1024, "disk image should be sparse")
    }

    func testInstalledMarker() throws {
        let bundle = VMBundle(name: "Marked")
        try bundle.save(VMConfig(name: "Marked"))
        try bundle.markInstalled()
        XCTAssertTrue(bundle.isInstalled)
    }
}
