import XCTest
@testable import MacroBoxCore

/// Points MacroBox at a fresh temporary folder (via `MACROBOX_HOME`) for each test,
/// so tests never touch the real ~/Library/Application Support/MacroBox.
class TempHomeTestCase: XCTestCase {
    var home: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        home = FileManager.default.temporaryDirectory
            .appendingPathComponent("macrobox-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        setenv("MACROBOX_HOME", home.path, 1)
    }

    override func tearDownWithError() throws {
        unsetenv("MACROBOX_HOME")
        try? FileManager.default.removeItem(at: home)
        try super.tearDownWithError()
    }
}
