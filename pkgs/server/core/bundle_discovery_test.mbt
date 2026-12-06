///|
struct FixedStrategy {
  strategy_id : @app.StrategyId
}

///|
impl @core.BundleDiscoveryStrategy for FixedStrategy with fn id(self) {
  self.strategy_id
}

///|
impl @core.BundleDiscoveryStrategy for FixedStrategy with fn discover(_, _) {
  Done(@core.DiscoveryResult::empty())
}

///|
test "BundleDiscoveryStrategies refuses a duplicate id" {
  let a : &@core.BundleDiscoveryStrategy = FixedStrategy::{
    strategy_id: @app.StrategyId::okf_scan(),
  }
  let b : &@core.BundleDiscoveryStrategy = FixedStrategy::{
    strategy_id: @app.StrategyId::okf_scan(),
  }
  let raised : @core.DuplicateStrategy? = try {
    ignore(@core.BundleDiscoveryStrategies::BundleDiscoveryStrategies([a, b]))
    None
  } catch {
    e => Some(e)
  }
  assert_eq(raised, Some(@core.DuplicateStrategy(@app.StrategyId::okf_scan())))
}

///|
test "BundleDiscoveryStrategies keeps the order of distinct ids" {
  let a : &@core.BundleDiscoveryStrategy = FixedStrategy::{
    strategy_id: @app.StrategyId::declared(),
  }
  let b : &@core.BundleDiscoveryStrategy = FixedStrategy::{
    strategy_id: @app.StrategyId::legacy(),
  }
  let registry = @core.BundleDiscoveryStrategies::BundleDiscoveryStrategies([
    a, b,
  ])
  let ids = registry.all().iter().map(s => s.id().to_string()).collect()
  assert_eq(ids, ["declared", "legacy"])
}

///|
test "DiscoveryPlan default turns both scans on" {
  let plan = @core.DiscoveryPlan::default()
  assert_eq(
    (plan.okf_scan, plan.legacy, plan.declared.length()),
    (true, true, 0),
  )
}

///|
test "index_okf_version reads the version in each text form" {
  let texts = [
    "---\nokf_version: \"0.3\"\n---\n", "\u{FEFF}---\r\nokf_version: 0.3\r\n---\r\n",
    "---\nokf_version: '0.3'  # current\n---\n",
  ]
  for text in texts {
    assert_eq(@core.index_okf_version(text), Some("0.3"))
  }
}

///|
test "index_okf_version gives None for broken or absent frontmatter" {
  let texts = ["---\nokf_version: 0.3\n", "---\ntitle: KB\n---\n", "# KB\n", ""]
  for text in texts {
    assert_eq(@core.index_okf_version(text), None)
  }
}

///|
/// Runs an inquiry against a fake tree and records each file that it reads.
fn[T] run_discovery_inquiry(
  inquiry : @core.Inquiry[T],
  on_look~ : (@core.FolderPath) -> @core.Looked = _ => Missing,
  on_names~ : (@core.FolderPath) -> @core.Listing = _ => Entries([]),
  on_read~ : (@core.FolderPath) -> @core.FileText = _ => Missing,
  on_real_path~ : (@core.FolderPath) -> @core.RealPathAnswer = path => {
    Resolved(path)
  },
  reads~ : Array[String] = [],
) -> T {
  let mut step = inquiry
  while true {
    match step {
      Done(value) => return value
      Run(_, next) => step = next(NotInstalled)
      Look(path, next) => step = next(on_look(path))
      Names(path, next) => step = next(on_names(path))
      ReadFile(path, next) | ReadFileUpTo(path, _, next) => {
        reads.push(path.to_string())
        step = next(on_read(path))
      }
      RealPath(path, next) => step = next(on_real_path(path))
    }
  }
  panic()
}

///|
fn discovery_scope(
  container~ : @app.BundleContainer = Workspace,
  declared~ : Array[@core.DeclaredRoot] = [],
) -> @core.DiscoveryScope raise {
  let root = @core.FolderPath::FolderPath("/w", Linux)
  {
    container,
    root,
    real_root: root,
    declared: ReadOnlyArray::from_array(declared),
  }
}

///|
fn candidate_keys(result : @core.DiscoveryResult) -> Array[String] {
  result.candidates.iter().map(c => c.location.key()).collect()
}

