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
      RealPath(path, next) => step = next(Resolved(path))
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
