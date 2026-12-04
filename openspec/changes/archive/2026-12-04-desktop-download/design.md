# Design

## Context

See [proposal.md](proposal.md) for the reason. These facts of 2026-12-03 shape the design:

- The installed Windows app has 441 MB. Our own program has about 6 MB, and the Chromium engine of Proton has the rest. The app as a zip file has 198 MB.
- Proton has an engine for `windows-x64`, `darwin-arm64`, `darwin-x64` and `linux-x64` only. MoonBit has no toolchain for Macs with an Intel processor, so nobody can build the app for `darwin-x64`. The command for `darwin-x64` is a cross-build from Linux, which Proton does not support.
- `scripts/desktop-install.mbtx` has about 1,800 lines. It already has the lock, the check for an app that runs, the exchange of the old and the new app, the shared engine on Linux and the menu entry on Linux.
- `mission-control desktop` uses the app of the instance, or else the app of the channel. So the app in `desktop/stable` can open each instance.
- The command runs as a native program and as wasm with `moonx`.
- The command does not read a configuration file on Windows today. The framework `moon-lander-config` knows Windows paths, but `apps/cli/settings/load.mbt` reads through a store that has `/` paths only.

Trials on Windows showed these results on native and on wasm:

| Trial | Result |
| --- | --- |
| Get a file of `releases/latest/download/` with `moonbitlang/async/http` | It follows 2 redirects, and the SHA-256 is correct |
| The same through a local proxy with a login | Works. Without the login, the error has the status 407 |
| SHA-256 of 200 MB | 1 to 3 seconds |
| The log runtime of moon-lander with wasm added to its targets | It writes the same file on both |

On 2026-12-04, machines of GitHub built the app two times for each platform. The app of one build got the engine of the other build, and each app then started on a machine that did not build it:

| Trial | Windows x64 | macOS arm64 | Linux x64 |
| --- | --- | --- | --- |
| The engine files of both builds are equal | Yes | Yes | Yes |
| The app with the engine of the other build opens its window | Yes | Yes | Yes |
| Size of the engine archive | About 195 MB | About 135 MB | About 145 MB |
| Other result | 441 MB unpack in about 1 second | See below | Needs glibc 2.34. The link to the engine must be made on each machine |

The Mac had macOS 27.2 with Gatekeeper on. The HTTP client of the command got the archives, and `/usr/bin/tar` unpacked them into `~/Applications`:

- The files had no quarantine mark, and macOS opened the app without a message. The first start of each build took about 1.4 seconds more, because macOS scans it.
- `spctl` rejects the app, because it has no Apple signature. This has no effect on an app without the quarantine mark.
- Spotlight found the app, and the link in another folder started it.
- An app that a browser downloaded gets the mark. No trial opened one.

## Goals / Non-Goals

**Goals:**

- One installer for the app of a release and for the app from the repository.
- A failure never leaves a machine without the app that it had.
- Another program can replace the source of the files, or the complete installation.

**Non-Goals:**

- A protection against a person who can change the GitHub releases of Mission Control. The list with the checksums is in the same release. Signed installers are a later change.
- An installation for all users of a machine.

## Decisions

Ana works in a company with a proxy. Ana has the `mission-control` command on Windows and wants the desktop app.

```yaml
# %APPDATA%\mission-control\mission-control.yaml
download:
  proxy: http://proxy.example.com:8080
  proxy_login: { env: MY_PROXY_LOGIN }
```

```console
> mission-control desktop install
```

### CMD-1. `desktop` is a command with verbs

`desktop` opens the window, as now. `desktop install` and `desktop update` are new commands in `pkgs/contracts`, with `upgrade` as another name of `update`. The parser looks at the first word after `desktop`. A folder with one of these three names needs `./`.

Alternative: options such as `desktop --install`. The other groups, `kb` and `project`, have verbs, so a user expects verbs.

### CMD-2. `install` does not change an app that is there

`install` with an app that is there only says what is installed. A change of the version is always `update`, `--version` or `--from`. So a script can run `install` each time, and it gets no surprise.

`update` compares versions with the type `Version` of the contracts. An app without a version file is older than each release.

### CFG-1. Only the user and the machine set the app settings

The command reads the configuration of Ana. If the working directory is a cloned repository, then its `mission-control.yaml` is also part of the merged configuration. With `desktop.source`, it could make the command install a program of a stranger.

So the command loads the sections `download`, `desktop` and `logging` a second time, with the system file, the user file and the variables only. It uses the parts `SystemDir`, `UserConfigDir` and `AppHome` of the conventions, without the search upward. When the merged configuration has one of these sections from a file of a project, the command prints a warning with that file and the user file. `config show` gives these sections from the second load.

