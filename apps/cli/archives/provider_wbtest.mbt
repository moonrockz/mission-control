///|
async test "the first installation makes the folder of the app" {
  with_base(base => {
    let built = build(base, "1.0.0")
    assert_eq(install(base, "desk-test", built), complete_steps("1.0.0"))
    assert_eq(app_names(base), ["desk-test", "desk-test.lock"])
    assert_eq(installed_version(base, "desk-test"), "1.0.0")
    guard place_in(base, "desk-test").instance_file() is Some(file) else {
      fail("no file for the instance")
    }
    assert_eq(read(file.to_string()), "desk-test\n")
    if !(platform is Linux) {
      assert_eq(read(file_in(base, "desk-test", "cef/bin/lib.bin")), "cef-1")
      assert_eq(read(file_in(base, "desk-test", "Resources/app.txt")), "1.0.0")
      assert_eq(
        read(file_in(base, "desk-test", "Resources/engine.pak")),
        "cef-1",
      )
    }
  })
}

///|
async test "an update with the same engine gets only the app" {
  with_base(base => {
    let first = build(base, "1.0.0")
    let second = build(base, "1.1.0")
    install(base, "desk-test", first) |> ignore
    let left = file_in(base, "desk-test", "old.txt")
    write(left, "old")
    let other = join(base, "desktop/stable/app.txt")
    write(other, "stable")
    // The source has no engine, so a download of it would fail.
    @fs.remove(join(second.folder, "engine.tar.gz"))
    assert_eq(install(base, "desk-test", second), [
      "keep cef-1", "app.tar.gz", "replace", "1.1.0",
    ])
    assert_eq(installed_version(base, "desk-test"), "1.1.0")
    assert_eq(@fs.exists(left), false)
    assert_eq(read(other), "stable")
    if !(platform is Linux) {
      assert_eq(read(file_in(base, "desk-test", "cef/locales/en.pak")), "en")
      assert_eq(
        read(file_in(base, "desk-test", "Resources/engine.pak")),
        "cef-1",
      )
      assert_eq(read(file_in(base, "desk-test", "Resources/app.txt")), "1.1.0")
    }
    // A third one finds the engine in the copy.
    let third = build(base, "1.2.0")
    assert_eq(install(base, "desk-test", third), [
      "keep cef-1", "app.tar.gz", "replace", "1.2.0",
    ])
  })
}

///|
async test "a new engine and an engine with a missing file come from the source" {
  with_base(base => {
    install(base, "desk-test", build(base, "1.0.0")) |> ignore
    let second = build(base, "1.1.0", engine="cef-2")
    assert_eq(install(base, "desk-test", second), complete_steps("1.1.0"))
    if !(platform is Linux) {
      assert_eq(read(file_in(base, "desk-test", "cef/bin/lib.bin")), "cef-2")
      remove(file_in(base, "desk-test", "cef"))
      assert_eq(install(base, "desk-test", second), complete_steps("1.1.0"))
      assert_eq(read(file_in(base, "desk-test", "cef/bin/lib.bin")), "cef-2")
      // A file in a folder of the engine is not complete.
      write(file_in(base, "desk-test", "cef/bin/lib.bin"), "cef")
      assert_eq(install(base, "desk-test", second), complete_steps("1.1.0"))
      assert_eq(read(file_in(base, "desk-test", "cef/bin/lib.bin")), "cef-2")
      // An app without a record, as an older version of the task made it.
      @fs.remove(site_in(base, "desk-test").place.record_file().to_string())
      assert_eq(install(base, "desk-test", second), complete_steps("1.1.0"))
    }
  })
}

///|
async test "the provider says which app is there" {
  with_base(base => {
    let built = build(base, "1.0.0")
    let provider = provider_of(base, built.source())
    let name = instance("desk-test")
    assert_eq(provider.installed(name), None)
    install(base, "desk-test", built) |> ignore
    let program = place_in(base, "desk-test").program()
    assert_eq(
      provider.installed(name),
      Some({
        instance: name,
        version: Some(version("1.0.0")),
        build: None,
        program,
      }),
    )
    assert_eq(provider.installed(instance("dev")), None)
    let record = place_in(base, "desk-test").record_file().to_string()
    for text in ["{", "{}"] {
      write(record, text)
      assert_eq(
        provider.installed(name),
        Some({ instance: name, version: None, build: None, program, }),
      )
    }
    @fs.remove(record)
    assert_eq(
      provider.installed(name),
      Some({ instance: name, version: None, build: None, program, }),
    )
    assert_eq(provider.available(Newest), built.release())
  })
}

