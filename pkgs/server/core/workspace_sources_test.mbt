///|
fn[T] run_source_inquiry(
  inquiry : @core.Inquiry[T],
  on_look~ : (@core.FolderPath) -> @core.Looked = _ => Missing,
  on_names~ : (@core.FolderPath) -> @core.Listing = _ => Entries([]),
  on_read~ : (@core.FolderPath) -> @core.FileText = _ => Missing,
  on_real~ : (@core.FolderPath) -> @core.RealPathAnswer = p => Resolved(p),
) -> T {
  let mut step = inquiry
  while true {
    match step {
      Done(value) => return value
      Run(_, next) => step = next(NotInstalled)
      Look(path, next) => step = next(on_look(path))
      Names(path, next) => step = next(on_names(path))
      ReadFile(path, next) => step = next(on_read(path))
      RealPath(path, next) => step = next(on_real(path))
    }
  }
  panic()
}

///|
test "compose_workspace_sources discovers in-tree OpenSpec, root OKF, subdir OKF, and .mission-control/dictionary with symlink checks" {
  let root = @core.FolderPath::FolderPath("/code/payments", Linux)
  let ws_id = @core.workspace_id_of(root)
  let etc = @core.FolderPath::FolderPath("/etc", Linux)
  let result = run_source_inquiry(
    @core.compose_workspace_sources(
      ws_id,
      root,
      @core.default_source_adapters(),
      @core.default_mount_providers(),
      [],
      [],
    ),
    on_look=path => {
      match path.to_string() {
        "/code/payments"
        | "/code/payments/docs"
        | "/code/payments/openspec"
        | "/code/payments/.mission-control/dictionary" => Folder
        "/code/payments/index.md" | "/code/payments/docs/index.md" => File
        _ => Missing
      }
    },
    on_names=path => {
      if path.to_string() == "/code/payments" {
        Entries([".git", "docs", "openspec", "dictionary"])
      } else {
        Missing
      }
    },
    on_read=path => {
      if path.to_string() == "/code/payments/index.md" {
        Found(OKF_INDEX)
      } else {
        Missing
      }
    },
    on_real=path => {
      if path.to_string() == "/code/payments/openspec" {
        Resolved(etc)
      } else {
        Resolved(path)
      }
    },
  )
  let wire = result.to_wire()
  assert_eq(wire.sources.length(), 4)
  // openspec symlink to /etc is marked EscapesWorkspace keeping lexical path only.
  guard wire.sources[0] is InTree(os_src) else {
    fail("expected in-tree openspec")
  }
  assert_eq(os_src.status, EscapesWorkspace)
  assert_eq(os_src.path, "/code/payments/openspec")
  guard wire.sources[1] is InTree(dict_src) else {
    fail("expected .mission-control/dictionary source")
  }
  assert_eq(dict_src.role, Dictionary)
  assert_eq(dict_src.path, "/code/payments/.mission-control/dictionary")
  // The root and docs/ are bundles; top-level dictionary/ has no index.md.
  assert_eq(bundle_summaries(wire), [
    "kb-root workspace:. okf 0.3 [okf-scan, legacy] rw available", "docs workspace:docs folder [legacy] rw available",
  ])
}

///|
/// A fake tree: each folder in `dirs` and each file in `files` (path and text).
fn source_tree(
  dirs : Array[String],
  files : Array[(String, String)],
) -> (
  (@core.FolderPath) -> @core.Looked,
  (@core.FolderPath) -> @core.Listing,
  (@core.FolderPath) -> @core.FileText,
) {
  let look = fn(path : @core.FolderPath) -> @core.Looked {
    let text = path.to_string()
    if dirs.contains(text) {
      Folder
    } else if files.iter().any(file => file.0 == text) {
      File
    } else {
      Missing
    }
  }
  let names = fn(path : @core.FolderPath) -> @core.Listing {
    guard dirs.contains(path.to_string()) else { return Missing }
    let prefix = path.to_string() + "/"
    let children : Array[String] = []
    for entry in dirs + files.map(file => file.0) {
      if entry.has_prefix(prefix) {
        let rest = entry[prefix.length():].to_owned()
        if !rest.contains("/") {
          children.push(rest)
        }
      }
    }
    Entries(ReadOnlyArray::from_array(children))
  }
  let read = fn(path : @core.FolderPath) -> @core.FileText {
    match files.iter().find_first(file => file.0 == path.to_string()) {
      Some((_, text)) => Found(text)
      None => Missing
    }
  }
  (look, names, read)
}

