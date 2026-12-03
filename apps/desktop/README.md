# mission-control-desktop

The rules of the Mission Control desktop app. The module has no I/O and no window. It builds on `wasm`, `wasm-gc`, `js` and `native`, so all its rules have tests that need no browser engine.

- `DesktopCommand` is what the app does: `OpenWindow` opens the window of an instance, and `Serve` runs the server of an instance. `DesktopCommand::parse` reads the arguments of the app, and `to_arguments` writes them.
- `asked_instance` gives the instance of the option `--instance` or of the variable `MISSION_CONTROL_INSTANCE`.
- `installed_instance_path` gives the path of the file `mission-control-instance.txt` next to an installed app, and `installed_instance` reads its text. The file has the name of one instance in one line.
- `app_identifier` gives the identifier of the app for an instance. The system opens one window for each identifier.
- `window_title` gives the title of the window.

The app itself is `apps/desktop-host`. It opens the window with Proton, and it is not a member of `moon.work`, because a build of Proton needs the CEF SDK.

## Arguments

| Arguments | Result |
| --- | --- |
| `[--instance NAME] [--folder PATH]` | Opens the window. With a folder, the window shows the project of that folder. `PATH` is a complete path. |
| `serve --instance NAME` | Runs the server of the instance. The app starts itself with these arguments. |