///|
test "declared gives the mount root and the declared workspace folders" {
  let strategy = @core.DeclaredRootsStrategy::DeclaredRootsStrategy()
  let mount_id = @app.SourceId::SourceId("urn:mc:src:kb-1a2b3c4d")
  let mount = run_discovery_inquiry(
    strategy.discover(discovery_scope(container=Mount(mount_id))),
  )
  assert_eq(candidate_keys(mount), ["."])
  let origin = @app.ConfigOrigin::ConfigOrigin("/w/mission-control.toml")
  let declared = [
    @core.DeclaredRoot::{
      name: @app.SourceName::SourceName("glossary"),
      path: @app.TreePath::TreePath("glossary"),
      origin,
    },
    {
      name: @app.SourceName::SourceName("finance"),
      path: @app.TreePath::TreePath("kb/finance"),
      origin,
    },
  ]
  let workspace = run_discovery_inquiry(
    strategy.discover(discovery_scope(declared~)),
  )
  assert_eq(candidate_keys(workspace), ["glossary", "kb/finance"])
}

///|
test "legacy finds the root and top-level folders with index.md" {
  let strategy = @core.LegacyStrategy::LegacyStrategy()
  let files = [
    "/w/index.md", "/w/notes/index.md", "/w/openspec/index.md", "/w/.hidden/index.md",
  ]
  let result = run_discovery_inquiry(
    strategy.discover(discovery_scope()),
    on_look=path => {
      if files.contains(path.to_string()) {
        File
      } else {
        Missing
      }
    },
    on_names=_ => Entries(["notes", "openspec", ".hidden", "docs"]),
  )
  assert_eq(candidate_keys(result), [".", "notes"])
  assert_eq(result.problems.length(), 0)
}

///|
test "legacy keeps the openspec folder inside a mount" {
  let strategy = @core.LegacyStrategy::LegacyStrategy()
  let mount_id = @app.SourceId::SourceId("urn:mc:src:kb-1a2b3c4d")
  let result = run_discovery_inquiry(
    strategy.discover(discovery_scope(container=Mount(mount_id))),
    on_look=path => {
      if path.to_string() == "/w/openspec/index.md" {
        File
      } else {
        Missing
      }
    },
    on_names=_ => Entries(["openspec"]),
  )
  assert_eq(candidate_keys(result), ["openspec"])
}

///|
test "legacy stops at 64 folders" {
  let strategy = @core.LegacyStrategy::LegacyStrategy()
  let names = Array::makei(70, i => "f\{if i < 10 { "0" } else { "" }}\{i}")
  let result = run_discovery_inquiry(
    strategy.discover(discovery_scope()),
    on_look=path => {
      let text = path.to_string()
      if text != "/w/index.md" && text.has_suffix("/index.md") {
        File
      } else {
        Missing
      }
    },
    on_names=_ => Entries(ReadOnlyArray::from_array(names.rev())),
  )
  let keys = candidate_keys(result)
  assert_eq(keys.length(), 64)
  assert_eq(keys[0], "f00")
  assert_eq(keys[63], "f63")
  assert_eq(result.problems.length(), 1)
  assert_eq(result.problems[0], LimitReached(limit=Names(64)))
}

///|
test "legacy gives no problem for exactly 64 folders" {
  let strategy = @core.LegacyStrategy::LegacyStrategy()
  let names = Array::makei(64, i => "f\{if i < 10 { "0" } else { "" }}\{i}")
  let result = run_discovery_inquiry(
    strategy.discover(discovery_scope()),
    on_look=path => {
      if path.to_string().has_suffix("/index.md") {
        File
      } else {
        Missing
      }
    },
    on_names=_ => Entries(ReadOnlyArray::from_array(names)),
  )
  assert_eq(result.candidates.length(), 65)
  assert_eq(result.problems.length(), 0)
}

///|
test "legacy gives only the root for a missing listing" {
  let strategy = @core.LegacyStrategy::LegacyStrategy()
  let result = run_discovery_inquiry(
    strategy.discover(discovery_scope()),
    on_look=path => {
      if path.to_string() == "/w/index.md" {
        File
      } else {
        Missing
      }
    },
    on_names=_ => Missing,
  )
  assert_eq(candidate_keys(result), ["."])
  assert_eq(result.problems.length(), 0)
}

