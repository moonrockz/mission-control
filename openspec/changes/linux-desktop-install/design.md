# Design

## Context

`scripts/desktop-install.mbtx` installs the app on Windows and macOS from the package of `proton_cli`. On Linux, `proton_cli` makes only an AppImage. An AppImage is read-only, needs the tools `patchelf` and `appimagetool`, and has `proton-package.json`, with which the window of an instance does not open. Its engine, `libcef.so`, has 1,400 MB. A trial on Arch Linux (x64) measured these values:

| Step | Size of one app |
| --- | --- |
| Package of Proton | 1,556 MB |
| Without debug data | 390 MB |
| Also without duplicate files | 361 MB |
| Second instance with the same engine | 7 MB more |

The removal of the debug data needs 0.7 s and does not change the memory or the start time. Two windows with one engine use about 190 MiB less memory than with two engines.

## Goals / Non-Goals

**Goals:**

- The same command and the same folders as on Windows and macOS.
- One engine for all instances, and no engine that stays without a use.
- An app that starts from the application menu with its own icon.

**Non-Goals:**

- A package that a user can send to another machine.
- A shared engine on Windows and macOS.

## Decisions

A user runs `mise run desktop:install` for `dev`, and later for `review-42`. The folder of the apps is then:

```text
desktop/
  dev/
    mission-control-desktop                  the launcher
    bin/mission-control-desktop              the program
    bin/cef_process
    bin/mission-control-instance.txt         "dev"
    engine -> desktop/_engine.cef-<hash>-layout-1-1
  review-42/                                 the same files
  _engine.cef-<hash>-layout-1-1/             the engine, one time
  _engine.lock, dev.lock, review-42.lock
```

### INST-1. The task puts the app together itself

`proton_cli setup` installs the engine and `cef_process` in `~/.proton`, and it prints the folder of the engine. `moon run --build-only` gives the program. The task copies these files and does not make a package. The trial showed that the engine in a package is equal to the one in `~/.proton`.

The alternative was to make the AppImage, to unpack it and to change it. It needs two more tools, and it compresses 1.5 GB and unpacks it again.

The task knows one path of Proton that no command prints: `~/.proton/subprocesses/<platform>/<version>/cef_process`. When a version of Proton changes it, the task stops and names the file.

### INST-2. A launcher gives the program its engine

Proton finds the engine on Linux only with `PROTON_RUNTIME_ROOT` and `PROTON_SUBPROCESS_PATH`, and the loader finds `libcef.so` with `LD_LIBRARY_PATH`. The launcher is a script of `sh` that sets them from its own folder and then becomes the program. Therefore `mission-control desktop` finds the app at the same path as before. The program must be a real file in `bin/`, because the app looks for the file with its instance next to its program.

The server of the app gets the same variables, because the app starts it with its own program.

### INST-3. The name of an engine says what is in it

The folder is `_engine.<name>-<number>`. `<name>` is the name that Proton gives to the engine, with the hash of the download. `<number>` says which changes the task made, so a later version of the task can make other changes. No instance has an underscore in its name, so an engine is never a folder or the lock of an instance. This is also true for the instance `engine`.

The task makes a copy with the end `.new`, completes it and then moves it to its name. So an engine with its name is always complete, and a run that was killed leaves nothing that another run uses. The task removes the debug data with `strip --strip-unneeded` from each ELF file. A file of `bin/` that is also in `Resources/` becomes a link, because the engine needs `icudtl.dat` in both folders.

### INST-4. The links say which engine is in use

After an installation, the task removes each engine to which no app has a link. A new app that another run makes also counts. The task makes a link, moves an app to its place and looks for unused engines only while it has `_engine.lock`. Therefore no run can remove the engine of another one between these steps, and no run can miss an app that moves. The link has a complete path, because the task makes it before the app is in its place.

A list of the users of each engine in a file was the alternative. It can be wrong when a user deletes the folder of an app.

### INST-5. The menu entry has the identifier of the windows

The entry is `applications/<id>.desktop` in `XDG_DATA_HOME` or `~/.local/share`, and `<id>` is the identifier of the app for the instance. The windows have the same class and icon name, so the desktop shows the correct icon. The icons are the PNG files of the repository, with 16, 32, 48, 64, 192 and 512 pixels. `TryExec` hides the entry when a user deletes the folder of the app.

The menu does not set `MISSION_CONTROL_HOME`. An app in a trial folder would open the real instance from the menu, so it gets no entry.

The app works without the entry. When the entry cannot be written, the task shows a warning and exits with 0.

### INST-6. The app runs when a process has its program

Windows refuses to open a program that runs, and macOS gives the paths with `ps`. On Linux, the task compares the real path of `bin/mission-control-desktop` with `/proc/<number>/exe` of each process. This also finds the server, which continues after the window closes.

### INST-7. The page takes the focus back from its outer window

The page has its own X11 window in the window of GTK. The app gave the focus to the page when the state of the window changed. In a trial, Hyprland gave the focus to the outer window again 0.15 s later, when it showed the workspace of the new window. GTK had the window as active already, so no state changed, and 7 of 7 such starts had the wrong focus.

The app now also reads the X11 event `FocusIn` of its outer windows and gives the focus to the page. GDK gets this event in the form of XInput 2, and in the form of the core protocol when the X server has no XInput 2, so the app reads both. It does this at most 5 times in one second, because a window manager could always take the focus back.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A version of Proton changes its folders. | The task checks each file before it replaces the old app, and names what is missing. |
| A program that the app starts, such as a browser, gets `LD_LIBRARY_PATH`. | The package of Proton does the same. The folder has only libraries of Chromium. |
| Only one computer showed that the app works (Arch Linux, Hyprland, x64). | The guide says it. The tests of the task run on Ubuntu in CI. |
| A user moves the base folder, and the links are wrong. | The next run of the task repairs the app. |
