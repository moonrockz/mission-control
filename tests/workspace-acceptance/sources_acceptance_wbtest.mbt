///|
priv struct SourcesWorld {
  folders : Map[String, Bool]
  files : Map[String, @core.FileText]
  symlinks : Map[String, String]
  realpath_timeouts : Map[String, Bool]
  missing_roots : Map[String, Bool]
  /// Folders that have this many empty subfolders named `d0`, `d1`, and so on.
  bulk_folders : Map[String, Int32]
  /// The files that the machine read, in order.
  reads : Array[String]
  mut last_sources : @app.WorkspaceSources?
  mut previous_sources : @app.WorkspaceSources?
  mut strategy_ids : Array[String]
  mut strategy_error : String?
}

///|
fn SourcesWorld::SourcesWorld() -> SourcesWorld {
  {
    folders: Map([]),
    files: Map([]),
    symlinks: Map([]),
    realpath_timeouts: Map([]),
    missing_roots: Map([]),
    bulk_folders: Map([]),
    reads: [],
    last_sources: None,
    previous_sources: None,
    strategy_ids: [],
    strategy_error: None,
  }
}

///|
fn SourcesWorld::host_env(_self : SourcesWorld) -> @core.HostEnv {
  {
    platform: Linux,
    system_config_dir: None,
    user_config_dir: None,
    env_vars: [("HOME", "/home/ada"), ("XDG_CONFIG_HOME", "/home/ada/.config")],
  }
}

///|
/// True when `key` is one of the generated subfolders of a bulk folder.
fn SourcesWorld::is_bulk_child(self : SourcesWorld, key : String) -> Bool {
  match key.rev_find("/") {
    Some(at) => {
      let name = key[at + 1:].to_owned()
      name.has_prefix("d") &&
      self.bulk_folders.get(key[:at].to_owned()) is Some(_)
    }
    None => false
  }
}

///|
/// True when a folder or a file of the world is below `key`.
fn SourcesWorld::has_descendant(self : SourcesWorld, key : String) -> Bool {
  let prefix = key + "/"
  self.folders.keys().any(p => p.has_prefix(prefix)) ||
  self.files.keys().any(p => p.has_prefix(prefix))
}

///|
fn SourcesWorld::machine(self : SourcesWorld) -> @server.FakeMachine {
  @server.FakeMachine::FakeMachine(
    on_look=path => {
      let key = path.to_string()
      if self.missing_roots.contains(key) {
        Missing
      } else if self.folders.contains(key) ||
        self.is_bulk_child(key) ||
        self.has_descendant(key) {
        Folder
      } else if self.files.contains(key) {
        File
      } else {
        Missing
      }
    },
    on_names=dir => {
      let dir_str = dir.to_string()
      let prefix = if dir_str == "/" { "/" } else { dir_str + "/" }
      let entries : Array[String] = []
      fn collect_from(path : String) {
        guard path.has_prefix(prefix) else { return }
        let rest = path[prefix.length():].to_owned()
        let name = match rest.find("/") {
          Some(at) => rest[:at].to_owned()
          None => rest
        }
        if !name.is_empty() && !entries.contains(name) {
          entries.push(name)
        }
      }
      for p, _ in self.folders {
        collect_from(p)
      }
      for p, _ in self.files {
        collect_from(p)
      }
      if self.bulk_folders.get(dir_str) is Some(count) {
        for i in 0..<count {
          entries.push("d\{i}")
        }
      }
      if entries.is_empty() {
        Missing
      } else {
        Entries(ReadOnlyArray::from_array(entries))
      }
    },
    on_read_file=path => {
      self.reads.push(path.to_string())
      self.files.get(path.to_string()).unwrap_or(Missing)
    },
    on_real_path=path => {
      let key = path.to_string()
      if self.realpath_timeouts.contains(key) {
        TimedOut
      } else if self.missing_roots.contains(key) {
        Missing
      } else if self.symlinks.get(key) is Some(target) {
        let target_fp = @core.FolderPath::FolderPath(target, Linux) catch {
          _ => return Failed("invalid test symlink target")
        }
        Resolved(target_fp)
      } else if self.folders.contains(key) ||
        self.files.contains(key) ||
        self.is_bulk_child(key) ||
        self.has_descendant(key) {
        Resolved(path)
      } else {
        Missing
      }
    },
  )
}