///|
test "legacy reports an unreadable scope" {
  let strategy = @core.LegacyStrategy::LegacyStrategy()
  let result = run_discovery_inquiry(strategy.discover(discovery_scope()), on_names=_ => {
    Failed("denied")
  })
  assert_eq(result.candidates.length(), 0)
  assert_eq(result.problems.length(), 1)
  guard result.problems[0] is ScopeUnreadable(reason~) else {
    fail("expected ScopeUnreadable")
  }
  assert_eq(reason, "denied")
}

///|
const OKF_INDEX : String = "---\nokf_version: \"0.3\"\n---\n"

///|
/// A fake tree where `okf` lists the folders with an OKF `index.md`.
/// `dirs` lists every folder. Names come from the folder list.
fn fake_tree(
  dirs : Array[String],
  okf : Array[String],
) -> (
  (@core.FolderPath) -> @core.Looked,
  (@core.FolderPath) -> @core.Listing,
  (@core.FolderPath) -> @core.FileText,
) {
  let look = fn(path : @core.FolderPath) -> @core.Looked {
    if dirs.contains(path.to_string()) {
      @core.Looked::Folder
    } else {
      @core.Looked::Missing
    }
  }
  let names = fn(path : @core.FolderPath) -> @core.Listing {
    let text = path.to_string()
    let prefix = if text == "/w" { "/w/" } else { text + "/" }
    let children : Array[String] = []
    for dir in dirs {
      if dir.has_prefix(prefix) {
        let rest = dir[prefix.length():].to_owned()
        if !rest.contains("/") {
          children.push(rest)
        }
      }
    }
    @core.Listing::Entries(ReadOnlyArray::from_array(children))
  }
  let read = fn(path : @core.FolderPath) -> @core.FileText {
    let text = path.to_string()
    if text.has_suffix("/index.md") &&
      okf.contains(text[:text.length() - 9].to_owned()) {
      @core.FileText::Found(OKF_INDEX)
    } else {
      @core.FileText::Missing
    }
  }
  (look, names, read)
}

///|
test "okf-scan finds nested OKF bundles at depth" {
  let strategy = @core.OkfScanStrategy::OkfScanStrategy()
  let okf = [
    "/w/kb/bundles/morphir/morphir-cli", "/w/kb/bundles/morphir/morphir-ir",
  ]
  let (look, names, read) = fake_tree(
    ["/w/kb", "/w/kb/bundles", "/w/kb/bundles/morphir"] + okf,
    okf,
  )
  let result = run_discovery_inquiry(
    strategy.discover(discovery_scope()),
    on_look=look,
    on_names=names,
    on_read=read,
  )
  assert_eq(candidate_keys(result), [
    "kb/bundles/morphir/morphir-cli", "kb/bundles/morphir/morphir-ir",
  ])
  assert_eq(result.problems.length(), 0)
}

///|
test "okf-scan does not report an OKF bundle inside an OKF bundle" {
  let strategy = @core.OkfScanStrategy::OkfScanStrategy()
  let okf = ["/w/kb/finance", "/w/kb/finance/fx"]
  let (look, names, read) = fake_tree(
    ["/w/kb", "/w/kb/finance", "/w/kb/finance/fx"],
    okf,
  )
  let reads : Array[String] = []
  let result = run_discovery_inquiry(
    strategy.discover(discovery_scope()),
    on_look=look,
    on_names=names,
    on_read=read,
    reads~,
  )
  assert_eq(candidate_keys(result), ["kb/finance"])
  assert_false(reads.contains("/w/kb/finance/fx/index.md"))
}

///|
test "okf-scan skips hidden and build folders" {
  let strategy = @core.OkfScanStrategy::OkfScanStrategy()
  let okf = ["/w/.git/x", "/w/node_modules/x", "/w/_build/x", "/w/target/x"]
  let (look, names, read) = fake_tree(
    ["/w/.git", "/w/node_modules", "/w/_build", "/w/target"] + okf,
    okf,
  )
  let result = run_discovery_inquiry(
    strategy.discover(discovery_scope()),
    on_look=look,
    on_names=names,
    on_read=read,
  )
  assert_eq(result.candidates.length(), 0)
}

