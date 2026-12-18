import XCTest
@testable import MacroBoxCore

final class UTMImporterTests: TempHomeTestCase {
    func testImportsAnAppleBackendMacVM() throws {
        let utm = try makeFakeUTM()
        let summary = try UTMImporter.importVM(at: utm)

        XCTAssertEqual(summary.config.name, "Bee VM")
        XCTAssertEqual(summary.config.cpuCount, 3)
        XCTAssertEqual(summary.config.memoryMB, 5120)
        XCTAssertEqual(summary.config.diskGB, 32, "tiny disks are reported as the 32 GB minimum")
        XCTAssertEqual(summary.config.display, .init(width: 1920, height: 1080, pixelsPerInch: 80))
        XCTAssertNotNil(summary.config.origin)

        let bundle = summary.bundle
        XCTAssertTrue(bundle.isInstalled)
        XCTAssertEqual(try bundle.loadConfig(), summary.config)
        XCTAssertEqual(try Data(contentsOf: bundle.hardwareModelURL), Data([1, 2, 3]))
        XCTAssertEqual(try Data(contentsOf: bundle.machineIdentifierURL), Data([4, 5, 6]))
        XCTAssertEqual(try Data(contentsOf: bundle.auxiliaryStorageURL), Data("aux".utf8))
        XCTAssertEqual(try Data(contentsOf: bundle.diskURL).count, 4096)
    }

    func testLeavesTheOriginalUntouched() throws {
        let utm = try makeFakeUTM()
        let disk = utm.appendingPathComponent("Data/disk0.img")
        let before = try Data(contentsOf: disk)

        let summary = try UTMImporter.importVM(at: utm)
        try Data(repeating: 0xFF, count: 16).write(to: summary.bundle.diskURL)

        XCTAssertEqual(try Data(contentsOf: disk), before, "writing to the copy must not change the original")
    }

    func testCustomNameWins() throws {
        let summary = try UTMImporter.importVM(at: try makeFakeUTM(), as: "BeeBox")
        XCTAssertEqual(summary.config.name, "BeeBox")
        XCTAssertEqual(summary.bundle.url.lastPathComponent, "BeeBox.vm")
    }

    func testRefusesToOverwriteAnExistingVM() throws {
        let utm = try makeFakeUTM()
        _ = try UTMImporter.importVM(at: utm)
        XCTAssertThrowsError(try UTMImporter.importVM(at: utm)) { error in
            guard let error = error as? MacroBoxError, case .bundleExists = error else {
                return XCTFail("expected bundleExists, got \(error)")
            }
        }
    }

    func testRejectsQEMUBackend() throws {
        let utm = try makeFakeUTM(backend: "QEMU")
        assertImportFails(utm)
        XCTAssertTrue(VMBundle.all().isEmpty)
    }

    func testRejectsLinuxVMs() throws {
        assertImportFails(try makeFakeUTM(includeMacPlatform: false))
    }

    func testRejectsFolderWithoutConfig() throws {
        let empty = home.appendingPathComponent("Empty.utm", isDirectory: true)
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        assertImportFails(empty)
    }

    func testSanitizeKeepsNamesSafe() {
        XCTAssertEqual(UTMImporter.sanitize("Bee VM!"), "Bee VM")
        XCTAssertEqual(UTMImporter.sanitize("../../etc"), "etc")
        XCTAssertEqual(UTMImporter.sanitize("Bee_VM-2"), "Bee_VM-2")
        XCTAssertEqual(UTMImporter.sanitize("!!!"), "MacroVM")
    }

    // MARK: helpers

    /// Builds a minimal `.utm` package laid out the way UTM 4/5 stores Apple-backend VMs.
    private func makeFakeUTM(backend: String = "Apple", includeMacPlatform: Bool = true) throws -> URL {
        let utm = home.appendingPathComponent("Source/Bee VM!.utm", isDirectory: true)
        let data = utm.appendingPathComponent("Data", isDirectory: true)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        try Data("aux".utf8).write(to: data.appendingPathComponent("AuxiliaryStorage"))
        try Data(count: 4096).write(to: data.appendingPathComponent("disk0.img"))

        var system: [String: Any] = ["CPUCount": 3, "MemorySize": 5120]
        if includeMacPlatform {
            system["MacPlatform"] = [
                "HardwareModel": Data([1, 2, 3]),
                "MachineIdentifier": Data([4, 5, 6]),
                "AuxiliaryStoragePath": "AuxiliaryStorage",
            ]
        }
        let plist: [String: Any] = [
            "Backend": backend,
            "Information": ["Name": "Bee VM!"],
            "System": system,
            "Drive": [["ImageName": "disk0.img"]],
            "Display": [["WidthPixels": 1920, "HeightPixels": 1080, "PixelsPerInch": 80]],
        ]
        let xml = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try xml.write(to: utm.appendingPathComponent("config.plist"))
        return utm
    }

    private func assertImportFails(_ utm: URL, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try UTMImporter.importVM(at: utm), file: file, line: line) { error in
            guard let error = error as? MacroBoxError, case .importFailed = error else {
                return XCTFail("expected importFailed, got \(error)", file: file, line: line)
            }
        }
    }
}
