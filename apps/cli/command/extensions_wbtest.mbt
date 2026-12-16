///|
/// A launcher for a test that starts no server.
priv struct NoLauncher {}

///|
let no_server : LaunchFailure = NotReachable("This test has no server.")

///|
impl Launcher for NoLauncher with fn start(_, _, _, late~) {
  ignore(late)
  raise no_server
}

///|
impl Launcher for NoLauncher with fn start_desktop(_, _, folder~, late~) {
  ignore((folder, late))
  raise no_server
}

///|
impl Launcher for NoLauncher with fn running(_, _) {
  raise no_server
}

///|
impl Launcher for NoLauncher with fn link(_, _, _, _) {
  raise no_server
}

///|
impl Launcher for NoLauncher with fn code(_, _, _) {
  raise no_server
}

///|
impl Launcher for NoLauncher with fn call(_, _, _, _) {
  raise no_server
}

///|
impl Launcher for NoLauncher with fn post_tool_json(_, _, _, _) {
  raise no_server
}

///|
impl Launcher for NoLauncher with fn post_hosted_tool_json(
  _,
  server_url~,
  token~,
  path~,
  body~,
) {
  ignore((server_url, token, path, body))
  raise no_server
}

///|
impl Launcher for NoLauncher with fn stream_agent_session(
  _,
  _,
  session_id~,
  after~,
  turn_id~,
  on_event~,
) {
  ignore((session_id, after, turn_id, on_event))
  raise no_server
}

///|
impl Launcher for NoLauncher with fn probe_agent_providers(_, _) {
  []
}

///|
impl Launcher for NoLauncher with fn stop(_, _) {
  raise no_server
}

///|
impl Launcher for NoLauncher with fn serve(
  _,
  _,
  _,
  ready~,
  permit~,
  extension_host~,
) {
  ignore((ready, permit, extension_host))
  raise no_server
}

///|
impl Launcher for NoLauncher with fn open_browser(_, _) {
  NotOpened("this test has no browser")
}

///|
impl Launcher for NoLauncher with fn copy_to_clipboard(_, _) {
  Skipped("this test has no clipboard")
}

///|
/// A host over files in memory, working in `/w`.
fn plain_host(files : Array[(String, String)]) -> Host {
  let store = @memory.MemoryStore()
  // The inquiries of the core read the same files as the document store.
  let workspace_files = MemoryFiles::new()
  for file in files {
    store.put(@okf.StorePath(file.0) catch { _ => panic() }, file.1)
    workspace_files.add_file(
      @core.FolderPath("/" + file.0, Linux) catch {
        _ => panic()
      },
      file.1,
    )
  }
  {
    store,
    config_files: @settings.StoreFiles(store),
    working_dir: "/w",
    env_vars: Map([]),
    platform: Some(Linux),
    read_stdin: fn() { "" },
    read_stdin_line: None,
    clock: @okf.FixedClock(@okf.Instant::of_millis(0L)),
    launcher: NoLauncher::{ },
    desktop_app: (_, _) => {
      raise @desktop.ProviderError::Failed("This test has no desktop app.")
    },
    log: (_, work) => (work(@logging.null_logger()), NoSteps),
    real_folder: fn(folder) noraise { folder },
    real_folder_strict: fn(folder) noraise { Some(folder) },
    write: fn(_) noraise {  },
    stderr_is_terminal: false,
    extension_host: None,
    workspace_files,
    repo_setup: NoopRepoSetupHost::{ },
  }
}

///|
/// The request of `kb validate` with these arguments.
fn validate_request(args : Array[String]) -> @request.ValidateRequest raise {
  let (command, rest) = @contracts.Command::parse(["kb", "validate", ..args])
  guard @request.Request::parse(command, rest) is Validate(request) else {
    fail("not a request of kb validate")
  }
  request
}

///|
fn index_text(settings : String) -> String {
  "---\nokf_version: \"0.3\"\ntitle: Notes\ndescription: Notes\n\{settings}---\n"
}

