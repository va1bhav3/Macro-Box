import Foundation

/// Well-known locations used by MacroBox.
public enum Paths {
    /// ~/Library/Application Support/MacroBox, or `$MACROBOX_HOME` when that is set.
    public static var appSupport: URL {
        if let root = overrideRoot { return root }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/MacroBox", isDirectory: true)
    }

    /// Moves all of MacroBox's files under one folder for the current task only.
    /// The unit tests use it (`Paths.$rootOverride.withValue(tmp) { ... }`) so they can
    /// run in parallel without touching your real VMs.
    @TaskLocal public static var rootOverride: URL?

    /// `rootOverride`, else `$MACROBOX_HOME` if set: either moves all of MacroBox's files
    /// (VMs, shared folder, downloads) under one folder.
    static var overrideRoot: URL? {
        if let root = rootOverride { return root }
        guard let raw = getenv("MACROBOX_HOME") else { return nil }
        let path = String(cString: raw)
        return path.isEmpty ? nil : URL(fileURLWithPath: path, isDirectory: true)
    }

    /// Folder holding every VM bundle (`<name>.vm`).
    public static var vmsDirectory: URL {
        appSupport.appendingPathComponent("VMs", isDirectory: true)
    }

    /// Folder shared into every VM over VirtioFS. The guest sees it as "My Shared Files".
    public static var sharedFolder: URL {
        if let root = overrideRoot { return root.appendingPathComponent("Shared", isDirectory: true) }
        return FileManager.default.homeDirectoryForCurrentUser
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
