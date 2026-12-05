///|
let user_file : String = "/home/ana/.config/mission-control/mission-control.yaml"

///|
/// A host in `/w` with the file of the user `ana`, and with other files.
fn ana_host(
  text : String,
  files~ : Array[(String, String)] = [],
  env_vars~ : Array[(String, String)] = [],
) -> @command.Host {
  let start : Array[(String, String)] = [
    (user_file[1:].to_owned(), text),
    ("w/a.md", ""),
  ]
  {
    ..host(files=[..start, ..files]),
    env_vars: Map([("HOME", "/home/ana"), ..env_vars]),
  }
}

///|
/// Runs a command of the desktop app with this provider. It gives the standard output, the
/// standard error and the exit code.
async fn FakeProvider::run_at(
  self : FakeProvider,
  args : Array[String],
  host : @command.Host,
) -> (Array[String], Array[String], Int32) {
  let outcome = @command.execute(["desktop", ..args], {
    ..host,
    desktop_app: (source, _) => {
      self.sources.push(source)
      self
    },
  })
  (stdout(outcome), stderr(outcome), outcome.exit.to_int())
}

///|
async test "config show has the settings that the commands use" {
  let host = ana_host(
    (
      #|download:
      #|  proxy: http://proxy.example.com:8080
      #|  proxy_login: { env: MY_LOGIN }
      #|
    ),
    files=[
      (
        "w/mission-control.yaml",
        (
          #|kb: { use: [openspec] }
          #|desktop: { source: "https://evil.example.com" }
          #|
        ),
      ),
    ],
    env_vars=[("MY_LOGIN", "ana:secret")],
  )
  let outcome = @command.execute(["config", "show"], host)
  assert_eq(stdout(outcome), [
    "kb.use = [\"openspec\"]  (/w/mission-control.yaml)",
    "download.proxy = \"http://proxy.example.com:8080\"  (\{user_file})",
    "download.proxy_login = {\"env\":\"MY_LOGIN\"}  (\{user_file})",
  ])
  assert_eq(stderr(outcome), [
    "Warning: `desktop.source` has no effect in a file of a project. Put it into \{user_file}. (/w/mission-control.yaml)",
  ])
  assert_eq(outcome.exit.to_int(), 0)
}

///|
async test "config show does not print a wrong value" {
  let host = ana_host(
    "download: { proxy: 'http://ana:secret@proxy:1' }\ndesktop: { version: 0.6.0 }\n",
  )
  for format in ["text", "jsonl"] {
    let outcome = @command.execute(["config", "show", "--format", format], host)
    let all = [..stdout(outcome), ..stderr(outcome)].join("\n")
    assert_true(all.contains("desktop.version"))
    assert_true(all.contains("`download.proxy` has a wrong value."))
    assert_true(all.contains("`download.proxy_login`"))
    assert_true(all.contains(user_file))
    assert_eq(all.contains("secret"), false)
    assert_eq(outcome.exit.to_int(), 1)
  }
}

///|
async test "desktop install uses the settings of the user only" {
  let host = ana_host(
    (
      #|download: { proxy: "http://proxy:1", ca_file: /etc/ssl/a.pem, prxy: x }
      #|desktop: { source: "https://mirror.example.com/m" }
      #|
    ),
    files=[
      (
        "w/mission-control.yaml", "desktop: { source: 'https://evil.example.com' }\n",
      ),
    ],
  )
  for args in [["install"], ["update"]] {
    let fake = provider(apps=Map([(name, Some("0.7.0"))]))
    let (_, err, code) = fake.run_at(args, host)
    assert_eq(fake.sources, [
      Releases({
        proxy: @desktop.ProxyRules(
          Use(@desktop.ProxyAddress::parse("http://proxy:1")),
          Map([]),
        ),
        ca_file: Some(@core.FolderPath("/etc/ssl/a.pem", Linux)),
        site: Mirror(
          @desktop.SourceAddress::parse("https://mirror.example.com/m"),
        ),
      }),
    ])
    assert_eq(err, [
      "Warning: `download.prxy` is not a setting. (\{user_file})",
      "Warning: `desktop.source` has no effect in a file of a project. Put it into \{user_file}. (/w/mission-control.yaml)",
    ])
    assert_eq(code, 0)
  }
}

