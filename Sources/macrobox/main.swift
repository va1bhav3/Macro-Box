import Foundation
import AppKit
import Virtualization
import MacroBoxCore

// macrobox: command-line front end for MacroBox.
// Kept dependency-free on purpose: arguments are parsed by hand.

let usage = """
MacroBox: run a game macro inside its own hidden virtual Mac.

USAGE
  macrobox create [--name N] [--ipsw PATH] [--cpus N] [--memory MB] [--disk GB]
  macrobox run    [--name N] [--headless] [--recovery]
  macrobox stop   [--name N]
  macrobox info   [--name N]
  macrobox list
  macrobox import-utm <path/to/VM.utm> [--name N]
  macrobox check-ipsw <path.ipsw>

NOTES
  * Without --ipsw, `create` downloads Apple's newest macOS image. If that is newer
    than this Mac's macOS, download an older .ipsw and pass it with --ipsw.
  * The VM's screen is 1920x1080 and non-Retina by default (needed by many macro tools).
  * ~/MacroBox Shared appears inside the VM as "My Shared Files".
  * `run --recovery` boots the VM into macOS Recovery (Terminal is under Utilities).
  * Default name: "MacroVM".
"""

struct Args {
    var command: String?
    var positional: [String] = []
    var options: [String: String] = [:]
    var flags: Set<String> = []

    init(_ argv: [String]) {
        var it = argv.dropFirst().makeIterator()
        let valueOptions: Set<String> = ["--name", "--ipsw", "--cpus", "--memory", "--disk"]
        while let a = it.next() {
            if valueOptions.contains(a) {
                options[a] = it.next() ?? ""
            } else if a.hasPrefix("--") {
                flags.insert(a)
            } else if command == nil {
                command = a
            } else {
                positional.append(a)
            }
        }
    }

    var name: String { options["--name"] ?? "MacroVM" }

    func int(_ key: String) throws -> Int? {
        guard let v = options[key] else { return nil }
        guard let n = Int(v) else { throw MacroBoxError.invalidConfig("\(key) expects a number, got \"\(v)\"") }
        return n
    }
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}

func bar(_ f: Double) -> String {
    let n = Int((f * 30).rounded())
    return "[" + String(repeating: "#", count: n) + String(repeating: "-", count: 30 - n) + "] " + String(format: "%3.0f%%", f * 100)
}

func formatBytes(_ b: UInt64) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(b), countStyle: .file)
}

@MainActor
func create(_ args: Args) async throws {
    var config = VMConfig(name: args.name)
    if let c = try args.int("--cpus") { config.cpuCount = c }
    if let m = try args.int("--memory") { config.memoryMB = UInt64(m) }
    if let d = try args.int("--disk") { config.diskGB = UInt64(d) }
    try config.validate()

    let ipsw: URL
    if let p = args.options["--ipsw"] {
        ipsw = URL(fileURLWithPath: (p as NSString).expandingTildeInPath)
    } else {
        print("Asking Apple for its newest macOS image…")
        ipsw = try await VMInstaller.downloadLatestSupported { f in
            print("\rDownloading  \(bar(f))", terminator: ""); fflush(stdout)
        }
        print("")
    }

    print("Creating \"\(config.name)\": \(config.cpuCount) CPUs, \(config.memoryMB) MB, \(config.diskGB) GB disk, \(config.display.width)x\(config.display.height) @ \(config.display.pixelsPerInch) ppi")
    let installer = VMInstaller()
    let bundle = try await installer.install(config: config, ipsw: ipsw) { phase in
        switch phase {
        case .preparing: print("Checking restore image…")
        case .downloading(let f): print("\rDownloading  \(bar(f))", terminator: "")
        case .installing(let f): print("\rInstalling   \(bar(f))", terminator: ""); fflush(stdout)
        case .done: print("\nmacOS installed.")
        }
    }
    print("VM saved at \(bundle.url.path)")
    print("Next: `macrobox run --name \"\(config.name)\"`, then finish macOS setup inside the window.")
}

@MainActor
func run(_ args: Args) async throws {
    let bundle = VMBundle(name: args.name)
    let runner = try VMRunner(bundle: bundle)
    let headless = args.flags.contains("--headless")

    let app = NSApplication.shared

    try await runner.start(recovery: args.flags.contains("--recovery"))
    print("\"\(runner.config.name)\" is running. \(headless ? "Headless: no window. Stop with `macrobox stop` or Ctrl-C." : "Close the window to shut it down.")")

    var window: NSWindow?
    if !headless, let vm = runner.virtualMachine {
        let view = VZVirtualMachineView()
        view.virtualMachine = vm
        view.capturesSystemKeys = true
        if #available(macOS 14.0, *) { view.automaticallyReconfiguresDisplay = false }
        let size = NSSize(width: runner.config.display.width / 2, height: runner.config.display.height / 2)
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable],
                         backing: .buffered, defer: false)
        w.title = "MacroBox: \(runner.config.name)"
        w.contentView = view
        w.contentAspectRatio = NSSize(width: runner.config.display.width, height: runner.config.display.height)
        w.center()
        w.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps: true)
        window = w
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
            Task { @MainActor in await runner.stop() }
        }
    }

    // Stop cleanly on Ctrl-C / `macrobox stop` (SIGTERM).
    let pidFile = bundle.url.appendingPathComponent("run.pid")
    try? "\(getpid())".write(to: pidFile, atomically: true, encoding: .utf8)
    for sig in [SIGINT, SIGTERM] {
        signal(sig, SIG_IGN)
        let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
        src.setEventHandler { Task { @MainActor in print("\nShutting down the VM…"); await runner.stop() } }
        src.resume()
        signalSources.append(src)
    }

    // Exit once the VM has stopped.
    stateWatcher = runner.$state.sink { s in
        if s == .stopped {
            try? FileManager.default.removeItem(at: pidFile)
            print("VM stopped.")
            exit(0)
        }
        if case .error(let m) = s { fail(m) }
    }
    _ = window
    // The NSApplication run loop is already running (started at the bottom of this file).
}