///|
test "okf-scan does not follow a link out of the scope" {
  let strategy = @core.OkfScanStrategy::OkfScanStrategy()
  let etc = @core.FolderPath::FolderPath("/etc", Linux)
  let (look, names, _) = fake_tree(["/w/kb", "/w/kb/linked"], [])
  let reads : Array[String] = []
  let result = run_discovery_inquiry(
    strategy.discover(discovery_scope()),
    on_look=look,
    on_names=names,
    on_read=path => {
      if path.to_string() == "/w/kb/linked/index.md" {
        Found(OKF_INDEX)
      } else {
        Missing
      }
    },
    on_real_path=path => {
      if path.to_string() == "/w/kb/linked" {
        Resolved(etc)
      } else {
        Resolved(path)
      }
    },
    reads~,
  )
  assert_eq(result.candidates.length(), 0)
  assert_false(reads.contains("/w/kb/linked/index.md"))
  assert_false(reads.any(r => r.has_prefix("/etc")))
}

///|
test "okf-scan keeps candidates when the folder limit is reached" {
  let strategy = @core.OkfScanStrategy::OkfScanStrategy()
  let dirs = ["/w/a"]
  for i in 0..<8200 {
    dirs.push("/w/b\{i}")
  }
  let (look, names, read) = fake_tree(dirs, ["/w/a"])
  let result = run_discovery_inquiry(
    strategy.discover(discovery_scope()),
    on_look=look,
    on_names=names,
    on_read=read,
  )
  assert_eq(candidate_keys(result), ["a"])
  assert_eq(result.problems, [LimitReached(limit=Folders(8192))])
}

///|
test "okf-scan reports the depth limit once" {
  let strategy = @core.OkfScanStrategy::OkfScanStrategy()
  let dirs : Array[String] = []
  let mut path = "/w"
  for i in 0..<34 {
    path = path + "/d\{i}"
    dirs.push(path)
  }
  let (look, names, read) = fake_tree(dirs, [path])
  let result = run_discovery_inquiry(
    strategy.discover(discovery_scope()),
    on_look=look,
    on_names=names,
    on_read=read,
  )
  assert_eq(result.candidates.length(), 0)
  assert_eq(result.problems, [LimitReached(limit=Depth(32))])
}

///|
test "okf-scan reports an unreadable root and ignores a missing one" {
  let strategy = @core.OkfScanStrategy::OkfScanStrategy()
  let failed = run_discovery_inquiry(strategy.discover(discovery_scope()), on_names=_ => {
    Failed("denied")
  })
  assert_eq(failed.problems, [ScopeUnreadable(reason="denied")])
  let missing = run_discovery_inquiry(strategy.discover(discovery_scope()), on_real_path=_ => {
    Missing
  })
  assert_eq(missing.problems.length(), 0)
  assert_eq(missing.candidates.length(), 0)
}

///|
test "default list order" {
  let ids = @core.default_bundle_strategies()
    .all()
    .iter()
    .map(s => s.id().to_string())
    .collect()
  assert_eq(ids, ["declared", "okf-scan", "legacy"])
}

///|
test "legacy sorts names by character, not by length" {
  let strategy = @core.LegacyStrategy::LegacyStrategy()
  let result = run_discovery_inquiry(
    strategy.discover(discovery_scope()),
    on_look=path => {
      if path.to_string().has_suffix("/index.md") &&
        path.to_string() != "/w/index.md" {
        File
      } else {
        Missing
      }
    },
    on_names=_ => Entries(["zz", "aaa"]),
  )
  assert_eq(candidate_keys(result), ["aaa", "zz"])
}

///|
test "okf-scan finds a bundle at depth 32 and not at depth 33" {
  let strategy = @core.OkfScanStrategy::OkfScanStrategy()
  let dirs : Array[String] = []
  let mut path = "/w"
  let paths : Array[String] = []
  for i in 0..<33 {
    path = path + "/d\{i}"
    dirs.push(path)
    paths.push(path)
  }
  // paths[31] has depth 32, paths[32] has depth 33.
  let at_32 = run_discovery_inquiry(
    strategy.discover(discovery_scope()),
    on_look=fake_tree(dirs, [paths[31]]).0,
    on_names=fake_tree(dirs, [paths[31]]).1,
    on_read=fake_tree(dirs, [paths[31]]).2,
  )
  assert_eq(at_32.candidates.length(), 1)
  let at_33 = run_discovery_inquiry(
    strategy.discover(discovery_scope()),
    on_look=fake_tree(dirs, [paths[32]]).0,
    on_names=fake_tree(dirs, [paths[32]]).1,
    on_read=fake_tree(dirs, [paths[32]]).2,
  )
  assert_eq(at_33.candidates.length(), 0)
}