///|
async test "a machine without an app gets no release" {
  with_base(base => {
    let built = build(base, "1.0.0")
    let provider = {
      ..provider_of(base, built.source()),
      machine: @desktop.Machine(Linux, "aarch64"),
    }
    assert_eq(
      failure_of(() => ignore(provider.available(Newest))),
      Some(NoAppForMachine("linux-arm64")),
    )
  })
}

///|
async test "a release without its archives gets them from the source" {
  with_base(base => {
    let built = build(base, "1.0.0")
    let release = @desktop.DesktopRelease::stable(built.version)
    let provider = provider_of(base, built.source())
    provider.install(instance("desk-test"), release, report=_ => ()) |> ignore
    assert_eq(installed_version(base, "desk-test"), "1.0.0")
  })
}

///|
async test "the old app stays when a step fails" {
  with_base(base => {
    install(base, "desk-test", build(base, "1.0.0")) |> ignore
    async fn stays(built : Built) -> @desktop.ProviderError? {
      let error = failure_of(() => ignore(install(base, "desk-test", built)))
      assert_eq(installed_version(base, "desk-test"), "1.0.0")
      assert_eq(app_names(base), ["desk-test", "desk-test.lock"])
      error
    }
    // The archive has another byte at its end, then one less, and then another text.
    let built = build(base, "1.1.0", engine="cef-2")
    let path = join(built.folder, "engine.tar.gz")
    let bytes = @fs.read_file(path).binary()
    let damaged = Some(
      @desktop.ProviderError::WrongArchive(@desktop.FileName("engine.tar.gz")),
    )
    let last = bytes.length() - 1
    let texts : Array[Bytes] = [
      [..bytes, b'a'],
      bytes[:last].to_owned(),
      [..bytes[:last], bytes[last] ^ b''],
    ]
    for text in texts {
      @fs.write_file(path, text, create_mode=CreateOrTruncate)
      assert_eq(stays(built), damaged)
    }
    // The source has no such file.
    @fs.remove(path)
    guard stays(built) is Some(FromSource(NotReceived(_))) else {
      fail("no failure")
    }
    // The archive is complete and has no program.
    let empty = build(base, "1.2.0", change_app=async fn(app) {
      @fs.remove(
        site_in(base, "dev").in_folder(app, place_in(base, "dev").program()),
      )
    })
    guard stays(empty) is Some(Failed(text)) && text.contains("has no program") else {
      fail("no failure")
    }
    // The file of the instance is in the release already.
    let wrong = build(base, "1.3.0", change_app=async fn(app) {
      guard place_in(base, "desk-test").instance_file() is Some(file) else {
        return
      }
      write(site_in(base, "desk-test").in_folder(app, file), "dev")
    })
    guard stays(wrong) is Some(Failed(_)) else { fail("no failure") }
    // The new app is gone, so the last step cannot work.
    let site = site_in(base, "desk-test")
    guard failure_of(() => site.swap(join(base, "missing"), None))
      is Some(Failed(_)) else {
      fail("no failure")
    }
    assert_eq(installed_version(base, "desk-test"), "1.0.0")
    assert_eq(@fs.exists(site.old_folder()), false)
    // The next installation works.
    install(base, "desk-test", build(base, "1.4.0")) |> ignore
    assert_eq(installed_version(base, "desk-test"), "1.4.0")
    assert_eq(app_names(base), ["desk-test", "desk-test.lock"])
  })
}

///|
/// A source that does something before it gives an archive.
priv struct Hooked {
  source : FolderSource
  before : async () -> Unit
}

///|
impl @desktop.ReleaseSource for Hooked with fn release(self, choice) {
  self.source.release(choice)
}

