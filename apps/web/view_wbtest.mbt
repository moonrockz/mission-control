///|
test "a long path keeps its last two names" {
  let rows = [
    ("/home/ada/code/alpha/research", "/home/ada/code", "/alpha/research"),
    ("C:\\Users\\ada\\beta\\research", "C:\\Users\\ada", "\\beta\\research"),
    ("\\\\server\\share\\docs\\plans", "\\\\server\\share", "\\docs\\plans"),
    // A short path is complete in one part.
    ("/code/research", "", "/code/research"),
    ("C:\\research", "", "C:\\research"),
    ("C:\\code\\research", "", "C:\\code\\research"),
    ("/", "", "/"),
    ("C:\\", "", "C:\\"),
    ("research", "", "research"),
    // On Linux a name can have a backslash.
    ("/home/ada/a\\b/research", "/home/ada", "/a\\b/research"),
  ]
  for row in rows {
    let (path, head, tail) = row
    assert_eq(PathParts::of_path(path), { head, tail, })
  }
}

///|
test "the status bar has a text for each state of the connection" {
  assert_eq(
    [Connecting, Connected, Reconnecting, Restarted, Stopped].map(
      connection_text,
    ),
    [
      "Connecting…", "Connected", "Reconnecting…", "Not connected", "Not connected",
    ],
  )
}

///|
test "the status bar names the kind of the view" {
  assert_eq([@app.Surface::Browser, Desktop].map(surface_text), [
    "Browser", "Desktop",
  ])
}

///|
test "a view that ended says how to open Mission Control again" {
  let stable = @app.InstanceName("stable")
  let other = @app.InstanceName("review-42")
  let text = fn(connection, surface, instance) {
    EndText::of_view(connection, surface, instance).map(text => {
      text.before + text.command + text.after
    })
  }
  assert_eq(
    text(Restarted, Browser, stable),
    Some("Mission Control restarted. Run mission-control web to open it again."),
  )
  assert_eq(
    text(Restarted, Desktop, stable),
    Some(
      "Mission Control restarted. Run mission-control desktop to open it again.",
    ),
  )
  // A view that never connected has the instance from its page.
  assert_eq(
    text(Restarted, Browser, other),
    Some(
      "Mission Control restarted. Run mission-control web --instance review-42 to open it again.",
    ),
  )
  assert_eq(
    text(Stopped, Desktop, other),
    Some("Run mission-control desktop --instance review-42 to start it again."),
  )
  let stopped = EndText::of_view(Stopped, Browser, stable).unwrap()
  assert_eq(stopped.title, "Mission Control stopped.")
  assert_eq(
    stopped.before + stopped.command + stopped.after,
    "Run mission-control web to start it again.",
  )
  for connection in [Connecting, Connected, Reconnecting] {
    assert_eq(text(connection, Browser, stable), None)
  }
}

///|
/// The actions that the controls in a part of the page send, in the order of the
/// controls. A control that sends a different message gives `None`.
fn sent_actions(part : (@cmd.Emit[Msg]) -> Unit) -> Array[Action?] {
  let sent : Array[Action?] = []
  // The view makes the command of a control when it makes the control.
  part(
    @cmd.Emit(msg => {
      sent.push(if msg is ActionChosen(action) { Some(action) } else { None })
      @cmd.none
    }),
  )
  sent
}

///|
/// The views with each group of controls: no project, no open project, an open project,
/// an open project with no connection, and a hidden primary sidebar.
fn views_with_controls() -> Array[Model] raise {
  let empty = TestView()
  empty.send(ConnectionChanged(Connected))
  empty.send(ProjectsListed([]))
  let closed = connected_view()
  let open = connected_view()
  open.send(HashChanged(ProjectRoute(id(2))))
  let multi_ws = connected_view()
  let p1 = project(1, "/code/research")
  multi_ws.send(HashChanged(ProjectRoute(p1.id)))
  let w1 = sample_workspace(1, "main", "/code/research", branch="main")
  let w2 = sample_workspace(2, "feat", "/worktrees/feat", branch="feat/ui")
  multi_ws.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(
      @app.WorkspaceSet([w1, w2], default_id=w1.id),
    ),
  )
  let multi_ws_collapsed = connected_view()
  multi_ws_collapsed.send(HashChanged(ProjectRoute(p1.id)))
  multi_ws_collapsed.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(
      @app.WorkspaceSet([w1, w2], default_id=w1.id),
    ),
  )
  multi_ws_collapsed.send(ProjectTreeToggled(p1.id))
  let empty_ws = connected_view()
  empty_ws.send(HashChanged(ProjectRoute(p1.id)))
  empty_ws.reply("list_workspaces", @app.ProjectWorkspaces::Empty)
  let offline = connected_view()
  offline.send(HashChanged(ProjectRoute(id(2))))
  offline.send(ConnectionChanged(Reconnecting))
  let hidden = connected_view()
  hidden.send(ActionChosen(SetPrimarySidebar(Hidden)))
  [empty, closed, open, multi_ws, multi_ws_collapsed, empty_ws, offline, hidden].map(view => {
      view.model
    },
  )
}