///|
/// One line for each bundle: name, container:location, kind, strategies, access and status.
fn bundle_summaries(wire : @app.WorkspaceSources) -> Array[String] {
  wire.sources
  .iter()
  .filter_map(source => {
    if source is Bundle(bundle) {
      Some(bundle)
    } else {
      None
    }
  })
  .map(bundle => {
    let container = match bundle.container {
      Workspace => "workspace"
      Mount(_) => "mount"
    }
    let kind = match bundle.kind {
      Okf(version~) => "okf \{version}"
      Folder => "folder"
    }
    let access = match bundle.access {
      ReadOnly => "ro"
      ReadWrite => "rw"
    }
    let status = match bundle.status {
      Available => "available"
      EscapesContainer => "escapes"
      Unavailable(reason) => "unavailable (\{reason})"
    }
    let found_by = bundle.found_by.iter().map(s => s.to_string()).collect()
    "\{bundle.name} \{container}:\{bundle.location.key()} \{kind} [\{found_by.join(", ")}] \{access} \{status}"
  })
  .collect()
}

///|
test "compose_workspace_sources reports the design worked example" {
  let root = @core.FolderPath::FolderPath("/code/payments", Linux)
  let ws_id = @core.workspace_id_of(root)
  let project = @app.ConfigOrigin::ConfigOrigin(
    "/code/payments/mission-control.toml",
  )
  let user = @app.ConfigOrigin::ConfigOrigin(
    "/home/ada/.config/mission-control/mission-control.toml",
  )
  let mounts : ReadOnlyArray[@core.EvaluatedMount] = [
    Accepted({
      name: @app.SourceName::SourceName("org-kb"),
      kind: @app.MountKind::folder(),
      role: KnowledgeBase,
      grant: Trusted(
        tier=User,
        target=HostPath(@core.FolderPath::FolderPath("/org/kb", Linux)),
        access=ReadOnly,
      ),
      origin: user,
    }),
  ]
  let plan : @core.DiscoveryPlan = {
    okf_scan: true,
    legacy: true,
    declared: [
      {
        name: @app.SourceName::SourceName("glossary"),
        path: @app.TreePath::TreePath("glossary"),
        origin: project,
      },
    ],
  }
  let (look, names, read) = source_tree(
    [
      "/code/payments", "/code/payments/openspec", "/code/payments/glossary", "/code/payments/notes",
      "/code/payments/kb", "/code/payments/kb/finance", "/code/payments/kb/finance/fx",
      "/code/payments/node_modules", "/code/payments/node_modules/x", "/org/kb",
      "/org/kb/bundles", "/org/kb/bundles/fx",
    ],
    [
      (
        "/code/payments/mission-control.toml", "[workspace.bundles.glossary]\npath = \"glossary\"\n",
      ),
      ("/code/payments/notes/index.md", "# Notes\n"),
      ("/code/payments/kb/finance/index.md", OKF_INDEX),
      ("/code/payments/kb/finance/fx/index.md", OKF_INDEX),
      ("/code/payments/node_modules/x/index.md", OKF_INDEX),
      ("/org/kb/bundles/fx/index.md", OKF_INDEX),
    ],
  )
  let result = run_source_inquiry(
    @core.compose_workspace_sources(
      ws_id,
      root,
      @core.default_source_adapters(),
      @core.default_mount_providers(),
      mounts,
      [],
      plan~,
    ),
    on_look=look,
    on_names=names,
    on_read=read,
  )
  let wire = result.to_wire()
  assert_eq(wire.sources.length(), 7)
  guard wire.sources[0] is InTree(openspec) else {
    fail("expected the in-tree openspec source first")
  }
  assert_eq(openspec.role, Intent)
  guard wire.sources[1] is Mounted(Resolved(org_kb)) else {
    fail("expected the org-kb mount after the in-tree sources")
  }
  assert_false(
    wire.sources
    .iter()
    .any(s => s is InTree(src) && src.adapter == @app.AdapterId::okf()),
  )
  assert_eq(bundle_summaries(wire), [
    "glossary workspace:glossary folder [declared] rw available", "finance workspace:kb/finance okf 0.3 [okf-scan] rw available",
    "notes workspace:notes folder [legacy] rw available", "org-kb mount:. folder [declared] ro available",
    "fx mount:bundles/fx okf 0.3 [okf-scan] ro available",
  ])
  guard wire.sources[6] is Bundle(fx) else { fail("expected the fx bundle") }
  assert_eq(fx.container, Mount(org_kb.id))
  assert_eq(fx.path, "/org/kb/bundles/fx")
  assert_eq(result.problems.length(), 0)
}

