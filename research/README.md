# Feasibility kit: run Revolution Macro without losing your Mac

Three quick experiments. Whichever passes becomes the real tool. Use an **alt Roblox account** for all of them.

Put all the files in one folder (for example `~/Desktop/feasibility-kit`), open Terminal, and `cd` into it.

## Run order

| # | Test | Time | What it proves |
|---|------|------|----------------|
| 1 | `swift test-c-background-input.swift` | 5 min | Can we send keys to Roblox while it is behind other windows? |
| 2 | `sudo ./test-b-second-session.sh` | 20 min | Can a hidden second user session run the macro with its own mouse and keyboard? |
| 3 | Follow `test-a-vm.md` | 1 to 2 hrs | Does Roblox run inside a macOS virtual machine? |

One-time setup for test 1: run `xcode-select --install` if `swift` is not found, and allow Terminal under System Settings > Privacy & Security > **Accessibility** and **Screen & System Audio Recording**.

Test 2 changes nothing permanently. Restarting your Mac undoes it, or run `sudo ./test-b-second-session.sh undo`.

## Report back (copy, fill in, paste into the thread)

```
TEST C (background input)
- Character moved / jumped / camera turned while Roblox was in the back? 
- Anything typed into my other app?
- Screenshot test-c-roblox-capture.png shows the game, or black?
- Full Terminal output:

TEST B (second session)
- Script output (paste it):
- Screen Sharing opened a separate "macro" desktop?
- Roblox ran there? Revolution ran there?
- Could I use my own mouse/keyboard normally while it played?
- Kept playing when the window was minimized? When it was closed?

TEST A (VM)
- Roblox opened in the VM, or showed a VM error? (screenshot)
- Revolution worked in the VM?
- Memory Pressure color while running:
```

You don't need to finish all three. If test 2 works well, tell me and we can skip the VM.
