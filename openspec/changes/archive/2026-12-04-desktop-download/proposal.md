# Proposal

## Why

The desktop app has no download. A person who has the `mission-control` command must clone the repository, install a compiler and build the app for some minutes. Then each update is the same work again.

After this change, two commands are sufficient:

```console
$ mission-control desktop install
Installed Mission Control 0.6.0 for the instance stable.
To open it: mission-control desktop
$ mission-control desktop update
Mission Control 0.6.0 is the newest version.
```

## What Changes

- **New commands.** `mission-control desktop install` gets the app of the newest release, and `mission-control desktop update` replaces it with a newer one. `upgrade` is another name for `update`.
- **Release files.** Each release has the app for Windows x64, macOS arm64 and Linux x64. The browser engine is a separate archive, so an update with the same engine downloads only a few megabytes.
- **Menus.** The app is in the Start menu on Windows, in `~/Applications` on macOS and in the application menu on Linux.
- **Download settings.** The new configuration section `download` has the proxy, its exceptions, its login and the certificates. The command also reads `HTTPS_PROXY`, `ALL_PROXY` and `NO_PROXY`.
- **App settings.** The new section `desktop` has the source of the app, such as a mirror, and a fixed version.
- **Trusted files only.** The command ignores these sections, and the section `logging`, in the files of a project. A cloned repository cannot select the program that the command installs.
- **Configuration on Windows.** The command reads its configuration files on Windows, and `config show` works there. The `kb` commands do not change.
- **Log.** `install` and `update` write a log file. `--verbose` shows the log on the terminal also. The new section `logging` sets the level.
- **Providers.** Two public traits separate the experience of the installation from the source of the files. Other implementations can replace each of them.
- **One installer.** `mise run desktop:install` only builds the app, and then uses the new command with `--from FOLDER`.
- **BREAKING:** `mission-control desktop install`, `desktop update` and `desktop upgrade` do not open folders with these names. Use `mission-control desktop ./install`.
- **BREAKING:** The command in `mission-control-linux-x64.tar.gz` needs glibc 2.31 or later, because a static command cannot make encrypted connections. `mission-control-linux-x64-musl.tar.gz` has the static command, for example for Alpine.

### Out of scope

- Signed installers on the website, and downloads of the app with a browser.
- Updates from inside the app, and a message that an update exists.
- A command that removes the app. The guide names the folders to delete.
- SOCKS proxies, and the proxy settings of Windows and macOS.
- The channels `insiders` and `nightly`.
- The `kb` commands on Windows, and a change of `server.log`.
- Linux on arm64, because Proton has no engine for it.
- Macs with an Intel processor, because MoonBit has no toolchain for them. `mission-control web` works there.

## Capabilities

### New Capabilities

- `cli/desktop-install`: the commands that install and update the desktop app, their versions, their output and their behavior after a failure.
- `cli/downloads`: the proxy, the certificates and the safety of each download of the command.
- `cli/logging`: the log file of the command, its level and the data that it never has.
- `app/desktop-releases`: the files of a release of the app, the check of the files, the engine that stays, and the traits for other providers and sources.

### Modified Capabilities

- `app/desktop`: the app in the menus of Windows and macOS. The rules for the shared engine and the menu entry on Linux are for each installation, not only for the one of the task.
- `cli/launch`: the message without an app names the new command, and the new verbs win over folders with the same names.
- `cli/configuration`: the new sections, the files that can set them, and Windows.
- `cli/jsonl-output`: the new record `desktop.installed`.
- `contracts/commands`: the command tree has the verbs `install` and `update` below `desktop`.
- `tooling/release`: the release builds, checks and publishes the files of the app.

## Tracking

This repository has no beads database in use. `tasks.md` is the record of progress.

The log needs a release of `moonrockz/moon-lander-logging-hosting-async` with two changes. They have their own OpenSpec change and pull request in the repository `moonrockz/moon-lander`. Decision LOG-2 of the [design](design.md) says which ones.

## Impact

- `moonrockz/mission-control-desktop`: the traits, the list of release files and the rules that select the archives and the proxy.
- `moonrockz/mission-control-cli`: the commands, the provider and the sources, the settings, the log and the new record.
- `moonrockz/mission-control-contracts`: two new commands.
- New dependencies: `moonrockz/moon-lander-logging` and `moonrockz/moon-lander-logging-hosting-async`. `moonrockz/moon-lander-config` gets the same version.
- `scripts/desktop-install.mbtx` loses the installer, and `.github/workflows/release.yml` gets jobs that build the app.
- A release has about 800 MB more files, if each engine has the size of the Windows one.
- The front page of the docs site, the guides and the README files.