Alternative: a list of hosts that a project file can name. It needs a question to the user, and no person has asked for settings of a team in a repository.

A case that looks like an error: in the home folder, the search upward finds `.config/mission-control/config.yaml` as a project file. The user file has another name, `mission-control.yaml`. The warning names both, so Ana can move the settings.

### CFG-2. Settings are types

`apps/cli/settings` parses each section once. The types with rules for addresses are in `apps/desktop`:

| Type | Rule |
| --- | --- |
| `ProxyChoice` | `FromVariables`, `NoProxy` or `Use(ProxyAddress)` |
| `ProxyAddress` | `http://` or `https://`, a host and a port, no login, no path. Without a port, it has the port of the scheme |
| `ProxyLogin` | A user name and a password. `Show` and `Debug` give `<redacted>` |
| `HostRule` | A host name, or `*` |
| `SourceAddress` | `https://`, or `http://` with a loopback host. No login and no query |

The login uses the secret references of `moon-lander-config`, with `env` only. Its readers for files and for the key store of the system do not run on wasm.

### CFG-3. Files on Windows

`load_config` gets each file through a function that reads a `FileTreePath`. The program gives one that uses `FileTreePath::to_native` and `moonbitlang/async/fs`. Tests give one in memory. This removes the store from the loader, and `config show` then works on Windows. The `kb` commands keep their limit, because they read bundles through the store.

### REL-1. Two archives and one list

The command reads `desktop.json` from `https://github.com/moonrockz/mission-control/releases/latest/download/`. This needs no login and no call of the GitHub API.

```json
{
  "format": 1,
  "version": "0.6.0",
  "platforms": {
    "windows-x64": {
      "app": { "file": "mission-control-desktop-windows-x64.tar.gz", "size": 3100000, "sha256": "…" },
      "engine": { "id": "cef-5f0c…", "file": "mission-control-desktop-engine-windows-x64.tar.gz", "size": 198000000, "sha256": "…" }
    }
  }
}
```

- The engine is each file that comes from CEF and not from our build. On Windows, these are all files except `mission-control-desktop.exe`, `cef_process.exe` and the files with our names. On macOS, this is the folder `Contents/Resources/proton` of the bundle. On Linux, this is the shared engine folder.
- The ID of the engine is `cef-` and the first 16 digits of the SHA-256 of the sorted list of its files, with their paths and their SHA-256. Two builds with the same files have the same ID, also when the archives are different.
- The installed app has the file `mission-control-app.json` with its version, the ID of its engine, and the paths and the size of the engine files. On macOS, this file is next to the link in `desktop/<instance>` and not in the bundle. An update copies these files when the ID is the same and the files still have this size. A link counts as one byte. So a new installation repairs an engine with a file or a link that is missing, or with a file that is not complete. On Linux, the shared folder has its size in its own file, and a new engine replaces a damaged one for all apps.
- The name of a file in the list is one name without a separator, so a list cannot select a path.

Alternatives:

- One archive: each update has about 200 MB.
- `.tar.xz`: about 150 MB for the first download. But the `tar` of older Windows versions may not read it. Each supported system reads `.tar.gz`.
- A separate release for the engines: less storage, but a release then needs files of another release, and a mirror is harder.

### NET-1. One downloader for all sources

`Downloads` in `apps/cli` makes each connection. It selects the proxy for the host, sends the login, follows at most 5 redirects, refuses a redirect without HTTPS, and ends a download that gives no data for 30 seconds. `apps/desktop` has the pure rules: which proxy a host gets, and if an address is allowed.

A connection to the loopback address never uses the proxy, because the proxy would connect to its own machine.

The HTTP client of `moonbitlang/async` sends `CONNECT` to the proxy and accepts a file with certificates. On Windows, TLS uses the certificates of the system, so the certificate of a company usually works without `ca_file`.

The proxy must allow `github.com` and `release-assets.githubusercontent.com`. The guide says so.

### PRV-1. Two traits

```mermaid
flowchart LR
  C[desktop install / update] --> P[[DesktopProvider]]
  P --> A[ArchiveProvider]
  P -. later .-> W[winget, Homebrew, a signed installer]
  A --> S[[ReleaseSource]]
  S --> G[GitHub releases]
  S --> M[Mirror]
  S --> F[Folder, --from]
```

```moonbit
pub(open) trait DesktopProvider {
  async fn installed(Self, @app.InstanceName) -> InstalledApp? raise ProviderError
  async fn available(Self, VersionChoice) -> DesktopRelease raise ProviderError
  async fn install(
    Self,
    @app.InstanceName,
    DesktopRelease,
    report~ : (InstallEvent) -> Unit,
  ) -> InstalledApp raise ProviderError
}

pub(open) trait ReleaseSource {
  async fn release(Self, VersionChoice) -> DesktopRelease raise SourceError
  async fn fetch(
    Self,
    ArchiveFile,
    write~ : async (Bytes) -> Unit,
  ) -> Unit raise SourceError
}
```

