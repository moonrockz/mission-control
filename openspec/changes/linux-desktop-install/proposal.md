# Proposal

## Why

The desktop app works on Linux, but `mise run desktop:install` refuses to run there. A user must package the app with Proton, unpack the AppImage and change its files by hand. The result has 1,556 MB, and 1,138 MB of it is debug data of the Chromium engine. Each further instance needs the same space again.

```console
$ mise run desktop:install -- --instance review-42
✅ The desktop app of the instance review-42 is in /home/ana/.local/share/moonrockz/mission-control/desktop/review-42
To open it: mission-control desktop --instance review-42
```

## What Changes

- `mise run desktop:install` builds and installs the app on Linux x64.
- The installed apps share one copy of the Chromium engine. The task removes the debug data and the duplicate files from this copy, so it has about 352 MB. An instance needs about 8 MB more.
- The task removes an engine when no installed app uses it.
- The task adds an entry with the Mission Control icon to the application menu for each instance.
- The page also gets the keyboard when the window opens on a workspace that is not visible. Before, no key reached the page there until the window lost the focus and got it again.

### Out of scope

- Linux on arm64, because Proton has no engine for it.
- A shared engine on Windows and macOS. The apps there find their engine in another way.
- Downloads, packages for distributions and updates.
- Fewer languages in the engine. It would save 49 MB more.
- A task that removes an installed app.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app/desktop`: the installation on Linux, the shared engine and the entry in the application menu.

## Impact

- `moonrockz/mission-control-desktop`: the place of an installed app has a new value for the program that runs, and the new type `MenuEntry` has the entry of the application menu.
- `moonrockz/mission-control-server`: the package `core` has the new function `linux_data_folder`.
- `scripts/desktop-install.mbtx`, `apps/desktop-host/place` and the guide of the desktop window.
- The task needs `strip` from binutils on Linux. A C compiler, which the build needs, usually includes it.
