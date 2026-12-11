#!/usr/bin/env bash
# Ram-Altman CLI for macOS 15 Sequoia through 27
# Same behavior as 11-14; kept separate for future API tweaks.
BASE="$(cd "$(dirname "$0")/../11-14" && pwd)/ram-altman.sh"
if [ -f "$BASE" ]; then
  exec "$BASE" "$@"
fi
# Fallback: self-contained if tree is incomplete
exec "$(cd "$(dirname "$0")" && pwd)/../11-14/ram-altman.sh" "$@"
