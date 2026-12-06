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
