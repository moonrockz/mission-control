# mission-control-desktop-host

The Mission Control desktop app. It opens a [Proton](https://github.com/moonbit-community/proton) window with the page of the Mission Control server. It is not published.

The module has its own `moon.work` and is not a member of the root one, because a member with Proton makes each build need the CEF SDK. The rules of the app are in `apps/desktop`, which has tests on each target. This module has no tests, so it has only the code that needs the window, the server or the machine.

## What the app does

1. It selects the instance: the option `--instance`, or else the variable `MISSION_CONTROL_INSTANCE`, or else the file `mission-control-instance.txt` of the app, or else the channel of the build. When the file has no valid name, the app shows a message that names the file, and opens no window.
2. It finds the server of the instance, or starts one. The server is the same executable with `serve --instance NAME`, in its own process. It continues after the window closes. The app does not need the CLI.
3. With `--folder PATH`, it adds and opens that project. Without it, it opens the nearest project that contains the working directory, or else the project that was opened last.
4. It opens one window for each instance. A second start brings that window to the front. With a folder, the window also shows the project. When the page of the window is not connected yet, the server keeps the project for 1 minute and gives it to the page. When the window closes at that moment, the start tries again for 15 seconds and then opens its own window.

When the server ended, the page in the window cannot continue. The next start of the app then replaces the window with one on the server that runs.

The page has one native command, `app.choose_folder`, which opens the folder dialog of the system. The window shows only the pages of its server.
For a user gesture on the exact GitHub device URL, the host asks the system
browser to open that fixed page. Proton still denies every new embedded window.

The app has no console window. A failure before the window opens shows in a message box of the system. The failures of the server are in its log.

| File | Content |
| --- | --- |
| `main.mbt` | Reads the arguments, and runs the server or the window |
| `machine.mbt` | The paths, the instance and the server of this machine |
| `window.mbt` | The window, its project and its folder dialog |
| `failure.mbt`, `message_box.c` | The texts of the failures and the message box |
| `windows_subsystem.c` | The linker options for a Windows program without a console |
| `linux_window.c` | Gives the windows their class and icon name on Linux, and gives the keyboard to the page |
| `window_icon.c` | Gives the windows the icon of the program on Windows. `proton.project.json` names the icon files for the package |
| `working_folder.c` | Makes the home folder the working directory of the window, so that a user can delete the folder in which the window started |

## Install

`mise run desktop:install` builds the app and installs it for the instance `dev`, and `-- --instance NAME` selects another one. It uses two parts:

- `scripts/desktop-package.mbtx` (`mise run desktop:package`) builds the app and writes the files of a release: an archive with the app, an archive with the browser engine, and the list `desktop.json`. On Windows and macOS, it uses the commands of the next section. On Linux, Proton makes only an AppImage with its own engine, so the script puts the app together itself: a launcher, the program and `cef_process`.
- `mission-control desktop install --from FOLDER` installs these files. The code is in `apps/cli/archives`, and its rules are in `apps/desktop`. It puts the app and its engine together and writes `mission-control-instance.txt`. On macOS, this file is in `Contents/Resources` of the bundle, so the installation signs the bundle again on that Mac.

[The guide](../../docs/guides/desktop.md) has the places of the app and its entries in the menus.

On macOS, Proton makes the path of its helper program from the file name of the bundle. The installed bundle has another name than the one of Proton, and a user can change it. So the app looks for its helper in `Contents/Frameworks` and gives the path to Proton in `PROTON_SUBPROCESS_PATH`. A value that is there stays.

## Check, build and package

Run the commands in this folder. The type check needs no CEF SDK:

```powershell
$env:PROTON_CEF_SETUP_BOOTSTRAP = "1"
moon check --deny-warn --target native
```

A build needs the CEF SDK and a C compiler. On Windows, use a shell with the MSVC x64 environment, and remove the variable `PROTON_CEF_SETUP_BOOTSTRAP` first. `setup` downloads the SDK into `~/.proton` one time.

```powershell
moonx moonbit-community/proton_cli@0.11.1 setup
moonx moonbit-community/proton_cli@0.11.1 package --release
```

The app is then in `dist/`, for example `dist/mission-control-desktop/mission-control-desktop.exe` on Windows. The version of `proton_cli` must be the version of `proton` in `moon.mod`.

Remove `proton-package.json` from the folder of the app before you start it. With that file, Proton accepts only the identifier in `proton.project.json`. The app has one identifier for each instance, so the window does not open.

## Try a build

A build from the repository uses the instance `stable`, which can be the one that you use. For a trial, give the app a temporary folder and also an instance with its own name. The folder alone is not sufficient, because the app has one window for each instance name.

```powershell
$env:MISSION_CONTROL_HOME = "$env:TEMP\mission-control-trial"
.\dist\mission-control-desktop\mission-control-desktop.exe --instance desk-trial
mission-control stop --instance desk-trial
```

`mise run desktop:install -- --instance desk-trial` and `mission-control desktop --instance desk-trial` also use `MISSION_CONTROL_HOME`. A double-click in the Explorer does not: the app then gets the variables of the user, and it uses the real base folder.

Proton keeps the browser data of the window in `dev.moonrockz.mission-control.desk-trial`, in the local data folder of the user. On macOS, it is in `~/Library/Application Support` and in `~/Library/Caches`. Remove it after the trial.
