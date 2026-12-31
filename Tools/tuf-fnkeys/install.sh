#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$HOME/Library/Application Support/tuf-fnkeys"
BIN_PATH="$APP_DIR/tuf-fnkeys"
PLIST_PATH="$HOME/Library/LaunchAgents/com.tuf.fnkeys.plist"

mkdir -p "$APP_DIR" "$HOME/Library/LaunchAgents"

clang -O2 -fobjc-arc \
  "$SCRIPT_DIR/tuf-fnkeys.m" \
  -framework Foundation \
  -framework AppKit \
  -framework Carbon \
  -framework CoreAudio \
  -framework AudioToolbox \
  -framework CoreGraphics \
  -o "$BIN_PATH"

cat <<EOF > "$PLIST_PATH"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.tuf.fnkeys</string>
    <key>ProgramArguments</key>
    <array>
        <string>$BIN_PATH</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardErrorPath</key>
    <string>/tmp/tuf-fnkeys.log</string>
</dict>
</plist>
EOF

launchctl bootout "gui/$(id -u)" "$PLIST_PATH" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST_PATH"
echo "Installed and started com.tuf.fnkeys -> $BIN_PATH"