///|
test "each button uses the action list" {
  for model in views_with_controls() {
    let actions = actions(model)
    let sidebar_items = actions
      .iter()
      .filter(action => {
        match action {
          OpenProject(project) => !model.is_open_multi_workspace(project.id)
          OpenWorkspace(project, _) => !model.is_project_collapsed(project.id)
          _ => false
        }
      })
    let disclosure_slots : Array[Action?] = match model.open_project() {
      Some(project) if model.is_open_multi_workspace(project.id) => [None]
      _ => []
    }
    let sheet : Array[Action?] = [
      // Brand header button (opens Appearance & Branding) and palette button have no palette Action.
      None,
      None,
      Some(AddProject),
      ..disclosure_slots,
      ..sidebar_items.map(action => Some(action)),
      Some(StopApp),
    ]
    let sidebar_controls = close_sheet => {
      sent_actions(emit => {
        sidebar_parts(model, emit, mac=false, close_sheet~) |> ignore
      })
    }
    // The sheet has its own button that closes it.
    let actual_sheet = sidebar_controls(Some(@cmd.none))
    assert_eq(actual_sheet.length(), sheet.length())
    assert_true(sheet.iter().all(a => actual_sheet.contains(a)))
    let actual_wide = sidebar_controls(None)
    assert_eq(actual_wide.length(), sheet.length() + 1)
    assert_true(actual_wide.contains(Some(SetPrimarySidebar(Hidden))))
    let top = sent_actions(emit => {
      shell_top_bar(model, emit, mac=false) |> ignore
    })
    let sidebar = match model.primary_sidebar {
      Shown => actual_wide
      Hidden => actual_sheet
    }
    let main = sent_actions(emit => main_content(model, emit) |> ignore)
    // Each visible button has an action in the list, and every non-disclosure action
    // (or open multi-workspace project row, which toggles disclosure) is represented.
    let buttons = [..sidebar, ..top, ..main].filter_map(action => action)
    assert_true(
      actions
      .iter()
      .all(action => {
        match action {
          OpenProject(project) if model.is_open_multi_workspace(project.id) =>
            true
          OpenWorkspace(project, _) if model.is_project_collapsed(project.id) =>
            true
          _ => buttons.contains(action)
        }
      }),
    )
    assert_true(buttons.iter().all(action => actions.contains(action)))
  }
}

///|
test "perspectives and full-page settings render across all tabs without failing" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  for perspective in [Perspective::Plan, Build, Review, Knowledge] {
    view.send(ActionChosen(SetPerspective(perspective)))
    main_content(view.model, @cmd.Emit(_ => @cmd.none)) |> ignore
  }
  for pv in [PlanView::Board, StateMachine, Bpmn] {
    view.send(ActionChosen(SetPerspective(Plan)))
    view.send(PlanViewChosen(pv))
    main_content(view.model, @cmd.Emit(_ => @cmd.none)) |> ignore
  }
  view.send(ActionChosen(SetPerspective(Knowledge)))
  for fmt in [DictFormat::DictStructured, DictTurtle, DictJsonLd] {
    view.send(DictFormatChosen(fmt))
    main_content(view.model, @cmd.Emit(_ => @cmd.none)) |> ignore
  }
  view.send(KnowledgeViewChosen(KnowledgeBase))
  for mode in [KbReadMode::KbPreview, KbSource] {
    view.send(KbReadModeChosen(mode))
    main_content(view.model, @cmd.Emit(_ => @cmd.none)) |> ignore
  }
  for
    tab in [
      SettingsTab::Workflow,
      Studio,
      Adapters,
      Scorecards,
      Mounts,
      Appearance,
      Perspectives,
    ] {
    settings_overlay(view.model, tab, @cmd.Emit(_ => @cmd.none)) |> ignore
  }
}

