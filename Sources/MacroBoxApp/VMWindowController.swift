import AppKit
import Virtualization
import MacroBoxCore

/// The optional window that shows the VM's screen. Hiding it does NOT stop the VM:
/// the virtual Mac keeps running (and the macro keeps playing) with no window at all.
@MainActor
final class VMWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?

    var isVisible: Bool { window?.isVisible ?? false }

    func toggle(runner: VMRunner) {
        if isVisible { hide() } else { show(runner: runner) }
    }

    func show(runner: VMRunner) {
        guard let vm = runner.virtualMachine else { return }
        if window == nil {
            let view = VZVirtualMachineView()
            view.virtualMachine = vm
            view.capturesSystemKeys = true
            if #available(macOS 14.0, *) { view.automaticallyReconfiguresDisplay = false }
            let d = runner.config.display
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: d.width / 2, height: d.height / 2),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable],
                             backing: .buffered, defer: false)
            w.title = "MacroBox: \(runner.config.name)"
            w.contentView = view
            w.contentAspectRatio = NSSize(width: d.width, height: d.height)
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            window = w
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func hide() { window?.orderOut(nil) }

    func close() {
        window?.orderOut(nil)
        window = nil
    }

    /// Closing the window only hides it; the VM keeps running in the background.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }
}