///|
fn in_tree_status_tag(status : @app.InTreeStatus) -> String {
  match status {
    Available => "available"
    EscapesWorkspace => "escapes_workspace"
    Unavailable(_) => "unavailable"
  }
}

///|
fn resolved_status_tag(status : @app.ResolvedMountStatus) -> String {
  match status {
    Available => "available"
    Missing => "missing"
    Unavailable(_) => "unavailable"
  }
}

///|
fn problem_kind_and_origin(problem : @app.SourceProblem) -> (String, String) {
  match problem {
    ConfigReadFailed(origin~, ..) => ("config_read_failed", origin.to_string())
    ConfigParseFailed(origin~, ..) =>
      ("config_parse_failed", origin.to_string())
    ConfigTooLarge(origin~) => ("config_too_large", origin.to_string())
    InvalidMountName(origin~, ..) => ("invalid_mount_name", origin.to_string())
    InvalidBundleEntry(origin~, ..) =>
      ("invalid_bundle_entry", origin.to_string())
    InvalidDiscoverySetting(origin~, ..) =>
      ("invalid_discovery_setting", origin.to_string())
    DiscoveryLimitReached(..) => ("discovery_limit_reached", "")
    DiscoveryScopeUnreadable(..) => ("discovery_scope_unreadable", "")
  }
}

///|
fn bundle_kind_tag(kind : @app.BundleKind) -> String {
  match kind {
    Okf(version~) => "okf \{version}"
    Folder => "folder"
  }
}

///|
fn bundle_status_tag(status : @app.BundleStatus) -> String {
  match status {
    Available => "available"
    EscapesContainer => "escapes_container"
    Unavailable(reason) => "unavailable: \{reason}"
  }
}

///|
fn strategies_tag(ids : ReadOnlyArray[@app.StrategyId]) -> String {
  ids.iter().map(id => id.to_string()).collect().join(", ")
}

///|
fn mount_id_of(
  ws : @app.WorkspaceSources,
  name : String,
) -> @app.SourceId raise {
  for s in ws.sources {
    if s is Mounted(Resolved(m)) && m.name.to_string() == name {
      return m.id
    }
  }
  fail("no resolved mount \{name}")
}

///|
fn bundle_id_at(ws : @app.WorkspaceSources, location : String) -> String {
  for s in ws.sources {
    if s is Bundle(b) && b.location.key() == location {
      return b.id.to_string()
    }
  }
  ""
}

///|
fn SourcesWorld::compose(self : SourcesWorld, raw_root : String) -> Unit raise {
  let root = @core.FolderPath::FolderPath(raw_root, Linux)
  let ws_id = @core.workspace_id_of(root)
  let machine = self.machine()
  let cfg = machine.answer_sync(
    @core.load_workspace_mounts(Some(ws_id), Some(root), self.host_env()),
  )
  let composed = machine.answer_sync(
    @core.compose_workspace_sources(
      ws_id,
      root,
      @core.default_source_adapters(),
      @core.default_mount_providers(),
      cfg.mounts,
      cfg.source_problems(),
      plan=cfg.plan,
    ),
  )
  self.previous_sources = self.last_sources
  self.last_sources = Some(composed.to_wire())
}

