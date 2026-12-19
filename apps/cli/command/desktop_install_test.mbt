///|
/// A provider in memory. A release has the version and no archives.
priv struct FakeProvider {
  /// The installed apps: the instance, and the version or no version.
  apps : Map[String, String?]
  /// Fast-track build identities recorded per instance.
  builds : Map[String, @contracts.FastBuildIdentity]
  releases : Array[String]
  /// Available fast-track release per channel.
  channel_releases : Map[@contracts.FastTrackChannel, @desktop.DesktopRelease]
  /// What each action that changes or reads something gives instead.
  refusal : @desktop.ProviderError?
  calls : Array[String]
  sources : Array[@command.AppSource]
}

///|
fn provider(
  apps~ : Map[String, String?] = Map([]),
  builds~ : Map[String, @contracts.FastBuildIdentity] = Map([]),
  releases~ : Array[String] = ["0.6.0", "0.7.0"],
  channel_releases~ : Map[@contracts.FastTrackChannel, @desktop.DesktopRelease] = Map([],
  ),
  refusal? : @desktop.ProviderError,
) -> FakeProvider {
  { apps, builds, releases, channel_releases, refusal, calls: [], sources: [], }
}

///|
fn version_of(text : String) -> @contracts.Version {
  @contracts.Version::Version(text) catch {
    _ => panic()
  }
}

///|
fn FakeProvider::app(
  self : FakeProvider,
  instance : @app.InstanceName,
) -> @desktop.InstalledApp? {
  let name = instance.to_string()
  self.apps
  .get(name)
  .map(version => {
    instance,
    version: version.map(version_of),
    build: self.builds.get(name),
    program: @core.FolderPath("/apps/\{name}", Linux) catch {
      _ => panic()
    },
  })
}

///|
impl @desktop.DesktopProvider for FakeProvider with fn installed(self, instance) {
  self.app(instance)
}

///|
impl @desktop.DesktopProvider for FakeProvider with fn available(self, choice) {
  if self.refusal is Some(FromSource(_) | NoAppForMachine(_) as error) {
    raise error
  }
  self.calls.push("available")
  match choice {
    Channel(ch) => {
      guard self.channel_releases.get(ch) is Some(rel) else {
        raise FromSource(NoRelease(choice, source="The test"))
      }
      rel
    }
    Newest => {
      guard self.releases.last() is Some(version) else {
        raise FromSource(NoRelease(choice, source="The test"))
      }
      @desktop.DesktopRelease::stable(version_of(version))
    }
    Exact(version) => {
      guard self.releases.iter().find_first(text => text == version.to_string())
        is Some(ver) else {
        raise FromSource(NoRelease(choice, source="The test"))
      }
      @desktop.DesktopRelease::stable(version_of(ver))
    }
  }
}

///|
impl @desktop.DesktopProvider for FakeProvider with fn install(
  self,
  instance,
  release,
  report~,
) {
  if self.refusal is Some(error) && !(error is WrongArchive(_)) {
    raise error
  }
  let name = instance.to_string()
  let version = release.version.to_string()
  let label = match release.build() {
    Some(fast) => fast.tag()
    None => version
  }
  self.calls.push("install \{name} \{label}")
  let archive = @desktop.ArchiveFile(
    @desktop.FileName("app.tar.gz"),
    3_100_000.0,
    @desktop.Sha256("0".repeat(64)),
  ) catch {
    _ => panic()
  }
  report(ArchiveStarted(archive))
  let mut part = @desktop.ReceivedPart(archive)
  async fn receive(count : Int32) -> Unit noraise {
    guard part.add(Bytes::make(count, b'a')) is Some(next) else { panic() }
    part = next
    report(ArchiveProgress(part))
  }

  receive(1_000_000)
  receive(1)
  if self.refusal is Some(error) {
    raise error
  }
  receive(2_099_999)
  report(Replacing)
  report(Incomplete("The entry in the menu is not complete."))
  report(Installed(release.version))
  self.apps[name] = Some(version)
  match release.build() {
    Some(fast) => self.builds[name] = fast
    None => self.builds.remove(name)
  }
  guard self.app(instance) is Some(app) else { panic() }
  app
}

