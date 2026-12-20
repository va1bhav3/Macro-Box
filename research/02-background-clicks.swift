// Window-targeted background mouse clicks to Roblox (docs/RESEARCH.md, section 4).
// Build: swiftc -O 02-background-clicks.swift -o background-clicks
// Usage: ./background-clicks <variant>   variant = info | A | B | C | P (activation primer + best) | walkS <ms> | walkW <ms>
// Prints cursor position before/after so we can confirm the real cursor never moves.
import Cocoa

let apps = NSWorkspace.shared.runningApplications.filter { $0.bundleIdentifier == "com.roblox.RobloxPlayer" }
guard let app = apps.first else { print("Roblox not running"); exit(1) }
let pid = app.processIdentifier

let ws = (CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]]) ?? []
let wins = ws.filter { ($0[kCGWindowOwnerPID as String] as? Int32) == pid && ($0[kCGWindowLayer as String] as? Int) == 0 }
func area(_ w: [String: Any]) -> CGFloat {
    let b = w[kCGWindowBounds as String] as? [String: CGFloat] ?? [:]; return (b["Width"] ?? 0) * (b["Height"] ?? 0)
}
guard let win = wins.max(by: { area($0) < area($1) }),
      let wid = win[kCGWindowNumber as String] as? Int,
      let b = win[kCGWindowBounds as String] as? [String: CGFloat] else { print("no window"); exit(1) }
let center = CGPoint(x: b["X"]! + b["Width"]! / 2, y: b["Y"]! + b["Height"]! * 0.6)
let local = CGPoint(x: b["Width"]! / 2, y: b["Height"]! * 0.6)

let args = CommandLine.arguments
let variant = args.count > 1 ? args[1] : "info"
let src = CGEventSource(stateID: .privateState)

// Optional private setter for window-local location.
typealias SetWinLoc = @convention(c) (CGEvent, CGPoint) -> Void
var setWinLoc: SetWinLoc? = nil
for lib in ["/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics",
            "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"] {
    if let h = dlopen(lib, RTLD_NOW), let s = dlsym(h, "CGEventSetWindowLocation") {
        setWinLoc = unsafeBitCast(s, to: SetWinLoc.self); break
    }
}

func mouse(_ type: CGEventType, privateFields: Bool) {
    guard let e = CGEvent(mouseEventSource: src, mouseType: type, mouseCursorPosition: center, mouseButton: .left) else { return }
    e.setIntegerValueField(CGEventField(rawValue: 91)!, value: Int64(wid))
    e.setIntegerValueField(CGEventField(rawValue: 92)!, value: Int64(wid))
    e.setIntegerValueField(.mouseEventClickState, value: 1)
    e.setIntegerValueField(.eventTargetUnixProcessID, value: Int64(pid))
    if privateFields {
        e.setIntegerValueField(CGEventField(rawValue: 51)!, value: Int64(wid))
        e.setIntegerValueField(CGEventField(rawValue: 58)!, value: 1)
        setWinLoc?(e, local)
    }
    e.postToPid(pid)
}
func click(_ priv: Bool, holdMs: UInt32 = 40) {
    mouse(.mouseMoved, privateFields: priv); usleep(30_000)
    mouse(.leftMouseDown, privateFields: priv); usleep(holdMs * 1000)
    mouse(.leftMouseUp, privateFields: priv); usleep(350_000)
}
func key(_ k: CGKeyCode, _ ms: UInt32) {
    CGEvent(keyboardEventSource: src, virtualKey: k, keyDown: true)?.postToPid(pid); usleep(ms * 1000)
    CGEvent(keyboardEventSource: src, virtualKey: k, keyDown: false)?.postToPid(pid); usleep(250_000)
}
func primer() {
    if let ev = NSEvent.otherEvent(with: .appKitDefined, location: .zero, modifierFlags: [], timestamp: 0,
                                   windowNumber: wid, context: nil, subtype: 1, data1: 0, data2: 0),
       let cg = ev.cgEvent { cg.postToPid(pid) } else { print("primer: could not build event") }
}

let cursorBefore = CGEvent(source: nil)!.location
let frontBefore = NSWorkspace.shared.frontmostApplication?.localizedName ?? "?"
print("pid \(pid) wid \(wid) bounds \(b) center \(center) setWinLoc=\(setWinLoc != nil)")
switch variant {
case "A": for _ in 0..<10 { click(false) }
case "B": for _ in 0..<10 { click(true) }
case "C": click(args.count > 2 && args[2] == "priv", holdMs: 2000)
case "P": primer(); usleep(200_000); for _ in 0..<10 { click(true) }; click(true, holdMs: 2000)
case "walkS": key(1, UInt32(args[2])!)
case "walkW": key(13, UInt32(args[2])!)
default: break
}
print("cursor \(cursorBefore) -> \(CGEvent(source: nil)!.location); front \(frontBefore) -> \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "?")")
