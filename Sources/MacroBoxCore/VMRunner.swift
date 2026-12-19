import Foundation
import Combine
import Virtualization

/// Runs one VM and publishes its state. All calls happen on the main actor,
/// which is also the queue Virtualization.framework uses for VZVirtualMachine.
@MainActor
public final class VMRunner: NSObject, ObservableObject, VZVirtualMachineDelegate {
    public enum State: Equatable, Sendable {
        case stopped, starting, running, paused, stopping
        case error(String)

        public var label: String {
            switch self {
            case .stopped: return "Stopped"
            case .starting: return "Starting…"
            case .running: return "Running"
            case .paused: return "Paused"
            case .stopping: return "Stopping…"
            case .error(let m): return "Error: \(m)"
            }
        }
    }

    @Published public private(set) var state: State = .stopped
    @Published public var keepAwake = true { didSet { updateSleepAssertion() } }

    public let bundle: VMBundle
    public private(set) var config: VMConfig
    /// The live VM. Attach it to a VZVirtualMachineView to see the screen.
    public private(set) var virtualMachine: VZVirtualMachine?

    private var stateObservation: NSKeyValueObservation?
    private let sleep = SleepAssertion()

    public init(bundle: VMBundle) throws {
        self.bundle = bundle
        self.config = try bundle.loadConfig()
        super.init()
    }

    /// - Parameter recovery: boot into macOS Recovery inside the VM (e.g. to run `csrutil`).
    public func start(recovery: Bool = false) async throws {
        guard state == .stopped || isError else { return }
        guard bundle.isInstalled else {
            throw MacroBoxError.vmFailed("macOS is not installed in this VM yet.")
        }
        config = try bundle.loadConfig()
        if config.macAddress == nil {
            // Pin a MAC so the guest's IP (and SSH host entry) stays the same across restarts.
            config.macAddress = VZMACAddress.randomLocallyAdministered().string
            try bundle.save(config)
        }
        state = .starting
        do {
            let cfg = try VMFactory.makeConfiguration(for: bundle, config: config)
            let vm = VZVirtualMachine(configuration: cfg)
            vm.delegate = self
            virtualMachine = vm
            stateObservation = vm.observe(\.state, options: [.new]) { [weak self] vm, _ in
                let s = vm.state
                Task { @MainActor in self?.apply(s) }
            }
            if recovery {
                let opts = VZMacOSVirtualMachineStartOptions()
                opts.startUpFromMacOSRecovery = true
                try await vm.start(options: opts)
            } else {
                try await vm.start()
            }
            apply(vm.state)
        } catch {
            state = .error(error.localizedDescription)
            teardown()
            throw error
        }
    }

    /// Asks macOS inside the VM to shut down (like pressing the power button),
    /// then forces it off if it hasn't stopped after `timeout` seconds.
    public func stop(timeout: TimeInterval = 30) async {
        guard let vm = virtualMachine else { return }
        state = .stopping
        if vm.canRequestStop { try? vm.requestStop() }
        let deadline = Date().addingTimeInterval(timeout)
        while vm.state != .stopped && vm.state != .error && Date() < deadline {
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        if vm.state != .stopped && vm.canStop {
            try? await vm.stop()
        }
        apply(.stopped)
    }

    public func pause() async throws {
        guard let vm = virtualMachine, vm.canPause else { return }
        try await vm.pause()
    }

    public func resume() async throws {
        guard let vm = virtualMachine, vm.canResume else { return }
        try await vm.resume()
    }

    // MARK: VZVirtualMachineDelegate

    nonisolated public func guestDidStop(_ virtualMachine: VZVirtualMachine) {
        Task { @MainActor in self.apply(.stopped) }
    }

    nonisolated public func virtualMachine(_ virtualMachine: VZVirtualMachine, didStopWithError error: Error) {
        let msg = error.localizedDescription
        Task { @MainActor in
            self.state = .error(msg)
            self.teardown()
        }
    }

    // MARK: private

    private var isError: Bool { if case .error = state { return true } else { return false } }

    private func apply(_ s: VZVirtualMachine.State) {
        switch s {
        case .stopped: state = .stopped; teardown()
        case .running: state = .running
        case .paused: state = .paused
        case .starting, .resuming, .restoring: state = .starting
        case .stopping, .pausing, .saving: if state != .stopping { state = .stopping }
        case .error: state = .error("The virtual machine stopped unexpectedly."); teardown()
        @unknown default: break
        }
        updateSleepAssertion()
    }

    private func teardown() {
        stateObservation = nil
        virtualMachine = nil
        updateSleepAssertion()
    }

    private func updateSleepAssertion() {
        let active = virtualMachine != nil && (state == .running || state == .starting)
        if keepAwake && active { sleep.hold() } else { sleep.release() }
    }
}
