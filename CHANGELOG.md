# Changelog

## 0.1.0 (2026-12-18)

First release.

- Menu bar app: start and stop the VM, show or hide its window, keep the Mac awake, open the shared folder, create a new VM.
- `macrobox` command-line tool: `create`, `run [--headless]`, `stop`, `info`, `list`, `import-utm`, `check-ipsw`.
- Installs macOS from Apple's restore image, refusing images newer than the host.
- Fixed 1920×1080 non-Retina virtual screen, so macro tools that refuse Retina displays work.
- `~/MacroBox Shared` appears inside the VM as **My Shared Files**.
- Imports existing UTM (Apple backend) macOS VMs as instant APFS clones.
- Unit tests, CI on Apple silicon, and automated releases.
- Documented: Roblox crashes in the VM come from an assertion in Apple's paravirtual GPU driver, with mitigations.
