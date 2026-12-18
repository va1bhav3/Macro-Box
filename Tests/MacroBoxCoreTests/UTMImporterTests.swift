import Foundation
import Testing
@testable import MacroBoxCore

@Suite("Importing UTM VMs")
struct UTMImporterTests {
    @Test("Imports an Apple-backend macOS VM")
    func importsMacVM() throws {
        try withTempHome { home in
            let summary = try UTMImporter.importVM(at: try makeFakeUTM(in: home))

            #expect(summary.config.name == "Bee VM")
            #expect(summary.config.cpuCount == 3)
            #expect(summary.config.memoryMB == 5120)
            #expect(summary.config.diskGB == 32, "tiny disks are reported as the 32 GB minimum")
            #expect(summary.config.display == .init(width: 1920, height: 1080, pixelsPerInch: 80))
            #expect(summary.config.origin != nil)

            let bundle = summary.bundle
            #expect(bundle.isInstalled)
            #expect(try bundle.loadConfig() == summary.config)
            #expect(try Data(contentsOf: bundle.hardwareModelURL) == Data([1, 2, 3]))
            #expect(try Data(contentsOf: bundle.machineIdentifierURL) == Data([4, 5, 6]))
            #expect(try Data(contentsOf: bundle.auxiliaryStorageURL) == Data("aux".utf8))
            #expect(try Data(contentsOf: bundle.diskURL).count == 4096)
        }
    }

    @Test("Never changes the original VM")
    func leavesOriginalUntouched() throws {
        try withTempHome { home in
            let utm = try makeFakeUTM(in: home)
            let disk = utm.appendingPathComponent("Data/disk0.img")
            let before = try Data(contentsOf: disk)

            let summary = try UTMImporter.importVM(at: utm)
            try Data(repeating: 0xFF, count: 16).write(to: summary.bundle.diskURL)

            #expect(try Data(contentsOf: disk) == before, "writing to the copy must not change the original")
        }
    }

    @Test("A name given on the command line wins")
    func customName() throws {
        try withTempHome { home in
            let summary = try UTMImporter.importVM(at: try makeFakeUTM(in: home), as: "BeeBox")
            #expect(summary.config.name == "BeeBox")
            #expect(summary.bundle.url.lastPathComponent == "BeeBox.vm")
        }
    }

    @Test("Refuses to overwrite an existing VM")
    func noOverwrite() throws {
        try withTempHome { home in
            let utm = try makeFakeUTM(in: home)
            _ = try UTMImporter.importVM(at: utm)
            #expect(macroBoxError { _ = try UTMImporter.importVM(at: utm) }?.isBundleExists == true)
        }
    }

    @Test("Rejects QEMU-backend VMs")
    func rejectsQEMU() throws {
        try withTempHome { home in
            let utm = try makeFakeUTM(in: home, backend: "QEMU")
            #expect(macroBoxError { _ = try UTMImporter.importVM(at: utm) }?.isImportFailed == true)
            #expect(VMBundle.all().isEmpty)
        }
    }

    @Test("Rejects Linux VMs")
    func rejectsLinux() throws {
        try withTempHome { home in
            let utm = try makeFakeUTM(in: home, includeMacPlatform: false)
            #expect(macroBoxError { _ = try UTMImporter.importVM(at: utm) }?.isImportFailed == true)
        }
    }

    @Test("Rejects a folder with no config.plist")
    func rejectsMissingConfig() throws {
        try withTempHome { home in
            let empty = home.appendingPathComponent("Empty.utm", isDirectory: true)
            try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
            #expect(macroBoxError { _ = try UTMImporter.importVM(at: empty) }?.isImportFailed == true)
        }
    }

    @Test("VM names are made safe for file paths", arguments: [
        ("Bee VM!", "Bee VM"),
        ("../../etc", "etc"),
        ("Bee_VM-2", "Bee_VM-2"),
        ("!!!", "MacroVM"),
    ])
    func sanitize(input: String, expected: String) {
        #expect(UTMImporter.sanitize(input) == expected)
    }

    /// Builds a minimal `.utm` package laid out the way UTM 4/5 stores Apple-backend VMs.
    private func makeFakeUTM(in home: URL, backend: String = "Apple", includeMacPlatform: Bool = true) throws -> URL {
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
}
