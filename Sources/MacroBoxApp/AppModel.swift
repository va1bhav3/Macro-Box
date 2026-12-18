import Foundation
import AppKit
import Combine
import MacroBoxCore

/// App-wide state: which VM is selected, its runner, and the create-VM flow.
@MainActor
final class AppModel: ObservableObject {
    @Published var bundles: [VMBundle] = []
    @Published var selectedName: String?
    @Published var runner: VMRunner?
    @Published var state: VMRunner.State = .stopped
    @Published var lastError: String?
    @Published var keepAwake = true { didSet { runner?.keepAwake = keepAwake } }

    // Create flow
    @Published var createStatus: String = ""
    @Published var createProgress: Double = 0
    @Published var isCreating = false

    private var stateSub: AnyCancellable?
    let windowController = VMWindowController()

    init() {
        try? Paths.ensureDirectories()
        refresh()
    }

    var selectedBundle: VMBundle? {
        guard let n = selectedName else { return bundles.first }
        return bundles.first { (try? $0.loadConfig().name) == n } ?? bundles.first
    }

    var hasVM: Bool { !bundles.isEmpty }

    /// Shown next to the menu bar icon: the VM's name while it runs, "MacroBox" otherwise.
    var menuBarTitle: String { isRunning ? (selectedName ?? "MacroBox") : "MacroBox" }
    var isRunning: Bool { state == .running || state == .starting || state == .paused }

    func refresh() {
        bundles = VMBundle.all().filter(\.isInstalled)
        if selectedName == nil { selectedName = bundles.first.flatMap { try? $0.loadConfig().name } }
    }

    func start() {
        guard let bundle = selectedBundle else { return }
        lastError = nil
        Task {
            do {
                let r = try VMRunner(bundle: bundle)
                r.keepAwake = keepAwake
                runner = r
                stateSub = r.$state.receive(on: RunLoop.main).sink { [weak self] s in
                    self?.state = s
                    if case .error(let m) = s { self?.lastError = m }
                    if s == .stopped { self?.windowController.close() }
                }
                try await r.start()
            } catch {
                lastError = error.localizedDescription
            }
        }
    }

    func stop() {
        guard let r = runner else { return }
        Task { await r.stop() }
    }

    func toggleWindow() {
        guard let r = runner, r.virtualMachine != nil else { return }
        windowController.toggle(runner: r)
    }

    func openSharedFolder() {
        try? FileManager.default.createDirectory(at: Paths.sharedFolder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(Paths.sharedFolder)
    }

    // MARK: create

    func createVM(name: String, ipsw: URL?, cpus: Int, memoryMB: UInt64, diskGB: UInt64) {
        isCreating = true
        createProgress = 0
        createStatus = "Starting…"
        lastError = nil
        Task {
            do {
                var image = ipsw
                if image == nil {
                    createStatus = "Downloading macOS from Apple…"
                    image = try await VMInstaller.downloadLatestSupported { f in
                        Task { @MainActor in self.createProgress = f }
                    }
                }
                let config = VMConfig(name: name, cpuCount: cpus, memoryMB: memoryMB, diskGB: diskGB)
                let installer = VMInstaller()
                _ = try await installer.install(config: config, ipsw: image!) { phase in
                    switch phase {
                    case .preparing: self.createStatus = "Checking restore image…"; self.createProgress = 0
                    case .downloading(let f): self.createProgress = f
                    case .installing(let f): self.createStatus = "Installing macOS…"; self.createProgress = f
                    case .done: self.createStatus = "Done! Start the VM and finish macOS setup."; self.createProgress = 1
                    }
                }
                selectedName = name
                refresh()
            } catch {
                lastError = error.localizedDescription
                createStatus = "Failed"
            }
            isCreating = false
        }
    }
}
