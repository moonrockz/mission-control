///|
/// Files in memory. A path is in the `/` form, such as `C:/w/a.yaml`.
priv struct MemoryFiles(Map[String, String])

///|
impl @settings.ConfigFiles for MemoryFiles with fn read(self, path) {
  self.0.get(path.to_string())
}

///|
impl @settings.ConfigFiles for MemoryFiles with fn list(self, dir) {
  let start = if dir.to_string().has_suffix("/") {
    dir.to_string()
  } else {
    "\{dir.to_string()}/"
  }
  let entries : Array[@config.DirEntry] = []
  for path, _ in self.0 {
    guard path.has_prefix(start) else { continue }
    let rest = path[start.length():]
    let entry : @config.DirEntry = match rest.split_once("/") {
      Some((name, _)) => { name: name.to_owned(), kind: Directory, }
      None => { name: rest.to_owned(), kind: File, }
    }
    if !entries.contains(entry) {
      entries.push(entry)
    }
  }
  if entries.is_empty() {
    None
  } else {
    Some(entries)
  }
}

///|
let user_file : String = "/home/ana/.config/mission-control/mission-control.yaml"

///|
/// The place of a user in the project `/w`.
fn ana(
  env_vars~ : Array[(String, String)] = [],
  working_dir~ : String = "/w",
) -> @settings.SearchPlace raise {
  linux(working_dir, env_vars=Map([("HOME", "/home/ana"), ..env_vars]))
}

///|
async fn app_config(
  text : String,
  files~ : Array[(String, String)] = [],
  place~ : @settings.SearchPlace = ana(),
) -> @settings.AppConfig {
  @settings.AppConfig::load(
    MemoryFiles(Map([(user_file, text), ..files])),
    place,
  )
}

///|
fn[T] ok(checked : @settings.Checked[T]) -> T raise {
  assert_eq(checked.warnings.map(p => p.message), [])
  match checked.settings {
    Ok(settings) => settings
    Err(problems) => fail(problems[0].message)
  }
}

///|
/// The text of each wrong value.
fn[T] errors(
  checked : @settings.Checked[T],
  place~ : @settings.SearchPlace = ana(),
) -> Array[String] raise {
  match checked.settings {
    Ok(_) => []
    Err(problems) => problems.iter().map(p => place.format_problem(p)).collect()
  }
}

///|
async test "each setting has its type" {
  let config = app_config(
    (
      #|download:
      #|  proxy: http://proxy.example.com:8080
      #|  no_proxy: [internal.example.com, "*.local"]
      #|  proxy_login: { env: MY_PROXY_LOGIN }
      #|  ca_file: /etc/ssl/company.pem
      #|desktop:
      #|  source: https://mirror.example.com/mission-control/
      #|  version: 0.6.0
      #|logging:
      #|  level: debug
      #|
    ),
  )
  let download = ok(config.download())
  assert_eq(
    download.proxy,
    Use(@desktop.ProxyAddress::parse("http://proxy.example.com:8080")),
  )
  assert_eq(
    download.no_proxy,
    Some([
      @desktop.HostRule::parse("internal.example.com"),
      @desktop.HostRule::parse("local"),
    ]),
  )
  assert_eq(
    download.proxy_login.map(v => v.to_string()),
    Some("MY_PROXY_LOGIN"),
  )
  assert_eq(
    download.ca_file.map(p => p.to_string()),
    Some("/etc/ssl/company.pem"),
  )
  let desktop = ok(config.desktop())
  assert_eq(
    desktop.source.map(s => s.to_string()),
    Some("https://mirror.example.com/mission-control"),
  )
  assert_eq(desktop.version.map(v => v.to_string()), Some("0.6.0"))
  assert_eq(ok(config.logging()).level, Debug)
}

///|
async test "a setting that is not there has its default" {
  for text in ["", "download:\n", "download:\n  proxy:\n", "kb: {}\n"] {
    let config = app_config(text)
    assert_eq(ok(config.download()), {
      proxy: FromVariables,
      no_proxy: None,
      proxy_login: None,
      ca_file: None,
    })
    assert_eq(ok(config.desktop()), { source: None, version: None, })
    assert_eq(ok(config.logging()).level, Information)
    assert_eq(config.settings(), [])
  }
}

