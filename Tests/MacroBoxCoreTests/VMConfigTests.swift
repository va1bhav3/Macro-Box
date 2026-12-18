import XCTest
@testable import MacroBoxCore

final class VMConfigTests: XCTestCase {
    private var hostMB: UInt64 { ProcessInfo.processInfo.physicalMemory / (1024 * 1024) }

    func testDefaultsFitAMacroVM() {
        let config = VMConfig(name: "Test")
        XCTAssertTrue((2...4).contains(config.cpuCount))
        XCTAssertTrue((4096...6144).contains(config.memoryMB))
        XCTAssertEqual(config.diskGB, 64)
        XCTAssertTrue(config.shareFolder)
    }

    func testDefaultDisplayIsNonRetina1080p() {
        let display = VMConfig(name: "Test").display
        XCTAssertEqual(display.width, 1920)
        XCTAssertEqual(display.height, 1080)
        XCTAssertLessThan(display.pixelsPerInch, 100, "macro tools need a non-Retina screen")
    }

    func testDefaultConfigIsValidOnThisMac() throws {
        try VMConfig(name: "Test").validate()
    }

    func testRejectsTooManyCPUs() {
        var config = VMConfig(name: "Test")
        config.cpuCount = ProcessInfo.processInfo.processorCount + 1
        assertInvalid(config)
    }

    func testRejectsZeroCPUs() {
        var config = VMConfig(name: "Test")
        config.cpuCount = 0
        assertInvalid(config)
    }

    func testRejectsTooLittleMemory() {
        var config = VMConfig(name: "Test")
        config.memoryMB = 1024
        assertInvalid(config)
    }

    func testRejectsMoreThanThreeQuartersOfHostMemory() {
        var config = VMConfig(name: "Test")
        config.memoryMB = hostMB
        assertInvalid(config)
    }

    func testRejectsTinyDisk() {
        var config = VMConfig(name: "Test")
        config.diskGB = 16
        assertInvalid(config)
    }

    func testRejectsTinyDisplay() {
        var config = VMConfig(name: "Test")
        config.display = .init(width: 640, height: 480)
        assertInvalid(config)
    }

    func testJSONRoundTrip() throws {
        var config = VMConfig(name: "Round Trip", cpuCount: 3, memoryMB: 5120, diskGB: 48)
        config.origin = "unit test"
        config.audioOutput = false
        let data = try JSONEncoder().encode(config)
        XCTAssertEqual(try JSONDecoder().decode(VMConfig.self, from: data), config)
    }

    func testGuestTooNewMessageNamesBothVersions() {
        let message = MacroBoxError.guestTooNew(guest: "26.1", host: "15.8").localizedDescription
        XCTAssertTrue(message.contains("26.1"))
        XCTAssertTrue(message.contains("15.8"))
    }

    private func assertInvalid(_ config: VMConfig, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try config.validate(), file: file, line: line) { error in
            guard let error = error as? MacroBoxError, case .invalidConfig = error else {
                return XCTFail("expected invalidConfig, got \(error)", file: file, line: line)
            }
        }
    }
}