///|
impl @desktop.ReleaseSource for Hooked with fn fetch(
  self,
  folder,
  archive,
  write~,
) {
  (self.before)()
  self.source.fetch(folder, archive, write~)
}

///|
async test "a second run for the same instance stops and changes nothing" {
  with_base(base => {
    let first = build(base, "1.0.0")
    let second = build(base, "1.1.0")
    let third = build(base, "1.2.0")
    install(base, "desk-test", first) |> ignore
    // The same folder with another path.
    let linked = join(base, "linked")
    @fs.symlink(target=base, linked)
    let source = Hooked::{
      source: second.source(),
      before: async fn() {
        for other in [base, linked] {
          assert_eq(
            failure_of(() => ignore(install(other, "desk-test", third))),
            Some(OtherRun(instance("desk-test"))),
          )
        }
        assert_eq(installed_version(base, "desk-test"), "1.0.0")
        // Another instance has its own lock.
        install(base, "desk-other", first) |> ignore
      },
    }
    install(base, "desk-test", second, source~) |> ignore
    assert_eq(installed_version(base, "desk-test"), "1.1.0")
    // A run that failed has no lock.
    let broken = Hooked::{
      source: third.source(),
      before: () => raise @desktop.SourceError::NotReceived("no network"),
    }
    assert_eq(
      failure_of(() => ignore(install(base, "desk-test", third, source=broken))),
      Some(FromSource(NotReceived("no network"))),
    )
    install(base, "desk-test", third) |> ignore
    assert_eq(installed_version(base, "desk-test"), "1.2.0")
  })
}

///|
async test "a program of a run that was killed does not change the app of the next run" {
  with_base(base => {
    let site = site_in(base, "desk-test")
    install(base, "desk-test", build(base, "1.0.0")) |> ignore
    // The system releases the lock of a killed run, but its `tar` can continue.
    let killed = site.prepare(_ => ())
    let second = build(base, "1.1.0")
    let source = Hooked::{
      source: second.source(),
      before: async fn() { write(join(killed, "app/late.txt"), "late") },
    }
    install(base, "desk-test", second, source~) |> ignore
    assert_eq(installed_version(base, "desk-test"), "1.1.0")
    assert_eq(@fs.exists(join(site.folder, "late.txt")), false)
    // The next run removes what is left.
    install(base, "desk-test", build(base, "1.2.0")) |> ignore
    assert_eq(app_names(base), ["desk-test", "desk-test.lock"])
  })
}

///|
async test "a run that ends during the download leaves no archive" {
  with_base(base => {
    let built = build(base, "1.0.0")
    let source = Hooked::{
      source: built.source(),
      before: () => @async.sleep(60_000),
    }
    let result = @async.with_timeout_opt(300, () => {
      install(base, "desk-test", built, source~)
    })
    assert_eq(result, None)
    assert_eq(app_names(base), ["desk-test.lock"])
  })
}

///|
async test "an installation that ended between its last steps loses no app" {
  with_base(base => {
    let site = site_in(base, "desk-test")
    assert_eq(site.old_app_text(), "")
    install(base, "desk-test", build(base, "1.0.0")) |> ignore
    @fs.rename(site.folder, site.old_folder())
    assert_eq(
      site.old_app_text(),
      " The old app is in \{site.old_folder()}. Run the command again to put it back.",
    )
    site.prepare(_ => ()) |> ignore
    assert_eq(installed_version(base, "desk-test"), "1.0.0")
    assert_eq(@fs.exists(site.old_folder()), false)
    // The new app was in its place already.
    write(join(site.old_folder(), "app.txt"), "0")
    write(join(site.new_folder(7L), "app.txt"), "0")
    remove(site.prepare(_ => ()))
    assert_eq(app_names(base), ["desk-test", "desk-test.lock"])
    assert_eq(installed_version(base, "desk-test"), "1.0.0")
  })
}

