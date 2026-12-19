## Install

1. Download **MacroBox-x.y.z.zip** below and unzip it.
2. Move **MacroBox.app** to Applications and open it. A box icon appears in the menu bar.
3. MacroBox isn't notarized yet, so macOS blocks the first launch. Open **System Settings › Privacy & Security**, scroll down, and click **Open Anyway**. Or run `xattr -dr com.apple.quarantine /Applications/MacroBox.app` in Terminal.
4. Optional command-line tool: unzip **macrobox-cli-x.y.z.zip**, move `macrobox` into a folder on your PATH (for example `~/.local/bin`), then run `xattr -d com.apple.quarantine ~/.local/bin/macrobox`.

Needs a Mac with Apple silicon and macOS 13 or later. The [README](https://github.com/va1bhav3/Macro-Box#readme) walks through creating the virtual Mac and setting up your macro inside it.
