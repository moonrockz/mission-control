---
title: Desktop window
summary: Install the Mission Control desktop app, keep it new, and open projects in its window.
order: 3
---
# Desktop window

The desktop app shows Mission Control in its own window. The window has the same
page as the browser, and both use the same server and the same project list.

The app runs on Windows x64, on a Mac with an Apple processor and on Linux x64.
`mission-control web` has the same page on each system.

![Mission Control workspace showing the Home Today view that opens in both the desktop window and the browser](/assets/screenshots/home-today.png)

During [GitHub approval](home.md#approve-on-github), **Copy code and open GitHub**
requests the device page in your system browser. **Copy code** leaves you in
Mission Control. If either action is unavailable, enter the displayed code at
[github.com/login/device](https://github.com/login/device). Return to the
desktop window to review before confirming.

## Install the app

You need [the command](getting-started.md), and no administrator rights:

```shell
mission-control desktop install     # download and install the app
mission-control desktop             # open its window
```

The first download has about 200 MB, and most of it is the browser engine. If the app is
there already, `install` changes nothing, so a script can run it each time.

> [!NOTE]
> The releases up to 0.5.0 have no desktop app.

## Update the app

```shell
mission-control desktop update                     # get the newest release
mission-control desktop install --version 0.6.0    # get this version, also an older one
```

`upgrade` is another name of `update`. An update has about 3 MB when the browser engine
is the same. The app and the command can have different versions.

To install or update an early build side-by-side without changing your stable
app, use `--channel insiders` or `--channel dev` (see
[Insiders builds](insiders.md)).

## Sign out of the window

Open **Account**, choose **Sign out** and confirm. Only this window signs out. Your
browsers and the command line stay signed in. Text that you did not save is lost.

To come back, close the window and start the app again. A second start does not sign
in a window that is still open.

## Download through a proxy or from a mirror

The command uses the variables `HTTPS_PROXY`, `ALL_PROXY` and `NO_PROXY` of your shell. You
can also put the proxy into your configuration file:

```yaml
download:
  proxy: http://proxy.example.com:8080
  proxy_login: { env: MY_PROXY_LOGIN }   # the variable with user:password
  ca_file: /etc/ssl/company.pem          # the certificates of your company
```

The proxy must allow `github.com` and `release-assets.githubusercontent.com`. If it does
not, copy the files of a release to a server of your company, and give its address in
`desktop.source`. The mirror has `desktop.json` and the archives of the app in a folder
`latest`, or in a folder such as `v0.6.0` for each version:

```yaml
desktop:
  source: https://mirror.example.com/mission-control
  version: 0.6.0    # optional: the version that counts as the newest one
```

[The configuration guide](../../apps/cli/settings/README.mbt.md) has the place of the file
on each system and all settings. `mission-control config show` prints the settings that the
command uses. A file in a project cannot change them.

## What the installation does

The app of an instance is in `desktop/<instance>` below the
[base folder](instances.md#files). On macOS, the app is in `~/Applications`, and that
folder has a link to it.

The installation checks the size and the SHA-256 of each file. It makes the new app
complete, and then it replaces the old one. When a step fails, the old app stays.
If the app runs, the command changes nothing and exits with 1. Close its windows and
stop its servers, and run the command again. `mission-control status` shows the
instances that run. A second run for the same instance at the same time also exits
with 1.

### How updates reuse the browser engine

The browser engine is most of the app. An update keeps it when the new version has the
same engine. On Linux, the apps of all instances share one copy of it, in
`desktop/_engine.<name>`. It has about 350 MB, and each instance needs about 8 MB more.
The installation removes an engine when no app uses it.

If a file of the engine is missing or not complete, install the app again. The
installation then also gets the engine again.

You find the app with the name `Mission Control` for the instance `stable`, and with a
name such as `Mission Control (dev)` for another one:

| System | Place |
| --- | --- |
| Windows | a shortcut in the Start menu |
| macOS | `~/Applications`, and so Spotlight and the Launchpad |
| Linux | the application menu |

Do not give the app in `~/Applications` another name. It still opens from the Finder, but
`mission-control desktop` does not find it, and the next installation makes a second app.

If you set `MISSION_CONTROL_HOME`, the complete app is below that folder, and the
system shows no entry for it.

## Find the cause of a problem

`desktop install` and `desktop update` write their steps to a log. After a failure, the
command prints the folder of the log:

| System | Folder |
| --- | --- |
| Windows | `%LOCALAPPDATA%\moonrockz\mission-control\logs` |
| macOS | `~/Library/Application Support/moonrockz/mission-control/logs` |
| Linux | `~/.local/share/moonrockz/mission-control/logs` |

With `MISSION_CONTROL_HOME`, it is `logs` in that folder. The log has each address, the
proxy that the command used and the cause of a failure. It has no password and no query of
an address. The command starts a new file each day, with the date in its name, and keeps
the 31 newest files.

`--verbose` also prints the steps, with more details:

```shell
mission-control desktop install --verbose
```

The setting `logging.level` gives the lowest level in the file. `debug` has the same details
as `--verbose`. See [the configuration guide](../../apps/cli/settings/README.mbt.md).

## Open the window

```shell
mission-control desktop --instance dev     # open the window
mission-control desktop . --instance dev   # add the current folder as a project, and open it
```

The command ends when the server answers. The server continues when you close the
window, and `mission-control stop --instance dev` stops it.

Each instance has one window. When it is open, the command brings it to the front,
and with a folder the window also shows that project. The windows of two instances
can be open at the same time.

### Choose a starting project

Without a folder, a new window starts on [Home](home.md#set-up-from-home).
It keeps the deepest registered checkout or plain folder containing the
current directory in context, or the last project you opened if none matches.
Pass `.` explicitly to register the current checkout.

You can also start the program in the folder of the app with a double-click. It opens
the instance for which you installed it.

In the window, **Add project…** has the button **Browse…**, which opens the folder
dialog of the system. Press Ctrl+K (Cmd+K on macOS) to switch projects or run
workspace commands from anywhere in the window.

![Mission Control command palette showing the Add project command](/assets/screenshots/command-palette.png)

## Which app the command starts

The command starts the first app that it finds:

1. The program in the environment variable `MISSION_CONTROL_DESKTOP`. Use a complete
   path. On macOS it can be the path of an app, such as `/Applications/Mine.app`.
2. The app in `desktop/<instance>` below the base folder.
3. The app in `desktop/<channel>` below the base folder. The channel is `stable` for a
   normal release and for a build from the repository.

If it finds no app, it says so, names `mission-control desktop install` and
`mission-control web`, and exits with 1.

If the server does not answer in 10 seconds, the command prints the last lines of its
log and the path of the log, and exits with 1.

## Use the command in a script

`--format jsonl` writes one `desktop.started` record, with the instance, the version,
the address and the ID of the project when you gave a folder. See
[the record schemas](../../apps/cli/schemas/README.md).

## Remove the app

Stop the server with `mission-control stop`, close the window and delete these files. The
names are the ones for the instance `stable`. For another instance, such as `dev`, the name
in the menu is `Mission Control (dev)`.

| System | Files |
| --- | --- |
| Each system | `desktop/stable` and `desktop/stable.lock` below the [base folder](instances.md#files) |
| Windows | the shortcut `Mission Control` in the Start menu |
| macOS | `Mission Control.app` in `~/Applications` |
| Linux | `dev.moonrockz.mission-control.stable.desktop` in `~/.local/share/applications`, the icons with that name in `~/.local/share/icons/hicolor`, and `desktop/_engine.<name>` when no other app uses it |

The window also keeps the data of its browser in folders with the name
`dev.moonrockz.mission-control.stable`:

| System | Place of the folder |
| --- | --- |
| Windows | `%LOCALAPPDATA%` |
| macOS | `~/Library/Application Support` and `~/Library/Caches` |
| Linux | `~/.local/share` |

Your project list is not in these files. `mission-control web` still has it.

## If the system blocks the app

The app has no paid signature. The command checks the SHA-256 of each file, and it
downloads without the mark that a browser adds, so Windows and macOS normally open the app
without a message. Do not download the archives with a browser.

Smart App Control on Windows can block each program without a signature, also
`mission-control.exe`. If it blocks the app, use `mission-control web`.

## Build the app from the repository

You need a clone of [the repository](https://github.com/moonrockz/mission-control)
with its tools (`mise install`) and a C compiler. On Windows, use a shell with the
MSVC x64 environment. On Linux, you also need `strip` (binutils) and the development
files of GTK 3.

```shell
mise run desktop:install                           # for the instance dev
mise run desktop:install -- --instance review-42   # for another instance
```

If the task says that a dependency was not found in the registry, run `moon update` and
try again.

The first run downloads the CEF browser engine into `~/.proton`. The task makes the
files of a release in a temporary folder. Then it installs them with
`mission-control desktop install --from FOLDER`.

### Install an app that another machine built

`mise run desktop:package` writes the files of a release for your system into
`dist/desktop`. Copy that folder to a machine with the same system and processor. The
command installs the app from it, and needs no clone and no compiler. With `--from`, the
command replaces an app that is there:

```shell
mission-control desktop install --from ./desktop                  # for your instance
mission-control desktop install --from ./desktop --instance dev   # for another instance
```