func stop(_ args: Args) throws {
    let bundle = VMBundle(name: args.name)
    let pidFile = bundle.url.appendingPathComponent("run.pid")
    guard let s = try? String(contentsOf: pidFile, encoding: .utf8),
          let pid = pid_t(s.trimmingCharacters(in: .whitespacesAndNewlines)), kill(pid, 0) == 0 else {
        print("\"\(args.name)\" doesn't seem to be running from the command line. (If it runs in the MacroBox app, stop it from the menu bar.)")
        return
    }
    kill(pid, SIGTERM)
    print("Asked \"\(args.name)\" (pid \(pid)) to shut down.")
}

func info(_ args: Args) throws {
    let bundle = VMBundle(name: args.name)
    let c = try bundle.loadConfig()
    print("""
    Name:        \(c.name)
    Location:    \(bundle.url.path)
    Installed:   \(bundle.isInstalled ? "yes" : "no")
    CPUs:        \(c.cpuCount)
    Memory:      \(c.memoryMB) MB
    Disk:        \(c.diskGB) GB (using \(formatBytes(bundle.allocatedSize())) on disk)
    Display:     \(c.display.width)x\(c.display.height) @ \(c.display.pixelsPerInch) ppi (\(c.display.pixelsPerInch < 150 ? "non-Retina" : "Retina"))
    Shared:      \(c.shareFolder ? Paths.sharedFolder.path : "off")
    Origin:      \(c.origin ?? "created by MacroBox")
    """)
    do {
        _ = try VMFactory.makeConfiguration(for: bundle, config: c)
        print("Config:      valid (Virtualization.framework accepted it)")
    } catch {
        print("Config:      INVALID: \(error.localizedDescription)")
    }
}

func list() {
    let all = VMBundle.all()
    if all.isEmpty { print("No VMs yet. Create one with `macrobox create`."); return }
    for b in all {
        let c = try? b.loadConfig()
        print("\(c?.name ?? b.url.lastPathComponent)\t\(b.isInstalled ? "installed" : "not installed")\t\(formatBytes(b.allocatedSize()))")
    }
}

@MainActor
func checkIPSW(_ args: Args) async throws {
    guard let p = args.positional.first else { fail("check-ipsw needs a path to an .ipsw file") }
    let (image, req) = try await VMInstaller.inspect(ipsw: URL(fileURLWithPath: (p as NSString).expandingTildeInPath))
    print("OK: macOS \(image.operatingSystemVersion.short) (\(image.buildVersion)); needs ≥ \(req.minimumSupportedCPUCount) CPUs and ≥ \(req.minimumSupportedMemorySize / 1024 / 1024) MB. Host is macOS \(VMInstaller.hostVersion.short).")
}

nonisolated(unsafe) var signalSources: [DispatchSourceSignal] = []
nonisolated(unsafe) var stateWatcher: Any?

setlinebuf(stdout)
let args = Args(CommandLine.arguments)
Task { @MainActor in
    do {
        switch args.command {
        case "create": try await create(args); exit(0)
        case "run": try await run(args)
        case "stop": try stop(args); exit(0)
        case "info": try info(args); exit(0)
        case "list": list(); exit(0)
        case "import-utm":
            guard let p = args.positional.first else { fail("import-utm needs a path to a .utm bundle") }
            let s = try UTMImporter.importVM(at: URL(fileURLWithPath: (p as NSString).expandingTildeInPath),
                                             as: args.options["--name"])
            print("Imported \"\(s.config.name)\" into \(s.bundle.url.path) (disk cloned from \(s.diskSource.lastPathComponent)). The original UTM VM was not changed.")
            exit(0)
        case "check-ipsw": try await checkIPSW(args); exit(0)
        case nil, "help", "-h", "--help": print(usage); exit(0)
        default: fail("unknown command \"\(args.command!)\"\n\n\(usage)")
        }
    } catch {
        fail(error.localizedDescription)
    }
}
if args.command == "run" {
    // VZVirtualMachineView needs a real, fully launched AppKit app (its screen is a
    // layer hosted from the VM's XPC process). Start NSApplication first and do the
    // rest from the main actor once it is running; otherwise the window stays black.
    let app = NSApplication.shared
    app.setActivationPolicy(args.flags.contains("--headless") ? .prohibited : .regular)
    app.run()
} else {
    RunLoop.main.run()
}