Both are in `apps/desktop`, which has no I/O and builds on four targets. The commands get a `&DesktopProvider` from `Host`, as they get the `Launcher` now. The signatures can change in small ways during the work.

- A provider such as winget does its own download, so `DesktopProvider` does not know a source.
- `ArchiveProvider` checks the size and the SHA-256 while it writes the bytes. A source cannot skip this.
- `DesktopRelease` for a provider without archives has only a version. The archives are data of `ArchiveProvider`.
- `InstallEvent` is data: the step and the part of the archive that is there (`ReceivedPart`), which is never larger than the archive. The command makes the progress line from it.

Alternative: one trait with all parts. Then each new source also needs the code of the installation. The configuration has no key for the provider, because there is only one.

### INS-1. The installer moves into the command

`ArchiveProvider` in `apps/cli/archives` gets the parts of `scripts/desktop-install.mbtx` that change the machine. The order is the same as now:

1. Take the lock of the instance. A second run fails.
2. Remove what an earlier run left, and put back an old app that a crash moved. Both commands also put it back before they look for a release, so this needs no network.
3. Compare the versions, and check that the app does not run. Nothing is downloaded before this.
4. Download into the folder `desktop/<instance>.new-<number>`, and check each archive.
5. Unpack with the `tar` of the system, with its full path: `%SystemRoot%\System32\tar.exe` or `/usr/bin/tar`. Copy the engine when it stays.
6. Write the file with the name of the instance. On macOS, it is in the bundle, so sign the bundle again (INS-3).
7. On macOS, check the signature of the complete new app with `codesign --verify --deep --strict`. In the trial, this check found each engine that was in the wrong place.
8. Check again that the app does not run, and exchange the folders. The new app is complete before this step, so a start never finds an app without its engine.
9. Write the entry of the menu, and remove the old app.

When the network of Ana ends in step 4, the old app did not change. The next run removes the folder in step 2. A download does not continue in the middle. This keeps the first version small.

The new script `desktop-package.mbtx` builds the app and makes the files of a release. `desktop-install.mbtx` runs it with fast compression, and then runs the command with `--from` and `--instance`. So a developer uses each step that a user uses, and CI uses the same build.

### INS-2. Place of the app and the menus

| System | App | Entry |
| --- | --- | --- |
| Windows | `desktop/<instance>` | A shortcut in the Start menu of the user. A hidden PowerShell process writes it |
| macOS | `~/Applications/Mission Control.app`, with a link in `desktop/<instance>` | The folder itself |
| Linux | `desktop/<instance>`, with the shared engine | The menu entry, as now |

Spotlight does not show a link to an app, so on macOS the app itself must be in `~/Applications`. The search of `mission-control desktop` stays the same, because it follows the link. The installer replaces an app there only when the link of the instance points to it. A trial folder has no link and no entry.

### INS-3. The bundle on macOS

A trial showed two problems with more than one app in `~/Applications`:

- **The name of the bundle.** Proton makes the path of its helper from the file name of the bundle: `Mission Control Desktop.app` has `Mission Control Desktop Helper`. With another file name, such as `Mission Control.app` or a name that Ana gives in the Finder, the window does not open, and the app shows `runtime config requires subprocess_path`. So the app finds the helper itself: before it makes the window, it looks for the one helper without a suffix in `Contents/Frameworks` and gives its path to Proton in the variable `PROTON_SUBPROCESS_PATH`. A variable that is there stays. In the trial, an app with another file name opened with this variable. The product name stays `Mission Control Desktop`, because the released command looks for this name in `desktop/<instance>`. The link has this name.
- **The name of the instance.** Today it is in a file next to the bundle. Two bundles in `~/Applications` would share this file. On macOS, the file is now `Contents/Resources/mission-control-instance.txt`. A file in the bundle changes its signature, so the installer signs the bundle again on this Mac, as `mise run desktop:install` does now. An app for the instance of its channel needs no file, so this app stays as GitHub built it.

### LOG-1. Events and their places

`ArchiveProvider` and `Downloads` get a `&Logger` of `moon-lander-logging`. The command makes one log session for `install` and `update`, with the file set `mission-control` in the folder `logs`, and with standard error when the user gives `--verbose`. The log starts after the command read its settings, so a wrong setting is only on standard error. With `--verbose`, the steps replace the progress line. The pure command gets the log from its host, so a test reads the events from memory. Each address goes through one function that keeps the scheme, the host and the path. GitHub has a token in the query of its redirect.

The command writes to standard error with `moonbitlang/core/async/stdio`, as the log does. The package `moonbitlang/async/stdio` has its own lock, and a trial with both ended the program when they wrote at the same time.