///|
async test "a command finds the old app after an exchange that did not end" {
  with_base(base => {
    let site = site_in(base, "desk-test")
    let built = build(base, "1.0.0")
    let provider = provider_of(base, built.source())
    let name = instance("desk-test")
    install(base, "desk-test", built) |> ignore
    @fs.rename(site.folder, site.old_folder())
    // The other run can be between its moves.
    let lock = site.lock()
    assert_eq(
      failure_of(() => ignore(provider.installed(name))),
      Some(OtherRun(name)),
    )
    lock.close()
    assert_eq(
      provider.installed(name),
      Some({
        instance: name,
        version: Some(built.version),
        build: None,
        program: site.place.program(),
      }),
    )
    assert_eq(app_names(base), ["desk-test", "desk-test.lock"])
  })
}

///|
async test "the installation follows no link" {
  with_base(base => {
    let built = build(base, "1.0.0")
    let site = site_in(base, "desk-test")
    let outside = join(base, "outside")
    let file = join(outside, "file.txt")
    write(file, "mine")
    @fs.mkdir(site.desktop_folder())
    let cases = [
      (site.lock_file(), "file"),
      (site.folder, "folder"),
      (site.old_folder(), "folder"),
    ]
    for item in cases {
      let (path, what) = item
      remove_tree(path)
      // On Windows this is a junction.
      @fs.symlink(target=outside, path)
      assert_eq(
        failure_of(() => ignore(install(base, "desk-test", built))),
        Some(
          Failed(
            "\{path} is not a \{what}. Remove it, and run the command again.",
          ),
        ),
      )
      remove_tree(path)
      assert_eq(read(file), "mine")
    }
    // A link in the old app, and one with the name of a new folder.
    install(base, "desk-test", built) |> ignore
    @fs.symlink(target=outside, site.new_folder(7L))
    @fs.symlink(target=outside, join(site.folder, "link"))
    install(base, "desk-test", built) |> ignore
    assert_eq(read(file), "mine")
    // The folder of all apps.
    remove_tree(site.desktop_folder())
    @fs.symlink(target=outside, site.desktop_folder())
    guard failure_of(() => ignore(install(base, "desk-test", built)))
      is Some(Failed(_)) else {
      fail("no failure")
    }
    assert_eq(@fs.readdir(outside), ["file.txt"])
  })
}

///|
async test "a program in a list is the app also with the path of a link" {
  with_base(base => {
    let real_base = join(base, "real")
    let linked_base = join(base, "linked")
    @fs.mkdir(real_base)
    @fs.symlink(target=real_base, linked_base)
    let real = site_in(real_base, "desk-test")
    let linked = site_in(linked_base, "desk-test")
    let other = site_in(base, "desk-test")
    let binary = (site : Site) => site.place.binary().to_string()
    write(binary(linked), "1")
    write(binary(other), "1")
    for site in [real, linked] {
      for program in [binary(real), binary(linked)] {
        assert_eq(site.runs_in(["/bin/zsh", "", program]), true)
      }
      for program in [binary(other), binary(real) + "2", "app.exe", "app"] {
        assert_eq(site.runs_in([program]), false)
      }
    }
  })
}

///|
async test "an app that runs stays, and the message says how to end it" {
  // macOS does not run a copy of a system program.
  guard !(platform is MacOs) else { return }
  with_base(base => {
    let real_base = join(base, "real")
    let linked_base = join(base, "linked")
    @fs.mkdir(real_base)
    @fs.symlink(target=real_base, linked_base)
    let real = site_in(real_base, "desk-test")
    let linked = site_in(linked_base, "desk-test")
    assert_eq(failure_of(() => linked.check_stopped()), None)
    // A program that runs for 30 seconds, and the test ends it.
    let (source, args, nothing) = if platform is Windows {
      let system = system_root(@env.get_env_vars())
      ("\{system}\\System32\\ping.exe", ["-n", "30", "127.0.0.1"], "NUL")
    } else {
      ("/bin/sh", ["-c", "sleep 30; :"], "/dev/null")
    }
    let program = real.place.binary().to_string()
    write(program, "")
    assert_eq(failure_of(() => linked.check_stopped()), None)
    @fs.write_file(
      program,
      @fs.read_file(source).binary(),
      create_mode=CreateOrTruncate,
    )
    if platform is Linux {
      @fs.chmod(program, 0o755)
    }
    let built = build(real_base, "1.1.0")
    @async.with_task_group(group => {
      let process = @process.spawn(
        group,
        program,
        args,
        stdout=@process.redirect_to_file(nothing),
        no_console_window=true,
        cancel_handler=@process.hard_cancel(),
        no_wait=true,
      )
      let errors = [
        failure_of(() => linked.check_stopped()),
        // This one comes before the download.
        failure_of(() => {
          ignore(
            install(real_base, "desk-test", built, source=Hooked::{
              source: built.source(),
              before: () => fail("a download"),
            }),
          )
        }),
      ]
      // A program that ends during the check, as a server does directly after
      // `mission-control stop`.
      group.spawn_bg(() => {
        @async.sleep(1000)
        (@process.hard_cancel().0)(process.pid)
      })
      let after_end = failure_of(() => real.check_stopped())
      ignore(process.wait())
      assert_eq(after_end, None)
      assert_eq(errors, [
        Some(AppRuns(folder=linked.place.folder())),
        Some(AppRuns(folder=real.place.folder())),
      ])
    })
  })
}

