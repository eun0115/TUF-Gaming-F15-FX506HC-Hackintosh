#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$HOME/Library/Application Support/tuf-fnkeys"
BUNDLE_PATH="$APP_DIR/tuf-fnkeys.app"
BIN_PATH="$BUNDLE_PATH/Contents/MacOS/tuf-fnkeys"
PLIST_PATH="$HOME/Library/LaunchAgents/com.tuf.fnkeys.plist"

mkdir -p "$BUNDLE_PATH/Contents/MacOS" "$HOME/Library/LaunchAgents"

clang -O2 -fobjc-arc \
  "$SCRIPT_DIR/tuf-fnkeys.m" \
  -framework Foundation \
  -framework AppKit \
  -framework Carbon \
  -framework CoreAudio \
  -framework AudioToolbox \
  -framework CoreGraphics \
  -o "$BIN_PATH"

cat <<'EOF' > "$BUNDLE_PATH/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>tuf-fnkeys</string>
    <key>CFBundleIdentifier</key>
    <string>com.tuf.fnkeys</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>tuf-fnkeys</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.1</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>Allows Fn+F12 Airplane Mode to toggle Bluetooth.</string>
</dict>
</plist>
EOF

codesign --force --deep --sign - --identifier com.tuf.fnkeys "$BUNDLE_PATH"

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
echo "Installed and started com.tuf.fnkeys -> $BUNDLE_PATH"
