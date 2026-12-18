# Research: why a game macro can't share your Mac, and what finally worked

**Goal:** run a Roblox macro (Bee Swarm Simulator + Revolution Macro) all day on a MacBook *while the owner keeps using the same Mac*. The macro must never move the real cursor, type into other apps, or need the game window in front.

**Test machine:** MacBook Pro M1 Pro, 16 GB, macOS Sequoia 15.8. Roblox 0.751, Revolution Macro 0.9d-hotfix3. All tests used an alt account.

The short version: macOS gives every login session exactly **one** pointer and keyboard focus, and Roblox only accepts mouse input from that pointer. Every trick that stays inside your login session eventually has to borrow it. A virtual machine has its own pointer, its own display and its own focus, so nothing is shared.

---

## 1. How the macro works (static analysis, no code run)

`Revolution Macro.app` is a Go program (go1.26) with a Wails/WKWebView UI. Its imported symbols (`nm -u`) show how it drives the game:

- **Input:** `CGEventPost` (global), `CGEventPostToPid`, `CGEventCreateKeyboardEvent/MouseEvent`, `CGWarpMouseCursorPosition`, `CGDisplayMoveCursorToPoint`, plus internal `ActivateWindow` and `WarpCursor` functions. So for clicks it brings Roblox forward and moves the real cursor.
- **Capture:** ScreenCaptureKit (`SCStream`) or legacy `CGWindowListCreateImage`.
- **Virtual monitor:** a bundled helper (`VDPreview`) that uses the private `CGVirtualDisplay` API to create a 1920×1080 non-Retina screen and moves Roblox onto it. The macro **refuses to run on a Retina display** without it ("Non-Retina Display Required").

Settings (`settings.yaml`) only cover gameplay. There is no "background input" option.

## 2. Background keyboard input: works

`research/01-background-keys.swift` posts key events only to Roblox's PID with `CGEvent.postToPid` while another app is frontmost.

| Check | Result |
|---|---|
| Camera rotate (`.` ×6) | View turned. Before/after window captures differ. |
| Hold W 2.5 s + Space | Character walked off the field and jumped |
| Front app during test | Unchanged |
| Real cursor | Unchanged |
| Requirement | The *responsible* process needs Accessibility. With Terminal-style launchers that is the helper binary, not the parent app. Until it was granted, events were silently dropped. |

## 3. Background window capture: works

`screencapture -l <windowID>` and `CGWindowListCreateImage` return the live game frame while Roblox is behind other windows (needs Screen Recording).

## 4. Background mouse clicks: do not work

`research/02-background-clicks.swift`, character standing in a field holding a collector. Success = tool swings / pollen increases.

| # | Method | Swing | Pollen |
|---|---|---|---|
| 1 | `postToPid` mouse down/up at window centre, no extra fields | no | 12/200 → 12/200 |
| 2 | + `mouseMoved` first, field 91/92 (window under pointer) = window number, clickState 1, target PID | no | unchanged |
| 3 | + private fields 51 (window number) and 58 (=1), `CGEventSetWindowLocation` window-local point | no | unchanged |
| 4 | Variant 3 held for 2 s (Bee Swarm swings continuously while held) | no | unchanged |
| 5 | "applicationActivated" AppKit event first, then variant 3 | no | unchanged |

Cursor position and front app were identical before and after every run. **Conclusion:** Roblox on macOS only acts on mouse buttons when it is the active app receiving real HID input. A key-to-click remap (Hammerspoon, Karabiner) doesn't help: it still produces a click at the one real pointer.

## 5. Second login session through Screen Sharing: blocked by the display

Plan: create a second macOS user, open a *virtual* session for it via Screen Sharing ("Log in as yourself"), run the macro there with its own pointer.

- Apple's Screen Sharing refuses to connect to the same Mac's port 5900 on localhost; a localhost-only relay (`research/05-localhost-vnc-relay.py`, 127.0.0.1:5901 → 5900) fixed that.
- The virtual session **mirrors the built-in Retina panel** (1728×1117, the only option in System Settings › Displays), so the macro shows "Non-Retina Display Required".
- Turning on the macro's own virtual monitor didn't help either. Unified logs showed:

```
VDPreview  [VDManager] Created display with ID: 51 at resolution 1920x1080 (hiDPI: 0)
VDPreview  [PreviewWindow] Display 51 reads 0x0; waiting for its real size
VDPreview  [PreviewWindow] Display 51 still has no size after 40 polls
```

and `research/03-list-displays.swift`, run in the *owner's* session, listed the new 1920×1080 display there. **A `CGVirtualDisplay` attaches to the console (physical-screen) session, not to the session that created it.** DeskPad uses the same API, so it can't help.

## 6. Fast User Switching: partial

Switching the physical console to the macro user lets the virtual monitor work. After switching back:

- 12:45–12:48: Roblox kept rendering (60–100% CPU), the macro kept working, the owner's cursor was never touched. ✅
- From 12:48: the macro hit a game-side failure (new account, "claim hive" detection), restarted Roblox, and every relaunch **in the background session** died within seconds at ~150 MB ("could not find a display"). The background session has no display to give a new Roblox window.

So FUS works only as long as nothing ever needs to (re)open a window, which a long-running macro always eventually does.

## 7. Virtual machine: works ✅

Apple's Virtualization.framework (here via UTM; MacroBox now does it natively):

| Setting | Value | Why |
|---|---|---|
| Guest | macOS 15.6.1 (`UniversalMac_15.6.1_24G90_Restore.ipsw` from updates.cdn-apple.com) | The only image Apple currently signs (27.3) is newer than the 15.8 host; a VM can't run a newer macOS than its host. Older images install fine. |
| CPU / RAM / disk | 4 / 6 GB / 64 GB sparse | |
| Display | 1920×1080 @ 80 ppi | Low ppi = non-Retina, which the macro requires |

Results:

- Roblox installs and **runs in the VM**; no anti-VM block. Bee Swarm loads.
- Rendering has visible glitches (character model, some textures) from Apple's paravirtualized GPU, even at the lowest quality. HUD, fields and hives (what the macro reads) look right.
- Revolution Macro runs inside the VM, gathers, and keeps going while the owner uses the Mac normally. Cursor and keyboard never taken.
- **Occasional Roblox crashes.** The crash report shows `SIGABRT` from an assertion inside `AppleParavirtGPUMetalIOGPUFamily`, the guest's virtual-GPU Metal driver, called from Roblox's render loop on the main thread. It isn't memory pressure or the host being overloaded. It's a bug or missing feature in Apple's paravirtual GPU that Roblox's Metal renderer hits now and then (guest 15.6.1 on a 15.8 host). Mitigations: a macro that relaunches the game; keeping the guest's macOS updated within its major version, since the guest half of the driver ships with the guest OS; and, untested, newer host and guest macOS versions. Roblox's own frame-rate setting can't go below 60, so a lower frame cap isn't an easy lever.
- Host cost: the VM process used ~1.5 CPU cores and 6.2 GB; system memory stayed at ~40% free.

## What I learned

1. **Input on macOS is per session, not per app.** You can aim keyboard events at a process, but the pointer and click routing belong to the WindowServer session, and games read them from there.
2. **TCC follows the "responsible" process.** Granting Accessibility to the app you see isn't enough if a helper binary actually posts the events.
3. **Virtual displays are global hardware to WindowServer.** They show up in whichever session owns the physical console, which is why per-user virtual monitors fail in background sessions.
4. **The clean fix is isolation, not trickery.** A VM gives the macro a whole computer: its own pointer, focus and display. The cost is GPU fidelity and ~6 GB of RAM.