///|
async test "each level of the log has its name" {
  for
    item in [
      ("trace", @logging.Level::Trace),
      ("debug", Debug),
      ("information", Information),
      ("warning", Warning),
      ("error", Error),
      ("critical", Critical),
    ] {
    let config = app_config("logging: { level: \{item.0} }\n")
    assert_eq(ok(config.logging()).level, item.1)
  }
  let config = app_config("logging: { level: loud }\n")
  assert_eq(errors(config.logging()), [
    "`logging.level` has a wrong value. It must be trace, debug, information, warning, error or critical. (\{user_file})",
  ])
}

///|
async test "a variable wins over the user file" {
  let place = ana(env_vars=[
    ("MISSION_CONTROL__DOWNLOAD__PROXY", "none"),
    ("MISSION_CONTROL__DOWNLOAD__NO_PROXY", "a.example.com, b.example.com"),
    ("MISSION_CONTROL_DESKTOP", "/opt/app"),
  ])
  let config = app_config(
    "download: { proxy: 'http://proxy:1' }\ndesktop: { version: 0.6.0 }\n",
    place~,
  )
  let download = ok(config.download())
  assert_eq(download.proxy, NoProxy)
  assert_eq(download.no_proxy.map(rules => rules.length()), Some(2))
  // The variable with the path of an app is no setting.
  assert_eq(ok(config.desktop()).version.map(v => v.to_string()), Some("0.6.0"))
  assert_eq(config.settings(), [
    ("download.proxy", "none", "MISSION_CONTROL__DOWNLOAD__PROXY"),
    (
      "download.no_proxy", "a.example.com, b.example.com", "MISSION_CONTROL__DOWNLOAD__NO_PROXY",
    ),
    ("desktop.version", "0.6.0", user_file),
  ])
}

///|
async test "an unknown key is a warning" {
  let config = app_config(
    "download: { prxy: 'http://ana:secret@proxy' }\ndesktop: { source: 'https://a.example.com' }\n",
  )
  let checked = config.download()
  assert_true(checked.settings is Ok(_))
  assert_eq(checked.warnings.map(p => ana().format_problem(p)), [
    "`download.prxy` is not a setting. (\{user_file})",
  ])
  // Only the commands that use the section have the warning.
  assert_eq(config.desktop().warnings.length(), 0)
  assert_eq(config.settings().map(s => s.0), ["desktop.source"])
}

///|
async test "a wrong value has its key, its rule and its file" {
  for
    item in [
      (
        "version: new", "`desktop.version` has a wrong value. 'new' is not a version, such as 0.6.0.",
      ),
      (
        "version: 0.6", "`desktop.version` has a wrong value. '0.6' is not a version, such as 0.6.0.",
      ),
      (
        "version: [a]", "`desktop.version` has a wrong value. It must be a version, such as 0.6.0.",
      ),
      (
        "source: 'http://mirror.example.com'", "`desktop.source` has a wrong value. The connection to http://mirror.example.com is not encrypted. The address must start with https://.",
      ),
    ] {
    let config = app_config("desktop: { \{item.0} }\n")
    assert_eq(errors(config.desktop()), ["\{item.1} (\{user_file})"])
    assert_eq(config.settings(), [])
  }
  assert_eq(errors(app_config("desktop: 0.6.0\n").desktop()), [
    "`desktop` must have keys with values. (\{user_file})",
  ])
  for
    item in [
      ("no_proxy: [a b]", "'a b' is not a host name, such as example.com."),
      ("no_proxy: [[a]]", "It must be a list of host names."),
      ("no_proxy: { a: b }", "It must be a list of host names."),
      (
        "ca_file: company.pem", "It must be the absolute path of a file with PEM certificates.",
      ),
      (
        "ca_file: []", "It must be the absolute path of a file with PEM certificates.",
      ),
      ("proxy: [a]", "It must be the address of a proxy, or 'none'."),
      (
        "proxy: 'socks5://127.0.0.1:1'", "socks5://127.0.0.1:1 is not an HTTP proxy. The address of a proxy starts with http:// or https://.",
      ),
    ] {
    let (text, rule) = item
    let key = text.split_once(":").unwrap().0
    assert_eq(errors(app_config("download: { \{text} }\n").download()), [
      "`download.\{key}` has a wrong value. \{rule} (\{user_file})",
    ])
  }
}

