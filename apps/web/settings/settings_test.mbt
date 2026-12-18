///|
test "settings overlay renders all tabs without JS FFI" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  for
    tab in [
      @state.SettingsTab::Workflow,
      Studio,
      Appearance,
      Reading,
      Mounts,
      Adapters,
      Scorecards,
      Perspectives,
    ] {
    @settings.overlay(model, tab, emit) |> ignore
  }
  let keys = @settings.overlay(model, Perspectives, emit).render_to_string()
  for item in @state.StripItem::all() {
    assert_true(keys.contains("\{item.key()} \{item.label()}"))
  }
  let appearance_html = @settings.overlay(model, Appearance, emit).render_to_string()
  assert_true(appearance_html.contains("Workbench Dock Layout"))
  assert_true(appearance_html.contains("mc-dock-navigation-navigation"))
  assert_true(appearance_html.contains("mc-dock-inspector-inspector"))
  assert_true(appearance_html.contains("mc-dock-project-secondary"))
  assert_true(appearance_html.contains("mc-settings-open-config-editor"))
  assert_true(appearance_html.contains("mc-settings-build"))
  assert_true(appearance_html.contains("stable"))
  assert_false(appearance_html.contains("Commit"))

  let commit = "d0053184" + "a".repeat(32)
  let fast = @contracts.FastBuildIdentity(Insiders, 42L, commit)
  let insiders_model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Insiders),
    build=@contracts.BuildIdentity::fast_track(
      @contracts.Version::Version("0.19.0"),
      fast,
    ),
    primary_sidebar=Shown,
    window=Wide,
  )
  let insiders_html = @settings.overlay(insiders_model, Appearance, emit).render_to_string()
  assert_true(insiders_html.contains("0.19.0"))
  assert_true(insiders_html.contains("insiders"))
  assert_true(insiders_html.contains("insiders-42"))
  assert_true(insiders_html.contains("42"))
  assert_true(insiders_html.contains(commit))
}

///|
test "mounts tab lists bundles under their mount and under the workspace" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let project = @app.ProjectId("urn:mc:proj:p-00000001")
  let w1 : @app.Workspace = {
    id: @app.WorkspaceId("urn:mc:ws:w-00000001"),
    name: @app.WorkspaceName("main"),
    path: "/code/payments",
    position: OnLine(
      line=@app.LineName("main"),
      revision=@app.RevisionId("0123456789abcdef0123456789abcdef01234567"),
    ),
    backend: @app.BackendId::git(),
    folder: Present,
    opened: None,
  }
  let mount_id = @app.SourceId("urn:mc:src:org-kb-22222222")
  let sources : @app.WorkspaceSources = {
    workspace: w1.id,
    sources: [
      Mounted(
        Resolved({
          id: mount_id,
          name: @app.SourceName("org-kb"),
          kind: @app.MountKind::folder(),
          role: KnowledgeBase,
          target: "/org/pci-kb",
          resolved_path: "/org/pci-kb",
          access: ReadOnly,
          trust: UserMount,
          origin: @app.ConfigOrigin("/code/payments/mission-control.toml"),
          status: Available,
        }),
      ),
      Bundle({
        id: @app.SourceId("urn:mc:src:runbooks-33333333"),
        name: @app.SourceName("runbooks"),
        kind: Okf(version="0.3"),
        container: Mount(mount_id),
        location: Subpath(@app.TreePath("runbooks")),
        path: "/org/pci-kb/runbooks",
        access: ReadOnly,
        status: Available,
        found_by: [@app.StrategyId::okf_scan()],
      }),
      Bundle({
        id: @app.SourceId("urn:mc:src:glossary-44444444"),
        name: @app.SourceName("glossary"),
        kind: Folder,
        container: Workspace,
        location: Subpath(@app.TreePath("docs/glossary")),
        path: "/code/payments/docs/glossary",
        access: ReadWrite,
        status: Available,
        found_by: [@app.StrategyId::declared()],
      }),
    ],
    problems: [],
  }
  let mut model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  for
    msg in [
      @state.Msg::ConnectionChanged(Connected),
      HashChanged(ProjectRoute(project)),
      WorkspacesListed(
        project,
        Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
      ),
      SourcesListed(w1.id, sources),
    ] {
    model = @state.step(model, msg).0
  }
  let html = @settings.overlay(model, Mounts, emit).render_to_string()
  inspect(html.contains("runbooks"), content="true")
  inspect(html.contains("OKF 0.3"), content="true")
  inspect(html.contains("okf-scan"), content="true")
  inspect(html.contains("glossary"), content="true")
  inspect(html.contains("declared"), content="true")
  // The workspace bundle is in the workspace card; the mount bundle follows
  // its mount in the mount card.
  let workspace_bundle_at = html.find("/code/payments/docs/glossary").unwrap()
  let mount_at = html.find("/org/pci-kb").unwrap()
  let mount_bundle_at = html.find("/org/pci-kb/runbooks").unwrap()
  inspect(workspace_bundle_at < mount_at, content="true")
  inspect(mount_at < mount_bundle_at, content="true")
}