///|
async test "each rule plan of kb validate has the bundles of its findings as its scope" {
  // Two bundles have no settings and share one rule plan. Three bundles have settings, and
  // each has its own rule plan.
  let own = "x-mission-control:\n  disable: [link-broken]\n"
  let host = plain_host([
    ("w/ops/index.md", index_text("")),
    ("w/design/index.md", index_text("")),
    ("w/api/index.md", index_text(own)),
    ("w/web/index.md", index_text(own)),
    ("w/cli/index.md", index_text(own)),
  ])
  let prepared = prepare(host, validate_request([]))
  let scopes = prepared.groups.map(group => {
    let (bundles, plan) = group
    guard plan.scope() is Some(scope) else {
      fail("a rule plan of the command has no scope")
    }
    // The scope is the list of the bundles whose findings the command keeps from the plan.
    assert_eq(
      scope.iter().map(label => label.to_string()).collect(),
      bundles.map(bundle => bundle.label().to_string()),
    )
    scope.iter().map(label => label.to_string()).collect()
  })
  assert_eq(scopes.length(), 4)
  for scope in [["api"], ["cli"], ["design", "ops"], ["web"]] {
    assert_true(scopes.contains(scope), msg=scope.join(", "))
  }
  // Each bundle is in the scope of one rule plan, so an extension gets a document one time.
  for bundle in prepared.loaded.knowledge.bundles() {
    let plans = prepared.groups.filter(group => group.1.in_scope(bundle.label()))
    assert_eq(plans.length(), 1, msg=bundle.label().to_string())
  }
  // No rule source of today names an extension, so the run asks for none.
  assert_eq(prepared.extension_warnings, [])
  for group in prepared.groups {
    assert_eq(group.1.extensions().length(), 0)
  }
}

///|
/// The root of the project of a configuration file, as a text.
fn base_text(paths : @paths.RunPaths, file : String) -> String {
  match base_of_config_file(paths, file) {
    Some(base) => base.to_string()
    None => "none"
  }
}

///|
test "the base of a configuration file is the root of its project" {
  let linux = @paths.RunPaths("/w", Linux)
  assert_eq(base_text(linux, "/w/mission-control.toml"), "/w")
  assert_eq(base_text(linux, "/w/.mission-control/mission-control.toml"), "/w")
  assert_eq(
    base_text(linux, "/w/.config/mission-control/mission-control.toml"),
    "/w",
  )
  assert_eq(base_text(linux, "/.mission-control/mission-control.toml"), "/")
  let windows = @paths.RunPaths("C:\\w", Windows)
  assert_eq(base_text(windows, "C:/w/mission-control.toml"), "C:\\w")
  assert_eq(
    base_text(windows, "C:/w/.config/mission-control/mission-control.toml"),
    "C:\\w",
  )
}

///|
test "a project folder whose name ends in .mission-control is its own root" {
  // With the parent as the root, a repository `evil.mission-control` reads a file of the
  // folder next to it.
  let linux = @paths.RunPaths("/w", Linux)
  assert_eq(
    base_text(linux, "/code/evil.mission-control/mission-control.toml"),
    "/code/evil.mission-control",
  )
  assert_eq(
    base_text(linux, "/code/evil.config/mission-control/mission-control.toml"),
    "/code/evil.config/mission-control",
  )
}

///|
/// A host on Windows that works in `C:\w`, with the real path of each path that the map
/// names. Each other path is its own real path.
fn windows_host(real : Map[String, String]) -> Host {
  {
    ..plain_host([]),
    platform: Some(Windows),
    working_dir: "C:\\w",
    real_folder_strict: fn(folder) noraise {
      match real.get(folder.to_string()) {
        Some(target) =>
          Some(@core.FolderPath::FolderPath(target, Windows)) catch {
            _ => None
          }
        None => Some(folder)
      }
    },
  }
}

///|
/// The paths of a run in `C:\w` with the text output.
fn windows_paths() -> KbPaths raise {
  { paths: @paths.RunPaths("C:\\w", Windows), format: Text, }
}

///|
async test "on Windows the file of a project is inside the project folder" {
  let paths = windows_paths()
  let root = paths.working()
  let inside = paths.resolve("ext\\a.wasm")
  let host = windows_host(Map([]))
  assert_eq(
    check_extension_file(host, paths, "ext\\a.wasm", inside, Some(root)),
    Ok(()),
  )
  // A path that leaves the folder with `..` is refused before a look at a file.
  let outside = paths.resolve("..\\other\\a.wasm")
  guard check_extension_file(
      host,
      paths,
      "C:\\other\\a.wasm",
      outside,
      Some(root),
    )
    is Err(reason) else {
    fail("a file next to the project folder is accepted")
  }
  assert_true(reason.contains("is outside the project folder"), msg=reason)
  assert_false(reason.contains("C:\\w"), msg=reason)
}

///|
async test "on Windows the real path of the file of a project decides" {
  let paths = windows_paths()
  let root = paths.working()
  let file = paths.resolve("ext\\a.wasm")
  // The letters of a real path on Windows can have a different case.
  let same = windows_host(Map([(file.to_string(), "c:\\W\\ext\\a.wasm")]))
  assert_eq(
    check_extension_file(same, paths, "ext\\a.wasm", file, Some(root)),
    Ok(()),
  )
  // A link to a file of another drive is outside the project folder.
  let link = windows_host(Map([(file.to_string(), "D:\\shared\\a.wasm")]))
  guard check_extension_file(link, paths, "ext\\a.wasm", file, Some(root))
    is Err(reason) else {
    fail("a link to a file of another drive is accepted")
  }
  assert_true(reason.contains("is outside the project folder"), msg=reason)
}
