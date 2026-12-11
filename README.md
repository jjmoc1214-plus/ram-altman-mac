# Ram-Altman (macOS)

**A bash script that writes to Sam Altman once a day to report the RAM he missed.**

macOS port of the original [Ram-Altman](https://github.com/IainKay/ram-altman).

| Version | Minimum OS |
|--------|------------|
| **CLI** (`ram-altman.sh`) | **OS X 10.9 Mavericks** and later |
| **GUI** (`gui/`) | **macOS 10.13 High Sierra** and later |

## CLI — Quick start

```bash
git clone https://github.com/jjmoc1214-plus/ram-altman-mac.git
cd ram-altman-mac
chmod +x ram-altman.sh

./ram-altman.sh --status     # your real RAM numbers
./ram-altman.sh --dry-run    # preview a joke email (no sending)
./ram-altman.sh --setup      # config + optional daily launchd job
```

No config needed for `--status` or `--dry-run`.

## GUI — Dummy-proof app

A separate AppKit app (does **not** use the CLI):

```bash
cd gui
open Package.swift   # Xcode → My Mac → Run
```

See [gui/README.md](gui/README.md).

## Requirements notes

- **CLI** stays on `/bin/bash` 3.2-style syntax so it runs on OS X 10.9+.
- **GUI** uses AppKit (not SwiftUI) so the deployment target can be macOS 10.13 High Sierra.

## License

Unlicense — free as in unallocated.
