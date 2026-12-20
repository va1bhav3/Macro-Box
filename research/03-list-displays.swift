// Lists the online displays and their sizes. Run it in each login session to see
// which session a CGVirtualDisplay really attaches to (docs/RESEARCH.md, section 5).
// Run:   swift 03-list-displays.swift
import CoreGraphics
var ids = [CGDirectDisplayID](repeating: 0, count: 16); var n: UInt32 = 0
CGGetOnlineDisplayList(16, &ids, &n)
for d in ids.prefix(Int(n)) { let m = CGDisplayCopyDisplayMode(d)
 print(d, "\(CGDisplayPixelsWide(d))x\(CGDisplayPixelsHigh(d))", "pixels \(m?.pixelWidth ?? 0)x\(m?.pixelHeight ?? 0)", "vendor \(CGDisplayVendorNumber(d))", CGDisplayIsMain(d) != 0 ? "main" : "", CGDisplayIsBuiltin(d) != 0 ? "builtin":"") }
