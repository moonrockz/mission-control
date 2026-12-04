---
title: Desktop window
summary: Build the Mission Control desktop app, install it, and open projects in its window.
order: 3
---
# Desktop window

The desktop app shows Mission Control in its own window. The window has the same
page as the browser, and both use the same server and the same project list.

> [!NOTE]
> There is no download of the app yet. You build it from the repository. The task
> below installs it on Windows, macOS and Linux x64. `mission-control web` has the same
> page on each system.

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

The first run downloads the CEF browser engine into `~/.proton`. The task puts the
app in `desktop/<instance>` below the
[base folder](web-ui.md#files). It replaces an app that is there, and keeps it when
a step fails. If that app runs, the task stops with exit code 1. Close its windows and
stop its servers, and run the task again. `mission-control status` shows the instances
that run. A second run for the same instance at the same time also stops with exit
code 1.

On Linux, the task also does this:

- The apps of all instances share one copy of the browser engine, in
  `desktop/_engine.<name>`. It has about 350 MB, and each instance needs about 8 MB more.
  The task removes an engine when no app uses it.
- It adds `Mission Control (<instance>)` to the application menu. If you set
  `MISSION_CONTROL_HOME`, it does not add an entry.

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