///|
async test "a folder has one release" {
  with_base(base => {
    let built = build(base, "1.0.0")
    let source = built.source()
    assert_eq(source.release(Newest).version(), built.version)
    assert_eq(source.release(Exact(built.version)).version(), built.version)
    let other = version("1.1.0")
    async fn error_of(
      choice : @desktop.VersionChoice,
    ) -> @desktop.SourceError? {
      (source.release(choice) |> ignore) catch {
        error => return Some(error)
      }
      None
    }
    assert_eq(
      error_of(Exact(other)),
      Some(NoRelease(Exact(other), source=built.folder)),
    )
    let list = join(built.folder, @desktop.release_list_file)
    write(list, "{")
    assert_eq(
      error_of(Newest),
      Some(BadRelease(WrongList("It is not JSON."), source=built.folder)),
    )
    @fs.remove(list)
    assert_eq(error_of(Newest), Some(NoRelease(Newest, source=built.folder)))
  })
}

///|
async test "this machine has a name" {
  let machine = this_machine(platform, @env.get_env_vars())
  assert_true(
    [
      "windows-x64", "windows-arm64", "darwin-arm64", "darwin-x64", "linux-x64",
      "linux-arm64",
    ].contains(machine.name()),
  )
}

///|
async test "a process for another processor knows the machine on Windows" {
  let machine = this_machine(
    Windows,
    Map([("Processor_Architecture", "x86"), ("PROCESSOR_ARCHITEW6432", "AMD64")]),
  )
  assert_eq(machine, @desktop.Machine(Windows, "AMD64"))
}

///|
async test "the shortcut on Windows starts the program" {
  guard platform is Windows else { return }
  with_base(base => {
    let env_vars = @env.get_env_vars()
    let folder = join(base, "it's a menu")
    let target = join(base, "a & b/$app.exe")
    write(target, "1")
    @fs.mkdir(folder)
    for _ in 0..<2 {
      write_shortcut("Mission Control (dev)", target, env_vars, folder~)
    }
    assert_eq(@fs.readdir(folder), ["Mission Control (dev).lnk"])
    let (code, out) = @process.collect_stdout(
      "\{system_root(env_vars)}\\System32\\WindowsPowerShell\\v1.0\\powershell.exe",
      [
        "-NoProfile", "-NonInteractive", "-Command", "[Console]::OutputEncoding = [Text.Encoding]::UTF8; $link = (New-Object -ComObject WScript.Shell).CreateShortcut($env:MC_LINK); $link.TargetPath; $link.IconLocation",
      ],
      extra_env={ "MC_LINK": join(folder, "Mission Control (dev).lnk") },
      no_console_window=true,
    )
    assert_eq(code, 0)
    assert_eq(
      out.text().split("\n").map(line => line.trim().to_owned()).collect(),
      [target, "\{target},0", ""],
    )
  })
}