///|
impl @moonspec.World for SourcesWorld with fn configure(self, setup) {
  setup.given1("a workspace folder {string}", (path : String) => {
    self.folders[path] = true
  })
  setup.given1("a missing workspace folder {string}", (path : String) => {
    self.missing_roots[path] = true
  })
  setup.given1("folder {string} exists", (path : String) => {
    self.folders[path] = true
  })
  setup.given1("file {string} exists", (path : String) => {
    self.files[path] = Found("")
  })
  setup.given2("path {string} resolves via realpath to {string}", (
    path : String,
    target : String,
  ) => self.symlinks[path] = target)
  setup.given1("realpath times out for {string}", (path : String) => {
    self.realpath_timeouts[path] = true
  })
  setup.given2("config file {string} has text:", (
    path : String,
    doc : @moonspec.DocString,
  ) => self.files[path] = Found(doc.content))
  setup.given1("config file {string} exceeds the size limit", (path : String) => {
    self.files[path] = TooLarge
  })
  setup.given2("file {string} declares okf_version {string}", (
    path : String,
    version : String,
  ) => {
    self.files[path] = Found("---\nokf_version: \"\{version}\"\n---\n# Index\n")
  })
  setup.given2("folder {string} has {int} empty subfolders", (
    path : String,
    count : Int32,
  ) => {
    self.folders[path] = true
    self.bulk_folders[path] = count
  })
  setup.when1("sources are composed for workspace {string}", (raw_root : String) => {
    self.compose(raw_root)
  })
  setup.when1("sources are composed again for workspace {string}", (
    raw_root : String,
  ) => self.compose(raw_root))
  setup.when0("the default strategy list is built", () => {
    self.strategy_ids = @core.default_bundle_strategies()
      .all()
      .iter()
      .map(s => s.id().to_string())
      .collect()
  })
  setup.when1("a strategy list is built with the strategy {string} twice", (
    id : String,
  ) => {
    guard id == "okf-scan" else { fail("the step knows only okf-scan") }
    let built = @core.BundleDiscoveryStrategies::BundleDiscoveryStrategies([
      @core.OkfScanStrategy::OkfScanStrategy(),
      @core.OkfScanStrategy::OkfScanStrategy(),
    ]) catch {
      DuplicateStrategy(strategy) => {
        self.strategy_error = Some(strategy.to_string())
        return
      }
    }
    ignore(built)
  })
  setup.then1("the strategy list is {string}", (expected : String) => {
    @expect.expect(self.strategy_ids.join(", ")).to_equal(expected)
  })
  setup.then1("building the strategy list fails naming {string}", (
    expected : String,
  ) => @expect.expect(self.strategy_error).to_equal(Some(expected)))
  setup.then1("composed sources have {int} in-tree sources", (expected : Int32) => {
    guard self.last_sources is Some(ws) else { fail("no composed sources") }
    let count = ws.sources.iter().filter(s => s is InTree(_)).count()
    @expect.expect(count).to_equal(expected)
  })
  setup.then4(
    "composed sources include in-tree {string} with role {string}, status {string}, and path {string}",
    (name : String, role : String, status : String, path : String) => {
      guard self.last_sources is Some(ws) else { fail("no composed sources") }
      let found = ws.sources
        .iter()
        .any(s => {
          match s {
            InTree(src) =>
              src.name.to_string() == name &&
              src.role.wire_name() == role &&
              in_tree_status_tag(src.status) == status &&
              src.path == path
            Mounted(_) | Bundle(_) => false
          }
        })
      @expect.expect(found, label="in-tree source \{name}").to_equal(true)
    },
  )
  setup.then4(
    "composed sources include resolved mount {string} with trust {string}, status {string}, and path {string}",
    (name : String, trust : String, status : String, path : String) => {
      guard self.last_sources is Some(ws) else { fail("no composed sources") }
      let found = ws.sources
        .iter()
        .any(s => {
          match s {
            Mounted(Resolved(m)) =>
              m.name.to_string() == name &&
              m.trust.wire_name() == trust &&
              resolved_status_tag(m.status) == status &&
              m.resolved_path == path
            _ => false
          }
        })
      @expect.expect(found, label="resolved mount \{name}").to_equal(true)
    },
  )
  setup.then3(
    "composed sources include refused mount {string} with trust {string} and reason {string}",
    (name : String, trust : String, reason : String) => {
      guard self.last_sources is Some(ws) else { fail("no composed sources") }
      let found = ws.sources
        .iter()
        .any(s => {
          match s {
            Mounted(Refused(m)) =>
              m.name.to_string() == name &&
              m.trust.wire_name() == trust &&
              @core.mount_refusal_summary(m.reason) == reason
            _ => false
          }
        })
      @expect.expect(found, label="refused mount \{name}").to_equal(true)
    },
  )
  setup.then1("composed sources have {int} bundles in the workspace", (
    expected : Int32,
  ) => {
    guard self.last_sources is Some(ws) else { fail("no composed sources") }
    let count = ws.sources
      .iter()
      .filter(s => s is Bundle(b) && b.container == Workspace)
      .count()
    @expect.expect(count).to_equal(expected)
  })
  setup.then3(
    "composed sources include bundle {string} in the workspace with kind {string} found by {string}",
    (location : String, kind : String, found_by : String) => {
      guard self.last_sources is Some(ws) else { fail("no composed sources") }
      let found = ws.sources
        .iter()
        .any(s => {
          s is Bundle(b) &&
          b.container == Workspace &&
          b.location.key() == location &&
          bundle_kind_tag(b.kind) == kind &&
          strategies_tag(b.found_by) == found_by
        })
      @expect.expect(found, label="bundle \{location}").to_equal(true)
    },
  )
  setup.then5(
    "composed sources include bundle {string} in mount {string} with kind {string}, found by {string}, and access {string}",
    (
      location : String,
      mount : String,
      kind : String,
      found_by : String,
      access : String,
    ) => {
      guard self.last_sources is Some(ws) else { fail("no composed sources") }
      let mount_id = mount_id_of(ws, mount)
      let found = ws.sources
        .iter()
        .any(s => {
          s is Bundle(b) &&
          b.container == Mount(mount_id) &&
          b.location.key() == location &&
          bundle_kind_tag(b.kind) == kind &&
          strategies_tag(b.found_by) == found_by &&
          b.access.wire_name() == access
        })
      @expect.expect(found, label="bundle \{location} in \{mount}").to_equal(
        true,
      )
    },
  )
  setup.then3(
    "composed sources include bundle {string} in the workspace with status {string} and access {string}",
    (location : String, status : String, access : String) => {
      guard self.last_sources is Some(ws) else { fail("no composed sources") }
      let found = ws.sources
        .iter()
        .any(s => {
          s is Bundle(b) &&
          b.container == Workspace &&
          b.location.key() == location &&
          bundle_status_tag(b.status) == status &&
          b.access.wire_name() == access
        })
      @expect.expect(found, label="bundle \{location}").to_equal(true)
    },
  )
  setup.then1("composed sources have no bundle at {string}", (location : String) => {
    guard self.last_sources is Some(ws) else { fail("no composed sources") }
    let found = ws.sources
      .iter()
      .any(s => s is Bundle(b) && b.location.key() == location)
    @expect.expect(found, label="bundle \{location}").to_equal(false)
  })
  setup.then2("composed sources have {int} bundles at {string}", (
    expected : Int32,
    location : String,
  ) => {
    guard self.last_sources is Some(ws) else { fail("no composed sources") }
    let count = ws.sources
      .iter()
      .filter(s => s is Bundle(b) && b.location.key() == location)
      .count()
    @expect.expect(count).to_equal(expected)
  })
  setup.then2("composed sources have no bundle at {string} in mount {string}", (
    location : String,
    mount : String,
  ) => {
    guard self.last_sources is Some(ws) else { fail("no composed sources") }
    let mount_id = mount_id_of(ws, mount)
    let found = ws.sources
      .iter()
      .any(s => {
        s is Bundle(b) &&
        b.container == Mount(mount_id) &&
        b.location.key() == location
      })
    @expect.expect(found, label="bundle \{location}").to_equal(false)
  })
  setup.then1("composed sources include a mounted source {string}", (
    mount : String,
  ) => {
    guard self.last_sources is Some(ws) else { fail("no composed sources") }
    let found = ws.sources
      .iter()
      .any(s => s is Mounted(Resolved(m)) && m.name.to_string() == mount)
    @expect.expect(found, label="mount \{mount}").to_equal(true)
  })
  setup.then1("both replies give the bundle {string} the same identifier", (
    location : String,
  ) => {
    guard self.last_sources is Some(now) else { fail("no composed sources") }
    guard self.previous_sources is Some(before) else {
      fail("no earlier composed sources")
    }
    let a = bundle_id_at(before, location)
    let b = bundle_id_at(now, location)
    @expect.expect(a.is_empty(), label="bundle found").to_equal(false)
    @expect.expect(a).to_equal(b)
  })
  setup.then1("no file below {string} was read", (folder : String) => {
    let hit = self.reads.iter().any(r => r.has_prefix(folder + "/"))
    @expect.expect(hit, label="read below \{folder}").to_equal(false)
  })
  setup.then2("composed problems include {string} naming {string}", (
    kind : String,
    text : String,
  ) => {
    guard self.last_sources is Some(ws) else { fail("no composed sources") }
    let found = ws.problems
      .iter()
      .any(p => {
        let (k, _) = problem_kind_and_origin(p)
        k == kind &&
        p.to_json().stringify().to_lower().contains(text.to_lower())
      })
    @expect.expect(found, label="problem \{kind} naming \{text}").to_equal(true)
  })
  setup.then2("composed problems include {string} for {string}", (
    kind : String,
    origin : String,
  ) => {
    guard self.last_sources is Some(ws) else { fail("no composed sources") }
    let found = ws.problems
      .iter()
      .any(p => {
        let (k, o) = problem_kind_and_origin(p)
        k == kind && o == origin
      })
    @expect.expect(found, label="problem \{kind}").to_equal(true)
  })
}

