import Foundation
@testable import MacroBoxCore

/// Runs `body` with every MacroBox folder moved into a fresh temporary directory,
/// so tests never touch the real ~/Library/Application Support/MacroBox.
/// The override is task-local, so tests can safely run in parallel.
func withTempHome<R>(_ body: (URL) throws -> R) throws -> R {
    let home = FileManager.default.temporaryDirectory
        .appendingPathComponent("macrobox-tests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: home) }
    return try Paths.$rootOverride.withValue(home) { try body(home) }
}

/// The MacroBoxError thrown by `body`, or nil if it threw nothing or another error type.
func macroBoxError(_ body: () throws -> Void) -> MacroBoxError? {
    do { try body() } catch let error as MacroBoxError { return error } catch {}
    return nil
}

extension MacroBoxError {
    var isInvalidConfig: Bool { if case .invalidConfig = self { return true }; return false }
    var isBundleMissing: Bool { if case .bundleMissing = self { return true }; return false }
    var isBundleExists: Bool { if case .bundleExists = self { return true }; return false }
    var isImportFailed: Bool { if case .importFailed = self { return true }; return false }
}
