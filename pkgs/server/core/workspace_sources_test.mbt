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
        "/code/payments/openspec"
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
  // root OKF index.md uses WorkspaceRoot location.
  guard wire.sources[1] is InTree(root_okf) else {
    fail("expected root OKF source")
  }
  assert_eq(root_okf.location, WorkspaceRoot)
  assert_eq(root_okf.status, Available)
  // docs/ OKF bundle discovered; top-level dictionary/ ignored (only .mission-control/dictionary).
  guard wire.sources[2] is InTree(docs_okf) else {
    fail("expected docs OKF source")
  }
  assert_eq(docs_okf.name.to_string(), "docs")
  assert_eq(docs_okf.status, Available)
  guard wire.sources[3] is InTree(dict_src) else {
    fail("expected .mission-control/dictionary source")
  }
  assert_eq(dict_src.role, Dictionary)
  assert_eq(dict_src.path, "/code/payments/.mission-control/dictionary")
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
      target: HostPath(org_kb_path),
      access: ReadOnly,
      trust: UserMount,
      origin: user_origin,
    }),
    Accepted({
      name: @app.SourceName::SourceName("symlink-escape"),
      kind: @app.MountKind::folder(),
      role: Dictionary,
      target: Relative(@app.TreePath::TreePath("shared/link")),
      access: ReadOnly,
      trust: ProjectMount,
      origin: proj_origin,
    }),
    Accepted({
      name: @app.SourceName::SourceName("s3-bucket"),
      kind: @app.MountKind::MountKind("s3"),
      role: Policy,
      target: Relative(@app.TreePath::TreePath("policy")),
      access: ReadOnly,
      trust: ProjectMount,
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
