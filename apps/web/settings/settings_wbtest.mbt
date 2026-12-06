///|
test "MountRefusalReason::summary and source_problem_summary describe every refusal and problem kind" {
  let origin = @app.ConfigOrigin("/code/payments/mission-control.toml")
  assert_eq(
    @app.MountRefusalReason::InvalidPath(
      InvalidTreePath(text="../secrets", rule=PathTraversal),
    ).summary(),
    "InvalidPath(PathTraversal)",
  )
  assert_eq(
    @app.MountRefusalReason::EscapesWorkspace.summary(),
    "EscapesWorkspace",
  )
  assert_eq(
    @app.MountRefusalReason::WriteAccessNotAllowed.summary(),
    "WriteAccessNotAllowed",
  )
  assert_eq(
    @app.MountRefusalReason::ShadowsTrustedMount.summary(),
    "ShadowsTrustedMount",
  )
  assert_eq(
    @app.MountRefusalReason::UnknownMountKind(@app.MountKind("s3")).summary(),
    "UnknownMountKind(s3)",
  )
  let (p_origin, p_detail) = source_problem_summary(
    ConfigParseFailed(origin~, reason="bad toml"),
    [],
  )
  assert_eq(p_origin, "/code/payments/mission-control.toml")
  assert_true(p_detail.contains("bad toml"))
  let (_, big_detail) = source_problem_summary(ConfigTooLarge(origin~), [])
  assert_true(big_detail.contains("1 MiB"))
  let (_, name_detail) = source_problem_summary(
    InvalidMountName(origin~, name="Bad Name", rule=InvalidStart),
    [],
  )
  assert_true(name_detail.contains("Bad Name"))
}

///|
test "source_problem_summary names the limit and the container of a discovery problem" {
  let org_kb_id = @app.SourceId("urn:mc:src:org-kb-22222222")
  let sources : ReadOnlyArray[@app.WorkspaceSource] = [
    Mounted(
      Resolved({
        id: org_kb_id,
        name: @app.SourceName("org-kb"),
        kind: @app.MountKind::folder(),
        role: KnowledgeBase,
        target: "/org/pci-kb",
        resolved_path: "/org/pci-kb",
        access: ReadOnly,
        trust: UserMount,
        origin: @app.ConfigOrigin(
          "/home/ada/.config/mission-control/mission-control.toml",
        ),
        status: Available,
      }),
    ),
  ]
  let gone = @app.BundleContainer::Mount(
    @app.SourceId("urn:mc:src:gone-44444444"),
  )
  let problems : Array[@app.SourceProblem] = [
    DiscoveryLimitReached(
      strategy=@app.StrategyId::okf_scan(),
      container=Workspace,
      limit=Folders(8192),
    ),
    DiscoveryLimitReached(
      strategy=@app.StrategyId::okf_scan(),
      container=Mount(org_kb_id),
      limit=Depth(32),
    ),
    DiscoveryLimitReached(
      strategy=@app.StrategyId::legacy(),
      container=gone,
      limit=Names(64),
    ),
    DiscoveryScopeUnreadable(
      strategy=@app.StrategyId::legacy(),
      container=Mount(org_kb_id),
      reason="timed out",
    ),
    DiscoveryScopeUnreadable(
      strategy=@app.StrategyId::okf_scan(),
      container=Workspace,
      reason="denied",
    ),
  ]
  let details = problems.map(problem => {
    source_problem_summary(problem, sources).1
  })
  assert_eq(details, [
    "Discovery strategy 'okf-scan' reached its folder limit of 8192 in the workspace.",
    "Discovery strategy 'okf-scan' reached its depth limit of 32 in mount org-kb.",
    "Discovery strategy 'legacy' reached its limit of 64 top-level names in mount urn:mc:src:gone-44444444.",
    "Discovery strategy 'legacy' cannot read mount org-kb: timed out", "Discovery strategy 'okf-scan' cannot read the workspace: denied",
  ])
}

///|
test "Appearance settings emits PickBrandImageRequested instead of calling FFI directly" {
  let base = Model::Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  let mut saw_pick = false
  overlay(
    base,
    Appearance,
    @cmd.Emit(msg => {
      if msg is PickBrandImageRequested {
        saw_pick = true
      }
      @cmd.none
    }),
  )
  |> ignore
  assert_true(saw_pick)
}
