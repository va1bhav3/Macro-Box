# Architecture

MacroBox is a small Swift package with no third-party dependencies. It is a thin, opinionated layer over Apple's **Virtualization.framework**.

```
Sources/
  MacroBoxCore/          library used by both front ends
    Paths.swift          ~/Library/Application Support/MacroBox, ~/MacroBox Shared
    VMConfig.swift       user settings (Codable → config.json) + validation + errors
    VMBundle.swift       on-disk layout of one VM
    VMFactory.swift      VMConfig + bundle → VZVirtualMachineConfiguration
    VMInstaller.swift    restore-image checks, download, VZMacOSInstaller
    VMRunner.swift       start / requestStop / stop, state as @Published
    SleepAssertion.swift IOPMAssertion so the Mac doesn't idle-sleep mid-run
    UTMImporter.swift    adopt an existing UTM (Apple backend) VM by cloning it
  macrobox/              CLI
  MacroBoxApp/           SwiftUI MenuBarExtra app + VZVirtualMachineView window
scripts/build-app.sh     builds, bundles and ad-hoc signs with the entitlement
```

## The VM bundle

```
~/Library/Application Support/MacroBox/VMs/<name>.vm/
  config.json         VMConfig
  Disk.img            sparse raw image (64 GB logical, ~20–30 GB used)
  AuxiliaryStorage    created by VZMacAuxiliaryStorage at install time
  HardwareModel       VZMacHardwareModel.dataRepresentation
  MachineIdentifier   VZMacMachineIdentifier.dataRepresentation
  .installed          marker written after a successful install
```

`HardwareModel`, `MachineIdentifier` and `AuxiliaryStorage` together are the virtual Mac's identity. If they change, the guest won't boot. That is why the UTM importer copies all three.

## Device configuration (VMFactory)

| Device | Choice | Reason |
|---|---|---|
| Graphics | `VZMacGraphicsDeviceConfiguration`, one display 1920×1080 @ 80 ppi | Low ppi makes macOS treat it as non-Retina. Macro tools that read pixels need that. |
| Keyboard / pointer | `VZMacKeyboardConfiguration` (14+) or USB keyboard; Mac trackpad + USB screen-coordinate pointer | The guest has its own HID devices. That is the whole point. |
| Network | Virtio + NAT | Guest reaches the internet; host is reachable at 192.168.64.1 |
| Storage | Virtio block on `Disk.img` | |
| Sound | Virtio, output stream only | No microphone, so no mic prompt in the guest |
| Sharing | VirtioFS with `macOSGuestAutomountTag` | `~/MacroBox Shared` mounts automatically as "My Shared Files" |
| Misc | entropy, memory balloon | |

## Install flow

1. `VZMacOSRestoreImage.load(from:)` (local .ipsw) or `fetchLatestSupported` + download.
2. Refuse images newer than the host, with a clear message instead of a cryptic installer error. For Apple's newest image this check runs before the download, since Apple may offer a newer macOS than the host runs. Once installed, a VM can be updated past its host with Software Update inside it (tested: a macOS 27.3 guest on a 15.8.5 host).
3. `mostFeaturefulSupportedConfiguration` gives the hardware model and minimum CPU/RAM.
4. Write identity files, create the aux storage and sparse disk, then run `VZMacOSInstaller` with KVO on `progress.fractionCompleted`.
5. On failure the half-made bundle is deleted.

## Run flow

`VMRunner` is `@MainActor` (Virtualization requires the VM's queue; main is the simplest). It KVO-observes `VZVirtualMachine.state` and also acts as the delegate for `guestDidStop` and `didStopWithError`. Stopping first calls `requestStop()` (a clean guest shutdown, like the power button), then `stop()` after a timeout.

While running, an `IOPMAssertion` (`PreventUserIdleSystemSleep`) keeps the Mac awake. The display can still sleep, and the VM keeps rendering to its own virtual display regardless.

## Why the window is optional

`VZVirtualMachineView` is only a viewer. The guest renders to its virtual display whether or not a view is attached. So the menu bar app can hide the window and the macro keeps running. The CLI has `--headless` for the same reason.

## Signing

Virtualization requires the `com.apple.security.virtualization` entitlement. Ad-hoc signing (`codesign --sign -`) is enough to run it. Release downloads are ad-hoc signed too, so macOS asks each user to approve the first launch (System Settings › Privacy & Security › Open Anyway). A Developer ID signature and notarization would remove that step.

## Gotchas

**Black VM window (fixed before 0.1.0).** The first CLI version started the VM from a Swift `Task` on the main actor and then called `NSApplication.run()` *inside* that task. The guest booted (it answered pings), but the window stayed black and Ctrl-C/`macrobox stop` did nothing. The main dispatch queue is serial: while one block (our task) is running on it, a nested run loop can't drain it. Virtualization.framework delivers display updates and VM callbacks on the main queue, so nothing arrived. Fix: start `NSApplication.run()` at top level first, then do all VM work from main-actor tasks scheduled onto the running app. Rule: never block or nest a run loop inside main-actor work in a VZ app.

**Imported VMs are copies.** `import-utm` makes an APFS clone. From then on the MacroBox copy and the UTM original change independently (separate disks, separate game installs and settings). Use one or the other, and delete the one you don't use to get the disk space back.
