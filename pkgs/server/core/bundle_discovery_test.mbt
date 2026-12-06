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
      ReadFile(path, next) => {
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
  result.candidates
  .iter()
  .map(c => "\{c.location.key()}@\{c.strategy}")
  .collect()
}

///|
test "declared gives the mount root and the declared workspace folders" {
  let strategy = @core.DeclaredRootsStrategy::DeclaredRootsStrategy()
  let mount_id = @app.SourceId::SourceId("urn:mc:src:kb-1a2b3c4d")
  let mount = run_discovery_inquiry(
    strategy.discover(discovery_scope(container=Mount(mount_id))),
  )
  assert_eq(candidate_keys(mount), [".@declared"])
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
  assert_eq(candidate_keys(workspace), [
    "glossary@declared", "kb/finance@declared",
  ])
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
  assert_eq(candidate_keys(result), [".@legacy", "notes@legacy"])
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
  assert_eq(candidate_keys(result), ["openspec@legacy"])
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
  assert_eq(keys[0], "f00@legacy")
  assert_eq(keys[63], "f63@legacy")
  assert_eq(result.problems.length(), 1)
  guard result.problems[0] is LimitReached(limit~) else {
    fail("expected LimitReached")
  }
  assert_eq(limit, 64)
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
  assert_eq(candidate_keys(result), [".@legacy"])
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
    "kb/bundles/morphir/morphir-cli@okf-scan", "kb/bundles/morphir/morphir-ir@okf-scan",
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
  assert_eq(candidate_keys(result), ["kb/finance@okf-scan"])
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
  assert_eq(candidate_keys(result), ["a@okf-scan"])
  assert_eq(result.problems, [LimitReached(limit=8192)])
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
  assert_eq(result.problems, [LimitReached(limit=32)])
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
  assert_eq(candidate_keys(result), ["aaa@legacy", "zz@legacy"])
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