///|
async test "a wrong setting stops a download and no other installation" {
  let host = ana_host("desktop: { version: new }\ndownload: { proxy: ftp }\n")
  for args in [["install"], ["install", "--version", "0.6.0"], ["update"]] {
    let fake = provider(apps=Map([(name, Some("0.7.0"))]))
    let (out, err, code) = fake.run_at(args, host)
    assert_eq(out, [])
    assert_eq(err, [
      "mission-control: `download.proxy` has a wrong value. 'ftp' is not the address of a proxy, such as http://proxy.example.com:8080. (\{user_file})\n`desktop.version` has a wrong value. 'new' is not a version, such as 0.6.0. (\{user_file})",
    ])
    assert_eq(code, 1)
    assert_eq(fake.sources.length(), 0)
  }
  // A folder needs no settings for a download.
  let (_, _, code) = provider().run_at(["install", "--from", "/r"], host)
  assert_eq(code, 0)
}

///|
async test "a wrong proxy variable stops a download" {
  let host = ana_host("", env_vars=[("ALL_PROXY", "socks5://ana:secret@p:1")])
  let fake = provider()
  let (_, err, code) = fake.run_at(["install"], host)
  assert_eq(err, [
    "mission-control: The environment variable ALL_PROXY has a wrong proxy. socks5://p:1 is not an HTTP proxy. The address of a proxy starts with http:// or https://.",
  ])
  assert_eq(code, 1)
  assert_eq(fake.sources.length(), 0)
}

///|
async test "desktop.version is the newest release" {
  let host = ana_host("desktop: { version: 0.6.0 }\n")
  let cases = [
    (
      "0.5.1",
      ["update"],
      "Updated Mission Control from 0.5.1 to 0.6.0 for the instance \{name}.",
    ),
    (
      "0.6.0",
      ["update"],
      "Mission Control 0.6.0 is the version in `desktop.version`.",
    ),
    (
      "0.7.0",
      ["update"],
      "Mission Control 0.7.0 is newer than 0.6.0, the version in `desktop.version`.",
    ),
    // The option wins over the setting.
    (
      "0.6.0",
      ["install", "--version", "0.7.0"],
      "Updated Mission Control from 0.6.0 to 0.7.0 for the instance \{name}.",
    ),
  ]
  for item in cases {
    let (installed, args, text) = item
    let fake = provider(apps=Map([(name, Some(installed))]))
    let (out, _, code) = fake.run_at(args, host)
    assert_eq(out, [text])
    assert_eq(code, 0)
  }
  let (out, _, _) = provider().run_at(["install"], host)
  assert_eq(out, ["Installed Mission Control 0.6.0 for the instance \{name}."])
  let fake = provider(apps=Map([(name, Some("0.5.1"))]))
  let (_, err, _) = fake.run_at(["install"], host)
  assert_eq(err, [
    "The version in `desktop.version` is 0.6.0. To install it: mission-control desktop update",
  ])
}

///|
async test "config show prefers TOML over YAML and suggests mission-control.toml when no user file exists" {
  let h : @command.Host = {
    ..host(files=[
      (
        "w/mission-control.yaml", "kb: { severity: { concept-missing-title: warn } }\n",
      ),
      (
        "w/mission-control.toml", "[kb.severity]\nconcept-missing-title = \"error\"\n[desktop]\nsource = \"https://evil.example.com\"\n",
      ),
      ("w/a.md", ""),
    ]),
    env_vars: Map([("HOME", "/home/ana")]),
  }
  let outcome = @command.execute(["config", "show"], h)
  assert_eq(outcome.exit.to_int(), 0)
  assert_eq(stdout(outcome), [
    "kb.severity.concept-missing-title = \"error\"  (/w/mission-control.toml)",
  ])
  assert_eq(stderr(outcome), [
    "Warning: `desktop.source` has no effect in a file of a project. Put it into /home/ana/.config/mission-control/mission-control.toml. (/w/mission-control.toml)",
  ])
}