///|
/// The workspace scope `/w` with read-write access, as the composer builds it.
fn workspace_bundle_scope(
  declared~ : Array[@core.DeclaredRoot] = [],
) -> @core.BundleScope raise {
  {
    scope: discovery_scope(declared~),
    access: ReadWrite,
    root_name: @app.SourceName::SourceName("kb-root"),
  }
}

///|
fn declared_root(name : String, path : String) -> @core.DeclaredRoot raise {
  {
    name: @app.SourceName::SourceName(name),
    path: @app.TreePath::TreePath(path),
    origin: @app.ConfigOrigin::ConfigOrigin("/w/mission-control.toml"),
  }
}

///|
/// The plan that runs only the `declared` strategy.
fn declared_only() -> @core.DiscoveryPlan {
  { ..@core.DiscoveryPlan::default(), okf_scan: false, legacy: false, }
}

///|
test "declared folder states" {
  let workspace_id = @core.workspace_id_of(
    @core.FolderPath::FolderPath("/w", Linux),
  )
  let etc = @core.FolderPath::FolderPath("/etc", Linux)
  let scope = workspace_bundle_scope(declared=[
    declared_root("old", "old-kb"),
    declared_root("notes", "notes.md"),
    declared_root("linked", "kb/linked"),
  ])
  let reads : Array[String] = []
  let (bundles, problems) = run_discovery_inquiry(
    @core.discover_bundles(
      workspace_id,
      [scope],
      @core.default_bundle_strategies(),
      declared_only(),
    ),
    on_look=path => {
      match path.to_string() {
        "/w/notes.md" => File
        "/w/kb/linked" | "/etc" => Folder
        _ => Missing
      }
    },
    on_read=_ => Found(OKF_INDEX),
    on_real_path=path => {
      match path.to_string() {
        "/w/old-kb" => Missing
        "/w/kb/linked" => Resolved(etc)
        _ => Resolved(path)
      }
    },
    reads~,
  )
  let states = bundles
    .iter()
    .map(b => (b.location.key(), b.status, b.kind))
    .collect()
  assert_eq(states, [
    ("kb/linked", EscapesContainer, Folder),
    ("notes.md", Unavailable("not a folder"), Folder),
    ("old-kb", Unavailable("folder missing"), Folder),
  ])
  // The lexical path stays for the escaped link.
  assert_eq(bundles[0].path.to_string(), "/w/kb/linked")
  // No read of notes.md/index.md, of kb/linked/index.md or of a file in /etc.
  assert_eq(reads, [])
  assert_eq(problems.length(), 0)
}

///|
test "bundle names and ids" {
  let workspace_id = @core.workspace_id_of(
    @core.FolderPath::FolderPath("/w", Linux),
  )
  let scope = workspace_bundle_scope(declared=[
    declared_root("finance", "Finance KB"),
    declared_root("unicode", "Ünïcode"),
  ])
  let run = () => {
    run_discovery_inquiry(
      @core.discover_bundles(
        workspace_id,
        [scope],
        @core.default_bundle_strategies(),
        declared_only(),
      ),
      on_look=path => {
        match path.to_string() {
          "/w/Finance KB" | "/w/Ünïcode" => Folder
          _ => Missing
        }
      },
    ).0
  }
  let first = run()
  let names = first.iter().map(b => b.name.to_string()).collect()
  assert_eq(names, ["finance-kb", "n-code"])
  for name in names {
    assert_eq(@app.SourceName::SourceName(name).to_string(), name)
  }
  let second = run()
  assert_eq(
    first.iter().map(b => b.id).collect(),
    second.iter().map(b => b.id).collect(),
  )
  let location = @app.BundleLocation::Subpath(
    @app.TreePath::TreePath("Finance KB"),
  )
  let name = @app.SourceName::SourceName("finance-kb")
  let in_workspace = @core.source_id_bundle(
    workspace_id,
    Workspace,
    location,
    name,
  )
  assert_eq(first[0].id, in_workspace)
  let in_mount = @core.source_id_bundle(
    workspace_id,
    Mount(@app.SourceId::SourceId("urn:mc:src:kb-1a2b3c4d")),
    location,
    name,
  )
  assert_not_eq(in_workspace, in_mount)
}

