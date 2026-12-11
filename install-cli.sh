#!/bin/bash
# Install the correct Ram-Altman CLI for this Mac.
set -e

REPO_RAW="https://raw.githubusercontent.com/jjmoc1214-plus/ram-altman-mac/main"
INSTALL_DIR="${HOME}/.local/bin"
SCRIPT_NAME="ram-altman"

darwin_major=$(uname -r | cut -d. -f1)

# Always fetch a self-contained script (not a relative exec wrapper)
pick_cli() {
  local d=$1
  if [ "$d" -ge 24 ]; then
    # macOS 15+  → use 11-14 implementation (self-contained)
    echo "cli/11-14/ram-altman.sh"
  elif [ "$d" -ge 20 ]; then
    echo "cli/11-14/ram-altman.sh"
  elif [ "$d" -ge 16 ]; then
    # 10.12-10.15 share the 10.9-safe implementation
    echo "cli/10.9-10.11/ram-altman.sh"
  elif [ "$d" -ge 13 ]; then
    echo "cli/10.9-10.11/ram-altman.sh"
  else
    echo "ram-altman: need OS X 10.9 or later" >&2
    exit 1
  fi
}

REL=$(pick_cli "$darwin_major")
echo "Detected Darwin $darwin_major → $REL"

mkdir -p "$INSTALL_DIR"

ROOT=$(cd "$(dirname "$0")" 2>/dev/null && pwd || true)
if [ -n "$ROOT" ] && [ -f "$ROOT/$REL" ]; then
  cp "$ROOT/$REL" "$INSTALL_DIR/$SCRIPT_NAME"
else
  curl -fsSL "$REPO_RAW/$REL" -o "$INSTALL_DIR/$SCRIPT_NAME"
fi
chmod +x "$INSTALL_DIR/$SCRIPT_NAME"

case ":$PATH:" in
  *:"$INSTALL_DIR":*) ;;
  *)
    echo
    echo "Add to your shell profile if needed:"
    echo "  export PATH=\"\$HOME/.local/bin:\$PATH\""
    ;;
esac

echo
echo "Installed: $INSTALL_DIR/$SCRIPT_NAME"
echo "Try:  $SCRIPT_NAME --status"
echo "      $SCRIPT_NAME --dry-run"
echo "      $SCRIPT_NAME --setup"
