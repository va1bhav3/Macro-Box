import Foundation

/// Well-known locations used by MacroBox.
public enum Paths {
    /// ~/Library/Application Support/MacroBox
    public static var appSupport: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/MacroBox", isDirectory: true)
    }

    /// Folder holding every VM bundle (`<name>.vm`).
    public static var vmsDirectory: URL {
        appSupport.appendingPathComponent("VMs", isDirectory: true)
    }

    /// Folder shared into every VM over VirtioFS. The guest sees it as "My Shared Files".
    public static var sharedFolder: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("MacroBox Shared", isDirectory: true)
    }

    /// Where downloaded restore images are cached.
    public static var ipswCache: URL {
        appSupport.appendingPathComponent("RestoreImages", isDirectory: true)
    }

    public static func bundleURL(named name: String) -> URL {
        vmsDirectory.appendingPathComponent("\(name).vm", isDirectory: true)
    }

    public static func ensureDirectories() throws {
        let fm = FileManager.default
        for dir in [appSupport, vmsDirectory, sharedFolder, ipswCache] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }
}