///|
test "a folder found by two strategies is one bundle" {
  let root = @core.FolderPath::FolderPath("/code/payments", Linux)
  let (look, names, read) = source_tree(
    ["/code/payments", "/code/payments/kb"],
    [("/code/payments/kb/index.md", OKF_INDEX)],
  )
  let result = run_source_inquiry(
    @core.compose_workspace_sources(
      @core.workspace_id_of(root),
      root,
      @core.default_source_adapters(),
      @core.default_mount_providers(),
      [],
      [],
    ),
    on_look=look,
    on_names=names,
    on_read=read,
  )
  assert_eq(bundle_summaries(result.to_wire()), [
    "kb workspace:kb okf 0.3 [okf-scan, legacy] rw available",
  ])
}

///|
test "kind comes from the folder, not the strategy" {
  let root = @core.FolderPath::FolderPath("/code/payments", Linux)
  let plan : @core.DiscoveryPlan = {
    okf_scan: false,
    legacy: false,
    declared: [
      {
        name: @app.SourceName::SourceName("finance"),
        path: @app.TreePath::TreePath("kb/finance"),
        origin: @app.ConfigOrigin::ConfigOrigin(
          "/code/payments/mission-control.toml",
        ),
      },
    ],
  }
  let (look, names, read) = source_tree(
    ["/code/payments", "/code/payments/kb", "/code/payments/kb/finance"],
    [("/code/payments/kb/finance/index.md", OKF_INDEX)],
  )
  let result = run_source_inquiry(
    @core.compose_workspace_sources(
      @core.workspace_id_of(root),
      root,
      @core.default_source_adapters(),
      @core.default_mount_providers(),
      [],
      [],
      plan~,
    ),
    on_look=look,
    on_names=names,
    on_read=read,
  )
  assert_eq(bundle_summaries(result.to_wire()), [
    "finance workspace:kb/finance okf 0.3 [declared] rw available",
  ])
}

///|
test "project mount over a workspace folder gives one bundle" {
  let root = @core.FolderPath::FolderPath("/code/payments", Linux)
  let mounts : ReadOnlyArray[@core.EvaluatedMount] = [
    Accepted({
      name: @app.SourceName::SourceName("shared-kb"),
      kind: @app.MountKind::folder(),
      role: KnowledgeBase,
      grant: Confined(tier=Project, target=@app.TreePath::TreePath("shared/kb")),
      origin: @app.ConfigOrigin::ConfigOrigin(
        "/code/payments/mission-control.toml",
      ),
    }),
  ]
  let (look, names, read) = source_tree(
    [
      "/code/payments", "/code/payments/shared", "/code/payments/shared/kb", "/code/payments/shared/kb/finance",
    ],
    [("/code/payments/shared/kb/finance/index.md", OKF_INDEX)],
  )
  let result = run_source_inquiry(
    @core.compose_workspace_sources(
      @core.workspace_id_of(root),
      root,
      @core.default_source_adapters(),
      @core.default_mount_providers(),
      mounts,
      [],
      // Legacy would also find finance/index.md in the mount scope.
      plan={ ..@core.DiscoveryPlan::default(), legacy: false, },
    ),
    on_look=look,
    on_names=names,
    on_read=read,
  )
  let wire = result.to_wire()
  guard wire.sources[0] is Mounted(Resolved(mount)) else {
    fail("expected the shared-kb mount")
  }
  assert_eq(bundle_summaries(wire), [
    "shared-kb mount:. folder [declared] ro available", "finance mount:finance okf 0.3 [okf-scan] ro available",
  ])
  guard wire.sources[2] is Bundle(finance) else {
    fail("expected the finance bundle")
  }
  assert_eq(finance.container, Mount(mount.id))
  assert_eq(finance.path, "/code/payments/shared/kb/finance")
}