///|
test "Review Concept Peek and Knowledge views wire dictionary and KB navigation messages" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  view.send(ActionChosen(SetPerspective(Review)))
  let mut review_open_dict = 0
  main_content(
    view.model,
    @cmd.Emit(msg => {
      if msg is OpenConceptInDictionary(_) {
        review_open_dict += 1
      }
      @cmd.none
    }),
  )
  |> ignore
  assert_true(review_open_dict > 0)

  view.send(ActionChosen(SetPerspective(Knowledge)))
  let mut dict_submit = 0
  let mut dict_audit = 0
  let mut dict_backlink = 0
  main_content(
    view.model,
    @cmd.Emit(msg => {
      match msg {
        DictConceptSubmitted => dict_submit += 1
        TermAuditResolved(_) => dict_audit += 1
        OpenBacklinkInReview(_, _) => dict_backlink += 1
        _ => ()
      }
      @cmd.none
    }),
  )
  |> ignore
  assert_eq(dict_submit, 1)
  assert_true(dict_audit >= 3)
  assert_true(dict_backlink > 0)

  view.send(KnowledgeViewChosen(KnowledgeBase))
  let mut kb_term_jump = 0
  let mut kb_doc_select = 0
  main_content(
    view.model,
    @cmd.Emit(msg => {
      match msg {
        OpenConceptInDictionary(_) => kb_term_jump += 1
        KbDocChosen(_) => kb_doc_select += 1
        _ => ()
      }
      @cmd.none
    }),
  )
  |> ignore
  assert_true(kb_term_jump > 0)
  assert_true(kb_doc_select > 0)
}

///|
test "each entry of the palette uses the action list" {
  for model in views_with_controls() {
    assert_eq(sent_actions(emit => palette(model, emit, mac=false) |> ignore), [])
    let (open, _) = step(model, PaletteOpened)
    assert_eq(
      sent_actions(emit => palette(open, emit, mac=false) |> ignore),
      actions(model).iter().map(action => Some(action)).to_array(),
    )
  }
}

///|
test "only a desktop window has a button for the folder dialog of the system" {
  let rows : Array[(@app.Surface, Int32)] = [(Browser, 0), (Desktop, 1)]
  for row in rows {
    let (surface, expected) = row
    let view = connected_view(surface~)
    view.send(ActionChosen(AddProject))
    let mut buttons = 0
    add_dialog(
      view.model,
      @cmd.Emit(msg => {
        if msg is BrowseChosen {
          buttons += 1
        }
        @cmd.none
      }),
    )
    |> ignore
    assert_eq(buttons, expected)
  }
}

///|
test "workspace primary label leads with branch or detached ref and falls back to name" {
  let ws_main = sample_workspace(
    1,
    "mission-control",
    "/code/mc",
    branch="main",
  )
  let ws_wt = sample_workspace(
    2,
    "t3-6e30a9f7",
    "/wt/t3-6e30a9f7",
    branch="t3/verify-main-pr63",
  )
  let ws_detached : @app.Workspace = {
    ..ws_main,
    name: @app.WorkspaceName("check-desktop"),
    position: Detached(
      revision=@app.RevisionId("50fa9add9db46112dd5f7b9f70de3e088e94beb8"),
    ),
  }
  let ws_unborn : @app.Workspace = {
    ..ws_main,
    position: Unborn(line=@app.LineName("main")),
  }
  let ws_plain : @app.Workspace = {
    ..ws_main,
    name: @app.WorkspaceName("notes"),
    position: Unversioned,
  }
  assert_eq(workspace_primary_label(ws_main), "main")
  assert_eq(workspace_primary_label(ws_wt), "t3/verify-main-pr63")
  assert_eq(workspace_primary_label(ws_detached), "detached · 50fa9add")
  assert_eq(workspace_primary_label(ws_unborn), "main (unborn)")
  assert_eq(workspace_primary_label(ws_plain), "notes")
}

///|
test "mobile sheet disclosure emits ProjectTreeToggled without closing the sheet" {
  let view = connected_view()
  let p1 = project(1, "/code/research")
  let w1 = sample_workspace(1, "main", "/code/research", branch="main")
  let w2 = sample_workspace(2, "feat", "/worktrees/feat", branch="feat/ui")
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(
      @app.WorkspaceSet([w1, w2], default_id=w1.id),
    ),
  )
  let toggles : Array[@app.ProjectId] = []
  let closed = Ref(false)
  let close_cmd = @cmd.custom_cmd(_ => closed.val = true)
  sidebar_parts(
    view.model,
    @cmd.Emit(msg => {
      if msg is ProjectTreeToggled(pid) {
        toggles.push(pid)
      }
      @cmd.none
    }),
    mac=false,
    close_sheet=Some(close_cmd),
  )
  |> ignore
  assert_eq(toggles, [p1.id])
  assert_false(closed.val)
}