///|
/// A strategy that gives one candidate and two problems.
struct LimitedStrategy {}

///|
impl @core.BundleDiscoveryStrategy for LimitedStrategy with fn id(_) {
  @app.StrategyId::okf_scan()
}

///|
impl @core.BundleDiscoveryStrategy for LimitedStrategy with fn discover(_, _) {
  let location = @app.BundleLocation::Subpath(
    @app.TreePath::TreePath("kb/finance"),
  ) catch {
    _ => abort("kb/finance is a valid tree path")
  }
  Done({
    candidates: [{ location, }],
    problems: [
      LimitReached(limit=Folders(8192)),
      ScopeUnreadable(reason="denied"),
    ],
  })
}

///|
test "discovery problems keep found bundles" {
  let workspace_id = @core.workspace_id_of(
    @core.FolderPath::FolderPath("/w", Linux),
  )
  let strategies = @core.BundleDiscoveryStrategies::BundleDiscoveryStrategies([
    LimitedStrategy::{ },
  ])
  let (bundles, problems) = run_discovery_inquiry(
    @core.discover_bundles(
      workspace_id,
      [workspace_bundle_scope()],
      strategies,
      @core.DiscoveryPlan::default(),
    ),
    on_look=path => {
      if path.to_string() == "/w/kb/finance" {
        Folder
      } else {
        Missing
      }
    },
    on_read=_ => Found(OKF_INDEX),
  )
  assert_eq(bundles.iter().map(b => (b.location.key(), b.kind)).collect(), [
    ("kb/finance", Okf(version="0.3")),
  ])
  assert_eq(problems, [
    DiscoveryLimitReached(
      strategy=@app.StrategyId::okf_scan(),
      container=Workspace,
      limit=Folders(8192),
    ),
    DiscoveryScopeUnreadable(
      strategy=@app.StrategyId::okf_scan(),
      container=Workspace,
      reason="denied",
    ),
  ])
}

///|
test "two locations with one real path in the workspace are one bundle" {
  let workspace_id = @core.workspace_id_of(
    @core.FolderPath::FolderPath("/w", Linux),
  )
  let real = @core.FolderPath::FolderPath("/w/kb/real", Linux)
  let (look, names, _) = fake_tree(["/w/kb", "/w/kb/link", "/w/kb/real"], [])
  let (bundles, _) = run_discovery_inquiry(
    @core.discover_bundles(
      workspace_id,
      [workspace_bundle_scope(declared=[declared_root("link", "kb/link")])],
      @core.default_bundle_strategies(),
      { ..@core.DiscoveryPlan::default(), legacy: false, },
    ),
    on_look=look,
    on_names=names,
    on_read=path => {
      match path.to_string() {
        "/w/kb/link/index.md" | "/w/kb/real/index.md" => Found(OKF_INDEX)
        _ => Missing
      }
    },
    on_real_path=path => {
      if path.to_string() == "/w/kb/link" {
        Resolved(real)
      } else {
        Resolved(path)
      }
    },
  )
  // declared gives the link and okf-scan gives the real folder. The real
  // folder stays, with the strategies of both.
  let found = bundles
    .iter()
    .map(b => {
      let strategies = b.found_by.iter().map(s => s.to_string()).collect()
      (b.location.key(), strategies)
    })
    .collect()
  assert_eq(found, [("kb/real", ["declared", "okf-scan"])])
}

///|
/// Gives OKF text for `/w/kb/index.md` and for its target `/etc/okf-index.md`.
fn read_linked_index(path : @core.FolderPath) -> @core.FileText {
  match path.to_string() {
    "/w/kb/index.md" | "/etc/okf-index.md" => Found(OKF_INDEX)
    _ => Missing
  }
}

