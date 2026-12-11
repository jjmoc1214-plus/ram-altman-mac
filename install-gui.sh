#!/bin/bash
# One-command dummy-proof GUI install for Ram-Altman.
set -e

REPO_RAW="https://raw.githubusercontent.com/jjmoc1214-plus/ram-altman-mac/main"
APP_NAME="Ram-Altman.app"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/ram-altman-gui.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

darwin_major=$(uname -r | cut -d. -f1)

if [ "$darwin_major" -lt 17 ]; then
  echo "GUI requires macOS 10.13 High Sierra or later." >&2
  echo "Use the CLI: curl -fsSL $REPO_RAW/install-cli.sh | bash" >&2
  exit 1
fi

if [ "$darwin_major" -ge 25 ]; then
  RANGE="26-27"
elif [ "$darwin_major" -ge 21 ]; then
  RANGE="12-15"
else
  RANGE="10.13-11"
fi

echo "========================================"
echo "  Ram-Altman GUI installer"
echo "  range: $RANGE  (Darwin $darwin_major)"
echo "========================================"
echo

if [ -w "/Applications" ] 2>/dev/null; then
  DEST="/Applications"
else
  mkdir -p "$HOME/Applications"
  DEST="$HOME/Applications"
fi

CLI_REL="cli/11-14/ram-altman.sh"
if [ "$darwin_major" -lt 20 ]; then
  CLI_REL="cli/10.9-10.11/ram-altman.sh"
elif [ "$darwin_major" -ge 24 ]; then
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

APP="$TMP/$APP_NAME"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

fetch "$CLI_REL" "$APP/Contents/Resources/ram-altman.sh"
chmod +x "$APP/Contents/Resources/ram-altman.sh"

# Launcher: simple, logged, no fragile nested quoting
cat > "$APP/Contents/MacOS/Ram-Altman" << 'WRAPPER'
#!/bin/bash
export PATH="/usr/bin:/bin:/usr/sbin:/sbin:$PATH"
DIR=$(cd "$(dirname "$0")/../Resources" && pwd)
CLI="$DIR/ram-altman.sh"
LOG="$HOME/Library/Logs/ram-altman-gui.log"
mkdir -p "$(dirname "$LOG")"

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"; }

log "launch"

if [ ! -x "$CLI" ]; then
  log "CLI missing: $CLI"
  osascript -e 'display alert "Ram-Altman" message "Helper script is missing. Re-run install-gui.sh." as critical'
  exit 1
fi

# Loop until Quit
while true; do
  choice=$(osascript <<'EOF' 2>>"$LOG"
try
  set theChoice to button returned of (display dialog "Tell Sam about the RAM he missed." with title "Ram-Altman" buttons {"Quit", "Settings", "Preview email", "Show RAM"} default button "Show RAM")
  return theChoice
on error number -128
  return "Quit"
end try
EOF
)
  log "choice=$choice"

  case "$choice" in
    "Show RAM")
      out=$("$CLI" --status 2>&1) || out="Could not read RAM:\n$out"
      log "status ok"
      # Write to temp file for reliable AppleScript read
      tmp=$(mktemp "${TMPDIR:-/tmp}/ram-status.XXXXXX")
      printf '%s\n' "$out" > "$tmp"
      osascript <<EOF 2>>"$LOG"
set p to POSIX file "$tmp"
set t to read p as «class utf8»
do shell script "rm -f '$tmp'"
display dialog t with title "Your Mac RAM" buttons {"OK"} default button "OK"
EOF
      ;;
    "Preview email")
      out=$("$CLI" --dry-run 2>&1) || out="Could not build preview:\n$out"
      tmp=$(mktemp "${TMPDIR:-/tmp}/ram-preview.XXXXXX")
      printf '%s\n' "$out" | head -c 2000 > "$tmp"
      osascript <<EOF 2>>"$LOG"
set p to POSIX file "$tmp"
set t to read p as «class utf8»
do shell script "rm -f '$tmp'"
display dialog t with title "Email preview (not sent)" buttons {"OK"} default button "OK"
EOF
      ;;
    "Settings")
      osascript <<'EOF' 2>>"$LOG"
display dialog "For full email setup, open Terminal and run:" & return & return & "~/.local/bin/ram-altman --setup" & return & return & "If the CLI is not installed yet:" & return & "curl -fsSL https://raw.githubusercontent.com/jjmoc1214-plus/ram-altman-mac/main/install-cli.sh | bash" buttons {"OK"} default button "OK" with title "Settings"
EOF
      ;;
    "Quit"|"")
      log "quit"
      exit 0
      ;;
    *)
      log "unknown choice"
      exit 0
      ;;
  esac
done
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
  <string>lol.ram-altman.gui</string>
  <key>CFBundleName</key>
  <string>Ram-Altman</string>
  <key>CFBundleDisplayName</key>
  <string>Ram-Altman</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>1.1</string>
  <key>CFBundleVersion</key>
  <string>2</string>
  <key>LSMinimumSystemVersion</key>
  <string>10.13</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSAppleEventsUsageDescription</key>
  <string>Ram-Altman shows simple dialogs for RAM status and email previews.</string>
</dict>
</plist>
EOF

# PkgInfo helps Finder treat it as an app
echo -n 'APPL????' > "$APP/Contents/PkgInfo"

# Install CLI helper too
if [ -n "$ROOT" ] && [ -f "$ROOT/install-cli.sh" ]; then
  bash "$ROOT/install-cli.sh" || true
else
  curl -fsSL "$REPO_RAW/install-cli.sh" | bash || true
fi

rm -rf "$DEST/$APP_NAME"
cp -R "$APP" "$DEST/$APP_NAME"

# Clear quarantine + ad-hoc sign so Gatekeeper will open it
xattr -cr "$DEST/$APP_NAME" 2>/dev/null || true
if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep -s - "$DEST/$APP_NAME" 2>/dev/null || true
fi

echo
echo "Installed: $DEST/$APP_NAME"
echo
echo "Open with:"
echo "  open \"$DEST/$APP_NAME\""
echo
echo "If macOS still blocks it:"
echo "  Right-click the app → Open → Open"
echo
echo "Logs (if something fails):"
echo "  ~/Library/Logs/ram-altman-gui.log"