///|
test "plan turns off legacy" {
  let root = @core.FolderPath::FolderPath("/code/payments", Linux)
  let (look, names, read) = source_tree(
    ["/code/payments", "/code/payments/notes"],
    [("/code/payments/notes/index.md", "# Notes\n")],
  )
  let run = fn(plan : @core.DiscoveryPlan) {
    run_source_inquiry(
      @core.compose_workspace_sources(
        @core.workspace_id_of(root),
        root,
        @core.default_source_adapters(),
        @core.default_mount_providers(),
        [],
        [],
        plan~,
      ),
      on_look=look,
      on_names=names,
      on_read=read,
    ).to_wire()
  }
  assert_eq(bundle_summaries(run(@core.DiscoveryPlan::default())), [
    "notes workspace:notes folder [legacy] rw available",
  ])
  assert_eq(
    bundle_summaries(run({ ..@core.DiscoveryPlan::default(), legacy: false, })),
    [],
  )
}

///|
test "LocalFolderMountProvider enforces symlink containment for ProjectMount and resolves trusted mounts even when workspace is Missing" {
  let root = @core.FolderPath::FolderPath("/code/payments", Linux)
  let ws_id = @core.workspace_id_of(root)
  let proj_origin = @app.ConfigOrigin::ConfigOrigin(
    "/code/payments/mission-control.toml",
  )
  let user_origin = @app.ConfigOrigin::ConfigOrigin(
    "/home/ada/.config/mission-control/mission-control.toml",
  )
  let org_kb_path = @core.FolderPath::FolderPath("/org/pci-kb", Linux)
  let mounts : ReadOnlyArray[@core.EvaluatedMount] = [
    Accepted({
      name: @app.SourceName::SourceName("org-kb"),
      kind: @app.MountKind::folder(),
      role: KnowledgeBase,
      grant: Trusted(tier=User, target=HostPath(org_kb_path), access=ReadOnly),
      origin: user_origin,
    }),
    Accepted({
      name: @app.SourceName::SourceName("symlink-escape"),
      kind: @app.MountKind::folder(),
      role: Dictionary,
      grant: Confined(
        tier=Project,
        target=@app.TreePath::TreePath("shared/link"),
      ),
      origin: proj_origin,
    }),
    Accepted({
      name: @app.SourceName::SourceName("s3-bucket"),
      kind: @app.MountKind::MountKind("s3"),
      role: Policy,
      grant: Confined(tier=Project, target=@app.TreePath::TreePath("policy")),
      origin: proj_origin,
    }),
  ]
  // Present workspace with committed symlink shared/link -> /etc
  let etc = @core.FolderPath::FolderPath("/etc", Linux)
  let present_res = run_source_inquiry(
    @core.compose_workspace_sources(
      ws_id,
      root,
      @core.default_source_adapters(),
      @core.default_mount_providers(),
      mounts,
      [],
      strategies=@core.BundleDiscoveryStrategies::BundleDiscoveryStrategies([]),
    ),
    on_look=path => {
      match path.to_string() {
        "/org/pci-kb" | "/code/payments/shared/link" => Folder
        _ => Missing
      }
    },
    on_real=path => {
      if path.to_string() == "/code/payments/shared/link" {
        Resolved(etc)
      } else {
        Resolved(path)
      }
    },
  )
  assert_eq(present_res.sources.length(), 3)
  guard present_res.sources[0] is Mounted(Resolved(org_m)) else {
    fail("expected resolved org-kb")
  }
  assert_eq(org_m.status, Available)
  guard present_res.sources[1] is Mounted(Refused(esc_m)) else {
    fail("expected refused symlink escape")
  }
  assert_eq(esc_m.reason, EscapesWorkspace)
  guard present_res.sources[2] is Mounted(Refused(s3_m)) else {
    fail("expected refused unknown mount kind")
  }
  assert_eq(s3_m.reason, UnknownMountKind(@app.MountKind::MountKind("s3")))

  // Missing workspace skips in-tree adapters but still resolves UserMount HostPath.
  let missing_res = run_source_inquiry(
    @core.compose_workspace_sources(
      ws_id,
      root,
      @core.default_source_adapters(),
      @core.default_mount_providers(),
      mounts,
      [],
      strategies=@core.BundleDiscoveryStrategies::BundleDiscoveryStrategies([]),
    ),
    on_look=path => {
      if path.to_string() == "/org/pci-kb" {
        Folder
      } else {
        Missing
      }
    },
    on_real=path => if path == root { Missing } else { Resolved(path) },
  )
  guard missing_res.sources[0] is Mounted(Resolved(m0)) else {
    fail("expected resolved user mount on missing workspace")
  }
  assert_eq(m0.status, Available)
  guard missing_res.sources[1] is Mounted(Resolved(m1)) else {
    fail("expected missing relative mount on missing workspace")
  }
  assert_eq(m1.status, Missing)
}