///|
/// Resolves `/w/kb/index.md` to `/etc/okf-index.md`, outside the scope.
fn real_path_of_linked_index(path : @core.FolderPath) -> @core.RealPathAnswer {
  if path.to_string() == "/w/kb/index.md" {
    Resolved(@core.FolderPath::FolderPath("/etc/okf-index.md", Linux)) catch {
      _ => Failed("bad path")
    }
  } else {
    Resolved(path)
  }
}

///|
test "okf-scan does not read an index.md that links out of the scope" {
  let strategy = @core.OkfScanStrategy::OkfScanStrategy()
  let (look, names, _) = fake_tree(["/w/kb"], [])
  let reads : Array[String] = []
  let result = run_discovery_inquiry(
    strategy.discover(discovery_scope()),
    on_look=look,
    on_names=names,
    on_read=read_linked_index,
    on_real_path=real_path_of_linked_index,
    reads~,
  )
  assert_eq(result.candidates.length(), 0)
  assert_false(reads.contains("/w/kb/index.md"))
  assert_false(reads.contains("/etc/okf-index.md"))
}

///|
test "the composer does not read an index.md that links out of the scope" {
  let workspace_id = @core.workspace_id_of(
    @core.FolderPath::FolderPath("/w", Linux),
  )
  let reads : Array[String] = []
  let (bundles, _) = run_discovery_inquiry(
    @core.discover_bundles(
      workspace_id,
      [workspace_bundle_scope(declared=[declared_root("kb", "kb")])],
      @core.default_bundle_strategies(),
      declared_only(),
    ),
    on_look=path => if path.to_string() == "/w/kb" { Folder } else { Missing },
    on_read=read_linked_index,
    on_real_path=real_path_of_linked_index,
    reads~,
  )
  assert_eq(
    bundles.iter().map(b => (b.location.key(), b.status, b.kind)).collect(),
    [("kb", Available, Folder)],
  )
  assert_false(reads.contains("/w/kb/index.md"))
  assert_false(reads.contains("/etc/okf-index.md"))
}

///|
/// Removes each `/a-loop` segment. `/w/a-loop` is a link to the scope root `/w`.
fn follow_root_loop(text : String) -> String {
  let mut out = text
  while out.contains("/a-loop") {
    out = out.replace(old="/a-loop", new="")
  }
  out
}

///|
test "okf-scan visits each real folder once when a link points at the scope root" {
  let strategy = @core.OkfScanStrategy::OkfScanStrategy()
  let dirs = ["/w/a-loop", "/w/kb", "/w/kb/finance"]
  let (look, names, read) = fake_tree(["/w/kb", "/w/kb/finance"], [
    "/w/kb/finance",
  ])
  let resolve = fn(path : @core.FolderPath) -> @core.FolderPath {
    @core.FolderPath::FolderPath(follow_root_loop(path.to_string()), Linux) catch {
      _ => path
    }
  }
  let result = run_discovery_inquiry(
    strategy.discover(discovery_scope()),
    on_look=path => {
      if dirs.contains(path.to_string()) || resolve(path).to_string() == "/w" {
        Folder
      } else {
        look(resolve(path))
      }
    },
    on_names=path => {
      match names(resolve(path)) {
        Entries(children) if resolve(path).to_string() == "/w" =>
          Entries(
            ReadOnlyArray::from_array(children.iter().collect() + ["a-loop"]),
          )
        other => other
      }
    },
    on_read=path => read(resolve(path)),
    on_real_path=path => Resolved(resolve(path)),
  )
  assert_eq(candidate_keys(result), ["kb/finance"])
  assert_eq(result.problems, [])
}

///|
/// A strategy with the id `custom`.
struct ClaimingStrategy {}

///|
impl @core.BundleDiscoveryStrategy for ClaimingStrategy with fn id(_) {
  @app.StrategyId::StrategyId("custom") catch {
    _ => abort("custom is a valid strategy id")
  }
}

///|
impl @core.BundleDiscoveryStrategy for ClaimingStrategy with fn discover(_, _) {
  Done({ candidates: [{ location: Root, }], problems: [], })
}

