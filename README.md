# Ram-Altman (macOS)

Report unused Mac RAM to Sam Altman — jokingly.

## Really easy install (recommended)

**GUI (dummy-proof app in Applications):**

```bash
curl -fsSL https://raw.githubusercontent.com/jjmoc1214-plus/ram-altman-mac/main/install-gui.sh | bash
```

Or after cloning:

```bash
./install-gui.sh
```

That detects your macOS version, installs the matching build, and puts **Ram-Altman.app** in your Applications folder. Double-click to open.

**CLI only:**

```bash
curl -fsSL https://raw.githubusercontent.com/jjmoc1214-plus/ram-altman-mac/main/install-cli.sh | bash
```

## Version matrix

### CLI (`cli/`)

| Folder | macOS range |
|--------|-------------|
| `cli/10.9-10.11` | OS X 10.9 Mavericks – 10.11 El Capitan |
| `cli/10.12-10.15` | macOS 10.12 Sierra – 10.15 Catalina |
| `cli/11-14` | macOS 11 Big Sur – 14 Sonoma |
| `cli/15-27` | macOS 15 Sequoia – 27 |

### GUI (`gui/`)

| Folder | macOS range |
|--------|-------------|
| `gui/10.13-11` | macOS 10.13 High Sierra – 11 Big Sur |
| `gui/12-15` | macOS 12 Monterey – 15 Sequoia |
| `gui/26-27` | macOS 26 – 27 |

Installers pick the right folder automatically.

## What the GUI does

- Shows your RAM in plain English
- One big **Preview email** button (sends nothing)
- **Refresh**, **Settings**, optional daily check
- No Terminal needed after install

## Manual use

```bash
# CLI
./cli/15-27/ram-altman.sh --status
./cli/15-27/ram-altman.sh --dry-run
./cli/15-27/ram-altman.sh --setup

# GUI sources (developers)
open gui/12-15/Package.swift
```

## License

Unlicense — free as in unallocated.
