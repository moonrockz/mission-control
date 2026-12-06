///|
/// One setting or declared root that a configuration file gave, with its trust tier.
priv struct TieredDeclared {
  tier : @app.TrustTier
  root : DeclaredRoot
}

///|
/// The `workspace.bundles` and `workspace.discovery` values of all trust layers.
/// A pass adds the values of each file. `to_plan` picks the winner by trust tier.
priv struct DiscoveryLayers {
  okf_scan : Array[(@app.TrustTier, Bool)]
  legacy : Array[(@app.TrustTier, Bool)]
  declared : Array[TieredDeclared]
}

///|
fn DiscoveryLayers::new() -> DiscoveryLayers {
  { okf_scan: [], legacy: [], declared: [], }
}

///|
/// The precedence of a tier. A higher number wins.
fn tier_rank(tier : @app.TrustTier) -> Int32 {
  match tier {
    SystemMount => 0
    UserMount => 1
    ProjectMount => 2
    LocalMount => 3
  }
}

///|
/// The value of the highest tier. A later value of the same tier wins.
fn winning_setting(values : Array[(@app.TrustTier, Bool)]) -> Bool {
  let mut best : (@app.TrustTier, Bool)? = None
  for value in values {
    match best {
      Some(current) if tier_rank(current.0) > tier_rank(value.0) => ()
      _ => best = Some(value)
    }
  }
  match best {
    Some(value) => value.1
    None => true
  }
}

///|
/// Adds a declared root. It replaces an entry with the same name from the same or a lower tier.
fn DiscoveryLayers::add_declared(
  self : DiscoveryLayers,
  tier : @app.TrustTier,
  root : DeclaredRoot,
) -> Unit {
  for i in 0..<self.declared.length() {
    let current = self.declared[i]
    if current.root.name == root.name {
      if tier_rank(current.tier) <= tier_rank(tier) {
        self.declared[i] = { tier, root, }
      }
      return
    }
  }
  self.declared.push({ tier, root, })
}

///|
/// Builds the plan. `okf-scan` and `legacy` are on unless a file turns them off.
fn DiscoveryLayers::to_plan(self : DiscoveryLayers) -> DiscoveryPlan {
  {
    okf_scan: winning_setting(self.okf_scan),
    legacy: winning_setting(self.legacy),
    declared: ReadOnlyArray::from_array(self.declared.map(d => d.root)),
  }
}

///|
/// Reads `workspace.bundles` and `workspace.discovery` from one file into `acc`.
/// The caller parses the file once and reports a parse error.
fn extract_file_discovery(
  cfg : @config.Config,
  raw_path : String,
  role : @config.FileRole,
  platform : Platform,
  acc : DiscoveryLayers,
  problems : Array[@app.SourceProblem],
) -> Unit {
  let origin = display_origin_of(raw_path, platform)
  let tier = trust_tier_of_file_role(role)
  let bundles : Result[Json?, @config.ConfigError] = Ok(
    config_table_json(cfg, "workspace.bundles"),
  ) catch {
    err => Err(err)
  }
  match bundles {
    Ok(Some(Object(entries))) =>
      read_bundle_entries(entries, tier, origin, acc, problems)
    Ok(Some(_)) =>
      problems.push(
        @app.SourceProblem::InvalidBundleEntry(
          origin~,
          name="workspace.bundles",
          reason="expected a table of named bundles",
        ),
      )
    Ok(None) | Err(_) => ()
  }
  let discovery : Result[Json?, @config.ConfigError] = Ok(
    config_table_json(cfg, "workspace.discovery"),
  ) catch {
    err => Err(err)
  }
  match discovery {
    Ok(Some(Object(fields))) => {
      report_unknown_discovery_keys(fields, origin, problems)
      read_discovery_setting(
        fields,
        "okf-scan",
        tier,
        origin,
        acc.okf_scan,
        problems,
      )
      read_discovery_setting(
        fields,
        "legacy",
        tier,
        origin,
        acc.legacy,
        problems,
      )
    }
    Ok(Some(_)) =>
      problems.push(
        @app.SourceProblem::InvalidDiscoverySetting(
          origin~,
          key="workspace.discovery",
          reason="expected a table of discovery settings",
        ),
      )
    Ok(None) | Err(_) => ()
  }
}

