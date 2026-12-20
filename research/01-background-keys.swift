// Can Roblox be controlled and captured while it is NOT the front window?
// (docs/RESEARCH.md, sections 2 and 3)
//
// Run:   swift 01-background-keys.swift
// Needs: Xcode command line tools (xcode-select --install),
//        Terminal allowed under System Settings > Privacy & Security > Accessibility
//        and > Screen & System Audio Recording.
//
// What it does:
//   1. Finds the running Roblox app.
//   2. Gives you 5 seconds to click into another app (Notes, Safari, anything).
//   3. Sends keys ONLY to Roblox (not to your front app): hold W 2s, jump, rotate camera.
//   4. Takes a screenshot of the Roblox window even though it is behind other windows.
//
// Watch Roblox (keep part of it visible) and note: did the character move/jump/turn?
// Also check that nothing got typed into the app you were using.

import Cocoa

let robloxApps = NSWorkspace.shared.runningApplications.filter {
    ($0.bundleIdentifier ?? "").lowercased().contains("roblox") || ($0.localizedName ?? "") == "Roblox"
}
guard let app = robloxApps.first(where: { $0.bundleIdentifier == "com.roblox.RobloxPlayer" }) ?? robloxApps.first else {
    print("Roblox is not running. Open Bee Swarm Simulator first, then run this again.")
    exit(1)
}
let pid = app.processIdentifier
print("Found \(app.localizedName ?? "Roblox") (bundle \(app.bundleIdentifier ?? "?"), pid \(pid)).")
print("Click into ANOTHER app now. Sending input to Roblox in 5 seconds...")
sleep(5)
print("Is Roblox the front app right now? \(app.isActive ? "YES (test is not valid, click another app)" : "no (good)")")

if !AXIsProcessTrusted() {
    print("WARNING: Terminal is not allowed under Accessibility. Key events will probably be ignored.")
}

let source = CGEventSource(stateID: .privateState)
func send(_ code: CGKeyCode, holdMs: UInt32) {
    CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true)?.postToPid(pid)
    usleep(holdMs * 1000)
    CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false)?.postToPid(pid)
    usleep(300_000)
}

print("Holding W for 2 seconds...");      send(13, holdMs: 2000)   // W
print("Jumping (Space)...");              send(49, holdMs: 100)    // Space
print("Rotating camera (period) x4...");  for _ in 0..<4 { send(47, holdMs: 80) } // .
print("Holding S for 2 seconds...");      send(1, holdMs: 2000)    // S

// Screenshot of the Roblox window while it is in the background.
let windows = (CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]]) ?? []
let robloxWindows = windows.filter {
    ($0[kCGWindowOwnerPID as String] as? Int32) == pid && (($0[kCGWindowLayer as String] as? Int) ?? 1) == 0
}
if let win = robloxWindows.max(by: {
    let a = $0[kCGWindowBounds as String] as? [String: CGFloat] ?? [:]
    let b = $1[kCGWindowBounds as String] as? [String: CGFloat] ?? [:]
    return (a["Width"] ?? 0) * (a["Height"] ?? 0) < (b["Width"] ?? 0) * (b["Height"] ?? 0)
}), let id = win[kCGWindowNumber as String] as? Int {
    let out = FileManager.default.currentDirectoryPath + "/roblox-capture.png"
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    p.arguments = ["-x", "-o", "-l", String(id), out]
    try? p.run(); p.waitUntilExit()
    print(FileManager.default.fileExists(atPath: out)
          ? "Saved background screenshot to \(out). Open it: is it the game, or black/blank?"
          : "Screenshot failed (check Screen Recording permission for Terminal).")
} else {
    print("Could not find a Roblox window to capture.")
}
print("Done. Report: did the character move, jump, turn, and walk back? Did anything type into your other app?")
