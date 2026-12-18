# mission-control-desktop

The rules of the Mission Control desktop app. The module has no I/O and no window. It builds on `wasm`, `wasm-gc`, `js` and `native`, so all its rules have tests that need no browser engine.

- `DesktopCommand` is what the app does: `OpenWindow` opens the window of an instance, and `Serve` runs the server of an instance. `DesktopCommand::parse` reads the arguments of the app, and `to_arguments` writes them.
- `asked_instance` gives the instance of the option `--instance` or of the variable `MISSION_CONTROL_INSTANCE`.
- `installed_instance_path` gives the path of the file `mission-control-instance.txt` of an installed app, and `installed_instance` reads its text. The file has the name of one instance in one line. On macOS, it is in the bundle. On the other systems, it is next to the program.
- `app_identifier` gives the identifier of the app for an instance. The system opens one window for each identifier.
- `window_title` gives the title of the window.
- `bundle_helper` selects the helper program of Proton in a macOS bundle, so the app also opens when the bundle has another name.
- `InstallPlace` is the place of an app that is installed for one instance, below the base folder: its folder, its program, and its files with the version and the name of the instance.
- `AppEntry` is how a user finds an installed app: a shortcut in the Start menu, a bundle in `~/Applications`, or a `MenuEntry` in the application menu of Linux. With `MISSION_CONTROL_HOME`, there is no entry.
- `AppPlatform` is a platform that has an app: `windows-x64`, `darwin-arm64` or `linux-x64`. `Machine` is the machine that asks for one.
- `ReleaseList` is the file `desktop.json` of a release, and `AppRecord` is the file `mission-control-app.json` of an installed app.

`mission-control desktop` uses `DesktopCommand::to_arguments` to start the app. The app itself is `apps/desktop-host`. It opens the window with Proton, and it is not a member of `moon.work`, because a build of Proton needs the CEF SDK.

## Arguments

| Arguments | Result |
| --- | --- |
| `[--instance NAME] [--folder PATH]` | Opens the window. With a folder, the window shows the project of that folder. `PATH` is a complete path. |
| `serve --instance NAME` | Runs the server of the instance. The app starts itself with these arguments. |

## The files of a release

A release has two archives for each platform. `mission-control-desktop-<platform>.tar.gz` has the app, and `mission-control-desktop-engine-<platform>.tar.gz` has the browser engine, which is much larger. `desktop.json` has the name, the size and the SHA-256 of each archive and the ID of each engine. `ReleaseList::parse` reads it. `InstallPlan` selects the archives: when the machine has the engine of the release, only the app is necessary.

`mise run desktop:package` makes these files for your machine.

## Write a source or a provider

`mission-control desktop install` and `mission-control desktop update` use two traits:

- `ReleaseSource` gives the list of a release and the bytes of its archives. Write a source for another place of the files, such as a folder, a mirror or a package server. The installation checks the size and the SHA-256 of each archive, so a source does not.
- `DesktopProvider` installs the app and says which app is installed. Write a provider for another way to install, such as a signed installer. A provider that installs without archives gives a `DesktopRelease` without `files`.

The provider of the command is `ArchiveProvider` in `apps/cli/archives`. It puts an app together from the archives of a source.

Each error has a sentence for people, and the command shows it. A source raises `SourceError`, and a provider raises `ProviderError`. When `write` raises an error, the source stops and passes it on.

This source has one release in memory:

```mbt check
///|
struct MemorySource {
  list : @desktop.ReleaseList
  archives : Map[@desktop.FileName, Bytes]
}

///|
impl @desktop.ReleaseSource for MemorySource with fn release(self, choice) {
  guard choice is Newest || choice == Exact(self.list.version()) else {
    raise NoRelease(choice, source="The memory")
  }
  self.list
}

///|
impl @desktop.ReleaseSource for MemorySource with fn fetch(
  self,
  _version,
  archive,
  write~,
) {
  guard self.archives.get(archive.name()) is Some(bytes) else {
    raise @desktop.SourceError::NotReceived(
      "The memory has no file \{archive.name().to_string()}.",
    )
  }
  write(bytes)
}

///|
async test "a source gives the archive that the list names" {
  let source = MemorySource::{
    list: @desktop.ReleaseList::parse(
      (
        #|{
        #|  "format": 1,
        #|  "version": "0.6.0",
        #|  "platforms": {
        #|    "linux-x64": {
        #|      "app": {
        #|        "file": "app.tar.gz",
        #|        "size": 3,
        #|        "sha256": "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        #|      },
        #|      "engine": {
        #|        "id": "cef-1",
        #|        "file": "engine.tar.gz",
        #|        "size": 3,
        #|        "sha256": "cb8379ac2098aa165029e3938a51da0bcecfc008fd6795f401178647f96c5b34"
        #|      }
        #|    }
        #|  }
        #|}
      ),
    ),
    archives: Map([(@desktop.FileName::FileName("app.tar.gz"), b"abc")]),
  }
  let list = @desktop.ReleaseSource::release(source, Newest)
  guard list.files(LinuxX64) is Some(files) else {
    fail("The list has no app for Linux")
  }
  // The machine has the engine of this release, so only the app comes from the source.
  guard @desktop.InstallPlan::InstallPlan(files, Some(files.engine_id))
    is AppOnly(app~, _) else {
    fail("The plan also gets the engine")
  }
  let received = []
  @desktop.ReleaseSource::fetch(source, VersionFolder(list.version()), app, write=bytes => {
    received.push(bytes.to_owned())
  })
  assert_eq(received, [b"abc"])
}
```

This provider only says what it would do. A provider keeps the old app until the new one is complete, because the app must open after an error:

```mbt check
///|
struct DryRun {
  version : @contracts.Version
  program : @core.FolderPath
}

///|
impl @desktop.DesktopProvider for DryRun with fn installed(_, _) {
  None
}

///|
impl @desktop.DesktopProvider for DryRun with fn available(self, choice) {
  guard choice is Newest || choice == Exact(self.version) else {
    raise FromSource(NoRelease(choice, source="The dry run"))
  }
  @desktop.DesktopRelease::stable(self.version)
}

///|
impl @desktop.DesktopProvider for DryRun with fn install(
  self,
  instance,
  release,
  report~,
) {
  report(Replacing)
  report(Installed(release.version))
  {
    instance,
    version: Some(release.version),
    build: release.build(),
    program: self.program,
  }
}

///|
async test "a provider reports its steps" {
  let provider = DryRun::{
    version: @contracts.Version::Version("0.6.0"),
    program: @core.FolderPath::FolderPath("/opt/mission-control", Linux),
  }
  let steps = []
  let app = @desktop.DesktopProvider::install(
    provider,
    @app.InstanceName::InstanceName("dev"),
    @desktop.DesktopProvider::available(provider, Newest),
    report=step => steps.push(step),
  )
  assert_eq(app.version, Some(provider.version))
  assert_eq(steps, [Replacing, Installed(provider.version)])
}
```
