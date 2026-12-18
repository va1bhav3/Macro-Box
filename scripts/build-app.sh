#!/bin/bash
# Builds MacroBox.app and the `macrobox` CLI, then signs both ad-hoc with the
# virtualization entitlement. Needs only Xcode Command Line Tools.
#
#   ./scripts/build-app.sh            -> build/MacroBox.app, build/macrobox
#   ./scripts/build-app.sh --install  -> also copies them to ~/Applications and ~/.local/bin
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$ROOT/build"
ENT="$ROOT/Resources/MacroBox.entitlements"

echo "==> Compiling (release)"
cd "$ROOT"
swift build -c release --product MacroBoxApp
swift build -c release --product macrobox
BIN="$(swift build -c release --show-bin-path)"

echo "==> Assembling MacroBox.app"
rm -rf "$BUILD/MacroBox.app"
mkdir -p "$BUILD/MacroBox.app/Contents/MacOS" "$BUILD/MacroBox.app/Contents/Resources"
cp "$ROOT/Resources/Info.plist" "$BUILD/MacroBox.app/Contents/Info.plist"
cp "$BIN/MacroBoxApp" "$BUILD/MacroBox.app/Contents/MacOS/MacroBox"
cp "$BIN/macrobox" "$BUILD/macrobox"

echo "==> Signing (ad-hoc) with com.apple.security.virtualization"
codesign --force --sign - --entitlements "$ENT" --options runtime "$BUILD/macrobox"
codesign --force --sign - --entitlements "$ENT" --options runtime "$BUILD/MacroBox.app"
codesign --verify --strict "$BUILD/MacroBox.app"

if [[ "${1:-}" == "--install" ]]; then
  mkdir -p "$HOME/Applications" "$HOME/.local/bin"
  rm -rf "$HOME/Applications/MacroBox.app"
  cp -R "$BUILD/MacroBox.app" "$HOME/Applications/"
  cp "$BUILD/macrobox" "$HOME/.local/bin/macrobox"
  echo "==> Installed ~/Applications/MacroBox.app and ~/.local/bin/macrobox"
  case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) echo "    (add ~/.local/bin to your PATH to use the macrobox command)";; esac
fi

echo "Done: $BUILD/MacroBox.app"
