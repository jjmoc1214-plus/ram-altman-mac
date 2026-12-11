#!/bin/bash
# One-command dummy-proof GUI install for Ram-Altman.
# Puts Ram-Altman.app in ~/Applications (or /Applications if writable).
set -e

REPO_RAW="https://raw.githubusercontent.com/jjmoc1214-plus/ram-altman-mac/main"
APP_NAME="Ram-Altman.app"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/ram-altman-gui.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

darwin_major=$(uname -r | cut -d. -f1)

if [ "$darwin_major" -lt 17 ]; then
  # Darwin 17 = 10.13 High Sierra
  echo "GUI requires macOS 10.13 High Sierra or later." >&2
  echo "Use the CLI instead:" >&2
  echo "  curl -fsSL $REPO_RAW/install-cli.sh | bash" >&2
  exit 1
fi

# Pick variant label for docs / helper script range
if [ "$darwin_major" -ge 25 ]; then
  RANGE="26-27"
elif [ "$darwin_major" -ge 21 ]; then
  RANGE="12-15"
else
  RANGE="10.13-11"
fi

echo "========================================"
echo "  Ram-Altman GUI installer"
echo "  macOS range: $RANGE  (Darwin $darwin_major)"
echo "========================================"
echo

# Destination
if [ -w "/Applications" ] 2>/dev/null; then
  DEST="/Applications"
else
  mkdir -p "$HOME/Applications"
  DEST="$HOME/Applications"
fi

# Also install matching CLI helper into the app bundle Resources
CLI_REL="cli/15-27/ram-altman.sh"
if [ "$darwin_major" -lt 20 ]; then
  if [ "$darwin_major" -ge 16 ]; then
    CLI_REL="cli/10.12-10.15/ram-altman.sh"
  else
    CLI_REL="cli/10.9-10.11/ram-altman.sh"
  fi
elif [ "$darwin_major" -lt 24 ]; then
  CLI_REL="cli/11-14/ram-altman.sh"
fi

ROOT=$(cd "$(dirname "$0")" 2>/dev/null && pwd || true)
fetch() {
  local rel="$1" out="$2"
  if [ -n "$ROOT" ] && [ -f "$ROOT/$rel" ]; then
    cp "$ROOT/$rel" "$out"
  else
    curl -fsSL "$REPO_RAW/$rel" -o "$out"
  fi
}

# Build a double-clickable .app with AppleScript (no Xcode required)
APP="$TMP/$APP_NAME"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

fetch "$CLI_REL" "$APP/Contents/Resources/ram-altman.sh"
chmod +x "$APP/Contents/Resources/ram-altman.sh"

# Wrapper executable: opens a tiny Cocoa-ish UI via osascript, calls CLI
cat > "$APP/Contents/MacOS/Ram-Altman" << 'WRAPPER'
#!/bin/bash
DIR=$(cd "$(dirname "$0")/../Resources" && pwd)
CLI="$DIR/ram-altman.sh"

# Main menu — dummy-proof
choice=$(osascript <<'APPLESCRIPT'
set theChoice to button returned of (display dialog "Ram-Altman" & return & return & "Tell Sam about the RAM he missed." buttons {"Quit", "Settings", "Preview email", "Show RAM"} default button "Show RAM" with title "Ram-Altman")
return theChoice
APPLESCRIPT
) || exit 0

case "$choice" in
  "Show RAM")
    out=$("$CLI" --status 2>&1) || out="Could not read RAM."
    osascript -e "display dialog \"$(echo "$out" | sed 's/\\/\\\\/g; s/"/\\"/g')\" buttons {\"OK\"} default button \"OK\" with title \"Your Mac RAM\""
    exec "$0"
    ;;
  "Preview email")
    out=$("$CLI" --dry-run 2>&1) || out="Could not build preview."
    # Truncate very long text for dialog
    short=$(echo "$out" | head -c 1500)
    osascript -e "display dialog \"$(echo "$short" | sed 's/\\/\\\\/g; s/"/\\"/g')\" buttons {\"OK\"} default button \"OK\" with title \"Email preview (not sent)\""
    exec "$0"
    ;;
  "Settings")
    osascript <<'APPLESCRIPT'
display dialog "Run this once in Terminal for full setup:" & return & return & "~/.local/bin/ram-altman --setup" & return & return & "Or install the CLI first:" & return & "curl -fsSL https://raw.githubusercontent.com/jjmoc1214-plus/ram-altman-mac/main/install-cli.sh | bash" buttons {"OK"} default button "OK" with title "Settings"
APPLESCRIPT
    exec "$0"
    ;;
  *)
    exit 0
    ;;
esac
WRAPPER
chmod +x "$APP/Contents/MacOS/Ram-Altman"

cat > "$APP/Contents/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>Ram-Altman</string>
  <key>CFBundleIdentifier</key>
  <string>com.ram-altman.gui</string>
  <key>CFBundleName</key>
  <string>Ram-Altman</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>10.13</string>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
EOF

# Install CLI helper to ~/.local/bin as well (Settings points at it)
bash -c "$(curl -fsSL "$REPO_RAW/install-cli.sh" 2>/dev/null || true)" 2>/dev/null || true
if [ -n "$ROOT" ] && [ -f "$ROOT/install-cli.sh" ]; then
  bash "$ROOT/install-cli.sh" 2>/dev/null || true
fi

rm -rf "$DEST/$APP_NAME"
cp -R "$APP" "$DEST/$APP_NAME"

echo
echo "Installed: $DEST/$APP_NAME"
echo
echo "Open it from Finder (Applications) or run:"
echo "  open \"$DEST/$APP_NAME\""
echo
echo "Buttons: Show RAM · Preview email · Settings · Quit"