///|
/// Runs a command with this provider. `lines` are the lines that came during the command,
/// and then the ones of its end.
async fn FakeProvider::run(
  self : FakeProvider,
  args : Array[String],
) -> (Array[String], Array[String], Int32) {
  let fake = launcher()
  let outcome = @command.execute(["desktop", ..args], {
    ..fake.host(working_dir="/w"),
    desktop_app: (source, _) => {
      self.sources.push(source)
      self
    },
  })
  assert_eq(fake.calls, [])
  let early = fake.written.filter_map(line => {
    match line {
      Stderr(text) => Some(text)
      StderrText(_) | Stdout(_) | StdoutText(_) => None
    }
  })
  (stdout(outcome), [..early, ..stderr(outcome)], outcome.exit.to_int())
}

///|
let name : String = channel.to_string()

///|
/// What an installation writes while it runs.
let steps : Array[String] = [
  "Getting app.tar.gz (3 MB)...", "The entry in the menu is not complete.",
]

///|
/// The hint when the app is newer than this program.
fn newer(version : String) -> String {
  "The app has the version \{version}, and this command has the version \{own}. They work together."
}

///|
async test "desktop install installs the newest release" {
  let fake = provider(releases=["98.0.0", "99.0.0"])
  let (out, err, code) = fake.run(["install"])
  assert_eq(out, ["Installed Mission Control 99.0.0 for the instance \{name}."])
  assert_eq(
    err,
    [..steps, newer("99.0.0"), "To open it: mission-control desktop"],
  )
  assert_eq(code, 0)
  assert_eq(fake.calls, ["available", "install \{name} 99.0.0"])
  let proxy = @desktop.ProxyRules(FromVariables, Map([]))
  assert_eq(fake.sources, [Releases({ proxy, ca_file: None, site: GitHub, })])
}

///|
async test "desktop install changes no app that is there" {
  let cases = [
    (
      Some("0.6.0"),
      "Mission Control 0.6.0 is already installed for the instance \{name}.",
      [
        "The newest version is 0.7.0. To install it: mission-control desktop update",
      ],
    ),
    (
      None,
      "Mission Control without a version is already installed for the instance \{name}.",
      [
        "The newest version is 0.7.0. To install it: mission-control desktop update",
      ],
    ),
    (
      Some("0.7.0"),
      "Mission Control 0.7.0 is already installed for the instance \{name}.",
      [],
    ),
  ]
  for item in cases {
    let (version, text, hints) = item
    let fake = provider(apps=Map([(name, version)]))
    assert_eq(fake.run(["install"]), ([text], hints, 0))
    assert_eq(fake.calls, ["available"])
  }
  // The user has an app, so a source that does not answer is no failure.
  let fake = provider(
    apps=Map([(name, Some("0.6.0"))]),
    refusal=FromSource(NotReceived("no network")),
  )
  assert_eq(
    fake.run(["install"]),
    (
      ["Mission Control 0.6.0 is already installed for the instance \{name}."],
      [],
      0,
    ),
  )
}

///|
async test "desktop update and upgrade replace an older app" {
  for verb in ["update", "upgrade"] {
    let fake = provider(apps=Map([(name, Some("98.0.0"))]), releases=[
      "98.0.0", "99.0.0",
    ])
    let (out, err, code) = fake.run([verb])
    assert_eq(out, [
      "Updated Mission Control from 98.0.0 to 99.0.0 for the instance \{name}.",
    ])
    assert_eq(
      err,
      [..steps, newer("99.0.0"), "To open it: mission-control desktop"],
    )
    assert_eq(code, 0)
    assert_eq(fake.calls, ["available", "install \{name} 99.0.0"])
    // The second run has nothing to do.
    assert_eq(
      fake.run([verb]),
      (["Mission Control 99.0.0 is the newest version."], [], 0),
    )
    assert_eq(fake.calls.length(), 3)
  }
}