///|
test "SourceId derivation is scoped by workspace and trust tier" {
  let ws1 = @core.workspace_id_of(
    @core.FolderPath::FolderPath("/code/payments", Linux),
  )
  let ws2 = @core.workspace_id_of(
    @core.FolderPath::FolderPath("/worktrees/payments-billing", Linux),
  )
  let name = @app.SourceName::SourceName("openspec")
  let loc = @app.InTreeLocation::Subpath(@app.TreePath::TreePath("openspec"))
  let id1 = @core.source_id_in_tree(ws1, @app.AdapterId::openspec(), name, loc)
  let id2 = @core.source_id_in_tree(ws2, @app.AdapterId::openspec(), name, loc)
  assert_not_eq(id1, id2)

  let m_name = @app.SourceName::SourceName("org-kb")
  let user_id = @core.source_id_mounted(
    ws1,
    UserMount,
    Some(@app.MountKind::folder()),
    m_name,
  )
  let proj_id = @core.source_id_mounted(
    ws1,
    ProjectMount,
    Some(@app.MountKind::folder()),
    m_name,
  )
  assert_not_eq(user_id, proj_id)
}

///|
test "LocalFolderMountProvider runs RealPath before Look so symlink to external file is refused as EscapesWorkspace without oracle" {
  let root = @core.FolderPath::FolderPath("/code/payments", Linux)
  let ws_id = @core.workspace_id_of(root)
  let proj_origin = @app.ConfigOrigin::ConfigOrigin(
    "/code/payments/mission-control.toml",
  )
  let passwd = @core.FolderPath::FolderPath("/etc/passwd", Linux)
  let mounts : ReadOnlyArray[@core.EvaluatedMount] = [
    Accepted({
      name: @app.SourceName::SourceName("passwd-link"),
      kind: @app.MountKind::folder(),
      role: Dictionary,
      grant: Confined(
        tier=Project,
        target=@app.TreePath::TreePath("shared/link"),
      ),
      origin: proj_origin,
    }),
  ]
  let looked_paths : Array[String] = []
  let res = run_source_inquiry(
    @core.compose_workspace_sources(
      ws_id,
      root,
      @core.SourceAdapters::SourceAdapters([]),
      @core.default_mount_providers(),
      mounts,
      [],
      strategies=@core.BundleDiscoveryStrategies::BundleDiscoveryStrategies([]),
    ),
    on_look=path => {
      looked_paths.push(path.to_string())
      File
    },
    on_real=path => {
      if path.to_string() == "/code/payments/shared/link" {
        Resolved(passwd)
      } else {
        Resolved(path)
      }
    },
  )
  assert_eq(res.sources.length(), 1)
  guard res.sources[0] is Mounted(Refused(m)) else {
    fail("expected Refused(EscapesWorkspace) for symlink to external file")
  }
  assert_eq(m.reason, EscapesWorkspace)
  // Look must never be called on the escaping link or its external target.
  assert_eq(looked_paths, [])
}

///|
test "OkfSourceAdapter checks containment of subdirectory index.md symlink" {
  let root = @core.FolderPath::FolderPath("/code/payments", Linux)
  let ws_id = @core.workspace_id_of(root)
  let passwd = @core.FolderPath::FolderPath("/etc/passwd", Linux)
  let res = run_source_inquiry(
    @core.compose_workspace_sources(
      ws_id,
      root,
      @core.SourceAdapters::SourceAdapters([
        @core.OkfSourceAdapter::OkfSourceAdapter(),
      ]),
      @core.default_mount_providers(),
      [],
      [],
      strategies=@core.BundleDiscoveryStrategies::BundleDiscoveryStrategies([]),
    ),
    on_look=path => {
      match path.to_string() {
        "/code/payments/docs/index.md" => File
        _ => Missing
      }
    },
    on_names=path => {
      if path.to_string() == "/code/payments" {
        Entries(["docs"])
      } else {
        Missing
      }
    },
    on_real=path => {
      if path.to_string() == "/code/payments/docs/index.md" {
        Resolved(passwd)
      } else {
        Resolved(path)
      }
    },
  )
  assert_eq(res.sources.length(), 1)
  guard res.sources[0] is InTree(src) else {
    fail("expected in-tree OKF source")
  }
  assert_eq(src.name.to_string(), "docs")
  assert_eq(src.status, EscapesWorkspace)
  assert_eq(src.path.to_string(), "/code/payments/docs")
}
