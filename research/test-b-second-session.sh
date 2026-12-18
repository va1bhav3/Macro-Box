#!/bin/bash
# Test B: run a second, hidden macOS login session for a "macro" user on the same Mac,
# and view it through Screen Sharing over localhost.
#
# Apple's Screen Sharing app refuses to connect to "this computer" on the normal port.
# This script TEMPORARILY moves the Screen Sharing service to port 5901 on localhost only,
# which lets the Screen Sharing app open a separate session for another user.
#
# Nothing here is permanent: a restart puts Screen Sharing back exactly as it was,
# or run:  sudo ./test-b-second-session.sh undo
#
# Before running:
#   1. System Settings > Users & Groups > Add User: Standard account, name "macro".
#   2. System Settings > General > Sharing > turn ON Screen Sharing.
#      Click (i) and allow "Only these users" -> add your account and "macro".
#
# Run:  sudo ./test-b-second-session.sh

set -euo pipefail
ORIG=/System/Library/LaunchDaemons/com.apple.screensharing.plist
TMP=/tmp/com.apple.screensharing.5901.plist
LABEL=com.apple.screensharing

if [[ $EUID -ne 0 ]]; then echo "Run with sudo."; exit 1; fi

if [[ "${1:-}" == "undo" ]]; then
  launchctl bootout system/$LABEL 2>/dev/null || true
  launchctl bootstrap system "$ORIG"
  echo "Screen Sharing restored to normal (port 5900)."
  exit 0
fi

[[ -f "$ORIG" ]] || { echo "Could not find $ORIG on this macOS version. Report this."; exit 1; }

echo "Current Screen Sharing socket settings:"
plutil -extract Sockets xml1 -o - "$ORIG" || true

cp "$ORIG" "$TMP"
PB=/usr/libexec/PlistBuddy
# The listener key is normally "Listener"; find it rather than assume.
LISTENER=$($PB -c "Print :Sockets" "$TMP" | awk '/= Dict/ {print $1; exit}')
[[ -n "$LISTENER" ]] || { echo "Unexpected plist layout. Report the output above."; exit 1; }
$PB -c "Set :Sockets:$LISTENER:SockServiceName 5901" "$TMP"
$PB -c "Delete :Sockets:$LISTENER:SockNodeName" "$TMP" 2>/dev/null || true
$PB -c "Add :Sockets:$LISTENER:SockNodeName string localhost" "$TMP"
$PB -c "Delete :Sockets:$LISTENER:Bonjour" "$TMP" 2>/dev/null || true

launchctl bootout system/$LABEL 2>/dev/null || true
sleep 1
launchctl bootstrap system "$TMP"
sleep 1
echo
echo "Listening check (expect a line with 5901):"
lsof -nP -iTCP:5901 -sTCP:LISTEN || echo "(nothing listening yet; it starts on first connection)"
echo
echo "Now opening Screen Sharing to the macro user. Log in as 'macro' and pick"
echo "'Log in as yourself' / 'Virtual display' if asked (NOT 'Share screen')."
sudo -u "${SUDO_USER:-$USER}" open "vnc://macro@localhost:5901"
cat <<'EOF'

In the macro session:
  1. Install Roblox (and later Revolution) there, open Bee Swarm Simulator on an ALT account.
  2. Start Revolution in that window.
  3. Back on your own desktop: move your mouse, type in Notes. Does the macro keep playing
     without stealing your mouse/keyboard?
  4. Minimize the Screen Sharing window, wait 5 minutes, reopen it. Did it keep playing?
  5. Close the Screen Sharing window completely, wait 5 minutes, reconnect. Still going?

Undo any time: sudo ./test-b-second-session.sh undo   (or just restart the Mac)
EOF