///|
async test "the log has the steps of an installation" {
  with_base(base => {
    let built = build(base, "1.0.0")
    let memory = @logging.MemoryLogger::new()
    let provider = provider_of(base, built.source(), logger=memory)
    provider.install(instance("desk-test"), built.release(), report=_ => ())
    |> ignore
    let lines = memory
      .events()
      .filter(event => event.level >= Information)
      .map(event => event.to_line())
    assert_eq(lines, [
      "[INF] Getting the archive app.tar.gz with \{built.files.app.size()} bytes",
      "[INF] Getting the archive engine.tar.gz with \{built.files.engine.size()} bytes",
      "[INF] The new app is complete and gets its place",
      "[INF] The app 1.0.0 is in its place",
    ])
  })
}

///|
async test "the log says that an engine is not complete" {
  with_base(base => {
    let built = build(base, "1.0.0")
    install(base, "desk-test", built) |> ignore
    // On Linux, the app has a link to the folder of its engine.
    let engine = if platform is Linux { "engine/" } else { "" }
    @fs.remove(file_in(base, "desk-test", engine + "cef/bin/lib.bin"))
    let memory = @logging.MemoryLogger::new()
    let provider = provider_of(base, built.source(), logger=memory)
    provider.install(instance("desk-test"), built.release(), report=_ => ())
    |> ignore
    let warnings = memory
      .events()
      .filter(event => event.level >= Warning)
      .map(event => event.to_line())
    assert_eq(warnings, [
      "[WRN] The engine cef-1 is not complete, so a new one replaces it",
    ])
  })
}

///|
async test "FolderSource refuses a fast-track channel list when installing stable" {
  with_base(base => {
    let dir = join(base, "channel-release")
    @fs.mkdir(dir)
    let sha = "2".repeat(40)
    let list_json =
      $|{"format":1,"channel":"insiders","version":"0.19.0",
      $|"latest":{"tag":"insiders-42","number":42,"version":"0.19.0","commit":"\{sha}","status":"good","failed_checks":[],"not_checked":[]},
      $|"platforms":{}}
    write(join(dir, @desktop.release_list_file), list_json)
    let source = FolderSource(@core.FolderPath(dir, platform))
    let provider = provider_of(base, source)
    let newest_err = failure_of(() => provider.available(Newest) |> ignore)
    assert_true(newest_err is Some(FromSource(BadRelease(WrongList(_), ..))))
    let exact_err = failure_of(() => {
      provider.available(Exact(version("0.19.0"))) |> ignore
    })
    assert_true(exact_err is Some(FromSource(BadRelease(WrongList(_), ..))))
  })
}

///|
async test "install rejects a fast-track release without files when the channel advanced to another build" {
  with_base(base => {
    let dir = join(base, "channel-advanced")
    @fs.mkdir(dir)
    let sha42 = "2".repeat(40)
    let sha43 = "3".repeat(40)
    let sum = "a".repeat(64)
    let plat = match machine.app() {
      Some(p) => p.name()
      None => return
    }
    let list_json =
      $|{"format":1,"channel":"insiders","version":"0.19.0",
      $|"latest":{"tag":"insiders-43","number":43,"version":"0.19.0","commit":"\{sha43}","status":"good","failed_checks":[],"not_checked":[]},
      $|"platforms":{"\{plat}":{"tag":"insiders-43","number":43,"version":"0.19.0","commit":"\{sha43}","not_checked":[],
      $|"app":{"file":"app.tar.gz","size":10,"sha256":"\{sum}"},
      $|"engine":{"id":"cef-1","file":"eng.tar.gz","size":20,"sha256":"\{sum}"}}}}
    write(join(dir, @desktop.release_list_file), list_json)
    let source = FolderSource(@core.FolderPath(dir, platform))
    let provider = provider_of(base, source)
    let stale_release = @desktop.DesktopRelease::fast_track(
      version("0.19.0"),
      {
        build: @contracts.FastBuildIdentity(Insiders, 42L, sha42),
        not_checked: [],
        newer_not_ready: None,
        latest_failed: None,
      },
      files=None,
    )
    let err = failure_of(() => {
      provider.install(instance("insiders"), stale_release, report=_ => ())
      |> ignore
    })
    guard err is Some(FromSource(NoRelease(Channel(Insiders), source~))) else {
      fail("expected mismatched channel build refusal")
    }
    assert_true(source.contains("expected insiders-42, found insiders-43"))
  })
}