///|
test "brand header button opens Appearance settings and all brand mark variants render cleanly" {
  let view = connected_view()
  let mut opened_appearance = false
  sidebar_parts(
    view.model,
    @cmd.Emit(msg => {
      if msg is OpenSettingsTab(Appearance) {
        opened_appearance = true
      }
      @cmd.none
    }),
    mac=false,
    close_sheet=None,
  )
  |> ignore
  assert_true(opened_appearance)

  let png = BrandImageUrl::parse("data:image/png;base64,iVBORw0KGgo=").unwrap()
  for
    mark in [
      BrandMark::Moonrockz,
      Monogram(BrandMonogram::parse("AC").unwrap()),
      Emoji(BrandEmoji::parse("🚀").unwrap()),
      CustomImage(png),
    ] {
    view.send(BrandMarkChosen(mark))
    settings_overlay(view.model, Appearance, @cmd.Emit(_ => @cmd.none))
    |> ignore
  }
}

///|
test "empty workspace view includes AddProject alongside RemoveProject" {
  let view = connected_view()
  let p1 = project(1, "/code/research")
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply("list_workspaces", @app.ProjectWorkspaces::Empty)
  let main_actions = sent_actions(emit => {
    main_content(view.model, emit) |> ignore
  })
  assert_true(main_actions.contains(Some(AddProject)))
  assert_true(main_actions.contains(Some(RemoveProject(p1))))
}

///|
test "perspective tablist keyboard movement wraps cleanly and maps deterministic IDs" {
  assert_eq(Perspective::Plan.move_tab("ArrowRight"), Some(Build))
  assert_eq(Perspective::Build.move_tab("ArrowRight"), Some(Review))
  assert_eq(Perspective::Review.move_tab("ArrowRight"), Some(Knowledge))
  assert_eq(Perspective::Knowledge.move_tab("ArrowRight"), Some(Plan))
  assert_eq(Perspective::Plan.move_tab("ArrowLeft"), Some(Knowledge))
  assert_eq(Perspective::Knowledge.move_tab("ArrowLeft"), Some(Review))
  assert_eq(Perspective::Review.move_tab("ArrowLeft"), Some(Build))
  assert_eq(Perspective::Build.move_tab("Home"), Some(Plan))
  assert_eq(Perspective::Plan.move_tab("End"), Some(Knowledge))
  assert_eq(Perspective::Plan.move_tab("Enter"), None)
  assert_eq(Perspective::Plan.tab_id(), "mc-tab-plan")
  assert_eq(Perspective::Build.tab_id(), "mc-tab-build")
  assert_eq(Perspective::Review.tab_id(), "mc-tab-review")
  assert_eq(Perspective::Knowledge.tab_id(), "mc-tab-knowledge")
  assert_eq(
    workflow_item_trigger_id(Plan, Board, ChgMask),
    "mc-item-plan-board-chg-mask",
  )
  assert_eq(
    workflow_item_trigger_id(Plan, Bpmn, IntBmad),
    "mc-item-plan-bpmn-int-bmad",
  )
  assert_eq(
    workflow_item_trigger_id(Build, Board, ChgRefund),
    "mc-item-build-chg-refund",
  )
}

///|
fn blend_over(fg : Rgb, alpha : Double, bg : Rgb) -> Rgb {
  let mix = (a : Int32, b : Int32) => {
    let v = a.to_double() * alpha + b.to_double() * (1.0 - alpha)
    v.round().to_int()
  }
  Rgb::rgb(mix(fg.r, bg.r), mix(fg.g, bg.g), mix(fg.b, bg.b))
}

///|
fn srgb_channel_luminance(channel : Int32) -> Double {
  let c = channel.to_double() / 255.0
  if c <= 0.03928 {
    c / 12.92
  } else {
    @math.pow((c + 0.055) / 1.055, 2.4)
  }
}

///|
fn relative_luminance(color : Rgb) -> Double {
  0.2126 * srgb_channel_luminance(color.r) +
  0.7152 * srgb_channel_luminance(color.g) +
  0.0722 * srgb_channel_luminance(color.b)
}

///|
fn wcag_contrast_ratio(fg : Rgb, bg : Rgb) -> Double {
  let l1 = relative_luminance(fg)
  let l2 = relative_luminance(bg)
  let lighter = if l1 >= l2 { l1 } else { l2 }
  let darker = if l1 >= l2 { l2 } else { l1 }
  (lighter + 0.05) / (darker + 0.05)
}