///|
/// The keys of `[workspace.discovery]`.
let discovery_keys : Array[String] = ["okf-scan", "legacy"]

///|
/// The keys of a `[workspace.bundles.<name>]` entry.
let bundle_entry_keys : Array[String] = ["path"]

///|
/// The keys of `fields` that are not in `known`, sorted by character.
fn unknown_keys(
  fields : Map[String, Json],
  known : Array[String],
) -> Array[String] {
  let keys : Array[String] = fields
    .keys()
    .filter(key => !known.contains(key))
    .collect()
  keys.sort_by(compare_names)
  keys
}

///|
/// Reports each key of `[workspace.discovery]` that the server does not know.
/// The defaults stay for the settings that the file does not give.
fn report_unknown_discovery_keys(
  fields : Map[String, Json],
  origin : @app.ConfigOrigin,
  problems : Array[@app.SourceProblem],
) -> Unit {
  for key in unknown_keys(fields, discovery_keys) {
    problems.push(
      @app.SourceProblem::InvalidDiscoverySetting(
        origin~,
        key~,
        reason="`\{key}` is not a discovery setting; use okf-scan or legacy",
      ),
    )
  }
}

///|
fn read_discovery_setting(
  fields : Map[String, Json],
  key : String,
  tier : @app.TrustTier,
  origin : @app.ConfigOrigin,
  dest : Array[(@app.TrustTier, Bool)],
  problems : Array[@app.SourceProblem],
) -> Unit {
  match fields.get(key) {
    None => ()
    Some(True) => dest.push((tier, true))
    Some(False) => dest.push((tier, false))
    Some(_) =>
      problems.push(
        @app.SourceProblem::InvalidDiscoverySetting(
          origin~,
          key~,
          reason="expected true or false",
        ),
      )
  }
}

///|
fn read_bundle_entries(
  entries : Map[String, Json],
  tier : @app.TrustTier,
  origin : @app.ConfigOrigin,
  acc : DiscoveryLayers,
  problems : Array[@app.SourceProblem],
) -> Unit {
  let names : Array[String] = entries.keys().collect()
  names.sort_by(compare_names)
  for raw_name in names {
    guard entries.get(raw_name) is Some(entry) else { continue }
    let refuse = reason => {
      problems.push(
        @app.SourceProblem::InvalidBundleEntry(origin~, name=raw_name, reason~),
      )
    }
    let parsed_name : Result[@app.SourceName, @app.SourceNameError] = Ok(
      @app.SourceName::SourceName(raw_name),
    ) catch {
      err => Err(err)
    }
    let name = match parsed_name {
      Ok(name) => name
      Err(InvalidSourceName(rule~, ..)) => {
        refuse("name " + source_name_rule_message(rule))
        continue
      }
    }
    if tier is (SystemMount | UserMount) {
      refuse("use a mount for a folder outside the workspace")
      continue
    }
    guard entry is Object(fields) else {
      refuse("expected a table with a path")
      continue
    }
    // Report an unknown key and continue, as for a mount.
    for key in unknown_keys(fields, bundle_entry_keys) {
      refuse("`\{key}` is not a bundle setting; the server ignores it")
    }
    let raw_path = match fields.get("path") {
      Some(String(path)) => path
      Some(_) => {
        refuse("path must be a string")
        continue
      }
      None => {
        refuse("path is required")
        continue
      }
    }
    let parsed_path : Result[@app.TreePath, @app.TreePathError] = Ok(
      @app.TreePath::TreePath(raw_path),
    ) catch {
      err => Err(err)
    }
    match parsed_path {
      Ok(path) => acc.add_declared(tier, { name, path, origin, })
      Err(err) => refuse(@app.MountRefusalReason::InvalidPath(err).summary())
    }
  }
}