///|
async test "acceptance: composed workspace sources and layered mounts (SRC-2, SRC-3)" {
  @moonspec.run_or_fail(
    () => SourcesWorld::SourcesWorld(),
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "workspace-acceptance/features/workspace_sources.feature",
      ),
    ]),
  )
}

///|
async test "acceptance: bundle discovery (BDL-1)" {
  @moonspec.run_or_fail(
    () => SourcesWorld::SourcesWorld(),
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "workspace-acceptance/features/bundle_discovery.feature",
      ),
    ]),
  )
}

///|
async test "async answer composes workspace sources and mounts over Machine" {
  let world = SourcesWorld::SourcesWorld()
  world.folders["/code/payments"] = true
  world.folders["/code/payments/openspec"] = true
  world.folders["/org/pci-kb"] = true
  world.files["/home/ada/.config/mission-control/mission-control.toml"] = Found(
    (
      #|[workspace.mounts.org-kb]
      #|kind = "folder"
      #|role = "knowledge-base"
      #|path = "/org/pci-kb"
    ),
  )
  let root = @core.FolderPath::FolderPath("/code/payments", Linux)
  let ws_id = @core.workspace_id_of(root)
  let machine = world.machine() as &@server.Machine
  let cfg = @server.answer(
    @core.load_workspace_mounts(Some(ws_id), Some(root), world.host_env()),
    machine,
  )
  let composed = @server.answer(
    @core.compose_workspace_sources(
      ws_id,
      root,
      @core.default_source_adapters(),
      @core.default_mount_providers(),
      cfg.mounts,
      cfg.source_problems(),
      plan=cfg.plan,
    ),
    machine,
  )
  // The OpenSpec folder, the mount, and the root bundle of the mount.
  @expect.expect(composed.sources.length()).to_equal(3)
}