`server.log` does not change, because a start reads its last lines.

### LOG-2. Two changes in moon-lander first

The package `moon-lander-logging-hosting-async/runtime` writes the log files. Version 0.14.0 has two limits that are a problem here:

1. **It does not build for wasm.** Its comment says that wasm has no console and no file system. With `moonrun`, `moonbitlang/core/async` has both. The change adds `wasm` to the targets of the package and of its native files, and tests with `moonrun`. An embedded wasm host, such as a browser, still gets no files.
2. **A crash blocks the log.** A writer makes the file `<name>.log.lock` and removes it at the end. After Ctrl+C or a crash the file stays, and each later session writes nothing until a person removes the file. On native and wasm, the change takes a lock of the operating system on this file. The system gives the lock back when the process ends. Node.js has no such lock, so js keeps the behavior of today.

Both change requirements of the capability `logging-sinks` in moon-lander, so they have an OpenSpec change there.

Alternative: our own log writer in Mission Control, about 200 lines. It would have the same two problems to solve, and each other wasm command would need it again.

### CI-1. Build and check each app

The Release workflow gets one build job for each platform, on `windows-latest`, `macos-latest` and `ubuntu-22.04`. The older Ubuntu gives an app that needs only glibc 2.34. One more job for each platform installs the app from the files on a new machine, with the released command and `--from`, and starts its server with `serve`.

`publish` needs these checks. If the app were optional, the newest release could have no `desktop.json`, and each `install` would fail. A job that failed runs again with "Re-run failed jobs".

### CI-2. The command for Linux x64 uses glibc

The released command for Linux was static, with musl. `moonbitlang/async` loads OpenSSL when the program makes an encrypted connection, and a static program cannot load a library. The check on a Linux machine found this: each download from GitHub failed with "failed to load OpenSSL", and the same command built for wasm was correct.

`mission-control-linux-x64.tar.gz` now has a command that uses glibc. zig can build for an old version of glibc, so the command starts on each system with glibc 2.31 or later, such as Ubuntu 20.04, Debian 11 and RHEL 9. The app needs 2.34, so each machine that can open the app can also start the command. zig-cross has no target for glibc. `scripts/build-glibc.mbtx` uses its compiler with another target, as `scripts/test-native-zig.mbtx` does.

Alpine and other systems without glibc get the static command in the new file `mission-control-linux-x64-musl.tar.gz`. It cannot download the app, and the app does not start there. The command for Linux arm64 stays static, because there is no app for it.

The check of the workflow asks GitHub for the app of the release 0.0.1 and needs the answer that this release has no app. The release of the new version is not there at that time.

Alternatives:

- **Link OpenSSL into the static command.** `moonbitlang/async` has no such option. Each security fix of OpenSSL would also need a release of Mission Control.
- **Only the command with glibc.** It is one file less, but a user on Alpine would lose the command.
- **Keep the name for the static command, and give the new one another name.** `mise` and the links in scripts would then install a command that cannot download the app.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| macOS blocks an app without a paid signature when a browser downloaded it, and a later macOS could also block the app of the command | The command downloads without the quarantine mark, and the trial on macOS 27.2 showed no message. The guide names only the command, and no link to the archives |
| Smart App Control on Windows can block programs without a signature | It would also block `mission-control.exe`. The guide names it and `mission-control web`. No test machine has it on |
| A later version of Proton could make different engine files on each build, so that each update has the complete engine | In the trial, two builds had the same files. The ID uses the files and not the archive, and the update is correct in each case, only larger |
| Each release waits for a Mac machine of GitHub, and these were not free once | "Re-run failed jobs" continues the release |
| A script that downloads `mission-control-linux-x64.tar.gz` for Alpine or an older Linux gets a command that does not start | The README and the changelog name the static file |
| A release has about 500 MB more | GitHub has no limit for the size of a release, only 2 GB for one file |
| A person who can change a release can also change the checksums | The same is true for the command today. The change adds no new trust |
| The move of the installer changes `mise run desktop:install` | It is its own pull request, with the script tests as tests of the package, and a check on Windows, macOS and Linux |

## Migration Plan

1. The changes of moon-lander, and its release.
2. A pull request with the traits, the installer in the command, and `--from`. `mise run desktop:install` uses it.
3. A pull request with the settings, the downloads, the log, the release jobs and the documents.
4. A release. The commands work for users after it, because v0.5.0 has no files of the app. Before it, `desktop install` says that the release has no app.

An app from an earlier `mise run desktop:install` has no `mission-control-app.json`. The first `update` or `--from` replaces it completely. On macOS, this also moves it to `~/Applications`.

To go back, a user installs an older app with `--version`.