///|
test "the composer records the id of the strategy that ran" {
  let workspace_id = @core.workspace_id_of(
    @core.FolderPath::FolderPath("/w", Linux),
  )
  let strategies = @core.BundleDiscoveryStrategies::BundleDiscoveryStrategies([
    ClaimingStrategy::{ },
  ])
  let (bundles, _) = run_discovery_inquiry(
    @core.discover_bundles(
      workspace_id,
      [workspace_bundle_scope()],
      strategies,
      @core.DiscoveryPlan::default(),
    ),
    on_look=path => if path.to_string() == "/w" { Folder } else { Missing },
  )
  assert_eq(
    bundles
    .iter()
    .map(b => b.found_by.iter().map(s => s.to_string()).collect())
    .collect(),
    [["custom"]],
  )
}

///|
test "the composer keeps the real location before a link to it" {
  let workspace_id = @core.workspace_id_of(
    @core.FolderPath::FolderPath("/w", Linux),
  )
  let kb = @core.FolderPath::FolderPath("/w/kb", Linux)
  let (bundles, _) = run_discovery_inquiry(
    @core.discover_bundles(
      workspace_id,
      [
        workspace_bundle_scope(declared=[
          declared_root("docs", "docs"),
          declared_root("kb", "kb"),
        ]),
      ],
      @core.default_bundle_strategies(),
      declared_only(),
    ),
    on_look=path => {
      match path.to_string() {
        "/w/docs" | "/w/kb" => Folder
        _ => Missing
      }
    },
    on_real_path=path => {
      if path.to_string() == "/w/docs" {
        Resolved(kb)
      } else {
        Resolved(path)
      }
    },
  )
  assert_eq(bundles.iter().map(b => b.location.key()).collect(), ["kb"])
}

///|
test "okf-scan gives the same result when the same inquiry runs twice" {
  let strategy = @core.OkfScanStrategy::OkfScanStrategy()
  let okf = ["/w/kb/finance"]
  let (look, names, read) = fake_tree(["/w/kb", "/w/kb/finance"], okf)
  let inquiry = strategy.discover(discovery_scope())
  let run = () => {
    candidate_keys(
      run_discovery_inquiry(inquiry, on_look=look, on_names=names, on_read=read),
    )
  }
  let first = run()
  assert_eq(first, ["kb/finance"])
  assert_eq(run(), first)
}

///|
test "discover_bundles gives the same result when the same inquiry runs twice" {
  let workspace_id = @core.workspace_id_of(
    @core.FolderPath::FolderPath("/w", Linux),
  )
  let inquiry = @core.discover_bundles(
    workspace_id,
    [workspace_bundle_scope(declared=[declared_root("old", "old-kb")])],
    @core.default_bundle_strategies(),
    { ..@core.DiscoveryPlan::default(), legacy: false, },
  )
  let run = () => {
    let (bundles, problems) = run_discovery_inquiry(
      inquiry,
      on_names=_ => Failed("denied"),
      on_real_path=path => {
        if path.to_string() == "/w/old-kb" {
          Missing
        } else {
          Resolved(path)
        }
      },
    )
    (bundles.iter().map(b => (b.location.key(), b.status)).collect(), problems)
  }
  let first = run()
  assert_eq(first.0, [("old-kb", Unavailable("folder missing"))])
  assert_eq(first.1.length(), 1)
  assert_eq(run(), first)
}

///|
test "index_okf_version gives None for an empty value" {
  let texts = [
    "---\nokf_version:\n---\n", "---\nokf_version: \"\"\n---\n", "---\nokf_version: '  '  # none\n---\n",
  ]
  for text in texts {
    assert_eq(@core.index_okf_version(text), None)
  }
}

///|
test "okf-scan reports a bundle at its real folder, not at a link that sorts first" {
  let strategy = @core.OkfScanStrategy::OkfScanStrategy()
  let kb = @core.FolderPath::FolderPath("/w/kb", Linux)
  let (look, names, read) = fake_tree(["/w/a-link", "/w/kb"], ["/w/kb"])
  let result = run_discovery_inquiry(
    strategy.discover(discovery_scope()),
    on_look=look,
    on_names=names,
    on_read=path => {
      if path.to_string() == "/w/a-link/index.md" {
        Found(OKF_INDEX)
      } else {
        read(path)
      }
    },
    on_real_path=path => {
      if path.to_string() == "/w/a-link" {
        Resolved(kb)
      } else {
        Resolved(path)
      }
    },
  )
  assert_eq(candidate_keys(result), ["kb"])
}
