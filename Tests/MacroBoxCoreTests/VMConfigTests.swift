import Foundation
import Testing
@testable import MacroBoxCore

@Suite("VM settings")
struct VMConfigTests {
    @Test("Defaults fit a macro VM")
    func defaultsFitAMacroVM() {
        let config = VMConfig(name: "Test")
        #expect((2...4).contains(config.cpuCount))
        #expect((4096...6144).contains(config.memoryMB))
        #expect(config.diskGB == 64)
        #expect(config.shareFolder)
    }

    @Test("Default screen is non-Retina 1920x1080")
    func defaultDisplay() {
        let display = VMConfig(name: "Test").display
        #expect(display.width == 1920)
        #expect(display.height == 1080)
        #expect(display.pixelsPerInch < 100, "macro tools need a non-Retina screen")
    }

    @Test("Defaults are valid on this Mac")
    func defaultsValidate() throws {
        try VMConfig(name: "Test").validate()
    }

    enum BadSetting: String, CaseIterable, Sendable {
        case moreCPUsThanTheMac, zeroCPUs, tooLittleMemory, allOfTheMacsMemory, tinyDisk, tinyScreen

        func apply(to config: inout VMConfig) {
            switch self {
            case .moreCPUsThanTheMac: config.cpuCount = ProcessInfo.processInfo.processorCount + 1
            case .zeroCPUs: config.cpuCount = 0
            case .tooLittleMemory: config.memoryMB = 1024
            case .allOfTheMacsMemory: config.memoryMB = ProcessInfo.processInfo.physicalMemory / (1024 * 1024)
            case .tinyDisk: config.diskGB = 16
            case .tinyScreen: config.display = .init(width: 640, height: 480)
            }
        }
    }

    @Test("Rejects settings this Mac can't provide", arguments: BadSetting.allCases)
    func rejects(_ bad: BadSetting) {
        var config = VMConfig(name: "Test")
        bad.apply(to: &config)
        #expect(macroBoxError { try config.validate() }?.isInvalidConfig == true)
    }

    @Test("Settings survive a JSON round trip")
    func jsonRoundTrip() throws {
        var config = VMConfig(name: "Round Trip", cpuCount: 3, memoryMB: 5120, diskGB: 48)
        config.origin = "unit test"
        config.audioOutput = false
        let data = try JSONEncoder().encode(config)
        #expect(try JSONDecoder().decode(VMConfig.self, from: data) == config)
    }

    @Test("Too-new restore image error names both versions")
    func guestTooNewMessage() {
        let message = MacroBoxError.guestTooNew(guest: "26.1", host: "15.8").localizedDescription
        #expect(message.contains("26.1"))
        #expect(message.contains("15.8"))
    }
}
