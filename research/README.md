# research/

The throwaway experiments that led to MacroBox. They are kept for reference and for anyone who wants to reproduce the findings in [docs/RESEARCH.md](../docs/RESEARCH.md). **They are testing tools, not part of the app.**

| File | What it tests | Result on macOS 15.8 / M1 Pro |
|---|---|---|
| `01-background-keys.swift` | Sends keys to Roblox with `CGEvent.postToPid` while another app is in front, then captures the Roblox window in the background | Keys work, capture works |
| `02-background-clicks.swift` | Four variants of background mouse clicks (window-tagged fields, private fields 51/58, `CGEventSetWindowLocation`, activation primer) | Roblox ignores all of them |
| `03-list-displays.swift` | Lists online displays, used to find where a `CGVirtualDisplay` really attaches | Shows the virtual display lands in the **console** session |
| `04-watch-second-session.sh` | Logs CPU/memory of Roblox + macro running in a second user session every 10 s | Showed the relaunch loop in Fast User Switching |
| `05-localhost-vnc-relay.py` | Forwards 127.0.0.1:5901 → 5900 so Screen Sharing can open a second session on the same Mac | Works, but the session has no usable non-Retina display |
| `06-gpu-basevertex-probe.m` | Draws one triangle with `drawIndexedPrimitives(baseVertex:)` and checks the pixels. Run it inside the VM | macOS 15.8.4 VM: correct up to 65535, wrong from 65536. Host: correct |
| `07-gpu-empty-chunk-stress.m` | Hammers command-buffer segment splitting (many render encoders, varied inline data), the driver code path behind the VM's Roblox crashes | Prints how many encoders it got through |

Run a Swift script with `swift <file>` (01 and 03) or compile it first with `swiftc -O <file> -o tool` (02). Build 06 and 07 with the `clang` line at the top of each file. The calling app needs **Accessibility** and **Screen Recording** permission. Use an alt account: these scripts move your character.
