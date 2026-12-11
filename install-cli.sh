#!/bin/bash
# Install the correct Ram-Altman CLI for this Mac.
set -e

REPO_RAW="https://raw.githubusercontent.com/jjmoc1214-plus/ram-altman-mac/main"
INSTALL_DIR="${HOME}/.local/bin"
SCRIPT_NAME="ram-altman"

darwin_major=$(uname -r | cut -d. -f1)
# Darwin 13=10.9 ... 15=10.11, 16=10.12 ... 19=10.15, 20=11, 23=14, 24=15, 25=26?
# Mapping: Darwin N → macOS (N-9) for 10.x when N<=19; Darwin 20=11, 21=12, ...

pick_cli() {
  local d=$1
  if [ "$d" -ge 24 ]; then
    # macOS 15+
    echo "cli/15-27/ram-altman.sh"
  elif [ "$d" -ge 20 ]; then
    # macOS 11-14
    echo "cli/11-14/ram-altman.sh"
  elif [ "$d" -ge 16 ]; then
    # 10.12-10.15
    echo "cli/10.12-10.15/ram-altman.sh"
  elif [ "$d" -ge 13 ]; then
    # 10.9-10.11
    echo "cli/10.9-10.11/ram-altman.sh"
  else
    echo "ram-altman: need OS X 10.9 or later" >&2
    exit 1
  fi
}

REL=$(pick_cli "$darwin_major")
echo "Detected Darwin $darwin_major → $REL"

mkdir -p "$INSTALL_DIR"

if [ -f "$(dirname "$0")/$REL" ]; then
  src="$(cd "$(dirname "$0")" && pwd)/$REL"
  cp "$src" "$INSTALL_DIR/$SCRIPT_NAME"
else
  curl -fsSL "$REPO_RAW/$REL" -o "$INSTALL_DIR/$SCRIPT_NAME"
fi
chmod +x "$INSTALL_DIR/$SCRIPT_NAME"

# PATH hint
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
