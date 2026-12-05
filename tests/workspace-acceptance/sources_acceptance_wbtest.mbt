///|
priv struct SourcesWorld {
  folders : Map[String, Bool]
  files : Map[String, @core.FileText]
  symlinks : Map[String, String]
  realpath_timeouts : Map[String, Bool]
  missing_roots : Map[String, Bool]
  mut last_sources : @app.WorkspaceSources?
}

///|
fn SourcesWorld::SourcesWorld() -> SourcesWorld {
  {
    folders: Map([]),
    files: Map([]),
    symlinks: Map([]),
    realpath_timeouts: Map([]),
    missing_roots: Map([]),
    last_sources: None,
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
fn SourcesWorld::machine(self : SourcesWorld) -> @server.FakeMachine {
  @server.FakeMachine::FakeMachine(
    on_look=path => {
      let key = path.to_string()
      if self.missing_roots.contains(key) {
        Missing
      } else if self.folders.contains(key) {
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
      if entries.is_empty() {
        Missing
      } else {
        Entries(ReadOnlyArray::from_array(entries))
      }
    },
    on_read_file=path => self.files.get(path.to_string()).unwrap_or(Missing),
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
      } else if self.folders.contains(key) || self.files.contains(key) {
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
  }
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
  setup.when1("sources are composed for workspace {string}", (raw_root : String) => {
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
        cfg.problems,
      ),
    )
    self.last_sources = Some(composed.to_wire())
  })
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
            Mounted(_) => false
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
      cfg.problems,
    ),
    machine,
  )
  @expect.expect(composed.sources.length()).to_equal(2)
}
