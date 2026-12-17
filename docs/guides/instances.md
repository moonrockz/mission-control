---
title: Separate copies and recovery
summary: Run more than one copy of Mission Control, find its files, upgrade or recover your setup and use another base folder.
order: 3
---
# Separate copies and recovery

Keep a trial apart from your daily work, find the files of Mission Control or go
back after an upgrade. To start and stop the server, see
[Web UI and projects](web-ui.md#see-and-stop-the-server).

## Run a separate copy

An instance is one copy of Mission Control. It has its own server, login and
project list. The option `--instance` selects it, and then the environment
variable `MISSION_CONTROL_INSTANCE`. Without them, a command uses the instance of
its release channel, which is `stable` for a normal release and for a build from
the repository.

| Instance | Port |
| --- | --- |
| `stable` | 3090 |
| `insiders` | 3091 |
| `nightly` | 3092 |
| `dev` | 3093 |
| another name, such as `review-42` | a free port |

```shell
mission-control web --instance review-42
mission-control stop --instance review-42
```

A name has 1 to 32 lower-case letters, digits and hyphens, and starts with a
letter. `status` shows all instances, unless you give `--instance`.

If another program uses the port, the command says so and stops. Then select
another port with `--port 4000`, or a free one with `--port 0`. Only `web` and
`serve` have this option. The server of the
desktop app takes a free port itself when another program uses the fixed one.

## Files

The files of an instance are in `instances/<name>` below the base folder. Only
your user can read them.

| System | Base folder |
| --- | --- |
| Windows | `%LOCALAPPDATA%\moonrockz\mission-control` |
| macOS | `~/Library/Application Support/moonrockz/mission-control` |
| Linux | `$XDG_DATA_HOME/moonrockz/mission-control`, or `~/.local/share/moonrockz/mission-control` |

| File | Content |
| --- | --- |
| `projects.toml` | the project list |
| `setup.json` | Your Individual if you chose one, linked GitHub IDs and logins, default persona, skipped steps, and the Config DB records and links you save for this instance. The CLI and Home use the same file. Keep it private. |
| `setup.before-version-4.json` | The setup file from before an upgrade, if you had one. Keep it private. |
| `server.json` | the port, the version and the secret of the server that runs. Do not share it. |
| `server.log` | the output of the last start in the background |
| `server.lock` | nothing. The server locks it, so an instance has one server only. |
| `github-store.lock` | An empty file that keeps credential saves and cleanup in order across restarts. |

The desktop app of an instance is in `desktop/<name>` below the base folder, if you
[installed one](desktop.md). The log of these installations is in `logs`.

## Upgrade or recover your setup

Before upgrading, stop the instance and back up `setup.json`. Opening Account
leaves an earlier file unchanged. The first save writes version 4 offline and
keeps your Account ID, directory, relationships, GitHub links and saved
credentials. A start that removes an old saved credential also writes version 4.

Mission Control keeps the earlier file as `setup.before-version-4.json` in the
same folder. Keep that copy private too.

GitHub link changes save alongside their history (preserving numeric IDs after
disconnect). If a save conflicts or fails, reopen Account to review current
settings.

If the file is damaged when an instance starts, Mission Control cannot know who
may use the instance. It opens no view and refuses each command until you repair
the file. You can still run `mission-control status` and `mission-control stop`.
Stop the instance, copy the damaged file, and then restore a backup.

An earlier release cannot read version 4. It refuses the file and leaves it
unchanged. To go back to the release that you upgraded from:

1. Disconnect each GitHub link that has a saved credential. The earlier release
   cannot find credentials that you saved after the upgrade.
2. Stop the instance and move `setup.json` to a safe place.
3. Rename `setup.before-version-4.json` to `setup.json`.

You lose the changes that you saved after the upgrade. A release before that one
can refuse the renamed file: release 0.18 cannot read version 3, for example.
Never edit the version field by hand.

## Before you move an instance or change its store

Disconnect saved credentials and [finish cleanup](home.md#keep-or-remove-a-github-credential)
in the original instance. A backup of `setup.json` alone cannot restore a credential.

## Use another base folder

`MISSION_CONTROL_HOME` is the complete path of another base folder. Use it for a
trial that must not change your projects. With `--port 0`, the trial also does not
need the port of your own server.

```shell
MISSION_CONTROL_HOME=/tmp/mission-control-trial mission-control web --port 0
MISSION_CONTROL_HOME=/tmp/mission-control-trial mission-control stop
```

In PowerShell:

```text
$env:MISSION_CONTROL_HOME = "$env:TEMP\mission-control-trial"
mission-control web --port 0
mission-control stop
Remove-Item Env:MISSION_CONTROL_HOME
```

Each command needs the same value. Without it, `stop` stops your own server.

## Next steps

- [Open Mission Control](web-ui.md#open-mission-control) in the browser.
- [Connect your own account](home.md#connect-your-own-account) to link GitHub.
