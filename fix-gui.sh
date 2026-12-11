#!/bin/bash
# Repair an already-installed Ram-Altman.app that won't open.
set -e

for DEST in "$HOME/Applications/Ram-Altman.app" "/Applications/Ram-Altman.app"; do
  if [ -d "$DEST" ]; then
    echo "Found: $DEST"
    xattr -cr "$DEST" 2>/dev/null || true
    chmod +x "$DEST/Contents/MacOS/Ram-Altman" 2>/dev/null || true
    chmod +x "$DEST/Contents/Resources/ram-altman.sh" 2>/dev/null || true
    if command -v codesign >/dev/null 2>&1; then
      codesign --force --deep -s - "$DEST" 2>/dev/null || true
    fi
    echo "Trying to open…"
    open "$DEST"
    echo "If nothing appeared, check: ~/Library/Logs/ram-altman-gui.log"
    exit 0
  fi
done

echo "Ram-Altman.app not found. Reinstall:"
echo "  curl -fsSL https://raw.githubusercontent.com/jjmoc1214-plus/ram-altman-mac/main/install-gui.sh | bash"
exit 1