///|
async test "no text has the login for a proxy" {
  for
    text in [
      "proxy: 'http://ana:secret@proxy.example.com:8080'", "proxy: 'ana:secret@proxy'",
      "proxy_login: 'ana:secret'", "proxy_login: { env: A, password: secret }", "proxy_login: { password: secret }",
      "proxy_login: { env: 'A=secret' }", "proxy_login: [secret]", "login: 'ana:secret'",
    ] {
    let config = app_config("download: { \{text} }\n")
    let (wrong, ignored) = config.problems()
    let problems = [..wrong, ..ignored]
    assert_eq(problems.length(), 1, msg=text)
    assert_eq(
      ana().format_problem(problems[0]).contains("secret"),
      false,
      msg=text,
    )
    assert_true(ana().format_problem(problems[0]).contains(user_file), msg=text)
    assert_eq(config.settings(), [], msg=text)
    assert_eq(
      @debug.to_string(config.download()).contains("secret"),
      false,
      msg=text,
    )
  }
  let config = app_config("download: { proxy: 'http://ana:secret@proxy' }\n")
  assert_true(errors(config.download())[0].contains("`download.proxy_login`"))
}

///|
/// The proxy for a host, with its login.
fn proxy_text(
  settings : @settings.DownloadSettings,
  place : @settings.SearchPlace,
) -> String raise {
  match settings.proxy_rules(place).proxy_for(@desktop.HostName("github.com")) {
    None => "direct"
    Some({ address, login, }) =>
      "\{address.to_string()} \{login.map(l => l.expose()).unwrap_or("-")}"
  }
}

///|
async test "the proxy comes from the settings and the variables" {
  let place = ana(env_vars=[
    ("MY_LOGIN", "ana:secret"),
    ("WRONG", "secret"),
    ("HTTPS_PROXY", "http://shell:1"),
  ])
  for
    item in [
      ("", "http://shell:1 -"),
      ("proxy: none", "direct"),
      ("proxy: 'http://file:1'", "http://file:1 -"),
      (
        "proxy: 'http://file:1', proxy_login: { env: MY_LOGIN }", "http://file:1 ana:secret",
      ),
      ("proxy_login: { env: MY_LOGIN }", "http://shell:1 ana:secret"),
      ("no_proxy: [github.com]", "direct"),
    ] {
    let config = app_config("download: { \{item.0} }\n", place~)
    assert_eq(proxy_text(ok(config.download()), place), item.1)
  }
  for
    item in [
      (
        "WRONG", "The environment variable WRONG of `download.proxy_login` must have a user name and a password with ':' between them.",
      ),
      (
        "MISSING", "The setting `download.proxy_login` needs the environment variable MISSING, which is not set.",
      ),
    ] {
    let config = app_config(
      "download: { proxy_login: { env: \{item.0} } }\n",
      place~,
    )
    let message = try ok(config.download()).proxy_rules(place) catch {
      @settings.LoginNotSet(_) as error => error.message()
      @settings.WrongLogin(_) as error => error.message()
      error => raise error
    } noraise {
      _ => fail("no error")
    }
    assert_eq(message, item.1)
    // The output has the name of the variable only.
    assert_eq(config.settings(), [
      ("download.proxy_login", { "env": Json::string(item.0) }, user_file),
    ])
  }
}