///|
async test "desktop update replaces an app that does not say its version" {
  let fake = provider(apps=Map([(name, None)]))
  let (out, _, code) = fake.run(["update"])
  assert_eq(out, ["Installed Mission Control 0.7.0 for the instance \{name}."])
  assert_eq(code, 0)
}

///|
async test "desktop update without an app names desktop install" {
  let fake = provider(apps={ "other": Some("0.6.0") })
  assert_eq(
    fake.run(["update"]),
    (
      [],
      [
        "mission-control: No desktop app is installed for the instance \{name}.",
        "To install it: mission-control desktop install",
      ],
      1,
    ),
  )
  let (_, err, _) = fake.run(["update", "--instance", "review-42"])
  assert_eq(
    err[1],
    "To install it: mission-control desktop install --instance review-42",
  )
  assert_eq(fake.calls, [])
}

///|
async test "desktop install takes an older version" {
  let fake = provider(apps=Map([(name, Some("0.7.0"))]))
  let (out, _, code) = fake.run(["install", "--version", "0.6.0"])
  assert_eq(out, [
    "Updated Mission Control from 0.7.0 to 0.6.0 for the instance \{name}.",
  ])
  assert_eq(code, 0)
  // It is there now.
  assert_eq(
    fake.run(["install", "--version", "0.6.0"]),
    (["Mission Control 0.6.0 is installed."], [], 0),
  )
  assert_eq(
    fake.run(["install", "--version", "0.5.9"]),
    (
      [],
      ["mission-control: The test has no desktop app of the version 0.5.9."],
      1,
    ),
  )
  let (_, err, code) = fake.run(["install", "--version", "new"])
  assert_true(err[0].contains("'new'"))
  assert_eq(code, 2)
}

///|
async test "desktop install takes a folder, also when an app is there" {
  let fake = provider(apps=Map([(name, Some("0.7.0"))]))
  let (out, _, code) = fake.run(["install", "--from", "../release"])
  assert_eq(out, ["Installed Mission Control 0.7.0 for the instance \{name}."])
  assert_eq(code, 0)
  let folder = @core.FolderPath("/release", Linux)
  assert_eq(fake.sources, [InFolder(folder)])
}

///|
async test "an app is for one instance" {
  let fake = provider(apps=Map([(name, Some("0.6.0"))]))
  let (out, err, _) = fake.run([
    "install", "--instance", "review-42", "--version", "0.7.0",
  ])
  assert_eq(out, ["Installed Mission Control 0.7.0 for the instance review-42."])
  assert_eq(
    err.last(),
    Some("To open it: mission-control desktop --instance review-42"),
  )
  assert_eq(
    fake.apps,
    Map([(name, Some("0.6.0")), ("review-42", Some("0.7.0"))]),
  )
}

///|
async test "a failure of a provider has its text and the exit code 1" {
  let folder = @core.FolderPath("/apps/x", Linux)
  let failures : Array[@desktop.ProviderError] = [
    NoAppForMachine("linux-arm64"),
    FromSource(NotReceived("app.tar.gz did not come. The network ended.")),
    WrongArchive(@desktop.FileName("app.tar.gz")),
    AppRuns(folder~),
    OtherRun(channel),
    Failed("The disk is full."),
  ]
  for failure in failures {
    let fake = provider(apps=Map([(name, Some("0.6.0"))]), refusal=failure)
    let started = if failure is WrongArchive(_) { [steps[0]] } else { [] }
    assert_eq(
      fake.run(["update"]),
      ([], [..started, "mission-control: \{failure.message()}"], 1),
    )
    assert_eq(fake.apps, Map([(name, Some("0.6.0"))]))
  }
  let text = @desktop.ProviderError::AppRuns(folder~).message()
  assert_true(text.contains("mission-control status"))
  assert_true(text.contains("mission-control stop"))
  let text = @desktop.ProviderError::NoAppForMachine("linux-arm64").message()
  assert_true(text.contains("linux-arm64"))
  assert_true(text.contains("mission-control web"))
}

