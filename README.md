# MacroBox

[![CI](https://github.com/va1bhav3/Macro-Box/actions/workflows/ci.yml/badge.svg)](https://github.com/va1bhav3/Macro-Box/actions/workflows/ci.yml)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-black?logo=apple)
![Apple silicon](https://img.shields.io/badge/Apple%20silicon-required-555)
![Swift](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

**Run a game macro in its own hidden Mac, so you can keep using yours.**

Game macros on macOS take over your mouse and keyboard: they bring the game to the front, move your real cursor and click. You can't use your Mac while they run. MacroBox fixes that by giving the macro a whole virtual Mac of its own, built on Apple's Virtualization framework. The macro gets its own screen, pointer and keyboard; you keep yours.

The worked example throughout is **Bee Swarm Simulator** (Roblox) with **Revolution Macro**, but nothing in MacroBox is specific to either.

## Features

- Menu bar app: start and stop the VM, show or hide its window, keep the Mac awake, open the shared folder
- `macrobox` command-line tool: `create`, `run [--headless]`, `stop`, `info`, `list`, `import-utm`, `check-ipsw`
- Installs a clean copy of macOS from Apple's own restore image, with progress
- A fixed **1920×1080 non-Retina** virtual screen (many macro tools refuse Retina)
- `~/MacroBox Shared` shows up inside the VM as **My Shared Files**, for moving apps in
- Imports an existing UTM macOS VM without touching the original
- No third-party dependencies; builds with just the Xcode Command Line Tools

## Requirements

- Mac with **Apple silicon** (M1 or later)
- **macOS 13 Ventura or later**
- **For Roblox and other 3D games: update the VM to the newest macOS** with Software Update inside it. Your own Mac most likely doesn't need updating, because both bugs are in the VM's copy of macOS. In a macOS 15 VM, Apple's virtual GPU driver stretched some 3D models across the screen and crashed Roblox every few minutes; updating the VM to macOS 27.3 fixed both, with the Mac on macOS 15.8.5 ([details](docs/RESEARCH.md#8-the-virtual-gpus-two-bugs-and-the-fix)).
- **16 GB RAM recommended** (the VM uses 6 GB by default), and **~60 GB free disk**

**Verified setup:** 16-inch MacBook Pro (M1 Pro, 16 GB) on macOS 15.8.5 (developer beta), running a macOS 27.3 VM with 6 cores, 8 GB of RAM and a 1920×1080 non-Retina display. Revolution Macro farmed Bee Swarm Simulator in it for 5+ hours overnight with no crashes or graphics bugs.

## Install

### Download (easiest)

1. From the [latest release](https://github.com/va1bhav3/Macro-Box/releases/latest), download the **MacroBox** zip (for example `MacroBox-0.1.0.zip`) and unzip it.
2. Move **MacroBox.app** to Applications and open it.
3. MacroBox isn't notarized (that needs a paid Apple Developer account), so macOS blocks the first launch. Open **System Settings › Privacy & Security**, scroll down and click **Open Anyway**. (Or in Terminal: `xattr -dr com.apple.quarantine /Applications/MacroBox.app`.)
4. Want the command-line tool too? Unzip the **macrobox-cli** zip from the same release, put `macrobox` in `~/.local/bin` and run `xattr -d com.apple.quarantine ~/.local/bin/macrobox`.

### Build from source

```bash
git clone https://github.com/va1bhav3/Macro-Box.git
cd Macro-Box
./scripts/build-app.sh --install
```

That builds and ad-hoc signs `MacroBox.app` into `~/Applications` and the `macrobox` tool into `~/.local/bin`. It needs only the Xcode Command Line Tools (`xcode-select --install`).

## First-time setup

### 1. Create the virtual Mac (20 to 40 minutes, depending on your internet speed)

Open **MacroBox**. It shows up in the menu bar with a box icon. Choose **Create New VM…** › **Create**. MacroBox downloads macOS from Apple (over 15 GB) and installs it.

Or from Terminal:

```bash
macrobox create                       # downloads Apple's newest macOS image
macrobox create --ipsw ~/Downloads/UniversalMac_15.6.1_24G90_Restore.ipsw --cpus 4 --memory 6144
```

> MacroBox only **installs** macOS up to your Mac's version. If Apple's newest image is newer, MacroBox tells you before downloading it. Download an older `.ipsw` (sites like ipsw.me list Apple's download links) and pick it with **Choose .ipsw…** in the Create window, or pass it with `--ipsw` (`macrobox check-ipsw <file>` checks one first). Once the VM is set up, **update it with Software Update inside the VM**. That can take it past your Mac's version, and games need it (see Requirements).

Already have a macOS VM in UTM? `macrobox import-utm ~/Library/Containers/com.utmapp.UTM/Data/Documents/<VM>.utm` clones it. The original isn't modified. After importing, the two copies are independent: use one (and delete the other to free space).

### 2. Inside the virtual Mac

Start the VM (menu bar › **Start VM**, then **Show / Hide Window**) and:

1. Go through macOS Setup Assistant. Choose **Set up as new**, skip the Apple Account, and create a local user.
2. Update macOS in **System Settings › General › Software Update** until it's on the newest version. Roblox and other 3D games need this (see Requirements).
3. Install your game. For Roblox: Safari › roblox.com › sign in › Download and Install.
4. Copy your macro in. Put the app in `~/MacroBox Shared` on your Mac, then drag it from **Finder › My Shared Files** into Applications in the VM.
5. In the VM's **System Settings › Privacy & Security**, give the macro **Accessibility** and **Screen & System Audio Recording**.
6. Start the macro, then **hide the window**. The VM keeps running; your Mac is yours again.

## Day-to-day

1. Menu bar › **Start VM**, then **Show / Hide Window**.
2. Start your macro inside the VM and hide the window. Use **Show / Hide Window** any time to check on it.
3. Menu bar › **Stop VM** when you're done. MacroBox asks macOS in the VM to shut down, and turns the VM off if it's still running after 30 seconds.

## Tips for long or overnight runs

- **Keep the Mac plugged in with the lid open.** Closing the lid puts the Mac to sleep, and the VM pauses with it. **Keep Mac Awake While Running** (on by default) stops idle sleep.
- **Inside the VM**, open **System Settings › Lock Screen** and set the screen saver and "turn display off" timers to **Never**.
- **Inside the VM**, turn off automatic macOS installs (**General › Software Update ›** the ⓘ next to Automatic Updates) so the VM doesn't restart itself overnight.
- **Inside the VM**, run `defaults write com.apple.CrashReporter DialogType none` in Terminal, so a game crash doesn't leave a popup over the game. Your macro's reconnect can then reopen the game.

## Troubleshooting

| Problem | Fix |
|---|---|
| Some 3D models are stretched across the screen | An older version of Apple's virtual GPU driver misreads some models (in Roblox: other players, NPCs and bees). Update the VM to the newest macOS with **Software Update** inside it (macOS 27.3 fixed it). Updating your own Mac most likely isn't needed. Lower graphics settings don't help. |
| Game crashes every few minutes ("quit unexpectedly") | Your Mac isn't overloaded. The game trips an assertion inside Apple's virtual GPU driver (`AppleParavirtCommandBuffer endCurrentChunk` in the crash report). Same fix: update the VM to the newest macOS with Software Update inside it. Until then, let your macro's reconnect reopen the game, and cap the game's frame rate lower if your macro offers it (fewer frames, fewer crashes). To stop the crash popup covering the game, run `defaults write com.apple.CrashReporter DialogType none` in the VM's Terminal (undo: `defaults delete com.apple.CrashReporter DialogType`). Details in [docs/RESEARCH.md](docs/RESEARCH.md#8-the-virtual-gpus-two-bugs-and-the-fix). |
| "Non-Retina Display Required" in the macro | Keep the default 80 ppi display. Don't raise `pixelsPerInch` in `config.json`. |
| Macro can't click or see the screen | Grant Accessibility and Screen Recording **inside the VM**, then restart the macro. |
| "This restore image is macOS …, but this Mac runs macOS …" | Pick an older image with **Choose .ipsw…** (or `--ipsw`), then update the VM with Software Update inside it. |
| Mac feels slow | Lower memory/CPUs: edit `~/Library/Application Support/MacroBox/VMs/<name>.vm/config.json` while the VM is stopped. Close other heavy apps. |
| The VM won't start while another VM app is running | macOS runs at most two macOS VMs at a time. Quit UTM, Parallels or other VM apps. |

## Uninstall

Quit MacroBox from its menu, delete **MacroBox.app** (and `~/.local/bin/macrobox`), then delete `~/Library/Application Support/MacroBox` (your VMs, often 30 GB or more) and `~/MacroBox Shared`.

## Development

```bash
swift build                  # debug build of everything
swift test                   # unit tests (config validation, VM bundles, UTM import)
./scripts/build-app.sh       # release build + ad-hoc signing into build/
```

Every code change pushed to `main`, and every pull request, runs the tests and a signed build on an Apple silicon runner ([CI](.github/workflows/ci.yml)). Pushing a `v*` tag publishes a release with the zipped app ([release workflow](.github/workflows/release.yml)). Tests use [swift-testing](https://github.com/swiftlang/swift-testing) and point MacroBox at a temporary folder, so they never touch your real VMs. Run `swift test` with Xcode 16 or later installed: with only the Command Line Tools, SwiftPM can fail to find the Testing framework ("no such module 'Testing'").

## How it works

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). The investigation behind it (why background clicks are impossible, why a second login session fails, why virtual displays attach to the wrong session, and the two virtual GPU driver bugs) is in [docs/RESEARCH.md](docs/RESEARCH.md), with the test scripts in [research/](research/).

## Disclaimer

MacroBox is a general virtualization tool. It contains no game or macro code. **Using macros may break a game's terms of service and can get accounts banned. Use it at your own risk, ideally on an alt account.** Apple's macOS license allows running macOS virtual machines on Apple-branded hardware for personal use. This project isn't affiliated with Apple, Roblox, Onett or the Revolution Macro authors.

## License

[MIT](LICENSE)