///|
test "all color schemes and appearances meet WCAG AA (>= 4.5:1) contrast for primary buttons, badges, and text" {
  let schemes : Array[ColorScheme] = [Moonrockz, Minimal, WarmEditorial]
  let modes : Array[Bool] = [false, true]
  for scheme in schemes {
    for dark in modes {
      let t = SchemeTokens::of(scheme, dark~)
      let tag = "\{scheme.stored()}/\{if dark { "dark" } else { "light" }}"
      // Primary button text on primary button fill.
      assert_true(
        wcag_contrast_ratio(t.primary_foreground, t.primary) >= 4.5,
        msg="\{tag} primary button",
      )
      // Main and muted text on background and card surfaces.
      for surface in [t.background, t.card] {
        assert_true(
          wcag_contrast_ratio(t.foreground, surface) >= 4.5,
          msg="\{tag} foreground",
        )
        assert_true(
          wcag_contrast_ratio(t.muted_foreground, surface) >= 4.5,
          msg="\{tag} muted_foreground",
        )
        // Brand, success, warning, and error badges on their tinted surfaces over both canvas & card.
        let brand_bg = blend_over(t.brand, t.brand_surface_alpha, surface)
        assert_true(
          wcag_contrast_ratio(t.brand_fg, brand_bg) >= 4.5,
          msg="\{tag} brand badge",
        )
        let good_bg = blend_over(t.good, t.good_surface_alpha, surface)
        assert_true(
          wcag_contrast_ratio(t.good_fg, good_bg) >= 4.5,
          msg="\{tag} good badge",
        )
        let wait_bg = blend_over(t.wait, t.wait_surface_alpha, surface)
        assert_true(
          wcag_contrast_ratio(t.wait_fg, wait_bg) >= 4.5,
          msg="\{tag} wait badge",
        )
        let bad_bg = blend_over(
          t.destructive,
          t.destructive_surface_alpha,
          surface,
        )
        assert_true(
          wcag_contrast_ratio(t.bad_fg, bad_bg) >= 4.5,
          msg="\{tag} bad badge",
        )
      }
    }
  }
}

///|
test "live_available_mounts counts only Available resolved mounts and returns None when unloaded" {
  let ws_id = @app.WorkspaceId("urn:mc:ws:payments-00000001")
  let origin = @app.ConfigOrigin("/code/payments/mission-control.toml")
  assert_eq(live_available_mounts(Idle), None)
  assert_eq(live_available_mounts(Loading), None)
  assert_eq(live_available_mounts(Failed("boom")), None)
  let payload : @app.WorkspaceSources = {
    workspace: ws_id,
    sources: [
      InTree({
        id: @app.SourceId("urn:mc:src:openspec-11111111"),
        name: @app.SourceName("openspec"),
        adapter: @app.AdapterId::openspec(),
        role: Intent,
        location: Subpath(@app.TreePath("openspec")),
        path: "/code/payments/openspec",
        access: ReadWrite,
        status: Available,
      }),
      Mounted(
        Resolved({
          id: @app.SourceId("urn:mc:src:org-kb-22222222"),
          name: @app.SourceName("org-kb"),
          kind: @app.MountKind::folder(),
          role: KnowledgeBase,
          target: "/org/pci-kb",
          resolved_path: "/org/pci-kb",
          access: ReadOnly,
          trust: UserMount,
          origin,
          status: Available,
        }),
      ),
      Mounted(
        Resolved({
          id: @app.SourceId("urn:mc:src:missing-kb-33333333"),
          name: @app.SourceName("missing-kb"),
          kind: @app.MountKind::folder(),
          role: KnowledgeBase,
          target: "/org/missing",
          resolved_path: "/org/missing",
          access: ReadOnly,
          trust: UserMount,
          origin,
          status: Missing,
        }),
      ),
      Mounted(
        Refused({
          id: @app.SourceId("urn:mc:src:escape-44444444"),
          name: @app.SourceName("escape"),
          kind: Some(@app.MountKind::folder()),
          role: Some(Dictionary),
          target: Some("../secrets"),
          trust: ProjectMount,
          origin,
          reason: InvalidPath(
            InvalidTreePath(text="../secrets", rule=PathTraversal),
          ),
        }),
      ),
    ],
    problems: [],
  }
  assert_eq(live_available_mounts(Ready(payload)), Some(1))
}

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
  )
  assert_eq(p_origin, "/code/payments/mission-control.toml")
  assert_true(p_detail.contains("bad toml"))
  let (_, big_detail) = source_problem_summary(ConfigTooLarge(origin~))
  assert_true(big_detail.contains("1 MiB"))
  let (_, name_detail) = source_problem_summary(
    InvalidMountName(origin~, name="Bad Name", rule=InvalidStart),
  )
  assert_true(name_detail.contains("Bad Name"))
}