///|
async test "desktop install and update write one record" {
  let fake = provider()
  let (out, _, _) = fake.run([
    "install", "--version", "0.6.0", "--format", "jsonl",
  ])
  assert_eq(out, [
    "{\"v\":\"0.1.0\",\"desktop.installed\":{\"instance\":\"\{name}\",\"version\":\"0.6.0\",\"program\":\"/apps/\{name}\",\"changed\":true}}",
  ])
  let (out, _, _) = fake.run(["update", "--format", "jsonl"])
  assert_eq(out, [
    "{\"v\":\"0.1.0\",\"desktop.installed\":{\"instance\":\"\{name}\",\"version\":\"0.7.0\",\"program\":\"/apps/\{name}\",\"changed\":true,\"replaced\":\"0.6.0\"}}",
  ])
  let (out, _, _) = fake.run(["update", "--format", "jsonl"])
  assert_eq(out, [
    "{\"v\":\"0.1.0\",\"desktop.installed\":{\"instance\":\"\{name}\",\"version\":\"0.7.0\",\"program\":\"/apps/\{name}\",\"changed\":false}}",
  ])
}

///|
async test "an archive has one line that changes in a terminal" {
  let error : @desktop.ProviderError = WrongArchive(
    @desktop.FileName("app.tar.gz"),
  )
  let start = [
    "Getting app.tar.gz: 0 of 3 MB", "\rGetting app.tar.gz: 1 of 3 MB",
  ]
  for
    item in [
      (
        provider(),
        [
          ..start, "\rGetting app.tar.gz: 3 of 3 MB\n", "The entry in the menu is not complete.\n",
        ],
      ),
      // The error gets its own line.
      (provider(refusal=error), [..start, "\n"]),
    ] {
    let fake = launcher()
    @command.execute(["desktop", "install"], {
      ..fake.host(working_dir="/w"),
      desktop_app: (_, _) => item.0,
      stderr_is_terminal: true,
      extension_host: None,
      workspace_files: @command.MemoryFiles::new(),
      repo_setup: @command.NoopRepoSetupHost::{ },
    })
    |> ignore
    assert_eq(
      fake.written.map(line => {
        match line {
          Stderr(text) => "\{text}\n"
          StderrText(text) => text
          Stdout(_) | StdoutText(_) => fail("a line of the standard output")
        }
      }),
      item.1,
    )
  }
}

