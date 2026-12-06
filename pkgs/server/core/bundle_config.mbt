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
/// Reads the table at `key` from one file. Returns `None` when the key is absent.
fn single_file_table_json(
  raw_path : String,
  text : String,
  role : @config.FileRole,
  key : String,
) -> Json? raise @config.ConfigError {
  let value = @config.parse_file(mount_formats(), raw_path, text)
  let cfg = @config.build([
    @config.ConfigSource::parsed_file(raw_path, value, role~),
  ])
  let wrapped : Json? = Some(@config.get_json(cfg, key)) catch {
    KeyNotFound(..) => None
    err => raise err
  }
  match wrapped {
    Some(Object(fields)) => fields.get("value")
    other => other
  }
}

///|
/// Reads `workspace.bundles` and `workspace.discovery` from one file into `acc`.
/// A file that cannot be parsed is skipped: the mount extractor reports it.
fn extract_file_discovery(
  raw_path : String,
  text : String,
  role : @config.FileRole,
  platform : Platform,
  acc : DiscoveryLayers,
  problems : Array[@app.SourceProblem],
) -> Unit {
  let origin = display_origin_of(raw_path, platform)
  let tier = trust_tier_of_file_role(role)
  let bundles : Result[Json?, @config.ConfigError] = Ok(
    single_file_table_json(raw_path, text, role, "workspace.bundles"),
  ) catch {
    err => Err(err)
  }
  if bundles is Ok(Some(Object(entries))) {
    read_bundle_entries(entries, tier, origin, acc, problems)
  }
  let discovery : Result[Json?, @config.ConfigError] = Ok(
    single_file_table_json(raw_path, text, role, "workspace.discovery"),
  ) catch {
    err => Err(err)
  }
  if discovery is Ok(Some(Object(fields))) {
    read_discovery_setting(
      fields,
      "okf-scan",
      tier,
      origin,
      acc.okf_scan,
      problems,
    )
    read_discovery_setting(fields, "legacy", tier, origin, acc.legacy, problems)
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