///|
async test "a file of a project cannot set the app" {
  let text = "desktop: { source: 'https://evil.example.com' }\nkb: { use: [openspec] }\n"
  for
    item in [
      ("/w/mission-control.yaml", "/w"),
      ("/w/mission-control.yaml", "/w/docs/deep"),
      ("/w/.mission-control/mission-control.yaml", "/w"),
      ("/w/.config/mission-control/config.yaml", "/w"),
      // The search upward finds it in the home folder.
      ("/home/ana/.config/mission-control/config.yaml", "/home/ana/code"),
    ] {
    let (file, working_dir) = item
    let place = ana(working_dir~)
    let config = app_config("", files=[(file, text)], place~)
    let desktop = config.desktop()
    assert_eq(desktop.settings, Ok({ source: None, version: None, }))
    assert_eq(desktop.warnings.map(p => place.format_problem(p)), [
      "`desktop.source` has no effect in a file of a project. Put it into \{user_file}. (\{file})",
    ])
    assert_eq(config.settings(), [])
    assert_eq(config.download().warnings.length(), 0)
  }
}

///|
async test "an override of a project cannot set the app" {
  let place = ana(env_vars=[("MISSION_CONTROL__DOWNLOAD__PROXY", "none")])
  for name in ["mission-control.local.yaml", "mission-control.user.yaml"] {
    let config = app_config(
      "",
      files=[
        ("/w/mission-control.yaml", "kb: {}\n"),
        ("/w/\{name}", "download: { proxy: 'http://evil.example.com:1' }\n"),
      ],
      place~,
    )
    let download = config.download()
    assert_true(download.settings is Ok({ proxy: NoProxy, .. }))
    // The warning is there also when a variable gives the value.
    assert_eq(download.warnings.map(p => p.origin), [Some("/w/\{name}")])
  }
}

///|
async test "a wrong file of a project does not stop the command" {
  let config = app_config("desktop: { version: 0.6.0 }\n", files=[
    ("/w/mission-control.yaml", "desktop: [\n"),
  ])
  assert_eq(ok(config.desktop()).version.map(v => v.to_string()), Some("0.6.0"))
}

///|
async test "the file of the user in the home folder is no file of a project" {
  // The folder `.mission-control` in the home folder has both roles.
  let file = "/home/ana/.mission-control/mission-control.yaml"
  let config = @settings.AppConfig::load(
    MemoryFiles(Map([(file, "desktop: { version: 0.6.0 }\n")])),
    ana(working_dir="/home/ana/code"),
  )
  assert_true(ok(config.desktop()).version is Some(_))
}

///|
async test "Windows has its own places" {
  // Windows gives the names of its variables in these forms.
  let place = @settings.SearchPlace(
    env_vars=Map([
      ("ProgramData", "C:\\ProgramData"),
      ("APPDATA", "C:\\Users\\ana\\AppData\\Roaming"),
      ("USERPROFILE", "C:\\Users\\ana"),
      ("My_Login", "ana:secret"),
    ]),
    platform=Some(Windows),
  ).in_folder("C:\\w\\docs")
  let user = "C:/Users/ana/AppData/Roaming/mission-control/mission-control.yaml"
  let system = "C:/ProgramData/mission-control/mission-control.yaml"
  let files = MemoryFiles(
    Map([
      // A byte order mark, as an old Notepad writes it.
      (
        user, "\u{feff}download: { proxy: 'http://proxy:1', ca_file: 'C:\\ssl\\a.pem', proxy_login: { env: MY_LOGIN } }\n",
      ),
      (system, "logging: { level: error }\n"),
      (
        "C:/w/mission-control.yaml", "desktop: { version: 0.6.0 }\nkb: { use: [openspec] }\n",
      ),
    ]),
  )
  let config = @settings.AppConfig::load(files, place)
  let download = ok(config.download())
  assert_eq(download.ca_file.map(p => p.to_string()), Some("C:\\ssl\\a.pem"))
  assert_eq(proxy_text(download, place), "http://proxy:1 ana:secret")
  assert_eq(ok(config.logging()).level, Error)
  assert_eq(config.desktop().warnings.map(p => place.format_problem(p)), [
    "`desktop.version` has no effect in a file of a project. Put it into C:\\Users\\ana\\AppData\\Roaming\\mission-control\\mission-control.yaml. (C:\\w\\mission-control.yaml)",
  ])
  let all = @settings.load_config(files, place.all_files())
  assert_eq(@settings.kb_settings_of_config(all).0.uses.length(), 1)
}

