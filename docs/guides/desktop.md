---
title: Desktop window
summary: Build the Mission Control desktop app, install it, and open projects in its window.
order: 3
---
# Desktop window

The desktop app shows Mission Control in its own window. The window has the same
page as the browser, and both use the same server and the same project list.

> [!NOTE]
> There is no download of the app yet. You build it from the repository on Windows x64,
> on a Mac with an Apple processor or on Linux x64. `mission-control web` has the same page
> on each system.

## Build and install the app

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

## What the installation does

The app of an instance is in `desktop/<instance>` below the
[base folder](web-ui.md#files). On macOS, the app is in `~/Applications`, and that
folder has a link to it.

The installation checks the size and the SHA-256 of each file. It makes the new app
complete, and then it replaces the old one. When a step fails, the old app stays.
If the app runs, the command changes nothing and exits with 1. Close its windows and
stop its servers, and run the command again. `mission-control status` shows the
instances that run. A second run for the same instance at the same time also exits
with 1.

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

## Install an app that another machine built

`mise run desktop:package` writes the files of a release for your system into
`dist/desktop`. Copy that folder to a machine with the same system and processor. The
command installs the app from it, and needs no clone and no compiler:

```shell
mission-control desktop install --from ./desktop                  # for your instance
mission-control desktop install --from ./desktop --instance dev   # for another instance
```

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

Without a folder, a new window opens the project that contains the current folder. If
there is none, it opens the project that you opened last.

You can also start the program in the folder of the app with a double-click. It opens
the instance for which you installed it.

In the window, **Add project…** has the button **Browse…**, which opens the folder
dialog of the system.

## Which app the command starts

The command starts the first app that it finds:

1. The program in the environment variable `MISSION_CONTROL_DESKTOP`. Use a complete
   path. On macOS it can be the path of an app, such as `/Applications/Mine.app`.
2. The app in `desktop/<instance>` below the base folder.
3. The app in `desktop/<channel>` below the base folder. The channel is `stable` for a
   normal release and for a build from the repository.

If it finds no app, it says so, names `mission-control web` and exits with 1.

If the server does not answer in 10 seconds, the command prints the last lines of its
log and the path of the log, and exits with 1.

## Use the command in a script

`--format jsonl` writes one `desktop.started` record, with the instance, the version,
the address and the ID of the project when you gave a folder. See
[the record schemas](../../apps/cli/schemas/README.md).
