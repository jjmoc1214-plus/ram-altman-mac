# Ram-Altman GUI (macOS)

A separate, dummy-proof Mac app version of Ram-Altman.

No Terminal required after you build it once.

## What it does

- Shows your Mac's RAM in plain English
- One big button to preview the joke email
- Simple Settings for To / From / name
- Optional: turn on the daily background check

This app does **not** depend on the CLI script. It is its own thing.

## Build & run (Xcode)

1. Install [Xcode](https://developer.apple.com/xcode/) from the Mac App Store (free).
2. Open Terminal and run:

```bash
cd gui
open Package.swift
```

   Or in Xcode: **File → Open** → select `gui/Package.swift`.

3. At the top of Xcode, choose **My Mac** as the run destination.
4. Press **▶ Run** (or `Cmd+R`).

The app window opens. That is it.

### Make a double-clickable app (optional)

In Xcode:

1. Product → Archive
2. Distribute App → Copy App
3. Put `RamAltman.app` in your Applications folder

## Using the app

| Control | What it does |
|--------|----------------|
| **Refresh** | Update RAM numbers |
| **Preview email** | Show a sample message (nothing is sent) |
| **Settings** | Set To / From / your name / threshold |
| **Enable daily check** | Installs a small background job (at most one email per day) |

You still need a working mail setup on the Mac (e.g. `msmtp` via Homebrew) if you want real emails. Preview always works with zero setup.

## Folder layout

```text
gui/
  Package.swift
  Sources/RamAltman/
    RamAltmanApp.swift      # app entry
    ContentView.swift       # main window
    MemoryMonitor.swift     # reads RAM
    EmailComposer.swift     # joke emails
    SettingsStore.swift     # saved preferences
    LaunchAgent.swift       # optional daily job
```

## License

Same as the rest of the repo (Unlicense).
