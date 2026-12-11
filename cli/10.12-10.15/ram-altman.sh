#!/usr/bin/env bash
# Ram-Altman CLI for macOS 10.12 Sierra – 10.15 Catalina
# Same core as 10.9 build; keeps classic launchctl load/unload.
exec "$(cd "$(dirname "$0")/../10.9-10.11" && pwd)/ram-altman.sh" "$@"