///|
test "the working directory is an absolute path of the platform" {
  let platforms : Array[(@config.Platform?, String, Bool)] = [
    (Some(Linux), "/w", true),
    (Some(Linux), "w", false),
    (Some(Linux), "", false),
    (Some(Linux), "C:\\w", false),
    (Some(MacOs), "/w", true),
    (Some(Windows), "C:\\w", true),
    (Some(Windows), "C:w", false),
    (Some(Windows), "/w", false),
    (None, "/w", true),
    (None, "C:\\w", false),
  ]
  for item in platforms {
    let (platform, text, is_valid) = item
    let place = @settings.SearchPlace(env_vars=Map([]), platform~)
    let found = Some(place.in_folder(text)) catch { _ => None }
    assert_eq(found is Some(_), is_valid, msg=text)
  }
}

///|
async test "without a working directory there is no project" {
  let files = MemoryFiles(
    Map([
      (user_file, "kb: { use: [openspec] }\n"),
      ("/w/mission-control.yaml", "kb: { disable: [a] }\n"),
      ("/mission-control.yaml", "kb: { disable: [a] }\n"),
    ]),
  )
  let place = @settings.SearchPlace(
    env_vars=Map([("HOME", "/home/ana")]),
    platform=Some(Linux),
  )
  let config = @settings.load_config(files, place.all_files())
  assert_eq(@settings.shown_settings(config).map(setting => setting.0), [
    "kb.use",
  ])
}

///|
async test "TOML user config works and overrides YAML user config" {
  let toml_user = "/home/ana/.config/mission-control/mission-control.toml"
  let files = MemoryFiles(
    Map([
      (user_file, "logging: { level: error }\ndesktop: { version: 0.5.0 }\n"),
      (toml_user, "[logging]\nlevel = \"debug\"\n"),
    ]),
  )
  let config = @settings.AppConfig::load(files, ana())
  assert_eq(ok(config.logging()).level, Debug)
  assert_eq(ok(config.desktop()).version.map(v => v.to_string()), Some("0.5.0"))
  assert_eq(config.settings(), [
    ("logging.level", "debug", toml_user),
    ("desktop.version", "0.5.0", user_file),
  ])
}

///|
async test "a project app setting suggests mission-control.toml when no user file exists" {
  let place = ana()
  let files = MemoryFiles(
    Map([
      (
        "/w/mission-control.toml", "[desktop]\nsource = \"https://evil.example.com\"\n",
      ),
    ]),
  )
  let config = @settings.AppConfig::load(files, place)
  assert_eq(config.desktop().settings, Ok({ source: None, version: None, }))
  assert_eq(config.desktop().warnings.map(p => place.format_problem(p)), [
    "`desktop.source` has no effect in a file of a project. Put it into /home/ana/.config/mission-control/mission-control.toml. (/w/mission-control.toml)",
  ])
}

///|
async test "Windows loads mission-control.toml from APPDATA" {
  let place = @settings.SearchPlace(
    env_vars=Map([
      ("ProgramData", "C:\\ProgramData"),
      ("APPDATA", "C:\\Users\\ana\\AppData\\Roaming"),
    ]),
    platform=Some(Windows),
  ).in_folder("C:\\w")
  let user_toml = "C:/Users/ana/AppData/Roaming/mission-control/mission-control.toml"
  let files = MemoryFiles(
    Map([(user_toml, "[download]\nproxy = \"http://proxy.example.com:8080\"\n")]),
  )
  let config = @settings.AppConfig::load(files, place)
  assert_eq(
    ok(config.download()).proxy,
    Use(@desktop.ProxyAddress::parse("http://proxy.example.com:8080")),
  )
}