///|
async test "desktop install and update support fast-track channels, missing platforms, rollback, and conflict rejection" {
  let sha41 = "1".repeat(40)
  let sha42 = "2".repeat(40)
  let sha43 = "3".repeat(40)
  let b41 = @contracts.FastBuildIdentity(Insiders, 41L, sha41)
  let b42 = @contracts.FastBuildIdentity(Insiders, 42L, sha42)
  let b43 = @contracts.FastBuildIdentity(Insiders, 43L, sha43)
  let rel42 = @desktop.DesktopRelease::fast_track(version_of("0.19.0"), {
    build: b42,
    not_checked: ["Smoke tests (macOS)", "macOS arm64"],
    newer_not_ready: None,
    latest_failed: None,
  })
  // 1. Insiders next to stable: stable app stays untouched, insiders installed into instance `insiders`.
  let p = provider(
    apps={ "stable": Some("0.19.0") },
    channel_releases=Map([(Insiders, rel42)]),
  )
  let (out, err, code) = p.run(["install", "--channel", "insiders"])
  assert_eq(code, 0)
  assert_true(
    out[0].contains(
      "Installed Mission Control insiders-42 (0.19.0) for the instance insiders.",
    ),
  )
  assert_true(err.iter().any(l => l.contains("Build: insiders-42")))
  assert_true(err.iter().any(l => l.contains("shared workspace files")))
  assert_true(
    err
    .iter()
    .any(l => l.contains("Not checked: Smoke tests (macOS), macOS arm64")),
  )
  assert_eq(p.apps.get("stable"), Some(Some("0.19.0")))
  assert_eq(p.builds.get("insiders"), Some(b42))

  // 2. Reject conflicting stable instance and conflicting `--channel stable` on insiders instance.
  let (_, err_conflict, code_conflict) = p.run([
    "install", "--channel", "insiders", "--instance", "stable",
  ])
  assert_eq(code_conflict, 1)
  assert_true(err_conflict[0].contains("cannot use the stable instance"))
  let (_, err_stable_mismatch, code_stable_mismatch) = p.run([
    "update", "--channel", "stable", "--instance", "insiders",
  ])
  assert_eq(code_stable_mismatch, 1)
  assert_true(
    err_stable_mismatch[0].contains(
      "The instance insiders has channel insiders, not stable.",
    ),
  )

  // 3. Newer build of the same version (insiders-42 -> insiders-43, both 0.19.0).
  p.channel_releases[Insiders] = @desktop.DesktopRelease::fast_track(
    version_of("0.19.0"),
    { build: b43, not_checked: [], newer_not_ready: None, latest_failed: None, },
  )
  let (out_up, _, code_up) = p.run(["update", "--instance", "insiders"])
  assert_eq(code_up, 0)
  assert_true(
    out_up[0].contains(
      "Updated Mission Control from insiders-42 to insiders-43",
    ),
  )
  assert_eq(p.builds.get("insiders"), Some(b43))

  // 4. Rollback to a lower good build after late failure (insiders-43 fails -> rollback to insiders-41).
  p.channel_releases[Insiders] = @desktop.DesktopRelease::fast_track(
    version_of("0.19.0"),
    {
      build: b41,
      not_checked: [],
      newer_not_ready: None,
      latest_failed: Some((b43, ["Smoke tests (Windows)"])),
    },
  )
  let (out_rb, err_rb, code_rb) = p.run(["update", "--channel", "insiders"])
  assert_eq(code_rb, 0)
  assert_true(
    out_rb[0].contains(
      "Rolled back Mission Control from insiders-43 to insiders-41",
    ),
  )
  assert_true(
    err_rb
    .iter()
    .any(l => l.contains("insiders-43 failed checks (Smoke tests (Windows))")),
  )
  assert_eq(p.builds.get("insiders"), Some(b41))

  // 5. Platform that is not ready: insiders-42 lacks platform, installs insiders-41 and explains why.
  let p_mac = provider(
    channel_releases=Map([
      (
        Insiders,
        @desktop.DesktopRelease::fast_track(version_of("0.19.0"), {
          build: b41,
          not_checked: [],
          newer_not_ready: Some(b42),
          latest_failed: None,
        }),
      ),
    ]),
  )
  let (out_mac, err_mac, code_mac) = p_mac.run([
    "install", "--channel", "insiders",
  ])
  assert_eq(code_mac, 0)
  assert_true(out_mac[0].contains("Installed Mission Control insiders-41"))
  assert_true(
    err_mac
    .iter()
    .any(l => l.contains("insiders-42 is not ready for this platform")),
  )

  // 6. Channel without a build (dev) says so and changes nothing.
  let p_dev = provider()
  let (_, err_dev, code_dev) = p_dev.run(["install", "--channel", "dev"])
  assert_eq(code_dev, 1)
  assert_true(err_dev[0].contains("The channel dev has no build"))
  assert_eq(p_dev.apps.length(), 0)

  // 7. Update with no option for stable app looks only at stable releases,
  // and explicit `--channel stable` targets the `stable` instance.
  let p_stable = provider(
    apps={ "stable": Some("0.6.0") },
    releases=["0.6.0", "0.7.0"],
    channel_releases=Map([(Insiders, rel42)]),
  )
  let (out_st, _, code_st) = p_stable.run(["update", "--instance", "stable"])
  assert_eq(code_st, 0)
  assert_true(out_st[0].contains("Updated Mission Control from 0.6.0 to 0.7.0"))
  assert_eq(p_stable.builds.get("stable"), None)
  let p_stable_fresh = provider(
    releases=["0.7.0"],
    channel_releases=Map([(Insiders, rel42)]),
  )
  let (out_st2, _, code_st2) = p_stable_fresh.run([
    "install", "--channel", "stable",
  ])
  assert_eq(code_st2, 0)
  assert_true(
    out_st2[0].contains(
      "Installed Mission Control 0.7.0 for the instance stable.",
    ),
  )
  assert_eq(p_stable_fresh.apps.get("stable"), Some(Some("0.7.0")))
}
