import SwiftUI
import AppKit
import UniformTypeIdentifiers
import MacroBoxCore

@main
struct MacroBoxApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: model)
        } label: {
            // Icon plus a name, so MacroBox is easy to spot among other menu bar icons.
            Image(systemName: model.isRunning ? "shippingbox.fill" : "shippingbox")
            Text(model.menuBarTitle)
        }

        Window("Create a MacroBox VM", id: "create") {
            CreateVMView(model: model)
                .frame(width: 460)
                .fixedSize()
        }
        .windowResizability(.contentSize)
    }
}

struct MenuContent: View {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let bundle = model.selectedBundle, let cfg = try? bundle.loadConfig() {
            Text("\(cfg.name): \(model.state.label)")
            Divider()
            if model.isRunning {
                Button("Show / Hide Window") { model.toggleWindow() }
                    .keyboardShortcut("w")
                Button("Stop VM") { model.stop() }
                    .keyboardShortcut("s")
            } else {
                Button("Start VM") { model.start() }
                    .keyboardShortcut("r")
            }
            if model.bundles.count > 1 {
                Menu("Choose VM") {
                    ForEach(model.bundles, id: \.url) { b in
                        let n = (try? b.loadConfig().name) ?? b.url.lastPathComponent
                        Button(n) { model.selectedName = n }
                            .disabled(model.isRunning)
                    }
                }
            }
        } else {
            Text("No virtual Mac yet")
        }
        Divider()
        Toggle("Keep Mac Awake While Running", isOn: $model.keepAwake)
        Button("Open Shared Folder") { model.openSharedFolder() }
        Button("Create New VM…") {
            openWindow(id: "create")
            NSApp.activate(ignoringOtherApps: true)
        }
        .disabled(model.isRunning || model.isCreating)
        if let err = model.lastError {
            Divider()
            Text("⚠︎ \(err)").lineLimit(3)
        }
        Divider()
        Button("Quit MacroBox") {
            if model.isRunning {
                model.stop()
                DispatchQueue.main.asyncAfter(deadline: .now() + 35) { NSApp.terminate(nil) }
            } else {
                NSApp.terminate(nil)
            }
        }
        .keyboardShortcut("q")
    }
}

struct CreateVMView: View {
    @ObservedObject var model: AppModel
    @State private var name = "MacroVM"
    @State private var ipsw: URL?
    @State private var cpus = VMConfig.defaultCPUCount
    @State private var memoryGB = Int(VMConfig.defaultMemoryMB / 1024)
    @State private var diskGB = 64

    private let hostCPUs = ProcessInfo.processInfo.processorCount
    private let hostGB = Int(ProcessInfo.processInfo.physicalMemory / 1024 / 1024 / 1024)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Create a hidden Mac for your macro").font(.title2.bold())
            Text("MacroBox installs a fresh copy of macOS into a virtual machine. Your macro runs in there with its own mouse and keyboard, so you can keep using your Mac.")
                .font(.callout).foregroundStyle(.secondary)

            Form {
                TextField("Name", text: $name)
                HStack {
                    Text("macOS image")
                    Spacer()
                    Text(ipsw?.lastPathComponent ?? "Download newest from Apple")
                        .lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                    Button("Choose .ipsw…") { pickIPSW() }
                }
                Stepper("CPUs: \(cpus)", value: $cpus, in: 2...max(2, hostCPUs - 1))
                Stepper("Memory: \(memoryGB) GB", value: $memoryGB, in: 4...max(4, hostGB * 3 / 4))
                Stepper("Disk: \(diskGB) GB", value: $diskGB, in: 40...512, step: 8)
                Text("Screen: 1920×1080, non-Retina").foregroundStyle(.secondary)
            }

            if model.isCreating || !model.createStatus.isEmpty {
                VStack(alignment: .leading) {
                    Text(model.createStatus).font(.callout)
                    ProgressView(value: model.createProgress)
                }
            }
            if let err = model.lastError {
                Text(err).foregroundStyle(.red).font(.callout)
            }

            HStack {
                Spacer()
                Button("Create") {
                    model.createVM(name: name, ipsw: ipsw, cpus: cpus,
                                   memoryMB: UInt64(memoryGB) * 1024, diskGB: UInt64(diskGB))
                }
                .keyboardShortcut(.defaultAction)
                .disabled(model.isCreating || name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
    }

    private func pickIPSW() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "ipsw") ?? .data]
        panel.canChooseDirectories = false
        if panel.runModal() == .OK { ipsw = panel.url }
    }
}