///|
test "active Settings screen shows visible role=alert notice on save_workspace_workflow decode failure" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let project = @app.ProjectId("urn:mc:proj:p-00000001")
  let w1 : @app.Workspace = {
    id: @app.WorkspaceId("urn:mc:ws:w-00000001"),
    name: @app.WorkspaceName("main"),
    path: "/code/payments",
    position: OnLine(
      line=@app.LineName("main"),
      revision=@app.RevisionId("0123456789abcdef0123456789abcdef01234567"),
    ),
    backend: @app.BackendId::git(),
    folder: Present,
    opened: None,
  }
  let mut model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  for
    msg in [
      @state.Msg::ConnectionChanged(Connected),
      HashChanged(ProjectRoute(project)),
      WorkspacesListed(
        project,
        Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
      ),
      OpenSettingsTab(Workflow),
      SdlcDecodeFailed(w1.id, SaveWorkspaceWorkflow, "malformed json"),
    ] {
    model = @state.step(model, msg).0
  }
  assert_eq(model.settings, Open(Workflow))
  let html = @settings.overlay(model, Workflow, emit).render_to_string()
  assert_true(html.contains("role=\"alert\""))
  assert_true(html.contains("save_workspace_workflow"))
  assert_true(html.to_lower().contains("load the page again"))
  assert_true(html.contains("Close the message"))
  assert_false(html.to_lower().contains("save failed"))
  assert_false(html.to_lower().contains("not saved"))
}

///|
test "Settings Data Dictionary tab renders show_intrinsic toggle and dedicated dictionary provenance" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let project = @app.ProjectId("urn:mc:proj:p-00000001")
  let w1 : @app.Workspace = {
    id: @app.WorkspaceId("urn:mc:ws:w-00000001"),
    name: @app.WorkspaceName("main"),
    path: "/code/payments",
    position: Unversioned,
    backend: @app.BackendId::folder(),
    folder: Present,
    opened: None,
  }
  let ui_cfg : @app.WorkspaceUiConfig = {
    nav_panel: LeftNav,
    panels: @app.PanelDockConfig::default(),
    dictionary: { show_intrinsic: true, },
    source_kind: Default,
    source_origin: None,
    dictionary_source_kind: UserFile,
    dictionary_source_origin: Some(
      @app.ConfigOrigin(
        "/home/dev/.config/mission-control/mission-control.toml",
      ),
    ),
    scopes: [
      {
        scope: User,
        target_path: Some(
          "/home/dev/.config/mission-control/mission-control.toml",
        ),
        active_origin: Some(
          @app.ConfigOrigin(
            "/home/dev/.config/mission-control/mission-control.toml",
          ),
        ),
        writable: true,
        configured_nav_panel: None,
        configured_panels: None,
        configured_dictionary: Some({ show_intrinsic: Some(true), }),
      },
    ],
    problems: [],
  }
  let mut model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  for
    msg in [
      @state.Msg::ConnectionChanged(Connected),
      HashChanged(ProjectRoute(project)),
      WorkspacesListed(
        project,
        Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
      ),
      UiConfigLoaded(ui_cfg),
      OpenSettingsTab(Dictionary),
      UiConfigScopeChosen(User),
    ] {
    model = @state.step(model, msg).0
  }
  let html = @settings.overlay(model, Dictionary, emit).render_to_string()
  assert_true(html.contains("Data Dictionary"))
  assert_true(html.contains("Show intrinsic concepts"))
  assert_true(html.contains("Active: User"))
  assert_true(
    html.contains("/home/dev/.config/mission-control/mission-control.toml"),
  )
  assert_true(html.contains("show_intrinsic=true"))
  assert_true(html.contains("Save to User"))
}

///|
test "settings overlay renders Attestations and Feature Flags governance tabs" {
  let project = @app.ProjectId("urn:mc:proj:govview")
  let emit = @cmd.Emit((_ : @state.Msg) => @cmd.none)
  let mut model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::dev(),
    primary_sidebar=Shown,
    window=Wide,
  )
  model = @state.step(model, ConnectionChanged(Connected)).0
  model = @state.step(model, HashChanged(ProjectRoute(project))).0

  let att_html = @settings.overlay(model, Attestations, emit).render_to_string()
  assert_true(att_html.contains("Host-side SSH signing boundary"))
  assert_true(att_html.contains("Record Attestation via Host RPC"))
  assert_true(att_html.contains("mc-att-confirm-digest"))

  let flags_html = @settings.overlay(model, FeatureFlags, emit).render_to_string()
  assert_true(flags_html.contains("Feature Flags &amp; Kill Switch"))
  assert_true(flags_html.contains("Enable Scoped Flag"))
}
